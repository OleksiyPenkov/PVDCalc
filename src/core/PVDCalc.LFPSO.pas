unit PVDCalc.LFPSO;

interface

uses
  System.SysUtils, System.Classes, System.IOUtils, System.Math,
  System.SyncObjs, System.Diagnostics, System.Generics.Collections,
  System.Generics.Defaults,
  PVDCalc.Types,
  PVDCalc.Mask,
  PVDCalc.Materials,
  PVDCalc.BergReactive,
  PVDCalc.TargetBCA,
  PVDCalc.Geometry,
  PVDCalc.TransportMC,
  PVDCalc.SheathBipolar,
  PVDCalc.ProjectIO,
  PVDCalc.AdsTelemetry,
  PVDCalc.GpuTransport;

type
  EInvertedFitRange = class(Exception);
  EPvdOptimizeError = class(Exception);

  TLfpsoProgressInfo = record
    Iteration: Integer;
    MaxIterations: Integer;
    BestCost: Double;
    WorstCost: Double;
    Diversity: Double;
    JammingCount: Integer;
    WasShaken: Boolean;
    DeviceUsed: string;
  end;

  TLfpsoProgressProc = reference to procedure(const AInfo: TLfpsoProgressInfo);

  TFittedParamValue = record
    Param: TFitParamId;
    SourceIndex: Integer;
    Value: Double;
    MinVal: Double;
    MaxVal: Double;
  end;

  TDatasetResidualSummary = record
    DatasetName: string;
    Kind: TCalDatasetKind;
    NumPoints: Integer;
    WeightedChi2: Double;
    Rmse: Double;
    RelRmsePct: Double;
  end;

  TFitChamberResult = record
    BestChi2: Double;
    IterationsRun: Integer;
    EvaluationsRun: Integer;
    DeviceUsed: string;
    GpuError: string;
    FittedParams: TArray<TFittedParamValue>;
    DatasetResiduals: TArray<TDatasetResidualSummary>;
    CalibratedProject: TPvdProject;
    ElapsedMs: Double;
  end;

  TBladeRampOptimizeInput = record
    TargetXMm: TArray<Double>;
    TargetThicknessAngstrom: TArray<Double>;
    BladeStartXMm: Double;
    BladeEndXMm: Double;
    NumSegments: Integer;
    MaxSpeedMmPerS: Double;
    MinSpeedMmPerS: Double;
    MaxAccelMmPerS2: Double;
    StepPitchMm: Double;
    SmoothnessLambda: Double;
  end;

  TBladeRampOptimizeResult = record
    Trajectory: TBladeTrajectory;
    SegmentDwellSec: TArray<Double>;
    PredictedThicknessMapAngstrom: TArray<Double>;
    PredictedAtTargetsAngstrom: TArray<Double>;
    RmseAngstrom: Double;
    RelRmsePct: Double;
    TotalDurationSec: Double;
    MaxSpeedUsedMmPerS: Double;
    MaxAccelUsedMmPerS2: Double;
    DeviceUsed: string;
    GpuError: string;
    UpdatedProject: TPvdProject;
    ElapsedMs: Double;
  end;

  TSetpointControlId = (
    scPressureArMTorr,
    scLiftZMm,
    scDischargePowerW,
    scIonCurrentA,
    scBiasV,
    scFlowO2Sccm,
    scFlowN2Sccm
  );

  TSetpointControlBound = record
    Control: TSetpointControlId;
    SourceIndex: Integer;
    MinVal: Double;
    MaxVal: Double;
    InitVal: Double;
  end;

  TProcessSetpointTargets = record
    HasTargetRate: Boolean;
    TargetRateAngstromPerS: Double;
    RateWeight: Double;
    HasMaxNonUniformity: Boolean;
    MaxNonUniformityPct: Double;
    UniformityWeight: Double;
    HasTargetDepEnergy: Boolean;
    TargetDepEnergyEv: Double;
    DepEnergyWeight: Double;
    HasTargetIonToNeutral: Boolean;
    TargetIonToNeutralRatio: Double;
    IonToNeutralWeight: Double;
    HasTargetSource: Boolean;
    TargetSourceIndex: Integer;
  end;

  TProcessSetpointsOptimizeResult = record
    BestCost: Double;
    IterationsRun: Integer;
    DeviceUsed: string;
    GpuError: string;
    AchievedRateAngstromPerS: Double;
    AchievedNonUniformityPct: Double;
    AchievedDepEnergyEv: Double;
    AchievedIonToNeutralRatio: Double;
    OptimizedProject: TPvdProject;
    ElapsedMs: Double;
  end;

function ComputeMeanSubstrateMetalFlux(const ATransport: TTransportResult): Double;

function ComputeSmoothNonUniformityPct(const AMap: TArray<Double>;
  ANx, ANy: Integer; AWidthXMm, AWidthYMm: Double;
  AIsRotate: Boolean = False): Double;

procedure ApplySheathIonResputteringToMap(const AProject: TPvdProject;
  const AMat: TMaterialEntry; ATotalPowerW, APressureArPa, APressureO2Pa,
  APressureN2Pa: Double; var ATransport: TTransportResult;
  ASourceIdx: Integer = 0; AMetalFluxOverride: Double = -1.0);

procedure ApplySheathResputteringForProject(const AProject: TPvdProject;
  const AMats: TArray<TMaterialEntry>; ATotalPowerW, APressureArPa,
  APressureO2Pa, APressureN2Pa: Double; var ATransport: TTransportResult);

procedure PopulateTransportSubstrateEtchConfig(const AProject: TPvdProject;
  var ACfg: TTransportConfig);

function ApplyFitVectorToProject(const ABase: TPvdProject;
  const ABounds: TArray<TFitParamBound>; const AX: TArray<Double>): TPvdProject;

function FitChamberParameters(const AProject: TPvdProject;
  const AProjectDir: string = ''; AProgress: TLfpsoProgressProc = nil;
  ATerminated: PInteger = nil): TFitChamberResult;

function OptimizeBladeRampNNLS(const AProject: TPvdProject;
  const AInput: TBladeRampOptimizeInput;
  const APrecomputedPackets: TArray<TBladePlanePacket> = nil;
  const AProjectDir: string = '';
  ATerminated: PInteger = nil): TBladeRampOptimizeResult;

function OptimizeProcessSetpoints(const AProject: TPvdProject;
  const AControls: TArray<TSetpointControlBound>;
  const ATargets: TProcessSetpointTargets;
  AProgress: TLfpsoProgressProc = nil;
  ATerminated: PInteger = nil;
  const AProjectDir: string = ''): TProcessSetpointsOptimizeResult;

implementation

const
  AVOGADRO = 6.02214076e23;
  MASS_AR_AMU = 39.948;
  MASS_O2_AMU = 31.998;
  MASS_O_AMU = 15.999;
  MASS_N2_AMU = 28.014;
  MASS_N_AMU = 14.007;
  RESPUTTER_RADIAL_RINGS = 17;

type
  TLoadedCalDataset = record
    Spec: TCalibrationDatasetSpec;
    ResolvedSourceIdx: Integer;
    SourceMat: TMaterialEntry;
    HasRecipe: Boolean;
    Recipe: TAdsRecipeData;
    HasTelemetry: Boolean;
    Telemetry: TAdsTelemetryLog;
    Profilm: TProfilmProfile;
    XrcxTargetThickA: Double;
    XrcxPerPeriodThickA: Double;
    XrcxTotalThickA: Double;
    XrcxBilayersN: Integer;
    HystPoints: TArray<THysteresisDataPoint>;
    GasIsN2: Boolean;
    DatasetSeed: UInt64;
  end;

  TSwarmBound = record
    MinVal: Double;
    MaxVal: Double;
    InitVal: Double;
    LogScale: Boolean;
  end;

  TSwarmCostFunc = reference to function(const AX: TArray<Double>;
    AGpuEval: TGpuTransportEvaluator; AInnerThreads: Integer;
    out AGpuFaultMsg: string): Double;

  TSwarmEvalResult = record
    BestX: TArray<Double>;
    BestCost: Double;
    IterationsRun: Integer;
    EvaluationsRun: Integer;
    DeviceUsed: string;
    GpuError: string;
  end;

  TSwarmWorkerThread = class(TThread)
  private
    FPop: Integer;
    FNextIdx: PInteger;
    FX: ^TArray<TArray<Double>>;
    FCosts: ^TArray<Double>;
    FBounds: TArray<TSwarmBound>;
    FEvalFunc: TSwarmCostFunc;
    FTerminatedFlag: PInteger;
  protected
    procedure Execute; override;
  public
    constructor Create(APop: Integer; ANextIdx: PInteger;
      PX: Pointer; PCosts: Pointer; const ABounds: TArray<TSwarmBound>;
      const AEvalFunc: TSwarmCostFunc; ATerminatedFlag: PInteger);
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

function CloneMaterialEntry(const ASrc: TMaterialEntry): TMaterialEntry;
begin
  Result := ASrc;
  UniqueString(Result.Symbol);
  UniqueString(Result.Oxide.Formula);
  UniqueString(Result.Oxide.NegIonSpecies);
  UniqueString(Result.Nitride.Formula);
  UniqueString(Result.Nitride.NegIonSpecies);
  Result.Components := Copy(ASrc.Components);
end;

function ResolveProjectPath(const AProjectDir, APath: string): string;
var
  Candidate: string;
begin
  if Trim(APath) = '' then
    Exit('');
  if TPath.IsPathRooted(APath) then
    Exit(APath);
  if Trim(AProjectDir) <> '' then
  begin
    Candidate := TPath.Combine(AProjectDir, APath);
    if TFile.Exists(Candidate) then
      Exit(Candidate);
  end;
  if TFile.Exists(APath) then
    Exit(APath);
  Result := ResolveDataFilePath(APath);
end;

function ComputeNormalYamamuraYield(AZ1: Integer; AM1: Double;
  AZ2: Integer; AM2, AUsEv, AEnergyEv: Double): Double;
begin
  Result := ComputeYamamuraResputterYield(AZ1, AM1, AZ2, AM2, AUsEv, AEnergyEv, 0.0);
end;

function SolveSmallLinearSystem(var AA: TArray<TArray<Double>>;
  var AB: TArray<Double>; AN: Integer; out AX: TArray<Double>): Boolean;
var
  I, J, K, Pivot: Integer;
  MaxVal, Factor, Tmp, SumVal: Double;
  TmpRow: TArray<Double>;
begin
  SetLength(AX, AN);
  for I := 0 to AN - 1 do
    AX[I] := 0.0;

  for K := 0 to AN - 1 do
  begin
    Pivot := K;
    MaxVal := Abs(AA[K][K]);
    for I := K + 1 to AN - 1 do
      if Abs(AA[I][K]) > MaxVal then
      begin
        MaxVal := Abs(AA[I][K]);
        Pivot := I;
      end;
    if MaxVal < 1.0e-18 then
      Exit(False);
    if Pivot <> K then
    begin
      TmpRow := AA[K];
      AA[K] := AA[Pivot];
      AA[Pivot] := TmpRow;
      Tmp := AB[K];
      AB[K] := AB[Pivot];
      AB[Pivot] := Tmp;
    end;
    for I := K + 1 to AN - 1 do
    begin
      Factor := AA[I][K] / AA[K][K];
      AA[I][K] := 0.0;
      for J := K + 1 to AN - 1 do
        AA[I][J] := AA[I][J] - Factor * AA[K][J];
      AB[I] := AB[I] - Factor * AB[K];
    end;
  end;

  for I := AN - 1 downto 0 do
  begin
    SumVal := AB[I];
    for J := I + 1 to AN - 1 do
      SumVal := SumVal - AA[I][J] * AX[J];
    AX[I] := SumVal / AA[I][I];
  end;
  Result := True;
end;

function ComputeSmoothNonUniformityPct(const AMap: TArray<Double>;
  ANx, ANy: Integer; AWidthXMm, AWidthYMm: Double;
  AIsRotate: Boolean): Double;
var
  NumCells, Ix, Iy, I, P, Q, Dof: Integer;
  SumRaw, MeanRaw, MinVal, MaxVal, Val, SumFit, MeanFit: Double;
  Wx, Wy, HalfWx, HalfWy, Dx, Dy, Xn, Yn, R2Max, UVal: Double;
  Basis: array[0..5] of Double;
  Ata: TArray<TArray<Double>>;
  Atb, Coeffs: TArray<Double>;
begin
  NumCells := ANx * ANy;
  if (ANx <= 0) or (ANy <= 0) or (Length(AMap) <> NumCells) then
    Exit(100.0);

  SumRaw := 0.0;
  MinVal := 1.0e30;
  MaxVal := -1.0e30;
  for I := 0 to NumCells - 1 do
  begin
    Val := AMap[I];
    SumRaw := SumRaw + Val;
    if Val < MinVal then MinVal := Val;
    if Val > MaxVal then MaxVal := Val;
  end;
  MeanRaw := SumRaw / NumCells;
  if MeanRaw <= 1.0e-12 then
    Exit(100.0);

  if NumCells <= 6 then
    Exit(100.0 * (MaxVal - MinVal) / (2.0 * MeanRaw));

  Wx := Max(1.0e-6, AWidthXMm);
  Wy := Max(1.0e-6, AWidthYMm);
  HalfWx := 0.5 * Wx;
  HalfWy := 0.5 * Wy;
  Dx := Wx / ANx;
  Dy := Wy / ANy;
  R2Max := Max(1.0e-12, HalfWx * HalfWx + HalfWy * HalfWy);

  if AIsRotate then
    Dof := 3
  else
    Dof := 6;

  SetLength(Ata, Dof);
  SetLength(Atb, Dof);
  for P := 0 to Dof - 1 do
  begin
    SetLength(Ata[P], Dof);
    Atb[P] := 0.0;
    for Q := 0 to Dof - 1 do
      Ata[P][Q] := 0.0;
  end;

  for Iy := 0 to ANy - 1 do
  begin
    Yn := (-HalfWy + (Iy + 0.5) * Dy) / HalfWy;
    for Ix := 0 to ANx - 1 do
    begin
      Xn := (-HalfWx + (Ix + 0.5) * Dx) / HalfWx;
      Val := AMap[Iy * ANx + Ix];
      if AIsRotate then
      begin
        UVal := (Sqr(Xn * HalfWx) + Sqr(Yn * HalfWy)) / R2Max;
        Basis[0] := 1.0;
        Basis[1] := UVal;
        Basis[2] := UVal * UVal;
      end
      else
      begin
        Basis[0] := 1.0;
        Basis[1] := Xn;
        Basis[2] := Yn;
        Basis[3] := Xn * Xn;
        Basis[4] := Xn * Yn;
        Basis[5] := Yn * Yn;
      end;

      for P := 0 to Dof - 1 do
      begin
        Atb[P] := Atb[P] + Basis[P] * Val;
        for Q := P to Dof - 1 do
          Ata[P][Q] := Ata[P][Q] + Basis[P] * Basis[Q];
      end;
    end;
  end;

  for P := 0 to Dof - 1 do
  begin
    for Q := 0 to P - 1 do
      Ata[P][Q] := Ata[Q][P];
    Ata[P][P] := Ata[P][P] + 1.0e-10 * NumCells;
  end;

  if not SolveSmallLinearSystem(Ata, Atb, Dof, Coeffs) then
    Exit(100.0 * (MaxVal - MinVal) / (2.0 * MeanRaw));

  MinVal := 1.0e30;
  MaxVal := 0.0;
  SumFit := 0.0;
  for Iy := 0 to ANy - 1 do
  begin
    Yn := (-HalfWy + (Iy + 0.5) * Dy) / HalfWy;
    for Ix := 0 to ANx - 1 do
    begin
      Xn := (-HalfWx + (Ix + 0.5) * Dx) / HalfWx;
      if AIsRotate then
      begin
        UVal := (Sqr(Xn * HalfWx) + Sqr(Yn * HalfWy)) / R2Max;
        Val := Coeffs[0] + Coeffs[1] * UVal + Coeffs[2] * UVal * UVal;
      end
      else
        Val := Coeffs[0] + Coeffs[1] * Xn + Coeffs[2] * Yn +
               Coeffs[3] * Xn * Xn + Coeffs[4] * Xn * Yn + Coeffs[5] * Yn * Yn;
      Val := Max(0.0, Val);
      SumFit := SumFit + Val;
      if Val < MinVal then MinVal := Val;
      if Val > MaxVal then MaxVal := Val;
    end;
  end;

  MeanFit := SumFit / NumCells;
  if MeanFit > 1.0e-12 then
    Result := 100.0 * (MaxVal - MinVal) / (2.0 * MeanFit)
  else
    Result := 100.0;
end;

function ComputeMeanSubstrateMetalFlux(const ATransport: TTransportResult): Double;
var
  S, I, NumCells: Integer;
  SumFlux: Double;
  SpName: string;
begin
  NumCells := ATransport.GridNx * ATransport.GridNy;
  if NumCells <= 0 then
    Exit(0.0);
  SumFlux := 0.0;
  for S := 0 to High(ATransport.SpeciesKinds) do
  begin
    if S <= High(ATransport.SpeciesNames) then
      SpName := ATransport.SpeciesNames[S]
    else
      SpName := '';
    if not IsDepositingMetalSpecies(ATransport.SpeciesKinds[S], SpName) then
      Continue;
    if S > High(ATransport.FluxBySpecies) then
      Continue;
    for I := 0 to Min(NumCells - 1, High(ATransport.FluxBySpecies[S])) do
      SumFlux := SumFlux + ATransport.FluxBySpecies[S][I];
  end;
  Result := SumFlux / NumCells;
end;

procedure ComputeFilmMolarVolumes(const AMat: TMaterialEntry;
  out AVmM, AVmO, AVmN, AUsM, AUsO, AUsN: Double);
var
  StoichO, StoichN: Double;
begin
  AVmM := (AMat.MassAmu / Max(0.01, AMat.DensityGcm3)) / CompoundDepositingMetalFraction(AMat);
  AUsM := Max(1.0, AMat.SurfaceBindingEv);

  if (AMat.Oxide.MetalStoichX > 0.0) and (AMat.Oxide.ReactiveStoichY > 0.0) and
     (AMat.Oxide.DensityGcm3 > 0.0) then
  begin
    StoichO := AMat.Oxide.ReactiveStoichY / AMat.Oxide.MetalStoichX;
    AVmO := (AMat.MassAmu + StoichO * MASS_O_AMU) / AMat.Oxide.DensityGcm3;
    if AMat.Oxide.SurfaceBindingEv > 0.0 then
      AUsO := AMat.Oxide.SurfaceBindingEv
    else
      AUsO := AUsM;
  end
  else
  begin
    AVmO := AVmM;
    AUsO := AUsM;
  end;

  if (AMat.Nitride.MetalStoichX > 0.0) and (AMat.Nitride.ReactiveStoichY > 0.0) and
     (AMat.Nitride.DensityGcm3 > 0.0) then
  begin
    StoichN := AMat.Nitride.ReactiveStoichY / AMat.Nitride.MetalStoichX;
    AVmN := (AMat.MassAmu + StoichN * MASS_N_AMU) / AMat.Nitride.DensityGcm3;
    if AMat.Nitride.SurfaceBindingEv > 0.0 then
      AUsN := AMat.Nitride.SurfaceBindingEv
    else
      AUsN := AUsM;
  end
  else
  begin
    AVmN := AVmM;
    AUsN := AUsM;
  end;
end;

function ComputeSheathResputterFluxForFilm(const ASheath: TSheathResult;
  const AMat: TMaterialEntry; ASplitMolecular: Boolean;
  AFilmZ: Integer; AFilmMass, AFilmUs: Double): Double;
const
  ION_Z: array[0..5] of Integer = (18, 0, 8, 8, 7, 7);
  ION_M: array[0..5] of Double = (
    MASS_AR_AMU, 0.0, MASS_O2_AMU, MASS_O_AMU, MASS_N2_AMU, MASS_N_AMU
  );
var
  K, G, J: Integer;
  SumW, CxSumW, CxFlux, SpeciesFrac, IonY, ProjZ, ProjM, ProjE, Mult, EBin, WBin: Double;
begin
  Result := 0.0;
  if (sfElectronSheathActive in ASheath.Flags) or (ASheath.SheathDropV <= 0.0) or
     (ASheath.EffectivePosIonFluxMm2S <= 0.0) then
    Exit;

  SumW := 0.0;
  for J := 0 to High(ASheath.IonIedWeights) do
    if ASheath.IonIedWeights[J] > 0.0 then
      SumW := SumW + ASheath.IonIedWeights[J];
  if SumW <= 0.0 then
    Exit;

  for K := 0 to 5 do
  begin
    SpeciesFrac := ASheath.IonSpeciesFractions[K];
    if SpeciesFrac <= 0.0 then
      Continue;

    if K = 1 then
    begin
      ProjZ := Max(1, AMat.AtomicNumberZ);
      ProjM := Max(1.0, AMat.MassAmu);
      Mult := 1.0;
    end
    else if ASplitMolecular and (K = 2) then
    begin
      ProjZ := 8;
      ProjM := MASS_O_AMU;
      Mult := 2.0;
    end
    else if ASplitMolecular and (K = 4) then
    begin
      ProjZ := 7;
      ProjM := MASS_N_AMU;
      Mult := 2.0;
    end
    else
    begin
      ProjZ := ION_Z[K];
      ProjM := ION_M[K];
      Mult := 1.0;
    end;

    IonY := 0.0;
    for J := 0 to Min(High(ASheath.IonIedBinsEv), High(ASheath.IonIedWeights)) do
    begin
      WBin := ASheath.IonIedWeights[J];
      if WBin <= 0.0 then
        Continue;
      EBin := ASheath.IonIedBinsEv[J];
      if Mult > 1.0 then
        ProjE := 0.5 * EBin
      else
        ProjE := EBin;
      IonY := IonY + (WBin / SumW) * Mult *
        ComputeNormalYamamuraYield(Round(ProjZ), ProjM, AFilmZ, AFilmMass, AFilmUs, ProjE);
    end;

    Result := Result + ASheath.EffectivePosIonFluxMm2S * SpeciesFrac * IonY;
  end;

  for G := 0 to 2 do
  begin
    CxFlux := ASheath.CxGasFluxMm2S[G];
    if (CxFlux <= 0.0) or (Length(ASheath.CxGasBinsEv) = 0) or
       (Length(ASheath.CxGasWeights[G]) = 0) then
      Continue;

    CxSumW := 0.0;
    for J := 0 to Min(High(ASheath.CxGasBinsEv), High(ASheath.CxGasWeights[G])) do
      if ASheath.CxGasWeights[G][J] > 0.0 then
        CxSumW := CxSumW + ASheath.CxGasWeights[G][J];
    if CxSumW <= 0.0 then
      Continue;

    if G = 0 then
    begin
      ProjZ := 18;
      ProjM := MASS_AR_AMU;
      Mult := 1.0;
    end
    else if ASplitMolecular and (G = 1) then
    begin
      ProjZ := 8;
      ProjM := MASS_O_AMU;
      Mult := 2.0;
    end
    else if ASplitMolecular and (G = 2) then
    begin
      ProjZ := 7;
      ProjM := MASS_N_AMU;
      Mult := 2.0;
    end
    else if G = 1 then
    begin
      ProjZ := 8;
      ProjM := MASS_O2_AMU;
      Mult := 1.0;
    end
    else
    begin
      ProjZ := 7;
      ProjM := MASS_N2_AMU;
      Mult := 1.0;
    end;

    IonY := 0.0;
    for J := 0 to Min(High(ASheath.CxGasBinsEv), High(ASheath.CxGasWeights[G])) do
    begin
      WBin := ASheath.CxGasWeights[G][J];
      if WBin <= 0.0 then
        Continue;
      EBin := ASheath.CxGasBinsEv[J];
      if Mult > 1.0 then
        ProjE := 0.5 * EBin
      else
        ProjE := EBin;
      IonY := IonY + (WBin / CxSumW) * Mult *
        ComputeNormalYamamuraYield(Round(ProjZ), ProjM, AFilmZ, AFilmMass, AFilmUs, ProjE);
    end;

    Result := Result + CxFlux * IonY;
  end;
end;

function BuildSheathInputFromProject(const AProject: TPvdProject;
  const AMat: TMaterialEntry; ATotalPowerW, APressureArPa, APressureO2Pa,
  APressureN2Pa: Double; ASourceIdx: Integer = 0): TSheathInput;
