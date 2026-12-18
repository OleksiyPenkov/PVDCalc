unit PVDCalc.CliRunner;

interface

uses
  System.SysUtils, System.Classes;

function RunCli(const AArgs: TArray<string>; AOutStream, AErrStream: TStream): Integer;

implementation

uses
  System.IOUtils, System.Math, System.JSON, System.Diagnostics,
  PVDCalc.Types,
  PVDCalc.Materials,
  PVDCalc.BergReactive,
  PVDCalc.TargetBCA,
  PVDCalc.Geometry,
  PVDCalc.TransportMC,
  PVDCalc.SheathBipolar,
  PVDCalc.ProjectIO,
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
  WriteStreamLine(AOutStream, '  PVDCalcCLI calc <project.pvdx> [--particles <N>] --out <dir>');
  WriteStreamLine(AOutStream, '  PVDCalcCLI export-lammps <project.pvdx> [--probe <idx>] [--impacts <N>] [--particles <N>] [--seed <S>] --out <dir>');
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

function ComputeMeanSubstrateMetalFlux(const ATransport: TTransportResult): Double;
var
  S, I, NumCells: Integer;
  SumFlux: Double;
begin
  NumCells := ATransport.GridNx * ATransport.GridNy;
  if NumCells <= 0 then
    Exit(0.0);
  SumFlux := 0.0;
  for S := 0 to High(ATransport.SpeciesKinds) do
  begin
    if ATransport.SpeciesKinds[S] <> skTargetNeutral then
      Continue;
    if S > High(ATransport.FluxBySpecies) then
      Continue;
    for I := 0 to Min(NumCells - 1, High(ATransport.FluxBySpecies[S])) do
      SumFlux := SumFlux + ATransport.FluxBySpecies[S][I];
  end;
  Result := SumFlux / NumCells;
end;

function ComputeProbeMetalFlux(const AProbe: TProbeEad3D;
  AFallbackMeanFlux: Double): Double;
var
  S: Integer;
begin
  Result := 0.0;
  for S := 0 to High(AProbe.Species) do
    if AProbe.Species[S].Kind = skTargetNeutral then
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
  out AOut: TPipelineOutput; AErrStream: TStream): Integer;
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
      SolveBergCosputterSteadyState(BergInputs, BergStates)
    else
      for I := 0 to NumSources - 1 do
        BergStates[I] := SolveBergSteadyState(BergInputs[I],
          Proj.Reactive.InitThetaO, Proj.Reactive.InitThetaN);
  end
  else
  begin
    for I := 0 to NumSources - 1 do
    begin
      BergStates[I] := Default(TBergState);
      if Mats[I].MetallicVoltageV > 0.0 then
        BergStates[I].DischargeVoltageV := Mats[I].MetallicVoltageV
      else
        BergStates[I].DischargeVoltageV := 500.0;
      BergStates[I].EffectiveGammaSEE := Mats[I].GammaSEE;
      BergStates[I].EffectiveMetalYield := Mats[I].MetallicYieldAt500eV;
    end;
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
  TransportCfg.RecordBladePackets := Proj.Simulation.RecordBladePackets;
  TransportCfg.UseTimeSlicedBlade := Proj.Simulation.UseTimeSlicedBlade;
  TransportCfg.BladeTrajectory := Proj.BladeTrajectory;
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
  AOut.Transport := RunTransportMC(TransportCfg);

  TotalPowerW := 0.0;
  for I := 0 to NumSources - 1 do
  begin
    if Proj.Sources[I].DischargePowerW > 0.0 then
      TotalPowerW := TotalPowerW + Proj.Sources[I].DischargePowerW
    else
      TotalPowerW := TotalPowerW + Proj.Sources[I].IonCurrentA * BergStates[I].DischargeVoltageV;
  end;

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
      SheathSeed := TransportCfg.Seed xor (UInt64(P + 1) * UInt64($9E3779B97F4A7C15));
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
  SB := TStringBuilder.Create(AGridNx * AGridNy * 12);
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

  Result := ExecuteFullPipeline(ProjPath, ParticlesOverride, False, 0, Pipe, AErrStream);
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
    Root.AddPair('elapsed_ms', TJSONNumber.Create(SafeFinite(Pipe.TotalElapsedMs)));
    Root.AddPair('transport_elapsed_ms', TJSONNumber.Create(SafeFinite(Pipe.Transport.ElapsedMs)));
    Root.AddPair('grid_nx', TJSONNumber.Create(Pipe.Transport.GridNx));
    Root.AddPair('grid_ny', TJSONNumber.Create(Pipe.Transport.GridNy));
    Root.AddPair('num_particles', TJSONNumber.Create(Pipe.EffectiveParticles));
    Root.AddPair('thickness_units', 'A');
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
    HasSeedOverride, SeedOverride, Pipe, AErrStream);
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
    else if Cmd = 'export-lammps' then
      Result := CmdExportLammps(AArgs, AOutStream, AErrStream)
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
