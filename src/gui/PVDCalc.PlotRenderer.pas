unit PVDCalc.PlotRenderer;

interface

uses
  Winapi.Windows, System.SysUtils, System.Classes, System.Math, System.Types,
  Vcl.Graphics,
  PVDCalc.Types,
  PVDCalc.Mask,
  PVDCalc.MaskOpt,
  PVDCalc.Geometry,
  PVDCalc.BergReactive,
  PVDCalc.TransportMC,
  PVDCalc.SheathBipolar,
  PVDCalc.ProjectIO,
  PVDCalc.GuiWorker;

type
  TFluxMapField = (
    fmfThicknessA,
    fmfBladeRampA,
    fmfMeanEnergyEv,
    fmfDepEnergyEv,
    fmfPeeningPStar,
    fmfMeanAngleDeg,
    fmfThetaO,
    fmfThetaN,
    fmfSpeciesFlux
  );

function RenderChamber3DBitmap(const AProject: TPvdProject;
  AAzimuthDeg, AElevationDeg: Double; AShowCrossSection: Boolean;
  AWidth: Integer = 900; AHeight: Integer = 620): TBitmap;

function RenderFluxMapBitmap(const APipe: TPvdGuiPipelineResult;
  AField: TFluxMapField; ASpeciesIdx: Integer = 0;
  AWidth: Integer = 860; AHeight: Integer = 600;
  ALayerIdx: Integer = 0): TBitmap;

function RenderLinecutBitmap(const APipe: TPvdGuiPipelineResult;
  AField: TFluxMapField; ASpeciesIdx: Integer = 0;
  AWidth: Integer = 860; AHeight: Integer = 340;
  ALayerIdx: Integer = 0): TBitmap;

function RenderSheathIedBitmap(const ASheath: TSheathResult;
  AWidth: Integer = 820; AHeight: Integer = 420): TBitmap;

function RenderProbeEadPolarBitmap(const AProbe: TProbeEad3D;
  ASpeciesIdx: Integer = 0;
  AWidth: Integer = 820; AHeight: Integer = 420): TBitmap;

function RenderReactiveCurveBitmap(const AUp, ADown: TArray<TBergSweepPoint>;
  AGasIsN2: Boolean; AWidth: Integer = 820; AHeight: Integer = 420): TBitmap;

function RenderFitConvergenceBitmap(const AIters: TArray<Integer>;
  const ABestCosts: TArray<Double>; const ATitle: string;
  AWidth: Integer = 820; AHeight: Integer = 380): TBitmap;

function RenderBladeRampFitBitmap(const ATargetX, ATargetThickA, APredThickA: TArray<Double>;
  const ATraj: TBladeTrajectory; AWidth: Integer = 820; AHeight: Integer = 420): TBitmap;

function RenderMask2DBitmap(const AMask: TMaskSpec;
  ASubWidthXMm, ASubWidthYMm: Double;
  AWidth: Integer = 520; AHeight: Integer = 460): TBitmap;

function RenderMaskProfileComparisonBitmap(const AOutcome: TMaskSourceOutcome;
  AGridNx, AGridNy: Integer; AWidthXMm, AWidthYMm: Double; AIsRotate: Boolean;
  AWidth: Integer = 560; AHeight: Integer = 460): TBitmap;

procedure SaveBitmapAsPng(ABitmap: TBitmap; const AFilePath: string);

implementation

uses
  System.IOUtils, System.StrUtils,
  Vcl.Imaging.pngimage;

type
  TRgbTriple = record
    R, G, B: Byte;
  end;

const
  ColBg: TColor = $00FFFFFF;
  ColPlotBg: TColor = $00FCFCFC;
  ColGrid: TColor = $00E6E6E6;
  ColAxis: TColor = $00404040;
  ColText: TColor = $00202020;
  ColBlue: TColor = $00B4771F;
  ColRed: TColor = $002827D6;
  ColGreen: TColor = $002CA02C;
  ColOrange: TColor = $000E7FFF;
  ColPurple: TColor = $00BD6794;
  ColSteel: TColor = $008C8C8C;
  ColSubstrateFill: TColor = $00F2E6D8;
  ColTargetFill: TColor = $00D0D8E8;
  ColBladeFill: TColor = $00505050;

  ViridisAnchors: array[0..8] of TRgbTriple = (
    (R: 68; G: 1; B: 84),
    (R: 71; G: 44; B: 122),
    (R: 59; G: 81; B: 139),
    (R: 44; G: 113; B: 142),
    (R: 33; G: 144; B: 141),
    (R: 39; G: 173; B: 129),
    (R: 92; G: 200; B: 99),
    (R: 170; G: 220; B: 50),
    (R: 253; G: 231; B: 37)
  );

  CoolwarmAnchors: array[0..8] of TRgbTriple = (
    (R: 59; G: 76; B: 192),
    (R: 98; G: 130; B: 234),
    (R: 141; G: 176; B: 254),
    (R: 184; G: 208; B: 249),
    (R: 221; G: 221; B: 221),
    (R: 245; G: 196; B: 173),
    (R: 244; G: 154; B: 123),
    (R: 222; G: 96; B: 77),
    (R: 180; G: 4; B: 38)
  );

var
  ViridisLUT: array[0..255] of TRgbTriple;
  CoolwarmLUT: array[0..255] of TRgbTriple;
  LutsReady: Boolean = False;

function SafeFinite(AVal: Double): Double; inline;
begin
  if IsNan(AVal) or IsInfinite(AVal) then
    Result := 0.0
  else
    Result := AVal;
end;

procedure EnsureSpan(var AMin, AMax: Double); inline;
var
  Pad: Double;
begin
  AMin := SafeFinite(AMin);
  AMax := SafeFinite(AMax);
  if AMax <= AMin then
  begin
    Pad := Max(1.0, Abs(AMin) * 1.0e-3);
    AMax := AMin + Pad;
  end;
end;

function CeilDouble(AVal: Double): Double; inline;
begin
  if IsNan(AVal) or IsInfinite(AVal) then
    Exit(0.0);
  Result := Int(AVal);
  if (AVal > 0.0) and (Frac(AVal) > 0.0) then
    Result := Result + 1.0;
end;

procedure EnsureColorLuts;
var
  I, Idx0, Idx1, CountAnchors: Integer;
  Pos, T: Double;
begin
  if LutsReady then
    Exit;
  CountAnchors := High(ViridisAnchors);
  for I := 0 to 255 do
  begin
    Pos := (I / 255.0) * CountAnchors;
    Idx0 := Trunc(Pos);
    if Idx0 >= CountAnchors then
      Idx0 := CountAnchors - 1;
    Idx1 := Idx0 + 1;
    T := Pos - Idx0;

    ViridisLUT[I].R := Round(ViridisAnchors[Idx0].R + T * (ViridisAnchors[Idx1].R - ViridisAnchors[Idx0].R));
    ViridisLUT[I].G := Round(ViridisAnchors[Idx0].G + T * (ViridisAnchors[Idx1].G - ViridisAnchors[Idx0].G));
    ViridisLUT[I].B := Round(ViridisAnchors[Idx0].B + T * (ViridisAnchors[Idx1].B - ViridisAnchors[Idx0].B));

    CoolwarmLUT[I].R := Round(CoolwarmAnchors[Idx0].R + T * (CoolwarmAnchors[Idx1].R - CoolwarmAnchors[Idx0].R));
    CoolwarmLUT[I].G := Round(CoolwarmAnchors[Idx0].G + T * (CoolwarmAnchors[Idx1].G - CoolwarmAnchors[Idx0].G));
    CoolwarmLUT[I].B := Round(CoolwarmAnchors[Idx0].B + T * (CoolwarmAnchors[Idx1].B - CoolwarmAnchors[Idx0].B));
  end;
  LutsReady := True;
end;

function CreateCanvasBitmap(AWidth, AHeight: Integer): TBitmap;
begin
  Result := TBitmap.Create;
  Result.PixelFormat := pf24bit;
  Result.SetSize(Max(200, AWidth), Max(160, AHeight));
  Result.Canvas.Font.Name := 'Segoe UI';
  Result.Canvas.Font.Size := 9;
  Result.Canvas.Brush.Color := ColBg;
  Result.Canvas.Brush.Style := bsSolid;
  Result.Canvas.FillRect(Rect(0, 0, Result.Width, Result.Height));
end;

function SafePlotRect(ALeft, ATop, ARight, ABottom, ABmpW, ABmpH: Integer): TRect;
begin
  Result.Left := EnsureRange(ALeft, 8, Max(8, ABmpW - 30));
  Result.Top := EnsureRange(ATop, 12, Max(12, ABmpH - 30));
  Result.Right := EnsureRange(ARight, Result.Left + 20, ABmpW - 4);
  Result.Bottom := EnsureRange(ABottom, Result.Top + 20, ABmpH - 4);
end;

function ComputeNiceStep(ARange: Double; ATargetTicks: Integer): Double;
var
  RawStep, Mag, Norm, Nice: Double;
begin
  if (not (ARange > 0.0)) or IsNan(ARange) or IsInfinite(ARange) then
    Exit(1.0);
  RawStep := ARange / Max(2, ATargetTicks);
  if RawStep <= 0.0 then
    Exit(1.0);
  Mag := Power(10.0, Floor(Log10(RawStep)));
  if (Mag <= 0.0) or IsNan(Mag) or IsInfinite(Mag) then
    Exit(1.0);
  Norm := RawStep / Mag;
  if Norm < 1.5 then
    Nice := 1.0
  else if Norm < 3.5 then
    Nice := 2.0
  else if Norm < 7.5 then
    Nice := 5.0
  else
    Nice := 10.0;
  Result := Nice * Mag;
  if (Result <= 0.0) or IsNan(Result) or IsInfinite(Result) then
    Result := 1.0;
end;

function FormatAxisVal(AVal, AStep: Double): string;
var
  Decimals: Integer;
begin
  AVal := SafeFinite(AVal);
  if Abs(AVal) < 1e-12 * Max(1e-9, AStep) then
    AVal := 0.0;
  if (Abs(AVal) >= 1.0e5) or ((Abs(AVal) > 0.0) and (Abs(AVal) < 1.0e-3)) then
    Exit(Format('%.2e', [AVal], TFormatSettings.Invariant));
  if AStep >= 100.0 then
    Decimals := 0
  else if AStep >= 1.0 then
    Decimals := 1
  else if AStep >= 0.1 then
    Decimals := 2
  else if AStep >= 0.01 then
    Decimals := 3
  else
    Decimals := 4;
  Result := Format('%.*f', [Decimals, AVal], TFormatSettings.Invariant);
end;

function MapX(AX, XMin, XMax: Double; const PR: TRect): Integer;
var
  Frac: Double;
begin
  if (XMax <= XMin) or IsNan(AX) or IsInfinite(AX) then
    Exit(PR.Left);
  Frac := EnsureRange((AX - XMin) / (XMax - XMin), -1.0, 2.0);
  Result := PR.Left + Round(Frac * PR.Width);
end;

function MapY(AY, YMin, YMax: Double; const PR: TRect; InvertY: Boolean = False): Integer;
var
  Frac: Double;
begin
  if (YMax <= YMin) or IsNan(AY) or IsInfinite(AY) then
    Exit(PR.Bottom);
  Frac := EnsureRange((AY - YMin) / (YMax - YMin), -1.0, 2.0);
  if InvertY then
    Result := PR.Top + Round(Frac * PR.Height)
  else
    Result := PR.Bottom - Round(Frac * PR.Height);
end;

procedure DrawAxesAndGrid(ACanvas: TCanvas; const PR: TRect;
  XMin, XMax, YMin, YMax: Double; const AXTitle, AYTitle, ATitle: string;
  InvertY: Boolean = False);
var
  StepX, StepY, V, StartV: Double;
  Px, Py, Tw, Th, TickCount: Integer;
  S: string;
