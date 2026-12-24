unit PVDCalc.SheathBipolar;

interface

uses
  System.SysUtils, System.Math,
  PVDCalc.Types;

type
  TSheathDiagnosticFlag = (
    sfNone,
    sfInsulatingDcClamped,
    sfGlobalAnodeLock,
    sfElectronSheathActive
  );
  TSheathDiagnosticFlags = set of TSheathDiagnosticFlag;

  TSheathInput = record
    BiasMode: TBiasMode;
    BiasV: Double;
    BiasOffV: Double;
    BiasFreqKHz: Double;
    BiasDuty: Double;
    IsInsulating: Boolean;
    SubThicknessMm: Double;
    SubEpsilonR: Double;
    HolderAreaMm2: Double;
    WallAreaMm2: Double;
    PlasmaVp0V: Double;
    RfVpAmplitudeV: Double;
    ElectronTempEv: Double;
    NiScale: Double;
    MetalIonFrac: Double;
    DissocO2Frac: Double;
    DissocN2Frac: Double;
    PressureArPa: Double;
    PressureO2Pa: Double;
    PressureN2Pa: Double;
    GasTempK: Double;
    DischargePowerW: Double;
    LiftDMm: Double;
    RadialOffsetMm: Double;
    TargetMassAmu: Double;
    IonTempEv: Double;
  end;

  TSheathResult = record
    EffectiveVpV: Double;
    EffectiveSurfV: Double;
    SheathDropV: Double;
    SheathThicknessMm: Double;
    CriticalAreaRatioMuC: Double;
    LocalPlasmaDensityM3: Double;
    EffectiveIonMassAmu: Double;
    MetalIonMassAmu: Double;
    BohmIonFluxMm2S: Double;
    EffectivePosIonFluxMm2S: Double;
    ElectronFluxMm2S: Double;
    ElectronHeatingWCm2: Double;
    IonToNeutralRatio: Double;
    IonIedBinsEv: TArray<Double>;
    IonIedWeights: TArray<Double>;
    SpeciesIedWeights: array[0..5] of TArray<Double>;
    RfBimodalWidthEv: Double;
    CxNeutralFluxMm2S: Double;
    CxGasFluxMm2S: array[0..2] of Double;
    CxGasBinsEv: TArray<Double>;
    CxGasWeights: array[0..2] of TArray<Double>;
    NegIonEnergyShiftEv: Double;
    NegIonPhaseWeights: TArray<Double>;
    NegIonPhaseShiftsEv: TArray<Double>;
    IonSpeciesFractions: array[0..5] of Double;
    Flags: TSheathDiagnosticFlags;
  end;

function ComputeChildLangmuirThicknessMm(ADeltaVsV, ANeM3, ATeEv: Double): Double;
function ComputeFloatingPotentialV(AVpV, ATeEv, AEffectiveIonMassAmu: Double): Double;
function SolveBipolarSheath(const AInput: TSheathInput;
  AArrivingMetalFluxMm2S: Double; ASeed: UInt64): TSheathResult;
procedure ApplySheathToProbeEad(const ASheath: TSheathResult;
  var AProbe: TProbeEad3D);

implementation

const
  N_SHEATH_PARTICLES = 16384;
  IED_BINS = 256;
  CX_BINS = 64;
  MAX_CX_STEPS = 1024;
  DEFAULT_ION_TEMP_EV = 0.05;
  RF_PLASMA_FREQ_HZ = 13.56e6;

  REF_POWER_W = 250.0;
  REF_PRESSURE_PA = 0.2666447;
  REF_LIFT_MM = 100.0;
  RADIAL_SIGMA_MM = 60.0;

  MASS_AR_AMU = 39.948;
  MASS_O2_AMU = 31.998;
  MASS_O_AMU = 15.999;
  MASS_N2_AMU = 28.014;
  MASS_N_AMU = 14.007;

  SIGMA_CX_AR_MM2 = 4.5e-13;
  SIGMA_CX_O2_MM2 = 2.5e-13;
  SIGMA_CX_N2_MM2 = 3.0e-13;
  SIGMA_CX_O_MM2 = 1.5e-13;
  SIGMA_CX_N_MM2 = 1.0e-13;
  CX_SIGMA_MAX_MULT = 1.3;

  ION_SPECIES_NAMES: array[0..5] of string = (
    'Ar+', 'M+', 'O2+', 'O+', 'N2+', 'N+'
  );
  CX_GAS_NAMES: array[0..2] of string = (
    'Ar', 'O2', 'N2'
  );
  CX_GAS_MASSES: array[0..2] of Double = (
    MASS_AR_AMU, MASS_O2_AMU, MASS_N2_AMU
  );

type
  TSheathContext = record
    NiM3: Double;
    TeEv: Double;
    TiEv: Double;
    Vp0V: Double;
    VfV: Double;
    MeffAmu: Double;
    MetalMassAmu: Double;
    MuC: Double;
    BohmFluxMm2S: Double;
    ElectronSatFluxMm2S: Double;
    AreaRatioRhoA: Double;
    IonFractions: array[0..5] of Double;
    GasDensityMm3: array[0..2] of Double;
    SpeciesPartnerGas: array[0..5] of Integer;
    SpeciesSigmaRefMm2: array[0..5] of Double;
  end;

function LnBesselI0(AX: Double): Double;
var
  X, Sum, Term, HalfX, InvX, InvX2: Double;
  K: Integer;
begin
  X := Abs(AX);
  if X <= 1.0e-12 then
    Exit(0.0);
  if X <= 20.0 then
  begin
    HalfX := 0.5 * X;
    Sum := 1.0;
    Term := 1.0;
    for K := 1 to 60 do
    begin
      Term := Term * Sqr(HalfX / K);
      Sum := Sum + Term;
      if Term <= 1.0e-16 * Sum then
        Break;
    end;
    Result := Ln(Sum);
  end
  else
  begin
    InvX := 1.0 / X;
    InvX2 := InvX * InvX;
    Result := X - 0.5 * Ln(2.0 * Pi * X) +
      Ln(1.0 + 0.125 * InvX + (9.0 / 128.0) * InvX2 + (75.0 / 1024.0) * InvX2 * InvX);
  end;
end;

function ComputeChildLangmuirThicknessMm(ADeltaVsV, ANeM3, ATeEv: Double): Double;
var
  LambdaDeM: Double;
begin
  if (ADeltaVsV <= 0.0) or (ANeM3 <= 0.0) or (ATeEv <= 0.0) then
    Exit(0.0);
  LambdaDeM := Sqrt((EPS0_SI * ATeEv) / (ANeM3 * E_CHARGE_C));
  Result := 1.0e3 * (Sqrt(2.0) / 3.0) * LambdaDeM * Power((2.0 * ADeltaVsV) / ATeEv, 0.75);
end;

function ComputeFloatingPotentialV(AVpV, ATeEv, AEffectiveIonMassAmu: Double): Double;
var
  MassRatio: Double;
begin
  if (ATeEv <= 0.0) or (AEffectiveIonMassAmu <= 0.0) then
    Exit(AVpV);
  MassRatio := (AEffectiveIonMassAmu * AMU_KG) / (2.0 * Pi * Sqr(0.61) * ME_KG);
  if MassRatio <= 1.0 then
    Exit(AVpV);
  Result := AVpV - 0.5 * ATeEv * Ln(MassRatio);
end;

function ComputeRfBimodalWidthEv(AVrfEffV, ADeltaVsV, ASclMm, AMeffAmu,
  AFreqHz: Double): Double;
var
  Omega, IonVelMs, TauI: Double;
begin
  if (AVrfEffV <= 0.0) or (ADeltaVsV <= 0.0) then
    Exit(0.0);
  Omega := 2.0 * Pi * Max(1.0, AFreqHz);
  IonVelMs := Sqrt((2.0 * E_CHARGE_C * ADeltaVsV) / (Max(1.0, AMeffAmu) * AMU_KG));
  if (IonVelMs > 0.0) and (ASclMm > 0.0) then
  begin
    TauI := (3.0 * ASclMm * 1.0e-3) / IonVelMs;
    Result := Min(2.0 * AVrfEffV, (8.0 * AVrfEffV) / (Omega * TauI));
  end
  else
    Result := 2.0 * AVrfEffV;
end;

function EvalCxSigmaMm2(ASigmaRefMm2, AEnergyEv: Double): Double; inline;
var
  Factor: Double;
begin
  if ASigmaRefMm2 <= 0.0 then
    Exit(0.0);
  Factor := 1.0 - 0.045 * Ln(Max(AEnergyEv, 1.0) / 50.0);
  Result := ASigmaRefMm2 * EnsureRange(Factor * Factor, 0.7, CX_SIGMA_MAX_MULT);
end;

function BuildSheathContext(const AInput: TSheathInput): TSheathContext;
var
  PAr, PO2, PN2, PTot, GasTempK: Double;
  PressFactor, PowerFactor, DistFactor, RadFactor: Double;
  FMetal, Rem, DissocO2, DissocN2: Double;
  Masses: array[0..5] of Double;
  InvSqrtSum, BohmSpeedMs, ElectronThermalMs: Double;
  K: Integer;
