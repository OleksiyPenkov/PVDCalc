unit PVDCalc.McpJobs;

interface

uses
  System.SysUtils, System.Classes, System.IOUtils, System.JSON,
  System.SyncObjs, System.Diagnostics, System.Generics.Collections,
  PVDCalc.McpServer;

const
  MAX_QUEUED_JOBS = 16;
  MAX_TERMINAL_JOBS = 128;
  JOB_SAVE_INTERVAL_MS = 250;
  JOB_WAIT_POLL_MS = 50;
  DEF_JOB_WAIT_S = 300;
  MAX_JOB_WAIT_S = 900;

type
  TJobState = (jsQueued, jsRunning, jsFinished, jsFailed, jsCancelled);
  TJobKind = (jkFitChamber, jkOptimizeProcess);

  TJob = class;

  TJobBody = reference to procedure(AJob: TJob);

  TJob = class
  private
    FLock: TCriticalSection;
    FId: string;
    FKind: TJobKind;
    FDir: string;
    FState: TJobState;
    FSeed: Int64;
    FIteration: Integer;
    FMaxIterations: Integer;
    FBestValue: Double;
    FLastMessage: string;
    FStartedUTC: string;
    FFinishedUTC: string;
    FStopwatch: TStopwatch;
    FSinceSave: TStopwatch;
    FCancelFlag: Integer;
    FDoneEvent: TEvent;
    FWaiters: Integer;
    FResultObj: TJSONObject;
    FErrorObj: TJSONObject;
    FBody: TJobBody;
    FSaveWarned: Boolean;
    function StatusJSONLocked: TJSONObject;
    procedure SaveLocked;
    function GetState: TJobState;
    function GetSeed: Int64;
    procedure SetSeed(AValue: Int64);
    function GetIteration: Integer;
    function GetMaxIterations: Integer;
    procedure SetMaxIterations(AValue: Integer);
    function GetBestValue: Double;
    procedure SetBestValue(AValue: Double);
    function GetLastMessage: string;
    procedure SetLastMessage(const AValue: string);
    function GetCancelRequested: Boolean;
    procedure SetCancelRequested(AValue: Boolean);
    procedure SetResultObj(AValue: TJSONObject);
    function GetElapsedMs: Int64;
    function GetStartedUTC: string;
    function GetHasResult: Boolean;
  public
    constructor Create(const AId: string; AKind: TJobKind; const ADir: string);
    destructor Destroy; override;
    procedure Progress(AIteration: Integer; ABest: Double; const AMsg: string = '');
    function StatusJSON: TJSONObject;
    procedure SaveJobFile;
    function CloneResult: TJSONObject;
    function CloneError: TJSONObject;
    procedure SetError(const ACode, AMessage, ADetail: string);
    function CancelFlagPtr: PInteger;

    property Id: string read FId;
    property Kind: TJobKind read FKind;
    property Dir: string read FDir;
    property State: TJobState read GetState;
    property Seed: Int64 read GetSeed write SetSeed;
    property Iteration: Integer read GetIteration;
    property MaxIterations: Integer read GetMaxIterations write SetMaxIterations;
    property BestValue: Double read GetBestValue write SetBestValue;
    property LastMessage: string read GetLastMessage write SetLastMessage;
    property ElapsedMs: Int64 read GetElapsedMs;
    property StartedUTC: string read GetStartedUTC;
    property HasResult: Boolean read GetHasResult;
    property CancelRequested: Boolean read GetCancelRequested write SetCancelRequested;
    property ResultObj: TJSONObject write SetResultObj;
  end;

  TJobManager = class
  private
    FWorkDir: TWorkDir;
    FJournal: TJournal;
    FJobs: TObjectDictionary<string, TJob>;
    FTerminalOrder: TList<string>;
    FQueue: TQueue<TJob>;
    FWorker: TThread;
    FLock: TCriticalSection;
    FWake: TEvent;
    FTerminating: Integer;
    FRunning: TJob;
    function IsTerminating: Boolean;
    function TakeNext: TJob;
    procedure RunJob(AJob: TJob);
    procedure AbandonJob(AJob: TJob; AException: Exception);
    procedure RemoveFromQueueLocked(AJob: TJob);
    procedure RecordTerminalLocked(const AId: string);
    procedure EvictOldTerminalJobsLocked;
    function UnknownStatus(const AId: string): TJSONObject;
  public
    constructor Create(AWorkDir: TWorkDir; AJournal: TJournal = nil);
    destructor Destroy; override;
    function Submit(AKind: TJobKind; ASeed: Int64; const ABody: TJobBody;
      const ARequest: TJSONObject): TJob;
    function Find(const AId: string): TJob;
    function Status(const AId: string): TJSONObject;
    function WaitFor(const AId: string; ATimeoutMs: Integer): TJSONObject;
    function ResultOf(const AId: string): TJSONObject;
    function Cancel(const AId: string): TJSONObject;
    function QueuedCount: Integer;
  end;

