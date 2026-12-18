# PVDCalc — Pure Delphi 13 Win64 Written Design Specification

> **TL;DR:** `PVDCalc` is a free, open-source, 100% Pure Embarcadero Delphi 13 Win64 magnetron sputtering simulator modeled on **X-Ray Calc 3** and **TriboContact**. It couples reactive target physics, 3D ZBL/Kr-C gas transport, moving-blade kinematics, bipolar **substrate** sheaths, and LFPSO inverse calibration on C310 ADS to generate LVF thickness maps and **LAMMPS** arrival packages.

**Status:** Approved (with `O2` + `N2` Reactive Parity, `2026-12-18`) — Ready for Plan 1 Execution Review  
**Repository Target:** `D:\DelphiProjects\PVDCalc\`  
**Research & Calibration Data:** [`D:\ResearchProjects\Sputter-Simulation\`](file:///D:/ResearchProjects/Sputter-Simulation/README.md)  
**Project Size:** Full Project (`PVDCalc.groupproj` — Win64 VCL GUI + CLI + stdio MCP Server + DUnitX V&V Suite)

---

## 1. Intent and Why

Commercial magnetron sputter-transport software such as **SIMTRA** locks essential capabilities behind expensive annual licenses. Those binaries remain closed, static, neutral-only, and detached from real chamber telemetry.

`PVDCalc` replaces paid transport tools with an open-source, single-toolchain Delphi 13 application modeled on **X-Ray Calc 3** ([CLAUDE.md](file:///D:/DelphiProjects/X-RayCalc/X-RayCalc3_Working/CLAUDE.md)) and **TriboContact** ([AGENTS.md](file:///D:/APS/TriboContact/AGENTS.md)). It connects machine setpoints directly to the **substrate** arrival state using real C310 ADS (`CSMIC Sputter`) experimental grounding.

Two immediate laboratory workflows drive version 1:

1. **Dual-Sided `Si/SiO2` Linear Variable Filter ([LVF](file:///D:/ResearchProjects/LVF/README.md)):** Predict 3D thickness ramps, gas-scattered penumbra beneath a moving `15 mm` linear blade (`Δz = 0.3 mm`), reactive `Ar + O2` stability, and arrival-energy stress proxies (`E_dep`, `P*`) guiding `< 40 µm` bow control on `0.5 mm` glass **substrates**.
2. **Upstream Boundary Conditions for LAMMPS ([WB4C-MD](file:///D:/ResearchProjects/WB4C-MD), `Ru/C`, `Cu/Ru`, `Si/SiO2`, `TiN`/`Si3N4`/`BCN`):** Generate calibrated species fluxes $\Gamma_s(x, y)$, neutral-to-ion ratios $J_i / J_n$, bipolar bias effects, and joint energy-angle distributions $f_s(E, \theta, \phi)$ across inert, oxide, nitride, and oxynitride discharges ready for **LAMMPS** and [LAMMPS_Editor](file:///D:/APS/LAMMPS_Editor/AGENTS.md).

---

## 2. Goals, Non-Goals, and Anti-Goals

### 2.1 Version 1 Goals
- Deliver a free, open-source (**MIT** license proposed as default call; author may switch to GPLv3) standalone Windows 64-bit suite with zero external compiler or runtime dependencies.
- Finish a `10^6`-particle 3D forward transport run in `< 50 ms` on a multi-core CPU (`Ryzen 9 9950X3D`), and support optional zero-dependency D3D11 HLSL compute shaders (`d3dcompiler_47.dll`) for `10^7–10^8` batches and LFPSO swarms.
- Model five concurrent arriving species families: sputtered target neutrals ($\text{M}^0$, elemental compound atoms `O`, `N`, `B`, `C`), reflected energetic neutrals ($\text{Ar}^0_{\text{refl}}$ plus dissociatively reflected $\text{O}^0_{\text{refl}}$ and $\text{N}^0_{\text{refl}}$), positive plasma ions ($\text{Ar}^+, \text{M}^+, \text{O}_2^+, \text{O}^+, \text{N}_2^+, \text{N}^+$), cathode-accelerated negative ions ($\text{O}^-$ in `O2`; zero unbound atomic $\text{N}^-$ and optional $\text{CN}^-$ for carbon/B4C in `N2`), and sheath charge-exchange (CX) neutrals.
- Include generalized multi-gas Berg reactive target/wall poisoning hysteresis (`Ar + O2` oxides, `Ar + N2` nitrides, and competitive `Ar + O2 + N2` oxynitrides) from day one.
- Include a bipolar **substrate** bias and sheath solver covering negative bias ($V_{\text{bias}} < V_p$), floating/capacitive insulating glass **substrates**, and positive bias ($V_{\text{bias}} > 0$, both softened ion sheath and electron-collecting ion repulsion).
- Provide inverse hardware calibration (`fit_chamber` via LFPSO) against C310 ADS `.log`/`.tsv` telemetry, `(p, d)` lift sweeps, `Profilm 3D` scans, and `.xrcx` XRR fits.
- Ship three synchronized front-ends over one VCL-free core: Win64 VCL GUI (`PVDCalc.exe`), headless CLI (`PVDCalcCLI.exe`), and stdio JSON-RPC 2.0 MCP server (`PVDCalcMCP.exe`), plus a DUnitX V&V suite (`PVDCalcTests.exe`).
- Reserve an extensible source enum (`TPvdSourceKind = (pskMagnetron, pskEvaporator)`) in the `.pvdx` schema so future v2 support for C310's thermal/e-beam evaporator keeps backward compatibility.

### 2.2 Non-Goals (Out of Scope for Version 1)
- Atomistic MD or KMC thin-film growth and intrinsic Stoney stress-bow solving inside `PVDCalc` (v1 outputs $E_{\text{dep}}$ and $P^*$ stress proxies; film growth and stress stay in **LAMMPS** or empirical calibration).
- Linear **substrate** scanning or multi-cathode rotary carousel transit (v1 supports `static` and in-plane `rotate` **substrate** modes; carousel/linear stage scanning is deferred to v2).
- Proprietary binary `Profilm 3D` (`.fibps`) decoding and legacy binary `v2_bin` `.xrcx` decoding (v1 imports ASCII `.csv`/`.tsv`/`.xyz` profiler exports and `X-Ray Calc 3` v3 JSON `.xrcx` files).
- Full 3D self-consistent PIC-MCC plasma solving (replaced by fast reduced plasma/sheath scaling coupled to 3D transport and calibrated against ADS).
- Embedded 3D finite-element magnetostatics (import radial/2D $B$-field profiles from `Magpylib` or `FEMM`, or fit parametric racetrack widths).
- Thermal or e-beam evaporation physics execution (schema slot reserved for v2; `calc_flux` returns structured error `source_kind_not_implemented` in v1).

### 2.3 Anti-Goals (Unacceptable Outcomes)
- Requiring Rust, C++, Python, CUDA Toolkit, or `.NET` to compile or run `PVDCalc`.
- Forward-only toy defaults that ignore C310 ADS telemetry, gas rarefaction, or insulating glass floating potentials.
- Blocking the VCL GUI thread during Monte Carlo transport or LFPSO fitting.
- Creating VCL controls dynamically at runtime, using legacy `TImageList`, or leaving FastMM5 memory leaks.

---

## 3. Constraints and Mandatory Rules

### 3.1 Toolchain and Delphi 13 Rules
- Target **Embarcadero Delphi 13** (`Studio\37.0`, `dcc64.exe`, MSBuild `/t:Build /p:Platform=Win64`; `/t:Make` is forbidden).
- Keep `src/core/` 100% free of `Vcl.*` units so CLI, MCP, and DUnitX link the identical physics engine as the GUI.
- Define all VCL controls in text `.dfm` files. Never create VCL controls at runtime.
- Use `TImageCollection` + `TVirtualImageList` for all icons. Never use `TImageList`.
- Set `AlignWithMargins := True` whenever `Align` is set.
- Set `BorderOuter := fsFlatRounded` (`uses RzCommon`) on Raize container controls (`TRzPanel`, `TRzGroupBox`, `TRzToolbar`, `TRzStatusBar`, `TRzSplitter`), and set `Transparent := True` on Raize controls that expose `Transparent` under VCL styles.
- Pair every object `Create` with `try / finally / Free`. Verify zero leaks with `FastMM5` in Debug builds.
- Preserve CRLF line endings and UTF-8/BOM consistency across `.pas`, `.dpr`, and `.dfm` files.
- **Strict Code Comment Policy:** Comments are prohibited by default; every comment must prove its right to exist.

### 3.2 Canonical Internal Solver Units and Coordinates
Convert all UI, JSON, and file boundary inputs (`nm`, `mTorr`, `Pa`, `deg`, `mA`) into strict internal units inside `PVDCalc.Types.pas` and `PVDCalc.ProjectIO.pas`:

| Quantity | Internal Unit | Boundary Units Supported |
|---|---|---|
| Chamber lengths, lifts, blade gap, coordinates | `mm` | `mm`, `cm`, `m`, `µm` |
| Film thickness, deposition rate (`Å/s`), tolerances | **Å** (`1 nm = 10 Å`) | **Å**, `nm` |
| Kinetic energy, binding energy $U_s$, electron temp $k_B T_e$ | `eV` | `eV`, `K` (for $T_g$) |
| Potentials ($V_d, V_p, V_f, V_{\text{bias}}$) | `V` | `V` |
| Currents, fluxes | `A`, `atoms / (mm^2 * s)` | `mA`, `A`, `atoms / (cm^2 * s)` |
| Background gas number density $n_g$ | `mm^-3` | `mTorr`, `Pa`, `sccm` |
| Angles ($\theta$ from surface normal, azimuth $\phi$) | `rad` | `deg` |

**Coordinate Frame:** World chamber frame $(X, Y, Z)$ has the **substrate** center at $(0, 0, 0)$ with **substrate** inward normal along $-Z$ (particles arrive traveling toward $-Z$, so arrival polar angle $\theta = \arccos(-v_z / |\mathbf{v}|) \in [0, \pi/2]$). Each magnetron source $k$ carries a 3D pose `(CenterX, CenterY, LiftZ, TiltTheta, TiltPhi)` in `mm` and `rad`, supporting both on-axis (`d = 60–180 mm`) and tilted confocal ADS geometries.

### 3.3 MultilayerLab Domain Rules
- Use **`substrate`** for bare base plates/wafers/slides and **`specimen`** for coated samples across all code, docs, UI labels, and JSON fields.
- Run all X-ray mirror validation cases (`W/B4C`, `Ru/C`, `W/Si`, `Cu/Ru`) on **glass substrates** using **`DC_B` only** (never RF).
- Enforce verified ADS telemetry hygiene inside `PVDCalc.AdsTelemetry.pas`: for `DC 4001 A` (`L3_36`), column `24` stores Voltage in `V` and column `25` stores Current in `mA`; map `MFC_N21`/`MFC_N22` gas-species flags (`is_O2`, `is_N2`) to distinguish oxide runs from nitride runs.
- Never store raw measured data or large computed outputs inside `D:\DelphiProjects\PVDCalc\`. Read calibration datasets from `D:\ResearchProjects\Sputter-Simulation\raw\`, [`D:\ResearchProjects\LVF\`](file:///D:/ResearchProjects/LVF/README.md), and [`D:\ResearchProjects\Process-Scene-JEPA\`](file:///D:/MultilayerLab/Projects/Process-Scene-JEPA/README.md) by absolute path, and write computed runs to `D:\ResearchProjects\Sputter-Simulation\computed\`.

---

## 4. Approaches Considered and Selection

| Approach | Summary | Trade-Offs | Decision |
|---|---|---|---|
| **Option 1a: Hybrid Rust + GPU DLL + Delphi UI** | Rust/CUDA or `wgpu` C-ABI DLL called from Delphi VCL | High GPU throughput, but adds a second compiler toolchain, FFI marshaling bugs, and external build complexity. | Rejected |
| **Option 1b: 100% Pure Delphi 13 Win64 + D3D11 HLSL** | Native Win64 Object Pascal multi-threaded core + optional embedded D3D11 HLSL compute shader (matching `X-RayCalc3`) | Single compiler (`dcc64.exe`), zero external runtime dependencies, `~15–30 ms` for `10^6` particles on CPU, GPU opt-in with CPU double-precision rescore, direct reuse of lab VCL/LFPSO/MCP patterns. | **Selected by User** |
| **Option 2: Pure `.NET 10` C#** | C# core + `ILGPU`/`ComputeSharp` + WinForms/Avalonia | Shares parsers with `APS.System`, but user prefers pure Delphi parity with `X-RayCalc3`, `TriboContact`, and `LAMMPS_Editor`. | Rejected |
| **Option 3: Rust + Python + Tauri** | Cross-platform Rust/Python core with WebView UI | Strong Linux ecosystem, but diverges from native Delphi desktop standards across the lab's standalone simulation tools. | Rejected |

---

## 5. Decided Architecture and Physics Specification

### 5.1 Repository and Project Group Layout (`D:\DelphiProjects\PVDCalc\`)

```text
D:\DelphiProjects\PVDCalc\
  PVDCalc.groupproj            IDE group (GUI -> CLI -> MCP -> Tests)
  PVDCalc.dproj                Win64 VCL GUI -> out\bin\PVDCalc.exe
  PVDCalcCLI.dproj             Win64 CLI     -> out\bin\PVDCalcCLI.exe
  PVDCalcMCP.dproj             Win64 MCP     -> out\bin\PVDCalcMCP.exe
  build.cmd                    Clean Win64 Release/Debug MSBuild + Help/data staging
  src\
    core\                      100% VCL-free Object Pascal physics & IO units
      PVDCalc.Types.pas        Canonical records, enums (TPvdSourceKind), constants
      PVDCalc.Materials.pas    Element/compound DB (M, Z, U_s, rho, gamma_SEE, oxide & nitride M_x R_y)
      PVDCalc.Geometry.pas     Analytic 3D primitives (chamber, chimney, shutter, holder, moving blade)
      PVDCalc.BergReactive.pas Generalized M_x R_y & co-reactive (O2 + N2) steady-state and ODE Berg model
      PVDCalc.TargetBCA.pas    Racetrack emitter: M^0, Ar^0/O^0/N^0 reflected, O^- / CN^- negative ions
      PVDCalc.ScatteringZBL.pas 256x256 Gauss-Mehler ZBL/Kr-C LUTs (Ar/O2/N2) + O^-/CN^- stripping
      PVDCalc.TransportMC.pas  Lock-free multi-threaded 3D MC + Rossnagel rarefaction + blade kinematics
      PVDCalc.GpuTransport.pas Optional D3D11 HLSL compute shader + CPU reference self-check
      PVDCalc.SheathBipolar.pas Negative/floating/capacitive/positive substrate sheath & CX MC
      PVDCalc.LFPSO.pas        LFPSO global inverse fitter + RescoreBestOnCpu
      PVDCalc.AdsTelemetry.pas ADS .log/.tsv/.dsc/.rcpx parser (with L3_36 hygiene) & Profilm/XRR readers
      PVDCalc.LammpsExport.pas Tabular EAD CDFs + LAMMPS script + synchronized LEdit variable headers
      PVDCalc.ProjectIO.pas    Versioned .pvdx JSON loader/saver
    cli\                       PVDCalc.CliRunner.pas
    mcp\                       PVDCalc.McpServer.pas, PVDCalc.McpTools.pas, PVDCalc.McpJobs.pas
    gui\                       frm_Main.pas/.dfm, frames (Chamber3D, FluxMap, SheathView, FitView), worker
  tests\                       PVDCalcTests.dproj (DUnitX Win64), run_tests.cmd, V1..V8 benchmarks
  data\                        materials.json, default_ads_c310.pvdx
  docs\superpowers\specs\      Design specifications
  Help\                        Offline HTML User Manual and Physics Reference
  installer\                   Inno Setup 6 script (PVDCalcSetup.iss)
