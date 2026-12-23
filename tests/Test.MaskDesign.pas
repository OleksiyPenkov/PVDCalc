unit Test.MaskDesign;

interface

uses
  System.SysUtils, System.Classes, System.IOUtils, System.Math, System.StrUtils,
  DUnitX.TestFramework,
  PVDCalc.Types,
  PVDCalc.Mask,
  PVDCalc.MaskCAD,
  PVDCalc.Materials,
  PVDCalc.BergReactive,
  PVDCalc.TargetBCA,
  PVDCalc.Geometry,
  PVDCalc.TransportMC,
  PVDCalc.GpuTransport,
  PVDCalc.ProjectIO,
  PVDCalc.MaskOpt,
  PVDCalc.CliRunner,
  PVDCalc.McpServer,
  PVDCalc.McpJobs,
  PVDCalc.McpTools,
  Vcl.Graphics,
  PVDCalc.PlotRenderer,
  frame_MaskDesign,
  frm_Main,
  System.JSON;

type
  [TestFixture]
  TMaskDesignTests = class
  private
    FLib: TMaterialLibrary;
    function LoadMat(const ASymbol: string): TMaterialEntry;
    function MakeTestSource(const AMat: TMaterialEntry; ACx, ACy, ALiftZ: Double): TSourceConfig;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;

    [Test]
    procedure TestMaskAnalyticAndSdfAccuracyAllShapes;
    [Test]
    procedure TestMaskMachinabilityAndMarchingSquares;
    [Test]
    procedure TestMaskCadDxfSvgCsvExportAndImportRoundTrip;
    [Test]
    procedure TestMaskCadMalformedImportsFailGracefully;
    [Test]
    procedure TestCpuMaskRayTracingMountsAndSignConventions;
    [Test]
    procedure TestCpuSequentialColocatedChimneyIsolation;
    [Test]
    procedure TestCpuStaticMaskDisablesAxisymmetricAndSmoothing;
    [Test]
    procedure TestCpuMaskCrossingReplayIdentityInGas;
    [Test]
    procedure TestGpuMaskForwardAndRecordingParity;
    [Test]
    procedure TestProjectIoMasksRoundTripAndBackwardCompat;
    [Test]
    procedure TestMaskOptOrbitScanUniformityAndLinearGradient;
    [Test]
    procedure TestMaskOptRotatePolarButterfly;
    [Test]
    procedure TestMaskOptStaticContourAndGrid2D;
    [Test]
    procedure TestMaskOptCarouselMultiSourcePerChimneyAndSharedShutter;
    [Test]
    procedure TestMaskOptAbsoluteInfeasibleWarning;
    [Test]
    procedure TestCliMaskDesignAndMaskedCalc;
    [Test]
    procedure TestMcpDesignMaskAndExportMaskTools;
    [Test]
    procedure TestGuiMaskDesignFramePlotAndMainFormIntegration;
  end;

implementation

procedure TMaskDesignTests.Setup;
begin
  FLib := TMaterialLibrary.Create;
  FLib.LoadFromFile(ResolveDataFilePath('materials.json'));
end;

procedure TMaskDesignTests.TearDown;
begin
  FLib.Free;
  FLib := nil;
end;

function TMaskDesignTests.LoadMat(const ASymbol: string): TMaterialEntry;
begin
  if not FLib.FindBySymbol(ASymbol, Result) then
    raise Exception.CreateFmt('Material not found: %s', [ASymbol]);
end;

function TMaskDesignTests.MakeTestSource(const AMat: TMaterialEntry;
  ACx, ACy, ALiftZ: Double): TSourceConfig;
begin
  Result := Default(TSourceConfig);
  Result.Pose.Kind := pskMagnetron;
  Result.Pose.CenterXMm := ACx;
  Result.Pose.CenterYMm := ACy;
  Result.Pose.LiftZMm := ALiftZ;
  Result.Pose.TiltThetaRad := 0.0;
  Result.Pose.TiltPhiRad := 0.0;
  Result.Pose.TargetRadiusMm := 50.8;
  Result.Material := AMat;
  Result.Racetrack := CreateGaussianRacetrack(50.8, 28.0, 6.0);
  Result.IonCurrentA := 0.5;
  Result.BergState := Default(TBergState);
  Result.BergState.DischargeVoltageV := 450.0;
  Result.BergState.EffectiveGammaSEE := AMat.GammaSEE;
  Result.BergState.EffectiveMetalYield := AMat.MetallicYieldAt500eV;
  Result.NegIonYieldOverride := -1.0;
end;

procedure TMaskDesignTests.TestMaskAnalyticAndSdfAccuracyAllShapes;
var
  Mask: TMaskSpec;
  Compiled: TCompiledMask;
  Ix, Iy, Checked, Mismatches: Integer;
  U, V, R: Double;
  AnalyticOpen, SdfOpen: Boolean;
  Loop: TMaskLoop2D;
  TotalCells, GridIx, GridIy: Integer;
begin
  // 1. Symmetric slit aperture
  Mask := CreateDefaultMaskSpec(mmShutter, 50.0);
  Mask.ShapeKind := mskSlitProfile;
  Mask.SymmetricSlit := True;
  Mask.Polarity := mpApertureCutout;
  Mask.BlockOutsideOuterRadius := False;
  SetLength(Mask.SlitKnots, 3);
  Mask.SlitKnots[0].U := -30.0; Mask.SlitKnots[0].VMin := -10.0; Mask.SlitKnots[0].VMax := 10.0;
  Mask.SlitKnots[1].U := 0.0;   Mask.SlitKnots[1].VMin := -20.0; Mask.SlitKnots[1].VMax := 20.0;
  Mask.SlitKnots[2].U := 30.0;  Mask.SlitKnots[2].VMin := -10.0; Mask.SlitKnots[2].VMax := 10.0;

  Compiled := CompileMaskToSdf(Mask, 0, False, MASK_SDF_RES);
  Assert.AreEqual(MASK_SDF_RES, Compiled.GridRes);
  Assert.AreEqual(MASK_SDF_RES * MASK_SDF_RES, Integer(Length(Compiled.Sdf)));
  Assert.IsTrue(IsCompiledMaskOpen(Compiled, 0.0, 0.0), 'Slit center must be open');
  Assert.IsFalse(IsCompiledMaskOpen(Compiled, 0.0, 30.0), 'Outside slit inside outer radius must be blocked');
  Assert.IsTrue(IsCompiledMaskOpen(Compiled, 60.0, 0.0), 'Outside outer radius must be open when BlockOutsideOuterRadius=False');

  Mask.BlockOutsideOuterRadius := True;
  Compiled := CompileMaskToSdf(Mask, 0, False, MASK_SDF_RES);
  Assert.IsFalse(IsCompiledMaskOpen(Compiled, 60.0, 0.0), 'Outside outer radius must be blocked when BlockOutsideOuterRadius=True');

  // 2. Asymmetric slit aperture
  Mask.BlockOutsideOuterRadius := False;
  Mask.SymmetricSlit := False;
  Mask.SlitKnots[1].VMin := -5.0;
  Mask.SlitKnots[1].VMax := 25.0;
  Compiled := CompileMaskToSdf(Mask, 0, False, MASK_SDF_RES);
  Assert.IsTrue(IsCompiledMaskOpen(Compiled, 0.0, 20.0), 'Asymmetric slit upper side must be open');
  Assert.IsFalse(IsCompiledMaskOpen(Compiled, 0.0, -10.0), 'Asymmetric slit lower side must be blocked');

  // 3. Polar 2-sector butterfly
  Mask := CreateDefaultMaskSpec(mmShutter, 50.0);
  Mask.ShapeKind := mskPolarProfile;
  Mask.Polarity := mpApertureCutout;
  Mask.PolarNumSectors := 2;
  Mask.PolarPhaseDeg := 0.0;
  SetLength(Mask.PolarKnots, 2);
  Mask.PolarKnots[0].R := 5.0;  Mask.PolarKnots[0].OpenAngleDeg := 90.0;
  Mask.PolarKnots[1].R := 45.0; Mask.PolarKnots[1].OpenAngleDeg := 60.0;
  Compiled := CompileMaskToSdf(Mask, 0, False, MASK_SDF_RES);
  Assert.IsTrue(IsCompiledMaskOpen(Compiled, 25.0, 0.0), 'Polar sector 0 center must be open');
  Assert.IsTrue(IsCompiledMaskOpen(Compiled, -25.0, 0.0), 'Polar sector 1 center must be open');
  Assert.IsFalse(IsCompiledMaskOpen(Compiled, 0.0, 25.0), 'Between polar sectors must be blocked');

  // 4. Radial contour (ellipse)
  Mask := CreateDefaultMaskSpec(mmStandaloneZ, 50.0);
  Mask.ShapeKind := mskRadialContour;
  Mask.Polarity := mpApertureCutout;
  SetLength(Mask.ContourRadii, 36);
  for Ix := 0 to 35 do
  begin
    R := 2.0 * Pi * Ix / 36.0;
    Mask.ContourRadii[Ix] := 1.0 / Sqrt(Sqr(Cos(R) / 30.0) + Sqr(Sin(R) / 15.0));
  end;
  Compiled := CompileMaskToSdf(Mask, 0, False, MASK_SDF_RES);
  Assert.IsTrue(IsCompiledMaskOpen(Compiled, 25.0, 0.0));
  Assert.IsFalse(IsCompiledMaskOpen(Compiled, 0.0, 25.0));

  // 5. Polygon with hole
  Mask := CreateDefaultMaskSpec(mmStandaloneZ, 50.0);
  Mask.ShapeKind := mskPolygon;
  Mask.Polarity := mpApertureCutout;
  SetLength(Mask.PolygonLoops, 2);
  SetLength(Loop, 4);
  Loop[0].U := -30; Loop[0].V := -30;
  Loop[1].U := 30;  Loop[1].V := -30;
  Loop[2].U := 30;  Loop[2].V := 30;
  Loop[3].U := -30; Loop[3].V := 30;
  Mask.PolygonLoops[0] := Copy(Loop);
  Loop[0].U := -10; Loop[0].V := -10;
  Loop[1].U := 10;  Loop[1].V := -10;
  Loop[2].U := 10;  Loop[2].V := 10;
  Loop[3].U := -10; Loop[3].V := 10;
  Mask.PolygonLoops[1] := Copy(Loop);
  Compiled := CompileMaskToSdf(Mask, 0, False, MASK_SDF_RES);
  Assert.IsTrue(IsCompiledMaskOpen(Compiled, 20.0, 0.0), 'Annulus ring must be open');
  Assert.IsFalse(IsCompiledMaskOpen(Compiled, 0.0, 0.0), 'Polygon hole must be blocked');

  // 6. Shadow blocker with 3 radial struts
  Mask := CreateDefaultMaskSpec(mmSourceChimney, 50.0);
  Mask.ShapeKind := mskRadialContour;
  Mask.Polarity := mpShadowBlocker;
  Mask.NumStruts := 3;
  Mask.StrutWidthMm := 4.0;
  Mask.StrutPhaseDeg := 0.0;
  SetLength(Mask.ContourRadii, 12);
  for Ix := 0 to 11 do
    Mask.ContourRadii[Ix] := 15.0;
  Compiled := CompileMaskToSdf(Mask, 0, False, MASK_SDF_RES);
  Assert.IsFalse(IsCompiledMaskOpen(Compiled, 0.0, 0.0), 'Blocker center must be blocked');
  Assert.IsFalse(IsCompiledMaskOpen(Compiled, 30.0, 0.0), 'Radial strut at 0 deg must be blocked');
  Assert.IsTrue(IsCompiledMaskOpen(Compiled, 0.0, 30.0), 'Open area away from struts must be open');

  // Check SDF accuracy across grid against analytic evaluation
  Checked := 0;
  Mismatches := 0;
  for Iy := 0 to 40 do
  begin
    V := -45.0 + 90.0 * Iy / 40.0;
    for Ix := 0 to 40 do
    begin
      U := -45.0 + 90.0 * Ix / 40.0;
      if Abs(SampleCompiledMaskSdf(Compiled, U, V)) < 0.6 then
        Continue;
      AnalyticOpen := IsMaskPointOpenAnalytic(Mask, U, V);
      SdfOpen := IsCompiledMaskOpen(Compiled, U, V);
      Inc(Checked);
      if AnalyticOpen <> SdfOpen then
        Inc(Mismatches);
    end;
  end;
  Assert.IsTrue(Checked > 500);
  Assert.AreEqual(0, Mismatches, 'SDF must match analytic evaluation everywhere > 0.6 mm from edge');

  // 7. Grid2D cross
  Mask := CreateDefaultMaskSpec(mmStandaloneZ, 40.0);
  Mask.ShapeKind := mskGrid2D;
  Mask.Polarity := mpApertureCutout;
  Mask.GridNu := 32;
  Mask.GridNv := 32;
  Mask.GridHalfExtentMm := 40.0;
  TotalCells := Mask.GridNu * Mask.GridNv;
  SetLength(Mask.GridOpen, TotalCells);
  for GridIy := 0 to Mask.GridNv - 1 do
    for GridIx := 0 to Mask.GridNu - 1 do
    begin
      if (Abs(GridIx - 15.5) <= 4.0) or (Abs(GridIy - 15.5) <= 4.0) then
        Mask.GridOpen[GridIy * Mask.GridNu + GridIx] := 1
      else
        Mask.GridOpen[GridIy * Mask.GridNu + GridIx] := 0;
    end;
  Compiled := CompileMaskToSdf(Mask, 0, False, MASK_SDF_RES);
  Assert.IsTrue(IsCompiledMaskOpen(Compiled, 0.0, 0.0));
  Assert.IsTrue(IsCompiledMaskOpen(Compiled, 25.0, 0.0));
  Assert.IsFalse(IsCompiledMaskOpen(Compiled, 25.0, 25.0));
