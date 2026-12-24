unit PVDCalc.TransportMC;

interface

uses
  System.SysUtils, System.Classes, System.Math, System.Diagnostics, System.SyncObjs,
  PVDCalc.Types, PVDCalc.Mask, PVDCalc.Materials, PVDCalc.BergReactive,
  PVDCalc.TargetBCA, PVDCalc.ScatteringZBL, PVDCalc.Geometry;

type
  TTransportProgressProc = reference to procedure(APercent: Integer; const AStage: string);

  TSourceConfig = record
    Pose: TSourcePose;
    Material: TMaterialEntry;
    Racetrack: TRacetrackProfile;
    IonCurrentA: Double;
    BergState: TBergState;
    NegIonYieldOverride: Double;
  end;

  TMdProbeSpec = record
    Name: string;
    XMm: Double;
    YMm: Double;
    RadiusMm: Double;
  end;

  TBladePlanePacket = record
    Xb, Yb, Vx, Vy, Vz, EnergyEv: Single;
    SpeciesIdx: Byte;
    Weight: Single;
  end;

  TTransportConfig = record
    Geometry: TChamberGeometry;
    SourceMode: TSourceMode;
    Sources: TArray<TSourceConfig>;
    SubstrateMotion: TSubstrateMotion;
    StaticFilterMode: TStaticFilterMode;
    PressureArPa: Double;
    PressureO2Pa: Double;
    PressureN2Pa: Double;
    GasTempK: Double;
    RarefactionAlpha: Double;
    Potential: TPotentialModel;
    ChiMinDeg: Double;
    GridNx: Integer;
    GridNy: Integer;
    NumParticles: Int64;
    DepositionTimeSec: Double;
    IncludeResputtering: Boolean;
    AllowSubstrateEtching: Boolean;
    SubstrateZ: Integer;
    SubstrateMassAmu: Double;
    SubstrateUsEv: Double;
    SubstrateAtomVolA3: Double;
    RecordBladePackets: Boolean;
    RecordMaskPackets: Boolean;
    MaxMaskPackets: Integer;
    UseTimeSlicedBlade: Boolean;
    BladeTrajectory: TBladeTrajectory;
    ShutterTrajectory: TAngleTrajectory;
    HolderTrajectory: TAngleTrajectory;
    MdProbes: TArray<TMdProbeSpec>;
    Seed: UInt64;
    NumThreads: Integer;
    OnProgress: TTransportProgressProc;
    CancelFlag: PInteger;
  end;

  TTransportResult = record
    GridNx: Integer;
    GridNy: Integer;
    SpeciesNames: TArray<string>;
    SpeciesKinds: TArray<TSpeciesKind>;
    SpeciesMassesAmu: TArray<Double>;
    SpeciesChargeSigns: TArray<ShortInt>;
    SourceNames: TArray<string>;
    SourceThicknessAngstrom: TArray<TArray<Double>>;
    ThicknessAngstrom: TArray<Double>;
    FluxBySpecies: TArray<TArray<Double>>;
    MeanEnergyEv: TArray<Double>;
    MeanPolarRad: TArray<Double>;
    DepEnergyPerAtomEv: TArray<Double>;
    PeeningMomentumPStar: TArray<Double>;
    SubstrateThetaO: TArray<Double>;
    SubstrateThetaN: TArray<Double>;
    Probe3DEad: TArray<TProbeEad3D>;
    BladePackets: TArray<TBladePlanePacket>;
    MaskPackets: TArray<TMaskHitPacket>;
    MaskCrossingOverflowCount: Int64;
    MaskPacketTotalDepositHits: Int64;
    GasTempProfileK: TArray<Double>;
    TotalGasCollisions: Int64;
    TotalSubstrateHits: Int64;
    TruncatedParticles: Int64;
    TruncatedParticleFraction: Double;
    McRelStdErrPct: Double;
    ElapsedMs: Double;
  end;

function ComputeYamamuraResputterYield(AZ1: Integer; AM1: Double;
  AZ2: Integer; AM2, AUsEv, AEnergyEv, APolarRad: Double): Double;

function RunTransportMC(const AConfig: TTransportConfig): TTransportResult;

function EvaluateBladeTrajectoryFast(const APackets: TArray<TBladePlanePacket>;
  const ATraj: TBladeTrajectory; ABladeGapZMm: Double;
  AGridNx, AGridNy: Integer; AWidthXMm, AWidthYMm: Double): TArray<Double>;

procedure AzimuthallyAverageGrid(var AGrid: TArray<Double>; ANx, ANy: Integer;
  AWidthXMm, AWidthYMm: Double; ATotalHits: Double = 0.0);

function IsAxisymmetricStaticBatch(const AGeometry: TChamberGeometry;
  const APoses: TArray<TSourcePose>): Boolean;

procedure SmoothStaticGridAdaptive(var AGrid: TArray<Double>; ANx, ANy: Integer;
  AHitsPerCell: Double; ATargetCellHits: Double = 80.0);

implementation

uses
  System.Generics.Collections;

const
  NUM_GAS = 3;
  NUM_Z_SLICES = 32;
  PROBE_E_BINS = 64;
  PROBE_THETA_BINS = 32;
  PROBE_PHI_BINS = 36;
  PROBE_TOTAL_BINS = PROBE_E_BINS * PROBE_THETA_BINS * PROBE_PHI_BINS;
  PROBE_E_MIN_EV = 0.01;
  PROBE_E_MAX_EV = 1000.0;

  AVOGADRO = 6.02214076e23;
  MASS_O_AMU = 15.999;
  MASS_N_AMU = 14.007;
  MASS_O2_AMU = 31.998;
  MASS_N2_AMU = 28.014;
  MASS_CN_AMU = 26.018;
  Z_O = 8;
  Z_N = 7;
  Z_AR = 18;
  Z_CN = 7;

  MAX_COLLISIONS_PER_PARTICLE = 10000;
  MAX_STEPS_PER_PARTICLE = 100000;
  PASS1_MAX_PARTICLES = 100000;
  PARTICLE_BLOCK_SIZE = 512;

type
  TSpeciesInfo = record
    Name: string;
    Kind: TSpeciesKind;
    AtomicNumberZ: Integer;
    MassAmu: Double;
    ChargeSign: ShortInt;
    IsDepositingMetal: Boolean;
    IsReactiveO: Boolean;
    IsReactiveN: Boolean;
    StripKind: Byte;
    StrippedSpeciesIdx: Integer;
    LutGroupIdx: Integer;
  end;

  TLutGroup = record
    AtomicNumberZ: Integer;
    MassAmu: Double;
    Luts: array[0..NUM_GAS - 1] of TScatteringPairLUT;
    MuAmu: array[0..NUM_GAS - 1] of Double;
    SigmaMaxMm2: array[0..NUM_GAS - 1] of Double;
  end;

  TSourceChannel = record
    SpeciesIdx: Integer;
    Kind: TSpeciesKind;
    SpeciesName: string;
    RatePerS: Double;
    CumProb: Double;
    IsDepositingMetal: Boolean;
    AtomVolAngstromMm2: Double;
  end;

  TPreparedSource = record
    BatchIdx: Integer;
    GlobalSrcIdx: Integer;
    Config: TSourceConfig;
    Rates: TTargetEmissionRates;
    Channels: TArray<TSourceChannel>;
    TotalRatePerS: Double;
    VmMetalCm3Mol: Double;
    VmOxideCm3Mol: Double;
    VmNitrideCm3Mol: Double;
    StoichRatioO: Double;
    StoichRatioN: Double;
    AlphaWallO: Double;
    AlphaWallN: Double;
    FilmZ: Integer;
    FilmMassAmu: Double;
    FilmUsEv: Double;
    CompoundMetalFrac: Double;
  end;

  TProbeEdges = record
    LogEMin: Double;
    InvLogERange: Double;
    EnergyEdgesEv: TArray<Double>;
    PolarEdgesRad: TArray<Double>;
    AzimuthEdgesRad: TArray<Double>;
  end;

  TTransportShared = record
    Geometry: TChamberGeometry;
    GridNx: Integer;
    GridNy: Integer;
    NumCells: Integer;
    HalfWx: Double;
    HalfWy: Double;
    InvDx: Double;
    InvDy: Double;
    CellAreaMm2: Double;
    DepositionTimeSec: Double;
    SubstrateMotion: TSubstrateMotion;
    StaticFilterMode: TStaticFilterMode;
    IncludeResputtering: Boolean;
    RecordBladePackets: Boolean;
    RecordMaskPackets: Boolean;
    MaxMaskPacketsPerSrc: Integer;
    UseTimeSlicedBlade: Boolean;
    BladeTrajectory: TBladeTrajectory;
    ShutterTrajectory: TAngleTrajectory;
    HolderTrajectory: TAngleTrajectory;
    HasShutterTraj: Boolean;
    HasHolderTraj: Boolean;
    AllSourcePoses: TArray<TSourcePose>;
    TrajHasSpan: Boolean;
    TrajT0: Double;
    TrajDt: Double;
    BladeMarginX: Double;
    BladeMarginY: Double;
    HasGas: Boolean;
    GasTempK: Double;
    GasMixture: TMultiGasMixture;
    GasActive: array[0..NUM_GAS - 1] of Boolean;
    GasNMaxMm3: array[0..NUM_GAS - 1] of Double;
    GasSigmaVAtT0: array[0..NUM_GAS - 1] of Double;
    GasSigmaVBase: array[0..NUM_GAS - 1] of Double;
    TotalNMaxMm3: Double;
    ZRefMm: Double;
    InvDzSlice: Double;
    GasTempSlices: array[0..NUM_Z_SLICES - 1] of Double;
    Species: TArray<TSpeciesInfo>;
    LutGroups: TArray<TLutGroup>;
    BatchSources: TArray<TPreparedSource>;
    FilmZRef: Integer;
    FilmMassRef: Double;
    FilmUsRef: Double;
    MdProbes: TArray<TMdProbeSpec>;
    ProbeEdges: TProbeEdges;
    IsPass1: Boolean;
    CompletedParticles: PInt64;
    CancelFlag: PInteger;
    AbortFlag: PInteger;
    DirectProgress: TTransportProgressProc;
    DirectStartPct: Integer;
    DirectEndPct: Integer;
    DirectTotalParticles: Int64;
    DirectStage: string;
  end;
  PTransportShared = ^TTransportShared;

  TWorkerTally = record
    FluxBySpecies: TArray<TArray<Double>>;
    SourceMetalFlux: TArray<TArray<Double>>;
    ResputterFlux: TArray<Double>;
    SumFluxAll: TArray<Double>;
    SumEnergyFlux: TArray<Double>;
    SumPolarFlux: TArray<Double>;
    SumMomentumFlux: TArray<Double>;
    EnergyLossSlices: array[0..NUM_Z_SLICES - 1] of Double;
    ProbeFlux: TArray<TArray<Double>>;
    ProbeEnergyFlux: TArray<TArray<Double>>;
    ProbePolarFlux: TArray<TArray<Double>>;
    ProbeCounts: TArray<TArray<TArray<Double>>>;
    BladePackets: TArray<TBladePlanePacket>;
    BladePacketCount: Integer;
    MaskPackets: TArray<TMaskHitPacket>;
    MaskPacketCount: Integer;
    MaskCrossingOverflow: Int64;
    MaskDepositHits: Int64;
    TotalCollisions: Int64;
    SubstrateHits: Int64;
    TruncatedParticles: Int64;
  end;
  PWorkerTally = ^TWorkerTally;

  TTransportWorker = class(TThread)
  private
    FShared: PTransportShared;
    FTally: PWorkerTally;
    FStartParticle: Int64;
    FParticlesPerSource: Int64;
    FTotalParticlesPerSource: Int64;
    FWeightScale: Double;
    FBaseSeed: UInt64;
    FDoneFlag: Integer;
  protected
    procedure Execute; override;
  public
    constructor Create(AShared: PTransportShared; ATally: PWorkerTally;
      AStartParticle, AParticlesPerSource, ATotalParticlesPerSource: Int64;
      AWeightScale: Double; ABaseSeed: UInt64);
    property DoneFlag: Integer read FDoneFlag;
  end;

function CloneMaterialForThread(const ASrc: TMaterialEntry): TMaterialEntry;
var
  I: Integer;
begin
  Result := ASrc;
  UniqueString(Result.Symbol);
  UniqueString(Result.Oxide.Formula);
  UniqueString(Result.Oxide.NegIonSpecies);
  UniqueString(Result.Nitride.Formula);
  UniqueString(Result.Nitride.NegIonSpecies);
  if Length(ASrc.Components) > 0 then
  begin
    SetLength(Result.Components, Length(ASrc.Components));
    for I := 0 to High(ASrc.Components) do
    begin
      Result.Components[I] := ASrc.Components[I];
      UniqueString(Result.Components[I].Symbol);
    end;
  end;
end;

function CloneRatesForThread(const ASrc: TTargetEmissionRates): TTargetEmissionRates;
var
  I: Integer;
begin
  Result := ASrc;
  UniqueString(Result.NegIonSpecies);
  UniqueString(Result.SecondaryNegIonSpecies);
  if Length(ASrc.SputteredRatesPerS) > 0 then
  begin
    SetLength(Result.SputteredRatesPerS, Length(ASrc.SputteredRatesPerS));
    for I := 0 to High(ASrc.SputteredRatesPerS) do
    begin
      Result.SputteredRatesPerS[I] := ASrc.SputteredRatesPerS[I];
      UniqueString(Result.SputteredRatesPerS[I].SpeciesName);
    end;
  end;
end;

function CloneChannelsForThread(const ASrc: TArray<TSourceChannel>): TArray<TSourceChannel>;
var
  I: Integer;
begin
  SetLength(Result, Length(ASrc));
  for I := 0 to High(ASrc) do
  begin
    Result[I] := ASrc[I];
    UniqueString(Result[I].SpeciesName);
  end;
end;

function LookupYamamuraQ(AZ2: Integer): Double; inline;
begin
  case AZ2 of
    5:  Result := 0.45;
    6:  Result := 0.40;
    13: Result := 0.92;
    14: Result := 0.66;
    22: Result := 0.68;
    29: Result := 1.30;
    42: Result := 0.80;
    44: Result := 0.95;
    74: Result := 0.72;
  else
    Result := 0.78;
  end;
end;

function ComputeYamamuraResputterYield(AZ1: Integer; AM1: Double;
  AZ2: Integer; AM2, AUsEv, AEnergyEv, APolarRad: Double): Double;
var
  Gamma, Eth, Z1_23, Z2_23, ZTerm, Eps, SqrtEps, SnRed, SnPhys: Double;
  Alpha, Ratio, QVal, Ke, GammaE, Y0: Double;
  CosTheta, AngFactor, ExpArg: Double;
begin
  if (AEnergyEv <= AUsEv) or (AUsEv <= 0.0) or (AM1 <= 0.0) or (AM2 <= 0.0) or
     (AZ1 <= 0) or (AZ2 <= 0) then
    Exit(0.0);

  Gamma := 4.0 * AM1 * AM2 / Sqr(AM1 + AM2);
  if AM1 >= AM2 then
    Eth := Max(AUsEv, (6.7 * AUsEv) / Max(1.0e-6, Gamma))
  else
    Eth := Max(AUsEv, ((1.0 + 5.7 * (AM1 / AM2)) * AUsEv) / Max(1.0e-6, Gamma));
  if AEnergyEv <= Eth then
    Exit(0.0);

  Z1_23 := Power(AZ1, 2.0 / 3.0);
  Z2_23 := Power(AZ2, 2.0 / 3.0);
  ZTerm := Sqrt(Z1_23 + Z2_23);
  Eps := (0.03255 / (AZ1 * AZ2 * ZTerm)) * (AM2 / (AM1 + AM2)) * AEnergyEv;
  if Eps <= 0.0 then
    Exit(0.0);

  SqrtEps := Sqrt(Eps);
  SnRed := (3.441 * SqrtEps * Ln(Eps + 2.718281828459045)) /
    (1.0 + 6.355 * SqrtEps + Eps * (6.882 * SqrtEps - 1.708));
  if SnRed <= 0.0 then
    Exit(0.0);

  SnPhys := 84.78 * (AZ1 * AZ2 / ZTerm) * (AM1 / (AM1 + AM2)) * SnRed;
  Ratio := AM2 / AM1;
  if AM1 <= AM2 then
    Alpha := 0.249 * Power(Ratio, 0.56) + 0.0035 * Power(Ratio, 1.5)
  else
    Alpha := 0.0875 * Power(Ratio, -0.15) + 0.165 * Ratio;
  Alpha := EnsureRange(Alpha, 0.10, 1.8);

  Ke := 0.079 * (Power(AM1 + AM2, 1.5) / (Power(AM1, 1.5) * Sqrt(AM2))) *
    (Z1_23 * Sqrt(AZ2) / Power(Z1_23 + Z2_23, 0.75));
  GammaE := 1.0 / (1.0 + Power(AM1 / 7.0, 3.0));
  QVal := LookupYamamuraQ(AZ2);

  Y0 := ((0.042 * QVal * Alpha * SnPhys / AUsEv) / (1.0 + GammaE * Ke * Power(Eps, 0.3))) *
    Power(1.0 - Sqrt(Eth / AEnergyEv), 2.8);
  if Y0 <= 0.0 then
    Exit(0.0);

  CosTheta := Cos(APolarRad);
  if CosTheta <= 0.05 then
    Exit(0.0);

  ExpArg := -1.8 * 0.35 * ((1.0 / CosTheta) - 1.0);
  if ExpArg < -100.0 then
    Exit(0.0);
  AngFactor := Power(CosTheta, -1.8) * Exp(ExpArg);
  Result := Max(0.0, Y0 * AngFactor);
end;

function BuildProbeEdges: TProbeEdges;
var
  I: Integer;
begin
  Result.LogEMin := Ln(PROBE_E_MIN_EV);
  Result.InvLogERange := (PROBE_E_BINS - 1) / (Ln(PROBE_E_MAX_EV) - Result.LogEMin);

  SetLength(Result.EnergyEdgesEv, PROBE_E_BINS + 1);
  Result.EnergyEdgesEv[0] := 0.0;
  for I := 1 to PROBE_E_BINS do
    Result.EnergyEdgesEv[I] := PROBE_E_MIN_EV *
      Power(PROBE_E_MAX_EV / PROBE_E_MIN_EV, (I - 1) / (PROBE_E_BINS - 1));

  SetLength(Result.PolarEdgesRad, PROBE_THETA_BINS + 1);
  for I := 0 to PROBE_THETA_BINS do
    Result.PolarEdgesRad[I] := (0.5 * Pi) * (I / PROBE_THETA_BINS);

  SetLength(Result.AzimuthEdgesRad, PROBE_PHI_BINS + 1);
  for I := 0 to PROBE_PHI_BINS do
    Result.AzimuthEdgesRad[I] := -Pi + (2.0 * Pi) * (I / PROBE_PHI_BINS);
end;

function FindOrAddSpecies(var ASpecies: TArray<TSpeciesInfo>;
  const AName: string; AKind: TSpeciesKind; AZ: Integer; AMassAmu: Double;
  AChargeSign: ShortInt): Integer;
var
  I, N: Integer;