begin
  Result := Default(TSheathContext);

  PAr := Max(0.0, AInput.PressureArPa);
  PO2 := Max(0.0, AInput.PressureO2Pa);
  PN2 := Max(0.0, AInput.PressureN2Pa);
  PTot := PAr + PO2 + PN2;

  Result.TeEv := Max(0.05, AInput.ElectronTempEv);
  if AInput.IonTempEv > 0.0 then
    Result.TiEv := Max(0.01, AInput.IonTempEv)
  else
    Result.TiEv := DEFAULT_ION_TEMP_EV;
  if AInput.RfVpAmplitudeV > 0.0 then
    Result.Vp0V := AInput.PlasmaVp0V + Result.TeEv * LnBesselI0(AInput.RfVpAmplitudeV / Result.TeEv)
  else
    Result.Vp0V := AInput.PlasmaVp0V;
  Result.AreaRatioRhoA := Max(0.0, AInput.HolderAreaMm2) / Max(AInput.WallAreaMm2, 1.0);

  if (AInput.NiScale > 0.0) and (AInput.DischargePowerW > 0.0) then
  begin
    if PTot <= 0.0 then
      PressFactor := 1.0
    else
      PressFactor := Sqrt(Max(PTot, 0.05) / REF_PRESSURE_PA);
    PowerFactor := AInput.DischargePowerW / REF_POWER_W;
    DistFactor := Power(REF_LIFT_MM / Max(AInput.LiftDMm, 20.0), 1.5);
    RadFactor := Exp(-Sqr(AInput.RadialOffsetMm) / (2.0 * Sqr(RADIAL_SIGMA_MM)));
    Result.NiM3 := AInput.NiScale * PowerFactor * PressFactor * DistFactor * RadFactor;
  end
  else
    Result.NiM3 := 0.0;

  FMetal := EnsureRange(AInput.MetalIonFrac, 0.0, 0.9);
  Rem := 1.0 - FMetal;
  DissocO2 := EnsureRange(AInput.DissocO2Frac, 0.0, 1.0);
  DissocN2 := EnsureRange(AInput.DissocN2Frac, 0.0, 1.0);

  Result.IonFractions[1] := FMetal;
  if PTot <= 0.0 then
  begin
    Result.IonFractions[0] := Rem;
    Result.IonFractions[2] := 0.0;
    Result.IonFractions[3] := 0.0;
    Result.IonFractions[4] := 0.0;
    Result.IonFractions[5] := 0.0;
  end
  else
  begin
    Result.IonFractions[0] := Rem * (PAr / PTot);
    Result.IonFractions[2] := Rem * (PO2 / PTot) * (1.0 - DissocO2);
    Result.IonFractions[3] := Rem * (PO2 / PTot) * DissocO2;
    Result.IonFractions[4] := Rem * (PN2 / PTot) * (1.0 - DissocN2);
    Result.IonFractions[5] := Rem * (PN2 / PTot) * DissocN2;
  end;

  Masses[0] := MASS_AR_AMU;
  if AInput.TargetMassAmu > 0.0 then
    Masses[1] := AInput.TargetMassAmu
  else
    Masses[1] := MASS_AR_AMU;
  Result.MetalMassAmu := Masses[1];
  Masses[2] := MASS_O2_AMU;
  Masses[3] := MASS_O_AMU;
  Masses[4] := MASS_N2_AMU;
  Masses[5] := MASS_N_AMU;

  InvSqrtSum := 0.0;
  for K := 0 to 5 do
    if Result.IonFractions[K] > 0.0 then
      InvSqrtSum := InvSqrtSum + Result.IonFractions[K] / Sqrt(Masses[K]);
  if InvSqrtSum > 0.0 then
  begin
    Result.MeffAmu := 1.0 / Sqr(InvSqrtSum);
    for K := 0 to 5 do
      if Result.IonFractions[K] > 0.0 then
        Result.IonFractions[K] := (Result.IonFractions[K] / Sqrt(Masses[K])) / InvSqrtSum;
  end
  else
    Result.MeffAmu := MASS_AR_AMU;

  Result.MuC := Sqrt((2.3 * ME_KG) / (Result.MeffAmu * AMU_KG));
  Result.VfV := ComputeFloatingPotentialV(Result.Vp0V, Result.TeEv, Result.MeffAmu);

  BohmSpeedMs := Sqrt((E_CHARGE_C * Result.TeEv) / (Result.MeffAmu * AMU_KG));
  Result.BohmFluxMm2S := 0.61 * Result.NiM3 * BohmSpeedMs * 1.0e-6;

  ElectronThermalMs := Sqrt((8.0 * E_CHARGE_C * Result.TeEv) / (Pi * ME_KG));
  Result.ElectronSatFluxMm2S := 0.25 * Result.NiM3 * ElectronThermalMs * 1.0e-6;

  GasTempK := Max(50.0, AInput.GasTempK);
  Result.GasDensityMm3[0] := PressureToDensityMm3(PAr, GasTempK);
  Result.GasDensityMm3[1] := PressureToDensityMm3(PO2, GasTempK);
  Result.GasDensityMm3[2] := PressureToDensityMm3(PN2, GasTempK);

  Result.SpeciesPartnerGas[0] := 0;
  Result.SpeciesPartnerGas[1] := -1;
  Result.SpeciesPartnerGas[2] := 1;
  Result.SpeciesPartnerGas[3] := 1;
  Result.SpeciesPartnerGas[4] := 2;
  Result.SpeciesPartnerGas[5] := 2;

  Result.SpeciesSigmaRefMm2[0] := SIGMA_CX_AR_MM2;
  Result.SpeciesSigmaRefMm2[1] := 0.0;
  Result.SpeciesSigmaRefMm2[2] := SIGMA_CX_O2_MM2;
  Result.SpeciesSigmaRefMm2[3] := SIGMA_CX_O_MM2;
  Result.SpeciesSigmaRefMm2[4] := SIGMA_CX_N2_MM2;
  Result.SpeciesSigmaRefMm2[5] := SIGMA_CX_N_MM2;
end;

procedure ResolveRegimeForSurfaceV(const ACtx: TSheathContext; ASurfV: Double;
  out AVpV, ADeltaVsV, ADeltaVeV: Double; out AIsElectronSheath: Boolean;
  out AFlags: TSheathDiagnosticFlags);
var
  JeOverJi, R, X, InvOnePlusRho, LogTerm, ValTerm, VpIon: Double;
begin
  AFlags := [];
  AIsElectronSheath := False;
  ADeltaVsV := 0.0;
  ADeltaVeV := 0.0;

  if (ACtx.BohmFluxMm2S > 0.0) and (ACtx.ElectronSatFluxMm2S > 0.0) then
    JeOverJi := ACtx.ElectronSatFluxMm2S / ACtx.BohmFluxMm2S
  else if ACtx.MuC > 0.0 then
    JeOverJi := 1.0 / ACtx.MuC
  else
    JeOverJi := 1.0e12;

  InvOnePlusRho := 1.0 / (1.0 + ACtx.AreaRatioRhoA);
  R := ACtx.AreaRatioRhoA * JeOverJi * InvOnePlusRho;

  X := (ASurfV - ACtx.Vp0V) / ACtx.TeEv;
  if R <= 0.0 then
    VpIon := ACtx.Vp0V
  else
  begin
    LogTerm := Ln(R) + X;
    if LogTerm > 50.0 then
      VpIon := ACtx.Vp0V + ACtx.TeEv * LogTerm
    else if LogTerm < -50.0 then
      VpIon := ACtx.Vp0V
    else
    begin
      ValTerm := InvOnePlusRho + Exp(LogTerm);
      if ValTerm <= 1.0 then
        VpIon := ACtx.Vp0V
      else
        VpIon := ACtx.Vp0V + ACtx.TeEv * Ln(ValTerm);
    end;
  end;

  if (R < 1.0) and (ASurfV > VpIon) then
  begin
    AVpV := ACtx.Vp0V - ACtx.TeEv * Ln(Max(1.0e-15, (1.0 + ACtx.AreaRatioRhoA) * (1.0 - R)));
    AIsElectronSheath := True;
    ADeltaVeV := Max(0.0, ASurfV - AVpV);
    Include(AFlags, sfElectronSheathActive);
  end
  else
  begin
    AVpV := VpIon;
    ADeltaVsV := Max(0.0, AVpV - ASurfV);
    if (R >= 1.0) and (ASurfV >= ACtx.Vp0V) then
      Include(AFlags, sfGlobalAnodeLock);
  end;
end;

procedure PopulateThermalIed(ATeEv, AEMaxEv: Double;
  out ABinsEv, AWeights: TArray<Double>);
var
  J: Integer;
  BinW, E, SumW: Double;
begin
  SetLength(ABinsEv, IED_BINS);
  SetLength(AWeights, IED_BINS);
  BinW := Max(1.0, AEMaxEv) / IED_BINS;
  SumW := 0.0;
  for J := 0 to IED_BINS - 1 do
  begin
    E := (J + 0.5) * BinW;
    ABinsEv[J] := E;
    AWeights[J] := E * Exp(-Min(700.0, E / Max(0.05, ATeEv)));
    SumW := SumW + AWeights[J];
  end;
  if SumW > 0.0 then
    for J := 0 to IED_BINS - 1 do
      AWeights[J] := AWeights[J] / SumW;
