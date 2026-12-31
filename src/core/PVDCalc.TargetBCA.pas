unit PVDCalc.TargetBCA;

interface

uses
  System.SysUtils, System.Math,
  PVDCalc.Types, PVDCalc.Materials, PVDCalc.BergReactive;

type
  TRacetrackProfile = record
    UseImportedBField: Boolean;
    RadiusR0Mm: Double;
    SigmaRMm: Double;
    TargetRadiusMm: Double;
    RadialBinsMm: TArray<Double>;
    RadialCdf: TArray<Double>;
  end;

  TBirthParticle = record
    PosLocalMm: TVec3;
    DirLocal: TVec3;
    EnergyEv: Double;
    MassAmu: Double;
    AtomicNumberZ: Integer;
    SpeciesKind: TSpeciesKind;
    SpeciesName: string;
    ChargeSign: ShortInt;
  end;

  TTargetEmissionRates = record
    SputteredRatesPerS: TArray<TSpeciesFluxPair>;
    ReflectedArRatePerS: Double;
    ReflectedORatePerS: Double;
    ReflectedNRatePerS: Double;
    NegIonRatePerS: Double;
    NegIonSpecies: string;
    NegIonAtomicNumberZ: Integer;
    NegIonMassAmu: Double;
    SecondaryNegIonRatePerS: Double;
    SecondaryNegIonSpecies: string;
    SecondaryNegIonAtomicNumberZ: Integer;
    SecondaryNegIonMassAmu: Double;
    IonFracAr: Double;
    IonFracO2: Double;
    IonFracN2: Double;
  end;

function ComputeBackwardRecoilEmaxEv(AIonMassAmu, ATargetMassAmu,
  AIonEnergyEv, AUsEv: Double): Double;

function ComputeYamamuraYieldScale(const AMat: TMaterialEntry; AIonEnergyEv: Double): Double;

function BuildNonReactiveSourceState(const AMat: TMaterialEntry;
  AIonCurrentA, ADischargePowerW: Double; AUseEnergyScaledYield: Boolean = True): TBergState;

procedure ComputeSurfacePhaseReflection(const AMat: TMaterialEntry; const ABerg: TBergState;
  AProjZ, AProjMass, AEnergyEv: Double; out ARn, AMeanEnergyFracOfMax, AEReflMax: Double);

function CreateGaussianRacetrack(ATargetRadiusMm, ARadiusR0Mm, ASigmaRMm: Double): TRacetrackProfile;

function LoadBFieldCsvToRacetrack(const AFilePath: string; ATargetRadiusMm: Double): TRacetrackProfile;

function ComputeTargetEmissionRates(const AMat: TMaterialEntry; const ABerg: TBergState;
  AIonCurrentA, APressureArPa: Double; ANegIonYieldOverride: Double = -1.0): TTargetEmissionRates;

function SampleTargetParticle(var ARng: TXoshiro256; const AMat: TMaterialEntry;
  const ARacetrack: TRacetrackProfile; const ABerg: TBergState;
  const ARates: TTargetEmissionRates; ASelectKind: TSpeciesKind;
  const ASpeciesName: string): TBirthParticle;

implementation

uses
  System.IOUtils, System.Generics.Collections, System.Generics.Defaults;

const
  Z_AR = 18;
  MASS_AR_AMU = 39.948;
  Z_O = 8;
  MASS_O_AMU = 15.999;
  Z_N = 7;
  MASS_N_AMU = 14.007;
  Z_CN = 7;
  MASS_CN_AMU = 26.018;
  DEFAULT_GAUSSIAN_BINS = 256;
  NEG_ION_SIGMA_DEG = 3.0;

type
  TBFieldSample = record
    RMm: Double;
    ZMm: Double;
    BrMt: Double;
    BzMt: Double;
  end;

function ExtractUnitToken(const AHeader, APrefix: string): string;
var
  S: string;
begin
  S := LowerCase(Trim(AHeader));
  if (APrefix <> '') and S.StartsWith(APrefix) then
    S := Copy(S, Length(APrefix) + 1, MaxInt);
  S := Trim(S);
  while (S <> '') and CharInSet(S[1], ['_', '-', '(', '[', ' ']) do
    Delete(S, 1, 1);
  while (S <> '') and CharInSet(S[Length(S)], [')', ']', ' ']) do
    Delete(S, Length(S), 1);
  Result := Trim(S);
end;

function ParseBFieldUnitScaleToMt(const AHeader, APrefix: string): Double;
var
  Tok: string;
begin
  Tok := ExtractUnitToken(AHeader, APrefix);
  if (Tok = '') or (Tok = 'mt') or (Tok = 'millitesla') then
    Result := 1.0
  else if (Tok = 't') or (Tok = 'tesla') then
    Result := 1000.0
  else if (Tok = 'g') or (Tok = 'gauss') then
    Result := 0.1
  else
    Result := 1.0;
end;

function ParseLengthUnitScaleToMm(const AHeader, APrefix: string): Double;
var
  Tok: string;
begin
  Tok := ExtractUnitToken(AHeader, APrefix);
  if (Tok = '') or (Tok = 'mm') then
    Result := 1.0
  else if Tok = 'cm' then
    Result := 10.0
  else if Tok = 'm' then
    Result := 1000.0
  else
    Result := 1.0;
end;

function IsHeaderMatch(const ALowerCol, AExact, APrefix: string): Boolean;
begin
  Result := (ALowerCol = AExact) or
    ALowerCol.StartsWith(APrefix + '_') or
    ALowerCol.StartsWith(APrefix + '(') or
    ALowerCol.StartsWith(APrefix + '[') or
    ALowerCol.StartsWith(APrefix + ' ');
end;

function EffectiveDischargeVoltageV(const AMat: TMaterialEntry; const ABerg: TBergState): Double;
var
  ThetaO, ThetaN, ThetaM: Double;
begin
  if ABerg.DischargeVoltageV > 0.0 then
    Exit(ABerg.DischargeVoltageV);

  ThetaO := EnsureRange(ABerg.ThetaTargetO, 0.0, 1.0);
  ThetaN := EnsureRange(ABerg.ThetaTargetN, 0.0, 1.0);
  ThetaM := Max(0.0, 1.0 - ThetaO - ThetaN);
  Result := ThetaM * AMat.MetallicVoltageV +
    ThetaO * AMat.Oxide.DischargeVoltageV +
    ThetaN * AMat.Nitride.DischargeVoltageV;
  if Result <= 0.0 then
    Result := 500.0;
end;

procedure ResolveEffectiveYields(const AMat: TMaterialEntry; const ABerg: TBergState;
  out AMetalYield, AOxideYield, ANitrideYield: Double);
var
  ThetaO, ThetaN, ThetaM: Double;
