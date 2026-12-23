unit PVDCalc.MaskCAD;

interface

uses
  System.SysUtils, System.Classes, System.IOUtils, System.Math,
  System.StrUtils, System.Generics.Collections,
  PVDCalc.Types,
  PVDCalc.Mask;

type
  TMaskExportSummary = record
    MaskName: string;
    MountLabel: string;
    ZMm: Double;
    UnmaskedPvPct: Double;
    VerifiedPvPct: Double;
    TransmissionPct: Double;
  end;

procedure ExportMaskToDxf(const AMask: TMaskSpec; const AFilePath: string);
procedure ExportMaskToSvg(const AMask: TMaskSpec; const AFilePath: string;
  const ASummary: TMaskExportSummary);
procedure ExportMaskToCsv(const AMask: TMaskSpec; const AFilePath: string);
function ImportMaskFromFile(const AFilePath: string; var AMask: TMaskSpec;
  out AError: string): Boolean;

implementation

procedure WriteUtf8NoBom(const APath, AContent: string);
var
  Dir: string;
  Enc: TUTF8Encoding;
begin
  Dir := TPath.GetDirectoryName(APath);
  if (Dir <> '') and (not TDirectory.Exists(Dir)) then
    TDirectory.CreateDirectory(Dir);
  Enc := TUTF8Encoding.Create(False);
  try
    TFile.WriteAllText(APath, AContent, Enc);
  finally
    Enc.Free;
  end;
end;

function FmtF(AVal: Double): string; inline;
begin
  if IsNan(AVal) or IsInfinite(AVal) then
    Result := '0'
  else
    Result := Format('%.6f', [AVal], TFormatSettings.Invariant);
end;

function XmlEscape(const S: string): string;
begin
  Result := StringReplace(S, '&', '&amp;', [rfReplaceAll]);
  Result := StringReplace(Result, '<', '&lt;', [rfReplaceAll]);
  Result := StringReplace(Result, '>', '&gt;', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '&quot;', [rfReplaceAll]);
end;

procedure ExportMaskToDxf(const AMask: TMaskSpec; const AFilePath: string);
var
  SB: TStringBuilder;
  Loops: TArray<TMaskLoop2D>;
  L, I: Integer;
  OuterR, NotchR, Angle, Bx, By: Double;

  procedure AddLayer(const AName: string; AColor: Integer);
  begin
    SB.AppendLine('0');
    SB.AppendLine('LAYER');
    SB.AppendLine('2');
    SB.AppendLine(AName);
    SB.AppendLine('70');
    SB.AppendLine('0');
    SB.AppendLine('62');
    SB.AppendLine(IntToStr(AColor));
    SB.AppendLine('6');
    SB.AppendLine('CONTINUOUS');
  end;

  procedure AddClosedPolyline(const ALayer: string; const ALoop: TMaskLoop2D);
  var
    K: Integer;
  begin
    if Length(ALoop) < 3 then
      Exit;
    SB.AppendLine('0');
    SB.AppendLine('POLYLINE');
    SB.AppendLine('8');
    SB.AppendLine(ALayer);
    SB.AppendLine('66');
    SB.AppendLine('1');
    SB.AppendLine('70');
    SB.AppendLine('1');
    for K := 0 to High(ALoop) do
    begin
      SB.AppendLine('0');
      SB.AppendLine('VERTEX');
      SB.AppendLine('8');
      SB.AppendLine(ALayer);
      SB.AppendLine('10');
      SB.AppendLine(FmtF(ALoop[K].U));
      SB.AppendLine('20');
      SB.AppendLine(FmtF(ALoop[K].V));
    end;
    SB.AppendLine('0');
    SB.AppendLine('SEQEND');
  end;

  procedure AddCircle(const ALayer: string; ACx, ACy, ARadius: Double);
  begin
    if ARadius <= 0.0 then
      Exit;
    SB.AppendLine('0');
    SB.AppendLine('CIRCLE');
    SB.AppendLine('8');
    SB.AppendLine(ALayer);
    SB.AppendLine('10');
    SB.AppendLine(FmtF(ACx));
    SB.AppendLine('20');
    SB.AppendLine(FmtF(ACy));
    SB.AppendLine('40');
    SB.AppendLine(FmtF(ARadius));
  end;

  procedure AddLine(const ALayer: string; AX0, AY0, AX1, AY1: Double);
  begin
    SB.AppendLine('0');
    SB.AppendLine('LINE');
    SB.AppendLine('8');
    SB.AppendLine(ALayer);
    SB.AppendLine('10');
    SB.AppendLine(FmtF(AX0));
    SB.AppendLine('20');
    SB.AppendLine(FmtF(AY0));
    SB.AppendLine('11');
    SB.AppendLine(FmtF(AX1));
    SB.AppendLine('21');
    SB.AppendLine(FmtF(AY1));
  end;

