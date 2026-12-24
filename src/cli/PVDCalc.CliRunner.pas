unit PVDCalc.CliRunner;

interface

uses
  System.SysUtils, System.Classes;

function RunCli(const AArgs: TArray<string>; AOutStream, AErrStream: TStream): Integer;

implementation

uses
  Winapi.Windows,
  System.IOUtils, System.Math, System.JSON, System.Diagnostics, System.StrUtils,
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

type
  TPipelineOutput = record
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

procedure WriteStreamText(AStream: TStream; const AText: string);
var
  Bytes: TBytes;
begin
  if (AStream = nil) or (AText = '') then
    Exit;
  Bytes := TEncoding.UTF8.GetBytes(AText);
  if Length(Bytes) > 0 then
    AStream.WriteBuffer(Bytes[0], Length(Bytes));
end;

procedure WriteStreamLine(AStream: TStream; const ALine: string);
begin
  WriteStreamText(AStream, ALine + sLineBreak);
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

function SafeFinite(AVal: Double): Double; inline;
begin
  if IsNan(AVal) or IsInfinite(AVal) then
    Result := 0.0
  else
    Result := AVal;
end;

function SpeciesKindToStr(AKind: TSpeciesKind): string;
begin
  case AKind of
    skTargetNeutral: Result := 'target_neutral';
    skReflectedGas: Result := 'reflected_gas';
    skPositiveIon: Result := 'positive_ion';
    skNegativeIon: Result := 'negative_ion';
    skCxNeutral: Result := 'cx_neutral';
  else
    Result := 'unknown';
  end;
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
  Result.AddPair('effective_Vp_V', TJSONNumber.Create(SafeFinite(ASheath.EffectiveVpV)));
  Result.AddPair('effective_surf_V', TJSONNumber.Create(SafeFinite(ASheath.EffectiveSurfV)));
  Result.AddPair('sheath_drop_V', TJSONNumber.Create(SafeFinite(ASheath.SheathDropV)));
  Result.AddPair('sheath_thickness_mm', TJSONNumber.Create(SafeFinite(ASheath.SheathThicknessMm)));
  Result.AddPair('ion_to_neutral_ratio', TJSONNumber.Create(SafeFinite(ASheath.IonToNeutralRatio)));
  Result.AddPair('electron_heating_Wcm2', TJSONNumber.Create(SafeFinite(ASheath.ElectronHeatingWCm2)));
  Result.AddPair('diagnostic_flags', BuildSheathFlagsJson(ASheath.Flags));
end;

function BuildBergJsonObject(const AState: TBergState): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.AddPair('theta_t_O', TJSONNumber.Create(SafeFinite(AState.ThetaTargetO)));
  Result.AddPair('theta_t_N', TJSONNumber.Create(SafeFinite(AState.ThetaTargetN)));
  Result.AddPair('theta_w_O', TJSONNumber.Create(SafeFinite(AState.ThetaWallO)));
  Result.AddPair('theta_w_N', TJSONNumber.Create(SafeFinite(AState.ThetaWallN)));
  Result.AddPair('p_O2_Pa', TJSONNumber.Create(SafeFinite(AState.PartialPressureO2Pa)));
  Result.AddPair('p_N2_Pa', TJSONNumber.Create(SafeFinite(AState.PartialPressureN2Pa)));
  Result.AddPair('V_d', TJSONNumber.Create(SafeFinite(AState.DischargeVoltageV)));
  Result.AddPair('residual_norm', TJSONNumber.Create(SafeFinite(AState.ResidualNorm)));
end;

procedure WriteUsage(AOutStream: TStream);
begin
  WriteStreamLine(AOutStream, 'Usage:');
  WriteStreamLine(AOutStream, '  PVDCalcCLI validate <project.pvdx>');
  WriteStreamLine(AOutStream, '  PVDCalcCLI reactive <project.pvdx> --gas <O2|N2> --max-sccm <val> [--steps <N>] --out <csv>');
  WriteStreamLine(AOutStream, '  PVDCalcCLI calc <project.pvdx> [--particles <N>] [--gpu] --out <dir>');
  WriteStreamLine(AOutStream, '  PVDCalcCLI fit <project.pvdx> [--pop <N>] [--iters <N>] [--particles <N>] [--seed <S>] [--gpu] --out <dir>');
  WriteStreamLine(AOutStream, '  PVDCalcCLI optimize <project.pvdx> --mode <blade_ramp|process_setpoints> [options] --out <dir>');
  WriteStreamLine(AOutStream, '  PVDCalcCLI mask-design <project.pvdx> [--mount shutter|chimney|standalone] [--mode single|per_chimney|shared_shutter] [--shape auto|slit|polar|contour|grid] [--polarity aperture|blocker] [--target uniform|linear|poly|csv] [--export-dxf] [--export-svg] [--export-csv] --out <dir>');
  WriteStreamLine(AOutStream, '  PVDCalcCLI export-lammps <project.pvdx> [--probe <idx>] [--impacts <N>] [--particles <N>] [--seed <S>] --out <dir>');
  WriteStreamLine(AOutStream, '  PVDCalcCLI gui [<project.pvdx>] [--dry-run]');
  WriteStreamLine(AOutStream, '  PVDCalcCLI --help');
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

function ResolveProjectRelativePath(const AProjectPath, ARelOrAbsPath: string): string;
var
  ProjDir, Candidate: string;
begin
  if TPath.IsPathRooted(ARelOrAbsPath) then
    Exit(ARelOrAbsPath);
  ProjDir := TPath.GetDirectoryName(TPath.GetFullPath(AProjectPath));
  if ProjDir <> '' then
  begin
    Candidate := TPath.Combine(ProjDir, ARelOrAbsPath);
    if TFile.Exists(Candidate) then
      Exit(Candidate);
  end;
  if TFile.Exists(ARelOrAbsPath) then
    Exit(ARelOrAbsPath);
  Result := ResolveDataFilePath(ARelOrAbsPath);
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

function WriteValidationResult(const AErrors: TArray<string>;
  AOutStream, AErrStream: TStream): Integer;
var
  Root: TJSONObject;
  ErrArr: TJSONArray;
  I: Integer;
begin
  Root := TJSONObject.Create;
  try
    Root.AddPair('valid', TJSONBool.Create(Length(AErrors) = 0));
    ErrArr := TJSONArray.Create;
    for I := 0 to High(AErrors) do
      ErrArr.Add(AErrors[I]);
    Root.AddPair('errors', ErrArr);
    WriteStreamLine(AOutStream, Root.Format(2));
  finally
    Root.Free;
  end;

  if Length(AErrors) = 0 then
    Result := 0
  else
  begin
    for I := 0 to High(AErrors) do
      WriteStreamLine(AErrStream, 'Validation error: ' + AErrors[I]);
    Result := 2;
  end;
end;

function ExecuteFullPipeline(const AProjectPath: string;
  AParticlesOverride: Int64; AHasSeedOverride: Boolean; ASeedOverride: UInt64;
  AForceGpu: Boolean; out AOut: TPipelineOutput; AErrStream: TStream): Integer;
var
  Stopwatch: TStopwatch;
  Proj: TPvdProject;
  Errors: TArray<string>;
  MatLib: TMaterialLibrary;
  Mats: TArray<TMaterialEntry>;
  BergInputs: TArray<TBergInput>;
  BergStates: TArray<TBergState>;
  TransportCfg: TTransportConfig;
  SheathIn: TSheathInput;
  I, P, NumSources, NumProbes: Integer;
  PressureArPa, PressureO2Pa, PressureN2Pa: Double;
  TotalPowerW, MeanMetalFlux, ProbeMetalFlux: Double;
  BFieldPath: string;
  SheathSeed: UInt64;
  UseGpu: Boolean;
