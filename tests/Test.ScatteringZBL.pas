unit Test.ScatteringZBL;

interface

uses
  System.SysUtils, System.Math,
  DUnitX.TestFramework,
  PVDCalc.Types, PVDCalc.ScatteringZBL;

type
  [TestFixture]
  TScatteringZBLTests = class
  private
    function ComputeMomentumTransferSigmaMm2(const ALut: TScatteringPairLUT;
      AEcmEv: Double): Double;
    function SimulateSlabMeanEnergyEv(const ALut: TScatteringPairLUT;
      APressureMTorr, ADistanceMm, AInitEnergyEv, AGasTempK: Double;
      AParticleCount: Integer; ASeed: UInt64; out AArrivalFraction: Double): Double;
  public
    [Test]
    procedure TestV3BinaryCollisionEnergyMomentumConservation;
    [Test]
    procedure TestV3CutoffConvergenceOneDegVsHalfDeg;
    [Test]
    procedure TestV3WestwoodThermalizationScaling;
    [Test]
    procedure TestMultiGasMixtureAndStrippingThreshold;
    [Test]
    procedure TestDiatomicTwoCenterCrossSectionRutherfordAndCmStripping;
  end;

implementation

function TScatteringZBLTests.ComputeMomentumTransferSigmaMm2(
  const ALut: TScatteringPairLUT; AEcmEv: Double): Double;
const
  NUM_SAMPLES = 512;
var
  I: Integer;
  S, Chi, Acc: Double;
begin
  Acc := 0.0;
  for I := 0 to NUM_SAMPLES - 1 do
  begin
    S := (I + 0.5) / NUM_SAMPLES;
    Chi := ALut.LookupChiRad(AEcmEv, Sqrt(S));
    Acc := Acc + (1.0 - Cos(Chi));
  end;
  Result := ALut.SigmaTotAtEnergyMm2(AEcmEv) * (Acc / NUM_SAMPLES);
end;

function TScatteringZBLTests.SimulateSlabMeanEnergyEv(
  const ALut: TScatteringPairLUT; APressureMTorr, ADistanceMm, AInitEnergyEv,
  AGasTempK: Double; AParticleCount: Integer; ASeed: UInt64;
  out AArrivalFraction: Double): Double;
var
  Rng: TXoshiro256;
  NgMm3, SigmaVGas, MuAmu, V0, SigmaMaxMm2: Double;
  ZPos, Vpm, GMax, NuMax, Dt, ZNext, RelSpeed, EcmEv, Prob, U: Double;
  VProj, VGas, GVec: TVec3;
  I, Arrived: Integer;
  EnergySum: Double;
begin
  Rng.Seed(ASeed);
  NgMm3 := PressureToDensityMm3(MTorrToPa(APressureMTorr), AGasTempK);
  SigmaVGas := Sqrt((KB_SI * AGasTempK) / (ALut.GasMassAmu * AMU_KG)) * 1.0e-3;
  MuAmu := (ALut.ProjMassAmu * ALut.GasMassAmu) / (ALut.ProjMassAmu + ALut.GasMassAmu);
  V0 := EvToVelocityMmPerUs(AInitEnergyEv, ALut.ProjMassAmu);
  SigmaMaxMm2 := ALut.SigmaTotAtEnergyMm2(0.005);

  EnergySum := 0.0;
  Arrived := 0;

  for I := 1 to AParticleCount do
  begin
    ZPos := 0.0;
    VProj := TVec3.Create(0.0, 0.0, V0);

    while (ZPos >= 0.0) and (ZPos < ADistanceMm) do
    begin
      Vpm := VProj.Norm;
      GMax := Vpm + 7.0 * SigmaVGas;
      NuMax := NgMm3 * GMax * SigmaMaxMm2;
      if NuMax <= 0.0 then
      begin
        Inc(Arrived);
        EnergySum := EnergySum + VelocityMmPerUsToEv(Vpm, ALut.ProjMassAmu);
        Break;
      end;

      U := Rng.NextDouble;
      if U < 1.0e-300 then
        U := 1.0e-300;
      Dt := -Ln(U) / NuMax;
      ZNext := ZPos + VProj.Z * Dt;

      if ZNext >= ADistanceMm then
      begin
        Inc(Arrived);
        EnergySum := EnergySum + VelocityMmPerUsToEv(Vpm, ALut.ProjMassAmu);
        Break;
      end;
      if ZNext < 0.0 then
        Break;

      ZPos := ZNext;
      VGas := SampleMaxwellianGasVelocityMmPerUs(Rng, ALut.GasMassAmu, AGasTempK);
      GVec := VProj.Sub(VGas);
      RelSpeed := GVec.Norm;
      EcmEv := VelocityMmPerUsToEv(RelSpeed, MuAmu);
      Prob := (RelSpeed * ALut.SigmaTotAtEnergyMm2(EcmEv)) / (GMax * SigmaMaxMm2);
      if Prob > 1.0 then
        Prob := 1.0;

      if Rng.NextDouble < Prob then
        CollideBinary3DWithGasVel(Rng, ALut, VProj, VGas);
    end;
  end;

  AArrivalFraction := Arrived / AParticleCount;
  if Arrived > 0 then
    Result := EnergySum / Arrived
  else
    Result := 0.0;
