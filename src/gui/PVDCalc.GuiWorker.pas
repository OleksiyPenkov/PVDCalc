unit PVDCalc.GuiWorker;

interface

uses
  System.SysUtils, System.Classes, System.SyncObjs,
  PVDCalc.Types,
  PVDCalc.Mask,
  PVDCalc.Materials,
  PVDCalc.Geometry,
  PVDCalc.BergReactive,
  PVDCalc.TargetBCA,
  PVDCalc.TransportMC,
  PVDCalc.GpuTransport,
  PVDCalc.SheathBipolar,
  PVDCalc.ProjectIO,
  PVDCalc.LFPSO,
  PVDCalc.MaskOpt,
  PVDCalc.LammpsExport;

type
  TPvdGuiWorkerKind = (
    gwkTransportAndSheath,
    gwkReactiveSweep,
    gwkFitChamber,
    gwkOptimizeBladeRamp,
    gwkOptimizeSetpoints,
    gwkExportLammps,
    gwkDesignMask
  );

  TPvdGuiPipelineResult = record
    Project: TPvdProject;
    Materials: TArray<TMaterialEntry>;
    BergStates: TArray<TBergState>;
    Transport: TTransportResult;
    BladeRampThicknessAngstrom: TArray<Double>;
    HasBladeRampMap: Boolean;
    SheathResults: TArray<TSheathResult>;
    PrimarySheath: TSheathResult;
    MinThicknessA: Double;
    MeanThicknessA: Double;
    MaxThicknessA: Double;
    NonUniformityPct: Double;
    TotalSubstrateHits: Int64;
    McRelStdErrPct: Double;
    LowStatisticsWarning: Boolean;
    DeviceUsed: string;
    GpuShaderMode: string;
    GpuError: string;
    ElapsedMs: Double;
  end;

  TPvdGuiReactiveSweepResult = record
    GasIsN2: Boolean;
    MaxFlowSccm: Double;
    Steps: Integer;
    UpSweep: TArray<TBergSweepPoint>;
    DownSweep: TArray<TBergSweepPoint>;
    ElapsedMs: Double;
  end;

  TPvdGuiWorkerOutcome = record
    Kind: TPvdGuiWorkerKind;
    Cancelled: Boolean;
    ErrorMessage: string;
    Pipeline: TPvdGuiPipelineResult;
    ReactiveSweep: TPvdGuiReactiveSweepResult;
    FitResult: TFitChamberResult;
    BladeOptResult: TBladeRampOptimizeResult;
    SetpointsOptResult: TProcessSetpointsOptimizeResult;
    LammpsSummary: TLammpsExportSummary;
    MaskDesignResult: TMaskDesignResult;
  end;

  TPvdGuiLogEvent = reference to procedure(const AMessage: string);
  TPvdGuiStatusProgressEvent = reference to procedure(APercent: Integer; const AStage: string);
  TPvdGuiProgressEvent = reference to procedure(const AInfo: TLfpsoProgressInfo);
  TPvdGuiDoneEvent = reference to procedure(const AOutcome: TPvdGuiWorkerOutcome);

  TPvdGuiWorkerThread = class(TThread)
  private
    FKind: TPvdGuiWorkerKind;
    FProject: TPvdProject;
    FProjectDir: string;
    FForceGpu: Boolean;
    FGasIsN2: Boolean;
    FMaxFlowSccm: Double;
    FSteps: Integer;
    FBladeInput: TBladeRampOptimizeInput;
    FPrecomputedPackets: TArray<TBladePlanePacket>;
    FControls: TArray<TSetpointControlBound>;
    FTargets: TProcessSetpointTargets;
    FOutDir: string;
    FProbeIdx: Integer;
    FNumImpacts: Integer;
    FSeed: UInt64;
    FMaskSettings: TMaskDesignSettings;
    FCancelFlag: Integer;
    FOnLog: TPvdGuiLogEvent;
    FOnStatusProgress: TPvdGuiStatusProgressEvent;
    FLastStatusPct: Integer;
    FLastStatusStage: string;
    FOnProgress: TPvdGuiProgressEvent;
    FOnDone: TPvdGuiDoneEvent;
    procedure InitBase(AKind: TPvdGuiWorkerKind; const AProject: TPvdProject;
      const AOnLog: TPvdGuiLogEvent; const AOnProgress: TPvdGuiProgressEvent;
      const AOnDone: TPvdGuiDoneEvent);
    procedure EmitLog(const AMessage: string);
    procedure EmitStatusProgress(APercent: Integer; const AStage: string);
    procedure EmitProgress(const AInfo: TLfpsoProgressInfo);
    procedure EmitDone(const AOutcome: TPvdGuiWorkerOutcome);
  protected
    procedure Execute; override;
  public
    constructor CreateForward(const AProject: TPvdProject; const AProjectDir: string;
      AForceGpu: Boolean; const AOnLog: TPvdGuiLogEvent; const AOnDone: TPvdGuiDoneEvent;
      const AOnStatusProgress: TPvdGuiStatusProgressEvent = nil);
    constructor CreateReactiveSweep(const AProject: TPvdProject; AGasIsN2: Boolean;
      AMaxFlowSccm: Double; ASteps: Integer; const AOnLog: TPvdGuiLogEvent;
      const AOnDone: TPvdGuiDoneEvent);
    constructor CreateFitChamber(const AProject: TPvdProject; const AProjectDir: string;
      const AOnLog: TPvdGuiLogEvent; const AOnProgress: TPvdGuiProgressEvent;
      const AOnDone: TPvdGuiDoneEvent);
    constructor CreateOptimizeBladeRamp(const AProject: TPvdProject;
      const AInput: TBladeRampOptimizeInput;
      const APrecomputedPackets: TArray<TBladePlanePacket>;
      const AOnLog: TPvdGuiLogEvent; const AOnDone: TPvdGuiDoneEvent);
    constructor CreateOptimizeSetpoints(const AProject: TPvdProject;
      const AControls: TArray<TSetpointControlBound>;
      const ATargets: TProcessSetpointTargets;
      const AOnLog: TPvdGuiLogEvent; const AOnProgress: TPvdGuiProgressEvent;
      const AOnDone: TPvdGuiDoneEvent);
    constructor CreateExportLammps(const AProject: TPvdProject;
      const AProjectDir, AOutDir: string; AProbeIdx, ANumImpacts: Integer;
      ASeed: UInt64; const AOnLog: TPvdGuiLogEvent; const AOnDone: TPvdGuiDoneEvent;
      const AOnStatusProgress: TPvdGuiStatusProgressEvent = nil);
    constructor CreateDesignMask(const AProject: TPvdProject;
      const ASettings: TMaskDesignSettings; const AProjectDir: string;
      const AOnLog: TPvdGuiLogEvent; const AOnDone: TPvdGuiDoneEvent;
      const AOnStatusProgress: TPvdGuiStatusProgressEvent = nil);
    procedure AfterConstruction; override;

    procedure RequestCancel;
    function IsCancelRequested: Boolean;
    property Kind: TPvdGuiWorkerKind read FKind;
  end;

