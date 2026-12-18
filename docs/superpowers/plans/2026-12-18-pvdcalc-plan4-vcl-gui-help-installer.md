# PVDCalc Plan 4: Native Win64 VCL Desktop GUI (`PVDCalc.exe`), Offline HTML Help & Inno Setup 6 Installer Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the native Embarcadero Delphi 13 Win64 VCL desktop application `PVDCalc.exe` (`PVDCalc.groupproj`, `PVDCalc.dproj`, `frm_Main`, `Chamber3D` / `FluxMap` / `SheathView` / `FitView` frames, non-blocking background worker with cooperative cancellation, offscreen `PlotRenderer`, and `PVDCalcCLI.exe gui`), author the 7-chapter offline HTML User Manual and Physics Reference (`Help\`), package the suite with Inno Setup 6 (`installer\PVDCalcSetup.iss`), and pass full DUnitX + headless installer verification with `0` warnings and `0` memory leaks.

**Architecture:** All VCL UI, offscreen bitmap rendering, and background UI worker units live exclusively under `src\gui\`, keeping `src\core\`, `src\cli\`, and `src\mcp\` 100% free of `Vcl.*` and `Rz*` units (`PVDCalcCLI.dproj` and `PVDCalcMCP.dproj` remain `FrameworkType=None`). `PVDCalc.GuiWorker.pas` runs forward Monte Carlo + sheath pipelines, Berg hysteresis sweeps, LFPSO `fit_chamber`, NNLS `blade_ramp`, LFPSO `process_setpoints`, and **LAMMPS**/`LEdit` exports on a joinable `TPvdGuiWorkerThread` (`FreeOnTerminate = False`) that posts progress and managed value-record results via `TThread.Queue(Self, ...)` and aborts cooperatively via atomic `FCancelFlag: Integer`. `PVDCalc.PlotRenderer.pas` renders publication-grade `pf24bit` `TBitmap` plots (`Chamber3D` projection, Viridis/Coolwarm 2D maps, 1D linecuts, sheath IED & 2D probe EADs, Berg S-curves, LFPSO convergence, and NNLS blade-ramp trajectories) displayed across four design-time `TFrame` views embedded inline in `frm_Main.dfm`.

**Tech Stack:** Embarcadero Delphi 13 (`Studio\37.0`, `dcc64.exe`, `Win64`, `FrameworkType=VCL`), GetIt Bonus KSVC (`$(BDSCOMMONDIR)\CatalogRepository\BonusKSVC\8.0.3\Lib\RX13\Win64` — `RzCommon`, `RzPanel`, `RzSplit`, `RzTabs`, `RzStatus`, `RzButton`, `RzEdit`, `RzCmboBx`, `RzRadChk`, `RzLabel`), VCL `TImageCollection` + `TVirtualImageList` (design-time DFM embedded alpha PNGs), `Vcl.Graphics` + `Vcl.Imaging.pngimage`, offline HTML5/CSS3 + SVG icons (`Help\`), Inno Setup 6 (`ISCC.exe`), DUnitX (`ReportMemoryLeaksOnShutdown := True`).

**Spec:** [`D:\DelphiProjects\PVDCalc\docs\superpowers\specs\2026-12-18-pvdcalc-design.md`](file:///D:/DelphiProjects/PVDCalc/docs/superpowers/specs/2026-12-18-pvdcalc-design.md)

**Risk Classification (`calibrating-rigor-to-risk`):** `Risk: C X R` -> **Full Tier** (public CLI `gui` subcommand, `.pvdx` UI round-trip & installer file-association contracts `C`; cross-boundary integration across VCL GUI, VCL-free core/CLI/MCP, D3D11 GPU self-check, HTML `Help\`, and Inno Setup packaging `X`; multi-threaded UI worker `TThread.Queue` synchronization, cooperative `@FCancelFlag` abort, and leak-free form teardown `R`; requires TDD, runtime verification, and mandatory independent code review).

---

## 4-Plan Subsystem Roadmap

1. **Plan 1 (Done, merged on `master` at `89c2658`):** Core multi-species physics (`Ar + O2 + N2`), `.pvdx` IO, **LAMMPS**/`LEdit` exporter, `PVDCalcCLI.exe`, and benchmarks `V1`–`V6` (`38/38` tests).
2. **Plan 2 (Done, merged on `master` at `2dd54c4`):** `.pvdx` calibration/fit schema extensions, ADS/`Profilm 3D`/v3 `.xrcx` importers, optional D3D11 HLSL compute shader (`PVDCalc.GpuTransport.pas`), LFPSO `fit_chamber` + dual-mode `optimize_process`, CLI `fit`/`optimize`/`calc --gpu`, and benchmark `V7` (`61/61` tests).
3. **Plan 3 (Done, merged on `master` at `68a4211`):** Stdio JSON-RPC 2.0 MCP server (`PVDCalcMCP.exe`, all `13` tools + async job queue + `--workdir`/`--allow-read` sandbox + `smoke\session.ps1`) and benchmark `V8` (`75/75` tests).
4. **Plan 4 (This Document — Final Subsystem Plan):** Native Win64 VCL Desktop GUI (`PVDCalc.exe`), `PVDCalcCLI.exe gui`, offline HTML Help (`Help\`), and Inno Setup 6 installer (`installer\PVDCalcSetup.iss`).

---

## Global Constraints

- Target **Embarcadero Delphi 13** (`C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\rsvars.bat`), **Win64** (`msbuild /t:Build /p:Platform=Win64`; never `/t:Make`). Run commands through PowerShell (`pwsh`) or `cmd /c` (never bare `bash`).
- Keep `src\core\`, `src\cli\`, and `src\mcp\` 100% free of `Vcl.*` and `Rz*` units (`PVDCalcCLI.dproj` and `PVDCalcMCP.dproj` must keep `FrameworkType=None`). Place all VCL forms, frames, plot renderers, and UI worker classes under `src\gui\`.
- Define **all** VCL controls in text `.dfm` files. Never create VCL controls dynamically at runtime (`TControl`/`TWinControl` subclasses); toggle `Visible` or `Enabled` for conditional UI.
- Use `TImageCollection` + `TVirtualImageList` (`Vcl.ImageCollection`, `Vcl.VirtualImageList`, `Vcl.BaseImageCollection`) with design-time hex-embedded `32×32` PNGs in `frm_Main.dfm`. Never use `TImageList` and do not rely on gitignored custom `.res` files for toolbar icons.
- Set `AlignWithMargins = True` on every VCL control whose `Align` property is set (`alTop`, `alBottom`, `alLeft`, `alRight`, `alClient`).
- On Raize container controls that expose `BorderOuter` (`TRzPanel`, `TRzGroupBox`, `TRzToolbar`, `TRzStatusBar`, `TRzSplitter`), set `BorderOuter = fsFlatRounded` (`uses RzCommon`). On Raize controls that expose `Transparent` (`TRzPanel`, `TRzGroupBox`, `TRzLabel`, `TRzCheckBox`, `TRzRadioButton`), set `Transparent = True` and never hard-code `Color` so VCL styles render cleanly. Do **not** write `Transparent = True` on controls that lack a published `Transparent` property (`TRzStatusBar`, `TRzSplitter`, `TRzPageControl`, `TRzTabSheet`, `TRzEdit`, `TRzComboBox`, `TRzMemo`, `TRzButton`).
- Never block the VCL main thread during Monte Carlo transport, Berg hysteresis sweeps, LFPSO `fit_chamber`, `optimize_process`, or **LAMMPS** export. Always run via `TPvdGuiWorkerThread` and marshal UI updates through `TThread.Queue(Self, ...)`.
- Canonical internal solver units remain: lengths `mm`, thicknesses and rates **Å** (`1 nm = 10 Å`), energies `eV`, potentials `V`, currents `A`, gas density `mm^-3`, angles `rad` (convert `deg <-> rad` only at the UI display boundary).
- Use **`substrate`** (bare base plate/wafer/slide) and **`specimen`** (coated sample) across all code, `.dfm` captions, HTML help pages, installer text, and tests. Run X-ray mirror presets/examples on **glass substrates** using **`DC_B` only**.
- Pair every object `Create` with `try / finally / Free`; verify `0` memory leaks under `ReportMemoryLeaksOnShutdown := True` in `PVDCalcTests.exe` and Debug `PVDCalc.exe`.
- Strict Code Comment Policy: comments are prohibited by default; every comment must prove its right to exist. Pass this rule verbatim to every subagent.
- Preserve CRLF line endings and UTF-8 consistency across `.pas`, `.dpr`, `.dfm`, `.dproj`, `.html`, `.css`, `.iss`, `.ps1`, and `.md` files. Never store raw measured datasets in `D:\DelphiProjects\PVDCalc\`, and never run `git push` without explicit PI authorization.

## Review Focus

Five input classes and failure modes most likely to bite an operator of `PVDCalc.exe`, each pinned to an automated test in its owning task:

1. **Form close or rapid Cancel/Re-run while an LFPSO swarm or Monte Carlo batch is in flight (`TPvdGuiWorkerThread` lifetime & `TThread.Queue` race):** Destroying `TfrmMain` or launching a new job while a worker thread still has pending `TThread.Queue` closures can invoke callbacks on freed VCL controls or deadlock shutdown. `TPvdGuiWorkerThread` must pass `Self` to every `TThread.Queue(Self, ...)` call, pass `@FCancelFlag` into `FitChamberParameters` and `OptimizeProcessSetpoints`, and `TfrmMain.CancelAndJoinWorker` must atomically set `FCancelFlag := 1`, call `Terminate` + `WaitFor`, call `TThread.RemoveQueuedEvents(FWorker)`, and `FreeAndNil(FWorker)` with `0` leaks (pinned in Task 1 `TestWorkerAsyncFitCancelAndRapidTeardownNoLeaks` and Task 3 `TestMainFormAsyncRunAndCloseDuringFitNoLeaks`).
2. **Lossy or unit-corrupting `.pvdx` UI round-trip (`LoadProjectToUI` -> `BuildProjectFromUI`) and C310 linear-blade rotation interlock:** Rebuilding `TPvdProject` from primary form fields can silently drop `CalibrationDatasets`, `FitBounds`, `BladeTrajectory`, `Lfpso`, secondary sources `Sources[1..N-1]`, or `NegIonYieldOverride = -1`, drift `TiltThetaRad`/`TiltPhiRad` under repeated `deg <-> rad` conversions, or permit `Substrate.Motion = smRotate` when `Chamber.BladeEnabled = True`. `TfrmMain` must retain a deep-cloned `FCurrentProject` baseline, update edited slices in place with `1e-9 rad` angular fidelity, and enforce/flag the `BladeEnabled => smStatic` interlock (pinned in Task 3 `TestMainFormMultiSourceAndCalibrationProjectRoundTrip` and `TestMainFormBladeRotateInterlockValidation`).
3. **Silent operator hazards on insulating `0.5 mm` glass `substrates` and positive-bias sheath regimes (`Spec §5.4.2` & `§5.4.3`):** Applying pure DC holder bias to an insulating glass **substrate** clamps surface potential to floating $V_f$ (`sfInsulatingDcClamped`), while positive bias above $V_{p0}$ either triggers `sfElectronSheathActive` (with electron heating $q_e$) or `sfGlobalAnodeLock` ($A_{\text{holder}}/A_{\text{wall}} \ge \mu_c$). `TframeSheathView` must visibly display and populate explicit operator warning/diagnostic banners for all three flags (pinned in Task 2 `TestSheathViewDisplaysInsulatingAndPositiveBiasDiagnostics`).
4. **DFM runtime deserialization crashes (`EReadError`), VCL style violations, and `Vcl.*` leakage into `src\core\` / `src\cli\` / `src\mcp\`:** An unpublished property in `.dfm` compiles in `dcc64` but fails at `TfrmMain.Create`, and accidental `Vcl.Graphics` imports in `src\core\` or `src\cli\` break headless builds. Task 3 pins both runtime instantiation (`TfrmMain.Create(nil)`) and a static source/DFM compliance audit (`TestVclDfmAndLayerBoundaryCompliance`) scanning every `.pas` and `.dfm` under `src\`.
5. **Degenerate / zero-span plot inputs and missing `Help\` or installer files on end-user machines:** All-zero maps, single-iteration cancelled LFPSO histories, or tiny paintbox dimensions (`1×1`) can cause division-by-zero in heatmap/axis scaling, while unstaged `Help\` assets or broken relative HTML links break `F1` offline help. `PVDCalc.PlotRenderer` must clamp degenerate spans and dimensions cleanly, and Tasks 4–5 verify all `Help\` HTML/CSS/SVG assets, internal links, `PVDCalcCLI gui --dry-run`, `PVDCalc.exe --headless-smoke`, and a real silent Inno Setup install into a temporary directory (pinned in Task 1 `TestPlotRendererHandlesZeroSpanAndEmptyInputs`, Task 4 `TestHelpAssetsCliGuiAndHeadlessExeSmoke`, and Task 5 silent-install smoke check).

---

## File Structure (Plan 4 Deliverables)

```text
D:\DelphiProjects\PVDCalc\
  PVDCalc.groupproj                        [Create] Delphi 13 IDE group (PVDCalc -> PVDCalcCLI -> PVDCalcMCP -> PVDCalcTests)
  PVDCalc.dpr                              [Create] Win64 VCL GUI entrypoint (--headless-smoke & startup .pvdx path support)
  PVDCalc.dproj                            [Create] Win64 VCL Debug/Release MSBuild project -> out\bin\PVDCalc.exe
  build.cmd                                [Modify] Clean stale .res, build Debug+Release PVDCalc.dproj, stage data\ & Help\
  run_gui.bat                              [Create] Convenience launcher for out\bin\PVDCalc.exe
  README.md                                [Modify] Document PVDCalc.exe GUI, CLI gui, Help\, and Inno Setup installer
  Artwork\
    generate_icons.py                      [Create] Deterministic Pillow/SVG generator for AppIcon.ico, UWP PNGs, Help SVGs, and DFM toolbar PNG hex
    AppIcon.png                            [Create] 256x256 master application icon
    Windows\
      AppIcon.ico                          [Create] Multi-resolution Windows icon (16..256 px)
      Uwp_44.png                           [Create] 44x44 logo
      Uwp_150.png                          [Create] 150x150 logo
  src\
    cli\
      PVDCalc.CliRunner.pas                [Modify] Add VCL-free `gui [<project.pvdx>] [--dry-run]` subcommand via CreateProcessW
    gui\
      PVDCalc.GuiWorker.pas                [Create] ClonePvdProject, TPvdGuiPipelineResult, RunGuiForwardPipeline, RunGuiReactiveSweep, TPvdGuiWorkerThread
      PVDCalc.PlotRenderer.pas             [Create] Offscreen TBitmap scientific plots (Chamber3D, Viridis/Coolwarm FluxMap, Linecut, Sheath IED, Probe EAD, Reactive S-curve, Fit Convergence, Blade Ramp) + PNG saver
      frame_Chamber3D.pas / .dfm           [Create] Interactive 3D orthographic/cross-section chamber view + pose/probe inspector table
      frame_FluxMap.pas / .dfm             [Create] 2D substrate thickness/energy/P*/flux heatmap + 1D X/Y linecuts + stats & CSV/PNG export
      frame_SheathView.pas / .dfm          [Create] Bipolar sheath metrics, operator warning banners, IED, 2D probe EAD, Berg S-curve sweep, LAMMPS export trigger
      frame_FitView.pas / .dfm             [Create] Calibration datasets & 14-param bounds editor, live LFPSO convergence, residuals, dual-mode blade_ramp / process_setpoints optimizer
      frm_Main.pas / .dfm                  [Create] Main Win64 VCL workbench window, TImageCollection + TVirtualImageList, multi-tab .pvdx inspector, inline frames, status bar, F1 help
  Help\
    css\style.css                          [Create] Offline responsive scientific manual stylesheet
    images\logo.png                        [Create] Header icon generated by Artwork\generate_icons.py
    icons\*.svg                            [Create] 14 40x40 vector toolbar/section SVG icons (#19375F / #2D64AA / #3CB4DC)
    index.html                             [Create] Welcome, 3-frontend architecture, canonical units (mm, Å, eV, V)
    getting-started.html                   [Create] VCL GUI walkthrough, CLI subcommands (incl. gui), MCP 13-tool reference
    physics-reactive-target.html           [Create] Module A: Racetrack, multi-gas Berg simplex, Thompson/Yamamura BCA, O-/CN-
    physics-transport-blade.html           [Create] Module B: ZBL/Kr-C LUTs, stripping, Rossnagel rarefaction, 0.3 mm blade kinematics, D3D11 GPU
    physics-bipolar-sheath.html            [Create] Module C: Child-Langmuir + CX MC, 0.5 mm glass clamping/RF split, Baalrud/Lieberman mu_c positive bias
    calibration-and-lammps.html            [Create] LFPSO fit_chamber (ADS L3_36, Profilm, XRCX), optimize_process, LAMMPS + LEdit export
    verification-and-references.html       [Create] Benchmarks V1-V8 acceptance gates and literature citations
  installer\
    PVDCalcSetup.iss                       [Create] 64-bit Inno Setup 6 installer script (PVDCalc.exe, PVDCalcCLI.exe, PVDCalcMCP.exe, data\, Help\, LICENSE, optional .pvdx association)
    build-installer.ps1                    [Create] Release build + staging + ISCC.exe compiler wrapper -> dist\PVDCalc-Setup-1.0.0.exe
    build-installer.bat                    [Create] Batch entrypoint invoking build-installer.ps1 via pwsh
  tests\
    PVDCalcTests.dpr / .dproj              [Modify] Enable VCL namespace + BonusKSVC search path for GUI tests; register src\gui\ units and Plan 4 fixtures
    run_tests.cmd                          [Modify] Build PVDCalc.dproj & PVDCalcMCP.dproj Release + stage data\ and Help\ before running PVDCalcTests.exe
    Test.GuiWorkerPlots.pas                [Create] Task 1 DUnitX tests for TPvdGuiWorkerThread, cancellation, and all 8 PlotRenderer functions
    Test.GuiFrames.pas                     [Create] Task 2 DUnitX tests for Chamber3D, FluxMap, SheathView warning banners, and FitView bindings
    Test.GuiMainForm.pas                   [Create] Task 3 DUnitX tests for TfrmMain round-trip, blade interlock, async close teardown, and DFM/layer compliance scan
    Test.GuiCliHelp.pas                    [Create] Task 4 DUnitX tests for CLI `gui`, `PVDCalc.exe --headless-smoke`, and offline HTML Help integrity
```

### Non-Circular Unit Dependency Order (`src\gui\`)

Keep `interface` `uses` strictly acyclic:
- `PVDCalc.GuiWorker` (`interface` uses `System.*` + `src\core\PVDCalc.*` only — zero forms or frames).
- `PVDCalc.PlotRenderer` (`interface` uses `System.*`, `Vcl.Graphics`, `src\core\PVDCalc.*`, `PVDCalc.GuiWorker`).
- `frame_Chamber3D`, `frame_FluxMap`, `frame_SheathView`, `frame_FitView` (`interface` uses `System.*`, `Vcl.*`, `Rz*`, `src\core\PVDCalc.*`, `PVDCalc.GuiWorker`, `PVDCalc.PlotRenderer` — frames never reference `frm_Main`; parent actions wire via callback properties `TProc` / `TNotifyEvent`).
- `frm_Main` (`interface` uses `System.*`, `Vcl.*`, `Rz*`, `src\core\PVDCalc.*`, `PVDCalc.GuiWorker`, `PVDCalc.PlotRenderer`, and all four `frame_*` units).

---

## Pre-Flight (Run Once at Execution Start, After PI Plan Approval)

- [ ] **Step 0: Fork feature branch `plan4-vcl-gui` from clean `master`**

Run:
```powershell
git -C "D:\DelphiProjects\PVDCalc" rev-parse --short HEAD
git -C "D:\DelphiProjects\PVDCalc" status -sb
git -C "D:\DelphiProjects\PVDCalc" checkout -b plan4-vcl-gui
cmd /c "D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.McpToolsV8"
```
Expected: Branch switches cleanly to `plan4-vcl-gui`, and `Test.McpToolsV8` passes `6/6` with `0` leaks.

---

## Tasks

### Task 1: Non-Blocking GUI Worker Thread (`PVDCalc.GuiWorker.pas`) & Offscreen Plot Renderer (`PVDCalc.PlotRenderer.pas`)

**Files:**
- Create: `src\gui\PVDCalc.GuiWorker.pas`
- Create: `src\gui\PVDCalc.PlotRenderer.pas`
- Create: `tests\Test.GuiWorkerPlots.pas`
- Modify: `tests\PVDCalcTests.dpr`, `tests\PVDCalcTests.dproj`

**Interfaces:**
- Consumes: `PVDCalc.Types`, `PVDCalc.Materials`, `PVDCalc.Geometry`, `PVDCalc.BergReactive`, `PVDCalc.TargetBCA`, `PVDCalc.TransportMC`, `PVDCalc.GpuTransport`, `PVDCalc.SheathBipolar`, `PVDCalc.ProjectIO`, `PVDCalc.LFPSO`, `PVDCalc.LammpsExport`
- Produces:
  - `PVDCalc.GuiWorker`:
    - `TPvdGuiWorkerKind = (gwkTransportAndSheath, gwkReactiveSweep, gwkFitChamber, gwkOptimizeBladeRamp, gwkOptimizeSetpoints, gwkExportLammps);`
    - `TPvdGuiPipelineResult = record` (`Project: TPvdProject; Materials: TArray<TMaterialEntry>; BergStates: TArray<TBergState>; Transport: TTransportResult; BladeRampThicknessAngstrom: TArray<Double>; HasBladeRampMap: Boolean; SheathResults: TArray<TSheathResult>; PrimarySheath: TSheathResult; MinThicknessA, MeanThicknessA, MaxThicknessA, NonUniformityPct: Double; DeviceUsed, GpuShaderMode, GpuError: string; ElapsedMs: Double;`)
    - `TPvdGuiReactiveSweepResult = record` (`GasIsN2: Boolean; MaxFlowSccm: Double; Steps: Integer; UpSweep, DownSweep: TArray<TBergSweepPoint>; ElapsedMs: Double;`)
    - `TPvdGuiWorkerOutcome = record` (`Kind: TPvdGuiWorkerKind; Cancelled: Boolean; ErrorMessage: string; Pipeline: TPvdGuiPipelineResult; ReactiveSweep: TPvdGuiReactiveSweepResult; FitResult: TFitChamberResult; BladeOptResult: TBladeRampOptimizeResult; SetpointsOptResult: TProcessSetpointsOptimizeResult; LammpsSummary: TLammpsExportSummary;`)
    - `TPvdGuiLogEvent = reference to procedure(const AMessage: string);`
    - `TPvdGuiProgressEvent = reference to procedure(const AInfo: TLfpsoProgressInfo);`
    - `TPvdGuiDoneEvent = reference to procedure(const AOutcome: TPvdGuiWorkerOutcome);`
    - `function ClonePvdProject(const ASrc: TPvdProject): TPvdProject;`
    - `function RunGuiForwardPipeline(const AProject: TPvdProject; const AProjectDir: string = ''; AForceGpu: Boolean = False): TPvdGuiPipelineResult;`
    - `function RunGuiReactiveSweep(const AProject: TPvdProject; AGasIsN2: Boolean; AMaxFlowSccm: Double; ASteps: Integer): TPvdGuiReactiveSweepResult;`
    - `TPvdGuiWorkerThread = class(TThread)` with factory constructors `CreateForward`, `CreateReactiveSweep`, `CreateFitChamber`, `CreateOptimizeBladeRamp`, `CreateOptimizeSetpoints`, `CreateExportLammps`, plus `procedure RequestCancel;`, `function IsCancelRequested: Boolean;`, and `property Kind: TPvdGuiWorkerKind read FKind;` (`FreeOnTerminate := False`, all `TThread.Queue(Self, ...)` calls bound to `Self`, `@FCancelFlag` passed to LFPSO routines).
  - `PVDCalc.PlotRenderer`:
    - `TFluxMapField = (fmfThicknessA, fmfBladeRampA, fmfMeanEnergyEv, fmfDepEnergyEv, fmfPeeningPStar, fmfMeanAngleDeg, fmfThetaO, fmfThetaN, fmfSpeciesFlux);`
    - `function RenderChamber3DBitmap(const AProject: TPvdProject; AAzimuthDeg, AElevationDeg: Double; AShowCrossSection: Boolean; AWidth: Integer = 900; AHeight: Integer = 620): TBitmap;`
    - `function RenderFluxMapBitmap(const APipe: TPvdGuiPipelineResult; AField: TFluxMapField; ASpeciesIdx: Integer = 0; AWidth: Integer = 860; AHeight: Integer = 600): TBitmap;`
    - `function RenderLinecutBitmap(const APipe: TPvdGuiPipelineResult; AField: TFluxMapField; ASpeciesIdx: Integer = 0; AWidth: Integer = 860; AHeight: Integer = 340): TBitmap;`
    - `function RenderSheathIedBitmap(const ASheath: TSheathResult; AWidth: Integer = 820; AHeight: Integer = 420): TBitmap;`
    - `function RenderProbeEadPolarBitmap(const AProbe: TProbeEad3D; ASpeciesIdx: Integer = 0; AWidth: Integer = 820; AHeight: Integer = 420): TBitmap;`
    - `function RenderReactiveCurveBitmap(const AUp, ADown: TArray<TBergSweepPoint>; AGasIsN2: Boolean; AWidth: Integer = 820; AHeight: Integer = 420): TBitmap;`
    - `function RenderFitConvergenceBitmap(const AIters: TArray<Integer>; const ABestCosts: TArray<Double>; const ATitle: string; AWidth: Integer = 820; AHeight: Integer = 380): TBitmap;`
    - `function RenderBladeRampFitBitmap(const ATargetX, ATargetThickA, APredThickA: TArray<Double>; const ATraj: TBladeTrajectory; AWidth: Integer = 820; AHeight: Integer = 420): TBitmap;`
    - `procedure SaveBitmapAsPng(ABitmap: TBitmap; const AFilePath: string);`

- [ ] **Step 1: Update `tests\PVDCalcTests.dproj` and `tests\PVDCalcTests.dpr` for `src\gui\` and write failing `tests\Test.GuiWorkerPlots.pas`**

In `tests\PVDCalcTests.dproj`: set `<FrameworkType>VCL</FrameworkType>`, add `Vcl;Vcl.Imaging;Vcl.Touch;Vcl.Samples;Vcl.Shell;` to `DCC_Namespace`, and append `;..\src\gui;$(BDSCOMMONDIR)\CatalogRepository\BonusKSVC\8.0.3\Lib\RX13\Win64` to `DCC_UnitSearchPath` (leave `PVDCalcCLI.dproj` and `PVDCalcMCP.dproj` untouched at `FrameworkType=None`).
In `tests\Test.GuiWorkerPlots.pas`, write 4 tests:
1. `TestCloneProjectAndForwardWorkerQueue`: loads `default_ads_c310.pvdx` (`NumParticles := 20000`, `UseTimeSlicedBlade := False`), runs `TPvdGuiWorkerThread.CreateForward`, pumps `CheckSynchronize(20)` until callback fires, asserts `Outcome.Cancelled = False`, `Outcome.ErrorMessage = ''`, `Outcome.Pipeline.MeanThicknessA > 0`, `Outcome.Pipeline.HasBladeRampMap = True`, and mutating the original `TPvdProject.Sources[0].Name` does not alter `ClonePvdProject`.
2. `TestWorkerReactiveSweepAndLammpsExportQueue`: runs `CreateReactiveSweep` (`O2`, `20.0 sccm`, `12` steps) and `CreateExportLammps` (`ProbeIndex = 0`, `500` impacts into temp dir), pumping `CheckSynchronize`, asserting hysteresis `UpSweep`/`DownSweep` length `13` and `deposit_stream.in` + `impacts_schedule.dat` created.
3. `TestWorkerAsyncFitCancelAndRapidTeardownNoLeaks`: builds a 1-dataset synthetic `TPvdProject` (`MaxIterations := 80`, `Population := 16`, `FitParticles := 15000`), starts `TPvdGuiWorkerThread.CreateFitChamber`, waits until first progress callback or `50 ms`, calls `Worker.RequestCancel; Worker.WaitFor; TThread.RemoveQueuedEvents(Worker); Worker.Free;`, asserts join completes in `< 3000 ms` with `0` memory leaks, and repeats immediate cancel-before-drain teardown without calling `CheckSynchronize` to prove dropped queued closures leak `0` bytes.
4. `TestPlotRendererAllEightBitmapsAndZeroSpanGuards` (also covers `TestPlotRendererHandlesZeroSpanAndEmptyInputs`): renders all 8 `Render*Bitmap` functions on both valid pipeline outputs and degenerate inputs (empty `TPvdGuiPipelineResult`, all-zero `ThicknessAngstrom`, 1-point convergence array, `AWidth = 10`, `AHeight = 10`), asserts non-nil `TBitmap` with clamped minimum dimensions (`>= 200 × 160`), and saves PNG via `SaveBitmapAsPng` verifying `$89 $50 $4E $47` PNG header.

- [ ] **Step 2: Run `Test.GuiWorkerPlots` to verify it fails**

Run: `cmd /c "D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.GuiWorkerPlots"`
Expected: FAIL (missing `PVDCalc.GuiWorker` and `PVDCalc.PlotRenderer`).

- [ ] **Step 3: Implement `src\gui\PVDCalc.GuiWorker.pas` and `src\gui\PVDCalc.PlotRenderer.pas`**

- In `PVDCalc.GuiWorker.pas`: implement deep array cloning (`Sources`, `MdProbes`, `BladeTrajectory`, `CalibrationDatasets`, `FitBounds`), `RunGuiForwardPipeline` (matching `CliRunner.ExecuteFullPipeline` + `EvaluateBladeTrajectoryFast` when `RecordBladePackets` and trajectory `>= 2` points exist + computing min/mean/max thickness in **Å** and `(Max - Min) / (2 * Mean) * 100` non-uniformity %), `RunGuiReactiveSweep`, and `TPvdGuiWorkerThread` covering all 6 modes with `TInterlocked.Exchange(FCancelFlag, 1)` + `Terminate` and `TThread.Queue(Self, ...)`. If `IsCancelRequested` is true on exit, mark `Outcome.Cancelled := True` and suppress non-cancellation exceptions.
- In `PVDCalc.PlotRenderer.pas`: implement Viridis and Coolwarm 256-entry RGB LUTs, clean white scientific canvas helpers (`Segoe UI`, gridlines, nice tick stepping, finite/zero-span guards `if MaxV <= MinV then MaxV := MinV + 1.0`), 3D axonometric + `X–Z` chamber projection (`RenderChamber3DBitmap`), 2D heatmap + colorbar + probe circles (`RenderFluxMapBitmap`), center `X`/`Y` cross-sections (`RenderLinecutBitmap`), sheath IED histogram (`RenderSheathIedBitmap`), 2D `(E, theta_deg)` probe heatmap (`RenderProbeEadPolarBitmap`), up/down Berg $V_d$ & $\theta_t$ curve (`RenderReactiveCurveBitmap`), $\log_{10}$ cost vs. iteration (`RenderFitConvergenceBitmap`), dual-axis target/predicted ramp (**Å**) + $x_{\text{blade}}(t)$ (`RenderBladeRampFitBitmap`), and `SaveBitmapAsPng`.

- [ ] **Step 4: Run `Test.GuiWorkerPlots` and verify `PVDCalcCLI.dproj` / `PVDCalcMCP.dproj` remain VCL-free**

Run:
```powershell
cmd /c "D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.GuiWorkerPlots"
cmd /c "D:\DelphiProjects\PVDCalc\build.cmd"
```
Expected: `Test.GuiWorkerPlots` passes `4/4` with `0` leaks; `build.cmd` exits `0` with `0` compiler warnings.

- [ ] **Step 5: Commit Task 1**

```powershell
git -C "D:\DelphiProjects\PVDCalc" add src/gui/PVDCalc.GuiWorker.pas src/gui/PVDCalc.PlotRenderer.pas tests/Test.GuiWorkerPlots.pas tests/PVDCalcTests.dpr tests/PVDCalcTests.dproj
git -C "D:\DelphiProjects\PVDCalc" commit -m "feat(gui): add non-blocking GUI worker thread and scientific plot renderer"
```

---

### Task 2: Four Reusable VCL Views (`frame_Chamber3D`, `frame_FluxMap`, `frame_SheathView`, `frame_FitView`)

**Files:**
- Create: `src\gui\frame_Chamber3D.pas`, `src\gui\frame_Chamber3D.dfm`
- Create: `src\gui\frame_FluxMap.pas`, `src\gui\frame_FluxMap.dfm`
- Create: `src\gui\frame_SheathView.pas`, `src\gui\frame_SheathView.dfm`
- Create: `src\gui\frame_FitView.pas`, `src\gui\frame_FitView.dfm`
- Create: `tests\Test.GuiFrames.pas`
- Modify: `tests\PVDCalcTests.dpr`, `tests\PVDCalcTests.dproj`

**Interfaces:**
- Consumes: `PVDCalc.GuiWorker`, `PVDCalc.PlotRenderer`, core `PVDCalc.*` units, Bonus KSVC (`RzCommon`, `RzPanel`, `RzSplit`, `RzTabs`, `RzButton`, `RzEdit`, `RzCmboBx`, `RzRadChk`, `RzLabel`)
- Produces:
  - `TframeChamber3D = class(TFrame)` (`procedure BindProject(const AProject: TPvdProject);`, `procedure SetViewAngles(AAzimuthDeg, AElevationDeg: Double; ACrossSection: Boolean);`, `procedure ExportCurrentPng(const APath: string);`, `property PreviewBitmap: TBitmap;`)
  - `TframeFluxMap = class(TFrame)` (`procedure BindPipelineResult(const APipe: TPvdGuiPipelineResult);`, `procedure SelectField(AField: TFluxMapField; ASpeciesIdx: Integer = 0);`, `procedure ExportMapCsv(const APath: string);`, `procedure ExportMapPng(const APath: string);`, `property HeatmapBitmap: TBitmap;`, `property LinecutBitmap: TBitmap;`)
  - `TframeSheathView = class(TFrame)` (`procedure BindPipelineResult(const APipe: TPvdGuiPipelineResult);`, `procedure BindReactiveSweep(const ASweep: TPvdGuiReactiveSweepResult);`, `property OnRequestReactiveSweep: TProc<Boolean, Double, Integer>;`, `property OnRequestExportLammps: TProc<Integer, Integer, string>;`, `property WarningBannerVisible: Boolean;`, `property WarningBannerText: string;`)
  - `TframeFitView = class(TFrame)` (`procedure LoadFromProject(const AProject: TPvdProject);`, `procedure SaveToProject(var AProject: TPvdProject);`, `procedure AppendFitProgress(const AInfo: TLfpsoProgressInfo);`, `procedure BindFitResult(const ARes: TFitChamberResult);`, `procedure BindBladeRampResult(const ARes: TBladeRampOptimizeResult);`, `procedure BindSetpointsResult(const ARes: TProcessSetpointsOptimizeResult);`, `function BuildBladeRampInput: TBladeRampOptimizeInput;`, `function BuildSetpointControls: TArray<TSetpointControlBound>;`, `function BuildSetpointTargets: TProcessSetpointTargets;`, `property OnRequestRunFit: TNotifyEvent;`, `property OnRequestRunBladeOpt: TNotifyEvent;`, `property OnRequestRunSetpointsOpt: TNotifyEvent;`, `property OnApplyProjectUpdate: TProc<TPvdProject>;`)

- [ ] **Step 1: Write failing `tests\Test.GuiFrames.pas` and register frames in `tests\PVDCalcTests.dpr` / `.dproj`**

Write 4 tests in `tests\Test.GuiFrames.pas`:
1. `TestChamber3DFrameBindsAndExportsPng`: creates `TframeChamber3D.Create(nil)`, binds `CreateDefaultAdsC310Project`, tests `SetViewAngles(35, 25, False)` and `(0, 0, True)`, verifies `grdGeomSummary` lists source `DC_B_Si_4in`, **substrate** `20 × 36 mm`, and blade `0.3 mm`, and exports PNG.
2. `TestFluxMapFrameSwitchesFieldsAndExportsCsvPng`: runs `RunGuiForwardPipeline` (`15000` particles), binds `TframeFluxMap`, cycles `fmfThicknessA`, `fmfBladeRampA`, `fmfDepEnergyEv`, `fmfPeeningPStar`, and `fmfSpeciesFlux`, verifies `grdFluxStats` populates thickness in **Å** (`> 0`) and species rows, and verifies exported CSV (`GridNy` lines × `GridNx` comma-separated values) and PNG.
3. `TestSheathViewDisplaysInsulatingAndPositiveBiasDiagnostics`: creates `TframeSheathView.Create(nil)` and feeds three solved `TPvdGuiPipelineResult` states:
   - State A: `IsInsulating = True`, `BiasMode = bmDC`, `BiasV = -120` -> asserts `WarningBannerVisible = True` and `ContainsText(WarningBannerText, 'insulating')` + `ContainsText(WarningBannerText, 'floating')`.
   - State B: `IsInsulating = False`, `BiasMode = bmDC`, `BiasV = +45`, `HolderAreaMm2 = 500`, `WallAreaMm2 = 400000` ($A_{\text{holder}}/A_{\text{wall}} < \mu_c$) -> asserts `WarningBannerVisible = True` and `ContainsText(WarningBannerText, 'electron_sheath_active')`.
   - State C: `IsInsulating = False`, `BiasMode = bmDC`, `BiasV = +45`, `HolderAreaMm2 = 15000`, `WallAreaMm2 = 400000` ($A_{\text{holder}}/A_{\text{wall}} \ge \mu_c$) -> asserts `WarningBannerVisible = True` and `ContainsText(WarningBannerText, 'global_anode_lock')`.
   Also binds a `TPvdGuiReactiveSweepResult` and verifies the reactive bitmap renders.
4. `TestFitViewRoundTripsBoundsProgressAndApplyCallbacks`: creates `TframeFitView.Create(nil)`, loads a project with `2` calibration datasets and `3` enabled `TFitParamBound` entries, edits `Lfpso.Population` and `BladeRamp` target parameters in the DFM controls, calls `SaveToProject`, feeds `3` `TLfpsoProgressInfo` points + `BindFitResult` + `BindBladeRampResult`, and clicks `Apply` verifying `OnApplyProjectUpdate` receives the calibrated `TPvdProject`.

- [ ] **Step 2: Run `Test.GuiFrames` to verify it fails**

Run: `cmd /c "D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.GuiFrames"`
Expected: FAIL (missing `frame_*` units).

- [ ] **Step 3: Implement all four `.pas` + text `.dfm` frame pairs in `src\gui\`**

Follow every `delphi-development` VCL/DFM rule:
- Declare every control in the text `.dfm` (`object frameChamber3D: TframeChamber3D ... end`). Zero runtime `TControl.Create`.
- Set `AlignWithMargins = True` on every aligned control; set `BorderOuter = fsFlatRounded` on every `TRzPanel`, `TRzGroupBox`, `TRzSplitter`; set `Transparent = True` on every `TRzPanel`, `TRzGroupBox`, `TRzLabel`, `TRzCheckBox`, `TRzRadioButton` (and omit `Transparent` on `TRzPageControl`, `TRzTabSheet`, `TRzSplitter`, `TRzEdit`, `TRzComboBox`, `TRzButton`).
- Use `TPaintBox` (`OnPaint` blitting cached `TBitmap` produced by `PVDCalc.PlotRenderer`, regenerated on `OnResize` or data change, freed in `Destroy` before `inherited Destroy`).
- Use `substrate` / `specimen` and canonical unit captions (**Å**, `mm`, `eV`, `V`, `sccm`, `W/cm²`).

- [ ] **Step 4: Run `Test.GuiFrames` and verify `0` leaks**

Run: `cmd /c "D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.GuiFrames"`
Expected: `Test.GuiFrames` passes `4/4` with `0` leaks and `0` compiler warnings.

- [ ] **Step 5: Commit Task 2**

```powershell
git -C "D:\DelphiProjects\PVDCalc" add src/gui/frame_Chamber3D.pas src/gui/frame_Chamber3D.dfm src/gui/frame_FluxMap.pas src/gui/frame_FluxMap.dfm src/gui/frame_SheathView.pas src/gui/frame_SheathView.dfm src/gui/frame_FitView.pas src/gui/frame_FitView.dfm tests/Test.GuiFrames.pas tests/PVDCalcTests.dpr tests/PVDCalcTests.dproj
git -C "D:\DelphiProjects\PVDCalc" commit -m "feat(gui): implement Chamber3D, FluxMap, SheathView, and FitView VCL frames"
```

---

### Task 3: Application Artwork, Embedded `TImageCollection` Icons, Main Window (`frm_Main`) & `PVDCalc.dproj` / `PVDCalc.groupproj`

**Files:**
- Create: `Artwork\generate_icons.py`, `Artwork\AppIcon.png`, `Artwork\Windows\AppIcon.ico`, `Artwork\Windows\Uwp_44.png`, `Artwork\Windows\Uwp_150.png`, `Help\images\logo.png`, `Help\icons\*.svg`
- Create: `src\gui\frm_Main.pas`, `src\gui\frm_Main.dfm`
- Create: `PVDCalc.dpr`, `PVDCalc.dproj`, `PVDCalc.groupproj`, `run_gui.bat`
- Create: `tests\Test.GuiMainForm.pas`
- Modify: `tests\PVDCalcTests.dpr`, `tests\PVDCalcTests.dproj`

**Interfaces:**
- Consumes: `PVDCalc.GuiWorker`, `PVDCalc.PlotRenderer`, `frame_Chamber3D`, `frame_FluxMap`, `frame_SheathView`, `frame_FitView`, core `PVDCalc.*` units
- Produces:
  - `TfrmMain = class(TForm)` in `src\gui\frm_Main.pas`:
    - `procedure LoadProjectToUI(const AProject: TPvdProject);`
    - `function BuildProjectFromUI: TPvdProject;`
    - `procedure OpenProjectFile(const AFilePath: string);`
    - `procedure SaveProjectFile(const AFilePath: string);`
    - `procedure StartForwardCalc;`
    - `procedure StartReactiveSweep(AGasIsN2: Boolean; AMaxFlowSccm: Double; ASteps: Integer);`
    - `procedure StartFitChamber;`
    - `procedure StartOptimizeBladeRamp;`
    - `procedure StartOptimizeSetpoints;`
    - `procedure StartExportLammps(AProbeIdx, ANumImpacts: Integer; const AOutDir: string);`
    - `procedure CancelAndJoinWorker;`
    - `function IsWorkerBusy: Boolean;`
    - `class function ResolveHelpIndexPath: string; static;`
    - `property CurrentProjectPath: string read FCurrentProjectPath;`
    - `property LastPipelineResult: TPvdGuiPipelineResult read FLastPipeline;`
  - `out\bin\PVDCalc.exe` (`PVDCalc.dpr` / `PVDCalc.dproj`):
    - Supports `PVDCalc.exe` (loads `default_ads_c310.pvdx`), `PVDCalc.exe "<path.pvdx>"` (loads specified `.pvdx`), and `PVDCalc.exe --headless-smoke ["<path.pvdx>"]` (creates `TfrmMain`, validates UI round-trip + synchronous mini forward solve across all 4 frames, frees cleanly, and exits `0` without entering `Application.Run` modal loop).

- [ ] **Step 1: Create and run `Artwork\generate_icons.py` to generate `.ico`, UWP PNGs, `Help\icons\*.svg`, and `32×32` PNG hex helper**

Create `Artwork\generate_icons.py` (modeled on `D:\APS\TriboContact\Artwork\generate_icon.py` and `delphi-development/icon-creation.md` Variant A2 + SVG Help icons):
- Generates multi-resolution `Artwork\Windows\AppIcon.ico` (`16, 20, 24, 32, 40, 48, 64, 256` px depicting a dark-navy `#0E2A4A` chamber plate, glowing cyan magnetron racetrack, sputter plume, linear blade edge, and `0.5 mm` glass **substrate**), `Artwork\AppIcon.png`, `Artwork\Windows\Uwp_44.png`, `Artwork\Windows\Uwp_150.png`, and `Help\images\logo.png`.
- Generates `14` crisp `40×40` SVG icons in `Help\icons\` (`new_preset.svg`, `open_project.svg`, `save_project.svg`, `save_as.svg`, `run_calc.svg`, `reactive_sweep.svg`, `run_fit.svg`, `optimize.svg`, `cancel.svg`, `export_lammps.svg`, `materials_db.svg`, `gpu_device.svg`, `help_manual.svg`, `about.svg`) using `viewBox="0 0 40 40"`, `#19375F` navy frame, `#2D64AA` blue, `#3CB4DC` teal accent, and `feDropShadow`.
- Renders matching `14` `32×32` 4×-supersampled alpha PNGs and exposes `--emit-dfm-snippet` (or patches `icMain: TImageCollection` + `vilToolbar: TVirtualImageList` + `vilMenu: TVirtualImageList` idempotently into `src\gui\frm_Main.dfm`).

- [ ] **Step 2: Write failing `tests\Test.GuiMainForm.pas`**

Write 4 tests in `tests\Test.GuiMainForm.pas`:
1. `TestMainFormDfmInstantiationIconsAndPresetLoad`: instantiates `TfrmMain.Create(nil)`, asserts `icMain.Count = 14`, `vilToolbar.Count = 14`, `vilMenu.Count = 14`, and default `ADS C310 4-inch SiO2 LVF Preset` is bound into controls and `fraChamber3D`.
2. `TestMainFormMultiSourceAndCalibrationProjectRoundTrip`: builds a 2-source (`Si` + `B4C`, tilted confocal `TiltThetaRad = 0.3490658503988659`, `TiltPhiRad = 1.0471975511965976`, `NegIonYieldOverride = -1`) project with `2` `MdProbes`, `2` `CalibrationDatasets`, `4` `FitBounds`, and a `3`-point `BladeTrajectory`; calls `LoadProjectToUI` then `BuildProjectFromUI`; asserts every field, angle (`< 1e-9 rad`), secondary source, probe, calibration dataset, fit bound, and blade trajectory round-trips losslessly, and selecting source `1` in the source selector edits source `1` without clobbering source `0`.
3. `TestMainFormBladeRotateInterlockValidation` & `TestMainFormAsyncRunAndCloseDuringFitNoLeaks`:
   - Verifies toggling `BladeEnabled = True` automatically locks/switches `Motion` to `smStatic` (and `ValidateProject(F.BuildProjectFromUI, Errors)` passes, while forcing both via project JSON surfaces a clear validation error).
   - Starts `F.StartForwardCalc` (`15000` particles), pumps `CheckSynchronize` until `!F.IsWorkerBusy`, asserts `F.LastPipelineResult.MeanThicknessA > 0` and all 4 frames (`fraChamber3D`, `fraFluxMap`, `fraSheathView`, `fraFitView`) are populated; then starts `F.StartFitChamber` (`MaxIterations := 60`) and immediately frees `F` mid-flight to prove `FormDestroy -> CancelAndJoinWorker` joins cleanly with `0` memory leaks.
4. `TestVclDfmAndLayerBoundaryCompliance`: scans every `.pas` and `.dfm` file under `D:\DelphiProjects\PVDCalc\src\`:
   - Asserts `src\core\`, `src\cli\`, and `src\mcp\` contain `0` occurrences of `Vcl.` or `Rz` unit imports.
   - Asserts `src\gui\*.dfm` and `*.pas` contain `0` `TImageList` declarations and `0` runtime VCL control instantiations (`TRzPanel.Create`, `TPanel.Create`, `TButton.Create`, `TEdit.Create`, `TLabel.Create`, `TPaintBox.Create`, `TStringGrid.Create`).
   - Parses every object block in `src\gui\*.dfm` to assert: (a) every block setting `Align =` also sets `AlignWithMargins = True`, (b) every `TRzPanel`/`TRzGroupBox`/`TRzToolbar`/`TRzStatusBar`/`TRzSplitter` sets `BorderOuter = fsFlatRounded`, (c) every `TRzPanel`/`TRzGroupBox`/`TRzLabel`/`TRzCheckBox`/`TRzRadioButton` sets `Transparent = True`, and (d) no control without `Transparent` (`TRzStatusBar`, `TRzSplitter`, `TRzPageControl`, `TRzTabSheet`, `TRzEdit`, `TRzComboBox`, `TRzMemo`, `TRzButton`) sets `Transparent`.

- [ ] **Step 3: Run `Test.GuiMainForm` to verify it fails**

Run: `cmd /c "D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.GuiMainForm"`
Expected: FAIL (`frm_Main` not found).

- [ ] **Step 4: Implement `src\gui\frm_Main.pas`, `src\gui\frm_Main.dfm`, `PVDCalc.dpr`, `PVDCalc.dproj`, `PVDCalc.groupproj`, and `run_gui.bat`**

- Build `frm_Main.dfm` (text DFM, `inline fraChamber3D: TframeChamber3D`, `inline fraFluxMap: TframeFluxMap`, `inline fraSheathView: TframeSheathView`, `inline fraFitView: TframeFitView`, `icMain: TImageCollection` populated via `Artwork\generate_icons.py`, `vilToolbar`/`vilMenu: TVirtualImageList`, `TActionList`, `TMainMenu` with `F1` bound to `actHelpManual`, left-side multi-tab `.pvdx` inspector `pgcInspector: TRzPageControl` (`Chamber`, `Sources`, `Gas & Reactive`, `Substrate & Plasma`, `Probes & Solver`), right-side `pgcViews: TRzPageControl`, and bottom `stsBar: TRzStatusBar` showing live `TGpuTransportEvaluator.Available` adapter status).
- Implement `PVDCalc.dpr` (`{$IFDEF DEBUG} ReportMemoryLeaksOnShutdown := True; {$ENDIF}`, `TStyleManager.TrySetStyle('Windows10')`, `--headless-smoke` path, optional startup `.pvdx` argument), `PVDCalc.dproj` (`FrameworkType=VCL`, `AppType=Application`, `DCC_DcuOutput=out\dcu_gui`, `DCC_ExeOutput=out\bin`, `PerMonitorV2`, `Icon_MainIcon=Artwork\Windows\AppIcon.ico`, `Custom_Styles=Windows10|VCLSTYLE|$(BDSCOMMONDIR)\Styles\Windows10.vsf`, `VerInfo_*` `1.0.0.0`), `PVDCalc.groupproj` (`PVDCalc;PVDCalcCLI;PVDCalcMCP;PVDCalcTests`), and `run_gui.bat`.

- [ ] **Step 5: Build `PVDCalc.dproj` (`Debug` + `Release` Win64) and run `Test.GuiMainForm`**

Run:
```powershell
cmd /c "call ""C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\rsvars.bat"" && msbuild ""D:\DelphiProjects\PVDCalc\PVDCalc.dproj"" /t:Build /p:Config=Debug /p:Platform=Win64 /nologo /v:minimal && msbuild ""D:\DelphiProjects\PVDCalc\PVDCalc.dproj"" /t:Build /p:Config=Release /p:Platform=Win64 /nologo /v:minimal"
cmd /c "D:\DelphiProjects\PVDCalc\out\bin\PVDCalc.exe --headless-smoke"
cmd /c "D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.GuiMainForm"
```
Expected: Both Debug and Release `PVDCalc.dproj` compile with `0` warnings; `PVDCalc.exe --headless-smoke` exits `0`; `Test.GuiMainForm` passes `4/4` with `0` leaks.

- [ ] **Step 6: Commit Task 3**

```powershell
git -C "D:\DelphiProjects\PVDCalc" add Artwork/ Help/images/logo.png Help/icons/ src/gui/frm_Main.pas src/gui/frm_Main.dfm PVDCalc.dpr PVDCalc.dproj PVDCalc.groupproj run_gui.bat tests/Test.GuiMainForm.pas tests/PVDCalcTests.dpr tests/PVDCalcTests.dproj
git -C "D:\DelphiProjects\PVDCalc" commit -m "feat(gui): add PVDCalc Win64 VCL main workbench, embedded icons, and project group"
```

---

### Task 4: VCL-Free `PVDCalcCLI.exe gui` Subcommand, Offline HTML Manual (`Help\`) & `build.cmd` Staging

**Files:**
- Modify: `src\cli\PVDCalc.CliRunner.pas`
- Create: `Help\css\style.css`, `Help\index.html`, `Help\getting-started.html`, `Help\physics-reactive-target.html`, `Help\physics-transport-blade.html`, `Help\physics-bipolar-sheath.html`, `Help\calibration-and-lammps.html`, `Help\verification-and-references.html`
- Modify: `build.cmd`, `tests\run_tests.cmd`
- Create: `tests\Test.GuiCliHelp.pas`
- Modify: `tests\PVDCalcTests.dpr`, `tests\PVDCalcTests.dproj`

**Interfaces:**
- Consumes: `PVDCalc.CliRunner`, `PVDCalc.ProjectIO`, `TfrmMain.ResolveHelpIndexPath`, `Artwork`-generated `Help\icons\*.svg` and `Help\images\logo.png`
- Produces:
  - `PVDCalcCLI gui [<project.pvdx>] [--dry-run]`:
    - 100% VCL-free (`Winapi.Windows.CreateProcessW` in `PVDCalc.CliRunner.pas`).
    - Locates `PVDCalc.exe` next to `ParamStr(0)` (fallback `..\..\out\bin\PVDCalc.exe`); returns exit `1` if missing.
    - If `<project.pvdx>` is supplied: returns exit `1` if file does not exist, or runs `LoadProjectFromFile` + `ValidateProject` returning exit `2` with validation errors if invalid.
    - With `--dry-run`: writes `{"status":"ok","gui_exe":"...","project":"...","launched":false}` to `AOutStream` and returns `0` without spawning a window.
    - Without `--dry-run`: spawns `PVDCalc.exe` (with quoted full `<project.pvdx>` path if given) via `CreateProcessW`, closes handles immediately, writes `{"status":"ok","gui_exe":"...","project":"...","launched":true}`, and returns `0`.
  - Staged `out\bin\Help\index.html` (+ 6 sibling chapters, `css\style.css`, `images\logo.png`, `icons\*.svg`) copied by `build.cmd` and `tests\run_tests.cmd`.

- [ ] **Step 1: Write failing `tests\Test.GuiCliHelp.pas`**

Write 4 tests in `tests\Test.GuiCliHelp.pas`:
1. `TestCliGuiDryRunAndValidationErrors`: calls `RunCli(['gui', '--dry-run'], ...)` asserting exit `0` and JSON `"launched":false`; calls `RunCli(['gui', DefaultPvdxPath, '--dry-run'], ...)` asserting exit `0` and `"project"` populated; calls `RunCli(['gui', MissingPath, '--dry-run'], ...)` asserting exit `1`; writes an invalid `.pvdx` (`"chamber_radius_mm": -5`) and calls `RunCli(['gui', InvalidPvdxPath, '--dry-run'], ...)` asserting exit `2`; calls `RunCli(['--help'], ...)` asserting usage mentions `PVDCalcCLI gui`.
2. `TestHeadlessGuiExeProcessSmoke`: launches `out\bin\PVDCalc.exe --headless-smoke "<default_ads_c310.pvdx>"` via `CreateProcessW` with `30 s` timeout and asserts exit code `0`.
3. `TestHelpManualFilesRelativeLinksAndSvgIcons` (part of `TestHelpAssetsCliGuiAndHeadlessExeSmoke`): calls `TfrmMain.ResolveHelpIndexPath`, asserts non-empty and `TFile.Exists`, verifies all `7` HTML pages + `css\style.css` + `images\logo.png` + `14` `icons\*.svg` exist in `out\bin\Help\`, parses every `href="..."` and `src="..."` across all `7` HTML files to verify every relative target exists on disk and zero external `http://`/`https://` `<script>` or `<link>` CDN tags exist (100% offline).
4. `TestHelpDomainTerminologyHygiene`: scans all `7` HTML files and `css\style.css` to assert `0` occurrences of the banned specimen synonym (case-insensitive `c`+`oupon`), presence of `substrate` and `specimen`, and canonical **Å** (`&Aring;` or `Å`) thickness notation.

- [ ] **Step 2: Run `Test.GuiCliHelp` to verify it fails**

Run: `cmd /c "D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.GuiCliHelp"`
Expected: FAIL (`Unknown command: gui` and missing `Help\*.html`).

- [ ] **Step 3: Implement `CmdGui` in `src\cli\PVDCalc.CliRunner.pas`, author `Help\`, and update `build.cmd` + `tests\run_tests.cmd`**

- In `src\cli\PVDCalc.CliRunner.pas`: add `Winapi.Windows` to `implementation` `uses` (zero `Vcl.*` units!), implement `CmdGui`, wire `'gui'` into `RunCli`, and add `PVDCalcCLI gui [<project.pvdx>]` to `WriteUsage`.
- Author `Help\css\style.css` and all `7` HTML chapters (`index.html`, `getting-started.html`, `physics-reactive-target.html`, `physics-transport-blade.html`, `physics-bipolar-sheath.html`, `calibration-and-lammps.html`, `verification-and-references.html`) modeled on `D:\APS\TriboContact\Help\` with inline `<img class="icon" src="icons/...">` SVG icons, clean HTML math equations, ADS `L3_36` telemetry notes, `0.5 mm` glass **substrate** sheath explanations, **LAMMPS**/`LEdit` dual-header format docs, and `V1`–`V8` benchmark tables.
- Update `build.cmd`: delete stale `PVDCalc.res`, `PVDCalcCLI.res`, `PVDCalcMCP.res` (`2>nul`), build `Debug` and `Release` Win64 (`msbuild /t:Build /p:Platform=Win64`) for `PVDCalc.dproj`, `PVDCalcCLI.dproj`, and `PVDCalcMCP.dproj`, build `Debug` Win64 `tests\PVDCalcTests.dproj`, and `xcopy` both `data\` -> `out\bin\data\` and `Help\` -> `out\bin\Help\`.
- Update `tests\run_tests.cmd`: build `Release` Win64 `PVDCalc.dproj`, `PVDCalcCLI.dproj`, and `PVDCalcMCP.dproj` before `Debug` Win64 `PVDCalcTests.dproj`, and `xcopy` both `data\` -> `out\bin\data\` and `Help\` -> `out\bin\Help\`.

- [ ] **Step 4: Run `build.cmd` and `Test.GuiCliHelp`**

Run:
```powershell
cmd /c "D:\DelphiProjects\PVDCalc\build.cmd"
cmd /c "D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.GuiCliHelp"
```
Expected: `build.cmd` exits `0` (`0` project compiler warnings); `Test.GuiCliHelp` passes `4/4` with `0` leaks.

- [ ] **Step 5: Commit Task 4**

```powershell
git -C "D:\DelphiProjects\PVDCalc" add src/cli/PVDCalc.CliRunner.pas Help/ build.cmd tests/run_tests.cmd tests/Test.GuiCliHelp.pas tests/PVDCalcTests.dpr tests/PVDCalcTests.dproj
git -C "D:\DelphiProjects\PVDCalc" commit -m "feat(help,cli): add offline HTML manual, CLI gui launcher, and build staging"
```

---

### Task 5: Inno Setup 6 Installer (`installer\PVDCalcSetup.iss`), Silent-Install Verification & `README.md`

**Files:**
- Create: `installer\PVDCalcSetup.iss`
- Create: `installer\build-installer.ps1`
- Create: `installer\build-installer.bat`
- Modify: `README.md`

**Interfaces:**
- Consumes: Release Win64 `out\bin\PVDCalc.exe`, `out\bin\PVDCalcCLI.exe`, `out\bin\PVDCalcMCP.exe`, `data\materials.json`, `data\default_ads_c310.pvdx`, `Help\*`, `Artwork\Windows\AppIcon.ico`, `LICENSE`, `README.md`, Inno Setup 6 `ISCC.exe`
- Produces:
  - `dist\PVDCalc-Setup-1.0.0.exe` (gitignored under `dist/`, verified via silent install into a temporary directory).

- [ ] **Step 1: Author `installer\PVDCalcSetup.iss`, `installer\build-installer.ps1`, `installer\build-installer.bat`, and update `README.md`**

- `installer\PVDCalcSetup.iss` (modeled on `D:\APS\TriboContact\installer\tribocontact.iss`):
  - `AppId={{8D4F2C91-5A3E-47B8-9C14-6E2B7A0D3F52}`, `AppName=PVDCalc`, `AppVersion={#AppVersion}` (default `1.0.0`), `AppPublisher=Oleksiy Penkov / APS Technology`, `AppPublisherURL=https://github.com/OleksiyPenkov/PVDCalc`, `DefaultDirName={autopf}\PVDCalc`, `PrivilegesRequired=lowest`, `PrivilegesRequiredOverridesAllowed=dialog`, `ArchitecturesAllowed=x64compatible`, `ArchitecturesInstallIn64BitMode=x64compatible`, `Compression=lzma2/max`, `SolidCompression=yes`, `WizardStyle=modern`, `LicenseFile={#RepoDir}\LICENSE`, `SetupIconFile={#RepoDir}\Artwork\Windows\AppIcon.ico`, `OutputBaseFilename=PVDCalc-Setup-{#AppVersion}`.
  - `[Tasks]`: unchecked `desktopicon` and unchecked `pvdxassoc` (`Associate .pvdx project files with PVDCalc`, writing `HKCU\Software\Classes\.pvdx` and `HKCU\Software\Classes\PVDCalc.Project` only when selected so silent/non-elevated installs stay side-effect-free).
  - `[Files]`: `PVDCalc.exe`, `PVDCalcCLI.exe`, `PVDCalcMCP.exe`, `LICENSE`, `README.md`, `data\materials.json`, `data\default_ads_c310.pvdx`, and `Help\*` (`recursesubdirs createallsubdirs`).
  - `[Icons]`: Start Menu links for `PVDCalc`, `PVDCalc User Manual` (`{app}\Help\index.html`), and `Uninstall PVDCalc`, plus optional Desktop shortcut.
  - `[Run]`: `PVDCalc.exe` (`nowait postinstall skipifsilent`).
- `installer\build-installer.ps1`: builds fresh Win64 `Release` `PVDCalc.dproj`, `PVDCalcCLI.dproj`, and `PVDCalcMCP.dproj` via `rsvars.bat` + `msbuild /t:Build /p:Config=Release /p:Platform=Win64` (unless `-SkipBuild`), stages all files into `dist\installer-stage\`, auto-locates `ISCC.exe` (`PATH`, `ProgramFiles(x86)`, `ProgramFiles`, `$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe`, and `HKLM`/`HKCU` Uninstall registry), compiles `PVDCalcSetup.iss`, and asserts `dist\PVDCalc-Setup-$AppVersion.exe` exists.
- `installer\build-installer.bat`: invokes `pwsh -NoProfile -ExecutionPolicy Bypass -File "%~dp0build-installer.ps1" %*`.
- `README.md`: update Capabilities, Building from Source (`build.cmd`, `run_gui.bat`, `installer\build-installer.bat`), Desktop GUI overview (`Chamber 3D`, `Flux & Blade Ramp Map`, `Bipolar Sheath & Reactive`, `LFPSO Fit & Optimization`, `F1` HTML Manual), CLI `gui` usage, and mark all 4 Roadmap plans Complete.

- [ ] **Step 2: Build the installer and run end-to-end silent-install smoke verification**

Run:
```powershell
pwsh -NoProfile -File "D:\DelphiProjects\PVDCalc\installer\build-installer.ps1"
$tmpInst = Join-Path $env:TEMP ("pvdcalc_inst_smoke_" + [guid]::NewGuid().ToString("N"))
try {
  $p = Start-Process -FilePath "D:\DelphiProjects\PVDCalc\dist\PVDCalc-Setup-1.0.0.exe" -ArgumentList "/VERYSILENT","/SUPPRESSMSGBOXES","/NORESTART","/SP-","/DIR=`"$tmpInst`"" -Wait -PassThru
  if ($p.ExitCode -ne 0) { throw "Silent install failed: $($p.ExitCode)" }
  foreach ($rel in @('PVDCalc.exe','PVDCalcCLI.exe','PVDCalcMCP.exe','LICENSE','README.md','data\materials.json','data\default_ads_c310.pvdx','Help\index.html')) {
    if (-not (Test-Path (Join-Path $tmpInst $rel))) { throw "Missing installed file: $rel" }
  }
  & (Join-Path $tmpInst 'PVDCalc.exe') --headless-smoke (Join-Path $tmpInst 'data\default_ads_c310.pvdx')
  if ($LASTEXITCODE -ne 0) { throw "Installed PVDCalc.exe --headless-smoke failed: $LASTEXITCODE" }
  & (Join-Path $tmpInst 'PVDCalcCLI.exe') validate (Join-Path $tmpInst 'data\default_ads_c310.pvdx')
  if ($LASTEXITCODE -ne 0) { throw "Installed PVDCalcCLI.exe validate failed: $LASTEXITCODE" }
  & "D:\DelphiProjects\PVDCalc\smoke\session.ps1" -ServerExe (Join-Path $tmpInst 'PVDCalcMCP.exe')
  if ($LASTEXITCODE -ne 0) { throw "Installed PVDCalcMCP.exe smoke failed: $LASTEXITCODE" }
} finally {
  if (Test-Path $tmpInst) { Remove-Item $tmpInst -Recurse -Force }
}
```
Expected: `dist\PVDCalc-Setup-1.0.0.exe` builds cleanly, installs silently to `$tmpInst`, and all three installed executables (`PVDCalc.exe`, `PVDCalcCLI.exe`, `PVDCalcMCP.exe`) pass their live smoke checks from the installed directory! (Note: if `smoke\session.ps1` uses `-ExePath` or positional server path, check its `param(...)` block and pass the matching parameter name.)

- [ ] **Step 3: Run full `build.cmd`, fast + full `tests\run_tests.cmd`, and `smoke\session.ps1`**

Run:
```powershell
cmd /c "D:\DelphiProjects\PVDCalc\build.cmd"
pwsh -NoProfile -File "D:\DelphiProjects\PVDCalc\smoke\session.ps1"
cmd /c "D:\DelphiProjects\PVDCalc\tests\run_tests.cmd"
```
Expected: `build.cmd` exits `0` with `0` warnings; `smoke\session.ps1` prints `PASS - every check succeeded.`; full `tests\run_tests.cmd` passes `91/91` (`75` Plan 1–3 + `16` Plan 4 tests across `V1`–`V8` and GUI/CLI/Help) with `0` failures and `0` memory leaks.

- [ ] **Step 4: Commit Task 5**

```powershell
git -C "D:\DelphiProjects\PVDCalc" add installer/PVDCalcSetup.iss installer/build-installer.ps1 installer/build-installer.bat README.md
git -C "D:\DelphiProjects\PVDCalc" commit -m "feat(installer,docs): add Inno Setup 6 installer and finalize v1.0 documentation"
```

---

## Final Whole-Branch Review & Merge Gate

- [ ] **Step 1: Dispatch independent `pro` whole-branch code review (`superpowers:requesting-code-review`)** across `master..plan4-vcl-gui` verifying `Spec §2.3`, `§3.1–3.3`, `§5.1`, `§5.4`, `§5.5.4`, strict comment policy, VCL/DFM rules, and `0` leaks.
- [ ] **Step 2: Address any review findings, re-verify `build.cmd` + `smoke\session.ps1` + `tests\run_tests.cmd`, and report ready for fast-forward merge to `master` (never `git push` without explicit PI authorization).**
