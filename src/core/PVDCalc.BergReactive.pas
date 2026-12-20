unit PVDCalc.BergReactive;

interface

uses
  System.SysUtils, System.Math, System.SyncObjs,
  PVDCalc.Types, PVDCalc.Materials;

type
  TBergInput = record
    Target: TMaterialEntry;
    TargetAreaMm2: Double;
    WallAreaMm2: Double;
    PumpSpeedLps: Double;
    IonCurrentA: Double;
    GasTempK: Double;
    FlowO2Sccm: Double;
    FlowN2Sccm: Double;
    OxideOverNitrideDisplacementRate: Double;
    AlphaTargetO2: Double;
    AlphaWallO2: Double;
    AlphaTargetN2: Double;
    AlphaWallN2: Double;
    YieldVoltageExp: Double;
  end;

  TBergState = record
    ThetaTargetO: Double;
    ThetaTargetN: Double;
    ThetaWallO: Double;
    ThetaWallN: Double;
    PartialPressureO2Pa: Double;
    PartialPressureN2Pa: Double;
    DischargeVoltageV: Double;
    EffectiveGammaSEE: Double;
    EffectiveMetalYield: Double;
    EffectiveOxideYield: Double;
    EffectiveNitrideYield: Double;
    ResidualNorm: Double;
  end;

  TBergSweepPoint = record
    FlowSccm: Double;
    State: TBergState;
  end;

function SolveBergSteadyState(const AInput: TBergInput;
  const AInitThetaO, AInitThetaN: Double): TBergState;

procedure RunBergHysteresisSweep(const AInput: TBergInput;
  AGasIsN2: Boolean; AMaxFlowSccm: Double; ASteps: Integer;
  out AUpSweep, ADownSweep: TArray<TBergSweepPoint>;
  ATerminated: PInteger = nil);

function IntegrateBergTransient(const AInput: TBergInput;
  const AInitial: TBergState; ADurationSec, ADtSec: Double): TArray<TBergState>;

procedure SolveBergCosputterSteadyState(const AInputs: TArray<TBergInput>;
  out AStates: TArray<TBergState>;
  AInitThetaO: Double = 0.0; AInitThetaN: Double = 0.0);

implementation

const
  MOLECULES_PER_S_PER_SCCM = 4.477962e17;
  MASS_O2_AMU = 31.998;
  MASS_N2_AMU = 28.014;
  SURFACE_SITE_DENSITY_M2 = 1.5e19;

type
  TBergParams = record
    Target: TMaterialEntry;
    TargetAreaM2: Double;
    WallAreaM2: Double;
    PumpSpeedM3s: Double;
    IonCurrentA: Double;
    GasTempK: Double;
    FlowO2MolS: Double;
    FlowN2MolS: Double;
    DispRate: Double;
    AlphaTargetO2: Double;
    AlphaWallO2: Double;
    AlphaTargetN2: Double;
    AlphaWallN2: Double;
    NuO: Double;
    NuN: Double;
    IonFluxM2s: Double;
    FluxFactorO2: Double;
    FluxFactorN2: Double;
    ChamberVolM3: Double;
    YieldVoltageExp: Double;
  end;

  TBergEval = record
    ThetaTargetO: Double;
    ThetaTargetN: Double;
    ThetaWallO: Double;
    ThetaWallN: Double;
    QCalcO2: Double;
    QCalcN2: Double;
    ResidualNorm: Double;
  end;

  TStateVec6 = array[0..5] of Double;

procedure ProjectToSimplex(var AO, AN: Double); inline;
var
  Sum: Double;
begin
  if IsNan(AO) or IsInfinite(AO) or (AO < 0.0) then
    AO := 0.0;
  if IsNan(AN) or IsInfinite(AN) or (AN < 0.0) then
    AN := 0.0;
  Sum := AO + AN;
  if Sum > 1.0 then
  begin
    AO := AO / Sum;
    AN := AN / Sum;
  end;
end;

function PrepareParams(const AInput: TBergInput): TBergParams;
var
  Alpha: Double;
begin
  Result := Default(TBergParams);
  if AInput.TargetAreaMm2 <= 0.0 then
    raise EArgumentOutOfRangeException.Create('TargetAreaMm2 must be positive');
  if AInput.WallAreaMm2 <= 0.0 then
    raise EArgumentOutOfRangeException.Create('WallAreaMm2 must be positive');

  Result.Target := AInput.Target;
  Result.TargetAreaM2 := AInput.TargetAreaMm2 * 1.0e-6;
  Result.WallAreaM2 := AInput.WallAreaMm2 * 1.0e-6;
  Result.PumpSpeedM3s := Max(0.0, AInput.PumpSpeedLps) * 1.0e-3;
  Result.IonCurrentA := Max(0.0, AInput.IonCurrentA);
  if AInput.GasTempK > 0.0 then
    Result.GasTempK := AInput.GasTempK
  else
    Result.GasTempK := 300.0;
  Result.FlowO2MolS := Max(0.0, AInput.FlowO2Sccm) * MOLECULES_PER_S_PER_SCCM;
  Result.FlowN2MolS := Max(0.0, AInput.FlowN2Sccm) * MOLECULES_PER_S_PER_SCCM;
  Result.DispRate := Max(0.0, AInput.OxideOverNitrideDisplacementRate);

  if (AInput.Target.Oxide.MetalStoichX > 0.0) and (AInput.Target.Oxide.ReactiveStoichY > 0.0) then
    Result.NuO := 2.0 * AInput.Target.Oxide.MetalStoichX / AInput.Target.Oxide.ReactiveStoichY
  else
    Result.NuO := 0.0;

  if (AInput.Target.Nitride.MetalStoichX > 0.0) and (AInput.Target.Nitride.ReactiveStoichY > 0.0) then
    Result.NuN := 2.0 * AInput.Target.Nitride.MetalStoichX / AInput.Target.Nitride.ReactiveStoichY
  else
    Result.NuN := 0.0;

  Alpha := AInput.AlphaTargetO2;
  if Alpha < 0.0 then
    Alpha := AInput.Target.Oxide.AlphaTarget;
  Result.AlphaTargetO2 := Max(0.0, Alpha);

  Alpha := AInput.AlphaWallO2;
  if Alpha < 0.0 then
    Alpha := AInput.Target.Oxide.AlphaWall;
  Result.AlphaWallO2 := Max(0.0, Alpha);

  Alpha := AInput.AlphaTargetN2;
  if Alpha < 0.0 then
    Alpha := AInput.Target.Nitride.AlphaTarget;
  Result.AlphaTargetN2 := Max(0.0, Alpha);

  Alpha := AInput.AlphaWallN2;
  if Alpha < 0.0 then
    Alpha := AInput.Target.Nitride.AlphaWall;
  Result.AlphaWallN2 := Max(0.0, Alpha);

  if Result.NuO <= 0.0 then
  begin
    Result.AlphaTargetO2 := 0.0;
    Result.AlphaWallO2 := 0.0;
    Result.DispRate := 0.0;
  end;
  if Result.NuN <= 0.0 then
  begin
    Result.AlphaTargetN2 := 0.0;
    Result.AlphaWallN2 := 0.0;
  end;

  Result.IonFluxM2s := Result.IonCurrentA / (E_CHARGE_C * Result.TargetAreaM2);
  Result.FluxFactorO2 := 1.0 / Sqrt(2.0 * Pi * (MASS_O2_AMU * AMU_KG) * KB_SI * Result.GasTempK);
  Result.FluxFactorN2 := 1.0 / Sqrt(2.0 * Pi * (MASS_N2_AMU * AMU_KG) * KB_SI * Result.GasTempK);
  Result.ChamberVolM3 := Power(Result.WallAreaM2, 1.5) / (6.0 * Sqrt(Pi));
  Result.YieldVoltageExp := AInput.YieldVoltageExp;
end;

function ComputeEffectiveGammaSEE(const AP: TBergParams;
  AThetaO, AThetaN: Double): Double; inline;
var
  ThetaM: Double;
begin
  ProjectToSimplex(AThetaO, AThetaN);
  ThetaM := Max(0.0, 1.0 - AThetaO - AThetaN);
  Result := Max(0.0,
    ThetaM * AP.Target.GammaSEE +
    AThetaO * AP.Target.Oxide.GammaSEE +
    AThetaN * AP.Target.Nitride.GammaSEE);
end;

function ComputeEffectiveIonFluxM2s(const AP: TBergParams;
  AThetaO, AThetaN: Double): Double; inline;
begin
  Result := AP.IonFluxM2s / (1.0 + ComputeEffectiveGammaSEE(AP, AThetaO, AThetaN));
end;

function ComputeVoltageYieldScale(const AP: TBergParams;
  AThetaO, AThetaN: Double): Double; inline;
var
  ThetaM, Vd: Double;
begin
  if Abs(AP.YieldVoltageExp) <= 1.0e-12 then
    Exit(1.0);
  ProjectToSimplex(AThetaO, AThetaN);
  ThetaM := Max(0.0, 1.0 - AThetaO - AThetaN);
  Vd := ThetaM * AP.Target.MetallicVoltageV +
        AThetaO * AP.Target.Oxide.DischargeVoltageV +
        AThetaN * AP.Target.Nitride.DischargeVoltageV;
  Result := Power(Max(50.0, Vd) / 500.0, AP.YieldVoltageExp);
end;

function ComputeMetallicYield(const AP: TBergParams;
  AThetaO, AThetaN: Double): Double; inline;
begin
  Result := Max(0.0, AP.Target.MetallicYieldAt500eV) * ComputeVoltageYieldScale(AP, AThetaO, AThetaN);
end;

function ComputeOxideYield(const AP: TBergParams;
  AThetaO, AThetaN: Double): Double; inline;
begin
  Result := Max(0.0, AP.Target.Oxide.SputterYieldAt500eV) * ComputeVoltageYieldScale(AP, AThetaO, AThetaN);
end;

function ComputeNitrideYield(const AP: TBergParams;
  AThetaO, AThetaN: Double): Double; inline;
begin
  Result := Max(0.0, AP.Target.Nitride.SputterYieldAt500eV) * ComputeVoltageYieldScale(AP, AThetaO, AThetaN);
end;

