# Changelog

All notable changes to `PVDCalc` are documented in this file.

## [1.1.1] - 2026-12-31

### Changed
- **Two-Collision Backward-Recoil Thompson Cutoff (CPU & GPU Parity):**
  - Replaced the single-knock-on forward energy cutoff $E_{\max} = \gamma E_{\text{ion}} - U_s$ with the normal-incidence two-collision backward-recoil kinematic limit (`ComputeBackwardRecoilEmaxEv` in `PVDCalc.TargetBCA.pas`, mirrored in the host setup and HLSL reactive multi-ion branch of `PVDCalc.GpuTransport.pas`): $k_{\text{back}} = 0.25\,\gamma$ for $M_t \le M_i$ and $\max(0.25\,\gamma, \gamma(1 - \gamma))$ for $M_t > M_i$, reducing unphysical high-energy tails (e.g., `C` @ `450 V` mean `23.8 → 12.7 eV`, `Emax` `312.5 → 72.6 eV`; `Si` @ `500 V` mean `20.4 → 12.3 eV`, `Emax` `480.1 → 116.5 eV`).
  - Synced Eq. (A.6) in `Help/physics-reactive-target.html`.
- **Hardened LAMMPS `deposit_stream.in` Export Defaults:**
  - Increased default `STEPS_PER_IMPACT` from `200` to `1000`, added `overlap 2.0 maxtry 50` to `create_atoms`, bounded `dt_min` to `1.0e-5` in `fix dt/reset`, and documented `Z_RELEASE_A` / `sim_box zhi` clearance above the growing film surface (`PVDCalc.LammpsExport.pas`, `Help/calibration-and-lammps.html`).

### Fixed
- **Target Material ComboBox (`C` expanding into `Cu`):**
  - Disabled `AutoComplete` on `cmbSrcMaterial` (`src/gui/frm_Main.dfm`), filtered out gas entries (`Ar`, `O2`, `N2`), sorted solid target symbols with `TIStringComparer.Ordinal` (`src/gui/frm_Main.pas`), and switched `LoadSelectedSourceToUI` to exact `Items.IndexOf` lookup. Added regression test `TestTargetMaterialCNotAutocompletedToCu` (`tests/Test.GuiMainForm.pas`).
- **LAMMPS Mixed-Style `next` Error in `deposit_stream.in`:**
  - Split `next v_sp v_vx v_vy v_vz i_imp` into separate `next v_sp v_vx v_vy v_vz` (`file`-style) and `next i_imp` (`loop`-style) statements so stock LAMMPS executes without `All variables in next command must have same style` (`PVDCalc.LammpsExport.pas`, `tests/Test.ProjectLammpsIO.pas`).
- **GPU Reflected-Gas Energy Lower Clamp Parity:**
  - Aligned `skReflectedGas` `MeanFrac` lower clamp in `PVDCalc.GpuTransport.pas` from `0.08` to `0.02` to match `SampleReflectedEnergyEv` in `PVDCalc.TargetBCA.pas`.

### Verification
- Full Win64 Debug/Release build (`build.cmd`): exit code `0`.
- Automated DUnitX suite (`tests\run_tests.cmd`): `151/151` tests passed (`0` failed, `0` errored, `0` FastMM5 memory leaks).
- MCP stdio smoke harness (`smoke\session.ps1`): passed across all `15` registered tools.
- Live stock `lmp.exe` check on exported `deposit_stream.in`: exit code `0`, `0` errors.

## [1.1.0] - 2026-12-24

### Added
- **Planar Proximity & Shadow Mask Design Subsystem:**
  - Mask data model, signed-distance-field (SDF) compiler, and Marching Squares contour extraction (`PVDCalc.Mask.pas`), plus DXF, SVG, and CSV CAD export/import (`PVDCalc.MaskCAD.pas`).
  - CPU and Direct3D 11 GPU planar mask SDF ray-tracing and partitioned crossing-packet recording (`PVDCalc.TransportMC.pas`, `PVDCalc.GpuTransport.pas`).
  - Exact trajectory-replay inverse mask optimizer (`PVDCalc.MaskOpt.pas`) and backward-compatible `masks` / `mask_design` `.pvdx` schema (`PVDCalc.ProjectIO.pas`).
  - Full front-end integration: `PVDCalcCLI.exe mask-design` and masked `calc`, MCP `design_mask` and `export_mask` tools (`15` tools total, exercised in `smoke/session.ps1`), and the desktop GUI `Mask Design` tab with 2D/profile plots and 3D chamber mask overlay.
