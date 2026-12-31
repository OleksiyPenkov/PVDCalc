unit Test.TargetBCA;

interface

uses
  System.SysUtils, System.IOUtils, System.Math, System.Classes,
  DUnitX.TestFramework,
  PVDCalc.Types, PVDCalc.Materials, PVDCalc.BergReactive, PVDCalc.TargetBCA;

type
  [TestFixture]
  TTargetBCATests = class
  private
    FLib: TMaterialLibrary;
    function FindFluxPair(const APairs: TArray<TSpeciesFluxPair>;
      const AName: string; out APair: TSpeciesFluxPair): Boolean;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;

    [Test]
    procedure TestB4CEmitsSeparateElementalBAndC;
    [Test]
    procedure TestThompsonEnergyAndYamamuraAngleBounds;
    [Test]
    procedure TestHeavyTargetReflectedArVsLightTarget;
    [Test]
    procedure TestNitrogenNoAtomicNegIonAndCnOption;
    [Test]
    procedure TestBFieldCsvImportUnitConversion;
    [Test]
    procedure TestMultiCollisionReflectionTailSurfacePhaseAndDualNegIons;
    [Test]
    procedure TestReflectionMatchesTrimSpArOnWAndC;
    [Test]
    procedure TestYamamuraYieldScaleAndNonReactiveVoltage;
  end;

implementation

procedure TTargetBCATests.Setup;
begin
  FLib := TMaterialLibrary.Create;
  FLib.LoadFromFile(ResolveDataFilePath('materials.json'));
end;

procedure TTargetBCATests.TearDown;
begin
  FLib.Free;
  FLib := nil;
end;

function TTargetBCATests.FindFluxPair(const APairs: TArray<TSpeciesFluxPair>;
  const AName: string; out APair: TSpeciesFluxPair): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(APairs) do
  begin
    if SameText(APairs[I].SpeciesName, AName) then
    begin
      APair := APairs[I];
      Exit(True);
    end;
  end;
  APair := Default(TSpeciesFluxPair);
  Result := False;
end;

procedure TTargetBCATests.TestB4CEmitsSeparateElementalBAndC;
var
  B4CMat, SiMat: TMaterialEntry;
  Berg: TBergState;
  Rates: TTargetEmissionRates;
  PairB, PairC, PairDummy, PairSi, PairO, PairN: TSpeciesFluxPair;
  Rt: TRacetrackProfile;
  Rng: TXoshiro256;
  P: TBirthParticle;
  IonRate, ExpectedO, ExpectedN: Double;
begin
  Assert.IsTrue(FLib.FindBySymbol('B4C', B4CMat));

  Berg := Default(TBergState);
  Berg.DischargeVoltageV := B4CMat.MetallicVoltageV;
  Berg.EffectiveMetalYield := B4CMat.MetallicYieldAt500eV;

  Rates := ComputeTargetEmissionRates(B4CMat, Berg, 0.5, 0.3);
  Assert.AreEqual<Integer>(2, Length(Rates.SputteredRatesPerS));
  Assert.IsFalse(FindFluxPair(Rates.SputteredRatesPerS, 'B4C', PairDummy));
  Assert.IsTrue(FindFluxPair(Rates.SputteredRatesPerS, 'B', PairB));
  Assert.IsTrue(FindFluxPair(Rates.SputteredRatesPerS, 'C', PairC));

  Assert.AreEqual(5, PairB.AtomicNumberZ);
  Assert.AreEqual(10.811, PairB.MassAmu, 1e-6);
  Assert.AreEqual<ShortInt>(0, PairB.ChargeSign);
  Assert.IsTrue(PairB.Kind = skTargetNeutral);

  Assert.AreEqual(6, PairC.AtomicNumberZ);
  Assert.AreEqual(12.011, PairC.MassAmu, 1e-6);
  Assert.AreEqual<ShortInt>(0, PairC.ChargeSign);
  Assert.IsTrue(PairC.Kind = skTargetNeutral);

  Assert.IsTrue(PairB.FluxPerS > 0.0);
  Assert.IsTrue(PairC.FluxPerS > 0.0);
  Assert.AreEqual(4.0, PairB.FluxPerS / PairC.FluxPerS, 1e-12);

  Rt := CreateGaussianRacetrack(38.1, 20.0, 5.0);
  Rng.Seed(42);
  P := SampleTargetParticle(Rng, B4CMat, Rt, Berg, Rates, skTargetNeutral, 'B');
  Assert.AreEqual<string>('B', P.SpeciesName);
  Assert.AreEqual(5, P.AtomicNumberZ);
  Assert.AreEqual(10.811, P.MassAmu, 1e-6);
  Assert.AreEqual<ShortInt>(0, P.ChargeSign);
  Assert.IsTrue(P.SpeciesKind = skTargetNeutral);
  Assert.IsTrue(P.EnergyEv > 0.0);
  Assert.IsTrue(P.DirLocal.Z > 0.0);
  Assert.AreEqual(0.0, P.PosLocalMm.Z, 1e-12);
  Assert.IsTrue(Hypot(P.PosLocalMm.X, P.PosLocalMm.Y) <= 38.1 + 1e-9);

  P := SampleTargetParticle(Rng, B4CMat, Rt, Berg, Rates, skTargetNeutral, 'C');
  Assert.AreEqual<string>('C', P.SpeciesName);
  Assert.AreEqual(6, P.AtomicNumberZ);
  Assert.AreEqual(12.011, P.MassAmu, 1e-6);
  Assert.AreEqual<ShortInt>(0, P.ChargeSign);
  Assert.IsTrue(P.EnergyEv > 0.0);
  Assert.IsTrue(P.DirLocal.Z > 0.0);

  Assert.IsTrue(FLib.FindBySymbol('Si', SiMat));
  Berg := Default(TBergState);
  Berg.ThetaTargetO := 0.5;
  Berg.ThetaTargetN := 0.3;
  Berg.DischargeVoltageV := 450.0;
  Berg.EffectiveMetalYield := 0.2 * SiMat.MetallicYieldAt500eV;
  Berg.EffectiveOxideYield := 0.5 * SiMat.Oxide.SputterYieldAt500eV;
  Berg.EffectiveNitrideYield := 0.3 * SiMat.Nitride.SputterYieldAt500eV;
  Rates := ComputeTargetEmissionRates(SiMat, Berg, 0.8, 0.3);

  Assert.IsTrue(FindFluxPair(Rates.SputteredRatesPerS, 'Si', PairSi));
  Assert.IsTrue(FindFluxPair(Rates.SputteredRatesPerS, 'O', PairO));
  Assert.IsTrue(FindFluxPair(Rates.SputteredRatesPerS, 'N', PairN));
  Assert.AreEqual(8, PairO.AtomicNumberZ);
  Assert.AreEqual(15.999, PairO.MassAmu, 1e-6);
  Assert.AreEqual(7, PairN.AtomicNumberZ);
  Assert.AreEqual(14.007, PairN.MassAmu, 1e-6);

  IonRate := 0.8 / (E_CHARGE_C * (1.0 + Max(0.0, SiMat.GammaSEE)));
  ExpectedO := IonRate * Berg.EffectiveOxideYield * (SiMat.Oxide.ReactiveStoichY / SiMat.Oxide.MetalStoichX);
  ExpectedN := IonRate * Berg.EffectiveNitrideYield * (SiMat.Nitride.ReactiveStoichY / SiMat.Nitride.MetalStoichX);
  Assert.AreEqual(ExpectedO, PairO.FluxPerS, ExpectedO * 1e-12);
  Assert.AreEqual(ExpectedN, PairN.FluxPerS, ExpectedN * 1e-12);
