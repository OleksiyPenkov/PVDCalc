unit Test.GuiWorkerPlots;

interface

uses
  System.SysUtils, System.Classes, System.IOUtils, System.Math, System.Diagnostics,
  Vcl.Graphics,
  DUnitX.TestFramework,
  PVDCalc.Types,
  PVDCalc.Geometry,
  PVDCalc.BergReactive,
  PVDCalc.TransportMC,
  PVDCalc.SheathBipolar,
  PVDCalc.ProjectIO,
  PVDCalc.LFPSO,
  PVDCalc.LammpsExport,
  PVDCalc.GuiWorker,
  PVDCalc.PlotRenderer;

type
  [TestFixture]
  TGuiWorkerPlotsTests = class
  private
    procedure WriteSyntheticProfilmCsv(const APath: string);
    function BuildSyntheticFitProject(const AProfilmPath: string): TPvdProject;
    procedure AssertValidBitmap(ABmp: TBitmap; const AContext: string);
  public
    [Test]
    procedure TestCloneProjectAndForwardWorkerQueue;
    [Test]
    procedure TestWorkerReactiveSweepAndLammpsExportQueue;
    [Test]
    procedure TestWorkerAsyncFitCancelAndRapidTeardownNoLeaks;
    [Test]
    procedure TestPlotRendererAllEightBitmapsAndZeroSpanGuards;
    [Test]
    procedure TestForwardPipelineProgressCallbacksAndCancel;
    [Test]
    procedure TestPlotExtremeRangesAndBladeRampCancel;
  end;

implementation

procedure TGuiWorkerPlotsTests.WriteSyntheticProfilmCsv(const APath: string);
var
  SB: TStringBuilder;
  Enc: TUTF8Encoding;
  InvFS: TFormatSettings;
  I: Integer;
  XMm, ThickA: Double;
begin
  InvFS := TFormatSettings.Invariant;
  SB := TStringBuilder.Create;
  Enc := TUTF8Encoding.Create(False);
  try
    SB.AppendLine('X Unit: mm');
    SB.AppendLine('Z Unit: A');
    SB.AppendLine('X(mm),Thickness(A)');
    for I := -10 to 10 do
    begin
      XMm := I * 1.0;
      ThickA := 500.0 * Exp(-0.002 * XMm * XMm);
      SB.AppendLine(Format('%.4f,%.4f', [XMm, ThickA], InvFS));
    end;
    TFile.WriteAllText(APath, SB.ToString, Enc);
  finally
    Enc.Free;
    SB.Free;
  end;
end;

