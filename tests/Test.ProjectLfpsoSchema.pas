unit Test.ProjectLfpsoSchema;

interface

uses
  System.SysUtils, System.IOUtils, System.Math,
  DUnitX.TestFramework,
  PVDCalc.Types,
  PVDCalc.Materials,
  PVDCalc.BergReactive,
  PVDCalc.ProjectIO;

type
  [TestFixture]
  TProjectLfpsoSchemaTests = class
  private
    FLib: TMaterialLibrary;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;

    [Test]
    procedure TestPvdxCalibrationAndFitBoundsRoundTrip;
    [Test]
    procedure TestInvertedAndLogFitBoundsValidationAndNegativeBiasOverride;
    [Test]
    procedure TestBergVoltageDependentMetallicYieldParityAndScaling;
  end;

implementation

procedure TProjectLfpsoSchemaTests.Setup;
begin
  FLib := TMaterialLibrary.Create;
  FLib.LoadFromFile(ResolveDataFilePath('materials.json'));
end;

procedure TProjectLfpsoSchemaTests.TearDown;
begin
  FLib.Free;
  FLib := nil;
end;

procedure TProjectLfpsoSchemaTests.TestPvdxCalibrationAndFitBoundsRoundTrip;
const
  EXPECTED_KEYS: array[TFitParamId] of string = (
    'racetrack_r0',
    'racetrack_sigma',
    'rarefaction_alpha',
    'berg_alpha_t',
    'berg_alpha_w',
    'berg_alpha_t_N2',
    'berg_alpha_w_N2',
    'pump_speed_Lps',
    'berg_yield_voltage_exp',
    'o_minus_yield',
    'sheath_ni_scale',
    'sheath_Vp0',
    'sheath_Te',
    'metal_ion_frac'
  );
var
  Proj, Reloaded, Baseline: TPvdProject;
  Errors: TArray<string>;
  TempPath, DefaultPath: string;
  PId, ParsedId: TFitParamId;
