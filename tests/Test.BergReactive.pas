unit Test.BergReactive;

interface

uses
  System.SysUtils, System.Math, DUnitX.TestFramework,
  PVDCalc.Types, PVDCalc.Materials, PVDCalc.BergReactive;

type
  [TestFixture]
  TBergReactiveTests = class
  private
    FLib: TMaterialLibrary;
    function FindTransitionFlow(const ASweep: TArray<TBergSweepPoint>;
      AIsN2, AUpSweep: Boolean): Double;
    function FindHalfCoveragePressure(const AInput: TBergInput;
      AIsN2: Boolean): Double;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;

    [Test]
    procedure TestV4OxideSiO2HysteresisMatches3051Window;
    [Test]
    procedure TestV4NitrideTiNAndSi3N4Stoichiometry;
    [Test]
    procedure TestCoReactiveSimplexInvariant;
    [Test]
    procedure TestCosputterSharedGasConsumption;
    [Test]
    procedure TestIndependentBergSCurveGasConservationAndCosputterBranch;
  end;

implementation

const
  MOLECULES_PER_S_PER_SCCM = 4.477962e17;

procedure TBergReactiveTests.Setup;
begin
  FLib := TMaterialLibrary.Create;
  FLib.LoadFromFile(ResolveDataFilePath('materials.json'));
end;

procedure TBergReactiveTests.TearDown;
begin
  FLib.Free;
  FLib := nil;
end;

function TBergReactiveTests.FindTransitionFlow(
  const ASweep: TArray<TBergSweepPoint>; AIsN2, AUpSweep: Boolean): Double;
var
  I: Integer;
  Theta, PrevTheta: Double;
begin
  Result := -1.0;
  if Length(ASweep) < 2 then
    Exit;

  if AIsN2 then
    PrevTheta := ASweep[0].State.ThetaTargetN
  else
    PrevTheta := ASweep[0].State.ThetaTargetO;

  for I := 1 to High(ASweep) do
  begin
    if AIsN2 then
      Theta := ASweep[I].State.ThetaTargetN
    else
      Theta := ASweep[I].State.ThetaTargetO;

    if AUpSweep and (PrevTheta < 0.5) and (Theta >= 0.5) then
      Exit(0.5 * (ASweep[I - 1].FlowSccm + ASweep[I].FlowSccm));

    if (not AUpSweep) and (PrevTheta > 0.5) and (Theta <= 0.5) then
      Exit(0.5 * (ASweep[I - 1].FlowSccm + ASweep[I].FlowSccm));

    PrevTheta := Theta;
  end;
end;

function TBergReactiveTests.FindHalfCoveragePressure(const AInput: TBergInput;
  AIsN2: Boolean): Double;
var
  LowFlow, HighFlow, MidFlow: Double;
  Work: TBergInput;
  State: TBergState;
  Theta: Double;
  Iter: Integer;
begin
  Work := AInput;
  LowFlow := 0.0;
  HighFlow := 50.0;
  for Iter := 0 to 59 do
  begin
    MidFlow := 0.5 * (LowFlow + HighFlow);
    if AIsN2 then
    begin
      Work.FlowO2Sccm := 0.0;
      Work.FlowN2Sccm := MidFlow;
      State := SolveBergSteadyState(Work, 0.0, 0.5);
      Theta := State.ThetaTargetN;
    end
    else
    begin
      Work.FlowO2Sccm := MidFlow;
      Work.FlowN2Sccm := 0.0;
      State := SolveBergSteadyState(Work, 0.5, 0.0);
      Theta := State.ThetaTargetO;
    end;

    if Theta < 0.5 then
      LowFlow := MidFlow
    else
      HighFlow := MidFlow;
  end;

  if AIsN2 then
    Result := State.PartialPressureN2Pa
  else
    Result := State.PartialPressureO2Pa;
end;

procedure TBergReactiveTests.TestV4OxideSiO2HysteresisMatches3051Window;
var
  SiMat: TMaterialEntry;
  Input: TBergInput;
  UpSweep, DownSweep: TArray<TBergSweepPoint>;
  I: Integer;
  QUp, QDown, StoichCeiling: Double;
  VdMetal, VdPoisoned: Double;