begin
  AOut := Default(TPipelineOutput);
  Stopwatch := TStopwatch.StartNew;

  Proj := LoadProjectFromFile(AProjectPath);
  if not ValidateProject(Proj, Errors) then
  begin
    for I := 0 to High(Errors) do
      WriteStreamLine(AErrStream, 'Validation error: ' + Errors[I]);
    Exit(2);
  end;

  NumSources := Length(Proj.Sources);
  SetLength(Mats, NumSources);
  MatLib := TMaterialLibrary.Create;
  try
    MatLib.LoadFromFile(ResolveDataFilePath('materials.json'));
    for I := 0 to NumSources - 1 do
    begin
      if not MatLib.FindBySymbol(Proj.Sources[I].MaterialSymbol, Mats[I]) then
      begin
        WriteStreamLine(AErrStream,
          Format('Unknown material symbol "%s" on source %d', [Proj.Sources[I].MaterialSymbol, I]));
        Exit(1);
      end;
    end;
  finally
    MatLib.Free;
  end;

  SetLength(BergStates, NumSources);
  if Proj.Reactive.Enabled then
  begin
    SetLength(BergInputs, NumSources);
    for I := 0 to NumSources - 1 do
      BergInputs[I] := MakeBergInputForSource(Proj, Proj.Sources[I], Mats[I]);

    if (Proj.SourceMode = srmCosputter) and (NumSources > 1) then
      SolveBergCosputterSteadyState(BergInputs, BergStates,
        Proj.Reactive.InitThetaO, Proj.Reactive.InitThetaN)
    else
      for I := 0 to NumSources - 1 do
        BergStates[I] := SolveBergSteadyState(BergInputs[I],
          Proj.Reactive.InitThetaO, Proj.Reactive.InitThetaN);
  end
  else
  begin
    for I := 0 to NumSources - 1 do
      BergStates[I] := BuildNonReactiveSourceState(Mats[I],
        Proj.Sources[I].IonCurrentA, Proj.Sources[I].DischargePowerW, True);
  end;

  PressureArPa := MTorrToPa(Proj.Gas.PressureArMTorr);
  if Proj.Gas.PressureO2MTorr > 0.0 then
    PressureO2Pa := MTorrToPa(Proj.Gas.PressureO2MTorr)
  else if Proj.Reactive.Enabled and (NumSources > 0) then
    PressureO2Pa := BergStates[0].PartialPressureO2Pa
  else
    PressureO2Pa := 0.0;

  if Proj.Gas.PressureN2MTorr > 0.0 then
    PressureN2Pa := MTorrToPa(Proj.Gas.PressureN2MTorr)
  else if Proj.Reactive.Enabled and (NumSources > 0) then
    PressureN2Pa := BergStates[0].PartialPressureN2Pa
  else
    PressureN2Pa := 0.0;

  TransportCfg := Default(TTransportConfig);
  TransportCfg.Geometry := Proj.Chamber;
  TransportCfg.Geometry.Masks := BuildCompiledProjectMasks(Proj);
  if Proj.Substrate.WidthXMm > 0.0 then
    TransportCfg.Geometry.SubstrateWidthXMm := Proj.Substrate.WidthXMm;
  if Proj.Substrate.WidthYMm > 0.0 then
    TransportCfg.Geometry.SubstrateWidthYMm := Proj.Substrate.WidthYMm;
  if Proj.Substrate.HolderAreaMm2 > 0.0 then
    TransportCfg.Geometry.HolderAreaMm2 := Proj.Substrate.HolderAreaMm2;

  TransportCfg.SourceMode := Proj.SourceMode;
  SetLength(TransportCfg.Sources, NumSources);
  for I := 0 to NumSources - 1 do
  begin
    TransportCfg.Sources[I].Pose := Proj.Sources[I].Pose;
    TransportCfg.Sources[I].Material := Mats[I];
    if Proj.Sources[I].UseImportedBField then
    begin
      BFieldPath := ResolveProjectRelativePath(AProjectPath, Proj.Sources[I].BFieldCsvPath);
      TransportCfg.Sources[I].Racetrack := LoadBFieldCsvToRacetrack(BFieldPath,
        Proj.Sources[I].Pose.TargetRadiusMm);
    end
    else
      TransportCfg.Sources[I].Racetrack := CreateGaussianRacetrack(
        Proj.Sources[I].Pose.TargetRadiusMm,
        Proj.Sources[I].RacetrackR0Mm,
        Proj.Sources[I].RacetrackSigmaRMm);
    TransportCfg.Sources[I].IonCurrentA := Proj.Sources[I].IonCurrentA;
    TransportCfg.Sources[I].BergState := BergStates[I];
    TransportCfg.Sources[I].NegIonYieldOverride := Proj.Sources[I].NegIonYieldOverride;
  end;

  TransportCfg.SubstrateMotion := Proj.Substrate.Motion;
  TransportCfg.StaticFilterMode := Proj.Simulation.StaticFilterMode;
  TransportCfg.PressureArPa := PressureArPa;
  TransportCfg.PressureO2Pa := PressureO2Pa;
  TransportCfg.PressureN2Pa := PressureN2Pa;
  TransportCfg.GasTempK := Proj.Gas.GasTempK;
  TransportCfg.RarefactionAlpha := Proj.Gas.RarefactionAlpha;
  TransportCfg.Potential := Proj.Simulation.Potential;
  TransportCfg.ChiMinDeg := Proj.Simulation.ChiMinDeg;
  TransportCfg.GridNx := Proj.Simulation.GridNx;
  TransportCfg.GridNy := Proj.Simulation.GridNy;
  if AParticlesOverride > 0 then
    TransportCfg.NumParticles := AParticlesOverride
  else
    TransportCfg.NumParticles := Proj.Simulation.NumParticles;
  TransportCfg.DepositionTimeSec := Proj.Simulation.DepositionTimeSec;
  TransportCfg.IncludeResputtering := Proj.Substrate.IncludeResputtering;
  PopulateTransportSubstrateEtchConfig(Proj, TransportCfg);
  TransportCfg.RecordBladePackets := Proj.Simulation.RecordBladePackets;
  TransportCfg.UseTimeSlicedBlade := Proj.Simulation.UseTimeSlicedBlade;
  TransportCfg.BladeTrajectory := Proj.BladeTrajectory;
  TransportCfg.ShutterTrajectory := Proj.ShutterTrajectory;
  TransportCfg.HolderTrajectory := Proj.HolderTrajectory;
  TransportCfg.MdProbes := Proj.MdProbes;
  if AHasSeedOverride then
    TransportCfg.Seed := ASeedOverride
  else
    TransportCfg.Seed := Proj.Simulation.Seed;
  TransportCfg.NumThreads := Proj.Simulation.NumThreads;

  AOut.Project := Proj;
  AOut.BergStates := BergStates;
  AOut.EffectiveParticles := TransportCfg.NumParticles;
  AOut.EffectiveSeed := TransportCfg.Seed;
  UseGpu := Proj.Simulation.UseGPU or AForceGpu;
  AOut.Transport := RunTransportAuto(TransportCfg, UseGpu, AOut.DeviceUsed, AOut.GpuError);
  if StartsText('GPU:', AOut.DeviceUsed) then
    AOut.GpuShaderMode := TGpuTransportEvaluator.ShaderMode
  else
    AOut.GpuShaderMode := '';

  TotalPowerW := 0.0;
  for I := 0 to NumSources - 1 do
  begin
    if Proj.Sources[I].DischargePowerW > 0.0 then
      TotalPowerW := TotalPowerW + Proj.Sources[I].DischargePowerW
    else
      TotalPowerW := TotalPowerW + Proj.Sources[I].IonCurrentA * BergStates[I].DischargeVoltageV;
  end;

  if Proj.Substrate.IncludeIonBiasResputtering and (NumSources > 0) then
    ApplySheathResputteringForProject(Proj, Mats, TotalPowerW,
      PressureArPa, PressureO2Pa, PressureN2Pa, AOut.Transport);

  SheathIn := Default(TSheathInput);
  SheathIn.BiasMode := Proj.Substrate.BiasMode;
  SheathIn.BiasV := Proj.Substrate.BiasV;
  SheathIn.BiasOffV := Proj.Substrate.BiasOffV;
  SheathIn.BiasFreqKHz := Proj.Substrate.BiasFreqKHz;
  SheathIn.BiasDuty := Proj.Substrate.BiasDuty;
  SheathIn.IsInsulating := Proj.Substrate.IsInsulating;
  SheathIn.SubThicknessMm := Proj.Substrate.ThicknessMm;
  SheathIn.SubEpsilonR := Proj.Substrate.EpsilonR;
  SheathIn.HolderAreaMm2 := Proj.Substrate.HolderAreaMm2;
  SheathIn.WallAreaMm2 := Proj.Chamber.WallAreaMm2;
  SheathIn.PlasmaVp0V := Proj.Plasma.Vp0V;
  SheathIn.RfVpAmplitudeV := Proj.Plasma.RfVpAmplitudeV;
  SheathIn.ElectronTempEv := Proj.Plasma.ElectronTempEv;
  SheathIn.NiScale := Proj.Plasma.NiScale;
  SheathIn.MetalIonFrac := Proj.Plasma.MetalIonFrac;
  SheathIn.DissocO2Frac := Proj.Plasma.DissocO2Frac;
  SheathIn.DissocN2Frac := Proj.Plasma.DissocN2Frac;
  SheathIn.PressureArPa := PressureArPa;
  SheathIn.PressureO2Pa := PressureO2Pa;
  SheathIn.PressureN2Pa := PressureN2Pa;
  SheathIn.GasTempK := Proj.Gas.GasTempK;
  SheathIn.DischargePowerW := TotalPowerW;
  SheathIn.LiftDMm := Proj.Sources[0].Pose.LiftZMm;
  SheathIn.TargetMassAmu := Mats[0].MassAmu;

  MeanMetalFlux := ComputeMeanSubstrateMetalFlux(AOut.Transport);
  NumProbes := Length(AOut.Transport.Probe3DEad);
  if NumProbes > 0 then
  begin
    SetLength(AOut.SheathResults, NumProbes);
    for P := 0 to NumProbes - 1 do
    begin
      SheathIn.RadialOffsetMm := Hypot(
        AOut.Transport.Probe3DEad[P].XMm - Proj.Sources[0].Pose.CenterXMm,
        AOut.Transport.Probe3DEad[P].YMm - Proj.Sources[0].Pose.CenterYMm);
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
  Result := 0;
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

function CmdValidate(const AArgs: TArray<string>;
  AOutStream, AErrStream: TStream): Integer;
var
  Proj: TPvdProject;
  Errors: TArray<string>;
begin
  if Length(AArgs) < 2 then
  begin
    WriteStreamLine(AErrStream, 'Missing project path for validate');
    WriteUsage(AOutStream);
    Exit(1);
  end;
  if Length(AArgs) > 2 then
  begin
    WriteStreamLine(AErrStream, 'Unexpected argument for validate: ' + AArgs[2]);
    WriteUsage(AOutStream);
    Exit(1);
  end;

  Proj := LoadProjectFromFile(AArgs[1]);
  ValidateProject(Proj, Errors);
  Result := WriteValidationResult(Errors, AOutStream, AErrStream);
end;

function CmdReactive(const AArgs: TArray<string>;
  AOutStream, AErrStream: TStream): Integer;
var
  ProjPath, GasStr, OutCsvPath: string;
  MaxSccm: Double;
  HasMaxSccm, GasIsN2: Boolean;
  Steps, I: Integer;
  InvFS: TFormatSettings;
  Proj: TPvdProject;
  Errors: TArray<string>;
  MatLib: TMaterialLibrary;
  MatEntry: TMaterialEntry;
  BergIn: TBergInput;
  UpSweep, DownSweep: TArray<TBergSweepPoint>;
  SB: TStringBuilder;
  Pt: TBergSweepPoint;
  Root: TJSONObject;
begin
  if Length(AArgs) < 2 then
  begin
    WriteStreamLine(AErrStream, 'Missing arguments for reactive');
    WriteUsage(AOutStream);
    Exit(1);
  end;

  InvFS := TFormatSettings.Invariant;
  ProjPath := AArgs[1];
  GasStr := '';
  OutCsvPath := '';
  MaxSccm := 0.0;
  HasMaxSccm := False;
  Steps := 40;

  I := 2;
  while I < Length(AArgs) do
  begin
    if SameText(AArgs[I], '--gas') and (I + 1 < Length(AArgs)) then
    begin
      GasStr := UpperCase(Trim(AArgs[I + 1]));
      Inc(I, 2);
    end
    else if SameText(AArgs[I], '--max-sccm') and (I + 1 < Length(AArgs)) then
    begin
      if (not TryStrToFloat(AArgs[I + 1], MaxSccm, InvFS)) or
         IsNan(MaxSccm) or IsInfinite(MaxSccm) then
      begin
        WriteStreamLine(AErrStream, 'Invalid --max-sccm value: ' + AArgs[I + 1]);
        Exit(1);
      end;
      HasMaxSccm := True;
      Inc(I, 2);
    end
    else if SameText(AArgs[I], '--steps') and (I + 1 < Length(AArgs)) then
    begin
      if (not TryStrToInt(AArgs[I + 1], Steps)) or (Steps < 1) then
      begin
        WriteStreamLine(AErrStream, 'Invalid --steps value: ' + AArgs[I + 1]);
        Exit(1);
      end;
      Inc(I, 2);
    end
    else if SameText(AArgs[I], '--out') and (I + 1 < Length(AArgs)) then
    begin
      OutCsvPath := AArgs[I + 1];
      Inc(I, 2);
    end
    else
    begin
      WriteStreamLine(AErrStream, 'Unknown or incomplete option for reactive: ' + AArgs[I]);
      Exit(1);
    end;
  end;

  if (GasStr <> 'O2') and (GasStr <> 'N2') then
  begin
    WriteStreamLine(AErrStream, 'Option --gas must be O2 or N2');
    Exit(1);
  end;
  if (not HasMaxSccm) or IsNan(MaxSccm) or IsInfinite(MaxSccm) or (MaxSccm < 0.0) then
  begin
    WriteStreamLine(AErrStream, 'Option --max-sccm must be a non-negative number');
    Exit(1);
  end;
  if Trim(OutCsvPath) = '' then
  begin
    WriteStreamLine(AErrStream, 'Option --out <csv> is required');
    Exit(1);
  end;

  Proj := LoadProjectFromFile(ProjPath);
  if not ValidateProject(Proj, Errors) then
  begin
    for I := 0 to High(Errors) do
      WriteStreamLine(AErrStream, 'Validation error: ' + Errors[I]);
    Exit(2);
  end;

  MatLib := TMaterialLibrary.Create;
  try
    MatLib.LoadFromFile(ResolveDataFilePath('materials.json'));
    if not MatLib.FindBySymbol(Proj.Sources[0].MaterialSymbol, MatEntry) then
    begin
      WriteStreamLine(AErrStream, 'Unknown material symbol: ' + Proj.Sources[0].MaterialSymbol);
      Exit(1);
    end;
  finally
    MatLib.Free;
  end;

  BergIn := MakeBergInputForSource(Proj, Proj.Sources[0], MatEntry);
  GasIsN2 := (GasStr = 'N2');
  RunBergHysteresisSweep(BergIn, GasIsN2, MaxSccm, Steps, UpSweep, DownSweep);

  SB := TStringBuilder.Create((Length(UpSweep) + Length(DownSweep) + 2) * 120);
  try
    SB.AppendLine('direction,flow_sccm,theta_t_O,theta_t_N,theta_w_O,theta_w_N,p_O2_Pa,p_N2_Pa,V_discharge_V,residual_norm');
    for I := 0 to High(UpSweep) do
    begin
      Pt := UpSweep[I];
      SB.AppendLine(Format('up,%.8g,%.8g,%.8g,%.8g,%.8g,%.8g,%.8g,%.8g,%.8g',
        [SafeFinite(Pt.FlowSccm),
         SafeFinite(Pt.State.ThetaTargetO),
         SafeFinite(Pt.State.ThetaTargetN),
         SafeFinite(Pt.State.ThetaWallO),
         SafeFinite(Pt.State.ThetaWallN),
         SafeFinite(Pt.State.PartialPressureO2Pa),
         SafeFinite(Pt.State.PartialPressureN2Pa),
         SafeFinite(Pt.State.DischargeVoltageV),
         SafeFinite(Pt.State.ResidualNorm)], InvFS));
    end;
    for I := 0 to High(DownSweep) do
    begin
      Pt := DownSweep[I];
      SB.AppendLine(Format('down,%.8g,%.8g,%.8g,%.8g,%.8g,%.8g,%.8g,%.8g,%.8g',
        [SafeFinite(Pt.FlowSccm),
         SafeFinite(Pt.State.ThetaTargetO),
         SafeFinite(Pt.State.ThetaTargetN),
         SafeFinite(Pt.State.ThetaWallO),
         SafeFinite(Pt.State.ThetaWallN),
         SafeFinite(Pt.State.PartialPressureO2Pa),
         SafeFinite(Pt.State.PartialPressureN2Pa),
         SafeFinite(Pt.State.DischargeVoltageV),
         SafeFinite(Pt.State.ResidualNorm)], InvFS));
    end;
    WriteUtf8NoBom(OutCsvPath, SB.ToString);
  finally
    SB.Free;
  end;

  Root := TJSONObject.Create;
  try
    Root.AddPair('status', 'ok');
    Root.AddPair('gas', GasStr);
    Root.AddPair('rows', TJSONNumber.Create(Length(UpSweep) + Length(DownSweep)));
    Root.AddPair('out', OutCsvPath);
    WriteStreamLine(AOutStream, Root.ToJSON);
  finally
    Root.Free;
  end;
  Result := 0;
