unit Test.CliPlan1;

interface

uses
  System.SysUtils, System.Classes, System.IOUtils, System.JSON, System.Math,
  DUnitX.TestFramework,
  PVDCalc.Types,
  PVDCalc.ProjectIO,
  PVDCalc.CliRunner;

type
  [TestFixture]
  TCliPlan1Tests = class
  private
    function RunCliCapture(const AArgs: TArray<string>;
      out AStdOut, AStdErr: string): Integer;
    function MakeWB4CMultilayerProject: TPvdProject;
    function MakeTiNitrideProject: TPvdProject;
    procedure VerifyLammpsBundleDir(const AOutDir: string; AMinImpacts: Integer);
  public
    [Test]
    procedure TestCliValidateAndCalcSiO2LvfPreset;
    [Test]
    procedure TestCliReactiveO2AndN2AndExportLammps;
    [Test]
    procedure TestCliHardeningAndProjectDirPathPrecedence;
  end;

implementation

function TCliPlan1Tests.RunCliCapture(const AArgs: TArray<string>;
  out AStdOut, AStdErr: string): Integer;
var
  OutMem, ErrMem: TMemoryStream;
  Bytes: TBytes;
begin
  OutMem := TMemoryStream.Create;
  ErrMem := TMemoryStream.Create;
  try
    Result := RunCli(AArgs, OutMem, ErrMem);
    SetLength(Bytes, OutMem.Size);
    if OutMem.Size > 0 then
    begin
      OutMem.Position := 0;
      OutMem.ReadBuffer(Bytes[0], OutMem.Size);
      AStdOut := TEncoding.UTF8.GetString(Bytes);
    end
    else
      AStdOut := '';

    SetLength(Bytes, ErrMem.Size);
    if ErrMem.Size > 0 then
    begin
      ErrMem.Position := 0;
      ErrMem.ReadBuffer(Bytes[0], ErrMem.Size);
      AStdErr := TEncoding.UTF8.GetString(Bytes);
    end
    else
      AStdErr := '';
  finally
    ErrMem.Free;
    OutMem.Free;
  end;
end;

function TCliPlan1Tests.MakeWB4CMultilayerProject: TPvdProject;
begin
  Result := CreateDefaultAdsC310Project;
  Result.Name := 'W_B4C_DC_B_Glass_Substrate';
  Result.Chamber.BladeEnabled := False;
  Result.SourceMode := srmCosputter;
  SetLength(Result.Sources, 2);

  Result.Sources[0].Name := 'DC_B_W';
  Result.Sources[0].Kind := pskMagnetron;
  Result.Sources[0].MaterialSymbol := 'W';
  Result.Sources[0].Pose.Kind := pskMagnetron;
  Result.Sources[0].Pose.CenterXMm := -30.0;
  Result.Sources[0].Pose.CenterYMm := 0.0;
  Result.Sources[0].Pose.LiftZMm := 100.0;
  Result.Sources[0].Pose.TiltThetaRad := 0.15;
  Result.Sources[0].Pose.TiltPhiRad := 0.0;
  Result.Sources[0].Pose.TargetRadiusMm := 50.8;
  Result.Sources[0].UseImportedBField := False;
  Result.Sources[0].RacetrackR0Mm := 30.0;
  Result.Sources[0].RacetrackSigmaRMm := 7.0;
  Result.Sources[0].IonCurrentA := 0.5;
  Result.Sources[0].DischargePowerW := 230.0;
  Result.Sources[0].NegIonYieldOverride := -1.0;

  Result.Sources[1].Name := 'DC_B_B4C';
  Result.Sources[1].Kind := pskMagnetron;
  Result.Sources[1].MaterialSymbol := 'B4C';
  Result.Sources[1].Pose.Kind := pskMagnetron;
  Result.Sources[1].Pose.CenterXMm := 30.0;
  Result.Sources[1].Pose.CenterYMm := 0.0;
  Result.Sources[1].Pose.LiftZMm := 100.0;
  Result.Sources[1].Pose.TiltThetaRad := 0.15;
  Result.Sources[1].Pose.TiltPhiRad := Pi;
  Result.Sources[1].Pose.TargetRadiusMm := 50.8;
  Result.Sources[1].UseImportedBField := False;
  Result.Sources[1].RacetrackR0Mm := 30.0;
  Result.Sources[1].RacetrackSigmaRMm := 7.0;
  Result.Sources[1].IonCurrentA := 0.6;
  Result.Sources[1].DischargePowerW := 330.0;
  Result.Sources[1].NegIonYieldOverride := -1.0;

  Result.Gas.PressureArMTorr := 1.5;
  Result.Gas.PressureO2MTorr := 0.0;
  Result.Gas.PressureN2MTorr := 0.0;
  Result.Gas.FlowO2Sccm := 0.0;
  Result.Gas.FlowN2Sccm := 0.0;

  Result.Reactive.Enabled := False;
  Result.Substrate.IsInsulating := True;
  Result.Substrate.BiasMode := bmFloating;
  Result.Simulation.RecordBladePackets := False;
  Result.Simulation.UseTimeSlicedBlade := False;
  Result.Simulation.NumParticles := 100000;
  Result.Simulation.Seed := 101;
