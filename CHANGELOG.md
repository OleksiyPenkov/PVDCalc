# Changelog

All notable changes to `PVDCalc` are documented in this file.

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