begin
  ThetaO := EnsureRange(ABerg.ThetaTargetO, 0.0, 1.0);
  ThetaN := EnsureRange(ABerg.ThetaTargetN, 0.0, 1.0);
  ThetaM := Max(0.0, 1.0 - ThetaO - ThetaN);

  AMetalYield := Max(0.0, ABerg.EffectiveMetalYield);
  AOxideYield := Max(0.0, ABerg.EffectiveOxideYield);
  ANitrideYield := Max(0.0, ABerg.EffectiveNitrideYield);

  if (AMetalYield = 0.0) and (AOxideYield = 0.0) and (ANitrideYield = 0.0) then
  begin
    AMetalYield := ThetaM * Max(0.0, AMat.MetallicYieldAt500eV);
    AOxideYield := ThetaO * Max(0.0, AMat.Oxide.SputterYieldAt500eV);
    ANitrideYield := ThetaN * Max(0.0, AMat.Nitride.SputterYieldAt500eV);
  end;
end;

procedure GetTargetScatteringAtom(const AMat: TMaterialEntry; out AZTarget, AMassTarget: Double);
var
  I: Integer;
  FracSum, ZSum, MSum: Double;
begin
  if AMat.IsCompoundTarget and (Length(AMat.Components) > 0) then
  begin
    FracSum := 0.0;
    ZSum := 0.0;
    MSum := 0.0;
    for I := 0 to High(AMat.Components) do
    begin
      if AMat.Components[I].Fraction > 0.0 then
      begin
        FracSum := FracSum + AMat.Components[I].Fraction;
        ZSum := ZSum + AMat.Components[I].Fraction * AMat.Components[I].AtomicNumberZ;
        MSum := MSum + AMat.Components[I].Fraction * AMat.Components[I].MassAmu;
      end;
    end;
    if FracSum > 0.0 then
    begin
      AZTarget := ZSum / FracSum;
      AMassTarget := MSum / FracSum;
      Exit;
    end;
  end;
  AZTarget := Max(1.0, Double(AMat.AtomicNumberZ));
  AMassTarget := Max(1.0, AMat.MassAmu);
end;

function ComputeBackwardRecoilEmaxEv(AIonMassAmu, ATargetMassAmu,
  AIonEnergyEv, AUsEv: Double): Double;
var
  Gamma, KBack, Us: Double;
begin
  Us := Max(0.1, AUsEv);
  if (AIonMassAmu <= 0.0) or (ATargetMassAmu <= 0.0) or (AIonEnergyEv <= 0.0) then
    Exit(Us);
  Gamma := 4.0 * AIonMassAmu * ATargetMassAmu / Sqr(AIonMassAmu + ATargetMassAmu);
  KBack := 0.25 * Gamma;
  if ATargetMassAmu > AIonMassAmu then
    KBack := Max(KBack, Gamma * (1.0 - Gamma));
  Result := Max(Us, KBack * AIonEnergyEv - Us);
end;

function ComputeYamamuraYieldScale(const AMat: TMaterialEntry; AIonEnergyEv: Double): Double;
const
  Z1 = 18.0;
  M1 = 39.948;

  function EvalShape(AEnergyEv, AZ2, AM2, AUs, AEth: Double): Double;
  var
    Eps, Se, Sn: Double;
  begin
    if AEnergyEv <= AEth then
      Exit(0.0);
    Eps := (0.03255 / (Z1 * AZ2 * Sqrt(Power(Z1, 2.0 / 3.0) + Power(AZ2, 2.0 / 3.0)))) *
      (AM2 / (M1 + AM2)) * AEnergyEv;
    Se := Sqrt(Eps);
    Sn := (3.441 * Se * Ln(Eps + 2.718281828459045)) /
      (1.0 + 6.355 * Se + Eps * (6.882 * Se - 1.708));
    Result := Sn * Power(1.0 - Sqrt(AEth / AEnergyEv), 2.5);
  end;

var
  Z2, M2, Us, Gamma, Eth, RefVal: Double;
begin
  if AIonEnergyEv <= 0.0 then
    Exit(0.0);
  GetTargetScatteringAtom(AMat, Z2, M2);
  Us := Max(0.5, AMat.SurfaceBindingEv);
  Gamma := 4.0 * M1 * M2 / Sqr(M1 + M2);
  if M1 >= M2 then
    Eth := Us * (6.7 / Gamma)
  else
    Eth := Us * (1.0 + 5.7 * (M1 / M2)) / Gamma;
  RefVal := EvalShape(500.0, Z2, M2, Us, Eth);
  if RefVal <= 0.0 then
    Exit(1.0);
  Result := EvalShape(AIonEnergyEv, Z2, M2, Us, Eth) / RefVal;
end;

function BuildNonReactiveSourceState(const AMat: TMaterialEntry;
  AIonCurrentA, ADischargePowerW: Double; AUseEnergyScaledYield: Boolean = True): TBergState;
begin
  Result := Default(TBergState);
  if (ADischargePowerW > 0.0) and (AIonCurrentA > 0.0) then
    Result.DischargeVoltageV := EnsureRange(ADischargePowerW / AIonCurrentA, 50.0, 5000.0)
  else if AMat.MetallicVoltageV > 0.0 then
    Result.DischargeVoltageV := AMat.MetallicVoltageV
  else
    Result.DischargeVoltageV := 500.0;
  Result.EffectiveGammaSEE := AMat.GammaSEE;
  if AUseEnergyScaledYield then
    Result.EffectiveMetalYield := AMat.MetallicYieldAt500eV *
      ComputeYamamuraYieldScale(AMat, Result.DischargeVoltageV)
  else
    Result.EffectiveMetalYield := AMat.MetallicYieldAt500eV;
end;

function ComputeReducedEnergy(AProjZ, AProjMass, ATargetZ, ATargetMass, AEnergyEv: Double): Double;
var
  ScreeningA: Double;
begin
  if (AEnergyEv <= 0.0) or (AProjZ <= 0.0) or (ATargetZ <= 0.0) or
     (AProjMass <= 0.0) or (ATargetMass <= 0.0) then
    Exit(0.0);

  ScreeningA := 0.8853 * BOHR_ANGSTROM /
    Sqrt(Power(AProjZ, 2.0 / 3.0) + Power(ATargetZ, 2.0 / 3.0));
  Result := AEnergyEv * (ATargetMass / (AProjMass + ATargetMass)) *
    (ScreeningA / (AProjZ * ATargetZ * COULOMB_EV_ANGSTROM));
end;

procedure ComputeEcksteinReflection(AProjZ, AProjMass, ATargetZ, ATargetMass, AEnergyEv: Double;
  out ARn, AMeanEnergyFracOfMax, AEReflMax: Double);
var
  Mu, Eps, EpsRn, EpsEf, RnUniv, MassFactor, MuPow: Double;
