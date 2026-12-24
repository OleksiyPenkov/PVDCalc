unit PVDCalc.AdsTelemetry;

interface

uses
  System.SysUtils, System.Classes, System.Generics.Collections,
  PVDCalc.Types, PVDCalc.ProjectIO;

type
  EPvdFormatError = class(Exception);

  TAdsPsuChannelSummary = record
    Active: Boolean;
    ActiveDurationSec: Double;
    MeanVoltageV: Double;
    MedianVoltageV: Double;
    MeanCurrentA: Double;
    MedianCurrentA: Double;
    MeanPowerW: Double;
    EnergyJ: Double;
    MetallicJumpDetected: Boolean;
    PoisonedDurationSec: Double;
    MetallicDurationSec: Double;
  end;

  TAdsTelemetrySample = record
    TimeSec: Double;
    PressureMTorr: Double;
    SubstrateTempC: Double;
    FlowArSccm: Double;
    FlowO2Sccm: Double;
    FlowN2Sccm: Double;
    VoltageV: Double;
    CurrentA: Double;
  end;

  TAdsTelemetryLog = record
    Schema: string;
    TotalRows: Integer;
    DurationSec: Double;
    SampleRateHz: Double;
    ActiveMeanPressureMTorr: Double;
    FlowArMeanSccm: Double;
    FlowO2MeanSccm: Double;
    FlowN2MeanSccm: Double;
    IsO2: Boolean;
    IsN2: Boolean;
    DcA: TAdsPsuChannelSummary;
    G3fB: TAdsPsuChannelSummary;
    G3fC: TAdsPsuChannelSummary;
    HygieneNotes: TArray<string>;
    Samples: TArray<TAdsTelemetrySample>;
  end;

  TAdsRecipeData = record
    Format: string;
    Vars: TArray<TPair<string, string>>;
    WarmUpTimeSec: Double;
    DepositionTimeSec: Double;
    LoopCount: Integer;
    MaterialDepositPerPeriodSec: TArray<TPair<string, Double>>;
    MaterialDepositTotalSec: TArray<TPair<string, Double>>;
    PressureMTorr: Double;
    StageHeightMm: Double;
    MfcFlowsSccm: array[0..3] of Double;
    CurrentSetMa: Double;
    BiasV: Double;
    BiasFreqKHz: Double;
    BiasDutyPct: Double;
    function TryGetFloat(const AKey: string; out AVal: Double): Boolean;
    function TryGetMaterialDepositionTimeSec(const AMaterial: string;
      out APerPeriodSec, ATotalSec: Double): Boolean;
  end;

  TProfilmPoint = record
    XMm: Double;
    YMm: Double;
    ThicknessAngstrom: Double;
  end;

  TProfilmProfile = record
    Is2D: Boolean;
    SourceUnit: string;
    Points: TArray<TProfilmPoint>;
  end;

  TXrcxLayerInfo = record
    StackIndex: Integer;
    StackTitle: string;
    StackRepetitions: Integer;
    Material: string;
    ThicknessAngstrom: Double;
    RoughnessAngstrom: Double;
    DensityGcm3: Double;
    TotalMaterialThicknessAngstrom: Double;
  end;

  TXrcxSummary = record
    ParseFormat: string;
    PrimaryStackIndex: Integer;
    BilayersN: Integer;
    PeriodP1Angstrom: Double;
    PeriodPNAngstrom: Double;
    SubstrateMaterial: string;
    ChiSquared: Double;
    Layers: TArray<TXrcxLayerInfo>;
  end;

  THysteresisDataPoint = record
    FlowSccm: Double;
    VoltageV: Double;
    CurrentA: Double;
    IsUpBranch: Boolean;
    IsN2: Boolean;
  end;

function LoadAdsDscRecipe(const AFilePath: string): TAdsRecipeData;
function LoadAdsRcpxRecipe(const AFilePath: string): TAdsRecipeData;
function LoadAdsDepoJsonRecipe(const AFilePath: string): TAdsRecipeData;
function LoadAdsRecipeAuto(const AFilePath: string): TAdsRecipeData;
function LoadAdsDepoJsonTelemetry(const AFilePath: string;
  AGasMfc1: TAdsGasChannelRole = gcrAuto;
  AGasMfc4: TAdsGasChannelRole = gcrAuto;
  AWarmUpTrimSec: Double = 0.0;
  const APreferredChannel: string = 'auto'): TAdsTelemetryLog;
function LoadAdsTelemetryFile(const AFilePath: string;
  AGasMfc1: TAdsGasChannelRole = gcrAuto;
  AGasMfc4: TAdsGasChannelRole = gcrAuto;
  AWarmUpTrimSec: Double = 0.0;
  const APreferredChannel: string = 'auto'): TAdsTelemetryLog;
function ExtractReactiveHysteresisPoints(const AFilePath: string;
  AGasIsN2: Boolean = False): TArray<THysteresisDataPoint>;
function LoadProfilmAsciiProfile(const AFilePath: string): TProfilmProfile;
function LoadXrcxThicknessSummary(const AFilePath: string): TXrcxSummary;
function SelectXrcxLayerThicknessAngstrom(const ASummary: TXrcxSummary;
  const AMaterial: string; AUsePerPeriod: Boolean = True): Double;

implementation

uses
  System.IOUtils, System.Math, System.StrUtils, System.Zip, System.JSON,
  System.Generics.Defaults, System.RegularExpressions;

type
  TTelemetryTimeMode = (tmHms, tmElapsed);

  TChannelColSpec = record
    ICol: Integer;
    VCol: Integer;
    IScale: Double;
    Swapped: Boolean;
  end;

  TTelemetryLayout = record
    Schema: string;
    TimeMode: TTelemetryTimeMode;
    ElapsedCol: Integer;
    TSubCol: Integer;
    PCol: Integer;
    PScale: Double;
    MfcCols: array[0..3] of Integer;
    DcA: TChannelColSpec;
    G3fB: TChannelColSpec;
    G3fC: TChannelColSpec;
    IsTsv: Boolean;
  end;

  TXrcxStackWork = record
    Title: string;
    Repetitions: Integer;
    PeriodP1: Double;
    PeriodPN: Double;
    Layers: TArray<TXrcxLayerInfo>;
  end;

function IsDepoJsonFile(const AFilePath, AText: string): Boolean; forward;

function WinLongPath(const APath: string): string;
var
  FullPath: string;
