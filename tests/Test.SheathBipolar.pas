unit Test.SheathBipolar;

interface

uses
  System.SysUtils, System.Math,
  DUnitX.TestFramework,
  PVDCalc.Types,
  PVDCalc.SheathBipolar;

type
  [TestFixture]
  TSheathBipolarTests = class
  private
    function MakeBaseInput: TSheathInput;
    function SumWeightsInRange(const ASheath: TSheathResult;
      AEminEv, AEmaxEv: Double): Double;
    function MeanIedEnergy(const ASheath: TSheathResult): Double;
    function MakeSyntheticProbe(AOminusLowFlux, AOminusLowEv,
      AOminusHighFlux, AOminusHighEv, AOminusHighPolarDeg: Double;
      ACnMinusFlux: Double = 0.0; ACnMinusEv: Double = 250.0;
      ACnMinusPolarDeg: Double = 10.0): TProbeEad3D;
    function FindProbeSpecies(const AProbe: TProbeEad3D; const AName: string;
      AKind: TSpeciesKind): Integer;
  public
    [Test]
    procedure TestV5NegativeBiasChildLangmuirAndCollisionlessPeak;
    [Test]
    procedure TestV5CollisionalChargeExchangeTailArO2N2;
    [Test]
    procedure TestInsulatingGlassDcClamp;
    [Test]
    procedure TestInsulatingPulsedDcAndRfZeroThicknessClamp;
    [Test]
    procedure TestV5PulsedDcTwoLevelAndRfBimodal;
    [Test]
    procedure TestV5PositiveBiasRegime3aVsRegime3b;
    [Test]
    procedure TestApplySheathToProbeEadNegativeIonShiftAndIonAppend;
    [Test]
    procedure TestContinuousAnodeBalanceInsulatingPulsedDcRfBesselAndPhaseNegIons;
    [Test]
    procedure TestRfBulkPlasmaOscillationSiVsGlassAndLimits;
  end;

implementation

function TSheathBipolarTests.MakeBaseInput: TSheathInput;
begin
  Result := Default(TSheathInput);
  Result.BiasMode := bmDC;
  Result.BiasV := -100.0;
  Result.BiasOffV := 0.0;
  Result.BiasFreqKHz := 40.0;
  Result.BiasDuty := 0.5;
  Result.IsInsulating := False;
  Result.SubThicknessMm := 0.5;
  Result.SubEpsilonR := 4.6;
  Result.HolderAreaMm2 := 100.0;
  Result.WallAreaMm2 := 100000.0;
  Result.PlasmaVp0V := 15.0;
  Result.ElectronTempEv := 2.5;
  Result.NiScale := 1.0e16;
  Result.MetalIonFrac := 0.0;
  Result.DissocO2Frac := 0.0;
  Result.DissocN2Frac := 0.0;
  Result.PressureArPa := 0.0;
  Result.PressureO2Pa := 0.0;
  Result.PressureN2Pa := 0.0;
  Result.GasTempK := 300.0;
  Result.DischargePowerW := 250.0;
  Result.LiftDMm := 100.0;
  Result.RadialOffsetMm := 0.0;
  Result.TargetMassAmu := 47.867;
end;

function TSheathBipolarTests.SumWeightsInRange(const ASheath: TSheathResult;
  AEminEv, AEmaxEv: Double): Double;
var
  I: Integer;
begin
  Result := 0.0;
  for I := 0 to High(ASheath.IonIedBinsEv) do
    if (ASheath.IonIedBinsEv[I] >= AEminEv) and (ASheath.IonIedBinsEv[I] <= AEmaxEv) then
      Result := Result + ASheath.IonIedWeights[I];
end;

function TSheathBipolarTests.MeanIedEnergy(const ASheath: TSheathResult): Double;
var
  I: Integer;
  SumW, SumE: Double;
begin
  SumW := 0.0;
  SumE := 0.0;
  for I := 0 to High(ASheath.IonIedBinsEv) do
  begin
    SumW := SumW + ASheath.IonIedWeights[I];
    SumE := SumE + ASheath.IonIedWeights[I] * ASheath.IonIedBinsEv[I];
  end;
  if SumW > 0.0 then
    Result := SumE / SumW
  else
    Result := 0.0;
end;

function TSheathBipolarTests.MakeSyntheticProbe(AOminusLowFlux, AOminusLowEv,
  AOminusHighFlux, AOminusHighEv, AOminusHighPolarDeg: Double;
  ACnMinusFlux: Double; ACnMinusEv: Double; ACnMinusPolarDeg: Double): TProbeEad3D;
const
  NE = 64;
  NT = 32;
  NP = 36;
  EMIN = 0.01;
  EMAX = 1000.0;
var
  I, IE, IT, IP, BinIdx: Integer;
  LogEMin, InvLogERange, PolarRad, ECenter, TCenter: Double;
  TotalFlux, SumE, SumT: Double;