end;

procedure RunIonSheathMc(const ACtx: TSheathContext; ADeltaVsV, ASclMm,
  ARfBimodalWidthEv, AEMaxEv: Double; ASeed: UInt64;
  out ABinsEv, AWeights: TArray<Double>;
  out ASpeciesWeights: TArray<TArray<Double>>;
  out ACxRatio: Double;
  out ACxGasRatios: TArray<Double>;
  out ACxBinsEv: TArray<Double>;
  out ACxGasWeights: TArray<TArray<Double>>);
var
  Rng: TXoshiro256;
  SpCounts: array[0..5] of Integer;
  CxGasEvents: array[0..2] of Integer;
  K, G, J, MaxK, AssignedCount, P, Steps, PartnerGas, BinIdx, CxBinIdx, CxEvents: Integer;
  BinW, CxBinW, InvScl, SigmaRef, SigmaMax, MacroMax, X, VBirth, StepX, U, VX, ECur: Double;
  SigmaTrue, EFinal, Phase: Double;
  HadCx: Boolean;
begin
  SetLength(ABinsEv, IED_BINS);
  SetLength(AWeights, IED_BINS);
  SetLength(ASpeciesWeights, 6);
  for K := 0 to 5 do
    SetLength(ASpeciesWeights[K], IED_BINS);

  BinW := Max(1.0, AEMaxEv) / IED_BINS;
  for J := 0 to IED_BINS - 1 do
  begin
    ABinsEv[J] := (J + 0.5) * BinW;
    AWeights[J] := 0.0;
  end;

  SetLength(ACxBinsEv, CX_BINS);
  SetLength(ACxGasRatios, 3);
  SetLength(ACxGasWeights, 3);
  CxBinW := Max(1.0, AEMaxEv) / CX_BINS;
  for J := 0 to CX_BINS - 1 do
    ACxBinsEv[J] := (J + 0.5) * CxBinW;
  for G := 0 to 2 do
  begin
    ACxGasRatios[G] := 0.0;
    CxGasEvents[G] := 0;
    SetLength(ACxGasWeights[G], CX_BINS);
  end;
  ACxRatio := 0.0;

  if (ADeltaVsV <= 0.0) or (ACtx.BohmFluxMm2S <= 0.0) then
    Exit;

  AssignedCount := 0;
  MaxK := 0;
  for K := 0 to 5 do
  begin
    SpCounts[K] := Round(ACtx.IonFractions[K] * N_SHEATH_PARTICLES);
    AssignedCount := AssignedCount + SpCounts[K];
    if ACtx.IonFractions[K] > ACtx.IonFractions[MaxK] then
      MaxK := K;
  end;
  SpCounts[MaxK] := SpCounts[MaxK] + (N_SHEATH_PARTICLES - AssignedCount);

  Rng.Seed(ASeed);
  if ASclMm > 0.0 then
    InvScl := 1.0 / ASclMm
  else
    InvScl := 0.0;
  CxEvents := 0;

  for K := 0 to 5 do
  begin
    if SpCounts[K] <= 0 then
      Continue;

    PartnerGas := ACtx.SpeciesPartnerGas[K];
    SigmaRef := ACtx.SpeciesSigmaRefMm2[K];
    if (PartnerGas >= 0) and (SigmaRef > 0.0) and (ASclMm > 0.0) and
       (ACtx.GasDensityMm3[PartnerGas] > 0.0) then
    begin
      SigmaMax := SigmaRef * CX_SIGMA_MAX_MULT;
      MacroMax := ACtx.GasDensityMm3[PartnerGas] * SigmaMax;
    end
    else
    begin
      SigmaMax := 0.0;
      MacroMax := 0.0;
    end;

    for P := 1 to SpCounts[K] do
    begin
      HadCx := False;
      VBirth := 0.0;

      if MacroMax > 0.0 then
      begin
        X := 0.0;
        Steps := 0;
        while Steps < MAX_CX_STEPS do
        begin
          Inc(Steps);
          U := Max(1.0e-15, 1.0 - Rng.NextDouble);
          StepX := -Ln(U) / MacroMax;
          if X + StepX >= ASclMm then
            Break;
          X := X + StepX;
          VX := ADeltaVsV * Power(X * InvScl, 4.0 / 3.0);
          ECur := Max(0.0, VX - VBirth);
          SigmaTrue := EvalCxSigmaMm2(SigmaRef, ECur);
          if Rng.NextDouble * SigmaMax < SigmaTrue then
          begin
            HadCx := True;
            Inc(CxEvents);
            Inc(CxGasEvents[PartnerGas]);
            CxBinIdx := Floor(ECur / CxBinW);
            if CxBinIdx < 0 then CxBinIdx := 0
            else if CxBinIdx >= CX_BINS then CxBinIdx := CX_BINS - 1;
            ACxGasWeights[PartnerGas][CxBinIdx] := ACxGasWeights[PartnerGas][CxBinIdx] + 1.0;
            VBirth := VX;
          end;
        end;
      end;

      EFinal := Max(0.0, ADeltaVsV - VBirth);
      if ARfBimodalWidthEv > 0.0 then
      begin
        Phase := 2.0 * Pi * Rng.NextDouble;
        if not HadCx then
          EFinal := Max(0.0, ADeltaVsV + 0.5 * ARfBimodalWidthEv * Sin(Phase))
        else
          EFinal := Max(0.0, EFinal + 0.5 * ARfBimodalWidthEv * (EFinal / ADeltaVsV) * Sin(Phase));
      end;

      BinIdx := Floor(EFinal / BinW);
      if BinIdx < 0 then
        BinIdx := 0
      else if BinIdx >= IED_BINS then
        BinIdx := IED_BINS - 1;
      AWeights[BinIdx] := AWeights[BinIdx] + 1.0;
      ASpeciesWeights[K][BinIdx] := ASpeciesWeights[K][BinIdx] + 1.0;
    end;

    for J := 0 to IED_BINS - 1 do
      ASpeciesWeights[K][J] := ASpeciesWeights[K][J] / SpCounts[K];
  end;

  for J := 0 to IED_BINS - 1 do
    AWeights[J] := AWeights[J] / N_SHEATH_PARTICLES;
  ACxRatio := CxEvents / N_SHEATH_PARTICLES;
  for G := 0 to 2 do
  begin
    ACxGasRatios[G] := CxGasEvents[G] / N_SHEATH_PARTICLES;
    if CxGasEvents[G] > 0 then
      for J := 0 to CX_BINS - 1 do
        ACxGasWeights[G][J] := ACxGasWeights[G][J] / CxGasEvents[G];
  end;
end;

function EvaluateSingleSurfacePotential(const ACtx: TSheathContext;
  ASurfV, ARfBimodalWidthEv, AForceEMaxEv: Double; ASeed: UInt64): TSheathResult;
var
  Vp, DeltaVs, DeltaVe, EMaxEv, CxRatio, ExpArg, NsM3: Double;
  IsElectronSheath: Boolean;
  RegimeFlags: TSheathDiagnosticFlags;
  SpWeights, CxGasWeights: TArray<TArray<Double>>;
  CxGasRatios: TArray<Double>;
  K, G: Integer;
