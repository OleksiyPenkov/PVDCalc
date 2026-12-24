unit PVDCalc.McpTools;

interface

uses
  PVDCalc.McpServer, PVDCalc.McpJobs;

procedure RegisterPvdMcpTools(ARegistry: TToolRegistry; AWorkDir: TWorkDir; AJobs: TJobManager);

implementation

uses
  System.SysUtils, System.Classes, System.IOUtils, System.JSON, System.Math,
  System.StrUtils, System.Diagnostics, System.SyncObjs, System.DateUtils,
  System.Generics.Collections,
  PVDCalc.Types,
  PVDCalc.Mask,
  PVDCalc.MaskCAD,
  PVDCalc.MaskOpt,
  PVDCalc.Materials,
  PVDCalc.BergReactive,
  PVDCalc.TargetBCA,
  PVDCalc.Geometry,
  PVDCalc.TransportMC,
  PVDCalc.GpuTransport,
  PVDCalc.SheathBipolar,
  PVDCalc.ProjectIO,
  PVDCalc.AdsTelemetry,
  PVDCalc.LFPSO,
  PVDCalc.LammpsExport;

const
  MAX_MCP_PARTICLES = 50000000;
  MAX_MCP_GRID_DIM = 2048;
  MAX_MCP_GRID_CELLS = 1000000;
  MAX_MCP_LFPSO_POP = 200;
  MAX_MCP_LFPSO_ITERS = 500;
  MAX_MCP_SWEEP_STEPS = 2000;
  MAX_MCP_IMPACTS = 1000000;
  MAX_MCP_BLADE_SEGMENTS = 2000;
  MAX_MCP_TARGET_POINTS = 10000;

type
  TMcpPipelineOutput = record
    Project: TPvdProject;
    BergStates: TArray<TBergState>;
    Transport: TTransportResult;
    SheathResults: TArray<TSheathResult>;
    PrimarySheath: TSheathResult;
    EffectiveParticles: Int64;
    EffectiveSeed: UInt64;
    TotalElapsedMs: Double;
    DeviceUsed: string;
    GpuShaderMode: string;
    GpuError: string;
  end;

function SafeFinite(AVal: Double): Double; inline;
begin
  if IsNan(AVal) or IsInfinite(AVal) then
    Result := 0.0
  else
    Result := AVal;
end;

function CloneProjectArrays(const ASrc: TPvdProject): TPvdProject;
var
  I: Integer;
begin
  Result := ASrc;
  Result.Sources := Copy(ASrc.Sources);
  for I := 0 to High(Result.Sources) do
  begin
    UniqueString(Result.Sources[I].Name);
    UniqueString(Result.Sources[I].MaterialSymbol);
    UniqueString(Result.Sources[I].BFieldCsvPath);
  end;
  Result.MdProbes := Copy(ASrc.MdProbes);
  Result.BladeTrajectory.TimesSec := Copy(ASrc.BladeTrajectory.TimesSec);
  Result.BladeTrajectory.BladePosXMm := Copy(ASrc.BladeTrajectory.BladePosXMm);
  Result.CalibrationDatasets := Copy(ASrc.CalibrationDatasets);
  Result.FitBounds := Copy(ASrc.FitBounds);
  Result.Masks := CloneMaskSpecs(ASrc.Masks);
  Result.MaskDesign := CloneMaskDesignSettings(ASrc.MaskDesign);
end;

procedure WriteUtf8NoBom(const APath, AContent: string);
var
  ParentDir: string;
  Enc: TUTF8Encoding;
begin
  ParentDir := TPath.GetDirectoryName(APath);
  if (ParentDir <> '') and (not TDirectory.Exists(ParentDir)) then
    TDirectory.CreateDirectory(ParentDir);
  Enc := TUTF8Encoding.Create(False);
  try
    TFile.WriteAllText(APath, AContent, Enc);
  finally
    Enc.Free;
  end;
end;

procedure WriteGridCsv(const APath: string; const AData: TArray<Double>;
  AGridNx, AGridNy: Integer);
var
  SB: TStringBuilder;
  InvFS: TFormatSettings;
  Ix, Iy, Idx: Integer;
begin
  InvFS := TFormatSettings.Invariant;
  SB := TStringBuilder.Create(Integer(Min(Int64(AGridNx) * Int64(AGridNy) * 12, Int64(16 * 1024 * 1024))));
  try
    for Iy := 0 to AGridNy - 1 do
    begin
      for Ix := 0 to AGridNx - 1 do
      begin
        if Ix > 0 then
          SB.Append(',');
        Idx := Iy * AGridNx + Ix;
        if Idx <= High(AData) then
          SB.Append(Format('%.8g', [SafeFinite(AData[Idx])], InvFS))
        else
          SB.Append('0');
      end;
      SB.AppendLine;
    end;
    WriteUtf8NoBom(APath, SB.ToString);
  finally
    SB.Free;
  end;
end;