```

### 5.2 Module A — Magnetron Racetrack and Reactive Target Source (`BergReactive` + `TargetBCA`)

1. **Racetrack Emission Distribution $J_i(r)$:**
   - Supports either an imported UTF-8 CSV/TSV $B$-field table from `Magpylib` or `FEMM`—1D `(r_mm, Br_mT, Bz_mT)` or 2D `(r_mm, z_mm, Br_mT, Bz_mT)`, with unit header supporting `mT` (default), `T`, or `G`—or a parametric annular Gaussian $J_i(r) \propto \exp[-(r - r_0)^2 / (2\sigma_r^2)]$ for LFPSO fitting.
   - Total target ion current splits as $I_i = I_d / (1 + \gamma_{\text{SEE}}(\theta_t))$, where $\gamma_{\text{SEE}}(\theta_t) = (1-\theta_t)\gamma_m + \theta_t\gamma_c$.
2. **Generalized Multi-Gas Berg Reactive Target-and-Wall Balance (`PVDCalc.BergReactive.pas`):**
   - Solves steady-state hysteresis sweeps ($Q_{\text{O2}}$ and $Q_{\text{N2}}$ up/down) and time-dependent ODE transients for arbitrary compound stoichiometry $\text{M}_{x_g}\text{R}_{y_g}$ (`SiO2`, `TiO2`, `Al2O3`, `WO3`, `TiN`, `Si3N4`, `AlN`, `BN`, `CNx`, `CrN`, `WNx`) across single-gas (`Ar + O2`, `Ar + N2`) and competitive oxynitride (`Ar + O2 + N2`) mixtures.
   - Tracks target and wall coverages $(\theta_{t,\text{O}}, \theta_{t,\text{N}})$ and $(\theta_{w,\text{O}}, \theta_{w,\text{N}})$ on the simplex $\theta_{\text{O}} \ge 0,\ \theta_{\text{N}} \ge 0,\ \theta_{\text{O}} + \theta_{\text{N}} \le 1$, using the generalized stoichiometric chemisorption factor $(2 x_g / y_g)\,\alpha_{t,g} F_g (1 - \theta_{t,\text{O}} - \theta_{t,\text{N}})$ for each reactive gas $g \in \{\text{O}_2, \text{N}_2\}$ plus optional oxide-over-nitride site displacement when both gases flow.
   - Blends cathode voltage, secondary-electron yield, and effective sputter yield across metallic, oxide, and nitride states: $V_d(\theta_{t,\text{O}}, \theta_{t,\text{N}}) = (1 - \theta_{t,\text{O}} - \theta_{t,\text{N}})V_{\text{metal}} + \theta_{t,\text{O}}V_{\text{oxide}} + \theta_{t,\text{N}}V_{\text{nitride}}$. In `cosputter` mode, reactive gas consumption sums across all active targets.
3. **Multi-Species Target Birth Sampler (`PVDCalc.TargetBCA.pas`):**
   - **Compound targets (such as `B4C`) and sputtered target neutrals:** Compound targets and poisoned surface layers always emit separate stoichiometric elemental species (`B` and `C` for `B4C`; `Si`, `O`, and `N` for oxidized/nitrided `Si`) with true atomic mass $M$, binding energy $U_s$, and distinct ZBL scattering tables—never an averaged pseudo-species. Each elemental species draws energy from the Thompson distribution $f(E) \propto E / (E + U_s)^3$ up to ZBL cutoff $E_{\max} = \gamma E_{\text{ion}} - U_s$, with Yamamura polar angle $\cos^\alpha \theta$.
   - **Reflected working-gas and dissociatively reflected reactive neutrals ($\text{Ar}^0_{\text{refl}}$, $\text{O}^0_{\text{refl}}$, $\text{N}^0_{\text{refl}}$):** Samples Eckstein/Biersack particle and energy reflection fits $R_N(\mu, E_{\text{proj}})$ and $R_E(\mu, E_{\text{proj}})$ ($\mu = M_t / M_{\text{proj}}$). Incoming molecular ions ($\text{N}_2^+$ and $\text{O}_2^+$ at $e V_d$) dissociate on impact into two atoms at $\tfrac{1}{2} e V_d$ each; because $M_{\text{N}} = 14.007\text{ u}$ is light ($\mu = 2.0$ on `Si`, `3.4` on `Ti`, `13.1` on `W`), dissociative reflection generates a major `20–250 eV` fast $\text{N}^0_{\text{refl}}$ flux even on light-to-medium targets.
   - **Cathode-fall negative ions ($\text{O}^-$ and optional $\text{CN}^-$; zero unbound atomic $\text{N}^-$):** Emits atomic $\text{O}^-$ ($\text{EA} = +1.46\text{ eV}$) from oxidized fraction $\theta_{t,\text{O}}$ with yield $\eta_{\text{O}^-}$ along target normal at $E_0 = e V_d + E_{\text{birth}}$. Because atomic $\text{N}^-$ is unbound ($\text{EA} \approx -0.07\text{ eV} < 0$), pure metallic/Si nitride targets emit strictly zero atomic $\text{N}^-$ ($\eta_{\text{N}^-} = 0$). Carbon-bearing targets (`C`, `B4C`) in `Ar + N2` optionally emit molecular $\text{CN}^-$ ($\text{EA} = +3.86\text{ eV}$) when configured via `nitride_neg_ion_species = "CN-"` in `materials.json`.

### 5.3 Module B — 3D Multi-Species Gas Transport and Moving Kinematics (`ScatteringZBL` + `TransportMC`)

1. **Screened Collision Tables (`PVDCalc.ScatteringZBL.pas`):**
   - At setup, precompute a `256 × 256` bilinear lookup table of center-of-mass scattering angle $\chi(E_{\text{cm}}, b / b_{\max})$ for each `(projectile, background gas)` pair across the multi-gas mixture (`Ar`, `O2`, `N2`) via Gauss-Mehler quadrature of the universal ZBL (default) or Kr-C screened Coulombic potential.
   - Sample collision partners across `p_Ar`, `p_O2`, and `p_N2` weighted by $n_g(z)\,\sigma_{\text{tot}, s, g}(E_{\text{cm}})$ (at minimum deflection angle $\chi_{\min} = 1^\circ$, verified against $0.5^\circ$ in `V3`), guarding `p_total = 0` cleanly as infinite mean free path.
   - Draw thermal 3D Maxwellian background gas partner velocities $\mathbf{v}_g$ at local gas temperature $T_g(z)$ before transforming to center-of-mass frame.
   - Apply collisional electron detachment for negative ions ($\text{O}^-$ and $\text{CN}^-$) using energy-dependent stripping cross-section $\sigma_{\text{strip}}(E)$: stripped ions convert mid-flight into fast neutrals ($\text{O}^0$ or $\text{CN}^0$) while preserving momentum.
2. **Gas Rarefaction ("Sputtering Wind"):**
   - Compute 1D axial (or 2D cylindrical) gas heating $T_g(z)$ and local density reduction $n_g(z) = p / (k_B T_g(z))$ from the Rossnagel power-deposition balance parameterized by a single calibratable rarefaction coupling factor $\alpha_{\text{raref}}$ (checked iteratively in 2–3 passes during `calc_flux`).
3. **3D Analytic Geometry, Substrate Motion, Multi-Source Mode, and Moving-Blade Kinematics (`PVDCalc.Geometry.pas`, `PVDCalc.TransportMC.pas`):**
   - Analytic ray-primitive intersections for cylindrical chamber wall, magnetron chimney (cylinder/frustum), main rotary shutter disk, holder bezel opening, and **moving linear blade** at $z = \Delta z_{\text{blade}}$ above the **substrate** (`0.3 mm` for LVF).
   - **Substrate motion and multi-source modes:** Supports `substrate_motion = "static"` (mandatory when the linear blade is active, matching C310 LVF interlocks) and `substrate_motion = "rotate"` (exact azimuthal averaging of stationary 2D maps around `(0, 0)`). Multiple entries in `"sources"` run either in `source_mode = "sequential"` (default for multilayers) or `source_mode = "cosputter"` (simultaneous emission into one shared $T_g(z)$ rarefaction field).
   - **Spatial Tallies vs. Point-Probe 3D EADs:** The full `64 × 64` **substrate** grid stores compact scalar moments per species (flux $\Gamma_s$, mean energy $\bar{E}_s$, mean polar angle $\bar{\theta}_s$, stress proxies $E_{\text{dep}}$ and $P^*$). Up to `K` user-selected MD probe coordinates $(x_k, y_k)$ record full 3D $(E, \theta, \phi)$ histograms (`64 × 32 × 36` bins) so memory stays compact (`< 10 MB`).
   - **Flux-to-Thickness Conversion (`h(x, y)` in Å):** Evaluates local **substrate** reactive oxide and nitride fractions $(\theta_{s,\text{O}}(x, y), \theta_{s,\text{N}}(x, y))$ on the simplex from local metal versus oxygen/nitrogen fluxes to interpolate effective film molar volume/density (capturing `Si` vs. `SiO2` / `Si3N4` / `SiOxNy` and `Ti` vs. `TiN` / `TiO2` density ratios under blade penumbra and hysteresis jumps). Applies an optional analytical Yamamura **substrate** resputtering correction (`IncludeResputtering = True` by default for thickness maps and `fit_chamber`), while always exporting un-resputtered *incident* arrival fluxes to **LAMMPS** so MD does not double-count resputtering.
   - **Fast Kinematic Blade Projection (Core LVF Speedup):** Because $\Delta z_{\text{blade}} = 0.3\text{ mm} \ll \lambda_{\text{mfp}} \approx 25\text{--}50\text{ mm}$, particles crossing the open clearance plane $z = \Delta z_{\text{blade}}$ travel ballistically across the final `0.3 mm` gap. `TransportMC` records open-aperture arrival packets $(x_b, y_b, v_x, v_y, v_z, E, \text{species})$ on the blade plane once, then evaluates arbitrary time-dependent blade sweeps $x_{\text{blade}}(t)$ (and optimizes blade speed $v_{\text{blade}}(x)$) in **microseconds** by exact projection $x_{\text{sub}} = x_b + (v_x / |v_z|)\Delta z_{\text{blade}}$ with indicator $x_b > x_{\text{blade}}(t)$. A full time-sliced 3D Monte Carlo verification mode validates this approximation in benchmark `V2`.
4. **Thread Parallelism and Optional D3D11 HLSL Compute (`PVDCalc.GpuTransport.pas`):**
   - Default CPU engine splits particle batches across `TThread` workers with per-thread `Xoshiro256**` PRNG state and lock-free thread-local histograms reduced once at batch end.
   - Optional `UseGPU` mode executes the identical ZBL lookup table and analytic intersections inside an embedded D3D11 HLSL compute shader (compiled via Windows built-in `d3dcompiler_47.dll`, zero extra runtime). Following `X-RayCalc3`, first `Create` self-checks GPU histograms against the double-precision CPU engine on a fixed reference case and falls back to CPU if any tolerance fails; LFPSO always calls `RescoreBestOnCpu`.

### 5.4 Module C — Bipolar Substrate Sheath and Bias Solver (`PVDCalc.SheathBipolar.pas`)

Module C transforms gas-phase arrivals and local plasma ions at the **substrate** plane into final impact distributions under **negative, floating, or positive $V_{\text{bias}}$**:

1. **Local Plasma State at Substrate:**
   - Evaluates local plasma density using a fittable power-law scaling $n_i(r, d, p, P_d) = c_{n_i}\,(P_d / P_0)\,(p / p_0)^{0.5}\,(d_0 / d)^\beta\,\exp[-r^2 / (2\sigma_p^2)]$, electron temperature $T_e$, unperturbed plasma potential $V_{p0}$, and metal ionization fraction $f_{\text{M}^+}$ (all bounded and calibratable via `fit_chamber`, including `sheath_ni_scale` $c_{n_i}$).
   - Partitions positive plasma ions across $\text{Ar}^+$, $\text{M}^+$, $\text{O}_2^+$, $\text{O}^+$, $\text{N}_2^+$, and $\text{N}^+$ using gas partial pressures and configurable dissociation fractions (`f_dissoc_O2`, `f_dissoc_N2`), and computes Bohm flux $\Gamma_i = 0.61\,n_i \sqrt{k_B T_e / M_{\text{eff}}}$ to establish $J_i / J_n$.
2. **Conductive vs. Insulating Substrate Coupling and Waveform Fidelity (`0.5 mm` Glass Support):**
   - **Conductive substrate (DC):** Surface potential equals $V_{\text{surf}} = V_{\text{bias}}$.
   - **Pulsed-DC bias (`bias_freq_kHz`, `bias_duty`, `V_on`, `V_off`):** Because ADS pulse periods (`~25 µs` at `40 kHz`) far exceed ion sheath transit times ($\tau_i \sim 100\text{ ns}$), evaluates duty-weighted two-level superposition: $\text{IED}_{\text{pulsed}} = \text{duty} \cdot \text{IED}(V_{\text{on}}) + (1 - \text{duty}) \cdot \text{IED}(V_{\text{off}})$.
   - **Insulating substrate (`0.5 mm` glass or thick `SiO2`):** Pure DC holder bias enforces zero net DC current ($V_{\text{surf}} = V_f = V_p - \frac{k_B T_e}{2e}\ln(\frac{M_{\text{eff}}}{2\pi m_e})$), and the GUI warns the operator. RF holder bias (`13.56 MHz`) computes capacitive voltage division across $C_{\text{sub}} = \varepsilon_0 \varepsilon_r / h_{\text{sub}}$ and sheath capacitance $C_s$ for effective DC self-bias $V_{\text{dc}}$, and applies the analytical bimodal RF saddle-split width $\Delta E_{\text{RF}}$ around $e(V_p - V_{\text{dc}})$.
3. **Three Bipolar Sheath Regimes (Global Current-Balance Closure):**
   - Let $A_{\text{holder}}$ and $A_{\text{wall}}$ be the biased holder area and grounded chamber anode area stored in `.pvdx`, and let $\mu_c = \sqrt{2.3\,m_e / M_{\text{eff}}}$ be the Baalrud/Lieberman critical electron-sheath area ratio (for Ar, $\mu_c \approx 0.0056$).
   - **Regime 1 — Negative Bias ($V_{\text{surf}} < 0 < V_p$):** Plasma potential stays at $V_p = V_{p0}$. Computes Child-Langmuir sheath thickness $s_{\text{CL}}$ for drop $\Delta V_s = V_p - V_{\text{surf}}$. Runs a fast 1D Monte Carlo ion transit across $[0, s_{\text{CL}}]$ with symmetric resonant charge-exchange cross-sections $\sigma_{\text{cx}}(E)$ (`Ar⁺ + Ar`, `O₂⁺ + O₂`, and `N₂⁺ + N₂`), yielding: (a) attenuated primary ion peaks at $e \Delta V_s$ near normal incidence, (b) broad lower-energy CX ion tails, and (c) fast CX neutral fluxes. Decelerates all arriving negative ions ($\text{O}^-$, $\text{CN}^-$) by $e \Delta V_s$ and reflects ions with $E \le e \Delta V_s$.
   - **Regime 2 — Positive Bias Below Plasma Potential ($0 < V_{\text{surf}} < V_{p0}$):** Operates in softened ion-sheath mode with reduced drop $\Delta V_s = V_{p0} - V_{\text{surf}}$, lowering positive-ion impact energy below grounded energy while reducing negative-ion deceleration relative to negative bias.
   - **Regime 3 — Positive Bias Above Unperturbed Plasma Potential ($V_{\text{surf}} \ge V_{p0}$):**
     - **Sub-regime 3a — Electron-Collecting Sheath ($A_{\text{holder}} / A_{\text{wall}} < \mu_c$, small biased substrate):** Global current balance yields a finite plasma-potential rise $V_p = V_{p0} + \frac{k_B T_e}{e}\ln\!\left(\frac{1}{1 - (A_{\text{holder}}/A_{\text{wall}})/\mu_c}\right)$. Whenever $V_{\text{surf}} > V_p$, a true electron-accelerating sheath drop $\Delta V_e = V_{\text{surf}} - V_p > 0$ forms: thermal positive ions ($\text{Ar}^+, \text{M}^+, \text{O}_2^+, \text{N}_2^+$) are Boltzmann-suppressed by $\exp[-e \Delta V_e / (k_B T_e)]$, electron flux saturates at thermal flux $\Gamma_e = \frac{1}{4} n_e \bar{v}_e$ with **substrate** heating $q_e = \Gamma_e (e \Delta V_e + 2 k_B T_e)\ [\text{W/cm}^2]$, and arriving negative ions ($\text{O}^-$, $\text{CN}^-$) are accelerated by $+e \Delta V_e$ toward the **substrate** normal.
     - **Sub-regime 3b — Global Anode Lock ($A_{\text{holder}} / A_{\text{wall}} \ge \mu_c$, large biased platen):** The holder becomes the effective discharge anode, locking $V_p = V_{\text{surf}} + \frac{k_B T_e}{2e}\ln\!\left(\frac{M_{\text{eff}}}{2\pi m_e}\right) > V_{\text{surf}}$; the holder retains a small ion sheath $\Delta V_s = V_p - V_{\text{surf}}$, and the GUI/CLI emits a `global_anode_lock` diagnostic flag.

### 5.5 Inverse Calibration (`LFPSO`), File Formats, LAMMPS Export, and MCP Server

1. **Inverse Calibration (`PVDCalc.LFPSO.pas`) and Process Optimization (`optimize_process`):**
   - **`fit_chamber`:** Ports the proven LFPSO global optimizer structure from `X-RayCalc3` to optimize a user-selected subset of bounded physical parameters (`racetrack_r0`, `racetrack_sigma`, `rarefaction_alpha`, `berg_alpha_t`, `berg_alpha_w`, `o_minus_yield`, `sheath_ni_scale`, `sheath_Vp0`, `sheath_Te`, `metal_ion_frac`). Minimizes a normalized weighted residual $\chi^2$ combining: (a) 1D/2D exported `Profilm 3D` ASCII (`.csv`/`.tsv`/`.xyz`) thickness profiles in **Å**, (b) `X-Ray Calc 3` v3 JSON `.xrcx` (or `.csv`) thickness rates across `(p, d)` lift sweeps, and (c) ADS reactive cathode voltage $V_d(Q_{\text{O2}})$ hysteresis traces.
   - **`optimize_process` (Two Explicit Modes):**
     - `mode = "blade_ramp"`: Solves bounded non-negative least-squares (NNLS) dwell-time inversion $\mathbf{A}\boldsymbol{\tau} = \mathbf{h}_{\text{target}}$ directly over the recorded kinematic blade-plane packets subject to leadscrew speed and acceleration bounds (`2.5 µm/step`), outputting an optimal blade trajectory $x_{\text{blade}}(t)$.
     - `mode = "process_setpoints"`: Runs LFPSO over bounded chamber controls `(p, d_lift, P_d, V_bias, Q_r)` to hit target deposition rate, cross-uniformity, arrival energy $E_{\text{dep}}$, or ion-to-neutral ratio $J_i / J_n$.
2. **Project Schema (`.pvdx` JSON, `PVDCalc.ProjectIO.pas`):**
   - UTF-8 JSON file with `"schema_version": 1`, `"units": "canonical_mm_A_eV_V"`, `"chamber"` (including `A_wall_mm2`), `"source_mode": "sequential" | "cosputter"`, `"sources": [{"kind": "magnetron", ...}]`, `"gas"`, `"reactive"`, `"substrate"` (including `A_holder_mm2`, `motion`: `"static" | "rotate"`, `is_insulating`, `thickness_mm`, `epsilon_r`, `bias_mode`, `bias_V`, `bias_V_off`, `bias_freq_kHz`, `bias_duty`, `include_resputtering`), `"md_probes": [{"name", "x_mm", "y_mm"}]`, `"blade_trajectory"`, `"simulation"`, `"calibration_datasets"`, and `"fit_bounds"`.
3. **LAMMPS and `LEdit` Exporter (`PVDCalc.LammpsExport.pas`):**
   - For each configured **substrate** probe $(x_k, y_k)$ (or area average), writes a self-contained output bundle in LAMMPS `units metal` (`eV`, `Å`, `Å/ps`):
     - `arrival_summary.json`: Species fluxes $\Gamma_s$, ratios ($J_i/J_n$, $\Gamma_{\text{Ar,refl}}/\Gamma_{\text{M}^0}$, $\Gamma_{\text{O}^-}/\Gamma_{\text{M}^0}$), stress proxies ($E_{\text{dep}}$, $P^*$), and electron heating $q_e$.
     - `ead3d_<species>.dat` and `ead2d_<species>.dat`: Full normalized 3D $P_s(E, \theta, \phi)$ and azimuthally averaged 2D $P_s(E, \theta)$ probability tables.
     - `impacts_schedule.dat`: Deterministic pre-sampled particle impact stream (`idx, species_type, vx_Aps, vy_Aps, vz_Aps, E_eV, theta_deg, phi_deg`) drawn directly from the 3D arrival distribution. When `split_molecular_impacts = true` (default for atomic MD potentials such as EAM/Tersoff/tabGAP), molecular arrivals ($\text{N}_2^+, \text{O}_2^+, \text{CN}^-$) dissociate on impact into two co-moving elemental atoms sharing velocity $\mathbf{v}$, splitting kinetic energy strictly by mass ratio $M_a / (M_a + M_b)$ (`50%/50%` for $\text{N}_2^+/\text{O}_2^+$; `46.16%/53.84%` for $\text{CN}^-$).
     - `deposit_stream.in`: Stock LAMMPS (`units metal`, zero custom C++ fix required) deposition loop reading `impacts_schedule.dat` via `variable ... file` + `create_atoms` + `velocity set`, preceded by **both** `LAMMPS_Editor` (`LEdit`) variable header formats kept strictly in sync (`## Name:Value` command-line records AND `#var--->` / `#<---var` embedded blocks per [AGENTS.md](file:///D:/APS/LAMMPS_Editor/AGENTS.md)).