begin
  Result := Default(TSheathResult);
  Result.CriticalAreaRatioMuC := ACtx.MuC;
  Result.LocalPlasmaDensityM3 := ACtx.NiM3;
  Result.EffectiveIonMassAmu := ACtx.MeffAmu;
  Result.MetalIonMassAmu := ACtx.MetalMassAmu;
  Result.BohmIonFluxMm2S := ACtx.BohmFluxMm2S;
  Result.RfBimodalWidthEv := ARfBimodalWidthEv;
  for K := 0 to 5 do
    Result.IonSpeciesFractions[K] := ACtx.IonFractions[K];

  ResolveRegimeForSurfaceV(ACtx, ASurfV, Vp, DeltaVs, DeltaVe, IsElectronSheath, RegimeFlags);

  Result.EffectiveVpV := Vp;
  Result.EffectiveSurfV := ASurfV;
  Result.Flags := RegimeFlags;
  NsM3 := 0.61 * ACtx.NiM3;

  SetLength(Result.NegIonPhaseWeights, 1);
  SetLength(Result.NegIonPhaseShiftsEv, 1);
  Result.NegIonPhaseWeights[0] := 1.0;

  if IsElectronSheath then
  begin
    Result.SheathDropV := -DeltaVe;
    Result.SheathThicknessMm := ComputeChildLangmuirThicknessMm(DeltaVe, NsM3, ACtx.TeEv);
    ExpArg := Max(-700.0, -DeltaVe / ACtx.TiEv);
    Result.EffectivePosIonFluxMm2S := ACtx.BohmFluxMm2S * Exp(ExpArg);
    Result.ElectronFluxMm2S := ACtx.ElectronSatFluxMm2S;
    Result.ElectronHeatingWCm2 := Result.ElectronFluxMm2S * 1.0e2 * E_CHARGE_C *
      (DeltaVe + 2.0 * ACtx.TeEv);
    Result.NegIonEnergyShiftEv := DeltaVe;
    Result.NegIonPhaseShiftsEv[0] := DeltaVe;
    Result.CxNeutralFluxMm2S := 0.0;

    EMaxEv := Max(AForceEMaxEv, Max(10.0, 10.0 * ACtx.TeEv));
    PopulateThermalIed(ACtx.TiEv, EMaxEv, Result.IonIedBinsEv, Result.IonIedWeights);
    for K := 0 to 5 do
      Result.SpeciesIedWeights[K] := Copy(Result.IonIedWeights);
    SetLength(Result.CxGasBinsEv, CX_BINS);
    for G := 0 to 2 do
      SetLength(Result.CxGasWeights[G], CX_BINS);
  end
  else
  begin
    Result.SheathDropV := DeltaVs;
    Result.SheathThicknessMm := ComputeChildLangmuirThicknessMm(DeltaVs, NsM3, ACtx.TeEv);
    Result.EffectivePosIonFluxMm2S := ACtx.BohmFluxMm2S;
    ExpArg := Max(-700.0, -DeltaVs / ACtx.TeEv);
    Result.ElectronFluxMm2S := ACtx.ElectronSatFluxMm2S * Exp(ExpArg);
    Result.ElectronHeatingWCm2 := Result.ElectronFluxMm2S * 1.0e2 * E_CHARGE_C *
      (2.0 * ACtx.TeEv);
    Result.NegIonEnergyShiftEv := -DeltaVs;
    Result.NegIonPhaseShiftsEv[0] := -DeltaVs;

    EMaxEv := Max(AForceEMaxEv, Max(10.0, (DeltaVs + 0.5 * ARfBimodalWidthEv) * 1.05));
    if DeltaVs > 1.0e-6 then
    begin
      RunIonSheathMc(ACtx, DeltaVs, Result.SheathThicknessMm, ARfBimodalWidthEv,
        EMaxEv, ASeed, Result.IonIedBinsEv, Result.IonIedWeights, SpWeights,
        CxRatio, CxGasRatios, Result.CxGasBinsEv, CxGasWeights);
      for K := 0 to 5 do
        Result.SpeciesIedWeights[K] := SpWeights[K];
      Result.CxNeutralFluxMm2S := Result.EffectivePosIonFluxMm2S * CxRatio;
      for G := 0 to 2 do
      begin
        Result.CxGasFluxMm2S[G] := Result.EffectivePosIonFluxMm2S * CxGasRatios[G];
        Result.CxGasWeights[G] := CxGasWeights[G];
      end;
    end
    else
    begin
      PopulateThermalIed(ACtx.TiEv, EMaxEv, Result.IonIedBinsEv, Result.IonIedWeights);
      for K := 0 to 5 do
        Result.SpeciesIedWeights[K] := Copy(Result.IonIedWeights);
      Result.CxNeutralFluxMm2S := 0.0;
      SetLength(Result.CxGasBinsEv, CX_BINS);
      for G := 0 to 2 do
        SetLength(Result.CxGasWeights[G], CX_BINS);
    end;
  end;
end;

function StepInsulatingSurfaceBackwardEuler(const ACtx: TSheathContext;
  AVsStart, ADtSec, ACSub: Double; ARfRectShiftV: Double = 0.0): Double;
var
  V, Vp, DVs, DVe, Ji, Je, DjiDv, DjeDv, FVal, FDeriv, StepV, ScaleA: Double;
  IsEl: Boolean;
  Fl: TSheathDiagnosticFlags;
  Iter: Integer;
begin
  if (ADtSec <= 0.0) or (ACSub <= 0.0) or (ACtx.BohmFluxMm2S <= 0.0) then
    Exit(AVsStart);
  ScaleA := (ADtSec / ACSub) * E_CHARGE_C * 1.0e6;
  V := AVsStart;
  for Iter := 1 to 30 do
  begin
    ResolveRegimeForSurfaceV(ACtx, V, Vp, DVs, DVe, IsEl, Fl);
    if IsEl then
    begin
      Ji := ACtx.BohmFluxMm2S * Exp(Max(-700.0, -DVe / ACtx.TiEv));
      Je := ACtx.ElectronSatFluxMm2S;
      DjiDv := -Ji / ACtx.TiEv;
      DjeDv := 0.0;
    end
    else
    begin
      Ji := ACtx.BohmFluxMm2S;
      if DVs <= ARfRectShiftV then
      begin
        Je := ACtx.ElectronSatFluxMm2S;
        DjeDv := 0.0;
      end
      else
      begin
        Je := ACtx.ElectronSatFluxMm2S * Exp(Max(-700.0, (ARfRectShiftV - DVs) / ACtx.TeEv));
        DjeDv := Je / ACtx.TeEv;
      end;
      DjiDv := 0.0;
    end;
    FVal := V - AVsStart - ScaleA * (Ji - Je);
    FDeriv := 1.0 - ScaleA * (DjiDv - DjeDv);
    if Abs(FDeriv) < 1.0e-15 then
      Break;
    StepV := EnsureRange(-FVal / FDeriv, -5.0, 5.0);
    V := V + StepV;
    if Abs(StepV) < 1.0e-8 then
      Break;
  end;
  Result := V;
end;

function CombinePhaseSheathResults(const APhases: TArray<TSheathResult>;
  const ATimeWeights: TArray<Double>): TSheathResult;
var
  I, J, K, G: Integer;
  WT, TotalTimeW, WIon, SumWIon, WCxG, SumWCxG: Double;
  SumWSp: array[0..5] of Double;
  CxSum: array[0..2] of Double;
begin
  Result := Default(TSheathResult);
  if Length(APhases) = 0 then
    Exit;

  Result := APhases[0];
  Result.EffectiveVpV := 0.0;
  Result.EffectiveSurfV := 0.0;
  Result.SheathDropV := 0.0;
  Result.SheathThicknessMm := 0.0;
  Result.EffectivePosIonFluxMm2S := 0.0;
  Result.ElectronFluxMm2S := 0.0;
  Result.ElectronHeatingWCm2 := 0.0;
  Result.CxNeutralFluxMm2S := 0.0;
  Result.NegIonEnergyShiftEv := 0.0;
  Result.RfBimodalWidthEv := 0.0;
  Result.Flags := [];
  for G := 0 to 2 do
  begin
    Result.CxGasFluxMm2S[G] := 0.0;
    CxSum[G] := 0.0;
    SetLength(Result.CxGasWeights[G], CX_BINS);
    for J := 0 to CX_BINS - 1 do
      Result.CxGasWeights[G][J] := 0.0;
  end;

  SetLength(Result.IonIedBinsEv, IED_BINS);
  SetLength(Result.IonIedWeights, IED_BINS);
  for J := 0 to IED_BINS - 1 do
  begin
    Result.IonIedBinsEv[J] := APhases[0].IonIedBinsEv[J];
    Result.IonIedWeights[J] := 0.0;
  end;
  for K := 0 to 5 do
  begin
    SumWSp[K] := 0.0;
    SetLength(Result.SpeciesIedWeights[K], IED_BINS);
    for J := 0 to IED_BINS - 1 do
      Result.SpeciesIedWeights[K][J] := 0.0;
  end;

  SetLength(Result.NegIonPhaseWeights, Length(APhases));
  SetLength(Result.NegIonPhaseShiftsEv, Length(APhases));

  TotalTimeW := 0.0;
  SumWIon := 0.0;
  for I := 0 to High(APhases) do
  begin
    WT := Max(0.0, ATimeWeights[I]);
    TotalTimeW := TotalTimeW + WT;
    Result.NegIonPhaseWeights[I] := WT;
    Result.NegIonPhaseShiftsEv[I] := APhases[I].NegIonEnergyShiftEv;
    if WT <= 0.0 then
      Continue;

    Result.EffectiveVpV := Result.EffectiveVpV + WT * APhases[I].EffectiveVpV;
    Result.EffectiveSurfV := Result.EffectiveSurfV + WT * APhases[I].EffectiveSurfV;
    Result.SheathDropV := Result.SheathDropV + WT * APhases[I].SheathDropV;
    Result.SheathThicknessMm := Result.SheathThicknessMm + WT * APhases[I].SheathThicknessMm;
    Result.EffectivePosIonFluxMm2S := Result.EffectivePosIonFluxMm2S + WT * APhases[I].EffectivePosIonFluxMm2S;
    Result.ElectronFluxMm2S := Result.ElectronFluxMm2S + WT * APhases[I].ElectronFluxMm2S;
    Result.ElectronHeatingWCm2 := Result.ElectronHeatingWCm2 + WT * APhases[I].ElectronHeatingWCm2;
    Result.CxNeutralFluxMm2S := Result.CxNeutralFluxMm2S + WT * APhases[I].CxNeutralFluxMm2S;
    Result.NegIonEnergyShiftEv := Result.NegIonEnergyShiftEv + WT * APhases[I].NegIonEnergyShiftEv;
    Result.RfBimodalWidthEv := Result.RfBimodalWidthEv + WT * APhases[I].RfBimodalWidthEv;
    if WT > 1.0e-3 then
      Result.Flags := Result.Flags + APhases[I].Flags;

    WIon := WT * APhases[I].EffectivePosIonFluxMm2S;
    SumWIon := SumWIon + WIon;
    for J := 0 to IED_BINS - 1 do
      Result.IonIedWeights[J] := Result.IonIedWeights[J] + WIon * APhases[I].IonIedWeights[J];
    for K := 0 to 5 do
    begin
      SumWSp[K] := SumWSp[K] + WIon;
      if Length(APhases[I].SpeciesIedWeights[K]) = IED_BINS then
        for J := 0 to IED_BINS - 1 do
          Result.SpeciesIedWeights[K][J] := Result.SpeciesIedWeights[K][J] +
            WIon * APhases[I].SpeciesIedWeights[K][J];
    end;

    for G := 0 to 2 do
    begin
      WCxG := WT * APhases[I].CxGasFluxMm2S[G];
      Result.CxGasFluxMm2S[G] := Result.CxGasFluxMm2S[G] + WCxG;
      CxSum[G] := CxSum[G] + WCxG;
      if Length(APhases[I].CxGasWeights[G]) = CX_BINS then
        for J := 0 to CX_BINS - 1 do
          Result.CxGasWeights[G][J] := Result.CxGasWeights[G][J] +
            WCxG * APhases[I].CxGasWeights[G][J];
    end;
  end;

  if TotalTimeW > 0.0 then
    for I := 0 to High(Result.NegIonPhaseWeights) do
      Result.NegIonPhaseWeights[I] := Result.NegIonPhaseWeights[I] / TotalTimeW;

  if SumWIon > 0.0 then
    for J := 0 to IED_BINS - 1 do
      Result.IonIedWeights[J] := Result.IonIedWeights[J] / SumWIon;
  for K := 0 to 5 do
    if SumWSp[K] > 0.0 then
      for J := 0 to IED_BINS - 1 do
        Result.SpeciesIedWeights[K][J] := Result.SpeciesIedWeights[K][J] / SumWSp[K];
  for G := 0 to 2 do
  begin
    SumWCxG := CxSum[G];
    if SumWCxG > 0.0 then
      for J := 0 to CX_BINS - 1 do
        Result.CxGasWeights[G][J] := Result.CxGasWeights[G][J] / SumWCxG;
  end;
