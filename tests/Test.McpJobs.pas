unit Test.McpJobs;

interface

uses
  System.SysUtils, System.Classes, System.IOUtils, System.JSON,
  System.SyncObjs, System.Generics.Collections,
  DUnitX.TestFramework,
  PVDCalc.McpServer,
  PVDCalc.McpJobs;

type
  [TestFixture]
  TMcpJobsTests = class
  private
    procedure AssertMcpErrorCode(const AExpectedCode: string; const AProc: TProc);
  public
    [Test]
    procedure TestFifoExecutionWaitProgressAndDiskFiles;
    [Test]
    procedure TestQueueLimitUnknownIdsAndFailedJobErrors;
    [Test]
    procedure TestQueuedAndRunningCancellationAndShutdownJoin;
    [Test]
    procedure TestTerminalJobEviction;
  end;

implementation

procedure TMcpJobsTests.AssertMcpErrorCode(const AExpectedCode: string;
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

procedure TMcpJobsTests.TestFifoExecutionWaitProgressAndDiskFiles;
var
  TempRoot, WorkRoot, Job1Id, Job2Id: string;
  WorkDir: TWorkDir;
  Journal: TJournal;
  Manager: TJobManager;
  Req1, Req2, Wait1, Wait2, Res1, Res2, DiskReq, DiskJob, LineObj, DataObj: TJSONObject;
  Job1, Job2: TJob;
  OrderLock: TCriticalSection;
  OrderList: TList<string>;
  Utf8NoBom: TUTF8Encoding;
  Lines: TArray<string>;
  Line: string;
  FoundJob1Event, FoundJob2Event: Boolean;
  Seed1, Seed2: Int64;
begin
  TempRoot := TPath.Combine(TPath.GetTempPath, 'PVDCalcMcpJobs1_' + TGUID.NewGuid.ToString);
  WorkRoot := TPath.Combine(TempRoot, 'work');
  TDirectory.CreateDirectory(WorkRoot);
  Utf8NoBom := TUTF8Encoding.Create(False);
  OrderLock := TCriticalSection.Create;
  OrderList := TList<string>.Create;
  try
    WorkDir := TWorkDir.Create(WorkRoot);
    try
      WorkDir.EnsureLayout;
      Journal := TJournal.Create(WorkDir.LogDir, WorkDir.Root);
      try
        Manager := TJobManager.Create(WorkDir, Journal);
        try
          Seed1 := DrawPositiveSeedFromGuid;
          Seed2 := DrawPositiveSeedFromGuid;
          Assert.IsTrue(Seed1 > 0);
          Assert.IsTrue(Seed2 > 0);

          Req1 := TJSONObject.Create;
          Req2 := TJSONObject.Create;
          try
            Req1.AddPair('project', 'a.pvdx');
            Req2.AddPair('project', 'b.pvdx');

            Job1 := Manager.Submit(jkFitChamber, Seed1,
              procedure(AJob: TJob)
              var
                OutObj: TJSONObject;
              begin
                OrderLock.Enter;
                try
                  OrderList.Add(AJob.Id);
                finally
                  OrderLock.Leave;
                end;
                AJob.MaxIterations := 10;
                AJob.Progress(4, 0.25, 'fitting step');
                OutObj := TJSONObject.Create;
                OutObj.AddPair('ok', TJSONBool.Create(True));
                OutObj.AddPair('tag', 'first');
                AJob.ResultObj := OutObj;
              end,
              Req1);
            Job1Id := Job1.Id;
            Assert.IsTrue(Job1Id.StartsWith('fit-'));

            Job2 := Manager.Submit(jkOptimizeProcess, Seed2,
              procedure(AJob: TJob)
              var
                OutObj: TJSONObject;
              begin
                OrderLock.Enter;
                try
                  OrderList.Add(AJob.Id);
                finally
                  OrderLock.Leave;
                end;
                AJob.MaxIterations := 5;
                AJob.Progress(5, 0.12, 'optimized');
                OutObj := TJSONObject.Create;
                OutObj.AddPair('ok', TJSONBool.Create(True));
                OutObj.AddPair('tag', 'second');
                AJob.ResultObj := OutObj;
              end,
              Req2);
            Job2Id := Job2.Id;
            Assert.IsTrue(Job2Id.StartsWith('opt-'));
          finally
            Req2.Free;
            Req1.Free;
          end;

          Wait1 := Manager.WaitFor(Job1Id, 5000);
          try
            Assert.AreEqual('finished', Wait1.GetValue<string>('state'));
            Assert.AreEqual('fit_chamber', Wait1.GetValue<string>('kind'));
            Assert.AreEqual(4, Wait1.GetValue<Integer>('iteration'));
            Assert.AreEqual(10, Wait1.GetValue<Integer>('max_iterations'));
            Assert.AreEqual('fitting step', Wait1.GetValue<string>('last_message'));
            Assert.IsTrue(Wait1.GetValue<Double>('waited_s') >= 0.0);
            Assert.IsNotNull(Wait1.Values['started_utc']);
            Assert.IsNotNull(Wait1.Values['finished_utc']);
          finally
            Wait1.Free;
          end;

          Wait2 := Manager.WaitFor(Job2Id, 5000);
          try
            Assert.AreEqual('finished', Wait2.GetValue<string>('state'));
            Assert.AreEqual('optimize_process', Wait2.GetValue<string>('kind'));
            Assert.IsTrue(Wait2.GetValue<Double>('waited_s') >= 0.0);
          finally
            Wait2.Free;
          end;

          Assert.AreEqual<Integer>(2, OrderList.Count);
          Assert.AreEqual(Job1Id, OrderList[0]);
          Assert.AreEqual(Job2Id, OrderList[1]);

          Assert.IsTrue(TFile.Exists(TPath.Combine(Job1.Dir, 'request.json')));
          Assert.IsTrue(TFile.Exists(TPath.Combine(Job1.Dir, 'job.json')));
          Assert.IsTrue(TFile.Exists(TPath.Combine(Job2.Dir, 'request.json')));
          Assert.IsTrue(TFile.Exists(TPath.Combine(Job2.Dir, 'job.json')));

          DiskReq := TJSONObject.ParseJSONValue(
            TFile.ReadAllText(TPath.Combine(Job1.Dir, 'request.json'), Utf8NoBom)) as TJSONObject;
          try
            Assert.AreEqual('a.pvdx', DiskReq.GetValue<string>('project'));
          finally
            DiskReq.Free;
          end;

          DiskJob := TJSONObject.ParseJSONValue(
            TFile.ReadAllText(TPath.Combine(Job1.Dir, 'job.json'), Utf8NoBom)) as TJSONObject;
          try
            Assert.AreEqual('finished', DiskJob.GetValue<string>('state'));
            Assert.AreEqual(Job1Id, DiskJob.GetValue<string>('job_id'));
          finally
            DiskJob.Free;
          end;

          Res1 := Manager.ResultOf(Job1Id);
          try
            Assert.IsTrue(Res1.GetValue<Boolean>('ok'));
            Assert.AreEqual('first', Res1.GetValue<string>('tag'));
          finally
            Res1.Free;
          end;

          Res2 := Manager.ResultOf(Job2Id);
          try
            Assert.IsTrue(Res2.GetValue<Boolean>('ok'));
            Assert.AreEqual('second', Res2.GetValue<string>('tag'));
          finally
            Res2.Free;
          end;

          Res1 := Manager.ResultOf(Job1Id);
          try
            Assert.AreEqual('first', Res1.GetValue<string>('tag'));
          finally
            Res1.Free;
          end;
        finally
          Manager.Free;
        end;
      finally
        Journal.Free;
      end;

      Assert.IsTrue(TFile.Exists(TPath.Combine(WorkDir.LogDir, 'calls.jsonl')));
      Lines := TFile.ReadAllLines(TPath.Combine(WorkDir.LogDir, 'calls.jsonl'), Utf8NoBom);
      FoundJob1Event := False;
      FoundJob2Event := False;
      for Line in Lines do
      begin
        if Trim(Line) = '' then
          Continue;
        LineObj := TJSONObject.ParseJSONValue(Line) as TJSONObject;
        try
          if LineObj.GetValue<string>('event', '') = 'job' then
          begin
            DataObj := LineObj.GetValue<TJSONObject>('data');
            if (DataObj.GetValue<string>('job_id') = Job1Id) and
               (DataObj.GetValue<string>('state') = 'finished') then
              FoundJob1Event := True;
            if (DataObj.GetValue<string>('job_id') = Job2Id) and
               (DataObj.GetValue<string>('state') = 'finished') then
              FoundJob2Event := True;
          end;
        finally
          LineObj.Free;
        end;
      end;
      Assert.IsTrue(FoundJob1Event);
      Assert.IsTrue(FoundJob2Event);
    finally
      WorkDir.Free;
    end;
  finally
    OrderList.Free;
    OrderLock.Free;
    Utf8NoBom.Free;
    if TDirectory.Exists(TempRoot) then
      TDirectory.Delete(TempRoot, True);
  end;
end;

procedure TMcpJobsTests.TestQueueLimitUnknownIdsAndFailedJobErrors;
const
  UnknownId = 'fit-19700101-000000-dead';
var
  TempRoot, WorkRoot, FailId: string;
  WorkDir: TWorkDir;
  Manager: TJobManager;
  GateStarted, GateRelease: TEvent;
  Req, UnkStatus, UnkWait, UnkCancel, FailWait, DiskFail: TJSONObject;
  I: Integer;
  LastQueuedJob, FailJob: TJob;
begin
  TempRoot := TPath.Combine(TPath.GetTempPath, 'PVDCalcMcpJobs2_' + TGUID.NewGuid.ToString);
  WorkRoot := TPath.Combine(TempRoot, 'work');
  TDirectory.CreateDirectory(WorkRoot);
  GateStarted := TEvent.Create(nil, True, False, '');
  GateRelease := TEvent.Create(nil, True, False, '');
  try
    WorkDir := TWorkDir.Create(WorkRoot);
    try
      WorkDir.EnsureLayout;
      Manager := TJobManager.Create(WorkDir, nil);
      try
        Req := TJSONObject.Create;
        try
          Manager.Submit(jkFitChamber, 1,
            procedure(AJob: TJob)
            var
              Res: TJSONObject;
            begin
              GateStarted.SetEvent;
              GateRelease.WaitFor(10000);
              Res := TJSONObject.Create;
              Res.AddPair('gate', TJSONBool.Create(True));
              AJob.ResultObj := Res;
            end,
            Req);

          Assert.AreEqual(TWaitResult.wrSignaled, GateStarted.WaitFor(5000));

          LastQueuedJob := nil;
          for I := 1 to MAX_QUEUED_JOBS do
          begin
            LastQueuedJob := Manager.Submit(jkOptimizeProcess, I + 10,
              procedure(AJob: TJob)
              var
                Res: TJSONObject;
              begin
                Res := TJSONObject.Create;
                Res.AddPair('n', TJSONNumber.Create(AJob.Seed));
                AJob.ResultObj := Res;
              end,
              Req);
          end;
          Assert.AreEqual(MAX_QUEUED_JOBS, Manager.QueuedCount);

          AssertMcpErrorCode('too_many_jobs',
            procedure
            begin
              Manager.Submit(jkFitChamber, 999,
                procedure(AJob: TJob)
                begin
                end,
                Req);
            end);

          AssertMcpErrorCode('job_not_finished',
            procedure
            var
              Obj: TJSONObject;
            begin
              Obj := Manager.ResultOf(LastQueuedJob.Id);
              Obj.Free;
            end);

          UnkStatus := Manager.Status(UnknownId);
          try
            Assert.AreEqual(UnknownId, UnkStatus.GetValue<string>('job_id'));
            Assert.AreEqual('unknown', UnkStatus.GetValue<string>('state'));
          finally
            UnkStatus.Free;
          end;

          UnkWait := Manager.WaitFor(UnknownId, 5000);
          try
            Assert.AreEqual(UnknownId, UnkWait.GetValue<string>('job_id'));
            Assert.AreEqual('unknown', UnkWait.GetValue<string>('state'));
            Assert.AreEqual(0.0, UnkWait.GetValue<Double>('waited_s'), 1e-9);
          finally
            UnkWait.Free;
          end;

          UnkCancel := Manager.Cancel(UnknownId);
          try
            Assert.AreEqual(UnknownId, UnkCancel.GetValue<string>('job_id'));
            Assert.AreEqual('unknown', UnkCancel.GetValue<string>('state'));
          finally
            UnkCancel.Free;
          end;

          AssertMcpErrorCode('job_unknown',
            procedure
            var
              Obj: TJSONObject;
            begin
              Obj := Manager.ResultOf(UnknownId);
              Obj.Free;
            end);
        finally
          GateRelease.SetEvent;
          Req.Free;
        end;

        FailWait := Manager.WaitFor(LastQueuedJob.Id, 5000);
        try
          Assert.AreEqual('finished', FailWait.GetValue<string>('state'));
        finally
          FailWait.Free;
        end;

        Req := TJSONObject.Create;
        try
          FailJob := Manager.Submit(jkFitChamber, 77,
            procedure(AJob: TJob)
            begin
              raise EMCPError.Create('unsupported_format', 'Unsupported format in body', 'bad_fmt');
            end,
            Req);
          FailId := FailJob.Id;
        finally
          Req.Free;
        end;

        FailWait := Manager.WaitFor(FailId, 5000);
        try
          Assert.AreEqual('failed', FailWait.GetValue<string>('state'));
        finally
          FailWait.Free;
        end;

        AssertMcpErrorCode('job_failed',
          procedure
          var
            Obj: TJSONObject;
          begin
            Obj := Manager.ResultOf(FailId);
            Obj.Free;
          end);

        DiskFail := TJSONObject.ParseJSONValue(
          TFile.ReadAllText(TPath.Combine(FailJob.Dir, 'job.json'))) as TJSONObject;
        try
          Assert.AreEqual('failed', DiskFail.GetValue<string>('state'));
          Assert.AreEqual('unsupported_format',
            DiskFail.GetValue<TJSONObject>('error').GetValue<string>('code'));
        finally
          DiskFail.Free;
        end;
      finally
        Manager.Free;
      end;
    finally
      WorkDir.Free;
    end;
  finally
    GateRelease.Free;
    GateStarted.Free;
    if TDirectory.Exists(TempRoot) then
      TDirectory.Delete(TempRoot, True);
  end;
end;

procedure TMcpJobsTests.TestQueuedAndRunningCancellationAndShutdownJoin;
var
  TempRoot, WorkRoot, Job1Id, Job2Id: string;
  WorkDir: TWorkDir;
  Manager: TJobManager;
  Job1Started, Job3Started: TEvent;
  Job2Ran, Job3SawCancel: Integer;
  Req, Cancel2, Cancel1, Wait1, Disk2: TJSONObject;
  Job1, Job2: TJob;
begin
  TempRoot := TPath.Combine(TPath.GetTempPath, 'PVDCalcMcpJobs3_' + TGUID.NewGuid.ToString);
  WorkRoot := TPath.Combine(TempRoot, 'work');
  TDirectory.CreateDirectory(WorkRoot);
  Job1Started := TEvent.Create(nil, True, False, '');
  Job3Started := TEvent.Create(nil, True, False, '');
  Job2Ran := 0;
  Job3SawCancel := 0;
  try
    WorkDir := TWorkDir.Create(WorkRoot);
    try
      WorkDir.EnsureLayout;
      Manager := TJobManager.Create(WorkDir, nil);
      try
        Req := TJSONObject.Create;
        try
          Job1 := Manager.Submit(jkFitChamber, 101,
            procedure(AJob: TJob)
            begin
              Job1Started.SetEvent;
              while TInterlocked.CompareExchange(AJob.CancelFlagPtr^, 0, 0) = 0 do
                Sleep(10);
            end,
            Req);
          Job1Id := Job1.Id;

          Assert.AreEqual(TWaitResult.wrSignaled, Job1Started.WaitFor(5000));

          Job2 := Manager.Submit(jkOptimizeProcess, 102,
            procedure(AJob: TJob)
            begin
              TInterlocked.Exchange(Job2Ran, 1);
            end,
            Req);
          Job2Id := Job2.Id;
        finally
          Req.Free;
        end;

        Cancel2 := Manager.Cancel(Job2Id);
        try
          Assert.AreEqual('cancelled', Cancel2.GetValue<string>('state'));
        finally
          Cancel2.Free;
        end;

        AssertMcpErrorCode('job_cancelled',
          procedure
          var
            Obj: TJSONObject;
          begin
            Obj := Manager.ResultOf(Job2Id);
            Obj.Free;
          end);

        Disk2 := TJSONObject.ParseJSONValue(
          TFile.ReadAllText(TPath.Combine(Job2.Dir, 'job.json'))) as TJSONObject;
        try
          Assert.AreEqual('cancelled', Disk2.GetValue<string>('state'));
        finally
          Disk2.Free;
        end;

        Cancel1 := Manager.Cancel(Job1Id);
        try
          Assert.IsTrue(
            (Cancel1.GetValue<string>('state') = 'running') or
            (Cancel1.GetValue<string>('state') = 'cancelled'));
        finally
          Cancel1.Free;
        end;

        Wait1 := Manager.WaitFor(Job1Id, 5000);
        try
          Assert.AreEqual('cancelled', Wait1.GetValue<string>('state'));
        finally
          Wait1.Free;
        end;

        AssertMcpErrorCode('job_cancelled',
          procedure
          var
            Obj: TJSONObject;
          begin
            Obj := Manager.ResultOf(Job1Id);
            Obj.Free;
          end);

        Assert.AreEqual(0, TInterlocked.CompareExchange(Job2Ran, 0, 0));

        Req := TJSONObject.Create;
        try
          Manager.Submit(jkFitChamber, 103,
            procedure(AJob: TJob)
            begin
              Job3Started.SetEvent;
              while not AJob.CancelRequested do
                Sleep(10);
              TInterlocked.Exchange(Job3SawCancel, 1);
            end,
            Req);
        finally
          Req.Free;
        end;

        Assert.AreEqual(TWaitResult.wrSignaled, Job3Started.WaitFor(5000));
      finally
        Manager.Free;
      end;

      Assert.AreEqual(1, TInterlocked.CompareExchange(Job3SawCancel, 0, 0));
    finally
      WorkDir.Free;
    end;
  finally
    Job3Started.Free;
    Job1Started.Free;
    if TDirectory.Exists(TempRoot) then
      TDirectory.Delete(TempRoot, True);
  end;
end;

procedure TMcpJobsTests.TestTerminalJobEviction;
const
  TotalJobs = MAX_TERMINAL_JOBS + 10;
var
  TempRoot, WorkRoot: string;
  WorkDir: TWorkDir;
  Manager: TJobManager;
  Req, WaitObj, StatusObj: TJSONObject;
  Ids: TArray<string>;
  I: Integer;
  J: TJob;
begin
  TempRoot := TPath.Combine(TPath.GetTempPath, 'PVDCalcMcpEvict_' + TGUID.NewGuid.ToString);
  WorkRoot := TPath.Combine(TempRoot, 'work');
  TDirectory.CreateDirectory(WorkRoot);
  try
    WorkDir := TWorkDir.Create(WorkRoot);
    try
      WorkDir.EnsureLayout;
      Manager := TJobManager.Create(WorkDir, nil);
      try
        SetLength(Ids, TotalJobs);
        Req := TJSONObject.Create;
        try
          for I := 0 to TotalJobs - 1 do
          begin
            J := Manager.Submit(jkFitChamber, I + 1,
              procedure(AJob: TJob)
              var
                OutObj: TJSONObject;
              begin
                OutObj := TJSONObject.Create;
                OutObj.AddPair('i', TJSONNumber.Create(AJob.Seed));
                AJob.ResultObj := OutObj;
              end,
              Req);
            Ids[I] := J.Id;
            WaitObj := Manager.WaitFor(Ids[I], 5000);
            try
              Assert.AreEqual('finished', WaitObj.GetValue<string>('state'));
            finally
              WaitObj.Free;
            end;
          end;
        finally
          Req.Free;
        end;

        StatusObj := Manager.Status(Ids[0]);
        try
          Assert.AreEqual('unknown', StatusObj.GetValue<string>('state'),
            'Oldest terminal job must be evicted beyond MAX_TERMINAL_JOBS');
        finally
          StatusObj.Free;
        end;

        StatusObj := Manager.Status(Ids[TotalJobs - 1]);
        try
          Assert.AreEqual('finished', StatusObj.GetValue<string>('state'),
            'Newest terminal job must remain retained');
        finally
          StatusObj.Free;
        end;
      finally
        Manager.Free;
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
  TDUnitX.RegisterTestFixture(TMcpJobsTests);

end.