begin
  for I := 0 to High(ASpecies) do
    if SameText(ASpecies[I].Name, AName) and
       (ASpecies[I].Kind = AKind) and
       (ASpecies[I].ChargeSign = AChargeSign) then
      Exit(I);

  N := Length(ASpecies);
  SetLength(ASpecies, N + 1);
  ASpecies[N].Name := AName;
  ASpecies[N].Kind := AKind;
  ASpecies[N].AtomicNumberZ := AZ;
  ASpecies[N].MassAmu := AMassAmu;
  ASpecies[N].ChargeSign := AChargeSign;
  ASpecies[N].IsReactiveO := SameText(AName, 'O') or SameText(AName, 'O-');
  ASpecies[N].IsReactiveN := SameText(AName, 'N');
  ASpecies[N].IsDepositingMetal := (AKind = skTargetNeutral) and
    (not ASpecies[N].IsReactiveO) and (not ASpecies[N].IsReactiveN);
  if (AChargeSign < 0) and SameText(AName, 'O-') then
    ASpecies[N].StripKind := 1
  else if (AChargeSign < 0) and SameText(AName, 'CN-') then
    ASpecies[N].StripKind := 2
  else
    ASpecies[N].StripKind := 0;
  ASpecies[N].StrippedSpeciesIdx := -1;
  ASpecies[N].LutGroupIdx := -1;
  Result := N;
end;

function FindOrAddLutGroup(var AGroups: TArray<TLutGroup>; AZ: Integer; AMassAmu: Double): Integer;
var
  I, N: Integer;
begin
  for I := 0 to High(AGroups) do
    if (AGroups[I].AtomicNumberZ = AZ) and (Abs(AGroups[I].MassAmu - AMassAmu) < 1.0e-6) then
      Exit(I);

  N := Length(AGroups);
  SetLength(AGroups, N + 1);
  AGroups[N] := Default(TLutGroup);
  AGroups[N].AtomicNumberZ := AZ;
  AGroups[N].MassAmu := AMassAmu;
  Result := N;
end;

procedure InitWorkerTally(var ATally: TWorkerTally; const AShared: TTransportShared);
var
  S, P, NumSpecies, NumBatchSrc, NumProbes: Integer;
begin
  ATally := Default(TWorkerTally);
  if AShared.IsPass1 then
    Exit;

  NumSpecies := Length(AShared.Species);
  NumBatchSrc := Length(AShared.BatchSources);
  NumProbes := Length(AShared.MdProbes);

  SetLength(ATally.FluxBySpecies, NumSpecies);
  for S := 0 to NumSpecies - 1 do
    SetLength(ATally.FluxBySpecies[S], AShared.NumCells);

  SetLength(ATally.SourceMetalFlux, NumBatchSrc);
  for S := 0 to NumBatchSrc - 1 do
    SetLength(ATally.SourceMetalFlux[S], AShared.NumCells);

  if AShared.IncludeResputtering then
    SetLength(ATally.ResputterFlux, AShared.NumCells);

  SetLength(ATally.SumFluxAll, AShared.NumCells);
  SetLength(ATally.SumEnergyFlux, AShared.NumCells);
  SetLength(ATally.SumPolarFlux, AShared.NumCells);
  SetLength(ATally.SumMomentumFlux, AShared.NumCells);

  if NumProbes > 0 then
  begin
    SetLength(ATally.ProbeFlux, NumProbes);
    SetLength(ATally.ProbeEnergyFlux, NumProbes);
    SetLength(ATally.ProbePolarFlux, NumProbes);
    SetLength(ATally.ProbeCounts, NumProbes);
    for P := 0 to NumProbes - 1 do
    begin
      SetLength(ATally.ProbeFlux[P], NumSpecies);
      SetLength(ATally.ProbeEnergyFlux[P], NumSpecies);
      SetLength(ATally.ProbePolarFlux[P], NumSpecies);
      SetLength(ATally.ProbeCounts[P], NumSpecies);
      for S := 0 to NumSpecies - 1 do
        SetLength(ATally.ProbeCounts[P][S], PROBE_TOTAL_BINS);
    end;
  end;

  if AShared.RecordBladePackets then
  begin
    SetLength(ATally.BladePackets, 16384);
    ATally.BladePacketCount := 0;
  end;
  if AShared.RecordMaskPackets then
  begin
    SetLength(ATally.MaskPackets, 16384);
    ATally.MaskPacketCount := 0;
  end;
end;

procedure AppendMaskPacket(var ATally: TWorkerTally; const APacket: TMaskHitPacket); inline;
var
  NewCap: Integer;
begin
  if ATally.MaskPacketCount >= Length(ATally.MaskPackets) then
  begin
    NewCap := Length(ATally.MaskPackets) * 2;
    if NewCap < 16384 then
      NewCap := 16384;
    SetLength(ATally.MaskPackets, NewCap);
  end;
  ATally.MaskPackets[ATally.MaskPacketCount] := APacket;
  Inc(ATally.MaskPacketCount);
end;

procedure AppendBladePacket(var ATally: TWorkerTally; const APacket: TBladePlanePacket); inline;
var
  NewCap: Integer;
begin
  if ATally.BladePacketCount >= Length(ATally.BladePackets) then
  begin
    NewCap := Length(ATally.BladePackets) * 2;
    if NewCap < 16384 then
      NewCap := 16384;
    SetLength(ATally.BladePackets, NewCap);
  end;
  ATally.BladePackets[ATally.BladePacketCount] := APacket;
  Inc(ATally.BladePacketCount);
end;

function SampleEvaporatorParticle(var ARng: TXoshiro256; const ASrc: TPreparedSource;
  const AChan: TSourceChannel; const ASpec: TSpeciesInfo): TBirthParticle;
var
  U, R, Phi, CosTheta, SinTheta: Double;
  Lo, Hi, Mid: Integer;
  Span, T: Double;
begin
  Result := Default(TBirthParticle);
  if (Length(ASrc.Config.Racetrack.RadialBinsMm) >= 2) and
     (Length(ASrc.Config.Racetrack.RadialCdf) = Length(ASrc.Config.Racetrack.RadialBinsMm)) then
  begin
    U := ARng.NextDouble;
    Lo := 0;
    Hi := High(ASrc.Config.Racetrack.RadialCdf);
    while Hi - Lo > 1 do
    begin
      Mid := (Lo + Hi) shr 1;
      if ASrc.Config.Racetrack.RadialCdf[Mid] <= U then
        Lo := Mid
      else
        Hi := Mid;
    end;
    Span := ASrc.Config.Racetrack.RadialCdf[Hi] - ASrc.Config.Racetrack.RadialCdf[Lo];
    if Span > 0.0 then
      T := EnsureRange((U - ASrc.Config.Racetrack.RadialCdf[Lo]) / Span, 0.0, 1.0)
    else
      T := 0.0;
    R := ASrc.Config.Racetrack.RadialBinsMm[Lo] +
      T * (ASrc.Config.Racetrack.RadialBinsMm[Hi] - ASrc.Config.Racetrack.RadialBinsMm[Lo]);
  end
  else if ASrc.Config.Pose.TargetRadiusMm > 0.0 then
    R := ASrc.Config.Pose.TargetRadiusMm * Sqrt(ARng.NextDouble)
  else
    R := 0.0;

  Phi := 2.0 * Pi * ARng.NextDouble;
  Result.PosLocalMm := TVec3.Create(R * Cos(Phi), R * Sin(Phi), 0.0);

  U := EnsureRange(ARng.NextDouble, 0.0, 1.0 - 1.0e-12);
  CosTheta := Sqrt(1.0 - U);
  SinTheta := Sqrt(Max(0.0, 1.0 - CosTheta * CosTheta));
  Phi := 2.0 * Pi * ARng.NextDouble;
  Result.DirLocal := TVec3.Create(SinTheta * Cos(Phi), SinTheta * Sin(Phi), CosTheta);

  Result.EnergyEv := 0.2;
  Result.MassAmu := ASpec.MassAmu;
  Result.AtomicNumberZ := ASpec.AtomicNumberZ;
  Result.SpeciesKind := AChan.Kind;
  Result.SpeciesName := AChan.SpeciesName;
  Result.ChargeSign := 0;
end;

procedure TallySubstrateAndProbeHit(AShared: PTransportShared; ATally: PWorkerTally;
  const AHitPosMm, ADir: TVec3; ASpeciesIdx, ASrcIdx: Integer;
  AIsDepositingMetal: Boolean; AMassAmu, AEnergyEv, AParticleWeightPerS,
  AInvFilmMassRef, AHolderAngleRad: Double; var ARng: TXoshiro256;
  const ACrossCount: Integer; const ACrossMaskIdx: array of Byte;
  const ACrossU, ACrossV: array of Single; AAtomVolMm2: Double);
var
  Ix, Iy, CellIdx, PrIdx, IE, ITheta, IPhi, BinIdx, C: Integer;
  CosPol, PolarRad, AzimRad, ResputY, MomFactor, RawW: Double;
  RotAngle, CosA, SinA, LocalX, LocalY, PreRotX, PreRotY, ProbeX, ProbeY, DxProbe, DyProbe: Double;
  MaskPkt: TMaskHitPacket;
begin
  if AShared^.IsPass1 then
    Exit;

  WorldToSubstrateLocalXY(AShared^.Geometry, AHitPosMm.X, AHitPosMm.Y,
    AHolderAngleRad, PreRotX, PreRotY);
  LocalX := PreRotX;
  LocalY := PreRotY;
  if AShared^.SubstrateMotion = smRotate then
  begin
    RotAngle := ARng.NextDouble * (2.0 * Pi);
    CosA := Cos(RotAngle);
    SinA := Sin(RotAngle);
    ProbeX := CosA * LocalX + SinA * LocalY;
    ProbeY := -SinA * LocalX + CosA * LocalY;
    if (Abs(ProbeX) > AShared^.HalfWx) or (Abs(ProbeY) > AShared^.HalfWy) then
      Exit;
    LocalX := ProbeX;
    LocalY := ProbeY;
  end
  else
  begin
    RotAngle := 0.0;
    ProbeX := LocalX;
    ProbeY := LocalY;
  end;

  Ix := Floor((LocalX + AShared^.HalfWx) * AShared^.InvDx);
  Iy := Floor((LocalY + AShared^.HalfWy) * AShared^.InvDy);
  if Ix >= AShared^.GridNx then Ix := AShared^.GridNx - 1;
  if Iy >= AShared^.GridNy then Iy := AShared^.GridNy - 1;
  if (Ix < 0) or (Iy < 0) then
    Exit;

  Inc(ATally^.SubstrateHits);
  CellIdx := Iy * AShared^.GridNx + Ix;
  CosPol := EnsureRange(Abs(ADir.Z), 0.0, 1.0);
  PolarRad := ArcCos(CosPol);
  ATally^.FluxBySpecies[ASpeciesIdx][CellIdx] :=
    ATally^.FluxBySpecies[ASpeciesIdx][CellIdx] + AParticleWeightPerS;
  if AIsDepositingMetal then
    ATally^.SourceMetalFlux[ASrcIdx][CellIdx] :=
      ATally^.SourceMetalFlux[ASrcIdx][CellIdx] + AParticleWeightPerS;
  ATally^.SumFluxAll[CellIdx] := ATally^.SumFluxAll[CellIdx] + AParticleWeightPerS;
  ATally^.SumEnergyFlux[CellIdx] := ATally^.SumEnergyFlux[CellIdx] +
    AParticleWeightPerS * AEnergyEv;
  ATally^.SumPolarFlux[CellIdx] := ATally^.SumPolarFlux[CellIdx] +
    AParticleWeightPerS * PolarRad;
  MomFactor := Sqrt((AMassAmu * AInvFilmMassRef) * AEnergyEv);
  ATally^.SumMomentumFlux[CellIdx] := ATally^.SumMomentumFlux[CellIdx] +
    AParticleWeightPerS * MomFactor;

  ResputY := 0.0;
  if AShared^.IncludeResputtering then
  begin
    ResputY := ComputeYamamuraResputterYield(
      AShared^.Species[ASpeciesIdx].AtomicNumberZ, AMassAmu,
      AShared^.FilmZRef, AShared^.FilmMassRef, AShared^.FilmUsRef,
      AEnergyEv, PolarRad);
    if ResputY > 0.0 then
      ATally^.ResputterFlux[CellIdx] := ATally^.ResputterFlux[CellIdx] +
        AParticleWeightPerS * ResputY;
  end;

  if AShared^.RecordMaskPackets then
  begin
    RawW := 0.0;
    if AIsDepositingMetal then
    begin
      if AShared^.IncludeResputtering then
        RawW := (1.0 - ResputY) * AParticleWeightPerS * AShared^.DepositionTimeSec * AAtomVolMm2
      else
        RawW := AParticleWeightPerS * AShared^.DepositionTimeSec * AAtomVolMm2;
    end
    else if AShared^.IncludeResputtering and (ResputY > 0.0) then
      RawW := -ResputY * AParticleWeightPerS * AShared^.DepositionTimeSec *
        ((AShared^.BatchSources[ASrcIdx].VmMetalCm3Mol * AShared^.BatchSources[ASrcIdx].CompoundMetalFrac) / AVOGADRO) * 1.0e10;

    if AIsDepositingMetal or (RawW <> 0.0) then
    begin
      Inc(ATally^.MaskDepositHits);
      MaskPkt := Default(TMaskHitPacket);
      MaskPkt.SubX := Single(PreRotX);
      MaskPkt.SubY := Single(PreRotY);
      MaskPkt.WeightA := Single(RawW);
      MaskPkt.Meta := PackMaskHitPacketMeta(AShared^.BatchSources[ASrcIdx].GlobalSrcIdx,
        Min(MAX_MASK_CROSSINGS, ACrossCount),
        Ord(not AIsDepositingMetal));
      MaskPkt.PackedMaskIdx := PackMaskIndices(ACrossMaskIdx);
      for C := 0 to Min(MAX_MASK_CROSSINGS - 1, ACrossCount - 1) do
      begin
        MaskPkt.U[C] := ACrossU[C];
        MaskPkt.V[C] := ACrossV[C];
      end;
      AppendMaskPacket(ATally^, MaskPkt);
    end;
  end;

  if Length(AShared^.MdProbes) > 0 then
  begin
    if AShared^.SubstrateMotion = smRotate then
    begin
      AzimRad := ArcTan2(ADir.Y, ADir.X) - RotAngle;
      if AShared^.Geometry.CarouselEnabled then
        AzimRad := AzimRad - AHolderAngleRad;
      while AzimRad < -Pi do
        AzimRad := AzimRad + 2.0 * Pi;
      while AzimRad >= Pi do
        AzimRad := AzimRad - 2.0 * Pi;
    end
    else
    begin
      AzimRad := ArcTan2(ADir.Y, ADir.X);
      if AShared^.Geometry.CarouselEnabled then
      begin
        AzimRad := AzimRad - AHolderAngleRad;
        while AzimRad < -Pi do
          AzimRad := AzimRad + 2.0 * Pi;
        while AzimRad >= Pi do
          AzimRad := AzimRad - 2.0 * Pi;
      end;
    end;

    for PrIdx := 0 to High(AShared^.MdProbes) do
    begin
      DxProbe := ProbeX - AShared^.MdProbes[PrIdx].XMm;
      DyProbe := ProbeY - AShared^.MdProbes[PrIdx].YMm;
      if DxProbe * DxProbe + DyProbe * DyProbe <= Sqr(AShared^.MdProbes[PrIdx].RadiusMm) then
      begin
        ATally^.ProbeFlux[PrIdx][ASpeciesIdx] :=
          ATally^.ProbeFlux[PrIdx][ASpeciesIdx] + AParticleWeightPerS;
        ATally^.ProbeEnergyFlux[PrIdx][ASpeciesIdx] :=
          ATally^.ProbeEnergyFlux[PrIdx][ASpeciesIdx] + AParticleWeightPerS * AEnergyEv;
        ATally^.ProbePolarFlux[PrIdx][ASpeciesIdx] :=
          ATally^.ProbePolarFlux[PrIdx][ASpeciesIdx] + AParticleWeightPerS * PolarRad;

        if AEnergyEv <= PROBE_E_MIN_EV then
          IE := 0
        else
        begin
          IE := 1 + Floor((Ln(AEnergyEv) - AShared^.ProbeEdges.LogEMin) *
            AShared^.ProbeEdges.InvLogERange);
          if IE >= PROBE_E_BINS then IE := PROBE_E_BINS - 1;
        end;
        ITheta := Floor(PolarRad / (0.5 * Pi) * PROBE_THETA_BINS);
        if ITheta < 0 then ITheta := 0
        else if ITheta >= PROBE_THETA_BINS then ITheta := PROBE_THETA_BINS - 1;
        IPhi := Floor((AzimRad + Pi) / (2.0 * Pi) * PROBE_PHI_BINS);
        if IPhi < 0 then IPhi := 0
        else if IPhi >= PROBE_PHI_BINS then IPhi := PROBE_PHI_BINS - 1;
        BinIdx := (IE * PROBE_THETA_BINS + ITheta) * PROBE_PHI_BINS + IPhi;
        ATally^.ProbeCounts[PrIdx][ASpeciesIdx][BinIdx] :=
          ATally^.ProbeCounts[PrIdx][ASpeciesIdx][BinIdx] + AParticleWeightPerS;
      end;
    end;
  end;
end;

procedure RunWorkerBatch(AShared: PTransportShared; ATally: PWorkerTally;
  AStartParticle, AParticlesPerSource, ATotalParticlesPerSource: Int64;
  AWeightScale: Double; ABaseSeed: UInt64);
var
  SrcIdx, ChIdx, NumCh, G, ChosenG, Collisions, Steps: Integer;
  PIdx, GlobalPIdx, BlockIdx, LastBlockIdx: Int64;
  ARng: TXoshiro256;
  LocalMat: TMaterialEntry;
  LocalRates: TTargetEmissionRates;
  LocalChannels: TArray<TSourceChannel>;
  Pose: TSourcePose;
  Birth: TBirthParticle;
  Pos, Dir, VProj, VGas, GVec: TVec3;
  Vp, EnergyEv, MassAmu, ParticleWeightPerS, BladePacketWeight: Double;
  SpeciesIdx, LutGrpIdx, SliceIdx: Integer;
  StripKind: Byte;
  BladeX, TraceBladeX, TSample, ShutterAngleRad, HolderAngleRad, TimeSampleAngle, UTime: Double;
  RecordBladeNow, RecordedBlade, Alive, NeedTrace, NeedRateUpdate, RotateSub: Boolean;
  Hit: TGeometryHit;
  DistToBound: Double;
  GMax, SigmaUpper, NuMaxElast: array[0..NUM_GAS - 1] of Double;
  NuMaxStrip, NuMaxTot, SigmaStrip, EcmMinBound, VMinBound: Double;
  U, Dt, StepDist, TLoc, RhoScale, Pick, Acc, RelSpeed, EcmEv, Prob: Double;
  EBefore, EAfter: Double;
  Packet: TBladePlanePacket;
  InvFilmMassRef: Double;
  DoneNow: Int64;
  Pct, LastDirectPct: Integer;
  CrossCount, LastPassedMaskIdx, GlobalSrcIdx: Integer;
  CrossMaskIdx: array[0..3] of Byte;
  CrossU, CrossV: array[0..3] of Single;