function JobStateName(AState: TJobState): string;
function JobKindName(AKind: TJobKind): string;
function JobKindPrefix(AKind: TJobKind): string;
function DrawPositiveSeedFromGuid: Int64;

implementation

type
  TJobWorker = class(TThread)
  private
    FManager: TJobManager;
  protected
    procedure Execute; override;
  public
    constructor Create(AManager: TJobManager);
  end;

function JobStateName(AState: TJobState): string;
begin
  case AState of
    jsQueued:    Result := 'queued';
    jsRunning:   Result := 'running';
    jsFinished:  Result := 'finished';
    jsFailed:    Result := 'failed';
    jsCancelled: Result := 'cancelled';
  else
    Result := 'unknown';
  end;
end;

function JobKindName(AKind: TJobKind): string;
begin
  case AKind of
    jkFitChamber:      Result := 'fit_chamber';
    jkOptimizeProcess: Result := 'optimize_process';
  else
    Result := 'unknown';
  end;
end;

function JobKindPrefix(AKind: TJobKind): string;
begin
  case AKind of
    jkFitChamber:      Result := 'fit';
    jkOptimizeProcess: Result := 'opt';
  else
    Result := 'job';
  end;
end;

function DrawPositiveSeedFromGuid: Int64;
var
  Guid: TGUID;
begin
  Guid := TGUID.NewGuid;
  Result := Int64(Guid.D1 and $7FFFFFFF);
  if Result <= 0 then
    Result := 1;
end;

constructor TJob.Create(const AId: string; AKind: TJobKind; const ADir: string);
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FDoneEvent := TEvent.Create(nil, True, False, '');
  FWaiters := 0;
  FId := AId;
  FKind := AKind;
  FDir := ADir;
  FState := jsQueued;
  FSeed := -1;
  FBestValue := 0.0;
  FStopwatch := TStopwatch.Create;
  FSinceSave := TStopwatch.Create;
end;

destructor TJob.Destroy;
begin
  FBody := nil;
  FResultObj.Free;
  FErrorObj.Free;
  FDoneEvent.Free;
  FLock.Free;
  inherited Destroy;
end;

function TJob.StatusJSONLocked: TJSONObject;
begin
  Result := TJSONObject.Create;
  try
    Result.AddPair('job_id', FId);
    Result.AddPair('state', JobStateName(FState));
    Result.AddPair('kind', JobKindName(FKind));
    Result.AddPair('iteration', TJSONNumber.Create(FIteration));
    Result.AddPair('max_iterations', TJSONNumber.Create(FMaxIterations));
    Result.AddPair('best_value', JSONArgs.SafeNum(FBestValue));
    Result.AddPair('elapsed_s', JSONArgs.SafeNum(FStopwatch.ElapsedMilliseconds / 1000.0));
    Result.AddPair('last_message', FLastMessage);
    Result.AddPair('seed', TJSONNumber.Create(FSeed));
    if FStartedUTC <> '' then
      Result.AddPair('started_utc', FStartedUTC);
    if FFinishedUTC <> '' then
      Result.AddPair('finished_utc', FFinishedUTC);
  except
    Result.Free;
    raise;
  end;
end;

procedure TJob.SaveLocked;
var
  Obj: TJSONObject;