begin
  EnsureSpan(XMin, XMax);
  EnsureSpan(YMin, YMax);

  ACanvas.Brush.Color := ColPlotBg;
  ACanvas.Brush.Style := bsSolid;
  ACanvas.FillRect(PR);

  StepX := ComputeNiceStep(XMax - XMin, Max(2, PR.Width div 110));
  StepY := ComputeNiceStep(YMax - YMin, Max(2, PR.Height div 65));

  ACanvas.Font.Color := ColText;
  ACanvas.Font.Style := [];
  ACanvas.Font.Size := 8;
  ACanvas.Brush.Style := bsClear;

  StartV := CeilDouble(XMin / StepX - 1e-9) * StepX;
  V := StartV;
  TickCount := 0;
  while (V <= XMax + 1e-9 * StepX) and (TickCount < 40) do
  begin
    Px := EnsureRange(MapX(V, XMin, XMax, PR), PR.Left, PR.Right);
    ACanvas.Pen.Color := ColGrid;
    ACanvas.Pen.Style := psSolid;
    ACanvas.Pen.Width := 1;
    ACanvas.MoveTo(Px, PR.Top);
    ACanvas.LineTo(Px, PR.Bottom);
    ACanvas.Pen.Color := ColAxis;
    ACanvas.MoveTo(Px, PR.Bottom);
    ACanvas.LineTo(Px, PR.Bottom + 4);
    S := FormatAxisVal(V, StepX);
    Tw := ACanvas.TextWidth(S);
    ACanvas.TextOut(Px - Tw div 2, PR.Bottom + 6, S);
    V := V + StepX;
    Inc(TickCount);
  end;

  StartV := CeilDouble(YMin / StepY - 1e-9) * StepY;
  V := StartV;
  TickCount := 0;
  while (V <= YMax + 1e-9 * StepY) and (TickCount < 40) do
  begin
    Py := EnsureRange(MapY(V, YMin, YMax, PR, InvertY), PR.Top, PR.Bottom);
    ACanvas.Pen.Color := ColGrid;
    ACanvas.Pen.Style := psSolid;
    ACanvas.Pen.Width := 1;
    ACanvas.MoveTo(PR.Left, Py);
    ACanvas.LineTo(PR.Right, Py);
    ACanvas.Pen.Color := ColAxis;
    ACanvas.MoveTo(PR.Left - 4, Py);
    ACanvas.LineTo(PR.Left, Py);
    S := FormatAxisVal(V, StepY);
    Tw := ACanvas.TextWidth(S);
    Th := ACanvas.TextHeight(S);
    ACanvas.TextOut(Max(2, PR.Left - 7 - Tw), Py - Th div 2, S);
    V := V + StepY;
    Inc(TickCount);
  end;

  ACanvas.Pen.Color := ColAxis;
  ACanvas.Pen.Style := psSolid;
  ACanvas.Pen.Width := 1;
  ACanvas.Brush.Style := bsClear;
  ACanvas.Rectangle(PR.Left, PR.Top, PR.Right + 1, PR.Bottom + 1);

  if ATitle <> '' then
  begin
    ACanvas.Font.Style := [fsBold];
    ACanvas.Font.Size := 10;
    Tw := ACanvas.TextWidth(ATitle);
    Th := ACanvas.TextHeight(ATitle);
    ACanvas.TextOut(Max(4, PR.Left + (PR.Width - Tw) div 2), Max(2, PR.Top - Th - 6), ATitle);
  end;

  ACanvas.Font.Style := [];
  ACanvas.Font.Size := 8;
  if AXTitle <> '' then
  begin
    Tw := ACanvas.TextWidth(AXTitle);
    ACanvas.TextOut(Max(4, PR.Left + (PR.Width - Tw) div 2), PR.Bottom + 23, AXTitle);
  end;

  if AYTitle <> '' then
    ACanvas.TextOut(Max(8, PR.Left - 54), Max(2, PR.Top - ACanvas.TextHeight(AYTitle) - 3), AYTitle);
end;

procedure DrawPolylineInRect(ACanvas: TCanvas; const PR: TRect;
  const AX, AY: TArray<Double>; XMin, XMax, YMin, YMax: Double;
  AColor: TColor; AStyle: TPenStyle; AWidth: Integer; InvertY: Boolean = False);
var
  Pts: TArray<TPoint>;
  I, N, ValidCnt: Integer;
begin
  N := Min(Length(AX), Length(AY));
  if N < 1 then
    Exit;
  SetLength(Pts, N);
  ValidCnt := 0;
  for I := 0 to N - 1 do
  begin
    if IsNan(AX[I]) or IsInfinite(AX[I]) or IsNan(AY[I]) or IsInfinite(AY[I]) then
      Continue;
    Pts[ValidCnt].X := EnsureRange(MapX(AX[I], XMin, XMax, PR), PR.Left, PR.Right);
    Pts[ValidCnt].Y := EnsureRange(MapY(AY[I], YMin, YMax, PR, InvertY), PR.Top, PR.Bottom);
    Inc(ValidCnt);
  end;
  if ValidCnt = 0 then
    Exit;
  SetLength(Pts, ValidCnt);
  ACanvas.Pen.Color := AColor;
  ACanvas.Pen.Style := AStyle;
  ACanvas.Pen.Width := AWidth;
  if ValidCnt = 1 then
  begin
    ACanvas.Brush.Color := AColor;
    ACanvas.Brush.Style := bsSolid;
    ACanvas.Ellipse(Pts[0].X - 3, Pts[0].Y - 3, Pts[0].X + 4, Pts[0].Y + 4);
  end
  else
    ACanvas.Polyline(Pts);
end;

procedure DrawLegend(ACanvas: TCanvas; AX, AY: Integer;
  const ALabels: TArray<string>; const AColors: TArray<TColor>;
  const AStyles: TArray<TPenStyle>);
var
  I, MaxW, RowH, BoxW, BoxH, YRow: Integer;
begin
  if Length(ALabels) = 0 then
    Exit;
  ACanvas.Font.Size := 8;
  ACanvas.Font.Style := [];
  MaxW := 0;
  for I := 0 to High(ALabels) do
    MaxW := Max(MaxW, ACanvas.TextWidth(ALabels[I]));
  RowH := 16;
  BoxW := MaxW + 40;
  BoxH := Length(ALabels) * RowH + 8;

  AX := Max(4, AX);
  AY := Max(4, AY);

  ACanvas.Brush.Color := ColBg;
  ACanvas.Brush.Style := bsSolid;
  ACanvas.Pen.Color := $00C0C0C0;
  ACanvas.Pen.Style := psSolid;
  ACanvas.Pen.Width := 1;
  ACanvas.Rectangle(AX, AY, AX + BoxW, AY + BoxH);

  ACanvas.Brush.Style := bsClear;
  for I := 0 to High(ALabels) do
  begin
    YRow := AY + 4 + I * RowH;
    ACanvas.Pen.Color := AColors[I];
    ACanvas.Pen.Style := AStyles[I];
    ACanvas.Pen.Width := 2;
    ACanvas.MoveTo(AX + 6, YRow + 7);
    ACanvas.LineTo(AX + 26, YRow + 7);
    ACanvas.Font.Color := ColText;
    ACanvas.TextOut(AX + 32, YRow, ALabels[I]);
  end;
end;

procedure DrawColorbar(ABmp: TBitmap; const CB: TRect; VMin, VMax: Double;
  ADiverging: Boolean; const AUnitLabel: string);
var
  Px, Py, LutIdx, SafeLeft, SafeRight, SafeTop, SafeBottom: Integer;
  T: Double;
  C: TRgbTriple;
  RowPtr: PByteArray;
begin
  EnsureColorLuts;
  SafeTop := EnsureRange(CB.Top, 0, ABmp.Height - 1);
  SafeBottom := EnsureRange(CB.Bottom, SafeTop, ABmp.Height - 1);
  SafeLeft := EnsureRange(CB.Left, 0, ABmp.Width - 1);
  SafeRight := EnsureRange(CB.Right, SafeLeft, ABmp.Width - 1);

  for Py := SafeTop to SafeBottom do
  begin
    if SafeBottom > SafeTop then
      T := 1.0 - (Py - SafeTop) / (SafeBottom - SafeTop)
    else
      T := 0.5;
    LutIdx := EnsureRange(Round(T * 255.0), 0, 255);
    if ADiverging then
      C := CoolwarmLUT[LutIdx]
    else
      C := ViridisLUT[LutIdx];
    RowPtr := ABmp.ScanLine[Py];
    for Px := SafeLeft to SafeRight do
    begin
      RowPtr[3 * Px] := C.B;
      RowPtr[3 * Px + 1] := C.G;
      RowPtr[3 * Px + 2] := C.R;
    end;
  end;

  ABmp.Canvas.Pen.Color := ColAxis;
  ABmp.Canvas.Pen.Style := psSolid;
  ABmp.Canvas.Pen.Width := 1;
  ABmp.Canvas.Brush.Style := bsClear;
  ABmp.Canvas.Rectangle(SafeLeft, SafeTop, SafeRight + 1, SafeBottom + 1);

  ABmp.Canvas.Font.Size := 8;
  ABmp.Canvas.Font.Style := [];
  ABmp.Canvas.Font.Color := ColText;
  ABmp.Canvas.TextOut(SafeRight + 5, SafeTop - 4,
    Format('%.4g', [SafeFinite(VMax)], TFormatSettings.Invariant));
  ABmp.Canvas.TextOut(SafeRight + 5, (SafeTop + SafeBottom) div 2 - 6,
    Format('%.4g', [SafeFinite(0.5 * (VMin + VMax))], TFormatSettings.Invariant));
  ABmp.Canvas.TextOut(SafeRight + 5, SafeBottom - 10,
    Format('%.4g', [SafeFinite(VMin)], TFormatSettings.Invariant));
  if AUnitLabel <> '' then
    ABmp.Canvas.TextOut(SafeLeft, Max(2, SafeTop - 16), AUnitLabel);
end;

function ExtractFluxFieldData(const APipe: TPvdGuiPipelineResult;
  AField: TFluxMapField; ASpeciesIdx, ALayerIdx: Integer;
  out AData: TArray<Double>; out ATitle, AUnit: string): Boolean;
var
  I, N, Expected, SrcIdx: Integer;
  SpecName, SrcName, MatSym: string;
begin
  AData := nil;
  Expected := APipe.Transport.GridNx * APipe.Transport.GridNy;

  case AField of
    fmfThicknessA:
      begin
        if (ALayerIdx > 0) and ((ALayerIdx - 1) <= High(APipe.Transport.SourceThicknessAngstrom)) then
        begin
          SrcIdx := ALayerIdx - 1;
          AData := APipe.Transport.SourceThicknessAngstrom[SrcIdx];
          if SrcIdx <= High(APipe.Project.Sources) then
          begin
            SrcName := APipe.Project.Sources[SrcIdx].Name;
            MatSym := APipe.Project.Sources[SrcIdx].MaterialSymbol;
            ATitle := Format('Layer %d Thickness: %s (%s)', [SrcIdx, SrcName, MatSym]);
          end
          else if SrcIdx <= High(APipe.Transport.SourceNames) then
            ATitle := Format('Layer %d Thickness (%s)', [SrcIdx, APipe.Transport.SourceNames[SrcIdx]])
          else
            ATitle := Format('Layer %d Thickness', [SrcIdx]);
        end
        else
        begin
          AData := APipe.Transport.ThicknessAngstrom;
          if Length(APipe.Transport.SourceThicknessAngstrom) > 1 then
            ATitle := 'Total Thickness Map (All Layers)'
          else
            ATitle := 'Film Thickness Map';
        end;
        AUnit := 'A';
      end;
    fmfBladeRampA:
      begin
        if APipe.HasBladeRampMap then
          AData := APipe.BladeRampThicknessAngstrom;
        ATitle := 'Blade Ramp Thickness Map';
        AUnit := 'A';
      end;
    fmfMeanEnergyEv:
      begin
        AData := APipe.Transport.MeanEnergyEv;
        ATitle := 'Mean Arrival Energy';
        AUnit := 'eV';
      end;
    fmfDepEnergyEv:
      begin
        AData := APipe.Transport.DepEnergyPerAtomEv;
        ATitle := 'Deposited Energy per Atom';
        AUnit := 'eV/atom';
      end;
    fmfPeeningPStar:
      begin
        AData := APipe.Transport.PeeningMomentumPStar;
        ATitle := 'Peening Momentum Parameter P*';
        AUnit := 'P*';
      end;
    fmfMeanAngleDeg:
      begin
        N := Length(APipe.Transport.MeanPolarRad);
        SetLength(AData, N);
        for I := 0 to N - 1 do
          AData[I] := RadToDeg(SafeFinite(APipe.Transport.MeanPolarRad[I]));
        ATitle := 'Mean Polar Incidence Angle';
        AUnit := 'deg';
      end;
    fmfThetaO:
      begin
        AData := APipe.Transport.SubstrateThetaO;
        ATitle := 'Substrate Oxygen Coverage (theta_O)';
        AUnit := 'frac';
      end;
    fmfThetaN:
      begin
        AData := APipe.Transport.SubstrateThetaN;
        ATitle := 'Substrate Nitrogen Coverage (theta_N)';
        AUnit := 'frac';
      end;
    fmfSpeciesFlux:
      begin
        if (ASpeciesIdx >= 0) and (ASpeciesIdx <= High(APipe.Transport.FluxBySpecies)) then
        begin
          AData := APipe.Transport.FluxBySpecies[ASpeciesIdx];
          if ASpeciesIdx <= High(APipe.Transport.SpeciesNames) then
            SpecName := APipe.Transport.SpeciesNames[ASpeciesIdx]
          else
            SpecName := Format('Species %d', [ASpeciesIdx]);
        end
        else
          SpecName := 'Species';
        ATitle := Format('Species Flux: %s', [SpecName]);
        AUnit := 'mm^-2 s^-1';
      end;
  end;

  Result := (APipe.Transport.GridNx >= 1) and (APipe.Transport.GridNy >= 1) and
    (Expected > 0) and (Length(AData) >= Expected);
end;

function SampleRegularGridBilinear(const AData: TArray<Double>;
  ANx, ANy: Integer; AFx, AFy: Double): Double;