begin
  Loops := ExtractMaskContours2D(AMask, 128);
  OuterR := AMask.OuterRadiusMm + Max(0.0, AMask.CadMount.FlangeMarginMm);

  SB := TStringBuilder.Create(16384);
  try
    SB.AppendLine('0');
    SB.AppendLine('SECTION');
    SB.AppendLine('2');
    SB.AppendLine('HEADER');
    SB.AppendLine('9');
    SB.AppendLine('$ACADVER');
    SB.AppendLine('1');
    SB.AppendLine('AC1009');
    SB.AppendLine('9');
    SB.AppendLine('$INSUNITS');
    SB.AppendLine('70');
    SB.AppendLine('4');
    SB.AppendLine('0');
    SB.AppendLine('ENDSEC');

    SB.AppendLine('0');
    SB.AppendLine('SECTION');
    SB.AppendLine('2');
    SB.AppendLine('TABLES');
    SB.AppendLine('0');
    SB.AppendLine('TABLE');
    SB.AppendLine('2');
    SB.AppendLine('LAYER');
    SB.AppendLine('70');
    SB.AppendLine('4');
    AddLayer('MASK_CONTOUR', 3);
    AddLayer('OUTER_RING', 7);
    AddLayer('MOUNT_HOLES', 1);
    AddLayer('REFERENCE', 4);
    SB.AppendLine('0');
    SB.AppendLine('ENDTAB');
    SB.AppendLine('0');
    SB.AppendLine('ENDSEC');

    SB.AppendLine('0');
    SB.AppendLine('SECTION');
    SB.AppendLine('2');
    SB.AppendLine('ENTITIES');

    for L := 0 to High(Loops) do
      AddClosedPolyline('MASK_CONTOUR', Loops[L]);

    AddCircle('OUTER_RING', 0.0, 0.0, OuterR);
    if (AMask.CadMount.FlangeMarginMm > 0.0) and (AMask.OuterRadiusMm > 0.0) then
      AddCircle('REFERENCE', 0.0, 0.0, AMask.OuterRadiusMm);

    if (AMask.CadMount.BoltCount > 0) and (AMask.CadMount.BoltHoleDiameterMm > 0.0) and
       (AMask.CadMount.BoltCircleRadiusMm > 0.0) then
    begin
      for I := 0 to AMask.CadMount.BoltCount - 1 do
      begin
        Angle := DegToRad(AMask.CadMount.BoltPhaseDeg + (360.0 * I) / AMask.CadMount.BoltCount);
        Bx := AMask.CadMount.BoltCircleRadiusMm * Cos(Angle);
        By := AMask.CadMount.BoltCircleRadiusMm * Sin(Angle);
        AddCircle('MOUNT_HOLES', Bx, By, 0.5 * AMask.CadMount.BoltHoleDiameterMm);
      end;
    end;

    AddLine('REFERENCE', -OuterR * 0.2, 0.0, OuterR * 1.05, 0.0);
    AddLine('REFERENCE', 0.0, -OuterR * 0.2, 0.0, OuterR * 1.05);
    if AMask.CadMount.AlignmentNotch then
    begin
      NotchR := Max(1.0, OuterR - 2.0);
      AddLine('REFERENCE', OuterR, -1.5, NotchR, 0.0);
      AddLine('REFERENCE', NotchR, 0.0, OuterR, 1.5);
    end;

    SB.AppendLine('0');
    SB.AppendLine('ENDSEC');
    SB.AppendLine('0');
    SB.AppendLine('EOF');

    WriteUtf8NoBom(AFilePath, SB.ToString);
  finally
    SB.Free;
  end;
end;

procedure ExportMaskToSvg(const AMask: TMaskSpec; const AFilePath: string;
  const ASummary: TMaskExportSummary);
var
  SB: TStringBuilder;
  Loops: TArray<TMaskLoop2D>;
  OuterR, Pad, HalfBox, SizeMm, Angle, Bx, By, BarLen: Double;
  L, I: Integer;
  PathD, SummaryLine: string;