end;

procedure TTargetBCATests.TestThompsonEnergyAndYamamuraAngleBounds;
const
  SAMPLE_COUNT = 200000;
  NUM_BINS = 80;
  BIN_WIDTH_EV = 0.25;
  MASS_AR_AMU = 39.948;
var
  SiMat: TMaterialEntry;
  Berg, BergLowV, BergHighV: TBergState;
  Rates, RatesLowV, RatesHighV: TTargetEmissionRates;
  Rt: TRacetrackProfile;
  Rng: TXoshiro256;
  P: TBirthParticle;
  Hist: array[0..NUM_BINS - 1] of Integer;
  I, BinIdx, PeakBin, PeakCount: Integer;
  Emax, PeakEnergy, ExpectedPeak, ScanE, ScanF, BestF, MeanCosLow, MeanCosHigh: Double;
begin
  Assert.IsTrue(FLib.FindBySymbol('Si', SiMat));
  Rt := CreateGaussianRacetrack(38.1, 20.0, 5.0);

  Berg := Default(TBergState);
  Berg.DischargeVoltageV := 500.0;
  Berg.EffectiveMetalYield := SiMat.MetallicYieldAt500eV;
  Rates := ComputeTargetEmissionRates(SiMat, Berg, 0.5, 0.3);

  Emax := ComputeBackwardRecoilEmaxEv(MASS_AR_AMU, SiMat.MassAmu, 500.0, SiMat.SurfaceBindingEv);

  FillChar(Hist, SizeOf(Hist), 0);
  Rng.Seed(20260418);

  for I := 1 to SAMPLE_COUNT do
  begin
    P := SampleTargetParticle(Rng, SiMat, Rt, Berg, Rates, skTargetNeutral, 'Si');
    Assert.IsTrue((P.EnergyEv > 0.0) and (P.EnergyEv <= Emax + 1e-9));
    Assert.IsTrue(P.DirLocal.Z > 0.0);
    Assert.AreEqual(1.0, P.DirLocal.Norm, 1e-12);
    Assert.AreEqual(0.0, P.PosLocalMm.Z, 1e-12);
    Assert.IsTrue(Hypot(P.PosLocalMm.X, P.PosLocalMm.Y) <= 38.1 + 1e-9);

    BinIdx := Trunc(P.EnergyEv / BIN_WIDTH_EV);
    if (BinIdx >= 0) and (BinIdx < NUM_BINS) then
      Inc(Hist[BinIdx]);
  end;

  PeakBin := 0;
  PeakCount := -1;
  for I := 0 to NUM_BINS - 1 do
  begin
    if Hist[I] > PeakCount then
    begin
      PeakCount := Hist[I];
      PeakBin := I;
    end;
  end;

  PeakEnergy := (PeakBin + 0.5) * BIN_WIDTH_EV;
  ExpectedPeak := 0.5 * SiMat.SurfaceBindingEv;
  BestF := -1.0;
  for I := 0 to 500 do
  begin
    ScanE := (0.1 + 0.5 * (I / 500.0)) * SiMat.SurfaceBindingEv;
    ScanF := (ScanE / Power(ScanE + SiMat.SurfaceBindingEv, 3.0)) *
      (1.0 - Sqrt((ScanE + SiMat.SurfaceBindingEv) / (Emax + SiMat.SurfaceBindingEv)));
    if ScanF > BestF then
    begin
      BestF := ScanF;
      ExpectedPeak := ScanE;
    end;
  end;
  Assert.IsTrue((ExpectedPeak > 0.40 * SiMat.SurfaceBindingEv) and
    (ExpectedPeak < 0.50 * SiMat.SurfaceBindingEv),
    Format('Expected backward-recoil mode %.3f eV outside (0.40*Us, 0.50*Us)', [ExpectedPeak]));
  Assert.IsTrue(Abs(PeakEnergy - ExpectedPeak) / ExpectedPeak <= 0.12,
    Format('Thompson peak %.3f eV outside 12%% of expected mode=%.3f eV', [PeakEnergy, ExpectedPeak]));

  BergLowV := Berg;
  BergLowV.DischargeVoltageV := 200.0;
  RatesLowV := ComputeTargetEmissionRates(SiMat, BergLowV, 0.5, 0.3);

  BergHighV := Berg;
  BergHighV.DischargeVoltageV := 1200.0;
  RatesHighV := ComputeTargetEmissionRates(SiMat, BergHighV, 0.5, 0.3);

  MeanCosLow := 0.0;
  MeanCosHigh := 0.0;
  Rng.Seed(777);
  for I := 1 to 20000 do
  begin
    P := SampleTargetParticle(Rng, SiMat, Rt, BergLowV, RatesLowV, skTargetNeutral, 'Si');
    MeanCosLow := MeanCosLow + P.DirLocal.Z;
    P := SampleTargetParticle(Rng, SiMat, Rt, BergHighV, RatesHighV, skTargetNeutral, 'Si');
    MeanCosHigh := MeanCosHigh + P.DirLocal.Z;
  end;
  MeanCosLow := MeanCosLow / 20000.0;
  MeanCosHigh := MeanCosHigh / 20000.0;
  Assert.IsTrue(MeanCosHigh > MeanCosLow + 0.04);