begin
  InvFilmMassRef := 1.0 / Max(1.0, AShared^.FilmMassRef);
  RotateSub := AShared^.SubstrateMotion = smRotate;
  LastDirectPct := -1;

  for SrcIdx := 0 to High(AShared^.BatchSources) do
  begin
    NumCh := Length(AShared^.BatchSources[SrcIdx].Channels);
    if (NumCh = 0) or (AShared^.BatchSources[SrcIdx].TotalRatePerS <= 0.0) or
       (AParticlesPerSource <= 0) then
      Continue;

    Pose := AShared^.BatchSources[SrcIdx].Config.Pose;
    LocalMat := CloneMaterialForThread(AShared^.BatchSources[SrcIdx].Config.Material);
    LocalRates := CloneRatesForThread(AShared^.BatchSources[SrcIdx].Rates);
    LocalChannels := CloneChannelsForThread(AShared^.BatchSources[SrcIdx].Channels);
    GlobalSrcIdx := AShared^.BatchSources[SrcIdx].GlobalSrcIdx;
    ParticleWeightPerS := (AShared^.BatchSources[SrcIdx].TotalRatePerS / ATotalParticlesPerSource) *
      AWeightScale;

    LastBlockIdx := -1;
    for PIdx := 1 to AParticlesPerSource do
    begin
      GlobalPIdx := AStartParticle + (PIdx - 1);
      BlockIdx := GlobalPIdx div PARTICLE_BLOCK_SIZE;
      if BlockIdx <> LastBlockIdx then
      begin
        ARng.Seed(DeriveStreamSeed(ABaseSeed,
          (UInt64(SrcIdx) shl 32) xor UInt64(BlockIdx)));
        LastBlockIdx := BlockIdx;
      end;
      if (PIdx and 4095) = 0 then
      begin
        if ((AShared^.CancelFlag <> nil) and
            (TInterlocked.CompareExchange(AShared^.CancelFlag^, 0, 0) <> 0)) or
           ((AShared^.AbortFlag <> nil) and
            (TInterlocked.CompareExchange(AShared^.AbortFlag^, 0, 0) <> 0)) then
          Exit;
        if AShared^.CompletedParticles <> nil then
        begin
          DoneNow := TInterlocked.Add(AShared^.CompletedParticles^, 4096);
          if Assigned(AShared^.DirectProgress) and (AShared^.DirectTotalParticles > 0) then
          begin
            Pct := AShared^.DirectStartPct + Round(
              EnsureRange(DoneNow / AShared^.DirectTotalParticles, 0.0, 1.0) *
              (AShared^.DirectEndPct - AShared^.DirectStartPct));
            if Pct > LastDirectPct then
            begin
              LastDirectPct := Pct;
              AShared^.DirectProgress(Pct, AShared^.DirectStage);
            end;
          end;
        end;
      end;

      if NumCh = 1 then
        ChIdx := 0
      else
      begin
        U := ARng.NextDouble;
        ChIdx := NumCh - 1;
        for G := 0 to NumCh - 1 do
        begin
          if U < LocalChannels[G].CumProb then
          begin
            ChIdx := G;
            Break;
          end;
        end;
      end;

      SpeciesIdx := LocalChannels[ChIdx].SpeciesIdx;
      if Pose.Kind = pskEvaporator then
        Birth := SampleEvaporatorParticle(ARng, AShared^.BatchSources[SrcIdx],
          LocalChannels[ChIdx], AShared^.Species[SpeciesIdx])
      else
        Birth := SampleTargetParticle(ARng, LocalMat,
          AShared^.BatchSources[SrcIdx].Config.Racetrack,
          AShared^.BatchSources[SrcIdx].Config.BergState,
          LocalRates, LocalChannels[ChIdx].Kind, LocalChannels[ChIdx].SpeciesName);

      Pos := TransformLocalToWorldPos(Pose, Birth.PosLocalMm);
      Dir := TransformLocalToWorldDir(Pose, Birth.DirLocal).Normalized;
      MassAmu := AShared^.Species[SpeciesIdx].MassAmu;
      EnergyEv := Max(1.0e-4, Birth.EnergyEv);
      Vp := EvToVelocityMmPerUs(EnergyEv, MassAmu);
      if Vp <= 1.0e-12 then
        Continue;
      VProj := Dir.Scale(Vp);
      LutGrpIdx := AShared^.Species[SpeciesIdx].LutGroupIdx;
      StripKind := AShared^.Species[SpeciesIdx].StripKind;

      UTime := ARng.NextDouble;
      TSample := UTime * AShared^.DepositionTimeSec;
      if AShared^.Geometry.BladeEnabled and AShared^.UseTimeSlicedBlade then
      begin
        if AShared^.TrajHasSpan then
        begin
          TSample := AShared^.TrajT0 + UTime * AShared^.TrajDt;
          BladeX := InterpolateBladePosX(AShared^.BladeTrajectory, TSample);
        end
        else if Length(AShared^.BladeTrajectory.BladePosXMm) > 0 then
          BladeX := AShared^.BladeTrajectory.BladePosXMm[0]
        else
          BladeX := AShared^.Geometry.BladeEdgeXMm;
      end
      else
        BladeX := AShared^.Geometry.BladeEdgeXMm;

      RecordedBlade := False;
      CrossCount := 0;
      LastPassedMaskIdx := -1;
      CrossMaskIdx[0] := 0; CrossMaskIdx[1] := 0; CrossMaskIdx[2] := 0; CrossMaskIdx[3] := 0;
      CrossU[0] := 0; CrossU[1] := 0; CrossU[2] := 0; CrossU[3] := 0;
      CrossV[0] := 0; CrossV[1] := 0; CrossV[2] := 0; CrossV[3] := 0;

      ShutterAngleRad := DegToRad(AShared^.Geometry.ShutterAngleDeg);
      HolderAngleRad := DegToRad(AShared^.Geometry.HolderAngleDeg);
      if (AShared^.Geometry.ShutterMotion <> smmFixed) or
         (AShared^.Geometry.HolderMotion <> cmmFixed) then
      begin
        TimeSampleAngle := TSample;
        case AShared^.Geometry.ShutterMotion of
          smmContinuousSpin: ShutterAngleRad := ARng.NextDouble * (2.0 * Pi);
          smmTrajectory:
            if AShared^.HasShutterTraj then
              ShutterAngleRad := DegToRad(InterpolateAngleDeg(AShared^.ShutterTrajectory, TimeSampleAngle));
        end;
        case AShared^.Geometry.HolderMotion of
          cmmContinuousOrbit: HolderAngleRad := ARng.NextDouble * (2.0 * Pi);
          cmmTrajectory:
            if AShared^.HasHolderTraj then
              HolderAngleRad := DegToRad(InterpolateAngleDeg(AShared^.HolderTrajectory, TimeSampleAngle));
        end;
      end;

      if not AShared^.HasGas then
      begin
        Alive := True;
        while Alive do
        begin
          RecordBladeNow := (not AShared^.IsPass1) and AShared^.RecordBladePackets and
            AShared^.Geometry.BladeEnabled and (not RecordedBlade);
          if RecordBladeNow then
            TraceBladeX := -1.0e30
          else
            TraceBladeX := BladeX;

          Hit := TraceRayChamberEx(AShared^.Geometry, Pose, AShared^.AllSourcePoses,
            Pos, Dir, TraceBladeX, RecordBladeNow, ShutterAngleRad, HolderAngleRad,
            RotateSub, GlobalSrcIdx, LastPassedMaskIdx);

          if Hit.Kind = ghMaskPlaneRecord then
          begin
            if CrossCount < MAX_MASK_CROSSINGS then
            begin
              CrossMaskIdx[CrossCount] := Byte(Hit.MaskIndex and $FF);
              CrossU[CrossCount] := Single(Hit.MaskU);
              CrossV[CrossCount] := Single(Hit.MaskV);
              Inc(CrossCount);
            end
            else
              Inc(ATally^.MaskCrossingOverflow);
            Pos := Hit.PosMm;
            LastPassedMaskIdx := Hit.MaskIndex;
          end
          else if Hit.Kind = ghBladePlaneOpen then
          begin
            RecordedBlade := True;
            if LocalChannels[ChIdx].IsDepositingMetal and
               (Abs(Hit.PosMm.X) <= AShared^.BladeMarginX) and
               (Abs(Hit.PosMm.Y) <= AShared^.BladeMarginY) then
            begin
              BladePacketWeight := ParticleWeightPerS * AShared^.DepositionTimeSec *
                LocalChannels[ChIdx].AtomVolAngstromMm2;
              Packet.Xb := Single(Hit.PosMm.X);
              Packet.Yb := Single(Hit.PosMm.Y);
              Packet.Vx := Single(VProj.X);
              Packet.Vy := Single(VProj.Y);
              Packet.Vz := Single(VProj.Z);
              Packet.EnergyEv := Single(EnergyEv);
              Packet.SpeciesIdx := Byte(SpeciesIdx and $FF);
              Packet.Weight := Single(BladePacketWeight);
              AppendBladePacket(ATally^, Packet);
            end;

            if Hit.PosMm.X <= BladeX then
              Alive := False
            else
              Pos := Hit.PosMm;
          end
          else if Hit.Kind = ghSubstrate then
          begin
            TallySubstrateAndProbeHit(AShared, ATally, Hit.PosMm, Dir,
              SpeciesIdx, SrcIdx, LocalChannels[ChIdx].IsDepositingMetal,
              MassAmu, EnergyEv, ParticleWeightPerS, InvFilmMassRef, HolderAngleRad, ARng,
              CrossCount, CrossMaskIdx, CrossU, CrossV, LocalChannels[ChIdx].AtomVolAngstromMm2);
            Alive := False;
          end
          else
            Alive := False;
        end;
        Continue;
      end;

      Collisions := 0;
      Steps := 0;
      Alive := True;
      NeedTrace := True;
      NeedRateUpdate := True;
      Hit := Default(TGeometryHit);
      DistToBound := 0.0;
      NuMaxTot := 0.0;
      NuMaxStrip := 0.0;

      while Alive and (Collisions < MAX_COLLISIONS_PER_PARTICLE) and
            (Steps < MAX_STEPS_PER_PARTICLE) do
      begin
        Inc(Steps);

        if NeedTrace then
        begin
          RecordBladeNow := (not AShared^.IsPass1) and AShared^.RecordBladePackets and
            AShared^.Geometry.BladeEnabled and (not RecordedBlade);
          if RecordBladeNow then
            TraceBladeX := -1.0e30
          else
            TraceBladeX := BladeX;

          Hit := TraceRayChamberEx(AShared^.Geometry, Pose, AShared^.AllSourcePoses,
            Pos, Dir, TraceBladeX, RecordBladeNow, ShutterAngleRad, HolderAngleRad,
            RotateSub, GlobalSrcIdx, LastPassedMaskIdx);
          if Hit.Kind = ghNone then
            Break;
          DistToBound := Hit.DistanceMm;
          NeedTrace := False;
        end;

        if NeedRateUpdate then
        begin
          NuMaxTot := 0.0;
          for G := 0 to NUM_GAS - 1 do
          begin
            if AShared^.GasActive[G] then
            begin
              GMax[G] := Vp + 4.5 * AShared^.GasSigmaVBase[G];
              VMinBound := Vp - 4.5 * AShared^.GasSigmaVBase[G];
              if VMinBound > 0.0 then
              begin
                EcmMinBound := VelocityMmPerUsToEv(VMinBound, AShared^.LutGroups[LutGrpIdx].MuAmu[G]);
                SigmaUpper[G] := AShared^.LutGroups[LutGrpIdx].Luts[G].SigmaTotAtEnergyMm2(EcmMinBound);
              end
              else
                SigmaUpper[G] := AShared^.LutGroups[LutGrpIdx].SigmaMaxMm2[G];
              NuMaxElast[G] := AShared^.GasNMaxMm3[G] * GMax[G] * SigmaUpper[G];
              NuMaxTot := NuMaxTot + NuMaxElast[G];
            end
            else
            begin
              GMax[G] := 0.0;
              SigmaUpper[G] := 0.0;
              NuMaxElast[G] := 0.0;
            end;
          end;

          NuMaxStrip := 0.0;
          if StripKind = 1 then
          begin
            for G := 0 to NUM_GAS - 1 do
              if AShared^.GasActive[G] then
              begin
                SigmaStrip := NegativeIonStripCrossSectionMm2('O-', EnergyEv,
                  AShared^.GasMixture.GasMassAmu[G]);
                NuMaxStrip := NuMaxStrip + AShared^.GasNMaxMm3[G] * Vp * SigmaStrip;
              end;
            NuMaxTot := NuMaxTot + NuMaxStrip;
          end
          else if StripKind = 2 then
          begin
            for G := 0 to NUM_GAS - 1 do
              if AShared^.GasActive[G] then
              begin
                SigmaStrip := NegativeIonStripCrossSectionMm2('CN-', EnergyEv,
                  AShared^.GasMixture.GasMassAmu[G]);
                NuMaxStrip := NuMaxStrip + AShared^.GasNMaxMm3[G] * Vp * SigmaStrip;
              end;
            NuMaxTot := NuMaxTot + NuMaxStrip;
          end;
          NeedRateUpdate := False;
        end;

        if NuMaxTot > 0.0 then
        begin
          U := ARng.NextDouble;
          if U < 1.0e-300 then
            U := 1.0e-300;
          Dt := -Ln(U) / NuMaxTot;
          StepDist := Vp * Dt;
        end
        else
          StepDist := 1.0e300;

        if StepDist >= DistToBound then
        begin
          if Hit.Kind = ghMaskPlaneRecord then
          begin
            if CrossCount < MAX_MASK_CROSSINGS then
            begin
              CrossMaskIdx[CrossCount] := Byte(Hit.MaskIndex and $FF);
              CrossU[CrossCount] := Single(Hit.MaskU);
              CrossV[CrossCount] := Single(Hit.MaskV);
              Inc(CrossCount);
            end
            else
              Inc(ATally^.MaskCrossingOverflow);
            Pos := Hit.PosMm;
            LastPassedMaskIdx := Hit.MaskIndex;
            NeedTrace := True;
          end
          else if Hit.Kind = ghBladePlaneOpen then
          begin
            RecordedBlade := True;
            if LocalChannels[ChIdx].IsDepositingMetal and
               (Abs(Hit.PosMm.X) <= AShared^.BladeMarginX) and
               (Abs(Hit.PosMm.Y) <= AShared^.BladeMarginY) then
            begin
              BladePacketWeight := ParticleWeightPerS * AShared^.DepositionTimeSec *
                LocalChannels[ChIdx].AtomVolAngstromMm2;
              Packet.Xb := Single(Hit.PosMm.X);
              Packet.Yb := Single(Hit.PosMm.Y);
              Packet.Vx := Single(VProj.X);
              Packet.Vy := Single(VProj.Y);
              Packet.Vz := Single(VProj.Z);
              Packet.EnergyEv := Single(EnergyEv);
              Packet.SpeciesIdx := Byte(SpeciesIdx and $FF);
              Packet.Weight := Single(BladePacketWeight);
              AppendBladePacket(ATally^, Packet);
            end;

            if Hit.PosMm.X <= BladeX then
              Alive := False
            else
            begin
              Pos := Hit.PosMm;
              NeedTrace := True;
            end;
          end
          else if Hit.Kind = ghSubstrate then
          begin
            TallySubstrateAndProbeHit(AShared, ATally, Hit.PosMm, Dir,
              SpeciesIdx, SrcIdx, LocalChannels[ChIdx].IsDepositingMetal,
              MassAmu, EnergyEv, ParticleWeightPerS, InvFilmMassRef, HolderAngleRad, ARng,
              CrossCount, CrossMaskIdx, CrossU, CrossV, LocalChannels[ChIdx].AtomVolAngstromMm2);
            Alive := False;
          end
          else
            Alive := False;
        end
        else
        begin
          Pos.X := Pos.X + Dir.X * StepDist;
          Pos.Y := Pos.Y + Dir.Y * StepDist;
          Pos.Z := Pos.Z + Dir.Z * StepDist;
          DistToBound := DistToBound - StepDist;

          SliceIdx := Floor(Pos.Z * AShared^.InvDzSlice);
          if SliceIdx < 0 then SliceIdx := 0
          else if SliceIdx >= NUM_Z_SLICES then SliceIdx := NUM_Z_SLICES - 1;
          TLoc := AShared^.GasTempSlices[SliceIdx];
          RhoScale := AShared^.GasTempK / TLoc;

          Pick := ARng.NextDouble * NuMaxTot;
          if (NuMaxStrip > 0.0) and (Pick < NuMaxStrip) then
          begin
            if ARng.NextDouble < RhoScale then
            begin
              if AShared^.Species[SpeciesIdx].StrippedSpeciesIdx >= 0 then
                SpeciesIdx := AShared^.Species[SpeciesIdx].StrippedSpeciesIdx;
              StripKind := 0;
              Inc(Collisions);
              Inc(ATally^.TotalCollisions);
              NeedRateUpdate := True;
            end;
          end
          else
          begin
            Pick := Pick - NuMaxStrip;
            ChosenG := -1;
            Acc := 0.0;
            for G := 0 to NUM_GAS - 1 do
            begin
              if NuMaxElast[G] <= 0.0 then
                Continue;
              Acc := Acc + NuMaxElast[G];
              ChosenG := G;
              if Pick < Acc then
                Break;
            end;

            if ChosenG >= 0 then
            begin
              VGas := SampleMaxwellianGasVelocityMmPerUs(ARng,
                AShared^.GasMixture.GasMassAmu[ChosenG], TLoc);
              GVec.X := VProj.X - VGas.X;
              GVec.Y := VProj.Y - VGas.Y;
              GVec.Z := VProj.Z - VGas.Z;
              RelSpeed := Sqrt(GVec.X * GVec.X + GVec.Y * GVec.Y + GVec.Z * GVec.Z);
              EcmEv := VelocityMmPerUsToEv(RelSpeed, AShared^.LutGroups[LutGrpIdx].MuAmu[ChosenG]);
              Prob := RhoScale *
                (RelSpeed * AShared^.LutGroups[LutGrpIdx].Luts[ChosenG].SigmaTotAtEnergyMm2(EcmEv)) /
                (GMax[ChosenG] * SigmaUpper[ChosenG]);
              if Prob > 1.0 then
                Prob := 1.0;

              if ARng.NextDouble < Prob then
              begin
                EBefore := EnergyEv;
                CollideBinary3DWithGasVel(ARng, AShared^.LutGroups[LutGrpIdx].Luts[ChosenG],
                  VProj, VGas);
                Vp := Sqrt(VProj.X * VProj.X + VProj.Y * VProj.Y + VProj.Z * VProj.Z);
                if Vp <= 1.0e-12 then
                  Break;
                EnergyEv := VelocityMmPerUsToEv(Vp, MassAmu);
                if AShared^.IsPass1 then
                begin
                  EAfter := EnergyEv;
                  ATally^.EnergyLossSlices[SliceIdx] := ATally^.EnergyLossSlices[SliceIdx] +
                    (EBefore - EAfter) * ParticleWeightPerS;
                end;
                Dir.X := VProj.X / Vp;
                Dir.Y := VProj.Y / Vp;
                Dir.Z := VProj.Z / Vp;
                Inc(Collisions);
                Inc(ATally^.TotalCollisions);
                LastPassedMaskIdx := -1;
                NeedTrace := True;
                NeedRateUpdate := True;
              end;
            end;
          end;
        end;
      end;
      if Alive then
        Inc(ATally^.TruncatedParticles);
    end;

    if (AShared^.CompletedParticles <> nil) and ((AParticlesPerSource and 4095) <> 0) then
      TInterlocked.Add(AShared^.CompletedParticles^, AParticlesPerSource and 4095);
  end;