function ClonePvdProject(const ASrc: TPvdProject): TPvdProject;
function RunGuiForwardPipeline(const AProject: TPvdProject;
  const AProjectDir: string = ''; AForceGpu: Boolean = False;
  const AOnProgress: TPvdGuiStatusProgressEvent = nil;
  ACancelFlag: PInteger = nil): TPvdGuiPipelineResult;
function RunGuiReactiveSweep(const AProject: TPvdProject; AGasIsN2: Boolean;
  AMaxFlowSccm: Double; ASteps: Integer;
  ACancelFlag: PInteger = nil): TPvdGuiReactiveSweepResult;

implementation

uses
  System.IOUtils, System.Math, System.StrUtils, System.Diagnostics;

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

function ResolveProjectDirRelativePath(const AProjectDir, ARelOrAbsPath: string): string;
var
  Candidate: string;
begin
  if TPath.IsPathRooted(ARelOrAbsPath) then
    Exit(ARelOrAbsPath);
  if Trim(AProjectDir) <> '' then
  begin
    Candidate := TPath.Combine(AProjectDir, ARelOrAbsPath);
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

function ClonePvdProject(const ASrc: TPvdProject): TPvdProject;
var
  I: Integer;
begin
  Result := ASrc;
  UniqueString(Result.Name);

  Result.Sources := Copy(ASrc.Sources);
  for I := 0 to High(Result.Sources) do
  begin
    UniqueString(Result.Sources[I].Name);
    UniqueString(Result.Sources[I].MaterialSymbol);
    UniqueString(Result.Sources[I].BFieldCsvPath);
  end;

  Result.MdProbes := Copy(ASrc.MdProbes);
  for I := 0 to High(Result.MdProbes) do
    UniqueString(Result.MdProbes[I].Name);

  Result.BladeTrajectory.TimesSec := Copy(ASrc.BladeTrajectory.TimesSec);
  Result.BladeTrajectory.BladePosXMm := Copy(ASrc.BladeTrajectory.BladePosXMm);
  Result.Masks := CloneMaskSpecs(ASrc.Masks);
  Result.MaskDesign := CloneMaskDesignSettings(ASrc.MaskDesign);

  Result.CalibrationDatasets := Copy(ASrc.CalibrationDatasets);
  for I := 0 to High(Result.CalibrationDatasets) do
  begin
    UniqueString(Result.CalibrationDatasets[I].Name);
    UniqueString(Result.CalibrationDatasets[I].FilePath);
    UniqueString(Result.CalibrationDatasets[I].TelemetryLogPath);
    UniqueString(Result.CalibrationDatasets[I].RecipePath);
    UniqueString(Result.CalibrationDatasets[I].PsuChannel);
    UniqueString(Result.CalibrationDatasets[I].TargetLayerMaterial);
  end;

  Result.FitBounds := Copy(ASrc.FitBounds);