procedure SolveTargetCoverageAtRates(AO, AN, Disp, SO, SN: Double;
  out AThetaO, AThetaN: Double); inline;
var
  Denom: Double;
begin
  if (AO <= 0.0) and (Disp <= 0.0) then
  begin
    AThetaO := 0.0;
    if AN + SN > 0.0 then
      AThetaN := AN / (AN + SN)
    else
      AThetaN := 0.0;
  end
  else if AN <= 0.0 then
  begin
    AThetaN := 0.0;
    if AO + SO > 0.0 then
      AThetaO := AO / (AO + SO)
    else
      AThetaO := 0.0;
  end
  else
  begin
    Denom := AO * (Disp + SN) + SO * (AN + Disp + SN) + AN * Disp;
    if Denom > 0.0 then
    begin
      AThetaO := (AO * (Disp + SN) + AN * Disp) / Denom;
      AThetaN := (SO * AN) / Denom;
    end
    else
    begin
      if Disp > 0.0 then
      begin
        AThetaO := 1.0;
        AThetaN := 0.0;
      end
      else if AO + AN > 0.0 then
      begin
        AThetaO := AO / (AO + AN);
        AThetaN := AN / (AO + AN);
      end
      else
      begin
        AThetaO := 0.0;
        AThetaN := 0.0;
      end;
    end;
  end;
  ProjectToSimplex(AThetaO, AThetaN);
end;

procedure SolveTargetCoverage(const AP: TBergParams; FO2, FN2: Double;
  out AThetaO, AThetaN: Double);
var
  AO, AN, Disp, IonFlux, SO, SN: Double;
  NextO, NextN, Diff, PrevDiff, Relax: Double;
  Iter: Integer;
begin
  AO := AP.NuO * AP.AlphaTargetO2 * FO2;
  AN := AP.NuN * AP.AlphaTargetN2 * FN2;
  Disp := AP.DispRate * AP.AlphaTargetO2 * FO2;

  AThetaO := 0.0;
  AThetaN := 0.0;
  PrevDiff := 1.0e30;
  Relax := 1.0;

  for Iter := 0 to 49 do
  begin
    IonFlux := ComputeEffectiveIonFluxM2s(AP, AThetaO, AThetaN);
    SO := IonFlux * ComputeOxideYield(AP, AThetaO, AThetaN);
    SN := IonFlux * ComputeNitrideYield(AP, AThetaO, AThetaN);
    SolveTargetCoverageAtRates(AO, AN, Disp, SO, SN, NextO, NextN);

    Diff := Abs(NextO - AThetaO) + Abs(NextN - AThetaN);
    if Diff > PrevDiff * 0.9 then
      Relax := Max(0.25, Relax * 0.5);
    AThetaO := AThetaO + Relax * (NextO - AThetaO);
    AThetaN := AThetaN + Relax * (NextN - AThetaN);
    ProjectToSimplex(AThetaO, AThetaN);
    if Diff <= 1.0e-14 then
      Break;
    PrevDiff := Diff;
  end;
end;

procedure SolveWallCoverage(BO, BN, Fmw, FcOw, FcNw: Double;
  out AThetaWallO, AThetaWallN: Double);
var
  Ftotw, Denom, OneMinusSigma: Double;
begin
  Ftotw := Fmw + FcOw + FcNw;
  Denom := BO + BN + Ftotw;
  if Denom <= 0.0 then
  begin
    AThetaWallO := 0.0;
    AThetaWallN := 0.0;
  end
  else if Ftotw <= 0.0 then
  begin
    AThetaWallO := BO / (BO + BN);
    AThetaWallN := BN / (BO + BN);
  end
  else
  begin
    OneMinusSigma := Fmw / Denom;
    AThetaWallO := (BO * OneMinusSigma + FcOw) / Ftotw;
    AThetaWallN := (BN * OneMinusSigma + FcNw) / Ftotw;
  end;

  ProjectToSimplex(AThetaWallO, AThetaWallN);
end;

function ComputeStateResidual(const AP: TBergParams;
  ThetaTargetO, ThetaTargetN, ThetaWallO, ThetaWallN, PO2, PN2: Double;
  out AQCalcO2, AQCalcN2: Double): Double;
var
  FO2, FN2, ThetaTargetM, ThetaWallM, AreaRatio: Double;
  AO, AN, Disp, SO, SN: Double;
  Fmw, FcOw, FcNw, Ftotw, BO, BN: Double;
  QPumpO, QTargetO, QWallO, QPumpN, QTargetN, QWallN: Double;
  RTargO, RTargN, RWallO, RWallN, RFlowO, RFlowN, Scale: Double;
begin
  FO2 := AP.FluxFactorO2 * Max(0.0, PO2);
  FN2 := AP.FluxFactorN2 * Max(0.0, PN2);
  ThetaTargetM := Max(0.0, 1.0 - ThetaTargetO - ThetaTargetN);
  ThetaWallM := Max(0.0, 1.0 - ThetaWallO - ThetaWallN);

  AO := AP.NuO * AP.AlphaTargetO2 * FO2;
  AN := AP.NuN * AP.AlphaTargetN2 * FN2;
  Disp := AP.DispRate * AP.AlphaTargetO2 * FO2;
  Scale := ComputeEffectiveIonFluxM2s(AP, ThetaTargetO, ThetaTargetN);
  SO := Scale * ComputeOxideYield(AP, ThetaTargetO, ThetaTargetN);
  SN := Scale * ComputeNitrideYield(AP, ThetaTargetO, ThetaTargetN);

  AreaRatio := AP.TargetAreaM2 / AP.WallAreaM2;
  Fmw := Scale * ComputeMetallicYield(AP, ThetaTargetO, ThetaTargetN) * ThetaTargetM * AreaRatio;
  FcOw := SO * ThetaTargetO * AreaRatio;
  FcNw := SN * ThetaTargetN * AreaRatio;
  Ftotw := Fmw + FcOw + FcNw;
  BO := AP.NuO * AP.AlphaWallO2 * FO2;
  BN := AP.NuN * AP.AlphaWallN2 * FN2;

  Scale := Max(AO * ThetaTargetM + Disp * ThetaTargetN + SO * ThetaTargetO, 1.0);
  RTargO := Abs(AO * ThetaTargetM + Disp * ThetaTargetN - SO * ThetaTargetO) / Scale;

  Scale := Max(AN * ThetaTargetM + Disp * ThetaTargetN + SN * ThetaTargetN, 1.0);
  RTargN := Abs(AN * ThetaTargetM - Disp * ThetaTargetN - SN * ThetaTargetN) / Scale;

  Scale := Max(BO * ThetaWallM + FcOw + Ftotw * ThetaWallO, 1.0);
  RWallO := Abs(BO * ThetaWallM + FcOw - Ftotw * ThetaWallO) / Scale;

  Scale := Max(BN * ThetaWallM + FcNw + Ftotw * ThetaWallN, 1.0);
  RWallN := Abs(BN * ThetaWallM + FcNw - Ftotw * ThetaWallN) / Scale;

  QPumpO := AP.PumpSpeedM3s * Max(0.0, PO2) / (KB_SI * AP.GasTempK);
  QTargetO := AP.AlphaTargetO2 * FO2 * ThetaTargetM * AP.TargetAreaM2;
  if (AP.NuO > 0.0) and (Disp > 0.0) then
    QTargetO := QTargetO + (Disp * ThetaTargetN * AP.TargetAreaM2) / AP.NuO;
  QWallO := AP.AlphaWallO2 * FO2 * ThetaWallM * AP.WallAreaM2;
  AQCalcO2 := QPumpO + QTargetO + QWallO;

  QPumpN := AP.PumpSpeedM3s * Max(0.0, PN2) / (KB_SI * AP.GasTempK);
  QTargetN := AP.AlphaTargetN2 * FN2 * ThetaTargetM * AP.TargetAreaM2;
  if (AP.NuN > 0.0) and (Disp > 0.0) then
    QTargetN := QTargetN - (Disp * ThetaTargetN * AP.TargetAreaM2) / AP.NuN;
  QWallN := AP.AlphaWallN2 * FN2 * ThetaWallM * AP.WallAreaM2;
  AQCalcN2 := QPumpN + QTargetN + QWallN;

  RFlowO := Abs(AQCalcO2 - AP.FlowO2MolS) / Max(AP.FlowO2MolS, MOLECULES_PER_S_PER_SCCM);
  RFlowN := Abs(AQCalcN2 - AP.FlowN2MolS) / Max(AP.FlowN2MolS, MOLECULES_PER_S_PER_SCCM);

  Result := Sqrt(
    RTargO * RTargO + RTargN * RTargN +
    RWallO * RWallO + RWallN * RWallN +
    RFlowO * RFlowO + RFlowN * RFlowN
  );
end;

function EvaluateAtPressures(const AP: TBergParams; PO2, PN2: Double): TBergEval;
var
  FO2, FN2, ThetaTargetM, AreaRatio: Double;
  Fmw, FcOw, FcNw, BO, BN: Double;
begin
  Result := Default(TBergEval);
  FO2 := AP.FluxFactorO2 * Max(0.0, PO2);
  FN2 := AP.FluxFactorN2 * Max(0.0, PN2);

  SolveTargetCoverage(AP, FO2, FN2, Result.ThetaTargetO, Result.ThetaTargetN);
  ThetaTargetM := Max(0.0, 1.0 - Result.ThetaTargetO - Result.ThetaTargetN);
  AreaRatio := AP.TargetAreaM2 / AP.WallAreaM2;
  Fmw := ComputeEffectiveIonFluxM2s(AP, Result.ThetaTargetO, Result.ThetaTargetN);
  FcOw := Fmw * ComputeOxideYield(AP, Result.ThetaTargetO, Result.ThetaTargetN) * Result.ThetaTargetO * AreaRatio;
  FcNw := Fmw * ComputeNitrideYield(AP, Result.ThetaTargetO, Result.ThetaTargetN) * Result.ThetaTargetN * AreaRatio;
  Fmw := Fmw * ComputeMetallicYield(AP, Result.ThetaTargetO, Result.ThetaTargetN) * ThetaTargetM * AreaRatio;
  BO := AP.NuO * AP.AlphaWallO2 * FO2;
  BN := AP.NuN * AP.AlphaWallN2 * FN2;

  SolveWallCoverage(BO, BN, Fmw, FcOw, FcNw, Result.ThetaWallO, Result.ThetaWallN);
  Result.ResidualNorm := ComputeStateResidual(AP,
    Result.ThetaTargetO, Result.ThetaTargetN,
    Result.ThetaWallO, Result.ThetaWallN,
    PO2, PN2, Result.QCalcO2, Result.QCalcN2);
