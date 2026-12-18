unit PVDCalc.McpServer;

interface

uses
  System.SysUtils, System.Classes, System.IOUtils, System.JSON,
  System.SyncObjs, System.Generics.Collections,
  PVDCalc.ProjectIO;

const
  PVDCALC_SERVER_NAME = 'pvdcalc';
  PVDCALC_SERVER_VERSION = '1.0.0';
  MCP_PROTOCOL_VERSION = '2024-11-05';
  JOURNAL_MAX_ARRAY = 64;

type
  EMCPError = class(Exception)
  private
    FCode: string;
    FDetail: string;
  public
    constructor Create(const ACode, AMessage: string; const ADetail: string = ''); reintroduce;
    property Code: string read FCode;
    property Detail: string read FDetail;
  end;

  JSONArgs = record
    class function Has(const P: TJSONObject; const Key: string): Boolean; static;
    class function OptStr(const P: TJSONObject; const Key: string; const Default: string = ''): string; static;
    class function OptFloat(const P: TJSONObject; const Key: string; Default: Double = 0.0): Double; static;
    class function OptInt(const P: TJSONObject; const Key: string; Default: Integer = 0): Integer; static;
    class function OptInt64(const P: TJSONObject; const Key: string; Default: Int64 = 0): Int64; static;
    class function OptUInt64(const P: TJSONObject; const Key: string; Default: UInt64 = 0): UInt64; static;
    class function OptBool(const P: TJSONObject; const Key: string; Default: Boolean = False): Boolean; static;
    class function ReqStr(const P: TJSONObject; const Key: string): string; static;
    class function ReqFloat(const P: TJSONObject; const Key: string): Double; static;
    class function ReqInt(const P: TJSONObject; const Key: string): Integer; static;
    class function ReqObj(const P: TJSONObject; const Key: string): TJSONObject; static;
    class function ReqArr(const P: TJSONObject; const Key: string): TJSONArray; static;
    class function OptObj(const P: TJSONObject; const Key: string): TJSONObject; static;
    class function OptArr(const P: TJSONObject; const Key: string): TJSONArray; static;
    class function SafeNum(const V: Double): TJSONNumber; static;
    class function FiniteOrNull(const V: Double): TJSONValue; static;
  end;

  TWorkDir = class
  private
    FRoot: string;
    FAllowReadRoots: TArray<string>;
    function IsAllowedReadPath(const AFullPath: string): Boolean;
  public
    constructor Create(const ARoot: string; const AAllowReadRoots: TArray<string> = nil);
    class function CreateFromArgs(const AArgs: TArray<string>): TWorkDir;
    class function CreateFromCommandLine: TWorkDir;
    procedure EnsureLayout;
    function ResolvePath(const APath: string; AForWrite: Boolean): string;
    function ResolveProjectReadPath(const AProjectBaseDir, ASubPath: string): string;
    procedure ValidateProjectPaths(var AProject: TPvdProject; const AProjectBaseDir: string;
      ARequireFilesExist: Boolean);
    function RelativePath(const AAbsPath: string): string;
    function ProjectsDir: string;
    function JobsDir: string;
    function InboxDir: string;
    function OutputsDir: string;
    function LogDir: string;
    function AllowReadRoots: TArray<string>;
    property Root: string read FRoot;
  end;

  TJournal = class
  private
    FPath: string;
    FWorkDirRoot: string;
    FLock: TCriticalSection;
    procedure WriteLine(const AObj: TJSONObject);
  public
    constructor Create(const ALogDir: string; const AWorkDirRoot: string = '');
    destructor Destroy; override;
    procedure LogCall(const ATool: string; const AArgs, AResultObj, AErrorObj: TJSONObject;
      AElapsedMs: Int64);
    procedure LogEvent(const AKind: string; const AData: TJSONObject);
    property Path: string read FPath;
  end;

  TMCPRequest = record
    Id: TJSONValue;
    Method: string;
    Params: TJSONObject;
    IsNotification: Boolean;
    RawJSON: TJSONObject;
  end;

  TMCPProtocol = class
  public
    class function ParseRequest(const ALine: string; out AReq: TMCPRequest): Boolean;
    class function MakeResult(const AId: TJSONValue; const AResult: TJSONValue): string;
    class function MakeError(const AId: TJSONValue; ACode: Integer; const AMsg: string): string;
    class function MakeToolResult(const AId: TJSONValue; const AContent: string): string;
    class function MakeToolError(const AId: TJSONValue; const AErrorMsg: string): string;
    class function MakeInitializeResult(const AId: TJSONValue): string;
    class function MakeToolsListResult(const AId: TJSONValue; const ATools: TJSONArray): string;
  end;

  TToolHandler = reference to function(const AParams: TJSONObject): TJSONObject;

  TToolDef = record
    Name: string;
    Description: string;
    InputSchema: TJSONObject;
    Handler: TToolHandler;
  end;

  TToolRegistry = class
  private
    FTools: TList<TToolDef>;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Register(const AName, ADescription: string; AInputSchema: TJSONObject;
      AHandler: TToolHandler);
    function GetToolsList: TJSONArray;
    function Summaries: TJSONArray;
    function Execute(const AToolName: string; const AParams: TJSONObject): TJSONObject;
    function HasTool(const AName: string): Boolean;
    function Count: Integer;
  end;

  TMcpSession = class
  private
    FWorkDir: TWorkDir;
    FJournal: TJournal;
    FJobs: TObject;
    FRegistry: TToolRegistry;
  public
    constructor Create(AWorkDir: TWorkDir; ARegisterTools: Boolean = True);
    destructor Destroy; override;
    function HandleLine(const ALine: string; out AResponse: string; out ADiagnostic: string): Boolean;
    property WorkDir: TWorkDir read FWorkDir;
    property Journal: TJournal read FJournal;
    property Registry: TToolRegistry read FRegistry;
  end;

function MCPErrorJSON(const ACode, AMsg, ADetail: string): TJSONObject;
function EnsureBaseDirForCombine(const ARoot: string): string;
function FileSHA256(const APath: string): string;
function FileSizeOf(const APath: string): Int64;
function FileModifiedUTC(const APath: string): string;
function NowUTCString: string;
function NewStampFolder(const AParentDir, APrefix: string; out AFolderId: string): string;
procedure WriteJSONFileAtomic(const APath: string; const AValue: TJSONValue);
function CompactForJournal(const AValue: TJSONValue; const AWorkDirRoot: string = ''): TJSONValue;