begin
  Loops := ExtractMaskContours2D(AMask, 128);
  OuterR := AMask.OuterRadiusMm + Max(0.0, AMask.CadMount.FlangeMarginMm);
  Pad := Max(10.0, OuterR * 0.18);
  HalfBox := OuterR + Pad;
  SizeMm := 2.0 * HalfBox;

  SB := TStringBuilder.Create(16384);
  try
    SB.AppendLine('<?xml version="1.0" encoding="UTF-8"?>');
    SB.AppendFormat('<svg xmlns="http://www.w3.org/2000/svg" width="%smm" height="%smm" viewBox="%s %s %s %s">',
      [FmtF(SizeMm), FmtF(SizeMm), FmtF(-HalfBox), FmtF(-HalfBox), FmtF(SizeMm), FmtF(SizeMm)]);
    SB.AppendLine;
    SB.AppendLine('<rect x="' + FmtF(-HalfBox) + '" y="' + FmtF(-HalfBox) +
      '" width="' + FmtF(SizeMm) + '" height="' + FmtF(SizeMm) + '" fill="#ffffff"/>');

    if AMask.Polarity = mpApertureCutout then
    begin
      PathD := Format('M %s 0 A %s %s 0 1 0 %s 0 A %s %s 0 1 0 %s 0 Z',
        [FmtF(OuterR), FmtF(OuterR), FmtF(OuterR), FmtF(-OuterR),
         FmtF(OuterR), FmtF(OuterR), FmtF(OuterR)]);
      for L := 0 to High(Loops) do
      begin
        if Length(Loops[L]) < 3 then
          Continue;
        PathD := PathD + ' M ' + FmtF(Loops[L][0].U) + ' ' + FmtF(-Loops[L][0].V);
        for I := 1 to High(Loops[L]) do
          PathD := PathD + ' L ' + FmtF(Loops[L][I].U) + ' ' + FmtF(-Loops[L][I].V);
        PathD := PathD + ' Z';
      end;
      SB.AppendLine('<path d="' + PathD + '" fill="#4a5568" fill-opacity="0.72" fill-rule="evenodd" stroke="#1a202c" stroke-width="0.35"/>');
    end
    else
    begin
      SB.AppendFormat('<circle cx="0" cy="0" r="%s" fill="#edf2f7" stroke="#1a202c" stroke-width="0.4"/>',
        [FmtF(OuterR)]);
      SB.AppendLine;
      for L := 0 to High(Loops) do
      begin
        if Length(Loops[L]) < 3 then
          Continue;
        PathD := 'M ' + FmtF(Loops[L][0].U) + ' ' + FmtF(-Loops[L][0].V);
        for I := 1 to High(Loops[L]) do
          PathD := PathD + ' L ' + FmtF(Loops[L][I].U) + ' ' + FmtF(-Loops[L][I].V);
        PathD := PathD + ' Z';
        SB.AppendLine('<path d="' + PathD + '" fill="#4a5568" fill-opacity="0.82" fill-rule="evenodd" stroke="#1a202c" stroke-width="0.35"/>');
      end;
    end;

    if (AMask.CadMount.BoltCount > 0) and (AMask.CadMount.BoltHoleDiameterMm > 0.0) and
       (AMask.CadMount.BoltCircleRadiusMm > 0.0) then
    begin
      for I := 0 to AMask.CadMount.BoltCount - 1 do
      begin
        Angle := DegToRad(AMask.CadMount.BoltPhaseDeg + (360.0 * I) / AMask.CadMount.BoltCount);
        Bx := AMask.CadMount.BoltCircleRadiusMm * Cos(Angle);
        By := -AMask.CadMount.BoltCircleRadiusMm * Sin(Angle);
        SB.AppendFormat('<circle cx="%s" cy="%s" r="%s" fill="#ffffff" stroke="#c53030" stroke-width="0.3"/>',
          [FmtF(Bx), FmtF(By), FmtF(0.5 * AMask.CadMount.BoltHoleDiameterMm)]);
        SB.AppendLine;
      end;
    end;

    SB.AppendFormat('<line x1="0" y1="0" x2="%s" y2="0" stroke="#0b7285" stroke-width="0.4"/>', [FmtF(OuterR * 0.9)]);
    SB.AppendLine;
    SB.AppendFormat('<line x1="0" y1="0" x2="0" y2="%s" stroke="#0b7285" stroke-width="0.4"/>', [FmtF(-OuterR * 0.9)]);
    SB.AppendLine;
    SB.AppendFormat('<text x="%s" y="%s" font-family="sans-serif" font-size="3.2" fill="#0b7285">+u</text>',
      [FmtF(OuterR * 0.92), FmtF(1.2)]);
    SB.AppendLine;
    SB.AppendFormat('<text x="%s" y="%s" font-family="sans-serif" font-size="3.2" fill="#0b7285">+v</text>',
      [FmtF(1.2), FmtF(-OuterR * 0.92)]);
    SB.AppendLine;

    BarLen := 10.0;
    if OuterR >= 80.0 then
      BarLen := 20.0;
    SB.AppendFormat('<line x1="%s" y1="%s" x2="%s" y2="%s" stroke="#1a202c" stroke-width="0.6"/>',
      [FmtF(-HalfBox + 4.0), FmtF(HalfBox - 5.0), FmtF(-HalfBox + 4.0 + BarLen), FmtF(HalfBox - 5.0)]);
    SB.AppendLine;
    SB.AppendFormat('<text x="%s" y="%s" font-family="sans-serif" font-size="3.0" fill="#1a202c">%s mm</text>',
      [FmtF(-HalfBox + 4.0), FmtF(HalfBox - 6.5), FmtF(BarLen)]);
    SB.AppendLine;

    if ASummary.MaskName <> '' then
      SummaryLine := ASummary.MaskName
    else
      SummaryLine := AMask.Name;
    if ASummary.MountLabel <> '' then
      SummaryLine := SummaryLine + ' | ' + ASummary.MountLabel;
    if ASummary.VerifiedPvPct > 0.0 then
      SummaryLine := SummaryLine + Format(' | PV=%.2f%% | T=%.1f%%',
        [ASummary.VerifiedPvPct, ASummary.TransmissionPct], TFormatSettings.Invariant);
    SB.AppendFormat('<text x="%s" y="%s" font-family="sans-serif" font-size="3.2" fill="#1a202c">%s</text>',
      [FmtF(-HalfBox + 4.0), FmtF(-HalfBox + 5.5), XmlEscape(SummaryLine)]);
    SB.AppendLine;

    SB.AppendLine('</svg>');
    WriteUtf8NoBom(AFilePath, SB.ToString);
  finally
    SB.Free;
  end;
