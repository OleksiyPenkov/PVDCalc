unit PVDCalc.ProjectIO;

interface

uses
  System.SysUtils, System.Classes, System.IOUtils, System.Math, System.JSON,
  PVDCalc.Types, PVDCalc.Mask, PVDCalc.Geometry, PVDCalc.TransportMC;

const
  PVDX_SCHEMA_VERSION = 1;

type
  TCalDatasetKind = (cdkProfilmProfile, cdkXrcxRatePoint, cdkReactiveHysteresis, cdkTelemetryRun);
  TAdsGasChannelRole = (gcrAuto, gcrNone, gcrAr, gcrO2, gcrN2);
  TFitParamId = (
    fpRacetrackR0,
    fpRacetrackSigma,
    fpRarefactionAlpha,
    fpBergAlphaTargetO2,
    fpBergAlphaWallO2,
    fpBergAlphaTargetN2,
    fpBergAlphaWallN2,
    fpPumpSpeedLps,
    fpBergYieldVoltageExp,
    fpOMinusYield,
    fpSheathNiScale,
    fpSheathVp0,
    fpSheathTe,
    fpMetalIonFrac
  );

  TPvdSourceProject = record
    Name: string;
    Kind: TPvdSourceKind;
    MaterialSymbol: string;
    Pose: TSourcePose;
    UseImportedBField: Boolean;
    BFieldCsvPath: string;
    RacetrackR0Mm: Double;
    RacetrackSigmaRMm: Double;
    IonCurrentA: Double;
    DischargePowerW: Double;
    NegIonYieldOverride: Double;
  end;

  TPvdGasProject = record
    PressureArMTorr: Double;
    PressureO2MTorr: Double;
    PressureN2MTorr: Double;
    FlowArSccm: Double;
    FlowO2Sccm: Double;
    FlowN2Sccm: Double;
    PumpSpeedLps: Double;
    GasTempK: Double;
    RarefactionAlpha: Double;
  end;

  TPvdReactiveProject = record
    Enabled: Boolean;
    InitThetaO: Double;
    InitThetaN: Double;
    OxideOverNitrideDisplacementRate: Double;
    AlphaTargetO2: Double;
    AlphaWallO2: Double;
    AlphaTargetN2: Double;
    AlphaWallN2: Double;
    YieldVoltageExp: Double;
  end;

  TPvdSubstrateProject = record
    WidthXMm: Double;
    WidthYMm: Double;
    HolderAreaMm2: Double;
    Motion: TSubstrateMotion;
    IsInsulating: Boolean;
    ThicknessMm: Double;
    EpsilonR: Double;
    BiasMode: TBiasMode;
    BiasV: Double;
    BiasOffV: Double;
    BiasFreqKHz: Double;
    BiasDuty: Double;
    IncludeResputtering: Boolean;
    IncludeIonBiasResputtering: Boolean;
    AllowSubstrateEtching: Boolean;
    SubstrateMaterialSymbol: string;
  end;

  TPvdPlasmaProject = record
    Vp0V: Double;
    RfVpAmplitudeV: Double;
    ElectronTempEv: Double;
    NiScale: Double;
    MetalIonFrac: Double;
    DissocO2Frac: Double;
    DissocN2Frac: Double;
  end;

  TPvdSimulationProject = record
    Potential: TPotentialModel;
    ChiMinDeg: Double;
    GridNx: Integer;
    GridNy: Integer;
    NumParticles: Int64;
    DepositionTimeSec: Double;
    RecordBladePackets: Boolean;
    UseTimeSlicedBlade: Boolean;
    SplitMolecularImpacts: Boolean;
    Seed: UInt64;
    NumThreads: Integer;
    UseGPU: Boolean;
    StaticFilterMode: TStaticFilterMode;
  end;

  TCalibrationDatasetSpec = record
    Name: string;
    Kind: TCalDatasetKind;
    Enabled: Boolean;
    Weight: Double;
    FilePath: string;
    TelemetryLogPath: string;
    RecipePath: string;
    PsuChannel: string;
    TargetLayerMaterial: string;
    GasMfc1: TAdsGasChannelRole;
    GasMfc4: TAdsGasChannelRole;
    LiftZMmOverride: Double;
    PressureArMTorrOverride: Double;
    DischargePowerWOverride: Double;
    IonCurrentAOverride: Double;
    DepositionTimeSecOverride: Double;
    HasBiasVOverride: Boolean;
    BiasVOverride: Double;
  end;

  TFitParamBound = record
    Param: TFitParamId;
    SourceIndex: Integer;
    Enabled: Boolean;
    MinVal: Double;
    MaxVal: Double;
    InitVal: Double;
    LogScale: Boolean;
  end;

  TPvdLfpsoOptions = record
    Population: Integer;
    MaxIterations: Integer;
    Tolerance: Double;
    FitParticles: Int64;
    RelSigma: Double;
    UseConstriction: Boolean;
    Shake: Boolean;
  end;

  TPvdProject = record
    SchemaVersion: Integer;
    Name: string;
    Chamber: TChamberGeometry;
    SourceMode: TSourceMode;
    Sources: TArray<TPvdSourceProject>;
    Gas: TPvdGasProject;
    Reactive: TPvdReactiveProject;
    Substrate: TPvdSubstrateProject;
    Plasma: TPvdPlasmaProject;
    MdProbes: TArray<TMdProbeSpec>;
    BladeTrajectory: TBladeTrajectory;
    ShutterTrajectory: TAngleTrajectory;
    HolderTrajectory: TAngleTrajectory;
    Simulation: TPvdSimulationProject;
    CalibrationDatasets: TArray<TCalibrationDatasetSpec>;
    FitBounds: TArray<TFitParamBound>;
    Lfpso: TPvdLfpsoOptions;
    Masks: TArray<TMaskSpec>;
    MaskDesign: TMaskDesignSettings;
  end;

  TDemoProjectEntry = record
    DisplayName: string;
    FileName: string;
    FilePath: string;
  end;

function FitParamIdToStr(AParam: TFitParamId): string;
function TryStrToFitParamId(const AStr: string; out AParam: TFitParamId): Boolean;
function StaticFilterModeToStr(AMode: TStaticFilterMode): string;
function StrToStaticFilterMode(const AStr: string): TStaticFilterMode;
function ShutterModelToStr(AModel: TShutterModel): string;
function StrToShutterModel(const AStr: string): TShutterModel;
function ShutterMotionToStr(AMotion: TShutterMotionMode): string;
function StrToShutterMotion(const AStr: string): TShutterMotionMode;
function CarouselMotionToStr(AMotion: TCarouselMotionMode): string;
function StrToCarouselMotion(const AStr: string): TCarouselMotionMode;
function CreateDefaultAdsProject: TPvdProject;
function ProjectToJsonObject(const AProject: TPvdProject): TJSONObject;
function LoadProjectFromJsonObject(const ARoot: TJSONObject): TPvdProject;
function LoadProjectFromFile(const AFilePath: string): TPvdProject;
procedure SaveProjectToFile(const AProject: TPvdProject; const AFilePath: string);
function ValidateProject(const AProject: TPvdProject; out AErrors: TArray<string>): Boolean;
function BuildCompiledProjectMasks(const AProject: TPvdProject;
  const ARecordOnlyIndices: TArray<Integer> = nil): TArray<TCompiledMask>;
function ResolveDataDemosDir: string;
function GetUserProjectsDir: string;
function GetUserDemosDir: string;
function EnsureUserDemosSeeded(const AUserDemosDir: string = ''): string;
function ListDemoProjects(const ADemosDir: string): TArray<TDemoProjectEntry>;

implementation

uses
  Winapi.Windows, System.Generics.Collections, System.Generics.Defaults,
  PVDCalc.Materials;

const
  PVDX_UNITS_TAG = 'canonical_mm_A_eV_V';
  MAX_PROJECT_FILE_BYTES = 64 * 1024 * 1024;
  MAX_PROJECT_GRID_DIM = 2048;
  MAX_PROJECT_GRID_CELLS = 1000000;
  FIT_PARAM_KEYS: array[TFitParamId] of string = (
    'racetrack_r0',
    'racetrack_sigma',
    'rarefaction_alpha',
    'berg_alpha_t',
    'berg_alpha_w',
    'berg_alpha_t_N2',
    'berg_alpha_w_N2',
    'pump_speed_Lps',
    'berg_yield_voltage_exp',
    'o_minus_yield',
    'sheath_ni_scale',
    'sheath_Vp0',
    'sheath_Te',
    'metal_ion_frac'
  );
  CAL_DATASET_KIND_KEYS: array[TCalDatasetKind] of string = (
    'profilm_profile',
    'xrcx_rate_point',
    'reactive_hysteresis',
    'telemetry_run'
  );
  ADS_GAS_ROLE_KEYS: array[TAdsGasChannelRole] of string = (
    'auto',
    'none',
    'Ar',
    'O2',
    'N2'
  );

function FitParamIdToStr(AParam: TFitParamId): string;
begin
  Result := FIT_PARAM_KEYS[AParam];
end;

function TryStrToFitParamId(const AStr: string; out AParam: TFitParamId): Boolean;
var
  Trimmed: string;
  P: TFitParamId;
begin
  Trimmed := Trim(AStr);
  for P := Low(TFitParamId) to High(TFitParamId) do
    if SameText(Trimmed, FIT_PARAM_KEYS[P]) then
    begin
      AParam := P;
      Exit(True);
    end;
  AParam := fpRacetrackR0;
  Result := False;
end;

function CalDatasetKindToStr(AKind: TCalDatasetKind): string;
begin
  Result := CAL_DATASET_KIND_KEYS[AKind];
end;

function TryStrToCalDatasetKind(const AStr: string; out AKind: TCalDatasetKind): Boolean;
var
  Trimmed: string;
  K: TCalDatasetKind;
begin
  Trimmed := Trim(AStr);
  for K := Low(TCalDatasetKind) to High(TCalDatasetKind) do
    if SameText(Trimmed, CAL_DATASET_KIND_KEYS[K]) then
    begin
      AKind := K;
      Exit(True);
    end;
  AKind := cdkProfilmProfile;
  Result := False;
end;

function AdsGasRoleToStr(ARole: TAdsGasChannelRole): string;
begin
  Result := ADS_GAS_ROLE_KEYS[ARole];
end;

function TryStrToAdsGasRole(const AStr: string; out ARole: TAdsGasChannelRole): Boolean;
var
  Trimmed: string;
  R: TAdsGasChannelRole;
begin
  Trimmed := Trim(AStr);
  for R := Low(TAdsGasChannelRole) to High(TAdsGasChannelRole) do
    if SameText(Trimmed, ADS_GAS_ROLE_KEYS[R]) then
    begin
      ARole := R;
      Exit(True);
    end;
  ARole := gcrAuto;
  Result := False;
end;

function DefaultLfpsoOptions: TPvdLfpsoOptions;
begin
  Result.Population := 24;
  Result.MaxIterations := 60;
  Result.Tolerance := 1.0e-4;
  Result.FitParticles := 50000;
  Result.RelSigma := 0.05;
  Result.UseConstriction := True;
  Result.Shake := True;
end;

function SourceKindToStr(AKind: TPvdSourceKind): string;
begin
  case AKind of
    pskMagnetron: Result := 'magnetron';
    pskEvaporator: Result := 'evaporator';
  else
    Result := 'magnetron';
  end;
end;

function StrToSourceKind(const AStr: string): TPvdSourceKind;
var
  LowS: string;
begin
  LowS := LowerCase(Trim(AStr));
  if LowS = 'evaporator' then
    Result := pskEvaporator
  else
    Result := pskMagnetron;
end;

function SubstrateMotionToStr(AMotion: TSubstrateMotion): string;
begin
  case AMotion of
    smStatic: Result := 'static';
    smRotate: Result := 'rotate';
  else
    Result := 'static';
  end;
end;

function StrToSubstrateMotion(const AStr: string): TSubstrateMotion;
var
  LowS: string;
begin
  LowS := LowerCase(Trim(AStr));
  if LowS = 'rotate' then
    Result := smRotate
  else
    Result := smStatic;
end;

function StaticFilterModeToStr(AMode: TStaticFilterMode): string;
begin
  case AMode of
    sfmAdaptiveLight: Result := 'adaptive_light';
    sfmAdaptiveStrong: Result := 'adaptive_strong';
    sfmAxisymmetricAuto: Result := 'axisymmetric_auto';
    sfmBoth: Result := 'both';
    sfmOff: Result := 'off';
  else
    Result := 'both';
  end;
end;

function StrToStaticFilterMode(const AStr: string): TStaticFilterMode;
var
  LowS: string;
begin
  LowS := LowerCase(Trim(AStr));
  if LowS = 'adaptive_light' then
    Result := sfmAdaptiveLight
  else if LowS = 'adaptive_strong' then
    Result := sfmAdaptiveStrong
  else if LowS = 'axisymmetric_auto' then
    Result := sfmAxisymmetricAuto
  else if LowS = 'off' then
    Result := sfmOff
  else
    Result := sfmBoth;
end;

function ShutterModelToStr(AModel: TShutterModel): string;
begin
  case AModel of
    shmRotaryAperture: Result := 'rotary_aperture';
  else
    Result := 'standard';
  end;
end;

function StrToShutterModel(const AStr: string): TShutterModel;
begin
  if LowerCase(Trim(AStr)) = 'rotary_aperture' then
    Result := shmRotaryAperture
  else
    Result := shmStandard;
end;

function ShutterMotionToStr(AMotion: TShutterMotionMode): string;
begin
  case AMotion of
    smmContinuousSpin: Result := 'continuous_spin';
    smmTrajectory: Result := 'trajectory';
  else
    Result := 'fixed';
  end;
end;

function StrToShutterMotion(const AStr: string): TShutterMotionMode;
var
  LowS: string;
begin
  LowS := LowerCase(Trim(AStr));
  if LowS = 'continuous_spin' then
    Result := smmContinuousSpin
  else if LowS = 'trajectory' then
    Result := smmTrajectory
  else
    Result := smmFixed;
end;

function CarouselMotionToStr(AMotion: TCarouselMotionMode): string;
begin
  case AMotion of
    cmmContinuousOrbit: Result := 'continuous_orbit';
    cmmTrajectory: Result := 'trajectory';
  else
    Result := 'fixed';
  end;
end;

function StrToCarouselMotion(const AStr: string): TCarouselMotionMode;
var
  LowS: string;
begin
  LowS := LowerCase(Trim(AStr));
  if LowS = 'continuous_orbit' then
    Result := cmmContinuousOrbit
  else if LowS = 'trajectory' then
    Result := cmmTrajectory
  else
    Result := cmmFixed;
end;

function SourceModeToStr(AMode: TSourceMode): string;
begin
  case AMode of
    srmSequential: Result := 'sequential';
    srmCosputter: Result := 'cosputter';
  else
    Result := 'sequential';
  end;
end;

function StrToSourceMode(const AStr: string): TSourceMode;
var
  LowS: string;
begin
  LowS := LowerCase(Trim(AStr));
  if LowS = 'cosputter' then
    Result := srmCosputter
  else
    Result := srmSequential;
end;