begin
  Assert.IsTrue(FLib.FindBySymbol('Si', SiMat));

  Input := Default(TBergInput);
  Input.Target := SiMat;
  Input.TargetAreaMm2 := 3000.0;
  Input.WallAreaMm2 := 1.0e6;
  Input.PumpSpeedLps := 80.0;
  Input.IonCurrentA := 0.60;
  Input.GasTempK := 300.0;
  Input.AlphaTargetO2 := SiMat.Oxide.AlphaTarget;
  Input.AlphaWallO2 := SiMat.Oxide.AlphaWall;
  Input.AlphaTargetN2 := SiMat.Nitride.AlphaTarget;
  Input.AlphaWallN2 := SiMat.Nitride.AlphaWall;

  RunBergHysteresisSweep(Input, False, 20.0, 200, UpSweep, DownSweep);
  Assert.AreEqual<Integer>(201, Length(UpSweep));
  Assert.AreEqual<Integer>(201, Length(DownSweep));

  for I := 0 to High(UpSweep) do
  begin
    Assert.IsTrue(UpSweep[I].State.ResidualNorm < 1e-6);
    Assert.IsTrue(DownSweep[I].State.ResidualNorm < 1e-6);
    Assert.AreEqual(0.0, UpSweep[I].State.ThetaTargetN, 1e-12);
    Assert.AreEqual(0.0, UpSweep[I].State.PartialPressureN2Pa, 1e-12);
  end;

  QUp := FindTransitionFlow(UpSweep, False, True);
  QDown := FindTransitionFlow(DownSweep, False, False);
  Assert.IsTrue(QUp > 0.0);
  Assert.IsTrue(QDown > 0.0);
  Assert.IsTrue(QUp > QDown);

  StoichCeiling := (Input.IonCurrentA * SiMat.MetallicYieldAt500eV) /
    (E_CHARGE_C * MOLECULES_PER_S_PER_SCCM);
  Assert.IsTrue(QUp < StoichCeiling);

  VdMetal := UpSweep[0].State.DischargeVoltageV;
  VdPoisoned := UpSweep[High(UpSweep)].State.DischargeVoltageV;
  Assert.IsTrue(Abs(VdMetal - 800.0) / 800.0 <= 0.05);
  Assert.IsTrue(Abs(VdPoisoned - 385.0) / 385.0 <= 0.05);

  Input.TargetAreaMm2 := 8107.0;
  Input.IonCurrentA := 1.80;
  Input.PumpSpeedLps := 100.0;
  RunBergHysteresisSweep(Input, False, 20.0, 200, UpSweep, DownSweep);
  for I := 0 to High(UpSweep) do
  begin
    Assert.IsTrue(UpSweep[I].State.ResidualNorm < 1e-6);
    Assert.IsTrue(DownSweep[I].State.ResidualNorm < 1e-6);
  end;

  QUp := FindTransitionFlow(UpSweep, False, True);
  QDown := FindTransitionFlow(DownSweep, False, False);
  Assert.IsTrue(QUp > QDown);
  Assert.IsTrue(Abs(QUp - 10.0) / 10.0 <= 0.15);

  VdMetal := UpSweep[0].State.DischargeVoltageV;
  VdPoisoned := UpSweep[High(UpSweep)].State.DischargeVoltageV;
  Assert.IsTrue(Abs(VdMetal - 800.0) / 800.0 <= 0.05);
  Assert.IsTrue(Abs(VdPoisoned - 385.0) / 385.0 <= 0.05);
end;

procedure TBergReactiveTests.TestV4NitrideTiNAndSi3N4Stoichiometry;
var
  TiMat, SiMat, Iso11Mat, Iso34Mat: TMaterialEntry;
  InputTi, InputSi, Input11, Input34: TBergInput;
  UpTi, DownTi, UpSi, DownSi: TArray<TBergSweepPoint>;
  I: Integer;
  PHalf11, PHalf34, ExpectedRatio, ActualRatio: Double;
