unit Test.AdsTelemetry;

interface

uses
  System.SysUtils, System.Classes, System.IOUtils, System.Math, System.StrUtils, System.Zip,
  DUnitX.TestFramework,
  PVDCalc.Types,
  PVDCalc.ProjectIO,
  PVDCalc.AdsTelemetry;

type
  [TestFixture]
  TAdsTelemetryTests = class
  private
    function ContainsNote(const ANotes: TArray<string>; const ANeedle: string): Boolean;
    function BuildL336Row(const AHms: string; ABaratronMTorr, ATSubC, AMfc1, AMfc2,
      AMfc3, AMfc4, ADcACol24, ADcACol25: Double): string;
    function BuildL2526Row(const AHms: string; ABaratronMTorr, ATSubC,
      ADcACol18, ADcACol19: Double): string;
  public
    [Test]
    procedure TestL336SwappedDc4001AAnd800VClampAndIdleFloor;
    [Test]
    procedure TestTsvDscRcpxAndProfilmAsciiUnits;
    [Test]
    procedure TestRejectBinaryFibpsAndLegacyV2BinXrcx;
    [Test]
    procedure TestLiveLabAdsLog3051AndXrcx260201B;
    [Test]
    procedure TestP0TelemetryFilterUnitsAndHmsRollover;
    [Test]
    procedure TestXrcxPerPeriodRecipeLoopsUnitsHampelFlatAndAnchoredGasRoles;
    [Test]
    procedure TestDepoJsonSnapshotRecipeAndTelemetryImport;
  end;

implementation

function TAdsTelemetryTests.ContainsNote(const ANotes: TArray<string>;
  const ANeedle: string): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to High(ANotes) do
    if Pos(LowerCase(ANeedle), LowerCase(ANotes[I])) > 0 then
      Exit(True);
end;

function TAdsTelemetryTests.BuildL336Row(const AHms: string; ABaratronMTorr,
  ATSubC, AMfc1, AMfc2, AMfc3, AMfc4, ADcACol24, ADcACol25: Double): string;
var
  Cols: TArray<string>;
  I: Integer;
  FS: TFormatSettings;