var
  X0, Y0, X1, Y1: Integer;
  Tx, Ty, V00, V10, V01, V11: Double;
begin
  if (ANx <= 0) or (ANy <= 0) or (Length(AData) < ANx * ANy) then
    Exit(0.0);
  AFx := EnsureRange(AFx, 0.0, ANx - 1);
  AFy := EnsureRange(AFy, 0.0, ANy - 1);
  X0 := Floor(AFx);
  Y0 := Floor(AFy);
  X1 := Min(ANx - 1, X0 + 1);
  Y1 := Min(ANy - 1, Y0 + 1);
  Tx := AFx - X0;
  Ty := AFy - Y0;
  V00 := SafeFinite(AData[Y0 * ANx + X0]);
  V10 := SafeFinite(AData[Y0 * ANx + X1]);
  V01 := SafeFinite(AData[Y1 * ANx + X0]);
  V11 := SafeFinite(AData[Y1 * ANx + X1]);
  Result := (1.0 - Ty) * ((1.0 - Tx) * V00 + Tx * V10) +
            Ty * ((1.0 - Tx) * V01 + Tx * V11);
end;

function RenderChamber3DBitmap(const AProject: TPvdProject;
  AAzimuthDeg, AElevationDeg: Double; AShowCrossSection: Boolean;
  AWidth, AHeight: Integer): TBitmap;
var
  PR: TRect;
  RCham, HCham, SubW, SubH, BladeGap, BladeEdge: Double;
  AzRad, ElRad, CosAz, SinAz, CosEl, SinEl: Double;
  Scale, CenterPx, CenterPy, HalfZ: Double;
  I, K, Segs: Integer;
  Src: TPvdSourceProject;
  P0, P1, PLocal, PWorld, PNorm: TVec3;
  Pts: TArray<TPoint>;
  PtA, PtB: TPoint;
  SubRectPts: array[0..4] of TPoint;
  BladePts: array[0..4] of TPoint;
  TitleStr: string;
  ChimEn: Boolean;
  ChimR, ChimH, ChimBotZ, ChimTopZ, SubCx, SubCy, HolderRad, ShutterRad, ApX, ApY, ApR, DiskR, OrbitR: Double;
  CosH, SinH: Double;
  AllSrcPoses: TArray<TSourcePose>;
  CompMask: TCompiledMask;
  MaskOrig, MaskU, MaskV, MaskN: TVec3;
  MaskLoops: TArray<TMaskLoop2D>;
  MaskPts: TArray<TPoint>;
  ML, MP: Integer;

  function Proj3DSafe(const V: TVec3): TPoint;
  var
    Xr, Yr, Zr, Zc, PxF, PyF: Double;
  begin
    Zc := SafeFinite(V.Z) - HalfZ;
    Xr := SafeFinite(V.X) * CosAz - SafeFinite(V.Y) * SinAz;
    Yr := SafeFinite(V.X) * SinAz + SafeFinite(V.Y) * CosAz;
    Zr := Zc * CosEl + Yr * SinEl;
    PxF := SafeFinite(CenterPx + Xr * Scale);
    PyF := SafeFinite(CenterPy - Zr * Scale);
    Result.X := Round(EnsureRange(PxF, -16384.0, 16384.0));
    Result.Y := Round(EnsureRange(PyF, -16384.0, 16384.0));
  end;