end;

function SolveBipolarSheath(const AInput: TSheathInput;
  AArrivingMetalFluxMm2S: Double; ASeed: UInt64): TSheathResult;
const
  N_ON_STEPS = 64;
  N_OFF_STEPS = 32;
  MAX_PHASE_BINS = 16;
var
  Ctx: TSheathContext;
  Duty, VOnEff, VOffEff, CSub, CSheath, AlphaC, SclOn, SclOff, SclAvg, NsM3: Double;
  VpOn, DeltaVsOn, DeltaVeOn, VpOff, DeltaVsOff, DeltaVeOff, CommonEMax: Double;
  IsElOn, IsElOff: Boolean;
  FlOn, FlOff: TSheathDiagnosticFlags;
  ResOn, ResOff: TSheathResult;
  VrfP, VrfTotal, VrfEff, RfRectShiftV, Vdc, DeltaVs, SclMm, DeltaERf, DeltaERfOn, DeltaERfOff, MaxPhaseE: Double;
  TPerSec, DtOn, DtOff, VsCur, VsStart, DvJump: Double;
  RawVs: array[0..N_ON_STEPS + N_OFF_STEPS - 1] of Double;
  RawW: array[0..N_ON_STEPS + N_OFF_STEPS - 1] of Double;
  BinVMin, BinVMax, BinSpan: Double;
  BinSumV, BinSumW: array[0..MAX_PHASE_BINS - 1] of Double;
  PhaseResults: TArray<TSheathResult>;
  PhaseWeights: TArray<Double>;
  PhaseCount, BIdx, Cyc, Iter, J, RawCnt: Integer;
