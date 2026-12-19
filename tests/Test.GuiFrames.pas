unit Test.GuiFrames;

interface

uses
  Winapi.Windows,
  System.SysUtils, System.Classes, System.IOUtils, System.StrUtils, System.Math,
  Vcl.Graphics, Vcl.Forms,
  DUnitX.TestFramework,
  PVDCalc.Types,
  PVDCalc.Geometry,
  PVDCalc.BergReactive,
  PVDCalc.TransportMC,
  PVDCalc.SheathBipolar,
  PVDCalc.ProjectIO,
  PVDCalc.LFPSO,
  PVDCalc.GuiWorker,
  PVDCalc.PlotRenderer,
  frame_Chamber3D,
  frame_FluxMap,
  frame_SheathView,
  frame_FitView;

type
  [TestFixture]
  TGuiFramesTests = class
  private
    procedure AssertPngFileValid(const APath, AContext: string);
    procedure AssertValidBitmap(ABmp: TBitmap; const AContext: string);
    procedure AssertDockingToFormRecreatesChildHandle(AFrame: TFrame; const AContext: string);
  public
    [Test]
    procedure TestChamber3DFrameBindsAndExportsPng;
    [Test]
    procedure TestFluxMapFrameSwitchesFieldsAndExportsCsvPng;
    [Test]
    procedure TestSheathViewDisplaysInsulatingAndPositiveBiasDiagnostics;
    [Test]
    procedure TestFitViewRoundTripsBoundsProgressAndApplyCallbacks;
  end;

implementation

procedure TGuiFramesTests.AssertValidBitmap(ABmp: TBitmap; const AContext: string);
begin
  Assert.IsNotNull(ABmp, AContext + ': bitmap must not be nil');
  Assert.IsTrue(ABmp.Width >= 200, Format('%s: width %d < 200', [AContext, ABmp.Width]));
  Assert.IsTrue(ABmp.Height >= 160, Format('%s: height %d < 160', [AContext, ABmp.Height]));
end;

procedure TGuiFramesTests.AssertPngFileValid(const APath, AContext: string);
var
  Bytes: TBytes;
begin
  Assert.IsTrue(TFile.Exists(APath), AContext + ': PNG file must exist');
  Bytes := TFile.ReadAllBytes(APath);
  Assert.IsTrue(Length(Bytes) > 8, AContext + ': PNG file must have header bytes');
  Assert.AreEqual(Byte($89), Bytes[0], AContext + ': PNG byte 0');
  Assert.AreEqual(Byte($50), Bytes[1], AContext + ': PNG byte 1');
  Assert.AreEqual(Byte($4E), Bytes[2], AContext + ': PNG byte 2');
  Assert.AreEqual(Byte($47), Bytes[3], AContext + ': PNG byte 3');
end;

procedure TGuiFramesTests.AssertDockingToFormRecreatesChildHandle(AFrame: TFrame;
  const AContext: string);
var
  HostForm: TForm;
  DockedHandle: HWND;
  Style: NativeInt;
begin
  AFrame.HandleNeeded;
  HostForm := TForm.CreateNew(nil);
  try
    HostForm.HandleNeeded;
    AFrame.Parent := HostForm;
    try
      AFrame.HandleNeeded;
      DockedHandle := AFrame.Handle;
      Assert.IsTrue(DockedHandle <> 0, AContext + ': docked handle must be allocated');
      Assert.AreEqual(NativeUInt(HostForm.Handle), NativeUInt(Winapi.Windows.GetParent(DockedHandle)),
        AContext + ': docked frame must be parented to HostForm, not HWND_MESSAGE');
      Style := Winapi.Windows.GetWindowLongPtr(DockedHandle, GWL_STYLE);
      Assert.IsTrue((Style and WS_CHILD) <> 0, AContext + ': docked frame must have WS_CHILD style');
      Assert.IsTrue((Style and WS_POPUP) = 0, AContext + ': docked frame must not retain WS_POPUP style');
    finally
      AFrame.Parent := nil;
    end;
  finally
    HostForm.Free;
  end;