end;

procedure TScatteringZBLTests.TestV3BinaryCollisionEnergyMomentumConservation;
type
  TPairSpec = record
    Name: string;
    ProjZ: Integer;
    ProjMass: Double;
    GasZ: Integer;
    GasMass: Double;
  end;
const
  PAIRS: array[0..3] of TPairSpec = (
    (Name: 'W-Ar';  ProjZ: 74; ProjMass: 183.84; GasZ: 18; GasMass: 39.948),
    (Name: 'Si-Ar'; ProjZ: 14; ProjMass: 28.085; GasZ: 18; GasMass: 39.948),
    (Name: 'Si-O2'; ProjZ: 14; ProjMass: 28.085; GasZ: 8;  GasMass: 31.998),
    (Name: 'Ti-N2'; ProjZ: 22; ProjMass: 47.867; GasZ: 7;  GasMass: 28.014)
  );
  COLLISIONS_PER_COMBO = 1250;
var
  PairIdx, PotIdx, I: Integer;
  Pot: TPotentialModel;
  Lut: TScatteringPairLUT;
  Rng: TXoshiro256;
  VProj, VGas, PPre, PPost, VSingle: TVec3;
  EProj, Speed, CosTheta, SinTheta, Phi: Double;
  EPre, EPost, PRes, ERes, ChiPrev, ChiCur: Double;