begin
  Result := Default(TProbeEad3D);
  Result.Name := 'center';
  Result.XMm := 0.0;
  Result.YMm := 0.0;
  Result.RadiusMm := 5.0;
  Result.NumEnergyBins := NE;
  Result.NumPolarBins := NT;
  Result.NumAzimuthBins := NP;

  LogEMin := Ln(EMIN);
  InvLogERange := (NE - 1) / (Ln(EMAX) - LogEMin);

  SetLength(Result.EnergyEdgesEv, NE + 1);
  Result.EnergyEdgesEv[0] := 0.0;
  for I := 1 to NE do
    Result.EnergyEdgesEv[I] := EMIN * Power(EMAX / EMIN, (I - 1) / (NE - 1));

  SetLength(Result.PolarEdgesRad, NT + 1);
  for I := 0 to NT do
    Result.PolarEdgesRad[I] := (0.5 * Pi) * (I / NT);

  SetLength(Result.AzimuthEdgesRad, NP + 1);
  for I := 0 to NP do
    Result.AzimuthEdgesRad[I] := -Pi + (2.0 * Pi) * (I / NP);

  SetLength(Result.Species, 2);

  Result.Species[0] := Default(TProbeSpeciesEad);
  Result.Species[0].SpeciesName := 'Ti';
  Result.Species[0].Kind := skTargetNeutral;
  Result.Species[0].MassAmu := 47.867;
  Result.Species[0].ChargeSign := 0;
  Result.Species[0].FluxMm2S := 1.0e13;
  Result.Species[0].MeanEnergyEv := 5.0;
  Result.Species[0].MeanPolarRad := 0.25;
  SetLength(Result.Species[0].Counts3D, NE * NT * NP);
  IE := EnsureRange(1 + Floor((Ln(5.0) - LogEMin) * InvLogERange), 0, NE - 1);
  IT := EnsureRange(Floor(0.25 / (0.5 * Pi) * NT), 0, NT - 1);
  for IP := 0 to NP - 1 do
    Result.Species[0].Counts3D[(IE * NT + IT) * NP + IP] := 1.0e13 / NP;

  Result.Species[1] := Default(TProbeSpeciesEad);
  Result.Species[1].SpeciesName := 'O-';
  Result.Species[1].Kind := skNegativeIon;
  Result.Species[1].MassAmu := 15.999;
  Result.Species[1].ChargeSign := -1;
  SetLength(Result.Species[1].Counts3D, NE * NT * NP);

  TotalFlux := 0.0;
  SumE := 0.0;
  SumT := 0.0;

  if AOminusLowFlux > 0.0 then
  begin
    IE := EnsureRange(1 + Floor((Ln(AOminusLowEv) - LogEMin) * InvLogERange), 0, NE - 1);
    IT := 0;
    ECenter := 0.5 * (Result.EnergyEdgesEv[IE] + Result.EnergyEdgesEv[IE + 1]);
    TCenter := 0.5 * (Result.PolarEdgesRad[IT] + Result.PolarEdgesRad[IT + 1]);
    for IP := 0 to NP - 1 do
    begin
      BinIdx := (IE * NT + IT) * NP + IP;
      Result.Species[1].Counts3D[BinIdx] :=
        Result.Species[1].Counts3D[BinIdx] + AOminusLowFlux / NP;
    end;
    TotalFlux := TotalFlux + AOminusLowFlux;
    SumE := SumE + AOminusLowFlux * ECenter;
    SumT := SumT + AOminusLowFlux * TCenter;
  end;

  if AOminusHighFlux > 0.0 then
  begin
    PolarRad := DegToRad(AOminusHighPolarDeg);
    IE := EnsureRange(1 + Floor((Ln(AOminusHighEv) - LogEMin) * InvLogERange), 0, NE - 1);
    IT := EnsureRange(Floor(PolarRad / (0.5 * Pi) * NT), 0, NT - 1);
    ECenter := 0.5 * (Result.EnergyEdgesEv[IE] + Result.EnergyEdgesEv[IE + 1]);
    TCenter := 0.5 * (Result.PolarEdgesRad[IT] + Result.PolarEdgesRad[IT + 1]);
    for IP := 0 to NP - 1 do
    begin
      BinIdx := (IE * NT + IT) * NP + IP;
      Result.Species[1].Counts3D[BinIdx] :=
        Result.Species[1].Counts3D[BinIdx] + AOminusHighFlux / NP;
    end;
    TotalFlux := TotalFlux + AOminusHighFlux;
    SumE := SumE + AOminusHighFlux * ECenter;
    SumT := SumT + AOminusHighFlux * TCenter;
  end;

  Result.Species[1].FluxMm2S := TotalFlux;
  if TotalFlux > 0.0 then
  begin
    Result.Species[1].MeanEnergyEv := SumE / TotalFlux;
    Result.Species[1].MeanPolarRad := SumT / TotalFlux;
  end;

  if ACnMinusFlux > 0.0 then
  begin
    SetLength(Result.Species, 3);
    Result.Species[2] := Default(TProbeSpeciesEad);
    Result.Species[2].SpeciesName := 'CN-';
    Result.Species[2].Kind := skNegativeIon;
    Result.Species[2].MassAmu := 26.018;
    Result.Species[2].ChargeSign := -1;
    SetLength(Result.Species[2].Counts3D, NE * NT * NP);
    PolarRad := DegToRad(ACnMinusPolarDeg);
    IE := EnsureRange(1 + Floor((Ln(ACnMinusEv) - LogEMin) * InvLogERange), 0, NE - 1);
    IT := EnsureRange(Floor(PolarRad / (0.5 * Pi) * NT), 0, NT - 1);
    ECenter := 0.5 * (Result.EnergyEdgesEv[IE] + Result.EnergyEdgesEv[IE + 1]);
    TCenter := 0.5 * (Result.PolarEdgesRad[IT] + Result.PolarEdgesRad[IT + 1]);
    for IP := 0 to NP - 1 do
    begin
      BinIdx := (IE * NT + IT) * NP + IP;
      Result.Species[2].Counts3D[BinIdx] := ACnMinusFlux / NP;
    end;
    Result.Species[2].FluxMm2S := ACnMinusFlux;
    Result.Species[2].MeanEnergyEv := ECenter;
    Result.Species[2].MeanPolarRad := TCenter;
  end;
end;

function TSheathBipolarTests.FindProbeSpecies(const AProbe: TProbeEad3D;
  const AName: string; AKind: TSpeciesKind): Integer;
var
  I: Integer;
begin
  for I := 0 to High(AProbe.Species) do
    if SameText(AProbe.Species[I].SpeciesName, AName) and (AProbe.Species[I].Kind = AKind) then
      Exit(I);
  Result := -1;
end;

procedure TSheathBipolarTests.TestV5NegativeBiasChildLangmuirAndCollisionlessPeak;
var
  Inp: TSheathInput;
  Res, Res2: TSheathResult;
  LambdaDeM, ExactSclMm, RelErr, PeakFrac, WeightSum: Double;
  I: Integer;
begin
  Inp := MakeBaseInput;
  Inp.BiasMode := bmDC;
  Inp.BiasV := -100.0;
  Inp.PlasmaVp0V := 15.0;
  Inp.ElectronTempEv := 2.5;
  Inp.NiScale := 1.0e16;
  Inp.PressureArPa := 0.0;
  Inp.PressureO2Pa := 0.0;
  Inp.PressureN2Pa := 0.0;

  Res := SolveBipolarSheath(Inp, 1.0e13, 12345);
  Res2 := SolveBipolarSheath(Inp, 1.0e13, 12345);

  Assert.AreEqual(15.0, Res.EffectiveVpV, 1.0e-9);
  Assert.AreEqual(-100.0, Res.EffectiveSurfV, 1.0e-9);
  Assert.AreEqual(115.0, Res.SheathDropV, 1.0e-9);
  Assert.AreEqual(-115.0, Res.NegIonEnergyShiftEv, 1.0e-9);
  Assert.AreEqual(0.0, Res.CxNeutralFluxMm2S, 1.0e-12);
  Assert.IsFalse(sfInsulatingDcClamped in Res.Flags);
  Assert.IsFalse(sfGlobalAnodeLock in Res.Flags);
  Assert.IsFalse(sfElectronSheathActive in Res.Flags);

  LambdaDeM := Sqrt((EPS0_SI * Inp.ElectronTempEv) / (0.61 * Res.LocalPlasmaDensityM3 * E_CHARGE_C));
  ExactSclMm := 1.0e3 * (Sqrt(2.0) / 3.0) * LambdaDeM * Power((2.0 * 115.0) / Inp.ElectronTempEv, 0.75);
  Assert.AreEqual(ExactSclMm, ComputeChildLangmuirThicknessMm(115.0, 0.61 * Res.LocalPlasmaDensityM3, Inp.ElectronTempEv), 1.0e-9);
  RelErr := Abs(Res.SheathThicknessMm - ExactSclMm) / ExactSclMm;
  Assert.IsTrue(RelErr < 0.01,
    Format('Child-Langmuir thickness relative error %.4f%% exceeded 1.0%%', [RelErr * 100.0]));

  Assert.IsTrue(Length(Res.IonIedBinsEv) > 0);
  Assert.AreEqual(Length(Res.IonIedBinsEv), Length(Res.IonIedWeights));

  WeightSum := 0.0;
  for I := 0 to High(Res.IonIedWeights) do
  begin
    WeightSum := WeightSum + Res.IonIedWeights[I];
    Assert.AreEqual(Res.IonIedWeights[I], Res2.IonIedWeights[I], 1.0e-12, 'Sheath MC must be deterministic');
  end;
  Assert.AreEqual(1.0, WeightSum, 1.0e-9);

  PeakFrac := SumWeightsInRange(Res, 113.0, 117.0);
  Assert.IsTrue(PeakFrac > 0.99,
    Format('Collisionless ion fraction near 115 eV was %.4f, expected > 0.99', [PeakFrac]));
  Assert.IsTrue(Res.BohmIonFluxMm2S > 0.0);
  Assert.AreEqual(Res.BohmIonFluxMm2S, Res.EffectivePosIonFluxMm2S, 1.0e-6);
  Assert.AreEqual(Res.EffectivePosIonFluxMm2S / 1.0e13, Res.IonToNeutralRatio, 1.0e-9);