function BiasModeToStr(AMode: TBiasMode): string;
begin
  case AMode of
    bmFloating: Result := 'floating';
    bmDC: Result := 'DC';
    bmPulsedDC: Result := 'pulsed_DC';
    bmRF: Result := 'RF';
  else
    Result := 'floating';
  end;
end;

function StrToBiasMode(const AStr: string): TBiasMode;
var
  LowS: string;
begin
  LowS := LowerCase(Trim(AStr));
  if LowS = 'dc' then
    Result := bmDC
  else if (LowS = 'pulsed_dc') or (LowS = 'pulseddc') then
    Result := bmPulsedDC
  else if LowS = 'rf' then
    Result := bmRF
  else
    Result := bmFloating;
end;

function PotentialModelToStr(AModel: TPotentialModel): string;
begin
  case AModel of
    pmZBL: Result := 'ZBL';
    pmKrC: Result := 'KrC';
  else
    Result := 'ZBL';
  end;
end;

function StrToPotentialModel(const AStr: string): TPotentialModel;
var
  LowS: string;
begin
  LowS := LowerCase(Trim(AStr));
  if LowS = 'krc' then
    Result := pmKrC
  else
    Result := pmZBL;
end;

function ReadJsonString(AObj: TJSONObject; const AKey, ADefault: string): string;
begin
  if (AObj = nil) or (not AObj.TryGetValue<string>(AKey, Result)) then
    Result := ADefault;
end;

function ReadJsonInt(AObj: TJSONObject; const AKey: string; ADefault: Integer): Integer;
begin
  if (AObj = nil) or (not AObj.TryGetValue<Integer>(AKey, Result)) then
    Result := ADefault;
end;

function ReadJsonInt64(AObj: TJSONObject; const AKey: string; ADefault: Int64): Int64;
var
  Val: TJSONValue;
begin
  Result := ADefault;
  if AObj = nil then
    Exit;
  Val := AObj.GetValue(AKey);
  if Val <> nil then
    Result := StrToInt64Def(Trim(Val.Value), ADefault);
end;

function ReadJsonUInt64(AObj: TJSONObject; const AKey: string; ADefault: UInt64): UInt64;
var
  Val: TJSONValue;
begin
  Result := ADefault;
  if AObj = nil then
    Exit;
  Val := AObj.GetValue(AKey);
  if Val <> nil then
    Result := StrToUInt64Def(Trim(Val.Value), ADefault);
end;

function ReadJsonDouble(AObj: TJSONObject; const AKey: string; ADefault: Double): Double;
begin
  if (AObj = nil) or (not AObj.TryGetValue<Double>(AKey, Result)) then
    Result := ADefault;
end;

function ReadJsonDoubleAny(AObj: TJSONObject; const AKeys: array of string;
  ADefault: Double): Double;
var
  I: Integer;
begin
  if AObj <> nil then
    for I := 0 to High(AKeys) do
      if AObj.TryGetValue<Double>(AKeys[I], Result) then
        Exit;
  Result := ADefault;
end;

function ReadJsonBool(AObj: TJSONObject; const AKey: string; ADefault: Boolean): Boolean;
begin
  if (AObj = nil) or (not AObj.TryGetValue<Boolean>(AKey, Result)) then
    Result := ADefault;
end;

function ReadJsonDoubleArray(AObj: TJSONObject; const AKey: string): TArray<Double>;
var
  Arr: TJSONArray;
  I: Integer;
  Val: Double;
begin
  Result := nil;
  if (AObj = nil) or (not AObj.TryGetValue<TJSONArray>(AKey, Arr)) or (Arr = nil) then
    Exit;
  SetLength(Result, Arr.Count);
  for I := 0 to Arr.Count - 1 do
  begin
    if Arr.Items[I].TryGetValue<Double>(Val) then
      Result[I] := Val
    else
      Result[I] := 0.0;
  end;
end;

function SafeJsonFloat(AValue: Double): Double; inline;
begin
  if IsNan(AValue) or IsInfinite(AValue) then
    raise EArgumentOutOfRangeException.Create('Cannot serialize non-finite floating-point value to JSON');
  Result := AValue;
end;

function SafeJsonNum(AValue: Double): TJSONNumber; inline;
begin
  Result := TJSONNumber.Create(SafeJsonFloat(AValue));
end;

function WriteDoubleArray(const AValues: TArray<Double>): TJSONArray;
var
  I: Integer;
begin
  Result := TJSONArray.Create;
  try
    for I := 0 to High(AValues) do
      Result.Add(SafeJsonFloat(AValues[I]));
  except
    Result.Free;
    raise;
  end;
end;

function CreateDefaultAdsProject: TPvdProject;
begin
  Result := Default(TPvdProject);
  Result.SchemaVersion := PVDX_SCHEMA_VERSION;
  Result.Name := 'ADS 4-inch SiO2 LVF Preset';

  Result.Chamber.ChamberRadiusMm := 225.0;
  Result.Chamber.ChamberHeightMm := 350.0;
  Result.Chamber.WallAreaMm2 := 400000.0;
  Result.Chamber.ChimneyEnabled := True;
  Result.Chamber.ChimneyRadiusMm := 62.0;
  Result.Chamber.ChimneyHeightMm := 50.0;
  Result.Chamber.ShutterOpen := True;
  Result.Chamber.ShutterZMm := 55.0;
  Result.Chamber.SubstrateWidthXMm := 20.0;
  Result.Chamber.SubstrateWidthYMm := 36.0;
  Result.Chamber.HolderAreaMm2 := 2500.0;
  Result.Chamber.BladeEnabled := True;
  Result.Chamber.BladeGapZMm := 0.3;
  Result.Chamber.BladeEdgeXMm := -7.5;

  Result.SourceMode := srmSequential;
  SetLength(Result.Sources, 1);
  Result.Sources[0].Name := 'DC_B_Si_4in';
  Result.Sources[0].Kind := pskMagnetron;
  Result.Sources[0].MaterialSymbol := 'Si';
  Result.Sources[0].Pose.Kind := pskMagnetron;
  Result.Sources[0].Pose.CenterXMm := 0.0;
  Result.Sources[0].Pose.CenterYMm := 0.0;
  Result.Sources[0].Pose.LiftZMm := 100.0;
  Result.Sources[0].Pose.TiltThetaRad := 0.0;
  Result.Sources[0].Pose.TiltPhiRad := 0.0;
  Result.Sources[0].Pose.TargetRadiusMm := 50.8;
  Result.Sources[0].UseImportedBField := False;
  Result.Sources[0].BFieldCsvPath := '';
  Result.Sources[0].RacetrackR0Mm := 30.0;
  Result.Sources[0].RacetrackSigmaRMm := 7.0;
  Result.Sources[0].IonCurrentA := 0.65;
  Result.Sources[0].DischargePowerW := 250.0;
  Result.Sources[0].NegIonYieldOverride := -1.0;

  Result.Gas.PressureArMTorr := 2.0;
  Result.Gas.PressureO2MTorr := 0.5;
  Result.Gas.PressureN2MTorr := 0.0;
  Result.Gas.FlowArSccm := 30.0;
  Result.Gas.FlowO2Sccm := 8.0;
  Result.Gas.FlowN2Sccm := 0.0;
  Result.Gas.PumpSpeedLps := 120.0;
  Result.Gas.GasTempK := 300.0;
  Result.Gas.RarefactionAlpha := 0.5;

  Result.Reactive.Enabled := True;
  Result.Reactive.InitThetaO := 0.5;
  Result.Reactive.InitThetaN := 0.0;
  Result.Reactive.OxideOverNitrideDisplacementRate := 1.0;
  Result.Reactive.AlphaTargetO2 := 0.8;
  Result.Reactive.AlphaWallO2 := 0.8;
  Result.Reactive.AlphaTargetN2 := -1.0;
  Result.Reactive.AlphaWallN2 := -1.0;
  Result.Reactive.YieldVoltageExp := 0.0;

  Result.Substrate.WidthXMm := 20.0;
  Result.Substrate.WidthYMm := 36.0;
  Result.Substrate.HolderAreaMm2 := 2500.0;
  Result.Substrate.Motion := smStatic;
  Result.Substrate.IsInsulating := True;
  Result.Substrate.ThicknessMm := 0.5;
  Result.Substrate.EpsilonR := 4.6;
  Result.Substrate.BiasMode := bmFloating;
  Result.Substrate.BiasV := 0.0;
  Result.Substrate.BiasOffV := 0.0;
  Result.Substrate.BiasFreqKHz := 40.0;
  Result.Substrate.BiasDuty := 0.5;
  Result.Substrate.IncludeResputtering := True;
  Result.Substrate.IncludeIonBiasResputtering := False;
  Result.Substrate.AllowSubstrateEtching := False;
  Result.Substrate.SubstrateMaterialSymbol := 'Si';

  Result.Plasma.Vp0V := 15.0;
  Result.Plasma.RfVpAmplitudeV := 0.0;
  Result.Plasma.ElectronTempEv := 2.5;
  Result.Plasma.NiScale := 1.0e16;
  Result.Plasma.MetalIonFrac := 0.02;
  Result.Plasma.DissocO2Frac := 0.10;
  Result.Plasma.DissocN2Frac := 0.05;

  SetLength(Result.MdProbes, 1);
  Result.MdProbes[0].Name := 'center';
  Result.MdProbes[0].XMm := 0.0;
  Result.MdProbes[0].YMm := 0.0;
  Result.MdProbes[0].RadiusMm := 3.0;

  Result.BladeTrajectory.TimesSec := [0.0, 120.0];
  Result.BladeTrajectory.BladePosXMm := [-7.5, 7.5];

  Result.Simulation.Potential := pmZBL;
  Result.Simulation.ChiMinDeg := 0.5;
  Result.Simulation.GridNx := 40;
  Result.Simulation.GridNy := 72;
  Result.Simulation.NumParticles := 200000;
  Result.Simulation.DepositionTimeSec := 120.0;
  Result.Simulation.RecordBladePackets := True;
  Result.Simulation.UseTimeSlicedBlade := False;
  Result.Simulation.SplitMolecularImpacts := True;
  Result.Simulation.Seed := 42;
  Result.Simulation.NumThreads := 0;
  Result.Simulation.UseGPU := True;
  Result.Simulation.StaticFilterMode := sfmBoth;
  Result.Lfpso := DefaultLfpsoOptions;
  Result.MaskDesign := CreateDefaultMaskDesignSettings;
end;

function CadMountToJson(const ACad: TMaskCadMountSpec): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.AddPair('flange_margin_mm', SafeJsonNum(ACad.FlangeMarginMm));
  Result.AddPair('bolt_count', TJSONNumber.Create(ACad.BoltCount));
  Result.AddPair('bolt_circle_radius_mm', SafeJsonNum(ACad.BoltCircleRadiusMm));
  Result.AddPair('bolt_hole_diameter_mm', SafeJsonNum(ACad.BoltHoleDiameterMm));
  Result.AddPair('bolt_phase_deg', SafeJsonNum(ACad.BoltPhaseDeg));
  Result.AddPair('alignment_notch', TJSONBool.Create(ACad.AlignmentNotch));
end;

procedure ReadCadMountFromJson(AObj: TJSONObject; var ACad: TMaskCadMountSpec);
begin
  if AObj = nil then
    Exit;
  ACad.FlangeMarginMm := ReadJsonDouble(AObj, 'flange_margin_mm', ACad.FlangeMarginMm);
  ACad.BoltCount := ReadJsonInt(AObj, 'bolt_count', ACad.BoltCount);
  ACad.BoltCircleRadiusMm := ReadJsonDouble(AObj, 'bolt_circle_radius_mm', ACad.BoltCircleRadiusMm);
  ACad.BoltHoleDiameterMm := ReadJsonDouble(AObj, 'bolt_hole_diameter_mm', ACad.BoltHoleDiameterMm);
  ACad.BoltPhaseDeg := ReadJsonDouble(AObj, 'bolt_phase_deg', ACad.BoltPhaseDeg);
  ACad.AlignmentNotch := ReadJsonBool(AObj, 'alignment_notch', ACad.AlignmentNotch);
end;

function MaskSpecToJson(const AMask: TMaskSpec): TJSONObject;
var
  Arr, LoopArr, PtArr: TJSONArray;
  Obj: TJSONObject;
  I, J: Integer;
begin
  Result := TJSONObject.Create;
  Result.AddPair('id', AMask.Id);
  Result.AddPair('name', AMask.Name);
  Result.AddPair('enabled', TJSONBool.Create(AMask.Enabled));
  Result.AddPair('mount', MaskMountToStr(AMask.Mount));
  Result.AddPair('source_index', TJSONNumber.Create(AMask.SourceIndex));
  Result.AddPair('z_mm', SafeJsonNum(AMask.ZMm));
  Result.AddPair('z_offset_mm', SafeJsonNum(AMask.ZOffsetMm));
  Result.AddPair('center_x_mm', SafeJsonNum(AMask.CenterXMm));
  Result.AddPair('center_y_mm', SafeJsonNum(AMask.CenterYMm));
  Result.AddPair('outer_radius_mm', SafeJsonNum(AMask.OuterRadiusMm));
  Result.AddPair('rotation_deg', SafeJsonNum(AMask.RotationDeg));
  Result.AddPair('track_holder_orbit', TJSONBool.Create(AMask.TrackHolderOrbit));
  Result.AddPair('block_outside_outer_radius', TJSONBool.Create(AMask.BlockOutsideOuterRadius));
  Result.AddPair('polarity', MaskPolarityToStr(AMask.Polarity));
  Result.AddPair('num_struts', TJSONNumber.Create(AMask.NumStruts));
  Result.AddPair('strut_width_mm', SafeJsonNum(AMask.StrutWidthMm));
  Result.AddPair('strut_phase_deg', SafeJsonNum(AMask.StrutPhaseDeg));
  Result.AddPair('shape_kind', MaskShapeToStr(AMask.ShapeKind));
  Result.AddPair('symmetric_slit', TJSONBool.Create(AMask.SymmetricSlit));

  if Length(AMask.SlitKnots) > 0 then
  begin
    Arr := TJSONArray.Create;
    for I := 0 to High(AMask.SlitKnots) do
    begin
      Obj := TJSONObject.Create;
      Obj.AddPair('u', SafeJsonNum(AMask.SlitKnots[I].U));
      Obj.AddPair('v_min', SafeJsonNum(AMask.SlitKnots[I].VMin));
      Obj.AddPair('v_max', SafeJsonNum(AMask.SlitKnots[I].VMax));
      Arr.AddElement(Obj);
    end;
    Result.AddPair('slit_knots', Arr);
  end;

  Result.AddPair('polar_num_sectors', TJSONNumber.Create(AMask.PolarNumSectors));
  Result.AddPair('polar_phase_deg', SafeJsonNum(AMask.PolarPhaseDeg));
  if Length(AMask.PolarKnots) > 0 then
  begin
    Arr := TJSONArray.Create;
    for I := 0 to High(AMask.PolarKnots) do
    begin
      Obj := TJSONObject.Create;
      Obj.AddPair('r', SafeJsonNum(AMask.PolarKnots[I].R));
      Obj.AddPair('open_angle_deg', SafeJsonNum(AMask.PolarKnots[I].OpenAngleDeg));
      Arr.AddElement(Obj);
    end;
    Result.AddPair('polar_knots', Arr);
  end;

  Result.AddPair('contour_offset_u', SafeJsonNum(AMask.ContourOffsetU));
  Result.AddPair('contour_offset_v', SafeJsonNum(AMask.ContourOffsetV));
  if Length(AMask.ContourRadii) > 0 then
  begin
    Arr := TJSONArray.Create;
    for I := 0 to High(AMask.ContourRadii) do
      Arr.AddElement(SafeJsonNum(AMask.ContourRadii[I]));
    Result.AddPair('contour_radii', Arr);
  end;

  if Length(AMask.PolygonLoops) > 0 then
  begin
    Arr := TJSONArray.Create;
    for I := 0 to High(AMask.PolygonLoops) do
    begin
      LoopArr := TJSONArray.Create;
      for J := 0 to High(AMask.PolygonLoops[I]) do
      begin
        PtArr := TJSONArray.Create;
        PtArr.AddElement(SafeJsonNum(AMask.PolygonLoops[I][J].U));
        PtArr.AddElement(SafeJsonNum(AMask.PolygonLoops[I][J].V));
        LoopArr.AddElement(PtArr);
      end;
      Arr.AddElement(LoopArr);
    end;
    Result.AddPair('polygon_loops', Arr);
  end;

  Result.AddPair('grid_nu', TJSONNumber.Create(AMask.GridNu));
  Result.AddPair('grid_nv', TJSONNumber.Create(AMask.GridNv));
  Result.AddPair('grid_half_extent_mm', SafeJsonNum(AMask.GridHalfExtentMm));
  if Length(AMask.GridOpen) > 0 then
  begin
    Arr := TJSONArray.Create;
    for I := 0 to High(AMask.GridOpen) do
      Arr.AddElement(TJSONNumber.Create(AMask.GridOpen[I]));
    Result.AddPair('grid_open', Arr);
  end;
  Result.AddPair('cad_mount', CadMountToJson(AMask.CadMount));