begin
  ARn := 0.0;
  AMeanEnergyFracOfMax := 0.35;
  AEReflMax := 0.0;

  if (AEnergyEv <= 0.0) or (AProjMass <= 0.0) or (ATargetMass <= 0.0) then
    Exit;

  Mu := ATargetMass / AProjMass;
  Eps := Max(1.0e-9, ComputeReducedEnergy(AProjZ, AProjMass, ATargetZ, ATargetMass, AEnergyEv));

  EpsRn := Eps / Power(1.0 + Mu, 2.52);
  RnUniv := 1.2 / (1.0 + 19.7489 * Power(EpsRn, 0.2148) + 200.0 * Power(EpsRn, 0.9655));
  MassFactor := 1.0 / (1.0 + Power(1.9244 / Mu, 3.7279));
  ARn := EnsureRange(RnUniv * MassFactor, 0.0, 0.95);

  AEReflMax := AEnergyEv;
  EpsEf := Eps / Power(1.0 + Mu, 2.5);
  MuPow := Power(Mu, 1.665);
  AMeanEnergyFracOfMax := EnsureRange(
    (0.65 * MuPow / (MuPow + 9.4959)) / (1.0 + 0.4201 * Power(EpsEf, 0.08)),
    0.02, 0.85);
end;

procedure ComputeSurfacePhaseReflection(const AMat: TMaterialEntry; const ABerg: TBergState;
  AProjZ, AProjMass, AEnergyEv: Double; out ARn, AMeanEnergyFracOfMax, AEReflMax: Double);
var
  ThetaO, ThetaN, ThetaM, FracSum, AtomWeight: Double;
  SumW, SumRn, SumRe, RnC, MeanC, EMaxC, StoichSum, MetalFrac, ReactFrac: Double;
  ZMetal, MassMetal: Double;

  procedure AccumulateAtom(AWeight, AZ, AMass: Double);
  begin
    if AWeight <= 0.0 then
      Exit;
    ComputeEcksteinReflection(AProjZ, AProjMass, AZ, AMass, AEnergyEv, RnC, MeanC, EMaxC);
    SumW := SumW + AWeight;
    SumRn := SumRn + AWeight * RnC;
    SumRe := SumRe + AWeight * RnC * MeanC;
  end;

  procedure AccumulateMetalPhase(APhaseWeight: Double);
  var
    K: Integer;
  begin
    if APhaseWeight <= 0.0 then
      Exit;
    if AMat.IsCompoundTarget and (Length(AMat.Components) > 0) then
    begin
      FracSum := 0.0;
      for K := 0 to High(AMat.Components) do
        if AMat.Components[K].Fraction > 0.0 then
          FracSum := FracSum + AMat.Components[K].Fraction;
      if FracSum > 0.0 then
      begin
        for K := 0 to High(AMat.Components) do
          if AMat.Components[K].Fraction > 0.0 then
            AccumulateAtom(APhaseWeight * (AMat.Components[K].Fraction / FracSum),
              AMat.Components[K].AtomicNumberZ, AMat.Components[K].MassAmu);
        Exit;
      end;
    end;
    AccumulateAtom(APhaseWeight, Max(1.0, Double(AMat.AtomicNumberZ)), Max(1.0, AMat.MassAmu));
  end;
begin
  ARn := 0.0;
  AMeanEnergyFracOfMax := 0.35;
  AEReflMax := Max(0.0, AEnergyEv);
  if AEnergyEv <= 0.0 then
    Exit;

  ThetaO := EnsureRange(ABerg.ThetaTargetO, 0.0, 1.0);
  ThetaN := EnsureRange(ABerg.ThetaTargetN, 0.0, 1.0);
  if ThetaO + ThetaN > 1.0 then
  begin
    AtomWeight := ThetaO + ThetaN;
    ThetaO := ThetaO / AtomWeight;
    ThetaN := ThetaN / AtomWeight;
  end;
  ThetaM := Max(0.0, 1.0 - ThetaO - ThetaN);

  SumW := 0.0;
  SumRn := 0.0;
  SumRe := 0.0;

  AccumulateMetalPhase(ThetaM);

  if (ThetaO > 0.0) and (AMat.Oxide.MetalStoichX > 0.0) and (AMat.Oxide.ReactiveStoichY > 0.0) then
  begin
    StoichSum := AMat.Oxide.MetalStoichX + AMat.Oxide.ReactiveStoichY;
    MetalFrac := AMat.Oxide.MetalStoichX / StoichSum;
    ReactFrac := AMat.Oxide.ReactiveStoichY / StoichSum;
    AccumulateMetalPhase(ThetaO * MetalFrac);
    AccumulateAtom(ThetaO * ReactFrac, Z_O, MASS_O_AMU);
  end
  else if ThetaO > 0.0 then
    AccumulateMetalPhase(ThetaO);

  if (ThetaN > 0.0) and (AMat.Nitride.MetalStoichX > 0.0) and (AMat.Nitride.ReactiveStoichY > 0.0) then
  begin
    StoichSum := AMat.Nitride.MetalStoichX + AMat.Nitride.ReactiveStoichY;
    MetalFrac := AMat.Nitride.MetalStoichX / StoichSum;
    ReactFrac := AMat.Nitride.ReactiveStoichY / StoichSum;
    AccumulateMetalPhase(ThetaN * MetalFrac);
    AccumulateAtom(ThetaN * ReactFrac, Z_N, MASS_N_AMU);
  end
  else if ThetaN > 0.0 then
    AccumulateMetalPhase(ThetaN);

  if SumW > 0.0 then
  begin
    ARn := EnsureRange(SumRn / SumW, 0.0, 0.95);
    if SumRn > 1.0e-18 then
      AMeanEnergyFracOfMax := EnsureRange(SumRe / SumRn, 0.02, 0.85)
    else
    begin
      GetTargetScatteringAtom(AMat, ZMetal, MassMetal);
      ComputeEcksteinReflection(AProjZ, AProjMass, ZMetal, MassMetal, AEnergyEv, RnC, MeanC, EMaxC);
      AMeanEnergyFracOfMax := MeanC;
    end;
  end;
end;

function CreateGaussianRacetrack(ATargetRadiusMm, ARadiusR0Mm, ASigmaRMm: Double): TRacetrackProfile;
var
  I: Integer;
  R, WPrev, WCurr, Dr, Total: Double;
