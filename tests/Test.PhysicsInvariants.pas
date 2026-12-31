unit Test.PhysicsInvariants;

interface

uses
  System.SysUtils, System.IOUtils, System.Math, System.Generics.Collections,
  DUnitX.TestFramework,
  PVDCalc.Types, PVDCalc.Materials, PVDCalc.BergReactive,
  PVDCalc.TargetBCA, PVDCalc.Geometry, PVDCalc.TransportMC,
  PVDCalc.SheathBipolar, PVDCalc.ProjectIO, PVDCalc.GuiWorker;

type
  [TestFixture]
  TPhysicsInvariantsTests = class
  private
    FLib: TMaterialLibrary;
    function LoadMaterial(const ASymbol: string): TMaterialEntry;
    function MakeOpenChamber(AWidthXMm, AWidthYMm: Double): TChamberGeometry;
    function MakeMagnetronSource(const AMat: TMaterialEntry; ACenterXMm,
      ALiftZMm, AR0Mm, ASigmaRMm, ADischargeV, AIonCurrentA: Double): TSourceConfig;
    function ExactRingCosineIntegralAtXY(AXMm, AYMm, ACenterXMm, AR0Mm,
      ADistMm: Double): Double;
    function ExactRotatedRingCosineIntegral(AR, ACenterXMm, AR0Mm,
      ADistMm: Double): Double;
    function MeanValue(const AArr: TArray<Double>): Double;
    function WeightedMeanEnergy(const ARes: TTransportResult): Double;
    function CenterRowNormalizedTv(const AMap: TArray<Double>; ANx, ANy: Integer): Double;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;

    [Test]
    procedure TestPointwiseAnalyticalProfileAtOriginAndOffAxisRotate;
    [Test]
    procedure TestSmallSpecimenConvergenceAndNoSparseArtifacts;
    [Test]
    procedure TestLiftDistancePressureThermalizationAndResputterMonotonicity;
    [Test]
    procedure TestSpatialSymmetriesAndStaticRotateFluxConservation;
    [Test]
    procedure TestAllShippedDemosPhysicalSanity;
    [Test]
    procedure TestStaticFilterModesMatchRotateOnAxisAndReduceOffAxisNoise;
  end;

implementation

const
  AVOGADRO = 6.02214076e23;

procedure TPhysicsInvariantsTests.Setup;
begin
  FLib := TMaterialLibrary.Create;
  FLib.LoadFromFile(ResolveDataFilePath('materials.json'));
end;

procedure TPhysicsInvariantsTests.TearDown;
begin
  FLib.Free;
  FLib := nil;
end;

function TPhysicsInvariantsTests.LoadMaterial(const ASymbol: string): TMaterialEntry;
begin
  if not FLib.FindBySymbol(ASymbol, Result) then
    raise Exception.CreateFmt('Material not found: %s', [ASymbol]);
end;

function TPhysicsInvariantsTests.MakeOpenChamber(AWidthXMm,
  AWidthYMm: Double): TChamberGeometry;
begin
  Result := Default(TChamberGeometry);
  Result.ChamberRadiusMm := 225.0;
  Result.ChamberHeightMm := 350.0;
  Result.WallAreaMm2 := 400000.0;
  Result.ChimneyEnabled := False;
  Result.ChimneyRadiusMm := 62.0;
  Result.ChimneyHeightMm := 50.0;
  Result.ShutterOpen := True;
  Result.ShutterZMm := 55.0;
  Result.SubstrateWidthXMm := AWidthXMm;
  Result.SubstrateWidthYMm := AWidthYMm;
  Result.HolderAreaMm2 := AWidthXMm * AWidthYMm;
  Result.BladeEnabled := False;
  Result.BladeGapZMm := 0.3;
  Result.BladeEdgeXMm := 0.0;
end;

function TPhysicsInvariantsTests.MakeMagnetronSource(const AMat: TMaterialEntry;
  ACenterXMm, ALiftZMm, AR0Mm, ASigmaRMm, ADischargeV,
  AIonCurrentA: Double): TSourceConfig;
begin
  Result := Default(TSourceConfig);
  Result.Pose.Kind := pskMagnetron;
  Result.Pose.CenterXMm := ACenterXMm;
  Result.Pose.CenterYMm := 0.0;
  Result.Pose.LiftZMm := ALiftZMm;
  Result.Pose.TiltThetaRad := 0.0;
  Result.Pose.TiltPhiRad := 0.0;
  Result.Pose.TargetRadiusMm := 50.8;
  Result.Material := AMat;
  Result.Racetrack := CreateGaussianRacetrack(50.8, AR0Mm, ASigmaRMm);
  Result.IonCurrentA := AIonCurrentA;
  Result.BergState := Default(TBergState);
  Result.BergState.DischargeVoltageV := ADischargeV;
  Result.BergState.EffectiveGammaSEE := AMat.GammaSEE;
  Result.BergState.EffectiveMetalYield := AMat.MetallicYieldAt500eV;
  Result.NegIonYieldOverride := -1.0;
end;

function TPhysicsInvariantsTests.ExactRingCosineIntegralAtXY(AXMm, AYMm,
  ACenterXMm, AR0Mm, ADistMm: Double): Double;
const
  N_PHI = 256;
var
  I: Integer;
  Phi, DPhi, D2, Sx, Sy, Denom, Sum: Double;
begin
  DPhi := 2.0 * Pi / N_PHI;
  D2 := ADistMm * ADistMm;
  Sum := 0.0;
  for I := 0 to N_PHI - 1 do
  begin
    Phi := (I + 0.5) * DPhi;
    Sx := ACenterXMm + AR0Mm * Cos(Phi);
    Sy := AR0Mm * Sin(Phi);
    Denom := D2 + Sqr(AXMm - Sx) + Sqr(AYMm - Sy);
    Sum := Sum + D2 / (Denom * Denom);
  end;
  Result := Sum * DPhi;
end;

function TPhysicsInvariantsTests.ExactRotatedRingCosineIntegral(AR, ACenterXMm,
  AR0Mm, ADistMm: Double): Double;