end;

procedure TMaskDesignTests.TestMaskMachinabilityAndMarchingSquares;
var
  SlitKnots: TArray<TMaskSlitKnot>;
  PolarKnots: TArray<TMaskPolarKnot>;
  Mask: TMaskSpec;
  Loops: TArray<TMaskLoop2D>;
  Ix, Iy, Inter, UnionCnt: Integer;
  U, V, IoU: Double;
  GOpen, POpen: Boolean;
begin
  SetLength(SlitKnots, 3);
  SlitKnots[0].U := -20.0; SlitKnots[0].VMin := -0.2; SlitKnots[0].VMax := 0.2;
  SlitKnots[1].U := 0.0;   SlitKnots[1].VMin := -60.0; SlitKnots[1].VMax := 60.0;
  SlitKnots[2].U := 20.0;  SlitKnots[2].VMin := -1.5; SlitKnots[2].VMax := 1.5;
  EnforceSlitMachinability(SlitKnots, 50.0, 2.0, 2.0, True);
  Assert.IsTrue((SlitKnots[0].VMax - SlitKnots[0].VMin) < 1e-6, 'Sub-minimum slit must snap cleanly to closed (0)');
  Assert.IsTrue((SlitKnots[1].VMax - SlitKnots[1].VMin) <= 2.0 * 48.0 + 1e-6, 'Slit must clamp inside OuterRadius - FrameMargin');
  Assert.IsTrue((SlitKnots[2].VMax - SlitKnots[2].VMin) >= 2.0 - 1e-6, 'Valid slit must satisfy >= MinFeatureWidthMm');

  SetLength(PolarKnots, 2);
  PolarKnots[0].R := 5.0;  PolarKnots[0].OpenAngleDeg := 1.0;
  PolarKnots[1].R := 45.0; PolarKnots[1].OpenAngleDeg := 200.0;
  EnforcePolarMachinability(PolarKnots, 2, 50.0, 2.0, 2.0);
  Assert.IsTrue(PolarKnots[0].OpenAngleDeg >= 0.0);
  Assert.IsTrue(PolarKnots[1].OpenAngleDeg <= 180.0 - 1.0);

  // Marching Squares contour extraction on Grid2D disk
  Mask := CreateDefaultMaskSpec(mmStandaloneZ, 40.0);
  Mask.ShapeKind := mskGrid2D;
  Mask.Polarity := mpApertureCutout;
  Mask.GridNu := 48;
  Mask.GridNv := 48;
  Mask.GridHalfExtentMm := 40.0;
  SetLength(Mask.GridOpen, 48 * 48);
  for Iy := 0 to 47 do
  begin
    V := -40.0 + (Iy + 0.5) * (80.0 / 48.0);
    for Ix := 0 to 47 do
    begin
      U := -40.0 + (Ix + 0.5) * (80.0 / 48.0);
      if (U * U + V * V) <= Sqr(22.0) then
        Mask.GridOpen[Iy * 48 + Ix] := 1
      else
        Mask.GridOpen[Iy * 48 + Ix] := 0;
    end;
  end;

  Loops := ExtractMaskContours2D(Mask);
  Assert.IsTrue(Length(Loops) >= 1, 'Expected at least 1 contour loop from Marching Squares');
  Assert.IsTrue(Length(Loops[0]) >= 12, 'Expected smooth closed polygon loop');

  Inter := 0;
  UnionCnt := 0;
  for Iy := 0 to 47 do
  begin
    V := -38.0 + 76.0 * Iy / 47.0;
    for Ix := 0 to 47 do
    begin
      U := -38.0 + 76.0 * Ix / 47.0;
      GOpen := IsMaskPointOpenAnalytic(Mask, U, V);
      POpen := PointInPolygonEvenOdd(Loops, U, V);
      if GOpen or POpen then
      begin
        Inc(UnionCnt);
        if GOpen and POpen then
          Inc(Inter);
      end;
    end;
  end;
  Assert.IsTrue(UnionCnt > 0);
  IoU := Inter / UnionCnt;
  Assert.IsTrue(IoU >= 0.96, Format('Expected Marching Squares IoU >= 0.96, got %.4f', [IoU]));
end;

procedure TMaskDesignTests.TestMaskCadDxfSvgCsvExportAndImportRoundTrip;
var
  TempDir, DxfPath, SvgPath, CsvPath, ErrMsg, DxfText, SvgText: string;
  Orig, Imp: TMaskSpec;
  COrig, CImp: TCompiledMask;
  Sum: TMaskExportSummary;
  Fmt: string;
  Paths: array[0..2] of string;
  Ix, Iy, Agree, Total: Integer;
  U, V: Double;