end;

function RunGuiForwardPipeline(const AProject: TPvdProject;
  const AProjectDir: string; AForceGpu: Boolean;
  const AOnProgress: TPvdGuiStatusProgressEvent;
  ACancelFlag: PInteger): TPvdGuiPipelineResult;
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
  I, P, NumSources, NumProbes, NumCells: Integer;
  PressureArPa, PressureO2Pa, PressureN2Pa: Double;
  TotalPowerW, MeanMetalFlux, ProbeMetalFlux: Double;
  MinThick, MaxThick, SumThick, Val: Double;
  BFieldPath, ErrText: string;
  SheathSeed: UInt64;
  UseGpu: Boolean;
begin
  Result := Default(TPvdGuiPipelineResult);
  Stopwatch := TStopwatch.StartNew;

  Proj := ClonePvdProject(AProject);
  if not ValidateProject(Proj, Errors) then
  begin
    ErrText := string.Join('; ', Errors);
    raise Exception.Create('Project validation failed: ' + ErrText);
  end;

  NumSources := Length(Proj.Sources);
  SetLength(Mats, NumSources);
  MatLib := TMaterialLibrary.Create;
  try
    MatLib.LoadFromFile(ResolveDataFilePath('materials.json'));
    for I := 0 to NumSources - 1 do
    begin
      if not MatLib.FindBySymbol(Proj.Sources[I].MaterialSymbol, Mats[I]) then
        raise Exception.CreateFmt('Unknown material symbol "%s" on source %d',
          [Proj.Sources[I].MaterialSymbol, I]);
    end;
  finally
    MatLib.Free;
  end;

  if Assigned(AOnProgress) then
    AOnProgress(2, 'Solving Berg reactive target');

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
      BFieldPath := ResolveProjectDirRelativePath(AProjectDir, Proj.Sources[I].BFieldCsvPath);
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
  TransportCfg.Seed := Proj.Simulation.Seed;
  TransportCfg.NumThreads := Proj.Simulation.NumThreads;
  TransportCfg.CancelFlag := ACancelFlag;
  if Assigned(AOnProgress) then
    TransportCfg.OnProgress :=
      procedure(APercent: Integer; const AStage: string)
      begin
        AOnProgress(5 + Round(0.80 * EnsureRange(APercent, 0, 100)), 'Transport: ' + AStage);
      end;

  Result.Project := Proj;
  Result.Materials := Mats;
  Result.BergStates := BergStates;
  UseGpu := Proj.Simulation.UseGPU or AForceGpu;
  Result.Transport := RunTransportAuto(TransportCfg, UseGpu, Result.DeviceUsed, Result.GpuError);
  if (ACancelFlag <> nil) and (TInterlocked.CompareExchange(ACancelFlag^, 0, 0) <> 0) then
  begin
    Stopwatch.Stop;
    Result.ElapsedMs := Stopwatch.Elapsed.TotalMilliseconds;
    Exit;
  end;
  if StartsText('GPU:', Result.DeviceUsed) then
    Result.GpuShaderMode := TGpuTransportEvaluator.ShaderMode
  else
    Result.GpuShaderMode := '';

  TotalPowerW := 0.0;
  for I := 0 to NumSources - 1 do
  begin
    if Proj.Sources[I].DischargePowerW > 0.0 then
      TotalPowerW := TotalPowerW + Proj.Sources[I].DischargePowerW
    else
      TotalPowerW := TotalPowerW + Proj.Sources[I].IonCurrentA * BergStates[I].DischargeVoltageV;
  end;

  if Proj.Substrate.IncludeIonBiasResputtering and (NumSources > 0) then
  begin
    if Assigned(AOnProgress) then
      AOnProgress(87, 'Applying ion-bias resputtering');
    ApplySheathResputteringForProject(Proj, Mats, TotalPowerW,
      PressureArPa, PressureO2Pa, PressureN2Pa, Result.Transport);
  end;

  if Proj.Simulation.RecordBladePackets and
     (Length(Proj.BladeTrajectory.TimesSec) >= 2) and
     (Length(Proj.BladeTrajectory.BladePosXMm) >= 2) and
     (Length(Result.Transport.BladePackets) > 0) then
  begin
    if Assigned(AOnProgress) then
      AOnProgress(89, 'Evaluating blade trajectory');
    Result.BladeRampThicknessAngstrom := EvaluateBladeTrajectoryFast(
      Result.Transport.BladePackets,
      Proj.BladeTrajectory,
      Proj.Chamber.BladeGapZMm,
      Result.Transport.GridNx,
      Result.Transport.GridNy,
      TransportCfg.Geometry.SubstrateWidthXMm,
      TransportCfg.Geometry.SubstrateWidthYMm);
    Result.HasBladeRampMap := Length(Result.BladeRampThicknessAngstrom) > 0;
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
  SheathIn.HolderAreaMm2 := TransportCfg.Geometry.HolderAreaMm2;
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

  MeanMetalFlux := ComputeMeanSubstrateMetalFlux(Result.Transport);
  NumProbes := Length(Result.Transport.Probe3DEad);
  if Assigned(AOnProgress) then
    AOnProgress(90, 'Solving bipolar sheath');
  if NumProbes > 0 then
  begin
    SetLength(Result.SheathResults, NumProbes);
    for P := 0 to NumProbes - 1 do
    begin
      if (ACancelFlag <> nil) and (TInterlocked.CompareExchange(ACancelFlag^, 0, 0) <> 0) then
        Break;
      if Assigned(AOnProgress) then
        AOnProgress(90 + Round(9.0 * (P + 1) / NumProbes),
          Format('Solving bipolar sheath (probe %d/%d)', [P + 1, NumProbes]));
      SheathIn.RadialOffsetMm := Hypot(
        Result.Transport.Probe3DEad[P].XMm - Proj.Sources[0].Pose.CenterXMm,
        Result.Transport.Probe3DEad[P].YMm - Proj.Sources[0].Pose.CenterYMm);
      ProbeMetalFlux := ComputeProbeMetalFlux(Result.Transport.Probe3DEad[P], MeanMetalFlux);
      SheathSeed := DeriveStreamSeed(TransportCfg.Seed, UInt64(P + 1));
      Result.SheathResults[P] := SolveBipolarSheath(SheathIn, ProbeMetalFlux, SheathSeed);
      ApplySheathToProbeEad(Result.SheathResults[P], Result.Transport.Probe3DEad[P]);
    end;
    Result.PrimarySheath := Result.SheathResults[0];
  end
  else
  begin
    if (ACancelFlag <> nil) and (TInterlocked.CompareExchange(ACancelFlag^, 0, 0) <> 0) then
      Exit;
    SheathIn.RadialOffsetMm := 0.0;
    Result.PrimarySheath := SolveBipolarSheath(SheathIn, MeanMetalFlux, TransportCfg.Seed);
  end;

  NumCells := Length(Result.Transport.ThicknessAngstrom);
  if NumCells > 0 then
  begin
    MinThick := Result.Transport.ThicknessAngstrom[0];
    MaxThick := Result.Transport.ThicknessAngstrom[0];
    SumThick := 0.0;
    for I := 0 to NumCells - 1 do
    begin
      Val := Result.Transport.ThicknessAngstrom[I];
      if Val < MinThick then
        MinThick := Val;
      if Val > MaxThick then
        MaxThick := Val;
      SumThick := SumThick + Val;
    end;
    Result.MinThicknessA := MinThick;
    Result.MaxThicknessA := MaxThick;
    Result.MeanThicknessA := SumThick / NumCells;
    if Result.MeanThicknessA > 0.0 then
      Result.NonUniformityPct := ((MaxThick - MinThick) / (2.0 * Result.MeanThicknessA)) * 100.0
    else
      Result.NonUniformityPct := 0.0;
  end;

  Result.TotalSubstrateHits := Result.Transport.TotalSubstrateHits;
  Result.McRelStdErrPct := Result.Transport.McRelStdErrPct;
  Result.LowStatisticsWarning := (Result.TotalSubstrateHits > 0) and
    ((Result.McRelStdErrPct > 2.0) or
     ((Result.McRelStdErrPct > Result.NonUniformityPct) and (Result.McRelStdErrPct > 1.0)));

  if Assigned(AOnProgress) and
     ((ACancelFlag = nil) or (TInterlocked.CompareExchange(ACancelFlag^, 0, 0) = 0)) then
    AOnProgress(100, 'Finalizing results');

  Stopwatch.Stop;
  Result.ElapsedMs := Stopwatch.Elapsed.TotalMilliseconds;