begin
  Rng.Seed(20260419);

  for PairIdx := Low(PAIRS) to High(PAIRS) do
  begin
    for PotIdx := 0 to 1 do
    begin
      if PotIdx = 0 then
        Pot := pmZBL
      else
        Pot := pmKrC;

      Lut := BuildScatteringLUT(
        PAIRS[PairIdx].ProjZ, PAIRS[PairIdx].ProjMass,
        PAIRS[PairIdx].GasZ, PAIRS[PairIdx].GasMass, Pot, 1.0);

      Assert.AreEqual<Integer>(ZBL_LUT_ENERGY_BINS, Length(Lut.BMaxAngstrom));
      Assert.AreEqual<Integer>(ZBL_LUT_ENERGY_BINS * ZBL_LUT_B_BINS, Length(Lut.GridChi));
      Assert.AreEqual(Pi, Lut.LookupChiRad(5.0, 0.0), 1e-6);
      Assert.AreEqual(DegToRad(1.0), Lut.LookupChiRad(5.0, 1.0), 1e-4);
      Assert.IsTrue(Lut.BMaxAtEnergyAngstrom(0.01) > Lut.BMaxAtEnergyAngstrom(100.0));

      ChiPrev := Lut.LookupChiRad(10.0, 0.0);
      for I := 1 to 10 do
      begin
        ChiCur := Lut.LookupChiRad(10.0, I / 10.0);
        Assert.IsTrue(ChiCur <= ChiPrev + 1e-12);
        ChiPrev := ChiCur;
      end;

      for I := 1 to COLLISIONS_PER_COMBO do
      begin
        EProj := Exp(Ln(0.05) + (Ln(1000.0) - Ln(0.05)) * Rng.NextDouble);
        Speed := EvToVelocityMmPerUs(EProj, Lut.ProjMassAmu);
        CosTheta := 2.0 * Rng.NextDouble - 1.0;
        SinTheta := Sqrt(Max(0.0, 1.0 - CosTheta * CosTheta));
        Phi := 2.0 * Pi * Rng.NextDouble;
        VProj := TVec3.Create(
          Speed * SinTheta * Cos(Phi),
          Speed * SinTheta * Sin(Phi),
          Speed * CosTheta);
        VGas := SampleMaxwellianGasVelocityMmPerUs(Rng, Lut.GasMassAmu, 300.0);

        PPre := VProj.Scale(Lut.ProjMassAmu).Add(VGas.Scale(Lut.GasMassAmu));
        EPre := VelocityMmPerUsToEv(VProj.Norm, Lut.ProjMassAmu) +
          VelocityMmPerUsToEv(VGas.Norm, Lut.GasMassAmu);

        CollideBinary3DWithGasVel(Rng, Lut, VProj, VGas);

        PPost := VProj.Scale(Lut.ProjMassAmu).Add(VGas.Scale(Lut.GasMassAmu));
        EPost := VelocityMmPerUsToEv(VProj.Norm, Lut.ProjMassAmu) +
          VelocityMmPerUsToEv(VGas.Norm, Lut.GasMassAmu);

        PRes := PPost.Sub(PPre).Norm / Max(1.0e-12, PPre.Norm);
        ERes := Abs(EPost - EPre) / Max(1.0e-12, EPre);

        Assert.IsTrue(PRes < 1.0e-12,
          Format('%s momentum residual %.3e >= 1e-12', [PAIRS[PairIdx].Name, PRes]));
        Assert.IsTrue(ERes < 1.0e-12,
          Format('%s energy residual %.3e >= 1e-12', [PAIRS[PairIdx].Name, ERes]));
      end;

      VSingle := TVec3.Create(0.0, 0.0, EvToVelocityMmPerUs(5.0, Lut.ProjMassAmu));
      CollideBinary3D(Rng, Lut, VSingle, 300.0);
      Assert.IsFalse(IsNan(VSingle.X) or IsNan(VSingle.Y) or IsNan(VSingle.Z));
      Assert.IsTrue(VSingle.Norm > 0.0);
    end;
  end;
end;

procedure TScatteringZBLTests.TestV3CutoffConvergenceOneDegVsHalfDeg;
const
  TEST_ENERGIES: array[0..3] of Double = (0.5, 2.0, 5.0, 50.0);
  PARTICLE_COUNT = 80000;
var
  Lut10, Lut05: TScatteringPairLUT;
  I: Integer;
  Sm10, Sm05, RelDiffSigma: Double;
  MeanE10, MeanE05, Arr10, Arr05, RelDiffE: Double;
begin
  Lut10 := BuildScatteringLUT(14, 28.085, 18, 39.948, pmZBL, 1.0);
  Lut05 := BuildScatteringLUT(14, 28.085, 18, 39.948, pmZBL, 0.5);

  Assert.IsTrue(Lut05.SigmaTotAtEnergyMm2(5.0) > Lut10.SigmaTotAtEnergyMm2(5.0));

  for I := Low(TEST_ENERGIES) to High(TEST_ENERGIES) do
  begin
    Sm10 := ComputeMomentumTransferSigmaMm2(Lut10, TEST_ENERGIES[I]);
    Sm05 := ComputeMomentumTransferSigmaMm2(Lut05, TEST_ENERGIES[I]);
    RelDiffSigma := Abs(Sm10 - Sm05) / Sm05;
    Assert.IsTrue(RelDiffSigma < 0.01,
      Format('Ecm=%.2f eV sigma_m diff %.4f%% >= 1.0%%',
        [TEST_ENERGIES[I], RelDiffSigma * 100.0]));
  end;

  MeanE10 := SimulateSlabMeanEnergyEv(Lut10, 2.0, 100.0, 5.0, 300.0,
    PARTICLE_COUNT, 10001, Arr10);
  MeanE05 := SimulateSlabMeanEnergyEv(Lut05, 2.0, 100.0, 5.0, 300.0,
    PARTICLE_COUNT, 20002, Arr05);

  Assert.IsTrue((Arr10 > 0.5) and (Arr05 > 0.5));
  RelDiffE := Abs(MeanE10 - MeanE05) / MeanE05;
  Assert.IsTrue(RelDiffE < 0.01,
    Format('Mean final energy diff 1.0 deg (%.4f eV) vs 0.5 deg (%.4f eV) = %.3f%% >= 1.0%%',
      [MeanE10, MeanE05, RelDiffE * 100.0]));