begin
  Result := CreateCanvasBitmap(AWidth, AHeight);
  try
    RCham := SafeFinite(AProject.Chamber.ChamberRadiusMm);
    if RCham <= 1.0 then
      RCham := 225.0;
    HCham := SafeFinite(AProject.Chamber.ChamberHeightMm);
    if HCham <= 1.0 then
      HCham := 350.0;
    SubW := SafeFinite(AProject.Substrate.WidthXMm);
    if SubW <= 0.0 then
      SubW := SafeFinite(AProject.Chamber.SubstrateWidthXMm);
    if SubW <= 0.0 then
      SubW := 20.0;
    SubH := SafeFinite(AProject.Substrate.WidthYMm);
    if SubH <= 0.0 then
      SubH := SafeFinite(AProject.Chamber.SubstrateWidthYMm);
    if SubH <= 0.0 then
      SubH := 36.0;
    BladeGap := Max(0.0, SafeFinite(AProject.Chamber.BladeGapZMm));
    BladeEdge := SafeFinite(AProject.Chamber.BladeEdgeXMm);

    if AShowCrossSection then
    begin
      PR := SafePlotRect(66, 44, Result.Width - 24, Result.Height - 48, Result.Width, Result.Height);
      TitleStr := Format('Chamber X-Z Cross Section (R=%.0f mm, H=%.0f mm)',
        [RCham, HCham], TFormatSettings.Invariant);
      DrawAxesAndGrid(Result.Canvas, PR, -RCham * 1.08, RCham * 1.08, -15.0, HCham * 1.06,
        'X (mm)', 'Z (mm)', TitleStr);

      Result.Canvas.Pen.Color := ColSteel;
      Result.Canvas.Pen.Style := psSolid;
      Result.Canvas.Pen.Width := 2;
      Result.Canvas.Brush.Style := bsClear;
      Result.Canvas.Rectangle(
        MapX(-RCham, -RCham * 1.08, RCham * 1.08, PR),
        MapY(HCham, -15.0, HCham * 1.06, PR),
        MapX(RCham, -RCham * 1.08, RCham * 1.08, PR),
        MapY(0.0, -15.0, HCham * 1.06, PR));

      OrbitR := Max(0.0, SafeFinite(AProject.Chamber.CarouselOrbitRadiusMm));
      HolderRad := DegToRad(SafeFinite(AProject.Chamber.HolderAngleDeg));
      ShutterRad := DegToRad(SafeFinite(AProject.Chamber.ShutterAngleDeg));
      DiskR := Max(0.0, SafeFinite(AProject.Chamber.ShutterDiskRadiusMm));
      ApR := Max(0.0, SafeFinite(AProject.Chamber.ShutterApertureRadiusMm));
      if AProject.Chamber.CarouselEnabled and (OrbitR > 0.0) then
      begin
        SubCx := OrbitR * Cos(HolderRad);
        SubCy := OrbitR * Sin(HolderRad);
      end
      else
      begin
        SubCx := 0.0;
        SubCy := 0.0;
      end;

      Result.Canvas.Pen.Color := ColBlue;
      Result.Canvas.Pen.Width := 4;
      Result.Canvas.MoveTo(
        MapX(SubCx - 0.5 * SubW, -RCham * 1.08, RCham * 1.08, PR),
        MapY(0.0, -15.0, HCham * 1.06, PR));
      Result.Canvas.LineTo(
        MapX(SubCx + 0.5 * SubW, -RCham * 1.08, RCham * 1.08, PR),
        MapY(0.0, -15.0, HCham * 1.06, PR));

      if AProject.Chamber.BladeEnabled then
      begin
        Result.Canvas.Pen.Color := ColBladeFill;
        Result.Canvas.Pen.Width := 3;
        Result.Canvas.MoveTo(
          MapX(-RCham * 0.92, -RCham * 1.08, RCham * 1.08, PR),
          MapY(BladeGap, -15.0, HCham * 1.06, PR));
        Result.Canvas.LineTo(
          MapX(EnsureRange(BladeEdge, -RCham, RCham), -RCham * 1.08, RCham * 1.08, PR),
          MapY(BladeGap, -15.0, HCham * 1.06, PR));
      end;

      if AProject.Chamber.ShutterZMm > 0.0 then
      begin
        Result.Canvas.Pen.Color := ColOrange;
        Result.Canvas.Pen.Width := 2;
        if (AProject.Chamber.ShutterModel = shmRotaryAperture) and (DiskR > 0.0) then
        begin
          Result.Canvas.Pen.Style := psSolid;
          ApX := OrbitR * Cos(ShutterRad);
          ApY := OrbitR * Sin(ShutterRad);
          if (Abs(ApY) < ApR) and (ApR > 0.0) then
          begin
            Result.Canvas.MoveTo(
              MapX(-DiskR, -RCham * 1.08, RCham * 1.08, PR),
              MapY(AProject.Chamber.ShutterZMm, -15.0, HCham * 1.06, PR));
            Result.Canvas.LineTo(
              MapX(Max(-DiskR, ApX - Sqrt(Sqr(ApR) - Sqr(ApY))), -RCham * 1.08, RCham * 1.08, PR),
              MapY(AProject.Chamber.ShutterZMm, -15.0, HCham * 1.06, PR));
            Result.Canvas.MoveTo(
              MapX(Min(DiskR, ApX + Sqrt(Sqr(ApR) - Sqr(ApY))), -RCham * 1.08, RCham * 1.08, PR),
              MapY(AProject.Chamber.ShutterZMm, -15.0, HCham * 1.06, PR));
            Result.Canvas.LineTo(
              MapX(DiskR, -RCham * 1.08, RCham * 1.08, PR),
              MapY(AProject.Chamber.ShutterZMm, -15.0, HCham * 1.06, PR));
          end
          else
          begin
            Result.Canvas.MoveTo(
              MapX(-DiskR, -RCham * 1.08, RCham * 1.08, PR),
              MapY(AProject.Chamber.ShutterZMm, -15.0, HCham * 1.06, PR));
            Result.Canvas.LineTo(
              MapX(DiskR, -RCham * 1.08, RCham * 1.08, PR),
              MapY(AProject.Chamber.ShutterZMm, -15.0, HCham * 1.06, PR));
          end;
        end
        else
        begin
          if AProject.Chamber.ShutterOpen then
            Result.Canvas.Pen.Style := psDot
          else
            Result.Canvas.Pen.Style := psSolid;
          Result.Canvas.MoveTo(
            MapX(-RCham * 0.5, -RCham * 1.08, RCham * 1.08, PR),
            MapY(AProject.Chamber.ShutterZMm, -15.0, HCham * 1.06, PR));
          Result.Canvas.LineTo(
            MapX(RCham * 0.5, -RCham * 1.08, RCham * 1.08, PR),
            MapY(AProject.Chamber.ShutterZMm, -15.0, HCham * 1.06, PR));
        end;
        Result.Canvas.Pen.Style := psSolid;
      end;

      for I := 0 to High(AProject.Sources) do
      begin
        Src := AProject.Sources[I];
        P0 := TransformLocalToWorldPos(Src.Pose, TVec3.Create(-Src.Pose.TargetRadiusMm, 0.0, 0.0));
        P1 := TransformLocalToWorldPos(Src.Pose, TVec3.Create(Src.Pose.TargetRadiusMm, 0.0, 0.0));
        Result.Canvas.Pen.Color := ColRed;
        Result.Canvas.Pen.Width := 4;
        Result.Canvas.MoveTo(
          MapX(P0.X, -RCham * 1.08, RCham * 1.08, PR),
          MapY(P0.Z, -15.0, HCham * 1.06, PR));
        Result.Canvas.LineTo(
          MapX(P1.X, -RCham * 1.08, RCham * 1.08, PR),
          MapY(P1.Z, -15.0, HCham * 1.06, PR));

        PNorm := TransformLocalToWorldDir(Src.Pose, TVec3.Create(0.0, 0.0, 1.0));
        Result.Canvas.Pen.Color := ColGreen;
        Result.Canvas.Pen.Width := 2;
        Result.Canvas.MoveTo(
          MapX(Src.Pose.CenterXMm, -RCham * 1.08, RCham * 1.08, PR),
          MapY(Src.Pose.LiftZMm, -15.0, HCham * 1.06, PR));
        Result.Canvas.LineTo(
          MapX(Src.Pose.CenterXMm + PNorm.X * 45.0, -RCham * 1.08, RCham * 1.08, PR),
          MapY(Src.Pose.LiftZMm + PNorm.Z * 45.0, -15.0, HCham * 1.06, PR));

        ResolveSourceChimney(AProject.Chamber, Src.Pose, ChimEn, ChimR, ChimH, ChimBotZ);
        if ChimEn and (ChimR > 0.0) and ((ChimBotZ > 0.0) or (ChimH > 0.0)) then
        begin
          Result.Canvas.Pen.Color := ColSteel;
          Result.Canvas.Pen.Width := 1;
          if ChimBotZ > 0.0 then
          begin
            ChimTopZ := Max(Src.Pose.LiftZMm + 5.0, ChimBotZ + Max(ChimH, 120.0));
            Result.Canvas.MoveTo(
              MapX(Src.Pose.CenterXMm - ChimR, -RCham * 1.08, RCham * 1.08, PR),
              MapY(ChimBotZ, -15.0, HCham * 1.06, PR));
            Result.Canvas.LineTo(
              MapX(Src.Pose.CenterXMm - ChimR, -RCham * 1.08, RCham * 1.08, PR),
              MapY(ChimTopZ, -15.0, HCham * 1.06, PR));
            Result.Canvas.MoveTo(
              MapX(Src.Pose.CenterXMm + ChimR, -RCham * 1.08, RCham * 1.08, PR),
              MapY(ChimBotZ, -15.0, HCham * 1.06, PR));
            Result.Canvas.LineTo(
              MapX(Src.Pose.CenterXMm + ChimR, -RCham * 1.08, RCham * 1.08, PR),
              MapY(ChimTopZ, -15.0, HCham * 1.06, PR));
          end
          else
          begin
            P0 := TransformLocalToWorldPos(Src.Pose, TVec3.Create(-ChimR, 0.0, 0.0));
            P1 := TransformLocalToWorldPos(Src.Pose, TVec3.Create(-ChimR, 0.0, ChimH));
            Result.Canvas.MoveTo(
              MapX(P0.X, -RCham * 1.08, RCham * 1.08, PR),
              MapY(P0.Z, -15.0, HCham * 1.06, PR));
            Result.Canvas.LineTo(
              MapX(P1.X, -RCham * 1.08, RCham * 1.08, PR),
              MapY(P1.Z, -15.0, HCham * 1.06, PR));
            P0 := TransformLocalToWorldPos(Src.Pose, TVec3.Create(ChimR, 0.0, 0.0));
            P1 := TransformLocalToWorldPos(Src.Pose, TVec3.Create(ChimR, 0.0, ChimH));
            Result.Canvas.MoveTo(
              MapX(P0.X, -RCham * 1.08, RCham * 1.08, PR),
              MapY(P0.Z, -15.0, HCham * 1.06, PR));
            Result.Canvas.LineTo(
              MapX(P1.X, -RCham * 1.08, RCham * 1.08, PR),
              MapY(P1.Z, -15.0, HCham * 1.06, PR));
          end;
        end;
      end;

      for I := 0 to High(AProject.MdProbes) do
      begin
        PtA.X := MapX(AProject.MdProbes[I].XMm, -RCham * 1.08, RCham * 1.08, PR);
        PtA.Y := MapY(0.0, -15.0, HCham * 1.06, PR);
        Result.Canvas.Pen.Color := ColPurple;
        Result.Canvas.Brush.Color := ColPurple;
        Result.Canvas.Brush.Style := bsSolid;
        Result.Canvas.Ellipse(PtA.X - 3, PtA.Y - 3, PtA.X + 4, PtA.Y + 4);
      end;

      if Length(AProject.Masks) > 0 then
      begin
        SetLength(AllSrcPoses, Length(AProject.Sources));
        for I := 0 to High(AProject.Sources) do
          AllSrcPoses[I] := AProject.Sources[I].Pose;
        Result.Canvas.Pen.Color := ColPurple;
        Result.Canvas.Pen.Width := 3;
        Result.Canvas.Pen.Style := psSolid;
        for I := 0 to High(AProject.Masks) do
        begin
          if not AProject.Masks[I].Enabled then
            Continue;
          CompMask := CompileMaskToSdf(AProject.Masks[I], I, False, 16);
          if ResolveCompiledMaskPlane(AProject.Chamber, AllSrcPoses, CompMask,
               ShutterRad, HolderRad, MaskOrig, MaskU, MaskV, MaskN) then
          begin
            P0 := MaskOrig.Add(MaskU.Scale(-AProject.Masks[I].OuterRadiusMm));
            P1 := MaskOrig.Add(MaskU.Scale(AProject.Masks[I].OuterRadiusMm));
            Result.Canvas.MoveTo(
              MapX(P0.X, -RCham * 1.08, RCham * 1.08, PR),
              MapY(P0.Z, -15.0, HCham * 1.06, PR));
            Result.Canvas.LineTo(
              MapX(P1.X, -RCham * 1.08, RCham * 1.08, PR),
              MapY(P1.Z, -15.0, HCham * 1.06, PR));
          end;
        end;
        Result.Canvas.Pen.Width := 1;
      end;

      Exit;
    end;

    PR := SafePlotRect(20, 38, Result.Width - 20, Result.Height - 24, Result.Width, Result.Height);
    Result.Canvas.Brush.Color := ColPlotBg;
    Result.Canvas.Brush.Style := bsSolid;
    Result.Canvas.Pen.Color := ColAxis;
    Result.Canvas.Pen.Width := 1;
    Result.Canvas.Rectangle(PR.Left, PR.Top, PR.Right + 1, PR.Bottom + 1);

    AzRad := DegToRad(SafeFinite(AAzimuthDeg));
    ElRad := DegToRad(EnsureRange(SafeFinite(AElevationDeg), -85.0, 85.0));
    CosAz := Cos(AzRad);
    SinAz := Sin(AzRad);
    CosEl := Cos(ElRad);
    SinEl := Sin(ElRad);

    HalfZ := 0.5 * HCham;
    Scale := Min(PR.Width / Max(1.0, 2.35 * RCham), PR.Height / Max(1.0, 1.35 * (HCham + 0.5 * RCham)));
    CenterPx := 0.5 * (PR.Left + PR.Right);
    CenterPy := 0.5 * (PR.Top + PR.Bottom);

    Segs := 48;
    SetLength(Pts, Segs + 1);

    Result.Canvas.Pen.Color := $00C8C8C8;
    Result.Canvas.Pen.Width := 1;
    Result.Canvas.Pen.Style := psSolid;
    for K := 0 to Segs do
    begin
      PWorld := TVec3.Create(RCham * Cos(2.0 * Pi * K / Segs),
                             RCham * Sin(2.0 * Pi * K / Segs), 0.0);
      Pts[K] := Proj3DSafe(PWorld);
    end;
    Result.Canvas.Polyline(Pts);

    for K := 0 to Segs do
    begin
      PWorld := TVec3.Create(RCham * Cos(2.0 * Pi * K / Segs),
                             RCham * Sin(2.0 * Pi * K / Segs), HCham);
      Pts[K] := Proj3DSafe(PWorld);
    end;
    Result.Canvas.Polyline(Pts);

    for K := 0 to 3 do
    begin
      P0 := TVec3.Create(RCham * Cos(0.5 * Pi * K), RCham * Sin(0.5 * Pi * K), 0.0);
      P1 := TVec3.Create(P0.X, P0.Y, HCham);
      PtA := Proj3DSafe(P0);
      PtB := Proj3DSafe(P1);
      Result.Canvas.MoveTo(PtA.X, PtA.Y);
      Result.Canvas.LineTo(PtB.X, PtB.Y);
    end;

    OrbitR := Max(0.0, SafeFinite(AProject.Chamber.CarouselOrbitRadiusMm));
    HolderRad := DegToRad(SafeFinite(AProject.Chamber.HolderAngleDeg));
    ShutterRad := DegToRad(SafeFinite(AProject.Chamber.ShutterAngleDeg));
    DiskR := Max(0.0, SafeFinite(AProject.Chamber.ShutterDiskRadiusMm));
    ApR := Max(0.0, SafeFinite(AProject.Chamber.ShutterApertureRadiusMm));
    if AProject.Chamber.CarouselEnabled and (OrbitR > 0.0) then
    begin
      Result.Canvas.Pen.Color := $00A0B8D0;
      Result.Canvas.Pen.Style := psDot;
      Result.Canvas.Pen.Width := 1;
      for K := 0 to Segs do
      begin
        PWorld := TVec3.Create(OrbitR * Cos(2.0 * Pi * K / Segs),
                               OrbitR * Sin(2.0 * Pi * K / Segs), 0.0);
        Pts[K] := Proj3DSafe(PWorld);
      end;
      Result.Canvas.Polyline(Pts);
      Result.Canvas.Pen.Style := psSolid;
      CosH := Cos(HolderRad);
      SinH := Sin(HolderRad);
      SubCx := OrbitR * CosH;
      SubCy := OrbitR * SinH;
      SubRectPts[0] := Proj3DSafe(TVec3.Create(SubCx - 0.5 * SubW * CosH + 0.5 * SubH * SinH, SubCy - 0.5 * SubW * SinH - 0.5 * SubH * CosH, 0.0));
      SubRectPts[1] := Proj3DSafe(TVec3.Create(SubCx + 0.5 * SubW * CosH + 0.5 * SubH * SinH, SubCy + 0.5 * SubW * SinH - 0.5 * SubH * CosH, 0.0));
      SubRectPts[2] := Proj3DSafe(TVec3.Create(SubCx + 0.5 * SubW * CosH - 0.5 * SubH * SinH, SubCy + 0.5 * SubW * SinH + 0.5 * SubH * CosH, 0.0));
      SubRectPts[3] := Proj3DSafe(TVec3.Create(SubCx - 0.5 * SubW * CosH - 0.5 * SubH * SinH, SubCy - 0.5 * SubW * SinH + 0.5 * SubH * CosH, 0.0));
    end
    else
    begin
      SubRectPts[0] := Proj3DSafe(TVec3.Create(-0.5 * SubW, -0.5 * SubH, 0.0));
      SubRectPts[1] := Proj3DSafe(TVec3.Create( 0.5 * SubW, -0.5 * SubH, 0.0));
      SubRectPts[2] := Proj3DSafe(TVec3.Create( 0.5 * SubW,  0.5 * SubH, 0.0));
      SubRectPts[3] := Proj3DSafe(TVec3.Create(-0.5 * SubW,  0.5 * SubH, 0.0));
    end;
    SubRectPts[4] := SubRectPts[0];
    Result.Canvas.Brush.Color := ColSubstrateFill;
    Result.Canvas.Brush.Style := bsSolid;
    Result.Canvas.Pen.Color := ColBlue;
    Result.Canvas.Pen.Width := 2;
    Result.Canvas.Polygon(Slice(SubRectPts, 4));

    if (AProject.Chamber.ShutterModel = shmRotaryAperture) and
       (AProject.Chamber.ShutterZMm > 0.0) and (DiskR > 0.0) then
    begin
      Result.Canvas.Brush.Style := bsClear;
      Result.Canvas.Pen.Color := ColOrange;
      Result.Canvas.Pen.Width := 2;
      for K := 0 to Segs do
      begin
        PWorld := TVec3.Create(DiskR * Cos(2.0 * Pi * K / Segs),
                               DiskR * Sin(2.0 * Pi * K / Segs),
                               AProject.Chamber.ShutterZMm);
        Pts[K] := Proj3DSafe(PWorld);
      end;
      Result.Canvas.Polyline(Pts);

      PtA := Proj3DSafe(TVec3.Create(0.0, 0.0, AProject.Chamber.ShutterZMm));
      PtB := Proj3DSafe(TVec3.Create(0.0, 0.0, HCham));
      Result.Canvas.Pen.Color := ColSteel;
      Result.Canvas.Pen.Width := 2;
      Result.Canvas.MoveTo(PtA.X, PtA.Y);
      Result.Canvas.LineTo(PtB.X, PtB.Y);

      if ApR > 0.0 then
      begin
        ApX := OrbitR * Cos(ShutterRad);
        ApY := OrbitR * Sin(ShutterRad);
        for K := 0 to Segs do
        begin
          PWorld := TVec3.Create(ApX + ApR * Cos(2.0 * Pi * K / Segs),
                                 ApY + ApR * Sin(2.0 * Pi * K / Segs),
                                 AProject.Chamber.ShutterZMm);
          Pts[K] := Proj3DSafe(PWorld);
        end;
        Result.Canvas.Pen.Color := ColGreen;
        Result.Canvas.Pen.Width := 2;
        Result.Canvas.Polyline(Pts);
      end;
    end;

    if AProject.Chamber.BladeEnabled then
    begin
      BladePts[0] := Proj3DSafe(TVec3.Create(-RCham * 0.65, -0.75 * SubH, BladeGap));
      BladePts[1] := Proj3DSafe(TVec3.Create(EnsureRange(BladeEdge, -RCham, RCham), -0.75 * SubH, BladeGap));
      BladePts[2] := Proj3DSafe(TVec3.Create(EnsureRange(BladeEdge, -RCham, RCham),  0.75 * SubH, BladeGap));
      BladePts[3] := Proj3DSafe(TVec3.Create(-RCham * 0.65,  0.75 * SubH, BladeGap));
      BladePts[4] := BladePts[0];
      Result.Canvas.Brush.Color := $00D8D8D8;
      Result.Canvas.Brush.Style := bsSolid;
      Result.Canvas.Pen.Color := ColBladeFill;
      Result.Canvas.Pen.Width := 2;
      Result.Canvas.Polygon(Slice(BladePts, 4));
    end;

    for I := 0 to High(AProject.MdProbes) do
    begin
      PtA := Proj3DSafe(TVec3.Create(AProject.MdProbes[I].XMm, AProject.MdProbes[I].YMm, 0.0));
      Result.Canvas.Brush.Color := ColPurple;
      Result.Canvas.Brush.Style := bsSolid;
      Result.Canvas.Pen.Color := ColText;
      Result.Canvas.Pen.Width := 1;
      Result.Canvas.Ellipse(PtA.X - 3, PtA.Y - 3, PtA.X + 4, PtA.Y + 4);
    end;

    for I := 0 to High(AProject.Sources) do
    begin
      Src := AProject.Sources[I];
      for K := 0 to Segs do
      begin
        PLocal := TVec3.Create(
          Src.Pose.TargetRadiusMm * Cos(2.0 * Pi * K / Segs),
          Src.Pose.TargetRadiusMm * Sin(2.0 * Pi * K / Segs),
          0.0);
        Pts[K] := Proj3DSafe(TransformLocalToWorldPos(Src.Pose, PLocal));
      end;
      Result.Canvas.Brush.Color := ColTargetFill;
      Result.Canvas.Brush.Style := bsSolid;
      Result.Canvas.Pen.Color := ColRed;
      Result.Canvas.Pen.Width := 2;
      Result.Canvas.Polygon(Copy(Pts, 0, Segs));

      ResolveSourceChimney(AProject.Chamber, Src.Pose, ChimEn, ChimR, ChimH, ChimBotZ);
      if ChimEn and (ChimR > 0.0) and ((ChimBotZ > 0.0) or (ChimH > 0.0)) then
      begin
        Result.Canvas.Brush.Style := bsClear;
        Result.Canvas.Pen.Color := ColSteel;
        Result.Canvas.Pen.Width := 1;
        if ChimBotZ > 0.0 then
        begin
          ChimTopZ := Max(Src.Pose.LiftZMm + 5.0, ChimBotZ + Max(ChimH, 120.0));
          for K := 0 to Segs do
          begin
            PWorld := TVec3.Create(
              Src.Pose.CenterXMm + ChimR * Cos(2.0 * Pi * K / Segs),
              Src.Pose.CenterYMm + ChimR * Sin(2.0 * Pi * K / Segs),
              ChimBotZ);
            Pts[K] := Proj3DSafe(PWorld);
          end;
          Result.Canvas.Polyline(Pts);
          for K := 0 to Segs do
          begin
            PWorld := TVec3.Create(
              Src.Pose.CenterXMm + ChimR * Cos(2.0 * Pi * K / Segs),
              Src.Pose.CenterYMm + ChimR * Sin(2.0 * Pi * K / Segs),
              ChimTopZ);
            Pts[K] := Proj3DSafe(PWorld);
          end;
          Result.Canvas.Polyline(Pts);
          for K := 0 to 3 do
          begin
            PtA := Proj3DSafe(TVec3.Create(
              Src.Pose.CenterXMm + ChimR * Cos(0.5 * Pi * K),
              Src.Pose.CenterYMm + ChimR * Sin(0.5 * Pi * K),
              ChimBotZ));
            PtB := Proj3DSafe(TVec3.Create(
              Src.Pose.CenterXMm + ChimR * Cos(0.5 * Pi * K),
              Src.Pose.CenterYMm + ChimR * Sin(0.5 * Pi * K),
              ChimTopZ));
            Result.Canvas.MoveTo(PtA.X, PtA.Y);
            Result.Canvas.LineTo(PtB.X, PtB.Y);
          end;
        end
        else
        begin
          for K := 0 to Segs do
          begin
            PLocal := TVec3.Create(
              ChimR * Cos(2.0 * Pi * K / Segs),
              ChimR * Sin(2.0 * Pi * K / Segs),
              ChimH);
            Pts[K] := Proj3DSafe(TransformLocalToWorldPos(Src.Pose, PLocal));
          end;
          Result.Canvas.Polyline(Pts);
        end;
      end;

      P0 := TVec3.Create(Src.Pose.CenterXMm, Src.Pose.CenterYMm, Src.Pose.LiftZMm);
      PNorm := TransformLocalToWorldDir(Src.Pose, TVec3.Create(0.0, 0.0, 1.0));
      P1 := P0.Add(PNorm.Scale(45.0));
      PtA := Proj3DSafe(P0);
      PtB := Proj3DSafe(P1);
      Result.Canvas.Pen.Color := ColGreen;
      Result.Canvas.Pen.Width := 2;
      Result.Canvas.MoveTo(PtA.X, PtA.Y);
      Result.Canvas.LineTo(PtB.X, PtB.Y);
    end;

    if Length(AProject.Masks) > 0 then
    begin
      SetLength(AllSrcPoses, Length(AProject.Sources));
      for I := 0 to High(AProject.Sources) do
        AllSrcPoses[I] := AProject.Sources[I].Pose;
      Result.Canvas.Brush.Style := bsClear;
      Result.Canvas.Pen.Color := ColPurple;
      Result.Canvas.Pen.Style := psSolid;
      Result.Canvas.Pen.Width := 2;
      for I := 0 to High(AProject.Masks) do
      begin
        if not AProject.Masks[I].Enabled then
          Continue;
        CompMask := CompileMaskToSdf(AProject.Masks[I], I, False, 16);
        if not ResolveCompiledMaskPlane(AProject.Chamber, AllSrcPoses, CompMask,
                 ShutterRad, HolderRad, MaskOrig, MaskU, MaskV, MaskN) then
          Continue;
        if AProject.Masks[I].OuterRadiusMm > 0.0 then
        begin
          Result.Canvas.Pen.Style := psDot;
          Result.Canvas.Pen.Width := 1;
          for K := 0 to Segs do
          begin
            PWorld := MaskOrig
              .Add(MaskU.Scale(AProject.Masks[I].OuterRadiusMm * Cos(2.0 * Pi * K / Segs)))
              .Add(MaskV.Scale(AProject.Masks[I].OuterRadiusMm * Sin(2.0 * Pi * K / Segs)));
            Pts[K] := Proj3DSafe(PWorld);
          end;
          Result.Canvas.Polyline(Pts);
        end;
        Result.Canvas.Pen.Style := psSolid;
        Result.Canvas.Pen.Width := 2;
        MaskLoops := ExtractMaskContours2D(AProject.Masks[I], 48);
        for ML := 0 to High(MaskLoops) do
        begin
          if Length(MaskLoops[ML]) < 2 then
            Continue;
          SetLength(MaskPts, Length(MaskLoops[ML]) + 1);
          for MP := 0 to High(MaskLoops[ML]) do
          begin
            PWorld := MaskOrig
              .Add(MaskU.Scale(MaskLoops[ML][MP].U))
              .Add(MaskV.Scale(MaskLoops[ML][MP].V));
            MaskPts[MP] := Proj3DSafe(PWorld);
          end;
          MaskPts[High(MaskPts)] := MaskPts[0];
          Result.Canvas.Polyline(MaskPts);
        end;
      end;
      Result.Canvas.Pen.Width := 1;
    end;

    TitleStr := Format('3D Chamber View (Az=%.0f deg, El=%.0f deg, Sources=%d)',
      [SafeFinite(AAzimuthDeg), SafeFinite(AElevationDeg), Length(AProject.Sources)],
      TFormatSettings.Invariant);
    Result.Canvas.Brush.Style := bsClear;
    Result.Canvas.Font.Style := [fsBold];
    Result.Canvas.Font.Size := 10;
    Result.Canvas.Font.Color := ColText;
    Result.Canvas.TextOut(Max(8, PR.Left + (PR.Width - Result.Canvas.TextWidth(TitleStr)) div 2),
      10, TitleStr);

    if (PR.Width > 120) and (PR.Height > 100) then
    begin
      PtA := Point(PR.Left + 34, PR.Bottom - 26);
      Result.Canvas.Font.Style := [];
      Result.Canvas.Font.Size := 8;
      Result.Canvas.Pen.Width := 2;

      Result.Canvas.Pen.Color := ColRed;
      PtB := Point(PtA.X + Round(22.0 * CosAz), PtA.Y - Round(22.0 * SinAz * SinEl));
      Result.Canvas.MoveTo(PtA.X, PtA.Y);
      Result.Canvas.LineTo(PtB.X, PtB.Y);
      Result.Canvas.TextOut(PtB.X + 2, PtB.Y - 6, 'X');

      Result.Canvas.Pen.Color := ColGreen;
      PtB := Point(PtA.X - Round(22.0 * SinAz), PtA.Y - Round(22.0 * CosAz * SinEl));
      Result.Canvas.MoveTo(PtA.X, PtA.Y);
      Result.Canvas.LineTo(PtB.X, PtB.Y);
      Result.Canvas.TextOut(PtB.X + 2, PtB.Y - 6, 'Y');

      Result.Canvas.Pen.Color := ColBlue;
      PtB := Point(PtA.X, PtA.Y - Round(22.0 * CosEl));
      Result.Canvas.MoveTo(PtA.X, PtA.Y);
      Result.Canvas.LineTo(PtB.X, PtB.Y);
      Result.Canvas.TextOut(PtB.X + 2, PtB.Y - 6, 'Z');
    end;
  except
    Result.Free;
    raise;
  end;
