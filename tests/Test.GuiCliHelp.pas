unit Test.GuiCliHelp;

interface

uses
  Winapi.Windows,
  System.SysUtils, System.Classes, System.IOUtils, System.StrUtils,
  System.JSON, System.RegularExpressions,
  DUnitX.TestFramework,
  PVDCalc.Types,
  PVDCalc.ProjectIO,
  PVDCalc.CliRunner,
  frm_Main;

type
  [TestFixture]
  TGuiCliHelpTests = class
  private
    function RunCliCapture(const AArgs: TArray<string>;
      out AStdOut, AStdErr: string): Integer;
    function FindStagedHelpDir: string;
    function FindGuiExePath: string;
  public
    [Test]
    procedure TestCliGuiDryRunAndValidationErrors;
    [Test]
    procedure TestHeadlessGuiExeProcessSmoke;
    [Test]
    procedure TestHelpManualFilesRelativeLinksAndSvgIcons;
    [Test]
    procedure TestHelpDomainTerminologyHygiene;
  end;

implementation

const
  HELP_HTML_FILES: array[0..6] of string = (
    'index.html',
    'getting-started.html',
    'physics-reactive-target.html',
    'physics-transport-blade.html',
    'physics-bipolar-sheath.html',
    'calibration-and-lammps.html',
    'verification-and-references.html'
  );

  HELP_ICON_FILES: array[0..13] of string = (
    'new_preset.svg',
    'open_project.svg',
    'save_project.svg',
    'save_as.svg',
    'run_calc.svg',
    'reactive_sweep.svg',
    'run_fit.svg',
    'optimize.svg',
    'cancel.svg',
    'export_lammps.svg',
    'materials_db.svg',
    'gpu_device.svg',
    'help_manual.svg',
    'about.svg'
  );

