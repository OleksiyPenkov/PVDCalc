unit Test.GuiMainForm;

interface

uses
  Winapi.Windows,
  System.SysUtils, System.Classes, System.IOUtils, System.StrUtils, System.Math,
  System.Diagnostics, System.JSON, System.Generics.Collections,
  Vcl.Graphics, Vcl.Forms,
  DUnitX.TestFramework,
  PVDCalc.Types,
  PVDCalc.Geometry,
  PVDCalc.TransportMC,
  PVDCalc.ProjectIO,
  PVDCalc.GuiWorker,
  frm_Main;

type
  [TestFixture]
  TGuiMainFormTests = class
  private
    function FindSrcRoot: string;
    procedure WriteSyntheticProfilmCsv(const APath: string);
  public
    [Test]
    procedure TestMainFormDfmInstantiationIconsAndPresetLoad;
    [Test]
    procedure TestDemoProjectsSeedingValidationAndMenu;
    [Test]
    procedure TestMainFormMultiSourceAndCalibrationProjectRoundTrip;
    [Test]
    procedure TestTargetMaterialCNotAutocompletedToCu;
    [Test]
    procedure TestMainFormBladeRotateInterlockAndAsyncRunCloseNoLeaks;
    [Test]
    procedure TestVclDfmAndLayerBoundaryCompliance;
  end;

implementation

type
  TDfmBlock = record
    Name: string;
    ClassName: string;
    HasAlign: Boolean;
    HasAlignWithMarginsTrue: Boolean;
    HasBorderOuterFlatRounded: Boolean;
    HasTransparentTrue: Boolean;
    HasAnyTransparent: Boolean;
  end;

function TGuiMainFormTests.FindSrcRoot: string;
var
  ExeDir, Candidate: string;
begin
  ExeDir := ExtractFileDir(ParamStr(0));
  Candidate := TPath.GetFullPath(TPath.Combine(ExeDir, '..\..\src'));
  if TDirectory.Exists(Candidate) then
    Exit(Candidate);
  Candidate := TPath.GetFullPath(TPath.Combine(GetCurrentDir, 'src'));
  if TDirectory.Exists(Candidate) then
    Exit(Candidate);
  Result := 'D:\DelphiProjects\PVDCalc\src';
end;

procedure TGuiMainFormTests.WriteSyntheticProfilmCsv(const APath: string);
var
  SL: TStringList;
begin
  SL := TStringList.Create;
  try
    SL.Add('x_mm,y_mm,thickness_A');
    SL.Add('-8.0,0.0,450.0');
    SL.Add('-4.0,0.0,470.0');
    SL.Add('0.0,0.0,480.0');
    SL.Add('4.0,0.0,470.0');
    SL.Add('8.0,0.0,450.0');
    SL.SaveToFile(APath, TEncoding.UTF8);
  finally
    SL.Free;
  end;
end;

procedure TGuiMainFormTests.TestMainFormDfmInstantiationIconsAndPresetLoad;
var
  F: TfrmMain;
  Proj: TPvdProject;
  SB: TStringBuilder;
  R, C: Integer;
  SummaryText: string;
begin
  F := TfrmMain.Create(nil);
  try
    Assert.AreEqual(14, F.icMain.Count, 'icMain must embed 14 icons');
    Assert.AreEqual(14, F.vilToolbar.Count, 'vilToolbar must expose 14 icons');
    Assert.AreEqual(14, F.vilMenu.Count, 'vilMenu must expose 14 icons');
    Assert.IsNotNull(F.stsProgress, 'stsProgress must be instantiated from DFM');
    Assert.IsFalse(F.stsProgress.Visible, 'stsProgress must start hidden when idle');

    Proj := F.BuildProjectFromUI;
    Assert.AreEqual('ADS 4-inch SiO2 LVF Preset', Proj.Name,
      'Default ADS preset name must be bound into UI controls');
    Assert.AreEqual(1, Integer(Length(Proj.Sources)), 'Default preset must have 1 source');
    Assert.AreEqual('DC_B_Si_4in', Proj.Sources[0].Name);

    Assert.IsNotNull(F.fraChamber3D.PreviewBitmap, 'fraChamber3D preview must be rendered on load');
    Assert.IsTrue(F.fraChamber3D.PreviewBitmap.Width >= 200);
    Assert.IsTrue(F.fraChamber3D.PreviewBitmap.Height >= 160);

    SB := TStringBuilder.Create;
    try
      for R := 0 to F.fraChamber3D.grdGeomSummary.RowCount - 1 do
      begin
        for C := 0 to F.fraChamber3D.grdGeomSummary.ColCount - 1 do
          SB.Append(F.fraChamber3D.grdGeomSummary.Cells[C, R]).Append(' ');
        SB.AppendLine;
      end;
      SummaryText := SB.ToString;
    finally
      SB.Free;
    end;
    Assert.IsTrue(ContainsText(SummaryText, 'DC_B_Si_4in'),
      'fraChamber3D summary must bind default source DC_B_Si_4in');
    Assert.IsTrue(TfrmMain.ResolveHelpIndexPath <> '', 'ResolveHelpIndexPath must return non-empty path');

    Assert.AreEqual('&New Preset', F.actNewPreset.Caption);
    Assert.IsFalse(ContainsText(F.actNewPreset.Hint, 'ADS'));
    Assert.AreEqual('Carousel && Rotary Shutter', F.grpCarouselShutter.Caption);
    Assert.AreEqual('Import Sources.xml...', F.mniImportSourcesXml.Caption);
    Assert.AreEqual('Import Sources.xml...', F.btnImportSourcesXml.Caption);
    Assert.IsFalse(ContainsText(F.dlgOpenSourcesXml.Filter, 'ADS'));
    F.actNewPresetExecute(F.actNewPreset);
    Assert.AreEqual('Loaded default preset', F.stsStatus.Caption);
    Assert.IsFalse(ContainsText(F.mmoLog.Text, 'ADS'));
  finally
    F.Free;
  end;
end;

procedure TGuiMainFormTests.TestDemoProjectsSeedingValidationAndMenu;
const
  EXPECTED_DEMOS: array[0..5] of string = (
    '01_ads_sio2_lvf.pvdx',
    '02_tin_reactive_pulsed_bias.pvdx',
    '03_w_b4c_xray_mirror_sequential.pvdx',
    '04_cu_high_rate_dc_magnetron.pvdx',
    '05_tialn_confocal_cosputter.pvdx',
    '06_ads_real_6flange_carousel.pvdx'
  );
var
  SrcDemosDir, TempDir, SentinelPath, EditedText, ReturnedDir, ExpectedFile: string;
  Entries, SeededEntries: TArray<TDemoProjectEntry>;
  Entry: TDemoProjectEntry;
  Proj, ClickedProj: TPvdProject;
  Errors: TArray<string>;
  F: TfrmMain;
  Found: Boolean;