function CsvEscape(const AValue: string): string;
begin
  if (Pos(',', AValue) > 0) or (Pos('"', AValue) > 0) or
     (Pos(#10, AValue) > 0) or (Pos(#13, AValue) > 0) then
    Result := '"' + StringReplace(AValue, '"', '""', [rfReplaceAll]) + '"'
  else
    Result := AValue;
end;

function SpeciesKindToStr(AKind: TSpeciesKind): string;
begin
  case AKind of
    skTargetNeutral: Result := 'target_neutral';
    skReflectedGas:  Result := 'reflected_gas';
    skPositiveIon:   Result := 'positive_ion';
    skNegativeIon:   Result := 'negative_ion';
    skCxNeutral:     Result := 'cx_neutral';
  else
    Result := 'unknown';
  end;
end;

function CalDatasetKindToStr(AKind: TCalDatasetKind): string;
begin
  case AKind of
    cdkProfilmProfile:     Result := 'profilm_profile';
    cdkXrcxRatePoint:      Result := 'xrcx_rate_point';
    cdkReactiveHysteresis: Result := 'reactive_hysteresis';
    cdkTelemetryRun:       Result := 'telemetry_run';
  else
    Result := 'unknown';
  end;
end;

function SetpointControlIdToStr(AControl: TSetpointControlId): string;
begin
  case AControl of
    scPressureArMTorr: Result := 'pressure_Ar_mTorr';
    scLiftZMm:         Result := 'lift_z_mm';
    scDischargePowerW: Result := 'discharge_power_W';
    scIonCurrentA:     Result := 'ion_current_A';
    scBiasV:           Result := 'bias_V';
    scFlowO2Sccm:      Result := 'flow_O2_sccm';
    scFlowN2Sccm:      Result := 'flow_N2_sccm';
  else
    Result := 'unknown';
  end;
end;

function TryStrToSetpointControlId(const AStr: string; out ACtrl: TSetpointControlId): Boolean;
var
  Trimmed: string;
  C: TSetpointControlId;
begin
  Trimmed := Trim(AStr);
  for C := Low(TSetpointControlId) to High(TSetpointControlId) do
    if SameText(Trimmed, SetpointControlIdToStr(C)) then
    begin
      ACtrl := C;
      Exit(True);
    end;
  ACtrl := scPressureArMTorr;
  Result := False;
end;

function GetSetpointControlValue(const AProj: TPvdProject;
  const ABound: TSetpointControlBound): Double;
var
  SrcIdx: Integer;
begin
  SrcIdx := ABound.SourceIndex;
  if (Length(AProj.Sources) > 0) and ((SrcIdx < 0) or (SrcIdx > High(AProj.Sources))) then
    SrcIdx := 0;

  case ABound.Control of
    scPressureArMTorr: Result := AProj.Gas.PressureArMTorr;
    scLiftZMm:
      if Length(AProj.Sources) > 0 then Result := AProj.Sources[SrcIdx].Pose.LiftZMm else Result := 0.0;
    scDischargePowerW:
      if Length(AProj.Sources) > 0 then Result := AProj.Sources[SrcIdx].DischargePowerW else Result := 0.0;
    scIonCurrentA:
      if Length(AProj.Sources) > 0 then Result := AProj.Sources[SrcIdx].IonCurrentA else Result := 0.0;
    scBiasV: Result := AProj.Substrate.BiasV;
    scFlowO2Sccm: Result := AProj.Gas.FlowO2Sccm;
    scFlowN2Sccm: Result := AProj.Gas.FlowN2Sccm;
  else
    Result := 0.0;
  end;
end;

function BuildDefaultSetpointControls(const AProj: TPvdProject;
  const ATargets: TProcessSetpointTargets): TArray<TSetpointControlBound>;
var
  List: TArray<TSetpointControlBound>;
  Count, S: Integer;
  CurP, CurZ, CurI, CurW, CurB: Double;

  procedure AddBound(ACtrl: TSetpointControlId; ASrcIdx: Integer;
    AMin, AMax, AInit: Double);
  begin
    SetLength(List, Count + 1);
    List[Count].Control := ACtrl;
    List[Count].SourceIndex := ASrcIdx;
    List[Count].MinVal := AMin;
    List[Count].MaxVal := AMax;
    List[Count].InitVal := EnsureRange(AInit, AMin, AMax);
    Inc(Count);
  end;

begin
  Count := 0;
  CurP := Max(0.5, AProj.Gas.PressureArMTorr);
  AddBound(scPressureArMTorr, 0, Max(0.3, 0.25 * CurP), Max(10.0, 3.0 * CurP), CurP);

  for S := 0 to High(AProj.Sources) do
  begin
    CurZ := Max(30.0, AProj.Sources[S].Pose.LiftZMm);
    AddBound(scLiftZMm, S, Max(30.0, 0.5 * CurZ), Min(250.0, 1.8 * CurZ), CurZ);

    CurI := Max(0.1, AProj.Sources[S].IonCurrentA);
    AddBound(scIonCurrentA, S, Max(0.1, 0.3 * CurI), Max(3.0, 2.5 * CurI), CurI);

    if (ATargets.HasTargetIonToNeutral or ATargets.HasTargetDepEnergy or
        AProj.Substrate.IncludeIonBiasResputtering) and
       (AProj.Sources[S].DischargePowerW > 0.0) then
    begin
      CurW := AProj.Sources[S].DischargePowerW;
      AddBound(scDischargePowerW, S, Max(50.0, 0.4 * CurW), Max(1000.0, 2.5 * CurW), CurW);
    end;
  end;

  if AProj.Substrate.BiasMode in [bmDC, bmPulsedDC, bmRF] then
  begin
    CurB := AProj.Substrate.BiasV;
    AddBound(scBiasV, 0, Min(-200.0, CurB - 80.0), Max(50.0, CurB + 80.0), CurB);
  end;

  Result := List;
end;

function BuildNamedPvdxRelPath(const AName: string): string;
var
  S: string;
  BaseName: string;
  DotPos: Integer;
begin
  S := Trim(AName);
  if S = '' then
    raise EMCPError.Create('invalid_argument', '"name" must not be empty');
  if (Pos('\', S) > 0) or (Pos('/', S) > 0) or (Pos(':', S) > 0) or (Pos('..', S) > 0) then
    raise EMCPError.Create('invalid_argument', '"name" must not contain path separators', AName);
  if S.EndsWith('.') or S.EndsWith(' ') then
    raise EMCPError.Create('invalid_argument', '"name" must not end with a dot or space', AName);
  if not TPath.HasValidFileNameChars(S, False) then
    raise EMCPError.Create('invalid_argument', '"name" contains invalid filename characters', AName);
  DotPos := Pos('.', S);
  if DotPos > 0 then
    BaseName := UpperCase(Copy(S, 1, DotPos - 1))
  else
    BaseName := UpperCase(S);
  if (BaseName = 'CON') or (BaseName = 'PRN') or (BaseName = 'AUX') or (BaseName = 'NUL') or
     ((Length(BaseName) = 4) and (BaseName.StartsWith('COM') or BaseName.StartsWith('LPT')) and
       CharInSet(BaseName[4], ['1'..'9'])) then
    raise EMCPError.Create('invalid_argument', '"name" must not be a reserved Windows device name', AName);
  if not SameText(ExtractFileExt(S), '.pvdx') then
    S := S + '.pvdx';
  Result := TPath.Combine('projects', S);
end;

function TryResolveWorkdirRelative(AWorkDir: TWorkDir; const ARawPath: string;
  out AResolved: string): Boolean;
var
  S, Seg: string;
begin
  Result := False;
  AResolved := '';
  S := StringReplace(Trim(ARawPath), '/', '\', [rfReplaceAll]);
  if (S = '') or S.StartsWith('\') or (Pos(':', S) > 0) or (not TPath.HasValidPathChars(S, False)) then
    Exit;
  for Seg in S.Split(['\']) do
    if Seg = '..' then
      Exit;
  AResolved := AWorkDir.ResolvePath(S, False);
  Result := TFile.Exists(AResolved);
end;

procedure ResolveRelativeProjectReadFallbacks(AWorkDir: TWorkDir; var AProj: TPvdProject;
  const AProjectBaseDir: string);
var
  I: Integer;

  procedure CheckFallback(var AField: string);
  var
    S, Seg, Candidate, Fallback: string;
  begin
    S := StringReplace(Trim(AField), '/', '\', [rfReplaceAll]);
    if (S = '') or S.StartsWith('\') or (Pos(':', S) > 0) or (not TPath.HasValidPathChars(S, False)) then
      Exit;
    for Seg in S.Split(['\']) do
      if Seg = '..' then
        Exit;
    try
      Candidate := AWorkDir.ResolveProjectReadPath(AProjectBaseDir, S);
    except
      on EMCPError do
        Candidate := '';
    end;
    if (Candidate <> '') and TFile.Exists(Candidate) then
      Exit;
    if TryResolveWorkdirRelative(AWorkDir, S, Fallback) then
      AField := Fallback;
  end;

begin
  if SameText(ExcludeTrailingPathDelimiter(AProjectBaseDir), AWorkDir.Root) then
    Exit;
  for I := 0 to High(AProj.Sources) do
    if AProj.Sources[I].UseImportedBField then
      CheckFallback(AProj.Sources[I].BFieldCsvPath);
  for I := 0 to High(AProj.CalibrationDatasets) do
    if AProj.CalibrationDatasets[I].Enabled then
    begin
      CheckFallback(AProj.CalibrationDatasets[I].FilePath);
      CheckFallback(AProj.CalibrationDatasets[I].TelemetryLogPath);
      CheckFallback(AProj.CalibrationDatasets[I].RecipePath);
    end;
end;

procedure LoadAndPrepareProject(const AParams: TJSONObject; AWorkDir: TWorkDir;
  out AProj: TPvdProject; out ABaseDir: string);
var
  HasProj, HasPath: Boolean;
  ProjObj: TJSONObject;
  PathArg, FullPath: string;
begin
  HasProj := JSONArgs.Has(AParams, 'project');
  HasPath := JSONArgs.Has(AParams, 'project_path');
  if HasProj = HasPath then
    raise EMCPError.Create('invalid_argument', 'Provide exactly one of "project" or "project_path"');

  if HasProj then
  begin
    ProjObj := JSONArgs.ReqObj(AParams, 'project');
    try
      AProj := LoadProjectFromJsonObject(ProjObj);
    except
      on E: Exception do
        raise EMCPError.Create('invalid_project', 'Invalid project JSON: ' + E.Message, E.Message);
    end;
    ABaseDir := AWorkDir.Root;
  end
  else
  begin
    PathArg := JSONArgs.ReqStr(AParams, 'project_path');
    FullPath := AWorkDir.ResolvePath(PathArg, False);
    if not TFile.Exists(FullPath) then
      raise EMCPError.Create('not_found', 'Project file not found: ' + PathArg, FullPath);
    try
      AProj := LoadProjectFromFile(FullPath);
    except
      on E: Exception do
        raise EMCPError.Create('invalid_project', 'Failed to load project: ' + E.Message, FullPath);
    end;
    ABaseDir := TPath.GetDirectoryName(FullPath);
    ResolveRelativeProjectReadFallbacks(AWorkDir, AProj, ABaseDir);
  end;
end;

procedure ValidateProjectOrRaise(const AProj: TPvdProject);
var
  Errors: TArray<string>;
  Err, Joined: string;
begin
  if ValidateProject(AProj, Errors) then
    Exit;
  Joined := String.Join('; ', Errors);
  for Err in Errors do
    if ContainsText(Err, 'source_kind_not_implemented') then
      raise EMCPError.Create('source_kind_not_implemented',
        'Evaporator source kind is not implemented in v1', Joined);
  raise EMCPError.Create('invalid_project', Joined, Joined);
end;

procedure LoadProjectMaterialsOrRaise(const AProj: TPvdProject; out AMats: TArray<TMaterialEntry>);
var
  MatLib: TMaterialLibrary;
  I: Integer;
begin
  SetLength(AMats, Length(AProj.Sources));
  MatLib := TMaterialLibrary.Create;
  try
    MatLib.LoadFromFile(ResolveDataFilePath('materials.json'));
    for I := 0 to High(AProj.Sources) do
      if not MatLib.FindBySymbol(AProj.Sources[I].MaterialSymbol, AMats[I]) then
        raise EMCPError.Create('invalid_project',
          Format('Unknown material symbol "%s" on source %d',
            [AProj.Sources[I].MaterialSymbol, I]));
  finally
    MatLib.Free;
  end;
end;

function ParseOptionalPositiveParticles(const AParams: TJSONObject; const AKey: string): Int64;
begin
  Result := 0;
  if not JSONArgs.Has(AParams, AKey) then
    Exit;
  Result := JSONArgs.OptInt64(AParams, AKey, 0);
  if Result <= 0 then
    raise EMCPError.Create('invalid_argument', Format('"%s" must be positive', [AKey]));
  if Result > MAX_MCP_PARTICLES then
    raise EMCPError.Create('invalid_argument',
      Format('"%s" exceeds maximum allowed limit (%d)', [AKey, MAX_MCP_PARTICLES]));
end;

function ParseOptionalSeed(const AParams: TJSONObject; out AHasSeed: Boolean): UInt64;
begin
  AHasSeed := JSONArgs.Has(AParams, 'seed');
  if AHasSeed then
    Result := JSONArgs.OptUInt64(AParams, 'seed', 0)
  else
    Result := 0;
end;

function ParseJobSeed(const AParams: TJSONObject): Int64;
begin
  if JSONArgs.Has(AParams, 'seed') then
  begin
    Result := JSONArgs.OptInt64(AParams, 'seed', 0);
    if Result <= 0 then
      raise EMCPError.Create('invalid_argument', '"seed" must be positive');
  end
  else
    Result := DrawPositiveSeedFromGuid;
end;

function ParseOptionalWritePath(const AParams: TJSONObject; const AKey: string;
  AWorkDir: TWorkDir): string;
var
  Raw: string;
begin
  Raw := Trim(JSONArgs.OptStr(AParams, AKey, ''));
  if Raw <> '' then
    Result := AWorkDir.ResolvePath(Raw, True)
  else
    Result := '';
end;

procedure ApplyLfpsoOverrides(const AParams: TJSONObject; var AProj: TPvdProject;
  AAllowTolerance: Boolean);
var
  PopOverride, ItersOverride: Integer;
  TolOverride: Double;
begin
  if JSONArgs.Has(AParams, 'population') then
  begin
    PopOverride := JSONArgs.ReqInt(AParams, 'population');
    if (PopOverride <= 0) or (PopOverride > MAX_MCP_LFPSO_POP) then
      raise EMCPError.Create('invalid_argument',
        Format('"population" must be in [1..%d]', [MAX_MCP_LFPSO_POP]));
    AProj.Lfpso.Population := PopOverride;
  end;
  if JSONArgs.Has(AParams, 'iterations') then
  begin
    ItersOverride := JSONArgs.ReqInt(AParams, 'iterations');
    if (ItersOverride <= 0) or (ItersOverride > MAX_MCP_LFPSO_ITERS) then
      raise EMCPError.Create('invalid_argument',
        Format('"iterations" must be in [1..%d]', [MAX_MCP_LFPSO_ITERS]));
    AProj.Lfpso.MaxIterations := ItersOverride;
  end;
  if AAllowTolerance and JSONArgs.Has(AParams, 'tolerance') then
  begin
    TolOverride := JSONArgs.ReqFloat(AParams, 'tolerance');
    if TolOverride < 0.0 then
      raise EMCPError.Create('invalid_argument', '"tolerance" must be non-negative');
    AProj.Lfpso.Tolerance := TolOverride;
  end;
end;

function ResolveDeviceGpuChoice(const AParams: TJSONObject; AProjectUseGpu: Boolean;
  out ADemandGpu: Boolean): Boolean;
var
  DevStr, AdapterName, GpuErr: string;
begin
  DevStr := LowerCase(Trim(JSONArgs.OptStr(AParams, 'device', 'project')));
  if (DevStr = '') or (DevStr = 'project') then
  begin
    ADemandGpu := False;
    Result := AProjectUseGpu;
  end
  else if DevStr = 'cpu' then
  begin
    ADemandGpu := False;
    Result := False;
  end
  else if DevStr = 'auto' then
  begin
    ADemandGpu := False;
    Result := True;
  end
  else if DevStr = 'gpu' then
  begin
    ADemandGpu := True;
    Result := True;
    if not TGpuTransportEvaluator.Available(AdapterName, GpuErr) then
      raise EMCPError.Create('gpu_unavailable',
        'Requested GPU transport is unavailable: ' + GpuErr, GpuErr);
  end
  else
    raise EMCPError.Create('invalid_argument',
      'device must be one of: project, auto, cpu, gpu', DevStr);
end;

function MakeBergInputForSource(const AProject: TPvdProject;
  const ASrc: TPvdSourceProject; const AMat: TMaterialEntry): TBergInput;
begin
  Result := Default(TBergInput);
  Result.Target := AMat;
  Result.TargetAreaMm2 := Pi * Sqr(ASrc.Pose.TargetRadiusMm);
  Result.WallAreaMm2 := AProject.Chamber.WallAreaMm2;
  Result.PumpSpeedLps := AProject.Gas.PumpSpeedLps;
  Result.IonCurrentA := ASrc.IonCurrentA;
  Result.GasTempK := AProject.Gas.GasTempK;
  Result.FlowO2Sccm := AProject.Gas.FlowO2Sccm;
  Result.FlowN2Sccm := AProject.Gas.FlowN2Sccm;
  Result.OxideOverNitrideDisplacementRate := AProject.Reactive.OxideOverNitrideDisplacementRate;
  Result.AlphaTargetO2 := AProject.Reactive.AlphaTargetO2;
  Result.AlphaWallO2 := AProject.Reactive.AlphaWallO2;
  Result.AlphaTargetN2 := AProject.Reactive.AlphaTargetN2;
  Result.AlphaWallN2 := AProject.Reactive.AlphaWallN2;
  Result.YieldVoltageExp := AProject.Reactive.YieldVoltageExp;
end;

function ComputeProbeMetalFlux(const AProbe: TProbeEad3D;
  AFallbackMeanFlux: Double): Double;
var
  S: Integer;
begin
  Result := 0.0;
  for S := 0 to High(AProbe.Species) do
    if IsDepositingMetalSpecies(AProbe.Species[S].Kind, AProbe.Species[S].SpeciesName) then
      Result := Result + AProbe.Species[S].FluxMm2S;
  if Result <= 0.0 then
    Result := AFallbackMeanFlux;
end;

procedure ExecuteForwardPipeline(const AProj: TPvdProject; const AMats: TArray<TMaterialEntry>;
  AParticlesOverride: Int64; AHasSeedOverride: Boolean; ASeedOverride: UInt64;
  AUseGpu: Boolean; out AOut: TMcpPipelineOutput);
var
  Stopwatch: TStopwatch;
  BergInputs: TArray<TBergInput>;
  TransportCfg: TTransportConfig;
  SheathIn: TSheathInput;
  I, P, NumSources, NumProbes: Integer;
  PressureArPa, PressureO2Pa, PressureN2Pa: Double;
  TotalPowerW, MeanMetalFlux, ProbeMetalFlux: Double;
  SheathSeed: UInt64;
begin
  AOut := Default(TMcpPipelineOutput);
  Stopwatch := TStopwatch.StartNew;

  NumSources := Length(AProj.Sources);
  SetLength(AOut.BergStates, NumSources);
  if AProj.Reactive.Enabled then
  begin
    SetLength(BergInputs, NumSources);
    for I := 0 to NumSources - 1 do
      BergInputs[I] := MakeBergInputForSource(AProj, AProj.Sources[I], AMats[I]);

    if (AProj.SourceMode = srmCosputter) and (NumSources > 1) then
      SolveBergCosputterSteadyState(BergInputs, AOut.BergStates,
        AProj.Reactive.InitThetaO, AProj.Reactive.InitThetaN)
    else
      for I := 0 to NumSources - 1 do
        AOut.BergStates[I] := SolveBergSteadyState(BergInputs[I],
          AProj.Reactive.InitThetaO, AProj.Reactive.InitThetaN);
  end
  else
  begin
    for I := 0 to NumSources - 1 do
      AOut.BergStates[I] := BuildNonReactiveSourceState(AMats[I],
        AProj.Sources[I].IonCurrentA, AProj.Sources[I].DischargePowerW, True);
  end;

  PressureArPa := MTorrToPa(AProj.Gas.PressureArMTorr);
  if AProj.Gas.PressureO2MTorr > 0.0 then
    PressureO2Pa := MTorrToPa(AProj.Gas.PressureO2MTorr)
  else if AProj.Reactive.Enabled and (NumSources > 0) then
    PressureO2Pa := AOut.BergStates[0].PartialPressureO2Pa
  else
    PressureO2Pa := 0.0;

  if AProj.Gas.PressureN2MTorr > 0.0 then
    PressureN2Pa := MTorrToPa(AProj.Gas.PressureN2MTorr)
  else if AProj.Reactive.Enabled and (NumSources > 0) then
    PressureN2Pa := AOut.BergStates[0].PartialPressureN2Pa
  else
    PressureN2Pa := 0.0;

  TransportCfg := Default(TTransportConfig);
  TransportCfg.Geometry := AProj.Chamber;
  TransportCfg.Geometry.Masks := BuildCompiledProjectMasks(AProj);
  if AProj.Substrate.WidthXMm > 0.0 then
    TransportCfg.Geometry.SubstrateWidthXMm := AProj.Substrate.WidthXMm;
  if AProj.Substrate.WidthYMm > 0.0 then
    TransportCfg.Geometry.SubstrateWidthYMm := AProj.Substrate.WidthYMm;
  if AProj.Substrate.HolderAreaMm2 > 0.0 then
    TransportCfg.Geometry.HolderAreaMm2 := AProj.Substrate.HolderAreaMm2;

  TransportCfg.SourceMode := AProj.SourceMode;
  SetLength(TransportCfg.Sources, NumSources);
  for I := 0 to NumSources - 1 do
  begin
    TransportCfg.Sources[I].Pose := AProj.Sources[I].Pose;
    TransportCfg.Sources[I].Material := AMats[I];
    if AProj.Sources[I].UseImportedBField then
    begin
      try
        TransportCfg.Sources[I].Racetrack := LoadBFieldCsvToRacetrack(
          AProj.Sources[I].BFieldCsvPath, AProj.Sources[I].Pose.TargetRadiusMm);
      except
        on E: EPvdFormatError do
          raise EMCPError.Create('unsupported_format', E.Message, AProj.Sources[I].BFieldCsvPath);
        on E: Exception do
          raise EMCPError.Create('invalid_project',
            Format('Failed to load sources[%d].b_field_csv_path: %s', [I, E.Message]),
            AProj.Sources[I].BFieldCsvPath);
      end;
    end
    else
      TransportCfg.Sources[I].Racetrack := CreateGaussianRacetrack(
        AProj.Sources[I].Pose.TargetRadiusMm,
        AProj.Sources[I].RacetrackR0Mm,
        AProj.Sources[I].RacetrackSigmaRMm);
    TransportCfg.Sources[I].IonCurrentA := AProj.Sources[I].IonCurrentA;
    TransportCfg.Sources[I].BergState := AOut.BergStates[I];
    TransportCfg.Sources[I].NegIonYieldOverride := AProj.Sources[I].NegIonYieldOverride;
  end;

  TransportCfg.SubstrateMotion := AProj.Substrate.Motion;
  TransportCfg.StaticFilterMode := AProj.Simulation.StaticFilterMode;
  TransportCfg.PressureArPa := PressureArPa;
  TransportCfg.PressureO2Pa := PressureO2Pa;
  TransportCfg.PressureN2Pa := PressureN2Pa;
  TransportCfg.GasTempK := AProj.Gas.GasTempK;
  TransportCfg.RarefactionAlpha := AProj.Gas.RarefactionAlpha;
  TransportCfg.Potential := AProj.Simulation.Potential;
  TransportCfg.ChiMinDeg := AProj.Simulation.ChiMinDeg;
  TransportCfg.GridNx := AProj.Simulation.GridNx;
  TransportCfg.GridNy := AProj.Simulation.GridNy;
  if AParticlesOverride > 0 then
    TransportCfg.NumParticles := AParticlesOverride
  else
    TransportCfg.NumParticles := AProj.Simulation.NumParticles;
  TransportCfg.DepositionTimeSec := AProj.Simulation.DepositionTimeSec;
  TransportCfg.IncludeResputtering := AProj.Substrate.IncludeResputtering;
  PopulateTransportSubstrateEtchConfig(AProj, TransportCfg);
  TransportCfg.RecordBladePackets := AProj.Simulation.RecordBladePackets;
  TransportCfg.UseTimeSlicedBlade := AProj.Simulation.UseTimeSlicedBlade;
  TransportCfg.BladeTrajectory := AProj.BladeTrajectory;
  TransportCfg.ShutterTrajectory := AProj.ShutterTrajectory;
  TransportCfg.HolderTrajectory := AProj.HolderTrajectory;
  TransportCfg.MdProbes := AProj.MdProbes;
  if AHasSeedOverride then
    TransportCfg.Seed := ASeedOverride
  else
    TransportCfg.Seed := AProj.Simulation.Seed;
  TransportCfg.NumThreads := AProj.Simulation.NumThreads;

  AOut.Project := AProj;
  AOut.EffectiveParticles := TransportCfg.NumParticles;
  AOut.EffectiveSeed := TransportCfg.Seed;
  AOut.Transport := RunTransportAuto(TransportCfg, AUseGpu, AOut.DeviceUsed, AOut.GpuError);
  if StartsText('GPU:', AOut.DeviceUsed) then
    AOut.GpuShaderMode := TGpuTransportEvaluator.ShaderMode
  else
    AOut.GpuShaderMode := '';

  TotalPowerW := 0.0;
  for I := 0 to NumSources - 1 do
  begin
    if AProj.Sources[I].DischargePowerW > 0.0 then
      TotalPowerW := TotalPowerW + AProj.Sources[I].DischargePowerW
    else
      TotalPowerW := TotalPowerW + AProj.Sources[I].IonCurrentA * AOut.BergStates[I].DischargeVoltageV;
  end;

  if AProj.Substrate.IncludeIonBiasResputtering and (NumSources > 0) then
    ApplySheathResputteringForProject(AProj, AMats, TotalPowerW,
      PressureArPa, PressureO2Pa, PressureN2Pa, AOut.Transport);

  SheathIn := Default(TSheathInput);
  SheathIn.BiasMode := AProj.Substrate.BiasMode;
  SheathIn.BiasV := AProj.Substrate.BiasV;
  SheathIn.BiasOffV := AProj.Substrate.BiasOffV;
  SheathIn.BiasFreqKHz := AProj.Substrate.BiasFreqKHz;
  SheathIn.BiasDuty := AProj.Substrate.BiasDuty;
  SheathIn.IsInsulating := AProj.Substrate.IsInsulating;
  SheathIn.SubThicknessMm := AProj.Substrate.ThicknessMm;
  SheathIn.SubEpsilonR := AProj.Substrate.EpsilonR;
  SheathIn.HolderAreaMm2 := AProj.Substrate.HolderAreaMm2;
  if SheathIn.HolderAreaMm2 <= 0.0 then
    SheathIn.HolderAreaMm2 := AProj.Chamber.HolderAreaMm2;
  SheathIn.WallAreaMm2 := AProj.Chamber.WallAreaMm2;
  SheathIn.PlasmaVp0V := AProj.Plasma.Vp0V;
  SheathIn.RfVpAmplitudeV := AProj.Plasma.RfVpAmplitudeV;
  SheathIn.ElectronTempEv := AProj.Plasma.ElectronTempEv;
  SheathIn.NiScale := AProj.Plasma.NiScale;
  SheathIn.MetalIonFrac := AProj.Plasma.MetalIonFrac;
  SheathIn.DissocO2Frac := AProj.Plasma.DissocO2Frac;
  SheathIn.DissocN2Frac := AProj.Plasma.DissocN2Frac;
  SheathIn.PressureArPa := PressureArPa;
  SheathIn.PressureO2Pa := PressureO2Pa;
  SheathIn.PressureN2Pa := PressureN2Pa;
  SheathIn.GasTempK := AProj.Gas.GasTempK;
  SheathIn.DischargePowerW := TotalPowerW;
  if NumSources > 0 then
  begin
    SheathIn.LiftDMm := AProj.Sources[0].Pose.LiftZMm;
    SheathIn.TargetMassAmu := AMats[0].MassAmu;
  end;

  MeanMetalFlux := ComputeMeanSubstrateMetalFlux(AOut.Transport);
  NumProbes := Length(AOut.Transport.Probe3DEad);
  if NumProbes > 0 then
  begin
    SetLength(AOut.SheathResults, NumProbes);
    for P := 0 to NumProbes - 1 do
    begin
      if NumSources > 0 then
        SheathIn.RadialOffsetMm := Hypot(
          AOut.Transport.Probe3DEad[P].XMm - AProj.Sources[0].Pose.CenterXMm,
          AOut.Transport.Probe3DEad[P].YMm - AProj.Sources[0].Pose.CenterYMm);
      ProbeMetalFlux := ComputeProbeMetalFlux(AOut.Transport.Probe3DEad[P], MeanMetalFlux);
      SheathSeed := DeriveStreamSeed(TransportCfg.Seed, UInt64(P + 1));
      AOut.SheathResults[P] := SolveBipolarSheath(SheathIn, ProbeMetalFlux, SheathSeed);
      ApplySheathToProbeEad(AOut.SheathResults[P], AOut.Transport.Probe3DEad[P]);
    end;
    AOut.PrimarySheath := AOut.SheathResults[0];
  end
  else
  begin
    SheathIn.RadialOffsetMm := 0.0;
    AOut.PrimarySheath := SolveBipolarSheath(SheathIn, MeanMetalFlux, TransportCfg.Seed);
  end;

  Stopwatch.Stop;
  AOut.TotalElapsedMs := Stopwatch.Elapsed.TotalMilliseconds;
end;

function BuildSheathFlagsJson(AFlags: TSheathDiagnosticFlags): TJSONArray;
begin
  Result := TJSONArray.Create;
  if sfInsulatingDcClamped in AFlags then
    Result.Add('insulating_dc_clamped');
  if sfGlobalAnodeLock in AFlags then
    Result.Add('global_anode_lock');
  if sfElectronSheathActive in AFlags then
    Result.Add('electron_sheath_active');
end;

function BuildSheathJsonObject(const ASheath: TSheathResult): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.AddPair('effective_Vp_V', JSONArgs.SafeNum(ASheath.EffectiveVpV));
  Result.AddPair('effective_surf_V', JSONArgs.SafeNum(ASheath.EffectiveSurfV));
  Result.AddPair('sheath_drop_V', JSONArgs.SafeNum(ASheath.SheathDropV));
  Result.AddPair('sheath_thickness_mm', JSONArgs.SafeNum(ASheath.SheathThicknessMm));
  Result.AddPair('ion_to_neutral_ratio', JSONArgs.SafeNum(ASheath.IonToNeutralRatio));
  Result.AddPair('electron_heating_Wcm2', JSONArgs.SafeNum(ASheath.ElectronHeatingWCm2));
  Result.AddPair('diagnostic_flags', BuildSheathFlagsJson(ASheath.Flags));
end;

function BuildBergJsonObject(const AState: TBergState): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.AddPair('theta_t_O', JSONArgs.SafeNum(AState.ThetaTargetO));
  Result.AddPair('theta_t_N', JSONArgs.SafeNum(AState.ThetaTargetN));
  Result.AddPair('theta_w_O', JSONArgs.SafeNum(AState.ThetaWallO));
  Result.AddPair('theta_w_N', JSONArgs.SafeNum(AState.ThetaWallN));
  Result.AddPair('p_O2_Pa', JSONArgs.SafeNum(AState.PartialPressureO2Pa));
  Result.AddPair('p_N2_Pa', JSONArgs.SafeNum(AState.PartialPressureN2Pa));
  Result.AddPair('V_d', JSONArgs.SafeNum(AState.DischargeVoltageV));
  Result.AddPair('residual_norm', JSONArgs.SafeNum(AState.ResidualNorm));
end;

function SampleGridBilinear(const AMap: TArray<Double>; ANx, ANy: Integer;
  AWidthXMm, AWidthYMm, AXMm, AYMm: Double): Double;
var
  Fx, Fy, Tx, Ty, V00, V10, V01, V11: Double;
  X0, Y0, X1, Y1: Integer;
begin
  if (ANx <= 0) or (ANy <= 0) or (Length(AMap) <> ANx * ANy) or
     (AWidthXMm <= 0.0) or (AWidthYMm <= 0.0) then
    Exit(0.0);

  Fx := (AXMm + 0.5 * AWidthXMm) * (ANx / AWidthXMm) - 0.5;
  Fy := (AYMm + 0.5 * AWidthYMm) * (ANy / AWidthYMm) - 0.5;
  X0 := Floor(Fx);
  Y0 := Floor(Fy);
  Tx := Fx - X0;
  Ty := Fy - Y0;
  if X0 < 0 then begin X0 := 0; Tx := 0.0; end
  else if X0 >= ANx - 1 then begin X0 := ANx - 1; Tx := 0.0; end;
  if Y0 < 0 then begin Y0 := 0; Ty := 0.0; end
  else if Y0 >= ANy - 1 then begin Y0 := ANy - 1; Ty := 0.0; end;
  X1 := Min(ANx - 1, X0 + 1);
  Y1 := Min(ANy - 1, Y0 + 1);

  V00 := AMap[Y0 * ANx + X0];
  V10 := AMap[Y0 * ANx + X1];
  V01 := AMap[Y1 * ANx + X0];
  V11 := AMap[Y1 * ANx + X1];

  Result := (1.0 - Ty) * ((1.0 - Tx) * V00 + Tx * V10) +
            Ty * ((1.0 - Tx) * V01 + Tx * V11);
end;

function CompoundSpecToJson(const ASpec: TCompoundSpec): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.AddPair('formula', ASpec.Formula);
  Result.AddPair('metal_stoich_x', JSONArgs.SafeNum(ASpec.MetalStoichX));
  Result.AddPair('reactive_stoich_y', JSONArgs.SafeNum(ASpec.ReactiveStoichY));
  Result.AddPair('density_g_cm3', JSONArgs.SafeNum(ASpec.DensityGcm3));
  Result.AddPair('surface_binding_ev', JSONArgs.SafeNum(ASpec.SurfaceBindingEv));
  Result.AddPair('sputter_yield_500ev', JSONArgs.SafeNum(ASpec.SputterYieldAt500eV));
  Result.AddPair('gamma_see', JSONArgs.SafeNum(ASpec.GammaSEE));
  Result.AddPair('discharge_voltage_v', JSONArgs.SafeNum(ASpec.DischargeVoltageV));
  Result.AddPair('alpha_target', JSONArgs.SafeNum(ASpec.AlphaTarget));
  Result.AddPair('alpha_wall', JSONArgs.SafeNum(ASpec.AlphaWall));
  Result.AddPair('neg_ion_species', ASpec.NegIonSpecies);
  Result.AddPair('neg_ion_yield', JSONArgs.SafeNum(ASpec.NegIonYield));
end;

function MaterialEntryToJson(const AEntry: TMaterialEntry): TJSONObject;
var
  CompArr: TJSONArray;
  CompObj: TJSONObject;
  I: Integer;
begin
  Result := TJSONObject.Create;
  try
    Result.AddPair('symbol', AEntry.Symbol);
    Result.AddPair('atomic_number_z', TJSONNumber.Create(AEntry.AtomicNumberZ));
    Result.AddPair('mass_amu', JSONArgs.SafeNum(AEntry.MassAmu));
    Result.AddPair('density_g_cm3', JSONArgs.SafeNum(AEntry.DensityGcm3));
    Result.AddPair('surface_binding_ev', JSONArgs.SafeNum(AEntry.SurfaceBindingEv));
    Result.AddPair('metallic_yield_500ev', JSONArgs.SafeNum(AEntry.MetallicYieldAt500eV));
    Result.AddPair('gamma_see', JSONArgs.SafeNum(AEntry.GammaSEE));
    Result.AddPair('metallic_voltage_v', JSONArgs.SafeNum(AEntry.MetallicVoltageV));
    Result.AddPair('is_gas', TJSONBool.Create(AEntry.IsGas));
    Result.AddPair('is_compound_target', TJSONBool.Create(AEntry.IsCompoundTarget));

    CompArr := TJSONArray.Create;
    Result.AddPair('components', CompArr);
    for I := 0 to High(AEntry.Components) do
    begin
      CompObj := TJSONObject.Create;
      CompArr.AddElement(CompObj);
      CompObj.AddPair('symbol', AEntry.Components[I].Symbol);
      CompObj.AddPair('atomic_number_z', TJSONNumber.Create(AEntry.Components[I].AtomicNumberZ));
      CompObj.AddPair('mass_amu', JSONArgs.SafeNum(AEntry.Components[I].MassAmu));
      CompObj.AddPair('fraction', JSONArgs.SafeNum(AEntry.Components[I].Fraction));
      CompObj.AddPair('surface_binding_ev', JSONArgs.SafeNum(AEntry.Components[I].SurfaceBindingEv));
    end;
    Result.AddPair('oxide', CompoundSpecToJson(AEntry.Oxide));
    Result.AddPair('nitride', CompoundSpecToJson(AEntry.Nitride));
  except
    Result.Free;
    raise;
  end;
end;

procedure PrevalidateCalibrationDatasetsOrRaise(const AProj: TPvdProject);
var
  I: Integer;
  DS: TCalibrationDatasetSpec;
  Prof: TProfilmProfile;
  XrcxSum: TXrcxSummary;
  MatKey: string;
  ThickA: Double;
begin
  for I := 0 to High(AProj.CalibrationDatasets) do
  begin
    DS := AProj.CalibrationDatasets[I];
    if not DS.Enabled then
      Continue;
    if (DS.Kind in [cdkProfilmProfile, cdkXrcxRatePoint, cdkReactiveHysteresis]) and
       (Trim(DS.FilePath) = '') then
      raise EMCPError.Create('invalid_project',
        Format('calibration_datasets[%d].file_path must not be empty', [I]));
    if (DS.Kind = cdkTelemetryRun) and
       (Trim(DS.FilePath) = '') and (Trim(DS.TelemetryLogPath) = '') then
      raise EMCPError.Create('invalid_project',
        Format('calibration_datasets[%d] telemetry_run requires file_path or telemetry_log_path', [I]));

    try
      if Trim(DS.RecipePath) <> '' then
        LoadAdsRecipeAuto(DS.RecipePath);
      if Trim(DS.TelemetryLogPath) <> '' then
        LoadAdsTelemetryFile(DS.TelemetryLogPath, DS.GasMfc1, DS.GasMfc4, 0.0, DS.PsuChannel);

      case DS.Kind of
        cdkProfilmProfile:
          begin
            Prof := LoadProfilmAsciiProfile(DS.FilePath);
            if Length(Prof.Points) = 0 then
              raise EMCPError.Create('invalid_project',
                Format('calibration_datasets[%d] profile has no points', [I]), DS.FilePath);
          end;
        cdkXrcxRatePoint:
          begin
            XrcxSum := LoadXrcxThicknessSummary(DS.FilePath);
            MatKey := Trim(DS.TargetLayerMaterial);
            if (MatKey = '') and (Length(AProj.Sources) > 0) then
              MatKey := AProj.Sources[0].MaterialSymbol;
            ThickA := SelectXrcxLayerThicknessAngstrom(XrcxSum, MatKey, True);
            if ThickA <= 0.0 then
              ThickA := SelectXrcxLayerThicknessAngstrom(XrcxSum, MatKey, False);
            if ThickA <= 0.0 then
              raise EMCPError.Create('optimizer_error',
                Format('No layer matching "%s" found in XRCX file: %s', [MatKey, DS.FilePath]),
                DS.FilePath);
          end;
        cdkReactiveHysteresis:
          ExtractReactiveHysteresisPoints(DS.FilePath,
            (DS.GasMfc1 = gcrN2) or (DS.GasMfc4 = gcrN2));
        cdkTelemetryRun:
          if Trim(DS.TelemetryLogPath) = '' then
            LoadAdsTelemetryFile(DS.FilePath, DS.GasMfc1, DS.GasMfc4, 0.0, DS.PsuChannel);
      end;
    except
      on E: EMCPError do
        raise;
      on E: EPvdFormatError do
        raise EMCPError.Create('unsupported_format', E.Message, DS.FilePath);
      on E: EFileNotFoundException do
        raise EMCPError.Create('not_found', E.Message, DS.FilePath);
      on E: Exception do
        raise EMCPError.Create('invalid_project', E.Message, DS.FilePath);
    end;
  end;
end;

function ExecuteDescribeServer(ARegistry: TToolRegistry; AWorkDir: TWorkDir): TJSONObject;
const
  ERROR_CODES: array[0..18] of string = (
    'invalid_argument', 'invalid_request', 'tool_not_found',
    'path_outside_workdir', 'inbox_readonly', 'not_found',
    'already_exists', 'invalid_project', 'source_kind_not_implemented',
    'unsupported_format', 'gpu_unavailable', 'optimizer_error',
    'too_many_jobs', 'job_unknown', 'job_not_finished',
    'job_failed', 'job_cancelled', 'server_stopping', 'internal'
  );
var
  ServerObj, UnitsObj, MatsObj, LimitsObj, WorkObj: TJSONObject;
  PresetsArr, SymArr, AllowArr, FitArr, CtrlArr, ErrArr: TJSONArray;
  GpuName, GpuErr, Root: string;
  GpuOk: Boolean;
  GpuEval: TGpuTransportEvaluator;
  MatLib: TMaterialLibrary;
  Symbols: TArray<string>;
  I: Integer;
  FP: TFitParamId;
  SC: TSetpointControlId;
begin
  GpuOk := TGpuTransportEvaluator.Available(GpuName, GpuErr);
  if GpuOk and (TGpuTransportEvaluator.ShaderMode = '') then
  begin
    try
      GpuEval := TGpuTransportEvaluator.Create;
      try
        GpuName := GpuEval.AdapterName;
      finally
        GpuEval.Free;
      end;
    except
      on E: Exception do
      begin
        GpuOk := False;
        GpuErr := E.Message;
      end;
    end;
  end;

  MatLib := TMaterialLibrary.Create;
  try
    MatLib.LoadFromFile(ResolveDataFilePath('materials.json'));
    Symbols := MatLib.ListSymbols;
  finally
    MatLib.Free;
  end;

  Result := TJSONObject.Create;
  try
    ServerObj := TJSONObject.Create;
    Result.AddPair('server', ServerObj);
    ServerObj.AddPair('name', PVDCALC_SERVER_NAME);
    ServerObj.AddPair('version', PVDCALC_SERVER_VERSION);
    ServerObj.AddPair('protocol_version', MCP_PROTOCOL_VERSION);
    ServerObj.AddPair('engine', 'Pure Delphi 13 Win64 + D3D11 HLSL');
    if GpuOk then
    begin
      ServerObj.AddPair('gpu', GpuName);
      ServerObj.AddPair('gpu_shader', TGpuTransportEvaluator.ShaderMode);
      ServerObj.AddPair('gpu_self_check_thickness_rmse',
        JSONArgs.FiniteOrNull(TGpuTransportEvaluator.SelfCheckError));
      ServerObj.AddPair('gpu_self_check_energy_rel_diff',
        JSONArgs.FiniteOrNull(TGpuTransportEvaluator.SelfCheckEnergyError));
    end
    else
    begin
      ServerObj.AddPair('gpu', TJSONNull.Create);
      ServerObj.AddPair('gpu_shader', TJSONNull.Create);
      ServerObj.AddPair('gpu_self_check_thickness_rmse', TJSONNull.Create);
      ServerObj.AddPair('gpu_self_check_energy_rel_diff', TJSONNull.Create);
      ServerObj.AddPair('gpu_error', GpuErr);
    end;

    UnitsObj := TJSONObject.Create;
    Result.AddPair('units', UnitsObj);
    UnitsObj.AddPair('schema', 'canonical_mm_A_eV_V');
    UnitsObj.AddPair('length', 'mm');
    UnitsObj.AddPair('thickness', 'A');
    UnitsObj.AddPair('rate', 'A/s');
    UnitsObj.AddPair('energy', 'eV');
    UnitsObj.AddPair('potential', 'V');
    UnitsObj.AddPair('current', 'A');
    UnitsObj.AddPair('pressure', 'mTorr');
    UnitsObj.AddPair('flow', 'sccm');
    UnitsObj.AddPair('temperature', 'K');
    UnitsObj.AddPair('angle', 'rad');
    UnitsObj.AddPair('flux', 'atoms/(mm^2*s)');

    PresetsArr := TJSONArray.Create;
    Result.AddPair('presets', PresetsArr);
    PresetsArr.Add('default_ads');

    MatsObj := TJSONObject.Create;
    Result.AddPair('materials', MatsObj);
    MatsObj.AddPair('count', TJSONNumber.Create(Length(Symbols)));
    SymArr := TJSONArray.Create;
    MatsObj.AddPair('symbols', SymArr);
    for I := 0 to High(Symbols) do
      SymArr.Add(Symbols[I]);

    LimitsObj := TJSONObject.Create;
    Result.AddPair('limits', LimitsObj);
    LimitsObj.AddPair('max_queued_jobs', TJSONNumber.Create(MAX_QUEUED_JOBS));
    LimitsObj.AddPair('def_job_wait_s', TJSONNumber.Create(DEF_JOB_WAIT_S));
    LimitsObj.AddPair('max_job_wait_s', TJSONNumber.Create(MAX_JOB_WAIT_S));
    LimitsObj.AddPair('journal_max_array', TJSONNumber.Create(JOURNAL_MAX_ARRAY));
    LimitsObj.AddPair('gpu_self_check_bound', JSONArgs.SafeNum(TGpuTransportEvaluator.SelfCheckBound));
    LimitsObj.AddPair('gpu_self_check_energy_bound', JSONArgs.SafeNum(TGpuTransportEvaluator.SelfCheckEnergyBound));

    WorkObj := TJSONObject.Create;
    Result.AddPair('workdir', WorkObj);
    WorkObj.AddPair('root', AWorkDir.Root);
    AllowArr := TJSONArray.Create;
    WorkObj.AddPair('allow_read', AllowArr);
    for Root in AWorkDir.AllowReadRoots do
      AllowArr.Add(Root);
    WorkObj.AddPair('inbox_readonly', TJSONBool.Create(True));

    FitArr := TJSONArray.Create;
    Result.AddPair('fit_parameters', FitArr);
    for FP := Low(TFitParamId) to High(TFitParamId) do
      FitArr.Add(FitParamIdToStr(FP));

    CtrlArr := TJSONArray.Create;
    Result.AddPair('setpoint_controls', CtrlArr);
    for SC := Low(TSetpointControlId) to High(TSetpointControlId) do
      CtrlArr.Add(SetpointControlIdToStr(SC));

    ErrArr := TJSONArray.Create;
    Result.AddPair('errors', ErrArr);
    for I := Low(ERROR_CODES) to High(ERROR_CODES) do
      ErrArr.Add(ERROR_CODES[I]);

    Result.AddPair('tools', ARegistry.Summaries);
  except
    Result.Free;
    raise;
  end;
end;

function ExecuteLoadProject(const AParams: TJSONObject; AWorkDir: TWorkDir): TJSONObject;
var
  Count: Integer;
  FullPath, SourceTag, PresetStr, Err: string;
  Proj: TPvdProject;
  Errors: TArray<string>;
  IsValid: Boolean;
  ErrArr: TJSONArray;
begin
  Count := Ord(JSONArgs.Has(AParams, 'path')) +
           Ord(JSONArgs.Has(AParams, 'name')) +
           Ord(JSONArgs.Has(AParams, 'preset'));
  if Count <> 1 then
    raise EMCPError.Create('invalid_argument', 'Provide exactly one of "path", "name", or "preset"');

  if JSONArgs.Has(AParams, 'name') then
  begin
    FullPath := AWorkDir.ResolvePath(BuildNamedPvdxRelPath(JSONArgs.ReqStr(AParams, 'name')), False);
    SourceTag := AWorkDir.RelativePath(FullPath);
  end
  else if JSONArgs.Has(AParams, 'preset') then
  begin
    PresetStr := Trim(JSONArgs.ReqStr(AParams, 'preset'));
    if (not SameText(PresetStr, 'default_ads')) and
       (not SameText(PresetStr, 'default_ads_c310')) then
      raise EMCPError.Create('not_found', 'Unknown preset: ' + PresetStr, PresetStr);
    FullPath := ResolveDataFilePath('default_ads.pvdx');
    SourceTag := 'preset:default_ads';
  end
  else
  begin
    FullPath := AWorkDir.ResolvePath(JSONArgs.ReqStr(AParams, 'path'), False);
    SourceTag := AWorkDir.RelativePath(FullPath);
  end;

  if not TFile.Exists(FullPath) then
    raise EMCPError.Create('not_found', 'Project file not found: ' + SourceTag, FullPath);

  try
    Proj := LoadProjectFromFile(FullPath);
  except
    on E: Exception do
      raise EMCPError.Create('invalid_project', 'Failed to parse project file: ' + E.Message, FullPath);
  end;

  IsValid := ValidateProject(Proj, Errors);
  Result := TJSONObject.Create;
  try
    Result.AddPair('source', SourceTag);
    Result.AddPair('valid', TJSONBool.Create(IsValid));
    ErrArr := TJSONArray.Create;
    Result.AddPair('errors', ErrArr);
    for Err in Errors do
      ErrArr.Add(Err);
    Result.AddPair('project', ProjectToJsonObject(Proj));
  except
    Result.Free;
    raise;
  end;
end;

function ExecuteSaveProject(const AParams: TJSONObject; AWorkDir: TWorkDir): TJSONObject;
var
  ProjObj: TJSONObject;
  HasPath, HasName, Overwrite, DoValidate, IsValid: Boolean;
  DestPath, Err: string;
  Proj, CheckProj: TPvdProject;
  Errors: TArray<string>;
  ErrArr: TJSONArray;
begin
  ProjObj := JSONArgs.ReqObj(AParams, 'project');
  HasPath := JSONArgs.Has(AParams, 'path');
  HasName := JSONArgs.Has(AParams, 'name');
  if HasPath = HasName then
    raise EMCPError.Create('invalid_argument', 'Provide exactly one of "path" or "name"');

  if HasName then
    DestPath := AWorkDir.ResolvePath(BuildNamedPvdxRelPath(JSONArgs.ReqStr(AParams, 'name')), True)
  else
    DestPath := AWorkDir.ResolvePath(JSONArgs.ReqStr(AParams, 'path'), True);

  Overwrite := JSONArgs.OptBool(AParams, 'overwrite', False);
  DoValidate := JSONArgs.OptBool(AParams, 'validate', True);

  try
    Proj := LoadProjectFromJsonObject(ProjObj);
  except
    on E: Exception do
      raise EMCPError.Create('invalid_project', 'Invalid project JSON: ' + E.Message, E.Message);
  end;

  IsValid := ValidateProject(Proj, Errors);
  if DoValidate then
  begin
    ValidateProjectOrRaise(Proj);
    CheckProj := CloneProjectArrays(Proj);
    ResolveRelativeProjectReadFallbacks(AWorkDir, CheckProj, TPath.GetDirectoryName(DestPath));
    AWorkDir.ValidateProjectPaths(CheckProj, TPath.GetDirectoryName(DestPath), False);
  end;

  if (not Overwrite) and TFile.Exists(DestPath) then
    raise EMCPError.Create('already_exists',
      'Project file already exists (pass overwrite=true to replace): ' + AWorkDir.RelativePath(DestPath),
      DestPath);

  SaveProjectToFile(Proj, DestPath);

  Result := TJSONObject.Create;
  try
    Result.AddPair('file', AWorkDir.RelativePath(DestPath));
    Result.AddPair('size_bytes', TJSONNumber.Create(FileSizeOf(DestPath)));
    Result.AddPair('sha256', FileSHA256(DestPath));
    Result.AddPair('schema_version', TJSONNumber.Create(IfThen(Proj.SchemaVersion > 0, Proj.SchemaVersion, PVDX_SCHEMA_VERSION)));
    Result.AddPair('valid', TJSONBool.Create(IsValid));
    ErrArr := TJSONArray.Create;
    Result.AddPair('errors', ErrArr);
    for Err in Errors do
      ErrArr.Add(Err);
  except
    Result.Free;
    raise;
  end;
end;

function ExecuteListMaterials(const AParams: TJSONObject): TJSONObject;
var
  FilterArr, MatsArr: TJSONArray;
  Filters: TArray<string>;
  IncludeGases, Matched: Boolean;
  MatLib: TMaterialLibrary;
  Entries: TArray<TMaterialEntry>;
  I, J: Integer;
  Entry: TMaterialEntry;
begin
  IncludeGases := JSONArgs.OptBool(AParams, 'include_gases', True);
  FilterArr := JSONArgs.OptArr(AParams, 'filter');
  if FilterArr <> nil then
  begin
    SetLength(Filters, FilterArr.Count);
    for I := 0 to FilterArr.Count - 1 do
    begin
      if not (FilterArr.Items[I] is TJSONString) then
        raise EMCPError.Create('invalid_argument', 'filter items must be strings');
      Filters[I] := Trim(TJSONString(FilterArr.Items[I]).Value);
    end;
  end;

  MatLib := TMaterialLibrary.Create;
  try
    MatLib.LoadFromFile(ResolveDataFilePath('materials.json'));
    Entries := MatLib.GetEntries;
  finally
    MatLib.Free;
  end;

  Result := TJSONObject.Create;
  try
    MatsArr := TJSONArray.Create;
    Result.AddPair('materials', MatsArr);
    for I := 0 to High(Entries) do
    begin
      Entry := Entries[I];
      if (not IncludeGases) and Entry.IsGas then
        Continue;
      if Length(Filters) > 0 then
      begin
        Matched := False;
        for J := 0 to High(Filters) do
          if SameText(Entry.Symbol, Filters[J]) or
             ((Entry.Oxide.Formula <> '') and SameText(Entry.Oxide.Formula, Filters[J])) or
             ((Entry.Nitride.Formula <> '') and SameText(Entry.Nitride.Formula, Filters[J])) then
          begin
            Matched := True;
            Break;
          end;
        if not Matched then
          Continue;
      end;
      MatsArr.AddElement(MaterialEntryToJson(Entry));
    end;
    Result.AddPair('count', TJSONNumber.Create(MatsArr.Count));
  except
    Result.Free;
    raise;
  end;
end;

function ExecuteCalcFlux(const AParams: TJSONObject; AWorkDir: TWorkDir): TJSONObject;
var
  Proj: TPvdProject;
  BaseDir, OutDir, StampId, ThickPath, RampPath, SummaryPath: string;
  ParticlesOverride: Int64;
  HasSeedOverride, UseGpu, DemandGpu, IncludeCenter, BladeRampWritten: Boolean;
  SeedOverride: UInt64;
  Mats: TArray<TMaterialEntry>;
  Pipe: TMcpPipelineOutput;
  RampMap: TArray<Double>;
  NumCells, I, S: Integer;
  MinThick, MaxThick, SumThick, MeanThick, SumEdep, MaxEdep, MeanEdep, SumPStar, MaxPStar, MeanPStar, Val: Double;
  SpecSum, SpecMax, SpecMean, WidthX, WidthY, Xc: Double;
  SpeciesArr, BergSrcArr, ProbesSheathArr, CenterArr: TJSONArray;
  SpecObj, BergObj, SrcBergObj, SheathObj, ProbeSheathObj, PtObj, FilesObj: TJSONObject;
begin
  LoadAndPrepareProject(AParams, AWorkDir, Proj, BaseDir);
  ParticlesOverride := ParseOptionalPositiveParticles(AParams, 'particles');
  SeedOverride := ParseOptionalSeed(AParams, HasSeedOverride);
  IncludeCenter := JSONArgs.OptBool(AParams, 'include_inline_centerline', True);
  UseGpu := ResolveDeviceGpuChoice(AParams, Proj.Simulation.UseGPU, DemandGpu);
  OutDir := ParseOptionalWritePath(AParams, 'out_dir', AWorkDir);

  ValidateProjectOrRaise(Proj);
  AWorkDir.ValidateProjectPaths(Proj, BaseDir, True);
  LoadProjectMaterialsOrRaise(Proj, Mats);

  ExecuteForwardPipeline(Proj, Mats, ParticlesOverride, HasSeedOverride, SeedOverride, UseGpu, Pipe);
  if DemandGpu and (not StartsText('GPU:', Pipe.DeviceUsed)) then
    raise EMCPError.Create('gpu_unavailable', 'GPU transport unavailable: ' + Pipe.DeviceUsed + ' ' + Pipe.GpuError, Pipe.GpuError);

  if OutDir = '' then
    OutDir := NewStampFolder(AWorkDir.OutputsDir, 'calc', StampId)
  else if not TDirectory.Exists(OutDir) then
    TDirectory.CreateDirectory(OutDir);

  ThickPath := TPath.Combine(OutDir, 'thickness_map_A.csv');
  WriteGridCsv(ThickPath, Pipe.Transport.ThicknessAngstrom, Pipe.Transport.GridNx, Pipe.Transport.GridNy);

  BladeRampWritten := False;
  RampPath := '';
  if Pipe.Project.Simulation.RecordBladePackets and
     (Length(Pipe.Project.BladeTrajectory.TimesSec) >= 2) and
     (Length(Pipe.Project.BladeTrajectory.BladePosXMm) >= 2) and
     (Length(Pipe.Transport.BladePackets) > 0) then
  begin
    RampMap := EvaluateBladeTrajectoryFast(
      Pipe.Transport.BladePackets,
      Pipe.Project.BladeTrajectory,
      Pipe.Project.Chamber.BladeGapZMm,
      Pipe.Transport.GridNx,
      Pipe.Transport.GridNy,
      Pipe.Project.Substrate.WidthXMm,
      Pipe.Project.Substrate.WidthYMm);
    RampPath := TPath.Combine(OutDir, 'blade_ramp_thickness_A.csv');
    WriteGridCsv(RampPath, RampMap, Pipe.Transport.GridNx, Pipe.Transport.GridNy);
    BladeRampWritten := True;
  end;

  NumCells := Length(Pipe.Transport.ThicknessAngstrom);
  MinThick := 0.0;
  MaxThick := 0.0;
  MeanThick := 0.0;
  SumThick := 0.0;
  SumEdep := 0.0;
  MaxEdep := 0.0;
  MeanEdep := 0.0;
  SumPStar := 0.0;
  MaxPStar := 0.0;
  MeanPStar := 0.0;
  if NumCells > 0 then
  begin
    MinThick := SafeFinite(Pipe.Transport.ThicknessAngstrom[0]);
    MaxThick := MinThick;
    for I := 0 to NumCells - 1 do
    begin
      Val := SafeFinite(Pipe.Transport.ThicknessAngstrom[I]);
      if Val < MinThick then MinThick := Val;
      if Val > MaxThick then MaxThick := Val;
      SumThick := SumThick + Val;

      if I <= High(Pipe.Transport.DepEnergyPerAtomEv) then
      begin
        Val := SafeFinite(Pipe.Transport.DepEnergyPerAtomEv[I]);
        SumEdep := SumEdep + Val;
        if Val > MaxEdep then MaxEdep := Val;
      end;
      if I <= High(Pipe.Transport.PeeningMomentumPStar) then
      begin
        Val := SafeFinite(Pipe.Transport.PeeningMomentumPStar[I]);
        SumPStar := SumPStar + Val;
        if Val > MaxPStar then MaxPStar := Val;
      end;
    end;
    MeanThick := SumThick / NumCells;
    MeanEdep := SumEdep / NumCells;
    MeanPStar := SumPStar / NumCells;
  end;

  SummaryPath := TPath.Combine(OutDir, 'summary.json');
  Result := TJSONObject.Create;
  try
    Result.AddPair('project_name', Pipe.Project.Name);
    Result.AddPair('device_used', Pipe.DeviceUsed);
    Result.AddPair('gpu_shader_mode', Pipe.GpuShaderMode);
    Result.AddPair('gpu_error', Pipe.GpuError);
    Result.AddPair('elapsed_ms', JSONArgs.SafeNum(Pipe.TotalElapsedMs));
    Result.AddPair('transport_elapsed_ms', JSONArgs.SafeNum(Pipe.Transport.ElapsedMs));
    Result.AddPair('grid_nx', TJSONNumber.Create(Pipe.Transport.GridNx));
    Result.AddPair('grid_ny', TJSONNumber.Create(Pipe.Transport.GridNy));
    Result.AddPair('num_particles', TJSONNumber.Create(Pipe.EffectiveParticles));
    Result.AddPair('total_substrate_hits', TJSONNumber.Create(Pipe.Transport.TotalSubstrateHits));
    Result.AddPair('mc_rel_std_err_pct', JSONArgs.SafeNum(Pipe.Transport.McRelStdErrPct));
    Result.AddPair('seed', TJSONNumber.Create(Pipe.EffectiveSeed));
    Result.AddPair('thickness_units', 'A');
    Result.AddPair('min_thickness_A', JSONArgs.SafeNum(MinThick));
    Result.AddPair('mean_thickness_A', JSONArgs.SafeNum(MeanThick));
    Result.AddPair('max_thickness_A', JSONArgs.SafeNum(MaxThick));
    Result.AddPair('mean_edep_eV', JSONArgs.SafeNum(MeanEdep));
    Result.AddPair('max_edep_eV', JSONArgs.SafeNum(MaxEdep));
    Result.AddPair('mean_p_star', JSONArgs.SafeNum(MeanPStar));
    Result.AddPair('max_p_star', JSONArgs.SafeNum(MaxPStar));
    Result.AddPair('blade_ramp_written', TJSONBool.Create(BladeRampWritten));

    SpeciesArr := TJSONArray.Create;
    Result.AddPair('species_fluxes', SpeciesArr);
    for S := 0 to High(Pipe.Transport.SpeciesNames) do
    begin
      SpecSum := 0.0;
      SpecMax := 0.0;
      SpecMean := 0.0;
      if (S <= High(Pipe.Transport.FluxBySpecies)) and (Length(Pipe.Transport.FluxBySpecies[S]) > 0) then
      begin
        for I := 0 to High(Pipe.Transport.FluxBySpecies[S]) do
        begin
          Val := SafeFinite(Pipe.Transport.FluxBySpecies[S][I]);
          SpecSum := SpecSum + Val;
          if Val > SpecMax then SpecMax := Val;
        end;
        SpecMean := SpecSum / Length(Pipe.Transport.FluxBySpecies[S]);
      end;
      SpecObj := TJSONObject.Create;
      SpeciesArr.AddElement(SpecObj);
      SpecObj.AddPair('name', Pipe.Transport.SpeciesNames[S]);
      SpecObj.AddPair('kind', SpeciesKindToStr(Pipe.Transport.SpeciesKinds[S]));
      SpecObj.AddPair('mean_flux_mm2_s', JSONArgs.SafeNum(SpecMean));
      SpecObj.AddPair('max_flux_mm2_s', JSONArgs.SafeNum(SpecMax));
    end;

    BergObj := BuildBergJsonObject(Pipe.BergStates[0]);
    Result.AddPair('berg', BergObj);
    BergObj.AddPair('enabled', TJSONBool.Create(Pipe.Project.Reactive.Enabled));
    BergSrcArr := TJSONArray.Create;
    BergObj.AddPair('sources', BergSrcArr);
    for I := 0 to High(Pipe.BergStates) do
    begin
      SrcBergObj := BuildBergJsonObject(Pipe.BergStates[I]);
      BergSrcArr.AddElement(SrcBergObj);
      SrcBergObj.AddPair('source_name', Pipe.Project.Sources[I].Name);
      SrcBergObj.AddPair('material_symbol', Pipe.Project.Sources[I].MaterialSymbol);
    end;

    SheathObj := BuildSheathJsonObject(Pipe.PrimarySheath);
    Result.AddPair('sheath', SheathObj);
    if Length(Pipe.SheathResults) > 0 then
    begin
      ProbesSheathArr := TJSONArray.Create;
      SheathObj.AddPair('probes', ProbesSheathArr);
      for I := 0 to High(Pipe.SheathResults) do
      begin
        ProbeSheathObj := BuildSheathJsonObject(Pipe.SheathResults[I]);
        ProbesSheathArr.AddElement(ProbeSheathObj);
        if I <= High(Pipe.Transport.Probe3DEad) then
          ProbeSheathObj.AddPair('probe_name', Pipe.Transport.Probe3DEad[I].Name);
      end;
    end;

    if IncludeCenter and (Pipe.Transport.GridNx > 0) and (Pipe.Transport.GridNy > 0) then
    begin
      WidthX := Pipe.Project.Substrate.WidthXMm;
      if WidthX <= 0.0 then WidthX := Pipe.Project.Chamber.SubstrateWidthXMm;
      WidthY := Pipe.Project.Substrate.WidthYMm;
      if WidthY <= 0.0 then WidthY := Pipe.Project.Chamber.SubstrateWidthYMm;
      CenterArr := TJSONArray.Create;
      Result.AddPair('centerline_x', CenterArr);
      for I := 0 to Pipe.Transport.GridNx - 1 do
      begin
        Xc := -0.5 * WidthX + (I + 0.5) * (WidthX / Pipe.Transport.GridNx);
        PtObj := TJSONObject.Create;
        CenterArr.AddElement(PtObj);
        PtObj.AddPair('x_mm', JSONArgs.SafeNum(Xc));
        PtObj.AddPair('thickness_A', JSONArgs.SafeNum(
          SampleGridBilinear(Pipe.Transport.ThicknessAngstrom,
            Pipe.Transport.GridNx, Pipe.Transport.GridNy, WidthX, WidthY, Xc, 0.0)));
        PtObj.AddPair('edep_eV', JSONArgs.SafeNum(
          SampleGridBilinear(Pipe.Transport.DepEnergyPerAtomEv,
            Pipe.Transport.GridNx, Pipe.Transport.GridNy, WidthX, WidthY, Xc, 0.0)));
        PtObj.AddPair('p_star', JSONArgs.SafeNum(
          SampleGridBilinear(Pipe.Transport.PeeningMomentumPStar,
            Pipe.Transport.GridNx, Pipe.Transport.GridNy, WidthX, WidthY, Xc, 0.0)));
      end;
    end;

    FilesObj := TJSONObject.Create;
    Result.AddPair('files', FilesObj);
    FilesObj.AddPair('out_dir', AWorkDir.RelativePath(OutDir));
    FilesObj.AddPair('summary_json', AWorkDir.RelativePath(SummaryPath));
    FilesObj.AddPair('thickness_map_csv', AWorkDir.RelativePath(ThickPath));
    if BladeRampWritten then
      FilesObj.AddPair('blade_ramp_thickness_csv', AWorkDir.RelativePath(RampPath));

    WriteJSONFileAtomic(SummaryPath, Result);
  except
    Result.Free;
    raise;
  end;
end;

function ExecuteCalcReactiveCurve(const AParams: TJSONObject; AWorkDir: TWorkDir): TJSONObject;
var
  Proj: TPvdProject;
  BaseDir, GasStr, OutCsvPath, Stamp, Hex4: string;
  MaxSccm, MaxDeltaV, DeltaV, MaxStepUp, MaxStepDown, UpJumpFlow, DownJumpFlow, MaxRes: Double;
  Steps, SourceIdx, MaxInline, Rows, I: Integer;
  Mats: TArray<TMaterialEntry>;
  BergIn: TBergInput;
  UpSweep, DownSweep: TArray<TBergSweepPoint>;
  SB: TStringBuilder;
  InvFS: TFormatSettings;
  UpArr, DownArr: TJSONArray;

  function SweepPointToJson(const APt: TBergSweepPoint): TJSONObject;
  begin
    Result := TJSONObject.Create;
    Result.AddPair('flow_sccm', JSONArgs.SafeNum(APt.FlowSccm));
    Result.AddPair('theta_t_O', JSONArgs.SafeNum(APt.State.ThetaTargetO));
    Result.AddPair('theta_t_N', JSONArgs.SafeNum(APt.State.ThetaTargetN));
    Result.AddPair('theta_w_O', JSONArgs.SafeNum(APt.State.ThetaWallO));
    Result.AddPair('theta_w_N', JSONArgs.SafeNum(APt.State.ThetaWallN));
    Result.AddPair('p_O2_Pa', JSONArgs.SafeNum(APt.State.PartialPressureO2Pa));
    Result.AddPair('p_N2_Pa', JSONArgs.SafeNum(APt.State.PartialPressureN2Pa));
    Result.AddPair('V_d', JSONArgs.SafeNum(APt.State.DischargeVoltageV));
    Result.AddPair('residual_norm', JSONArgs.SafeNum(APt.State.ResidualNorm));
  end;

  procedure AppendSweepCsv(const ADir: string; const APt: TBergSweepPoint);
  begin
    SB.AppendLine(Format('%s,%.8g,%.8g,%.8g,%.8g,%.8g,%.8g,%.8g,%.8g,%.8g',
      [ADir, SafeFinite(APt.FlowSccm), SafeFinite(APt.State.ThetaTargetO),
       SafeFinite(APt.State.ThetaTargetN), SafeFinite(APt.State.ThetaWallO),
       SafeFinite(APt.State.ThetaWallN), SafeFinite(APt.State.PartialPressureO2Pa),
       SafeFinite(APt.State.PartialPressureN2Pa), SafeFinite(APt.State.DischargeVoltageV),
       SafeFinite(APt.State.ResidualNorm)], InvFS));
  end;

begin
  LoadAndPrepareProject(AParams, AWorkDir, Proj, BaseDir);

  GasStr := UpperCase(Trim(JSONArgs.ReqStr(AParams, 'gas')));
  if (GasStr <> 'O2') and (GasStr <> 'N2') then
    raise EMCPError.Create('invalid_argument', '"gas" must be "O2" or "N2"', GasStr);

  MaxSccm := JSONArgs.ReqFloat(AParams, 'max_sccm');
  if MaxSccm < 0.0 then
    raise EMCPError.Create('invalid_argument', '"max_sccm" must be non-negative');

  Steps := JSONArgs.OptInt(AParams, 'steps', 40);
  if (Steps < 1) or (Steps > MAX_MCP_SWEEP_STEPS) then
    raise EMCPError.Create('invalid_argument', Format('"steps" must be in [1..%d]', [MAX_MCP_SWEEP_STEPS]));

  SourceIdx := JSONArgs.OptInt(AParams, 'source_index', 0);
  MaxInline := JSONArgs.OptInt(AParams, 'max_inline_points', 200);
  if MaxInline < 0 then
    raise EMCPError.Create('invalid_argument', '"max_inline_points" must be >= 0');

  OutCsvPath := ParseOptionalWritePath(AParams, 'out_csv', AWorkDir);
  if OutCsvPath = '' then
  begin
    for I := 1 to 64 do
    begin
      Stamp := FormatDateTime('yyyymmdd-hhnnss', TTimeZone.Local.ToUniversalTime(Now), TFormatSettings.Invariant);
      Hex4 := LowerCase(IntToHex(TGUID.NewGuid.D1 and $FFFF, 4));
      OutCsvPath := TPath.Combine(AWorkDir.OutputsDir,
        Format('reactive-%s-%s-%s.csv', [GasStr, Stamp, Hex4]));
      if not TFile.Exists(OutCsvPath) then
        Break;
    end;
    if TFile.Exists(OutCsvPath) then
      raise EMCPError.Create('internal', 'Failed to allocate unique reactive output CSV path', OutCsvPath);
  end;

  ValidateProjectOrRaise(Proj);
  if (SourceIdx < 0) or (SourceIdx >= Length(Proj.Sources)) then
    raise EMCPError.Create('invalid_argument',
      Format('source_index %d out of range [0..%d]', [SourceIdx, High(Proj.Sources)]));

  LoadProjectMaterialsOrRaise(Proj, Mats);
  BergIn := MakeBergInputForSource(Proj, Proj.Sources[SourceIdx], Mats[SourceIdx]);
  RunBergHysteresisSweep(BergIn, GasStr = 'N2', MaxSccm, Steps, UpSweep, DownSweep);

  InvFS := TFormatSettings.Invariant;
  SB := TStringBuilder.Create(Integer(Min(Int64(Length(UpSweep) + Length(DownSweep) + 2) * 120, Int64(16 * 1024 * 1024))));
  try
    SB.AppendLine('direction,flow_sccm,theta_t_O,theta_t_N,theta_w_O,theta_w_N,p_O2_Pa,p_N2_Pa,V_discharge_V,residual_norm');
    for I := 0 to High(UpSweep) do
      AppendSweepCsv('up', UpSweep[I]);
    for I := 0 to High(DownSweep) do
      AppendSweepCsv('down', DownSweep[I]);
    WriteUtf8NoBom(OutCsvPath, SB.ToString);
  finally
    SB.Free;
  end;

  MaxDeltaV := 0.0;
  MaxRes := 0.0;
  for I := 0 to High(UpSweep) do
  begin
    MaxRes := Max(MaxRes, SafeFinite(UpSweep[I].State.ResidualNorm));
    if (High(DownSweep) - I >= 0) and (High(DownSweep) - I <= High(DownSweep)) then
    begin
      DeltaV := Abs(UpSweep[I].State.DischargeVoltageV -
        DownSweep[High(DownSweep) - I].State.DischargeVoltageV);
      if DeltaV > MaxDeltaV then
        MaxDeltaV := DeltaV;
    end;
  end;
  for I := 0 to High(DownSweep) do
    MaxRes := Max(MaxRes, SafeFinite(DownSweep[I].State.ResidualNorm));

  MaxStepUp := 0.0;
  UpJumpFlow := 0.0;
  for I := 1 to High(UpSweep) do
  begin
    DeltaV := Abs(UpSweep[I].State.DischargeVoltageV - UpSweep[I - 1].State.DischargeVoltageV);
    if DeltaV > MaxStepUp then
    begin
      MaxStepUp := DeltaV;
      UpJumpFlow := 0.5 * (UpSweep[I - 1].FlowSccm + UpSweep[I].FlowSccm);
    end;
  end;

  MaxStepDown := 0.0;
  DownJumpFlow := 0.0;
  for I := 1 to High(DownSweep) do
  begin
    DeltaV := Abs(DownSweep[I].State.DischargeVoltageV - DownSweep[I - 1].State.DischargeVoltageV);
    if DeltaV > MaxStepDown then
    begin
      MaxStepDown := DeltaV;
      DownJumpFlow := 0.5 * (DownSweep[I - 1].FlowSccm + DownSweep[I].FlowSccm);
    end;
  end;

  Rows := Length(UpSweep) + Length(DownSweep);
  Result := TJSONObject.Create;
  try
    Result.AddPair('gas', GasStr);
    Result.AddPair('source_index', TJSONNumber.Create(SourceIdx));
    Result.AddPair('material_symbol', Proj.Sources[SourceIdx].MaterialSymbol);
    Result.AddPair('max_sccm', JSONArgs.SafeNum(MaxSccm));
    Result.AddPair('steps', TJSONNumber.Create(Steps));
    Result.AddPair('rows', TJSONNumber.Create(Rows));
    Result.AddPair('max_hysteresis_delta_V', JSONArgs.SafeNum(MaxDeltaV));
    if MaxStepUp > 1.0 then
      Result.AddPair('up_jump_sccm', JSONArgs.SafeNum(UpJumpFlow))
    else
      Result.AddPair('up_jump_sccm', TJSONNull.Create);
    if MaxStepDown > 1.0 then
      Result.AddPair('down_jump_sccm', JSONArgs.SafeNum(DownJumpFlow))
    else
      Result.AddPair('down_jump_sccm', TJSONNull.Create);
    Result.AddPair('max_residual_norm', JSONArgs.SafeNum(MaxRes));
    Result.AddPair('file', AWorkDir.RelativePath(OutCsvPath));

    if Rows <= MaxInline then
    begin
      UpArr := TJSONArray.Create;
      Result.AddPair('up', UpArr);
      for I := 0 to High(UpSweep) do
        UpArr.AddElement(SweepPointToJson(UpSweep[I]));

      DownArr := TJSONArray.Create;
      Result.AddPair('down', DownArr);
      for I := 0 to High(DownSweep) do
        DownArr.AddElement(SweepPointToJson(DownSweep[I]));
    end;
  except
    Result.Free;
    raise;
  end;
end;

function BuildFitResultJson(const AFitRes: TFitChamberResult; AWorkDir: TWorkDir;
  AEffectiveSeed: Int64; const ACalProjPath, AReportPath, AResidualsPath,
  ASaveCalPath: string): TJSONObject;
var
  GpuShaderMode: string;
  K: Integer;
  ParamsArr, DsArr: TJSONArray;
  ParamObj, DsObj, FilesObj: TJSONObject;
begin
  if StartsText('GPU:', AFitRes.DeviceUsed) then
    GpuShaderMode := TGpuTransportEvaluator.ShaderMode
  else
    GpuShaderMode := '';

  Result := TJSONObject.Create;
  try
    Result.AddPair('best_chi2', JSONArgs.SafeNum(AFitRes.BestChi2));
    Result.AddPair('iterations_run', TJSONNumber.Create(AFitRes.IterationsRun));
    Result.AddPair('evaluations_run', TJSONNumber.Create(AFitRes.EvaluationsRun));
    Result.AddPair('seed', TJSONNumber.Create(AEffectiveSeed));
    Result.AddPair('device_used', AFitRes.DeviceUsed);
    Result.AddPair('gpu_shader_mode', GpuShaderMode);
    Result.AddPair('gpu_error', AFitRes.GpuError);
    Result.AddPair('elapsed_ms', JSONArgs.SafeNum(AFitRes.ElapsedMs));

    ParamsArr := TJSONArray.Create;
    Result.AddPair('fitted_params', ParamsArr);
    for K := 0 to High(AFitRes.FittedParams) do
    begin
      ParamObj := TJSONObject.Create;
      ParamsArr.AddElement(ParamObj);
      ParamObj.AddPair('param', FitParamIdToStr(AFitRes.FittedParams[K].Param));
      ParamObj.AddPair('source_index', TJSONNumber.Create(AFitRes.FittedParams[K].SourceIndex));
      ParamObj.AddPair('value', JSONArgs.SafeNum(AFitRes.FittedParams[K].Value));
      ParamObj.AddPair('min', JSONArgs.SafeNum(AFitRes.FittedParams[K].MinVal));
      ParamObj.AddPair('max', JSONArgs.SafeNum(AFitRes.FittedParams[K].MaxVal));
    end;

    DsArr := TJSONArray.Create;
    Result.AddPair('dataset_residuals', DsArr);
    for K := 0 to High(AFitRes.DatasetResiduals) do
    begin
      DsObj := TJSONObject.Create;
      DsArr.AddElement(DsObj);
      DsObj.AddPair('dataset_name', AFitRes.DatasetResiduals[K].DatasetName);
      DsObj.AddPair('kind', CalDatasetKindToStr(AFitRes.DatasetResiduals[K].Kind));
      DsObj.AddPair('num_points', TJSONNumber.Create(AFitRes.DatasetResiduals[K].NumPoints));
      DsObj.AddPair('weighted_chi2', JSONArgs.SafeNum(AFitRes.DatasetResiduals[K].WeightedChi2));
      DsObj.AddPair('rmse', JSONArgs.SafeNum(AFitRes.DatasetResiduals[K].Rmse));
      DsObj.AddPair('rel_rmse_pct', JSONArgs.SafeNum(AFitRes.DatasetResiduals[K].RelRmsePct));
    end;

    Result.AddPair('calibrated_project', ProjectToJsonObject(AFitRes.CalibratedProject));

    FilesObj := TJSONObject.Create;
    Result.AddPair('files', FilesObj);
    FilesObj.AddPair('calibrated_project_pvdx', AWorkDir.RelativePath(ACalProjPath));
    FilesObj.AddPair('fit_report_json', AWorkDir.RelativePath(AReportPath));
    FilesObj.AddPair('residuals_csv', AWorkDir.RelativePath(AResidualsPath));
    if ASaveCalPath <> '' then
      FilesObj.AddPair('saved_calibrated_to', AWorkDir.RelativePath(ASaveCalPath));
  except
    Result.Free;
    raise;
  end;
end;

function ExecuteFitChamber(const AParams: TJSONObject; AWorkDir: TWorkDir;
  AJobs: TJobManager): TJSONObject;
var
  WorkProj: TPvdProject;
  BaseDir, SaveCalPath: string;
  EnabledBoundsCount, EnabledDsCount, I: Integer;
  FitPartOverride, EffectiveSeed: Int64;
  UseGpu, DemandGpu: Boolean;
  Mats: TArray<TMaterialEntry>;
  ReqClone: TJSONObject;
  Job: TJob;
begin
  LoadAndPrepareProject(AParams, AWorkDir, WorkProj, BaseDir);
  ApplyLfpsoOverrides(AParams, WorkProj, True);
  FitPartOverride := ParseOptionalPositiveParticles(AParams, 'fit_particles');
  if FitPartOverride > 0 then
    WorkProj.Lfpso.FitParticles := FitPartOverride;

  EffectiveSeed := ParseJobSeed(AParams);
  WorkProj.Simulation.Seed := UInt64(EffectiveSeed);

  UseGpu := ResolveDeviceGpuChoice(AParams, WorkProj.Simulation.UseGPU, DemandGpu);
  WorkProj.Simulation.UseGPU := UseGpu;
  SaveCalPath := ParseOptionalWritePath(AParams, 'save_calibrated_to', AWorkDir);

  ValidateProjectOrRaise(WorkProj);

  EnabledBoundsCount := 0;
  for I := 0 to High(WorkProj.FitBounds) do
    if WorkProj.FitBounds[I].Enabled then
      Inc(EnabledBoundsCount);
  if EnabledBoundsCount = 0 then
    raise EMCPError.Create('invalid_project', 'At least one enabled fit_bounds entry is required');

  EnabledDsCount := 0;
  for I := 0 to High(WorkProj.CalibrationDatasets) do
    if WorkProj.CalibrationDatasets[I].Enabled then
      Inc(EnabledDsCount);
  if EnabledDsCount = 0 then
    raise EMCPError.Create('invalid_project', 'At least one enabled calibration_datasets entry is required');

  LoadProjectMaterialsOrRaise(WorkProj, Mats);
  AWorkDir.ValidateProjectPaths(WorkProj, BaseDir, True);
  PrevalidateCalibrationDatasetsOrRaise(WorkProj);

  if AParams <> nil then
    ReqClone := AParams.Clone as TJSONObject
  else
    ReqClone := TJSONObject.Create;
  try
    Job := AJobs.Submit(jkFitChamber, EffectiveSeed,
      procedure(AJob: TJob)
      var
        FitRes: TFitChamberResult;
        CalProjPath, ReportPath, ResidualsPath: string;
        SB: TStringBuilder;
        InvFS: TFormatSettings;
        K: Integer;
        ResObj: TJSONObject;
        ProgressCb: TLfpsoProgressProc;
      begin
        AJob.MaxIterations := WorkProj.Lfpso.MaxIterations;
        ProgressCb := procedure(const AInfo: TLfpsoProgressInfo)
          begin
            AJob.Progress(AInfo.Iteration, AInfo.BestCost, 'device=' + AInfo.DeviceUsed);
          end;

        try
          FitRes := FitChamberParameters(WorkProj, BaseDir, ProgressCb, AJob.CancelFlagPtr);
        except
          on E: EPvdFormatError do
            raise EMCPError.Create('unsupported_format', E.Message);
          on E: EInvertedFitRange do
            raise EMCPError.Create('invalid_project', E.Message);
          on E: EPvdOptimizeError do
            raise EMCPError.Create('optimizer_error', E.Message);
        end;

        if AJob.CancelRequested then
          Exit;
        if DemandGpu and (not StartsText('GPU:', FitRes.DeviceUsed)) then
          raise EMCPError.Create('gpu_unavailable', 'GPU transport unavailable: ' + FitRes.DeviceUsed + ' ' + FitRes.GpuError, FitRes.GpuError);

        CalProjPath := TPath.Combine(AJob.Dir, 'calibrated_project.pvdx');
        ReportPath := TPath.Combine(AJob.Dir, 'fit_report.json');
        ResidualsPath := TPath.Combine(AJob.Dir, 'residuals.csv');

        SaveProjectToFile(FitRes.CalibratedProject, CalProjPath);
        if SaveCalPath <> '' then
          SaveProjectToFile(FitRes.CalibratedProject, SaveCalPath);

        InvFS := TFormatSettings.Invariant;
        SB := TStringBuilder.Create((Length(FitRes.DatasetResiduals) + 2) * 96);
        try
          SB.AppendLine('dataset_name,kind,num_points,weighted_chi2,rmse,rel_rmse_pct');
          for K := 0 to High(FitRes.DatasetResiduals) do
            SB.AppendLine(Format('%s,%s,%d,%.8g,%.8g,%.8g',
              [CsvEscape(FitRes.DatasetResiduals[K].DatasetName),
               CsvEscape(CalDatasetKindToStr(FitRes.DatasetResiduals[K].Kind)),
               FitRes.DatasetResiduals[K].NumPoints,
               SafeFinite(FitRes.DatasetResiduals[K].WeightedChi2),
               SafeFinite(FitRes.DatasetResiduals[K].Rmse),
               SafeFinite(FitRes.DatasetResiduals[K].RelRmsePct)], InvFS));
          WriteUtf8NoBom(ResidualsPath, SB.ToString);
        finally
          SB.Free;
        end;

        ResObj := BuildFitResultJson(FitRes, AWorkDir, EffectiveSeed,
          CalProjPath, ReportPath, ResidualsPath, SaveCalPath);
        try
          WriteJSONFileAtomic(ReportPath, ResObj);
        except
          ResObj.Free;
          raise;
        end;
        AJob.ResultObj := ResObj;
      end,
      ReqClone);
    Result := Job.StatusJSON;
  finally
    ReqClone.Free;
  end;
end;

function ParseBladeRampInput(const AParams: TJSONObject; const AWorkProj: TPvdProject;
  AWorkDir: TWorkDir): TBladeRampOptimizeInput;
var
  BladeObj, PtObj: TJSONObject;
  ProfArr: TJSONArray;
  Prof: TProfilmProfile;
  TargetCsvArg, ResolvedCsvPath: string;
  Segments, NumTargets, I: Integer;
  WidthX, MinThickA, MaxThickA, XMinMm, XMaxMm, MinX, MaxX, Margin, EffPitch: Double;
begin
  Result := Default(TBladeRampOptimizeInput);
  BladeObj := JSONArgs.OptObj(AParams, 'blade_ramp');
  Segments := JSONArgs.OptInt(BladeObj, 'segments', 24);
  if (Segments < 1) or (Segments > MAX_MCP_BLADE_SEGMENTS) then
    raise EMCPError.Create('invalid_argument',
      Format('blade_ramp.segments must be in [1..%d]', [MAX_MCP_BLADE_SEGMENTS]));
  Result.NumSegments := Segments;
  Result.MaxSpeedMmPerS := JSONArgs.OptFloat(BladeObj, 'max_speed_mms', 2.0);
  if Result.MaxSpeedMmPerS <= 0.0 then
    raise EMCPError.Create('invalid_argument', 'blade_ramp.max_speed_mms must be positive');
  Result.MinSpeedMmPerS := JSONArgs.OptFloat(BladeObj, 'min_speed_mms', 0.0);
  if (Result.MinSpeedMmPerS < 0.0) or (Result.MinSpeedMmPerS > Result.MaxSpeedMmPerS) then
    raise EMCPError.Create('invalid_argument', 'blade_ramp.min_speed_mms must be in [0, max_speed_mms]');
  Result.MaxAccelMmPerS2 := JSONArgs.OptFloat(BladeObj, 'max_accel_mms2', 5.0);
  if Result.MaxAccelMmPerS2 < 0.0 then
    raise EMCPError.Create('invalid_argument', 'blade_ramp.max_accel_mms2 must be non-negative');
  Result.StepPitchMm := JSONArgs.OptFloat(BladeObj, 'step_pitch_mm', 0.0025);
  if Result.StepPitchMm < 0.0 then
    raise EMCPError.Create('invalid_argument', 'blade_ramp.step_pitch_mm must be non-negative');
  Result.SmoothnessLambda := JSONArgs.OptFloat(BladeObj, 'smoothness_lambda', 0.05);
  if Result.SmoothnessLambda < 0.0 then
    raise EMCPError.Create('invalid_argument', 'blade_ramp.smoothness_lambda must be non-negative');

  WidthX := AWorkProj.Substrate.WidthXMm;
  if WidthX <= 0.0 then
    WidthX := AWorkProj.Chamber.SubstrateWidthXMm;

  TargetCsvArg := Trim(JSONArgs.OptStr(BladeObj, 'target_csv', ''));
  if (TargetCsvArg <> '') and JSONArgs.Has(BladeObj, 'target_profile') then
    raise EMCPError.Create('invalid_argument', 'Provide at most one of target_csv or target_profile');

  MinX := 0.0;
  MaxX := 0.0;
  if TargetCsvArg <> '' then
  begin
    ResolvedCsvPath := AWorkDir.ResolvePath(TargetCsvArg, False);
    if not TFile.Exists(ResolvedCsvPath) then
      raise EMCPError.Create('not_found', 'target_csv not found: ' + TargetCsvArg, ResolvedCsvPath);
    try
      Prof := LoadProfilmAsciiProfile(ResolvedCsvPath);
    except
      on E: EPvdFormatError do
        raise EMCPError.Create('unsupported_format', E.Message, ResolvedCsvPath);
      on E: Exception do
        raise EMCPError.Create('invalid_argument', 'Failed to parse target_csv: ' + E.Message, ResolvedCsvPath);
    end;
    NumTargets := Length(Prof.Points);
    if NumTargets < 2 then
      raise EMCPError.Create('invalid_argument', 'target_csv must contain at least 2 points');
    SetLength(Result.TargetXMm, NumTargets);
    SetLength(Result.TargetThicknessAngstrom, NumTargets);
    MinX := Prof.Points[0].XMm;
    MaxX := Prof.Points[0].XMm;
    for I := 0 to NumTargets - 1 do
    begin
      Result.TargetXMm[I] := Prof.Points[I].XMm;
      Result.TargetThicknessAngstrom[I] := Prof.Points[I].ThicknessAngstrom;
      if Prof.Points[I].XMm < MinX then MinX := Prof.Points[I].XMm;
      if Prof.Points[I].XMm > MaxX then MaxX := Prof.Points[I].XMm;
    end;
  end
  else if JSONArgs.Has(BladeObj, 'target_profile') then
  begin
    ProfArr := JSONArgs.ReqArr(BladeObj, 'target_profile');
    NumTargets := ProfArr.Count;
    if (NumTargets < 2) or (NumTargets > MAX_MCP_TARGET_POINTS) then
      raise EMCPError.Create('invalid_argument',
        Format('blade_ramp.target_profile must contain [2..%d] points', [MAX_MCP_TARGET_POINTS]));
    SetLength(Result.TargetXMm, NumTargets);
    SetLength(Result.TargetThicknessAngstrom, NumTargets);
    for I := 0 to NumTargets - 1 do
    begin
      if not (ProfArr.Items[I] is TJSONObject) then
        raise EMCPError.Create('invalid_argument', 'target_profile items must be objects');
      PtObj := TJSONObject(ProfArr.Items[I]);
      Result.TargetXMm[I] := JSONArgs.ReqFloat(PtObj, 'x_mm');
      Result.TargetThicknessAngstrom[I] := JSONArgs.ReqFloat(PtObj, 'thickness_A');
      if Result.TargetThicknessAngstrom[I] < 0.0 then
        raise EMCPError.Create('invalid_argument', 'target_profile thickness_A must be non-negative');
      if (I = 0) or (Result.TargetXMm[I] < MinX) then MinX := Result.TargetXMm[I];
      if (I = 0) or (Result.TargetXMm[I] > MaxX) then MaxX := Result.TargetXMm[I];
    end;
  end
  else
  begin
    MinThickA := JSONArgs.OptFloat(BladeObj, 'min_thick_A', 1000.0);
    MaxThickA := JSONArgs.OptFloat(BladeObj, 'max_thick_A', 2500.0);
    if (MinThickA < 0.0) or (MaxThickA < 0.0) then
      raise EMCPError.Create('invalid_argument', 'blade_ramp thickness bounds must be non-negative');
    XMinMm := JSONArgs.OptFloat(BladeObj, 'x_min_mm', -0.3 * WidthX);
    XMaxMm := JSONArgs.OptFloat(BladeObj, 'x_max_mm', 0.3 * WidthX);
    if XMaxMm <= XMinMm then
      raise EMCPError.Create('invalid_argument', 'blade_ramp.x_max_mm must exceed x_min_mm');
    NumTargets := Max(25, Segments + 1);
    SetLength(Result.TargetXMm, NumTargets);
    SetLength(Result.TargetThicknessAngstrom, NumTargets);
    for I := 0 to NumTargets - 1 do
    begin
      Result.TargetXMm[I] := XMinMm + (XMaxMm - XMinMm) * (I / (NumTargets - 1));
      Result.TargetThicknessAngstrom[I] := MinThickA + (MaxThickA - MinThickA) * (I / (NumTargets - 1));
    end;
    MinX := XMinMm;
    MaxX := XMaxMm;
  end;

  Margin := Max(1.5, 0.1 * (MaxX - MinX));
  Result.BladeStartXMm := JSONArgs.OptFloat(BladeObj, 'blade_start_x_mm', MinX - Margin);
  Result.BladeEndXMm := JSONArgs.OptFloat(BladeObj, 'blade_end_x_mm', MaxX + Margin);
  EffPitch := IfThen(Result.StepPitchMm > 0.0, Result.StepPitchMm, 0.0025);
  if (Abs(Result.BladeStartXMm / EffPitch) > 1.0e8) or (Abs(Result.BladeEndXMm / EffPitch) > 1.0e8) then
    raise EMCPError.Create('invalid_argument', 'Blade travel coordinates exceed precision bounds relative to step_pitch_mm');
  if Abs(Round(Result.BladeEndXMm / EffPitch) - Round(Result.BladeStartXMm / EffPitch)) < Segments then
    raise EMCPError.Create('optimizer_error', 'Blade travel span is smaller than segments');
end;

procedure ParseProcessSetpointsInput(const AParams: TJSONObject; const AWorkProj: TPvdProject;
  out ATargets: TProcessSetpointTargets; out AControls: TArray<TSetpointControlBound>);
var
  SetObj, TargetsObj, CtrlObj: TJSONObject;
  CtrlsArr: TJSONArray;
  I: Integer;
  CtrlId: TSetpointControlId;
begin
  ATargets := Default(TProcessSetpointTargets);
  SetObj := JSONArgs.ReqObj(AParams, 'process_setpoints');
  TargetsObj := JSONArgs.ReqObj(SetObj, 'targets');

  ATargets.HasTargetRate := JSONArgs.Has(TargetsObj, 'target_rate_As');
  if ATargets.HasTargetRate then
  begin
    ATargets.TargetRateAngstromPerS := JSONArgs.ReqFloat(TargetsObj, 'target_rate_As');
    ATargets.RateWeight := JSONArgs.OptFloat(TargetsObj, 'rate_weight', 1.0);
    if (ATargets.TargetRateAngstromPerS < 0.0) or (ATargets.RateWeight < 0.0) then
      raise EMCPError.Create('invalid_argument', 'target_rate_As and rate_weight must be non-negative');
  end;
  ATargets.HasMaxNonUniformity := JSONArgs.Has(TargetsObj, 'max_nonunif_pct');
  if ATargets.HasMaxNonUniformity then
  begin
    ATargets.MaxNonUniformityPct := JSONArgs.ReqFloat(TargetsObj, 'max_nonunif_pct');
    ATargets.UniformityWeight := JSONArgs.OptFloat(TargetsObj, 'uniformity_weight', 1.0);
    if (ATargets.MaxNonUniformityPct < 0.0) or (ATargets.UniformityWeight < 0.0) then
      raise EMCPError.Create('invalid_argument', 'max_nonunif_pct and uniformity_weight must be non-negative');
  end;
  ATargets.HasTargetDepEnergy := JSONArgs.Has(TargetsObj, 'target_edep_eV');
  if ATargets.HasTargetDepEnergy then
  begin
    ATargets.TargetDepEnergyEv := JSONArgs.ReqFloat(TargetsObj, 'target_edep_eV');
    ATargets.DepEnergyWeight := JSONArgs.OptFloat(TargetsObj, 'dep_energy_weight', 1.0);
    if (ATargets.TargetDepEnergyEv < 0.0) or (ATargets.DepEnergyWeight < 0.0) then
      raise EMCPError.Create('invalid_argument', 'target_edep_eV and dep_energy_weight must be non-negative');
  end;
  ATargets.HasTargetIonToNeutral := JSONArgs.Has(TargetsObj, 'target_ji_jn');
  if ATargets.HasTargetIonToNeutral then
  begin
    ATargets.TargetIonToNeutralRatio := JSONArgs.ReqFloat(TargetsObj, 'target_ji_jn');
    ATargets.IonToNeutralWeight := JSONArgs.OptFloat(TargetsObj, 'ion_to_neutral_weight', 1.0);
    if (ATargets.TargetIonToNeutralRatio < 0.0) or (ATargets.IonToNeutralWeight < 0.0) then
      raise EMCPError.Create('invalid_argument', 'target_ji_jn and ion_to_neutral_weight must be non-negative');
  end;

  if (not ATargets.HasTargetRate) and (not ATargets.HasMaxNonUniformity) and
     (not ATargets.HasTargetDepEnergy) and (not ATargets.HasTargetIonToNeutral) then
    raise EMCPError.Create('invalid_argument', 'process_setpoints.targets requires at least one target');

  CtrlsArr := JSONArgs.OptArr(SetObj, 'controls');
  if (CtrlsArr <> nil) and (CtrlsArr.Count > 0) then
  begin
    SetLength(AControls, CtrlsArr.Count);
    for I := 0 to CtrlsArr.Count - 1 do
    begin
      if not (CtrlsArr.Items[I] is TJSONObject) then
        raise EMCPError.Create('invalid_argument', 'process_setpoints.controls entries must be objects');
      CtrlObj := TJSONObject(CtrlsArr.Items[I]);
      if not TryStrToSetpointControlId(JSONArgs.ReqStr(CtrlObj, 'control'), CtrlId) then
        raise EMCPError.Create('invalid_argument', Format('Unknown setpoint control at controls[%d]', [I]));
      AControls[I].Control := CtrlId;
      AControls[I].SourceIndex := JSONArgs.OptInt(CtrlObj, 'source_index', 0);
      if (Length(AWorkProj.Sources) > 0) and
         ((AControls[I].SourceIndex < 0) or (AControls[I].SourceIndex >= Length(AWorkProj.Sources))) then
        raise EMCPError.Create('invalid_project', Format('controls[%d].source_index out of range', [I]));
      AControls[I].MinVal := JSONArgs.ReqFloat(CtrlObj, 'min');
      AControls[I].MaxVal := JSONArgs.ReqFloat(CtrlObj, 'max');
      if AControls[I].MinVal > AControls[I].MaxVal then
        raise EMCPError.Create('invalid_project',
          Format('controls[%d] has inverted range min (%g) > max (%g)',
            [I, AControls[I].MinVal, AControls[I].MaxVal]));
      if JSONArgs.Has(CtrlObj, 'init') then
        AControls[I].InitVal := EnsureRange(JSONArgs.ReqFloat(CtrlObj, 'init'),
          AControls[I].MinVal, AControls[I].MaxVal)
      else
        AControls[I].InitVal := EnsureRange(GetSetpointControlValue(AWorkProj, AControls[I]),
          AControls[I].MinVal, AControls[I].MaxVal);
    end;
  end
  else
    AControls := BuildDefaultSetpointControls(AWorkProj, ATargets);
end;

function BuildBladeRampResultJson(const AWorkProj: TPvdProject;
  const ABladeRes: TBladeRampOptimizeResult; AWorkDir: TWorkDir;
  AEffectiveSeed: Int64; const AOptProjPath, AReportPath, ATrajPath, AAchievedPath,
  ASaveOptPath: string): TJSONObject;
var
  GpuShaderMode: string;
  K: Integer;
  TrajObj, FilesObj: TJSONObject;
  TimesArr, PosArr: TJSONArray;
begin
  if StartsText('GPU:', ABladeRes.DeviceUsed) then
    GpuShaderMode := TGpuTransportEvaluator.ShaderMode
  else
    GpuShaderMode := '';

  Result := TJSONObject.Create;
  try
    Result.AddPair('mode', 'blade_ramp');
    Result.AddPair('project_name', AWorkProj.Name);
    Result.AddPair('seed', TJSONNumber.Create(AEffectiveSeed));
    Result.AddPair('device_used', ABladeRes.DeviceUsed);
    Result.AddPair('gpu_shader_mode', GpuShaderMode);
    Result.AddPair('gpu_error', ABladeRes.GpuError);
    Result.AddPair('rmse_A', JSONArgs.SafeNum(ABladeRes.RmseAngstrom));
    Result.AddPair('rel_rmse_pct', JSONArgs.SafeNum(ABladeRes.RelRmsePct));
    Result.AddPair('total_duration_sec', JSONArgs.SafeNum(ABladeRes.TotalDurationSec));
    Result.AddPair('max_speed_used_mms', JSONArgs.SafeNum(ABladeRes.MaxSpeedUsedMmPerS));
    Result.AddPair('max_accel_used_mms2', JSONArgs.SafeNum(ABladeRes.MaxAccelUsedMmPerS2));
    Result.AddPair('num_segments', TJSONNumber.Create(Length(ABladeRes.SegmentDwellSec)));
    Result.AddPair('elapsed_ms', JSONArgs.SafeNum(ABladeRes.ElapsedMs));

    TrajObj := TJSONObject.Create;
    Result.AddPair('trajectory', TrajObj);
    TimesArr := TJSONArray.Create;
    PosArr := TJSONArray.Create;
    TrajObj.AddPair('times_sec', TimesArr);
    TrajObj.AddPair('blade_pos_x_mm', PosArr);
    for K := 0 to High(ABladeRes.Trajectory.TimesSec) do
    begin
      TimesArr.Add(SafeFinite(ABladeRes.Trajectory.TimesSec[K]));
      PosArr.Add(SafeFinite(ABladeRes.Trajectory.BladePosXMm[K]));
    end;

    Result.AddPair('optimized_project', ProjectToJsonObject(ABladeRes.UpdatedProject));

    FilesObj := TJSONObject.Create;
    Result.AddPair('files', FilesObj);
    FilesObj.AddPair('optimized_project_pvdx', AWorkDir.RelativePath(AOptProjPath));
    FilesObj.AddPair('optimize_report_json', AWorkDir.RelativePath(AReportPath));
    FilesObj.AddPair('blade_trajectory_csv', AWorkDir.RelativePath(ATrajPath));
    FilesObj.AddPair('achieved_ramp_csv', AWorkDir.RelativePath(AAchievedPath));
    if ASaveOptPath <> '' then
      FilesObj.AddPair('saved_optimized_to', AWorkDir.RelativePath(ASaveOptPath));
  except
    Result.Free;
    raise;
  end;
end;

function BuildSetpointsResultJson(const AWorkProj: TPvdProject;
  const ASetRes: TProcessSetpointsOptimizeResult;
  const AControls: TArray<TSetpointControlBound>; AWorkDir: TWorkDir;
  AEffectiveSeed: Int64; const AOptProjPath, AReportPath, ASaveOptPath: string): TJSONObject;
var
  GpuShaderMode: string;
  K: Integer;
  CtrlOutArr: TJSONArray;
  CtrlOutObj, FilesObj: TJSONObject;
begin
  if StartsText('GPU:', ASetRes.DeviceUsed) then
    GpuShaderMode := TGpuTransportEvaluator.ShaderMode
  else
    GpuShaderMode := '';

  Result := TJSONObject.Create;
  try
    Result.AddPair('mode', 'process_setpoints');
    Result.AddPair('project_name', AWorkProj.Name);
    Result.AddPair('best_cost', JSONArgs.SafeNum(ASetRes.BestCost));
    Result.AddPair('iterations_run', TJSONNumber.Create(ASetRes.IterationsRun));
    Result.AddPair('seed', TJSONNumber.Create(AEffectiveSeed));
    Result.AddPair('device_used', ASetRes.DeviceUsed);
    Result.AddPair('gpu_shader_mode', GpuShaderMode);
    Result.AddPair('gpu_error', ASetRes.GpuError);
    Result.AddPair('achieved_rate_As', JSONArgs.SafeNum(ASetRes.AchievedRateAngstromPerS));
    Result.AddPair('achieved_nonunif_pct', JSONArgs.SafeNum(ASetRes.AchievedNonUniformityPct));
    Result.AddPair('achieved_edep_eV', JSONArgs.SafeNum(ASetRes.AchievedDepEnergyEv));
    Result.AddPair('achieved_ji_jn', JSONArgs.SafeNum(ASetRes.AchievedIonToNeutralRatio));
    Result.AddPair('elapsed_ms', JSONArgs.SafeNum(ASetRes.ElapsedMs));

    CtrlOutArr := TJSONArray.Create;
    Result.AddPair('controls', CtrlOutArr);
    for K := 0 to High(AControls) do
    begin
      CtrlOutObj := TJSONObject.Create;
      CtrlOutArr.AddElement(CtrlOutObj);
      CtrlOutObj.AddPair('control', SetpointControlIdToStr(AControls[K].Control));
      CtrlOutObj.AddPair('source_index', TJSONNumber.Create(AControls[K].SourceIndex));
      CtrlOutObj.AddPair('min', JSONArgs.SafeNum(AControls[K].MinVal));
      CtrlOutObj.AddPair('max', JSONArgs.SafeNum(AControls[K].MaxVal));
      CtrlOutObj.AddPair('value', JSONArgs.SafeNum(GetSetpointControlValue(ASetRes.OptimizedProject, AControls[K])));
    end;
    Result.AddPair('optimized_project', ProjectToJsonObject(ASetRes.OptimizedProject));

    FilesObj := TJSONObject.Create;
    Result.AddPair('files', FilesObj);
    FilesObj.AddPair('optimized_project_pvdx', AWorkDir.RelativePath(AOptProjPath));
    FilesObj.AddPair('optimize_report_json', AWorkDir.RelativePath(AReportPath));
    if ASaveOptPath <> '' then
      FilesObj.AddPair('saved_optimized_to', AWorkDir.RelativePath(ASaveOptPath));
  except
    Result.Free;
    raise;
  end;
end;

function ExecuteOptimizeProcess(const AParams: TJSONObject; AWorkDir: TWorkDir;
  AJobs: TJobManager): TJSONObject;
var
  WorkProj: TPvdProject;
  BaseDir, ModeStr, SaveOptPath: string;
  BladeIn: TBladeRampOptimizeInput;
  Controls: TArray<TSetpointControlBound>;
  Targets: TProcessSetpointTargets;
  ParticlesOverride, EffectiveSeed: Int64;
  UseGpu, DemandGpu: Boolean;
  Mats: TArray<TMaterialEntry>;
  ReqClone: TJSONObject;
  Job: TJob;
begin
  LoadAndPrepareProject(AParams, AWorkDir, WorkProj, BaseDir);

  ModeStr := LowerCase(Trim(JSONArgs.ReqStr(AParams, 'mode')));
  if (ModeStr <> 'blade_ramp') and (ModeStr <> 'process_setpoints') then
    raise EMCPError.Create('invalid_argument', '"mode" must be "blade_ramp" or "process_setpoints"', ModeStr);

  ApplyLfpsoOverrides(AParams, WorkProj, False);
  ParticlesOverride := ParseOptionalPositiveParticles(AParams, 'particles');
  if ParticlesOverride > 0 then
  begin
    WorkProj.Simulation.NumParticles := ParticlesOverride;
    WorkProj.Lfpso.FitParticles := ParticlesOverride;
  end;

  EffectiveSeed := ParseJobSeed(AParams);
  WorkProj.Simulation.Seed := UInt64(EffectiveSeed);

  UseGpu := ResolveDeviceGpuChoice(AParams, WorkProj.Simulation.UseGPU, DemandGpu);
  WorkProj.Simulation.UseGPU := UseGpu;
  SaveOptPath := ParseOptionalWritePath(AParams, 'save_optimized_to', AWorkDir);

  if (ModeStr = 'blade_ramp') and (WorkProj.Substrate.Motion = smRotate) then
    raise EMCPError.Create('optimizer_error',
      'blade_requires_static_substrate: linear blade optimization is interlocked against smRotate');

  ValidateProjectOrRaise(WorkProj);
  AWorkDir.ValidateProjectPaths(WorkProj, BaseDir, True);
  LoadProjectMaterialsOrRaise(WorkProj, Mats);

  BladeIn := Default(TBladeRampOptimizeInput);
  Targets := Default(TProcessSetpointTargets);
  Controls := nil;
  if ModeStr = 'blade_ramp' then
    BladeIn := ParseBladeRampInput(AParams, WorkProj, AWorkDir)
  else
    ParseProcessSetpointsInput(AParams, WorkProj, Targets, Controls);

  if AParams <> nil then
    ReqClone := AParams.Clone as TJSONObject
  else
    ReqClone := TJSONObject.Create;
  try
    Job := AJobs.Submit(jkOptimizeProcess, EffectiveSeed,
      procedure(AJob: TJob)
      var
        OptProjPath, ReportPath, TrajPath, AchievedPath: string;
        BladeRes: TBladeRampOptimizeResult;
        SetRes: TProcessSetpointsOptimizeResult;
        SB: TStringBuilder;
        InvFS: TFormatSettings;
        K: Integer;
        ResObj: TJSONObject;
        ProgressCb: TLfpsoProgressProc;
      begin
        if AJob.CancelRequested then
          Exit;

        OptProjPath := TPath.Combine(AJob.Dir, 'optimized_project.pvdx');
        ReportPath := TPath.Combine(AJob.Dir, 'optimize_report.json');
        InvFS := TFormatSettings.Invariant;

        if ModeStr = 'blade_ramp' then
        begin
          AJob.MaxIterations := 1;
          try
            BladeRes := OptimizeBladeRampNNLS(WorkProj, BladeIn, nil, BaseDir, AJob.CancelFlagPtr);
          except
            on E: EInvertedFitRange do
              raise EMCPError.Create('invalid_project', E.Message);
            on E: EPvdOptimizeError do
              raise EMCPError.Create('optimizer_error', E.Message);
          end;
          if AJob.CancelRequested then
            Exit;
          if DemandGpu and (not StartsText('GPU:', BladeRes.DeviceUsed)) then
            raise EMCPError.Create('gpu_unavailable', 'GPU transport unavailable: ' + BladeRes.DeviceUsed + ' ' + BladeRes.GpuError, BladeRes.GpuError);
          AJob.Progress(1, BladeRes.RmseAngstrom, 'device=' + BladeRes.DeviceUsed);

          SaveProjectToFile(BladeRes.UpdatedProject, OptProjPath);
          if SaveOptPath <> '' then
            SaveProjectToFile(BladeRes.UpdatedProject, SaveOptPath);

          TrajPath := TPath.Combine(AJob.Dir, 'blade_trajectory.csv');
          AchievedPath := TPath.Combine(AJob.Dir, 'achieved_ramp_A.csv');

          SB := TStringBuilder.Create((Length(BladeRes.Trajectory.TimesSec) + 2) * 48);
          try
            SB.AppendLine('time_sec,blade_pos_x_mm');
            for K := 0 to High(BladeRes.Trajectory.TimesSec) do
              SB.AppendLine(Format('%.8g,%.8g',
                [SafeFinite(BladeRes.Trajectory.TimesSec[K]),
                 SafeFinite(BladeRes.Trajectory.BladePosXMm[K])], InvFS));
            WriteUtf8NoBom(TrajPath, SB.ToString);
          finally
            SB.Free;
          end;

          SB := TStringBuilder.Create((Length(BladeIn.TargetXMm) + 2) * 64);
          try
            SB.AppendLine('x_mm,target_thickness_A,achieved_thickness_A,error_A');
            for K := 0 to High(BladeIn.TargetXMm) do
              SB.AppendLine(Format('%.8g,%.8g,%.8g,%.8g',
                [SafeFinite(BladeIn.TargetXMm[K]),
                 SafeFinite(BladeIn.TargetThicknessAngstrom[K]),
                 SafeFinite(BladeRes.PredictedAtTargetsAngstrom[K]),
                 SafeFinite(BladeRes.PredictedAtTargetsAngstrom[K] - BladeIn.TargetThicknessAngstrom[K])], InvFS));
            WriteUtf8NoBom(AchievedPath, SB.ToString);
          finally
            SB.Free;
          end;

          ResObj := BuildBladeRampResultJson(WorkProj, BladeRes, AWorkDir, EffectiveSeed,
            OptProjPath, ReportPath, TrajPath, AchievedPath, SaveOptPath);
        end
        else
        begin
          AJob.MaxIterations := WorkProj.Lfpso.MaxIterations;
          ProgressCb := procedure(const AInfo: TLfpsoProgressInfo)
            begin
              AJob.Progress(AInfo.Iteration, AInfo.BestCost, 'device=' + AInfo.DeviceUsed);
            end;

          try
            SetRes := OptimizeProcessSetpoints(WorkProj, Controls, Targets,
              ProgressCb, AJob.CancelFlagPtr, BaseDir);
          except
            on E: EInvertedFitRange do
              raise EMCPError.Create('invalid_project', E.Message);
            on E: EPvdOptimizeError do
              raise EMCPError.Create('optimizer_error', E.Message);
          end;

          if AJob.CancelRequested then
            Exit;
          if DemandGpu and (not StartsText('GPU:', SetRes.DeviceUsed)) then
            raise EMCPError.Create('gpu_unavailable', 'GPU transport unavailable: ' + SetRes.DeviceUsed + ' ' + SetRes.GpuError, SetRes.GpuError);

          SaveProjectToFile(SetRes.OptimizedProject, OptProjPath);
          if SaveOptPath <> '' then
            SaveProjectToFile(SetRes.OptimizedProject, SaveOptPath);

          ResObj := BuildSetpointsResultJson(WorkProj, SetRes, Controls, AWorkDir, EffectiveSeed,
            OptProjPath, ReportPath, SaveOptPath);
        end;

        try
          WriteJSONFileAtomic(ReportPath, ResObj);
        except
          ResObj.Free;
          raise;
        end;
        AJob.ResultObj := ResObj;
      end,
      ReqClone);
    Result := Job.StatusJSON;
  finally
    ReqClone.Free;
  end;
end;

function ExecuteExportLammps(const AParams: TJSONObject; AWorkDir: TWorkDir): TJSONObject;
var
  Proj: TPvdProject;
  BaseDir, OutDir, StampId, P: string;
  ProbeIdx, NumImpacts: Integer;
  ParticlesOverride: Int64;
  HasSeedOverride, UseGpu, DemandGpu: Boolean;
  SeedOverride: UInt64;
  Mats: TArray<TMaterialEntry>;
  Pipe: TMcpPipelineOutput;
  Summary: TLammpsExportSummary;
  SummaryParsed: TJSONValue;
  FilesObj: TJSONObject;
  Ead3dArr, Ead2dArr: TJSONArray;
begin
  LoadAndPrepareProject(AParams, AWorkDir, Proj, BaseDir);

  ProbeIdx := JSONArgs.OptInt(AParams, 'probe_index', 0);
  NumImpacts := JSONArgs.OptInt(AParams, 'impacts', 10000);
  if (NumImpacts <= 0) or (NumImpacts > MAX_MCP_IMPACTS) then
    raise EMCPError.Create('invalid_argument', Format('"impacts" must be in [1..%d]', [MAX_MCP_IMPACTS]));

  ParticlesOverride := ParseOptionalPositiveParticles(AParams, 'particles');
  SeedOverride := ParseOptionalSeed(AParams, HasSeedOverride);
  if JSONArgs.Has(AParams, 'split_molecular_impacts') then
    Proj.Simulation.SplitMolecularImpacts := JSONArgs.OptBool(AParams, 'split_molecular_impacts', True);

  UseGpu := ResolveDeviceGpuChoice(AParams, Proj.Simulation.UseGPU, DemandGpu);
  OutDir := ParseOptionalWritePath(AParams, 'out_dir', AWorkDir);

  ValidateProjectOrRaise(Proj);
  if (ProbeIdx < 0) or (ProbeIdx >= Length(Proj.MdProbes)) then
    raise EMCPError.Create('invalid_argument',
      Format('probe_index %d out of range (available md_probes: %d)',
        [ProbeIdx, Length(Proj.MdProbes)]));

  AWorkDir.ValidateProjectPaths(Proj, BaseDir, True);
  LoadProjectMaterialsOrRaise(Proj, Mats);

  ExecuteForwardPipeline(Proj, Mats, ParticlesOverride, HasSeedOverride, SeedOverride, UseGpu, Pipe);
  if DemandGpu and (not StartsText('GPU:', Pipe.DeviceUsed)) then
    raise EMCPError.Create('gpu_unavailable', 'GPU transport unavailable: ' + Pipe.DeviceUsed + ' ' + Pipe.GpuError, Pipe.GpuError);

  if (ProbeIdx < 0) or (ProbeIdx >= Length(Pipe.Transport.Probe3DEad)) or
     (ProbeIdx >= Length(Pipe.SheathResults)) then
    raise EMCPError.Create('invalid_argument',
      Format('probe_index %d unavailable in transport results', [ProbeIdx]));

  if OutDir = '' then
    OutDir := NewStampFolder(AWorkDir.OutputsDir, 'lammps', StampId)
  else if not TDirectory.Exists(OutDir) then
    TDirectory.CreateDirectory(OutDir);

  try
    Summary := ExportLammpsBundle(OutDir, Pipe.Project, Pipe.Transport,
      Pipe.SheathResults[ProbeIdx], ProbeIdx, NumImpacts, Pipe.EffectiveSeed);
  except
    on E: Exception do
      raise EMCPError.Create('invalid_argument', 'LAMMPS export failed: ' + E.Message, E.Message);
  end;

  Result := TJSONObject.Create;
  try
    Result.AddPair('status', 'ok');
    Result.AddPair('project_name', Pipe.Project.Name);
    Result.AddPair('probe_index', TJSONNumber.Create(ProbeIdx));
    Result.AddPair('probe_name', Pipe.Project.MdProbes[ProbeIdx].Name);
    Result.AddPair('device_used', Pipe.DeviceUsed);
    Result.AddPair('gpu_shader_mode', Pipe.GpuShaderMode);
    Result.AddPair('gpu_error', Pipe.GpuError);
    Result.AddPair('seed', TJSONNumber.Create(Pipe.EffectiveSeed));
    Result.AddPair('total_exported_rows', TJSONNumber.Create(Summary.TotalExportedRows));
    Result.AddPair('ead3d_count', TJSONNumber.Create(Length(Summary.Ead3DFiles)));
    Result.AddPair('ead2d_count', TJSONNumber.Create(Length(Summary.Ead2DFiles)));

    if TFile.Exists(Summary.SummaryJsonPath) then
    begin
      SummaryParsed := TJSONObject.ParseJSONValue(TFile.ReadAllText(Summary.SummaryJsonPath, TEncoding.UTF8));
      if SummaryParsed is TJSONObject then
        Result.AddPair('arrival_summary', TJSONObject(SummaryParsed))
      else
        SummaryParsed.Free;
    end;

    FilesObj := TJSONObject.Create;
    Result.AddPair('files', FilesObj);
    FilesObj.AddPair('out_dir', AWorkDir.RelativePath(Summary.OutDir));
    FilesObj.AddPair('arrival_summary_json', AWorkDir.RelativePath(Summary.SummaryJsonPath));
    FilesObj.AddPair('impacts_schedule_dat', AWorkDir.RelativePath(Summary.ImpactsSchedulePath));
    FilesObj.AddPair('deposit_script_in', AWorkDir.RelativePath(Summary.DepositScriptPath));
    Ead3dArr := TJSONArray.Create;
    FilesObj.AddPair('ead3d_files', Ead3dArr);
    for P in Summary.Ead3DFiles do
      Ead3dArr.Add(AWorkDir.RelativePath(P));
    Ead2dArr := TJSONArray.Create;
    FilesObj.AddPair('ead2d_files', Ead2dArr);
    for P in Summary.Ead2DFiles do
      Ead2dArr.Add(AWorkDir.RelativePath(P));
  except
    Result.Free;
    raise;
  end;
end;

function ReqJobId(const AParams: TJSONObject): string;
begin
  Result := Trim(JSONArgs.ReqStr(AParams, 'job_id'));
  if Result = '' then
    raise EMCPError.Create('invalid_argument', '"job_id" must not be empty');
end;

function ExecuteExportMask(const AParams: TJSONObject; AWorkDir: TWorkDir): TJSONObject;
var
  Proj: TPvdProject;
  ProjDir, OutDir, StampId, BaseName, PathDxf, PathSvg, PathCsv, Fmt: string;
  MaskIdx, I: Integer;
  FormatsArr: TJSONArray;
  WantDxf, WantSvg, WantCsv: Boolean;
  FilesObj: TJSONObject;
  CadSum: TMaskExportSummary;
begin
  LoadAndPrepareProject(AParams, AWorkDir, Proj, ProjDir);
  if Length(Proj.Masks) = 0 then
    raise EMCPError.Create('invalid_argument', 'Project contains no masks to export.');
  MaskIdx := JSONArgs.OptInt(AParams, 'mask_index', 0);
  if (MaskIdx < 0) or (MaskIdx >= Length(Proj.Masks)) then
    raise EMCPError.Create('invalid_argument', Format('mask_index %d out of range [0..%d]', [MaskIdx, High(Proj.Masks)]));

  OutDir := ParseOptionalWritePath(AParams, 'out_dir', AWorkDir);
  if OutDir = '' then
    OutDir := NewStampFolder(AWorkDir.OutputsDir, 'export_mask', StampId)
  else if not TDirectory.Exists(OutDir) then
    TDirectory.CreateDirectory(OutDir);

  WantDxf := True; WantSvg := True; WantCsv := True;
  FormatsArr := JSONArgs.OptArr(AParams, 'formats');
  if (FormatsArr <> nil) and (FormatsArr.Count > 0) then
  begin
    WantDxf := False; WantSvg := False; WantCsv := False;
    for I := 0 to FormatsArr.Count - 1 do
    begin
      Fmt := LowerCase(Trim(FormatsArr.Items[I].Value));
      if Fmt = 'dxf' then WantDxf := True
      else if Fmt = 'svg' then WantSvg := True
      else if Fmt = 'csv' then WantCsv := True;
    end;
  end;

  BaseName := Format('mask_%d_%s', [MaskIdx, StringReplace(Proj.Masks[MaskIdx].Id, ' ', '_', [rfReplaceAll])]);
  FilesObj := TJSONObject.Create;
  CadSum := Default(TMaskExportSummary);
  CadSum.MaskName := Proj.Masks[MaskIdx].Name;
  CadSum.MountLabel := MaskMountToStr(Proj.Masks[MaskIdx].Mount);
  if WantDxf then
  begin
    PathDxf := TPath.Combine(OutDir, BaseName + '.dxf');
    ExportMaskToDxf(Proj.Masks[MaskIdx], PathDxf);
    FilesObj.AddPair('dxf', AWorkDir.RelativePath(PathDxf));
  end;
  if WantSvg then
  begin
    PathSvg := TPath.Combine(OutDir, BaseName + '.svg');
    ExportMaskToSvg(Proj.Masks[MaskIdx], PathSvg, CadSum);
    FilesObj.AddPair('svg', AWorkDir.RelativePath(PathSvg));
  end;
  if WantCsv then
  begin
    PathCsv := TPath.Combine(OutDir, BaseName + '.csv');
    ExportMaskToCsv(Proj.Masks[MaskIdx], PathCsv);
    FilesObj.AddPair('csv', AWorkDir.RelativePath(PathCsv));
  end;

  Result := TJSONObject.Create;
  Result.AddPair('mask_index', TJSONNumber.Create(MaskIdx));
  Result.AddPair('mask_name', Proj.Masks[MaskIdx].Name);
  Result.AddPair('files', FilesObj);
end;

function ExecuteDesignMask(const AParams: TJSONObject; AWorkDir: TWorkDir; AJobs: TJobManager): TJSONObject;
var
  WorkProj: TPvdProject;
  ProjDir, OutDir, StampId, StrVal: string;
  Settings: TMaskDesignSettings;
  Arr: TJSONArray;
  I: Integer;
  EffectiveSeed: UInt64;
  WantDxf, WantSvg, WantCsv: Boolean;
  ReqClone: TJSONObject;
  Job: TJob;
begin
  LoadAndPrepareProject(AParams, AWorkDir, WorkProj, ProjDir);
  ValidateProjectOrRaise(WorkProj);
  AWorkDir.ValidateProjectPaths(WorkProj, ProjDir, True);

  Settings := CloneMaskDesignSettings(WorkProj.MaskDesign);
  Settings.Mount := StrToMaskMount(JSONArgs.OptStr(AParams, 'mount', MaskMountToStr(Settings.Mount)));
  Settings.MultiSourceMode := StrToMaskMultiSourceMode(JSONArgs.OptStr(AParams, 'multi_source_mode', MaskMultiSourceModeToStr(Settings.MultiSourceMode)));
  Arr := JSONArgs.OptArr(AParams, 'source_indices');
  if Arr <> nil then
  begin
    SetLength(Settings.SelectedSources, Arr.Count);
    for I := 0 to Arr.Count - 1 do
      Settings.SelectedSources[I] := Arr.Items[I].AsType<Integer>;
  end;
  StrVal := LowerCase(Trim(JSONArgs.OptStr(AParams, 'shape', 'auto')));
  if StrVal = 'auto' then
    Settings.AutoSelectShape := True
  else
  begin
    Settings.AutoSelectShape := False;
    Settings.ShapeKind := StrToMaskShape(StrVal);
  end;
  Settings.Polarity := StrToMaskPolarity(JSONArgs.OptStr(AParams, 'polarity', MaskPolarityToStr(Settings.Polarity)));
  Settings.Target.TargetKind := StrToMaskTargetKind(JSONArgs.OptStr(AParams, 'target_kind', MaskTargetKindToStr(Settings.Target.TargetKind)));
  Settings.Target.Axis1D := StrToMaskAxis1D(JSONArgs.OptStr(AParams, 'axis', MaskAxis1DToStr(Settings.Target.Axis1D)));
  Settings.Target.LinearSlopePerMm := JSONArgs.OptFloat(AParams, 'linear_slope', Settings.Target.LinearSlopePerMm);
  if JSONArgs.Has(AParams, 'roi_radius_mm') then
  begin
    Settings.Target.UseCircularRoi := True;
    Settings.Target.RoiRadiusMm := JSONArgs.OptFloat(AParams, 'roi_radius_mm', Settings.Target.RoiRadiusMm);
  end
  else if JSONArgs.Has(AParams, 'roi_margin_mm') then
  begin
    Settings.Target.UseCircularRoi := False;
    Settings.Target.RoiEdgeMarginMm := JSONArgs.OptFloat(AParams, 'roi_margin_mm', Settings.Target.RoiEdgeMarginMm);
  end;
  Settings.MinFeatureWidthMm := JSONArgs.OptFloat(AParams, 'min_feature_mm', Settings.MinFeatureWidthMm);
  Settings.MinTransmission := JSONArgs.OptFloat(AParams, 'min_transmission', Settings.MinTransmission);
  Settings.Particles := Min(Int64(MAX_MCP_PARTICLES), Max(Int64(1000), JSONArgs.OptInt64(AParams, 'particles', Settings.Particles)));
  Settings.VerifyFullMc := JSONArgs.OptBool(AParams, 'verify', Settings.VerifyFullMc);
  StrVal := LowerCase(Trim(JSONArgs.OptStr(AParams, 'device', 'auto')));
  Settings.UseGPU := (StrVal = 'gpu') or (StrVal = 'auto');

  WantDxf := True; WantSvg := True; WantCsv := True;
  Arr := JSONArgs.OptArr(AParams, 'export_formats');
  if (Arr <> nil) and (Arr.Count > 0) then
  begin
    WantDxf := False; WantSvg := False; WantCsv := False;
    for I := 0 to Arr.Count - 1 do
    begin
      StrVal := LowerCase(Trim(Arr.Items[I].Value));
      if StrVal = 'dxf' then WantDxf := True
      else if StrVal = 'svg' then WantSvg := True
      else if StrVal = 'csv' then WantCsv := True;
    end;
  end;

  OutDir := ParseOptionalWritePath(AParams, 'out_dir', AWorkDir);
  if OutDir = '' then
    OutDir := NewStampFolder(AWorkDir.OutputsDir, 'design_mask', StampId);
  EffectiveSeed := WorkProj.Simulation.Seed;
  if EffectiveSeed = 0 then EffectiveSeed := 42;

  ReqClone := TJSONObject(AParams.Clone);
  try
    Job := AJobs.Submit(jkOptimizeProcess, EffectiveSeed,
      procedure(AJob: TJob)
      var
        Res: TMaskDesignResult;
        ResObj, OutObj, FilesObj: TJSONObject;
        OutArr, WarnArr: TJSONArray;
        K: Integer;
        BaseName, ProjOutPath, PPath: string;
        CadSum: TMaskExportSummary;
      begin
        if not TDirectory.Exists(OutDir) then
          TDirectory.CreateDirectory(OutDir);
        Res := RunMaskDesign(WorkProj, Settings, ProjDir,
          procedure(const AInfo: TMaskOptProgressInfo)
          begin
            AJob.Progress(AInfo.Iteration, AInfo.BestCost, AInfo.Stage);
          end,
          AJob.CancelFlagPtr);
        ProjOutPath := TPath.Combine(OutDir, 'project_with_mask.pvdx');
        SaveProjectToFile(Res.UpdatedProject, ProjOutPath);

        FilesObj := TJSONObject.Create;
        FilesObj.AddPair('project_with_mask', AWorkDir.RelativePath(ProjOutPath));
        for K := 0 to High(Res.DesignedMasks) do
        begin
          BaseName := Format('mask_%d_%s', [K, StringReplace(Res.DesignedMasks[K].Id, ' ', '_', [rfReplaceAll])]);
          CadSum := Default(TMaskExportSummary);
          CadSum.MaskName := Res.DesignedMasks[K].Name;
          CadSum.MountLabel := MaskMountToStr(Res.DesignedMasks[K].Mount);
          if WantDxf then
          begin
            PPath := TPath.Combine(OutDir, BaseName + '.dxf');
            ExportMaskToDxf(Res.DesignedMasks[K], PPath);
            FilesObj.AddPair(BaseName + '_dxf', AWorkDir.RelativePath(PPath));
          end;
          if WantSvg then
          begin
            PPath := TPath.Combine(OutDir, BaseName + '.svg');
            ExportMaskToSvg(Res.DesignedMasks[K], PPath, CadSum);
            FilesObj.AddPair(BaseName + '_svg', AWorkDir.RelativePath(PPath));
          end;
          if WantCsv then
          begin
            PPath := TPath.Combine(OutDir, BaseName + '.csv');
            ExportMaskToCsv(Res.DesignedMasks[K], PPath);
            FilesObj.AddPair(BaseName + '_csv', AWorkDir.RelativePath(PPath));
          end;
        end;

        OutArr := TJSONArray.Create;
        for K := 0 to High(Res.SourceOutcomes) do
        begin
          OutObj := TJSONObject.Create;
          OutObj.AddPair('source_index', TJSONNumber.Create(Res.SourceOutcomes[K].SourceIndex));
          OutObj.AddPair('source_name', Res.SourceOutcomes[K].SourceName);
          OutObj.AddPair('unmasked_pv_pct', TJSONNumber.Create(SafeFinite(Res.SourceOutcomes[K].UnmaskedMetrics.PvPct)));
          OutObj.AddPair('replay_pv_pct', TJSONNumber.Create(SafeFinite(Res.SourceOutcomes[K].ReplayMetrics.PvPct)));
          OutObj.AddPair('replay_rms_pct', TJSONNumber.Create(SafeFinite(Res.SourceOutcomes[K].ReplayMetrics.RmsPct)));
          OutObj.AddPair('verified_pv_pct', TJSONNumber.Create(SafeFinite(Res.SourceOutcomes[K].VerifiedMetrics.PvPct)));
          OutObj.AddPair('verified_rms_pct', TJSONNumber.Create(SafeFinite(Res.SourceOutcomes[K].VerifiedMetrics.RmsPct)));
          OutObj.AddPair('transmission_pct', TJSONNumber.Create(SafeFinite(
            Res.SourceOutcomes[K].ReplayMetrics.TransmissionPct)));
          OutArr.AddElement(OutObj);
        end;

        WarnArr := TJSONArray.Create;
        for K := 0 to High(Res.Warnings) do
          WarnArr.Add(Res.Warnings[K]);

        ResObj := TJSONObject.Create;
        ResObj.AddPair('device_used', Res.DeviceUsed);
        ResObj.AddPair('mask_count', TJSONNumber.Create(Length(Res.DesignedMasks)));
        ResObj.AddPair('packet_count', TJSONNumber.Create(Res.PacketCount));
        ResObj.AddPair('verified_full_mc', TJSONBool.Create(Res.VerifiedFullMc));
        ResObj.AddPair('infeasible_absolute_target', TJSONBool.Create(Res.InfeasibleAbsoluteTarget));
        ResObj.AddPair('outcomes', OutArr);
        ResObj.AddPair('warnings', WarnArr);
        ResObj.AddPair('files', FilesObj);
        AJob.ResultObj := ResObj;
      end,
      ReqClone);
    Result := Job.StatusJSON;
  finally
    ReqClone.Free;
  end;
end;

procedure RegisterPvdMcpTools(ARegistry: TToolRegistry; AWorkDir: TWorkDir; AJobs: TJobManager);
var
  Schema: TJSONObject;
begin
  if ARegistry = nil then
    raise EMCPError.Create('invalid_argument', 'ARegistry must not be nil');
  if AWorkDir = nil then
    raise EMCPError.Create('invalid_argument', 'AWorkDir must not be nil');
  if AJobs = nil then
    raise EMCPError.Create('invalid_argument', 'AJobs must not be nil');

  Schema := SchemaObject([]);
  ARegistry.Register(
    'describe_server',
    'Describe server capabilities, live D3D11 GPU self-check status, units, presets, materials, limits, and tool summaries.',
    Schema,
    function(const AParams: TJSONObject): TJSONObject
    begin
      Result := ExecuteDescribeServer(ARegistry, AWorkDir);
    end);

  Schema := SchemaObject([]);
  AddProp(Schema, 'path', 'string', 'Project file path relative to --workdir or inside --allow-read.');
  AddProp(Schema, 'name', 'string', 'Project name under projects\<name>.pvdx (no path separators).');
  AddEnumProp(Schema, 'preset', 'Built-in preset name.', ['default_ads']);
  ARegistry.Register(
    'load_project',
    'Load and validate a .pvdx project from path, projects\<name>.pvdx, or built-in preset.',
    Schema,
    function(const AParams: TJSONObject): TJSONObject
    begin
      Result := ExecuteLoadProject(AParams, AWorkDir);
    end);

  Schema := SchemaObject(['project']);
  AddProp(Schema, 'project', 'object', 'Full .pvdx project JSON object.');
  AddProp(Schema, 'path', 'string', 'Destination path relative to --workdir.');
  AddProp(Schema, 'name', 'string', 'Destination name saved as projects\<name>.pvdx.');
  AddProp(Schema, 'overwrite', 'boolean', 'Allow overwriting an existing file (default false).');
  AddProp(Schema, 'validate', 'boolean', 'Validate project and nested paths before saving (default true).');
  ARegistry.Register(
    'save_project',
    'Validate and save a .pvdx project under --workdir (refusing inbox\ writes).',
    Schema,
    function(const AParams: TJSONObject): TJSONObject
    begin
      Result := ExecuteSaveProject(AParams, AWorkDir);
    end);

  Schema := SchemaObject([]);
  AddRefProp(Schema, 'filter', 'Optional case-insensitive list of material symbols or compound formulas.', StringArraySchema);
  AddProp(Schema, 'include_gases', 'boolean', 'Include background gas entries (default true).');
  ARegistry.Register(
    'list_materials',
    'List materials from materials.json with elemental components and oxide/nitride compound specs.',
    Schema,
    function(const AParams: TJSONObject): TJSONObject
    begin
      Result := ExecuteListMaterials(AParams);
    end);

  Schema := SchemaObject([]);
  AddProp(Schema, 'project', 'object', 'Inline .pvdx project object.');
  AddProp(Schema, 'project_path', 'string', 'Path to .pvdx project file.');
  AddProp(Schema, 'particles', 'integer', 'Optional Monte Carlo particle count override.');
  AddProp(Schema, 'seed', 'integer', 'Optional RNG seed override.');
  AddEnumProp(Schema, 'device', 'Compute device selection.', ['project', 'auto', 'cpu', 'gpu']);
  AddProp(Schema, 'out_dir', 'string', 'Optional output directory relative to --workdir.');
  AddProp(Schema, 'include_inline_centerline', 'boolean', 'Include centerline_x array in response (default true).');
  ARegistry.Register(
    'calc_flux',
    'Run steady-state Berg, 3D Monte Carlo transport, and bipolar sheath pipeline; write CSV maps and summary.',
    Schema,
    function(const AParams: TJSONObject): TJSONObject
    begin
      Result := ExecuteCalcFlux(AParams, AWorkDir);
    end);

  Schema := SchemaObject(['gas', 'max_sccm']);
  AddProp(Schema, 'project', 'object', 'Inline .pvdx project object.');
  AddProp(Schema, 'project_path', 'string', 'Path to .pvdx project file.');
  AddEnumProp(Schema, 'gas', 'Reactive gas to sweep.', ['O2', 'N2']);
  AddProp(Schema, 'max_sccm', 'number', 'Maximum reactive gas flow in sccm (>= 0).');
  AddProp(Schema, 'steps', 'integer', 'Sweep steps per branch (default 40).');
  AddProp(Schema, 'source_index', 'integer', 'Source index in project.sources (default 0).');
  AddProp(Schema, 'out_csv', 'string', 'Optional CSV path relative to --workdir.');
  AddProp(Schema, 'max_inline_points', 'integer', 'Include up/down arrays when total rows <= this limit (default 200).');
  ARegistry.Register(
    'calc_reactive_curve',
    'Compute Berg reactive poisoning up/down hysteresis sweep for O2 or N2 and write CSV.',
    Schema,
    function(const AParams: TJSONObject): TJSONObject
    begin
      Result := ExecuteCalcReactiveCurve(AParams, AWorkDir);
    end);

  Schema := SchemaObject([]);
  AddProp(Schema, 'project', 'object', 'Inline .pvdx project object.');
  AddProp(Schema, 'project_path', 'string', 'Path to .pvdx project file.');
  AddProp(Schema, 'population', 'integer', 'LFPSO swarm size override.');
  AddProp(Schema, 'iterations', 'integer', 'LFPSO max iterations override.');
  AddProp(Schema, 'fit_particles', 'integer', 'Monte Carlo particles per calibration evaluation.');
  AddProp(Schema, 'tolerance', 'number', 'Convergence tolerance override.');
  AddProp(Schema, 'seed', 'integer', 'Deterministic LFPSO/MC seed (GUID-drawn when omitted).');
  AddEnumProp(Schema, 'device', 'Compute device selection.', ['project', 'auto', 'cpu', 'gpu']);
  AddProp(Schema, 'save_calibrated_to', 'string', 'Optional path relative to --workdir to also save calibrated .pvdx.');
  ARegistry.Register(
    'fit_chamber',
    'Submit an asynchronous LFPSO chamber calibration job and return job status handle.',
    Schema,
    function(const AParams: TJSONObject): TJSONObject
    begin
      Result := ExecuteFitChamber(AParams, AWorkDir, AJobs);
    end);

  Schema := SchemaObject(['mode']);
  AddProp(Schema, 'project', 'object', 'Inline .pvdx project object.');
  AddProp(Schema, 'project_path', 'string', 'Path to .pvdx project file.');
  AddEnumProp(Schema, 'mode', 'Optimization mode.', ['blade_ramp', 'process_setpoints']);
  AddProp(Schema, 'blade_ramp', 'object', 'Parameters for blade_ramp mode (target_csv, target_profile, min_thick_A, max_thick_A, x_min_mm, x_max_mm, segments, max_speed_mms, min_speed_mms, max_accel_mms2, step_pitch_mm, smoothness_lambda, blade_start_x_mm, blade_end_x_mm).');
  AddProp(Schema, 'process_setpoints', 'object', 'Parameters for process_setpoints mode ({targets, controls?}).');
  AddProp(Schema, 'population', 'integer', 'LFPSO swarm size override.');
  AddProp(Schema, 'iterations', 'integer', 'LFPSO max iterations override.');
  AddProp(Schema, 'particles', 'integer', 'Monte Carlo particles override.');
  AddProp(Schema, 'seed', 'integer', 'Deterministic seed (GUID-drawn when omitted).');
  AddEnumProp(Schema, 'device', 'Compute device selection.', ['project', 'auto', 'cpu', 'gpu']);
  AddProp(Schema, 'save_optimized_to', 'string', 'Optional path relative to --workdir to also save optimized .pvdx.');
  ARegistry.Register(
    'optimize_process',
    'Submit an asynchronous blade_ramp NNLS or process_setpoints LFPSO optimization job.',
    Schema,
    function(const AParams: TJSONObject): TJSONObject
    begin
      Result := ExecuteOptimizeProcess(AParams, AWorkDir, AJobs);
    end);

  Schema := SchemaObject([]);
  AddProp(Schema, 'project', 'object', 'Inline .pvdx project object.');
  AddProp(Schema, 'project_path', 'string', 'Path to .pvdx project file.');
  AddProp(Schema, 'probe_index', 'integer', 'Index into project.md_probes (default 0).');
  AddProp(Schema, 'impacts', 'integer', 'Number of impact rows to sample (default 10000).');
  AddProp(Schema, 'particles', 'integer', 'Optional Monte Carlo particle count override.');
  AddProp(Schema, 'seed', 'integer', 'Optional RNG seed override.');
  AddProp(Schema, 'split_molecular_impacts', 'boolean', 'Dissociate molecular impacts for atomic MD potentials.');
  AddEnumProp(Schema, 'device', 'Compute device selection.', ['project', 'auto', 'cpu', 'gpu']);
  AddProp(Schema, 'out_dir', 'string', 'Optional output directory relative to --workdir.');
  ARegistry.Register(
    'export_lammps',
    'Run transport + sheath and export LAMMPS arrival distributions, impact schedule, and synchronized LEdit script.',
    Schema,
    function(const AParams: TJSONObject): TJSONObject
    begin
      Result := ExecuteExportLammps(AParams, AWorkDir);
    end);

  Schema := SchemaObject(['job_id']);
  AddProp(Schema, 'job_id', 'string', 'Job identifier returned by fit_chamber or optimize_process.');
  ARegistry.Register(
    'job_status',
    'Get current status of an asynchronous job.',
    Schema,
    function(const AParams: TJSONObject): TJSONObject
    begin
      Result := AJobs.Status(ReqJobId(AParams));
    end);

  Schema := SchemaObject(['job_id']);
  AddProp(Schema, 'job_id', 'string', 'Job identifier returned by fit_chamber or optimize_process.');
  AddProp(Schema, 'wait_s', 'number', 'Maximum wait duration in seconds (0..900, default 300).');
  ARegistry.Register(
    'job_wait',
    'Wait up to wait_s seconds for an asynchronous job to reach a terminal state.',
    Schema,
    function(const AParams: TJSONObject): TJSONObject
    var
      WaitS: Double;
    begin
      WaitS := JSONArgs.OptFloat(AParams, 'wait_s', DEF_JOB_WAIT_S);
      if (WaitS < 0.0) or (WaitS > MAX_JOB_WAIT_S) then
        raise EMCPError.Create('invalid_argument',
          Format('"wait_s" must be between 0 and %d seconds', [MAX_JOB_WAIT_S]));
      Result := AJobs.WaitFor(ReqJobId(AParams), Round(WaitS * 1000.0));
    end);

  Schema := SchemaObject(['job_id']);
  AddProp(Schema, 'job_id', 'string', 'Job identifier returned by fit_chamber or optimize_process.');
  ARegistry.Register(
    'job_result',
    'Retrieve the final result of a finished asynchronous job.',
    Schema,
    function(const AParams: TJSONObject): TJSONObject
    begin
      Result := AJobs.ResultOf(ReqJobId(AParams));
    end);

  Schema := SchemaObject(['job_id']);
  AddProp(Schema, 'job_id', 'string', 'Job identifier returned by fit_chamber or optimize_process.');
  ARegistry.Register(
    'cancel_job',
    'Request cancellation of a queued or running asynchronous job.',
    Schema,
    function(const AParams: TJSONObject): TJSONObject
    begin
      Result := AJobs.Cancel(ReqJobId(AParams));
    end);

  Schema := SchemaObject([]);
  AddProp(Schema, 'project', 'object', 'Inline .pvdx project object.');
  AddProp(Schema, 'project_path', 'string', 'Path to .pvdx project file.');
  AddEnumProp(Schema, 'mount', 'Mask mounting plane.', ['shutter', 'chimney', 'standalone']);
  AddEnumProp(Schema, 'multi_source_mode', 'Multi-source mode.', ['single', 'per_chimney', 'shared_shutter']);
  AddProp(Schema, 'source_indices', 'array', 'Optional list of 0-based source indices to include.');
  AddEnumProp(Schema, 'shape', 'Mask shape family.', ['auto', 'slit', 'polar', 'contour', 'grid2d']);
  AddEnumProp(Schema, 'polarity', 'Mask polarity.', ['aperture', 'blocker']);
  AddEnumProp(Schema, 'target_kind', 'Target thickness profile.', ['uniform', 'linear', 'poly', 'table1d', 'map2d']);
  AddEnumProp(Schema, 'axis', '1D target axis.', ['x', 'y', 'r']);
  AddProp(Schema, 'linear_slope', 'number', 'Linear target slope (relative per mm).');
  AddProp(Schema, 'roi_margin_mm', 'number', 'Clear-aperture rectangular edge margin (mm).');
  AddProp(Schema, 'roi_radius_mm', 'number', 'Clear-aperture circular ROI radius (mm).');
  AddProp(Schema, 'min_feature_mm', 'number', 'Minimum machinable feature width (mm).');
  AddProp(Schema, 'min_transmission', 'number', 'Minimum ROI flux transmission fraction (0..1).');
  AddProp(Schema, 'particles', 'integer', 'Monte Carlo particles per source for trajectory recording.');
  AddEnumProp(Schema, 'device', 'Compute device selection.', ['auto', 'cpu', 'gpu']);
  AddProp(Schema, 'verify', 'boolean', 'Run independent-seed full-MC verification.');
  AddRefProp(Schema, 'export_formats', 'Optional list of CAD export formats: dxf, svg, csv.', StringArraySchema);
  AddProp(Schema, 'out_dir', 'string', 'Optional output directory relative to --workdir.');
  ARegistry.Register(
    'design_mask',
    'Submit an asynchronous universal planar mask design job using exact recorded-trajectory replay.',
    Schema,
    function(const AParams: TJSONObject): TJSONObject
    begin
      Result := ExecuteDesignMask(AParams, AWorkDir, AJobs);
    end);

  Schema := SchemaObject([]);
  AddProp(Schema, 'project', 'object', 'Inline .pvdx project object.');
  AddProp(Schema, 'project_path', 'string', 'Path to .pvdx project file.');
  AddProp(Schema, 'mask_index', 'integer', 'Index into project.masks (default 0).');
  AddRefProp(Schema, 'formats', 'Optional list of CAD export formats: dxf, svg, csv.', StringArraySchema);
  AddProp(Schema, 'out_dir', 'string', 'Optional output directory relative to --workdir.');
  ARegistry.Register(
    'export_mask',
    'Export a project mask to DXF (R12 mm), SVG (1:1 mm), and CSV files inside --workdir.',
    Schema,
    function(const AParams: TJSONObject): TJSONObject
    begin
      Result := ExecuteExportMask(AParams, AWorkDir);
    end);
end;

end.