end;

constructor TTransportWorker.Create(AShared: PTransportShared; ATally: PWorkerTally;
  AStartParticle, AParticlesPerSource, ATotalParticlesPerSource: Int64;
  AWeightScale: Double; ABaseSeed: UInt64);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FShared := AShared;
  FTally := ATally;
  FStartParticle := AStartParticle;
  FParticlesPerSource := AParticlesPerSource;
  FTotalParticlesPerSource := ATotalParticlesPerSource;
  FWeightScale := AWeightScale;
  FBaseSeed := ABaseSeed;
  FDoneFlag := 0;
end;

procedure TTransportWorker.Execute;
begin
  try
    RunWorkerBatch(FShared, FTally, FStartParticle, FParticlesPerSource,
      FTotalParticlesPerSource, FWeightScale, FBaseSeed);
  finally
    TInterlocked.Exchange(FDoneFlag, 1);
  end;
end;

procedure ExecuteParallelPass(var AShared: TTransportShared;
  AParticlesPerSource: Int64; AWeightScale: Double; ANumThreads: Integer;
  ASeed: UInt64; out AMerged: TWorkerTally;
  const AOnProgress: TTransportProgressProc = nil;
  AStartPct: Integer = 0; AEndPct: Integer = 100;
  const AStage: string = ''; ACancelFlag: PInteger = nil);
var
  WorkerCount, W, S, P, I, TotalPackets, Offset: Integer;
  TotalBlocks, BaseBlocks, RemBlocks, BlocksW, StartP, CountW, TotalWork, Completed, DoneNow: Int64;
  LastPct, Pct: Integer;
  AllDone: Boolean;
  Tallies: TArray<TWorkerTally>;
  Workers: TArray<TTransportWorker>;
  NumSpecies, NumBatchSrc, NumProbes, WorkerErrorIdx: Integer;
  AbortFlag: Integer;
  WorkerErrorClass, WorkerErrorMsg: string;
begin
  WorkerCount := ANumThreads;
  if WorkerCount < 1 then
    WorkerCount := 1;
  TotalBlocks := (AParticlesPerSource + PARTICLE_BLOCK_SIZE - 1) div PARTICLE_BLOCK_SIZE;
  if TotalBlocks < 1 then
    TotalBlocks := 1;
  if TotalBlocks < WorkerCount then
    WorkerCount := Integer(TotalBlocks);

  Completed := 0;
  AbortFlag := 0;
  TotalWork := Int64(Length(AShared.BatchSources)) * AParticlesPerSource;
  AShared.CompletedParticles := @Completed;
  AShared.CancelFlag := ACancelFlag;
  AShared.AbortFlag := @AbortFlag;
  AShared.DirectProgress := nil;

  InitWorkerTally(AMerged, AShared);

  if WorkerCount = 1 then
  begin
    try
      AShared.DirectProgress := AOnProgress;
      AShared.DirectStartPct := AStartPct;
      AShared.DirectEndPct := AEndPct;
      AShared.DirectTotalParticles := TotalWork;
      AShared.DirectStage := AStage;
      RunWorkerBatch(@AShared, @AMerged, 0, AParticlesPerSource, AParticlesPerSource, AWeightScale, ASeed);
      if Assigned(AOnProgress) and ((ACancelFlag = nil) or (TInterlocked.CompareExchange(ACancelFlag^, 0, 0) = 0)) then
        AOnProgress(AEndPct, AStage);
      if (not AShared.IsPass1) and AShared.RecordBladePackets then
        SetLength(AMerged.BladePackets, AMerged.BladePacketCount);
      if (not AShared.IsPass1) and AShared.RecordMaskPackets then
        SetLength(AMerged.MaskPackets, AMerged.MaskPacketCount);
    finally
      AShared.DirectProgress := nil;
      AShared.CompletedParticles := nil;
      AShared.CancelFlag := nil;
      AShared.AbortFlag := nil;
    end;
    Exit;
  end;

  SetLength(Tallies, WorkerCount);
  SetLength(Workers, WorkerCount);
  BaseBlocks := TotalBlocks div WorkerCount;
  RemBlocks := TotalBlocks mod WorkerCount;
  StartP := 0;
  WorkerErrorIdx := -1;
  WorkerErrorClass := '';
  WorkerErrorMsg := '';

  try
    for W := 0 to WorkerCount - 1 do
    begin
      InitWorkerTally(Tallies[W], AShared);
      BlocksW := BaseBlocks;
      if W < RemBlocks then
        Inc(BlocksW);
      CountW := Min(BlocksW * PARTICLE_BLOCK_SIZE, AParticlesPerSource - StartP);
      Workers[W] := TTransportWorker.Create(@AShared, @Tallies[W], StartP, CountW,
        AParticlesPerSource, AWeightScale, ASeed);
      StartP := StartP + CountW;
    end;

    for W := 0 to WorkerCount - 1 do
      Workers[W].Start;

    if Assigned(AOnProgress) then
    begin
      LastPct := AStartPct;
      AOnProgress(LastPct, AStage);
      repeat
        Sleep(40);
        AllDone := True;
        for W := 0 to WorkerCount - 1 do
          if TInterlocked.CompareExchange(Workers[W].FDoneFlag, 0, 0) = 0 then
          begin
            AllDone := False;
            Break;
          end;
        if TotalWork > 0 then
        begin
          DoneNow := TInterlocked.Read(Completed);
          Pct := AStartPct + Round(EnsureRange(DoneNow / TotalWork, 0.0, 1.0) * (AEndPct - AStartPct));
          if Pct > LastPct then
          begin
            LastPct := Pct;
            AOnProgress(Pct, AStage);
          end;
        end;
      until AllDone;
      if (AEndPct > LastPct) and ((ACancelFlag = nil) or (TInterlocked.CompareExchange(ACancelFlag^, 0, 0) = 0)) then
        AOnProgress(AEndPct, AStage);
    end;

    for W := 0 to WorkerCount - 1 do
      Workers[W].WaitFor;

    for W := 0 to WorkerCount - 1 do
    begin
      if (Workers[W] <> nil) and (Workers[W].FatalException <> nil) then
      begin
        WorkerErrorIdx := W;
        if Workers[W].FatalException is Exception then
        begin
          WorkerErrorClass := Exception(Workers[W].FatalException).ClassName;
          WorkerErrorMsg := Exception(Workers[W].FatalException).Message;
        end
        else
        begin
          WorkerErrorClass := Workers[W].FatalException.ClassName;
          WorkerErrorMsg := 'Unhandled worker fault';
        end;
        Break;
      end;
    end;
  finally
    TInterlocked.Exchange(AbortFlag, 1);
    for W := 0 to High(Workers) do
      Workers[W].Free;
    AShared.CompletedParticles := nil;
    AShared.CancelFlag := nil;
    AShared.AbortFlag := nil;
  end;

  if WorkerErrorIdx >= 0 then
    raise Exception.CreateFmt('Transport worker %d failed (%s): %s',
      [WorkerErrorIdx, WorkerErrorClass, WorkerErrorMsg]);

  NumSpecies := Length(AShared.Species);
  NumBatchSrc := Length(AShared.BatchSources);
  NumProbes := Length(AShared.MdProbes);

  for W := 0 to WorkerCount - 1 do
  begin
    AMerged.TotalCollisions := AMerged.TotalCollisions + Tallies[W].TotalCollisions;
    AMerged.TruncatedParticles := AMerged.TruncatedParticles + Tallies[W].TruncatedParticles;
    for I := 0 to NUM_Z_SLICES - 1 do
      AMerged.EnergyLossSlices[I] := AMerged.EnergyLossSlices[I] + Tallies[W].EnergyLossSlices[I];
  end;

  if AShared.IsPass1 then
    Exit;

  for W := 0 to WorkerCount - 1 do
  begin
    AMerged.SubstrateHits := AMerged.SubstrateHits + Tallies[W].SubstrateHits;
    for S := 0 to NumSpecies - 1 do
      for I := 0 to AShared.NumCells - 1 do
        AMerged.FluxBySpecies[S][I] := AMerged.FluxBySpecies[S][I] + Tallies[W].FluxBySpecies[S][I];

    for S := 0 to NumBatchSrc - 1 do
      for I := 0 to AShared.NumCells - 1 do
        AMerged.SourceMetalFlux[S][I] := AMerged.SourceMetalFlux[S][I] + Tallies[W].SourceMetalFlux[S][I];

    if AShared.IncludeResputtering then
      for I := 0 to AShared.NumCells - 1 do
        AMerged.ResputterFlux[I] := AMerged.ResputterFlux[I] + Tallies[W].ResputterFlux[I];

    for I := 0 to AShared.NumCells - 1 do
    begin
      AMerged.SumFluxAll[I] := AMerged.SumFluxAll[I] + Tallies[W].SumFluxAll[I];
      AMerged.SumEnergyFlux[I] := AMerged.SumEnergyFlux[I] + Tallies[W].SumEnergyFlux[I];
      AMerged.SumPolarFlux[I] := AMerged.SumPolarFlux[I] + Tallies[W].SumPolarFlux[I];
      AMerged.SumMomentumFlux[I] := AMerged.SumMomentumFlux[I] + Tallies[W].SumMomentumFlux[I];
    end;

    for P := 0 to NumProbes - 1 do
      for S := 0 to NumSpecies - 1 do
      begin
        AMerged.ProbeFlux[P][S] := AMerged.ProbeFlux[P][S] + Tallies[W].ProbeFlux[P][S];
        AMerged.ProbeEnergyFlux[P][S] := AMerged.ProbeEnergyFlux[P][S] + Tallies[W].ProbeEnergyFlux[P][S];
        AMerged.ProbePolarFlux[P][S] := AMerged.ProbePolarFlux[P][S] + Tallies[W].ProbePolarFlux[P][S];
        for I := 0 to PROBE_TOTAL_BINS - 1 do
          AMerged.ProbeCounts[P][S][I] := AMerged.ProbeCounts[P][S][I] + Tallies[W].ProbeCounts[P][S][I];
      end;
  end;

  if AShared.RecordBladePackets then
  begin
    TotalPackets := 0;
    for W := 0 to WorkerCount - 1 do
      TotalPackets := TotalPackets + Tallies[W].BladePacketCount;
    SetLength(AMerged.BladePackets, TotalPackets);
    AMerged.BladePacketCount := TotalPackets;
    Offset := 0;
    for W := 0 to WorkerCount - 1 do
    begin
      if Tallies[W].BladePacketCount > 0 then
      begin
        Move(Tallies[W].BladePackets[0], AMerged.BladePackets[Offset],
          Tallies[W].BladePacketCount * SizeOf(TBladePlanePacket));
        Offset := Offset + Tallies[W].BladePacketCount;
      end;
    end;
  end;

  if AShared.RecordMaskPackets then
  begin
    TotalPackets := 0;
    AMerged.MaskCrossingOverflow := 0;
    AMerged.MaskDepositHits := 0;
    for W := 0 to WorkerCount - 1 do
    begin
      TotalPackets := TotalPackets + Tallies[W].MaskPacketCount;
      AMerged.MaskCrossingOverflow := AMerged.MaskCrossingOverflow + Tallies[W].MaskCrossingOverflow;
      AMerged.MaskDepositHits := AMerged.MaskDepositHits + Tallies[W].MaskDepositHits;
    end;
    SetLength(AMerged.MaskPackets, TotalPackets);
    AMerged.MaskPacketCount := TotalPackets;
    Offset := 0;
    for W := 0 to WorkerCount - 1 do
    begin
      if Tallies[W].MaskPacketCount > 0 then
      begin
        Move(Tallies[W].MaskPackets[0], AMerged.MaskPackets[Offset],
          Tallies[W].MaskPacketCount * SizeOf(TMaskHitPacket));
        Offset := Offset + Tallies[W].MaskPacketCount;
      end;
    end;
  end;
end;

procedure ComputeRossnagelProfile(var AShared: TTransportShared;
  const AEnergyLossEvPerS: array of Double; ARarefactionAlpha: Double);
const
  KAPPA_GAS_W_MK = 0.018;
var
  I, Pass: Integer;
  DzM, PowerW, DeltaTLin, Ratio: Double;
  RawT, TmpT: array[0..NUM_Z_SLICES - 1] of Double;
begin
  DzM := (AShared.ZRefMm / NUM_Z_SLICES) * 1.0e-3;
  if DzM <= 0.0 then
    DzM := 1.0e-3;

  for I := 0 to NUM_Z_SLICES - 1 do
  begin
    PowerW := Max(0.0, AEnergyLossEvPerS[I]) * E_CHARGE_C;
    DeltaTLin := PowerW / (4.0 * Pi * KAPPA_GAS_W_MK * DzM);
    Ratio := 1.0 + 1.75 * ARarefactionAlpha * (DeltaTLin / AShared.GasTempK);
    if Ratio < 1.0 then
      Ratio := 1.0;
    RawT[I] := EnsureRange(AShared.GasTempK * Power(Ratio, 1.0 / 1.75),
      AShared.GasTempK, 5000.0);
  end;

  for Pass := 1 to 2 do
  begin
    for I := 0 to NUM_Z_SLICES - 1 do
    begin
      if I = 0 then
        TmpT[I] := 0.75 * RawT[0] + 0.25 * RawT[1]
      else if I = NUM_Z_SLICES - 1 then
        TmpT[I] := 0.25 * RawT[NUM_Z_SLICES - 2] + 0.75 * RawT[NUM_Z_SLICES - 1]
      else
        TmpT[I] := 0.25 * RawT[I - 1] + 0.5 * RawT[I] + 0.25 * RawT[I + 1];
    end;
    for I := 0 to NUM_Z_SLICES - 1 do
      RawT[I] := TmpT[I];
  end;

  for I := 0 to NUM_Z_SLICES - 1 do
    AShared.GasTempSlices[I] := Max(AShared.GasTempK, RawT[I]);

  Ratio := AShared.GasTempK;
  for I := 0 to NUM_Z_SLICES - 1 do
    if AShared.GasTempSlices[I] > Ratio then
      Ratio := AShared.GasTempSlices[I];
  Ratio := Sqrt(Ratio / AShared.GasTempK);
  for I := 0 to NUM_GAS - 1 do
    AShared.GasSigmaVBase[I] := AShared.GasSigmaVAtT0[I] * Ratio;
end;

procedure AzimuthallyAverageGrid(var AGrid: TArray<Double>; ANx, ANy: Integer;
  AWidthXMm, AWidthYMm: Double; ATotalHits: Double);
const
  EVAL_STEPS = 64;
  MIN_WIN_FRAC = 0.015;
  MAX_WIN_FRAC = 0.85;
  MAX_H_FRAC = 1.05;
  TARGET_EFF_HITS = 16000.0;
  MIN_WIN_NODES = 3;
  MAX_EXPAND_ITERS = 12;
var
  NumCells, NumBins, I, Ix, Iy, B, M, E, K, Iter, Center, Lo, Hi, Idx0, Idx1: Integer;
  SumBefore, SumAfter, MinSrc, MaxSrc, Scale, WinFrac, MaxH: Double;
  HalfWx, HalfWy, Dx, Dy, UMax, Xc, Yc, U, TargetEffCells: Double;
  Ue, BestDist, Dist, DistLo, DistHi, AccW, H, T, OneMinus, W, Du: Double;
  S0, S1, S2, Sy0, Sy1, Det, VarSum, Coeff, EffCells, Val, Pos, Frac: Double;
  UseLinear: Boolean;
  BinSumU, BinSumV, BinCount: TArray<Double>;
  NodeU, NodeV, NodeW: TArray<Double>;
  EvalV: array[0..EVAL_STEPS] of Double;
