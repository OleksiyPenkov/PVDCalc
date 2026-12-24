unit Test.GpuTransport;

interface

uses
  System.SysUtils, System.Math,
  Winapi.Windows, Winapi.DXGI,
  DUnitX.TestFramework,
  PVDCalc.Types,
  PVDCalc.Materials,
  PVDCalc.BergReactive,
  PVDCalc.TargetBCA,
  PVDCalc.Geometry,
  PVDCalc.TransportMC,
  PVDCalc.GpuTransport;

type
  [TestFixture]
  TGpuTransportTests = class
  private
    FLib: TMaterialLibrary;
    function LoadMaterial(const ASymbol: string): TMaterialEntry;
    function HasHardwareDx11Adapter: Boolean;
    function MakeGeometry(AWidthXMm, AWidthYMm: Double): TChamberGeometry;
    function MakeSource(const AMat: TMaterialEntry; ALiftZMm, AR0Mm,
      ASigmaRMm, ADischargeV, AIonCurrentA: Double): TSourceConfig;
    function ComputeNormalizedRmse(const AA, AB: TArray<Double>): Double;
    function ComputeRadialProfileRmseAndEnergyDiff(const AGpu, ACpu: TTransportResult;
      AWidthXMm, AWidthYMm: Double; out AEnergyRelDiff: Double): Double;
    function FindSpeciesIndex(const ARes: TTransportResult;
      const AName: string; AKind: TSpeciesKind): Integer;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;

    [Test]
    procedure TestGpuAvailabilityAndCpuSelfCheckAgreement;
    [Test]
    procedure TestGpuSelfCheckFallbackAndInjectedFault;
    [Test]
    procedure TestGpuMatchesVacuumBallisticAndBladePackets;
    [Test]
    procedure TestGpuReactiveCosputterRotateAndResputtering;
    [Test]
    procedure TestGpuSeedIndependenceAndSubstrateHitStats;
    [Test]
    procedure TestGpuMdProbes3DEadParityWithCpu;
    [Test]
    procedure TestSi3N4CompoundTargetParityWithReactiveAndGpu;
  end;

implementation

procedure TGpuTransportTests.Setup;
begin
  TGpuTransportEvaluator.FailSelfChecks := 0;
  TGpuTransportEvaluator.FailAfter := 0;
  FLib := TMaterialLibrary.Create;
  FLib.LoadFromFile(ResolveDataFilePath('materials.json'));
end;

procedure TGpuTransportTests.TearDown;
begin
  TGpuTransportEvaluator.FailSelfChecks := 0;
  TGpuTransportEvaluator.FailAfter := 0;
  TGpuTransportEvaluator.ResetShaders;
  FLib.Free;
  FLib := nil;
end;

function TGpuTransportTests.LoadMaterial(const ASymbol: string): TMaterialEntry;
begin
  if not FLib.FindBySymbol(ASymbol, Result) then
    raise Exception.CreateFmt('Material not found: %s', [ASymbol]);
end;

function TGpuTransportTests.HasHardwareDx11Adapter: Boolean;
const
  SOFTWARE_ADAPTER = 2;
var
  Factory: IDXGIFactory1;
  Adapter: IDXGIAdapter1;
  Desc: TDXGIAdapterDesc1;
  I: UINT;
begin
  Result := False;
  if Failed(CreateDXGIFactory1(IDXGIFactory1, Factory)) or (Factory = nil) then
    Exit;
  I := 0;
  while Factory.EnumAdapters1(I, Adapter) = S_OK do
  begin
    if Succeeded(Adapter.GetDesc1(Desc)) and ((Desc.Flags and SOFTWARE_ADAPTER) = 0) then
      Exit(True);
    Inc(I);
  end;
end;

function TGpuTransportTests.MakeGeometry(AWidthXMm, AWidthYMm: Double): TChamberGeometry;
begin
  Result := Default(TChamberGeometry);
  Result.ChamberRadiusMm := 225.0;
  Result.ChamberHeightMm := 350.0;
  Result.WallAreaMm2 := 400000.0;
  Result.ChimneyEnabled := True;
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

function TGpuTransportTests.MakeSource(const AMat: TMaterialEntry;
  ALiftZMm, AR0Mm, ASigmaRMm, ADischargeV, AIonCurrentA: Double): TSourceConfig;
begin
  Result := Default(TSourceConfig);
  Result.Pose.Kind := pskMagnetron;
  Result.Pose.CenterXMm := 0.0;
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
  Result.BergState.EffectiveMetalYield := AMat.MetallicYieldAt500eV;
  Result.NegIonYieldOverride := -1.0;
end;

function TGpuTransportTests.ComputeNormalizedRmse(const AA, AB: TArray<Double>): Double;
var
  I: Integer;
  MaxRef, SumSq, Diff: Double;
begin
  Assert.AreEqual(Length(AA), Length(AB));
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

function TGpuTransportTests.ComputeRadialProfileRmseAndEnergyDiff(
  const AGpu, ACpu: TTransportResult; AWidthXMm, AWidthYMm: Double;
  out AEnergyRelDiff: Double): Double;
const
  NUM_RINGS = 8;
var
  Ix, Iy, B, S, CellIdx, ValidRings: Integer;
  Dx, Dy, Xc, Yc, R2, RMax2, FracR2: Double;
  RingSumGpu, RingSumCpu: array[0..NUM_RINGS - 1] of Double;
  RingCount: array[0..NUM_RINGS - 1] of Integer;
  ProfGpu, ProfCpu: TArray<Double>;
  FluxCellGpu, FluxCellCpu, SumEGpu, SumECpu, SumFGpu, SumFCpu, MeanEGpu, MeanECpu: Double;