begin
  Result := Default(TSheathInput);
  Result.BiasMode := AProject.Substrate.BiasMode;
  Result.BiasV := AProject.Substrate.BiasV;
  Result.BiasOffV := AProject.Substrate.BiasOffV;
  Result.BiasFreqKHz := AProject.Substrate.BiasFreqKHz;
  Result.BiasDuty := AProject.Substrate.BiasDuty;
  Result.IsInsulating := AProject.Substrate.IsInsulating;
  Result.SubThicknessMm := AProject.Substrate.ThicknessMm;
  Result.SubEpsilonR := AProject.Substrate.EpsilonR;
  Result.HolderAreaMm2 := AProject.Substrate.HolderAreaMm2;
  if Result.HolderAreaMm2 <= 0.0 then
    Result.HolderAreaMm2 := AProject.Chamber.HolderAreaMm2;
  Result.WallAreaMm2 := AProject.Chamber.WallAreaMm2;
  Result.PlasmaVp0V := AProject.Plasma.Vp0V;
  Result.RfVpAmplitudeV := AProject.Plasma.RfVpAmplitudeV;
  Result.ElectronTempEv := AProject.Plasma.ElectronTempEv;
  Result.NiScale := AProject.Plasma.NiScale;
  Result.MetalIonFrac := AProject.Plasma.MetalIonFrac;
  Result.DissocO2Frac := AProject.Plasma.DissocO2Frac;
  Result.DissocN2Frac := AProject.Plasma.DissocN2Frac;
  Result.PressureArPa := APressureArPa;
  Result.PressureO2Pa := APressureO2Pa;
  Result.PressureN2Pa := APressureN2Pa;
  Result.GasTempK := AProject.Gas.GasTempK;
  Result.DischargePowerW := ATotalPowerW;
  if Length(AProject.Sources) > 0 then
    Result.LiftDMm := AProject.Sources[EnsureRange(ASourceIdx, 0, High(AProject.Sources))].Pose.LiftZMm;
  Result.TargetMassAmu := AMat.MassAmu;
end;

function ResolveProjectSubstrateMaterial(const AProject: TPvdProject;
  out ASubMat: TMaterialEntry; out ASubAtomVolA3: Double): Boolean;
var
  Lib: TMaterialLibrary;
  Sym: string;
begin
  ASubMat := Default(TMaterialEntry);
  ASubAtomVolA3 := 0.0;
  Sym := Trim(AProject.Substrate.SubstrateMaterialSymbol);
  if Sym = '' then
    Sym := 'Si';
  Lib := TMaterialLibrary.Create;
  try
    Lib.LoadFromFile(ResolveDataFilePath('materials.json'));
    Result := Lib.FindBySymbol(Sym, ASubMat) and (not ASubMat.IsGas);
    if not Result then
      Result := Lib.FindBySymbol('Si', ASubMat) and (not ASubMat.IsGas);
  finally
    Lib.Free;
  end;
  if Result then
    ASubAtomVolA3 := ((Max(1.0, ASubMat.MassAmu) / Max(1.0e-6, ASubMat.DensityGCm3)) / AVOGADRO) * 1.0e10;
end;

procedure PopulateTransportSubstrateEtchConfig(const AProject: TPvdProject;
  var ACfg: TTransportConfig);
var
  SubMat: TMaterialEntry;
  SubAtomVol: Double;
begin
  if AProject.Substrate.AllowSubstrateEtching and
     ResolveProjectSubstrateMaterial(AProject, SubMat, SubAtomVol) then
  begin
    ACfg.AllowSubstrateEtching := True;
    ACfg.SubstrateZ := Max(1, SubMat.AtomicNumberZ);
    ACfg.SubstrateMassAmu := Max(1.0, SubMat.MassAmu);
    ACfg.SubstrateUsEv := Max(0.5, SubMat.SurfaceBindingEv);
    ACfg.SubstrateAtomVolA3 := SubAtomVol;
  end
  else
  begin
    ACfg.AllowSubstrateEtching := False;
    ACfg.SubstrateZ := 0;
    ACfg.SubstrateMassAmu := 0.0;
    ACfg.SubstrateUsEv := 0.0;
    ACfg.SubstrateAtomVolA3 := 0.0;
  end;
end;

procedure ApplySheathIonResputteringWithUnderlayer(const AProject: TPvdProject;
  const AMat: TMaterialEntry; ATotalPowerW, APressureArPa, APressureO2Pa,
  APressureN2Pa: Double; var ATransport: TTransportResult;
  ASourceIdx: Integer; AMetalFluxOverride: Double;
  const APriorCoalescedThick: TArray<Double>; AHasPriorTopMat: Boolean;
  const APriorTopMat: TMaterialEntry);
const
  COALESCENCE_THICK_A = 5.0;
var
  GridNx, GridNy, NumCells, Ix, Iy, I, RIdx, K, S, SrcIdx: Integer;
  WidthX, WidthY, Dx, Dy, Xc, Yc, SrcX, SrcY, RMax, RVal, TInterp: Double;
  DepTimeSec, MeanMetalFlux, VmM, VmO, VmN, UsM, UsO, UsN: Double;
  PrevVmM, PrevVmO, PrevVmN, PrevUsM, PrevUsO, PrevUsN, PrevVmEff, PrevUsEff, PrevAtomVolEff: Double;
  ThetaO, ThetaN, ThetaM, VmEff, UsEff, AtomVolEff, ResputFlux, ResputFluxSub, ResputFluxPrev: Double;
  OldThick, NewThick, ScaleLayer, FilmErodeCap, TFracSub: Double;
  PriorThick, StepGross, JArrCond, PrevErodeCap: Double;
  AllowSubEtch, HasPriorArr, HandledNucleation: Boolean;
  SubMat: TMaterialEntry;
  SubAtomVolA3: Double;
  SheathIn: TSheathInput;
  RingRadii: TArray<Double>;
  RingSheaths: TArray<TSheathResult>;
  SeedBase: UInt64;
begin
  if not AProject.Substrate.IncludeIonBiasResputtering then
    Exit;
  GridNx := ATransport.GridNx;
  GridNy := ATransport.GridNy;
  NumCells := GridNx * GridNy;
  DepTimeSec := AProject.Simulation.DepositionTimeSec;
  if (NumCells <= 0) or (Length(ATransport.ThicknessAngstrom) <> NumCells) or
     (DepTimeSec <= 0.0) or (Length(AProject.Sources) = 0) then
    Exit;

  WidthX := AProject.Substrate.WidthXMm;
  if WidthX <= 0.0 then
    WidthX := AProject.Chamber.SubstrateWidthXMm;
  WidthY := AProject.Substrate.WidthYMm;
  if WidthY <= 0.0 then
    WidthY := AProject.Chamber.SubstrateWidthYMm;
  if (WidthX <= 0.0) or (WidthY <= 0.0) then
    Exit;

  AllowSubEtch := AProject.Substrate.AllowSubstrateEtching and
    ResolveProjectSubstrateMaterial(AProject, SubMat, SubAtomVolA3);
  HasPriorArr := Length(APriorCoalescedThick) = NumCells;
  if AHasPriorTopMat then
    ComputeFilmMolarVolumes(APriorTopMat, PrevVmM, PrevVmO, PrevVmN, PrevUsM, PrevUsO, PrevUsN)
  else
  begin
    PrevVmM := 0.0; PrevVmO := 0.0; PrevVmN := 0.0;
    PrevUsM := 0.0; PrevUsO := 0.0; PrevUsN := 0.0;
  end;

  SrcIdx := EnsureRange(ASourceIdx, 0, High(AProject.Sources));
  if AProject.Substrate.Motion = smRotate then
  begin
    SrcX := 0.0;
    SrcY := 0.0;
  end
  else
  begin
    SrcX := AProject.Sources[SrcIdx].Pose.CenterXMm;
    SrcY := AProject.Sources[SrcIdx].Pose.CenterYMm;
  end;
  RMax := Hypot(0.5 * WidthX + Abs(SrcX), 0.5 * WidthY + Abs(SrcY));
  if RMax <= 1.0e-6 then
    RMax := 1.0;

  SheathIn := BuildSheathInputFromProject(AProject, AMat, ATotalPowerW,
    APressureArPa, APressureO2Pa, APressureN2Pa, SrcIdx);

  if AMetalFluxOverride >= 0.0 then
    MeanMetalFlux := AMetalFluxOverride
  else
    MeanMetalFlux := ComputeMeanSubstrateMetalFlux(ATransport);
  SeedBase := AProject.Simulation.Seed;
  if SeedBase = 0 then
    SeedBase := 42;

  SetLength(RingRadii, RESPUTTER_RADIAL_RINGS);
  SetLength(RingSheaths, RESPUTTER_RADIAL_RINGS);
  for RIdx := 0 to RESPUTTER_RADIAL_RINGS - 1 do
  begin
    RingRadii[RIdx] := RMax * (RIdx / (RESPUTTER_RADIAL_RINGS - 1));
    SheathIn.RadialOffsetMm := RingRadii[RIdx];
    RingSheaths[RIdx] := SolveBipolarSheath(SheathIn, MeanMetalFlux,
      DeriveStreamSeed(SeedBase, UInt64(RIdx + 1)));
  end;

  ComputeFilmMolarVolumes(AMat, VmM, VmO, VmN, UsM, UsO, UsN);
  Dx := WidthX / GridNx;
  Dy := WidthY / GridNy;

  for Iy := 0 to GridNy - 1 do
  begin
    Yc := -0.5 * WidthY + (Iy + 0.5) * Dy;
    for Ix := 0 to GridNx - 1 do
    begin
      I := Iy * GridNx + Ix;
      OldThick := ATransport.ThicknessAngstrom[I];
      if (not AllowSubEtch) and (OldThick <= 0.0) then
        Continue;

      Xc := -0.5 * WidthX + (Ix + 0.5) * Dx;
      RVal := EnsureRange(Hypot(Xc - SrcX, Yc - SrcY), 0.0, RMax);
      K := Floor((RVal / RMax) * (RESPUTTER_RADIAL_RINGS - 1));
      if K >= RESPUTTER_RADIAL_RINGS - 1 then
      begin
        K := RESPUTTER_RADIAL_RINGS - 2;
        TInterp := 1.0;
      end
      else
        TInterp := EnsureRange((RVal - RingRadii[K]) / Max(1.0e-12, RingRadii[K + 1] - RingRadii[K]), 0.0, 1.0);

      if OldThick > 0.0 then
      begin
        if I <= High(ATransport.SubstrateThetaO) then
          ThetaO := EnsureRange(ATransport.SubstrateThetaO[I], 0.0, 1.0)
        else
          ThetaO := 0.0;
        if I <= High(ATransport.SubstrateThetaN) then
          ThetaN := EnsureRange(ATransport.SubstrateThetaN[I], 0.0, 1.0)
        else
          ThetaN := 0.0;
        ThetaM := Max(0.0, 1.0 - ThetaO - ThetaN);
        VmEff := ThetaM * VmM + ThetaO * VmO + ThetaN * VmN;
        UsEff := ThetaM * UsM + ThetaO * UsO + ThetaN * UsN;
        AtomVolEff := (VmEff / AVOGADRO) * 1.0e10;

        if HasPriorArr then
          PriorThick := Max(0.0, APriorCoalescedThick[I])
        else
          PriorThick := 0.0;
        StepGross := Max(0.0, OldThick - PriorThick);
        JArrCond := StepGross / (DepTimeSec * Max(1.0e-30, AtomVolEff));

        HandledNucleation := False;
        if AllowSubEtch then
        begin
          if PriorThick < COALESCENCE_THICK_A then
          begin
            ResputFluxSub := (1.0 - TInterp) * ComputeSheathResputterFluxForFilm(
                RingSheaths[K], AMat, AProject.Simulation.SplitMolecularImpacts,
                Max(1, SubMat.AtomicNumberZ), Max(1.0, SubMat.MassAmu), Max(0.5, SubMat.SurfaceBindingEv)) +
              TInterp * ComputeSheathResputterFluxForFilm(
                RingSheaths[K + 1], AMat, AProject.Simulation.SplitMolecularImpacts,
                Max(1, SubMat.AtomicNumberZ), Max(1.0, SubMat.MassAmu), Max(0.5, SubMat.SurfaceBindingEv));
            if ResputFluxSub > JArrCond then
            begin
              NewThick := -(ResputFluxSub - JArrCond) * DepTimeSec * SubAtomVolA3;
              ATransport.ThicknessAngstrom[I] := NewThick;
              if Length(ATransport.SourceThicknessAngstrom) = 1 then
              begin
                if I <= High(ATransport.SourceThicknessAngstrom[0]) then
                  ATransport.SourceThicknessAngstrom[0][I] := NewThick;
              end
              else
                for S := 0 to High(ATransport.SourceThicknessAngstrom) do
                  if I <= High(ATransport.SourceThicknessAngstrom[S]) then
                    ATransport.SourceThicknessAngstrom[S][I] := 0.0;
              HandledNucleation := True;
            end;
          end
          else if AHasPriorTopMat then
          begin
            PrevVmEff := ThetaM * PrevVmM + ThetaO * PrevVmO + ThetaN * PrevVmN;
            PrevUsEff := Max(0.5, ThetaM * PrevUsM + ThetaO * PrevUsO + ThetaN * PrevUsN);
            PrevAtomVolEff := (PrevVmEff / AVOGADRO) * 1.0e10 *
              (ThetaM * CompoundDepositingMetalFraction(APriorTopMat) + ThetaO + ThetaN);
            ResputFluxPrev := (1.0 - TInterp) * ComputeSheathResputterFluxForFilm(
                RingSheaths[K], AMat, AProject.Simulation.SplitMolecularImpacts,
                Max(1, APriorTopMat.AtomicNumberZ), Max(1.0, APriorTopMat.MassAmu), PrevUsEff) +
              TInterp * ComputeSheathResputterFluxForFilm(
                RingSheaths[K + 1], AMat, AProject.Simulation.SplitMolecularImpacts,
                Max(1, APriorTopMat.AtomicNumberZ), Max(1.0, APriorTopMat.MassAmu), PrevUsEff);
            if ResputFluxPrev > JArrCond then
            begin
              PrevErodeCap := (ResputFluxPrev - JArrCond) * DepTimeSec * PrevAtomVolEff;
              if PrevErodeCap <= PriorThick then
                NewThick := PriorThick - PrevErodeCap
              else
              begin
                TFracSub := 1.0 - (PriorThick / PrevErodeCap);
                ResputFluxSub := (1.0 - TInterp) * ComputeSheathResputterFluxForFilm(
                    RingSheaths[K], AMat, AProject.Simulation.SplitMolecularImpacts,
                    Max(1, SubMat.AtomicNumberZ), Max(1.0, SubMat.MassAmu), Max(0.5, SubMat.SurfaceBindingEv)) +
                  TInterp * ComputeSheathResputterFluxForFilm(
                    RingSheaths[K + 1], AMat, AProject.Simulation.SplitMolecularImpacts,
                    Max(1, SubMat.AtomicNumberZ), Max(1.0, SubMat.MassAmu), Max(0.5, SubMat.SurfaceBindingEv));
                if ResputFluxSub > JArrCond then
                  NewThick := -(ResputFluxSub - JArrCond) * (TFracSub * DepTimeSec) * SubAtomVolA3
                else
                begin
                  ResputFlux := (1.0 - TInterp) * ComputeSheathResputterFluxForFilm(
                      RingSheaths[K], AMat, AProject.Simulation.SplitMolecularImpacts,
                      Max(1, AMat.AtomicNumberZ), Max(1.0, AMat.MassAmu), UsEff) +
                    TInterp * ComputeSheathResputterFluxForFilm(
                      RingSheaths[K + 1], AMat, AProject.Simulation.SplitMolecularImpacts,
                      Max(1, AMat.AtomicNumberZ), Max(1.0, AMat.MassAmu), UsEff);
                  FilmErodeCap := ResputFlux * DepTimeSec * AtomVolEff *
                    (ThetaM * CompoundDepositingMetalFraction(AMat) + ThetaO + ThetaN);
                  NewThick := Max(0.0, (StepGross - FilmErodeCap) * TFracSub);
                end;
              end;
              ATransport.ThicknessAngstrom[I] := NewThick;
              HandledNucleation := True;
            end;
          end;
        end;

        if not HandledNucleation then
        begin
          ResputFlux := (1.0 - TInterp) * ComputeSheathResputterFluxForFilm(
              RingSheaths[K], AMat, AProject.Simulation.SplitMolecularImpacts,
              Max(1, AMat.AtomicNumberZ), Max(1.0, AMat.MassAmu), UsEff) +
            TInterp * ComputeSheathResputterFluxForFilm(
              RingSheaths[K + 1], AMat, AProject.Simulation.SplitMolecularImpacts,
              Max(1, AMat.AtomicNumberZ), Max(1.0, AMat.MassAmu), UsEff);

          if ResputFlux > 0.0 then
          begin
            FilmErodeCap := ResputFlux * DepTimeSec * AtomVolEff *
              (ThetaM * CompoundDepositingMetalFraction(AMat) + ThetaO + ThetaN);
            if (not AllowSubEtch) or (FilmErodeCap <= OldThick) then
            begin
              NewThick := Max(0.0, OldThick - FilmErodeCap);
              ATransport.ThicknessAngstrom[I] := NewThick;
              ScaleLayer := NewThick / OldThick;
              for S := 0 to High(ATransport.SourceThicknessAngstrom) do
                if I <= High(ATransport.SourceThicknessAngstrom[S]) then
                  ATransport.SourceThicknessAngstrom[S][I] :=
                    ATransport.SourceThicknessAngstrom[S][I] * ScaleLayer;
            end
            else
            begin
              TFracSub := 1.0 - (OldThick / FilmErodeCap);
              ResputFluxSub := (1.0 - TInterp) * ComputeSheathResputterFluxForFilm(
                  RingSheaths[K], AMat, AProject.Simulation.SplitMolecularImpacts,
                  Max(1, SubMat.AtomicNumberZ), Max(1.0, SubMat.MassAmu), Max(0.5, SubMat.SurfaceBindingEv)) +
                TInterp * ComputeSheathResputterFluxForFilm(
                  RingSheaths[K + 1], AMat, AProject.Simulation.SplitMolecularImpacts,
                  Max(1, SubMat.AtomicNumberZ), Max(1.0, SubMat.MassAmu), Max(0.5, SubMat.SurfaceBindingEv));
              if ResputFluxSub > JArrCond then
                NewThick := -(ResputFluxSub - JArrCond) * (TFracSub * DepTimeSec) * SubAtomVolA3
              else
                NewThick := 0.0;
              ATransport.ThicknessAngstrom[I] := NewThick;
              if Length(ATransport.SourceThicknessAngstrom) = 1 then
              begin
                if I <= High(ATransport.SourceThicknessAngstrom[0]) then
                  ATransport.SourceThicknessAngstrom[0][I] := NewThick;
              end
              else
                for S := 0 to High(ATransport.SourceThicknessAngstrom) do
                  if I <= High(ATransport.SourceThicknessAngstrom[S]) then
                    ATransport.SourceThicknessAngstrom[S][I] := 0.0;
            end;
          end;
        end;
      end
      else
      begin
        ResputFluxSub := (1.0 - TInterp) * ComputeSheathResputterFluxForFilm(
            RingSheaths[K], AMat, AProject.Simulation.SplitMolecularImpacts,
            Max(1, SubMat.AtomicNumberZ), Max(1.0, SubMat.MassAmu), Max(0.5, SubMat.SurfaceBindingEv)) +
          TInterp * ComputeSheathResputterFluxForFilm(
            RingSheaths[K + 1], AMat, AProject.Simulation.SplitMolecularImpacts,
            Max(1, SubMat.AtomicNumberZ), Max(1.0, SubMat.MassAmu), Max(0.5, SubMat.SurfaceBindingEv));
        if ResputFluxSub > 0.0 then
        begin
          NewThick := OldThick - ResputFluxSub * DepTimeSec * SubAtomVolA3;
          ATransport.ThicknessAngstrom[I] := NewThick;
          if (Length(ATransport.SourceThicknessAngstrom) = 1) and
             (I <= High(ATransport.SourceThicknessAngstrom[0])) then
            ATransport.SourceThicknessAngstrom[0][I] := NewThick;
        end;
      end;
    end;
  end;
end;

procedure ApplySheathIonResputteringToMap(const AProject: TPvdProject;
  const AMat: TMaterialEntry; ATotalPowerW, APressureArPa, APressureO2Pa,
  APressureN2Pa: Double; var ATransport: TTransportResult;
  ASourceIdx: Integer; AMetalFluxOverride: Double);
var
  EmptyMat: TMaterialEntry;
begin
  EmptyMat := Default(TMaterialEntry);
  ApplySheathIonResputteringWithUnderlayer(AProject, AMat, ATotalPowerW,
    APressureArPa, APressureO2Pa, APressureN2Pa, ATransport, ASourceIdx,
    AMetalFluxOverride, nil, False, EmptyMat);
end;

procedure ApplySheathResputteringForProject(const AProject: TPvdProject;
  const AMats: TArray<TMaterialEntry>; ATotalPowerW, APressureArPa,
  APressureO2Pa, APressureN2Pa: Double; var ATransport: TTransportResult);
var
  S, I, Ix, Iy, K, RIdx, NumSources, GridNx, GridNy, NumCells: Integer;
  SumW, W, EffMass, SrcPower, MeanMetalFlux, LayerMetalFlux, TotalThickSum, LayerThickSum: Double;
  WidthX, WidthY, Dx, Dy, Xc, Yc, SrcX, SrcY, RMax, RVal, TInterp, DepTimeSec: Double;
  ThetaO, ThetaN, ThetaM, VmEff, UsEff, AtomVolEff, ResputFlux, ResputFluxSub: Double;
  SumAtomWeight, CellTotalNew, FracS, OldThickS, NewThickS, OldTotalThick: Double;
  TotalFilmErodeCap, TFracSub, SubEtchDelta, StepGross, PrevTotal, NewTotal, JArrCondTot: Double;
  AllowSubEtch, HasPriorTopMat, AnyCoalescedAfter: Boolean;
  SubMat, SheathMat, PriorTopMat: TMaterialEntry;
  SubAtomVolA3: Double;
  SheathIn: TSheathInput;
  RingRadii: TArray<Double>;
  RingSheaths: TArray<TSheathResult>;
  VmM, VmO, VmN, UsM, UsO, UsN, FallbackW, AtomVolCell, AtomWeightCell, UsCell, ErodeCapCell: TArray<Double>;
  TotalThick, FilmAboveSub, SubCrater, PriorSnap: TArray<Double>;
  LayerTransport: TTransportResult;
  HasSourceMaps: Boolean;
  SeedBase: UInt64;