end;

function CmdCalc(const AArgs: TArray<string>;
  AOutStream, AErrStream: TStream): Integer;
var
  ProjPath, OutDir: string;
  ParticlesOverride: Int64;
  ForceGpu: Boolean;
  I, S, NumCells: Integer;
  Pipe: TPipelineOutput;
  ThickPath, RampPath, SummaryPath: string;
  RampMap: TArray<Double>;
  BladeRampWritten: Boolean;
  MinThick, MaxThick, MeanThick, SumThick, Val: Double;
  SpecMean, SpecMax, SpecSum: Double;
  Root, BergObj, SheathObj, SpecObj, SrcBergObj, ProbeSheathObj: TJSONObject;
  SpeciesArr, BergSrcArr, ProbesSheathArr: TJSONArray;
begin
  if Length(AArgs) < 2 then
  begin
    WriteStreamLine(AErrStream, 'Missing arguments for calc');
    WriteUsage(AOutStream);
    Exit(1);
  end;

  ProjPath := AArgs[1];
  OutDir := '';
  ParticlesOverride := 0;
  ForceGpu := False;

  I := 2;
  while I < Length(AArgs) do
  begin
    if SameText(AArgs[I], '--particles') and (I + 1 < Length(AArgs)) then
    begin
      if (not TryStrToInt64(AArgs[I + 1], ParticlesOverride)) or (ParticlesOverride <= 0) then
      begin
        WriteStreamLine(AErrStream, 'Invalid --particles value: ' + AArgs[I + 1]);
        Exit(1);
      end;
      Inc(I, 2);
    end
    else if SameText(AArgs[I], '--gpu') then
    begin
      ForceGpu := True;
      Inc(I);
    end
    else if SameText(AArgs[I], '--out') and (I + 1 < Length(AArgs)) then
    begin
      OutDir := AArgs[I + 1];
      Inc(I, 2);
    end
    else
    begin
      WriteStreamLine(AErrStream, 'Unknown or incomplete option for calc: ' + AArgs[I]);
      Exit(1);
    end;
  end;

  if Trim(OutDir) = '' then
  begin
    WriteStreamLine(AErrStream, 'Option --out <dir> is required');
    Exit(1);
  end;

  Result := ExecuteFullPipeline(ProjPath, ParticlesOverride, False, 0, ForceGpu, Pipe, AErrStream);
  if Result <> 0 then
    Exit;

  if not TDirectory.Exists(OutDir) then
    TDirectory.CreateDirectory(OutDir);

  ThickPath := TPath.Combine(OutDir, 'thickness_map_A.csv');
  WriteGridCsv(ThickPath, Pipe.Transport.ThicknessAngstrom,
    Pipe.Transport.GridNx, Pipe.Transport.GridNy);

  BladeRampWritten := False;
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
  SumThick := 0.0;
  if NumCells > 0 then
  begin
    MinThick := Pipe.Transport.ThicknessAngstrom[0];
    MaxThick := Pipe.Transport.ThicknessAngstrom[0];
    for I := 0 to NumCells - 1 do
    begin
      Val := Pipe.Transport.ThicknessAngstrom[I];
      if Val < MinThick then MinThick := Val;
      if Val > MaxThick then MaxThick := Val;
      SumThick := SumThick + Val;
    end;
    MeanThick := SumThick / NumCells;
  end
  else
    MeanThick := 0.0;

  SummaryPath := TPath.Combine(OutDir, 'summary.json');
  Root := TJSONObject.Create;
  try
    Root.AddPair('project_name', Pipe.Project.Name);
    Root.AddPair('device_used', Pipe.DeviceUsed);
    Root.AddPair('gpu_shader_mode', Pipe.GpuShaderMode);
    Root.AddPair('gpu_error', Pipe.GpuError);
    Root.AddPair('elapsed_ms', TJSONNumber.Create(SafeFinite(Pipe.TotalElapsedMs)));
    Root.AddPair('transport_elapsed_ms', TJSONNumber.Create(SafeFinite(Pipe.Transport.ElapsedMs)));
    Root.AddPair('grid_nx', TJSONNumber.Create(Pipe.Transport.GridNx));
    Root.AddPair('grid_ny', TJSONNumber.Create(Pipe.Transport.GridNy));
    Root.AddPair('num_particles', TJSONNumber.Create(Pipe.EffectiveParticles));
    Root.AddPair('total_substrate_hits', TJSONNumber.Create(Pipe.Transport.TotalSubstrateHits));
    Root.AddPair('truncated_particles', TJSONNumber.Create(Pipe.Transport.TruncatedParticles));
    Root.AddPair('truncated_particle_fraction', TJSONNumber.Create(SafeFinite(Pipe.Transport.TruncatedParticleFraction)));
    Root.AddPair('mc_rel_std_err_pct', TJSONNumber.Create(SafeFinite(Pipe.Transport.McRelStdErrPct)));
    Root.AddPair('thickness_units', 'A');
    Root.AddPair('mask_count', TJSONNumber.Create(Length(Pipe.Project.Masks)));
    Root.AddPair('min_thickness_A', TJSONNumber.Create(SafeFinite(MinThick)));
    Root.AddPair('mean_thickness_A', TJSONNumber.Create(SafeFinite(MeanThick)));
    Root.AddPair('max_thickness_A', TJSONNumber.Create(SafeFinite(MaxThick)));
    Root.AddPair('blade_ramp_written', TJSONBool.Create(BladeRampWritten));

    SpeciesArr := TJSONArray.Create;
    for S := 0 to High(Pipe.Transport.SpeciesNames) do
    begin
      SpecSum := 0.0;
      SpecMax := 0.0;
      if (S <= High(Pipe.Transport.FluxBySpecies)) and (Length(Pipe.Transport.FluxBySpecies[S]) > 0) then
      begin
        for I := 0 to High(Pipe.Transport.FluxBySpecies[S]) do
        begin
          Val := Pipe.Transport.FluxBySpecies[S][I];
          SpecSum := SpecSum + Val;
          if Val > SpecMax then
            SpecMax := Val;
        end;
        SpecMean := SpecSum / Length(Pipe.Transport.FluxBySpecies[S]);
      end
      else
        SpecMean := 0.0;

      SpecObj := TJSONObject.Create;
      SpecObj.AddPair('name', Pipe.Transport.SpeciesNames[S]);
      SpecObj.AddPair('kind', SpeciesKindToStr(Pipe.Transport.SpeciesKinds[S]));
      SpecObj.AddPair('mean_flux_mm2_s', TJSONNumber.Create(SafeFinite(SpecMean)));
      SpecObj.AddPair('max_flux_mm2_s', TJSONNumber.Create(SafeFinite(SpecMax)));
      SpeciesArr.AddElement(SpecObj);
    end;
    Root.AddPair('species_fluxes', SpeciesArr);

    BergObj := BuildBergJsonObject(Pipe.BergStates[0]);
    BergObj.AddPair('enabled', TJSONBool.Create(Pipe.Project.Reactive.Enabled));
    BergSrcArr := TJSONArray.Create;
    for I := 0 to High(Pipe.BergStates) do
    begin
      SrcBergObj := BuildBergJsonObject(Pipe.BergStates[I]);
      SrcBergObj.AddPair('source_name', Pipe.Project.Sources[I].Name);
      SrcBergObj.AddPair('material_symbol', Pipe.Project.Sources[I].MaterialSymbol);
      BergSrcArr.AddElement(SrcBergObj);
    end;
    BergObj.AddPair('sources', BergSrcArr);
    Root.AddPair('berg', BergObj);

    SheathObj := BuildSheathJsonObject(Pipe.PrimarySheath);
    if Length(Pipe.SheathResults) > 0 then
    begin
      ProbesSheathArr := TJSONArray.Create;
      for I := 0 to High(Pipe.SheathResults) do
      begin
        ProbeSheathObj := BuildSheathJsonObject(Pipe.SheathResults[I]);
        if I <= High(Pipe.Transport.Probe3DEad) then
          ProbeSheathObj.AddPair('probe_name', Pipe.Transport.Probe3DEad[I].Name);
        ProbesSheathArr.AddElement(ProbeSheathObj);
      end;
      SheathObj.AddPair('probes', ProbesSheathArr);
    end;
    Root.AddPair('sheath', SheathObj);

    WriteUtf8NoBom(SummaryPath, Root.Format(2) + sLineBreak);
    WriteStreamLine(AOutStream, Root.Format(2));
  finally
    Root.Free;
  end;

  Result := 0;
end;

function CmdExportLammps(const AArgs: TArray<string>;
  AOutStream, AErrStream: TStream): Integer;
var
  ProjPath, OutDir: string;
  ProbeIdx, NumImpacts, I: Integer;
  ParticlesOverride: Int64;
  HasSeedOverride: Boolean;
  SeedOverride: UInt64;
  Pipe: TPipelineOutput;
  Summary: TLammpsExportSummary;
  Root: TJSONObject;
