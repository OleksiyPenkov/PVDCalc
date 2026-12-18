# PVDCalc Plan 2: LFPSO Inverse Calibration, Process Optimizer, ADS Importers & D3D11 GPU Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build `PVDCalc`'s inverse hardware calibration engine (`fit_chamber` via Lévy-Flight PSO), dual-mode process optimizer (`optimize_process`: `blade_ramp` bounded NNLS + `process_setpoints` LFPSO), C310 ADS / ASCII `Profilm 3D` / `X-Ray Calc 3` v3 `.xrcx` importers, optional zero-dependency Direct3D 11 HLSL compute-shader transport accelerator (`PVDCalc.GpuTransport.pas` with double-precision CPU self-check and `RescoreBestOnCpu`), `.pvdx` calibration/fit schema extensions, CLI `fit` and `optimize` commands, and DUnitX Benchmark `V7`.

**Architecture:** Three new 100% VCL-free Object Pascal units in `src\core\` (`PVDCalc.AdsTelemetry.pas`, `PVDCalc.GpuTransport.pas`, `PVDCalc.LFPSO.pas`) wrap the Plan 1 solvers (`PVDCalc.BergReactive`, `PVDCalc.TransportMC`, `PVDCalc.SheathBipolar`) and extend `PVDCalc.ProjectIO.pas` and `PVDCalc.CliRunner.pas`. Swarm evaluations use Common Random Numbers (CRN) per dataset on single-thread CPU workers or on a single-threaded D3D11 immediate context (`Winapi.D3D11` + delayed `Winapi.D3DCompiler` `d3dcompiler_47.dll`), always rescoring the incumbent answer on the double-precision CPU engine (`RescoreBestOnCpu`).

**Tech Stack:** Embarcadero Delphi 13 (`Studio\37.0`, `dcc64.exe`, `Win64`), RTL `System.JSON` / `System.Zip` / `System.IniFiles` / `System.SyncObjs`, Windows SDK `Winapi.D3D11` / `Winapi.DXGI` / `Winapi.D3DCompiler` (`cs_5_0`), DUnitX console runner (`ReportMemoryLeaksOnShutdown := True`).

**Spec:** [`D:\DelphiProjects\PVDCalc\docs\superpowers\specs\2026-12-18-pvdcalc-design.md`](file:///D:/DelphiProjects/PVDCalc/docs/superpowers/specs/2026-12-18-pvdcalc-design.md)

**Risk Classification (`calibrating-rigor-to-risk`):** `Risk: C X R` -> **Full Tier** (public `.pvdx` schema & CLI contract extensions `C`, external ADS/`XRCX`/`Profilm` file formats + D3D11 GPU boundary `X`, parallel swarm & GPU TDR runtime path `R`; requires TDD, runtime verification, and mandatory independent code review).

---

## 4-Plan Subsystem Roadmap

`PVDCalc` splits into four independently buildable and DUnitX-verified plans:

1. **Plan 1 (Done, merged on `master` at `89c2658`):** Core multi-species physics (`Ar + O2 + N2`), `.pvdx` IO, **LAMMPS**/`LEdit` exporter, `PVDCalcCLI.exe` (`calc`, `reactive`, `export-lammps`, `validate`), and benchmarks `V1`–`V6` (`38/38` tests passing, `0` leaks).
2. **Plan 2 (This Document):** `.pvdx` calibration/fit schema extensions, ADS/`Profilm 3D`/v3 `.xrcx` importers, optional D3D11 HLSL compute shader (`PVDCalc.GpuTransport.pas`), LFPSO inverse calibration (`fit_chamber`) + dual-mode `optimize_process` (`blade_ramp` NNLS + `process_setpoints`), CLI `fit`/`optimize`/`calc --gpu`, and benchmark `V7`.
3. **Plan 3:** Stdio JSON-RPC 2.0 MCP server (`PVDCalcMCP.exe`, all `13` tools + async job queue) and benchmark `V8`.
4. **Plan 4:** Native Win64 VCL Desktop GUI (`PVDCalc.exe`), offline HTML Help, and Inno Setup 6 installer.

---

## Global Constraints

- Target **Embarcadero Delphi 13** (`C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\rsvars.bat`), **Win64** (`msbuild /t:Build /p:Platform=Win64`; never `/t:Make`). Run commands through PowerShell or `cmd /c` (never bare `bash`, which invokes WSL).
- Keep `src\core\` and `src\cli\` 100% free of `Vcl.*` units and zero non-Delphi compilers or external runtimes.
- Internal canonical units: lengths `mm`, thicknesses and rates **Å** (`1 nm = 10 Å`), energies and $k_B T_e$ `eV`, potentials `V`, currents `A`, gas density `mm^-3`, angles `rad`.
- Use **`substrate`** (bare base plate/wafer/slide) and **`specimen`** (coated sample) consistently across all code, docs, tests, and JSON fields.
- Run X-ray mirror validation cases (`W/B4C`, `Ru/C`, `W/Si`, `Cu/Ru`) on **glass substrates** using **`DC_B` only**; keep `pskEvaporator` rejected with `source_kind_not_implemented` in v1.
- Enforce verified ADS telemetry hygiene inside `PVDCalc.AdsTelemetry.pas`: `L3_36` (`ncols >= 36`) swaps `DC 4001 A` Voltage and Current headers (`col 24` = Voltage `V`, `col 25` = Current `mA`), and `L2_5_26` (`ncols = 26`) swaps `col 18` = Voltage `V` and `col 19` = Current `mA`; keep DC voltage Hampel upper bound at `1200.0 V` (preserving `800 V` metallic clamp samples); gate active plasma rows by `V > 50.0 V` (rejecting the `50 mA` idle floor artifact); map `MFC_N21`/`MFC_N22` (`MFC 1`/`MFC 4`) explicitly to `is_O2` / `is_N2`.
- Keep exact 0D Berg `O2`/`N2` mass conservation and expose `pump_speed_Lps` plus optional voltage-dependent metallic sputter yield exponent `yield_voltage_exp` ($Y_m(V_d) = Y_{m,500}(V_d / 500)^{\eta_V}$, default `0.0` for 100% Plan 1 parity) for C310 `[3051].log` calibration.
- Pair every object `Create` with `try / finally / Free`; run `PVDCalcTests.exe` with `ReportMemoryLeaksOnShutdown := True` (`0` leaks required).
- Strict Code Comment Policy: comments are prohibited by default; every comment must prove its right to exist.
- Preserve CRLF line endings and UTF-8 encoding across all `.pas`, `.dpr`, `.dproj`, and `.md` files.
- Never store raw measured datasets inside `D:\DelphiProjects\PVDCalc\`; read calibration files from `D:\ResearchProjects\Sputter-Simulation\raw\`, `D:\ResearchProjects\LVF\`, or `D:\MultilayerLab\Lab\XRR-Workdir\` by absolute path. Never run `git push` without explicit PI authorization.

## Review Focus

Five input classes and failure modes most likely to bite users in Plan 2, each pinned to a test in its owning task:

1. **Legacy ADS `L3_36` swapped `DC 4001 A` headers + `800 V` metallic clamp + `50 mA` idle floor (`[3051].log`):** Naive header lookup reads `385` as `mA` and `640` as `V`, clips `801–803 V` metallic-jump rows under an `800 V` Hampel limit, or counts `50 mA / 0 V` idle rows as active deposition. `PVDCalc.AdsTelemetry` must enforce `col 24 = V`, `col 25 = mA`, `1200 V` Hampel bound, and `V > 50 V` gating (pinned in Task 2 `TestL336SwappedDc4001AAnd800VClampAndIdleFloor`).
2. **Unsupported binary metrology/fit files (`.fibps` and legacy `v2_bin` `.xrcx`) vs. valid `X-Ray Calc 3` v3 `.xrcx` ZIP archives:** Binary `Profilm 3D` `.fibps` or legacy `model_*.bin` `.xrcx` files must never return `0 Å` silently; they must raise `EPvdFormatError` (`unsupported_binary_fibps` / `unsupported_xrcx_v2_bin`), while valid v3 `.xrcx` ZIP archives (`project.dsc` UTF-16LE `{"Stacks":...}` and `params.dsc` `[FITRESULT] Record={...}`) parse cleanly in **Å** (pinned in Task 2 `TestRejectBinaryFibpsAndLegacyV2BinXrcx`).
3. **Inverted or invalid `fit_bounds` (`min > max`, `LogScale` with `min <= 0`) and negative bipolar `BiasVOverride`:** Inverted bounds cause reflecting PSO walls to pin parameters at arbitrary limits, and `-1` sentinels corrupt negative substrate bias (`-150 V`). `ValidateProject` and `FitChamberParameters` must reject inverted or non-positive-log bounds upfront (`EInvertedFitRange` / CLI exit `2`), and `HasBiasVOverride: Boolean` must preserve negative bias values (pinned in Task 1 `TestInvertedAndLogFitBoundsValidationAndNegativeBiasOverride` and Task 4 `TestFitChamberRejectsInvertedBounds`).
4. **Missing DX11 hardware adapter, shader self-check failure, or mid-fit GPU dispatch fault:** Requesting `UseGPU = True` when no DX11 hardware adapter exists, when shader precision fails double-precision CPU self-check (`precise` -> `D3DCOMPILE_IEEE_STRICTNESS` -> CPU), or when a dispatch faults mid-fit must never crash or leave single-precision drift as the reported answer; it must fall back cleanly to multi-threaded CPU, record `GpuError`, and always run `RescoreBestOnCpu` on `abest` (pinned in Task 3 `TestGpuSelfCheckFallbackAndInjectedFault` and Task 4 `TestLfpsoGpuFallbackAndRescoreBestOnCpu`).
5. **Rotating substrate with active linear blade or unachievable leadscrew acceleration in `optimize_process --mode blade_ramp`:** Running `blade_ramp` with `substrate.motion = smRotate` violates C310 mechanical interlocks and must raise `EPvdOptimizeError` (`blade_requires_static_substrate`); steep target ramps must enforce $\tau_j \ge \Delta x_j / v_{\max}$, acceleration projection, and `2.5 µm` step quantization without negative dwell times (pinned in Task 4 `TestBladeRampRejectsRotatingSubstrateAndEnforcesKinematics`).

---

## File Structure (Plan 2 Deliverables)

```text
D:\DelphiProjects\PVDCalc\
  PVDCalcCLI.dpr / .dproj                Register Plan 2 core units for Win64 CLI
  README.md                              Add CLI fit/optimize/--gpu docs and V7 status
  src\
    core\
      PVDCalc.BergReactive.pas           [Modify] Add optional YieldVoltageExp (default 0.0)
      PVDCalc.ProjectIO.pas              [Modify] Add calibration_datasets, fit_bounds, lfpso, use_gpu, yield_voltage_exp, include_ion_bias_resputtering
      PVDCalc.AdsTelemetry.pas           [Create] ADS .log/.tsv/.dsc/.rcpx + ASCII Profilm 3D + v3 .xrcx ZIP/JSON importers
      PVDCalc.GpuTransport.pas           [Create] Optional D3D11 HLSL cs_5_0 transport + double-precision CPU self-check + RunTransportAuto
      PVDCalc.LFPSO.pas                  [Create] Thread-safe CRN LFPSO (fit_chamber, RescoreBestOnCpu), blade_ramp NNLS, process_setpoints LFPSO
    cli\
      PVDCalc.CliRunner.pas              [Modify] Add fit, optimize, and calc --gpu commands
  tests\
    PVDCalcTests.dpr / .dproj            [Modify] Register Plan 2 core units and 5 new test fixtures
    Test.ProjectLfpsoSchema.pas          [Create] Task 1 schema round-trip, bounds validation, and voltage-dependent Berg yield tests
    Test.AdsTelemetry.pas                [Create] Task 2 ADS hygiene, Profilm 3D ASCII, v3 .xrcx ZIP, and live C310 [3051].log / 260201B checks
    Test.GpuTransport.pas                [Create] Task 3 D3D11 availability, CPU self-check, GPU vs. CPU agreement, and fault-fallback tests
    Test.LfpsoBenchmarkV7.pas            [Create] Task 4 Benchmark V7 (+/-2.0% recovery), [3051].log Berg fit, blade_ramp NNLS, process_setpoints
    Test.CliPlan2.pas                    [Create] Task 5 end-to-end CLI fit, optimize, validate, and calc --gpu tests
