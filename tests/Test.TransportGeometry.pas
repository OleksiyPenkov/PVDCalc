unit Test.TransportGeometry;

interface

uses
  System.SysUtils, System.Math,
  DUnitX.TestFramework,
  PVDCalc.Types, PVDCalc.Materials, PVDCalc.BergReactive,
  PVDCalc.TargetBCA, PVDCalc.ScatteringZBL,
  PVDCalc.Geometry, PVDCalc.TransportMC;

type
  [TestFixture]
  TTransportGeometryTests = class
  private
    FLib: TMaterialLibrary;
    function LoadMaterial(const ASymbol: string): TMaterialEntry;
    function MakeDefaultGeometry(AWidthXMm, AWidthYMm: Double): TChamberGeometry;
    function MakeDefaultSource(const AMat: TMaterialEntry; ALiftZMm, AR0Mm,
      ASigmaRMm, ADischargeV, AIonCurrentA: Double): TSourceConfig;
    function ExactRingCosineIntegral(AR, AR0, AD: Double): Double;
    function ComputeNormalizedRmse(const AA, AB: TArray<Double>): Double;
    function FindSpeciesIndex(const ARes: TTransportResult;
      const AName: string; AKind: TSpeciesKind): Integer;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;

    [Test]
    procedure TestV1VacuumRingCosineVsAnalyticalIntegral;
    [Test]
    procedure TestVacuumBallisticZeroPressure;
    [Test]
    procedure TestV2MovingBladePenumbraFastVsExactAndTimeSliced;
    [Test]
    procedure TestReactiveSiO2ResputteringBladeFastVsTimeSliced;
    [Test]
    procedure TestSubstrateRotateCosputterAndReactiveDensity;
    [Test]
    procedure TestOneMillionParticlesDeterminismAndTiming;
    [Test]
    procedure TestWorkerFatalExceptionPropagation;
    [Test]
    procedure TestTargetDiskRedepositionAbsorptionAndNoSelfHit;
    [Test]
    procedure TestDeriveStreamSeedAndRotateProbeSymmetry;
    [Test]
    procedure TestRotateAzimuthalAverageParabolicExactAndCenterStable;
    [Test]
    procedure TestAdaptiveStaticSmoothingAndSparseRotate;
    [Test]
    procedure TestYamamura96YieldsRotateCornerProbeAndThreadDeterminism;
  end;

implementation

procedure TTransportGeometryTests.Setup;
begin
  FLib := TMaterialLibrary.Create;
  FLib.LoadFromFile(ResolveDataFilePath('materials.json'));
end;

procedure TTransportGeometryTests.TearDown;
begin
  FLib.Free;
  FLib := nil;
end;

function TTransportGeometryTests.LoadMaterial(const ASymbol: string): TMaterialEntry;
begin
  if not FLib.FindBySymbol(ASymbol, Result) then
    raise Exception.CreateFmt('Material not found: %s', [ASymbol]);
end;

function TTransportGeometryTests.MakeDefaultGeometry(AWidthXMm, AWidthYMm: Double): TChamberGeometry;
begin
  Result := Default(TChamberGeometry);
  Result.ChamberRadiusMm := 200.0;
  Result.ChamberHeightMm := 250.0;
  Result.WallAreaMm2 := 2.0 * Pi * 200.0 * 250.0;
  Result.ChimneyEnabled := False;
  Result.ChimneyRadiusMm := 60.0;
  Result.ChimneyHeightMm := 30.0;
  Result.ShutterOpen := True;
  Result.ShutterZMm := 50.0;
  Result.SubstrateWidthXMm := AWidthXMm;
  Result.SubstrateWidthYMm := AWidthYMm;
  Result.HolderAreaMm2 := AWidthXMm * AWidthYMm;
  Result.BladeEnabled := False;
  Result.BladeGapZMm := 0.3;
  Result.BladeEdgeXMm := 0.0;
end;

function TTransportGeometryTests.MakeDefaultSource(const AMat: TMaterialEntry;
  ALiftZMm, AR0Mm, ASigmaRMm, ADischargeV, AIonCurrentA: Double): TSourceConfig;
begin
  Result := Default(TSourceConfig);
  Result.Pose.Kind := pskMagnetron;
  Result.Pose.CenterXMm := 0.0;
  Result.Pose.CenterYMm := 0.0;
  Result.Pose.LiftZMm := ALiftZMm;
  Result.Pose.TiltThetaRad := 0.0;
  Result.Pose.TiltPhiRad := 0.0;
  Result.Pose.TargetRadiusMm := 50.0;
  Result.Material := AMat;
  Result.Racetrack := CreateGaussianRacetrack(50.0, AR0Mm, ASigmaRMm);
  Result.IonCurrentA := AIonCurrentA;
  Result.BergState := Default(TBergState);
  Result.BergState.DischargeVoltageV := ADischargeV;
  Result.BergState.EffectiveMetalYield := AMat.MetallicYieldAt500eV;
  Result.NegIonYieldOverride := -1.0;
end;

function TTransportGeometryTests.ExactRingCosineIntegral(AR, AR0, AD: Double): Double;
const
  N_PHI = 256;
var
  I: Integer;
  Phi, DPhi, Denom, D2, R2, R02, Sum: Double;
begin
  DPhi := 2.0 * Pi / N_PHI;
  D2 := AD * AD;
  R2 := AR * AR;
  R02 := AR0 * AR0;
  Sum := 0.0;
  for I := 0 to N_PHI - 1 do
  begin
    Phi := (I + 0.5) * DPhi;
    Denom := D2 + R2 + R02 - 2.0 * AR * AR0 * Cos(Phi);
    Sum := Sum + D2 / (Denom * Denom);
  end;
  Result := Sum * DPhi;
end;

function TTransportGeometryTests.ComputeNormalizedRmse(const AA, AB: TArray<Double>): Double;
var
  I: Integer;
  MaxRef, SumSq, Diff: Double;
begin
  Assert.AreEqual(Length(AA), Length(AB), 'Array length mismatch for NRMSE');
  MaxRef := 0.0;
  for I := 0 to High(AB) do
    if Abs(AB[I]) > MaxRef then
      MaxRef := Abs(AB[I]);
  if MaxRef <= 0.0 then
    Exit(0.0);

  SumSq := 0.0;
  for I := 0 to High(AA) do
  begin
    Diff := AA[I] - AB[I];
    SumSq := SumSq + Diff * Diff;
  end;
  Result := Sqrt(SumSq / Length(AA)) / MaxRef;
end;

function TTransportGeometryTests.FindSpeciesIndex(const ARes: TTransportResult;
  const AName: string; AKind: TSpeciesKind): Integer;
var
  I: Integer;
begin
  for I := 0 to High(ARes.SpeciesNames) do
    if SameText(ARes.SpeciesNames[I], AName) and (ARes.SpeciesKinds[I] = AKind) then
      Exit(I);
  Result := -1;
end;

procedure TTransportGeometryTests.TestV1VacuumRingCosineVsAnalyticalIntegral;
const
  RING_R0 = 32.0;
  RING_SIGMA = 0.5;
  DIST_D = 100.0;
  SUB_W = 60.0;
  GRID_N = 64;
  BIN_EDGES: array[0..5] of Double = (0.0, 8.0, 13.0, 18.0, 22.0, 25.0);
var
  Cfg: TTransportConfig;
  Res: TTransportResult;
  SiMat: TMaterialEntry;
  Ix, Iy, B, CellIdx: Integer;
  Dx, Xc, Yc, R, ExactI, McMean, ExactMean, RelErr, MaxRelErr: Double;
  BinMcSum, BinExactSum: array[0..4] of Double;
  BinCount: array[0..4] of Integer;
  Rates: TTargetEmissionRates;
  TotalRate, AtomVolAngMm2, ExactThick: Double;
