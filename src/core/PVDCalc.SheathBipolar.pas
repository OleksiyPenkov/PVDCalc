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
  end;

  TSheathResult = record
    EffectiveVpV: Double;
    EffectiveSurfV: Double;
    SheathDropV: Double;
    SheathThicknessMm: Double;
    CriticalAreaRatioMuC: Double;
    LocalPlasmaDensityM3: Double;
    EffectiveIonMassAmu: Double;
    BohmIonFluxMm2S: Double;
    EffectivePosIonFluxMm2S: Double;
    ElectronFluxMm2S: Double;
    ElectronHeatingWCm2: Double;
    IonToNeutralRatio: Double;
    IonIedBinsEv: TArray<Double>;
    IonIedWeights: TArray<Double>;
    RfBimodalWidthEv: Double;
    CxNeutralFluxMm2S: Double;
    NegIonEnergyShiftEv: Double;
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
  MAX_CX_STEPS = 256;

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

type
  TSheathContext = record
    NiM3: Double;
    TeEv: Double;
    Vp0V: Double;
    VfV: Double;
    MeffAmu: Double;
    MuC: Double;
    BohmFluxMm2S: Double;
    ElectronSatFluxMm2S: Double;
    AreaRatioRhoA: Double;
    IonFractions: array[0..5] of Double;
    GasDensityMm3: array[0..2] of Double;
    SpeciesPartnerGas: array[0..5] of Integer;
    SpeciesSigmaRefMm2: array[0..5] of Double;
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
  Masses[2] := MASS_O2_AMU;
  Masses[3] := MASS_O_AMU;
  Masses[4] := MASS_N2_AMU;
  Masses[5] := MASS_N_AMU;

  InvSqrtSum := 0.0;
  for K := 0 to 5 do
    if Result.IonFractions[K] > 0.0 then
      InvSqrtSum := InvSqrtSum + Result.IonFractions[K] / Sqrt(Masses[K]);
  if InvSqrtSum > 0.0 then
    Result.MeffAmu := 1.0 / Sqr(InvSqrtSum)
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
  MassRatio: Double;
begin
  AFlags := [];
  AIsElectronSheath := False;
  ADeltaVsV := 0.0;
  ADeltaVeV := 0.0;

  if ASurfV < ACtx.Vp0V then
  begin
    AVpV := ACtx.Vp0V;
    ADeltaVsV := AVpV - ASurfV;
  end
  else if ACtx.AreaRatioRhoA < ACtx.MuC then
  begin
    AVpV := ACtx.Vp0V + ACtx.TeEv * Ln(1.0 / Max(1.0e-12, 1.0 - (ACtx.AreaRatioRhoA / ACtx.MuC)));
    if ASurfV > AVpV then
    begin
      AIsElectronSheath := True;
      ADeltaVeV := ASurfV - AVpV;
      Include(AFlags, sfElectronSheathActive);
    end
    else
      ADeltaVsV := Max(0.0, AVpV - ASurfV);
  end
  else
  begin
    MassRatio := (ACtx.MeffAmu * AMU_KG) / (2.0 * Pi * Sqr(0.61) * ME_KG);
    AVpV := ASurfV + 0.5 * ACtx.TeEv * Ln(Max(1.0, MassRatio));
    ADeltaVsV := AVpV - ASurfV;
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
  out ABinsEv, AWeights: TArray<Double>; out ACxRatio: Double);
var
  Rng: TXoshiro256;
  SpCounts: array[0..5] of Integer;
  K, MaxK, AssignedCount, P, Steps, PartnerGas, BinIdx, CxEvents: Integer;
  BinW, InvScl, SigmaRef, SigmaMax, MacroMax, X, VBirth, StepX, U, VX, ECur: Double;
  SigmaTrue, EFinal, Phase: Double;
  HadCx: Boolean;