begin
  Result := Default(TSheathResult);
  Ctx := BuildSheathContext(AInput);
  NsM3 := 0.61 * Ctx.NiM3;
  VrfP := Max(0.0, AInput.RfVpAmplitudeV);

  case AInput.BiasMode of
    bmFloating:
      Result := EvaluateSingleSurfacePotential(Ctx, Ctx.VfV, 0.0, 0.0, ASeed);

    bmDC:
      if AInput.IsInsulating then
      begin
        if (VrfP > 0.0) and (AInput.SubThicknessMm > 0.0) and (AInput.SubEpsilonR > 0.0) then
        begin
          VrfEff := VrfP;
          CSub := EPS0_SI * AInput.SubEpsilonR / (AInput.SubThicknessMm * 1.0e-3);
          for Iter := 1 to 20 do
          begin
            Vdc := Ctx.VfV - Ctx.TeEv * LnBesselI0(VrfEff / Ctx.TeEv);
            DeltaVs := Max(0.5 * Ctx.TeEv, Ctx.Vp0V - Vdc);
            SclMm := ComputeChildLangmuirThicknessMm(DeltaVs, NsM3, Ctx.TeEv);
            if SclMm > 1.0e-9 then
            begin
              CSheath := EPS0_SI / (SclMm * 1.0e-3);
              VrfEff := VrfP * CSub / (CSub + CSheath);
            end;
          end;
          Vdc := Ctx.VfV - Ctx.TeEv * LnBesselI0(VrfEff / Ctx.TeEv);
          DeltaVs := Max(1.0e-3, Ctx.Vp0V - Vdc);
          Vdc := Ctx.Vp0V - DeltaVs;
          SclMm := ComputeChildLangmuirThicknessMm(DeltaVs, NsM3, Ctx.TeEv);
          DeltaERf := ComputeRfBimodalWidthEv(VrfEff, DeltaVs, SclMm, Ctx.MeffAmu, RF_PLASMA_FREQ_HZ);
          Result := EvaluateSingleSurfacePotential(Ctx, Vdc, DeltaERf, 0.0, ASeed);
          Result.RfBimodalWidthEv := DeltaERf;
          Include(Result.Flags, sfInsulatingDcClamped);
        end
        else
        begin
          Result := EvaluateSingleSurfacePotential(Ctx, Ctx.VfV, 0.0, 0.0, ASeed);
          Include(Result.Flags, sfInsulatingDcClamped);
        end;
      end
      else
      begin
        if VrfP > 0.0 then
        begin
          ResolveRegimeForSurfaceV(Ctx, AInput.BiasV, VpOn, DeltaVsOn, DeltaVeOn, IsElOn, FlOn);
          if (not IsElOn) and (DeltaVsOn > 1.0e-6) then
          begin
            SclMm := ComputeChildLangmuirThicknessMm(DeltaVsOn, NsM3, Ctx.TeEv);
            DeltaERf := ComputeRfBimodalWidthEv(VrfP, DeltaVsOn, SclMm, Ctx.MeffAmu, RF_PLASMA_FREQ_HZ);
          end
          else
            DeltaERf := 0.0;
          Result := EvaluateSingleSurfacePotential(Ctx, AInput.BiasV, DeltaERf, 0.0, ASeed);
          Result.RfBimodalWidthEv := DeltaERf;
        end
        else
          Result := EvaluateSingleSurfacePotential(Ctx, AInput.BiasV, 0.0, 0.0, ASeed);
      end;

    bmPulsedDC:
      if AInput.IsInsulating and ((AInput.SubThicknessMm <= 0.0) or (AInput.SubEpsilonR <= 0.0)) then
      begin
        Result := EvaluateSingleSurfacePotential(Ctx, Ctx.VfV, 0.0, 0.0, ASeed);
        Include(Result.Flags, sfInsulatingDcClamped);
      end
      else
      begin
        Duty := EnsureRange(AInput.BiasDuty, 0.0, 1.0);
        if AInput.IsInsulating then
        begin
          CSub := EPS0_SI * AInput.SubEpsilonR / (AInput.SubThicknessMm * 1.0e-3);
          AlphaC := 1.0;
          for Iter := 1 to 10 do
          begin
            VrfEff := VrfP * AlphaC;
            if VrfEff > 0.0 then
              RfRectShiftV := Ctx.TeEv * LnBesselI0(VrfEff / Ctx.TeEv)
            else
              RfRectShiftV := 0.0;
            VOnEff := Ctx.VfV - RfRectShiftV + AlphaC * (AInput.BiasV - AInput.BiasOffV);
            VOffEff := Ctx.VfV - RfRectShiftV;
            ResolveRegimeForSurfaceV(Ctx, VOnEff, VpOn, DeltaVsOn, DeltaVeOn, IsElOn, FlOn);
            ResolveRegimeForSurfaceV(Ctx, VOffEff, VpOff, DeltaVsOff, DeltaVeOff, IsElOff, FlOff);
            if IsElOn then
              SclOn := ComputeChildLangmuirThicknessMm(DeltaVeOn, NsM3, Ctx.TeEv)
            else
              SclOn := ComputeChildLangmuirThicknessMm(Max(0.5 * Ctx.TeEv, DeltaVsOn), NsM3, Ctx.TeEv);
            if IsElOff then
              SclOff := ComputeChildLangmuirThicknessMm(DeltaVeOff, NsM3, Ctx.TeEv)
            else
              SclOff := ComputeChildLangmuirThicknessMm(Max(0.5 * Ctx.TeEv, DeltaVsOff), NsM3, Ctx.TeEv);
            SclAvg := 0.5 * (SclOn + SclOff);
            if SclAvg > 1.0e-9 then
            begin
              CSheath := EPS0_SI / (SclAvg * 1.0e-3);
              AlphaC := CSub / (CSub + CSheath);
            end;
          end;
          VrfEff := VrfP * AlphaC;
          if VrfEff > 0.0 then
            RfRectShiftV := Ctx.TeEv * LnBesselI0(VrfEff / Ctx.TeEv)
          else
            RfRectShiftV := 0.0;

          TPerSec := 1.0 / (Max(0.1, AInput.BiasFreqKHz) * 1.0e3);
          DtOn := (Duty * TPerSec) / N_ON_STEPS;
          DtOff := ((1.0 - Duty) * TPerSec) / N_OFF_STEPS;
          DvJump := AlphaC * (AInput.BiasV - AInput.BiasOffV);

          VsCur := Ctx.VfV - RfRectShiftV;
          for Cyc := 1 to 25 do
          begin
            VsStart := VsCur;
            VsCur := VsCur + DvJump;
            for J := 0 to N_ON_STEPS - 1 do
              VsCur := StepInsulatingSurfaceBackwardEuler(Ctx, VsCur, DtOn, CSub, RfRectShiftV);
            VsCur := VsCur - DvJump;
            for J := 0 to N_OFF_STEPS - 1 do
              VsCur := StepInsulatingSurfaceBackwardEuler(Ctx, VsCur, DtOff, CSub, RfRectShiftV);
            if Abs(VsCur - VsStart) < 1.0e-4 then
              Break;
          end;

          RawCnt := 0;
          BinVMin := 1.0e30;
          BinVMax := -1.0e30;
          VsCur := VsCur + DvJump;
          for J := 0 to N_ON_STEPS - 1 do
          begin
            VsCur := StepInsulatingSurfaceBackwardEuler(Ctx, VsCur, DtOn, CSub, RfRectShiftV);
            RawVs[RawCnt] := VsCur;
            RawW[RawCnt] := Duty / N_ON_STEPS;
            if RawVs[RawCnt] < BinVMin then BinVMin := RawVs[RawCnt];
            if RawVs[RawCnt] > BinVMax then BinVMax := RawVs[RawCnt];
            Inc(RawCnt);
          end;
          VsCur := VsCur - DvJump;
          for J := 0 to N_OFF_STEPS - 1 do
          begin
            VsCur := StepInsulatingSurfaceBackwardEuler(Ctx, VsCur, DtOff, CSub, RfRectShiftV);
            RawVs[RawCnt] := VsCur;
            RawW[RawCnt] := (1.0 - Duty) / N_OFF_STEPS;
            if RawVs[RawCnt] < BinVMin then BinVMin := RawVs[RawCnt];
            if RawVs[RawCnt] > BinVMax then BinVMax := RawVs[RawCnt];
            Inc(RawCnt);
          end;

          for J := 0 to MAX_PHASE_BINS - 1 do
          begin
            BinSumV[J] := 0.0;
            BinSumW[J] := 0.0;
          end;
          BinSpan := Max(1.0e-6, BinVMax - BinVMin);
          for J := 0 to RawCnt - 1 do
          begin
            if RawW[J] <= 0.0 then
              Continue;
            BIdx := EnsureRange(Floor(((RawVs[J] - BinVMin) / BinSpan) * MAX_PHASE_BINS),
              0, MAX_PHASE_BINS - 1);
            BinSumV[BIdx] := BinSumV[BIdx] + RawW[J] * RawVs[J];
            BinSumW[BIdx] := BinSumW[BIdx] + RawW[J];
          end;

          MaxPhaseE := 0.0;
          PhaseCount := 0;
          for J := 0 to MAX_PHASE_BINS - 1 do
            if BinSumW[J] > 0.0 then
            begin
              ResolveRegimeForSurfaceV(Ctx, BinSumV[J] / BinSumW[J], VpOn, DeltaVsOn, DeltaVeOn, IsElOn, FlOn);
              if (not IsElOn) and (DeltaVsOn > 1.0e-6) and (VrfEff > 0.0) then
              begin
                SclMm := ComputeChildLangmuirThicknessMm(DeltaVsOn, NsM3, Ctx.TeEv);
                DeltaERf := ComputeRfBimodalWidthEv(VrfEff, DeltaVsOn, SclMm, Ctx.MeffAmu, RF_PLASMA_FREQ_HZ);
              end
              else
                DeltaERf := 0.0;
              if DeltaVsOn + 0.5 * DeltaERf > MaxPhaseE then
                MaxPhaseE := DeltaVsOn + 0.5 * DeltaERf;
              Inc(PhaseCount);
            end;

          CommonEMax := Max(Max(10.0, 10.0 * Ctx.TeEv), MaxPhaseE * 1.05);
          SetLength(PhaseResults, PhaseCount);
          SetLength(PhaseWeights, PhaseCount);
          PhaseCount := 0;
          for J := 0 to MAX_PHASE_BINS - 1 do
            if BinSumW[J] > 0.0 then
            begin
              ResolveRegimeForSurfaceV(Ctx, BinSumV[J] / BinSumW[J], VpOn, DeltaVsOn, DeltaVeOn, IsElOn, FlOn);
              if (not IsElOn) and (DeltaVsOn > 1.0e-6) and (VrfEff > 0.0) then
              begin
                SclMm := ComputeChildLangmuirThicknessMm(DeltaVsOn, NsM3, Ctx.TeEv);
                DeltaERf := ComputeRfBimodalWidthEv(VrfEff, DeltaVsOn, SclMm, Ctx.MeffAmu, RF_PLASMA_FREQ_HZ);
              end
              else
                DeltaERf := 0.0;
              PhaseWeights[PhaseCount] := BinSumW[J];
              PhaseResults[PhaseCount] := EvaluateSingleSurfacePotential(Ctx,
                BinSumV[J] / BinSumW[J], DeltaERf, CommonEMax,
                DeriveStreamSeed(ASeed, UInt64(PhaseCount + 1)));
              Inc(PhaseCount);
            end;
          Result := CombinePhaseSheathResults(PhaseResults, PhaseWeights);
        end
        else
        begin
          VOnEff := AInput.BiasV;
          VOffEff := AInput.BiasOffV;
          ResolveRegimeForSurfaceV(Ctx, VOnEff, VpOn, DeltaVsOn, DeltaVeOn, IsElOn, FlOn);
          ResolveRegimeForSurfaceV(Ctx, VOffEff, VpOff, DeltaVsOff, DeltaVeOff, IsElOff, FlOff);
          if (VrfP > 0.0) and (not IsElOn) and (DeltaVsOn > 1.0e-6) then
          begin
            SclMm := ComputeChildLangmuirThicknessMm(DeltaVsOn, NsM3, Ctx.TeEv);
            DeltaERfOn := ComputeRfBimodalWidthEv(VrfP, DeltaVsOn, SclMm, Ctx.MeffAmu, RF_PLASMA_FREQ_HZ);
          end
          else
            DeltaERfOn := 0.0;
          if (VrfP > 0.0) and (not IsElOff) and (DeltaVsOff > 1.0e-6) then
          begin
            SclMm := ComputeChildLangmuirThicknessMm(DeltaVsOff, NsM3, Ctx.TeEv);
            DeltaERfOff := ComputeRfBimodalWidthEv(VrfP, DeltaVsOff, SclMm, Ctx.MeffAmu, RF_PLASMA_FREQ_HZ);
          end
          else
            DeltaERfOff := 0.0;
          CommonEMax := Max(Max(10.0, 10.0 * Ctx.TeEv),
            Max(DeltaVsOn + 0.5 * DeltaERfOn, DeltaVsOff + 0.5 * DeltaERfOff) * 1.05);

          ResOn := EvaluateSingleSurfacePotential(Ctx, VOnEff, DeltaERfOn, CommonEMax, ASeed);
          ResOff := EvaluateSingleSurfacePotential(Ctx, VOffEff, DeltaERfOff, CommonEMax,
            DeriveStreamSeed(ASeed, 1));
          SetLength(PhaseResults, 2);
          SetLength(PhaseWeights, 2);
          PhaseResults[0] := ResOn;
          PhaseResults[1] := ResOff;
          PhaseWeights[0] := Duty;
          PhaseWeights[1] := 1.0 - Duty;
          Result := CombinePhaseSheathResults(PhaseResults, PhaseWeights);
        end;
      end;

    bmRF:
      if AInput.IsInsulating and ((AInput.SubThicknessMm <= 0.0) or (AInput.SubEpsilonR <= 0.0)) then
      begin
        Result := EvaluateSingleSurfacePotential(Ctx, Ctx.VfV, 0.0, 0.0, ASeed);
        Include(Result.Flags, sfInsulatingDcClamped);
      end
      else
      begin
        VrfTotal := Hypot(Abs(AInput.BiasV), VrfP);
        VrfEff := VrfTotal;
        if AInput.IsInsulating then
        begin
          CSub := EPS0_SI * AInput.SubEpsilonR / (AInput.SubThicknessMm * 1.0e-3);
          for Iter := 1 to 20 do
          begin
            Vdc := Ctx.VfV - Ctx.TeEv * LnBesselI0(VrfEff / Ctx.TeEv);
            DeltaVs := Max(0.5 * Ctx.TeEv, Ctx.Vp0V - Vdc);
            SclMm := ComputeChildLangmuirThicknessMm(DeltaVs, NsM3, Ctx.TeEv);
            if SclMm > 1.0e-9 then
            begin
              CSheath := EPS0_SI / (SclMm * 1.0e-3);
              VrfEff := VrfTotal * CSub / (CSub + CSheath);
            end;
          end;
        end;

        Vdc := Ctx.VfV - Ctx.TeEv * LnBesselI0(VrfEff / Ctx.TeEv);
        DeltaVs := Max(1.0e-3, Ctx.Vp0V - Vdc);
        Vdc := Ctx.Vp0V - DeltaVs;
        SclMm := ComputeChildLangmuirThicknessMm(DeltaVs, NsM3, Ctx.TeEv);
        DeltaERf := ComputeRfBimodalWidthEv(VrfEff, DeltaVs, SclMm, Ctx.MeffAmu,
          Max(1.0, AInput.BiasFreqKHz) * 1.0e3);

        Result := EvaluateSingleSurfacePotential(Ctx, Vdc, DeltaERf, 0.0, ASeed);
        Result.RfBimodalWidthEv := DeltaERf;
      end;
  else
    raise EArgumentOutOfRangeException.Create('Unsupported bias mode');
  end;

  if AArrivingMetalFluxMm2S > 0.0 then
    Result.IonToNeutralRatio := Result.EffectivePosIonFluxMm2S / AArrivingMetalFluxMm2S
  else
    Result.IonToNeutralRatio := 0.0;