end;

function RenderFluxMapBitmap(const APipe: TPvdGuiPipelineResult;
  AField: TFluxMapField; ASpeciesIdx: Integer;
  AWidth, AHeight: Integer; ALayerIdx: Integer): TBitmap;
var
  AvailPR, PR, CB: TRect;
  Data: TArray<Double>;
  Title, UnitStr: string;
  HasData: Boolean;
  Nx, Ny, I, Px, Py, LutIdx, ProbePx, ProbePy, ProbeRx, ProbeRy: Integer;
  PlotW, PlotH, PlotLeft, PlotTop: Integer;
  Wx, Wy, Scale, VMin, VMax, Span, V, T, Fx, Fy: Double;
  SavedDc: Integer;
  RowPtr: PByteArray;
  C: TRgbTriple;
begin
  EnsureColorLuts;
  Result := CreateCanvasBitmap(AWidth, AHeight);
  try
    AvailPR := SafePlotRect(66, 50, Result.Width - 104, Result.Height - 48, Result.Width, Result.Height);

    Wx := SafeFinite(APipe.Project.Substrate.WidthXMm);
    if Wx <= 0.0 then
      Wx := SafeFinite(APipe.Project.Chamber.SubstrateWidthXMm);
    if Wx <= 0.0 then
      Wx := 20.0;
    Wy := SafeFinite(APipe.Project.Substrate.WidthYMm);
    if Wy <= 0.0 then
      Wy := SafeFinite(APipe.Project.Chamber.SubstrateWidthYMm);
    if Wy <= 0.0 then
      Wy := 36.0;

    Scale := Min(AvailPR.Width / Max(1.0e-6, Wx), AvailPR.Height / Max(1.0e-6, Wy));
    PlotW := Max(24, Round(Wx * Scale));
    PlotH := Max(24, Round(Wy * Scale));
    PlotLeft := AvailPR.Left + (AvailPR.Width - PlotW) div 2;
    PlotTop := AvailPR.Top + (AvailPR.Height - PlotH) div 2;
    PR := Rect(PlotLeft, PlotTop, PlotLeft + PlotW, PlotTop + PlotH);
    CB := Rect(Min(Result.Width - 78, PR.Right + 14), PR.Top,
               Min(Result.Width - 62, PR.Right + 30), PR.Bottom);

    HasData := ExtractFluxFieldData(APipe, AField, ASpeciesIdx, ALayerIdx, Data, Title, UnitStr);
    if not HasData then
    begin
      DrawAxesAndGrid(Result.Canvas, PR, -0.5 * Wx, 0.5 * Wx, -0.5 * Wy, 0.5 * Wy,
        'X (mm)', 'Y (mm)', Format('%s (%.4g x %.4g mm, no data)', [Title, Wx, Wy], TFormatSettings.Invariant));
      Exit;
    end;

    Nx := APipe.Transport.GridNx;
    Ny := APipe.Transport.GridNy;
    VMin := SafeFinite(Data[0]);
    VMax := VMin;
    for I := 0 to Nx * Ny - 1 do
    begin
      V := SafeFinite(Data[I]);
      if V < VMin then VMin := V;
      if V > VMax then VMax := V;
    end;
    EnsureSpan(VMin, VMax);

    DrawAxesAndGrid(Result.Canvas, PR, -0.5 * Wx, 0.5 * Wx, -0.5 * Wy, 0.5 * Wy,
      'X (mm)', 'Y (mm)', Format('%s (%s, %.4g x %.4g mm)', [Title, UnitStr, Wx, Wy], TFormatSettings.Invariant));

    Span := VMax - VMin;
    if (not (Span > 0.0)) or IsNan(Span) or IsInfinite(Span) then
      Span := 1.0;
    for Py := Max(1, PR.Top + 1) to Min(Result.Height - 2, PR.Bottom - 1) do
    begin
      if PR.Height > 0 then
        Fy := (1.0 - (Py - PR.Top) / PR.Height) * Max(0, Ny - 1)
      else
        Fy := 0.0;
      RowPtr := Result.ScanLine[Py];
      for Px := Max(1, PR.Left + 1) to Min(Result.Width - 2, PR.Right - 1) do
      begin
        if PR.Width > 0 then
          Fx := ((Px - PR.Left) / PR.Width) * Max(0, Nx - 1)
        else
          Fx := 0.0;
        V := SampleRegularGridBilinear(Data, Nx, Ny, Fx, Fy);
        T := EnsureRange((SafeFinite(V) - VMin) / Span, 0.0, 1.0);
        LutIdx := EnsureRange(Round(T * 255.0), 0, 255);
        C := ViridisLUT[LutIdx];
        RowPtr[3 * Px] := C.B;
        RowPtr[3 * Px + 1] := C.G;
        RowPtr[3 * Px + 2] := C.R;
      end;
    end;

    if Length(APipe.Project.MdProbes) > 0 then
    begin
      SavedDc := SaveDC(Result.Canvas.Handle);
      try
        IntersectClipRect(Result.Canvas.Handle, PR.Left, PR.Top, PR.Right + 1, PR.Bottom + 1);
        for I := 0 to High(APipe.Project.MdProbes) do
        begin
          ProbePx := MapX(APipe.Project.MdProbes[I].XMm, -0.5 * Wx, 0.5 * Wx, PR);
          ProbePy := MapY(APipe.Project.MdProbes[I].YMm, -0.5 * Wy, 0.5 * Wy, PR);
          ProbeRx := Round(EnsureRange(SafeFinite((APipe.Project.MdProbes[I].RadiusMm / Wx) * PR.Width), 2.0, 4096.0));
          ProbeRy := Round(EnsureRange(SafeFinite((APipe.Project.MdProbes[I].RadiusMm / Wy) * PR.Height), 2.0, 4096.0));
          Result.Canvas.Brush.Style := bsClear;
          Result.Canvas.Pen.Color := clBlack;
          Result.Canvas.Pen.Style := psSolid;
          Result.Canvas.Pen.Width := 3;
          Result.Canvas.Ellipse(ProbePx - ProbeRx, ProbePy - ProbeRy,
                                ProbePx + ProbeRx, ProbePy + ProbeRy);
          Result.Canvas.Pen.Color := clWhite;
          Result.Canvas.Pen.Width := 1;
          Result.Canvas.Ellipse(ProbePx - ProbeRx, ProbePy - ProbeRy,
                                ProbePx + ProbeRx, ProbePy + ProbeRy);
        end;
      finally
        RestoreDC(Result.Canvas.Handle, SavedDc);
      end;
    end;

    Result.Canvas.Pen.Color := ColAxis;
    Result.Canvas.Pen.Style := psSolid;
    Result.Canvas.Pen.Width := 1;
    Result.Canvas.Brush.Style := bsClear;
    Result.Canvas.Rectangle(PR.Left, PR.Top, PR.Right + 1, PR.Bottom + 1);

    DrawColorbar(Result, CB, VMin, VMax, False, UnitStr);
  except
    Result.Free;
    raise;
  end;