begin
  Assert.AreEqual(ACpu.GridNx, AGpu.GridNx);
  Assert.AreEqual(ACpu.GridNy, AGpu.GridNy);
  Assert.AreEqual(Length(ACpu.ThicknessAngstrom), Length(AGpu.ThicknessAngstrom));

  for B := 0 to NUM_RINGS - 1 do
  begin
    RingSumGpu[B] := 0.0;
    RingSumCpu[B] := 0.0;
    RingCount[B] := 0;
  end;

  Dx := AWidthXMm / ACpu.GridNx;
  Dy := AWidthYMm / ACpu.GridNy;
  RMax2 := Sqr(0.5 * Min(AWidthXMm, AWidthYMm));

  SumEGpu := 0.0;
  SumECpu := 0.0;
  SumFGpu := 0.0;
  SumFCpu := 0.0;

  for Iy := 0 to ACpu.GridNy - 1 do
  begin
    Yc := -0.5 * AWidthYMm + (Iy + 0.5) * Dy;
    for Ix := 0 to ACpu.GridNx - 1 do
    begin
      Xc := -0.5 * AWidthXMm + (Ix + 0.5) * Dx;
      CellIdx := Iy * ACpu.GridNx + Ix;
      R2 := Xc * Xc + Yc * Yc;
      if R2 < RMax2 then
      begin
        FracR2 := R2 / RMax2;
        B := EnsureRange(Floor(FracR2 * NUM_RINGS), 0, NUM_RINGS - 1);
        RingSumGpu[B] := RingSumGpu[B] + AGpu.ThicknessAngstrom[CellIdx];
        RingSumCpu[B] := RingSumCpu[B] + ACpu.ThicknessAngstrom[CellIdx];
        Inc(RingCount[B]);
      end;

      FluxCellGpu := 0.0;
      for S := 0 to High(AGpu.FluxBySpecies) do
        FluxCellGpu := FluxCellGpu + AGpu.FluxBySpecies[S][CellIdx];
      SumFGpu := SumFGpu + FluxCellGpu;
      SumEGpu := SumEGpu + FluxCellGpu * AGpu.MeanEnergyEv[CellIdx];

      FluxCellCpu := 0.0;
      for S := 0 to High(ACpu.FluxBySpecies) do
        FluxCellCpu := FluxCellCpu + ACpu.FluxBySpecies[S][CellIdx];
      SumFCpu := SumFCpu + FluxCellCpu;
      SumECpu := SumECpu + FluxCellCpu * ACpu.MeanEnergyEv[CellIdx];
    end;
  end;

  SetLength(ProfGpu, NUM_RINGS);
  SetLength(ProfCpu, NUM_RINGS);
  ValidRings := 0;
  for B := 0 to NUM_RINGS - 1 do
  begin
    if RingCount[B] > 0 then
    begin
      ProfGpu[ValidRings] := RingSumGpu[B] / RingCount[B];
      ProfCpu[ValidRings] := RingSumCpu[B] / RingCount[B];
      Inc(ValidRings);
    end;
  end;
  SetLength(ProfGpu, ValidRings);
  SetLength(ProfCpu, ValidRings);

  Result := ComputeNormalizedRmse(ProfGpu, ProfCpu);

  if (SumFGpu > 0.0) and (SumFCpu > 0.0) then
  begin
    MeanEGpu := SumEGpu / SumFGpu;
    MeanECpu := SumECpu / SumFCpu;
    AEnergyRelDiff := Abs(MeanEGpu - MeanECpu) / Max(1.0e-12, MeanECpu);
  end
  else
    AEnergyRelDiff := 0.0;
end;

function TGpuTransportTests.FindSpeciesIndex(const ARes: TTransportResult;
  const AName: string; AKind: TSpeciesKind): Integer;
var
  I: Integer;
begin
  for I := 0 to High(ARes.SpeciesNames) do
    if SameText(ARes.SpeciesNames[I], AName) and (ARes.SpeciesKinds[I] = AKind) then
      Exit(I);
  Result := -1;
end;

procedure TGpuTransportTests.TestGpuAvailabilityAndCpuSelfCheckAgreement;
var
  AdapterName, Err, DeviceUsed, GpuErr: string;
  Avail, HasHw: Boolean;
  SiMat: TMaterialEntry;
  Cfg: TTransportConfig;
  ResCpu, ResGpu: TTransportResult;
  RadialRmse, EnergyDiff: Double;