end;

function BuildStateFromValues(const AP: TBergParams;
  ThetaTargetO, ThetaTargetN, ThetaWallO, ThetaWallN, PO2, PN2, AResidual: Double): TBergState;
var
  ThetaMetal: Double;
begin
  ProjectToSimplex(ThetaTargetO, ThetaTargetN);
  ProjectToSimplex(ThetaWallO, ThetaWallN);
  ThetaMetal := Max(0.0, 1.0 - ThetaTargetO - ThetaTargetN);

  Result.ThetaTargetO := ThetaTargetO;
  Result.ThetaTargetN := ThetaTargetN;
  Result.ThetaWallO := ThetaWallO;
  Result.ThetaWallN := ThetaWallN;
  Result.PartialPressureO2Pa := Max(0.0, PO2);
  Result.PartialPressureN2Pa := Max(0.0, PN2);
  Result.DischargeVoltageV :=
    ThetaMetal * AP.Target.MetallicVoltageV +
    ThetaTargetO * AP.Target.Oxide.DischargeVoltageV +
    ThetaTargetN * AP.Target.Nitride.DischargeVoltageV;
  Result.EffectiveGammaSEE :=
    ThetaMetal * AP.Target.GammaSEE +
    ThetaTargetO * AP.Target.Oxide.GammaSEE +
    ThetaTargetN * AP.Target.Nitride.GammaSEE;
  Result.EffectiveMetalYield := ThetaMetal * ComputeMetallicYield(AP, ThetaTargetO, ThetaTargetN);
  Result.EffectiveOxideYield := ThetaTargetO * ComputeOxideYield(AP, ThetaTargetO, ThetaTargetN);
  Result.EffectiveNitrideYield := ThetaTargetN * ComputeNitrideYield(AP, ThetaTargetO, ThetaTargetN);
  Result.ResidualNorm := AResidual;
end;

function RefineRoot1D(const AP: TBergParams; AIsN2: Boolean;
  ALo, AHi, ATargetFlow: Double): Double;
var
  Lo, Hi, Mid, FLo, FMid: Double;
  Ev: TBergEval;
  Iter: Integer;
begin
  Lo := ALo;
  Hi := AHi;
  if AIsN2 then
    Ev := EvaluateAtPressures(AP, 0.0, Lo)
  else
    Ev := EvaluateAtPressures(AP, Lo, 0.0);
  if AIsN2 then
    FLo := Ev.QCalcN2 - ATargetFlow
  else
    FLo := Ev.QCalcO2 - ATargetFlow;

  for Iter := 0 to 99 do
  begin
    Mid := 0.5 * (Lo + Hi);
    if AIsN2 then
      Ev := EvaluateAtPressures(AP, 0.0, Mid)
    else
      Ev := EvaluateAtPressures(AP, Mid, 0.0);
    if AIsN2 then
      FMid := Ev.QCalcN2 - ATargetFlow
    else
      FMid := Ev.QCalcO2 - ATargetFlow;

    if (Abs(FMid) <= 1.0e-14 * Max(ATargetFlow, 1.0)) or
       (Abs(Hi - Lo) <= 1.0e-14 * Max(Mid, 1.0e-18)) then
      Exit(Mid);

    if (FLo <= 0.0) = (FMid <= 0.0) then
    begin
      Lo := Mid;
      FLo := FMid;
    end
    else
      Hi := Mid;
  end;
  Result := 0.5 * (Lo + Hi);
end;

function SolveSingleGas(const AP: TBergParams; AIsN2: Boolean;
  AInitTheta: Double): TBergState;
const
  GRID_COUNT = 800;
var
  TargetFlow, PHalf, PMin, PMax, LogMin, LogMax, PPrev, PCurr, FPrev, FCurr: Double;
  Nu, AlphaT, FluxF, YieldC: Double;
  Ev, EvPlus, EvMinus: TBergEval;
  Roots: TArray<Double>;
  RootCount, I: Integer;
  PRoot, BestP, BestDist, Dist, Theta, Slope, Dp: Double;
  HasStable, IsStable: Boolean;
begin
  if AIsN2 then
  begin
    TargetFlow := AP.FlowN2MolS;
    Nu := AP.NuN;
    AlphaT := AP.AlphaTargetN2;
    FluxF := AP.FluxFactorN2;
    YieldC := AP.Target.Nitride.SputterYieldAt500eV;
  end
  else
  begin
    TargetFlow := AP.FlowO2MolS;
    Nu := AP.NuO;
    AlphaT := AP.AlphaTargetO2;
    FluxF := AP.FluxFactorO2;
    YieldC := AP.Target.Oxide.SputterYieldAt500eV;
  end;

  if TargetFlow <= 0.0 then
  begin
    Ev := EvaluateAtPressures(AP, 0.0, 0.0);
    Exit(BuildStateFromValues(AP, Ev.ThetaTargetO, Ev.ThetaTargetN,
      Ev.ThetaWallO, Ev.ThetaWallN, 0.0, 0.0, Ev.ResidualNorm));
  end;

  if (Nu * AlphaT * FluxF > 0.0) and (AP.IonFluxM2s * YieldC > 0.0) then
    PHalf := (AP.IonFluxM2s * YieldC) / (Nu * AlphaT * FluxF)
  else
    PHalf := 1.0e-2;

  if AP.PumpSpeedM3s > 0.0 then
    PMax := Max(TargetFlow * KB_SI * AP.GasTempK / AP.PumpSpeedM3s, PHalf) * 4.0
  else
    PMax := Max(PHalf * 1.0e4, 100.0);

  PMin := Min(PHalf * 1.0e-5, PMax * 1.0e-7);
  if PMin <= 0.0 then
    PMin := 1.0e-10;

  while True do
  begin
    if AIsN2 then
      Ev := EvaluateAtPressures(AP, 0.0, PMax)
    else
      Ev := EvaluateAtPressures(AP, PMax, 0.0);
    if ((AIsN2 and (Ev.QCalcN2 >= TargetFlow)) or ((not AIsN2) and (Ev.QCalcO2 >= TargetFlow))) or
       (PMax > 1.0e8) then
      Break;
    PMax := PMax * 4.0;
  end;

  SetLength(Roots, 8);
  RootCount := 0;

  PPrev := 0.0;
  FPrev := -TargetFlow;
  LogMin := Ln(PMin);
  LogMax := Ln(PMax);

  for I := 0 to GRID_COUNT do
  begin
    PCurr := Exp(LogMin + (LogMax - LogMin) * (I / GRID_COUNT));
    if AIsN2 then
      Ev := EvaluateAtPressures(AP, 0.0, PCurr)
    else
      Ev := EvaluateAtPressures(AP, PCurr, 0.0);
    if AIsN2 then
      FCurr := Ev.QCalcN2 - TargetFlow
    else
      FCurr := Ev.QCalcO2 - TargetFlow;

    if (FPrev = 0.0) or ((FPrev < 0.0) and (FCurr >= 0.0)) or ((FPrev > 0.0) and (FCurr <= 0.0)) then
    begin
      PRoot := RefineRoot1D(AP, AIsN2, PPrev, PCurr, TargetFlow);
      if (RootCount = 0) or (Abs(PRoot - Roots[RootCount - 1]) > 1.0e-9 * Max(PRoot, 1.0e-12)) then
      begin
        if RootCount >= Length(Roots) then
          SetLength(Roots, Length(Roots) * 2);
        Roots[RootCount] := PRoot;
        Inc(RootCount);
      end;
    end
    else if (I > 0) and (Abs(FPrev) < 0.15 * TargetFlow) and (Abs(FCurr) < 0.15 * TargetFlow) then
    begin
      PRoot := Sqrt(PPrev * PCurr);
      if AIsN2 then
        EvPlus := EvaluateAtPressures(AP, 0.0, PRoot)
      else
        EvPlus := EvaluateAtPressures(AP, PRoot, 0.0);
      if AIsN2 then
        Slope := EvPlus.QCalcN2 - TargetFlow
      else
        Slope := EvPlus.QCalcO2 - TargetFlow;
      if ((FPrev < 0.0) and (Slope >= 0.0)) or ((FPrev > 0.0) and (Slope <= 0.0)) then
      begin
        BestP := RefineRoot1D(AP, AIsN2, PPrev, PRoot, TargetFlow);
        if (RootCount = 0) or (Abs(BestP - Roots[RootCount - 1]) > 1.0e-9 * Max(BestP, 1.0e-12)) then
        begin
          if RootCount >= Length(Roots) then
            SetLength(Roots, Length(Roots) * 2);
          Roots[RootCount] := BestP;
          Inc(RootCount);
        end;
        BestP := RefineRoot1D(AP, AIsN2, PRoot, PCurr, TargetFlow);
        if (RootCount = 0) or (Abs(BestP - Roots[RootCount - 1]) > 1.0e-9 * Max(BestP, 1.0e-12)) then
        begin
          if RootCount >= Length(Roots) then
            SetLength(Roots, Length(Roots) * 2);
          Roots[RootCount] := BestP;
          Inc(RootCount);
        end;
      end;
    end;

    PPrev := PCurr;
    FPrev := FCurr;
  end;

  if RootCount = 0 then
  begin
    BestP := PMax;
  end
  else if RootCount = 1 then
  begin
    BestP := Roots[0];
  end
  else
  begin
    BestP := Roots[0];
    BestDist := 1.0e30;
    HasStable := False;
    for I := 0 to RootCount - 1 do
    begin
      PRoot := Roots[I];
      Dp := Max(PRoot * 1.0e-5, 1.0e-12);
      if AIsN2 then
      begin
        Ev := EvaluateAtPressures(AP, 0.0, PRoot);
        EvPlus := EvaluateAtPressures(AP, 0.0, PRoot + Dp);
        EvMinus := EvaluateAtPressures(AP, 0.0, Max(0.0, PRoot - Dp));
        Slope := EvPlus.QCalcN2 - EvMinus.QCalcN2;
        Theta := Ev.ThetaTargetN;
      end
      else
      begin
        Ev := EvaluateAtPressures(AP, PRoot, 0.0);
        EvPlus := EvaluateAtPressures(AP, PRoot + Dp, 0.0);
        EvMinus := EvaluateAtPressures(AP, Max(0.0, PRoot - Dp), 0.0);
        Slope := EvPlus.QCalcO2 - EvMinus.QCalcO2;
        Theta := Ev.ThetaTargetO;
      end;

      IsStable := Slope > 0.0;
      Dist := Abs(Theta - AInitTheta);
      if IsStable then
      begin
        if (not HasStable) or (Dist < BestDist) then
        begin
          HasStable := True;
          BestDist := Dist;
          BestP := PRoot;
        end;
      end
      else if (not HasStable) and (Dist < BestDist) then
      begin
        BestDist := Dist;
        BestP := PRoot;
      end;
    end;
  end;

  if AIsN2 then
  begin
    Ev := EvaluateAtPressures(AP, 0.0, BestP);
    Result := BuildStateFromValues(AP, Ev.ThetaTargetO, Ev.ThetaTargetN,
      Ev.ThetaWallO, Ev.ThetaWallN, 0.0, BestP, Ev.ResidualNorm);
  end
  else
  begin
    Ev := EvaluateAtPressures(AP, BestP, 0.0);
    Result := BuildStateFromValues(AP, Ev.ThetaTargetO, Ev.ThetaTargetN,
      Ev.ThetaWallO, Ev.ThetaWallN, BestP, 0.0, Ev.ResidualNorm);
  end;