begin
  Assert.IsTrue(FLib.FindBySymbol('Ti', TiMat));
  Assert.IsTrue(FLib.FindBySymbol('Si', SiMat));

  InputTi := Default(TBergInput);
  InputTi.Target := TiMat;
  InputTi.TargetAreaMm2 := 3000.0;
  InputTi.WallAreaMm2 := 1.0e6;
  InputTi.PumpSpeedLps := 80.0;
  InputTi.IonCurrentA := 0.80;
  InputTi.GasTempK := 300.0;
  InputTi.AlphaTargetO2 := TiMat.Oxide.AlphaTarget;
  InputTi.AlphaWallO2 := TiMat.Oxide.AlphaWall;
  InputTi.AlphaTargetN2 := TiMat.Nitride.AlphaTarget;
  InputTi.AlphaWallN2 := TiMat.Nitride.AlphaWall;

  RunBergHysteresisSweep(InputTi, True, 20.0, 100, UpTi, DownTi);
  for I := 0 to High(UpTi) do
  begin
    Assert.IsTrue(UpTi[I].State.ResidualNorm < 1e-6);
    Assert.IsTrue(DownTi[I].State.ResidualNorm < 1e-6);
    Assert.AreEqual(0.0, UpTi[I].State.ThetaTargetO, 1e-12);
    Assert.AreEqual(0.0, UpTi[I].State.PartialPressureO2Pa, 1e-12);
  end;
  Assert.IsTrue(Abs(UpTi[High(UpTi)].State.DischargeVoltageV - 480.0) / 480.0 <= 0.05);

  InputSi := Default(TBergInput);
  InputSi.Target := SiMat;
  InputSi.TargetAreaMm2 := 3000.0;
  InputSi.WallAreaMm2 := 1.0e6;
  InputSi.PumpSpeedLps := 80.0;
  InputSi.IonCurrentA := 0.80;
  InputSi.GasTempK := 300.0;
  InputSi.AlphaTargetO2 := SiMat.Oxide.AlphaTarget;
  InputSi.AlphaWallO2 := SiMat.Oxide.AlphaWall;
  InputSi.AlphaTargetN2 := SiMat.Nitride.AlphaTarget;
  InputSi.AlphaWallN2 := SiMat.Nitride.AlphaWall;

  RunBergHysteresisSweep(InputSi, True, 20.0, 100, UpSi, DownSi);
  for I := 0 to High(UpSi) do
  begin
    Assert.IsTrue(UpSi[I].State.ResidualNorm < 1e-6);
    Assert.IsTrue(DownSi[I].State.ResidualNorm < 1e-6);
    Assert.AreEqual(0.0, UpSi[I].State.ThetaTargetO, 1e-12);
    Assert.AreEqual(0.0, UpSi[I].State.PartialPressureO2Pa, 1e-12);
  end;
  Assert.IsTrue(Abs(UpSi[High(UpSi)].State.DischargeVoltageV - 460.0) / 460.0 <= 0.05);

  Iso11Mat := TiMat;
  Iso11Mat.Nitride.MetalStoichX := 1.0;
  Iso11Mat.Nitride.ReactiveStoichY := 1.0;
  Iso34Mat := Iso11Mat;
  Iso34Mat.Nitride.MetalStoichX := 3.0;
  Iso34Mat.Nitride.ReactiveStoichY := 4.0;

  Input11 := InputTi;
  Input11.Target := Iso11Mat;
  Input11.PumpSpeedLps := 500.0;
  Input34 := Input11;
  Input34.Target := Iso34Mat;

  PHalf11 := FindHalfCoveragePressure(Input11, True);
  PHalf34 := FindHalfCoveragePressure(Input34, True);
  Assert.IsTrue(PHalf11 > 0.0);
  Assert.IsTrue(PHalf34 > 0.0);

  ExpectedRatio := (2.0 * 1.0 / 1.0) / (2.0 * 3.0 / 4.0);
  ActualRatio := PHalf34 / PHalf11;
  Assert.AreEqual(ExpectedRatio, ActualRatio, 1e-3);