begin
  if (ANx <= 0) or (ANy <= 0) or (AWidthXMm <= 0.0) or (AWidthYMm <= 0.0) then
    Exit;
  NumCells := ANx * ANy;
  if Length(AGrid) <> NumCells then
    Exit;

  SumBefore := 0.0;
  MinSrc := AGrid[0];
  MaxSrc := AGrid[0];
  for I := 0 to NumCells - 1 do
  begin
    Val := AGrid[I];
    SumBefore := SumBefore + Val;
    if Val < MinSrc then MinSrc := Val;
    if Val > MaxSrc then MaxSrc := Val;
  end;
  if MaxSrc = MinSrc then
    Exit;

  HalfWx := 0.5 * AWidthXMm;
  HalfWy := 0.5 * AWidthYMm;
  Dx := AWidthXMm / ANx;
  Dy := AWidthYMm / ANy;
  UMax := HalfWx * HalfWx + HalfWy * HalfWy;
  if UMax <= 0.0 then
    Exit;

  NumBins := EnsureRange(Max(ANx, ANy), 16, 64);
  SetLength(BinSumU, NumBins);
  SetLength(BinSumV, NumBins);
  SetLength(BinCount, NumBins);

  for Iy := 0 to ANy - 1 do
  begin
    Yc := -HalfWy + (Iy + 0.5) * Dy;
    for Ix := 0 to ANx - 1 do
    begin
      Xc := -HalfWx + (Ix + 0.5) * Dx;
      U := Xc * Xc + Yc * Yc;
      B := Floor((U / UMax) * NumBins);
      if B < 0 then B := 0
      else if B >= NumBins then B := NumBins - 1;
      BinSumU[B] := BinSumU[B] + U;
      BinSumV[B] := BinSumV[B] + AGrid[Iy * ANx + Ix];
      BinCount[B] := BinCount[B] + 1.0;
    end;
  end;

  SetLength(NodeU, NumBins);
  SetLength(NodeV, NumBins);
  SetLength(NodeW, NumBins);
  M := 0;
  for B := 0 to NumBins - 1 do
    if BinCount[B] > 0.0 then
    begin
      NodeU[M] := BinSumU[B] / BinCount[B];
      NodeV[M] := BinSumV[B] / BinCount[B];
      NodeW[M] := BinCount[B];
      Inc(M);
    end;

  if M = 0 then
    Exit;
  if M = 1 then
  begin
    for I := 0 to NumCells - 1 do
      AGrid[I] := NodeV[0];
    Exit;
  end;

  if ATotalHits > 0.0 then
    WinFrac := EnsureRange(Max(TARGET_EFF_HITS / ATotalHits, 0.85 * Power(ATotalHits, -0.2)),
      MIN_WIN_FRAC, MAX_WIN_FRAC)
  else
    WinFrac := MIN_WIN_FRAC;
  TargetEffCells := Max(12.0, WinFrac * NumCells);
  MaxH := MAX_H_FRAC * UMax;

  for E := 0 to EVAL_STEPS do
  begin
    Ue := (E / EVAL_STEPS) * UMax;
    Center := 0;
    BestDist := Abs(NodeU[0] - Ue);
    for K := 1 to M - 1 do
    begin
      Dist := Abs(NodeU[K] - Ue);
      if Dist < BestDist then
      begin
        BestDist := Dist;
        Center := K;
      end;
    end;

    Lo := Center;
    Hi := Center;
    AccW := NodeW[Center];
    while ((AccW < TargetEffCells) or ((Hi - Lo + 1) < MIN_WIN_NODES)) and
          ((Lo > 0) or (Hi < M - 1)) do
    begin
      if Lo <= 0 then
      begin
        Inc(Hi);
        AccW := AccW + NodeW[Hi];
      end
      else if Hi >= M - 1 then
      begin
        Dec(Lo);
        AccW := AccW + NodeW[Lo];
      end
      else
      begin
        DistLo := Abs(Ue - NodeU[Lo - 1]);
        DistHi := Abs(NodeU[Hi + 1] - Ue);
        if DistLo <= DistHi then
        begin
          Dec(Lo);
          AccW := AccW + NodeW[Lo];
        end
        else
        begin
          Inc(Hi);
          AccW := AccW + NodeW[Hi];
        end;
      end;
    end;

    H := Min(MaxH, Max(Max(Abs(Ue - NodeU[Lo]), Abs(NodeU[Hi] - Ue)) * 1.25, WinFrac * UMax));
    for Iter := 0 to MAX_EXPAND_ITERS - 1 do
    begin
      S0 := 0.0;
      S1 := 0.0;
      S2 := 0.0;
      Sy0 := 0.0;
      Sy1 := 0.0;
      for K := 0 to M - 1 do
      begin
        Dist := Abs(NodeU[K] - Ue);
        if Dist < H then
        begin
          T := Dist / H;
          OneMinus := 1.0 - T * T * T;
          W := NodeW[K] * OneMinus * OneMinus * OneMinus;
          Du := NodeU[K] - Ue;
          S0 := S0 + W;
          S1 := S1 + W * Du;
          S2 := S2 + W * Du * Du;
          Sy0 := Sy0 + W * NodeV[K];
          Sy1 := Sy1 + W * Du * NodeV[K];
        end;
      end;

      Det := S0 * S2 - S1 * S1;
      UseLinear := (S0 > 0.0) and (Det > 1.0e-6 * S0 * S2);
      VarSum := 0.0;
      for K := 0 to M - 1 do
      begin
        Dist := Abs(NodeU[K] - Ue);
        if Dist < H then
        begin
          T := Dist / H;
          OneMinus := 1.0 - T * T * T;
          W := NodeW[K] * OneMinus * OneMinus * OneMinus;
          Du := NodeU[K] - Ue;
          if UseLinear then
            Coeff := (W * (S2 - S1 * Du)) / Det
          else if S0 > 0.0 then
            Coeff := W / S0
          else
            Coeff := 0.0;
          VarSum := VarSum + (Coeff * Coeff) / NodeW[K];
        end;
      end;
      if VarSum > 0.0 then
        EffCells := 1.0 / VarSum
      else
        EffCells := 0.0;
      if (EffCells >= TargetEffCells) or (H >= MaxH - 1.0e-12) then
        Break;
      H := Min(MaxH, H * 1.45);
    end;

    if UseLinear then
      Val := (S2 * Sy0 - S1 * Sy1) / Det
    else if S0 > 0.0 then
      Val := Sy0 / S0
    else
      Val := NodeV[Center];

    if (MinSrc >= 0.0) and (Val < 0.0) then
      Val := 0.0;
    EvalV[E] := Val;
  end;

  SumAfter := 0.0;
  for Iy := 0 to ANy - 1 do
  begin
    Yc := -HalfWy + (Iy + 0.5) * Dy;
    for Ix := 0 to ANx - 1 do
    begin
      Xc := -HalfWx + (Ix + 0.5) * Dx;
      U := Xc * Xc + Yc * Yc;
      Pos := EnsureRange((U / UMax) * EVAL_STEPS, 0.0, EVAL_STEPS);
      Idx0 := Floor(Pos);
      if Idx0 >= EVAL_STEPS then
        Val := EvalV[EVAL_STEPS]
      else
      begin
        Idx1 := Idx0 + 1;
        Frac := Pos - Idx0;
        Val := EvalV[Idx0] * (1.0 - Frac) + EvalV[Idx1] * Frac;
      end;
      AGrid[Iy * ANx + Ix] := Val;
      SumAfter := SumAfter + Val;
    end;
  end;

  if (MinSrc >= 0.0) and (SumBefore > 0.0) and (SumAfter > 0.0) then
  begin
    Scale := SumBefore / SumAfter;
    for I := 0 to NumCells - 1 do
      AGrid[I] := AGrid[I] * Scale;
  end;
end;

type
  TWhittakerCholesky = record
    L0, L1, L2: TArray<Double>;
  end;

function BuildWhittakerCholesky(AN: Integer; ALambda: Double): TWhittakerCholesky;
var
  D0, D1, D2: TArray<Double>;
  I: Integer;
  S, S1: Double;
begin
  SetLength(D0, AN);
  SetLength(D1, AN);
  SetLength(D2, AN);
  for I := 0 to AN - 1 do
  begin
    D0[I] := 1.0;
    D1[I] := 0.0;
    D2[I] := 0.0;
  end;
  for I := 1 to AN - 2 do
  begin
    D0[I - 1] := D0[I - 1] + ALambda;
    D0[I] := D0[I] + 4.0 * ALambda;
    D0[I + 1] := D0[I + 1] + ALambda;
    D1[I - 1] := D1[I - 1] - 2.0 * ALambda;
    D1[I] := D1[I] - 2.0 * ALambda;
    D2[I - 1] := D2[I - 1] + ALambda;
  end;

  SetLength(Result.L0, AN);
  SetLength(Result.L1, AN);
  SetLength(Result.L2, AN);
  for I := 0 to AN - 1 do
  begin
    S := D0[I];
    if I >= 1 then
      S := S - Result.L1[I - 1] * Result.L1[I - 1];
    if I >= 2 then
      S := S - Result.L2[I - 2] * Result.L2[I - 2];
    if S < 1.0e-18 then
      S := 1.0e-18;
    Result.L0[I] := Sqrt(S);

    if I + 1 < AN then
    begin
      S1 := D1[I];
      if I >= 1 then
        S1 := S1 - Result.L1[I - 1] * Result.L2[I - 1];
      Result.L1[I] := S1 / Result.L0[I];
    end
    else
      Result.L1[I] := 0.0;

    if I + 2 < AN then
      Result.L2[I] := D2[I] / Result.L0[I]
    else
      Result.L2[I] := 0.0;
  end;
end;

procedure SolveWhittaker1D(const AChol: TWhittakerCholesky;
  const AIn: TArray<Double>; var AOut: TArray<Double>; AN: Integer; AClampZero: Boolean);
var
  I: Integer;
  V: Double;
begin
  for I := 0 to AN - 1 do
  begin
    V := AIn[I];
    if I >= 1 then
      V := V - AChol.L1[I - 1] * AOut[I - 1];
    if I >= 2 then
      V := V - AChol.L2[I - 2] * AOut[I - 2];
    AOut[I] := V / AChol.L0[I];
  end;

  for I := AN - 1 downto 0 do
  begin
    V := AOut[I];
    if I + 1 < AN then
      V := V - AChol.L1[I] * AOut[I + 1];
    if I + 2 < AN then
      V := V - AChol.L2[I] * AOut[I + 2];
    V := V / AChol.L0[I];
    if AClampZero and (V < 0.0) then
      V := 0.0;
    AOut[I] := V;
  end;
end;

function IsAxisymmetricStaticBatch(const AGeometry: TChamberGeometry;
  const APoses: TArray<TSourcePose>): Boolean;
var
  I: Integer;
begin
  if AGeometry.BladeEnabled or AGeometry.CarouselEnabled or
     (Length(AGeometry.Masks) > 0) or
     (AGeometry.ShutterModel = shmRotaryAperture) or (Length(APoses) = 0) then
    Exit(False);
  for I := 0 to High(APoses) do
    if (Abs(APoses[I].CenterXMm) > 1.0e-6) or
       (Abs(APoses[I].CenterYMm) > 1.0e-6) or
       (Abs(APoses[I].TiltThetaRad) > 1.0e-6) then
      Exit(False);
  Result := True;
end;

procedure SmoothStaticGridAdaptive(var AGrid: TArray<Double>; ANx, ANy: Integer;
  AHitsPerCell: Double; ATargetCellHits: Double = 80.0);
const
  WHITTAKER_NEFF_COEFF = 1.8856180831641267;
  MAX_LAMBDA = 1.0e9;
var
  NumCells, I, Ix, Iy: Integer;
  SumBefore, SumAfter, MinSrc, MaxSrc, MaxFrac, Neff1D, NeffX, NeffY: Double;
  LamX, LamY, Val, Scale: Double;
  ClampZero: Boolean;
  CholX, CholY: TWhittakerCholesky;
  LineIn, LineOut, Tmp: TArray<Double>;
begin
  if (ANx < 3) or (ANy < 3) or (AHitsPerCell <= 0.0) or (ATargetCellHits <= 0.0) or (AHitsPerCell >= ATargetCellHits) then
    Exit;
  NumCells := ANx * ANy;
  if Length(AGrid) <> NumCells then
    Exit;

  SumBefore := 0.0;
  MinSrc := AGrid[0];
  MaxSrc := AGrid[0];
  for I := 0 to NumCells - 1 do
  begin
    Val := AGrid[I];
    SumBefore := SumBefore + Val;
    if Val < MinSrc then MinSrc := Val;
    if Val > MaxSrc then MaxSrc := Val;
  end;
  if MaxSrc = MinSrc then
    Exit;

  ClampZero := MinSrc >= 0.0;
  if ATargetCellHits > 200.0 then
    MaxFrac := 0.40
  else
    MaxFrac := 0.25;

  Neff1D := Sqrt(ATargetCellHits / AHitsPerCell);
  NeffX := EnsureRange(Neff1D, 1.5, Max(2.0, MaxFrac * ANx));
  NeffY := EnsureRange(Neff1D, 1.5, Max(2.0, MaxFrac * ANy));
  LamX := Min(MAX_LAMBDA, Power(NeffX / WHITTAKER_NEFF_COEFF, 4.0));
  LamY := Min(MAX_LAMBDA, Power(NeffY / WHITTAKER_NEFF_COEFF, 4.0));

  CholX := BuildWhittakerCholesky(ANx, LamX);
  CholY := BuildWhittakerCholesky(ANy, LamY);

  SetLength(Tmp, NumCells);
  SetLength(LineIn, ANx);
  SetLength(LineOut, ANx);
  for Iy := 0 to ANy - 1 do
  begin
    for Ix := 0 to ANx - 1 do
      LineIn[Ix] := AGrid[Iy * ANx + Ix];
    SolveWhittaker1D(CholX, LineIn, LineOut, ANx, ClampZero);
    for Ix := 0 to ANx - 1 do
      Tmp[Iy * ANx + Ix] := LineOut[Ix];
  end;

  SetLength(LineIn, ANy);
  SetLength(LineOut, ANy);
  SumAfter := 0.0;
  for Ix := 0 to ANx - 1 do
  begin
    for Iy := 0 to ANy - 1 do
      LineIn[Iy] := Tmp[Iy * ANx + Ix];
    SolveWhittaker1D(CholY, LineIn, LineOut, ANy, ClampZero);
    for Iy := 0 to ANy - 1 do
    begin
      Val := LineOut[Iy];
      AGrid[Iy * ANx + Ix] := Val;
      SumAfter := SumAfter + Val;
    end;
  end;

  if ClampZero and (SumBefore > 0.0) and (SumAfter > 0.0) then
  begin
    Scale := SumBefore / SumAfter;
    for I := 0 to NumCells - 1 do
      AGrid[I] := AGrid[I] * Scale;
  end;
end;

function PrepareSource(ABatchIdx: Integer; const ASrcCfg: TSourceConfig;
  const AConfig: TTransportConfig; var ASpecies: TArray<TSpeciesInfo>): TPreparedSource;
var
  I, ChCount, SIdx, StripIdx: Integer;
  Mat: TMaterialEntry;
  VmM, VmO, VmN, StoichO, StoichN, AlphaO, AlphaN, AtomVolM, MetalFrac: Double;
  TotalRate, Acc: Double;
begin
  Result := Default(TPreparedSource);
  Result.BatchIdx := ABatchIdx;
  Result.Config := ASrcCfg;
  Mat := ASrcCfg.Material;

  Result.Rates := ComputeTargetEmissionRates(Mat, ASrcCfg.BergState,
    ASrcCfg.IonCurrentA, AConfig.PressureArPa, ASrcCfg.NegIonYieldOverride);

  MetalFrac := CompoundDepositingMetalFraction(Mat);
  VmM := (Mat.MassAmu / Max(0.01, Mat.DensityGcm3)) / MetalFrac;
  if (Mat.Oxide.MetalStoichX > 0.0) and (Mat.Oxide.ReactiveStoichY > 0.0) and
     (Mat.Oxide.DensityGcm3 > 0.0) then
  begin
    StoichO := Mat.Oxide.ReactiveStoichY / Mat.Oxide.MetalStoichX;
    VmO := (Mat.MassAmu + StoichO * MASS_O_AMU) / Mat.Oxide.DensityGcm3;
    AlphaO := Mat.Oxide.AlphaWall;
    if AlphaO <= 0.0 then
      AlphaO := 0.5;
  end
  else
  begin
    StoichO := 0.0;
    VmO := VmM;
    AlphaO := 0.0;
  end;

  if (Mat.Nitride.MetalStoichX > 0.0) and (Mat.Nitride.ReactiveStoichY > 0.0) and
     (Mat.Nitride.DensityGcm3 > 0.0) then
  begin
    StoichN := Mat.Nitride.ReactiveStoichY / Mat.Nitride.MetalStoichX;
    VmN := (Mat.MassAmu + StoichN * MASS_N_AMU) / Mat.Nitride.DensityGcm3;
    AlphaN := Mat.Nitride.AlphaWall;
    if AlphaN <= 0.0 then
      AlphaN := 0.5;
  end
  else
  begin
    StoichN := 0.0;
    VmN := VmM;
    AlphaN := 0.0;
  end;

  Result.VmMetalCm3Mol := VmM;
  Result.VmOxideCm3Mol := VmO;
  Result.VmNitrideCm3Mol := VmN;
  Result.StoichRatioO := StoichO;
  Result.StoichRatioN := StoichN;
  Result.AlphaWallO := AlphaO;
  Result.AlphaWallN := AlphaN;
  Result.FilmZ := Max(1, Mat.AtomicNumberZ);
  Result.FilmMassAmu := Max(1.0, Mat.MassAmu);
  Result.FilmUsEv := Max(1.0, Mat.SurfaceBindingEv);
  Result.CompoundMetalFrac := MetalFrac;

  AtomVolM := (VmM / AVOGADRO) * 1.0e10;

  SetLength(Result.Channels, Length(Result.Rates.SputteredRatesPerS) + 5);
  ChCount := 0;

  for I := 0 to High(Result.Rates.SputteredRatesPerS) do
  begin
    if Result.Rates.SputteredRatesPerS[I].FluxPerS <= 0.0 then
      Continue;
    if (ASrcCfg.Pose.Kind = pskEvaporator) and
       (SameText(Result.Rates.SputteredRatesPerS[I].SpeciesName, 'O') or
        SameText(Result.Rates.SputteredRatesPerS[I].SpeciesName, 'N')) then
      Continue;

    SIdx := FindOrAddSpecies(ASpecies,
      Result.Rates.SputteredRatesPerS[I].SpeciesName,
      Result.Rates.SputteredRatesPerS[I].Kind,
      Result.Rates.SputteredRatesPerS[I].AtomicNumberZ,
      Result.Rates.SputteredRatesPerS[I].MassAmu,
      Result.Rates.SputteredRatesPerS[I].ChargeSign);

    Result.Channels[ChCount].SpeciesIdx := SIdx;
    Result.Channels[ChCount].Kind := Result.Rates.SputteredRatesPerS[I].Kind;
    Result.Channels[ChCount].SpeciesName := Result.Rates.SputteredRatesPerS[I].SpeciesName;
    Result.Channels[ChCount].RatePerS := Result.Rates.SputteredRatesPerS[I].FluxPerS;
    Result.Channels[ChCount].IsDepositingMetal := ASpecies[SIdx].IsDepositingMetal;
    if ASpecies[SIdx].IsDepositingMetal then
      Result.Channels[ChCount].AtomVolAngstromMm2 := AtomVolM
    else
      Result.Channels[ChCount].AtomVolAngstromMm2 := 0.0;
    Inc(ChCount);
  end;

  if ASrcCfg.Pose.Kind = pskMagnetron then
  begin
    if (Result.Rates.ReflectedArRatePerS > 0.0) and (AConfig.PressureArPa > 0.0) then
    begin
      SIdx := FindOrAddSpecies(ASpecies, 'Ar', skReflectedGas, Z_AR, 39.948, 0);
      Result.Channels[ChCount].SpeciesIdx := SIdx;
      Result.Channels[ChCount].Kind := skReflectedGas;
      Result.Channels[ChCount].SpeciesName := 'Ar';
      Result.Channels[ChCount].RatePerS := Result.Rates.ReflectedArRatePerS;
      Result.Channels[ChCount].IsDepositingMetal := False;
      Result.Channels[ChCount].AtomVolAngstromMm2 := 0.0;
      Inc(ChCount);
    end;

    if (Result.Rates.ReflectedORatePerS > 0.0) and
       ((AConfig.PressureO2Pa > 0.0) or (ASrcCfg.BergState.PartialPressureO2Pa > 0.0)) then
    begin
      SIdx := FindOrAddSpecies(ASpecies, 'O', skReflectedGas, Z_O, MASS_O_AMU, 0);
      Result.Channels[ChCount].SpeciesIdx := SIdx;
      Result.Channels[ChCount].Kind := skReflectedGas;
      Result.Channels[ChCount].SpeciesName := 'O';
      Result.Channels[ChCount].RatePerS := Result.Rates.ReflectedORatePerS;
      Result.Channels[ChCount].IsDepositingMetal := False;
      Result.Channels[ChCount].AtomVolAngstromMm2 := 0.0;
      Inc(ChCount);
    end;

    if (Result.Rates.ReflectedNRatePerS > 0.0) and
       ((AConfig.PressureN2Pa > 0.0) or (ASrcCfg.BergState.PartialPressureN2Pa > 0.0)) then
    begin
      SIdx := FindOrAddSpecies(ASpecies, 'N', skReflectedGas, Z_N, MASS_N_AMU, 0);
      Result.Channels[ChCount].SpeciesIdx := SIdx;
      Result.Channels[ChCount].Kind := skReflectedGas;
      Result.Channels[ChCount].SpeciesName := 'N';
      Result.Channels[ChCount].RatePerS := Result.Rates.ReflectedNRatePerS;
      Result.Channels[ChCount].IsDepositingMetal := False;
      Result.Channels[ChCount].AtomVolAngstromMm2 := 0.0;
      Inc(ChCount);
    end;

    if (Result.Rates.NegIonRatePerS > 0.0) and
       (SameText(Result.Rates.NegIonSpecies, 'O-') or SameText(Result.Rates.NegIonSpecies, 'CN-')) then
    begin
      SIdx := FindOrAddSpecies(ASpecies, Result.Rates.NegIonSpecies, skNegativeIon,
        Result.Rates.NegIonAtomicNumberZ, Result.Rates.NegIonMassAmu, -1);
      if SameText(Result.Rates.NegIonSpecies, 'O-') then
        StripIdx := FindOrAddSpecies(ASpecies, 'O', skCxNeutral, Z_O, MASS_O_AMU, 0)
      else
        StripIdx := FindOrAddSpecies(ASpecies, 'CN', skCxNeutral, Z_CN, MASS_CN_AMU, 0);
      ASpecies[SIdx].StrippedSpeciesIdx := StripIdx;

      Result.Channels[ChCount].SpeciesIdx := SIdx;
      Result.Channels[ChCount].Kind := skNegativeIon;
      Result.Channels[ChCount].SpeciesName := Result.Rates.NegIonSpecies;
      Result.Channels[ChCount].RatePerS := Result.Rates.NegIonRatePerS;
      Result.Channels[ChCount].IsDepositingMetal := False;
      Result.Channels[ChCount].AtomVolAngstromMm2 := 0.0;
      Inc(ChCount);
    end;

    if (Result.Rates.SecondaryNegIonRatePerS > 0.0) and
       (SameText(Result.Rates.SecondaryNegIonSpecies, 'O-') or
        SameText(Result.Rates.SecondaryNegIonSpecies, 'CN-')) then
    begin
      SIdx := FindOrAddSpecies(ASpecies, Result.Rates.SecondaryNegIonSpecies, skNegativeIon,
        Result.Rates.SecondaryNegIonAtomicNumberZ, Result.Rates.SecondaryNegIonMassAmu, -1);
      if SameText(Result.Rates.SecondaryNegIonSpecies, 'O-') then
        StripIdx := FindOrAddSpecies(ASpecies, 'O', skCxNeutral, Z_O, MASS_O_AMU, 0)
      else
        StripIdx := FindOrAddSpecies(ASpecies, 'CN', skCxNeutral, Z_CN, MASS_CN_AMU, 0);
      ASpecies[SIdx].StrippedSpeciesIdx := StripIdx;

      Result.Channels[ChCount].SpeciesIdx := SIdx;
      Result.Channels[ChCount].Kind := skNegativeIon;
      Result.Channels[ChCount].SpeciesName := Result.Rates.SecondaryNegIonSpecies;
      Result.Channels[ChCount].RatePerS := Result.Rates.SecondaryNegIonRatePerS;
      Result.Channels[ChCount].IsDepositingMetal := False;
      Result.Channels[ChCount].AtomVolAngstromMm2 := 0.0;
      Inc(ChCount);
    end;
  end;

  SetLength(Result.Channels, ChCount);
  TotalRate := 0.0;
  for I := 0 to ChCount - 1 do
    TotalRate := TotalRate + Result.Channels[I].RatePerS;
  Result.TotalRatePerS := TotalRate;

  if TotalRate > 0.0 then
  begin
    Acc := 0.0;
    for I := 0 to ChCount - 1 do
    begin
      Acc := Acc + Result.Channels[I].RatePerS / TotalRate;
      Result.Channels[I].CumProb := Acc;
    end;
    Result.Channels[ChCount - 1].CumProb := 1.0;
  end;
