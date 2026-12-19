unit Test.McpProtocolSandbox;

interface

uses
  Winapi.Windows,
  System.SysUtils, System.Classes, System.IOUtils, System.JSON, System.Math,
  System.Generics.Collections,
  DUnitX.TestFramework,
  PVDCalc.Types,
  PVDCalc.ProjectIO,
  PVDCalc.McpServer;

type
  [TestFixture]
  TMcpProtocolSandboxTests = class
  private
    procedure AssertMcpErrorCode(const AExpectedCode: string; const AProc: TProc);
  public
    [Test]
    procedure TestWorkDirSandboxAllowReadAndInboxGuard;
    [Test]
    procedure TestProtocolNotificationsPingErrorsAndJournalCompaction;
    [Test]
    procedure TestP0PathHardeningAndJunctionEscape;
  end;

implementation

procedure TMcpProtocolSandboxTests.AssertMcpErrorCode(const AExpectedCode: string;
  const AProc: TProc);
var
  CaughtCode: string;
begin
  CaughtCode := '';
  try
    AProc();
    Assert.Fail('Expected EMCPError with code ' + AExpectedCode + ' but no exception was raised');
  except
    on E: EMCPError do
      CaughtCode := E.Code;
  end;
  Assert.AreEqual(AExpectedCode, CaughtCode);
end;

procedure TMcpProtocolSandboxTests.TestWorkDirSandboxAllowReadAndInboxGuard;
var
  TempRoot, WorkRoot, ExtDir, ExtEvilDir, WorkEvilDir: string;
  ExtFile, ExtEvilFile, ExtMissingFile, InboxFile, RelResolved, UnmappedDrive: string;
  DriveCh: Char;
  WorkDir: TWorkDir;
  Proj: TPvdProject;
  Utf8NoBom: TUTF8Encoding;
