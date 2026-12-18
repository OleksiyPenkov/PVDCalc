unit Test.CliPlan2;

interface

uses
  System.SysUtils, System.Classes, System.IOUtils, System.JSON, System.Math,
  DUnitX.TestFramework,
  PVDCalc.Types,
  PVDCalc.Materials,
  PVDCalc.BergReactive,
  PVDCalc.TargetBCA,
  PVDCalc.Geometry,
  PVDCalc.TransportMC,
  PVDCalc.GpuTransport,
  PVDCalc.ProjectIO,
  PVDCalc.CliRunner;

type
  [TestFixture]
  TCliPlan2Tests = class
  private
    function RunCliCapture(const AArgs: TArray<string>;
      out AStdOut, AStdErr: string): Integer;
    function SampleCenterlineAtX(const ARes: TTransportResult;
      AWidthXMm, AWidthYMm, AXMm: Double): Double;
    procedure WriteProfilm1D(const APath: string;
      const AXMm, AThickA: TArray<Double>);
  public
    [Test]
    procedure TestCliFitAndValidateInvertedBounds;
    [Test]
    procedure TestCliOptimizeBladeRampAndProcessSetpoints;
    [Test]
    procedure TestCliCalcGpuFlag;
  end;

implementation

function TCliPlan2Tests.RunCliCapture(const AArgs: TArray<string>;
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

function TCliPlan2Tests.SampleCenterlineAtX(const ARes: TTransportResult;
  AWidthXMm, AWidthYMm, AXMm: Double): Double;
var
  Fx, Fy, Tx, Ty, V00, V10, V01, V11: Double;
  X0, Y0, X1, Y1: Integer;
begin
  Fx := (AXMm + 0.5 * AWidthXMm) * (ARes.GridNx / AWidthXMm) - 0.5;
  Fy := (0.0 + 0.5 * AWidthYMm) * (ARes.GridNy / AWidthYMm) - 0.5;
  X0 := Floor(Fx);
  Y0 := Floor(Fy);
  Tx := Fx - X0;
  Ty := Fy - Y0;
  if X0 < 0 then begin X0 := 0; Tx := 0.0; end
  else if X0 >= ARes.GridNx - 1 then begin X0 := ARes.GridNx - 1; Tx := 0.0; end;
  if Y0 < 0 then begin Y0 := 0; Ty := 0.0; end
  else if Y0 >= ARes.GridNy - 1 then begin Y0 := ARes.GridNy - 1; Ty := 0.0; end;
  X1 := Min(ARes.GridNx - 1, X0 + 1);
  Y1 := Min(ARes.GridNy - 1, Y0 + 1);

  V00 := ARes.ThicknessAngstrom[Y0 * ARes.GridNx + X0];
  V10 := ARes.ThicknessAngstrom[Y0 * ARes.GridNx + X1];
  V01 := ARes.ThicknessAngstrom[Y1 * ARes.GridNx + X0];
  V11 := ARes.ThicknessAngstrom[Y1 * ARes.GridNx + X1];

  Result := (1.0 - Ty) * ((1.0 - Tx) * V00 + Tx * V10) +
            Ty * ((1.0 - Tx) * V01 + Tx * V11);
end;

procedure TCliPlan2Tests.WriteProfilm1D(const APath: string;
  const AXMm, AThickA: TArray<Double>);
var
  SB: TStringBuilder;
  InvFS: TFormatSettings;
  I: Integer;
  Utf8NoBom: TUTF8Encoding;
begin
  InvFS := TFormatSettings.Invariant;
  SB := TStringBuilder.Create;
  Utf8NoBom := TUTF8Encoding.Create(False);
  try
    SB.AppendLine('X Unit: mm');
    SB.AppendLine('Z Unit: A');
    SB.AppendLine('X(mm),Thickness(A)');
    for I := 0 to High(AXMm) do
      SB.AppendLine(Format('%.6f,%.6f', [AXMm[I], AThickA[I]], InvFS));
    TFile.WriteAllText(APath, SB.ToString, Utf8NoBom);
  finally
    Utf8NoBom.Free;
    SB.Free;
  end;
end;

procedure TCliPlan2Tests.TestCliFitAndValidateInvertedBounds;
var
  DefaultPvdxPath, TempRoot, BadProjPath, GoodProjPath, ProfPath, FitOutDir: string;
  CalProjPath, ReportPath, ResidualsPath: string;
  StdOut, StdErr: string;
  Code, K: Integer;
  BadProj, GoodProj: TPvdProject;
  MatLib: TMaterialLibrary;
  WMat: TMaterialEntry;
  Cfg: TTransportConfig;
  TrRes: TTransportResult;
  XMm, ThickA: TArray<Double>;
  JsonVal: TJSONValue;
  ReportObj: TJSONObject;
  BestChi2: Double;
  DeviceUsed: string;
  ResidualLines: TArray<string>;
begin
  DefaultPvdxPath := ResolveDataFilePath('default_ads_c310.pvdx');
  Assert.IsTrue(TFile.Exists(DefaultPvdxPath), 'Missing default_ads_c310.pvdx');

  TempRoot := TPath.Combine(TPath.GetTempPath, 'PVDCalcCliPlan2Fit_' + TGuid.NewGuid.ToString);
  TDirectory.CreateDirectory(TempRoot);
  try
    BadProj := LoadProjectFromFile(DefaultPvdxPath);
    SetLength(BadProj.FitBounds, 1);
    BadProj.FitBounds[0].Param := fpRacetrackR0;
    BadProj.FitBounds[0].SourceIndex := 0;
    BadProj.FitBounds[0].Enabled := True;
    BadProj.FitBounds[0].MinVal := 38.0;
    BadProj.FitBounds[0].MaxVal := 22.0;
    BadProj.FitBounds[0].InitVal := 30.0;
    BadProjPath := TPath.Combine(TempRoot, 'bad_inverted.pvdx');
    SaveProjectToFile(BadProj, BadProjPath);

    Code := RunCliCapture(['validate', BadProjPath], StdOut, StdErr);
    Assert.AreEqual(2, Code, 'validate with inverted fit_bounds must return exit code 2');
    Assert.IsTrue(Pos('inverted', LowerCase(StdOut + StdErr)) > 0,
      'validate error must mention inverted range');

    BadProj := LoadProjectFromFile(DefaultPvdxPath);
    SetLength(BadProj.FitBounds, 1);
    BadProj.FitBounds[0].Param := fpRacetrackR0;
    BadProj.FitBounds[0].SourceIndex := 0;
    BadProj.FitBounds[0].Enabled := True;
    BadProj.FitBounds[0].MinVal := 20.0;
    BadProj.FitBounds[0].MaxVal := 40.0;
    BadProj.FitBounds[0].InitVal := 30.0;
    BadProjPath := TPath.Combine(TempRoot, 'no_datasets_fit.pvdx');
    SaveProjectToFile(BadProj, BadProjPath);
    Code := RunCliCapture(['fit', BadProjPath, '--out', TPath.Combine(TempRoot, 'fit_err_out')], StdOut, StdErr);
    Assert.AreEqual(2, Code, 'fit raising EPvdOptimizeError must return exit code 2');

    MatLib := TMaterialLibrary.Create;
    try
      MatLib.LoadFromFile(ResolveDataFilePath('materials.json'));
      Assert.IsTrue(MatLib.FindBySymbol('W', WMat));
    finally
      MatLib.Free;
    end;

    GoodProj := LoadProjectFromFile(DefaultPvdxPath);
    GoodProj.Name := 'CLI_Fit_Synthetic_W';
    GoodProj.Chamber.BladeEnabled := False;
    GoodProj.Chamber.SubstrateWidthXMm := 80.0;
    GoodProj.Chamber.SubstrateWidthYMm := 80.0;
    GoodProj.Chamber.HolderAreaMm2 := 6400.0;
    GoodProj.Sources[0].MaterialSymbol := 'W';
    GoodProj.Sources[0].RacetrackR0Mm := 30.0;
    GoodProj.Sources[0].RacetrackSigmaRMm := 7.0;
    GoodProj.Sources[0].IonCurrentA := 1.0;
    GoodProj.Sources[0].DischargePowerW := WMat.MetallicVoltageV;
    GoodProj.Gas.PressureArMTorr := 3.0;
    GoodProj.Gas.PressureO2MTorr := 0.0;
    GoodProj.Gas.PressureN2MTorr := 0.0;
    GoodProj.Gas.FlowO2Sccm := 0.0;
    GoodProj.Gas.FlowN2Sccm := 0.0;
    GoodProj.Reactive.Enabled := False;
    GoodProj.Substrate.WidthXMm := 80.0;
    GoodProj.Substrate.WidthYMm := 80.0;
    GoodProj.Substrate.HolderAreaMm2 := 6400.0;
    GoodProj.Substrate.Motion := smRotate;
    GoodProj.Substrate.IncludeResputtering := False;
    GoodProj.Substrate.IncludeIonBiasResputtering := False;
    GoodProj.MdProbes := nil;
    GoodProj.BladeTrajectory.TimesSec := nil;
    GoodProj.BladeTrajectory.BladePosXMm := nil;
    GoodProj.Simulation.GridNx := 24;
    GoodProj.Simulation.GridNy := 24;
    GoodProj.Simulation.RecordBladePackets := False;
    GoodProj.Simulation.UseTimeSlicedBlade := False;
    GoodProj.Simulation.DepositionTimeSec := 100.0;
    GoodProj.Simulation.UseGPU := False;

    Cfg := Default(TTransportConfig);
    Cfg.Geometry := GoodProj.Chamber;
    Cfg.SourceMode := srmSequential;
    SetLength(Cfg.Sources, 1);
    Cfg.Sources[0].Pose := GoodProj.Sources[0].Pose;
    Cfg.Sources[0].Material := WMat;
    Cfg.Sources[0].Racetrack := CreateGaussianRacetrack(50.8, 30.0, 7.0);
    Cfg.Sources[0].IonCurrentA := 1.0;
    Cfg.Sources[0].BergState.DischargeVoltageV := WMat.MetallicVoltageV;
    Cfg.Sources[0].BergState.EffectiveGammaSEE := WMat.GammaSEE;
    Cfg.Sources[0].BergState.EffectiveMetalYield := WMat.MetallicYieldAt500eV;
    Cfg.Sources[0].NegIonYieldOverride := -1.0;
    Cfg.SubstrateMotion := smRotate;
    Cfg.PressureArPa := MTorrToPa(3.0);
    Cfg.GasTempK := 300.0;
    Cfg.RarefactionAlpha := GoodProj.Gas.RarefactionAlpha;
    Cfg.Potential := pmZBL;
    Cfg.ChiMinDeg := 0.5;
    Cfg.GridNx := 24;
    Cfg.GridNy := 24;
    Cfg.NumParticles := 40000;
    Cfg.DepositionTimeSec := 100.0;
    Cfg.Seed := 42;
    TrRes := RunTransportMC(Cfg);

    SetLength(XMm, 17);
    SetLength(ThickA, 17);
    for K := 0 to 16 do
    begin
      XMm[K] := -32.0 + 4.0 * K;
      ThickA[K] := SampleCenterlineAtX(TrRes, 80.0, 80.0, XMm[K]);
    end;
    ProfPath := TPath.Combine(TempRoot, 'w_profile.csv');
    WriteProfilm1D(ProfPath, XMm, ThickA);

    SetLength(GoodProj.CalibrationDatasets, 1);
    GoodProj.CalibrationDatasets[0] := Default(TCalibrationDatasetSpec);
    GoodProj.CalibrationDatasets[0].Name := 'W,profile';
    GoodProj.CalibrationDatasets[0].Kind := cdkProfilmProfile;
    GoodProj.CalibrationDatasets[0].Enabled := True;
    GoodProj.CalibrationDatasets[0].Weight := 1.0;
    GoodProj.CalibrationDatasets[0].FilePath := 'w_profile.csv';

    GoodProj.Sources[0].RacetrackR0Mm := 25.0;
    SetLength(GoodProj.FitBounds, 1);
    GoodProj.FitBounds[0].Param := fpRacetrackR0;
    GoodProj.FitBounds[0].SourceIndex := 0;
    GoodProj.FitBounds[0].Enabled := True;
    GoodProj.FitBounds[0].MinVal := 20.0;
    GoodProj.FitBounds[0].MaxVal := 40.0;
    GoodProj.FitBounds[0].InitVal := 25.0;

    GoodProjPath := TPath.Combine(TempRoot, 'good_fit.pvdx');
    SaveProjectToFile(GoodProj, GoodProjPath);

    FitOutDir := TPath.Combine(TempRoot, 'fit_out');
    Code := RunCliCapture(
      ['fit', GoodProjPath, '--pop', '16', '--iters', '12', '--particles', '20000', '--out', FitOutDir],
      StdOut, StdErr);
    Assert.AreEqual(0, Code, 'fit command failed with stderr=' + StdErr);

    CalProjPath := TPath.Combine(FitOutDir, 'calibrated_project.pvdx');
    ReportPath := TPath.Combine(FitOutDir, 'fit_report.json');
    ResidualsPath := TPath.Combine(FitOutDir, 'residuals.csv');
    Assert.IsTrue(TFile.Exists(CalProjPath), 'Missing calibrated_project.pvdx');
    Assert.IsTrue(TFile.Exists(ReportPath), 'Missing fit_report.json');
    Assert.IsTrue(TFile.Exists(ResidualsPath), 'Missing residuals.csv');

    ResidualLines := TFile.ReadAllLines(ResidualsPath, TEncoding.UTF8);
    Assert.IsTrue(Length(ResidualLines) >= 2, 'residuals.csv must contain header + data row');
    Assert.IsTrue(ResidualLines[1].StartsWith('"W,profile",'),
      'residuals.csv must CSV-quote dataset_name containing a comma');

    JsonVal := TJSONObject.ParseJSONValue(TFile.ReadAllText(ReportPath, TEncoding.UTF8));
    try
      Assert.IsNotNull(JsonVal, 'fit_report.json is not valid JSON');
      Assert.IsTrue(JsonVal is TJSONObject, 'fit_report.json must be JSON object');
      ReportObj := TJSONObject(JsonVal);
      Assert.IsTrue(ReportObj.TryGetValue<Double>('best_chi2', BestChi2), 'fit_report.json missing best_chi2');
      Assert.IsTrue((not IsNan(BestChi2)) and (BestChi2 >= 0.0), 'best_chi2 must be finite non-negative');
      Assert.IsTrue(ReportObj.TryGetValue<string>('device_used', DeviceUsed) and (DeviceUsed <> ''),
        'fit_report.json missing device_used');
    finally
      JsonVal.Free;
    end;
  finally
    if TDirectory.Exists(TempRoot) then
      TDirectory.Delete(TempRoot, True);
  end;
end;

procedure TCliPlan2Tests.TestCliOptimizeBladeRampAndProcessSetpoints;
var
  DefaultPvdxPath, TempRoot, OutDir1, OutDir2, OutDirFallback, PresetProjPath, RotProjPath: string;
  TrajPath, AchievedPath, OptProjPath1, ReportPath1, OptProjPath2, ReportPath2, ReportPathFallback: string;
  StdOut, StdErr, DevUsed, ShaderMode, GpuErr, DummyDev, DummyErr: string;
  Code: Integer;
  HasGpu: Boolean;
  PresetProj, RotProj: TPvdProject;
  JsonVal: TJSONValue;
  ReportObj: TJSONObject;
  RelRmsePct, AchievedRate: Double;
begin
  DefaultPvdxPath := ResolveDataFilePath('default_ads_c310.pvdx');
  Assert.IsTrue(TFile.Exists(DefaultPvdxPath), 'Missing default_ads_c310.pvdx');

  TempRoot := TPath.Combine(TPath.GetTempPath, 'PVDCalcCliPlan2Opt_' + TGuid.NewGuid.ToString);
  TDirectory.CreateDirectory(TempRoot);
  try
    OutDir1 := TPath.Combine(TempRoot, 'opt_blade');
    Code := RunCliCapture(
      ['optimize', DefaultPvdxPath, '--mode', 'blade_ramp',
       '--min-thick-A', '1000', '--max-thick-A', '2500',
       '--x-min-mm', '-6', '--x-max-mm', '6', '--segments', '24',
       '--gpu', '--out', OutDir1],
      StdOut, StdErr);
    Assert.AreEqual(0, Code, 'optimize blade_ramp failed with stderr=' + StdErr);

    TrajPath := TPath.Combine(OutDir1, 'blade_trajectory.csv');
    AchievedPath := TPath.Combine(OutDir1, 'achieved_ramp_A.csv');
    OptProjPath1 := TPath.Combine(OutDir1, 'optimized_project.pvdx');
    ReportPath1 := TPath.Combine(OutDir1, 'optimize_report.json');
    Assert.IsTrue(TFile.Exists(TrajPath), 'Missing blade_trajectory.csv');
    Assert.IsTrue(TFile.Exists(AchievedPath), 'Missing achieved_ramp_A.csv');
    Assert.IsTrue(TFile.Exists(OptProjPath1), 'Missing optimized_project.pvdx for blade_ramp');
    Assert.IsTrue(TFile.Exists(ReportPath1), 'Missing optimize_report.json for blade_ramp');

    JsonVal := TJSONObject.ParseJSONValue(TFile.ReadAllText(ReportPath1, TEncoding.UTF8));
    try
      Assert.IsNotNull(JsonVal, 'blade_ramp optimize_report.json is not valid JSON');
      Assert.IsTrue(JsonVal is TJSONObject);
      ReportObj := TJSONObject(JsonVal);
      Assert.IsTrue(ReportObj.TryGetValue<Double>('rel_rmse_pct', RelRmsePct),
        'optimize_report.json missing rel_rmse_pct');
      Assert.IsTrue(RelRmsePct < 2.0,
        Format('blade_ramp rel_rmse_pct %.3f%% exceeded 2.0%%', [RelRmsePct]));
      Assert.IsTrue(ReportObj.TryGetValue<string>('device_used', DevUsed) and (DevUsed <> ''),
        'blade_ramp optimize_report.json missing device_used');
    finally
      JsonVal.Free;
    end;

    HasGpu := TGpuTransportEvaluator.Available(DummyDev, DummyErr);
    if HasGpu then
    begin
      OutDirFallback := TPath.Combine(TempRoot, 'opt_blade_fallback');
      TGpuTransportEvaluator.FailAfter := 1;
      try
        Code := RunCliCapture(
          ['optimize', DefaultPvdxPath, '--mode', 'blade_ramp',
           '--min-thick-A', '1000', '--max-thick-A', '2500',
           '--x-min-mm', '-6', '--x-max-mm', '6', '--segments', '24',
           '--gpu', '--out', OutDirFallback],
          StdOut, StdErr);
      finally
        TGpuTransportEvaluator.FailAfter := 0;
        TGpuTransportEvaluator.ResetShaders;
      end;
      Assert.AreEqual(0, Code, 'optimize blade_ramp GPU fallback failed with stderr=' + StdErr);
      ReportPathFallback := TPath.Combine(OutDirFallback, 'optimize_report.json');
      JsonVal := TJSONObject.ParseJSONValue(TFile.ReadAllText(ReportPathFallback, TEncoding.UTF8));
      try
        Assert.IsTrue(JsonVal is TJSONObject);
        ReportObj := TJSONObject(JsonVal);
        Assert.IsTrue(ReportObj.TryGetValue<string>('device_used', DevUsed));
        Assert.AreEqual('CPU', DevUsed, 'blade_ramp fallback must report CPU as device_used');
        Assert.IsTrue(ReportObj.TryGetValue<string>('gpu_shader_mode', ShaderMode));
        Assert.AreEqual('', ShaderMode, 'blade_ramp fallback must report empty gpu_shader_mode');
        Assert.IsTrue(ReportObj.TryGetValue<string>('gpu_error', GpuErr));
        Assert.IsTrue(GpuErr <> '', 'blade_ramp fallback must report non-empty gpu_error');
      finally
        JsonVal.Free;
      end;
    end;

    RotProj := LoadProjectFromFile(DefaultPvdxPath);
    RotProj.Chamber.BladeEnabled := False;
    RotProj.Substrate.Motion := smRotate;
    RotProjPath := TPath.Combine(TempRoot, 'rotate_interlock.pvdx');
    SaveProjectToFile(RotProj, RotProjPath);
    Code := RunCliCapture(
      ['optimize', RotProjPath, '--mode', 'blade_ramp',
       '--out', TPath.Combine(TempRoot, 'opt_rot_err')],
      StdOut, StdErr);
    Assert.AreEqual(2, Code, 'optimize blade_ramp with smRotate must exit with code 2');
    Assert.IsTrue(Pos('blade_requires_static_substrate', StdErr) > 0,
      'optimize blade_ramp interlock stderr must mention blade_requires_static_substrate');

    PresetProj := LoadProjectFromFile(DefaultPvdxPath);
    PresetProj.Chamber.BladeEnabled := False;
    PresetProj.Simulation.RecordBladePackets := False;
    PresetProj.Simulation.UseTimeSlicedBlade := False;
    PresetProj.MdProbes := nil;
    PresetProj.BladeTrajectory.TimesSec := nil;
    PresetProj.BladeTrajectory.BladePosXMm := nil;
    PresetProj.Simulation.GridNx := 16;
    PresetProj.Simulation.GridNy := 16;
    PresetProj.Lfpso.FitParticles := 15000;
    PresetProjPath := TPath.Combine(TempRoot, 'preset_setpoints.pvdx');
    SaveProjectToFile(PresetProj, PresetProjPath);

    OutDir2 := TPath.Combine(TempRoot, 'opt_setpoints');
    Code := RunCliCapture(
      ['optimize', PresetProjPath, '--mode', 'process_setpoints',
       '--target-rate-As', '5.0', '--pop', '12', '--iters', '8', '--out', OutDir2],
      StdOut, StdErr);
    Assert.AreEqual(0, Code, 'optimize process_setpoints failed with stderr=' + StdErr);

    OptProjPath2 := TPath.Combine(OutDir2, 'optimized_project.pvdx');
    ReportPath2 := TPath.Combine(OutDir2, 'optimize_report.json');
    Assert.IsTrue(TFile.Exists(OptProjPath2), 'Missing optimized_project.pvdx for process_setpoints');
    Assert.IsTrue(TFile.Exists(ReportPath2), 'Missing optimize_report.json for process_setpoints');

    JsonVal := TJSONObject.ParseJSONValue(TFile.ReadAllText(ReportPath2, TEncoding.UTF8));
    try
      Assert.IsNotNull(JsonVal, 'process_setpoints optimize_report.json is not valid JSON');
      Assert.IsTrue(JsonVal is TJSONObject);
      ReportObj := TJSONObject(JsonVal);
      Assert.IsTrue(ReportObj.TryGetValue<Double>('achieved_rate_As', AchievedRate) and
        (AchievedRate > 0.0), 'optimize_report.json missing positive achieved_rate_As');
      Assert.IsNotNull(ReportObj.GetValue('gpu_error'),
        'process_setpoints optimize_report.json missing gpu_error');
    finally
      JsonVal.Free;
    end;
  finally
    if TDirectory.Exists(TempRoot) then
      TDirectory.Delete(TempRoot, True);
  end;
end;

procedure TCliPlan2Tests.TestCliCalcGpuFlag;
var
  DefaultPvdxPath, TempRoot, OutDir, SummaryPath: string;
  StdOut, StdErr: string;
  Code: Integer;
  JsonVal: TJSONValue;
  SummaryObj: TJSONObject;
  DeviceUsed: string;
  MeanThickA: Double;
begin
  DefaultPvdxPath := ResolveDataFilePath('default_ads_c310.pvdx');
  Assert.IsTrue(TFile.Exists(DefaultPvdxPath), 'Missing default_ads_c310.pvdx');

  TempRoot := TPath.Combine(TPath.GetTempPath, 'PVDCalcCliPlan2CalcGpu_' + TGuid.NewGuid.ToString);
  TDirectory.CreateDirectory(TempRoot);
  try
    OutDir := TPath.Combine(TempRoot, 'calc_gpu');
    Code := RunCliCapture(
      ['calc', DefaultPvdxPath, '--particles', '50000', '--gpu', '--out', OutDir],
      StdOut, StdErr);
    Assert.AreEqual(0, Code, 'calc --gpu failed with stderr=' + StdErr);

    SummaryPath := TPath.Combine(OutDir, 'summary.json');
    Assert.IsTrue(TFile.Exists(SummaryPath), 'Missing summary.json');

    JsonVal := TJSONObject.ParseJSONValue(TFile.ReadAllText(SummaryPath, TEncoding.UTF8));
    try
      Assert.IsNotNull(JsonVal, 'summary.json is not valid JSON');
      Assert.IsTrue(JsonVal is TJSONObject);
      SummaryObj := TJSONObject(JsonVal);
      Assert.IsTrue(SummaryObj.TryGetValue<string>('device_used', DeviceUsed) and (DeviceUsed <> ''),
        'summary.json missing non-empty device_used');
      Assert.IsNotNull(SummaryObj.GetValue('gpu_shader_mode'), 'summary.json missing gpu_shader_mode');
      Assert.IsNotNull(SummaryObj.GetValue('gpu_error'), 'summary.json missing gpu_error');
      Assert.IsTrue(SummaryObj.TryGetValue<Double>('mean_thickness_A', MeanThickA) and (MeanThickA > 0.0),
        'summary.json mean_thickness_A must be positive');
    finally
      JsonVal.Free;
    end;
  finally
    if TDirectory.Exists(TempRoot) then
      TDirectory.Delete(TempRoot, True);
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TCliPlan2Tests);

end.