end;

procedure TScatteringZBLTests.TestV3WestwoodThermalizationScaling;
const
  PD_VALUES_MTORR_CM: array[0..3] of Double = (1.0, 5.0, 10.0, 30.0);
  PARTICLE_COUNT = 50000;
  DISTANCE_MM = 100.0;
  INIT_ENERGY_EV = 5.0;
  GAS_TEMP_K = 300.0;
  THERM_PARTICLES = 10000;
  THERM_COLLISIONS = 200;
var
  Lut: TScatteringPairLUT;
  MeanE: array[0..3] of Double;
  ArrFrac, EThermal, Ecm0, SigmaMm2, N1MTorrMm3, GammaHalf: Double;
  PdScaleMTorrCm, ExpectedE, RelErr: Double;
  I, J: Integer;
  Rng: TXoshiro256;
  VProj: TVec3;
  V0, EThermSum, EThermMean: Double;
begin
  Lut := BuildScatteringLUT(14, 28.085, 18, 39.948, pmZBL, 1.0);
  EThermal := 1.5 * KB_EV_PER_K * GAS_TEMP_K;

  for I := Low(PD_VALUES_MTORR_CM) to High(PD_VALUES_MTORR_CM) do
  begin
    MeanE[I] := SimulateSlabMeanEnergyEv(
      Lut,
      PD_VALUES_MTORR_CM[I] / (DISTANCE_MM * 0.1),
      DISTANCE_MM,
      INIT_ENERGY_EV,
      GAS_TEMP_K,
      PARTICLE_COUNT,
      UInt64(50000 + I),
      ArrFrac);
    Assert.IsTrue(ArrFrac > 0.5,
      Format('Expected >50%% arrival at pd=%.1f mTorr*cm, got %.3f',
        [PD_VALUES_MTORR_CM[I], ArrFrac]));
  end;

  Assert.IsTrue(MeanE[0] < INIT_ENERGY_EV);
  Assert.IsTrue(MeanE[0] > MeanE[1]);
  Assert.IsTrue(MeanE[1] > MeanE[2]);
  Assert.IsTrue(MeanE[2] > MeanE[3]);
  Assert.IsTrue(MeanE[3] > EThermal);

  Ecm0 := INIT_ENERGY_EV * Lut.GasMassAmu / (Lut.ProjMassAmu + Lut.GasMassAmu);
  SigmaMm2 := ComputeMomentumTransferSigmaMm2(Lut, Ecm0);
  N1MTorrMm3 := PressureToDensityMm3(MTorrToPa(1.0), GAS_TEMP_K);
  GammaHalf := (2.0 * Lut.ProjMassAmu * Lut.GasMassAmu) /
    Sqr(Lut.ProjMassAmu + Lut.GasMassAmu);
  PdScaleMTorrCm := 0.1 / (N1MTorrMm3 * GammaHalf * SigmaMm2);

  for I := Low(PD_VALUES_MTORR_CM) to High(PD_VALUES_MTORR_CM) do
  begin
    ExpectedE := EThermal +
      (INIT_ENERGY_EV - EThermal) * Exp(-PD_VALUES_MTORR_CM[I] / PdScaleMTorrCm);
    RelErr := Abs(MeanE[I] - ExpectedE) / ExpectedE;
    Assert.IsTrue(RelErr < 0.15,
      Format('pd=%.1f mTorr*cm: MC=%.4f eV vs Westwood=%.4f eV (err=%.2f%% >= 15%%)',
        [PD_VALUES_MTORR_CM[I], MeanE[I], ExpectedE, RelErr * 100.0]));
  end;

  Rng.Seed(77777);
  V0 := EvToVelocityMmPerUs(INIT_ENERGY_EV, Lut.ProjMassAmu);
  EThermSum := 0.0;
  for I := 1 to THERM_PARTICLES do
  begin
    VProj := TVec3.Create(0.0, 0.0, V0);
    for J := 1 to THERM_COLLISIONS do
      CollideBinary3D(Rng, Lut, VProj, GAS_TEMP_K);
    EThermSum := EThermSum + VelocityMmPerUsToEv(VProj.Norm, Lut.ProjMassAmu);
  end;
  EThermMean := EThermSum / THERM_PARTICLES;
  Assert.IsTrue(Abs(EThermMean - EThermal) / EThermal < 0.05,
    Format('Thermalized mean energy %.4f eV deviated >5%% from 1.5*kB*T=%.4f eV',
      [EThermMean, EThermal]));