begin
  TGpuTransportEvaluator.ResetShaders;
  HasHw := HasHardwareDx11Adapter;
  Avail := TGpuTransportEvaluator.Available(AdapterName, Err);

  if not HasHw then
  begin
    Assert.IsFalse(Avail, 'Without hardware DX11 adapter, Available must return False');
    Exit;
  end;

  Assert.IsTrue(Avail, 'Expected hardware DX11 adapter to initialize cleanly: ' + Err);
  Assert.IsTrue(AdapterName <> '');
  Assert.IsTrue(
    (TGpuTransportEvaluator.ShaderMode = 'precise') or
    (TGpuTransportEvaluator.ShaderMode = 'ieee_strict'),
    'Unexpected ShaderMode: ' + TGpuTransportEvaluator.ShaderMode);
  Assert.IsTrue(TGpuTransportEvaluator.SelfCheckError <= TGpuTransportEvaluator.SelfCheckBound,
    Format('SelfCheckError %.5f exceeded bound %.5f',
      [TGpuTransportEvaluator.SelfCheckError, TGpuTransportEvaluator.SelfCheckBound]));
  Assert.IsTrue(TGpuTransportEvaluator.SelfCheckEnergyError <= TGpuTransportEvaluator.SelfCheckEnergyBound,
    Format('SelfCheckEnergyError %.5f exceeded bound %.5f',
      [TGpuTransportEvaluator.SelfCheckEnergyError, TGpuTransportEvaluator.SelfCheckEnergyBound]));

  SiMat := LoadMaterial('Si');
  Cfg := Default(TTransportConfig);
  Cfg.Geometry := MakeGeometry(100.0, 100.0);
  Cfg.SourceMode := srmSequential;
  SetLength(Cfg.Sources, 1);
  Cfg.Sources[0] := MakeSource(SiMat, 100.0, 30.0, 7.0, 800.0, 0.65);
  Cfg.SubstrateMotion := smStatic;
  Cfg.PressureArPa := MTorrToPa(2.0);
  Cfg.GasTempK := 300.0;
  Cfg.RarefactionAlpha := 0.5;
  Cfg.Potential := pmZBL;
  Cfg.ChiMinDeg := 1.0;
  Cfg.GridNx := 32;
  Cfg.GridNy := 32;
  Cfg.NumParticles := 1000000;
  Cfg.DepositionTimeSec := 10.0;
  Cfg.IncludeResputtering := False;
  Cfg.Seed := 90001;

  ResCpu := RunTransportMC(Cfg);
  ResGpu := RunTransportAuto(Cfg, True, DeviceUsed, GpuErr);

  Assert.AreNotEqual('CPU', DeviceUsed);
  Assert.AreEqual('', GpuErr);
  Assert.IsTrue(ResGpu.TotalGasCollisions > 0, '2 mTorr Ar GPU run must undergo gas collisions');

  RadialRmse := ComputeRadialProfileRmseAndEnergyDiff(ResGpu, ResCpu, 100.0, 100.0, EnergyDiff);
  System.Writeln(Format('  [GPU] Adapter=%s Mode=%s SelfErr=%.4f EnergyErr=%.4f RadialRMSE=%.4f EnergyDiff=%.4f CPU=%.1fms GPU=%.1fms',
    [AdapterName, TGpuTransportEvaluator.ShaderMode,
     TGpuTransportEvaluator.SelfCheckError, TGpuTransportEvaluator.SelfCheckEnergyError,
     RadialRmse, EnergyDiff, ResCpu.ElapsedMs, ResGpu.ElapsedMs]));

  Assert.IsTrue(RadialRmse < 0.025,
    Format('GPU vs CPU radial ThicknessAngstrom RMSE %.4f exceeded 2.5%%', [RadialRmse]));
  Assert.IsTrue(EnergyDiff < 0.030,
    Format('GPU vs CPU mean arrival energy diff %.4f exceeded 3.0%%', [EnergyDiff]));
end;

procedure TGpuTransportTests.TestGpuSelfCheckFallbackAndInjectedFault;
var
  SiMat: TMaterialEntry;
  Cfg, CfgProbe, CfgSliced: TTransportConfig;
  Res: TTransportResult;
  AdapterName, Err, DeviceUsed, GpuErr: string;
  CenterIdx: Integer;
  GpuEval: TGpuTransportEvaluator;