begin
  for PId := Low(TFitParamId) to High(TFitParamId) do
  begin
    Assert.AreEqual(EXPECTED_KEYS[PId], FitParamIdToStr(PId));
    Assert.IsTrue(TryStrToFitParamId(EXPECTED_KEYS[PId], ParsedId));
    Assert.AreEqual(Ord(PId), Ord(ParsedId));
  end;
  Assert.IsFalse(TryStrToFitParamId('not_a_valid_param', ParsedId));

  Proj := CreateDefaultAdsProject;
  Proj.Simulation.UseGPU := True;
  Proj.Simulation.StaticFilterMode := sfmAdaptiveStrong;
  Proj.Reactive.YieldVoltageExp := 0.65;
  Proj.Substrate.IncludeIonBiasResputtering := True;
  Proj.Substrate.AllowSubstrateEtching := True;
  Proj.Substrate.SubstrateMaterialSymbol := 'Si';
  Proj.Plasma.RfVpAmplitudeV := 45.0;

  SetLength(Proj.CalibrationDatasets, 2);
  Proj.CalibrationDatasets[0] := Default(TCalibrationDatasetSpec);
  Proj.CalibrationDatasets[0].Name := 'profilm_lift_110';
  Proj.CalibrationDatasets[0].Kind := cdkProfilmProfile;
  Proj.CalibrationDatasets[0].Enabled := True;
  Proj.CalibrationDatasets[0].Weight := 1.5;
  Proj.CalibrationDatasets[0].FilePath := 'D:\ResearchProjects\LVF\scan_110.csv';
  Proj.CalibrationDatasets[0].TelemetryLogPath := 'D:\ResearchProjects\Sputter-Simulation\raw\3051.log';
  Proj.CalibrationDatasets[0].RecipePath := 'D:\ResearchProjects\Sputter-Simulation\raw\recipe.dsc';
  Proj.CalibrationDatasets[0].PsuChannel := 'DC_A';
  Proj.CalibrationDatasets[0].TargetLayerMaterial := 'SiO2';
  Proj.CalibrationDatasets[0].GasMfc1 := gcrAuto;
  Proj.CalibrationDatasets[0].GasMfc4 := gcrNone;
  Proj.CalibrationDatasets[0].LiftZMmOverride := 110.0;
  Proj.CalibrationDatasets[0].PressureArMTorrOverride := 3.0;
  Proj.CalibrationDatasets[0].DischargePowerWOverride := 250.0;
  Proj.CalibrationDatasets[0].IonCurrentAOverride := 0.65;
  Proj.CalibrationDatasets[0].DepositionTimeSecOverride := 600.0;
  Proj.CalibrationDatasets[0].HasBiasVOverride := True;
  Proj.CalibrationDatasets[0].BiasVOverride := -150.0;

  Proj.CalibrationDatasets[1] := Default(TCalibrationDatasetSpec);
  Proj.CalibrationDatasets[1].Name := 'xrcx_rate_60';
  Proj.CalibrationDatasets[1].Kind := cdkXrcxRatePoint;
  Proj.CalibrationDatasets[1].Enabled := True;
  Proj.CalibrationDatasets[1].Weight := 2.0;
  Proj.CalibrationDatasets[1].FilePath := 'D:\MultilayerLab\Lab\XRR-Workdir\sample.xrcx';
  Proj.CalibrationDatasets[1].GasMfc1 := gcrO2;
  Proj.CalibrationDatasets[1].GasMfc4 := gcrN2;
  Proj.CalibrationDatasets[1].HasBiasVOverride := False;
  Proj.CalibrationDatasets[1].BiasVOverride := 0.0;

  SetLength(Proj.FitBounds, 3);
  Proj.FitBounds[0].Param := fpRacetrackR0;
  Proj.FitBounds[0].SourceIndex := 0;
  Proj.FitBounds[0].Enabled := True;
  Proj.FitBounds[0].MinVal := 20.0;
  Proj.FitBounds[0].MaxVal := 42.0;
  Proj.FitBounds[0].InitVal := 30.0;
  Proj.FitBounds[0].LogScale := False;

  Proj.FitBounds[1].Param := fpRarefactionAlpha;
  Proj.FitBounds[1].SourceIndex := 0;
  Proj.FitBounds[1].Enabled := True;
  Proj.FitBounds[1].MinVal := 0.05;
  Proj.FitBounds[1].MaxVal := 0.95;
  Proj.FitBounds[1].InitVal := 0.50;
  Proj.FitBounds[1].LogScale := False;

  Proj.FitBounds[2].Param := fpSheathNiScale;
  Proj.FitBounds[2].SourceIndex := 0;
  Proj.FitBounds[2].Enabled := True;
  Proj.FitBounds[2].MinVal := 1.0e14;
  Proj.FitBounds[2].MaxVal := 1.0e17;
  Proj.FitBounds[2].InitVal := 1.0e16;
  Proj.FitBounds[2].LogScale := True;

  Proj.Lfpso.Population := 32;
  Proj.Lfpso.MaxIterations := 80;
  Proj.Lfpso.Tolerance := 1.0e-5;
  Proj.Lfpso.FitParticles := 75000;
  Proj.Lfpso.RelSigma := 0.04;
  Proj.Lfpso.UseConstriction := False;
  Proj.Lfpso.Shake := True;

  Assert.IsTrue(ValidateProject(Proj, Errors), 'Extended project should pass ValidateProject');
  Assert.AreEqual<Integer>(0, Length(Errors));

  TempPath := TPath.Combine(TPath.GetTempPath,
    'pvdcalc_lfpso_schema_' + TGUID.NewGuid.ToString + '.pvdx');
  try
    SaveProjectToFile(Proj, TempPath);
    Reloaded := LoadProjectFromFile(TempPath);
    Assert.IsTrue(ValidateProject(Reloaded, Errors), 'Reloaded project should pass ValidateProject');

    Assert.AreEqual(Proj.Simulation.UseGPU, Reloaded.Simulation.UseGPU);
    Assert.AreEqual(Ord(Proj.Simulation.StaticFilterMode), Ord(Reloaded.Simulation.StaticFilterMode));
    Assert.AreEqual(Proj.Reactive.YieldVoltageExp, Reloaded.Reactive.YieldVoltageExp, 1.0e-12);
    Assert.AreEqual(Proj.Substrate.IncludeIonBiasResputtering, Reloaded.Substrate.IncludeIonBiasResputtering);
    Assert.AreEqual(Proj.Substrate.AllowSubstrateEtching, Reloaded.Substrate.AllowSubstrateEtching);
    Assert.AreEqual(Proj.Substrate.SubstrateMaterialSymbol, Reloaded.Substrate.SubstrateMaterialSymbol);
    Assert.AreEqual(Proj.Plasma.RfVpAmplitudeV, Reloaded.Plasma.RfVpAmplitudeV, 1.0e-12);

    Assert.AreEqual<Integer>(2, Length(Reloaded.CalibrationDatasets));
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
    Assert.AreEqual(Proj.CalibrationDatasets[0].HasBiasVOverride, Reloaded.CalibrationDatasets[0].HasBiasVOverride);
    Assert.AreEqual(Proj.CalibrationDatasets[0].BiasVOverride, Reloaded.CalibrationDatasets[0].BiasVOverride, 1.0e-12);

    Assert.AreEqual(Ord(cdkXrcxRatePoint), Ord(Reloaded.CalibrationDatasets[1].Kind));
    Assert.AreEqual(Ord(gcrO2), Ord(Reloaded.CalibrationDatasets[1].GasMfc1));
    Assert.AreEqual(Ord(gcrN2), Ord(Reloaded.CalibrationDatasets[1].GasMfc4));
    Assert.IsFalse(Reloaded.CalibrationDatasets[1].HasBiasVOverride);

    Assert.AreEqual<Integer>(3, Length(Reloaded.FitBounds));
    Assert.AreEqual(Ord(fpRacetrackR0), Ord(Reloaded.FitBounds[0].Param));
    Assert.AreEqual(20.0, Reloaded.FitBounds[0].MinVal, 1.0e-12);
    Assert.AreEqual(42.0, Reloaded.FitBounds[0].MaxVal, 1.0e-12);
    Assert.AreEqual(30.0, Reloaded.FitBounds[0].InitVal, 1.0e-12);
    Assert.IsFalse(Reloaded.FitBounds[0].LogScale);
    Assert.AreEqual(Ord(fpSheathNiScale), Ord(Reloaded.FitBounds[2].Param));
    Assert.AreEqual(1.0e14, Reloaded.FitBounds[2].MinVal, 1.0e6);
    Assert.AreEqual(1.0e17, Reloaded.FitBounds[2].MaxVal, 1.0e9);
    Assert.IsTrue(Reloaded.FitBounds[2].LogScale);

    Assert.AreEqual(32, Reloaded.Lfpso.Population);
    Assert.AreEqual(80, Reloaded.Lfpso.MaxIterations);
    Assert.AreEqual(1.0e-5, Reloaded.Lfpso.Tolerance, 1.0e-12);
    Assert.AreEqual<Int64>(75000, Reloaded.Lfpso.FitParticles);
    Assert.AreEqual(0.04, Reloaded.Lfpso.RelSigma, 1.0e-12);
    Assert.IsFalse(Reloaded.Lfpso.UseConstriction);
    Assert.IsTrue(Reloaded.Lfpso.Shake);
  finally
    if TFile.Exists(TempPath) then
      TFile.Delete(TempPath);
  end;

  DefaultPath := ResolveDataFilePath('default_ads.pvdx');
  Baseline := LoadProjectFromFile(DefaultPath);
  Assert.IsTrue(ValidateProject(Baseline, Errors));
  Assert.IsTrue(Baseline.Simulation.UseGPU);
  Assert.AreEqual(0.0, Baseline.Reactive.YieldVoltageExp, 1.0e-12);
  Assert.IsFalse(Baseline.Substrate.IncludeIonBiasResputtering);
  Assert.IsFalse(Baseline.Substrate.AllowSubstrateEtching);
  Assert.AreEqual('Si', Baseline.Substrate.SubstrateMaterialSymbol);
  Assert.AreEqual(0.0, Baseline.Plasma.RfVpAmplitudeV, 1.0e-12);
  Assert.AreEqual<Integer>(0, Length(Baseline.CalibrationDatasets));
  Assert.AreEqual<Integer>(0, Length(Baseline.FitBounds));