const
  N_PSI = 64;
var
  I: Integer;
  Psi, Sum: Double;
begin
  if AR <= 0.0 then
    Exit(ExactRingCosineIntegralAtXY(0.0, 0.0, ACenterXMm, AR0Mm, ADistMm));
  Sum := 0.0;
  for I := 0 to N_PSI - 1 do
  begin
    Psi := (2.0 * Pi * (I + 0.5)) / N_PSI;
    Sum := Sum + ExactRingCosineIntegralAtXY(
      AR * Cos(Psi), AR * Sin(Psi), ACenterXMm, AR0Mm, ADistMm);
  end;
  Result := Sum / N_PSI;
end;

function TPhysicsInvariantsTests.MeanValue(const AArr: TArray<Double>): Double;
var
  I: Integer;
  Sum: Double;
begin
  if Length(AArr) = 0 then
    Exit(0.0);
  Sum := 0.0;
  for I := 0 to High(AArr) do
    Sum := Sum + AArr[I];
  Result := Sum / Length(AArr);
end;

function TPhysicsInvariantsTests.WeightedMeanEnergy(const ARes: TTransportResult): Double;
var
  I, S, NumCells: Integer;
  CellFlux, TotalFlux, TotalE: Double;
begin
  NumCells := ARes.GridNx * ARes.GridNy;
  TotalFlux := 0.0;
  TotalE := 0.0;
  for I := 0 to NumCells - 1 do
  begin
    CellFlux := 0.0;
    for S := 0 to High(ARes.FluxBySpecies) do
      CellFlux := CellFlux + ARes.FluxBySpecies[S][I];
    TotalFlux := TotalFlux + CellFlux;
    TotalE := TotalE + CellFlux * ARes.MeanEnergyEv[I];
  end;
  if TotalFlux > 0.0 then
    Result := TotalE / TotalFlux
  else
    Result := 0.0;
end;

function TPhysicsInvariantsTests.CenterRowNormalizedTv(const AMap: TArray<Double>;
  ANx, ANy: Integer): Double;
var
  Iy, Ix: Integer;
  SumVal, MeanVal, Tv: Double;
begin
  Iy := ANy div 2;
  SumVal := 0.0;
  for Ix := 0 to ANx - 1 do
    SumVal := SumVal + AMap[Iy * ANx + Ix];
  MeanVal := SumVal / ANx;
  if MeanVal <= 0.0 then
    Exit(0.0);
  Tv := 0.0;
  for Ix := 0 to ANx - 2 do
    Tv := Tv + Abs(AMap[Iy * ANx + Ix + 1] - AMap[Iy * ANx + Ix]);
  Result := Tv / MeanVal;
end;

procedure TPhysicsInvariantsTests.TestPointwiseAnalyticalProfileAtOriginAndOffAxisRotate;
var
  SiMat: TMaterialEntry;
  Rates: TTargetEmissionRates;
  TotalRate, AtomVolAngMm2, Scale, Dx, Xc, Yc, R, ExactI, ExactH, RelErr: Double;
  MaxRelErr, CenterMaxErr, Tv: Double;
  Cfg: TTransportConfig;
  Res: TTransportResult;
  B, Ix, Iy, Idx: Integer;
begin
  SiMat := LoadMaterial('Si');
  Rates := ComputeTargetEmissionRates(SiMat, MakeMagnetronSource(SiMat, 0.0, 100.0, 30.0, 0.5, 650.0, 1.0).BergState, 1.0, 0.0, -1.0);
  TotalRate := 0.0;
  for B := 0 to High(Rates.SputteredRatesPerS) do
    TotalRate := TotalRate + Rates.SputteredRatesPerS[B].FluxPerS;
  AtomVolAngMm2 := ((SiMat.MassAmu / SiMat.DensityGcm3) / AVOGADRO) * 1.0e10;

  Cfg := Default(TTransportConfig);
  Cfg.Geometry := MakeOpenChamber(25.0, 25.0);
  Cfg.SourceMode := srmSequential;
  SetLength(Cfg.Sources, 1);
  Cfg.Sources[0] := MakeMagnetronSource(SiMat, 0.0, 100.0, 30.0, 0.5, 650.0, 1.0);
  Cfg.SubstrateMotion := smRotate;
  Cfg.PressureArPa := 0.0;
  Cfg.GasTempK := 300.0;
  Cfg.Potential := pmZBL;
  Cfg.ChiMinDeg := 1.0;
  Cfg.GridNx := 100;
  Cfg.GridNy := 100;
  Cfg.NumParticles := 4000000;
  Cfg.DepositionTimeSec := 10.0;
  Cfg.Seed := 61001;
  Cfg.NumThreads := 0;

  Res := RunTransportMC(Cfg);
  Scale := (TotalRate / (2.0 * Pi * Pi)) * Cfg.DepositionTimeSec * AtomVolAngMm2;
  Dx := 25.0 / 100.0;
  MaxRelErr := 0.0;
  CenterMaxErr := 0.0;
  for Iy := 0 to 99 do
  begin
    Yc := -12.5 + (Iy + 0.5) * Dx;
    for Ix := 0 to 99 do
    begin
      Xc := -12.5 + (Ix + 0.5) * Dx;
      R := Sqrt(Xc * Xc + Yc * Yc);
      ExactI := ExactRotatedRingCosineIntegral(R, 0.0, 30.0, 100.0);
      ExactH := Scale * ExactI;
      Idx := Iy * 100 + Ix;
      RelErr := Abs(Res.ThicknessAngstrom[Idx] - ExactH) / ExactH;
      if RelErr > MaxRelErr then
        MaxRelErr := RelErr;
      if (Ix >= 49) and (Ix <= 50) and (Iy >= 49) and (Iy <= 50) and (RelErr > CenterMaxErr) then
        CenterMaxErr := RelErr;
    end;
  end;
  Tv := CenterRowNormalizedTv(Res.ThicknessAngstrom, 100, 100);
  Assert.IsTrue(CenterMaxErr < 0.035,
    Format('On-axis rotate center pointwise err %.4f exceeded 3.5%%', [CenterMaxErr]));
  Assert.IsTrue(MaxRelErr < 0.045,
    Format('On-axis rotate max pointwise err %.4f exceeded 4.5%%', [MaxRelErr]));
  Assert.IsTrue(Tv < 0.12,
    Format('On-axis rotate center-row normalized TV %.4f exceeded 0.12', [Tv]));

  Cfg.Geometry := MakeOpenChamber(50.0, 50.0);
  Cfg.Sources[0] := MakeMagnetronSource(SiMat, 35.0, 80.0, 20.0, 0.5, 650.0, 1.0);
  Cfg.GridNx := 48;
  Cfg.GridNy := 48;
  Cfg.NumParticles := 1500000;
  Cfg.Seed := 61002;

  Res := RunTransportMC(Cfg);
  Dx := 50.0 / 48.0;
  MaxRelErr := 0.0;
  CenterMaxErr := 0.0;
  for Iy := 0 to 47 do
  begin
    Yc := -25.0 + (Iy + 0.5) * Dx;
    for Ix := 0 to 47 do
    begin
      Xc := -25.0 + (Ix + 0.5) * Dx;
      R := Sqrt(Xc * Xc + Yc * Yc);
      ExactI := ExactRotatedRingCosineIntegral(R, 35.0, 20.0, 80.0);
      ExactH := Scale * ExactI;
      Idx := Iy * 48 + Ix;
      RelErr := Abs(Res.ThicknessAngstrom[Idx] - ExactH) / ExactH;
      if RelErr > MaxRelErr then
        MaxRelErr := RelErr;
      if (Ix >= 23) and (Ix <= 24) and (Iy >= 23) and (Iy <= 24) and (RelErr > CenterMaxErr) then
        CenterMaxErr := RelErr;
    end;
  end;
  Assert.IsTrue(CenterMaxErr < 0.05,
    Format('Off-axis rotate center pointwise err %.4f exceeded 5.0%%', [CenterMaxErr]));
  Assert.IsTrue(MaxRelErr < 0.06,
    Format('Off-axis rotate max pointwise err %.4f exceeded 6.0%%', [MaxRelErr]));