end;

function LoadMaskSpecFromJson(AObj: TJSONObject): TMaskSpec;
var
  Arr, LoopArr, PtArr: TJSONArray;
  Item: TJSONObject;
  I, J: Integer;
begin
  Result := CreateDefaultMaskSpec(StrToMaskMount(ReadJsonString(AObj, 'mount', 'shutter')),
    ReadJsonDouble(AObj, 'outer_radius_mm', 55.0));
  Result.Id := ReadJsonString(AObj, 'id', Result.Id);
  Result.Name := ReadJsonString(AObj, 'name', Result.Name);
  Result.Enabled := ReadJsonBool(AObj, 'enabled', Result.Enabled);
  Result.SourceIndex := ReadJsonInt(AObj, 'source_index', Result.SourceIndex);
  Result.ZMm := ReadJsonDouble(AObj, 'z_mm', Result.ZMm);
  Result.ZOffsetMm := ReadJsonDouble(AObj, 'z_offset_mm', Result.ZOffsetMm);
  Result.CenterXMm := ReadJsonDouble(AObj, 'center_x_mm', Result.CenterXMm);
  Result.CenterYMm := ReadJsonDouble(AObj, 'center_y_mm', Result.CenterYMm);
  Result.RotationDeg := ReadJsonDouble(AObj, 'rotation_deg', Result.RotationDeg);
  Result.TrackHolderOrbit := ReadJsonBool(AObj, 'track_holder_orbit', Result.TrackHolderOrbit);
  Result.BlockOutsideOuterRadius := ReadJsonBool(AObj, 'block_outside_outer_radius', Result.BlockOutsideOuterRadius);
  Result.Polarity := StrToMaskPolarity(ReadJsonString(AObj, 'polarity', 'aperture'));
  Result.NumStruts := ReadJsonInt(AObj, 'num_struts', Result.NumStruts);
  Result.StrutWidthMm := ReadJsonDouble(AObj, 'strut_width_mm', Result.StrutWidthMm);
  Result.StrutPhaseDeg := ReadJsonDouble(AObj, 'strut_phase_deg', Result.StrutPhaseDeg);
  Result.ShapeKind := StrToMaskShape(ReadJsonString(AObj, 'shape_kind', 'slit'));
  Result.SymmetricSlit := ReadJsonBool(AObj, 'symmetric_slit', Result.SymmetricSlit);

  Arr := AObj.GetValue<TJSONArray>('slit_knots', nil);
  if Arr <> nil then
  begin
    SetLength(Result.SlitKnots, Arr.Count);
    for I := 0 to Arr.Count - 1 do
    begin
      Item := Arr.Items[I] as TJSONObject;
      Result.SlitKnots[I].U := ReadJsonDouble(Item, 'u', 0.0);
      Result.SlitKnots[I].VMin := ReadJsonDouble(Item, 'v_min', 0.0);
      Result.SlitKnots[I].VMax := ReadJsonDouble(Item, 'v_max', 0.0);
    end;
  end;

  Result.PolarNumSectors := ReadJsonInt(AObj, 'polar_num_sectors', Result.PolarNumSectors);
  Result.PolarPhaseDeg := ReadJsonDouble(AObj, 'polar_phase_deg', Result.PolarPhaseDeg);
  Arr := AObj.GetValue<TJSONArray>('polar_knots', nil);
  if Arr <> nil then
  begin
    SetLength(Result.PolarKnots, Arr.Count);
    for I := 0 to Arr.Count - 1 do
    begin
      Item := Arr.Items[I] as TJSONObject;
      Result.PolarKnots[I].R := ReadJsonDouble(Item, 'r', 0.0);
      Result.PolarKnots[I].OpenAngleDeg := ReadJsonDouble(Item, 'open_angle_deg', 0.0);
    end;
  end;

  Result.ContourOffsetU := ReadJsonDouble(AObj, 'contour_offset_u', 0.0);
  Result.ContourOffsetV := ReadJsonDouble(AObj, 'contour_offset_v', 0.0);
  Arr := AObj.GetValue<TJSONArray>('contour_radii', nil);
  if Arr <> nil then
  begin
    SetLength(Result.ContourRadii, Arr.Count);
    for I := 0 to Arr.Count - 1 do
      Result.ContourRadii[I] := Arr.Items[I].AsType<Double>;
  end;

  Arr := AObj.GetValue<TJSONArray>('polygon_loops', nil);
  if Arr <> nil then
  begin
    SetLength(Result.PolygonLoops, Arr.Count);
    for I := 0 to Arr.Count - 1 do
    begin
      LoopArr := Arr.Items[I] as TJSONArray;
      SetLength(Result.PolygonLoops[I], LoopArr.Count);
      for J := 0 to LoopArr.Count - 1 do
      begin
        PtArr := LoopArr.Items[J] as TJSONArray;
        if PtArr.Count >= 2 then
        begin
          Result.PolygonLoops[I][J].U := PtArr.Items[0].AsType<Double>;
          Result.PolygonLoops[I][J].V := PtArr.Items[1].AsType<Double>;
        end;
      end;
    end;
  end;

  Result.GridNu := ReadJsonInt(AObj, 'grid_nu', Result.GridNu);
  Result.GridNv := ReadJsonInt(AObj, 'grid_nv', Result.GridNv);
  Result.GridHalfExtentMm := ReadJsonDouble(AObj, 'grid_half_extent_mm', Result.OuterRadiusMm);
  Arr := AObj.GetValue<TJSONArray>('grid_open', nil);
  if Arr <> nil then
  begin
    SetLength(Result.GridOpen, Arr.Count);
    for I := 0 to Arr.Count - 1 do
      Result.GridOpen[I] := Byte(Arr.Items[I].AsType<Integer> and 1);
  end;
  ReadCadMountFromJson(AObj.GetValue<TJSONObject>('cad_mount', nil), Result.CadMount);
end;

function MaskDesignToJson(const AD: TMaskDesignSettings): TJSONObject;
var
  TgtObj: TJSONObject;
  Arr: TJSONArray;
  I: Integer;
begin
  Result := TJSONObject.Create;
  Result.AddPair('multi_source_mode', MaskMultiSourceModeToStr(AD.MultiSourceMode));
  Result.AddPair('cosputter_objective', MaskCosputterObjectiveToStr(AD.CosputterObjective));
  Result.AddPair('mount', MaskMountToStr(AD.Mount));
  Result.AddPair('auto_select_shape', TJSONBool.Create(AD.AutoSelectShape));
  Result.AddPair('shape_kind', MaskShapeToStr(AD.ShapeKind));
  Result.AddPair('polarity', MaskPolarityToStr(AD.Polarity));
  Result.AddPair('z_mm', SafeJsonNum(AD.ZMm));
  Result.AddPair('z_offset_mm', SafeJsonNum(AD.ZOffsetMm));
  Result.AddPair('outer_radius_mm', SafeJsonNum(AD.OuterRadiusMm));
  Result.AddPair('min_feature_width_mm', SafeJsonNum(AD.MinFeatureWidthMm));
  Result.AddPair('frame_margin_mm', SafeJsonNum(AD.FrameMarginMm));
  Result.AddPair('min_transmission', SafeJsonNum(AD.MinTransmission));
  Result.AddPair('weight_rms', SafeJsonNum(AD.WeightRms));
  Result.AddPair('weight_pv', SafeJsonNum(AD.WeightPv));
  Result.AddPair('weight_trans', SafeJsonNum(AD.WeightTrans));
  Result.AddPair('weight_flux', SafeJsonNum(AD.WeightFlux));
  Result.AddPair('weight_smooth', SafeJsonNum(AD.WeightSmooth));
  Result.AddPair('num_knots', TJSONNumber.Create(AD.NumKnots));
  Result.AddPair('polar_num_sectors', TJSONNumber.Create(AD.PolarNumSectors));
  Result.AddPair('grid_res_2d', TJSONNumber.Create(AD.GridRes2D));
  Result.AddPair('num_struts', TJSONNumber.Create(AD.NumStruts));
  Result.AddPair('strut_width_mm', SafeJsonNum(AD.StrutWidthMm));
  Result.AddPair('particles', TJSONNumber.Create(AD.Particles));
  Result.AddPair('max_mask_packets', TJSONNumber.Create(AD.MaxMaskPackets));
  Result.AddPair('verify_full_mc', TJSONBool.Create(AD.VerifyFullMc));
  Result.AddPair('use_gpu', TJSONBool.Create(AD.UseGPU));
  if Length(AD.SelectedSources) > 0 then
  begin
    Arr := TJSONArray.Create;
    for I := 0 to High(AD.SelectedSources) do
      Arr.AddElement(TJSONNumber.Create(AD.SelectedSources[I]));
    Result.AddPair('selected_sources', Arr);
  end;
  TgtObj := TJSONObject.Create;
  TgtObj.AddPair('target_kind', MaskTargetKindToStr(AD.Target.TargetKind));
  TgtObj.AddPair('axis_1d', MaskAxis1DToStr(AD.Target.Axis1D));
  TgtObj.AddPair('profile_mode', MaskProfileModeToStr(AD.Target.ProfileMode));
  TgtObj.AddPair('base_thickness_A', SafeJsonNum(AD.Target.BaseThicknessA));
  TgtObj.AddPair('linear_slope_per_mm', SafeJsonNum(AD.Target.LinearSlopePerMm));
  TgtObj.AddPair('use_circular_roi', TJSONBool.Create(AD.Target.UseCircularRoi));
  TgtObj.AddPair('roi_radius_mm', SafeJsonNum(AD.Target.RoiRadiusMm));
  TgtObj.AddPair('roi_edge_margin_mm', SafeJsonNum(AD.Target.RoiEdgeMarginMm));
  Result.AddPair('target', TgtObj);
  Result.AddPair('cad_mount', CadMountToJson(AD.CadMount));
end;

function LoadMaskDesignFromJson(AObj: TJSONObject): TMaskDesignSettings;
var
  TgtObj: TJSONObject;
  Arr: TJSONArray;
  I: Integer;
begin
  Result := CreateDefaultMaskDesignSettings;
  if AObj = nil then
    Exit;
  Result.MultiSourceMode := StrToMaskMultiSourceMode(ReadJsonString(AObj, 'multi_source_mode', 'single'));
  Result.CosputterObjective := StrToMaskCosputterObjective(ReadJsonString(AObj, 'cosputter_objective', 'per_source'));
  Result.Mount := StrToMaskMount(ReadJsonString(AObj, 'mount', 'shutter'));
  Result.AutoSelectShape := ReadJsonBool(AObj, 'auto_select_shape', Result.AutoSelectShape);
  Result.ShapeKind := StrToMaskShape(ReadJsonString(AObj, 'shape_kind', 'slit'));
  Result.Polarity := StrToMaskPolarity(ReadJsonString(AObj, 'polarity', 'aperture'));
  Result.ZMm := ReadJsonDouble(AObj, 'z_mm', Result.ZMm);
  Result.ZOffsetMm := ReadJsonDouble(AObj, 'z_offset_mm', Result.ZOffsetMm);
  Result.OuterRadiusMm := ReadJsonDouble(AObj, 'outer_radius_mm', Result.OuterRadiusMm);
  Result.MinFeatureWidthMm := ReadJsonDouble(AObj, 'min_feature_width_mm', Result.MinFeatureWidthMm);
  Result.FrameMarginMm := ReadJsonDouble(AObj, 'frame_margin_mm', Result.FrameMarginMm);
  Result.MinTransmission := ReadJsonDouble(AObj, 'min_transmission', Result.MinTransmission);
  Result.WeightRms := ReadJsonDouble(AObj, 'weight_rms', Result.WeightRms);
  Result.WeightPv := ReadJsonDouble(AObj, 'weight_pv', Result.WeightPv);
  Result.WeightTrans := ReadJsonDouble(AObj, 'weight_trans', Result.WeightTrans);
  Result.WeightFlux := ReadJsonDouble(AObj, 'weight_flux', Result.WeightFlux);
  Result.WeightSmooth := ReadJsonDouble(AObj, 'weight_smooth', Result.WeightSmooth);
  Result.NumKnots := ReadJsonInt(AObj, 'num_knots', Result.NumKnots);
  Result.PolarNumSectors := ReadJsonInt(AObj, 'polar_num_sectors', Result.PolarNumSectors);
  Result.GridRes2D := ReadJsonInt(AObj, 'grid_res_2d', Result.GridRes2D);
  Result.NumStruts := ReadJsonInt(AObj, 'num_struts', Result.NumStruts);
  Result.StrutWidthMm := ReadJsonDouble(AObj, 'strut_width_mm', Result.StrutWidthMm);
  Result.Particles := ReadJsonInt64(AObj, 'particles', Result.Particles);
  Result.MaxMaskPackets := ReadJsonInt(AObj, 'max_mask_packets', Result.MaxMaskPackets);
  Result.VerifyFullMc := ReadJsonBool(AObj, 'verify_full_mc', Result.VerifyFullMc);
  Result.UseGPU := ReadJsonBool(AObj, 'use_gpu', Result.UseGPU);
  Arr := AObj.GetValue<TJSONArray>('selected_sources', nil);
  if Arr <> nil then
  begin
    SetLength(Result.SelectedSources, Arr.Count);
    for I := 0 to Arr.Count - 1 do
      Result.SelectedSources[I] := Arr.Items[I].AsType<Integer>;
  end;
  TgtObj := AObj.GetValue<TJSONObject>('target', nil);
  if TgtObj <> nil then
  begin
    Result.Target.TargetKind := StrToMaskTargetKind(ReadJsonString(TgtObj, 'target_kind', 'uniform'));
    Result.Target.Axis1D := StrToMaskAxis1D(ReadJsonString(TgtObj, 'axis_1d', 'x'));
    Result.Target.ProfileMode := StrToMaskProfileMode(ReadJsonString(TgtObj, 'profile_mode', 'relative'));
    Result.Target.BaseThicknessA := ReadJsonDouble(TgtObj, 'base_thickness_A', Result.Target.BaseThicknessA);
    Result.Target.LinearSlopePerMm := ReadJsonDouble(TgtObj, 'linear_slope_per_mm', Result.Target.LinearSlopePerMm);
    Result.Target.UseCircularRoi := ReadJsonBool(TgtObj, 'use_circular_roi', Result.Target.UseCircularRoi);
    Result.Target.RoiRadiusMm := ReadJsonDouble(TgtObj, 'roi_radius_mm', Result.Target.RoiRadiusMm);
    Result.Target.RoiEdgeMarginMm := ReadJsonDouble(TgtObj, 'roi_edge_margin_mm', Result.Target.RoiEdgeMarginMm);
  end;
  ReadCadMountFromJson(AObj.GetValue<TJSONObject>('cad_mount', nil), Result.CadMount);