end;

function FindBinIndex(const AEdges: TArray<Double>; AValue: Double): Integer;
var
  NumBins, Lo, Hi, Mid: Integer;
begin
  NumBins := Length(AEdges) - 1;
  if NumBins <= 0 then
    Exit(-1);
  if AValue <= AEdges[0] then
    Exit(0);
  if AValue >= AEdges[NumBins] then
    Exit(NumBins - 1);
  Lo := 0;
  Hi := NumBins - 1;
  while Lo < Hi do
  begin
    Mid := (Lo + Hi + 1) shr 1;
    if AEdges[Mid] <= AValue then
      Lo := Mid
    else
      Hi := Mid - 1;
  end;
  Result := Lo;
end;

function RecoverMetalIonMassAmu(const ASheath: TSheathResult): Double;
const
  KNOWN_MASSES: array[0..5] of Double = (
    MASS_AR_AMU, 0.0, MASS_O2_AMU, MASS_O_AMU, MASS_N2_AMU, MASS_N_AMU
  );
var
  K: Integer;
  SumOther, InvSqrtM: Double;
begin
  if ASheath.MetalIonMassAmu > 0.0 then
    Exit(ASheath.MetalIonMassAmu);
  if (ASheath.EffectiveIonMassAmu <= 0.0) or (ASheath.IonSpeciesFractions[1] <= 1.0e-12) then
    Exit(Max(1.0, ASheath.EffectiveIonMassAmu));
  SumOther := 0.0;
  for K := 0 to 5 do
    if (K <> 1) and (ASheath.IonSpeciesFractions[K] > 0.0) then
      SumOther := SumOther + ASheath.IonSpeciesFractions[K] / Sqrt(KNOWN_MASSES[K]);
  InvSqrtM := (1.0 / Sqrt(ASheath.EffectiveIonMassAmu)) - SumOther;
  if InvSqrtM > 1.0e-9 then
    Result := Sqr(ASheath.IonSpeciesFractions[1] / InvSqrtM)
  else
    Result := ASheath.EffectiveIonMassAmu;
end;

function FindOrAppendProbeSpecies(var AProbe: TProbeEad3D; const AName: string;
  AKind: TSpeciesKind; AMassAmu: Double; AChargeSign: ShortInt;
  ATotalBins: Integer): Integer;
var
  I, N: Integer;
begin
  for I := 0 to High(AProbe.Species) do
    if SameText(AProbe.Species[I].SpeciesName, AName) and
       (AProbe.Species[I].Kind = AKind) and
       (AProbe.Species[I].ChargeSign = AChargeSign) then
      Exit(I);

  N := Length(AProbe.Species);
  SetLength(AProbe.Species, N + 1);
  AProbe.Species[N] := Default(TProbeSpeciesEad);
  AProbe.Species[N].SpeciesName := AName;
  AProbe.Species[N].Kind := AKind;
  AProbe.Species[N].MassAmu := AMassAmu;
  AProbe.Species[N].ChargeSign := AChargeSign;
  if ATotalBins > 0 then
    SetLength(AProbe.Species[N].Counts3D, ATotalBins);
  Result := N;
end;

procedure AccumulateNormalSpectrum(var ASpec: TProbeSpeciesEad;
  const AProbe: TProbeEad3D; AHasGrid: Boolean; ATotalBins: Integer;
  const ABinsEv, AWeights: TArray<Double>; AAddedFluxMm2S: Double);
var
  J, IE, IP, BinIdx, NumTheta, NumPhi: Integer;
  OldFlux, NewFlux, AddedMeanE, AddedSumW, AddedSumE, BinFlux, PhiFlux, NormalTheta: Double;
begin
  if AAddedFluxMm2S <= 0.0 then
    Exit;

  AddedSumW := 0.0;
  AddedSumE := 0.0;
  for J := 0 to High(ABinsEv) do
    if (J <= High(AWeights)) and (AWeights[J] > 0.0) then
    begin
      AddedSumW := AddedSumW + AWeights[J];
      AddedSumE := AddedSumE + AWeights[J] * ABinsEv[J];
    end;

  if AddedSumW > 0.0 then
    AddedMeanE := AddedSumE / AddedSumW
  else
    AddedMeanE := 0.0;

  if AHasGrid and (Length(AProbe.PolarEdgesRad) >= 2) then
    NormalTheta := 0.5 * (AProbe.PolarEdgesRad[0] + AProbe.PolarEdgesRad[1])
  else
    NormalTheta := 0.0;

  OldFlux := ASpec.FluxMm2S;
  NewFlux := OldFlux + AAddedFluxMm2S;
  if NewFlux > 0.0 then
  begin
    ASpec.MeanEnergyEv := (OldFlux * ASpec.MeanEnergyEv + AAddedFluxMm2S * AddedMeanE) / NewFlux;
    ASpec.MeanPolarRad := (OldFlux * ASpec.MeanPolarRad + AAddedFluxMm2S * NormalTheta) / NewFlux;
  end;
  ASpec.FluxMm2S := NewFlux;

  if AHasGrid and (AddedSumW > 0.0) then
  begin
    if Length(ASpec.Counts3D) <> ATotalBins then
      SetLength(ASpec.Counts3D, ATotalBins);
    NumTheta := AProbe.NumPolarBins;
    NumPhi := AProbe.NumAzimuthBins;
    for J := 0 to High(ABinsEv) do
    begin
      if (J > High(AWeights)) or (AWeights[J] <= 0.0) then
        Continue;
      BinFlux := AAddedFluxMm2S * (AWeights[J] / AddedSumW);
      IE := FindBinIndex(AProbe.EnergyEdgesEv, ABinsEv[J]);
      if IE < 0 then
        Continue;
      PhiFlux := BinFlux / NumPhi;
      for IP := 0 to NumPhi - 1 do
      begin
        BinIdx := (IE * NumTheta) * NumPhi + IP;
        ASpec.Counts3D[BinIdx] := ASpec.Counts3D[BinIdx] + PhiFlux;
      end;
    end;
  end;
end;

procedure ApplySheathToProbeEad(const ASheath: TSheathResult;
  var AProbe: TProbeEad3D);
var
  HasGrid, HasPerGasCx: Boolean;
  NumE, NumTheta, NumPhi, TotalBins: Integer;
  S, IE, IT, IP, NewIE, NewIT, OldIdx, NewIdx, K, G, PIdx, SpIdx: Integer;
  NewCounts: TArray<Double>;
  OldCountSum, W, ECenter, TCenter, ENorm, EPar, ENormNew, ENew, TNew: Double;
  NewFlux, SumE, SumT, SpeciesFlux, CxMaxE, CxSumW, PhaseW, PhaseShift: Double;
  IonMasses: array[0..5] of Double;
  PhaseWArr, PhaseShiftArr, SpIed, CxBins, CxWeights: TArray<Double>;
