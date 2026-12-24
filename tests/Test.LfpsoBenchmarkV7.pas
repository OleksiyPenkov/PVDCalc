unit Test.LfpsoBenchmarkV7;

interface

uses
  System.SysUtils, System.Classes, System.IOUtils, System.Math,
  DUnitX.TestFramework,
  PVDCalc.Types,
  PVDCalc.Materials,
  PVDCalc.BergReactive,
  PVDCalc.TargetBCA,
  PVDCalc.Geometry,
  PVDCalc.TransportMC,
  PVDCalc.SheathBipolar,
  PVDCalc.ProjectIO,
  PVDCalc.AdsTelemetry,
  PVDCalc.GpuTransport,
  PVDCalc.LFPSO;

type
  [TestFixture]
  TLfpsoBenchmarkV7Tests = class
  private
    FLib: TMaterialLibrary;
    function MakeBaseWProject(AGridNx, AGridNy: Integer; AWidthMm: Double): TPvdProject;
    function SampleCenterlineAtX(const ARes: TTransportResult;
      AWidthXMm, AWidthYMm, AXMm: Double): Double;
    procedure WriteProfilm1DProfile(const APath: string;
      const AXMm, AThickA: TArray<Double>);
    function FindVoltageTransitionFlow(const ASweep: TArray<TBergSweepPoint>;
      AThresholdV: Double; AUpSweep: Boolean): Double;
    function CopyTransportResult(const ASrc: TTransportResult): TTransportResult;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;

    [Test]
    [Category('Benchmark')]
    procedure TestV7SyntheticMultiLiftParameterRecovery;
    [Test]
    procedure TestFitChamberBergHysteresis3051Window;
    [Test]
    procedure TestFitChamberRejectsInvertedBounds;
    [Test]
    procedure TestLfpsoGpuFallbackAndRescoreBestOnCpu;
    [Test]
    procedure TestBladeRampNNLSLinearLvfWedge;
    [Test]
    procedure TestBladeRampRejectsRotatingSubstrateAndEnforcesKinematics;
    [Test]
    procedure TestOptimizeProcessSetpointsAndIonBiasResputtering;
    [Test]
    procedure TestRotateSheathAxisymmetricAndReactiveFluxExclusion;
    [Test]
    procedure TestCalibrationGasPrecedenceAndCosputterSourceIndex;
    [Test]
    procedure TestOptimizeProcessSetpointsPowerCurrentCouplingAndSequentialWB4C;
    [Test]
    procedure TestSmoothNonUniformityAndMultilayerXrcxRatePairing;
    [Test]
    procedure TestTwoStageSubstrateEtchingAndSequentialSublayerErosion;
  end;

implementation

procedure TLfpsoBenchmarkV7Tests.Setup;
begin
  TGpuTransportEvaluator.FailSelfChecks := 0;
  TGpuTransportEvaluator.FailAfter := 0;
  FLib := TMaterialLibrary.Create;
  FLib.LoadFromFile(ResolveDataFilePath('materials.json'));
end;

procedure TLfpsoBenchmarkV7Tests.TearDown;
begin
  TGpuTransportEvaluator.FailSelfChecks := 0;
  TGpuTransportEvaluator.FailAfter := 0;
  TGpuTransportEvaluator.ResetShaders;
  FLib.Free;
  FLib := nil;
end;

function TLfpsoBenchmarkV7Tests.MakeBaseWProject(AGridNx, AGridNy: Integer;
  AWidthMm: Double): TPvdProject;
begin
  Result := CreateDefaultAdsProject;
  Result.Name := 'Benchmark_V7_4in_W_Glass_Substrate';
  Result.Chamber.BladeEnabled := False;
  Result.Chamber.BladeGapZMm := 0.3;
  Result.Chamber.BladeEdgeXMm := 0.0;
  Result.Chamber.SubstrateWidthXMm := AWidthMm;
  Result.Chamber.SubstrateWidthYMm := AWidthMm;
  Result.Chamber.HolderAreaMm2 := AWidthMm * AWidthMm;

  SetLength(Result.Sources, 1);
  Result.Sources[0].Name := 'DC_B_W_4in';
  Result.Sources[0].Kind := pskMagnetron;
  Result.Sources[0].MaterialSymbol := 'W';
  Result.Sources[0].Pose.Kind := pskMagnetron;
  Result.Sources[0].Pose.CenterXMm := 0.0;
  Result.Sources[0].Pose.CenterYMm := 0.0;
  Result.Sources[0].Pose.LiftZMm := 110.0;
  Result.Sources[0].Pose.TiltThetaRad := 0.0;
  Result.Sources[0].Pose.TiltPhiRad := 0.0;
  Result.Sources[0].Pose.TargetRadiusMm := 50.8;
  Result.Sources[0].UseImportedBField := False;
  Result.Sources[0].RacetrackR0Mm := 31.5;
  Result.Sources[0].RacetrackSigmaRMm := 7.0;
  Result.Sources[0].IonCurrentA := 1.5;
  Result.Sources[0].DischargePowerW := 690.0;
  Result.Sources[0].NegIonYieldOverride := -1.0;

  Result.Gas.PressureArMTorr := 3.0;
  Result.Gas.PressureO2MTorr := 0.0;
  Result.Gas.PressureN2MTorr := 0.0;
  Result.Gas.FlowArSccm := 40.0;
  Result.Gas.FlowO2Sccm := 0.0;
  Result.Gas.FlowN2Sccm := 0.0;
  Result.Gas.GasTempK := 300.0;
  Result.Gas.RarefactionAlpha := 0.55;

  Result.Reactive.Enabled := False;

  Result.Substrate.WidthXMm := AWidthMm;
  Result.Substrate.WidthYMm := AWidthMm;
  Result.Substrate.HolderAreaMm2 := AWidthMm * AWidthMm;
  Result.Substrate.Motion := smRotate;
  Result.Substrate.IsInsulating := True;
  Result.Substrate.BiasMode := bmFloating;
  Result.Substrate.IncludeResputtering := False;
  Result.Substrate.IncludeIonBiasResputtering := False;

  Result.MdProbes := nil;
  Result.BladeTrajectory.TimesSec := nil;
  Result.BladeTrajectory.BladePosXMm := nil;

  Result.Simulation.GridNx := AGridNx;
  Result.Simulation.GridNy := AGridNy;
  Result.Simulation.DepositionTimeSec := 100.0;
  Result.Simulation.RecordBladePackets := False;
  Result.Simulation.UseTimeSlicedBlade := False;
  Result.Simulation.UseGPU := False;
  Result.Simulation.Seed := 42;
end;

function TLfpsoBenchmarkV7Tests.SampleCenterlineAtX(const ARes: TTransportResult;
  AWidthXMm, AWidthYMm, AXMm: Double): Double;
var
  Fx, Fy, Tx, Ty, V00, V10, V01, V11: Double;
  X0, Y0, X1, Y1: Integer;
begin
  Fx := (AXMm + 0.5 * AWidthXMm) * (ARes.GridNx / AWidthXMm) - 0.5;
  Fy := (0.0 + 0.5 * AWidthYMm) * (ARes.GridNy / AWidthYMm) - 0.5;
  X0 := Floor(Fx);
  Y0 := Floor(Fy);
  Tx := Fx - X0;
  Ty := Fy - Y0;
  if X0 < 0 then begin X0 := 0; Tx := 0.0; end
  else if X0 >= ARes.GridNx - 1 then begin X0 := ARes.GridNx - 1; Tx := 0.0; end;
  if Y0 < 0 then begin Y0 := 0; Ty := 0.0; end
  else if Y0 >= ARes.GridNy - 1 then begin Y0 := ARes.GridNy - 1; Ty := 0.0; end;
  X1 := Min(ARes.GridNx - 1, X0 + 1);
  Y1 := Min(ARes.GridNy - 1, Y0 + 1);

  V00 := ARes.ThicknessAngstrom[Y0 * ARes.GridNx + X0];
  V10 := ARes.ThicknessAngstrom[Y0 * ARes.GridNx + X1];
  V01 := ARes.ThicknessAngstrom[Y1 * ARes.GridNx + X0];
  V11 := ARes.ThicknessAngstrom[Y1 * ARes.GridNx + X1];

  Result := (1.0 - Ty) * ((1.0 - Tx) * V00 + Tx * V10) +
            Ty * ((1.0 - Tx) * V01 + Tx * V11);
end;