end;

function BuildCompiledProjectMasks(const AProject: TPvdProject;
  const ARecordOnlyIndices: TArray<Integer>): TArray<TCompiledMask>;
var
  AllPoses: TArray<TSourcePose>;
  I: Integer;
begin
  if Length(AProject.Masks) = 0 then
    Exit(nil);
  SetLength(AllPoses, Length(AProject.Sources));
  for I := 0 to High(AProject.Sources) do
    AllPoses[I] := AProject.Sources[I].Pose;
  Result := CompileMasksForGeometry(AProject.Chamber, AllPoses, AProject.Masks, ARecordOnlyIndices);
end;

function ProjectToJsonObject(const AProject: TPvdProject): TJSONObject;
var
  ChamberObj, GasObj, ReactiveObj, SubObj, PlasmaObj, TrajObj, SimObj, LfpsoObj: TJSONObject;
  SrcObj, PoseObj, ProbeObj, CalObj, BoundObj: TJSONObject;
  SourcesArr, ProbesArr, CalArr, BoundsArr: TJSONArray;
  I: Integer;
begin
  Result := TJSONObject.Create;
  try
    if AProject.SchemaVersion > 0 then
      Result.AddPair('schema_version', TJSONNumber.Create(AProject.SchemaVersion))
    else
      Result.AddPair('schema_version', TJSONNumber.Create(PVDX_SCHEMA_VERSION));
    Result.AddPair('units', PVDX_UNITS_TAG);
    Result.AddPair('name', AProject.Name);

    ChamberObj := TJSONObject.Create;
    ChamberObj.AddPair('chamber_radius_mm', SafeJsonNum(AProject.Chamber.ChamberRadiusMm));
    ChamberObj.AddPair('chamber_height_mm', SafeJsonNum(AProject.Chamber.ChamberHeightMm));
    ChamberObj.AddPair('A_wall_mm2', SafeJsonNum(AProject.Chamber.WallAreaMm2));
    ChamberObj.AddPair('chimney_enabled', TJSONBool.Create(AProject.Chamber.ChimneyEnabled));
    ChamberObj.AddPair('chimney_radius_mm', SafeJsonNum(AProject.Chamber.ChimneyRadiusMm));
    ChamberObj.AddPair('chimney_height_mm', SafeJsonNum(AProject.Chamber.ChimneyHeightMm));
    ChamberObj.AddPair('shutter_open', TJSONBool.Create(AProject.Chamber.ShutterOpen));
    ChamberObj.AddPair('shutter_z_mm', SafeJsonNum(AProject.Chamber.ShutterZMm));
    ChamberObj.AddPair('shutter_model', ShutterModelToStr(AProject.Chamber.ShutterModel));
    ChamberObj.AddPair('shutter_disk_radius_mm', SafeJsonNum(AProject.Chamber.ShutterDiskRadiusMm));
    ChamberObj.AddPair('shutter_aperture_radius_mm', SafeJsonNum(AProject.Chamber.ShutterApertureRadiusMm));
    ChamberObj.AddPair('shutter_angle_deg', SafeJsonNum(AProject.Chamber.ShutterAngleDeg));
    ChamberObj.AddPair('shutter_motion', ShutterMotionToStr(AProject.Chamber.ShutterMotion));
    ChamberObj.AddPair('carousel_enabled', TJSONBool.Create(AProject.Chamber.CarouselEnabled));
    ChamberObj.AddPair('carousel_orbit_radius_mm', SafeJsonNum(AProject.Chamber.CarouselOrbitRadiusMm));
    ChamberObj.AddPair('holder_angle_deg', SafeJsonNum(AProject.Chamber.HolderAngleDeg));
    ChamberObj.AddPair('holder_motion', CarouselMotionToStr(AProject.Chamber.HolderMotion));
    ChamberObj.AddPair('substrate_width_x_mm', SafeJsonNum(AProject.Chamber.SubstrateWidthXMm));
    ChamberObj.AddPair('substrate_width_y_mm', SafeJsonNum(AProject.Chamber.SubstrateWidthYMm));
    ChamberObj.AddPair('A_holder_mm2', SafeJsonNum(AProject.Chamber.HolderAreaMm2));
    ChamberObj.AddPair('blade_enabled', TJSONBool.Create(AProject.Chamber.BladeEnabled));
    ChamberObj.AddPair('blade_gap_z_mm', SafeJsonNum(AProject.Chamber.BladeGapZMm));
    ChamberObj.AddPair('blade_edge_x_mm', SafeJsonNum(AProject.Chamber.BladeEdgeXMm));
    Result.AddPair('chamber', ChamberObj);

    Result.AddPair('source_mode', SourceModeToStr(AProject.SourceMode));

    SourcesArr := TJSONArray.Create;
    for I := 0 to High(AProject.Sources) do
    begin
      SrcObj := TJSONObject.Create;
      SrcObj.AddPair('name', AProject.Sources[I].Name);
      SrcObj.AddPair('kind', SourceKindToStr(AProject.Sources[I].Kind));
      SrcObj.AddPair('material_symbol', AProject.Sources[I].MaterialSymbol);

      PoseObj := TJSONObject.Create;
      PoseObj.AddPair('center_x_mm', SafeJsonNum(AProject.Sources[I].Pose.CenterXMm));
      PoseObj.AddPair('center_y_mm', SafeJsonNum(AProject.Sources[I].Pose.CenterYMm));
      PoseObj.AddPair('lift_z_mm', SafeJsonNum(AProject.Sources[I].Pose.LiftZMm));
      PoseObj.AddPair('tilt_theta_rad', SafeJsonNum(AProject.Sources[I].Pose.TiltThetaRad));
      PoseObj.AddPair('tilt_phi_rad', SafeJsonNum(AProject.Sources[I].Pose.TiltPhiRad));
      PoseObj.AddPair('target_radius_mm', SafeJsonNum(AProject.Sources[I].Pose.TargetRadiusMm));
      PoseObj.AddPair('has_chimney_override', TJSONBool.Create(AProject.Sources[I].Pose.HasChimneyOverride));
      PoseObj.AddPair('chimney_enabled', TJSONBool.Create(AProject.Sources[I].Pose.ChimneyEnabled));
      PoseObj.AddPair('chimney_radius_mm', SafeJsonNum(AProject.Sources[I].Pose.ChimneyRadiusMm));
      PoseObj.AddPair('chimney_height_mm', SafeJsonNum(AProject.Sources[I].Pose.ChimneyHeightMm));
      PoseObj.AddPair('chimney_bottom_z_mm', SafeJsonNum(AProject.Sources[I].Pose.ChimneyBottomZMm));
      SrcObj.AddPair('pose', PoseObj);

      SrcObj.AddPair('use_imported_b_field', TJSONBool.Create(AProject.Sources[I].UseImportedBField));
      SrcObj.AddPair('b_field_csv_path', AProject.Sources[I].BFieldCsvPath);
      SrcObj.AddPair('racetrack_r0_mm', SafeJsonNum(AProject.Sources[I].RacetrackR0Mm));
      SrcObj.AddPair('racetrack_sigma_r_mm', SafeJsonNum(AProject.Sources[I].RacetrackSigmaRMm));
      SrcObj.AddPair('ion_current_A', SafeJsonNum(AProject.Sources[I].IonCurrentA));
      SrcObj.AddPair('discharge_power_W', SafeJsonNum(AProject.Sources[I].DischargePowerW));
      SrcObj.AddPair('neg_ion_yield_override', SafeJsonNum(AProject.Sources[I].NegIonYieldOverride));
      SourcesArr.AddElement(SrcObj);
    end;
    Result.AddPair('sources', SourcesArr);

    GasObj := TJSONObject.Create;
    GasObj.AddPair('pressure_Ar_mTorr', SafeJsonNum(AProject.Gas.PressureArMTorr));
    GasObj.AddPair('pressure_O2_mTorr', SafeJsonNum(AProject.Gas.PressureO2MTorr));
    GasObj.AddPair('pressure_N2_mTorr', SafeJsonNum(AProject.Gas.PressureN2MTorr));
    GasObj.AddPair('flow_Ar_sccm', SafeJsonNum(AProject.Gas.FlowArSccm));
    GasObj.AddPair('flow_O2_sccm', SafeJsonNum(AProject.Gas.FlowO2Sccm));
    GasObj.AddPair('flow_N2_sccm', SafeJsonNum(AProject.Gas.FlowN2Sccm));
    GasObj.AddPair('pump_speed_Lps', SafeJsonNum(AProject.Gas.PumpSpeedLps));
    GasObj.AddPair('gas_temp_K', SafeJsonNum(AProject.Gas.GasTempK));
    GasObj.AddPair('rarefaction_alpha', SafeJsonNum(AProject.Gas.RarefactionAlpha));
    Result.AddPair('gas', GasObj);

    ReactiveObj := TJSONObject.Create;
    ReactiveObj.AddPair('enabled', TJSONBool.Create(AProject.Reactive.Enabled));
    ReactiveObj.AddPair('init_theta_O', SafeJsonNum(AProject.Reactive.InitThetaO));
    ReactiveObj.AddPair('init_theta_N', SafeJsonNum(AProject.Reactive.InitThetaN));
    ReactiveObj.AddPair('oxide_over_nitride_displacement_rate',
      SafeJsonNum(AProject.Reactive.OxideOverNitrideDisplacementRate));
    ReactiveObj.AddPair('alpha_target_O2', SafeJsonNum(AProject.Reactive.AlphaTargetO2));
    ReactiveObj.AddPair('alpha_wall_O2', SafeJsonNum(AProject.Reactive.AlphaWallO2));
    ReactiveObj.AddPair('alpha_target_N2', SafeJsonNum(AProject.Reactive.AlphaTargetN2));
    ReactiveObj.AddPair('alpha_wall_N2', SafeJsonNum(AProject.Reactive.AlphaWallN2));
    ReactiveObj.AddPair('yield_voltage_exp', SafeJsonNum(AProject.Reactive.YieldVoltageExp));
    Result.AddPair('reactive', ReactiveObj);

    SubObj := TJSONObject.Create;
    SubObj.AddPair('width_x_mm', SafeJsonNum(AProject.Substrate.WidthXMm));
    SubObj.AddPair('width_y_mm', SafeJsonNum(AProject.Substrate.WidthYMm));
    SubObj.AddPair('A_holder_mm2', SafeJsonNum(AProject.Substrate.HolderAreaMm2));
    SubObj.AddPair('motion', SubstrateMotionToStr(AProject.Substrate.Motion));
    SubObj.AddPair('is_insulating', TJSONBool.Create(AProject.Substrate.IsInsulating));
    SubObj.AddPair('thickness_mm', SafeJsonNum(AProject.Substrate.ThicknessMm));
    SubObj.AddPair('epsilon_r', SafeJsonNum(AProject.Substrate.EpsilonR));
    SubObj.AddPair('bias_mode', BiasModeToStr(AProject.Substrate.BiasMode));
    SubObj.AddPair('bias_V', SafeJsonNum(AProject.Substrate.BiasV));
    SubObj.AddPair('bias_V_off', SafeJsonNum(AProject.Substrate.BiasOffV));
    SubObj.AddPair('bias_freq_kHz', SafeJsonNum(AProject.Substrate.BiasFreqKHz));
    SubObj.AddPair('bias_duty', SafeJsonNum(AProject.Substrate.BiasDuty));
    SubObj.AddPair('include_resputtering', TJSONBool.Create(AProject.Substrate.IncludeResputtering));
    SubObj.AddPair('include_ion_bias_resputtering', TJSONBool.Create(AProject.Substrate.IncludeIonBiasResputtering));
    SubObj.AddPair('allow_substrate_etching', TJSONBool.Create(AProject.Substrate.AllowSubstrateEtching));
    SubObj.AddPair('substrate_material_symbol', AProject.Substrate.SubstrateMaterialSymbol);
    Result.AddPair('substrate', SubObj);

    PlasmaObj := TJSONObject.Create;
    PlasmaObj.AddPair('Vp0_V', SafeJsonNum(AProject.Plasma.Vp0V));
    PlasmaObj.AddPair('rf_Vp_amplitude_V', SafeJsonNum(AProject.Plasma.RfVpAmplitudeV));
    PlasmaObj.AddPair('electron_temp_eV', SafeJsonNum(AProject.Plasma.ElectronTempEv));
    PlasmaObj.AddPair('ni_scale', SafeJsonNum(AProject.Plasma.NiScale));
    PlasmaObj.AddPair('metal_ion_frac', SafeJsonNum(AProject.Plasma.MetalIonFrac));
    PlasmaObj.AddPair('dissoc_O2_frac', SafeJsonNum(AProject.Plasma.DissocO2Frac));
    PlasmaObj.AddPair('dissoc_N2_frac', SafeJsonNum(AProject.Plasma.DissocN2Frac));
    Result.AddPair('plasma', PlasmaObj);

    ProbesArr := TJSONArray.Create;
    for I := 0 to High(AProject.MdProbes) do
    begin
      ProbeObj := TJSONObject.Create;
      ProbeObj.AddPair('name', AProject.MdProbes[I].Name);
      ProbeObj.AddPair('x_mm', SafeJsonNum(AProject.MdProbes[I].XMm));
      ProbeObj.AddPair('y_mm', SafeJsonNum(AProject.MdProbes[I].YMm));
      ProbeObj.AddPair('radius_mm', SafeJsonNum(AProject.MdProbes[I].RadiusMm));
      ProbesArr.AddElement(ProbeObj);
    end;
    Result.AddPair('md_probes', ProbesArr);

    TrajObj := TJSONObject.Create;
    TrajObj.AddPair('times_sec', WriteDoubleArray(AProject.BladeTrajectory.TimesSec));
    TrajObj.AddPair('blade_pos_x_mm', WriteDoubleArray(AProject.BladeTrajectory.BladePosXMm));
    Result.AddPair('blade_trajectory', TrajObj);

    TrajObj := TJSONObject.Create;
    TrajObj.AddPair('times_sec', WriteDoubleArray(AProject.ShutterTrajectory.TimesSec));
    TrajObj.AddPair('angles_deg', WriteDoubleArray(AProject.ShutterTrajectory.AnglesDeg));
    Result.AddPair('shutter_trajectory', TrajObj);

    TrajObj := TJSONObject.Create;
    TrajObj.AddPair('times_sec', WriteDoubleArray(AProject.HolderTrajectory.TimesSec));
    TrajObj.AddPair('angles_deg', WriteDoubleArray(AProject.HolderTrajectory.AnglesDeg));
    Result.AddPair('holder_trajectory', TrajObj);

    SimObj := TJSONObject.Create;
    SimObj.AddPair('potential', PotentialModelToStr(AProject.Simulation.Potential));
    SimObj.AddPair('chi_min_deg', SafeJsonNum(AProject.Simulation.ChiMinDeg));
    SimObj.AddPair('grid_nx', TJSONNumber.Create(AProject.Simulation.GridNx));
    SimObj.AddPair('grid_ny', TJSONNumber.Create(AProject.Simulation.GridNy));
    SimObj.AddPair('num_particles', TJSONNumber.Create(AProject.Simulation.NumParticles));
    SimObj.AddPair('deposition_time_sec', SafeJsonNum(AProject.Simulation.DepositionTimeSec));
    SimObj.AddPair('record_blade_packets', TJSONBool.Create(AProject.Simulation.RecordBladePackets));
    SimObj.AddPair('use_time_sliced_blade', TJSONBool.Create(AProject.Simulation.UseTimeSlicedBlade));
    SimObj.AddPair('split_molecular_impacts', TJSONBool.Create(AProject.Simulation.SplitMolecularImpacts));
    SimObj.AddPair('seed', TJSONNumber.Create(AProject.Simulation.Seed));
    SimObj.AddPair('num_threads', TJSONNumber.Create(AProject.Simulation.NumThreads));
    SimObj.AddPair('use_gpu', TJSONBool.Create(AProject.Simulation.UseGPU));
    SimObj.AddPair('static_filter_mode', StaticFilterModeToStr(AProject.Simulation.StaticFilterMode));
    Result.AddPair('simulation', SimObj);

    CalArr := TJSONArray.Create;
    for I := 0 to High(AProject.CalibrationDatasets) do
    begin
      CalObj := TJSONObject.Create;
      CalObj.AddPair('name', AProject.CalibrationDatasets[I].Name);
      CalObj.AddPair('kind', CalDatasetKindToStr(AProject.CalibrationDatasets[I].Kind));
      CalObj.AddPair('enabled', TJSONBool.Create(AProject.CalibrationDatasets[I].Enabled));
      CalObj.AddPair('weight', SafeJsonNum(AProject.CalibrationDatasets[I].Weight));
      CalObj.AddPair('file_path', AProject.CalibrationDatasets[I].FilePath);
      CalObj.AddPair('telemetry_log_path', AProject.CalibrationDatasets[I].TelemetryLogPath);
      CalObj.AddPair('recipe_path', AProject.CalibrationDatasets[I].RecipePath);
      CalObj.AddPair('psu_channel', AProject.CalibrationDatasets[I].PsuChannel);
      CalObj.AddPair('target_layer_material', AProject.CalibrationDatasets[I].TargetLayerMaterial);
      CalObj.AddPair('gas_mfc1', AdsGasRoleToStr(AProject.CalibrationDatasets[I].GasMfc1));
      CalObj.AddPair('gas_mfc4', AdsGasRoleToStr(AProject.CalibrationDatasets[I].GasMfc4));
      CalObj.AddPair('lift_z_mm_override', SafeJsonNum(AProject.CalibrationDatasets[I].LiftZMmOverride));
      CalObj.AddPair('pressure_Ar_mTorr_override', SafeJsonNum(AProject.CalibrationDatasets[I].PressureArMTorrOverride));
      CalObj.AddPair('discharge_power_W_override', SafeJsonNum(AProject.CalibrationDatasets[I].DischargePowerWOverride));
      CalObj.AddPair('ion_current_A_override', SafeJsonNum(AProject.CalibrationDatasets[I].IonCurrentAOverride));
      CalObj.AddPair('deposition_time_sec_override', SafeJsonNum(AProject.CalibrationDatasets[I].DepositionTimeSecOverride));
      CalObj.AddPair('has_bias_V_override', TJSONBool.Create(AProject.CalibrationDatasets[I].HasBiasVOverride));
      CalObj.AddPair('bias_V_override', SafeJsonNum(AProject.CalibrationDatasets[I].BiasVOverride));
      CalArr.AddElement(CalObj);
    end;
    Result.AddPair('calibration_datasets', CalArr);

    BoundsArr := TJSONArray.Create;
    for I := 0 to High(AProject.FitBounds) do
    begin
      BoundObj := TJSONObject.Create;
      BoundObj.AddPair('param', FitParamIdToStr(AProject.FitBounds[I].Param));
      BoundObj.AddPair('source_index', TJSONNumber.Create(AProject.FitBounds[I].SourceIndex));
      BoundObj.AddPair('enabled', TJSONBool.Create(AProject.FitBounds[I].Enabled));
      BoundObj.AddPair('min', SafeJsonNum(AProject.FitBounds[I].MinVal));
      BoundObj.AddPair('max', SafeJsonNum(AProject.FitBounds[I].MaxVal));
      BoundObj.AddPair('init', SafeJsonNum(AProject.FitBounds[I].InitVal));
      BoundObj.AddPair('log_scale', TJSONBool.Create(AProject.FitBounds[I].LogScale));
      BoundsArr.AddElement(BoundObj);
    end;
    Result.AddPair('fit_bounds', BoundsArr);

    LfpsoObj := TJSONObject.Create;
    LfpsoObj.AddPair('population', TJSONNumber.Create(AProject.Lfpso.Population));
    LfpsoObj.AddPair('max_iterations', TJSONNumber.Create(AProject.Lfpso.MaxIterations));
    LfpsoObj.AddPair('tolerance', SafeJsonNum(AProject.Lfpso.Tolerance));
    LfpsoObj.AddPair('fit_particles', TJSONNumber.Create(AProject.Lfpso.FitParticles));
    LfpsoObj.AddPair('rel_sigma', SafeJsonNum(AProject.Lfpso.RelSigma));
    LfpsoObj.AddPair('use_constriction', TJSONBool.Create(AProject.Lfpso.UseConstriction));
    LfpsoObj.AddPair('shake', TJSONBool.Create(AProject.Lfpso.Shake));
    Result.AddPair('lfpso', LfpsoObj);

    if Length(AProject.Masks) > 0 then
    begin
      BoundsArr := TJSONArray.Create;
      for I := 0 to High(AProject.Masks) do
        BoundsArr.AddElement(MaskSpecToJson(AProject.Masks[I]));
      Result.AddPair('masks', BoundsArr);
      Result.AddPair('mask_design', MaskDesignToJson(AProject.MaskDesign));
    end;
  except
    Result.Free;
    raise;
  end;