end;

function RunNewton2D(const AP: TBergParams; PStartO2, PStartN2: Double;
  out AOutPO2, AOutPN2: Double; out AOutEval: TBergEval): Boolean;
var
  U, V, R1, R2, CandR1, CandR2, Merit, NewMerit: Double;
  Du, Dv, J11, J12, J21, J22, Det, Lambda: Double;
  StepU, StepV, Alpha, CandU, CandV, Eps: Double;
  A11, A12, A22, B1, B2: Double;
  Ev, EvP, EvM: TBergEval;
  Iter, Bt: Integer;
  Accepted: Boolean;
begin
  U := Ln(Max(PStartO2, 1.0e-12));
  V := Ln(Max(PStartN2, 1.0e-12));
  Lambda := 1.0e-6;

  Ev := EvaluateAtPressures(AP, Exp(U), Exp(V));
  R1 := (Ev.QCalcO2 - AP.FlowO2MolS) / AP.FlowO2MolS;
  R2 := (Ev.QCalcN2 - AP.FlowN2MolS) / AP.FlowN2MolS;
  Merit := 0.5 * (R1 * R1 + R2 * R2);

  for Iter := 0 to 79 do
  begin
    if Sqrt(R1 * R1 + R2 * R2) < 1.0e-12 then
      Break;

    Eps := 1.0e-6;
    EvP := EvaluateAtPressures(AP, Exp(U + Eps), Exp(V));
    EvM := EvaluateAtPressures(AP, Exp(U - Eps), Exp(V));
    J11 := ((EvP.QCalcO2 - EvM.QCalcO2) / (2.0 * Eps)) / AP.FlowO2MolS;
    J21 := ((EvP.QCalcN2 - EvM.QCalcN2) / (2.0 * Eps)) / AP.FlowN2MolS;

    EvP := EvaluateAtPressures(AP, Exp(U), Exp(V + Eps));
    EvM := EvaluateAtPressures(AP, Exp(U), Exp(V - Eps));
    J12 := ((EvP.QCalcO2 - EvM.QCalcO2) / (2.0 * Eps)) / AP.FlowO2MolS;
    J22 := ((EvP.QCalcN2 - EvM.QCalcN2) / (2.0 * Eps)) / AP.FlowN2MolS;

    Accepted := False;
    for Bt := 0 to 12 do
    begin
      A11 := J11 * J11 + J21 * J21 + Lambda;
      A12 := J11 * J12 + J21 * J22;
      A22 := J12 * J12 + J22 * J22 + Lambda;
      B1 := -(J11 * R1 + J21 * R2);
      B2 := -(J12 * R1 + J22 * R2);
      Det := A11 * A22 - A12 * A12;

      if Abs(Det) < 1.0e-30 then
      begin
        Lambda := Lambda * 10.0;
        Continue;
      end;

      StepU := (A22 * B1 - A12 * B2) / Det;
      StepV := (-A12 * B1 + A11 * B2) / Det;

      Alpha := 1.0;
      if Max(Abs(StepU), Abs(StepV)) > 2.0 then
        Alpha := 2.0 / Max(Abs(StepU), Abs(StepV));

      Du := Alpha * StepU;
      Dv := Alpha * StepV;
      CandU := EnsureRange(U + Du, -35.0, 20.0);
      CandV := EnsureRange(V + Dv, -35.0, 20.0);

      EvP := EvaluateAtPressures(AP, Exp(CandU), Exp(CandV));
      CandR1 := (EvP.QCalcO2 - AP.FlowO2MolS) / AP.FlowO2MolS;
      CandR2 := (EvP.QCalcN2 - AP.FlowN2MolS) / AP.FlowN2MolS;
      NewMerit := 0.5 * (CandR1 * CandR1 + CandR2 * CandR2);

      if NewMerit < Merit then
      begin
        U := CandU;
        V := CandV;
        Ev := EvP;
        R1 := CandR1;
        R2 := CandR2;
        Merit := NewMerit;
        Lambda := Max(Lambda * 0.3, 1.0e-12);
        Accepted := True;
        Break;
      end
      else
        Lambda := Min(Lambda * 5.0, 1.0e8);
    end;

    if not Accepted then
      Break;
  end;

  AOutPO2 := Exp(U);
  AOutPN2 := Exp(V);
  AOutEval := Ev;
  Result := (Sqrt(R1 * R1 + R2 * R2) < 1.0e-6) and (Ev.ResidualNorm < 1.0e-6);
end;

function IsDualGasStable(const AP: TBergParams; PO2, PN2: Double): Boolean;
var
  U, V, Eps, J11, J12, J21, J22: Double;
  EvP, EvM: TBergEval;
begin
  U := Ln(Max(PO2, 1.0e-12));
  V := Ln(Max(PN2, 1.0e-12));
  Eps := 1.0e-5;
  EvP := EvaluateAtPressures(AP, Exp(U + Eps), Exp(V));
  EvM := EvaluateAtPressures(AP, Exp(U - Eps), Exp(V));
  J11 := (EvP.QCalcO2 - EvM.QCalcO2) / (2.0 * Eps);
  J21 := (EvP.QCalcN2 - EvM.QCalcN2) / (2.0 * Eps);

  EvP := EvaluateAtPressures(AP, Exp(U), Exp(V + Eps));
  EvM := EvaluateAtPressures(AP, Exp(U), Exp(V - Eps));
  J12 := (EvP.QCalcO2 - EvM.QCalcO2) / (2.0 * Eps);
  J22 := (EvP.QCalcN2 - EvM.QCalcN2) / (2.0 * Eps);

  Result := (J11 + J22 > 0.0) and (J11 * J22 - J12 * J21 > 0.0);
end;

function SolveDualGas(const AP: TBergParams;
  AInitThetaO, AInitThetaN: Double;
  AWarmPO2: Double = 0.0; AWarmPN2: Double = 0.0): TBergState;
var
  PMaxO, PMaxN: Double;
  StartsO, StartsN: array[0..4] of Double;
  StartCount, I: Integer;
  CandPO, CandPN, BestPO, BestPN, Dist, BestDist: Double;
  CandEv, BestEv: TBergEval;
  HaveConverged, HaveStable, IsStab: Boolean;
begin
  if AP.PumpSpeedM3s > 0.0 then
  begin
    PMaxO := AP.FlowO2MolS * KB_SI * AP.GasTempK / AP.PumpSpeedM3s;
    PMaxN := AP.FlowN2MolS * KB_SI * AP.GasTempK / AP.PumpSpeedM3s;
  end
  else
  begin
    PMaxO := 1.0;
    PMaxN := 1.0;
  end;

  StartCount := 0;
  if (AWarmPO2 > 0.0) and (AWarmPN2 > 0.0) then
  begin
    StartsO[StartCount] := AWarmPO2;
    StartsN[StartCount] := AWarmPN2;
    Inc(StartCount);
  end;

  if AInitThetaO + AInitThetaN >= 0.5 then
  begin
    StartsO[StartCount] := 0.9 * PMaxO;
    StartsN[StartCount] := 0.9 * PMaxN;
    Inc(StartCount);
    StartsO[StartCount] := 0.1 * PMaxO;
    StartsN[StartCount] := 0.1 * PMaxN;
    Inc(StartCount);
  end
  else
  begin
    StartsO[StartCount] := 0.05 * PMaxO;
    StartsN[StartCount] := 0.05 * PMaxN;
    Inc(StartCount);
    StartsO[StartCount] := 0.9 * PMaxO;
    StartsN[StartCount] := 0.9 * PMaxN;
    Inc(StartCount);
  end;
  StartsO[StartCount] := 0.9 * PMaxO;
  StartsN[StartCount] := 0.05 * PMaxN;
  Inc(StartCount);
  StartsO[StartCount] := 0.05 * PMaxO;
  StartsN[StartCount] := 0.9 * PMaxN;
  Inc(StartCount);

  BestPO := StartsO[0];
  BestPN := StartsN[0];
  BestEv := EvaluateAtPressures(AP, BestPO, BestPN);
  BestDist := 1.0e30;
  HaveConverged := False;
  HaveStable := False;

  for I := 0 to StartCount - 1 do
  begin
    if RunNewton2D(AP, StartsO[I], StartsN[I], CandPO, CandPN, CandEv) then
    begin
      IsStab := IsDualGasStable(AP, CandPO, CandPN);
      Dist := Hypot(CandEv.ThetaTargetO - AInitThetaO, CandEv.ThetaTargetN - AInitThetaN);
      if IsStab then
      begin
        if (not HaveStable) or (Dist < BestDist) then
        begin
          HaveConverged := True;
          HaveStable := True;
          BestDist := Dist;
          BestPO := CandPO;
          BestPN := CandPN;
          BestEv := CandEv;
        end;
      end
      else if (not HaveStable) and ((not HaveConverged) or (Dist < BestDist)) then
      begin
        HaveConverged := True;
        BestDist := Dist;
        BestPO := CandPO;
        BestPN := CandPN;
        BestEv := CandEv;
      end;
    end
    else if (not HaveConverged) and (CandEv.ResidualNorm < BestEv.ResidualNorm) then
    begin
      BestPO := CandPO;
      BestPN := CandPN;
      BestEv := CandEv;
    end;
  end;

  Result := BuildStateFromValues(AP,
    BestEv.ThetaTargetO, BestEv.ThetaTargetN,
    BestEv.ThetaWallO, BestEv.ThetaWallN,
    BestPO, BestPN, BestEv.ResidualNorm);
