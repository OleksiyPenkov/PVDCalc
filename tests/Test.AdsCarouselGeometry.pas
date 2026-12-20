unit Test.AdsCarouselGeometry;

interface

uses
  System.SysUtils, System.IOUtils, System.Math,
  DUnitX.TestFramework,
  PVDCalc.Types, PVDCalc.Materials, PVDCalc.BergReactive, PVDCalc.TargetBCA,
  PVDCalc.Geometry, PVDCalc.TransportMC, PVDCalc.GpuTransport,
  PVDCalc.ProjectIO, PVDCalc.AdsSourcesXml, PVDCalc.GuiWorker;

type
  [TestFixture]
  TAdsCarouselGeometryTests = class
  private
    FLib: TMaterialLibrary;
    function LoadMaterial(const ASymbol: string): TMaterialEntry;
    function MakeAdsChamber(AShutterDeg, AHolderDeg: Double): TChamberGeometry;
    function MakeVerticalSource(const AMat: TMaterialEntry; AAngleDeg, ALiftZMm: Double;
      AChimneyOverride, AChimneyEnabled: Boolean): TSourceConfig;
    function MeanValue(const AArr: TArray<Double>): Double;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;

    [Test]
    procedure TestRotaryShutterAperturePassBlockAndCrossTalk;
    [Test]
    procedure TestPerSourceMovableChimneyAndCrossOcclusion;
    [Test]
    procedure TestDynamicShutterAndHolderTrajectoriesCpuAndGpuParity;
    [Test]
    procedure TestImportAdsSourcesXmlAndDemo06RoundTrip;
  end;

implementation

procedure TAdsCarouselGeometryTests.Setup;
begin
  FLib := TMaterialLibrary.Create;
  FLib.LoadFromFile(ResolveDataFilePath('materials.json'));
end;

procedure TAdsCarouselGeometryTests.TearDown;
begin
  FLib.Free;
  FLib := nil;
end;

function TAdsCarouselGeometryTests.LoadMaterial(const ASymbol: string): TMaterialEntry;
begin
  if not FLib.FindBySymbol(ASymbol, Result) then
    raise Exception.CreateFmt('Material not found: %s', [ASymbol]);
end;

function TAdsCarouselGeometryTests.MakeAdsChamber(AShutterDeg,
  AHolderDeg: Double): TChamberGeometry;
begin
  Result := Default(TChamberGeometry);
  Result.ChamberRadiusMm := 350.0;
  Result.ChamberHeightMm := 420.0;
  Result.WallAreaMm2 := 920000.0;
  Result.ChimneyEnabled := False;
  Result.ChimneyRadiusMm := 68.0;
  Result.ChimneyHeightMm := 240.0;
  Result.ShutterOpen := True;
  Result.ShutterZMm := 40.0;
  Result.ShutterModel := shmRotaryAperture;
  Result.ShutterDiskRadiusMm := 325.0;
  Result.ShutterApertureRadiusMm := 55.0;
  Result.ShutterAngleDeg := AShutterDeg;
  Result.ShutterMotion := smmFixed;
  Result.CarouselEnabled := True;
  Result.CarouselOrbitRadiusMm := 230.0;
  Result.HolderAngleDeg := AHolderDeg;
  Result.HolderMotion := cmmFixed;
  Result.SubstrateWidthXMm := 50.0;
  Result.SubstrateWidthYMm := 50.0;
  Result.HolderAreaMm2 := 13273.0;
  Result.BladeEnabled := False;
end;

function TAdsCarouselGeometryTests.MakeVerticalSource(const AMat: TMaterialEntry;
  AAngleDeg, ALiftZMm: Double; AChimneyOverride,
  AChimneyEnabled: Boolean): TSourceConfig;
var
  Rad: Double;