end;

procedure SaveProjectToFile(const AProject: TPvdProject; const AFilePath: string);
var
  Root: TJSONObject;
  ParentDir, TmpPath, JsonText: string;
  Utf8NoBom: TUTF8Encoding;
begin
  Root := ProjectToJsonObject(AProject);
  try
    JsonText := Root.Format(2) + sLineBreak;
    ParentDir := TPath.GetDirectoryName(AFilePath);
    if (ParentDir <> '') and (not TDirectory.Exists(ParentDir)) then
      TDirectory.CreateDirectory(ParentDir);

    TmpPath := AFilePath + '.' + IntToHex(TGUID.NewGuid.D1, 8) + '.tmp';
    Utf8NoBom := TUTF8Encoding.Create(False);
    try
      try
        TFile.WriteAllText(TmpPath, JsonText, Utf8NoBom);
        if not MoveFileExW(PChar(TmpPath), PChar(AFilePath),
          MOVEFILE_REPLACE_EXISTING or MOVEFILE_WRITE_THROUGH) then
          RaiseLastOSError;
      except
        if TFile.Exists(TmpPath) then
          TFile.Delete(TmpPath);
        raise;
      end;
    finally
      Utf8NoBom.Free;
    end;
  finally
    Root.Free;
  end;
end;

function LoadProjectFromJsonObject(const ARoot: TJSONObject): TPvdProject;
var
  EnumStr: string;
  ChamberObj, GasObj, ReactiveObj, SubObj, PlasmaObj, TrajObj, SimObj, LfpsoObj: TJSONObject;
  SrcObj, PoseObj, ProbeObj, CalObj, BoundObj: TJSONObject;
  SourcesArr, ProbesArr, CalArr, BoundsArr: TJSONArray;
  I: Integer;