end;

procedure TScatteringZBLTests.TestMultiGasMixtureAndStrippingThreshold;
var
  MixPureAr, MixAll: TMultiGasMixture;
  SigmaO300, SigmaO50, SigmaO5, SigmaCN300, SigmaCN50, SigmaCN10: Double;
  TotalDensity: Double;
begin
  MixPureAr := CreateMultiGasMixture(0.30, 0.0, 0.0, 300.0);
  Assert.AreEqual(18, MixPureAr.GasZ[0]);
  Assert.AreEqual(8, MixPureAr.GasZ[1]);
  Assert.AreEqual(7, MixPureAr.GasZ[2]);
  Assert.AreEqual(39.948, MixPureAr.GasMassAmu[0], 1e-9);
  Assert.AreEqual(31.998, MixPureAr.GasMassAmu[1], 1e-9);
  Assert.AreEqual(28.014, MixPureAr.GasMassAmu[2], 1e-9);
  Assert.AreEqual(300.0, MixPureAr.GasTempK, 1e-9);
  Assert.AreEqual(PressureToDensityMm3(0.30, 300.0), MixPureAr.PartialDensityMm3[0], 1e-3);
  Assert.AreEqual(0.0, MixPureAr.PartialDensityMm3[1], 1e-15);
  Assert.AreEqual(0.0, MixPureAr.PartialDensityMm3[2], 1e-15);

  MixAll := CreateMultiGasMixture(0.30, 0.05, 0.02, 350.0);
  Assert.AreEqual(PressureToDensityMm3(0.30, 350.0), MixAll.PartialDensityMm3[0], 1e-3);
  Assert.AreEqual(PressureToDensityMm3(0.05, 350.0), MixAll.PartialDensityMm3[1], 1e-3);
  Assert.AreEqual(PressureToDensityMm3(0.02, 350.0), MixAll.PartialDensityMm3[2], 1e-3);
  TotalDensity := MixAll.PartialDensityMm3[0] + MixAll.PartialDensityMm3[1] +
    MixAll.PartialDensityMm3[2];
  Assert.AreEqual(PressureToDensityMm3(0.37, 350.0), TotalDensity, TotalDensity * 1e-12);

  Assert.AreEqual(0.0, NegativeIonStripCrossSectionMm2('O-', 0.0), 1e-30);
  Assert.AreEqual(0.0, NegativeIonStripCrossSectionMm2('O-', 0.5), 1e-30);
  Assert.AreEqual(0.0, NegativeIonStripCrossSectionMm2('O-', 1.4), 1e-30);

  SigmaO5 := NegativeIonStripCrossSectionMm2('O-', 5.0);
  SigmaO50 := NegativeIonStripCrossSectionMm2('O-', 50.0);
  SigmaO300 := NegativeIonStripCrossSectionMm2('O-', 300.0);
  Assert.IsTrue((SigmaO5 > 0.0) and (SigmaO50 > SigmaO5) and (SigmaO300 > SigmaO50));
  Assert.IsTrue((SigmaO300 >= 3.0e-14) and (SigmaO300 <= 1.0e-13),
    Format('O- stripping cross-section at 300 eV = %.3e mm^2 outside [3e-14, 1e-13]',
      [SigmaO300]));

  Assert.AreEqual(0.0, NegativeIonStripCrossSectionMm2('CN-', 0.0), 1e-30);
  Assert.AreEqual(0.0, NegativeIonStripCrossSectionMm2('CN-', 2.0), 1e-30);
  Assert.AreEqual(0.0, NegativeIonStripCrossSectionMm2('CN-', 3.8), 1e-30);

  SigmaCN10 := NegativeIonStripCrossSectionMm2('CN-', 10.0);
  SigmaCN50 := NegativeIonStripCrossSectionMm2('CN-', 50.0);
  SigmaCN300 := NegativeIonStripCrossSectionMm2('CN-', 300.0);
  Assert.IsTrue((SigmaCN10 > 0.0) and (SigmaCN50 > SigmaCN10) and (SigmaCN300 > SigmaCN50));
  Assert.IsTrue((SigmaCN300 >= 3.0e-14) and (SigmaCN300 <= 1.0e-13),
    Format('CN- stripping cross-section at 300 eV = %.3e mm^2 outside [3e-14, 1e-13]',
      [SigmaCN300]));

  Assert.AreEqual(0.0, NegativeIonStripCrossSectionMm2('O', 300.0), 1e-30);
  Assert.AreEqual(0.0, NegativeIonStripCrossSectionMm2('Si', 300.0), 1e-30);
  Assert.AreEqual(0.0, NegativeIonStripCrossSectionMm2('Ar+', 300.0), 1e-30);
  Assert.AreEqual(0.0, NegativeIonStripCrossSectionMm2('N', 300.0), 1e-30);
  Assert.AreEqual(0.0, NegativeIonStripCrossSectionMm2('', 300.0), 1e-30);