end;

function SolveBergSteadyStateWithWarm(const AInput: TBergInput;
  const AInitThetaO, AInitThetaN, AWarmPO2, AWarmPN2: Double): TBergState;
var
  P: TBergParams;
  InitO, InitN: Double;
  Ev: TBergEval;
begin
  P := PrepareParams(AInput);
  InitO := AInitThetaO;
  InitN := AInitThetaN;
  ProjectToSimplex(InitO, InitN);

  if (P.FlowO2MolS <= 0.0) and (P.FlowN2MolS <= 0.0) then
  begin
    Ev := EvaluateAtPressures(P, 0.0, 0.0);
    Exit(BuildStateFromValues(P, Ev.ThetaTargetO, Ev.ThetaTargetN,
      Ev.ThetaWallO, Ev.ThetaWallN, 0.0, 0.0, Ev.ResidualNorm));
  end;

  if (P.FlowO2MolS > 0.0) and (P.FlowN2MolS <= 0.0) then
    Exit(SolveSingleGas(P, False, InitO));

  if (P.FlowN2MolS > 0.0) and (P.FlowO2MolS <= 0.0) then
    Exit(SolveSingleGas(P, True, InitN));

  Result := SolveDualGas(P, InitO, InitN, AWarmPO2, AWarmPN2);
end;

function SolveBergSteadyState(const AInput: TBergInput;
  const AInitThetaO, AInitThetaN: Double): TBergState;
begin
  Result := SolveBergSteadyStateWithWarm(AInput, AInitThetaO, AInitThetaN, 0.0, 0.0);
end;

procedure RunBergHysteresisSweep(const AInput: TBergInput;
  AGasIsN2: Boolean; AMaxFlowSccm: Double; ASteps: Integer;
  out AUpSweep, ADownSweep: TArray<TBergSweepPoint>;
  ATerminated: PInteger = nil);
var
  Steps, I, UpCount, DownCount: Integer;
  Work: TBergInput;
  Flow, InitO, InitN, WarmPO, WarmPN: Double;
  St: TBergState;
  Cancelled: Boolean;
begin
  if ASteps < 1 then
    Steps := 1
  else
    Steps := ASteps;

  SetLength(AUpSweep, Steps + 1);
  SetLength(ADownSweep, Steps + 1);

  Cancelled := False;
  UpCount := 0;
  Work := AInput;
  InitO := 0.0;
  InitN := 0.0;
  WarmPO := 0.0;
  WarmPN := 0.0;
  for I := 0 to Steps do
  begin
    if (ATerminated <> nil) and (TInterlocked.CompareExchange(ATerminated^, 0, 0) <> 0) then
    begin
      Cancelled := True;
      Break;
    end;
    Flow := Max(0.0, AMaxFlowSccm) * (I / Steps);
    if AGasIsN2 then
      Work.FlowN2Sccm := Flow
    else
      Work.FlowO2Sccm := Flow;

    St := SolveBergSteadyStateWithWarm(Work, InitO, InitN, WarmPO, WarmPN);
    AUpSweep[I].FlowSccm := Flow;
    AUpSweep[I].State := St;
    InitO := St.ThetaTargetO;
    InitN := St.ThetaTargetN;
    WarmPO := St.PartialPressureO2Pa;
    WarmPN := St.PartialPressureN2Pa;
    Inc(UpCount);
  end;

  DownCount := 0;
  if not Cancelled then
  begin
    Work := AInput;
    if AGasIsN2 then
    begin
      InitO := 0.0;
      InitN := 1.0;
    end
    else
    begin
      InitO := 1.0;
      InitN := 0.0;
    end;
    WarmPO := 0.0;
    WarmPN := 0.0;

    for I := 0 to Steps do
    begin
      if (ATerminated <> nil) and (TInterlocked.CompareExchange(ATerminated^, 0, 0) <> 0) then
        Break;
      Flow := Max(0.0, AMaxFlowSccm) * ((Steps - I) / Steps);
      if AGasIsN2 then
        Work.FlowN2Sccm := Flow
      else
        Work.FlowO2Sccm := Flow;

      St := SolveBergSteadyStateWithWarm(Work, InitO, InitN, WarmPO, WarmPN);
      ADownSweep[I].FlowSccm := Flow;
      ADownSweep[I].State := St;
      InitO := St.ThetaTargetO;
      InitN := St.ThetaTargetN;
      WarmPO := St.PartialPressureO2Pa;
      WarmPN := St.PartialPressureN2Pa;
      Inc(DownCount);
    end;
  end;
  if Cancelled or (DownCount < Steps + 1) then
  begin
    SetLength(AUpSweep, UpCount);
    SetLength(ADownSweep, DownCount);
  end;
end;

function ComputeTransientRhs(const AP: TBergParams; const AY: TStateVec6): TStateVec6;
var
  ThTO, ThTN, ThTM, ThWO, ThWN, ThWM, PO2, PN2: Double;
  FO2, FN2, AreaRatio: Double;
  AO, AN, Disp, SO, SN: Double;
  Fmw, FcOw, FcNw, Ftotw, BO, BN: Double;
  QPumpO, QTargetO, QWallO, QPumpN, QTargetN, QWallN: Double;
  PrefactorP: Double;
begin
  ThTO := AY[0];
  ThTN := AY[1];
  ProjectToSimplex(ThTO, ThTN);
  ThTM := Max(0.0, 1.0 - ThTO - ThTN);

  ThWO := AY[2];
  ThWN := AY[3];
  ProjectToSimplex(ThWO, ThWN);
  ThWM := Max(0.0, 1.0 - ThWO - ThWN);

  PO2 := Max(0.0, AY[4]);
  PN2 := Max(0.0, AY[5]);

  FO2 := AP.FluxFactorO2 * PO2;
  FN2 := AP.FluxFactorN2 * PN2;

  AO := AP.NuO * AP.AlphaTargetO2 * FO2;
  AN := AP.NuN * AP.AlphaTargetN2 * FN2;
  Disp := AP.DispRate * AP.AlphaTargetO2 * FO2;
  PrefactorP := ComputeEffectiveIonFluxM2s(AP, ThTO, ThTN);
  SO := PrefactorP * ComputeOxideYield(AP, ThTO, ThTN);
  SN := PrefactorP * ComputeNitrideYield(AP, ThTO, ThTN);

  Result[0] := (AO * ThTM + Disp * ThTN - SO * ThTO) / SURFACE_SITE_DENSITY_M2;
  Result[1] := (AN * ThTM - Disp * ThTN - SN * ThTN) / SURFACE_SITE_DENSITY_M2;

  AreaRatio := AP.TargetAreaM2 / AP.WallAreaM2;
  Fmw := PrefactorP * ComputeMetallicYield(AP, ThTO, ThTN) * ThTM * AreaRatio;
  FcOw := SO * ThTO * AreaRatio;
  FcNw := SN * ThTN * AreaRatio;
  Ftotw := Fmw + FcOw + FcNw;
  BO := AP.NuO * AP.AlphaWallO2 * FO2;
  BN := AP.NuN * AP.AlphaWallN2 * FN2;

  Result[2] := (BO * ThWM + FcOw - Ftotw * ThWO) / SURFACE_SITE_DENSITY_M2;
  Result[3] := (BN * ThWM + FcNw - Ftotw * ThWN) / SURFACE_SITE_DENSITY_M2;

  QPumpO := AP.PumpSpeedM3s * PO2 / (KB_SI * AP.GasTempK);
  QTargetO := AP.AlphaTargetO2 * FO2 * ThTM * AP.TargetAreaM2;
  if (AP.NuO > 0.0) and (Disp > 0.0) then
    QTargetO := QTargetO + (Disp * ThTN * AP.TargetAreaM2) / AP.NuO;
  QWallO := AP.AlphaWallO2 * FO2 * ThWM * AP.WallAreaM2;

  QPumpN := AP.PumpSpeedM3s * PN2 / (KB_SI * AP.GasTempK);
  QTargetN := AP.AlphaTargetN2 * FN2 * ThTM * AP.TargetAreaM2;
  if (AP.NuN > 0.0) and (Disp > 0.0) then
    QTargetN := QTargetN - (Disp * ThTN * AP.TargetAreaM2) / AP.NuN;
  QWallN := AP.AlphaWallN2 * FN2 * ThWM * AP.WallAreaM2;

  PrefactorP := (KB_SI * AP.GasTempK) / AP.ChamberVolM3;
  Result[4] := PrefactorP * (AP.FlowO2MolS - QPumpO - QTargetO - QWallO);
  Result[5] := PrefactorP * (AP.FlowN2MolS - QPumpN - QTargetN - QWallN);
end;

function EstimateStiffnessRate(const AP: TBergParams; const AY: TStateVec6): Double;
var
  PEstO, PEstN, FO2, FN2: Double;
  LamTarget, LamWall, LamPO, LamPN, PrefP: Double;
  AreaRatio, MaxFtotw, SO, SN, Sm: Double;