- **Native APS `.depo.json` Snapshot Importer:**
  - Added `LoadAdsDepoJsonRecipe` and `LoadAdsDepoJsonTelemetry` (`PVDCalc.AdsTelemetry.pas`) supporting schema-2 `deposition-snapshot` JSON recipes, `sources[].targetToSubstrateDistanceMm` lift inference, Torr-to-mTorr and mA-to-A unit normalization, and automatic sibling `.tsv` loading, wired into `LoadAdsRecipeAuto`, `LoadAdsTelemetryFile`, `ExtractReactiveHysteresisPoints`, and `PVDCalc.LFPSO.pas` (legacy `.dsc`/`.log` remain supported for historical archive replay).
- **Ceramic `Si3N4` Compound Target & Gaseous-Component Molar-Volume Parity:**
  - Added `Si3N4` to `data/materials.json` (`14` entries) and `CompoundDepositingMetalFraction` (`PVDCalc.Materials.pas`) across CPU, GPU, mask packets, and LFPSO resputtering.
- **RF Bulk-Plasma Oscillation & Sheath CX-Neutral Resputtering:**
  - Added `plasma.rf_Vp_amplitude_V` (`13.56 MHz` bulk-plasma rectification $\bar{V}_p = V_{p0} + T_e \ln I_0(V_{\text{rf,p}}/T_e)$, insulating dielectric capacitive divider, bimodal width, and clamped electron saturation in `PVDCalc.SheathBipolar.pas`).
  - Added fast sheath charge-exchange neutral (`Ar`, `O2`, `N2`) resputtering in `ComputeSheathResputterFluxForFilm` (`PVDCalc.LFPSO.pas`).
- **Two-Stage Bare-Substrate Etching & Sub-Monolayer Nucleation Barrier:**
  - Added `substrate.allow_substrate_etching` and `substrate.substrate_material_symbol` across `ProjectIO`, CPU/GPU transport post-pass, and `LFPSO` sheath resputtering, including non-volatile nucleation-blockade physics on bare substrates and reactive stoichiometry-preserving sequential underlayer passivation.

### Fixed
- Upgraded `PVDCalc.McpTools.pas` and `PVDCalc.GuiWorker.pas` from single-source `ApplySheathIonResputteringToMap` to multi-source `ApplySheathResputteringForProject` for CLI/LFPSO parity.
- Fixed `ComputeSmoothNonUniformityPct` (`PVDCalc.LFPSO.pas`) `MaxVal` initialization (`-1.0e30`) to handle negative etched thickness maps safely.

### Verification
- Full Win64 build (`build.cmd`): `0` project compiler warnings.
- Automated DUnitX suite (`tests\run_tests.cmd`): `149/149` tests passed (`0` failed, `0` errored, `0` FastMM5 memory leaks).
- MCP stdio smoke harness (`smoke\session.ps1`): `14/14` checks passed across all `15` registered tools.

## [1.0.1] - 2026-12-22

### Changed
- Genericized static desktop GUI labels, hints, file dialog filters, and preset status/log messages (`New Preset`, `Carousel & Rotary Shutter`, `Import Sources.xml...`, `Chamber Sources XML (*.xml)`) and synced matching `F1` Help manual menu references while keeping `.pvdx` preset and demo configurations unchanged.
- Reworked `README.md` layout, coupled-pipeline overview, installation verification instructions, and citation metadata for public GitHub distribution.

### Fixed
- Aligned MCP server (`PVDCalcMCP.exe`) non-reactive `calc_flux` and `export_lammps` source state initialization with CLI and GUI via `BuildNonReactiveSourceState` (applying Yamamura–Tawara voltage yield scaling $Y(V_d)/Y(500)$ and `P / I` discharge voltage derivation), with regression coverage in `Test.McpToolsV8.pas`.

## [1.0.0] - 2026-12-20

First public release of `PVDCalc`, an open-source, pure Embarcadero Delphi 13 Win64 magnetron sputtering simulator.