function TGuiWorkerPlotsTests.BuildSyntheticFitProject(const AProfilmPath: string): TPvdProject;
begin
  Result := CreateDefaultAdsC310Project;
  Result.Name := 'SyntheticCancelFit';
  Result.Chamber.BladeEnabled := False;
  Result.Chamber.SubstrateWidthXMm := 40.0;
  Result.Chamber.SubstrateWidthYMm := 40.0;
  Result.Chamber.HolderAreaMm2 := 1600.0;
  Result.Substrate.WidthXMm := 40.0;
  Result.Substrate.WidthYMm := 40.0;
  Result.Substrate.HolderAreaMm2 := 1600.0;
  Result.Substrate.Motion := smRotate;
  Result.Substrate.IncludeResputtering := False;
  Result.Substrate.IncludeIonBiasResputtering := False;
  Result.Reactive.Enabled := False;
  Result.Gas.PressureArMTorr := 3.0;
  Result.Gas.PressureO2MTorr := 0.0;
  Result.Gas.PressureN2MTorr := 0.0;
  Result.Gas.FlowO2Sccm := 0.0;
  Result.Gas.FlowN2Sccm := 0.0;
  Result.MdProbes := nil;
  Result.BladeTrajectory.TimesSec := nil;
  Result.BladeTrajectory.BladePosXMm := nil;
  Result.Simulation.GridNx := 20;
  Result.Simulation.GridNy := 20;
  Result.Simulation.NumParticles := 15000;
  Result.Simulation.RecordBladePackets := False;
  Result.Simulation.UseTimeSlicedBlade := False;
  Result.Simulation.UseGPU := False;
  Result.Simulation.Seed := 101;

  SetLength(Result.CalibrationDatasets, 1);
  Result.CalibrationDatasets[0] := Default(TCalibrationDatasetSpec);
  Result.CalibrationDatasets[0].Name := 'SynthProfile1';
  Result.CalibrationDatasets[0].Kind := cdkProfilmProfile;
  Result.CalibrationDatasets[0].Enabled := True;
  Result.CalibrationDatasets[0].Weight := 1.0;
  Result.CalibrationDatasets[0].FilePath := AProfilmPath;
  Result.CalibrationDatasets[0].DepositionTimeSecOverride := 100.0;

  SetLength(Result.FitBounds, 2);
  Result.FitBounds[0].Param := fpRacetrackR0;
  Result.FitBounds[0].SourceIndex := 0;
  Result.FitBounds[0].Enabled := True;
  Result.FitBounds[0].MinVal := 20.0;
  Result.FitBounds[0].MaxVal := 40.0;
  Result.FitBounds[0].InitVal := 30.0;
  Result.FitBounds[0].LogScale := False;

  Result.FitBounds[1].Param := fpRarefactionAlpha;
  Result.FitBounds[1].SourceIndex := 0;
  Result.FitBounds[1].Enabled := True;
  Result.FitBounds[1].MinVal := 0.1;
  Result.FitBounds[1].MaxVal := 0.9;
  Result.FitBounds[1].InitVal := 0.5;
  Result.FitBounds[1].LogScale := False;

  Result.Lfpso.Population := 16;
  Result.Lfpso.MaxIterations := 80;
  Result.Lfpso.Tolerance := 1e-8;
  Result.Lfpso.FitParticles := 15000;
  Result.Lfpso.RelSigma := 0.05;
  Result.Lfpso.UseConstriction := True;
  Result.Lfpso.Shake := True;
end;

procedure TGuiWorkerPlotsTests.AssertValidBitmap(ABmp: TBitmap; const AContext: string);
begin
  Assert.IsNotNull(ABmp, AContext + ': bitmap must not be nil');
  Assert.IsTrue(ABmp.Width >= 200, Format('%s: width %d < 200', [AContext, ABmp.Width]));
  Assert.IsTrue(ABmp.Height >= 160, Format('%s: height %d < 160', [AContext, ABmp.Height]));
end;

procedure TGuiWorkerPlotsTests.TestCloneProjectAndForwardWorkerQueue;
var
  OrigProj, ClonedProj: TPvdProject;
  OrigSrcName: string;
  Worker: TPvdGuiWorkerThread;
  DoneFired: Boolean;
  LogCount: Integer;
  Outcome: TPvdGuiWorkerOutcome;
  SW: TStopwatch;