begin
  if AP.PumpSpeedM3s > 0.0 then
  begin
    PEstO := Max(AY[4], AP.FlowO2MolS * KB_SI * AP.GasTempK / AP.PumpSpeedM3s);
    PEstN := Max(AY[5], AP.FlowN2MolS * KB_SI * AP.GasTempK / AP.PumpSpeedM3s);
  end
  else
  begin
    PEstO := Max(AY[4], 1.0);
    PEstN := Max(AY[5], 1.0);
  end;

  FO2 := AP.FluxFactorO2 * PEstO;
  FN2 := AP.FluxFactorN2 * PEstN;
  SO := AP.IonFluxM2s * Max(ComputeOxideYield(AP, 0.0, 0.0),
    Max(ComputeOxideYield(AP, 1.0, 0.0), ComputeOxideYield(AP, 0.0, 1.0)));
  SN := AP.IonFluxM2s * Max(ComputeNitrideYield(AP, 0.0, 0.0),
    Max(ComputeNitrideYield(AP, 1.0, 0.0), ComputeNitrideYield(AP, 0.0, 1.0)));
  Sm := AP.IonFluxM2s * Max(ComputeMetallicYield(AP, 0.0, 0.0),
    Max(ComputeMetallicYield(AP, 1.0, 0.0), ComputeMetallicYield(AP, 0.0, 1.0)));

  LamTarget := ((AP.NuO + AP.DispRate) * AP.AlphaTargetO2 * FO2 +
                AP.NuN * AP.AlphaTargetN2 * FN2 + Max(SO, SN)) / SURFACE_SITE_DENSITY_M2;

  AreaRatio := AP.TargetAreaM2 / AP.WallAreaM2;
  MaxFtotw := Max(Sm, Max(SO, SN)) * AreaRatio;
  LamWall := (AP.NuO * AP.AlphaWallO2 * FO2 + AP.NuN * AP.AlphaWallN2 * FN2 + MaxFtotw) /
             SURFACE_SITE_DENSITY_M2;

  PrefP := (KB_SI * AP.GasTempK) / AP.ChamberVolM3;
  LamPO := (AP.PumpSpeedM3s / AP.ChamberVolM3) +
           PrefP * AP.FluxFactorO2 * (AP.AlphaTargetO2 * AP.TargetAreaM2 + AP.AlphaWallO2 * AP.WallAreaM2);
  LamPN := (AP.PumpSpeedM3s / AP.ChamberVolM3) +
           PrefP * AP.FluxFactorN2 * (AP.AlphaTargetN2 * AP.TargetAreaM2 + AP.AlphaWallN2 * AP.WallAreaM2);

  Result := Max(Max(LamTarget, LamWall), Max(LamPO, LamPN));
end;

procedure ClampStateVec6(var AY: TStateVec6); inline;
begin
  ProjectToSimplex(AY[0], AY[1]);
  ProjectToSimplex(AY[2], AY[3]);
  if IsNan(AY[4]) or IsInfinite(AY[4]) or (AY[4] < 0.0) then
    AY[4] := 0.0;
  if IsNan(AY[5]) or IsInfinite(AY[5]) or (AY[5] < 0.0) then
    AY[5] := 0.0;
end;

function IntegrateBergTransient(const AInput: TBergInput;
  const AInitial: TBergState; ADurationSec, ADtSec: Double): TArray<TBergState>;
var
  P: TBergParams;
  Y, YTmp, K1, K2, K3, K4: TStateVec6;
  NumSteps, StepIdx, J: Integer;
  TNow, TTarget, DtRem, SubDt, LamMax: Double;
  QCalcO2, QCalcN2, Res: Double;
begin
  P := PrepareParams(AInput);
  Y[0] := AInitial.ThetaTargetO;
  Y[1] := AInitial.ThetaTargetN;
  Y[2] := AInitial.ThetaWallO;
  Y[3] := AInitial.ThetaWallN;
  Y[4] := AInitial.PartialPressureO2Pa;
  Y[5] := AInitial.PartialPressureN2Pa;
  ClampStateVec6(Y);

  if (ADurationSec <= 0.0) or (ADtSec <= 0.0) then
  begin
    SetLength(Result, 1);
    Res := ComputeStateResidual(P, Y[0], Y[1], Y[2], Y[3], Y[4], Y[5], QCalcO2, QCalcN2);
    Result[0] := BuildStateFromValues(P, Y[0], Y[1], Y[2], Y[3], Y[4], Y[5], Res);
    Exit;
  end;

  NumSteps := Ceil(ADurationSec / ADtSec);
  SetLength(Result, NumSteps + 1);
  Res := ComputeStateResidual(P, Y[0], Y[1], Y[2], Y[3], Y[4], Y[5], QCalcO2, QCalcN2);
  Result[0] := BuildStateFromValues(P, Y[0], Y[1], Y[2], Y[3], Y[4], Y[5], Res);

  TNow := 0.0;
  for StepIdx := 1 to NumSteps do
  begin
    TTarget := Min(StepIdx * ADtSec, ADurationSec);
    while TNow < TTarget - 1.0e-12 do
    begin
      DtRem := TTarget - TNow;
      LamMax := EstimateStiffnessRate(P, Y);
      if LamMax > 0.0 then
        SubDt := Min(DtRem, 0.8 / LamMax)
      else
        SubDt := DtRem;
      if SubDt < 1.0e-7 then
        SubDt := Min(DtRem, 1.0e-7);

      K1 := ComputeTransientRhs(P, Y);
      for J := 0 to 5 do
        YTmp[J] := Y[J] + 0.5 * SubDt * K1[J];
      ClampStateVec6(YTmp);

      K2 := ComputeTransientRhs(P, YTmp);
      for J := 0 to 5 do
        YTmp[J] := Y[J] + 0.5 * SubDt * K2[J];
      ClampStateVec6(YTmp);

      K3 := ComputeTransientRhs(P, YTmp);
      for J := 0 to 5 do
        YTmp[J] := Y[J] + SubDt * K3[J];
      ClampStateVec6(YTmp);

      K4 := ComputeTransientRhs(P, YTmp);
      for J := 0 to 5 do
        Y[J] := Y[J] + (SubDt / 6.0) * (K1[J] + 2.0 * K2[J] + 2.0 * K3[J] + K4[J]);
      ClampStateVec6(Y);

      TNow := TNow + SubDt;
    end;

    Res := ComputeStateResidual(P, Y[0], Y[1], Y[2], Y[3], Y[4], Y[5], QCalcO2, QCalcN2);
    Result[StepIdx] := BuildStateFromValues(P, Y[0], Y[1], Y[2], Y[3], Y[4], Y[5], Res);
  end;
end;

type
  TCosputterEval = record
    ThetaTargetO: TArray<Double>;
    ThetaTargetN: TArray<Double>;
    ThetaWallO: Double;
    ThetaWallN: Double;
    QCalcO2: Double;
    QCalcN2: Double;
    ResidualNorm: Double;
  end;

function EvaluateCosputter(const AParams: TArray<TBergParams>;
  PO2, PN2: Double): TCosputterEval;
var
  N, K: Integer;
  P0: TBergParams;
  FO2, FN2, ThetaM, AreaRatio, IonFlux, Disp: Double;
  SumQTargetO, SumQTargetN, SumFmw, SumFcOw, SumFcNw, Ftotw: Double;
  Weight, SumWeight, AvgNuAlphaWO, AvgNuAlphaWN, AvgAlphaWO, AvgAlphaWN: Double;
  BO, BN, ThetaWallM, QPumpO, QPumpN, QWallO, QWallN: Double;
  RFlowO, RFlowN, RWallO, RWallN, Scale: Double;