end;

function TCliPlan1Tests.MakeTiNitrideProject: TPvdProject;
begin
  Result := CreateDefaultAdsC310Project;
  Result.Name := 'TiN_Reactive_N2';
  Result.Chamber.BladeEnabled := False;
  Result.SourceMode := srmSequential;
  SetLength(Result.Sources, 1);

  Result.Sources[0].Name := 'DC_B_Ti';
  Result.Sources[0].Kind := pskMagnetron;
  Result.Sources[0].MaterialSymbol := 'Ti';
  Result.Sources[0].Pose.Kind := pskMagnetron;
  Result.Sources[0].Pose.CenterXMm := 0.0;
  Result.Sources[0].Pose.CenterYMm := 0.0;
  Result.Sources[0].Pose.LiftZMm := 100.0;
  Result.Sources[0].Pose.TiltThetaRad := 0.0;
  Result.Sources[0].Pose.TiltPhiRad := 0.0;
  Result.Sources[0].Pose.TargetRadiusMm := 50.8;
  Result.Sources[0].UseImportedBField := False;
  Result.Sources[0].RacetrackR0Mm := 30.0;
  Result.Sources[0].RacetrackSigmaRMm := 7.0;
  Result.Sources[0].IonCurrentA := 0.65;
  Result.Sources[0].DischargePowerW := 300.0;
  Result.Sources[0].NegIonYieldOverride := -1.0;

  Result.Gas.PressureArMTorr := 2.0;
  Result.Gas.PressureO2MTorr := 0.0;
  Result.Gas.PressureN2MTorr := 0.5;
  Result.Gas.FlowO2Sccm := 0.0;
  Result.Gas.FlowN2Sccm := 12.0;

  Result.Reactive.Enabled := True;
  Result.Reactive.InitThetaO := 0.0;
  Result.Reactive.InitThetaN := 0.5;
  Result.Reactive.AlphaTargetO2 := -1.0;
  Result.Reactive.AlphaWallO2 := -1.0;
  Result.Reactive.AlphaTargetN2 := -1.0;
  Result.Reactive.AlphaWallN2 := -1.0;

  Result.Substrate.IsInsulating := False;
  Result.Substrate.BiasMode := bmDC;
  Result.Substrate.BiasV := -60.0;
  Result.Simulation.RecordBladePackets := False;
  Result.Simulation.UseTimeSlicedBlade := False;
  Result.Simulation.NumParticles := 100000;
  Result.Simulation.Seed := 202;
end;

procedure TCliPlan1Tests.VerifyLammpsBundleDir(const AOutDir: string;
  AMinImpacts: Integer);
var
  DepositPath, SchedulePath, SummaryPath: string;
  Ead3DFiles, Lines: TArray<string>;
  DataRows, I: Integer;
  JsonVal: TJSONValue;
  SummaryObj, ExportObj: TJSONObject;
  DepositText: string;