begin
  NumE := AProbe.NumEnergyBins;
  NumTheta := AProbe.NumPolarBins;
  NumPhi := AProbe.NumAzimuthBins;
  HasGrid := (NumE > 0) and (NumTheta > 0) and (NumPhi > 0) and
    (Length(AProbe.EnergyEdgesEv) = NumE + 1) and
    (Length(AProbe.PolarEdgesRad) = NumTheta + 1) and
    (Length(AProbe.AzimuthEdgesRad) = NumPhi + 1);
  if HasGrid then
    TotalBins := NumE * NumTheta * NumPhi
  else
    TotalBins := 0;

  if (Length(ASheath.NegIonPhaseWeights) > 0) and
     (Length(ASheath.NegIonPhaseWeights) = Length(ASheath.NegIonPhaseShiftsEv)) then
  begin
    PhaseWArr := ASheath.NegIonPhaseWeights;
    PhaseShiftArr := ASheath.NegIonPhaseShiftsEv;
  end
  else
  begin
    SetLength(PhaseWArr, 1);
    SetLength(PhaseShiftArr, 1);
    PhaseWArr[0] := 1.0;
    PhaseShiftArr[0] := ASheath.NegIonEnergyShiftEv;
  end;

  for S := 0 to High(AProbe.Species) do
  begin
    if AProbe.Species[S].ChargeSign >= 0 then
      Continue;

    OldCountSum := 0.0;
    if HasGrid and (Length(AProbe.Species[S].Counts3D) = TotalBins) then
      for OldIdx := 0 to TotalBins - 1 do
        OldCountSum := OldCountSum + AProbe.Species[S].Counts3D[OldIdx];

    if HasGrid and (OldCountSum > 0.0) then
    begin
      NewCounts := nil;
      SetLength(NewCounts, TotalBins);
      NewFlux := 0.0;
      SumE := 0.0;
      SumT := 0.0;

      for PIdx := 0 to High(PhaseWArr) do
      begin
        PhaseW := PhaseWArr[PIdx];
        if PhaseW <= 0.0 then
          Continue;
        PhaseShift := PhaseShiftArr[PIdx];

        for IE := 0 to NumE - 1 do
        begin
          ECenter := 0.5 * (AProbe.EnergyEdgesEv[IE] + AProbe.EnergyEdgesEv[IE + 1]);
          for IT := 0 to NumTheta - 1 do
          begin
            TCenter := 0.5 * (AProbe.PolarEdgesRad[IT] + AProbe.PolarEdgesRad[IT + 1]);
            ENorm := ECenter * Sqr(Cos(TCenter));
            EPar := ECenter * Sqr(Sin(TCenter));
            ENormNew := ENorm + PhaseShift;
            if ENormNew <= 0.0 then
              Continue;

            ENew := ENormNew + EPar;
            TNew := ArcCos(EnsureRange(Sqrt(ENormNew / ENew), 0.0, 1.0));
            NewIE := FindBinIndex(AProbe.EnergyEdgesEv, ENew);
            NewIT := FindBinIndex(AProbe.PolarEdgesRad, TNew);
            if (NewIE < 0) or (NewIT < 0) then
              Continue;

            for IP := 0 to NumPhi - 1 do
            begin
              OldIdx := (IE * NumTheta + IT) * NumPhi + IP;
              W := AProbe.Species[S].Counts3D[OldIdx] * PhaseW;
              if W <= 0.0 then
                Continue;
              NewIdx := (NewIE * NumTheta + NewIT) * NumPhi + IP;
              NewCounts[NewIdx] := NewCounts[NewIdx] + W;
              NewFlux := NewFlux + W;
              SumE := SumE + W * ENew;
              SumT := SumT + W * TNew;
            end;
          end;
        end;
      end;

      AProbe.Species[S].Counts3D := NewCounts;
      AProbe.Species[S].FluxMm2S := NewFlux;
      if NewFlux > 0.0 then
      begin
        AProbe.Species[S].MeanEnergyEv := SumE / NewFlux;
        AProbe.Species[S].MeanPolarRad := SumT / NewFlux;
      end
      else
      begin
        AProbe.Species[S].MeanEnergyEv := 0.0;
        AProbe.Species[S].MeanPolarRad := 0.0;
      end;
    end
    else if AProbe.Species[S].FluxMm2S > 0.0 then
    begin
      ENorm := AProbe.Species[S].MeanEnergyEv * Sqr(Cos(AProbe.Species[S].MeanPolarRad));
      EPar := AProbe.Species[S].MeanEnergyEv * Sqr(Sin(AProbe.Species[S].MeanPolarRad));
      NewFlux := 0.0;
      SumE := 0.0;
      SumT := 0.0;
      for PIdx := 0 to High(PhaseWArr) do
      begin
        PhaseW := PhaseWArr[PIdx];
        if PhaseW <= 0.0 then
          Continue;
        ENormNew := ENorm + PhaseShiftArr[PIdx];
        if ENormNew <= 0.0 then
          Continue;
        ENew := ENormNew + EPar;
        TNew := ArcCos(EnsureRange(Sqrt(ENormNew / ENew), 0.0, 1.0));
        W := AProbe.Species[S].FluxMm2S * PhaseW;
        NewFlux := NewFlux + W;
        SumE := SumE + W * ENew;
        SumT := SumT + W * TNew;
      end;
      AProbe.Species[S].FluxMm2S := NewFlux;
      if NewFlux > 0.0 then
      begin
        AProbe.Species[S].MeanEnergyEv := SumE / NewFlux;
        AProbe.Species[S].MeanPolarRad := SumT / NewFlux;
      end
      else
      begin
        AProbe.Species[S].MeanEnergyEv := 0.0;
        AProbe.Species[S].MeanPolarRad := 0.0;
      end;
    end;
  end;

  IonMasses[0] := MASS_AR_AMU;
  IonMasses[1] := RecoverMetalIonMassAmu(ASheath);
  IonMasses[2] := MASS_O2_AMU;
  IonMasses[3] := MASS_O_AMU;
  IonMasses[4] := MASS_N2_AMU;
  IonMasses[5] := MASS_N_AMU;

  if ASheath.EffectivePosIonFluxMm2S > 0.0 then
  begin
    for K := 0 to 5 do
    begin
      SpeciesFlux := ASheath.EffectivePosIonFluxMm2S * ASheath.IonSpeciesFractions[K];
      if SpeciesFlux <= 0.0 then
        Continue;
      if Length(ASheath.SpeciesIedWeights[K]) = Length(ASheath.IonIedBinsEv) then
        SpIed := ASheath.SpeciesIedWeights[K]
      else
        SpIed := ASheath.IonIedWeights;
      SpIdx := FindOrAppendProbeSpecies(AProbe, ION_SPECIES_NAMES[K],
        skPositiveIon, IonMasses[K], 1, TotalBins);
      AccumulateNormalSpectrum(AProbe.Species[SpIdx], AProbe, HasGrid, TotalBins,
        ASheath.IonIedBinsEv, SpIed, SpeciesFlux);
    end;
  end;

  HasPerGasCx := False;
  for G := 0 to 2 do
    if (ASheath.CxGasFluxMm2S[G] > 0.0) and (Length(ASheath.CxGasBinsEv) > 0) and
       (Length(ASheath.CxGasWeights[G]) = Length(ASheath.CxGasBinsEv)) then
      HasPerGasCx := True;

  if HasPerGasCx then
  begin
    for G := 0 to 2 do
    begin
      if ASheath.CxGasFluxMm2S[G] <= 0.0 then
        Continue;
      SpIdx := FindOrAppendProbeSpecies(AProbe, CX_GAS_NAMES[G], skCxNeutral,
        CX_GAS_MASSES[G], 0, TotalBins);
      AccumulateNormalSpectrum(AProbe.Species[SpIdx], AProbe, HasGrid, TotalBins,
        ASheath.CxGasBinsEv, ASheath.CxGasWeights[G], ASheath.CxGasFluxMm2S[G]);
    end;
  end
  else if ASheath.CxNeutralFluxMm2S > 0.0 then
  begin
    CxMaxE := ASheath.SheathDropV;
    if ((CxMaxE <= 1.0) or (sfElectronSheathActive in ASheath.Flags)) and
       (Length(ASheath.IonIedBinsEv) > 0) then
    begin
      for K := High(ASheath.IonIedBinsEv) downto 0 do
        if (K <= High(ASheath.IonIedWeights)) and (ASheath.IonIedWeights[K] > 0.0) then
        begin
          CxMaxE := Max(CxMaxE, ASheath.IonIedBinsEv[K]);
          Break;
        end;
      if CxMaxE <= 1.0 then
        CxMaxE := Max(CxMaxE, ASheath.IonIedBinsEv[High(ASheath.IonIedBinsEv)]);
    end;
    CxMaxE := Max(1.0, CxMaxE);
    SetLength(CxBins, CX_BINS);
    SetLength(CxWeights, CX_BINS);
    CxSumW := 0.0;
    for K := 0 to High(CxBins) do
    begin
      CxBins[K] := ((K + 0.5) / Length(CxBins)) * CxMaxE;
      CxWeights[K] := Power(Max(CxBins[K] / CxMaxE, 1.0e-6), -0.25);
      CxSumW := CxSumW + CxWeights[K];
    end;
    for K := 0 to High(CxWeights) do
      CxWeights[K] := CxWeights[K] / CxSumW;

    SpIdx := FindOrAppendProbeSpecies(AProbe, 'Ar', skCxNeutral,
      MASS_AR_AMU, 0, TotalBins);
    AccumulateNormalSpectrum(AProbe.Species[SpIdx], AProbe, HasGrid, TotalBins,
      CxBins, CxWeights, ASheath.CxNeutralFluxMm2S);
  end;
end;

end.
