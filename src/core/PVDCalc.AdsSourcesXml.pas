unit PVDCalc.AdsSourcesXml;

interface

uses
  System.SysUtils, System.Classes, System.IOUtils, System.Math, System.JSON,
  System.Generics.Collections,
  PVDCalc.Types, PVDCalc.Materials, PVDCalc.Geometry, PVDCalc.ProjectIO;

function ImportAdsSourcesXmlIntoProject(const AXmlPath: string;
  const AMatLib: TMaterialLibrary; var AProject: TPvdProject;
  out AImportedCount: Integer; out AWarnings: TArray<string>): Boolean;

implementation

type
  TMagnetronInstanceInfo = record
    Id: string;
    ModelId: string;
    PeakRadiusMm: Double;
    WidthMm: Double;
    HasRacetrack: Boolean;
  end;

function ExtractXmlAttr(const ATag, AAttrName: string): string;
var
  Needle, Quote: string;
  P, Q: Integer;
begin
  Result := '';
  Needle := AAttrName + '="';
  P := Pos(LowerCase(Needle), LowerCase(ATag));
  if P > 0 then
  begin
    Quote := '"';
    P := P + Length(Needle);
  end
  else
  begin
    Needle := AAttrName + '=''';
    P := Pos(LowerCase(Needle), LowerCase(ATag));
    if P <= 0 then
      Exit;
    Quote := '''';
    P := P + Length(Needle);
  end;
  Q := Pos(Quote, ATag, P);
  if Q > P then
    Result := Copy(ATag, P, Q - P);
end;

function ExtractXmlElemText(const ABlock, AElemName: string): string;
var
  OpenTag, CloseTag, LowBlock: string;
  PStart, PEnd, PClose: Integer;
begin
  Result := '';
  LowBlock := LowerCase(ABlock);
  OpenTag := '<' + LowerCase(AElemName);
  PStart := Pos(OpenTag, LowBlock);
  while PStart > 0 do
  begin
    if (PStart + Length(OpenTag) <= Length(ABlock)) and
       CharInSet(ABlock[PStart + Length(OpenTag)], ['>', ' ', '/', #9, #13, #10]) then
      Break;
    PStart := Pos(OpenTag, LowBlock, PStart + 1);
  end;
  if PStart <= 0 then
    Exit;
  PEnd := Pos('>', ABlock, PStart);
  if PEnd <= 0 then
    Exit;
  if (PEnd > 1) and (ABlock[PEnd - 1] = '/') then
    Exit;
  CloseTag := '</' + LowerCase(AElemName) + '>';
  PClose := Pos(CloseTag, LowBlock, PEnd + 1);
  if PClose <= PEnd then
    Exit;
  Result := Trim(Copy(ABlock, PEnd + 1, PClose - PEnd - 1));
  Result := StringReplace(Result, '&quot;', '"', [rfReplaceAll]);
  Result := StringReplace(Result, '&apos;', '''', [rfReplaceAll]);
  Result := StringReplace(Result, '&lt;', '<', [rfReplaceAll]);
  Result := StringReplace(Result, '&gt;', '>', [rfReplaceAll]);
  Result := StringReplace(Result, '&amp;', '&', [rfReplaceAll]);
end;

function MapMaterialAlias(const ARawMaterial: string): string;
var
  LowM: string;
begin
  LowM := LowerCase(Trim(ARawMaterial));
  if LowM = 'graphite' then
    Result := 'C'
  else if LowM = 'silicon' then
    Result := 'Si'
  else if LowM = 'tungsten' then
    Result := 'W'
  else if LowM = 'ruthenium' then
    Result := 'Ru'
  else if LowM = 'cobalt' then
    Result := 'Co'
  else if LowM = 'titanium' then
    Result := 'Ti'
  else if LowM = 'aluminum' then
    Result := 'Al'
  else if LowM = 'aluminium' then
    Result := 'Al'
  else if LowM = 'copper' then
    Result := 'Cu'
  else if LowM = 'molybdenum' then
    Result := 'Mo'
  else if LowM = 'boron' then
    Result := 'B'
  else if LowM = 'boron nitride' then
    Result := 'BN'
  else if LowM = 'boron carbide' then
    Result := 'B4C'
  else
    Result := Trim(ARawMaterial);
end;

function ParseDoubleInv(const AStr: string; ADefault: Double): Double;
begin
  if not TryStrToFloat(Trim(AStr), Result, TFormatSettings.Invariant) then
    Result := ADefault;
end;

function ImportAdsSourcesXmlIntoProject(const AXmlPath: string;
  const AMatLib: TMaterialLibrary; var AProject: TPvdProject;
  out AImportedCount: Integer; out AWarnings: TArray<string>): Boolean;