end;

procedure TPhysicsInvariantsTests.TestSmallSpecimenConvergenceAndNoSparseArtifacts;
var
  BaseProj, Proj: TPvdProject;
  PipeStat, PipeRot, PipeRef: TPvdGuiPipelineResult;
  CenterVal, Tv: Double;
begin
  BaseProj := LoadProjectFromFile(TPath.Combine(ResolveDataDemosDir, '03_w_b4c_xray_mirror_sequential.pvdx'));
  BaseProj.MdProbes := nil;

  Proj := BaseProj;
  Proj.Simulation.GridNx := 100;
  Proj.Simulation.GridNy := 100;
  Proj.Simulation.NumParticles := 200000;
  Proj.Simulation.Seed := 62001;
  Proj.Substrate.Motion := smStatic;
  PipeStat := RunGuiForwardPipeline(Proj, '', False);

  Proj := BaseProj;
  Proj.Simulation.GridNx := 100;
  Proj.Simulation.GridNy := 100;
  Proj.Simulation.NumParticles := 200000;
  Proj.Simulation.Seed := 62001;
  Proj.Substrate.Motion := smRotate;
  PipeRot := RunGuiForwardPipeline(Proj, '', False);

  Proj := BaseProj;
  Proj.Simulation.GridNx := 40;
  Proj.Simulation.GridNy := 40;
  Proj.Simulation.NumParticles := 2000000;
  Proj.Simulation.Seed := 62002;
  Proj.Substrate.Motion := smRotate;
  PipeRef := RunGuiForwardPipeline(Proj, '', False);

  Assert.IsTrue(PipeStat.MinThicknessA > 0.0,
    Format('200k 100x100 static produced zero-thickness holes (min=%.4f)', [PipeStat.MinThicknessA]));
  Assert.IsTrue(PipeStat.MaxThicknessA < 2.2 * PipeStat.MeanThicknessA,
    Format('200k 100x100 static spike: max=%.2f mean=%.2f', [PipeStat.MaxThicknessA, PipeStat.MeanThicknessA]));
  Assert.IsTrue(Abs(PipeStat.MeanThicknessA - PipeRef.MeanThicknessA) / PipeRef.MeanThicknessA < 0.08,
    Format('200k 100x100 static mean %.2f drifted >8%% from ref %.2f', [PipeStat.MeanThicknessA, PipeRef.MeanThicknessA]));

  Assert.IsTrue(PipeRot.MinThicknessA > 0.0,
    Format('200k 100x100 rotate produced zero-thickness holes (min=%.4f)', [PipeRot.MinThicknessA]));
  Assert.IsTrue(PipeRot.MaxThicknessA / PipeRot.MinThicknessA < 1.35,
    Format('200k 100x100 rotate spread too wide: min=%.2f max=%.2f', [PipeRot.MinThicknessA, PipeRot.MaxThicknessA]));
  Assert.IsTrue(Abs(PipeRot.MeanThicknessA - PipeRef.MeanThicknessA) / PipeRef.MeanThicknessA < 0.08,
    Format('200k 100x100 rotate mean %.2f drifted >8%% from ref %.2f', [PipeRot.MeanThicknessA, PipeRef.MeanThicknessA]));

  CenterVal := PipeRot.Transport.ThicknessAngstrom[50 * 100 + 50];
  Assert.IsTrue(Abs(CenterVal - PipeRot.MeanThicknessA) / PipeRot.MeanThicknessA < 0.08,
    Format('200k 100x100 rotate center %.2f deviated >8%% from mean %.2f', [CenterVal, PipeRot.MeanThicknessA]));
  Tv := CenterRowNormalizedTv(PipeRot.Transport.ThicknessAngstrom, 100, 100);
  Assert.IsTrue(Tv < 0.15,
    Format('200k 100x100 rotate center-row TV %.4f exceeded 0.15', [Tv]));
end;