begin
  SiMat := LoadMaterial('Si');

  Cfg := Default(TTransportConfig);
  Cfg.Geometry := MakeDefaultGeometry(SUB_W, SUB_W);
  Cfg.SourceMode := srmSequential;
  SetLength(Cfg.Sources, 1);
  Cfg.Sources[0] := MakeDefaultSource(SiMat, DIST_D, RING_R0, RING_SIGMA, 650.0, 1.0);
  Cfg.SubstrateMotion := smStatic;
  Cfg.PressureArPa := 0.0;
  Cfg.PressureO2Pa := 0.0;
  Cfg.PressureN2Pa := 0.0;
  Cfg.GasTempK := 300.0;
  Cfg.RarefactionAlpha := 0.0;
  Cfg.Potential := pmZBL;
  Cfg.ChiMinDeg := 1.0;
  Cfg.GridNx := GRID_N;
  Cfg.GridNy := GRID_N;
  Cfg.NumParticles := 4000000;
  Cfg.DepositionTimeSec := 10.0;
  Cfg.IncludeResputtering := False;
  Cfg.RecordBladePackets := False;
  Cfg.UseTimeSlicedBlade := False;
  Cfg.Seed := 10002;
  Cfg.NumThreads := 0;

  Res := RunTransportMC(Cfg);

  Assert.AreEqual(Int64(0), Res.TotalGasCollisions, 'Vacuum run must have zero gas collisions');
  Assert.AreEqual(GRID_N * GRID_N, Integer(Length(Res.ThicknessAngstrom)));

  Rates := ComputeTargetEmissionRates(SiMat, Cfg.Sources[0].BergState, 1.0, 0.0, -1.0);
  TotalRate := 0.0;
  for B := 0 to High(Rates.SputteredRatesPerS) do
    TotalRate := TotalRate + Rates.SputteredRatesPerS[B].FluxPerS;
  AtomVolAngMm2 := ((SiMat.MassAmu / SiMat.DensityGcm3) / 6.02214076e23) * 1.0e10;

  for B := 0 to 4 do
  begin
    BinMcSum[B] := 0.0;
    BinExactSum[B] := 0.0;
    BinCount[B] := 0;
  end;

  Dx := SUB_W / GRID_N;
  for Iy := 0 to GRID_N - 1 do
  begin
    Yc := -0.5 * SUB_W + (Iy + 0.5) * Dx;
    for Ix := 0 to GRID_N - 1 do
    begin
      Xc := -0.5 * SUB_W + (Ix + 0.5) * Dx;
      R := Sqrt(Xc * Xc + Yc * Yc);
      if R >= 25.0 then
        Continue;
      CellIdx := Iy * GRID_N + Ix;
      ExactI := ExactRingCosineIntegral(R, RING_R0, DIST_D);
      ExactThick := (TotalRate / (2.0 * Pi * Pi)) * ExactI * Cfg.DepositionTimeSec * AtomVolAngMm2;
      for B := 0 to 4 do
      begin
        if (R >= BIN_EDGES[B]) and (R < BIN_EDGES[B + 1]) then
        begin
          BinMcSum[B] := BinMcSum[B] + Res.ThicknessAngstrom[CellIdx];
          BinExactSum[B] := BinExactSum[B] + ExactThick;
          Inc(BinCount[B]);
          Break;
        end;
      end;
    end;
  end;

  MaxRelErr := 0.0;
  for B := 0 to 4 do
  begin
    Assert.IsTrue(BinCount[B] > 0);
    McMean := BinMcSum[B] / BinCount[B];
    ExactMean := BinExactSum[B] / BinCount[B];
    Assert.IsTrue(ExactMean > 0.0);
    RelErr := Abs(McMean - ExactMean) / ExactMean;
    if RelErr > MaxRelErr then
      MaxRelErr := RelErr;
  end;

  Assert.IsTrue(MaxRelErr < 0.01,
    Format('V1 ring-cosine max relative error %.4f%% exceeded 1.0%% across r in [0, 25] mm',
      [MaxRelErr * 100.0]));
end;

procedure TTransportGeometryTests.TestVacuumBallisticZeroPressure;
var
  Cfg: TTransportConfig;
  Res: TTransportResult;
  SiMat: TMaterialEntry;
  Pose: TSourcePose;
  Geom: TChamberGeometry;
  Hit: TGeometryHit;
  Traj: TBladeTrajectory;
  WorldPos, WorldDir: TVec3;
  I, S: Integer;
  CenterIdx: Integer;
  RaisedInterlock: Boolean;
begin
  Pose := Default(TSourcePose);
  Pose.Kind := pskMagnetron;
  Pose.CenterXMm := 10.0;
  Pose.CenterYMm := -5.0;
  Pose.LiftZMm := 100.0;
  Pose.TiltThetaRad := 0.0;
  Pose.TiltPhiRad := 0.0;
  Pose.TargetRadiusMm := 50.0;

  WorldDir := TransformLocalToWorldDir(Pose, TVec3.Create(0.0, 0.0, 1.0));
  Assert.AreEqual(0.0, WorldDir.X, 1.0e-12);
  Assert.AreEqual(0.0, WorldDir.Y, 1.0e-12);
  Assert.AreEqual(-1.0, WorldDir.Z, 1.0e-12);

  WorldPos := TransformLocalToWorldPos(Pose, TVec3.Create(3.0, 0.0, 0.0));
  Assert.AreEqual(13.0, WorldPos.X, 1.0e-12);
  Assert.AreEqual(-5.0, WorldPos.Y, 1.0e-12);
  Assert.AreEqual(100.0, WorldPos.Z, 1.0e-12);

  SetLength(Traj.TimesSec, 2);
  SetLength(Traj.BladePosXMm, 2);
  Traj.TimesSec[0] := 0.0;
  Traj.TimesSec[1] := 10.0;
  Traj.BladePosXMm[0] := -10.0;
  Traj.BladePosXMm[1] := 10.0;
  Assert.AreEqual(0.0, InterpolateBladePosX(Traj, 5.0), 1.0e-12);
  Assert.AreEqual(-10.0, InterpolateBladePosX(Traj, -1.0), 1.0e-12);
  Assert.AreEqual(10.0, InterpolateBladePosX(Traj, 20.0), 1.0e-12);

  Geom := MakeDefaultGeometry(60.0, 60.0);
  Geom.ShutterOpen := False;
  Geom.ShutterZMm := 50.0;
  Hit := TraceRayChamber(Geom, Pose, TVec3.Create(0.0, 0.0, 100.0),
    TVec3.Create(0.0, 0.0, -1.0), 0.0, False);
  Assert.AreEqual(ghShutter, Hit.Kind);
  Assert.AreEqual(50.0, Hit.DistanceMm, 1.0e-9);

  Geom.ShutterOpen := True;
  Geom.BladeEnabled := True;
  Geom.BladeGapZMm := 0.3;
  Hit := TraceRayChamber(Geom, Pose, TVec3.Create(-2.0, 0.0, 100.0),
    TVec3.Create(0.0, 0.0, -1.0), 0.0, True);
  Assert.AreEqual(ghBlade, Hit.Kind);

  Hit := TraceRayChamber(Geom, Pose, TVec3.Create(2.0, 0.0, 100.0),
    TVec3.Create(0.0, 0.0, -1.0), 0.0, True);
  Assert.AreEqual(ghBladePlaneOpen, Hit.Kind);
  Assert.AreEqual(99.7, Hit.DistanceMm, 1.0e-9);

  SiMat := LoadMaterial('Si');

  Cfg := Default(TTransportConfig);
  Cfg.Geometry := MakeDefaultGeometry(60.0, 60.0);
  Cfg.SourceMode := srmSequential;
  SetLength(Cfg.Sources, 1);
  Cfg.Sources[0] := MakeDefaultSource(SiMat, 100.0, 30.0, 5.0, 650.0, 1.0);
  Cfg.SubstrateMotion := smStatic;
  Cfg.PressureArPa := 0.0;
  Cfg.PressureO2Pa := 0.0;
  Cfg.PressureN2Pa := 0.0;
  Cfg.GasTempK := 300.0;
  Cfg.RarefactionAlpha := 1.0;
  Cfg.Potential := pmZBL;
  Cfg.ChiMinDeg := 1.0;
  Cfg.GridNx := 32;
  Cfg.GridNy := 32;
  Cfg.NumParticles := 200000;
  Cfg.DepositionTimeSec := 10.0;
  SetLength(Cfg.MdProbes, 1);
  Cfg.MdProbes[0].Name := 'center';
  Cfg.MdProbes[0].XMm := 0.0;
  Cfg.MdProbes[0].YMm := 0.0;
  Cfg.MdProbes[0].RadiusMm := 10.0;
  Cfg.Seed := 20002;
  Cfg.NumThreads := 0;

  Res := RunTransportMC(Cfg);

  Assert.AreEqual(Int64(0), Res.TotalGasCollisions);
  Assert.AreEqual(32, Integer(Length(Res.GasTempProfileK)));
  for I := 0 to High(Res.GasTempProfileK) do
    Assert.AreEqual(300.0, Res.GasTempProfileK[I], 1.0e-9);

  for I := 0 to High(Res.ThicknessAngstrom) do
  begin
    Assert.IsFalse(IsNan(Res.ThicknessAngstrom[I]) or IsInfinite(Res.ThicknessAngstrom[I]));
    Assert.IsFalse(IsNan(Res.MeanEnergyEv[I]) or IsInfinite(Res.MeanEnergyEv[I]));
    Assert.IsFalse(IsNan(Res.MeanPolarRad[I]) or IsInfinite(Res.MeanPolarRad[I]));
    Assert.IsFalse(IsNan(Res.DepEnergyPerAtomEv[I]) or IsInfinite(Res.DepEnergyPerAtomEv[I]));
    Assert.IsFalse(IsNan(Res.PeeningMomentumPStar[I]) or IsInfinite(Res.PeeningMomentumPStar[I]));
    Assert.IsFalse(IsNan(Res.SubstrateThetaO[I]) or IsInfinite(Res.SubstrateThetaO[I]));
    Assert.IsFalse(IsNan(Res.SubstrateThetaN[I]) or IsInfinite(Res.SubstrateThetaN[I]));
  end;

  for S := 0 to High(Res.FluxBySpecies) do
    for I := 0 to High(Res.FluxBySpecies[S]) do
      Assert.IsFalse(IsNan(Res.FluxBySpecies[S][I]) or IsInfinite(Res.FluxBySpecies[S][I]));

  CenterIdx := 16 * 32 + 16;
  Assert.IsTrue(Res.ThicknessAngstrom[CenterIdx] > 0.0, 'Vacuum center thickness must be positive');

  Assert.AreEqual(1, Integer(Length(Res.Probe3DEad)));
  Assert.AreEqual(64, Res.Probe3DEad[0].NumEnergyBins);
  Assert.AreEqual(32, Res.Probe3DEad[0].NumPolarBins);
  Assert.AreEqual(36, Res.Probe3DEad[0].NumAzimuthBins);
  Assert.IsTrue(Length(Res.Probe3DEad[0].Species) >= 1);
  Assert.AreEqual(64 * 32 * 36, Integer(Length(Res.Probe3DEad[0].Species[0].Counts3D)));
  Assert.IsTrue(Res.Probe3DEad[0].Species[0].FluxMm2S > 0.0);

  Cfg.Geometry.BladeEnabled := True;
  Cfg.SubstrateMotion := smRotate;
  RaisedInterlock := False;
  try
    RunTransportMC(Cfg);
  except
    on E: EArgumentException do
      RaisedInterlock := True;
  end;
  Assert.IsTrue(RaisedInterlock, 'BladeEnabled + smRotate must raise EArgumentException');