begin
  SiMat := LoadMaterial('Si');
  Cfg := Default(TTransportConfig);
  Cfg.Geometry := MakeGeometry(60.0, 60.0);
  Cfg.SourceMode := srmSequential;
  SetLength(Cfg.Sources, 1);
  Cfg.Sources[0] := MakeSource(SiMat, 100.0, 30.0, 7.0, 800.0, 0.65);
  Cfg.SubstrateMotion := smStatic;
  Cfg.PressureArPa := MTorrToPa(2.0);
  Cfg.GasTempK := 300.0;
  Cfg.Potential := pmZBL;
  Cfg.ChiMinDeg := 1.0;
  Cfg.GridNx := 16;
  Cfg.GridNy := 16;
  Cfg.NumParticles := 100000;
  Cfg.DepositionTimeSec := 10.0;
  Cfg.Seed := 90002;
  CenterIdx := 8 * 16 + 8;

  Res := RunTransportAuto(Cfg, False, DeviceUsed, GpuErr);
  Assert.AreEqual('CPU', DeviceUsed);
  Assert.AreEqual('', GpuErr);
  Assert.IsTrue(Res.ThicknessAngstrom[CenterIdx] > 0.0);

  CfgProbe := Cfg;
  SetLength(CfgProbe.MdProbes, 1);
  CfgProbe.MdProbes[0].Name := 'center';
  CfgProbe.MdProbes[0].XMm := 0.0;
  CfgProbe.MdProbes[0].YMm := 0.0;
  CfgProbe.MdProbes[0].RadiusMm := 5.0;
  Res := RunTransportAuto(CfgProbe, True, DeviceUsed, GpuErr);
  if HasHardwareDx11Adapter then
  begin
    Assert.AreEqual(1, Pos('GPU:', DeviceUsed), 'Expected GPU run with MdProbes enabled, got: ' + DeviceUsed);
    Assert.AreEqual('', GpuErr);
    Assert.AreEqual(1, Integer(Length(Res.Probe3DEad)));
    Assert.IsTrue(Length(Res.Probe3DEad[0].Species) >= 1);
    Assert.IsTrue(Res.Probe3DEad[0].Species[0].FluxMm2S > 0.0);
  end
  else
  begin
    Assert.AreEqual('CPU', DeviceUsed);
    Assert.IsTrue(GpuErr <> '');
    Assert.AreEqual(1, Integer(Length(Res.Probe3DEad)));
  end;

  CfgSliced := Cfg;
  CfgSliced.Geometry.BladeEnabled := True;
  CfgSliced.UseTimeSlicedBlade := True;
  SetLength(CfgSliced.BladeTrajectory.TimesSec, 2);
  SetLength(CfgSliced.BladeTrajectory.BladePosXMm, 2);
  CfgSliced.BladeTrajectory.TimesSec[0] := 0.0;
  CfgSliced.BladeTrajectory.TimesSec[1] := 10.0;
  CfgSliced.BladeTrajectory.BladePosXMm[0] := -7.5;
  CfgSliced.BladeTrajectory.BladePosXMm[1] := 7.5;
  Res := RunTransportAuto(CfgSliced, True, DeviceUsed, GpuErr);
  Assert.AreEqual(1, Pos('CPU', DeviceUsed));
  Assert.AreNotEqual('CPU', DeviceUsed);
  Assert.AreEqual('', GpuErr);

  if not HasHardwareDx11Adapter then
  begin
    Res := RunTransportAuto(Cfg, True, DeviceUsed, GpuErr);
    Assert.AreEqual('CPU', DeviceUsed);
    Assert.IsTrue(GpuErr <> '');
    Assert.IsTrue(Res.ThicknessAngstrom[CenterIdx] > 0.0);
    Exit;
  end;

  TGpuTransportEvaluator.FailSelfChecks := 1;
  TGpuTransportEvaluator.ResetShaders;
  Assert.IsTrue(TGpuTransportEvaluator.Available(AdapterName, Err),
    'Expected IEEE strict fallback to succeed: ' + Err);
  Assert.AreEqual('ieee_strict', TGpuTransportEvaluator.ShaderMode);

  TGpuTransportEvaluator.FailSelfChecks := 2;
  TGpuTransportEvaluator.ResetShaders;
  Res := RunTransportAuto(Cfg, True, DeviceUsed, GpuErr);
  Assert.AreEqual('CPU', DeviceUsed);
  Assert.IsTrue(GpuErr <> '');
  Assert.IsTrue(Res.ThicknessAngstrom[CenterIdx] > 0.0);

  TGpuTransportEvaluator.FailSelfChecks := 0;
  TGpuTransportEvaluator.ResetShaders;
  TGpuTransportEvaluator.FailAfter := 1;
  Res := RunTransportAuto(Cfg, True, DeviceUsed, GpuErr);
  Assert.AreEqual('CPU', DeviceUsed);
  Assert.IsTrue(Pos('FailAfter', GpuErr) > 0,
    'Expected FailAfter in GpuError, got: ' + GpuErr);
  Assert.IsTrue(Res.ThicknessAngstrom[CenterIdx] > 0.0);

  Cfg.NumParticles := Int64(High(UINT)) + 1;
  Err := '';
  GpuEval := TGpuTransportEvaluator.Create;
  try
    try
      GpuEval.RunTransport(Cfg);
    except
      on E: EGpuTransportError do
        Err := E.Message;
    end;
  finally
    GpuEval.Free;
  end;
  Assert.IsTrue(Err <> '', 'NumParticles > High(UINT) must raise EGpuTransportError');
end;

procedure TGpuTransportTests.TestGpuMatchesVacuumBallisticAndBladePackets;
var
  SiMat: TMaterialEntry;
  CfgVac, CfgGas: TTransportConfig;
  ResVacCpu, ResVacGpu, ResGasCpu, ResGasGpu: TTransportResult;
  Traj: TBladeTrajectory;
  MapVacCpu, MapVacGpu, MapGasCpu, MapGasGpu: TArray<Double>;
  DeviceUsed, GpuErr: string;
  NrmseVac, NrmseGas: Double;