begin
  if ARoot = nil then
    raise EArgumentException.Create('Project JSON root must not be nil');

  Result := Default(TPvdProject);
  Result.Lfpso := DefaultLfpsoOptions;
  Result.SchemaVersion := ReadJsonInt(ARoot, 'schema_version', PVDX_SCHEMA_VERSION);
  Result.Name := ReadJsonString(ARoot, 'name', '');
  Result.SourceMode := StrToSourceMode(ReadJsonString(ARoot, 'source_mode', 'sequential'));

  SubObj := ARoot.GetValue<TJSONObject>('substrate', nil);
  if SubObj <> nil then
  begin
    Result.Substrate.WidthXMm := ReadJsonDouble(SubObj, 'width_x_mm', 0.0);
    Result.Substrate.WidthYMm := ReadJsonDouble(SubObj, 'width_y_mm', 0.0);
    Result.Substrate.HolderAreaMm2 := ReadJsonDouble(SubObj, 'A_holder_mm2', 0.0);
    Result.Substrate.Motion := StrToSubstrateMotion(ReadJsonString(SubObj, 'motion', 'static'));
    Result.Substrate.IsInsulating := ReadJsonBool(SubObj, 'is_insulating', False);
    Result.Substrate.ThicknessMm := ReadJsonDouble(SubObj, 'thickness_mm', 0.0);
    Result.Substrate.EpsilonR := ReadJsonDouble(SubObj, 'epsilon_r', 1.0);
    Result.Substrate.BiasMode := StrToBiasMode(ReadJsonString(SubObj, 'bias_mode', 'floating'));
    Result.Substrate.BiasV := ReadJsonDouble(SubObj, 'bias_V', 0.0);
    Result.Substrate.BiasOffV := ReadJsonDouble(SubObj, 'bias_V_off', 0.0);
    Result.Substrate.BiasFreqKHz := ReadJsonDouble(SubObj, 'bias_freq_kHz', 0.0);
    Result.Substrate.BiasDuty := ReadJsonDouble(SubObj, 'bias_duty', 0.5);
    Result.Substrate.IncludeResputtering := ReadJsonBool(SubObj, 'include_resputtering', True);
    Result.Substrate.IncludeIonBiasResputtering := ReadJsonBool(SubObj, 'include_ion_bias_resputtering', False);
    Result.Substrate.AllowSubstrateEtching := ReadJsonBool(SubObj, 'allow_substrate_etching', False);
    Result.Substrate.SubstrateMaterialSymbol := Trim(ReadJsonString(SubObj, 'substrate_material_symbol', 'Si'));
    if Result.Substrate.SubstrateMaterialSymbol = '' then
      Result.Substrate.SubstrateMaterialSymbol := 'Si';
  end;

  ChamberObj := ARoot.GetValue<TJSONObject>('chamber', nil);
  if ChamberObj <> nil then
  begin
    Result.Chamber.ChamberRadiusMm := ReadJsonDouble(ChamberObj, 'chamber_radius_mm', 0.0);
    Result.Chamber.ChamberHeightMm := ReadJsonDouble(ChamberObj, 'chamber_height_mm', 0.0);
    Result.Chamber.WallAreaMm2 := ReadJsonDouble(ChamberObj, 'A_wall_mm2', 0.0);
    Result.Chamber.ChimneyEnabled := ReadJsonBool(ChamberObj, 'chimney_enabled', False);
    Result.Chamber.ChimneyRadiusMm := ReadJsonDouble(ChamberObj, 'chimney_radius_mm', 0.0);
    Result.Chamber.ChimneyHeightMm := ReadJsonDouble(ChamberObj, 'chimney_height_mm', 0.0);
    Result.Chamber.ShutterOpen := ReadJsonBool(ChamberObj, 'shutter_open', True);
    Result.Chamber.ShutterZMm := ReadJsonDouble(ChamberObj, 'shutter_z_mm', 0.0);
    Result.Chamber.ShutterModel := StrToShutterModel(ReadJsonString(ChamberObj, 'shutter_model', 'standard'));
    Result.Chamber.ShutterDiskRadiusMm := ReadJsonDouble(ChamberObj, 'shutter_disk_radius_mm', 0.0);
    Result.Chamber.ShutterApertureRadiusMm := ReadJsonDouble(ChamberObj, 'shutter_aperture_radius_mm', 0.0);
    Result.Chamber.ShutterAngleDeg := ReadJsonDouble(ChamberObj, 'shutter_angle_deg', 0.0);
    Result.Chamber.ShutterMotion := StrToShutterMotion(ReadJsonString(ChamberObj, 'shutter_motion', 'fixed'));
    Result.Chamber.CarouselEnabled := ReadJsonBool(ChamberObj, 'carousel_enabled', False);
    Result.Chamber.CarouselOrbitRadiusMm := ReadJsonDouble(ChamberObj, 'carousel_orbit_radius_mm', 0.0);
    Result.Chamber.HolderAngleDeg := ReadJsonDouble(ChamberObj, 'holder_angle_deg', 0.0);
    Result.Chamber.HolderMotion := StrToCarouselMotion(ReadJsonString(ChamberObj, 'holder_motion', 'fixed'));
    Result.Chamber.SubstrateWidthXMm := ReadJsonDouble(ChamberObj, 'substrate_width_x_mm',
      Result.Substrate.WidthXMm);
    Result.Chamber.SubstrateWidthYMm := ReadJsonDouble(ChamberObj, 'substrate_width_y_mm',
      Result.Substrate.WidthYMm);
    Result.Chamber.HolderAreaMm2 := ReadJsonDouble(ChamberObj, 'A_holder_mm2',
      Result.Substrate.HolderAreaMm2);
    Result.Chamber.BladeEnabled := ReadJsonBool(ChamberObj, 'blade_enabled', False);
    Result.Chamber.BladeGapZMm := ReadJsonDouble(ChamberObj, 'blade_gap_z_mm', 0.0);
    Result.Chamber.BladeEdgeXMm := ReadJsonDouble(ChamberObj, 'blade_edge_x_mm', 0.0);
  end;

  if Result.Substrate.WidthXMm <= 0.0 then
    Result.Substrate.WidthXMm := Result.Chamber.SubstrateWidthXMm;
  if Result.Substrate.WidthYMm <= 0.0 then
    Result.Substrate.WidthYMm := Result.Chamber.SubstrateWidthYMm;
  if Result.Substrate.HolderAreaMm2 <= 0.0 then
    Result.Substrate.HolderAreaMm2 := Result.Chamber.HolderAreaMm2;

  SourcesArr := ARoot.GetValue<TJSONArray>('sources', nil);
  if SourcesArr <> nil then
  begin
    SetLength(Result.Sources, SourcesArr.Count);
    for I := 0 to SourcesArr.Count - 1 do
    begin
      if not (SourcesArr.Items[I] is TJSONObject) then
        Continue;
      SrcObj := SourcesArr.Items[I] as TJSONObject;
      Result.Sources[I].Name := ReadJsonString(SrcObj, 'name', '');
      Result.Sources[I].Kind := StrToSourceKind(ReadJsonString(SrcObj, 'kind', 'magnetron'));
      Result.Sources[I].MaterialSymbol := ReadJsonString(SrcObj, 'material_symbol', '');
      Result.Sources[I].Pose.Kind := Result.Sources[I].Kind;
      PoseObj := SrcObj.GetValue<TJSONObject>('pose', nil);
      if PoseObj <> nil then
      begin
        Result.Sources[I].Pose.CenterXMm := ReadJsonDouble(PoseObj, 'center_x_mm', 0.0);
        Result.Sources[I].Pose.CenterYMm := ReadJsonDouble(PoseObj, 'center_y_mm', 0.0);
        Result.Sources[I].Pose.LiftZMm := ReadJsonDouble(PoseObj, 'lift_z_mm', 0.0);
        Result.Sources[I].Pose.TiltThetaRad := ReadJsonDouble(PoseObj, 'tilt_theta_rad', 0.0);
        Result.Sources[I].Pose.TiltPhiRad := ReadJsonDouble(PoseObj, 'tilt_phi_rad', 0.0);
        Result.Sources[I].Pose.TargetRadiusMm := ReadJsonDouble(PoseObj, 'target_radius_mm', 0.0);
        Result.Sources[I].Pose.HasChimneyOverride := ReadJsonBool(PoseObj, 'has_chimney_override', False);
        Result.Sources[I].Pose.ChimneyEnabled := ReadJsonBool(PoseObj, 'chimney_enabled', False);
        Result.Sources[I].Pose.ChimneyRadiusMm := ReadJsonDouble(PoseObj, 'chimney_radius_mm', 0.0);
        Result.Sources[I].Pose.ChimneyHeightMm := ReadJsonDouble(PoseObj, 'chimney_height_mm', 0.0);
        Result.Sources[I].Pose.ChimneyBottomZMm := ReadJsonDouble(PoseObj, 'chimney_bottom_z_mm', 0.0);
      end;
      Result.Sources[I].UseImportedBField := ReadJsonBool(SrcObj, 'use_imported_b_field', False);
      Result.Sources[I].BFieldCsvPath := ReadJsonString(SrcObj, 'b_field_csv_path', '');
      Result.Sources[I].RacetrackR0Mm := ReadJsonDouble(SrcObj, 'racetrack_r0_mm', 0.0);
      Result.Sources[I].RacetrackSigmaRMm := ReadJsonDouble(SrcObj, 'racetrack_sigma_r_mm', 0.0);
      Result.Sources[I].IonCurrentA := ReadJsonDouble(SrcObj, 'ion_current_A', 0.0);
      Result.Sources[I].DischargePowerW := ReadJsonDouble(SrcObj, 'discharge_power_W', 0.0);
      Result.Sources[I].NegIonYieldOverride := ReadJsonDouble(SrcObj, 'neg_ion_yield_override', -1.0);
    end;
  end;

  GasObj := ARoot.GetValue<TJSONObject>('gas', nil);
  if GasObj <> nil then
  begin
    Result.Gas.PressureArMTorr := ReadJsonDouble(GasObj, 'pressure_Ar_mTorr', 0.0);
    Result.Gas.PressureO2MTorr := ReadJsonDouble(GasObj, 'pressure_O2_mTorr', 0.0);
    Result.Gas.PressureN2MTorr := ReadJsonDouble(GasObj, 'pressure_N2_mTorr', 0.0);
    Result.Gas.FlowArSccm := ReadJsonDouble(GasObj, 'flow_Ar_sccm', 0.0);
    Result.Gas.FlowO2Sccm := ReadJsonDouble(GasObj, 'flow_O2_sccm', 0.0);
    Result.Gas.FlowN2Sccm := ReadJsonDouble(GasObj, 'flow_N2_sccm', 0.0);
    Result.Gas.PumpSpeedLps := ReadJsonDouble(GasObj, 'pump_speed_Lps', 0.0);
    Result.Gas.GasTempK := ReadJsonDouble(GasObj, 'gas_temp_K', 300.0);
    Result.Gas.RarefactionAlpha := ReadJsonDouble(GasObj, 'rarefaction_alpha', 0.0);
  end;

  ReactiveObj := ARoot.GetValue<TJSONObject>('reactive', nil);
  if ReactiveObj <> nil then
  begin
    Result.Reactive.Enabled := ReadJsonBool(ReactiveObj, 'enabled', False);
    Result.Reactive.InitThetaO := ReadJsonDouble(ReactiveObj, 'init_theta_O', 0.0);
    Result.Reactive.InitThetaN := ReadJsonDouble(ReactiveObj, 'init_theta_N', 0.0);
    Result.Reactive.OxideOverNitrideDisplacementRate :=
      ReadJsonDouble(ReactiveObj, 'oxide_over_nitride_displacement_rate', 1.0);
    Result.Reactive.AlphaTargetO2 := ReadJsonDouble(ReactiveObj, 'alpha_target_O2', -1.0);
    Result.Reactive.AlphaWallO2 := ReadJsonDouble(ReactiveObj, 'alpha_wall_O2', -1.0);
    Result.Reactive.AlphaTargetN2 := ReadJsonDouble(ReactiveObj, 'alpha_target_N2', -1.0);
    Result.Reactive.AlphaWallN2 := ReadJsonDouble(ReactiveObj, 'alpha_wall_N2', -1.0);
    Result.Reactive.YieldVoltageExp := ReadJsonDouble(ReactiveObj, 'yield_voltage_exp', 0.0);
  end;

  PlasmaObj := ARoot.GetValue<TJSONObject>('plasma', nil);
  if PlasmaObj <> nil then
  begin
    Result.Plasma.Vp0V := ReadJsonDouble(PlasmaObj, 'Vp0_V', 15.0);
    Result.Plasma.RfVpAmplitudeV := ReadJsonDouble(PlasmaObj, 'rf_Vp_amplitude_V', 0.0);
    Result.Plasma.ElectronTempEv := ReadJsonDouble(PlasmaObj, 'electron_temp_eV', 2.5);
    Result.Plasma.NiScale := ReadJsonDouble(PlasmaObj, 'ni_scale', 1.0e16);
    Result.Plasma.MetalIonFrac := ReadJsonDouble(PlasmaObj, 'metal_ion_frac', 0.0);
    Result.Plasma.DissocO2Frac := ReadJsonDouble(PlasmaObj, 'dissoc_O2_frac', 0.0);
    Result.Plasma.DissocN2Frac := ReadJsonDouble(PlasmaObj, 'dissoc_N2_frac', 0.0);
  end;

  ProbesArr := ARoot.GetValue<TJSONArray>('md_probes', nil);
  if ProbesArr <> nil then
  begin
    SetLength(Result.MdProbes, ProbesArr.Count);
    for I := 0 to ProbesArr.Count - 1 do
    begin
      if not (ProbesArr.Items[I] is TJSONObject) then
        Continue;
      ProbeObj := ProbesArr.Items[I] as TJSONObject;
      Result.MdProbes[I].Name := ReadJsonString(ProbeObj, 'name', '');
      Result.MdProbes[I].XMm := ReadJsonDouble(ProbeObj, 'x_mm', 0.0);
      Result.MdProbes[I].YMm := ReadJsonDouble(ProbeObj, 'y_mm', 0.0);
      Result.MdProbes[I].RadiusMm := ReadJsonDouble(ProbeObj, 'radius_mm', 1.0);
    end;
  end;

  TrajObj := ARoot.GetValue<TJSONObject>('blade_trajectory', nil);
  if TrajObj <> nil then
  begin
    Result.BladeTrajectory.TimesSec := ReadJsonDoubleArray(TrajObj, 'times_sec');
    Result.BladeTrajectory.BladePosXMm := ReadJsonDoubleArray(TrajObj, 'blade_pos_x_mm');
  end;

  TrajObj := ARoot.GetValue<TJSONObject>('shutter_trajectory', nil);
  if TrajObj <> nil then
  begin
    Result.ShutterTrajectory.TimesSec := ReadJsonDoubleArray(TrajObj, 'times_sec');
    Result.ShutterTrajectory.AnglesDeg := ReadJsonDoubleArray(TrajObj, 'angles_deg');
  end;

  TrajObj := ARoot.GetValue<TJSONObject>('holder_trajectory', nil);
  if TrajObj <> nil then
  begin
    Result.HolderTrajectory.TimesSec := ReadJsonDoubleArray(TrajObj, 'times_sec');
    Result.HolderTrajectory.AnglesDeg := ReadJsonDoubleArray(TrajObj, 'angles_deg');
  end;

  SimObj := ARoot.GetValue<TJSONObject>('simulation', nil);
  if SimObj <> nil then
  begin
    Result.Simulation.Potential := StrToPotentialModel(ReadJsonString(SimObj, 'potential', 'ZBL'));
    Result.Simulation.ChiMinDeg := ReadJsonDouble(SimObj, 'chi_min_deg', 0.5);
    Result.Simulation.GridNx := ReadJsonInt(SimObj, 'grid_nx', 40);
    Result.Simulation.GridNy := ReadJsonInt(SimObj, 'grid_ny', 40);
    Result.Simulation.NumParticles := ReadJsonInt64(SimObj, 'num_particles', 100000);
    Result.Simulation.DepositionTimeSec := ReadJsonDouble(SimObj, 'deposition_time_sec', 60.0);
    Result.Simulation.RecordBladePackets := ReadJsonBool(SimObj, 'record_blade_packets', False);
    Result.Simulation.UseTimeSlicedBlade := ReadJsonBool(SimObj, 'use_time_sliced_blade', False);
    Result.Simulation.SplitMolecularImpacts := ReadJsonBool(SimObj, 'split_molecular_impacts', True);
    Result.Simulation.Seed := ReadJsonUInt64(SimObj, 'seed', 42);
    Result.Simulation.NumThreads := ReadJsonInt(SimObj, 'num_threads', 0);
    Result.Simulation.UseGPU := ReadJsonBool(SimObj, 'use_gpu', True);
    Result.Simulation.StaticFilterMode := StrToStaticFilterMode(ReadJsonString(SimObj, 'static_filter_mode', 'both'));
  end;

  CalArr := ARoot.GetValue<TJSONArray>('calibration_datasets', nil);
  if CalArr <> nil then
  begin
    SetLength(Result.CalibrationDatasets, CalArr.Count);
    for I := 0 to CalArr.Count - 1 do
    begin
      if not (CalArr.Items[I] is TJSONObject) then
        Continue;
      CalObj := CalArr.Items[I] as TJSONObject;
      Result.CalibrationDatasets[I].Name := ReadJsonString(CalObj, 'name', '');
      EnumStr := ReadJsonString(CalObj, 'kind', 'profilm_profile');
      if not TryStrToCalDatasetKind(EnumStr, Result.CalibrationDatasets[I].Kind) then
        raise EArgumentException.CreateFmt(
          'Unknown calibration dataset kind "%s" at calibration_datasets[%d]', [EnumStr, I]);
      Result.CalibrationDatasets[I].Enabled := ReadJsonBool(CalObj, 'enabled', True);
      Result.CalibrationDatasets[I].Weight := ReadJsonDouble(CalObj, 'weight', 1.0);
      Result.CalibrationDatasets[I].FilePath := ReadJsonString(CalObj, 'file_path', '');
      Result.CalibrationDatasets[I].TelemetryLogPath := ReadJsonString(CalObj, 'telemetry_log_path', '');
      Result.CalibrationDatasets[I].RecipePath := ReadJsonString(CalObj, 'recipe_path', '');
      Result.CalibrationDatasets[I].PsuChannel := ReadJsonString(CalObj, 'psu_channel', '');
      Result.CalibrationDatasets[I].TargetLayerMaterial := ReadJsonString(CalObj, 'target_layer_material', '');
      EnumStr := ReadJsonString(CalObj, 'gas_mfc1', 'auto');
      if not TryStrToAdsGasRole(EnumStr, Result.CalibrationDatasets[I].GasMfc1) then
        raise EArgumentException.CreateFmt(
          'Unknown gas role "%s" at calibration_datasets[%d].gas_mfc1', [EnumStr, I]);
      EnumStr := ReadJsonString(CalObj, 'gas_mfc4', 'auto');
      if not TryStrToAdsGasRole(EnumStr, Result.CalibrationDatasets[I].GasMfc4) then
        raise EArgumentException.CreateFmt(
          'Unknown gas role "%s" at calibration_datasets[%d].gas_mfc4', [EnumStr, I]);
      Result.CalibrationDatasets[I].LiftZMmOverride := ReadJsonDouble(CalObj, 'lift_z_mm_override', 0.0);
      Result.CalibrationDatasets[I].PressureArMTorrOverride := ReadJsonDouble(CalObj, 'pressure_Ar_mTorr_override', 0.0);
      Result.CalibrationDatasets[I].DischargePowerWOverride := ReadJsonDouble(CalObj, 'discharge_power_W_override', 0.0);
      Result.CalibrationDatasets[I].IonCurrentAOverride := ReadJsonDouble(CalObj, 'ion_current_A_override', 0.0);
      Result.CalibrationDatasets[I].DepositionTimeSecOverride := ReadJsonDouble(CalObj, 'deposition_time_sec_override', 0.0);
      Result.CalibrationDatasets[I].HasBiasVOverride := ReadJsonBool(CalObj, 'has_bias_V_override', False);
      Result.CalibrationDatasets[I].BiasVOverride := ReadJsonDouble(CalObj, 'bias_V_override', 0.0);
    end;
  end;

  BoundsArr := ARoot.GetValue<TJSONArray>('fit_bounds', nil);
  if BoundsArr <> nil then
  begin
    SetLength(Result.FitBounds, BoundsArr.Count);
    for I := 0 to BoundsArr.Count - 1 do
    begin
      if not (BoundsArr.Items[I] is TJSONObject) then
        Continue;
      BoundObj := BoundsArr.Items[I] as TJSONObject;
      EnumStr := ReadJsonString(BoundObj, 'param', '');
      if not TryStrToFitParamId(EnumStr, Result.FitBounds[I].Param) then
        raise EArgumentException.CreateFmt(
          'Unknown fit parameter "%s" at fit_bounds[%d]', [EnumStr, I]);
      Result.FitBounds[I].SourceIndex := ReadJsonInt(BoundObj, 'source_index', 0);
      Result.FitBounds[I].Enabled := ReadJsonBool(BoundObj, 'enabled', True);
      Result.FitBounds[I].MinVal := ReadJsonDoubleAny(BoundObj, ['min', 'min_val'], 0.0);
      Result.FitBounds[I].MaxVal := ReadJsonDoubleAny(BoundObj, ['max', 'max_val'], 0.0);
      Result.FitBounds[I].InitVal := ReadJsonDoubleAny(BoundObj, ['init', 'init_val'], 0.0);
      Result.FitBounds[I].LogScale := ReadJsonBool(BoundObj, 'log_scale', False);
    end;
  end;

  LfpsoObj := ARoot.GetValue<TJSONObject>('lfpso', nil);
  if LfpsoObj <> nil then
  begin
    Result.Lfpso.Population := ReadJsonInt(LfpsoObj, 'population', Result.Lfpso.Population);
    Result.Lfpso.MaxIterations := ReadJsonInt(LfpsoObj, 'max_iterations', Result.Lfpso.MaxIterations);
    Result.Lfpso.Tolerance := ReadJsonDouble(LfpsoObj, 'tolerance', Result.Lfpso.Tolerance);
    Result.Lfpso.FitParticles := ReadJsonInt64(LfpsoObj, 'fit_particles', Result.Lfpso.FitParticles);
    Result.Lfpso.RelSigma := ReadJsonDouble(LfpsoObj, 'rel_sigma', Result.Lfpso.RelSigma);
    Result.Lfpso.UseConstriction := ReadJsonBool(LfpsoObj, 'use_constriction', Result.Lfpso.UseConstriction);
    Result.Lfpso.Shake := ReadJsonBool(LfpsoObj, 'shake', Result.Lfpso.Shake);
  end;

  BoundsArr := ARoot.GetValue<TJSONArray>('masks', nil);
  if BoundsArr <> nil then
  begin
    SetLength(Result.Masks, BoundsArr.Count);
    for I := 0 to BoundsArr.Count - 1 do
      Result.Masks[I] := LoadMaskSpecFromJson(BoundsArr.Items[I] as TJSONObject);
  end;
  Result.MaskDesign := LoadMaskDesignFromJson(ARoot.GetValue<TJSONObject>('mask_design', nil));
