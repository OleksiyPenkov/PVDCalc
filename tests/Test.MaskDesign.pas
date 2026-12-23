unit Test.MaskDesign;

interface

uses
  System.SysUtils, System.Classes, System.IOUtils, System.Math,
  DUnitX.TestFramework,
  PVDCalc.Types,
  PVDCalc.Mask,
  PVDCalc.MaskCAD;

type
  [TestFixture]
  TMaskDesignTests = class
  public
    [Test]
    procedure TestMaskAnalyticAndSdfAccuracyAllShapes;
    [Test]
    procedure TestMaskMachinabilityAndMarchingSquares;
    [Test]
    procedure TestMaskCadDxfSvgCsvExportAndImportRoundTrip;
    [Test]
    procedure TestMaskCadMalformedImportsFailGracefully;
  end;

implementation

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

initialization
  TDUnitX.RegisterTestFixture(TMaskDesignTests);

end.