begin
  if Length(AArgs) < 2 then
  begin
    WriteStreamLine(AErrStream, 'Missing arguments for export-lammps');
    WriteUsage(AOutStream);
    Exit(1);
  end;

  ProjPath := AArgs[1];
  OutDir := '';
  ProbeIdx := 0;
  NumImpacts := 10000;
  ParticlesOverride := 0;
  HasSeedOverride := False;
  SeedOverride := 0;

  I := 2;
  while I < Length(AArgs) do
  begin
    if SameText(AArgs[I], '--probe') and (I + 1 < Length(AArgs)) then
    begin
      if (not TryStrToInt(AArgs[I + 1], ProbeIdx)) or (ProbeIdx < 0) then
      begin
        WriteStreamLine(AErrStream, 'Invalid --probe index: ' + AArgs[I + 1]);
        Exit(1);
      end;
      Inc(I, 2);
    end
    else if SameText(AArgs[I], '--impacts') and (I + 1 < Length(AArgs)) then
    begin
      if (not TryStrToInt(AArgs[I + 1], NumImpacts)) or (NumImpacts <= 0) then
      begin
        WriteStreamLine(AErrStream, 'Invalid --impacts value: ' + AArgs[I + 1]);
        Exit(1);
      end;
      Inc(I, 2);
    end
    else if SameText(AArgs[I], '--particles') and (I + 1 < Length(AArgs)) then
    begin
      if (not TryStrToInt64(AArgs[I + 1], ParticlesOverride)) or (ParticlesOverride <= 0) then
      begin
        WriteStreamLine(AErrStream, 'Invalid --particles value: ' + AArgs[I + 1]);
        Exit(1);
      end;
      Inc(I, 2);
    end
    else if SameText(AArgs[I], '--seed') and (I + 1 < Length(AArgs)) then
    begin
      if not TryStrToUInt64(AArgs[I + 1], SeedOverride) then
      begin
        WriteStreamLine(AErrStream, 'Invalid --seed value: ' + AArgs[I + 1]);
        Exit(1);
      end;
      HasSeedOverride := True;
      Inc(I, 2);
    end
    else if SameText(AArgs[I], '--out') and (I + 1 < Length(AArgs)) then
    begin
      OutDir := AArgs[I + 1];
      Inc(I, 2);
    end
    else
    begin
      WriteStreamLine(AErrStream, 'Unknown or incomplete option for export-lammps: ' + AArgs[I]);
      Exit(1);
    end;
  end;

  if Trim(OutDir) = '' then
  begin
    WriteStreamLine(AErrStream, 'Option --out <dir> is required');
    Exit(1);
  end;

  Result := ExecuteFullPipeline(ProjPath, ParticlesOverride,
    HasSeedOverride, SeedOverride, False, Pipe, AErrStream);
  if Result <> 0 then
    Exit;

  if (ProbeIdx < 0) or (ProbeIdx >= Length(Pipe.Transport.Probe3DEad)) then
  begin
    WriteStreamLine(AErrStream,
      Format('Probe index %d out of range (available probes: %d)',
        [ProbeIdx, Length(Pipe.Transport.Probe3DEad)]));
    Exit(1);
  end;

  Summary := ExportLammpsBundle(OutDir, Pipe.Project, Pipe.Transport,
    Pipe.SheathResults[ProbeIdx], ProbeIdx, NumImpacts, Pipe.EffectiveSeed);

  Root := TJSONObject.Create;
  try
    Root.AddPair('status', 'ok');
    Root.AddPair('out_dir', Summary.OutDir);
    Root.AddPair('probe_index', TJSONNumber.Create(ProbeIdx));
    Root.AddPair('total_exported_rows', TJSONNumber.Create(Summary.TotalExportedRows));
    Root.AddPair('deposit_script', Summary.DepositScriptPath);
    Root.AddPair('impacts_schedule', Summary.ImpactsSchedulePath);
    Root.AddPair('arrival_summary', Summary.SummaryJsonPath);
    Root.AddPair('ead3d_count', TJSONNumber.Create(Length(Summary.Ead3DFiles)));
    Root.AddPair('ead2d_count', TJSONNumber.Create(Length(Summary.Ead2DFiles)));
    WriteStreamLine(AOutStream, Root.Format(2));
  finally
    Root.Free;
  end;

  Result := 0;
end;

