# PVDCalc Universal Mask Design Module — Design Specification

**Date:** 2026-12-23
**Target Repository:** `D:\DelphiProjects\PVDCalc` (Win64 Delphi 13, VCL GUI + CLI + MCP + D3D11 GPU)
**Selected Approach:** Approach 1 — Exact Recorded-Trajectory Replay ("Mask-Crossing Kernel") + Parametric/Spline/2D Mask Optimizer

---

## 1. Purpose and Scope

- **Goal:** Add universal planar 2D deposition masks and an exact inverse mask optimizer to `PVDCalc` for precision X-ray optics (`< 0.2%–0.5%` PV uniformity or prescribed 1D/2D graded thickness profiles).
- **Selected Approach (Approach 1 — Exact Recorded-Trajectory Replay):** Run one high-statistics unmasked GPU/CPU Monte Carlo pass that records mask-plane crossing points `(u, v)` for every depositing particle hitting the substrate. Evaluate and optimize candidate masks against these recorded trajectories in milliseconds with zero Monte Carlo noise and 100% post-mask gas scattering preserved, then run one independent-seed full-MC verification pass with the final mask installed.
- **Non-Goals:** 3D extruded thick mask walls (zero-thickness planar absorbing masks; a warning is shown if feature width is very small), mask re-emission/sputtering, curved substrates/masks, and time-morphing masks.
- **Anti-Goals:** No ballistic approximation during inverse optimization; no breaking changes to existing `.pvdx` v1 files or the 127 existing DUnitX tests; no unmachinable contours.

---

## 2. Module Map (VCL-Free Core + GUI / CLI / MCP)

- `src/core/PVDCalc.Mask.pas` — Mask data model (`TMaskSpec`, mounts, shapes, polarity, struts, CAD flange metadata), frame transforms, analytic containment, `256×256` float32 SDF compiler, Marching Squares contour extractor, and `TMaskHitPacket`.
- `src/core/PVDCalc.MaskOpt.pas` — Target model (`TMaskTargetSpec`), ROI evaluator, multi-crossing trajectory replay engine, Stage-1 multiplicative ratio deconvolution, Stage-2 multi-scale spline/contour optimizer, `mskGrid2D` sparse transfer-matrix FISTA solver, multi-source orchestration, and Step-4 unbiased full-MC verification.
- `src/core/PVDCalc.MaskCAD.pas` — Export to **DXF** (AutoCAD R12 ASCII, 1:1 mm), **SVG** (1:1 mm), and **CSV**; import from **CSV**, **SVG**, and **DXF**.
- `src/core/PVDCalc.Geometry.pas` — Add compiled masks to `TChamberGeometry` and mask-plane intersection (`ghMask` / `ghMaskPlaneRecord`) to `TraceRayChamberEx`.
- `src/core/PVDCalc.TransportMC.pas` — Track up to 4 mask-plane crossings per particle, emit `TMaskHitPacket` on substrate hits, and apply active masks during forward transport.
- `src/core/PVDCalc.GpuTransport.pas` — Mirror CPU mask ray-tracing and crossing recording in HLSL (`t12` MaskMeta, `t13` MaskSdf atlas, `u3` MaskPackets UAV).
- `src/core/PVDCalc.ProjectIO.pas` — Backward-compatible `.pvdx` v1 `"masks"` and `"mask_design"` JSON serialization and validation.
- `src/gui/frame_MaskDesign.pas/.dfm`, `src/gui/frm_Main.pas/.dfm`, `src/gui/PVDCalc.PlotRenderer.pas`, `src/gui/PVDCalc.GuiWorker.pas` — New 5th right-hand view tab (`Mask Design`), 2D mask geometry plot, profile comparison + `%` residual plot, 3D mask overlay in `Chamber3D`, and background `gwkDesignMask` worker.
- `src/cli/PVDCalc.CliRunner.pas` — `mask-design` subcommand; `calc` automatically uses project masks.
- `src/mcp/PVDCalc.McpTools.pas` — Async `design_mask` tool and sync `export_mask` tool (`15` total MCP tools); `calc_flux` honors project masks.
- `tests/Test.MaskDesign.pas` — DUnitX verification suite (replay identity, CPU/GPU parity, all 3 motion modes, multi-source, CAD round-trip, zero FastMM5 leaks).

---

## 3. Physics, Geometry, and Optimization Design

### 3.1 Universal Mounting & Local Coordinates `(u, v)`
1. **`mmShutter`:** Horizontal plane `z = ShutterZMm + ZOffsetMm`. On `shmRotaryAperture`, centered on the moving aperture `(R_orb cos φ_s, R_orb sin φ_s, z)` with `+u` radial (matching substrate `LocalX`) and `+v` tangential (matching scan `LocalY`). On `shmStandard`, active when `ShutterOpen = True`.
2. **`mmSourceChimney`:** Mounted on source `k`'s chimney (`ResolveSourceChimney`). Vertical chimneys (`ChimneyBottomZMm > 0`) sit at `z = ChimneyBottomZMm + ZOffsetMm` with `+u` radial and `+v` tangential on carousels (or `+X, +Y` on center). Tilted chimneys sit at the chimney exit (`z_loc = ChimneyHeightMm - ZOffsetMm`) with `u = Ex, v = -Ey` so `(u, v)` matches `(+X, +Y)` at zero tilt.
3. **`mmStandaloneZ`:** Horizontal plane at `z = ZMm > 0`, either chamber-fixed or holder-tracking (`TrackHolderOrbit`, rotating `(u, v)` with `HolderAngleRad`).
All mounts support an in-plane `RotationDeg`.