end;

function LoadProjectFromFile(const AFilePath: string): TPvdProject;
var
  Content: string;
  JsonVal: TJSONValue;
  FileSize: Int64;
begin
  if not TFile.Exists(AFilePath) then
    raise EFileNotFoundException.CreateFmt('Project file not found: %s', [AFilePath]);

  FileSize := TFile.GetSize(AFilePath);
  if FileSize > MAX_PROJECT_FILE_BYTES then
    raise EArgumentException.CreateFmt('Project file exceeds maximum allowed size (%d bytes): %s',
      [MAX_PROJECT_FILE_BYTES, AFilePath]);

  Content := TFile.ReadAllText(AFilePath, TEncoding.UTF8);
  JsonVal := TJSONObject.ParseJSONValue(Content);
  if (JsonVal = nil) or (not (JsonVal is TJSONObject)) then
  begin
    JsonVal.Free;
    raise EArgumentException.CreateFmt('Invalid JSON in project file: %s', [AFilePath]);
  end;

  try
    Result := LoadProjectFromJsonObject(JsonVal as TJSONObject);
  finally
    JsonVal.Free;
  end;
end;

function IsFiniteDouble(AValue: Double): Boolean; inline;
begin
  Result := (not IsNan(AValue)) and (not IsInfinite(AValue));
end;

procedure CheckFinite(AErrList: TList<string>; AValue: Double; const AFieldName: string);
begin
  if not IsFiniteDouble(AValue) then
    AErrList.Add(Format('%s must be finite', [AFieldName]));
end;

function ValidateProject(const AProject: TPvdProject; out AErrors: TArray<string>): Boolean;
var
  ErrList: TList<string>;
  I: Integer;
  ParamKey, SubSym: string;
  HasEnabledFitBounds: Boolean;
  MatLib: TMaterialLibrary;
  SubMat: TMaterialEntry;
begin
  ErrList := TList<string>.Create;
  try
    CheckFinite(ErrList, AProject.Chamber.ChamberRadiusMm, 'chamber.chamber_radius_mm');
    CheckFinite(ErrList, AProject.Chamber.ChamberHeightMm, 'chamber.chamber_height_mm');
    CheckFinite(ErrList, AProject.Chamber.WallAreaMm2, 'chamber.A_wall_mm2');
    CheckFinite(ErrList, AProject.Chamber.ChimneyRadiusMm, 'chamber.chimney_radius_mm');
    CheckFinite(ErrList, AProject.Chamber.ChimneyHeightMm, 'chamber.chimney_height_mm');
    CheckFinite(ErrList, AProject.Chamber.ShutterZMm, 'chamber.shutter_z_mm');
    CheckFinite(ErrList, AProject.Chamber.SubstrateWidthXMm, 'chamber.substrate_width_x_mm');
    CheckFinite(ErrList, AProject.Chamber.SubstrateWidthYMm, 'chamber.substrate_width_y_mm');
    CheckFinite(ErrList, AProject.Chamber.HolderAreaMm2, 'chamber.A_holder_mm2');
    CheckFinite(ErrList, AProject.Chamber.BladeGapZMm, 'chamber.blade_gap_z_mm');
    CheckFinite(ErrList, AProject.Chamber.BladeEdgeXMm, 'chamber.blade_edge_x_mm');

    CheckFinite(ErrList, AProject.Gas.PressureArMTorr, 'gas.pressure_Ar_mTorr');
    CheckFinite(ErrList, AProject.Gas.PressureO2MTorr, 'gas.pressure_O2_mTorr');
    CheckFinite(ErrList, AProject.Gas.PressureN2MTorr, 'gas.pressure_N2_mTorr');
    CheckFinite(ErrList, AProject.Gas.FlowArSccm, 'gas.flow_Ar_sccm');
    CheckFinite(ErrList, AProject.Gas.FlowO2Sccm, 'gas.flow_O2_sccm');
    CheckFinite(ErrList, AProject.Gas.FlowN2Sccm, 'gas.flow_N2_sccm');
    CheckFinite(ErrList, AProject.Gas.PumpSpeedLps, 'gas.pump_speed_Lps');
    CheckFinite(ErrList, AProject.Gas.GasTempK, 'gas.gas_temp_K');
    CheckFinite(ErrList, AProject.Gas.RarefactionAlpha, 'gas.rarefaction_alpha');

    CheckFinite(ErrList, AProject.Reactive.InitThetaO, 'reactive.init_theta_O');
    CheckFinite(ErrList, AProject.Reactive.InitThetaN, 'reactive.init_theta_N');
    CheckFinite(ErrList, AProject.Reactive.OxideOverNitrideDisplacementRate,
      'reactive.oxide_over_nitride_displacement_rate');
    CheckFinite(ErrList, AProject.Reactive.AlphaTargetO2, 'reactive.alpha_target_O2');
    CheckFinite(ErrList, AProject.Reactive.AlphaWallO2, 'reactive.alpha_wall_O2');
    CheckFinite(ErrList, AProject.Reactive.AlphaTargetN2, 'reactive.alpha_target_N2');
    CheckFinite(ErrList, AProject.Reactive.AlphaWallN2, 'reactive.alpha_wall_N2');
    CheckFinite(ErrList, AProject.Reactive.YieldVoltageExp, 'reactive.yield_voltage_exp');

    CheckFinite(ErrList, AProject.Substrate.WidthXMm, 'substrate.width_x_mm');
    CheckFinite(ErrList, AProject.Substrate.WidthYMm, 'substrate.width_y_mm');
    CheckFinite(ErrList, AProject.Substrate.HolderAreaMm2, 'substrate.A_holder_mm2');
    CheckFinite(ErrList, AProject.Substrate.ThicknessMm, 'substrate.thickness_mm');
    CheckFinite(ErrList, AProject.Substrate.EpsilonR, 'substrate.epsilon_r');
    CheckFinite(ErrList, AProject.Substrate.BiasV, 'substrate.bias_V');
    CheckFinite(ErrList, AProject.Substrate.BiasOffV, 'substrate.bias_V_off');
    CheckFinite(ErrList, AProject.Substrate.BiasFreqKHz, 'substrate.bias_freq_kHz');
    CheckFinite(ErrList, AProject.Substrate.BiasDuty, 'substrate.bias_duty');

    CheckFinite(ErrList, AProject.Plasma.Vp0V, 'plasma.Vp0_V');
    CheckFinite(ErrList, AProject.Plasma.RfVpAmplitudeV, 'plasma.rf_Vp_amplitude_V');
    if AProject.Plasma.RfVpAmplitudeV < 0.0 then
      ErrList.Add('plasma.rf_Vp_amplitude_V must be non-negative');
    CheckFinite(ErrList, AProject.Plasma.ElectronTempEv, 'plasma.electron_temp_eV');
    CheckFinite(ErrList, AProject.Plasma.NiScale, 'plasma.ni_scale');
    CheckFinite(ErrList, AProject.Plasma.MetalIonFrac, 'plasma.metal_ion_frac');
    CheckFinite(ErrList, AProject.Plasma.DissocO2Frac, 'plasma.dissoc_O2_frac');
    CheckFinite(ErrList, AProject.Plasma.DissocN2Frac, 'plasma.dissoc_N2_frac');

    CheckFinite(ErrList, AProject.Simulation.ChiMinDeg, 'simulation.chi_min_deg');
    CheckFinite(ErrList, AProject.Simulation.DepositionTimeSec, 'simulation.deposition_time_sec');

    if Length(AProject.Sources) = 0 then
      ErrList.Add('At least one deposition source is required');

    for I := 0 to High(AProject.Sources) do
    begin
      CheckFinite(ErrList, AProject.Sources[I].Pose.CenterXMm, Format('sources[%d].pose.center_x_mm', [I]));
      CheckFinite(ErrList, AProject.Sources[I].Pose.CenterYMm, Format('sources[%d].pose.center_y_mm', [I]));
      CheckFinite(ErrList, AProject.Sources[I].Pose.LiftZMm, Format('sources[%d].pose.lift_z_mm', [I]));
      CheckFinite(ErrList, AProject.Sources[I].Pose.TiltThetaRad, Format('sources[%d].pose.tilt_theta_rad', [I]));
      CheckFinite(ErrList, AProject.Sources[I].Pose.TiltPhiRad, Format('sources[%d].pose.tilt_phi_rad', [I]));
      CheckFinite(ErrList, AProject.Sources[I].Pose.TargetRadiusMm, Format('sources[%d].pose.target_radius_mm', [I]));
      CheckFinite(ErrList, AProject.Sources[I].RacetrackR0Mm, Format('sources[%d].racetrack_r0_mm', [I]));
      CheckFinite(ErrList, AProject.Sources[I].RacetrackSigmaRMm, Format('sources[%d].racetrack_sigma_r_mm', [I]));
      CheckFinite(ErrList, AProject.Sources[I].IonCurrentA, Format('sources[%d].ion_current_A', [I]));
      CheckFinite(ErrList, AProject.Sources[I].DischargePowerW, Format('sources[%d].discharge_power_W', [I]));
      CheckFinite(ErrList, AProject.Sources[I].NegIonYieldOverride, Format('sources[%d].neg_ion_yield_override', [I]));

      if (AProject.Sources[I].Kind = pskEvaporator) or
         (AProject.Sources[I].Pose.Kind = pskEvaporator) then
        ErrList.Add(Format('source_kind_not_implemented: source %d (%s) uses evaporator',
          [I, AProject.Sources[I].Name]));
      if AProject.Sources[I].Pose.TargetRadiusMm <= 0.0 then
        ErrList.Add(Format('Source %d target_radius_mm must be positive', [I]));
      if AProject.Sources[I].UseImportedBField then
      begin
        if Trim(AProject.Sources[I].BFieldCsvPath) = '' then
          ErrList.Add(Format('Source %d b_field_csv_path must not be empty when use_imported_b_field is true', [I]));
      end
      else
      begin
        if AProject.Sources[I].RacetrackSigmaRMm <= 0.0 then
          ErrList.Add(Format('Source %d racetrack_sigma_r_mm must be positive', [I]));
      end;
      if Trim(AProject.Sources[I].MaterialSymbol) = '' then
        ErrList.Add(Format('Source %d material_symbol must not be empty', [I]));
    end;

    for I := 0 to High(AProject.MdProbes) do
    begin
      CheckFinite(ErrList, AProject.MdProbes[I].XMm, Format('md_probes[%d].x_mm', [I]));
      CheckFinite(ErrList, AProject.MdProbes[I].YMm, Format('md_probes[%d].y_mm', [I]));
      CheckFinite(ErrList, AProject.MdProbes[I].RadiusMm, Format('md_probes[%d].radius_mm', [I]));
      if AProject.MdProbes[I].RadiusMm <= 0.0 then
        ErrList.Add(Format('Probe %d radius_mm must be positive', [I]));
    end;

    for I := 0 to High(AProject.BladeTrajectory.TimesSec) do
      CheckFinite(ErrList, AProject.BladeTrajectory.TimesSec[I],
        Format('blade_trajectory.times_sec[%d]', [I]));
    for I := 0 to High(AProject.BladeTrajectory.BladePosXMm) do
      CheckFinite(ErrList, AProject.BladeTrajectory.BladePosXMm[I],
        Format('blade_trajectory.blade_pos_x_mm[%d]', [I]));

    if AProject.Chamber.BladeEnabled and
       ((Length(AProject.BladeTrajectory.TimesSec) > 0) or
        (Length(AProject.BladeTrajectory.BladePosXMm) > 0)) then
    begin
      if Length(AProject.BladeTrajectory.TimesSec) <> Length(AProject.BladeTrajectory.BladePosXMm) then
        ErrList.Add('blade_trajectory times_sec and blade_pos_x_mm must have equal lengths')
      else
      begin
        for I := 1 to High(AProject.BladeTrajectory.TimesSec) do
          if IsFiniteDouble(AProject.BladeTrajectory.TimesSec[I - 1]) and
             IsFiniteDouble(AProject.BladeTrajectory.TimesSec[I]) and
             (AProject.BladeTrajectory.TimesSec[I] < AProject.BladeTrajectory.TimesSec[I - 1]) then
          begin
            ErrList.Add('blade_trajectory times_sec must be non-decreasing');
            Break;
          end;
      end;
    end;

    if AProject.Chamber.BladeEnabled and (AProject.Substrate.Motion = smRotate) then
      ErrList.Add('LVF hardware interlock: linear blade cannot be enabled when substrate motion is rotate');
    if AProject.Chamber.BladeEnabled and AProject.Chamber.CarouselEnabled then
      ErrList.Add('Hardware interlock: linear blade cannot be enabled when carousel holder is enabled');
    if AProject.Chamber.CarouselEnabled then
    begin
      if AProject.Chamber.CarouselOrbitRadiusMm <= 0.0 then
        ErrList.Add('carousel_orbit_radius_mm must be positive when carousel_enabled is true');
    end;
    if AProject.Chamber.ShutterModel = shmRotaryAperture then
    begin
      if AProject.Chamber.ShutterDiskRadiusMm <= 0.0 then
        ErrList.Add('shutter_disk_radius_mm must be positive for rotary_aperture shutter');
      if AProject.Chamber.ShutterApertureRadiusMm <= 0.0 then
        ErrList.Add('shutter_aperture_radius_mm must be positive for rotary_aperture shutter');
    end;

    if AProject.Chamber.ChamberRadiusMm <= 0.0 then
      ErrList.Add('chamber_radius_mm must be positive');
    if AProject.Chamber.ChamberHeightMm <= 0.0 then
      ErrList.Add('chamber_height_mm must be positive');
    if AProject.Chamber.WallAreaMm2 <= 0.0 then
      ErrList.Add('A_wall_mm2 must be positive');
    if (AProject.Substrate.HolderAreaMm2 <= 0.0) or (AProject.Chamber.HolderAreaMm2 <= 0.0) then
      ErrList.Add('A_holder_mm2 must be positive');
    if (AProject.Substrate.WidthXMm <= 0.0) or (AProject.Substrate.WidthYMm <= 0.0) then
      ErrList.Add('Substrate dimensions must be positive');
    if AProject.Substrate.IsInsulating then
    begin
      if AProject.Substrate.ThicknessMm <= 0.0 then
        ErrList.Add('substrate.thickness_mm must be positive when is_insulating is true');
      if AProject.Substrate.EpsilonR <= 0.0 then
        ErrList.Add('substrate.epsilon_r must be positive when is_insulating is true');
    end;
    SubSym := Trim(AProject.Substrate.SubstrateMaterialSymbol);
    if (SubSym = '') and AProject.Substrate.AllowSubstrateEtching then
      ErrList.Add('substrate.substrate_material_symbol must not be empty when allow_substrate_etching is true')
    else if SubSym <> '' then
    begin
      MatLib := TMaterialLibrary.Create;
      try
        MatLib.LoadFromFile(ResolveDataFilePath('materials.json'));
        if (not MatLib.FindBySymbol(SubSym, SubMat)) or SubMat.IsGas then
          ErrList.Add(Format('substrate.substrate_material_symbol "%s" must be a solid material in materials.json', [SubSym]));
      finally
        MatLib.Free;
      end;
    end;
    if AProject.Simulation.GridNx <= 0 then
      ErrList.Add('grid_nx must be positive')
    else if AProject.Simulation.GridNx > MAX_PROJECT_GRID_DIM then
      ErrList.Add(Format('grid_nx exceeds maximum (%d)', [MAX_PROJECT_GRID_DIM]));
    if AProject.Simulation.GridNy <= 0 then
      ErrList.Add('grid_ny must be positive')
    else if AProject.Simulation.GridNy > MAX_PROJECT_GRID_DIM then
      ErrList.Add(Format('grid_ny exceeds maximum (%d)', [MAX_PROJECT_GRID_DIM]));
    if (AProject.Simulation.GridNx > 0) and (AProject.Simulation.GridNy > 0) and
       (Int64(AProject.Simulation.GridNx) * Int64(AProject.Simulation.GridNy) > MAX_PROJECT_GRID_CELLS) then
      ErrList.Add(Format('grid_nx * grid_ny exceeds maximum (%d)', [MAX_PROJECT_GRID_CELLS]));
    if AProject.Simulation.NumParticles <= 0 then
      ErrList.Add('num_particles must be positive');
    if (AProject.Simulation.ChiMinDeg <= 0.0) or (AProject.Simulation.ChiMinDeg >= 180.0) then
      ErrList.Add('chi_min_deg must be within (0, 180)');
    if AProject.Simulation.DepositionTimeSec < 0.0 then
      ErrList.Add('deposition_time_sec must be non-negative');
    if (AProject.Substrate.BiasDuty < 0.0) or (AProject.Substrate.BiasDuty > 1.0) then
      ErrList.Add('bias_duty must be within [0, 1]');
    if AProject.Gas.GasTempK <= 0.0 then
      ErrList.Add('gas_temp_K must be positive');

    CheckFinite(ErrList, AProject.Lfpso.Tolerance, 'lfpso.tolerance');
    CheckFinite(ErrList, AProject.Lfpso.RelSigma, 'lfpso.rel_sigma');
    HasEnabledFitBounds := False;
    for I := 0 to High(AProject.FitBounds) do
      if AProject.FitBounds[I].Enabled then
      begin
        HasEnabledFitBounds := True;
        Break;
      end;
    if (AProject.Lfpso.Population < 0) or
       (HasEnabledFitBounds and (AProject.Lfpso.Population <= 0)) then
      ErrList.Add('lfpso.population must be positive');
    if (AProject.Lfpso.MaxIterations < 0) or
       (HasEnabledFitBounds and (AProject.Lfpso.MaxIterations <= 0)) then
      ErrList.Add('lfpso.max_iterations must be positive');
    if (AProject.Lfpso.FitParticles < 0) or
       (HasEnabledFitBounds and (AProject.Lfpso.FitParticles <= 0)) then
      ErrList.Add('lfpso.fit_particles must be positive');
    if AProject.Lfpso.Tolerance < 0.0 then
      ErrList.Add('lfpso.tolerance must be non-negative');
    if AProject.Lfpso.RelSigma < 0.0 then
      ErrList.Add('lfpso.rel_sigma must be non-negative');

    for I := 0 to High(AProject.CalibrationDatasets) do
    begin
      CheckFinite(ErrList, AProject.CalibrationDatasets[I].Weight,
        Format('calibration_datasets[%d].weight', [I]));
      CheckFinite(ErrList, AProject.CalibrationDatasets[I].LiftZMmOverride,
        Format('calibration_datasets[%d].lift_z_mm_override', [I]));
      CheckFinite(ErrList, AProject.CalibrationDatasets[I].PressureArMTorrOverride,
        Format('calibration_datasets[%d].pressure_Ar_mTorr_override', [I]));
      CheckFinite(ErrList, AProject.CalibrationDatasets[I].DischargePowerWOverride,
        Format('calibration_datasets[%d].discharge_power_W_override', [I]));
      CheckFinite(ErrList, AProject.CalibrationDatasets[I].IonCurrentAOverride,
        Format('calibration_datasets[%d].ion_current_A_override', [I]));
      CheckFinite(ErrList, AProject.CalibrationDatasets[I].DepositionTimeSecOverride,
        Format('calibration_datasets[%d].deposition_time_sec_override', [I]));
      CheckFinite(ErrList, AProject.CalibrationDatasets[I].BiasVOverride,
        Format('calibration_datasets[%d].bias_V_override', [I]));
      if (AProject.CalibrationDatasets[I].Weight < 0.0) or
         (AProject.CalibrationDatasets[I].Enabled and (AProject.CalibrationDatasets[I].Weight <= 0.0)) then
        ErrList.Add(Format('calibration_datasets[%d].weight must be positive', [I]));
    end;

    for I := 0 to High(AProject.FitBounds) do
    begin
      ParamKey := FitParamIdToStr(AProject.FitBounds[I].Param);
      CheckFinite(ErrList, AProject.FitBounds[I].MinVal,
        Format('fit_bounds[%d].min (%s)', [I, ParamKey]));
      CheckFinite(ErrList, AProject.FitBounds[I].MaxVal,
        Format('fit_bounds[%d].max (%s)', [I, ParamKey]));
      CheckFinite(ErrList, AProject.FitBounds[I].InitVal,
        Format('fit_bounds[%d].init (%s)', [I, ParamKey]));
      if AProject.FitBounds[I].Enabled then
      begin
        if (Length(AProject.Sources) > 0) and
           ((AProject.FitBounds[I].SourceIndex < 0) or
            (AProject.FitBounds[I].SourceIndex >= Length(AProject.Sources))) then
          ErrList.Add(Format('fit_bounds[%d].source_index (%s) out of range [0..%d]',
            [I, ParamKey, High(AProject.Sources)]));
        if IsFiniteDouble(AProject.FitBounds[I].MinVal) and
           IsFiniteDouble(AProject.FitBounds[I].MaxVal) and
           (AProject.FitBounds[I].MinVal > AProject.FitBounds[I].MaxVal) then
          ErrList.Add(Format('fit_bounds[%d] (%s): inverted range min (%g) > max (%g)',
            [I, ParamKey, AProject.FitBounds[I].MinVal, AProject.FitBounds[I].MaxVal], TFormatSettings.Invariant));
        if AProject.FitBounds[I].LogScale then
        begin
          if IsFiniteDouble(AProject.FitBounds[I].MinVal) and (AProject.FitBounds[I].MinVal <= 0.0) then
            ErrList.Add(Format('fit_bounds[%d] (%s): log_scale requires min > 0', [I, ParamKey]));
          if IsFiniteDouble(AProject.FitBounds[I].MaxVal) and (AProject.FitBounds[I].MaxVal <= 0.0) then
            ErrList.Add(Format('fit_bounds[%d] (%s): log_scale requires max > 0', [I, ParamKey]));
        end;
      end;
    end;

    for I := 0 to High(AProject.Masks) do
    begin
      if not AProject.Masks[I].Enabled then
        Continue;
      if AProject.Masks[I].OuterRadiusMm <= 0.0 then
        ErrList.Add(Format('masks[%d].outer_radius_mm must be > 0', [I]));
      if AProject.Masks[I].NumStruts < 0 then
        ErrList.Add(Format('masks[%d].num_struts must be >= 0', [I]));
      if (AProject.Masks[I].Mount = mmStandaloneZ) and (AProject.Masks[I].ZMm <= 0.0) then
        ErrList.Add(Format('masks[%d].z_mm must be > 0 for standalone mask', [I]));
      if (AProject.Masks[I].Mount = mmSourceChimney) and (Length(AProject.Sources) > 0) and
         ((AProject.Masks[I].SourceIndex < 0) or (AProject.Masks[I].SourceIndex >= Length(AProject.Sources))) then
        ErrList.Add(Format('masks[%d].source_index out of range [0..%d]', [I, High(AProject.Sources)]));
      if (AProject.Masks[I].ShapeKind = mskGrid2D) and
         ((AProject.Masks[I].GridNu <= 0) or (AProject.Masks[I].GridNv <= 0) or
          (Length(AProject.Masks[I].GridOpen) < AProject.Masks[I].GridNu * AProject.Masks[I].GridNv)) then
        ErrList.Add(Format('masks[%d].grid_open size must match grid_nu * grid_nv', [I]));
    end;

    AErrors := ErrList.ToArray;
    Result := Length(AErrors) = 0;
  finally
    ErrList.Free;
  end;