end;

procedure TTransportGeometryTests.TestV2MovingBladePenumbraFastVsExactAndTimeSliced;
const
  BLADE_GAP = 0.3;
  RING_R0 = 32.0;
  RING_SIGMA = 0.5;
  VAC_D = 40.0;
  VAC_WX = 10.0;
  VAC_WY = 60.0;
  VAC_NX = 20;
  GAS_D = 60.0;
  GAS_WX = 30.0;
  GAS_WY = 40.0;
  GAS_NX = 24;
  SUB_X = 8;
  SUB_Y = 8;
  N_PHI = 128;
var
  SiMat: TMaterialEntry;
  Cfg, CfgSliced: TTransportConfig;
  ResVac, ResGasFast, ResGasSliced: TTransportResult;
  StaticTraj, SweepTraj: TBladeTrajectory;
  FastVacMap, ExactVacMap, FastGasMap: TArray<Double>;
  Ix, Sx, Sy, Ip: Integer;
  Dx, Dy, Xc, Yc, Xs, Ys, Phi, DPhi, Xb, Denom, SumCell, MaxExact, MaxFast: Double;
  NrmseVac, NrmseGas: Double;
begin
  SiMat := LoadMaterial('Si');

  SetLength(StaticTraj.TimesSec, 2);
  SetLength(StaticTraj.BladePosXMm, 2);
  StaticTraj.TimesSec[0] := 0.0;
  StaticTraj.TimesSec[1] := 10.0;
  StaticTraj.BladePosXMm[0] := 0.0;
  StaticTraj.BladePosXMm[1] := 0.0;

  Cfg := Default(TTransportConfig);
  Cfg.Geometry := MakeDefaultGeometry(VAC_WX, VAC_WY);
  Cfg.Geometry.BladeEnabled := True;
  Cfg.Geometry.BladeGapZMm := BLADE_GAP;
  Cfg.Geometry.BladeEdgeXMm := 0.0;
  Cfg.SourceMode := srmSequential;
  SetLength(Cfg.Sources, 1);
  Cfg.Sources[0] := MakeDefaultSource(SiMat, VAC_D, RING_R0, RING_SIGMA, 650.0, 1.0);
  Cfg.SubstrateMotion := smStatic;
  Cfg.PressureArPa := 0.0;
  Cfg.PressureO2Pa := 0.0;
  Cfg.PressureN2Pa := 0.0;
  Cfg.GasTempK := 300.0;
  Cfg.RarefactionAlpha := 0.0;
  Cfg.Potential := pmZBL;
  Cfg.ChiMinDeg := 1.0;
  Cfg.GridNx := VAC_NX;
  Cfg.GridNy := 1;
  Cfg.NumParticles := 4000000;
  Cfg.DepositionTimeSec := 10.0;
  Cfg.RecordBladePackets := True;
  Cfg.UseTimeSlicedBlade := False;
  Cfg.Seed := 30001;
  Cfg.NumThreads := 0;

  ResVac := RunTransportMC(Cfg);
  Assert.IsTrue(Length(ResVac.BladePackets) > 10000, 'Expected recorded blade packets in vacuum');

  FastVacMap := EvaluateBladeTrajectoryFast(ResVac.BladePackets, StaticTraj,
    BLADE_GAP, VAC_NX, 1, VAC_WX, VAC_WY);

  SetLength(ExactVacMap, VAC_NX);
  Dx := VAC_WX / VAC_NX;
  Dy := VAC_WY / SUB_Y;
  DPhi := 2.0 * Pi / N_PHI;
  MaxExact := 0.0;
  MaxFast := 0.0;

  for Ix := 0 to VAC_NX - 1 do
  begin
    SumCell := 0.0;
    for Sx := 0 to SUB_X - 1 do
    begin
      Xc := -0.5 * VAC_WX + (Ix + (Sx + 0.5) / SUB_X) * Dx;
      for Sy := 0 to SUB_Y - 1 do
      begin
        Yc := -0.5 * VAC_WY + (Sy + 0.5) * Dy;
        for Ip := 0 to N_PHI - 1 do
        begin
          Phi := (Ip + 0.5) * DPhi;
          Xs := RING_R0 * Cos(Phi);
          Ys := RING_R0 * Sin(Phi);
          Xb := Xc + (BLADE_GAP / VAC_D) * (Xs - Xc);
          if Xb > 0.0 then
          begin
            Denom := Sqr(VAC_D) + Sqr(Xc - Xs) + Sqr(Yc - Ys);
            SumCell := SumCell + Sqr(VAC_D) / (Denom * Denom);
          end;
        end;
      end;
    end;
    ExactVacMap[Ix] := SumCell;
    if ExactVacMap[Ix] > MaxExact then
      MaxExact := ExactVacMap[Ix];
    if FastVacMap[Ix] > MaxFast then
      MaxFast := FastVacMap[Ix];
  end;

  Assert.IsTrue(MaxFast > 0.0);
  Assert.IsTrue(MaxExact > 0.0);
  for Ix := 0 to VAC_NX - 1 do
  begin
    ExactVacMap[Ix] := ExactVacMap[Ix] / MaxExact;
    FastVacMap[Ix] := FastVacMap[Ix] / MaxFast;
  end;

  Assert.IsTrue(FastVacMap[0] < 0.001, 'Deep shadow side behind blade must be zero');
  Assert.IsTrue(FastVacMap[VAC_NX - 1] > 0.5, 'Illuminated side must be positive');

  NrmseVac := ComputeNormalizedRmse(FastVacMap, ExactVacMap);
  Assert.IsTrue(NrmseVac < 0.015,
    Format('V2(a) vacuum penumbra NRMSE %.4f%% exceeded 1.5%%', [NrmseVac * 100.0]));

  SetLength(SweepTraj.TimesSec, 2);
  SetLength(SweepTraj.BladePosXMm, 2);
  SweepTraj.TimesSec[0] := 0.0;
  SweepTraj.TimesSec[1] := 10.0;
  SweepTraj.BladePosXMm[0] := -7.5;
  SweepTraj.BladePosXMm[1] := 7.5;

  Cfg := Default(TTransportConfig);
  Cfg.Geometry := MakeDefaultGeometry(GAS_WX, GAS_WY);
  Cfg.Geometry.BladeEnabled := True;
  Cfg.Geometry.BladeGapZMm := BLADE_GAP;
  Cfg.Geometry.BladeEdgeXMm := 0.0;
  Cfg.SourceMode := srmSequential;
  SetLength(Cfg.Sources, 1);
  Cfg.Sources[0] := MakeDefaultSource(SiMat, GAS_D, RING_R0, 4.0, 650.0, 1.0);
  Cfg.SubstrateMotion := smStatic;
  Cfg.PressureArPa := MTorrToPa(2.0);
  Cfg.PressureO2Pa := 0.0;
  Cfg.PressureN2Pa := 0.0;
  Cfg.GasTempK := 300.0;
  Cfg.RarefactionAlpha := 0.0;
  Cfg.Potential := pmZBL;
  Cfg.ChiMinDeg := 1.0;
  Cfg.GridNx := GAS_NX;
  Cfg.GridNy := 1;
  Cfg.NumParticles := 3000000;
  Cfg.DepositionTimeSec := 10.0;
  Cfg.RecordBladePackets := True;
  Cfg.UseTimeSlicedBlade := False;
  Cfg.Seed := 30002;
  Cfg.NumThreads := 0;

  ResGasFast := RunTransportMC(Cfg);
  Assert.IsTrue(ResGasFast.TotalGasCollisions > 0, '2 mTorr Ar run must undergo gas collisions');
  FastGasMap := EvaluateBladeTrajectoryFast(ResGasFast.BladePackets, SweepTraj,
    BLADE_GAP, GAS_NX, 1, GAS_WX, GAS_WY);

  CfgSliced := Cfg;
  CfgSliced.RecordBladePackets := False;
  CfgSliced.UseTimeSlicedBlade := True;
  CfgSliced.BladeTrajectory := SweepTraj;
  CfgSliced.Seed := 30003;

  ResGasSliced := RunTransportMC(CfgSliced);
  Assert.IsTrue(ResGasSliced.TotalGasCollisions > 0);

  NrmseGas := ComputeNormalizedRmse(FastGasMap, ResGasSliced.ThicknessAngstrom);
  Assert.IsTrue(NrmseGas < 0.015,
    Format('V2(b) 2 mTorr Ar moving-blade fast vs time-sliced NRMSE %.4f%% exceeded 1.5%%',
      [NrmseGas * 100.0]));