end;

function RunGuiReactiveSweep(const AProject: TPvdProject; AGasIsN2: Boolean;
  AMaxFlowSccm: Double; ASteps: Integer;
  ACancelFlag: PInteger): TPvdGuiReactiveSweepResult;
var
  Stopwatch: TStopwatch;
  MatLib: TMaterialLibrary;
  MatEntry: TMaterialEntry;
  BergIn: TBergInput;
  SafeMaxFlow: Double;
  SafeSteps: Integer;
begin
  Result := Default(TPvdGuiReactiveSweepResult);
  Stopwatch := TStopwatch.StartNew;

  if Length(AProject.Sources) = 0 then
    raise Exception.Create('Project must define at least one source for reactive sweep');

  MatLib := TMaterialLibrary.Create;
  try
    MatLib.LoadFromFile(ResolveDataFilePath('materials.json'));
    if not MatLib.FindBySymbol(AProject.Sources[0].MaterialSymbol, MatEntry) then
      raise Exception.CreateFmt('Unknown material symbol "%s"', [AProject.Sources[0].MaterialSymbol]);
  finally
    MatLib.Free;
  end;

  SafeMaxFlow := Max(0.0, AMaxFlowSccm);
  SafeSteps := EnsureRange(ASteps, 2, 2000);
  BergIn := MakeBergInputForSource(AProject, AProject.Sources[0], MatEntry);
  RunBergHysteresisSweep(BergIn, AGasIsN2, SafeMaxFlow, SafeSteps,
    Result.UpSweep, Result.DownSweep, ACancelFlag);

  Result.GasIsN2 := AGasIsN2;
  Result.MaxFlowSccm := SafeMaxFlow;
  Result.Steps := SafeSteps;
  Stopwatch.Stop;
  Result.ElapsedMs := Stopwatch.Elapsed.TotalMilliseconds;