begin
  SrcDemosDir := ResolveDataDemosDir;
  Assert.IsTrue(TDirectory.Exists(SrcDemosDir), 'Source demos dir must exist: ' + SrcDemosDir);

  Entries := ListDemoProjects(SrcDemosDir);
  Assert.IsTrue(Length(Entries) >= 5, 'Expected at least 5 curated demo projects');

  for ExpectedFile in EXPECTED_DEMOS do
  begin
    Found := False;
    for Entry in Entries do
      if SameText(Entry.FileName, ExpectedFile) then
      begin
        Found := True;
        Break;
      end;
    Assert.IsTrue(Found, 'Missing curated demo file: ' + ExpectedFile);
  end;

  for Entry in Entries do
  begin
    Proj := LoadProjectFromFile(Entry.FilePath);
    Assert.IsTrue(ValidateProject(Proj, Errors),
      Format('Demo %s failed validation: %s', [Entry.FileName, string.Join('; ', Errors)]));
  end;

  TempDir := TPath.Combine(TPath.GetTempPath, 'PVDCalcDemosSeedTest_' + TGUID.NewGuid.ToString);
  try
    TDirectory.CreateDirectory(TempDir);
    TFile.WriteAllText(TPath.Combine(TempDir, '01_ads_c310_sio2_lvf.pvdx'), '{}', TEncoding.UTF8);
    TFile.WriteAllText(TPath.Combine(TempDir, '06_ads_c310_real_6flange_carousel.pvdx'), '{}', TEncoding.UTF8);
    ReturnedDir := EnsureUserDemosSeeded(TempDir);
    Assert.IsTrue(SameText(TPath.GetFullPath(TempDir), TPath.GetFullPath(ReturnedDir)));
    Assert.IsTrue(TDirectory.Exists(TempDir));
    Assert.IsFalse(TFile.Exists(TPath.Combine(TempDir, '01_ads_c310_sio2_lvf.pvdx')),
      'Legacy C310 demo 01 must be removed once renamed demo is seeded');
    Assert.IsFalse(TFile.Exists(TPath.Combine(TempDir, '06_ads_c310_real_6flange_carousel.pvdx')),
      'Legacy C310 demo 06 must be removed once renamed demo is seeded');

    SeededEntries := ListDemoProjects(TempDir);
    Assert.AreEqual(Length(Entries), Length(SeededEntries), 'All demos must be seeded into empty dir');

    SentinelPath := TPath.Combine(TempDir, EXPECTED_DEMOS[0]);
    Proj := LoadProjectFromFile(SentinelPath);
    Proj.Name := 'USER_EDITED_DEMO_SENTINEL';
    SaveProjectToFile(Proj, SentinelPath);
    EditedText := TFile.ReadAllText(SentinelPath, TEncoding.UTF8);

    EnsureUserDemosSeeded(TempDir);
    Assert.AreEqual(EditedText, TFile.ReadAllText(SentinelPath, TEncoding.UTF8),
      'EnsureUserDemosSeeded must not overwrite existing user-edited demo files');

    F := TfrmMain.Create(nil);
    try
      Assert.IsTrue(F.mniDemoProjects.Count >= 5, 'mniDemoProjects must list at least 5 demos');
      Assert.IsTrue(TDirectory.Exists(F.DemosDir), 'F.DemosDir must exist');
      Assert.IsTrue(SameText(F.dlgOpenProject.InitialDir, F.DemosDir),
        'dlgOpenProject.InitialDir must default to DemosDir');

      F.mniDemoProjects.Items[1].Click;
      ClickedProj := F.BuildProjectFromUI;
      SeededEntries := ListDemoProjects(F.DemosDir);
      Assert.AreEqual(SeededEntries[1].DisplayName, ClickedProj.Name,
        'Clicking Demo Projects menu item must load that demo into UI');
      Assert.IsTrue(SameText(SeededEntries[1].FilePath, F.CurrentProjectPath),
        'CurrentProjectPath must match clicked demo path');
    finally
      F.Free;
    end;
  finally
    if TDirectory.Exists(TempDir) then
      TDirectory.Delete(TempDir, True);
  end;
end;

procedure TGuiMainFormTests.TestMainFormMultiSourceAndCalibrationProjectRoundTrip;
const
  TILT_THETA_RAD = 0.3490658503988659;
  TILT_PHI_RAD = 1.0471975511965976;
var
  Proj, OutProj, EditedProj: TPvdProject;
  F: TfrmMain;
  I: Integer;