end;

procedure TTransportGeometryTests.TestReactiveSiO2ResputteringBladeFastVsTimeSliced;
const
  BLADE_GAP = 0.3;
  GAS_D = 80.0;
  GAS_WX = 30.0;
  GAS_WY = 40.0;
  GAS_NX = 16;
var
  SiMat: TMaterialEntry;
  CfgFast, CfgSliced, CfgNoResp, CfgMetal: TTransportConfig;
  ResFast, ResSliced, ResNoResp, ResMetal: TTransportResult;
  SweepTraj: TBladeTrajectory;
  FastMap, FastMetalMap: TArray<Double>;
  Ix: Integer;
  SumFast, SumSliced, SumNoResp, SumMetal, RelErr, Nrmse, OxRatio: Double;
begin
  SiMat := LoadMaterial('Si');

  SetLength(SweepTraj.TimesSec, 2);
  SetLength(SweepTraj.BladePosXMm, 2);
  SweepTraj.TimesSec[0] := 0.0;
  SweepTraj.TimesSec[1] := 10.0;
  SweepTraj.BladePosXMm[0] := -7.5;
  SweepTraj.BladePosXMm[1] := 7.5;

  CfgFast := Default(TTransportConfig);
  CfgFast.Geometry := MakeDefaultGeometry(GAS_WX, GAS_WY);
  CfgFast.Geometry.BladeEnabled := True;
  CfgFast.Geometry.BladeGapZMm := BLADE_GAP;
  CfgFast.Geometry.BladeEdgeXMm := -7.5;
  CfgFast.SourceMode := srmSequential;
  SetLength(CfgFast.Sources, 1);
  CfgFast.Sources[0] := MakeDefaultSource(SiMat, GAS_D, 30.0, 7.0, 650.0, 0.65);
  CfgFast.Sources[0].BergState.ThetaTargetO := 0.8;
  CfgFast.SubstrateMotion := smStatic;
  CfgFast.PressureArPa := MTorrToPa(2.0);
  CfgFast.PressureO2Pa := MTorrToPa(1.5);
  CfgFast.PressureN2Pa := 0.0;
  CfgFast.GasTempK := 300.0;
  CfgFast.RarefactionAlpha := 0.0;
  CfgFast.Potential := pmZBL;
  CfgFast.ChiMinDeg := 1.0;
  CfgFast.GridNx := GAS_NX;
  CfgFast.GridNy := 1;
  CfgFast.NumParticles := 2000000;
  CfgFast.DepositionTimeSec := 10.0;
  CfgFast.IncludeResputtering := True;
  CfgFast.RecordBladePackets := True;
  CfgFast.UseTimeSlicedBlade := False;
  CfgFast.Seed := 31001;
  CfgFast.NumThreads := 0;

  ResFast := RunTransportMC(CfgFast);
  Assert.IsTrue(Length(ResFast.BladePackets) > 5000, 'Expected recorded blade packets in reactive run');
  FastMap := EvaluateBladeTrajectoryFast(ResFast.BladePackets, SweepTraj,
    BLADE_GAP, GAS_NX, 1, GAS_WX, GAS_WY);

  CfgSliced := CfgFast;
  CfgSliced.RecordBladePackets := False;
  CfgSliced.UseTimeSlicedBlade := True;
  CfgSliced.BladeTrajectory := SweepTraj;
  CfgSliced.Seed := 31002;
  ResSliced := RunTransportMC(CfgSliced);

  CfgNoResp := CfgSliced;
  CfgNoResp.IncludeResputtering := False;
  CfgNoResp.Seed := 31002;
  ResNoResp := RunTransportMC(CfgNoResp);

  CfgMetal := CfgFast;
  CfgMetal.Sources[0].BergState.ThetaTargetO := 0.0;
  CfgMetal.PressureO2Pa := 0.0;
  CfgMetal.IncludeResputtering := False;
  CfgMetal.NumParticles := 400000;
  CfgMetal.Seed := 31003;
  ResMetal := RunTransportMC(CfgMetal);
  FastMetalMap := EvaluateBladeTrajectoryFast(ResMetal.BladePackets, SweepTraj,
    BLADE_GAP, GAS_NX, 1, GAS_WX, GAS_WY);

  SumFast := 0.0;
  SumSliced := 0.0;
  SumNoResp := 0.0;
  SumMetal := 0.0;
  for Ix := 0 to GAS_NX - 1 do
  begin
    SumFast := SumFast + FastMap[Ix];
    SumSliced := SumSliced + ResSliced.ThicknessAngstrom[Ix];
    SumNoResp := SumNoResp + ResNoResp.ThicknessAngstrom[Ix];
    SumMetal := SumMetal + FastMetalMap[Ix];
  end;

  Assert.IsTrue(SumSliced > 0.0, 'Time-sliced reactive thickness must be positive');
  Assert.IsTrue(SumSliced < SumNoResp * 0.995,
    'Resputtering must reduce reactive SiO2 ramp thickness');
  Assert.IsTrue(ResSliced.SubstrateThetaO[GAS_NX - 1] > 0.9,
    'Exposed Si + O2 region must be heavily oxidized');

  OxRatio := (FastMap[GAS_NX - 1] / Max(1.0e-9, ResFast.FluxBySpecies[FindSpeciesIndex(ResFast, 'Si', skTargetNeutral)][GAS_NX - 1])) /
    (FastMetalMap[GAS_NX - 1] / Max(1.0e-9, ResMetal.FluxBySpecies[FindSpeciesIndex(ResMetal, 'Si', skTargetNeutral)][GAS_NX - 1]));
  Assert.IsTrue(OxRatio > 1.8,
    Format('Reactive blade packet thickness-per-Si ratio %.3f failed to capture SiO2 molar volume expansion', [OxRatio]));

  RelErr := Abs(SumFast - SumSliced) / SumSliced;
  Nrmse := ComputeNormalizedRmse(FastMap, ResSliced.ThicknessAngstrom);
  Assert.IsTrue(RelErr < 0.03,
    Format('Reactive SiO2+resputtering blade fast vs time-sliced mean relative error %.4f%% exceeded 3.0%%',
      [RelErr * 100.0]));
  Assert.IsTrue(Nrmse < 0.03,
    Format('Reactive SiO2+resputtering blade fast vs time-sliced NRMSE %.4f%% exceeded 3.0%%',
      [Nrmse * 100.0]));
  Assert.IsTrue(SumMetal > 0.0);