function TGuiCliHelpTests.RunCliCapture(const AArgs: TArray<string>;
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

function TGuiCliHelpTests.FindStagedHelpDir: string;
begin
  Result := TPath.Combine(ExtractFileDir(ParamStr(0)), 'Help');
end;

function TGuiCliHelpTests.FindGuiExePath: string;
var
  ExeDir, Candidate: string;
begin
  ExeDir := ExtractFileDir(ParamStr(0));
  Candidate := TPath.Combine(ExeDir, 'PVDCalc.exe');
  if TFile.Exists(Candidate) then
    Exit(Candidate);
  Candidate := TPath.GetFullPath(TPath.Combine(ExeDir, '..\Release\PVDCalc.exe'));
  if TFile.Exists(Candidate) then
    Exit(Candidate);
  Candidate := TPath.GetFullPath(TPath.Combine(ExeDir, '..\..\..\..\out\bin\Win64\Release\PVDCalc.exe'));
  if TFile.Exists(Candidate) then
    Exit(Candidate);
  Candidate := TPath.GetFullPath(TPath.Combine(ExeDir, '..\..\out\bin\PVDCalc.exe'));
  Result := Candidate;
end;

procedure TGuiCliHelpTests.TestCliGuiDryRunAndValidationErrors;
var
  ExitCode: Integer;
  StdOut, StdErr: string;
  JsonVal: TJSONValue;
  JsonObj: TJSONObject;
  LaunchedVal: Boolean;
  GuiExeStr, ProjectStr: string;
  DefaultPvdxPath, TempDir, MissingPath, InvalidPvdxPath: string;
  Proj: TPvdProject;
  ProjJson, ChamberObj: TJSONObject;
  Enc: TUTF8Encoding;
begin
  ExitCode := RunCliCapture(['gui', '--dry-run'], StdOut, StdErr);
  Assert.AreEqual(0, ExitCode, 'gui --dry-run must exit 0. StdErr: ' + StdErr);

  JsonVal := TJSONObject.ParseJSONValue(Trim(StdOut));
  Assert.IsNotNull(JsonVal, 'gui --dry-run stdout must be valid JSON: ' + StdOut);
  try
    Assert.IsTrue(JsonVal is TJSONObject, 'gui --dry-run JSON root must be an object');
    JsonObj := TJSONObject(JsonVal);
    Assert.AreEqual('ok', JsonObj.GetValue<string>('status'));
    Assert.IsTrue(JsonObj.TryGetValue<Boolean>('launched', LaunchedVal));
    Assert.IsFalse(LaunchedVal, 'gui --dry-run must report launched=false');
    Assert.IsTrue(JsonObj.TryGetValue<string>('gui_exe', GuiExeStr));
    Assert.IsTrue(TFile.Exists(GuiExeStr), 'Reported gui_exe must exist: ' + GuiExeStr);
  finally
    JsonVal.Free;
  end;

  DefaultPvdxPath := ResolveDataFilePath('default_ads_c310.pvdx');
  Assert.IsTrue(TFile.Exists(DefaultPvdxPath), 'Default preset must exist: ' + DefaultPvdxPath);

  ExitCode := RunCliCapture(['gui', DefaultPvdxPath, '--dry-run'], StdOut, StdErr);
  Assert.AreEqual(0, ExitCode, 'gui <default.pvdx> --dry-run must exit 0. StdErr: ' + StdErr);

  JsonVal := TJSONObject.ParseJSONValue(Trim(StdOut));
  Assert.IsNotNull(JsonVal, 'gui <project> --dry-run stdout must be valid JSON: ' + StdOut);
  try
    JsonObj := TJSONObject(JsonVal);
    Assert.AreEqual('ok', JsonObj.GetValue<string>('status'));
    Assert.IsTrue(JsonObj.TryGetValue<Boolean>('launched', LaunchedVal));
    Assert.IsFalse(LaunchedVal);
    Assert.IsTrue(JsonObj.TryGetValue<string>('project', ProjectStr));
    Assert.IsTrue(SameText(TPath.GetFullPath(DefaultPvdxPath), ProjectStr),
      'project field must equal full path of supplied .pvdx: ' + ProjectStr);
  finally
    JsonVal.Free;
  end;

  TempDir := TPath.Combine(TPath.GetTempPath, 'PVDCalcGuiCliTest_' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(TempDir);
  try
    MissingPath := TPath.Combine(TempDir, 'does_not_exist.pvdx');
    ExitCode := RunCliCapture(['gui', MissingPath, '--dry-run'], StdOut, StdErr);
    Assert.AreEqual(1, ExitCode, 'gui with missing project file must exit 1');

    InvalidPvdxPath := TPath.Combine(TempDir, 'invalid_chamber.pvdx');
    Proj := CreateDefaultAdsC310Project;
    ProjJson := ProjectToJsonObject(Proj);
    try
      ChamberObj := ProjJson.GetValue<TJSONObject>('chamber');
      ChamberObj.RemovePair('chamber_radius_mm').Free;
      ChamberObj.AddPair('chamber_radius_mm', TJSONNumber.Create(-5));
      Enc := TUTF8Encoding.Create(False);
      try
        TFile.WriteAllText(InvalidPvdxPath, ProjJson.Format(2), Enc);
      finally
        Enc.Free;
      end;
    finally
      ProjJson.Free;
    end;

    ExitCode := RunCliCapture(['gui', InvalidPvdxPath, '--dry-run'], StdOut, StdErr);
    Assert.AreEqual(2, ExitCode, 'gui with invalid project (.pvdx) must exit 2');
    Assert.IsTrue(ContainsText(StdErr, 'Validation error'),
      'gui validation failure must report error on stderr: ' + StdErr);
  finally
    if TDirectory.Exists(TempDir) then
      TDirectory.Delete(TempDir, True);
  end;

  ExitCode := RunCliCapture(['--help'], StdOut, StdErr);
  Assert.AreEqual(0, ExitCode, '--help must exit 0');
  Assert.IsTrue(ContainsText(StdOut, 'PVDCalcCLI gui'),
    '--help usage must document PVDCalcCLI gui');
end;

procedure TGuiCliHelpTests.TestHeadlessGuiExeProcessSmoke;
var
  GuiExePath, DefaultPvdxPath, MissingPvdxPath, CmdLine: string;
  SI: TStartupInfoW;
  PI: TProcessInformation;
  WaitRes, ProcExitCode: DWORD;
begin
  GuiExePath := FindGuiExePath;
  Assert.IsTrue(TFile.Exists(GuiExePath), 'PVDCalc.exe must exist at: ' + GuiExePath);

  DefaultPvdxPath := ResolveDataFilePath('default_ads_c310.pvdx');
  Assert.IsTrue(TFile.Exists(DefaultPvdxPath), 'Default preset must exist: ' + DefaultPvdxPath);

  CmdLine := Format('"%s" --headless-smoke "%s"', [GuiExePath, TPath.GetFullPath(DefaultPvdxPath)]);
  UniqueString(CmdLine);

  ZeroMemory(@SI, SizeOf(SI));
  SI.cb := SizeOf(SI);
  ZeroMemory(@PI, SizeOf(PI));

  Assert.IsTrue(
    CreateProcessW(
      PChar(GuiExePath),
      PChar(CmdLine),
      nil,
      nil,
      False,
      CREATE_NO_WINDOW,
      nil,
      PChar(ExtractFileDir(GuiExePath)),
      SI,
      PI),
    Format('CreateProcessW failed for PVDCalc.exe (GLE=%d)', [GetLastError]));
  try
    WaitRes := WaitForSingleObject(PI.hProcess, 30000);
    if WaitRes <> WAIT_OBJECT_0 then
    begin
      TerminateProcess(PI.hProcess, 1);
      Assert.Fail('PVDCalc.exe --headless-smoke timed out after 30 s');
    end;
    ProcExitCode := 999;
    Assert.IsTrue(GetExitCodeProcess(PI.hProcess, ProcExitCode),
      'GetExitCodeProcess failed');
    Assert.AreEqual(DWORD(0), ProcExitCode,
      Format('PVDCalc.exe --headless-smoke exited with code %d', [ProcExitCode]));
  finally
    CloseHandle(PI.hThread);
    CloseHandle(PI.hProcess);
  end;

  MissingPvdxPath := TPath.Combine(TPath.GetTempPath,
    'PVDCalcMissingSmoke_' + TGUID.NewGuid.ToString + '.pvdx');
  CmdLine := Format('"%s" --headless-smoke "%s"', [GuiExePath, MissingPvdxPath]);
  UniqueString(CmdLine);

  ZeroMemory(@SI, SizeOf(SI));
  SI.cb := SizeOf(SI);
  ZeroMemory(@PI, SizeOf(PI));

  Assert.IsTrue(
    CreateProcessW(
      PChar(GuiExePath),
      PChar(CmdLine),
      nil,
      nil,
      False,
      CREATE_NO_WINDOW,
      nil,
      PChar(ExtractFileDir(GuiExePath)),
      SI,
      PI),
    Format('CreateProcessW failed for missing-file smoke test (GLE=%d)', [GetLastError]));
  try
    WaitRes := WaitForSingleObject(PI.hProcess, 15000);
    if WaitRes <> WAIT_OBJECT_0 then
    begin
      TerminateProcess(PI.hProcess, 1);
      Assert.Fail('PVDCalc.exe --headless-smoke <missing> timed out after 15 s');
    end;
    ProcExitCode := 999;
    Assert.IsTrue(GetExitCodeProcess(PI.hProcess, ProcExitCode),
      'GetExitCodeProcess failed for missing-file smoke test');
    Assert.AreEqual(DWORD(1), ProcExitCode,
      Format('PVDCalc.exe --headless-smoke with missing .pvdx must exit 1, got %d', [ProcExitCode]));
  finally
    CloseHandle(PI.hThread);
    CloseHandle(PI.hProcess);
  end;
end;

procedure TGuiCliHelpTests.TestHelpManualFilesRelativeLinksAndSvgIcons;
var
  ResolvedIndex, HelpDir, FilePath, HtmlText, Target, CleanTarget, TargetPath: string;
  FileName, IconName: string;
  AttrRegex, CdnLinkRegex, CdnScriptRegex: TRegEx;
  Matches: TMatchCollection;
  M: TMatch;
  FragPos, QueryPos: Integer;
begin
  ResolvedIndex := TfrmMain.ResolveHelpIndexPath;
  Assert.IsTrue(ResolvedIndex <> '', 'TfrmMain.ResolveHelpIndexPath must return non-empty path');
  Assert.IsTrue(TFile.Exists(ResolvedIndex), 'Resolved Help index must exist: ' + ResolvedIndex);

  HelpDir := FindStagedHelpDir;
  Assert.IsTrue(TDirectory.Exists(HelpDir), 'Staged Help directory must exist: ' + HelpDir);
  Assert.IsTrue(SameText(TPath.GetFullPath(TPath.Combine(HelpDir, 'index.html')),
    TPath.GetFullPath(ResolvedIndex)),
    'ResolveHelpIndexPath must prefer staged out\bin\Help\index.html');

  Assert.IsTrue(TFile.Exists(TPath.Combine(HelpDir, 'css\style.css')),
    'Missing staged Help\css\style.css');
  Assert.IsTrue(TFile.Exists(TPath.Combine(HelpDir, 'images\logo.png')),
    'Missing staged Help\images\logo.png');

  for IconName in HELP_ICON_FILES do
    Assert.IsTrue(TFile.Exists(TPath.Combine(HelpDir, 'icons\' + IconName)),
      'Missing staged SVG icon: icons\' + IconName);

  AttrRegex := TRegEx.Create('(?:href|src)\s*=\s*"([^"]+)"', [roIgnoreCase]);
  CdnLinkRegex := TRegEx.Create('<link\b[^>]*\bhref\s*=\s*"https?://', [roIgnoreCase]);
  CdnScriptRegex := TRegEx.Create('<script\b[^>]*\bsrc\s*=\s*"https?://', [roIgnoreCase]);

  for FileName in HELP_HTML_FILES do
  begin
    FilePath := TPath.Combine(HelpDir, FileName);
    Assert.IsTrue(TFile.Exists(FilePath), 'Missing staged HTML manual chapter: ' + FileName);

    HtmlText := TFile.ReadAllText(FilePath, TEncoding.UTF8);
    Assert.IsFalse(CdnLinkRegex.IsMatch(HtmlText),
      FileName + ' must not load external HTTP/HTTPS <link> resources');
    Assert.IsFalse(CdnScriptRegex.IsMatch(HtmlText),
      FileName + ' must not load external HTTP/HTTPS <script> resources');

    Matches := AttrRegex.Matches(HtmlText);
    for M in Matches do
    begin
      Target := Trim(M.Groups[1].Value);
      if (Target = '') or StartsText('#', Target) or
         StartsText('http://', Target) or StartsText('https://', Target) or
         StartsText('mailto:', Target) or StartsText('javascript:', Target) or
         StartsText('data:', Target) then
        Continue;

      CleanTarget := Target;
      FragPos := Pos('#', CleanTarget);
      if FragPos > 0 then
        CleanTarget := Copy(CleanTarget, 1, FragPos - 1);
      QueryPos := Pos('?', CleanTarget);
      if QueryPos > 0 then
        CleanTarget := Copy(CleanTarget, 1, QueryPos - 1);
      if CleanTarget = '' then
        Continue;

      CleanTarget := StringReplace(CleanTarget, '/', '\', [rfReplaceAll]);
      TargetPath := TPath.GetFullPath(TPath.Combine(HelpDir, CleanTarget));
      Assert.IsTrue(TFile.Exists(TargetPath),
        Format('%s references missing relative target "%s" (%s)', [FileName, Target, TargetPath]));
    end;
  end;
end;

procedure TGuiCliHelpTests.TestHelpDomainTerminologyHygiene;
var
  HelpDir, FileName, FilePath, TextContent, BannedTerm: string;
  HasSubstrate, HasSpecimen, HasAngstrom: Boolean;
begin
  HelpDir := FindStagedHelpDir;
  Assert.IsTrue(TDirectory.Exists(HelpDir), 'Staged Help directory must exist: ' + HelpDir);

  BannedTerm := 'cou' + 'pon';
  HasSubstrate := False;
  HasSpecimen := False;
  HasAngstrom := False;

  FilePath := TPath.Combine(HelpDir, 'css\style.css');
  Assert.IsTrue(TFile.Exists(FilePath), 'Missing staged Help\css\style.css');
  TextContent := TFile.ReadAllText(FilePath, TEncoding.UTF8);
  Assert.IsFalse(ContainsText(TextContent, BannedTerm),
    'Help\css\style.css contains forbidden terminology');

  for FileName in HELP_HTML_FILES do
  begin
    FilePath := TPath.Combine(HelpDir, FileName);
    Assert.IsTrue(TFile.Exists(FilePath), 'Missing staged HTML chapter: ' + FileName);
    TextContent := TFile.ReadAllText(FilePath, TEncoding.UTF8);
    Assert.IsFalse(ContainsText(TextContent, BannedTerm),
      FileName + ' contains forbidden terminology');
    if ContainsText(TextContent, 'substrate') then
      HasSubstrate := True;
    if ContainsText(TextContent, 'specimen') then
      HasSpecimen := True;
    if ContainsText(TextContent, '&Aring;') or (Pos(WideChar($00C5), TextContent) > 0) then
      HasAngstrom := True;
  end;

  Assert.IsTrue(HasSubstrate, 'Help manual must use canonical "substrate" terminology');
  Assert.IsTrue(HasSpecimen, 'Help manual must use canonical "specimen" terminology');
  Assert.IsTrue(HasAngstrom, 'Help manual must use canonical Angstrom thickness notation');
end;

initialization
  TDUnitX.RegisterTestFixture(TGuiCliHelpTests);

end.