begin
  try
    try
      Obj := StatusJSONLocked;
      try
        if (FState = jsFailed) and (FErrorObj <> nil) then
          Obj.AddPair('error', FErrorObj.Clone as TJSONValue);
        WriteJSONFileAtomic(TPath.Combine(FDir, 'job.json'), Obj);
      finally
        Obj.Free;
      end;
    except
      on E: Exception do
        if not FSaveWarned then
        begin
          FSaveWarned := True;
          WriteMcpStderrLine('PVDCalcMCP: cannot write job.json for ' + FId + ': ' +
            E.Message + ' (further failures for this job are not reported)');
        end;
    end;
  finally
    FSinceSave := TStopwatch.StartNew;
  end;
end;

procedure TJob.Progress(AIteration: Integer; ABest: Double; const AMsg: string);
begin
  FLock.Enter;
  try
    FIteration := AIteration;
    FBestValue := ABest;
    if AMsg <> '' then
      FLastMessage := AMsg;
    if (not FSinceSave.IsRunning) or (FSinceSave.ElapsedMilliseconds >= JOB_SAVE_INTERVAL_MS) then
      SaveLocked;
  finally
    FLock.Leave;
  end;
end;

function TJob.StatusJSON: TJSONObject;
begin
  FLock.Enter;
  try
    Result := StatusJSONLocked;
  finally
    FLock.Leave;
  end;
end;

procedure TJob.SaveJobFile;
begin
  FLock.Enter;
  try
    SaveLocked;
  finally
    FLock.Leave;
  end;
end;

function TJob.CloneResult: TJSONObject;
begin
  FLock.Enter;
  try
    if FResultObj = nil then
      Result := nil
    else
      Result := FResultObj.Clone as TJSONObject;
  finally
    FLock.Leave;
  end;
end;

function TJob.CloneError: TJSONObject;
begin
  FLock.Enter;
  try
    if FErrorObj = nil then
      Result := nil
    else
      Result := FErrorObj.Clone as TJSONObject;
  finally
    FLock.Leave;
  end;
end;

procedure TJob.SetError(const ACode, AMessage, ADetail: string);
begin
  FLock.Enter;
  try
    FErrorObj.Free;
    FErrorObj := MCPErrorJSON(ACode, AMessage, ADetail);
  finally
    FLock.Leave;
  end;
end;

function TJob.CancelFlagPtr: PInteger;
begin
  Result := @FCancelFlag;
end;

function TJob.GetState: TJobState;
begin
  FLock.Enter;
  try
    Result := FState;
  finally
    FLock.Leave;
  end;
end;

function TJob.GetSeed: Int64;
begin
  FLock.Enter;
  try
    Result := FSeed;
  finally
    FLock.Leave;
  end;
end;

procedure TJob.SetSeed(AValue: Int64);
begin
  FLock.Enter;
  try
    FSeed := AValue;
  finally
    FLock.Leave;
  end;
end;

function TJob.GetIteration: Integer;
begin
  FLock.Enter;
  try
    Result := FIteration;
  finally
    FLock.Leave;
  end;
end;

function TJob.GetMaxIterations: Integer;
begin
  FLock.Enter;
  try
    Result := FMaxIterations;
  finally
    FLock.Leave;
  end;
end;

procedure TJob.SetMaxIterations(AValue: Integer);
begin
  FLock.Enter;
  try
    FMaxIterations := AValue;
  finally
    FLock.Leave;
  end;
end;

function TJob.GetBestValue: Double;
begin
  FLock.Enter;
  try
    Result := FBestValue;
  finally
    FLock.Leave;
  end;
end;

procedure TJob.SetBestValue(AValue: Double);
begin
  FLock.Enter;
  try
    FBestValue := AValue;
  finally
    FLock.Leave;
  end;
end;

function TJob.GetLastMessage: string;
begin
  FLock.Enter;
  try
    Result := FLastMessage;
  finally
    FLock.Leave;
  end;
end;

procedure TJob.SetLastMessage(const AValue: string);
begin
  FLock.Enter;
  try
    FLastMessage := AValue;
  finally
    FLock.Leave;
  end;