end;

procedure TBergReactiveTests.TestCoReactiveSimplexInvariant;
var
  SiMat: TMaterialEntry;
  Input: TBergInput;
  SteadyNoDisp, SteadyDisp, InitState, FinalState: TBergState;
  Traj: TArray<TBergState>;
  I: Integer;
begin
  Assert.IsTrue(FLib.FindBySymbol('Si', SiMat));

  Input := Default(TBergInput);
  Input.Target := SiMat;
  Input.TargetAreaMm2 := 3000.0;
  Input.WallAreaMm2 := 1.0e6;
  Input.PumpSpeedLps := 150.0;
  Input.IonCurrentA := 0.60;
  Input.GasTempK := 300.0;
  Input.FlowO2Sccm := 50.0;
  Input.FlowN2Sccm := 50.0;
  Input.OxideOverNitrideDisplacementRate := 0.0;
  Input.AlphaTargetO2 := SiMat.Oxide.AlphaTarget;
  Input.AlphaWallO2 := SiMat.Oxide.AlphaWall;
  Input.AlphaTargetN2 := SiMat.Nitride.AlphaTarget;
  Input.AlphaWallN2 := SiMat.Nitride.AlphaWall;

  SteadyNoDisp := SolveBergSteadyState(Input, 0.5, 0.5);
  Assert.IsTrue(SteadyNoDisp.ResidualNorm < 1e-6);
  Assert.IsFalse(IsNan(SteadyNoDisp.ThetaTargetO) or IsInfinite(SteadyNoDisp.ThetaTargetO));
  Assert.IsFalse(IsNan(SteadyNoDisp.ThetaTargetN) or IsInfinite(SteadyNoDisp.ThetaTargetN));
  Assert.IsTrue(SteadyNoDisp.ThetaTargetO >= 0.0);
  Assert.IsTrue(SteadyNoDisp.ThetaTargetN >= 0.0);
  Assert.IsTrue(SteadyNoDisp.ThetaTargetO + SteadyNoDisp.ThetaTargetN <= 1.0 + 1e-12);
  Assert.IsTrue(SteadyNoDisp.ThetaWallO >= 0.0);
  Assert.IsTrue(SteadyNoDisp.ThetaWallN >= 0.0);
  Assert.IsTrue(SteadyNoDisp.ThetaWallO + SteadyNoDisp.ThetaWallN <= 1.0 + 1e-12);

  Input.OxideOverNitrideDisplacementRate := 0.5;
  SteadyDisp := SolveBergSteadyState(Input, 0.5, 0.5);
  Assert.IsTrue(SteadyDisp.ResidualNorm < 1e-6);
  Assert.IsTrue(SteadyDisp.ThetaTargetO > SteadyNoDisp.ThetaTargetO);
  Assert.IsTrue(SteadyDisp.ThetaTargetN < SteadyNoDisp.ThetaTargetN);
  Assert.IsTrue(SteadyDisp.ThetaTargetO + SteadyDisp.ThetaTargetN <= 1.0 + 1e-12);
  Assert.IsTrue(SteadyDisp.ThetaWallO + SteadyDisp.ThetaWallN <= 1.0 + 1e-12);

  InitState := Default(TBergState);
  Traj := IntegrateBergTransient(Input, InitState, 120.0, 0.5);
  Assert.IsTrue(Length(Traj) >= 240);

  for I := 0 to High(Traj) do
  begin
    Assert.IsFalse(IsNan(Traj[I].ThetaTargetO) or IsInfinite(Traj[I].ThetaTargetO));
    Assert.IsFalse(IsNan(Traj[I].ThetaTargetN) or IsInfinite(Traj[I].ThetaTargetN));
    Assert.IsFalse(IsNan(Traj[I].ThetaWallO) or IsInfinite(Traj[I].ThetaWallO));
    Assert.IsFalse(IsNan(Traj[I].ThetaWallN) or IsInfinite(Traj[I].ThetaWallN));
    Assert.IsFalse(IsNan(Traj[I].PartialPressureO2Pa) or IsInfinite(Traj[I].PartialPressureO2Pa));
    Assert.IsFalse(IsNan(Traj[I].PartialPressureN2Pa) or IsInfinite(Traj[I].PartialPressureN2Pa));
    Assert.IsTrue(Traj[I].ThetaTargetO >= 0.0);
    Assert.IsTrue(Traj[I].ThetaTargetN >= 0.0);
    Assert.IsTrue(Traj[I].ThetaTargetO + Traj[I].ThetaTargetN <= 1.0 + 1e-12);
    Assert.IsTrue(Traj[I].ThetaWallO >= 0.0);
    Assert.IsTrue(Traj[I].ThetaWallN >= 0.0);
    Assert.IsTrue(Traj[I].ThetaWallO + Traj[I].ThetaWallN <= 1.0 + 1e-12);
    Assert.IsTrue(Traj[I].PartialPressureO2Pa >= 0.0);
    Assert.IsTrue(Traj[I].PartialPressureN2Pa >= 0.0);
  end;

  FinalState := Traj[High(Traj)];
  Assert.AreEqual(SteadyDisp.ThetaTargetO, FinalState.ThetaTargetO, 1e-3);
  Assert.AreEqual(SteadyDisp.ThetaTargetN, FinalState.ThetaTargetN, 1e-3);
  Assert.AreEqual(SteadyDisp.PartialPressureO2Pa, FinalState.PartialPressureO2Pa,
    SteadyDisp.PartialPressureO2Pa * 1e-2);
  Assert.AreEqual(SteadyDisp.PartialPressureN2Pa, FinalState.PartialPressureN2Pa,
    SteadyDisp.PartialPressureN2Pa * 1e-2);