end;

function RenderLinecutBitmap(const APipe: TPvdGuiPipelineResult;
  AField: TFluxMapField; ASpeciesIdx: Integer;
  AWidth, AHeight: Integer; ALayerIdx: Integer): TBitmap;
var
  PR: TRect;
  Data, XPos, XVal, YPos, YVal: TArray<Double>;
  Title, UnitStr: string;
  HasData: Boolean;
  Nx, Ny, MidX, MidY, I: Integer;
  Wx, Wy, XMin, XMax, VMin, VMax: Double;
begin
  Result := CreateCanvasBitmap(AWidth, AHeight);
  try
    PR := SafePlotRect(66, 42, Result.Width - 24, Result.Height - 46, Result.Width, Result.Height);

    Wx := SafeFinite(APipe.Project.Substrate.WidthXMm);
    if Wx <= 0.0 then
      Wx := SafeFinite(APipe.Project.Chamber.SubstrateWidthXMm);
    if Wx <= 0.0 then
      Wx := 20.0;
    Wy := SafeFinite(APipe.Project.Substrate.WidthYMm);
    if Wy <= 0.0 then
      Wy := SafeFinite(APipe.Project.Chamber.SubstrateWidthYMm);
    if Wy <= 0.0 then
      Wy := 36.0;

    HasData := ExtractFluxFieldData(APipe, AField, ASpeciesIdx, ALayerIdx, Data, Title, UnitStr);
    if not HasData then
    begin
      DrawAxesAndGrid(Result.Canvas, PR, -0.5 * Wx, 0.5 * Wx, 0.0, 1.0,
        'Position (mm)', UnitStr, Title + ' Linecuts (no data)');
      Exit;
    end;

    Nx := APipe.Transport.GridNx;
    Ny := APipe.Transport.GridNy;
    MidY := Ny div 2;
    MidX := Nx div 2;

    SetLength(XPos, Nx);
    SetLength(XVal, Nx);
    for I := 0 to Nx - 1 do
    begin
      XPos[I] := -0.5 * Wx + (I + 0.5) * (Wx / Nx);
      XVal[I] := SafeFinite(Data[MidY * Nx + I]);
    end;

    SetLength(YPos, Ny);
    SetLength(YVal, Ny);
    for I := 0 to Ny - 1 do
    begin
      YPos[I] := -0.5 * Wy + (I + 0.5) * (Wy / Ny);
      YVal[I] := SafeFinite(Data[I * Nx + MidX]);
    end;

    XMin := -0.5 * Max(Wx, Wy);
    XMax :=  0.5 * Max(Wx, Wy);
    VMin := XVal[0];
    VMax := XVal[0];
    for I := 0 to High(XVal) do
    begin
      if XVal[I] < VMin then VMin := XVal[I];
      if XVal[I] > VMax then VMax := XVal[I];
    end;
    for I := 0 to High(YVal) do
    begin
      if YVal[I] < VMin then VMin := YVal[I];
      if YVal[I] > VMax then VMax := YVal[I];
    end;
    EnsureSpan(VMin, VMax);
    VMax := VMax + 0.08 * (VMax - VMin);

    DrawAxesAndGrid(Result.Canvas, PR, XMin, XMax, VMin, VMax,
      'Coordinate along center cut (mm)', UnitStr,
      Format('%s Center Cross-Sections', [Title]));

    DrawPolylineInRect(Result.Canvas, PR, XPos, XVal, XMin, XMax, VMin, VMax,
      ColBlue, psSolid, 2);
    DrawPolylineInRect(Result.Canvas, PR, YPos, YVal, XMin, XMax, VMin, VMax,
      ColRed, psDash, 2);

    if PR.Width >= 140 then
      DrawLegend(Result.Canvas, PR.Right - 125, PR.Top + 8,
        TArray<string>.Create('X cut (y=0)', 'Y cut (x=0)'),
        TArray<TColor>.Create(ColBlue, ColRed),
        TArray<TPenStyle>.Create(psSolid, psDash));
  except
    Result.Free;
    raise;
  end;
end;

function RenderSheathIedBitmap(const ASheath: TSheathResult;
  AWidth, AHeight: Integer): TBitmap;
var
  PR: TRect;
  N, I, X0, X1, Y0, YBase: Integer;
  EMin, EMax, WMax, BinHalfW, Val: Double;
  InfoStr: string;
begin
  Result := CreateCanvasBitmap(AWidth, AHeight);
  try
    PR := SafePlotRect(66, 44, Result.Width - 24, Result.Height - 48, Result.Width, Result.Height);
    N := Min(Length(ASheath.IonIedBinsEv), Length(ASheath.IonIedWeights));

    if N = 0 then
    begin
      DrawAxesAndGrid(Result.Canvas, PR, 0.0, 100.0, 0.0, 1.0,
        'Ion Energy (eV)', 'Normalized Weight', 'Sheath Ion Energy Distribution (no data)');
      Exit;
    end;

    EMin := SafeFinite(ASheath.IonIedBinsEv[0]);
    EMax := EMin;
    WMax := 0.0;
    for I := 0 to N - 1 do
    begin
      Val := SafeFinite(ASheath.IonIedBinsEv[I]);
      if Val < EMin then EMin := Val;
      if Val > EMax then EMax := Val;
      Val := SafeFinite(ASheath.IonIedWeights[I]);
      if Val > WMax then WMax := Val;
    end;
    EnsureSpan(EMin, EMax);
    if WMax <= 0.0 then
      WMax := 1.0
    else
      WMax := WMax * 1.12;

    DrawAxesAndGrid(Result.Canvas, PR, EMin, EMax, 0.0, WMax,
      'Ion Energy (eV)', 'Normalized Weight', 'Bipolar Sheath Ion Energy Distribution (IED)');

    if N > 1 then
      BinHalfW := 0.5 * (EMax - EMin) / (N - 1)
    else
      BinHalfW := 0.5;
    YBase := PR.Bottom;

    Result.Canvas.Brush.Color := $00EAD7C0;
    Result.Canvas.Brush.Style := bsSolid;
    Result.Canvas.Pen.Color := ColBlue;
    Result.Canvas.Pen.Style := psSolid;
    Result.Canvas.Pen.Width := 1;

    for I := 0 to N - 1 do
    begin
      Val := SafeFinite(ASheath.IonIedWeights[I]);
      if Val <= 0.0 then
        Continue;
      X0 := EnsureRange(MapX(SafeFinite(ASheath.IonIedBinsEv[I]) - BinHalfW, EMin, EMax, PR), PR.Left + 1, PR.Right - 2);
      X1 := EnsureRange(MapX(SafeFinite(ASheath.IonIedBinsEv[I]) + BinHalfW, EMin, EMax, PR), X0 + 1, PR.Right - 1);
      Y0 := EnsureRange(MapY(Val, 0.0, WMax, PR), PR.Top + 1, PR.Bottom);
      Result.Canvas.Rectangle(X0, Y0, X1 + 1, YBase);
    end;

    DrawPolylineInRect(Result.Canvas, PR, ASheath.IonIedBinsEv, ASheath.IonIedWeights,
      EMin, EMax, 0.0, WMax, ColBlue, psSolid, 2);

    InfoStr := Format('dVs=%.1f V | s_CL=%.2f mm | Ji/Jn=%.3g',
      [SafeFinite(ASheath.SheathDropV), SafeFinite(ASheath.SheathThicknessMm),
       SafeFinite(ASheath.IonToNeutralRatio)], TFormatSettings.Invariant);
    if ASheath.RfBimodalWidthEv > 0.0 then
      InfoStr := InfoStr + Format(' | dE_RF=%.1f eV',
        [SafeFinite(ASheath.RfBimodalWidthEv)], TFormatSettings.Invariant);
    Result.Canvas.Brush.Style := bsClear;
    Result.Canvas.Font.Size := 8;
    Result.Canvas.Font.Color := ColText;
    Result.Canvas.TextOut(PR.Left + 8, PR.Top + 6, InfoStr);
  except
    Result.Free;
    raise;
  end;
end;

function RenderProbeEadPolarBitmap(const AProbe: TProbeEad3D;
  ASpeciesIdx: Integer; AWidth, AHeight: Integer): TBitmap;
var
  PR, CB: TRect;
  NumE, NumT, NumP, IE, IT, IP, BinIdx, Px, Py, LutIdx: Integer;
  Mat2D: TArray<Double>;
  Edge0, Edge1, LogE1, LogEMin, LogEMax, ThetaMin, ThetaMax, VMax, Val, TNorm, Fx, Fy: Double;
  RowPtr: PByteArray;
  C: TRgbTriple;
  TitleStr: string;
begin
  EnsureColorLuts;
  Result := CreateCanvasBitmap(AWidth, AHeight);
  try
    PR := SafePlotRect(66, 44, Result.Width - 104, Result.Height - 48, Result.Width, Result.Height);
    CB := Rect(Min(Result.Width - 36, PR.Right + 14), PR.Top,
               Min(Result.Width - 20, PR.Right + 30), PR.Bottom);

    NumE := AProbe.NumEnergyBins;
    NumT := AProbe.NumPolarBins;
    NumP := AProbe.NumAzimuthBins;

    if (NumE < 1) or (NumT < 1) or (NumP < 1) or
       (Length(AProbe.EnergyEdgesEv) < NumE + 1) or
       (Length(AProbe.PolarEdgesRad) < NumT + 1) or
       (ASpeciesIdx < 0) or (ASpeciesIdx > High(AProbe.Species)) or
       (Length(AProbe.Species[ASpeciesIdx].Counts3D) < NumE * NumT * NumP) then
    begin
      DrawAxesAndGrid(Result.Canvas, PR, -2.0, 3.0, 0.0, 90.0,
        'log10(Energy / eV)', 'Polar Angle (deg)', 'Probe Energy-Angle Distribution (no data)');
      Exit;
    end;

    SetLength(Mat2D, NumE * NumT);
    VMax := 0.0;
    for IE := 0 to NumE - 1 do
    begin
      for IT := 0 to NumT - 1 do
      begin
        Val := 0.0;
        for IP := 0 to NumP - 1 do
        begin
          BinIdx := (IE * NumT + IT) * NumP + IP;
          Val := Val + SafeFinite(AProbe.Species[ASpeciesIdx].Counts3D[BinIdx]);
        end;
        Mat2D[IT * NumE + IE] := Val;
        if Val > VMax then
          VMax := Val;
      end;
    end;
    if VMax <= 0.0 then
      VMax := 1.0;

    LogEMax := Log10(Max(1.0e-3, SafeFinite(AProbe.EnergyEdgesEv[NumE])));
    Edge0 := SafeFinite(AProbe.EnergyEdgesEv[0]);
    if Edge0 > 0.0 then
      LogEMin := Log10(Edge0)
    else if (NumE >= 2) and (SafeFinite(AProbe.EnergyEdgesEv[1]) > 0.0) then
    begin
      Edge1 := SafeFinite(AProbe.EnergyEdgesEv[1]);
      LogE1 := Log10(Edge1);
      EnsureSpan(LogE1, LogEMax);
      LogEMin := LogE1 - (LogEMax - LogE1) / (NumE - 1);
    end
    else
      LogEMin := Log10(1.0e-4);
    EnsureSpan(LogEMin, LogEMax);
    ThetaMin := RadToDeg(SafeFinite(AProbe.PolarEdgesRad[0]));
    ThetaMax := RadToDeg(SafeFinite(AProbe.PolarEdgesRad[NumT]));
    EnsureSpan(ThetaMin, ThetaMax);

    TitleStr := Format('Probe "%s" EAD: %s',
      [AProbe.Name, AProbe.Species[ASpeciesIdx].SpeciesName]);
    DrawAxesAndGrid(Result.Canvas, PR, LogEMin, LogEMax, ThetaMin, ThetaMax,
      'log10(Energy / eV)', 'Polar Angle (deg)', TitleStr);

    for Py := Max(1, PR.Top + 1) to Min(Result.Height - 2, PR.Bottom - 1) do
    begin
      if PR.Height > 0 then
        Fy := (1.0 - (Py - PR.Top) / PR.Height) * NumT - 0.5
      else
        Fy := 0.0;
      RowPtr := Result.ScanLine[Py];
      for Px := Max(1, PR.Left + 1) to Min(Result.Width - 2, PR.Right - 1) do
      begin
        if PR.Width > 0 then
          Fx := ((Px - PR.Left) / PR.Width) * NumE - 0.5
        else
          Fx := 0.0;
        Val := SampleRegularGridBilinear(Mat2D, NumE, NumT, Fx, Fy);
        TNorm := EnsureRange(Val / VMax, 0.0, 1.0);
        LutIdx := EnsureRange(Round(TNorm * 255.0), 0, 255);
        C := ViridisLUT[LutIdx];
        RowPtr[3 * Px] := C.B;
        RowPtr[3 * Px + 1] := C.G;
        RowPtr[3 * Px + 2] := C.R;
      end;
    end;

    Result.Canvas.Pen.Color := ColAxis;
    Result.Canvas.Pen.Style := psSolid;
    Result.Canvas.Pen.Width := 1;
    Result.Canvas.Brush.Style := bsClear;
    Result.Canvas.Rectangle(PR.Left, PR.Top, PR.Right + 1, PR.Bottom + 1);

    DrawColorbar(Result, CB, 0.0, VMax, False, 'counts');
  except
    Result.Free;
    raise;
  end;