end;

function TJob.GetCancelRequested: Boolean;
begin
  Result := TInterlocked.CompareExchange(FCancelFlag, 0, 0) <> 0;
end;

procedure TJob.SetCancelRequested(AValue: Boolean);
begin
  if AValue then
    TInterlocked.Exchange(FCancelFlag, 1)
  else
    TInterlocked.Exchange(FCancelFlag, 0);
end;

procedure TJob.SetResultObj(AValue: TJSONObject);
begin
  FLock.Enter;
  try
    if AValue <> FResultObj then
    begin
      FResultObj.Free;
      FResultObj := AValue;
    end;
  finally
    FLock.Leave;
  end;
end;

function TJob.GetElapsedMs: Int64;
begin
  FLock.Enter;
  try
    Result := FStopwatch.ElapsedMilliseconds;
  finally
    FLock.Leave;
  end;
end;

function TJob.GetStartedUTC: string;
begin
  FLock.Enter;
  try
    Result := FStartedUTC;
  finally
    FLock.Leave;
  end;
end;

function TJob.GetHasResult: Boolean;
begin
  FLock.Enter;
  try
    Result := FResultObj <> nil;
  finally
    FLock.Leave;
  end;
end;

constructor TJobWorker.Create(AManager: TJobManager);
begin
  FManager := AManager;
  FreeOnTerminate := False;
  inherited Create(False);
end;

procedure TJobWorker.Execute;
var
  Job: TJob;
begin
  NameThreadForDebugging('PVDCalcMCP jobs');
  while not Terminated do
  begin
    Job := nil;
    try
      Job := FManager.TakeNext;
      if Job = nil then
      begin
        FManager.FWake.WaitFor(250);
        Continue;
      end;
      FManager.RunJob(Job);
    except
      on E: Exception do
        FManager.AbandonJob(Job, E);
    end;
  end;
end;

constructor TJobManager.Create(AWorkDir: TWorkDir; AJournal: TJournal);
begin
  inherited Create;
  if AWorkDir = nil then
    raise EMCPError.Create('invalid_argument', 'AWorkDir must not be nil');
  FWorkDir := AWorkDir;
  FJournal := AJournal;
  FLock := TCriticalSection.Create;
  FWake := TEvent.Create(nil, False, False, '');
  FJobs := TObjectDictionary<string, TJob>.Create([doOwnsValues]);
  FTerminalOrder := TList<string>.Create;
  FQueue := TQueue<TJob>.Create;
  FWorker := TJobWorker.Create(Self);
end;

destructor TJobManager.Destroy;
var
  QJob: TJob;
begin
  if FLock <> nil then
  begin
    FLock.Enter;
    try
      TInterlocked.Exchange(FTerminating, 1);
      if FRunning <> nil then
        FRunning.CancelRequested := True;
      while (FQueue <> nil) and (FQueue.Count > 0) do
      begin
        QJob := FQueue.Dequeue;
        QJob.FLock.Enter;
        try
          QJob.CancelRequested := True;
          if QJob.FState = jsQueued then
          begin
            QJob.FState := jsCancelled;
            QJob.FFinishedUTC := NowUTCString;
            QJob.FBody := nil;
            QJob.SaveLocked;
          end;
          QJob.FDoneEvent.SetEvent;
        finally
          QJob.FLock.Leave;
        end;
      end;
    finally
      FLock.Leave;
    end;
  end;
  if FWorker <> nil then
  begin
    FWorker.Terminate;
    if FWake <> nil then
      FWake.SetEvent;
    FWorker.WaitFor;
    FWorker.Free;
    FWorker := nil;
  end;
  FQueue.Free;
  FTerminalOrder.Free;
  FJobs.Free;
  FWake.Free;
  FLock.Free;
  inherited Destroy;
end;

function TJobManager.IsTerminating: Boolean;
begin
  Result := TInterlocked.CompareExchange(FTerminating, 0, 0) <> 0;
end;

function TJobManager.UnknownStatus(const AId: string): TJSONObject;
begin
  Result := TJSONObject.Create;
  try
    Result.AddPair('job_id', AId);
    Result.AddPair('state', 'unknown');
  except
    Result.Free;
    raise;
  end;