begin
  Proj := CreateDefaultAdsProject;
  Proj.Name := 'MultiSource_Si_B4C_Confocal';
  Proj.SourceMode := srmCosputter;

  Proj.Chamber.ChamberRadiusMm := 260.0;
  Proj.Chamber.ChamberHeightMm := 410.0;
  Proj.Chamber.WallAreaMm2 := 520000.0;
  Proj.Chamber.ChimneyEnabled := True;
  Proj.Chamber.ChimneyRadiusMm := 68.0;
  Proj.Chamber.ChimneyHeightMm := 55.0;
  Proj.Chamber.ShutterOpen := True;
  Proj.Chamber.ShutterZMm := 62.0;
  Proj.Chamber.BladeEnabled := True;
  Proj.Chamber.BladeGapZMm := 0.35;
  Proj.Chamber.BladeEdgeXMm := -8.5;

  SetLength(Proj.Sources, 2);
  Proj.Sources[0].Name := 'DC_B_Si_Src0';
  Proj.Sources[0].Kind := pskMagnetron;
  Proj.Sources[0].MaterialSymbol := 'Si';
  Proj.Sources[0].Pose.Kind := pskMagnetron;
  Proj.Sources[0].Pose.CenterXMm := -32.0;
  Proj.Sources[0].Pose.CenterYMm := 14.0;
  Proj.Sources[0].Pose.LiftZMm := 112.0;
  Proj.Sources[0].Pose.TiltThetaRad := 0.17453292519943295;
  Proj.Sources[0].Pose.TiltPhiRad := 0.5235987755982988;
  Proj.Sources[0].Pose.TargetRadiusMm := 50.8;
  Proj.Sources[0].UseImportedBField := False;
  Proj.Sources[0].BFieldCsvPath := '';
  Proj.Sources[0].RacetrackR0Mm := 29.0;
  Proj.Sources[0].RacetrackSigmaRMm := 6.5;
  Proj.Sources[0].IonCurrentA := 0.72;
  Proj.Sources[0].DischargePowerW := 280.0;
  Proj.Sources[0].NegIonYieldOverride := -1.0;

  Proj.Sources[1].Name := 'DC_B_B4C_Src1';
  Proj.Sources[1].Kind := pskMagnetron;
  Proj.Sources[1].MaterialSymbol := 'B4C';
  Proj.Sources[1].Pose.Kind := pskMagnetron;
  Proj.Sources[1].Pose.CenterXMm := 42.0;
  Proj.Sources[1].Pose.CenterYMm := -18.0;
  Proj.Sources[1].Pose.LiftZMm := 125.0;
  Proj.Sources[1].Pose.TiltThetaRad := TILT_THETA_RAD;
  Proj.Sources[1].Pose.TiltPhiRad := TILT_PHI_RAD;
  Proj.Sources[1].Pose.TargetRadiusMm := 38.1;
  Proj.Sources[1].UseImportedBField := True;
  Proj.Sources[1].BFieldCsvPath := 'bfield_b4c.csv';
  Proj.Sources[1].RacetrackR0Mm := 21.5;
  Proj.Sources[1].RacetrackSigmaRMm := 5.2;
  Proj.Sources[1].IonCurrentA := 0.48;
  Proj.Sources[1].DischargePowerW := 310.0;
  Proj.Sources[1].NegIonYieldOverride := -1.0;

  Proj.Gas.PressureArMTorr := 2.4;
  Proj.Gas.PressureO2MTorr := 0.35;
  Proj.Gas.PressureN2MTorr := 0.15;
  Proj.Gas.FlowArSccm := 35.0;
  Proj.Gas.FlowO2Sccm := 6.0;
  Proj.Gas.FlowN2Sccm := 2.5;
  Proj.Gas.PumpSpeedLps := 145.0;
  Proj.Gas.GasTempK := 315.0;
  Proj.Gas.RarefactionAlpha := 0.42;

  Proj.Reactive.Enabled := True;
  Proj.Reactive.InitThetaO := 0.35;
  Proj.Reactive.InitThetaN := 0.12;
  Proj.Reactive.OxideOverNitrideDisplacementRate := 1.25;
  Proj.Reactive.AlphaTargetO2 := 0.78;
  Proj.Reactive.AlphaWallO2 := 0.72;
  Proj.Reactive.AlphaTargetN2 := 0.31;
  Proj.Reactive.AlphaWallN2 := 0.28;
  Proj.Reactive.YieldVoltageExp := 0.55;

  Proj.Substrate.WidthXMm := 24.0;
  Proj.Substrate.WidthYMm := 40.0;
  Proj.Substrate.HolderAreaMm2 := 3200.0;
  Proj.Chamber.SubstrateWidthXMm := 24.0;
  Proj.Chamber.SubstrateWidthYMm := 40.0;
  Proj.Chamber.HolderAreaMm2 := 3200.0;
  Proj.Substrate.Motion := smStatic;
  Proj.Substrate.IsInsulating := True;
  Proj.Substrate.ThicknessMm := 0.5;
  Proj.Substrate.EpsilonR := 4.8;
  Proj.Substrate.BiasMode := bmPulsedDC;
  Proj.Substrate.BiasV := -75.0;
  Proj.Substrate.BiasOffV := 12.0;
  Proj.Substrate.BiasFreqKHz := 50.0;
  Proj.Substrate.BiasDuty := 0.6;
  Proj.Substrate.IncludeResputtering := True;
  Proj.Substrate.IncludeIonBiasResputtering := True;

  Proj.Plasma.Vp0V := 16.5;
  Proj.Plasma.ElectronTempEv := 2.8;
  Proj.Plasma.NiScale := 1.5e16;
  Proj.Plasma.MetalIonFrac := 0.035;
  Proj.Plasma.DissocO2Frac := 0.14;
  Proj.Plasma.DissocN2Frac := 0.07;

  SetLength(Proj.MdProbes, 2);
  Proj.MdProbes[0].Name := 'center';
  Proj.MdProbes[0].XMm := 0.0;
  Proj.MdProbes[0].YMm := 0.0;
  Proj.MdProbes[0].RadiusMm := 3.0;
  Proj.MdProbes[1].Name := 'edge_right';
  Proj.MdProbes[1].XMm := 8.5;
  Proj.MdProbes[1].YMm := -12.0;
  Proj.MdProbes[1].RadiusMm := 2.5;

  Proj.BladeTrajectory.TimesSec := TArray<Double>.Create(0.0, 60.0, 120.0);
  Proj.BladeTrajectory.BladePosXMm := TArray<Double>.Create(-8.5, 0.25, 8.5);

  Proj.Simulation.Potential := pmKrC;
  Proj.Simulation.ChiMinDeg := 0.75;
  Proj.Simulation.GridNx := 32;
  Proj.Simulation.GridNy := 48;
  Proj.Simulation.NumParticles := 25000;
  Proj.Simulation.DepositionTimeSec := 180.0;
  Proj.Simulation.RecordBladePackets := True;
  Proj.Simulation.UseTimeSlicedBlade := True;
  Proj.Simulation.SplitMolecularImpacts := False;
  Proj.Simulation.Seed := 1337;
  Proj.Simulation.NumThreads := 4;
  Proj.Simulation.UseGPU := False;
  Proj.Simulation.StaticFilterMode := sfmAxisymmetricAuto;
  Proj.Chamber.ShutterModel := shmRotaryAperture;
  Proj.Chamber.ShutterDiskRadiusMm := 325.0;
  Proj.Chamber.ShutterApertureRadiusMm := 55.0;
  Proj.Chamber.ShutterAngleDeg := 60.0;
  Proj.Chamber.ShutterMotion := smmTrajectory;
  Proj.Chamber.CarouselEnabled := True;
  Proj.Chamber.CarouselOrbitRadiusMm := 230.0;
  Proj.Chamber.HolderAngleDeg := 120.0;
  Proj.Chamber.HolderMotion := cmmTrajectory;
  Proj.Chamber.BladeEnabled := False;
  Proj.Sources[0].Pose.HasChimneyOverride := True;
  Proj.Sources[0].Pose.ChimneyEnabled := True;
  Proj.Sources[0].Pose.ChimneyRadiusMm := 68.0;
  Proj.Sources[0].Pose.ChimneyBottomZMm := 55.0;
  Proj.Sources[0].Pose.ChimneyHeightMm := 240.0;
  Proj.ShutterTrajectory.TimesSec := [0.0, 10.0];
  Proj.ShutterTrajectory.AnglesDeg := [60.0, 240.0];
  Proj.HolderTrajectory.TimesSec := [0.0, 10.0];
  Proj.HolderTrajectory.AnglesDeg := [120.0, 240.0];

  SetLength(Proj.CalibrationDatasets, 2);
  Proj.CalibrationDatasets[0] := Default(TCalibrationDatasetSpec);
  Proj.CalibrationDatasets[0].Name := 'Cal_Profile_Si';
  Proj.CalibrationDatasets[0].Kind := cdkProfilmProfile;
  Proj.CalibrationDatasets[0].Enabled := True;
  Proj.CalibrationDatasets[0].Weight := 1.0;
  Proj.CalibrationDatasets[0].FilePath := 'cal/si_profile.csv';
  Proj.CalibrationDatasets[0].DepositionTimeSecOverride := 120.0;

  Proj.CalibrationDatasets[1] := Default(TCalibrationDatasetSpec);
  Proj.CalibrationDatasets[1].Name := 'Cal_Rate_B4C';
  Proj.CalibrationDatasets[1].Kind := cdkXrcxRatePoint;
  Proj.CalibrationDatasets[1].Enabled := True;
  Proj.CalibrationDatasets[1].Weight := 2.2;
  Proj.CalibrationDatasets[1].FilePath := 'cal/b4c_rate.xrcx';
  Proj.CalibrationDatasets[1].TargetLayerMaterial := 'B4C';

  SetLength(Proj.FitBounds, 4);
  Proj.FitBounds[0].Param := fpRacetrackR0;
  Proj.FitBounds[0].SourceIndex := 0;
  Proj.FitBounds[0].Enabled := True;
  Proj.FitBounds[0].MinVal := 20.0;
  Proj.FitBounds[0].MaxVal := 38.0;
  Proj.FitBounds[0].InitVal := 29.0;
  Proj.FitBounds[0].LogScale := False;

  Proj.FitBounds[1].Param := fpRacetrackSigma;
  Proj.FitBounds[1].SourceIndex := 1;
  Proj.FitBounds[1].Enabled := True;
  Proj.FitBounds[1].MinVal := 2.5;
  Proj.FitBounds[1].MaxVal := 12.0;
  Proj.FitBounds[1].InitVal := 5.2;
  Proj.FitBounds[1].LogScale := False;

  Proj.FitBounds[2].Param := fpRarefactionAlpha;
  Proj.FitBounds[2].SourceIndex := 0;
  Proj.FitBounds[2].Enabled := True;
  Proj.FitBounds[2].MinVal := 0.1;
  Proj.FitBounds[2].MaxVal := 0.9;
  Proj.FitBounds[2].InitVal := 0.42;
  Proj.FitBounds[2].LogScale := False;

  Proj.FitBounds[3].Param := fpBergAlphaTargetO2;
  Proj.FitBounds[3].SourceIndex := 0;
  Proj.FitBounds[3].Enabled := True;
  Proj.FitBounds[3].MinVal := 0.2;
  Proj.FitBounds[3].MaxVal := 1.0;
  Proj.FitBounds[3].InitVal := 0.78;
  Proj.FitBounds[3].LogScale := True;

  Proj.Lfpso.Population := 30;
  Proj.Lfpso.MaxIterations := 45;
  Proj.Lfpso.Tolerance := 1e-4;
  Proj.Lfpso.FitParticles := 12000;
  Proj.Lfpso.RelSigma := 0.04;
  Proj.Lfpso.UseConstriction := True;
  Proj.Lfpso.Shake := True;

  F := TfrmMain.Create(nil);
  try
    F.LoadProjectToUI(Proj);
    OutProj := F.BuildProjectFromUI;

    Assert.AreEqual(Proj.Name, OutProj.Name);
    Assert.AreEqual(Ord(Proj.SourceMode), Ord(OutProj.SourceMode));

    Assert.AreEqual(Proj.Chamber.ChamberRadiusMm, OutProj.Chamber.ChamberRadiusMm, 1e-9);
    Assert.AreEqual(Proj.Chamber.ChamberHeightMm, OutProj.Chamber.ChamberHeightMm, 1e-9);
    Assert.AreEqual(Proj.Chamber.WallAreaMm2, OutProj.Chamber.WallAreaMm2, 1e-6);
    Assert.AreEqual(Proj.Chamber.ChimneyEnabled, OutProj.Chamber.ChimneyEnabled);
    Assert.AreEqual(Proj.Chamber.ChimneyRadiusMm, OutProj.Chamber.ChimneyRadiusMm, 1e-9);
    Assert.AreEqual(Proj.Chamber.ChimneyHeightMm, OutProj.Chamber.ChimneyHeightMm, 1e-9);
    Assert.AreEqual(Proj.Chamber.ShutterOpen, OutProj.Chamber.ShutterOpen);
    Assert.AreEqual(Proj.Chamber.ShutterZMm, OutProj.Chamber.ShutterZMm, 1e-9);
    Assert.AreEqual(Proj.Chamber.BladeEnabled, OutProj.Chamber.BladeEnabled);
    Assert.AreEqual(Proj.Chamber.BladeGapZMm, OutProj.Chamber.BladeGapZMm, 1e-9);
    Assert.AreEqual(Proj.Chamber.BladeEdgeXMm, OutProj.Chamber.BladeEdgeXMm, 1e-9);

    Assert.AreEqual(2, Integer(Length(OutProj.Sources)), 'Both sources must round-trip');
    for I := 0 to 1 do
    begin
      Assert.AreEqual(Proj.Sources[I].Name, OutProj.Sources[I].Name);
      Assert.AreEqual(Ord(Proj.Sources[I].Kind), Ord(OutProj.Sources[I].Kind));
      Assert.AreEqual(Proj.Sources[I].MaterialSymbol, OutProj.Sources[I].MaterialSymbol);
      Assert.AreEqual(Proj.Sources[I].Pose.CenterXMm, OutProj.Sources[I].Pose.CenterXMm, 1e-9);
      Assert.AreEqual(Proj.Sources[I].Pose.CenterYMm, OutProj.Sources[I].Pose.CenterYMm, 1e-9);
      Assert.AreEqual(Proj.Sources[I].Pose.LiftZMm, OutProj.Sources[I].Pose.LiftZMm, 1e-9);
      Assert.AreEqual(Proj.Sources[I].Pose.TiltThetaRad, OutProj.Sources[I].Pose.TiltThetaRad, 1e-9,
        Format('Source[%d] TiltThetaRad precision < 1e-9 rad', [I]));
      Assert.AreEqual(Proj.Sources[I].Pose.TiltPhiRad, OutProj.Sources[I].Pose.TiltPhiRad, 1e-9,
        Format('Source[%d] TiltPhiRad precision < 1e-9 rad', [I]));
      Assert.AreEqual(Proj.Sources[I].Pose.TargetRadiusMm, OutProj.Sources[I].Pose.TargetRadiusMm, 1e-9);
      Assert.AreEqual(Proj.Sources[I].UseImportedBField, OutProj.Sources[I].UseImportedBField);
      Assert.AreEqual(Proj.Sources[I].BFieldCsvPath, OutProj.Sources[I].BFieldCsvPath);
      Assert.AreEqual(Proj.Sources[I].RacetrackR0Mm, OutProj.Sources[I].RacetrackR0Mm, 1e-9);
      Assert.AreEqual(Proj.Sources[I].RacetrackSigmaRMm, OutProj.Sources[I].RacetrackSigmaRMm, 1e-9);
      Assert.AreEqual(Proj.Sources[I].IonCurrentA, OutProj.Sources[I].IonCurrentA, 1e-9);
      Assert.AreEqual(Proj.Sources[I].DischargePowerW, OutProj.Sources[I].DischargePowerW, 1e-9);
      Assert.AreEqual(Proj.Sources[I].NegIonYieldOverride, OutProj.Sources[I].NegIonYieldOverride, 1e-9);
    end;

    Assert.AreEqual(Proj.Gas.PressureArMTorr, OutProj.Gas.PressureArMTorr, 1e-9);
    Assert.AreEqual(Proj.Gas.PressureO2MTorr, OutProj.Gas.PressureO2MTorr, 1e-9);
    Assert.AreEqual(Proj.Gas.PressureN2MTorr, OutProj.Gas.PressureN2MTorr, 1e-9);
    Assert.AreEqual(Proj.Gas.FlowArSccm, OutProj.Gas.FlowArSccm, 1e-9);
    Assert.AreEqual(Proj.Gas.FlowO2Sccm, OutProj.Gas.FlowO2Sccm, 1e-9);
    Assert.AreEqual(Proj.Gas.FlowN2Sccm, OutProj.Gas.FlowN2Sccm, 1e-9);
    Assert.AreEqual(Proj.Gas.PumpSpeedLps, OutProj.Gas.PumpSpeedLps, 1e-9);
    Assert.AreEqual(Proj.Gas.GasTempK, OutProj.Gas.GasTempK, 1e-9);
    Assert.AreEqual(Proj.Gas.RarefactionAlpha, OutProj.Gas.RarefactionAlpha, 1e-9);

    Assert.AreEqual(Proj.Reactive.Enabled, OutProj.Reactive.Enabled);
    Assert.AreEqual(Proj.Reactive.InitThetaO, OutProj.Reactive.InitThetaO, 1e-9);
    Assert.AreEqual(Proj.Reactive.InitThetaN, OutProj.Reactive.InitThetaN, 1e-9);
    Assert.AreEqual(Proj.Reactive.OxideOverNitrideDisplacementRate, OutProj.Reactive.OxideOverNitrideDisplacementRate, 1e-9);
    Assert.AreEqual(Proj.Reactive.AlphaTargetO2, OutProj.Reactive.AlphaTargetO2, 1e-9);
    Assert.AreEqual(Proj.Reactive.AlphaWallO2, OutProj.Reactive.AlphaWallO2, 1e-9);
    Assert.AreEqual(Proj.Reactive.AlphaTargetN2, OutProj.Reactive.AlphaTargetN2, 1e-9);
    Assert.AreEqual(Proj.Reactive.AlphaWallN2, OutProj.Reactive.AlphaWallN2, 1e-9);
    Assert.AreEqual(Proj.Reactive.YieldVoltageExp, OutProj.Reactive.YieldVoltageExp, 1e-9);

    Assert.AreEqual(Proj.Substrate.WidthXMm, OutProj.Substrate.WidthXMm, 1e-9);
    Assert.AreEqual(Proj.Substrate.WidthYMm, OutProj.Substrate.WidthYMm, 1e-9);
    Assert.AreEqual(Proj.Substrate.HolderAreaMm2, OutProj.Substrate.HolderAreaMm2, 1e-9);
    Assert.AreEqual(Ord(Proj.Substrate.Motion), Ord(OutProj.Substrate.Motion));
    Assert.AreEqual(Proj.Substrate.IsInsulating, OutProj.Substrate.IsInsulating);
    Assert.AreEqual(Proj.Substrate.ThicknessMm, OutProj.Substrate.ThicknessMm, 1e-9);
    Assert.AreEqual(Proj.Substrate.EpsilonR, OutProj.Substrate.EpsilonR, 1e-9);
    Assert.AreEqual(Ord(Proj.Substrate.BiasMode), Ord(OutProj.Substrate.BiasMode));
    Assert.AreEqual(Proj.Substrate.BiasV, OutProj.Substrate.BiasV, 1e-9);
    Assert.AreEqual(Proj.Substrate.BiasOffV, OutProj.Substrate.BiasOffV, 1e-9);
    Assert.AreEqual(Proj.Substrate.BiasFreqKHz, OutProj.Substrate.BiasFreqKHz, 1e-9);
    Assert.AreEqual(Proj.Substrate.BiasDuty, OutProj.Substrate.BiasDuty, 1e-9);
    Assert.AreEqual(Proj.Substrate.IncludeResputtering, OutProj.Substrate.IncludeResputtering);
    Assert.AreEqual(Proj.Substrate.IncludeIonBiasResputtering, OutProj.Substrate.IncludeIonBiasResputtering);

    Assert.AreEqual(Proj.Plasma.Vp0V, OutProj.Plasma.Vp0V, 1e-9);
    Assert.AreEqual(Proj.Plasma.ElectronTempEv, OutProj.Plasma.ElectronTempEv, 1e-9);
    Assert.AreEqual(Proj.Plasma.NiScale, OutProj.Plasma.NiScale, 1e6);
    Assert.AreEqual(Proj.Plasma.MetalIonFrac, OutProj.Plasma.MetalIonFrac, 1e-9);
    Assert.AreEqual(Proj.Plasma.DissocO2Frac, OutProj.Plasma.DissocO2Frac, 1e-9);
    Assert.AreEqual(Proj.Plasma.DissocN2Frac, OutProj.Plasma.DissocN2Frac, 1e-9);

    Assert.AreEqual(2, Integer(Length(OutProj.MdProbes)), '2 MdProbes must round-trip');
    for I := 0 to 1 do
    begin
      Assert.AreEqual(Proj.MdProbes[I].Name, OutProj.MdProbes[I].Name);
      Assert.AreEqual(Proj.MdProbes[I].XMm, OutProj.MdProbes[I].XMm, 1e-9);
      Assert.AreEqual(Proj.MdProbes[I].YMm, OutProj.MdProbes[I].YMm, 1e-9);
      Assert.AreEqual(Proj.MdProbes[I].RadiusMm, OutProj.MdProbes[I].RadiusMm, 1e-9);
    end;

    Assert.AreEqual(3, Integer(Length(OutProj.BladeTrajectory.TimesSec)), '3 BladeTrajectory points must round-trip');
    Assert.AreEqual(3, Integer(Length(OutProj.BladeTrajectory.BladePosXMm)));
    for I := 0 to 2 do
    begin
      Assert.AreEqual(Proj.BladeTrajectory.TimesSec[I], OutProj.BladeTrajectory.TimesSec[I], 1e-9);
      Assert.AreEqual(Proj.BladeTrajectory.BladePosXMm[I], OutProj.BladeTrajectory.BladePosXMm[I], 1e-9);
    end;

    Assert.AreEqual(Ord(Proj.Simulation.Potential), Ord(OutProj.Simulation.Potential));
    Assert.AreEqual(Proj.Simulation.ChiMinDeg, OutProj.Simulation.ChiMinDeg, 1e-9);
    Assert.AreEqual(Proj.Simulation.GridNx, OutProj.Simulation.GridNx);
    Assert.AreEqual(Proj.Simulation.GridNy, OutProj.Simulation.GridNy);
    Assert.AreEqual(Proj.Simulation.NumParticles, OutProj.Simulation.NumParticles);
    Assert.AreEqual(Proj.Simulation.DepositionTimeSec, OutProj.Simulation.DepositionTimeSec, 1e-9);
    Assert.AreEqual(Proj.Simulation.RecordBladePackets, OutProj.Simulation.RecordBladePackets);
    Assert.AreEqual(Proj.Simulation.UseTimeSlicedBlade, OutProj.Simulation.UseTimeSlicedBlade);
    Assert.AreEqual(Proj.Simulation.SplitMolecularImpacts, OutProj.Simulation.SplitMolecularImpacts);
    Assert.AreEqual(Proj.Simulation.Seed, OutProj.Simulation.Seed);
    Assert.AreEqual(Proj.Simulation.NumThreads, OutProj.Simulation.NumThreads);
    Assert.AreEqual(Proj.Simulation.UseGPU, OutProj.Simulation.UseGPU);
    Assert.AreEqual(Ord(Proj.Simulation.StaticFilterMode), Ord(OutProj.Simulation.StaticFilterMode));
    Assert.AreEqual(Ord(Proj.Chamber.ShutterModel), Ord(OutProj.Chamber.ShutterModel));
    Assert.AreEqual(Proj.Chamber.ShutterDiskRadiusMm, OutProj.Chamber.ShutterDiskRadiusMm, 1e-9);
    Assert.AreEqual(Proj.Chamber.ShutterApertureRadiusMm, OutProj.Chamber.ShutterApertureRadiusMm, 1e-9);
    Assert.AreEqual(Proj.Chamber.ShutterAngleDeg, OutProj.Chamber.ShutterAngleDeg, 1e-9);
    Assert.AreEqual(Ord(Proj.Chamber.ShutterMotion), Ord(OutProj.Chamber.ShutterMotion));
    Assert.AreEqual(Proj.Chamber.CarouselEnabled, OutProj.Chamber.CarouselEnabled);
    Assert.AreEqual(Proj.Chamber.CarouselOrbitRadiusMm, OutProj.Chamber.CarouselOrbitRadiusMm, 1e-9);
    Assert.AreEqual(Proj.Chamber.HolderAngleDeg, OutProj.Chamber.HolderAngleDeg, 1e-9);
    Assert.AreEqual(Ord(Proj.Chamber.HolderMotion), Ord(OutProj.Chamber.HolderMotion));
    Assert.AreEqual(Proj.Sources[0].Pose.HasChimneyOverride, OutProj.Sources[0].Pose.HasChimneyOverride);
    Assert.AreEqual(Proj.Sources[0].Pose.ChimneyEnabled, OutProj.Sources[0].Pose.ChimneyEnabled);
    Assert.AreEqual(Proj.Sources[0].Pose.ChimneyRadiusMm, OutProj.Sources[0].Pose.ChimneyRadiusMm, 1e-9);
    Assert.AreEqual(Proj.Sources[0].Pose.ChimneyBottomZMm, OutProj.Sources[0].Pose.ChimneyBottomZMm, 1e-9);
    Assert.AreEqual(Proj.Sources[0].Pose.ChimneyHeightMm, OutProj.Sources[0].Pose.ChimneyHeightMm, 1e-9);
    Assert.AreEqual(2, Integer(Length(OutProj.ShutterTrajectory.TimesSec)));
    Assert.AreEqual(2, Integer(Length(OutProj.HolderTrajectory.TimesSec)));

    Assert.AreEqual(2, Integer(Length(OutProj.CalibrationDatasets)), '2 CalibrationDatasets must round-trip');
    Assert.AreEqual('Cal_Profile_Si', OutProj.CalibrationDatasets[0].Name);
    Assert.AreEqual('B4C', OutProj.CalibrationDatasets[1].TargetLayerMaterial);
    Assert.AreEqual(2.2, OutProj.CalibrationDatasets[1].Weight, 1e-6);

    Assert.AreEqual(4, Integer(Length(OutProj.FitBounds)), '4 FitBounds must round-trip');
    Assert.AreEqual(Ord(fpRacetrackR0), Ord(OutProj.FitBounds[0].Param));
    Assert.AreEqual(1, OutProj.FitBounds[1].SourceIndex);
    Assert.AreEqual(0.42, OutProj.FitBounds[2].InitVal, 1e-6);
    Assert.IsTrue(OutProj.FitBounds[3].LogScale);

    Assert.AreEqual(30, OutProj.Lfpso.Population);
    Assert.AreEqual(45, OutProj.Lfpso.MaxIterations);

    F.cmbSourceSelect.ItemIndex := 1;
    F.cmbSourceSelectChange(F.cmbSourceSelect);
    F.edtSrcPowerW.Text := '425.0';
    F.edtSrcLiftZ.Text := '138.0';
    EditedProj := F.BuildProjectFromUI;

    Assert.AreEqual(1, F.cmbSourceSelect.ItemIndex,
      'BuildProjectFromUI must preserve active source selection in cmbSourceSelect');
    Assert.AreEqual(425.0, EditedProj.Sources[1].DischargePowerW, 1e-9,
      'Editing selected source 1 must update source 1 power');
    Assert.AreEqual(138.0, EditedProj.Sources[1].Pose.LiftZMm, 1e-9,
      'Editing selected source 1 must update source 1 lift Z');
    Assert.AreEqual(280.0, EditedProj.Sources[0].DischargePowerW, 1e-9,
      'Editing source 1 must not clobber source 0 power');
    Assert.AreEqual(112.0, EditedProj.Sources[0].Pose.LiftZMm, 1e-9,
      'Editing source 1 must not clobber source 0 lift Z');
    Assert.AreEqual('Si', EditedProj.Sources[0].MaterialSymbol,
      'Editing source 1 must not clobber source 0 material');

    F.edtSrcName.Text := 'DC_B_B4C_Renamed';
    F.edtSourceParamExit(F.edtSrcName);
    Assert.AreEqual(1, F.cmbSourceSelect.ItemIndex,
      'Renaming active source must preserve cmbSourceSelect.ItemIndex');
    Assert.AreEqual('1: DC_B_B4C_Renamed (B4C)', F.cmbSourceSelect.Items[1],
      'Renaming active source must refresh cmbSourceSelect label');
    EditedProj := F.BuildProjectFromUI;
    Assert.AreEqual(1, F.cmbSourceSelect.ItemIndex,
      'BuildProjectFromUI after rename must preserve cmbSourceSelect.ItemIndex');
    Assert.AreEqual('DC_B_B4C_Renamed', EditedProj.Sources[1].Name);
    Assert.AreEqual('DC_B_Si_Src0', EditedProj.Sources[0].Name);
  finally
    F.Free;
  end;