end;

function RunTransportMC(const AConfig: TTransportConfig): TTransportResult;
var
  Stopwatch: TStopwatch;
  GridNx, GridNy, NumCells, NumThreads, NumProbes: Integer;
  GasTempK, ChiMinDeg, DepTimeSec: Double;
  PAr, PO2, PN2, TotalGasP: Double;
  HasGas: Boolean;
  AllSpecies: TArray<TSpeciesInfo>;
  AllPrepared: TArray<TPreparedSource>;
  LutGroups: TArray<TLutGroup>;
  GasMix: TMultiGasMixture;
  GasActive: array[0..NUM_GAS - 1] of Boolean;
  GasNMax: array[0..NUM_GAS - 1] of Double;
  GasSigmaV: array[0..NUM_GAS - 1] of Double;
  TotalNMax: Double;
  I, J, G, S, P, BatchIdx, NumBatches, BatchStart, BatchEnd, NumSpecies: Integer;
  Shared: TTransportShared;
  Pass1Tally, BatchTally: TWorkerTally;
  Pass1Particles: Int64;
  WeightScale, CellAreaMm2, InvCellArea, ProbeAreaMm2: Double;
  GasFluxO2Mm2, GasFluxN2Mm2: Double;
  SumFluxAll, SumEnergyFlux, SumPolarFlux, SumMomentumFlux: TArray<Double>;
  AccDepFlux, AccThetaOWeighted, AccThetaNWeighted: TArray<Double>;
  BatchMetalTot, BatchOFlux, BatchNFlux, BatchRawResput, BatchResput, BatchCompMetalFrac, GrossMetal: Double;
  AlphaO, AlphaN: Double;
  SupplyO, SupplyN, DemandO, DemandN, RatioO, RatioN, ThetaO, ThetaN, ThetaM: Double;
  ScaleNet, VmEff, AtomVolEff, DeltaH, GrossDeltaH, LayerDeltaH, NetBatchMetal: Double;
  ExcessFilmThick, PriorFilm, ErodedPrior, RemSubFrac, RefE, YieldFilm, YieldSub, YieldRatio, SubEtchThick, TotalNegDelta: Double;
  PacketCount, NewPacketCount, Offset, K, Ix, Iy, CellIdx, SpIdx: Integer;
  CellHasFactor: TArray<Boolean>;
  CellThetaM, CellThetaO, CellThetaN, CellScaleNet: TArray<Double>;
  SpecVmM, SpecVmO, SpecVmN: TArray<Double>;
  SumFactorWeight, SumThetaM, SumThetaO, SumThetaN, SumScaleNet: Double;
  MeanThetaM, MeanThetaO, MeanThetaN, MeanScaleNet: Double;
  LocThetaM, LocThetaO, LocThetaN, LocScaleNet, PacketFactor: Double;
  GapZ, VzAbs, DtGap, XSub, YSub: Double;
  ProbeEdges: TProbeEdges;
  TotalProbeFlux, TotalProbeE, TotalProbePol: TArray<TArray<Double>>;
  TotalProbeCounts: TArray<TArray<TArray<Double>>>;
  MaxLiftZ, WeightedZ, WeightedM, WeightedUs, TotalRateAll: Double;
  EstBatchHits, HitsPerCell, StaticTargetHits: Double;
  BatchAxisymmetric, UseAzimuthal: Boolean;
  BatchStartPct, BatchEndPct, Pass1EndPct, Pass2StartPct, RarefPass: Integer;
  BatchLabel: string;
  Cancelled: Boolean;
  TotalLaunchedParticles: Int64;
  EffHitsPerCell, AvgHitsPerCell: Double;
  LastUseAzimuthal: Boolean;
  LastStaticTargetHits: Double;