end;

procedure TPvdGuiWorkerThread.InitBase(AKind: TPvdGuiWorkerKind;
  const AProject: TPvdProject; const AOnLog: TPvdGuiLogEvent;
  const AOnProgress: TPvdGuiProgressEvent; const AOnDone: TPvdGuiDoneEvent);
begin
  FreeOnTerminate := False;
  FKind := AKind;
  FProject := ClonePvdProject(AProject);
  FCancelFlag := 0;
  FOnLog := AOnLog;
  FOnStatusProgress := nil;
  FLastStatusPct := -1;
  FLastStatusStage := '';
  FOnProgress := AOnProgress;
  FOnDone := AOnDone;
end;

constructor TPvdGuiWorkerThread.CreateForward(const AProject: TPvdProject;
  const AProjectDir: string; AForceGpu: Boolean; const AOnLog: TPvdGuiLogEvent;
  const AOnDone: TPvdGuiDoneEvent; const AOnStatusProgress: TPvdGuiStatusProgressEvent);
begin
  inherited Create(True);
  InitBase(gwkTransportAndSheath, AProject, AOnLog, nil, AOnDone);
  FProjectDir := AProjectDir;
  UniqueString(FProjectDir);
  FForceGpu := AForceGpu;
  FOnStatusProgress := AOnStatusProgress;
end;

constructor TPvdGuiWorkerThread.CreateReactiveSweep(const AProject: TPvdProject;
  AGasIsN2: Boolean; AMaxFlowSccm: Double; ASteps: Integer;
  const AOnLog: TPvdGuiLogEvent; const AOnDone: TPvdGuiDoneEvent);
begin
  inherited Create(True);
  InitBase(gwkReactiveSweep, AProject, AOnLog, nil, AOnDone);
  FGasIsN2 := AGasIsN2;
  FMaxFlowSccm := AMaxFlowSccm;
  FSteps := ASteps;
end;

constructor TPvdGuiWorkerThread.CreateFitChamber(const AProject: TPvdProject;
  const AProjectDir: string; const AOnLog: TPvdGuiLogEvent;
  const AOnProgress: TPvdGuiProgressEvent; const AOnDone: TPvdGuiDoneEvent);
begin
  inherited Create(True);
  InitBase(gwkFitChamber, AProject, AOnLog, AOnProgress, AOnDone);
  FProjectDir := AProjectDir;
  UniqueString(FProjectDir);
end;