end;

procedure TGuiMainFormTests.TestTargetMaterialCNotAutocompletedToCu;
var
  F: TfrmMain;
  Proj, OutProj: TPvdProject;
  IdxC, IdxCu: Integer;
begin
  F := TfrmMain.Create(nil);
  try
    Assert.IsFalse(F.cmbSrcMaterial.AutoComplete,
      'cmbSrcMaterial.AutoComplete must be False so C does not expand to Cu');

    IdxC := F.cmbSrcMaterial.Items.IndexOf('C');
    IdxCu := F.cmbSrcMaterial.Items.IndexOf('Cu');
    Assert.IsTrue(IdxC >= 0, 'C must be present in cmbSrcMaterial.Items');
    Assert.IsTrue(IdxCu >= 0, 'Cu must be present in cmbSrcMaterial.Items');
    Assert.IsTrue(IdxC < IdxCu, 'C must precede Cu in sorted cmbSrcMaterial.Items');

    Assert.AreEqual(-1, F.cmbSrcMaterial.Items.IndexOf('Ar'),
      'Gas Ar must not appear in target material list');
    Assert.AreEqual(-1, F.cmbSrcMaterial.Items.IndexOf('O2'),
      'Gas O2 must not appear in target material list');
    Assert.AreEqual(-1, F.cmbSrcMaterial.Items.IndexOf('N2'),
      'Gas N2 must not appear in target material list');

    Proj := CreateDefaultAdsProject;
    Proj.Sources[0].MaterialSymbol := 'C';
    F.LoadProjectToUI(Proj);
    Assert.AreEqual('C', F.cmbSrcMaterial.Text,
      'Loading source with material C must display C, not Cu');
    OutProj := F.BuildProjectFromUI;
    Assert.AreEqual('C', OutProj.Sources[0].MaterialSymbol,
      'Building project after loading C must preserve C');

    F.cmbSrcMaterial.Text := 'C';
    Assert.AreEqual('C', F.cmbSrcMaterial.Text,
      'Setting cmbSrcMaterial.Text to C must not autocomplete to Cu');
    Assert.AreEqual('C', F.BuildProjectFromUI.Sources[0].MaterialSymbol,
      'MaterialSymbol must remain C after editing text to C');
  finally
    F.Free;
  end;