```

---

## Pre-Flight (Run Once at Execution Start)

- [ ] **Step 0: Fork feature branch `plan2-lfpso-ads-gpu` from clean `master` (`89c2658`)**

Run:
```powershell
git -C "D:\DelphiProjects\PVDCalc" rev-parse --short HEAD
git -C "D:\DelphiProjects\PVDCalc" status -sb
git -C "D:\DelphiProjects\PVDCalc" checkout -b plan2-lfpso-ads-gpu
```
Expected: `HEAD` is `89c2658`, branch switches to `plan2-lfpso-ads-gpu`, and baseline `cmd /c D:\DelphiProjects\PVDCalc\tests\run_tests.cmd` passes `38/38` with `0` leaks.

---

## Tasks

### Task 1: `.pvdx` Calibration/Fit Schema Extensions & Voltage-Dependent Berg Yield

**Files:**
- Modify: `src\core\PVDCalc.BergReactive.pas`
- Modify: `src\core\PVDCalc.ProjectIO.pas`
- Create: `tests\Test.ProjectLfpsoSchema.pas`
- Modify: `tests\PVDCalcTests.dpr`, `tests\PVDCalcTests.dproj`

**Interfaces:**
- Consumes: `PVDCalc.Types`, `PVDCalc.Materials`, `PVDCalc.Geometry`, `PVDCalc.TransportMC`, existing `PVDCalc.BergReactive` and `PVDCalc.ProjectIO`
- Produces:
  - `PVDCalc.BergReactive`: adds `YieldVoltageExp: Double` (default `0.0`) to `TBergInput`. When `YieldVoltageExp <> 0.0`, metallic sputter yield scales self-consistently as $Y_m(V_d) = Y_{m,500} \cdot (\max(50, V_d) / 500)^{\eta_V}$ across `SolveTargetCoverage`, `EvaluateAtPressures`, `ComputeStateResidual`, `BuildStateFromValues`, and `IntegrateBergTransient`. When `YieldVoltageExp = 0.0`, outputs stay identical to Plan 1.
  - `PVDCalc.ProjectIO`:
    - `TCalDatasetKind = (cdkProfilmProfile, cdkXrcxRatePoint, cdkReactiveHysteresis, cdkTelemetryRun)`
    - `TAdsGasChannelRole = (gcrAuto, gcrNone, gcrAr, gcrO2, gcrN2)`
    - `TCalibrationDatasetSpec` (`Name`, `Kind`, `Enabled`, `Weight`, `FilePath`, `TelemetryLogPath`, `RecipePath`, `PsuChannel`, `TargetLayerMaterial`, `GasMfc1`, `GasMfc4`, `LiftZMmOverride`, `PressureArMTorrOverride`, `DischargePowerWOverride`, `IonCurrentAOverride`, `DepositionTimeSecOverride`, `HasBiasVOverride`, `BiasVOverride`)
    - `TFitParamId = (fpRacetrackR0, fpRacetrackSigma, fpRarefactionAlpha, fpBergAlphaTargetO2, fpBergAlphaWallO2, fpBergAlphaTargetN2, fpBergAlphaWallN2, fpPumpSpeedLps, fpBergYieldVoltageExp, fpOMinusYield, fpSheathNiScale, fpSheathVp0, fpSheathTe, fpMetalIonFrac)`
    - `FitParamIdToStr(AParam: TFitParamId): string` and `TryStrToFitParamId(const AStr: string; out AParam: TFitParamId): Boolean` using canonical JSON keys (`'racetrack_r0'`, `'racetrack_sigma'`, `'rarefaction_alpha'`, `'berg_alpha_t'`, `'berg_alpha_w'`, `'berg_alpha_t_N2'`, `'berg_alpha_w_N2'`, `'pump_speed_Lps'`, `'berg_yield_voltage_exp'`, `'o_minus_yield'`, `'sheath_ni_scale'`, `'sheath_Vp0'`, `'sheath_Te'`, `'metal_ion_frac'`)
    - `TFitParamBound` (`Param`, `SourceIndex`, `Enabled`, `MinVal`, `MaxVal`, `InitVal`, `LogScale`)
    - `TPvdLfpsoOptions` (`Population`, `MaxIterations`, `Tolerance`, `FitParticles`, `RelSigma`, `UseConstriction`, `Shake`)
    - Additions to existing records: `TPvdSimulationProject.UseGPU: Boolean` (`"use_gpu"`, default `False`), `TPvdReactiveProject.YieldVoltageExp: Double` (`"yield_voltage_exp"`, default `0.0`), `TPvdSubstrateProject.IncludeIonBiasResputtering: Boolean` (`"include_ion_bias_resputtering"`, default `False`), and `TPvdProject` fields `CalibrationDatasets: TArray<TCalibrationDatasetSpec>`, `FitBounds: TArray<TFitParamBound>`, `Lfpso: TPvdLfpsoOptions`.

- [ ] **Step 1: Write failing `tests\Test.ProjectLfpsoSchema.pas` (including Review Focus #3)**

Register `Test.ProjectLfpsoSchema` in `tests\PVDCalcTests.dpr` / `.dproj` with tests:
```pascal
procedure TestPvdxCalibrationAndFitBoundsRoundTrip;
// Build project from CreateDefaultAdsC310Project; attach 2 CalibrationDatasets (cdkProfilmProfile with HasBiasVOverride=True, BiasVOverride=-150.0; cdkXrcxRatePoint with GasMfc1=gcrO2), 3 FitBounds (racetrack_r0, rarefaction_alpha, sheath_ni_scale with LogScale=True), UseGPU=True, YieldVoltageExp=0.65, IncludeIonBiasResputtering=True.
// Save -> Reload -> Assert every field matches exactly; verify loading Plan 1 data\default_ads_c310.pvdx still succeeds with UseGPU=False, YieldVoltageExp=0.0, IncludeIonBiasResputtering=False, empty CalibrationDatasets/FitBounds.