begin
  if ATargetRadiusMm <= 0.0 then
    raise EArgumentOutOfRangeException.Create('TargetRadiusMm must be positive');
  if ASigmaRMm <= 0.0 then
    raise EArgumentOutOfRangeException.Create('SigmaRMm must be positive');

  Result := Default(TRacetrackProfile);
  Result.UseImportedBField := False;
  Result.RadiusR0Mm := ARadiusR0Mm;
  Result.SigmaRMm := ASigmaRMm;
  Result.TargetRadiusMm := ATargetRadiusMm;

  SetLength(Result.RadialBinsMm, DEFAULT_GAUSSIAN_BINS + 1);
  SetLength(Result.RadialCdf, DEFAULT_GAUSSIAN_BINS + 1);

  Result.RadialBinsMm[0] := 0.0;
  Result.RadialCdf[0] := 0.0;
  WPrev := 0.0;
  Dr := ATargetRadiusMm / DEFAULT_GAUSSIAN_BINS;

  for I := 1 to DEFAULT_GAUSSIAN_BINS do
  begin
    R := I * Dr;
    Result.RadialBinsMm[I] := R;
    WCurr := R * Exp(-0.5 * Sqr((R - ARadiusR0Mm) / ASigmaRMm));
    Result.RadialCdf[I] := Result.RadialCdf[I - 1] + 0.5 * (WPrev + WCurr) * Dr;
    WPrev := WCurr;
  end;

  Total := Result.RadialCdf[DEFAULT_GAUSSIAN_BINS];
  if Total > 0.0 then
  begin
    for I := 0 to DEFAULT_GAUSSIAN_BINS do
      Result.RadialCdf[I] := Result.RadialCdf[I] / Total;
    Result.RadialCdf[0] := 0.0;
    Result.RadialCdf[DEFAULT_GAUSSIAN_BINS] := 1.0;
  end
  else
  begin
    for I := 0 to DEFAULT_GAUSSIAN_BINS do
      Result.RadialCdf[I] := Sqr(Result.RadialBinsMm[I] / ATargetRadiusMm);
  end;
end;

function LoadBFieldCsvToRacetrack(const AFilePath: string; ATargetRadiusMm: Double): TRacetrackProfile;
var
  Lines: TArray<string>;
  Line, ColLower: string;
  Tokens: TArray<string>;
  Delim: Char;
  FS: TFormatSettings;
  ColR, ColZ, ColBr, ColBz: Integer;
  ScaleR, ScaleBr, ScaleBz: Double;
  HeaderFound: Boolean;
  RawSamples, SliceSamples: TArray<TBFieldSample>;
  RawCount, SliceCount, I: Integer;
  RVal, ZVal, BrVal, BzVal: Double;
  BestZ, BestAbsZ, ZTol: Double;
  BMaxMt, BScaleMt, WPrev, WCurr, Dr, Total, MeanR, VarR, SegW, MidR: Double;
  Weights: TArray<Double>;