end;

procedure ExportMaskToCsv(const AMask: TMaskSpec; const AFilePath: string);
var
  SB: TStringBuilder;
  Loops: TArray<TMaskLoop2D>;
  L, I: Integer;
begin
  Loops := ExtractMaskContours2D(AMask, 128);
  SB := TStringBuilder.Create(8192);
  try
    SB.AppendLine('# pvdcalc_mask_csv_v1');
    SB.AppendLine('# name=' + AMask.Name);
    SB.AppendLine('# mount=' + MaskMountToStr(AMask.Mount));
    SB.AppendLine('# polarity=' + MaskPolarityToStr(AMask.Polarity));
    SB.AppendLine('# shape=' + MaskShapeToStr(AMask.ShapeKind));
    SB.AppendLine('# outer_radius_mm=' + FmtF(AMask.OuterRadiusMm));
    SB.AppendLine('# block_outside=' + BoolToStr(AMask.BlockOutsideOuterRadius, True));
    SB.AppendLine('# num_struts=' + IntToStr(AMask.NumStruts));
    SB.AppendLine('# strut_width_mm=' + FmtF(AMask.StrutWidthMm));
    if AMask.ShapeKind = mskSlitProfile then
    begin
      SB.AppendLine('# parametric_slit_knots=' + IntToStr(Length(AMask.SlitKnots)));
      for I := 0 to High(AMask.SlitKnots) do
        SB.AppendLine('# slit_knot,' + FmtF(AMask.SlitKnots[I].U) + ',' +
          FmtF(AMask.SlitKnots[I].VMin) + ',' + FmtF(AMask.SlitKnots[I].VMax));
    end
    else if AMask.ShapeKind = mskPolarProfile then
    begin
      SB.AppendLine('# polar_sectors=' + IntToStr(AMask.PolarNumSectors));
      SB.AppendLine('# polar_phase_deg=' + FmtF(AMask.PolarPhaseDeg));
      for I := 0 to High(AMask.PolarKnots) do
        SB.AppendLine('# polar_knot,' + FmtF(AMask.PolarKnots[I].R) + ',' +
          FmtF(AMask.PolarKnots[I].OpenAngleDeg));
    end;
    SB.AppendLine('loop_id,u_mm,v_mm');
    for L := 0 to High(Loops) do
      for I := 0 to High(Loops[L]) do
        SB.AppendLine(IntToStr(L) + ',' + FmtF(Loops[L][I].U) + ',' + FmtF(Loops[L][I].V));
    WriteUtf8NoBom(AFilePath, SB.ToString);
  finally
    SB.Free;
  end;
end;

function TryParseFloatInv(const S: string; out AVal: Double): Boolean;
begin
  Result := TryStrToFloat(Trim(S), AVal, TFormatSettings.Invariant);
end;

function ImportCsvMask(const AFilePath: string; var AMask: TMaskSpec; out AError: string): Boolean;
var
  Lines, Parts: TArray<string>;
  Line, Trimmed: string;
  Dict: TDictionary<Integer, TList<TMaskPoint2D>>;
  Keys: TArray<Integer>;
  Lst: TList<TMaskPoint2D>;
  LoopId, K, I: Integer;
  U, V: Double;
  P: TMaskPoint2D;
  HasLoopId: Boolean;