constructor TPvdGuiWorkerThread.CreateOptimizeBladeRamp(const AProject: TPvdProject;
  const AInput: TBladeRampOptimizeInput;
  const APrecomputedPackets: TArray<TBladePlanePacket>;
  const AOnLog: TPvdGuiLogEvent; const AOnDone: TPvdGuiDoneEvent);
begin
  inherited Create(True);
  InitBase(gwkOptimizeBladeRamp, AProject, AOnLog, nil, AOnDone);
  FBladeInput := AInput;
  FBladeInput.TargetXMm := Copy(AInput.TargetXMm);
  FBladeInput.TargetThicknessAngstrom := Copy(AInput.TargetThicknessAngstrom);
  FPrecomputedPackets := Copy(APrecomputedPackets);
end;

constructor TPvdGuiWorkerThread.CreateOptimizeSetpoints(const AProject: TPvdProject;
  const AControls: TArray<TSetpointControlBound>;
  const ATargets: TProcessSetpointTargets;
  const AOnLog: TPvdGuiLogEvent; const AOnProgress: TPvdGuiProgressEvent;
  const AOnDone: TPvdGuiDoneEvent);
begin
  inherited Create(True);
  InitBase(gwkOptimizeSetpoints, AProject, AOnLog, AOnProgress, AOnDone);
  FControls := Copy(AControls);
  FTargets := ATargets;
end;

constructor TPvdGuiWorkerThread.CreateExportLammps(const AProject: TPvdProject;
  const AProjectDir, AOutDir: string; AProbeIdx, ANumImpacts: Integer;
  ASeed: UInt64; const AOnLog: TPvdGuiLogEvent; const AOnDone: TPvdGuiDoneEvent;
  const AOnStatusProgress: TPvdGuiStatusProgressEvent);
begin
  inherited Create(True);
  InitBase(gwkExportLammps, AProject, AOnLog, nil, AOnDone);
  FProjectDir := AProjectDir;
  UniqueString(FProjectDir);
  FOutDir := AOutDir;
  UniqueString(FOutDir);
  FProbeIdx := AProbeIdx;
  FNumImpacts := ANumImpacts;
  FSeed := ASeed;
  FOnStatusProgress := AOnStatusProgress;
end;

constructor TPvdGuiWorkerThread.CreateDesignMask(const AProject: TPvdProject;
  const ASettings: TMaskDesignSettings; const AProjectDir: string;
  const AOnLog: TPvdGuiLogEvent; const AOnDone: TPvdGuiDoneEvent;
  const AOnStatusProgress: TPvdGuiStatusProgressEvent);
begin
  inherited Create(True);
  InitBase(gwkDesignMask, AProject, AOnLog, nil, AOnDone);
  FMaskSettings := CloneMaskDesignSettings(ASettings);
  FProjectDir := AProjectDir;
  UniqueString(FProjectDir);
  FOnStatusProgress := AOnStatusProgress;
end;

procedure TPvdGuiWorkerThread.AfterConstruction;
begin
  inherited AfterConstruction;
  Start;
end;

procedure TPvdGuiWorkerThread.RequestCancel;
begin
  TInterlocked.Exchange(FCancelFlag, 1);
  Terminate;
end;

function TPvdGuiWorkerThread.IsCancelRequested: Boolean;
begin
  Result := (TInterlocked.CompareExchange(FCancelFlag, 0, 0) <> 0) or Terminated;
end;

procedure TPvdGuiWorkerThread.EmitLog(const AMessage: string);
var
  LogCb: TPvdGuiLogEvent;
  MsgCopy: string;
begin
  LogCb := FOnLog;
  if (not Assigned(LogCb)) or IsCancelRequested then
    Exit;
  MsgCopy := AMessage;
  UniqueString(MsgCopy);
  TThread.Queue(Self,
    procedure
    begin
      LogCb(MsgCopy);
    end);
end;

procedure TPvdGuiWorkerThread.EmitStatusProgress(APercent: Integer; const AStage: string);
var
  ProgCb: TPvdGuiStatusProgressEvent;
  PctCopy: Integer;
  StageCopy: string;
begin
  ProgCb := FOnStatusProgress;
  if (not Assigned(ProgCb)) or IsCancelRequested then
    Exit;
  PctCopy := EnsureRange(APercent, 0, 100);
  if (PctCopy = FLastStatusPct) and (AStage = FLastStatusStage) then
    Exit;
  FLastStatusPct := PctCopy;
  FLastStatusStage := AStage;
  StageCopy := AStage;
  UniqueString(StageCopy);
  TThread.Queue(Self,
    procedure
    begin
      ProgCb(PctCopy, StageCopy);
    end);