end;

procedure TSheathBipolarTests.TestV5CollisionalChargeExchangeTailArO2N2;
var
  Inp, InpMix: TSheathInput;
  Res, ResMix: TSheathResult;
  NArMm3, NN2Mm3, SigmaArMm2, SigmaN2Mm2, SclMm: Double;
  ExpectedPeak, ObservedPeak, MeanE, FracSum: Double;
  I: Integer;
begin
  Inp := MakeBaseInput;
  Inp.BiasMode := bmDC;
  Inp.BiasV := -120.0;
  Inp.PlasmaVp0V := 15.0;
  Inp.ElectronTempEv := 2.5;
  Inp.NiScale := 1.0e16;
  Inp.PressureArPa := MTorrToPa(3.5);
  Inp.PressureN2Pa := MTorrToPa(1.5);
  Inp.PressureO2Pa := 0.0;
  Inp.GasTempK := 300.0;

  Res := SolveBipolarSheath(Inp, 1.0e13, 23456);

  Assert.AreEqual(135.0, Res.SheathDropV, 1.0e-9);
  Assert.AreEqual(-135.0, Res.NegIonEnergyShiftEv, 1.0e-9);
  Assert.IsTrue(Res.CxNeutralFluxMm2S > 0.0, '5 mTorr Ar+N2 sheath must produce fast CX neutral flux');

  NArMm3 := PressureToDensityMm3(Inp.PressureArPa, Inp.GasTempK);
  NN2Mm3 := PressureToDensityMm3(Inp.PressureN2Pa, Inp.GasTempK);
  SigmaArMm2 := 4.5e-13;
  SigmaN2Mm2 := 3.0e-13;
  SclMm := Res.SheathThicknessMm;

  ExpectedPeak := Res.IonSpeciesFractions[0] * Exp(-SclMm * NArMm3 * SigmaArMm2) +
    Res.IonSpeciesFractions[4] * Exp(-SclMm * NN2Mm3 * SigmaN2Mm2);
  ObservedPeak := SumWeightsInRange(Res, 133.0, 137.0);

  Assert.IsTrue(Abs(ObservedPeak - ExpectedPeak) < 0.03,
    Format('Primary peak fraction %.4f differed from exp(-s_CL/lambda_cx)=%.4f by more than 0.03',
      [ObservedPeak, ExpectedPeak]));

  MeanE := MeanIedEnergy(Res);
  Assert.IsTrue(MeanE < 135.0,
    Format('Collisional mean ion energy %.2f eV must be < 135.0 eV', [MeanE]));
  Assert.IsTrue(MeanE > 50.0,
    Format('Collisional mean ion energy %.2f eV unexpectedly low', [MeanE]));

  InpMix := Inp;
  InpMix.PressureArPa := MTorrToPa(3.0);
  InpMix.PressureO2Pa := MTorrToPa(1.0);
  InpMix.PressureN2Pa := MTorrToPa(1.0);
  InpMix.MetalIonFrac := 0.1;
  InpMix.DissocO2Frac := 0.3;
  InpMix.DissocN2Frac := 0.2;
  ResMix := SolveBipolarSheath(InpMix, 1.0e13, 23457);

  FracSum := 0.0;
  for I := 0 to 5 do
  begin
    Assert.IsTrue(ResMix.IonSpeciesFractions[I] > 0.0,
      Format('Expected positive ion species %d to be populated in Ar+O2+N2+M+ mixture', [I]));
    FracSum := FracSum + ResMix.IonSpeciesFractions[I];
  end;
  Assert.AreEqual(1.0, FracSum, 1.0e-9);
  Assert.IsTrue(ResMix.CxNeutralFluxMm2S > 0.0);
end;

procedure TSheathBipolarTests.TestInsulatingGlassDcClamp;
var
  Inp: TSheathInput;
  ResNeg, ResPos, ResFloat: TSheathResult;
  ExpectedVf: Double;
begin
  Inp := MakeBaseInput;
  Inp.IsInsulating := True;
  Inp.SubThicknessMm := 0.5;
  Inp.SubEpsilonR := 4.6;
  Inp.BiasMode := bmDC;
  Inp.BiasV := -100.0;
  Inp.PressureArPa := MTorrToPa(2.0);

  ResNeg := SolveBipolarSheath(Inp, 1.0e13, 34567);
  ExpectedVf := ComputeFloatingPotentialV(Inp.PlasmaVp0V, Inp.ElectronTempEv, ResNeg.EffectiveIonMassAmu);

  Assert.IsTrue(sfInsulatingDcClamped in ResNeg.Flags,
    'DC bias -100 V on insulating glass must set sfInsulatingDcClamped');
  Assert.AreEqual(ExpectedVf, ResNeg.EffectiveSurfV, 0.1,
    'DC bias -100 V on insulating glass must clamp EffectiveSurfV to floating potential V_f');
  Assert.IsFalse(sfElectronSheathActive in ResNeg.Flags);
  Assert.IsFalse(sfGlobalAnodeLock in ResNeg.Flags);

  Inp.BiasV := 40.0;
  ResPos := SolveBipolarSheath(Inp, 1.0e13, 34568);
  Assert.IsTrue(sfInsulatingDcClamped in ResPos.Flags,
    'DC bias +40 V on insulating glass must set sfInsulatingDcClamped');
  Assert.AreEqual(ExpectedVf, ResPos.EffectiveSurfV, 0.1,
    'DC bias +40 V on insulating glass must clamp EffectiveSurfV to floating potential V_f');
  Assert.IsFalse(sfElectronSheathActive in ResPos.Flags);
  Assert.IsFalse(sfGlobalAnodeLock in ResPos.Flags);

  Inp.BiasMode := bmFloating;
  ResFloat := SolveBipolarSheath(Inp, 1.0e13, 34569);
  Assert.AreEqual(ExpectedVf, ResFloat.EffectiveSurfV, 1.0e-6);
  Assert.IsFalse(sfInsulatingDcClamped in ResFloat.Flags);
  Assert.IsTrue(ResFloat.EffectivePosIonFluxMm2S > 0.0);
  Assert.IsTrue(
    Abs(ResFloat.ElectronFluxMm2S - ResFloat.EffectivePosIonFluxMm2S) /
    ResFloat.EffectivePosIonFluxMm2S < 1.0e-5,
    Format('Floating current imbalance: Je=%.6e Ji=%.6e',
      [ResFloat.ElectronFluxMm2S, ResFloat.EffectivePosIonFluxMm2S]));