begin
  SetLength(ABinsEv, IED_BINS);
  SetLength(AWeights, IED_BINS);
  BinW := Max(1.0, AEMaxEv) / IED_BINS;
  for K := 0 to IED_BINS - 1 do
  begin
    ABinsEv[K] := (K + 0.5) * BinW;
    AWeights[K] := 0.0;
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
    end;
  end;

  for K := 0 to IED_BINS - 1 do
    AWeights[K] := AWeights[K] / N_SHEATH_PARTICLES;
  ACxRatio := CxEvents / N_SHEATH_PARTICLES;
end;

function EvaluateSingleSurfacePotential(const ACtx: TSheathContext;
  ASurfV, ARfBimodalWidthEv, AForceEMaxEv: Double; ASeed: UInt64): TSheathResult;
var
  Vp, DeltaVs, DeltaVe, EMaxEv, CxRatio, ExpArg: Double;
  IsElectronSheath: Boolean;
  RegimeFlags: TSheathDiagnosticFlags;
  K: Integer;
begin
  Result := Default(TSheathResult);
  Result.CriticalAreaRatioMuC := ACtx.MuC;
  Result.LocalPlasmaDensityM3 := ACtx.NiM3;
  Result.EffectiveIonMassAmu := ACtx.MeffAmu;
  Result.BohmIonFluxMm2S := ACtx.BohmFluxMm2S;
  Result.RfBimodalWidthEv := ARfBimodalWidthEv;
  for K := 0 to 5 do
    Result.IonSpeciesFractions[K] := ACtx.IonFractions[K];

  ResolveRegimeForSurfaceV(ACtx, ASurfV, Vp, DeltaVs, DeltaVe, IsElectronSheath, RegimeFlags);

  Result.EffectiveVpV := Vp;
  Result.EffectiveSurfV := ASurfV;
  Result.Flags := RegimeFlags;

  if IsElectronSheath then
  begin
    Result.SheathDropV := -DeltaVe;
    Result.SheathThicknessMm := ComputeChildLangmuirThicknessMm(DeltaVe, ACtx.NiM3, ACtx.TeEv);
    ExpArg := Max(-700.0, -DeltaVe / ACtx.TeEv);
    Result.EffectivePosIonFluxMm2S := ACtx.BohmFluxMm2S * Exp(ExpArg);
    Result.ElectronFluxMm2S := ACtx.ElectronSatFluxMm2S;
    Result.ElectronHeatingWCm2 := Result.ElectronFluxMm2S * 1.0e2 * E_CHARGE_C *
      (DeltaVe + 2.0 * ACtx.TeEv);
    Result.NegIonEnergyShiftEv := DeltaVe;
    Result.CxNeutralFluxMm2S := 0.0;

    EMaxEv := Max(AForceEMaxEv, Max(10.0, 10.0 * ACtx.TeEv));
    PopulateThermalIed(ACtx.TeEv, EMaxEv, Result.IonIedBinsEv, Result.IonIedWeights);
  end
  else
  begin
    Result.SheathDropV := DeltaVs;
    Result.SheathThicknessMm := ComputeChildLangmuirThicknessMm(DeltaVs, ACtx.NiM3, ACtx.TeEv);
    Result.EffectivePosIonFluxMm2S := ACtx.BohmFluxMm2S;
    ExpArg := Max(-700.0, -DeltaVs / ACtx.TeEv);
    Result.ElectronFluxMm2S := ACtx.ElectronSatFluxMm2S * Exp(ExpArg);
    Result.ElectronHeatingWCm2 := Result.ElectronFluxMm2S * 1.0e2 * E_CHARGE_C *
      (2.0 * ACtx.TeEv);
    Result.NegIonEnergyShiftEv := -DeltaVs;

    EMaxEv := Max(AForceEMaxEv, Max(10.0, (DeltaVs + 0.5 * ARfBimodalWidthEv) * 1.05));
    if DeltaVs > 1.0e-6 then
    begin
      RunIonSheathMc(ACtx, DeltaVs, Result.SheathThicknessMm, ARfBimodalWidthEv,
        EMaxEv, ASeed, Result.IonIedBinsEv, Result.IonIedWeights, CxRatio);
      Result.CxNeutralFluxMm2S := Result.EffectivePosIonFluxMm2S * CxRatio;
    end
    else
    begin
      PopulateThermalIed(ACtx.TeEv, EMaxEv, Result.IonIedBinsEv, Result.IonIedWeights);
      Result.CxNeutralFluxMm2S := 0.0;
    end;
  end;