begin
  N := Length(AParams);
  Result := Default(TCosputterEval);
  SetLength(Result.ThetaTargetO, N);
  SetLength(Result.ThetaTargetN, N);
  if N = 0 then
    Exit;

  P0 := AParams[0];
  FO2 := P0.FluxFactorO2 * Max(0.0, PO2);
  FN2 := P0.FluxFactorN2 * Max(0.0, PN2);

  SumQTargetO := 0.0;
  SumQTargetN := 0.0;
  SumFmw := 0.0;
  SumFcOw := 0.0;
  SumFcNw := 0.0;
  SumWeight := 0.0;
  AvgNuAlphaWO := 0.0;
  AvgNuAlphaWN := 0.0;
  AvgAlphaWO := 0.0;
  AvgAlphaWN := 0.0;

  for K := 0 to N - 1 do
  begin
    SolveTargetCoverage(AParams[K], FO2, FN2, Result.ThetaTargetO[K], Result.ThetaTargetN[K]);
    ThetaM := Max(0.0, 1.0 - Result.ThetaTargetO[K] - Result.ThetaTargetN[K]);
    Disp := AParams[K].DispRate * AParams[K].AlphaTargetO2 * FO2;
    SumQTargetO := SumQTargetO + AParams[K].AlphaTargetO2 * FO2 * ThetaM * AParams[K].TargetAreaM2;
    if (AParams[K].NuO > 0.0) and (Disp > 0.0) then
      SumQTargetO := SumQTargetO + (Disp * Result.ThetaTargetN[K] * AParams[K].TargetAreaM2) / AParams[K].NuO;
    SumQTargetN := SumQTargetN + AParams[K].AlphaTargetN2 * FN2 * ThetaM * AParams[K].TargetAreaM2;
    if (AParams[K].NuN > 0.0) and (Disp > 0.0) then
      SumQTargetN := SumQTargetN - (Disp * Result.ThetaTargetN[K] * AParams[K].TargetAreaM2) / AParams[K].NuN;

    AreaRatio := AParams[K].TargetAreaM2 / P0.WallAreaM2;
    IonFlux := ComputeEffectiveIonFluxM2s(AParams[K], Result.ThetaTargetO[K], Result.ThetaTargetN[K]);
    Weight := IonFlux * ComputeMetallicYield(AParams[K], Result.ThetaTargetO[K], Result.ThetaTargetN[K]) * ThetaM * AreaRatio;
    SumFmw := SumFmw + Weight;
    SumFcOw := SumFcOw + IonFlux * ComputeOxideYield(AParams[K], Result.ThetaTargetO[K], Result.ThetaTargetN[K]) * Result.ThetaTargetO[K] * AreaRatio;
    SumFcNw := SumFcNw + IonFlux * ComputeNitrideYield(AParams[K], Result.ThetaTargetO[K], Result.ThetaTargetN[K]) * Result.ThetaTargetN[K] * AreaRatio;

    if Weight <= 0.0 then
      Weight := 1.0e-30;
    SumWeight := SumWeight + Weight;
    AvgNuAlphaWO := AvgNuAlphaWO + Weight * AParams[K].NuO * AParams[K].AlphaWallO2;
    AvgNuAlphaWN := AvgNuAlphaWN + Weight * AParams[K].NuN * AParams[K].AlphaWallN2;
    AvgAlphaWO := AvgAlphaWO + Weight * AParams[K].AlphaWallO2;
    AvgAlphaWN := AvgAlphaWN + Weight * AParams[K].AlphaWallN2;
  end;

  if SumWeight > 0.0 then
  begin
    AvgNuAlphaWO := AvgNuAlphaWO / SumWeight;
    AvgNuAlphaWN := AvgNuAlphaWN / SumWeight;
    AvgAlphaWO := AvgAlphaWO / SumWeight;
    AvgAlphaWN := AvgAlphaWN / SumWeight;
  end;

  BO := AvgNuAlphaWO * FO2;
  BN := AvgNuAlphaWN * FN2;
  SolveWallCoverage(BO, BN, SumFmw, SumFcOw, SumFcNw, Result.ThetaWallO, Result.ThetaWallN);

  ThetaWallM := Max(0.0, 1.0 - Result.ThetaWallO - Result.ThetaWallN);
  QPumpO := P0.PumpSpeedM3s * Max(0.0, PO2) / (KB_SI * P0.GasTempK);
  QWallO := AvgAlphaWO * FO2 * ThetaWallM * P0.WallAreaM2;
  Result.QCalcO2 := QPumpO + SumQTargetO + QWallO;

  QPumpN := P0.PumpSpeedM3s * Max(0.0, PN2) / (KB_SI * P0.GasTempK);
  QWallN := AvgAlphaWN * FN2 * ThetaWallM * P0.WallAreaM2;
  Result.QCalcN2 := QPumpN + SumQTargetN + QWallN;

  Ftotw := SumFmw + SumFcOw + SumFcNw;
  Scale := Max(BO * ThetaWallM + SumFcOw + Ftotw * Result.ThetaWallO, 1.0);
  RWallO := Abs(BO * ThetaWallM + SumFcOw - Ftotw * Result.ThetaWallO) / Scale;
  Scale := Max(BN * ThetaWallM + SumFcNw + Ftotw * Result.ThetaWallN, 1.0);
  RWallN := Abs(BN * ThetaWallM + SumFcNw - Ftotw * Result.ThetaWallN) / Scale;

  RFlowO := Abs(Result.QCalcO2 - P0.FlowO2MolS) / Max(P0.FlowO2MolS, MOLECULES_PER_S_PER_SCCM);
  RFlowN := Abs(Result.QCalcN2 - P0.FlowN2MolS) / Max(P0.FlowN2MolS, MOLECULES_PER_S_PER_SCCM);

  Result.ResidualNorm := Sqrt(RWallO * RWallO + RWallN * RWallN + RFlowO * RFlowO + RFlowN * RFlowN);
end;

function RefineCosputterRoot1D(const AParams: TArray<TBergParams>; AIsN2: Boolean;
  ALo, AHi, ATargetFlow: Double): Double;
var
  Lo, Hi, Mid, FLo, FMid: Double;
  Ev: TCosputterEval;
  Iter: Integer;
begin
  Lo := ALo;
  Hi := AHi;
  if AIsN2 then
    Ev := EvaluateCosputter(AParams, 0.0, Lo)
  else
    Ev := EvaluateCosputter(AParams, Lo, 0.0);
  if AIsN2 then
    FLo := Ev.QCalcN2 - ATargetFlow
  else
    FLo := Ev.QCalcO2 - ATargetFlow;

  for Iter := 0 to 89 do
  begin
    Mid := 0.5 * (Lo + Hi);
    if AIsN2 then
      Ev := EvaluateCosputter(AParams, 0.0, Mid)
    else
      Ev := EvaluateCosputter(AParams, Mid, 0.0);
    if AIsN2 then
      FMid := Ev.QCalcN2 - ATargetFlow
    else
      FMid := Ev.QCalcO2 - ATargetFlow;
    if (Abs(FMid) <= 1.0e-14 * Max(ATargetFlow, 1.0)) or
       (Abs(Hi - Lo) <= 1.0e-14 * Max(Mid, 1.0e-18)) then
      Exit(Mid);
    if (FLo <= 0.0) = (FMid <= 0.0) then
    begin
      Lo := Mid;
      FLo := FMid;
    end
    else
      Hi := Mid;
  end;
  Result := 0.5 * (Lo + Hi);
end;

function SolveCosputterSingleGas(const AParams: TArray<TBergParams>;
  AIsN2: Boolean; AInitTheta: Double): Double;
const
  GRID_COUNT = 800;
var
  P0: TBergParams;
  TargetFlow, PMin, PMax, LogMin, LogMax, PPrev, PCurr, FPrev, FCurr: Double;
  Ev, EvPlus, EvMinus: TCosputterEval;
  Roots: TArray<Double>;
  RootCount, I, K: Integer;
  PRoot, BestP, BestDist, Dist, MeanTheta, Slope, Dp: Double;
  HasStable, IsStable: Boolean;
begin
  P0 := AParams[0];
  if AIsN2 then
    TargetFlow := P0.FlowN2MolS
  else
    TargetFlow := P0.FlowO2MolS;

  if TargetFlow <= 0.0 then
    Exit(0.0);

  if P0.PumpSpeedM3s > 0.0 then
    PMax := Max(TargetFlow * KB_SI * P0.GasTempK / P0.PumpSpeedM3s, 1.0e-2) * 4.0
  else
    PMax := 100.0;

  while True do
  begin
    if AIsN2 then
      Ev := EvaluateCosputter(AParams, 0.0, PMax)
    else
      Ev := EvaluateCosputter(AParams, PMax, 0.0);
    if ((AIsN2 and (Ev.QCalcN2 >= TargetFlow)) or ((not AIsN2) and (Ev.QCalcO2 >= TargetFlow))) or
       (PMax > 1.0e8) then
      Break;
    PMax := PMax * 4.0;
  end;

  SetLength(Roots, 8);
  RootCount := 0;
  PMin := Min(1.0e-8, PMax * 1.0e-7);
  LogMin := Ln(PMin);
  LogMax := Ln(PMax);
  PPrev := 0.0;
  FPrev := -TargetFlow;

  for I := 0 to GRID_COUNT do
  begin
    PCurr := Exp(LogMin + (LogMax - LogMin) * (I / GRID_COUNT));
    if AIsN2 then
      Ev := EvaluateCosputter(AParams, 0.0, PCurr)
    else
      Ev := EvaluateCosputter(AParams, PCurr, 0.0);
    if AIsN2 then
      FCurr := Ev.QCalcN2 - TargetFlow
    else
      FCurr := Ev.QCalcO2 - TargetFlow;

    if (FPrev = 0.0) or ((FPrev < 0.0) and (FCurr >= 0.0)) or ((FPrev > 0.0) and (FCurr <= 0.0)) then
    begin
      PRoot := RefineCosputterRoot1D(AParams, AIsN2, PPrev, PCurr, TargetFlow);
      if (RootCount = 0) or (Abs(PRoot - Roots[RootCount - 1]) > 1.0e-9 * Max(PRoot, 1.0e-12)) then
      begin
        if RootCount >= Length(Roots) then
          SetLength(Roots, Length(Roots) * 2);
        Roots[RootCount] := PRoot;
        Inc(RootCount);
      end;
    end;

    PPrev := PCurr;
    FPrev := FCurr;
  end;

  if RootCount = 0 then
    Exit(PMax);
  if RootCount = 1 then
    Exit(Roots[0]);

  BestP := Roots[0];
  BestDist := 1.0e30;
  HasStable := False;
  for I := 0 to RootCount - 1 do
  begin
    PRoot := Roots[I];
    Dp := Max(PRoot * 1.0e-5, 1.0e-12);
    if AIsN2 then
    begin
      Ev := EvaluateCosputter(AParams, 0.0, PRoot);
      EvPlus := EvaluateCosputter(AParams, 0.0, PRoot + Dp);
      EvMinus := EvaluateCosputter(AParams, 0.0, Max(0.0, PRoot - Dp));
      Slope := EvPlus.QCalcN2 - EvMinus.QCalcN2;
      MeanTheta := 0.0;
      for K := 0 to High(Ev.ThetaTargetN) do
        MeanTheta := MeanTheta + Ev.ThetaTargetN[K];
      MeanTheta := MeanTheta / Length(Ev.ThetaTargetN);
    end
    else
    begin
      Ev := EvaluateCosputter(AParams, PRoot, 0.0);
      EvPlus := EvaluateCosputter(AParams, PRoot + Dp, 0.0);
      EvMinus := EvaluateCosputter(AParams, Max(0.0, PRoot - Dp), 0.0);
      Slope := EvPlus.QCalcO2 - EvMinus.QCalcO2;
      MeanTheta := 0.0;
      for K := 0 to High(Ev.ThetaTargetO) do
        MeanTheta := MeanTheta + Ev.ThetaTargetO[K];
      MeanTheta := MeanTheta / Length(Ev.ThetaTargetO);
    end;

    IsStable := Slope > 0.0;
    Dist := Abs(MeanTheta - AInitTheta);
    if IsStable then
    begin
      if (not HasStable) or (Dist < BestDist) then
      begin
        HasStable := True;
        BestDist := Dist;
        BestP := PRoot;
      end;
    end
    else if (not HasStable) and (Dist < BestDist) then
    begin
      BestDist := Dist;
      BestP := PRoot;
    end;
  end;

  Result := BestP;
end;

function RunCosputterNewton2D(const AParams: TArray<TBergParams>;
  PStartO2, PStartN2: Double;
  out AOutPO2, AOutPN2: Double; out AOutEval: TCosputterEval): Boolean;