var
  Text, LowText, OpenTag, Attrs, Block, LayoutTag, DirStr: string;
  InstId, MatRaw, MatSym, MagId, ModelStr, SrcName, PhysJson, InstRef: string;
  StartDeg, DirSign, AngleDeg, AngleRad, ZeroDist, LiftMm, LiftZ: Double;
  P, PEnd, PClose, FlangeIdx, Count: Integer;
  Instances: TDictionary<string, TMagnetronInstanceInfo>;
  InstInfo: TMagnetronInstanceInfo;
  PhysRoot, RtObj: TJSONObject;
  ParsedSources: TList<TPvdSourceProject>;
  WarnList: TList<string>;
  Src: TPvdSourceProject;
  MatEntry: TMaterialEntry;
  HasMat: Boolean;
  FirstAngleDeg: Double;
  HasFirstAngle: Boolean;
begin
  AImportedCount := 0;
  AWarnings := nil;
  Result := False;
  if not TFile.Exists(AXmlPath) then
  begin
    AWarnings := ['File not found: ' + AXmlPath];
    Exit(False);
  end;

  Text := TFile.ReadAllText(AXmlPath, TEncoding.UTF8);
  LowText := LowerCase(Text);

  StartDeg := 90.0;
  DirSign := 1.0;
  P := Pos('<layout', LowText);
  if P > 0 then
  begin
    PEnd := Pos('>', Text, P);
    if PEnd > P then
    begin
      LayoutTag := Copy(Text, P, PEnd - P + 1);
      StartDeg := ParseDoubleInv(ExtractXmlAttr(LayoutTag, 'start'), 90.0);
      DirStr := LowerCase(Trim(ExtractXmlAttr(LayoutTag, 'direction')));
      if DirStr = 'cw' then
        DirSign := -1.0
      else
        DirSign := 1.0;
    end;
  end;

  Instances := TDictionary<string, TMagnetronInstanceInfo>.Create;
  ParsedSources := TList<TPvdSourceProject>.Create;
  WarnList := TList<string>.Create;
  try
    P := 1;
    while True do
    begin
      P := Pos('<magnetroninstance', LowText, P);
      if P <= 0 then
        Break;
      PEnd := Pos('>', Text, P);
      if PEnd <= P then
        Break;
      OpenTag := Copy(Text, P, PEnd - P + 1);
      InstId := ExtractXmlAttr(OpenTag, 'id');
      PClose := Pos('</magnetroninstance>', LowText, PEnd + 1);
      if PClose <= PEnd then
        Break;
      Block := Copy(Text, PEnd + 1, PClose - PEnd - 1);
      InstInfo := Default(TMagnetronInstanceInfo);
      InstInfo.Id := InstId;
      InstInfo.ModelId := ExtractXmlElemText(Block, 'modelId');
      PhysJson := ExtractXmlElemText(Block, 'physicsJson');
      if PhysJson <> '' then
      begin
        try
          PhysRoot := TJSONObject.ParseJSONValue(PhysJson) as TJSONObject;
          try
            if PhysRoot <> nil then
            begin
              RtObj := PhysRoot.GetValue<TJSONObject>('racetrack', nil);
              if RtObj <> nil then
              begin
                InstInfo.PeakRadiusMm := RtObj.GetValue<Double>('peakRadiusMm', 0.0);
                InstInfo.WidthMm := RtObj.GetValue<Double>('widthMm', 0.0);
                InstInfo.HasRacetrack := InstInfo.PeakRadiusMm > 0.0;
              end;
            end;
          finally
            PhysRoot.Free;
          end;
        except
          on E: Exception do
            WarnList.Add(Format('Invalid physicsJson on instance %s: %s', [InstId, E.Message]));
        end;
      end;
      if InstId <> '' then
        Instances.AddOrSetValue(InstId, InstInfo);
      P := PClose + Length('</magnetroninstance>');
    end;

    HasFirstAngle := False;
    FirstAngleDeg := 0.0;

    P := 1;
    while True do
    begin
      P := Pos('<source ', LowText, P);
      if P <= 0 then
        Break;
      PEnd := Pos('>', Text, P);
      if PEnd <= P then
        Break;
      Attrs := Copy(Text, P, PEnd - P + 1);
      PClose := Pos('</source>', LowText, PEnd + 1);
      if PClose <= PEnd then
        Break;
      Block := Copy(Text, PEnd + 1, PClose - PEnd - 1);
      P := PClose + Length('</source>');

      FlangeIdx := StrToIntDef(Trim(ExtractXmlAttr(Attrs, 'flange')), 0);
      if FlangeIdx < 1 then
        Continue;
      MatRaw := ExtractXmlElemText(Block, 'material');
      if MatRaw = '' then
        Continue;
      MagId := Trim(ExtractXmlElemText(Block, 'magnetronId'));
      if SameText(MagId, 'ION') or SameText(MatRaw, 'Ion') then
        Continue;

      MatSym := MapMaterialAlias(MatRaw);
      HasMat := (AMatLib <> nil) and AMatLib.FindBySymbol(MatSym, MatEntry);
      if (AMatLib <> nil) and (not HasMat) then
        WarnList.Add(Format('Flange %d: material "%s" (mapped "%s") not found in materials library',
          [FlangeIdx, MatRaw, MatSym]));

      AngleDeg := StartDeg + DirSign * (FlangeIdx - 1) * 60.0;
      while AngleDeg < 0.0 do
        AngleDeg := AngleDeg + 360.0;
      while AngleDeg >= 360.0 do
        AngleDeg := AngleDeg - 360.0;
      AngleRad := DegToRad(AngleDeg);

      ZeroDist := ParseDoubleInv(ExtractXmlAttr(Attrs, 'zeroDistanceMm'), 100.0);
      LiftMm := Max(0.0, ParseDoubleInv(ExtractXmlAttr(Attrs, 'liftMm'), 0.0));
      LiftZ := ZeroDist + LiftMm;
      if LiftZ <= 0.0 then
        LiftZ := 100.0;

      SrcName := Trim(ExtractXmlAttr(Attrs, 'name'));
      if SrcName = '' then
        SrcName := Format('F%d_%s', [FlangeIdx, MatSym]);

      ModelStr := ExtractXmlElemText(Block, 'model');
      InstRef := Trim(ExtractXmlElemText(Block, 'magnetronInstanceId'));

      Src := Default(TPvdSourceProject);
      Src.Name := SrcName;
      Src.Kind := pskMagnetron;
      Src.MaterialSymbol := MatSym;
      Src.Pose.Kind := pskMagnetron;
      Src.Pose.CenterXMm := 230.0 * Cos(AngleRad);
      Src.Pose.CenterYMm := 230.0 * Sin(AngleRad);
      Src.Pose.LiftZMm := LiftZ;
      Src.Pose.TiltThetaRad := 0.0;
      Src.Pose.TiltPhiRad := 0.0;
      Src.Pose.TargetRadiusMm := 50.8;
      Src.Pose.HasChimneyOverride := True;
      Src.Pose.ChimneyEnabled := (Pos('chimney', LowerCase(ModelStr)) > 0) or SameText(MagId, 'SVAC4');
      Src.Pose.ChimneyRadiusMm := 68.0;
      Src.Pose.ChimneyHeightMm := 240.0;
      Src.Pose.ChimneyBottomZMm := 55.0;

      if (InstRef <> '') and Instances.TryGetValue(InstRef, InstInfo) and InstInfo.HasRacetrack then
      begin
        Src.RacetrackR0Mm := InstInfo.PeakRadiusMm;
        if InstInfo.WidthMm > 0.0 then
          Src.RacetrackSigmaRMm := Max(0.5, InstInfo.WidthMm)
        else
          Src.RacetrackSigmaRMm := 6.0;
      end
      else
      begin
        Src.RacetrackR0Mm := 25.0;
        Src.RacetrackSigmaRMm := 6.0;
      end;

      Src.IonCurrentA := 0.5;
      Src.DischargePowerW := 200.0;
      Src.NegIonYieldOverride := -1.0;

      if not HasFirstAngle then
      begin
        HasFirstAngle := True;
        FirstAngleDeg := AngleDeg;
      end;
      ParsedSources.Add(Src);
    end;

    Count := ParsedSources.Count;
    if Count = 0 then
    begin
      WarnList.Add('No magnetron sources found in ' + AXmlPath);
      AWarnings := WarnList.ToArray;
      Exit(False);
    end;

    AProject.Chamber.ChamberRadiusMm := 350.0;
    AProject.Chamber.ChamberHeightMm := 420.0;
    AProject.Chamber.BladeEnabled := False;
    AProject.Chamber.CarouselEnabled := True;
    AProject.Chamber.CarouselOrbitRadiusMm := 230.0;
    AProject.Chamber.HolderAngleDeg := FirstAngleDeg;
    AProject.Chamber.HolderMotion := cmmFixed;
    AProject.Chamber.ShutterModel := shmRotaryAperture;
    AProject.Chamber.ShutterZMm := 40.0;
    AProject.Chamber.ShutterDiskRadiusMm := 325.0;
    AProject.Chamber.ShutterApertureRadiusMm := 55.0;
    AProject.Chamber.ShutterAngleDeg := FirstAngleDeg;
    AProject.Chamber.ShutterMotion := smmFixed;
    AProject.Chamber.ChimneyEnabled := False;
    AProject.Chamber.ChimneyRadiusMm := 68.0;
    AProject.Chamber.ChimneyHeightMm := 240.0;
    AProject.Sources := ParsedSources.ToArray;
    AImportedCount := Count;
    AWarnings := WarnList.ToArray;
    Result := True;
  finally
    WarnList.Free;
    ParsedSources.Free;
    Instances.Free;
  end;
end;

end.