end;

function SolveBipolarSheath(const AInput: TSheathInput;
  AArrivingMetalFluxMm2S: Double; ASeed: UInt64): TSheathResult;
var
  Ctx: TSheathContext;
  Duty, VOnEff, VOffEff, CSub, CSheath, AlphaC, SclOn, SclOff, SclAvg: Double;
  VpOn, DeltaVsOn, DeltaVeOn, VpOff, DeltaVsOff, DeltaVeOff, CommonEMax: Double;
  IsElOn, IsElOff: Boolean;
  FlOn, FlOff: TSheathDiagnosticFlags;
  ResOn, ResOff: TSheathResult;
  WOn, WOff, WSum: Double;
  VrfEff, Vdc, DeltaVs, SclMm, Omega, IonVelMs, TauI, DeltaERf: Double;
  Iter, J: Integer;
begin
  Result := Default(TSheathResult);
  Ctx := BuildSheathContext(AInput);

  case AInput.BiasMode of
    bmFloating:
      Result := EvaluateSingleSurfacePotential(Ctx, Ctx.VfV, 0.0, 0.0, ASeed);

    bmDC:
      if AInput.IsInsulating then
      begin
        Result := EvaluateSingleSurfacePotential(Ctx, Ctx.VfV, 0.0, 0.0, ASeed);
        Include(Result.Flags, sfInsulatingDcClamped);
      end
      else
        Result := EvaluateSingleSurfacePotential(Ctx, AInput.BiasV, 0.0, 0.0, ASeed);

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
          for Iter := 1 to 15 do
          begin
            VOnEff := Ctx.VfV + AlphaC * (1.0 - Duty) * (AInput.BiasV - AInput.BiasOffV);
            VOffEff := Ctx.VfV - AlphaC * Duty * (AInput.BiasV - AInput.BiasOffV);
            ResolveRegimeForSurfaceV(Ctx, VOnEff, VpOn, DeltaVsOn, DeltaVeOn, IsElOn, FlOn);
            ResolveRegimeForSurfaceV(Ctx, VOffEff, VpOff, DeltaVsOff, DeltaVeOff, IsElOff, FlOff);
            if IsElOn then
              SclOn := ComputeChildLangmuirThicknessMm(DeltaVeOn, Ctx.NiM3, Ctx.TeEv)
            else
              SclOn := ComputeChildLangmuirThicknessMm(Max(0.5 * Ctx.TeEv, DeltaVsOn), Ctx.NiM3, Ctx.TeEv);
            if IsElOff then
              SclOff := ComputeChildLangmuirThicknessMm(DeltaVeOff, Ctx.NiM3, Ctx.TeEv)
            else
              SclOff := ComputeChildLangmuirThicknessMm(Max(0.5 * Ctx.TeEv, DeltaVsOff), Ctx.NiM3, Ctx.TeEv);
            SclAvg := Duty * SclOn + (1.0 - Duty) * SclOff;
            if SclAvg > 1.0e-9 then
            begin
              CSheath := EPS0_SI / (SclAvg * 1.0e-3);
              AlphaC := CSub / (CSub + CSheath);
            end;
          end;
        end
        else
        begin
          VOnEff := AInput.BiasV;
          VOffEff := AInput.BiasOffV;
        end;

        ResolveRegimeForSurfaceV(Ctx, VOnEff, VpOn, DeltaVsOn, DeltaVeOn, IsElOn, FlOn);
        ResolveRegimeForSurfaceV(Ctx, VOffEff, VpOff, DeltaVsOff, DeltaVeOff, IsElOff, FlOff);
        CommonEMax := Max(Max(10.0, 10.0 * Ctx.TeEv), Max(DeltaVsOn, DeltaVsOff) * 1.05);

        ResOn := EvaluateSingleSurfacePotential(Ctx, VOnEff, 0.0, CommonEMax, ASeed);
        ResOff := EvaluateSingleSurfacePotential(Ctx, VOffEff, 0.0, CommonEMax,
          ASeed xor UInt64($9E3779B97F4A7C15));

        Result := ResOn;
        Result.EffectiveVpV := Duty * ResOn.EffectiveVpV + (1.0 - Duty) * ResOff.EffectiveVpV;
        Result.EffectiveSurfV := Duty * ResOn.EffectiveSurfV + (1.0 - Duty) * ResOff.EffectiveSurfV;
        Result.SheathDropV := Duty * ResOn.SheathDropV + (1.0 - Duty) * ResOff.SheathDropV;
        Result.SheathThicknessMm := Duty * ResOn.SheathThicknessMm + (1.0 - Duty) * ResOff.SheathThicknessMm;
        Result.EffectivePosIonFluxMm2S := Duty * ResOn.EffectivePosIonFluxMm2S +
          (1.0 - Duty) * ResOff.EffectivePosIonFluxMm2S;
        Result.ElectronFluxMm2S := Duty * ResOn.ElectronFluxMm2S + (1.0 - Duty) * ResOff.ElectronFluxMm2S;
        Result.ElectronHeatingWCm2 := Duty * ResOn.ElectronHeatingWCm2 +
          (1.0 - Duty) * ResOff.ElectronHeatingWCm2;
        Result.CxNeutralFluxMm2S := Duty * ResOn.CxNeutralFluxMm2S + (1.0 - Duty) * ResOff.CxNeutralFluxMm2S;
        Result.NegIonEnergyShiftEv := Duty * ResOn.NegIonEnergyShiftEv +
          (1.0 - Duty) * ResOff.NegIonEnergyShiftEv;
        Result.Flags := [];
        if Duty > 0.0 then
          Result.Flags := Result.Flags + ResOn.Flags;
        if Duty < 1.0 then
          Result.Flags := Result.Flags + ResOff.Flags;
        Result.RfBimodalWidthEv := 0.0;

        SetLength(Result.IonIedBinsEv, IED_BINS);
        SetLength(Result.IonIedWeights, IED_BINS);
        WOn := Duty * ResOn.EffectivePosIonFluxMm2S;
        WOff := (1.0 - Duty) * ResOff.EffectivePosIonFluxMm2S;
        WSum := WOn + WOff;
        for J := 0 to IED_BINS - 1 do
        begin
          Result.IonIedBinsEv[J] := ResOn.IonIedBinsEv[J];
          if WSum > 0.0 then
            Result.IonIedWeights[J] := (WOn * ResOn.IonIedWeights[J] +
              WOff * ResOff.IonIedWeights[J]) / WSum
          else
            Result.IonIedWeights[J] := 0.0;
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
        VrfEff := Abs(AInput.BiasV);
        if AInput.IsInsulating then
        begin
          CSub := EPS0_SI * AInput.SubEpsilonR / (AInput.SubThicknessMm * 1.0e-3);
          for Iter := 1 to 20 do
          begin
            Vdc := Ctx.VfV - 0.7 * VrfEff;
            DeltaVs := Max(0.5 * Ctx.TeEv, Ctx.Vp0V - Vdc);
            SclMm := ComputeChildLangmuirThicknessMm(DeltaVs, Ctx.NiM3, Ctx.TeEv);
            if SclMm > 1.0e-9 then
            begin
              CSheath := EPS0_SI / (SclMm * 1.0e-3);
              VrfEff := Abs(AInput.BiasV) * CSub / (CSub + CSheath);
            end;
          end;
        end;

        Vdc := Ctx.VfV - 0.7 * VrfEff;
        DeltaVs := Max(1.0e-3, Ctx.Vp0V - Vdc);
        Vdc := Ctx.Vp0V - DeltaVs;
        SclMm := ComputeChildLangmuirThicknessMm(DeltaVs, Ctx.NiM3, Ctx.TeEv);

        Omega := 2.0 * Pi * Max(1.0, AInput.BiasFreqKHz) * 1.0e3;
        IonVelMs := Sqrt((2.0 * E_CHARGE_C * DeltaVs) / (Ctx.MeffAmu * AMU_KG));
        if (IonVelMs > 0.0) and (SclMm > 0.0) then
        begin
          TauI := (3.0 * SclMm * 1.0e-3) / IonVelMs;
          DeltaERf := Min(2.0 * VrfEff, (4.0 * VrfEff) / (Omega * TauI));
        end
        else
          DeltaERf := 2.0 * VrfEff;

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
  HasGrid: Boolean;
  NumE, NumTheta, NumPhi, TotalBins: Integer;
  S, IE, IT, IP, NewIE, NewIT, OldIdx, NewIdx, K, SpIdx: Integer;
  NewCounts: TArray<Double>;
  OldCountSum, W, ECenter, TCenter, ENorm, EPar, ENormNew, ENew, TNew: Double;
  NewFlux, SumE, SumT, SpeciesFlux, CxMaxE, CxSumW: Double;
  IonMasses: array[0..5] of Double;
  CxBins, CxWeights: TArray<Double>;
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

      for IE := 0 to NumE - 1 do
      begin
        ECenter := 0.5 * (AProbe.EnergyEdgesEv[IE] + AProbe.EnergyEdgesEv[IE + 1]);
        for IT := 0 to NumTheta - 1 do
        begin
          TCenter := 0.5 * (AProbe.PolarEdgesRad[IT] + AProbe.PolarEdgesRad[IT + 1]);
          ENorm := ECenter * Sqr(Cos(TCenter));
          EPar := ECenter * Sqr(Sin(TCenter));
          ENormNew := ENorm + ASheath.NegIonEnergyShiftEv;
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
            W := AProbe.Species[S].Counts3D[OldIdx];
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
      ENormNew := ENorm + ASheath.NegIonEnergyShiftEv;
      if ENormNew <= 0.0 then
      begin
        AProbe.Species[S].FluxMm2S := 0.0;
        AProbe.Species[S].MeanEnergyEv := 0.0;
        AProbe.Species[S].MeanPolarRad := 0.0;
      end
      else
      begin
        ENew := ENormNew + EPar;
        AProbe.Species[S].MeanEnergyEv := ENew;
        AProbe.Species[S].MeanPolarRad := ArcCos(EnsureRange(Sqrt(ENormNew / ENew), 0.0, 1.0));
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
      SpIdx := FindOrAppendProbeSpecies(AProbe, ION_SPECIES_NAMES[K],
        skPositiveIon, IonMasses[K], 1, TotalBins);
      AccumulateNormalSpectrum(AProbe.Species[SpIdx], AProbe, HasGrid, TotalBins,
        ASheath.IonIedBinsEv, ASheath.IonIedWeights, SpeciesFlux);
    end;
  end;

  if ASheath.CxNeutralFluxMm2S > 0.0 then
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
    SetLength(CxBins, 64);
    SetLength(CxWeights, 64);
    CxSumW := 0.0;
    for K := 0 to High(CxBins) do
    begin
      CxBins[K] := ((K + 0.5) / Length(CxBins)) * CxMaxE;
      CxWeights[K] := Power(Max(CxBins[K] / CxMaxE, 1.0e-6), -0.25);
      CxSumW := CxSumW + CxWeights[K];
    end;
    for K := 0 to High(CxWeights) do
      CxWeights[K] := CxWeights[K] / CxSumW;

    SpIdx := FindOrAppendProbeSpecies(AProbe, 'SheathCX', skCxNeutral,
      Max(1.0, ASheath.EffectiveIonMassAmu), 0, TotalBins);
    AccumulateNormalSpectrum(AProbe.Species[SpIdx], AProbe, HasGrid, TotalBins,
      CxBins, CxWeights, ASheath.CxNeutralFluxMm2S);
  end;
end;

end.