end;

procedure TProjectLfpsoSchemaTests.TestInvertedAndLogFitBoundsValidationAndNegativeBiasOverride;
var
  Proj, Reloaded: TPvdProject;
  Errors: TArray<string>;
  HasParamName: Boolean;
  I: Integer;
  TempPath: string;
begin
  Proj := CreateDefaultAdsProject;
  SetLength(Proj.FitBounds, 1);
  Proj.FitBounds[0].Param := fpRacetrackR0;
  Proj.FitBounds[0].SourceIndex := 0;
  Proj.FitBounds[0].Enabled := True;
  Proj.FitBounds[0].MinVal := 35.0;
  Proj.FitBounds[0].MaxVal := 25.0;
  Proj.FitBounds[0].InitVal := 30.0;
  Proj.FitBounds[0].LogScale := False;
  Assert.IsFalse(ValidateProject(Proj, Errors), 'Inverted fit bound must fail ValidateProject');
  HasParamName := False;
  for I := 0 to High(Errors) do
    if Pos('racetrack_r0', Errors[I]) > 0 then
      HasParamName := True;
  Assert.IsTrue(HasParamName, 'Validation error must name racetrack_r0');

  Proj := CreateDefaultAdsProject;
  SetLength(Proj.FitBounds, 1);
  Proj.FitBounds[0].Param := fpSheathNiScale;
  Proj.FitBounds[0].SourceIndex := 0;
  Proj.FitBounds[0].Enabled := True;
  Proj.FitBounds[0].MinVal := 0.0;
  Proj.FitBounds[0].MaxVal := 1.0e16;
  Proj.FitBounds[0].InitVal := 1.0e15;
  Proj.FitBounds[0].LogScale := True;
  Assert.IsFalse(ValidateProject(Proj, Errors), 'LogScale fit bound with MinVal=0.0 must fail ValidateProject');

  Proj := CreateDefaultAdsProject;
  SetLength(Proj.FitBounds, 1);
  Proj.FitBounds[0].Param := fpRacetrackR0;
  Proj.FitBounds[0].SourceIndex := 2;
  Proj.FitBounds[0].Enabled := True;
  Proj.FitBounds[0].MinVal := 20.0;
  Proj.FitBounds[0].MaxVal := 40.0;
  Proj.FitBounds[0].InitVal := 30.0;
  Assert.IsFalse(ValidateProject(Proj, Errors), 'Out-of-range SourceIndex must fail ValidateProject');

  Proj := CreateDefaultAdsProject;
  SetLength(Proj.FitBounds, 1);
  Proj.FitBounds[0].Param := fpRacetrackR0;
  Proj.FitBounds[0].SourceIndex := 0;
  Proj.FitBounds[0].Enabled := False;
  Proj.FitBounds[0].MinVal := 20.0;
  Proj.FitBounds[0].MaxVal := 40.0;
  Proj.FitBounds[0].InitVal := 30.0;
  Proj.Lfpso.Population := 0;
  Proj.Lfpso.MaxIterations := 0;
  Proj.Lfpso.FitParticles := 0;
  Assert.IsTrue(ValidateProject(Proj, Errors), 'Disabled FitBounds must allow zero Lfpso counts');
  Proj.FitBounds[0].Enabled := True;
  Assert.IsFalse(ValidateProject(Proj, Errors), 'Enabled FitBounds must reject zero Lfpso counts');
  Proj.FitBounds[0].Enabled := False;
  Proj.Lfpso.Population := -1;
  Assert.IsFalse(ValidateProject(Proj, Errors), 'Negative Lfpso.Population must always fail');

  Proj := CreateDefaultAdsProject;
  SetLength(Proj.CalibrationDatasets, 1);
  Proj.CalibrationDatasets[0] := Default(TCalibrationDatasetSpec);
  Proj.CalibrationDatasets[0].Name := 'neg_bias_ds';
  Proj.CalibrationDatasets[0].Kind := cdkProfilmProfile;
  Proj.CalibrationDatasets[0].Enabled := True;
  Proj.CalibrationDatasets[0].Weight := 0.0;
  Assert.IsFalse(ValidateProject(Proj, Errors), 'Non-positive dataset weight must fail ValidateProject');

  Proj.CalibrationDatasets[0].Weight := 1.0;
  Proj.CalibrationDatasets[0].HasBiasVOverride := True;
  Proj.CalibrationDatasets[0].BiasVOverride := -150.0;
  Assert.IsTrue(ValidateProject(Proj, Errors), 'Negative BiasVOverride with HasBiasVOverride=True must pass ValidateProject');

  TempPath := TPath.Combine(TPath.GetTempPath,
    'pvdcalc_neg_bias_' + TGUID.NewGuid.ToString + '.pvdx');
  try
    SaveProjectToFile(Proj, TempPath);
    Reloaded := LoadProjectFromFile(TempPath);
    Assert.AreEqual<Integer>(1, Length(Reloaded.CalibrationDatasets));
    Assert.IsTrue(Reloaded.CalibrationDatasets[0].HasBiasVOverride);
    Assert.AreEqual(-150.0, Reloaded.CalibrationDatasets[0].BiasVOverride, 1.0e-12);
  finally
    if TFile.Exists(TempPath) then
      TFile.Delete(TempPath);
  end;

  Proj := CreateDefaultAdsProject;
  Proj.Plasma.RfVpAmplitudeV := -5.0;
  Assert.IsFalse(ValidateProject(Proj, Errors), 'Negative rf_Vp_amplitude_V must fail ValidateProject');
  HasParamName := False;
  for I := 0 to High(Errors) do
    if Pos('rf_Vp_amplitude_V', Errors[I]) > 0 then
      HasParamName := True;
  Assert.IsTrue(HasParamName, 'Validation error must name rf_Vp_amplitude_V');

  Proj := CreateDefaultAdsProject;
  Proj.Substrate.SubstrateMaterialSymbol := 'NotAMaterial';
  Assert.IsFalse(ValidateProject(Proj, Errors), 'Unknown substrate_material_symbol must fail ValidateProject');
  HasParamName := False;
  for I := 0 to High(Errors) do
    if Pos('substrate_material_symbol', Errors[I]) > 0 then
      HasParamName := True;
  Assert.IsTrue(HasParamName, 'Validation error must name substrate_material_symbol');

  Proj := CreateDefaultAdsProject;
  Proj.Substrate.SubstrateMaterialSymbol := 'Ar';
  Assert.IsFalse(ValidateProject(Proj, Errors), 'Gas substrate_material_symbol must fail ValidateProject');
  HasParamName := False;
  for I := 0 to High(Errors) do
    if Pos('substrate_material_symbol', Errors[I]) > 0 then
      HasParamName := True;
  Assert.IsTrue(HasParamName, 'Gas substrate error must name substrate_material_symbol');