### 3.2 Shapes, Polarity, and Compiled SDF
- **Shapes:** `mskSlitProfile` (knots `(U, VMin, VMax)` for orbit/scan and 1D static), `mskPolarProfile` (`NumSectors` + knots `(R, OpenAngleDeg)` for `smRotate`), `mskRadialContour` (closed star contour `R(φ)` for 2D static), `mskPolygon` (imported/CAD loops), `mskGrid2D` (`48×48` binary grid for free-form 2D static).
- **Polarity:** `mpApertureCutout` (open cutout in solid plate) or `mpShadowBlocker` (solid blocker + optional radial support struts).
- **Ray-tracing:** Every enabled mask compiles to a `256×256` float32 SDF (`SDF >= 0` open, `< 0` blocked) with bilinear interpolation (`< 0.01 mm` edge precision, identical arithmetic on CPU and GPU).

### 3.3 Exact Trajectory Replay & Inverse Solvers
- **Recording pass:** Candidate masks have `RecordOnly = True` (existing fixed masks keep blocking). Each particle logs up to 4 mask crossings `(MaskIdx, u, v)` (with overflow counter). On substrate hit, emit 1 `TMaskHitPacket` containing `(SubX, SubY)` (before `smRotate` random angle), `WeightA`, `SourceIdx`, and crossings (`CrossCount = 0` kept for stray bypass flux).
- **Target & cost:** Supports `mtkUniform`, `mtkLinear1D`, `mtkPolynomial1D`, `mtkTable1D`, `mtkMap2D`; `mpmRelative` (scale-invariant, maximizes throughput) or `mpmAbsolute`; rectangular margin or circular clear-aperture ROI. Cost combines weighted `RMS%`, `PV%`, `MinTransmission` penalty, gentle flux tie-breaker, and second-difference smoothness regularization, with hard clamping of `MinFeatureWidthMm` and `FrameMarginMm`.
- **Solvers:**
  - Orbit/scan (`mskSlitProfile`), rotation (`mskPolarProfile`, with radial variance reduction), and 2D contour (`mskRadialContour`): Stage-1 damped multiplicative ratio deconvolution (15–25 iterations) + Stage-2 multi-scale Powell/coordinate refinement via exact packet replay.
  - Free-form 2D static (`mskGrid2D`): Sparse transfer-matrix FISTA regularized least squares + morphological min-feature filter + Marching Squares contour extraction.
- **Step-4 verification:** Independent-seed full-MC forward pass with compiled SDF masks installed, reporting both Replay-Predicted and Full-MC-Verified `PV%`, `RMS%`, `MeanThicknessA`, and `Transmission%`.

### 3.4 CAD Fabrication Export and Import
- **DXF R12 (1:1 mm):** Layers `MASK_CONTOUR`, `OUTER_RING`, `MOUNT_HOLES` (bolt circle), and `REFERENCE` (`+u/+v` axes + alignment notch).
- **SVG (1:1 mm):** Filled plate + cutout + bolt holes + orientation marker + scale bar + summary text.
- **CSV:** Tabulated parametric knots and closed polygon loops.
- **Import:** Reads CSV, SVG (`polygon`/`polyline`/`circle`/`rect`/`path` M/L/H/V/Z), and DXF (`LWPOLYLINE`/`POLYLINE`/`CIRCLE`) into `mskPolygon` for forward simulation.

---

## 4. Engineering Decisions
1. **Carousel & multi-source alignment:** When designing per-chimney or shared-shutter masks on a multi-flange carousel with fixed rotary shutter angle, the optimizer automatically parks the rotary shutter at each selected source's flange azimuth (and parks the holder there if `cmmFixed`, while preserving `cmmContinuousOrbit` / `cmmTrajectory` scanning). In `srmCosputter`, multi-source optimization defaults to per-source matching (preserving stoichiometry), with an optional combined-thickness toggle. `mmSourceChimney` masks apply only to source `k`'s batch in `srmSequential` so colocated sources (such as Demo 03 W/B4C) do not block each other.
2. **Outer-rim blocking (`BlockOutsideOuterRadius`):** Defaults to `False` on `mmSourceChimney` and rotary `mmShutter` (chimney wall / shutter disk handle outer occlusion) and `True` (full chamber baffle) on `mmStandaloneZ` and standard `mmShutter` so wide rays cannot leak around the plate.
3. **Resputtering, reactive films, sheath bias, and GPU buffers:** GPU `MaxMaskPackets` (2M) is partitioned equally across active sources with per-source hit rescaling. Replay supports signed resputtering weights scaled by unmasked `VmEff` (freezing unmasked `ThetaO`/`ThetaN` during replay) and subtracts unmasked sheath ion-bias etch when `IncludeIonBiasResputtering = True`; Step-4 verification runs the full transport + sheath pipeline.
4. **Sharp mask edges (`StaticFilterMode`):** Active masks automatically disable `IsAxisymmetricStaticBatch` and adaptive Whittaker smoothing (`StaticTargetHits = 0`, matching `BladeEnabled`) so mask penumbra is never artificially blurred.
5. **Uniform sign and mount rules:** `+ZOffsetMm` always moves toward the target; `mmSourceChimney` works even when `ChimneyEnabled = False` (with a warning); `mpmAbsolute` keeps `DepositionTimeSec` fixed and warns if unmasked flux is below target.
6. **Support struts & CAD persistence:** `mpShadowBlocker` radial struts compile directly into the SDF so the optimizer compensates for strut shadows. Bolt-circle, flange, and notch settings persist per mask in `.pvdx`.