procedure TPhysicsInvariantsTests.TestLiftDistancePressureThermalizationAndResputterMonotonicity;
var
  SiMat, WMat: TMaterialEntry;
  Cfg: TTransportConfig;
  Res60, Res100, Res140, ResP0, ResP2, ResP8, ResNoResp, ResResp: TTransportResult;
  M60, M100, M140, MP0, MP2, MP8, E0, E2, E8: Double;
  Exact60, Exact140, Dx, Xc, Yc, R, RatioMc, RatioExact: Double;
  Ix, Iy, I: Integer;
begin
  SiMat := LoadMaterial('Si');
  WMat := LoadMaterial('W');

  Cfg := Default(TTransportConfig);
  Cfg.Geometry := MakeOpenChamber(50.0, 50.0);
  Cfg.SourceMode := srmSequential;
  SetLength(Cfg.Sources, 1);
  Cfg.SubstrateMotion := smRotate;
  Cfg.PressureArPa := 0.0;
  Cfg.GasTempK := 300.0;
  Cfg.RarefactionAlpha := 0.0;
  Cfg.Potential := pmZBL;
  Cfg.ChiMinDeg := 1.0;
  Cfg.GridNx := 24;
  Cfg.GridNy := 24;
  Cfg.NumParticles := 400000;
  Cfg.DepositionTimeSec := 10.0;
  Cfg.NumThreads := 0;

  Cfg.Sources[0] := MakeMagnetronSource(SiMat, 0.0, 60.0, 30.0, 0.5, 650.0, 1.0);
  Cfg.Seed := 63001;
  Res60 := RunTransportMC(Cfg);

  Cfg.Sources[0] := MakeMagnetronSource(SiMat, 0.0, 100.0, 30.0, 0.5, 650.0, 1.0);
  Cfg.Seed := 63002;
  Res100 := RunTransportMC(Cfg);

  Cfg.Sources[0] := MakeMagnetronSource(SiMat, 0.0, 140.0, 30.0, 0.5, 650.0, 1.0);
  Cfg.Seed := 63003;
  Res140 := RunTransportMC(Cfg);

  M60 := MeanValue(Res60.ThicknessAngstrom);
  M100 := MeanValue(Res100.ThicknessAngstrom);
  M140 := MeanValue(Res140.ThicknessAngstrom);
  Assert.IsTrue((M60 > M100) and (M100 > M140),
    Format('Lift attenuation violated: 60mm=%.2f 100mm=%.2f 140mm=%.2f', [M60, M100, M140]));

  Dx := 50.0 / 24.0;
  Exact60 := 0.0;
  Exact140 := 0.0;
  for Iy := 0 to 23 do
  begin
    Yc := -25.0 + (Iy + 0.5) * Dx;
    for Ix := 0 to 23 do
    begin
      Xc := -25.0 + (Ix + 0.5) * Dx;
      R := Sqrt(Xc * Xc + Yc * Yc);
      Exact60 := Exact60 + ExactRotatedRingCosineIntegral(R, 0.0, 30.0, 60.0);
      Exact140 := Exact140 + ExactRotatedRingCosineIntegral(R, 0.0, 30.0, 140.0);
    end;
  end;
  RatioMc := M60 / M140;
  RatioExact := Exact60 / Exact140;
  Assert.IsTrue(Abs(RatioMc - RatioExact) / RatioExact < 0.05,
    Format('Lift ratio 60/140 %.4f deviated >5%% from exact %.4f', [RatioMc, RatioExact]));

  Cfg.Sources[0] := MakeMagnetronSource(SiMat, 0.0, 100.0, 30.0, 7.0, 650.0, 1.0);
  Cfg.PressureArPa := 0.0;
  Cfg.Seed := 63010;
  ResP0 := RunTransportMC(Cfg);
  Cfg.PressureArPa := MTorrToPa(2.0);
  ResP2 := RunTransportMC(Cfg);
  Cfg.PressureArPa := MTorrToPa(8.0);
  ResP8 := RunTransportMC(Cfg);

  MP0 := MeanValue(ResP0.ThicknessAngstrom);
  MP2 := MeanValue(ResP2.ThicknessAngstrom);
  MP8 := MeanValue(ResP8.ThicknessAngstrom);
  E0 := WeightedMeanEnergy(ResP0);
  E2 := WeightedMeanEnergy(ResP2);
  E8 := WeightedMeanEnergy(ResP8);
  Assert.IsTrue((MP0 > MP2) and (MP2 > MP8),
    Format('Pressure rate attenuation violated: 0=%.2f 2=%.2f 8=%.2f', [MP0, MP2, MP8]));
  Assert.IsTrue((E0 > E2) and (E2 > E8) and (E8 > 0.025),
    Format('Pressure thermalization violated: E0=%.3f E2=%.3f E8=%.3f eV', [E0, E2, E8]));

  Cfg.Sources[0] := MakeMagnetronSource(WMat, 0.0, 100.0, 30.0, 7.0, 460.0, 0.5);
  Cfg.PressureArPa := MTorrToPa(1.5);
  Cfg.Seed := 63020;
  Cfg.IncludeResputtering := False;
  ResNoResp := RunTransportMC(Cfg);
  Cfg.IncludeResputtering := True;
  ResResp := RunTransportMC(Cfg);
  Assert.IsTrue(MeanValue(ResResp.ThicknessAngstrom) < MeanValue(ResNoResp.ThicknessAngstrom),
    'Resputtering must reduce mean net thickness for W at 1.5 mTorr Ar');
  for I := 0 to High(ResResp.ThicknessAngstrom) do
    Assert.IsTrue(ResResp.ThicknessAngstrom[I] <= ResNoResp.ThicknessAngstrom[I] + 1.0e-9,
      Format('Resputtering increased thickness at cell %d: %.6f > %.6f',
        [I, ResResp.ThicknessAngstrom[I], ResNoResp.ThicknessAngstrom[I]]));
end;

procedure TPhysicsInvariantsTests.TestSpatialSymmetriesAndStaticRotateFluxConservation;
var
  SiMat: TMaterialEntry;
  Cfg: TTransportConfig;
  Res, ResRot: TTransportResult;
  Ix, Iy, Bx, By, CountX, CountY, Third, I: Integer;
  SumXErr, SumYErr, LeftSum, RightSum, TopSum, BotSum, MidSum, SumStat, SumRot, A, B: Double;
  Blocks: array[0..99] of Double;