begin
  TempRoot := TPath.Combine(TPath.GetTempPath, 'PVDCalcMcpSandbox_' + TGuid.NewGuid.ToString);
  WorkRoot := TPath.Combine(TempRoot, 'work');
  WorkEvilDir := TPath.Combine(TempRoot, 'work_evil');
  ExtDir := TPath.Combine(TempRoot, 'ext_read');
  ExtEvilDir := TPath.Combine(TempRoot, 'ext_read_evil');
  TDirectory.CreateDirectory(WorkRoot);
  TDirectory.CreateDirectory(WorkEvilDir);
  TDirectory.CreateDirectory(ExtDir);
  TDirectory.CreateDirectory(ExtEvilDir);
  Utf8NoBom := TUTF8Encoding.Create(False);
  try
    AssertMcpErrorCode('invalid_argument',
      procedure
      var
        W: TWorkDir;
      begin
        W := TWorkDir.CreateFromArgs([]);
        W.Free;
      end);

    AssertMcpErrorCode('invalid_argument',
      procedure
      var
        W: TWorkDir;
      begin
        W := TWorkDir.CreateFromArgs(['--workdir', WorkRoot, '--unknown-flag']);
        W.Free;
      end);

    AssertMcpErrorCode('invalid_argument',
      procedure
      var
        W: TWorkDir;
      begin
        W := TWorkDir.CreateFromArgs(['--workdir', 'relative_dir']);
        W.Free;
      end);

    AssertMcpErrorCode('invalid_argument',
      procedure
      var
        W: TWorkDir;
      begin
        W := TWorkDir.CreateFromArgs(['--workdir', 'C:subdir']);
        W.Free;
      end);

    AssertMcpErrorCode('invalid_argument',
      procedure
      var
        W: TWorkDir;
      begin
        W := TWorkDir.Create('C:subdir');
        W.Free;
      end);

    AssertMcpErrorCode('invalid_argument',
      procedure
      var
        W: TWorkDir;
      begin
        W := TWorkDir.Create(WorkRoot, ['C:subdir']);
        W.Free;
      end);

    AssertMcpErrorCode('invalid_argument',
      procedure
      var
        W: TWorkDir;
      begin
        W := TWorkDir.Create(TPath.Combine(TempRoot, 'bad*dir'));
        W.Free;
      end);

    WorkDir := TWorkDir.CreateFromArgs(['--workdir', WorkRoot, '--allow-read=' + ExtDir]);
    try
      WorkDir.EnsureLayout;
      Assert.IsTrue(TDirectory.Exists(WorkDir.ProjectsDir));
      Assert.IsTrue(TDirectory.Exists(WorkDir.JobsDir));
      Assert.IsTrue(TDirectory.Exists(WorkDir.InboxDir));
      Assert.IsTrue(TDirectory.Exists(WorkDir.OutputsDir));
      Assert.IsTrue(TDirectory.Exists(WorkDir.LogDir));
      Assert.AreEqual<Integer>(1, Length(WorkDir.AllowReadRoots));

      RelResolved := WorkDir.ResolvePath('projects\a.pvdx', True);
      Assert.AreEqual(TPath.Combine(WorkDir.ProjectsDir, 'a.pvdx'), RelResolved);
      Assert.AreEqual(RelResolved, WorkDir.ResolvePath('projects/a.pvdx', False));

      AssertMcpErrorCode('path_outside_workdir',
        procedure begin WorkDir.ResolvePath('..\..\x.pvdx', False); end);
      AssertMcpErrorCode('path_outside_workdir',
        procedure begin WorkDir.ResolvePath('..\..\x.pvdx', True); end);
      AssertMcpErrorCode('path_outside_workdir',
        procedure begin WorkDir.ResolvePath('C:\Windows\win.ini', False); end);
      AssertMcpErrorCode('path_outside_workdir',
        procedure begin WorkDir.ResolvePath('C:\Windows\win.ini', True); end);
      AssertMcpErrorCode('path_outside_workdir',
        procedure begin WorkDir.ResolvePath('\\server\share\a.pvdx', False); end);
      AssertMcpErrorCode('path_outside_workdir',
        procedure begin WorkDir.ResolvePath('\\server\share\a.pvdx', True); end);
      AssertMcpErrorCode('path_outside_workdir',
        procedure begin WorkDir.ResolvePath(TPath.Combine(WorkEvilDir, 'a.pvdx'), False); end);
      AssertMcpErrorCode('path_outside_workdir',
        procedure begin WorkDir.ResolvePath('C:subdir', False); end);
      AssertMcpErrorCode('path_outside_workdir',
        procedure begin WorkDir.ResolvePath('C:subdir', True); end);
      AssertMcpErrorCode('invalid_argument',
        procedure begin WorkDir.ResolvePath('a*b.pvdx', False); end);
      AssertMcpErrorCode('invalid_argument',
        procedure begin WorkDir.ResolvePath('a*b.pvdx', True); end);
      AssertMcpErrorCode('path_outside_workdir',
        procedure begin WorkDir.ResolveProjectReadPath(WorkDir.ProjectsDir, 'C:subdir'); end);
      AssertMcpErrorCode('invalid_argument',
        procedure begin WorkDir.ResolveProjectReadPath(WorkDir.ProjectsDir, 'a*b.pvdx'); end);

      InboxFile := TPath.Combine(WorkDir.InboxDir, 's1.pvdx');
      TFile.WriteAllText(InboxFile, '{}', Utf8NoBom);
      AssertMcpErrorCode('inbox_readonly',
        procedure begin WorkDir.ResolvePath('inbox\s1.pvdx', True); end);
      Assert.AreEqual(InboxFile, WorkDir.ResolvePath('inbox\s1.pvdx', False));

      ExtFile := TPath.Combine(ExtDir, 'scan.csv');
      ExtEvilFile := TPath.Combine(ExtEvilDir, 'evil.csv');
      ExtMissingFile := TPath.Combine(ExtDir, 'missing.csv');
      TFile.WriteAllText(ExtFile, 'x,y' + sLineBreak + '0,10' + sLineBreak, Utf8NoBom);
      TFile.WriteAllText(ExtEvilFile, 'x,y' + sLineBreak + '0,10' + sLineBreak, Utf8NoBom);

      Assert.AreEqual(ExtFile, WorkDir.ResolvePath(ExtFile, False));
      AssertMcpErrorCode('path_outside_workdir',
        procedure begin WorkDir.ResolvePath(ExtFile, True); end);
      AssertMcpErrorCode('path_outside_workdir',
        procedure begin WorkDir.ResolvePath(ExtEvilFile, False); end);

      Proj := CreateDefaultAdsC310Project;
      Proj.Sources[0].UseImportedBField := True;
      Proj.Sources[0].BFieldCsvPath := ExtFile;
      SetLength(Proj.CalibrationDatasets, 1);
      Proj.CalibrationDatasets[0] := Default(TCalibrationDatasetSpec);
      Proj.CalibrationDatasets[0].Name := 'ds1';
      Proj.CalibrationDatasets[0].Kind := cdkProfilmProfile;
      Proj.CalibrationDatasets[0].Enabled := True;
      Proj.CalibrationDatasets[0].Weight := 1.0;
      Proj.CalibrationDatasets[0].FilePath := ExtFile;
      Proj.CalibrationDatasets[0].TelemetryLogPath := ExtFile;
      Proj.CalibrationDatasets[0].RecipePath := ExtFile;
      WorkDir.ValidateProjectPaths(Proj, WorkDir.ProjectsDir, True);
      Assert.AreEqual(ExtFile, Proj.Sources[0].BFieldCsvPath);
      Assert.AreEqual(ExtFile, Proj.CalibrationDatasets[0].FilePath);

      Proj.CalibrationDatasets[0].FilePath := ExtEvilFile;
      AssertMcpErrorCode('path_outside_workdir',
        procedure begin WorkDir.ValidateProjectPaths(Proj, WorkDir.ProjectsDir, True); end);

      Proj.CalibrationDatasets[0].FilePath := '..\..\outside.csv';
      AssertMcpErrorCode('path_outside_workdir',
        procedure begin WorkDir.ValidateProjectPaths(Proj, WorkDir.ProjectsDir, False); end);

      Proj.CalibrationDatasets[0].FilePath := ExtMissingFile;
      AssertMcpErrorCode('not_found',
        procedure begin WorkDir.ValidateProjectPaths(Proj, WorkDir.ProjectsDir, True); end);
    finally
      WorkDir.Free;
    end;

    UnmappedDrive := '';
    for DriveCh := 'Z' downto 'D' do
      if GetDriveTypeW(PWideChar(string(DriveCh) + ':\')) = DRIVE_NO_ROOT_DIR then
      begin
        UnmappedDrive := DriveCh + ':';
        Break;
      end;
    Assert.IsTrue(UnmappedDrive <> '', 'No unmapped drive letter available for drive-root sandbox test');

    WorkDir := TWorkDir.Create(UnmappedDrive + '\');
    try
      Assert.AreEqual(UnmappedDrive, WorkDir.Root);
      Assert.AreEqual(UnmappedDrive + '\projects', WorkDir.ProjectsDir);
      Assert.AreEqual(UnmappedDrive + '\jobs', WorkDir.JobsDir);
      Assert.AreEqual(UnmappedDrive + '\inbox', WorkDir.InboxDir);
      Assert.AreEqual(UnmappedDrive + '\outputs', WorkDir.OutputsDir);
      Assert.AreEqual(UnmappedDrive + '\log', WorkDir.LogDir);
      Assert.AreEqual(UnmappedDrive + '\projects\a.pvdx', WorkDir.ResolvePath('projects\a.pvdx', False));
      Assert.AreEqual(UnmappedDrive + '\projects\a.pvdx', WorkDir.ResolvePath('projects\a.pvdx', True));
      Assert.AreEqual(UnmappedDrive + '\projects\a.pvdx', WorkDir.ResolveProjectReadPath(WorkDir.Root, 'projects\a.pvdx'));
      Assert.AreEqual('projects\a.pvdx', WorkDir.RelativePath(UnmappedDrive + '\projects\a.pvdx'));
    finally
      WorkDir.Free;
    end;
  finally
    Utf8NoBom.Free;
    if TDirectory.Exists(TempRoot) then
      TDirectory.Delete(TempRoot, True);
  end;
end;

procedure TMcpProtocolSandboxTests.TestProtocolNotificationsPingErrorsAndJournalCompaction;
var
  TempRoot, SampleFile, ExpectedSha: string;
  WorkDir: TWorkDir;
  Session: TMcpSession;
  Resp, Diag: string;
  Handled: Boolean;
  Schema, RespObj, ResultObj, ErrObj, ServerInfo, ToolPayload, ItemObj: TJSONObject;
  ToolsArr, ContentArr, LinesArr: TJSONArray;
  RawBytes: TBytes;
  JournalLines: TArray<string>;
  Line1, Line2, Line3, Line4, ValObj, AtomicObj, HostArgsObj, BadCharArgsObj, CompactedObj: TJSONObject;
  HostArr, BadCharArr: TJSONArray;
  HostOutsideFile: string;
  Idx: Integer;
  NumVal: TJSONNumber;
  FinVal: TJSONValue;
  StampDir, StampId, AtomicPath: string;
  AtomicBytes: TBytes;
  Utf8NoBom: TUTF8Encoding;
begin
  TempRoot := TPath.Combine(TPath.GetTempPath, 'PVDCalcMcpProto_' + TGuid.NewGuid.ToString);
  TDirectory.CreateDirectory(TempRoot);
  Utf8NoBom := TUTF8Encoding.Create(False);
  try
    WorkDir := TWorkDir.Create(TempRoot);
    try
      WorkDir.EnsureLayout;
      SampleFile := TPath.Combine(WorkDir.OutputsDir, 'sample.txt');
      TFile.WriteAllText(SampleFile, 'pvdcalc-journal-sha256-payload', Utf8NoBom);
      ExpectedSha := FileSHA256(SampleFile);

      Session := TMcpSession.Create(WorkDir, False);
      try
        Schema := SchemaObject([]);
        AddProp(Schema, 'n', 'integer', 'Array length');
        Session.Registry.Register(
          'echo_array',
          'Returns a 100-element array with a sibling file key.',
          Schema,
          function(const AParams: TJSONObject): TJSONObject
          var
            Arr: TJSONArray;
            I, Count: Integer;
          begin
            Count := JSONArgs.OptInt(AParams, 'n', 100);
            Result := TJSONObject.Create;
            Result.AddPair('file', 'outputs\sample.txt');
            Arr := TJSONArray.Create;
            for I := 0 to Count - 1 do
              Arr.Add(I);
            Result.AddPair('values', Arr);
          end);

        Handled := Session.HandleLine('{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}', Resp, Diag);
        Assert.IsTrue(Handled);
        Assert.AreEqual('', Diag);
        RespObj := TJSONObject.ParseJSONValue(Resp) as TJSONObject;
        try
          Assert.IsNotNull(RespObj);
          ResultObj := RespObj.GetValue<TJSONObject>('result');
          Assert.AreEqual('2024-11-05', ResultObj.GetValue<string>('protocolVersion'));
          ServerInfo := ResultObj.GetValue<TJSONObject>('serverInfo');
          Assert.AreEqual('pvdcalc', ServerInfo.GetValue<string>('name'));
        finally
          RespObj.Free;
        end;

        Handled := Session.HandleLine('{"jsonrpc":"2.0","method":"notifications/initialized"}', Resp, Diag);
        Assert.IsFalse(Handled);
        Assert.AreEqual('', Resp);
        Assert.AreEqual('', Diag);

        Handled := Session.HandleLine('{"jsonrpc":"2.0","id":2,"method":"ping"}', Resp, Diag);
        Assert.IsTrue(Handled);
        RespObj := TJSONObject.ParseJSONValue(Resp) as TJSONObject;
        try
          ResultObj := RespObj.GetValue<TJSONObject>('result');
          Assert.IsNotNull(ResultObj);
          Assert.AreEqual(0, ResultObj.Count);
        finally
          RespObj.Free;
        end;

        Handled := Session.HandleLine('{"jsonrpc":"2.0","id":3,"method":"tools/list"}', Resp, Diag);
        Assert.IsTrue(Handled);
        RespObj := TJSONObject.ParseJSONValue(Resp) as TJSONObject;
        try
          ResultObj := RespObj.GetValue<TJSONObject>('result');
          ToolsArr := ResultObj.GetValue<TJSONArray>('tools');
          Assert.AreEqual(1, ToolsArr.Count);
          Assert.AreEqual('echo_array', (ToolsArr.Items[0] as TJSONObject).GetValue<string>('name'));
        finally
          RespObj.Free;
        end;

        Handled := Session.HandleLine(
          '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"echo_array","arguments":{"n":100}}}',
          Resp, Diag);
        Assert.IsTrue(Handled);
        RespObj := TJSONObject.ParseJSONValue(Resp) as TJSONObject;
        try
          ResultObj := RespObj.GetValue<TJSONObject>('result');
          Assert.IsNull(ResultObj.FindValue('isError'));
          ContentArr := ResultObj.GetValue<TJSONArray>('content');
          ItemObj := ContentArr.Items[0] as TJSONObject;
          ToolPayload := TJSONObject.ParseJSONValue(ItemObj.GetValue<string>('text')) as TJSONObject;
          try
            LinesArr := ToolPayload.GetValue<TJSONArray>('values');
            Assert.AreEqual(100, LinesArr.Count);
          finally
            ToolPayload.Free;
          end;
        finally
          RespObj.Free;
        end;

        Handled := Session.HandleLine(
          '{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"nonexistent_tool","arguments":{}}}',
          Resp, Diag);
        Assert.IsTrue(Handled);
        RespObj := TJSONObject.ParseJSONValue(Resp) as TJSONObject;
        try
          ErrObj := RespObj.GetValue<TJSONObject>('error');
          Assert.IsNotNull(ErrObj);
          Assert.AreEqual(-32602, ErrObj.GetValue<Integer>('code'));
        finally
          RespObj.Free;
        end;

        Handled := Session.HandleLine('{"jsonrpc":"2.0","id":6,"method":"resources/list"}', Resp, Diag);
        Assert.IsTrue(Handled);
        RespObj := TJSONObject.ParseJSONValue(Resp) as TJSONObject;
        try
          ErrObj := RespObj.GetValue<TJSONObject>('error');
          Assert.AreEqual(-32601, ErrObj.GetValue<Integer>('code'));
        finally
          RespObj.Free;
        end;

        Handled := Session.HandleLine('{malformed json', Resp, Diag);
        Assert.IsTrue(Handled);
        RespObj := TJSONObject.ParseJSONValue(Resp) as TJSONObject;
        try
          ErrObj := RespObj.GetValue<TJSONObject>('error');
          Assert.IsNotNull(ErrObj);
          Assert.AreEqual(-32700, ErrObj.GetValue<Integer>('code'));
        finally
          RespObj.Free;
        end;
        Assert.IsTrue(Diag <> '');

        Assert.AreEqual(1, Session.Registry.Count);
        NumVal := JSONArgs.SafeNum(NaN);
        try
          Assert.AreEqual(0.0, NumVal.AsDouble, 1.0e-12);
        finally
          NumVal.Free;
        end;
        FinVal := JSONArgs.FiniteOrNull(Infinity);
        try
          Assert.IsTrue(FinVal is TJSONNull);
        finally
          FinVal.Free;
        end;
        FinVal := JSONArgs.FiniteOrNull(3.5);
        try
          Assert.IsTrue(FinVal is TJSONNumber);
          Assert.AreEqual(3.5, (FinVal as TJSONNumber).AsDouble, 1.0e-12);
        finally
          FinVal.Free;
        end;

        ValObj := TJSONObject.ParseJSONValue(
          '{"s":1e5,"f":100.0,"u":18446744073709551615,"maxd":9007199254740992.0,"neg":-1,"frac":1.5,"overd":9007199254740994.0,"big":1e20}') as TJSONObject;
        try
          Assert.AreEqual<UInt64>(100000, JSONArgs.OptUInt64(ValObj, 's', 0));
          Assert.AreEqual<UInt64>(100, JSONArgs.OptUInt64(ValObj, 'f', 0));
          Assert.AreEqual<UInt64>(High(UInt64), JSONArgs.OptUInt64(ValObj, 'u', 0));
          Assert.AreEqual<UInt64>(9007199254740992, JSONArgs.OptUInt64(ValObj, 'maxd', 0));
          AssertMcpErrorCode('invalid_argument',
            procedure begin JSONArgs.OptUInt64(ValObj, 'neg', 0); end);
          AssertMcpErrorCode('invalid_argument',
            procedure begin JSONArgs.OptUInt64(ValObj, 'frac', 0); end);
          AssertMcpErrorCode('invalid_argument',
            procedure begin JSONArgs.OptUInt64(ValObj, 'overd', 0); end);
          AssertMcpErrorCode('invalid_argument',
            procedure begin JSONArgs.OptUInt64(ValObj, 'big', 0); end);
        finally
          ValObj.Free;
        end;

        StampDir := NewStampFolder(WorkDir.OutputsDir, 'calc', StampId);
        Assert.IsTrue(TDirectory.Exists(StampDir));
        Assert.IsTrue(StampId.StartsWith('calc-'));
        AtomicPath := TPath.Combine(StampDir, 'atomic.json');
        AtomicObj := TJSONObject.Create;
        try
          AtomicObj.AddPair('ok', TJSONBool.Create(True));
          WriteJSONFileAtomic(AtomicPath, AtomicObj);
        finally
          AtomicObj.Free;
        end;
        Assert.IsTrue(TFile.Exists(AtomicPath));
        AtomicBytes := TFile.ReadAllBytes(AtomicPath);
        Assert.IsTrue(Length(AtomicBytes) >= 2);
        Assert.IsFalse((Length(AtomicBytes) >= 3) and (AtomicBytes[0] = $EF) and
          (AtomicBytes[1] = $BB) and (AtomicBytes[2] = $BF));

        Assert.IsTrue(TFile.Exists(Session.Journal.Path));
        RawBytes := TFile.ReadAllBytes(Session.Journal.Path);
        Assert.IsTrue(Length(RawBytes) >= 3);
        Assert.IsFalse((RawBytes[0] = $EF) and (RawBytes[1] = $BB) and (RawBytes[2] = $BF),
          'calls.jsonl must not contain a UTF-8 BOM');

        JournalLines := TFile.ReadAllLines(Session.Journal.Path, Utf8NoBom);
        Assert.AreEqual<Integer>(2, Length(JournalLines));

        Line1 := TJSONObject.ParseJSONValue(JournalLines[0]) as TJSONObject;
        try
          Assert.AreEqual('echo_array', Line1.GetValue<string>('tool'));
          ResultObj := Line1.GetValue<TJSONObject>('result');
          ValObj := ResultObj.GetValue<TJSONObject>('values');
          Assert.AreEqual(100, ValObj.GetValue<Integer>('_len'));
          Assert.AreEqual(ExpectedSha, ValObj.GetValue<string>('_sha256'));
        finally
          Line1.Free;
        end;

        Line2 := TJSONObject.ParseJSONValue(JournalLines[1]) as TJSONObject;
        try
          Assert.AreEqual('nonexistent_tool', Line2.GetValue<string>('tool'));
          ErrObj := Line2.GetValue<TJSONObject>('error');
          Assert.AreEqual('tool_not_found', ErrObj.GetValue<string>('code'));
        finally
          Line2.Free;
        end;

        HostOutsideFile := TPath.Combine(TPath.GetTempPath, 'PVDCalcMcpHost_' + TGuid.NewGuid.ToString + '.txt');
        TFile.WriteAllText(HostOutsideFile, 'secret-host-content', Utf8NoBom);
        try
          HostArgsObj := TJSONObject.Create;
          BadCharArgsObj := TJSONObject.Create;
          try
            HostArgsObj.AddPair('file', HostOutsideFile);
            HostArr := TJSONArray.Create;
            for Idx := 0 to 79 do
              HostArr.Add(Idx);
            HostArgsObj.AddPair('values', HostArr);
            Session.Journal.LogCall('untrusted_host_probe', HostArgsObj, nil, nil, 1);

            CompactedObj := CompactForJournal(HostArgsObj, WorkDir.Root) as TJSONObject;
            try
              ValObj := CompactedObj.GetValue<TJSONObject>('values');
              Assert.AreEqual(80, ValObj.GetValue<Integer>('_len'));
              Assert.IsNull(ValObj.Values['_sha256']);
            finally
              CompactedObj.Free;
            end;

            BadCharArgsObj.AddPair('file', 'bad*name.dat');
            BadCharArr := TJSONArray.Create;
            for Idx := 0 to 79 do
              BadCharArr.Add(Idx);
            BadCharArgsObj.AddPair('values', BadCharArr);
            Session.Journal.LogCall('untrusted_bad_chars', BadCharArgsObj, nil, nil, 2);
          finally
            BadCharArgsObj.Free;
            HostArgsObj.Free;
          end;
        finally
          if TFile.Exists(HostOutsideFile) then
            TFile.Delete(HostOutsideFile);
        end;

        JournalLines := TFile.ReadAllLines(Session.Journal.Path, Utf8NoBom);
        Assert.AreEqual<Integer>(4, Length(JournalLines));

        Line3 := TJSONObject.ParseJSONValue(JournalLines[2]) as TJSONObject;
        try
          Assert.AreEqual('untrusted_host_probe', Line3.GetValue<string>('tool'));
          ValObj := Line3.GetValue<TJSONObject>('args').GetValue<TJSONObject>('values');
          Assert.AreEqual(80, ValObj.GetValue<Integer>('_len'));
          Assert.IsNull(ValObj.Values['_sha256']);
        finally
          Line3.Free;
        end;

        Line4 := TJSONObject.ParseJSONValue(JournalLines[3]) as TJSONObject;
        try
          Assert.AreEqual('untrusted_bad_chars', Line4.GetValue<string>('tool'));
          ValObj := Line4.GetValue<TJSONObject>('args').GetValue<TJSONObject>('values');
          Assert.AreEqual(80, ValObj.GetValue<Integer>('_len'));
          Assert.IsNull(ValObj.Values['_sha256']);
        finally
          Line4.Free;
        end;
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

procedure TMcpProtocolSandboxTests.TestP0PathHardeningAndJunctionEscape;
var
  TempRoot, WorkRoot, OutsideDir, LinkPath, CmdLine: string;
  WorkDir: TWorkDir;
  SI: TStartupInfoW;
  PI: TProcessInformation;
  ExitCode: DWORD;
  JunctionCreated: Boolean;
begin
  TempRoot := TPath.Combine(TPath.GetTempPath, 'PVDCalcMcpP0_' + TGUID.NewGuid.ToString);
  WorkRoot := TPath.Combine(TempRoot, 'work');
  OutsideDir := TPath.Combine(TempRoot, 'outside');
  TDirectory.CreateDirectory(WorkRoot);
  TDirectory.CreateDirectory(OutsideDir);
  TFile.WriteAllText(TPath.Combine(OutsideDir, 'secret.pvdx'), '{}');
  LinkPath := '';
  JunctionCreated := False;
  try
    WorkDir := TWorkDir.Create(WorkRoot);
    try
      WorkDir.EnsureLayout;

      AssertMcpErrorCode('invalid_argument',
        procedure begin WorkDir.ResolvePath('inbox.\evil.pvdx', True); end);
      AssertMcpErrorCode('invalid_argument',
        procedure begin WorkDir.ResolvePath('inbox \evil.pvdx', True); end);
      AssertMcpErrorCode('invalid_argument',
        procedure begin WorkDir.ResolvePath('projects\a.pvdx:stream', False); end);
      AssertMcpErrorCode('invalid_argument',
        procedure begin WorkDir.ResolvePath('projects\CON.pvdx', True); end);
      AssertMcpErrorCode('path_outside_workdir',
        procedure begin WorkDir.ResolvePath('\\.\C:\Windows\win.ini', False); end);
      AssertMcpErrorCode('path_outside_workdir',
        procedure begin WorkDir.ResolvePath('log\calls.jsonl', True); end);
      AssertMcpErrorCode('path_outside_workdir',
        procedure begin WorkDir.ResolvePath('jobs\x', True); end);

      LinkPath := TPath.Combine(WorkDir.ProjectsDir, 'junc_escape');
      CmdLine := Format('cmd.exe /c mklink /J "%s" "%s"', [LinkPath, OutsideDir]);
      UniqueString(CmdLine);
      SI := Default(TStartupInfoW);
      SI.cb := SizeOf(SI);
      PI := Default(TProcessInformation);
      if CreateProcessW(nil, PWideChar(CmdLine), nil, nil, False, CREATE_NO_WINDOW, nil, nil, SI, PI) then
      begin
        try
          WaitForSingleObject(PI.hProcess, 5000);
          ExitCode := 1;
          GetExitCodeProcess(PI.hProcess, ExitCode);
          JunctionCreated := (ExitCode = 0) and TDirectory.Exists(LinkPath);
        finally
          CloseHandle(PI.hThread);
          CloseHandle(PI.hProcess);
        end;
      end;

      Assert.IsTrue(JunctionCreated, 'Failed to create NTFS test junction');
      AssertMcpErrorCode('path_outside_workdir',
        procedure begin WorkDir.ResolvePath('projects\junc_escape\secret.pvdx', False); end);
      AssertMcpErrorCode('path_outside_workdir',
        procedure begin WorkDir.ResolvePath('projects\junc_escape\new.pvdx', True); end);
    finally
      WorkDir.Free;
    end;
  finally
    if JunctionCreated and (LinkPath <> '') and TDirectory.Exists(LinkPath) then
      RemoveDirectoryW(PWideChar(LinkPath));
    if TDirectory.Exists(TempRoot) then
      TDirectory.Delete(TempRoot, True);
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TMcpProtocolSandboxTests);

end.