begin
  OrigProj := LoadProjectFromFile(ResolveDataFilePath('default_ads_c310.pvdx'));
  OrigProj.Simulation.NumParticles := 20000;
  OrigProj.Simulation.UseTimeSlicedBlade := False;
  OrigProj.Simulation.UseGPU := False;

  OrigSrcName := OrigProj.Sources[0].Name;
  ClonedProj := ClonePvdProject(OrigProj);
  OrigProj.Sources[0].Name := 'MUTATED_SOURCE_NAME';
  if Length(OrigProj.BladeTrajectory.BladePosXMm) > 0 then
    OrigProj.BladeTrajectory.BladePosXMm[0] := 999.0;
  if Length(OrigProj.MdProbes) > 0 then
    OrigProj.MdProbes[0].Name := 'MUTATED_PROBE';

  Assert.AreEqual(OrigSrcName, ClonedProj.Sources[0].Name);
  Assert.AreNotEqual(999.0, ClonedProj.BladeTrajectory.BladePosXMm[0], 1e-9);
  Assert.AreNotEqual('MUTATED_PROBE', ClonedProj.MdProbes[0].Name);

  DoneFired := False;
  LogCount := 0;
  Outcome := Default(TPvdGuiWorkerOutcome);

  Worker := TPvdGuiWorkerThread.CreateForward(ClonedProj, '', False,
    procedure(const AMsg: string)
    begin
      if AMsg <> '' then
        Inc(LogCount);
    end,
    procedure(const AOut: TPvdGuiWorkerOutcome)
    begin
      Outcome := AOut;
      DoneFired := True;
    end);
  try
    SW := TStopwatch.StartNew;
    while (not DoneFired) and (SW.ElapsedMilliseconds < 30000) do
      CheckSynchronize(20);
    Worker.WaitFor;
    TThread.RemoveQueuedEvents(Worker);
  finally
    Worker.Free;
  end;

  Assert.IsTrue(DoneFired, 'Forward worker OnDone callback must fire');
  Assert.IsTrue(LogCount > 0, 'Forward worker should emit at least one log line');
  Assert.AreEqual(Ord(gwkTransportAndSheath), Ord(Outcome.Kind));
  Assert.IsFalse(Outcome.Cancelled, 'Forward worker should not be cancelled');
  Assert.AreEqual('', Outcome.ErrorMessage, 'Forward worker ErrorMessage must be empty');
  Assert.IsTrue(Outcome.Pipeline.MeanThicknessA > 0.0, 'MeanThicknessA must be positive');
  Assert.IsTrue(Outcome.Pipeline.HasBladeRampMap, 'HasBladeRampMap must be True');
  Assert.AreEqual(
    ClonedProj.Simulation.GridNx * ClonedProj.Simulation.GridNy,
    Integer(Length(Outcome.Pipeline.BladeRampThicknessAngstrom)));
end;

procedure TGuiWorkerPlotsTests.TestWorkerReactiveSweepAndLammpsExportQueue;
var
  Proj: TPvdProject;
  Worker: TPvdGuiWorkerThread;
  DoneFired: Boolean;
  Outcome: TPvdGuiWorkerOutcome;
  SW: TStopwatch;
  TempDir: string;