function CsvEscape(const AValue: string): string;
begin
  if (Pos(',', AValue) > 0) or (Pos('"', AValue) > 0) or
     (Pos(#10, AValue) > 0) or (Pos(#13, AValue) > 0) then
    Result := '"' + StringReplace(AValue, '"', '""', [rfReplaceAll]) + '"'
  else
    Result := AValue;
end;

function CalDatasetKindToStr(AKind: TCalDatasetKind): string;
begin
  case AKind of
    cdkProfilmProfile: Result := 'profilm_profile';
    cdkXrcxRatePoint: Result := 'xrcx_rate_point';
    cdkReactiveHysteresis: Result := 'reactive_hysteresis';
    cdkTelemetryRun: Result := 'telemetry_run';
  else
    Result := 'unknown';
  end;
end;

function SetpointControlIdToStr(AControl: TSetpointControlId): string;
begin
  case AControl of
    scPressureArMTorr: Result := 'pressure_Ar_mTorr';
    scLiftZMm: Result := 'lift_z_mm';
    scDischargePowerW: Result := 'discharge_power_W';
    scIonCurrentA: Result := 'ion_current_A';
    scBiasV: Result := 'bias_V';
    scFlowO2Sccm: Result := 'flow_O2_sccm';
    scFlowN2Sccm: Result := 'flow_N2_sccm';
  else
    Result := 'unknown';
  end;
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

function CmdFit(const AArgs: TArray<string>;
  AOutStream, AErrStream: TStream): Integer;
var
  ProjPath, OutDir, ProjectDir: string;
  CalProjPath, ReportPath, ResidualsPath, GpuShaderMode: string;
  PopOverride, ItersOverride: Integer;
  ParticlesOverride: Int64;
  SeedOverride: UInt64;
  HasPop, HasIters, HasParticles, HasSeed, ForceGpu: Boolean;
  I: Integer;
  Proj: TPvdProject;
  Errors: TArray<string>;
  FitRes: TFitChamberResult;
  SB: TStringBuilder;
  InvFS: TFormatSettings;
  Root, ParamObj, ResObj: TJSONObject;
  ParamsArr, ResArr: TJSONArray;
begin
  if Length(AArgs) < 2 then
  begin
    WriteStreamLine(AErrStream, 'Missing arguments for fit');
    WriteUsage(AOutStream);
    Exit(1);
  end;

  ProjPath := AArgs[1];
  OutDir := '';
  PopOverride := 0;
  ItersOverride := 0;
  ParticlesOverride := 0;
  SeedOverride := 0;
  HasPop := False;
  HasIters := False;
  HasParticles := False;
  HasSeed := False;
  ForceGpu := False;

  I := 2;
  while I < Length(AArgs) do
  begin
    if SameText(AArgs[I], '--pop') and (I + 1 < Length(AArgs)) then
    begin
      if (not TryStrToInt(AArgs[I + 1], PopOverride)) or (PopOverride <= 0) then
      begin
        WriteStreamLine(AErrStream, 'Invalid --pop value: ' + AArgs[I + 1]);
        Exit(1);
      end;
      HasPop := True;
      Inc(I, 2);
    end
    else if SameText(AArgs[I], '--iters') and (I + 1 < Length(AArgs)) then
    begin
      if (not TryStrToInt(AArgs[I + 1], ItersOverride)) or (ItersOverride <= 0) then
      begin
        WriteStreamLine(AErrStream, 'Invalid --iters value: ' + AArgs[I + 1]);
        Exit(1);
      end;
      HasIters := True;
      Inc(I, 2);
    end
    else if SameText(AArgs[I], '--particles') and (I + 1 < Length(AArgs)) then
    begin
      if (not TryStrToInt64(AArgs[I + 1], ParticlesOverride)) or (ParticlesOverride <= 0) then
      begin
        WriteStreamLine(AErrStream, 'Invalid --particles value: ' + AArgs[I + 1]);
        Exit(1);
      end;
      HasParticles := True;
      Inc(I, 2);
    end
    else if SameText(AArgs[I], '--seed') and (I + 1 < Length(AArgs)) then
    begin
      if not TryStrToUInt64(AArgs[I + 1], SeedOverride) then
      begin
        WriteStreamLine(AErrStream, 'Invalid --seed value: ' + AArgs[I + 1]);
        Exit(1);
      end;
      HasSeed := True;
      Inc(I, 2);
    end
    else if SameText(AArgs[I], '--gpu') then
    begin
      ForceGpu := True;
      Inc(I);
    end
    else if SameText(AArgs[I], '--out') and (I + 1 < Length(AArgs)) then
    begin
      OutDir := AArgs[I + 1];
      Inc(I, 2);
    end
    else
    begin
      WriteStreamLine(AErrStream, 'Unknown or incomplete option for fit: ' + AArgs[I]);
      Exit(1);
    end;
  end;

  if Trim(OutDir) = '' then
  begin
    WriteStreamLine(AErrStream, 'Option --out <dir> is required');
    Exit(1);
  end;

  Proj := LoadProjectFromFile(ProjPath);
  if HasPop then
    Proj.Lfpso.Population := PopOverride;
  if HasIters then
    Proj.Lfpso.MaxIterations := ItersOverride;
  if HasParticles then
    Proj.Lfpso.FitParticles := ParticlesOverride;
  if HasSeed then
    Proj.Simulation.Seed := SeedOverride;
  if ForceGpu then
    Proj.Simulation.UseGPU := True;

  if not ValidateProject(Proj, Errors) then
  begin
    for I := 0 to High(Errors) do
      WriteStreamLine(AErrStream, 'Validation error: ' + Errors[I]);
    Exit(2);
  end;

  ProjectDir := TPath.GetDirectoryName(TPath.GetFullPath(ProjPath));
  try
    FitRes := FitChamberParameters(Proj, ProjectDir);
  except
    on E: EInvertedFitRange do
    begin
      WriteStreamLine(AErrStream, 'Validation error: ' + E.Message);
      Exit(2);
    end;
    on E: EPvdOptimizeError do
    begin
      WriteStreamLine(AErrStream, 'Fit error: ' + E.Message);
      Exit(2);
    end;
  end;

  if not TDirectory.Exists(OutDir) then
    TDirectory.CreateDirectory(OutDir);

  CalProjPath := TPath.Combine(OutDir, 'calibrated_project.pvdx');
  ReportPath := TPath.Combine(OutDir, 'fit_report.json');
  ResidualsPath := TPath.Combine(OutDir, 'residuals.csv');

  SaveProjectToFile(FitRes.CalibratedProject, CalProjPath);

  InvFS := TFormatSettings.Invariant;
  SB := TStringBuilder.Create((Length(FitRes.DatasetResiduals) + 2) * 96);
  try
    SB.AppendLine('dataset_name,kind,num_points,weighted_chi2,rmse,rel_rmse_pct');
    for I := 0 to High(FitRes.DatasetResiduals) do
    begin
      SB.AppendLine(Format('%s,%s,%d,%.8g,%.8g,%.8g',
        [CsvEscape(FitRes.DatasetResiduals[I].DatasetName),
         CsvEscape(CalDatasetKindToStr(FitRes.DatasetResiduals[I].Kind)),
         FitRes.DatasetResiduals[I].NumPoints,
         SafeFinite(FitRes.DatasetResiduals[I].WeightedChi2),
         SafeFinite(FitRes.DatasetResiduals[I].Rmse),
         SafeFinite(FitRes.DatasetResiduals[I].RelRmsePct)], InvFS));
    end;
    WriteUtf8NoBom(ResidualsPath, SB.ToString);
  finally
    SB.Free;
  end;

  if StartsText('GPU:', FitRes.DeviceUsed) then
    GpuShaderMode := TGpuTransportEvaluator.ShaderMode
  else
    GpuShaderMode := '';

  Root := TJSONObject.Create;
  try
    Root.AddPair('status', 'ok');
    Root.AddPair('project_name', Proj.Name);
    Root.AddPair('best_chi2', TJSONNumber.Create(SafeFinite(FitRes.BestChi2)));
    Root.AddPair('iterations_run', TJSONNumber.Create(FitRes.IterationsRun));
    Root.AddPair('evaluations_run', TJSONNumber.Create(FitRes.EvaluationsRun));
    Root.AddPair('device_used', FitRes.DeviceUsed);
    Root.AddPair('gpu_shader_mode', GpuShaderMode);
    Root.AddPair('gpu_error', FitRes.GpuError);
    Root.AddPair('elapsed_ms', TJSONNumber.Create(SafeFinite(FitRes.ElapsedMs)));

    ParamsArr := TJSONArray.Create;
    for I := 0 to High(FitRes.FittedParams) do
    begin
      ParamObj := TJSONObject.Create;
      ParamObj.AddPair('param', FitParamIdToStr(FitRes.FittedParams[I].Param));
      ParamObj.AddPair('source_index', TJSONNumber.Create(FitRes.FittedParams[I].SourceIndex));
      ParamObj.AddPair('value', TJSONNumber.Create(SafeFinite(FitRes.FittedParams[I].Value)));
      ParamObj.AddPair('min', TJSONNumber.Create(SafeFinite(FitRes.FittedParams[I].MinVal)));
      ParamObj.AddPair('max', TJSONNumber.Create(SafeFinite(FitRes.FittedParams[I].MaxVal)));
      ParamsArr.AddElement(ParamObj);
    end;
    Root.AddPair('fitted_params', ParamsArr);

    ResArr := TJSONArray.Create;
    for I := 0 to High(FitRes.DatasetResiduals) do
    begin
      ResObj := TJSONObject.Create;
      ResObj.AddPair('dataset_name', FitRes.DatasetResiduals[I].DatasetName);
      ResObj.AddPair('kind', CalDatasetKindToStr(FitRes.DatasetResiduals[I].Kind));
      ResObj.AddPair('num_points', TJSONNumber.Create(FitRes.DatasetResiduals[I].NumPoints));
      ResObj.AddPair('weighted_chi2', TJSONNumber.Create(SafeFinite(FitRes.DatasetResiduals[I].WeightedChi2)));
      ResObj.AddPair('rmse', TJSONNumber.Create(SafeFinite(FitRes.DatasetResiduals[I].Rmse)));
      ResObj.AddPair('rel_rmse_pct', TJSONNumber.Create(SafeFinite(FitRes.DatasetResiduals[I].RelRmsePct)));
      ResArr.AddElement(ResObj);
    end;
    Root.AddPair('dataset_residuals', ResArr);

    Root.AddPair('calibrated_project', CalProjPath);
    Root.AddPair('fit_report', ReportPath);
    Root.AddPair('residuals_csv', ResidualsPath);

    WriteUtf8NoBom(ReportPath, Root.Format(2) + sLineBreak);
    WriteStreamLine(AOutStream, Root.Format(2));
  finally
    Root.Free;
  end;

  Result := 0;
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
    AddBound(scLiftZMm, S, Max(30.0, 0.5 * CurZ), Max(250.0, 1.8 * CurZ), CurZ);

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

function CmdOptimize(const AArgs: TArray<string>;
  AOutStream, AErrStream: TStream): Integer;
var
  ProjPath, OutDir, ModeStr, TargetCsvPath, ResolvedCsvPath: string;
  OptProjPath, ReportPath, TrajPath, AchievedPath: string;
  GpuShaderMode: string;
  MinThickA, MaxThickA, XMinMm, XMaxMm, MaxSpeed, MaxAccel: Double;
  TargetRate, MaxNonUnif, TargetEdep, TargetJiJn: Double;
  Segments, PopOverride, ItersOverride: Integer;
  ParticlesOverride: Int64;
  HasMinThick, HasMaxThick, HasXMin, HasXMax: Boolean;
  HasTargetRate, HasMaxNonUnif, HasTargetEdep, HasTargetJiJn: Boolean;
  HasPop, HasIters, HasParticles, ForceGpu: Boolean;
  I, NumTargets: Integer;
  Proj: TPvdProject;
  Errors: TArray<string>;
  InvFS: TFormatSettings;
  WidthX, MinX, MaxX, Margin: Double;
  Prof: TProfilmProfile;
  BladeIn: TBladeRampOptimizeInput;
  BladeRes: TBladeRampOptimizeResult;
  Controls: TArray<TSetpointControlBound>;
  Targets: TProcessSetpointTargets;
  SetRes: TProcessSetpointsOptimizeResult;
  SB: TStringBuilder;
  Root, CtrlObj: TJSONObject;
  CtrlArr: TJSONArray;
begin
  if Length(AArgs) < 2 then
  begin
    WriteStreamLine(AErrStream, 'Missing arguments for optimize');
    WriteUsage(AOutStream);
    Exit(1);
  end;

  InvFS := TFormatSettings.Invariant;
  ProjPath := AArgs[1];
  OutDir := '';
  ModeStr := '';
  TargetCsvPath := '';
  MinThickA := 1000.0;
  MaxThickA := 2500.0;
  XMinMm := 0.0;
  XMaxMm := 0.0;
  Segments := 24;
  MaxSpeed := 2.0;
  MaxAccel := 5.0;
  TargetRate := 0.0;
  MaxNonUnif := 0.0;
  TargetEdep := 0.0;
  TargetJiJn := 0.0;
  PopOverride := 0;
  ItersOverride := 0;
  ParticlesOverride := 0;
  HasMinThick := False;
  HasMaxThick := False;
  HasXMin := False;
  HasXMax := False;
  HasTargetRate := False;
  HasMaxNonUnif := False;
  HasTargetEdep := False;
  HasTargetJiJn := False;
  HasPop := False;
  HasIters := False;
  HasParticles := False;
  ForceGpu := False;

  I := 2;
  while I < Length(AArgs) do
  begin
    if SameText(AArgs[I], '--mode') and (I + 1 < Length(AArgs)) then
    begin
      ModeStr := LowerCase(Trim(AArgs[I + 1]));
      Inc(I, 2);
    end
    else if SameText(AArgs[I], '--target-csv') and (I + 1 < Length(AArgs)) then
    begin
      TargetCsvPath := AArgs[I + 1];
      Inc(I, 2);
    end
    else if SameText(AArgs[I], '--min-thick-A') and (I + 1 < Length(AArgs)) then
    begin
      if (not TryStrToFloat(AArgs[I + 1], MinThickA, InvFS)) or IsNan(MinThickA) or IsInfinite(MinThickA) then
      begin
        WriteStreamLine(AErrStream, 'Invalid --min-thick-A value: ' + AArgs[I + 1]);
        Exit(1);
      end;
      HasMinThick := True;
      Inc(I, 2);
    end
    else if SameText(AArgs[I], '--max-thick-A') and (I + 1 < Length(AArgs)) then
    begin
      if (not TryStrToFloat(AArgs[I + 1], MaxThickA, InvFS)) or IsNan(MaxThickA) or IsInfinite(MaxThickA) then
      begin
        WriteStreamLine(AErrStream, 'Invalid --max-thick-A value: ' + AArgs[I + 1]);
        Exit(1);
      end;
      HasMaxThick := True;
      Inc(I, 2);
    end
    else if SameText(AArgs[I], '--x-min-mm') and (I + 1 < Length(AArgs)) then
    begin
      if (not TryStrToFloat(AArgs[I + 1], XMinMm, InvFS)) or IsNan(XMinMm) or IsInfinite(XMinMm) then
      begin
        WriteStreamLine(AErrStream, 'Invalid --x-min-mm value: ' + AArgs[I + 1]);
        Exit(1);
      end;
      HasXMin := True;
      Inc(I, 2);
    end
    else if SameText(AArgs[I], '--x-max-mm') and (I + 1 < Length(AArgs)) then
    begin
      if (not TryStrToFloat(AArgs[I + 1], XMaxMm, InvFS)) or IsNan(XMaxMm) or IsInfinite(XMaxMm) then
      begin
        WriteStreamLine(AErrStream, 'Invalid --x-max-mm value: ' + AArgs[I + 1]);
        Exit(1);
      end;
      HasXMax := True;
      Inc(I, 2);
    end
    else if SameText(AArgs[I], '--segments') and (I + 1 < Length(AArgs)) then
    begin
      if (not TryStrToInt(AArgs[I + 1], Segments)) or (Segments < 1) then
      begin
        WriteStreamLine(AErrStream, 'Invalid --segments value: ' + AArgs[I + 1]);
        Exit(1);
      end;
      Inc(I, 2);
    end
    else if SameText(AArgs[I], '--max-speed-mms') and (I + 1 < Length(AArgs)) then
    begin
      if (not TryStrToFloat(AArgs[I + 1], MaxSpeed, InvFS)) or IsNan(MaxSpeed) or
         IsInfinite(MaxSpeed) or (MaxSpeed <= 0.0) then
      begin
        WriteStreamLine(AErrStream, 'Invalid --max-speed-mms value: ' + AArgs[I + 1]);
        Exit(1);
      end;
      Inc(I, 2);
    end
    else if SameText(AArgs[I], '--max-accel-mms2') and (I + 1 < Length(AArgs)) then
    begin
      if (not TryStrToFloat(AArgs[I + 1], MaxAccel, InvFS)) or IsNan(MaxAccel) or
         IsInfinite(MaxAccel) or (MaxAccel < 0.0) then
      begin
        WriteStreamLine(AErrStream, 'Invalid --max-accel-mms2 value: ' + AArgs[I + 1]);
        Exit(1);
      end;
      Inc(I, 2);
    end
    else if SameText(AArgs[I], '--target-rate-As') and (I + 1 < Length(AArgs)) then
    begin
      if (not TryStrToFloat(AArgs[I + 1], TargetRate, InvFS)) or IsNan(TargetRate) or IsInfinite(TargetRate) then
      begin
        WriteStreamLine(AErrStream, 'Invalid --target-rate-As value: ' + AArgs[I + 1]);
        Exit(1);
      end;
      HasTargetRate := True;
      Inc(I, 2);
    end
    else if SameText(AArgs[I], '--max-nonunif-pct') and (I + 1 < Length(AArgs)) then
    begin
      if (not TryStrToFloat(AArgs[I + 1], MaxNonUnif, InvFS)) or IsNan(MaxNonUnif) or
         IsInfinite(MaxNonUnif) or (MaxNonUnif < 0.0) then
      begin
        WriteStreamLine(AErrStream, 'Invalid --max-nonunif-pct value: ' + AArgs[I + 1]);
        Exit(1);
      end;
      HasMaxNonUnif := True;
      Inc(I, 2);
    end
    else if SameText(AArgs[I], '--target-edep-eV') and (I + 1 < Length(AArgs)) then
    begin
      if (not TryStrToFloat(AArgs[I + 1], TargetEdep, InvFS)) or IsNan(TargetEdep) or IsInfinite(TargetEdep) then
      begin
        WriteStreamLine(AErrStream, 'Invalid --target-edep-eV value: ' + AArgs[I + 1]);
        Exit(1);
      end;
      HasTargetEdep := True;
      Inc(I, 2);
    end
    else if SameText(AArgs[I], '--target-ji-jn') and (I + 1 < Length(AArgs)) then
    begin
      if (not TryStrToFloat(AArgs[I + 1], TargetJiJn, InvFS)) or IsNan(TargetJiJn) or IsInfinite(TargetJiJn) then
      begin
        WriteStreamLine(AErrStream, 'Invalid --target-ji-jn value: ' + AArgs[I + 1]);
        Exit(1);
      end;
      HasTargetJiJn := True;
      Inc(I, 2);
    end
    else if SameText(AArgs[I], '--pop') and (I + 1 < Length(AArgs)) then
    begin
      if (not TryStrToInt(AArgs[I + 1], PopOverride)) or (PopOverride <= 0) then
      begin
        WriteStreamLine(AErrStream, 'Invalid --pop value: ' + AArgs[I + 1]);
        Exit(1);
      end;
      HasPop := True;
      Inc(I, 2);
    end
    else if SameText(AArgs[I], '--iters') and (I + 1 < Length(AArgs)) then
    begin
      if (not TryStrToInt(AArgs[I + 1], ItersOverride)) or (ItersOverride <= 0) then
      begin
        WriteStreamLine(AErrStream, 'Invalid --iters value: ' + AArgs[I + 1]);
        Exit(1);
      end;
      HasIters := True;
      Inc(I, 2);
    end
    else if SameText(AArgs[I], '--particles') and (I + 1 < Length(AArgs)) then
    begin
      if (not TryStrToInt64(AArgs[I + 1], ParticlesOverride)) or (ParticlesOverride <= 0) then
      begin
        WriteStreamLine(AErrStream, 'Invalid --particles value: ' + AArgs[I + 1]);
        Exit(1);
      end;
      HasParticles := True;
      Inc(I, 2);
    end
    else if SameText(AArgs[I], '--gpu') then
    begin
      ForceGpu := True;
      Inc(I);
    end
    else if SameText(AArgs[I], '--out') and (I + 1 < Length(AArgs)) then
    begin
      OutDir := AArgs[I + 1];
      Inc(I, 2);
    end
    else
    begin
      WriteStreamLine(AErrStream, 'Unknown or incomplete option for optimize: ' + AArgs[I]);
      Exit(1);
    end;
  end;

  if (ModeStr <> 'blade_ramp') and (ModeStr <> 'process_setpoints') then
  begin
    WriteStreamLine(AErrStream, 'Option --mode must be blade_ramp or process_setpoints');
    Exit(1);
  end;
  if Trim(OutDir) = '' then
  begin
    WriteStreamLine(AErrStream, 'Option --out <dir> is required');
    Exit(1);
  end;

  Proj := LoadProjectFromFile(ProjPath);
  if HasPop then
    Proj.Lfpso.Population := PopOverride;
  if HasIters then
    Proj.Lfpso.MaxIterations := ItersOverride;
  if HasParticles then
  begin
    Proj.Simulation.NumParticles := ParticlesOverride;
    Proj.Lfpso.FitParticles := ParticlesOverride;
  end;
  if ForceGpu then
    Proj.Simulation.UseGPU := True;

  if not ValidateProject(Proj, Errors) then
  begin
    for I := 0 to High(Errors) do
      WriteStreamLine(AErrStream, 'Validation error: ' + Errors[I]);
    Exit(2);
  end;

  if not TDirectory.Exists(OutDir) then
    TDirectory.CreateDirectory(OutDir);
  OptProjPath := TPath.Combine(OutDir, 'optimized_project.pvdx');
  ReportPath := TPath.Combine(OutDir, 'optimize_report.json');

  if ModeStr = 'blade_ramp' then
  begin
    BladeIn := Default(TBladeRampOptimizeInput);
    BladeIn.NumSegments := Segments;
    BladeIn.MaxSpeedMmPerS := MaxSpeed;
    BladeIn.MinSpeedMmPerS := 0.0;
    BladeIn.MaxAccelMmPerS2 := MaxAccel;
    BladeIn.StepPitchMm := 0.0025;
    BladeIn.SmoothnessLambda := 0.05;

    WidthX := Proj.Substrate.WidthXMm;
    if WidthX <= 0.0 then
      WidthX := Proj.Chamber.SubstrateWidthXMm;

    if Trim(TargetCsvPath) <> '' then
    begin
      if TFile.Exists(TargetCsvPath) then
        ResolvedCsvPath := TargetCsvPath
      else
        ResolvedCsvPath := ResolveProjectRelativePath(ProjPath, TargetCsvPath);
      Prof := LoadProfilmAsciiProfile(ResolvedCsvPath);
      NumTargets := Length(Prof.Points);
      if NumTargets < 2 then
      begin
        WriteStreamLine(AErrStream, 'Target CSV must contain at least 2 points');
        Exit(1);
      end;
      SetLength(BladeIn.TargetXMm, NumTargets);
      SetLength(BladeIn.TargetThicknessAngstrom, NumTargets);
      MinX := Prof.Points[0].XMm;
      MaxX := Prof.Points[0].XMm;
      for I := 0 to NumTargets - 1 do
      begin
        BladeIn.TargetXMm[I] := Prof.Points[I].XMm;
        BladeIn.TargetThicknessAngstrom[I] := Prof.Points[I].ThicknessAngstrom;
        if Prof.Points[I].XMm < MinX then MinX := Prof.Points[I].XMm;
        if Prof.Points[I].XMm > MaxX then MaxX := Prof.Points[I].XMm;
      end;
    end
    else
    begin
      if not HasMinThick then MinThickA := 1000.0;
      if not HasMaxThick then MaxThickA := 2500.0;
      if not HasXMin then XMinMm := -0.3 * WidthX;
      if not HasXMax then XMaxMm := 0.3 * WidthX;
      if XMaxMm <= XMinMm then
      begin
        WriteStreamLine(AErrStream, '--x-max-mm must exceed --x-min-mm');
        Exit(1);
      end;
      NumTargets := Max(25, Segments + 1);
      SetLength(BladeIn.TargetXMm, NumTargets);
      SetLength(BladeIn.TargetThicknessAngstrom, NumTargets);
      for I := 0 to NumTargets - 1 do
      begin
        BladeIn.TargetXMm[I] := XMinMm + (XMaxMm - XMinMm) * (I / (NumTargets - 1));
        BladeIn.TargetThicknessAngstrom[I] := MinThickA + (MaxThickA - MinThickA) * (I / (NumTargets - 1));
      end;
      MinX := XMinMm;
      MaxX := XMaxMm;
    end;

    Margin := Max(1.5, 0.1 * (MaxX - MinX));
    BladeIn.BladeStartXMm := MinX - Margin;
    BladeIn.BladeEndXMm := MaxX + Margin;

    try
      BladeRes := OptimizeBladeRampNNLS(Proj, BladeIn);
    except
      on E: EInvertedFitRange do
      begin
        WriteStreamLine(AErrStream, 'Validation error: ' + E.Message);
        Exit(2);
      end;
      on E: EPvdOptimizeError do
      begin
        WriteStreamLine(AErrStream, 'Optimize error: ' + E.Message);
        Exit(2);
      end;
    end;

    SaveProjectToFile(BladeRes.UpdatedProject, OptProjPath);
    TrajPath := TPath.Combine(OutDir, 'blade_trajectory.csv');
    AchievedPath := TPath.Combine(OutDir, 'achieved_ramp_A.csv');

    SB := TStringBuilder.Create((Length(BladeRes.Trajectory.TimesSec) + 2) * 48);
    try
      SB.AppendLine('time_sec,blade_pos_x_mm');
      for I := 0 to High(BladeRes.Trajectory.TimesSec) do
        SB.AppendLine(Format('%.8g,%.8g',
          [SafeFinite(BladeRes.Trajectory.TimesSec[I]),
           SafeFinite(BladeRes.Trajectory.BladePosXMm[I])], InvFS));
      WriteUtf8NoBom(TrajPath, SB.ToString);
    finally
      SB.Free;
    end;

    SB := TStringBuilder.Create((Length(BladeIn.TargetXMm) + 2) * 64);
    try
      SB.AppendLine('x_mm,target_thickness_A,achieved_thickness_A,error_A');
      for I := 0 to High(BladeIn.TargetXMm) do
        SB.AppendLine(Format('%.8g,%.8g,%.8g,%.8g',
          [SafeFinite(BladeIn.TargetXMm[I]),
           SafeFinite(BladeIn.TargetThicknessAngstrom[I]),
           SafeFinite(BladeRes.PredictedAtTargetsAngstrom[I]),
           SafeFinite(BladeRes.PredictedAtTargetsAngstrom[I] - BladeIn.TargetThicknessAngstrom[I])], InvFS));
      WriteUtf8NoBom(AchievedPath, SB.ToString);
    finally
      SB.Free;
    end;

    if StartsText('GPU:', BladeRes.DeviceUsed) then
      GpuShaderMode := TGpuTransportEvaluator.ShaderMode
    else
      GpuShaderMode := '';

    Root := TJSONObject.Create;
    try
      Root.AddPair('status', 'ok');
      Root.AddPair('mode', 'blade_ramp');
      Root.AddPair('project_name', Proj.Name);
      Root.AddPair('device_used', BladeRes.DeviceUsed);
      Root.AddPair('gpu_shader_mode', GpuShaderMode);
      Root.AddPair('gpu_error', BladeRes.GpuError);
      Root.AddPair('rmse_A', TJSONNumber.Create(SafeFinite(BladeRes.RmseAngstrom)));
      Root.AddPair('rel_rmse_pct', TJSONNumber.Create(SafeFinite(BladeRes.RelRmsePct)));
      Root.AddPair('total_duration_sec', TJSONNumber.Create(SafeFinite(BladeRes.TotalDurationSec)));
      Root.AddPair('max_speed_used_mms', TJSONNumber.Create(SafeFinite(BladeRes.MaxSpeedUsedMmPerS)));
      Root.AddPair('max_accel_used_mms2', TJSONNumber.Create(SafeFinite(BladeRes.MaxAccelUsedMmPerS2)));
      Root.AddPair('num_segments', TJSONNumber.Create(Length(BladeRes.SegmentDwellSec)));
      Root.AddPair('elapsed_ms', TJSONNumber.Create(SafeFinite(BladeRes.ElapsedMs)));
      Root.AddPair('optimized_project', OptProjPath);
      Root.AddPair('blade_trajectory_csv', TrajPath);
      Root.AddPair('achieved_ramp_csv', AchievedPath);
      Root.AddPair('optimize_report', ReportPath);
      WriteUtf8NoBom(ReportPath, Root.Format(2) + sLineBreak);
      WriteStreamLine(AOutStream, Root.Format(2));
    finally
      Root.Free;
    end;
  end
  else
  begin
    if (not HasTargetRate) and (not HasMaxNonUnif) and
       (not HasTargetEdep) and (not HasTargetJiJn) then
    begin
      WriteStreamLine(AErrStream,
        'process_setpoints requires at least one target (--target-rate-As, --max-nonunif-pct, --target-edep-eV, --target-ji-jn)');
      Exit(1);
    end;

    Targets := Default(TProcessSetpointTargets);
    Targets.HasTargetRate := HasTargetRate;
    Targets.TargetRateAngstromPerS := TargetRate;
    Targets.RateWeight := 1.0;
    Targets.HasMaxNonUniformity := HasMaxNonUnif;
    Targets.MaxNonUniformityPct := MaxNonUnif;
    Targets.UniformityWeight := 1.0;
    Targets.HasTargetDepEnergy := HasTargetEdep;
    Targets.TargetDepEnergyEv := TargetEdep;
    Targets.DepEnergyWeight := 1.0;
    Targets.HasTargetIonToNeutral := HasTargetJiJn;
    Targets.TargetIonToNeutralRatio := TargetJiJn;
    Targets.IonToNeutralWeight := 1.0;

    Controls := BuildDefaultSetpointControls(Proj, Targets);
    try
      SetRes := OptimizeProcessSetpoints(Proj, Controls, Targets);
    except
      on E: EInvertedFitRange do
      begin
        WriteStreamLine(AErrStream, 'Validation error: ' + E.Message);
        Exit(2);
      end;
      on E: EPvdOptimizeError do
      begin
        WriteStreamLine(AErrStream, 'Optimize error: ' + E.Message);
        Exit(2);
      end;
    end;

    SaveProjectToFile(SetRes.OptimizedProject, OptProjPath);
    if StartsText('GPU:', SetRes.DeviceUsed) then
      GpuShaderMode := TGpuTransportEvaluator.ShaderMode
    else
      GpuShaderMode := '';

    Root := TJSONObject.Create;
    try
      Root.AddPair('status', 'ok');
      Root.AddPair('mode', 'process_setpoints');
      Root.AddPair('project_name', Proj.Name);
      Root.AddPair('best_cost', TJSONNumber.Create(SafeFinite(SetRes.BestCost)));
      Root.AddPair('iterations_run', TJSONNumber.Create(SetRes.IterationsRun));
      Root.AddPair('device_used', SetRes.DeviceUsed);
      Root.AddPair('gpu_shader_mode', GpuShaderMode);
      Root.AddPair('gpu_error', SetRes.GpuError);
      Root.AddPair('achieved_rate_As', TJSONNumber.Create(SafeFinite(SetRes.AchievedRateAngstromPerS)));
      Root.AddPair('achieved_nonunif_pct', TJSONNumber.Create(SafeFinite(SetRes.AchievedNonUniformityPct)));
      Root.AddPair('achieved_edep_eV', TJSONNumber.Create(SafeFinite(SetRes.AchievedDepEnergyEv)));
      Root.AddPair('achieved_ji_jn', TJSONNumber.Create(SafeFinite(SetRes.AchievedIonToNeutralRatio)));
      Root.AddPair('elapsed_ms', TJSONNumber.Create(SafeFinite(SetRes.ElapsedMs)));

      CtrlArr := TJSONArray.Create;
      for I := 0 to High(Controls) do
      begin
        CtrlObj := TJSONObject.Create;
        CtrlObj.AddPair('control', SetpointControlIdToStr(Controls[I].Control));
        CtrlObj.AddPair('source_index', TJSONNumber.Create(Controls[I].SourceIndex));
        CtrlObj.AddPair('min', TJSONNumber.Create(SafeFinite(Controls[I].MinVal)));
        CtrlObj.AddPair('max', TJSONNumber.Create(SafeFinite(Controls[I].MaxVal)));
        CtrlObj.AddPair('value', TJSONNumber.Create(SafeFinite(GetSetpointControlValue(SetRes.OptimizedProject, Controls[I]))));
        CtrlArr.AddElement(CtrlObj);
      end;
      Root.AddPair('controls', CtrlArr);

      Root.AddPair('optimized_project', OptProjPath);
      Root.AddPair('optimize_report', ReportPath);
      WriteUtf8NoBom(ReportPath, Root.Format(2) + sLineBreak);
      WriteStreamLine(AOutStream, Root.Format(2));
    finally
      Root.Free;
    end;
  end;

  Result := 0;
end;

function ResolveGuiExePath: string;
var
  ExeDir, Candidate: string;
begin
  ExeDir := ExtractFileDir(ParamStr(0));
  Candidate := TPath.Combine(ExeDir, 'PVDCalc.exe');
  if TFile.Exists(Candidate) then
    Exit(TPath.GetFullPath(Candidate));
  Candidate := TPath.GetFullPath(TPath.Combine(ExeDir, '..\Release\PVDCalc.exe'));
  if TFile.Exists(Candidate) then
    Exit(Candidate);
  Candidate := TPath.GetFullPath(TPath.Combine(ExeDir, '..\..\..\..\out\bin\Win64\Release\PVDCalc.exe'));
  if TFile.Exists(Candidate) then
    Exit(Candidate);
  Candidate := TPath.GetFullPath(TPath.Combine(ExeDir, '..\..\out\bin\PVDCalc.exe'));
  if TFile.Exists(Candidate) then
    Exit(Candidate);
  Result := '';
end;

function CmdGui(const AArgs: TArray<string>;
  AOutStream, AErrStream: TStream): Integer;
var
  I: Integer;
  Arg, ProjectArg, ProjectPath, GuiExePath, CmdLine: string;
  DryRun: Boolean;
  Proj: TPvdProject;
  Errors: TArray<string>;
  SI: TStartupInfoW;
  PI: TProcessInformation;
  Root: TJSONObject;
begin
  DryRun := False;
  ProjectArg := '';

  I := 1;
  while I < Length(AArgs) do
  begin
    Arg := Trim(AArgs[I]);
    if SameText(Arg, '--dry-run') then
    begin
      DryRun := True;
      Inc(I);
    end
    else if (Arg <> '') and (Arg[1] = '-') then
    begin
      WriteStreamLine(AErrStream, 'Unknown option for gui: ' + Arg);
      Exit(1);
    end
    else if ProjectArg = '' then
    begin
      ProjectArg := Arg;
      Inc(I);
    end
    else
    begin
      WriteStreamLine(AErrStream, 'Unexpected argument for gui: ' + Arg);
      Exit(1);
    end;
  end;

  GuiExePath := ResolveGuiExePath;
  if GuiExePath = '' then
  begin
    WriteStreamLine(AErrStream, 'PVDCalc.exe not found next to CLI executable.');
    Exit(1);
  end;

  ProjectPath := '';
  if ProjectArg <> '' then
  begin
    if not TFile.Exists(ProjectArg) then
    begin
      WriteStreamLine(AErrStream, 'Project file not found: ' + ProjectArg);
      Exit(1);
    end;
    ProjectPath := TPath.GetFullPath(ProjectArg);
    Proj := LoadProjectFromFile(ProjectPath);
    if not ValidateProject(Proj, Errors) then
    begin
      for I := 0 to High(Errors) do
        WriteStreamLine(AErrStream, 'Validation error: ' + Errors[I]);
      Exit(2);
    end;
  end;

  if not DryRun then
  begin
    if ProjectPath <> '' then
      CmdLine := Format('"%s" "%s"', [GuiExePath, ProjectPath])
    else
      CmdLine := Format('"%s"', [GuiExePath]);
    UniqueString(CmdLine);

    ZeroMemory(@SI, SizeOf(SI));
    SI.cb := SizeOf(SI);
    ZeroMemory(@PI, SizeOf(PI));

    if not CreateProcessW(
      PChar(GuiExePath),
      PChar(CmdLine),
      nil,
      nil,
      False,
      0,
      nil,
      PChar(ExtractFileDir(GuiExePath)),
      SI,
      PI) then
    begin
      WriteStreamLine(AErrStream, Format('Failed to launch PVDCalc.exe (error %d)', [GetLastError]));
      Exit(1);
    end;
    CloseHandle(PI.hThread);
    CloseHandle(PI.hProcess);
  end;

  Root := TJSONObject.Create;
  try
    Root.AddPair('status', 'ok');
    Root.AddPair('gui_exe', GuiExePath);
    Root.AddPair('project', ProjectPath);
    Root.AddPair('launched', TJSONBool.Create(not DryRun));
    WriteStreamLine(AOutStream, Root.ToJSON);
  finally
    Root.Free;
  end;
  Result := 0;
end;

function CmdMaskDesign(const AArgs: TArray<string>; AOutStream, AErrStream: TStream): Integer;
var
  ProjectPath, OutDir, Arg, Val, BaseName: string;
  Proj: TPvdProject;
  Settings: TMaskDesignSettings;
  Res: TMaskDesignResult;
  I, Ix, Iy, Idx: Integer;
  ExportDxf, ExportSvg, ExportCsv: Boolean;
  SummaryObj, OutcomeObj: TJSONObject;
  MasksArr, OutcomesArr, WarnArr: TJSONArray;
  SB: TStringBuilder;
  CadSum: TMaskExportSummary;
  InvFS: TFormatSettings;
  HalfWx, HalfWy, Dx, Dy, Xc, Yc, VerVal: Double;
begin
  InvFS := TFormatSettings.Invariant;
  if Length(AArgs) < 2 then
  begin
    WriteStreamLine(AErrStream, 'mask-design requires <project.pvdx> and --out <dir>');
    Exit(1);
  end;
  ProjectPath := AArgs[1];
  if not TFile.Exists(ProjectPath) then
  begin
    WriteStreamLine(AErrStream, 'Project file not found: ' + ProjectPath);
    Exit(1);
  end;

  Proj := LoadProjectFromFile(ProjectPath);
  Settings := CloneMaskDesignSettings(Proj.MaskDesign);
  Settings.UseGPU := False;
  OutDir := '';
  ExportDxf := False;
  ExportSvg := False;
  ExportCsv := False;

  I := 2;
  while I < Length(AArgs) do
  begin
    Arg := LowerCase(Trim(AArgs[I]));
    if (Arg = '--out') and (I + 1 < Length(AArgs)) then
    begin
      OutDir := AArgs[I + 1];
      Inc(I, 2);
    end
    else if (Arg = '--mount') and (I + 1 < Length(AArgs)) then
    begin
      Settings.Mount := StrToMaskMount(AArgs[I + 1]);
      Inc(I, 2);
    end
    else if (Arg = '--mode') and (I + 1 < Length(AArgs)) then
    begin
      Settings.MultiSourceMode := StrToMaskMultiSourceMode(AArgs[I + 1]);
      Inc(I, 2);
    end
    else if (Arg = '--source') and (I + 1 < Length(AArgs)) then
    begin
      Val := LowerCase(Trim(AArgs[I + 1]));
      if Val = 'all' then
        SetLength(Settings.SelectedSources, 0)
      else
        Settings.SelectedSources := [StrToIntDef(Val, 0)];
      Inc(I, 2);
    end
    else if (Arg = '--shape') and (I + 1 < Length(AArgs)) then
    begin
      Val := LowerCase(Trim(AArgs[I + 1]));
      if Val = 'auto' then
        Settings.AutoSelectShape := True
      else
      begin
        Settings.AutoSelectShape := False;
        Settings.ShapeKind := StrToMaskShape(Val);
      end;
      Inc(I, 2);
    end
    else if (Arg = '--polarity') and (I + 1 < Length(AArgs)) then
    begin
      Settings.Polarity := StrToMaskPolarity(AArgs[I + 1]);
      Inc(I, 2);
    end
    else if (Arg = '--target') and (I + 1 < Length(AArgs)) then
    begin
      Settings.Target.TargetKind := StrToMaskTargetKind(AArgs[I + 1]);
      Inc(I, 2);
    end
    else if (Arg = '--slope') and (I + 1 < Length(AArgs)) then
    begin
      Settings.Target.LinearSlopePerMm := StrToFloatDef(AArgs[I + 1], 0.0, InvFS);
      Inc(I, 2);
    end
    else if (Arg = '--axis') and (I + 1 < Length(AArgs)) then
    begin
      Settings.Target.Axis1D := StrToMaskAxis1D(AArgs[I + 1]);
      Inc(I, 2);
    end
    else if (Arg = '--roi-margin-mm') and (I + 1 < Length(AArgs)) then
    begin
      Settings.Target.UseCircularRoi := False;
      Settings.Target.RoiEdgeMarginMm := StrToFloatDef(AArgs[I + 1], 2.0, InvFS);
      Inc(I, 2);
    end
    else if (Arg = '--roi-radius-mm') and (I + 1 < Length(AArgs)) then
    begin
      Settings.Target.UseCircularRoi := True;
      Settings.Target.RoiRadiusMm := StrToFloatDef(AArgs[I + 1], 20.0, InvFS);
      Inc(I, 2);
    end
    else if (Arg = '--min-feature-mm') and (I + 1 < Length(AArgs)) then
    begin
      Settings.MinFeatureWidthMm := StrToFloatDef(AArgs[I + 1], 1.0, InvFS);
      Inc(I, 2);
    end
    else if (Arg = '--min-trans') and (I + 1 < Length(AArgs)) then
    begin
      Settings.MinTransmission := StrToFloatDef(AArgs[I + 1], 0.25, InvFS);
      Inc(I, 2);
    end
    else if (Arg = '--z-mm') and (I + 1 < Length(AArgs)) then
    begin
      Settings.ZMm := StrToFloatDef(AArgs[I + 1], 45.0, InvFS);
      Inc(I, 2);
    end
    else if (Arg = '--z-offset-mm') and (I + 1 < Length(AArgs)) then
    begin
      Settings.ZOffsetMm := StrToFloatDef(AArgs[I + 1], 0.0, InvFS);
      Inc(I, 2);
    end
    else if (Arg = '--particles') and (I + 1 < Length(AArgs)) then
    begin
      Settings.Particles := StrToInt64Def(AArgs[I + 1], Settings.Particles);
      Inc(I, 2);
    end
    else if Arg = '--gpu' then
    begin
      Settings.UseGPU := True;
      Inc(I);
    end
    else if Arg = '--no-verify' then
    begin
      Settings.VerifyFullMc := False;
      Inc(I);
    end
    else if Arg = '--export-dxf' then
    begin
      ExportDxf := True;
      Inc(I);
    end
    else if Arg = '--export-svg' then
    begin
      ExportSvg := True;
      Inc(I);
    end
    else if Arg = '--export-csv' then
    begin
      ExportCsv := True;
      Inc(I);
    end
    else
      Inc(I);
  end;

  if OutDir = '' then
  begin
    WriteStreamLine(AErrStream, 'mask-design requires --out <dir>');
    Exit(1);
  end;
  if not TDirectory.Exists(OutDir) then
    TDirectory.CreateDirectory(OutDir);

  Res := RunMaskDesign(Proj, Settings, ExtractFileDir(ProjectPath));
  SaveProjectToFile(Res.UpdatedProject, TPath.Combine(OutDir, 'project_with_mask.pvdx'));

  for I := 0 to High(Res.DesignedMasks) do
  begin
    BaseName := Format('mask_%d_%s', [I, StringReplace(Res.DesignedMasks[I].Id, ' ', '_', [rfReplaceAll])]);
    CadSum := Default(TMaskExportSummary);
    CadSum.MaskName := Res.DesignedMasks[I].Name;
    CadSum.MountLabel := MaskMountToStr(Res.DesignedMasks[I].Mount);
    if I <= High(Res.SourceOutcomes) then
    begin
      CadSum.UnmaskedPvPct := Res.SourceOutcomes[I].UnmaskedMetrics.PvPct;
      if Res.VerifiedFullMc then
      begin
        CadSum.VerifiedPvPct := Res.SourceOutcomes[I].VerifiedMetrics.PvPct;
        CadSum.TransmissionPct := Res.SourceOutcomes[I].VerifiedMetrics.TransmissionPct;
      end
      else
      begin
        CadSum.VerifiedPvPct := Res.SourceOutcomes[I].ReplayMetrics.PvPct;
        CadSum.TransmissionPct := Res.SourceOutcomes[I].ReplayMetrics.TransmissionPct;
      end;
    end;
    if ExportDxf then
      ExportMaskToDxf(Res.DesignedMasks[I], TPath.Combine(OutDir, BaseName + '.dxf'));
    if ExportSvg then
      ExportMaskToSvg(Res.DesignedMasks[I], TPath.Combine(OutDir, BaseName + '.svg'), CadSum);
    if ExportCsv then
      ExportMaskToCsv(Res.DesignedMasks[I], TPath.Combine(OutDir, BaseName + '.csv'));
  end;

  if Length(Res.SourceOutcomes) > 0 then
  begin
    SB := TStringBuilder.Create(8192);
    try
      SB.AppendLine('x_mm,y_mm,roi,target_A,unmasked_A,replay_A,verified_A');
      HalfWx := 0.5 * Res.WidthXMm;
      HalfWy := 0.5 * Res.WidthYMm;
      Dx := Res.WidthXMm / Max(1, Res.GridNx);
      Dy := Res.WidthYMm / Max(1, Res.GridNy);
      for Iy := 0 to Res.GridNy - 1 do
      begin
        Yc := -HalfWy + (Iy + 0.5) * Dy;
        for Ix := 0 to Res.GridNx - 1 do
        begin
          Xc := -HalfWx + (Ix + 0.5) * Dx;
          Idx := Iy * Res.GridNx + Ix;
          if Idx <= High(Res.SourceOutcomes[0].VerifiedMapA) then
            VerVal := Res.SourceOutcomes[0].VerifiedMapA[Idx]
          else
            VerVal := 0.0;
          SB.Append(Format('%.4f,%.4f,%d,%.6f,%.6f,%.6f,%.6f',
            [Xc, Yc, Res.SourceOutcomes[0].RoiMask[Idx],
             Res.SourceOutcomes[0].TargetMapA[Idx],
             Res.SourceOutcomes[0].UnmaskedMapA[Idx],
             Res.SourceOutcomes[0].ReplayMapA[Idx],
             VerVal], InvFS));
          SB.AppendLine;
        end;
      end;
      WriteUtf8NoBom(TPath.Combine(OutDir, 'profile_comparison.csv'), SB.ToString);
    finally
      SB.Free;
    end;
  end;

  SummaryObj := TJSONObject.Create;
  try
    SummaryObj.AddPair('device_used', Res.DeviceUsed);
    SummaryObj.AddPair('packet_count', TJSONNumber.Create(Res.PacketCount));
    SummaryObj.AddPair('overflow_count', TJSONNumber.Create(Res.OverflowCount));
    SummaryObj.AddPair('verified_full_mc', TJSONBool.Create(Res.VerifiedFullMc));
    SummaryObj.AddPair('infeasible_absolute_target', TJSONBool.Create(Res.InfeasibleAbsoluteTarget));
    SummaryObj.AddPair('suggested_min_dep_time_sec', TJSONNumber.Create(SafeFinite(Res.SuggestedMinDepTimeSec)));
    SummaryObj.AddPair('elapsed_ms', TJSONNumber.Create(SafeFinite(Res.ElapsedMs)));

    MasksArr := TJSONArray.Create;
    for I := 0 to High(Res.DesignedMasks) do
      MasksArr.Add(Res.DesignedMasks[I].Name);
    SummaryObj.AddPair('masks', MasksArr);

    OutcomesArr := TJSONArray.Create;
    for I := 0 to High(Res.SourceOutcomes) do
    begin
      OutcomeObj := TJSONObject.Create;
      OutcomeObj.AddPair('source_index', TJSONNumber.Create(Res.SourceOutcomes[I].SourceIndex));
      OutcomeObj.AddPair('source_name', Res.SourceOutcomes[I].SourceName);
      OutcomeObj.AddPair('unmasked_pv_pct', TJSONNumber.Create(SafeFinite(Res.SourceOutcomes[I].UnmaskedMetrics.PvPct)));
      OutcomeObj.AddPair('replay_pv_pct', TJSONNumber.Create(SafeFinite(Res.SourceOutcomes[I].ReplayMetrics.PvPct)));
      OutcomeObj.AddPair('replay_rms_pct', TJSONNumber.Create(SafeFinite(Res.SourceOutcomes[I].ReplayMetrics.RmsPct)));
      OutcomeObj.AddPair('replay_transmission_pct', TJSONNumber.Create(SafeFinite(Res.SourceOutcomes[I].ReplayMetrics.TransmissionPct)));
      OutcomeObj.AddPair('verified_pv_pct', TJSONNumber.Create(SafeFinite(Res.SourceOutcomes[I].VerifiedMetrics.PvPct)));
      OutcomeObj.AddPair('verified_rms_pct', TJSONNumber.Create(SafeFinite(Res.SourceOutcomes[I].VerifiedMetrics.RmsPct)));
      OutcomeObj.AddPair('verified_transmission_pct', TJSONNumber.Create(SafeFinite(Res.SourceOutcomes[I].VerifiedMetrics.TransmissionPct)));
      OutcomesArr.AddElement(OutcomeObj);
    end;
    SummaryObj.AddPair('outcomes', OutcomesArr);

    WarnArr := TJSONArray.Create;
    for I := 0 to High(Res.Warnings) do
      WarnArr.Add(Res.Warnings[I]);
    SummaryObj.AddPair('warnings', WarnArr);

    WriteUtf8NoBom(TPath.Combine(OutDir, 'mask_summary.json'), SummaryObj.ToJSON);
    WriteStreamLine(AOutStream, Format('Mask design complete: %d mask(s), %d packets, %.1f ms -> %s',
      [Length(Res.DesignedMasks), Res.PacketCount, Res.ElapsedMs, OutDir]));
  finally
    SummaryObj.Free;
  end;
  Result := 0;
end;

function RunCli(const AArgs: TArray<string>; AOutStream, AErrStream: TStream): Integer;
var
  Cmd: string;
begin
  try
    if Length(AArgs) = 0 then
    begin
      WriteStreamLine(AErrStream, 'No command specified.');
      WriteUsage(AOutStream);
      Exit(1);
    end;

    Cmd := LowerCase(Trim(AArgs[0]));
    if (Cmd = '--help') or (Cmd = '-h') or (Cmd = 'help') then
    begin
      WriteUsage(AOutStream);
      Exit(0);
    end
    else if Cmd = 'validate' then
      Result := CmdValidate(AArgs, AOutStream, AErrStream)
    else if Cmd = 'reactive' then
      Result := CmdReactive(AArgs, AOutStream, AErrStream)
    else if Cmd = 'calc' then
      Result := CmdCalc(AArgs, AOutStream, AErrStream)
    else if Cmd = 'fit' then
      Result := CmdFit(AArgs, AOutStream, AErrStream)
    else if Cmd = 'optimize' then
      Result := CmdOptimize(AArgs, AOutStream, AErrStream)
    else if Cmd = 'mask-design' then
      Result := CmdMaskDesign(AArgs, AOutStream, AErrStream)
    else if Cmd = 'export-lammps' then
      Result := CmdExportLammps(AArgs, AOutStream, AErrStream)
    else if Cmd = 'gui' then
      Result := CmdGui(AArgs, AOutStream, AErrStream)
    else
    begin
      WriteStreamLine(AErrStream, 'Unknown command: ' + AArgs[0]);
      WriteUsage(AOutStream);
      Result := 1;
    end;
  except
    on E: Exception do
    begin
      WriteStreamLine(AErrStream, E.ClassName + ': ' + E.Message);
      Result := 1;
    end;
  end;
end;

end.