end;

procedure TTargetBCATests.TestHeavyTargetReflectedArVsLightTarget;
const
  HeavySymbols: array[0..2] of string = ('W', 'Ru', 'Mo');
  LightSymbols: array[0..2] of string = ('C', 'B4C', 'B');
  MASS_AR_AMU = 39.948;
  SAMPLE_COUNT = 20000;
var
  Mat: TMaterialEntry;
  Berg: TBergState;
  RatesW, RatesC, Rates: TTargetEmissionRates;
  Rt: TRacetrackProfile;
  Rng: TXoshiro256;
  P: TBirthParticle;
  IonRate, Rn, MeanE, EMaxKinematic: Double;
  I, K: Integer;
begin
  Rt := CreateGaussianRacetrack(38.1, 20.0, 5.0);

  for K := Low(HeavySymbols) to High(HeavySymbols) do
  begin
    Assert.IsTrue(FLib.FindBySymbol(HeavySymbols[K], Mat));
    Berg := Default(TBergState);
    Berg.DischargeVoltageV := 500.0;
    Berg.EffectiveMetalYield := Mat.MetallicYieldAt500eV;

    Rates := ComputeTargetEmissionRates(Mat, Berg, 1.0, 0.3);
    if HeavySymbols[K] = 'W' then
      RatesW := Rates;

    IonRate := 1.0 / (E_CHARGE_C * (1.0 + Max(0.0, Mat.GammaSEE)));
    Rn := Rates.ReflectedArRatePerS / IonRate;
    Assert.IsTrue(Rn > 0.10,
      Format('Expected heavy target %s R_N > 0.10, got %.4f', [HeavySymbols[K], Rn]));

    EMaxKinematic := Sqr((Mat.MassAmu - MASS_AR_AMU) / (Mat.MassAmu + MASS_AR_AMU)) * 500.0;
    MeanE := 0.0;
    Rng.Seed(1000 + UInt64(K));
    for I := 1 to SAMPLE_COUNT do
    begin
      P := SampleTargetParticle(Rng, Mat, Rt, Berg, Rates, skReflectedGas, 'Ar');
      Assert.AreEqual<string>('Ar', P.SpeciesName);
      Assert.AreEqual(18, P.AtomicNumberZ);
      Assert.AreEqual(MASS_AR_AMU, P.MassAmu, 1e-6);
      Assert.AreEqual<ShortInt>(0, P.ChargeSign);
      Assert.IsTrue(P.SpeciesKind = skReflectedGas);
      Assert.IsTrue(P.DirLocal.Z > 0.0);
      Assert.IsTrue((P.EnergyEv > 0.0) and (P.EnergyEv <= 500.0 + 1e-9));
      MeanE := MeanE + P.EnergyEv;
    end;
    MeanE := MeanE / SAMPLE_COUNT;
    Assert.IsTrue((MeanE > 40.0) and (MeanE < 500.0) and (EMaxKinematic > 0.0),
      Format('Expected heavy target %s reflected Ar mean energy > 40 eV, got %.2f eV',
        [HeavySymbols[K], MeanE]));
  end;

  for K := Low(LightSymbols) to High(LightSymbols) do
  begin
    Assert.IsTrue(FLib.FindBySymbol(LightSymbols[K], Mat));
    Berg := Default(TBergState);
    Berg.DischargeVoltageV := 500.0;
    Berg.EffectiveMetalYield := Mat.MetallicYieldAt500eV;

    Rates := ComputeTargetEmissionRates(Mat, Berg, 1.0, 0.3);
    if LightSymbols[K] = 'C' then
      RatesC := Rates;

    Rn := Rates.ReflectedArRatePerS / IonRate;
    Assert.IsTrue(Rn < 0.01,
      Format('Expected light target %s R_N < 0.01, got %.5f', [LightSymbols[K], Rn]));
  end;

  Assert.IsTrue(RatesW.ReflectedArRatePerS > 10.0 * RatesC.ReflectedArRatePerS);