begin
  TempDir := TPath.Combine(TPath.GetTempPath, 'pvdcalc_maskcad_' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(TempDir);
  try
    Orig := CreateDefaultMaskSpec(mmShutter, 50.0);
    Orig.Name := 'Butterfly Test';
    Orig.ShapeKind := mskPolarProfile;
    Orig.Polarity := mpApertureCutout;
    Orig.PolarNumSectors := 2;
    Orig.PolarPhaseDeg := 0.0;
    SetLength(Orig.PolarKnots, 3);
    Orig.PolarKnots[0].R := 6.0;  Orig.PolarKnots[0].OpenAngleDeg := 100.0;
    Orig.PolarKnots[1].R := 25.0; Orig.PolarKnots[1].OpenAngleDeg := 70.0;
    Orig.PolarKnots[2].R := 44.0; Orig.PolarKnots[2].OpenAngleDeg := 45.0;
    Orig.CadMount.FlangeMarginMm := 12.0;
    Orig.CadMount.BoltCount := 6;
    Orig.CadMount.BoltCircleRadiusMm := 56.0;
    Orig.CadMount.BoltHoleDiameterMm := 4.0;
    Orig.CadMount.AlignmentNotch := True;

    DxfPath := TPath.Combine(TempDir, 'mask.dxf');
    SvgPath := TPath.Combine(TempDir, 'mask.svg');
    CsvPath := TPath.Combine(TempDir, 'mask.csv');
    Sum := Default(TMaskExportSummary);
    Sum.MaskName := Orig.Name;
    Sum.MountLabel := 'Shutter z=40 mm';
    Sum.ZMm := 40.0;
    Sum.VerifiedPvPct := 0.35;
    Sum.TransmissionPct := 42.1;

    ExportMaskToDxf(Orig, DxfPath);
    ExportMaskToSvg(Orig, SvgPath, Sum);
    ExportMaskToCsv(Orig, CsvPath);

    DxfText := TFile.ReadAllText(DxfPath, TEncoding.UTF8);
    Assert.IsTrue(Pos('MASK_CONTOUR', DxfText) > 0);
    Assert.IsTrue(Pos('OUTER_RING', DxfText) > 0);
    Assert.IsTrue(Pos('MOUNT_HOLES', DxfText) > 0);
    Assert.IsTrue(Pos('REFERENCE', DxfText) > 0);
    Assert.IsTrue(Pos('POLYLINE', DxfText) > 0);
    Assert.IsTrue(Pos('SEQEND', DxfText) > 0);

    SvgText := TFile.ReadAllText(SvgPath, TEncoding.UTF8);
    Assert.IsTrue(Pos('mm"', SvgText) > 0);
    Assert.IsTrue(Pos('evenodd', SvgText) > 0);

    COrig := CompileMaskToSdf(Orig, 0, False, MASK_SDF_RES);
    Paths[0] := DxfPath;
    Paths[1] := SvgPath;
    Paths[2] := CsvPath;
    for Fmt in Paths do
    begin
      Imp := CreateDefaultMaskSpec(mmShutter, 50.0);
      Assert.IsTrue(ImportMaskFromFile(Fmt, Imp, ErrMsg), 'Failed to import ' + Fmt + ': ' + ErrMsg);
      CImp := CompileMaskToSdf(Imp, 0, False, MASK_SDF_RES);
      Agree := 0;
      Total := 0;
      for Iy := 0 to 63 do
      begin
        V := -48.0 + 96.0 * Iy / 63.0;
        for Ix := 0 to 63 do
        begin
          U := -48.0 + 96.0 * Ix / 63.0;
          if (U * U + V * V) > Sqr(48.0) then
            Continue;
          Inc(Total);
          if IsCompiledMaskOpen(COrig, U, V) = IsCompiledMaskOpen(CImp, U, V) then
            Inc(Agree);
        end;
      end;
      Assert.IsTrue(Total > 1000);
      Assert.IsTrue((Agree / Total) >= 0.98,
        Format('CAD round-trip mismatch for %s: %.4f', [ExtractFileExt(Fmt), Agree / Total]));
    end;
  finally
    if TDirectory.Exists(TempDir) then
      TDirectory.Delete(TempDir, True);
  end;
end;

procedure TMaskDesignTests.TestMaskCadMalformedImportsFailGracefully;
var
  TempDir, BadCsv, EmptySvg, BadDxf, ErrMsg: string;
  Mask: TMaskSpec;
begin
  TempDir := TPath.Combine(TPath.GetTempPath, 'pvdcalc_maskbad_' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(TempDir);
  try
    Mask := CreateDefaultMaskSpec(mmShutter, 50.0);
    Assert.IsFalse(ImportMaskFromFile(TPath.Combine(TempDir, 'nonexistent.dxf'), Mask, ErrMsg));
    Assert.IsTrue(ErrMsg <> '');

    BadCsv := TPath.Combine(TempDir, 'bad.csv');
    TFile.WriteAllText(BadCsv, 'hello,world'#13#10'not,numbers', TEncoding.UTF8);
    Assert.IsFalse(ImportMaskFromFile(BadCsv, Mask, ErrMsg));
    Assert.IsTrue(ErrMsg <> '');

    EmptySvg := TPath.Combine(TempDir, 'empty.svg');
    TFile.WriteAllText(EmptySvg, '<svg xmlns="http://www.w3.org/2000/svg"></svg>', TEncoding.UTF8);
    Assert.IsFalse(ImportMaskFromFile(EmptySvg, Mask, ErrMsg));
    Assert.IsTrue(ErrMsg <> '');

    BadDxf := TPath.Combine(TempDir, 'bad.dxf');
    TFile.WriteAllText(BadDxf, '0'#13#10'EOF', TEncoding.UTF8);
    Assert.IsFalse(ImportMaskFromFile(BadDxf, Mask, ErrMsg));
    Assert.IsTrue(ErrMsg <> '');
  finally
    if TDirectory.Exists(TempDir) then
      TDirectory.Delete(TempDir, True);
  end;
end;

procedure TMaskDesignTests.TestCpuMaskRayTracingMountsAndSignConventions;
var
  Geom: TChamberGeometry;
  Src: TSourcePose;
  Mask: TMaskSpec;
  Compiled: TCompiledMask;
  Orig, AxU, AxV, Norm: TVec3;
  Hit: TGeometryHit;
begin
  Geom := Default(TChamberGeometry);
  Geom.ChamberRadiusMm := 300.0;
  Geom.ChamberHeightMm := 350.0;
  Geom.ShutterOpen := True;
  Geom.ShutterZMm := 40.0;
  Geom.ShutterModel := shmRotaryAperture;
  Geom.ShutterDiskRadiusMm := 300.0;
  Geom.ShutterApertureRadiusMm := 60.0;
  Geom.CarouselEnabled := True;
  Geom.CarouselOrbitRadiusMm := 200.0;
  Geom.ChimneyEnabled := True;
  Geom.ChimneyRadiusMm := 60.0;
  Geom.ChimneyHeightMm := 50.0;
  Geom.SubstrateWidthXMm := 50.0;
  Geom.SubstrateWidthYMm := 50.0;

  Src := Default(TSourcePose);
  Src.CenterXMm := 0.0;
  Src.CenterYMm := 0.0;
  Src.LiftZMm := 120.0;
  Src.TargetRadiusMm := 50.8;

  // Tilted/source-local chimney mask: +ZOffsetMm moves toward target (Z=120), +v aligns with +Y
  Mask := CreateDefaultMaskSpec(mmSourceChimney, 55.0);
  Mask.ZOffsetMm := 10.0;
  Compiled := CompileMaskToSdf(Mask, 0, False, 64);
  Assert.IsTrue(ResolveCompiledMaskPlane(Geom, [Src], Compiled, 0.0, 0.0, Orig, AxU, AxV, Norm));
  Assert.AreEqual(80.0, Orig.Z, 1.0e-6, '+ZOffsetMm must move mask 10 mm closer to target from z=70 to z=80');
  Assert.AreEqual(1.0, AxU.X, 1.0e-6);
  Assert.AreEqual(1.0, AxV.Y, 1.0e-6, '+v must align with +Y at zero tilt');

  // Vertical movable chimney mask: +ZOffsetMm moves upward toward target
  Src.HasChimneyOverride := True;
  Src.ChimneyEnabled := True;
  Src.ChimneyRadiusMm := 60.0;
  Src.ChimneyHeightMm := 200.0;
  Src.ChimneyBottomZMm := 55.0;
  Mask.ZOffsetMm := 10.0;
  Compiled := CompileMaskToSdf(Mask, 0, False, 64);
  Assert.IsTrue(ResolveCompiledMaskPlane(Geom, [Src], Compiled, 0.0, 0.0, Orig, AxU, AxV, Norm));
  Assert.AreEqual(65.0, Orig.Z, 1.0e-6, 'Vertical chimney +ZOffsetMm must move upward from z=55 to z=65');

  // Rotary shutter mask follows ShutterAngleRad
  Mask := CreateDefaultMaskSpec(mmShutter, 55.0);
  Mask.ZOffsetMm := 5.0;
  Compiled := CompileMaskToSdf(Mask, 0, False, 64);
  Assert.IsTrue(ResolveCompiledMaskPlane(Geom, [Src], Compiled, 0.5 * Pi, 0.0, Orig, AxU, AxV, Norm));
  Assert.AreEqual(0.0, Orig.X, 1.0e-6);
  Assert.AreEqual(200.0, Orig.Y, 1.0e-6);
  Assert.AreEqual(45.0, Orig.Z, 1.0e-6);

  // Standalone Z with TrackHolderOrbit=True rotates origin & axes with HolderAngleRad
  Mask := CreateDefaultMaskSpec(mmStandaloneZ, 50.0);
  Mask.ZMm := 35.0;
  Mask.TrackHolderOrbit := True;
  Compiled := CompileMaskToSdf(Mask, 0, False, 64);
  Assert.IsTrue(ResolveCompiledMaskPlane(Geom, [Src], Compiled, 0.0, 0.5 * Pi, Orig, AxU, AxV, Norm));
  Assert.AreEqual(0.0, Orig.X, 1.0e-6);
  Assert.AreEqual(200.0, Orig.Y, 1.0e-6);
  Assert.AreEqual(35.0, Orig.Z, 1.0e-6);
  Assert.AreEqual(1.0, AxU.Y, 1.0e-6, 'TrackHolderOrbit +u must rotate radially');

  // Ray blocking test on standard shutter mask blocking u < 0
  Geom.CarouselEnabled := False;
  Geom.ShutterModel := shmStandard;
  Geom.ShutterOpen := True;
  Src.HasChimneyOverride := False;
  Mask := CreateDefaultMaskSpec(mmShutter, 60.0);
  Mask.ShapeKind := mskSlitProfile;
  Mask.Polarity := mpApertureCutout;
  SetLength(Mask.SlitKnots, 2);
  Mask.SlitKnots[0].U := 0.0;  Mask.SlitKnots[0].VMin := -50.0; Mask.SlitKnots[0].VMax := 50.0;
  Mask.SlitKnots[1].U := 55.0; Mask.SlitKnots[1].VMin := -50.0; Mask.SlitKnots[1].VMax := 50.0;
  Geom.Masks := CompileMasksForGeometry(Geom, [Src], [Mask]);

  Hit := TraceRayChamberEx(Geom, Src, [Src], TVec3.Create(-10.0, 0.0, 100.0),
    TVec3.Create(0.0, 0.0, -1.0), 0.0, False, 0.0, 0.0);
  Assert.AreEqual(Ord(ghMask), Ord(Hit.Kind), 'Ray at u=-10 must hit opaque mask');

  Hit := TraceRayChamberEx(Geom, Src, [Src], TVec3.Create(10.0, 0.0, 100.0),
    TVec3.Create(0.0, 0.0, -1.0), 0.0, False, 0.0, 0.0);
  Assert.AreEqual(Ord(ghSubstrate), Ord(Hit.Kind), 'Ray at u=+10 must pass open mask to substrate');
end;

procedure TMaskDesignTests.TestCpuSequentialColocatedChimneyIsolation;
var
  Cfg: TTransportConfig;
  WMat, B4CMat: TMaterialEntry;
  Mask0: TMaskSpec;
  Res: TTransportResult;
  Ix, Iy: Integer;
  SumWLeft, SumWRight, SumBLeft, SumBRight: Double;
begin
  WMat := LoadMat('W');
  B4CMat := LoadMat('B4C');
  Cfg := Default(TTransportConfig);
  Cfg.Geometry.ChamberRadiusMm := 225.0;
  Cfg.Geometry.ChamberHeightMm := 350.0;
  Cfg.Geometry.ShutterOpen := True;
  Cfg.Geometry.ShutterZMm := 55.0;
  Cfg.Geometry.ChimneyEnabled := True;
  Cfg.Geometry.ChimneyRadiusMm := 62.0;
  Cfg.Geometry.ChimneyHeightMm := 70.0;
  Cfg.Geometry.SubstrateWidthXMm := 40.0;
  Cfg.Geometry.SubstrateWidthYMm := 40.0;
  Cfg.SourceMode := srmSequential;
  Cfg.Sources := [MakeTestSource(WMat, 0.0, 0.0, 100.0), MakeTestSource(B4CMat, 0.0, 0.0, 100.0)];
  Cfg.SubstrateMotion := smStatic;
  Cfg.StaticFilterMode := sfmOff;
  Cfg.PressureArPa := 0.0;
  Cfg.GasTempK := 300.0;
  Cfg.GridNx := 20;
  Cfg.GridNy := 20;
  Cfg.NumParticles := 40000;
  Cfg.DepositionTimeSec := 10.0;
  Cfg.Seed := 42;
  Cfg.NumThreads := 2;

  Mask0 := CreateDefaultMaskSpec(mmSourceChimney, 62.0);
  Mask0.SourceIndex := 0;
  Mask0.ShapeKind := mskSlitProfile;
  Mask0.Polarity := mpApertureCutout;
  SetLength(Mask0.SlitKnots, 2);
  Mask0.SlitKnots[0].U := 5.0;  Mask0.SlitKnots[0].VMin := -55.0; Mask0.SlitKnots[0].VMax := 55.0;
  Mask0.SlitKnots[1].U := 55.0; Mask0.SlitKnots[1].VMin := -55.0; Mask0.SlitKnots[1].VMax := 55.0;
  Cfg.Geometry.Masks := CompileMasksForGeometry(Cfg.Geometry, [Cfg.Sources[0].Pose, Cfg.Sources[1].Pose], [Mask0]);

  Res := RunTransportMC(Cfg);
  SumWLeft := 0.0; SumWRight := 0.0;
  SumBLeft := 0.0; SumBRight := 0.0;
  for Iy := 0 to 19 do
    for Ix := 0 to 19 do
    begin
      if Ix < 8 then
      begin
        SumWLeft := SumWLeft + Res.SourceThicknessAngstrom[0][Iy * 20 + Ix];
        SumBLeft := SumBLeft + Res.SourceThicknessAngstrom[1][Iy * 20 + Ix];
      end
      else if Ix >= 12 then
      begin
        SumWRight := SumWRight + Res.SourceThicknessAngstrom[0][Iy * 20 + Ix];
        SumBRight := SumBRight + Res.SourceThicknessAngstrom[1][Iy * 20 + Ix];
      end;
    end;
  Assert.IsTrue(SumWRight > 0.0);
  Assert.IsTrue(SumWLeft < SumWRight * 0.25, 'Source 0 chimney mask must block left side of Source 0');
  Assert.IsTrue((SumBLeft > 0.0) and (Abs(SumBLeft - SumBRight) / SumBRight < 0.15),
    'Source 0 chimney mask must NOT block colocated Source 1 in srmSequential');
end;

procedure TMaskDesignTests.TestCpuStaticMaskDisablesAxisymmetricAndSmoothing;
var
  Cfg: TTransportConfig;
  SiMat: TMaterialEntry;
  Mask: TMaskSpec;
  Res: TTransportResult;
  Ix, Iy: Integer;
  SumLeft, SumRight: Double;
begin
  SiMat := LoadMat('Si');
  Cfg := Default(TTransportConfig);
  Cfg.Geometry.ChamberRadiusMm := 225.0;
  Cfg.Geometry.ChamberHeightMm := 350.0;
  Cfg.Geometry.ShutterOpen := True;
  Cfg.Geometry.ShutterZMm := 30.0;
  Cfg.Geometry.SubstrateWidthXMm := 40.0;
  Cfg.Geometry.SubstrateWidthYMm := 40.0;
  Cfg.SourceMode := srmSequential;
  Cfg.Sources := [MakeTestSource(SiMat, 0.0, 0.0, 100.0)];
  Cfg.SubstrateMotion := smStatic;
  Cfg.StaticFilterMode := sfmBoth;
  Cfg.PressureArPa := 0.0;
  Cfg.GasTempK := 300.0;
  Cfg.GridNx := 20;
  Cfg.GridNy := 20;
  Cfg.NumParticles := 40000;
  Cfg.DepositionTimeSec := 10.0;
  Cfg.Seed := 77;
  Cfg.NumThreads := 2;

  Mask := CreateDefaultMaskSpec(mmShutter, 60.0);
  Mask.BlockOutsideOuterRadius := True;
  Mask.ShapeKind := mskSlitProfile;
  SetLength(Mask.SlitKnots, 2);
  Mask.SlitKnots[0].U := 4.0;  Mask.SlitKnots[0].VMin := -55.0; Mask.SlitKnots[0].VMax := 55.0;
  Mask.SlitKnots[1].U := 55.0; Mask.SlitKnots[1].VMin := -55.0; Mask.SlitKnots[1].VMax := 55.0;
  Cfg.Geometry.Masks := CompileMasksForGeometry(Cfg.Geometry, [Cfg.Sources[0].Pose], [Mask]);

  Assert.IsFalse(IsAxisymmetricStaticBatch(Cfg.Geometry, [Cfg.Sources[0].Pose]),
    'Enabled mask must disable IsAxisymmetricStaticBatch');

  Res := RunTransportMC(Cfg);
  SumLeft := 0.0; SumRight := 0.0;
  for Iy := 0 to 19 do
    for Ix := 0 to 19 do
    begin
      if Ix < 6 then
        SumLeft := SumLeft + Res.ThicknessAngstrom[Iy * 20 + Ix]
      else if Ix >= 14 then
        SumRight := SumRight + Res.ThicknessAngstrom[Iy * 20 + Ix];
    end;
  Assert.IsTrue(SumRight > 0.0);
  Assert.IsTrue(SumLeft < SumRight * 0.05,
    'Static mask under sfmBoth must stay sharply blocked on left side without azimuthal averaging');
end;

procedure TMaskDesignTests.TestCpuMaskCrossingReplayIdentityInGas;
var
  CfgBlock, CfgRec: TTransportConfig;
  SiMat: TMaterialEntry;
  Mask: TMaskSpec;
  Compiled: TCompiledMask;
  ResBlock, ResRec: TTransportResult;
  ReplayGrid: TArray<Double>;
  I, C, Ix, Iy, MultiCrossCount, ZeroCrossCount, CrossCnt, SrcIdx, Flags, MIdx: Integer;
  Survive: Boolean;
  Px, Py, SumSq, SumRef, RelRmse: Double;
begin
  SiMat := LoadMat('Si');
  CfgBlock := Default(TTransportConfig);
  CfgBlock.Geometry.ChamberRadiusMm := 225.0;
  CfgBlock.Geometry.ChamberHeightMm := 350.0;
  CfgBlock.Geometry.ShutterOpen := True;
  CfgBlock.Geometry.ShutterZMm := 40.0;
  CfgBlock.Geometry.SubstrateWidthXMm := 50.0;
  CfgBlock.Geometry.SubstrateWidthYMm := 50.0;
  CfgBlock.SourceMode := srmSequential;
  CfgBlock.Sources := [MakeTestSource(SiMat, 0.0, 0.0, 100.0)];
  CfgBlock.SubstrateMotion := smStatic;
  CfgBlock.StaticFilterMode := sfmOff;
  CfgBlock.PressureArPa := MTorrToPa(2.0);
  CfgBlock.GasTempK := 300.0;
  CfgBlock.RarefactionAlpha := 0.0;
  CfgBlock.GridNx := 16;
  CfgBlock.GridNy := 16;
  CfgBlock.NumParticles := 120000;
  CfgBlock.DepositionTimeSec := 10.0;
  CfgBlock.Seed := 12345;
  CfgBlock.NumThreads := 2;

  Mask := CreateDefaultMaskSpec(mmShutter, 45.0);
  Mask.BlockOutsideOuterRadius := False;
  Mask.ShapeKind := mskSlitProfile;
  Mask.Polarity := mpApertureCutout;
  SetLength(Mask.SlitKnots, 3);
  Mask.SlitKnots[0].U := -35.0; Mask.SlitKnots[0].VMin := -12.0; Mask.SlitKnots[0].VMax := 12.0;
  Mask.SlitKnots[1].U := 0.0;   Mask.SlitKnots[1].VMin := -22.0; Mask.SlitKnots[1].VMax := 22.0;
  Mask.SlitKnots[2].U := 35.0;  Mask.SlitKnots[2].VMin := -12.0; Mask.SlitKnots[2].VMax := 12.0;

  CfgRec := CfgBlock;
  CfgBlock.Geometry.Masks := CompileMasksForGeometry(CfgBlock.Geometry, [CfgBlock.Sources[0].Pose], [Mask]);
  CfgRec.Geometry.Masks := CompileMasksForGeometry(CfgRec.Geometry, [CfgRec.Sources[0].Pose], [Mask], [0]);
  CfgRec.RecordMaskPackets := True;

  ResBlock := RunTransportMC(CfgBlock);
  ResRec := RunTransportMC(CfgRec);
  Assert.IsTrue(Length(ResRec.MaskPackets) > 1000, 'Expected substantial mask crossing packets recorded');

  Compiled := CompileMaskToSdf(Mask, 0, False, MASK_SDF_RES);
  SetLength(ReplayGrid, 16 * 16);
  MultiCrossCount := 0;
  ZeroCrossCount := 0;
  for I := 0 to High(ResRec.MaskPackets) do
  begin
    UnpackMaskHitPacketMeta(ResRec.MaskPackets[I].Meta, SrcIdx, CrossCnt, Flags);
    if CrossCnt = 0 then Inc(ZeroCrossCount);
    if CrossCnt >= 2 then Inc(MultiCrossCount);
    Survive := True;
    for C := 0 to CrossCnt - 1 do
    begin
      MIdx := UnpackMaskIndex(ResRec.MaskPackets[I].PackedMaskIdx, C);
      if (MIdx = 0) and (not IsCompiledMaskOpen(Compiled, ResRec.MaskPackets[I].U[C], ResRec.MaskPackets[I].V[C])) then
      begin
        Survive := False;
        Break;
      end;
    end;
    if Survive then
    begin
      Px := ResRec.MaskPackets[I].SubX;
      Py := ResRec.MaskPackets[I].SubY;
      Ix := Floor((Px + 25.0) * (16.0 / 50.0));
      Iy := Floor((Py + 25.0) * (16.0 / 50.0));
      if (Ix >= 0) and (Ix < 16) and (Iy >= 0) and (Iy < 16) then
        ReplayGrid[Iy * 16 + Ix] := ReplayGrid[Iy * 16 + Ix] + ResRec.MaskPackets[I].WeightA;
    end;
  end;

  Assert.IsTrue(ZeroCrossCount > 0, 'Expected some bypass packets with CrossCount=0 when OuterRadius=45 mm');
  Px := 0.0;
  Py := 0.0;
  for I := 0 to High(ReplayGrid) do
  begin
    Px := Px + ReplayGrid[I];
    Py := Py + ResBlock.ThicknessAngstrom[I];
  end;
  Assert.IsTrue(Py > 0.0);
  Assert.IsTrue(Abs(Px - Py) / Py < 0.03,
    Format('Expected total replayed thickness to match forward MC (sumReplay=%.3f, sumBlock=%.3f, diff=%.2f%%)',
      [Px, Py, 100.0 * Abs(Px - Py) / Py]));

  // Compare 4x4 coarse-binned maps so Poisson shot noise per bin is small
  SumSq := 0.0;
  SumRef := 0.0;
  for Iy := 0 to 3 do
    for Ix := 0 to 3 do
    begin
      Px := 0.0;
      Py := 0.0;
      for C := 0 to 3 do
        for SrcIdx := 0 to 3 do
        begin
          I := (Iy * 4 + C) * 16 + (Ix * 4 + SrcIdx);
          Px := Px + ReplayGrid[I];
          Py := Py + ResBlock.ThicknessAngstrom[I];
        end;
      SumSq := SumSq + Sqr(Px - Py);
      SumRef := SumRef + Sqr(Py);
    end;
  Assert.IsTrue(SumRef > 0.0);
  RelRmse := 100.0 * Sqrt(SumSq / SumRef);
  Assert.IsTrue(RelRmse < 8.0,
    Format('Expected coarse 4x4 recorded-trajectory replay to match direct forward MC in 2 mTorr Ar (RelRMSE=%.2f%%, multi=%d, zero=%d)',
      [RelRmse, MultiCrossCount, ZeroCrossCount]));
end;

procedure TMaskDesignTests.TestGpuMaskForwardAndRecordingParity;
var
  Adapter, Err: string;
  Gpu: TGpuTransportEvaluator;
  SiMat: TMaterialEntry;
  CfgBlock, CfgRec: TTransportConfig;
  Mask: TMaskSpec;
  CpuRes, GpuRes, CpuRec, GpuRec: TTransportResult;
  I: Integer;
  SumCpu, SumGpu, SumCpuRec, SumGpuRec: Double;
begin
  if not TGpuTransportEvaluator.Available(Adapter, Err) then
    Exit;

  SiMat := LoadMat('Si');
  CfgBlock := Default(TTransportConfig);
  CfgBlock.Geometry.ChamberRadiusMm := 225.0;
  CfgBlock.Geometry.ChamberHeightMm := 350.0;
  CfgBlock.Geometry.ShutterOpen := True;
  CfgBlock.Geometry.ShutterZMm := 40.0;
  CfgBlock.Geometry.SubstrateWidthXMm := 50.0;
  CfgBlock.Geometry.SubstrateWidthYMm := 50.0;
  CfgBlock.SourceMode := srmSequential;
  CfgBlock.Sources := [MakeTestSource(SiMat, 0.0, 0.0, 100.0)];
  CfgBlock.SubstrateMotion := smStatic;
  CfgBlock.StaticFilterMode := sfmOff;
  CfgBlock.PressureArPa := MTorrToPa(2.0);
  CfgBlock.GasTempK := 300.0;
  CfgBlock.RarefactionAlpha := 0.0;
  CfgBlock.GridNx := 16;
  CfgBlock.GridNy := 16;
  CfgBlock.NumParticles := 200000;
  CfgBlock.DepositionTimeSec := 10.0;
  CfgBlock.Seed := 999;
  CfgBlock.NumThreads := 4;

  Mask := CreateDefaultMaskSpec(mmShutter, 48.0);
  Mask.BlockOutsideOuterRadius := True;
  Mask.ShapeKind := mskSlitProfile;
  SetLength(Mask.SlitKnots, 3);
  Mask.SlitKnots[0].U := -35.0; Mask.SlitKnots[0].VMin := -10.0; Mask.SlitKnots[0].VMax := 10.0;
  Mask.SlitKnots[1].U := 0.0;   Mask.SlitKnots[1].VMin := -20.0; Mask.SlitKnots[1].VMax := 20.0;
  Mask.SlitKnots[2].U := 35.0;  Mask.SlitKnots[2].VMin := -10.0; Mask.SlitKnots[2].VMax := 10.0;

  CfgRec := CfgBlock;
  CfgBlock.Geometry.Masks := CompileMasksForGeometry(CfgBlock.Geometry, [CfgBlock.Sources[0].Pose], [Mask]);
  CfgRec.Geometry.Masks := CompileMasksForGeometry(CfgRec.Geometry, [CfgRec.Sources[0].Pose], [Mask], [0]);
  CfgRec.RecordMaskPackets := True;

  Gpu := TGpuTransportEvaluator.Create;
  try
    CpuRes := RunTransportMC(CfgBlock);
    GpuRes := Gpu.RunTransport(CfgBlock);
    SumCpu := 0.0; SumGpu := 0.0;
    for I := 0 to High(CpuRes.ThicknessAngstrom) do
    begin
      SumCpu := SumCpu + CpuRes.ThicknessAngstrom[I];
      SumGpu := SumGpu + GpuRes.ThicknessAngstrom[I];
    end;
    Assert.IsTrue(SumCpu > 0.0);
    Assert.IsTrue(Abs(SumGpu - SumCpu) / SumCpu < 0.05,
      Format('GPU vs CPU forward masked total mismatch: cpu=%.2f gpu=%.2f', [SumCpu, SumGpu]));

    CpuRec := RunTransportMC(CfgRec);
    GpuRec := Gpu.RunTransport(CfgRec);
    Assert.IsTrue(Length(GpuRec.MaskPackets) > 1000, 'Expected GPU MaskPackets recorded');
    SumCpuRec := 0.0; SumGpuRec := 0.0;
    for I := 0 to High(CpuRec.MaskPackets) do
      SumCpuRec := SumCpuRec + CpuRec.MaskPackets[I].WeightA;
    for I := 0 to High(GpuRec.MaskPackets) do
      SumGpuRec := SumGpuRec + GpuRec.MaskPackets[I].WeightA;
    Assert.IsTrue(SumCpuRec > 0.0);
    Assert.IsTrue(Abs(SumGpuRec - SumCpuRec) / SumCpuRec < 0.05,
      Format('GPU vs CPU recorded MaskPackets total weight mismatch: cpu=%.2f gpu=%.2f', [SumCpuRec, SumGpuRec]));
  finally
    Gpu.Free;
  end;
end;

procedure TMaskDesignTests.TestProjectIoMasksRoundTripAndBackwardCompat;
var
  DemosDir, TempPath: string;
  DemoFiles: TArray<string>;
  Proj, Loaded: TPvdProject;
  Obj: TJSONObject;
  Errs: TArray<string>;
  M0, M1, M2: TMaskSpec;
  F: string;
  I: Integer;
begin
  // 1. All existing v1 demo files load cleanly with empty Masks
  DemosDir := ResolveDataDemosDir;
  DemoFiles := TDirectory.GetFiles(DemosDir, '*.pvdx');
  Assert.IsTrue(Length(DemoFiles) >= 1, 'Expected demo .pvdx files');
  for F in DemoFiles do
  begin
    Proj := LoadProjectFromFile(F);
    Assert.AreEqual(0, Integer(Length(Proj.Masks)), 'Legacy demo must have 0 masks: ' + ExtractFileName(F));
    Assert.IsTrue(ValidateProject(Proj, Errs), 'Legacy demo must validate: ' + ExtractFileName(F));
  end;

  // 2. Round-trip 3 masks + MaskDesign settings through JSON and file
  Proj := CreateDefaultAdsProject;
  M0 := CreateDefaultMaskSpec(mmShutter, 55.0);
  M0.Id := 'sh_0';
  M0.Name := 'Shutter Slit';
  M0.ShapeKind := mskSlitProfile;
  SetLength(M0.SlitKnots, 3);
  M0.SlitKnots[0].U := -30; M0.SlitKnots[0].VMin := -8;  M0.SlitKnots[0].VMax := 8;
  M0.SlitKnots[1].U := 0;   M0.SlitKnots[1].VMin := -18; M0.SlitKnots[1].VMax := 18;
  M0.SlitKnots[2].U := 30;  M0.SlitKnots[2].VMin := -8;  M0.SlitKnots[2].VMax := 8;

  M1 := CreateDefaultMaskSpec(mmSourceChimney, 50.0);
  M1.Id := 'ch_0';
  M1.Name := 'Chimney Polar Blocker';
  M1.SourceIndex := 0;
  M1.Polarity := mpShadowBlocker;
  M1.NumStruts := 3;
  M1.StrutWidthMm := 2.5;
  M1.ShapeKind := mskPolarProfile;
  M1.PolarNumSectors := 2;
  SetLength(M1.PolarKnots, 2);
  M1.PolarKnots[0].R := 5;  M1.PolarKnots[0].OpenAngleDeg := 60;
  M1.PolarKnots[1].R := 45; M1.PolarKnots[1].OpenAngleDeg := 40;
  M1.CadMount.BoltCount := 6;
  M1.CadMount.BoltCircleRadiusMm := 54;

  M2 := CreateDefaultMaskSpec(mmStandaloneZ, 40.0);
  M2.Id := 'st_0';
  M2.Name := 'Standalone Grid2D';
  M2.ZMm := 32.0;
  M2.ShapeKind := mskGrid2D;
  M2.GridNu := 8;
  M2.GridNv := 8;
  M2.GridHalfExtentMm := 40.0;
  SetLength(M2.GridOpen, 64);
  for I := 0 to 63 do
    M2.GridOpen[I] := Byte(I and 1);

  Proj.Masks := [M0, M1, M2];
  Proj.MaskDesign.Mount := mmSourceChimney;
  Proj.MaskDesign.MinFeatureWidthMm := 1.25;
  Proj.MaskDesign.Target.TargetKind := mtkLinear1D;
  Proj.MaskDesign.Target.Axis1D := mtaY;
  Proj.MaskDesign.Target.LinearSlopePerMm := 0.015;

  Assert.IsTrue(ValidateProject(Proj, Errs), 'Valid masked project must pass ValidateProject');

  Obj := ProjectToJsonObject(Proj);
  try
    Loaded := LoadProjectFromJsonObject(Obj);
  finally
    Obj.Free;
  end;
  Assert.AreEqual(3, Integer(Length(Loaded.Masks)));
  Assert.AreEqual('Shutter Slit', Loaded.Masks[0].Name);
  Assert.AreEqual(3, Integer(Length(Loaded.Masks[0].SlitKnots)));
  Assert.AreEqual(Ord(mpShadowBlocker), Ord(Loaded.Masks[1].Polarity));
  Assert.AreEqual(3, Loaded.Masks[1].NumStruts);
  Assert.AreEqual(6, Loaded.Masks[1].CadMount.BoltCount);
  Assert.AreEqual(64, Integer(Length(Loaded.Masks[2].GridOpen)));
  Assert.AreEqual(Ord(mtaY), Ord(Loaded.MaskDesign.Target.Axis1D));
  Assert.AreEqual(0.015, Loaded.MaskDesign.Target.LinearSlopePerMm, 1.0e-9);

  TempPath := TPath.Combine(TPath.GetTempPath, 'pvdcalc_maskio_' + TGUID.NewGuid.ToString + '.pvdx');
  try
    SaveProjectToFile(Proj, TempPath);
    Loaded := LoadProjectFromFile(TempPath);
    Assert.AreEqual(3, Integer(Length(Loaded.Masks)));
    Assert.IsTrue(Length(BuildCompiledProjectMasks(Loaded)) = 3);
  finally
    if TFile.Exists(TempPath) then
      TFile.Delete(TempPath);
  end;

  // 3. Invalid mask bounds rejected by ValidateProject
  Proj.Masks[0].OuterRadiusMm := -5.0;
  Assert.IsFalse(ValidateProject(Proj, Errs), 'Negative OuterRadiusMm must fail ValidateProject');
  Proj.Masks[0].OuterRadiusMm := 55.0;
  Proj.Masks[1].SourceIndex := 99;
  Assert.IsFalse(ValidateProject(Proj, Errs), 'Out-of-range SourceIndex must fail ValidateProject');
end;

procedure TMaskDesignTests.TestMaskOptOrbitScanUniformityAndLinearGradient;
var
  Proj: TPvdProject;
  Settings: TMaskDesignSettings;
  Res: TMaskDesignResult;
begin
  Proj := CreateDefaultAdsProject;
  Proj.Chamber.BladeEnabled := False;
  Proj.Chamber.CarouselEnabled := True;
  Proj.Chamber.CarouselOrbitRadiusMm := 200.0;
  Proj.Chamber.HolderMotion := cmmContinuousOrbit;
  Proj.Chamber.ShutterModel := shmStandard;
  Proj.Chamber.ShutterOpen := True;
  Proj.Chamber.ShutterZMm := 40.0;
  Proj.Sources[0].Pose.CenterXMm := 200.0;
  Proj.Sources[0].Pose.CenterYMm := 0.0;
  Proj.Sources[0].Pose.LiftZMm := 110.0;
  Proj.Substrate.WidthXMm := 50.0;
  Proj.Substrate.WidthYMm := 50.0;
  Proj.Substrate.Motion := smStatic;
  Proj.Gas.PressureArMTorr := 2.0;
  Proj.Gas.RarefactionAlpha := 0.0;
  Proj.Simulation.GridNx := 16;
  Proj.Simulation.GridNy := 16;
  Proj.Simulation.NumParticles := 100000;

  // Flat uniform target
  Settings := CreateDefaultMaskDesignSettings;
  Settings.Mount := mmStandaloneZ;
  Settings.ZMm := 55.0;
  Settings.AutoSelectShape := False;
  Settings.ShapeKind := mskSlitProfile;
  Settings.NumKnots := 9;
  Settings.Particles := 500000;
  Settings.MinTransmission := 0.25;
  Settings.VerifyFullMc := True;
  Settings.UseGPU := True;
  Settings.Target.TargetKind := mtkUniform;
  Settings.Target.RoiEdgeMarginMm := 4.0;

  Res := RunMaskDesign(Proj, Settings);
  Assert.AreEqual(1, Integer(Length(Res.DesignedMasks)));
  Assert.IsTrue(Res.VerifiedFullMc);
  Assert.IsTrue(Res.PacketCount > 500, 'Expected recorded packets');
  Assert.IsTrue(Res.SourceOutcomes[0].ReplayMetrics.PvPct <= Res.SourceOutcomes[0].UnmaskedMetrics.PvPct + 0.5,
    Format('Expected orbit mask replay PV (%.2f%%) <= unmasked PV (%.2f%%)',
      [Res.SourceOutcomes[0].ReplayMetrics.PvPct, Res.SourceOutcomes[0].UnmaskedMetrics.PvPct]));

  // 1D linear gradient target
  Settings.Target.TargetKind := mtkLinear1D;
  Settings.Target.Axis1D := mtaX;
  Settings.Target.LinearSlopePerMm := 0.008;
  Settings.VerifyFullMc := False;
  Res := RunMaskDesign(Proj, Settings);
  Assert.IsTrue(Res.SourceOutcomes[0].ReplayMetrics.RmsPct < Res.SourceOutcomes[0].UnmaskedMetrics.RmsPct + 1.0,
    Format('Expected linear gradient RMS (%.2f%%) improved vs unmasked (%.2f%%)',
      [Res.SourceOutcomes[0].ReplayMetrics.RmsPct, Res.SourceOutcomes[0].UnmaskedMetrics.RmsPct]));
end;

procedure TMaskDesignTests.TestMaskOptRotatePolarButterfly;
var
  Proj: TPvdProject;
  Settings: TMaskDesignSettings;
  Res: TMaskDesignResult;
begin
  Proj := CreateDefaultAdsProject;
  Proj.Chamber.BladeEnabled := False;
  Proj.Chamber.CarouselEnabled := False;
  Proj.Chamber.ShutterModel := shmStandard;
  Proj.Chamber.ShutterOpen := True;
  Proj.Chamber.ShutterZMm := 40.0;
  Proj.Sources[0].Pose.CenterXMm := 0.0;
  Proj.Sources[0].Pose.CenterYMm := 0.0;
  Proj.Sources[0].Pose.LiftZMm := 100.0;
  Proj.Substrate.WidthXMm := 50.0;
  Proj.Substrate.WidthYMm := 50.0;
  Proj.Substrate.Motion := smRotate;
  Proj.Gas.PressureArMTorr := 2.0;
  Proj.Gas.RarefactionAlpha := 0.0;
  Proj.Simulation.GridNx := 16;
  Proj.Simulation.GridNy := 16;

  Settings := CreateDefaultMaskDesignSettings;
  Settings.Mount := mmShutter;
  Settings.AutoSelectShape := False;
  Settings.ShapeKind := mskPolarProfile;
  Settings.PolarNumSectors := 2;
  Settings.NumKnots := 9;
  Settings.Particles := 120000;
  Settings.MinTransmission := 0.20;
  Settings.VerifyFullMc := True;
  Settings.UseGPU := True;
  Settings.Target.TargetKind := mtkUniform;
  Settings.Target.UseCircularRoi := True;
  Settings.Target.RoiRadiusMm := 22.0;

  Res := RunMaskDesign(Proj, Settings);
  Assert.AreEqual(1, Integer(Length(Res.DesignedMasks)));
  Assert.AreEqual(Ord(mskPolarProfile), Ord(Res.DesignedMasks[0].ShapeKind));
  Assert.IsTrue(Res.VerifiedFullMc);
  Assert.IsTrue(Res.SourceOutcomes[0].ReplayMetrics.TransmissionPct >= 10.0);
  Assert.IsTrue(Res.SourceOutcomes[0].ReplayMetrics.PvPct <= Res.SourceOutcomes[0].UnmaskedMetrics.PvPct + 1.0,
    Format('Polar butterfly replay PV=%.2f%% vs unmasked=%.2f%%',
      [Res.SourceOutcomes[0].ReplayMetrics.PvPct, Res.SourceOutcomes[0].UnmaskedMetrics.PvPct]));
end;

procedure TMaskDesignTests.TestMaskOptStaticContourAndGrid2D;
var
  Proj: TPvdProject;
  Settings: TMaskDesignSettings;
  Res: TMaskDesignResult;
begin
  Proj := CreateDefaultAdsProject;
  Proj.Chamber.BladeEnabled := False;
  Proj.Chamber.ShutterZMm := 40.0;
  Proj.Sources[0].Pose.CenterXMm := 0.0;
  Proj.Sources[0].Pose.CenterYMm := 0.0;
  Proj.Sources[0].Pose.LiftZMm := 100.0;
  Proj.Substrate.WidthXMm := 40.0;
  Proj.Substrate.WidthYMm := 40.0;
  Proj.Substrate.Motion := smStatic;
  Proj.Gas.PressureArMTorr := 1.5;
  Proj.Gas.RarefactionAlpha := 0.0;
  Proj.Simulation.GridNx := 12;
  Proj.Simulation.GridNy := 12;

  Settings := CreateDefaultMaskDesignSettings;
  Settings.Mount := mmShutter;
  Settings.AutoSelectShape := False;
  Settings.ShapeKind := mskRadialContour;
  Settings.NumKnots := 8;
  Settings.Particles := 100000;
  Settings.VerifyFullMc := False;
  Settings.UseGPU := True;
  Settings.Target.TargetKind := mtkUniform;
  Settings.Target.RoiEdgeMarginMm := 3.0;

  Res := RunMaskDesign(Proj, Settings);
  Assert.AreEqual(Ord(mskRadialContour), Ord(Res.DesignedMasks[0].ShapeKind));
  Assert.IsTrue(Length(Res.DesignedMasks[0].ContourRadii) >= 12);

  // Free-form 2D FISTA Grid2D
  Settings.ShapeKind := mskGrid2D;
  Settings.GridRes2D := 20;
  Settings.Target.TargetKind := mtkLinear1D;
  Settings.Target.LinearSlopePerMm := 0.01;
  Res := RunMaskDesign(Proj, Settings);
  Assert.AreEqual(Ord(mskGrid2D), Ord(Res.DesignedMasks[0].ShapeKind));
  Assert.AreEqual(400, Integer(Length(Res.DesignedMasks[0].GridOpen)));
end;

procedure TMaskDesignTests.TestMaskOptCarouselMultiSourcePerChimneyAndSharedShutter;
var
  DemoPath: string;
  Proj: TPvdProject;
  Settings: TMaskDesignSettings;
  ResCh, ResSh: TMaskDesignResult;
begin
  DemoPath := TPath.Combine(ResolveDataDemosDir, '06_ads_real_6flange_carousel.pvdx');
  Assert.IsTrue(TFile.Exists(DemoPath), 'Demo 06 must exist');
  Proj := LoadProjectFromFile(DemoPath);
  Proj.Simulation.GridNx := 12;
  Proj.Simulation.GridNy := 12;
  Proj.Gas.RarefactionAlpha := 0.0;
  Proj.Substrate.Motion := smStatic;
  Proj.Chamber.HolderMotion := cmmContinuousOrbit;

  Settings := CreateDefaultMaskDesignSettings;
  Settings.SelectedSources := [0, 2];
  Settings.MultiSourceMode := msPerChimney;
  Settings.Mount := mmSourceChimney;
  Settings.AutoSelectShape := False;
  Settings.ShapeKind := mskSlitProfile;
  Settings.NumKnots := 7;
  Settings.Particles := 60000;
  Settings.VerifyFullMc := False;
  Settings.UseGPU := True;
  Settings.Target.TargetKind := mtkUniform;

  ResCh := RunMaskDesign(Proj, Settings);
  Assert.AreEqual(2, Integer(Length(ResCh.DesignedMasks)), 'msPerChimney must produce 2 chimney masks');
  Assert.AreEqual(2, Integer(Length(ResCh.SourceOutcomes)));
  Assert.IsTrue(ResCh.SourceOutcomes[0].UnmaskedMetrics.MeanThicknessA > 0.0, 'Source 0 must have real flux');
  Assert.IsTrue(ResCh.SourceOutcomes[1].UnmaskedMetrics.MeanThicknessA > 0.0, 'Source 2 must have real flux after rotary auto-indexing');
  Assert.IsTrue(Length(ResCh.Warnings) >= 1, 'Expected auto-indexing warning for carousel fixed rotary shutter');

  Settings.MultiSourceMode := msSharedShutter;
  Settings.Mount := mmShutter;
  ResSh := RunMaskDesign(Proj, Settings);
  Assert.AreEqual(1, Integer(Length(ResSh.DesignedMasks)), 'msSharedShutter must produce 1 shared shutter mask');
  Assert.AreEqual(2, Integer(Length(ResSh.SourceOutcomes)));
  Assert.IsTrue(ResSh.SourceOutcomes[0].UnmaskedMetrics.MeanThicknessA > 0.0);
  Assert.IsTrue(ResSh.SourceOutcomes[1].UnmaskedMetrics.MeanThicknessA > 0.0);
end;

procedure TMaskDesignTests.TestMaskOptAbsoluteInfeasibleWarning;
var
  Proj: TPvdProject;
  Settings: TMaskDesignSettings;
  Res: TMaskDesignResult;
  OrigTime: Double;
begin
  Proj := CreateDefaultAdsProject;
  Proj.Chamber.BladeEnabled := False;
  Proj.Sources[0].Pose.CenterXMm := 0.0;
  Proj.Sources[0].Pose.CenterYMm := 0.0;
  Proj.Sources[0].Pose.LiftZMm := 100.0;
  Proj.Substrate.WidthXMm := 40.0;
  Proj.Substrate.WidthYMm := 40.0;
  Proj.Substrate.Motion := smStatic;
  Proj.Gas.PressureArMTorr := 1.0;
  Proj.Gas.RarefactionAlpha := 0.0;
  Proj.Simulation.GridNx := 10;
  Proj.Simulation.GridNy := 10;
  Proj.Simulation.DepositionTimeSec := 10.0;
  OrigTime := Proj.Simulation.DepositionTimeSec;

  Settings := CreateDefaultMaskDesignSettings;
  Settings.Mount := mmShutter;
  Settings.AutoSelectShape := False;
  Settings.ShapeKind := mskSlitProfile;
  Settings.NumKnots := 5;
  Settings.Particles := 20000;
  Settings.VerifyFullMc := False;
  Settings.UseGPU := False;
  Settings.Target.TargetKind := mtkUniform;
  Settings.Target.ProfileMode := mpmAbsolute;
  Settings.Target.BaseThicknessA := 1.0e8;

  Res := RunMaskDesign(Proj, Settings);
  Assert.IsTrue(Res.InfeasibleAbsoluteTarget, 'Expected InfeasibleAbsoluteTarget=True');
  Assert.IsTrue(Res.SuggestedMinDepTimeSec > OrigTime, 'Expected SuggestedMinDepTimeSec > DepositionTimeSec');
  Assert.AreEqual(OrigTime, Res.UpdatedProject.Simulation.DepositionTimeSec, 1.0e-9,
    'mpmAbsolute must NOT mutate DepositionTimeSec');
end;

procedure TMaskDesignTests.TestCliMaskDesignAndMaskedCalc;
var
  TempDir, ProjPath, OutMask, OutCalc, MaskedProjPath: string;
  Proj: TPvdProject;
  OutS, ErrS: TMemoryStream;
  Code: Integer;
begin
  TempDir := TPath.Combine(TPath.GetTempPath, 'pvdcalc_climask_' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(TempDir);
  OutS := TMemoryStream.Create;
  ErrS := TMemoryStream.Create;
  try
    Proj := CreateDefaultAdsProject;
    Proj.Chamber.BladeEnabled := False;
    Proj.Simulation.GridNx := 12;
    Proj.Simulation.GridNy := 12;
    Proj.Simulation.NumParticles := 20000;
    Proj.Gas.RarefactionAlpha := 0.0;
    ProjPath := TPath.Combine(TempDir, 'in.pvdx');
    SaveProjectToFile(Proj, ProjPath);

    OutMask := TPath.Combine(TempDir, 'mask_out');
    Code := RunCli(['mask-design', ProjPath, '--mount', 'shutter', '--shape', 'slit',
      '--particles', '20000', '--no-verify', '--export-dxf', '--export-svg', '--export-csv',
      '--out', OutMask], OutS, ErrS);
    Assert.AreEqual(0, Code, 'CLI mask-design must succeed');
    Assert.IsTrue(TFile.Exists(TPath.Combine(OutMask, 'mask_summary.json')));
    Assert.IsTrue(TFile.Exists(TPath.Combine(OutMask, 'project_with_mask.pvdx')));
    Assert.IsTrue(TFile.Exists(TPath.Combine(OutMask, 'profile_comparison.csv')));
    Assert.IsTrue(TFile.Exists(TPath.Combine(OutMask, 'mask_0_mask_0.dxf')));
    Assert.IsTrue(TFile.Exists(TPath.Combine(OutMask, 'mask_0_mask_0.svg')));
    Assert.IsTrue(TFile.Exists(TPath.Combine(OutMask, 'mask_0_mask_0.csv')));

    OutS.Clear; ErrS.Clear;
    MaskedProjPath := TPath.Combine(OutMask, 'project_with_mask.pvdx');
    OutCalc := TPath.Combine(TempDir, 'calc_out');
    Code := RunCli(['calc', MaskedProjPath, '--particles', '15000', '--out', OutCalc], OutS, ErrS);
    Assert.AreEqual(0, Code, 'CLI calc on masked project must succeed');
    Assert.IsTrue(ContainsText(TFile.ReadAllText(TPath.Combine(OutCalc, 'summary.json'), TEncoding.UTF8), '"mask_count"'));
  finally
    ErrS.Free;
    OutS.Free;
    if TDirectory.Exists(TempDir) then
      TDirectory.Delete(TempDir, True);
  end;
end;

procedure TMaskDesignTests.TestMcpDesignMaskAndExportMaskTools;
var
  TempRoot, WorkRoot, ProjPath, MaskedProjRel, JobId: string;
  WorkDir: TWorkDir;
  Jobs: TJobManager;
  Reg: TToolRegistry;
  Proj: TPvdProject;
  Args, Resp, WaitArgs, ResArgs, ExpArgs, FluxArgs, FilesObj: TJSONObject;
begin
  TempRoot := TPath.Combine(TPath.GetTempPath, 'pvdcalc_mcpmask_' + TGUID.NewGuid.ToString);
  WorkRoot := TPath.Combine(TempRoot, 'work');
  TDirectory.CreateDirectory(WorkRoot);
  try
    WorkDir := TWorkDir.Create(WorkRoot);
    try
      WorkDir.EnsureLayout;
      Jobs := TJobManager.Create(WorkDir);
      Reg := TToolRegistry.Create;
      try
        RegisterPvdMcpTools(Reg, WorkDir, Jobs);
        Assert.AreEqual(15, Reg.Count, 'Expected 15 MCP tools registered');
        Assert.IsTrue(Reg.HasTool('design_mask'));
        Assert.IsTrue(Reg.HasTool('export_mask'));

        Proj := CreateDefaultAdsProject;
        Proj.Chamber.BladeEnabled := False;
        Proj.Simulation.GridNx := 10;
        Proj.Simulation.GridNy := 10;
        Proj.Simulation.NumParticles := 15000;
        Proj.Gas.RarefactionAlpha := 0.0;
        ProjPath := TPath.Combine(WorkDir.ProjectsDir, 'mcp_mask_in.pvdx');
        SaveProjectToFile(Proj, ProjPath);

        Args := TJSONObject.Create;
        try
          Args.AddPair('project_path', 'projects/mcp_mask_in.pvdx');
          Args.AddPair('mount', 'shutter');
          Args.AddPair('shape', 'slit');
          Args.AddPair('particles', TJSONNumber.Create(15000));
          Args.AddPair('verify', TJSONBool.Create(False));
          Args.AddPair('device', 'auto');
          Resp := Reg.Execute('design_mask', Args);
          try
            JobId := Resp.GetValue<string>('job_id');
            Assert.IsTrue(JobId <> '');
          finally
            Resp.Free;
          end;
        finally
          Args.Free;
        end;

        WaitArgs := TJSONObject.Create;
        try
          WaitArgs.AddPair('job_id', JobId);
          WaitArgs.AddPair('wait_s', TJSONNumber.Create(120));
          Resp := Reg.Execute('job_wait', WaitArgs);
          try
            Assert.AreEqual('finished', Resp.GetValue<string>('state'),
              'design_mask job must finish: ' + Resp.ToJSON);
          finally
            Resp.Free;
          end;
        finally
          WaitArgs.Free;
        end;

        ResArgs := TJSONObject.Create;
        try
          ResArgs.AddPair('job_id', JobId);
          Resp := Reg.Execute('job_result', ResArgs);
          try
            Assert.AreEqual(1, Resp.GetValue<Integer>('mask_count'));
            FilesObj := Resp.GetValue<TJSONObject>('files');
            MaskedProjRel := FilesObj.GetValue<string>('project_with_mask');
            Assert.IsTrue(MaskedProjRel <> '');
          finally
            Resp.Free;
          end;
        finally
          ResArgs.Free;
        end;

        ExpArgs := TJSONObject.Create;
        try
          ExpArgs.AddPair('project_path', MaskedProjRel);
          ExpArgs.AddPair('mask_index', TJSONNumber.Create(0));
          Resp := Reg.Execute('export_mask', ExpArgs);
          try
            FilesObj := Resp.GetValue<TJSONObject>('files');
            Assert.IsTrue(TFile.Exists(WorkDir.ResolvePath(FilesObj.GetValue<string>('dxf'), False)));
            Assert.IsTrue(TFile.Exists(WorkDir.ResolvePath(FilesObj.GetValue<string>('svg'), False)));
            Assert.IsTrue(TFile.Exists(WorkDir.ResolvePath(FilesObj.GetValue<string>('csv'), False)));
          finally
            Resp.Free;
          end;
        finally
          ExpArgs.Free;
        end;

        FluxArgs := TJSONObject.Create;
        try
          FluxArgs.AddPair('project_path', MaskedProjRel);
          FluxArgs.AddPair('particles', TJSONNumber.Create(12000));
          Resp := Reg.Execute('calc_flux', FluxArgs);
          try
            Assert.IsNotNull(Resp.GetValue('mean_thickness_A'),
              'calc_flux must return mean_thickness_A: ' + Resp.ToJSON);
          finally
            Resp.Free;
          end;
        finally
          FluxArgs.Free;
        end;
      finally
        Reg.Free;
        Jobs.Free;
      end;
    finally
      WorkDir.Free;
    end;
  finally
    if TDirectory.Exists(TempRoot) then
      TDirectory.Delete(TempRoot, True);
  end;
end;

procedure TMaskDesignTests.TestGuiMaskDesignFramePlotAndMainFormIntegration;
var
  Proj, RtProj: TPvdProject;
  Mask: TMaskSpec;
  Res: TMaskDesignResult;
  Bmp2D, BmpProf, Bmp3D, BmpXZ: TBitmap;
  Form: TfrmMain;
  I: Integer;
begin
  Proj := CreateDefaultAdsProject;
  Proj.Chamber.BladeEnabled := False;
  Proj.Chamber.ShutterZMm := 55.0;
  Mask := CreateDefaultMaskSpec(mmShutter, 48.0);
  Mask.Name := 'TestShutterMask';
  Mask.ShapeKind := mskSlitProfile;
  SetLength(Mask.SlitKnots, 3);
  Mask.SlitKnots[0].U := -40.0; Mask.SlitKnots[0].VMin := -10.0; Mask.SlitKnots[0].VMax := 10.0;
  Mask.SlitKnots[1].U :=   0.0; Mask.SlitKnots[1].VMin := -16.0; Mask.SlitKnots[1].VMax := 16.0;
  Mask.SlitKnots[2].U :=  40.0; Mask.SlitKnots[2].VMin := -10.0; Mask.SlitKnots[2].VMax := 10.0;
  Proj.Masks := [Mask];

  Bmp2D := RenderMask2DBitmap(Mask, Proj.Substrate.WidthXMm, Proj.Substrate.WidthYMm, 320, 260);
  try
    Assert.IsNotNull(Bmp2D);
    Assert.AreEqual(320, Bmp2D.Width);
    Assert.AreEqual(260, Bmp2D.Height);
  finally
    Bmp2D.Free;
  end;

  Res := Default(TMaskDesignResult);
  Res.DesignedMasks := [Mask];
  Res.GridNx := 8;
  Res.GridNy := 8;
  Res.WidthXMm := 40.0;
  Res.WidthYMm := 40.0;
  Res.DeviceUsed := 'CPU';
  SetLength(Res.SourceOutcomes, 1);
  Res.SourceOutcomes[0].SourceName := 'Src0';
  Res.SourceOutcomes[0].UnmaskedMetrics.MeanThicknessA := 100.0;
  Res.SourceOutcomes[0].UnmaskedMetrics.PvPct := 8.0;
  Res.SourceOutcomes[0].ReplayMetrics.MeanThicknessA := 70.0;
  Res.SourceOutcomes[0].ReplayMetrics.PvPct := 2.0;
  Res.SourceOutcomes[0].ReplayMetrics.TransmissionPct := 70.0;
  Res.SourceOutcomes[0].VerifiedMetrics.MeanThicknessA := 71.0;
  Res.SourceOutcomes[0].VerifiedMetrics.PvPct := 2.5;
  SetLength(Res.SourceOutcomes[0].UnmaskedMapA, 64);
  SetLength(Res.SourceOutcomes[0].ReplayMapA, 64);
  SetLength(Res.SourceOutcomes[0].VerifiedMapA, 64);
  SetLength(Res.SourceOutcomes[0].TargetMapA, 64);
  for I := 0 to 63 do
  begin
    Res.SourceOutcomes[0].UnmaskedMapA[I] := 96.0 + 0.12 * I;
    Res.SourceOutcomes[0].ReplayMapA[I] := 69.0 + 0.03 * I;
    Res.SourceOutcomes[0].VerifiedMapA[I] := 70.0 + 0.035 * I;
    Res.SourceOutcomes[0].TargetMapA[I] := 1.0;
  end;

  BmpProf := RenderMaskProfileComparisonBitmap(Res.SourceOutcomes[0], 8, 8, 40.0, 40.0, False, 340, 260);
  try
    Assert.IsNotNull(BmpProf);
    Assert.AreEqual(340, BmpProf.Width);
  finally
    BmpProf.Free;
  end;

  Bmp3D := RenderChamber3DBitmap(Proj, 35.0, 25.0, False, 480, 340);
  BmpXZ := RenderChamber3DBitmap(Proj, 0.0, 0.0, True, 480, 340);
  try
    Assert.IsNotNull(Bmp3D);
    Assert.IsNotNull(BmpXZ);
  finally
    BmpXZ.Free;
    Bmp3D.Free;
  end;

  Form := TfrmMain.Create(nil);
  try
    Assert.AreEqual(14, Form.icMain.Count, 'icMain must keep 14 icons');
    Assert.AreEqual(5, Form.pgcViews.PageCount, 'pgcViews must have 5 tabs including Mask Design');
    Assert.IsNotNull(Form.fraMaskDesign, 'fraMaskDesign must be instantiated');

    Form.LoadProjectToUI(Proj);
    RtProj := Form.BuildProjectFromUI;
    Assert.AreEqual(1, Integer(Length(RtProj.Masks)), 'Masks must round-trip through TfrmMain');
    Assert.AreEqual('TestShutterMask', RtProj.Masks[0].Name);

    Form.fraMaskDesign.BindDesignResult(Res);
    Assert.IsNotNull(Form.fraMaskDesign.Mask2DBitmap, 'Mask2DBitmap must be rendered');
    Assert.IsNotNull(Form.fraMaskDesign.ProfileBitmap, 'ProfileBitmap must be rendered');
  finally
    Form.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TMaskDesignTests);

end.