begin
  FS := TFormatSettings.Invariant;
  SetLength(Cols, 36);
  for I := 0 to 35 do
    Cols[I] := '0';
  Cols[0] := AHms;
  Cols[1] := '1.0E-06';
  Cols[2] := FloatToStr(ABaratronMTorr, FS);
  Cols[3] := '50.0';
  Cols[4] := '28.0';
  Cols[5] := FloatToStr(ATSubC, FS);
  Cols[16] := FloatToStr(AMfc1, FS);
  Cols[17] := FloatToStr(AMfc2, FS);
  Cols[18] := FloatToStr(AMfc3, FS);
  Cols[19] := FloatToStr(AMfc4, FS);
  Cols[24] := FloatToStr(ADcACol24, FS);
  Cols[25] := FloatToStr(ADcACol25, FS);
  Result := string.Join(#9, Cols);
end;

function TAdsTelemetryTests.BuildL2526Row(const AHms: string; ABaratronMTorr,
  ATSubC, ADcACol18, ADcACol19: Double): string;
var
  Cols: TArray<string>;
  I: Integer;
  FS: TFormatSettings;
begin
  FS := TFormatSettings.Invariant;
  SetLength(Cols, 26);
  for I := 0 to 25 do
    Cols[I] := '0';
  Cols[0] := AHms;
  Cols[1] := FloatToStr(ABaratronMTorr, FS);
  Cols[2] := '26.0';
  Cols[3] := FloatToStr(ATSubC, FS);
  Cols[18] := FloatToStr(ADcACol18, FS);
  Cols[19] := FloatToStr(ADcACol19, FS);
  Result := string.Join(#9, Cols);
end;

procedure TAdsTelemetryTests.TestL336SwappedDc4001AAnd800VClampAndIdleFloor;
var
  TempDir, LogPath, L25Path: string;
  HeaderCols, UnitCols: TArray<string>;
  Lines: TStringList;
  I: Integer;
  LogO2, LogN2, LogL25: TAdsTelemetryLog;
  Utf8NoBom: TUTF8Encoding;
begin
  TempDir := TPath.Combine(TPath.GetTempPath, 'PVDCalcAdsL336_' + TGuid.NewGuid.ToString);
  TDirectory.CreateDirectory(TempDir);
  Utf8NoBom := TUTF8Encoding.Create(False);
  try
    LogPath := TPath.Combine(TempDir, 'synthetic_l336.log');
    SetLength(HeaderCols, 36);
    SetLength(UnitCols, 36);
    for I := 0 to 35 do
    begin
      HeaderCols[I] := Format('Col%d', [I]);
      UnitCols[I] := '';
    end;
    HeaderCols[0] := 'Time';
    HeaderCols[1] := 'System';
    HeaderCols[2] := 'Baratron';
    HeaderCols[4] := 'System';
    HeaderCols[5] := 'Substrate';
    HeaderCols[16] := 'MFC 1';
    HeaderCols[17] := 'MFC 2';
    HeaderCols[18] := 'MFC 3';
    HeaderCols[19] := 'MFC 4';
    HeaderCols[24] := 'Current (DC 4001 A)';
    HeaderCols[25] := 'Voltage (DC 4001 A)';
    HeaderCols[26] := 'Current (Pulse G3F B)';
    HeaderCols[27] := 'Voltage (Pulse G3F B)';
    HeaderCols[29] := 'Current (Pulse G3F C)';
    HeaderCols[30] := 'Voltage (Pulse G3F C)';
    UnitCols[0] := 'sec';
    UnitCols[2] := 'mTorr';
    UnitCols[16] := 'sccm';
    UnitCols[17] := 'sccm';
    UnitCols[24] := 'mA';
    UnitCols[25] := 'V';

    Lines := TStringList.Create;
    try
      Lines.Add(string.Join(#9, HeaderCols));
      Lines.Add(string.Join(#9, UnitCols));
      Lines.Add(BuildL336Row('23:59:55', 0.05, 23.0, 0.0, 0.0, 0.0, 0.0, -0.12, 50.00));
      Lines.Add(BuildL336Row('23:59:56', 0.05, 23.0, 0.0, 0.0, 0.0, 0.0, -0.12, 50.00));
      Lines.Add(BuildL336Row('23:59:57', 2.00, 24.0, 10.0, 30.0, 0.0, 0.0, 384.6, 639.2));
      Lines.Add(BuildL336Row('23:59:58', 2.00, 24.2, 10.0, 30.0, 0.0, 0.0, 384.6, 639.2));
      Lines.Add(BuildL336Row('23:59:59', 2.00, 24.4, 10.0, 30.0, 0.0, 0.0, 2500.0, 639.2));
      Lines.Add(BuildL336Row('00:00:00', 2.00, 24.6, 10.0, 30.0, 0.0, 0.0, 384.6, 639.2));
      Lines.Add(BuildL336Row('00:00:01', 2.00, 25.0, 10.0, 30.0, 0.0, 0.0, 801.5, 505.0));
      Lines.Add(BuildL336Row('00:00:02', 2.00, 25.2, 10.0, 30.0, 0.0, 0.0, 801.5, 505.0));
      Lines.Add(BuildL336Row('00:00:03', 2.00, 25.4, 10.0, 30.0, 0.0, 0.0, 801.5, 505.0));
      Lines.Add(BuildL336Row('00:00:04', 0.04, 25.0, 0.0, 0.0, 0.0, 0.0, -0.12, 50.00));
      TFile.WriteAllText(LogPath, Lines.Text, Utf8NoBom);
    finally
      Lines.Free;
    end;

    LogO2 := LoadAdsTelemetryFile(LogPath, gcrO2, gcrNone, 0.0, 'auto');
    Assert.AreEqual('L3_36', LogO2.Schema);
    Assert.IsTrue(ContainsNote(LogO2.HygieneNotes, 'legacy_log_dc4001a_header_swapped'),
      'Expected legacy_log_dc4001a_header_swapped hygiene note');
    Assert.AreEqual<Integer>(10, LogO2.TotalRows);
    Assert.AreEqual(9.0, LogO2.DurationSec, 0.5);
    Assert.IsTrue(LogO2.DcA.Active);
    Assert.IsTrue(LogO2.DcA.ActiveDurationSec < LogO2.DurationSec - 1.5,
      'Idle rows must be excluded from active duration');
    Assert.IsTrue(LogO2.DcA.MetallicJumpDetected, 'Expected MetallicJumpDetected = True');
    Assert.IsTrue(LogO2.DcA.PoisonedDurationSec > 0.0);
    Assert.IsTrue(LogO2.DcA.MetallicDurationSec > 0.0);
    Assert.IsTrue((LogO2.DcA.MeanCurrentA >= 0.50) and (LogO2.DcA.MeanCurrentA <= 0.65),
      Format('Expected MeanCurrentA in [0.50, 0.65], got %.4f', [LogO2.DcA.MeanCurrentA]));

    for I := 0 to High(LogO2.Samples) do
      Assert.IsTrue(LogO2.Samples[I].VoltageV <= 1200.0,
        Format('Unphysical 2500 V spike was not clamped at sample %d: %.2f', [I, LogO2.Samples[I].VoltageV]));

    Assert.AreEqual(801.5, LogO2.Samples[6].VoltageV, 1.0e-6, '801.5 V must not be clipped at 800 V');
    Assert.IsTrue(LogO2.Samples[4].VoltageV < 500.0,
      '2500 V spike between 384.6 V samples must be replaced with neighbor median');
    Assert.IsTrue(LogO2.IsO2);
    Assert.IsFalse(LogO2.IsN2);
    Assert.AreEqual(10.0, LogO2.FlowO2MeanSccm, 0.2);
    Assert.AreEqual(30.0, LogO2.FlowArMeanSccm, 0.2);
    Assert.AreEqual(2.0, LogO2.ActiveMeanPressureMTorr, 0.1);

    LogN2 := LoadAdsTelemetryFile(LogPath, gcrN2, gcrNone, 0.0, 'auto');
    Assert.IsTrue(LogN2.IsN2);
    Assert.IsFalse(LogN2.IsO2);
    Assert.AreEqual(10.0, LogN2.FlowN2MeanSccm, 0.2);

    L25Path := TPath.Combine(TempDir, 'synthetic_l25_26.log');
    SetLength(HeaderCols, 26);
    SetLength(UnitCols, 26);
    for I := 0 to 25 do
    begin
      HeaderCols[I] := Format('C%d', [I]);
      UnitCols[I] := '';
    end;
    HeaderCols[0] := 'System';
    HeaderCols[1] := 'Baratron';
    HeaderCols[18] := 'Current (DC 4001 A)';
    HeaderCols[19] := 'Voltage (DC 4001 A)';

    Lines := TStringList.Create;
    try
      Lines.Add(string.Join(#9, HeaderCols));
      Lines.Add(string.Join(#9, UnitCols));
      Lines.Add(BuildL2526Row('10:00:00', 0.1, 25.0, -0.10, 50.0));
      Lines.Add(BuildL2526Row('10:00:01', 2.5, 25.5, 620.0, 400.0));
      Lines.Add(BuildL2526Row('10:00:02', 2.5, 26.0, 622.0, 402.0));
      TFile.WriteAllText(L25Path, Lines.Text, Utf8NoBom);
    finally
      Lines.Free;
    end;

    LogL25 := LoadAdsTelemetryFile(L25Path);
    Assert.AreEqual('L2_5_26', LogL25.Schema);
    Assert.IsTrue(ContainsNote(LogL25.HygieneNotes, 'legacy_log_dc4001a_header_swapped'));
    Assert.IsTrue(LogL25.DcA.Active);
    Assert.AreEqual(621.0, LogL25.DcA.MeanVoltageV, 0.5);
    Assert.AreEqual(0.401, LogL25.DcA.MeanCurrentA, 0.01);
  finally
    Utf8NoBom.Free;
    if TDirectory.Exists(TempDir) then
      TDirectory.Delete(TempDir, True);
  end;
end;

procedure TAdsTelemetryTests.TestTsvDscRcpxAndProfilmAsciiUnits;
var
  TempDir, TsvPath, DscPath, RcpxPath, ProfNmPath, ProfUmPath, HystCsvPath: string;
  Lines: TStringList;
  Utf8NoBom: TUTF8Encoding;
  TsvLog: TAdsTelemetryLog;
  DscRec, RcpxRec, AutoRec: TAdsRecipeData;
  Val: Double;
  ProfNm, ProfUm: TProfilmProfile;
  HystPts, LogHystPts: TArray<THysteresisDataPoint>;
begin
  TempDir := TPath.Combine(TPath.GetTempPath, 'PVDCalcAdsFormats_' + TGuid.NewGuid.ToString);
  TDirectory.CreateDirectory(TempDir);
  Utf8NoBom := TUTF8Encoding.Create(False);
  try
    TsvPath := TPath.Combine(TempDir, 'run_SiO2_test.tsv');
    Lines := TStringList.Create;
    try
      Lines.Add('Time'#9'Elapsed'#9'S_pm'#9'S_KCM91'#9'S_G500#1'#9'MFC_N21'#9'MFC_Ar1'#9'MFC_Ar2'#9'MFC_N22'#9'PSU_DC4001A_V'#9'PSU_DC4001A_I'#9'PSU_G3F_B_V'#9'PSU_G3F_B_I'#9'PSU_G3F_C_V'#9'PSU_G3F_C_I');
      Lines.Add('HH:mm:ss'#9's'#9'Torr'#9'C'#9'Torr'#9'sccm'#9'sccm'#9'sccm'#9'sccm'#9'V'#9'A'#9'V'#9'A'#9'V'#9'A');
      Lines.Add('10:00:00'#9'0.0'#9'1.0E-6'#9'25.0'#9'0.0001'#9'0.0'#9'0.0'#9'0.0'#9'0.0'#9'-0.12'#9'50.0'#9'0.0'#9'0.0'#9'0.0'#9'0.0');
      Lines.Add('10:00:01'#9'1.0'#9'1.0E-6'#9'25.2'#9'0.0020'#9'8.0'#9'20.0'#9'10.0'#9'0.0'#9'-0.12'#9'50.0'#9'480.0'#9'300.0'#9'0.0'#9'0.0');
      Lines.Add('10:00:02'#9'2.0'#9'1.0E-6'#9'25.4'#9'0.0020'#9'8.0'#9'20.0'#9'10.0'#9'0.0'#9'-0.12'#9'50.0'#9'482.0'#9'302.0'#9'0.0'#9'0.0');
      Lines.Add('10:00:03'#9'3.0'#9'1.0E-6'#9'25.6'#9'0.0020'#9'8.0'#9'20.0'#9'10.0'#9'0.0'#9'-0.12'#9'50.0'#9'484.0'#9'304.0'#9'0.0'#9'0.0');
      TFile.WriteAllText(TsvPath, Lines.Text, Utf8NoBom);
    finally
      Lines.Free;
    end;

    TsvLog := LoadAdsTelemetryFile(TsvPath, gcrAuto, gcrNone, 0.0, 'auto');
    Assert.AreEqual('TSV_15', TsvLog.Schema);
    Assert.IsTrue(ContainsNote(TsvLog.HygieneNotes, 'tsv_current_units_mA_mislabeled_as_A'));
    Assert.IsFalse(TsvLog.DcA.Active);
    Assert.IsTrue(TsvLog.G3fB.Active);
    Assert.AreEqual(482.0, TsvLog.G3fB.MeanVoltageV, 0.1);
    Assert.AreEqual(0.302, TsvLog.G3fB.MeanCurrentA, 0.001);
    Assert.AreEqual(2.0, TsvLog.ActiveMeanPressureMTorr, 0.05);
    Assert.AreEqual(30.0, TsvLog.FlowArMeanSccm, 0.1);
    Assert.IsTrue(TsvLog.IsO2);
    Assert.IsFalse(TsvLog.IsN2);
    Assert.AreEqual(8.0, TsvLog.FlowO2MeanSccm, 0.1);

    TsvLog := LoadAdsTelemetryFile(TsvPath, gcrN2, gcrNone, 0.0, 'G3F_B');
    Assert.IsTrue(TsvLog.IsN2);
    Assert.IsFalse(TsvLog.IsO2);
    Assert.AreEqual(8.0, TsvLog.FlowN2MeanSccm, 0.1);

    DscPath := TPath.Combine(TempDir, 'test_recipe.dsc');
    TFile.WriteAllText(DscPath,
      'var P 2.00' + sLineBreak +
      'var StageHeight 110' + sLineBreak +
      'var WarmUpTime 10' + sLineBreak +
      'var MFC_1 10' + sLineBreak +
      'var MFC_2 30' + sLineBreak +
      'var currentSi 500' + sLineBreak +
      'var timeSi 1172' + sLineBreak +
      'var BiasFreq 40' + sLineBreak +
      'var BiasDuty 60' + sLineBreak +
      'var BiasVoltageSi -150' + sLineBreak +
      'start' + sLineBreak +
      '  pressure P' + sLineBreak +
      '  wait WarmUpTime "warmup"' + sLineBreak +
      '  deposit Si timeSi Home' + sLineBreak +
      'finish' + sLineBreak, Utf8NoBom);

    DscRec := LoadAdsDscRecipe(DscPath);
    Assert.AreEqual('.dsc', DscRec.Format);
    Assert.AreEqual(2.0, DscRec.PressureMTorr, 1.0e-6);
    Assert.AreEqual(110.0, DscRec.StageHeightMm, 1.0e-6);
    Assert.AreEqual(600.0, DscRec.WarmUpTimeSec, 1.0e-6);
    Assert.AreEqual(1172.0, DscRec.DepositionTimeSec, 1.0e-6);
    Assert.AreEqual(500.0, DscRec.CurrentSetMa, 1.0e-6);
    Assert.AreEqual(10.0, DscRec.MfcFlowsSccm[0], 1.0e-6);
    Assert.AreEqual(30.0, DscRec.MfcFlowsSccm[1], 1.0e-6);
    Assert.AreEqual(-150.0, DscRec.BiasV, 1.0e-6);
    Assert.AreEqual(40.0, DscRec.BiasFreqKHz, 1.0e-6);
    Assert.AreEqual(60.0, DscRec.BiasDutyPct, 1.0e-6);
    Assert.IsTrue(DscRec.TryGetFloat('timeSi', Val));
    Assert.AreEqual(1172.0, Val, 1.0e-6);

    AutoRec := LoadAdsRecipeAuto(DscPath);
    Assert.AreEqual('.dsc', AutoRec.Format);

    RcpxPath := TPath.Combine(TempDir, 'test_recipe.rcpx');
    TFile.WriteAllText(RcpxPath,
      '<?xml version="1.0" encoding="utf-8"?>' + sLineBreak +
      '<Recipe>' + sLineBreak +
      '  <Parameters>' + sLineBreak +
      '    <Group name="Process">' + sLineBreak +
      '      <Param name="Pressure" unit="mTorr">2.0mT</Param>' + sLineBreak +
      '      <Param name="Height" unit="mm">95</Param>' + sLineBreak +
      '      <Param name="FlowAr1" unit="sccm">40</Param>' + sLineBreak +
      '      <Param name="Conditioning" unit="s">60</Param>' + sLineBreak +
      '      <Param name="CurrentRu" unit="mA">50</Param>' + sLineBreak +
      '      <Param name="TimeRu" unit="s">31.26</Param>' + sLineBreak +
      '    </Group>' + sLineBreak +
      '  </Parameters>' + sLineBreak +
      '</Recipe>' + sLineBreak, Utf8NoBom);

    RcpxRec := LoadAdsRcpxRecipe(RcpxPath);
    Assert.AreEqual('.rcpx', RcpxRec.Format);
    Assert.AreEqual(2.0, RcpxRec.PressureMTorr, 1.0e-6);
    Assert.AreEqual(95.0, RcpxRec.StageHeightMm, 1.0e-6);
    Assert.AreEqual(60.0, RcpxRec.WarmUpTimeSec, 1.0e-6);
    Assert.AreEqual(31.26, RcpxRec.DepositionTimeSec, 1.0e-6);
    Assert.AreEqual(50.0, RcpxRec.CurrentSetMa, 1.0e-6);
    Assert.AreEqual(40.0, RcpxRec.MfcFlowsSccm[1], 1.0e-6);
    Assert.IsTrue(RcpxRec.TryGetFloat('Pressure', Val));
    Assert.AreEqual(2.0, Val, 1.0e-6);
    AutoRec := LoadAdsRecipeAuto(RcpxPath);
    Assert.AreEqual('.rcpx', AutoRec.Format);

    ProfNmPath := TPath.Combine(TempDir, 'profilm_1d_nm.csv');
    TFile.WriteAllText(ProfNmPath,
      'x_mm,thickness_nm' + sLineBreak +
      '-20.0,120.5' + sLineBreak +
      '0.0,150.0' + sLineBreak +
      '20.0,118.2' + sLineBreak, Utf8NoBom);

    ProfNm := LoadProfilmAsciiProfile(ProfNmPath);
    Assert.IsFalse(ProfNm.Is2D);
    Assert.AreEqual('nm', ProfNm.SourceUnit);
    Assert.AreEqual<Integer>(3, Length(ProfNm.Points));
    Assert.AreEqual(-20.0, ProfNm.Points[0].XMm, 1.0e-9);
    Assert.AreEqual(1205.0, ProfNm.Points[0].ThicknessAngstrom, 1.0e-6);
    Assert.AreEqual(1500.0, ProfNm.Points[1].ThicknessAngstrom, 1.0e-6);

    ProfUmPath := TPath.Combine(TempDir, 'profilm_2d_um.tsv');
    TFile.WriteAllText(ProfUmPath,
      'X (mm)'#9'Y (mm)'#9'StepHeight (um)' + sLineBreak +
      '-5.0'#9'2.0'#9'0.25' + sLineBreak +
      '5.0'#9'-2.0'#9'0.35' + sLineBreak, Utf8NoBom);

    ProfUm := LoadProfilmAsciiProfile(ProfUmPath);
    Assert.IsTrue(ProfUm.Is2D);
    Assert.AreEqual('um', ProfUm.SourceUnit);
    Assert.AreEqual<Integer>(2, Length(ProfUm.Points));
    Assert.AreEqual(-5.0, ProfUm.Points[0].XMm, 1.0e-9);
    Assert.AreEqual(2.0, ProfUm.Points[0].YMm, 1.0e-9);
    Assert.AreEqual(2500.0, ProfUm.Points[0].ThicknessAngstrom, 1.0e-6);
    Assert.AreEqual(3500.0, ProfUm.Points[1].ThicknessAngstrom, 1.0e-6);

    ProfUmPath := TPath.Combine(TempDir, 'profilm_meta_micro.xyz');
    TFile.WriteAllText(ProfUmPath,
      'Filmetrics Profilm3D' + sLineBreak +
      'Z Units: ' + #$00B5 + 'm' + sLineBreak +
      '-10.0  0.0  0.12' + sLineBreak +
      '10.0   0.0  0.18' + sLineBreak, Utf8NoBom);
    ProfUm := LoadProfilmAsciiProfile(ProfUmPath);
    Assert.IsTrue(ProfUm.Is2D);
    Assert.AreEqual('um', ProfUm.SourceUnit);
    Assert.AreEqual(1200.0, ProfUm.Points[0].ThicknessAngstrom, 1.0e-6);
    Assert.AreEqual(1800.0, ProfUm.Points[1].ThicknessAngstrom, 1.0e-6);

    HystCsvPath := TPath.Combine(TempDir, 'hyst.csv');
    TFile.WriteAllText(HystCsvPath,
      'direction,flow_sccm,V_discharge_V' + sLineBreak +
      'up,0.0,800.0' + sLineBreak +
      'up,10.0,385.0' + sLineBreak +
      'down,4.0,390.0' + sLineBreak, Utf8NoBom);
    HystPts := ExtractReactiveHysteresisPoints(HystCsvPath, False);
    Assert.AreEqual<Integer>(3, Length(HystPts));
    Assert.IsTrue(HystPts[0].IsUpBranch);
    Assert.IsFalse(HystPts[2].IsUpBranch);
    Assert.AreEqual(10.0, HystPts[1].FlowSccm, 1.0e-6);
    Assert.AreEqual(385.0, HystPts[1].VoltageV, 1.0e-6);
    Assert.IsFalse(HystPts[0].IsN2);

    LogHystPts := ExtractReactiveHysteresisPoints(TsvPath, True);
    Assert.AreEqual<Integer>(3, Length(LogHystPts));
    Assert.IsTrue(LogHystPts[0].IsN2);
    Assert.AreEqual(8.0, LogHystPts[0].FlowSccm, 1.0e-6);

    TsvPath := TPath.Combine(TempDir, 'generic_mfc4_sweep.tsv');
    TFile.WriteAllText(TsvPath,
      'Time'#9'Elapsed'#9'S_pm'#9'S_KCM91'#9'S_G500#1'#9'MFC_N21'#9'MFC_Ar1'#9'MFC_Ar2'#9'MFC_N22'#9'PSU_DC4001A_V'#9'PSU_DC4001A_I'#9'PSU_G3F_B_V'#9'PSU_G3F_B_I'#9'PSU_G3F_C_V'#9'PSU_G3F_C_I' + sLineBreak +
      'HH:mm:ss'#9's'#9'Torr'#9'C'#9'Torr'#9'sccm'#9'sccm'#9'sccm'#9'sccm'#9'V'#9'A'#9'V'#9'A'#9'V'#9'A' + sLineBreak +
      '10:00:00'#9'0.0'#9'1.0E-6'#9'25.0'#9'0.0020'#9'0.0'#9'30.0'#9'0.0'#9'6.5'#9'510.0'#9'1000.0'#9'0'#9'0'#9'0'#9'0' + sLineBreak +
      '10:00:01'#9'1.0'#9'1.0E-6'#9'25.0'#9'0.0020'#9'0.0'#9'30.0'#9'0.0'#9'6.5'#9'505.0'#9'1000.0'#9'0'#9'0'#9'0'#9'0' + sLineBreak,
      Utf8NoBom);
    LogHystPts := ExtractReactiveHysteresisPoints(TsvPath, False);
    Assert.AreEqual<Integer>(2, Length(LogHystPts));
    Assert.IsFalse(LogHystPts[0].IsN2, 'Single-gas O2 sweep on MFC 4 must not misclassify as N2');
    Assert.AreEqual(6.5, LogHystPts[0].FlowSccm, 1.0e-6);
  finally
    Utf8NoBom.Free;
    if TDirectory.Exists(TempDir) then
      TDirectory.Delete(TempDir, True);
  end;
end;

procedure TAdsTelemetryTests.TestRejectBinaryFibpsAndLegacyV2BinXrcx;
var
  TempDir, FibpsPath, V2XrcxPath, FitResXrcxPath, ProjDscXrcxPath, JsonXrcxPath: string;
  RawFibps, DummyBin, Utf16Prefix, Utf16Json, Utf8Bytes: TBytes;
  Zip: TZipFile;
  LongRecordJson, ProjDscJson: string;
  Sum1, Sum2, Sum3: TXrcxSummary;
  RaisedMsg: string;
  Utf8NoBom: TUTF8Encoding;
  I: Integer;
begin
  TempDir := TPath.Combine(TPath.GetTempPath, 'PVDCalcRejectBin_' + TGuid.NewGuid.ToString);
  TDirectory.CreateDirectory(TempDir);
  Utf8NoBom := TUTF8Encoding.Create(False);
  try
    FibpsPath := TPath.Combine(TempDir, 'scan.fibps');
    RawFibps := BytesOf('5hD') + TBytes.Create(0, 0, 0, 0, 0, $20, 0, 0, 0, 6, 0, 0, 0);
    TFile.WriteAllBytes(FibpsPath, RawFibps);

    RaisedMsg := '';
    try
      LoadProfilmAsciiProfile(FibpsPath);
    except
      on E: EPvdFormatError do
        RaisedMsg := E.Message;
    end;
    Assert.IsTrue(Pos('unsupported_binary_fibps', RaisedMsg) > 0,
      'Expected EPvdFormatError containing unsupported_binary_fibps, got: "' + RaisedMsg + '"');

    V2XrcxPath := TPath.Combine(TempDir, 'legacy_v2.xrcx');
    DummyBin := TBytes.Create(4, 0, 0, 0, 12, 0, 0, 0, 1, 2, 3, 4);
    Zip := TZipFile.Create;
    try
      Zip.Open(V2XrcxPath, zmWrite);
      Zip.Add(DummyBin, 'model_1.bin');
      Zip.Add(Utf8NoBom.GetBytes('[INFO]' + sLineBreak + 'Version=1' + sLineBreak), 'params.dsc');
    finally
      Zip.Free;
    end;

    RaisedMsg := '';
    try
      LoadXrcxThicknessSummary(V2XrcxPath);
    except
      on E: EPvdFormatError do
        RaisedMsg := E.Message;
    end;
    Assert.IsTrue(Pos('unsupported_xrcx_v2_bin', RaisedMsg) > 0,
      'Expected EPvdFormatError containing unsupported_xrcx_v2_bin, got: "' + RaisedMsg + '"');

    LongRecordJson :=
      '{"application":"XRC_MCP","chiSquared":1.25,"padding":"' + StringOfChar('x', 2400) + '",' +
      '"structure":{"stacks":[' +
      '{"name":"Cap","repetitions":1,"layers":[{"material":"B4C","thickness":{"value":25.0},"roughness":{"value":3.0},"density":{"value":2.5}}]},' +
      '{"name":"ML","repetitions":20,"layers":[{"material":"W","thickness":{"value":14.2},"roughness":{"value":2.8},"density":{"value":18.5}},' +
      '{"material":"B4C","thickness":{"value":38.6},"roughness":{"value":2.5},"density":{"value":2.45}}]}' +
      '],"substrate":{"material":"SodaLimeGlass","roughness":3.5,"density":2.5}}}';
    Assert.IsTrue(Length(LongRecordJson) > 2500);

    FitResXrcxPath := TPath.Combine(TempDir, 'fitresult_v3.xrcx');
    Zip := TZipFile.Create;
    try
      Zip.Open(FitResXrcxPath, zmWrite);
      Zip.Add(Utf8NoBom.GetBytes(
        '[INFO]' + sLineBreak + 'Version=8' + sLineBreak +
        '[FITRESULT]' + sLineBreak +
        'chiSquared=1.25' + sLineBreak +
        'Record=' + LongRecordJson + sLineBreak), 'params.dsc');
    finally
      Zip.Free;
    end;

    Sum1 := LoadXrcxThicknessSummary(FitResXrcxPath);
    Assert.AreEqual('v3_json', Sum1.ParseFormat);
    Assert.AreEqual(20, Sum1.BilayersN);
    Assert.AreEqual('SodaLimeGlass', Sum1.SubstrateMaterial);
    Assert.AreEqual(1.25, Sum1.ChiSquared, 1.0e-6);
    Assert.AreEqual(52.8, Sum1.PeriodP1Angstrom, 1.0e-6);
    Assert.AreEqual(14.2, SelectXrcxLayerThicknessAngstrom(Sum1, 'W', True), 1.0e-6);
    Assert.AreEqual(38.6, SelectXrcxLayerThicknessAngstrom(Sum1, 'B4C', True), 1.0e-6);

    ProjDscJson :=
      '{"Stacks":[{"T":"ML","N":15,"Layers":[' +
      '{"M":"Ru","H":15.5,"s":2.2,"r":12.1},' +
      '{"M":"C","H":52.0,"s":2.5,"r":2.1}' +
      ']}],"Substarte":{"M":"Glass","s":3.0,"r":2.5}}';
    Utf16Prefix := TBytes.Create($0A, $00, $01, $FF, $00, $41, $42);
    Utf16Json := TEncoding.Unicode.GetBytes(ProjDscJson + 'TRAILING_BIN_GARBAGE');
    SetLength(Utf8Bytes, Length(Utf16Prefix) + Length(Utf16Json));
    for I := 0 to High(Utf16Prefix) do
      Utf8Bytes[I] := Utf16Prefix[I];
    for I := 0 to High(Utf16Json) do
      Utf8Bytes[Length(Utf16Prefix) + I] := Utf16Json[I];

    ProjDscXrcxPath := TPath.Combine(TempDir, 'projectdsc_utf16_v3.xrcx');
    Zip := TZipFile.Create;
    try
      Zip.Open(ProjDscXrcxPath, zmWrite);
      Zip.Add(Utf8Bytes, 'project.dsc');
      Zip.Add(Utf8NoBom.GetBytes('[INFO]' + sLineBreak + 'Version=8' + sLineBreak), 'params.dsc');
    finally
      Zip.Free;
    end;

    Sum2 := LoadXrcxThicknessSummary(ProjDscXrcxPath);
    Assert.AreEqual('v3_json', Sum2.ParseFormat);
    Assert.AreEqual(15, Sum2.BilayersN);
    Assert.AreEqual('Glass', Sum2.SubstrateMaterial);
    Assert.AreEqual(67.5, Sum2.PeriodP1Angstrom, 1.0e-6);
    Assert.AreEqual(15.5, SelectXrcxLayerThicknessAngstrom(Sum2, 'Ru', True), 1.0e-6);
    Assert.AreEqual(52.0, SelectXrcxLayerThicknessAngstrom(Sum2, 'C', True), 1.0e-6);

    ProjDscXrcxPath := TPath.Combine(TempDir, 'projectdsc_utf8_spaced_v3.xrcx');
    Zip := TZipFile.Create;
    try
      Zip.Open(ProjDscXrcxPath, zmWrite);
      Zip.Add(Utf8NoBom.GetBytes('PREFIX_BIN ' + StringReplace(ProjDscJson, '{"Stacks":[', '{"Stacks": [', []) + ' TRAILING'), 'project.dsc');
      Zip.Add(Utf8NoBom.GetBytes('[INFO]' + sLineBreak + 'Version=8' + sLineBreak), 'params.dsc');
    finally
      Zip.Free;
    end;
    Sum2 := LoadXrcxThicknessSummary(ProjDscXrcxPath);
    Assert.AreEqual('v3_json', Sum2.ParseFormat);
    Assert.AreEqual(15, Sum2.BilayersN);
    Assert.AreEqual(15.5, SelectXrcxLayerThicknessAngstrom(Sum2, 'Ru', True), 1.0e-6);

    JsonXrcxPath := TPath.Combine(TempDir, 'standalone_v3.xrcx');
    TFile.WriteAllText(JsonXrcxPath, LongRecordJson, Utf8NoBom);
    Sum3 := LoadXrcxThicknessSummary(JsonXrcxPath);
    Assert.AreEqual('v3_json', Sum3.ParseFormat);
    Assert.AreEqual(20, Sum3.BilayersN);
    Assert.AreEqual(14.2, SelectXrcxLayerThicknessAngstrom(Sum3, 'W', True), 1.0e-6);

    FitResXrcxPath := TPath.Combine(TempDir, 'lastfit_v3.xrcx');
    Zip := TZipFile.Create;
    try
      Zip.Open(FitResXrcxPath, zmWrite);
      Zip.Add(Utf8NoBom.GetBytes(
        '[LASTFIT]' + sLineBreak +
        'chiSquared=0.88' + sLineBreak +
        'Record=' + LongRecordJson + sLineBreak), 'params.dsc');
    finally
      Zip.Free;
    end;
    Sum3 := LoadXrcxThicknessSummary(FitResXrcxPath);
    Assert.AreEqual('v3_json', Sum3.ParseFormat);
    Assert.AreEqual(20, Sum3.BilayersN);
    Assert.AreEqual(38.6, SelectXrcxLayerThicknessAngstrom(Sum3, 'B4C', True), 1.0e-6);
  finally
    Utf8NoBom.Free;
    if TDirectory.Exists(TempDir) then
      TDirectory.Delete(TempDir, True);
  end;
end;

procedure TAdsTelemetryTests.TestLiveLabAdsLog3051AndXrcx260201B;
const
  LIVE_LOG_3051 = 'D:\ResearchProjects\LVF\raw\eln2_sputtering\Sputtering_Si-SiO2(251012A)[3051].log';
  LIVE_DSC_3050 = 'D:\ResearchProjects\LVF\raw\eln2_sputtering\Sputtering_Si-SiO2(251012A)[3050].dsc';
  LIVE_LOG_3049 = 'D:\ResearchProjects\LVF\raw\eln2_sputtering\Sputtering_Si-SiO2(251012A)[3049].log';
  LIVE_XRCX_260201B = 'D:\MultilayerLab\Lab\XRR-Workdir\projects\XRR-fit_W-B4C_260201B_Fresh.xrcx';
  LIVE_XRCX_MOSI = 'D:\MultilayerLab\Lab\XRR-Workdir\projects\phase0-synthetic-MoSi-A1.xrcx';
  LIVE_XRCX_V2 = 'D:\DelphiProjects\X-RayCalc\X-Ray Calc\examples\mo-b4c_multilayer_67.xrcx';
  LIVE_FIBPS = 'D:\ResearchProjects\LVF\raw\eln2_profiler\3D_Optical_Profiler_Si(251107A)[3499].fibps';
  LIVE_TSV = 'D:\ResearchProjects\Agentic-Deposition\raw\runs\arm-A-chamber-01\machine-files\2026-09-07_10-37-57_ARM-A-RuC-d68p5-G0215-N30\2026-09-07_10-37-57_ARM-A-RuC-d68p5-G0215-N30.tsv';
  LIVE_RCPX = 'D:\ResearchProjects\Agentic-Deposition\raw\runs\arm-A-chamber-01\machine-files\2026-09-07_10-37-57_ARM-A-RuC-d68p5-G0215-N30\ARM-A-RuC-d68p5-G0215-N30.rcpx';
var
  Recipe: TAdsRecipeData;
  LogData: TAdsTelemetryLog;
  XrcxSum: TXrcxSummary;
  WThick, B4CThick: Double;
  ErrMsg: string;
  CheckedAny: Boolean;
begin
  CheckedAny := False;
  if TFile.Exists(LIVE_LOG_3051) and TFile.Exists(LIVE_DSC_3050) then
  begin
    CheckedAny := True;
    Recipe := LoadAdsRecipeAuto(LIVE_DSC_3050);
    Assert.AreEqual('.dsc', Recipe.Format);
    Assert.AreEqual(600.0, Recipe.WarmUpTimeSec, 1.0e-6);
    Assert.AreEqual(1172.0, Recipe.DepositionTimeSec, 1.0e-6);

    LogData := LoadAdsTelemetryFile(LIVE_LOG_3051, gcrAuto, gcrAuto, Recipe.WarmUpTimeSec, 'DC_A');
    Assert.AreEqual('L3_36', LogData.Schema);
    Assert.IsTrue(LogData.DcA.Active);
    Assert.IsTrue(LogData.DcA.MetallicJumpDetected);
    Assert.IsTrue(
      (LogData.DcA.PoisonedDurationSec >= 400.0) and (LogData.DcA.PoisonedDurationSec <= 500.0),
      Format('Expected PoisonedDurationSec in [400, 500], got %.2f', [LogData.DcA.PoisonedDurationSec]));
    Assert.IsTrue(
      (LogData.DcA.MetallicDurationSec >= 600.0) and (LogData.DcA.MetallicDurationSec <= 720.0),
      Format('Expected MetallicDurationSec in [600, 720], got %.2f', [LogData.DcA.MetallicDurationSec]));
    Assert.IsTrue(LogData.IsO2);
  end;

  if TFile.Exists(LIVE_LOG_3049) then
  begin
    CheckedAny := True;
    LogData := LoadAdsTelemetryFile(LIVE_LOG_3049, gcrAuto, gcrAuto, 0.0, 'auto');
    Assert.AreEqual('L3_36', LogData.Schema);
    Assert.IsTrue(LogData.G3fC.Active);
    Assert.IsFalse(LogData.IsO2, 'Pure-Ar Si run [3049] must keep IsO2=False even with SiO2 in filename');
  end;

  if TFile.Exists(LIVE_TSV) and TFile.Exists(LIVE_RCPX) then
  begin
    CheckedAny := True;
    Recipe := LoadAdsRecipeAuto(LIVE_RCPX);
    Assert.AreEqual('.rcpx', Recipe.Format);
    Assert.AreEqual(2.0, Recipe.PressureMTorr, 1.0e-6);
    Assert.AreEqual(60.0, Recipe.WarmUpTimeSec, 1.0e-6);
    Assert.IsTrue(Recipe.MfcFlowsSccm[1] > 30.0);

    LogData := LoadAdsTelemetryFile(LIVE_TSV);
    Assert.IsTrue(StartsText('TSV_', LogData.Schema));
    Assert.IsTrue(ContainsNote(LogData.HygieneNotes, 'tsv_current_units_mA_mislabeled_as_A'));
  end;

  if TFile.Exists(LIVE_XRCX_260201B) then
  begin
    CheckedAny := True;
    XrcxSum := LoadXrcxThicknessSummary(LIVE_XRCX_260201B);
    Assert.AreEqual('v3_json', XrcxSum.ParseFormat);
    Assert.AreEqual(30, XrcxSum.BilayersN);
    Assert.AreEqual('SodaLimeGlass', XrcxSum.SubstrateMaterial);
    WThick := SelectXrcxLayerThicknessAngstrom(XrcxSum, 'W', True);
    B4CThick := SelectXrcxLayerThicknessAngstrom(XrcxSum, 'B4C', True);
    Assert.IsTrue((WThick >= 13.5) and (WThick <= 14.5),
      Format('Expected W thickness in [13.5, 14.5] A, got %.4f', [WThick]));
    Assert.IsTrue((B4CThick >= 39.0) and (B4CThick <= 40.5),
      Format('Expected B4C thickness in [39.0, 40.5] A, got %.4f', [B4CThick]));
  end;

  if TFile.Exists(LIVE_XRCX_MOSI) then
  begin
    CheckedAny := True;
    XrcxSum := LoadXrcxThicknessSummary(LIVE_XRCX_MOSI);
    Assert.AreEqual('v3_json', XrcxSum.ParseFormat);
    Assert.AreEqual(40, XrcxSum.BilayersN);
    Assert.AreEqual('SiO2', XrcxSum.SubstrateMaterial);
    Assert.AreEqual(41.5, SelectXrcxLayerThicknessAngstrom(XrcxSum, 'Si', True), 1.0e-3);
    Assert.AreEqual(28.0, SelectXrcxLayerThicknessAngstrom(XrcxSum, 'Mo', True), 1.0e-3);
  end;

  if TFile.Exists(LIVE_XRCX_V2) then
  begin
    CheckedAny := True;
    ErrMsg := '';
    try
      LoadXrcxThicknessSummary(LIVE_XRCX_V2);
    except
      on E: EPvdFormatError do
        ErrMsg := E.Message;
    end;
    Assert.IsTrue(Pos('unsupported_xrcx_v2_bin', ErrMsg) > 0);
  end;

  if TFile.Exists(LIVE_FIBPS) then
  begin
    CheckedAny := True;
    ErrMsg := '';
    try
      LoadProfilmAsciiProfile(LIVE_FIBPS);
    except
      on E: EPvdFormatError do
        ErrMsg := E.Message;
    end;
    Assert.IsTrue(Pos('unsupported_binary_fibps', ErrMsg) > 0);
  end;

  if not CheckedAny then
    Assert.Pass('Skipped: external live-lab fixtures not present');
end;

procedure TAdsTelemetryTests.TestP0TelemetryFilterUnitsAndHmsRollover;
var
  TempDir, TsvPath, LogPath: string;
  LogData: TAdsTelemetryLog;
  SB: TStringBuilder;
  Enc: TUTF8Encoding;
begin
  TempDir := TPath.Combine(TPath.GetTempPath, 'PVDCalcP0Tel_' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(TempDir);
  Enc := TUTF8Encoding.Create(False);
  try
    TsvPath := TPath.Combine(TempDir, 'high_current.tsv');
    SB := TStringBuilder.Create;
    try
      SB.AppendLine('Time'#9'Elapsed'#9'S_pm'#9'S_KCM91'#9'S_G500#1'#9'MFC_N21'#9'MFC_Ar1'#9'MFC_Ar2'#9'MFC_N22'#9'PSU_DC4001A_V'#9'PSU_DC4001A_I'#9'PSU_G3F_B_V'#9'PSU_G3F_B_I'#9'PSU_G3F_C_V'#9'PSU_G3F_C_I');
      SB.AppendLine('HH:mm:ss'#9's'#9'Torr'#9'C'#9'mTorr'#9'sccm'#9'sccm'#9'sccm'#9'sccm'#9'V'#9'A'#9'V'#9'A'#9'V'#9'A');
      SB.AppendLine('00:00:00'#9'0.0'#9'1.0E-6'#9'25.0'#9'100.0'#9'0.0'#9'20.0'#9'0.0'#9'0.0'#9'400.0'#9'2500.0'#9'0.0'#9'0.0'#9'0.0'#9'0.0');
      SB.AppendLine('00:00:01'#9'1.0'#9'1.0E-6'#9'25.0'#9'100.0'#9'0.0'#9'20.0'#9'0.0'#9'0.0'#9'400.0'#9'2500.0'#9'0.0'#9'0.0'#9'0.0'#9'0.0');
      SB.AppendLine('00:00:02'#9'2.0'#9'1.0E-6'#9'25.0'#9'100.0'#9'0.0'#9'20.0'#9'0.0'#9'0.0'#9'400.0'#9'2500.0'#9'0.0'#9'0.0'#9'0.0'#9'0.0');
      SB.AppendLine('00:00:03'#9'3.0'#9'1.0E-6'#9'25.0'#9'100.0'#9'0.0'#9'20.0'#9'0.0'#9'0.0'#9'400.0'#9'2500.0'#9'0.0'#9'0.0'#9'0.0'#9'0.0');
      TFile.WriteAllText(TsvPath, SB.ToString, Enc);
    finally
      SB.Free;
    end;
    LogData := LoadAdsTelemetryFile(TsvPath);
    Assert.AreEqual(2.5, LogData.DcA.MeanCurrentA, 0.05, 'Sustained 2.5 A current must not be wiped to zero');
    Assert.AreEqual(100.0, LogData.ActiveMeanPressureMTorr, 0.5, 'Sustained 100 mTorr pressure must not be clipped');
    Assert.AreEqual(1.0, LogData.SampleRateHz, 1.0e-6, 'SampleRateHz must be (N-1)/DurationSec');

    LogPath := TPath.Combine(TempDir, 'bad_hms.log');
    SB := TStringBuilder.Create;
    try
      SB.AppendLine('Time'#9'Vac'#9'Baratron'#9'C3'#9'C4'#9'Tsub'#9'C6'#9'C7'#9'C8'#9'C9'#9'C10'#9'C11'#9'C12'#9'C13'#9'C14'#9'C15'#9'MFC1'#9'MFC2'#9'MFC3'#9'MFC4'#9'C20'#9'C21'#9'C22'#9'C23'#9'DC 4001 A'#9'DC 4001 A'#9'C26'#9'C27'#9'C28'#9'C29'#9'C30'#9'C31'#9'C32'#9'C33'#9'C34'#9'C35');
      SB.AppendLine('units'#9'T'#9'mT'#9'u'#9'u'#9'C'#9'u'#9'u'#9'u'#9'u'#9'u'#9'u'#9'u'#9'u'#9'u'#9'u'#9's'#9's'#9's'#9's'#9'u'#9'u'#9'u'#9'u'#9'V'#9'A'#9'A'#9'V'#9'u'#9'A'#9'V'#9'u'#9'u'#9'u'#9'u'#9'u');
      SB.AppendLine(BuildL336Row('10:00:00', 100.0, 25.0, 0, 20, 0, 0, 400.0, 2500.0));
      SB.AppendLine(BuildL336Row('10:00:02', 100.0, 25.0, 0, 20, 0, 0, 400.0, 2500.0));
      SB.AppendLine(BuildL336Row('08:00:00', 100.0, 25.0, 0, 20, 0, 0, 400.0, 2500.0));
      SB.AppendLine(BuildL336Row('10:00:04', 100.0, 25.0, 0, 20, 0, 0, 400.0, 2500.0));
      TFile.WriteAllText(LogPath, SB.ToString, Enc);
    finally
      SB.Free;
    end;
    LogData := LoadAdsTelemetryFile(LogPath);
    Assert.AreEqual(4.0, LogData.DurationSec, 0.5, 'Corrupted backward HMS must not add +86400 s');
    Assert.AreEqual(3, LogData.TotalRows, 'Corrupted backward HMS row must be skipped');
    Assert.AreEqual(2.5, LogData.DcA.MeanCurrentA, 0.05, 'Sustained 2.5 A current in L3_36 must not be zeroed');
    Assert.AreEqual(100.0, LogData.ActiveMeanPressureMTorr, 0.5, 'Sustained 100 mTorr pressure in L3_36 must not be clipped');
  finally
    Enc.Free;
    if TDirectory.Exists(TempDir) then
      TDirectory.Delete(TempDir, True);
  end;
end;

procedure TAdsTelemetryTests.TestXrcxPerPeriodRecipeLoopsUnitsHampelFlatAndAnchoredGasRoles;
var
  TempDir, SubDir, XrcxPath, DscPath, RcpxPath, LogPath, TsvPath: string;
  Utf8NoBom: TUTF8Encoding;
  XrcxSum: TXrcxSummary;
  DscRec, RcpxRec: TAdsRecipeData;
  LogData, TsvData: TAdsTelemetryLog;
  PerPeriodSec, TotalSec: Double;
  Lines: TStringList;
  HeaderCols, UnitCols: TArray<string>;
  I: Integer;
begin
  TempDir := TPath.Combine(TPath.GetTempPath, 'PVDCalcAdsReg_' + TGuid.NewGuid.ToString);
  SubDir := TPath.Combine(TempDir, 'Sputter-Simulation');
  TDirectory.CreateDirectory(SubDir);
  Utf8NoBom := TUTF8Encoding.Create(False);
  try
    XrcxPath := TPath.Combine(TempDir, 'graded_perperiod.xrcx');
    TFile.WriteAllText(XrcxPath,
      '{"chiSquared":1.1,"structure":{"stacks":[' +
      '{"name":"BlockA","repetitions":4,"layers":[' +
      '{"material":"W","thickness":{"value":14.0,"perPeriod":[12.0,14.0,16.0,18.0]},"roughness":{"value":2.0},"density":{"value":18.5}},' +
      '{"material":"B4C","thickness":{"value":30.0},"ProfileH":"28.0;30.0;32.0;34.0;","roughness":{"value":2.0},"density":{"value":2.5}}]},' +
      '{"name":"BlockB","repetitions":4,"layers":[' +
      '{"material":"W","thickness":{"value":50.0},"roughness":{"value":2.0},"density":{"value":18.5}}]}' +
      '],"substrate":{"material":"Si"}}}', Utf8NoBom);
    XrcxSum := LoadXrcxThicknessSummary(XrcxPath);
    Assert.AreEqual(4, XrcxSum.BilayersN);
    Assert.AreEqual(40.0, XrcxSum.PeriodP1Angstrom, 1.0e-6);
    Assert.AreEqual(52.0, XrcxSum.PeriodPNAngstrom, 1.0e-6);
    Assert.AreEqual(15.0, SelectXrcxLayerThicknessAngstrom(XrcxSum, 'W', True), 1.0e-6,
      'Per-period selection must use primary stack mean and not sum unrelated BlockB');
    Assert.AreEqual(31.0, SelectXrcxLayerThicknessAngstrom(XrcxSum, 'B4C', True), 1.0e-6);
    Assert.AreEqual(124.0, SelectXrcxLayerThicknessAngstrom(XrcxSum, 'B4C', False), 1.0e-6);

    DscPath := TPath.Combine(TempDir, 'ml_units.dsc');
    TFile.WriteAllText(DscPath,
      'var P 0.27Pa' + sLineBreak +
      'var WarmUpTime 10min' + sLineBreak +
      'var currentW 0.5A' + sLineBreak +
      'var BiasFreq 40000Hz' + sLineBreak +
      'var timeW 12s' + sLineBreak +
      'var timeB4C 25s' + sLineBreak +
      'start' + sLineBreak +
      '  loop 20' + sLineBreak +
      '    deposit W timeW Home' + sLineBreak +
      '    deposit B4C timeB4C Home' + sLineBreak +
      '  endloop' + sLineBreak +
      'finish' + sLineBreak, Utf8NoBom);
    DscRec := LoadAdsDscRecipe(DscPath);
    Assert.AreEqual(0.27 * 7.5006168, DscRec.PressureMTorr, 1.0e-4);
    Assert.AreEqual(600.0, DscRec.WarmUpTimeSec, 1.0e-6);
    Assert.AreEqual(500.0, DscRec.CurrentSetMa, 1.0e-6);
    Assert.AreEqual(40.0, DscRec.BiasFreqKHz, 1.0e-6);
    Assert.AreEqual(20, DscRec.LoopCount);
    Assert.AreEqual(740.0, DscRec.DepositionTimeSec, 1.0e-6);
    Assert.IsTrue(DscRec.TryGetMaterialDepositionTimeSec('W', PerPeriodSec, TotalSec));
    Assert.AreEqual(12.0, PerPeriodSec, 1.0e-6);
    Assert.AreEqual(240.0, TotalSec, 1.0e-6);

    RcpxPath := TPath.Combine(TempDir, 'no_double_scale.rcpx');
    TFile.WriteAllText(RcpxPath,
      '<Recipe><Parameters>' +
      '<Param name="Pressure" unit="Pa">0.27Pa</Param>' +
      '<Param name="Height" unit="cm">10cm</Param>' +
      '<Param name="CurrentW" unit="mA">0.5A</Param>' +
      '<Param name="TimeW" unit="s">1min</Param>' +
      '</Parameters></Recipe>', Utf8NoBom);
    RcpxRec := LoadAdsRcpxRecipe(RcpxPath);
    Assert.AreEqual(0.27 * 7.5006168, RcpxRec.PressureMTorr, 1.0e-4,
      'Explicit Pa suffix must not be scaled a second time by unit="Pa"');
    Assert.AreEqual(100.0, RcpxRec.StageHeightMm, 1.0e-6);
    Assert.AreEqual(500.0, RcpxRec.CurrentSetMa, 1.0e-6);
    Assert.AreEqual(60.0, RcpxRec.DepositionTimeSec, 1.0e-6);

    LogPath := TPath.Combine(TempDir, 'flat_spike_and_backstep.log');
    SetLength(HeaderCols, 36);
    SetLength(UnitCols, 36);
    for I := 0 to 35 do
    begin
      HeaderCols[I] := Format('Col%d', [I]);
      UnitCols[I] := '';
    end;
    HeaderCols[0] := 'Time';
    HeaderCols[2] := 'Baratron';
    HeaderCols[5] := 'Substrate';
    HeaderCols[16] := 'MFC 1';
    HeaderCols[17] := 'MFC 2';
    HeaderCols[24] := 'Current (DC 4001 A)';
    HeaderCols[25] := 'Voltage (DC 4001 A)';
    UnitCols[2] := 'mTorr';
    UnitCols[24] := 'mA';
    UnitCols[25] := 'V';
    Lines := TStringList.Create;
    try
      Lines.Add(string.Join(#9, HeaderCols));
      Lines.Add(string.Join(#9, UnitCols));
      Lines.Add(BuildL336Row('10:00:00', 2.0, 25.0, 0.0, 30.0, 0.0, 0.0, 400.0, 500.0));
      Lines.Add(BuildL336Row('10:00:01', 2.0, 25.0, 0.0, 30.0, 0.0, 0.0, 400.0, 500.0));
      Lines.Add(BuildL336Row('10:00:02', 0.0, 25.0, 0.0, 30.0, 0.0, 0.0, 1100.0, 500.0));
      Lines.Add(BuildL336Row('10:00:01', 2.0, 25.0, 0.0, 30.0, 0.0, 0.0, 400.0, 500.0));
      Lines.Add(BuildL336Row('10:00:03', 2.0, 25.0, 0.0, 30.0, 0.0, 0.0, 400.0, 500.0));
      Lines.Add(BuildL336Row('10:00:04', 2.0, 25.0, 0.0, 30.0, 0.0, 0.0, 400.0, 500.0));
      Lines.Add(BuildL336Row('10:00:05', 2.0, 25.0, 0.0, 30.0, 0.0, 0.0, 800.0, 250.0));
      Lines.Add(BuildL336Row('10:00:06', 2.0, 25.0, 0.0, 30.0, 0.0, 0.0, 800.0, 250.0));
      TFile.WriteAllText(LogPath, Lines.Text, Utf8NoBom);
    finally
      Lines.Free;
    end;
    LogData := LoadAdsTelemetryFile(LogPath);
    Assert.AreEqual<Integer>(7, LogData.TotalRows, 'Small 1 s backward HMS jump must be skipped');
    Assert.AreEqual(400.0, LogData.Samples[2].VoltageV, 1.0e-6,
      'In-range 1100 V spike on flat 400 V signal must be replaced');
    Assert.AreEqual(2.0, LogData.Samples[2].PressureMTorr, 1.0e-6,
      'Zero-pressure dropout on flat 2.0 mTorr signal must be replaced');
    Assert.AreEqual(LogData.DcA.EnergyJ / LogData.DcA.ActiveDurationSec, LogData.DcA.MeanPowerW, 1.0e-9);
    Assert.AreEqual(200.0, LogData.DcA.MeanPowerW, 1.0,
      'Time-weighted mean power <VI> must equal 200 W instead of <V><I>=219 W');

    TsvPath := TPath.Combine(SubDir, 'coating_testing_standard_two_deposition.tsv');
    TFile.WriteAllText(TsvPath,
      'Time'#9'Elapsed'#9'S_pm'#9'S_KCM91'#9'S_G500#1'#9'MFC_N21'#9'MFC_Ar1'#9'MFC_Ar2'#9'MFC_N22'#9'PSU_DC4001A_V'#9'PSU_DC4001A_I'#9'PSU_G3F_B_V'#9'PSU_G3F_B_I'#9'PSU_G3F_C_V'#9'PSU_G3F_C_I' + sLineBreak +
      'HH:mm:ss'#9's'#9'Torr'#9'C'#9'Torr'#9'sccm'#9'sccm'#9'sccm'#9'sccm'#9'V'#9'A'#9'V'#9'A'#9'V'#9'A' + sLineBreak +
      '10:00:00'#9'0.0'#9'1E-6'#9'25'#9'0.002'#9'5.0'#9'30.0'#9'0.0'#9'0.0'#9'500'#9'500'#9'0'#9'0'#9'0'#9'0' + sLineBreak +
      '10:00:01'#9'1.0'#9'1E-6'#9'25'#9'0.002'#9'5.0'#9'30.0'#9'0.0'#9'0.0'#9'500'#9'500'#9'0'#9'0'#9'0'#9'0' + sLineBreak,
      Utf8NoBom);
    TsvData := LoadAdsTelemetryFile(TsvPath, gcrAuto, gcrAuto);
    Assert.IsFalse(TsvData.IsO2, 'Substrings in Simulation/deposition/two must not trigger O2');
    Assert.IsFalse(TsvData.IsN2, 'Substrings in coating/testing/standard must not trigger N2');
    Assert.IsTrue(ContainsNote(TsvData.HygieneNotes, 'unresolved_auto'));
  finally
    Utf8NoBom.Free;
    if TDirectory.Exists(TempDir) then
      TDirectory.Delete(TempDir, True);
  end;
end;

procedure TAdsTelemetryTests.TestDepoJsonSnapshotRecipeAndTelemetryImport;
var
  TempDir, MultiPath, RuPath, Ru2Path, RealDir, RealRu1Path, SiblingPath, SiblingTsvPath: string;
  Utf8NoBom: TEncoding;
  Rec: TAdsRecipeData;
  Tel: TAdsTelemetryLog;
  PerPeriod, TotalSec: Double;
begin
  TempDir := TPath.Combine(TPath.GetTempPath(),
    'pvdcalc_depo_json_' + TGuid.NewGuid.ToString);
  TDirectory.CreateDirectory(TempDir);
  Utf8NoBom := TUTF8Encoding.Create(False);
  try
    MultiPath := TPath.Combine(TempDir, 'multi_run.depo.json');
    TFile.WriteAllText(MultiPath,
      '{' +
      '"kind":"deposition-snapshot","schema":2,' +
      '"sources":[' +
      '{"flange":2,"material":"Co","targetToSubstrateDistanceMm":119.162},' +
      '{"flange":3,"material":"Graphite","targetToSubstrateDistanceMm":117.936}' +
      '],' +
      '"recipe":{"name":"StudyB_CoC","params":[' +
      '{"name":"P","value":"2.00mT","units":"mTorr"},' +
      '{"name":"ArFlow","value":"20","units":"sccm"},' +
      '{"name":"N","value":"20","units":"N"},' +
      '{"name":"currentCo","value":"50","units":"mA"},' +
      '{"name":"timeCo","value":"42.0","units":"sec"},' +
      '{"name":"timeC","value":"108.0","units":"sec"}' +
      '],' +
      '"script":"mfc Ar1 ArFlow\nmfc Ar2 ArFlow\ndelay 120s\nloop N\ndeposit Co timeCo Home\ndeposit C timeC Home\nendloop"},' +
      '"outcome":{"result":"completed","dataFile":"missing.tsv","window":{"durationSec":3626.42},' +
      '"means":{"S_pm":0.004374,"S_G500#1":0.001975,"S_KCM91":36.94,' +
      '"MFC_N21":0,"MFC_Ar1":19.63,"MFC_Ar2":19.65,"MFC_N22":0,' +
      '"PSU_DC4001A_V":-0.1195,"PSU_DC4001A_I":50,' +
      '"PSU_G3F_B_V":367.0,"PSU_G3F_B_I":283.7,' +
      '"PSU_G3F_C_V":329.4,"PSU_G3F_C_I":48.99}}' +
      '}', Utf8NoBom);

    Rec := LoadAdsRecipeAuto(MultiPath);
    Assert.AreEqual('.depo.json', Rec.Format);
    Assert.AreEqual(2.0, Rec.PressureMTorr, 1.0e-6);
    Assert.AreEqual(20.0, Rec.MfcFlowsSccm[1], 1.0e-6);
    Assert.AreEqual(20.0, Rec.MfcFlowsSccm[2], 1.0e-6);
    Assert.AreEqual(120.0, Rec.WarmUpTimeSec, 1.0e-6);
    Assert.AreEqual<Integer>(20, Rec.LoopCount);
    Assert.IsTrue(Rec.TryGetMaterialDepositionTimeSec('Co', PerPeriod, TotalSec));
    Assert.AreEqual(42.0, PerPeriod, 1.0e-6);
    Assert.AreEqual(840.0, TotalSec, 1.0e-6);
    Assert.IsTrue(Rec.TryGetMaterialDepositionTimeSec('C', PerPeriod, TotalSec));
    Assert.AreEqual(108.0, PerPeriod, 1.0e-6);
    Assert.AreEqual(2160.0, TotalSec, 1.0e-6);

    Tel := LoadAdsTelemetryFile(MultiPath, gcrAuto, gcrAuto, 0.0, 'G3F_C');
    Assert.AreEqual('DEPO_JSON_2', Tel.Schema);
    Assert.AreEqual(1.975, Tel.ActiveMeanPressureMTorr, 1.0e-6);
    Assert.AreEqual(39.28, Tel.FlowArMeanSccm, 1.0e-6);
    Assert.AreEqual(3626.42, Tel.DurationSec, 1.0e-6);
    Assert.IsFalse(Tel.DcA.Active);
    Assert.IsTrue(Tel.G3fB.Active);
    Assert.AreEqual(0.2837, Tel.G3fB.MeanCurrentA, 1.0e-6);
    Assert.IsTrue(Tel.G3fC.Active);
    Assert.AreEqual(329.4, Tel.G3fC.MeanVoltageV, 1.0e-6);
    Assert.AreEqual(0.04899, Tel.G3fC.MeanCurrentA, 1.0e-6);
    Assert.AreEqual(329.4 * 0.04899, Tel.G3fC.MeanPowerW, 1.0e-6);
    Assert.IsTrue(ContainsNote(Tel.HygieneNotes, 'depo_json_snapshot_means'));

    RuPath := TPath.Combine(TempDir, 'ru_single.depo.json');
    TFile.WriteAllText(RuPath,
      '{' +
      '"kind":"deposition-snapshot","schema":2,' +
      '"sources":[{"flange":4,"material":"Ru","targetToSubstrateDistanceMm":120.0}],' +
      '"recipe":{"name":"PVD-Ru-1","params":[' +
      '{"name":"P","value":"2.0mT","units":"mTorr"},' +
      '{"name":"timeRu","value":"1800","units":"sec"}' +
      '],"script":"deposit Ru timeRu Home"},' +
      '"outcome":{"result":"completed","window":{"durationSec":1800.0},' +
      '"means":{"S_G500#1":0.00201,"MFC_Ar1":20.0,"MFC_Ar2":20.0,"PSU_G3F_B_V":298.5,"PSU_G3F_B_I":50.0}}' +
      '}', Utf8NoBom);
    Rec := LoadAdsDepoJsonRecipe(RuPath);
    Assert.AreEqual(120.0, Rec.StageHeightMm, 1.0e-6);
    Assert.AreEqual(1800.0, Rec.DepositionTimeSec, 1.0e-6);

    SiblingTsvPath := TPath.Combine(TempDir, 'sibling_run.tsv');
    TFile.WriteAllText(SiblingTsvPath,
      'Time'#9'Elapsed'#9'S_pm'#9'S_KCM91'#9'S_G500#1'#9'MFC_N21'#9'MFC_Ar1'#9'MFC_Ar2'#9'MFC_N22'#9'PSU_DC4001A_V'#9'PSU_DC4001A_I'#9'PSU_G3F_B_V'#9'PSU_G3F_B_I'#9'PSU_G3F_C_V'#9'PSU_G3F_C_I' + sLineBreak +
      'HH:mm:ss'#9's'#9'Torr'#9'C'#9'Torr'#9'sccm'#9'sccm'#9'sccm'#9'sccm'#9'V'#9'A'#9'V'#9'A'#9'V'#9'A' + sLineBreak +
      '10:00:00'#9'0.0'#9'1E-6'#9'25'#9'0.002'#9'0.0'#9'20.0'#9'20.0'#9'0.0'#9'0'#9'0'#9'301.0'#9'50.0'#9'0'#9'0' + sLineBreak +
      '10:00:01'#9'1.0'#9'1E-6'#9'25'#9'0.002'#9'0.0'#9'20.0'#9'20.0'#9'0.0'#9'0'#9'0'#9'301.0'#9'50.0'#9'0'#9'0' + sLineBreak,
      Utf8NoBom);
    SiblingPath := TPath.Combine(TempDir, 'with_sibling.depo.json');
    TFile.WriteAllText(SiblingPath,
      '{' +
      '"kind":"deposition-snapshot","schema":2,' +
      '"recipe":{"name":"RuSibling","params":[],"script":""},' +
      '"outcome":{"result":"completed","dataFile":"sibling_run.tsv","means":{}}' +
      '}', Utf8NoBom);
    Tel := LoadAdsTelemetryFile(SiblingPath, gcrAuto, gcrAuto, 0.0, 'G3F_B');
    Assert.IsTrue(ContainsNote(Tel.HygieneNotes, 'depo_json_loaded_sibling_tsv'));
    Assert.AreEqual(301.0, Tel.G3fB.MeanVoltageV, 1.0e-6);
    Assert.AreEqual(0.050, Tel.G3fB.MeanCurrentA, 1.0e-6);

    Ru2Path := TPath.Combine(TempDir, 'ru2_override.depo.json');
    TFile.WriteAllText(Ru2Path,
      '{' +
      '"kind":"deposition-snapshot","schema":2,' +
      '"sources":[{"flange":2,"material":"Ru","targetToSubstrateDistanceMm":80.9787}],' +
      '"recipe":{"name":"Ru pd and penumbra plan 1","params":[' +
      '{"name":"CleaningTime","value":"120","units":"sec"},' +
      '{"name":"P","value":"2mT","units":"mTorr"},' +
      '{"name":"Warmuptime","value":"1200","units":"s"},' +
      '{"name":"CurrentC","value":"300","units":"mA"},' +
      '{"name":"currentRu","value":"50","units":"mA"},' +
      '{"name":"timeRu","value":"1200","units":"s"}' +
      '],"script":"mfc Ar1 40\nmfc Ar2 40\ndeposit Ion $CleaningTime Home\nmfc Ar2 0\npwait pm 3mT 120\nset G3F_C Current currentRu\ndelay 180s\ndeposit Ru timeRu Home\nmfc Ar1 0\npwait 0mT 60"},' +
      '"outcome":{"result":"completed","dataFile":"not_present.tsv","window":{"durationSec":1821.31},' +
      '"means":{"S_G500#1":0.002484,"MFC_Ar1":35.47,"MFC_Ar2":4.461,"PSU_G3F_C_V":264.2,"PSU_G3F_C_I":38.13}}' +
      '}', Utf8NoBom);
    Rec := LoadAdsDepoJsonRecipe(Ru2Path);
    Assert.AreEqual(80.9787, Rec.StageHeightMm, 1.0e-6);
    Assert.AreEqual(3.0, Rec.PressureMTorr, 1.0e-6);
    Assert.AreEqual(180.0, Rec.WarmUpTimeSec, 1.0e-6);
    Assert.AreEqual(50.0, Rec.CurrentSetMa, 1.0e-6);
    Assert.AreEqual(1200.0, Rec.DepositionTimeSec, 1.0e-6);
    Assert.AreEqual(40.0, Rec.MfcFlowsSccm[1], 1.0e-6);
    Assert.AreEqual(0.0, Rec.MfcFlowsSccm[2], 1.0e-6);

    Tel := LoadAdsTelemetryFile(Ru2Path, gcrAuto, gcrAuto, 0.0, 'G3F_C');
    Assert.IsTrue(ContainsNote(Tel.HygieneNotes, 'depo_json_duty_undiluted'));
    Assert.AreEqual(3.0, Tel.ActiveMeanPressureMTorr, 1.0e-6);
    Assert.AreEqual(40.0, Tel.FlowArMeanSccm, 1.0e-6);
    Assert.AreEqual(0.050, Tel.G3fC.MeanCurrentA, 1.0e-6);
    Assert.AreEqual(1200.0, Tel.G3fC.ActiveDurationSec, 1.0e-6);
    Assert.AreEqual(264.2 / (38.13 / 50.0), Tel.G3fC.MeanVoltageV, 0.05);

    RealDir := 'D:\ResearchProjects\Sputter-Simulation\raw\ru_pd_penumbra_202612';
    RealRu1Path := TPath.Combine(RealDir, 'PVD-Ru-1_2026-12-21_18-12-44.depo.json');
    if FileExists(RealRu1Path) then
    begin
      Rec := LoadAdsDepoJsonRecipe(RealRu1Path);
      Assert.AreEqual(120.978, Rec.StageHeightMm, 1.0e-3);
      Assert.AreEqual(600.0, Rec.WarmUpTimeSec, 1.0e-6);
      Assert.AreEqual(50.0, Rec.CurrentSetMa, 1.0e-6);
      Assert.AreEqual(1800.0, Rec.DepositionTimeSec, 1.0e-6);
      Tel := LoadAdsTelemetryFile(RealRu1Path, gcrAuto, gcrAuto, Rec.WarmUpTimeSec, 'G3F_C');
      Assert.IsTrue(ContainsNote(Tel.HygieneNotes, 'depo_json_loaded_sibling_tsv'));
      Assert.AreEqual(2.0005, Tel.ActiveMeanPressureMTorr, 0.01);
      Assert.AreEqual(345.93, Tel.G3fC.MeanVoltageV, 0.5);
      Assert.AreEqual(0.050, Tel.G3fC.MeanCurrentA, 0.001);
      Assert.AreEqual(1832.2, Tel.G3fC.ActiveDurationSec, 2.0);
    end;
  finally
    Utf8NoBom.Free;
    if TDirectory.Exists(TempDir) then
      TDirectory.Delete(TempDir, True);
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TAdsTelemetryTests);

end.