end;

procedure TGuiMainFormTests.TestMainFormBladeRotateInterlockAndAsyncRunCloseNoLeaks;
var
  F: TfrmMain;
  Proj, InvalidProj, FitProj: TPvdProject;
  JsonObj: TJSONObject;
  ChamberObj, SubObj: TJSONObject;
  Errors: TArray<string>;
  JoinedErrs: string;
  SW, JoinSW: TStopwatch;
  TempDir, ProfilmPath, InvalidPvdxPath: string;
  Enc: TUTF8Encoding;
begin
  TempDir := TPath.Combine(TPath.GetTempPath, 'PVDCalcGuiMainTest_' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(TempDir);
  F := TfrmMain.Create(nil);
  try
    Proj := CreateDefaultAdsProject;
    Proj.Chamber.BladeEnabled := False;
    Proj.Substrate.Motion := smRotate;
    F.LoadProjectToUI(Proj);

    Assert.AreEqual(Ord(smRotate), F.cmbSubstrateMotion.ItemIndex,
      'When blade is disabled, substrate motion should load as smRotate');

    F.chkBladeEnabled.Checked := True;
    F.chkBladeEnabledClick(F.chkBladeEnabled);

    Assert.AreEqual(Ord(smStatic), Ord(F.BuildProjectFromUI.Substrate.Motion),
      'Enabling blade must automatically switch Motion to smStatic');
    Assert.IsFalse(F.cmbSubstrateMotion.Enabled,
      'Enabling blade must lock substrate motion selector to smStatic');
    Assert.IsTrue(ValidateProject(F.BuildProjectFromUI, Errors),
      'Interlocked project built from UI must pass ValidateProject');

    JsonObj := ProjectToJsonObject(Proj);
    try
      ChamberObj := JsonObj.GetValue<TJSONObject>('chamber');
      SubObj := JsonObj.GetValue<TJSONObject>('substrate');
      ChamberObj.RemovePair('blade_enabled').Free;
      ChamberObj.AddPair('blade_enabled', TJSONBool.Create(True));
      SubObj.RemovePair('motion').Free;
      SubObj.AddPair('motion', 'rotate');
      InvalidProj := LoadProjectFromJsonObject(JsonObj);

      InvalidPvdxPath := TPath.Combine(TempDir, 'invalid_interlock.pvdx');
      Enc := TUTF8Encoding.Create(False);
      try
        TFile.WriteAllText(InvalidPvdxPath, JsonObj.Format(2), Enc);
      finally
        Enc.Free;
      end;
    finally
      JsonObj.Free;
    end;
    Assert.IsFalse(ValidateProject(InvalidProj, Errors),
      'Forcing BladeEnabled=True and Motion=rotate via JSON must fail ValidateProject');
    JoinedErrs := string.Join(' | ', Errors);
    Assert.IsTrue(ContainsText(JoinedErrs, 'interlock') or ContainsText(JoinedErrs, 'blade'),
      'Validation error must describe blade/rotate interlock: ' + JoinedErrs);

    F.OpenProjectFile(InvalidPvdxPath);
    Assert.IsTrue(StartsText('Validation warning:', F.stsStatus.Caption),
      'OpenProjectFile must retain Validation warning status on invalid .pvdx, got: ' + F.stsStatus.Caption);

    Proj := CreateDefaultAdsProject;
    Proj.Simulation.NumParticles := 15000;
    Proj.Simulation.GridNx := 16;
    Proj.Simulation.GridNy := 20;
    Proj.Simulation.UseTimeSlicedBlade := False;
    Proj.Simulation.UseGPU := False;
    F.LoadProjectToUI(Proj);

    F.StartForwardCalc;
    Assert.IsTrue(F.IsWorkerBusy, 'Worker must be busy immediately after StartForwardCalc');

    SW := TStopwatch.StartNew;
    while F.IsWorkerBusy and (SW.ElapsedMilliseconds < 30000) do
      CheckSynchronize(20);

    Assert.IsFalse(F.IsWorkerBusy, 'Forward calculation must finish within 30 seconds');
    Assert.IsTrue(F.LastPipelineResult.MeanThicknessA > 0.0,
      'LastPipelineResult.MeanThicknessA must be positive after forward run');
    Assert.IsNotNull(F.fraChamber3D.PreviewBitmap, 'fraChamber3D must remain populated');
    Assert.IsNotNull(F.fraFluxMap.HeatmapBitmap, 'fraFluxMap must be populated after forward run');
    Assert.IsNotNull(F.fraSheathView.SheathIedBitmap, 'fraSheathView must be populated after forward run');
    Assert.IsTrue(F.fraFitView.grdSetpointControls.RowCount >= 2, 'fraFitView must be populated');

    ProfilmPath := TPath.Combine(TempDir, 'synth_profilm.csv');
    WriteSyntheticProfilmCsv(ProfilmPath);

    FitProj := ClonePvdProject(Proj);
    FitProj.Lfpso.Population := 12;
    FitProj.Lfpso.MaxIterations := 60;
    FitProj.Lfpso.FitParticles := 10000;
    SetLength(FitProj.CalibrationDatasets, 1);
    FitProj.CalibrationDatasets[0] := Default(TCalibrationDatasetSpec);
    FitProj.CalibrationDatasets[0].Name := 'SynthProfile';
    FitProj.CalibrationDatasets[0].Kind := cdkProfilmProfile;
    FitProj.CalibrationDatasets[0].Enabled := True;
    FitProj.CalibrationDatasets[0].Weight := 1.0;
    FitProj.CalibrationDatasets[0].FilePath := ProfilmPath;
    SetLength(FitProj.FitBounds, 2);
    FitProj.FitBounds[0].Param := fpRacetrackR0;
    FitProj.FitBounds[0].SourceIndex := 0;
    FitProj.FitBounds[0].Enabled := True;
    FitProj.FitBounds[0].MinVal := 22.0;
    FitProj.FitBounds[0].MaxVal := 38.0;
    FitProj.FitBounds[0].InitVal := 30.0;
    FitProj.FitBounds[1].Param := fpRarefactionAlpha;
    FitProj.FitBounds[1].SourceIndex := 0;
    FitProj.FitBounds[1].Enabled := True;
    FitProj.FitBounds[1].MinVal := 0.2;
    FitProj.FitBounds[1].MaxVal := 0.8;
    FitProj.FitBounds[1].InitVal := 0.5;

    F.LoadProjectToUI(FitProj);
    F.StartFitChamber;
    Assert.IsTrue(F.IsWorkerBusy, 'Worker must be busy immediately after StartFitChamber');
    Sleep(30);

    JoinSW := TStopwatch.StartNew;
    FreeAndNil(F);
    JoinSW.Stop;

    Assert.IsTrue(JoinSW.ElapsedMilliseconds < 5000,
      Format('Destroying form mid-fit must cancel and join cleanly (<5000 ms), took %d ms',
        [JoinSW.ElapsedMilliseconds]));
  finally
    F.Free;
    if TDirectory.Exists(TempDir) then
      TDirectory.Delete(TempDir, True);
  end;
end;

procedure TGuiMainFormTests.TestVclDfmAndLayerBoundaryCompliance;
const
  FORBIDDEN_RUNTIME_CREATES: array[0..6] of string = (
    'TRzPanel.Create', 'TPanel.Create', 'TButton.Create', 'TEdit.Create',
    'TLabel.Create', 'TPaintBox.Create', 'TStringGrid.Create'
  );
  BORDER_OUTER_CLASSES: array[0..4] of string = (
    'TRzPanel', 'TRzGroupBox', 'TRzToolbar', 'TRzStatusBar', 'TRzSplitter'
  );
  TRANSPARENT_REQUIRED_CLASSES: array[0..4] of string = (
    'TRzPanel', 'TRzGroupBox', 'TRzLabel', 'TRzCheckBox', 'TRzRadioButton'
  );
  TRANSPARENT_FORBIDDEN_CLASSES: array[0..7] of string = (
    'TRzStatusBar', 'TRzSplitter', 'TRzPageControl', 'TRzTabSheet',
    'TRzEdit', 'TRzComboBox', 'TRzMemo', 'TRzButton'
  );

  function InList(const AVal: string; const AArr: array of string): Boolean;
  var
    S: string;
  begin
    for S in AArr do
      if SameText(AVal, S) then
        Exit(True);
    Result := False;
  end;

  function ContainsUsesUnit(const AText, APrefix: string): Boolean;
  var
    Lines: TArray<string>;
    InUses: Boolean;
    Line, Trimmed, Token: string;
    Tokens: TArray<string>;
    SemiPos: Integer;
  begin
    Result := False;
    Lines := AText.Split([#13#10, #10]);
    InUses := False;
    for Line in Lines do
    begin
      Trimmed := Trim(Line);
      if StartsText('//', Trimmed) then
        Continue;
      if StartsText('uses', Trimmed) and ((Length(Trimmed) = 4) or CharInSet(Trimmed[5], [' ', #9])) then
      begin
        InUses := True;
        Trimmed := Trim(Copy(Trimmed, 5, MaxInt));
      end;
      if InUses then
      begin
        SemiPos := Pos(';', Trimmed);
        if SemiPos > 0 then
        begin
          Trimmed := Copy(Trimmed, 1, SemiPos - 1);
          InUses := False;
        end;
        Tokens := Trimmed.Split([',', ' ', #9]);
        for Token in Tokens do
        begin
          if StartsText(APrefix, Trim(Token)) then
            Exit(True);
        end;
      end;
    end;
  end;

var
  SrcRoot, SubDir, FilePath, Content, Line, Trimmed, ObjHeader, ObjName, ObjClass: string;
  Files, Lines: TArray<string>;
  Stack: TList<TDfmBlock>;
  Blk: TDfmBlock;
  InHex, InParen: Boolean;
  CollectionDepth: Integer;
  ColonPos, SpacePos, I: Integer;
  Violations: TStringList;
begin
  SrcRoot := FindSrcRoot;
  Assert.IsTrue(TDirectory.Exists(SrcRoot), 'Source directory must exist: ' + SrcRoot);

  Violations := TStringList.Create;
  try
    for SubDir in ['core', 'cli', 'mcp'] do
    begin
      if not TDirectory.Exists(TPath.Combine(SrcRoot, SubDir)) then
        Continue;
      Files := TDirectory.GetFiles(TPath.Combine(SrcRoot, SubDir), '*.pas');
      for FilePath in Files do
      begin
        Content := TFile.ReadAllText(FilePath, TEncoding.UTF8);
        if ContainsText(Content, 'Vcl.') then
          Violations.Add(Format('%s: forbidden Vcl.* reference', [ExtractFileName(FilePath)]));
        if ContainsUsesUnit(Content, 'Rz') then
          Violations.Add(Format('%s: forbidden Rz* unit import', [ExtractFileName(FilePath)]));
      end;
    end;

    Files := TDirectory.GetFiles(TPath.Combine(SrcRoot, 'gui'), '*.*');
    for FilePath in Files do
    begin
      if not (SameText(ExtractFileExt(FilePath), '.pas') or SameText(ExtractFileExt(FilePath), '.dfm')) then
        Continue;
      Content := TFile.ReadAllText(FilePath, TEncoding.UTF8);
      if ContainsText(Content, 'TImageList') then
        Violations.Add(Format('%s: forbidden TImageList declaration/reference', [ExtractFileName(FilePath)]));
      if SameText(ExtractFileExt(FilePath), '.pas') then
      begin
        for I := Low(FORBIDDEN_RUNTIME_CREATES) to High(FORBIDDEN_RUNTIME_CREATES) do
          if ContainsText(Content, FORBIDDEN_RUNTIME_CREATES[I]) then
            Violations.Add(Format('%s: forbidden runtime control creation %s',
              [ExtractFileName(FilePath), FORBIDDEN_RUNTIME_CREATES[I]]));
      end;
    end;

    Files := TDirectory.GetFiles(TPath.Combine(SrcRoot, 'gui'), '*.dfm');
    Assert.IsTrue(Length(Files) >= 5, 'Expected at least 5 DFM files under src\gui');

    Stack := TList<TDfmBlock>.Create;
    try
      for FilePath in Files do
      begin
        Stack.Clear;
        InHex := False;
        CollectionDepth := 0;
        InParen := False;
        Lines := TFile.ReadAllLines(FilePath, TEncoding.UTF8);
        for Line in Lines do
        begin
          Trimmed := Trim(Line);
          if Trimmed = '' then
            Continue;

          if InHex then
          begin
            if Pos('}', Trimmed) > 0 then
              InHex := False;
            Continue;
          end;

          if CollectionDepth > 0 then
          begin
            if EndsText('= {', Trimmed) then
              InHex := True
            else if EndsText('= <', Trimmed) then
              Inc(CollectionDepth)
            else if EndsText('end>', Trimmed) or (Trimmed = '>') then
              Dec(CollectionDepth);
            Continue;
          end;

          if InParen then
          begin
            if EndsText(')', Trimmed) then
              InParen := False;
            Continue;
          end;

          if StartsText('object ', Trimmed) or StartsText('inline ', Trimmed) or StartsText('inherited ', Trimmed) then
          begin
            SpacePos := Pos(' ', Trimmed);
            ObjHeader := Trim(Copy(Trimmed, SpacePos + 1, MaxInt));
            ColonPos := Pos(':', ObjHeader);
            if ColonPos > 0 then
            begin
              ObjName := Trim(Copy(ObjHeader, 1, ColonPos - 1));
              ObjClass := Trim(Copy(ObjHeader, ColonPos + 1, MaxInt));
            end
            else
            begin
              ObjName := ObjHeader;
              ObjClass := '';
            end;
            Blk := Default(TDfmBlock);
            Blk.Name := ObjName;
            Blk.ClassName := ObjClass;
            Stack.Add(Blk);
            Continue;
          end;

          if SameText(Trimmed, 'end') then
          begin
            if Stack.Count > 0 then
            begin
              Blk := Stack[Stack.Count - 1];
              Stack.Delete(Stack.Count - 1);

              if Blk.HasAlign and (not Blk.HasAlignWithMarginsTrue) then
                Violations.Add(Format('%s [%s: %s]: sets Align without AlignWithMargins = True',
                  [ExtractFileName(FilePath), Blk.Name, Blk.ClassName]));

              if InList(Blk.ClassName, BORDER_OUTER_CLASSES) and (not Blk.HasBorderOuterFlatRounded) then
                Violations.Add(Format('%s [%s: %s]: missing BorderOuter = fsFlatRounded',
                  [ExtractFileName(FilePath), Blk.Name, Blk.ClassName]));

              if InList(Blk.ClassName, TRANSPARENT_REQUIRED_CLASSES) and (not Blk.HasTransparentTrue) then
                Violations.Add(Format('%s [%s: %s]: missing Transparent = True',
                  [ExtractFileName(FilePath), Blk.Name, Blk.ClassName]));

              if InList(Blk.ClassName, TRANSPARENT_FORBIDDEN_CLASSES) and Blk.HasAnyTransparent then
                Violations.Add(Format('%s [%s: %s]: must not set Transparent',
                  [ExtractFileName(FilePath), Blk.Name, Blk.ClassName]));
            end;
            Continue;
          end;

          if EndsText('= {', Trimmed) then
          begin
            InHex := True;
            Continue;
          end;
          if EndsText('= <', Trimmed) then
          begin
            Inc(CollectionDepth);
            Continue;
          end;
          if EndsText('= (', Trimmed) then
          begin
            InParen := True;
            Continue;
          end;

          if Stack.Count > 0 then
          begin
            Blk := Stack[Stack.Count - 1];
            if StartsText('Align =', Trimmed) then
              Blk.HasAlign := True
            else if SameText('AlignWithMargins = True', Trimmed) then
              Blk.HasAlignWithMarginsTrue := True
            else if SameText('BorderOuter = fsFlatRounded', Trimmed) then
              Blk.HasBorderOuterFlatRounded := True
            else if StartsText('Transparent =', Trimmed) then
            begin
              Blk.HasAnyTransparent := True;
              if SameText('Transparent = True', Trimmed) then
                Blk.HasTransparentTrue := True;
            end;
            Stack[Stack.Count - 1] := Blk;
          end;
        end;
      end;
    finally
      Stack.Free;
    end;

    Assert.AreEqual(0, Violations.Count,
      'VCL/DFM/Layer compliance violations:' + sLineBreak + Violations.Text);
  finally
    Violations.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TGuiMainFormTests);

end.