procedure TLfpsoBenchmarkV7Tests.WriteProfilm1DProfile(const APath: string;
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
    SB.AppendLine('# Synthetic Profilm 3D 1D radial export');
    SB.AppendLine('X Unit: mm');
    SB.AppendLine('Z Unit: A');
    SB.AppendLine('X(mm),Thickness(A)');
    for I := 0 to High(AXMm) do
      SB.AppendLine(Format('%.6f,%.6f', [AXMm[I], AThickA[I]], InvFS));
    TFile.WriteAllText(APath, SB.ToString, Utf8NoBom);
  finally
    Utf8NoBom.Free;
    SB.Free;
  end;
end;

function TLfpsoBenchmarkV7Tests.FindVoltageTransitionFlow(
  const ASweep: TArray<TBergSweepPoint>; AThresholdV: Double;
  AUpSweep: Boolean): Double;
var
  I: Integer;
  VPrev, VCurr, Frac: Double;
begin
  Result := -1.0;
  if Length(ASweep) < 2 then
    Exit;
  VPrev := ASweep[0].State.DischargeVoltageV;
  for I := 1 to High(ASweep) do
  begin
    VCurr := ASweep[I].State.DischargeVoltageV;
    if AUpSweep and (VPrev > AThresholdV) and (VCurr <= AThresholdV) then
    begin
      Frac := (VPrev - AThresholdV) / Max(1.0e-12, VPrev - VCurr);
      Exit(ASweep[I - 1].FlowSccm + Frac * (ASweep[I].FlowSccm - ASweep[I - 1].FlowSccm));
    end;
    if (not AUpSweep) and (VPrev < AThresholdV) and (VCurr >= AThresholdV) then
    begin
      Frac := (AThresholdV - VPrev) / Max(1.0e-12, VCurr - VPrev);
      Exit(ASweep[I - 1].FlowSccm + Frac * (ASweep[I].FlowSccm - ASweep[I - 1].FlowSccm));
    end;
    VPrev := VCurr;
  end;
end;

function TLfpsoBenchmarkV7Tests.CopyTransportResult(
  const ASrc: TTransportResult): TTransportResult;
var
  I: Integer;
begin
  Result := ASrc;
  Result.SpeciesNames := Copy(ASrc.SpeciesNames);
  Result.SpeciesKinds := Copy(ASrc.SpeciesKinds);
  Result.SpeciesMassesAmu := Copy(ASrc.SpeciesMassesAmu);
  Result.SpeciesChargeSigns := Copy(ASrc.SpeciesChargeSigns);
  Result.ThicknessAngstrom := Copy(ASrc.ThicknessAngstrom);
  Result.MeanEnergyEv := Copy(ASrc.MeanEnergyEv);
  Result.MeanPolarRad := Copy(ASrc.MeanPolarRad);
  Result.DepEnergyPerAtomEv := Copy(ASrc.DepEnergyPerAtomEv);
  Result.PeeningMomentumPStar := Copy(ASrc.PeeningMomentumPStar);
  Result.SubstrateThetaO := Copy(ASrc.SubstrateThetaO);
  Result.SubstrateThetaN := Copy(ASrc.SubstrateThetaN);
  Result.GasTempProfileK := Copy(ASrc.GasTempProfileK);
  Result.BladePackets := Copy(ASrc.BladePackets);
  SetLength(Result.FluxBySpecies, Length(ASrc.FluxBySpecies));
  for I := 0 to High(ASrc.FluxBySpecies) do
    Result.FluxBySpecies[I] := Copy(ASrc.FluxBySpecies[I]);
end;

procedure TLfpsoBenchmarkV7Tests.TestV7SyntheticMultiLiftParameterRecovery;
const
  DS_LIFTS: array[0..3] of Double = (60.0, 60.0, 110.0, 160.0);
  DS_PRESSURES: array[0..3] of Double = (1.5, 12.0, 12.0, 12.0);
  TRUE_R0 = 31.5;
  TRUE_ALPHA = 0.55;
  NUM_PTS = 41;
var
  TempDir, ProfPath: string;
  TruthProj, FitProj, InitProj: TPvdProject;
  SiMat: TMaterialEntry;
  Cfg: TTransportConfig;
  TrRes: TTransportResult;
  XMm, ThickA: TArray<Double>;
  I, K: Integer;
  InitRes, FitRes: TFitChamberResult;
  FittedR0, FittedAlpha, ErrR0, ErrAlpha: Double;
  FoundR0, FoundAlpha: Boolean;
begin
  Assert.IsTrue(FLib.FindBySymbol('Si', SiMat));
  TempDir := TPath.Combine(TPath.GetTempPath, 'pvdcalc_v7_' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(TempDir);
  try
    TruthProj := MakeBaseWProject(24, 24, 100.0);
    TruthProj.Name := 'Benchmark_V7_4in_Si_Glass_Substrate';
    TruthProj.Sources[0].Name := 'DC_B_Si_4in';
    TruthProj.Sources[0].MaterialSymbol := 'Si';
    TruthProj.Sources[0].IonCurrentA := 2.0;
    TruthProj.Sources[0].DischargePowerW := 2.0 * SiMat.MetallicVoltageV;

    FitProj := MakeBaseWProject(24, 24, 100.0);
    FitProj.Name := 'Benchmark_V7_4in_Si_Glass_Substrate';
    FitProj.Sources[0].Name := 'DC_B_Si_4in';
    FitProj.Sources[0].MaterialSymbol := 'Si';
    FitProj.Sources[0].IonCurrentA := 2.0;
    FitProj.Sources[0].DischargePowerW := 2.0 * SiMat.MetallicVoltageV;
    FitProj.Simulation.UseGPU := True;
    FitProj.Simulation.Seed := 42;
    SetLength(FitProj.CalibrationDatasets, 4);

    SetLength(XMm, NUM_PTS);
    SetLength(ThickA, NUM_PTS);
    for K := 0 to NUM_PTS - 1 do
      XMm[K] := -40.0 + 2.0 * K;

    for I := 0 to 3 do
    begin
      Cfg := Default(TTransportConfig);
      Cfg.Geometry := TruthProj.Chamber;
      Cfg.SourceMode := srmSequential;
      SetLength(Cfg.Sources, 1);
      Cfg.Sources[0].Pose := TruthProj.Sources[0].Pose;
      Cfg.Sources[0].Pose.LiftZMm := DS_LIFTS[I];
      Cfg.Sources[0].Material := SiMat;
      Cfg.Sources[0].Racetrack := CreateGaussianRacetrack(50.8, TRUE_R0, 7.0);
      Cfg.Sources[0].IonCurrentA := 2.0;
      Cfg.Sources[0].BergState.DischargeVoltageV := SiMat.MetallicVoltageV;
      Cfg.Sources[0].BergState.EffectiveGammaSEE := SiMat.GammaSEE;
      Cfg.Sources[0].BergState.EffectiveMetalYield := SiMat.MetallicYieldAt500eV;
      Cfg.Sources[0].NegIonYieldOverride := -1.0;
      Cfg.SubstrateMotion := smRotate;
      Cfg.PressureArPa := MTorrToPa(DS_PRESSURES[I]);
      Cfg.GasTempK := 300.0;
      Cfg.RarefactionAlpha := TRUE_ALPHA;
      Cfg.Potential := pmZBL;
      Cfg.ChiMinDeg := 0.5;
      Cfg.GridNx := 24;
      Cfg.GridNy := 24;
      Cfg.NumParticles := 4000000;
      Cfg.DepositionTimeSec := 100.0;
      Cfg.Seed := UInt64(90001 + I);
      Cfg.NumThreads := 0;

      TrRes := RunTransportMC(Cfg);
      for K := 0 to NUM_PTS - 1 do
        ThickA[K] := SampleCenterlineAtX(TrRes, 100.0, 100.0, XMm[K]);

      ProfPath := TPath.Combine(TempDir, Format('si_p%d_d%d.csv',
        [Round(DS_PRESSURES[I] * 10.0), Round(DS_LIFTS[I])]));
      WriteProfilm1DProfile(ProfPath, XMm, ThickA);

      FitProj.CalibrationDatasets[I] := Default(TCalibrationDatasetSpec);
      FitProj.CalibrationDatasets[I].Name := Format('Si_p%.1fmT_d%dmm',
        [DS_PRESSURES[I], Round(DS_LIFTS[I])]);
      FitProj.CalibrationDatasets[I].Kind := cdkProfilmProfile;
      FitProj.CalibrationDatasets[I].Enabled := True;
      FitProj.CalibrationDatasets[I].Weight := 1.0;
      FitProj.CalibrationDatasets[I].FilePath := ProfPath;
      FitProj.CalibrationDatasets[I].LiftZMmOverride := DS_LIFTS[I];
      FitProj.CalibrationDatasets[I].PressureArMTorrOverride := DS_PRESSURES[I];
    end;

    FitProj.Sources[0].RacetrackR0Mm := 24.0;
    FitProj.Gas.RarefactionAlpha := 0.15;

    SetLength(FitProj.FitBounds, 2);
    FitProj.FitBounds[0].Param := fpRacetrackR0;
    FitProj.FitBounds[0].SourceIndex := 0;
    FitProj.FitBounds[0].Enabled := True;
    FitProj.FitBounds[0].MinVal := 20.0;
    FitProj.FitBounds[0].MaxVal := 42.0;
    FitProj.FitBounds[0].InitVal := 24.0;
    FitProj.FitBounds[0].LogScale := False;

    FitProj.FitBounds[1].Param := fpRarefactionAlpha;
    FitProj.FitBounds[1].SourceIndex := 0;
    FitProj.FitBounds[1].Enabled := True;
    FitProj.FitBounds[1].MinVal := 0.05;
    FitProj.FitBounds[1].MaxVal := 0.95;
    FitProj.FitBounds[1].InitVal := 0.15;
    FitProj.FitBounds[1].LogScale := False;

    FitProj.Lfpso.Population := 20;
    FitProj.Lfpso.MaxIterations := 25;
    FitProj.Lfpso.Tolerance := 1.0e-5;
    FitProj.Lfpso.FitParticles := 2000000;
    FitProj.Lfpso.RelSigma := 0.02;
    FitProj.Lfpso.UseConstriction := True;
    FitProj.Lfpso.Shake := True;

    InitProj := FitProj;
    InitProj.FitBounds := Copy(FitProj.FitBounds);
    InitProj.FitBounds[0].MinVal := InitProj.FitBounds[0].InitVal;
    InitProj.FitBounds[0].MaxVal := InitProj.FitBounds[0].InitVal;
    InitProj.FitBounds[1].MinVal := InitProj.FitBounds[1].InitVal;
    InitProj.FitBounds[1].MaxVal := InitProj.FitBounds[1].InitVal;
    InitProj.Lfpso.Population := 1;
    InitProj.Lfpso.MaxIterations := 1;
    InitRes := FitChamberParameters(InitProj, TempDir);

    FitRes := FitChamberParameters(FitProj, TempDir);

    FoundR0 := False;
    FoundAlpha := False;
    FittedR0 := 0.0;
    FittedAlpha := 0.0;
    for I := 0 to High(FitRes.FittedParams) do
    begin
      if FitRes.FittedParams[I].Param = fpRacetrackR0 then
      begin
        FittedR0 := FitRes.FittedParams[I].Value;
        FoundR0 := True;
      end
      else if FitRes.FittedParams[I].Param = fpRarefactionAlpha then
      begin
        FittedAlpha := FitRes.FittedParams[I].Value;
        FoundAlpha := True;
      end;
    end;

    Assert.IsTrue(FoundR0 and FoundAlpha);
    ErrR0 := Abs(FittedR0 - TRUE_R0) / TRUE_R0;
    ErrAlpha := Abs(FittedAlpha - TRUE_ALPHA) / TRUE_ALPHA;
    System.Writeln(Format('  [V7] R0=%.3f (err=%.2f%%) Alpha=%.4f (err=%.2f%%) Chi2: %.3f -> %.5f (iters=%d)',
      [FittedR0, ErrR0 * 100.0, FittedAlpha, ErrAlpha * 100.0,
       InitRes.BestChi2, FitRes.BestChi2, FitRes.IterationsRun]));

    Assert.IsTrue(ErrR0 <= 0.02,
      Format('V7 racetrack_r0 recovery error %.2f%% exceeded 2.0%% (fitted %.3f vs %.3f)',
        [ErrR0 * 100.0, FittedR0, TRUE_R0]));
    Assert.IsTrue(ErrAlpha <= 0.02,
      Format('V7 rarefaction_alpha recovery error %.2f%% exceeded 2.0%% (fitted %.4f vs %.4f)',
        [ErrAlpha * 100.0, FittedAlpha, TRUE_ALPHA]));
    Assert.IsTrue(FitRes.BestChi2 * 20.0 < InitRes.BestChi2,
      Format('V7 BestChi2 (%.5f) did not improve >20x over initial guess (%.3f)',
        [FitRes.BestChi2, InitRes.BestChi2]));
  finally
    if TDirectory.Exists(TempDir) then
      TDirectory.Delete(TempDir, True);
  end;
end;

procedure TLfpsoBenchmarkV7Tests.TestFitChamberBergHysteresis3051Window;
var
  TempDir, HystCsvPath: string;
  SiMat: TMaterialEntry;
  BergIn: TBergInput;
  UpTrue, DownTrue, UpFit, DownFit: TArray<TBergSweepPoint>;
  SB: TStringBuilder;
  InvFS: TFormatSettings;
  Utf8NoBom: TUTF8Encoding;
  Proj: TPvdProject;
  FitRes: TFitChamberResult;
  I: Integer;
  TrueQUp, TrueQDown, FitQUp, FitQDown: Double;
begin
  Assert.IsTrue(FLib.FindBySymbol('Si', SiMat));
  TempDir := TPath.Combine(TPath.GetTempPath, 'pvdcalc_hyst_' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(TempDir);
  InvFS := TFormatSettings.Invariant;
  Utf8NoBom := TUTF8Encoding.Create(False);
  try
    BergIn := Default(TBergInput);
    BergIn.Target := SiMat;
    BergIn.TargetAreaMm2 := Pi * Sqr(50.8);
    BergIn.WallAreaMm2 := 1.0e6;
    BergIn.PumpSpeedLps := 100.0;
    BergIn.IonCurrentA := 1.80;
    BergIn.GasTempK := 300.0;
    BergIn.AlphaTargetO2 := 0.60;
    BergIn.AlphaWallO2 := 0.60;
    BergIn.AlphaTargetN2 := 0.0;
    BergIn.AlphaWallN2 := 0.0;
    BergIn.YieldVoltageExp := 0.45;

    RunBergHysteresisSweep(BergIn, False, 20.0, 40, UpTrue, DownTrue);
    TrueQUp := FindVoltageTransitionFlow(UpTrue, 592.5, True);
    TrueQDown := FindVoltageTransitionFlow(DownTrue, 592.5, False);
    Assert.IsTrue((TrueQUp > 5.0) and (TrueQDown > 0.0) and (TrueQUp > TrueQDown));

    HystCsvPath := TPath.Combine(TempDir, 'si_o2_3051_hyst.csv');
    SB := TStringBuilder.Create;
    try
      SB.AppendLine('direction,flow_sccm,V_discharge_V,I_A');
      for I := 0 to High(UpTrue) do
        SB.AppendLine(Format('up,%.6f,%.4f,%.4f',
          [UpTrue[I].FlowSccm, UpTrue[I].State.DischargeVoltageV, 1.80], InvFS));
      for I := 0 to High(DownTrue) do
        SB.AppendLine(Format('down,%.6f,%.4f,%.4f',
          [DownTrue[I].FlowSccm, DownTrue[I].State.DischargeVoltageV, 1.80], InvFS));
      TFile.WriteAllText(HystCsvPath, SB.ToString, Utf8NoBom);
    finally
      SB.Free;
    end;

    Proj := CreateDefaultAdsProject;
    Proj.Chamber.WallAreaMm2 := 1.0e6;
    Proj.Sources[0].MaterialSymbol := 'Si';
    Proj.Sources[0].Pose.TargetRadiusMm := 50.8;
    Proj.Sources[0].IonCurrentA := 1.80;
    Proj.Gas.PumpSpeedLps := 65.0;
    Proj.Gas.GasTempK := 300.0;
    Proj.Reactive.Enabled := True;
    Proj.Reactive.AlphaTargetO2 := 0.85;
    Proj.Reactive.AlphaWallO2 := 0.60;
    Proj.Reactive.YieldVoltageExp := 0.05;

    SetLength(Proj.CalibrationDatasets, 1);
    Proj.CalibrationDatasets[0] := Default(TCalibrationDatasetSpec);
    Proj.CalibrationDatasets[0].Name := 'Si_O2_3051_window';
    Proj.CalibrationDatasets[0].Kind := cdkReactiveHysteresis;
    Proj.CalibrationDatasets[0].Enabled := True;
    Proj.CalibrationDatasets[0].Weight := 1.0;
    Proj.CalibrationDatasets[0].FilePath := HystCsvPath;
    Proj.CalibrationDatasets[0].GasMfc1 := gcrO2;

    SetLength(Proj.FitBounds, 3);
    Proj.FitBounds[0].Param := fpPumpSpeedLps;
    Proj.FitBounds[0].SourceIndex := 0;
    Proj.FitBounds[0].Enabled := True;
    Proj.FitBounds[0].MinVal := 40.0;
    Proj.FitBounds[0].MaxVal := 180.0;
    Proj.FitBounds[0].InitVal := 65.0;

    Proj.FitBounds[1].Param := fpBergYieldVoltageExp;
    Proj.FitBounds[1].SourceIndex := 0;
    Proj.FitBounds[1].Enabled := True;
    Proj.FitBounds[1].MinVal := 0.0;
    Proj.FitBounds[1].MaxVal := 1.0;
    Proj.FitBounds[1].InitVal := 0.05;

    Proj.FitBounds[2].Param := fpBergAlphaTargetO2;
    Proj.FitBounds[2].SourceIndex := 0;
    Proj.FitBounds[2].Enabled := True;
    Proj.FitBounds[2].MinVal := 0.25;
    Proj.FitBounds[2].MaxVal := 0.95;
    Proj.FitBounds[2].InitVal := 0.85;

    Proj.Lfpso.Population := 24;
    Proj.Lfpso.MaxIterations := 40;
    Proj.Lfpso.Tolerance := 1.0e-4;
    Proj.Lfpso.RelSigma := 0.03;
    Proj.Lfpso.UseConstriction := True;
    Proj.Lfpso.Shake := True;

    FitRes := FitChamberParameters(Proj, TempDir);
    Assert.IsTrue(FitRes.BestChi2 < 0.5,
      Format('Expected BestChi2 < 0.5 for Berg hysteresis fit, got %.4f', [FitRes.BestChi2]));

    BergIn.PumpSpeedLps := FitRes.CalibratedProject.Gas.PumpSpeedLps;
    BergIn.YieldVoltageExp := FitRes.CalibratedProject.Reactive.YieldVoltageExp;
    BergIn.AlphaTargetO2 := FitRes.CalibratedProject.Reactive.AlphaTargetO2;
    RunBergHysteresisSweep(BergIn, False, 20.0, 80, UpFit, DownFit);
    FitQUp := FindVoltageTransitionFlow(UpFit, 592.5, True);
    FitQDown := FindVoltageTransitionFlow(DownFit, 592.5, False);

    Assert.IsTrue(Abs(FitQUp - TrueQUp) / TrueQUp <= 0.05,
      Format('Fitted QUp %.3f sccm differed from %.3f sccm by >5%%', [FitQUp, TrueQUp]));
    Assert.IsTrue(Abs(FitQDown - TrueQDown) / TrueQDown <= 0.05,
      Format('Fitted QDown %.3f sccm differed from %.3f sccm by >5%%', [FitQDown, TrueQDown]));
  finally
    Utf8NoBom.Free;
    if TDirectory.Exists(TempDir) then
      TDirectory.Delete(TempDir, True);
  end;
end;

procedure TLfpsoBenchmarkV7Tests.TestFitChamberRejectsInvertedBounds;
var
  Proj: TPvdProject;
  RaisedInverted, RaisedLogZero: Boolean;
begin
  Proj := CreateDefaultAdsProject;
  SetLength(Proj.FitBounds, 1);
  Proj.FitBounds[0].Param := fpRacetrackR0;
  Proj.FitBounds[0].SourceIndex := 0;
  Proj.FitBounds[0].Enabled := True;
  Proj.FitBounds[0].MinVal := 38.0;
  Proj.FitBounds[0].MaxVal := 22.0;
  Proj.FitBounds[0].InitVal := 30.0;

  RaisedInverted := False;
  try
    FitChamberParameters(Proj, '');
  except
    on E: EInvertedFitRange do
      RaisedInverted := Pos('racetrack_r0', E.Message) > 0;
  end;
  Assert.IsTrue(RaisedInverted, 'FitChamberParameters must raise EInvertedFitRange for MinVal > MaxVal');

  Proj.FitBounds[0].Param := fpSheathNiScale;
  Proj.FitBounds[0].MinVal := 0.0;
  Proj.FitBounds[0].MaxVal := 1.0e16;
  Proj.FitBounds[0].InitVal := 1.0e15;
  Proj.FitBounds[0].LogScale := True;

  RaisedLogZero := False;
  try
    FitChamberParameters(Proj, '');
  except
    on E: EInvertedFitRange do
      RaisedLogZero := Pos('sheath_ni_scale', E.Message) > 0;
  end;
  Assert.IsTrue(RaisedLogZero, 'FitChamberParameters must raise EInvertedFitRange for LogScale with MinVal <= 0');
end;

procedure TLfpsoBenchmarkV7Tests.TestLfpsoGpuFallbackAndRescoreBestOnCpu;
var
  TempDir, ProfPath: string;
  WMat: TMaterialEntry;
  Proj, RescoreProj, HugeChiProj, TermProj: TPvdProject;
  Cfg: TTransportConfig;
  TrRes: TTransportResult;
  XMm, ThickA: TArray<Double>;
  K, TermFlag: Integer;
  FitRes, RescoreRes, HugeRes, TermRes: TFitChamberResult;
begin
  Assert.IsTrue(FLib.FindBySymbol('W', WMat));
  TempDir := TPath.Combine(TPath.GetTempPath, 'pvdcalc_gpufb_' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(TempDir);
  try
    Proj := MakeBaseWProject(25, 25, 80.0);
    Cfg := Default(TTransportConfig);
    Cfg.Geometry := Proj.Chamber;
    Cfg.SourceMode := srmSequential;
    SetLength(Cfg.Sources, 1);
    Cfg.Sources[0].Pose := Proj.Sources[0].Pose;
    Cfg.Sources[0].Material := WMat;
    Cfg.Sources[0].Racetrack := CreateGaussianRacetrack(50.8, 30.0, 7.0);
    Cfg.Sources[0].IonCurrentA := Proj.Sources[0].IonCurrentA;
    Cfg.Sources[0].BergState.DischargeVoltageV := WMat.MetallicVoltageV;
    Cfg.Sources[0].BergState.EffectiveGammaSEE := WMat.GammaSEE;
    Cfg.Sources[0].BergState.EffectiveMetalYield := WMat.MetallicYieldAt500eV;
    Cfg.Sources[0].NegIonYieldOverride := -1.0;
    Cfg.SubstrateMotion := smRotate;
    Cfg.PressureArPa := MTorrToPa(3.0);
    Cfg.GasTempK := 300.0;
    Cfg.RarefactionAlpha := 0.5;
    Cfg.Potential := pmZBL;
    Cfg.ChiMinDeg := 0.5;
    Cfg.GridNx := 25;
    Cfg.GridNy := 25;
    Cfg.NumParticles := 100000;
    Cfg.DepositionTimeSec := 100.0;
    Cfg.Seed := 777;
    Cfg.NumThreads := 0;

    TrRes := RunTransportMC(Cfg);
    SetLength(XMm, 17);
    SetLength(ThickA, 17);
    for K := 0 to 16 do
    begin
      XMm[K] := -32.0 + 4.0 * K;
      ThickA[K] := SampleCenterlineAtX(TrRes, 80.0, 80.0, XMm[K]);
    end;
    ProfPath := TPath.Combine(TempDir, 'gpu_fallback.csv');
    WriteProfilm1DProfile(ProfPath, XMm, ThickA);

    SetLength(Proj.CalibrationDatasets, 1);
    Proj.CalibrationDatasets[0] := Default(TCalibrationDatasetSpec);
    Proj.CalibrationDatasets[0].Name := 'W_gpu_fallback';
    Proj.CalibrationDatasets[0].Kind := cdkProfilmProfile;
    Proj.CalibrationDatasets[0].Enabled := True;
    Proj.CalibrationDatasets[0].Weight := 1.0;
    Proj.CalibrationDatasets[0].FilePath := ProfPath;

    SetLength(Proj.FitBounds, 1);
    Proj.FitBounds[0].Param := fpRacetrackR0;
    Proj.FitBounds[0].SourceIndex := 0;
    Proj.FitBounds[0].Enabled := True;
    Proj.FitBounds[0].MinVal := 22.0;
    Proj.FitBounds[0].MaxVal := 38.0;
    Proj.FitBounds[0].InitVal := 26.0;

    Proj.Simulation.UseGPU := True;
    Proj.Lfpso.Population := 8;
    Proj.Lfpso.MaxIterations := 4;
    Proj.Lfpso.FitParticles := 20000;
    Proj.Lfpso.RelSigma := 0.03;

    TGpuTransportEvaluator.ResetShaders;
    TGpuTransportEvaluator.FailAfter := 2;
    try
      FitRes := FitChamberParameters(Proj, TempDir);
    finally
      TGpuTransportEvaluator.FailAfter := 0;
      TGpuTransportEvaluator.ResetShaders;
    end;

    Assert.AreEqual('CPU', FitRes.DeviceUsed);
    Assert.IsTrue(FitRes.GpuError <> '', 'Expected non-empty GpuError after mid-fit GPU fault');

    RescoreProj := FitRes.CalibratedProject;
    RescoreProj.Simulation.UseGPU := False;
    RescoreProj.FitBounds := Copy(FitRes.CalibratedProject.FitBounds);
    RescoreProj.FitBounds[0].InitVal := FitRes.FittedParams[0].Value;
    RescoreProj.FitBounds[0].MinVal := FitRes.FittedParams[0].Value;
    RescoreProj.FitBounds[0].MaxVal := FitRes.FittedParams[0].Value;
    RescoreProj.Lfpso.Population := 1;
    RescoreProj.Lfpso.MaxIterations := 1;
    RescoreRes := FitChamberParameters(RescoreProj, TempDir);

    Assert.AreEqual(RescoreRes.BestChi2, FitRes.BestChi2, 1.0e-9,
      'BestChi2 must match double-precision CPU rescore of CalibratedProject within 1e-9');

    ProfPath := TPath.Combine(TempDir, 'huge_chi.csv');
    WriteProfilm1DProfile(ProfPath, [0.0, 4.0], [1.0e20, 1.0e20]);
    HugeChiProj := Proj;
    HugeChiProj.Simulation.UseGPU := False;
    HugeChiProj.CalibrationDatasets := Copy(Proj.CalibrationDatasets);
    HugeChiProj.CalibrationDatasets[0].FilePath := ProfPath;
    HugeChiProj.FitBounds := Copy(Proj.FitBounds);
    HugeChiProj.Lfpso.Population := 4;
    HugeChiProj.Lfpso.MaxIterations := 2;
    HugeChiProj.Lfpso.FitParticles := 2000;
    HugeChiProj.Lfpso.RelSigma := 1.0e-18;
    HugeRes := FitChamberParameters(HugeChiProj, TempDir);
    Assert.AreEqual<Integer>(1, Length(HugeRes.FittedParams));
    Assert.IsTrue((HugeRes.BestChi2 > 1.0e30) and (not IsNan(HugeRes.BestChi2)) and
      (not IsInfinite(HugeRes.BestChi2)),
      'Large Chi2 >= 1e30 must evaluate iterations without crashing');

    TermProj := Proj;
    TermProj.Simulation.UseGPU := False;
    TermProj.FitBounds := Copy(Proj.FitBounds);
    TermProj.Lfpso.Population := 4;
    TermProj.Lfpso.MaxIterations := 2;
    TermProj.Lfpso.FitParticles := 2000;
    TermFlag := 1;
    TermRes := FitChamberParameters(TermProj, TempDir, nil, @TermFlag);
    Assert.AreEqual<Integer>(1, Length(TermRes.FittedParams));
    Assert.IsTrue(TermRes.FittedParams[0].Value >= 22.0);
  finally
    if TDirectory.Exists(TempDir) then
      TDirectory.Delete(TempDir, True);
  end;
end;

procedure TLfpsoBenchmarkV7Tests.TestBladeRampNNLSLinearLvfWedge;
const
  PITCH = 0.0025;
  NUM_TARGETS = 25;
var
  Proj: TPvdProject;
  Inp: TBladeRampOptimizeInput;
  Res: TBladeRampOptimizeResult;
  I: Integer;
  XPos, Quantized: Double;
begin
  Proj := CreateDefaultAdsProject;
  Proj.Substrate.Motion := smStatic;
  Proj.Simulation.UseGPU := True;
  Proj.Simulation.NumParticles := 120000;

  Inp := Default(TBladeRampOptimizeInput);
  SetLength(Inp.TargetXMm, NUM_TARGETS);
  SetLength(Inp.TargetThicknessAngstrom, NUM_TARGETS);
  for I := 0 to NUM_TARGETS - 1 do
  begin
    Inp.TargetXMm[I] := -6.0 + 0.5 * I;
    Inp.TargetThicknessAngstrom[I] := 1000.0 + (1500.0 * I) / (NUM_TARGETS - 1);
  end;
  Inp.BladeStartXMm := -7.5;
  Inp.BladeEndXMm := 7.5;
  Inp.NumSegments := 24;
  Inp.MaxSpeedMmPerS := 2.0;
  Inp.MinSpeedMmPerS := 0.0;
  Inp.MaxAccelMmPerS2 := 5.0;
  Inp.StepPitchMm := PITCH;
  Inp.SmoothnessLambda := 0.05;

  Res := OptimizeBladeRampNNLS(Proj, Inp);
  System.Writeln(Format('  [BladeRamp] T=%.2fs RMSE=%.2f A RelRMSE=%.3f%% Vmax=%.4f mm/s Amax=%.4f mm/s2',
    [Res.TotalDurationSec, Res.RmseAngstrom, Res.RelRmsePct,
     Res.MaxSpeedUsedMmPerS, Res.MaxAccelUsedMmPerS2]));

  Assert.AreEqual<Integer>(24, Length(Res.SegmentDwellSec));
  Assert.AreEqual<Integer>(25, Length(Res.Trajectory.TimesSec));
  Assert.AreEqual<Integer>(25, Length(Res.Trajectory.BladePosXMm));
  for I := 0 to High(Res.SegmentDwellSec) do
    Assert.IsTrue(Res.SegmentDwellSec[I] >= 0.0, 'Negative dwell time found');

  for I := 0 to High(Res.Trajectory.BladePosXMm) do
  begin
    XPos := Res.Trajectory.BladePosXMm[I];
    Quantized := Round(XPos / PITCH) * PITCH;
    Assert.AreEqual(Quantized, XPos, 1.0e-9, 'BladePosXMm not quantized to 0.0025 mm');
  end;

  Assert.IsTrue(Res.MaxSpeedUsedMmPerS <= 2.0 + 1.0e-6,
    Format('MaxSpeedUsedMmPerS=%.4f exceeded 2.0', [Res.MaxSpeedUsedMmPerS]));
  Assert.IsTrue(Res.MaxAccelUsedMmPerS2 <= 5.0 + 1.0e-6,
    Format('MaxAccelUsedMmPerS2=%.4f exceeded 5.0', [Res.MaxAccelUsedMmPerS2]));
  Assert.IsTrue(Res.RelRmsePct < 1.5,
    Format('Blade ramp RelRmsePct=%.3f%% exceeded 1.5%%', [Res.RelRmsePct]));
end;

procedure TLfpsoBenchmarkV7Tests.TestBladeRampRejectsRotatingSubstrateAndEnforcesKinematics;
var
  Proj: TPvdProject;
  Inp: TBladeRampOptimizeInput;
  Res: TBladeRampOptimizeResult;
  RaisedRotateErr: Boolean;
  I: Integer;
  DtPrev, DtCurr, DxPrev, DxCurr, VPrev, VCurr, Accel: Double;
begin
  Proj := CreateDefaultAdsProject;
  Proj.Simulation.NumParticles := 60000;

  Inp := Default(TBladeRampOptimizeInput);
  SetLength(Inp.TargetXMm, 25);
  SetLength(Inp.TargetThicknessAngstrom, 25);
  for I := 0 to 24 do
  begin
    Inp.TargetXMm[I] := -6.0 + 0.5 * I;
    if Inp.TargetXMm[I] < 0.0 then
      Inp.TargetThicknessAngstrom[I] := 200.0
    else
      Inp.TargetThicknessAngstrom[I] := 4000.0;
  end;
  Inp.BladeStartXMm := -7.5;
  Inp.BladeEndXMm := 7.5;
  Inp.NumSegments := 48;
  Inp.MaxSpeedMmPerS := 0.5;
  Inp.MinSpeedMmPerS := 0.0;
  Inp.MaxAccelMmPerS2 := 0.5;
  Inp.StepPitchMm := 0.0025;
  Inp.SmoothnessLambda := 0.01;

  Proj.Substrate.Motion := smRotate;
  RaisedRotateErr := False;
  try
    OptimizeBladeRampNNLS(Proj, Inp);
  except
    on E: EPvdOptimizeError do
      RaisedRotateErr := Pos('blade_requires_static_substrate', E.Message) > 0;
  end;
  Assert.IsTrue(RaisedRotateErr,
    'OptimizeBladeRampNNLS must raise EPvdOptimizeError containing blade_requires_static_substrate');

  Proj.Substrate.Motion := smStatic;
  Proj.Simulation.UseGPU := False;
  TGpuTransportEvaluator.FailAfter := 1;
  try
    Res := OptimizeBladeRampNNLS(Proj, Inp);
    Assert.AreEqual<Integer>(1, TGpuTransportEvaluator.FailAfter,
      'OptimizeBladeRampNNLS with UseGPU = False must execute strictly on CPU');
  finally
    TGpuTransportEvaluator.FailAfter := 0;
  end;

  for I := 0 to High(Res.SegmentDwellSec) do
    Assert.IsTrue(Res.SegmentDwellSec[I] >= 0.0, 'Negative dwell time under strict kinematics');

  Assert.IsTrue(Res.MaxSpeedUsedMmPerS <= 0.5 + 1.0e-6);
  Assert.IsTrue(Res.MaxAccelUsedMmPerS2 <= 0.5 + 1.0e-6);

  for I := 1 to High(Res.Trajectory.TimesSec) - 1 do
  begin
    DtPrev := Res.Trajectory.TimesSec[I] - Res.Trajectory.TimesSec[I - 1];
    DtCurr := Res.Trajectory.TimesSec[I + 1] - Res.Trajectory.TimesSec[I];
    DxPrev := Res.Trajectory.BladePosXMm[I] - Res.Trajectory.BladePosXMm[I - 1];
    DxCurr := Res.Trajectory.BladePosXMm[I + 1] - Res.Trajectory.BladePosXMm[I];
    Assert.IsTrue((DtPrev > 0.0) and (DtCurr > 0.0));
    VPrev := DxPrev / DtPrev;
    VCurr := DxCurr / DtCurr;
    Assert.IsTrue(Abs(VPrev) <= 0.5 + 1.0e-6);
    Assert.IsTrue(Abs(VCurr) <= 0.5 + 1.0e-6);
    Accel := Abs(VCurr - VPrev) / (0.5 * (DtPrev + DtCurr));
    Assert.IsTrue(Accel <= 0.5 + 1.0e-6,
      Format('Segment junction %d accel %.4f exceeded 0.5 mm/s^2', [I, Accel]));
  end;
end;

procedure TLfpsoBenchmarkV7Tests.TestOptimizeProcessSetpointsAndIonBiasResputtering;
var
  CuMat: TMaterialEntry;
  Proj, InitProj: TPvdProject;
  Cfg: TTransportConfig;
  TargetTr, ResFloat, ResNeg150, ResPos40: TTransportResult;
  TargetRate, TargetEdep, SumE, MeanThickFloat, MeanThickNeg150, MeanThickPos40, SumBeforePos: Double;
  Controls: TArray<TSetpointControlBound>;
  Targets: TProcessSetpointTargets;
  OptInit, OptRes: TProcessSetpointsOptimizeResult;
  I, S, CellCount: Integer;
begin
  Assert.IsTrue(FLib.FindBySymbol('Cu', CuMat));

  Proj := CreateDefaultAdsProject;
  Proj.Chamber.BladeEnabled := False;
  Proj.Chamber.SubstrateWidthXMm := 60.0;
  Proj.Chamber.SubstrateWidthYMm := 60.0;
  Proj.Chamber.HolderAreaMm2 := 3600.0;
  Proj.Sources[0].MaterialSymbol := 'Cu';
  Proj.Sources[0].Pose.LiftZMm := 95.0;
  Proj.Sources[0].RacetrackR0Mm := 30.0;
  Proj.Sources[0].RacetrackSigmaRMm := 7.0;
  Proj.Sources[0].IonCurrentA := 1.0;
  Proj.Sources[0].DischargePowerW := 430.0;
  Proj.Gas.PressureArMTorr := 2.0;
  Proj.Gas.PressureO2MTorr := 0.0;
  Proj.Gas.PressureN2MTorr := 0.0;
  Proj.Gas.FlowO2Sccm := 0.0;
  Proj.Gas.FlowN2Sccm := 0.0;
  Proj.Reactive.Enabled := False;
  Proj.Substrate.WidthXMm := 60.0;
  Proj.Substrate.WidthYMm := 60.0;
  Proj.Substrate.HolderAreaMm2 := 3600.0;
  Proj.Substrate.IsInsulating := False;
  Proj.Substrate.BiasMode := bmFloating;
  Proj.Substrate.IncludeResputtering := False;
  Proj.Substrate.IncludeIonBiasResputtering := False;
  Proj.MdProbes := nil;
  Proj.BladeTrajectory.TimesSec := nil;
  Proj.BladeTrajectory.BladePosXMm := nil;
  Proj.Simulation.GridNx := 16;
  Proj.Simulation.GridNy := 16;
  Proj.Simulation.NumParticles := 40000;
  Proj.Simulation.DepositionTimeSec := 20.0;
  Proj.Simulation.RecordBladePackets := False;
  Proj.Simulation.UseTimeSlicedBlade := False;

  Cfg := Default(TTransportConfig);
  Cfg.Geometry := Proj.Chamber;
  Cfg.SourceMode := srmSequential;
  SetLength(Cfg.Sources, 1);
  Cfg.Sources[0].Pose := Proj.Sources[0].Pose;
  Cfg.Sources[0].Material := CuMat;
  Cfg.Sources[0].Racetrack := CreateGaussianRacetrack(50.8, 30.0, 7.0);
  Cfg.Sources[0].IonCurrentA := 1.0;
  Cfg.Sources[0].BergState.DischargeVoltageV := CuMat.MetallicVoltageV;
  Cfg.Sources[0].BergState.EffectiveGammaSEE := CuMat.GammaSEE;
  Cfg.Sources[0].BergState.EffectiveMetalYield := CuMat.MetallicYieldAt500eV;
  Cfg.Sources[0].NegIonYieldOverride := -1.0;
  Cfg.SubstrateMotion := smStatic;
  Cfg.PressureArPa := MTorrToPa(2.0);
  Cfg.GasTempK := 300.0;
  Cfg.RarefactionAlpha := 0.5;
  Cfg.Potential := pmZBL;
  Cfg.ChiMinDeg := 0.5;
  Cfg.GridNx := 16;
  Cfg.GridNy := 16;
  Cfg.NumParticles := 40000;
  Cfg.DepositionTimeSec := 20.0;
  Cfg.Seed := 42;
  Cfg.NumThreads := 1;

  TargetTr := RunTransportMC(Cfg);
  CellCount := Length(TargetTr.ThicknessAngstrom);
  TargetRate := 0.0;
  SumE := 0.0;
  for I := 0 to CellCount - 1 do
  begin
    TargetRate := TargetRate + TargetTr.ThicknessAngstrom[I];
    SumE := SumE + TargetTr.DepEnergyPerAtomEv[I];
  end;
  TargetRate := (TargetRate / CellCount) / 20.0;
  TargetEdep := SumE / CellCount;

  Proj.Gas.PressureArMTorr := 5.5;
  Proj.Sources[0].Pose.LiftZMm := 140.0;
  Proj.Lfpso.Population := 14;
  Proj.Lfpso.MaxIterations := 12;
  Proj.Lfpso.FitParticles := 20000;

  SetLength(Controls, 2);
  Controls[0].Control := scPressureArMTorr;
  Controls[0].SourceIndex := 0;
  Controls[0].MinVal := 1.0;
  Controls[0].MaxVal := 6.0;
  Controls[0].InitVal := 5.5;

  Controls[1].Control := scLiftZMm;
  Controls[1].SourceIndex := 0;
  Controls[1].MinVal := 70.0;
  Controls[1].MaxVal := 150.0;
  Controls[1].InitVal := 140.0;

  Targets := Default(TProcessSetpointTargets);
  Targets.HasTargetRate := True;
  Targets.TargetRateAngstromPerS := TargetRate;
  Targets.RateWeight := 1.0;
  Targets.HasTargetDepEnergy := True;
  Targets.TargetDepEnergyEv := TargetEdep;
  Targets.DepEnergyWeight := 1.0;

  InitProj := Proj;
  InitProj.Lfpso.Population := 1;
  InitProj.Lfpso.MaxIterations := 0;
  OptInit := OptimizeProcessSetpoints(InitProj, Controls, Targets);

  OptRes := OptimizeProcessSetpoints(Proj, Controls, Targets);
  Assert.IsTrue(OptRes.BestCost * 10.0 < OptInit.BestCost,
    Format('Expected setpoint BestCost (%.5f) < 0.1 * initial (%.5f)',
      [OptRes.BestCost, OptInit.BestCost]));
  Assert.IsTrue((OptRes.OptimizedProject.Gas.PressureArMTorr >= 1.0) and
                (OptRes.OptimizedProject.Gas.PressureArMTorr <= 6.0));
  Assert.IsTrue((OptRes.OptimizedProject.Sources[0].Pose.LiftZMm >= 70.0) and
                (OptRes.OptimizedProject.Sources[0].Pose.LiftZMm <= 150.0));

  Proj.Substrate.IncludeIonBiasResputtering := True;
  Proj.Substrate.IsInsulating := False;
  Proj.Substrate.HolderAreaMm2 := 100.0;
  Proj.Chamber.WallAreaMm2 := 100000.0;
  Proj.Plasma.NiScale := 1.0e16;
  Proj.Plasma.Vp0V := 15.0;
  Proj.Plasma.ElectronTempEv := 2.5;

  ResFloat := CopyTransportResult(TargetTr);
  Proj.Substrate.BiasMode := bmFloating;
  Proj.Substrate.BiasV := 0.0;
  ApplySheathIonResputteringToMap(Proj, CuMat, 430.0, MTorrToPa(2.0), 0.0, 0.0, ResFloat);

  ResNeg150 := CopyTransportResult(TargetTr);
  Proj.Substrate.BiasMode := bmDC;
  Proj.Substrate.BiasV := -150.0;
  ApplySheathIonResputteringToMap(Proj, CuMat, 430.0, MTorrToPa(2.0), 0.0, 0.0, ResNeg150);

  MeanThickFloat := 0.0;
  MeanThickNeg150 := 0.0;
  for I := 0 to CellCount - 1 do
  begin
    MeanThickFloat := MeanThickFloat + ResFloat.ThicknessAngstrom[I];
    MeanThickNeg150 := MeanThickNeg150 + ResNeg150.ThicknessAngstrom[I];
  end;
  MeanThickFloat := MeanThickFloat / CellCount;
  MeanThickNeg150 := MeanThickNeg150 / CellCount;
  Assert.IsTrue(MeanThickNeg150 < MeanThickFloat,
    Format('Expected -150 V ion bias resputtering (%.3f A) < floating (%.3f A)',
      [MeanThickNeg150, MeanThickFloat]));

  for S := 0 to High(TargetTr.FluxBySpecies) do
    for I := 0 to High(TargetTr.FluxBySpecies[S]) do
      Assert.AreEqual(TargetTr.FluxBySpecies[S][I], ResNeg150.FluxBySpecies[S][I], 1.0e-15,
        'ApplySheathIonResputteringToMap must never modify raw FluxBySpecies exported to LAMMPS');

  ResPos40 := CopyTransportResult(TargetTr);
  Proj.Substrate.BiasMode := bmDC;
  Proj.Substrate.BiasV := 40.0;
  ApplySheathIonResputteringToMap(Proj, CuMat, 430.0, MTorrToPa(2.0), 0.0, 0.0, ResPos40);

  SumBeforePos := 0.0;
  MeanThickPos40 := 0.0;
  for I := 0 to CellCount - 1 do
  begin
    Assert.AreEqual(TargetTr.ThicknessAngstrom[I], ResPos40.ThicknessAngstrom[I], 1.0e-12,
      'Regime 3a positive bias (V_surf > V_p) must leave ThicknessAngstrom unchanged');
    SumBeforePos := SumBeforePos + TargetTr.ThicknessAngstrom[I];
    MeanThickPos40 := MeanThickPos40 + ResPos40.ThicknessAngstrom[I];
  end;
  Assert.AreEqual(SumBeforePos, MeanThickPos40, 1.0e-12);
end;

procedure TLfpsoBenchmarkV7Tests.TestRotateSheathAxisymmetricAndReactiveFluxExclusion;
const
  GRID_N = 16;
  WIDTH_MM = 80.0;
var
  WMat: TMaterialEntry;
  Proj: TPvdProject;
  BaseTr, TrRot, TrZeroON, TrStatic: TTransportResult;
  Ix, Iy, Idx, S: Integer;
  Dx, Xc, Yc, R2, V00: Double;
  SheathIn: TSheathInput;
  ShWithON, ShNoON: TSheathResult;
begin
  Assert.IsTrue(FLib.FindBySymbol('W', WMat));

  Proj := MakeBaseWProject(GRID_N, GRID_N, WIDTH_MM);
  Proj.Sources[0].Pose.CenterXMm := 45.0;
  Proj.Sources[0].Pose.CenterYMm := -25.0;
  Proj.Substrate.IncludeIonBiasResputtering := True;
  Proj.Substrate.IsInsulating := False;
  Proj.Substrate.BiasMode := bmDC;
  Proj.Substrate.BiasV := -150.0;
  Proj.Substrate.HolderAreaMm2 := 100.0;
  Proj.Chamber.WallAreaMm2 := 100000.0;
  Proj.Plasma.NiScale := 1.0e16;
  Proj.Plasma.Vp0V := 15.0;
  Proj.Plasma.ElectronTempEv := 2.5;
  Proj.Plasma.MetalIonFrac := 0.25;

  BaseTr := Default(TTransportResult);
  BaseTr.GridNx := GRID_N;
  BaseTr.GridNy := GRID_N;
  BaseTr.SpeciesNames := ['Ti', 'O', 'N', 'O-'];
  BaseTr.SpeciesKinds := [skTargetNeutral, skTargetNeutral, skTargetNeutral, skNegativeIon];
  SetLength(BaseTr.FluxBySpecies, 4);
  for S := 0 to 3 do
    SetLength(BaseTr.FluxBySpecies[S], GRID_N * GRID_N);
  SetLength(BaseTr.ThicknessAngstrom, GRID_N * GRID_N);
  SetLength(BaseTr.SubstrateThetaO, GRID_N * GRID_N);
  SetLength(BaseTr.SubstrateThetaN, GRID_N * GRID_N);

  Dx := WIDTH_MM / GRID_N;
  for Iy := 0 to GRID_N - 1 do
  begin
    Yc := -0.5 * WIDTH_MM + (Iy + 0.5) * Dx;
    for Ix := 0 to GRID_N - 1 do
    begin
      Xc := -0.5 * WIDTH_MM + (Ix + 0.5) * Dx;
      Idx := Iy * GRID_N + Ix;
      R2 := Xc * Xc + Yc * Yc;
      BaseTr.ThicknessAngstrom[Idx] := 800.0 - 0.05 * R2;
      BaseTr.FluxBySpecies[0][Idx] := 1.0e13;
      BaseTr.FluxBySpecies[1][Idx] := 5.0e14;
      BaseTr.FluxBySpecies[2][Idx] := 3.0e14;
      BaseTr.FluxBySpecies[3][Idx] := 2.0e14;
    end;
  end;

  Assert.AreEqual(1.0e13, ComputeMeanSubstrateMetalFlux(BaseTr), 1.0,
    'ComputeMeanSubstrateMetalFlux must exclude reactive O, N, and O-');

  TrRot := CopyTransportResult(BaseTr);
  Proj.Substrate.Motion := smRotate;
  ApplySheathIonResputteringToMap(Proj, WMat, 690.0, MTorrToPa(2.0), 0.0, 0.0, TrRot);

  Assert.IsTrue(TrRot.ThicknessAngstrom[0] < BaseTr.ThicknessAngstrom[0],
    'Expected ion-bias resputtering to reduce thickness');
  for Iy := 0 to GRID_N - 1 do
    for Ix := 0 to GRID_N - 1 do
    begin
      V00 := TrRot.ThicknessAngstrom[Iy * GRID_N + Ix];
      Assert.AreEqual(V00, TrRot.ThicknessAngstrom[Iy * GRID_N + (GRID_N - 1 - Ix)], 1.0e-12);
      Assert.AreEqual(V00, TrRot.ThicknessAngstrom[(GRID_N - 1 - Iy) * GRID_N + Ix], 1.0e-12);
      Assert.AreEqual(V00, TrRot.ThicknessAngstrom[Ix * GRID_N + Iy], 1.0e-12);
    end;

  TrZeroON := CopyTransportResult(BaseTr);
  for Idx := 0 to GRID_N * GRID_N - 1 do
  begin
    TrZeroON.FluxBySpecies[1][Idx] := 0.0;
    TrZeroON.FluxBySpecies[2][Idx] := 0.0;
    TrZeroON.FluxBySpecies[3][Idx] := 0.0;
  end;
  Assert.AreEqual(ComputeMeanSubstrateMetalFlux(TrZeroON), ComputeMeanSubstrateMetalFlux(BaseTr), 1.0);

  SheathIn := Default(TSheathInput);
  SheathIn.BiasMode := bmDC;
  SheathIn.BiasV := -150.0;
  SheathIn.HolderAreaMm2 := 100.0;
  SheathIn.WallAreaMm2 := 100000.0;
  SheathIn.PlasmaVp0V := 15.0;
  SheathIn.ElectronTempEv := 2.5;
  SheathIn.NiScale := 1.0e16;
  SheathIn.MetalIonFrac := 0.25;
  SheathIn.PressureArPa := MTorrToPa(2.0);
  SheathIn.GasTempK := 300.0;
  SheathIn.DischargePowerW := 690.0;
  SheathIn.LiftDMm := 110.0;
  SheathIn.TargetMassAmu := WMat.MassAmu;

  ShWithON := SolveBipolarSheath(SheathIn, ComputeMeanSubstrateMetalFlux(BaseTr), 42);
  ShNoON := SolveBipolarSheath(SheathIn, ComputeMeanSubstrateMetalFlux(TrZeroON), 42);
  Assert.AreEqual(ShNoON.IonToNeutralRatio, ShWithON.IonToNeutralRatio, 1.0e-12,
    'Sheath IonToNeutralRatio must not be diluted by reactive O/N fluxes');

  ApplySheathIonResputteringToMap(Proj, WMat, 690.0, MTorrToPa(2.0), 0.0, 0.0, TrZeroON);
  Assert.AreEqual(TrZeroON.ThicknessAngstrom[0], TrRot.ThicknessAngstrom[0], 1.0e-12);

  TrStatic := CopyTransportResult(BaseTr);
  Proj.Substrate.Motion := smStatic;
  ApplySheathIonResputteringToMap(Proj, WMat, 690.0, MTorrToPa(2.0), 0.0, 0.0, TrStatic);
  Assert.IsTrue(Abs(TrStatic.ThicknessAngstrom[0] - TrStatic.ThicknessAngstrom[GRID_N * GRID_N - 1]) > 1.0e-3,
    'Off-axis smStatic resputtering should remain asymmetric');
end;

procedure TLfpsoBenchmarkV7Tests.TestCalibrationGasPrecedenceAndCosputterSourceIndex;
var
  TempDir, HystCsvPath, O2LogPath, ProfPath: string;
  SiMat, WMat: TMaterialEntry;
  BergIn: TBergInput;
  BergSt: TBergState;
  UpTrue, DownTrue: TArray<TBergSweepPoint>;
  SB: TStringBuilder;
  InvFS: TFormatSettings;
  Utf8NoBom: TUTF8Encoding;
  Proj, CoProj: TPvdProject;
  FitRes: TFitChamberResult;
  I: Integer;
begin
  Assert.IsTrue(FLib.FindBySymbol('Si', SiMat));
  Assert.IsTrue(FLib.FindBySymbol('W', WMat));

  TempDir := TPath.Combine(TPath.GetTempPath, 'pvdcalc_gas_cosput_' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(TempDir);
  InvFS := TFormatSettings.Invariant;
  Utf8NoBom := TUTF8Encoding.Create(False);
  try
    BergIn := Default(TBergInput);
    BergIn.Target := SiMat;
    BergIn.TargetAreaMm2 := Pi * Sqr(50.8);
    BergIn.WallAreaMm2 := 1.0e6;
    BergIn.PumpSpeedLps := 100.0;
    BergIn.IonCurrentA := 1.80;
    BergIn.GasTempK := 300.0;
    BergIn.AlphaTargetO2 := 0.60;
    BergIn.AlphaWallO2 := 0.60;
    BergIn.AlphaTargetN2 := 0.05;
    BergIn.AlphaWallN2 := 0.05;
    BergIn.YieldVoltageExp := 0.45;

    RunBergHysteresisSweep(BergIn, False, 20.0, 25, UpTrue, DownTrue);
    HystCsvPath := TPath.Combine(TempDir, 'si_hyst_nogascol.csv');
    SB := TStringBuilder.Create;
    try
      SB.AppendLine('direction,flow_sccm,V_discharge_V,I_A');
      for I := 0 to High(UpTrue) do
        SB.AppendLine(Format('up,%.6f,%.4f,%.4f',
          [UpTrue[I].FlowSccm, UpTrue[I].State.DischargeVoltageV, 1.80], InvFS));
      for I := 0 to High(DownTrue) do
        SB.AppendLine(Format('down,%.6f,%.4f,%.4f',
          [DownTrue[I].FlowSccm, DownTrue[I].State.DischargeVoltageV, 1.80], InvFS));
      TFile.WriteAllText(HystCsvPath, SB.ToString, Utf8NoBom);
    finally
      SB.Free;
    end;

    Proj := CreateDefaultAdsProject;
    Proj.Chamber.WallAreaMm2 := 1.0e6;
    Proj.Sources[0].MaterialSymbol := 'Si';
    Proj.Sources[0].Pose.TargetRadiusMm := 50.8;
    Proj.Sources[0].IonCurrentA := 1.80;
    Proj.Gas.PumpSpeedLps := 100.0;
    Proj.Gas.GasTempK := 300.0;
    Proj.Gas.FlowO2Sccm := 0.0;
    Proj.Gas.FlowN2Sccm := 15.0;
    Proj.Reactive.Enabled := True;
    Proj.Reactive.InitThetaO := 0.0;
    Proj.Reactive.InitThetaN := 0.0;
    Proj.Reactive.AlphaTargetO2 := 0.60;
    Proj.Reactive.AlphaWallO2 := 0.60;
    Proj.Reactive.AlphaTargetN2 := 0.05;
    Proj.Reactive.AlphaWallN2 := 0.05;
    Proj.Reactive.YieldVoltageExp := 0.45;

    SetLength(Proj.CalibrationDatasets, 1);
    Proj.CalibrationDatasets[0] := Default(TCalibrationDatasetSpec);
    Proj.CalibrationDatasets[0].Name := 'explicit_o2_over_n2_base';
    Proj.CalibrationDatasets[0].Kind := cdkReactiveHysteresis;
    Proj.CalibrationDatasets[0].Enabled := True;
    Proj.CalibrationDatasets[0].Weight := 1.0;
    Proj.CalibrationDatasets[0].FilePath := HystCsvPath;
    Proj.CalibrationDatasets[0].GasMfc1 := gcrO2;
    Proj.CalibrationDatasets[0].GasMfc4 := gcrNone;

    SetLength(Proj.FitBounds, 1);
    Proj.FitBounds[0].Param := fpBergAlphaTargetO2;
    Proj.FitBounds[0].SourceIndex := 0;
    Proj.FitBounds[0].Enabled := True;
    Proj.FitBounds[0].MinVal := 0.60;
    Proj.FitBounds[0].MaxVal := 0.60;
    Proj.FitBounds[0].InitVal := 0.60;

    Proj.Lfpso.Population := 1;
    Proj.Lfpso.MaxIterations := 1;
    Proj.Lfpso.RelSigma := 0.03;

    FitRes := FitChamberParameters(Proj, TempDir);
    Assert.IsTrue(FitRes.BestChi2 < 0.05,
      Format('Explicit GasMfc1=gcrO2 must override base FlowN2Sccm>0 (got BestChi2=%.4f)', [FitRes.BestChi2]));

    BergIn.FlowO2Sccm := 10.0;
    BergIn.FlowN2Sccm := 0.0;
    BergSt := SolveBergSteadyState(BergIn, 0.0, 0.0);

    O2LogPath := TPath.Combine(TempDir, 'si_o2_run.tsv');
    SB := TStringBuilder.Create;
    try
      SB.AppendLine('Time'#9'Elapsed'#9'S_pm'#9'S_KCM91'#9'S_G500#1'#9'MFC_N21'#9'MFC_Ar1'#9'MFC_Ar2'#9'MFC_N22'#9'PSU_DC4001A_V'#9'PSU_DC4001A_I'#9'PSU_G3F_B_V'#9'PSU_G3F_B_I'#9'PSU_G3F_C_V'#9'PSU_G3F_C_I');
      SB.AppendLine('HH:mm:ss'#9's'#9'Torr'#9'C'#9'mTorr'#9'sccm'#9'sccm'#9'sccm'#9'sccm'#9'V'#9'A'#9'V'#9'A'#9'V'#9'A');
      SB.AppendLine(Format('10:00:00'#9'0.0'#9'1.0E-6'#9'25.0'#9'3.0'#9'10.0'#9'40.0'#9'0.0'#9'0.0'#9'%.4f'#9'1800.0'#9'0'#9'0'#9'0'#9'0', [BergSt.DischargeVoltageV], InvFS));
      SB.AppendLine(Format('10:00:05'#9'5.0'#9'1.0E-6'#9'25.0'#9'3.0'#9'10.0'#9'40.0'#9'0.0'#9'0.0'#9'%.4f'#9'1800.0'#9'0'#9'0'#9'0'#9'0', [BergSt.DischargeVoltageV], InvFS));
      SB.AppendLine(Format('10:00:10'#9'10.0'#9'1.0E-6'#9'25.0'#9'3.0'#9'10.0'#9'40.0'#9'0.0'#9'0.0'#9'%.4f'#9'1800.0'#9'0'#9'0'#9'0'#9'0', [BergSt.DischargeVoltageV], InvFS));
      TFile.WriteAllText(O2LogPath, SB.ToString, Utf8NoBom);
    finally
      SB.Free;
    end;

    Proj.CalibrationDatasets[0].GasMfc1 := gcrAuto;
    Proj.CalibrationDatasets[0].GasMfc4 := gcrAuto;
    Proj.CalibrationDatasets[0].TelemetryLogPath := O2LogPath;
    FitRes := FitChamberParameters(Proj, TempDir);
    Assert.IsTrue(FitRes.BestChi2 < 0.05,
      Format('Parsed O2 telemetry must override base FlowN2Sccm>0 (got BestChi2=%.4f)', [FitRes.BestChi2]));

    WriteProfilm1DProfile(TPath.Combine(TempDir, 'dummy_prof.csv'), [-10.0, 0.0, 10.0], [100.0, 100.0, 100.0]);
    ProfPath := TPath.Combine(TempDir, 'dummy_prof.csv');

    CoProj := Proj;
    CoProj.SourceMode := srmCosputter;
    SetLength(CoProj.Sources, 2);
    CoProj.Sources[0] := Proj.Sources[0];
    CoProj.Sources[0].Name := 'DC_B_W';
    CoProj.Sources[0].MaterialSymbol := 'W';
    CoProj.Sources[0].Pose.CenterXMm := -30.0;
    CoProj.Sources[0].Pose.LiftZMm := 60.0;
    CoProj.Sources[0].Pose.TargetRadiusMm := 25.4;
    CoProj.Sources[0].IonCurrentA := 0.30;
    CoProj.Sources[0].DischargePowerW := 140.0;

    CoProj.Sources[1] := Proj.Sources[0];
    CoProj.Sources[1].Name := 'DC_B_Si';
    CoProj.Sources[1].MaterialSymbol := 'Si';
    CoProj.Sources[1].Pose.CenterXMm := 30.0;
    CoProj.Sources[1].Pose.LiftZMm := 110.0;
    CoProj.Sources[1].Pose.TargetRadiusMm := 50.8;
    CoProj.Sources[1].IonCurrentA := 1.80;
    CoProj.Sources[1].DischargePowerW := 900.0;

    CoProj.Gas.FlowO2Sccm := 0.0;
    CoProj.Gas.FlowN2Sccm := 0.0;
    CoProj.Substrate.IncludeIonBiasResputtering := True;
    CoProj.Substrate.IsInsulating := False;
    CoProj.Substrate.BiasMode := bmDC;
    CoProj.Substrate.BiasV := -120.0;
    CoProj.Lfpso.FitParticles := 5000;

    SetLength(CoProj.CalibrationDatasets, 3);
    CoProj.CalibrationDatasets[0] := Default(TCalibrationDatasetSpec);
    CoProj.CalibrationDatasets[0].Name := 'cosputter_si_hyst';
    CoProj.CalibrationDatasets[0].Kind := cdkReactiveHysteresis;
    CoProj.CalibrationDatasets[0].Enabled := True;
    CoProj.CalibrationDatasets[0].Weight := 1.0;
    CoProj.CalibrationDatasets[0].FilePath := HystCsvPath;
    CoProj.CalibrationDatasets[0].TargetLayerMaterial := 'Si';
    CoProj.CalibrationDatasets[0].GasMfc1 := gcrO2;

    CoProj.CalibrationDatasets[1] := Default(TCalibrationDatasetSpec);
    CoProj.CalibrationDatasets[1].Name := 'cosputter_si_telemetry';
    CoProj.CalibrationDatasets[1].Kind := cdkTelemetryRun;
    CoProj.CalibrationDatasets[1].Enabled := True;
    CoProj.CalibrationDatasets[1].Weight := 1.0;
    CoProj.CalibrationDatasets[1].FilePath := O2LogPath;
    CoProj.CalibrationDatasets[1].TargetLayerMaterial := 'Si';
    CoProj.CalibrationDatasets[1].GasMfc1 := gcrO2;

    CoProj.CalibrationDatasets[2] := Default(TCalibrationDatasetSpec);
    CoProj.CalibrationDatasets[2].Name := 'cosputter_si_profilm';
    CoProj.CalibrationDatasets[2].Kind := cdkProfilmProfile;
    CoProj.CalibrationDatasets[2].Enabled := True;
    CoProj.CalibrationDatasets[2].Weight := 0.01;
    CoProj.CalibrationDatasets[2].FilePath := ProfPath;
    CoProj.CalibrationDatasets[2].TargetLayerMaterial := 'Si';

    FitRes := FitChamberParameters(CoProj, TempDir);
    Assert.AreEqual<Integer>(3, Length(FitRes.DatasetResiduals));
    Assert.IsTrue(FitRes.DatasetResiduals[0].RelRmsePct < 1.0,
      Format('Cosputter hysteresis must resolve Source 1 (Si), got RelRmsePct=%.3f%%',
        [FitRes.DatasetResiduals[0].RelRmsePct]));
    Assert.IsTrue(FitRes.DatasetResiduals[1].RelRmsePct < 1.0,
      Format('Cosputter telemetry run must resolve Source 1 (Si), got RelRmsePct=%.3f%%',
        [FitRes.DatasetResiduals[1].RelRmsePct]));
  finally
    Utf8NoBom.Free;
    if TDirectory.Exists(TempDir) then
      TDirectory.Delete(TempDir, True);
  end;
end;

procedure TLfpsoBenchmarkV7Tests.TestOptimizeProcessSetpointsPowerCurrentCouplingAndSequentialWB4C;
var
  Proj, InitProj: TPvdProject;
  Controls: TArray<TSetpointControlBound>;
  Targets: TProcessSetpointTargets;
  OptInit, OptRes: TProcessSetpointsOptimizeResult;
  VeffW, VeffB4C, RatioW, RatioB4C: Double;
begin
  Proj := LoadProjectFromFile(TPath.Combine(ResolveDataDemosDir, '03_w_b4c_xray_mirror_sequential.pvdx'));
  VeffW := Proj.Sources[0].DischargePowerW / Proj.Sources[0].IonCurrentA;
  VeffB4C := Proj.Sources[1].DischargePowerW / Proj.Sources[1].IonCurrentA;

  Proj.Lfpso.Population := 10;
  Proj.Lfpso.MaxIterations := 6;
  Proj.Lfpso.FitParticles := 15000;
  Proj.Simulation.NumThreads := 1;
  Proj.Simulation.UseGPU := False;

  Targets := Default(TProcessSetpointTargets);
  Targets.HasTargetRate := True;
  Targets.TargetRateAngstromPerS := 3.0;
  Targets.RateWeight := 1.0;
  Targets.HasMaxNonUniformity := True;
  Targets.MaxNonUniformityPct := 10.0;
  Targets.UniformityWeight := 0.5;

  SetLength(Controls, 2);
  Controls[0].Control := scDischargePowerW;
  Controls[0].SourceIndex := 0;
  Controls[0].MinVal := 36.0;
  Controls[0].MaxVal := 225.0;
  Controls[0].InitVal := Proj.Sources[0].DischargePowerW;

  Controls[1].Control := scDischargePowerW;
  Controls[1].SourceIndex := 1;
  Controls[1].MinVal := 120.0;
  Controls[1].MaxVal := 750.0;
  Controls[1].InitVal := Proj.Sources[1].DischargePowerW;

  InitProj := Proj;
  InitProj.Lfpso.Population := 1;
  InitProj.Lfpso.MaxIterations := 0;
  OptInit := OptimizeProcessSetpoints(InitProj, Controls, Targets);
  OptRes := OptimizeProcessSetpoints(Proj, Controls, Targets);

  Assert.IsTrue(OptRes.BestCost < OptInit.BestCost,
    Format('Power-controlled W/B4C BestCost (%.5f) must beat initial (%.5f)',
      [OptRes.BestCost, OptInit.BestCost]));
  RatioW := OptRes.OptimizedProject.Sources[0].DischargePowerW /
    OptRes.OptimizedProject.Sources[0].IonCurrentA;
  RatioB4C := OptRes.OptimizedProject.Sources[1].DischargePowerW /
    OptRes.OptimizedProject.Sources[1].IonCurrentA;
  Assert.IsTrue(Abs(RatioW - VeffW) <= 1.0,
    Format('W P/I (%.2f V) must match base Veff (%.2f V)', [RatioW, VeffW]));
  Assert.IsTrue(Abs(RatioB4C - VeffB4C) <= 1.0,
    Format('B4C P/I (%.2f V) must match base Veff (%.2f V)', [RatioB4C, VeffB4C]));
  Assert.IsTrue(Abs(OptRes.OptimizedProject.Sources[0].IonCurrentA - Proj.Sources[0].IonCurrentA) > 1.0e-3,
    'W IonCurrentA must change when discharge_power_W is optimized');
  Assert.IsTrue(Abs(OptRes.OptimizedProject.Sources[1].IonCurrentA - Proj.Sources[1].IonCurrentA) > 1.0e-3,
    'B4C IonCurrentA must change when discharge_power_W is optimized');

  Targets.HasMaxNonUniformity := False;
  Controls[0].Control := scIonCurrentA;
  Controls[0].SourceIndex := 0;
  Controls[0].MinVal := 0.08;
  Controls[0].MaxVal := 0.50;
  Controls[0].InitVal := Proj.Sources[0].IonCurrentA;

  Controls[1].Control := scIonCurrentA;
  Controls[1].SourceIndex := 1;
  Controls[1].MinVal := 0.22;
  Controls[1].MaxVal := 1.38;
  Controls[1].InitVal := Proj.Sources[1].IonCurrentA;

  OptRes := OptimizeProcessSetpoints(Proj, Controls, Targets);
  RatioW := OptRes.OptimizedProject.Sources[0].DischargePowerW /
    OptRes.OptimizedProject.Sources[0].IonCurrentA;
  RatioB4C := OptRes.OptimizedProject.Sources[1].DischargePowerW /
    OptRes.OptimizedProject.Sources[1].IonCurrentA;
  Assert.IsTrue(Abs(RatioW - VeffW) <= 1.0,
    Format('Current-controlled W P/I (%.2f V) must match base Veff (%.2f V)', [RatioW, VeffW]));
  Assert.IsTrue(Abs(RatioB4C - VeffB4C) <= 1.0,
    Format('Current-controlled B4C P/I (%.2f V) must match base Veff (%.2f V)', [RatioB4C, VeffB4C]));
  Assert.IsTrue(Abs(OptRes.OptimizedProject.Sources[0].DischargePowerW - Proj.Sources[0].DischargePowerW) > 0.5,
    'W DischargePowerW must change when ion_current_A is optimized');
  Assert.IsTrue(Abs(OptRes.OptimizedProject.Sources[1].DischargePowerW - Proj.Sources[1].DischargePowerW) > 0.5,
    'B4C DischargePowerW must change when ion_current_A is optimized');

  Targets.HasTargetSource := False;
  Targets.TargetSourceIndex := -1;
  SetLength(Controls, 1);
  Controls[0].Control := scLiftZMm;
  Controls[0].SourceIndex := -1;
  Controls[0].MinVal := 65.0;
  Controls[0].MaxVal := 180.0;
  Controls[0].InitVal := 100.0;

  OptRes := OptimizeProcessSetpoints(Proj, Controls, Targets);
  Assert.IsTrue(Abs(OptRes.OptimizedProject.Sources[0].Pose.LiftZMm -
                    OptRes.OptimizedProject.Sources[1].Pose.LiftZMm) < 1.0e-9,
    'Shared lift_z_mm (SourceIndex=-1) must apply the same distance to all sources');
  Assert.IsTrue((OptRes.OptimizedProject.Sources[0].Pose.LiftZMm >= 65.0) and
                (OptRes.OptimizedProject.Sources[0].Pose.LiftZMm <= 180.0),
    'Shared lift_z_mm must stay within bounds');

  Targets.HasTargetSource := True;
  Targets.TargetSourceIndex := 1;
  SetLength(Controls, 2);
  Controls[0].Control := scLiftZMm;
  Controls[0].SourceIndex := 1;
  Controls[0].MinVal := 65.0;
  Controls[0].MaxVal := 180.0;
  Controls[0].InitVal := Proj.Sources[1].Pose.LiftZMm;
  Controls[1].Control := scDischargePowerW;
  Controls[1].SourceIndex := 1;
  Controls[1].MinVal := 120.0;
  Controls[1].MaxVal := 750.0;
  Controls[1].InitVal := Proj.Sources[1].DischargePowerW;

  OptRes := OptimizeProcessSetpoints(Proj, Controls, Targets);
  Assert.AreEqual(Proj.Sources[0].Pose.LiftZMm, OptRes.OptimizedProject.Sources[0].Pose.LiftZMm, 1.0e-12,
    'Single-target B4C optimization must leave W LiftZMm unchanged');
  Assert.AreEqual(Proj.Sources[0].DischargePowerW, OptRes.OptimizedProject.Sources[0].DischargePowerW, 1.0e-12,
    'Single-target B4C optimization must leave W DischargePowerW unchanged');
  Assert.AreEqual(Proj.Sources[0].IonCurrentA, OptRes.OptimizedProject.Sources[0].IonCurrentA, 1.0e-12,
    'Single-target B4C optimization must leave W IonCurrentA unchanged');
  RatioB4C := OptRes.OptimizedProject.Sources[1].DischargePowerW /
    OptRes.OptimizedProject.Sources[1].IonCurrentA;
  Assert.IsTrue(Abs(RatioB4C - VeffB4C) <= 1.0,
    Format('Single-target B4C P/I (%.2f V) must match base Veff (%.2f V)', [RatioB4C, VeffB4C]));
  Assert.IsTrue((Abs(OptRes.OptimizedProject.Sources[1].Pose.LiftZMm - Proj.Sources[1].Pose.LiftZMm) > 1.0e-3) or
                (Abs(OptRes.OptimizedProject.Sources[1].DischargePowerW - Proj.Sources[1].DischargePowerW) > 0.5),
    'Single-target B4C optimization must adjust B4C setpoints');
end;

procedure TLfpsoBenchmarkV7Tests.TestSmoothNonUniformityAndMultilayerXrcxRatePairing;
const
  NX = 12;
  NY = 12;
var
  CleanMap, NoisyMap: TArray<Double>;
  Ix, Iy: Integer;
  Xn, Yn, Val, ExactMin, ExactMax, ExactSum, ExactNonUnif, SmoothClean, RawNoisy, SmoothNoisy: Double;
  MinRaw, MaxRaw, SumRaw, U1, U2, Gauss: Double;
  Rng: TXoshiro256;
  TempDir, XrcxPath, DscPath: string;
  Utf8NoBom: TUTF8Encoding;
  Proj: TPvdProject;
  WMat: TMaterialEntry;
  Cfg: TTransportConfig;
  TrRes: TTransportResult;
  TrueCenterThickA, PeriodThickA: Double;
  FitRes: TFitChamberResult;
begin
  SetLength(CleanMap, NX * NY);
  SetLength(NoisyMap, NX * NY);
  ExactMin := 1.0e30;
  ExactMax := 0.0;
  ExactSum := 0.0;
  MinRaw := 1.0e30;
  MaxRaw := 0.0;
  SumRaw := 0.0;
  Rng.Seed(99123);

  for Iy := 0 to NY - 1 do
  begin
    Yn := (-25.0 + (Iy + 0.5) * (50.0 / NY)) / 25.0;
    for Ix := 0 to NX - 1 do
    begin
      Xn := (-25.0 + (Ix + 0.5) * (50.0 / NX)) / 25.0;
      Val := 100.0 * (1.0 - 0.1 * (Xn * Xn + Yn * Yn));
      CleanMap[Iy * NX + Ix] := Val;
      ExactSum := ExactSum + Val;
      if Val < ExactMin then ExactMin := Val;
      if Val > ExactMax then ExactMax := Val;

      U1 := Max(1.0e-12, Rng.NextDouble);
      U2 := Rng.NextDouble;
      Gauss := Sqrt(-2.0 * Ln(U1)) * Cos(2.0 * Pi * U2);
      Val := Max(1.0, 100.0 * (1.0 + 0.10 * Gauss));
      NoisyMap[Iy * NX + Ix] := Val;
      SumRaw := SumRaw + Val;
      if Val < MinRaw then MinRaw := Val;
      if Val > MaxRaw then MaxRaw := Val;
    end;
  end;

  ExactNonUnif := 100.0 * (ExactMax - ExactMin) / (2.0 * (ExactSum / (NX * NY)));
  SmoothClean := ComputeSmoothNonUniformityPct(CleanMap, NX, NY, 50.0, 50.0, False);
  Assert.AreEqual(ExactNonUnif, SmoothClean, 1.0e-3,
    'Smooth non-uniformity must match exact analytic quadratic profile');

  RawNoisy := 100.0 * (MaxRaw - MinRaw) / (2.0 * (SumRaw / (NX * NY)));
  SmoothNoisy := ComputeSmoothNonUniformityPct(NoisyMap, NX, NY, 50.0, 50.0, False);
  Assert.IsTrue(RawNoisy > 18.0);
  Assert.IsTrue(SmoothNoisy < 5.0,
    Format('Smooth non-uniformity %.2f%% must suppress MC shot noise (raw %.2f%%)',
      [SmoothNoisy, RawNoisy]));

  TempDir := TPath.Combine(TPath.GetTempPath, 'PVDCalcMultilayerXrcx_' + TGuid.NewGuid.ToString);
  TDirectory.CreateDirectory(TempDir);
  Utf8NoBom := TUTF8Encoding.Create(False);
  try
    Assert.IsTrue(FLib.FindBySymbol('W', WMat));
    Proj := MakeBaseWProject(16, 16, 60.0);
    Proj.Simulation.DepositionTimeSec := 200.0;
    Proj.Simulation.UseGPU := False;
    Proj.Lfpso.Population := 4;
    Proj.Lfpso.MaxIterations := 1;
    Proj.Lfpso.FitParticles := 8000;
    Proj.Lfpso.RelSigma := 0.05;

    Cfg := Default(TTransportConfig);
    Cfg.Geometry := Proj.Chamber;
    Cfg.SourceMode := srmSequential;
    SetLength(Cfg.Sources, 1);
    Cfg.Sources[0].Pose := Proj.Sources[0].Pose;
    Cfg.Sources[0].Material := WMat;
    Cfg.Sources[0].Racetrack := CreateGaussianRacetrack(50.8, 30.0, 7.0);
    Cfg.Sources[0].IonCurrentA := Proj.Sources[0].IonCurrentA;
    Cfg.Sources[0].BergState.DischargeVoltageV := WMat.MetallicVoltageV;
    Cfg.Sources[0].BergState.EffectiveGammaSEE := WMat.GammaSEE;
    Cfg.Sources[0].BergState.EffectiveMetalYield := WMat.MetallicYieldAt500eV;
    Cfg.Sources[0].NegIonYieldOverride := -1.0;
    Cfg.SubstrateMotion := smRotate;
    Cfg.PressureArPa := MTorrToPa(Proj.Gas.PressureArMTorr);
    Cfg.GasTempK := 300.0;
    Cfg.RarefactionAlpha := Proj.Gas.RarefactionAlpha;
    Cfg.Potential := pmZBL;
    Cfg.ChiMinDeg := 1.0;
    Cfg.GridNx := 16;
    Cfg.GridNy := 16;
    Cfg.NumParticles := 20000;
    Cfg.DepositionTimeSec := 200.0;
    Cfg.Seed := 42;
    TrRes := RunTransportMC(Cfg);
    TrueCenterThickA := SampleCenterlineAtX(TrRes, 60.0, 60.0, 0.0);
    PeriodThickA := TrueCenterThickA / 20.0;

    XrcxPath := TPath.Combine(TempDir, 'wb4c_n20.xrcx');
    TFile.WriteAllText(XrcxPath,
      Format('{"chiSquared":1.0,"structure":{"stacks":[{"name":"ML","repetitions":20,"layers":[' +
        '{"material":"W","thickness":{"value":%.4f},"roughness":{"value":2.0},"density":{"value":19.0}},' +
        '{"material":"B4C","thickness":{"value":35.0},"roughness":{"value":2.0},"density":{"value":2.5}}' +
        ']}],"substrate":{"material":"Si"}}}', [PeriodThickA], TFormatSettings.Invariant), Utf8NoBom);

    DscPath := TPath.Combine(TempDir, 'wb4c_n20.dsc');
    TFile.WriteAllText(DscPath,
      'var P 3.0' + sLineBreak +
      'var StageHeight 110' + sLineBreak +
      'var timeW 10' + sLineBreak +
      'var timeB4C 25' + sLineBreak +
      'start' + sLineBreak +
      '  loop 20' + sLineBreak +
      '    deposit W timeW Home' + sLineBreak +
      '    deposit B4C timeB4C Home' + sLineBreak +
      '  endloop' + sLineBreak +
      'finish' + sLineBreak, Utf8NoBom);

    SetLength(Proj.CalibrationDatasets, 1);
    Proj.CalibrationDatasets[0] := Default(TCalibrationDatasetSpec);
    Proj.CalibrationDatasets[0].Name := 'W_N20_rate';
    Proj.CalibrationDatasets[0].Kind := cdkXrcxRatePoint;
    Proj.CalibrationDatasets[0].Enabled := True;
    Proj.CalibrationDatasets[0].Weight := 1.0;
    Proj.CalibrationDatasets[0].FilePath := XrcxPath;
    Proj.CalibrationDatasets[0].RecipePath := DscPath;
    Proj.CalibrationDatasets[0].TargetLayerMaterial := 'W';

    SetLength(Proj.FitBounds, 1);
    Proj.FitBounds[0].Param := fpRacetrackR0;
    Proj.FitBounds[0].SourceIndex := 0;
    Proj.FitBounds[0].Enabled := True;
    Proj.FitBounds[0].MinVal := 29.0;
    Proj.FitBounds[0].MaxVal := 31.0;
    Proj.FitBounds[0].InitVal := 30.0;

    FitRes := FitChamberParameters(Proj, TempDir);
    Assert.AreEqual<Integer>(1, Length(FitRes.DatasetResiduals));
    Assert.IsTrue(FitRes.DatasetResiduals[0].RelRmsePct < 15.0,
      Format('Multilayer N=20 XRCX rate point RelRmsePct=%.2f%% indicates period/total mismatch',
        [FitRes.DatasetResiduals[0].RelRmsePct]));
  finally
    Utf8NoBom.Free;
    if TDirectory.Exists(TempDir) then
      TDirectory.Delete(TempDir, True);
  end;
end;

procedure TLfpsoBenchmarkV7Tests.TestTwoStageSubstrateEtchingAndSequentialSublayerErosion;
const
  GRID_N = 4;
var
  SiMat, CMat, Si3N4Mat: TMaterialEntry;
  Proj: TPvdProject;
  BaseTr, TrClamped, TrEtchSi, TrEtchC, SeqTr, TrCBare, TrCSeed: TTransportResult;
  Mats, MatsCC: TArray<TMaterialEntry>;
  NegMap: TArray<Double>;
  I, NumCells: Integer;
  SeedPost0: Double;
begin
  Assert.IsTrue(FLib.FindBySymbol('Si', SiMat));
  Assert.IsTrue(FLib.FindBySymbol('C', CMat));
  Assert.IsTrue(FLib.FindBySymbol('Si3N4', Si3N4Mat));

  NumCells := GRID_N * GRID_N;
  Proj := MakeBaseWProject(GRID_N, GRID_N, 20.0);
  Proj.Sources[0].MaterialSymbol := 'Si3N4';
  Proj.Sources[0].DischargePowerW := 100.0;
  Proj.Sources[0].Pose.LiftZMm := 80.0;
  Proj.Substrate.IsInsulating := False;
  Proj.Substrate.BiasMode := bmDC;
  Proj.Substrate.BiasV := -100.0;
  Proj.Substrate.IncludeIonBiasResputtering := True;
  Proj.Substrate.AllowSubstrateEtching := False;
  Proj.Substrate.SubstrateMaterialSymbol := 'Si';
  Proj.Plasma.Vp0V := 15.0;
  Proj.Plasma.RfVpAmplitudeV := 0.0;
  Proj.Plasma.ElectronTempEv := 2.5;
  Proj.Plasma.NiScale := 5.0e16;
  Proj.Simulation.DepositionTimeSec := 1800.0;

  BaseTr := Default(TTransportResult);
  BaseTr.GridNx := GRID_N;
  BaseTr.GridNy := GRID_N;
  BaseTr.SpeciesNames := ['Si'];
  BaseTr.SpeciesKinds := [skTargetNeutral];
  SetLength(BaseTr.FluxBySpecies, 1);
  SetLength(BaseTr.FluxBySpecies[0], NumCells);
  SetLength(BaseTr.ThicknessAngstrom, NumCells);
  SetLength(BaseTr.SourceThicknessAngstrom, 1);
  SetLength(BaseTr.SourceThicknessAngstrom[0], NumCells);
  SetLength(BaseTr.SubstrateThetaO, NumCells);
  SetLength(BaseTr.SubstrateThetaN, NumCells);
  for I := 0 to NumCells - 1 do
  begin
    BaseTr.ThicknessAngstrom[I] := 50.0;
    BaseTr.SourceThicknessAngstrom[0][I] := 50.0;
    BaseTr.FluxBySpecies[0][I] := 1.0e11;
  end;

  TrClamped := CopyTransportResult(BaseTr);
  ApplySheathIonResputteringToMap(Proj, Si3N4Mat, 100.0, MTorrToPa(3.0), 0.0, 0.0, TrClamped);
  Assert.AreEqual(0.0, TrClamped.ThicknessAngstrom[0], 1.0e-9,
    'AllowSubstrateEtching=False must clamp eroded thickness at 0.0');

  Proj.Substrate.AllowSubstrateEtching := True;
  Proj.Substrate.SubstrateMaterialSymbol := 'Si';
  TrEtchSi := CopyTransportResult(BaseTr);
  ApplySheathIonResputteringToMap(Proj, Si3N4Mat, 100.0, MTorrToPa(3.0), 0.0, 0.0, TrEtchSi);
  Assert.IsTrue(TrEtchSi.ThicknessAngstrom[0] < -20.0,
    Format('AllowSubstrateEtching=True on bare Si expected < -20 A, got %.2f A',
      [TrEtchSi.ThicknessAngstrom[0]]));

  Proj.Substrate.SubstrateMaterialSymbol := 'C';
  TrEtchC := CopyTransportResult(BaseTr);
  ApplySheathIonResputteringToMap(Proj, Si3N4Mat, 100.0, MTorrToPa(3.0), 0.0, 0.0, TrEtchC);
  Assert.IsTrue(TrEtchC.ThicknessAngstrom[0] > TrEtchSi.ThicknessAngstrom[0],
    Format('Higher-Us C substrate (%.2f A) must etch less deeply than bare Si (%.2f A)',
      [TrEtchC.ThicknessAngstrom[0], TrEtchSi.ThicknessAngstrom[0]]));

  Proj.SourceMode := srmSequential;
  Proj.Substrate.SubstrateMaterialSymbol := 'Si';
  Proj.Substrate.BiasV := 0.0;
  Proj.Plasma.RfVpAmplitudeV := 65.0;
  Proj.Plasma.NiScale := 8.0e16;
  SetLength(Proj.Sources, 2);
  Proj.Sources[1] := Proj.Sources[0];
  Proj.Sources[0].Name := 'Si_Sublayer';
  Proj.Sources[0].MaterialSymbol := 'Si';
  Proj.Sources[0].DischargePowerW := 100.0;
  Proj.Sources[1].Name := 'Si3N4_Etch';
  Proj.Sources[1].MaterialSymbol := 'Si3N4';
  Proj.Sources[1].DischargePowerW := 100.0;

  SeqTr := Default(TTransportResult);
  SeqTr.GridNx := GRID_N;
  SeqTr.GridNy := GRID_N;
  SeqTr.SpeciesNames := ['Si'];
  SeqTr.SpeciesKinds := [skTargetNeutral];
  SetLength(SeqTr.FluxBySpecies, 1);
  SetLength(SeqTr.FluxBySpecies[0], NumCells);
  SetLength(SeqTr.ThicknessAngstrom, NumCells);
  SetLength(SeqTr.SourceThicknessAngstrom, 2);
  SetLength(SeqTr.SourceThicknessAngstrom[0], NumCells);
  SetLength(SeqTr.SourceThicknessAngstrom[1], NumCells);
  SetLength(SeqTr.SubstrateThetaO, NumCells);
  SetLength(SeqTr.SubstrateThetaN, NumCells);
  for I := 0 to NumCells - 1 do
  begin
    SeqTr.SourceThicknessAngstrom[0][I] := 100.0;
    SeqTr.SourceThicknessAngstrom[1][I] := 20.0;
    SeqTr.ThicknessAngstrom[I] := 120.0;
    SeqTr.FluxBySpecies[0][I] := 1.0e12;
  end;

  Mats := [SiMat, Si3N4Mat];
  ApplySheathResputteringForProject(Proj, Mats, 200.0, MTorrToPa(2.0), 0.0, 0.0, SeqTr);
  Assert.IsTrue(SeqTr.ThicknessAngstrom[0] < 0.0,
    Format('Sequential Si sublayer + strongly etching Si3N4 expected net < 0 A, got %.2f A',
      [SeqTr.ThicknessAngstrom[0]]));
  Assert.AreEqual(SeqTr.ThicknessAngstrom[0],
    SeqTr.SourceThicknessAngstrom[0][0] + SeqTr.SourceThicknessAngstrom[1][0], 1.0e-9,
    'Sequential SourceThicknessAngstrom must sum identically to total ThicknessAngstrom');

  Proj.SourceMode := srmCosputter;
  for I := 0 to NumCells - 1 do
  begin
    SeqTr.SourceThicknessAngstrom[0][I] := 30.0;
    SeqTr.SourceThicknessAngstrom[1][I] := 20.0;
    SeqTr.ThicknessAngstrom[I] := 50.0;
  end;
  ApplySheathResputteringForProject(Proj, Mats, 200.0, MTorrToPa(2.0), 0.0, 0.0, SeqTr);
  Assert.IsTrue(SeqTr.ThicknessAngstrom[0] < 0.0,
    Format('Cosputter two-stage substrate etching expected net < 0 A, got %.2f A',
      [SeqTr.ThicknessAngstrom[0]]));

  SetLength(NegMap, NumCells);
  for I := 0 to NumCells - 1 do
    NegMap[I] := -100.0 - 5.0 * I;
  Assert.AreEqual(100.0,
    ComputeSmoothNonUniformityPct(NegMap, GRID_N, GRID_N, 20.0, 20.0, False), 1.0e-9);

  Proj := MakeBaseWProject(GRID_N, GRID_N, 20.0);
  Proj.Sources[0].MaterialSymbol := 'C';
  Proj.Sources[0].DischargePowerW := 180.0;
  Proj.Sources[0].Pose.LiftZMm := 120.0;
  Proj.Substrate.IsInsulating := False;
  Proj.Substrate.BiasMode := bmDC;
  Proj.Substrate.BiasV := -50.0;
  Proj.Substrate.IncludeIonBiasResputtering := True;
  Proj.Substrate.AllowSubstrateEtching := True;
  Proj.Substrate.SubstrateMaterialSymbol := 'Si';
  Proj.Plasma.Vp0V := 15.0;
  Proj.Plasma.RfVpAmplitudeV := 30.0;
  Proj.Plasma.ElectronTempEv := 2.5;
  Proj.Plasma.NiScale := 1.5e17;
  Proj.Simulation.DepositionTimeSec := 300.0;

  TrCBare := Default(TTransportResult);
  TrCBare.GridNx := GRID_N;
  TrCBare.GridNy := GRID_N;
  TrCBare.SpeciesNames := ['C'];
  TrCBare.SpeciesKinds := [skTargetNeutral];
  SetLength(TrCBare.FluxBySpecies, 1);
  SetLength(TrCBare.FluxBySpecies[0], NumCells);
  SetLength(TrCBare.ThicknessAngstrom, NumCells);
  SetLength(TrCBare.SourceThicknessAngstrom, 1);
  SetLength(TrCBare.SourceThicknessAngstrom[0], NumCells);
  SetLength(TrCBare.SubstrateThetaO, NumCells);
  SetLength(TrCBare.SubstrateThetaN, NumCells);
  for I := 0 to NumCells - 1 do
  begin
    TrCBare.ThicknessAngstrom[I] := 60.0;
    TrCBare.SourceThicknessAngstrom[0][I] := 60.0;
    TrCBare.FluxBySpecies[0][I] := 2.0e12;
  end;
  ApplySheathIonResputteringToMap(Proj, CMat, 180.0, MTorrToPa(2.0), 0.0, 0.0, TrCBare);
  Assert.IsTrue(TrCBare.ThicknessAngstrom[0] < 0.0,
    Format('Uncoalesced C on bare Si under ~85 eV sheath must block nucleation and etch Si, got %.2f A',
      [TrCBare.ThicknessAngstrom[0]]));

  Proj.SourceMode := srmSequential;
  SetLength(Proj.Sources, 2);
  Proj.Sources[1] := Proj.Sources[0];
  Proj.Sources[0].Name := 'C_Seed';
  Proj.Sources[1].Name := 'C_Biased';
  TrCSeed := Default(TTransportResult);
  TrCSeed.GridNx := GRID_N;
  TrCSeed.GridNy := GRID_N;
  TrCSeed.SpeciesNames := ['C'];
  TrCSeed.SpeciesKinds := [skTargetNeutral];
  SetLength(TrCSeed.FluxBySpecies, 1);
  SetLength(TrCSeed.FluxBySpecies[0], NumCells);
  SetLength(TrCSeed.ThicknessAngstrom, NumCells);
  SetLength(TrCSeed.SourceThicknessAngstrom, 2);
  SetLength(TrCSeed.SourceThicknessAngstrom[0], NumCells);
  SetLength(TrCSeed.SourceThicknessAngstrom[1], NumCells);
  SetLength(TrCSeed.SubstrateThetaO, NumCells);
  SetLength(TrCSeed.SubstrateThetaN, NumCells);
  for I := 0 to NumCells - 1 do
  begin
    TrCSeed.SourceThicknessAngstrom[0][I] := 350.0;
    TrCSeed.SourceThicknessAngstrom[1][I] := 60.0;
    TrCSeed.ThicknessAngstrom[I] := 410.0;
    TrCSeed.FluxBySpecies[0][I] := 1.0e13;
  end;
  MatsCC := [CMat, CMat];
  ApplySheathResputteringForProject(Proj, MatsCC, 360.0, MTorrToPa(2.0), 0.0, 0.0, TrCSeed);
  SeedPost0 := TrCSeed.SourceThicknessAngstrom[0][0];
  Assert.IsTrue(SeedPost0 > 200.0,
    Format('High-rate C seed layer must coalesce (>200 A), got %.2f A', [SeedPost0]));
  Assert.IsTrue(TrCSeed.ThicknessAngstrom[0] > SeedPost0 + 40.0,
    Format('Low-rate C on coalesced C seed must grow (%.2f A vs seed %.2f A)',
      [TrCSeed.ThicknessAngstrom[0], SeedPost0]));
end;

initialization
  TDUnitX.RegisterTestFixture(TLfpsoBenchmarkV7Tests);

end.