end;

procedure TPvdGuiWorkerThread.EmitProgress(const AInfo: TLfpsoProgressInfo);
var
  ProgCb: TPvdGuiProgressEvent;
  InfoCopy: TLfpsoProgressInfo;
begin
  ProgCb := FOnProgress;
  if (not Assigned(ProgCb)) or IsCancelRequested then
    Exit;
  InfoCopy := AInfo;
  UniqueString(InfoCopy.DeviceUsed);
  TThread.Queue(Self,
    procedure
    begin
      ProgCb(InfoCopy);
    end);
end;

procedure TPvdGuiWorkerThread.EmitDone(const AOutcome: TPvdGuiWorkerOutcome);
var
  DoneCb: TPvdGuiDoneEvent;
  OutCopy: TPvdGuiWorkerOutcome;
begin
  DoneCb := FOnDone;
  if not Assigned(DoneCb) then
    Exit;
  OutCopy := AOutcome;
  TThread.Queue(Self,
    procedure
    begin
      DoneCb(OutCopy);
    end);
end;

procedure TPvdGuiWorkerThread.Execute;
var
  Outcome: TPvdGuiWorkerOutcome;
  ProgressBridge: TLfpsoProgressProc;
  SheathForProbe: TSheathResult;
  LayerSummary: string;
  L, C: Integer;
  LSum: Double;