end;

procedure TTransportGeometryTests.TestSubstrateRotateCosputterAndReactiveDensity;
var
  SiMat, TiMat, WMat: TMaterialEntry;
  Cfg, CfgRot, CfgSingle, CfgCosput, CfgMetal, CfgOx, CfgNoResp, CfgResp: TTransportConfig;
  ResStatic, ResRot, ResSingle, ResCosput, ResMetal, ResOx, ResNoResp, ResResp: TTransportResult;
  IdxR, IdxL, IdxU, IdxD, CenterIdx: Integer;
  ValR, ValL, ValU, ValD, MeanRing, MaxSpread: Double;
  PeakTempSingle, PeakTempCosput: Double;
  I, S, SiIdxMetal, SiIdxOx, TiIdx, SiIdx: Integer;
  ThickPerSiMetal, ThickPerSiOx, ExpansionRatio: Double;
begin
  SiMat := LoadMaterial('Si');
  TiMat := LoadMaterial('Ti');
  WMat := LoadMaterial('W');

  Cfg := Default(TTransportConfig);
  Cfg.Geometry := MakeDefaultGeometry(50.0, 50.0);
  Cfg.SourceMode := srmSequential;
  SetLength(Cfg.Sources, 1);
  Cfg.Sources[0] := MakeDefaultSource(SiMat, 80.0, 20.0, 4.0, 650.0, 1.0);
  Cfg.Sources[0].Pose.CenterXMm := 35.0;
  Cfg.SubstrateMotion := smStatic;
  Cfg.PressureArPa := 0.0;
  Cfg.GasTempK := 300.0;
  Cfg.GridNx := 32;
  Cfg.GridNy := 32;
  Cfg.NumParticles := 300000;
  Cfg.DepositionTimeSec := 10.0;
  Cfg.Seed := 40001;
  Cfg.NumThreads := 0;

  ResStatic := RunTransportMC(Cfg);
  IdxR := 16 * 32 + 25;
  IdxL := 16 * 32 + 6;
  Assert.IsTrue(ResStatic.ThicknessAngstrom[IdxR] > ResStatic.ThicknessAngstrom[IdxL] * 1.25,
    'Static off-center source must produce strong X asymmetry');

  CfgRot := Cfg;
  CfgRot.SubstrateMotion := smRotate;
  ResRot := RunTransportMC(CfgRot);
  IdxR := 16 * 32 + 25;
  IdxL := 16 * 32 + 6;
  IdxU := 25 * 32 + 16;
  IdxD := 6 * 32 + 16;
  ValR := ResRot.ThicknessAngstrom[IdxR];
  ValL := ResRot.ThicknessAngstrom[IdxL];
  ValU := ResRot.ThicknessAngstrom[IdxU];
  ValD := ResRot.ThicknessAngstrom[IdxD];
  MeanRing := 0.25 * (ValR + ValL + ValU + ValD);
  Assert.IsTrue(MeanRing > 0.0);
  MaxSpread := Max(Max(Abs(ValR - MeanRing), Abs(ValL - MeanRing)),
    Max(Abs(ValU - MeanRing), Abs(ValD - MeanRing))) / MeanRing;
  Assert.IsTrue(MaxSpread < 0.01,
    Format('smRotate azimuthal spread %.4f%% exceeded 1.0%%', [MaxSpread * 100.0]));

  CfgSingle := Default(TTransportConfig);
  CfgSingle.Geometry := MakeDefaultGeometry(60.0, 60.0);
  CfgSingle.SourceMode := srmCosputter;
  SetLength(CfgSingle.Sources, 1);
  CfgSingle.Sources[0] := MakeDefaultSource(TiMat, 100.0, 28.0, 5.0, 500.0, 2.0);
  CfgSingle.Sources[0].Pose.CenterXMm := -25.0;
  CfgSingle.SubstrateMotion := smStatic;
  CfgSingle.PressureArPa := MTorrToPa(5.0);
  CfgSingle.GasTempK := 300.0;
  CfgSingle.RarefactionAlpha := 1.0;
  CfgSingle.Potential := pmZBL;
  CfgSingle.ChiMinDeg := 1.0;
  CfgSingle.GridNx := 16;
  CfgSingle.GridNy := 16;
  CfgSingle.NumParticles := 100000;
  CfgSingle.DepositionTimeSec := 10.0;
  CfgSingle.Seed := 40002;

  ResSingle := RunTransportMC(CfgSingle);

  CfgCosput := CfgSingle;
  SetLength(CfgCosput.Sources, 2);
  CfgCosput.Sources[0] := CfgSingle.Sources[0];
  CfgCosput.Sources[1] := MakeDefaultSource(SiMat, 100.0, 28.0, 5.0, 650.0, 2.0);
  CfgCosput.Sources[1].Pose.CenterXMm := 25.0;

  ResCosput := RunTransportMC(CfgCosput);

  TiIdx := FindSpeciesIndex(ResCosput, 'Ti', skTargetNeutral);
  SiIdx := FindSpeciesIndex(ResCosput, 'Si', skTargetNeutral);
  Assert.IsTrue(TiIdx >= 0, 'Cosputter result must contain Ti species');
  Assert.IsTrue(SiIdx >= 0, 'Cosputter result must contain Si species');
  CenterIdx := 8 * 16 + 8;
  Assert.IsTrue(ResCosput.FluxBySpecies[TiIdx][CenterIdx] > 0.0);
  Assert.IsTrue(ResCosput.FluxBySpecies[SiIdx][CenterIdx] > 0.0);

  Assert.AreEqual(32, Integer(Length(ResCosput.GasTempProfileK)));
  PeakTempSingle := 0.0;
  for I := 0 to High(ResSingle.GasTempProfileK) do
    if ResSingle.GasTempProfileK[I] > PeakTempSingle then
      PeakTempSingle := ResSingle.GasTempProfileK[I];
  PeakTempCosput := 0.0;
  for I := 0 to High(ResCosput.GasTempProfileK) do
    if ResCosput.GasTempProfileK[I] > PeakTempCosput then
      PeakTempCosput := ResCosput.GasTempProfileK[I];
  Assert.IsTrue(PeakTempCosput > 305.0, 'Rossnagel heating must raise gas temperature above 300 K');
  Assert.IsTrue(PeakTempCosput > PeakTempSingle,
    'Two cosputtered sources must heat shared rarefaction field more than one source');

  CfgMetal := Default(TTransportConfig);
  CfgMetal.Geometry := MakeDefaultGeometry(60.0, 60.0);
  CfgMetal.SourceMode := srmSequential;
  SetLength(CfgMetal.Sources, 1);
  CfgMetal.Sources[0] := MakeDefaultSource(SiMat, 100.0, 28.0, 5.0, 650.0, 1.0);
  CfgMetal.SubstrateMotion := smStatic;
  CfgMetal.PressureArPa := MTorrToPa(2.0);
  CfgMetal.PressureO2Pa := 0.0;
  CfgMetal.PressureN2Pa := 0.0;
  CfgMetal.GasTempK := 300.0;
  CfgMetal.GridNx := 16;
  CfgMetal.GridNy := 16;
  CfgMetal.NumParticles := 150000;
  CfgMetal.DepositionTimeSec := 10.0;
  CfgMetal.Seed := 40003;

  ResMetal := RunTransportMC(CfgMetal);

  CfgOx := CfgMetal;
  CfgOx.PressureO2Pa := 2.0;
  ResOx := RunTransportMC(CfgOx);

  SiIdxMetal := FindSpeciesIndex(ResMetal, 'Si', skTargetNeutral);
  SiIdxOx := FindSpeciesIndex(ResOx, 'Si', skTargetNeutral);
  Assert.IsTrue((SiIdxMetal >= 0) and (SiIdxOx >= 0));
  Assert.IsTrue(ResMetal.SubstrateThetaO[CenterIdx] < 0.01);
  Assert.IsTrue(ResOx.SubstrateThetaO[CenterIdx] > 0.90,
    Format('Expected high substrate oxidation fraction, got %.3f', [ResOx.SubstrateThetaO[CenterIdx]]));

  ThickPerSiMetal := ResMetal.ThicknessAngstrom[CenterIdx] / ResMetal.FluxBySpecies[SiIdxMetal][CenterIdx];
  ThickPerSiOx := ResOx.ThicknessAngstrom[CenterIdx] / ResOx.FluxBySpecies[SiIdxOx][CenterIdx];
  ExpansionRatio := ThickPerSiOx / ThickPerSiMetal;
  Assert.IsTrue((ExpansionRatio > 2.05) and (ExpansionRatio < 2.35),
    Format('Si -> SiO2 thickness-per-Si expansion ratio %.3f outside [2.05, 2.35]', [ExpansionRatio]));

  CfgNoResp := Default(TTransportConfig);
  CfgNoResp.Geometry := MakeDefaultGeometry(60.0, 60.0);
  CfgNoResp.SourceMode := srmSequential;
  SetLength(CfgNoResp.Sources, 1);
  CfgNoResp.Sources[0] := MakeDefaultSource(WMat, 80.0, 25.0, 4.0, 600.0, 1.0);
  CfgNoResp.SubstrateMotion := smStatic;
  CfgNoResp.PressureArPa := MTorrToPa(1.0);
  CfgNoResp.GasTempK := 300.0;
  CfgNoResp.GridNx := 16;
  CfgNoResp.GridNy := 16;
  CfgNoResp.NumParticles := 150000;
  CfgNoResp.DepositionTimeSec := 10.0;
  CfgNoResp.IncludeResputtering := False;
  CfgNoResp.Seed := 40004;

  ResNoResp := RunTransportMC(CfgNoResp);

  CfgResp := CfgNoResp;
  CfgResp.IncludeResputtering := True;
  ResResp := RunTransportMC(CfgResp);

  Assert.IsTrue(ResResp.ThicknessAngstrom[CenterIdx] < ResNoResp.ThicknessAngstrom[CenterIdx] * 0.99,
    'IncludeResputtering=True must reduce ThicknessAngstrom under energetic bombardment');
  Assert.AreEqual(Length(ResNoResp.FluxBySpecies), Length(ResResp.FluxBySpecies));
  for S := 0 to High(ResNoResp.FluxBySpecies) do
    for I := 0 to High(ResNoResp.FluxBySpecies[S]) do
      Assert.AreEqual(ResNoResp.FluxBySpecies[S][I], ResResp.FluxBySpecies[S][I], 1.0e-12,
        'Incident FluxBySpecies must remain identical when IncludeResputtering is enabled');

  CfgOx.Sources[0].BergState.ThetaTargetO := 0.9;
  CfgOx.PressureArPa := MTorrToPa(4.0);
  CfgOx.PressureO2Pa := MTorrToPa(1.0);
  CfgOx.PressureN2Pa := MTorrToPa(0.5);
  CfgOx.NumParticles := 100000;
  ResOx := RunTransportMC(CfgOx);
  SiIdx := FindSpeciesIndex(ResOx, 'O-', skNegativeIon);
  TiIdx := FindSpeciesIndex(ResOx, 'O', skCxNeutral);
  Assert.IsTrue((SiIdx >= 0) and (TiIdx >= 0),
    'Multi-gas reactive run with poisoned oxide target must register O- and stripped O');
  Assert.IsTrue(ResOx.FluxBySpecies[TiIdx][CenterIdx] > 0.0,
    'O- negative ions must strip into neutral O (skCxNeutral) during multi-gas transport');