end;

procedure TTargetBCATests.TestNitrogenNoAtomicNegIonAndCnOption;
const
  SAMPLE_COUNT = 10000;
var
  TiMat, SiMat, B4CMat: TMaterialEntry;
  Berg: TBergState;
  Rates: TTargetEmissionRates;
  Rt: TRacetrackProfile;
  Rng: TXoshiro256;
  P: TBirthParticle;
  MeanE, MeanCos: Double;
  I: Integer;
begin
  Rt := CreateGaussianRacetrack(38.1, 20.0, 5.0);

  Assert.IsTrue(FLib.FindBySymbol('Ti', TiMat));
  Berg := Default(TBergState);
  Berg.ThetaTargetO := 0.0;
  Berg.ThetaTargetN := 0.9;
  Berg.PartialPressureO2Pa := 0.0;
  Berg.PartialPressureN2Pa := 0.08;
  Berg.DischargeVoltageV := TiMat.Nitride.DischargeVoltageV;
  Berg.EffectiveMetalYield := 0.1 * TiMat.MetallicYieldAt500eV;
  Berg.EffectiveNitrideYield := 0.9 * TiMat.Nitride.SputterYieldAt500eV;

  Rates := ComputeTargetEmissionRates(TiMat, Berg, 0.8, 0.30);
  Assert.AreEqual(0.0, Rates.NegIonRatePerS, 1e-15);
  Assert.AreEqual<string>('none', Rates.NegIonSpecies);
  Assert.AreEqual(0.0, Rates.ReflectedORatePerS, 1e-15);
  Assert.IsTrue(Rates.ReflectedNRatePerS > 0.0);
  Assert.AreEqual(0.0, ComputeTargetEmissionRates(TiMat, Berg, 0.8, 0.30, 0.05).NegIonRatePerS, 1e-15);

  MeanE := 0.0;
  Rng.Seed(301);
  for I := 1 to SAMPLE_COUNT do
  begin
    P := SampleTargetParticle(Rng, TiMat, Rt, Berg, Rates, skReflectedGas, 'N');
    Assert.AreEqual<string>('N', P.SpeciesName);
    Assert.AreEqual(7, P.AtomicNumberZ);
    Assert.AreEqual(14.007, P.MassAmu, 1e-6);
    Assert.AreEqual<ShortInt>(0, P.ChargeSign);
    Assert.IsTrue(P.DirLocal.Z > 0.0);
    MeanE := MeanE + P.EnergyEv;
  end;
  MeanE := MeanE / SAMPLE_COUNT;
  Assert.IsTrue((MeanE >= 20.0) and (MeanE <= 250.0),
    Format('Ti reflected N mean energy %.2f eV outside [20, 250] eV', [MeanE]));

  Assert.IsTrue(FLib.FindBySymbol('Si', SiMat));
  Berg := Default(TBergState);
  Berg.ThetaTargetO := 0.0;
  Berg.ThetaTargetN := 0.9;
  Berg.PartialPressureO2Pa := 0.0;
  Berg.PartialPressureN2Pa := 0.08;
  Berg.DischargeVoltageV := SiMat.Nitride.DischargeVoltageV;
  Berg.EffectiveMetalYield := 0.1 * SiMat.MetallicYieldAt500eV;
  Berg.EffectiveNitrideYield := 0.9 * SiMat.Nitride.SputterYieldAt500eV;

  Rates := ComputeTargetEmissionRates(SiMat, Berg, 0.8, 0.30);
  Assert.AreEqual(0.0, Rates.NegIonRatePerS, 1e-15);
  Assert.AreEqual<string>('none', Rates.NegIonSpecies);
  Assert.IsTrue(Rates.ReflectedNRatePerS > 0.0);

  MeanE := 0.0;
  Rng.Seed(302);
  for I := 1 to SAMPLE_COUNT do
  begin
    P := SampleTargetParticle(Rng, SiMat, Rt, Berg, Rates, skReflectedGas, 'N');
    Assert.AreEqual<string>('N', P.SpeciesName);
    Assert.AreEqual(7, P.AtomicNumberZ);
    Assert.AreEqual(14.007, P.MassAmu, 1e-6);
    Assert.IsTrue(P.DirLocal.Z > 0.0);
    MeanE := MeanE + P.EnergyEv;
  end;
  MeanE := MeanE / SAMPLE_COUNT;
  Assert.IsTrue((MeanE >= 20.0) and (MeanE <= 250.0),
    Format('Si reflected N mean energy %.2f eV outside [20, 250] eV', [MeanE]));

  Assert.IsTrue(FLib.FindBySymbol('B4C', B4CMat));
  Berg := Default(TBergState);
  Berg.ThetaTargetO := 0.0;
  Berg.ThetaTargetN := 0.8;
  Berg.PartialPressureO2Pa := 0.0;
  Berg.PartialPressureN2Pa := 0.08;
  Berg.DischargeVoltageV := B4CMat.Nitride.DischargeVoltageV;
  Berg.EffectiveMetalYield := 0.2 * B4CMat.MetallicYieldAt500eV;
  Berg.EffectiveNitrideYield := 0.8 * B4CMat.Nitride.SputterYieldAt500eV;

  Rates := ComputeTargetEmissionRates(B4CMat, Berg, 0.6, 0.30);
  Assert.IsTrue(Rates.NegIonRatePerS > 0.0);
  Assert.AreEqual<string>('CN-', Rates.NegIonSpecies);
  Assert.AreEqual(7, Rates.NegIonAtomicNumberZ);
  Assert.AreEqual(26.018, Rates.NegIonMassAmu, 1e-6);

  MeanCos := 0.0;
  Rng.Seed(303);
  for I := 1 to 2000 do
  begin
    P := SampleTargetParticle(Rng, B4CMat, Rt, Berg, Rates, skNegativeIon, 'CN-');
    Assert.AreEqual<string>('CN-', P.SpeciesName);
    Assert.AreEqual(7, P.AtomicNumberZ);
    Assert.AreEqual(26.018, P.MassAmu, 1e-6);
    Assert.AreEqual<ShortInt>(-1, P.ChargeSign);
    Assert.IsTrue(P.SpeciesKind = skNegativeIon);
    Assert.IsTrue(P.EnergyEv >= Berg.DischargeVoltageV);
    Assert.IsTrue(P.EnergyEv <= Berg.DischargeVoltageV + 10.0 + 1e-9);
    Assert.IsTrue(P.DirLocal.Z > 0.0);
    MeanCos := MeanCos + P.DirLocal.Z;
  end;
  Assert.IsTrue((MeanCos / 2000.0) > 0.99);

  Berg := Default(TBergState);
  Berg.ThetaTargetO := 0.9;
  Berg.ThetaTargetN := 0.0;
  Berg.PartialPressureO2Pa := 0.06;
  Berg.PartialPressureN2Pa := 0.0;
  Berg.DischargeVoltageV := SiMat.Oxide.DischargeVoltageV;
  Berg.EffectiveMetalYield := 0.1 * SiMat.MetallicYieldAt500eV;
  Berg.EffectiveOxideYield := 0.9 * SiMat.Oxide.SputterYieldAt500eV;

  Rates := ComputeTargetEmissionRates(SiMat, Berg, 0.8, 0.30);
  Assert.IsTrue(Rates.NegIonRatePerS > 0.0);
  Assert.AreEqual<string>('O-', Rates.NegIonSpecies);
  Assert.AreEqual(8, Rates.NegIonAtomicNumberZ);
  Assert.AreEqual(15.999, Rates.NegIonMassAmu, 1e-6);
  Assert.IsTrue(Rates.ReflectedORatePerS > 0.0);
  Assert.AreEqual(0.0, Rates.ReflectedNRatePerS, 1e-15);
  Assert.AreEqual(0.0, ComputeTargetEmissionRates(SiMat, Berg, 0.8, 0.30, 0.0).NegIonRatePerS, 1e-15);

  Rng.Seed(304);
  for I := 1 to 2000 do
  begin
    P := SampleTargetParticle(Rng, SiMat, Rt, Berg, Rates, skNegativeIon, 'O-');
    Assert.AreEqual<string>('O-', P.SpeciesName);
    Assert.AreEqual(8, P.AtomicNumberZ);
    Assert.AreEqual(15.999, P.MassAmu, 1e-6);
    Assert.AreEqual<ShortInt>(-1, P.ChargeSign);
    Assert.IsTrue(P.SpeciesKind = skNegativeIon);
    Assert.IsTrue(P.EnergyEv >= Berg.DischargeVoltageV);
    Assert.IsTrue(P.EnergyEv <= Berg.DischargeVoltageV + 10.0 + 1e-9);
    Assert.IsTrue(P.DirLocal.Z > 0.0);
  end;