4. **CLI (`PVDCalcCLI.exe`) and Stdio MCP Server (`PVDCalcMCP.exe`):**
   - CLI subcommands: `calc`, `reactive`, `fit`, `optimize`, `export-lammps`, `validate`, `gui`.
   - MCP server exposes `13` JSON-RPC 2.0 tools mirroring `XRC_MCP`: `describe_server`, `load_project`, `save_project`, `list_materials`, `calc_flux`, `calc_reactive_curve`, `fit_chamber`, `optimize_process`, `export_lammps`, `job_status`, `job_wait`, `job_result`, `cancel_job`.

### 5.6 Verification and Validation Suite (`PVDCalcTests.exe`, Benchmarks `V1`–`V8`)

| ID | Benchmark | Quantitative Acceptance Gate |
|---|---|---|
| `V1` | Vacuum ($p = 0$) ring cosine emitter vs. analytical radial integral $h(r)$ | Max relative error `< 1.0%` at $10^7$ particles |
| `V2` | `0.3 mm`-gap straight-edge blade penumbra: fast kinematic projection vs. exact vacuum view-factor AND vs. time-sliced MC at `2 mTorr` | `< 1.5%` normalized profile RMSE |
| `V3` | ZBL/Kr-C scattering energy-momentum conservation + Westwood thermalization mean energy vs. $p \cdot d$ (`1–10 mTorr·cm`) | Conservation `< 1e-12`; `1°` vs `0.5°` cutoff diff `< 1.0%` |
| `V4` | Berg reactive S-curves: `Si + O2 -> SiO2` (`[3051].log` `385 V ↔ 800 V` jump window), `Ti + N2 -> TiN`, `Si + N2 -> Si3N4` ($y/x = 4/3$), and co-reactive `O2 + N2` simplex bound | Steady-state residual `< 1e-6`; oxide hysteresis within `±15%`; $\theta_{\text{O}} + \theta_{\text{N}} \le 1$ strictly preserved |
| `V5` | Bipolar sheath limits: Child-Langmuir thickness, collisionless peak at $e(V_p - V_{\text{bias}})$, CX exponential tail, floating glass $V_f$, pulsed-DC two-level IED, and Regime 3a ($A_{\text{holder}}/A_{\text{wall}} < \mu_c$ electron sheath, Boltzmann positive-ion cutoff, $\text{O}^-$ acceleration) vs. Regime 3b (global anode lock) | Analytical limits within `< 1.0%`; monotone positive-ion suppression in 3a; `global_anode_lock` triggered in 3b |
| `V6` | LAMMPS + `LEdit` exporter round-trip | 3D/2D EAD sums to `1.0 ± 1e-9`; `impacts_schedule.dat` sampled mean $(E, \theta, \phi)$ within `1%`; `## Name:Value` and `#var--->` strictly synced |
| `V7` | LFPSO synthetic parameter recovery (`racetrack_r0`, `rarefaction_alpha`) across `3` lift heights (`60, 110, 160 mm`) | Recovered parameters within `±2.0%` of ground truth |
| `V8` | CLI & MCP JSON-RPC end-to-end smoke + GPU vs. CPU self-check | All `13` MCP tools exit `0`; GPU vs. CPU histogram error within self-check bound; zero FastMM5 leaks |

