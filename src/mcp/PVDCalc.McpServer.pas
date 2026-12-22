unit PVDCalc.McpServer;

interface

uses
  System.SysUtils, System.Classes, System.IOUtils, System.JSON,
  System.SyncObjs, System.Generics.Collections,
  PVDCalc.ProjectIO;

const
  PVDCALC_SERVER_NAME = 'pvdcalc';
  PVDCALC_SERVER_VERSION = '1.0.1';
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
    function FindAllowedReadRoot(const AFullPath: string): string;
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
    ErrorCode: Integer;
    ErrorMessage: string;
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

procedure WriteMcpStderrLine(const ALine: string);
procedure RunServer;

implementation

uses
  Winapi.Windows, System.Hash, System.DateUtils, System.Diagnostics,
  System.StrUtils, System.Math,
  PVDCalc.McpJobs, PVDCalc.McpTools;

const
  VOLUME_NAME_DOS_FLAG = $0;
  MAX_MCP_LINE_BYTES = 16 * 1024 * 1024;

function WinGetFinalPathNameByHandleW(hFile: THandle; lpszFilePath: PWideChar;
  cchFilePath: DWORD; dwFlags: DWORD): DWORD; stdcall;
  external 'kernel32.dll' name 'GetFinalPathNameByHandleW';

var
  GStderrLock: TCriticalSection;

procedure WriteMcpStderrLine(const ALine: string);
var
  H: THandle;
  Bytes: TBytes;
  Written: DWORD;