end;

function RenderReactiveCurveBitmap(const AUp, ADown: TArray<TBergSweepPoint>;
  AGasIsN2: Boolean; AWidth, AHeight: Integer): TBitmap;
var
  PR: TRect;
  UpX, UpV, UpTh, DnX, DnV, DnTh: TArray<Double>;
  I, Py, TickIdx: Integer;
  XMin, XMax, VMin, VMax, Span, ThTick: Double;
  GasLabel, S: string;
begin
  Result := CreateCanvasBitmap(AWidth, AHeight);
  try
    PR := SafePlotRect(66, 44, Result.Width - 62, Result.Height - 48, Result.Width, Result.Height);
    if AGasIsN2 then
      GasLabel := 'N2'
    else
      GasLabel := 'O2';

    if (Length(AUp) = 0) and (Length(ADown) = 0) then
    begin
      DrawAxesAndGrid(Result.Canvas, PR, 0.0, 20.0, 0.0, 600.0,
        GasLabel + ' Flow (sccm)', 'V_d (V)',
        'Berg Reactive Hysteresis (' + GasLabel + ') - no data');
      Exit;
    end;

    SetLength(UpX, Length(AUp));
    SetLength(UpV, Length(AUp));
    SetLength(UpTh, Length(AUp));
    SetLength(DnX, Length(ADown));
    SetLength(DnV, Length(ADown));
    SetLength(DnTh, Length(ADown));

    XMin := 0.0;
    XMax := 0.0;
    VMin := 1.0e30;
    VMax := -1.0e30;

    for I := 0 to High(AUp) do
    begin
      UpX[I] := SafeFinite(AUp[I].FlowSccm);
      UpV[I] := SafeFinite(AUp[I].State.DischargeVoltageV);
      if AGasIsN2 then
        UpTh[I] := EnsureRange(SafeFinite(AUp[I].State.ThetaTargetN), 0.0, 1.0)
      else
        UpTh[I] := EnsureRange(SafeFinite(AUp[I].State.ThetaTargetO), 0.0, 1.0);
      if UpX[I] > XMax then XMax := UpX[I];
      if UpV[I] < VMin then VMin := UpV[I];
      if UpV[I] > VMax then VMax := UpV[I];
    end;

    for I := 0 to High(ADown) do
    begin
      DnX[I] := SafeFinite(ADown[I].FlowSccm);
      DnV[I] := SafeFinite(ADown[I].State.DischargeVoltageV);
      if AGasIsN2 then
        DnTh[I] := EnsureRange(SafeFinite(ADown[I].State.ThetaTargetN), 0.0, 1.0)
      else
        DnTh[I] := EnsureRange(SafeFinite(ADown[I].State.ThetaTargetO), 0.0, 1.0);
      if DnX[I] > XMax then XMax := DnX[I];
      if DnV[I] < VMin then VMin := DnV[I];
      if DnV[I] > VMax then VMax := DnV[I];
    end;

    if VMin > VMax then
    begin
      VMin := 0.0;
      VMax := 600.0;
    end
    else
    begin
      EnsureSpan(VMin, VMax);
      Span := VMax - VMin;
      VMin := Max(0.0, VMin - 0.08 * Span);
      VMax := VMax + 0.08 * Span;
    end;
    EnsureSpan(XMin, XMax);

    DrawAxesAndGrid(Result.Canvas, PR, XMin, XMax, VMin, VMax,
      GasLabel + ' Flow (sccm)', 'V_d (V)',
      Format('Berg Reactive Hysteresis Sweep (%s)', [GasLabel]));

    Result.Canvas.Font.Size := 8;
    Result.Canvas.Font.Style := [];
    Result.Canvas.Font.Color := ColRed;
    Result.Canvas.Brush.Style := bsClear;
    for TickIdx := 0 to 4 do
    begin
      ThTick := 0.25 * TickIdx;
      Py := MapY(ThTick, 0.0, 1.0, PR);
      Result.Canvas.Pen.Color := ColRed;
      Result.Canvas.Pen.Style := psSolid;
      Result.Canvas.Pen.Width := 1;
      Result.Canvas.MoveTo(PR.Right, Py);
      Result.Canvas.LineTo(PR.Right + 4, Py);
      S := Format('%.2f', [ThTick], TFormatSettings.Invariant);
      Result.Canvas.TextOut(PR.Right + 6, Py - 6, S);
    end;
    Result.Canvas.TextOut(Max(PR.Right - 10, Result.Width - 54), Max(2, PR.Top - 16), 'theta_t');

    DrawPolylineInRect(Result.Canvas, PR, UpX, UpV, XMin, XMax, VMin, VMax, ColBlue, psSolid, 2);
    DrawPolylineInRect(Result.Canvas, PR, DnX, DnV, XMin, XMax, VMin, VMax, ColBlue, psDash, 2);
    DrawPolylineInRect(Result.Canvas, PR, UpX, UpTh, XMin, XMax, 0.0, 1.0, ColRed, psSolid, 2);
    DrawPolylineInRect(Result.Canvas, PR, DnX, DnTh, XMin, XMax, 0.0, 1.0, ColRed, psDash, 2);

    if PR.Width >= 180 then
      DrawLegend(Result.Canvas, PR.Right - 135, PR.Top + 8,
        TArray<string>.Create('V_d Up', 'V_d Down', 'theta_t Up', 'theta_t Down'),
        TArray<TColor>.Create(ColBlue, ColBlue, ColRed, ColRed),
        TArray<TPenStyle>.Create(psSolid, psDash, psSolid, psDash));
  except
    Result.Free;
    raise;
  end;
end;

function RenderFitConvergenceBitmap(const AIters: TArray<Integer>;
  const ABestCosts: TArray<Double>; const ATitle: string;
  AWidth, AHeight: Integer): TBitmap;
var
  PR: TRect;
  N, I, Px, Py: Integer;
  XArr, YArr: TArray<Double>;
  XMin, XMax, YMin, YMax, Span: Double;
  TitleText: string;
begin
  Result := CreateCanvasBitmap(AWidth, AHeight);
  try
    PR := SafePlotRect(66, 44, Result.Width - 24, Result.Height - 48, Result.Width, Result.Height);
    if Trim(ATitle) <> '' then
      TitleText := ATitle
    else
      TitleText := 'Optimization Convergence';

    N := Min(Length(AIters), Length(ABestCosts));
    if N = 0 then
    begin
      DrawAxesAndGrid(Result.Canvas, PR, 0.0, 10.0, -3.0, 1.0,
        'Iteration', 'log10(Best Cost)', TitleText + ' (no data)');
      Exit;
    end;

    SetLength(XArr, N);
    SetLength(YArr, N);
    for I := 0 to N - 1 do
    begin
      XArr[I] := AIters[I];
      YArr[I] := Log10(Max(1.0e-12, SafeFinite(ABestCosts[I])));
    end;

    XMin := XArr[0];
    XMax := XArr[0];
    YMin := YArr[0];
    YMax := YArr[0];
    for I := 1 to N - 1 do
    begin
      if XArr[I] < XMin then XMin := XArr[I];
      if XArr[I] > XMax then XMax := XArr[I];
      if YArr[I] < YMin then YMin := YArr[I];
      if YArr[I] > YMax then YMax := YArr[I];
    end;
    EnsureSpan(XMin, XMax);
    EnsureSpan(YMin, YMax);
    Span := YMax - YMin;
    YMin := YMin - 0.1 * Span;
    YMax := YMax + 0.1 * Span;

    DrawAxesAndGrid(Result.Canvas, PR, XMin, XMax, YMin, YMax,
      'Iteration', 'log10(Best Cost)', TitleText);

    DrawPolylineInRect(Result.Canvas, PR, XArr, YArr, XMin, XMax, YMin, YMax,
      ColBlue, psSolid, 2);

    Result.Canvas.Brush.Color := ColBlue;
    Result.Canvas.Brush.Style := bsSolid;
    Result.Canvas.Pen.Color := ColBlue;
    Result.Canvas.Pen.Width := 1;
    for I := 0 to N - 1 do
    begin
      Px := EnsureRange(MapX(XArr[I], XMin, XMax, PR), PR.Left, PR.Right);
      Py := EnsureRange(MapY(YArr[I], YMin, YMax, PR), PR.Top, PR.Bottom);
      Result.Canvas.Ellipse(Px - 2, Py - 2, Px + 3, Py + 3);
    end;
  except
    Result.Free;
    raise;
  end;
end;

function RenderBladeRampFitBitmap(const ATargetX, ATargetThickA, APredThickA: TArray<Double>;
  const ATraj: TBladeTrajectory; AWidth, AHeight: Integer): TBitmap;
var
  PRLeft, PRRight: TRect;
  MidSplit, NProf, NTraj, I: Integer;
  XMin, XMax, YMin, YMax, TMin, TMax, BMin, BMax: Double;