---

## 6. What Is Left to the Builder

- Exact VCL main-form tab/dock layout, toolbar icons (`TImageCollection` + `TVirtualImageList`), and 2D heatmap/polar-plot canvas implementation (Direct2D / GDI+ / TeeChart / custom `TPaintBox`).
- Internal JSON library choice (`System.JSON` preferred to avoid third-party packages).
- Worker thread batching granularity and `Xoshiro256**` stream-jumping seed derivation.
- D3D11 HLSL compute shader constant/structured buffer packing layout and shader compilation cache.
- Offline HTML manual styling in `Help/` and Inno Setup 6 installer script details in `installer/`.

---

## 7. Design Calls Made (For Author Review)

The independent Builder Check identified seven technical ambiguities. None required changing your core goals; I settled each one below as an explicit v1 design call for you to review and override if needed:

1. **Positive-Bias Plasma-Potential Closure (`SheathBipolar`):** Adopted the Baalrud/Lieberman critical area ratio $\mu_c = \sqrt{2.3\,m_e / M_{\text{eff}}}$ (`A_holder_mm2`, `A_wall_mm2` in `.pvdx`). Small biased **substrates** ($A_{\text{holder}}/A_{\text{wall}} < \mu_c$) form a true electron sheath ($V_{\text{surf}} > V_p$) with Boltzmann positive-ion suppression and $\text{O}^-$ acceleration; large platens ($\ge \mu_c$) enter global anode lock ($V_p > V_{\text{surf}}$).
2. **`optimize_process` Modes and Stress Proxies:** Split `optimize_process` into `blade_ramp` (fast NNLS dwell-time inversion over kinematic blade packets) and `process_setpoints` (LFPSO over chamber knobs). Excluded an analytical Stoney stress-bow solver from v1; `PVDCalc` outputs $E_{\text{dep}}(x, y)$ and $P^*(x, y)$ stress proxies instead.
3. **Substrate Motion and Multi-Source Coupling:** Included `static` and in-plane `rotate` **substrate** modes plus `sequential` and `cosputter` multi-source modes in v1. Deferred rotary carousel and linear stage scanning to v2.
4. **Elemental Compound Emission, Spatial Reactive Density, and Resputtering:** Emitted separate elemental species for compound targets (`B` and `C` for `B4C`), computed local **substrate** reactive oxidation $\theta_s(x, y)$ for accurate `Si`/`SiO2` molar volume, and enabled optional analytical Yamamura resputtering for thickness maps while exporting raw *incident* fluxes to **LAMMPS**.
5. **3D Point-Probe EADs and Stock LAMMPS Injection:** Stored compact scalar moments on the `64 × 64` grid and full 3D $(E, \theta, \phi)$ histograms at user-defined MD probes. Exported `impacts_schedule.dat` (`units metal`, `Å/ps`) driven by stock LAMMPS `variable ... file` + `create_atoms` + `velocity set` so zero custom LAMMPS C++ fixes are needed.
6. **Pulsed-DC / RF Sheath IEDs and `sheath_ni_scale`:** Added fittable `sheath_ni_scale` to `fit_chamber`. Modeled pulsed-DC via duty-weighted two-level superposition and RF via analytical saddle-split width $\Delta E_{\text{RF}}$.
7. **Calibration Importer Formats and Default License:** Supported ASCII `.csv`/`.tsv`/`.xyz` `Profilm 3D` exports, `X-Ray Calc 3` v3 JSON `.xrcx` files, and CSV/TSV `Magpylib`/`FEMM` $B$-field tables (skipping proprietary binary `.fibps` and legacy `v2_bin` `.xrcx`). Proposed **MIT** as the default open-source license.
8. **First-Class Nitrogen (`N2`) Parity with Oxygen (`O2`) (Author Revision):** Generalized Berg stoichiometry to arbitrary $\text{M}_x\text{R}_y$ plus competitive `O2 + N2` oxynitrides, added dissociatively reflected fast $\text{N}^0_{\text{refl}}$ and $\text{N}_2^+/\text{N}^+$ sheath CX (with zero unbound atomic $\text{N}^-$ and optional $\text{CN}^-$ on `C`/`B4C`), and added mass-weighted molecular impact dissociation for atomic **LAMMPS** potentials.