procedure TestInvertedAndLogFitBoundsValidationAndNegativeBiasOverride;
// Review Focus #3:
// Assert: Enabled FitBound with MinVal=35.0, MaxVal=25.0 fails ValidateProject naming 'racetrack_r0'.
// Assert: Enabled FitBound with LogScale=True, MinVal=0.0 fails ValidateProject.
// Assert: Dataset with HasBiasVOverride=True, BiasVOverride=-150.0 passes ValidateProject and round-trips -150.0 (not treated as unset sentinel).

procedure TestBergVoltageDependentMetallicYieldParityAndScaling;
// Run SolveBergSteadyState on Si + O2 with YieldVoltageExp = 0.0 vs 0.6 at Q_O2 = 0 sccm (V_d = 800 V) and Q_O2 = 15 sccm (V_d = 385 V).
// Assert: YieldVoltageExp = 0.0 matches Plan 1 metallic yield exact value;
// Assert: YieldVoltageExp = 0.6 increases metallic-branch EffectiveMetalYield by (800/500)^0.6 within 1e-6 while preserving ResidualNorm < 1e-6 and O2 mass conservation.
```

- [ ] **Step 2: Run test to verify it fails before implementation**

Run: `cmd /c D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.ProjectLfpsoSchema`
Expected: FAIL (missing new fields and types in `PVDCalc.ProjectIO` / `PVDCalc.BergReactive`).

- [ ] **Step 3: Implement `YieldVoltageExp` in `PVDCalc.BergReactive.pas` and schema extensions in `PVDCalc.ProjectIO.pas`**

In `PVDCalc.BergReactive.pas`, add `YieldVoltageExp: Double` to `TBergInput` and `TBergParams`. When `Abs(AP.YieldVoltageExp) > 1.0e-12`, compute $Y_m(V_d) = Y_{m,500} \cdot (\max(50.0, V_d(\theta_{t,\text{O}}, \theta_{t,\text{N}})) / 500.0)^{\eta_V}$ so mass conservation (`RFlowO`, `RFlowN`) stays exact (`< 1e-6`). When `YieldVoltageExp = 0.0`, use the exact Plan 1 expression.
In `PVDCalc.ProjectIO.pas`, keep `PVDX_SCHEMA_VERSION = 1`, serialize/deserialize `"calibration_datasets"`, `"fit_bounds"`, `"lfpso"`, `"use_gpu"`, `"yield_voltage_exp"`, and `"include_ion_bias_resputtering"` with Plan 1 backward-compatible defaults, and validate all enabled bounds (`MinVal <= MaxVal`, finite numbers, `SourceIndex` in range, `MinVal > 0` when `LogScale = True`, positive dataset weights).

- [ ] **Step 4: Run Task 1 tests and verify full Plan 1 non-regression**

Run: `cmd /c D:\DelphiProjects\PVDCalc\tests\run_tests.cmd`
Expected: All `38` Plan 1 tests + all `Test.ProjectLfpsoSchema` tests PASS, exit code `0`, `0` memory leaks.

- [ ] **Step 5: Commit**

```powershell
git -C "D:\DelphiProjects\PVDCalc" add src\core\PVDCalc.BergReactive.pas src\core\PVDCalc.ProjectIO.pas tests\Test.ProjectLfpsoSchema.pas tests\PVDCalcTests.dpr tests\PVDCalcTests.dproj
git -C "D:\DelphiProjects\PVDCalc" commit -m "feat: add pvdx calibration/fit schema extensions and voltage-dependent Berg yield"
```

---

### Task 2: ADS Telemetry (`.log`/`.tsv`/`.dsc`/`.rcpx`), ASCII `Profilm 3D`, and `X-Ray Calc 3` v3 `.xrcx` Importers

**Files:**
- Create: `src\core\PVDCalc.AdsTelemetry.pas`, `tests\Test.AdsTelemetry.pas`
- Modify: `tests\PVDCalcTests.dpr`, `tests\PVDCalcTests.dproj`

**Interfaces:**
- Consumes: `PVDCalc.Types`, `PVDCalc.ProjectIO` (`TAdsGasChannelRole`), RTL `System.Zip`, `System.IniFiles`, `System.JSON`, `System.Generics.Collections`
- Produces:
  - `EPvdFormatError = class(Exception)`
  - `TAdsPsuChannelSummary` (`Active`, `ActiveDurationSec`, `MeanVoltageV`, `MedianVoltageV`, `MeanCurrentA`, `MedianCurrentA`, `EnergyJ`, `MetallicJumpDetected`, `PoisonedDurationSec`, `MetallicDurationSec`)
  - `TAdsTelemetrySample` (`TimeSec`, `PressureMTorr`, `SubstrateTempC`, `FlowArSccm`, `FlowO2Sccm`, `FlowN2Sccm`, `VoltageV`, `CurrentA`)
  - `TAdsTelemetryLog` (`Schema`, `TotalRows`, `DurationSec`, `SampleRateHz`, `ActiveMeanPressureMTorr`, `FlowArMeanSccm`, `FlowO2MeanSccm`, `FlowN2MeanSccm`, `IsO2`, `IsN2`, `DcA`, `G3fB`, `G3fC`, `HygieneNotes`, `Samples`)
  - `TAdsRecipeData` (`Format`, `Vars`, `WarmUpTimeSec`, `DepositionTimeSec`, `PressureMTorr`, `StageHeightMm`, `MfcFlowsSccm: array[0..3] of Double`, `CurrentSetMa`, `BiasV`, `BiasFreqKHz`, `BiasDutyPct`; method `TryGetFloat(const AKey: string; out AVal: Double): Boolean`)
  - `TProfilmPoint` (`XMm`, `YMm`, `ThicknessAngstrom`), `TProfilmProfile` (`Is2D`, `SourceUnit`, `Points`)
  - `TXrcxLayerInfo` (`StackTitle`, `StackRepetitions`, `Material`, `ThicknessAngstrom`, `RoughnessAngstrom`, `DensityGcm3`, `TotalMaterialThicknessAngstrom`)
  - `TXrcxSummary` (`ParseFormat`, `BilayersN`, `PeriodP1Angstrom`, `PeriodPNAngstrom`, `SubstrateMaterial`, `ChiSquared`, `Layers`)
  - `THysteresisDataPoint` (`FlowSccm`, `VoltageV`, `CurrentA`, `IsUpBranch`, `IsN2`)
  - Functions:
    - `LoadAdsDscRecipe(const AFilePath: string): TAdsRecipeData`
    - `LoadAdsRcpxRecipe(const AFilePath: string): TAdsRecipeData`
    - `LoadAdsRecipeAuto(const AFilePath: string): TAdsRecipeData`
    - `LoadAdsTelemetryFile(const AFilePath: string; AGasMfc1: TAdsGasChannelRole = gcrAuto; AGasMfc4: TAdsGasChannelRole = gcrAuto; AWarmUpTrimSec: Double = 0.0; const APreferredChannel: string = 'auto'): TAdsTelemetryLog`
    - `ExtractReactiveHysteresisPoints(const AFilePath: string; AGasIsN2: Boolean = False): TArray<THysteresisDataPoint>` (supports both CSV `direction,flow_sccm,V_discharge_V` sweeps and ADS telemetry logs)
    - `LoadProfilmAsciiProfile(const AFilePath: string): TProfilmProfile`
    - `LoadXrcxThicknessSummary(const AFilePath: string): TXrcxSummary`
    - `SelectXrcxLayerThicknessAngstrom(const ASummary: TXrcxSummary; const AMaterial: string; AUsePerPeriod: Boolean = True): Double`

- [ ] **Step 1: Write failing `tests\Test.AdsTelemetry.pas` (including Review Focus #1 and #2)**

Register `PVDCalc.AdsTelemetry` and `Test.AdsTelemetry` in `tests\PVDCalcTests.dpr` / `.dproj` with tests:
```pascal
procedure TestL336SwappedDc4001AAnd800VClampAndIdleFloor;
// Review Focus #1: Construct synthetic L3_36 36-column tab-separated log with:
// - Idle rows: col 24 = -0.12 (V), col 25 = 50.00 (mA idle floor);
// - Active poisoned rows: col 24 = 384.6 (V), col 25 = 639.2 (mA), MFC 1 = 10.0, MFC 2 = 30.0;
// - Active metallic jump rows: col 24 = 801.5 (V), col 25 = 505.0 (mA);
// - One unphysical spike row: col 24 = 2500.0 (V).
// Assert: Schema = 'L3_36', HygieneNotes contains 'legacy_log_dc4001a_header_swapped';
// Assert: Idle rows excluded from active duration; 801.5 V preserved (not clipped at 800 V), 2500 V clamped by 1200 V Hampel filter;
// Assert: DcA.MetallicJumpDetected = True, PoisonedDurationSec > 0, MetallicDurationSec > 0, MeanCurrentA in [0.50, 0.65];
// Assert: GasMfc1 = gcrO2 sets IsO2 = True, IsN2 = False, FlowO2MeanSccm ~ 10.0; GasMfc1 = gcrN2 sets IsN2 = True, IsO2 = False.