end;

procedure TBergReactiveTests.TestCosputterSharedGasConsumption;
var
  SiMat, TiMat: TMaterialEntry;
  InputSi, InputTi: TBergInput;
  SingleInputs, PairInputs: TArray<TBergInput>;
  SingleStates, PairStates: TArray<TBergState>;
begin
  Assert.IsTrue(FLib.FindBySymbol('Si', SiMat));
  Assert.IsTrue(FLib.FindBySymbol('Ti', TiMat));

  InputSi := Default(TBergInput);
  InputSi.Target := SiMat;
  InputSi.TargetAreaMm2 := 3000.0;
  InputSi.WallAreaMm2 := 1.0e6;
  InputSi.PumpSpeedLps := 120.0;
  InputSi.IonCurrentA := 0.80;
  InputSi.GasTempK := 300.0;
  InputSi.FlowO2Sccm := 8.0;
  InputSi.AlphaTargetO2 := SiMat.Oxide.AlphaTarget;
  InputSi.AlphaWallO2 := SiMat.Oxide.AlphaWall;

  InputTi := InputSi;
  InputTi.Target := TiMat;
  InputTi.AlphaTargetO2 := TiMat.Oxide.AlphaTarget;
  InputTi.AlphaWallO2 := TiMat.Oxide.AlphaWall;

  SetLength(SingleInputs, 1);
  SingleInputs[0] := InputSi;
  SolveBergCosputterSteadyState(SingleInputs, SingleStates);
  Assert.AreEqual<Integer>(1, Length(SingleStates));
  Assert.IsTrue(SingleStates[0].ResidualNorm < 1e-6);

  SetLength(PairInputs, 2);
  PairInputs[0] := InputSi;
  PairInputs[1] := InputTi;
  SolveBergCosputterSteadyState(PairInputs, PairStates);
  Assert.AreEqual<Integer>(2, Length(PairStates));
  Assert.IsTrue(PairStates[0].ResidualNorm < 1e-6);
  Assert.IsTrue(PairStates[1].ResidualNorm < 1e-6);
  Assert.AreEqual(PairStates[0].PartialPressureO2Pa, PairStates[1].PartialPressureO2Pa, 1e-12);
  Assert.AreEqual(PairStates[0].ThetaWallO, PairStates[1].ThetaWallO, 1e-12);
  Assert.IsTrue(PairStates[0].PartialPressureO2Pa < SingleStates[0].PartialPressureO2Pa);