end;

procedure TSheathBipolarTests.TestInsulatingPulsedDcAndRfZeroThicknessClamp;
var
  Inp, InpMixed: TSheathInput;
  ResPulse, ResRfThick, ResRfEps, ResMixed: TSheathResult;
  ExpectedVf: Double;
  Probe: TProbeEad3D;
  IdxCx: Integer;
begin
  Inp := MakeBaseInput;
  Inp.IsInsulating := True;
  Inp.SubThicknessMm := 0.0;
  Inp.SubEpsilonR := 4.6;
  Inp.PressureArPa := MTorrToPa(2.0);

  Inp.BiasMode := bmPulsedDC;
  Inp.BiasV := -100.0;
  Inp.BiasOffV := 10.0;
  Inp.BiasDuty := 0.5;
  ResPulse := SolveBipolarSheath(Inp, 1.0e13, 34601);
  ExpectedVf := ComputeFloatingPotentialV(Inp.PlasmaVp0V, Inp.ElectronTempEv, ResPulse.EffectiveIonMassAmu);
  Assert.IsTrue(sfInsulatingDcClamped in ResPulse.Flags,
    'Insulating pulsed-DC with SubThicknessMm=0 must set sfInsulatingDcClamped');
  Assert.AreEqual(ExpectedVf, ResPulse.EffectiveSurfV, 0.1,
    'Insulating pulsed-DC with SubThicknessMm=0 must clamp surface potential to V_f');

  Inp.BiasMode := bmRF;
  Inp.BiasV := 120.0;
  Inp.BiasFreqKHz := 13560.0;
  ResRfThick := SolveBipolarSheath(Inp, 1.0e13, 34602);
  Assert.IsTrue(sfInsulatingDcClamped in ResRfThick.Flags,
    'Insulating RF with SubThicknessMm=0 must set sfInsulatingDcClamped');
  Assert.AreEqual(ExpectedVf, ResRfThick.EffectiveSurfV, 0.1,
    'Insulating RF with SubThicknessMm=0 must clamp surface potential to V_f');
  Assert.AreEqual(0.0, ResRfThick.RfBimodalWidthEv, 1.0e-9);

  Inp.SubThicknessMm := 0.5;
  Inp.SubEpsilonR := 0.0;
  ResRfEps := SolveBipolarSheath(Inp, 1.0e13, 34603);
  Assert.IsTrue(sfInsulatingDcClamped in ResRfEps.Flags,
    'Insulating RF with SubEpsilonR=0 must set sfInsulatingDcClamped');
  Assert.AreEqual(ExpectedVf, ResRfEps.EffectiveSurfV, 0.1);

  InpMixed := MakeBaseInput;
  InpMixed.IsInsulating := False;
  InpMixed.BiasMode := bmPulsedDC;
  InpMixed.BiasV := -80.0;
  InpMixed.BiasOffV := 60.0;
  InpMixed.BiasDuty := 0.2;
  InpMixed.HolderAreaMm2 := 100.0;
  InpMixed.WallAreaMm2 := 100000.0;
  InpMixed.PressureArPa := MTorrToPa(3.0);
  ResMixed := SolveBipolarSheath(InpMixed, 1.0e13, 34604);
  Assert.IsTrue(ResMixed.CxNeutralFluxMm2S > 0.0);
  Assert.IsTrue(sfElectronSheathActive in ResMixed.Flags);

  Probe := MakeSyntheticProbe(0.0, 0.0, 0.0, 0.0, 0.0);
  ApplySheathToProbeEad(ResMixed, Probe);
  IdxCx := FindProbeSpecies(Probe, 'Ar', skCxNeutral);
  Assert.IsTrue(IdxCx >= 0);
  Assert.IsTrue(Probe.Species[IdxCx].MeanEnergyEv > 5.0,
    Format('Mixed-regime CX Ar neutral mean energy %.2f eV collapsed',
      [Probe.Species[IdxCx].MeanEnergyEv]));
end;

procedure TSheathBipolarTests.TestV5PulsedDcTwoLevelAndRfBimodal;
var
  InpPulse, InpPulseIns, InpRfIns, InpRfCond: TSheathInput;
  ResPulse, ResPulseIns, ResRfIns, ResRfCond: TSheathResult;
  HighPeakW, LowPeakW, Vf, LowSaddleW, HighSaddleW, MeanRfE, WeightSum: Double;
  I: Integer;
begin
  InpPulse := MakeBaseInput;
  InpPulse.IsInsulating := False;
  InpPulse.BiasMode := bmPulsedDC;
  InpPulse.BiasFreqKHz := 40.0;
  InpPulse.BiasDuty := 0.6;
  InpPulse.BiasV := -80.0;
  InpPulse.BiasOffV := 5.0;
  InpPulse.PlasmaVp0V := 15.0;
  InpPulse.PressureArPa := 0.0;

  ResPulse := SolveBipolarSheath(InpPulse, 1.0e13, 45678);

  WeightSum := 0.0;
  for I := 0 to High(ResPulse.IonIedWeights) do
    WeightSum := WeightSum + ResPulse.IonIedWeights[I];
  Assert.AreEqual(1.0, WeightSum, 1.0e-9);

  HighPeakW := SumWeightsInRange(ResPulse, 93.0, 97.0);
  LowPeakW := SumWeightsInRange(ResPulse, 8.0, 12.0);
  Assert.AreEqual(0.6, HighPeakW, 0.02,
    Format('Pulsed-DC on-phase peak near 95 eV weight %.4f expected ~0.6', [HighPeakW]));
  Assert.AreEqual(0.4, LowPeakW, 0.02,
    Format('Pulsed-DC off-phase peak near 10 eV weight %.4f expected ~0.4', [LowPeakW]));

  InpPulseIns := InpPulse;
  InpPulseIns.IsInsulating := True;
  InpPulseIns.SubThicknessMm := 0.5;
  InpPulseIns.SubEpsilonR := 4.6;
  ResPulseIns := SolveBipolarSheath(InpPulseIns, 1.0e13, 45679);
  Assert.IsTrue(ResPulseIns.EffectivePosIonFluxMm2S > 0.0);
  Assert.IsTrue(ResPulseIns.SheathDropV > 0.0);

  InpRfIns := MakeBaseInput;
  InpRfIns.IsInsulating := True;
  InpRfIns.SubThicknessMm := 0.5;
  InpRfIns.SubEpsilonR := 4.6;
  InpRfIns.BiasMode := bmRF;
  InpRfIns.BiasFreqKHz := 13560.0;
  InpRfIns.BiasV := 100.0;
  InpRfIns.PlasmaVp0V := 15.0;
  InpRfIns.PressureArPa := 0.0;

  ResRfIns := SolveBipolarSheath(InpRfIns, 1.0e13, 45680);

  InpRfCond := InpRfIns;
  InpRfCond.IsInsulating := False;
  ResRfCond := SolveBipolarSheath(InpRfCond, 1.0e13, 45680);

  Vf := ComputeFloatingPotentialV(InpRfIns.PlasmaVp0V, InpRfIns.ElectronTempEv,
    ResRfIns.EffectiveIonMassAmu);
  Assert.IsTrue(ResRfIns.EffectiveSurfV < Vf, 'RF bias must establish negative DC self-bias below V_f');
  Assert.IsTrue(ResRfIns.EffectiveSurfV > ResRfCond.EffectiveSurfV,
    'Insulating glass capacitive divider must attenuate RF self-bias relative to conductive substrate');
  Assert.IsTrue(ResRfIns.RfBimodalWidthEv > 0.0, 'RF mode must produce positive RfBimodalWidthEv');
  Assert.IsTrue(ResRfIns.SheathDropV > 0.0);

  LowSaddleW := SumWeightsInRange(ResRfIns,
    ResRfIns.SheathDropV - 0.55 * ResRfIns.RfBimodalWidthEv - 1.5,
    ResRfIns.SheathDropV - 0.25 * ResRfIns.RfBimodalWidthEv + 1.5);
  HighSaddleW := SumWeightsInRange(ResRfIns,
    ResRfIns.SheathDropV + 0.25 * ResRfIns.RfBimodalWidthEv - 1.5,
    ResRfIns.SheathDropV + 0.55 * ResRfIns.RfBimodalWidthEv + 1.5);
  Assert.IsTrue((LowSaddleW > 0.15) and (HighSaddleW > 0.15),
    Format('RF IED must populate both bimodal saddle wings (low=%.3f, high=%.3f)',
      [LowSaddleW, HighSaddleW]));

  MeanRfE := MeanIedEnergy(ResRfIns);
  Assert.AreEqual(ResRfIns.SheathDropV, MeanRfE, 2.5,
    'Collisionless RF IED mean energy must track e*DeltaVs');