var
  P0: TBergParams;
  U, V, R1, R2, CandR1, CandR2, Merit, NewMerit, Lambda, Eps: Double;
  J11, J12, J21, J22, A11, A12, A22, B1, B2, Det, StepU, StepV, Alpha, CandU, CandV: Double;
  Ev, EvP, EvM: TCosputterEval;
  Iter, Bt: Integer;
  Accepted: Boolean;
begin
  P0 := AParams[0];
  U := Ln(Max(PStartO2, 1.0e-12));
  V := Ln(Max(PStartN2, 1.0e-12));
  Lambda := 1.0e-6;
  Ev := EvaluateCosputter(AParams, Exp(U), Exp(V));
  R1 := (Ev.QCalcO2 - P0.FlowO2MolS) / P0.FlowO2MolS;
  R2 := (Ev.QCalcN2 - P0.FlowN2MolS) / P0.FlowN2MolS;
  Merit := 0.5 * (R1 * R1 + R2 * R2);

  for Iter := 0 to 79 do
  begin
    if (Sqrt(R1 * R1 + R2 * R2) < 1.0e-12) or (Ev.ResidualNorm < 1.0e-11) then
      Break;
    Eps := 1.0e-6;
    EvP := EvaluateCosputter(AParams, Exp(U + Eps), Exp(V));
    EvM := EvaluateCosputter(AParams, Exp(U - Eps), Exp(V));
    J11 := ((EvP.QCalcO2 - EvM.QCalcO2) / (2.0 * Eps)) / P0.FlowO2MolS;
    J21 := ((EvP.QCalcN2 - EvM.QCalcN2) / (2.0 * Eps)) / P0.FlowN2MolS;

    EvP := EvaluateCosputter(AParams, Exp(U), Exp(V + Eps));
    EvM := EvaluateCosputter(AParams, Exp(U), Exp(V - Eps));
    J12 := ((EvP.QCalcO2 - EvM.QCalcO2) / (2.0 * Eps)) / P0.FlowO2MolS;
    J22 := ((EvP.QCalcN2 - EvM.QCalcN2) / (2.0 * Eps)) / P0.FlowN2MolS;

    Accepted := False;
    for Bt := 0 to 12 do
    begin
      A11 := J11 * J11 + J21 * J21 + Lambda;
      A12 := J11 * J12 + J21 * J22;
      A22 := J12 * J12 + J22 * J22 + Lambda;
      B1 := -(J11 * R1 + J21 * R2);
      B2 := -(J12 * R1 + J22 * R2);
      Det := A11 * A22 - A12 * A12;
      if Abs(Det) < 1.0e-30 then
      begin
        Lambda := Lambda * 10.0;
        Continue;
      end;
      StepU := (A22 * B1 - A12 * B2) / Det;
      StepV := (-A12 * B1 + A11 * B2) / Det;
      Alpha := 1.0;
      if Max(Abs(StepU), Abs(StepV)) > 2.0 then
        Alpha := 2.0 / Max(Abs(StepU), Abs(StepV));
      CandU := EnsureRange(U + Alpha * StepU, -35.0, 20.0);
      CandV := EnsureRange(V + Alpha * StepV, -35.0, 20.0);
      EvP := EvaluateCosputter(AParams, Exp(CandU), Exp(CandV));
      CandR1 := (EvP.QCalcO2 - P0.FlowO2MolS) / P0.FlowO2MolS;
      CandR2 := (EvP.QCalcN2 - P0.FlowN2MolS) / P0.FlowN2MolS;
      NewMerit := 0.5 * (CandR1 * CandR1 + CandR2 * CandR2);
      if NewMerit < Merit then
      begin
        U := CandU;
        V := CandV;
        Ev := EvP;
        R1 := CandR1;
        R2 := CandR2;
        Merit := NewMerit;
        Lambda := Max(Lambda * 0.3, 1.0e-12);
        Accepted := True;
        Break;
      end
      else
        Lambda := Min(Lambda * 5.0, 1.0e8);
    end;
    if not Accepted then
      Break;
  end;

  AOutPO2 := Exp(U);
  AOutPN2 := Exp(V);
  AOutEval := Ev;
  Result := (Sqrt(R1 * R1 + R2 * R2) < 1.0e-6) and (Ev.ResidualNorm < 1.0e-6);
end;

function IsCosputterDualGasStable(const AParams: TArray<TBergParams>;
  PO2, PN2: Double): Boolean;
var
  U, V, Eps, J11, J12, J21, J22: Double;
  EvP, EvM: TCosputterEval;
begin
  U := Ln(Max(PO2, 1.0e-12));
  V := Ln(Max(PN2, 1.0e-12));
  Eps := 1.0e-5;
  EvP := EvaluateCosputter(AParams, Exp(U + Eps), Exp(V));
  EvM := EvaluateCosputter(AParams, Exp(U - Eps), Exp(V));
  J11 := (EvP.QCalcO2 - EvM.QCalcO2) / (2.0 * Eps);
  J21 := (EvP.QCalcN2 - EvM.QCalcN2) / (2.0 * Eps);

  EvP := EvaluateCosputter(AParams, Exp(U), Exp(V + Eps));
  EvM := EvaluateCosputter(AParams, Exp(U), Exp(V - Eps));
  J12 := (EvP.QCalcO2 - EvM.QCalcO2) / (2.0 * Eps);
  J22 := (EvP.QCalcN2 - EvM.QCalcN2) / (2.0 * Eps);

  Result := (J11 + J22 > 0.0) and (J11 * J22 - J12 * J21 > 0.0);
end;

procedure SolveBergCosputterSteadyState(const AInputs: TArray<TBergInput>;
  out AStates: TArray<TBergState>;
  AInitThetaO: Double = 0.0; AInitThetaN: Double = 0.0);
var
  N, K, I: Integer;
  Params: TArray<TBergParams>;
  P0: TBergParams;
  InitO, InitN, PO2, PN2, PMaxO, PMaxN: Double;
  StartsO, StartsN: array[0..3] of Double;
  CandPO, CandPN, BestDist, Dist, MeanO, MeanN: Double;
  Ev, CandEv, BestEv: TCosputterEval;
  HaveConverged, HaveStable, IsStab: Boolean;
begin
  N := Length(AInputs);
  SetLength(AStates, N);
  if N = 0 then
    Exit;

  InitO := AInitThetaO;
  InitN := AInitThetaN;
  ProjectToSimplex(InitO, InitN);

  if N = 1 then
  begin
    AStates[0] := SolveBergSteadyState(AInputs[0], InitO, InitN);
    Exit;
  end;

  SetLength(Params, N);
  for K := 0 to N - 1 do
    Params[K] := PrepareParams(AInputs[K]);

  P0 := Params[0];
  PO2 := 0.0;
  PN2 := 0.0;

  if (P0.FlowO2MolS > 0.0) and (P0.FlowN2MolS <= 0.0) then
    PO2 := SolveCosputterSingleGas(Params, False, InitO)
  else if (P0.FlowN2MolS > 0.0) and (P0.FlowO2MolS <= 0.0) then
    PN2 := SolveCosputterSingleGas(Params, True, InitN)
  else if (P0.FlowO2MolS > 0.0) and (P0.FlowN2MolS > 0.0) then
  begin
    if P0.PumpSpeedM3s > 0.0 then
    begin
      PMaxO := P0.FlowO2MolS * KB_SI * P0.GasTempK / P0.PumpSpeedM3s;
      PMaxN := P0.FlowN2MolS * KB_SI * P0.GasTempK / P0.PumpSpeedM3s;
    end
    else
    begin
      PMaxO := 1.0;
      PMaxN := 1.0;
    end;

    if InitO + InitN >= 0.5 then
    begin
      StartsO[0] := 0.9 * PMaxO;
      StartsN[0] := 0.9 * PMaxN;
      StartsO[1] := 0.1 * PMaxO;
      StartsN[1] := 0.1 * PMaxN;
    end
    else
    begin
      StartsO[0] := 0.05 * PMaxO;
      StartsN[0] := 0.05 * PMaxN;
      StartsO[1] := 0.9 * PMaxO;
      StartsN[1] := 0.9 * PMaxN;
    end;
    StartsO[2] := 0.9 * PMaxO;
    StartsN[2] := 0.05 * PMaxN;
    StartsO[3] := 0.05 * PMaxO;
    StartsN[3] := 0.9 * PMaxN;

    PO2 := StartsO[0];
    PN2 := StartsN[0];
    BestEv := EvaluateCosputter(Params, PO2, PN2);
    BestDist := 1.0e30;
    HaveConverged := False;
    HaveStable := False;

    for I := 0 to High(StartsO) do
    begin
      if RunCosputterNewton2D(Params, StartsO[I], StartsN[I], CandPO, CandPN, CandEv) then
      begin
        IsStab := IsCosputterDualGasStable(Params, CandPO, CandPN);
        MeanO := 0.0;
        MeanN := 0.0;
        for K := 0 to N - 1 do
        begin
          MeanO := MeanO + CandEv.ThetaTargetO[K];
          MeanN := MeanN + CandEv.ThetaTargetN[K];
        end;
        MeanO := MeanO / N;
        MeanN := MeanN / N;
        Dist := Hypot(MeanO - InitO, MeanN - InitN);

        if IsStab then
        begin
          if (not HaveStable) or (Dist < BestDist) then
          begin
            HaveConverged := True;
            HaveStable := True;
            BestDist := Dist;
            PO2 := CandPO;
            PN2 := CandPN;
            BestEv := CandEv;
          end;
        end
        else if (not HaveStable) and ((not HaveConverged) or (Dist < BestDist)) then
        begin
          HaveConverged := True;
          BestDist := Dist;
          PO2 := CandPO;
          PN2 := CandPN;
          BestEv := CandEv;
        end;
      end
      else if (not HaveConverged) and (CandEv.ResidualNorm < BestEv.ResidualNorm) then
      begin
        PO2 := CandPO;
        PN2 := CandPN;
        BestEv := CandEv;
      end;
    end;
  end;

  Ev := EvaluateCosputter(Params, PO2, PN2);
  for K := 0 to N - 1 do
    AStates[K] := BuildStateFromValues(Params[K],
      Ev.ThetaTargetO[K], Ev.ThetaTargetN[K],
      Ev.ThetaWallO, Ev.ThetaWallN,
      PO2, PN2, Ev.ResidualNorm);
end;

end.
