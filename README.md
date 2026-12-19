# PVDCalc

> **TL;DR:** `PVDCalc` is an open-source, 100% Pure Embarcadero Delphi 13 Win64 magnetron sputtering simulator. It couples reactive `O2`/`N2` target physics, 3D ZBL/Kr-C gas transport, moving-blade kinematics, and bipolar **substrate** sheaths to generate thickness maps and **LAMMPS** arrival packages.

## Capabilities (Plan 1–4 — Core Physics, LFPSO Calibration, Optimization, GPU Transport, MCP Server, Desktop GUI & Installer)

1. **Generalized Multi-Gas Reactive Target Physics (`PVDCalc.BergReactive.pas`):** Solves steady-state hysteresis sweeps and transient ODEs for arbitrary $\text{M}_x\text{R}_y$ oxides (`SiO2`, `TiO2`, `Al2O3`), nitrides (`TiN`, `Si3N4`, `AlN`, `BN`, `CNx`), and competitive `Ar + O2 + N2` oxynitrides on the $(\theta_{\text{O}}, \theta_{\text{N}})$ simplex, with optional voltage-dependent metallic sputter yield scaling (`yield_voltage_exp`).
2. **Multi-Species Racetrack and BCA Target Emitter (`PVDCalc.TargetBCA.pas`):** Samples parametric annular Gaussian or imported `Magpylib`/`FEMM` $B$-field CSV racetracks. Emits elemental species for compound targets (`B` and `C` for `B4C`), Thompson/Yamamura sputtered neutrals, Eckstein reflected $\text{Ar}^0$ and dissociatively reflected $\text{O}^0/\text{N}^0$, and cathode-fall negative ions ($\text{O}^-$, optional $\text{CN}^-$ on carbon targets, zero unbound atomic $\text{N}^-$).
3. **3D Screened-Potential Gas Transport & Moving-Blade Kinematics (`PVDCalc.ScatteringZBL.pas`, `PVDCalc.Geometry.pas`, `PVDCalc.TransportMC.pas`, `PVDCalc.GpuTransport.pas`):** Precomputes `256 × 256` Gauss-Mehler ZBL and Kr-C collision tables across `Ar`, `O2`, and `N2` with thermal gas targets, Rossnagel rarefaction, $\text{O}^-/\text{CN}^-$ stripping, `static`/`rotate` **substrate** modes, `sequential`/`cosputter` source modes, and fast ballistic projection across sub-millimeter moving linear blades (`0.3 mm` gap). Runs on multi-threaded CPU or optional Direct3D 11 compute shaders (`--gpu`) with automatic CPU self-check verification and fallback.
4. **Bipolar Substrate Bias & Sheath Solver (`PVDCalc.SheathBipolar.pas`):** Models negative bias (Child-Langmuir sheath + 1D Monte Carlo `Ar+`/`O2+`/`N2+` charge-exchange), floating and capacitive insulating **substrates** (`0.5 mm` glass under DC/pulsed-DC/RF), and positive bias via the Baalrud/Lieberman critical area ratio $\mu_c$ (electron-collecting sheath with Boltzmann positive-ion suppression and electron heating vs. global anode lock), plus optional ion-bias resputtering (`include_ion_bias_resputtering`).
5. **ADS Telemetry, Profilm/XRCX Importers & LFPSO Calibration/Optimization (`PVDCalc.AdsTelemetry.pas`, `PVDCalc.LFPSO.pas`):** Imports ADS `.dsc`/`.rcpx` recipes, ADS telemetry logs (`L3_36`, `L2_5_26`), Profilm 3D ASCII profiles (`.csv`/`.tsv`/`.xyz`), and `X-Ray Calc 3` `.xrcx` ZIP archives (in **Å**). Runs hybrid Lévy-Flight PSO (`fit`) for multi-lift/multi-pressure inverse chamber calibration (Benchmark `V7`) and NNLS/QP linear-blade trajectory (`blade_ramp`) or multi-objective setpoint (`process_setpoints`) optimization (`optimize`).
6. **Versioned `.pvdx` Projects & LAMMPS / `LEdit` Export (`PVDCalc.ProjectIO.pas`, `PVDCalc.LammpsExport.pas`):** Exports `arrival_summary.json` (fluxes, $J_i/J_n$, post-sheath stress proxies $E_{\text{dep}}$ and $P^*$), normalized 3D/2D arrival distributions, `impacts_schedule.dat` (`units metal`, mass-ratio molecular impact splitting), and stock **LAMMPS** `deposit_stream.in` with synchronized `LEdit` (`## Name:Value` and `#var--->`) headers.
7. **Headless Win64 CLI, Stdio MCP Server & DUnitX Verification Suite (`PVDCalcCLI.exe`, `PVDCalcMCP.exe`, `PVDCalcTests.exe`):** Verifies analytical, physics, importer, GPU, LFPSO, CLI, MCP stdio/sandbox/job, and GUI/help benchmarks `V1`–`V8` (`0` memory leaks, `0` project compiler warnings).
8. **Native Win64 VCL Desktop GUI, Offline HTML Help & Inno Setup 6 Installer (`PVDCalc.exe`, `Help\`, `installer\PVDCalcSetup.iss`):** Provides an interactive Windows desktop front end with background worker execution, 3D chamber and physics visualizations, `F1` offline HTML documentation, CLI `gui` handoff, and a single-file Win64 installer (`PVDCalc-Setup-1.0.0.exe`).

## Building from Source (Embarcadero Delphi 13 Win64)

Run from the repository root:

```cmd
build.cmd
```

This builds Debug and Release Win64 `out\bin\PVDCalc.exe`, `out\bin\PVDCalcCLI.exe`, and `out\bin\PVDCalcMCP.exe`, Debug Win64 `out\bin\PVDCalcTests.exe`, and stages `data\` and `Help\` into `out\bin\`.

Launch the Desktop GUI (auto-building Release Win64 if needed):

```cmd
run_gui.bat
```

Build the Inno Setup 6 Win64 installer (`dist\PVDCalc-Setup-1.0.0.exe`):

```cmd
installer\build-installer.bat
```

Run the full DUnitX verification suite (`V1`–`V8` + GUI/CLI/Help):

```cmd
tests\run_tests.cmd
```

Run the end-to-end MCP stdio smoke session (`13/13` tools + `inbox\` SHA-256 and `log\calls.jsonl` audit):

```powershell
pwsh -NoProfile -File smoke\session.ps1
```

## Desktop GUI (`PVDCalc.exe`)

`PVDCalc.exe` pairs a five-tab project editor (`Chamber`, `Sources`, `Gas & Reactive`, `Substrate & Plasma`, `Probes & Solver`) with four live visualization and analysis views and an offline HTML manual:

- **Chamber 3D (`Chamber 3D`):** Interactive 3D orthographic chamber view with drag orbit/zoom showing sources, chimney, shutter, **substrate**, and moving linear blade.
- **Flux & Blade Ramp Map (`Flux & Thickness Maps`):** 2D **substrate** thickness/flux heatmap, 1D cross-sections, linear-blade ramp map, and CSV export.
- **Bipolar Sheath & Reactive (`Sheath, EAD & Reactive`):** Bipolar **substrate** sheath IED/EAD plots, stress proxies ($E_{\text{dep}}$, $P^*$), and Berg `O2`/`N2` hysteresis curves.
- **LFPSO Fit & Optimization (`Fit & Optimize`):** Inverse chamber calibration (`fit`), linear-blade trajectory and process setpoint optimization (`optimize`), and **LAMMPS**/`LEdit` arrival package export.
- **Offline HTML Manual (`F1`):** Opens `Help\index.html` in the default browser (covering getting started, reactive target physics, 3D transport and moving blades, bipolar sheaths, calibration/**LAMMPS** export, and verification references).
- **Curated Demo Projects (`File > Demo Projects`):** Ships 5 validated `.pvdx` demos in `data\demos\` (`SiO2` LVF moving blade, `TiN` reactive pulsed-DC bias, `W/B4C` sequential planar DC X-ray mirror on floating glass, `Cu` RF-biased glass **substrate**, and `TiAlN` dual-source confocal reactive co-sputter). On install and first GUI launch they are copied to the visible `Documents\PVDCalc\Demos` folder without overwriting user edits, and `File > Open Demo Projects Folder...` opens that directory in Explorer.

## CLI Usage

```cmd
out\bin\PVDCalcCLI.exe validate data\default_ads_c310.pvdx
out\bin\PVDCalcCLI.exe reactive data\default_ads_c310.pvdx --gas O2 --max-sccm 20 --out reactive_o2.csv
out\bin\PVDCalcCLI.exe reactive data\default_ads_c310.pvdx --gas N2 --max-sccm 20 --out reactive_n2.csv
out\bin\PVDCalcCLI.exe calc data\default_ads_c310.pvdx --particles 500000 --gpu --out out\run_calc
out\bin\PVDCalcCLI.exe fit data\my_calibration.pvdx --pop 24 --iters 40 --particles 50000 --gpu --out out\run_fit
out\bin\PVDCalcCLI.exe optimize data\default_ads_c310.pvdx --mode blade_ramp --min-thick-A 1000 --max-thick-A 2500 --x-min-mm -6 --x-max-mm 6 --segments 24 --gpu --out out\run_blade
out\bin\PVDCalcCLI.exe optimize data\default_ads_c310.pvdx --mode process_setpoints --target-rate-As 5.0 --max-nonunif-pct 5.0 --pop 12 --iters 15 --out out\run_setpoints
out\bin\PVDCalcCLI.exe export-lammps data\default_ads_c310.pvdx --probe 0 --impacts 10000 --out out\run_lammps
out\bin\PVDCalcCLI.exe gui data\default_ads_c310.pvdx
out\bin\PVDCalcCLI.exe gui data\default_ads_c310.pvdx --dry-run
```

## MCP Server Usage (`PVDCalcMCP.exe`)

`PVDCalcMCP.exe` speaks JSON-RPC 2.0 over UTF-8 stdin/stdout (protocol `2024-11-05`) and confines all reads and writes to `--workdir` (with `inbox\` strictly read-only and optional extra read roots via `--allow-read`).

```json
{
  "mcpServers": {
    "pvdcalc": {
      "command": "D:\\DelphiProjects\\PVDCalc\\out\\bin\\PVDCalcMCP.exe",
      "args": [
        "--workdir", "D:\\Work\\PVDCalcSession",
        "--allow-read", "D:\\MultilayerLab\\Measurements"
      ]
    }
  }
}
```

### Registered MCP Tools (`13`)

| Tool | Mode | Purpose |
|---|---|---|
| `describe_server` | Sync | Report server capabilities, live D3D11 GPU self-check status, units, presets, materials, limits, error codes, and tool summaries |
| `load_project` | Sync | Load and validate a `.pvdx` project by `path`, `projects\<name>.pvdx`, or built-in `preset` (`default_ads_c310`) |
| `save_project` | Sync | Validate and save a `.pvdx` project inside `--workdir` (refusing `inbox\` writes) |
| `list_materials` | Sync | List elemental targets, gas entries, and oxide/nitride compound specs from `materials.json` |
| `calc_flux` | Sync | Run Berg + 3D Monte Carlo transport (`cpu`/`gpu`/`auto`) + bipolar sheath; write thickness CSVs and summary JSON |
| `calc_reactive_curve` | Sync | Compute Berg reactive poisoning up/down hysteresis sweep for `O2` or `N2` and write CSV |
| `fit_chamber` | Async | Submit deterministic LFPSO inverse chamber calibration job against Profilm/XRR/ADS calibration datasets |
| `optimize_process` | Async | Submit NNLS `blade_ramp` trajectory or LFPSO `process_setpoints` multi-objective optimization job |
| `export_lammps` | Sync | Run transport + sheath and export `arrival_summary.json`, `impacts_schedule.dat`, EAD distributions, and `deposit_stream.in` |
| `job_status` | Sync | Query current state, iteration, best value, and elapsed time of an async job |
| `job_wait` | Sync | Block up to `wait_s` (`0`–`900`, default `300`) until a job reaches a terminal state |
| `job_result` | Sync | Retrieve the final JSON output of a finished async job |
| `cancel_job` | Sync | Request cooperative cancellation of a queued or running async job |

## Roadmap

- **Plan 1 (Complete):** VCL-free core physics engine (`Ar + O2 + N2`), `.pvdx` IO, **LAMMPS**/`LEdit` exporter, `PVDCalcCLI.exe`, and DUnitX benchmarks `V1`–`V6`.
- **Plan 2 (Complete):** LFPSO inverse chamber calibration (`fit`), process and linear-blade optimization (`optimize`), ADS/Profilm/XRR importers, optional D3D11 HLSL compute shader (`--gpu`), and Benchmark `V7`.
- **Plan 3 (Complete):** Stdio JSON-RPC 2.0 MCP server (`PVDCalcMCP.exe`, `13` tools + async jobs + `--workdir`/`--allow-read` sandbox), `smoke\session.ps1`, and Benchmark `V8`.
- **Plan 4 (Complete):** Native Win64 VCL Desktop GUI (`PVDCalc.exe`), offline HTML Help (`Help\index.html`), CLI `gui` handoff, and Inno Setup 6 installer (`installer\PVDCalcSetup.iss`).

## License

MIT License — see [LICENSE](LICENSE).