end;

procedure TTransportGeometryTests.TestOneMillionParticlesDeterminismAndTiming;
var
  SiMat: TMaterialEntry;
  Cfg, CfgVac: TTransportConfig;
  ResA, ResB, ResVac: TTransportResult;
  I: Integer;
begin
  SiMat := LoadMaterial('Si');

  Cfg := Default(TTransportConfig);
  Cfg.Geometry := MakeDefaultGeometry(60.0, 60.0);
  Cfg.SourceMode := srmSequential;
  SetLength(Cfg.Sources, 1);
  Cfg.Sources[0] := MakeDefaultSource(SiMat, 100.0, 32.0, 4.0, 650.0, 1.0);
  Cfg.SubstrateMotion := smStatic;
  Cfg.PressureArPa := MTorrToPa(2.0);
  Cfg.GasTempK := 300.0;
  Cfg.RarefactionAlpha := 0.0;
  Cfg.Potential := pmZBL;
  Cfg.ChiMinDeg := 1.0;
  Cfg.GridNx := 64;
  Cfg.GridNy := 64;
  Cfg.NumParticles := 1000000;
  Cfg.DepositionTimeSec := 10.0;
  Cfg.Seed := 55555;
  Cfg.NumThreads := 0;

  ResA := RunTransportMC(Cfg);
  ResB := RunTransportMC(Cfg);

  CfgVac := Cfg;
  CfgVac.PressureArPa := 0.0;
  ResVac := RunTransportMC(CfgVac);

  System.Writeln(Format('  [Benchmark] 10^6 particles @ vacuum (auto threads): %.1f ms',
    [ResVac.ElapsedMs]));
  System.Writeln(Format('  [Benchmark] 10^6 particles @ 2 mTorr Ar (auto threads): %.1f ms, %d collisions',
    [ResA.ElapsedMs, ResA.TotalGasCollisions]));

  Assert.AreEqual(ResA.TotalGasCollisions, ResB.TotalGasCollisions);
  Assert.IsTrue(ResA.ElapsedMs > 0.0);
  for I := 0 to High(ResA.ThicknessAngstrom) do
    Assert.AreEqual(ResA.ThicknessAngstrom[I], ResB.ThicknessAngstrom[I], 1.0e-12,
      'Same Seed and NumThreads must produce deterministic identical thickness map');
end;

procedure TTransportGeometryTests.TestWorkerFatalExceptionPropagation;
var
  BadMat: TMaterialEntry;
  Cfg: TTransportConfig;
  Raised: Boolean;
  CaughtMsg: string;
begin
  BadMat := LoadMaterial('Si');
  BadMat.MassAmu := 0.0;

  Cfg := Default(TTransportConfig);
  Cfg.Geometry := MakeDefaultGeometry(60.0, 60.0);
  Cfg.SourceMode := srmSequential;
  SetLength(Cfg.Sources, 1);
  Cfg.Sources[0] := MakeDefaultSource(BadMat, 100.0, 32.0, 4.0, 650.0, 1.0);
  Cfg.Sources[0].Pose.Kind := pskEvaporator;
  Cfg.SubstrateMotion := smStatic;
  Cfg.PressureArPa := 0.0;
  Cfg.GasTempK := 300.0;
  Cfg.GridNx := 16;
  Cfg.GridNy := 16;
  Cfg.NumParticles := 1000;
  Cfg.DepositionTimeSec := 10.0;
  Cfg.Seed := 77777;
  Cfg.NumThreads := 4;

  Raised := False;
  CaughtMsg := '';
  try
    RunTransportMC(Cfg);
  except
    on E: Exception do
    begin
      Raised := True;
      CaughtMsg := E.Message;
    end;
  end;

  Assert.IsTrue(Raised, 'Unhandled worker exception must propagate out of RunTransportMC');
  Assert.IsTrue(Pos('EArgumentOutOfRangeException', CaughtMsg) > 0,
    Format('Expected worker exception class in message, got: %s', [CaughtMsg]));
  Assert.IsTrue(Pos('Mass must be positive', CaughtMsg) > 0,
    Format('Expected worker exception detail in message, got: %s', [CaughtMsg]));
end;

procedure TTransportGeometryTests.TestDeriveStreamSeedAndRotateProbeSymmetry;
var
  SiMat: TMaterialEntry;
  Cfg: TTransportConfig;
  Res: TTransportResult;
  S1, S2: UInt64;
  F0, F1: Double;
