unit Test.McpToolsV8;

interface

uses
  System.SysUtils, System.Classes, System.IOUtils, System.JSON, System.Math,
  System.Zip, System.Diagnostics, System.Generics.Collections,
  DUnitX.TestFramework,
  PVDCalc.Types,
  PVDCalc.Materials,
  PVDCalc.TargetBCA,
  PVDCalc.TransportMC,
  PVDCalc.GpuTransport,
  PVDCalc.ProjectIO,
  PVDCalc.McpServer,
  PVDCalc.McpJobs,
  PVDCalc.McpTools;

type
  [TestFixture]
  TTestMcpToolsV8 = class
  private
    function CallToolRaw(ASession: TMcpSession; AId: Integer; const AToolName: string;
      AArgs: TJSONObject; out AIsError: Boolean): TJSONObject;
    function CallToolOk(ASession: TMcpSession; AId: Integer; const AToolName: string;
      AArgs: TJSONObject): TJSONObject;
    procedure CallToolExpectCode(ASession: TMcpSession; AId: Integer; const AToolName: string;
      AArgs: TJSONObject; const AExpectedCode: string);
    function WaitForJob(ASession: TMcpSession; var ANextId: Integer;
      const AJobId: string; AWaitSec: Double = 60.0): TJSONObject;
    function FetchJobResultOk(ASession: TMcpSession; var ANextId: Integer;
      const AJobId: string): TJSONObject;
    procedure WriteProfilm1DCsv(const APath: string; const AXMm, AThickA: TArray<Double>);
    procedure WriteBFieldCsv(const APath: string);
    procedure WriteFakeV2Xrcx(const APath: string);
    function BuildFastWFitProjectJson(const ADatasetPath: string; APop, AIters: Integer;
      AFitParticles: Int64; ASeed: UInt64; AHasSeed: Boolean): TJSONObject;
    procedure VerifyDepositStreamHeaderSync(const APath: string);
  public
    [Test]
    procedure TestAllThirteenToolsInProcessHappyPath;
    [Test]
    procedure TestNestedProjectPathsEnforceSandboxAndAllowRead;
    [Test]
    procedure TestMcpDomainErrorCodesSyncAndPreSubmit;
    [Test]
    procedure TestFitAndOptimizeSeededDeterminism;
    [Test]
    procedure TestFitChamberCancelSettlesCancelledFast;
    [Test]
    procedure TestBenchmarkV8StdioProcessAndGpuSelfCheck;
    [Test]
    procedure TestCalcFluxGpuDemandFailsWithMdProbes;
    [Test]
    procedure TestNonReactiveCalcFluxUsesEnergyScaledYield;
  end;

implementation

uses
  Winapi.Windows;

function TTestMcpToolsV8.CallToolRaw(ASession: TMcpSession; AId: Integer;
  const AToolName: string; AArgs: TJSONObject; out AIsError: Boolean): TJSONObject;
var
  ReqObj, ParamsObj, RespObj, ResObj, ItemObj: TJSONObject;
  ContentArr: TJSONArray;
  RespLine, Diag, TextPayload: string;
  Handled: Boolean;
  Parsed: TJSONValue;
begin
  AIsError := False;
  ReqObj := TJSONObject.Create;
  try
    ReqObj.AddPair('jsonrpc', '2.0');
    ReqObj.AddPair('id', TJSONNumber.Create(AId));
    ReqObj.AddPair('method', 'tools/call');
    ParamsObj := TJSONObject.Create;
    ParamsObj.AddPair('name', AToolName);
    if AArgs <> nil then
      ParamsObj.AddPair('arguments', AArgs)
    else
      ParamsObj.AddPair('arguments', TJSONObject.Create);
    ReqObj.AddPair('params', ParamsObj);
    Handled := ASession.HandleLine(ReqObj.ToJSON, RespLine, Diag);
  finally
    ReqObj.Free;
  end;

  Assert.IsTrue(Handled, 'Expected HandleLine=True for ' + AToolName + ' diag=' + Diag);
  Assert.AreEqual('', Diag);

  RespObj := TJSONObject.ParseJSONValue(RespLine) as TJSONObject;
  try
    Assert.IsNotNull(RespObj, 'Invalid JSON-RPC response for ' + AToolName);
    ResObj := RespObj.GetValue<TJSONObject>('result', nil);
    Assert.IsNotNull(ResObj, 'Missing result in JSON-RPC response for ' + AToolName + ': ' + RespLine);
    AIsError := ResObj.GetValue<Boolean>('isError', False);
    ContentArr := ResObj.GetValue<TJSONArray>('content', nil);
    Assert.IsNotNull(ContentArr);
    Assert.IsTrue(ContentArr.Count >= 1);
    ItemObj := ContentArr.Items[0] as TJSONObject;
    TextPayload := ItemObj.GetValue<string>('text');
    Parsed := TJSONObject.ParseJSONValue(TextPayload);
    Assert.IsNotNull(Parsed, 'Tool text payload is not JSON: ' + TextPayload);
    if not (Parsed is TJSONObject) then
    begin
      Parsed.Free;
      Assert.Fail('Tool text payload is not JSON object: ' + TextPayload);
    end;
    Result := TJSONObject(Parsed);
  finally
    RespObj.Free;
  end;
end;

function TTestMcpToolsV8.CallToolOk(ASession: TMcpSession; AId: Integer;
  const AToolName: string; AArgs: TJSONObject): TJSONObject;
var
  IsErr: Boolean;
begin
  Result := CallToolRaw(ASession, AId, AToolName, AArgs, IsErr);
  if IsErr then
  begin
    try
      Assert.Fail(Format('Tool %s returned unexpected error: %s', [AToolName, Result.ToJSON]));
    finally
      Result.Free;
      Result := nil;
    end;
  end;
end;

procedure TTestMcpToolsV8.CallToolExpectCode(ASession: TMcpSession; AId: Integer;
  const AToolName: string; AArgs: TJSONObject; const AExpectedCode: string);
var
  IsErr: Boolean;
  Payload: TJSONObject;
begin
  Payload := CallToolRaw(ASession, AId, AToolName, AArgs, IsErr);
  try
    Assert.IsTrue(IsErr, Format('Expected %s to fail with code "%s" but it succeeded: %s',
      [AToolName, AExpectedCode, Payload.ToJSON]));
    Assert.AreEqual(AExpectedCode, Payload.GetValue<string>('code', ''),
      Format('Unexpected error payload for %s: %s', [AToolName, Payload.ToJSON]));
  finally
    Payload.Free;
  end;
end;

function TTestMcpToolsV8.WaitForJob(ASession: TMcpSession; var ANextId: Integer;
  const AJobId: string; AWaitSec: Double): TJSONObject;
var
  Args: TJSONObject;
begin
  Args := TJSONObject.Create;
  Args.AddPair('job_id', AJobId);
  Args.AddPair('wait_s', TJSONNumber.Create(AWaitSec));
  Inc(ANextId);
  Result := CallToolOk(ASession, ANextId, 'job_wait', Args);
end;

function TTestMcpToolsV8.FetchJobResultOk(ASession: TMcpSession; var ANextId: Integer;
  const AJobId: string): TJSONObject;
var
  Args: TJSONObject;
begin
  Args := TJSONObject.Create;
  Args.AddPair('job_id', AJobId);
  Inc(ANextId);
  Result := CallToolOk(ASession, ANextId, 'job_result', Args);
end;