begin
  if (Length(APath) >= 245) and (not APath.StartsWith('\\?\')) then
  begin
    FullPath := TPath.GetFullPath(APath);
    if FullPath.StartsWith('\\?\') then
      Exit(FullPath);
    if FullPath.StartsWith('\\') then
      Exit('\\?\UNC\' + Copy(FullPath, 3, MaxInt));
    Exit('\\?\' + FullPath);
  end;
  Result := APath;
end;

function ReadAllBytesSafe(const AFilePath: string): TBytes;
var
  PathUse: string;
  FS: TFileStream;
  Size: Int64;
begin
  PathUse := WinLongPath(AFilePath);
  if not FileExists(PathUse) then
    raise EFileNotFoundException.CreateFmt('File not found: %s', [AFilePath]);
  FS := TFileStream.Create(PathUse, fmOpenRead or fmShareDenyNone);
  try
    Size := FS.Size;
    SetLength(Result, Size);
    if Size > 0 then
      FS.ReadBuffer(Result[0], Size);
  finally
    FS.Free;
  end;
end;

function BytesToTextSafe(const ABytes: TBytes): string;
var
  Offset, Len: Integer;
begin
  Len := Length(ABytes);
  if Len = 0 then
    Exit('');

  if (Len >= 2) and (ABytes[0] = $FF) and (ABytes[1] = $FE) then
    Exit(TEncoding.Unicode.GetString(ABytes, 2, Len - 2));
  if (Len >= 2) and (ABytes[0] = $FE) and (ABytes[1] = $FF) then
    Exit(TEncoding.BigEndianUnicode.GetString(ABytes, 2, Len - 2));

  Offset := 0;
  if (Len >= 3) and (ABytes[0] = $EF) and (ABytes[1] = $BB) and (ABytes[2] = $BF) then
    Offset := 3;

  try
    Result := TEncoding.UTF8.GetString(ABytes, Offset, Len - Offset);
  except
    on EEncodingError do
      Result := TEncoding.ANSI.GetString(ABytes, Offset, Len - Offset);
  end;
end;

function SplitLinesRaw(const AText: string): TArray<string>;
var
  Normalized: string;
begin
  if AText = '' then
    Exit(nil);
  Normalized := StringReplace(AText, #13#10, #10, [rfReplaceAll]);
  Normalized := StringReplace(Normalized, #13, #10, [rfReplaceAll]);
  Result := Normalized.Split([#10]);
end;

function ReadLinesSafe(const AFilePath: string): TArray<string>;
begin
  Result := SplitLinesRaw(BytesToTextSafe(ReadAllBytesSafe(AFilePath)));
end;

function StripBom(const S: string): string;
begin
  if (Length(S) > 0) and (Ord(S[1]) = $FEFF) then
    Result := Copy(S, 2, MaxInt)
  else
    Result := S;
end;

function IsFiniteDouble(AVal: Double): Boolean; inline;
begin
  Result := (not IsNan(AVal)) and (not IsInfinite(AVal));
end;

function TryParseInvariantDouble(const AStr: string; out AVal: Double): Boolean;
var
  Cleaned: string;
begin
  Cleaned := Trim(AStr);
  if Cleaned = '' then
    Exit(False);
  Result := TryStrToFloat(Cleaned, AVal, TFormatSettings.Invariant) and IsFiniteDouble(AVal);
end;

function ParseRecipeNumberEx(const AStr: string; out AVal: Double;
  out AHasExplicitUnit: Boolean): Boolean;
var
  S: string;
  Scale: Double;
begin
  S := Trim(AStr);
  AHasExplicitUnit := False;
  if S = '' then
    Exit(False);
  Scale := 1.0;

  if EndsText('mTorr', S) then
  begin
    S := Trim(Copy(S, 1, Length(S) - 5));
    AHasExplicitUnit := True;
  end
  else if EndsText('mT', S) then
  begin
    S := Trim(Copy(S, 1, Length(S) - 2));
    AHasExplicitUnit := True;
  end
  else if EndsText('Torr', S) then
  begin
    S := Trim(Copy(S, 1, Length(S) - 4));
    Scale := 1000.0;
    AHasExplicitUnit := True;
  end
  else if EndsText('mbar', S) then
  begin
    S := Trim(Copy(S, 1, Length(S) - 4));
    Scale := 750.06168;
    AHasExplicitUnit := True;
  end
  else if EndsText('Pa', S) then
  begin
    S := Trim(Copy(S, 1, Length(S) - 2));
    Scale := 7.5006168;
    AHasExplicitUnit := True;
  end
  else if EndsText('sccm', S) then
  begin
    S := Trim(Copy(S, 1, Length(S) - 4));
    AHasExplicitUnit := True;
  end
  else if EndsText('kHz', S) then
  begin
    S := Trim(Copy(S, 1, Length(S) - 3));
    AHasExplicitUnit := True;
  end
  else if EndsText('Hz', S) then
  begin
    S := Trim(Copy(S, 1, Length(S) - 2));
    Scale := 0.001;
    AHasExplicitUnit := True;
  end
  else if EndsText('min', S) then
  begin
    S := Trim(Copy(S, 1, Length(S) - 3));
    Scale := 60.0;
    AHasExplicitUnit := True;
  end
  else if EndsText('ms', S) then
  begin
    S := Trim(Copy(S, 1, Length(S) - 2));
    Scale := 0.001;
    AHasExplicitUnit := True;
  end
  else if EndsText('mA', S) then
  begin
    S := Trim(Copy(S, 1, Length(S) - 2));
    AHasExplicitUnit := True;
  end
  else if EndsText('cm', S) then
  begin
    S := Trim(Copy(S, 1, Length(S) - 2));
    Scale := 10.0;
    AHasExplicitUnit := True;
  end
  else if EndsText('mm', S) then
  begin
    S := Trim(Copy(S, 1, Length(S) - 2));
    AHasExplicitUnit := True;
  end
  else if EndsText('A', S) then
  begin
    S := Trim(Copy(S, 1, Length(S) - 1));
    Scale := 1000.0;
    AHasExplicitUnit := True;
  end
  else if EndsText('s', S) or EndsText('V', S) or EndsText('%', S) then
  begin
    S := Trim(Copy(S, 1, Length(S) - 1));
    AHasExplicitUnit := True;
  end;

  if TryParseInvariantDouble(S, AVal) then
  begin
    AVal := AVal * Scale;
    Exit(True);
  end;
  Result := False;
end;

function ParseRecipeNumber(const AStr: string; out AVal: Double): Boolean;
var
  HasUnit: Boolean;
begin
  Result := ParseRecipeNumberEx(AStr, AVal, HasUnit);
end;

procedure AddOrAccumulateMaterialTime(AList: TList<TPair<string, Double>>;
  const AMaterial: string; ADeltaSec: Double);
var
  I: Integer;
  MatKey: string;
begin
  MatKey := Trim(AMaterial);
  if (MatKey = '') or (ADeltaSec <= 0.0) then
    Exit;
  for I := 0 to AList.Count - 1 do
    if SameText(AList[I].Key, MatKey) then
    begin
      AList[I] := TPair<string, Double>.Create(AList[I].Key, AList[I].Value + ADeltaSec);
      Exit;
    end;
  AList.Add(TPair<string, Double>.Create(MatKey, ADeltaSec));
end;

function TAdsRecipeData.TryGetFloat(const AKey: string; out AVal: Double): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(Vars) do
    if SameText(Vars[I].Key, AKey) then
      Exit(ParseRecipeNumber(Vars[I].Value, AVal));
  AVal := 0.0;
  Result := False;
end;

function TAdsRecipeData.TryGetMaterialDepositionTimeSec(const AMaterial: string;
  out APerPeriodSec, ATotalSec: Double): Boolean;
var
  I: Integer;
  MatKey: string;
  Val: Double;
begin
  APerPeriodSec := 0.0;
  ATotalSec := 0.0;
  MatKey := Trim(AMaterial);
  if MatKey = '' then
    Exit(False);

  for I := 0 to High(MaterialDepositTotalSec) do
    if SameText(MaterialDepositTotalSec[I].Key, MatKey) and (MaterialDepositTotalSec[I].Value > 0.0) then
    begin
      ATotalSec := MaterialDepositTotalSec[I].Value;
      if I <= High(MaterialDepositPerPeriodSec) then
        APerPeriodSec := MaterialDepositPerPeriodSec[I].Value
      else
        APerPeriodSec := ATotalSec / Max(1, LoopCount);
      Exit(True);
    end;

  if TryGetFloat('time' + MatKey, Val) or TryGetFloat('time_' + MatKey, Val) then
  begin
    if Val > 0.0 then
    begin
      APerPeriodSec := Val;
      ATotalSec := Val * Max(1, LoopCount);
      Exit(True);
    end;
  end;

  Result := False;
end;

function WarmUpTokenToSec(const ARecipe: TAdsRecipeData; const ATokenOrKey: string;
  out ASec: Double): Boolean;
var
  I: Integer;
  Raw: string;
  HasUnit: Boolean;
begin
  ASec := 0.0;
  Raw := Trim(ATokenOrKey);
  for I := 0 to High(ARecipe.Vars) do
    if SameText(ARecipe.Vars[I].Key, Raw) then
    begin
      Raw := Trim(ARecipe.Vars[I].Value);
      Break;
    end;
  if not ParseRecipeNumberEx(Raw, ASec, HasUnit) then
    Exit(False);
  if not HasUnit then
    ASec := ASec * 60.0;
  Result := True;
end;

function PressureUnitScaleToMTorr(const AUnitStr: string; ADefault: Double): Double;
var
  U: string;
begin
  U := LowerCase(Trim(AUnitStr));
  if (U = 'mtorr') or (U = 'mt') then
    Exit(1.0);
  if U = 'torr' then
    Exit(1000.0);
  if U = 'pa' then
    Exit(7.5006168);
  if U = 'mbar' then
    Exit(750.06168);
  Result := ADefault;
end;

function LengthUnitScaleToMm(const AUnitStr: string): Double;
var
  U: string;
begin
  U := LowerCase(Trim(AUnitStr));
  if U = 'cm' then
    Exit(10.0);
  if U = 'm' then
    Exit(1000.0);
  Result := 1.0;
end;

procedure SetOrAppendVar(AList: TList<TPair<string, string>>; const AKey, AVal: string);
var
  I: Integer;
begin
  for I := 0 to AList.Count - 1 do
    if SameText(AList[I].Key, AKey) then
    begin
      AList[I] := TPair<string, string>.Create(AList[I].Key, AVal);
      Exit;
    end;
  AList.Add(TPair<string, string>.Create(AKey, AVal));
end;

function ResolveTokenFloat(const ARecipe: TAdsRecipeData; const AToken: string;
  out AVal: Double): Boolean;
begin
  if ParseRecipeNumber(AToken, AVal) then
    Exit(True);
  Result := ARecipe.TryGetFloat(AToken, AVal);
end;

function TokenizeCommandLine(const ALine: string): TArray<string>;
var
  S: string;
  Tokens: TList<string>;
  I, N: Integer;
  InQuotes: Boolean;
  Cur: string;
begin
  S := Trim(ALine);
  if S = '' then
    Exit(nil);
  Tokens := TList<string>.Create;
  try
    I := 1;
    N := Length(S);
    InQuotes := False;
    Cur := '';
    while I <= N do
    begin
      if S[I] = '"' then
      begin
        InQuotes := not InQuotes;
        if (not InQuotes) and (Cur <> '') then
        begin
          Tokens.Add(Cur);
          Cur := '';
        end;
      end
      else if (not InQuotes) and ((S[I] = ' ') or (S[I] = #9)) then
      begin
        if Cur <> '' then
        begin
          Tokens.Add(Cur);
          Cur := '';
        end;
      end
      else
        Cur := Cur + S[I];
      Inc(I);
    end;
    if Cur <> '' then
      Tokens.Add(Cur);
    Result := Tokens.ToArray;
  finally
    Tokens.Free;
  end;
end;

function LoadAdsDscRecipe(const AFilePath: string): TAdsRecipeData;
var
  Lines, Statements, Tokens: TArray<string>;
  VarList: TList<TPair<string, string>>;
  PerPeriodList, TotalList: TList<TPair<string, Double>>;
  I, J, K, HashPos, MfcIdx, MaxLoop: Integer;
  Line, Stmt, Key, ValStr: string;
  Val, DepositSumSec, LoopMult: Double;
  HasScriptDeposit, HasScriptWarmUp: Boolean;
begin
  Lines := ReadLinesSafe(AFilePath);
  if Length(Lines) = 0 then
    raise EPvdFormatError.CreateFmt('Empty .dsc recipe file: %s', [AFilePath]);

  Result := Default(TAdsRecipeData);
  Result.Format := '.dsc';
  Result.LoopCount := 1;
  VarList := TList<TPair<string, string>>.Create;
  PerPeriodList := TList<TPair<string, Double>>.Create;
  TotalList := TList<TPair<string, Double>>.Create;
  try
    for I := 0 to High(Lines) do
    begin
      Line := Trim(StripBom(Lines[I]));
      if Line = '' then
        Continue;
      HashPos := Pos('#', Line);
      if HashPos > 0 then
        Line := Trim(Copy(Line, 1, HashPos - 1));
      if Line = '' then
        Continue;

      Tokens := TokenizeCommandLine(Line);
      if (Length(Tokens) >= 3) and SameText(Tokens[0], 'var') then
      begin
        Key := Trim(Tokens[1]);
        ValStr := Trim(Tokens[2]);
        SetOrAppendVar(VarList, Key, ValStr);
      end;
    end;
    Result.Vars := VarList.ToArray;

    if Length(Result.Vars) = 0 then
      raise EPvdFormatError.CreateFmt('No variables found in .dsc recipe: %s', [AFilePath]);

    if Result.TryGetFloat('P', Val) or Result.TryGetFloat('Pressure', Val) or
       Result.TryGetFloat('WorkingPressure', Val) then
      Result.PressureMTorr := Val;

    if Result.TryGetFloat('StageHeight', Val) or Result.TryGetFloat('Height', Val) or
       Result.TryGetFloat('LiftZ', Val) then
      Result.StageHeightMm := Val;

    if WarmUpTokenToSec(Result, 'WarmUpTime', Val) then
      Result.WarmUpTimeSec := Val;

    if Result.TryGetFloat('BiasFreq', Val) then
      Result.BiasFreqKHz := Val;
    if Result.TryGetFloat('BiasDuty', Val) then
      Result.BiasDutyPct := Val;

    if Result.TryGetFloat('MFC_1', Val) or Result.TryGetFloat('MFC1', Val) then
      Result.MfcFlowsSccm[0] := Val;
    if Result.TryGetFloat('MFC_2', Val) or Result.TryGetFloat('MFC2', Val) or
       Result.TryGetFloat('FlowAr1', Val) then
      Result.MfcFlowsSccm[1] := Val;
    if Result.TryGetFloat('MFC_3', Val) or Result.TryGetFloat('MFC3', Val) or
       Result.TryGetFloat('FlowAr2', Val) then
      Result.MfcFlowsSccm[2] := Val;
    if Result.TryGetFloat('MFC_4', Val) or Result.TryGetFloat('MFC4', Val) then
      Result.MfcFlowsSccm[3] := Val;

    for I := 0 to High(Result.Vars) do
    begin
      Key := Result.Vars[I].Key;
      if StartsText('current', Key) and ResolveTokenFloat(Result, Key, Val) and (Val > 0.0) then
      begin
        if Result.CurrentSetMa <= 0.0 then
          Result.CurrentSetMa := Val;
      end
      else if StartsText('BiasVoltage', Key) and ResolveTokenFloat(Result, Key, Val) then
      begin
        if (Abs(Val) > 0.0) or (Result.BiasV = 0.0) then
          Result.BiasV := Val;
      end
      else if StartsText('time', Key) and
              (not SameText(Key, 'CleaningTime')) and
              (not SameText(Key, 'WarmUpTime')) and
              (not SameText(Key, 'DCPulseTime')) and
              ResolveTokenFloat(Result, Key, Val) and (Val > 0.0) then
      begin
        if Result.DepositionTimeSec <= 0.0 then
          Result.DepositionTimeSec := Val;
      end;
    end;

    DepositSumSec := 0.0;
    LoopMult := 1.0;
    MaxLoop := 1;
    HasScriptDeposit := False;
    HasScriptWarmUp := False;
    for I := 0 to High(Lines) do
    begin
      Line := Trim(StripBom(Lines[I]));
      HashPos := Pos('#', Line);
      if HashPos > 0 then
        Line := Trim(Copy(Line, 1, HashPos - 1));
      if Line = '' then
        Continue;

      Statements := Line.Split([';']);
      for J := 0 to High(Statements) do
      begin
        Stmt := Trim(Statements[J]);
        if Stmt = '' then
          Continue;
        Tokens := TokenizeCommandLine(Stmt);
        if Length(Tokens) = 0 then
          Continue;

        if SameText(Tokens[0], 'loop') and (Length(Tokens) >= 2) then
        begin
          if ResolveTokenFloat(Result, Tokens[1], Val) and (Val >= 1.0) then
          begin
            LoopMult := Val;
            MaxLoop := Max(MaxLoop, Round(Val));
          end;
        end
        else if SameText(Tokens[0], 'endloop') then
          LoopMult := 1.0
        else if SameText(Tokens[0], 'wait') and (Length(Tokens) >= 2) then
        begin
          for K := 2 to High(Tokens) do
            if ContainsText(Tokens[K], 'warmup') then
            begin
              if WarmUpTokenToSec(Result, Tokens[1], Val) and (Val > 0.0) then
              begin
                Result.WarmUpTimeSec := Val;
                HasScriptWarmUp := True;
              end;
              Break;
            end;
        end
        else if SameText(Tokens[0], 'warmup') and (Length(Tokens) >= 2) and (not HasScriptWarmUp) then
        begin
          if WarmUpTokenToSec(Result, Tokens[1], Val) and (Val > 0.0) then
          begin
            Result.WarmUpTimeSec := Val;
            HasScriptWarmUp := True;
          end;
        end
        else if SameText(Tokens[0], 'deposit') and (Length(Tokens) >= 3) then
        begin
          if not SameText(Tokens[1], 'Ion') then
          begin
            if ResolveTokenFloat(Result, Tokens[2], Val) and (Val > 0.0) then
            begin
              AddOrAccumulateMaterialTime(PerPeriodList, Tokens[1], Val);
              AddOrAccumulateMaterialTime(TotalList, Tokens[1], Val * LoopMult);
              DepositSumSec := DepositSumSec + Val * LoopMult;
              HasScriptDeposit := True;
            end;
          end;
        end
        else if SameText(Tokens[0], 'pressure') and (Length(Tokens) >= 2) then
        begin
          if (not SameText(Tokens[1], 'CleaningPressure')) and
             ResolveTokenFloat(Result, Tokens[1], Val) and (Val > 0.0) then
            Result.PressureMTorr := Val;
        end
        else if SameText(Tokens[0], 'MFC') and (Length(Tokens) >= 3) then
        begin
          if TryStrToInt(Tokens[1], MfcIdx) and (MfcIdx >= 1) and (MfcIdx <= 4) then
          begin
            if ResolveTokenFloat(Result, Tokens[2], Val) and (Val > 0.0) then
              Result.MfcFlowsSccm[MfcIdx - 1] := Val;
          end;
        end
        else if SameText(Tokens[0], 'set') and (Length(Tokens) >= 4) then
        begin
          if SameText(Tokens[1], 'Stage') and ResolveTokenFloat(Result, Tokens[3], Val) then
            Result.StageHeightMm := Val
          else if SameText(Tokens[2], 'Current') and ResolveTokenFloat(Result, Tokens[3], Val) and (Val > 0.0) then
            Result.CurrentSetMa := Val;
        end
        else if SameText(Tokens[0], 'bias') and (Length(Tokens) >= 5) and
                SameText(Tokens[1], 'out') then
        begin
          if ResolveTokenFloat(Result, Tokens[4], Val) and (Abs(Val) > 0.0) then
            Result.BiasV := Val;
        end;
      end;
    end;

    Result.LoopCount := MaxLoop;
    Result.MaterialDepositPerPeriodSec := PerPeriodList.ToArray;
    Result.MaterialDepositTotalSec := TotalList.ToArray;
    if HasScriptDeposit and (DepositSumSec > 0.0) then
      Result.DepositionTimeSec := DepositSumSec;
  finally
    TotalList.Free;
    PerPeriodList.Free;
    VarList.Free;
  end;
end;

function ExtractAttrValue(const AAttrs, AAttrName: string): string;
var
  M: TMatch;
begin
  M := TRegEx.Match(AAttrs, AAttrName + '\s*=\s*"([^"]*)"', [roIgnoreCase]);
  if M.Success and (M.Groups.Count > 1) then
    Result := M.Groups[1].Value
  else
    Result := '';
end;

function LoadAdsRcpxRecipe(const AFilePath: string): TAdsRecipeData;
var
  Text, Attrs, ParamName, ParamUnit, RawVal, ScriptText: string;
  VarList: TList<TPair<string, string>>;
  PerPeriodList, TotalList: TList<TPair<string, Double>>;
  Matches: TMatchCollection;
  M, ScriptMatch: TMatch;
  ScriptLines, Tokens: TArray<string>;
  I, MaxLoop: Integer;
  Val, ScriptDepSum, LoopMult: Double;
  HasScriptDep, HasExplicitUnit: Boolean;
begin
  Text := BytesToTextSafe(ReadAllBytesSafe(AFilePath));
  if Trim(Text) = '' then
    raise EPvdFormatError.CreateFmt('Empty .rcpx recipe file: %s', [AFilePath]);

  Result := Default(TAdsRecipeData);
  Result.Format := '.rcpx';
  Result.LoopCount := 1;
  VarList := TList<TPair<string, string>>.Create;
  PerPeriodList := TList<TPair<string, Double>>.Create;
  TotalList := TList<TPair<string, Double>>.Create;
  try
    Matches := TRegEx.Matches(Text, '<Param\b([^>]*)>([^<]*)</Param>', [roIgnoreCase]);
    for M in Matches do
    begin
      if M.Groups.Count < 3 then
        Continue;
      Attrs := M.Groups[1].Value;
      RawVal := Trim(M.Groups[2].Value);
      ParamName := Trim(ExtractAttrValue(Attrs, 'name'));
      ParamUnit := Trim(ExtractAttrValue(Attrs, 'unit'));
      if ParamName = '' then
        Continue;

      SetOrAppendVar(VarList, ParamName, RawVal);
      if not ParseRecipeNumberEx(RawVal, Val, HasExplicitUnit) then
        Continue;

      if SameText(ParamName, 'P') or SameText(ParamName, 'Pressure') or
         SameText(ParamName, 'WorkingPressure') then
      begin
        if not HasExplicitUnit then
          Val := Val * PressureUnitScaleToMTorr(ParamUnit, 1.0);
        Result.PressureMTorr := Val;
      end
      else if SameText(ParamName, 'Height') or SameText(ParamName, 'StageHeight') or
              SameText(ParamName, 'LiftZ') then
      begin
        if not HasExplicitUnit then
          Val := Val * LengthUnitScaleToMm(ParamUnit);
        Result.StageHeightMm := Val;
      end
      else if SameText(ParamName, 'Conditioning') or SameText(ParamName, 'WarmUpTime') or
              SameText(ParamName, 'Warmup') then
      begin
        if not HasExplicitUnit then
        begin
          if SameText(ParamUnit, 'min') then
            Val := Val * 60.0
          else if SameText(ParamUnit, 'ms') then
            Val := Val * 0.001;
        end;
        Result.WarmUpTimeSec := Val;
      end
      else if SameText(ParamName, 'FlowN21') or SameText(ParamName, 'MFC_1') or
              SameText(ParamName, 'MFC_N21') then
        Result.MfcFlowsSccm[0] := Val
      else if SameText(ParamName, 'FlowAr1') or SameText(ParamName, 'MFC_2') or
              SameText(ParamName, 'MFC_Ar1') then
        Result.MfcFlowsSccm[1] := Val
      else if SameText(ParamName, 'FlowAr2') or SameText(ParamName, 'MFC_3') or
              SameText(ParamName, 'MFC_Ar2') then
        Result.MfcFlowsSccm[2] := Val
      else if SameText(ParamName, 'FlowN22') or SameText(ParamName, 'MFC_4') or
              SameText(ParamName, 'MFC_N22') then
        Result.MfcFlowsSccm[3] := Val
      else if StartsText('Current', ParamName) then
      begin
        if (not HasExplicitUnit) and SameText(ParamUnit, 'A') then
          Val := Val * 1000.0;
        if (Val > 0.0) and (Result.CurrentSetMa <= 0.0) then
          Result.CurrentSetMa := Val;
      end
      else if SameText(ParamName, 'BiasV') or SameText(ParamName, 'BiasVoltage') then
        Result.BiasV := Val
      else if SameText(ParamName, 'BiasFreq') then
      begin
        if (not HasExplicitUnit) and SameText(ParamUnit, 'Hz') then
          Val := Val * 0.001;
        Result.BiasFreqKHz := Val;
      end
      else if SameText(ParamName, 'BiasDuty') then
        Result.BiasDutyPct := Val
      else if (StartsText('Time', ParamName) or SameText(ParamName, 'DepositionTime') or
               SameText(ParamName, 'DepTime')) and
              (not SameText(ParamName, 'TimeAdh')) and
              (not ContainsText(ParamName, 'Clean')) then
      begin
        if not HasExplicitUnit then
        begin
          if SameText(ParamUnit, 'min') then
            Val := Val * 60.0
          else if SameText(ParamUnit, 'ms') then
            Val := Val * 0.001;
        end;
        if (Val > 0.0) and (Result.DepositionTimeSec <= 0.0) then
          Result.DepositionTimeSec := Val;
      end;
    end;
    Result.Vars := VarList.ToArray;

    MaxLoop := 1;
    ScriptMatch := TRegEx.Match(Text, '<Script[^>]*>(?:\s*<!\[CDATA\[)?([\s\S]*?)(?:\]\]>\s*)?</Script>',
      [roIgnoreCase]);
    if ScriptMatch.Success and (ScriptMatch.Groups.Count > 1) then
    begin
      ScriptText := ScriptMatch.Groups[1].Value;
      ScriptLines := SplitLinesRaw(ScriptText);
      ScriptDepSum := 0.0;
      HasScriptDep := False;
      LoopMult := 1.0;

      for I := 0 to High(ScriptLines) do
      begin
        RawVal := Trim(ScriptLines[I]);
        if (RawVal = '') or RawVal.StartsWith('#') then
          Continue;
        Tokens := TokenizeCommandLine(RawVal);
        if Length(Tokens) = 0 then
          Continue;

        if SameText(Tokens[0], 'loop') and (Length(Tokens) >= 2) then
        begin
          if ResolveTokenFloat(Result, Tokens[1], Val) and (Val >= 1.0) then
          begin
            LoopMult := Val;
            MaxLoop := Max(MaxLoop, Round(Val));
          end;
        end
        else if SameText(Tokens[0], 'endloop') then
          LoopMult := 1.0
        else if SameText(Tokens[0], 'delay') and (Length(Tokens) >= 2) and
                (Result.WarmUpTimeSec <= 0.0) then
        begin
          if ResolveTokenFloat(Result, Tokens[1], Val) and (Val > 0.0) then
            Result.WarmUpTimeSec := Val;
        end
        else if SameText(Tokens[0], 'deposit') and (Length(Tokens) >= 3) then
        begin
          if (not SameText(Tokens[1], 'Ion')) and ResolveTokenFloat(Result, Tokens[2], Val) and (Val > 0.0) then
          begin
            AddOrAccumulateMaterialTime(PerPeriodList, Tokens[1], Val);
            AddOrAccumulateMaterialTime(TotalList, Tokens[1], Val * LoopMult);
            ScriptDepSum := ScriptDepSum + Val * LoopMult;
            HasScriptDep := True;
          end;
        end;
      end;

      if HasScriptDep and (ScriptDepSum > 0.0) then
        Result.DepositionTimeSec := ScriptDepSum;
    end;

    Result.LoopCount := MaxLoop;
    Result.MaterialDepositPerPeriodSec := PerPeriodList.ToArray;
    Result.MaterialDepositTotalSec := TotalList.ToArray;

    if (Length(Result.Vars) = 0) and (not ContainsText(Text, '<Recipe')) then
      raise EPvdFormatError.CreateFmt('Unrecognized .rcpx format: %s', [AFilePath]);
  finally
    TotalList.Free;
    PerPeriodList.Free;
    VarList.Free;
  end;
end;

function LoadAdsRecipeAuto(const AFilePath: string): TAdsRecipeData;
var
  Ext, Text: string;
begin
  if EndsText('.depo.json', AFilePath) then
    Exit(LoadAdsDepoJsonRecipe(AFilePath));
  Ext := LowerCase(TPath.GetExtension(AFilePath));
  if Ext = '.dsc' then
    Exit(LoadAdsDscRecipe(AFilePath));
  if Ext = '.rcpx' then
    Exit(LoadAdsRcpxRecipe(AFilePath));

  Text := BytesToTextSafe(ReadAllBytesSafe(AFilePath));
  if IsDepoJsonFile(AFilePath, Text) then
    Result := LoadAdsDepoJsonRecipe(AFilePath)
  else if ContainsText(Text, '<Recipe') or ContainsText(Text, '<Param') then
    Result := LoadAdsRcpxRecipe(AFilePath)
  else
    Result := LoadAdsDscRecipe(AFilePath);
end;

function FindHeaderIndex(const AHeaders: TArray<string>; const AName: string;
  AFallback: Integer): Integer;
var
  I: Integer;
begin
  for I := 0 to High(AHeaders) do
    if SameText(Trim(AHeaders[I]), AName) then
      Exit(I);
  Result := AFallback;
end;

function DetectTelemetryLayout(const AHeaders, AUnits: TArray<string>;
  AForceTsv: Boolean; const AFilePath: string): TTelemetryLayout;
var
  NCols, I: Integer;
  HasElapsed, HasPsuPrefix: Boolean;
begin
  NCols := Length(AHeaders);
  if NCols < 9 then
    raise EPvdFormatError.CreateFmt('Too few columns (%d) in telemetry file: %s',
      [NCols, AFilePath]);

  Result := Default(TTelemetryLayout);
  Result.ElapsedCol := -1;
  Result.TSubCol := -1;
  Result.PCol := -1;
  Result.PScale := 1.0;
  for I := 0 to 3 do
    Result.MfcCols[I] := -1;
  Result.DcA.ICol := -1;
  Result.DcA.VCol := -1;
  Result.DcA.IScale := 0.001;
  Result.G3fB.ICol := -1;
  Result.G3fB.VCol := -1;
  Result.G3fB.IScale := 0.001;
  Result.G3fC.ICol := -1;
  Result.G3fC.VCol := -1;
  Result.G3fC.IScale := 0.001;

  HasElapsed := FindHeaderIndex(AHeaders, 'Elapsed', -1) >= 0;
  HasPsuPrefix := (FindHeaderIndex(AHeaders, 'PSU_DC4001A_V', -1) >= 0) or
                  (FindHeaderIndex(AHeaders, 'PSU_G3F_B_V', -1) >= 0) or
                  (FindHeaderIndex(AHeaders, 'S_G500#1', -1) >= 0);

  if AForceTsv or HasElapsed or HasPsuPrefix then
  begin
    Result.IsTsv := True;
    Result.Schema := Format('TSV_%d', [NCols]);
    if (not HasElapsed) and (Length(AUnits) > 0) and
       (Length(AUnits[0].Split([':'])) = 3) then
    begin
      Result.TimeMode := tmHms;
      Result.ElapsedCol := -1;
    end
    else
    begin
      Result.TimeMode := tmElapsed;
      Result.ElapsedCol := FindHeaderIndex(AHeaders, 'Elapsed', 1);
    end;
    Result.TSubCol := FindHeaderIndex(AHeaders, 'S_KCM91', FindHeaderIndex(AHeaders, 'S_tmp', -1));
    Result.PCol := FindHeaderIndex(AHeaders, 'S_G500#1', FindHeaderIndex(AHeaders, 'S_pm', -1));
    if (Result.PCol >= 0) and (Result.PCol <= High(AUnits)) and
       (not TryParseInvariantDouble(AUnits[Result.PCol], Result.PScale)) then
      Result.PScale := PressureUnitScaleToMTorr(AUnits[Result.PCol], 1.0)
    else
      Result.PScale := 1.0;

    Result.MfcCols[0] := FindHeaderIndex(AHeaders, 'MFC_N21', FindHeaderIndex(AHeaders, 'MFC 1', -1));
    Result.MfcCols[1] := FindHeaderIndex(AHeaders, 'MFC_Ar1', FindHeaderIndex(AHeaders, 'MFC 2', -1));
    Result.MfcCols[2] := FindHeaderIndex(AHeaders, 'MFC_Ar2', FindHeaderIndex(AHeaders, 'MFC 3', -1));
    Result.MfcCols[3] := FindHeaderIndex(AHeaders, 'MFC_N22', FindHeaderIndex(AHeaders, 'MFC 4', -1));

    Result.DcA.ICol := FindHeaderIndex(AHeaders, 'PSU_DC4001A_I', -1);
    Result.DcA.VCol := FindHeaderIndex(AHeaders, 'PSU_DC4001A_V', -1);
    Result.G3fB.ICol := FindHeaderIndex(AHeaders, 'PSU_G3F_B_I', -1);
    Result.G3fB.VCol := FindHeaderIndex(AHeaders, 'PSU_G3F_B_V', -1);
    Result.G3fC.ICol := FindHeaderIndex(AHeaders, 'PSU_G3F_C_I', -1);
    Result.G3fC.VCol := FindHeaderIndex(AHeaders, 'PSU_G3F_C_V', -1);
    Exit;
  end;

  if (NCols >= 36) and SameText(Trim(AHeaders[0]), 'Time') and
     ((Pos('Baratron', AHeaders[2]) > 0) or (Pos('DC 4001 A', AHeaders[24]) > 0)) then
  begin
    Result.Schema := Format('L3_%d', [NCols]);
    Result.TimeMode := tmHms;
    Result.TSubCol := 5;
    Result.PCol := 2;
    Result.PScale := 1.0;
    Result.MfcCols[0] := 16;
    Result.MfcCols[1] := 17;
    Result.MfcCols[2] := 18;
    Result.MfcCols[3] := 19;
    Result.DcA.VCol := 24;
    Result.DcA.ICol := 25;
    Result.DcA.Swapped := True;
    Result.G3fB.ICol := 26;
    Result.G3fB.VCol := 27;
    Result.G3fC.ICol := 29;
    Result.G3fC.VCol := 30;
    Exit;
  end;

  if (NCols = 26) and (SameText(Trim(AHeaders[0]), 'System') or
     (Pos('DC 4001 A', AHeaders[18]) > 0) or (Pos('DC 4001 A', AHeaders[19]) > 0)) then
  begin
    Result.Schema := 'L2_5_26';
    Result.TimeMode := tmHms;
    Result.TSubCol := 3;
    Result.PCol := 1;
    Result.PScale := 1.0;
    Result.DcA.VCol := 18;
    Result.DcA.ICol := 19;
    Result.DcA.Swapped := True;
    Result.G3fB.ICol := 20;
    Result.G3fB.VCol := 21;
    Result.G3fC.ICol := 23;
    Result.G3fC.VCol := 24;
    Exit;
  end;

  if (NCols = 14) and ((Pos('DC Voltage A', AHeaders[11]) > 0) or (Pos('Voltage', AHeaders[11]) > 0)) then
  begin
    Result.Schema := 'L2_14';
    Result.TimeMode := tmHms;
    Result.TSubCol := 1;
    Result.PCol := 2;
    Result.PScale := 1.0;
    Result.DcA.ICol := 10;
    Result.DcA.VCol := 11;
    Result.G3fB.ICol := 12;
    Result.G3fB.VCol := 13;
    Exit;
  end;

  if (NCols = 9) and ((Pos('DC Voltage', AHeaders[8]) > 0) or (Pos('Voltage', AHeaders[8]) > 0)) then
  begin
    Result.Schema := 'L1_9';
    Result.TimeMode := tmHms;
    Result.TSubCol := 1;
    Result.PCol := 2;
    Result.PScale := 1.0;
    Result.DcA.ICol := 7;
    Result.DcA.VCol := 8;
    Exit;
  end;

  raise EPvdFormatError.CreateFmt('Unknown ADS telemetry layout (%d columns) in %s',
    [NCols, AFilePath]);
end;

function TryParseHmsSeconds(const AToken: string; out ASec: Double): Boolean;
var
  Parts: TArray<string>;
  H, M: Integer;
  S: Double;
begin
  ASec := 0.0;
  Parts := Trim(AToken).Split([':']);
  if Length(Parts) <> 3 then
    Exit(False);
  if (not TryStrToInt(Trim(Parts[0]), H)) or
     (not TryStrToInt(Trim(Parts[1]), M)) or
     (not TryParseInvariantDouble(Parts[2], S)) or
     (H < 0) or (H > 23) or (M < 0) or (M > 59) or (S < 0.0) or (S >= 60.0) then
    Exit(False);
  ASec := H * 3600.0 + M * 60.0 + S;
  Result := True;
end;

procedure SmoothHmsTimestamps(var ATimes: TArray<Double>);
var
  N, I, J, K, Cnt: Integer;
  Span: Double;
  OutArr: TArray<Double>;
begin
  N := Length(ATimes);
  if N <= 1 then
    Exit;
  OutArr := Copy(ATimes, 0, N);
  I := 0;
  while I < N do
  begin
    J := I + 1;
    while (J < N) and (Abs(ATimes[J] - ATimes[I]) <= 1.0e-9) do
      Inc(J);
    Cnt := J - I;
    if Cnt > 1 then
    begin
      if (J < N) and (ATimes[J] > ATimes[I]) then
        Span := Min(ATimes[J] - ATimes[I], 1.0)
      else
        Span := 1.0;
      for K := 0 to Cnt - 1 do
        OutArr[I + K] := ATimes[I] + Span * (K / Cnt);
    end;
    I := J;
  end;
  ATimes := OutArr;
end;

function ComputeMedian(const AValues: TArray<Double>): Double;
var
  Sorted: TArray<Double>;
  N, Mid: Integer;
begin
  N := Length(AValues);
  if N = 0 then
    Exit(0.0);
  if N = 1 then
    Exit(AValues[0]);
  Sorted := Copy(AValues, 0, N);
  TArray.Sort<Double>(Sorted);
  Mid := N div 2;
  if (N and 1) = 1 then
    Result := Sorted[Mid]
  else
    Result := 0.5 * (Sorted[Mid - 1] + Sorted[Mid]);
end;

function Hampel3Pt(const AValues: TArray<Double>; ALo, AHi: Double;
  out ASpikeCount: Integer): TArray<Double>;
var
  N, I, Offset, J: Integer;
  V, Med, Mad, SigmaRob, Dev, Thresh: Double;
  HasAnyFinite: Boolean;
  Pass1: TArray<Double>;
  ValidNbrs, Devs: TList<Double>;
begin
  N := Length(AValues);
  SetLength(Result, N);
  ASpikeCount := 0;
  if N = 0 then
    Exit;

  HasAnyFinite := False;
  for I := 0 to N - 1 do
    if IsFiniteDouble(AValues[I]) then
    begin
      HasAnyFinite := True;
      Break;
    end;
  if not HasAnyFinite then
  begin
    for I := 0 to N - 1 do
      Result[I] := 0.0;
    Exit;
  end;

  Pass1 := Copy(AValues, 0, N);
  ValidNbrs := TList<Double>.Create;
  Devs := TList<Double>.Create;
  try
    for I := 0 to N - 1 do
    begin
      V := AValues[I];
      if IsFiniteDouble(V) and (V >= ALo) and (V <= AHi) then
        Continue;

      Inc(ASpikeCount);
      ValidNbrs.Clear;
      for Offset in [-1, 1] do
      begin
        J := I + Offset;
        if (J >= 0) and (J < N) and IsFiniteDouble(AValues[J]) and
           (AValues[J] >= ALo) and (AValues[J] <= AHi) then
          ValidNbrs.Add(AValues[J]);
      end;

      if ValidNbrs.Count = 0 then
      begin
        for Offset in [-2, 2] do
        begin
          J := I + Offset;
          if (J >= 0) and (J < N) and IsFiniteDouble(AValues[J]) and
             (AValues[J] >= ALo) and (AValues[J] <= AHi) then
            ValidNbrs.Add(AValues[J]);
        end;
      end;

      if ValidNbrs.Count > 0 then
        Pass1[I] := ComputeMedian(ValidNbrs.ToArray)
      else if IsFiniteDouble(V) then
        Pass1[I] := EnsureRange(V, ALo, AHi)
      else
        Pass1[I] := 0.0;
    end;

    Result := Copy(Pass1, 0, N);
    for I := 1 to N - 2 do
    begin
      V := Pass1[I];
      ValidNbrs.Clear;
      for Offset in [-2, -1, 1, 2] do
      begin
        J := I + Offset;
        if (J >= 0) and (J < N) then
          ValidNbrs.Add(Pass1[J]);
      end;
      if ValidNbrs.Count >= 3 then
      begin
        Med := ComputeMedian(ValidNbrs.ToArray);
        Devs.Clear;
        for J := 0 to ValidNbrs.Count - 1 do
          Devs.Add(Abs(ValidNbrs[J] - Med));
        Mad := ComputeMedian(Devs.ToArray);
        SigmaRob := Max(1.4826 * Mad, 1.0e-3 + 1.0e-3 * Abs(Med));
        Thresh := Max(6.0 * SigmaRob, 0.1 * Max(1.0, Abs(Med)));
        Dev := Abs(V - Med);
        if (Dev > Thresh) and
           (Abs(V - Pass1[I - 1]) > Thresh) and
           (Abs(V - Pass1[I + 1]) > Thresh) then
        begin
          Inc(ASpikeCount);
          Result[I] := Med;
        end;
      end;
    end;
  finally
    Devs.Free;
    ValidNbrs.Free;
  end;
end;

function ParseColFloat(const AParts: TArray<string>; ACol: Integer;
  AScale: Double = 1.0): Double;
var
  V: Double;
begin
  if ACol < 0 then
    Exit(0.0);
  if ACol >= Length(AParts) then
    Exit(NaN);
  if TryParseInvariantDouble(AParts[ACol], V) then
    Result := V * AScale
  else
    Result := NaN;
end;

procedure AddUniqueNote(ANotes: TList<string>; const ANote: string);
var
  I: Integer;
begin
  if ANote = '' then
    Exit;
  for I := 0 to ANotes.Count - 1 do
    if SameText(ANotes[I], ANote) then
      Exit;
  ANotes.Add(ANote);
end;

procedure SummarizePsuChannel(const ATimes, ADt, AVClean, AIClean: TArray<Double>;
  AWarmUpTrimSec: Double; const AChannelTag: string; ANotes: TList<string>;
  out ASummary: TAdsPsuChannelSummary; out AActiveMask: TArray<Boolean>);
var
  N, K, FirstActiveIdx: Integer;
  CutoffTime, V, IA, SumV, SumI, MinV, MaxV, MaxRawI: Double;
  ActiveVList, ActiveIList: TList<Double>;
  HasIdle50mA: Boolean;
begin
  ASummary := Default(TAdsPsuChannelSummary);
  N := Length(ATimes);
  SetLength(AActiveMask, N);
  if (N = 0) or (Length(AVClean) <> N) or (Length(AIClean) <> N) then
    Exit;

  FirstActiveIdx := -1;
  MaxRawI := 0.0;
  HasIdle50mA := False;
  for K := 0 to N - 1 do
  begin
    if AIClean[K] > MaxRawI then
      MaxRawI := AIClean[K];
    if AVClean[K] > 50.0 then
    begin
      if FirstActiveIdx < 0 then
        FirstActiveIdx := K;
    end
    else if AIClean[K] >= 0.045 then
      HasIdle50mA := True;
  end;

  if FirstActiveIdx < 0 then
  begin
    if (AChannelTag = 'dc_a') and (MaxRawI >= 0.045) then
      AddUniqueNote(ANotes, 'dc4001a_idle_50mA_artifact');
    Exit;
  end;

  if (AChannelTag = 'dc_a') and HasIdle50mA then
    AddUniqueNote(ANotes, 'dc4001a_idle_50mA_gated');

  if AWarmUpTrimSec > 0.0 then
    CutoffTime := ATimes[FirstActiveIdx] + AWarmUpTrimSec - 1.0e-9
  else
    CutoffTime := ATimes[FirstActiveIdx] - 1.0;

  ActiveVList := TList<Double>.Create;
  ActiveIList := TList<Double>.Create;
  try
    SumV := 0.0;
    SumI := 0.0;
    MinV := 1.0e30;
    MaxV := -1.0e30;

    for K := 0 to N - 1 do
    begin
      V := AVClean[K];
      if (V > 50.0) and (ATimes[K] >= CutoffTime) then
      begin
        AActiveMask[K] := True;
        IA := Max(0.0, AIClean[K]);
        ASummary.ActiveDurationSec := ASummary.ActiveDurationSec + ADt[K];
        if V < 500.0 then
          ASummary.PoisonedDurationSec := ASummary.PoisonedDurationSec + ADt[K]
        else
          ASummary.MetallicDurationSec := ASummary.MetallicDurationSec + ADt[K];
        ASummary.EnergyJ := ASummary.EnergyJ + IA * V * ADt[K];
        SumV := SumV + V;
        SumI := SumI + IA;
        if V < MinV then
          MinV := V;
        if V > MaxV then
          MaxV := V;
        ActiveVList.Add(V);
        ActiveIList.Add(IA);
      end
      else
        AActiveMask[K] := False;
    end;

    if ActiveVList.Count > 0 then
    begin
      ASummary.Active := True;
      ASummary.MeanVoltageV := SumV / ActiveVList.Count;
      ASummary.MeanCurrentA := SumI / ActiveIList.Count;
      if ASummary.ActiveDurationSec > 0.0 then
        ASummary.MeanPowerW := ASummary.EnergyJ / ASummary.ActiveDurationSec
      else
        ASummary.MeanPowerW := ASummary.MeanVoltageV * ASummary.MeanCurrentA;
      ASummary.MedianVoltageV := ComputeMedian(ActiveVList.ToArray);
      ASummary.MedianCurrentA := ComputeMedian(ActiveIList.ToArray);
      ASummary.MetallicJumpDetected :=
        (ASummary.PoisonedDurationSec > 0.0) and
        (ASummary.MetallicDurationSec > 0.0) and
        ((MaxV - MinV) >= 150.0);
    end;
  finally
    ActiveIList.Free;
    ActiveVList.Free;
  end;
end;

procedure CleanPsuChannelAndSummarize(const ATimes, ADt: TArray<Double>;
  AIList, AVList: TList<Double>; AWarmUpTrimSec: Double;
  const AChannelTag: string; ANotes: TList<string>;
  out AIClean, AVClean: TArray<Double>;
  out ASummary: TAdsPsuChannelSummary; out AActiveMask: TArray<Boolean>);
var
  Spikes: Integer;
begin
  AIClean := Hampel3Pt(AIList.ToArray, -0.05, 25.0, Spikes);
  if Spikes > 0 then
    AddUniqueNote(ANotes, Format('%s_i_spikes_%d', [AChannelTag, Spikes]));
  AVClean := Hampel3Pt(AVList.ToArray, -20.0, 1200.0, Spikes);
  if Spikes > 0 then
    AddUniqueNote(ANotes, Format('%s_v_spikes_%d', [AChannelTag, Spikes]));
  SummarizePsuChannel(ATimes, ADt, AVClean, AIClean, AWarmUpTrimSec,
    AChannelTag, ANotes, ASummary, AActiveMask);
end;

procedure ResolveAutoGasRoles(const AFilePath: string;
  AGasMfc1, AGasMfc4: TAdsGasChannelRole;
  out ARole1, ARole4: TAdsGasChannelRole);
const
  BOUND_L = '(^|[_\-\s\(\)\[\]/\\\.])';
  BOUND_R = '(?=$|[_\-\s\(\)\[\]/\\\.])';
  OXIDE_PATTERN = '(?i)' + BOUND_L + '(sio2?|al2?o3?|tio2?|wo3?|ta2?o5?|hfo2?|zro2?|nb2?o5?|oxide|o2)' + BOUND_R;
  NITRIDE_PATTERN = '(?i)' + BOUND_L + '(tin|si3?n4?|sinx|aln|bn|w-?bn|cnx?|wnx?|crn|tan|zrn|hfn|nitride|n2)' + BOUND_R;
var
  BaseName: string;
  HasOxide, HasNitride: Boolean;
begin
  ARole1 := AGasMfc1;
  ARole4 := AGasMfc4;
  if (ARole1 <> gcrAuto) and (ARole4 <> gcrAuto) then
    Exit;

  BaseName := TPath.GetFileName(AFilePath);
  HasOxide := TRegEx.IsMatch(BaseName, OXIDE_PATTERN);
  HasNitride := TRegEx.IsMatch(BaseName, NITRIDE_PATTERN);

  if HasOxide and HasNitride then
  begin
    if ARole1 = gcrAuto then
      ARole1 := gcrO2;
    if ARole4 = gcrAuto then
      ARole4 := gcrN2;
  end
  else if HasOxide then
  begin
    if ARole1 = gcrAuto then
      ARole1 := gcrO2;
    if ARole4 = gcrAuto then
      ARole4 := gcrO2;
  end
  else if HasNitride then
  begin
    if ARole1 = gcrAuto then
      ARole1 := gcrN2;
    if ARole4 = gcrAuto then
      ARole4 := gcrN2;
  end;
end;

function SelectPreferredChannelTag(const APreferredChannel: string;
  const ADcA, AG3fB, AG3fC: TAdsPsuChannelSummary): string;
var
  Key: string;
begin
  Key := UpperCase(Trim(APreferredChannel));
  if (Key = 'DC_A') or (Key = 'DCA') or (Key = 'DC4001A') or (Key = 'DC_4001_A') or (Key = 'A') then
    Exit('dc_a');
  if (Key = 'G3F_B') or (Key = 'G3FB') or (Key = 'DC_B') or (Key = 'DCB') or (Key = 'B') then
    Exit('g3f_b');
  if (Key = 'G3F_C') or (Key = 'G3FC') or (Key = 'DC_C') or (Key = 'DCC') or (Key = 'C') then
    Exit('g3f_c');

  Result := 'dc_a';
  if AG3fB.ActiveDurationSec > ADcA.ActiveDurationSec then
    Result := 'g3f_b';
  if (AG3fC.ActiveDurationSec > ADcA.ActiveDurationSec) and
     (AG3fC.ActiveDurationSec > AG3fB.ActiveDurationSec) then
    Result := 'g3f_c';
end;

function LoadAdsTelemetryFile(const AFilePath: string;
  AGasMfc1: TAdsGasChannelRole; AGasMfc4: TAdsGasChannelRole;
  AWarmUpTrimSec: Double; const APreferredChannel: string): TAdsTelemetryLog;
var
  Lines, Headers, Units, Parts: TArray<string>;
  Layout: TTelemetryLayout;
  StartRow, I, K, N, Spikes, ActiveCount: Integer;
  TVal, HmsVal, PrevHms, FirstHms, DayOffset, PrevElapsed, FirstElapsed: Double;
  HasPrevHms, HasPrevElapsed, IsTsvExt: Boolean;
  TimesList, PList, TSubList: TList<Double>;
  MfcLists: array[0..3] of TList<Double>;
  DcAI, DcAV, G3fBI, G3fBV, G3fCI, G3fCV: TList<Double>;
  Times, Dt, PRaw, PClean, TSubRaw, TSubClean: TArray<Double>;
  MfcRaw, MfcClean: array[0..3] of TArray<Double>;
  DcAIClean, DcAVClean, G3fBIClean, G3fBVClean, G3fCIClean, G3fCVClean: TArray<Double>;
  DcAMask, G3fBMask, G3fCMask, SelMask: TArray<Boolean>;
  SelV, SelI: TArray<Double>;
  Notes: TList<string>;
  Role1, Role4: TAdsGasChannelRole;
  SelectedTag: string;
  SumP, SumAr, SumO2, SumN2: Double;
  ArVal, O2Val, N2Val: Double;
  RawText: string;
begin
  if EndsText('.depo.json', AFilePath) then
    Exit(LoadAdsDepoJsonTelemetry(AFilePath, AGasMfc1, AGasMfc4, AWarmUpTrimSec, APreferredChannel));
  if SameText(TPath.GetExtension(AFilePath), '.json') then
  begin
    RawText := BytesToTextSafe(ReadAllBytesSafe(AFilePath));
    if IsDepoJsonFile(AFilePath, RawText) then
      Exit(LoadAdsDepoJsonTelemetry(AFilePath, AGasMfc1, AGasMfc4, AWarmUpTrimSec, APreferredChannel));
  end;

  Lines := ReadLinesSafe(AFilePath);
  if Length(Lines) < 3 then
    raise EPvdFormatError.CreateFmt('Telemetry file has fewer than 3 lines: %s', [AFilePath]);

  Headers := Lines[0].Split([#9]);
  if Length(Headers) > 0 then
    Headers[0] := StripBom(Headers[0]);
  Units := Lines[1].Split([#9]);
  IsTsvExt := SameText(TPath.GetExtension(AFilePath), '.tsv');
  Layout := DetectTelemetryLayout(Headers, Units, IsTsvExt, AFilePath);

  StartRow := 2;
  if Layout.TimeMode = tmElapsed then
  begin
    if (Layout.ElapsedCol >= 0) and (Layout.ElapsedCol < Length(Units)) and
       TryParseInvariantDouble(Units[Layout.ElapsedCol], TVal) then
      StartRow := 1;
  end
  else
  begin
    if (Length(Units) > 0) and TryParseHmsSeconds(Units[0], HmsVal) then
      StartRow := 1;
  end;

  TimesList := TList<Double>.Create;
  PList := TList<Double>.Create;
  TSubList := TList<Double>.Create;
  for I := 0 to 3 do
    MfcLists[I] := TList<Double>.Create;
  DcAI := TList<Double>.Create;
  DcAV := TList<Double>.Create;
  G3fBI := TList<Double>.Create;
  G3fBV := TList<Double>.Create;
  G3fCI := TList<Double>.Create;
  G3fCV := TList<Double>.Create;
  Notes := TList<string>.Create;
  try
    HasPrevHms := False;
    PrevHms := 0.0;
    FirstHms := 0.0;
    DayOffset := 0.0;
    HasPrevElapsed := False;
    PrevElapsed := 0.0;
    FirstElapsed := 0.0;

    for I := StartRow to High(Lines) do
    begin
      if Trim(Lines[I]) = '' then
        Continue;
      Parts := Lines[I].Split([#9]);
      if Layout.TimeMode = tmElapsed then
      begin
        if (Layout.ElapsedCol < 0) or (Layout.ElapsedCol >= Length(Parts)) or
           (not TryParseInvariantDouble(Parts[Layout.ElapsedCol], TVal)) then
          Continue;
        if not HasPrevElapsed then
        begin
          FirstElapsed := TVal;
          PrevElapsed := TVal;
          HasPrevElapsed := True;
        end
        else
        begin
          if TVal < PrevElapsed then
            Continue;
          PrevElapsed := TVal;
        end;
        TimesList.Add(TVal - FirstElapsed);
      end
      else
      begin
        if (Length(Parts) = 0) or (not TryParseHmsSeconds(Parts[0], HmsVal)) then
          Continue;
        if not HasPrevHms then
        begin
          FirstHms := HmsVal;
          HasPrevHms := True;
        end
        else if HmsVal < PrevHms then
        begin
          if (PrevHms >= 22.0 * 3600.0) and (HmsVal <= 2.0 * 3600.0) then
            DayOffset := DayOffset + 86400.0
          else
            Continue;
        end;
        PrevHms := HmsVal;
        TimesList.Add((HmsVal + DayOffset) - FirstHms);
      end;

      PList.Add(ParseColFloat(Parts, Layout.PCol, Layout.PScale));
      TSubList.Add(ParseColFloat(Parts, Layout.TSubCol, 1.0));
      for K := 0 to 3 do
        MfcLists[K].Add(ParseColFloat(Parts, Layout.MfcCols[K], 1.0));

      DcAI.Add(ParseColFloat(Parts, Layout.DcA.ICol, Layout.DcA.IScale));
      DcAV.Add(ParseColFloat(Parts, Layout.DcA.VCol, 1.0));
      G3fBI.Add(ParseColFloat(Parts, Layout.G3fB.ICol, Layout.G3fB.IScale));
      G3fBV.Add(ParseColFloat(Parts, Layout.G3fB.VCol, 1.0));
      G3fCI.Add(ParseColFloat(Parts, Layout.G3fC.ICol, Layout.G3fC.IScale));
      G3fCV.Add(ParseColFloat(Parts, Layout.G3fC.VCol, 1.0));
    end;

    N := TimesList.Count;
    if N < 2 then
      raise EPvdFormatError.CreateFmt('Insufficient valid telemetry rows (%d) in %s', [N, AFilePath]);

    Times := TimesList.ToArray;
    if Layout.TimeMode = tmHms then
      SmoothHmsTimestamps(Times);

    SetLength(Dt, N);
    for K := 0 to N - 2 do
      Dt[K] := Max(0.0, Times[K + 1] - Times[K]);
    Dt[N - 1] := ComputeMedian(Copy(Dt, 0, N - 1));
    if Dt[N - 1] <= 0.0 then
      Dt[N - 1] := 0.5;
    for K := 0 to N - 2 do
      if Dt[K] > 5.0 * Dt[N - 1] then
      begin
        Dt[K] := 5.0 * Dt[N - 1];
        AddUniqueNote(Notes, 'telemetry_logging_gap_capped');
      end;

    PRaw := PList.ToArray;
    PClean := Hampel3Pt(PRaw, 0.0, 1000.0, Spikes);
    if Spikes > 0 then
      AddUniqueNote(Notes, Format('pressure_spikes_%d', [Spikes]));
    TSubRaw := TSubList.ToArray;
    TSubClean := Hampel3Pt(TSubRaw, -50.0, 500.0, Spikes);
    if Spikes > 0 then
      AddUniqueNote(Notes, Format('tsub_spikes_%d', [Spikes]));
    for K := 0 to 3 do
    begin
      MfcRaw[K] := MfcLists[K].ToArray;
      MfcClean[K] := Hampel3Pt(MfcRaw[K], 0.0, 500.0, Spikes);
      if Spikes > 0 then
        AddUniqueNote(Notes, Format('mfc%d_spikes_%d', [K + 1, Spikes]));
    end;

    if Layout.IsTsv then
      AddUniqueNote(Notes, 'tsv_current_units_mA_mislabeled_as_A');
    if Layout.DcA.Swapped then
      AddUniqueNote(Notes, 'legacy_log_dc4001a_header_swapped');

    Result := Default(TAdsTelemetryLog);
    Result.Schema := Layout.Schema;
    Result.TotalRows := N;
    Result.DurationSec := Max(0.0, Times[N - 1] - Times[0]);
    if (N >= 2) and (Result.DurationSec > 0.0) then
      Result.SampleRateHz := (N - 1) / Result.DurationSec;

    CleanPsuChannelAndSummarize(Times, Dt, DcAI, DcAV, AWarmUpTrimSec, 'dc_a', Notes,
      DcAIClean, DcAVClean, Result.DcA, DcAMask);
    CleanPsuChannelAndSummarize(Times, Dt, G3fBI, G3fBV, AWarmUpTrimSec, 'g3f_b', Notes,
      G3fBIClean, G3fBVClean, Result.G3fB, G3fBMask);
    CleanPsuChannelAndSummarize(Times, Dt, G3fCI, G3fCV, AWarmUpTrimSec, 'g3f_c', Notes,
      G3fCIClean, G3fCVClean, Result.G3fC, G3fCMask);

    SelectedTag := SelectPreferredChannelTag(APreferredChannel, Result.DcA, Result.G3fB, Result.G3fC);
    if SelectedTag = 'g3f_b' then
    begin
      SelV := G3fBVClean;
      SelI := G3fBIClean;
      SelMask := G3fBMask;
    end
    else if SelectedTag = 'g3f_c' then
    begin
      SelV := G3fCVClean;
      SelI := G3fCIClean;
      SelMask := G3fCMask;
    end
    else
    begin
      SelV := DcAVClean;
      SelI := DcAIClean;
      SelMask := DcAMask;
    end;

    ResolveAutoGasRoles(AFilePath, AGasMfc1, AGasMfc4, Role1, Role4);

    SetLength(Result.Samples, N);
    SumP := 0.0;
    SumAr := 0.0;
    SumO2 := 0.0;
    SumN2 := 0.0;
    ActiveCount := 0;

    for K := 0 to N - 1 do
    begin
      ArVal := MfcClean[1][K] + MfcClean[2][K];
      O2Val := 0.0;
      N2Val := 0.0;

      case Role1 of
        gcrAr: ArVal := ArVal + MfcClean[0][K];
        gcrO2: O2Val := O2Val + MfcClean[0][K];
        gcrN2: N2Val := N2Val + MfcClean[0][K];
        gcrAuto:
          if SelMask[K] and (MfcClean[0][K] > 0.05) then
            AddUniqueNote(Notes, 'mfc1_gas_role_unresolved_auto');
      end;
      case Role4 of
        gcrAr: ArVal := ArVal + MfcClean[3][K];
        gcrO2: O2Val := O2Val + MfcClean[3][K];
        gcrN2: N2Val := N2Val + MfcClean[3][K];
        gcrAuto:
          if SelMask[K] and (MfcClean[3][K] > 0.05) then
            AddUniqueNote(Notes, 'mfc4_gas_role_unresolved_auto');
      end;

      Result.Samples[K].TimeSec := Times[K];
      Result.Samples[K].PressureMTorr := PClean[K];
      Result.Samples[K].SubstrateTempC := TSubClean[K];
      Result.Samples[K].FlowArSccm := ArVal;
      Result.Samples[K].FlowO2Sccm := O2Val;
      Result.Samples[K].FlowN2Sccm := N2Val;
      Result.Samples[K].VoltageV := SelV[K];
      Result.Samples[K].CurrentA := SelI[K];

      if SelMask[K] then
      begin
        SumP := SumP + PClean[K];
        SumAr := SumAr + ArVal;
        SumO2 := SumO2 + O2Val;
        SumN2 := SumN2 + N2Val;
        Inc(ActiveCount);
      end;
    end;

    if ActiveCount > 0 then
    begin
      Result.ActiveMeanPressureMTorr := SumP / ActiveCount;
      Result.FlowArMeanSccm := SumAr / ActiveCount;
      Result.FlowO2MeanSccm := SumO2 / ActiveCount;
      Result.FlowN2MeanSccm := SumN2 / ActiveCount;
    end
    else
    begin
      ActiveCount := 0;
      for K := 0 to N - 1 do
        if (PClean[K] >= 0.2) and (PClean[K] <= 20.0) then
        begin
          SumP := SumP + PClean[K];
          Inc(ActiveCount);
        end;
      if ActiveCount > 0 then
        Result.ActiveMeanPressureMTorr := SumP / ActiveCount;
    end;

    Result.IsO2 := Result.FlowO2MeanSccm > 0.05;
    Result.IsN2 := Result.FlowN2MeanSccm > 0.05;
    Result.HygieneNotes := Notes.ToArray;
  finally
    Notes.Free;
    G3fCV.Free;
    G3fCI.Free;
    G3fBV.Free;
    G3fBI.Free;
    DcAV.Free;
    DcAI.Free;
    for I := 0 to 3 do
      MfcLists[I].Free;
    TSubList.Free;
    PList.Free;
    TimesList.Free;
  end;
end;

function ExtractReactiveHysteresisPoints(const AFilePath: string;
  AGasIsN2: Boolean): TArray<THysteresisDataPoint>;
var
  Ext, HeaderLine, Delim, DirStr: string;
  Lines, Headers, Parts: TArray<string>;
  DirCol, FlowCol, VCol, ICol, GasCol, I, K: Integer;
  IScale, FlowVal, VVal, IVal, PrevFlow: Double;
  HasPrevFlow, IsUp, PointIsN2: Boolean;
  Pts: TList<THysteresisDataPoint>;
  Pt: THysteresisDataPoint;
  TelLog: TAdsTelemetryLog;
  Mfc1Role: TAdsGasChannelRole;
begin
  Ext := LowerCase(TPath.GetExtension(AFilePath));
  if (Ext = '.log') or (Ext = '.tsv') or EndsText('.depo.json', AFilePath) then
  begin
    if AGasIsN2 then
      Mfc1Role := gcrN2
    else
      Mfc1Role := gcrO2;
    TelLog := LoadAdsTelemetryFile(AFilePath, Mfc1Role, Mfc1Role, 0.0, 'auto');
    Pts := TList<THysteresisDataPoint>.Create;
    try
      HasPrevFlow := False;
      PrevFlow := 0.0;
      IsUp := True;
      for I := 0 to High(TelLog.Samples) do
      begin
        if TelLog.Samples[I].VoltageV <= 50.0 then
          Continue;
        PointIsN2 := AGasIsN2 or (TelLog.IsN2 and not TelLog.IsO2);
        if PointIsN2 then
          FlowVal := TelLog.Samples[I].FlowN2Sccm
        else
          FlowVal := TelLog.Samples[I].FlowO2Sccm;
        if HasPrevFlow then
        begin
          if FlowVal > PrevFlow + 0.05 then
            IsUp := True
          else if FlowVal < PrevFlow - 0.05 then
            IsUp := False;
        end;
        PrevFlow := FlowVal;
        HasPrevFlow := True;

        Pt.FlowSccm := FlowVal;
        Pt.VoltageV := TelLog.Samples[I].VoltageV;
        Pt.CurrentA := Max(0.0, TelLog.Samples[I].CurrentA);
        Pt.IsUpBranch := IsUp;
        Pt.IsN2 := PointIsN2;
        Pts.Add(Pt);
      end;
      if Pts.Count = 0 then
        raise EPvdFormatError.CreateFmt('No active hysteresis points in telemetry log: %s', [AFilePath]);
      Exit(Pts.ToArray);
    finally
      Pts.Free;
    end;
  end;

  Lines := ReadLinesSafe(AFilePath);
  HeaderLine := '';
  I := 0;
  while I < Length(Lines) do
  begin
    HeaderLine := Trim(StripBom(Lines[I]));
    if (HeaderLine <> '') and (not HeaderLine.StartsWith('#')) then
      Break;
    Inc(I);
  end;
  if HeaderLine = '' then
    raise EPvdFormatError.CreateFmt('Empty hysteresis CSV file: %s', [AFilePath]);

  if Pos(#9, HeaderLine) > 0 then
    Delim := #9
  else if Pos(';', HeaderLine) > 0 then
    Delim := ';'
  else
    Delim := ',';

  Headers := HeaderLine.Split([Delim[1]]);
  DirCol := -1;
  FlowCol := -1;
  VCol := -1;
  ICol := -1;
  GasCol := -1;
  IScale := 1.0;

  for K := 0 to High(Headers) do
  begin
    DirStr := LowerCase(Trim(Headers[K]));
    if (DirStr = 'direction') or (DirStr = 'branch') or (DirStr = 'dir') then
      DirCol := K
    else if (DirCol < 0) and ContainsText(DirStr, 'direction') then
      DirCol := K
    else if (FlowCol < 0) and (ContainsText(DirStr, 'flow') or ContainsText(DirStr, 'sccm')) then
      FlowCol := K
    else if (VCol < 0) and (ContainsText(DirStr, 'v_discharge') or ContainsText(DirStr, 'voltage') or
                            (DirStr = 'v_d') or (DirStr = 'v')) then
      VCol := K
    else if (ICol < 0) and (ContainsText(DirStr, 'current') or StartsText('i_', DirStr) or (DirStr = 'i')) then
    begin
      ICol := K;
      if ContainsText(DirStr, '_ma') or ContainsText(DirStr, '(ma)') then
        IScale := 0.001;
    end
    else if (GasCol < 0) and ((DirStr = 'gas') or (DirStr = 'is_n2')) then
      GasCol := K;
  end;

  if (FlowCol < 0) or (VCol < 0) then
    raise EPvdFormatError.CreateFmt('Missing flow/voltage columns in hysteresis CSV: %s', [AFilePath]);

  Pts := TList<THysteresisDataPoint>.Create;
  try
    HasPrevFlow := False;
    PrevFlow := 0.0;
    IsUp := True;
    for K := I + 1 to High(Lines) do
    begin
      HeaderLine := Trim(Lines[K]);
      if (HeaderLine = '') or HeaderLine.StartsWith('#') then
        Continue;
      Parts := HeaderLine.Split([Delim[1]]);
      if (FlowCol >= Length(Parts)) or (VCol >= Length(Parts)) then
        Continue;
      if (not TryParseInvariantDouble(Parts[FlowCol], FlowVal)) or
         (not TryParseInvariantDouble(Parts[VCol], VVal)) then
        Continue;
      if (ICol >= 0) and (ICol < Length(Parts)) and TryParseInvariantDouble(Parts[ICol], IVal) then
        IVal := IVal * IScale
      else
        IVal := 0.0;

      if (DirCol >= 0) and (DirCol < Length(Parts)) then
      begin
        DirStr := LowerCase(Trim(Parts[DirCol]));
        IsUp := (DirStr = 'up') or (DirStr = 'increasing') or (DirStr = 'asc') or
                (DirStr = '1') or (DirStr = 'true');
      end
      else
      begin
        if HasPrevFlow then
        begin
          if FlowVal > PrevFlow + 1.0e-6 then
            IsUp := True
          else if FlowVal < PrevFlow - 1.0e-6 then
            IsUp := False;
        end;
      end;
      PrevFlow := FlowVal;
      HasPrevFlow := True;

      PointIsN2 := AGasIsN2;
      if (GasCol >= 0) and (GasCol < Length(Parts)) then
      begin
        DirStr := LowerCase(Trim(Parts[GasCol]));
        if (DirStr = 'n2') or (DirStr = '1') or (DirStr = 'true') then
          PointIsN2 := True
        else if (DirStr = 'o2') or (DirStr = '0') or (DirStr = 'false') then
          PointIsN2 := False;
      end;

      Pt.FlowSccm := FlowVal;
      Pt.VoltageV := VVal;
      Pt.CurrentA := IVal;
      Pt.IsUpBranch := IsUp;
      Pt.IsN2 := PointIsN2;
      Pts.Add(Pt);
    end;

    if Pts.Count = 0 then
      raise EPvdFormatError.CreateFmt('No valid rows in hysteresis CSV: %s', [AFilePath]);
    Result := Pts.ToArray;
  finally
    Pts.Free;
  end;
end;

function HasBinaryPayload(const ABytes: TBytes): Boolean;
var
  I, CheckLen: Integer;
  B: Byte;
begin
  if Length(ABytes) = 0 then
    Exit(False);
  if (Length(ABytes) >= 2) and
     (((ABytes[0] = $FF) and (ABytes[1] = $FE)) or
      ((ABytes[0] = $FE) and (ABytes[1] = $FF))) then
    Exit(False);

  CheckLen := Min(Length(ABytes), 512);
  for I := 0 to CheckLen - 1 do
  begin
    B := ABytes[I];
    if (B = 0) or ((B < 32) and (B <> 9) and (B <> 10) and (B <> 13)) then
      Exit(True);
  end;
  Result := False;
end;

function IsKnownLengthUnit(const AUnitStr: string): Boolean;
var
  U: string;
begin
  U := LowerCase(Trim(AUnitStr));
  Result :=
    (U = 'nm') or (U = 'nanometer') or (U = 'nanometers') or
    (U = 'nanometre') or (U = 'nanometres') or
    (U = 'um') or (U = #$00B5 + 'm') or (U = #$03BC + 'm') or
    (U = 'micron') or (U = 'microns') or
    (U = 'micrometer') or (U = 'micrometers') or
    (U = 'micrometre') or (U = 'micrometres') or
    (U = 'mm') or (U = 'millimeter') or (U = 'millimeters') or
    (U = 'millimetre') or (U = 'millimetres') or
    (U = 'cm') or (U = 'm') or
    (U = 'a') or (U = #$00C5) or (U = #$00E5) or
    (U = 'angstrom') or (U = 'angstroms');
end;

function ExtractUnitTagFromHeader(const AHeader: string): string;
var
  M: TMatch;
  LowH, Cand: string;
begin
  Result := '';
  M := TRegEx.Match(AHeader, '[\(\[]\s*([^\)\]]+)\s*[\)\]]');
  if M.Success and (M.Groups.Count > 1) then
    Result := Trim(M.Groups[1].Value)
  else
  begin
    LowH := Trim(AHeader);
    M := TRegEx.Match(LowH, '_([A-Za-z' + #$00B5 + #$03BC + #$00C5 + #$00E5 + ']+)$');
    if M.Success and (M.Groups.Count > 1) then
    begin
      Cand := Trim(M.Groups[1].Value);
      if IsKnownLengthUnit(Cand) then
        Result := Cand;
    end;
  end;
end;

function UnitToAngstromFactor(const AUnitStr: string; out ACanonicalUnit: string): Double;
var
  U: string;
begin
  U := LowerCase(Trim(AUnitStr));
  if (U = 'nm') or (U = 'nanometer') or (U = 'nanometers') or
     (U = 'nanometre') or (U = 'nanometres') then
  begin
    ACanonicalUnit := 'nm';
    Exit(10.0);
  end;
  if (U = 'um') or (U = #$00B5 + 'm') or (U = #$03BC + 'm') or
     (U = 'micron') or (U = 'microns') or
     (U = 'micrometer') or (U = 'micrometers') or
     (U = 'micrometre') or (U = 'micrometres') then
  begin
    ACanonicalUnit := 'um';
    Exit(10000.0);
  end;
  if (U = 'mm') or (U = 'millimeter') or (U = 'millimeters') or
     (U = 'millimetre') or (U = 'millimetres') then
  begin
    ACanonicalUnit := 'mm';
    Exit(1.0e7);
  end;
  if (U = 'a') or (U = #$00C5) or (U = #$00E5) or
     (U = 'angstrom') or (U = 'angstroms') then
  begin
    ACanonicalUnit := 'A';
    Exit(1.0);
  end;
  ACanonicalUnit := 'A';
  Result := 1.0;
end;

function UnitToMmFactor(const AUnitStr: string): Double;
var
  U: string;
begin
  U := LowerCase(Trim(AUnitStr));
  if (U = 'nm') then
    Exit(1.0e-6);
  if (U = 'um') or (U = #$00B5 + 'm') or (U = #$03BC + 'm') or (U = 'micron') or (U = 'microns') then
    Exit(0.001);
  if U = 'cm' then
    Exit(10.0);
  if U = 'm' then
    Exit(1000.0);
  Result := 1.0;
end;

function SplitAsciiDataLine(const ALine: string; ADelimChar: Char): TArray<string>;
var
  Parts: TArray<string>;
  List: TList<string>;
  I: Integer;
begin
  if ADelimChar = ' ' then
  begin
    Parts := Trim(ALine).Split([' ', #9]);
    List := TList<string>.Create;
    try
      for I := 0 to High(Parts) do
        if Trim(Parts[I]) <> '' then
          List.Add(Trim(Parts[I]));
      Result := List.ToArray;
    finally
      List.Free;
    end;
  end
  else
    Result := ALine.Split([ADelimChar]);
end;

function LoadProfilmAsciiProfile(const AFilePath: string): TProfilmProfile;
var
  RawBytes: TBytes;
  Lines, Tokens, HeaderTokens: TArray<string>;
  I, J, DataStartIdx: Integer;
  Line, MetaKey, MetaVal, XUnit, YUnit, ZUnit, CanonZUnit: string;
  XFactor, YFactor, ZFactor, XVal, YVal, ZVal, Dummy: Double;
  DelimChar: Char;
  HasHeaderRow: Boolean;
  Pts: TList<TProfilmPoint>;
  Pt: TProfilmPoint;
begin
  if SameText(TPath.GetExtension(AFilePath), '.fibps') then
    raise EPvdFormatError.CreateFmt(
      'unsupported_binary_fibps: %s (export ASCII .csv/.tsv/.xyz from Profilm 3D)', [AFilePath]);

  RawBytes := ReadAllBytesSafe(AFilePath);
  if HasBinaryPayload(RawBytes) then
    raise EPvdFormatError.CreateFmt(
      'unsupported_binary_fibps: binary profiler file %s is not supported', [AFilePath]);

  Lines := SplitLinesRaw(BytesToTextSafe(RawBytes));
  if Length(Lines) = 0 then
    raise EPvdFormatError.CreateFmt('Empty Profilm ASCII file: %s', [AFilePath]);

  XUnit := 'mm';
  YUnit := 'mm';
  ZUnit := '';
  DelimChar := #0;
  DataStartIdx := -1;
  HasHeaderRow := False;
  HeaderTokens := nil;

  for I := 0 to High(Lines) do
  begin
    Line := Trim(StripBom(Lines[I]));
    if (Line = '') or Line.StartsWith('#') then
      Continue;

    if (Pos(':', Line) > 0) and (Pos(',', Line) = 0) and (Pos(#9, Line) = 0) then
    begin
      J := Pos(':', Line);
      MetaKey := LowerCase(Trim(Copy(Line, 1, J - 1)));
      MetaVal := Trim(Copy(Line, J + 1, MaxInt));
      if ContainsText(MetaKey, 'x unit') or (MetaKey = 'x_units') then
        XUnit := MetaVal
      else if ContainsText(MetaKey, 'y unit') or (MetaKey = 'y_units') then
        YUnit := MetaVal
      else if ContainsText(MetaKey, 'z unit') or ContainsText(MetaKey, 'height unit') or
              ContainsText(MetaKey, 'thickness unit') or (MetaKey = 'z_units') then
        ZUnit := MetaVal
      else if ContainsText(MetaKey, 'lateral unit') then
      begin
        XUnit := MetaVal;
        YUnit := MetaVal;
      end;
      HeaderTokens := nil;
      Continue;
    end;

    if Pos(#9, Line) > 0 then
      DelimChar := #9
    else if Pos(',', Line) > 0 then
      DelimChar := ','
    else if Pos(';', Line) > 0 then
      DelimChar := ';'
    else
      DelimChar := ' ';

    Tokens := SplitAsciiDataLine(Line, DelimChar);
    if (Length(Tokens) >= 2) and
       TryParseInvariantDouble(Tokens[0], Dummy) and
       TryParseInvariantDouble(Tokens[1], Dummy) then
    begin
      DataStartIdx := I;
      if Length(HeaderTokens) = Length(Tokens) then
      begin
        HasHeaderRow := True;
        if Length(HeaderTokens) = 2 then
        begin
          if ExtractUnitTagFromHeader(HeaderTokens[0]) <> '' then
            XUnit := ExtractUnitTagFromHeader(HeaderTokens[0]);
          if (ZUnit = '') and (ExtractUnitTagFromHeader(HeaderTokens[1]) <> '') then
            ZUnit := ExtractUnitTagFromHeader(HeaderTokens[1]);
        end
        else if Length(HeaderTokens) >= 3 then
        begin
          if ExtractUnitTagFromHeader(HeaderTokens[0]) <> '' then
            XUnit := ExtractUnitTagFromHeader(HeaderTokens[0]);
          if ExtractUnitTagFromHeader(HeaderTokens[1]) <> '' then
            YUnit := ExtractUnitTagFromHeader(HeaderTokens[1]);
          if (ZUnit = '') and (ExtractUnitTagFromHeader(HeaderTokens[2]) <> '') then
            ZUnit := ExtractUnitTagFromHeader(HeaderTokens[2]);
        end;
      end;
      Break;
    end;
    HeaderTokens := Tokens;
  end;

  if (DataStartIdx < 0) or (DataStartIdx > High(Lines)) then
    raise EPvdFormatError.CreateFmt('No data rows found in Profilm ASCII file: %s', [AFilePath]);

  XFactor := UnitToMmFactor(XUnit);
  YFactor := UnitToMmFactor(YUnit);
  if (ZUnit = '') and (not HasHeaderRow) then
    ZUnit := 'A';
  ZFactor := UnitToAngstromFactor(ZUnit, CanonZUnit);

  Result := Default(TProfilmProfile);
  Result.SourceUnit := CanonZUnit;
  Pts := TList<TProfilmPoint>.Create;
  try
    for I := DataStartIdx to High(Lines) do
    begin
      Line := Trim(Lines[I]);
      if (Line = '') or Line.StartsWith('#') then
        Continue;
      Tokens := SplitAsciiDataLine(Line, DelimChar);
      if Length(Tokens) = 2 then
      begin
        if TryParseInvariantDouble(Tokens[0], XVal) and
           TryParseInvariantDouble(Tokens[1], ZVal) then
        begin
          Pt.XMm := XVal * XFactor;
          Pt.YMm := 0.0;
          Pt.ThicknessAngstrom := ZVal * ZFactor;
          Pts.Add(Pt);
        end;
      end
      else if Length(Tokens) >= 3 then
      begin
        if TryParseInvariantDouble(Tokens[0], XVal) and
           TryParseInvariantDouble(Tokens[1], YVal) and
           TryParseInvariantDouble(Tokens[2], ZVal) then
        begin
          Result.Is2D := True;
          Pt.XMm := XVal * XFactor;
          Pt.YMm := YVal * YFactor;
          Pt.ThicknessAngstrom := ZVal * ZFactor;
          Pts.Add(Pt);
        end;
      end;
    end;

    if Pts.Count = 0 then
      raise EPvdFormatError.CreateFmt('Zero valid numeric points in Profilm ASCII file: %s', [AFilePath]);
    Result.Points := Pts.ToArray;
  finally
    Pts.Free;
  end;
end;

function ExtractBalancedJsonObject(const AText: string): string;
var
  I, N, Depth, StartIdx: Integer;
  InStr, Escape: Boolean;
  Ch: Char;
begin
  Result := '';
  N := Length(AText);
  StartIdx := 0;
  for I := 1 to N do
    if AText[I] = '{' then
    begin
      StartIdx := I;
      Break;
    end;
  if StartIdx = 0 then
    Exit;

  Depth := 0;
  InStr := False;
  Escape := False;
  for I := StartIdx to N do
  begin
    Ch := AText[I];
    if Escape then
    begin
      Escape := False;
      Continue;
    end;
    if InStr and (Ch = '\') then
    begin
      Escape := True;
      Continue;
    end;
    if Ch = '"' then
    begin
      InStr := not InStr;
      Continue;
    end;
    if not InStr then
    begin
      if Ch = '{' then
        Inc(Depth)
      else if Ch = '}' then
      begin
        Dec(Depth);
        if Depth = 0 then
          Exit(Copy(AText, StartIdx, I - StartIdx + 1));
      end;
    end;
  end;
end;

function FindByteSequence(const AHaystack, ANeedle: TBytes): Integer;
var
  MaxIdx, I, J: Integer;
  Match: Boolean;
begin
  Result := -1;
  if (Length(ANeedle) = 0) or (Length(AHaystack) < Length(ANeedle)) then
    Exit;
  MaxIdx := Length(AHaystack) - Length(ANeedle);
  for I := 0 to MaxIdx do
  begin
    Match := True;
    for J := 0 to High(ANeedle) do
      if AHaystack[I + J] <> ANeedle[J] then
      begin
        Match := False;
        Break;
      end;
    if Match then
      Exit(I);
  end;
end;

function FindJsonPairCI(AObj: TJSONObject; const AKey: string): TJSONPair;
var
  Pair: TJSONPair;
begin
  Result := nil;
  if AObj = nil then
    Exit;
  for Pair in AObj do
    if SameText(Pair.JsonString.Value, AKey) then
      Exit(Pair);
end;

function GetJsonObjectCI(AObj: TJSONObject; const AKey: string): TJSONObject;
var
  Pair: TJSONPair;
begin
  Pair := FindJsonPairCI(AObj, AKey);
  if (Pair <> nil) and (Pair.JsonValue is TJSONObject) then
    Result := Pair.JsonValue as TJSONObject
  else
    Result := nil;
end;

function GetJsonArrayCI(AObj: TJSONObject; const AKey: string): TJSONArray;
var
  Pair: TJSONPair;
begin
  Pair := FindJsonPairCI(AObj, AKey);
  if (Pair <> nil) and (Pair.JsonValue is TJSONArray) then
    Result := Pair.JsonValue as TJSONArray
  else
    Result := nil;
end;

function GetJsonStringCI(AObj: TJSONObject; const AKey, ADefault: string): string;
var
  Pair: TJSONPair;
begin
  Pair := FindJsonPairCI(AObj, AKey);
  if Pair = nil then
    Exit(ADefault);
  if Pair.JsonValue is TJSONString then
    Result := (Pair.JsonValue as TJSONString).Value
  else if Pair.JsonValue <> nil then
    Result := Pair.JsonValue.Value
  else
    Result := ADefault;
end;

function GetJsonDoubleCI(AObj: TJSONObject; const AKey: string; ADefault: Double): Double;
var
  Pair: TJSONPair;
  Val: Double;
begin
  Result := ADefault;
  Pair := FindJsonPairCI(AObj, AKey);
  if Pair = nil then
    Exit;
  if Pair.JsonValue is TJSONNumber then
  begin
    Val := (Pair.JsonValue as TJSONNumber).AsDouble;
    if IsFiniteDouble(Val) then
      Result := Val;
  end
  else if (Pair.JsonValue <> nil) and TryParseInvariantDouble(Pair.JsonValue.Value, Val) then
    Result := Val;
end;

function GetJsonIntCI(AObj: TJSONObject; const AKey: string; ADefault: Integer): Integer;
var
  Pair: TJSONPair;
  VInt: Integer;
  VDbl: Double;
begin
  Result := ADefault;
  Pair := FindJsonPairCI(AObj, AKey);
  if Pair = nil then
    Exit;
  if Pair.JsonValue is TJSONNumber then
  begin
    VDbl := (Pair.JsonValue as TJSONNumber).AsDouble;
    if IsFiniteDouble(VDbl) and (VDbl >= Low(Integer)) and (VDbl <= High(Integer)) then
      Result := Round(VDbl);
  end
  else if Pair.JsonValue <> nil then
  begin
    if TryStrToInt(Trim(Pair.JsonValue.Value), VInt) then
      Result := VInt
    else if TryParseInvariantDouble(Pair.JsonValue.Value, VDbl) and
            (VDbl >= Low(Integer)) and (VDbl <= High(Integer)) then
      Result := Round(VDbl);
  end;
end;

function IsDepoJsonFile(const AFilePath, AText: string): Boolean;
begin
  if EndsText('.depo.json', AFilePath) then
    Exit(True);
  Result := SameText(TPath.GetExtension(AFilePath), '.json') and
    ContainsText(AText, '"deposition-snapshot"');
end;

function DepoJsonMaterialMatches(const ASourceMat, ADepositedMat: string): Boolean;
var
  S, D: string;
begin
  S := Trim(ASourceMat);
  D := Trim(ADepositedMat);
  if SameText(S, D) then
    Exit(True);
  Result := SameText(D, 'C') and SameText(S, 'Graphite');
end;

function LoadAdsDepoJsonRecipe(const AFilePath: string): TAdsRecipeData;
var
  Text, KindStr, ParamName, ParamUnit, RawVal, ScriptText, ChanName: string;
  RootVal: TJSONValue;
  RootObj, RecipeObj, ParamObj, SrcObj: TJSONObject;
  ParamsArr, SourcesArr: TJSONArray;
  VarList: TList<TPair<string, string>>;
  PerPeriodList, TotalList: TList<TPair<string, Double>>;
  ScriptLines, Tokens: TArray<string>;
  I, K, MaxLoop: Integer;
  Val, ScriptDepSum, LoopMult, DistMm: Double;
  HasScriptDep, HasExplicitUnit, SeenNonIonDeposit: Boolean;
begin
  Text := BytesToTextSafe(ReadAllBytesSafe(AFilePath));
  if Trim(Text) = '' then
    raise EPvdFormatError.CreateFmt('Empty .depo.json file: %s', [AFilePath]);

  RootVal := TJSONObject.ParseJSONValue(Text);
  if (RootVal = nil) or (not (RootVal is TJSONObject)) then
  begin
    RootVal.Free;
    raise EPvdFormatError.CreateFmt('Invalid JSON object in .depo.json file: %s', [AFilePath]);
  end;

  VarList := TList<TPair<string, string>>.Create;
  PerPeriodList := TList<TPair<string, Double>>.Create;
  TotalList := TList<TPair<string, Double>>.Create;
  try
    RootObj := RootVal as TJSONObject;
    KindStr := GetJsonStringCI(RootObj, 'kind', '');
    if (KindStr <> '') and (not SameText(KindStr, 'deposition-snapshot')) then
      raise EPvdFormatError.CreateFmt('Unexpected .depo.json kind "%s": %s', [KindStr, AFilePath]);

    Result := Default(TAdsRecipeData);
    Result.Format := '.depo.json';
    Result.LoopCount := 1;

    RecipeObj := GetJsonObjectCI(RootObj, 'recipe');
    if RecipeObj = nil then
      raise EPvdFormatError.CreateFmt('Missing "recipe" object in .depo.json file: %s', [AFilePath]);

    ParamsArr := GetJsonArrayCI(RecipeObj, 'params');
    if ParamsArr <> nil then
    begin
      for I := 0 to ParamsArr.Count - 1 do
      begin
        if not (ParamsArr.Items[I] is TJSONObject) then
          Continue;
        ParamObj := ParamsArr.Items[I] as TJSONObject;
        ParamName := Trim(GetJsonStringCI(ParamObj, 'name', ''));
        ParamUnit := Trim(GetJsonStringCI(ParamObj, 'units',
          GetJsonStringCI(ParamObj, 'unit', '')));
        RawVal := Trim(GetJsonStringCI(ParamObj, 'value', ''));
        if ParamName = '' then
          Continue;

        SetOrAppendVar(VarList, ParamName, RawVal);
        if not ParseRecipeNumberEx(RawVal, Val, HasExplicitUnit) then
          Continue;

        if SameText(ParamName, 'P') or SameText(ParamName, 'Pressure') or
           SameText(ParamName, 'WorkingPressure') then
        begin
          if not HasExplicitUnit then
            Val := Val * PressureUnitScaleToMTorr(ParamUnit, 1.0);
          Result.PressureMTorr := Val;
        end
        else if SameText(ParamName, 'Height') or SameText(ParamName, 'StageHeight') or
                SameText(ParamName, 'LiftZ') then
        begin
          if not HasExplicitUnit then
            Val := Val * LengthUnitScaleToMm(ParamUnit);
          Result.StageHeightMm := Val;
        end
        else if SameText(ParamName, 'Conditioning') or SameText(ParamName, 'WarmUpTime') or
                SameText(ParamName, 'Warmup') then
        begin
          if not HasExplicitUnit then
          begin
            if SameText(ParamUnit, 'min') then
              Val := Val * 60.0
            else if SameText(ParamUnit, 'ms') then
              Val := Val * 0.001;
          end;
          Result.WarmUpTimeSec := Val;
        end
        else if SameText(ParamName, 'FlowN21') or SameText(ParamName, 'MFC_1') or
                SameText(ParamName, 'MFC_N21') then
          Result.MfcFlowsSccm[0] := Val
        else if SameText(ParamName, 'FlowAr1') or SameText(ParamName, 'MFC_2') or
                SameText(ParamName, 'MFC_Ar1') then
          Result.MfcFlowsSccm[1] := Val
        else if SameText(ParamName, 'FlowAr2') or SameText(ParamName, 'MFC_3') or
                SameText(ParamName, 'MFC_Ar2') then
          Result.MfcFlowsSccm[2] := Val
        else if SameText(ParamName, 'FlowN22') or SameText(ParamName, 'MFC_4') or
                SameText(ParamName, 'MFC_N22') then
          Result.MfcFlowsSccm[3] := Val
        else if StartsText('Current', ParamName) then
        begin
          if (not HasExplicitUnit) and SameText(ParamUnit, 'A') then
            Val := Val * 1000.0;
          if (Val > 0.0) and (Result.CurrentSetMa <= 0.0) then
            Result.CurrentSetMa := Val;
        end
        else if SameText(ParamName, 'BiasV') or SameText(ParamName, 'BiasVoltage') then
          Result.BiasV := Val
        else if SameText(ParamName, 'BiasFreq') then
        begin
          if (not HasExplicitUnit) and SameText(ParamUnit, 'Hz') then
            Val := Val * 0.001;
          Result.BiasFreqKHz := Val;
        end
        else if SameText(ParamName, 'BiasDuty') then
          Result.BiasDutyPct := Val
        else if (StartsText('Time', ParamName) or SameText(ParamName, 'DepositionTime') or
                 SameText(ParamName, 'DepTime')) and
                (not SameText(ParamName, 'TimeAdh')) and
                (not ContainsText(ParamName, 'Clean')) then
        begin
          if not HasExplicitUnit then
          begin
            if SameText(ParamUnit, 'min') then
              Val := Val * 60.0
            else if SameText(ParamUnit, 'ms') then
              Val := Val * 0.001;
          end;
          if (Val > 0.0) and (Result.DepositionTimeSec <= 0.0) then
            Result.DepositionTimeSec := Val;
        end;
      end;
    end;
    Result.Vars := VarList.ToArray;

    MaxLoop := 1;
    ScriptText := GetJsonStringCI(RecipeObj, 'script', '');
    if Trim(ScriptText) <> '' then
    begin
      ScriptLines := SplitLinesRaw(ScriptText);
      ScriptDepSum := 0.0;
      HasScriptDep := False;
      SeenNonIonDeposit := False;
      LoopMult := 1.0;

      for I := 0 to High(ScriptLines) do
      begin
        RawVal := Trim(ScriptLines[I]);
        if (RawVal = '') or RawVal.StartsWith('#') then
          Continue;
        Tokens := TokenizeCommandLine(RawVal);
        if Length(Tokens) = 0 then
          Continue;

        if SameText(Tokens[0], 'loop') and (Length(Tokens) >= 2) then
        begin
          if ResolveTokenFloat(Result, Tokens[1], Val) and (Val >= 1.0) then
          begin
            LoopMult := Val;
            MaxLoop := Max(MaxLoop, Round(Val));
          end;
        end
        else if SameText(Tokens[0], 'endloop') then
          LoopMult := 1.0
        else if (not SeenNonIonDeposit) and SameText(Tokens[0], 'delay') and
                (Length(Tokens) >= 2) then
        begin
          if ResolveTokenFloat(Result, Tokens[1], Val) and (Val > 0.0) then
            Result.WarmUpTimeSec := Val;
        end
        else if (not SeenNonIonDeposit) and SameText(Tokens[0], 'pwait') then
        begin
          if (Length(Tokens) >= 4) and ResolveTokenFloat(Result, Tokens[2], Val) and
             (Val > 0.0) then
            Result.PressureMTorr := Val
          else if (Length(Tokens) = 3) and ResolveTokenFloat(Result, Tokens[1], Val) and
                  (Val > 0.0) then
            Result.PressureMTorr := Val;
        end
        else if (not SeenNonIonDeposit) and SameText(Tokens[0], 'set') and
                (Length(Tokens) >= 4) and SameText(Tokens[2], 'Current') then
        begin
          if ResolveTokenFloat(Result, Tokens[3], Val) and (Val > 0.0) then
            Result.CurrentSetMa := Val;
        end
        else if SameText(Tokens[0], 'mfc') and (Length(Tokens) >= 3) then
        begin
          if ResolveTokenFloat(Result, Tokens[2], Val) and (Val >= 0.0) and
             ((not SeenNonIonDeposit) or (Val > 0.0)) then
          begin
            ChanName := UpperCase(Trim(Tokens[1]));
            if ChanName = 'N21' then
              Result.MfcFlowsSccm[0] := Val
            else if ChanName = 'AR1' then
              Result.MfcFlowsSccm[1] := Val
            else if ChanName = 'AR2' then
              Result.MfcFlowsSccm[2] := Val
            else if ChanName = 'N22' then
              Result.MfcFlowsSccm[3] := Val;
          end;
        end
        else if SameText(Tokens[0], 'deposit') and (Length(Tokens) >= 3) then
        begin
          if (not SameText(Tokens[1], 'Ion')) and
             ResolveTokenFloat(Result, Tokens[2], Val) and (Val > 0.0) then
          begin
            SeenNonIonDeposit := True;
            AddOrAccumulateMaterialTime(PerPeriodList, Tokens[1], Val);
            AddOrAccumulateMaterialTime(TotalList, Tokens[1], Val * LoopMult);
            ScriptDepSum := ScriptDepSum + Val * LoopMult;
            HasScriptDep := True;
          end;
        end;
      end;

      if HasScriptDep and (ScriptDepSum > 0.0) then
        Result.DepositionTimeSec := ScriptDepSum;
    end;

    Result.LoopCount := MaxLoop;
    Result.MaterialDepositPerPeriodSec := PerPeriodList.ToArray;
    Result.MaterialDepositTotalSec := TotalList.ToArray;

    if (Result.StageHeightMm <= 0.0) and (Length(Result.MaterialDepositTotalSec) = 1) then
    begin
      SourcesArr := GetJsonArrayCI(RootObj, 'sources');
      if SourcesArr <> nil then
        for K := 0 to SourcesArr.Count - 1 do
        begin
          if not (SourcesArr.Items[K] is TJSONObject) then
            Continue;
          SrcObj := SourcesArr.Items[K] as TJSONObject;
          if DepoJsonMaterialMatches(GetJsonStringCI(SrcObj, 'material', ''),
             Result.MaterialDepositTotalSec[0].Key) then
          begin
            DistMm := GetJsonDoubleCI(SrcObj, 'targetToSubstrateDistanceMm', 0.0);
            if DistMm > 0.0 then
            begin
              Result.StageHeightMm := DistMm;
              Break;
            end;
          end;
        end;
    end;
  finally
    TotalList.Free;
    PerPeriodList.Free;
    VarList.Free;
    RootVal.Free;
  end;
end;

function LoadAdsDepoJsonTelemetry(const AFilePath: string;
  AGasMfc1: TAdsGasChannelRole; AGasMfc4: TAdsGasChannelRole;
  AWarmUpTrimSec: Double; const APreferredChannel: string): TAdsTelemetryLog;
var
  Text, KindStr, DataFile, SiblingPath, DirPath, SelectedTag: string;
  PrefixedFiles: TArray<string>;
  RootVal: TJSONValue;
  RootObj, OutcomeObj, WindowObj, MeansObj: TJSONObject;
  Pair: TJSONPair;
  Rec: TAdsRecipeData;
  Notes: TList<string>;
  DurSec, PMTorr, TSubC, MfcN21, MfcAr1, MfcAr2, MfcN22, FlowAr, FlowO2, FlowN2: Double;
  DcAV, DcAI, G3fBV, G3fBI, G3fCV, G3fCI, SelV, SelI, DutyFrac: Double;
  Role1, Role4: TAdsGasChannelRole;
  DcAMask, G3fBMask, G3fCMask, Undiluted: Boolean;
begin
  Text := BytesToTextSafe(ReadAllBytesSafe(AFilePath));
  if Trim(Text) = '' then
    raise EPvdFormatError.CreateFmt('Empty .depo.json file: %s', [AFilePath]);

  RootVal := TJSONObject.ParseJSONValue(Text);
  if (RootVal = nil) or (not (RootVal is TJSONObject)) then
  begin
    RootVal.Free;
    raise EPvdFormatError.CreateFmt('Invalid JSON object in .depo.json file: %s', [AFilePath]);
  end;

  try
    RootObj := RootVal as TJSONObject;
    KindStr := GetJsonStringCI(RootObj, 'kind', '');
    if (KindStr <> '') and (not SameText(KindStr, 'deposition-snapshot')) then
      raise EPvdFormatError.CreateFmt('Unexpected .depo.json kind "%s": %s', [KindStr, AFilePath]);

    OutcomeObj := GetJsonObjectCI(RootObj, 'outcome');
    if OutcomeObj <> nil then
    begin
      DataFile := Trim(GetJsonStringCI(OutcomeObj, 'dataFile', ''));
      if DataFile <> '' then
      begin
        DirPath := TPath.GetDirectoryName(AFilePath);
        SiblingPath := TPath.Combine(DirPath, DataFile);
        if (not FileExists(WinLongPath(SiblingPath))) and TDirectory.Exists(WinLongPath(DirPath)) then
        begin
          PrefixedFiles := TDirectory.GetFiles(WinLongPath(DirPath), '[*]' + DataFile);
          if Length(PrefixedFiles) > 0 then
            SiblingPath := PrefixedFiles[0];
        end;
        if FileExists(WinLongPath(SiblingPath)) then
        begin
          Result := LoadAdsTelemetryFile(SiblingPath, AGasMfc1, AGasMfc4,
            AWarmUpTrimSec, APreferredChannel);
          SetLength(Result.HygieneNotes, Length(Result.HygieneNotes) + 1);
          Result.HygieneNotes[High(Result.HygieneNotes)] := 'depo_json_loaded_sibling_tsv';
          Exit;
        end;
      end;
    end;

    Rec := Default(TAdsRecipeData);
    if GetJsonObjectCI(RootObj, 'recipe') <> nil then
      Rec := LoadAdsDepoJsonRecipe(AFilePath);

    Result := Default(TAdsTelemetryLog);
    Result.Schema := 'DEPO_JSON_2';
    Result.TotalRows := 1;
    DurSec := 0.0;
    if OutcomeObj <> nil then
    begin
      WindowObj := GetJsonObjectCI(OutcomeObj, 'window');
      if WindowObj <> nil then
        DurSec := GetJsonDoubleCI(WindowObj, 'durationSec', 0.0);
    end;
    if DurSec <= 0.0 then
      DurSec := Rec.DepositionTimeSec;
    if DurSec <= 0.0 then
      DurSec := 1.0;
    Result.DurationSec := DurSec;
    Result.SampleRateHz := 1.0 / DurSec;

    MeansObj := nil;
    if OutcomeObj <> nil then
      MeansObj := GetJsonObjectCI(OutcomeObj, 'means');

    PMTorr := 0.0;
    TSubC := 25.0;
    MfcN21 := 0.0;
    MfcAr1 := 0.0;
    MfcAr2 := 0.0;
    MfcN22 := 0.0;
    FlowO2 := 0.0;
    FlowN2 := 0.0;
    DcAV := 0.0;
    DcAI := 0.0;
    G3fBV := 0.0;
    G3fBI := 0.0;
    G3fCV := 0.0;
    G3fCI := 0.0;

    if MeansObj <> nil then
    begin
      PMTorr := GetJsonDoubleCI(MeansObj, 'S_G500#1', 0.0) * 1000.0;
      if PMTorr <= 0.0 then
        PMTorr := GetJsonDoubleCI(MeansObj, 'S_pm', 0.0) * 1000.0;
      TSubC := GetJsonDoubleCI(MeansObj, 'S_KCM91', GetJsonDoubleCI(MeansObj, 'S_tmp', 25.0));
      MfcN21 := Max(0.0, GetJsonDoubleCI(MeansObj, 'MFC_N21', 0.0));
      MfcAr1 := Max(0.0, GetJsonDoubleCI(MeansObj, 'MFC_Ar1', 0.0));
      MfcAr2 := Max(0.0, GetJsonDoubleCI(MeansObj, 'MFC_Ar2', 0.0));
      MfcN22 := Max(0.0, GetJsonDoubleCI(MeansObj, 'MFC_N22', 0.0));
      for Pair in MeansObj do
      begin
        if StartsText('MFC_O2', Pair.JsonString.Value) then
          FlowO2 := FlowO2 + Max(0.0, GetJsonDoubleCI(MeansObj, Pair.JsonString.Value, 0.0));
      end;
      DcAV := GetJsonDoubleCI(MeansObj, 'PSU_DC4001A_V', 0.0);
      DcAI := Max(0.0, GetJsonDoubleCI(MeansObj, 'PSU_DC4001A_I', 0.0)) * 0.001;
      G3fBV := GetJsonDoubleCI(MeansObj, 'PSU_G3F_B_V', 0.0);
      G3fBI := Max(0.0, GetJsonDoubleCI(MeansObj, 'PSU_G3F_B_I', 0.0)) * 0.001;
      G3fCV := GetJsonDoubleCI(MeansObj, 'PSU_G3F_C_V', 0.0);
      G3fCI := Max(0.0, GetJsonDoubleCI(MeansObj, 'PSU_G3F_C_I', 0.0)) * 0.001;
    end;

    if PMTorr <= 0.0 then
      PMTorr := Rec.PressureMTorr;
    FlowAr := MfcAr1 + MfcAr2;
    if (FlowAr <= 0.0) and ((Rec.MfcFlowsSccm[1] > 0.0) or (Rec.MfcFlowsSccm[2] > 0.0)) then
      FlowAr := Rec.MfcFlowsSccm[1] + Rec.MfcFlowsSccm[2];

    Role1 := AGasMfc1;
    Role4 := AGasMfc4;
    if Role1 = gcrAuto then
      Role1 := gcrN2;
    if Role4 = gcrAuto then
      Role4 := gcrN2;

    case Role1 of
      gcrAr: FlowAr := FlowAr + MfcN21;
      gcrO2: FlowO2 := FlowO2 + MfcN21;
      gcrN2: FlowN2 := FlowN2 + MfcN21;
    end;
    case Role4 of
      gcrAr: FlowAr := FlowAr + MfcN22;
      gcrO2: FlowO2 := FlowO2 + MfcN22;
      gcrN2: FlowN2 := FlowN2 + MfcN22;
    end;

    Result.ActiveMeanPressureMTorr := PMTorr;
    Result.FlowArMeanSccm := FlowAr;
    Result.FlowO2MeanSccm := FlowO2;
    Result.FlowN2MeanSccm := FlowN2;
    Result.IsO2 := FlowO2 > 0.05;
    Result.IsN2 := FlowN2 > 0.05;

    DcAMask := (DcAV >= 20.0) and (DcAI >= 0.005);
    G3fBMask := (G3fBV >= 20.0) and (G3fBI >= 0.005);
    G3fCMask := (G3fCV >= 20.0) and (G3fCI >= 0.005);

    if DcAMask then
    begin
      Result.DcA.Active := True;
      Result.DcA.ActiveDurationSec := DurSec;
      Result.DcA.MeanVoltageV := DcAV;
      Result.DcA.MedianVoltageV := DcAV;
      Result.DcA.MeanCurrentA := DcAI;
      Result.DcA.MedianCurrentA := DcAI;
      Result.DcA.MeanPowerW := DcAV * DcAI;
      Result.DcA.EnergyJ := Result.DcA.MeanPowerW * DurSec;
    end;
    if G3fBMask then
    begin
      Result.G3fB.Active := True;
      Result.G3fB.ActiveDurationSec := DurSec;
      Result.G3fB.MeanVoltageV := G3fBV;
      Result.G3fB.MedianVoltageV := G3fBV;
      Result.G3fB.MeanCurrentA := G3fBI;
      Result.G3fB.MedianCurrentA := G3fBI;
      Result.G3fB.MeanPowerW := G3fBV * G3fBI;
      Result.G3fB.EnergyJ := Result.G3fB.MeanPowerW * DurSec;
    end;
    if G3fCMask then
    begin
      Result.G3fC.Active := True;
      Result.G3fC.ActiveDurationSec := DurSec;
      Result.G3fC.MeanVoltageV := G3fCV;
      Result.G3fC.MedianVoltageV := G3fCV;
      Result.G3fC.MeanCurrentA := G3fCI;
      Result.G3fC.MedianCurrentA := G3fCI;
      Result.G3fC.MeanPowerW := G3fCV * G3fCI;
      Result.G3fC.EnergyJ := Result.G3fC.MeanPowerW * DurSec;
    end;

    Undiluted := False;
    if (Rec.DepositionTimeSec > 0.0) and (DurSec > 0.0) and
       ((Rec.WarmUpTimeSec + Rec.DepositionTimeSec) < 0.92 * DurSec) and
       (Rec.CurrentSetMa > 0.0) then
    begin
      if Result.DcA.Active and (Result.DcA.MeanCurrentA * 1000.0 < 0.92 * Rec.CurrentSetMa) then
      begin
        DutyFrac := (Result.DcA.MeanCurrentA * 1000.0) / Rec.CurrentSetMa;
        if DutyFrac >= 0.05 then
        begin
          Result.DcA.MeanVoltageV := Result.DcA.MeanVoltageV / DutyFrac;
          Result.DcA.MedianVoltageV := Result.DcA.MeanVoltageV;
          Result.DcA.MeanCurrentA := Rec.CurrentSetMa * 0.001;
          Result.DcA.MedianCurrentA := Result.DcA.MeanCurrentA;
          Result.DcA.ActiveDurationSec := Rec.DepositionTimeSec;
          Result.DcA.MeanPowerW := Result.DcA.MeanVoltageV * Result.DcA.MeanCurrentA;
          Result.DcA.EnergyJ := Result.DcA.MeanPowerW * Result.DcA.ActiveDurationSec;
          DcAV := Result.DcA.MeanVoltageV;
          DcAI := Result.DcA.MeanCurrentA;
          Undiluted := True;
        end;
      end;
      if Result.G3fB.Active and (Result.G3fB.MeanCurrentA * 1000.0 < 0.92 * Rec.CurrentSetMa) then
      begin
        DutyFrac := (Result.G3fB.MeanCurrentA * 1000.0) / Rec.CurrentSetMa;
        if DutyFrac >= 0.05 then
        begin
          Result.G3fB.MeanVoltageV := Result.G3fB.MeanVoltageV / DutyFrac;
          Result.G3fB.MedianVoltageV := Result.G3fB.MeanVoltageV;
          Result.G3fB.MeanCurrentA := Rec.CurrentSetMa * 0.001;
          Result.G3fB.MedianCurrentA := Result.G3fB.MeanCurrentA;
          Result.G3fB.ActiveDurationSec := Rec.DepositionTimeSec;
          Result.G3fB.MeanPowerW := Result.G3fB.MeanVoltageV * Result.G3fB.MeanCurrentA;
          Result.G3fB.EnergyJ := Result.G3fB.MeanPowerW * Result.G3fB.ActiveDurationSec;
          G3fBV := Result.G3fB.MeanVoltageV;
          G3fBI := Result.G3fB.MeanCurrentA;
          Undiluted := True;
        end;
      end;
      if Result.G3fC.Active and (Result.G3fC.MeanCurrentA * 1000.0 < 0.92 * Rec.CurrentSetMa) then
      begin
        DutyFrac := (Result.G3fC.MeanCurrentA * 1000.0) / Rec.CurrentSetMa;
        if DutyFrac >= 0.05 then
        begin
          Result.G3fC.MeanVoltageV := Result.G3fC.MeanVoltageV / DutyFrac;
          Result.G3fC.MedianVoltageV := Result.G3fC.MeanVoltageV;
          Result.G3fC.MeanCurrentA := Rec.CurrentSetMa * 0.001;
          Result.G3fC.MedianCurrentA := Result.G3fC.MeanCurrentA;
          Result.G3fC.ActiveDurationSec := Rec.DepositionTimeSec;
          Result.G3fC.MeanPowerW := Result.G3fC.MeanVoltageV * Result.G3fC.MeanCurrentA;
          Result.G3fC.EnergyJ := Result.G3fC.MeanPowerW * Result.G3fC.ActiveDurationSec;
          G3fCV := Result.G3fC.MeanVoltageV;
          G3fCI := Result.G3fC.MeanCurrentA;
          Undiluted := True;
        end;
      end;
      if Undiluted then
      begin
        if (Rec.PressureMTorr > 0.0) and (Result.ActiveMeanPressureMTorr < 0.95 * Rec.PressureMTorr) then
        begin
          PMTorr := Rec.PressureMTorr;
          Result.ActiveMeanPressureMTorr := PMTorr;
        end;
        if (Rec.MfcFlowsSccm[1] + Rec.MfcFlowsSccm[2]) > 0.0 then
        begin
          FlowAr := Rec.MfcFlowsSccm[1] + Rec.MfcFlowsSccm[2];
          Result.FlowArMeanSccm := FlowAr;
        end;
      end;
    end;

    SelectedTag := SelectPreferredChannelTag(APreferredChannel,
      Result.DcA, Result.G3fB, Result.G3fC);
    if SelectedTag = 'dc_a' then
    begin
      SelV := DcAV;
      SelI := DcAI;
    end
    else if SelectedTag = 'g3f_b' then
    begin
      SelV := G3fBV;
      SelI := G3fBI;
    end
    else
    begin
      SelV := G3fCV;
      SelI := G3fCI;
    end;

    SetLength(Result.Samples, 1);
    Result.Samples[0].TimeSec := 0.0;
    Result.Samples[0].PressureMTorr := PMTorr;
    Result.Samples[0].SubstrateTempC := TSubC;
    Result.Samples[0].FlowArSccm := FlowAr;
    Result.Samples[0].FlowO2Sccm := FlowO2;
    Result.Samples[0].FlowN2Sccm := FlowN2;
    Result.Samples[0].VoltageV := SelV;
    Result.Samples[0].CurrentA := SelI;

    Notes := TList<string>.Create;
    try
      Notes.Add('depo_json_snapshot_means');
      if Undiluted then
        Notes.Add('depo_json_duty_undiluted');
      if (AGasMfc1 = gcrAuto) and (MfcN21 > 0.05) then
        Notes.Add('mfc1_defaulted_n2');
      if (AGasMfc4 = gcrAuto) and (MfcN22 > 0.05) then
        Notes.Add('mfc4_defaulted_n2');
      Result.HygieneNotes := Notes.ToArray;
    finally
      Notes.Free;
    end;
  finally
    RootVal.Free;
  end;
end;

function ReadFitMetricDouble(AObj: TJSONObject; const AKey: string; ADefault: Double): Double;
var
  SubObj: TJSONObject;
begin
  SubObj := GetJsonObjectCI(AObj, AKey);
  if SubObj <> nil then
    Result := GetJsonDoubleCI(SubObj, 'value', ADefault)
  else
    Result := GetJsonDoubleCI(AObj, AKey, ADefault);
end;

function TryReadPerPeriodArray(AObj: TJSONObject; const AKey: string;
  out AValues: TArray<Double>): Boolean;
var
  SubObj: TJSONObject;
  Arr: TJSONArray;
  List: TList<Double>;
  I: Integer;
  V: Double;
begin
  AValues := nil;
  Result := False;
  SubObj := GetJsonObjectCI(AObj, AKey);
  Arr := nil;
  if SubObj <> nil then
    Arr := GetJsonArrayCI(SubObj, 'perPeriod');
  if (Arr = nil) or (Arr.Count = 0) then
    Exit;

  List := TList<Double>.Create;
  try
    for I := 0 to Arr.Count - 1 do
    begin
      if Arr.Items[I] is TJSONNumber then
      begin
        V := (Arr.Items[I] as TJSONNumber).AsDouble;
        if IsFiniteDouble(V) then
          List.Add(V);
      end
      else if (Arr.Items[I] <> nil) and TryParseInvariantDouble(Arr.Items[I].Value, V) then
        List.Add(V);
    end;
    if List.Count > 0 then
    begin
      AValues := List.ToArray;
      Result := True;
    end;
  finally
    List.Free;
  end;
end;

function TryParseProfileHTable(const AProfileStr: string; out AValues: TArray<Double>): Boolean;
var
  Trimmed: string;
  Parts: TArray<string>;
  List: TList<Double>;
  I: Integer;
  V: Double;
begin
  AValues := nil;
  Result := False;
  Trimmed := Trim(AProfileStr);
  if (Trimmed = '') or (Pos(';', Trimmed) <= 0) then
    Exit;
  Parts := Trimmed.Split([';']);
  List := TList<Double>.Create;
  try
    for I := 0 to High(Parts) do
    begin
      if Trim(Parts[I]) = '' then
        Continue;
      if TryParseInvariantDouble(Parts[I], V) then
        List.Add(V)
      else
        Exit(False);
    end;
    if List.Count > 0 then
    begin
      AValues := List.ToArray;
      Result := True;
    end;
  finally
    List.Free;
  end;
end;

function ExtractJsonPolyCoeffs(const AProfileStr: string): TArray<Double>;
var
  Val: TJSONValue;
  Arr: TJSONArray;
  Obj: TJSONObject;
  I: Integer;
  C: Double;
  List: TList<Double>;
begin
  Result := nil;
  if Trim(AProfileStr) = '' then
    Exit;
  Val := TJSONObject.ParseJSONValue(AProfileStr);
  if Val = nil then
    Exit;
  try
    Arr := nil;
    if Val is TJSONArray then
      Arr := Val as TJSONArray
    else if Val is TJSONObject then
    begin
      Obj := Val as TJSONObject;
      Arr := GetJsonArrayCI(Obj, 'coefficients');
    end;
    if (Arr = nil) or (Arr.Count <= 1) then
      Exit;
    List := TList<Double>.Create;
    try
      for I := 1 to Arr.Count - 1 do
      begin
        if Arr.Items[I] is TJSONNumber then
        begin
          C := (Arr.Items[I] as TJSONNumber).AsDouble;
          if IsFiniteDouble(C) then
            List.Add(C)
          else
            List.Add(0.0);
        end
        else
          List.Add(0.0);
      end;
      Result := List.ToArray;
    finally
      List.Free;
    end;
  finally
    Val.Free;
  end;
end;

function EvalPolyDeltaAtStep(const AHigherCoeffs: TArray<Double>; AStepIndexZeroBased: Integer): Double;
var
  K: Integer;
  X, PowX: Double;
begin
  Result := 0.0;
  if (Length(AHigherCoeffs) = 0) or (AStepIndexZeroBased <= 0) then
    Exit;
  X := AStepIndexZeroBased;
  PowX := X;
  for K := 0 to High(AHigherCoeffs) do
  begin
    Result := Result + AHigherCoeffs[K] * PowX;
    PowX := PowX * X;
  end;
end;

function FinalizeXrcxSummary(const AStacks: TArray<TXrcxStackWork>;
  const ASubstrateMat: string; AChiSq: Double): TXrcxSummary;
var
  AllLayers: TList<TXrcxLayerInfo>;
  BestIdx, I, J: Integer;
begin
  Result := Default(TXrcxSummary);
  Result.ParseFormat := 'v3_json';
  Result.PrimaryStackIndex := -1;
  Result.SubstrateMaterial := ASubstrateMat;
  Result.ChiSquared := AChiSq;

  if Length(AStacks) = 0 then
    Exit;

  BestIdx := 0;
  for I := 1 to High(AStacks) do
    if AStacks[I].Repetitions > AStacks[BestIdx].Repetitions then
      BestIdx := I;

  Result.PrimaryStackIndex := BestIdx;
  Result.BilayersN := Max(1, AStacks[BestIdx].Repetitions);
  Result.PeriodP1Angstrom := AStacks[BestIdx].PeriodP1;
  Result.PeriodPNAngstrom := AStacks[BestIdx].PeriodPN;

  AllLayers := TList<TXrcxLayerInfo>.Create;
  try
    for I := 0 to High(AStacks) do
      for J := 0 to High(AStacks[I].Layers) do
        AllLayers.Add(AStacks[I].Layers[J]);
    Result.Layers := AllLayers.ToArray;
  finally
    AllLayers.Free;
  end;
end;

function ParseXrcxJsonObject(ARoot: TJSONObject; AFallbackChiSq: Double;
  out ASummary: TXrcxSummary): Boolean;
var
  StructObj, SubObj, StackObj, LayerObj, PolyObj: TJSONObject;
  StacksArr, LayersArr, PolyArr, CoeffArr: TJSONArray;
  StacksWork: TArray<TXrcxStackWork>;
  I, J, K, P, Rep, PolyStackIdx, PolyLayerIdx, UseCount: Integer;
  ChiSq, BaseH, SumH, DeltaSum, DeltaLast, CVal: Double;
  SubMat, ParamName, ProfH: string;
  LayerInfo: TXrcxLayerInfo;
  PolyCoeffsMap: TDictionary<Int64, TArray<Double>>;
  HigherCoeffs, TableVals: TArray<Double>;
  HasTable: Boolean;
  Key64: Int64;
begin
  ASummary := Default(TXrcxSummary);
  if ARoot = nil then
    Exit(False);

  ChiSq := GetJsonDoubleCI(ARoot, 'chiSquared',
    GetJsonDoubleCI(ARoot, 'chiSquaredRecalc',
      GetJsonDoubleCI(ARoot, 'chiSquaredPlain', AFallbackChiSq)));

  StructObj := GetJsonObjectCI(ARoot, 'structure');
  if StructObj <> nil then
  begin
    StacksArr := GetJsonArrayCI(StructObj, 'stacks');
    SubObj := GetJsonObjectCI(StructObj, 'substrate');
    if SubObj = nil then
      SubObj := GetJsonObjectCI(StructObj, 'substarte');
    if SubObj = nil then
      SubObj := GetJsonObjectCI(StructObj, 'subs');
  end
  else
  begin
    StacksArr := GetJsonArrayCI(ARoot, 'Stacks');
    SubObj := GetJsonObjectCI(ARoot, 'Subs');
    if SubObj = nil then
      SubObj := GetJsonObjectCI(ARoot, 'Substrate');
    if SubObj = nil then
      SubObj := GetJsonObjectCI(ARoot, 'Substarte');
  end;

  if (StacksArr = nil) or (StacksArr.Count = 0) then
    Exit(False);

  SubMat := '';
  if SubObj <> nil then
    SubMat := GetJsonStringCI(SubObj, 'material', GetJsonStringCI(SubObj, 'M', ''));

  PolyCoeffsMap := TDictionary<Int64, TArray<Double>>.Create;
  try
    PolyArr := GetJsonArrayCI(ARoot, 'polynomials');
    if PolyArr <> nil then
    begin
      for I := 0 to PolyArr.Count - 1 do
      begin
        if not (PolyArr.Items[I] is TJSONObject) then
          Continue;
        PolyObj := PolyArr.Items[I] as TJSONObject;
        ParamName := GetJsonStringCI(PolyObj, 'parameter', '');
        if not SameText(ParamName, 'thickness') then
          Continue;
        PolyStackIdx := GetJsonIntCI(PolyObj, 'stack', -1);
        PolyLayerIdx := GetJsonIntCI(PolyObj, 'layer', -1);
        if (PolyStackIdx < 0) or (PolyStackIdx >= StacksArr.Count) or (PolyLayerIdx < 0) then
          Continue;
        if not (StacksArr.Items[PolyStackIdx] is TJSONObject) then
          Continue;
        Rep := Max(1, GetJsonIntCI(StacksArr.Items[PolyStackIdx] as TJSONObject, 'repetitions',
          GetJsonIntCI(StacksArr.Items[PolyStackIdx] as TJSONObject, 'N', 1)));
        if Rep <= 1 then
          Continue;
        CoeffArr := GetJsonArrayCI(PolyObj, 'coefficients');
        if (CoeffArr = nil) or (CoeffArr.Count <= 1) then
          Continue;
        SetLength(HigherCoeffs, CoeffArr.Count - 1);
        for K := 1 to CoeffArr.Count - 1 do
        begin
          CVal := 0.0;
          if CoeffArr.Items[K] is TJSONNumber then
          begin
            CVal := (CoeffArr.Items[K] as TJSONNumber).AsDouble;
            if not IsFiniteDouble(CVal) then
              CVal := 0.0;
          end;
          HigherCoeffs[K - 1] := CVal;
        end;
        Key64 := (Int64(PolyStackIdx) shl 32) or Int64(UInt32(PolyLayerIdx));
        PolyCoeffsMap.AddOrSetValue(Key64, HigherCoeffs);
      end;
    end;

    SetLength(StacksWork, StacksArr.Count);
    for I := 0 to StacksArr.Count - 1 do
    begin
      StacksWork[I] := Default(TXrcxStackWork);
      if not (StacksArr.Items[I] is TJSONObject) then
        Continue;
      StackObj := StacksArr.Items[I] as TJSONObject;
      StacksWork[I].Title := GetJsonStringCI(StackObj, 'name', GetJsonStringCI(StackObj, 'T', ''));
      StacksWork[I].Repetitions := Max(1, GetJsonIntCI(StackObj, 'repetitions',
        GetJsonIntCI(StackObj, 'N', 1)));
      Rep := StacksWork[I].Repetitions;
      LayersArr := GetJsonArrayCI(StackObj, 'layers');
      if LayersArr = nil then
        Continue;

      SetLength(StacksWork[I].Layers, LayersArr.Count);
      for J := 0 to LayersArr.Count - 1 do
      begin
        if not (LayersArr.Items[J] is TJSONObject) then
          Continue;
        LayerObj := LayersArr.Items[J] as TJSONObject;
        LayerInfo := Default(TXrcxLayerInfo);
        LayerInfo.StackIndex := I;
        LayerInfo.StackTitle := StacksWork[I].Title;
        LayerInfo.StackRepetitions := Rep;
        LayerInfo.Material := GetJsonStringCI(LayerObj, 'material', GetJsonStringCI(LayerObj, 'M', ''));
        LayerInfo.RoughnessAngstrom := ReadFitMetricDouble(LayerObj, 'roughness',
          GetJsonDoubleCI(LayerObj, 's', 0.0));
        LayerInfo.DensityGcm3 := ReadFitMetricDouble(LayerObj, 'density',
          GetJsonDoubleCI(LayerObj, 'r', 0.0));

        ProfH := GetJsonStringCI(LayerObj, 'ProfileH', '');
        HasTable := TryReadPerPeriodArray(LayerObj, 'thickness', TableVals);
        if not HasTable then
          HasTable := TryParseProfileHTable(ProfH, TableVals) and (Length(TableVals) >= Rep);

        if HasTable and (Length(TableVals) > 0) then
        begin
          UseCount := Min(Rep, Length(TableVals));
          SumH := 0.0;
          for P := 0 to UseCount - 1 do
            SumH := SumH + TableVals[P];
          LayerInfo.ThicknessAngstrom := SumH / UseCount;
          LayerInfo.TotalMaterialThicknessAngstrom := SumH;
          StacksWork[I].PeriodP1 := StacksWork[I].PeriodP1 + TableVals[0];
          StacksWork[I].PeriodPN := StacksWork[I].PeriodPN + TableVals[UseCount - 1];
        end
        else
        begin
          BaseH := ReadFitMetricDouble(LayerObj, 'thickness',
            GetJsonDoubleCI(LayerObj, 'H', 0.0));
          Key64 := (Int64(I) shl 32) or Int64(UInt32(J));
          if not PolyCoeffsMap.TryGetValue(Key64, HigherCoeffs) then
            HigherCoeffs := ExtractJsonPolyCoeffs(ProfH);

          DeltaSum := 0.0;
          if (Rep > 1) and (Length(HigherCoeffs) > 0) then
          begin
            for P := 0 to Rep - 1 do
              DeltaSum := DeltaSum + EvalPolyDeltaAtStep(HigherCoeffs, P);
            DeltaLast := EvalPolyDeltaAtStep(HigherCoeffs, Rep - 1);
          end
          else
            DeltaLast := 0.0;

          LayerInfo.TotalMaterialThicknessAngstrom := BaseH * Rep + DeltaSum;
          LayerInfo.ThicknessAngstrom := LayerInfo.TotalMaterialThicknessAngstrom / Rep;
          StacksWork[I].PeriodP1 := StacksWork[I].PeriodP1 + BaseH;
          StacksWork[I].PeriodPN := StacksWork[I].PeriodPN + BaseH + DeltaLast;
        end;

        StacksWork[I].Layers[J] := LayerInfo;
      end;
    end;

    ASummary := FinalizeXrcxSummary(StacksWork, SubMat, ChiSq);
    Result := Length(ASummary.Layers) > 0;
  finally
    PolyCoeffsMap.Free;
  end;
end;

function TryParseParamsDscRecord(const AParamsText: string; out AChiSq: Double;
  out ARecordJson: string): Boolean;
var
  Lines: TArray<string>;
  I: Integer;
  Line, Section, FitResultRecord, LastFitRecord, FitChiStr, LastChiStr: string;
begin
  AChiSq := 0.0;
  ARecordJson := '';
  FitResultRecord := '';
  LastFitRecord := '';
  FitChiStr := '';
  LastChiStr := '';
  Section := '';

  Lines := SplitLinesRaw(AParamsText);
  for I := 0 to High(Lines) do
  begin
    Line := Trim(StripBom(Lines[I]));
    if Line = '' then
      Continue;
    if (Length(Line) >= 2) and (Line[1] = '[') and (Line[Length(Line)] = ']') then
    begin
      Section := UpperCase(Trim(Copy(Line, 2, Length(Line) - 2)));
      Continue;
    end;

    if Section = 'FITRESULT' then
    begin
      if StartsText('Record=', Line) then
        FitResultRecord := Trim(Copy(Line, 8, MaxInt))
      else if StartsText('chiSquared=', Line) then
        FitChiStr := Trim(Copy(Line, 12, MaxInt));
    end
    else if Section = 'LASTFIT' then
    begin
      if StartsText('Record=', Line) then
        LastFitRecord := Trim(Copy(Line, 8, MaxInt))
      else if StartsText('chiSquared=', Line) then
        LastChiStr := Trim(Copy(Line, 12, MaxInt));
    end;
  end;

  if FitResultRecord <> '' then
  begin
    ARecordJson := FitResultRecord;
    TryParseInvariantDouble(FitChiStr, AChiSq);
    Exit(True);
  end;
  if LastFitRecord <> '' then
  begin
    ARecordJson := LastFitRecord;
    TryParseInvariantDouble(LastChiStr, AChiSq);
    Exit(True);
  end;
  if not TryParseInvariantDouble(FitChiStr, AChiSq) then
    TryParseInvariantDouble(LastChiStr, AChiSq);
  Result := False;
end;

function LoadXrcxThicknessSummary(const AFilePath: string): TXrcxSummary;
var
  RawBytes, EntryBytes, Needle16, Needle8: TBytes;
  Text, RecordJson, BalancedJson, EntryName: string;
  JsonVal: TJSONValue;
  Zip: TZipFile;
  I, ParamsIdx, ProjectIdx, NeedleIdx: Integer;
  HasModelBin: Boolean;
  ChiSq: Double;
  LongPath: string;
begin
  LongPath := WinLongPath(AFilePath);
  if not FileExists(LongPath) then
    raise EFileNotFoundException.CreateFmt('XRCX file not found: %s', [AFilePath]);

  RawBytes := ReadAllBytesSafe(AFilePath);
  if (Length(RawBytes) < 4) or (RawBytes[0] <> Ord('P')) or (RawBytes[1] <> Ord('K')) then
  begin
    Text := Trim(BytesToTextSafe(RawBytes));
    if Text.StartsWith('{') then
    begin
      JsonVal := TJSONObject.ParseJSONValue(Text);
      try
        if (JsonVal <> nil) and (JsonVal is TJSONObject) and
           ParseXrcxJsonObject(JsonVal as TJSONObject, 0.0, Result) then
          Exit;
      finally
        JsonVal.Free;
      end;
    end;
    raise EPvdFormatError.CreateFmt('Invalid standalone JSON .xrcx file: %s', [AFilePath]);
  end;

  Zip := TZipFile.Create;
  try
    Zip.Open(LongPath, zmRead);
    ParamsIdx := -1;
    ProjectIdx := -1;
    HasModelBin := False;

    for I := 0 to Zip.FileCount - 1 do
    begin
      EntryName := Zip.FileName[I];
      if SameText(EntryName, 'params.dsc') then
        ParamsIdx := I
      else if SameText(EntryName, 'project.dsc') then
        ProjectIdx := I
      else if StartsText('model_', ExtractFileName(EntryName)) and EndsText('.bin', EntryName) then
        HasModelBin := True;
    end;

    ChiSq := 0.0;
    if ParamsIdx >= 0 then
    begin
      Zip.Read(ParamsIdx, EntryBytes);
      Text := BytesToTextSafe(EntryBytes);
      if TryParseParamsDscRecord(Text, ChiSq, RecordJson) then
      begin
        BalancedJson := ExtractBalancedJsonObject(RecordJson);
        if BalancedJson <> '' then
        begin
          JsonVal := TJSONObject.ParseJSONValue(BalancedJson);
          try
            if (JsonVal <> nil) and (JsonVal is TJSONObject) and
               ParseXrcxJsonObject(JsonVal as TJSONObject, ChiSq, Result) then
              Exit;
          finally
            JsonVal.Free;
          end;
        end;
      end;
    end;

    if ProjectIdx >= 0 then
    begin
      Zip.Read(ProjectIdx, EntryBytes);
      Needle16 := TEncoding.Unicode.GetBytes('{"Stacks":[');
      NeedleIdx := FindByteSequence(EntryBytes, Needle16);
      if NeedleIdx < 0 then
      begin
        Needle16 := TEncoding.Unicode.GetBytes('{"Stacks":');
        NeedleIdx := FindByteSequence(EntryBytes, Needle16);
      end;
      if NeedleIdx >= 0 then
      begin
        Text := TEncoding.Unicode.GetString(EntryBytes, NeedleIdx, Length(EntryBytes) - NeedleIdx);
        BalancedJson := ExtractBalancedJsonObject(Text);
      end
      else
      begin
        Needle8 := TEncoding.UTF8.GetBytes('{"Stacks":[');
        NeedleIdx := FindByteSequence(EntryBytes, Needle8);
        if NeedleIdx < 0 then
        begin
          Needle8 := TEncoding.UTF8.GetBytes('{"Stacks":');
          NeedleIdx := FindByteSequence(EntryBytes, Needle8);
        end;
        if NeedleIdx >= 0 then
        begin
          Text := TEncoding.UTF8.GetString(EntryBytes, NeedleIdx, Length(EntryBytes) - NeedleIdx);
          BalancedJson := ExtractBalancedJsonObject(Text);
        end
        else
          BalancedJson := '';
      end;

      if BalancedJson <> '' then
      begin
        JsonVal := TJSONObject.ParseJSONValue(BalancedJson);
        try
          if (JsonVal <> nil) and (JsonVal is TJSONObject) and
             ParseXrcxJsonObject(JsonVal as TJSONObject, ChiSq, Result) then
            Exit;
        finally
          JsonVal.Free;
        end;
      end;
    end;

    if HasModelBin then
      raise EPvdFormatError.CreateFmt(
        'unsupported_xrcx_v2_bin: %s contains legacy binary model_*.bin without v3 JSON',
        [AFilePath]);

    raise EPvdFormatError.CreateFmt('unsupported_xrcx_format: no v3 JSON stacks found in %s',
      [AFilePath]);
  finally
    Zip.Free;
  end;
end;

function SelectXrcxLayerThicknessAngstrom(const ASummary: TXrcxSummary;
  const AMaterial: string; AUsePerPeriod: Boolean): Double;
var
  I, MatchedStackIdx: Integer;
  TargetMat: string;
  PeriodicSum, FallbackSum: Double;
  HasPeriodicMatch: Boolean;
begin
  TargetMat := Trim(AMaterial);
  if TargetMat = '' then
    Exit(0.0);

  PeriodicSum := 0.0;
  FallbackSum := 0.0;
  HasPeriodicMatch := False;
  MatchedStackIdx := ASummary.PrimaryStackIndex;

  for I := 0 to High(ASummary.Layers) do
  begin
    if not SameText(Trim(ASummary.Layers[I].Material), TargetMat) then
      Continue;

    if AUsePerPeriod then
    begin
      if (ASummary.BilayersN > 1) and (ASummary.Layers[I].StackRepetitions = ASummary.BilayersN) then
      begin
        if (MatchedStackIdx < 0) then
          MatchedStackIdx := ASummary.Layers[I].StackIndex;
        if ASummary.Layers[I].StackIndex = MatchedStackIdx then
        begin
          PeriodicSum := PeriodicSum + ASummary.Layers[I].ThicknessAngstrom;
          HasPeriodicMatch := True;
        end;
      end
      else
        FallbackSum := FallbackSum + ASummary.Layers[I].ThicknessAngstrom;
    end
    else
      FallbackSum := FallbackSum + ASummary.Layers[I].TotalMaterialThicknessAngstrom;
  end;

  if AUsePerPeriod and HasPeriodicMatch then
    Result := PeriodicSum
  else
    Result := FallbackSum;
end;

end.