end;

procedure TSheathBipolarTests.TestV5PositiveBiasRegime3aVsRegime3b;
var
  Inp3a, Inp3b: TSheathInput;
  Res25, Res40, Res60, Res3b: TSheathResult;
begin
  Inp3a := MakeBaseInput;
  Inp3a.IsInsulating := False;
  Inp3a.BiasMode := bmDC;
  Inp3a.HolderAreaMm2 := 100.0;
  Inp3a.WallAreaMm2 := 100000.0;
  Inp3a.PlasmaVp0V := 15.0;
  Inp3a.ElectronTempEv := 2.5;
  Inp3a.PressureArPa := MTorrToPa(2.0);

  Inp3a.BiasV := 25.0;
  Res25 := SolveBipolarSheath(Inp3a, 1.0e13, 56781);
  Inp3a.BiasV := 40.0;
  Res40 := SolveBipolarSheath(Inp3a, 1.0e13, 56782);
  Inp3a.BiasV := 60.0;
  Res60 := SolveBipolarSheath(Inp3a, 1.0e13, 56783);

  Assert.IsTrue(0.001 < Res40.CriticalAreaRatioMuC,
    'Area ratio 0.001 must be below critical ratio mu_c');
  Assert.IsTrue(sfElectronSheathActive in Res40.Flags,
    'Regime 3a at +40 V must activate sfElectronSheathActive');
  Assert.IsFalse(sfGlobalAnodeLock in Res40.Flags);
  Assert.IsTrue(Res40.EffectiveSurfV > Res40.EffectiveVpV,
    'Regime 3a must have EffectiveSurfV > EffectiveVpV');
  Assert.IsTrue(Res40.SheathDropV < 0.0);
  Assert.IsTrue(Res40.ElectronHeatingWCm2 > 0.0,
    'Regime 3a must produce positive electron heating power density');
  Assert.IsTrue(Res40.ElectronFluxMm2S > 0.0);
  Assert.IsTrue(Res40.NegIonEnergyShiftEv > 0.0,
    'Regime 3a electron sheath must accelerate negative ions (NegIonEnergyShiftEv > 0)');
  Assert.AreEqual(Res40.EffectiveSurfV - Res40.EffectiveVpV, Res40.NegIonEnergyShiftEv, 1.0e-9);

  Assert.IsTrue(Res25.EffectivePosIonFluxMm2S < Res25.BohmIonFluxMm2S);
  Assert.IsTrue(Res25.EffectivePosIonFluxMm2S > Res40.EffectivePosIonFluxMm2S,
    'Positive-ion flux must decrease monotonically from +25 V to +40 V in Regime 3a');
  Assert.IsTrue(Res40.EffectivePosIonFluxMm2S > Res60.EffectivePosIonFluxMm2S,
    'Positive-ion flux must decrease monotonically from +40 V to +60 V in Regime 3a');
  Assert.IsTrue(Res60.ElectronHeatingWCm2 > Res40.ElectronHeatingWCm2,
    'Electron heating must increase with stronger positive bias in Regime 3a');

  Inp3b := Inp3a;
  Inp3b.HolderAreaMm2 := 5000.0;
  Inp3b.WallAreaMm2 := 100000.0;
  Inp3b.BiasV := 40.0;

  Res3b := SolveBipolarSheath(Inp3b, 1.0e13, 56784);
  Assert.IsTrue(0.05 >= Res3b.CriticalAreaRatioMuC,
    'Area ratio 0.05 must be >= critical ratio mu_c');
  Assert.IsTrue(sfGlobalAnodeLock in Res3b.Flags,
    'Regime 3b (rho_A >= mu_c) must set sfGlobalAnodeLock');
  Assert.IsFalse(sfElectronSheathActive in Res3b.Flags);
  Assert.IsTrue(Res3b.EffectiveVpV > Res3b.EffectiveSurfV,
    'Regime 3b global anode lock must hold EffectiveVpV > EffectiveSurfV');
  Assert.IsTrue(Res3b.SheathDropV > 0.0);
  Assert.IsTrue(Res3b.NegIonEnergyShiftEv < 0.0);
end;

procedure TSheathBipolarTests.TestApplySheathToProbeEadNegativeIonShiftAndIonAppend;
var
  InpNeg, InpPos: TSheathInput;
  SheathNeg, SheathPos: TSheathResult;
  ProbeNeg, ProbePos: TProbeEad3D;
  InitHighE, InitHighTheta, InitTiFlux, InitTiE, InitOminusFlux: Double;
  IdxTi, IdxOminus, IdxCnMinus, IdxArPlus, IdxN2Plus, IdxCx, K: Integer;
  SumCounts: Double;