end;

procedure TScatteringZBLTests.TestDiatomicTwoCenterCrossSectionRutherfordAndCmStripping;
var
  LutO, LutO2, LutHigh: TScatteringPairLUT;
  SigmaO, SigmaO2, BMaxA, BTestA, ChiLut, ChiRuth, EcmHigh: Double;
begin
  LutO := BuildScatteringLUT(14, 28.085, 8, 15.999, pmZBL, 1.0);
  LutO2 := BuildScatteringLUT(14, 28.085, 8, 31.998, pmZBL, 1.0);
  SigmaO := ComputeMomentumTransferSigmaMm2(LutO, 10.0);
  SigmaO2 := ComputeMomentumTransferSigmaMm2(LutO2, 10.0);
  Assert.IsTrue(SigmaO2 > SigmaO * 1.15,
    Format('Diatomic O2 sigma_m=%.3e must exceed atomic O sigma_m=%.3e', [SigmaO2, SigmaO]));

  LutHigh := BuildScatteringLUT(14, 28.085, 18, 39.948, pmZBL, 0.5);
  EcmHigh := 1000.0;
  BMaxA := LutHigh.BMaxAtEnergyAngstrom(EcmHigh);
  BTestA := 0.2 * BMaxA;
  ChiLut := LutHigh.LookupChiRad(EcmHigh, BTestA / BMaxA);
  ChiRuth := 2.0 * ArcTan((14.0 * 18.0 * 14.399645478) / (2.0 * EcmHigh * BTestA));
  Assert.IsTrue((ChiLut > 0.0) and (ChiLut < ChiRuth),
    Format('Screened ZBL deflection %.4f rad must stay positive and below unscreened Rutherford %.4f rad',
      [ChiLut, ChiRuth]));

  Assert.AreEqual(0.0, NegativeIonStripCrossSectionMm2('O-', 2.0, 39.948), 1.0e-30,
    'O- at 2.0 eV lab on Ar has E_cm=1.43 eV < 1.46 eV detachment threshold');
  Assert.IsTrue(NegativeIonStripCrossSectionMm2('O-', 3.0, 39.948) > 0.0,
    'O- at 3.0 eV lab on Ar has E_cm=2.14 eV > 1.46 eV detachment threshold');
end;

initialization
  TDUnitX.RegisterTestFixture(TScatteringZBLTests);

end.