begin
  Rad := DegToRad(AAngleDeg);
  Result := Default(TSourceConfig);
  Result.Pose.Kind := pskMagnetron;
  Result.Pose.CenterXMm := 230.0 * Cos(Rad);
  Result.Pose.CenterYMm := 230.0 * Sin(Rad);
  Result.Pose.LiftZMm := ALiftZMm;
  Result.Pose.TiltThetaRad := 0.0;
  Result.Pose.TiltPhiRad := 0.0;
  Result.Pose.TargetRadiusMm := 50.8;
  Result.Pose.HasChimneyOverride := AChimneyOverride;
  Result.Pose.ChimneyEnabled := AChimneyEnabled;
  Result.Pose.ChimneyRadiusMm := 68.0;
  Result.Pose.ChimneyHeightMm := 240.0;
  Result.Pose.ChimneyBottomZMm := 55.0;
  Result.Material := AMat;
  Result.Racetrack := CreateGaussianRacetrack(50.8, 25.0, 6.0);
  Result.IonCurrentA := 0.6;
  Result.BergState := Default(TBergState);
  Result.BergState.DischargeVoltageV := 450.0;
  Result.BergState.EffectiveGammaSEE := AMat.GammaSEE;
  Result.BergState.EffectiveMetalYield := AMat.MetallicYieldAt500eV;
  Result.NegIonYieldOverride := -1.0;
end;

function TAdsCarouselGeometryTests.MeanValue(const AArr: TArray<Double>): Double;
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

procedure TAdsCarouselGeometryTests.TestRotaryShutterAperturePassBlockAndCrossTalk;
var
  Geom: TChamberGeometry;
  Src1, Src2: TSourceConfig;
  AllPoses: TArray<TSourcePose>;
  HitPass, HitBlock: TGeometryHit;
  SiMat, WMat: TMaterialEntry;
  Cfg: TTransportConfig;
  ResOpen, ResClosed: TTransportResult;
  MeanOpen, MeanClosed: Double;
begin
  Geom := MakeAdsChamber(60.0, 60.0);
  SiMat := LoadMaterial('Si');
  WMat := LoadMaterial('W');
  Src1 := MakeVerticalSource(SiMat, 60.0, 140.0, True, True);
  Src2 := MakeVerticalSource(WMat, 120.0, 140.0, True, False);
  AllPoses := [Src1.Pose, Src2.Pose];

  HitPass := TraceRayChamberEx(Geom, Src1.Pose, AllPoses,
    TVec3.Create(Src1.Pose.CenterXMm, Src1.Pose.CenterYMm, 140.0),
    TVec3.Create(0.0, 0.0, -1.0), 0.0, False, DegToRad(60.0), DegToRad(60.0));
  Assert.AreEqual(Ord(ghSubstrate), Ord(HitPass.Kind),
    'Ray straight down through aligned rotary aperture must hit substrate');

  HitBlock := TraceRayChamberEx(Geom, Src1.Pose, AllPoses,
    TVec3.Create(Src1.Pose.CenterXMm, Src1.Pose.CenterYMm, 140.0),
    TVec3.Create(0.0, 0.0, -1.0), 0.0, False, DegToRad(240.0), DegToRad(60.0));
  Assert.AreEqual(Ord(ghShutter), Ord(HitBlock.Kind),
    'Ray straight down onto closed rotary shutter disk must be blocked');

  Cfg := Default(TTransportConfig);
  Cfg.Geometry := MakeAdsChamber(60.0, 60.0);
  Cfg.SourceMode := srmCosputter;
  SetLength(Cfg.Sources, 1);
  Cfg.Sources[0] := Src1;
  Cfg.SubstrateMotion := smRotate;
  Cfg.PressureArPa := 0.0;
  Cfg.GasTempK := 300.0;
  Cfg.GridNx := 24;
  Cfg.GridNy := 24;
  Cfg.NumParticles := 200000;
  Cfg.DepositionTimeSec := 20.0;
  Cfg.Seed := 71001;
  ResOpen := RunTransportMC(Cfg);

  Cfg.Geometry.ShutterAngleDeg := 240.0;
  ResClosed := RunTransportMC(Cfg);
  MeanOpen := MeanValue(ResOpen.ThicknessAngstrom);
  MeanClosed := MeanValue(ResClosed.ThicknessAngstrom);
  Assert.IsTrue(MeanOpen > 1.0, Format('Aligned aperture must deposit film, got %.3f A', [MeanOpen]));
  Assert.IsTrue(MeanClosed < 0.01 * MeanOpen,
    Format('Closed shutter must block vacuum direct flux: open=%.3f closed=%.3f', [MeanOpen, MeanClosed]));
