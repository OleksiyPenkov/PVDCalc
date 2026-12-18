unit Test.McpCoreHelpers;

interface

uses
  System.SysUtils, System.Classes, System.IOUtils, System.JSON, System.Diagnostics, System.SyncObjs,
  DUnitX.TestFramework,
  PVDCalc.Types,
  PVDCalc.Materials,
  PVDCalc.ProjectIO,
  PVDCalc.LFPSO;

type
  [TestFixture]
  TMcpCoreHelpersTests = class
  public
    [Test]
    procedure TestProjectJsonObjectRoundTrip;
    [Test]
    procedure TestMaterialLibraryGetEntries;
    [Test]
    procedure TestLfpsoImmediateAbortOnTerminatedFlag;
  end;

implementation

procedure WriteSyntheticProfilmCsv(const APath: string;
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
    SB.AppendLine('X(mm),Thickness(A)');
    for I := 0 to High(AXMm) do
      SB.AppendLine(Format('%.6f,%.6f', [AXMm[I], AThickA[I]], InvFS));
    TFile.WriteAllText(APath, SB.ToString, Utf8NoBom);
  finally
    Utf8NoBom.Free;
    SB.Free;
  end;
end;

procedure TMcpCoreHelpersTests.TestProjectJsonObjectRoundTrip;
var
  Proj, Reloaded: TPvdProject;
  JsonObj: TJSONObject;
  I: Integer;
  RaisedArg: Boolean;
begin
  Proj := LoadProjectFromFile(ResolveDataFilePath('default_ads_c310.pvdx'));

  SetLength(Proj.CalibrationDatasets, 1);
  Proj.CalibrationDatasets[0] := Default(TCalibrationDatasetSpec);
  Proj.CalibrationDatasets[0].Name := 'mcp_helper_ds';
  Proj.CalibrationDatasets[0].Kind := cdkProfilmProfile;
  Proj.CalibrationDatasets[0].Enabled := True;
  Proj.CalibrationDatasets[0].Weight := 1.25;
  Proj.CalibrationDatasets[0].FilePath := 'D:\Data\scan.csv';
  Proj.CalibrationDatasets[0].TelemetryLogPath := 'D:\Data\run.log';
  Proj.CalibrationDatasets[0].RecipePath := 'D:\Data\recipe.dsc';
  Proj.CalibrationDatasets[0].PsuChannel := 'DC_B';
  Proj.CalibrationDatasets[0].TargetLayerMaterial := 'SiO2';
  Proj.CalibrationDatasets[0].GasMfc1 := gcrAr;
  Proj.CalibrationDatasets[0].GasMfc4 := gcrO2;
  Proj.CalibrationDatasets[0].LiftZMmOverride := 95.0;
  Proj.CalibrationDatasets[0].PressureArMTorrOverride := 2.5;
  Proj.CalibrationDatasets[0].DischargePowerWOverride := 300.0;
  Proj.CalibrationDatasets[0].IonCurrentAOverride := 0.75;
  Proj.CalibrationDatasets[0].DepositionTimeSecOverride := 240.0;
  Proj.CalibrationDatasets[0].HasBiasVOverride := True;
  Proj.CalibrationDatasets[0].BiasVOverride := -125.0;

  SetLength(Proj.FitBounds, 1);
  Proj.FitBounds[0].Param := fpRacetrackR0;
  Proj.FitBounds[0].SourceIndex := 0;
  Proj.FitBounds[0].Enabled := True;
  Proj.FitBounds[0].MinVal := 18.0;
  Proj.FitBounds[0].MaxVal := 42.0;
  Proj.FitBounds[0].InitVal := 30.0;
  Proj.FitBounds[0].LogScale := True;

  JsonObj := ProjectToJsonObject(Proj);
  try
    Assert.IsNotNull(JsonObj);
    Reloaded := LoadProjectFromJsonObject(JsonObj);
  finally
    JsonObj.Free;
  end;

  Assert.AreEqual(Proj.SchemaVersion, Reloaded.SchemaVersion);
  Assert.AreEqual(Proj.Name, Reloaded.Name);
  Assert.AreEqual(Ord(Proj.SourceMode), Ord(Reloaded.SourceMode));

  Assert.AreEqual(Proj.Chamber.ChamberRadiusMm, Reloaded.Chamber.ChamberRadiusMm, 1.0e-12);
  Assert.AreEqual(Proj.Chamber.ChamberHeightMm, Reloaded.Chamber.ChamberHeightMm, 1.0e-12);
  Assert.AreEqual(Proj.Chamber.WallAreaMm2, Reloaded.Chamber.WallAreaMm2, 1.0e-12);
  Assert.AreEqual(Proj.Chamber.ChimneyEnabled, Reloaded.Chamber.ChimneyEnabled);
  Assert.AreEqual(Proj.Chamber.ChimneyRadiusMm, Reloaded.Chamber.ChimneyRadiusMm, 1.0e-12);
  Assert.AreEqual(Proj.Chamber.ChimneyHeightMm, Reloaded.Chamber.ChimneyHeightMm, 1.0e-12);
  Assert.AreEqual(Proj.Chamber.ShutterOpen, Reloaded.Chamber.ShutterOpen);
  Assert.AreEqual(Proj.Chamber.ShutterZMm, Reloaded.Chamber.ShutterZMm, 1.0e-12);
  Assert.AreEqual(Proj.Chamber.SubstrateWidthXMm, Reloaded.Chamber.SubstrateWidthXMm, 1.0e-12);
  Assert.AreEqual(Proj.Chamber.SubstrateWidthYMm, Reloaded.Chamber.SubstrateWidthYMm, 1.0e-12);
  Assert.AreEqual(Proj.Chamber.HolderAreaMm2, Reloaded.Chamber.HolderAreaMm2, 1.0e-12);
  Assert.AreEqual(Proj.Chamber.BladeEnabled, Reloaded.Chamber.BladeEnabled);
  Assert.AreEqual(Proj.Chamber.BladeGapZMm, Reloaded.Chamber.BladeGapZMm, 1.0e-12);
  Assert.AreEqual(Proj.Chamber.BladeEdgeXMm, Reloaded.Chamber.BladeEdgeXMm, 1.0e-12);

  Assert.AreEqual<Integer>(Length(Proj.Sources), Length(Reloaded.Sources));
  for I := 0 to High(Proj.Sources) do
  begin
    Assert.AreEqual(Proj.Sources[I].Name, Reloaded.Sources[I].Name);
    Assert.AreEqual(Ord(Proj.Sources[I].Kind), Ord(Reloaded.Sources[I].Kind));
    Assert.AreEqual(Proj.Sources[I].MaterialSymbol, Reloaded.Sources[I].MaterialSymbol);
    Assert.AreEqual(Ord(Proj.Sources[I].Pose.Kind), Ord(Reloaded.Sources[I].Pose.Kind));
    Assert.AreEqual(Proj.Sources[I].Pose.CenterXMm, Reloaded.Sources[I].Pose.CenterXMm, 1.0e-12);
    Assert.AreEqual(Proj.Sources[I].Pose.CenterYMm, Reloaded.Sources[I].Pose.CenterYMm, 1.0e-12);
    Assert.AreEqual(Proj.Sources[I].Pose.LiftZMm, Reloaded.Sources[I].Pose.LiftZMm, 1.0e-12);
    Assert.AreEqual(Proj.Sources[I].Pose.TiltThetaRad, Reloaded.Sources[I].Pose.TiltThetaRad, 1.0e-12);
    Assert.AreEqual(Proj.Sources[I].Pose.TiltPhiRad, Reloaded.Sources[I].Pose.TiltPhiRad, 1.0e-12);
    Assert.AreEqual(Proj.Sources[I].Pose.TargetRadiusMm, Reloaded.Sources[I].Pose.TargetRadiusMm, 1.0e-12);
    Assert.AreEqual(Proj.Sources[I].UseImportedBField, Reloaded.Sources[I].UseImportedBField);
    Assert.AreEqual(Proj.Sources[I].BFieldCsvPath, Reloaded.Sources[I].BFieldCsvPath);
    Assert.AreEqual(Proj.Sources[I].RacetrackR0Mm, Reloaded.Sources[I].RacetrackR0Mm, 1.0e-12);
    Assert.AreEqual(Proj.Sources[I].RacetrackSigmaRMm, Reloaded.Sources[I].RacetrackSigmaRMm, 1.0e-12);
    Assert.AreEqual(Proj.Sources[I].IonCurrentA, Reloaded.Sources[I].IonCurrentA, 1.0e-12);
    Assert.AreEqual(Proj.Sources[I].DischargePowerW, Reloaded.Sources[I].DischargePowerW, 1.0e-12);
    Assert.AreEqual(Proj.Sources[I].NegIonYieldOverride, Reloaded.Sources[I].NegIonYieldOverride, 1.0e-12);
  end;

  Assert.AreEqual(Proj.Gas.PressureArMTorr, Reloaded.Gas.PressureArMTorr, 1.0e-12);
  Assert.AreEqual(Proj.Gas.PressureO2MTorr, Reloaded.Gas.PressureO2MTorr, 1.0e-12);
  Assert.AreEqual(Proj.Gas.PressureN2MTorr, Reloaded.Gas.PressureN2MTorr, 1.0e-12);
  Assert.AreEqual(Proj.Gas.FlowArSccm, Reloaded.Gas.FlowArSccm, 1.0e-12);
  Assert.AreEqual(Proj.Gas.FlowO2Sccm, Reloaded.Gas.FlowO2Sccm, 1.0e-12);
  Assert.AreEqual(Proj.Gas.FlowN2Sccm, Reloaded.Gas.FlowN2Sccm, 1.0e-12);
  Assert.AreEqual(Proj.Gas.PumpSpeedLps, Reloaded.Gas.PumpSpeedLps, 1.0e-12);
  Assert.AreEqual(Proj.Gas.GasTempK, Reloaded.Gas.GasTempK, 1.0e-12);
  Assert.AreEqual(Proj.Gas.RarefactionAlpha, Reloaded.Gas.RarefactionAlpha, 1.0e-12);

  Assert.AreEqual(Proj.Reactive.Enabled, Reloaded.Reactive.Enabled);
  Assert.AreEqual(Proj.Reactive.InitThetaO, Reloaded.Reactive.InitThetaO, 1.0e-12);
  Assert.AreEqual(Proj.Reactive.InitThetaN, Reloaded.Reactive.InitThetaN, 1.0e-12);
  Assert.AreEqual(Proj.Reactive.OxideOverNitrideDisplacementRate, Reloaded.Reactive.OxideOverNitrideDisplacementRate, 1.0e-12);
  Assert.AreEqual(Proj.Reactive.AlphaTargetO2, Reloaded.Reactive.AlphaTargetO2, 1.0e-12);
  Assert.AreEqual(Proj.Reactive.AlphaWallO2, Reloaded.Reactive.AlphaWallO2, 1.0e-12);
  Assert.AreEqual(Proj.Reactive.AlphaTargetN2, Reloaded.Reactive.AlphaTargetN2, 1.0e-12);
  Assert.AreEqual(Proj.Reactive.AlphaWallN2, Reloaded.Reactive.AlphaWallN2, 1.0e-12);
  Assert.AreEqual(Proj.Reactive.YieldVoltageExp, Reloaded.Reactive.YieldVoltageExp, 1.0e-12);

  Assert.AreEqual(Proj.Substrate.WidthXMm, Reloaded.Substrate.WidthXMm, 1.0e-12);
  Assert.AreEqual(Proj.Substrate.WidthYMm, Reloaded.Substrate.WidthYMm, 1.0e-12);
  Assert.AreEqual(Proj.Substrate.HolderAreaMm2, Reloaded.Substrate.HolderAreaMm2, 1.0e-12);
  Assert.AreEqual(Ord(Proj.Substrate.Motion), Ord(Reloaded.Substrate.Motion));
  Assert.AreEqual(Proj.Substrate.IsInsulating, Reloaded.Substrate.IsInsulating);
  Assert.AreEqual(Proj.Substrate.ThicknessMm, Reloaded.Substrate.ThicknessMm, 1.0e-12);
  Assert.AreEqual(Proj.Substrate.EpsilonR, Reloaded.Substrate.EpsilonR, 1.0e-12);
  Assert.AreEqual(Ord(Proj.Substrate.BiasMode), Ord(Reloaded.Substrate.BiasMode));
  Assert.AreEqual(Proj.Substrate.BiasV, Reloaded.Substrate.BiasV, 1.0e-12);
  Assert.AreEqual(Proj.Substrate.BiasOffV, Reloaded.Substrate.BiasOffV, 1.0e-12);
  Assert.AreEqual(Proj.Substrate.BiasFreqKHz, Reloaded.Substrate.BiasFreqKHz, 1.0e-12);
  Assert.AreEqual(Proj.Substrate.BiasDuty, Reloaded.Substrate.BiasDuty, 1.0e-12);
  Assert.AreEqual(Proj.Substrate.IncludeResputtering, Reloaded.Substrate.IncludeResputtering);
  Assert.AreEqual(Proj.Substrate.IncludeIonBiasResputtering, Reloaded.Substrate.IncludeIonBiasResputtering);

  Assert.AreEqual(Proj.Plasma.Vp0V, Reloaded.Plasma.Vp0V, 1.0e-12);
  Assert.AreEqual(Proj.Plasma.ElectronTempEv, Reloaded.Plasma.ElectronTempEv, 1.0e-12);
  Assert.AreEqual(Proj.Plasma.NiScale, Reloaded.Plasma.NiScale, 1.0e-12);
  Assert.AreEqual(Proj.Plasma.MetalIonFrac, Reloaded.Plasma.MetalIonFrac, 1.0e-12);
  Assert.AreEqual(Proj.Plasma.DissocO2Frac, Reloaded.Plasma.DissocO2Frac, 1.0e-12);
  Assert.AreEqual(Proj.Plasma.DissocN2Frac, Reloaded.Plasma.DissocN2Frac, 1.0e-12);

  Assert.AreEqual<Integer>(Length(Proj.MdProbes), Length(Reloaded.MdProbes));
  for I := 0 to High(Proj.MdProbes) do
  begin
    Assert.AreEqual(Proj.MdProbes[I].Name, Reloaded.MdProbes[I].Name);
    Assert.AreEqual(Proj.MdProbes[I].XMm, Reloaded.MdProbes[I].XMm, 1.0e-12);
    Assert.AreEqual(Proj.MdProbes[I].YMm, Reloaded.MdProbes[I].YMm, 1.0e-12);
    Assert.AreEqual(Proj.MdProbes[I].RadiusMm, Reloaded.MdProbes[I].RadiusMm, 1.0e-12);
  end;

  Assert.AreEqual<Integer>(Length(Proj.BladeTrajectory.TimesSec), Length(Reloaded.BladeTrajectory.TimesSec));
  for I := 0 to High(Proj.BladeTrajectory.TimesSec) do
    Assert.AreEqual(Proj.BladeTrajectory.TimesSec[I], Reloaded.BladeTrajectory.TimesSec[I], 1.0e-12);
  Assert.AreEqual<Integer>(Length(Proj.BladeTrajectory.BladePosXMm), Length(Reloaded.BladeTrajectory.BladePosXMm));
  for I := 0 to High(Proj.BladeTrajectory.BladePosXMm) do
    Assert.AreEqual(Proj.BladeTrajectory.BladePosXMm[I], Reloaded.BladeTrajectory.BladePosXMm[I], 1.0e-12);

  Assert.AreEqual(Ord(Proj.Simulation.Potential), Ord(Reloaded.Simulation.Potential));
  Assert.AreEqual(Proj.Simulation.ChiMinDeg, Reloaded.Simulation.ChiMinDeg, 1.0e-12);
  Assert.AreEqual(Proj.Simulation.GridNx, Reloaded.Simulation.GridNx);
  Assert.AreEqual(Proj.Simulation.GridNy, Reloaded.Simulation.GridNy);
  Assert.AreEqual(Proj.Simulation.NumParticles, Reloaded.Simulation.NumParticles);
  Assert.AreEqual(Proj.Simulation.DepositionTimeSec, Reloaded.Simulation.DepositionTimeSec, 1.0e-12);
  Assert.AreEqual(Proj.Simulation.RecordBladePackets, Reloaded.Simulation.RecordBladePackets);
  Assert.AreEqual(Proj.Simulation.UseTimeSlicedBlade, Reloaded.Simulation.UseTimeSlicedBlade);
  Assert.AreEqual(Proj.Simulation.SplitMolecularImpacts, Reloaded.Simulation.SplitMolecularImpacts);
  Assert.AreEqual(Proj.Simulation.Seed, Reloaded.Simulation.Seed);
  Assert.AreEqual(Proj.Simulation.NumThreads, Reloaded.Simulation.NumThreads);
  Assert.AreEqual(Proj.Simulation.UseGPU, Reloaded.Simulation.UseGPU);

  Assert.AreEqual<Integer>(1, Length(Reloaded.CalibrationDatasets));
  Assert.AreEqual(Proj.CalibrationDatasets[0].Name, Reloaded.CalibrationDatasets[0].Name);
  Assert.AreEqual(Ord(Proj.CalibrationDatasets[0].Kind), Ord(Reloaded.CalibrationDatasets[0].Kind));
  Assert.AreEqual(Proj.CalibrationDatasets[0].Enabled, Reloaded.CalibrationDatasets[0].Enabled);
  Assert.AreEqual(Proj.CalibrationDatasets[0].Weight, Reloaded.CalibrationDatasets[0].Weight, 1.0e-12);
  Assert.AreEqual(Proj.CalibrationDatasets[0].FilePath, Reloaded.CalibrationDatasets[0].FilePath);
  Assert.AreEqual(Proj.CalibrationDatasets[0].TelemetryLogPath, Reloaded.CalibrationDatasets[0].TelemetryLogPath);
  Assert.AreEqual(Proj.CalibrationDatasets[0].RecipePath, Reloaded.CalibrationDatasets[0].RecipePath);
  Assert.AreEqual(Proj.CalibrationDatasets[0].PsuChannel, Reloaded.CalibrationDatasets[0].PsuChannel);
  Assert.AreEqual(Proj.CalibrationDatasets[0].TargetLayerMaterial, Reloaded.CalibrationDatasets[0].TargetLayerMaterial);
  Assert.AreEqual(Ord(Proj.CalibrationDatasets[0].GasMfc1), Ord(Reloaded.CalibrationDatasets[0].GasMfc1));
  Assert.AreEqual(Ord(Proj.CalibrationDatasets[0].GasMfc4), Ord(Reloaded.CalibrationDatasets[0].GasMfc4));
  Assert.AreEqual(Proj.CalibrationDatasets[0].LiftZMmOverride, Reloaded.CalibrationDatasets[0].LiftZMmOverride, 1.0e-12);
  Assert.AreEqual(Proj.CalibrationDatasets[0].PressureArMTorrOverride, Reloaded.CalibrationDatasets[0].PressureArMTorrOverride, 1.0e-12);
  Assert.AreEqual(Proj.CalibrationDatasets[0].DischargePowerWOverride, Reloaded.CalibrationDatasets[0].DischargePowerWOverride, 1.0e-12);
  Assert.AreEqual(Proj.CalibrationDatasets[0].IonCurrentAOverride, Reloaded.CalibrationDatasets[0].IonCurrentAOverride, 1.0e-12);
  Assert.AreEqual(Proj.CalibrationDatasets[0].DepositionTimeSecOverride, Reloaded.CalibrationDatasets[0].DepositionTimeSecOverride, 1.0e-12);
  Assert.AreEqual(True, Reloaded.CalibrationDatasets[0].HasBiasVOverride);
  Assert.AreEqual(-125.0, Reloaded.CalibrationDatasets[0].BiasVOverride, 1.0e-12);

  Assert.AreEqual<Integer>(1, Length(Reloaded.FitBounds));
  Assert.AreEqual(Ord(fpRacetrackR0), Ord(Reloaded.FitBounds[0].Param));
  Assert.AreEqual(Proj.FitBounds[0].SourceIndex, Reloaded.FitBounds[0].SourceIndex);
  Assert.AreEqual(Proj.FitBounds[0].Enabled, Reloaded.FitBounds[0].Enabled);
  Assert.AreEqual(Proj.FitBounds[0].MinVal, Reloaded.FitBounds[0].MinVal, 1.0e-12);
  Assert.AreEqual(Proj.FitBounds[0].MaxVal, Reloaded.FitBounds[0].MaxVal, 1.0e-12);
  Assert.AreEqual(Proj.FitBounds[0].InitVal, Reloaded.FitBounds[0].InitVal, 1.0e-12);
  Assert.AreEqual(True, Reloaded.FitBounds[0].LogScale);

  Assert.AreEqual(Proj.Lfpso.Population, Reloaded.Lfpso.Population);
  Assert.AreEqual(Proj.Lfpso.MaxIterations, Reloaded.Lfpso.MaxIterations);
  Assert.AreEqual(Proj.Lfpso.Tolerance, Reloaded.Lfpso.Tolerance, 1.0e-12);
  Assert.AreEqual(Proj.Lfpso.FitParticles, Reloaded.Lfpso.FitParticles);
  Assert.AreEqual(Proj.Lfpso.RelSigma, Reloaded.Lfpso.RelSigma, 1.0e-12);
  Assert.AreEqual(Proj.Lfpso.UseConstriction, Reloaded.Lfpso.UseConstriction);
  Assert.AreEqual(Proj.Lfpso.Shake, Reloaded.Lfpso.Shake);

  RaisedArg := False;
  try
    LoadProjectFromJsonObject(nil);
  except
    on E: EArgumentException do
      RaisedArg := True;
  end;
  Assert.IsTrue(RaisedArg, 'LoadProjectFromJsonObject(nil) must raise EArgumentException');
end;

procedure TMcpCoreHelpersTests.TestMaterialLibraryGetEntries;
var
  MatLib: TMaterialLibrary;
  Entries: TArray<TMaterialEntry>;
  I: Integer;
  FoundSi, FoundB4C: Boolean;
begin
  MatLib := TMaterialLibrary.Create;
  try
    MatLib.LoadFromFile(ResolveDataFilePath('materials.json'));
    Assert.IsTrue(MatLib.Count >= 13, 'Expected at least 13 material entries');
    Entries := MatLib.GetEntries;
    Assert.AreEqual<Integer>(MatLib.Count, Length(Entries));

    FoundSi := False;
    FoundB4C := False;
    for I := 0 to High(Entries) do
    begin
      if SameText(Entries[I].Symbol, 'Si') then
      begin
        FoundSi := True;
        Assert.AreEqual<string>('SiO2', Entries[I].Oxide.Formula);
        Assert.AreEqual<string>('Si3N4', Entries[I].Nitride.Formula);
      end
      else if SameText(Entries[I].Symbol, 'B4C') then
      begin
        FoundB4C := True;
        Assert.IsTrue(Entries[I].IsCompoundTarget);
        Assert.AreEqual<Integer>(2, Length(Entries[I].Components));
      end;
    end;

    Assert.IsTrue(FoundSi, 'Expected Si entry in GetEntries');
    Assert.IsTrue(FoundB4C, 'Expected B4C entry in GetEntries');
  finally
    MatLib.Free;
  end;
end;

procedure TMcpCoreHelpersTests.TestLfpsoImmediateAbortOnTerminatedFlag;
var
  TempDir, DsPath: string;
  Proj: TPvdProject;
  I, TermFlag, CallbackCount, PostCancelCount: Integer;
  Sw: TStopwatch;
  FitRes: TFitChamberResult;
  ProgressProc: TLfpsoProgressProc;
begin
  TempDir := TPath.Combine(TPath.GetTempPath,
    Format('pvdcalc_mcp_abort_%d_%s', [TThread.GetTickCount, LowerCase(IntToHex(TGUID.NewGuid.D1, 8))]));
  TDirectory.CreateDirectory(TempDir);
  try
    Proj := CreateDefaultAdsC310Project;
    Proj.Simulation.UseGPU := False;
    Proj.Lfpso.Population := 16;
    Proj.Lfpso.MaxIterations := 50;
    Proj.Lfpso.FitParticles := 40000;

    SetLength(Proj.CalibrationDatasets, 3);
    for I := 0 to 2 do
    begin
      DsPath := TPath.Combine(TempDir, Format('ds_%d.csv', [I]));
      WriteSyntheticProfilmCsv(DsPath, [-5.0, 0.0, 5.0], [100.0, 120.0, 100.0]);
      Proj.CalibrationDatasets[I] := Default(TCalibrationDatasetSpec);
      Proj.CalibrationDatasets[I].Name := Format('ds_%d', [I]);
      Proj.CalibrationDatasets[I].Kind := cdkProfilmProfile;
      Proj.CalibrationDatasets[I].Enabled := True;
      Proj.CalibrationDatasets[I].Weight := 1.0;
      Proj.CalibrationDatasets[I].FilePath := DsPath;
    end;

    SetLength(Proj.FitBounds, 1);
    Proj.FitBounds[0].Param := fpRacetrackR0;
    Proj.FitBounds[0].SourceIndex := 0;
    Proj.FitBounds[0].Enabled := True;
    Proj.FitBounds[0].MinVal := 20.0;
    Proj.FitBounds[0].MaxVal := 40.0;
    Proj.FitBounds[0].InitVal := 30.0;
    Proj.FitBounds[0].LogScale := False;

    TermFlag := 1;
    CallbackCount := 0;
    ProgressProc := procedure(const AInfo: TLfpsoProgressInfo)
      begin
        Inc(CallbackCount);
      end;

    Sw := TStopwatch.StartNew;
    FitRes := FitChamberParameters(Proj, TempDir, ProgressProc, @TermFlag);
    Sw.Stop;

    Assert.IsTrue(Sw.Elapsed.TotalMilliseconds < 250.0,
      Format('Pre-cancelled FitChamberParameters took %.1f ms (expected < 250 ms)',
        [Sw.Elapsed.TotalMilliseconds]));
    Assert.AreEqual(0, FitRes.IterationsRun);
    Assert.AreEqual(0, CallbackCount);

    TermFlag := 0;
    CallbackCount := 0;
    PostCancelCount := 0;
    ProgressProc := procedure(const AInfo: TLfpsoProgressInfo)
      begin
        Inc(CallbackCount);
        if TInterlocked.CompareExchange(TermFlag, 0, 0) <> 0 then
          Inc(PostCancelCount)
        else if AInfo.Iteration = 0 then
          TInterlocked.Exchange(TermFlag, 1);
      end;

    FitRes := FitChamberParameters(Proj, TempDir, ProgressProc, @TermFlag);
    Assert.IsTrue(FitRes.IterationsRun <= 1,
      Format('Expected IterationsRun <= 1 after iter-0 cancel, got %d', [FitRes.IterationsRun]));
    Assert.AreEqual(1, CallbackCount, 'Expected exactly one progress callback (iter 0)');
    Assert.AreEqual(0, PostCancelCount, 'Expected no progress callbacks after cancel');
  finally
    if TDirectory.Exists(TempDir) then
      TDirectory.Delete(TempDir, True);
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TMcpCoreHelpersTests);

end.