begin
  InpNeg := MakeBaseInput;
  InpNeg.BiasMode := bmDC;
  InpNeg.BiasV := -100.0;
  InpNeg.PlasmaVp0V := 15.0;
  InpNeg.PressureArPa := MTorrToPa(3.5);
  InpNeg.PressureN2Pa := MTorrToPa(1.5);
  SheathNeg := SolveBipolarSheath(InpNeg, 1.0e13, 67891);

  ProbeNeg := MakeSyntheticProbe(4.0e11, 60.0, 6.0e11, 300.0, 20.0, 2.5e11, 250.0, 10.0);
  InitTiFlux := ProbeNeg.Species[0].FluxMm2S;
  InitTiE := ProbeNeg.Species[0].MeanEnergyEv;

  ApplySheathToProbeEad(SheathNeg, ProbeNeg);

  IdxTi := FindProbeSpecies(ProbeNeg, 'Ti', skTargetNeutral);
  Assert.IsTrue(IdxTi >= 0);
  Assert.AreEqual(InitTiFlux, ProbeNeg.Species[IdxTi].FluxMm2S, 1.0e-6);
  Assert.AreEqual(InitTiE, ProbeNeg.Species[IdxTi].MeanEnergyEv, 1.0e-9);

  IdxOminus := FindProbeSpecies(ProbeNeg, 'O-', skNegativeIon);
  Assert.IsTrue(IdxOminus >= 0);
  Assert.AreEqual(6.0e11, ProbeNeg.Species[IdxOminus].FluxMm2S, 1.0e9,
    '60 eV O- must be reflected by -115 eV barrier while 300 eV O- survives');
  Assert.IsTrue((ProbeNeg.Species[IdxOminus].MeanEnergyEv > 150.0) and
    (ProbeNeg.Species[IdxOminus].MeanEnergyEv < 220.0),
    Format('Decelerated 300 eV O- mean energy %.2f eV outside expected [150, 220] eV',
      [ProbeNeg.Species[IdxOminus].MeanEnergyEv]));
  Assert.IsTrue(ProbeNeg.Species[IdxOminus].MeanPolarRad > DegToRad(20.0),
    'Deceleration of oblique O- must increase polar angle away from normal');

  IdxArPlus := FindProbeSpecies(ProbeNeg, 'Ar+', skPositiveIon);
  IdxN2Plus := FindProbeSpecies(ProbeNeg, 'N2+', skPositiveIon);
  Assert.IsTrue((IdxArPlus >= 0) and (IdxN2Plus >= 0),
    'ApplySheathToProbeEad must append Ar+ and N2+ positive ion species');
  Assert.AreEqual(ShortInt(1), ProbeNeg.Species[IdxArPlus].ChargeSign);
  Assert.AreEqual(SheathNeg.EffectivePosIonFluxMm2S * SheathNeg.IonSpeciesFractions[0],
    ProbeNeg.Species[IdxArPlus].FluxMm2S, 1.0e8);
  Assert.IsTrue(ProbeNeg.Species[IdxArPlus].MeanPolarRad < 0.1,
    'Appended sheath positive ions must arrive near normal incidence');

  IdxCx := -1;
  SumCounts := 0.0;
  for IdxTi := 0 to High(ProbeNeg.Species) do
    if ProbeNeg.Species[IdxTi].Kind = skCxNeutral then
    begin
      if IdxCx < 0 then
        IdxCx := IdxTi;
      Assert.AreEqual(ShortInt(0), ProbeNeg.Species[IdxTi].ChargeSign);
      Assert.IsTrue(ProbeNeg.Species[IdxTi].MeanEnergyEv > 0.0);
      SumCounts := SumCounts + ProbeNeg.Species[IdxTi].FluxMm2S;
    end;
  Assert.IsTrue(IdxCx >= 0, 'ApplySheathToProbeEad must append fast CX neutral species');
  Assert.AreEqual(SheathNeg.CxNeutralFluxMm2S, SumCounts, 1.0e8);

  SumCounts := 0.0;
  for K := 0 to High(ProbeNeg.Species[IdxOminus].Counts3D) do
    SumCounts := SumCounts + ProbeNeg.Species[IdxOminus].Counts3D[K];
  Assert.AreEqual(ProbeNeg.Species[IdxOminus].FluxMm2S, SumCounts, 1.0e6);

  IdxCnMinus := FindProbeSpecies(ProbeNeg, 'CN-', skNegativeIon);
  Assert.IsTrue(IdxCnMinus >= 0);
  Assert.AreEqual(2.5e11, ProbeNeg.Species[IdxCnMinus].FluxMm2S, 1.0e8,
    '250 eV CN- must survive -115 eV barrier with unchanged flux');
  SumCounts := 0.0;
  for K := 0 to High(ProbeNeg.Species[IdxCnMinus].Counts3D) do
    SumCounts := SumCounts + ProbeNeg.Species[IdxCnMinus].Counts3D[K];
  Assert.AreEqual(ProbeNeg.Species[IdxCnMinus].FluxMm2S, SumCounts, 1.0e6,
    'CN- 3D histogram sum must equal its own FluxMm2S without O- cross-contamination');

  SumCounts := 0.0;
  for K := 0 to High(ProbeNeg.Species[IdxArPlus].Counts3D) do
    SumCounts := SumCounts + ProbeNeg.Species[IdxArPlus].Counts3D[K];
  Assert.AreEqual(ProbeNeg.Species[IdxArPlus].FluxMm2S, SumCounts, 1.0e6);

  SumCounts := 0.0;
  for K := 0 to High(ProbeNeg.Species[IdxCx].Counts3D) do
    SumCounts := SumCounts + ProbeNeg.Species[IdxCx].Counts3D[K];
  Assert.AreEqual(ProbeNeg.Species[IdxCx].FluxMm2S, SumCounts, 1.0e6);

  InpPos := MakeBaseInput;
  InpPos.BiasMode := bmDC;
  InpPos.BiasV := 40.0;
  InpPos.HolderAreaMm2 := 100.0;
  InpPos.WallAreaMm2 := 100000.0;
  InpPos.PlasmaVp0V := 15.0;
  InpPos.PressureArPa := MTorrToPa(2.0);
  SheathPos := SolveBipolarSheath(InpPos, 1.0e13, 67892);
  Assert.IsTrue(SheathPos.NegIonEnergyShiftEv > 0.0);

  ProbePos := MakeSyntheticProbe(0.0, 0.0, 5.0e11, 200.0, 30.0);
  InitOminusFlux := ProbePos.Species[1].FluxMm2S;
  InitHighE := ProbePos.Species[1].MeanEnergyEv;
  InitHighTheta := ProbePos.Species[1].MeanPolarRad;

  ApplySheathToProbeEad(SheathPos, ProbePos);

  IdxOminus := FindProbeSpecies(ProbePos, 'O-', skNegativeIon);
  Assert.IsTrue(IdxOminus >= 0);
  Assert.AreEqual(InitOminusFlux, ProbePos.Species[IdxOminus].FluxMm2S, 1.0e6,
    'Regime 3a positive sheath must transmit all negative ions without reflection');
  Assert.AreEqual(InitHighE + SheathPos.NegIonEnergyShiftEv,
    ProbePos.Species[IdxOminus].MeanEnergyEv, 1.0e-3,
    'Regime 3a positive sheath must accelerate O- by +NegIonEnergyShiftEv');
  Assert.IsTrue(ProbePos.Species[IdxOminus].MeanPolarRad < InitHighTheta,
    'Normal acceleration of oblique O- must focus polar angle toward normal');
end;