begin
  SiMat := LoadMaterial('Si');

  Cfg := Default(TTransportConfig);
  Cfg.Geometry := MakeOpenChamber(50.0, 50.0);
  Cfg.SourceMode := srmSequential;
  SetLength(Cfg.Sources, 1);
  Cfg.Sources[0] := MakeMagnetronSource(SiMat, 0.0, 100.0, 30.0, 7.0, 650.0, 1.0);
  Cfg.SubstrateMotion := smStatic;
  Cfg.PressureArPa := 0.0;
  Cfg.GasTempK := 300.0;
  Cfg.Potential := pmZBL;
  Cfg.ChiMinDeg := 1.0;
  Cfg.GridNx := 40;
  Cfg.GridNy := 40;
  Cfg.NumParticles := 2500000;
  Cfg.DepositionTimeSec := 10.0;
  Cfg.Seed := 64001;
  Cfg.NumThreads := 0;

  Res := RunTransportMC(Cfg);
  for I := 0 to 99 do
    Blocks[I] := 0.0;
  for Iy := 0 to 39 do
    for Ix := 0 to 39 do
    begin
      Bx := Ix div 4;
      By := Iy div 4;
      Blocks[By * 10 + Bx] := Blocks[By * 10 + Bx] + Res.ThicknessAngstrom[Iy * 40 + Ix];
    end;

  SumXErr := 0.0;
  SumYErr := 0.0;
  CountX := 0;
  CountY := 0;
  LeftSum := 0.0;
  RightSum := 0.0;
  for By := 0 to 9 do
    for Bx := 0 to 4 do
    begin
      A := Blocks[By * 10 + Bx];
      B := Blocks[By * 10 + (9 - Bx)];
      LeftSum := LeftSum + A;
      RightSum := RightSum + B;
      if (A + B) > 0.0 then
      begin
        SumXErr := SumXErr + Abs(A - B) / (0.5 * (A + B));
        Inc(CountX);
      end;
    end;
  TopSum := 0.0;
  BotSum := 0.0;
  for By := 0 to 4 do
    for Bx := 0 to 9 do
    begin
      A := Blocks[By * 10 + Bx];
      B := Blocks[(9 - By) * 10 + Bx];
      TopSum := TopSum + A;
      BotSum := BotSum + B;
      if (A + B) > 0.0 then
      begin
        SumYErr := SumYErr + Abs(A - B) / (0.5 * (A + B));
        Inc(CountY);
      end;
    end;
  Assert.IsTrue((SumXErr / CountX) < 0.045,
    Format('Centered static X-mirror mean diff %.4f exceeded 0.045', [SumXErr / CountX]));
  Assert.IsTrue((SumYErr / CountY) < 0.045,
    Format('Centered static Y-mirror mean diff %.4f exceeded 0.045', [SumYErr / CountY]));
  Assert.IsTrue(Abs(LeftSum - RightSum) / (0.5 * (LeftSum + RightSum)) < 0.015,
    Format('Centered static left/right flux imbalance: L=%.4f R=%.4f', [LeftSum, RightSum]));
  Assert.IsTrue(Abs(TopSum - BotSum) / (0.5 * (TopSum + BotSum)) < 0.015,
    Format('Centered static top/bottom flux imbalance: T=%.4f B=%.4f', [TopSum, BotSum]));

  Cfg.Geometry := MakeOpenChamber(60.0, 60.0);
  Cfg.Sources[0] := MakeMagnetronSource(SiMat, 30.0, 100.0, 20.0, 5.0, 650.0, 1.0);
  Cfg.NumParticles := 500000;
  Cfg.Seed := 64002;
  Res := RunTransportMC(Cfg);
  Third := 40 div 3;
  LeftSum := 0.0;
  MidSum := 0.0;
  RightSum := 0.0;
  for Iy := 0 to 39 do
    for Ix := 0 to 39 do
    begin
      A := Res.ThicknessAngstrom[Iy * 40 + Ix];
      if Ix < Third then
        LeftSum := LeftSum + A
      else if Ix >= 40 - Third then
        RightSum := RightSum + A
      else if (Ix >= Third) and (Ix < 2 * Third) then
        MidSum := MidSum + A;
    end;
  LeftSum := LeftSum / (40 * Third);
  MidSum := MidSum / (40 * Third);
  RightSum := RightSum / (40 * Third);
  Assert.IsTrue((LeftSum < MidSum) and (MidSum < RightSum),
    Format('Off-axis peak shift violated: L=%.2f M=%.2f R=%.2f', [LeftSum, MidSum, RightSum]));
  Assert.IsTrue(RightSum > LeftSum * 1.25,
    Format('Off-axis peak shift too weak: L=%.2f R=%.2f', [LeftSum, RightSum]));

  Cfg.Geometry := MakeOpenChamber(50.0, 50.0);
  Cfg.Sources[0] := MakeMagnetronSource(SiMat, 0.0, 100.0, 30.0, 7.0, 650.0, 1.0);
  Cfg.PressureArPa := MTorrToPa(2.0);
  Cfg.NumParticles := 500000;
  Cfg.Seed := 64003;
  Cfg.SubstrateMotion := smStatic;
  Res := RunTransportMC(Cfg);
  Cfg.SubstrateMotion := smRotate;
  ResRot := RunTransportMC(Cfg);
  SumStat := 0.0;
  SumRot := 0.0;
  for I := 0 to High(Res.ThicknessAngstrom) do
  begin
    SumStat := SumStat + Res.ThicknessAngstrom[I];
    SumRot := SumRot + ResRot.ThicknessAngstrom[I];
  end;
  Assert.IsTrue(Abs(SumRot - SumStat) / SumStat < 0.025,
    Format('Static vs rotate total flux mismatch: static=%.6e rotate=%.6e', [SumStat, SumRot]));
end;

