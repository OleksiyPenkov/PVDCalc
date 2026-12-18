# PVDCalc Plan 3: Stdio JSON-RPC 2.0 MCP Server (`PVDCalcMCP.exe`) & Benchmark `V8` Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the 100% VCL-free and `OmniThreadLibrary`-free Win64 stdio JSON-RPC 2.0 MCP server `PVDCalcMCP.exe` (`PVDCalc.McpServer.pas`, `PVDCalc.McpJobs.pas`, `PVDCalc.McpTools.pas` exposing all `13` tools + bounded FIFO async job worker with cooperative LFPSO cancellation), integrate `PVDCalcMCP.dproj` into `build.cmd`, and pass DUnitX + PowerShell stdio smoke Benchmark `V8`.

**Architecture:** Three VCL-free Object Pascal units in `src\mcp\` wrap the Plan 1 and Plan 2 core physics, LFPSO calibration, process optimization, D3D11 GPU transport, and **LAMMPS**/`LEdit` export units without external packages. `PVDCalc.McpServer.pas` owns JSON-RPC 2.0 line framing, `--workdir` + `--allow-read` path sandboxing, append-only `log\calls.jsonl` journaling, tool schema registration, and `TMcpSession`; `PVDCalc.McpJobs.pas` runs one background `TThread` FIFO worker (`MAX_QUEUED_JOBS = 16`) synchronized via `TCriticalSection`, `TEvent`, and atomic `CancelFlagPtr: PInteger`; `PVDCalc.McpTools.pas` registers all `13` tools.

**Tech Stack:** Embarcadero Delphi 13 (`Studio\37.0`, `dcc64.exe`, `Win64`, `FrameworkType=None`), RTL `System.JSON` / `System.SyncObjs` / `System.Hash` / `System.IOUtils` / `System.Diagnostics`, Windows SDK `Winapi.Windows` (`CreateFile` / `MoveFileEx` / anonymous pipes) and `Winapi.D3D11`, PowerShell (`pwsh`) stdio JSON-RPC smoke harness, DUnitX console runner (`ReportMemoryLeaksOnShutdown := True`).

**Spec:** [`D:\DelphiProjects\PVDCalc\docs\superpowers\specs\2026-12-18-pvdcalc-design.md`](file:///D:/DelphiProjects/PVDCalc/docs/superpowers/specs/2026-12-18-pvdcalc-design.md)

**Risk Classification (`calibrating-rigor-to-risk`):** `Risk: C S X R` -> **Full Tier** (public JSON-RPC 2.0 MCP wire contract & `13`-tool schemas `C`, filesystem path sandboxing `--workdir` / `--allow-read` / `inbox\` `S`, cross-process stdio + D3D11 GPU + **LAMMPS** boundary `X`, concurrent worker thread & cooperative cancellation runtime path `R`; requires TDD, runtime verification, and mandatory independent code review).

---

## 4-Plan Subsystem Roadmap

`PVDCalc` splits into four independently buildable and DUnitX-verified plans:

1. **Plan 1 (Done, merged on `master` at `89c2658`):** Core multi-species physics (`Ar + O2 + N2`), `.pvdx` IO, **LAMMPS**/`LEdit` exporter, `PVDCalcCLI.exe`, and benchmarks `V1`–`V6`.
2. **Plan 2 (Done, merged on `master` at `2dd54c4`):** `.pvdx` calibration/fit schema extensions, ADS/`Profilm 3D`/v3 `.xrcx` importers, optional D3D11 HLSL compute shader (`PVDCalc.GpuTransport.pas`), LFPSO `fit_chamber` + dual-mode `optimize_process`, CLI `fit`/`optimize`/`calc --gpu`, and benchmark `V7` (`61/61` tests passing, `0` leaks).
3. **Plan 3 (This Document):** Stdio JSON-RPC 2.0 MCP server (`PVDCalcMCP.exe`, all `13` tools + async job queue + `--workdir`/`--allow-read` sandbox + `smoke\session.ps1`) and benchmark `V8`.
4. **Plan 4:** Native Win64 VCL Desktop GUI (`PVDCalc.exe`), offline HTML Help, and Inno Setup 6 installer.

---

## Global Constraints

- Target **Embarcadero Delphi 13** (`C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\rsvars.bat`), **Win64** (`msbuild /t:Build /p:Platform=Win64`; never `/t:Make`). Run commands through PowerShell (`pwsh`) or `cmd /c` (never bare `bash`).
- Keep `src\core\`, `src\cli\`, and `src\mcp\` 100% free of `Vcl.*` units, `FastMM5` external DCU requirements, `OmniThreadLibrary`, and non-Delphi runtimes. Use Delphi 13 RTL `TThread`, `TCriticalSection`, `TEvent`, and `TInterlocked`.
- Internal canonical units: lengths `mm`, thicknesses and rates **Å** (`1 nm = 10 Å`), energies and $k_B T_e$ `eV`, potentials `V`, currents `A`, gas density `mm^-3`, angles `rad`.
- Use **`substrate`** (bare base plate/wafer/slide) and **`specimen`** (coated sample) across all code, docs, schemas, tests, and JSON payloads.
- Run X-ray mirror validation cases (`W/B4C`, `Ru/C`, `W/Si`, `Cu/Ru`) on **glass substrates** using **`DC_B` only**; keep `pskEvaporator` rejected with structured error code `source_kind_not_implemented` in v1.
- Enforce strict path sandboxing in `PVDCalcMCP.exe`: `--workdir <abs_dir>` is mandatory; all writes stay strictly inside `--workdir` and never touch `inbox\` (`inbox_readonly`); reads accept paths under `--workdir` or under explicit operator-configured `--allow-read <abs_dir>` roots (such as `D:\ResearchProjects`), rejecting `..`, UNC, and unauthorized drive paths with `path_outside_workdir` across both top-level tool arguments and nested `.pvdx` file paths (`b_field_csv_path`, `calibration_datasets[*]`, `target_csv`).
- Never touch `System.RandSeed` (`Randomize` / `Random`) when generating job IDs or default seeds; derive job hex suffixes and default seeds from `TGUID.NewGuid` and run physics/LFPSO through `TXoshiro256`.
- Pair every object `Create` with `try / finally / Free`; verify `0` memory leaks under `ReportMemoryLeaksOnShutdown := True` in `PVDCalcTests.exe` and Debug builds.
- Strict Code Comment Policy: comments are prohibited by default; every comment must prove its right to exist. Pass this rule verbatim to every subagent.
- Preserve CRLF line endings and UTF-8 (no BOM on JSON/JSONL) across `.pas`, `.dpr`, `.dproj`, `.ps1`, and `.md` files. Never store raw measured datasets in `D:\DelphiProjects\PVDCalc\`, and never run `git push` without explicit PI authorization.

## Review Focus

Five input classes and failure modes most likely to bite callers of `PVDCalcMCP.exe`, each pinned to a test in its owning task:

1. **Nested file-path escape inside inline `"project"` JSON or saved `.pvdx` (`b_field_csv_path`, `calibration_datasets[*].file_path` / `telemetry_log_path` / `recipe_path`, `optimize_process` `target_csv`, and writes to `inbox\`):** Validating only top-level `path` lets an inline `"project"` read arbitrary host files outside `--workdir`. `TWorkDir.ValidateProjectPaths` must audit every enabled nested read path against `--workdir` + `--allow-read` roots and refuse writes to `inbox\` or outside `--workdir` with `path_outside_workdir` / `inbox_readonly` before any solver executes (pinned in Task 2 `TestWorkDirSandboxAllowReadAndInboxGuard` and Task 4 `TestNestedProjectPathsEnforceSandboxAndAllowRead`).
2. **Stdio JSON-RPC 2.0 framing traps (notifications without `"id"`, `ping`, unknown methods, UTF-8 without BOM, and >64-element arrays in `log\calls.jsonl`):** Emitting a stdout line for `notifications/initialized` shifts every subsequent response ID by one and breaks MCP clients; writing a UTF-8 BOM before `{` breaks strict JSON parsers; dumping full profile arrays bloats `calls.jsonl`. Notifications must produce zero stdout bytes, `ping` must return `{}`, unknown methods must return JSON-RPC `-32601`, and `CompactForJournal` must replace arrays longer than `64` items with `{"_len": N}` (plus `"_sha256"` when a sibling `"file"`/`"path"` exists) (pinned in Task 2 `TestProtocolNotificationsPingErrorsAndJournalCompaction`).
3. **Cooperative cancellation race & clean shutdown while an LFPSO job is running (`cancel_job` + stdin EOF):** If `RunLfpsoSwarm` scores a half-evaluated generation or runs post-loop CPU dataset rescoring after `ATerminated^ = 1`, `cancel_job` hangs or marks a cancelled job `finished`. `PVDCalc.LFPSO` must break immediately when `ATerminated^ <> 0` without partial `ReportProgress` or post-loop rescore; job bodies must exit without setting `Job.ResultObj` when `Job.CancelRequested` is true (`state = "cancelled"`, `job_result` -> `job_cancelled`); `TJobManager.Destroy` on stdin EOF must signal cancellation and `WaitFor` the worker thread with `0` leaks (pinned in Task 1 `TestLfpsoImmediateAbortOnTerminatedFlag`, Task 3 `TestQueuedAndRunningCancellationAndShutdownJoin`, and Task 4 `TestFitChamberCancelSettlesCancelledFast`).
4. **Domain & format errors surfaced as structured MCP tool errors (`isError: true`) instead of untyped crashes or silent queued failures:** `calc_flux` on `pskEvaporator` must return `code = "source_kind_not_implemented"`; `optimize_process` (`mode = "blade_ramp"`) on `motion = "rotate"` must fail synchronously pre-submit with `code = "optimizer_error"`; binary `.fibps` or legacy `v2_bin` `.xrcx` calibration files must fail with `code = "unsupported_format"`; `device = "gpu"` when GPU is unavailable/faulted must return `code = "gpu_unavailable"`; out-of-range `probe_index` in `export_lammps` must return `code = "invalid_argument"` (pinned in Task 4 `TestMcpDomainErrorCodesSyncAndPreSubmit`).
5. **Bit-for-bit seeded determinism across async `fit_chamber` and `optimize_process` jobs:** Omitted seeds must come from `TGUID.NewGuid` (never `Randomize`), and two CPU runs with the same explicit `seed` must produce identical `best_chi2` / `best_cost` and fitted parameter vectors (pinned in Task 4 `TestFitAndOptimizeSeededDeterminism` and Task 5 `smoke\session.ps1`).

---

## File Structure (Plan 3 Deliverables)

```text
D:\DelphiProjects\PVDCalc\
  PVDCalcMCP.dpr                         [Create] Win64 console MCP server entrypoint (100% VCL-free)
  PVDCalcMCP.dproj                       [Create] Win64 Debug/Release MSBuild project -> out\bin\PVDCalcMCP.exe
  build.cmd                              [Modify] Build Debug + Release Win64 PVDCalcMCP.dproj
  README.md                              [Modify] Document PVDCalcMCP.exe registration, 13 tools, and V8
  src\
    core\
      PVDCalc.ProjectIO.pas              [Modify] Export ProjectToJsonObject and LoadProjectFromJsonObject
      PVDCalc.Materials.pas              [Modify] Add Count and GetEntries on TMaterialLibrary
      PVDCalc.LFPSO.pas                  [Modify] Abort immediately after EvaluatePopulation and skip post-loop rescore when ATerminated^ <> 0
    mcp\
      PVDCalc.McpServer.pas              [Create] EMCPError, JSONArgs, TWorkDir (--workdir / --allow-read), TJournal, TMCPProtocol, TToolRegistry, TMcpSession, RunServer
      PVDCalc.McpJobs.pas                [Create] TJob and TJobManager (single TThread FIFO worker, MAX_QUEUED_JOBS = 16, atomic job.json, CancelFlagPtr)
      PVDCalc.McpTools.pas               [Create] All 13 MCP tool schemas and handlers
  smoke\
    session.ps1                          [Create] End-to-end PowerShell stdio JSON-RPC 2.0 smoke harness covering all 13 tools, determinism, cancellation, sandbox, inbox SHA-256, and calls.jsonl
  tests\
    PVDCalcTests.dpr / .dproj            [Modify] Register src\mcp\ units and Plan 3 DUnitX fixtures
    Test.McpCoreHelpers.pas              [Create] Task 1 JSON object round-trip, material enumeration, and immediate LFPSO termination tests
    Test.McpProtocolSandbox.pas          [Create] Task 2 protocol framing, sandbox/allow-read, and journal compaction tests
    Test.McpJobs.pas                     [Create] Task 3 async job queue, wait ceiling, cancellation, and shutdown join tests
    Test.McpToolsV8.pas                  [Create] Task 4 & Task 5 all 13 tools in-process tests + Benchmark V8 child-process stdio + GPU self-check
```

### Non-Circular Unit Dependency Order (`src\mcp\`)

Keep `interface` `uses` strictly acyclic:
- `PVDCalc.McpServer` (`interface` uses only Delphi `System.*` units; `implementation` uses `Winapi.Windows`, `PVDCalc.McpJobs`, `PVDCalc.McpTools`).
- `PVDCalc.McpJobs` (`interface` uses `System.*` + `PVDCalc.McpServer`; `implementation` uses `Winapi.Windows`).
- `PVDCalc.McpTools` (`interface` uses `System.*` + `PVDCalc.McpServer` + `PVDCalc.McpJobs`; `implementation` uses `PVDCalc.*` core units).

---

## Pre-Flight (Run Once at Execution Start)

- [ ] **Step 0: Fork feature branch `plan3-mcp-server` from clean `master` (`2dd54c4`)**

Run:
```powershell
git -C "D:\DelphiProjects\PVDCalc" rev-parse --short HEAD
git -C "D:\DelphiProjects\PVDCalc" status -sb
git -C "D:\DelphiProjects\PVDCalc" checkout -b plan3-mcp-server
cmd /c "D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.CliPlan2"
```
Expected: `HEAD` is `2dd54c4` (or the commit adding this Plan 3 doc if committed first), branch switches to `plan3-mcp-server`, and `Test.CliPlan2` passes `3/3` with `0` leaks.

---

## Tasks

### Task 1: Core Helpers for In-Memory `.pvdx` JSON, Material Enumeration & Fast LFPSO Cancellation

**Files:**
- Modify: `src\core\PVDCalc.ProjectIO.pas`
- Modify: `src\core\PVDCalc.Materials.pas`
- Modify: `src\core\PVDCalc.LFPSO.pas`
- Create: `tests\Test.McpCoreHelpers.pas`
- Modify: `tests\PVDCalcTests.dpr`, `tests\PVDCalcTests.dproj`

**Interfaces:**
- Consumes: Existing `PVDCalc.Types`, `PVDCalc.ProjectIO`, `PVDCalc.Materials`, `PVDCalc.LFPSO`
- Produces:
  - `PVDCalc.ProjectIO`:
    - `function ProjectToJsonObject(const AProject: TPvdProject): TJSONObject;` (caller owns returned `TJSONObject`; `SaveProjectToFile` delegates to it)
    - `function LoadProjectFromJsonObject(const ARoot: TJSONObject): TPvdProject;` (raises `EArgumentException` if `ARoot = nil`; `LoadProjectFromFile` delegates to it)
  - `PVDCalc.Materials`:
    - `function TMaterialLibrary.Count: Integer;`
    - `function TMaterialLibrary.GetEntries: TArray<TMaterialEntry>;`
  - `PVDCalc.LFPSO`:
    - In `RunLfpsoSwarm`: if `IsTerminated` is true after initial `EvaluatePopulation` (`iter 0`) or after in-loop `EvaluatePopulation` (regular step or shake step), break immediately without calling `ScoreAndUpdateBests` or `ReportProgress` on a partially-evaluated swarm.
    - In `FitChamberParameters` and `OptimizeProcessSetpoints`: when `(ATerminated <> nil) and (TInterlocked.CompareExchange(ATerminated^, 0, 0) <> 0)`, skip the post-loop CPU dataset/candidate rescore and return immediately.

- [ ] **Step 1: Write failing `tests\Test.McpCoreHelpers.pas` (including Review Focus #3 LFPSO abort check)**

Register `Test.McpCoreHelpers` in `tests\PVDCalcTests.dpr` / `.dproj` with tests:
- `TestProjectJsonObjectRoundTrip`: loads `default_ads_c310.pvdx`, adds a `TCalibrationDatasetSpec` (`HasBiasVOverride = True`, `BiasVOverride = -125.0`) and a `TFitParamBound` (`fpRacetrackR0`, `LogScale = True`), converts `Proj -> ProjectToJsonObject -> LoadProjectFromJsonObject`, and asserts field-for-field equality plus `LoadProjectFromJsonObject(nil)` raising `EArgumentException`.
- `TestMaterialLibraryGetEntries`: loads `materials.json`, asserts `MatLib.Count >= 13`, `Length(MatLib.GetEntries) = MatLib.Count`, and verifies `Si` (`Oxide.Formula = 'SiO2'`, `Nitride.Formula = 'Si3N4'`) and `B4C` (`IsCompoundTarget = True`, `Length(Components) = 2`) appear in `GetEntries`.
- `TestLfpsoImmediateAbortOnTerminatedFlag`: configures a synthetic `3`-dataset `FitChamberParameters` project (`Population = 16`, `MaxIterations = 50`, `FitParticles = 40000`) with `TermFlag: Integer := 1` (`@TermFlag`), runs `FitChamberParameters`, and asserts it returns in `< 250 ms` with `IterationsRun = 0` and `0` progress callbacks fired; repeats with `TermFlag := 0` flipped to `1` inside the `iter 0` `AProgress` callback and asserts `IterationsRun <= 1` with no post-cancel progress callbacks.

- [ ] **Step 2: Run test to verify it fails**

Run: `cmd /c "D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.McpCoreHelpers"`
Expected: FAIL to compile (`Undeclared identifier: 'ProjectToJsonObject'`).

- [ ] **Step 3: Implement helpers in `PVDCalc.ProjectIO.pas`, `PVDCalc.Materials.pas`, and cancellation guards in `PVDCalc.LFPSO.pas`**

Refactor `SaveProjectToFile` / `LoadProjectFromFile` around `ProjectToJsonObject` / `LoadProjectFromJsonObject`, add `Count` / `GetEntries` to `TMaterialLibrary`, and add `IsTerminated` guards in `RunLfpsoSwarm`, `FitChamberParameters`, and `OptimizeProcessSetpoints`.

- [ ] **Step 4: Run tests to verify Task 1 passes with `0` warnings and `0` leaks**

Run:
```powershell
cmd /c "D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.McpCoreHelpers"
cmd /c "D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.ProjectLfpsoSchema"
```
Expected: All tests PASS, `0` compiler warnings on project units, `0` memory leaks.

- [ ] **Step 5: Commit Task 1**

```powershell
git -C "D:\DelphiProjects\PVDCalc" add src/core/PVDCalc.ProjectIO.pas src/core/PVDCalc.Materials.pas src/core/PVDCalc.LFPSO.pas tests/Test.McpCoreHelpers.pas tests/PVDCalcTests.dpr tests/PVDCalcTests.dproj
git -C "D:\DelphiProjects\PVDCalc" commit -m "feat(core): expose in-memory project JSON/material helpers and fast LFPSO cancel"
```

---

### Task 2: MCP Protocol Framing, `--workdir` / `--allow-read` Sandbox, Call Journal & Tool Registry (`PVDCalc.McpServer.pas`)

**Files:**
- Create: `src\mcp\PVDCalc.McpServer.pas`
- Create: `tests\Test.McpProtocolSandbox.pas`
- Modify: `tests\PVDCalcTests.dpr`, `tests\PVDCalcTests.dproj` (`DCC_UnitSearchPath` adds `..\src\mcp`)

**Interfaces:**
- Consumes: Delphi 13 RTL (`System.SysUtils`, `System.Classes`, `System.IOUtils`, `System.JSON`, `System.SyncObjs`, `System.Hash`, `System.DateUtils`, `System.Diagnostics`, `System.Generics.Collections`, `Winapi.Windows`), `PVDCalc.ProjectIO`
- Produces (`src\mcp\PVDCalc.McpServer.pas`):
  - Constants: `PVDCALC_SERVER_NAME = 'pvdcalc'`, `PVDCALC_SERVER_VERSION = '1.0.0'`, `MCP_PROTOCOL_VERSION = '2024-11-05'`, `JOURNAL_MAX_ARRAY = 64`
  - `EMCPError = class(Exception)` (`Create(const ACode, AMessage: string; const ADetail: string = '')`; properties `Code`, `Detail`) and `function MCPErrorJSON(const ACode, AMsg, ADetail: string): TJSONObject;`
  - `JSONArgs = record` (`Has`, `OptStr`, `OptFloat`, `OptInt`, `OptInt64`, `OptUInt64`, `OptBool`, `ReqStr`, `ReqFloat`, `ReqInt`, `ReqObj`, `ReqArr`, `OptObj`, `OptArr`, `SafeNum(const V: Double): TJSONNumber`, `FiniteOrNull(const V: Double): TJSONValue`)
  - `TWorkDir = class`:
    - `constructor Create(const ARoot: string; const AAllowReadRoots: TArray<string> = nil);`
    - `class function CreateFromArgs(const AArgs: TArray<string>): TWorkDir;` (parses `--workdir <dir>` / `--workdir=<dir>` mandatory absolute path, plus zero or more `--allow-read <dir>` / `--allow-read=<dir>` absolute paths; rejects unknown CLI switches)
    - `class function CreateFromCommandLine: TWorkDir;`
    - `procedure EnsureLayout;` (creates `FRoot`, `projects\`, `jobs\`, `inbox\`, `outputs\`, `log\`)
    - `function ResolvePath(const APath: string; AForWrite: Boolean): string;` (rejects empty paths -> `invalid_argument`; rejects any `..` segment -> `path_outside_workdir`; when `AForWrite = True`, rejects rooted/UNC/drive paths -> `path_outside_workdir` and paths inside `InboxDir` -> `inbox_readonly`; when `AForWrite = False`, resolves relative paths under `FRoot` and accepts rooted paths only when `ExpandFileName` stays inside `FRoot` or one of `FAllowReadRoots`, else raises `path_outside_workdir`)
    - `function ResolveProjectReadPath(const AProjectBaseDir, ASubPath: string): string;` (if `ASubPath` is relative and `AProjectBaseDir <> ''`, combines with `AProjectBaseDir`, else with `FRoot`, then verifies the expanded path lies inside `FRoot` or `FAllowReadRoots` and contains no `..` traversal outside allowed roots)
    - `procedure ValidateProjectPaths(var AProject: TPvdProject; const AProjectBaseDir: string; ARequireFilesExist: Boolean);` (validates and normalizes enabled `Sources[i].BFieldCsvPath` and enabled `CalibrationDatasets[i].FilePath`, `TelemetryLogPath`, `RecipePath`, raising `path_outside_workdir` or `not_found` when `ARequireFilesExist = True`)
    - `function RelativePath(const AAbsPath: string): string;`
    - Directory accessors: `Root`, `ProjectsDir`, `JobsDir`, `InboxDir`, `OutputsDir`, `LogDir`, `AllowReadRoots`
  - File & time helpers: `FileSHA256`, `FileSizeOf`, `FileModifiedUTC`, `NowUTCString`, `NewStampFolder(const AParentDir, APrefix: string; out AFolderId: string): string`, `WriteJSONFileAtomic(const APath: string; const AValue: TJSONValue)` (UTF-8 without BOM via `.tmp` + `MoveFileEx(..., MOVEFILE_REPLACE_EXISTING)`)
  - `TJournal = class` (`Create(const ALogDir: string; const AWorkDirRoot: string = '')`, `LogCall`, `LogEvent`, `Path`) + `CompactForJournal(const AValue: TJSONValue; const AWorkDirRoot: string = ''): TJSONValue`
  - `TMCPRequest = record` (`Id`, `Method`, `Params`, `IsNotification`, `RawJSON`) and `TMCPProtocol = class` (`ParseRequest`, `MakeResult`, `MakeError`, `MakeToolResult`, `MakeToolError`, `MakeInitializeResult`, `MakeToolsListResult`)
  - `TToolHandler = reference to function(const AParams: TJSONObject): TJSONObject;`
  - `TToolRegistry = class` (`Register`, `GetToolsList`, `Summaries`, `Execute`, `HasTool`, `Count`) + JSON Schema builders (`SchemaObject`, `AddProp`, `AddEnumProp`, `AddRefProp`, `ArraySchema`, `StringArraySchema`)
  - `TMcpSession = class`:
    - `constructor Create(AWorkDir: TWorkDir; ARegisterTools: Boolean = True);` (creates `TJournal`, `TJobManager` when wired in Task 3/4, and `TToolRegistry`)
    - `function HandleLine(const ALine: string; out AResponse: string; out ADiagnostic: string): Boolean;`
    - Properties: `WorkDir`, `Journal`, `Registry`
  - `procedure RunServer;` (UTF-8 `65001` stdio loop reading `Input`, calling `Session.HandleLine`, writing `Response` to `Output` + `Flush(Output)` and diagnostics to `ErrOutput` + `Flush(ErrOutput)`).

> **Bootstrap note for Task 2:** Before Task 3 and Task 4 exist, `TMcpSession.Create(AWorkDir, False)` runs cleanly with an empty/test-populated `TToolRegistry` (no dependency on `PVDCalc.McpJobs` / `PVDCalc.McpTools` yet; Task 4 wires default `ARegisterTools = True` to `TJobManager` and `RegisterPvdMcpTools`).

- [ ] **Step 1: Write failing `tests\Test.McpProtocolSandbox.pas` (covering Review Focus #1 & #2)**

Register `Test.McpProtocolSandbox` in `tests\PVDCalcTests.dpr` / `.dproj` with tests:
- `TestWorkDirSandboxAllowReadAndInboxGuard`: verifies `EnsureLayout` creates `projects`, `jobs`, `inbox`, `outputs`, `log`; verifies relative read/write under `projects\a.pvdx` succeeds; verifies `..\..\x.pvdx`, `C:\Windows\win.ini`, and `\\server\share\a.pvdx` raise `EMCPError` with `Code = 'path_outside_workdir'`; verifies writing to `inbox\s1.pvdx` raises `Code = 'inbox_readonly'` while reading `inbox\s1.pvdx` succeeds; verifies `--allow-read <ext_dir>` allows `ResolvePath(ExtFile, False)` and `ValidateProjectPaths` for read while `ResolvePath(ExtFile, True)` still raises `path_outside_workdir`.
- `TestProtocolNotificationsPingErrorsAndJournalCompaction`: registers a dummy `echo_array` tool on `TMcpSession(WorkDir, False)` returning an object with a `100`-element numeric array and `"file"` key; sends `initialize` (`serverInfo.name = 'pvdcalc'`, `protocolVersion = '2024-11-05'`), `notifications/initialized` (asserts `HandleLine` returns `False` and `AResponse = ''`), `ping` (returns `{}`), `tools/list`, `tools/call` on `echo_array`, `tools/call` on `nonexistent_tool` (`isError = True`, `code = 'tool_not_found'`), unknown method `resources/list` (JSON-RPC `error.code = -32601`), and malformed JSON (`HandleLine = False`, non-empty `ADiagnostic`); inspects `log\calls.jsonl` (asserts zero UTF-8 BOM, 2 tool lines, and compacted `{"_len": 100, "_sha256": "..."}`).

- [ ] **Step 2: Run test to verify it fails**

Run: `cmd /c "D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.McpProtocolSandbox"`
Expected: FAIL (`Could not compile used unit 'PVDCalc.McpServer.pas'`).

- [ ] **Step 3: Implement `src\mcp\PVDCalc.McpServer.pas`**

Implement `EMCPError`, `JSONArgs`, `TWorkDir`, `WriteJSONFileAtomic`, `TJournal`, `TMCPProtocol`, `TToolRegistry`, `TMcpSession`, and `RunServer` following the exact signatures above. Ensure `TWorkDir.ResolvePath` and `ResolveProjectReadPath` reject prefix collisions (for example `C:\work_evil` vs `C:\work` by checking `SameText(Full, AllowedRoot)` or `StartsText(AllowedRoot + '\', Full)`).

- [ ] **Step 4: Run tests to verify Task 2 passes with `0` warnings and `0` leaks**

Run: `cmd /c "D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.McpProtocolSandbox"`
Expected: PASS (`2/2`), `0` warnings, `0` leaks.

- [ ] **Step 5: Commit Task 2**

```powershell
git -C "D:\DelphiProjects\PVDCalc" add src/mcp/PVDCalc.McpServer.pas tests/Test.McpProtocolSandbox.pas tests/PVDCalcTests.dpr tests/PVDCalcTests.dproj
git -C "D:\DelphiProjects\PVDCalc" commit -m "feat(mcp): add JSON-RPC 2.0 protocol, workdir/allow-read sandbox, journal, and tool registry"
```

---

### Task 3: VCL-Free / OTL-Free Async Job Manager & Cooperative Cancellation (`PVDCalc.McpJobs.pas`)

**Files:**
- Create: `src\mcp\PVDCalc.McpJobs.pas`
- Create: `tests\Test.McpJobs.pas`
- Modify: `tests\PVDCalcTests.dpr`, `tests\PVDCalcTests.dproj`

**Interfaces:**
- Consumes: `System.SysUtils`, `System.Classes`, `System.IOUtils`, `System.JSON`, `System.SyncObjs`, `System.Diagnostics`, `System.Generics.Collections`, `Winapi.Windows`, `PVDCalc.McpServer`
- Produces (`src\mcp\PVDCalc.McpJobs.pas`):
  - Constants: `MAX_QUEUED_JOBS = 16`, `JOB_SAVE_INTERVAL_MS = 250`, `JOB_WAIT_POLL_MS = 50`, `DEF_JOB_WAIT_S = 300`, `MAX_JOB_WAIT_S = 900`
  - `TJobState = (jsQueued, jsRunning, jsFinished, jsFailed, jsCancelled);`
  - `TJobKind = (jkFitChamber, jkOptimizeProcess);` (`JobKindName`: `'fit_chamber'` / `'optimize_process'`; `JobKindPrefix`: `'fit'` / `'opt'`; `JobStateName`: `'queued'` / `'running'` / `'finished'` / `'failed'` / `'cancelled'`)
  - `TJobBody = reference to procedure(AJob: TJob);`
  - `TJob = class`:
    - `constructor Create(const AId: string; AKind: TJobKind; const ADir: string);`
    - `procedure Progress(AIteration: Integer; ABest: Double; const AMsg: string = '');` (updates under `FLock` and throttles `job.json` atomic writes to `JOB_SAVE_INTERVAL_MS`)
    - `function StatusJSON: TJSONObject;` (`{job_id, state, kind, iteration, max_iterations, best_value, elapsed_s, last_message, seed, started_utc?, finished_utc?}`)
    - `procedure SaveJobFile;`
    - `function CloneResult: TJSONObject;`
    - `function CloneError: TJSONObject;`
    - `procedure SetError(const ACode, AMessage, ADetail: string);`
    - `function CancelFlagPtr: PInteger;` (pointer to `FCancelFlag` so `FitChamberParameters` and `OptimizeProcessSetpoints` poll `ATerminated: PInteger` lock-free via `TInterlocked`)
    - Properties: `Id`, `Kind`, `Dir`, `State`, `Seed: Int64`, `Iteration`, `MaxIterations`, `BestValue`, `LastMessage`, `ElapsedMs`, `StartedUTC`, `HasResult`, `CancelRequested: Boolean`, `ResultObj: TJSONObject` (write-only ownership transfer)
  - `TJobManager = class`:
    - `constructor Create(AWorkDir: TWorkDir; AJournal: TJournal = nil);`
    - `destructor Destroy; override;` (marks `FTerminating := True`, sets `FRunning.CancelRequested := True`, terminates `FWorker`, signals `FWake`, `WaitFor`s `FWorker`, frees queue/dictionary/sync objects)
    - `function Submit(AKind: TJobKind; ASeed: Int64; const ABody: TJobBody; const ARequest: TJSONObject): TJob;` (atomic queue bound check `< MAX_QUEUED_JOBS`, creates `jobs\<prefix>-yyyymmdd-hhnnss-<4hex>\` using `TGUID.NewGuid`, writes `request.json` and initial `job.json`, enqueues, wakes worker)
    - `function Find(const AId: string): TJob;`
    - `function Status(const AId: string): TJSONObject;` (returns `{job_id, state: "unknown"}` for unknown IDs)
    - `function WaitFor(const AId: string; ATimeoutMs: Integer): TJSONObject;` (returns `StatusJSON` + `waited_s`; returns immediately with `waited_s = 0` for unknown IDs)
    - `function ResultOf(const AId: string): TJSONObject;` (`jsFinished` -> `CloneResult`; unknown -> `EMCPError('job_unknown', ...)`; `jsQueued`/`jsRunning` -> `EMCPError('job_not_finished', ...)`; `jsFailed` -> `EMCPError('job_failed', ...)`; `jsCancelled` -> `EMCPError('job_cancelled', ...)`)
    - `function Cancel(const AId: string): TJSONObject;` (unknown -> `{job_id, state: "unknown"}`; `jsQueued` -> removes from queue, marks `jsCancelled`, writes `job.json`, logs event; `jsRunning` -> sets `CancelRequested := True`, returns `StatusJSON`)
    - `function QueuedCount: Integer;`
  - `function DrawPositiveSeedFromGuid: Int64;` (derives positive 31-bit seed from `TGUID.NewGuid` without touching `System.RandSeed`).

- [ ] **Step 1: Write failing `tests\Test.McpJobs.pas` (covering Review Focus #3)**

Register `Test.McpJobs` in `tests\PVDCalcTests.dpr` / `.dproj` with tests:
- `TestFifoExecutionWaitProgressAndDiskFiles`: submits 2 sequential jobs, verifies `request.json` and `job.json` exist in `jobs\<id>\`, `WaitFor` returns `state = 'finished'` with `waited_s >= 0`, `ResultOf` returns cloned result JSON, and `calls.jsonl` records `"event": "job"` transitions.
- `TestQueueLimitUnknownIdsAndFailedJobErrors`: holds worker busy with a gate `TEvent`, queues `16` jobs, asserts the `17`th raises `EMCPError` with `Code = 'too_many_jobs'`, verifies `Status` / `WaitFor` / `Cancel` on `'fit-19700101-000000-dead'` return `state = 'unknown'` without raising while `ResultOf` raises `Code = 'job_unknown'`, and verifies a body raising `EMCPError('unsupported_format', ...)` transitions to `jsFailed` and `ResultOf` raises `Code = 'job_failed'`.
- `TestQueuedAndRunningCancellationAndShutdownJoin`: holds job 1 running while job 2 is queued; cancels job 2 (`state = 'cancelled'` immediately, `ResultOf` raises `job_cancelled`); cancels running job 1 which polls `AJob.CancelFlagPtr^` (`WaitFor` settles to `state = 'cancelled'`, `ResultOf` raises `job_cancelled`); submits job 3 that loops until `AJob.CancelRequested` and frees `TJobManager` directly to verify `Destroy` cancels and joins cleanly with `0` leaks.

- [ ] **Step 2: Run test to verify it fails**

Run: `cmd /c "D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.McpJobs"`
Expected: FAIL (`Could not compile used unit 'PVDCalc.McpJobs.pas'`).

- [ ] **Step 3: Implement `src\mcp\PVDCalc.McpJobs.pas`**

Implement `TJob`, `TJobWorker`, `TJobManager`, and `DrawPositiveSeedFromGuid` using strict lock ordering (`TJobManager.FLock` always acquired before `TJob.FLock`, never the reverse) and zero `Vcl.*` or `OmniThreadLibrary` units.

- [ ] **Step 4: Run tests to verify Task 3 passes with `0` warnings and `0` leaks**

Run: `cmd /c "D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.McpJobs"`
Expected: PASS (`3/3`), `0` warnings, `0` leaks.

- [ ] **Step 5: Commit Task 3**

```powershell
git -C "D:\DelphiProjects\PVDCalc" add src/mcp/PVDCalc.McpJobs.pas tests/Test.McpJobs.pas tests/PVDCalcTests.dpr tests/PVDCalcTests.dproj
git -C "D:\DelphiProjects\PVDCalc" commit -m "feat(mcp): add thread-safe FIFO async job manager with cooperative cancellation"
```

---

### Task 4: All `13` MCP Tools (`PVDCalc.McpTools.pas`) & In-Process Integration Suite

**Files:**
- Create: `src\mcp\PVDCalc.McpTools.pas`
- Modify: `src\mcp\PVDCalc.McpServer.pas` (wire `TMcpSession` to own `Jobs: TJobManager` and call `RegisterPvdMcpTools(FRegistry, FWorkDir, FJobs)` when `ARegisterTools = True`)
- Create: `tests\Test.McpToolsV8.pas`
- Modify: `tests\PVDCalcTests.dpr`, `tests\PVDCalcTests.dproj`

**Interfaces:**
- Consumes: `PVDCalc.McpServer`, `PVDCalc.McpJobs`, and all `src\core\PVDCalc.*.pas` units
- Produces (`src\mcp\PVDCalc.McpTools.pas`):
  - `procedure RegisterPvdMcpTools(ARegistry: TToolRegistry; AWorkDir: TWorkDir; AJobs: TJobManager);`
  - Exact `13` registered MCP tools, input schemas, and return contracts:
    1. `describe_server` (`{}`): returns `server` (`name: "pvdcalc"`, `version`, `protocol_version`, `engine`, and live D3D11 GPU probe/self-check fields: `gpu` adapter string or `null`, `gpu_shader`, `gpu_self_check_thickness_rmse`, `gpu_self_check_energy_rel_diff`, or `gpu_error` when `gpu` is `null`), `units`, `presets: ["default_ads_c310"]`, `materials` summary (`count`, `symbols`), `limits`, `workdir`, `fit_parameters` (all `14` keys), `setpoint_controls` (all `7` keys), `errors` (all error codes), and `tools` (`Registry.Summaries`).
    2. `load_project` (`path` | `name` | `preset`, exactly one required): `name` resolves `projects\<name>.pvdx` (rejecting path separators); `preset: "default_ads_c310"` loads `ResolveDataFilePath('default_ads_c310.pvdx')`; `path` resolves via `WorkDir.ResolvePath(..., False)`. Returns `{source, valid, errors, project}` where `project` is `ProjectToJsonObject(Proj)`.
    3. `save_project` (`project` required, `path` | `name` required, `overwrite` default `false`, `validate` default `true`): parses `LoadProjectFromJsonObject`, runs `ValidateProject` + `WorkDir.ValidateProjectPaths(..., False)` when `validate = true` (raising `source_kind_not_implemented` if evaporator source present, else `invalid_project`), checks `overwrite` (`already_exists`), writes `.pvdx` via `SaveProjectToFile`, returns `{file, size_bytes, sha256, schema_version, valid, errors}`.
    4. `list_materials` (`filter?: string[]`, `include_gases?: boolean` default `true`): reads `materials.json` via `TMaterialLibrary.GetEntries`, filters case-insensitively when `filter` is non-empty, returns `{count, materials: [...]}` with elemental/compound components and oxide/nitride `TCompoundSpec` fields.
    5. `calc_flux` (`project` | `project_path` required, `particles?: int`, `seed?: int`, `device?: "project"|"auto"|"cpu"|"gpu"` default `"project"`, `out_dir?: string`, `include_inline_centerline?: boolean` default `true`): validates project (`pskEvaporator` -> `source_kind_not_implemented`, other errors -> `invalid_project`) and nested `b_field_csv_path` via `WorkDir.ValidateProjectPaths(..., True)`; enforces `device` (`"gpu"` raises `gpu_unavailable` if `not TGpuTransportEvaluator.Available`); runs Berg + `RunTransportAuto` + optional `ApplySheathIonResputteringToMap` + `SolveBipolarSheath` + `ApplySheathToProbeEad`; writes `thickness_map_A.csv`, optional `blade_ramp_thickness_A.csv`, and `summary.json` under `out_dir` (default `outputs\calc-<stamp>\`); returns summary with `device_used`, `gpu_shader_mode`, `gpu_error`, `min_thickness_A`, `mean_thickness_A`, `max_thickness_A`, `mean_edep_eV`, `max_edep_eV`, `mean_p_star`, `max_p_star`, `species_fluxes`, `berg`, `sheath`, optional `centerline_x`, and workdir-relative `files`.
    6. `calc_reactive_curve` (`project` | `project_path` required, `gas: "O2"|"N2"` required, `max_sccm: number` required, `steps?: int` default `40`, `source_index?: int` default `0`, `out_csv?: string`, `max_inline_points?: int` default `200`): validates project and `source_index`, calls `RunBergHysteresisSweep`, writes CSV under `--workdir` (default `outputs\reactive-<gas>-<stamp>.csv`), returns `{gas, source_index, material_symbol, max_sccm, steps, rows, max_hysteresis_delta_V, up_jump_sccm, down_jump_sccm, max_residual_norm, file, up?, down?}`.
    7. `fit_chamber` (`project` | `project_path` required, `population?: int`, `iterations?: int`, `fit_particles?: int`, `tolerance?: number`, `seed?: int`, `device?: "project"|"auto"|"cpu"|"gpu"` default `"project"`, `save_calibrated_to?: string`): synchronously validates project, `fit_bounds` (>=1 enabled, no inverted/invalid log ranges), `calibration_datasets` (>=1 enabled), `WorkDir.ValidateProjectPaths(..., True)`, optional `save_calibrated_to` write path, and `device = "gpu"` availability; maps `EPvdFormatError` to `unsupported_format` and `EInvertedFitRange`/`EPvdOptimizeError` to `invalid_project`/`optimizer_error`; submits `jkFitChamber` job calling `FitChamberParameters(WorkProj, ProjectBaseDir, ProgressCb, AJob.CancelFlagPtr)`; exits without setting `ResultObj` if `AJob.CancelRequested`; otherwise writes `calibrated_project.pvdx`, `fit_report.json`, and `residuals.csv` in `AJob.Dir` (plus optional `save_calibrated_to`) and sets `ResultObj` (`best_chi2`, `iterations_run`, `evaluations_run`, `seed`, `device_used`, `gpu_shader_mode`, `gpu_error`, `elapsed_ms`, `fitted_params`, `dataset_residuals`, `calibrated_project`, `files`).
    8. `optimize_process` (`project` | `project_path` required, `mode: "blade_ramp"|"process_setpoints"` required, `blade_ramp?: object`, `process_setpoints?: object`, `population?: int`, `iterations?: int`, `particles?: int`, `seed?: int`, `device?: "project"|"auto"|"cpu"|"gpu"`, `save_optimized_to?: string`): synchronously validates project, mode-specific inputs (`blade_ramp` refuses `motion = smRotate` with `optimizer_error` `"blade_requires_static_substrate"` and validates `target_csv` sandbox / `target_profile` / linear bounds; `process_setpoints` requires >=1 target in `targets` and validates `controls` bounds), and `device = "gpu"`; submits `jkOptimizeProcess` job calling `OptimizeBladeRampNNLS` or `OptimizeProcessSetpoints(..., ProgressCb, AJob.CancelFlagPtr)`; exits without setting `ResultObj` if `AJob.CancelRequested`; writes `optimized_project.pvdx`, `optimize_report.json` (plus `blade_trajectory.csv` and `achieved_ramp_A.csv` for `blade_ramp`) in `AJob.Dir` and sets `ResultObj`.
    9. `export_lammps` (`project` | `project_path` required, `probe_index?: int` default `0`, `impacts?: int` default `10000`, `particles?: int`, `seed?: int`, `split_molecular_impacts?: boolean`, `device?: "project"|"auto"|"cpu"|"gpu"`, `out_dir?: string`): validates project and `0 <= probe_index < Length(Proj.MdProbes)` (`invalid_argument` if missing/out of range), runs forward transport + sheath, calls `ExportLammpsBundle` into `out_dir` (default `outputs\lammps-<stamp>\`), returns summary + workdir-relative `files` (`arrival_summary_json`, `impacts_schedule_dat`, `deposit_script_in`, `ead3d_files`, `ead2d_files`).
    10. `job_status` (`job_id` required): returns `Jobs.Status(JobId)`.
    11. `job_wait` (`job_id` required, `wait_s?: number` default `300`, `0..900`): returns `Jobs.WaitFor(JobId, Round(WaitS * 1000))`.
    12. `job_result` (`job_id` required): returns `Jobs.ResultOf(JobId)`.
    13. `cancel_job` (`job_id` required): returns `Jobs.Cancel(JobId)`.

- [ ] **Step 1: Write failing `tests\Test.McpToolsV8.pas` (in-process tests covering all `13` tools and Review Focus #1, #3, #4, #5)**

Register `Test.McpToolsV8` in `tests\PVDCalcTests.dpr` / `.dproj` with tests:
- `TestAllThirteenToolsInProcessHappyPath`: exercises `tools/list` (exact `13` tools), `describe_server` (verifies `server.name = 'pvdcalc'`, `14` `fit_parameters`, `13` `tools`, and finite GPU self-check numbers when GPU is available), `load_project` (`preset = 'default_ads_c310'`), `save_project` (`name = 'c310_copy'`) + `load_project` (`name = 'c310_copy'`), `list_materials` (`filter = ['Si', 'B4C']`, `include_gases = False`), `calc_reactive_curve` (`gas = 'O2'` and `'N2'`), `calc_flux` (`particles = 20000`, checks `mean_thickness_A > 0`, `mean_edep_eV > 0`, CSV files written), `export_lammps` (`impacts = 200`, verifies `deposit_stream.in` `## ` and `#var--->` sync and `impacts_schedule.dat`), `fit_chamber` -> `job_wait` -> `job_result`, and `optimize_process` (`blade_ramp` and `process_setpoints`) -> `job_status`/`job_wait` -> `job_result`.
- `TestNestedProjectPathsEnforceSandboxAndAllowRead` (Review Focus #1): verifies inline `"project"` with `b_field_csv_path` or `calibration_datasets[0].file_path` outside `--workdir` fails with `code = 'path_outside_workdir'`, succeeds when the external temp directory is added via `--allow-read`, and `save_project` / `calc_flux` into `inbox\bad` fails with `code = 'inbox_readonly'`.
- `TestMcpDomainErrorCodesSyncAndPreSubmit` (Review Focus #4): verifies `calc_flux` with `kind = 'evaporator'` -> `source_kind_not_implemented`; `optimize_process` (`mode = 'blade_ramp'`) with `motion = 'rotate'` -> `optimizer_error`; `fit_chamber` with fake `.fibps` file inside `inbox\` -> `unsupported_format`; `export_lammps` with `probe_index = 9` -> `invalid_argument`; `save_project` duplicate without `overwrite` -> `already_exists`.
- `TestFitAndOptimizeSeededDeterminismAndFastCancel` (Review Focus #3 & #5): runs two `fit_chamber` jobs with `seed = 777, device = 'cpu', population = 8, iterations = 4, fit_particles = 8000` and asserts exact equality of `best_chi2` and `fitted_params[0].value`; submits a long `fit_chamber` job (`population = 24, iterations = 200, fit_particles = 30000`), calls `cancel_job`, asserts `job_wait` settles to `'cancelled'` in `< 5 s`, and asserts `job_result` returns `isError = True` with `code = 'job_cancelled'`.

- [ ] **Step 2: Run test to verify it fails**

Run: `cmd /c "D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.McpToolsV8"`
Expected: FAIL (`Could not compile used unit 'PVDCalc.McpTools.pas'`).

- [ ] **Step 3: Implement `src\mcp\PVDCalc.McpTools.pas` and wire `TMcpSession` in `src\mcp\PVDCalc.McpServer.pas`**

Implement all `13` tools and wire `TMcpSession.Create(AWorkDir, True)` to own `FJobs := TJobManager.Create(FWorkDir, FJournal)` and call `RegisterPvdMcpTools(FRegistry, FWorkDir, FJobs)`, freeing `FRegistry`, `FJobs`, and `FJournal` in reverse order in `TMcpSession.Destroy`.

- [ ] **Step 4: Run tests to verify Task 4 passes with `0` warnings and `0` leaks**

Run: `cmd /c "D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.McpToolsV8"`
Expected: PASS (`4/4`), `0` warnings, `0` leaks.

- [ ] **Step 5: Commit Task 4**

```powershell
git -C "D:\DelphiProjects\PVDCalc" add src/mcp/PVDCalc.McpServer.pas src/mcp/PVDCalc.McpTools.pas tests/Test.McpToolsV8.pas tests/PVDCalcTests.dpr tests/PVDCalcTests.dproj
git -C "D:\DelphiProjects\PVDCalc" commit -m "feat(mcp): implement all 13 MCP tools with sandboxed project and async job execution"
```

---

### Task 5: `PVDCalcMCP.exe` Console Binary, `build.cmd`, PowerShell Smoke `smoke\session.ps1`, Benchmark `V8` & `README.md`

**Files:**
- Create: `PVDCalcMCP.dpr`, `PVDCalcMCP.dproj`
- Modify: `build.cmd`
- Create: `smoke\session.ps1`
- Modify: `tests\Test.McpToolsV8.pas` (add `TestBenchmarkV8StdioProcessAndGpuSelfCheck`)
- Modify: `README.md`

**Interfaces:**
- Consumes: `src\core\PVDCalc.*.pas`, `src\mcp\PVDCalc.McpServer.pas`, `src\mcp\PVDCalc.McpJobs.pas`, `src\mcp\PVDCalc.McpTools.pas`
- Produces:
  - `out\bin\PVDCalcMCP.exe` (`Win64` console binary, `FrameworkType=None`, `out\dcu_mcp`, built in both `Debug` and `Release` by `build.cmd`; exits `1` with descriptive stderr message if `--workdir` is omitted; runs `PVDCalc.McpServer.RunServer`)
  - `smoke\session.ps1` (`pwsh -NoProfile -File D:\DelphiProjects\PVDCalc\smoke\session.ps1 [-Exe <path>] [-KeepWorkdir]`): spawns `PVDCalcMCP.exe --workdir <temp>`, runs end-to-end JSON-RPC 2.0 session exercising all `13` tools (`describe_server` + GPU self-check check, `list_materials`, `load_project` preset + file, `save_project`, `calc_reactive_curve`, `calc_flux` CPU & auto/GPU, `export_lammps`, 2x seeded `fit_chamber` determinism, `optimize_process` `blade_ramp` & `process_setpoints`, `job_status`, `job_wait` completion + `1 s` ceiling + unknown ID, `cancel_job` on running job -> `cancelled`, `job_result`, sandbox `path_outside_workdir` + `inbox_readonly`), closes stdin cleanly, verifies `inbox\` SHA-256 immutability, and audits `log\calls.jsonl` (tool-call count == sent count and all `13` distinct tool names recorded).
  - `TTestMcpToolsV8.TestBenchmarkV8StdioProcessAndGpuSelfCheck` (Benchmark `V8` in `PVDCalcTests.exe`): verifies `out\bin\PVDCalcMCP.exe` exists, spawns it via Win32 anonymous pipes (`CreateProcessW` with UTF-8 stdin/stdout), verifies `initialize`, `tools/list` (`13` tools), `describe_server` (when D3D11 GPU is available, asserts `gpu` is non-null, `gpu_self_check_thickness_rmse <= TGpuTransportEvaluator.SelfCheckBound`, and `gpu_self_check_energy_rel_diff <= TGpuTransportEvaluator.SelfCheckEnergyBound`, plus compares `calc_flux` `device = 'gpu'` vs `device = 'cpu'` mean thickness within `< 3%`), runs an async `fit_chamber` + `job_wait` + `job_result` and a `cancel_job` cycle over stdio pipes, closes stdin, and asserts `PVDCalcMCP.exe` exits with code `0` within `10 s`.

- [ ] **Step 1: Add failing `TestBenchmarkV8StdioProcessAndGpuSelfCheck` to `tests\Test.McpToolsV8.pas`**

Write `TestBenchmarkV8StdioProcessAndGpuSelfCheck` expecting `out\bin\PVDCalcMCP.exe` next to `PVDCalcTests.exe`.

- [ ] **Step 2: Run test to verify it fails before `PVDCalcMCP.exe` is built**

Run: `cmd /c "D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.McpToolsV8"`
Expected: FAIL (`PVDCalcMCP.exe not found`).

- [ ] **Step 3: Create `PVDCalcMCP.dpr`, `PVDCalcMCP.dproj`, update `build.cmd`, create `smoke\session.ps1`, and update `README.md`**

- `PVDCalcMCP.dpr`: `{$APPTYPE CONSOLE}`, `{$IFDEF DEBUG} ReportMemoryLeaksOnShutdown := True; {$ENDIF}`, lists all `13` `src\core\*.pas` units + `3` `src\mcp\*.pas` units (zero `Vcl.*` units), calls `RunServer` inside `try..except` writing `Fatal: ` to `ErrOutput` with `ExitCode := 1` on startup error.
- `PVDCalcMCP.dproj`: mirror `PVDCalcCLI.dproj` with distinct GUID `{C9A3E542-6D18-4F29-9B74-8E2C1A50F6D3}`, `MainSource` = `PVDCalcMCP.dpr`, `DCC_DcuOutput` = `out\dcu_mcp`, `DCC_ExeOutput` = `out\bin`, `DCC_UnitSearchPath` = `src\core;src\mcp;$(DCC_UnitSearchPath)`.
- `build.cmd`: add Debug and Release Win64 `msbuild "%~dp0PVDCalcMCP.dproj" /t:Build ...` steps before `PVDCalcTests.dproj`.
- `smoke\session.ps1`: implement full 13-tool PowerShell smoke session and `calls.jsonl` + `inbox\` SHA-256 post-session audit.
- `README.md`: add `PVDCalcMCP.exe` stdio MCP usage (`--workdir`, `--allow-read`), `13`-tool summary table, `smoke\session.ps1` command, and update Roadmap (`Plan 3` & `V8` complete).

- [ ] **Step 4: Run `build.cmd`, DUnitX Benchmark `V8`, Debug-binary leak check, and `smoke\session.ps1`**

Run:
```powershell
cmd /c "D:\DelphiProjects\PVDCalc\build.cmd"
cmd /c "D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.McpCoreHelpers"
cmd /c "D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.McpProtocolSandbox"
cmd /c "D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.McpJobs"
cmd /c "D:\DelphiProjects\PVDCalc\tests\run_tests.cmd Test.McpToolsV8"
pwsh -NoProfile -File "D:\DelphiProjects\PVDCalc\smoke\session.ps1"
```
Also compile `PVDCalcMCP.dproj` once with `/p:Config=Debug`, run `pwsh -NoProfile -File "D:\DelphiProjects\PVDCalc\smoke\session.ps1"` against the `Debug` binary (`ReportMemoryLeaksOnShutdown := True`, confirming clean non-blocking exit `0` with `0` leaks), and re-run `cmd /c "D:\DelphiProjects\PVDCalc\build.cmd"` so `out\bin\PVDCalcMCP.exe` finishes in `Release` configuration.
Expected: `build.cmd` exits `0` with `0` project compiler warnings; all Plan 3 DUnitX suites and `TestBenchmarkV8StdioProcessAndGpuSelfCheck` PASS with `0` leaks; `smoke\session.ps1` prints `PASS - every check succeeded.` and verifies all `13` tools in `calls.jsonl`.

- [ ] **Step 5: Commit Task 5**

```powershell
git -C "D:\DelphiProjects\PVDCalc" add PVDCalcMCP.dpr PVDCalcMCP.dproj build.cmd smoke/session.ps1 tests/Test.McpToolsV8.pas README.md
git -C "D:\DelphiProjects\PVDCalc" commit -m "feat(mcp): add PVDCalcMCP Win64 executable, build integration, and Benchmark V8 smoke suite"
```

---

## Final Verification & Mandatory Independent Review Gate (`Risk: C S X R`)

Before merging `plan3-mcp-server` into `master`:

- [ ] **Step 1: Dispatch independent whole-branch code review (`requesting-code-review`)** against `2dd54c4..HEAD` checking `2026-12-18-pvdcalc-design.md` (`§3`, `§5.1`, `§5.5.4`, `§5.6 V8`), all `5` Review Focus failure modes, zero `Vcl.*`/`OmniThreadLibrary` imports, strict comment policy, and `substrate`/`specimen` terminology. Fix any findings and re-verify.
- [ ] **Step 2: Run full repository build, smoke, and DUnitX verification (`verification-before-completion`)**:
  - `cmd /c "D:\DelphiProjects\PVDCalc\build.cmd"` -> exit `0`, `0` project warnings
  - `pwsh -NoProfile -File "D:\DelphiProjects\PVDCalc\smoke\session.ps1"` -> `PASS - every check succeeded.` (`13/13` tools)
  - `cmd /c "D:\DelphiProjects\PVDCalc\tests\run_tests.cmd"` -> all `V1`–`V8` tests pass, `0` memory leaks.