end;

procedure TTargetBCATests.TestBFieldCsvImportUnitConversion;
var
  TempDir, FileMt, FileT, FileG, File2D: string;
  LinesMt, LinesT, LinesG, Lines2D: TStringList;
  ProfMt, ProfT, ProfG, Prof2D: TRacetrackProfile;
  I, PeakIdx: Integer;
  R, BrMt, BzMt, Dr, PdfVal, MaxPdf, PeakR: Double;
  FS: TFormatSettings;
begin
  FS := TFormatSettings.Invariant;
  TempDir := TPath.Combine(TPath.GetTempPath, 'pvdcalc_bfield_' + TPath.GetGUIDFileName);
  TDirectory.CreateDirectory(TempDir);
  FileMt := TPath.Combine(TempDir, 'bfield_mT.csv');
  FileT := TPath.Combine(TempDir, 'bfield_T.csv');
  FileG := TPath.Combine(TempDir, 'bfield_G.tsv');
  File2D := TPath.Combine(TempDir, 'bfield_2d.csv');

  LinesMt := TStringList.Create;
  LinesT := TStringList.Create;
  LinesG := TStringList.Create;
  Lines2D := TStringList.Create;
  try
    LinesMt.Add('r_mm,Br_mT,Bz_mT');
    LinesT.Add('r_mm,Br_T,Bz_T');
    LinesG.Add('r_mm'#9'Br_G'#9'Bz_G');
    Lines2D.Add('r_mm,z_mm,Br_mT,Bz_mT');

    for I := 0 to 76 do
    begin
      R := I * 0.5;
      BrMt := 45.0 * Exp(-Sqr(R - 22.0) / (2.0 * Sqr(6.0)));
      BzMt := 60.0 * (R - 22.0) / 18.0;

      LinesMt.Add(Format('%.3f,%.6f,%.6f', [R, BrMt, BzMt], FS));
      LinesT.Add(Format('%.3f,%.9f,%.9f', [R, BrMt * 1.0e-3, BzMt * 1.0e-3], FS));
      LinesG.Add(Format('%.3f'#9'%.5f'#9'%.5f', [R, BrMt * 10.0, BzMt * 10.0], FS));
      Lines2D.Add(Format('%.3f,0.5,%.6f,%.6f', [R, BrMt, BzMt], FS));
      Lines2D.Add(Format('%.3f,15.0,%.6f,%.6f', [R, 5.0, 25.0], FS));
    end;

    TFile.WriteAllText(FileMt, LinesMt.Text, TEncoding.UTF8);
    TFile.WriteAllText(FileT, LinesT.Text, TEncoding.UTF8);
    TFile.WriteAllText(FileG, LinesG.Text, TEncoding.UTF8);
    TFile.WriteAllText(File2D, Lines2D.Text, TEncoding.UTF8);

    ProfMt := LoadBFieldCsvToRacetrack(FileMt, 38.1);
    ProfT := LoadBFieldCsvToRacetrack(FileT, 38.1);
    ProfG := LoadBFieldCsvToRacetrack(FileG, 38.1);
    Prof2D := LoadBFieldCsvToRacetrack(File2D, 38.1);

    Assert.IsTrue(ProfMt.UseImportedBField);
    Assert.IsTrue(ProfT.UseImportedBField);
    Assert.IsTrue(ProfG.UseImportedBField);
    Assert.IsTrue(Prof2D.UseImportedBField);

    Assert.AreEqual<Integer>(Length(ProfMt.RadialBinsMm), Length(ProfMt.RadialCdf));
    Assert.AreEqual<Integer>(Length(ProfMt.RadialCdf), Length(ProfT.RadialCdf));
    Assert.AreEqual<Integer>(Length(ProfMt.RadialCdf), Length(ProfG.RadialCdf));
    Assert.AreEqual<Integer>(Length(ProfMt.RadialCdf), Length(Prof2D.RadialCdf));
    Assert.IsTrue(Length(ProfMt.RadialCdf) > 10);

    Assert.AreEqual(0.0, ProfMt.RadialCdf[0], 1e-12);
    Assert.AreEqual(1.0, ProfMt.RadialCdf[High(ProfMt.RadialCdf)], 1e-12);

    PeakIdx := 0;
    MaxPdf := -1.0;
    for I := 0 to High(ProfMt.RadialCdf) do
    begin
      Assert.AreEqual(ProfMt.RadialCdf[I], ProfT.RadialCdf[I], 1e-9);
      Assert.AreEqual(ProfMt.RadialCdf[I], ProfG.RadialCdf[I], 1e-9);
      Assert.AreEqual(ProfMt.RadialCdf[I], Prof2D.RadialCdf[I], 1e-9);
      if I > 0 then
      begin
        Assert.IsTrue(ProfMt.RadialCdf[I] >= ProfMt.RadialCdf[I - 1] - 1e-15);
        Dr := ProfMt.RadialBinsMm[I] - ProfMt.RadialBinsMm[I - 1];
        if Dr > 0.0 then
        begin
          PdfVal := (ProfMt.RadialCdf[I] - ProfMt.RadialCdf[I - 1]) / Dr;
          if PdfVal > MaxPdf then
          begin
            MaxPdf := PdfVal;
            PeakIdx := I;
          end;
        end;
      end;
    end;

    PeakR := 0.5 * (ProfMt.RadialBinsMm[PeakIdx - 1] + ProfMt.RadialBinsMm[PeakIdx]);
    Assert.IsTrue(Abs(PeakR - 22.0) <= 1.5,
      Format('Expected imported B-field racetrack peak near 22.0 mm, got %.2f mm', [PeakR]));
  finally
    Lines2D.Free;
    LinesG.Free;
    LinesT.Free;
    LinesMt.Free;
    if TDirectory.Exists(TempDir) then
      TDirectory.Delete(TempDir, True);
  end;
end;

procedure TTargetBCATests.TestMultiCollisionReflectionTailSurfacePhaseAndDualNegIons;
const
  N_SAMPLES = 40000;
var
  SiMat, WMat, B4CMat, CMat: TMaterialEntry;
  BergSiN, BergWMet, BergWOx, BergB4C, BergSiAr, BergCAr: TBergState;
  RatesSiN, RatesB4C, RatesSiAr, RatesCAr: TTargetEmissionRates;
  Rt: TRacetrackProfile;
  Rng: TXoshiro256;
  P: TBirthParticle;
  RnWMet, MeanWMet, EMaxWMet, RnWOx, MeanWOx, EMaxWOx: Double;
  RnNSi, MeanNSi, EMaxNSi, K180NSi, SumE, AboveK180Frac: Double;
  SumThE, MeanThE, EMaxC, EMaxW, GammaW, ExpectedEMaxW: Double;
  I, AboveCount: Integer;
begin
  Assert.IsTrue(FLib.FindBySymbol('Si', SiMat));
  Assert.IsTrue(FLib.FindBySymbol('W', WMat));
  Assert.IsTrue(FLib.FindBySymbol('B4C', B4CMat));
  Rt := CreateGaussianRacetrack(38.1, 20.0, 5.0);

  BergSiN := Default(TBergState);
  BergSiN.DischargeVoltageV := 500.0;
  BergSiN.ThetaTargetN := 0.8;
  BergSiN.PartialPressureN2Pa := 0.2;
  RatesSiN := ComputeTargetEmissionRates(SiMat, BergSiN, 0.5, 0.2);
  ComputeSurfacePhaseReflection(SiMat, BergSiN, 7.0, 14.007, 250.0, RnNSi, MeanNSi, EMaxNSi);
  Assert.IsTrue(RnNSi > 0.02);
  Assert.AreEqual(250.0, EMaxNSi, 1.0e-9);
  K180NSi := Sqr((28.085 - 14.007) / (28.085 + 14.007)) * 250.0;

  Rng.Seed(88001);
  SumE := 0.0;
  AboveCount := 0;
  for I := 1 to N_SAMPLES do
  begin
    P := SampleTargetParticle(Rng, SiMat, Rt, BergSiN, RatesSiN, skReflectedGas, 'N');
    Assert.IsTrue((P.EnergyEv > 0.0) and (P.EnergyEv <= 250.0 + 1.0e-9));
    if P.EnergyEv > K180NSi then
      Inc(AboveCount);
    SumE := SumE + P.EnergyEv;
  end;
  AboveK180Frac := AboveCount / N_SAMPLES;
  Assert.IsTrue(AboveK180Frac > 0.15,
    Format('Expected multi-collision N0 tail above K180*E0=%.1f eV, got %.2f%%',
      [K180NSi, AboveK180Frac * 100.0]));
  Assert.AreEqual(MeanNSi * EMaxNSi, SumE / N_SAMPLES, MeanNSi * EMaxNSi * 0.04);

  BergWMet := Default(TBergState);
  BergWMet.DischargeVoltageV := 500.0;
  BergWOx := BergWMet;
  BergWOx.ThetaTargetO := 1.0;
  ComputeSurfacePhaseReflection(WMat, BergWMet, 18.0, 39.948, 500.0, RnWMet, MeanWMet, EMaxWMet);
  ComputeSurfacePhaseReflection(WMat, BergWOx, 18.0, 39.948, 500.0, RnWOx, MeanWOx, EMaxWOx);
  Assert.IsTrue(RnWOx < RnWMet * 0.75,
    Format('Poisoned WO3 reflection Rn=%.4f must drop below bare W Rn=%.4f', [RnWOx, RnWMet]));

  BergSiAr := Default(TBergState);
  BergSiAr.DischargeVoltageV := 500.0;
  BergSiAr.EffectiveMetalYield := SiMat.MetallicYieldAt500eV;
  RatesSiAr := ComputeTargetEmissionRates(SiMat, BergSiAr, 0.5, 0.3);
  Rng.Seed(88002);
  SumThE := 0.0;
  for I := 1 to N_SAMPLES do
  begin
    P := SampleTargetParticle(Rng, SiMat, Rt, BergSiAr, RatesSiAr, skTargetNeutral, 'Si');
    SumThE := SumThE + P.EnergyEv;
  end;
  MeanThE := SumThE / N_SAMPLES;
  Assert.IsTrue((MeanThE >= 11.0) and (MeanThE <= 14.0),
    Format('Backward-recoil Thompson mean for Si@500eV=%.2f eV outside [11.0, 14.0] eV', [MeanThE]));

  Assert.IsTrue(FLib.FindBySymbol('C', CMat));
  EMaxC := ComputeBackwardRecoilEmaxEv(39.948, 12.011, 450.0, 7.37);
  Assert.AreEqual(72.6, EMaxC, 0.2, 'C@450eV backward-recoil cutoff mismatch');
  BergCAr := Default(TBergState);
  BergCAr.DischargeVoltageV := 450.0;
  BergCAr.EffectiveMetalYield := CMat.MetallicYieldAt500eV;
  RatesCAr := ComputeTargetEmissionRates(CMat, BergCAr, 0.4, 0.3);
  Rng.Seed(88003);
  SumThE := 0.0;
  for I := 1 to N_SAMPLES do
  begin
    P := SampleTargetParticle(Rng, CMat, Rt, BergCAr, RatesCAr, skTargetNeutral, 'C');
    Assert.IsTrue(P.EnergyEv <= EMaxC + 1.0e-9,
      Format('C@450eV sampled energy %.2f exceeded Emax=%.2f', [P.EnergyEv, EMaxC]));
    SumThE := SumThE + P.EnergyEv;
  end;
  MeanThE := SumThE / N_SAMPLES;
  Assert.IsTrue((MeanThE >= 11.5) and (MeanThE <= 14.0),
    Format('Backward-recoil Thompson mean for C@450eV=%.2f eV outside [11.5, 14.0] eV', [MeanThE]));

  GammaW := 4.0 * 39.948 * 183.84 / Sqr(39.948 + 183.84);
  ExpectedEMaxW := GammaW * (1.0 - GammaW) * 500.0 - 8.90;
  EMaxW := ComputeBackwardRecoilEmaxEv(39.948, 183.84, 500.0, 8.90);
  Assert.AreEqual(ExpectedEMaxW, EMaxW, 1.0e-6, 'Heavy target W@500eV must use backscattered-ion cutoff');
  Assert.AreEqual(112.4, EMaxW, 0.3, 'W@500eV backward-recoil cutoff mismatch');

  BergB4C := Default(TBergState);
  BergB4C.DischargeVoltageV := 500.0;
  BergB4C.ThetaTargetO := 0.4;
  BergB4C.ThetaTargetN := 0.4;
  BergB4C.PartialPressureO2Pa := 0.1;
  BergB4C.PartialPressureN2Pa := 0.1;
  RatesB4C := ComputeTargetEmissionRates(B4CMat, BergB4C, 0.5, 0.3);
  Assert.IsTrue((RatesB4C.NegIonRatePerS > 0.0) and (RatesB4C.SecondaryNegIonRatePerS > 0.0),
    'B4C in O2+N2 must emit both primary and secondary negative ions');
  Assert.IsTrue((SameText(RatesB4C.NegIonSpecies, 'O-') and SameText(RatesB4C.SecondaryNegIonSpecies, 'CN-')) or
                (SameText(RatesB4C.NegIonSpecies, 'CN-') and SameText(RatesB4C.SecondaryNegIonSpecies, 'O-')));
end;

procedure TTargetBCATests.TestReflectionMatchesTrimSpArOnWAndC;
const
  Energies: array[0..3] of Double = (100.0, 300.0, 500.0, 1000.0);
  RefRnW: array[0..3] of Double = (0.4969, 0.3933, 0.3596, 0.3166);
  RefReW: array[0..3] of Double = (0.1643, 0.1228, 0.1090, 0.0939);
var
  WMat, CMat: TMaterialEntry;
  Berg: TBergState;
  Rn, MeanFrac, EMax, Re, PrevRn: Double;
  I: Integer;
begin
  Assert.IsTrue(FLib.FindBySymbol('W', WMat));
  Assert.IsTrue(FLib.FindBySymbol('C', CMat));

  PrevRn := 1.0;
  for I := Low(Energies) to High(Energies) do
  begin
    Berg := Default(TBergState);
    Berg.DischargeVoltageV := Energies[I];
    ComputeSurfacePhaseReflection(WMat, Berg, 18.0, 39.948, Energies[I], Rn, MeanFrac, EMax);
    Re := Rn * MeanFrac;
    Assert.IsTrue(Rn < PrevRn,
      Format('Ar->W Rn must decrease monotonically at %.0f eV (%.4f >= %.4f)', [Energies[I], Rn, PrevRn]));
    PrevRn := Rn;
    Assert.IsTrue(Abs(Rn - RefRnW[I]) / RefRnW[I] <= 0.10,
      Format('Ar->W Rn at %.0f eV: got %.4f, TRIM.SP %.4f', [Energies[I], Rn, RefRnW[I]]));
    Assert.IsTrue(Abs(Re - RefReW[I]) / RefReW[I] <= 0.15,
      Format('Ar->W Re at %.0f eV: got %.4f, TRIM.SP %.4f', [Energies[I], Re, RefReW[I]]));
  end;

  Berg := Default(TBergState);
  Berg.DischargeVoltageV := 500.0;
  ComputeSurfacePhaseReflection(CMat, Berg, 18.0, 39.948, 500.0, Rn, MeanFrac, EMax);
  Assert.IsTrue(Rn < 0.001, Format('Ar->C Rn at 500 eV expected < 0.001, got %.6f', [Rn]));
end;

procedure TTargetBCATests.TestYamamuraYieldScaleAndNonReactiveVoltage;
var
  RuMat: TMaterialEntry;
  Scale500, Scale300, Scale10: Double;
  StScaled, StFallback: TBergState;
begin
  Assert.IsTrue(FLib.FindBySymbol('Ru', RuMat));

  Scale500 := ComputeYamamuraYieldScale(RuMat, 500.0);
  Assert.AreEqual(1.0, Scale500, 1.0e-12);

  Scale300 := ComputeYamamuraYieldScale(RuMat, 300.0);
  Assert.IsTrue((Scale300 >= 0.55) and (Scale300 <= 0.75) and (Scale300 < 1.0),
    Format('Expected Ru Y(300)/Y(500) in [0.55, 0.75], got %.4f', [Scale300]));

  Scale10 := ComputeYamamuraYieldScale(RuMat, 10.0);
  Assert.AreEqual(0.0, Scale10, 1.0e-12);

  StScaled := BuildNonReactiveSourceState(RuMat, 0.05, 15.0, True);
  Assert.AreEqual(300.0, StScaled.DischargeVoltageV, 1.0e-9);
  Assert.AreEqual(RuMat.MetallicYieldAt500eV * Scale300, StScaled.EffectiveMetalYield, 1.0e-12);

  StFallback := BuildNonReactiveSourceState(RuMat, 0.05, 0.0, True);
  Assert.AreEqual(RuMat.MetallicVoltageV, StFallback.DischargeVoltageV, 1.0e-9);
end;

initialization
  TDUnitX.RegisterTestFixture(TTargetBCATests);

end.