end;

procedure TAdsCarouselGeometryTests.TestPerSourceMovableChimneyAndCrossOcclusion;
var
  Geom: TChamberGeometry;
  SiMat, WMat: TMaterialEntry;
  SrcM1, SrcM2, SrcBlocked: TSourceConfig;
  AllPoses: TArray<TSourcePose>;
  HitRim, HitUnder: TGeometryHit;
  Dir: TVec3;
  Cfg: TTransportConfig;
  ResWithChimney, ResNoChimney: TTransportResult;
  MWith, MNo: Double;
begin
  Geom := MakeAdsChamber(60.0, 60.0);
  SiMat := LoadMaterial('Si');
  WMat := LoadMaterial('W');
  SrcM1 := MakeVerticalSource(SiMat, 60.0, 140.0, True, True);
  SrcM2 := MakeVerticalSource(WMat, 120.0, 140.0, True, False);
  AllPoses := [SrcM1.Pose, SrcM2.Pose];

  Dir := TVec3.Create(1.0, 0.0, 0.0);
  HitRim := TraceRayChamberEx(Geom, SrcM1.Pose, AllPoses,
    TVec3.Create(SrcM1.Pose.CenterXMm, SrcM1.Pose.CenterYMm, 60.0),
    Dir, 0.0, False, DegToRad(60.0), DegToRad(60.0));
  Assert.AreEqual(Ord(ghChimney), Ord(HitRim.Kind),
    'Ray at z=60mm inside M1 chimney must hit movable chimney wall');

  HitUnder := TraceRayChamberEx(Geom, SrcM1.Pose, AllPoses,
    TVec3.Create(SrcM1.Pose.CenterXMm, SrcM1.Pose.CenterYMm, 48.0),
    Dir, 0.0, False, DegToRad(60.0), DegToRad(60.0));
  Assert.AreNotEqual(Ord(ghChimney), Ord(HitUnder.Kind),
    'Ray at z=48mm inside 15mm shutter-to-chimney gap must pass below chimney');

  SrcBlocked := MakeVerticalSource(WMat, 120.0, 140.0, True, True);
  SrcBlocked.Pose.CenterXMm := SrcM1.Pose.CenterXMm + 150.0;
  SrcBlocked.Pose.CenterYMm := SrcM1.Pose.CenterYMm;
  AllPoses := [SrcM1.Pose, SrcBlocked.Pose];
  HitRim := TraceRayChamberEx(Geom, SrcBlocked.Pose, AllPoses,
    TVec3.Create(SrcBlocked.Pose.CenterXMm, SrcBlocked.Pose.CenterYMm, 90.0),
    TVec3.Create(-1.0, 0.0, 0.0), 0.0, False, DegToRad(60.0), DegToRad(60.0));
  Assert.AreEqual(Ord(ghChimney), Ord(HitRim.Kind),
    'Ray from M2 aimed across M1 must be occluded by M1 chimney');

  Cfg := Default(TTransportConfig);
  Cfg.Geometry := MakeAdsChamber(60.0, 60.0);
  Cfg.SourceMode := srmSequential;
  SetLength(Cfg.Sources, 1);
  Cfg.Sources[0] := MakeVerticalSource(SiMat, 60.0, 140.0, True, True);
  Cfg.SubstrateMotion := smRotate;
  Cfg.PressureArPa := MTorrToPa(4.0);
  Cfg.GasTempK := 300.0;
  Cfg.GridNx := 20;
  Cfg.GridNy := 20;
  Cfg.NumParticles := 200000;
  Cfg.DepositionTimeSec := 20.0;
  Cfg.Seed := 72001;
  ResWithChimney := RunTransportMC(Cfg);

  Cfg.Sources[0].Pose.ChimneyEnabled := False;
  ResNoChimney := RunTransportMC(Cfg);
  MWith := MeanValue(ResWithChimney.ThicknessAngstrom);
  MNo := MeanValue(ResNoChimney.ThicknessAngstrom);
  Assert.IsTrue(MWith > 0.0);
  Assert.IsTrue(MWith <= MNo,
    Format('Chimney must not increase flux at 4 mTorr: with=%.3f without=%.3f', [MWith, MNo]));