procedure TSheathBipolarTests.TestContinuousAnodeBalanceInsulatingPulsedDcRfBesselAndPhaseNegIons;
var
  Inp, InpRf, InpIns40, InpIns1, InpPulse, InpMix: TSheathInput;
  ResPrev, ResCurr, ResDef, ResRf, ResIns40, ResIns1, ResPulse, ResMix: TSheathResult;
  VStep, PrevVp, MaxJump, ExpectedSurfV, TauI, ExpectedDeltaE: Double;
  MPlusPeakFrac, ArPlusPeakFrac: Double;
  Probe: TProbeEad3D;
  I, IdxOminus: Integer;
begin
  Inp := MakeBaseInput;
  Inp.BiasMode := bmDC;
  Inp.HolderAreaMm2 := 100.0;
  Inp.WallAreaMm2 := 100000.0;
  Inp.PressureArPa := 0.0;
  MaxJump := 0.0;
  PrevVp := 0.0;
  for I := 0 to 30 do
  begin
    VStep := 8.0 + 0.5 * I;
    Inp.BiasV := VStep;
    ResCurr := SolveBipolarSheath(Inp, 1.0e13, 91000 + UInt64(I));
    if I > 0 then
      MaxJump := Max(MaxJump, Abs(ResCurr.EffectiveVpV - PrevVp));
    PrevVp := ResCurr.EffectiveVpV;
    ResPrev := ResCurr;
  end;
  Assert.IsTrue(ResPrev.EffectiveVpV > 15.0);
  Assert.IsTrue(MaxJump < 0.75,
    Format('Vp discontinuity %.3f V per 0.5 V step across Vp0', [MaxJump]));

  Inp.HolderAreaMm2 := 2500.0;
  Inp.WallAreaMm2 := 400000.0;
  Inp.BiasV := 50.0;
  ResDef := SolveBipolarSheath(Inp, 1.0e13, 91050);
  Assert.IsTrue(sfGlobalAnodeLock in ResDef.Flags);
  Assert.IsTrue((ResDef.SheathDropV >= 0.05) and (ResDef.SheathDropV <= 1.0),
    Format('Default project anode-locked SheathDropV=%.3f V outside [0.05, 1.0] V', [ResDef.SheathDropV]));

  InpIns40 := MakeBaseInput;
  InpIns40.IsInsulating := True;
  InpIns40.SubThicknessMm := 0.5;
  InpIns40.SubEpsilonR := 4.6;
  InpIns40.BiasMode := bmPulsedDC;
  InpIns40.BiasV := -100.0;
  InpIns40.BiasOffV := 40.0;
  InpIns40.BiasDuty := 0.5;
  InpIns40.BiasFreqKHz := 40.0;
  InpIns40.PressureArPa := 0.0;
  ResIns40 := SolveBipolarSheath(InpIns40, 1.0e13, 91100);
  Assert.IsFalse(sfElectronSheathActive in ResIns40.Flags,
    'Insulating pulsed-DC must not enter a persistent +53 V electron sheath');

  InpIns1 := InpIns40;
  InpIns1.BiasFreqKHz := 1.0;
  ResIns1 := SolveBipolarSheath(InpIns1, 1.0e13, 91101);
  Assert.IsTrue(MeanIedEnergy(ResIns40) > MeanIedEnergy(ResIns1),
    Format('40 kHz insulating pulsed-DC mean E (%.2f eV) must exceed 1 kHz (%.2f eV)',
      [MeanIedEnergy(ResIns40), MeanIedEnergy(ResIns1)]));

  InpRf := MakeBaseInput;
  InpRf.IsInsulating := False;
  InpRf.BiasMode := bmRF;
  InpRf.BiasV := 100.0;
  InpRf.BiasFreqKHz := 13560.0;
  InpRf.PressureArPa := 0.0;
  ResRf := SolveBipolarSheath(InpRf, 1.0e13, 91200);
  ExpectedSurfV := ComputeFloatingPotentialV(InpRf.PlasmaVp0V, InpRf.ElectronTempEv, ResRf.EffectiveIonMassAmu) -
    InpRf.ElectronTempEv * (40.0 - 0.5 * Ln(2.0 * Pi * 40.0));
  Assert.AreEqual(ExpectedSurfV, ResRf.EffectiveSurfV, 0.5,
    'Conductive RF self-bias must follow Te * ln(I0(Vrf/Te))');
  TauI := 3.0 * (ResRf.SheathThicknessMm * 1.0e-3) /
    Sqrt((2.0 * E_CHARGE_C * ResRf.SheathDropV) / (ResRf.EffectiveIonMassAmu * AMU_KG));
  ExpectedDeltaE := (8.0 * 100.0) / (2.0 * Pi * 13560.0e3 * TauI);
  Assert.AreEqual(ExpectedDeltaE, ResRf.RfBimodalWidthEv, ExpectedDeltaE * 0.02);

  InpMix := MakeBaseInput;
  InpMix.BiasMode := bmDC;
  InpMix.BiasV := -120.0;
  InpMix.PressureArPa := MTorrToPa(8.0);
  InpMix.MetalIonFrac := 0.15;
  ResMix := SolveBipolarSheath(InpMix, 1.0e13, 91300);
  MPlusPeakFrac := 0.0;
  ArPlusPeakFrac := 0.0;
  for I := 0 to High(ResMix.IonIedBinsEv) do
    if (ResMix.IonIedBinsEv[I] >= 133.0) and (ResMix.IonIedBinsEv[I] <= 137.0) then
    begin
      MPlusPeakFrac := MPlusPeakFrac + ResMix.SpeciesIedWeights[1][I];
      ArPlusPeakFrac := ArPlusPeakFrac + ResMix.SpeciesIedWeights[0][I];
    end;
  Assert.IsTrue(MPlusPeakFrac > 0.99,
    Format('M+ species IED must stay collisionless (>0.99), got %.4f', [MPlusPeakFrac]));
  Assert.IsTrue(ArPlusPeakFrac < 0.85,
    Format('Ar+ species IED at 8 mTorr must show CX attenuation (<0.85), got %.4f', [ArPlusPeakFrac]));

  InpPulse := MakeBaseInput;
  InpPulse.IsInsulating := False;
  InpPulse.BiasMode := bmPulsedDC;
  InpPulse.BiasV := -100.0;
  InpPulse.BiasOffV := 5.0;
  InpPulse.BiasDuty := 0.5;
  InpPulse.PressureArPa := 0.0;
  ResPulse := SolveBipolarSheath(InpPulse, 1.0e13, 91400);
  Probe := MakeSyntheticProbe(1.0e12, 50.0, 0.0, 300.0, 0.0);
  ApplySheathToProbeEad(ResPulse, Probe);
  IdxOminus := FindProbeSpecies(Probe, 'O-', skNegativeIon);
  Assert.IsTrue(IdxOminus >= 0);
  Assert.AreEqual(0.5e12, Probe.Species[IdxOminus].FluxMm2S, 5.0e10,
    'Phase-resolved pulsed-DC must transmit 50 eV O- during the +5 V off-phase');
end;

