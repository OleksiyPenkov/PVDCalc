# PVDCalc Plan 1: Core Multi-Species Physics Engine & CLI Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the VCL-free Pure Delphi 13 Win64 core physics engine (`Ar + O2 + N2` reactive Berg model, multi-species BCA emitter, 3D ZBL/Kr-C transport with `0.3 mm` moving-blade kinematics, bipolar **substrate** sheath, `.pvdx` JSON IO, and **LAMMPS**/`LEdit` exporter), headless CLI (`PVDCalcCLI.exe`), and DUnitX verification suite (`PVDCalcTests.exe` benchmarks `V1`–`V6`).

**Architecture:** One VCL-free Object Pascal library (`src\core\`) owns all physics, units, and file formats, compiled once into `PVDCalcCLI.exe` and `PVDCalcTests.exe` via RAD Studio 37.0 `msbuild` (`Win64`). Multi-threaded CPU transport uses per-thread `Xoshiro256**` PRNGs and precomputed `256 × 256` ZBL/Kr-C lookup tables to run `10^6` particles in `< 50 ms`.

**Tech Stack:** Embarcadero Delphi 13 (`Studio\37.0`, `dcc64.exe`, `Win64`), RTL `System.JSON` / `System.Math` / `System.Threading`, DUnitX console runner (`ReportMemoryLeaksOnShutdown := True`).

**Spec:** [`D:\DelphiProjects\PVDCalc\docs\superpowers\specs\2026-12-18-pvdcalc-design.md`](file:///D:/DelphiProjects/PVDCalc/docs/superpowers/specs/2026-12-18-pvdcalc-design.md)

---

## 4-Plan Subsystem Roadmap

`PVDCalc` splits cleanly into four independently buildable and DUnitX-verified plans:

1. **Plan 1 (This Document):** Core multi-species physics (`Ar + O2 + N2`), `.pvdx` IO, **LAMMPS**/`LEdit` exporter, `PVDCalcCLI.exe` (`calc`, `reactive`, `export-lammps`, `validate`), and benchmarks `V1`–`V6`.
2. **Plan 2:** LFPSO inverse fitter (`fit_chamber`), `optimize_process` (`blade_ramp` NNLS + `process_setpoints` LFPSO), ADS/Profilm/XRR importers, optional D3D11 HLSL compute shader (`PVDCalc.GpuTransport.pas`), and benchmark `V7`.
3. **Plan 3:** Stdio JSON-RPC 2.0 MCP server (`PVDCalcMCP.exe`, all `13` tools + async job queue) and benchmark `V8`.
4. **Plan 4:** Native Win64 VCL Desktop GUI (`PVDCalc.exe`), offline HTML Help, and Inno Setup 6 installer.

---

## Global Constraints

- Target **Embarcadero Delphi 13** (`C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\rsvars.bat`), **Win64** (`msbuild /t:Build /p:Platform=Win64`; never `/t:Make`).
- Keep `src\core\` 100% free of `Vcl.*` units and zero non-Delphi compilers or runtimes.
- Internal canonical units: lengths `mm`, thicknesses and rates **Å** (`1 nm = 10 Å`), energy and $k_B T_e$ `eV`, potentials `V`, currents `A`, gas density `mm^-3`, angles `rad`.
- World frame: **substrate** center at `(0, 0, 0)`, arrival normal along `-Z` ($\theta = \arccos(-v_z / |\mathbf{v}|) \in [0, \pi/2]$).
- Use **`substrate`** (bare plate/wafer/slide) and **`specimen`** (coated sample) consistently across all code, UI labels, tests, and documentation.
- X-ray mirror benchmarks (`W/B4C`, `Ru/C`, `W/Si`, `Cu/Ru`) run on **glass substrates** with **`DC_B` only**.
- Pair every object `Create` with `try / finally / Free`; run `PVDCalcTests.exe` with `ReportMemoryLeaksOnShutdown := True` (`0` leaks required).
- Code comments are prohibited by default; every comment must prove its right to exist.
- Preserve CRLF line endings and UTF-8 encoding on all `.pas`, `.dpr`, and `.dproj` files.
- Never run `git push`, modify global Git config, or write measured datasets into `D:\DelphiProjects\PVDCalc\`.

## Review Focus

Five input classes and failure modes most likely to bite users, each pinned to a test in its owning task:

1. **Vacuum gas pressure (`p_Ar = 0, p_O2 = 0, p_N2 = 0`):** Mean free path must evaluate cleanly to ballistic flight (`+Inf`) with zero division-by-zero in `TransportMC` and collisionless transit in `SheathBipolar` (pinned in Task 5 `TestVacuumBallisticZeroPressure` and Task 6 `TestV5NegativeBiasChildLangmuirAndCollisionlessPeak`).
2. **Pure DC bias on insulating `0.5 mm` glass substrate (`is_insulating = True`, `bias_mode = bmDC`):** Surface potential must clamp to floating potential $V_f$ and raise diagnostic flag `sfInsulatingDcClamped` rather than applying raw `bias_V` (pinned in Task 6 `TestInsulatingGlassDcClamp`).
3. **Pure `Ar + N2` discharge on non-carbon vs. carbon targets (`Ti`/`Si` vs. `C`/`B4C`):** Must emit `0` atomic $\text{N}^-$ on `Ti`/`Si` while emitting fast dissociatively reflected $\text{N}^0_{\text{refl}}$; must emit molecular $\text{CN}^-$ only when `nitride_neg_ion_species = 'CN-'` (pinned in Task 3 `TestNitrogenNoAtomicNegIonAndCnOption`).
4. **Co-reactive `Ar + O2 + N2` saturation corner:** High simultaneous `Q_O2` and `Q_N2` must strictly preserve the coverage simplex $\theta_{\text{O}} \ge 0,\ \theta_{\text{N}} \ge 0,\ \theta_{\text{O}} + \theta_{\text{N}} \le 1$ without negative metal fraction or NaN (pinned in Task 2 `TestCoReactiveSimplexInvariant`).
5. **Heteronuclear molecular impact splitting (`CN-`) and homonuclear (`N2+`, `O2+`) LAMMPS export:** When `split_molecular_impacts = True`, constituent atoms share impact velocity $\mathbf{v}$ so energy splits by mass ratio $M_a / (M_a + M_b)$ (`46.16% C / 53.84% N` for `CN-`), conserving momentum and total kinetic energy to `< 1e-12` (pinned in Task 7 `TestMolecularImpactMassWeightedSplit`).

---

## File Structure (Plan 1 Deliverables)

```text
D:\DelphiProjects\PVDCalc\
  .gitignore                           Excludes out\, dist\, *.dcu, *.local, *.dsk, *.identcache
  build.cmd                            Builds Debug + Release Win64 CLI and Tests; stages data\
  PVDCalcCLI.dproj / PVDCalcCLI.dpr    Win64 console CLI -> out\bin\PVDCalcCLI.exe
  data\
    materials.json                     Elements + oxide/nitride M_x R_y tables (Ar, O2, N2, Si, Ti, Al, W, Ru, Mo, Cu, C, B, B4C)
    default_ads_c310.pvdx              Baseline C310 ADS 4-inch magnetron + LVF blade preset
  src\
    core\
      PVDCalc.Types.pas                Canonical units, enums, records, Xoshiro256** PRNG
      PVDCalc.Materials.pas            JSON material loader + oxide/nitride stoichiometry lookup
      PVDCalc.BergReactive.pas         Generalized M_x R_y & co-reactive (O2 + N2) steady-state + ODE solver
      PVDCalc.TargetBCA.pas            Racetrack emitter + elemental/reflected/negative-ion sampler
      PVDCalc.ScatteringZBL.pas        256x256 ZBL/Kr-C Gauss-Mehler LUTs + Ar/O2/N2 collisions + O^-/CN^- stripping
      PVDCalc.Geometry.pas             Analytic 3D chamber, chimney, shutter, bezel, moving blade intersections
      PVDCalc.TransportMC.pas          Lock-free threaded 3D MC, Rossnagel rarefaction, blade projection, probes
      PVDCalc.SheathBipolar.pas        Conductive/insulating coupling, CX MC (Ar/O2/N2), Regimes 1/2/3a/3b
      PVDCalc.ProjectIO.pas            Versioned .pvdx UTF-8 JSON reader/writer (System.JSON)
      PVDCalc.LammpsExport.pas         arrival_summary.json, ead3d/ead2d, impacts_schedule.dat, deposit_stream.in (LEdit sync)
    cli\
      PVDCalc.CliRunner.pas            CLI parser and commands (calc, reactive, export-lammps, validate)
  tests\
    run_tests.cmd                      Builds and runs Win64 DUnitX suite (optional --run:<Filter>)
    PVDCalcTests.dproj / .dpr          DUnitX runner with ReportMemoryLeaksOnShutdown := True
    Test.TypesMaterials.pas            Task 1 unit tests
    Test.BergReactive.pas              Task 2 + Benchmark V4 (oxide + nitride + co-reactive)
    Test.TargetBCA.pas                 Task 3 unit tests
    Test.ScatteringZBL.pas             Task 4 + Benchmark V3
    Test.TransportGeometry.pas         Task 5 + Benchmarks V1 and V2
    Test.SheathBipolar.pas             Task 6 + Benchmark V5
    Test.ProjectLammpsIO.pas           Task 7 + Benchmark V6
    Test.CliPlan1.pas                  Task 8 end-to-end CLI tests (LVF Si/SiO2, W/B4C, TiN)
```

---

## Tasks

### Task 1: Project Scaffolding, Canonical Types, PRNG, and Materials Database

**Files:**
- Create: `D:\DelphiProjects\PVDCalc\.gitignore`, `build.cmd`, `tests\run_tests.cmd`, `tests\PVDCalcTests.dproj`, `tests\PVDCalcTests.dpr`, `data\materials.json`, `src\core\PVDCalc.Types.pas`, `src\core\PVDCalc.Materials.pas`, `tests\Test.TypesMaterials.pas`

**Interfaces:**
- Consumes: Delphi 13 RTL (`System.SysUtils`, `System.Math`, `System.JSON`, `System.Generics.Collections`)
- Produces:
  - `PVDCalc.Types`: `TVec3`, `TPvdSourceKind = (pskMagnetron, pskEvaporator)`, `TSubstrateMotion = (smStatic, smRotate)`, `TSourceMode = (srmSequential, srmCosputter)`, `TBiasMode = (bmFloating, bmDC, bmPulsedDC, bmRF)`, `TPotentialModel = (pmZBL, pmKrC)`, `TSpeciesKind = (skTargetNeutral, skReflectedGas, skPositiveIon, skNegativeIon, skCxNeutral)`, `TXoshiro256`, unit converters (`NmToAngstrom`, `AngstromToNm`, `MTorrToPa`, `PressureToDensityMm3`, `EvToVelocityMmPerUs`, `VelocityMmPerUsToEv`, `EvToVelocityAps`).
  - `PVDCalc.Materials`: `TCompoundSpec` (`Formula`, `MetalStoichX`, `ReactiveStoichY`, `DensityGcm3`, `SurfaceBindingEv`, `SputterYieldAt500eV`, `GammaSEE`, `DischargeVoltageV`, `AlphaTarget`, `AlphaWall`, `NegIonSpecies`, `NegIonYield`), `TMaterialEntry` (`Symbol`, `AtomicNumberZ`, `MassAmu`, `DensityGcm3`, `SurfaceBindingEv`, `MetallicYieldAt500eV`, `GammaSEE`, `MetallicVoltageV`, `IsCompoundTarget`, `Components: TArray<TElementFraction>`, `Oxide: TCompoundSpec`, `Nitride: TCompoundSpec`), `TMaterialLibrary.LoadFromFile(const APath: string)`, `FindBySymbol(const ASymbol: string; out AEntry: TMaterialEntry): Boolean`.

- [ ] **Step 1: Scaffold Win64 build/test harness and write failing `tests\Test.TypesMaterials.pas`**

Create `.gitignore`, `build.cmd`, `tests\run_tests.cmd` (matching `TriboContact`'s `rsvars.bat` + `msbuild /p:Platform=Win64` pattern), `tests\PVDCalcTests.dproj`, `tests\PVDCalcTests.dpr`, `data\materials.json` (with entries `Ar`, `O2`, `N2`, `Si`, `Ti`, `Al`, `W`, `Ru`, `Mo`, `Cu`, `C`, `B`, `B4C`), and `tests\Test.TypesMaterials.pas` with tests:
```pascal
procedure TestUnitConversions;
// Assert: NmToAngstrom(12.5) = 125.0; MTorrToPa(2.0) = 0.2666447 (tol 1e-5);
// Assert: PressureToDensityMm3(0.0, 300.0) = 0.0;
// Assert: PressureToDensityMm3(0.2666447, 300.0) = 6.4375e10 (tol 1e-3 rel);
// Assert: EvToVelocityAps(10.0, 28.085) round-trips within 1e-12.

procedure TestXoshiroDeterminismAndRange;
// Assert: Same seed gives identical 1000-sample sequence; Jump produces distinct stream; all NextDouble in [0, 1).

procedure TestMaterialsOxideNitrideAndB4C;
// Assert: Si has Oxide SiO2 (x=1, y=2, NegIonSpecies='O-') and Nitride Si3N4 (x=3, y=4, NegIonSpecies='none');
// Assert: Ti has Nitride TiN (x=1, y=1, NegIonSpecies='none');
// Assert: B4C has IsCompoundTarget=True with Components B (0.8) and C (0.2) and Nitride NegIonSpecies='CN-'.
```

- [ ] **Step 2: Run test to verify it fails before implementation**

Run: `cmd /c D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.TypesMaterials`
Expected: FAIL (missing units `PVDCalc.Types` / `PVDCalc.Materials`).

- [ ] **Step 3: Implement `src\core\PVDCalc.Types.pas` and `src\core\PVDCalc.Materials.pas`**

Implement canonical physical constants (`kB`, `eCharge`, `uAmuKg`), `TXoshiro256` with `SplitMix64` seeding and `Jump`, strict boundary unit converters, and `TMaterialLibrary` parsing `data\materials.json` via `System.JSON` with leak-free cleanup.

- [ ] **Step 4: Run tests to verify PASS and zero memory leaks**

Run: `cmd /c D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.TypesMaterials`
Expected: `All tests passed`, exit code `0`, zero memory leak warnings.

- [ ] **Step 5: Checkpoint**

Verify `git status` shows only Task 1 files (commit only if the user authorized local Git commits for this workspace).

---

### Task 2: Generalized Multi-Gas (`O2` + `N2` + Co-Reactive) Berg Reactive Model (`V4`)

**Files:**
- Create: `src\core\PVDCalc.BergReactive.pas`, `tests\Test.BergReactive.pas`
- Modify: `tests\PVDCalcTests.dpr` (register `PVDCalc.BergReactive` and `Test.BergReactive`)

**Interfaces:**
- Consumes: `PVDCalc.Types`, `PVDCalc.Materials` (`TMaterialEntry`, `TCompoundSpec`)
- Produces:
  - `TBergInput` (`Target: TMaterialEntry`, `TargetAreaMm2`, `WallAreaMm2`, `PumpSpeedLps`, `IonCurrentA`, `GasTempK`, `FlowO2Sccm`, `FlowN2Sccm`, `OxideOverNitrideDisplacementRate`, `AlphaTargetO2`, `AlphaWallO2`, `AlphaTargetN2`, `AlphaWallN2`)
  - `TBergState` (`ThetaTargetO`, `ThetaTargetN`, `ThetaWallO`, `ThetaWallN`, `PartialPressureO2Pa`, `PartialPressureN2Pa`, `DischargeVoltageV`, `EffectiveGammaSEE`, `EffectiveMetalYield`, `EffectiveOxideYield`, `EffectiveNitrideYield`, `ResidualNorm`)
  - `TBergSweepPoint` (`FlowSccm`, `State: TBergState`)
  - `SolveBergSteadyState(const AInput: TBergInput; const AInitThetaO, AInitThetaN: Double): TBergState`
  - `RunBergHysteresisSweep(const AInput: TBergInput; AGasIsN2: Boolean; AMaxFlowSccm: Double; ASteps: Integer; out AUpSweep, ADownSweep: TArray<TBergSweepPoint>)`
  - `IntegrateBergTransient(const AInput: TBergInput; const AInitial: TBergState; ADurationSec, ADtSec: Double): TArray<TBergState>`

- [ ] **Step 1: Write failing `tests\Test.BergReactive.pas` (Benchmark `V4` + Review Focus #4)**

Include tests:
```pascal
procedure TestV4OxideSiO2HysteresisMatches3051Window;
// Sweep O2 0..20 sccm up and down on 4-inch Si target at 0.55..0.64 A.
// Assert: ResidualNorm < 1e-6 at every steady-state point;
// Assert: Distinct upper (poisoning) and lower (de-poisoning) transition flows exist (Q_up > Q_down);
// Assert: Metallic branch V_d near 800 V (+/-5%) and poisoned branch V_d near 385 V (+/-5%);
// Assert: Transition occurs within +/-15% of C310 ADS 10 sccm O2 window.

procedure TestV4NitrideTiNAndSi3N4Stoichiometry;
// Run Ti + N2 (y/x = 1) and Si + N2 (y/x = 4/3).
// Assert: Steady-state residual < 1e-6; higher y/x stoichiometry shifts Si3N4 poisoning flow vs TiN in exact ratio (2*x/y);
// Assert: Pure N2 run keeps ThetaTargetO = 0 and PartialPressureO2Pa = 0.

procedure TestCoReactiveSimplexInvariant;
// Review Focus #4: FlowO2Sccm = 50, FlowN2Sccm = 50 in both steady-state and transient ODE (120 s).
// Assert: ThetaTargetO >= 0, ThetaTargetN >= 0, ThetaTargetO + ThetaTargetN <= 1.0 + 1e-12, no NaN;
// Assert: Same simplex bound holds on ThetaWallO + ThetaWallN <= 1.0 + 1e-12.
```

- [ ] **Step 2: Run test to verify failure**

Run: `cmd /c D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.BergReactive`
Expected: FAIL (missing `PVDCalc.BergReactive`).

- [ ] **Step 3: Implement `src\core\PVDCalc.BergReactive.pas`**

Implement the generalized $\text{M}_{x_g}\text{R}_{y_g}$ chemisorption term $(2 x_g / y_g)\,\alpha_{t,g} F_g (1 - \theta_{t,\text{O}} - \theta_{t,\text{N}})$, total reactive gas mass balance $Q_g = Q_{\text{pump}}(p_g) + Q_{\text{target}} + Q_{\text{wall}}$ (with multi-target summation helper for `cosputter`), damped Newton/continuation steady-state solver for upper and lower hysteresis branches, and simplex-clamped RK4 transient integrator.

- [ ] **Step 4: Run test to verify Benchmark `V4` passes**

Run: `cmd /c D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.BergReactive`
Expected: PASS, exit code `0`, `0` leaks.

---

### Task 3: Multi-Species Racetrack & BCA Target Birth Sampler

**Files:**
- Create: `src\core\PVDCalc.TargetBCA.pas`, `tests\Test.TargetBCA.pas`
- Modify: `tests\PVDCalcTests.dpr`

**Interfaces:**
- Consumes: `PVDCalc.Types`, `PVDCalc.Materials`, `PVDCalc.BergReactive`
- Produces:
  - `TRacetrackProfile` (`UseImportedBField: Boolean`, `RadiusR0Mm`, `SigmaRMm`, `TargetRadiusMm`, `RadialBinsMm`, `RadialCdf: TArray<Double>`)
  - `TBirthParticle` (`PosLocalMm: TVec3`, `DirLocal: TVec3`, `EnergyEv: Double`, `MassAmu: Double`, `AtomicNumberZ: Integer`, `SpeciesKind: TSpeciesKind`, `SpeciesName: string`, `ChargeSign: ShortInt`)
  - `TTargetEmissionRates` (`SputteredRatesPerS: TArray<TSpeciesFluxPair>`, `ReflectedArRatePerS`, `ReflectedORatePerS`, `ReflectedNRatePerS`, `NegIonRatePerS`, `NegIonSpecies: string`)
  - `LoadBFieldCsvToRacetrack(const AFilePath: string; ATargetRadiusMm: Double): TRacetrackProfile` (1D `(r_mm, Br_mT, Bz_mT)` or 2D `(r_mm, z_mm, Br_mT, Bz_mT)`, unit header `mT`/`T`/`G`)
  - `ComputeTargetEmissionRates(const AMat: TMaterialEntry; const ABerg: TBergState; AIonCurrentA, APressureArPa: Double; ANegIonYieldOverride: Double): TTargetEmissionRates`
  - `SampleTargetParticle(var ARng: TXoshiro256; const AMat: TMaterialEntry; const ARacetrack: TRacetrackProfile; const ABerg: TBergState; const ARates: TTargetEmissionRates; ASelectKind: TSpeciesKind; const ASpeciesName: string): TBirthParticle`

- [ ] **Step 1: Write failing `tests\Test.TargetBCA.pas` (including Review Focus #3)**

Include tests:
```pascal
procedure TestB4CEmitsSeparateElementalBAndC;
// Assert: ComputeTargetEmissionRates on B4C emits distinct 'B' (Z=5, M=10.811) and 'C' (Z=6, M=12.011) at 4:1 atomic ratio, never an averaged species.

procedure TestThompsonEnergyAndYamamuraAngleBounds;
// Sample 200,000 Si neutrals at V_d = 500 V.
// Assert: All 0 < E <= E_max; peak energy matches U_s / 2 within 8%; DirLocal.Z > 0.

procedure TestHeavyTargetReflectedArVsLightTarget;
// Compare W (M=183.84) vs C (M=12.011) in Ar at 500 V.
// Assert: W ReflectedArRatePerS > 0.1 * IonFlux and mean E_Ar_refl > 40 eV; C ReflectedArRatePerS < 0.01 * IonFlux.

procedure TestNitrogenNoAtomicNegIonAndCnOption;
// Review Focus #3:
// Case A: Ti or Si in pure Ar+N2 (ThetaTargetN=0.9, ThetaTargetO=0): NegIonRatePerS = 0.0; ReflectedNRatePerS > 0 with mean E in [20, 250] eV.
// Case B: B4C in Ar+N2 (NegIonSpecies='CN-'): NegIonSpecies = 'CN-' and NegIonRatePerS > 0 with E0 >= e*V_d.
// Case C: Si in Ar+O2 (ThetaTargetO=0.9): NegIonSpecies = 'O-' and E0 >= e*V_d.

procedure TestBFieldCsvImportUnitConversion;
// Parse inline temp CSV in mT, T, and G; assert identical normalized RadialCdf peak at r_0 where Bz crosses 0 and |Br| peaks.
```

- [ ] **Step 2: Run test to verify failure**

Run: `cmd /c D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.TargetBCA`
Expected: FAIL.

- [ ] **Step 3: Implement `src\core\PVDCalc.TargetBCA.pas`**

Implement analytical inverse-CDF Thompson sampling, Yamamura $\cos^\alpha \theta$ polar sampling, Eckstein/Biersack mass-ratio particle/energy reflection for $\text{Ar}^+$ at $e V_d$ plus dissociative $\text{O}_2^+$ / $\text{N}_2^+$ impacts at $\tfrac{1}{2} e V_d$, negative-ion normal-beam launcher ($\text{O}^-$ and configured $\text{CN}^-$ only; `0` atomic $\text{N}^-$), and CSV/TSV $B$-field racetrack parser.

- [ ] **Step 4: Run test to verify PASS**

Run: `cmd /c D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.TargetBCA`
Expected: PASS, exit code `0`, `0` leaks.

---

### Task 4: Universal ZBL / Kr-C `256 × 256` Scattering Tables and Multi-Gas Collision Kinematics (`V3`)

**Files:**
- Create: `src\core\PVDCalc.ScatteringZBL.pas`, `tests\Test.ScatteringZBL.pas`
- Modify: `tests\PVDCalcTests.dpr`

**Interfaces:**
- Consumes: `PVDCalc.Types`
- Produces:
  - `TScatteringPairLUT` (`ProjZ`, `GasZ`, `ProjMassAmu`, `GasMassAmu`, `Potential: TPotentialModel`, `ChiMinRad`, `GridChi: TArray<Double>` (`256*256`), `SigmaTotAtEnergyMm2(AEcmEv: Double): Double`, `LookupChiRad(AEcmEv, ABNorm: Double): Double`)
  - `TMultiGasMixture` (`GasZ: array[0..2] of Integer`, `GasMassAmu: array[0..2] of Double`, `PartialDensityMm3: array[0..2] of Double`, `GasTempK: Double`) — indices `0 = Ar`, `1 = O2`, `2 = N2`
  - `BuildScatteringLUT(AProjZ: Integer; AProjMass: Double; AGasZ: Integer; AGasMass: Double; APotential: TPotentialModel; AChiMinDeg: Double = 1.0): TScatteringPairLUT`
  - `CollideBinary3D(var ARng: TXoshiro256; const ALut: TScatteringPairLUT; var AVProjMmUs: TVec3; AGasTempK: Double)`
  - `NegativeIonStripCrossSectionMm2(const ASpecies: string; AEnergyEv: Double): Double`

- [ ] **Step 1: Write failing `tests\Test.ScatteringZBL.pas` (Benchmark `V3`)**

Include tests:
```pascal
procedure TestV3BinaryCollisionEnergyMomentumConservation;
// Run 10,000 CollideBinary3D events for W-Ar, Si-Ar, Si-O2, Ti-N2 with thermal gas target.
// Assert: Center-of-mass momentum and total kinetic energy conserved to < 1e-12 on every collision.

procedure TestV3CutoffConvergenceOneDegVsHalfDeg;
// Compare momentum-transfer cross-section and mean energy after 100 mm in 2 mTorr Ar for ChiMinDeg=1.0 vs 0.5.
// Assert: Relative difference < 1.0%.

procedure TestV3WestwoodThermalizationScaling;
// Track 50,000 Si neutrals (initial 5 eV) across p*d = 1, 5, 10, 30 mTorr*cm in Ar at 300 K.
// Assert: Mean final energy decays monotonically toward thermal floor (3/2 kB T_g ~ 0.039 eV) and matches Westwood thermalization scale within 15%.
```

- [ ] **Step 2: Run test to verify failure**

Run: `cmd /c D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.ScatteringZBL`
Expected: FAIL.

- [ ] **Step 3: Implement `src\core\PVDCalc.ScatteringZBL.pas`**

Implement universal ZBL (4-exponential) and Kr-C (3-exponential) screening functions, Gauss-Mehler quadrature for distance of closest approach $r_0$ and scattering angle $\chi(E_{\text{cm}}, b)$, bilinear `256 × 256` log-$E_{\text{cm}}$ lookup table, 3D thermal Maxwellian partner sampling, and $\text{O}^-$ / $\text{CN}^-$ detachment cross-section fits.

- [ ] **Step 4: Run test to verify Benchmark `V3` passes**

Run: `cmd /c D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.ScatteringZBL`
Expected: PASS, exit code `0`, `0` leaks.

---

### Task 5: 3D Analytic Chamber Geometry, Threaded Transport MC, and Moving-Blade Kinematics (`V1`, `V2`)

**Files:**
- Create: `src\core\PVDCalc.Geometry.pas`, `src\core\PVDCalc.TransportMC.pas`, `tests\Test.TransportGeometry.pas`
- Modify: `tests\PVDCalcTests.dpr`

**Interfaces:**
- Consumes: `PVDCalc.Types`, `PVDCalc.Materials`, `PVDCalc.BergReactive`, `PVDCalc.TargetBCA`, `PVDCalc.ScatteringZBL`
- Produces:
  - `TChamberGeometry` (`ChamberRadiusMm`, `ChamberHeightMm`, `WallAreaMm2`, `ChimneyEnabled`, `ChimneyRadiusMm`, `ChimneyHeightMm`, `ShutterOpen: Boolean`, `SubstrateWidthXMm`, `SubstrateWidthYMm`, `HolderAreaMm2`, `BladeEnabled`, `BladeGapZMm`, `BladeEdgeXMm`)
  - `TBladeTrajectory` (`TimesSec`, `BladePosXMm: TArray<Double>`)
  - `TMdProbeSpec` (`Name: string`, `XMm`, `YMm`, `RadiusMm: Double`)
  - `TBladePlanePacket` (`Xb, Yb, Vx, Vy, Vz, EnergyEv: Single`, `SpeciesIdx: Byte`, `Weight: Single`)
  - `TTransportResult` (`GridNx, GridNy: Integer`, `ThicknessAngstrom: TArray<Double>`, `FluxBySpecies: TArray<TArray<Double>>`, `MeanEnergyEv`, `MeanPolarRad`, `DepEnergyPerAtomEv`, `PeeningMomentumPStar`, `SubstrateThetaO`, `SubstrateThetaN: TArray<Double>`, `Probe3DEad: TArray<TProbeEad3D>`, `BladePackets: TArray<TBladePlanePacket>`, `GasTempProfileK: TArray<Double>`, `ElapsedMs: Double`)
  - `RunTransportMC(const AConfig: TTransportConfig): TTransportResult`
  - `EvaluateBladeTrajectoryFast(const APackets: TArray<TBladePlanePacket>; const ATraj: TBladeTrajectory; ABladeGapZMm: Double; AGridNx, AGridNy: Integer; AWidthXMm, AWidthYMm: Double): TArray<Double>`

- [ ] **Step 1: Write failing `tests\Test.TransportGeometry.pas` (Benchmarks `V1`, `V2`, and Review Focus #1)**

Include tests:
```pascal
procedure TestV1VacuumRingCosineVsAnalyticalIntegral;
// p_Ar = p_O2 = p_N2 = 0, ring source r0 = 32 mm, d = 100 mm, 10^7 particles (or 2e6 in Debug + 1e7 flag).
// Assert: Radial profile h(r) matches exact analytical ring-cosine view-factor integral within < 1.0% max rel error.

procedure TestVacuumBallisticZeroPressure;
// Review Focus #1: p_Ar = 0, p_O2 = 0, p_N2 = 0 -> zero NaN, zero DivByZero, 0 gas collisions recorded.

procedure TestV2MovingBladePenumbraFastVsExactAndTimeSliced;
// Delta_z = 0.3 mm straight-edge blade at x = 0 mm:
// 1) In vacuum, fast kinematic projection matches exact geometric view-factor penumbra within < 1.5% RMSE.
// 2) At 2 mTorr Ar (15 mm linear sweep), EvaluateBladeTrajectoryFast matches full time-sliced 3D MC within < 1.5% RMSE.

procedure TestSubstrateRotateCosputterAndReactiveDensity;
// Assert: smRotate produces azimuthally uniform radial map; srmCosputter sums fluxes into shared T_g(z);
// Assert: Local Si -> SiO2 oxidation shifts thickness by ~2.2x molar-volume ratio; IncludeResputtering reduces thickness map while leaving incident FluxBySpecies unchanged.
```

- [ ] **Step 2: Run test to verify failure**

Run: `cmd /c D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.TransportGeometry`
Expected: FAIL.

- [ ] **Step 3: Implement `src\core\PVDCalc.Geometry.pas` and `src\core\PVDCalc.TransportMC.pas`**

Implement analytic ray intersections (cylinder, frustum chimney, bezel, blade plane, substrate plane), lock-free multi-threaded `TThread` batch workers with thread-local `Xoshiro256**` and histograms, 2-pass Rossnagel axial rarefaction $T_g(z)$, multi-gas `Ar/O2/N2` collision sampling with `p_total = 0` ballistic guard, local **substrate** oxide/nitride stoichiometry density conversion, optional Yamamura resputtering, `64 × 64` scalar grid + `K` 3D `(64 × 32 × 36)` MD probes, and fast ballistic blade-gap projection.

- [ ] **Step 4: Run test to verify Benchmarks `V1` and `V2` pass**

Run: `cmd /c D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.TransportGeometry`
Expected: PASS, exit code `0`, `0` leaks.

---

### Task 6: Bipolar Substrate Sheath and Bias Solver (`V5`)

**Files:**
- Create: `src\core\PVDCalc.SheathBipolar.pas`, `tests\Test.SheathBipolar.pas`
- Modify: `tests\PVDCalcTests.dpr`

**Interfaces:**
- Consumes: `PVDCalc.Types`, `PVDCalc.TransportMC`
- Produces:
  - `TSheathDiagnosticFlag = (sfNone, sfInsulatingDcClamped, sfGlobalAnodeLock, sfElectronSheathActive)`
  - `TSheathDiagnosticFlags = set of TSheathDiagnosticFlag`
  - `TSheathInput` (`BiasMode: TBiasMode`, `BiasV`, `BiasOffV`, `BiasFreqKHz`, `BiasDuty`, `IsInsulating: Boolean`, `SubThicknessMm`, `SubEpsilonR`, `HolderAreaMm2`, `WallAreaMm2`, `PlasmaVp0V`, `ElectronTempEv`, `NiScale`, `MetalIonFrac`, `DissocO2Frac`, `DissocN2Frac`, `PressureArPa`, `PressureO2Pa`, `PressureN2Pa`, `GasTempK`, `DischargePowerW`, `LiftDMm`, `TargetMassAmu`)
  - `TSheathResult` (`EffectiveVpV`, `EffectiveSurfV`, `SheathDropV`, `SheathThicknessMm`, `CriticalAreaRatioMuC`, `BohmIonFluxMm2S`, `EffectivePosIonFluxMm2S`, `ElectronFluxMm2S`, `ElectronHeatingWCm2`, `IonToNeutralRatio`, `IonIedBinsEv`, `IonIedWeights`, `CxNeutralFluxMm2S`, `NegIonEnergyShiftEv`, `Flags: TSheathDiagnosticFlags`)
  - `SolveBipolarSheath(const AInput: TSheathInput; AArrivingMetalFluxMm2S: Double; ASeed: UInt64): TSheathResult`
  - `ApplySheathToProbeEad(const ASheath: TSheathResult; var AProbe: TProbeEad3D)`

- [ ] **Step 1: Write failing `tests\Test.SheathBipolar.pas` (Benchmark `V5` + Review Focus #1 & #2)**

Include tests:
```pascal
procedure TestV5NegativeBiasChildLangmuirAndCollisionlessPeak;
// Vacuum (p=0), conductive substrate, V_bias = -100 V, V_p0 = 15 V.
// Assert: SheathThicknessMm matches analytical Child-Langmuir within < 1.0%;
// Assert: > 99% of positive ions arrive at e*(V_p0 - V_bias) = 115 eV; NegIonEnergyShiftEv = -115 eV.

procedure TestV5CollisionalChargeExchangeTailArO2N2;
// At 5 mTorr Ar + N2, V_bias = -120 V:
// Assert: Primary peak attenuated by exp(-s_CL / lambda_cx) within 3%; CX neutral flux > 0; mean ion energy < 135 eV.

procedure TestInsulatingGlassDcClamp;
// Review Focus #2: IsInsulating = True (0.5 mm glass), BiasMode = bmDC, BiasV = -100 V (and +40 V).
// Assert: sfInsulatingDcClamped in Flags; EffectiveSurfV = V_f (within 0.1 V), NOT -100 V or +40 V.

procedure TestV5PulsedDcTwoLevelAndRfBimodal;
// Pulsed-DC (40 kHz, duty 0.6, V_on=-80 V, V_off=+5 V): IED exhibits two peaks weighted 0.6 / 0.4.
// RF (13.56 MHz) on 0.5 mm glass: capacitive division yields nonzero self-bias and bimodal width > 0.

procedure TestV5PositiveBiasRegime3aVsRegime3b;
// Regime 3a (small holder: A_holder / A_wall = 0.001 < mu_c ~ 0.0056, BiasV = +40 V):
//   Assert: sfElectronSheathActive in Flags; EffectiveSurfV > EffectiveVpV;
//   Assert: EffectivePosIonFluxMm2S monotonically decreases with BiasV; ElectronHeatingWCm2 > 0; NegIonEnergyShiftEv = +e*(V_surf - V_p) > 0.
// Regime 3b (large platen: A_holder / A_wall = 0.05 >= mu_c, BiasV = +40 V):
//   Assert: sfGlobalAnodeLock in Flags; EffectiveVpV > EffectiveSurfV.
```

- [ ] **Step 2: Run test to verify failure**

Run: `cmd /c D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.SheathBipolar`
Expected: FAIL.

- [ ] **Step 3: Implement `src\core\PVDCalc.SheathBipolar.pas`**

Implement local $n_i(r, d, p, P_d)$ scaling, multi-ion partitioning ($\text{Ar}^+, \text{M}^+, \text{O}_2^+, \text{O}^+, \text{N}_2^+, \text{N}^+$), conductive/insulating DC/pulsed-DC/RF coupling, 1D sheath CX Monte Carlo ($\text{Ar}^++\text{Ar}$, $\text{O}_2^++\text{O}_2$, $\text{N}_2^++\text{N}_2$), and exact Baalrud/Lieberman Regime 3a vs. Regime 3b global current-balance closure.

- [ ] **Step 4: Run test to verify Benchmark `V5` passes**

Run: `cmd /c D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.SheathBipolar`
Expected: PASS, exit code `0`, `0` leaks.

---

### Task 7: `.pvdx` JSON Project IO and LAMMPS / `LEdit` Exporter (`V6`)

**Files:**
- Create: `src\core\PVDCalc.ProjectIO.pas`, `src\core\PVDCalc.LammpsExport.pas`, `data\default_ads_c310.pvdx`, `tests\Test.ProjectLammpsIO.pas`
- Modify: `tests\PVDCalcTests.dpr`

**Interfaces:**
- Consumes: `PVDCalc.Types`, `PVDCalc.Materials`, `PVDCalc.BergReactive`, `PVDCalc.TransportMC`, `PVDCalc.SheathBipolar`
- Produces:
  - `TPvdProject` (complete serializable record matching Section 5.5 `.pvdx` `schema_version = 1`, `TPvdSourceKind`, `A_wall_mm2`, `A_holder_mm2`, `md_probes`, `split_molecular_impacts`)
  - `LoadProjectFromFile(const AFilePath: string): TPvdProject`
  - `SaveProjectToFile(const AProject: TPvdProject; const AFilePath: string)`
  - `ValidateProject(const AProject: TPvdProject; out AErrors: TArray<string>): Boolean` (rejects `pskEvaporator` with `source_kind_not_implemented` in v1; rejects `BladeEnabled` + `smRotate` interlock violation)
  - `ExportLammpsBundle(const AOutDir: string; const AProject: TPvdProject; const ATransport: TTransportResult; const ASheath: TSheathResult; AProbeIndex: Integer; ANumImpacts: Integer; ASeed: UInt64)`

- [ ] **Step 1: Write failing `tests\Test.ProjectLammpsIO.pas` (Benchmark `V6` + Review Focus #5)**

Include tests:
```pascal
procedure TestPvdxRoundTripAndValidation;
// Load data\default_ads_c310.pvdx -> Save to temp file -> Reload -> Assert all fields match (including A_wall, A_holder, bias, O2/N2 flows).
// Assert: pskEvaporator fails ValidateProject with 'source_kind_not_implemented'; BladeEnabled + smRotate fails interlock check.

procedure TestV6LammpsBundleAndLEditSync;
// Export bundle for SiO2 + TiN probe (10,000 impacts).
// Assert: arrival_summary.json, ead3d_*.dat, ead2d_*.dat, impacts_schedule.dat, deposit_stream.in exist;
// Assert: 3D and 2D EAD probability sums equal 1.0 within 1e-9;
// Assert: impacts_schedule.dat sampled mean (E, theta, phi) matches EAD mean within 1.0%;
// Assert: deposit_stream.in contains matching '## Name:Value' headers AND '#var--->' / '#<---var' blocks with identical keys and values.

procedure TestMolecularImpactMassWeightedSplit;
// Review Focus #5: Inject synthetic N2+ (100 eV) and heteronuclear CN- (300 eV) with split_molecular_impacts = True.
// Assert: N2+ emits two N atoms sharing velocity vector v at 50.0 eV each (sum = 100.0 eV, tol 1e-12);
// Assert: CN- emits C (M=12.011) and N (M=14.007) sharing velocity vector v with E_C = 300 * 12.011 / 26.018 and E_N = 300 * 14.007 / 26.018 (momentum and energy conserved to < 1e-12).
```

- [ ] **Step 2: Run test to verify failure**

Run: `cmd /c D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.ProjectLammpsIO`
Expected: FAIL.

- [ ] **Step 3: Implement `src\core\PVDCalc.ProjectIO.pas`, `src\core\PVDCalc.LammpsExport.pas`, and `data\default_ads_c310.pvdx`**

Implement `System.JSON` serialization/deserialization, strict schema validation, 3D/2D normalized EAD table writer, deterministic `impacts_schedule.dat` sampler (`units metal`, `Å/ps`, mass-ratio molecular splitting), and stock LAMMPS `variable ... file` + `create_atoms` + `velocity set` generator with synced `LEdit` headers.

- [ ] **Step 4: Run test to verify Benchmark `V6` passes**

Run: `cmd /c D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.ProjectLammpsIO`
Expected: PASS, exit code `0`, `0` leaks.

---

### Task 8: Headless Win64 CLI (`PVDCalcCLI.exe`) and End-to-End Integration Verification

**Files:**
- Create: `PVDCalcCLI.dproj`, `PVDCalcCLI.dpr`, `src\cli\PVDCalc.CliRunner.pas`, `tests\Test.CliPlan1.pas`
- Modify: `build.cmd`, `tests\PVDCalcTests.dpr`

**Interfaces:**
- Consumes: All `src\core\PVDCalc.*.pas` units
- Produces:
  - `RunCli(const AArgs: TArray<string>; AOutStream, AErrStream: TStream): Integer`
  - CLI commands:
    - `PVDCalcCLI.exe validate <project.pvdx>`
    - `PVDCalcCLI.exe reactive <project.pvdx> --gas <O2|N2> --max-sccm <val> --out <csv>`
    - `PVDCalcCLI.exe calc <project.pvdx> --out <dir>`
    - `PVDCalcCLI.exe export-lammps <project.pvdx> --probe <idx> --impacts <N> --out <dir>`

- [ ] **Step 1: Write failing `tests\Test.CliPlan1.pas`**

Include tests:
```pascal
procedure TestCliValidateAndCalcSiO2LvfPreset;
// Run RunCli(['validate', 'data\default_ads_c310.pvdx']) -> exit 0.
// Run RunCli(['calc', 'data\default_ads_c310.pvdx', '--out', TempDir]) -> exit 0; verify thickness_map_A.csv and summary.json exist and thickness > 0.

procedure TestCliReactiveO2AndN2AndExportLammps;
// Run reactive --gas O2 and --gas N2 -> exit 0, valid CSV hysteresis columns;
// Run export-lammps on W/B4C DC_B glass preset and Ti+N2 preset -> exit 0, valid deposit_stream.in and impacts_schedule.dat.
```

- [ ] **Step 2: Run test to verify failure**

Run: `cmd /c D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.CliPlan1`
Expected: FAIL.

- [ ] **Step 3: Implement `src\cli\PVDCalc.CliRunner.pas`, `PVDCalcCLI.dpr`, `PVDCalcCLI.dproj`, and update `build.cmd`**

Wire CLI subcommands cleanly over `src\core\` with structured JSON/CSV outputs and non-zero exit codes on invalid schemas or unsupported v1 source kinds.

- [ ] **Step 4: Run full Win64 build and complete DUnitX verification suite (`V1`–`V6`)**

Run: `cmd /c D:\DelphiProjects\PVDCalc\build.cmd`
Expected: Debug and Release Win64 `PVDCalcCLI.exe` and Debug Win64 `PVDCalcTests.exe` compile with exit code `0` and `0` warnings.
Run: `cmd /c D:\DelphiProjects\PVDCalc\tests\run_tests.cmd`
Expected: All fixtures (`Test.TypesMaterials`, `Test.BergReactive` `V4`, `Test.TargetBCA`, `Test.ScatteringZBL` `V3`, `Test.TransportGeometry` `V1`/`V2`, `Test.SheathBipolar` `V5`, `Test.ProjectLammpsIO` `V6`, `Test.CliPlan1`) PASS with exit code `0` and `0` memory leaks.