begin
  Stopwatch := TStopwatch.StartNew;
  Result := Default(TTransportResult);
  Cancelled := False;
  TotalLaunchedParticles := 0;
  LastUseAzimuthal := False;
  LastStaticTargetHits := 0.0;

  if AConfig.Geometry.BladeEnabled and (AConfig.SubstrateMotion = smRotate) then
    raise EArgumentException.Create('Moving blade and substrate rotation are mutually interlocked');
  if AConfig.Geometry.BladeEnabled and AConfig.Geometry.CarouselEnabled then
    raise EArgumentException.Create('Linear blade and carousel holder are mutually interlocked');
  if Length(AConfig.Sources) = 0 then
    raise EArgumentException.Create('At least one source configuration is required');
  if AConfig.DepositionTimeSec < 0.0 then
    raise EArgumentOutOfRangeException.Create('DepositionTimeSec must be non-negative');

  GridNx := AConfig.GridNx;
  if GridNx <= 0 then
    GridNx := 64;
  GridNy := AConfig.GridNy;
  if GridNy <= 0 then
    GridNy := 64;
  if (Int64(GridNx) > 2048) or (Int64(GridNy) > 2048) or
     (Int64(GridNx) * Int64(GridNy) > 1000000) then
    raise EArgumentOutOfRangeException.Create('Grid dimensions exceed maximum supported size (2048x2048, 1M cells)');
  NumCells := GridNx * GridNy;

  GasTempK := AConfig.GasTempK;
  if GasTempK <= 0.0 then
    GasTempK := 300.0;
  ChiMinDeg := AConfig.ChiMinDeg;
  if ChiMinDeg <= 0.0 then
    ChiMinDeg := 1.0;
  DepTimeSec := AConfig.DepositionTimeSec;

  NumThreads := AConfig.NumThreads;
  if NumThreads <= 0 then
    NumThreads := Max(1, TThread.ProcessorCount);

  PAr := Max(0.0, AConfig.PressureArPa);
  PO2 := Max(0.0, AConfig.PressureO2Pa);
  PN2 := Max(0.0, AConfig.PressureN2Pa);
  TotalGasP := PAr + PO2 + PN2;
  HasGas := TotalGasP > 0.0;

  SetLength(AllSpecies, 0);
  SetLength(AllPrepared, Length(AConfig.Sources));
  for I := 0 to High(AConfig.Sources) do
    AllPrepared[I] := PrepareSource(I, AConfig.Sources[I], AConfig, AllSpecies);

  NumSpecies := Length(AllSpecies);
  SetLength(LutGroups, 0);
  GasMix := CreateMultiGasMixture(PAr, PO2, PN2, GasTempK);
  TotalNMax := 0.0;
  for G := 0 to NUM_GAS - 1 do
  begin
    GasNMax[G] := GasMix.PartialDensityMm3[G];
    GasActive[G] := GasNMax[G] > 0.0;
    GasSigmaV[G] := Sqrt((KB_SI * GasTempK) / (GasMix.GasMassAmu[G] * AMU_KG)) * 1.0e-3;
    TotalNMax := TotalNMax + GasNMax[G];
  end;

  if HasGas then
  begin
    for S := 0 to NumSpecies - 1 do
      AllSpecies[S].LutGroupIdx := FindOrAddLutGroup(LutGroups,
        AllSpecies[S].AtomicNumberZ, AllSpecies[S].MassAmu);

    for I := 0 to High(LutGroups) do
    begin
      for G := 0 to NUM_GAS - 1 do
      begin
        if GasActive[G] then
        begin
          LutGroups[I].Luts[G] := BuildScatteringLUT(
            LutGroups[I].AtomicNumberZ, LutGroups[I].MassAmu,
            GasMix.GasZ[G], GasMix.GasMassAmu[G],
            AConfig.Potential, ChiMinDeg);
          LutGroups[I].MuAmu[G] := (LutGroups[I].MassAmu * GasMix.GasMassAmu[G]) /
            (LutGroups[I].MassAmu + GasMix.GasMassAmu[G]);
          LutGroups[I].SigmaMaxMm2[G] := LutGroups[I].Luts[G].SigmaTotAtEnergyMm2(0.005);
        end;
      end;
    end;
  end;

  CellAreaMm2 := (AConfig.Geometry.SubstrateWidthXMm / GridNx) *
    (AConfig.Geometry.SubstrateWidthYMm / GridNy);
  if CellAreaMm2 <= 0.0 then
    raise EArgumentOutOfRangeException.Create('Substrate dimensions must be positive');
  InvCellArea := 1.0 / CellAreaMm2;

  Result.GridNx := GridNx;
  Result.GridNy := GridNy;
  SetLength(Result.SpeciesNames, NumSpecies);
  SetLength(Result.SpeciesKinds, NumSpecies);
  SetLength(Result.SpeciesMassesAmu, NumSpecies);
  SetLength(Result.SpeciesChargeSigns, NumSpecies);
  SetLength(Result.FluxBySpecies, NumSpecies);
  for S := 0 to NumSpecies - 1 do
  begin
    Result.SpeciesNames[S] := AllSpecies[S].Name;
    Result.SpeciesKinds[S] := AllSpecies[S].Kind;
    Result.SpeciesMassesAmu[S] := AllSpecies[S].MassAmu;
    Result.SpeciesChargeSigns[S] := AllSpecies[S].ChargeSign;
    SetLength(Result.FluxBySpecies[S], NumCells);
  end;

  SetLength(Result.ThicknessAngstrom, NumCells);
  SetLength(Result.SourceNames, Length(AConfig.Sources));
  SetLength(Result.SourceThicknessAngstrom, Length(AConfig.Sources));
  for I := 0 to High(AConfig.Sources) do
  begin
    Result.SourceNames[I] := AConfig.Sources[I].Material.Symbol;
    SetLength(Result.SourceThicknessAngstrom[I], NumCells);
  end;
  SetLength(Result.MeanEnergyEv, NumCells);
  SetLength(Result.MeanPolarRad, NumCells);
  SetLength(Result.DepEnergyPerAtomEv, NumCells);
  SetLength(Result.PeeningMomentumPStar, NumCells);
  SetLength(Result.SubstrateThetaO, NumCells);
  SetLength(Result.SubstrateThetaN, NumCells);
  SetLength(Result.GasTempProfileK, NUM_Z_SLICES);
  for I := 0 to NUM_Z_SLICES - 1 do
    Result.GasTempProfileK[I] := GasTempK;

  SetLength(SumFluxAll, NumCells);
  SetLength(SumEnergyFlux, NumCells);
  SetLength(SumPolarFlux, NumCells);
  SetLength(SumMomentumFlux, NumCells);
  SetLength(AccDepFlux, NumCells);
  SetLength(AccThetaOWeighted, NumCells);
  SetLength(AccThetaNWeighted, NumCells);
  if AConfig.RecordBladePackets or AConfig.RecordMaskPackets then
  begin
    SetLength(CellHasFactor, NumCells);
    SetLength(CellThetaM, NumCells);
    SetLength(CellThetaO, NumCells);
    SetLength(CellThetaN, NumCells);
    SetLength(CellScaleNet, NumCells);
    SetLength(SpecVmM, NumSpecies);
    SetLength(SpecVmO, NumSpecies);
    SetLength(SpecVmN, NumSpecies);
  end;

  NumProbes := Length(AConfig.MdProbes);
  ProbeEdges := BuildProbeEdges;
  if NumProbes > 0 then
  begin
    SetLength(TotalProbeFlux, NumProbes);
    SetLength(TotalProbeE, NumProbes);
    SetLength(TotalProbePol, NumProbes);
    SetLength(TotalProbeCounts, NumProbes);
    for P := 0 to NumProbes - 1 do
    begin
      SetLength(TotalProbeFlux[P], NumSpecies);
      SetLength(TotalProbeE[P], NumSpecies);
      SetLength(TotalProbePol[P], NumSpecies);
      SetLength(TotalProbeCounts[P], NumSpecies);
      for S := 0 to NumSpecies - 1 do
        SetLength(TotalProbeCounts[P][S], PROBE_TOTAL_BINS);
    end;
  end;

  if PO2 > 0.0 then
    GasFluxO2Mm2 := (PO2 / Sqrt(2.0 * Pi * MASS_O2_AMU * AMU_KG * KB_SI * GasTempK)) * 1.0e-6
  else
    GasFluxO2Mm2 := 0.0;

  if PN2 > 0.0 then
    GasFluxN2Mm2 := (PN2 / Sqrt(2.0 * Pi * MASS_N2_AMU * AMU_KG * KB_SI * GasTempK)) * 1.0e-6
  else
    GasFluxN2Mm2 := 0.0;

  if AConfig.SourceMode = srmCosputter then
    NumBatches := 1
  else
    NumBatches := Length(AllPrepared);

  for BatchIdx := 0 to NumBatches - 1 do
  begin
    if (AConfig.CancelFlag <> nil) and (TInterlocked.CompareExchange(AConfig.CancelFlag^, 0, 0) <> 0) then
    begin
      Cancelled := True;
      Break;
    end;

    BatchStartPct := (BatchIdx * 100) div Max(1, NumBatches);
    BatchEndPct := ((BatchIdx + 1) * 100) div Max(1, NumBatches);
    if AConfig.SourceMode = srmCosputter then
    begin
      BatchStart := 0;
      BatchEnd := High(AllPrepared);
      BatchLabel := 'Co-sputter';
    end
    else
    begin
      BatchStart := BatchIdx;
      BatchEnd := BatchIdx;
      BatchLabel := Format('Layer %d/%d (%s)',
        [BatchIdx + 1, NumBatches, AllPrepared[BatchIdx].Config.Material.Symbol]);
    end;

    Shared := Default(TTransportShared);
    Shared.Geometry := AConfig.Geometry;
    Shared.Geometry.SequentialSourceFilter := (AConfig.SourceMode = srmSequential);
    Shared.GridNx := GridNx;
    Shared.GridNy := GridNy;
    Shared.NumCells := NumCells;
    Shared.HalfWx := 0.5 * AConfig.Geometry.SubstrateWidthXMm;
    Shared.HalfWy := 0.5 * AConfig.Geometry.SubstrateWidthYMm;
    Shared.InvDx := GridNx / AConfig.Geometry.SubstrateWidthXMm;
    Shared.InvDy := GridNy / AConfig.Geometry.SubstrateWidthYMm;
    Shared.CellAreaMm2 := CellAreaMm2;
    Shared.DepositionTimeSec := DepTimeSec;
    Shared.SubstrateMotion := AConfig.SubstrateMotion;
    Shared.IncludeResputtering := AConfig.IncludeResputtering;
    Shared.RecordBladePackets := AConfig.RecordBladePackets;
    Shared.RecordMaskPackets := AConfig.RecordMaskPackets;
    if AConfig.MaxMaskPackets > 0 then
      Shared.MaxMaskPacketsPerSrc := Max(1024, AConfig.MaxMaskPackets div Max(1, Length(AConfig.Sources)))
    else
      Shared.MaxMaskPacketsPerSrc := Max(1024, DEFAULT_MAX_MASK_PACKETS div Max(1, Length(AConfig.Sources)));
    Shared.UseTimeSlicedBlade := AConfig.UseTimeSlicedBlade;
    Shared.BladeTrajectory := AConfig.BladeTrajectory;
    Shared.ShutterTrajectory := AConfig.ShutterTrajectory;
    Shared.HolderTrajectory := AConfig.HolderTrajectory;
    Shared.HasShutterTraj := (Length(AConfig.ShutterTrajectory.TimesSec) >= 1) and
      (Length(AConfig.ShutterTrajectory.AnglesDeg) >= 1);
    Shared.HasHolderTraj := (Length(AConfig.HolderTrajectory.TimesSec) >= 1) and
      (Length(AConfig.HolderTrajectory.AnglesDeg) >= 1);
    SetLength(Shared.AllSourcePoses, Length(AConfig.Sources));
    for I := 0 to High(AConfig.Sources) do
      Shared.AllSourcePoses[I] := AConfig.Sources[I].Pose;
    if (Length(AConfig.BladeTrajectory.TimesSec) >= 2) and
       (Length(AConfig.BladeTrajectory.BladePosXMm) >= 2) and
       (AConfig.BladeTrajectory.TimesSec[Min(High(AConfig.BladeTrajectory.TimesSec),
         High(AConfig.BladeTrajectory.BladePosXMm))] > AConfig.BladeTrajectory.TimesSec[0]) then
    begin
      Shared.TrajHasSpan := True;
      Shared.TrajT0 := AConfig.BladeTrajectory.TimesSec[0];
      Shared.TrajDt := AConfig.BladeTrajectory.TimesSec[Min(High(AConfig.BladeTrajectory.TimesSec),
        High(AConfig.BladeTrajectory.BladePosXMm))] - Shared.TrajT0;
    end;
    Shared.BladeMarginX := Shared.HalfWx + Max(10.0, 50.0 * Max(0.0, AConfig.Geometry.BladeGapZMm));
    Shared.BladeMarginY := Shared.HalfWy + Max(10.0, 50.0 * Max(0.0, AConfig.Geometry.BladeGapZMm));
    Shared.HasGas := HasGas;
    Shared.GasTempK := GasTempK;
    Shared.GasMixture := GasMix;
    for G := 0 to NUM_GAS - 1 do
    begin
      Shared.GasActive[G] := GasActive[G];
      Shared.GasNMaxMm3[G] := GasNMax[G];
      Shared.GasSigmaVAtT0[G] := GasSigmaV[G];
      Shared.GasSigmaVBase[G] := GasSigmaV[G];
    end;
    Shared.TotalNMaxMm3 := TotalNMax;
    Shared.Species := AllSpecies;
    Shared.LutGroups := LutGroups;
    Shared.MdProbes := AConfig.MdProbes;
    Shared.ProbeEdges := ProbeEdges;

    SetLength(Shared.BatchSources, BatchEnd - BatchStart + 1);
    MaxLiftZ := 1.0;
    WeightedZ := 0.0;
    WeightedM := 0.0;
    WeightedUs := 0.0;
    TotalRateAll := 0.0;
    for I := BatchStart to BatchEnd do
    begin
      Shared.BatchSources[I - BatchStart] := AllPrepared[I];
      Shared.BatchSources[I - BatchStart].BatchIdx := I - BatchStart;
      Shared.BatchSources[I - BatchStart].GlobalSrcIdx := I;
      if AllPrepared[I].Config.Pose.LiftZMm > MaxLiftZ then
        MaxLiftZ := AllPrepared[I].Config.Pose.LiftZMm;
      WeightedZ := WeightedZ + AllPrepared[I].FilmZ * Max(1.0, AllPrepared[I].TotalRatePerS);
      WeightedM := WeightedM + AllPrepared[I].FilmMassAmu * Max(1.0, AllPrepared[I].TotalRatePerS);
      WeightedUs := WeightedUs + AllPrepared[I].FilmUsEv * Max(1.0, AllPrepared[I].TotalRatePerS);
      TotalRateAll := TotalRateAll + Max(1.0, AllPrepared[I].TotalRatePerS);
    end;

    Shared.ZRefMm := MaxLiftZ;
    Shared.InvDzSlice := NUM_Z_SLICES / Shared.ZRefMm;
    Shared.FilmZRef := Max(1, Round(WeightedZ / TotalRateAll));
    Shared.FilmMassRef := Max(1.0, WeightedM / TotalRateAll);
    Shared.FilmUsRef := Max(1.0, WeightedUs / TotalRateAll);

    for I := 0 to NUM_Z_SLICES - 1 do
      Shared.GasTempSlices[I] := GasTempK;

    Pass2StartPct := BatchStartPct;
    if HasGas and (AConfig.RarefactionAlpha > 0.0) and (AConfig.NumParticles > 0) then
    begin
      Shared.IsPass1 := True;
      Pass1EndPct := BatchStartPct + Round(0.15 * (BatchEndPct - BatchStartPct));
      Pass2StartPct := Pass1EndPct;
      Pass1Particles := Min(AConfig.NumParticles, Int64(PASS1_MAX_PARTICLES));
      WeightScale := 1.0;
      for RarefPass := 0 to 1 do
      begin
        if Assigned(AConfig.OnProgress) and (RarefPass = 0) then
          AConfig.OnProgress(BatchStartPct, BatchLabel + ' (rarefaction)');
        if RarefPass = 0 then
          ExecuteParallelPass(Shared, Pass1Particles, WeightScale, NumThreads,
            DeriveStreamSeed(AConfig.Seed xor UInt64($A5A55A5A00000001),
              UInt64(BatchIdx) * 4 + UInt64(RarefPass)),
            Pass1Tally, AConfig.OnProgress, BatchStartPct,
            (BatchStartPct + Pass1EndPct) div 2,
            BatchLabel + ' (rarefaction)', AConfig.CancelFlag)
        else
          ExecuteParallelPass(Shared, Pass1Particles, WeightScale, NumThreads,
            DeriveStreamSeed(AConfig.Seed xor UInt64($A5A55A5A00000001),
              UInt64(BatchIdx) * 4 + UInt64(RarefPass)),
            Pass1Tally, AConfig.OnProgress, (BatchStartPct + Pass1EndPct) div 2,
            Pass1EndPct, BatchLabel + ' (rarefaction)', AConfig.CancelFlag);
        if (AConfig.CancelFlag <> nil) and (TInterlocked.CompareExchange(AConfig.CancelFlag^, 0, 0) <> 0) then
        begin
          Cancelled := True;
          Break;
        end;
        ComputeRossnagelProfile(Shared, Pass1Tally.EnergyLossSlices, AConfig.RarefactionAlpha);
      end;
      if Cancelled then
        Break;
    end;

    for I := 0 to NUM_Z_SLICES - 1 do
      Result.GasTempProfileK[I] := Shared.GasTempSlices[I];

    Shared.IsPass1 := False;
    if AConfig.NumParticles > 0 then
    begin
      if Assigned(AConfig.OnProgress) then
        AConfig.OnProgress(Pass2StartPct, BatchLabel);
      ExecuteParallelPass(Shared, AConfig.NumParticles, 1.0, NumThreads,
        DeriveStreamSeed(AConfig.Seed, UInt64(BatchIdx)), BatchTally,
        AConfig.OnProgress, Pass2StartPct, BatchEndPct, BatchLabel,
        AConfig.CancelFlag);
      if (AConfig.CancelFlag <> nil) and (TInterlocked.CompareExchange(AConfig.CancelFlag^, 0, 0) <> 0) then
      begin
        Cancelled := True;
        Break;
      end;

      Result.TotalGasCollisions := Result.TotalGasCollisions + BatchTally.TotalCollisions;
      Result.TotalSubstrateHits := Result.TotalSubstrateHits + BatchTally.SubstrateHits;
      Result.TruncatedParticles := Result.TruncatedParticles + BatchTally.TruncatedParticles;
      TotalLaunchedParticles := TotalLaunchedParticles +
        Int64(Length(Shared.BatchSources)) * AConfig.NumParticles;

      EstBatchHits := Double(BatchTally.SubstrateHits);

      if AConfig.SubstrateMotion = smRotate then
      begin
        UseAzimuthal := True;
        StaticTargetHits := 0.0;
      end
      else if AConfig.Geometry.BladeEnabled or (Length(AConfig.Geometry.Masks) > 0) or (EstBatchHits <= 0.0) then
      begin
        UseAzimuthal := False;
        StaticTargetHits := 0.0;
      end
      else
      begin
        BatchAxisymmetric := IsAxisymmetricStaticBatch(AConfig.Geometry, Shared.AllSourcePoses);
        case AConfig.StaticFilterMode of
          sfmOff:
            begin
              UseAzimuthal := False;
              StaticTargetHits := 0.0;
            end;
          sfmAdaptiveLight:
            begin
              UseAzimuthal := False;
              StaticTargetHits := 80.0;
            end;
          sfmAdaptiveStrong:
            begin
              UseAzimuthal := False;
              StaticTargetHits := 6000.0;
            end;
          sfmAxisymmetricAuto:
            begin
              UseAzimuthal := BatchAxisymmetric;
              if UseAzimuthal then
                StaticTargetHits := 0.0
              else
                StaticTargetHits := 80.0;
            end;
          sfmBoth:
            begin
              UseAzimuthal := BatchAxisymmetric;
              if UseAzimuthal then
                StaticTargetHits := 0.0
              else
                StaticTargetHits := 6000.0;
            end;
        else
          UseAzimuthal := False;
          StaticTargetHits := 80.0;
        end;
      end;

      LastUseAzimuthal := UseAzimuthal;
      LastStaticTargetHits := StaticTargetHits;
      if UseAzimuthal then
      begin
        for S := 0 to NumSpecies - 1 do
          AzimuthallyAverageGrid(BatchTally.FluxBySpecies[S], GridNx, GridNy,
            AConfig.Geometry.SubstrateWidthXMm, AConfig.Geometry.SubstrateWidthYMm, EstBatchHits);
        for S := 0 to High(Shared.BatchSources) do
          AzimuthallyAverageGrid(BatchTally.SourceMetalFlux[S], GridNx, GridNy,
            AConfig.Geometry.SubstrateWidthXMm, AConfig.Geometry.SubstrateWidthYMm, EstBatchHits);
        if AConfig.IncludeResputtering then
          AzimuthallyAverageGrid(BatchTally.ResputterFlux, GridNx, GridNy,
            AConfig.Geometry.SubstrateWidthXMm, AConfig.Geometry.SubstrateWidthYMm, EstBatchHits);
        AzimuthallyAverageGrid(BatchTally.SumFluxAll, GridNx, GridNy,
          AConfig.Geometry.SubstrateWidthXMm, AConfig.Geometry.SubstrateWidthYMm, EstBatchHits);
        AzimuthallyAverageGrid(BatchTally.SumEnergyFlux, GridNx, GridNy,
          AConfig.Geometry.SubstrateWidthXMm, AConfig.Geometry.SubstrateWidthYMm, EstBatchHits);
        AzimuthallyAverageGrid(BatchTally.SumPolarFlux, GridNx, GridNy,
          AConfig.Geometry.SubstrateWidthXMm, AConfig.Geometry.SubstrateWidthYMm, EstBatchHits);
        AzimuthallyAverageGrid(BatchTally.SumMomentumFlux, GridNx, GridNy,
          AConfig.Geometry.SubstrateWidthXMm, AConfig.Geometry.SubstrateWidthYMm, EstBatchHits);
      end
      else if StaticTargetHits > 0.0 then
      begin
        HitsPerCell := EstBatchHits / NumCells;
        for S := 0 to NumSpecies - 1 do
          SmoothStaticGridAdaptive(BatchTally.FluxBySpecies[S], GridNx, GridNy, HitsPerCell, StaticTargetHits);
        for S := 0 to High(Shared.BatchSources) do
          SmoothStaticGridAdaptive(BatchTally.SourceMetalFlux[S], GridNx, GridNy, HitsPerCell, StaticTargetHits);
        if AConfig.IncludeResputtering then
          SmoothStaticGridAdaptive(BatchTally.ResputterFlux, GridNx, GridNy, HitsPerCell, StaticTargetHits);
        SmoothStaticGridAdaptive(BatchTally.SumFluxAll, GridNx, GridNy, HitsPerCell, StaticTargetHits);
        SmoothStaticGridAdaptive(BatchTally.SumEnergyFlux, GridNx, GridNy, HitsPerCell, StaticTargetHits);
        SmoothStaticGridAdaptive(BatchTally.SumPolarFlux, GridNx, GridNy, HitsPerCell, StaticTargetHits);
        SmoothStaticGridAdaptive(BatchTally.SumMomentumFlux, GridNx, GridNy, HitsPerCell, StaticTargetHits);
      end;

      for S := 0 to NumSpecies - 1 do
        for I := 0 to NumCells - 1 do
          Result.FluxBySpecies[S][I] := Result.FluxBySpecies[S][I] +
            BatchTally.FluxBySpecies[S][I] * InvCellArea;

      SumFactorWeight := 0.0;
      SumThetaM := 0.0;
      SumThetaO := 0.0;
      SumThetaN := 0.0;
      SumScaleNet := 0.0;

      for I := 0 to NumCells - 1 do
      begin
        if AConfig.RecordBladePackets or AConfig.RecordMaskPackets then
          CellHasFactor[I] := False;
        SumFluxAll[I] := SumFluxAll[I] + BatchTally.SumFluxAll[I];
        SumEnergyFlux[I] := SumEnergyFlux[I] + BatchTally.SumEnergyFlux[I];
        SumPolarFlux[I] := SumPolarFlux[I] + BatchTally.SumPolarFlux[I];
        SumMomentumFlux[I] := SumMomentumFlux[I] + BatchTally.SumMomentumFlux[I];

        BatchMetalTot := 0.0;
        BatchCompMetalFrac := 0.0;
        DemandO := 0.0;
        DemandN := 0.0;
        AlphaO := 0.0;
        AlphaN := 0.0;
        for J := 0 to High(Shared.BatchSources) do
        begin
          GrossMetal := BatchTally.SourceMetalFlux[J][I] * InvCellArea;
          if GrossMetal > 0.0 then
          begin
            BatchMetalTot := BatchMetalTot + GrossMetal;
            BatchCompMetalFrac := BatchCompMetalFrac + GrossMetal * Shared.BatchSources[J].CompoundMetalFrac;
            DemandO := DemandO + GrossMetal * Shared.BatchSources[J].StoichRatioO;
            DemandN := DemandN + GrossMetal * Shared.BatchSources[J].StoichRatioN;
            AlphaO := AlphaO + GrossMetal * Shared.BatchSources[J].AlphaWallO;
            AlphaN := AlphaN + GrossMetal * Shared.BatchSources[J].AlphaWallN;
          end;
        end;

        if BatchMetalTot > 0.0 then
        begin
          BatchCompMetalFrac := BatchCompMetalFrac / BatchMetalTot;
          AlphaO := AlphaO / BatchMetalTot;
          AlphaN := AlphaN / BatchMetalTot;

          BatchOFlux := 0.0;
          BatchNFlux := 0.0;
          for S := 0 to NumSpecies - 1 do
          begin
            if AllSpecies[S].IsReactiveO then
              BatchOFlux := BatchOFlux + BatchTally.FluxBySpecies[S][I] * InvCellArea
            else if AllSpecies[S].IsReactiveN then
              BatchNFlux := BatchNFlux + BatchTally.FluxBySpecies[S][I] * InvCellArea;
          end;

          SupplyO := 2.0 * AlphaO * GasFluxO2Mm2 + BatchOFlux;
          SupplyN := 2.0 * AlphaN * GasFluxN2Mm2 + BatchNFlux;

          if DemandO > 0.0 then
            RatioO := SupplyO / DemandO
          else
            RatioO := 0.0;
          if DemandN > 0.0 then
            RatioN := SupplyN / DemandN
          else
            RatioN := 0.0;

          ThetaO := RatioO / (1.0 + RatioO + RatioN);
          ThetaN := RatioN / (1.0 + RatioO + RatioN);
          ThetaM := Max(0.0, 1.0 - ThetaO - ThetaN);

          if AConfig.IncludeResputtering then
          begin
            BatchRawResput := BatchTally.ResputterFlux[I] * InvCellArea;
            BatchResput := BatchRawResput * BatchCompMetalFrac;
          end
          else
          begin
            BatchRawResput := 0.0;
            BatchResput := 0.0;
          end;

          NetBatchMetal := Max(0.0, BatchMetalTot - BatchResput);
          ScaleNet := NetBatchMetal / BatchMetalTot;

          DeltaH := 0.0;
          GrossDeltaH := 0.0;
          for J := 0 to High(Shared.BatchSources) do
          begin
            GrossMetal := BatchTally.SourceMetalFlux[J][I] * InvCellArea;
            if GrossMetal > 0.0 then
            begin
              VmEff := ThetaM * Shared.BatchSources[J].VmMetalCm3Mol +
                ThetaO * Shared.BatchSources[J].VmOxideCm3Mol +
                ThetaN * Shared.BatchSources[J].VmNitrideCm3Mol;
              AtomVolEff := (VmEff / AVOGADRO) * 1.0e10;
              GrossDeltaH := GrossDeltaH + GrossMetal * DepTimeSec * AtomVolEff;
              LayerDeltaH := (GrossMetal * ScaleNet) * DepTimeSec * AtomVolEff;
              DeltaH := DeltaH + LayerDeltaH;
              Result.SourceThicknessAngstrom[BatchStart + J][I] :=
                Result.SourceThicknessAngstrom[BatchStart + J][I] + LayerDeltaH;
            end;
          end;

          if AConfig.AllowSubstrateEtching and AConfig.IncludeResputtering and
             (AConfig.SubstrateAtomVolA3 > 0.0) and (BatchResput > BatchMetalTot) then
          begin
            ExcessFilmThick := ((BatchResput - BatchMetalTot) / BatchMetalTot) * GrossDeltaH;
            PriorFilm := Max(0.0, Result.ThicknessAngstrom[I]);
            ErodedPrior := Min(PriorFilm, ExcessFilmThick);
            if ExcessFilmThick > 1.0e-30 then
              RemSubFrac := ((ExcessFilmThick - ErodedPrior) / ExcessFilmThick) *
                (1.0 - BatchMetalTot / BatchResput)
            else
              RemSubFrac := 0.0;
            SubEtchThick := 0.0;
            if RemSubFrac > 0.0 then
            begin
              if BatchTally.SumFluxAll[I] > 0.0 then
                RefE := Max(100.0, BatchTally.SumEnergyFlux[I] / BatchTally.SumFluxAll[I])
              else
                RefE := 200.0;
              YieldFilm := ComputeYamamuraResputterYield(18, 39.948,
                Shared.FilmZRef, Shared.FilmMassRef, Shared.FilmUsRef, RefE, 0.0);
              YieldSub := ComputeYamamuraResputterYield(18, 39.948,
                AConfig.SubstrateZ, AConfig.SubstrateMassAmu, AConfig.SubstrateUsEv, RefE, 0.0);
              if YieldFilm > 1.0e-12 then
                YieldRatio := EnsureRange(YieldSub / YieldFilm, 0.1, 20.0)
              else
                YieldRatio := 1.0;
              SubEtchThick := (RemSubFrac * BatchRawResput * YieldRatio) * DepTimeSec * AConfig.SubstrateAtomVolA3;
            end;
            TotalNegDelta := -(ErodedPrior + SubEtchThick);
            DeltaH := DeltaH + TotalNegDelta;
            for J := 0 to High(Shared.BatchSources) do
            begin
              GrossMetal := BatchTally.SourceMetalFlux[J][I] * InvCellArea;
              if GrossMetal > 0.0 then
                Result.SourceThicknessAngstrom[BatchStart + J][I] :=
                  Result.SourceThicknessAngstrom[BatchStart + J][I] +
                  TotalNegDelta * (GrossMetal / BatchMetalTot);
            end;
          end;

          Result.ThicknessAngstrom[I] := Result.ThicknessAngstrom[I] + DeltaH;
          AccDepFlux[I] := AccDepFlux[I] + NetBatchMetal * CellAreaMm2;
          AccThetaOWeighted[I] := AccThetaOWeighted[I] + ThetaO * BatchMetalTot;
          AccThetaNWeighted[I] := AccThetaNWeighted[I] + ThetaN * BatchMetalTot;

          if AConfig.RecordBladePackets or AConfig.RecordMaskPackets then
          begin
            CellHasFactor[I] := True;
            CellThetaM[I] := ThetaM;
            CellThetaO[I] := ThetaO;
            CellThetaN[I] := ThetaN;
            CellScaleNet[I] := ScaleNet;
            SumFactorWeight := SumFactorWeight + BatchMetalTot;
            SumThetaM := SumThetaM + ThetaM * BatchMetalTot;
            SumThetaO := SumThetaO + ThetaO * BatchMetalTot;
            SumThetaN := SumThetaN + ThetaN * BatchMetalTot;
            SumScaleNet := SumScaleNet + ScaleNet * BatchMetalTot;
          end;
        end;
      end;

      for P := 0 to NumProbes - 1 do
        for S := 0 to NumSpecies - 1 do
        begin
          TotalProbeFlux[P][S] := TotalProbeFlux[P][S] + BatchTally.ProbeFlux[P][S];
          TotalProbeE[P][S] := TotalProbeE[P][S] + BatchTally.ProbeEnergyFlux[P][S];
          TotalProbePol[P][S] := TotalProbePol[P][S] + BatchTally.ProbePolarFlux[P][S];
          for I := 0 to PROBE_TOTAL_BINS - 1 do
            TotalProbeCounts[P][S][I] := TotalProbeCounts[P][S][I] + BatchTally.ProbeCounts[P][S][I];
        end;

      if AConfig.RecordBladePackets and (BatchTally.BladePacketCount > 0) then
      begin
        for S := 0 to NumSpecies - 1 do
        begin
          SpecVmM[S] := 0.0;
          SpecVmO[S] := 0.0;
          SpecVmN[S] := 0.0;
        end;
        for J := 0 to High(Shared.BatchSources) do
          for K := 0 to High(Shared.BatchSources[J].Channels) do
            if Shared.BatchSources[J].Channels[K].IsDepositingMetal then
            begin
              SpIdx := Shared.BatchSources[J].Channels[K].SpeciesIdx;
              if (SpIdx >= 0) and (SpIdx < NumSpecies) then
              begin
                SpecVmM[SpIdx] := Shared.BatchSources[J].VmMetalCm3Mol;
                SpecVmO[SpIdx] := Shared.BatchSources[J].VmOxideCm3Mol;
                SpecVmN[SpIdx] := Shared.BatchSources[J].VmNitrideCm3Mol;
              end;
            end;

        if SumFactorWeight > 0.0 then
        begin
          MeanThetaM := SumThetaM / SumFactorWeight;
          MeanThetaO := SumThetaO / SumFactorWeight;
          MeanThetaN := SumThetaN / SumFactorWeight;
          MeanScaleNet := SumScaleNet / SumFactorWeight;
        end
        else
        begin
          MeanThetaM := 1.0;
          MeanThetaO := 0.0;
          MeanThetaN := 0.0;
          MeanScaleNet := 1.0;
        end;

        GapZ := Max(0.0, AConfig.Geometry.BladeGapZMm);
        for K := 0 to BatchTally.BladePacketCount - 1 do
        begin
          LocThetaM := MeanThetaM;
          LocThetaO := MeanThetaO;
          LocThetaN := MeanThetaN;
          LocScaleNet := MeanScaleNet;

          if BatchTally.BladePackets[K].Vz < -1.0e-12 then
          begin
            VzAbs := Abs(Double(BatchTally.BladePackets[K].Vz));
            DtGap := GapZ / VzAbs;
            XSub := Double(BatchTally.BladePackets[K].Xb) +
              Double(BatchTally.BladePackets[K].Vx) * DtGap;
            YSub := Double(BatchTally.BladePackets[K].Yb) +
              Double(BatchTally.BladePackets[K].Vy) * DtGap;
            if (XSub >= -Shared.HalfWx) and (XSub <= Shared.HalfWx) and
               (YSub >= -Shared.HalfWy) and (YSub <= Shared.HalfWy) then
            begin
              Ix := Floor((XSub + Shared.HalfWx) * Shared.InvDx);
              Iy := Floor((YSub + Shared.HalfWy) * Shared.InvDy);
              if Ix >= GridNx then Ix := GridNx - 1;
              if Iy >= GridNy then Iy := GridNy - 1;
              if (Ix >= 0) and (Iy >= 0) then
              begin
                CellIdx := Iy * GridNx + Ix;
                if CellHasFactor[CellIdx] then
                begin
                  LocThetaM := CellThetaM[CellIdx];
                  LocThetaO := CellThetaO[CellIdx];
                  LocThetaN := CellThetaN[CellIdx];
                  LocScaleNet := CellScaleNet[CellIdx];
                end;
              end;
            end;
          end;

          SpIdx := Integer(BatchTally.BladePackets[K].SpeciesIdx);
          if (SpIdx >= 0) and (SpIdx < NumSpecies) and (SpecVmM[SpIdx] > 0.0) then
          begin
            VmEff := LocThetaM * SpecVmM[SpIdx] +
              LocThetaO * SpecVmO[SpIdx] +
              LocThetaN * SpecVmN[SpIdx];
            PacketFactor := (VmEff / SpecVmM[SpIdx]) * LocScaleNet;
          end
          else
            PacketFactor := LocScaleNet;

          BatchTally.BladePackets[K].Weight :=
            Single(Double(BatchTally.BladePackets[K].Weight) * PacketFactor);
        end;

        PacketCount := Length(Result.BladePackets);
        NewPacketCount := PacketCount + BatchTally.BladePacketCount;
        SetLength(Result.BladePackets, NewPacketCount);
        Offset := PacketCount;
        Move(BatchTally.BladePackets[0], Result.BladePackets[Offset],
          BatchTally.BladePacketCount * SizeOf(TBladePlanePacket));
      end;

      if AConfig.RecordMaskPackets and (BatchTally.MaskPacketCount > 0) then
      begin
        Result.MaskCrossingOverflowCount := Result.MaskCrossingOverflowCount + BatchTally.MaskCrossingOverflow;
        Result.MaskPacketTotalDepositHits := Result.MaskPacketTotalDepositHits + BatchTally.MaskDepositHits;
        if SumFactorWeight > 0.0 then
        begin
          MeanThetaM := SumThetaM / SumFactorWeight;
          MeanThetaO := SumThetaO / SumFactorWeight;
          MeanThetaN := SumThetaN / SumFactorWeight;
          MeanScaleNet := SumScaleNet / SumFactorWeight;
        end
        else
        begin
          MeanThetaM := 1.0;
          MeanThetaO := 0.0;
          MeanThetaN := 0.0;
          MeanScaleNet := 1.0;
        end;
        for K := 0 to BatchTally.MaskPacketCount - 1 do
        begin
          XSub := Double(BatchTally.MaskPackets[K].SubX);
          YSub := Double(BatchTally.MaskPackets[K].SubY);
          LocThetaM := MeanThetaM;
          LocThetaO := MeanThetaO;
          LocThetaN := MeanThetaN;
          if (XSub >= -Shared.HalfWx) and (XSub <= Shared.HalfWx) and
             (YSub >= -Shared.HalfWy) and (YSub <= Shared.HalfWy) then
          begin
            Ix := Floor((XSub + Shared.HalfWx) * Shared.InvDx);
            Iy := Floor((YSub + Shared.HalfWy) * Shared.InvDy);
            if Ix >= GridNx then Ix := GridNx - 1;
            if Iy >= GridNy then Iy := GridNy - 1;
            if (Ix >= 0) and (Iy >= 0) then
            begin
              CellIdx := Iy * GridNx + Ix;
              if CellHasFactor[CellIdx] then
              begin
                LocThetaM := CellThetaM[CellIdx];
                LocThetaO := CellThetaO[CellIdx];
                LocThetaN := CellThetaN[CellIdx];
              end;
            end;
          end;
          if (BatchTally.MaskPackets[K].WeightA > 0.0) and (Length(Shared.BatchSources) > 0) and
             (Shared.BatchSources[0].VmMetalCm3Mol > 0.0) then
          begin
            VmEff := LocThetaM * Shared.BatchSources[0].VmMetalCm3Mol +
              LocThetaO * Shared.BatchSources[0].VmOxideCm3Mol +
              LocThetaN * Shared.BatchSources[0].VmNitrideCm3Mol;
            PacketFactor := VmEff / Shared.BatchSources[0].VmMetalCm3Mol;
          end
          else
            PacketFactor := 1.0;
          BatchTally.MaskPackets[K].WeightA :=
            Single(Double(BatchTally.MaskPackets[K].WeightA) * PacketFactor * InvCellArea);
        end;

        PacketCount := Length(Result.MaskPackets);
        NewPacketCount := PacketCount + BatchTally.MaskPacketCount;
        SetLength(Result.MaskPackets, NewPacketCount);
        Offset := PacketCount;
        Move(BatchTally.MaskPackets[0], Result.MaskPackets[Offset],
          BatchTally.MaskPacketCount * SizeOf(TMaskHitPacket));
      end;
    end;
  end;

  for I := 0 to NumCells - 1 do
  begin
    if SumFluxAll[I] > 0.0 then
    begin
      Result.MeanEnergyEv[I] := SumEnergyFlux[I] / SumFluxAll[I];
      Result.MeanPolarRad[I] := SumPolarFlux[I] / SumFluxAll[I];
    end;
    if AccDepFlux[I] > 0.0 then
    begin
      Result.DepEnergyPerAtomEv[I] := SumEnergyFlux[I] / AccDepFlux[I];
      Result.PeeningMomentumPStar[I] := SumMomentumFlux[I] / AccDepFlux[I];
    end;
    GrossMetal := 0.0;
    for S := 0 to NumSpecies - 1 do
      if AllSpecies[S].IsDepositingMetal then
        GrossMetal := GrossMetal + Result.FluxBySpecies[S][I];
    if GrossMetal > 0.0 then
    begin
      Result.SubstrateThetaO[I] := EnsureRange(AccThetaOWeighted[I] / GrossMetal, 0.0, 1.0);
      Result.SubstrateThetaN[I] := EnsureRange(AccThetaNWeighted[I] / GrossMetal, 0.0, 1.0);
    end;
  end;

  if NumProbes > 0 then
  begin
    SetLength(Result.Probe3DEad, NumProbes);
    for P := 0 to NumProbes - 1 do
    begin
      Result.Probe3DEad[P].Name := AConfig.MdProbes[P].Name;
      Result.Probe3DEad[P].XMm := AConfig.MdProbes[P].XMm;
      Result.Probe3DEad[P].YMm := AConfig.MdProbes[P].YMm;
      Result.Probe3DEad[P].RadiusMm := AConfig.MdProbes[P].RadiusMm;
      Result.Probe3DEad[P].NumEnergyBins := PROBE_E_BINS;
      Result.Probe3DEad[P].NumPolarBins := PROBE_THETA_BINS;
      Result.Probe3DEad[P].NumAzimuthBins := PROBE_PHI_BINS;
      Result.Probe3DEad[P].EnergyEdgesEv := Copy(ProbeEdges.EnergyEdgesEv);
      Result.Probe3DEad[P].PolarEdgesRad := Copy(ProbeEdges.PolarEdgesRad);
      Result.Probe3DEad[P].AzimuthEdgesRad := Copy(ProbeEdges.AzimuthEdgesRad);

      ProbeAreaMm2 := Pi * Sqr(Max(1.0e-6, AConfig.MdProbes[P].RadiusMm));
      SetLength(Result.Probe3DEad[P].Species, NumSpecies);
      for S := 0 to NumSpecies - 1 do
      begin
        Result.Probe3DEad[P].Species[S].SpeciesName := AllSpecies[S].Name;
        Result.Probe3DEad[P].Species[S].Kind := AllSpecies[S].Kind;
        Result.Probe3DEad[P].Species[S].MassAmu := AllSpecies[S].MassAmu;
        Result.Probe3DEad[P].Species[S].ChargeSign := AllSpecies[S].ChargeSign;
        Result.Probe3DEad[P].Species[S].FluxMm2S := TotalProbeFlux[P][S] / ProbeAreaMm2;
        if TotalProbeFlux[P][S] > 0.0 then
        begin
          Result.Probe3DEad[P].Species[S].MeanEnergyEv := TotalProbeE[P][S] / TotalProbeFlux[P][S];
          Result.Probe3DEad[P].Species[S].MeanPolarRad := TotalProbePol[P][S] / TotalProbeFlux[P][S];
        end;
        SetLength(Result.Probe3DEad[P].Species[S].Counts3D, PROBE_TOTAL_BINS);
        for I := 0 to PROBE_TOTAL_BINS - 1 do
          Result.Probe3DEad[P].Species[S].Counts3D[I] := TotalProbeCounts[P][S][I] / ProbeAreaMm2;
      end;
    end;
  end;

  if TotalLaunchedParticles > 0 then
    Result.TruncatedParticleFraction := Double(Result.TruncatedParticles) / Double(TotalLaunchedParticles)
  else
    Result.TruncatedParticleFraction := 0.0;

  if (Result.TotalSubstrateHits > 0) and (NumBatches > 0) and (NumCells > 0) then
  begin
    AvgHitsPerCell := (Double(Result.TotalSubstrateHits) / Double(NumBatches)) / Double(NumCells);
    if LastUseAzimuthal then
      EffHitsPerCell := Max(AvgHitsPerCell,
        (Double(Result.TotalSubstrateHits) / Double(NumBatches)) / Max(1.0, 0.5 * Max(GridNx, GridNy)))
    else if LastStaticTargetHits > 0.0 then
    begin
      if LastStaticTargetHits > 200.0 then
        EffHitsPerCell := Max(AvgHitsPerCell,
          Min(LastStaticTargetHits, (Double(Result.TotalSubstrateHits) / Double(NumBatches)) * 0.16))
      else
        EffHitsPerCell := Max(AvgHitsPerCell,
          Min(LastStaticTargetHits, (Double(Result.TotalSubstrateHits) / Double(NumBatches)) * 0.0625));
    end
    else
      EffHitsPerCell := AvgHitsPerCell;
    Result.McRelStdErrPct := 100.0 / Sqrt(Max(1.0, EffHitsPerCell));
  end
  else
    Result.McRelStdErrPct := 0.0;

  if (not Cancelled) and Assigned(AConfig.OnProgress) then
    AConfig.OnProgress(100, 'Transport complete');
  Stopwatch.Stop;
  Result.ElapsedMs := Stopwatch.Elapsed.TotalMilliseconds;