begin
  DepositPath := TPath.Combine(AOutDir, 'deposit_stream.in');
  SchedulePath := TPath.Combine(AOutDir, 'impacts_schedule.dat');
  SummaryPath := TPath.Combine(AOutDir, 'arrival_summary.json');

  Assert.IsTrue(TFile.Exists(DepositPath), 'Missing deposit_stream.in in ' + AOutDir);
  Assert.IsTrue(TFile.Exists(SchedulePath), 'Missing impacts_schedule.dat in ' + AOutDir);
  Assert.IsTrue(TFile.Exists(SummaryPath), 'Missing arrival_summary.json in ' + AOutDir);

  Ead3DFiles := TDirectory.GetFiles(AOutDir, 'ead3d_*.dat');
  Assert.IsTrue(Length(Ead3DFiles) > 0, 'No ead3d_*.dat files found in ' + AOutDir);
  for I := 0 to High(Ead3DFiles) do
    Assert.IsTrue(TFile.GetSize(Ead3DFiles[I]) > 0, 'Empty EAD3D file: ' + Ead3DFiles[I]);

  DepositText := TFile.ReadAllText(DepositPath, TEncoding.UTF8);
  Assert.IsTrue(Pos('variable ', DepositText) > 0, 'deposit_stream.in missing variable declarations');
  Assert.IsTrue(Pos('#var--->', DepositText) > 0, 'deposit_stream.in missing #var---> block');

  Lines := TFile.ReadAllLines(SchedulePath, TEncoding.UTF8);
  DataRows := 0;
  for I := 0 to High(Lines) do
    if (Trim(Lines[I]) <> '') and (not Lines[I].StartsWith('#')) then
      Inc(DataRows);
  Assert.IsTrue(DataRows >= AMinImpacts,
    Format('Expected at least %d impact rows, got %d', [AMinImpacts, DataRows]));

  JsonVal := TJSONObject.ParseJSONValue(TFile.ReadAllText(SummaryPath, TEncoding.UTF8));
  try
    Assert.IsNotNull(JsonVal, 'arrival_summary.json is not valid JSON');
    Assert.IsTrue(JsonVal is TJSONObject, 'arrival_summary.json root must be JSON object');
    SummaryObj := TJSONObject(JsonVal);
    ExportObj := SummaryObj.GetValue<TJSONObject>('export', nil);
    Assert.IsNotNull(ExportObj, 'arrival_summary.json missing export object');
    Assert.IsTrue(ExportObj.GetValue<Integer>('exported_rows', 0) >= AMinImpacts,
      'arrival_summary.json export.exported_rows below minimum');
  finally
    JsonVal.Free;
  end;
end;

procedure TCliPlan1Tests.TestCliValidateAndCalcSiO2LvfPreset;
var
  DefaultPvdxPath, TempRoot, BadPvdxPath, CalcOutDir: string;
  StdOut, StdErr: string;
  Code: Integer;
  BadProj: TPvdProject;
  ThickPath, RampPath, SummaryPath: string;
  CsvLines, Cols: TArray<string>;
  JsonVal: TJSONValue;
  SummaryObj, SheathObj, BergObj: TJSONObject;
  SpeciesArr: TJSONArray;
  MeanThickA, MaxThickA, VpV, SurfV, IonRatio, ElecHeat, BergVd: Double;