procedure TestTsvDscRcpxAndProfilmAsciiUnits;
// Test .tsv (S_G500#1 in Torr * 1000 -> mTorr, PSU_G3F_B_I * 0.001 -> A, MFC_N21 -> O2/N2), .dsc ('var P 2.00', 'var timeSi 1172', 'var WarmUpTime 10'), .rcpx ('<Param name="Pressure">2.0mT</Param>'),
// and Profilm 3D 1D/2D ASCII exports in nm and um -> assert ThicknessAngstrom = nm * 10.0 and um * 10000.0.

procedure TestRejectBinaryFibpsAndLegacyV2BinXrcx;
// Review Focus #2:
// Write synthetic binary .fibps file -> Assert LoadProfilmAsciiProfile raises EPvdFormatError containing 'unsupported_binary_fibps'.
// Build synthetic ZIP .xrcx containing only 'model_1.bin' (no v3 JSON) -> Assert LoadXrcxThicknessSummary raises EPvdFormatError containing 'unsupported_xrcx_v2_bin'.
// Build synthetic v3 .xrcx ZIP containing params.dsc [FITRESULT] Record={...} AND another containing project.dsc with UTF-16LE '{"Stacks":[...]}' -> Assert both parse layers in A accurately.

procedure TestLiveLabC310Log3051AndXrcx260201B;
// If 'D:\ResearchProjects\LVF\raw\eln2_sputtering\Sputtering_Si-SiO2(251012A)[3051].log' and '[3050].dsc' exist:
//   Load recipe & log with WarmUpTimeSec from [3050].dsc -> Assert Schema='L3_36', DcA.Active=True, DcA.MetallicJumpDetected=True, PoisonedDurationSec in [400, 500], MetallicDurationSec in [600, 720], IsO2=True.
// If 'D:\MultilayerLab\Lab\XRR-Workdir\projects\XRR-fit_W-B4C_260201B_Fresh.xrcx' exists:
//   Load -> Assert ParseFormat='v3_json', BilayersN=30, SubstrateMaterial='SodaLimeGlass', SelectXrcxLayerThicknessAngstrom('W') in [13.5, 14.5], SelectXrcxLayerThicknessAngstrom('B4C') in [39.0, 40.5].
```

- [ ] **Step 2: Run test to verify failure**

Run: `cmd /c D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.AdsTelemetry`
Expected: FAIL (missing `PVDCalc.AdsTelemetry`).

- [ ] **Step 3: Implement `src\core\PVDCalc.AdsTelemetry.pas`**

Implement layout detection (`L3_36+`, `L2_5_26`, `L2_14`, `L1_9`, `TSV_*`), midnight `HH:MM:SS` rollover, 3-point Hampel clamp (`1200.0 V` voltage ceiling, `1.5 A` current ceiling), `V > 50.0 V` active window slicing + optional warmup trim, `MFC_N21`/`MFC_N22` (`MFC 1`/`MFC 4`) `is_O2`/`is_N2` routing (auto-resolving from specimen/filename hints `SiO`/`AlO`/`TiO`/`WO` vs `TiN`/`Si3N4`/`AlN`/`BN`/`CN` when `gcrAuto`), `.dsc`/`.rcpx` parsers, ASCII `Profilm 3D` 1D/2D unit-converting reader (`nm`/`µm`/`Å` -> **Å**), and `TZipFile` `X-Ray Calc 3` v3 `.xrcx` parser reading `params.dsc` `[FITRESULT]`/`[LASTFIT]` `Record=` JSON first and falling back to UTF-16LE `{"Stacks":` JSON extraction from `project.dsc` (plus standalone UTF-8 JSON `.xrcx`), raising `EPvdFormatError` on `.fibps` and legacy `v2_bin` `.xrcx`.

- [ ] **Step 4: Run tests to verify PASS and zero leaks**

Run: `cmd /c D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.AdsTelemetry`
Expected: PASS (including live `[3051].log` and `XRR-fit_W-B4C_260201B_Fresh.xrcx` checks on this workstation), exit code `0`, `0` memory leaks.

- [ ] **Step 5: Commit**

```powershell
git -C "D:\DelphiProjects\PVDCalc" add src\core\PVDCalc.AdsTelemetry.pas tests\Test.AdsTelemetry.pas tests\PVDCalcTests.dpr tests\PVDCalcTests.dproj
git -C "D:\DelphiProjects\PVDCalc" commit -m "feat: add ADS telemetry, Profilm 3D ASCII, and v3 XRCX importers"
```

---

### Task 3: Optional Zero-Dependency D3D11 HLSL Compute Shader Transport & Self-Check

**Files:**
- Create: `src\core\PVDCalc.GpuTransport.pas`, `tests\Test.GpuTransport.pas`
- Modify: `tests\PVDCalcTests.dpr`, `tests\PVDCalcTests.dproj`

**Interfaces:**
- Consumes: `PVDCalc.Types`, `PVDCalc.Materials`, `PVDCalc.BergReactive`, `PVDCalc.TargetBCA`, `PVDCalc.ScatteringZBL`, `PVDCalc.Geometry`, `PVDCalc.TransportMC`, RTL `System.SyncObjs`, Windows `Winapi.Windows`, `Winapi.DXGI`, `Winapi.D3DCommon`, `Winapi.D3D11`, `Winapi.D3DCompiler` (delayed import of `d3dcompiler_47.dll`; zero `Vcl.*` units)
- Produces:
  - `EGpuTransportError = class(Exception)`
  - `TGpuTransportEvaluator = class`:
    - `class function Available(out AAdapterName, AError: string): Boolean; static;`
    - `constructor Create;` / `destructor Destroy; override;`
    - `function RunTransport(const AConfig: TTransportConfig): TTransportResult;`
    - `property AdapterName: string;`
    - `class property ShaderMode: string;` (`'precise'` or `'ieee_strict'`)
    - `class property SelfCheckError: Double;`
    - `class property SelfCheckEnergyError: Double;`
    - `class property SelfCheckBound: Double;` (default `0.025`)
    - `class property SelfCheckEnergyBound: Double;` (default `0.030`)
    - `class property FailAfter: Integer;`
    - `class property FailSelfChecks: Integer;`
    - `class procedure ResetShaders; static;`
  - `function RunTransportAuto(const AConfig: TTransportConfig; AUseGPU: Boolean; out ADeviceUsed, AGpuError: string): TTransportResult;`

- [ ] **Step 1: Write failing `tests\Test.GpuTransport.pas` (including Review Focus #4)**

Register `PVDCalc.GpuTransport` and `Test.GpuTransport` in `tests\PVDCalcTests.dpr` / `.dproj` with tests:
```pascal
procedure TestGpuAvailabilityAndCpuSelfCheckAgreement;
// ResetShaders; check TGpuTransportEvaluator.Available(AdapterName, Err).
// If hardware DX11 adapter is present (expected on RTX 5080 workstation):
//   Assert Available = True, ShaderMode in ['precise', 'ieee_strict'], SelfCheckError <= SelfCheckBound, SelfCheckEnergyError <= SelfCheckEnergyBound;
//   Run 1e6-particle 4-inch Si @ 2 mTorr Ar, d=100 mm on CPU RunTransportMC vs RunTransportAuto(UseGPU=True);
//   Assert DeviceUsed <> 'CPU', normalized radial ThicknessAngstrom RMSE < 2.5%, mean arrival energy diff < 3.0%.

procedure TestGpuSelfCheckFallbackAndInjectedFault;
// Review Focus #4:
// 1) Set FailSelfChecks := 1, ResetShaders (keeping FailSelfChecks = 1), call Available -> Assert ShaderMode escalates to 'ieee_strict'.
// 2) Set FailSelfChecks := 2, ResetShaders (keeping FailSelfChecks = 2), call RunTransportAuto(UseGPU=True) -> Assert fallback to CPU (DeviceUsed = 'CPU', GpuError <> '', valid non-zero ThicknessAngstrom).
// 3) ResetShaders, set FailAfter := 1, call RunTransportAuto(UseGPU=True) -> Assert mid-run fault falls back cleanly to CPU with GpuError containing 'FailAfter' and zero leaked COM/RTL objects.
// Restore FailSelfChecks := 0, FailAfter := 0, ResetShaders in TearDown.

procedure TestGpuMatchesVacuumBallisticAndBladePackets;
// Run vacuum (p = 0) and 2 mTorr Ar with RecordBladePackets = True on RunTransportAuto(UseGPU=True).
// Assert: TotalGasCollisions = 0 in vacuum; BladePackets non-empty and EvaluateBladeTrajectoryFast matches CPU blade ramp RMSE < 2.5%.
```

- [ ] **Step 2: Run test to verify failure**

Run: `cmd /c D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.GpuTransport`
Expected: FAIL (missing `PVDCalc.GpuTransport`).

- [ ] **Step 3: Implement `src\core\PVDCalc.GpuTransport.pas`**

Mirror `X-RayCalc3`'s `unit_gpu_calc.pas` architecture in a 100% VCL-free unit:
- Enumerate non-software DXGI adapters (`DXGI_ADAPTER_FLAG_SOFTWARE = 2`), select maximum `DedicatedVideoMemory`, create single-threaded `D3D_FEATURE_LEVEL_11_0` device and context.
- Compile embedded HLSL `cs_5_0` compute shader (`TransportKernel`) via `D3DCompile` (`D3DCOMPILE_OPTIMIZATION_LEVEL3`; retry with `D3DCOMPILE_IEEE_STRICTNESS` if `SelfCheck` fails).
- Upload precomputed `256 × 256` ZBL/Kr-C `GridChi` and `BMaxAngstrom` tables, `257`-point radial racetrack CDF, `32`-slice Rossnagel `GasTempSlices` (compute Pass 1 rarefaction profile via fast CPU Pass 1 when `RarefactionAlpha > 0`, then upload `GasTempSlices` for Pass 2 on GPU), species channel parameters, and 16-byte-aligned `TParamsCB` chamber/chimney/shutter/blade constants.
- Use `PCG32` counter-seeded per-particle PRNG in HLSL `[numthreads(256, 1, 1)]`, chunk dispatches to at most `1,048,576` particles (`4096` groups) per `Dispatch` to guarantee TDR safety, accumulate grid flux/energy/polar/momentum/resputtering tallies via fixed-point `uint` `InterlockedAdd` (splitting into `lo`/`hi` or micro-scaled units to avoid 32-bit overflow, with float scaling on host readback) and `BladePackets` via an atomic counter buffer.
- Implement process-wide `SelfCheck` under `TCriticalSection` comparing a fixed `4"` `Si` / `2.0 mTorr` `Ar` / `d = 100 mm` / `500,000`-particle GPU run against double-precision CPU `RunTransportMC` (azimuthally averaged radial profile RMSE `<= 0.025` and mean energy relative diff `<= 0.030`, NaN-safe), caching failures for `60 s`.
- Implement `RunTransportAuto` to handle graceful fallback to CPU `RunTransportMC` for any unavailable adapter, failed self-check, unsupported multi-probe 3D EAD path (delegate to CPU cleanly when `Length(MdProbes) > 0` or `UseTimeSlicedBlade = True` with explanatory `DeviceUsed`), or runtime `EGpuTransportError`.

- [ ] **Step 4: Run Task 3 tests and check zero leaks**

Run: `cmd /c D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.GpuTransport`
Expected: PASS, exit code `0`, `0` memory leaks.

- [ ] **Step 5: Commit**

```powershell
git -C "D:\DelphiProjects\PVDCalc" add src\core\PVDCalc.GpuTransport.pas tests\Test.GpuTransport.pas tests\PVDCalcTests.dpr tests\PVDCalcTests.dproj
git -C "D:\DelphiProjects\PVDCalc" commit -m "feat: add zero-dependency D3D11 HLSL compute shader transport with CPU self-check"
```

---

### Task 4: LFPSO Inverse Calibration (`fit_chamber`) & Process Optimizer (`optimize_process`, Benchmark `V7`)

**Files:**
- Create: `src\core\PVDCalc.LFPSO.pas`, `tests\Test.LfpsoBenchmarkV7.pas`
- Modify: `src\core\PVDCalc.ScatteringZBL.pas` (bounded 64-entry thread-safe LUT memoization), `src\core\PVDCalc.TransportMC.pas` (`PASS1_MAX_PARTICLES = 500000`), `src\core\PVDCalc.GpuTransport.pas` (`PASS1_MAX_PARTICLES = 500000`), `tests\PVDCalcTests.dpr`, `tests\PVDCalcTests.dproj`

**Interfaces:**
- Consumes: `PVDCalc.Types`, `PVDCalc.Materials`, `PVDCalc.BergReactive`, `PVDCalc.TargetBCA`, `PVDCalc.Geometry`, `PVDCalc.TransportMC`, `PVDCalc.SheathBipolar`, `PVDCalc.ProjectIO`, `PVDCalc.AdsTelemetry`, `PVDCalc.GpuTransport`
- Produces:
  - `EInvertedFitRange = class(Exception)`
  - `EPvdOptimizeError = class(Exception)`
  - `TLfpsoProgressInfo` (`Iteration`, `MaxIterations`, `BestCost`, `WorstCost`, `Diversity`, `JammingCount`, `WasShaken`, `DeviceUsed`)
  - `TLfpsoProgressProc = reference to procedure(const AInfo: TLfpsoProgressInfo)`
  - `TFittedParamValue` (`Param`, `SourceIndex`, `Value`, `MinVal`, `MaxVal`)
  - `TDatasetResidualSummary` (`DatasetName`, `Kind`, `NumPoints`, `WeightedChi2`, `Rmse`, `RelRmsePct`)
  - `TFitChamberResult` (`BestChi2`, `IterationsRun`, `EvaluationsRun`, `DeviceUsed`, `GpuError`, `FittedParams`, `DatasetResiduals`, `CalibratedProject`, `ElapsedMs`)
  - `TBladeRampOptimizeInput` (`TargetXMm`, `TargetThicknessAngstrom`, `BladeStartXMm`, `BladeEndXMm`, `NumSegments`, `MaxSpeedMmPerS`, `MinSpeedMmPerS`, `MaxAccelMmPerS2`, `StepPitchMm`, `SmoothnessLambda`)
  - `TBladeRampOptimizeResult` (`Trajectory`, `SegmentDwellSec`, `PredictedThicknessMapAngstrom`, `PredictedAtTargetsAngstrom`, `RmseAngstrom`, `RelRmsePct`, `TotalDurationSec`, `MaxSpeedUsedMmPerS`, `MaxAccelUsedMmPerS2`, `UpdatedProject`, `ElapsedMs`)
  - `TSetpointControlId = (scPressureArMTorr, scLiftZMm, scDischargePowerW, scIonCurrentA, scBiasV, scFlowO2Sccm, scFlowN2Sccm)`
  - `TSetpointControlBound` (`Control`, `SourceIndex`, `MinVal`, `MaxVal`, `InitVal`)
  - `TProcessSetpointTargets` (`HasTargetRate`, `TargetRateAngstromPerS`, `RateWeight`, `HasMaxNonUniformity`, `MaxNonUniformityPct`, `UniformityWeight`, `HasTargetDepEnergy`, `TargetDepEnergyEv`, `DepEnergyWeight`, `HasTargetIonToNeutral`, `TargetIonToNeutralRatio`, `IonToNeutralWeight`)
  - `TProcessSetpointsOptimizeResult` (`BestCost`, `IterationsRun`, `DeviceUsed`, `AchievedRateAngstromPerS`, `AchievedNonUniformityPct`, `AchievedDepEnergyEv`, `AchievedIonToNeutralRatio`, `OptimizedProject`, `ElapsedMs`)
  - Functions:
    - `ApplySheathIonResputteringToMap(const AProject: TPvdProject; const AMat: TMaterialEntry; ATotalPowerW, APressureArPa, APressureO2Pa, APressureN2Pa: Double; var ATransport: TTransportResult)`
    - `ApplyFitVectorToProject(const ABase: TPvdProject; const ABounds: TArray<TFitParamBound>; const AX: TArray<Double>): TPvdProject`
    - `FitChamberParameters(const AProject: TPvdProject; const AProjectDir: string = ''; AProgress: TLfpsoProgressProc = nil; ATerminated: PInteger = nil): TFitChamberResult`
    - `OptimizeBladeRampNNLS(const AProject: TPvdProject; const AInput: TBladeRampOptimizeInput; const APrecomputedPackets: TArray<TBladePlanePacket> = nil): TBladeRampOptimizeResult`
    - `OptimizeProcessSetpoints(const AProject: TPvdProject; const AControls: TArray<TSetpointControlBound>; const ATargets: TProcessSetpointTargets; AProgress: TLfpsoProgressProc = nil; ATerminated: PInteger = nil): TProcessSetpointsOptimizeResult`

- [ ] **Step 1: Write failing `tests\Test.LfpsoBenchmarkV7.pas` (Benchmark `V7` + Review Focus #3, #4, #5)**

Register `PVDCalc.LFPSO` and `Test.LfpsoBenchmarkV7` in `tests\PVDCalcTests.dpr` / `.dproj` with tests:
```pascal
procedure TestV7SyntheticMultiLiftParameterRecovery;
// Benchmark V7 (Spec §5.6 + Campaign 2 (p, d) separation):
// 4-inch B4C (or Si) target (DC_B on glass substrate, M_proj < M_Ar for strong gas-rarefaction identifiability)
// across 3 lift heights d = 60, 110, 160 mm: 4 synthetic Profilm 3D 1D radial profiles (d=60 mm @ 1.5 mTorr; d=60, 110, 160 mm @ 12.0 mTorr, IonCurrentA=2.0 A).
// Ground truth: racetrack_r0 = 31.5 mm, rarefaction_alpha = 0.55; matching 24x24 grids, strictly independent random seeds (no inverse crime).
// Set broad bounds: racetrack_r0 in [20.0, 42.0] mm, rarefaction_alpha in [0.05, 0.95], wrong initial guess (24.0, 0.15).
// Run FitChamberParameters -> Assert:
//   Abs(FittedR0 - 31.5) / 31.5 <= 0.02;
//   Abs(FittedAlpha - 0.55) / 0.55 <= 0.02;
//   BestChi2 improves by > 20x vs initial guess.

procedure TestFitChamberBergHysteresis3051Window;
// Fit pump_speed_Lps and berg_yield_voltage_exp / berg_alpha_t against a Si + O2 hysteresis dataset matching the C310 [3051].log 385 V <-> 800 V window near 10 sccm O2.
// Assert: BestChi2 < 0.5, fitted hysteresis transition matches target within +/-5%.

procedure TestFitChamberRejectsInvertedBounds;
// Review Focus #3: Enabled FitBound with MinVal > MaxVal -> Assert FitChamberParameters raises EInvertedFitRange before allocating workers.

procedure TestLfpsoGpuFallbackAndRescoreBestOnCpu;
// Review Focus #4: Run FitChamberParameters with UseGPU = True and TGpuTransportEvaluator.FailAfter := 2 -> Assert fit completes cleanly on CPU fallback, GpuError <> '', and BestChi2 matches CPU rescore of CalibratedProject within 1e-9.

procedure TestBladeRampNNLSLinearLvfWedge;
// Run OptimizeBladeRampNNLS on C310 LVF SiO2 preset (0.3 mm blade gap, static substrate) for target linear ramp 1000 A -> 2500 A across x in [-6, +6] mm with StepPitchMm = 0.0025, MaxSpeedMmPerS = 2.0, MaxAccelMmPerS2 = 5.0.
// Assert: All SegmentDwellSec >= 0; all BladePosXMm are exact multiples of 0.0025 mm (tol 1e-9); MaxSpeedUsedMmPerS <= 2.0 + 1e-6; MaxAccelUsedMmPerS2 <= 5.0 + 1e-6; RelRmsePct < 1.5%.

procedure TestBladeRampRejectsRotatingSubstrateAndEnforcesKinematics;
// Review Focus #5:
// 1) Set Substrate.Motion := smRotate -> Assert OptimizeBladeRampNNLS raises EPvdOptimizeError containing 'blade_requires_static_substrate'.
// 2) Supply steep step target with strict MaxSpeedMmPerS = 0.5 and MaxAccelMmPerS2 = 0.5 -> Assert returned trajectory obeys speed/accel bounds strictly with zero negative dwell times.

procedure TestOptimizeProcessSetpointsAndIonBiasResputtering;
// 1) Run OptimizeProcessSetpoints varying PressureArMTorr in [1.0, 6.0] and LiftZMm in [70.0, 150.0] to hit a feasible target deposition rate and E_dep -> Assert achieved cost drops significantly and setpoints stay inside bounds.
// 2) Verify ApplySheathIonResputteringToMap reduces ThicknessAngstrom at BiasV = -150 V on conductive substrate vs floating, and leaves ThicknessAngstrom unchanged under Regime 3a positive bias (V_surf > V_p).
```

- [ ] **Step 2: Run test to verify failure**

Run: `cmd /c D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.LfpsoBenchmarkV7`
Expected: FAIL (missing `PVDCalc.LFPSO`).

- [ ] **Step 3: Implement `src\core\PVDCalc.LFPSO.pas`**

Implement:
- **LFPSO engine:** Port `X-RayCalc3` `TLFPSO_BASE` into a clean generic vector optimizer (`Dim = Length(EnabledBounds)`) backed by per-particle `TXoshiro256` (zero global `RandSeed` writes), Clerc-Kennedy constriction (`phi = 4.1`, `chi = 0.72984`), Mantegna Lévy flight (`beta = 1.5`, `FLevyScale = 0.01 + 0.09 * (1 - t / TMax)`, adaptive `LevyProb`), reflecting walls (`0.5` velocity damping), jamming `Shake` (`KVmax = 1.41`, `KChiSqr = 1.41`, `ReInitMax = 3`), cooperative `ATerminated` check (`TInterlocked`), and optional `LogScale` coordinate transform ($\ln x \in [\ln x_{\min}, \ln x_{\max}]$).
- **Common Random Numbers (CRN) & `RescoreBestOnCpu`:** Preload all enabled calibration datasets once before iteration `0`, assign each dataset a fixed deterministic seed `BaseSeed xor (UInt64(D + 1) * $9E3779B97F4A7C15)`, evaluate swarm particles across `TThread` CPU workers with `NumThreads = 1` per inner `RunTransportMC` call (preventing thread oversubscription), or evaluate via a single `TGpuTransportEvaluator` instance on the fitting thread with mid-run CPU fallback, and always invoke `RescoreBestOnCpu` on `abest` before returning.
- **Optional 2D ion-bias resputtering (`ApplySheathIonResputteringToMap`):** When `AProject.Substrate.IncludeIonBiasResputtering` is `True`, evaluate radial `SolveBipolarSheath` profiles on ring radii spanning the substrate, integrate IED-weighted Yamamura sputter yield $Y_{\text{ion}}(E_i)$ for positive ions, and subtract resputtered thickness (clamped at `0 Å`) without modifying raw `FluxBySpecies` exported to **LAMMPS**.
- **`OptimizeBladeRampNNLS`:** Reject `smRotate` with `blade_requires_static_substrate`, quantize segment edges to `StepPitchMm` (`0.0025 mm`), build the exact kinematic matrix $\mathbf{A}$ (`Å/s` per segment dwell) from `BladePackets` with `0.3 mm` gap ballistic projection, solve regularized bounded NNLS $\min \|\mathbf{A}\boldsymbol{\tau} - \mathbf{h}_{\text{target}}\|_2^2 + \lambda \|\mathbf{D}\boldsymbol{\tau}\|_2^2$ subject to $\tau_j \ge \Delta x_j / v_{\max}$ via projected coordinate descent / active-set updates, project segment speeds to obey `MaxAccelMmPerS2`, convert to monotonic `TBladeTrajectory`, and score final RMSE via `EvaluateBladeTrajectoryFast`.
- **`OptimizeProcessSetpoints`:** Reuse the same LFPSO vector engine over `TSetpointControlBound` controls to minimize weighted squared relative error on target rate, cross-uniformity, $E_{\text{dep}}$, and $J_i / J_n$.

- [ ] **Step 4: Run Task 4 tests (Benchmark `V7`) and verify zero leaks**

Run: `cmd /c D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.LfpsoBenchmarkV7`
Expected: PASS (`V7` recovers `racetrack_r0` and `rarefaction_alpha` within `±2.0%`), exit code `0`, `0` memory leaks.

- [ ] **Step 5: Commit**

```powershell
git -C "D:\DelphiProjects\PVDCalc" add src\core\PVDCalc.LFPSO.pas tests\Test.LfpsoBenchmarkV7.pas tests\PVDCalcTests.dpr tests\PVDCalcTests.dproj
git -C "D:\DelphiProjects\PVDCalc" commit -m "feat: implement LFPSO fit_chamber, blade_ramp NNLS, process_setpoints optimizer, and V7"
```

---

### Task 5: Headless CLI `fit`, `optimize`, and `calc --gpu` Commands & Full Plan 2 Verification

**Files:**
- Modify: `src\cli\PVDCalc.CliRunner.pas`, `PVDCalcCLI.dpr`, `PVDCalcCLI.dproj`, `README.md`
- Create: `tests\Test.CliPlan2.pas`
- Modify: `tests\PVDCalcTests.dpr`, `tests\PVDCalcTests.dproj`

**Interfaces:**
- Consumes: `PVDCalc.ProjectIO`, `PVDCalc.AdsTelemetry`, `PVDCalc.GpuTransport`, `PVDCalc.LFPSO`
- Produces:
  - Extended CLI subcommands in `RunCli`:
    - `PVDCalcCLI.exe calc <project.pvdx> [--particles <N>] [--gpu] --out <dir>` (`summary.json` adds `device_used`, `gpu_shader_mode`, `gpu_error`)
    - `PVDCalcCLI.exe fit <project.pvdx> [--pop <N>] [--iters <N>] [--particles <N>] [--seed <S>] [--gpu] --out <dir>` (writes `calibrated_project.pvdx`, `fit_report.json`, `residuals.csv`; emits JSON summary to stdout)
    - `PVDCalcCLI.exe optimize <project.pvdx> --mode <blade_ramp|process_setpoints> [--target-csv <csv>] [--min-thick-A <val> --max-thick-A <val>] [--x-min-mm <val> --x-max-mm <val>] [--segments <M>] [--max-speed-mms <val>] [--max-accel-mms2 <val>] [--target-rate-As <val>] [--max-nonunif-pct <val>] [--target-edep-eV <val>] [--target-ji-jn <val>] [--pop <N>] [--iters <N>] [--gpu] --out <dir>` (writes `optimized_project.pvdx`, `optimize_report.json`, and for `blade_ramp`: `blade_trajectory.csv` + `achieved_ramp_A.csv`)

- [ ] **Step 1: Write failing `tests\Test.CliPlan2.pas`**

Register `Test.CliPlan2` in `tests\PVDCalcTests.dpr` / `.dproj` with tests:
```pascal
procedure TestCliFitAndValidateInvertedBounds;
// 1) Save project with inverted fit_bounds -> RunCli(['validate', BadProj]) -> Assert exit code = 2 and error mentions inverted range.
// 2) Save synthetic calibration project -> RunCli(['fit', GoodProj, '--pop', '16', '--iters', '12', '--particles', '20000', '--out', OutDir]) -> Assert exit code = 0, calibrated_project.pvdx / fit_report.json / residuals.csv exist, JSON contains best_chi2 and device_used.

procedure TestCliOptimizeBladeRampAndProcessSetpoints;
// 1) RunCli(['optimize', 'data\default_ads_c310.pvdx', '--mode', 'blade_ramp', '--min-thick-A', '1000', '--max-thick-A', '2500', '--x-min-mm', '-6', '--x-max-mm', '6', '--segments', '24', '--out', OutDir1]) -> Assert exit code = 0, blade_trajectory.csv, achieved_ramp_A.csv, optimized_project.pvdx, optimize_report.json exist with rel_rmse_pct < 2.0.
// 2) RunCli(['optimize', PresetProj, '--mode', 'process_setpoints', '--target-rate-As', '5.0', '--pop', '12', '--iters', '8', '--out', OutDir2]) -> Assert exit code = 0, optimized_project.pvdx and optimize_report.json exist.

procedure TestCliCalcGpuFlag;
// RunCli(['calc', 'data\default_ads_c310.pvdx', '--particles', '50000', '--gpu', '--out', OutDir]) -> Assert exit code = 0, summary.json contains 'device_used' and valid mean_thickness_A > 0.
```

- [ ] **Step 2: Run test to verify failure**

Run: `cmd /c D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.CliPlan2`
Expected: FAIL (`fit` and `optimize` CLI commands not implemented).

- [ ] **Step 3: Implement CLI commands in `PVDCalc.CliRunner.pas`, update `.dpr`/`.dproj` and `README.md`**

Wire `CmdFit`, `CmdOptimize`, and `--gpu` on `CmdCalc` in `PVDCalc.CliRunner.pas` (calling `RunTransportAuto`, `FitChamberParameters`, `OptimizeBladeRampNNLS`, and `OptimizeProcessSetpoints`, applying `ApplySheathIonResputteringToMap` in `ExecuteFullPipeline` when `Proj.Substrate.IncludeIonBiasResputtering` is `True`). Register `PVDCalc.AdsTelemetry`, `PVDCalc.GpuTransport`, and `PVDCalc.LFPSO` in `PVDCalcCLI.dpr` / `PVDCalcCLI.dproj`. Update `README.md` with `fit`, `optimize`, `--gpu` usage examples and Benchmark `V7`.

- [ ] **Step 4: Run full Win64 build and complete DUnitX verification suite (`V1`–`V7`)**

Run: `cmd /c D:\DelphiProjects\PVDCalc\build.cmd`
Expected: Debug and Release Win64 `PVDCalcCLI.exe` and Debug Win64 `PVDCalcTests.exe` compile with exit code `0` and `0` project warnings.
Run: `cmd /c D:\DelphiProjects\PVDCalc\tests\run_tests.cmd`
Expected: All Plan 1 + Plan 2 fixtures (`V1`–`V7`, ADS importers, D3D11 GPU self-check/fallback, CLI Plan 1 & Plan 2) PASS with exit code `0` and `0` memory leaks.
Run smoke command: `D:\DelphiProjects\PVDCalc\out\bin\PVDCalcCLI.exe validate D:\DelphiProjects\PVDCalc\data\default_ads_c310.pvdx`
Expected: `{"valid": true, "errors": []}`, exit code `0`.

- [ ] **Step 5: Commit & Final Whole-Branch Review**

```powershell
git -C "D:\DelphiProjects\PVDCalc" add src\cli\PVDCalc.CliRunner.pas PVDCalcCLI.dpr PVDCalcCLI.dproj tests\Test.CliPlan2.pas tests\PVDCalcTests.dpr tests\PVDCalcTests.dproj README.md
git -C "D:\DelphiProjects\PVDCalc" commit -m "feat: add CLI fit, optimize, and calc --gpu commands with Plan 2 tests"
```
Run mandatory Full-Tier independent whole-branch code review (`requesting-code-review`) before merging `plan2-lfpso-ads-gpu` into `master`.