end;

procedure TAdsCarouselGeometryTests.TestDynamicShutterAndHolderTrajectoriesCpuAndGpuParity;
var
  SiMat, WMat: TMaterialEntry;
  Cfg: TTransportConfig;
  ResCpu, ResGpu: TTransportResult;
  DevUsed, GpuErr, AdapterName, ProbeErr: string;
  MeanCpu, MeanGpu, RelDiff: Double;
begin
  SiMat := LoadMaterial('Si');
  WMat := LoadMaterial('W');

  Cfg := Default(TTransportConfig);
  Cfg.Geometry := MakeAdsChamber(60.0, 60.0);
  Cfg.Geometry.ShutterMotion := smmTrajectory;
  Cfg.Geometry.HolderMotion := cmmTrajectory;
  Cfg.ShutterTrajectory.TimesSec := [0.0, 10.0, 20.0, 30.0];
  Cfg.ShutterTrajectory.AnglesDeg := [60.0, 60.0, 240.0, 240.0];
  Cfg.HolderTrajectory.TimesSec := [0.0, 15.0, 30.0];
  Cfg.HolderTrajectory.AnglesDeg := [60.0, 60.0, 240.0];
  Cfg.SourceMode := srmCosputter;
  SetLength(Cfg.Sources, 2);
  Cfg.Sources[0] := MakeVerticalSource(SiMat, 60.0, 140.0, True, True);
  Cfg.Sources[1] := MakeVerticalSource(WMat, 240.0, 120.0, True, True);
  Cfg.SubstrateMotion := smRotate;
  Cfg.PressureArPa := MTorrToPa(2.0);
  Cfg.GasTempK := 300.0;
  Cfg.GridNx := 20;
  Cfg.GridNy := 20;
  Cfg.NumParticles := 300000;
  Cfg.DepositionTimeSec := 30.0;
  Cfg.Seed := 73001;

  ResCpu := RunTransportMC(Cfg);
  MeanCpu := MeanValue(ResCpu.ThicknessAngstrom);
  Assert.IsTrue(MeanCpu > 0.5, Format('Dynamic ADS trajectory must deposit film, got %.3f A', [MeanCpu]));

  if TGpuTransportEvaluator.Available(AdapterName, ProbeErr) then
  begin
    ResGpu := RunTransportAuto(Cfg, True, DevUsed, GpuErr);
    Assert.AreNotEqual('CPU', DevUsed, 'GPU should run dynamic ADS carousel test: ' + GpuErr);
    Assert.AreEqual('', GpuErr);
    MeanGpu := MeanValue(ResGpu.ThicknessAngstrom);
    RelDiff := Abs(MeanGpu - MeanCpu) / MeanCpu;
    Assert.IsTrue(RelDiff < 0.035,
      Format('GPU vs CPU ADS dynamic carousel mean mismatch: CPU=%.3f GPU=%.3f (%.2f%%)',
        [MeanCpu, MeanGpu, RelDiff * 100.0]));
  end;
end;

procedure TAdsCarouselGeometryTests.TestImportAdsSourcesXmlAndDemo06RoundTrip;
var
  XmlPath, DemoPath, TempPvdx: string;
  Proj, Reloaded: TPvdProject;
  ImportedCnt, ChimneyOnCnt: Integer;
  Warnings, Errors: TArray<string>;
  Pipe: TPvdGuiPipelineResult;
  I: Integer;