begin
  if (not AProject.Substrate.IncludeIonBiasResputtering) or
     (Length(AProject.Sources) = 0) or (Length(AMats) = 0) then
    Exit;

  if Length(AProject.Sources) = 1 then
  begin
    ApplySheathIonResputteringToMap(AProject, AMats[0], ATotalPowerW,
      APressureArPa, APressureO2Pa, APressureN2Pa, ATransport, 0);
    Exit;
  end;

  GridNx := ATransport.GridNx;
  GridNy := ATransport.GridNy;
  NumCells := Length(ATransport.ThicknessAngstrom);
  if (NumCells <= 0) or (NumCells <> GridNx * GridNy) then
    Exit;

  AllowSubEtch := AProject.Substrate.AllowSubstrateEtching and
    ResolveProjectSubstrateMaterial(AProject, SubMat, SubAtomVolA3);

  NumSources := Min(Length(AProject.Sources), Length(AMats));
  if (AProject.SourceMode = srmSequential) and
     (Length(ATransport.SourceThicknessAngstrom) = Length(AProject.Sources)) then
  begin
    MeanMetalFlux := ComputeMeanSubstrateMetalFlux(ATransport);
    TotalThickSum := 0.0;
    for I := 0 to NumCells - 1 do
      TotalThickSum := TotalThickSum + Max(0.0, ATransport.ThicknessAngstrom[I]);

    SetLength(TotalThick, NumCells);
    for I := 0 to NumCells - 1 do
      TotalThick[I] := 0.0;

    if not AllowSubEtch then
    begin
      for S := 0 to NumSources - 1 do
      begin
        if Length(ATransport.SourceThicknessAngstrom[S]) <> NumCells then
          Continue;
        LayerThickSum := 0.0;
        for I := 0 to NumCells - 1 do
          LayerThickSum := LayerThickSum + Max(0.0, ATransport.SourceThicknessAngstrom[S][I]);
        if TotalThickSum > 1.0e-12 then
          LayerMetalFlux := MeanMetalFlux * (LayerThickSum / TotalThickSum)
        else
          LayerMetalFlux := MeanMetalFlux / NumSources;

        LayerTransport := ATransport;
        LayerTransport.ThicknessAngstrom := Copy(ATransport.SourceThicknessAngstrom[S]);
        LayerTransport.SourceThicknessAngstrom := nil;
        if AProject.Sources[S].DischargePowerW > 0.0 then
          SrcPower := AProject.Sources[S].DischargePowerW
        else
          SrcPower := ATotalPowerW / NumSources;
        ApplySheathIonResputteringToMap(AProject, AMats[S], SrcPower,
          APressureArPa, APressureO2Pa, APressureN2Pa, LayerTransport, S, LayerMetalFlux);
        ATransport.SourceThicknessAngstrom[S] := LayerTransport.ThicknessAngstrom;
        for I := 0 to NumCells - 1 do
          TotalThick[I] := TotalThick[I] + LayerTransport.ThicknessAngstrom[I];
      end;
      ATransport.ThicknessAngstrom := TotalThick;
      Exit;
    end;

    SetLength(FilmAboveSub, NumCells);
    SetLength(SubCrater, NumCells);
    for I := 0 to NumCells - 1 do
    begin
      FilmAboveSub[I] := 0.0;
      SubCrater[I] := 0.0;
    end;
    HasPriorTopMat := False;
    PriorTopMat := Default(TMaterialEntry);
    for S := 0 to NumSources - 1 do
    begin
      if Length(ATransport.SourceThicknessAngstrom[S]) <> NumCells then
        Continue;
      LayerThickSum := 0.0;
      for I := 0 to NumCells - 1 do
        LayerThickSum := LayerThickSum + Max(0.0, ATransport.SourceThicknessAngstrom[S][I]);
      if TotalThickSum > 1.0e-12 then
        LayerMetalFlux := MeanMetalFlux * (LayerThickSum / TotalThickSum)
      else
        LayerMetalFlux := MeanMetalFlux / NumSources;

      PriorSnap := Copy(FilmAboveSub);
      LayerTransport := ATransport;
      SetLength(LayerTransport.ThicknessAngstrom, NumCells);
      LayerTransport.SourceThicknessAngstrom := nil;
      for I := 0 to NumCells - 1 do
      begin
        StepGross := ATransport.SourceThicknessAngstrom[S][I];
        if StepGross >= 0.0 then
          LayerTransport.ThicknessAngstrom[I] := FilmAboveSub[I] + StepGross
        else if FilmAboveSub[I] + StepGross >= 0.0 then
          LayerTransport.ThicknessAngstrom[I] := FilmAboveSub[I] + StepGross
        else
        begin
          SubCrater[I] := SubCrater[I] + (FilmAboveSub[I] + StepGross);
          PriorSnap[I] := 0.0;
          LayerTransport.ThicknessAngstrom[I] := 0.0;
        end;
      end;

      if AProject.Sources[S].DischargePowerW > 0.0 then
        SrcPower := AProject.Sources[S].DischargePowerW
      else
        SrcPower := ATotalPowerW / NumSources;
      ApplySheathIonResputteringWithUnderlayer(AProject, AMats[S], SrcPower,
        APressureArPa, APressureO2Pa, APressureN2Pa, LayerTransport, S,
        LayerMetalFlux, PriorSnap, HasPriorTopMat, PriorTopMat);

      AnyCoalescedAfter := False;
      for I := 0 to NumCells - 1 do
      begin
        PrevTotal := TotalThick[I];
        if LayerTransport.ThicknessAngstrom[I] >= 0.0 then
        begin
          if LayerTransport.ThicknessAngstrom[I] > PriorSnap[I] + 1.0e-6 then
            AnyCoalescedAfter := True;
          FilmAboveSub[I] := LayerTransport.ThicknessAngstrom[I];
        end
        else
        begin
          FilmAboveSub[I] := 0.0;
          SubCrater[I] := SubCrater[I] + LayerTransport.ThicknessAngstrom[I];
        end;
        NewTotal := FilmAboveSub[I] + SubCrater[I];
        ATransport.SourceThicknessAngstrom[S][I] := NewTotal - PrevTotal;
        TotalThick[I] := NewTotal;
      end;
      if AnyCoalescedAfter then
      begin
        PriorTopMat := AMats[S];
        HasPriorTopMat := True;
      end;
    end;
    ATransport.ThicknessAngstrom := TotalThick;
    Exit;
  end;

  DepTimeSec := AProject.Simulation.DepositionTimeSec;
  if DepTimeSec <= 0.0 then
    Exit;

  WidthX := AProject.Substrate.WidthXMm;
  if WidthX <= 0.0 then
    WidthX := AProject.Chamber.SubstrateWidthXMm;
  WidthY := AProject.Substrate.WidthYMm;
  if WidthY <= 0.0 then
    WidthY := AProject.Chamber.SubstrateWidthYMm;
  if (WidthX <= 0.0) or (WidthY <= 0.0) then
    Exit;

  SetLength(VmM, NumSources);
  SetLength(VmO, NumSources);
  SetLength(VmN, NumSources);
  SetLength(UsM, NumSources);
  SetLength(UsO, NumSources);
  SetLength(UsN, NumSources);
  SetLength(FallbackW, NumSources);
  SetLength(AtomVolCell, NumSources);
  SetLength(AtomWeightCell, NumSources);
  SetLength(UsCell, NumSources);
  SetLength(ErodeCapCell, NumSources);

  SumW := 0.0;
  EffMass := 0.0;
  for S := 0 to NumSources - 1 do
  begin
    ComputeFilmMolarVolumes(AMats[S], VmM[S], VmO[S], VmN[S], UsM[S], UsO[S], UsN[S]);
    W := Max(0.0, AProject.Sources[S].DischargePowerW);
    if W <= 0.0 then
      W := Max(1.0, AProject.Sources[S].IonCurrentA);
    FallbackW[S] := W;
    SumW := SumW + W;
    EffMass := EffMass + W * AMats[S].MassAmu;
  end;
  if SumW <= 0.0 then
    SumW := 1.0;
  for S := 0 to NumSources - 1 do
    FallbackW[S] := FallbackW[S] / SumW;

  SheathMat := AMats[0];
  SheathMat.MassAmu := Max(1.0, EffMass / SumW);
  if AProject.Substrate.Motion = smRotate then
  begin
    SrcX := 0.0;
    SrcY := 0.0;
  end
  else
  begin
    SrcX := 0.0;
    SrcY := 0.0;
    for S := 0 to NumSources - 1 do
    begin
      SrcX := SrcX + FallbackW[S] * AProject.Sources[S].Pose.CenterXMm;
      SrcY := SrcY + FallbackW[S] * AProject.Sources[S].Pose.CenterYMm;
    end;
  end;
  RMax := Hypot(0.5 * WidthX + Abs(SrcX), 0.5 * WidthY + Abs(SrcY));
  if RMax <= 1.0e-6 then
    RMax := 1.0;

  SheathIn := BuildSheathInputFromProject(AProject, SheathMat, ATotalPowerW,
    APressureArPa, APressureO2Pa, APressureN2Pa, 0);
  MeanMetalFlux := ComputeMeanSubstrateMetalFlux(ATransport);
  SeedBase := AProject.Simulation.Seed;
  if SeedBase = 0 then
    SeedBase := 42;

  SetLength(RingRadii, RESPUTTER_RADIAL_RINGS);
  SetLength(RingSheaths, RESPUTTER_RADIAL_RINGS);
  for RIdx := 0 to RESPUTTER_RADIAL_RINGS - 1 do
  begin
    RingRadii[RIdx] := RMax * (RIdx / (RESPUTTER_RADIAL_RINGS - 1));
    SheathIn.RadialOffsetMm := RingRadii[RIdx];
    RingSheaths[RIdx] := SolveBipolarSheath(SheathIn, MeanMetalFlux,
      DeriveStreamSeed(SeedBase, UInt64(RIdx + 1)));
  end;

  HasSourceMaps := (Length(ATransport.SourceThicknessAngstrom) >= NumSources);
  if HasSourceMaps then
    for S := 0 to NumSources - 1 do
      if Length(ATransport.SourceThicknessAngstrom[S]) <> NumCells then
      begin
        HasSourceMaps := False;
        Break;
      end;

  Dx := WidthX / GridNx;
  Dy := WidthY / GridNy;
  for Iy := 0 to GridNy - 1 do
  begin
    Yc := -0.5 * WidthY + (Iy + 0.5) * Dy;
    for Ix := 0 to GridNx - 1 do
    begin
      I := Iy * GridNx + Ix;
      OldTotalThick := ATransport.ThicknessAngstrom[I];
      if (not AllowSubEtch) and (OldTotalThick <= 0.0) then
        Continue;

      Xc := -0.5 * WidthX + (Ix + 0.5) * Dx;
      RVal := EnsureRange(Hypot(Xc - SrcX, Yc - SrcY), 0.0, RMax);
      K := Floor((RVal / RMax) * (RESPUTTER_RADIAL_RINGS - 1));
      if K >= RESPUTTER_RADIAL_RINGS - 1 then
      begin
        K := RESPUTTER_RADIAL_RINGS - 2;
        TInterp := 1.0;
      end
      else
        TInterp := EnsureRange((RVal - RingRadii[K]) / Max(1.0e-12, RingRadii[K + 1] - RingRadii[K]), 0.0, 1.0);

      if OldTotalThick > 0.0 then
      begin
        if I <= High(ATransport.SubstrateThetaO) then
          ThetaO := EnsureRange(ATransport.SubstrateThetaO[I], 0.0, 1.0)
        else
          ThetaO := 0.0;
        if I <= High(ATransport.SubstrateThetaN) then
          ThetaN := EnsureRange(ATransport.SubstrateThetaN[I], 0.0, 1.0)
        else
          ThetaN := 0.0;
        ThetaM := Max(0.0, 1.0 - ThetaO - ThetaN);

        SumAtomWeight := 0.0;
        for S := 0 to NumSources - 1 do
        begin
          VmEff := ThetaM * VmM[S] + ThetaO * VmO[S] + ThetaN * VmN[S];
          UsEff := ThetaM * UsM[S] + ThetaO * UsO[S] + ThetaN * UsN[S];
          AtomVolEff := Max(1.0e-30, (VmEff / AVOGADRO) * 1.0e10);
          AtomVolCell[S] := AtomVolEff;
          UsCell[S] := UsEff;
          if HasSourceMaps then
            OldThickS := Max(0.0, ATransport.SourceThicknessAngstrom[S][I])
          else
            OldThickS := OldTotalThick * FallbackW[S];
          AtomWeightCell[S] := OldThickS / AtomVolEff;
          SumAtomWeight := SumAtomWeight + AtomWeightCell[S];
        end;

        if SumAtomWeight <= 0.0 then
          Continue;

        if AllowSubEtch then
        begin
          JArrCondTot := SumAtomWeight / DepTimeSec;
          ResputFluxSub := (1.0 - TInterp) * ComputeSheathResputterFluxForFilm(
              RingSheaths[K], SheathMat, AProject.Simulation.SplitMolecularImpacts,
              Max(1, SubMat.AtomicNumberZ), Max(1.0, SubMat.MassAmu), Max(0.5, SubMat.SurfaceBindingEv)) +
            TInterp * ComputeSheathResputterFluxForFilm(
              RingSheaths[K + 1], SheathMat, AProject.Simulation.SplitMolecularImpacts,
              Max(1, SubMat.AtomicNumberZ), Max(1.0, SubMat.MassAmu), Max(0.5, SubMat.SurfaceBindingEv));
          if ResputFluxSub > JArrCondTot then
          begin
            SubEtchDelta := -(ResputFluxSub - JArrCondTot) * DepTimeSec * SubAtomVolA3;
            ATransport.ThicknessAngstrom[I] := SubEtchDelta;
            if HasSourceMaps then
              for S := 0 to NumSources - 1 do
                ATransport.SourceThicknessAngstrom[S][I] := SubEtchDelta * FallbackW[S];
            Continue;
          end;
        end;

        TotalFilmErodeCap := 0.0;
        for S := 0 to NumSources - 1 do
        begin
          if HasSourceMaps then
            OldThickS := Max(0.0, ATransport.SourceThicknessAngstrom[S][I])
          else
            OldThickS := OldTotalThick * FallbackW[S];
          FracS := AtomWeightCell[S] / SumAtomWeight;
          if (FracS > 0.0) and (OldThickS > 0.0) then
          begin
            ResputFlux := (1.0 - TInterp) * ComputeSheathResputterFluxForFilm(
                RingSheaths[K], AMats[S], AProject.Simulation.SplitMolecularImpacts,
                Max(1, AMats[S].AtomicNumberZ), Max(1.0, AMats[S].MassAmu), UsCell[S]) +
              TInterp * ComputeSheathResputterFluxForFilm(
                RingSheaths[K + 1], AMats[S], AProject.Simulation.SplitMolecularImpacts,
                Max(1, AMats[S].AtomicNumberZ), Max(1.0, AMats[S].MassAmu), UsCell[S]);
            ErodeCapCell[S] := FracS * ResputFlux * DepTimeSec * AtomVolCell[S] *
              (ThetaM * CompoundDepositingMetalFraction(AMats[S]) + ThetaO + ThetaN);
          end
          else
            ErodeCapCell[S] := 0.0;
          TotalFilmErodeCap := TotalFilmErodeCap + ErodeCapCell[S];
        end;

        if (not AllowSubEtch) or (TotalFilmErodeCap <= OldTotalThick) then
        begin
          CellTotalNew := 0.0;
          for S := 0 to NumSources - 1 do
          begin
            if HasSourceMaps then
              OldThickS := Max(0.0, ATransport.SourceThicknessAngstrom[S][I])
            else
              OldThickS := OldTotalThick * FallbackW[S];
            NewThickS := Max(0.0, OldThickS - ErodeCapCell[S]);
            if HasSourceMaps then
              ATransport.SourceThicknessAngstrom[S][I] := NewThickS;
            CellTotalNew := CellTotalNew + NewThickS;
          end;
          ATransport.ThicknessAngstrom[I] := CellTotalNew;
        end
        else
        begin
          TFracSub := 1.0 - (OldTotalThick / TotalFilmErodeCap);
          ResputFluxSub := (1.0 - TInterp) * ComputeSheathResputterFluxForFilm(
              RingSheaths[K], SheathMat, AProject.Simulation.SplitMolecularImpacts,
              Max(1, SubMat.AtomicNumberZ), Max(1.0, SubMat.MassAmu), Max(0.5, SubMat.SurfaceBindingEv)) +
            TInterp * ComputeSheathResputterFluxForFilm(
              RingSheaths[K + 1], SheathMat, AProject.Simulation.SplitMolecularImpacts,
              Max(1, SubMat.AtomicNumberZ), Max(1.0, SubMat.MassAmu), Max(0.5, SubMat.SurfaceBindingEv));
          JArrCondTot := SumAtomWeight / DepTimeSec;
          if ResputFluxSub > JArrCondTot then
            SubEtchDelta := -(ResputFluxSub - JArrCondTot) * (TFracSub * DepTimeSec) * SubAtomVolA3
          else
            SubEtchDelta := 0.0;
          ATransport.ThicknessAngstrom[I] := SubEtchDelta;
          if HasSourceMaps then
            for S := 0 to NumSources - 1 do
              ATransport.SourceThicknessAngstrom[S][I] := SubEtchDelta * FallbackW[S];
        end;
      end
      else
      begin
        ResputFluxSub := (1.0 - TInterp) * ComputeSheathResputterFluxForFilm(
            RingSheaths[K], SheathMat, AProject.Simulation.SplitMolecularImpacts,
            Max(1, SubMat.AtomicNumberZ), Max(1.0, SubMat.MassAmu), Max(0.5, SubMat.SurfaceBindingEv)) +
          TInterp * ComputeSheathResputterFluxForFilm(
            RingSheaths[K + 1], SheathMat, AProject.Simulation.SplitMolecularImpacts,
            Max(1, SubMat.AtomicNumberZ), Max(1.0, SubMat.MassAmu), Max(0.5, SubMat.SurfaceBindingEv));
        if ResputFluxSub > 0.0 then
        begin
          SubEtchDelta := -ResputFluxSub * DepTimeSec * SubAtomVolA3;
          ATransport.ThicknessAngstrom[I] := OldTotalThick + SubEtchDelta;
          if HasSourceMaps then
            for S := 0 to NumSources - 1 do
              ATransport.SourceThicknessAngstrom[S][I] :=
                ATransport.SourceThicknessAngstrom[S][I] + SubEtchDelta * FallbackW[S];
        end;
      end;
    end;
  end;
end;

procedure ApplySingleFitParam(var AProj: TPvdProject; const ABound: TFitParamBound;
  AVal: Double);
var
  SrcIdx: Integer;
begin
  SrcIdx := ABound.SourceIndex;
  if (Length(AProj.Sources) > 0) and ((SrcIdx < 0) or (SrcIdx > High(AProj.Sources))) then
    SrcIdx := 0;

  case ABound.Param of
    fpRacetrackR0:
      if Length(AProj.Sources) > 0 then
        AProj.Sources[SrcIdx].RacetrackR0Mm := AVal;
    fpRacetrackSigma:
      if Length(AProj.Sources) > 0 then
        AProj.Sources[SrcIdx].RacetrackSigmaRMm := AVal;
    fpRarefactionAlpha:
      AProj.Gas.RarefactionAlpha := AVal;
    fpBergAlphaTargetO2:
      AProj.Reactive.AlphaTargetO2 := AVal;
    fpBergAlphaWallO2:
      AProj.Reactive.AlphaWallO2 := AVal;
    fpBergAlphaTargetN2:
      AProj.Reactive.AlphaTargetN2 := AVal;
    fpBergAlphaWallN2:
      AProj.Reactive.AlphaWallN2 := AVal;
    fpPumpSpeedLps:
      AProj.Gas.PumpSpeedLps := AVal;
    fpBergYieldVoltageExp:
      AProj.Reactive.YieldVoltageExp := AVal;
    fpOMinusYield:
      if Length(AProj.Sources) > 0 then
        AProj.Sources[SrcIdx].NegIonYieldOverride := AVal;
    fpSheathNiScale:
      AProj.Plasma.NiScale := AVal;
    fpSheathVp0:
      AProj.Plasma.Vp0V := AVal;
    fpSheathTe:
      AProj.Plasma.ElectronTempEv := AVal;
    fpMetalIonFrac:
      AProj.Plasma.MetalIonFrac := AVal;
  end;
end;

function ApplyFitVectorToProject(const ABase: TPvdProject;
  const ABounds: TArray<TFitParamBound>; const AX: TArray<Double>): TPvdProject;
var
  I, EnabledCount, K: Integer;
begin
  Result := CloneProjectArrays(ABase);
  EnabledCount := 0;
  for I := 0 to High(ABounds) do
    if ABounds[I].Enabled then
      Inc(EnabledCount);

  if Length(AX) = EnabledCount then
  begin
    K := 0;
    for I := 0 to High(ABounds) do
    begin
      if ABounds[I].Enabled then
      begin
        ApplySingleFitParam(Result, ABounds[I], AX[K]);
        Inc(K);
      end;
    end;
  end
  else if Length(AX) = Length(ABounds) then
  begin
    for I := 0 to High(ABounds) do
      if ABounds[I].Enabled then
        ApplySingleFitParam(Result, ABounds[I], AX[I]);
  end
  else
    raise EArgumentException.CreateFmt(
      'Fit parameter vector length (%d) does not match enabled bounds (%d)',
      [Length(AX), EnabledCount]);
end;

function IsFiniteNum(AVal: Double): Boolean; inline;
begin
  Result := (not IsNan(AVal)) and (not IsInfinite(AVal));
end;

procedure ValidateFitBoundsForRun(const AProject: TPvdProject;
  out AEnabledBounds: TArray<TFitParamBound>);
var
  List: TList<TFitParamBound>;
  I: Integer;
  B: TFitParamBound;
  Key: string;
begin
  List := TList<TFitParamBound>.Create;
  try
    for I := 0 to High(AProject.FitBounds) do
    begin
      B := AProject.FitBounds[I];
      if not B.Enabled then
        Continue;
      Key := FitParamIdToStr(B.Param);
      if (Length(AProject.Sources) > 0) and
         ((B.SourceIndex < 0) or (B.SourceIndex >= Length(AProject.Sources))) then
        raise EInvertedFitRange.CreateFmt(
          'fit_bounds[%d].source_index (%s) out of range [0..%d]',
          [I, Key, High(AProject.Sources)]);
      if (not IsFiniteNum(B.MinVal)) or (not IsFiniteNum(B.MaxVal)) then
        raise EInvertedFitRange.CreateFmt(
          'fit_bounds[%d] (%s) has non-finite bounds', [I, Key]);
      if B.MinVal > B.MaxVal then
        raise EInvertedFitRange.CreateFmt(
          'fit_bounds[%d] (%s): inverted range min (%g) > max (%g)',
          [I, Key, B.MinVal, B.MaxVal]);
      if B.LogScale and ((B.MinVal <= 0.0) or (B.MaxVal <= 0.0)) then
        raise EInvertedFitRange.CreateFmt(
          'fit_bounds[%d] (%s): log_scale requires min > 0 and max > 0',
          [I, Key]);
      List.Add(B);
    end;
    AEnabledBounds := List.ToArray;
  finally
    List.Free;
  end;
end;

function LanczosGamma(AX: Double): Double;
const
  COF: array[0..14] of Double = (
    0.999999999999997092,
    57.1562356658629235,
    -59.5979603554754912,
    14.1360979747417471,
    -0.491913816097620199,
    0.339946499848118887e-4,
    0.465236289270485756e-4,
    -0.983744753048795646e-4,
    0.158088703224912494e-3,
    -0.210264441724104883e-3,
    0.217439618115212643e-3,
    -0.164318106536763890e-3,
    0.844182239838527433e-4,
    -0.261908384015814087e-4,
    0.368991826595316234e-5
  );
  K = 2.5066282746310005;
var
  J: Integer;
  W, Tmp, Ser: Double;
begin
  if AX < 0.5 then
  begin
    W := 1.0 - AX;
    Tmp := W + 5.2421875;
    Tmp := (W + 0.5) * Ln(Tmp) - Tmp;
    Ser := COF[0];
    for J := 1 to 14 do
      Ser := Ser + COF[J] / (W + J);
    Result := (Pi / K) * W * Exp(-Tmp) / (Sin(Pi * AX) * Ser);
  end
  else
  begin
    W := AX;
    Tmp := W + 5.2421875;
    Tmp := (W + 0.5) * Ln(Tmp) - Tmp;
    Ser := COF[0];
    for J := 1 to 14 do
      Ser := Ser + COF[J] / (W + J);
    Result := K * Exp(Tmp) * Ser / W;
  end;
end;

function RandNormal(var ARng: TXoshiro256): Double;
var
  U1, U2: Double;
begin
  U1 := Max(1.0e-12, ARng.NextDouble);
  U2 := ARng.NextDouble;
  Result := Sqrt(-2.0 * Ln(U1)) * Cos(2.0 * Pi * U2);
end;

function SwarmToPhysical(const AU: Double; const ABound: TSwarmBound): Double; inline;
var
  ClampedU: Double;
begin
  if ABound.LogScale then
  begin
    ClampedU := EnsureRange(AU, Ln(ABound.MinVal), Ln(ABound.MaxVal));
    Result := EnsureRange(Exp(ClampedU), ABound.MinVal, ABound.MaxVal);
  end
  else
    Result := EnsureRange(AU, ABound.MinVal, ABound.MaxVal);
end;

function PhysicalToSwarm(const AX: Double; const ABound: TSwarmBound): Double; inline;
var
  V: Double;