end;

procedure TGuiFramesTests.TestChamber3DFrameBindsAndExportsPng;
var
  Frame: TframeChamber3D;
  Proj: TPvdProject;
  SB: TStringBuilder;
  R, C: Integer;
  SummaryText, PngPath: string;
begin
  Proj := CreateDefaultAdsC310Project;
  PngPath := TPath.Combine(TPath.GetTempPath, 'PVDCalcFrame3D_' + TGUID.NewGuid.ToString + '.png');
  Frame := TframeChamber3D.Create(nil);
  try
    Frame.BindProject(Proj);

    Frame.SetViewAngles(35.0, 25.0, False);
    AssertValidBitmap(Frame.PreviewBitmap, 'Chamber3D 3D view');

    Frame.SetViewAngles(0.0, 0.0, True);
    AssertValidBitmap(Frame.PreviewBitmap, 'Chamber3D cross-section view');

    SB := TStringBuilder.Create;
    try
      for R := 0 to Frame.grdGeomSummary.RowCount - 1 do
      begin
        for C := 0 to Frame.grdGeomSummary.ColCount - 1 do
          SB.Append(Frame.grdGeomSummary.Cells[C, R]).Append(' ');
        SB.AppendLine;
      end;
      SummaryText := SB.ToString;
    finally
      SB.Free;
    end;

    Assert.IsTrue(ContainsText(SummaryText, 'DC_B_Si_4in'),
      'grdGeomSummary must list source DC_B_Si_4in: ' + SummaryText);
    Assert.IsTrue(ContainsText(SummaryText, '20 '#$00D7' 36 mm'),
      'grdGeomSummary must list substrate 20 x 36 mm: ' + SummaryText);
    Assert.IsTrue(ContainsText(SummaryText, '0.3 mm'),
      'grdGeomSummary must list blade gap 0.3 mm: ' + SummaryText);

    Frame.ExportCurrentPng(PngPath);
    AssertPngFileValid(PngPath, 'Chamber3D PNG');
    AssertDockingToFormRecreatesChildHandle(Frame, 'TframeChamber3D');
  finally
    Frame.Free;
    if TFile.Exists(PngPath) then
      TFile.Delete(PngPath);
  end;
end;

procedure TGuiFramesTests.TestFluxMapFrameSwitchesFieldsAndExportsCsvPng;
const
  TEST_FIELDS: array[0..4] of TFluxMapField = (
    fmfThicknessA, fmfBladeRampA, fmfDepEnergyEv, fmfPeeningPStar, fmfSpeciesFlux
  );
var
  Proj: TPvdProject;
  Pipe, NoBladePipe: TPvdGuiPipelineResult;
  Frame: TframeFluxMap;
  I, R, C: Integer;
  FoundThicknessA, FoundSpecies: Boolean;
  MetricText, ValText, CsvPath, MissingFieldCsvPath, PngPath: string;
  Lines, Tokens: TArray<string>;
  ParsedVal: Double;
begin
  Proj := CreateDefaultAdsC310Project;
  Proj.Simulation.NumParticles := 15000;
  Proj.Simulation.UseTimeSlicedBlade := False;
  Proj.Simulation.UseGPU := False;
  Pipe := RunGuiForwardPipeline(Proj, '', False);

  CsvPath := TPath.Combine(TPath.GetTempPath, 'PVDCalcFluxMap_' + TGUID.NewGuid.ToString + '.csv');
  MissingFieldCsvPath := TPath.Combine(TPath.GetTempPath, 'PVDCalcFluxMapMissing_' + TGUID.NewGuid.ToString + '.csv');
  PngPath := TPath.Combine(TPath.GetTempPath, 'PVDCalcFluxMap_' + TGUID.NewGuid.ToString + '.png');
  Frame := TframeFluxMap.Create(nil);
  try
    Assert.AreEqual(0, Frame.cmbField.ItemIndex, 'cmbField must default to ItemIndex 0 from DFM');
    Frame.BindPipelineResult(Pipe);

    for I := Low(TEST_FIELDS) to High(TEST_FIELDS) do
    begin
      Frame.SelectField(TEST_FIELDS[I], 0);
      AssertValidBitmap(Frame.HeatmapBitmap, 'FluxMap heatmap field ' + IntToStr(Ord(TEST_FIELDS[I])));
      AssertValidBitmap(Frame.LinecutBitmap, 'FluxMap linecut field ' + IntToStr(Ord(TEST_FIELDS[I])));
    end;

    Frame.SelectField(fmfThicknessA, 0);

    FoundThicknessA := False;
    FoundSpecies := False;
    for R := 1 to Frame.grdFluxStats.RowCount - 1 do
    begin
      MetricText := Frame.grdFluxStats.Cells[0, R];
      ValText := Frame.grdFluxStats.Cells[1, R];
      if ContainsText(MetricText, 'Mean Thickness') and ContainsText(MetricText, #$00C5) then
      begin
        if TryStrToFloat(Trim(StringReplace(ValText, #$00C5, '', [rfReplaceAll])), ParsedVal, TFormatSettings.Invariant) and
           (ParsedVal > 0.0) then
          FoundThicknessA := True;
      end;
      if StartsText('Species:', MetricText) then
        FoundSpecies := True;
    end;

    Assert.IsTrue(FoundThicknessA, 'grdFluxStats must populate positive Mean Thickness in Angstrom');
    Assert.IsTrue(FoundSpecies, 'grdFluxStats must populate at least one species row');

    Frame.ExportMapCsv(CsvPath);
    Assert.IsTrue(TFile.Exists(CsvPath), 'Exported CSV must exist');
    Lines := TFile.ReadAllLines(CsvPath);
    Assert.AreEqual(Pipe.Transport.GridNy, Integer(Length(Lines)),
      'Exported CSV line count must match GridNy');
    for R := 0 to High(Lines) do
    begin
      Tokens := Lines[R].Split([',']);
      Assert.AreEqual(Pipe.Transport.GridNx, Integer(Length(Tokens)),
        Format('CSV row %d must have GridNx values', [R]));
      for C := 0 to High(Tokens) do
        Assert.IsTrue(TryStrToFloat(Trim(Tokens[C]), ParsedVal, TFormatSettings.Invariant),
          Format('CSV token [%d,%d]="%s" must be numeric', [R, C, Tokens[C]]));
    end;

    Frame.ExportMapPng(PngPath);
    AssertPngFileValid(PngPath, 'FluxMap PNG');

    NoBladePipe := Pipe;
    NoBladePipe.HasBladeRampMap := False;
    NoBladePipe.BladeRampThicknessAngstrom := nil;
    Frame.BindPipelineResult(NoBladePipe);
    Frame.SelectField(fmfBladeRampA, 0);
    Assert.WillRaise(
      procedure
      begin
        Frame.ExportMapCsv(MissingFieldCsvPath);
      end,
      Exception,
      'ExportMapCsv must raise when fmfBladeRampA is selected with HasBladeRampMap = False');
    Assert.IsFalse(TFile.Exists(MissingFieldCsvPath),
      'ExportMapCsv must not write a CSV file when active field has no grid data');

    AssertDockingToFormRecreatesChildHandle(Frame, 'TframeFluxMap');
  finally
    Frame.Free;
    if TFile.Exists(CsvPath) then
      TFile.Delete(CsvPath);
    if TFile.Exists(MissingFieldCsvPath) then
      TFile.Delete(MissingFieldCsvPath);
    if TFile.Exists(PngPath) then
      TFile.Delete(PngPath);
  end;
end;

procedure TGuiFramesTests.TestSheathViewDisplaysInsulatingAndPositiveBiasDiagnostics;
var
  BaseProj, ProjA, ProjB, ProjC: TPvdProject;
  PipeA, PipeB, PipeC: TPvdGuiPipelineResult;
  Sweep: TPvdGuiReactiveSweepResult;
  Frame: TframeSheathView;
begin
  BaseProj := CreateDefaultAdsC310Project;
  BaseProj.Simulation.NumParticles := 5000;
  BaseProj.Simulation.GridNx := 10;
  BaseProj.Simulation.GridNy := 10;
  BaseProj.Simulation.RecordBladePackets := False;
  BaseProj.Simulation.UseTimeSlicedBlade := False;
  BaseProj.Simulation.UseGPU := False;
  BaseProj.Reactive.Enabled := False;

  ProjA := ClonePvdProject(BaseProj);
  ProjA.Substrate.IsInsulating := True;
  ProjA.Substrate.BiasMode := bmDC;
  ProjA.Substrate.BiasV := -120.0;
  PipeA := RunGuiForwardPipeline(ProjA, '', False);

  ProjB := ClonePvdProject(BaseProj);
  ProjB.Substrate.IsInsulating := False;
  ProjB.Substrate.BiasMode := bmDC;
  ProjB.Substrate.BiasV := 45.0;
  ProjB.Substrate.HolderAreaMm2 := 500.0;
  ProjB.Chamber.HolderAreaMm2 := 500.0;
  ProjB.Chamber.WallAreaMm2 := 400000.0;
  PipeB := RunGuiForwardPipeline(ProjB, '', False);

  ProjC := ClonePvdProject(BaseProj);
  ProjC.Substrate.IsInsulating := False;
  ProjC.Substrate.BiasMode := bmDC;
  ProjC.Substrate.BiasV := 45.0;
  ProjC.Substrate.HolderAreaMm2 := 15000.0;
  ProjC.Chamber.HolderAreaMm2 := 15000.0;
  ProjC.Chamber.WallAreaMm2 := 400000.0;
  PipeC := RunGuiForwardPipeline(ProjC, '', False);

  Sweep := RunGuiReactiveSweep(BaseProj, False, 20.0, 8);

  Frame := TframeSheathView.Create(nil);
  try
    Assert.AreEqual(0, Frame.cmbReactiveGas.ItemIndex, 'cmbReactiveGas must default to ItemIndex 0 from DFM');
    Frame.BindPipelineResult(PipeA);
    Assert.IsTrue(Frame.WarningBannerVisible, 'State A must show warning banner');
    Assert.IsTrue(ContainsText(Frame.WarningBannerText, 'insulating'),
      'State A warning must mention insulating: ' + Frame.WarningBannerText);
    Assert.IsTrue(ContainsText(Frame.WarningBannerText, 'floating'),
      'State A warning must mention floating: ' + Frame.WarningBannerText);
    AssertValidBitmap(Frame.SheathIedBitmap, 'SheathIED State A');
    AssertValidBitmap(Frame.ProbeEadBitmap, 'ProbeEAD State A');

    Frame.BindPipelineResult(PipeB);
    Assert.IsTrue(Frame.WarningBannerVisible, 'State B must show warning banner');
    Assert.IsTrue(ContainsText(Frame.WarningBannerText, 'electron_sheath_active'),
      'State B warning must mention electron_sheath_active: ' + Frame.WarningBannerText);

    Frame.BindPipelineResult(PipeC);
    Assert.IsTrue(Frame.WarningBannerVisible, 'State C must show warning banner');
    Assert.IsTrue(ContainsText(Frame.WarningBannerText, 'global_anode_lock'),
      'State C warning must mention global_anode_lock: ' + Frame.WarningBannerText);

    Frame.BindReactiveSweep(Sweep);
    AssertValidBitmap(Frame.ReactiveCurveBitmap, 'Reactive hysteresis sweep');
    AssertDockingToFormRecreatesChildHandle(Frame, 'TframeSheathView');
  finally
    Frame.Free;
  end;
end;

procedure TGuiFramesTests.TestFitViewRoundTripsBoundsProgressAndApplyCallbacks;
var
  Proj, Proj2, SavedProj, AppliedProj: TPvdProject;
  Frame: TframeFitView;
  BladeIn: TBladeRampOptimizeInput;
  Prog: TLfpsoProgressInfo;
  FitRes: TFitChamberResult;
  BladeRes: TBladeRampOptimizeResult;
  SetpointsRes: TProcessSetpointsOptimizeResult;
  ApplyCalled: Boolean;
  I: Integer;
begin
  Proj := CreateDefaultAdsC310Project;

  SetLength(Proj.CalibrationDatasets, 2);
  Proj.CalibrationDatasets[0] := Default(TCalibrationDatasetSpec);
  Proj.CalibrationDatasets[0].Name := 'Profile_Run1';
  Proj.CalibrationDatasets[0].Kind := cdkProfilmProfile;
  Proj.CalibrationDatasets[0].Enabled := True;
  Proj.CalibrationDatasets[0].Weight := 1.0;
  Proj.CalibrationDatasets[0].FilePath := 'cal/profile1.csv';
  Proj.CalibrationDatasets[0].DepositionTimeSecOverride := 120.0;

  Proj.CalibrationDatasets[1] := Default(TCalibrationDatasetSpec);
  Proj.CalibrationDatasets[1].Name := 'Rate_Run2';
  Proj.CalibrationDatasets[1].Kind := cdkXrcxRatePoint;
  Proj.CalibrationDatasets[1].Enabled := True;
  Proj.CalibrationDatasets[1].Weight := 2.5;
  Proj.CalibrationDatasets[1].FilePath := 'cal/rate2.xrcx';
  Proj.CalibrationDatasets[1].TargetLayerMaterial := 'SiO2';

  SetLength(Proj.FitBounds, 3);
  Proj.FitBounds[0].Param := fpRacetrackR0;
  Proj.FitBounds[0].SourceIndex := 0;
  Proj.FitBounds[0].Enabled := True;
  Proj.FitBounds[0].MinVal := 20.0;
  Proj.FitBounds[0].MaxVal := 40.0;
  Proj.FitBounds[0].InitVal := 30.0;
  Proj.FitBounds[0].LogScale := False;

  Proj.FitBounds[1].Param := fpRacetrackSigma;
  Proj.FitBounds[1].SourceIndex := 0;
  Proj.FitBounds[1].Enabled := True;
  Proj.FitBounds[1].MinVal := 3.0;
  Proj.FitBounds[1].MaxVal := 14.0;
  Proj.FitBounds[1].InitVal := 7.0;
  Proj.FitBounds[1].LogScale := False;

  Proj.FitBounds[2].Param := fpRarefactionAlpha;
  Proj.FitBounds[2].SourceIndex := 0;
  Proj.FitBounds[2].Enabled := True;
  Proj.FitBounds[2].MinVal := 0.1;
  Proj.FitBounds[2].MaxVal := 0.9;
  Proj.FitBounds[2].InitVal := 0.5;
  Proj.FitBounds[2].LogScale := False;

  Proj.Lfpso.Population := 24;
  Proj.Lfpso.MaxIterations := 50;

  Frame := TframeFitView.Create(nil);
  try
    Frame.LoadFromProject(Proj);

    Frame.edtLfpsoPop.Text := '42';
    Frame.edtBladeStartX.Text := '-9.0';
    Frame.edtBladeEndX.Text := '9.0';
    Frame.edtBladeSegments.Text := '12';
    Frame.edtBladeTargetStartA.Text := '600.0';
    Frame.edtBladeTargetEndA.Text := '1800.0';

    SavedProj := ClonePvdProject(Proj);
    Frame.SaveToProject(SavedProj);

    Assert.AreEqual(42, SavedProj.Lfpso.Population, 'Edited Lfpso.Population must round-trip');
    Assert.AreEqual(2, Integer(Length(SavedProj.CalibrationDatasets)), '2 calibration datasets must round-trip');
    Assert.AreEqual('Profile_Run1', SavedProj.CalibrationDatasets[0].Name);
    Assert.AreEqual(2.5, SavedProj.CalibrationDatasets[1].Weight, 1e-6);
    Assert.AreEqual('SiO2', SavedProj.CalibrationDatasets[1].TargetLayerMaterial);
    Assert.AreEqual(3, Integer(Length(SavedProj.FitBounds)), '3 fit bounds must round-trip');
    for I := 0 to 2 do
      Assert.IsTrue(SavedProj.FitBounds[I].Enabled, Format('FitBound[%d] must stay enabled', [I]));
    Assert.AreEqual(20.0, SavedProj.FitBounds[0].MinVal, 1e-6);
    Assert.AreEqual(14.0, SavedProj.FitBounds[1].MaxVal, 1e-6);
    Assert.AreEqual(0.5, SavedProj.FitBounds[2].InitVal, 1e-6);

    BladeIn := Frame.BuildBladeRampInput;
    Assert.AreEqual(-9.0, BladeIn.BladeStartXMm, 1e-6);
    Assert.AreEqual(9.0, BladeIn.BladeEndXMm, 1e-6);
    Assert.AreEqual(12, BladeIn.NumSegments);
    Assert.IsTrue(Length(BladeIn.TargetXMm) >= 3);
    Assert.AreEqual(600.0, BladeIn.TargetThicknessAngstrom[0], 1e-6);
    Assert.AreEqual(1800.0, BladeIn.TargetThicknessAngstrom[High(BladeIn.TargetThicknessAngstrom)], 1e-6);

    for I := 1 to 3 do
    begin
      Prog := Default(TLfpsoProgressInfo);
      Prog.Iteration := I;
      Prog.MaxIterations := 50;
      Prog.BestCost := 10.0 / I;
      Prog.WorstCost := 25.0 / I;
      Prog.Diversity := 0.5 / I;
      Prog.DeviceUsed := 'CPU';
      Frame.AppendFitProgress(Prog);
    end;
    AssertValidBitmap(Frame.ConvergenceBitmap, 'Fit convergence bitmap');

    FitRes := Default(TFitChamberResult);
    FitRes.BestChi2 := 0.42;
    FitRes.IterationsRun := 3;
    FitRes.EvaluationsRun := 126;
    FitRes.DeviceUsed := 'CPU';
    FitRes.ElapsedMs := 150.0;
    FitRes.CalibratedProject := ClonePvdProject(SavedProj);
    FitRes.CalibratedProject.Name := 'Calibrated_ADS_C310';
    FitRes.CalibratedProject.Gas.RarefactionAlpha := 0.37;
    SetLength(FitRes.FittedParams, 1);
    FitRes.FittedParams[0].Param := fpRarefactionAlpha;
    FitRes.FittedParams[0].SourceIndex := 0;
    FitRes.FittedParams[0].Value := 0.37;
    FitRes.FittedParams[0].MinVal := 0.1;
    FitRes.FittedParams[0].MaxVal := 0.9;
    Frame.BindFitResult(FitRes);

    BladeRes := Default(TBladeRampOptimizeResult);
    BladeRes.Trajectory.TimesSec := TArray<Double>.Create(0.0, 50.0, 100.0);
    BladeRes.Trajectory.BladePosXMm := TArray<Double>.Create(-9.0, 0.0, 9.0);
    SetLength(BladeRes.PredictedAtTargetsAngstrom, Length(BladeIn.TargetThicknessAngstrom));
    for I := 0 to High(BladeIn.TargetThicknessAngstrom) do
      BladeRes.PredictedAtTargetsAngstrom[I] := BladeIn.TargetThicknessAngstrom[I] + 5.0;
    BladeRes.RmseAngstrom := 5.0;
    BladeRes.RelRmsePct := 0.4;
    BladeRes.TotalDurationSec := 100.0;
    BladeRes.UpdatedProject := ClonePvdProject(SavedProj);
    Frame.BindBladeRampResult(BladeRes);
    AssertValidBitmap(Frame.BladeRampBitmap, 'Blade ramp fit bitmap');

    ApplyCalled := False;
    AppliedProj := Default(TPvdProject);
    Frame.OnApplyProjectUpdate :=
      procedure(AProj: TPvdProject)
      begin
        AppliedProj := ClonePvdProject(AProj);
        ApplyCalled := True;
      end;

    Frame.btnApplyFit.Click;
    Assert.IsTrue(ApplyCalled, 'Clicking Apply must fire OnApplyProjectUpdate');
    Assert.AreEqual('Calibrated_ADS_C310', AppliedProj.Name);
    Assert.AreEqual(0.37, AppliedProj.Gas.RarefactionAlpha, 1e-6);

    SetpointsRes := Default(TProcessSetpointsOptimizeResult);
    SetpointsRes.BestCost := 0.12;
    SetpointsRes.IterationsRun := 5;
    SetpointsRes.DeviceUsed := 'CPU';
    SetpointsRes.AchievedRateAngstromPerS := 4.9;
    SetpointsRes.AchievedNonUniformityPct := 2.1;
    SetpointsRes.OptimizedProject := ClonePvdProject(SavedProj);
    Frame.BindSetpointsResult(SetpointsRes);
    Assert.IsTrue(Frame.btnApplySetpoints.Enabled);
    Assert.IsTrue(Frame.grdSetpointsResult.RowCount > 2);
    Assert.AreNotEqual('Ready', Frame.lblSetpointsStatus.Caption);

    Proj2 := CreateDefaultAdsC310Project;
    Proj2.Name := 'SecondProject';
    Proj2.Substrate.WidthXMm := 50.0;
    Proj2.Chamber.SubstrateWidthXMm := 50.0;
    Frame.LoadFromProject(Proj2);

    Assert.IsNull(Frame.ConvergenceBitmap, 'LoadFromProject must free stale ConvergenceBitmap');
    Assert.IsNull(Frame.BladeRampBitmap, 'LoadFromProject must free stale BladeRampBitmap');
    Assert.AreEqual(2, Frame.grdFitResults.RowCount, 'LoadFromProject must clear grdFitResults');
    Assert.AreEqual('', Frame.grdFitResults.Cells[0, 1], 'LoadFromProject must clear grdFitResults row 1 key');
    Assert.AreEqual('', Frame.grdFitResults.Cells[1, 1], 'LoadFromProject must clear grdFitResults row 1 value');
    Assert.AreEqual(2, Frame.grdSetpointsResult.RowCount, 'LoadFromProject must clear grdSetpointsResult');
    Assert.AreEqual('', Frame.grdSetpointsResult.Cells[0, 1], 'LoadFromProject must clear grdSetpointsResult row 1 key');
    Assert.AreEqual('', Frame.grdSetpointsResult.Cells[1, 1], 'LoadFromProject must clear grdSetpointsResult row 1 value');
    Assert.AreEqual('Ready', Frame.lblBladeStatus.Caption, 'LoadFromProject must reset lblBladeStatus');
    Assert.AreEqual('Ready', Frame.lblSetpointsStatus.Caption, 'LoadFromProject must reset lblSetpointsStatus');
    Assert.IsFalse(Frame.btnApplyFit.Enabled, 'LoadFromProject must disable btnApplyFit');
    Assert.IsFalse(Frame.btnApplyBlade.Enabled, 'LoadFromProject must disable btnApplyBlade');
    Assert.IsFalse(Frame.btnApplySetpoints.Enabled, 'LoadFromProject must disable btnApplySetpoints');

    Frame.BindBladeRampResult(BladeRes);
    AssertValidBitmap(Frame.BladeRampBitmap, 'Blade ramp bitmap rebuilt for second project');
    BladeIn := Frame.BuildBladeRampInput;
    Assert.AreEqual(-20.0, BladeIn.BladeStartXMm, 1e-6, 'Second project blade start X must match 50 mm substrate');

    AssertDockingToFormRecreatesChildHandle(Frame, 'TframeFitView');
  finally
    Frame.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TGuiFramesTests);

end.