end;

function ResolveDataDemosDir: string;
var
  ExeDir: string;
  Candidates: array[0..3] of string;
  I: Integer;
begin
  ExeDir := ExtractFilePath(ParamStr(0));
  Candidates[0] := TPath.Combine(ExeDir, 'data\demos');
  Candidates[1] := TPath.GetFullPath(TPath.Combine(ExeDir, '..\..\data\demos'));
  Candidates[2] := TPath.GetFullPath('..\..\data\demos');
  Candidates[3] := TPath.GetFullPath('data\demos');

  for I := Low(Candidates) to High(Candidates) do
    if TDirectory.Exists(Candidates[I]) then
      Exit(Candidates[I]);

  Result := Candidates[0];
end;

function GetUserProjectsDir: string;
var
  DocsDir: string;
begin
  DocsDir := Trim(TPath.GetDocumentsPath);
  if DocsDir = '' then
    Result := ''
  else
    Result := TPath.Combine(DocsDir, 'PVDCalc');
end;

function GetUserDemosDir: string;
var
  ProjDir: string;
begin
  ProjDir := GetUserProjectsDir;
  if ProjDir = '' then
    Result := ''
  else
    Result := TPath.Combine(ProjDir, 'Demos');
end;

function EnsureUserDemosSeeded(const AUserDemosDir: string): string;
const
  LEGACY_DEMO_PAIRS: array[0..1, 0..1] of string = (
    ('01_ads_c310_sio2_lvf.pvdx', '01_ads_sio2_lvf.pvdx'),
    ('06_ads_c310_real_6flange_carousel.pvdx', '06_ads_real_6flange_carousel.pvdx')
  );
var
  SourceDir, TargetDir, SrcFile, DestFile, LegacyFile, CurrentFile: string;
  SrcFiles: TArray<string>;
  I: Integer;
begin
  SourceDir := ResolveDataDemosDir;
  TargetDir := Trim(AUserDemosDir);
  if TargetDir = '' then
    TargetDir := GetUserDemosDir;
  if TargetDir = '' then
    Exit(SourceDir);

  try
    TDirectory.CreateDirectory(TargetDir);
    if TDirectory.Exists(SourceDir) then
    begin
      SrcFiles := TDirectory.GetFiles(SourceDir, '*.pvdx');
      for SrcFile in SrcFiles do
      begin
        DestFile := TPath.Combine(TargetDir, ExtractFileName(SrcFile));
        if not TFile.Exists(DestFile) then
          TFile.Copy(SrcFile, DestFile, False);
      end;
    end;
    for I := Low(LEGACY_DEMO_PAIRS) to High(LEGACY_DEMO_PAIRS) do
    begin
      LegacyFile := TPath.Combine(TargetDir, LEGACY_DEMO_PAIRS[I, 0]);
      CurrentFile := TPath.Combine(TargetDir, LEGACY_DEMO_PAIRS[I, 1]);
      if TFile.Exists(LegacyFile) and TFile.Exists(CurrentFile) then
        TFile.Delete(LegacyFile);
    end;
  except
    Exit(SourceDir);
  end;

  if TDirectory.Exists(TargetDir) then
    Result := TargetDir
  else
    Result := SourceDir;
end;

function ListDemoProjects(const ADemosDir: string): TArray<TDemoProjectEntry>;
var
  Files: TArray<string>;
  I: Integer;
  FilePath, DisplayName: string;
  JsonVal: TJSONValue;
begin
  Result := nil;
  if (Trim(ADemosDir) = '') or (not TDirectory.Exists(ADemosDir)) then
    Exit;

  Files := TDirectory.GetFiles(ADemosDir, '*.pvdx');
  if Length(Files) = 0 then
    Exit;

  TArray.Sort<string>(Files, TComparer<string>.Construct(
    function(const L, R: string): Integer
    begin
      Result := CompareText(ExtractFileName(L), ExtractFileName(R));
    end));

  SetLength(Result, Length(Files));
  for I := 0 to High(Files) do
  begin
    FilePath := Files[I];
    DisplayName := '';
    try
      JsonVal := TJSONObject.ParseJSONValue(TFile.ReadAllText(FilePath, TEncoding.UTF8));
      try
        if JsonVal is TJSONObject then
          TJSONObject(JsonVal).TryGetValue<string>('name', DisplayName);
      finally
        JsonVal.Free;
      end;
    except
      DisplayName := '';
    end;
    DisplayName := Trim(DisplayName);
    if DisplayName = '' then
      DisplayName := TPath.GetFileNameWithoutExtension(FilePath);

    Result[I].DisplayName := DisplayName;
    Result[I].FileName := ExtractFileName(FilePath);
    Result[I].FilePath := FilePath;
  end;
end;

end.