begin
  DefaultPvdxPath := ResolveDataFilePath('default_ads_c310.pvdx');
  Assert.IsTrue(TFile.Exists(DefaultPvdxPath), 'Missing default_ads_c310.pvdx');

  TempRoot := TPath.Combine(TPath.GetTempPath, 'PVDCalcCliTest_' + TGuid.NewGuid.ToString);
  TDirectory.CreateDirectory(TempRoot);
  try
    Code := RunCliCapture(['--help'], StdOut, StdErr);
    Assert.AreEqual(0, Code, 'Expected --help to return 0');
    Assert.IsTrue(Pos('validate', LowerCase(StdOut)) > 0, 'Help output missing validate command');

    Code := RunCliCapture(['unknown-subcommand'], StdOut, StdErr);
    Assert.AreEqual(1, Code, 'Expected unknown subcommand to return 1');

    Code := RunCliCapture(['validate', DefaultPvdxPath], StdOut, StdErr);
    Assert.AreEqual(0, Code, 'Expected validate on default preset to return 0; stderr=' + StdErr);
    Assert.IsTrue(Pos('true', LowerCase(StdOut)) > 0, 'validate output missing true');

    BadProj := LoadProjectFromFile(DefaultPvdxPath);
    BadProj.Sources[0].Kind := pskEvaporator;
    BadProj.Sources[0].Pose.Kind := pskEvaporator;
    BadPvdxPath := TPath.Combine(TempRoot, 'evap_invalid.pvdx');
    SaveProjectToFile(BadProj, BadPvdxPath);

    Code := RunCliCapture(['validate', BadPvdxPath], StdOut, StdErr);
    Assert.IsTrue(Code <> 0, 'Expected validate on evaporator project to fail non-zero');
    Assert.IsTrue((Pos('source_kind_not_implemented', StdOut + StdErr) > 0),
      'Expected source_kind_not_implemented error for evaporator project');

    CalcOutDir := TPath.Combine(TempRoot, 'calc_sio2_lvf');
    Code := RunCliCapture(['calc', DefaultPvdxPath, '--particles', '100000', '--out', CalcOutDir],
      StdOut, StdErr);
    Assert.AreEqual(0, Code, 'Expected calc on default preset to return 0; stderr=' + StdErr);

    ThickPath := TPath.Combine(CalcOutDir, 'thickness_map_A.csv');
    RampPath := TPath.Combine(CalcOutDir, 'blade_ramp_thickness_A.csv');
    SummaryPath := TPath.Combine(CalcOutDir, 'summary.json');

    Assert.IsTrue(TFile.Exists(ThickPath), 'Missing thickness_map_A.csv');
    Assert.IsTrue(TFile.Exists(RampPath), 'Missing blade_ramp_thickness_A.csv');
    Assert.IsTrue(TFile.Exists(SummaryPath), 'Missing summary.json');

    CsvLines := TFile.ReadAllLines(ThickPath, TEncoding.UTF8);
    Assert.AreEqual<Integer>(72, Length(CsvLines), 'Expected 72 rows in thickness_map_A.csv');
    Cols := CsvLines[0].Split([',']);
    Assert.AreEqual<Integer>(40, Length(Cols), 'Expected 40 columns in thickness_map_A.csv');

    JsonVal := TJSONObject.ParseJSONValue(TFile.ReadAllText(SummaryPath, TEncoding.UTF8));
    try
      Assert.IsNotNull(JsonVal, 'summary.json is not valid JSON');
      Assert.IsTrue(JsonVal is TJSONObject, 'summary.json root must be a JSON object');
      SummaryObj := TJSONObject(JsonVal);

      MeanThickA := SummaryObj.GetValue<Double>('mean_thickness_A', 0.0);
      MaxThickA := SummaryObj.GetValue<Double>('max_thickness_A', 0.0);
      Assert.IsTrue(MeanThickA > 0.0, 'mean_thickness_A must be positive');
      Assert.IsTrue(MaxThickA >= MeanThickA, 'max_thickness_A must be >= mean_thickness_A');

      SpeciesArr := SummaryObj.GetValue<TJSONArray>('species_fluxes', nil);
      Assert.IsNotNull(SpeciesArr, 'summary.json missing species_fluxes');
      Assert.IsTrue(SpeciesArr.Count > 0, 'species_fluxes must not be empty');

      SheathObj := SummaryObj.GetValue<TJSONObject>('sheath', nil);
      Assert.IsNotNull(SheathObj, 'summary.json missing sheath object');
      VpV := SheathObj.GetValue<Double>('effective_Vp_V', NaN);
      SurfV := SheathObj.GetValue<Double>('effective_surf_V', NaN);
      IonRatio := SheathObj.GetValue<Double>('ion_to_neutral_ratio', NaN);
      ElecHeat := SheathObj.GetValue<Double>('electron_heating_Wcm2', NaN);
      Assert.IsFalse(IsNan(VpV), 'sheath.effective_Vp_V is NaN');
      Assert.IsFalse(IsNan(SurfV), 'sheath.effective_surf_V is NaN');
      Assert.IsFalse(IsNan(IonRatio), 'sheath.ion_to_neutral_ratio is NaN');
      Assert.IsFalse(IsNan(ElecHeat), 'sheath.electron_heating_Wcm2 is NaN');
      Assert.IsNotNull(SheathObj.GetValue<TJSONArray>('diagnostic_flags', nil),
        'sheath.diagnostic_flags missing');

      BergObj := SummaryObj.GetValue<TJSONObject>('berg', nil);
      Assert.IsNotNull(BergObj, 'summary.json missing berg object');
      BergVd := BergObj.GetValue<Double>('V_d', 0.0);
      Assert.IsTrue(BergVd > 0.0, 'berg.V_d must be positive');
      Assert.IsTrue(BergObj.GetValue<Double>('theta_t_O', -1.0) >= 0.0, 'berg.theta_t_O missing');
      Assert.IsTrue(BergObj.GetValue<Double>('theta_t_N', -1.0) >= 0.0, 'berg.theta_t_N missing');
    finally
      JsonVal.Free;
    end;
  finally
    if TDirectory.Exists(TempRoot) then
      TDirectory.Delete(TempRoot, True);
  end;
end;