### Added
- **Core Physics Engine (VCL-free):**
  - Generalized multi-gas reactive Berg target model (`PVDCalc.BergReactive.pas`) for oxides (`SiO2`, `TiO2`, `Al2O3`), nitrides (`TiN`, `Si3N4`, `AlN`, `BN`, `CNx`), and competitive `Ar + O2 + N2` oxynitrides on the `(theta_O, theta_N)` simplex, with voltage-dependent metallic yield scaling (`yield_voltage_exp`).
  - Multi-species racetrack and BCA emitter (`PVDCalc.TargetBCA.pas`) with parametric Gaussian and imported `Magpylib`/`FEMM` B-field CSV racetracks, elemental compound emission (e.g., `B` and `C` for `B4C`), Thompson/Yamamura angular/energy distributions, Eckstein reflected neutrals recalibrated against `TRIM.SP`, cathode-fall negative ions (`O-`, optional `CN-`), and non-reactive `ComputeYamamuraYieldScale` / `BuildNonReactiveSourceState` helpers.
  - 3D screened-potential (`ZBL` / `Kr-C`) gas transport (`PVDCalc.ScatteringZBL.pas`, `PVDCalc.Geometry.pas`, `PVDCalc.TransportMC.pas`) with thermal gas targets, Rossnagel rarefaction, solid target-disk redeposition absorption, `10,000`-collision / `100,000`-step caps, moving linear blade kinematics (`0.3 mm` gap), rotary carousel/chimney/shutter geometry, and `static`/`rotate` substrate modes.
  - Direct3D 11 HLSL compute shader backend (`PVDCalc.GpuTransport.pas`) with automatic CPU self-check verification, fallback, 3D MD probe accumulation, and matching target-disk redeposition absorption.
  - Bipolar substrate bias and sheath solver (`PVDCalc.SheathBipolar.pas`) covering negative DC, floating/RF capacitive glass substrates, pulsed-DC, positive electron-collecting sheaths (Regime 3a), global anode lock (Regime 3b), 1D resonant charge-exchange MC, and optional ion-bias resputtering.
- **Calibration, Optimization & Export:**
  - Hybrid Lévy-Flight PSO inverse chamber calibration (`fit`), NNLS/QP linear-blade trajectory (`blade_ramp`), and multi-objective process setpoint optimization (`process_setpoints`) via `PVDCalc.LFPSO.pas`.
  - ADS `.dsc`/`.rcpx` recipe, ADS telemetry log, Profilm 3D ASCII, and `X-Ray Calc 3` `.xrcx` ZIP importers (`PVDCalc.AdsTelemetry.pas`).
  - Versioned `.pvdx` project format and **LAMMPS**/`LEdit` arrival package export (`PVDCalc.ProjectIO.pas`, `PVDCalc.LammpsExport.pas`) using canonical **Å** units and geometric bin centers (`EnergyBinCenterEv`) on logarithmic energy grids.
- **Front-Ends, Documentation & Packaging:**
  - Headless CLI (`PVDCalcCLI.exe`) with `validate`, `reactive`, `calc`, `fit`, `optimize`, `export-lammps`, and `gui` commands, plus `truncated_particles` / `truncated_particle_fraction` reporting in `summary.json`.
  - Stdio JSON-RPC 2.0 MCP server (`PVDCalcMCP.exe`) exposing `13` sandboxed tools and async job management, with end-to-end smoke test (`smoke/session.ps1`).
  - Native Win64 VCL desktop GUI (`PVDCalc.exe`) with 3D chamber preview, thickness/flux heatmaps, sheath/EAD/reactive plots, background LFPSO fitting/optimization, `6` curated `.pvdx` demo projects, and `F1` offline HTML manual (`Help/`).
  - Inno Setup 6 single-file Win64 installer (`installer/PVDCalcSetup.iss`, `installer/build-installer.ps1`).

### Verification
- Automated DUnitX test suite (`V1`–`V8`, GUI/CLI/Help, GPU/CPU parity, FastMM5 zero memory leaks).
- External benchmarked against live `SiMTRA v2.2` (3D ZBL transport & runtime), live `RSD2013 v3` (reactive hysteresis), `TRIM.SP` / Yamamura–Tawara data, Lieberman & Baalrud sheath theory, and ADS experimental telemetry and XRR multilayer rates.