end;

function TJobManager.Submit(AKind: TJobKind; ASeed: Int64; const ABody: TJobBody;
  const ARequest: TJSONObject): TJob;
var
  Id, Dir: string;
  Job: TJob;
begin
  if not Assigned(ABody) then
    raise EMCPError.Create('internal', 'Job submitted without a body');

  FLock.Enter;
  try
    if IsTerminating then
      raise EMCPError.Create('server_stopping', 'The server is shutting down');
    if FQueue.Count >= MAX_QUEUED_JOBS then
      raise EMCPError.Create('too_many_jobs',
        Format('At most %d jobs may be queued; wait for one to finish or cancel one',
          [MAX_QUEUED_JOBS]), Format('queued=%d', [FQueue.Count]));

    Dir := NewStampFolder(FWorkDir.JobsDir, JobKindPrefix(AKind), Id);
    Job := TJob.Create(Id, AKind, Dir);
    try
      Job.FSeed := ASeed;
      Job.FBody := ABody;
      WriteJSONFileAtomic(TPath.Combine(Dir, 'request.json'), ARequest);
      FJobs.Add(Id, Job);
    except
      Job.Free;
      raise;
    end;
    Job.SaveJobFile;
    FQueue.Enqueue(Job);
    EvictOldTerminalJobsLocked;
    Result := Job;
  finally
    FLock.Leave;
  end;
  FWake.SetEvent;
end;

function TJobManager.Find(const AId: string): TJob;
begin
  FLock.Enter;
  try
    if not FJobs.TryGetValue(AId, Result) then
      Result := nil;
  finally
    FLock.Leave;
  end;
end;

function TJobManager.QueuedCount: Integer;
begin
  FLock.Enter;
  try
    Result := FQueue.Count;
  finally
    FLock.Leave;
  end;
end;

function TJobManager.TakeNext: TJob;
var
  Job: TJob;
begin
  Result := nil;
  FLock.Enter;
  try
    if IsTerminating or (FQueue.Count = 0) then
      Exit;
    Job := FQueue.Dequeue;
    FRunning := Job;
    Job.FLock.Enter;
    try
      Job.FState := jsRunning;
      Job.FStartedUTC := NowUTCString;
      Job.FStopwatch := TStopwatch.StartNew;
      Job.SaveLocked;
    finally
      Job.FLock.Leave;
    end;
    Result := Job;
  finally
    FLock.Leave;
  end;
end;

procedure TJobManager.AbandonJob(AJob: TJob; AException: Exception);
begin
  try
    if AJob = nil then
      WriteMcpStderrLine('PVDCalcMCP: job worker error: ' + AException.ClassName + ': ' +
        AException.Message)
    else
      WriteMcpStderrLine('PVDCalcMCP: job worker error on ' + AJob.Id + ': ' +
        AException.ClassName + ': ' + AException.Message);
  except
    on Exception do ;
  end;

  if AJob <> nil then
  begin
    AJob.SetError('internal', AException.Message, AException.ClassName);
    AJob.FLock.Enter;
    try
      AJob.FBody := nil;
      if AJob.FState = jsRunning then
      begin
        AJob.FState := jsFailed;
        AJob.FStopwatch.Stop;
        AJob.FFinishedUTC := NowUTCString;
        AJob.SaveLocked;
      end;
      AJob.FDoneEvent.SetEvent;
    finally
      AJob.FLock.Leave;
    end;
  end;

  FLock.Enter;
  try
    if AJob <> nil then
      RecordTerminalLocked(AJob.Id);
    FRunning := nil;
  finally
    FLock.Leave;
  end;
end;

procedure TJobManager.RunJob(AJob: TJob);
var
  StatusObj: TJSONObject;
  FinalState: TJobState;
  Cancelled: Boolean;