begin
  AError := '';
  Lines := TFile.ReadAllLines(AFilePath, TEncoding.UTF8);
  Dict := TDictionary<Integer, TList<TMaskPoint2D>>.Create;
  try
    HasLoopId := False;
    for Line in Lines do
    begin
      Trimmed := Trim(Line);
      if Trimmed = '' then
        Continue;
      if StartsText('#', Trimmed) then
      begin
        Trimmed := Trim(Copy(Trimmed, 2, MaxInt));
        if StartsText('outer_radius_mm=', Trimmed) then
        begin
          if TryParseFloatInv(Copy(Trimmed, 17, MaxInt), V) and (V > 0.0) then
            AMask.OuterRadiusMm := V;
        end
        else if StartsText('polarity=', Trimmed) then
          AMask.Polarity := StrToMaskPolarity(Copy(Trimmed, 10, MaxInt))
        else if StartsText('block_outside=', Trimmed) then
          AMask.BlockOutsideOuterRadius := SameText(Trim(Copy(Trimmed, 15, MaxInt)), 'True')
        else if StartsText('num_struts=', Trimmed) then
          AMask.NumStruts := Max(0, StrToIntDef(Trim(Copy(Trimmed, 12, MaxInt)), AMask.NumStruts))
        else if StartsText('strut_width_mm=', Trimmed) then
        begin
          if TryParseFloatInv(Copy(Trimmed, 16, MaxInt), V) then
            AMask.StrutWidthMm := Max(0.0, V);
        end;
        Continue;
      end;
      if ContainsText(LowerCase(Trimmed), 'loop_id') or ContainsText(LowerCase(Trimmed), 'u_mm') then
      begin
        HasLoopId := ContainsText(LowerCase(Trimmed), 'loop_id');
        Continue;
      end;
      Parts := Trimmed.Split([',', ';', #9]);
      if (Length(Parts) >= 3) and HasLoopId then
      begin
        if (not TryStrToInt(Trim(Parts[0]), LoopId)) or
           (not TryParseFloatInv(Parts[1], U)) or
           (not TryParseFloatInv(Parts[2], V)) then
          Continue;
      end
      else if Length(Parts) >= 2 then
      begin
        LoopId := 0;
        if (not TryParseFloatInv(Parts[0], U)) or (not TryParseFloatInv(Parts[1], V)) then
          Continue;
      end
      else
        Continue;

      if not Dict.TryGetValue(LoopId, Lst) then
      begin
        Lst := TList<TMaskPoint2D>.Create;
        Dict.Add(LoopId, Lst);
      end;
      P.U := U;
      P.V := V;
      Lst.Add(P);
    end;

    Keys := Dict.Keys.ToArray;
    if Length(Keys) = 0 then
    begin
      AError := 'CSV mask contains no valid contour points.';
      Exit(False);
    end;
    TArray.Sort<Integer>(Keys);
    SetLength(AMask.PolygonLoops, Length(Keys));
    K := 0;
    for I := 0 to High(Keys) do
    begin
      Lst := Dict[Keys[I]];
      if Lst.Count >= 3 then
      begin
        AMask.PolygonLoops[K] := Lst.ToArray;
        Inc(K);
      end;
    end;
    SetLength(AMask.PolygonLoops, K);
    if K = 0 then
    begin
      AError := 'CSV mask loops must have at least 3 vertices each.';
      Exit(False);
    end;
    AMask.ShapeKind := mskPolygon;
    Result := True;
  finally
    for Lst in Dict.Values do
      Lst.Free;
    Dict.Free;
  end;
end;

function ExtractXmlAttrVal(const ATag, AAttr: string): string;
var
  Needle, Quote: string;
  P, Q: Integer;
begin
  Result := '';
  Needle := LowerCase(AAttr) + '="';
  P := Pos(Needle, LowerCase(ATag));
  if P > 0 then
  begin
    Quote := '"';
    P := P + Length(Needle);
  end
  else
  begin
    Needle := LowerCase(AAttr) + '=''';
    P := Pos(Needle, LowerCase(ATag));
    if P <= 0 then
      Exit;
    Quote := '''';
    P := P + Length(Needle);
  end;
  Q := Pos(Quote, ATag, P);
  if Q > P then
    Result := Copy(ATag, P, Q - P);
end;

function ParseNumberList(const S: string): TArray<Double>;
var
  List: TList<Double>;
  Buf: string;
  I: Integer;
  Ch: Char;
  Val: Double;

  procedure FlushBuf;
  begin
    if Buf <> '' then
    begin
      if TryParseFloatInv(Buf, Val) then
        List.Add(Val);
      Buf := '';
    end;
  end;

begin
  List := TList<Double>.Create;
  try
    Buf := '';
    for I := 1 to Length(S) do
    begin
      Ch := S[I];
      if CharInSet(Ch, ['0'..'9', '.', '+', '-']) then
      begin
        if (Ch = '-') and (Buf <> '') and (not CharInSet(Buf[Length(Buf)], ['e', 'E'])) then
          FlushBuf;
        Buf := Buf + Ch;
      end
      else if CharInSet(Ch, ['e', 'E']) and (Buf <> '') then
        Buf := Buf + Ch
      else
        FlushBuf;
    end;
    FlushBuf;
    Result := List.ToArray;
  finally
    List.Free;
  end;
end;

function ParseSvgPathLoops(const AD: string): TArray<TMaskLoop2D>;
var
  Loops: TList<TMaskLoop2D>;
  Cur: TList<TMaskPoint2D>;
  I, N, Idx: Integer;
  Ch, Cmd: Char;
  Token: string;
  CurX, CurY, StartX, StartY, X1, Y1: Double;
  Nums: TArray<Double>;
  P: TMaskPoint2D;

  procedure CommitLoop;
  begin
    if Cur.Count >= 3 then
      Loops.Add(Cur.ToArray);
    Cur.Clear;
  end;

  procedure ReadTokenNumbers;
  begin
    SetLength(Nums, 0);
    Token := '';
    while (I <= N) and (not CharInSet(AD[I], ['A'..'Z', 'a'..'z'])) do
    begin
      Token := Token + AD[I];
      Inc(I);
    end;
    if Trim(Token) <> '' then
      Nums := ParseNumberList(Token);
  end;

begin
  Loops := TList<TMaskLoop2D>.Create;
  Cur := TList<TMaskPoint2D>.Create;
  try
    I := 1;
    N := Length(AD);
    CurX := 0.0;
    CurY := 0.0;
    StartX := 0.0;
    StartY := 0.0;
    while I <= N do
    begin
      Ch := AD[I];
      if CharInSet(Ch, ['A'..'Z', 'a'..'z']) then
      begin
        Cmd := Ch;
        Inc(I);
        if CharInSet(Cmd, ['Z', 'z']) then
        begin
          CommitLoop;
          CurX := StartX;
          CurY := StartY;
          Continue;
        end;
        ReadTokenNumbers;
        case Cmd of
          'M':
            begin
              Idx := 0;
              while Idx + 1 < Length(Nums) do
              begin
                if Idx = 0 then
                begin
                  CommitLoop;
                  CurX := Nums[Idx];
                  CurY := Nums[Idx + 1];
                  StartX := CurX;
                  StartY := CurY;
                end
                else
                begin
                  CurX := Nums[Idx];
                  CurY := Nums[Idx + 1];
                end;
                P.U := CurX;
                P.V := -CurY;
                Cur.Add(P);
                Inc(Idx, 2);
              end;
            end;
          'm':
            begin
              Idx := 0;
              while Idx + 1 < Length(Nums) do
              begin
                if Idx = 0 then
                begin
                  CommitLoop;
                  CurX := CurX + Nums[Idx];
                  CurY := CurY + Nums[Idx + 1];
                  StartX := CurX;
                  StartY := CurY;
                end
                else
                begin
                  CurX := CurX + Nums[Idx];
                  CurY := CurY + Nums[Idx + 1];
                end;
                P.U := CurX;
                P.V := -CurY;
                Cur.Add(P);
                Inc(Idx, 2);
              end;
            end;
          'L':
            begin
              Idx := 0;
              while Idx + 1 < Length(Nums) do
              begin
                CurX := Nums[Idx];
                CurY := Nums[Idx + 1];
                P.U := CurX;
                P.V := -CurY;
                Cur.Add(P);
                Inc(Idx, 2);
              end;
            end;
          'l':
            begin
              Idx := 0;
              while Idx + 1 < Length(Nums) do
              begin
                CurX := CurX + Nums[Idx];
                CurY := CurY + Nums[Idx + 1];
                P.U := CurX;
                P.V := -CurY;
                Cur.Add(P);
                Inc(Idx, 2);
              end;
            end;
          'H':
            for Idx := 0 to High(Nums) do
            begin
              CurX := Nums[Idx];
              P.U := CurX;
              P.V := -CurY;
              Cur.Add(P);
            end;
          'h':
            for Idx := 0 to High(Nums) do
            begin
              CurX := CurX + Nums[Idx];
              P.U := CurX;
              P.V := -CurY;
              Cur.Add(P);
            end;
          'V':
            for Idx := 0 to High(Nums) do
            begin
              CurY := Nums[Idx];
              P.U := CurX;
              P.V := -CurY;
              Cur.Add(P);
            end;
          'v':
            for Idx := 0 to High(Nums) do
            begin
              CurY := CurY + Nums[Idx];
              P.U := CurX;
              P.V := -CurY;
              Cur.Add(P);
            end;
          'A', 'a':
            begin
              if Length(Nums) >= 7 then
              begin
                X1 := Nums[5];
                Y1 := Nums[6];
                if Cmd = 'a' then
                begin
                  CurX := CurX + X1;
                  CurY := CurY + Y1;
                end
                else
                begin
                  CurX := X1;
                  CurY := Y1;
                end;
              end;
            end;
        end;
      end
      else
        Inc(I);
    end;
    CommitLoop;
    Result := Loops.ToArray;
  finally
    Cur.Free;
    Loops.Free;
  end;
end;

function ImportSvgMask(const AFilePath: string; var AMask: TMaskSpec; out AError: string): Boolean;
var
  Content, Tag, DAttr, PtsAttr: string;
  P, PEnd, I, K: Integer;
  Loops: TList<TMaskLoop2D>;
  PathLoops: TArray<TMaskLoop2D>;
  Nums: TArray<Double>;
  Loop: TMaskLoop2D;
  Cx, Cy, R, Rx, Ry, W, H, Angle: Double;
begin
  AError := '';
  Content := TFile.ReadAllText(AFilePath, TEncoding.UTF8);
  Loops := TList<TMaskLoop2D>.Create;
  try
    P := 1;
    while P <= Length(Content) do
    begin
      P := Pos('<', Content, P);
      if P <= 0 then
        Break;
      PEnd := Pos('>', Content, P);
      if PEnd <= P then
        Break;
      Tag := Copy(Content, P, PEnd - P + 1);
      P := PEnd + 1;

      if StartsText('<path', Tag) then
      begin
        DAttr := ExtractXmlAttrVal(Tag, 'd');
        PathLoops := ParseSvgPathLoops(DAttr);
        for K := 0 to High(PathLoops) do
          Loops.Add(PathLoops[K]);
      end
      else if StartsText('<polygon', Tag) or StartsText('<polyline', Tag) then
      begin
        PtsAttr := ExtractXmlAttrVal(Tag, 'points');
        Nums := ParseNumberList(PtsAttr);
        if Length(Nums) >= 6 then
        begin
          SetLength(Loop, Length(Nums) div 2);
          for I := 0 to High(Loop) do
          begin
            Loop[I].U := Nums[I * 2];
            Loop[I].V := -Nums[I * 2 + 1];
          end;
          Loops.Add(Loop);
        end;
      end
      else if StartsText('<circle', Tag) then
      begin
        if (not TryParseFloatInv(ExtractXmlAttrVal(Tag, 'cx'), Cx)) then Cx := 0.0;
        if (not TryParseFloatInv(ExtractXmlAttrVal(Tag, 'cy'), Cy)) then Cy := 0.0;
        if TryParseFloatInv(ExtractXmlAttrVal(Tag, 'r'), R) and (R > 0.0) then
        begin
          if (Abs(Cx) < 1e-6) and (Abs(Cy) < 1e-6) and (R >= AMask.OuterRadiusMm * 0.95) then
            Continue;
          SetLength(Loop, 48);
          for I := 0 to 47 do
          begin
            Angle := (2.0 * Pi * I) / 48.0;
            Loop[I].U := Cx + R * Cos(Angle);
            Loop[I].V := -Cy + R * Sin(Angle);
          end;
          Loops.Add(Loop);
        end;
      end
      else if StartsText('<rect', Tag) then
      begin
        if not TryParseFloatInv(ExtractXmlAttrVal(Tag, 'x'), Rx) then Rx := 0.0;
        if not TryParseFloatInv(ExtractXmlAttrVal(Tag, 'y'), Ry) then Ry := 0.0;
        if TryParseFloatInv(ExtractXmlAttrVal(Tag, 'width'), W) and
           TryParseFloatInv(ExtractXmlAttrVal(Tag, 'height'), H) and
           (W > 0.0) and (H > 0.0) and (W < AMask.OuterRadiusMm * 2.05) then
        begin
          SetLength(Loop, 4);
          Loop[0].U := Rx;     Loop[0].V := -Ry;
          Loop[1].U := Rx + W; Loop[1].V := -Ry;
          Loop[2].U := Rx + W; Loop[2].V := -(Ry + H);
          Loop[3].U := Rx;     Loop[3].V := -(Ry + H);
          Loops.Add(Loop);
        end;
      end;
    end;

    if Loops.Count = 0 then
    begin
      AError := 'SVG file contains no valid mask contour geometry.';
      Exit(False);
    end;
    AMask.PolygonLoops := Loops.ToArray;
    AMask.ShapeKind := mskPolygon;
    Result := True;
  finally
    Loops.Free;
  end;
end;

function ImportDxfMask(const AFilePath: string; var AMask: TMaskSpec; out AError: string): Boolean;
var
  Lines: TArray<string>;
  I, Code, N: Integer;
  ValStr, Entity, Layer, CurLayer: string;
  Loops: TList<TMaskLoop2D>;
  CurLoop: TList<TMaskPoint2D>;
  InPoly, HasX, HasY, HasR: Boolean;
  Vx, Vy, Rad: Double;
  P: TMaskPoint2D;

  procedure CommitPoly;
  begin
    if CurLoop.Count >= 3 then
      Loops.Add(CurLoop.ToArray);
    CurLoop.Clear;
    InPoly := False;
    HasX := False;
    HasY := False;
  end;

  procedure CommitCircle;
  var
    K: Integer;
    Angle: Double;
    CircleLoop: TMaskLoop2D;
  begin
    if HasR and (Rad > 0.0) and
       (SameText(CurLayer, 'MASK_CONTOUR') or (CurLayer = '') or SameText(CurLayer, '0')) then
    begin
      SetLength(CircleLoop, 48);
      for K := 0 to 47 do
      begin
        Angle := (2.0 * Pi * K) / 48.0;
        CircleLoop[K].U := Vx + Rad * Cos(Angle);
        CircleLoop[K].V := Vy + Rad * Sin(Angle);
      end;
      Loops.Add(CircleLoop);
    end;
    HasX := False;
    HasY := False;
    HasR := False;
  end;

begin
  AError := '';
  Lines := TFile.ReadAllLines(AFilePath, TEncoding.UTF8);
  N := Length(Lines);
  if N < 4 then
  begin
    AError := 'DXF file is empty or truncated.';
    Exit(False);
  end;

  Loops := TList<TMaskLoop2D>.Create;
  CurLoop := TList<TMaskPoint2D>.Create;
  try
    I := 0;
    Entity := '';
    Layer := '';
    CurLayer := '';
    InPoly := False;
    HasX := False;
    HasY := False;
    HasR := False;
    Vx := 0.0;
    Vy := 0.0;
    Rad := 0.0;

    while I + 1 < N do
    begin
      if not TryStrToInt(Trim(Lines[I]), Code) then
      begin
        Inc(I);
        Continue;
      end;
      ValStr := Trim(Lines[I + 1]);
      Inc(I, 2);

      if Code = 0 then
      begin
        if SameText(Entity, 'CIRCLE') then
          CommitCircle;
        if SameText(Entity, 'VERTEX') and InPoly and HasX and HasY then
        begin
          P.U := Vx;
          P.V := Vy;
          CurLoop.Add(P);
          HasX := False;
          HasY := False;
        end;
        if SameText(Entity, 'LWPOLYLINE') then
          CommitPoly;
        if SameText(ValStr, 'SEQEND') and InPoly then
          CommitPoly;

        Entity := UpperCase(ValStr);
        Layer := '';
        if Entity = 'POLYLINE' then
        begin
          InPoly := False;
          CurLoop.Clear;
          HasX := False;
          HasY := False;
        end
        else if Entity = 'LWPOLYLINE' then
        begin
          InPoly := False;
          CurLoop.Clear;
          HasX := False;
          HasY := False;
        end
        else if Entity = 'CIRCLE' then
        begin
          Vx := 0.0; Vy := 0.0; Rad := 0.0;
          HasX := False; HasY := False; HasR := False;
          CurLayer := '';
        end;
      end
      else if Code = 8 then
      begin
        Layer := UpperCase(ValStr);
        if (Entity = 'POLYLINE') or (Entity = 'LWPOLYLINE') then
          InPoly := SameText(Layer, 'MASK_CONTOUR') or (Layer = '') or SameText(Layer, '0')
        else if Entity = 'CIRCLE' then
          CurLayer := Layer;
      end
      else if Code = 10 then
      begin
        if TryParseFloatInv(ValStr, Vx) then
        begin
          HasX := True;
          if (Entity = 'LWPOLYLINE') and InPoly and HasY then
          begin
            P.U := Vx; P.V := Vy; CurLoop.Add(P);
            HasX := False; HasY := False;
          end;
        end;
      end
      else if Code = 20 then
      begin
        if TryParseFloatInv(ValStr, Vy) then
        begin
          HasY := True;
          if (Entity = 'LWPOLYLINE') and InPoly and HasX then
          begin
            P.U := Vx; P.V := Vy; CurLoop.Add(P);
            HasX := False; HasY := False;
          end;
        end;
      end
      else if Code = 40 then
      begin
        if (Entity = 'CIRCLE') and TryParseFloatInv(ValStr, Rad) then
          HasR := True;
      end;
    end;

    if SameText(Entity, 'CIRCLE') then
      CommitCircle;
    if InPoly then
      CommitPoly;

    if Loops.Count = 0 then
    begin
      AError := 'DXF file contains no valid MASK_CONTOUR polylines or circles.';
      Exit(False);
    end;
    AMask.PolygonLoops := Loops.ToArray;
    AMask.ShapeKind := mskPolygon;
    Result := True;
  finally
    CurLoop.Free;
    Loops.Free;
  end;
end;

function ImportMaskFromFile(const AFilePath: string; var AMask: TMaskSpec;
  out AError: string): Boolean;
var
  Ext: string;
begin
  Result := False;
  AError := '';
  if not TFile.Exists(AFilePath) then
  begin
    AError := 'Mask file not found: ' + AFilePath;
    Exit(False);
  end;
  try
    Ext := LowerCase(ExtractFileExt(AFilePath));
    if Ext = '.csv' then
      Result := ImportCsvMask(AFilePath, AMask, AError)
    else if Ext = '.svg' then
      Result := ImportSvgMask(AFilePath, AMask, AError)
    else if Ext = '.dxf' then
      Result := ImportDxfMask(AFilePath, AMask, AError)
    else
      AError := 'Unsupported mask file format: ' + Ext + ' (expected .csv, .svg, or .dxf)';
  except
    on E: Exception do
    begin
      AError := 'Failed to import mask file: ' + E.Message;
      Result := False;
    end;
  end;
end;

end.
