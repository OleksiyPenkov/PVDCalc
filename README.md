<div align="center">

<img src="Artwork/AppIcon.png" alt="PVDCalc icon" width="128" />

# PVDCalc

**Open-source Windows 64-bit magnetron sputtering simulator** coupling reactive `O2`/`N2` target physics, 3D `ZBL`/`Kr-C` gas transport, moving-blade and carousel kinematics, and bipolar **substrate** sheaths for thickness mapping (in **Å**) and **LAMMPS** arrival export.

[![Release](https://img.shields.io/badge/release-v1.1.0-0969da?style=flat-square)](https://github.com/OleksiyPenkov/PVDCalc/releases/tag/v1.1.0)
[![Platform](https://img.shields.io/badge/platform-Windows%20x64-1f2937?style=flat-square)](#download--install)
[![GPU](https://img.shields.io/badge/GPU-Direct3D%2011%20Compute-0e7490?style=flat-square)](#benchmarks--validation)
[![License](https://img.shields.io/badge/license-MIT-2ea44f?style=flat-square)](LICENSE)

[Download](#download--install) · [Physics Pipeline](#coupled-physics-pipeline) · [Capabilities](#physics--engineering-capabilities) · [Benchmarks](#benchmarks--validation) · [Desktop GUI](#desktop-gui--curated-demos) · [CLI](#command-line-interface) · [MCP Server](#mcp-server) · [Build](#building-from-source)

</div>

---

## Download & Install

Grab the latest standalone Windows 64-bit installer from **[GitHub Releases](https://github.com/OleksiyPenkov/PVDCalc/releases/latest)**:

- **`PVDCalc-Setup-1.1.0.exe`** (`4.90 MB`, no Delphi runtime or external dependencies required)
- Includes the desktop GUI (`PVDCalc.exe`), headless CLI (`PVDCalcCLI.exe`), stdio MCP server (`PVDCalcMCP.exe`), `6` curated `.pvdx` demo projects, and the offline `F1` HTML manual (`Help/index.html`).

> [!NOTE]
> The installer is currently unsigned, so Windows SmartScreen may show an unrecognized-app prompt on first launch. Verify file integrity against the `SHA256SUMS.txt` asset published alongside the release:
>
> ```powershell
> Get-FileHash .\PVDCalc-Setup-1.1.0.exe -Algorithm SHA256
> Get-Content .\SHA256SUMS.txt
> ```

---

## Coupled Physics Pipeline

```mermaid
flowchart LR
    A["Reactive Berg Target (Ar + O2 + N2)"] --> B["Racetrack & BCA Emitter"]
    B --> C["3D ZBL / Kr-C Transport (CPU / D3D11 GPU)"]
    C --> D["Blade, Shutter & Carousel Geometry"]
    D --> E["Bipolar Substrate Sheath & CX"]
    E --> F["Thickness Maps (Å), LFPSO Fit & LAMMPS Export"]
```

All three front-ends (`PVDCalc.exe`, `PVDCalcCLI.exe`, `PVDCalcMCP.exe`) link the same VCL-free Object Pascal physics core, ensuring identical results across interactive exploration, batch scripting, and automated optimization.

---

## Physics & Engineering Capabilities

### Reactive Target & Emission
- **Multi-gas Berg model (`PVDCalc.BergReactive.pas`):** Steady-state hysteresis sweeps and transient ODEs for arbitrary $\text{M}_x\text{R}_y$ oxides (`SiO2`, `TiO2`, `Al2O3`), nitrides (`TiN`, `Si3N4`, `AlN`, `BN`, `CNx`), and competitive `Ar + O2 + N2` oxynitrides on the $(\theta_{\text{O}}, \theta_{\text{N}})$ simplex, with optional voltage-dependent metallic yield scaling (`yield_voltage_exp`).
- **Racetrack & BCA emitter (`PVDCalc.TargetBCA.pas`):** Parametric annular Gaussian or imported `Magpylib`/`FEMM` $B$-field CSV racetracks. Emits elemental species for compound targets (`B` and `C` for `B4C`, `Si` and `N` for `Si3N4`), Thompson/Yamamura sputtered neutrals, `TRIM.SP`-recalibrated Eckstein reflected neutrals (`Ar0`, dissociatively reflected `O0`/`N0`), cathode-fall negative ions (`O-`, optional `CN-`), and Yamamura–Tawara non-reactive yield scaling $Y(V_d)/Y(500)$.
- **Built-in materials database (`data/materials.json`):** `14` entries — working/reactive gases (`Ar`, `O2`, `N2`), elemental targets (`Si`, `Ti`, `Al`, `W`, `Ru`, `Mo`, `Cu`, `C`, `B`), and compound ceramic targets (`B4C`, `Si3N4`) with gaseous-component molar-volume parity (`CompoundDepositingMetalFraction`).

### 3D Gas Transport & Chamber Geometry
- **Screened-potential Monte Carlo (`PVDCalc.ScatteringZBL.pas`, `PVDCalc.TransportMC.pas`):** Precomputes `256 × 256` Gauss–Mehler `ZBL` and `Kr-C` collision tables across `Ar`, `O2`, and `N2` with thermal gas targets, Rossnagel rarefaction, `O-`/`CN-` stripping, solid target-disk redeposition absorption, and `10,000`-collision / `100,000`-step trajectory caps.
- **Chamber kinematics & proximity masks (`PVDCalc.Geometry.pas`, `PVDCalc.Mask.pas`, `PVDCalc.MaskCAD.pas`, `PVDCalc.MaskOpt.pas`):** Supports `static` and in-plane `rotate` **substrate** modes, `sequential` and `cosputter` multi-source modes, chimneys, rotary shutters, multi-flange rotary carousels, fast ballistic projection across sub-millimeter moving linear blades (`0.3 mm` gap), planar proximity/shadow mask SDF ray-tracing (CPU and D3D11 GPU), exact trajectory-replay inverse mask optimization (`mask-design`), and DXF/SVG/CSV mask CAD export/import.
- **Direct3D 11 GPU compute (`PVDCalc.GpuTransport.pas`):** Optional HLSL compute-shader backend (`--gpu`) with matching target-disk absorption, 3D MD probe accumulation, automatic double-precision CPU self-check verification, and transparent CPU fallback when no compatible GPU is present.

### Bipolar Substrate Sheath
- **Multi-regime solver (`PVDCalc.SheathBipolar.pas`):** Models negative DC bias (Child–Langmuir sheath + 1D Monte Carlo `Ar+`/`O2+`/`N2+` charge exchange), `13.56 MHz` RF bulk-plasma oscillation (`rf_Vp_amplitude_V`) with capacitive dielectric division across insulating **substrates**, floating/pulsed-DC/RF regimes, positive bias via the Baalrud/Lieberman critical area ratio $\mu_c$, sheath ion + fast CX-neutral resputtering (`include_ion_bias_resputtering`), and two-stage film-to-bare-substrate etching with a sub-monolayer non-volatile nucleation barrier (`allow_substrate_etching`, `substrate_material_symbol`).

### Calibration, Optimization & LAMMPS Export
- **Importers (`PVDCalc.AdsTelemetry.pas`):** Reads active APS `.depo.json` snapshots, `.rcpx` recipes, and `.tsv` telemetry (plus legacy `.dsc`/`.log` archive replay), Profilm 3D ASCII profiles (`.csv`/`.tsv`/`.xyz`), and `X-Ray Calc 3` v3 `.xrcx` ZIP archives (in **Å**).
- **Inverse calibration & optimization (`PVDCalc.LFPSO.pas`):** Hybrid Lévy-Flight PSO (`fit`) for multi-lift/multi-pressure chamber calibration, NNLS/QP linear-blade trajectory inversion (`blade_ramp`), and multi-objective setpoint optimization (`process_setpoints`).
- **Versioned projects & atomistic handoff (`PVDCalc.ProjectIO.pas`, `PVDCalc.LammpsExport.pas`):** Human-readable `.pvdx` JSON projects and **LAMMPS**/`LEdit` arrival bundles (`arrival_summary.json` with $J_i/J_n$, $E_{\text{dep}}$, $P^*$, normalized 3D/2D EAD tables with geometric bin centers on logarithmic grids, `impacts_schedule.dat`, and `deposit_stream.in`).

---

## Benchmarks & Validation

`PVDCalc v1.1.0` is verified by live external software comparisons, analytical physics limits, experimental ADS datasets, and an automated DUnitX suite:

| Benchmark | Reference | Result |
|---|---|---|
| **3D ZBL transport & runtime** | Live `SiMTRA v2.2` (`ZBL`, `d = 100 mm`, `Ar`) | Flux attenuation within `−0.28%` to `+0.98%` (`0.01–2.0 mTorr`), `−4.04%` (`10.0 mTorr`, `0.032%` truncated); **`14.0×` CPU** and **`305.5×` GPU** transport speedup (`10⁷` particles at `2.0 mTorr`, RTX 5080; `24.8×` end-to-end) |
| **Reactive hysteresis** | Live `RSD2013 v3` (Berg & full implantation) | `Qc1` within `+0.52%` to `+1.49%` vs. Berg mode (`Si+O2`, `Ti+N2`, `Ti+O2`); `Qc2` within `−4.73%` to `−0.48%` |
| **Backscattering & yield** | `TRIM.SP` & Yamamura–Tawara (`NIFS-DATA-023`) | Recalibrated `Ar→W` `500 eV` reflection (`+5.0%` $R_N$, `+9.1%` $R_E$, `+3.9%` $\bar{E}/E_0$); non-reactive $Y(V_d)/Y(500)$ scaling |
| **Bipolar sheath** | Lieberman & Lichtenberg (2005), Baalrud et al. (2007) | Exact RF self-bias (`0.00%`), exact bulk-to-wall floating drop (`5.18 T_e`), CX survival within `0.16%–0.87%` |
| **Experimental ADS data** | Reactive `Si/SiO2` telemetry (`n = 19`) & XRR rates (`45` pairs) | `100%` regime classification (`V_met`: `769.5` vs `800 V`, `V_pois`: `384.0` vs `385 V`); `Ru` XRR rate ratio `1.08×` with `YT95` scaling at `z = 120 mm` |
| **Automated regression suite** | DUnitX + FastMM5 & MCP smoke harness | `149/149` tests passed (`0` failed, `0` memory leaks); `15/15` MCP stdio tools verified (`14/14` checks); `0` project compiler warnings |

---

## Desktop GUI & Curated Demos

`PVDCalc.exe` pairs a five-tab project editor (`Chamber`, `Sources`, `Gas & Reactive`, `Substrate & Plasma`, `Probes & Solver`) with four interactive views and an offline HTML manual (`F1`, [Help/index.html](Help/index.html)):

- **Chamber 3D:** Orthographic orbit/zoom preview of sources, chimney, shutter, **substrate**, and moving linear blade.
- **Flux & Thickness Maps:** 2D **substrate** thickness/flux heatmap (in **Å**), 1D centerline cross-sections, blade-ramp map, and CSV export.
- **Sheath, EAD & Reactive:** Bipolar **substrate** sheath IED/EAD plots, stress proxies ($E_{\text{dep}}$, $P^*$), and Berg `O2`/`N2` hysteresis loops.
- **Fit, Optimize & Mask Design:** Background LFPSO chamber calibration, NNLS blade-ramp and setpoint optimization, inverse proximity/shadow mask design with 2D/profile plots and 3D chamber mask overlay, and **LAMMPS**/`LEdit` bundle export.

Six curated `.pvdx` demos ship under `data/demos/` and are copied to `Documents\PVDCalc\Demos` on install and first launch without overwriting user edits (`File > Demo Projects`):

| Demo File | Process | Source Mode | Substrate Motion |
|---|---|---|---|
| [01_ads_sio2_lvf.pvdx](data/demos/01_ads_sio2_lvf.pvdx) | ADS 4-inch `SiO2` LVF (moving blade) | `sequential` | `static` |
| [02_tin_reactive_pulsed_bias.pvdx](data/demos/02_tin_reactive_pulsed_bias.pvdx) | `TiN` reactive sputtering (pulsed-DC bias) | `sequential` | `rotate` |
| [03_w_b4c_xray_mirror_sequential.pvdx](data/demos/03_w_b4c_xray_mirror_sequential.pvdx) | `W`/`B4C` X-ray mirror (planar DC, floating glass) | `sequential` | `rotate` |
| [04_cu_high_rate_dc_magnetron.pvdx](data/demos/04_cu_high_rate_dc_magnetron.pvdx) | `Cu` metallic DC magnetron (RF-biased glass **substrate**) | `sequential` | `static` |
| [05_tialn_confocal_cosputter.pvdx](data/demos/05_tialn_confocal_cosputter.pvdx) | `TiAlN` reactive co-sputter (dual confocal, pulsed-DC bias) | `cosputter` | `rotate` |
| [06_ads_real_6flange_carousel.pvdx](data/demos/06_ads_real_6flange_carousel.pvdx) | ADS 6-flange carousel (4 vertical magnetrons, rotary shutter) | `cosputter` | `rotate` |

---

## Command-Line Interface

After installing `PVDCalc`, run `PVDCalcCLI.exe` from the installation directory (default `C:\Program Files\PVDCalc`). When running from a source build, invoke `out\bin\Win64\Release\PVDCalcCLI.exe`.

```cmd
PVDCalcCLI.exe validate data\default_ads.pvdx
PVDCalcCLI.exe reactive data\default_ads.pvdx --gas O2 --max-sccm 20 --out reactive_o2.csv
PVDCalcCLI.exe reactive data\default_ads.pvdx --gas N2 --max-sccm 20 --out reactive_n2.csv
PVDCalcCLI.exe calc data\default_ads.pvdx --particles 500000 --gpu --out out\run_calc
PVDCalcCLI.exe fit my_calibration.pvdx --pop 24 --iters 40 --particles 50000 --gpu --out out\run_fit
PVDCalcCLI.exe optimize data\default_ads.pvdx --mode blade_ramp --min-thick-A 1000 --max-thick-A 2500 --x-min-mm -6 --x-max-mm 6 --segments 24 --gpu --out out\run_blade
PVDCalcCLI.exe optimize data\default_ads.pvdx --mode process_setpoints --target-rate-As 5.0 --max-nonunif-pct 5.0 --pop 12 --iters 15 --out out\run_setpoints
PVDCalcCLI.exe mask-design data\demos\06_ads_real_6flange_carousel.pvdx --gpu --out out\run_mask
PVDCalcCLI.exe export-lammps data\default_ads.pvdx --probe 0 --impacts 10000 --out out\run_lammps
PVDCalcCLI.exe gui data\default_ads.pvdx
PVDCalcCLI.exe gui data\default_ads.pvdx --dry-run
```

---

## MCP Server

`PVDCalcMCP.exe` speaks newline-delimited JSON-RPC 2.0 over UTF-8 stdin/stdout (protocol `2024-11-05`) and confines all file reads and writes to `--workdir` (with `inbox\` read-only and optional extra read roots via `--allow-read`).

```json
{
  "mcpServers": {
    "pvdcalc": {
      "command": "C:\\Program Files\\PVDCalc\\PVDCalcMCP.exe",
      "args": [
        "--workdir", "C:\\Work\\PVDCalcSession",
        "--allow-read", "C:\\Work\\Measurements"
      ]
    }
  }
}
```

<details>
<summary><strong>Registered MCP Tools (15)</strong></summary>

| Tool | Mode | Purpose |
|---|---|---|
| `describe_server` | Sync | Report server capabilities, live D3D11 GPU self-check status, units, presets, materials, limits, error codes, and tool summaries |
| `load_project` | Sync | Load and validate a `.pvdx` project by `path`, `projects\<name>.pvdx`, or built-in `preset` (`default_ads`) |
| `save_project` | Sync | Validate and save a `.pvdx` project inside `--workdir` (refusing `inbox\` writes) |
| `list_materials` | Sync | List elemental targets, gas entries, and oxide/nitride compound specs from `materials.json` |
| `calc_flux` | Sync | Run Berg + 3D Monte Carlo transport (`cpu`/`gpu`/`auto`) + bipolar sheath; write thickness CSVs and summary JSON |
| `calc_reactive_curve` | Sync | Compute Berg reactive poisoning up/down hysteresis sweep for `O2` or `N2` and write CSV |
| `fit_chamber` | Async | Submit deterministic LFPSO inverse chamber calibration job against Profilm/XRR/ADS calibration datasets |
| `optimize_process` | Async | Submit NNLS `blade_ramp` trajectory or LFPSO `process_setpoints` multi-objective optimization job |
| `design_mask` | Async | Run trajectory-replay inverse proximity/shadow mask optimization and verification |
| `export_mask` | Sync | Export designed or imported planar masks to DXF, SVG, and CSV CAD formats |
| `export_lammps` | Sync | Run transport + sheath and export `arrival_summary.json`, `impacts_schedule.dat`, EAD distributions, and `deposit_stream.in` |
| `job_status` | Sync | Query current state, iteration, best value, and elapsed time of an async job |
| `job_wait` | Sync | Block up to `wait_s` (`0`–`900`, default `300`) until a job reaches a terminal state |
| `job_result` | Sync | Retrieve the final JSON output of a finished async job |
| `cancel_job` | Sync | Request cooperative cancellation of a queued or running async job |

</details>

---

## Building from Source

**Prerequisites:** Embarcadero Delphi 13 (Win64 compiler, `rsvars.bat`). Optional: Inno Setup 6 (`ISCC.exe`) for building the Windows installer.

```cmd
:: Build Debug and Release Win64 GUI, CLI, MCP, and Debug test suite
:: Outputs stage into out\bin\Win64\{Debug,Release}\
build.cmd

:: Launch the Desktop GUI (builds Release Win64 automatically if needed)
run_gui.bat

:: Run the full DUnitX verification suite (FastMM5 leak checking enabled)
tests\run_tests.cmd

:: Build dist\PVDCalc-Setup-1.1.0.exe (requires Inno Setup 6)
installer\build-installer.bat
```

Run the end-to-end MCP stdio smoke session (`15/15` tools, `inbox\` SHA-256 and `log\calls.jsonl` audit):

```powershell
pwsh -NoProfile -File smoke\session.ps1
```

---

## Citation

If you use `PVDCalc` in published research, please cite:

```bibtex
@software{penkov_pvdcalc_2026,
  author  = {Penkov, Oleksiy},
  title   = {PVDCalc: Open-Source Win64 Magnetron Sputtering Simulator},
  version = {1.1.0},
  year    = {2026},
  url     = {https://github.com/OleksiyPenkov/PVDCalc},
  license = {MIT}
}
```

## Changelog & License

- Release history: [CHANGELOG.md](CHANGELOG.md)
- License: [MIT License](LICENSE)