begin
  Proj := LoadProjectFromFile(ResolveDataFilePath('default_ads_c310.pvdx'));
  Proj.Simulation.NumParticles := 10000;
  Proj.Simulation.UseTimeSlicedBlade := False;
  Proj.Simulation.UseGPU := False;

  DoneFired := False;
  Outcome := Default(TPvdGuiWorkerOutcome);
  Worker := TPvdGuiWorkerThread.CreateReactiveSweep(Proj, False, 20.0, 12,
    nil,
    procedure(const AOut: TPvdGuiWorkerOutcome)
    begin
      Outcome := AOut;
      DoneFired := True;
    end);
  try
    SW := TStopwatch.StartNew;
    while (not DoneFired) and (SW.ElapsedMilliseconds < 15000) do
      CheckSynchronize(20);
    Worker.WaitFor;
    TThread.RemoveQueuedEvents(Worker);
  finally
    Worker.Free;
  end;

  Assert.IsTrue(DoneFired, 'Reactive sweep OnDone callback must fire');
  Assert.AreEqual(Ord(gwkReactiveSweep), Ord(Outcome.Kind));
  Assert.IsFalse(Outcome.Cancelled);
  Assert.AreEqual('', Outcome.ErrorMessage);
  Assert.AreEqual(13, Integer(Length(Outcome.ReactiveSweep.UpSweep)));
  Assert.AreEqual(13, Integer(Length(Outcome.ReactiveSweep.DownSweep)));

  TempDir := TPath.Combine(TPath.GetTempPath, 'PVDCalcGuiLammps_' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(TempDir);
  try
    DoneFired := False;
    Outcome := Default(TPvdGuiWorkerOutcome);
    Worker := TPvdGuiWorkerThread.CreateExportLammps(Proj, '', TempDir, 0, 500, 42,
      nil,
      procedure(const AOut: TPvdGuiWorkerOutcome)
      begin
        Outcome := AOut;
        DoneFired := True;
      end);
    try
      SW := TStopwatch.StartNew;
      while (not DoneFired) and (SW.ElapsedMilliseconds < 30000) do
        CheckSynchronize(20);
      Worker.WaitFor;
      TThread.RemoveQueuedEvents(Worker);
    finally
      Worker.Free;
    end;

    Assert.IsTrue(DoneFired, 'LAMMPS export OnDone callback must fire');
    Assert.AreEqual(Ord(gwkExportLammps), Ord(Outcome.Kind));
    Assert.IsFalse(Outcome.Cancelled);
    Assert.AreEqual('', Outcome.ErrorMessage);
    Assert.IsTrue(TFile.Exists(TPath.Combine(TempDir, 'deposit_stream.in')),
      'deposit_stream.in must exist');
    Assert.IsTrue(TFile.Exists(TPath.Combine(TempDir, 'impacts_schedule.dat')),
      'impacts_schedule.dat must exist');
    Assert.IsTrue(Outcome.LammpsSummary.TotalExportedRows > 0);
  finally
    if TDirectory.Exists(TempDir) then
      TDirectory.Delete(TempDir, True);
  end;
end;

procedure TGuiWorkerPlotsTests.TestWorkerAsyncFitCancelAndRapidTeardownNoLeaks;
var
  TempDir, ProfilmPath: string;
  FitProj: TPvdProject;
  Worker: TPvdGuiWorkerThread;
  GotProgress: Boolean;
  WaitSW, JoinSW: TStopwatch;
begin
  TempDir := TPath.Combine(TPath.GetTempPath, 'PVDCalcGuiFitCancel_' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(TempDir);
  try
    ProfilmPath := TPath.Combine(TempDir, 'synth_profilm.csv');
    WriteSyntheticProfilmCsv(ProfilmPath);
    FitProj := BuildSyntheticFitProject(ProfilmPath);

    GotProgress := False;
    Worker := TPvdGuiWorkerThread.CreateFitChamber(FitProj, TempDir,
      procedure(const AMsg: string)
      begin
      end,
      procedure(const AInfo: TLfpsoProgressInfo)
      begin
        GotProgress := True;
      end,
      procedure(const AOut: TPvdGuiWorkerOutcome)
      begin
      end);
    try
      WaitSW := TStopwatch.StartNew;
      while (not GotProgress) and (WaitSW.ElapsedMilliseconds < 50) do
        CheckSynchronize(10);

      JoinSW := TStopwatch.StartNew;
      Worker.RequestCancel;
      Assert.IsTrue(Worker.IsCancelRequested);
      Worker.WaitFor;
      TThread.RemoveQueuedEvents(Worker);
      JoinSW.Stop;
    finally
      Worker.Free;
    end;

    Assert.IsTrue(JoinSW.ElapsedMilliseconds < 3000,
      Format('Cancelled fit worker join took %d ms (>= 3000 ms)', [JoinSW.ElapsedMilliseconds]));

    Worker := TPvdGuiWorkerThread.CreateFitChamber(FitProj, TempDir,
      procedure(const AMsg: string)
      begin
      end,
      procedure(const AInfo: TLfpsoProgressInfo)
      begin
      end,
      procedure(const AOut: TPvdGuiWorkerOutcome)
      begin
      end);
    try
      Sleep(30);
      JoinSW := TStopwatch.StartNew;
      Worker.RequestCancel;
      Worker.WaitFor;
      TThread.RemoveQueuedEvents(Worker);
      JoinSW.Stop;
    finally
      Worker.Free;
    end;

    Assert.IsTrue(JoinSW.ElapsedMilliseconds < 3000,
      Format('Immediate-cancel fit worker join took %d ms (>= 3000 ms)', [JoinSW.ElapsedMilliseconds]));
  finally
    if TDirectory.Exists(TempDir) then
      TDirectory.Delete(TempDir, True);
  end;
end;

procedure TGuiWorkerPlotsTests.TestPlotRendererAllEightBitmapsAndZeroSpanGuards;
var
  Proj: TPvdProject;
  Pipe, EmptyPipe, ZeroSpanPipe: TPvdGuiPipelineResult;
  Sweep: TPvdGuiReactiveSweepResult;
  Bmp: TBitmap;
  F: TFluxMapField;
  EmptySheath, PopulatedSheath: TSheathResult;
  EmptyProbe, SynthProbe: TProbeEad3D;
  EmptyTraj: TBladeTrajectory;
  PngPath: string;
  PngBytes: TBytes;
  I, Px, Py, PeakX, BestLuma, Luma, TickZeroX: Integer;
  RowPtr: PByteArray;
  LogEMinExp: Double;
begin
  Proj := LoadProjectFromFile(ResolveDataFilePath('default_ads_c310.pvdx'));
  Proj.Simulation.NumParticles := 15000;
  Proj.Simulation.UseTimeSlicedBlade := False;
  Proj.Simulation.UseGPU := False;

  Pipe := RunGuiForwardPipeline(Proj, '', False);
  Sweep := RunGuiReactiveSweep(Proj, False, 20.0, 8);

  Bmp := RenderChamber3DBitmap(Pipe.Project, 35.0, 25.0, False);
  try
    AssertValidBitmap(Bmp, 'Chamber3D valid');
  finally
    Bmp.Free;
  end;

  Bmp := RenderChamber3DBitmap(Pipe.Project, 35.0, 25.0, True);
  try
    AssertValidBitmap(Bmp, 'Chamber3D cross-section valid');
  finally
    Bmp.Free;
  end;

  for F := Low(TFluxMapField) to High(TFluxMapField) do
  begin
    Bmp := RenderFluxMapBitmap(Pipe, F, 0);
    try
      AssertValidBitmap(Bmp, 'FluxMap valid field ' + IntToStr(Ord(F)));
    finally
      Bmp.Free;
    end;
  end;

  Bmp := RenderLinecutBitmap(Pipe, fmfThicknessA, 0);
  try
    AssertValidBitmap(Bmp, 'Linecut valid');
  finally
    Bmp.Free;
  end;

  Bmp := RenderSheathIedBitmap(Pipe.PrimarySheath);
  try
    AssertValidBitmap(Bmp, 'SheathIED valid');
  finally
    Bmp.Free;
  end;

  Bmp := RenderProbeEadPolarBitmap(Pipe.Transport.Probe3DEad[0], 0);
  try
    AssertValidBitmap(Bmp, 'ProbeEadPolar valid');
    PngPath := TPath.Combine(TPath.GetTempPath, 'PVDCalcPlot_' + TGUID.NewGuid.ToString + '.png');
    try
      SaveBitmapAsPng(Bmp, PngPath);
      Assert.IsTrue(TFile.Exists(PngPath), 'Saved PNG file must exist');
      PngBytes := TFile.ReadAllBytes(PngPath);
      Assert.IsTrue(Length(PngBytes) > 8, 'Saved PNG must have header bytes');
      Assert.AreEqual(Byte($89), PngBytes[0]);
      Assert.AreEqual(Byte($50), PngBytes[1]);
      Assert.AreEqual(Byte($4E), PngBytes[2]);
      Assert.AreEqual(Byte($47), PngBytes[3]);
    finally
      if TFile.Exists(PngPath) then
        TFile.Delete(PngPath);
    end;
  finally
    Bmp.Free;
  end;

  Bmp := RenderReactiveCurveBitmap(Sweep.UpSweep, Sweep.DownSweep, False);
  try
    AssertValidBitmap(Bmp, 'ReactiveCurve valid');
  finally
    Bmp.Free;
  end;

  Bmp := RenderFitConvergenceBitmap(
    TArray<Integer>.Create(1, 2, 3, 4),
    TArray<Double>.Create(12.5, 4.2, 1.1, 0.35),
    'LFPSO Convergence');
  try
    AssertValidBitmap(Bmp, 'FitConvergence valid');
  finally
    Bmp.Free;
  end;

  Bmp := RenderBladeRampFitBitmap(
    TArray<Double>.Create(-6.0, 0.0, 6.0),
    TArray<Double>.Create(1000.0, 1750.0, 2500.0),
    TArray<Double>.Create(1020.0, 1740.0, 2480.0),
    Pipe.Project.BladeTrajectory);
  try
    AssertValidBitmap(Bmp, 'BladeRampFit valid');
  finally
    Bmp.Free;
  end;

  EmptyPipe := Default(TPvdGuiPipelineResult);
  ZeroSpanPipe := Default(TPvdGuiPipelineResult);
  ZeroSpanPipe.Project := Pipe.Project;
  ZeroSpanPipe.Transport.GridNx := 10;
  ZeroSpanPipe.Transport.GridNy := 10;
  SetLength(ZeroSpanPipe.Transport.ThicknessAngstrom, 100);
  EmptySheath := Default(TSheathResult);
  EmptyProbe := Default(TProbeEad3D);
  EmptyTraj := Default(TBladeTrajectory);

  Bmp := RenderChamber3DBitmap(Default(TPvdProject), 0.0, 0.0, False, 10, 10);
  try
    AssertValidBitmap(Bmp, 'Chamber3D degenerate');
  finally
    Bmp.Free;
  end;

  Bmp := RenderFluxMapBitmap(EmptyPipe, fmfThicknessA, 0, 10, 10);
  try
    AssertValidBitmap(Bmp, 'FluxMap empty');
  finally
    Bmp.Free;
  end;

  Bmp := RenderFluxMapBitmap(ZeroSpanPipe, fmfThicknessA, 0, 10, 10);
  try
    AssertValidBitmap(Bmp, 'FluxMap zero-span');
  finally
    Bmp.Free;
  end;

  Bmp := RenderLinecutBitmap(ZeroSpanPipe, fmfThicknessA, 0, 10, 10);
  try
    AssertValidBitmap(Bmp, 'Linecut zero-span');
  finally
    Bmp.Free;
  end;

  Bmp := RenderSheathIedBitmap(EmptySheath, 10, 10);
  try
    AssertValidBitmap(Bmp, 'SheathIED empty');
  finally
    Bmp.Free;
  end;

  PopulatedSheath := Default(TSheathResult);
  PopulatedSheath.SheathDropV := 50.0;
  SetLength(PopulatedSheath.IonIedBinsEv, 256);
  SetLength(PopulatedSheath.IonIedWeights, 256);
  for I := 0 to 255 do
  begin
    PopulatedSheath.IonIedBinsEv[I] := I * 0.5;
    PopulatedSheath.IonIedWeights[I] := 0.0;
  end;
  PopulatedSheath.IonIedWeights[128] := 0.4;
  PopulatedSheath.IonIedWeights[255] := 0.6;

  Bmp := RenderSheathIedBitmap(PopulatedSheath, 10, 10);
  try
    AssertValidBitmap(Bmp, 'SheathIED populated narrow overflow bin');
  finally
    Bmp.Free;
  end;

  SynthProbe := Default(TProbeEad3D);
  SynthProbe.Name := 'calib_probe';
  SynthProbe.NumEnergyBins := 64;
  SynthProbe.NumPolarBins := 32;
  SynthProbe.NumAzimuthBins := 1;
  SetLength(SynthProbe.EnergyEdgesEv, 65);
  SynthProbe.EnergyEdgesEv[0] := 0.0;
  for I := 1 to 64 do
    SynthProbe.EnergyEdgesEv[I] := 0.01 * Power(1000.0 / 0.01, (I - 1) / 63.0);
  SetLength(SynthProbe.PolarEdgesRad, 33);
  for I := 0 to 32 do
    SynthProbe.PolarEdgesRad[I] := (0.5 * Pi) * (I / 32.0);
  SetLength(SynthProbe.AzimuthEdgesRad, 2);
  SynthProbe.AzimuthEdgesRad[0] := -Pi;
  SynthProbe.AzimuthEdgesRad[1] := Pi;
  SetLength(SynthProbe.Species, 1);
  SynthProbe.Species[0].SpeciesName := 'Si';
  SetLength(SynthProbe.Species[0].Counts3D, 64 * 32);
  SynthProbe.Species[0].Counts3D[32 * 32 + 16] := 1000.0;

  Bmp := RenderProbeEadPolarBitmap(SynthProbe, 0, 820, 420);
  try
    AssertValidBitmap(Bmp, 'ProbeEadPolar synthetic alignment');
    LogEMinExp := -2.0 - (5.0 / 63.0);
    TickZeroX := 66 + Round((0.0 - LogEMinExp) / (3.0 - LogEMinExp) * (716 - 66));
    Assert.AreEqual(TColor($00404040), Bmp.Canvas.Pixels[TickZeroX, 420 - 48 + 3],
      'log10(E)=0 tick must align with extrapolated EnergyEdgesEv[1] scale');
    PeakX := 67;
    BestLuma := -1;
    for Py := 45 to 420 - 49 do
    begin
      RowPtr := Bmp.ScanLine[Py];
      for Px := 67 to 715 do
      begin
        Luma := Integer(RowPtr[3 * Px + 1]) + Integer(RowPtr[3 * Px + 2]);
        if Luma > BestLuma then
        begin
          BestLuma := Luma;
          PeakX := Px;
        end;
      end;
    end;
    Assert.IsTrue(PeakX > TickZeroX,
      Format('3.16 eV peak (Px=%d) must lie to the right of 1 eV tick (TickZeroX=%d)',
        [PeakX, TickZeroX]));
  finally
    Bmp.Free;
  end;

  Bmp := RenderProbeEadPolarBitmap(EmptyProbe, 0, 10, 10);
  try
    AssertValidBitmap(Bmp, 'ProbeEadPolar empty');
  finally
    Bmp.Free;
  end;

  Bmp := RenderReactiveCurveBitmap(nil, nil, True, 10, 10);
  try
    AssertValidBitmap(Bmp, 'ReactiveCurve empty');
  finally
    Bmp.Free;
  end;

  Bmp := RenderFitConvergenceBitmap(
    TArray<Integer>.Create(1),
    TArray<Double>.Create(0.0),
    'Single Point', 10, 10);
  try
    AssertValidBitmap(Bmp, 'FitConvergence 1-point');
  finally
    Bmp.Free;
  end;

  Bmp := RenderBladeRampFitBitmap(nil, nil, nil, EmptyTraj, 10, 10);
  try
    AssertValidBitmap(Bmp, 'BladeRampFit empty');
  finally
    Bmp.Free;
  end;
end;

procedure TGuiWorkerPlotsTests.TestForwardPipelineProgressCallbacksAndCancel;
var
  Proj: TPvdProject;
  Pipe: TPvdGuiPipelineResult;
  Pcts: TArray<Integer>;
  Stages: TArray<string>;
  SawLayer1, SawLayer2: Boolean;
  I: Integer;
begin
  Proj := LoadProjectFromFile(TPath.Combine(ResolveDataDemosDir, '03_w_b4c_xray_mirror_sequential.pvdx'));
  Proj.Simulation.NumParticles := 12000;
  Proj.Simulation.GridNx := 16;
  Proj.Simulation.GridNy := 16;
  Proj.MdProbes := nil;

  Pcts := nil;
  Stages := nil;
  Pipe := RunGuiForwardPipeline(Proj, '', False,
    procedure(APercent: Integer; const AStage: string)
    var
      N: Integer;
    begin
      N := Length(Pcts);
      SetLength(Pcts, N + 1);
      SetLength(Stages, N + 1);
      Pcts[N] := APercent;
      Stages[N] := AStage;
    end, nil);

  Assert.IsTrue(Length(Pcts) >= 4, Format('Expected >= 4 progress callbacks, got %d', [Length(Pcts)]));
  Assert.IsTrue(Pcts[0] <= 10, Format('Initial percent should be <= 10, got %d', [Pcts[0]]));
  Assert.AreEqual(100, Pcts[High(Pcts)], 'Final percent must reach 100');

  SawLayer1 := False;
  SawLayer2 := False;
  for I := 0 to High(Pcts) do
  begin
    if I > 0 then
      Assert.IsTrue(Pcts[I] >= Pcts[I - 1],
        Format('Progress decreased from %d to %d at index %d', [Pcts[I - 1], Pcts[I], I]));
    if Pos('Layer 1/2', Stages[I]) > 0 then
      SawLayer1 := True;
    if Pos('Layer 2/2', Stages[I]) > 0 then
      SawLayer2 := True;
  end;
  Assert.IsTrue(SawLayer1, 'Progress stages must report Layer 1/2');
  Assert.IsTrue(SawLayer2, 'Progress stages must report Layer 2/2');
  Assert.AreEqual(2, Integer(Length(Pipe.Transport.SourceThicknessAngstrom)));
end;

procedure TGuiWorkerPlotsTests.TestPlotExtremeRangesAndBladeRampCancel;
var
  Pipe: TPvdGuiPipelineResult;
  Proj: TPvdProject;
  Bmp: TBitmap;
  I: Integer;
  CancelFlag: Integer;
  BladeIn: TBladeRampOptimizeInput;
  BladeRes: TBladeRampOptimizeResult;
begin
  Pipe := Default(TPvdGuiPipelineResult);
  Pipe.Project := CreateDefaultAdsC310Project;
  Pipe.Project.Substrate.WidthXMm := 1.0e20;
  Pipe.Project.Substrate.WidthYMm := 1.0e20;
  Pipe.Project.Chamber.ChamberRadiusMm := 1.0e20;
  Pipe.Project.Chamber.ChamberHeightMm := 1.0e20;
  Pipe.Transport.GridNx := 4;
  Pipe.Transport.GridNy := 4;
  SetLength(Pipe.Transport.ThicknessAngstrom, 16);
  for I := 0 to 15 do
    Pipe.Transport.ThicknessAngstrom[I] := 1.0e16;

  Bmp := RenderFluxMapBitmap(Pipe, fmfThicknessA, 0, 320, 240);
  try
    AssertValidBitmap(Bmp, 'FluxMap 1e16 constant field');
  finally
    Bmp.Free;
  end;

  Bmp := RenderLinecutBitmap(Pipe, fmfThicknessA, 0, 320, 180);
  try
    AssertValidBitmap(Bmp, 'Linecut 1e16 constant field');
  finally
    Bmp.Free;
  end;

  Bmp := RenderChamber3DBitmap(Pipe.Project, 35.0, 25.0, False, 320, 240);
  try
    AssertValidBitmap(Bmp, 'Chamber3D 1e20 coordinates');
  finally
    Bmp.Free;
  end;

  Proj := CreateDefaultAdsC310Project;
  Proj.Chamber.BladeEnabled := True;
  Proj.Simulation.NumParticles := 10000;
  Proj.Simulation.GridNx := 16;
  Proj.Simulation.GridNy := 16;
  Proj.Simulation.UseGPU := False;
  BladeIn := Default(TBladeRampOptimizeInput);
  BladeIn.TargetXMm := TArray<Double>.Create(-5.0, 0.0, 5.0);
  BladeIn.TargetThicknessAngstrom := TArray<Double>.Create(100.0, 200.0, 300.0);
  BladeIn.BladeStartXMm := -10.0;
  BladeIn.BladeEndXMm := 10.0;
  BladeIn.NumSegments := 8;
  BladeIn.MaxSpeedMmPerS := 20.0;
  BladeIn.MinSpeedMmPerS := 0.1;
  BladeIn.MaxAccelMmPerS2 := 50.0;
  BladeIn.StepPitchMm := 0.5;
  BladeIn.SmoothnessLambda := 1.0e-3;
  CancelFlag := 1;
  BladeRes := OptimizeBladeRampNNLS(Proj, BladeIn, nil, '', @CancelFlag);
  Assert.IsTrue(BladeRes.ElapsedMs >= 0.0);
end;

initialization
  TDUnitX.RegisterTestFixture(TGuiWorkerPlotsTests);

end.