begin
  if not TFile.Exists(AFilePath) then
    raise EFileNotFoundException.CreateFmt('B-field file not found: %s', [AFilePath]);

  Lines := TFile.ReadAllLines(AFilePath, TEncoding.UTF8);
  FS := TFormatSettings.Invariant;

  ColR := -1;
  ColZ := -1;
  ColBr := -1;
  ColBz := -1;
  ScaleR := 1.0;
  ScaleBr := 1.0;
  ScaleBz := 1.0;
  Delim := ',';
  HeaderFound := False;

  SetLength(RawSamples, Length(Lines));
  RawCount := 0;

  for I := 0 to High(Lines) do
  begin
    Line := Trim(Lines[I]);
    if (I = 0) and (Line <> '') and (Line[1] = #$FEFF) then
      Line := Trim(Copy(Line, 2, MaxInt));
    if (Line = '') or (Line[1] = '#') then
      Continue;

    if not HeaderFound then
    begin
      if Pos(#9, Line) > 0 then
        Delim := #9
      else if Pos(',', Line) > 0 then
        Delim := ','
      else
        Delim := ';';

      Tokens := Line.Split([Delim]);
      for var C := 0 to High(Tokens) do
      begin
        ColLower := LowerCase(Trim(Tokens[C]));
        if (ColR < 0) and (IsHeaderMatch(ColLower, 'r', 'r') or ColLower.StartsWith('radius')) then
        begin
          ColR := C;
          if ColLower.StartsWith('radius') then
            ScaleR := ParseLengthUnitScaleToMm(Tokens[C], 'radius')
          else
            ScaleR := ParseLengthUnitScaleToMm(Tokens[C], 'r');
        end
        else if (ColZ < 0) and (IsHeaderMatch(ColLower, 'z', 'z') or ColLower.StartsWith('height')) then
          ColZ := C
        else if (ColBr < 0) and ColLower.StartsWith('br') then
        begin
          ColBr := C;
          ScaleBr := ParseBFieldUnitScaleToMt(Tokens[C], 'br');
        end
        else if (ColBz < 0) and ColLower.StartsWith('bz') then
        begin
          ColBz := C;
          ScaleBz := ParseBFieldUnitScaleToMt(Tokens[C], 'bz');
        end;
      end;

      if (ColR < 0) or (ColBr < 0) or (ColBz < 0) then
        raise EArgumentException.Create('B-field CSV header must contain r, Br, and Bz columns');

      HeaderFound := True;
      Continue;
    end;

    Tokens := Line.Split([Delim]);
    if (ColR > High(Tokens)) or (ColBr > High(Tokens)) or (ColBz > High(Tokens)) then
      Continue;
    if (ColZ >= 0) and (ColZ > High(Tokens)) then
      Continue;

    if not TryStrToFloat(Trim(Tokens[ColR]), RVal, FS) then
      Continue;
    if not TryStrToFloat(Trim(Tokens[ColBr]), BrVal, FS) then
      Continue;
    if not TryStrToFloat(Trim(Tokens[ColBz]), BzVal, FS) then
      Continue;

    ZVal := 0.0;
    if (ColZ >= 0) and (not TryStrToFloat(Trim(Tokens[ColZ]), ZVal, FS)) then
      Continue;

    RawSamples[RawCount].RMm := RVal * ScaleR;
    RawSamples[RawCount].ZMm := ZVal;
    RawSamples[RawCount].BrMt := BrVal * ScaleBr;
    RawSamples[RawCount].BzMt := BzVal * ScaleBz;
    Inc(RawCount);
  end;

  SetLength(RawSamples, RawCount);
  if RawCount < 2 then
    raise EArgumentException.Create('B-field file contains fewer than two valid data rows');

  if ColZ >= 0 then
  begin
    BestZ := RawSamples[0].ZMm;
    BestAbsZ := Abs(BestZ);
    for I := 1 to RawCount - 1 do
    begin
      if (Abs(RawSamples[I].ZMm) < BestAbsZ - 1.0e-12) or
         ((Abs(Abs(RawSamples[I].ZMm) - BestAbsZ) <= 1.0e-12) and (RawSamples[I].ZMm >= 0.0) and (BestZ < 0.0)) then
      begin
        BestZ := RawSamples[I].ZMm;
        BestAbsZ := Abs(BestZ);
      end;
    end;

    ZTol := 1.0e-6 * Max(1.0, BestAbsZ);
    SetLength(SliceSamples, RawCount);
    SliceCount := 0;
    for I := 0 to RawCount - 1 do
    begin
      if Abs(RawSamples[I].ZMm - BestZ) <= ZTol then
      begin
        SliceSamples[SliceCount] := RawSamples[I];
        Inc(SliceCount);
      end;
    end;
    SetLength(SliceSamples, SliceCount);
  end
  else
    SliceSamples := RawSamples;

  SliceCount := 0;
  for I := 0 to High(SliceSamples) do
  begin
    if (SliceSamples[I].RMm >= 0.0) and
       ((ATargetRadiusMm <= 0.0) or (SliceSamples[I].RMm <= ATargetRadiusMm + 1.0e-9)) then
    begin
      SliceSamples[SliceCount] := SliceSamples[I];
      Inc(SliceCount);
    end;
  end;
  SetLength(SliceSamples, SliceCount);

  if SliceCount < 2 then
    raise EArgumentException.Create('B-field surface slice contains fewer than two points within target radius');

  TArray.Sort<TBFieldSample>(SliceSamples,
    TComparer<TBFieldSample>.Construct(
      function(const Left, Right: TBFieldSample): Integer
      begin
        if Left.RMm < Right.RMm then
          Result := -1
        else if Left.RMm > Right.RMm then
          Result := 1
        else
          Result := 0;
      end));

  BMaxMt := 0.0;
  for I := 0 to SliceCount - 1 do
  begin
    BMaxMt := Max(BMaxMt, Abs(SliceSamples[I].BrMt));
    BMaxMt := Max(BMaxMt, Abs(SliceSamples[I].BzMt));
  end;
  BScaleMt := Max(0.15 * BMaxMt, 1.0e-6);

  Result := Default(TRacetrackProfile);
  Result.UseImportedBField := True;
  if ATargetRadiusMm > 0.0 then
    Result.TargetRadiusMm := ATargetRadiusMm
  else
    Result.TargetRadiusMm := SliceSamples[SliceCount - 1].RMm;

  SetLength(Result.RadialBinsMm, SliceCount);
  SetLength(Result.RadialCdf, SliceCount);
  SetLength(Weights, SliceCount);

  for I := 0 to SliceCount - 1 do
  begin
    Result.RadialBinsMm[I] := SliceSamples[I].RMm;
    Weights[I] := SliceSamples[I].RMm * Sqr(SliceSamples[I].BrMt) /
      (Sqr(SliceSamples[I].BzMt) + Sqr(BScaleMt));
  end;

  Result.RadialCdf[0] := 0.0;
  WPrev := Weights[0];
  for I := 1 to SliceCount - 1 do
  begin
    WCurr := Weights[I];
    Dr := Result.RadialBinsMm[I] - Result.RadialBinsMm[I - 1];
    Result.RadialCdf[I] := Result.RadialCdf[I - 1] + 0.5 * (WPrev + WCurr) * Dr;
    WPrev := WCurr;
  end;

  Total := Result.RadialCdf[SliceCount - 1];
  if Total > 0.0 then
  begin
    for I := 0 to SliceCount - 1 do
      Result.RadialCdf[I] := Result.RadialCdf[I] / Total;
    Result.RadialCdf[0] := 0.0;
    Result.RadialCdf[SliceCount - 1] := 1.0;
  end
  else
  begin
    Result.RadialCdf[0] := 0.0;
    for I := 1 to SliceCount - 1 do
    begin
      Dr := Result.RadialBinsMm[I] - Result.RadialBinsMm[I - 1];
      Result.RadialCdf[I] := Result.RadialCdf[I - 1] +
        0.5 * (Result.RadialBinsMm[I - 1] + Result.RadialBinsMm[I]) * Dr;
    end;
    Total := Result.RadialCdf[SliceCount - 1];
    if Total > 0.0 then
      for I := 0 to SliceCount - 1 do
        Result.RadialCdf[I] := Result.RadialCdf[I] / Total;
    Result.RadialCdf[0] := 0.0;
    Result.RadialCdf[SliceCount - 1] := 1.0;
  end;

  MeanR := 0.0;
  for I := 1 to SliceCount - 1 do
  begin
    SegW := Result.RadialCdf[I] - Result.RadialCdf[I - 1];
    MidR := 0.5 * (Result.RadialBinsMm[I - 1] + Result.RadialBinsMm[I]);
    MeanR := MeanR + SegW * MidR;
  end;
  VarR := 0.0;
  for I := 1 to SliceCount - 1 do
  begin
    SegW := Result.RadialCdf[I] - Result.RadialCdf[I - 1];
    MidR := 0.5 * (Result.RadialBinsMm[I - 1] + Result.RadialBinsMm[I]);
    VarR := VarR + SegW * Sqr(MidR - MeanR);
  end;

  Result.RadiusR0Mm := MeanR;
  Result.SigmaRMm := Sqrt(Max(0.0, VarR));
end;

function ComputeTargetEmissionRates(const AMat: TMaterialEntry; const ABerg: TBergState;
  AIonCurrentA, APressureArPa: Double; ANegIonYieldOverride: Double = -1.0): TTargetEmissionRates;
var
  IonRate, GammaEff, EffMetalY, EffOxideY, EffNitrideY, TotalMatrixY: Double;
  FracSum, Vd: Double;
  PAr, PO2, PN2, PTot, FracAr, FracO2, FracN2: Double;
  RnAr, RnO, RnN, MeanFrac, EMaxTmp: Double;
  YieldO, YieldCN, RateO, RateCN: Double;
  Pairs: TArray<TSpeciesFluxPair>;
  PairCount, I: Integer;
begin
  Result := Default(TTargetEmissionRates);
  Result.NegIonSpecies := 'none';
  Result.SecondaryNegIonSpecies := 'none';

  GammaEff := ABerg.EffectiveGammaSEE;
  if GammaEff <= 0.0 then
    GammaEff := Max(0.0, AMat.GammaSEE);
  IonRate := Max(0.0, AIonCurrentA) / (E_CHARGE_C * (1.0 + Max(0.0, GammaEff)));
  ResolveEffectiveYields(AMat, ABerg, EffMetalY, EffOxideY, EffNitrideY);
  TotalMatrixY := EffMetalY + EffOxideY + EffNitrideY;

  SetLength(Pairs, Max(1, Length(AMat.Components)) + 2);
  PairCount := 0;

  if AMat.IsCompoundTarget and (Length(AMat.Components) > 0) then
  begin
    FracSum := 0.0;
    for I := 0 to High(AMat.Components) do
      if AMat.Components[I].Fraction > 0.0 then
        FracSum := FracSum + AMat.Components[I].Fraction;
    if FracSum <= 0.0 then
      FracSum := 1.0;

    for I := 0 to High(AMat.Components) do
    begin
      Pairs[PairCount].SpeciesName := AMat.Components[I].Symbol;
      Pairs[PairCount].Kind := skTargetNeutral;
      Pairs[PairCount].AtomicNumberZ := AMat.Components[I].AtomicNumberZ;
      Pairs[PairCount].MassAmu := AMat.Components[I].MassAmu;
      Pairs[PairCount].ChargeSign := 0;
      Pairs[PairCount].FluxPerS := IonRate * TotalMatrixY *
        (Max(0.0, AMat.Components[I].Fraction) / FracSum);
      Inc(PairCount);
    end;
  end
  else
  begin
    Pairs[PairCount].SpeciesName := AMat.Symbol;
    Pairs[PairCount].Kind := skTargetNeutral;
    Pairs[PairCount].AtomicNumberZ := AMat.AtomicNumberZ;
    Pairs[PairCount].MassAmu := AMat.MassAmu;
    Pairs[PairCount].ChargeSign := 0;
    Pairs[PairCount].FluxPerS := IonRate * TotalMatrixY;
    Inc(PairCount);
  end;

  if (ABerg.ThetaTargetO > 0.0) and (EffOxideY > 0.0) and
     (AMat.Oxide.MetalStoichX > 0.0) and (AMat.Oxide.ReactiveStoichY > 0.0) then
  begin
    Pairs[PairCount].SpeciesName := 'O';
    Pairs[PairCount].Kind := skTargetNeutral;
    Pairs[PairCount].AtomicNumberZ := Z_O;
    Pairs[PairCount].MassAmu := MASS_O_AMU;
    Pairs[PairCount].ChargeSign := 0;
    Pairs[PairCount].FluxPerS := IonRate * EffOxideY *
      (AMat.Oxide.ReactiveStoichY / AMat.Oxide.MetalStoichX);
    Inc(PairCount);
  end;

  if (ABerg.ThetaTargetN > 0.0) and (EffNitrideY > 0.0) and
     (AMat.Nitride.MetalStoichX > 0.0) and (AMat.Nitride.ReactiveStoichY > 0.0) then
  begin
    Pairs[PairCount].SpeciesName := 'N';
    Pairs[PairCount].Kind := skTargetNeutral;
    Pairs[PairCount].AtomicNumberZ := Z_N;
    Pairs[PairCount].MassAmu := MASS_N_AMU;
    Pairs[PairCount].ChargeSign := 0;
    Pairs[PairCount].FluxPerS := IonRate * EffNitrideY *
      (AMat.Nitride.ReactiveStoichY / AMat.Nitride.MetalStoichX);
    Inc(PairCount);
  end;

  SetLength(Pairs, PairCount);
  Result.SputteredRatesPerS := Pairs;

  PAr := Max(0.0, APressureArPa);
  PO2 := Max(0.0, ABerg.PartialPressureO2Pa);
  PN2 := Max(0.0, ABerg.PartialPressureN2Pa);
  PTot := PAr + PO2 + PN2;
  if PTot <= 0.0 then
  begin
    FracAr := 1.0;
    FracO2 := 0.0;
    FracN2 := 0.0;
  end
  else
  begin
    FracAr := PAr / PTot;
    FracO2 := PO2 / PTot;
    FracN2 := PN2 / PTot;
  end;

  Result.IonFracAr := FracAr;
  Result.IonFracO2 := FracO2;
  Result.IonFracN2 := FracN2;

  Vd := EffectiveDischargeVoltageV(AMat, ABerg);

  ComputeSurfacePhaseReflection(AMat, ABerg, Z_AR, MASS_AR_AMU, Vd, RnAr, MeanFrac, EMaxTmp);
  ComputeSurfacePhaseReflection(AMat, ABerg, Z_O, MASS_O_AMU, 0.5 * Vd, RnO, MeanFrac, EMaxTmp);
  ComputeSurfacePhaseReflection(AMat, ABerg, Z_N, MASS_N_AMU, 0.5 * Vd, RnN, MeanFrac, EMaxTmp);

  Result.ReflectedArRatePerS := IonRate * FracAr * RnAr;
  Result.ReflectedORatePerS := 2.0 * IonRate * FracO2 * RnO;
  Result.ReflectedNRatePerS := 2.0 * IonRate * FracN2 * RnN;

  RateO := 0.0;
  if (ABerg.ThetaTargetO > 0.0) and SameText(AMat.Oxide.NegIonSpecies, 'O-') then
  begin
    if ANegIonYieldOverride >= 0.0 then
      YieldO := ANegIonYieldOverride
    else
      YieldO := AMat.Oxide.NegIonYield;
    RateO := IonRate * ABerg.ThetaTargetO * Max(0.0, YieldO);
  end;

  RateCN := 0.0;
  if (ABerg.ThetaTargetN > 0.0) and SameText(AMat.Nitride.NegIonSpecies, 'CN-') then
  begin
    if ANegIonYieldOverride >= 0.0 then
      YieldCN := ANegIonYieldOverride
    else
      YieldCN := AMat.Nitride.NegIonYield;
    RateCN := IonRate * ABerg.ThetaTargetN * Max(0.0, YieldCN);
  end;

  if (RateO > 0.0) and ((RateCN <= 0.0) or (ABerg.ThetaTargetO >= ABerg.ThetaTargetN)) then
  begin
    Result.NegIonRatePerS := RateO;
    Result.NegIonSpecies := 'O-';
    Result.NegIonAtomicNumberZ := Z_O;
    Result.NegIonMassAmu := MASS_O_AMU;
    if RateCN > 0.0 then
    begin
      Result.SecondaryNegIonRatePerS := RateCN;
      Result.SecondaryNegIonSpecies := 'CN-';
      Result.SecondaryNegIonAtomicNumberZ := Z_CN;
      Result.SecondaryNegIonMassAmu := MASS_CN_AMU;
    end;
  end
  else if RateCN > 0.0 then
  begin
    Result.NegIonRatePerS := RateCN;
    Result.NegIonSpecies := 'CN-';
    Result.NegIonAtomicNumberZ := Z_CN;
    Result.NegIonMassAmu := MASS_CN_AMU;
    if RateO > 0.0 then
    begin
      Result.SecondaryNegIonRatePerS := RateO;
      Result.SecondaryNegIonSpecies := 'O-';
      Result.SecondaryNegIonAtomicNumberZ := Z_O;
      Result.SecondaryNegIonMassAmu := MASS_O_AMU;
    end;
  end;
end;

function SampleRacetrackPosition(var ARng: TXoshiro256; const ARacetrack: TRacetrackProfile): TVec3;
var
  U, Span, T, R, Phi: Double;
  Lo, Hi, Mid: Integer;
begin
  if (Length(ARacetrack.RadialBinsMm) >= 2) and
     (Length(ARacetrack.RadialCdf) = Length(ARacetrack.RadialBinsMm)) then
  begin
    U := ARng.NextDouble;
    Lo := 0;
    Hi := High(ARacetrack.RadialCdf);
    while Hi - Lo > 1 do
    begin
      Mid := (Lo + Hi) shr 1;
      if ARacetrack.RadialCdf[Mid] <= U then
        Lo := Mid
      else
        Hi := Mid;
    end;
    Span := ARacetrack.RadialCdf[Hi] - ARacetrack.RadialCdf[Lo];
    if Span > 0.0 then
      T := EnsureRange((U - ARacetrack.RadialCdf[Lo]) / Span, 0.0, 1.0)
    else
      T := 0.0;
    R := ARacetrack.RadialBinsMm[Lo] + T * (ARacetrack.RadialBinsMm[Hi] - ARacetrack.RadialBinsMm[Lo]);
  end
  else if ARacetrack.TargetRadiusMm > 0.0 then
    R := ARacetrack.TargetRadiusMm * Sqrt(ARng.NextDouble)
  else
    R := 0.0;

  if ARacetrack.TargetRadiusMm > 0.0 then
    R := EnsureRange(R, 0.0, ARacetrack.TargetRadiusMm);

  Phi := 2.0 * Pi * ARng.NextDouble;
  Result := TVec3.Create(R * Cos(Phi), R * Sin(Phi), 0.0);
end;

function SampleCosinePowerDirection(var ARng: TXoshiro256; AAlpha: Double): TVec3;
var
  U, CosTheta, SinTheta, Phi: Double;
begin
  U := EnsureRange(ARng.NextDouble, 0.0, 1.0 - 1.0e-12);
  CosTheta := EnsureRange(Power(1.0 - U, 1.0 / (AAlpha + 1.0)), 1.0e-9, 1.0);
  SinTheta := Sqrt(Max(0.0, 1.0 - CosTheta * CosTheta));
  Phi := 2.0 * Pi * ARng.NextDouble;
  Result := TVec3.Create(SinTheta * Cos(Phi), SinTheta * Sin(Phi), CosTheta);
end;

function SampleNormalDivergentDirection(var ARng: TXoshiro256; ASigmaRad: Double): TVec3;
var
  U, Theta, SinTheta, CosTheta, Phi: Double;
begin
  U := EnsureRange(ARng.NextDouble, 0.0, 1.0 - 1.0e-15);
  Theta := Min(0.25 * Pi, ASigmaRad * Sqrt(-2.0 * Ln(1.0 - U)));
  SinTheta := Sin(Theta);
  CosTheta := Cos(Theta);
  Phi := 2.0 * Pi * ARng.NextDouble;
  Result := TVec3.Create(SinTheta * Cos(Phi), SinTheta * Sin(Phi), CosTheta);
end;

function SampleThompsonEnergyEv(var ARng: TXoshiro256; AUsEv, AEmaxEv: Double): Double;
var
  Us, Emax, K, U, T, E, GammaEion, Accept: Double;
  Attempt: Integer;
begin
  Us := Max(0.1, AUsEv);
  Emax := Max(Us, AEmaxEv);
  K := Emax / (Emax + Us);
  GammaEion := Emax + Us;

  for Attempt := 0 to 63 do
  begin
    U := EnsureRange(ARng.NextDouble, 1.0e-12, 1.0 - 1.0e-15);
    T := K * Sqrt(U);
    E := Us * T / (1.0 - T);
    if E > Emax then
      E := Emax;
    Accept := 1.0 - Sqrt((E + Us) / GammaEion);
    if (Accept > 0.0) and (ARng.NextDouble <= Accept) then
      Exit(E);
    Result := E;
  end;
end;

function ComputeYamamuraAlpha(AIonEnergyEv: Double): Double;
var
  T: Double;
begin
  T := EnsureRange((AIonEnergyEv - 300.0) / 700.0, 0.0, 1.0);
  Result := 0.7 + 0.6 * T;
end;

function SampleReflectedEnergyEv(var ARng: TXoshiro256; AMeanFrac, AEReflMax: Double): Double;
var
  MeanX, ExpPower, U: Double;
begin
  if AEReflMax <= 0.0 then
    Exit(0.0);
  MeanX := EnsureRange(AMeanFrac, 0.02, 0.85);
  ExpPower := (1.0 - MeanX) / MeanX;
  U := EnsureRange(ARng.NextDouble, 1.0e-12, 1.0);
  Result := AEReflMax * Power(U, ExpPower);
end;

procedure ResolveSputteredSpeciesParams(var ARng: TXoshiro256; const AMat: TMaterialEntry;
  const ABerg: TBergState; const ARates: TTargetEmissionRates; const ASpeciesName: string;
  out AName: string; out AZ: Integer; out AMass, AUsEv: Double);
var
  I: Integer;
  TotalFlux, Pick, Acc: Double;
  ThetaO, ThetaN, ThetaM, UsO, UsN: Double;
begin
  AName := Trim(ASpeciesName);

  if (AName = '') and (Length(ARates.SputteredRatesPerS) > 0) then
  begin
    TotalFlux := 0.0;
    for I := 0 to High(ARates.SputteredRatesPerS) do
      TotalFlux := TotalFlux + Max(0.0, ARates.SputteredRatesPerS[I].FluxPerS);

    if TotalFlux > 0.0 then
    begin
      Pick := ARng.NextDouble * TotalFlux;
      Acc := 0.0;
      for I := 0 to High(ARates.SputteredRatesPerS) do
      begin
        if ARates.SputteredRatesPerS[I].FluxPerS <= 0.0 then
          Continue;
        AName := ARates.SputteredRatesPerS[I].SpeciesName;
        Acc := Acc + ARates.SputteredRatesPerS[I].FluxPerS;
        if Pick < Acc then
          Break;
      end;
    end
    else
      AName := ARates.SputteredRatesPerS[0].SpeciesName;
  end;

  if AName = '' then
  begin
    if AMat.IsCompoundTarget and (Length(AMat.Components) > 0) then
      AName := AMat.Components[0].Symbol
    else
      AName := AMat.Symbol;
  end;

  if AMat.IsCompoundTarget then
  begin
    for I := 0 to High(AMat.Components) do
    begin
      if SameText(AMat.Components[I].Symbol, AName) then
      begin
        AName := AMat.Components[I].Symbol;
        AZ := AMat.Components[I].AtomicNumberZ;
        AMass := AMat.Components[I].MassAmu;
        if AMat.Components[I].SurfaceBindingEv > 0.0 then
          AUsEv := AMat.Components[I].SurfaceBindingEv
        else
          AUsEv := Max(0.1, AMat.SurfaceBindingEv);
        Exit;
      end;
    end;
  end;

  if SameText(AName, 'O') then
  begin
    AName := 'O';
    AZ := Z_O;
    AMass := MASS_O_AMU;
    if AMat.Oxide.SurfaceBindingEv > 0.0 then
      AUsEv := AMat.Oxide.SurfaceBindingEv
    else
      AUsEv := 5.0;
    Exit;
  end;

  if SameText(AName, 'N') then
  begin
    AName := 'N';
    AZ := Z_N;
    AMass := MASS_N_AMU;
    if AMat.Nitride.SurfaceBindingEv > 0.0 then
      AUsEv := AMat.Nitride.SurfaceBindingEv
    else
      AUsEv := 5.0;
    Exit;
  end;

  AName := AMat.Symbol;
  AZ := AMat.AtomicNumberZ;
  AMass := AMat.MassAmu;
  ThetaO := EnsureRange(ABerg.ThetaTargetO, 0.0, 1.0);
  ThetaN := EnsureRange(ABerg.ThetaTargetN, 0.0, 1.0);
  ThetaM := Max(0.0, 1.0 - ThetaO - ThetaN);
  if AMat.Oxide.SurfaceBindingEv > 0.0 then
    UsO := AMat.Oxide.SurfaceBindingEv
  else
    UsO := AMat.SurfaceBindingEv;
  if AMat.Nitride.SurfaceBindingEv > 0.0 then
    UsN := AMat.Nitride.SurfaceBindingEv
  else
    UsN := AMat.SurfaceBindingEv;
  AUsEv := ThetaM * AMat.SurfaceBindingEv + ThetaO * UsO + ThetaN * UsN;
  if AUsEv <= 0.0 then
    AUsEv := 5.0;
end;

function SampleTargetParticle(var ARng: TXoshiro256; const AMat: TMaterialEntry;
  const ARacetrack: TRacetrackProfile; const ABerg: TBergState;
  const ARates: TTargetEmissionRates; ASelectKind: TSpeciesKind;
  const ASpeciesName: string): TBirthParticle;
var
  Vd, UsEv, Emax, Alpha, IonMass, IonE: Double;
  ProjZ, ProjMass, ProjE: Double;
  Rn, MeanFrac, EReflMax, TotalRefl, Pick, EBirth: Double;
  ReqName, ChosenName: string;
begin
  Result := Default(TBirthParticle);
  Result.PosLocalMm := SampleRacetrackPosition(ARng, ARacetrack);
  Result.SpeciesKind := ASelectKind;

  Vd := EffectiveDischargeVoltageV(AMat, ABerg);
  ReqName := Trim(ASpeciesName);

  case ASelectKind of
    skTargetNeutral:
      begin
        ResolveSputteredSpeciesParams(ARng, AMat, ABerg, ARates, ReqName,
          Result.SpeciesName, Result.AtomicNumberZ, Result.MassAmu, UsEv);
        Result.ChargeSign := 0;
        if (ARates.IonFracO2 > 0.0) or (ARates.IonFracN2 > 0.0) then
        begin
          Pick := ARng.NextDouble;
          if Pick < ARates.IonFracAr then
          begin
            IonMass := MASS_AR_AMU;
            IonE := Vd;
          end
          else if Pick < ARates.IonFracAr + ARates.IonFracO2 then
          begin
            IonMass := MASS_O_AMU;
            IonE := 0.5 * Vd;
          end
          else
          begin
            IonMass := MASS_N_AMU;
            IonE := 0.5 * Vd;
          end;
        end
        else
        begin
          IonMass := MASS_AR_AMU;
          IonE := Vd;
        end;
        Emax := ComputeBackwardRecoilEmaxEv(IonMass, Result.MassAmu, IonE, UsEv);
        Result.EnergyEv := SampleThompsonEnergyEv(ARng, UsEv, Emax);
        Alpha := ComputeYamamuraAlpha(IonE);
        Result.DirLocal := SampleCosinePowerDirection(ARng, Alpha);
      end;

    skReflectedGas:
      begin
        if ReqName = '' then
        begin
          TotalRefl := Max(0.0, ARates.ReflectedArRatePerS) +
            Max(0.0, ARates.ReflectedORatePerS) +
            Max(0.0, ARates.ReflectedNRatePerS);
          if TotalRefl > 0.0 then
          begin
            Pick := ARng.NextDouble * TotalRefl;
            if Pick < Max(0.0, ARates.ReflectedArRatePerS) then
              ChosenName := 'Ar'
            else if Pick < Max(0.0, ARates.ReflectedArRatePerS) + Max(0.0, ARates.ReflectedORatePerS) then
              ChosenName := 'O'
            else
              ChosenName := 'N';
          end
          else
            ChosenName := 'Ar';
        end
        else
          ChosenName := ReqName;

        if SameText(ChosenName, 'O') or SameText(ChosenName, 'O0') then
        begin
          Result.SpeciesName := 'O';
          Result.AtomicNumberZ := Z_O;
          Result.MassAmu := MASS_O_AMU;
          ProjZ := Z_O;
          ProjMass := MASS_O_AMU;
          ProjE := 0.5 * Vd;
        end
        else if SameText(ChosenName, 'N') or SameText(ChosenName, 'N0') then
        begin
          Result.SpeciesName := 'N';
          Result.AtomicNumberZ := Z_N;
          Result.MassAmu := MASS_N_AMU;
          ProjZ := Z_N;
          ProjMass := MASS_N_AMU;
          ProjE := 0.5 * Vd;
        end
        else
        begin
          Result.SpeciesName := 'Ar';
          Result.AtomicNumberZ := Z_AR;
          Result.MassAmu := MASS_AR_AMU;
          ProjZ := Z_AR;
          ProjMass := MASS_AR_AMU;
          ProjE := Vd;
        end;

        Result.ChargeSign := 0;
        ComputeSurfacePhaseReflection(AMat, ABerg, ProjZ, ProjMass, ProjE,
          Rn, MeanFrac, EReflMax);
        Result.EnergyEv := SampleReflectedEnergyEv(ARng, MeanFrac, EReflMax);
        Result.DirLocal := SampleCosinePowerDirection(ARng, 1.0);
      end;

    skNegativeIon:
      begin
        if SameText(ReqName, 'CN-') or
           ((ReqName = '') and SameText(ARates.NegIonSpecies, 'CN-')) or
           ((ReqName = '') and (ARates.NegIonSpecies = '') and
            SameText(AMat.Nitride.NegIonSpecies, 'CN-') and
            (ABerg.ThetaTargetN > ABerg.ThetaTargetO)) then
        begin
          Result.SpeciesName := 'CN-';
          Result.AtomicNumberZ := Z_CN;
          Result.MassAmu := MASS_CN_AMU;
        end
        else
        begin
          Result.SpeciesName := 'O-';
          Result.AtomicNumberZ := Z_O;
          Result.MassAmu := MASS_O_AMU;
        end;

        Result.ChargeSign := -1;
        EBirth := 1.0 + 9.0 * ARng.NextDouble;
        Result.EnergyEv := Vd + EBirth;
        Result.DirLocal := SampleNormalDivergentDirection(ARng, DegToRad(NEG_ION_SIGMA_DEG));
      end;

    skPositiveIon:
      begin
        Result.SpeciesName := 'Ar+';
        Result.AtomicNumberZ := Z_AR;
        Result.MassAmu := MASS_AR_AMU;
        Result.ChargeSign := 1;
        Result.EnergyEv := 1.0;
        Result.DirLocal := SampleCosinePowerDirection(ARng, 1.0);
      end;

    skCxNeutral:
      begin
        Result.SpeciesName := 'Ar';
        Result.AtomicNumberZ := Z_AR;
        Result.MassAmu := MASS_AR_AMU;
        Result.ChargeSign := 0;
        Result.EnergyEv := Max(0.025, 0.1 * Vd);
        Result.DirLocal := SampleCosinePowerDirection(ARng, 1.0);
      end;
  end;
end;

end.