procedure TTestMcpToolsV8.WriteProfilm1DCsv(const APath: string;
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

procedure TTestMcpToolsV8.WriteBFieldCsv(const APath: string);
var
  SB: TStringBuilder;
  Utf8NoBom: TUTF8Encoding;
begin
  SB := TStringBuilder.Create;
  Utf8NoBom := TUTF8Encoding.Create(False);
  try
    SB.AppendLine('r_mm,Br_mT,Bz_mT');
    SB.AppendLine('0.0,0.0,45.0');
    SB.AppendLine('15.0,22.0,30.0');
    SB.AppendLine('30.0,55.0,2.0');
    SB.AppendLine('42.0,25.0,-28.0');
    SB.AppendLine('50.8,4.0,-40.0');
    TFile.WriteAllText(APath, SB.ToString, Utf8NoBom);
  finally
    Utf8NoBom.Free;
    SB.Free;
  end;
end;

procedure TTestMcpToolsV8.WriteFakeV2Xrcx(const APath: string);
var
  Zip: TZipFile;
  Stream: TBytesStream;
  Payload: TBytes;
begin
  Payload := TEncoding.UTF8.GetBytes('legacy-binary-model');
  Zip := TZipFile.Create;
  try
    Zip.Open(APath, zmWrite);
    Stream := TBytesStream.Create(Payload);
    try
      Zip.Add(Stream, 'model_0.bin');
    finally
      Stream.Free;
    end;
    Zip.Close;
  finally
    Zip.Free;
  end;
end;

function TTestMcpToolsV8.BuildFastWFitProjectJson(const ADatasetPath: string;
  APop, AIters: Integer; AFitParticles: Int64; ASeed: UInt64; AHasSeed: Boolean): TJSONObject;
var
  Proj: TPvdProject;
begin
  Proj := CreateDefaultAdsProject;
  Proj.Name := 'MCP_Fast_W_Fit';
  Proj.Chamber.BladeEnabled := False;
  Proj.Chamber.SubstrateWidthXMm := 80.0;
  Proj.Chamber.SubstrateWidthYMm := 80.0;
  Proj.Chamber.HolderAreaMm2 := 6400.0;
  Proj.Sources[0].Name := 'DC_B_W';
  Proj.Sources[0].MaterialSymbol := 'W';
  Proj.Sources[0].RacetrackR0Mm := 26.0;
  Proj.Sources[0].RacetrackSigmaRMm := 7.0;
  Proj.Sources[0].IonCurrentA := 1.0;
  Proj.Sources[0].DischargePowerW := 460.0;
  Proj.Gas.PressureArMTorr := 3.0;
  Proj.Gas.PressureO2MTorr := 0.0;
  Proj.Gas.PressureN2MTorr := 0.0;
  Proj.Gas.FlowO2Sccm := 0.0;
  Proj.Gas.FlowN2Sccm := 0.0;
  Proj.Reactive.Enabled := False;
  Proj.Substrate.WidthXMm := 80.0;
  Proj.Substrate.WidthYMm := 80.0;
  Proj.Substrate.HolderAreaMm2 := 6400.0;
  Proj.Substrate.Motion := smRotate;
  Proj.Substrate.IncludeResputtering := False;
  Proj.Substrate.IncludeIonBiasResputtering := False;
  Proj.MdProbes := nil;
  Proj.BladeTrajectory.TimesSec := nil;
  Proj.BladeTrajectory.BladePosXMm := nil;
  Proj.Simulation.GridNx := 16;
  Proj.Simulation.GridNy := 16;
  Proj.Simulation.NumParticles := AFitParticles;
  Proj.Simulation.DepositionTimeSec := 100.0;
  Proj.Simulation.RecordBladePackets := False;
  Proj.Simulation.UseTimeSlicedBlade := False;
  Proj.Simulation.UseGPU := False;
  if AHasSeed then
    Proj.Simulation.Seed := ASeed;

  SetLength(Proj.CalibrationDatasets, 1);
  Proj.CalibrationDatasets[0] := Default(TCalibrationDatasetSpec);
  Proj.CalibrationDatasets[0].Name := 'w_scan';
  Proj.CalibrationDatasets[0].Kind := cdkProfilmProfile;
  Proj.CalibrationDatasets[0].Enabled := True;
  Proj.CalibrationDatasets[0].Weight := 1.0;
  Proj.CalibrationDatasets[0].FilePath := ADatasetPath;

  SetLength(Proj.FitBounds, 1);
  Proj.FitBounds[0].Param := fpRacetrackR0;
  Proj.FitBounds[0].SourceIndex := 0;
  Proj.FitBounds[0].Enabled := True;
  Proj.FitBounds[0].MinVal := 20.0;
  Proj.FitBounds[0].MaxVal := 40.0;
  Proj.FitBounds[0].InitVal := 26.0;
  Proj.FitBounds[0].LogScale := False;

  Proj.Lfpso.Population := APop;
  Proj.Lfpso.MaxIterations := AIters;
  Proj.Lfpso.FitParticles := AFitParticles;
  Proj.Lfpso.Tolerance := 1.0e-8;

  Result := ProjectToJsonObject(Proj);
end;

procedure TTestMcpToolsV8.VerifyDepositStreamHeaderSync(const APath: string);
var
  Lines: TArray<string>;
  HashVars, BlockVars: TDictionary<string, string>;
  InBlock: Boolean;
  I, ColonPos, EqPos: Integer;
  Line, NamePart, ValPart, Rest: string;
  Pair: TPair<string, string>;
begin
  Assert.IsTrue(TFile.Exists(APath), 'Missing deposit_stream.in: ' + APath);
  Lines := TFile.ReadAllLines(APath, TEncoding.UTF8);
  HashVars := TDictionary<string, string>.Create;
  BlockVars := TDictionary<string, string>.Create;
  try
    InBlock := False;
    for I := 0 to High(Lines) do
    begin
      Line := Trim(Lines[I]);
      if Line.StartsWith('## ') then
      begin
        Rest := Copy(Line, 4, MaxInt);
        ColonPos := Pos(':', Rest);
        if ColonPos > 1 then
        begin
          NamePart := Trim(Copy(Rest, 1, ColonPos - 1));
          ValPart := Trim(Copy(Rest, ColonPos + 1, MaxInt));
          HashVars.AddOrSetValue(NamePart, ValPart);
        end;
      end
      else if Line = '#var--->' then
        InBlock := True
      else if Line = '#<---var' then
        InBlock := False
      else if InBlock and Line.StartsWith('variable ') then
      begin
        Rest := Trim(Copy(Line, Length('variable ') + 1, MaxInt));
        EqPos := Pos(' equal ', Rest);
        if EqPos > 1 then
        begin
          NamePart := Trim(Copy(Rest, 1, EqPos - 1));
          ValPart := Trim(Copy(Rest, EqPos + Length(' equal '), MaxInt));
          BlockVars.AddOrSetValue(NamePart, ValPart);
        end;
      end;
    end;
    Assert.IsTrue(HashVars.Count >= 5, 'Expected ## header variables in deposit_stream.in');
    Assert.AreEqual(HashVars.Count, BlockVars.Count,
      'Mismatch between ## and #var---> variable counts in deposit_stream.in');
    for Pair in HashVars do
    begin
      Assert.IsTrue(BlockVars.ContainsKey(Pair.Key),
        'Missing #var---> variable for ' + Pair.Key);
      Assert.AreEqual(Pair.Value, BlockVars[Pair.Key],
        'Unsynced variable value for ' + Pair.Key);
    end;
  finally
    BlockVars.Free;
    HashVars.Free;
  end;
end;

procedure TTestMcpToolsV8.TestAllThirteenToolsInProcessHappyPath;
var
  TempRoot, WorkRoot, RespLine, Diag, CalPath: string;
  WorkDir: TWorkDir;
  Session: TMcpSession;
  NextId, I: Integer;
  RespObj, ServerObj, DescObj, LoadObj, SaveObj, MatResObj, ReactO2, ReactN2, FluxObj, LmpObj: TJSONObject;
  FitArgs, FitSubObj, FitWaitObj, FitResObj: TJSONObject;
  OptBladeArgs, BladeCfg, OptBladeSub, OptBladeStatus, OptBladeWait, OptBladeRes: TJSONObject;
  OptSetArgs, SetCfg, SetTargets, OptSetSub, OptSetWait, OptSetRes, SetProjObj: TJSONObject;
  ToolsArr, FitParamsArr, SetCtrlArr, MatArr, UpArr, CenterArr, Ead3dArr: TJSONArray;
  LoadProjObj, SaveArgs, MatArgs, ReactArgs, FluxArgs, LmpArgs, FilesObj, StatusArgs: TJSONObject;
  JobId: string;
  FoundSi, FoundB4C: Boolean;
  Sym: string;
begin
  TempRoot := TPath.Combine(TPath.GetTempPath, 'PVDCalcMcpV8Happy_' + TGUID.NewGuid.ToString);
  WorkRoot := TPath.Combine(TempRoot, 'work');
  TDirectory.CreateDirectory(WorkRoot);
  NextId := 1;
  try
    WorkDir := TWorkDir.Create(WorkRoot);
    try
      WorkDir.EnsureLayout;
      Session := TMcpSession.Create(WorkDir, True);
      try
        Assert.IsTrue(Session.HandleLine('{"jsonrpc":"2.0","id":1,"method":"tools/list"}', RespLine, Diag));
        Assert.AreEqual('', Diag);
        RespObj := TJSONObject.ParseJSONValue(RespLine) as TJSONObject;
        try
          ToolsArr := RespObj.GetValue<TJSONObject>('result').GetValue<TJSONArray>('tools');
          Assert.AreEqual(13, ToolsArr.Count, 'Expected exactly 13 MCP tools registered');
        finally
          RespObj.Free;
        end;

        Inc(NextId);
        DescObj := CallToolOk(Session, NextId, 'describe_server', TJSONObject.Create);
        try
          ServerObj := DescObj.GetValue<TJSONObject>('server');
          Assert.AreEqual('pvdcalc', ServerObj.GetValue<string>('name'));
          Assert.AreEqual(MCP_PROTOCOL_VERSION, ServerObj.GetValue<string>('protocol_version'));
          Assert.IsTrue(DescObj.GetValue<TJSONObject>('materials').GetValue<Integer>('count') >= 13);
          Assert.IsTrue(DescObj.GetValue<TJSONArray>('errors').Count >= 19);
          FitParamsArr := DescObj.GetValue<TJSONArray>('fit_parameters');
          Assert.AreEqual(14, FitParamsArr.Count);
          SetCtrlArr := DescObj.GetValue<TJSONArray>('setpoint_controls');
          Assert.AreEqual(7, SetCtrlArr.Count);
          ToolsArr := DescObj.GetValue<TJSONArray>('tools');
          Assert.AreEqual(13, ToolsArr.Count);
          if not (ServerObj.Values['gpu'] is TJSONNull) then
          begin
            Assert.IsTrue(ServerObj.GetValue<string>('gpu_shader', '') <> '');
            Assert.IsTrue(ServerObj.GetValue<Double>('gpu_self_check_thickness_rmse') <=
              TGpuTransportEvaluator.SelfCheckBound);
            Assert.IsTrue(ServerObj.GetValue<Double>('gpu_self_check_energy_rel_diff') <=
              TGpuTransportEvaluator.SelfCheckEnergyBound);
          end;
        finally
          DescObj.Free;
        end;

        Inc(NextId);
        LoadObj := CallToolOk(Session, NextId, 'load_project',
          TJSONObject.Create.AddPair('preset', 'default_ads'));
        try
          Assert.IsTrue(LoadObj.GetValue<Boolean>('valid'));
          LoadProjObj := LoadObj.GetValue<TJSONObject>('project').Clone as TJSONObject;
        finally
          LoadObj.Free;
        end;

        SaveArgs := TJSONObject.Create;
        SaveArgs.AddPair('name', 'ads_copy');
        SaveArgs.AddPair('project', LoadProjObj);
        Inc(NextId);
        SaveObj := CallToolOk(Session, NextId, 'save_project', SaveArgs);
        try
          Assert.AreEqual('projects\ads_copy.pvdx', SaveObj.GetValue<string>('file'));
          Assert.IsTrue(SaveObj.GetValue<Int64>('size_bytes') > 0);
          Assert.AreEqual(64, Length(SaveObj.GetValue<string>('sha256')));
          Assert.IsTrue(SaveObj.GetValue<Boolean>('valid'));
        finally
          SaveObj.Free;
        end;

        Inc(NextId);
        LoadObj := CallToolOk(Session, NextId, 'load_project',
          TJSONObject.Create.AddPair('name', 'ads_copy'));
        try
          Assert.IsTrue(LoadObj.GetValue<Boolean>('valid'));
          Assert.AreEqual('ADS 4-inch SiO2 LVF Preset',
            LoadObj.GetValue<TJSONObject>('project').GetValue<string>('name'));
        finally
          LoadObj.Free;
        end;

        MatArgs := TJSONObject.Create;
        MatArgs.AddPair('filter', TJSONArray.Create.Add('Si').Add('B4C'));
        MatArgs.AddPair('include_gases', TJSONBool.Create(False));
        Inc(NextId);
        MatResObj := CallToolOk(Session, NextId, 'list_materials', MatArgs);
        try
          Assert.AreEqual(2, MatResObj.GetValue<Integer>('count'));
          MatArr := MatResObj.GetValue<TJSONArray>('materials');
          FoundSi := False;
          FoundB4C := False;
          for I := 0 to MatArr.Count - 1 do
          begin
            Sym := (MatArr.Items[I] as TJSONObject).GetValue<string>('symbol');
            if Sym = 'Si' then FoundSi := True;
            if Sym = 'B4C' then FoundB4C := True;
          end;
          Assert.IsTrue(FoundSi and FoundB4C);
        finally
          MatResObj.Free;
        end;

        ReactArgs := TJSONObject.Create;
        ReactArgs.AddPair('project_path', 'projects\ads_copy.pvdx');
        ReactArgs.AddPair('gas', 'O2');
        ReactArgs.AddPair('max_sccm', TJSONNumber.Create(15.0));
        ReactArgs.AddPair('steps', TJSONNumber.Create(30));
        Inc(NextId);
        ReactO2 := CallToolOk(Session, NextId, 'calc_reactive_curve', ReactArgs);
        try
          Assert.AreEqual('O2', ReactO2.GetValue<string>('gas'));
          Assert.AreEqual(62, ReactO2.GetValue<Integer>('rows'));
          Assert.IsTrue(ReactO2.GetValue<Double>('max_hysteresis_delta_V') > 50.0);
          Assert.IsTrue(TFile.Exists(WorkDir.ResolvePath(ReactO2.GetValue<string>('file'), False)));
          UpArr := ReactO2.GetValue<TJSONArray>('up');
          Assert.AreEqual(31, UpArr.Count);
        finally
          ReactO2.Free;
        end;

        ReactArgs := TJSONObject.Create;
        ReactArgs.AddPair('project_path', 'projects\ads_copy.pvdx');
        ReactArgs.AddPair('gas', 'N2');
        ReactArgs.AddPair('max_sccm', TJSONNumber.Create(15.0));
        ReactArgs.AddPair('steps', TJSONNumber.Create(30));
        Inc(NextId);
        ReactN2 := CallToolOk(Session, NextId, 'calc_reactive_curve', ReactArgs);
        try
          Assert.AreEqual('N2', ReactN2.GetValue<string>('gas'));
          Assert.AreEqual(62, ReactN2.GetValue<Integer>('rows'));
          Assert.IsTrue(TFile.Exists(WorkDir.ResolvePath(ReactN2.GetValue<string>('file'), False)));
        finally
          ReactN2.Free;
        end;

        FluxArgs := TJSONObject.Create;
        FluxArgs.AddPair('project_path', 'projects\ads_copy.pvdx');
        FluxArgs.AddPair('particles', TJSONNumber.Create(20000));
        FluxArgs.AddPair('device', 'cpu');
        Inc(NextId);
        FluxObj := CallToolOk(Session, NextId, 'calc_flux', FluxArgs);
        try
          Assert.AreEqual('CPU', FluxObj.GetValue<string>('device_used'));
          Assert.IsTrue(FluxObj.GetValue<Double>('mean_thickness_A') > 0.0);
          Assert.IsTrue(FluxObj.GetValue<Double>('mean_edep_eV') > 0.0);
          Assert.IsTrue(FluxObj.GetValue<Double>('mean_p_star') > 0.0);
          CenterArr := FluxObj.GetValue<TJSONArray>('centerline_x');
          Assert.IsTrue(CenterArr.Count > 0);
          FilesObj := FluxObj.GetValue<TJSONObject>('files');
          Assert.IsTrue(TFile.Exists(WorkDir.ResolvePath(FilesObj.GetValue<string>('thickness_map_csv'), False)));
          Assert.IsTrue(TFile.Exists(WorkDir.ResolvePath(FilesObj.GetValue<string>('summary_json'), False)));
        finally
          FluxObj.Free;
        end;

        LmpArgs := TJSONObject.Create;
        LmpArgs.AddPair('project_path', 'projects\ads_copy.pvdx');
        LmpArgs.AddPair('probe_index', TJSONNumber.Create(0));
        LmpArgs.AddPair('impacts', TJSONNumber.Create(200));
        LmpArgs.AddPair('particles', TJSONNumber.Create(20000));
        LmpArgs.AddPair('seed', TJSONNumber.Create(42));
        LmpArgs.AddPair('device', 'cpu');
        Inc(NextId);
        LmpObj := CallToolOk(Session, NextId, 'export_lammps', LmpArgs);
        try
          Assert.IsTrue(LmpObj.GetValue<Integer>('total_exported_rows') >= 200);
          FilesObj := LmpObj.GetValue<TJSONObject>('files');
          Assert.IsTrue(TFile.Exists(WorkDir.ResolvePath(FilesObj.GetValue<string>('arrival_summary_json'), False)));
          Assert.IsTrue(TFile.Exists(WorkDir.ResolvePath(FilesObj.GetValue<string>('impacts_schedule_dat'), False)));
          VerifyDepositStreamHeaderSync(
            WorkDir.ResolvePath(FilesObj.GetValue<string>('deposit_script_in'), False));
          Ead3dArr := FilesObj.GetValue<TJSONArray>('ead3d_files');
          Assert.IsTrue(Ead3dArr.Count > 0);
        finally
          LmpObj.Free;
        end;

        CalPath := TPath.Combine(WorkDir.InboxDir, 'happy_w.csv');
        WriteProfilm1DCsv(CalPath, [-20.0, 0.0, 20.0], [180.0, 220.0, 180.0]);
        FitArgs := TJSONObject.Create;
        FitArgs.AddPair('project', BuildFastWFitProjectJson('inbox\happy_w.csv', 6, 3, 4000, 101, True));
        FitArgs.AddPair('device', 'cpu');
        Inc(NextId);
        FitSubObj := CallToolOk(Session, NextId, 'fit_chamber', FitArgs);
        try
          JobId := FitSubObj.GetValue<string>('job_id');
        finally
          FitSubObj.Free;
        end;
        FitWaitObj := WaitForJob(Session, NextId, JobId);
        try
          Assert.AreEqual('finished', FitWaitObj.GetValue<string>('state'));
        finally
          FitWaitObj.Free;
        end;
        FitResObj := FetchJobResultOk(Session, NextId, JobId);
        try
          Assert.IsTrue(FitResObj.GetValue<Double>('best_chi2') >= 0.0);
          Assert.AreEqual(1, FitResObj.GetValue<TJSONArray>('fitted_params').Count);
          FilesObj := FitResObj.GetValue<TJSONObject>('files');
          Assert.IsTrue(TFile.Exists(WorkDir.ResolvePath(FilesObj.GetValue<string>('calibrated_project_pvdx'), False)));
          Assert.IsTrue(TFile.Exists(WorkDir.ResolvePath(FilesObj.GetValue<string>('fit_report_json'), False)));
          Assert.IsTrue(TFile.Exists(WorkDir.ResolvePath(FilesObj.GetValue<string>('residuals_csv'), False)));
        finally
          FitResObj.Free;
        end;

        BladeCfg := TJSONObject.Create;
        BladeCfg.AddPair('min_thick_A', TJSONNumber.Create(1000.0));
        BladeCfg.AddPair('max_thick_A', TJSONNumber.Create(2500.0));
        BladeCfg.AddPair('x_min_mm', TJSONNumber.Create(-6.0));
        BladeCfg.AddPair('x_max_mm', TJSONNumber.Create(6.0));
        BladeCfg.AddPair('segments', TJSONNumber.Create(12));
        OptBladeArgs := TJSONObject.Create;
        OptBladeArgs.AddPair('project_path', 'projects\ads_copy.pvdx');
        OptBladeArgs.AddPair('mode', 'blade_ramp');
        OptBladeArgs.AddPair('blade_ramp', BladeCfg);
        OptBladeArgs.AddPair('device', 'cpu');
        Inc(NextId);
        OptBladeSub := CallToolOk(Session, NextId, 'optimize_process', OptBladeArgs);
        try
          JobId := OptBladeSub.GetValue<string>('job_id');
          Assert.IsTrue(OptBladeSub.GetValue<Int64>('seed') > 0);
        finally
          OptBladeSub.Free;
        end;
        StatusArgs := TJSONObject.Create.AddPair('job_id', JobId);
        Inc(NextId);
        OptBladeStatus := CallToolOk(Session, NextId, 'job_status', StatusArgs);
        try
          Assert.AreEqual(JobId, OptBladeStatus.GetValue<string>('job_id'));
        finally
          OptBladeStatus.Free;
        end;
        OptBladeWait := WaitForJob(Session, NextId, JobId);
        try
          Assert.AreEqual('finished', OptBladeWait.GetValue<string>('state'));
        finally
          OptBladeWait.Free;
        end;
        OptBladeRes := FetchJobResultOk(Session, NextId, JobId);
        try
          Assert.AreEqual('blade_ramp', OptBladeRes.GetValue<string>('mode'));
          Assert.IsTrue(OptBladeRes.GetValue<Double>('rel_rmse_pct') < 5.0);
          FilesObj := OptBladeRes.GetValue<TJSONObject>('files');
          Assert.IsTrue(TFile.Exists(WorkDir.ResolvePath(FilesObj.GetValue<string>('blade_trajectory_csv'), False)));
          Assert.IsTrue(TFile.Exists(WorkDir.ResolvePath(FilesObj.GetValue<string>('achieved_ramp_csv'), False)));
        finally
          OptBladeRes.Free;
        end;

        SetProjObj := BuildFastWFitProjectJson('inbox\happy_w.csv', 6, 3, 4000, 202, True);
        SetProjObj.RemovePair('calibration_datasets').Free;
        SetProjObj.RemovePair('fit_bounds').Free;
        SetTargets := TJSONObject.Create;
        SetTargets.AddPair('target_rate_As', TJSONNumber.Create(5.0));
        SetCfg := TJSONObject.Create;
        SetCfg.AddPair('targets', SetTargets);
        OptSetArgs := TJSONObject.Create;
        OptSetArgs.AddPair('project', SetProjObj);
        OptSetArgs.AddPair('mode', 'process_setpoints');
        OptSetArgs.AddPair('process_setpoints', SetCfg);
        OptSetArgs.AddPair('population', TJSONNumber.Create(6));
        OptSetArgs.AddPair('iterations', TJSONNumber.Create(3));
        OptSetArgs.AddPair('particles', TJSONNumber.Create(4000));
        OptSetArgs.AddPair('device', 'cpu');
        Inc(NextId);
        OptSetSub := CallToolOk(Session, NextId, 'optimize_process', OptSetArgs);
        try
          JobId := OptSetSub.GetValue<string>('job_id');
        finally
          OptSetSub.Free;
        end;
        OptSetWait := WaitForJob(Session, NextId, JobId);
        try
          Assert.AreEqual('finished', OptSetWait.GetValue<string>('state'));
        finally
          OptSetWait.Free;
        end;
        OptSetRes := FetchJobResultOk(Session, NextId, JobId);
        try
          Assert.AreEqual('process_setpoints', OptSetRes.GetValue<string>('mode'));
          Assert.IsTrue(OptSetRes.GetValue<Double>('achieved_rate_As') > 0.0);
          Assert.IsTrue(OptSetRes.GetValue<TJSONArray>('controls').Count >= 1);
        finally
          OptSetRes.Free;
        end;
      finally
        Session.Free;
      end;
    finally
      WorkDir.Free;
    end;
  finally
    if TDirectory.Exists(TempRoot) then
      TDirectory.Delete(TempRoot, True);
  end;
end;

procedure TTestMcpToolsV8.TestNestedProjectPathsEnforceSandboxAndAllowRead;
var
  TempRoot, WorkRoot, ExtDir, ExtBField, ExtScan, ExtProj: string;
  WorkDir, WorkDirAllow: TWorkDir;
  Session, SessionAllow: TMcpSession;
  NextId: Integer;
  BaseProj: TPvdProject;
  ProjObj, Args, FluxOut, FitSub, FitWait, FitRes, LoadExtObj, BladeObj: TJSONObject;
  JobId: string;
begin
  TempRoot := TPath.Combine(TPath.GetTempPath, 'PVDCalcMcpV8Sandbox_' + TGUID.NewGuid.ToString);
  WorkRoot := TPath.Combine(TempRoot, 'work');
  ExtDir := TPath.Combine(TempRoot, 'external_ro');
  TDirectory.CreateDirectory(WorkRoot);
  TDirectory.CreateDirectory(ExtDir);
  NextId := 1;
  try
    ExtBField := TPath.Combine(ExtDir, 'bfield.csv');
    ExtScan := TPath.Combine(ExtDir, 'scan.csv');
    ExtProj := TPath.Combine(ExtDir, 'ext.pvdx');
    WriteBFieldCsv(ExtBField);
    WriteProfilm1DCsv(ExtScan, [-10.0, 0.0, 10.0], [100.0, 120.0, 100.0]);
    SaveProjectToFile(CreateDefaultAdsProject, ExtProj);

    WorkDir := TWorkDir.Create(WorkRoot);
    try
      WorkDir.EnsureLayout;
      Session := TMcpSession.Create(WorkDir, True);
      try
        Args := TJSONObject.Create;
        Args.AddPair('path', ExtProj);
        Inc(NextId);
        CallToolExpectCode(Session, NextId, 'load_project', Args, 'path_outside_workdir');

        BaseProj := CreateDefaultAdsProject;
        BaseProj.Chamber.BladeEnabled := False;
        BaseProj.Simulation.RecordBladePackets := False;
        BaseProj.Simulation.UseTimeSlicedBlade := False;
        BaseProj.Simulation.NumParticles := 10000;
        BaseProj.Sources[0].UseImportedBField := True;
        BaseProj.Sources[0].BFieldCsvPath := ExtBField;

        Args := TJSONObject.Create;
        Args.AddPair('project', ProjectToJsonObject(BaseProj));
        Args.AddPair('device', 'cpu');
        Inc(NextId);
        CallToolExpectCode(Session, NextId, 'calc_flux', Args, 'path_outside_workdir');

        Args := TJSONObject.Create;
        Args.AddPair('project', BuildFastWFitProjectJson(ExtScan, 4, 2, 4000, 11, True));
        Args.AddPair('device', 'cpu');
        Inc(NextId);
        CallToolExpectCode(Session, NextId, 'fit_chamber', Args, 'path_outside_workdir');

        BladeObj := TJSONObject.Create;
        BladeObj.AddPair('target_csv', ExtScan);
        Args := TJSONObject.Create;
        Args.AddPair('project', ProjectToJsonObject(CreateDefaultAdsProject));
        Args.AddPair('mode', 'blade_ramp');
        Args.AddPair('blade_ramp', BladeObj);
        Inc(NextId);
        CallToolExpectCode(Session, NextId, 'optimize_process', Args, 'path_outside_workdir');

        Args := TJSONObject.Create;
        Args.AddPair('project', ProjectToJsonObject(CreateDefaultAdsProject));
        Args.AddPair('path', 'inbox\bad.pvdx');
        Inc(NextId);
        CallToolExpectCode(Session, NextId, 'save_project', Args, 'inbox_readonly');

        Args := TJSONObject.Create;
        Args.AddPair('project', ProjectToJsonObject(CreateDefaultAdsProject));
        Args.AddPair('out_dir', 'inbox\bad_calc');
        Args.AddPair('particles', TJSONNumber.Create(5000));
        Args.AddPair('device', 'cpu');
        Inc(NextId);
        CallToolExpectCode(Session, NextId, 'calc_flux', Args, 'inbox_readonly');

        Args := TJSONObject.Create;
        Args.AddPair('project', ProjectToJsonObject(CreateDefaultAdsProject));
        Args.AddPair('gas', 'O2');
        Args.AddPair('max_sccm', TJSONNumber.Create(10.0));
        Args.AddPair('steps', TJSONNumber.Create(5));
        Args.AddPair('out_csv', 'inbox\bad_react.csv');
        Inc(NextId);
        CallToolExpectCode(Session, NextId, 'calc_reactive_curve', Args, 'inbox_readonly');

        Args := TJSONObject.Create;
        Args.AddPair('project', ProjectToJsonObject(CreateDefaultAdsProject));
        Args.AddPair('probe_index', TJSONNumber.Create(0));
        Args.AddPair('impacts', TJSONNumber.Create(50));
        Args.AddPair('out_dir', 'inbox\bad_lmp');
        Inc(NextId);
        CallToolExpectCode(Session, NextId, 'export_lammps', Args, 'inbox_readonly');

        Args := TJSONObject.Create;
        Args.AddPair('project', ProjectToJsonObject(CreateDefaultAdsProject));
        Args.AddPair('save_optimized_to', 'inbox\opt.pvdx');
        Args.AddPair('mode', 'blade_ramp');
        Inc(NextId);
        CallToolExpectCode(Session, NextId, 'optimize_process', Args, 'inbox_readonly');
      finally
        Session.Free;
      end;
    finally
      WorkDir.Free;
    end;

    WorkDirAllow := TWorkDir.Create(WorkRoot, [ExtDir]);
    try
      WorkDirAllow.EnsureLayout;
      SessionAllow := TMcpSession.Create(WorkDirAllow, True);
      try
        Args := TJSONObject.Create;
        Args.AddPair('path', ExtProj);
        Inc(NextId);
        LoadExtObj := CallToolOk(SessionAllow, NextId, 'load_project', Args);
        try
          Assert.IsTrue(LoadExtObj.GetValue<Boolean>('valid'));
        finally
          LoadExtObj.Free;
        end;

        Args := TJSONObject.Create;
        Args.AddPair('project', ProjectToJsonObject(CreateDefaultAdsProject));
        Args.AddPair('path', TPath.Combine(ExtDir, 'write_fail.pvdx'));
        Inc(NextId);
        CallToolExpectCode(SessionAllow, NextId, 'save_project', Args, 'path_outside_workdir');

        BaseProj := CreateDefaultAdsProject;
        BaseProj.Chamber.BladeEnabled := False;
        BaseProj.Simulation.RecordBladePackets := False;
        BaseProj.Simulation.UseTimeSlicedBlade := False;
        BaseProj.Simulation.NumParticles := 10000;
        BaseProj.Sources[0].UseImportedBField := True;
        BaseProj.Sources[0].BFieldCsvPath := ExtBField;
        ProjObj := ProjectToJsonObject(BaseProj);

        Args := TJSONObject.Create;
        Args.AddPair('project', ProjObj);
        Args.AddPair('device', 'cpu');
        Inc(NextId);
        FluxOut := CallToolOk(SessionAllow, NextId, 'calc_flux', Args);
        try
          Assert.IsTrue(FluxOut.GetValue<Double>('mean_thickness_A') > 0.0);
        finally
          FluxOut.Free;
        end;

        Args := TJSONObject.Create;
        Args.AddPair('project', BuildFastWFitProjectJson(ExtScan, 4, 2, 4000, 11, True));
        Args.AddPair('device', 'cpu');
        Inc(NextId);
        FitSub := CallToolOk(SessionAllow, NextId, 'fit_chamber', Args);
        try
          JobId := FitSub.GetValue<string>('job_id');
        finally
          FitSub.Free;
        end;
        FitWait := WaitForJob(SessionAllow, NextId, JobId);
        try
          Assert.AreEqual('finished', FitWait.GetValue<string>('state'));
        finally
          FitWait.Free;
        end;
        FitRes := FetchJobResultOk(SessionAllow, NextId, JobId);
        try
          Assert.IsTrue(FitRes.GetValue<Double>('best_chi2') >= 0.0);
        finally
          FitRes.Free;
        end;
      finally
        SessionAllow.Free;
      end;
    finally
      WorkDirAllow.Free;
    end;
  finally
    if TDirectory.Exists(TempRoot) then
      TDirectory.Delete(TempRoot, True);
  end;
end;

procedure TTestMcpToolsV8.TestMcpDomainErrorCodesSyncAndPreSubmit;
var
  TempRoot, WorkRoot, FakeFibps, FakeV2Xrcx, ValidCalCsv: string;
  WorkDir: TWorkDir;
  Session: TMcpSession;
  NextId: Integer;
  Proj, FitProj: TPvdProject;
  Args, SaveRes, SetCfg, SetTargets, CtrlObj: TJSONObject;
  CtrlArr: TJSONArray;
  Utf8NoBom: TUTF8Encoding;
begin
  TempRoot := TPath.Combine(TPath.GetTempPath, 'PVDCalcMcpV8Errors_' + TGUID.NewGuid.ToString);
  WorkRoot := TPath.Combine(TempRoot, 'work');
  TDirectory.CreateDirectory(WorkRoot);
  Utf8NoBom := TUTF8Encoding.Create(False);
  NextId := 1;
  try
    WorkDir := TWorkDir.Create(WorkRoot);
    try
      WorkDir.EnsureLayout;
      FakeFibps := TPath.Combine(WorkDir.InboxDir, 'scan.fibps');
      TFile.WriteAllText(FakeFibps, 'binary-fibps-stub', Utf8NoBom);
      FakeV2Xrcx := TPath.Combine(WorkDir.InboxDir, 'legacy.xrcx');
      WriteFakeV2Xrcx(FakeV2Xrcx);
      ValidCalCsv := TPath.Combine(WorkDir.InboxDir, 'valid_w.csv');
      WriteProfilm1DCsv(ValidCalCsv, [-10.0, 0.0, 10.0], [100.0, 120.0, 100.0]);

      Session := TMcpSession.Create(WorkDir, True);
      try
        Proj := CreateDefaultAdsProject;
        Proj.Sources[0].Kind := pskEvaporator;
        Proj.Sources[0].Pose.Kind := pskEvaporator;
        Args := TJSONObject.Create;
        Args.AddPair('project', ProjectToJsonObject(Proj));
        Args.AddPair('device', 'cpu');
        Inc(NextId);
        CallToolExpectCode(Session, NextId, 'calc_flux', Args, 'source_kind_not_implemented');

        TGpuTransportEvaluator.FailSelfChecks := 2;
        TGpuTransportEvaluator.ResetShaders;
        try
          Proj := CreateDefaultAdsProject;
          Proj.Chamber.BladeEnabled := False;
          Proj.Simulation.RecordBladePackets := False;
          Proj.Simulation.UseTimeSlicedBlade := False;
          Proj.MdProbes := nil;
          Proj.Simulation.NumParticles := 2000;
          Args := TJSONObject.Create;
          Args.AddPair('project', ProjectToJsonObject(Proj));
          Args.AddPair('device', 'gpu');
          Inc(NextId);
          CallToolExpectCode(Session, NextId, 'calc_flux', Args, 'gpu_unavailable');
        finally
          TGpuTransportEvaluator.FailSelfChecks := 0;
          TGpuTransportEvaluator.ResetShaders;
        end;

        Proj := CreateDefaultAdsProject;
        Proj.Chamber.BladeEnabled := False;
        Proj.Substrate.Motion := smRotate;
        Args := TJSONObject.Create;
        Args.AddPair('project', ProjectToJsonObject(Proj));
        Args.AddPair('mode', 'blade_ramp');
        Inc(NextId);
        CallToolExpectCode(Session, NextId, 'optimize_process', Args, 'optimizer_error');

        Args := TJSONObject.Create;
        Args.AddPair('project', BuildFastWFitProjectJson('inbox\scan.fibps', 4, 2, 4000, 1, True));
        Inc(NextId);
        CallToolExpectCode(Session, NextId, 'fit_chamber', Args, 'unsupported_format');

        FitProj := CreateDefaultAdsProject;
        FitProj.Chamber.BladeEnabled := False;
        FitProj.Sources[0].MaterialSymbol := 'W';
        FitProj.Sources[0].DischargePowerW := 460.0;
        FitProj.Reactive.Enabled := False;
        FitProj.Gas.PressureO2MTorr := 0.0;
        FitProj.Gas.FlowO2Sccm := 0.0;
        FitProj.MdProbes := nil;
        FitProj.BladeTrajectory.TimesSec := nil;
        FitProj.BladeTrajectory.BladePosXMm := nil;
        SetLength(FitProj.CalibrationDatasets, 1);
        FitProj.CalibrationDatasets[0] := Default(TCalibrationDatasetSpec);
        FitProj.CalibrationDatasets[0].Name := 'legacy_xrcx';
        FitProj.CalibrationDatasets[0].Kind := cdkXrcxRatePoint;
        FitProj.CalibrationDatasets[0].Enabled := True;
        FitProj.CalibrationDatasets[0].Weight := 1.0;
        FitProj.CalibrationDatasets[0].FilePath := 'inbox\legacy.xrcx';
        SetLength(FitProj.FitBounds, 1);
        FitProj.FitBounds[0].Param := fpRacetrackR0;
        FitProj.FitBounds[0].Enabled := True;
        FitProj.FitBounds[0].MinVal := 20.0;
        FitProj.FitBounds[0].MaxVal := 40.0;
        FitProj.FitBounds[0].InitVal := 30.0;
        Args := TJSONObject.Create;
        Args.AddPair('project', ProjectToJsonObject(FitProj));
        Inc(NextId);
        CallToolExpectCode(Session, NextId, 'fit_chamber', Args, 'unsupported_format');

        FitProj.CalibrationDatasets[0].Kind := cdkProfilmProfile;
        FitProj.CalibrationDatasets[0].FilePath := 'inbox\valid_w.csv';
        FitProj.FitBounds[0].MinVal := 50.0;
        FitProj.FitBounds[0].MaxVal := 10.0;
        Args := TJSONObject.Create;
        Args.AddPair('project', ProjectToJsonObject(FitProj));
        Inc(NextId);
        CallToolExpectCode(Session, NextId, 'fit_chamber', Args, 'invalid_project');

        SetCfg := TJSONObject.Create;
        SetCfg.AddPair('targets', TJSONObject.Create);
        Args := TJSONObject.Create;
        Args.AddPair('project', ProjectToJsonObject(CreateDefaultAdsProject));
        Args.AddPair('mode', 'process_setpoints');
        Args.AddPair('process_setpoints', SetCfg);
        Inc(NextId);
        CallToolExpectCode(Session, NextId, 'optimize_process', Args, 'invalid_argument');

        SetTargets := TJSONObject.Create;
        SetTargets.AddPair('target_rate_As', TJSONNumber.Create(5.0));
        CtrlObj := TJSONObject.Create;
        CtrlObj.AddPair('control', 'pressure_Ar_mTorr');
        CtrlObj.AddPair('min', TJSONNumber.Create(10.0));
        CtrlObj.AddPair('max', TJSONNumber.Create(2.0));
        CtrlArr := TJSONArray.Create;
        CtrlArr.AddElement(CtrlObj);
        SetCfg := TJSONObject.Create;
        SetCfg.AddPair('targets', SetTargets);
        SetCfg.AddPair('controls', CtrlArr);
        Args := TJSONObject.Create;
        Args.AddPair('project', ProjectToJsonObject(CreateDefaultAdsProject));
        Args.AddPair('mode', 'process_setpoints');
        Args.AddPair('process_setpoints', SetCfg);
        Inc(NextId);
        CallToolExpectCode(Session, NextId, 'optimize_process', Args, 'invalid_project');

        Args := TJSONObject.Create;
        Args.AddPair('project', ProjectToJsonObject(CreateDefaultAdsProject));
        Args.AddPair('probe_index', TJSONNumber.Create(9));
        Args.AddPair('impacts', TJSONNumber.Create(50));
        Inc(NextId);
        CallToolExpectCode(Session, NextId, 'export_lammps', Args, 'invalid_argument');

        Args := TJSONObject.Create;
        Args.AddPair('job_id', 'fit-19700101-000000-dead');
        Args.AddPair('wait_s', TJSONNumber.Create(901));
        Inc(NextId);
        CallToolExpectCode(Session, NextId, 'job_wait', Args, 'invalid_argument');

        Inc(NextId);
        CallToolExpectCode(Session, NextId, 'load_project',
          TJSONObject.Create.AddPair('name', 'bad\sub'), 'invalid_argument');

        Inc(NextId);
        CallToolExpectCode(Session, NextId, 'load_project',
          TJSONObject.Create.AddPair('preset', 'no_such_preset'), 'not_found');

        Args := TJSONObject.Create;
        Args.AddPair('project', ProjectToJsonObject(CreateDefaultAdsProject));
        Args.AddPair('name', 'dup_proj');
        Inc(NextId);
        SaveRes := CallToolOk(Session, NextId, 'save_project', Args);
        SaveRes.Free;

        Args := TJSONObject.Create;
        Args.AddPair('project', ProjectToJsonObject(CreateDefaultAdsProject));
        Args.AddPair('name', 'dup_proj');
        Inc(NextId);
        CallToolExpectCode(Session, NextId, 'save_project', Args, 'already_exists');
      finally
        Session.Free;
      end;
    finally
      WorkDir.Free;
    end;
  finally
    Utf8NoBom.Free;
    if TDirectory.Exists(TempRoot) then
      TDirectory.Delete(TempRoot, True);
  end;
end;

procedure TTestMcpToolsV8.TestFitAndOptimizeSeededDeterminism;
var
  TempRoot, WorkRoot, CalPath, Job1Id, Job2Id, Opt1Id, Opt2Id: string;
  WorkDir: TWorkDir;
  Session: TMcpSession;
  NextId: Integer;
  Args, SubObj, WaitObj, Res1, Res2, SetProj, Targets, Cfg: TJSONObject;
  Chi2_1, Chi2_2, Param1, Param2, Cost1, Cost2, Rate1, Rate2: Double;
begin
  TempRoot := TPath.Combine(TPath.GetTempPath, 'PVDCalcMcpV8Determ_' + TGUID.NewGuid.ToString);
  WorkRoot := TPath.Combine(TempRoot, 'work');
  TDirectory.CreateDirectory(WorkRoot);
  NextId := 1;
  try
    WorkDir := TWorkDir.Create(WorkRoot);
    try
      WorkDir.EnsureLayout;
      CalPath := TPath.Combine(WorkDir.InboxDir, 'det_w.csv');
      WriteProfilm1DCsv(CalPath, [-20.0, 0.0, 20.0], [180.0, 220.0, 180.0]);

      Session := TMcpSession.Create(WorkDir, True);
      try
        Args := TJSONObject.Create;
        Args.AddPair('project', BuildFastWFitProjectJson('inbox\det_w.csv', 2, 1, 1000, 777, False));
        Args.AddPair('device', 'cpu');
        Inc(NextId);
        SubObj := CallToolOk(Session, NextId, 'fit_chamber', Args);
        try
          Assert.IsTrue(SubObj.GetValue<Int64>('seed') > 0, 'Omitted fit_chamber seed must draw positive seed');
          Job1Id := SubObj.GetValue<string>('job_id');
        finally
          SubObj.Free;
        end;
        WaitObj := WaitForJob(Session, NextId, Job1Id);
        WaitObj.Free;

        Args := TJSONObject.Create;
        Args.AddPair('project', BuildFastWFitProjectJson('inbox\det_w.csv', 8, 4, 8000, 777, False));
        Args.AddPair('seed', TJSONNumber.Create(777));
        Args.AddPair('device', 'cpu');
        Inc(NextId);
        SubObj := CallToolOk(Session, NextId, 'fit_chamber', Args);
        try
          Job1Id := SubObj.GetValue<string>('job_id');
          Assert.AreEqual(Int64(777), SubObj.GetValue<Int64>('seed'));
        finally
          SubObj.Free;
        end;

        Args := TJSONObject.Create;
        Args.AddPair('project', BuildFastWFitProjectJson('inbox\det_w.csv', 8, 4, 8000, 777, False));
        Args.AddPair('seed', TJSONNumber.Create(777));
        Args.AddPair('device', 'cpu');
        Inc(NextId);
        SubObj := CallToolOk(Session, NextId, 'fit_chamber', Args);
        try
          Job2Id := SubObj.GetValue<string>('job_id');
          Assert.AreEqual(Int64(777), SubObj.GetValue<Int64>('seed'));
        finally
          SubObj.Free;
        end;

        WaitObj := WaitForJob(Session, NextId, Job1Id);
        try
          Assert.AreEqual('finished', WaitObj.GetValue<string>('state'));
        finally
          WaitObj.Free;
        end;
        WaitObj := WaitForJob(Session, NextId, Job2Id);
        try
          Assert.AreEqual('finished', WaitObj.GetValue<string>('state'));
        finally
          WaitObj.Free;
        end;

        Res1 := FetchJobResultOk(Session, NextId, Job1Id);
        try
          Res2 := FetchJobResultOk(Session, NextId, Job2Id);
          try
            Chi2_1 := Res1.GetValue<Double>('best_chi2');
            Chi2_2 := Res2.GetValue<Double>('best_chi2');
            Param1 := (Res1.GetValue<TJSONArray>('fitted_params').Items[0] as TJSONObject).GetValue<Double>('value');
            Param2 := (Res2.GetValue<TJSONArray>('fitted_params').Items[0] as TJSONObject).GetValue<Double>('value');
            Assert.AreEqual(Chi2_1, Chi2_2, 0.0, 'Seeded fit_chamber best_chi2 must be bit-identical');
            Assert.AreEqual(Param1, Param2, 0.0, 'Seeded fit_chamber fitted_params[0].value must be bit-identical');
          finally
            Res2.Free;
          end;
        finally
          Res1.Free;
        end;

        SetProj := BuildFastWFitProjectJson('inbox\det_w.csv', 6, 3, 4000, 777, False);
        SetProj.RemovePair('calibration_datasets').Free;
        SetProj.RemovePair('fit_bounds').Free;
        Targets := TJSONObject.Create;
        Targets.AddPair('target_rate_As', TJSONNumber.Create(5.0));
        Cfg := TJSONObject.Create;
        Cfg.AddPair('targets', Targets);
        Args := TJSONObject.Create;
        Args.AddPair('project', SetProj);
        Args.AddPair('mode', 'process_setpoints');
        Args.AddPair('process_setpoints', Cfg);
        Args.AddPair('population', TJSONNumber.Create(6));
        Args.AddPair('iterations', TJSONNumber.Create(3));
        Args.AddPair('particles', TJSONNumber.Create(4000));
        Args.AddPair('seed', TJSONNumber.Create(777));
        Args.AddPair('device', 'cpu');
        Inc(NextId);
        SubObj := CallToolOk(Session, NextId, 'optimize_process', Args);
        try
          Opt1Id := SubObj.GetValue<string>('job_id');
        finally
          SubObj.Free;
        end;

        SetProj := BuildFastWFitProjectJson('inbox\det_w.csv', 6, 3, 4000, 777, False);
        SetProj.RemovePair('calibration_datasets').Free;
        SetProj.RemovePair('fit_bounds').Free;
        Targets := TJSONObject.Create;
        Targets.AddPair('target_rate_As', TJSONNumber.Create(5.0));
        Cfg := TJSONObject.Create;
        Cfg.AddPair('targets', Targets);
        Args := TJSONObject.Create;
        Args.AddPair('project', SetProj);
        Args.AddPair('mode', 'process_setpoints');
        Args.AddPair('process_setpoints', Cfg);
        Args.AddPair('population', TJSONNumber.Create(6));
        Args.AddPair('iterations', TJSONNumber.Create(3));
        Args.AddPair('particles', TJSONNumber.Create(4000));
        Args.AddPair('seed', TJSONNumber.Create(777));
        Args.AddPair('device', 'cpu');
        Inc(NextId);
        SubObj := CallToolOk(Session, NextId, 'optimize_process', Args);
        try
          Opt2Id := SubObj.GetValue<string>('job_id');
        finally
          SubObj.Free;
        end;

        WaitObj := WaitForJob(Session, NextId, Opt1Id);
        try
          Assert.AreEqual('finished', WaitObj.GetValue<string>('state'));
        finally
          WaitObj.Free;
        end;
        WaitObj := WaitForJob(Session, NextId, Opt2Id);
        try
          Assert.AreEqual('finished', WaitObj.GetValue<string>('state'));
        finally
          WaitObj.Free;
        end;

        Res1 := FetchJobResultOk(Session, NextId, Opt1Id);
        try
          Res2 := FetchJobResultOk(Session, NextId, Opt2Id);
          try
            Cost1 := Res1.GetValue<Double>('best_cost');
            Cost2 := Res2.GetValue<Double>('best_cost');
            Rate1 := Res1.GetValue<Double>('achieved_rate_As');
            Rate2 := Res2.GetValue<Double>('achieved_rate_As');
            Assert.AreEqual(Cost1, Cost2, 0.0, 'Seeded optimize_process best_cost must be bit-identical');
            Assert.AreEqual(Rate1, Rate2, 0.0, 'Seeded optimize_process achieved_rate_As must be bit-identical');
          finally
            Res2.Free;
          end;
        finally
          Res1.Free;
        end;
      finally
        Session.Free;
      end;
    finally
      WorkDir.Free;
    end;
  finally
    if TDirectory.Exists(TempRoot) then
      TDirectory.Delete(TempRoot, True);
  end;
end;

procedure TTestMcpToolsV8.TestFitChamberCancelSettlesCancelledFast;
var
  TempRoot, WorkRoot, CalPath, JobId: string;
  WorkDir: TWorkDir;
  Session: TMcpSession;
  NextId: Integer;
  Args, SubObj, StatusObj, CancelObj, WaitObj: TJSONObject;
  SW: TStopwatch;
  Tries: Integer;
  St: string;
begin
  TempRoot := TPath.Combine(TPath.GetTempPath, 'PVDCalcMcpV8Cancel_' + TGUID.NewGuid.ToString);
  WorkRoot := TPath.Combine(TempRoot, 'work');
  TDirectory.CreateDirectory(WorkRoot);
  NextId := 1;
  try
    WorkDir := TWorkDir.Create(WorkRoot);
    try
      WorkDir.EnsureLayout;
      CalPath := TPath.Combine(WorkDir.InboxDir, 'cancel_w.csv');
      WriteProfilm1DCsv(CalPath, [-20.0, 0.0, 20.0], [180.0, 220.0, 180.0]);

      Session := TMcpSession.Create(WorkDir, True);
      try
        Args := TJSONObject.Create;
        Args.AddPair('project', BuildFastWFitProjectJson('inbox\cancel_w.csv', 24, 200, 30000, 42, True));
        Args.AddPair('device', 'cpu');
        Inc(NextId);
        SubObj := CallToolOk(Session, NextId, 'fit_chamber', Args);
        try
          JobId := SubObj.GetValue<string>('job_id');
        finally
          SubObj.Free;
        end;

        for Tries := 1 to 100 do
        begin
          Inc(NextId);
          StatusObj := CallToolOk(Session, NextId, 'job_status',
            TJSONObject.Create.AddPair('job_id', JobId));
          try
            St := StatusObj.GetValue<string>('state');
          finally
            StatusObj.Free;
          end;
          if St <> 'queued' then
            Break;
          Sleep(20);
        end;

        SW := TStopwatch.StartNew;
        Inc(NextId);
        CancelObj := CallToolOk(Session, NextId, 'cancel_job',
          TJSONObject.Create.AddPair('job_id', JobId));
        CancelObj.Free;

        WaitObj := WaitForJob(Session, NextId, JobId, 10.0);
        SW.Stop;
        try
          Assert.AreEqual('cancelled', WaitObj.GetValue<string>('state'));
        finally
          WaitObj.Free;
        end;
        Assert.IsTrue(SW.ElapsedMilliseconds < 5000,
          Format('Cancelled job took %d ms to settle (expected < 5000 ms)', [SW.ElapsedMilliseconds]));

        Inc(NextId);
        CallToolExpectCode(Session, NextId, 'job_result',
          TJSONObject.Create.AddPair('job_id', JobId), 'job_cancelled');
      finally
        Session.Free;
      end;
    finally
      WorkDir.Free;
    end;
  finally
    if TDirectory.Exists(TempRoot) then
      TDirectory.Delete(TempRoot, True);
  end;
end;

procedure TTestMcpToolsV8.TestBenchmarkV8StdioProcessAndGpuSelfCheck;
var
  ExePath, TempRoot, WorkRoot, ErrLogPath, CmdLine, CalPath: string;
  SA: TSecurityAttributes;
  SI: TStartupInfoW;
  PI: TProcessInformation;
  InRead, InWrite, OutRead, OutWrite, ErrHandle: THandle;
  ReadBuf: TBytes;
  NextId: Integer;
  GpuName, GpuErr, JobId, StateStr: string;
  HasGpu: Boolean;
  ProjObj, InitResp, ListResp, DescObj, ServerObj: TJSONObject;
  FluxCpuObj, FluxGpuObj, FitArgs, FitSubObj, FitWaitObj, FitResObj: TJSONObject;
  CancelSubObj, StatusObj, CancelObj, CancelWaitObj: TJSONObject;
  ToolsArr: TJSONArray;
  MeanCpu, MeanGpu, RelDiff: Double;
  WaitRc, ExitCode: DWORD;
  Tries: Integer;

  procedure WriteLineUtf8(const ALine: string);
  var
    Bytes: TBytes;
    Written, Total: DWORD;
  begin
    Bytes := TEncoding.UTF8.GetBytes(ALine + #10);
    Total := 0;
    while Integer(Total) < Length(Bytes) do
    begin
      if not WriteFile(InWrite, Bytes[Total], DWORD(Length(Bytes)) - Total, Written, nil) then
        Assert.Fail('WriteFile to PVDCalcMCP stdin failed: ' + SysErrorMessage(GetLastError));
      Inc(Total, Written);
    end;
  end;

  function ReadLineUtf8(ATimeoutMs: DWORD): string;
  var
    SW: TStopwatch;
    Avail, BytesRead: DWORD;
    Chunk: TBytes;
    LfIdx, OldLen, LineEnd: Integer;
    LineBytes: TBytes;
  begin
    SW := TStopwatch.StartNew;
    while True do
    begin
      LfIdx := -1;
      for LineEnd := 0 to High(ReadBuf) do
        if ReadBuf[LineEnd] = 10 then
        begin
          LfIdx := LineEnd;
          Break;
        end;
      if LfIdx >= 0 then
      begin
        LineEnd := LfIdx;
        if (LineEnd > 0) and (ReadBuf[LineEnd - 1] = 13) then
          Dec(LineEnd);
        SetLength(LineBytes, LineEnd);
        if LineEnd > 0 then
          Move(ReadBuf[0], LineBytes[0], LineEnd);
        Result := TEncoding.UTF8.GetString(LineBytes);
        OldLen := Length(ReadBuf) - (LfIdx + 1);
        if OldLen > 0 then
          Move(ReadBuf[LfIdx + 1], ReadBuf[0], OldLen);
        SetLength(ReadBuf, OldLen);
        Exit;
      end;

      if SW.ElapsedMilliseconds >= ATimeoutMs then
        Assert.Fail(Format('Timed out waiting %d ms for PVDCalcMCP stdout response', [ATimeoutMs]));

      Avail := 0;
      if not PeekNamedPipe(OutRead, nil, 0, nil, @Avail, nil) then
      begin
        if GetLastError = ERROR_BROKEN_PIPE then
          Assert.Fail('PVDCalcMCP closed stdout unexpectedly (broken pipe)');
        Assert.Fail('PeekNamedPipe failed: ' + SysErrorMessage(GetLastError));
      end;

      if Avail = 0 then
      begin
        Sleep(10);
        Continue;
      end;

      SetLength(Chunk, Avail);
      if not ReadFile(OutRead, Chunk[0], Avail, BytesRead, nil) then
        Assert.Fail('ReadFile from PVDCalcMCP stdout failed: ' + SysErrorMessage(GetLastError));
      if BytesRead > 0 then
      begin
        OldLen := Length(ReadBuf);
        SetLength(ReadBuf, OldLen + Integer(BytesRead));
        Move(Chunk[0], ReadBuf[OldLen], BytesRead);
      end;
    end;
  end;

  function SendRpc(const AMethod: string; AParams: TJSONObject; ANotification: Boolean = False): TJSONObject;
  var
    ReqObj: TJSONObject;
    ReqId: Integer;
    Line: string;
    Parsed: TJSONValue;
  begin
    Result := nil;
    ReqObj := TJSONObject.Create;
    try
      ReqObj.AddPair('jsonrpc', '2.0');
      ReqId := 0;
      if not ANotification then
      begin
        Inc(NextId);
        ReqId := NextId;
        ReqObj.AddPair('id', TJSONNumber.Create(ReqId));
      end;
      ReqObj.AddPair('method', AMethod);
      if AParams <> nil then
        ReqObj.AddPair('params', AParams)
      else if AMethod = 'initialize' then
        ReqObj.AddPair('params', TJSONObject.Create);
      WriteLineUtf8(ReqObj.ToJSON);
    finally
      ReqObj.Free;
    end;

    if ANotification then
      Exit;

    Line := ReadLineUtf8(120000);
    Parsed := TJSONObject.ParseJSONValue(Line);
    Assert.IsNotNull(Parsed, 'Invalid JSON-RPC response line: ' + Line);
    try
      if not (Parsed is TJSONObject) then
        Assert.Fail('JSON-RPC response is not an object: ' + Line);
      Result := TJSONObject(Parsed);
      Assert.AreEqual(ReqId, Result.GetValue<Integer>('id', -1), 'Mismatched JSON-RPC response id');
    except
      Parsed.Free;
      raise;
    end;
  end;

  function CallPipeTool(const AToolName: string; AArgs: TJSONObject; AExpectError: Boolean = False): TJSONObject;
  var
    ParamsObj, RespObj, ResObj, ItemObj: TJSONObject;
    ContentArr: TJSONArray;
    TextPayload: string;
    Parsed: TJSONValue;
    IsErr: Boolean;
  begin
    ParamsObj := TJSONObject.Create;
    ParamsObj.AddPair('name', AToolName);
    if AArgs <> nil then
      ParamsObj.AddPair('arguments', AArgs)
    else
      ParamsObj.AddPair('arguments', TJSONObject.Create);
    RespObj := SendRpc('tools/call', ParamsObj);
    try
      Assert.IsNull(RespObj.Values['error'], 'JSON-RPC error on ' + AToolName + ': ' + RespObj.ToJSON);
      ResObj := RespObj.GetValue<TJSONObject>('result');
      IsErr := ResObj.GetValue<Boolean>('isError', False);
      ContentArr := ResObj.GetValue<TJSONArray>('content');
      ItemObj := ContentArr.Items[0] as TJSONObject;
      TextPayload := ItemObj.GetValue<string>('text');
      Parsed := TJSONObject.ParseJSONValue(TextPayload);
      Assert.IsNotNull(Parsed, 'Tool text payload is not JSON: ' + TextPayload);
      try
        if not (Parsed is TJSONObject) then
          Assert.Fail('Tool text payload is not a JSON object: ' + TextPayload);
        Result := TJSONObject(Parsed);
        if AExpectError then
          Assert.IsTrue(IsErr, 'Expected error for ' + AToolName + ' but got: ' + TextPayload)
        else if IsErr then
          Assert.Fail('Unexpected tool error for ' + AToolName + ': ' + TextPayload);
      except
        Parsed.Free;
        raise;
      end;
    finally
      RespObj.Free;
    end;
  end;

begin
  ExePath := TPath.Combine(TPath.GetDirectoryName(ParamStr(0)), 'PVDCalcMCP.exe');
  Assert.IsTrue(TFile.Exists(ExePath), 'PVDCalcMCP.exe not found: ' + ExePath);

  TempRoot := TPath.Combine(TPath.GetTempPath, 'PVDCalcMcpV8Proc_' + TGUID.NewGuid.ToString);
  WorkRoot := TPath.Combine(TempRoot, 'work');
  TDirectory.CreateDirectory(WorkRoot);
  TDirectory.CreateDirectory(TPath.Combine(WorkRoot, 'inbox'));
  ErrLogPath := TPath.Combine(TempRoot, 'stderr.log');
  NextId := 0;
  InRead := 0;
  InWrite := 0;
  OutRead := 0;
  OutWrite := 0;
  ErrHandle := INVALID_HANDLE_VALUE;
  FillChar(PI, SizeOf(PI), 0);
  try
    CalPath := TPath.Combine(TPath.Combine(WorkRoot, 'inbox'), 'v8_w.csv');
    WriteProfilm1DCsv(CalPath, [-20.0, 0.0, 20.0], [180.0, 220.0, 180.0]);

    FillChar(SA, SizeOf(SA), 0);
    SA.nLength := SizeOf(SA);
    SA.bInheritHandle := True;

    Assert.IsTrue(CreatePipe(InRead, InWrite, @SA, 0), 'CreatePipe stdin failed');
    Assert.IsTrue(SetHandleInformation(InWrite, HANDLE_FLAG_INHERIT, 0), 'SetHandleInformation stdin failed');
    Assert.IsTrue(CreatePipe(OutRead, OutWrite, @SA, 0), 'CreatePipe stdout failed');
    Assert.IsTrue(SetHandleInformation(OutRead, HANDLE_FLAG_INHERIT, 0), 'SetHandleInformation stdout failed');

    ErrHandle := CreateFileW(PWideChar(ErrLogPath), GENERIC_WRITE, FILE_SHARE_READ or FILE_SHARE_WRITE,
      @SA, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, 0);
    Assert.AreNotEqual(INVALID_HANDLE_VALUE, ErrHandle, 'CreateFile stderr.log failed');

    FillChar(SI, SizeOf(SI), 0);
    SI.cb := SizeOf(SI);
    SI.dwFlags := STARTF_USESTDHANDLES;
    SI.hStdInput := InRead;
    SI.hStdOutput := OutWrite;
    SI.hStdError := ErrHandle;

    CmdLine := Format('"%s" --workdir "%s"', [ExePath, WorkRoot]);
    UniqueString(CmdLine);
    Assert.IsTrue(
      CreateProcessW(nil, PWideChar(CmdLine), nil, nil, True, CREATE_NO_WINDOW,
        nil, PWideChar(TPath.GetDirectoryName(ExePath)), SI, PI),
      'CreateProcessW PVDCalcMCP.exe failed: ' + SysErrorMessage(GetLastError));

    CloseHandle(InRead);
    InRead := 0;
    CloseHandle(OutWrite);
    OutWrite := 0;
    CloseHandle(ErrHandle);
    ErrHandle := INVALID_HANDLE_VALUE;

    InitResp := SendRpc('initialize', nil);
    try
      Assert.AreEqual('pvdcalc',
        InitResp.GetValue<TJSONObject>('result').GetValue<TJSONObject>('serverInfo').GetValue<string>('name'));
    finally
      InitResp.Free;
    end;
    SendRpc('notifications/initialized', nil, True);

    ListResp := SendRpc('tools/list', nil);
    try
      ToolsArr := ListResp.GetValue<TJSONObject>('result').GetValue<TJSONArray>('tools');
      Assert.AreEqual(13, ToolsArr.Count, 'Expected 13 tools from PVDCalcMCP.exe');
    finally
      ListResp.Free;
    end;

    HasGpu := TGpuTransportEvaluator.Available(GpuName, GpuErr);
    DescObj := CallPipeTool('describe_server', TJSONObject.Create);
    try
      ServerObj := DescObj.GetValue<TJSONObject>('server');
      Assert.AreEqual('pvdcalc', ServerObj.GetValue<string>('name'));
      if HasGpu then
      begin
        Assert.IsFalse(ServerObj.Values['gpu'] is TJSONNull, 'Expected non-null gpu in describe_server');
        Assert.IsTrue(ServerObj.GetValue<Double>('gpu_self_check_thickness_rmse') <=
          TGpuTransportEvaluator.SelfCheckBound, 'GPU self-check thickness RMSE exceeded bound');
        Assert.IsTrue(ServerObj.GetValue<Double>('gpu_self_check_energy_rel_diff') <=
          TGpuTransportEvaluator.SelfCheckEnergyBound, 'GPU self-check energy rel diff exceeded bound');
      end;
    finally
      DescObj.Free;
    end;

    ProjObj := CallPipeTool('load_project', TJSONObject.Create.AddPair('preset', 'default_ads'));
    try
      var GpuEligibleProj := ProjObj.GetValue<TJSONObject>('project').Clone as TJSONObject;
      try
        GpuEligibleProj.RemovePair('md_probes').Free;
        GpuEligibleProj.AddPair('md_probes', TJSONArray.Create);
        var ChObj := GpuEligibleProj.GetValue<TJSONObject>('chamber');
        ChObj.RemovePair('blade_enabled').Free;
        ChObj.AddPair('blade_enabled', TJSONBool.Create(False));
        ChObj.RemovePair('substrate_width_x_mm').Free;
        ChObj.AddPair('substrate_width_x_mm', TJSONNumber.Create(80.0));
        ChObj.RemovePair('substrate_width_y_mm').Free;
        ChObj.AddPair('substrate_width_y_mm', TJSONNumber.Create(80.0));
        var SubObj := GpuEligibleProj.GetValue<TJSONObject>('substrate');
        SubObj.RemovePair('width_x_mm').Free;
        SubObj.AddPair('width_x_mm', TJSONNumber.Create(80.0));
        SubObj.RemovePair('width_y_mm').Free;
        SubObj.AddPair('width_y_mm', TJSONNumber.Create(80.0));
        var SimObj := GpuEligibleProj.GetValue<TJSONObject>('simulation');
        SimObj.RemovePair('grid_nx').Free;
        SimObj.AddPair('grid_nx', TJSONNumber.Create(16));
        SimObj.RemovePair('grid_ny').Free;
        SimObj.AddPair('grid_ny', TJSONNumber.Create(16));
        SimObj.RemovePair('record_blade_packets').Free;
        SimObj.AddPair('record_blade_packets', TJSONBool.Create(False));
        SimObj.RemovePair('use_time_sliced_blade').Free;
        SimObj.AddPair('use_time_sliced_blade', TJSONBool.Create(False));

        FluxCpuObj := CallPipeTool('calc_flux',
          TJSONObject.Create
            .AddPair('project', GpuEligibleProj.Clone as TJSONObject)
            .AddPair('particles', TJSONNumber.Create(2000000))
            .AddPair('seed', TJSONNumber.Create(42))
            .AddPair('device', 'cpu'));
        try
          Assert.AreEqual('CPU', FluxCpuObj.GetValue<string>('device_used'));
          MeanCpu := FluxCpuObj.GetValue<Double>('mean_thickness_A');
          Assert.IsTrue(MeanCpu > 0.0);
        finally
          FluxCpuObj.Free;
        end;

        if HasGpu then
        begin
          FluxGpuObj := CallPipeTool('calc_flux',
            TJSONObject.Create
              .AddPair('project', GpuEligibleProj.Clone as TJSONObject)
              .AddPair('particles', TJSONNumber.Create(2000000))
              .AddPair('seed', TJSONNumber.Create(42))
              .AddPair('device', 'gpu'));
          try
            Assert.IsTrue(FluxGpuObj.GetValue<string>('device_used').StartsWith('GPU:'),
              'Expected GPU device_used, got: ' + FluxGpuObj.GetValue<string>('device_used'));
            MeanGpu := FluxGpuObj.GetValue<Double>('mean_thickness_A');
            RelDiff := Abs(MeanGpu - MeanCpu) / Max(1.0e-12, MeanCpu);
            Assert.IsTrue(RelDiff < 0.05,
              Format('GPU vs CPU mean thickness mismatch: gpu=%.4f cpu=%.4f rel=%.4f',
                [MeanGpu, MeanCpu, RelDiff]));
          finally
            FluxGpuObj.Free;
          end;
        end;
      finally
        GpuEligibleProj.Free;
      end;
    finally
      ProjObj.Free;
    end;

    FitArgs := TJSONObject.Create;
    FitArgs.AddPair('project', BuildFastWFitProjectJson('inbox\v8_w.csv', 6, 3, 4000, 101, True));
    FitArgs.AddPair('device', 'cpu');
    FitSubObj := CallPipeTool('fit_chamber', FitArgs);
    try
      JobId := FitSubObj.GetValue<string>('job_id');
    finally
      FitSubObj.Free;
    end;

    FitWaitObj := CallPipeTool('job_wait',
      TJSONObject.Create.AddPair('job_id', JobId).AddPair('wait_s', TJSONNumber.Create(60.0)));
    try
      Assert.AreEqual('finished', FitWaitObj.GetValue<string>('state'));
    finally
      FitWaitObj.Free;
    end;

    FitResObj := CallPipeTool('job_result', TJSONObject.Create.AddPair('job_id', JobId));
    try
      Assert.IsTrue(FitResObj.GetValue<Double>('best_chi2') >= 0.0);
    finally
      FitResObj.Free;
    end;

    FitArgs := TJSONObject.Create;
    FitArgs.AddPair('project', BuildFastWFitProjectJson('inbox\v8_w.csv', 24, 200, 30000, 42, True));
    FitArgs.AddPair('device', 'cpu');
    CancelSubObj := CallPipeTool('fit_chamber', FitArgs);
    try
      JobId := CancelSubObj.GetValue<string>('job_id');
    finally
      CancelSubObj.Free;
    end;

    for Tries := 1 to 100 do
    begin
      StatusObj := CallPipeTool('job_status', TJSONObject.Create.AddPair('job_id', JobId));
      try
        StateStr := StatusObj.GetValue<string>('state');
      finally
        StatusObj.Free;
      end;
      if StateStr <> 'queued' then
        Break;
      Sleep(20);
    end;

    CancelObj := CallPipeTool('cancel_job', TJSONObject.Create.AddPair('job_id', JobId));
    CancelObj.Free;

    CancelWaitObj := CallPipeTool('job_wait',
      TJSONObject.Create.AddPair('job_id', JobId).AddPair('wait_s', TJSONNumber.Create(10.0)));
    try
      Assert.AreEqual('cancelled', CancelWaitObj.GetValue<string>('state'));
    finally
      CancelWaitObj.Free;
    end;

    CloseHandle(InWrite);
    InWrite := 0;

    WaitRc := WaitForSingleObject(PI.hProcess, 10000);
    Assert.AreEqual(WAIT_OBJECT_0, WaitRc, 'PVDCalcMCP.exe did not exit within 10 s after stdin close');
    Assert.IsTrue(GetExitCodeProcess(PI.hProcess, ExitCode), 'GetExitCodeProcess failed');
    Assert.AreEqual(DWORD(0), ExitCode, 'PVDCalcMCP.exe returned non-zero exit code');
  finally
    if InRead <> 0 then CloseHandle(InRead);
    if InWrite <> 0 then CloseHandle(InWrite);
    if OutRead <> 0 then CloseHandle(OutRead);
    if OutWrite <> 0 then CloseHandle(OutWrite);
    if ErrHandle <> INVALID_HANDLE_VALUE then CloseHandle(ErrHandle);
    if PI.hProcess <> 0 then
    begin
      if WaitForSingleObject(PI.hProcess, 0) <> WAIT_OBJECT_0 then
        TerminateProcess(PI.hProcess, 1);
      CloseHandle(PI.hProcess);
    end;
    if PI.hThread <> 0 then CloseHandle(PI.hThread);
    if TDirectory.Exists(TempRoot) then
      TDirectory.Delete(TempRoot, True);
  end;
end;

procedure TTestMcpToolsV8.TestCalcFluxGpuDemandFailsWithMdProbes;
var
  TempRoot, WorkRoot: string;
  WorkDir: TWorkDir;
  Session: TMcpSession;
  Proj: TPvdProject;
  Args: TJSONObject;
begin
  TempRoot := TPath.Combine(TPath.GetTempPath, 'PVDCalcMcpGpuProbe_' + TGUID.NewGuid.ToString);
  WorkRoot := TPath.Combine(TempRoot, 'work');
  TDirectory.CreateDirectory(WorkRoot);
  try
    WorkDir := TWorkDir.Create(WorkRoot);
    try
      WorkDir.EnsureLayout;
      Session := TMcpSession.Create(WorkDir, True);
      try
        Proj := CreateDefaultAdsProject;
        Proj.Simulation.NumParticles := 1000;
        Proj.Simulation.GridNx := 8;
        Proj.Simulation.GridNy := 8;
        Proj.Chamber.BladeEnabled := True;
        Proj.Simulation.UseTimeSlicedBlade := True;
        SetLength(Proj.MdProbes, 1);
        Proj.MdProbes[0] := Default(TMdProbeSpec);
        Proj.MdProbes[0].Name := 'center';
        Proj.MdProbes[0].XMm := 0.0;
        Proj.MdProbes[0].YMm := 0.0;
        Proj.MdProbes[0].RadiusMm := 5.0;

        Args := TJSONObject.Create;
        Args.AddPair('project', ProjectToJsonObject(Proj));
        Args.AddPair('device', 'gpu');
        CallToolExpectCode(Session, 1, 'calc_flux', Args, 'gpu_unavailable');
      finally
        Session.Free;
      end;
    finally
      WorkDir.Free;
    end;
  finally
    if TDirectory.Exists(TempRoot) then
      TDirectory.Delete(TempRoot, True);
  end;
end;

procedure TTestMcpToolsV8.TestNonReactiveCalcFluxUsesEnergyScaledYield;
var
  TempRoot, WorkRoot: string;
  WorkDir: TWorkDir;
  Session: TMcpSession;
  Lib: TMaterialLibrary;
  RuMat: TMaterialEntry;
  Proj: TPvdProject;
  Args, Res300, Res500: TJSONObject;
  Thick300, Thick500, Ratio, ExpectedScale: Double;
begin
  TempRoot := TPath.Combine(TPath.GetTempPath, 'PVDCalcMcpYieldScale_' + TGUID.NewGuid.ToString);
  WorkRoot := TPath.Combine(TempRoot, 'work');
  TDirectory.CreateDirectory(WorkRoot);
  try
    Lib := TMaterialLibrary.Create;
    try
      Lib.LoadFromFile(ResolveDataFilePath('materials.json'));
      Assert.IsTrue(Lib.FindBySymbol('Ru', RuMat));
    finally
      Lib.Free;
    end;
    ExpectedScale := ComputeYamamuraYieldScale(RuMat, 300.0);

    WorkDir := TWorkDir.Create(WorkRoot);
    try
      WorkDir.EnsureLayout;
      Session := TMcpSession.Create(WorkDir, True);
      try
        Proj := CreateDefaultAdsProject;
        Proj.Name := 'MCP_NonReactive_Ru_Scale';
        Proj.Chamber.BladeEnabled := False;
        Proj.Chamber.ChimneyEnabled := False;
        Proj.Chamber.ChamberRadiusMm := 350.0;
        Proj.Chamber.SubstrateWidthXMm := 400.0;
        Proj.Chamber.SubstrateWidthYMm := 400.0;
        Proj.Chamber.HolderAreaMm2 := 160000.0;
        Proj.Sources[0].Name := 'Ru_4in';
        Proj.Sources[0].MaterialSymbol := 'Ru';
        Proj.Sources[0].Pose.LiftZMm := 1.0;
        Proj.Sources[0].IonCurrentA := 0.05;
        Proj.Sources[0].DischargePowerW := 15.0;
        Proj.Gas.PressureArMTorr := 0.0;
        Proj.Gas.PressureO2MTorr := 0.0;
        Proj.Gas.PressureN2MTorr := 0.0;
        Proj.Gas.FlowO2Sccm := 0.0;
        Proj.Gas.FlowN2Sccm := 0.0;
        Proj.Reactive.Enabled := False;
        Proj.Substrate.WidthXMm := 400.0;
        Proj.Substrate.WidthYMm := 400.0;
        Proj.Substrate.HolderAreaMm2 := 160000.0;
        Proj.Substrate.Motion := smRotate;
        Proj.Substrate.IncludeResputtering := False;
        Proj.Substrate.IncludeIonBiasResputtering := False;
        Proj.MdProbes := nil;
        Proj.BladeTrajectory.TimesSec := nil;
        Proj.BladeTrajectory.BladePosXMm := nil;
        Proj.Simulation.GridNx := 10;
        Proj.Simulation.GridNy := 10;
        Proj.Simulation.NumParticles := 20000;
        Proj.Simulation.DepositionTimeSec := 100.0;
        Proj.Simulation.Seed := 42;
        Proj.Simulation.UseGPU := False;

        Args := TJSONObject.Create;
        Args.AddPair('project', ProjectToJsonObject(Proj));
        Args.AddPair('device', 'cpu');
        Res300 := CallToolOk(Session, 1, 'calc_flux', Args);
        try
          Thick300 := Res300.GetValue<Double>('mean_thickness_A');
        finally
          Res300.Free;
        end;

        Proj.Sources[0].DischargePowerW := 25.0;
        Args := TJSONObject.Create;
        Args.AddPair('project', ProjectToJsonObject(Proj));
        Args.AddPair('device', 'cpu');
        Res500 := CallToolOk(Session, 2, 'calc_flux', Args);
        try
          Thick500 := Res500.GetValue<Double>('mean_thickness_A');
        finally
          Res500.Free;
        end;

        Assert.IsTrue(Thick500 > 0.0);
        Ratio := Thick300 / Thick500;
        Assert.IsTrue(Abs(Ratio - ExpectedScale) / ExpectedScale < 5.0e-3,
          Format('Expected MCP non-reactive Ru thickness ratio %.6f, got %.6f', [ExpectedScale, Ratio]));
      finally
        Session.Free;
      end;
    finally
      WorkDir.Free;
    end;
  finally
    if TDirectory.Exists(TempRoot) then
      TDirectory.Delete(TempRoot, True);
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestMcpToolsV8);

end.