begin
  FinalState := jsFailed;
  try
    try
      AJob.FBody(AJob);
      Cancelled := AJob.CancelRequested;
      if AJob.HasResult then
        FinalState := jsFinished
      else if Cancelled then
        FinalState := jsCancelled
      else
      begin
        AJob.SetError('internal', 'Job completed without producing a result', AJob.Id);
        FinalState := jsFailed;
      end;
    except
      on E: EMCPError do
      begin
        AJob.SetError(E.Code, E.Message, E.Detail);
        FinalState := jsFailed;
      end;
      on E: Exception do
      begin
        AJob.SetError('internal', E.Message, E.ClassName);
        FinalState := jsFailed;
      end;
    end;
  finally
    AJob.FLock.Enter;
    try
      AJob.FBody := nil;
      AJob.FState := FinalState;
      AJob.FStopwatch.Stop;
      AJob.FFinishedUTC := NowUTCString;
      AJob.SaveLocked;
      StatusObj := AJob.StatusJSONLocked;
      AJob.FDoneEvent.SetEvent;
    finally
      AJob.FLock.Leave;
    end;

    FLock.Enter;
    try
      RecordTerminalLocked(AJob.Id);
      FRunning := nil;
    finally
      FLock.Leave;
    end;

    try
      if FJournal <> nil then
        FJournal.LogEvent('job', StatusObj);
    finally
      StatusObj.Free;
    end;
  end;
end;

function TJobManager.Status(const AId: string): TJSONObject;
var
  Job: TJob;
begin
  FLock.Enter;
  try
    if not FJobs.TryGetValue(AId, Job) then
      Exit(UnknownStatus(AId));
    Result := Job.StatusJSON;
  finally
    FLock.Leave;
  end;
end;

function TJobManager.WaitFor(const AId: string; ATimeoutMs: Integer): TJSONObject;
var
  Job: TJob;
  SW: TStopwatch;
  Waited, Remaining: Int64;
  WaitSlice: Cardinal;
begin
  FLock.Enter;
  try
    if not FJobs.TryGetValue(AId, Job) then
    begin
      Result := UnknownStatus(AId);
      try
        Result.AddPair('waited_s', JSONArgs.SafeNum(0.0));
      except
        Result.Free;
        raise;
      end;
      Exit;
    end;
    Inc(Job.FWaiters);
  finally
    FLock.Leave;
  end;

  try
    if ATimeoutMs < 0 then
      ATimeoutMs := 0;

    SW := TStopwatch.StartNew;
    while not (Job.State in [jsFinished, jsFailed, jsCancelled]) do
    begin
      Remaining := Int64(ATimeoutMs) - SW.ElapsedMilliseconds;
      if Remaining <= 0 then
        Break;
      if IsTerminating then
        Break;
      if Remaining > JOB_WAIT_POLL_MS then
        WaitSlice := JOB_WAIT_POLL_MS
      else
        WaitSlice := Cardinal(Remaining);
      if Job.FDoneEvent.WaitFor(WaitSlice) = wrSignaled then
        Break;
    end;
    Waited := SW.ElapsedMilliseconds;

    Result := Job.StatusJSON;
    try
      Result.AddPair('waited_s', JSONArgs.SafeNum(Waited / 1000.0));
    except
      Result.Free;
      raise;
    end;
  finally
    FLock.Enter;
    try
      Dec(Job.FWaiters);
    finally
      FLock.Leave;
    end;
  end;
end;

function TJobManager.ResultOf(const AId: string): TJSONObject;
var
  Job: TJob;
  St: TJobState;
  StatusObj, ErrObj: TJSONObject;
  Detail, Msg: string;