begin
  if not HasHardwareDx11Adapter then
  begin
    Assert.Pass('Skipped: no hardware DX11 adapter');
    Exit;
  end;

  SiMat := LoadMaterial('Si');

  SetLength(Traj.TimesSec, 2);
  SetLength(Traj.BladePosXMm, 2);
  Traj.TimesSec[0] := 0.0;
  Traj.TimesSec[1] := 10.0;
  Traj.BladePosXMm[0] := -7.5;
  Traj.BladePosXMm[1] := 7.5;

  CfgVac := Default(TTransportConfig);
  CfgVac.Geometry := MakeGeometry(30.0, 40.0);
  CfgVac.Geometry.ChimneyEnabled := False;
  CfgVac.Geometry.BladeEnabled := True;
  CfgVac.Geometry.BladeGapZMm := 0.3;
  CfgVac.Geometry.BladeEdgeXMm := -7.5;
  CfgVac.SourceMode := srmSequential;
  SetLength(CfgVac.Sources, 1);
  CfgVac.Sources[0] := MakeSource(SiMat, 60.0, 32.0, 4.0, 650.0, 1.0);
  CfgVac.SubstrateMotion := smStatic;
  CfgVac.PressureArPa := 0.0;
  CfgVac.GasTempK := 300.0;
  CfgVac.Potential := pmZBL;
  CfgVac.ChiMinDeg := 1.0;
  CfgVac.GridNx := 24;
  CfgVac.GridNy := 1;
  CfgVac.NumParticles := 1000000;
  CfgVac.DepositionTimeSec := 10.0;
  CfgVac.RecordBladePackets := True;
  CfgVac.UseTimeSlicedBlade := False;
  CfgVac.Seed := 90003;

  ResVacCpu := RunTransportMC(CfgVac);
  ResVacGpu := RunTransportAuto(CfgVac, True, DeviceUsed, GpuErr);

  Assert.AreNotEqual('CPU', DeviceUsed);
  Assert.AreEqual('', GpuErr);
  Assert.AreEqual(Int64(0), ResVacGpu.TotalGasCollisions);
  Assert.IsTrue(Length(ResVacGpu.BladePackets) > 5000);

  MapVacCpu := EvaluateBladeTrajectoryFast(ResVacCpu.BladePackets, Traj, 0.3, 24, 1, 30.0, 40.0);
  MapVacGpu := EvaluateBladeTrajectoryFast(ResVacGpu.BladePackets, Traj, 0.3, 24, 1, 30.0, 40.0);
  NrmseVac := ComputeNormalizedRmse(MapVacGpu, MapVacCpu);
  Assert.IsTrue(NrmseVac < 0.025,
    Format('GPU vacuum blade ramp NRMSE %.4f exceeded 2.5%%', [NrmseVac]));

  CfgGas := CfgVac;
  CfgGas.PressureArPa := MTorrToPa(2.0);
  CfgGas.NumParticles := 1500000;
  CfgGas.Seed := 90004;

  ResGasCpu := RunTransportMC(CfgGas);
  ResGasGpu := RunTransportAuto(CfgGas, True, DeviceUsed, GpuErr);

  Assert.AreNotEqual('CPU', DeviceUsed);
  Assert.AreEqual('', GpuErr);
  Assert.IsTrue(ResGasGpu.TotalGasCollisions > 0);
  Assert.IsTrue(Length(ResGasGpu.BladePackets) > 5000);

  MapGasCpu := EvaluateBladeTrajectoryFast(ResGasCpu.BladePackets, Traj, 0.3, 24, 1, 30.0, 40.0);
  MapGasGpu := EvaluateBladeTrajectoryFast(ResGasGpu.BladePackets, Traj, 0.3, 24, 1, 30.0, 40.0);
  NrmseGas := ComputeNormalizedRmse(MapGasGpu, MapGasCpu);
  Assert.IsTrue(NrmseGas < 0.025,
    Format('GPU 2 mTorr Ar blade ramp NRMSE %.4f exceeded 2.5%%', [NrmseGas]));
end;

procedure TGpuTransportTests.TestGpuReactiveCosputterRotateAndResputtering;
var
  SiMat, TiMat: TMaterialEntry;
  Cfg: TTransportConfig;
  ResCpu, ResGpu: TTransportResult;
  DeviceUsed, GpuErr: string;
  RadialRmse, EnergyDiff: Double;
  CenterIdx, CxIdx: Integer;
begin
  if not HasHardwareDx11Adapter then
  begin
    Assert.Pass('Skipped: no hardware DX11 adapter');
    Exit;
  end;

  SiMat := LoadMaterial('Si');
  TiMat := LoadMaterial('Ti');

  Cfg := Default(TTransportConfig);
  Cfg.Geometry := MakeGeometry(60.0, 60.0);
  Cfg.SourceMode := srmCosputter;
  SetLength(Cfg.Sources, 2);
  Cfg.Sources[0] := MakeSource(SiMat, 100.0, 30.0, 6.0, 650.0, 0.65);
  Cfg.Sources[0].Pose.CenterXMm := -20.0;
  Cfg.Sources[0].BergState.ThetaTargetO := 0.8;
  Cfg.Sources[0].BergState.PartialPressureO2Pa := MTorrToPa(1.0);
  Cfg.Sources[1] := MakeSource(TiMat, 100.0, 28.0, 5.0, 500.0, 0.80);
  Cfg.Sources[1].Pose.CenterXMm := 20.0;
  Cfg.SubstrateMotion := smRotate;
  Cfg.PressureArPa := MTorrToPa(2.0);
  Cfg.PressureO2Pa := MTorrToPa(1.0);
  Cfg.GasTempK := 300.0;
  Cfg.RarefactionAlpha := 0.5;
  Cfg.Potential := pmZBL;
  Cfg.ChiMinDeg := 1.0;
  Cfg.GridNx := 16;
  Cfg.GridNy := 16;
  Cfg.NumParticles := 600000;
  Cfg.DepositionTimeSec := 10.0;
  Cfg.IncludeResputtering := True;
  Cfg.Seed := 90005;

  ResCpu := RunTransportMC(Cfg);
  ResGpu := RunTransportAuto(Cfg, True, DeviceUsed, GpuErr);

  Assert.AreNotEqual('CPU', DeviceUsed);
  Assert.AreEqual('', GpuErr);
  CenterIdx := 8 * 16 + 8;
  Assert.IsTrue(ResGpu.SubstrateThetaO[CenterIdx] > 0.5);
  Assert.AreEqual(ResCpu.SubstrateThetaO[CenterIdx], ResGpu.SubstrateThetaO[CenterIdx], 0.05);

  CxIdx := FindSpeciesIndex(ResGpu, 'O', skCxNeutral);
  Assert.IsTrue(CxIdx >= 0, 'GPU reactive run with O- must include stripped neutral O (skCxNeutral)');
  Assert.IsTrue(ResGpu.FluxBySpecies[CxIdx][CenterIdx] > 0.0,
    'O- negative ions must strip into neutral O during GPU transport');

  RadialRmse := ComputeRadialProfileRmseAndEnergyDiff(ResGpu, ResCpu, 60.0, 60.0, EnergyDiff);
  Assert.IsTrue(RadialRmse < 0.025,
    Format('GPU reactive cosputter radial RMSE %.4f exceeded 2.5%%', [RadialRmse]));
  Assert.IsTrue(EnergyDiff < 0.030,
    Format('GPU reactive cosputter energy diff %.4f exceeded 3.0%%', [EnergyDiff]));