end;

function EvaluateBladeTrajectoryFast(const APackets: TArray<TBladePlanePacket>;
  const ATraj: TBladeTrajectory; ABladeGapZMm: Double;
  AGridNx, AGridNy: Integer; AWidthXMm, AWidthYMm: Double): TArray<Double>;
const
  FAST_LUT_SAMPLES = 1024;
var
  NPoints, NumSegs, I, K, Ix, Iy, Lo, Hi, Mid: Integer;
  GapZ, HalfWx, HalfWy, InvDx, InvDy, InvCellArea: Double;
  T0, T1, TotalT, StaticX, X0, X1, XMin, XMax, DtSeg, OpenTime, FOpen: Double;
  UseStatic, UseSortedLut: Boolean;
  SegDt, SegMinX, SegMaxX, SegInvSpan: TArray<Double>;
  SortedX: TArray<Double>;
  Packet: TBladePlanePacket;
  Xb, VzAbs, DtGap, XSub, YSub: Double;
begin
  if (AGridNx <= 0) or (AGridNy <= 0) or (AWidthXMm <= 0.0) or (AWidthYMm <= 0.0) then
    raise EArgumentOutOfRangeException.Create('Grid dimensions and substrate width must be positive');

  SetLength(Result, AGridNx * AGridNy);
  if Length(APackets) = 0 then
    Exit;

  GapZ := Max(0.0, ABladeGapZMm);
  HalfWx := 0.5 * AWidthXMm;
  HalfWy := 0.5 * AWidthYMm;
  InvDx := AGridNx / AWidthXMm;
  InvDy := AGridNy / AWidthYMm;
  InvCellArea := InvDx * InvDy;

  NPoints := Min(Length(ATraj.TimesSec), Length(ATraj.BladePosXMm));
  UseStatic := (NPoints <= 1) or (ATraj.TimesSec[NPoints - 1] <= ATraj.TimesSec[0]);
  UseSortedLut := False;
  StaticX := 0.0;
  TotalT := 0.0;
  NumSegs := 0;

  if UseStatic then
    StaticX := InterpolateBladePosX(ATraj, 0.0)
  else
  begin
    T0 := ATraj.TimesSec[0];
    T1 := ATraj.TimesSec[NPoints - 1];
    TotalT := T1 - T0;
    if NPoints <= 65 then
    begin
      NumSegs := NPoints - 1;
      SetLength(SegDt, NumSegs);
      SetLength(SegMinX, NumSegs);
      SetLength(SegMaxX, NumSegs);
      SetLength(SegInvSpan, NumSegs);
      for K := 0 to NumSegs - 1 do
      begin
        DtSeg := Max(0.0, ATraj.TimesSec[K + 1] - ATraj.TimesSec[K]);
        X0 := ATraj.BladePosXMm[K];
        X1 := ATraj.BladePosXMm[K + 1];
        XMin := Min(X0, X1);
        XMax := Max(X0, X1);
        SegDt[K] := DtSeg;
        SegMinX[K] := XMin;
        SegMaxX[K] := XMax;
        if XMax > XMin then
          SegInvSpan[K] := 1.0 / (XMax - XMin)
        else
          SegInvSpan[K] := 0.0;
      end;
    end
    else
    begin
      UseSortedLut := True;
      SetLength(SortedX, FAST_LUT_SAMPLES);
      for K := 0 to FAST_LUT_SAMPLES - 1 do
        SortedX[K] := InterpolateBladePosX(ATraj, T0 + ((K + 0.5) / FAST_LUT_SAMPLES) * TotalT);
      TArray.Sort<Double>(SortedX);
    end;
  end;

  for I := 0 to High(APackets) do
  begin
    Packet := APackets[I];
    if (Packet.Weight <= 0.0) or (Packet.Vz >= -1.0e-12) then
      Continue;

    Xb := Double(Packet.Xb);
    if UseStatic then
    begin
      if Xb > StaticX then
        FOpen := 1.0
      else
        Continue;
    end
    else if UseSortedLut then
    begin
      if Xb <= SortedX[0] then
        Continue
      else if Xb > SortedX[FAST_LUT_SAMPLES - 1] then
        FOpen := 1.0
      else
      begin
        Lo := 0;
        Hi := FAST_LUT_SAMPLES;
        while Lo < Hi do
        begin
          Mid := (Lo + Hi) shr 1;
          if SortedX[Mid] < Xb then
            Lo := Mid + 1
          else
            Hi := Mid;
        end;
        FOpen := Lo / FAST_LUT_SAMPLES;
      end;
    end
    else
    begin
      OpenTime := 0.0;
      for K := 0 to NumSegs - 1 do
      begin
        if SegDt[K] <= 0.0 then
          Continue;
        if Xb <= SegMinX[K] then
          Continue
        else if Xb >= SegMaxX[K] then
          OpenTime := OpenTime + SegDt[K]
        else
          OpenTime := OpenTime + SegDt[K] * ((Xb - SegMinX[K]) * SegInvSpan[K]);
      end;
      FOpen := OpenTime / TotalT;
      if FOpen <= 0.0 then
        Continue;
    end;

    VzAbs := Abs(Double(Packet.Vz));
    DtGap := GapZ / VzAbs;
    XSub := Xb + Double(Packet.Vx) * DtGap;
    YSub := Double(Packet.Yb) + Double(Packet.Vy) * DtGap;
    if (XSub < -HalfWx) or (XSub > HalfWx) or (YSub < -HalfWy) or (YSub > HalfWy) then
      Continue;

    Ix := Floor((XSub + HalfWx) * InvDx);
    Iy := Floor((YSub + HalfWy) * InvDy);
    if Ix >= AGridNx then Ix := AGridNx - 1;
    if Iy >= AGridNy then Iy := AGridNy - 1;
    if (Ix >= 0) and (Iy >= 0) then
      Result[Iy * AGridNx + Ix] := Result[Iy * AGridNx + Ix] +
        Double(Packet.Weight) * FOpen * InvCellArea;
  end;
end;

end.