begin
  {$Q+}
  S1 := DeriveStreamSeed(42, 3);
  S2 := DeriveStreamSeed(42, 4);
  {$Q-}
  Assert.AreNotEqual(S1, S2);

  SiMat := LoadMaterial('Si');
  Cfg := Default(TTransportConfig);
  Cfg.Geometry := MakeDefaultGeometry(80.0, 80.0);
  Cfg.SourceMode := srmSequential;
  SetLength(Cfg.Sources, 1);
  Cfg.Sources[0] := MakeDefaultSource(SiMat, 100.0, 30.0, 5.0, 600.0, 1.0);
  Cfg.Sources[0].Pose.CenterXMm := 35.0;
  Cfg.Sources[0].Pose.CenterYMm := 0.0;
  Cfg.SubstrateMotion := smRotate;
  Cfg.PressureArPa := 0.0;
  Cfg.GasTempK := 300.0;
  Cfg.GridNx := 16;
  Cfg.GridNy := 16;
  Cfg.NumParticles := 200000;
  Cfg.DepositionTimeSec := 10.0;
  Cfg.Seed := 12345;
  Cfg.NumThreads := 0;
  SetLength(Cfg.MdProbes, 2);
  Cfg.MdProbes[0] := Default(TMdProbeSpec);
  Cfg.MdProbes[0].Name := 'plus_x';
  Cfg.MdProbes[0].XMm := 20.0;
  Cfg.MdProbes[0].YMm := 0.0;
  Cfg.MdProbes[0].RadiusMm := 5.0;
  Cfg.MdProbes[1] := Default(TMdProbeSpec);
  Cfg.MdProbes[1].Name := 'minus_x';
  Cfg.MdProbes[1].XMm := -20.0;
  Cfg.MdProbes[1].YMm := 0.0;
  Cfg.MdProbes[1].RadiusMm := 5.0;

  Res := RunTransportMC(Cfg);
  Assert.AreEqual<Integer>(2, Length(Res.Probe3DEad));
  Assert.IsTrue(Length(Res.Probe3DEad[0].Species) >= 1);
  Assert.IsTrue(Length(Res.Probe3DEad[1].Species) >= 1);
  F0 := Res.Probe3DEad[0].Species[0].FluxMm2S;
  F1 := Res.Probe3DEad[1].Species[0].FluxMm2S;
  Assert.IsTrue(F0 > 0.0);
  Assert.IsTrue(F1 > 0.0);
  Assert.IsTrue(Abs(F0 - F1) / Max(F0, F1) < 0.25,
    Format('Rotated probe fluxes diverge: (20,0)=%.4e vs (-20,0)=%.4e', [F0, F1]));
end;

procedure TTransportGeometryTests.TestRotateAzimuthalAverageParabolicExactAndCenterStable;
const
  NX = 100;
  NY = 100;
  W = 25.0;
var
  Grid, Expected: TArray<Double>;
  Ix, Iy, I: Integer;
  HalfW, Dx, Xc, Yc, RelErr, MaxRelErr: Double;
  Rng: TXoshiro256;
  U1, U2, Z, SumBefore, SumAfter, MinVal, MaxVal, CenterVal: Double;
begin
  HalfW := 0.5 * W;
  Dx := W / NX;
  SetLength(Grid, NX * NY);
  SetLength(Expected, NX * NY);
  for Iy := 0 to NY - 1 do
  begin
    Yc := -HalfW + (Iy + 0.5) * Dx;
    for Ix := 0 to NX - 1 do
    begin
      Xc := -HalfW + (Ix + 0.5) * Dx;
      Expected[Iy * NX + Ix] := 100.0 - 0.15 * (Xc * Xc + Yc * Yc);
      Grid[Iy * NX + Ix] := Expected[Iy * NX + Ix];
    end;
  end;

  AzimuthallyAverageGrid(Grid, NX, NY, W, W);

  MaxRelErr := 0.0;
  for I := 0 to High(Grid) do
  begin
    RelErr := Abs(Grid[I] - Expected[I]) / Expected[I];
    if RelErr > MaxRelErr then
      MaxRelErr := RelErr;
  end;
  Assert.IsTrue(MaxRelErr < 1.0e-6,
    Format('Parabolic radial average max rel error %.3e exceeded 1e-6', [MaxRelErr]));

  Rng.Seed(424242);
  SumBefore := 0.0;
  for I := 0 to High(Grid) do
  begin
    U1 := Max(1.0e-12, Rng.NextDouble);
    U2 := Rng.NextDouble;
    Z := Sqrt(-2.0 * Ln(U1)) * Cos(2.0 * Pi * U2);
    Grid[I] := Max(0.0, 35.0 + 9.0 * Z);
    SumBefore := SumBefore + Grid[I];
  end;

  AzimuthallyAverageGrid(Grid, NX, NY, W, W);

  SumAfter := 0.0;
  MinVal := Grid[0];
  MaxVal := Grid[0];
  for I := 0 to High(Grid) do
  begin
    SumAfter := SumAfter + Grid[I];
    if Grid[I] < MinVal then MinVal := Grid[I];
    if Grid[I] > MaxVal then MaxVal := Grid[I];
  end;
  CenterVal := Grid[50 * NX + 50];
  Assert.IsTrue(Abs(CenterVal - 35.0) < 2.5,
    Format('Center value %.3f deviated too far from 35.0', [CenterVal]));
  Assert.IsTrue(MaxVal - MinVal < 4.0,
    Format('Radial spread %.3f exceeded 4.0', [MaxVal - MinVal]));
  Assert.IsTrue(Abs(SumAfter - SumBefore) / SumBefore < 1.0e-9,
    Format('Total flux not conserved: before=%.6e after=%.6e', [SumBefore, SumAfter]));
end;

procedure TTransportGeometryTests.TestAdaptiveStaticSmoothingAndSparseRotate;
var
  Grid, Expected, Snap: TArray<Double>;
  Nx, Ny, Ix, Iy, I, K, Hits: Integer;
  HalfW, Dx, Xc, Yc, RelErr, MaxRelErr: Double;
  Rng: TXoshiro256;
  SumBefore, SumAfter, MinVal, MaxVal, CenterVal, Lam, P, L: Double;