end;

procedure TGpuTransportTests.TestGpuSeedIndependenceAndSubstrateHitStats;
var
  WMat: TMaterialEntry;
  Cfg: TTransportConfig;
  ResCpu, Res42a, Res42b, Res43: TTransportResult;
  DeviceUsed, GpuErr: string;
  I, DiffCells: Integer;
  MaxDiff, SumDiffRepeat: Double;
begin
  WMat := LoadMaterial('W');
  Cfg := Default(TTransportConfig);
  Cfg.Geometry := MakeGeometry(40.0, 25.0);
  Cfg.SourceMode := srmSequential;
  SetLength(Cfg.Sources, 1);
  Cfg.Sources[0] := MakeSource(WMat, 100.0, 30.0, 7.0, 460.0, 0.2);
  Cfg.SubstrateMotion := smStatic;
  Cfg.StaticFilterMode := sfmOff;
  Cfg.PressureArPa := MTorrToPa(1.5);
  Cfg.GasTempK := 300.0;
  Cfg.RarefactionAlpha := 0.45;
  Cfg.Potential := pmZBL;
  Cfg.ChiMinDeg := 0.5;
  Cfg.GridNx := 20;
  Cfg.GridNy := 20;
  Cfg.NumParticles := 200000;
  Cfg.DepositionTimeSec := 10.0;
  Cfg.IncludeResputtering := False;
  Cfg.Seed := 42;

  ResCpu := RunTransportMC(Cfg);
  Assert.IsTrue(ResCpu.TotalSubstrateHits > 0, 'CPU must report positive TotalSubstrateHits');
  Assert.IsTrue(ResCpu.McRelStdErrPct > 0.0, 'CPU must report positive McRelStdErrPct');

  if not HasHardwareDx11Adapter then
    Exit;

  Res42a := RunTransportAuto(Cfg, True, DeviceUsed, GpuErr);
  Assert.AreEqual(1, Pos('GPU:', DeviceUsed));
  Assert.AreEqual('', GpuErr);
  Assert.IsTrue(Res42a.TotalSubstrateHits > 0, 'GPU must report positive TotalSubstrateHits');
  Assert.IsTrue(Res42a.McRelStdErrPct > 0.0, 'GPU must report positive McRelStdErrPct');
  Assert.IsTrue(Abs(Res42a.TotalSubstrateHits - ResCpu.TotalSubstrateHits) /
    Max(1.0, Double(ResCpu.TotalSubstrateHits)) < 0.15,
    Format('GPU hits (%d) vs CPU hits (%d) diverged unexpectedly',
      [Res42a.TotalSubstrateHits, ResCpu.TotalSubstrateHits]));

  Res42b := RunTransportAuto(Cfg, True, DeviceUsed, GpuErr);
  SumDiffRepeat := 0.0;
  for I := 0 to High(Res42a.ThicknessAngstrom) do
    SumDiffRepeat := SumDiffRepeat + Abs(Res42a.ThicknessAngstrom[I] - Res42b.ThicknessAngstrom[I]);
  Assert.AreEqual(0.0, SumDiffRepeat, 1.0e-12, 'Same GPU seed must be deterministic');

  Cfg.Seed := 43;
  Res43 := RunTransportAuto(Cfg, True, DeviceUsed, GpuErr);
  Assert.AreEqual(1, Pos('GPU:', DeviceUsed));
  DiffCells := 0;
  MaxDiff := 0.0;
  for I := 0 to High(Res42a.ThicknessAngstrom) do
  begin
    if Abs(Res42a.ThicknessAngstrom[I] - Res43.ThicknessAngstrom[I]) > 1.0e-9 then
      Inc(DiffCells);
    if Abs(Res42a.ThicknessAngstrom[I] - Res43.ThicknessAngstrom[I]) > MaxDiff then
      MaxDiff := Abs(Res42a.ThicknessAngstrom[I] - Res43.ThicknessAngstrom[I]);
  end;
  Assert.IsTrue((DiffCells > Length(Res42a.ThicknessAngstrom) div 2) and (MaxDiff > 0.01),
    Format('GPU seeds 42 and 43 aliased (diffCells=%d, maxDiff=%.6g)', [DiffCells, MaxDiff]));
end;

procedure TGpuTransportTests.TestGpuMdProbes3DEadParityWithCpu;
var
  SiMat: TMaterialEntry;
  Cfg: TTransportConfig;
  ResCpu, ResGpu: TTransportResult;
  DeviceUsed, GpuErr: string;
  PassIdx, P, S, I: Integer;
  MotionMode: TSubstrateMotion;
  SumCounts, CpuFlux, GpuFlux, CpuE, GpuE, CpuPol, GpuPol: Double;