procedure TSheathBipolarTests.TestRfBulkPlasmaOscillationSiVsGlassAndLimits;
var
  InpBase, InpZero, InpSi, InpGlassDense, InpGlassBase, InpOx, InpSiWall: TSheathInput;
  InpThick, InpFloat, InpRf0, InpRf50, InpPulse0, InpPulse50: TSheathInput;
  ResBase, ResZero, ResSi, ResGlassDense, ResGlassBase, ResOx, ResSiWall: TSheathResult;
  ResThick, ResFloat, ResRf0, ResRf50, ResPulse0, ResPulse50: TSheathResult;
  FloatingDrop: Double;
begin
  InpBase := MakeBaseInput;
  InpBase.BiasMode := bmDC;
  InpBase.BiasV := 0.0;
  InpBase.IsInsulating := False;
  InpZero := InpBase;
  InpZero.RfVpAmplitudeV := 0.0;
  ResBase := SolveBipolarSheath(InpBase, 1.0e13, 92001);
  ResZero := SolveBipolarSheath(InpZero, 1.0e13, 92001);
  Assert.AreEqual(ResBase.EffectiveVpV, ResZero.EffectiveVpV, 1.0e-12);
  Assert.AreEqual(ResBase.SheathDropV, ResZero.SheathDropV, 1.0e-12);
  Assert.AreEqual(ResBase.RfBimodalWidthEv, ResZero.RfBimodalWidthEv, 1.0e-12);

  InpSi := MakeBaseInput;
  InpSi.BiasMode := bmDC;
  InpSi.BiasV := 0.0;
  InpSi.IsInsulating := False;
  InpSi.PlasmaVp0V := 15.0;
  InpSi.ElectronTempEv := 2.5;
  InpSi.RfVpAmplitudeV := 50.0;
  ResSi := SolveBipolarSheath(InpSi, 1.0e13, 92010);
  Assert.IsTrue(ResSi.SheathDropV > 55.0,
    Format('Grounded conductive Si under 50 V RF plasma must exceed 55 V, got %.2f V', [ResSi.SheathDropV]));
  Assert.IsTrue(ResSi.RfBimodalWidthEv > 0.0,
    'Grounded conductive Si under RF plasma must exhibit non-zero RF bimodal width');

  InpGlassDense := InpSi;
  InpGlassDense.IsInsulating := True;
  InpGlassDense.SubThicknessMm := 1.2;
  InpGlassDense.SubEpsilonR := 4.6;
  InpGlassDense.NiScale := 1.0e17;
  ResGlassDense := SolveBipolarSheath(InpGlassDense, 1.0e13, 92011);
  Assert.IsTrue(sfInsulatingDcClamped in ResGlassDense.Flags);
  Assert.IsTrue((ResGlassDense.SheathDropV >= 20.0) and (ResGlassDense.SheathDropV <= 38.0),
    Format('1.2 mm glass at Ni=1e17 under 50 V RF plasma expected in [20, 38] V, got %.2f V',
      [ResGlassDense.SheathDropV]));
  Assert.IsTrue(ResGlassDense.SheathDropV < ResSi.SheathDropV - 20.0,
    Format('1.2 mm glass (%.2f V) must be >20 V below conductive Si (%.2f V)',
      [ResGlassDense.SheathDropV, ResSi.SheathDropV]));

  InpGlassBase := InpSi;
  InpGlassBase.IsInsulating := True;
  InpGlassBase.SubThicknessMm := 1.2;
  InpGlassBase.SubEpsilonR := 4.6;
  ResGlassBase := SolveBipolarSheath(InpGlassBase, 1.0e13, 92012);
  Assert.IsTrue(ResGlassBase.SheathDropV < ResSi.SheathDropV - 10.0,
    Format('1.2 mm glass at Ni=1e16 (%.2f V) must drop >10 V below conductive Si (%.2f V)',
      [ResGlassBase.SheathDropV, ResSi.SheathDropV]));

  FloatingDrop := ResSi.EffectiveVpV - ComputeFloatingPotentialV(
    ResSi.EffectiveVpV, InpSi.ElectronTempEv, ResSi.EffectiveIonMassAmu);

  InpSiWall := InpSi;
  InpSiWall.PlasmaVp0V := FloatingDrop;
  ResSiWall := SolveBipolarSheath(InpSiWall, 1.0e13, 92013);

  InpOx := InpSiWall;
  InpOx.IsInsulating := True;
  InpOx.SubThicknessMm := 2.0e-6;
  InpOx.SubEpsilonR := 3.9;
  ResOx := SolveBipolarSheath(InpOx, 1.0e13, 92014);
  Assert.IsTrue(Abs(ResOx.SheathDropV - ResSiWall.SheathDropV) < 0.5,
    Format('2 nm native oxide (%.2f V) must stay within 0.5 V of conductive Si (%.2f V)',
      [ResOx.SheathDropV, ResSiWall.SheathDropV]));

  InpThick := InpSi;
  InpThick.IsInsulating := True;
  InpThick.SubThicknessMm := 20.0;
  InpThick.SubEpsilonR := 4.6;
  ResThick := SolveBipolarSheath(InpThick, 1.0e13, 92015);
  Assert.IsTrue(ResThick.SheathDropV < FloatingDrop + 6.0,
    Format('20 mm thick insulator must approach floating drop %.2f V, got %.2f V',
      [FloatingDrop, ResThick.SheathDropV]));

  InpFloat := InpSi;
  InpFloat.BiasMode := bmFloating;
  ResFloat := SolveBipolarSheath(InpFloat, 1.0e13, 92016);
  Assert.AreEqual(FloatingDrop, ResFloat.SheathDropV, 0.25,
    'Floating substrate must ride with RF plasma oscillation at 5.18 Te');
  Assert.AreEqual(0.0, ResFloat.RfBimodalWidthEv, 1.0e-12);

  InpRf0 := MakeBaseInput;
  InpRf0.BiasMode := bmRF;
  InpRf0.BiasV := 60.0;
  InpRf0.BiasFreqKHz := 13560.0;
  InpRf0.IsInsulating := False;
  InpRf50 := InpRf0;
  InpRf50.RfVpAmplitudeV := 50.0;
  ResRf0 := SolveBipolarSheath(InpRf0, 1.0e13, 92017);
  ResRf50 := SolveBipolarSheath(InpRf50, 1.0e13, 92017);
  Assert.IsTrue(ResRf50.SheathDropV > ResRf0.SheathDropV + 10.0);

  InpPulse0 := MakeBaseInput;
  InpPulse0.BiasMode := bmPulsedDC;
  InpPulse0.BiasV := -50.0;
  InpPulse0.BiasOffV := 0.0;
  InpPulse0.BiasDuty := 0.5;
  InpPulse0.IsInsulating := False;
  InpPulse50 := InpPulse0;
  InpPulse50.RfVpAmplitudeV := 50.0;
  ResPulse0 := SolveBipolarSheath(InpPulse0, 1.0e13, 92018);
  ResPulse50 := SolveBipolarSheath(InpPulse50, 1.0e13, 92018);
  Assert.IsTrue(ResPulse50.SheathDropV > ResPulse0.SheathDropV + 30.0);
  Assert.IsTrue(ResPulse50.RfBimodalWidthEv > 0.0);
end;

initialization
  TDUnitX.RegisterTestFixture(TSheathBipolarTests);

end.
