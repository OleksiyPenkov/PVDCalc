# PVDCalc

> **TL;DR:** `PVDCalc` is an open-source, 100% Pure Embarcadero Delphi 13 Win64 magnetron sputtering simulator. It couples reactive `O2`/`N2` target physics, 3D ZBL/Kr-C gas transport, moving-blade kinematics, and bipolar **substrate** sheaths to generate thickness maps and **LAMMPS** arrival packages.

## Capabilities (Plan 1 — Core Physics Engine & CLI)

1. **Generalized Multi-Gas Reactive Target Physics (`PVDCalc.BergReactive.pas`):** Solves steady-state hysteresis sweeps and transient ODEs for arbitrary $\text{M}_x\text{R}_y$ oxides (`SiO2`, `TiO2`, `Al2O3`), nitrides (`TiN`, `Si3N4`, `AlN`, `BN`, `CNx`), and competitive `Ar + O2 + N2` oxynitrides on the $(\theta_{\text{O}}, \theta_{\text{N}})$ simplex.
2. **Multi-Species Racetrack and BCA Target Emitter (`PVDCalc.TargetBCA.pas`):** Samples parametric annular Gaussian or imported `Magpylib`/`FEMM` $B$-field CSV racetracks. Emits elemental species for compound targets (`B` and `C` for `B4C`), Thompson/Yamamura sputtered neutrals, Eckstein reflected $\text{Ar}^0$ and dissociatively reflected $\text{O}^0/\text{N}^0$, and cathode-fall negative ions ($\text{O}^-$, optional $\text{CN}^-$ on carbon targets, zero unbound atomic $\text{N}^-$).
3. **3D Screened-Potential Gas Transport & Moving-Blade Kinematics (`PVDCalc.ScatteringZBL.pas`, `PVDCalc.Geometry.pas`, `PVDCalc.TransportMC.pas`):** Precomputes `256 × 256` Gauss-Mehler ZBL and Kr-C collision tables across `Ar`, `O2`, and `N2` with thermal gas targets, Rossnagel rarefaction, $\text{O}^-/\text{CN}^-$ stripping, `static`/`rotate` **substrate** modes, `sequential`/`cosputter` source modes, and fast ballistic projection across sub-millimeter moving linear blades (`0.3 mm` gap). Runs `10^6` particles in milliseconds across CPU threads with zero external runtime dependencies.
4. **Bipolar Substrate Bias & Sheath Solver (`PVDCalc.SheathBipolar.pas`):** Models negative bias (Child-Langmuir sheath + 1D Monte Carlo `Ar+`/`O2+`/`N2+` charge-exchange), floating and capacitive insulating **substrates** (`0.5 mm` glass under DC/pulsed-DC/RF), and positive bias via the Baalrud/Lieberman critical area ratio $\mu_c$ (electron-collecting sheath with Boltzmann positive-ion suppression and electron heating vs. global anode lock).
5. **Versioned `.pvdx` Projects & LAMMPS / `LEdit` Export (`PVDCalc.ProjectIO.pas`, `PVDCalc.LammpsExport.pas`):** Exports `arrival_summary.json` (fluxes, $J_i/J_n$, post-sheath stress proxies $E_{\text{dep}}$ and $P^*$), normalized 3D/2D arrival distributions, `impacts_schedule.dat` (`units metal`, mass-ratio molecular impact splitting), and stock **LAMMPS** `deposit_stream.in` with synchronized `LEdit` (`## Name:Value` and `#var--->`) headers.
6. **Headless Win64 CLI & DUnitX Verification Suite (`PVDCalcCLI.exe`, `PVDCalcTests.exe`):** Verifies analytical and physics benchmarks `V1`–`V6` (`38/38` tests passing, `0` memory leaks, `0` compiler warnings).

## Building from Source (Embarcadero Delphi 13 Win64)

Run from the repository root:

```cmd
build.cmd
```

This builds Debug and Release Win64 `out\bin\PVDCalcCLI.exe`, Debug Win64 `out\bin\PVDCalcTests.exe`, and stages `data\` into `out\bin\data\`.

Run the full DUnitX verification suite (`V1`–`V6`):

```cmd
tests\run_tests.cmd
```

## CLI Usage

```cmd
out\bin\PVDCalcCLI.exe validate data\default_ads_c310.pvdx
out\bin\PVDCalcCLI.exe reactive data\default_ads_c310.pvdx --gas O2 --max-sccm 20 --out reactive_o2.csv
out\bin\PVDCalcCLI.exe reactive data\default_ads_c310.pvdx --gas N2 --max-sccm 20 --out reactive_n2.csv
out\bin\PVDCalcCLI.exe calc data\default_ads_c310.pvdx --particles 500000 --out out\run_calc
out\bin\PVDCalcCLI.exe export-lammps data\default_ads_c310.pvdx --probe 0 --impacts 10000 --out out\run_lammps
```

## Roadmap

- **Plan 1 (Complete):** VCL-free core physics engine (`Ar + O2 + N2`), `.pvdx` IO, **LAMMPS**/`LEdit` exporter, `PVDCalcCLI.exe`, and DUnitX benchmarks `V1`–`V6`.
- **Plan 2 (Next):** LFPSO inverse chamber calibration (`fit_chamber`), process and linear-blade optimization (`optimize_process`), ADS/Profilm/XRR importers, optional D3D11 HLSL compute shader, and benchmark `V7`.
- **Plan 3:** Stdio JSON-RPC 2.0 MCP server (`PVDCalcMCP.exe`, `13` tools + async jobs) and benchmark `V8`.
- **Plan 4:** Native Win64 VCL Desktop GUI (`PVDCalc.exe`), offline HTML Help, and Inno Setup 6 installer.

## License

MIT License — see [LICENSE](LICENSE).