begin
  if not HasHardwareDx11Adapter then
    Exit;

  SiMat := LoadMaterial('W');
  for PassIdx := 0 to 1 do
  begin
    if PassIdx = 0 then
      MotionMode := smStatic
    else
      MotionMode := smRotate;

    Cfg := Default(TTransportConfig);
    Cfg.Geometry := MakeGeometry(60.0, 60.0);
    Cfg.SourceMode := srmSequential;
    SetLength(Cfg.Sources, 1);
    Cfg.Sources[0] := MakeSource(SiMat, 100.0, 30.0, 7.0, 500.0, 0.5);
    Cfg.SubstrateMotion := MotionMode;
    Cfg.PressureArPa := MTorrToPa(2.0);
    Cfg.GasTempK := 300.0;
    Cfg.RarefactionAlpha := 0.3;
    Cfg.Potential := pmZBL;
    Cfg.ChiMinDeg := 1.0;
    Cfg.GridNx := 20;
    Cfg.GridNy := 20;
    Cfg.NumParticles := 2000000;
    Cfg.DepositionTimeSec := 10.0;
    Cfg.Seed := 90010 + PassIdx;
    SetLength(Cfg.MdProbes, 2);
    Cfg.MdProbes[0].Name := 'center';
    Cfg.MdProbes[0].XMm := 0.0;
    Cfg.MdProbes[0].YMm := 0.0;
    Cfg.MdProbes[0].RadiusMm := 12.0;
    Cfg.MdProbes[1].Name := 'edge';
    Cfg.MdProbes[1].XMm := 15.0;
    Cfg.MdProbes[1].YMm := 0.0;
    Cfg.MdProbes[1].RadiusMm := 12.0;

    ResCpu := RunTransportMC(Cfg);
    ResGpu := RunTransportAuto(Cfg, True, DeviceUsed, GpuErr);

    Assert.AreEqual(1, Pos('GPU:', DeviceUsed), 'Expected GPU run with MdProbes, got: ' + DeviceUsed);
    Assert.AreEqual('', GpuErr);
    Assert.AreEqual(Length(ResCpu.Probe3DEad), Length(ResGpu.Probe3DEad));

    for P := 0 to High(ResCpu.Probe3DEad) do
    begin
      Assert.AreEqual(ResCpu.Probe3DEad[P].NumEnergyBins, ResGpu.Probe3DEad[P].NumEnergyBins);
      Assert.AreEqual(ResCpu.Probe3DEad[P].NumPolarBins, ResGpu.Probe3DEad[P].NumPolarBins);
      Assert.AreEqual(ResCpu.Probe3DEad[P].NumAzimuthBins, ResGpu.Probe3DEad[P].NumAzimuthBins);
      for I := 0 to High(ResCpu.Probe3DEad[P].EnergyEdgesEv) do
        Assert.AreEqual(ResCpu.Probe3DEad[P].EnergyEdgesEv[I], ResGpu.Probe3DEad[P].EnergyEdgesEv[I], 1.0e-9);
      for I := 0 to High(ResCpu.Probe3DEad[P].PolarEdgesRad) do
        Assert.AreEqual(ResCpu.Probe3DEad[P].PolarEdgesRad[I], ResGpu.Probe3DEad[P].PolarEdgesRad[I], 1.0e-9);
      for I := 0 to High(ResCpu.Probe3DEad[P].AzimuthEdgesRad) do
        Assert.AreEqual(ResCpu.Probe3DEad[P].AzimuthEdgesRad[I], ResGpu.Probe3DEad[P].AzimuthEdgesRad[I], 1.0e-9);

      Assert.AreEqual(Length(ResCpu.Probe3DEad[P].Species), Length(ResGpu.Probe3DEad[P].Species));
      for S := 0 to High(ResCpu.Probe3DEad[P].Species) do
      begin
        CpuFlux := ResCpu.Probe3DEad[P].Species[S].FluxMm2S;
        GpuFlux := ResGpu.Probe3DEad[P].Species[S].FluxMm2S;
        Assert.IsTrue(CpuFlux > 0.0);
        Assert.IsTrue(GpuFlux > 0.0);
        Assert.IsTrue(Abs(GpuFlux - CpuFlux) / CpuFlux < 0.05,
          Format('Pass %d probe %d species %d flux mismatch: GPU=%.4g CPU=%.4g',
            [PassIdx, P, S, GpuFlux, CpuFlux]));

        CpuE := ResCpu.Probe3DEad[P].Species[S].MeanEnergyEv;
        GpuE := ResGpu.Probe3DEad[P].Species[S].MeanEnergyEv;
        Assert.IsTrue(Abs(GpuE - CpuE) / Max(1.0e-6, CpuE) < 0.05,
          Format('Pass %d probe %d species %d MeanEnergy mismatch: GPU=%.4g CPU=%.4g',
            [PassIdx, P, S, GpuE, CpuE]));

        CpuPol := ResCpu.Probe3DEad[P].Species[S].MeanPolarRad;
        GpuPol := ResGpu.Probe3DEad[P].Species[S].MeanPolarRad;
        Assert.IsTrue(Abs(GpuPol - CpuPol) / Max(1.0e-6, CpuPol) < 0.05,
          Format('Pass %d probe %d species %d MeanPolar mismatch: GPU=%.4g CPU=%.4g',
            [PassIdx, P, S, GpuPol, CpuPol]));

        SumCounts := 0.0;
        for I := 0 to High(ResGpu.Probe3DEad[P].Species[S].Counts3D) do
          SumCounts := SumCounts + ResGpu.Probe3DEad[P].Species[S].Counts3D[I];
        Assert.IsTrue(Abs(SumCounts - GpuFlux) / GpuFlux < 0.005,
          Format('Pass %d probe %d species %d Sum(Counts3D)=%.6g vs Flux=%.6g',
            [PassIdx, P, S, SumCounts, GpuFlux]));
      end;
    end;
  end;