begin
  XmlPath := 'D:\APS\System\Control-Commercial\Configs\CSMIC_ADS\Sources.xml';
  if TFile.Exists(XmlPath) then
  begin
    Proj := CreateDefaultAdsC310Project;
    Assert.IsTrue(ImportAdsSourcesXmlIntoProject(XmlPath, FLib, Proj, ImportedCnt, Warnings),
      'ImportAdsSourcesXmlIntoProject failed: ' + string.Join('; ', Warnings));
    Assert.AreEqual<Integer>(4, ImportedCnt, 'Expected 4 magnetron sources (excluding empty + ION)');
    Assert.IsTrue(Proj.Chamber.CarouselEnabled);
    Assert.AreEqual(Ord(shmRotaryAperture), Ord(Proj.Chamber.ShutterModel));
    Assert.AreEqual(230.0, Proj.Chamber.CarouselOrbitRadiusMm, 1.0e-6);
    Assert.AreEqual(40.0, Proj.Chamber.ShutterZMm, 1.0e-6);
    Assert.AreEqual(325.0, Proj.Chamber.ShutterDiskRadiusMm, 1.0e-6);
    Assert.AreEqual(55.0, Proj.Chamber.ShutterApertureRadiusMm, 1.0e-6);

    ChimneyOnCnt := 0;
    for I := 0 to High(Proj.Sources) do
    begin
      Assert.IsTrue(Proj.Sources[I].Pose.HasChimneyOverride);
      if Proj.Sources[I].Pose.ChimneyEnabled then
        Inc(ChimneyOnCnt);
    end;
    Assert.IsTrue(ChimneyOnCnt >= 1, 'Expected SVAC4 sources to have chimneys enabled');
    Assert.IsTrue(ValidateProject(Proj, Errors), 'Imported project invalid: ' + string.Join('; ', Errors));
  end;

  DemoPath := TPath.Combine(ResolveDataDemosDir, '06_ads_c310_real_6flange_carousel.pvdx');
  Assert.IsTrue(TFile.Exists(DemoPath), 'Missing Demo 06: ' + DemoPath);
  Proj := LoadProjectFromFile(DemoPath);
  Assert.IsTrue(ValidateProject(Proj, Errors), 'Demo 06 invalid: ' + string.Join('; ', Errors));
  Assert.AreEqual<Integer>(4, Length(Proj.Sources));
  Assert.IsTrue(Proj.Sources[0].Pose.ChimneyEnabled);
  Assert.IsFalse(Proj.Sources[1].Pose.ChimneyEnabled);
  Assert.IsTrue(Proj.Sources[2].Pose.ChimneyEnabled);
  Assert.IsFalse(Proj.Sources[3].Pose.ChimneyEnabled);

  TempPvdx := TPath.Combine(TPath.GetTempPath, 'pvd_demo06_rt_' + IntToHex(Random($7FFFFFFF), 8) + '.pvdx');
  try
    SaveProjectToFile(Proj, TempPvdx);
    Reloaded := LoadProjectFromFile(TempPvdx);
    Assert.AreEqual(Proj.Chamber.CarouselOrbitRadiusMm, Reloaded.Chamber.CarouselOrbitRadiusMm, 1.0e-9);
    Assert.AreEqual(Proj.Chamber.ShutterDiskRadiusMm, Reloaded.Chamber.ShutterDiskRadiusMm, 1.0e-9);
    Assert.AreEqual(Proj.Chamber.ShutterApertureRadiusMm, Reloaded.Chamber.ShutterApertureRadiusMm, 1.0e-9);
    Assert.AreEqual(Ord(Proj.Chamber.ShutterModel), Ord(Reloaded.Chamber.ShutterModel));
    Assert.AreEqual(Proj.Sources[0].Pose.ChimneyBottomZMm, Reloaded.Sources[0].Pose.ChimneyBottomZMm, 1.0e-9);
  finally
    if TFile.Exists(TempPvdx) then
      TFile.Delete(TempPvdx);
  end;

  Pipe := RunGuiForwardPipeline(Proj, '', False);
  Assert.IsTrue(Pipe.MeanThicknessA > 0.5, Format('Demo 06 mean too low: %.3f A', [Pipe.MeanThicknessA]));
end;

initialization
  TDUnitX.RegisterTestFixture(TAdsCarouselGeometryTests);

end.