begin
  Bytes := TEncoding.UTF8.GetBytes(ALine + #10);
  if Length(Bytes) = 0 then
    Exit;
  if GStderrLock <> nil then
    GStderrLock.Enter;
  try
    H := GetStdHandle(STD_ERROR_HANDLE);
    if (H <> 0) and (H <> INVALID_HANDLE_VALUE) then
      WriteFile(H, Bytes[0], DWORD(Length(Bytes)), Written, nil);
  finally
    if GStderrLock <> nil then
      GStderrLock.Leave;
  end;
end;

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

function IsReservedDosName(const ASeg: string): Boolean;
var
  BaseName, Upper: string;
  DotPos: Integer;
begin
  DotPos := Pos('.', ASeg);
  if DotPos > 0 then
    BaseName := Copy(ASeg, 1, DotPos - 1)
  else
    BaseName := ASeg;
  Upper := UpperCase(Trim(BaseName));
  Result :=
    (Upper = 'CON') or (Upper = 'PRN') or (Upper = 'AUX') or (Upper = 'NUL') or
    ((Length(Upper) = 4) and (Upper.StartsWith('COM') or Upper.StartsWith('LPT')) and
      CharInSet(Upper[4], ['1'..'9']));
end;

function IsDevicePrefixPath(const ASlashNormalized: string): Boolean;
begin
  Result := ASlashNormalized.StartsWith('\\.\') or ASlashNormalized.StartsWith('\\?\');
end;

function StripWin32ExtendedPrefix(const APath: string): string;
begin
  Result := APath;
  if Result.StartsWith('\\?\UNC\', True) then
    Result := '\\' + Copy(Result, 9, MaxInt)
  else if Result.StartsWith('\\?\') then
    Result := Copy(Result, 5, MaxInt);
end;

function IsStrictAbsolutePath(const ASlashNormalized: string): Boolean;
var
  Rest: string;
  SlashPos: Integer;
  Host, Share: string;
begin
  if IsDevicePrefixPath(ASlashNormalized) then
    Exit(False);
  if ASlashNormalized.StartsWith('\\') then
  begin
    if (Length(ASlashNormalized) < 5) or (ASlashNormalized[3] = '\') then
      Exit(False);
    Rest := Copy(ASlashNormalized, 3, MaxInt);
    SlashPos := Pos('\', Rest);
    if SlashPos <= 1 then
      Exit(False);
    Host := Copy(Rest, 1, SlashPos - 1);
    Share := Copy(Rest, SlashPos + 1, MaxInt);
    if (Host = '.') or (Host = '?') or (Share = '') or Share.StartsWith('\') then
      Exit(False);
    Result := Pos(':', Rest) = 0;
  end
  else
    Result := (Length(ASlashNormalized) >= 3) and
      CharInSet(ASlashNormalized[1], ['A'..'Z', 'a'..'z']) and
      (ASlashNormalized[2] = ':') and
      (ASlashNormalized[3] = '\') and
      (Pos(':', Copy(ASlashNormalized, 3, MaxInt)) = 0);
end;

procedure ValidateSafePathSegments(const ASlashNormalized, AOriginal: string;
  AAllowAbsolute: Boolean);
var
  Work, Seg: string;
  SlashPos, ColonPos: Integer;
  Segs: TArray<string>;
  I: Integer;
begin
  if IsDevicePrefixPath(ASlashNormalized) then
    raise EMCPError.Create('path_outside_workdir', 'Device paths are not permitted', AOriginal);

  Work := ASlashNormalized;
  ColonPos := Pos(':', Work);
  if ColonPos > 0 then
  begin
    if (not AAllowAbsolute) or (ColonPos <> 2) or (Length(Work) < 3) or
       (not CharInSet(Work[1], ['A'..'Z', 'a'..'z'])) or (Work[3] <> '\') or
       (Pos(':', Copy(Work, 3, MaxInt)) > 0) then
      raise EMCPError.Create('invalid_argument', 'Alternate data streams or invalid colons are not permitted', AOriginal);
    Work := Copy(Work, 4, MaxInt);
  end
  else if Work.StartsWith('\\') then
  begin
    if not AAllowAbsolute then
      raise EMCPError.Create('path_outside_workdir', 'UNC paths are not permitted', AOriginal);
    Work := Copy(Work, 3, MaxInt);
    SlashPos := Pos('\', Work);
    if SlashPos <= 1 then
      raise EMCPError.Create('path_outside_workdir', 'Invalid UNC path', AOriginal);
    Work := Copy(Work, SlashPos + 1, MaxInt);
    SlashPos := Pos('\', Work);
    if SlashPos > 0 then
      Work := Copy(Work, SlashPos + 1, MaxInt)
    else
      Work := '';
  end;

  if Work = '' then
    Exit;

  Segs := Work.Split(['\']);
  for I := 0 to High(Segs) do
  begin
    Seg := Segs[I];
    if Seg = '' then
    begin
      if I = High(Segs) then
        Continue;
      raise EMCPError.Create('invalid_argument', 'Path contains an empty segment', AOriginal);
    end;
    if Seg = '..' then
      raise EMCPError.Create('path_outside_workdir', '".." is not allowed in paths', AOriginal);
    if Seg = '.' then
      Continue;
    if Seg.EndsWith('.') or Seg.EndsWith(' ') then
      raise EMCPError.Create('invalid_argument',
        'Path segments must not end with a dot or space', AOriginal);
    if IsReservedDosName(Seg) then
      raise EMCPError.Create('invalid_argument',
        'Path contains a reserved Windows device name', AOriginal);
  end;
end;

function GetCanonicalExistingPath(const APath: string; out ACanonical: string): Boolean;
var
  H: THandle;
  Len: DWORD;
  Buf: string;
begin
  Result := False;
  ACanonical := '';
  H := CreateFileW(PChar(APath), 0,
    FILE_SHARE_READ or FILE_SHARE_WRITE or FILE_SHARE_DELETE,
    nil, OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS, 0);
  if H = INVALID_HANDLE_VALUE then
    Exit;
  try
    Len := WinGetFinalPathNameByHandleW(H, nil, 0, VOLUME_NAME_DOS_FLAG);
    if Len = 0 then
      Exit;
    SetLength(Buf, Len);
    Len := WinGetFinalPathNameByHandleW(H, PChar(Buf), Len + 1, VOLUME_NAME_DOS_FLAG);
    if Len = 0 then
      Exit;
    SetLength(Buf, Len);
    ACanonical := ExcludeTrailingPathDelimiter(StripWin32ExtendedPrefix(Buf));
    Result := ACanonical <> '';
  finally
    CloseHandle(H);
  end;
end;

function CanonicalizeWithExistingAncestor(const AAbsPath: string): string;
var
  Cur, Tail, Canon: string;
  Parts: TList<string>;
  SepPos, I: Integer;
begin
  if GetCanonicalExistingPath(AAbsPath, Canon) then
    Exit(Canon);

  Cur := ExcludeTrailingPathDelimiter(AAbsPath);
  Parts := TList<string>.Create;
  try
    while (Cur <> '') and (not Cur.EndsWith(':')) do
    begin
      if GetCanonicalExistingPath(Cur, Canon) then
      begin
        Result := Canon;
        for I := Parts.Count - 1 downto 0 do
          Result := TPath.Combine(EnsureBaseDirForCombine(Result), Parts[I]);
        Exit(ExcludeTrailingPathDelimiter(Result));
      end;
      SepPos := LastDelimiter('\', Cur);
      if SepPos <= 0 then
        Break;
      Tail := Copy(Cur, SepPos + 1, MaxInt);
      if Tail <> '' then
        Parts.Add(Tail);
      Cur := Copy(Cur, 1, SepPos - 1);
      if (Length(Cur) = 2) and (Cur[2] = ':') then
      begin
        if GetCanonicalExistingPath(Cur + '\', Canon) then
        begin
          Result := Canon;
          for I := Parts.Count - 1 downto 0 do
            Result := TPath.Combine(EnsureBaseDirForCombine(Result), Parts[I]);
          Exit(ExcludeTrailingPathDelimiter(Result));
        end;
        Break;
      end;
    end;
    Result := ExcludeTrailingPathDelimiter(AAbsPath);
  finally
    Parts.Free;
  end;
end;

procedure RejectReparsePointsAlongPath(const AAbsPath, AStopRoot, AOriginal: string);
var
  Cur: string;
  Attrs: DWORD;
  SepPos: Integer;
begin
  Cur := ExcludeTrailingPathDelimiter(AAbsPath);
  while (Cur <> '') and (not Cur.EndsWith(':')) do
  begin
    if (AStopRoot <> '') and (SameText(Cur, AStopRoot) or (not IsPathInsideRoot(Cur, AStopRoot))) then
      Break;
    Attrs := GetFileAttributesW(PChar(Cur));
    if (Attrs <> INVALID_FILE_ATTRIBUTES) and ((Attrs and FILE_ATTRIBUTE_REPARSE_POINT) <> 0) then
      raise EMCPError.Create('path_outside_workdir',
        'Symbolic links and junctions are not permitted', AOriginal);
    SepPos := LastDelimiter('\', Cur);
    if SepPos <= 3 then
      Break;
    Cur := Copy(Cur, 1, SepPos - 1);
  end;
end;

function HasDriveOrRootPrefix(const ASlashNormalized: string): Boolean;
begin
  Result := ASlashNormalized.StartsWith('\') or
    ((Length(ASlashNormalized) >= 2) and
     CharInSet(ASlashNormalized[1], ['A'..'Z', 'a'..'z']) and
     (ASlashNormalized[2] = ':'));
end;

function NormalizeAbsoluteDir(const ADir, AParamName: string): string;
var
  S, Expanded, Canon: string;
begin
  S := StringReplace(Trim(ADir), '/', '\', [rfReplaceAll]);
  if S = '' then
    raise EMCPError.Create('invalid_argument', AParamName + ' must not be empty');
  if not TPath.HasValidPathChars(S, False) then
    raise EMCPError.Create('invalid_argument', AParamName + ' contains invalid path characters', ADir);
  if not IsStrictAbsolutePath(S) then
    raise EMCPError.Create('invalid_argument', AParamName + ' must be an absolute path', ADir);
  ValidateSafePathSegments(S, ADir, True);
  Expanded := ExcludeTrailingPathDelimiter(ExpandFileName(S));
  if GetCanonicalExistingPath(Expanded, Canon) then
    Result := Canon
  else
    Result := Expanded;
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
  if (Frac(D) <> 0.0) or (D < -9007199254740992.0) or (D > 9007199254740992.0) then
    raise EMCPError.Create('invalid_argument', Format('"%s" must be an exact 64-bit integer', [Key]));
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

function TWorkDir.FindAllowedReadRoot(const AFullPath: string): string;
var
  I: Integer;
begin
  if IsPathInsideRoot(AFullPath, FRoot) then
    Exit(FRoot);
  for I := 0 to High(FAllowReadRoots) do
    if IsPathInsideRoot(AFullPath, FAllowReadRoots[I]) then
      Exit(FAllowReadRoots[I]);
  Result := '';
end;

function TWorkDir.IsAllowedReadPath(const AFullPath: string): Boolean;
begin
  Result := FindAllowedReadRoot(AFullPath) <> '';
end;

function TWorkDir.ResolvePath(const APath: string; AForWrite: Boolean): string;
var
  S, Full, Canon: string;
  HasRootOrDrive: Boolean;
begin
  S := StringReplace(Trim(APath), '/', '\', [rfReplaceAll]);
  if S = '' then
    raise EMCPError.Create('invalid_argument', 'Path argument is empty');
  if not TPath.HasValidPathChars(S, False) then
    raise EMCPError.Create('invalid_argument', 'Path contains invalid characters', APath);

  HasRootOrDrive := HasDriveOrRootPrefix(S);
  if IsDevicePrefixPath(S) then
    raise EMCPError.Create('path_outside_workdir', 'Device paths are not permitted', APath);

  if AForWrite then
  begin
    if HasRootOrDrive then
      raise EMCPError.Create('path_outside_workdir',
        'Only paths relative to the working directory are accepted for writing', APath);
    ValidateSafePathSegments(S, APath, False);
    Full := ExcludeTrailingPathDelimiter(ExpandFileName(TPath.Combine(EnsureBaseDirForCombine(FRoot), S)));
    if not IsPathInsideRoot(Full, FRoot) then
      raise EMCPError.Create('path_outside_workdir',
        'Path resolves outside the working directory', APath);
    RejectReparsePointsAlongPath(Full, FRoot, APath);
    Canon := CanonicalizeWithExistingAncestor(Full);
    if not IsPathInsideRoot(Canon, FRoot) then
      raise EMCPError.Create('path_outside_workdir',
        'Path resolves outside the working directory', APath);
    if SameText(Canon, FRoot) then
      raise EMCPError.Create('invalid_argument',
        'Write path must target a file or subdirectory inside the working directory', APath);
    if IsPathInsideRoot(Canon, InboxDir) then
      raise EMCPError.Create('inbox_readonly',
        'The inbox is read-only and cannot be written by the server', APath);
    if IsPathInsideRoot(Canon, LogDir) or IsPathInsideRoot(Canon, JobsDir) then
      raise EMCPError.Create('path_outside_workdir',
        'Writing inside log/ or jobs/ is not permitted', APath);
    Full := Canon;
  end
  else
  begin
    if HasRootOrDrive then
    begin
      if not IsStrictAbsolutePath(S) then
        raise EMCPError.Create('path_outside_workdir',
          'Path resolves outside allowed read roots', APath);
      ValidateSafePathSegments(S, APath, True);
      Full := ExcludeTrailingPathDelimiter(ExpandFileName(S));
      if not IsAllowedReadPath(Full) then
        raise EMCPError.Create('path_outside_workdir',
          'Path resolves outside the working directory and allowed read roots', APath);
      RejectReparsePointsAlongPath(Full, FindAllowedReadRoot(Full), APath);
      Canon := CanonicalizeWithExistingAncestor(Full);
      if not IsAllowedReadPath(Canon) then
        raise EMCPError.Create('path_outside_workdir',
          'Path resolves outside the working directory and allowed read roots', APath);
      Full := Canon;
    end
    else
    begin
      ValidateSafePathSegments(S, APath, False);
      Full := ExcludeTrailingPathDelimiter(ExpandFileName(TPath.Combine(EnsureBaseDirForCombine(FRoot), S)));
      if not IsPathInsideRoot(Full, FRoot) then
        raise EMCPError.Create('path_outside_workdir',
          'Path resolves outside the working directory', APath);
      RejectReparsePointsAlongPath(Full, FRoot, APath);
      Canon := CanonicalizeWithExistingAncestor(Full);
      if not IsPathInsideRoot(Canon, FRoot) then
        raise EMCPError.Create('path_outside_workdir',
          'Path resolves outside the working directory', APath);
      Full := Canon;
    end;
  end;

  Result := Full;
end;

function TWorkDir.ResolveProjectReadPath(const AProjectBaseDir, ASubPath: string): string;
var
  S, BaseStr, Base, Full, Canon: string;
begin
  S := StringReplace(Trim(ASubPath), '/', '\', [rfReplaceAll]);
  if S = '' then
    raise EMCPError.Create('invalid_argument', 'Path argument is empty');
  if not TPath.HasValidPathChars(S, False) then
    raise EMCPError.Create('invalid_argument', 'Project path contains invalid characters', ASubPath);
  if IsDevicePrefixPath(S) then
    raise EMCPError.Create('path_outside_workdir', 'Device paths are not permitted', ASubPath);

  if HasDriveOrRootPrefix(S) then
  begin
    if not IsStrictAbsolutePath(S) then
      raise EMCPError.Create('path_outside_workdir',
        'Project path resolves outside allowed read roots', ASubPath);
    ValidateSafePathSegments(S, ASubPath, True);
    Full := ExcludeTrailingPathDelimiter(ExpandFileName(S));
  end
  else
  begin
    if Pos(':', S) > 0 then
      raise EMCPError.Create('invalid_argument',
        'Alternate data streams are not permitted in project paths', ASubPath);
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
    Full := ExcludeTrailingPathDelimiter(ExpandFileName(TPath.Combine(EnsureBaseDirForCombine(Base), S)));
    ValidateSafePathSegments(Full, ASubPath, True);
  end;

  if not IsAllowedReadPath(Full) then
    raise EMCPError.Create('path_outside_workdir',
      'Project path resolves outside the working directory and allowed read roots', ASubPath);
  RejectReparsePointsAlongPath(Full, FindAllowedReadRoot(Full), ASubPath);
  Canon := CanonicalizeWithExistingAncestor(Full);
  if not IsAllowedReadPath(Canon) then
    raise EMCPError.Create('path_outside_workdir',
      'Project path resolves outside the working directory and allowed read roots', ASubPath);

  Result := Canon;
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
  if SameText(ExcludeTrailingPathDelimiter(AAbsPath), FRoot) then
    Result := '.'
  else if StartsText(FRoot + '\', AAbsPath) then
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
    S, Full, Canon: string;
  begin
    Result := '';
    V := AParent.Values[AKey];
    if not (V is TJSONString) then
      Exit;
    S := StringReplace(Trim(TJSONString(V).Value), '/', '\', [rfReplaceAll]);
    if (S = '') or (not TPath.HasValidPathChars(S, False)) then
      Exit;
    try
      ValidateSafePathSegments(S, S, True);
      if HasDriveOrRootPrefix(S) then
      begin
        if not IsStrictAbsolutePath(S) then
          Exit;
        Full := ExcludeTrailingPathDelimiter(ExpandFileName(S));
      end
      else
        Full := ExcludeTrailingPathDelimiter(ExpandFileName(TPath.Combine(EnsureBaseDirForCombine(RootNorm), S)));
      if not IsPathInsideRoot(Full, RootNorm) then
        Exit;
      RejectReparsePointsAlongPath(Full, RootNorm, S);
      if not GetCanonicalExistingPath(Full, Canon) then
        Exit;
      if not IsPathInsideRoot(Canon, RootNorm) then
        Exit;
      if TFile.Exists(Canon) then
        Result := Canon;
    except
      on EMCPError do
        Result := '';
    end;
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
      WriteMcpStderrLine('PVDCalcMCP: journal write failed: ' + E.Message);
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
      WriteMcpStderrLine('PVDCalcMCP: journal write failed: ' + E.Message);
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
  VerVal, IdVal, MethodVal, ParamsVal: TJSONValue;
begin
  Result := False;
  AReq.Id := nil;
  AReq.Method := '';
  AReq.Params := nil;
  AReq.IsNotification := False;
  AReq.RawJSON := nil;
  AReq.ErrorCode := -32700;
  AReq.ErrorMessage := 'Parse error';

  Trimmed := Trim(ALine);
  if Trimmed.StartsWith(#$FEFF) then
    Trimmed := Trim(Trimmed.Substring(1));
  if Trimmed.IsEmpty then
  begin
    AReq.ErrorCode := -32600;
    AReq.ErrorMessage := 'Invalid Request';
    Exit;
  end;

  Root := TJSONObject.ParseJSONValue(Trimmed);
  if Root = nil then
    Exit;

  if not (Root is TJSONObject) then
  begin
    Root.Free;
    AReq.ErrorCode := -32600;
    AReq.ErrorMessage := 'Invalid Request: root must be an object';
    Exit;
  end;

  Obj := TJSONObject(Root);
  IdVal := Obj.Values['id'];
  if IdVal <> nil then
  begin
    if (IdVal is TJSONString) or (IdVal is TJSONNumber) then
      AReq.Id := TJSONValue(IdVal.Clone)
    else
    begin
      Obj.Free;
      AReq.ErrorCode := -32600;
      AReq.ErrorMessage := 'Invalid Request: id must be a string or number';
      Exit;
    end;
  end
  else
    AReq.IsNotification := True;

  VerVal := Obj.Values['jsonrpc'];
  if (VerVal = nil) or (not (VerVal is TJSONString)) or (TJSONString(VerVal).Value <> '2.0') then
  begin
    Obj.Free;
    AReq.ErrorCode := -32600;
    AReq.ErrorMessage := 'Invalid Request: jsonrpc must be "2.0"';
    Exit;
  end;

  MethodVal := Obj.Values['method'];
  if (MethodVal = nil) or (not (MethodVal is TJSONString)) or
     (Trim(TJSONString(MethodVal).Value) = '') then
  begin
    Obj.Free;
    AReq.ErrorCode := -32600;
    AReq.ErrorMessage := 'Invalid Request: method must be a non-empty string';
    Exit;
  end;
  AReq.Method := TJSONString(MethodVal).Value;

  ParamsVal := Obj.Values['params'];
  if (ParamsVal <> nil) and (not (ParamsVal is TJSONNull)) then
  begin
    if not (ParamsVal is TJSONObject) then
    begin
      Obj.Free;
      AReq.ErrorCode := -32602;
      AReq.ErrorMessage := 'Invalid params: params must be an object';
      Exit;
    end;
    AReq.Params := TJSONObject(ParamsVal);
  end
  else
    AReq.Params := nil;

  AReq.RawJSON := Obj;
  AReq.ErrorCode := 0;
  AReq.ErrorMessage := '';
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
    try
      AResponse := TMCPProtocol.MakeError(Req.Id, Req.ErrorCode, Req.ErrorMessage);
      ADiagnostic := 'PVDCalcMCP: ' + Req.ErrorMessage;
      Result := True;
    finally
      Req.Id.Free;
    end;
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
      if Req.Params = nil then
      begin
        AResponse := TMCPProtocol.MakeError(Req.Id, -32602, 'Invalid params: missing params');
        Result := True;
        Exit;
      end;
      NameVal := Req.Params.Values['name'];
      if (NameVal = nil) or (not (NameVal is TJSONString)) or
         (Trim(TJSONString(NameVal).Value) = '') then
      begin
        AResponse := TMCPProtocol.MakeError(Req.Id, -32602, 'Invalid params: missing params.name');
        Result := True;
        Exit;
      end;
      ToolName := TJSONString(NameVal).Value;

      ArgsVal := Req.Params.Values['arguments'];
      if (ArgsVal <> nil) and (not (ArgsVal is TJSONNull)) then
      begin
        if not (ArgsVal is TJSONObject) then
        begin
          AResponse := TMCPProtocol.MakeError(Req.Id, -32602, 'Invalid params: params.arguments must be an object');
          Result := True;
          Exit;
        end;
        ToolArgs := TJSONObject(ArgsVal);
      end;

      if not FRegistry.HasTool(ToolName) then
      begin
        ErrObj := MCPErrorJSON('tool_not_found', 'Tool not found: ' + ToolName, ToolName);
        try
          FJournal.LogCall(ToolName, ToolArgs, nil, ErrObj, SW.ElapsedMilliseconds);
        finally
          ErrObj.Free;
        end;
        AResponse := TMCPProtocol.MakeError(Req.Id, -32602, 'Unknown tool: ' + ToolName);
        Result := True;
        Exit;
      end;

      try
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

procedure WriteMcpStdoutLine(const ALine: string);
var
  H: THandle;
  Bytes: TBytes;
  Written, Total, Remaining: DWORD;
begin
  Bytes := TEncoding.UTF8.GetBytes(ALine + #10);
  if Length(Bytes) = 0 then
    Exit;
  H := GetStdHandle(STD_OUTPUT_HANDLE);
  if (H = 0) or (H = INVALID_HANDLE_VALUE) then
    Exit;
  Total := 0;
  Remaining := DWORD(Length(Bytes));
  while Remaining > 0 do
  begin
    Written := 0;
    if (not WriteFile(H, Bytes[Total], Remaining, Written, nil)) or (Written = 0) then
      Break;
    Inc(Total, Written);
    Dec(Remaining, Written);
  end;
end;

function ReadUtf8LineBounded(AStdIn: THandle; var ACarry: TBytes;
  out ALine: string; out ATooLong: Boolean): Boolean;
var
  Buf: array[0..8191] of Byte;
  ReadBytes: DWORD;
  LineLen, I, NewCarryLen: Integer;
  LineBytes: TBytes;
  FoundNl: Boolean;
begin
  ALine := '';
  ATooLong := False;
  LineLen := 0;
  SetLength(LineBytes, 0);

  while True do
  begin
    FoundNl := False;
    for I := 0 to High(ACarry) do
      if ACarry[I] = 10 then
      begin
        LineLen := I;
        FoundNl := True;
        Break;
      end;

    if FoundNl then
    begin
      if (LineLen > 0) and (ACarry[LineLen - 1] = 13) then
        SetLength(LineBytes, LineLen - 1)
      else
        SetLength(LineBytes, LineLen);
      if Length(LineBytes) > 0 then
        Move(ACarry[0], LineBytes[0], Length(LineBytes));
      NewCarryLen := Length(ACarry) - (LineLen + 1);
      if NewCarryLen > 0 then
        Move(ACarry[LineLen + 1], ACarry[0], NewCarryLen);
      SetLength(ACarry, NewCarryLen);
      ALine := TEncoding.UTF8.GetString(LineBytes);
      Exit(True);
    end;

    if Length(ACarry) > MAX_MCP_LINE_BYTES then
    begin
      SetLength(ACarry, 0);
      ATooLong := True;
      while ReadFile(AStdIn, Buf[0], SizeOf(Buf), ReadBytes, nil) and (ReadBytes > 0) do
      begin
        for I := 0 to Integer(ReadBytes) - 1 do
          if Buf[I] = 10 then
          begin
            NewCarryLen := Integer(ReadBytes) - (I + 1);
            if NewCarryLen > 0 then
            begin
              SetLength(ACarry, NewCarryLen);
              Move(Buf[I + 1], ACarry[0], NewCarryLen);
            end;
            Exit(True);
          end;
      end;
      Exit(True);
    end;

    ReadBytes := 0;
    if (not ReadFile(AStdIn, Buf[0], SizeOf(Buf), ReadBytes, nil)) or (ReadBytes = 0) then
    begin
      if Length(ACarry) > 0 then
      begin
        LineLen := Length(ACarry);
        if (LineLen > 0) and (ACarry[LineLen - 1] = 13) then
          Dec(LineLen);
        ALine := TEncoding.UTF8.GetString(ACarry, 0, LineLen);
        SetLength(ACarry, 0);
        Exit(True);
      end;
      Exit(False);
    end;

    I := Length(ACarry);
    SetLength(ACarry, I + Integer(ReadBytes));
    Move(Buf[0], ACarry[I], ReadBytes);
  end;
end;

procedure RunServer;
var
  WorkDir: TWorkDir;
  Session: TMcpSession;
  StdIn: THandle;
  Carry: TBytes;
  Line, Response, Diagnostic: string;
  TooLong: Boolean;
begin
  WorkDir := TWorkDir.CreateFromCommandLine;
  try
    WorkDir.EnsureLayout;
    Session := TMcpSession.Create(WorkDir, True);
    try
      StdIn := GetStdHandle(STD_INPUT_HANDLE);
      SetLength(Carry, 0);
      WriteMcpStderrLine('PVDCalcMCP: workdir=' + WorkDir.Root);

      while ReadUtf8LineBounded(StdIn, Carry, Line, TooLong) do
      begin
        if TooLong then
        begin
          WriteMcpStdoutLine(TMCPProtocol.MakeError(nil, -32600, 'Invalid Request: line exceeds maximum allowed length'));
          WriteMcpStderrLine('PVDCalcMCP: dropped oversized request line');
          Continue;
        end;
        if Session.HandleLine(Line, Response, Diagnostic) then
        begin
          WriteMcpStdoutLine(Response);
          if Diagnostic <> '' then
            WriteMcpStderrLine(Diagnostic);
        end
        else if Diagnostic <> '' then
          WriteMcpStderrLine(Diagnostic);
      end;
    finally
      Session.Free;
    end;
  finally
    WorkDir.Free;
  end;
end;

initialization
  GStderrLock := TCriticalSection.Create;

finalization
  FreeAndNil(GStderrLock);

end.