procedure TPhysicsInvariantsTests.TestAllShippedDemosPhysicalSanity;
var
  DemoDir, DemoPath: string;
  Files: TArray<string>;
  Proj: TPvdProject;
  Pipe: TPvdGuiPipelineResult;
  Nx, Ny, NumCells, I, S, Ix, Iy, Third, LeftCnt, MidCnt, RightCnt, Cx, Cy, Off: Integer;
  CenterVal, V0, V1, V2, V3, MeanRing, MaxSpread, LeftMean, MidMean, RightMean: Double;
  HasReactiveCov: Boolean;
begin
  DemoDir := ResolveDataDemosDir;
  Files := TDirectory.GetFiles(DemoDir, '*.pvdx');
  TArray.Sort<string>(Files);
  Assert.AreEqual<Integer>(6, Length(Files), 'Expected 6 shipped demo projects in ' + DemoDir);

  for DemoPath in Files do
  begin
    Proj := LoadProjectFromFile(DemoPath);
    Pipe := RunGuiForwardPipeline(Proj, '', False);
    Nx := Pipe.Transport.GridNx;
    Ny := Pipe.Transport.GridNy;
    NumCells := Nx * Ny;

    Assert.AreEqual<Integer>(NumCells, Length(Pipe.Transport.ThicknessAngstrom),
      DemoPath + ': thickness map length mismatch');
    Assert.IsTrue(Pipe.MaxThicknessA > 1.0, DemoPath + ': MaxThicknessA must exceed 1 A');
    Assert.IsTrue(Pipe.MeanThicknessA > 0.5, DemoPath + ': MeanThicknessA must exceed 0.5 A');

    for I := 0 to NumCells - 1 do
    begin
      Assert.IsFalse(IsNan(Pipe.Transport.ThicknessAngstrom[I]) or
        IsInfinite(Pipe.Transport.ThicknessAngstrom[I]),
        DemoPath + ': non-finite thickness');
      Assert.IsFalse(IsNan(Pipe.Transport.MeanEnergyEv[I]) or
        IsInfinite(Pipe.Transport.MeanEnergyEv[I]),
        DemoPath + ': non-finite MeanEnergyEv');
      Assert.IsTrue((Pipe.Transport.MeanEnergyEv[I] >= 0.0) and
        (Pipe.Transport.MeanEnergyEv[I] <= 2000.0),
        Format('%s: MeanEnergyEv %.2f out of [0, 2000]', [DemoPath, Pipe.Transport.MeanEnergyEv[I]]));
      Assert.IsFalse(IsNan(Pipe.Transport.MeanPolarRad[I]) or
        IsInfinite(Pipe.Transport.MeanPolarRad[I]),
        DemoPath + ': non-finite MeanPolarRad');
      Assert.IsTrue((Pipe.Transport.MeanPolarRad[I] >= 0.0) and
        (Pipe.Transport.MeanPolarRad[I] <= 0.5 * Pi + 1.0e-6),
        Format('%s: MeanPolarRad %.4f out of [0, pi/2]', [DemoPath, Pipe.Transport.MeanPolarRad[I]]));
    end;

    if not Proj.Chamber.BladeEnabled then
    begin
      Assert.IsTrue(Pipe.MinThicknessA > 0.0,
        Format('%s: unexpected zero-thickness cell (min=%.4f)', [DemoPath, Pipe.MinThicknessA]));
      Assert.IsTrue(Pipe.MaxThicknessA < 3.0 * Pipe.MeanThicknessA,
        Format('%s: unphysical spike max=%.2f mean=%.2f', [DemoPath, Pipe.MaxThicknessA, Pipe.MeanThicknessA]));

      if Proj.Substrate.Motion = smRotate then
      begin
        Cx := Nx div 2;
        Cy := Ny div 2;
        CenterVal := Pipe.Transport.ThicknessAngstrom[Cy * Nx + Cx];
        Assert.IsTrue(Abs(CenterVal - Pipe.MeanThicknessA) / Pipe.MeanThicknessA < 0.25,
          Format('%s: rotate center %.2f deviated >25%% from mean %.2f', [DemoPath, CenterVal, Pipe.MeanThicknessA]));

        Off := Max(2, Min(Nx, Ny) div 4);
        V0 := Pipe.Transport.ThicknessAngstrom[Cy * Nx + (Cx + Off)];
        V1 := Pipe.Transport.ThicknessAngstrom[Cy * Nx + (Nx - 1 - (Cx + Off))];
        V2 := Pipe.Transport.ThicknessAngstrom[(Cy + Off) * Nx + Cx];
        V3 := Pipe.Transport.ThicknessAngstrom[(Ny - 1 - (Cy + Off)) * Nx + Cx];
        MeanRing := 0.25 * (V0 + V1 + V2 + V3);
        Assert.IsTrue(MeanRing > 0.0);
        MaxSpread := Max(Max(Abs(V0 - MeanRing), Abs(V1 - MeanRing)),
          Max(Abs(V2 - MeanRing), Abs(V3 - MeanRing))) / MeanRing;
        Assert.IsTrue(MaxSpread < 0.01,
          Format('%s: rotate azimuthal spread %.4f exceeded 1%%', [DemoPath, MaxSpread]));
      end;
    end
    else
    begin
      Third := Max(1, Nx div 3);
      LeftMean := 0.0;
      MidMean := 0.0;
      RightMean := 0.0;
      LeftCnt := 0;
      MidCnt := 0;
      RightCnt := 0;
      for Iy := 0 to Ny - 1 do
        for Ix := 0 to Nx - 1 do
        begin
          if Ix < Third then
          begin
            LeftMean := LeftMean + Pipe.Transport.ThicknessAngstrom[Iy * Nx + Ix];
            Inc(LeftCnt);
          end
          else if Ix >= Nx - Third then
          begin
            RightMean := RightMean + Pipe.Transport.ThicknessAngstrom[Iy * Nx + Ix];
            Inc(RightCnt);
          end
          else
          begin
            MidMean := MidMean + Pipe.Transport.ThicknessAngstrom[Iy * Nx + Ix];
            Inc(MidCnt);
          end;
        end;
      LeftMean := LeftMean / LeftCnt;
      MidMean := MidMean / MidCnt;
      RightMean := RightMean / RightCnt;
      if Proj.Simulation.UseTimeSlicedBlade then
        Assert.IsTrue((LeftMean < MidMean) and (MidMean < RightMean),
          Format('%s: blade ramp not monotonic: L=%.2f M=%.2f R=%.2f',
            [DemoPath, LeftMean, MidMean, RightMean]))
      else
        Assert.IsTrue((LeftMean < MidMean) and (LeftMean < RightMean),
          Format('%s: static blade shadow violated: L=%.2f M=%.2f R=%.2f',
            [DemoPath, LeftMean, MidMean, RightMean]));
    end;

    if Proj.Reactive.Enabled then
    begin
      HasReactiveCov := False;
      for S := 0 to High(Pipe.BergStates) do
        if (Pipe.BergStates[S].ThetaTargetO + Pipe.BergStates[S].ThetaTargetN) > 0.01 then
          HasReactiveCov := True;
      Assert.IsTrue(HasReactiveCov, DemoPath + ': reactive demo has zero target coverage');
      for I := 0 to NumCells - 1 do
      begin
        Assert.IsTrue((Pipe.Transport.SubstrateThetaO[I] >= 0.0) and
          (Pipe.Transport.SubstrateThetaO[I] <= 1.0),
          DemoPath + ': SubstrateThetaO out of [0, 1]');
        Assert.IsTrue((Pipe.Transport.SubstrateThetaN[I] >= 0.0) and
          (Pipe.Transport.SubstrateThetaN[I] <= 1.0),
          DemoPath + ': SubstrateThetaN out of [0, 1]');
      end;
    end;

    Assert.IsTrue(Pipe.PrimarySheath.EffectivePosIonFluxMm2S >= 0.0,
      DemoPath + ': negative EffectivePosIonFluxMm2S');
    Assert.IsFalse(IsNan(Pipe.PrimarySheath.EffectiveSurfV) or
      IsInfinite(Pipe.PrimarySheath.EffectiveSurfV),
      DemoPath + ': non-finite EffectiveSurfV');
    if Proj.Substrate.IsInsulating and (Proj.Substrate.BiasMode = bmFloating) and
       (Pipe.PrimarySheath.EffectivePosIonFluxMm2S > 0.0) then
      Assert.IsTrue(
        Abs(Pipe.PrimarySheath.ElectronFluxMm2S - Pipe.PrimarySheath.EffectivePosIonFluxMm2S) /
        Pipe.PrimarySheath.EffectivePosIonFluxMm2S < 1.0e-4,
        Format('%s: floating sheath current imbalance Je=%.4e Ji=%.4e',
          [DemoPath, Pipe.PrimarySheath.ElectronFluxMm2S, Pipe.PrimarySheath.EffectivePosIonFluxMm2S]));
  end;