end;

procedure TBergReactiveTests.TestIndependentBergSCurveGasConservationAndCosputterBranch;
var
  SiMat: TMaterialEntry;
  Inp, InpDual: TBergInput;
  St, StDual: TBergState;
  CosInputs: TArray<TBergInput>;
  CosMet, CosPois: TArray<TBergState>;
  FlowTry: Integer;
  FoundBistable: Boolean;
  AtM2, AwM2, SM3s, GammaEff, Ji, FgO, NuO, ThetaTExp, ThetaWExp: Double;
  QInO, QPumpO, QTargetO, QWallO, QSumO, VScale: Double;
  QInDualO, QInDualN, QSumDualO, QSumDualN, DispRate, FgN, NuN: Double;
begin
  Assert.IsTrue(FLib.FindBySymbol('Si', SiMat));

  Inp := Default(TBergInput);
  Inp.Target := SiMat;
  Inp.TargetAreaMm2 := 3000.0;
  Inp.WallAreaMm2 := 400000.0;
  Inp.PumpSpeedLps := 120.0;
  Inp.IonCurrentA := 0.65;
  Inp.GasTempK := 300.0;
  Inp.FlowO2Sccm := 12.0;
  Inp.YieldVoltageExp := 0.5;
  Inp.AlphaTargetO2 := SiMat.Oxide.AlphaTarget;
  Inp.AlphaWallO2 := SiMat.Oxide.AlphaWall;

  St := SolveBergSteadyState(Inp, 0.5, 0.0);
  Assert.IsTrue(St.ResidualNorm < 1.0e-6);

  AtM2 := Inp.TargetAreaMm2 * 1.0e-6;
  AwM2 := Inp.WallAreaMm2 * 1.0e-6;
  SM3s := Inp.PumpSpeedLps * 1.0e-3;
  GammaEff := (1.0 - St.ThetaTargetO) * SiMat.GammaSEE + St.ThetaTargetO * SiMat.Oxide.GammaSEE;
  Assert.AreEqual(GammaEff, St.EffectiveGammaSEE, 1.0e-9);
  Ji := Inp.IonCurrentA / (E_CHARGE_C * (1.0 + GammaEff) * AtM2);
  VScale := Sqrt(Max(100.0, St.DischargeVoltageV) / 500.0);
  Assert.AreEqual((1.0 - St.ThetaTargetO) * SiMat.MetallicYieldAt500eV * VScale, St.EffectiveMetalYield, 1.0e-6);
  Assert.AreEqual(St.ThetaTargetO * SiMat.Oxide.SputterYieldAt500eV * VScale, St.EffectiveOxideYield, 1.0e-6);

  FgO := St.PartialPressureO2Pa / Sqrt(2.0 * Pi * (31.998 * AMU_KG) * KB_SI * Inp.GasTempK);
  NuO := 2.0 * SiMat.Oxide.MetalStoichX / SiMat.Oxide.ReactiveStoichY;
  ThetaTExp := (NuO * Inp.AlphaTargetO2 * FgO) /
    (NuO * Inp.AlphaTargetO2 * FgO + Ji * SiMat.Oxide.SputterYieldAt500eV * VScale);
  Assert.AreEqual(ThetaTExp, St.ThetaTargetO, 1.0e-4);

  ThetaWExp := (NuO * Inp.AlphaWallO2 * FgO * AwM2 + Ji * AtM2 * St.EffectiveOxideYield) /
    (NuO * Inp.AlphaWallO2 * FgO * AwM2 + Ji * AtM2 * (St.EffectiveMetalYield + St.EffectiveOxideYield));
  Assert.AreEqual(ThetaWExp, St.ThetaWallO, 1.0e-4);

  QInO := Inp.FlowO2Sccm * MOLECULES_PER_S_PER_SCCM;
  QPumpO := St.PartialPressureO2Pa * SM3s / (KB_SI * Inp.GasTempK);
  QTargetO := Inp.AlphaTargetO2 * FgO * (1.0 - St.ThetaTargetO) * AtM2;
  QWallO := Inp.AlphaWallO2 * FgO * (1.0 - St.ThetaWallO) * AwM2;
  QSumO := QPumpO + QTargetO + QWallO;
  Assert.AreEqual(1.0, QSumO / QInO, 1.0e-4);

  InpDual := Inp;
  InpDual.FlowO2Sccm := 8.0;
  InpDual.FlowN2Sccm := 8.0;
  InpDual.OxideOverNitrideDisplacementRate := 1.0;
  InpDual.AlphaTargetN2 := SiMat.Nitride.AlphaTarget;
  InpDual.AlphaWallN2 := SiMat.Nitride.AlphaWall;
  StDual := SolveBergSteadyState(InpDual, 0.3, 0.3);
  Assert.IsTrue(StDual.ResidualNorm < 1.0e-5);
  FgO := StDual.PartialPressureO2Pa / Sqrt(2.0 * Pi * (31.998 * AMU_KG) * KB_SI * InpDual.GasTempK);
  FgN := StDual.PartialPressureN2Pa / Sqrt(2.0 * Pi * (28.014 * AMU_KG) * KB_SI * InpDual.GasTempK);
  NuN := 2.0 * SiMat.Nitride.MetalStoichX / SiMat.Nitride.ReactiveStoichY;
  DispRate := InpDual.OxideOverNitrideDisplacementRate * NuO * InpDual.AlphaTargetO2 * FgO;
  QInDualO := InpDual.FlowO2Sccm * MOLECULES_PER_S_PER_SCCM;
  QInDualN := InpDual.FlowN2Sccm * MOLECULES_PER_S_PER_SCCM;
  QSumDualO := (StDual.PartialPressureO2Pa * SM3s / (KB_SI * InpDual.GasTempK)) +
    InpDual.AlphaTargetO2 * FgO * (1.0 - StDual.ThetaTargetO - StDual.ThetaTargetN) * AtM2 +
    (DispRate * StDual.ThetaTargetN * AtM2 / NuO) +
    InpDual.AlphaWallO2 * FgO * (1.0 - StDual.ThetaWallO - StDual.ThetaWallN) * AwM2;
  QSumDualN := (StDual.PartialPressureN2Pa * SM3s / (KB_SI * InpDual.GasTempK)) +
    InpDual.AlphaTargetN2 * FgN * (1.0 - StDual.ThetaTargetO - StDual.ThetaTargetN) * AtM2 -
    (DispRate * StDual.ThetaTargetN * AtM2 / NuN) +
    InpDual.AlphaWallN2 * FgN * (1.0 - StDual.ThetaWallO - StDual.ThetaWallN) * AwM2;
  Assert.AreEqual(1.0, QSumDualO / QInDualO, 1.0e-3);
  Assert.AreEqual(1.0, QSumDualN / QInDualN, 1.0e-3);

  SetLength(CosInputs, 2);
  CosInputs[0] := Inp;
  CosInputs[0].WallAreaMm2 := 1.0e6;
  FoundBistable := False;
  for FlowTry := 4 to 24 do
  begin
    CosInputs[0].FlowO2Sccm := Double(FlowTry);
    CosInputs[1] := CosInputs[0];
    SolveBergCosputterSteadyState(CosInputs, CosMet, 0.0, 0.0);
    SolveBergCosputterSteadyState(CosInputs, CosPois, 1.0, 0.0);
    if (CosMet[0].ThetaTargetO < 0.25) and (CosPois[0].ThetaTargetO > 0.75) then
    begin
      FoundBistable := True;
      Break;
    end;
  end;
  Assert.IsTrue(FoundBistable,
    'Cosputter solver must resolve distinct metallic and poisoned branches inside the hysteresis window');
end;

initialization
  TDUnitX.RegisterTestFixture(TBergReactiveTests);

end.