begin
  FLock.Enter;
  try
    if not FJobs.TryGetValue(AId, Job) then
      raise EMCPError.Create('job_unknown',
        Format('No job "%s" on this server. The job registry is in memory only, ' +
          'so every id from before a restart is unknown.', [AId]), AId);
    Inc(Job.FWaiters);
  finally
    FLock.Leave;
  end;

  try
    Job.FLock.Enter;
    try
      St := Job.FState;
      case St of
        jsFinished:
          begin
            if Job.FResultObj = nil then
              raise EMCPError.Create('internal',
                Format('Job %s finished without a result', [AId]), AId);
            Result := Job.FResultObj.Clone as TJSONObject;
          end;

        jsFailed:
          begin
            if Job.FErrorObj = nil then
              ErrObj := nil
            else
              ErrObj := Job.FErrorObj.Clone as TJSONObject;
            try
              if ErrObj = nil then
                Detail := ''
              else
                Detail := ErrObj.ToJSON;
              if (ErrObj <> nil) and (ErrObj.FindValue('message') <> nil) then
                Msg := ErrObj.GetValue<string>('message')
              else
                Msg := 'the job failed';
            finally
              ErrObj.Free;
            end;
            raise EMCPError.Create('job_failed',
              Format('Job %s failed: %s', [AId, Msg]), Detail);
          end;

        jsCancelled:
          begin
            StatusObj := Job.StatusJSONLocked;
            try
              Detail := StatusObj.ToJSON;
            finally
              StatusObj.Free;
            end;
            Msg := Format('Job %s was cancelled and has no result.', [AId]);
            raise EMCPError.Create('job_cancelled', Msg, Detail);
          end;

      else
        StatusObj := Job.StatusJSONLocked;
        try
          Detail := StatusObj.ToJSON;
        finally
          StatusObj.Free;
        end;
        raise EMCPError.Create('job_not_finished',
          Format('Job %s is %s; poll job_status until it is finished',
            [AId, JobStateName(St)]), Detail);
      end;
    finally
      Job.FLock.Leave;
    end;
  finally
    FLock.Enter;
    try
      Dec(Job.FWaiters);
    finally
      FLock.Leave;
    end;
  end;
end;

procedure TJobManager.RecordTerminalLocked(const AId: string);
begin
  if (FTerminalOrder <> nil) and (FTerminalOrder.IndexOf(AId) < 0) then
    FTerminalOrder.Add(AId);
end;

procedure TJobManager.EvictOldTerminalJobsLocked;
var
  I: Integer;
  OldId: string;
  OldJob: TJob;
begin
  if FTerminalOrder = nil then
    Exit;
  I := 0;
  while (FTerminalOrder.Count > MAX_TERMINAL_JOBS) and (I < FTerminalOrder.Count) do
  begin
    OldId := FTerminalOrder[I];
    if FJobs.TryGetValue(OldId, OldJob) then
    begin
      if (OldJob = FRunning) or (OldJob.FWaiters > 0) then
      begin
        Inc(I);
        Continue;
      end;
      FJobs.Remove(OldId);
    end;
    FTerminalOrder.Delete(I);
  end;
end;

procedure TJobManager.RemoveFromQueueLocked(AJob: TJob);
var
  Kept: TArray<TJob>;
  I, N: Integer;
  Item: TJob;
begin
  N := FQueue.Count;
  if N = 0 then
    Exit;
  SetLength(Kept, 0);
  for I := 1 to N do
  begin
    Item := FQueue.Dequeue;
    if Item <> AJob then
    begin
      SetLength(Kept, Length(Kept) + 1);
      Kept[High(Kept)] := Item;
    end;
  end;
  for I := 0 to High(Kept) do
    FQueue.Enqueue(Kept[I]);
end;

function TJobManager.Cancel(const AId: string): TJSONObject;
var
  Job: TJob;
  Ended: Boolean;
begin
  Ended := False;
  FLock.Enter;
  try
    if not FJobs.TryGetValue(AId, Job) then
      Exit(UnknownStatus(AId));

    Job.CancelRequested := True;
    if Job.State = jsQueued then
    begin
      RemoveFromQueueLocked(Job);
      Ended := True;
      Job.FLock.Enter;
      try
        Job.FBody := nil;
        Job.FState := jsCancelled;
        Job.FFinishedUTC := NowUTCString;
        Job.SaveLocked;
        Result := Job.StatusJSONLocked;
        Job.FDoneEvent.SetEvent;
      finally
        Job.FLock.Leave;
      end;
      RecordTerminalLocked(Job.Id);
    end
    else
      Result := Job.StatusJSON;
  finally
    FLock.Leave;
  end;

  if Ended and (FJournal <> nil) then
    FJournal.LogEvent('job', Result);
end;

end.