end;

procedure TPhysicsInvariantsTests.TestStaticFilterModesMatchRotateOnAxisAndReduceOffAxisNoise;
var
  BaseProj, Proj: TPvdProject;
  PipeRot, PipeSym, PipeBoth, PipeStrong, PipeLight, PipeOff: TPvdGuiPipelineResult;
  SiMat: TMaterialEntry;
  Cfg: TTransportConfig;
  ResSym, ResBoth, ResLight: TTransportResult;
  I, Ix, Iy, Third: Integer;
  SpreadStrong, SpreadLight, SpreadOff, LeftMean, RightMean, SumBoth, SumLight: Double;
  TvBoth, TvLight: Double;

  function MapSpread(const AMap: TArray<Double>): Double;
  var
    K: Integer;
    Mn, Mx: Double;
  begin
    Mn := AMap[0];
    Mx := AMap[0];
    for K := 1 to High(AMap) do
    begin
      if AMap[K] < Mn then Mn := AMap[K];
      if AMap[K] > Mx then Mx := AMap[K];
    end;
    Result := Mx - Mn;
  end;
begin
  BaseProj := LoadProjectFromFile(TPath.Combine(ResolveDataDemosDir, '03_w_b4c_xray_mirror_sequential.pvdx'));
  BaseProj.MdProbes := nil;
  BaseProj.Simulation.GridNx := 40;
  BaseProj.Simulation.GridNy := 40;
  BaseProj.Simulation.NumParticles := 200000;
  BaseProj.Simulation.Seed := 65001;

  Proj := BaseProj;
  Proj.Substrate.Motion := smRotate;
  PipeRot := RunGuiForwardPipeline(Proj, '', False);

  Proj := BaseProj;
  Proj.Substrate.Motion := smStatic;
  Proj.Simulation.StaticFilterMode := sfmAxisymmetricAuto;
  PipeSym := RunGuiForwardPipeline(Proj, '', False);

  Proj := BaseProj;
  Proj.Substrate.Motion := smStatic;
  Proj.Simulation.StaticFilterMode := sfmBoth;
  PipeBoth := RunGuiForwardPipeline(Proj, '', False);

  Proj := BaseProj;
  Proj.Substrate.Motion := smStatic;
  Proj.Simulation.StaticFilterMode := sfmAdaptiveStrong;
  PipeStrong := RunGuiForwardPipeline(Proj, '', False);

  Proj := BaseProj;
  Proj.Substrate.Motion := smStatic;
  Proj.Simulation.StaticFilterMode := sfmAdaptiveLight;
  PipeLight := RunGuiForwardPipeline(Proj, '', False);

  Proj := BaseProj;
  Proj.Substrate.Motion := smStatic;
  Proj.Simulation.StaticFilterMode := sfmOff;
  PipeOff := RunGuiForwardPipeline(Proj, '', False);

  SumBoth := 0.0;
  for I := 0 to High(PipeRot.Transport.ThicknessAngstrom) do
  begin
    Assert.AreEqual(PipeSym.Transport.ThicknessAngstrom[I], PipeBoth.Transport.ThicknessAngstrom[I], 1.0e-12,
      Format('sfmBoth must match sfmAxisymmetricAuto on-axis at cell %d', [I]));
    SumBoth := SumBoth + Sqr(PipeRot.Transport.ThicknessAngstrom[I] - PipeSym.Transport.ThicknessAngstrom[I]);
  end;
  Assert.IsTrue(Abs(PipeRot.MeanThicknessA - PipeSym.MeanThicknessA) / PipeRot.MeanThicknessA < 0.03,
    Format('sfmAxisymmetricAuto mean %.4f drifted >3%% from smRotate %.4f',
      [PipeSym.MeanThicknessA, PipeRot.MeanThicknessA]));
  Assert.IsTrue(Sqrt(SumBoth / Length(PipeRot.Transport.ThicknessAngstrom)) / PipeRot.MeanThicknessA < 0.06,
    'sfmAxisymmetricAuto RMS map difference vs smRotate exceeded 6%');

  SpreadStrong := MapSpread(PipeStrong.Transport.ThicknessAngstrom);
  SpreadLight := MapSpread(PipeLight.Transport.ThicknessAngstrom);
  SpreadOff := MapSpread(PipeOff.Transport.ThicknessAngstrom);
  Assert.IsTrue(SpreadStrong < SpreadLight,
    Format('sfmAdaptiveStrong spread %.3f must be below sfmAdaptiveLight %.3f', [SpreadStrong, SpreadLight]));
  Assert.IsTrue(SpreadLight < SpreadOff,
    Format('sfmAdaptiveLight spread %.3f must be below sfmOff %.3f', [SpreadLight, SpreadOff]));

  Assert.IsTrue(Abs(PipeStrong.MeanThicknessA - PipeSym.MeanThicknessA) / PipeSym.MeanThicknessA < 1.0e-6,
    Format('sfmAdaptiveStrong mean %.6f drifted from sfmAxisymmetricAuto %.6f', [PipeStrong.MeanThicknessA, PipeSym.MeanThicknessA]));
  Assert.IsTrue(Abs(PipeLight.MeanThicknessA - PipeSym.MeanThicknessA) / PipeSym.MeanThicknessA < 1.0e-6,
    Format('sfmAdaptiveLight mean %.6f drifted from sfmAxisymmetricAuto %.6f', [PipeLight.MeanThicknessA, PipeSym.MeanThicknessA]));
  Assert.IsTrue(Abs(PipeOff.MeanThicknessA - PipeRot.MeanThicknessA) / PipeRot.MeanThicknessA < 0.05,
    Format('sfmOff mean %.4f drifted >5%% from rotate %.4f', [PipeOff.MeanThicknessA, PipeRot.MeanThicknessA]));

  SiMat := LoadMaterial('Si');
  Cfg := Default(TTransportConfig);
  Cfg.Geometry := MakeOpenChamber(50.0, 50.0);
  Cfg.SourceMode := srmSequential;
  SetLength(Cfg.Sources, 1);
  Cfg.Sources[0] := MakeMagnetronSource(SiMat, 25.0, 100.0, 20.0, 5.0, 650.0, 1.0);
  Cfg.SubstrateMotion := smStatic;
  Cfg.PressureArPa := 0.0;
  Cfg.GasTempK := 300.0;
  Cfg.Potential := pmZBL;
  Cfg.ChiMinDeg := 1.0;
  Cfg.GridNx := 40;
  Cfg.GridNy := 40;
  Cfg.NumParticles := 200000;
  Cfg.DepositionTimeSec := 10.0;
  Cfg.Seed := 65002;
  Cfg.NumThreads := 0;

  Cfg.StaticFilterMode := sfmAxisymmetricAuto;
  ResSym := RunTransportMC(Cfg);
  Cfg.StaticFilterMode := sfmBoth;
  ResBoth := RunTransportMC(Cfg);
  Cfg.StaticFilterMode := sfmAdaptiveLight;
  ResLight := RunTransportMC(Cfg);

  Third := 40 div 3;
  LeftMean := 0.0;
  RightMean := 0.0;
  for Iy := 0 to 39 do
    for Ix := 0 to 39 do
    begin
      if Ix < Third then
        LeftMean := LeftMean + ResSym.ThicknessAngstrom[Iy * 40 + Ix]
      else if Ix >= 40 - Third then
        RightMean := RightMean + ResSym.ThicknessAngstrom[Iy * 40 + Ix];
    end;
  Assert.IsTrue(RightMean > LeftMean * 1.20,
    Format('Off-axis sfmAxisymmetricAuto must keep asymmetry: L=%.2f R=%.2f', [LeftMean, RightMean]));

  LeftMean := 0.0;
  RightMean := 0.0;
  SumBoth := 0.0;
  SumLight := 0.0;
  for Iy := 0 to 39 do
    for Ix := 0 to 39 do
    begin
      if Ix < Third then
        LeftMean := LeftMean + ResBoth.ThicknessAngstrom[Iy * 40 + Ix]
      else if Ix >= 40 - Third then
        RightMean := RightMean + ResBoth.ThicknessAngstrom[Iy * 40 + Ix];
      SumBoth := SumBoth + ResBoth.ThicknessAngstrom[Iy * 40 + Ix];
      SumLight := SumLight + ResLight.ThicknessAngstrom[Iy * 40 + Ix];
    end;
  Assert.IsTrue(RightMean > LeftMean * 1.20,
    Format('Off-axis sfmBoth must keep asymmetry: L=%.2f R=%.2f', [LeftMean, RightMean]));
  TvBoth := CenterRowNormalizedTv(ResBoth.ThicknessAngstrom, 40, 40);
  TvLight := CenterRowNormalizedTv(ResLight.ThicknessAngstrom, 40, 40);
  Assert.IsTrue(TvBoth < TvLight,
    Format('Off-axis sfmBoth TV %.4f must be lower than sfmAdaptiveLight %.4f', [TvBoth, TvLight]));
  Assert.IsTrue(Abs(SumBoth - SumLight) / SumLight < 1.0e-6,
    Format('Off-axis sfmBoth total flux mismatch: both=%.6e light=%.6e', [SumBoth, SumLight]));
end;

initialization
  TDUnitX.RegisterTestFixture(TPhysicsInvariantsTests);

end.