begin
  if ABound.LogScale then
  begin
    V := EnsureRange(AX, ABound.MinVal, ABound.MaxVal);
    Result := Ln(V);
  end
  else
    Result := EnsureRange(AX, ABound.MinVal, ABound.MaxVal);
end;

function SwarmVectorToPhysical(const AU: TArray<Double>;
  const ABounds: TArray<TSwarmBound>): TArray<Double>;
var
  D: Integer;
begin
  SetLength(Result, Length(ABounds));
  for D := 0 to High(ABounds) do
    Result[D] := SwarmToPhysical(AU[D], ABounds[D]);
end;

constructor TSwarmWorkerThread.Create(APop: Integer; ANextIdx: PInteger;
  PX: Pointer; PCosts: Pointer; const ABounds: TArray<TSwarmBound>;
  const AEvalFunc: TSwarmCostFunc; ATerminatedFlag: PInteger);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FPop := APop;
  FNextIdx := ANextIdx;
  FX := PX;
  FCosts := PCosts;
  FBounds := ABounds;
  FEvalFunc := AEvalFunc;
  FTerminatedFlag := ATerminatedFlag;
end;

procedure TSwarmWorkerThread.Execute;
var
  Idx: Integer;
  PhysX: TArray<Double>;
  DummyErr: string;
begin
  while True do
  begin
    if (FTerminatedFlag <> nil) and
       (TInterlocked.CompareExchange(FTerminatedFlag^, 0, 0) <> 0) then
      Break;
    Idx := TInterlocked.Increment(FNextIdx^) - 1;
    if Idx >= FPop then
      Break;
    PhysX := SwarmVectorToPhysical(FX^[Idx], FBounds);
    FCosts^[Idx] := FEvalFunc(PhysX, nil, 1, DummyErr);
  end;
end;

function RunLfpsoSwarm(const ABounds: TArray<TSwarmBound>;
  const AOptions: TPvdLfpsoOptions; ASeed: UInt64; AUseGPU: Boolean;
  const AEvalFunc: TSwarmCostFunc; AProgress: TLfpsoProgressProc;
  ATerminated: PInteger): TSwarmEvalResult;
const
  LEVY_BETA = 1.5;
  CONSTR_PHI = 4.1;
  JAMMING_MAX = 8;
  REINIT_MAX = 3;
  K_VMAX = 1.41;
  K_CHISQR = 1.41;
  VMAX_INIT_FRAC = 0.5;
  KSXR_INIT = 0.2;
var
  Dim, Pop, MaxIters, I, T, BestIdx, ReInitCount, JammingCount: Integer;
  X, V, PBestX: TArray<TArray<Double>>;
  Costs, PBestCosts, GBestX, ABestX, UMin, UMax, URange, VMax, PermVal: TArray<Double>;
  Perm: TArray<Integer>;
  ParticleRngs: TArray<TXoshiro256>;
  MasterRng: TXoshiro256;
  LevySigmaU, ConstrictionChi, Omega, C1, C2, LevyScale, LevyProb: Double;
  VMaxScale, Ksxr, GBestCost, ABestCost, WorstCost, Diversity: Double;
  WasShaken, GpuActive: Boolean;
  GpuEval: TGpuTransportEvaluator;
  DeviceUsed, GpuError, AdapterName, ProbeErr: string;
  EvaluationsRun, IterationsRun: Integer;

  function IsTerminated: Boolean;
  begin
    Result := (ATerminated <> nil) and
      (TInterlocked.CompareExchange(ATerminated^, 0, 0) <> 0);
  end;

  procedure InitDomainBounds;
  var
    K: Integer;
  begin
    SetLength(UMin, Dim);
    SetLength(UMax, Dim);
    SetLength(URange, Dim);
    SetLength(VMax, Dim);
    for K := 0 to Dim - 1 do
    begin
      if ABounds[K].LogScale then
      begin
        UMin[K] := Ln(ABounds[K].MinVal);
        UMax[K] := Ln(ABounds[K].MaxVal);
      end
      else
      begin
        UMin[K] := ABounds[K].MinVal;
        UMax[K] := ABounds[K].MaxVal;
      end;
      URange[K] := Max(0.0, UMax[K] - UMin[K]);
    end;
  end;

  procedure UpdateVMax;
  var
    K: Integer;
  begin
    for K := 0 to Dim - 1 do
      VMax[K] := VMaxScale * URange[K];
  end;

  procedure RangeSeedSwarm;
  var
    PIdx, K, SwapJ, TmpIdx: Integer;
    UInit, Lo, Hi, Sub: Double;
  begin
    for K := 0 to Dim - 1 do
    begin
      if IsFiniteNum(ABounds[K].InitVal) and
         (ABounds[K].InitVal >= ABounds[K].MinVal) and
         (ABounds[K].InitVal <= ABounds[K].MaxVal) then
        UInit := PhysicalToSwarm(ABounds[K].InitVal, ABounds[K])
      else
        UInit := 0.5 * (UMin[K] + UMax[K]);
      X[0][K] := EnsureRange(UInit, UMin[K], UMax[K]);
    end;
    PBestX[0] := Copy(X[0]);
    PBestCosts[0] := MaxDouble;

    if Pop <= 1 then
      Exit;

    SetLength(Perm, Pop - 1);
    SetLength(PermVal, Pop - 1);
    for K := 0 to Dim - 1 do
    begin
      for PIdx := 0 to Pop - 2 do
        Perm[PIdx] := PIdx;
      for PIdx := Pop - 2 downto 1 do
      begin
        SwapJ := Integer(MasterRng.NextUInt64 mod UInt64(PIdx + 1));
        TmpIdx := Perm[PIdx];
        Perm[PIdx] := Perm[SwapJ];
        Perm[SwapJ] := TmpIdx;
      end;
      for PIdx := 0 to Pop - 2 do
      begin
        Sub := (Perm[PIdx] + MasterRng.NextDouble) / (Pop - 1);
        Lo := UMin[K];
        Hi := UMax[K];
        PermVal[PIdx] := EnsureRange(Lo + Sub * (Hi - Lo), Lo, Hi);
      end;
      for PIdx := 1 to Pop - 1 do
        X[PIdx][K] := PermVal[PIdx - 1];
    end;

    for PIdx := 0 to Pop - 1 do
    begin
      PBestX[PIdx] := Copy(X[PIdx]);
      PBestCosts[PIdx] := MaxDouble;
    end;
  end;

  procedure LocalSeedAroundBest;
  var
    PIdx, K: Integer;
    Jitter: Double;
  begin
    X[0] := Copy(GBestX);
    PBestX[0] := Copy(X[0]);
    PBestCosts[0] := GBestCost;
    for PIdx := 1 to Pop - 1 do
    begin
      for K := 0 to Dim - 1 do
      begin
        Jitter := (-1.0 + 2.0 * ParticleRngs[PIdx].NextDouble) * URange[K] * Ksxr;
        X[PIdx][K] := EnsureRange(GBestX[K] + Jitter, UMin[K], UMax[K]);
      end;
      PBestX[PIdx] := Copy(X[PIdx]);
      PBestCosts[PIdx] := MaxDouble;
    end;
  end;

  procedure InitVelocities;
  var
    PIdx, K: Integer;
  begin
    UpdateVMax;
    for PIdx := 0 to Pop - 1 do
      for K := 0 to Dim - 1 do
        V[PIdx][K] := (-1.0 + 2.0 * ParticleRngs[PIdx].NextDouble) * VMax[K];
  end;

  procedure CheckLimits(APIdx, ADim: Integer);
  var
    XNew: Double;
  begin
    if V[APIdx][ADim] > VMax[ADim] then
      V[APIdx][ADim] := VMax[ADim]
    else if V[APIdx][ADim] < -VMax[ADim] then
      V[APIdx][ADim] := -VMax[ADim];

    XNew := X[APIdx][ADim] + V[APIdx][ADim];
    if XNew > UMax[ADim] then
    begin
      XNew := 2.0 * UMax[ADim] - XNew;
      V[APIdx][ADim] := -V[APIdx][ADim] * 0.5;
      if XNew < UMin[ADim] then
        XNew := UMin[ADim];
    end
    else if XNew < UMin[ADim] then
    begin
      XNew := 2.0 * UMin[ADim] - XNew;
      V[APIdx][ADim] := -V[APIdx][ADim] * 0.5;
      if XNew > UMax[ADim] then
        XNew := UMax[ADim];
    end;
    X[APIdx][ADim] := EnsureRange(XNew, UMin[ADim], UMax[ADim]);
  end;

  function CalcDiversity: Double;
  var
    PIdx, K, ActiveDims: Integer;
    Mean, Variance, SumVar: Double;
  begin
    Result := 0.0;
    if Pop < 2 then
      Exit;
    SumVar := 0.0;
    ActiveDims := 0;
    for K := 0 to Dim - 1 do
    begin
      if URange[K] <= 1.0e-12 then
        Continue;
      Mean := 0.0;
      for PIdx := 0 to Pop - 1 do
        Mean := Mean + X[PIdx][K];
      Mean := Mean / Pop;
      Variance := 0.0;
      for PIdx := 0 to Pop - 1 do
        Variance := Variance + Sqr(X[PIdx][K] - Mean);
      Variance := Variance / (Pop - 1);
      SumVar := SumVar + Variance / Sqr(URange[K]);
      Inc(ActiveDims);
    end;
    if ActiveDims > 0 then
      Result := Sqrt(SumVar / ActiveDims);
  end;

  procedure UpdatePsoStep;
  var
    PIdx, K: Integer;
    R1, R2: Double;
  begin
    if (Length(GBestX) < Dim) or (Length(ABestX) < Dim) then
      Exit;
    for PIdx := 0 to Pop - 1 do
      for K := 0 to Dim - 1 do
      begin
        R1 := ParticleRngs[PIdx].NextDouble;
        R2 := ParticleRngs[PIdx].NextDouble;
        V[PIdx][K] := Omega * V[PIdx][K] +
          C1 * R1 * (PBestX[PIdx][K] - X[PIdx][K]) +
          C2 * R2 * (GBestX[K] - X[PIdx][K]);
        CheckLimits(PIdx, K);
      end;
  end;

  procedure UpdateLfpsoStep;
  var
    PIdx, K, RandIdx: Integer;
    LTarget, UVal, VVal, ZVal, Span, LevyStep, R1, R2: Double;
  begin
    if (Length(GBestX) < Dim) or (Length(ABestX) < Dim) then
      Exit;
    for PIdx := 0 to Pop - 1 do
    begin
      if PIdx = 0 then
      begin
        for K := 0 to Dim - 1 do
        begin
          R1 := ParticleRngs[0].NextDouble;
          R2 := ParticleRngs[0].NextDouble;
          V[0][K] := Omega * V[0][K] +
            C1 * R1 * (ABestX[K] - X[0][K]) +
            C2 * R2 * (GBestX[K] - X[0][K]);
          CheckLimits(0, K);
        end;
        Continue;
      end;

      if ParticleRngs[PIdx].NextDouble < 0.3 then
        RandIdx := Integer(ParticleRngs[PIdx].NextUInt64 mod UInt64(Pop))
      else
        RandIdx := -1;

      for K := 0 to Dim - 1 do
      begin
        if RandIdx >= 0 then
          LTarget := X[RandIdx][K]
        else
          LTarget := GBestX[K];

        UVal := RandNormal(ParticleRngs[PIdx]) * LevySigmaU;
        VVal := Max(1.0e-5, Abs(RandNormal(ParticleRngs[PIdx])));
        ZVal := EnsureRange(UVal / Power(VVal, 1.0 / LEVY_BETA), -15.0, 15.0);
        Span := Max(Abs(X[PIdx][K] - LTarget), 0.02 * URange[K]);
        LevyStep := LevyScale * ZVal * Span * ParticleRngs[PIdx].NextDouble;

        R1 := ParticleRngs[PIdx].NextDouble;
        R2 := ParticleRngs[PIdx].NextDouble;
        V[PIdx][K] := 0.5 * Omega * V[PIdx][K] + Omega * LevyStep +
          C1 * R1 * (PBestX[PIdx][K] - X[PIdx][K]) +
          C2 * R2 * (GBestX[K] - X[PIdx][K]);
        CheckLimits(PIdx, K);
      end;
    end;
  end;

  procedure EvaluatePopulationOnCpu;
  var
    WorkerCount, W, NextIdx: Integer;
    Workers: TArray<TSwarmWorkerThread>;
    ErrMsg, ErrClass: string;
    HasErr: Boolean;
    PhysX: TArray<Double>;
    DummyGpuErr: string;
  begin
    WorkerCount := Min(Pop, Max(1, TThread.ProcessorCount));
    if (WorkerCount <= 1) or (Pop <= 1) then
    begin
      for W := 0 to Pop - 1 do
      begin
        if IsTerminated then
          Break;
        PhysX := SwarmVectorToPhysical(X[W], ABounds);
        Costs[W] := AEvalFunc(PhysX, nil, 0, DummyGpuErr);
        Inc(EvaluationsRun);
      end;
      Exit;
    end;

    NextIdx := 0;
    SetLength(Workers, WorkerCount);
    HasErr := False;
    ErrClass := '';
    ErrMsg := '';
    try
      for W := 0 to WorkerCount - 1 do
        Workers[W] := TSwarmWorkerThread.Create(Pop, @NextIdx, @X, @Costs,
          ABounds, AEvalFunc, ATerminated);
      for W := 0 to WorkerCount - 1 do
        Workers[W].Start;
      for W := 0 to WorkerCount - 1 do
        Workers[W].WaitFor;
      for W := 0 to WorkerCount - 1 do
      begin
        if (Workers[W] <> nil) and (Workers[W].FatalException <> nil) then
        begin
          HasErr := True;
          ErrClass := Workers[W].FatalException.ClassName;
          if Workers[W].FatalException is Exception then
            ErrMsg := Exception(Workers[W].FatalException).Message
          else
            ErrMsg := 'Unhandled swarm worker fault';
          Break;
        end;
      end;
    finally
      for W := 0 to High(Workers) do
        Workers[W].Free;
    end;

    EvaluationsRun := EvaluationsRun + Min(Pop, NextIdx);
    if HasErr then
      raise EPvdOptimizeError.CreateFmt('Swarm worker failed (%s): %s', [ErrClass, ErrMsg]);
  end;

  procedure EvaluatePopulation;
  var
    PIdx: Integer;
    PhysX: TArray<Double>;
    FaultMsg: string;
  begin
    for PIdx := 0 to Pop - 1 do
      Costs[PIdx] := MaxDouble;

    if GpuActive and (GpuEval <> nil) then
    begin
      for PIdx := 0 to Pop - 1 do
      begin
        if IsTerminated then
          Break;
        PhysX := SwarmVectorToPhysical(X[PIdx], ABounds);
        FaultMsg := '';
        if GpuActive and (GpuEval <> nil) then
        begin
          try
            Costs[PIdx] := AEvalFunc(PhysX, GpuEval, 0, FaultMsg);
            Inc(EvaluationsRun);
            if FaultMsg <> '' then
            begin
              GpuError := FaultMsg;
              FreeAndNil(GpuEval);
              GpuActive := False;
              DeviceUsed := 'CPU';
            end;
          except
            on E: EGpuTransportError do
            begin
              GpuError := E.Message;
              FreeAndNil(GpuEval);
              GpuActive := False;
              DeviceUsed := 'CPU';
              Costs[PIdx] := AEvalFunc(PhysX, nil, 0, FaultMsg);
              Inc(EvaluationsRun);
            end;
          end;
        end
        else
        begin
          Costs[PIdx] := AEvalFunc(PhysX, nil, 0, FaultMsg);
          Inc(EvaluationsRun);
        end;
      end;
    end
    else
      EvaluatePopulationOnCpu;
  end;

  procedure ScoreAndUpdateBests(out AImproved: Boolean);
  var
    PIdx: Integer;
    IterBest: Double;
    HasFinite: Boolean;
  begin
    AImproved := False;
    IterBest := MaxDouble;
    HasFinite := False;
    WorstCost := 0.0;
    BestIdx := -1;

    for PIdx := 0 to Pop - 1 do
    begin
      if IsNan(Costs[PIdx]) or IsInfinite(Costs[PIdx]) then
        Continue;
      if (not HasFinite) or (Costs[PIdx] > WorstCost) then
        WorstCost := Costs[PIdx];
      HasFinite := True;
      if Costs[PIdx] < PBestCosts[PIdx] then
      begin
        PBestCosts[PIdx] := Costs[PIdx];
        PBestX[PIdx] := Copy(X[PIdx]);
      end;
      if Costs[PIdx] < IterBest then
      begin
        IterBest := Costs[PIdx];
        BestIdx := PIdx;
      end;
    end;

    if (BestIdx >= 0) and (IterBest < GBestCost) then
    begin
      GBestCost := IterBest;
      GBestX := Copy(X[BestIdx]);
      JammingCount := 0;
      if GBestCost < ABestCost then
      begin
        ABestCost := GBestCost;
        ABestX := Copy(GBestX);
        AImproved := True;
      end;
    end
    else
      Inc(JammingCount);
  end;

  procedure ReportProgress(AIter: Integer);
  var
    Info: TLfpsoProgressInfo;
  begin
    if not Assigned(AProgress) then
      Exit;
    Info.Iteration := AIter;
    Info.MaxIterations := MaxIters;
    Info.BestCost := ABestCost;
    Info.WorstCost := WorstCost;
    Info.Diversity := Diversity;
    Info.JammingCount := JammingCount;
    Info.WasShaken := WasShaken;
    Info.DeviceUsed := DeviceUsed;
    AProgress(Info);
  end;

var
  NumVal, DenVal: Double;
  Improved: Boolean;
begin
  Result := Default(TSwarmEvalResult);
  Dim := Length(ABounds);
  if Dim = 0 then
    Exit;

  Pop := Max(1, AOptions.Population);
  MaxIters := Max(0, AOptions.MaxIterations);

  NumVal := LanczosGamma(1.0 + LEVY_BETA) * Sin(Pi * LEVY_BETA / 2.0);
  DenVal := LanczosGamma((1.0 + LEVY_BETA) / 2.0) * LEVY_BETA *
    Power(2.0, (LEVY_BETA - 1.0) / 2.0);
  LevySigmaU := Power(NumVal / DenVal, 1.0 / LEVY_BETA);

  if AOptions.UseConstriction then
    ConstrictionChi := 2.0 / Abs(2.0 - CONSTR_PHI -
      Sqrt(CONSTR_PHI * CONSTR_PHI - 4.0 * CONSTR_PHI))
  else
    ConstrictionChi := 1.0;

  if ASeed = 0 then
    ASeed := 42;
  MasterRng.Seed(ASeed);

  SetLength(ParticleRngs, Pop);
  for I := 0 to Pop - 1 do
  begin
    ParticleRngs[I] := MasterRng;
    MasterRng.Jump;
  end;

  SetLength(X, Pop);
  SetLength(V, Pop);
  SetLength(PBestX, Pop);
  SetLength(Costs, Pop);
  SetLength(PBestCosts, Pop);
  for I := 0 to Pop - 1 do
  begin
    SetLength(X[I], Dim);
    SetLength(V[I], Dim);
    SetLength(PBestX[I], Dim);
  end;

  InitDomainBounds;
  VMaxScale := VMAX_INIT_FRAC;
  Ksxr := KSXR_INIT;
  GBestCost := MaxDouble;
  ABestCost := MaxDouble;
  WorstCost := 0.0;
  JammingCount := 0;
  ReInitCount := 0;
  WasShaken := False;
  EvaluationsRun := 0;
  IterationsRun := 0;

  DeviceUsed := 'CPU';
  GpuError := '';
  GpuActive := False;
  GpuEval := nil;
  try
    if AUseGPU and (not IsTerminated) then
    begin
      if TGpuTransportEvaluator.Available(AdapterName, ProbeErr) then
      begin
        try
          GpuEval := TGpuTransportEvaluator.Create;
          GpuActive := True;
          DeviceUsed := 'GPU: ' + GpuEval.AdapterName;
        except
          on E: Exception do
          begin
            GpuError := E.Message;
            FreeAndNil(GpuEval);
            GpuActive := False;
            DeviceUsed := 'CPU';
          end;
        end;
      end
      else
        GpuError := ProbeErr;
    end;

    RangeSeedSwarm;
    GBestX := Copy(X[0]);
    ABestX := Copy(X[0]);
    InitVelocities;
    if not IsTerminated then
    begin
      EvaluatePopulation;
      ScoreAndUpdateBests(Improved);
      if not IsTerminated then
      begin
        if ABestCost >= MaxDouble * 0.5 then
          raise EPvdOptimizeError.Create('All LFPSO candidate evaluations returned non-finite costs');
        Diversity := CalcDiversity;
        ReportProgress(0);

        for T := 1 to MaxIters do
        begin
          if IsTerminated then
            Break;
          if (AOptions.Tolerance > 0.0) and (ABestCost <= AOptions.Tolerance) then
            Break;

          IterationsRun := T;
          LevyScale := 0.01 + 0.09 * (1.0 - T / MaxIters);
          if AOptions.UseConstriction then
          begin
            Omega := ConstrictionChi;
            C1 := ConstrictionChi * 2.05;
            C2 := ConstrictionChi * 2.05;
          end
          else
          begin
            Omega := 0.4 + 0.5 * (1.0 - T / MaxIters);
            C1 := 1.4;
            C2 := 1.4;
          end;

          LevyProb := Min(0.9, 0.3 + 0.4 * (1.0 - T / MaxIters) + 0.05 * JammingCount);
          if MasterRng.NextDouble > LevyProb then
            UpdatePsoStep
          else
            UpdateLfpsoStep;

          EvaluatePopulation;
          ScoreAndUpdateBests(Improved);
          if IsTerminated then
            Break;
          Diversity := CalcDiversity;
          WasShaken := False;

          if AOptions.Shake and (JammingCount > JAMMING_MAX) and
             ((Diversity < 0.01) or (JammingCount > JAMMING_MAX + 3)) then
          begin
            WasShaken := True;
            if ReInitCount > REINIT_MAX then
            begin
              ReInitCount := 0;
              GBestX := Copy(ABestX);
              GBestCost := ABestCost;
              VMaxScale := VMAX_INIT_FRAC;
              Ksxr := KSXR_INIT;
            end
            else
            begin
              if GBestCost < MaxDouble / (2.0 * K_CHISQR) then
                GBestCost := GBestCost * K_CHISQR;
              VMaxScale := VMaxScale * K_VMAX;
              Ksxr := Ksxr * K_VMAX;
              Inc(ReInitCount);
            end;
            LocalSeedAroundBest;
            InitVelocities;
            EvaluatePopulation;
            if IsTerminated then
              Break;
            ScoreAndUpdateBests(Improved);
            Diversity := CalcDiversity;
            JammingCount := 0;
          end;

          ReportProgress(T);
        end;
      end;
    end;
  finally
    FreeAndNil(GpuEval);
  end;

  if Length(ABestX) = 0 then
    ABestX := Copy(X[0]);

  Result.BestX := SwarmVectorToPhysical(ABestX, ABounds);
  Result.BestCost := ABestCost;
  Result.IterationsRun := IterationsRun;
  Result.EvaluationsRun := EvaluationsRun;
  Result.DeviceUsed := DeviceUsed;
  Result.GpuError := GpuError;
end;