begin
  Outcome := Default(TPvdGuiWorkerOutcome);
  Outcome.Kind := FKind;

  ProgressBridge :=
    procedure(const AInfo: TLfpsoProgressInfo)
    begin
      EmitProgress(AInfo);
    end;

  try
    if not IsCancelRequested then
    begin
      case FKind of
        gwkTransportAndSheath:
          begin
            EmitLog('Starting forward transport and bipolar sheath simulation...');
            Outcome.Pipeline := RunGuiForwardPipeline(FProject, FProjectDir, FForceGpu,
              EmitStatusProgress, @FCancelFlag);
            if not IsCancelRequested then
            begin
              EmitLog(Format('Forward simulation finished on %s in %.1f ms (mean %.2f A, %d substrate hits, MC err ~+/-%.2f%%).',
                [Outcome.Pipeline.DeviceUsed, Outcome.Pipeline.ElapsedMs,
                 Outcome.Pipeline.MeanThicknessA, Outcome.Pipeline.TotalSubstrateHits,
                 Outcome.Pipeline.McRelStdErrPct], TFormatSettings.Invariant));
              if Outcome.Pipeline.LowStatisticsWarning then
                EmitLog(Format('Warning: Low substrate hit count (%d hits, MC profile err ~+/-%.2f%% vs NU %.2f%%). Map shape may reflect Monte Carlo noise; increase Monte Carlo Rays (e.g., 5M-20M on GPU).',
                  [Outcome.Pipeline.TotalSubstrateHits, Outcome.Pipeline.McRelStdErrPct,
                   Outcome.Pipeline.NonUniformityPct], TFormatSettings.Invariant));
              if Length(Outcome.Pipeline.Transport.SourceThicknessAngstrom) > 1 then
              begin
                LayerSummary := '';
                for L := 0 to High(Outcome.Pipeline.Transport.SourceThicknessAngstrom) do
                begin
                  LSum := 0.0;
                  for C := 0 to High(Outcome.Pipeline.Transport.SourceThicknessAngstrom[L]) do
                    LSum := LSum + Outcome.Pipeline.Transport.SourceThicknessAngstrom[L][C];
                  if LayerSummary <> '' then
                    LayerSummary := LayerSummary + ', ';
                  if Length(Outcome.Pipeline.Transport.SourceThicknessAngstrom[L]) > 0 then
                    LSum := LSum / Length(Outcome.Pipeline.Transport.SourceThicknessAngstrom[L]);
                  if L <= High(Outcome.Pipeline.Project.Sources) then
                    LayerSummary := LayerSummary + Format('%s (%s): %.2f A',
                      [Outcome.Pipeline.Project.Sources[L].Name,
                       Outcome.Pipeline.Project.Sources[L].MaterialSymbol, LSum],
                      TFormatSettings.Invariant)
                  else
                    LayerSummary := LayerSummary + Format('Layer %d: %.2f A',
                      [L, LSum], TFormatSettings.Invariant);
                end;
                EmitLog('Per-layer mean thickness: ' + LayerSummary);
              end;
            end;
          end;

        gwkReactiveSweep:
          begin
            EmitLog('Starting reactive Berg hysteresis sweep...');
            Outcome.ReactiveSweep := RunGuiReactiveSweep(FProject, FGasIsN2, FMaxFlowSccm, FSteps, @FCancelFlag);
            if not IsCancelRequested then
              EmitLog(Format('Reactive sweep finished in %.1f ms (%d up / %d down points).',
                [Outcome.ReactiveSweep.ElapsedMs,
                 Length(Outcome.ReactiveSweep.UpSweep),
                 Length(Outcome.ReactiveSweep.DownSweep)], TFormatSettings.Invariant));
          end;

        gwkFitChamber:
          begin
            EmitLog('Starting LFPSO chamber parameter calibration...');
            Outcome.FitResult := FitChamberParameters(FProject, FProjectDir,
              ProgressBridge, @FCancelFlag);
            if not IsCancelRequested then
              EmitLog(Format('Chamber fit finished in %.1f ms (best chi2 = %.6g).',
                [Outcome.FitResult.ElapsedMs, Outcome.FitResult.BestChi2],
                TFormatSettings.Invariant));
          end;

        gwkOptimizeBladeRamp:
          begin
            EmitLog('Starting NNLS blade ramp optimization...');
            Outcome.BladeOptResult := OptimizeBladeRampNNLS(FProject, FBladeInput,
              FPrecomputedPackets, '', @FCancelFlag);
            if not IsCancelRequested then
              EmitLog(Format('Blade ramp optimization finished in %.1f ms (RMSE = %.2f A).',
                [Outcome.BladeOptResult.ElapsedMs, Outcome.BladeOptResult.RmseAngstrom],
                TFormatSettings.Invariant));
          end;

        gwkOptimizeSetpoints:
          begin
            EmitLog('Starting LFPSO process setpoint optimization...');
            Outcome.SetpointsOptResult := OptimizeProcessSetpoints(FProject, FControls,
              FTargets, ProgressBridge, @FCancelFlag);
            if not IsCancelRequested then
              EmitLog(Format('Setpoint optimization finished in %.1f ms (best cost = %.6g).',
                [Outcome.SetpointsOptResult.ElapsedMs, Outcome.SetpointsOptResult.BestCost],
                TFormatSettings.Invariant));
          end;

        gwkExportLammps:
          begin
            EmitLog('Running forward transport and exporting LAMMPS bundle...');
            Outcome.Pipeline := RunGuiForwardPipeline(FProject, FProjectDir, False,
              EmitStatusProgress, @FCancelFlag);
            if not IsCancelRequested then
            begin
              if (FProbeIdx < 0) or (FProbeIdx >= Length(Outcome.Pipeline.Transport.Probe3DEad)) then
                raise Exception.CreateFmt('Probe index %d out of range (available probes: %d)',
                  [FProbeIdx, Length(Outcome.Pipeline.Transport.Probe3DEad)]);
              if FProbeIdx <= High(Outcome.Pipeline.SheathResults) then
                SheathForProbe := Outcome.Pipeline.SheathResults[FProbeIdx]
              else
                SheathForProbe := Outcome.Pipeline.PrimarySheath;
              Outcome.LammpsSummary := ExportLammpsBundle(
                FOutDir, Outcome.Pipeline.Project, Outcome.Pipeline.Transport,
                SheathForProbe, FProbeIdx, FNumImpacts, FSeed);
              EmitLog(Format('Exported %d LAMMPS impacts to %s.',
                [Outcome.LammpsSummary.TotalExportedRows, Outcome.LammpsSummary.OutDir]));
            end;
          end;

        gwkDesignMask:
          begin
            EmitLog('Starting universal planar mask design...');
            Outcome.MaskDesignResult := RunMaskDesign(FProject, FMaskSettings, FProjectDir,
              procedure(const AInfo: TMaskOptProgressInfo)
              begin
                EmitStatusProgress(AInfo.Percent, AInfo.Stage);
              end,
              @FCancelFlag);
            if not IsCancelRequested then
              EmitLog(Format('Mask design finished in %.1f ms (%d mask(s), device %s, %d packets).',
                [Outcome.MaskDesignResult.ElapsedMs,
                 Length(Outcome.MaskDesignResult.DesignedMasks),
                 Outcome.MaskDesignResult.DeviceUsed,
                 Outcome.MaskDesignResult.PacketCount],
                TFormatSettings.Invariant));
          end;
      end;
    end;
  except
    on E: Exception do
    begin
      if not IsCancelRequested then
        Outcome.ErrorMessage := E.Message;
    end;
  end;

  if IsCancelRequested then
  begin
    Outcome.Cancelled := True;
    Outcome.ErrorMessage := '';
  end;

  EmitDone(Outcome);
end;

end.