end;

procedure TProjectLfpsoSchemaTests.TestBergVoltageDependentMetallicYieldParityAndScaling;
var
  SiMat: TMaterialEntry;
  InPlan1, InScaled: TBergInput;
  StPlan1Met, StScaledMet, StPlan1Pois, StScaledPois, StScaledMid: TBergState;
  ExpectedMetalYield, ExpectedMidYield, ThetaMetalMid: Double;
  Traj: TArray<TBergState>;
begin
  Assert.IsTrue(FLib.FindBySymbol('Si', SiMat));

  InPlan1 := Default(TBergInput);
  InPlan1.Target := SiMat;
  InPlan1.TargetAreaMm2 := 3000.0;
  InPlan1.WallAreaMm2 := 1.0e6;
  InPlan1.PumpSpeedLps := 80.0;
  InPlan1.IonCurrentA := 0.60;
  InPlan1.GasTempK := 300.0;
  InPlan1.AlphaTargetO2 := SiMat.Oxide.AlphaTarget;
  InPlan1.AlphaWallO2 := SiMat.Oxide.AlphaWall;
  InPlan1.AlphaTargetN2 := SiMat.Nitride.AlphaTarget;
  InPlan1.AlphaWallN2 := SiMat.Nitride.AlphaWall;
  InPlan1.YieldVoltageExp := 0.0;

  InScaled := InPlan1;
  InScaled.YieldVoltageExp := 0.6;

  InPlan1.FlowO2Sccm := 0.0;
  InScaled.FlowO2Sccm := 0.0;
  StPlan1Met := SolveBergSteadyState(InPlan1, 0.0, 0.0);
  StScaledMet := SolveBergSteadyState(InScaled, 0.0, 0.0);

  Assert.IsTrue(StPlan1Met.ResidualNorm < 1.0e-6);
  Assert.IsTrue(StScaledMet.ResidualNorm < 1.0e-6);
  Assert.AreEqual(800.0, StPlan1Met.DischargeVoltageV, 1.0e-9);
  Assert.AreEqual(800.0, StScaledMet.DischargeVoltageV, 1.0e-9);
  Assert.AreEqual(SiMat.MetallicYieldAt500eV, StPlan1Met.EffectiveMetalYield, 1.0e-12);

  ExpectedMetalYield := SiMat.MetallicYieldAt500eV * Power(800.0 / 500.0, 0.6);
  Assert.AreEqual(ExpectedMetalYield, StScaledMet.EffectiveMetalYield, 1.0e-6);

  InPlan1.FlowO2Sccm := 15.0;
  InScaled.FlowO2Sccm := 15.0;
  StPlan1Pois := SolveBergSteadyState(InPlan1, 1.0, 0.0);
  StScaledPois := SolveBergSteadyState(InScaled, 1.0, 0.0);

  Assert.IsTrue(StPlan1Pois.ResidualNorm < 1.0e-6, 'Plan1 poisoned residual');
  Assert.IsTrue(StScaledPois.ResidualNorm < 1.0e-6, 'Scaled poisoned residual');
  Assert.IsTrue(Abs(StPlan1Pois.DischargeVoltageV - 385.0) / 385.0 <= 0.05,
    Format('Plan1 poisoned Vd=%.2f', [StPlan1Pois.DischargeVoltageV]));
  Assert.IsTrue(Abs(StScaledPois.DischargeVoltageV - 385.0) / 385.0 <= 0.05,
    Format('Scaled poisoned Vd=%.2f', [StScaledPois.DischargeVoltageV]));

  InScaled.FlowO2Sccm := 1.0;
  StScaledMid := SolveBergSteadyState(InScaled, 0.0, 0.0);
  Assert.IsTrue(StScaledMid.ResidualNorm < 1.0e-6, 'Scaled mid-flow residual');
  ThetaMetalMid := Max(0.0, 1.0 - StScaledMid.ThetaTargetO - StScaledMid.ThetaTargetN);
  ExpectedMidYield := ThetaMetalMid * SiMat.MetallicYieldAt500eV *
    Power(Max(50.0, StScaledMid.DischargeVoltageV) / 500.0, 0.6);
  Assert.AreEqual(ExpectedMidYield, StScaledMid.EffectiveMetalYield, 1.0e-6, 'Scaled mid-flow metal yield');

  Traj := IntegrateBergTransient(InScaled, StScaledMet, 120.0, 0.5);
  Assert.IsTrue(Length(Traj) >= 240, 'Transient length');
  Assert.AreEqual(StScaledMid.ThetaTargetO, Traj[High(Traj)].ThetaTargetO, 1.0e-3, 'Transient final ThetaTargetO');
  Assert.AreEqual(StScaledMid.EffectiveMetalYield, Traj[High(Traj)].EffectiveMetalYield, 1.0e-3, 'Transient final EffectiveMetalYield');
end;

initialization
  TDUnitX.RegisterTestFixture(TProjectLfpsoSchemaTests);

end.