function MakeBergInputForDataset(const AProject: TPvdProject;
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

function BuildTransportFromProject(const AProject: TPvdProject;
  const AMats: TArray<TMaterialEntry>; const AProjectDir: string;
  AParticles: Int64; ASeed: UInt64; ANumThreads: Integer;
  out ABergStates: TArray<TBergState>; out APressureArPa, APressureO2Pa,
  APressureN2Pa, ATotalPowerW: Double): TTransportConfig;
var
  I, NumSources: Integer;
  BergInputs: TArray<TBergInput>;
  BFieldPath: string;
begin
  NumSources := Length(AProject.Sources);
  SetLength(ABergStates, NumSources);

  if AProject.Reactive.Enabled then
  begin
    SetLength(BergInputs, NumSources);
    for I := 0 to NumSources - 1 do
      BergInputs[I] := MakeBergInputForDataset(AProject, AProject.Sources[I], AMats[I]);

    if (AProject.SourceMode = srmCosputter) and (NumSources > 1) then
      SolveBergCosputterSteadyState(BergInputs, ABergStates,
        AProject.Reactive.InitThetaO, AProject.Reactive.InitThetaN)
    else
      for I := 0 to NumSources - 1 do
        ABergStates[I] := SolveBergSteadyState(BergInputs[I],
          AProject.Reactive.InitThetaO, AProject.Reactive.InitThetaN);
  end
  else
  begin
    for I := 0 to NumSources - 1 do
      ABergStates[I] := BuildNonReactiveSourceState(AMats[I],
        AProject.Sources[I].IonCurrentA, AProject.Sources[I].DischargePowerW, True);
  end;

  APressureArPa := MTorrToPa(AProject.Gas.PressureArMTorr);
  if AProject.Gas.PressureO2MTorr > 0.0 then
    APressureO2Pa := MTorrToPa(AProject.Gas.PressureO2MTorr)
  else if AProject.Reactive.Enabled and (NumSources > 0) then
    APressureO2Pa := ABergStates[0].PartialPressureO2Pa
  else
    APressureO2Pa := 0.0;

  if AProject.Gas.PressureN2MTorr > 0.0 then
    APressureN2Pa := MTorrToPa(AProject.Gas.PressureN2MTorr)
  else if AProject.Reactive.Enabled and (NumSources > 0) then
    APressureN2Pa := ABergStates[0].PartialPressureN2Pa
  else
    APressureN2Pa := 0.0;

  ATotalPowerW := 0.0;
  for I := 0 to NumSources - 1 do
  begin
    if AProject.Sources[I].DischargePowerW > 0.0 then
      ATotalPowerW := ATotalPowerW + AProject.Sources[I].DischargePowerW
    else
      ATotalPowerW := ATotalPowerW + AProject.Sources[I].IonCurrentA * ABergStates[I].DischargeVoltageV;
  end;

  Result := Default(TTransportConfig);
  Result.Geometry := AProject.Chamber;
  if AProject.Substrate.WidthXMm > 0.0 then
    Result.Geometry.SubstrateWidthXMm := AProject.Substrate.WidthXMm;
  if AProject.Substrate.WidthYMm > 0.0 then
    Result.Geometry.SubstrateWidthYMm := AProject.Substrate.WidthYMm;
  if AProject.Substrate.HolderAreaMm2 > 0.0 then
    Result.Geometry.HolderAreaMm2 := AProject.Substrate.HolderAreaMm2;

  Result.SourceMode := AProject.SourceMode;
  SetLength(Result.Sources, NumSources);
  for I := 0 to NumSources - 1 do
  begin
    Result.Sources[I].Pose := AProject.Sources[I].Pose;
    Result.Sources[I].Material := AMats[I];
    if AProject.Sources[I].UseImportedBField then
    begin
      BFieldPath := ResolveProjectPath(AProjectDir, AProject.Sources[I].BFieldCsvPath);
      Result.Sources[I].Racetrack := LoadBFieldCsvToRacetrack(BFieldPath,
        AProject.Sources[I].Pose.TargetRadiusMm);
    end
    else
      Result.Sources[I].Racetrack := CreateGaussianRacetrack(
        AProject.Sources[I].Pose.TargetRadiusMm,
        AProject.Sources[I].RacetrackR0Mm,
        AProject.Sources[I].RacetrackSigmaRMm);
    Result.Sources[I].IonCurrentA := AProject.Sources[I].IonCurrentA;
    Result.Sources[I].BergState := ABergStates[I];
    Result.Sources[I].NegIonYieldOverride := AProject.Sources[I].NegIonYieldOverride;
  end;

  Result.SubstrateMotion := AProject.Substrate.Motion;
  Result.StaticFilterMode := AProject.Simulation.StaticFilterMode;
  Result.PressureArPa := APressureArPa;
  Result.PressureO2Pa := APressureO2Pa;
  Result.PressureN2Pa := APressureN2Pa;
  Result.GasTempK := AProject.Gas.GasTempK;
  Result.RarefactionAlpha := AProject.Gas.RarefactionAlpha;
  Result.Potential := AProject.Simulation.Potential;
  Result.ChiMinDeg := AProject.Simulation.ChiMinDeg;
  Result.GridNx := Max(1, AProject.Simulation.GridNx);
  Result.GridNy := Max(1, AProject.Simulation.GridNy);
  Result.NumParticles := AParticles;
  Result.DepositionTimeSec := AProject.Simulation.DepositionTimeSec;
  Result.IncludeResputtering := AProject.Substrate.IncludeResputtering;
  PopulateTransportSubstrateEtchConfig(AProject, Result);
  Result.RecordBladePackets := AProject.Simulation.RecordBladePackets;
  Result.UseTimeSlicedBlade := AProject.Simulation.UseTimeSlicedBlade;
  Result.BladeTrajectory := AProject.BladeTrajectory;
  Result.ShutterTrajectory := AProject.ShutterTrajectory;
  Result.HolderTrajectory := AProject.HolderTrajectory;
  Result.MdProbes := AProject.MdProbes;
  Result.Seed := ASeed;
  Result.NumThreads := ANumThreads;
end;

function SampleGridBilinearAt(const AMap: TArray<Double>; ANx, ANy: Integer;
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

function SelectTelemetryPsuChannel(const ALog: TAdsTelemetryLog;
  const APreferred: string): TAdsPsuChannelSummary;
var
  Pref: string;
begin
  Pref := UpperCase(Trim(APreferred));
  if (Pref = 'DC_A') or (Pref = 'DCA') or (Pref = 'A') then
    Exit(ALog.DcA);
  if (Pref = 'G3F_B') or (Pref = 'B') then
    Exit(ALog.G3fB);
  if (Pref = 'G3F_C') or (Pref = 'C') then
    Exit(ALog.G3fC);

  if ALog.DcA.Active then
    Result := ALog.DcA
  else if ALog.G3fB.Active then
    Result := ALog.G3fB
  else
    Result := ALog.G3fC;
end;

procedure ApplyDatasetOverrides(const AData: TLoadedCalDataset;
  var AProj: TPvdProject; const AMats: TArray<TMaterialEntry>;
  out AEffectiveMats: TArray<TMaterialEntry>);
var
  SrcIdx: Integer;
  Psu: TAdsPsuChannelSummary;
  MaxAbsX, MaxAbsY, MatPerPeriodSec, MatTotalSec: Double;
  MatKey: string;
  HasRecipeTime: Boolean;
  I: Integer;
begin
  AProj := CloneProjectArrays(AProj);
  if Length(AProj.Sources) = 0 then
  begin
    SetLength(AEffectiveMats, 0);
    Exit;
  end;
  SrcIdx := EnsureRange(AData.ResolvedSourceIdx, 0, High(AProj.Sources));
  MatKey := Trim(AData.Spec.TargetLayerMaterial);
  if MatKey = '' then
    MatKey := AProj.Sources[SrcIdx].MaterialSymbol;

  HasRecipeTime := False;
  if AData.HasRecipe then
  begin
    if AData.Recipe.StageHeightMm > 0.0 then
      AProj.Sources[SrcIdx].Pose.LiftZMm := AData.Recipe.StageHeightMm;
    if AData.Recipe.PressureMTorr > 0.0 then
      AProj.Gas.PressureArMTorr := AData.Recipe.PressureMTorr;
    if AData.Recipe.TryGetMaterialDepositionTimeSec(MatKey, MatPerPeriodSec, MatTotalSec) then
    begin
      if AData.Recipe.LoopCount > 1 then
        AProj.Simulation.DepositionTimeSec := MatTotalSec
      else
        AProj.Simulation.DepositionTimeSec := MatPerPeriodSec;
      HasRecipeTime := True;
    end
    else if AData.Recipe.DepositionTimeSec > 0.0 then
    begin
      AProj.Simulation.DepositionTimeSec := AData.Recipe.DepositionTimeSec;
      HasRecipeTime := True;
    end;
    if AData.Recipe.CurrentSetMa > 0.0 then
      AProj.Sources[SrcIdx].IonCurrentA := AData.Recipe.CurrentSetMa * 0.001;
    if Abs(AData.Recipe.BiasV) > 0.0 then
      AProj.Substrate.BiasV := AData.Recipe.BiasV;
  end;

  if AData.HasTelemetry then
  begin
    Psu := SelectTelemetryPsuChannel(AData.Telemetry, AData.Spec.PsuChannel);
    if AData.Telemetry.ActiveMeanPressureMTorr > 0.0 then
      AProj.Gas.PressureArMTorr := AData.Telemetry.ActiveMeanPressureMTorr;
    if Psu.Active then
    begin
      if (not HasRecipeTime) and (Psu.ActiveDurationSec > 0.0) then
        AProj.Simulation.DepositionTimeSec := Psu.ActiveDurationSec;
      if Psu.MeanCurrentA > 0.0 then
        AProj.Sources[SrcIdx].IonCurrentA := Psu.MeanCurrentA;
      if Psu.MeanPowerW > 0.0 then
        AProj.Sources[SrcIdx].DischargePowerW := Psu.MeanPowerW
      else if (Psu.MeanVoltageV > 50.0) and (Psu.MeanCurrentA > 0.0) then
        AProj.Sources[SrcIdx].DischargePowerW := Psu.MeanVoltageV * Psu.MeanCurrentA;
    end;
    if AData.Telemetry.IsO2 and (AData.Telemetry.FlowO2MeanSccm > 0.0) then
    begin
      AProj.Gas.FlowO2Sccm := AData.Telemetry.FlowO2MeanSccm;
      if not AData.Telemetry.IsN2 then
        AProj.Gas.FlowN2Sccm := 0.0;
    end;
    if AData.Telemetry.IsN2 and (AData.Telemetry.FlowN2MeanSccm > 0.0) then
    begin
      AProj.Gas.FlowN2Sccm := AData.Telemetry.FlowN2MeanSccm;
      if not AData.Telemetry.IsO2 then
        AProj.Gas.FlowO2Sccm := 0.0;
    end;
  end;

  if AData.Spec.LiftZMmOverride > 0.0 then
    AProj.Sources[SrcIdx].Pose.LiftZMm := AData.Spec.LiftZMmOverride;
  if AData.Spec.PressureArMTorrOverride > 0.0 then
    AProj.Gas.PressureArMTorr := AData.Spec.PressureArMTorrOverride;
  if AData.Spec.DischargePowerWOverride > 0.0 then
    AProj.Sources[SrcIdx].DischargePowerW := AData.Spec.DischargePowerWOverride;
  if AData.Spec.IonCurrentAOverride > 0.0 then
    AProj.Sources[SrcIdx].IonCurrentA := AData.Spec.IonCurrentAOverride;
  if AData.Spec.DepositionTimeSecOverride > 0.0 then
    AProj.Simulation.DepositionTimeSec := AData.Spec.DepositionTimeSecOverride;
  if AData.Spec.HasBiasVOverride then
    AProj.Substrate.BiasV := AData.Spec.BiasVOverride;

  if (AProj.SourceMode = srmSequential) and (Length(AProj.Sources) > 1) and
     (Trim(AData.Spec.TargetLayerMaterial) <> '') then
  begin
    SetLength(AEffectiveMats, 1);
    AEffectiveMats[0] := CloneMaterialEntry(AMats[EnsureRange(SrcIdx, 0, High(AMats))]);
    AProj.Sources := [AProj.Sources[SrcIdx]];
  end
  else
  begin
    SetLength(AEffectiveMats, Length(AMats));
    for I := 0 to High(AMats) do
      AEffectiveMats[I] := CloneMaterialEntry(AMats[I]);
  end;

  if AData.Spec.Kind = cdkProfilmProfile then
  begin
    MaxAbsX := 0.0;
    MaxAbsY := 0.0;
    for I := 0 to High(AData.Profilm.Points) do
    begin
      MaxAbsX := Max(MaxAbsX, Abs(AData.Profilm.Points[I].XMm));
      MaxAbsY := Max(MaxAbsY, Abs(AData.Profilm.Points[I].YMm));
    end;
    if AProj.Substrate.WidthXMm < 2.05 * MaxAbsX then
      AProj.Substrate.WidthXMm := Max(10.0, 2.05 * MaxAbsX);
    if AProj.Substrate.WidthYMm < 2.05 * MaxAbsY then
      AProj.Substrate.WidthYMm := Max(10.0, 2.05 * MaxAbsY);
    if AProj.Substrate.Motion = smRotate then
    begin
      MaxAbsX := Max(AProj.Substrate.WidthXMm, AProj.Substrate.WidthYMm);
      AProj.Substrate.WidthXMm := MaxAbsX;
      AProj.Substrate.WidthYMm := MaxAbsX;
    end;
    AProj.Chamber.SubstrateWidthXMm := AProj.Substrate.WidthXMm;
    AProj.Chamber.SubstrateWidthYMm := AProj.Substrate.WidthYMm;
  end;

  AProj.MdProbes := nil;
  AProj.Simulation.RecordBladePackets := False;
  AProj.Simulation.UseTimeSlicedBlade := False;
end;

function InterpolateSweepVoltage(const ASweep: TArray<TBergSweepPoint>;
  AFlowSccm: Double): Double;
var
  I, N: Integer;
  F0, F1, V0, V1, Frac: Double;
begin
  N := Length(ASweep);
  if N = 0 then
    Exit(0.0);
  if N = 1 then
    Exit(ASweep[0].State.DischargeVoltageV);

  if ASweep[0].FlowSccm <= ASweep[N - 1].FlowSccm then
  begin
    if AFlowSccm <= ASweep[0].FlowSccm then
      Exit(ASweep[0].State.DischargeVoltageV);
    if AFlowSccm >= ASweep[N - 1].FlowSccm then
      Exit(ASweep[N - 1].State.DischargeVoltageV);
    for I := 0 to N - 2 do
    begin
      F0 := ASweep[I].FlowSccm;
      F1 := ASweep[I + 1].FlowSccm;
      if (AFlowSccm >= F0) and (AFlowSccm <= F1) then
      begin
        V0 := ASweep[I].State.DischargeVoltageV;
        V1 := ASweep[I + 1].State.DischargeVoltageV;
        if Abs(F1 - F0) > 1.0e-12 then
          Frac := (AFlowSccm - F0) / (F1 - F0)
        else
          Frac := 0.0;
        Exit(V0 + Frac * (V1 - V0));
      end;
    end;
    Exit(ASweep[N - 1].State.DischargeVoltageV);
  end
  else
  begin
    if AFlowSccm >= ASweep[0].FlowSccm then
      Exit(ASweep[0].State.DischargeVoltageV);
    if AFlowSccm <= ASweep[N - 1].FlowSccm then
      Exit(ASweep[N - 1].State.DischargeVoltageV);
    for I := 0 to N - 2 do
    begin
      F0 := ASweep[I].FlowSccm;
      F1 := ASweep[I + 1].FlowSccm;
      if (AFlowSccm <= F0) and (AFlowSccm >= F1) then
      begin
        V0 := ASweep[I].State.DischargeVoltageV;
        V1 := ASweep[I + 1].State.DischargeVoltageV;
        if Abs(F0 - F1) > 1.0e-12 then
          Frac := (F0 - AFlowSccm) / (F0 - F1)
        else
          Frac := 0.0;
        Exit(V0 + Frac * (V1 - V0));
      end;
    end;
    Exit(ASweep[N - 1].State.DischargeVoltageV);
  end;
end;

procedure ComputeNormalizedMetrics(const AObs, APred: TArray<Double>;
  ARelSigma: Double; out AChi2, ARmse, ARelRmsePct: Double);
var
  I, N: Integer;
  SumAbs, MeanAbs, SumSqObs, RmsObs, SumSqErr, SumChi2, SigmaK: Double;
begin
  N := Length(AObs);
  if N = 0 then
  begin
    AChi2 := 0.0;
    ARmse := 0.0;
    ARelRmsePct := 0.0;
    Exit;
  end;

  SumAbs := 0.0;
  SumSqObs := 0.0;
  for I := 0 to N - 1 do
  begin
    SumAbs := SumAbs + Abs(AObs[I]);
    SumSqObs := SumSqObs + Sqr(AObs[I]);
  end;
  MeanAbs := SumAbs / N;
  RmsObs := Sqrt(SumSqObs / N);

  SumSqErr := 0.0;
  SumChi2 := 0.0;
  for I := 0 to N - 1 do
  begin
    SigmaK := Max(Sqrt(Sqr(ARelSigma * AObs[I]) + Sqr(ARelSigma * 0.1 * MeanAbs)), 1.0e-6);
    SumSqErr := SumSqErr + Sqr(APred[I] - AObs[I]);
    SumChi2 := SumChi2 + Sqr((APred[I] - AObs[I]) / SigmaK);
  end;

  AChi2 := SumChi2 / N;
  ARmse := Sqrt(SumSqErr / N);
  ARelRmsePct := 100.0 * ARmse / Max(RmsObs, 1.0e-12);
end;

function EvaluateHysteresisDataset(const AData: TLoadedCalDataset;
  const AProj: TPvdProject; const AMat: TMaterialEntry; ARelSigma: Double;
  out AChi2, ARmse, ARelRmsePct: Double): Integer;
var
  N, I, SrcIdx: Integer;
  BergIn: TBergInput;
  MinI, MaxI, MaxFlow: Double;
  VaryCurrent: Boolean;
  UpSweep, DownSweep: TArray<TBergSweepPoint>;
  Obs, Pred: TArray<Double>;
  UpIdx, DownIdx: TList<Integer>;

  procedure RunBranchSweep(const AIdxList: TList<Integer>;
    AStartFlow, AInitO, AInitN: Double);
  var
    K, PtIdx, NumSub, StepIdx: Integer;
    PrevFlow, FlowK, InitO, InitN: Double;
    WorkIn: TBergInput;
    St: TBergState;
  begin
    InitO := AInitO;
    InitN := AInitN;
    PrevFlow := AStartFlow;
    for K := 0 to AIdxList.Count - 1 do
    begin
      PtIdx := AIdxList[K];
      WorkIn := BergIn;
      if AData.HystPoints[PtIdx].CurrentA > 0.0 then
        WorkIn.IonCurrentA := AData.HystPoints[PtIdx].CurrentA;
      FlowK := AData.HystPoints[PtIdx].FlowSccm;
      NumSub := Max(1, Ceil(Abs(FlowK - PrevFlow) / 0.25));
      St := Default(TBergState);
      for StepIdx := 1 to NumSub do
      begin
        if AData.GasIsN2 then
          WorkIn.FlowN2Sccm := PrevFlow + (FlowK - PrevFlow) * (StepIdx / NumSub)
        else
          WorkIn.FlowO2Sccm := PrevFlow + (FlowK - PrevFlow) * (StepIdx / NumSub);
        St := SolveBergSteadyState(WorkIn, InitO, InitN);
        InitO := St.ThetaTargetO;
        InitN := St.ThetaTargetN;
      end;
      PrevFlow := FlowK;
      Pred[PtIdx] := St.DischargeVoltageV;
    end;
  end;
begin
  N := Length(AData.HystPoints);
  Result := N;
  if (N = 0) or (Length(AProj.Sources) = 0) then
  begin
    AChi2 := 0.0;
    ARmse := 0.0;
    ARelRmsePct := 0.0;
    Exit(0);
  end;

  SrcIdx := EnsureRange(AData.ResolvedSourceIdx, 0, High(AProj.Sources));
  BergIn := MakeBergInputForDataset(AProj, AProj.Sources[SrcIdx], AMat);
  if AData.GasIsN2 then
    BergIn.FlowO2Sccm := 0.0
  else
    BergIn.FlowN2Sccm := 0.0;
  MinI := 1.0e30;
  MaxI := 0.0;
  MaxFlow := 1.0;
  for I := 0 to N - 1 do
  begin
    if AData.HystPoints[I].FlowSccm > MaxFlow then
      MaxFlow := AData.HystPoints[I].FlowSccm;
    if AData.HystPoints[I].CurrentA > 0.0 then
    begin
      if AData.HystPoints[I].CurrentA < MinI then MinI := AData.HystPoints[I].CurrentA;
      if AData.HystPoints[I].CurrentA > MaxI then MaxI := AData.HystPoints[I].CurrentA;
    end;
  end;

  VaryCurrent := (AData.Spec.IonCurrentAOverride <= 0.0) and (MaxI > 0.0) and
    (MinI < 1.0e29) and ((MaxI - MinI) > 0.05 * Max(MaxI, 0.1));

  SetLength(Obs, N);
  SetLength(Pred, N);
  for I := 0 to N - 1 do
    Obs[I] := AData.HystPoints[I].VoltageV;

  if not VaryCurrent then
  begin
    if (MaxI > 0.0) and (AData.Spec.IonCurrentAOverride <= 0.0) then
      BergIn.IonCurrentA := 0.5 * (MinI + MaxI);
    RunBergHysteresisSweep(BergIn, AData.GasIsN2, MaxFlow, 100, UpSweep, DownSweep);
    for I := 0 to N - 1 do
    begin
      if AData.HystPoints[I].IsUpBranch then
        Pred[I] := InterpolateSweepVoltage(UpSweep, AData.HystPoints[I].FlowSccm)
      else
        Pred[I] := InterpolateSweepVoltage(DownSweep, AData.HystPoints[I].FlowSccm);
    end;
  end
  else
  begin
    UpIdx := TList<Integer>.Create;
    DownIdx := TList<Integer>.Create;
    try
      for I := 0 to N - 1 do
        if AData.HystPoints[I].IsUpBranch then
          UpIdx.Add(I)
        else
          DownIdx.Add(I);

      UpIdx.Sort(System.Generics.Defaults.TComparer<Integer>.Construct(
        function(const L, R: Integer): Integer
        begin
          Result := CompareValue(AData.HystPoints[L].FlowSccm, AData.HystPoints[R].FlowSccm);
        end));
      DownIdx.Sort(System.Generics.Defaults.TComparer<Integer>.Construct(
        function(const L, R: Integer): Integer
        begin
          Result := CompareValue(AData.HystPoints[R].FlowSccm, AData.HystPoints[L].FlowSccm);
        end));

      RunBranchSweep(UpIdx, 0.0, 0.0, 0.0);
      if AData.GasIsN2 then
        RunBranchSweep(DownIdx, MaxFlow, 0.0, 1.0)
      else
        RunBranchSweep(DownIdx, MaxFlow, 1.0, 0.0);
    finally
      DownIdx.Free;
      UpIdx.Free;
    end;
  end;

  ComputeNormalizedMetrics(Obs, Pred, ARelSigma, AChi2, ARmse, ARelRmsePct);
end;

function EvaluateSingleDataset(const AData: TLoadedCalDataset;
  const ACandidateProj: TPvdProject; const AMats: TArray<TMaterialEntry>;
  const AProjectDir: string; AFitParticles: Int64; ARelSigma: Double;
  ANumThreads: Integer; AGpuEval: TGpuTransportEvaluator;
  out AGpuFaultMsg: string; out ASummary: TDatasetResidualSummary): Double;
var
  DsProj: TPvdProject;
  DsMats: TArray<TMaterialEntry>;
  Cfg: TTransportConfig;
  TrRes: TTransportResult;
  BergStates: TArray<TBergState>;
  BergIn: TBergInput;
  BergSt: TBergState;
  Psu: TAdsPsuChannelSummary;
  PArPa, PO2Pa, PN2Pa, TotalPowerW: Double;
  Obs, Pred: TArray<Double>;
  Chi2, Rmse, RelRmse: Double;
  I, NumPts, SrcIdx, MatIdx: Integer;
begin
  AGpuFaultMsg := '';
  ASummary := Default(TDatasetResidualSummary);
  ASummary.DatasetName := AData.Spec.Name;
  ASummary.Kind := AData.Spec.Kind;

  DsProj := ACandidateProj;
  ApplyDatasetOverrides(AData, DsProj, AMats, DsMats);
  if Length(DsProj.Sources) > 0 then
    SrcIdx := EnsureRange(AData.ResolvedSourceIdx, 0, High(DsProj.Sources))
  else
    SrcIdx := 0;
  if Length(DsMats) > 0 then
    MatIdx := EnsureRange(AData.ResolvedSourceIdx, 0, High(DsMats))
  else
    MatIdx := 0;

  case AData.Spec.Kind of
    cdkReactiveHysteresis:
      begin
        NumPts := EvaluateHysteresisDataset(AData, DsProj, DsMats[MatIdx],
          ARelSigma, Chi2, Rmse, RelRmse);
        ASummary.NumPoints := NumPts;
        ASummary.Rmse := Rmse;
        ASummary.RelRmsePct := RelRmse;
        Result := Chi2;
      end;

    cdkTelemetryRun:
      begin
        Psu := SelectTelemetryPsuChannel(AData.Telemetry, AData.Spec.PsuChannel);
        BergIn := MakeBergInputForDataset(DsProj, DsProj.Sources[SrcIdx], DsMats[MatIdx]);
        BergSt := SolveBergSteadyState(BergIn, DsProj.Reactive.InitThetaO,
          DsProj.Reactive.InitThetaN);
        Obs := [Psu.MeanVoltageV];
        Pred := [BergSt.DischargeVoltageV];
        ComputeNormalizedMetrics(Obs, Pred, ARelSigma, Chi2, Rmse, RelRmse);
        ASummary.NumPoints := 1;
        ASummary.Rmse := Rmse;
        ASummary.RelRmsePct := RelRmse;
        Result := Chi2;
      end;

    cdkProfilmProfile, cdkXrcxRatePoint:
      begin
        Cfg := BuildTransportFromProject(DsProj, DsMats, AProjectDir,
          AFitParticles, AData.DatasetSeed, ANumThreads, BergStates,
          PArPa, PO2Pa, PN2Pa, TotalPowerW);
        if AGpuEval <> nil then
        begin
          try
            TrRes := AGpuEval.RunTransport(Cfg);
          except
            on E: EGpuTransportError do
            begin
              AGpuFaultMsg := E.Message;
              TrRes := RunTransportMC(Cfg);
            end;
          end;
        end
        else
          TrRes := RunTransportMC(Cfg);

        if DsProj.Substrate.IncludeIonBiasResputtering and
           (Length(DsProj.Sources) > 0) and (Length(DsMats) > 0) then
        begin
          if Length(DsProj.Sources) > 1 then
            ApplySheathResputteringForProject(DsProj, DsMats, TotalPowerW,
              PArPa, PO2Pa, PN2Pa, TrRes)
          else
            ApplySheathIonResputteringToMap(DsProj, DsMats[MatIdx], TotalPowerW,
              PArPa, PO2Pa, PN2Pa, TrRes, SrcIdx);
        end;

        if AData.Spec.Kind = cdkProfilmProfile then
        begin
          NumPts := Length(AData.Profilm.Points);
          SetLength(Obs, NumPts);
          SetLength(Pred, NumPts);
          for I := 0 to NumPts - 1 do
          begin
            Obs[I] := AData.Profilm.Points[I].ThicknessAngstrom;
            Pred[I] := SampleGridBilinearAt(TrRes.ThicknessAngstrom,
              TrRes.GridNx, TrRes.GridNy,
              DsProj.Substrate.WidthXMm, DsProj.Substrate.WidthYMm,
              AData.Profilm.Points[I].XMm, AData.Profilm.Points[I].YMm);
          end;
        end
        else
        begin
          NumPts := 1;
          Obs := [AData.XrcxTargetThickA];
          Pred := [SampleGridBilinearAt(TrRes.ThicknessAngstrom,
            TrRes.GridNx, TrRes.GridNy,
            DsProj.Substrate.WidthXMm, DsProj.Substrate.WidthYMm, 0.0, 0.0)];
        end;

        ComputeNormalizedMetrics(Obs, Pred, ARelSigma, Chi2, Rmse, RelRmse);
        ASummary.NumPoints := NumPts;
        ASummary.Rmse := Rmse;
        ASummary.RelRmsePct := RelRmse;
        Result := Chi2;
      end;
  else
    Result := 0.0;
  end;
end;

function ResolveDatasetGasIsN2(const ASpec: TCalibrationDatasetSpec;
  const AProject: TPvdProject; AHasTelemetry: Boolean;
  const ATelemetry: TAdsTelemetryLog): Boolean;
var
  HasExplicitO2, HasExplicitN2: Boolean;
begin
  HasExplicitO2 := (ASpec.GasMfc1 = gcrO2) or (ASpec.GasMfc4 = gcrO2);
  HasExplicitN2 := (ASpec.GasMfc1 = gcrN2) or (ASpec.GasMfc4 = gcrN2);

  if HasExplicitN2 and (not HasExplicitO2) then
    Exit(True);
  if HasExplicitO2 and (not HasExplicitN2) then
    Exit(False);

  if AHasTelemetry and (ATelemetry.IsN2 <> ATelemetry.IsO2) then
    Exit(ATelemetry.IsN2);

  if HasExplicitN2 then
    Exit(True);

  Result := (AProject.Gas.FlowN2Sccm > 0.0) and (AProject.Gas.FlowO2Sccm <= 0.0);
end;

function LoadCalibrationDatasets(const AProject: TPvdProject;
  const AMats: TArray<TMaterialEntry>; const AProjectDir: string;
  ABaseSeed: UInt64): TArray<TLoadedCalDataset>;
var
  List: TList<TLoadedCalDataset>;
  I, S, EnabledIdx: Integer;
  Spec: TCalibrationDatasetSpec;
  Item: TLoadedCalDataset;
  FilePath, TelPath, RecPath, MatKey: string;
  XrcxSum: TXrcxSummary;
begin
  List := TList<TLoadedCalDataset>.Create;
  try
    EnabledIdx := 0;
    for I := 0 to High(AProject.CalibrationDatasets) do
    begin
      Spec := AProject.CalibrationDatasets[I];
      if not Spec.Enabled then
        Continue;
      if Spec.Weight <= 0.0 then
        raise EPvdOptimizeError.CreateFmt(
          'Enabled calibration dataset "%s" must have positive weight', [Spec.Name]);

      Item := Default(TLoadedCalDataset);
      Item.Spec := Spec;
      Item.DatasetSeed := DeriveStreamSeed(ABaseSeed, UInt64(EnabledIdx + 1));
      Inc(EnabledIdx);

      Item.ResolvedSourceIdx := 0;
      if (Trim(Spec.TargetLayerMaterial) <> '') and (Length(AProject.Sources) > 0) then
      begin
        for S := 0 to High(AProject.Sources) do
          if SameText(Trim(AProject.Sources[S].MaterialSymbol), Trim(Spec.TargetLayerMaterial)) then
          begin
            Item.ResolvedSourceIdx := S;
            Break;
          end;
      end;
      Item.SourceMat := CloneMaterialEntry(AMats[Item.ResolvedSourceIdx]);

      if Trim(Spec.RecipePath) <> '' then
      begin
        RecPath := ResolveProjectPath(AProjectDir, Spec.RecipePath);
        Item.Recipe := LoadAdsRecipeAuto(RecPath);
        Item.HasRecipe := True;
      end;

      if Trim(Spec.TelemetryLogPath) <> '' then
      begin
        TelPath := ResolveProjectPath(AProjectDir, Spec.TelemetryLogPath);
        if (not Item.HasRecipe) and LowerCase(TelPath).EndsWith('.depo.json') then
        begin
          Item.Recipe := LoadAdsRecipeAuto(TelPath);
          Item.HasRecipe := True;
        end;
        Item.Telemetry := LoadAdsTelemetryFile(TelPath, Spec.GasMfc1, Spec.GasMfc4,
          Item.Recipe.WarmUpTimeSec, Spec.PsuChannel);
        Item.HasTelemetry := True;
      end;

      Item.GasIsN2 := ResolveDatasetGasIsN2(Spec, AProject, Item.HasTelemetry, Item.Telemetry);

      FilePath := ResolveProjectPath(AProjectDir, Spec.FilePath);
      case Spec.Kind of
        cdkProfilmProfile:
          Item.Profilm := LoadProfilmAsciiProfile(FilePath);
        cdkXrcxRatePoint:
          begin
            XrcxSum := LoadXrcxThicknessSummary(FilePath);
            MatKey := Trim(Spec.TargetLayerMaterial);
            if MatKey = '' then
              MatKey := AProject.Sources[Item.ResolvedSourceIdx].MaterialSymbol;
            Item.XrcxBilayersN := Max(1, XrcxSum.BilayersN);
            Item.XrcxPerPeriodThickA := SelectXrcxLayerThicknessAngstrom(XrcxSum, MatKey, True);
            Item.XrcxTotalThickA := SelectXrcxLayerThicknessAngstrom(XrcxSum, MatKey, False);
            if Item.XrcxTotalThickA <= 0.0 then
              Item.XrcxTotalThickA := Item.XrcxPerPeriodThickA * Item.XrcxBilayersN;
            if Item.XrcxPerPeriodThickA <= 0.0 then
              Item.XrcxPerPeriodThickA := Item.XrcxTotalThickA / Item.XrcxBilayersN;

            if Item.XrcxBilayersN <= 1 then
              Item.XrcxTargetThickA := Item.XrcxTotalThickA
            else if Item.HasTelemetry or (Spec.DepositionTimeSecOverride > 0.0) then
              Item.XrcxTargetThickA := Item.XrcxTotalThickA
            else if Item.HasRecipe and (Item.Recipe.LoopCount <= 1) then
              Item.XrcxTargetThickA := Item.XrcxPerPeriodThickA
            else
              Item.XrcxTargetThickA := Item.XrcxTotalThickA;

            if Item.XrcxTargetThickA <= 0.0 then
              raise EPvdOptimizeError.CreateFmt(
                'No layer matching "%s" found in XRCX file: %s', [MatKey, FilePath]);
          end;
        cdkReactiveHysteresis:
          Item.HystPoints := ExtractReactiveHysteresisPoints(FilePath, Item.GasIsN2);
        cdkTelemetryRun:
          if (not Item.HasTelemetry) and (Trim(FilePath) <> '') then
          begin
            if (not Item.HasRecipe) and LowerCase(FilePath).EndsWith('.depo.json') then
            begin
              Item.Recipe := LoadAdsRecipeAuto(FilePath);
              Item.HasRecipe := True;
            end;
            Item.Telemetry := LoadAdsTelemetryFile(FilePath, Spec.GasMfc1, Spec.GasMfc4,
              Item.Recipe.WarmUpTimeSec, Spec.PsuChannel);
            Item.HasTelemetry := True;
            Item.GasIsN2 := ResolveDatasetGasIsN2(Spec, AProject, True, Item.Telemetry);
          end;
      end;

      List.Add(Item);
    end;
    Result := List.ToArray;
  finally
    List.Free;
  end;
end;

function FitChamberParameters(const AProject: TPvdProject;
  const AProjectDir: string; AProgress: TLfpsoProgressProc;
  ATerminated: PInteger): TFitChamberResult;
var
  Stopwatch: TStopwatch;
  Errors: TArray<string>;
  EnabledBounds: TArray<TFitParamBound>;
  SwarmBounds: TArray<TSwarmBound>;
  MatLib: TMaterialLibrary;
  BaseMats: TArray<TMaterialEntry>;
  Datasets: TArray<TLoadedCalDataset>;
  BaseSeed: UInt64;
  FitParticles: Int64;
  RelSigma, SumWeights: Double;
  I: Integer;
  SwarmRes: TSwarmEvalResult;
  OptProj: TPvdProject;
  EvalFunc: TSwarmCostFunc;
  Summaries: TArray<TDatasetResidualSummary>;
  DummyFault: string;
begin
  Stopwatch := TStopwatch.StartNew;
  Result := Default(TFitChamberResult);

  ValidateFitBoundsForRun(AProject, EnabledBounds);
  if not ValidateProject(AProject, Errors) then
    raise EPvdOptimizeError.Create(String.Join('; ', Errors));

  MatLib := TMaterialLibrary.Create;
  try
    MatLib.LoadFromFile(ResolveDataFilePath('materials.json'));
    SetLength(BaseMats, Length(AProject.Sources));
    for I := 0 to High(AProject.Sources) do
      if not MatLib.FindBySymbol(AProject.Sources[I].MaterialSymbol, BaseMats[I]) then
        raise EPvdOptimizeError.CreateFmt(
          'Unknown material symbol "%s" on source %d',
          [AProject.Sources[I].MaterialSymbol, I]);
  finally
    MatLib.Free;
  end;

  BaseSeed := AProject.Simulation.Seed;
  if BaseSeed = 0 then
    BaseSeed := 42;

  Datasets := LoadCalibrationDatasets(AProject, BaseMats, AProjectDir, BaseSeed);
  if (Length(EnabledBounds) > 0) and (Length(Datasets) = 0) then
    raise EPvdOptimizeError.Create('No enabled calibration datasets provided for fit_chamber');

  SumWeights := 0.0;
  for I := 0 to High(Datasets) do
    SumWeights := SumWeights + Datasets[I].Spec.Weight;
  if SumWeights <= 0.0 then
    SumWeights := 1.0;

  FitParticles := AProject.Lfpso.FitParticles;
  if FitParticles <= 0 then
    FitParticles := AProject.Simulation.NumParticles;
  if FitParticles <= 0 then
    FitParticles := 50000;

  RelSigma := AProject.Lfpso.RelSigma;
  if RelSigma <= 0.0 then
    RelSigma := 0.05;

  SetLength(SwarmBounds, Length(EnabledBounds));
  for I := 0 to High(EnabledBounds) do
  begin
    SwarmBounds[I].MinVal := EnabledBounds[I].MinVal;
    SwarmBounds[I].MaxVal := EnabledBounds[I].MaxVal;
    SwarmBounds[I].InitVal := EnabledBounds[I].InitVal;
    SwarmBounds[I].LogScale := EnabledBounds[I].LogScale;
  end;

  EvalFunc := function(const AX: TArray<Double>; AGpuEval: TGpuTransportEvaluator;
    AInnerThreads: Integer; out AGpuFaultMsg: string): Double
  var
    CandProj: TPvdProject;
    D, ThreadArg: Integer;
    DsChi2, TotalChi2: Double;
    DsSum: TDatasetResidualSummary;
    LocalFault: string;
    ActiveGpu: TGpuTransportEvaluator;
  begin
    AGpuFaultMsg := '';
    CandProj := ApplyFitVectorToProject(AProject, EnabledBounds, AX);
    if AInnerThreads > 0 then
      ThreadArg := AInnerThreads
    else
      ThreadArg := AProject.Simulation.NumThreads;
    TotalChi2 := 0.0;
    ActiveGpu := AGpuEval;
    for D := 0 to High(Datasets) do
    begin
      DsChi2 := EvaluateSingleDataset(Datasets[D], CandProj, BaseMats,
        AProjectDir, FitParticles, RelSigma, ThreadArg, ActiveGpu, LocalFault, DsSum);
      if LocalFault <> '' then
      begin
        AGpuFaultMsg := LocalFault;
        ActiveGpu := nil;
      end;
      TotalChi2 := TotalChi2 + (Datasets[D].Spec.Weight / SumWeights) * DsChi2;
    end;
    Result := TotalChi2;
  end;

  if Length(EnabledBounds) > 0 then
  begin
    SwarmRes := RunLfpsoSwarm(SwarmBounds, AProject.Lfpso, BaseSeed,
      AProject.Simulation.UseGPU, EvalFunc, AProgress, ATerminated);
    OptProj := ApplyFitVectorToProject(AProject, EnabledBounds, SwarmRes.BestX);
  end
  else
  begin
    SwarmRes := Default(TSwarmEvalResult);
    SwarmRes.DeviceUsed := 'CPU';
    OptProj := CloneProjectArrays(AProject);
  end;

  if (ATerminated <> nil) and (TInterlocked.CompareExchange(ATerminated^, 0, 0) <> 0) then
  begin
    Result.BestChi2 := SwarmRes.BestCost;
    Summaries := nil;
  end
  else
  begin
    SetLength(Summaries, Length(Datasets));
    Result.BestChi2 := 0.0;
    for I := 0 to High(Datasets) do
    begin
      SwarmRes.BestCost := EvaluateSingleDataset(Datasets[I], OptProj, BaseMats,
        AProjectDir, FitParticles, RelSigma, AProject.Simulation.NumThreads,
        nil, DummyFault, Summaries[I]);
      Summaries[I].WeightedChi2 := (Datasets[I].Spec.Weight / SumWeights) * SwarmRes.BestCost;
      Result.BestChi2 := Result.BestChi2 + Summaries[I].WeightedChi2;
    end;
  end;

  SetLength(Result.FittedParams, Length(EnabledBounds));
  for I := 0 to High(EnabledBounds) do
  begin
    Result.FittedParams[I].Param := EnabledBounds[I].Param;
    Result.FittedParams[I].SourceIndex := EnabledBounds[I].SourceIndex;
    Result.FittedParams[I].Value := SwarmRes.BestX[I];
    Result.FittedParams[I].MinVal := EnabledBounds[I].MinVal;
    Result.FittedParams[I].MaxVal := EnabledBounds[I].MaxVal;
  end;

  Result.IterationsRun := SwarmRes.IterationsRun;
  Result.EvaluationsRun := SwarmRes.EvaluationsRun;
  Result.DeviceUsed := SwarmRes.DeviceUsed;
  Result.GpuError := SwarmRes.GpuError;
  Result.DatasetResiduals := Summaries;
  Result.CalibratedProject := OptProj;
  Stopwatch.Stop;
  Result.ElapsedMs := Stopwatch.Elapsed.TotalMilliseconds;
end;

function SolveDenseLinearSystem(const AA: TArray<TArray<Double>>;
  const AB: TArray<Double>; out AX: TArray<Double>): Boolean;
var
  N, I, J, K, PivotRow: Integer;
  Mat: TArray<TArray<Double>>;
  Rhs, TmpRow: TArray<Double>;
  MaxVal, Val, Factor, SumVal: Double;
begin
  N := Length(AB);
  SetLength(AX, N);
  if N = 0 then
    Exit(True);

  SetLength(Mat, N);
  Rhs := Copy(AB);
  for I := 0 to N - 1 do
    Mat[I] := Copy(AA[I]);

  for K := 0 to N - 1 do
  begin
    PivotRow := K;
    MaxVal := Abs(Mat[K][K]);
    for I := K + 1 to N - 1 do
    begin
      Val := Abs(Mat[I][K]);
      if Val > MaxVal then
      begin
        MaxVal := Val;
        PivotRow := I;
      end;
    end;
    if MaxVal <= 1.0e-18 then
      Exit(False);

    if PivotRow <> K then
    begin
      TmpRow := Mat[K];
      Mat[K] := Mat[PivotRow];
      Mat[PivotRow] := TmpRow;
      Val := Rhs[K];
      Rhs[K] := Rhs[PivotRow];
      Rhs[PivotRow] := Val;
    end;

    for I := K + 1 to N - 1 do
    begin
      Factor := Mat[I][K] / Mat[K][K];
      if Factor = 0.0 then
        Continue;
      for J := K + 1 to N - 1 do
        Mat[I][J] := Mat[I][J] - Factor * Mat[K][J];
      Rhs[I] := Rhs[I] - Factor * Rhs[K];
    end;
  end;

  for I := N - 1 downto 0 do
  begin
    SumVal := Rhs[I];
    for J := I + 1 to N - 1 do
      SumVal := SumVal - Mat[I][J] * AX[J];
    AX[I] := SumVal / Mat[I][I];
  end;
  Result := True;
end;

procedure SolveBoxQpActiveSet(const AH: TArray<TArray<Double>>;
  const AG, ALo, AHi: TArray<Double>; var AX: TArray<Double>);
type
  TBoundState = (bsFree, bsLower, bsUpper);
var
  M, NF, I, J, K, Iter, HitIdx, DropIdx: Integer;
  State: TArray<TBoundState>;
  HitBound: TBoundState;
  Grad, StepF, SubRhs: TArray<Double>;
  SubH: TArray<TArray<Double>>;
  FreeIdx: TArray<Integer>;
  GInf, XInf, StepInf, Alpha, CandAlpha, BestViol, Viol, DotVal, StepVal: Double;
begin
  M := Length(AX);
  if M = 0 then
    Exit;

  SetLength(State, M);
  SetLength(Grad, M);
  GInf := 1.0;
  for I := 0 to M - 1 do
  begin
    AX[I] := EnsureRange(AX[I], ALo[I], AHi[I]);
    if Abs(AX[I] - ALo[I]) <= 1.0e-12 then
      State[I] := bsLower
    else if Abs(AX[I] - AHi[I]) <= 1.0e-12 then
      State[I] := bsUpper
    else
      State[I] := bsFree;
    GInf := Max(GInf, Abs(AG[I]));
  end;

  for Iter := 1 to 6 * M + 40 do
  begin
    for I := 0 to M - 1 do
    begin
      DotVal := AG[I];
      for J := 0 to M - 1 do
        DotVal := DotVal + AH[I][J] * AX[J];
      Grad[I] := DotVal;
    end;

    NF := 0;
    for I := 0 to M - 1 do
      if State[I] = bsFree then
        Inc(NF);

    if NF > 0 then
    begin
      SetLength(FreeIdx, NF);
      K := 0;
      for I := 0 to M - 1 do
        if State[I] = bsFree then
        begin
          FreeIdx[K] := I;
          Inc(K);
        end;

      SetLength(SubH, NF);
      SetLength(SubRhs, NF);
      for I := 0 to NF - 1 do
      begin
        SetLength(SubH[I], NF);
        SubRhs[I] := -Grad[FreeIdx[I]];
        for J := 0 to NF - 1 do
          SubH[I][J] := AH[FreeIdx[I]][FreeIdx[J]];
      end;

      if SolveDenseLinearSystem(SubH, SubRhs, StepF) then
      begin
        StepInf := 0.0;
        for I := 0 to NF - 1 do
          StepInf := Max(StepInf, Abs(StepF[I]));
        XInf := 1.0;
        for I := 0 to M - 1 do
          XInf := Max(XInf, Abs(AX[I]));

        if StepInf > 1.0e-11 * XInf then
        begin
          Alpha := 1.0;
          HitIdx := -1;
          HitBound := bsFree;
          for I := 0 to NF - 1 do
          begin
            J := FreeIdx[I];
            if StepF[I] < -1.0e-15 then
            begin
              CandAlpha := (ALo[J] - AX[J]) / StepF[I];
              if CandAlpha < Alpha then
              begin
                Alpha := CandAlpha;
                HitIdx := J;
                HitBound := bsLower;
              end;
            end
            else if StepF[I] > 1.0e-15 then
            begin
              CandAlpha := (AHi[J] - AX[J]) / StepF[I];
              if CandAlpha < Alpha then
              begin
                Alpha := CandAlpha;
                HitIdx := J;
                HitBound := bsUpper;
              end;
            end;
          end;
          Alpha := EnsureRange(Alpha, 0.0, 1.0);
          for I := 0 to NF - 1 do
          begin
            J := FreeIdx[I];
            AX[J] := EnsureRange(AX[J] + Alpha * StepF[I], ALo[J], AHi[J]);
          end;
          if HitIdx >= 0 then
          begin
            if HitBound = bsLower then
              AX[HitIdx] := ALo[HitIdx]
            else
              AX[HitIdx] := AHi[HitIdx];
            State[HitIdx] := HitBound;
          end;
          Continue;
        end;
      end;
    end;

    BestViol := 1.0e-9 * GInf;
    DropIdx := -1;
    for I := 0 to M - 1 do
    begin
      if State[I] = bsLower then
      begin
        Viol := -Grad[I];
        if Viol > BestViol then
        begin
          BestViol := Viol;
          DropIdx := I;
        end;
      end
      else if State[I] = bsUpper then
      begin
        Viol := Grad[I];
        if Viol > BestViol then
        begin
          BestViol := Viol;
          DropIdx := I;
        end;
      end;
    end;

    if DropIdx < 0 then
      Break;
    State[DropIdx] := bsFree;
  end;

  for Iter := 1 to 200 do
    for I := 0 to M - 1 do
      if AH[I][I] > 1.0e-18 then
      begin
        DotVal := AG[I];
        for J := 0 to M - 1 do
          DotVal := DotVal + AH[I][J] * AX[J];
        StepVal := AX[I] - DotVal / AH[I][I];
        AX[I] := EnsureRange(StepVal, ALo[I], AHi[I]);
      end;
end;

procedure ProjectSegmentAccelerationBounds(const ADx: TArray<Double>;
  AMaxAccelMmPerS2: Double; const ATauHi: TArray<Double>; var ATau: TArray<Double>);
var
  M, Sweep, J: Integer;
  Changed: Boolean;

  procedure RelaxJunction(AJ: Integer);
  var
    SlowIdx, FastIdx: Integer;
    VPrev, VCurr, Accel, LFast, VSlow, TSlow, AQuad, BQuad, CQuad, Disc, TRoot, NewTau: Double;
  begin
    VPrev := ADx[AJ - 1] / ATau[AJ - 1];
    VCurr := ADx[AJ] / ATau[AJ];
    Accel := Abs(VCurr - VPrev) / (0.5 * (ATau[AJ - 1] + ATau[AJ]));
    if Accel <= AMaxAccelMmPerS2 * (1.0 - 1.0e-7) then
      Exit;

    if Abs(VCurr) > Abs(VPrev) then
    begin
      FastIdx := AJ;
      SlowIdx := AJ - 1;
    end
    else
    begin
      FastIdx := AJ - 1;
      SlowIdx := AJ;
    end;

    LFast := Abs(ADx[FastIdx]);
    VSlow := Abs(ADx[SlowIdx]) / ATau[SlowIdx];
    TSlow := ATau[SlowIdx];

    AQuad := 0.5 * AMaxAccelMmPerS2 * 0.99999;
    BQuad := VSlow + AQuad * TSlow;
    CQuad := -LFast;
    Disc := Max(0.0, BQuad * BQuad - 4.0 * AQuad * CQuad);
    TRoot := (-BQuad + Sqrt(Disc)) / (2.0 * AQuad);
    if TRoot > ATau[FastIdx] then
    begin
      NewTau := TRoot * (1.0 + 1.0e-9);
      if (FastIdx <= High(ATauHi)) and (ATauHi[FastIdx] < 1.0e29) and (NewTau > ATauHi[FastIdx]) then
        NewTau := ATauHi[FastIdx];
      if NewTau > ATau[FastIdx] then
      begin
        ATau[FastIdx] := NewTau;
        Changed := True;
      end;
    end;
  end;

begin
  M := Length(ATau);
  if (M < 2) or (AMaxAccelMmPerS2 <= 0.0) or (AMaxAccelMmPerS2 >= 1.0e9) then
    Exit;

  for Sweep := 1 to 64 do
  begin
    Changed := False;
    for J := 1 to M - 1 do
      RelaxJunction(J);
    for J := M - 1 downto 1 do
      RelaxJunction(J);
    if not Changed then
      Break;
  end;
end;

function SampleGridXBandAt(const AMap: TArray<Double>; ANx, ANy: Integer;
  AWidthXMm, AWidthYMm, AXMm: Double): Double;
var
  Iy: Integer;
  Yc, SumVal: Double;
begin
  if (ANx <= 0) or (ANy <= 0) or (Length(AMap) <> ANx * ANy) then
    Exit(0.0);
  if ANy = 1 then
    Exit(SampleGridBilinearAt(AMap, ANx, ANy, AWidthXMm, AWidthYMm, AXMm, 0.0));

  SumVal := 0.0;
  for Iy := 0 to ANy - 1 do
  begin
    Yc := -0.5 * AWidthYMm + (Iy + 0.5) * (AWidthYMm / ANy);
    SumVal := SumVal + SampleGridBilinearAt(AMap, ANx, ANy, AWidthXMm, AWidthYMm, AXMm, Yc);
  end;
  Result := SumVal / ANy;
end;

function OptimizeBladeRampNNLS(const AProject: TPvdProject;
  const AInput: TBladeRampOptimizeInput;
  const APrecomputedPackets: TArray<TBladePlanePacket>;
  const AProjectDir: string;
  ATerminated: PInteger): TBladeRampOptimizeResult;
var
  Stopwatch: TStopwatch;
  MatLib: TMaterialLibrary;
  Mats: TArray<TMaterialEntry>;
  BergStates: TArray<TBergState>;
  ProjCopy: TPvdProject;
  Cfg: TTransportConfig;
  TrRes: TTransportResult;
  Packets, ScaledPackets: TArray<TBladePlanePacket>;
  M, NTargets, GridNx, GridNy, NumCells, StartStep, EndStep, StepK: Integer;
  I, J, K, Ix, Iy, CellIdx: Integer;
  Pitch, MaxAccel, WidthX, WidthY, HalfWx, HalfWy, InvDx, InvDy, InvCellArea: Double;
  GapZ, TRef, VzAbs, DtGap, XSub, YSub, Xb, RateContrib, FracOpen: Double;
  PArPa, PO2Pa, PN2Pa, TotalPowerW, MeanDiag, MeanDx, Lambda, W1, W2, RmsObs, SumSqErr: Double;
  XKnots, SegDx, SegAbsDx, SegMinX, SegMaxX, SegInvSpan: TArray<Double>;
  SegMaps: TArray<TArray<Double>>;
  AMat, HMat: TArray<TArray<Double>>;
  GVec, TauLo, TauHi, Tau, WorkTauLo, ProjTau: TArray<Double>;
  DummyDev, DummyErr: string;
  Pkt: TBladePlanePacket;
  GpuEval: TGpuTransportEvaluator;
  PktList: TList<TBladePlanePacket>;
  ChunkIdx, NumChunks, AccelIter: Integer;
  TotalGpuParticles, ParticlesPerChunk: Int64;
  DtPrev, DtCurr, VPrev, VCurr, Accel, TauMinRest: Double;
  AnyBoundRaised: Boolean;
  BaseSeed: UInt64;
  Errors: TArray<string>;
begin
  Stopwatch := TStopwatch.StartNew;
  Result := Default(TBladeRampOptimizeResult);
  Result.DeviceUsed := 'CPU';
  Result.GpuError := '';

  if AProject.Substrate.Motion = smRotate then
    raise EPvdOptimizeError.Create(
      'blade_requires_static_substrate: linear blade optimization is interlocked against smRotate');

  NTargets := Length(AInput.TargetXMm);
  if (NTargets = 0) or (NTargets <> Length(AInput.TargetThicknessAngstrom)) then
    raise EPvdOptimizeError.Create('Blade ramp requires non-empty equal-length TargetXMm and TargetThicknessAngstrom');

  M := AInput.NumSegments;
  if M < 1 then
    raise EPvdOptimizeError.Create('NumSegments must be >= 1');
  if (not IsFiniteNum(AInput.MaxSpeedMmPerS)) or (AInput.MaxSpeedMmPerS <= 0.0) then
    raise EPvdOptimizeError.Create('MaxSpeedMmPerS must be finite and positive');
  if (not IsFiniteNum(AInput.MinSpeedMmPerS)) or (AInput.MinSpeedMmPerS < 0.0) or (AInput.MinSpeedMmPerS > AInput.MaxSpeedMmPerS) then
    raise EPvdOptimizeError.Create('MinSpeedMmPerS must be finite and in [0, MaxSpeedMmPerS]');
  if (not IsFiniteNum(AInput.MaxAccelMmPerS2)) or (AInput.MaxAccelMmPerS2 < 0.0) then
    raise EPvdOptimizeError.Create('MaxAccelMmPerS2 must be finite and non-negative');
  if (not IsFiniteNum(AInput.StepPitchMm)) or (AInput.StepPitchMm < 0.0) then
    raise EPvdOptimizeError.Create('StepPitchMm must be finite and non-negative');
  if (not IsFiniteNum(AInput.SmoothnessLambda)) or (AInput.SmoothnessLambda < 0.0) then
    raise EPvdOptimizeError.Create('SmoothnessLambda must be finite and non-negative');
  if (not IsFiniteNum(AInput.BladeStartXMm)) or (not IsFiniteNum(AInput.BladeEndXMm)) then
    raise EPvdOptimizeError.Create('Blade start/end coordinates must be finite');
  for I := 0 to NTargets - 1 do
    if (not IsFiniteNum(AInput.TargetXMm[I])) or (not IsFiniteNum(AInput.TargetThicknessAngstrom[I])) then
      raise EPvdOptimizeError.Create('Blade ramp target profile contains non-finite values');

  Pitch := AInput.StepPitchMm;
  if Pitch <= 0.0 then
    Pitch := 0.0025;
  MaxAccel := AInput.MaxAccelMmPerS2;
  if MaxAccel <= 0.0 then
    MaxAccel := 1.0e9;

  if (Abs(AInput.BladeStartXMm / Pitch) > 1.0e8) or (Abs(AInput.BladeEndXMm / Pitch) > 1.0e8) then
    raise EPvdOptimizeError.Create('Blade coordinates exceed integer step range for the given StepPitchMm');
  StartStep := Round(AInput.BladeStartXMm / Pitch);
  EndStep := Round(AInput.BladeEndXMm / Pitch);
  if Abs(EndStep - StartStep) < M then
    raise EPvdOptimizeError.CreateFmt(
      'Blade span (%d steps) is smaller than NumSegments (%d)',
      [Abs(EndStep - StartStep), M]);

  SetLength(XKnots, M + 1);
  for K := 0 to M do
  begin
    StepK := StartStep + Round((EndStep - StartStep) * (K / M));
    XKnots[K] := StepK * Pitch;
  end;

  WidthX := AProject.Substrate.WidthXMm;
  if WidthX <= 0.0 then
    WidthX := AProject.Chamber.SubstrateWidthXMm;
  WidthY := AProject.Substrate.WidthYMm;
  if WidthY <= 0.0 then
    WidthY := AProject.Chamber.SubstrateWidthYMm;
  if (WidthX <= 0.0) or (WidthY <= 0.0) then
    raise EPvdOptimizeError.Create('Substrate width must be positive');

  GridNx := Max(1, AProject.Simulation.GridNx);
  GridNy := Max(1, AProject.Simulation.GridNy);
  NumCells := GridNx * GridNy;
  HalfWx := 0.5 * WidthX;
  HalfWy := 0.5 * WidthY;
  InvDx := GridNx / WidthX;
  InvDy := GridNy / WidthY;
  InvCellArea := InvDx * InvDy;
  GapZ := Max(0.0, AProject.Chamber.BladeGapZMm);

  if Length(APrecomputedPackets) > 0 then
  begin
    Packets := APrecomputedPackets;
    TRef := AProject.Simulation.DepositionTimeSec;
    if TRef <= 0.0 then
      TRef := 1.0;
  end
  else
  begin
    if not ValidateProject(AProject, Errors) then
      raise EPvdOptimizeError.Create(String.Join('; ', Errors));
    if Length(AProject.Sources) = 0 then
      raise EPvdOptimizeError.Create('blade_ramp requires at least one source');
    MatLib := TMaterialLibrary.Create;
    try
      MatLib.LoadFromFile(ResolveDataFilePath('materials.json'));
      SetLength(Mats, Length(AProject.Sources));
      for I := 0 to High(AProject.Sources) do
        if not MatLib.FindBySymbol(AProject.Sources[I].MaterialSymbol, Mats[I]) then
          raise EPvdOptimizeError.CreateFmt(
            'Unknown material symbol "%s"', [AProject.Sources[I].MaterialSymbol]);
    finally
      MatLib.Free;
    end;

    ProjCopy := CloneProjectArrays(AProject);
    ProjCopy.MdProbes := nil;
    ProjCopy.Chamber.BladeEnabled := True;
    ProjCopy.Chamber.BladeEdgeXMm := Min(XKnots[0], XKnots[M]) - 10.0;
    ProjCopy.Simulation.RecordBladePackets := True;
    ProjCopy.Simulation.UseTimeSlicedBlade := False;
    if ProjCopy.Simulation.DepositionTimeSec <= 0.0 then
      ProjCopy.Simulation.DepositionTimeSec := 1.0;
    TRef := ProjCopy.Simulation.DepositionTimeSec;

    if ProjCopy.Simulation.Seed = 0 then
      BaseSeed := 42
    else
      BaseSeed := ProjCopy.Simulation.Seed;

    if ProjCopy.Simulation.UseGPU then
    begin
      if TGpuTransportEvaluator.Available(DummyDev, DummyErr) then
      begin
        TotalGpuParticles := Max(Int64(64000000), ProjCopy.Simulation.NumParticles);
        NumChunks := Max(1, Integer((TotalGpuParticles + 7999999) div 8000000));
        ParticlesPerChunk := (TotalGpuParticles + NumChunks - 1) div NumChunks;
        PktList := TList<TBladePlanePacket>.Create;
        GpuEval := nil;
        try
          try
            GpuEval := TGpuTransportEvaluator.Create;
            for ChunkIdx := 0 to NumChunks - 1 do
            begin
              if (ATerminated <> nil) and (TInterlocked.CompareExchange(ATerminated^, 0, 0) <> 0) then
                Exit;
              Cfg := BuildTransportFromProject(ProjCopy, Mats, AProjectDir,
                ParticlesPerChunk,
                DeriveStreamSeed(BaseSeed, UInt64(ChunkIdx)),
                1, BergStates, PArPa, PO2Pa, PN2Pa, TotalPowerW);
              Cfg.CancelFlag := ATerminated;
              TrRes := GpuEval.RunTransport(Cfg);
              if (ATerminated <> nil) and (TInterlocked.CompareExchange(ATerminated^, 0, 0) <> 0) then
                Exit;
              for K := 0 to High(TrRes.BladePackets) do
              begin
                Pkt := TrRes.BladePackets[K];
                if (Pkt.Weight <= 0.0) or (Pkt.Vz >= -1.0e-12) then
                  Continue;
                DtGap := GapZ / Abs(Double(Pkt.Vz));
                XSub := Double(Pkt.Xb) + Double(Pkt.Vx) * DtGap;
                YSub := Double(Pkt.Yb) + Double(Pkt.Vy) * DtGap;
                if (XSub >= -HalfWx) and (XSub <= HalfWx) and (YSub >= -HalfWy) and (YSub <= HalfWy) then
                begin
                  Pkt.Weight := Single(Double(Pkt.Weight) / NumChunks);
                  PktList.Add(Pkt);
                end;
              end;
            end;
            Packets := PktList.ToArray;
            if Length(Packets) > 0 then
              Result.DeviceUsed := 'GPU: ' + GpuEval.AdapterName;
          except
            on E: EGpuTransportError do
            begin
              SetLength(Packets, 0);
              Result.DeviceUsed := 'CPU';
              Result.GpuError := E.Message;
            end;
          end;
        finally
          GpuEval.Free;
          PktList.Free;
        end;
      end
      else
      begin
        Result.DeviceUsed := 'CPU';
        Result.GpuError := DummyErr;
      end;
    end;

    if (ATerminated <> nil) and (TInterlocked.CompareExchange(ATerminated^, 0, 0) <> 0) then
      Exit;

    if Length(Packets) = 0 then
    begin
      Result.DeviceUsed := 'CPU';
      if ProjCopy.Simulation.NumParticles < 8000000 then
        ProjCopy.Simulation.NumParticles := 8000000;
      Cfg := BuildTransportFromProject(ProjCopy, Mats, AProjectDir,
        ProjCopy.Simulation.NumParticles,
        BaseSeed,
        ProjCopy.Simulation.NumThreads, BergStates, PArPa, PO2Pa, PN2Pa, TotalPowerW);
      Cfg.CancelFlag := ATerminated;
      TrRes := RunTransportMC(Cfg);
      if (ATerminated <> nil) and (TInterlocked.CompareExchange(ATerminated^, 0, 0) <> 0) then
        Exit;
      Packets := TrRes.BladePackets;
    end;
  end;

  if Length(Packets) = 0 then
    raise EPvdOptimizeError.Create('No blade-plane packets recorded for blade_ramp optimization');

  SetLength(SegDx, M);
  SetLength(SegAbsDx, M);
  SetLength(SegMinX, M);
  SetLength(SegMaxX, M);
  SetLength(SegInvSpan, M);
  SetLength(SegMaps, M);
  for J := 0 to M - 1 do
  begin
    SegDx[J] := XKnots[J + 1] - XKnots[J];
    SegAbsDx[J] := Abs(SegDx[J]);
    SegMinX[J] := Min(XKnots[J], XKnots[J + 1]);
    SegMaxX[J] := Max(XKnots[J], XKnots[J + 1]);
    if SegMaxX[J] > SegMinX[J] then
      SegInvSpan[J] := 1.0 / (SegMaxX[J] - SegMinX[J])
    else
      SegInvSpan[J] := 0.0;
    SetLength(SegMaps[J], NumCells);
  end;

  for K := 0 to High(Packets) do
  begin
    Pkt := Packets[K];
    if (Pkt.Weight <= 0.0) or (Pkt.Vz >= -1.0e-12) then
      Continue;
    VzAbs := Abs(Double(Pkt.Vz));
    DtGap := GapZ / VzAbs;
    XSub := Double(Pkt.Xb) + Double(Pkt.Vx) * DtGap;
    YSub := Double(Pkt.Yb) + Double(Pkt.Vy) * DtGap;
    if (XSub < -HalfWx) or (XSub > HalfWx) or (YSub < -HalfWy) or (YSub > HalfWy) then
      Continue;

    Ix := Floor((XSub + HalfWx) * InvDx);
    Iy := Floor((YSub + HalfWy) * InvDy);
    if Ix >= GridNx then Ix := GridNx - 1;
    if Iy >= GridNy then Iy := GridNy - 1;
    if (Ix < 0) or (Iy < 0) then
      Continue;
    CellIdx := Iy * GridNx + Ix;
    Xb := Double(Pkt.Xb);
    RateContrib := (Double(Pkt.Weight) / TRef) * InvCellArea;

    for J := 0 to M - 1 do
    begin
      if Xb <= SegMinX[J] then
        Continue
      else if Xb >= SegMaxX[J] then
        FracOpen := 1.0
      else
        FracOpen := (Xb - SegMinX[J]) * SegInvSpan[J];
      SegMaps[J][CellIdx] := SegMaps[J][CellIdx] + RateContrib * FracOpen;
    end;
  end;

  SetLength(AMat, NTargets);
  for I := 0 to NTargets - 1 do
  begin
    SetLength(AMat[I], M);
    for J := 0 to M - 1 do
      AMat[I][J] := SampleGridXBandAt(SegMaps[J], GridNx, GridNy,
        WidthX, WidthY, AInput.TargetXMm[I]);
  end;

  SetLength(HMat, M);
  SetLength(GVec, M);
  SetLength(TauLo, M);
  SetLength(TauHi, M);
  SetLength(Tau, M);
  for I := 0 to M - 1 do
  begin
    SetLength(HMat[I], M);
    TauLo[I] := SegAbsDx[I] / AInput.MaxSpeedMmPerS;
    if AInput.MinSpeedMmPerS > 0.0 then
      TauHi[I] := SegAbsDx[I] / AInput.MinSpeedMmPerS
    else
      TauHi[I] := 1.0e9;
    Tau[I] := Max(TauLo[I], Min(TauHi[I], Max(1.0, TRef / M)));
  end;

  for I := 0 to M - 1 do
  begin
    GVec[I] := 0.0;
    for K := 0 to NTargets - 1 do
      GVec[I] := GVec[I] - AMat[K][I] * AInput.TargetThicknessAngstrom[K];
    for J := I to M - 1 do
    begin
      RateContrib := 0.0;
      for K := 0 to NTargets - 1 do
        RateContrib := RateContrib + AMat[K][I] * AMat[K][J];
      HMat[I][J] := RateContrib;
      HMat[J][I] := RateContrib;
    end;
  end;

  MeanDiag := 0.0;
  MeanDx := 0.0;
  for I := 0 to M - 1 do
  begin
    MeanDiag := MeanDiag + HMat[I][I];
    MeanDx := MeanDx + SegAbsDx[I];
  end;
  MeanDiag := Max(1.0e-9, MeanDiag / M);
  MeanDx := Max(1.0e-6, MeanDx / M);

  Lambda := Max(0.0, AInput.SmoothnessLambda) * MeanDiag * Sqr(MeanDx) * 0.05;
  if Lambda <= 0.0 then
    Lambda := 1.0e-6 * MeanDiag * Sqr(MeanDx);

  for I := 0 to M - 3 do
  begin
    if (HMat[I][I] <= 1.0e-4 * MeanDiag) or
       (HMat[I + 1][I + 1] <= 1.0e-4 * MeanDiag) or
       (HMat[I + 2][I + 2] <= 1.0e-4 * MeanDiag) then
      Continue;
    W1 := 1.0 / Max(SegAbsDx[I], 1.0e-6);
    W2 := -2.0 / Max(SegAbsDx[I + 1], 1.0e-6);
    RateContrib := 1.0 / Max(SegAbsDx[I + 2], 1.0e-6);
    HMat[I][I] := HMat[I][I] + Lambda * W1 * W1;
    HMat[I + 1][I + 1] := HMat[I + 1][I + 1] + Lambda * W2 * W2;
    HMat[I + 2][I + 2] := HMat[I + 2][I + 2] + Lambda * RateContrib * RateContrib;
    HMat[I][I + 1] := HMat[I][I + 1] + Lambda * W1 * W2;
    HMat[I + 1][I] := HMat[I + 1][I] + Lambda * W1 * W2;
    HMat[I][I + 2] := HMat[I][I + 2] + Lambda * W1 * RateContrib;
    HMat[I + 2][I] := HMat[I + 2][I] + Lambda * W1 * RateContrib;
    HMat[I + 1][I + 2] := HMat[I + 1][I + 2] + Lambda * W2 * RateContrib;
    HMat[I + 2][I + 1] := HMat[I + 2][I + 1] + Lambda * W2 * RateContrib;
  end;

  for I := 0 to M - 2 do
  begin
    if (HMat[I][I] <= 1.0e-4 * MeanDiag) or (HMat[I + 1][I + 1] <= 1.0e-4 * MeanDiag) then
      Continue;
    W1 := 1.0 / Max(SegAbsDx[I], 1.0e-6);
    W2 := -1.0 / Max(SegAbsDx[I + 1], 1.0e-6);
    HMat[I][I] := HMat[I][I] + 0.05 * Lambda * W1 * W1;
    HMat[I + 1][I + 1] := HMat[I + 1][I + 1] + 0.05 * Lambda * W2 * W2;
    HMat[I][I + 1] := HMat[I][I + 1] + 0.05 * Lambda * W1 * W2;
    HMat[I + 1][I] := HMat[I + 1][I] + 0.05 * Lambda * W1 * W2;
  end;

  for I := 0 to M - 1 do
  begin
    if HMat[I][I] <= 1.0e-4 * MeanDiag then
    begin
      HMat[I][I] := HMat[I][I] + 1.0e-3 * MeanDiag;
      GVec[I] := GVec[I] - (1.0e-3 * MeanDiag) * TauLo[I];
    end
    else
      HMat[I][I] := HMat[I][I] + 1.0e-10 * MeanDiag;
  end;

  if (MaxAccel > 0.0) and (MaxAccel < 1.0e9) and (M >= 1) then
  begin
    TauMinRest := Sqrt(2.0 * SegAbsDx[0] / (MaxAccel * 0.99999)) * (1.0 + 1.0e-9);
    TauLo[0] := Min(TauHi[0], Max(TauLo[0], TauMinRest));
    if M > 1 then
    begin
      TauMinRest := Sqrt(2.0 * SegAbsDx[M - 1] / (MaxAccel * 0.99999)) * (1.0 + 1.0e-9);
      TauLo[M - 1] := Min(TauHi[M - 1], Max(TauLo[M - 1], TauMinRest));
    end;
  end;

  WorkTauLo := Copy(TauLo);
  for AccelIter := 1 to 6 do
  begin
    SolveBoxQpActiveSet(HMat, GVec, WorkTauLo, TauHi, Tau);
    for I := 0 to M - 1 do
      Tau[I] := Max(Tau[I], WorkTauLo[I] * (1.0 + 1.0e-9));
    ProjTau := Copy(Tau);
    ProjectSegmentAccelerationBounds(SegDx, MaxAccel, TauHi, ProjTau);
    AnyBoundRaised := False;
    for I := 0 to M - 1 do
      if ProjTau[I] > Tau[I] * (1.0 + 1.0e-7) then
      begin
        WorkTauLo[I] := Min(TauHi[I], Max(WorkTauLo[I], ProjTau[I]));
        AnyBoundRaised := True;
      end;
    Tau := ProjTau;
    if not AnyBoundRaised then
      Break;
  end;

  SetLength(Result.Trajectory.TimesSec, M + 1);
  SetLength(Result.Trajectory.BladePosXMm, M + 1);
  Result.Trajectory.TimesSec[0] := 0.0;
  Result.Trajectory.BladePosXMm[0] := XKnots[0];
  for J := 0 to M - 1 do
  begin
    Result.Trajectory.TimesSec[J + 1] := Result.Trajectory.TimesSec[J] + Tau[J];
    Result.Trajectory.BladePosXMm[J + 1] := XKnots[J + 1];
  end;
  Result.SegmentDwellSec := Tau;
  Result.TotalDurationSec := Result.Trajectory.TimesSec[M];

  SetLength(ScaledPackets, Length(Packets));
  RateContrib := Result.TotalDurationSec / TRef;
  for K := 0 to High(Packets) do
  begin
    ScaledPackets[K] := Packets[K];
    ScaledPackets[K].Weight := Single(Double(Packets[K].Weight) * RateContrib);
  end;

  Result.PredictedThicknessMapAngstrom := EvaluateBladeTrajectoryFast(
    ScaledPackets, Result.Trajectory, GapZ, GridNx, GridNy, WidthX, WidthY);

  SetLength(Result.PredictedAtTargetsAngstrom, NTargets);
  SumSqErr := 0.0;
  RmsObs := 0.0;
  for I := 0 to NTargets - 1 do
  begin
    Result.PredictedAtTargetsAngstrom[I] := SampleGridXBandAt(
      Result.PredictedThicknessMapAngstrom, GridNx, GridNy,
      WidthX, WidthY, AInput.TargetXMm[I]);
    SumSqErr := SumSqErr + Sqr(Result.PredictedAtTargetsAngstrom[I] -
      AInput.TargetThicknessAngstrom[I]);
    RmsObs := RmsObs + Sqr(AInput.TargetThicknessAngstrom[I]);
  end;
  RmsObs := Sqrt(RmsObs / NTargets);
  Result.RmseAngstrom := Sqrt(SumSqErr / NTargets);
  Result.RelRmsePct := 100.0 * Result.RmseAngstrom / Max(RmsObs, 1.0e-12);

  Result.MaxSpeedUsedMmPerS := 0.0;
  Result.MaxAccelUsedMmPerS2 := 0.0;
  for J := 0 to M - 1 do
  begin
    DtCurr := Result.Trajectory.TimesSec[J + 1] - Result.Trajectory.TimesSec[J];
    if DtCurr > 0.0 then
    begin
      VCurr := (Result.Trajectory.BladePosXMm[J + 1] -
        Result.Trajectory.BladePosXMm[J]) / DtCurr;
      if Abs(VCurr) > Result.MaxSpeedUsedMmPerS then
        Result.MaxSpeedUsedMmPerS := Abs(VCurr);
      if (J = 0) or (J = M - 1) then
      begin
        Accel := Abs(VCurr) / (0.5 * DtCurr);
        if Accel > Result.MaxAccelUsedMmPerS2 then
          Result.MaxAccelUsedMmPerS2 := Accel;
      end;
    end;
    if J > 0 then
    begin
      DtPrev := Result.Trajectory.TimesSec[J] - Result.Trajectory.TimesSec[J - 1];
      if (DtPrev > 0.0) and (DtCurr > 0.0) then
      begin
        VPrev := (Result.Trajectory.BladePosXMm[J] -
          Result.Trajectory.BladePosXMm[J - 1]) / DtPrev;
        VCurr := (Result.Trajectory.BladePosXMm[J + 1] -
          Result.Trajectory.BladePosXMm[J]) / DtCurr;
        Accel := Abs(VCurr - VPrev) / (0.5 * (DtPrev + DtCurr));
        if Accel > Result.MaxAccelUsedMmPerS2 then
          Result.MaxAccelUsedMmPerS2 := Accel;
      end;
    end;
  end;

  Result.UpdatedProject := CloneProjectArrays(AProject);
  Result.UpdatedProject.Chamber.BladeEnabled := True;
  Result.UpdatedProject.Chamber.BladeEdgeXMm := XKnots[0];
  Result.UpdatedProject.Simulation.DepositionTimeSec := Result.TotalDurationSec;
  Result.UpdatedProject.Simulation.RecordBladePackets := True;
  Result.UpdatedProject.Simulation.UseTimeSlicedBlade := True;
  Result.UpdatedProject.BladeTrajectory := Result.Trajectory;

  Stopwatch.Stop;
  Result.ElapsedMs := Stopwatch.Elapsed.TotalMilliseconds;
end;

function ApplyControlsToProject(const ABase: TPvdProject;
  const AMats: TArray<TMaterialEntry>;
  const AControls: TArray<TSetpointControlBound>;
  const AX: TArray<Double>): TPvdProject;
var
  I, S, SrcIdx: Integer;
  HasPowerCtrl, HasCurrentCtrl: TArray<Boolean>;
  Veff: Double;
begin
  Result := CloneProjectArrays(ABase);
  SetLength(HasPowerCtrl, Length(Result.Sources));
  SetLength(HasCurrentCtrl, Length(Result.Sources));
  for I := 0 to High(AControls) do
  begin
    SrcIdx := AControls[I].SourceIndex;
    if SrcIdx >= 0 then
    begin
      if (Length(Result.Sources) > 0) and (SrcIdx > High(Result.Sources)) then
        SrcIdx := 0;
    end;

    case AControls[I].Control of
      scPressureArMTorr:
        Result.Gas.PressureArMTorr := AX[I];
      scLiftZMm:
        if Length(Result.Sources) > 0 then
        begin
          if SrcIdx < 0 then
            for S := 0 to High(Result.Sources) do
              Result.Sources[S].Pose.LiftZMm := AX[I]
          else
            Result.Sources[SrcIdx].Pose.LiftZMm := AX[I];
        end;
      scDischargePowerW:
        if Length(Result.Sources) > 0 then
        begin
          if SrcIdx < 0 then
            for S := 0 to High(Result.Sources) do
            begin
              Result.Sources[S].DischargePowerW := AX[I];
              HasPowerCtrl[S] := True;
            end
          else
          begin
            Result.Sources[SrcIdx].DischargePowerW := AX[I];
            HasPowerCtrl[SrcIdx] := True;
          end;
        end;
      scIonCurrentA:
        if Length(Result.Sources) > 0 then
        begin
          if SrcIdx < 0 then
            for S := 0 to High(Result.Sources) do
            begin
              Result.Sources[S].IonCurrentA := AX[I];
              HasCurrentCtrl[S] := True;
            end
          else
          begin
            Result.Sources[SrcIdx].IonCurrentA := AX[I];
            HasCurrentCtrl[SrcIdx] := True;
          end;
        end;
      scBiasV:
        Result.Substrate.BiasV := AX[I];
      scFlowO2Sccm:
        Result.Gas.FlowO2Sccm := AX[I];
      scFlowN2Sccm:
        Result.Gas.FlowN2Sccm := AX[I];
    end;
  end;

  for S := 0 to High(Result.Sources) do
  begin
    if (S <= High(ABase.Sources)) and
       (ABase.Sources[S].DischargePowerW > 0.0) and
       (ABase.Sources[S].IonCurrentA > 1.0e-6) then
      Veff := ABase.Sources[S].DischargePowerW / ABase.Sources[S].IonCurrentA
    else if (S <= High(AMats)) and (AMats[S].MetallicVoltageV > 0.0) then
      Veff := AMats[S].MetallicVoltageV
    else
      Veff := 500.0;
    Veff := EnsureRange(Veff, 100.0, 1500.0);

    if HasPowerCtrl[S] and (not HasCurrentCtrl[S]) then
      Result.Sources[S].IonCurrentA := Result.Sources[S].DischargePowerW / Veff
    else if HasCurrentCtrl[S] and (not HasPowerCtrl[S]) then
      Result.Sources[S].DischargePowerW := Result.Sources[S].IonCurrentA * Veff;
  end;
end;

function EvaluateSetpointCandidate(const AProj: TPvdProject;
  const AMats: TArray<TMaterialEntry>; const ATargets: TProcessSetpointTargets;
  const AProjectDir: string; AParticles: Int64; ASeed: UInt64;
  AGpuEval: TGpuTransportEvaluator; out AGpuFaultMsg: string;
  out ARate, ANonUnifPct, AEdep, AJiJn: Double): Double;
var
  WorkProj: TPvdProject;
  EvalMats: TArray<TMaterialEntry>;
  SingleSrc: TArray<TPvdSourceProject>;
  Cfg: TTransportConfig;
  TrRes: TTransportResult;
  BergStates: TArray<TBergState>;
  PArPa, PO2Pa, PN2Pa, TotalPowerW, DepTimeSec, MeanMetalFlux: Double;
  I, S, TargetSrc, NumCells, LayerCells: Integer;
  SumThick, MeanThick, SumEdep, SumEdepW, W, SubWx, SubWy: Double;
  GridScale, LayerSum, LayerMean, LayerNonUnif, SumRate, SumRateErr: Double;
  LayerRates, CellFluxW: TArray<Double>;
  IsSeqMultiLayer, IsRotateSub: Boolean;
  SpName: string;
  SheathIn: TSheathInput;
  SheathRes: TSheathResult;
begin
  AGpuFaultMsg := '';
  WorkProj := CloneProjectArrays(AProj);
  WorkProj.MdProbes := nil;
  WorkProj.Simulation.RecordBladePackets := False;
  WorkProj.Simulation.UseTimeSlicedBlade := False;
  if WorkProj.Simulation.DepositionTimeSec <= 0.0 then
    WorkProj.Simulation.DepositionTimeSec := 1.0;
  DepTimeSec := WorkProj.Simulation.DepositionTimeSec;

  if (WorkProj.Simulation.GridNx * WorkProj.Simulation.GridNy > 144) and
     (AParticles < Int64(WorkProj.Simulation.GridNx) * Int64(WorkProj.Simulation.GridNy) * 100) then
  begin
    GridScale := Sqrt(144.0 / (WorkProj.Simulation.GridNx * WorkProj.Simulation.GridNy));
    WorkProj.Simulation.GridNx := Max(4, Round(WorkProj.Simulation.GridNx * GridScale));
    WorkProj.Simulation.GridNy := Max(4, Round(WorkProj.Simulation.GridNy * GridScale));
  end;

  if ATargets.HasTargetSource and
     (ATargets.TargetSourceIndex >= 0) and
     (ATargets.TargetSourceIndex <= High(WorkProj.Sources)) and
     (ATargets.TargetSourceIndex <= High(AMats)) then
  begin
    TargetSrc := ATargets.TargetSourceIndex;
    SetLength(SingleSrc, 1);
    SingleSrc[0] := WorkProj.Sources[TargetSrc];
    WorkProj.Sources := SingleSrc;
    SetLength(EvalMats, 1);
    EvalMats[0] := AMats[TargetSrc];
  end
  else
    EvalMats := AMats;

  Cfg := BuildTransportFromProject(WorkProj, EvalMats, AProjectDir, AParticles, ASeed,
    WorkProj.Simulation.NumThreads, BergStates, PArPa, PO2Pa, PN2Pa, TotalPowerW);
  if AGpuEval <> nil then
  begin
    try
      TrRes := AGpuEval.RunTransport(Cfg);
    except
      on E: EGpuTransportError do
      begin
        AGpuFaultMsg := E.Message;
        TrRes := RunTransportMC(Cfg);
      end;
    end;
  end
  else
    TrRes := RunTransportMC(Cfg);

  if WorkProj.Substrate.IncludeIonBiasResputtering then
    ApplySheathResputteringForProject(WorkProj, EvalMats, TotalPowerW,
      PArPa, PO2Pa, PN2Pa, TrRes);

  NumCells := Length(TrRes.ThicknessAngstrom);
  SetLength(CellFluxW, NumCells);
  for I := 0 to NumCells - 1 do
    CellFluxW[I] := 0.0;
  for S := 0 to High(TrRes.SpeciesKinds) do
  begin
    if S <= High(TrRes.SpeciesNames) then
      SpName := TrRes.SpeciesNames[S]
    else
      SpName := '';
    if not IsDepositingMetalSpecies(TrRes.SpeciesKinds[S], SpName) then
      Continue;
    if S > High(TrRes.FluxBySpecies) then
      Continue;
    for I := 0 to Min(NumCells - 1, High(TrRes.FluxBySpecies[S])) do
      CellFluxW[I] := CellFluxW[I] + Max(0.0, TrRes.FluxBySpecies[S][I]);
  end;

  SumEdep := 0.0;
  SumEdepW := 0.0;
  for I := 0 to NumCells - 1 do
  begin
    W := CellFluxW[I];
    if W <= 0.0 then
      W := Max(0.0, TrRes.ThicknessAngstrom[I]);
    if (W > 0.0) and (I <= High(TrRes.DepEnergyPerAtomEv)) then
    begin
      SumEdep := SumEdep + TrRes.DepEnergyPerAtomEv[I] * W;
      SumEdepW := SumEdepW + W;
    end;
  end;
  if SumEdepW > 0.0 then
    AEdep := SumEdep / SumEdepW
  else
    AEdep := 0.0;

  SubWx := WorkProj.Substrate.WidthXMm;
  if SubWx <= 0.0 then
    SubWx := WorkProj.Chamber.SubstrateWidthXMm;
  SubWy := WorkProj.Substrate.WidthYMm;
  if SubWy <= 0.0 then
    SubWy := WorkProj.Chamber.SubstrateWidthYMm;
  IsRotateSub := WorkProj.Substrate.Motion = smRotate;

  IsSeqMultiLayer := (WorkProj.SourceMode = srmSequential) and
    (Length(TrRes.SourceThicknessAngstrom) > 1);
  if IsSeqMultiLayer then
  begin
    SetLength(LayerRates, Length(TrRes.SourceThicknessAngstrom));
    SumRate := 0.0;
    ANonUnifPct := 0.0;
    for S := 0 to High(TrRes.SourceThicknessAngstrom) do
    begin
      LayerCells := Length(TrRes.SourceThicknessAngstrom[S]);
      LayerSum := 0.0;
      for I := 0 to LayerCells - 1 do
        LayerSum := LayerSum + TrRes.SourceThicknessAngstrom[S][I];
      if LayerCells > 0 then
        LayerMean := LayerSum / LayerCells
      else
        LayerMean := 0.0;
      LayerRates[S] := LayerMean / DepTimeSec;
      SumRate := SumRate + LayerRates[S];
      if LayerMean > 1.0e-12 then
        LayerNonUnif := ComputeSmoothNonUniformityPct(TrRes.SourceThicknessAngstrom[S],
          TrRes.GridNx, TrRes.GridNy, SubWx, SubWy, IsRotateSub)
      else
        LayerNonUnif := 100.0;
      if LayerNonUnif > ANonUnifPct then
        ANonUnifPct := LayerNonUnif;
    end;
    ARate := SumRate / Length(LayerRates);
  end
  else
  begin
    SumThick := 0.0;
    for I := 0 to NumCells - 1 do
      SumThick := SumThick + TrRes.ThicknessAngstrom[I];

    if NumCells > 0 then
    begin
      MeanThick := SumThick / NumCells;
      ARate := MeanThick / DepTimeSec;
    end
    else
    begin
      MeanThick := 0.0;
      ARate := 0.0;
    end;

    if MeanThick > 1.0e-12 then
      ANonUnifPct := ComputeSmoothNonUniformityPct(TrRes.ThicknessAngstrom,
        TrRes.GridNx, TrRes.GridNy, SubWx, SubWy, IsRotateSub)
    else
      ANonUnifPct := 100.0;
  end;

  SheathIn := BuildSheathInputFromProject(WorkProj, EvalMats[0], TotalPowerW,
    PArPa, PO2Pa, PN2Pa);

  MeanMetalFlux := ComputeMeanSubstrateMetalFlux(TrRes);
  SheathRes := SolveBipolarSheath(SheathIn, MeanMetalFlux, ASeed);
  AJiJn := SheathRes.IonToNeutralRatio;

  Result := 0.0;
  if ATargets.HasTargetRate then
  begin
    if IsSeqMultiLayer then
    begin
      SumRateErr := 0.0;
      for S := 0 to High(LayerRates) do
        SumRateErr := SumRateErr +
          Sqr((LayerRates[S] - ATargets.TargetRateAngstromPerS) /
              Max(Abs(ATargets.TargetRateAngstromPerS), 1.0e-6));
      Result := Result + IfThen(ATargets.RateWeight > 0.0, ATargets.RateWeight, 1.0) *
        (SumRateErr / Length(LayerRates));
    end
    else
      Result := Result + IfThen(ATargets.RateWeight > 0.0, ATargets.RateWeight, 1.0) *
        Sqr((ARate - ATargets.TargetRateAngstromPerS) /
            Max(Abs(ATargets.TargetRateAngstromPerS), 1.0e-6));
  end;

  if ATargets.HasMaxNonUniformity and (ANonUnifPct > ATargets.MaxNonUniformityPct) then
    Result := Result + IfThen(ATargets.UniformityWeight > 0.0, ATargets.UniformityWeight, 1.0) *
      Sqr((ANonUnifPct - ATargets.MaxNonUniformityPct) /
          Max(ATargets.MaxNonUniformityPct, 1.0));

  if ATargets.HasTargetDepEnergy then
    Result := Result + IfThen(ATargets.DepEnergyWeight > 0.0, ATargets.DepEnergyWeight, 1.0) *
      Sqr((AEdep - ATargets.TargetDepEnergyEv) /
          Max(Abs(ATargets.TargetDepEnergyEv), 1.0));

  if ATargets.HasTargetIonToNeutral then
    Result := Result + IfThen(ATargets.IonToNeutralWeight > 0.0, ATargets.IonToNeutralWeight, 1.0) *
      Sqr((AJiJn - ATargets.TargetIonToNeutralRatio) /
          Max(Abs(ATargets.TargetIonToNeutralRatio), 1.0e-6));
end;

function OptimizeProcessSetpoints(const AProject: TPvdProject;
  const AControls: TArray<TSetpointControlBound>;
  const ATargets: TProcessSetpointTargets;
  AProgress: TLfpsoProgressProc;
  ATerminated: PInteger;
  const AProjectDir: string): TProcessSetpointsOptimizeResult;
var
  Stopwatch: TStopwatch;
  Errors: TArray<string>;
  MatLib: TMaterialLibrary;
  Mats: TArray<TMaterialEntry>;
  SwarmBounds: TArray<TSwarmBound>;
  I: Integer;
  BaseSeed: UInt64;
  Particles: Int64;
  EvalFunc: TSwarmCostFunc;
  SwarmRes: TSwarmEvalResult;
  OptProj: TPvdProject;
  DummyFault: string;
begin
  Stopwatch := TStopwatch.StartNew;
  Result := Default(TProcessSetpointsOptimizeResult);

  if not ValidateProject(AProject, Errors) then
    raise EPvdOptimizeError.Create(String.Join('; ', Errors));

  if (not ATargets.HasTargetRate) and (not ATargets.HasMaxNonUniformity) and
     (not ATargets.HasTargetDepEnergy) and (not ATargets.HasTargetIonToNeutral) then
    raise EPvdOptimizeError.Create('process_setpoints requires at least one enabled target');
  if ATargets.HasTargetRate and ((not IsFiniteNum(ATargets.TargetRateAngstromPerS)) or (not IsFiniteNum(ATargets.RateWeight))) then
    raise EPvdOptimizeError.Create('process_setpoints target rate/weight must be finite');
  if ATargets.HasMaxNonUniformity and ((not IsFiniteNum(ATargets.MaxNonUniformityPct)) or (not IsFiniteNum(ATargets.UniformityWeight))) then
    raise EPvdOptimizeError.Create('process_setpoints uniformity target/weight must be finite');
  if ATargets.HasTargetDepEnergy and ((not IsFiniteNum(ATargets.TargetDepEnergyEv)) or (not IsFiniteNum(ATargets.DepEnergyWeight))) then
    raise EPvdOptimizeError.Create('process_setpoints deposition energy target/weight must be finite');
  if ATargets.HasTargetIonToNeutral and ((not IsFiniteNum(ATargets.TargetIonToNeutralRatio)) or (not IsFiniteNum(ATargets.IonToNeutralWeight))) then
    raise EPvdOptimizeError.Create('process_setpoints Ji/Jn target/weight must be finite');

  for I := 0 to High(AControls) do
  begin
    if (not IsFiniteNum(AControls[I].MinVal)) or (not IsFiniteNum(AControls[I].MaxVal)) or
       (AControls[I].MinVal > AControls[I].MaxVal) then
      raise EInvertedFitRange.CreateFmt(
        'process_setpoints control[%d]: inverted or non-finite range [%g, %g]',
        [I, AControls[I].MinVal, AControls[I].MaxVal]);
    if (Length(AProject.Sources) > 0) and
       ((AControls[I].SourceIndex < -1) or (AControls[I].SourceIndex >= Length(AProject.Sources))) then
      raise EInvertedFitRange.CreateFmt(
        'process_setpoints control[%d].source_index out of range', [I]);
  end;

  if ATargets.HasTargetSource and (Length(AProject.Sources) > 0) and
     ((ATargets.TargetSourceIndex < 0) or (ATargets.TargetSourceIndex >= Length(AProject.Sources))) then
    raise EInvertedFitRange.CreateFmt(
      'process_setpoints target_source_index (%d) out of range',
      [ATargets.TargetSourceIndex]);

  MatLib := TMaterialLibrary.Create;
  try
    MatLib.LoadFromFile(ResolveDataFilePath('materials.json'));
    SetLength(Mats, Length(AProject.Sources));
    for I := 0 to High(AProject.Sources) do
      if not MatLib.FindBySymbol(AProject.Sources[I].MaterialSymbol, Mats[I]) then
        raise EPvdOptimizeError.CreateFmt(
          'Unknown material symbol "%s"', [AProject.Sources[I].MaterialSymbol]);
  finally
    MatLib.Free;
  end;

  BaseSeed := AProject.Simulation.Seed;
  if BaseSeed = 0 then
    BaseSeed := 42;
  Particles := AProject.Lfpso.FitParticles;
  if Particles <= 0 then
    Particles := AProject.Simulation.NumParticles;
  if Particles <= 0 then
    Particles := 30000;

  SetLength(SwarmBounds, Length(AControls));
  for I := 0 to High(AControls) do
  begin
    SwarmBounds[I].MinVal := AControls[I].MinVal;
    SwarmBounds[I].MaxVal := AControls[I].MaxVal;
    SwarmBounds[I].InitVal := AControls[I].InitVal;
    SwarmBounds[I].LogScale := False;
  end;

  EvalFunc := function(const AX: TArray<Double>; AGpuEval: TGpuTransportEvaluator;
    AInnerThreads: Integer; out AGpuFaultMsg: string): Double
  var
    CandProj: TPvdProject;
    R, U, E, JRatio: Double;
  begin
    CandProj := ApplyControlsToProject(AProject, Mats, AControls, AX);
    if AInnerThreads > 0 then
      CandProj.Simulation.NumThreads := AInnerThreads;
    Result := EvaluateSetpointCandidate(CandProj, Mats, ATargets, AProjectDir, Particles,
      BaseSeed, AGpuEval, AGpuFaultMsg, R, U, E, JRatio);
  end;

  if Length(AControls) > 0 then
  begin
    SwarmRes := RunLfpsoSwarm(SwarmBounds, AProject.Lfpso, BaseSeed,
      AProject.Simulation.UseGPU, EvalFunc, AProgress, ATerminated);
    OptProj := ApplyControlsToProject(AProject, Mats, AControls, SwarmRes.BestX);
  end
  else
  begin
    SwarmRes := Default(TSwarmEvalResult);
    SwarmRes.DeviceUsed := 'CPU';
    OptProj := CloneProjectArrays(AProject);
  end;

  if (ATerminated <> nil) and (TInterlocked.CompareExchange(ATerminated^, 0, 0) <> 0) then
    Result.BestCost := SwarmRes.BestCost
  else
    Result.BestCost := EvaluateSetpointCandidate(OptProj, Mats, ATargets, AProjectDir,
      Particles, BaseSeed, nil, DummyFault,
      Result.AchievedRateAngstromPerS, Result.AchievedNonUniformityPct,
      Result.AchievedDepEnergyEv, Result.AchievedIonToNeutralRatio);
  Result.IterationsRun := SwarmRes.IterationsRun;
  Result.DeviceUsed := SwarmRes.DeviceUsed;
  Result.GpuError := SwarmRes.GpuError;
  Result.OptimizedProject := OptProj;
  Stopwatch.Stop;
  Result.ElapsedMs := Stopwatch.Elapsed.TotalMilliseconds;
end;

end.