procedure TCliPlan1Tests.TestCliReactiveO2AndN2AndExportLammps;
const
  EXPECTED_CSV_HEADER =
    'direction,flow_sccm,theta_t_O,theta_t_N,theta_w_O,theta_w_N,p_O2_Pa,p_N2_Pa,V_discharge_V,residual_norm';
var
  DefaultPvdxPath, TempRoot: string;
  O2CsvPath, N2CsvPath, WB4CPvdxPath, TiN2PvdxPath: string;
  WB4COutDir, TiN2OutDir: string;
  StdOut, StdErr: string;
  Code, I, UpCount, DownCount: Integer;
  Lines: TArray<string>;
  WB4CProj, TiN2Proj: TPvdProject;
begin
  DefaultPvdxPath := ResolveDataFilePath('default_ads_c310.pvdx');
  Assert.IsTrue(TFile.Exists(DefaultPvdxPath), 'Missing default_ads_c310.pvdx');

  TempRoot := TPath.Combine(TPath.GetTempPath, 'PVDCalcCliTest2_' + TGuid.NewGuid.ToString);
  TDirectory.CreateDirectory(TempRoot);
  try
    O2CsvPath := TPath.Combine(TempRoot, 'reactive_o2.csv');
    Code := RunCliCapture(
      ['reactive', DefaultPvdxPath, '--gas', 'O2', '--max-sccm', '20', '--steps', '20', '--out', O2CsvPath],
      StdOut, StdErr);
    Assert.AreEqual(0, Code, 'Expected reactive O2 sweep to return 0; stderr=' + StdErr);
    Assert.IsTrue(TFile.Exists(O2CsvPath), 'Missing O2 reactive CSV');
    Lines := TFile.ReadAllLines(O2CsvPath, TEncoding.UTF8);
    Assert.IsTrue(Length(Lines) >= 43, 'Expected header + 42 sweep rows in O2 CSV');
    Assert.AreEqual(EXPECTED_CSV_HEADER, Lines[0]);
    UpCount := 0;
    DownCount := 0;
    for I := 1 to High(Lines) do
    begin
      if Lines[I].StartsWith('up,') then Inc(UpCount);
      if Lines[I].StartsWith('down,') then Inc(DownCount);
    end;
    Assert.IsTrue(UpCount >= 21, 'Expected >= 21 up rows in O2 CSV');
    Assert.IsTrue(DownCount >= 21, 'Expected >= 21 down rows in O2 CSV');

    TiN2Proj := MakeTiNitrideProject;
    TiN2PvdxPath := TPath.Combine(TempRoot, 'ti_n2.pvdx');
    SaveProjectToFile(TiN2Proj, TiN2PvdxPath);

    N2CsvPath := TPath.Combine(TempRoot, 'reactive_n2.csv');
    Code := RunCliCapture(
      ['reactive', TiN2PvdxPath, '--gas', 'N2', '--max-sccm', '20', '--steps', '20', '--out', N2CsvPath],
      StdOut, StdErr);
    Assert.AreEqual(0, Code, 'Expected reactive N2 sweep to return 0; stderr=' + StdErr);
    Assert.IsTrue(TFile.Exists(N2CsvPath), 'Missing N2 reactive CSV');
    Lines := TFile.ReadAllLines(N2CsvPath, TEncoding.UTF8);
    Assert.IsTrue(Length(Lines) >= 43, 'Expected header + 42 sweep rows in N2 CSV');
    Assert.AreEqual(EXPECTED_CSV_HEADER, Lines[0]);
    UpCount := 0;
    DownCount := 0;
    for I := 1 to High(Lines) do
    begin
      if Lines[I].StartsWith('up,') then Inc(UpCount);
      if Lines[I].StartsWith('down,') then Inc(DownCount);
    end;
    Assert.IsTrue(UpCount >= 21, 'Expected >= 21 up rows in N2 CSV');
    Assert.IsTrue(DownCount >= 21, 'Expected >= 21 down rows in N2 CSV');

    WB4CProj := MakeWB4CMultilayerProject;
    WB4CPvdxPath := TPath.Combine(TempRoot, 'w_b4c.pvdx');
    SaveProjectToFile(WB4CProj, WB4CPvdxPath);

    WB4COutDir := TPath.Combine(TempRoot, 'lammps_w_b4c');
    Code := RunCliCapture(
      ['export-lammps', WB4CPvdxPath, '--particles', '100000', '--impacts', '1000', '--out', WB4COutDir],
      StdOut, StdErr);
    Assert.AreEqual(0, Code, 'Expected export-lammps on W/B4C to return 0; stderr=' + StdErr);
    VerifyLammpsBundleDir(WB4COutDir, 1000);

    TiN2OutDir := TPath.Combine(TempRoot, 'lammps_ti_n2');
    Code := RunCliCapture(
      ['export-lammps', TiN2PvdxPath, '--particles', '100000', '--impacts', '1000', '--out', TiN2OutDir],
      StdOut, StdErr);
    Assert.AreEqual(0, Code, 'Expected export-lammps on Ti+N2 to return 0; stderr=' + StdErr);
    VerifyLammpsBundleDir(TiN2OutDir, 1000);
  finally
    if TDirectory.Exists(TempRoot) then
      TDirectory.Delete(TempRoot, True);
  end;