begin
  Result := CreateCanvasBitmap(AWidth, AHeight);
  try
    MidSplit := Result.Width div 2;
    PRLeft := SafePlotRect(58, 42, Max(82, MidSplit - 18), Result.Height - 46, Result.Width, Result.Height);
    PRRight := SafePlotRect(Min(Result.Width - 36, MidSplit + 48), 42, Result.Width - 18, Result.Height - 46, Result.Width, Result.Height);

    NProf := Min(Length(ATargetX), Max(Length(ATargetThickA), Length(APredThickA)));
    if NProf = 0 then
      DrawAxesAndGrid(Result.Canvas, PRLeft, -10.0, 10.0, 0.0, 1000.0,
        'X (mm)', 'Thickness (A)', 'Target vs Predicted Ramp')
    else
    begin
      XMin := SafeFinite(ATargetX[0]);
      XMax := XMin;
      YMin := 1.0e30;
      YMax := -1.0e30;
      for I := 0 to High(ATargetX) do
      begin
        if SafeFinite(ATargetX[I]) < XMin then XMin := SafeFinite(ATargetX[I]);
        if SafeFinite(ATargetX[I]) > XMax then XMax := SafeFinite(ATargetX[I]);
      end;
      for I := 0 to High(ATargetThickA) do
      begin
        if SafeFinite(ATargetThickA[I]) < YMin then YMin := SafeFinite(ATargetThickA[I]);
        if SafeFinite(ATargetThickA[I]) > YMax then YMax := SafeFinite(ATargetThickA[I]);
      end;
      for I := 0 to High(APredThickA) do
      begin
        if SafeFinite(APredThickA[I]) < YMin then YMin := SafeFinite(APredThickA[I]);
        if SafeFinite(APredThickA[I]) > YMax then YMax := SafeFinite(APredThickA[I]);
      end;
      if YMin > YMax then
      begin
        YMin := 0.0;
        YMax := 1000.0;
      end;
      EnsureSpan(XMin, XMax);
      EnsureSpan(YMin, YMax);
      YMax := YMax + 0.08 * (YMax - YMin);

      DrawAxesAndGrid(Result.Canvas, PRLeft, XMin, XMax, YMin, YMax,
        'X (mm)', 'Thickness (A)', 'Target vs Predicted Ramp');
      DrawPolylineInRect(Result.Canvas, PRLeft, ATargetX, ATargetThickA, XMin, XMax, YMin, YMax,
        ColRed, psDash, 2);
      DrawPolylineInRect(Result.Canvas, PRLeft, ATargetX, APredThickA, XMin, XMax, YMin, YMax,
        ColBlue, psSolid, 2);

      if PRLeft.Width >= 140 then
        DrawLegend(Result.Canvas, PRLeft.Left + 8, PRLeft.Top + 8,
          TArray<string>.Create('Target (A)', 'Predicted (A)'),
          TArray<TColor>.Create(ColRed, ColBlue),
          TArray<TPenStyle>.Create(psDash, psSolid));
    end;

    NTraj := Min(Length(ATraj.TimesSec), Length(ATraj.BladePosXMm));
    if NTraj = 0 then
      DrawAxesAndGrid(Result.Canvas, PRRight, 0.0, 100.0, -10.0, 10.0,
        'Time t (s)', 'x_blade (mm)', 'Blade Trajectory x_blade(t)')
    else
    begin
      TMin := SafeFinite(ATraj.TimesSec[0]);
      TMax := TMin;
      BMin := SafeFinite(ATraj.BladePosXMm[0]);
      BMax := BMin;
      for I := 1 to NTraj - 1 do
      begin
        if SafeFinite(ATraj.TimesSec[I]) < TMin then TMin := SafeFinite(ATraj.TimesSec[I]);
        if SafeFinite(ATraj.TimesSec[I]) > TMax then TMax := SafeFinite(ATraj.TimesSec[I]);
        if SafeFinite(ATraj.BladePosXMm[I]) < BMin then BMin := SafeFinite(ATraj.BladePosXMm[I]);
        if SafeFinite(ATraj.BladePosXMm[I]) > BMax then BMax := SafeFinite(ATraj.BladePosXMm[I]);
      end;
      EnsureSpan(TMin, TMax);
      EnsureSpan(BMin, BMax);

      DrawAxesAndGrid(Result.Canvas, PRRight, TMin, TMax, BMin, BMax,
        'Time t (s)', 'x_blade (mm)', 'Blade Trajectory x_blade(t)');
      DrawPolylineInRect(Result.Canvas, PRRight, ATraj.TimesSec, ATraj.BladePosXMm,
        TMin, TMax, BMin, BMax, ColGreen, psSolid, 2);
    end;
  except
    Result.Free;
    raise;
  end;
end;

function RenderMask2DBitmap(const AMask: TMaskSpec;
  ASubWidthXMm, ASubWidthYMm: Double;
  AWidth: Integer; AHeight: Integer): TBitmap;
var
  PR: TRect;
  Ext, U, V, SubHX, SubHY: Double;
  Px, Py, L, K, N: Integer;
  Loops: TArray<TMaskLoop2D>;
  Pts: TArray<TPoint>;
  TitleStr: string;
  OpenCol, SolidCol: TColor;
begin
  Result := CreateCanvasBitmap(AWidth, AHeight);
  try
    PR := SafePlotRect(62, 42, Result.Width - 24, Result.Height - 48, Result.Width, Result.Height);
    Ext := Max(10.0, AMask.OuterRadiusMm * 1.12);
    OpenCol := $00FFF8F0;
    SolidCol := $00B8B8C8;

    for Py := PR.Top to PR.Bottom - 1 do
    begin
      V := Ext - (Py - PR.Top + 0.5) / Max(1, PR.Height) * (2.0 * Ext);
      for Px := PR.Left to PR.Right - 1 do
      begin
        U := -Ext + (Px - PR.Left + 0.5) / Max(1, PR.Width) * (2.0 * Ext);
        if Sqr(U) + Sqr(V) > Sqr(AMask.OuterRadiusMm) then
          Result.Canvas.Pixels[Px, Py] := ColPlotBg
        else if IsMaskPointOpenAnalytic(AMask, U, V) then
          Result.Canvas.Pixels[Px, Py] := OpenCol
        else
          Result.Canvas.Pixels[Px, Py] := SolidCol;
      end;
    end;

    TitleStr := Format('Mask 2D: %s (%s / %s / %s)',
      [AMask.Name, MaskMountToStr(AMask.Mount), MaskShapeToStr(AMask.ShapeKind),
       MaskPolarityToStr(AMask.Polarity)]);
    DrawAxesAndGrid(Result.Canvas, PR, -Ext, Ext, -Ext, Ext,
      TitleStr, 'u (mm)', 'v (mm)', False);

    if (ASubWidthXMm > 0.0) and (ASubWidthYMm > 0.0) then
    begin
      SubHX := 0.5 * ASubWidthXMm;
      SubHY := 0.5 * ASubWidthYMm;
      Result.Canvas.Brush.Style := bsClear;
      Result.Canvas.Pen.Color := ColOrange;
      Result.Canvas.Pen.Style := psDash;
      Result.Canvas.Pen.Width := 1;
      Result.Canvas.Rectangle(
        MapX(-SubHX, -Ext, Ext, PR),
        MapY(SubHY, -Ext, Ext, PR, False),
        MapX(SubHX, -Ext, Ext, PR),
        MapY(-SubHY, -Ext, Ext, PR, False));
    end;

    Loops := ExtractMaskContours2D(AMask, 96);
    Result.Canvas.Pen.Color := ColBlue;
    Result.Canvas.Pen.Style := psSolid;
    Result.Canvas.Pen.Width := 2;
    for L := 0 to High(Loops) do
    begin
      N := Length(Loops[L]);
      if N < 2 then
        Continue;
      SetLength(Pts, N + 1);
      for K := 0 to N - 1 do
      begin
        Pts[K].X := EnsureRange(MapX(Loops[L][K].U, -Ext, Ext, PR), PR.Left, PR.Right);
        Pts[K].Y := EnsureRange(MapY(Loops[L][K].V, -Ext, Ext, PR, False), PR.Top, PR.Bottom);
      end;
      Pts[N] := Pts[0];
      Result.Canvas.Polyline(Pts);
    end;
    Result.Canvas.Pen.Width := 1;
  except
    Result.Free;
    raise;
  end;
end;

function RenderMaskProfileComparisonBitmap(const AOutcome: TMaskSourceOutcome;
  AGridNx, AGridNy: Integer; AWidthXMm, AWidthYMm: Double; AIsRotate: Boolean;
  AWidth: Integer; AHeight: Integer): TBitmap;
var
  PR: TRect;
  XArr, UnmY, TgtY, RepY, VerY: TArray<Double>;
  I, Ix, MidY, NCells, ValidN: Integer;
  XMin, XMax, YMin, YMax, RefVal, Val, MaxR: Double;
  HasVer: Boolean;
  TitleStr, XLabel: string;
  Labels: TArray<string>;
  Colors: TArray<TColor>;
  Styles: TArray<TPenStyle>;
begin
  Result := CreateCanvasBitmap(AWidth, AHeight);
  try
    PR := SafePlotRect(64, 42, Result.Width - 22, Result.Height - 48, Result.Width, Result.Height);
    NCells := AGridNx * AGridNy;
    if (AGridNx <= 0) or (AGridNy <= 0) or (Length(AOutcome.ReplayMapA) <> NCells) then
    begin
      DrawAxesAndGrid(Result.Canvas, PR, -1.0, 1.0, 0.0, 1.2,
        'Mask Profile Comparison (no data)', 'Position (mm)', 'Normalized', False);
      Exit;
    end;

    HasVer := Length(AOutcome.VerifiedMapA) = NCells;
    MidY := AGridNy div 2;
    SetLength(XArr, AGridNx);
    SetLength(UnmY, AGridNx);
    SetLength(TgtY, AGridNx);
    SetLength(RepY, AGridNx);
    if HasVer then
      SetLength(VerY, AGridNx);

    ValidN := 0;
    YMin := 1.0e30;
    YMax := -1.0e30;
    MaxR := 0.5 * Min(AWidthXMm, AWidthYMm);
    for Ix := 0 to AGridNx - 1 do
    begin
      I := MidY * AGridNx + Ix;
      if AIsRotate then
        XArr[Ix] := -MaxR + (Ix + 0.5) / AGridNx * (2.0 * MaxR)
      else
        XArr[Ix] := -0.5 * AWidthXMm + (Ix + 0.5) / AGridNx * AWidthXMm;

      RefVal := Max(1.0e-12, AOutcome.UnmaskedMetrics.MeanThicknessA);
      if I <= High(AOutcome.UnmaskedMapA) then
        UnmY[Ix] := AOutcome.UnmaskedMapA[I] / RefVal
      else
        UnmY[Ix] := 0.0;

      RefVal := Max(1.0e-12, AOutcome.ReplayMetrics.MeanThicknessA);
      RepY[Ix] := AOutcome.ReplayMapA[I] / RefVal;

      if I <= High(AOutcome.TargetMapA) then
        TgtY[Ix] := AOutcome.TargetMapA[I]
      else
        TgtY[Ix] := 1.0;

      if HasVer then
      begin
        Val := Max(1.0e-12, AOutcome.VerifiedMetrics.MeanThicknessA);
        VerY[Ix] := AOutcome.VerifiedMapA[I] / Val;
      end;

      YMin := Min(YMin, Min(Min(UnmY[Ix], TgtY[Ix]), RepY[Ix]));
      YMax := Max(YMax, Max(Max(UnmY[Ix], TgtY[Ix]), RepY[Ix]));
      if HasVer then
      begin
        YMin := Min(YMin, VerY[Ix]);
        YMax := Max(YMax, VerY[Ix]);
      end;
      Inc(ValidN);
    end;

    if (ValidN = 0) or (YMax <= YMin) then
    begin
      YMin := 0.0;
      YMax := 1.2;
    end
    else
    begin
      Val := 0.12 * (YMax - YMin);
      YMin := Max(0.0, YMin - Val);
      YMax := YMax + Val;
    end;

    XMin := XArr[0];
    XMax := XArr[High(XArr)];
    if XMax <= XMin then
    begin
      XMin := -1.0;
      XMax := 1.0;
    end;

    if AIsRotate then
      XLabel := 'Diameter r (mm)'
    else
      XLabel := 'Centerline x (mm)';
    TitleStr := Format('%s: Unm PV=%.2f%% | Rep PV=%.2f%%',
      [AOutcome.SourceName, AOutcome.UnmaskedMetrics.PvPct,
       AOutcome.ReplayMetrics.PvPct], TFormatSettings.Invariant);
    if HasVer then
      TitleStr := TitleStr + Format(' | Ver PV=%.2f%%',
        [AOutcome.VerifiedMetrics.PvPct], TFormatSettings.Invariant);

    DrawAxesAndGrid(Result.Canvas, PR, XMin, XMax, YMin, YMax,
      TitleStr, XLabel, 'Normalized', False);
    DrawPolylineInRect(Result.Canvas, PR, XArr, UnmY, XMin, XMax, YMin, YMax,
      ColSteel, psDash, 2, False);
    DrawPolylineInRect(Result.Canvas, PR, XArr, TgtY, XMin, XMax, YMin, YMax,
      ColGreen, psDot, 2, False);
    DrawPolylineInRect(Result.Canvas, PR, XArr, RepY, XMin, XMax, YMin, YMax,
      ColBlue, psSolid, 2, False);
    if HasVer then
    begin
      DrawPolylineInRect(Result.Canvas, PR, XArr, VerY, XMin, XMax, YMin, YMax,
        ColRed, psSolid, 2, False);
      Labels := ['Unmasked', 'Target', 'Replay', 'Verified MC'];
      Colors := [ColSteel, ColGreen, ColBlue, ColRed];
      Styles := [psDash, psDot, psSolid, psSolid];
    end
    else
    begin
      Labels := ['Unmasked', 'Target', 'Replay'];
      Colors := [ColSteel, ColGreen, ColBlue];
      Styles := [psDash, psDot, psSolid];
    end;
    DrawLegend(Result.Canvas, PR.Right - 135, PR.Top + 10, Labels, Colors, Styles);
  except
    Result.Free;
    raise;
  end;
end;

procedure SaveBitmapAsPng(ABitmap: TBitmap; const AFilePath: string);
var
  Png: TPngImage;
  ParentDir: string;
begin
  if ABitmap = nil then
    raise EArgumentNilException.Create('ABitmap must not be nil');
  ParentDir := TPath.GetDirectoryName(AFilePath);
  if (ParentDir <> '') and (not TDirectory.Exists(ParentDir)) then
    TDirectory.CreateDirectory(ParentDir);

  Png := TPngImage.Create;
  try
    Png.Assign(ABitmap);
    Png.SaveToFile(AFilePath);
  finally
    Png.Free;
  end;
end;

initialization
  EnsureColorLuts;

end.