function SchemaObject(const ARequired: array of string): TJSONObject;
procedure AddProp(ASchema: TJSONObject; const AName, ATypeName, ADescription: string);
procedure AddEnumProp(ASchema: TJSONObject; const AName, ADescription: string;
  const AValues: array of string);
procedure AddRefProp(ASchema: TJSONObject; const AName, ADescription: string; ADef: TJSONObject);
function ArraySchema(AItems: TJSONObject): TJSONObject;
function StringArraySchema: TJSONObject;

procedure RunServer;

implementation

uses
  Winapi.Windows, System.Hash, System.DateUtils, System.Diagnostics,
  System.StrUtils, System.Math,
  PVDCalc.McpJobs, PVDCalc.McpTools;

function EnsureBaseDirForCombine(const ARoot: string): string;
begin
  if ARoot.EndsWith(':') then
    Result := ARoot + '\'
  else
    Result := ARoot;
end;

function IsPathInsideRoot(const AFullPath, ARoot: string): Boolean;
begin
  if ARoot = '' then
    Exit(False);
  if ARoot.EndsWith(':') then
    Result := SameText(AFullPath, ARoot + '\') or StartsText(ARoot + '\', AFullPath)
  else
    Result := SameText(AFullPath, ARoot) or StartsText(ARoot + '\', AFullPath);
end;

function IsStrictAbsolutePath(const ASlashNormalized: string): Boolean;
begin
  if ASlashNormalized.StartsWith('\\') then
    Result := (Length(ASlashNormalized) >= 5) and (ASlashNormalized[3] <> '\')
  else
    Result := (Length(ASlashNormalized) >= 3) and
      CharInSet(ASlashNormalized[1], ['A'..'Z', 'a'..'z']) and
      (ASlashNormalized[2] = ':') and
      (ASlashNormalized[3] = '\');
end;

function HasDriveOrRootPrefix(const ASlashNormalized: string): Boolean;
begin
  Result := ASlashNormalized.StartsWith('\') or (Pos(':', ASlashNormalized) > 0);
end;

function NormalizeAbsoluteDir(const ADir, AParamName: string): string;
var
  S: string;
begin
  S := StringReplace(Trim(ADir), '/', '\', [rfReplaceAll]);
  if S = '' then
    raise EMCPError.Create('invalid_argument', AParamName + ' must not be empty');
  if not TPath.HasValidPathChars(S, False) then
    raise EMCPError.Create('invalid_argument', AParamName + ' contains invalid path characters', ADir);
  if not IsStrictAbsolutePath(S) then
    raise EMCPError.Create('invalid_argument', AParamName + ' must be an absolute path', ADir);
  Result := ExcludeTrailingPathDelimiter(ExpandFileName(S));
end;

constructor EMCPError.Create(const ACode, AMessage, ADetail: string);
begin
  inherited Create(AMessage);
  FCode := ACode;
  FDetail := ADetail;
end;

function MCPErrorJSON(const ACode, AMsg, ADetail: string): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.AddPair('code', ACode);
  Result.AddPair('message', AMsg);
  Result.AddPair('detail', ADetail);
end;

class function JSONArgs.Has(const P: TJSONObject; const Key: string): Boolean;
var
  V: TJSONValue;
begin
  if P = nil then
    Exit(False);
  V := P.Values[Key];
  Result := (V <> nil) and (not (V is TJSONNull));
end;

class function JSONArgs.OptStr(const P: TJSONObject; const Key, Default: string): string;
var
  V: TJSONValue;
begin
  if not Has(P, Key) then
    Exit(Default);
  V := P.Values[Key];
  if not (V is TJSONString) then
    raise EMCPError.Create('invalid_argument', Format('"%s" must be a string', [Key]));
  Result := TJSONString(V).Value;
end;

class function JSONArgs.OptFloat(const P: TJSONObject; const Key: string; Default: Double): Double;
var
  V: TJSONValue;
begin
  if not Has(P, Key) then
    Exit(Default);
  V := P.Values[Key];
  if not (V is TJSONNumber) then
    raise EMCPError.Create('invalid_argument', Format('"%s" must be a number', [Key]));
  try
    Result := TJSONNumber(V).AsDouble;
  except
    on E: Exception do
      raise EMCPError.Create('invalid_argument', Format('"%s" must be a valid number', [Key]), E.Message);
  end;
  if IsNan(Result) or IsInfinite(Result) then
    raise EMCPError.Create('invalid_argument', Format('"%s" must be finite', [Key]));
end;

class function JSONArgs.OptInt(const P: TJSONObject; const Key: string; Default: Integer): Integer;
var
  D: Double;
begin
  if not Has(P, Key) then
    Exit(Default);
  D := OptFloat(P, Key, Default);
  if (D < Low(Integer)) or (D > High(Integer)) or (Frac(D) <> 0.0) then
    raise EMCPError.Create('invalid_argument', Format('"%s" must be an integer', [Key]));
  Result := Round(D);
end;

class function JSONArgs.OptInt64(const P: TJSONObject; const Key: string; Default: Int64): Int64;
var
  V: TJSONValue;
  D: Double;
begin
  if not Has(P, Key) then
    Exit(Default);
  V := P.Values[Key];
  if not (V is TJSONNumber) then
    raise EMCPError.Create('invalid_argument', Format('"%s" must be an integer', [Key]));
  if TryStrToInt64(Trim(TJSONNumber(V).Value), Result) then
    Exit;
  D := OptFloat(P, Key, Default);
  if (Frac(D) <> 0.0) or (D < -9.223372036854775e18) or (D > 9.223372036854775e18) then
    raise EMCPError.Create('invalid_argument', Format('"%s" must be a 64-bit integer', [Key]));
  Result := Round(D);
end;

class function JSONArgs.OptUInt64(const P: TJSONObject; const Key: string; Default: UInt64): UInt64;
var
  V: TJSONValue;
  D: Double;
begin
  if not Has(P, Key) then
    Exit(Default);
  V := P.Values[Key];
  if not (V is TJSONNumber) then
    raise EMCPError.Create('invalid_argument', Format('"%s" must be an unsigned integer', [Key]));
  if TryStrToUInt64(Trim(TJSONNumber(V).Value), Result) then
    Exit;
  D := OptFloat(P, Key, 0.0);
  if IsNan(D) or IsInfinite(D) or (D < 0.0) or (D > 9007199254740992.0) or (Frac(D) <> 0.0) then
    raise EMCPError.Create('invalid_argument', Format('"%s" must be an unsigned 64-bit integer', [Key]));
  Result := UInt64(Round(D));
end;

class function JSONArgs.OptBool(const P: TJSONObject; const Key: string; Default: Boolean): Boolean;
var
  V: TJSONValue;
begin
  if not Has(P, Key) then
    Exit(Default);
  V := P.Values[Key];
  if not (V is TJSONBool) then
    raise EMCPError.Create('invalid_argument', Format('"%s" must be true or false', [Key]));
  Result := TJSONBool(V).AsBoolean;
end;

class function JSONArgs.ReqStr(const P: TJSONObject; const Key: string): string;
begin
  if not Has(P, Key) then
    raise EMCPError.Create('invalid_argument', Format('Missing "%s"', [Key]));
  Result := OptStr(P, Key, '');
end;

class function JSONArgs.ReqFloat(const P: TJSONObject; const Key: string): Double;
begin
  if not Has(P, Key) then
    raise EMCPError.Create('invalid_argument', Format('Missing "%s"', [Key]));
  Result := OptFloat(P, Key, 0.0);
end;

class function JSONArgs.ReqInt(const P: TJSONObject; const Key: string): Integer;
begin
  if not Has(P, Key) then
    raise EMCPError.Create('invalid_argument', Format('Missing "%s"', [Key]));
  Result := OptInt(P, Key, 0);
end;

class function JSONArgs.ReqObj(const P: TJSONObject; const Key: string): TJSONObject;
var
  V: TJSONValue;
begin
  if not Has(P, Key) then
    raise EMCPError.Create('invalid_argument', Format('Missing "%s"', [Key]));
  V := P.Values[Key];
  if not (V is TJSONObject) then
    raise EMCPError.Create('invalid_argument', Format('"%s" must be an object', [Key]));
  Result := TJSONObject(V);
end;

class function JSONArgs.ReqArr(const P: TJSONObject; const Key: string): TJSONArray;
var
  V: TJSONValue;
begin
  if not Has(P, Key) then
    raise EMCPError.Create('invalid_argument', Format('Missing "%s"', [Key]));
  V := P.Values[Key];
  if not (V is TJSONArray) then
    raise EMCPError.Create('invalid_argument', Format('"%s" must be an array', [Key]));
  Result := TJSONArray(V);
end;

class function JSONArgs.OptObj(const P: TJSONObject; const Key: string): TJSONObject;
begin
  if Has(P, Key) then
    Result := ReqObj(P, Key)
  else
    Result := nil;
end;

class function JSONArgs.OptArr(const P: TJSONObject; const Key: string): TJSONArray;
begin
  if Has(P, Key) then
    Result := ReqArr(P, Key)
  else
    Result := nil;
end;

class function JSONArgs.SafeNum(const V: Double): TJSONNumber;
begin
  if IsNan(V) or IsInfinite(V) or (V = 0.0) then
    Result := TJSONNumber.Create(0)
  else
    Result := TJSONNumber.Create(V);
end;

class function JSONArgs.FiniteOrNull(const V: Double): TJSONValue;
begin
  if IsNan(V) or IsInfinite(V) then
    Result := TJSONNull.Create
  else if V = 0.0 then
    Result := TJSONNumber.Create(0)
  else
    Result := TJSONNumber.Create(V);
end;

constructor TWorkDir.Create(const ARoot: string; const AAllowReadRoots: TArray<string>);
var
  I: Integer;
begin
  inherited Create;
  FRoot := NormalizeAbsoluteDir(ARoot, '--workdir');
  SetLength(FAllowReadRoots, Length(AAllowReadRoots));
  for I := 0 to High(AAllowReadRoots) do
    FAllowReadRoots[I] := NormalizeAbsoluteDir(AAllowReadRoots[I], '--allow-read');
end;

class function TWorkDir.CreateFromArgs(const AArgs: TArray<string>): TWorkDir;
var
  I: Integer;
  Arg, WorkDirVal: string;
  AllowList: TList<string>;
begin
  WorkDirVal := '';
  AllowList := TList<string>.Create;
  try
    I := 0;
    while I <= High(AArgs) do
    begin
      Arg := AArgs[I];
      if Arg.StartsWith('--workdir=', True) then
        WorkDirVal := Arg.Substring(Length('--workdir='))
      else if SameText(Arg, '--workdir') then
      begin
        if I >= High(AArgs) then
          raise EMCPError.Create('invalid_argument', '--workdir requires a directory path');
        Inc(I);
        WorkDirVal := AArgs[I];
      end
      else if Arg.StartsWith('--allow-read=', True) then
        AllowList.Add(Arg.Substring(Length('--allow-read=')))
      else if SameText(Arg, '--allow-read') then
      begin
        if I >= High(AArgs) then
          raise EMCPError.Create('invalid_argument', '--allow-read requires a directory path');
        Inc(I);
        AllowList.Add(AArgs[I]);
      end
      else
        raise EMCPError.Create('invalid_argument', 'Unknown command-line argument: ' + Arg, Arg);
      Inc(I);
    end;

    if Trim(WorkDirVal) = '' then
      raise EMCPError.Create('invalid_argument', '--workdir <dir> is required');

    Result := TWorkDir.Create(WorkDirVal, AllowList.ToArray);
  finally
    AllowList.Free;
  end;
end;

class function TWorkDir.CreateFromCommandLine: TWorkDir;
var
  Args: TArray<string>;
  I: Integer;
begin
  SetLength(Args, ParamCount);
  for I := 1 to ParamCount do
    Args[I - 1] := ParamStr(I);
  Result := CreateFromArgs(Args);
end;

procedure TWorkDir.EnsureLayout;
begin
  TDirectory.CreateDirectory(EnsureBaseDirForCombine(FRoot));
  TDirectory.CreateDirectory(ProjectsDir);
  TDirectory.CreateDirectory(JobsDir);
  TDirectory.CreateDirectory(InboxDir);
  TDirectory.CreateDirectory(OutputsDir);
  TDirectory.CreateDirectory(LogDir);
end;

function TWorkDir.IsAllowedReadPath(const AFullPath: string): Boolean;
var
  I: Integer;
begin
  if IsPathInsideRoot(AFullPath, FRoot) then
    Exit(True);
  for I := 0 to High(FAllowReadRoots) do
    if IsPathInsideRoot(AFullPath, FAllowReadRoots[I]) then
      Exit(True);
  Result := False;
end;

function TWorkDir.ResolvePath(const APath: string; AForWrite: Boolean): string;
var
  S, Full, Seg: string;
  HasRootOrDrive: Boolean;
begin
  S := StringReplace(Trim(APath), '/', '\', [rfReplaceAll]);
  if S = '' then
    raise EMCPError.Create('invalid_argument', 'Path argument is empty');
  if not TPath.HasValidPathChars(S, False) then
    raise EMCPError.Create('invalid_argument', 'Path contains invalid characters', APath);

  for Seg in S.Split(['\']) do
    if Seg = '..' then
      raise EMCPError.Create('path_outside_workdir', '".." is not allowed in paths', APath);

  HasRootOrDrive := HasDriveOrRootPrefix(S);

  if AForWrite then
  begin
    if HasRootOrDrive then
      raise EMCPError.Create('path_outside_workdir',
        'Only paths relative to the working directory are accepted for writing', APath);
    Full := ExpandFileName(TPath.Combine(EnsureBaseDirForCombine(FRoot), S));
    if not IsPathInsideRoot(Full, FRoot) then
      raise EMCPError.Create('path_outside_workdir',
        'Path resolves outside the working directory', APath);
    if IsPathInsideRoot(Full, InboxDir) then
      raise EMCPError.Create('inbox_readonly',
        'The inbox is read-only and cannot be written by the server', APath);
  end
  else
  begin
    if HasRootOrDrive then
    begin
      if not IsStrictAbsolutePath(S) then
        raise EMCPError.Create('path_outside_workdir',
          'Path resolves outside allowed read roots', APath);
      Full := ExpandFileName(S);
      if not IsAllowedReadPath(Full) then
        raise EMCPError.Create('path_outside_workdir',
          'Path resolves outside the working directory and allowed read roots', APath);
    end
    else
    begin
      Full := ExpandFileName(TPath.Combine(EnsureBaseDirForCombine(FRoot), S));
      if not IsPathInsideRoot(Full, FRoot) then
        raise EMCPError.Create('path_outside_workdir',
          'Path resolves outside the working directory', APath);
    end;
  end;

  Result := Full;
end;

function TWorkDir.ResolveProjectReadPath(const AProjectBaseDir, ASubPath: string): string;
var
  S, BaseStr, Base, Full: string;
begin
  S := StringReplace(Trim(ASubPath), '/', '\', [rfReplaceAll]);
  if S = '' then
    raise EMCPError.Create('invalid_argument', 'Path argument is empty');
  if not TPath.HasValidPathChars(S, False) then
    raise EMCPError.Create('invalid_argument', 'Project path contains invalid characters', ASubPath);

  if HasDriveOrRootPrefix(S) then
  begin
    if not IsStrictAbsolutePath(S) then
      raise EMCPError.Create('path_outside_workdir',
        'Project path resolves outside allowed read roots', ASubPath);
    Full := ExpandFileName(S);
  end
  else
  begin
    BaseStr := StringReplace(Trim(AProjectBaseDir), '/', '\', [rfReplaceAll]);
    if BaseStr <> '' then
    begin
      if not TPath.HasValidPathChars(BaseStr, False) then
        raise EMCPError.Create('invalid_argument',
          'Project base directory contains invalid characters', AProjectBaseDir);
      Base := ExpandFileName(EnsureBaseDirForCombine(BaseStr));
    end
    else
      Base := FRoot;
    Full := ExpandFileName(TPath.Combine(EnsureBaseDirForCombine(Base), S));
  end;

  if not IsAllowedReadPath(Full) then
    raise EMCPError.Create('path_outside_workdir',
      'Project path resolves outside the working directory and allowed read roots', ASubPath);

  Result := Full;
end;

procedure TWorkDir.ValidateProjectPaths(var AProject: TPvdProject;
  const AProjectBaseDir: string; ARequireFilesExist: Boolean);
var
  I: Integer;

  procedure CheckReadField(var APathField: string; const ALabel: string);
  var
    Resolved: string;
  begin
    if Trim(APathField) = '' then
      Exit;
    Resolved := ResolveProjectReadPath(AProjectBaseDir, APathField);
    APathField := Resolved;
    if ARequireFilesExist and (not TFile.Exists(Resolved)) then
      raise EMCPError.Create('not_found', Format('%s not found: %s', [ALabel, Resolved]), Resolved);
  end;

begin
  for I := 0 to High(AProject.Sources) do
    if AProject.Sources[I].UseImportedBField then
      CheckReadField(AProject.Sources[I].BFieldCsvPath,
        Format('sources[%d].b_field_csv_path', [I]));

  for I := 0 to High(AProject.CalibrationDatasets) do
    if AProject.CalibrationDatasets[I].Enabled then
    begin
      CheckReadField(AProject.CalibrationDatasets[I].FilePath,
        Format('calibration_datasets[%d].file_path', [I]));
      CheckReadField(AProject.CalibrationDatasets[I].TelemetryLogPath,
        Format('calibration_datasets[%d].telemetry_log_path', [I]));
      CheckReadField(AProject.CalibrationDatasets[I].RecipePath,
        Format('calibration_datasets[%d].recipe_path', [I]));
    end;
end;

function TWorkDir.RelativePath(const AAbsPath: string): string;
begin
  if StartsText(FRoot + '\', AAbsPath) then
    Result := Copy(AAbsPath, Length(FRoot) + 2, MaxInt)
  else
    Result := AAbsPath;
end;

function TWorkDir.ProjectsDir: string;
begin
  Result := TPath.Combine(EnsureBaseDirForCombine(FRoot), 'projects');
end;

function TWorkDir.JobsDir: string;
begin
  Result := TPath.Combine(EnsureBaseDirForCombine(FRoot), 'jobs');
end;

function TWorkDir.InboxDir: string;
begin
  Result := TPath.Combine(EnsureBaseDirForCombine(FRoot), 'inbox');
end;

function TWorkDir.OutputsDir: string;
begin
  Result := TPath.Combine(EnsureBaseDirForCombine(FRoot), 'outputs');
end;

function TWorkDir.LogDir: string;
begin
  Result := TPath.Combine(EnsureBaseDirForCombine(FRoot), 'log');
end;

function TWorkDir.AllowReadRoots: TArray<string>;
begin
  Result := Copy(FAllowReadRoots);
end;

function FileSHA256(const APath: string): string;
var
  Stream: TFileStream;
begin
  Stream := TFileStream.Create(APath, fmOpenRead or fmShareDenyWrite);
  try
    Result := LowerCase(THashSHA2.GetHashString(Stream, THashSHA2.TSHA2Version.SHA256));
  finally
    Stream.Free;
  end;
end;

function FileSizeOf(const APath: string): Int64;
begin
  Result := TFile.GetSize(APath);
end;

function FileModifiedUTC(const APath: string): string;
begin
  Result := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss"Z"', TFile.GetLastWriteTimeUtc(APath),
    TFormatSettings.Invariant);
end;

function NowUTCString: string;
begin
  Result := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss.zzz"Z"',
    TTimeZone.Local.ToUniversalTime(Now), TFormatSettings.Invariant);
end;

function NewStampFolder(const AParentDir, APrefix: string; out AFolderId: string): string;
var
  Guid: TGUID;
  BaseDir, Stamp, Hex4, Candidate: string;
begin
  BaseDir := EnsureBaseDirForCombine(AParentDir);
  if not TDirectory.Exists(BaseDir) then
    TDirectory.CreateDirectory(BaseDir);
  repeat
    Guid := TGUID.NewGuid;
    Hex4 := LowerCase(IntToHex(Guid.D1 and $FFFF, 4));
    Stamp := FormatDateTime('yyyymmdd-hhnnss', TTimeZone.Local.ToUniversalTime(Now),
      TFormatSettings.Invariant);
    AFolderId := Format('%s-%s-%s', [APrefix, Stamp, Hex4]);
    Candidate := TPath.Combine(BaseDir, AFolderId);
  until not TDirectory.Exists(Candidate);
  TDirectory.CreateDirectory(Candidate);
  Result := Candidate;
end;

procedure WriteJSONFileAtomic(const APath: string; const AValue: TJSONValue);
var
  ParentDir, TmpPath, JsonText: string;
  Utf8NoBom: TUTF8Encoding;
begin
  ParentDir := TPath.GetDirectoryName(APath);
  if (ParentDir <> '') and (not TDirectory.Exists(ParentDir)) then
    TDirectory.CreateDirectory(ParentDir);

  if AValue <> nil then
    JsonText := AValue.ToJSON
  else
    JsonText := '{}';

  TmpPath := APath + '.' + IntToHex(TGUID.NewGuid.D1, 8) + '.tmp';
  Utf8NoBom := TUTF8Encoding.Create(False);
  try
    try
      TFile.WriteAllText(TmpPath, JsonText, Utf8NoBom);
      if not MoveFileEx(PChar(TmpPath), PChar(APath),
        MOVEFILE_REPLACE_EXISTING or MOVEFILE_WRITE_THROUGH) then
        RaiseLastOSError;
    except
      if TFile.Exists(TmpPath) then
        TFile.Delete(TmpPath);
      raise;
    end;
  finally
    Utf8NoBom.Free;
  end;
end;

function SiblingFilePath(const AParent: TJSONObject; const AWorkDirRoot: string): string;
var
  RootNorm: string;

  function Candidate(const AKey: string): string;
  var
    V: TJSONValue;
    S, Seg, Full: string;
  begin
    Result := '';
    V := AParent.Values[AKey];
    if not (V is TJSONString) then
      Exit;
    S := StringReplace(Trim(TJSONString(V).Value), '/', '\', [rfReplaceAll]);
    if (S = '') or (not TPath.HasValidPathChars(S, False)) then
      Exit;
    for Seg in S.Split(['\']) do
      if Seg = '..' then
        Exit;
    if HasDriveOrRootPrefix(S) then
    begin
      if not IsStrictAbsolutePath(S) then
        Exit;
      Full := ExpandFileName(S);
    end
    else
      Full := ExpandFileName(TPath.Combine(EnsureBaseDirForCombine(RootNorm), S));
    if not IsPathInsideRoot(Full, RootNorm) then
      Exit;
    if TFile.Exists(Full) then
      Result := Full;
  end;

begin
  Result := '';
  if (AParent = nil) or (Trim(AWorkDirRoot) = '') then
    Exit;
  if not TPath.HasValidPathChars(Trim(AWorkDirRoot), False) then
    Exit;
  RootNorm := ExcludeTrailingPathDelimiter(ExpandFileName(EnsureBaseDirForCombine(Trim(AWorkDirRoot))));
  Result := Candidate('file');
  if Result = '' then
    Result := Candidate('path');
end;

function CompactValue(const AValue: TJSONValue; const AParent: TJSONObject;
  const AWorkDirRoot: string): TJSONValue;
var
  I: Integer;
  Obj, Rep: TJSONObject;
  Arr, ArrClone: TJSONArray;
  Sibling, Hash: string;
begin
  if AValue = nil then
    Exit(nil);

  if AValue is TJSONObject then
  begin
    Obj := TJSONObject(AValue);
    Result := TJSONObject.Create;
    try
      for I := 0 to Obj.Count - 1 do
        TJSONObject(Result).AddPair(Obj.Pairs[I].JsonString.Value,
          CompactValue(Obj.Pairs[I].JsonValue, Obj, AWorkDirRoot));
    except
      Result.Free;
      raise;
    end;
  end
  else if AValue is TJSONArray then
  begin
    Arr := TJSONArray(AValue);
    if Arr.Count > JOURNAL_MAX_ARRAY then
    begin
      Rep := TJSONObject.Create;
      try
        Rep.AddPair('_len', TJSONNumber.Create(Arr.Count));
        Sibling := SiblingFilePath(AParent, AWorkDirRoot);
        if Sibling <> '' then
        begin
          try
            Hash := FileSHA256(Sibling);
          except
            Hash := '';
          end;
          if Hash <> '' then
            Rep.AddPair('_sha256', Hash);
        end;
      except
        Rep.Free;
        raise;
      end;
      Result := Rep;
    end
    else
    begin
      ArrClone := TJSONArray.Create;
      try
        for I := 0 to Arr.Count - 1 do
          ArrClone.AddElement(CompactValue(Arr.Items[I], nil, AWorkDirRoot));
      except
        ArrClone.Free;
        raise;
      end;
      Result := ArrClone;
    end;
  end
  else
    Result := AValue.Clone as TJSONValue;
end;

function CompactForJournal(const AValue: TJSONValue; const AWorkDirRoot: string): TJSONValue;
begin
  Result := CompactValue(AValue, nil, AWorkDirRoot);
end;

constructor TJournal.Create(const ALogDir, AWorkDirRoot: string);
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FPath := TPath.Combine(ALogDir, 'calls.jsonl');
  if Trim(AWorkDirRoot) <> '' then
    FWorkDirRoot := ExcludeTrailingPathDelimiter(ExpandFileName(Trim(AWorkDirRoot)))
  else
    FWorkDirRoot := '';
  if not TDirectory.Exists(ALogDir) then
    TDirectory.CreateDirectory(ALogDir);
end;

destructor TJournal.Destroy;
begin
  FLock.Free;
  inherited Destroy;
end;

procedure TJournal.WriteLine(const AObj: TJSONObject);
var
  H: THandle;
  Stream: THandleStream;
  Bytes: TBytes;
begin
  Bytes := TEncoding.UTF8.GetBytes(AObj.ToJSON + #10);
  FLock.Enter;
  try
    H := CreateFile(PChar(FPath), GENERIC_WRITE, FILE_SHARE_READ or FILE_SHARE_WRITE,
      nil, OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, 0);
    if H = INVALID_HANDLE_VALUE then
      RaiseLastOSError;
    try
      Stream := THandleStream.Create(H);
      try
        Stream.Seek(Int64(0), soEnd);
        if Length(Bytes) > 0 then
          Stream.WriteBuffer(Bytes[0], Length(Bytes));
      finally
        Stream.Free;
      end;
    finally
      CloseHandle(H);
    end;
  finally
    FLock.Leave;
  end;
end;

procedure TJournal.LogCall(const ATool: string; const AArgs, AResultObj, AErrorObj: TJSONObject;
  AElapsedMs: Int64);
var
  Line: TJSONObject;
begin
  try
    Line := TJSONObject.Create;
    try
      Line.AddPair('ts', NowUTCString);
      Line.AddPair('tool', ATool);
      if AArgs <> nil then
        Line.AddPair('args', CompactForJournal(AArgs, ''))
      else
        Line.AddPair('args', TJSONObject.Create);
      if AErrorObj <> nil then
        Line.AddPair('error', AErrorObj.Clone as TJSONValue)
      else if AResultObj <> nil then
        Line.AddPair('result', CompactForJournal(AResultObj, FWorkDirRoot));
      Line.AddPair('ms', TJSONNumber.Create(AElapsedMs));
      WriteLine(Line);
    finally
      Line.Free;
    end;
  except
    on E: Exception do
    begin
      WriteLn(ErrOutput, 'PVDCalcMCP: journal write failed: ' + E.Message);
      Flush(ErrOutput);
    end;
  end;
end;

procedure TJournal.LogEvent(const AKind: string; const AData: TJSONObject);
var
  Line: TJSONObject;
begin
  try
    Line := TJSONObject.Create;
    try
      Line.AddPair('ts', NowUTCString);
      Line.AddPair('event', AKind);
      if AData <> nil then
        Line.AddPair('data', CompactForJournal(AData, FWorkDirRoot))
      else
        Line.AddPair('data', TJSONObject.Create);
      WriteLine(Line);
    finally
      Line.Free;
    end;
  except
    on E: Exception do
    begin
      WriteLn(ErrOutput, 'PVDCalcMCP: journal write failed: ' + E.Message);
      Flush(ErrOutput);
    end;
  end;
end;

function BuildEnvelope(const AId: TJSONValue): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.AddPair('jsonrpc', '2.0');
  if AId = nil then
    Result.AddPair(TJSONPair.Create('id', TJSONNull.Create))
  else
    Result.AddPair(TJSONPair.Create('id', TJSONValue(AId.Clone)));
end;

function SerializeAndFree(AObj: TJSONObject): string;
begin
  try
    Result := AObj.ToJSON;
  finally
    AObj.Free;
  end;
end;

class function TMCPProtocol.ParseRequest(const ALine: string; out AReq: TMCPRequest): Boolean;
var
  Trimmed: string;
  Root: TJSONValue;
  Obj: TJSONObject;
  IdVal, MethodVal, ParamsVal: TJSONValue;
begin
  Result := False;
  AReq.Id := nil;
  AReq.Method := '';
  AReq.Params := nil;
  AReq.IsNotification := False;
  AReq.RawJSON := nil;

  Trimmed := Trim(ALine);
  if Trimmed.StartsWith(#$FEFF) then
    Trimmed := Trim(Trimmed.Substring(1));
  if Trimmed.IsEmpty then
    Exit;

  Root := TJSONObject.ParseJSONValue(Trimmed);
  if Root = nil then
    Exit;

  if not (Root is TJSONObject) then
  begin
    Root.Free;
    Exit;
  end;

  Obj := TJSONObject(Root);
  MethodVal := Obj.Values['method'];
  if (MethodVal = nil) or (not (MethodVal is TJSONString)) or
     (Trim(TJSONString(MethodVal).Value) = '') then
  begin
    Obj.Free;
    Exit;
  end;
  AReq.Method := TJSONString(MethodVal).Value;

  IdVal := Obj.Values['id'];
  if IdVal = nil then
  begin
    AReq.IsNotification := True;
    AReq.Id := nil;
  end
  else
  begin
    AReq.IsNotification := False;
    AReq.Id := TJSONValue(IdVal.Clone);
  end;

  ParamsVal := Obj.Values['params'];
  if (ParamsVal <> nil) and (ParamsVal is TJSONObject) then
    AReq.Params := TJSONObject(ParamsVal)
  else
    AReq.Params := nil;

  AReq.RawJSON := Obj;
  Result := True;
end;

class function TMCPProtocol.MakeResult(const AId: TJSONValue; const AResult: TJSONValue): string;
var
  Obj: TJSONObject;
begin
  Obj := BuildEnvelope(AId);
  try
    if AResult = nil then
      Obj.AddPair(TJSONPair.Create('result', TJSONObject.Create))
    else
      Obj.AddPair(TJSONPair.Create('result', TJSONValue(AResult.Clone)));
  except
    Obj.Free;
    raise;
  end;
  Result := SerializeAndFree(Obj);
end;

class function TMCPProtocol.MakeError(const AId: TJSONValue; ACode: Integer;
  const AMsg: string): string;
var
  Obj, ErrObj: TJSONObject;
begin
  Obj := BuildEnvelope(AId);
  ErrObj := TJSONObject.Create;
  ErrObj.AddPair('code', TJSONNumber.Create(ACode));
  ErrObj.AddPair('message', AMsg);
  Obj.AddPair('error', ErrObj);
  Result := SerializeAndFree(Obj);
end;

class function TMCPProtocol.MakeToolResult(const AId: TJSONValue; const AContent: string): string;
var
  Obj, ResultObj, ContentItem: TJSONObject;
  ContentArr: TJSONArray;
begin
  Obj := BuildEnvelope(AId);

  ContentItem := TJSONObject.Create;
  ContentItem.AddPair('type', 'text');
  ContentItem.AddPair('text', AContent);

  ContentArr := TJSONArray.Create;
  ContentArr.AddElement(ContentItem);

  ResultObj := TJSONObject.Create;
  ResultObj.AddPair('content', ContentArr);

  Obj.AddPair('result', ResultObj);
  Result := SerializeAndFree(Obj);
end;

class function TMCPProtocol.MakeToolError(const AId: TJSONValue; const AErrorMsg: string): string;
var
  Obj, ResultObj, ContentItem: TJSONObject;
  ContentArr: TJSONArray;
begin
  Obj := BuildEnvelope(AId);

  ContentItem := TJSONObject.Create;
  ContentItem.AddPair('type', 'text');
  ContentItem.AddPair('text', AErrorMsg);

  ContentArr := TJSONArray.Create;
  ContentArr.AddElement(ContentItem);

  ResultObj := TJSONObject.Create;
  ResultObj.AddPair('content', ContentArr);
  ResultObj.AddPair('isError', TJSONBool.Create(True));

  Obj.AddPair('result', ResultObj);
  Result := SerializeAndFree(Obj);
end;

class function TMCPProtocol.MakeInitializeResult(const AId: TJSONValue): string;
var
  Obj, ResultObj, Capabilities, ToolsCap, ServerInfo: TJSONObject;
begin
  Obj := BuildEnvelope(AId);

  ToolsCap := TJSONObject.Create;
  Capabilities := TJSONObject.Create;
  Capabilities.AddPair('tools', ToolsCap);

  ServerInfo := TJSONObject.Create;
  ServerInfo.AddPair('name', PVDCALC_SERVER_NAME);
  ServerInfo.AddPair('version', PVDCALC_SERVER_VERSION);

  ResultObj := TJSONObject.Create;
  ResultObj.AddPair('protocolVersion', MCP_PROTOCOL_VERSION);
  ResultObj.AddPair('capabilities', Capabilities);
  ResultObj.AddPair('serverInfo', ServerInfo);

  Obj.AddPair('result', ResultObj);
  Result := SerializeAndFree(Obj);
end;

class function TMCPProtocol.MakeToolsListResult(const AId: TJSONValue;
  const ATools: TJSONArray): string;
var
  Obj, ResultObj: TJSONObject;
begin
  Obj := BuildEnvelope(AId);
  try
    ResultObj := TJSONObject.Create;
    try
      if ATools = nil then
        ResultObj.AddPair('tools', TJSONArray.Create)
      else
        ResultObj.AddPair(TJSONPair.Create('tools', TJSONValue(ATools.Clone)));
    except
      ResultObj.Free;
      raise;
    end;
    Obj.AddPair('result', ResultObj);
  except
    Obj.Free;
    raise;
  end;
  Result := SerializeAndFree(Obj);
end;

constructor TToolRegistry.Create;
begin
  inherited Create;
  FTools := TList<TToolDef>.Create;
end;

destructor TToolRegistry.Destroy;
var
  I: Integer;
begin
  for I := 0 to FTools.Count - 1 do
    FTools[I].InputSchema.Free;
  FTools.Free;
  inherited Destroy;
end;

procedure TToolRegistry.Register(const AName, ADescription: string;
  AInputSchema: TJSONObject; AHandler: TToolHandler);
var
  Def: TToolDef;
  I: Integer;
begin
  for I := 0 to FTools.Count - 1 do
    if FTools[I].Name = AName then
    begin
      FTools[I].InputSchema.Free;
      FTools.Delete(I);
      Break;
    end;
  Def.Name := AName;
  Def.Description := ADescription;
  Def.InputSchema := AInputSchema;
  Def.Handler := AHandler;
  FTools.Add(Def);
end;

function TToolRegistry.GetToolsList: TJSONArray;
var
  I: Integer;
  Def: TToolDef;
  ToolObj: TJSONObject;
begin
  Result := TJSONArray.Create;
  for I := 0 to FTools.Count - 1 do
  begin
    Def := FTools[I];
    ToolObj := TJSONObject.Create;
    ToolObj.AddPair('name', Def.Name);
    ToolObj.AddPair('description', Def.Description);
    if Def.InputSchema = nil then
      ToolObj.AddPair('inputSchema', SchemaObject([]))
    else
      ToolObj.AddPair(TJSONPair.Create('inputSchema', TJSONValue(Def.InputSchema.Clone)));
    Result.AddElement(ToolObj);
  end;
end;

function TToolRegistry.Summaries: TJSONArray;
var
  I, P: Integer;
  S: string;
  Obj: TJSONObject;
begin
  Result := TJSONArray.Create;
  for I := 0 to FTools.Count - 1 do
  begin
    S := FTools[I].Description;
    P := Pos('. ', S);
    if P > 0 then
      S := Copy(S, 1, P);
    Obj := TJSONObject.Create;
    Obj.AddPair('name', FTools[I].Name);
    Obj.AddPair('summary', Trim(S));
    Result.AddElement(Obj);
  end;
end;

function TToolRegistry.Execute(const AToolName: string; const AParams: TJSONObject): TJSONObject;
var
  I: Integer;
begin
  for I := 0 to FTools.Count - 1 do
    if FTools[I].Name = AToolName then
      Exit(FTools[I].Handler(AParams));
  raise EMCPError.Create('tool_not_found', 'Tool not found: ' + AToolName);
end;

function TToolRegistry.HasTool(const AName: string): Boolean;
var
  I: Integer;
begin
  for I := 0 to FTools.Count - 1 do
    if FTools[I].Name = AName then
      Exit(True);
  Result := False;
end;

function TToolRegistry.Count: Integer;
begin
  Result := FTools.Count;
end;

function SchemaProps(ASchema: TJSONObject): TJSONObject;
begin
  Result := ASchema.GetValue('properties') as TJSONObject;
end;

function SchemaObject(const ARequired: array of string): TJSONObject;
var
  Arr: TJSONArray;
  I: Integer;
begin
  Result := TJSONObject.Create;
  Result.AddPair('type', 'object');
  Result.AddPair('properties', TJSONObject.Create);
  Arr := TJSONArray.Create;
  for I := Low(ARequired) to High(ARequired) do
    Arr.Add(ARequired[I]);
  Result.AddPair('required', Arr);
end;

procedure AddProp(ASchema: TJSONObject; const AName, ATypeName, ADescription: string);
var
  Prop: TJSONObject;
begin
  Prop := TJSONObject.Create;
  Prop.AddPair('type', ATypeName);
  Prop.AddPair('description', ADescription);
  SchemaProps(ASchema).AddPair(AName, Prop);
end;

procedure AddEnumProp(ASchema: TJSONObject; const AName, ADescription: string;
  const AValues: array of string);
var
  Prop: TJSONObject;
  Arr: TJSONArray;
  I: Integer;
begin
  Arr := TJSONArray.Create;
  for I := Low(AValues) to High(AValues) do
    Arr.Add(AValues[I]);
  Prop := TJSONObject.Create;
  Prop.AddPair('type', 'string');
  Prop.AddPair('description', ADescription);
  Prop.AddPair('enum', Arr);
  SchemaProps(ASchema).AddPair(AName, Prop);
end;

procedure AddRefProp(ASchema: TJSONObject; const AName, ADescription: string; ADef: TJSONObject);
begin
  ADef.AddPair('description', ADescription);
  SchemaProps(ASchema).AddPair(AName, ADef);
end;

function ArraySchema(AItems: TJSONObject): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.AddPair('type', 'array');
  Result.AddPair('items', AItems);
end;

function StringArraySchema: TJSONObject;
var
  ItemObj: TJSONObject;
begin
  ItemObj := TJSONObject.Create;
  ItemObj.AddPair('type', 'string');
  Result := ArraySchema(ItemObj);
end;

constructor TMcpSession.Create(AWorkDir: TWorkDir; ARegisterTools: Boolean);
begin
  inherited Create;
  if AWorkDir = nil then
    raise EMCPError.Create('invalid_argument', 'AWorkDir must not be nil');
  FWorkDir := AWorkDir;
  FJournal := TJournal.Create(FWorkDir.LogDir, FWorkDir.Root);
  FRegistry := TToolRegistry.Create;
  if ARegisterTools then
  begin
    FJobs := TJobManager.Create(FWorkDir, FJournal);
    RegisterPvdMcpTools(FRegistry, FWorkDir, TJobManager(FJobs));
  end;
end;

destructor TMcpSession.Destroy;
begin
  FRegistry.Free;
  FJobs.Free;
  FJournal.Free;
  inherited Destroy;
end;

function TMcpSession.HandleLine(const ALine: string; out AResponse: string;
  out ADiagnostic: string): Boolean;
var
  Req: TMCPRequest;
  EmptyObj, ToolResult, ToolArgs, ErrObj: TJSONObject;
  NameVal, ArgsVal: TJSONValue;
  ToolsList: TJSONArray;
  ToolName: string;
  SW: TStopwatch;
begin
  AResponse := '';
  ADiagnostic := '';
  Result := False;

  if Trim(ALine) = '' then
    Exit;

  if not TMCPProtocol.ParseRequest(ALine, Req) then
  begin
    ADiagnostic := 'PVDCalcMCP: unparsable request';
    Exit;
  end;

  try
    if Req.IsNotification then
      Exit;

    if Req.Method = 'initialize' then
    begin
      AResponse := TMCPProtocol.MakeInitializeResult(Req.Id);
      Result := True;
    end
    else if Req.Method = 'ping' then
    begin
      EmptyObj := TJSONObject.Create;
      try
        AResponse := TMCPProtocol.MakeResult(Req.Id, EmptyObj);
      finally
        EmptyObj.Free;
      end;
      Result := True;
    end
    else if Req.Method = 'tools/list' then
    begin
      ToolsList := FRegistry.GetToolsList;
      try
        AResponse := TMCPProtocol.MakeToolsListResult(Req.Id, ToolsList);
      finally
        ToolsList.Free;
      end;
      Result := True;
    end
    else if Req.Method = 'tools/call' then
    begin
      ToolName := '';
      ToolArgs := nil;
      SW := TStopwatch.StartNew;
      try
        if Req.Params = nil then
          raise EMCPError.Create('invalid_request', 'Missing params');
        NameVal := Req.Params.Values['name'];
        if (NameVal = nil) or (not (NameVal is TJSONString)) or
           (Trim(TJSONString(NameVal).Value) = '') then
          raise EMCPError.Create('invalid_request', 'Missing params.name');
        ToolName := TJSONString(NameVal).Value;

        ArgsVal := Req.Params.Values['arguments'];
        if (ArgsVal <> nil) and (not (ArgsVal is TJSONNull)) then
        begin
          if not (ArgsVal is TJSONObject) then
            raise EMCPError.Create('invalid_argument', 'params.arguments must be an object');
          ToolArgs := TJSONObject(ArgsVal);
        end;

        if not FRegistry.HasTool(ToolName) then
          raise EMCPError.Create('tool_not_found', 'Tool not found: ' + ToolName);

        ToolResult := FRegistry.Execute(ToolName, ToolArgs);
        try
          FJournal.LogCall(ToolName, ToolArgs, ToolResult, nil, SW.ElapsedMilliseconds);
          AResponse := TMCPProtocol.MakeToolResult(Req.Id, ToolResult.ToJSON);
        finally
          ToolResult.Free;
        end;
      except
        on E: EMCPError do
        begin
          ErrObj := MCPErrorJSON(E.Code, E.Message, E.Detail);
          try
            FJournal.LogCall(ToolName, ToolArgs, nil, ErrObj, SW.ElapsedMilliseconds);
            AResponse := TMCPProtocol.MakeToolError(Req.Id, ErrObj.ToJSON);
          finally
            ErrObj.Free;
          end;
        end;
        on E: Exception do
        begin
          ErrObj := MCPErrorJSON('internal', E.Message, E.ClassName);
          try
            FJournal.LogCall(ToolName, ToolArgs, nil, ErrObj, SW.ElapsedMilliseconds);
            AResponse := TMCPProtocol.MakeToolError(Req.Id, ErrObj.ToJSON);
          finally
            ErrObj.Free;
          end;
        end;
      end;
      Result := True;
    end
    else
    begin
      AResponse := TMCPProtocol.MakeError(Req.Id, -32601, 'Method not found: ' + Req.Method);
      Result := True;
    end;
  finally
    Req.RawJSON.Free;
    Req.Id.Free;
  end;
end;

procedure RunServer;
var
  WorkDir: TWorkDir;
  Session: TMcpSession;
  Line, Response, Diagnostic: string;
begin
  WorkDir := TWorkDir.CreateFromCommandLine;
  try
    WorkDir.EnsureLayout;
    Session := TMcpSession.Create(WorkDir, True);
    try
      SetTextCodePage(Input, 65001);
      SetTextCodePage(Output, 65001);
      WriteLn(ErrOutput, 'PVDCalcMCP: workdir=' + WorkDir.Root);
      Flush(ErrOutput);

      while not EOF(Input) do
      begin
        ReadLn(Input, Line);
        if Session.HandleLine(Line, Response, Diagnostic) then
        begin
          WriteLn(Output, Response);
          Flush(Output);
        end
        else if Diagnostic <> '' then
        begin
          WriteLn(ErrOutput, Diagnostic);
          Flush(ErrOutput);
        end;
      end;
    finally
      Session.Free;
    end;
  finally
    WorkDir.Free;
  end;
end;

end.