end;

procedure TCliPlan1Tests.TestCliHardeningAndProjectDirPathPrecedence;
var
  DefaultPvdxPath, TempRoot, CwdDir, ProjDir, OutDir, CsvPath, PvdxPath, OldDir: string;
  StdOut, StdErr: string;
  Code: Integer;
  Proj: TPvdProject;
begin
  DefaultPvdxPath := ResolveDataFilePath('default_ads_c310.pvdx');
  Assert.IsTrue(TFile.Exists(DefaultPvdxPath));

  TempRoot := TPath.Combine(TPath.GetTempPath, 'PVDCalcCliHardening_' + TGuid.NewGuid.ToString);
  CwdDir := TPath.Combine(TempRoot, 'cwd_dir');
  ProjDir := TPath.Combine(TempRoot, 'proj_dir');
  OutDir := TPath.Combine(TempRoot, 'calc_out');
  TDirectory.CreateDirectory(CwdDir);
  TDirectory.CreateDirectory(ProjDir);
  try
    Code := RunCliCapture(['validate', DefaultPvdxPath, 'unexpected_extra_arg'], StdOut, StdErr);
    Assert.AreEqual(1, Code, 'validate must reject unexpected trailing arguments with exit 1');

    CsvPath := TPath.Combine(TempRoot, 'bad_reactive.csv');
    Code := RunCliCapture(
      ['reactive', DefaultPvdxPath, '--gas', 'O2', '--max-sccm', 'NaN', '--out', CsvPath],
      StdOut, StdErr);
    Assert.AreEqual(1, Code, 'reactive --max-sccm NaN must return exit 1');

    Code := RunCliCapture(
      ['reactive', DefaultPvdxPath, '--gas', 'O2', '--max-sccm', 'INF', '--out', CsvPath],
      StdOut, StdErr);
    Assert.AreEqual(1, Code, 'reactive --max-sccm INF must return exit 1');

    TFile.WriteAllText(TPath.Combine(CwdDir, 'bfield.csv'),
      'not_valid_csv_header' + sLineBreak + 'bad,data' + sLineBreak, TEncoding.UTF8);
    TFile.WriteAllText(TPath.Combine(ProjDir, 'bfield.csv'),
      'r_mm,Br_mT,Bz_mT' + sLineBreak +
      '0.0,0.0,45.0' + sLineBreak +
      '15.0,18.0,20.0' + sLineBreak +
      '30.0,32.0,0.0' + sLineBreak +
      '45.0,12.0,-30.0' + sLineBreak +
      '50.8,2.0,-40.0' + sLineBreak, TEncoding.UTF8);

    Proj := CreateDefaultAdsC310Project;
    Proj.Chamber.BladeEnabled := False;
    Proj.Simulation.RecordBladePackets := False;
    Proj.Simulation.UseTimeSlicedBlade := False;
    Proj.Sources[0].UseImportedBField := True;
    Proj.Sources[0].BFieldCsvPath := 'bfield.csv';
    PvdxPath := TPath.Combine(ProjDir, 'imported_bfield.pvdx');
    SaveProjectToFile(Proj, PvdxPath);

    OldDir := GetCurrentDir;
    try
      SetCurrentDir(CwdDir);
      Code := RunCliCapture(['calc', PvdxPath, '--particles', '5000', '--out', OutDir],
        StdOut, StdErr);
      Assert.AreEqual(0, Code,
        'calc must resolve relative b_field_csv_path from project directory before CWD; stderr=' + StdErr);
    finally
      SetCurrentDir(OldDir);
    end;
  finally
    if TDirectory.Exists(TempRoot) then
      TDirectory.Delete(TempRoot, True);
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TCliPlan1Tests);

end.