begin
  Nx := 100;
  Ny := 100;
  Lam := 0.3;
  Rng.Seed(771199);
  L := Exp(-Lam);
  SetLength(Grid, Nx * Ny);
  SumBefore := 0.0;
  for I := 0 to High(Grid) do
  begin
    Hits := 0;
    P := 1.0;
    repeat
      Inc(Hits);
      P := P * Rng.NextDouble;
    until P <= L;
    Dec(Hits);
    Grid[I] := (35.0 / Lam) * Hits;
    SumBefore := SumBefore + Grid[I];
  end;

  Snap := Copy(Grid);
  AzimuthallyAverageGrid(Snap, Nx, Ny, 25.0, 25.0, Lam * Nx * Ny);
  MinVal := Snap[0];
  MaxVal := Snap[0];
  for I := 0 to High(Snap) do
  begin
    if Snap[I] < MinVal then MinVal := Snap[I];
    if Snap[I] > MaxVal then MaxVal := Snap[I];
  end;
  CenterVal := Snap[50 * Nx + 50];
  Assert.IsTrue(Abs(CenterVal - 35.0) < 3.0,
    Format('Sparse rotate center %.3f deviated > 3.0 from 35.0', [CenterVal]));
  Assert.IsTrue(MaxVal - MinVal < 8.0,
    Format('Sparse rotate spread %.3f exceeded 8.0', [MaxVal - MinVal]));

  SmoothStaticGridAdaptive(Grid, Nx, Ny, Lam);
  SumAfter := 0.0;
  MinVal := Grid[0];
  MaxVal := Grid[0];
  for I := 0 to High(Grid) do
  begin
    SumAfter := SumAfter + Grid[I];
    if Grid[I] < MinVal then MinVal := Grid[I];
    if Grid[I] > MaxVal then MaxVal := Grid[I];
  end;
  Assert.IsTrue(MinVal > 10.0, Format('Sparse static min %.3f did not lift above 10.0', [MinVal]));
  Assert.IsTrue(MaxVal < 60.0, Format('Sparse static max %.3f exceeded 60.0', [MaxVal]));
  Assert.IsTrue(Abs(SumAfter - SumBefore) / SumBefore < 1.0e-9,
    Format('Sparse static flux not conserved: before=%.6e after=%.6e', [SumBefore, SumAfter]));

  Nx := 50;
  Ny := 50;
  HalfW := 12.5;
  Dx := 25.0 / Nx;
  SetLength(Grid, Nx * Ny);
  SetLength(Expected, Nx * Ny);
  for Iy := 0 to Ny - 1 do
  begin
    Yc := -HalfW + (Iy + 0.5) * Dx;
    for Ix := 0 to Nx - 1 do
    begin
      Xc := -HalfW + (Ix + 0.5) * Dx;
      Expected[Iy * Nx + Ix] := 100.0 + 0.8 * Xc - 0.5 * Yc;
      Grid[Iy * Nx + Ix] := Expected[Iy * Nx + Ix];
    end;
  end;

  SmoothStaticGridAdaptive(Grid, Nx, Ny, 10.0);
  MaxRelErr := 0.0;
  for I := 0 to High(Grid) do
  begin
    RelErr := Abs(Grid[I] - Expected[I]) / Expected[I];
    if RelErr > MaxRelErr then
      MaxRelErr := RelErr;
  end;
  Assert.IsTrue(MaxRelErr < 1.0e-6,
    Format('Bilinear ramp static smooth max rel err %.3e exceeded 1e-6', [MaxRelErr]));

  Snap := Copy(Expected);
  Snap[0] := 123.456;
  K := 0;
  SmoothStaticGridAdaptive(Snap, Nx, Ny, 80.0);
  Assert.AreEqual(123.456, Snap[K], 1.0e-12,
    'Static smoother must leave grids untouched at >= 80 hits/cell');

  Nx := 100;
  Ny := 100;
  SetLength(Grid, Nx * Ny);
  Lam := 7.5;
  L := Exp(-Lam);
  Rng.Seed(881122);
  for Iy := 0 to Ny - 1 do
    for Ix := 0 to Nx - 1 do
    begin
      Xc := -25.0 + (Ix + 0.5) * 0.5;
      Yc := -12.5 + (Iy + 0.5) * 0.25;
      Hits := 0;
      P := 1.0;
      repeat
        Inc(Hits);
        P := P * Rng.NextDouble;
      until P <= L;
      Dec(Hits);
      Grid[Iy * Nx + Ix] := ((142.0 - 0.015 * Xc * Xc - 0.01 * Yc * Yc) / Lam) * Hits;
    end;
  SmoothStaticGridAdaptive(Grid, Nx, Ny, Lam, 6000.0);
  MaxRelErr := 0.0;
  for Ix := 1 to Nx - 2 do
  begin
    RelErr := Abs(Grid[50 * Nx + Ix - 1] - 2.0 * Grid[50 * Nx + Ix] + Grid[50 * Nx + Ix + 1]);
    if RelErr > MaxRelErr then
      MaxRelErr := RelErr;
  end;
  Assert.IsTrue(MaxRelErr < 0.05,
    Format('Smoothed dome centerline has discontinuity/kink: max |d2u| = %.4f A', [MaxRelErr]));
end;

procedure TTransportGeometryTests.TestYamamura96YieldsRotateCornerProbeAndThreadDeterminism;
var
  YCu500, YSi100, YSi30, FluxCorner, FluxRef: Double;
  SiMat: TMaterialEntry;
  CfgRot, CfgRef, CfgT1, CfgT4: TTransportConfig;
  ResRot, ResRef, ResT1, ResT4: TTransportResult;
  I: Integer;
begin
  YCu500 := ComputeYamamuraResputterYield(18, 39.948, 29, 63.546, 3.49, 500.0, 0.0);
  Assert.IsTrue((YCu500 >= 1.7) and (YCu500 <= 2.6),
    Format('YT96 Ar->Cu@500eV yield %.3f outside [1.7, 2.6]', [YCu500]));
  YSi100 := ComputeYamamuraResputterYield(18, 39.948, 14, 28.085, 4.70, 100.0, 0.0);
  Assert.IsTrue((YSi100 >= 0.02) and (YSi100 <= 0.07),
    Format('YT96 Ar->Si@100eV yield %.4f outside [0.02, 0.07]', [YSi100]));
  YSi30 := ComputeYamamuraResputterYield(18, 39.948, 14, 28.085, 4.70, 30.0, 0.0);
  Assert.AreEqual(0.0, YSi30, 1.0e-12, 'Ar->Si@30eV is below YT96 Eth~32.5 eV');

  SiMat := LoadMaterial('Si');
  CfgRot := Default(TTransportConfig);
  CfgRot.Geometry := MakeDefaultGeometry(50.0, 50.0);
  CfgRot.SourceMode := srmSequential;
  SetLength(CfgRot.Sources, 1);
  CfgRot.Sources[0] := MakeDefaultSource(SiMat, 80.0, 20.0, 4.0, 650.0, 1.0);
  CfgRot.SubstrateMotion := smRotate;
  CfgRot.PressureArPa := 0.0;
  CfgRot.GasTempK := 300.0;
  CfgRot.GridNx := 16;
  CfgRot.GridNy := 16;
  CfgRot.NumParticles := 600000;
  CfgRot.DepositionTimeSec := 10.0;
  CfgRot.Seed := 77001;
  SetLength(CfgRot.MdProbes, 1);
  CfgRot.MdProbes[0].Name := 'corner';
  CfgRot.MdProbes[0].XMm := 20.0;
  CfgRot.MdProbes[0].YMm := 20.0;
  CfgRot.MdProbes[0].RadiusMm := 4.0;
  ResRot := RunTransportMC(CfgRot);

  CfgRef := CfgRot;
  CfgRef.Geometry := MakeDefaultGeometry(80.0, 80.0);
  CfgRef.SubstrateMotion := smStatic;
  CfgRef.MdProbes[0].XMm := Sqrt(20.0 * 20.0 + 20.0 * 20.0);
  CfgRef.MdProbes[0].YMm := 0.0;
  CfgRef.Seed := 77002;
  ResRef := RunTransportMC(CfgRef);

  FluxCorner := ResRot.Probe3DEad[0].Species[0].FluxMm2S;
  FluxRef := ResRef.Probe3DEad[0].Species[0].FluxMm2S;
  Assert.IsTrue(FluxRef > 0.0);
  Assert.IsTrue(Abs(FluxCorner - FluxRef) / FluxRef < 0.08,
    Format('Rotate corner probe flux %.4e deviated >8%% from reference radial flux %.4e',
      [FluxCorner, FluxRef]));

  CfgT1 := CfgRot;
  CfgT1.MdProbes := nil;
  CfgT1.PressureArPa := MTorrToPa(2.0);
  CfgT1.NumParticles := 20000;
  CfgT1.NumThreads := 1;
  CfgT4 := CfgT1;
  CfgT4.NumThreads := 4;
  ResT1 := RunTransportMC(CfgT1);
  ResT4 := RunTransportMC(CfgT4);
  Assert.AreEqual(ResT1.TotalGasCollisions, ResT4.TotalGasCollisions);
  for I := 0 to High(ResT1.ThicknessAngstrom) do
    Assert.AreEqual(ResT1.ThicknessAngstrom[I], ResT4.ThicknessAngstrom[I], 1.0e-12);
end;

procedure TTransportGeometryTests.TestTargetDiskRedepositionAbsorptionAndNoSelfHit;
var
  Geom: TChamberGeometry;
  Pose: TSourcePose;
  AllPoses: TArray<TSourcePose>;
  Hit: TGeometryHit;
begin
  Geom := MakeDefaultGeometry(50.0, 50.0);
  Geom.ChimneyEnabled := False;
  Geom.BladeEnabled := False;
  Geom.ShutterOpen := True;
  Pose := Default(TSourcePose);
  Pose.LiftZMm := 100.0;
  Pose.TargetRadiusMm := 50.8;
  SetLength(AllPoses, 1);
  AllPoses[0] := Pose;

  Hit := TraceRayChamberEx(Geom, Pose, AllPoses,
    TVec3.Create(0.0, 0.0, 50.0), TVec3.Create(0.0, 0.0, 1.0),
    -1.0e30, False, 0.0, 0.0, False);
  Assert.AreEqual(ghChamberWall, Hit.Kind);
  Assert.AreEqual(50.0, Hit.DistanceMm, 1.0e-6);

  Hit := TraceRayChamberEx(Geom, Pose, AllPoses,
    TVec3.Create(0.0, 0.0, 100.0), TVec3.Create(0.0, 0.0, -1.0),
    -1.0e30, False, 0.0, 0.0, False);
  Assert.AreEqual(ghSubstrate, Hit.Kind);
  Assert.AreEqual(100.0, Hit.DistanceMm, 1.0e-6);
end;

initialization
  TDUnitX.RegisterTestFixture(TTransportGeometryTests);

end.