end;

procedure TGpuTransportTests.TestSi3N4CompoundTargetParityWithReactiveAndGpu;
var
  Si3N4Mat, SiMat: TMaterialEntry;
  CfgComp, CfgReact: TTransportConfig;
  ResCompCpu, ResCompGpu, ResReactCpu: TTransportResult;
  DeviceUsed, GpuErr: string;
  MeanCompCpu, MeanCompGpu, MeanReactCpu: Double;
  I: Integer;
begin
  Si3N4Mat := LoadMaterial('Si3N4');
  SiMat := LoadMaterial('Si');

  CfgComp := Default(TTransportConfig);
  CfgComp.Geometry := MakeGeometry(50.0, 50.0);
  CfgComp.SourceMode := srmSequential;
  SetLength(CfgComp.Sources, 1);
  CfgComp.Sources[0] := MakeSource(Si3N4Mat, 100.0, 30.0, 7.0, 460.0, 0.25);
  CfgComp.Sources[0].BergState := BuildNonReactiveSourceState(Si3N4Mat, 0.25, 115.0, False);
  CfgComp.SubstrateMotion := smStatic;
  CfgComp.StaticFilterMode := sfmOff;
  CfgComp.PressureArPa := MTorrToPa(3.0);
  CfgComp.GasTempK := 300.0;
  CfgComp.Potential := pmZBL;
  CfgComp.ChiMinDeg := 0.5;
  CfgComp.GridNx := 8;
  CfgComp.GridNy := 8;
  CfgComp.NumParticles := 400000;
  CfgComp.DepositionTimeSec := 1800.0;
  CfgComp.IncludeResputtering := True;
  CfgComp.Seed := 7711;

  CfgReact := CfgComp;
  SetLength(CfgReact.Sources, 1);
  CfgReact.Sources[0] := MakeSource(SiMat, 100.0, 30.0, 7.0, 460.0, 0.25);
  CfgReact.Sources[0].BergState := Default(TBergState);
  CfgReact.Sources[0].BergState.ThetaTargetN := 1.0;
  CfgReact.Sources[0].BergState.PartialPressureN2Pa := MTorrToPa(1.0);
  CfgReact.Sources[0].BergState.DischargeVoltageV := 460.0;
  CfgReact.Sources[0].BergState.EffectiveGammaSEE := 0.18;
  CfgReact.Sources[0].BergState.EffectiveMetalYield := 0.0;
  CfgReact.Sources[0].BergState.EffectiveNitrideYield := 0.16;
  CfgReact.PressureN2Pa := MTorrToPa(1.0);

  ResCompCpu := RunTransportMC(CfgComp);
  ResReactCpu := RunTransportMC(CfgReact);
  ResCompGpu := RunTransportAuto(CfgComp, True, DeviceUsed, GpuErr);

  MeanCompCpu := 0.0;
  MeanCompGpu := 0.0;
  MeanReactCpu := 0.0;
  for I := 0 to High(ResCompCpu.ThicknessAngstrom) do
  begin
    MeanCompCpu := MeanCompCpu + ResCompCpu.ThicknessAngstrom[I];
    MeanCompGpu := MeanCompGpu + ResCompGpu.ThicknessAngstrom[I];
    MeanReactCpu := MeanReactCpu + ResReactCpu.ThicknessAngstrom[I];
  end;
  MeanCompCpu := MeanCompCpu / Length(ResCompCpu.ThicknessAngstrom);
  MeanCompGpu := MeanCompGpu / Length(ResCompGpu.ThicknessAngstrom);
  MeanReactCpu := MeanReactCpu / Length(ResReactCpu.ThicknessAngstrom);

  Assert.IsTrue(MeanCompCpu > 500.0,
    Format('Expected Si3N4 ceramic thickness > 500 A, got %.2f A', [MeanCompCpu]));
  Assert.IsTrue(Abs(MeanCompCpu - MeanReactCpu) / MeanReactCpu < 0.15,
    Format('Expected Si3N4 ceramic (%.2f A) to match fully poisoned reactive Si+N2 (%.2f A) within 15%%',
      [MeanCompCpu, MeanReactCpu]));
  if HasHardwareDx11Adapter then
  begin
    Assert.AreEqual(1, Pos('GPU:', DeviceUsed), 'Expected GPU run for Si3N4, got: ' + DeviceUsed);
    Assert.AreEqual('', GpuErr);
    Assert.IsTrue(Abs(MeanCompGpu - MeanCompCpu) / MeanCompCpu < 0.03,
      Format('Expected Si3N4 GPU (%.2f A) vs CPU (%.2f A) within 3%%', [MeanCompGpu, MeanCompCpu]));
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TGpuTransportTests);

end.
