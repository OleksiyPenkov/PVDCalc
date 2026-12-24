unit Test.TypesMaterials;

interface

uses
  System.SysUtils, System.Math, DUnitX.TestFramework,
  PVDCalc.Types, PVDCalc.Materials;

type
  [TestFixture]
  TTypesMaterialsTests = class
  public
    [Test]
    procedure TestUnitConversions;
    [Test]
    procedure TestXoshiroDeterminismAndRange;
    [Test]
    procedure TestMaterialsOxideNitrideAndB4C;
  end;

implementation

procedure TTypesMaterialsTests.TestUnitConversions;
var
  Pa, Density, VelMmUs, VelAps: Double;
  V1, V2, VCross, VNorm: TVec3;
begin
  Assert.AreEqual(125.0, NmToAngstrom(12.5), 1e-12);
  Assert.AreEqual(12.5, AngstromToNm(125.0), 1e-12);

  Pa := MTorrToPa(2.0);
  Assert.AreEqual(0.2666447, Pa, 1e-5);
  Assert.AreEqual(2.0, PaToMTorr(Pa), 1e-12);

  Assert.AreEqual(0.0, PressureToDensityMm3(0.0, 300.0), 1e-15);
  Assert.AreEqual(0.0, PressureToDensityMm3(-1.0, 300.0), 1e-15);

  Density := PressureToDensityMm3(0.2666447, 300.0);
  Assert.IsTrue(Abs(Density - 6.4375e10) / 6.4375e10 < 1e-3);

  VelMmUs := EvToVelocityMmPerUs(10.0, 28.085);
  Assert.AreEqual(10.0, VelocityMmPerUsToEv(VelMmUs, 28.085), 1e-12);

  VelAps := EvToVelocityAps(10.0, 28.085);
  Assert.AreEqual(VelMmUs * 10.0, VelAps, 1e-12);
  Assert.AreEqual(10.0, VelocityApsToEv(VelAps, 28.085), 1e-12);

  V1 := TVec3.Create(1.0, 2.0, 3.0);
  V2 := TVec3.Create(4.0, -5.0, 6.0);
  Assert.AreEqual(12.0, V1.Dot(V2), 1e-12);
  VCross := TVec3.Create(1.0, 0.0, 0.0).Cross(TVec3.Create(0.0, 1.0, 0.0));
  Assert.AreEqual(1.0, VCross.Z, 1e-12);
  VNorm := TVec3.Create(3.0, 4.0, 0.0).Normalized;
  Assert.AreEqual(0.6, VNorm.X, 1e-12);
  Assert.AreEqual(0.8, VNorm.Y, 1e-12);
  Assert.AreEqual(1.0, VNorm.Norm, 1e-12);
end;

procedure TTypesMaterialsTests.TestXoshiroDeterminismAndRange;
var
  RngA, RngB, RngJump: TXoshiro256;
  I, DiffCount: Integer;
  ValA, ValB, ValJ: Double;
begin
  RngA.Seed(123456789);
  RngB.Seed(123456789);
  RngJump.Seed(123456789);
  RngJump.Jump;

  DiffCount := 0;
  for I := 0 to 999 do
  begin
    ValA := RngA.NextDouble;
    ValB := RngB.NextDouble;
    ValJ := RngJump.NextDouble;

    Assert.AreEqual(ValA, ValB, 0.0);
    Assert.IsTrue((ValA >= 0.0) and (ValA < 1.0));
    Assert.IsTrue((ValJ >= 0.0) and (ValJ < 1.0));
    if ValA <> ValJ then
      Inc(DiffCount);
  end;

  Assert.IsTrue(DiffCount > 990);
end;

procedure TTypesMaterialsTests.TestMaterialsOxideNitrideAndB4C;
const
  PureMetals: array[0..5] of string = ('Al', 'W', 'Ru', 'Mo', 'Cu', 'B');
var
  Lib: TMaterialLibrary;
  Mat: TMaterialEntry;
  Symbols: TArray<string>;
  I: Integer;
begin
  Lib := TMaterialLibrary.Create;
  try
    Lib.LoadFromFile(ResolveDataFilePath('materials.json'));

    Symbols := Lib.ListSymbols;
    Assert.AreEqual<Integer>(14, Length(Symbols));

    Assert.IsTrue(Lib.FindBySymbol('Ar', Mat));
    Assert.IsTrue(Mat.IsGas);
    Assert.AreEqual(18, Mat.AtomicNumberZ);

    Assert.IsTrue(Lib.FindBySymbol('O2', Mat));
    Assert.IsTrue(Mat.IsGas);

    Assert.IsTrue(Lib.FindBySymbol('N2', Mat));
    Assert.IsTrue(Mat.IsGas);

    Assert.IsTrue(Lib.FindBySymbol('Si', Mat));
    Assert.IsFalse(Mat.IsGas);
    Assert.IsFalse(Mat.IsCompoundTarget);
    Assert.AreEqual(14, Mat.AtomicNumberZ);
    Assert.AreEqual(28.085, Mat.MassAmu, 1e-6);
    Assert.AreEqual(2.33, Mat.DensityGcm3, 1e-6);
    Assert.AreEqual(4.70, Mat.SurfaceBindingEv, 1e-6);
    Assert.AreEqual(0.50, Mat.MetallicYieldAt500eV, 1e-6);
    Assert.AreEqual(0.07, Mat.GammaSEE, 1e-6);
    Assert.AreEqual(800.0, Mat.MetallicVoltageV, 1e-6);
    Assert.AreEqual<string>('SiO2', Mat.Oxide.Formula);
    Assert.AreEqual(1.0, Mat.Oxide.MetalStoichX, 1e-12);
    Assert.AreEqual(2.0, Mat.Oxide.ReactiveStoichY, 1e-12);
    Assert.AreEqual(2.20, Mat.Oxide.DensityGcm3, 1e-6);
    Assert.AreEqual(385.0, Mat.Oxide.DischargeVoltageV, 1e-6);
    Assert.AreEqual<string>('O-', Mat.Oxide.NegIonSpecies);
    Assert.AreEqual(0.03, Mat.Oxide.NegIonYield, 1e-6);
    Assert.AreEqual<string>('Si3N4', Mat.Nitride.Formula);
    Assert.AreEqual(3.0, Mat.Nitride.MetalStoichX, 1e-12);
    Assert.AreEqual(4.0, Mat.Nitride.ReactiveStoichY, 1e-12);
    Assert.AreEqual(3.17, Mat.Nitride.DensityGcm3, 1e-6);
    Assert.AreEqual(460.0, Mat.Nitride.DischargeVoltageV, 1e-6);
    Assert.AreEqual<string>('none', Mat.Nitride.NegIonSpecies);
    Assert.AreEqual(0.0, Mat.Nitride.NegIonYield, 1e-12);

    Assert.IsTrue(Lib.FindBySymbol('Ti', Mat));
    Assert.AreEqual(22, Mat.AtomicNumberZ);
    Assert.AreEqual<string>('TiO2', Mat.Oxide.Formula);
    Assert.AreEqual(1.0, Mat.Oxide.MetalStoichX, 1e-12);
    Assert.AreEqual(2.0, Mat.Oxide.ReactiveStoichY, 1e-12);
    Assert.AreEqual<string>('O-', Mat.Oxide.NegIonSpecies);
    Assert.AreEqual<string>('TiN', Mat.Nitride.Formula);
    Assert.AreEqual(1.0, Mat.Nitride.MetalStoichX, 1e-12);
    Assert.AreEqual(1.0, Mat.Nitride.ReactiveStoichY, 1e-12);
    Assert.AreEqual(5.40, Mat.Nitride.DensityGcm3, 1e-6);
    Assert.AreEqual(6.5, Mat.Nitride.SurfaceBindingEv, 1e-6);
    Assert.AreEqual(0.18, Mat.Nitride.SputterYieldAt500eV, 1e-6);
    Assert.AreEqual(480.0, Mat.Nitride.DischargeVoltageV, 1e-6);
    Assert.AreEqual<string>('none', Mat.Nitride.NegIonSpecies);
    Assert.AreEqual(0.0, Mat.Nitride.NegIonYield, 1e-12);

    Assert.IsTrue(Lib.FindBySymbol('B4C', Mat));
    Assert.IsTrue(Mat.IsCompoundTarget);
    Assert.AreEqual(1.0, CompoundDepositingMetalFraction(Mat), 1e-12);
    Assert.AreEqual<Integer>(2, Length(Mat.Components));
    Assert.AreEqual<string>('B', Mat.Components[0].Symbol);
    Assert.AreEqual(5, Mat.Components[0].AtomicNumberZ);
    Assert.AreEqual(10.811, Mat.Components[0].MassAmu, 1e-6);
    Assert.AreEqual(0.8, Mat.Components[0].Fraction, 1e-12);
    Assert.AreEqual(5.73, Mat.Components[0].SurfaceBindingEv, 1e-6);
    Assert.AreEqual<string>('C', Mat.Components[1].Symbol);
    Assert.AreEqual(6, Mat.Components[1].AtomicNumberZ);
    Assert.AreEqual(12.011, Mat.Components[1].MassAmu, 1e-6);
    Assert.AreEqual(0.2, Mat.Components[1].Fraction, 1e-12);
    Assert.AreEqual(7.37, Mat.Components[1].SurfaceBindingEv, 1e-6);
    Assert.AreEqual<string>('CN-', Mat.Nitride.NegIonSpecies);
    Assert.AreEqual(0.015, Mat.Nitride.NegIonYield, 1e-6);

    Assert.IsTrue(Lib.FindBySymbol('Si3N4', Mat));
    Assert.IsFalse(Mat.IsGas);
    Assert.IsTrue(Mat.IsCompoundTarget);
    Assert.AreEqual(10, Mat.AtomicNumberZ);
    Assert.AreEqual(20.0404, Mat.MassAmu, 1e-4);
    Assert.AreEqual(3.17, Mat.DensityGcm3, 1e-6);
    Assert.AreEqual(6.20, Mat.SurfaceBindingEv, 1e-6);
    Assert.AreEqual(0.373333, Mat.MetallicYieldAt500eV, 1e-5);
    Assert.AreEqual(0.18, Mat.GammaSEE, 1e-6);
    Assert.AreEqual(460.0, Mat.MetallicVoltageV, 1e-6);
    Assert.AreEqual<Integer>(2, Length(Mat.Components));
    Assert.AreEqual<string>('Si', Mat.Components[0].Symbol);
    Assert.AreEqual(14, Mat.Components[0].AtomicNumberZ);
    Assert.AreEqual(3.0 / 7.0, Mat.Components[0].Fraction, 1e-6);
    Assert.AreEqual<string>('N', Mat.Components[1].Symbol);
    Assert.AreEqual(7, Mat.Components[1].AtomicNumberZ);
    Assert.AreEqual(4.0 / 7.0, Mat.Components[1].Fraction, 1e-6);
    Assert.AreEqual(3.0 / 7.0, CompoundDepositingMetalFraction(Mat), 1e-6);
    Assert.AreEqual<string>('SiO2', Mat.Oxide.Formula);
    Assert.AreEqual<string>('', Mat.Nitride.Formula);

    Assert.IsTrue(Lib.FindBySymbol('C', Mat));
    Assert.AreEqual<string>('CN-', Mat.Nitride.NegIonSpecies);
    Assert.AreEqual(0.02, Mat.Nitride.NegIonYield, 1e-6);

    for I := Low(PureMetals) to High(PureMetals) do
    begin
      Assert.IsTrue(Lib.FindBySymbol(PureMetals[I], Mat));
      Assert.AreEqual<string>('O-', Mat.Oxide.NegIonSpecies);
      Assert.AreEqual<string>('none', Mat.Nitride.NegIonSpecies);
      Assert.AreEqual(0.0, Mat.Nitride.NegIonYield, 1e-12);
    end;

    Assert.IsFalse(Lib.FindBySymbol('UnknownElementXYZ', Mat));
  finally
    Lib.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTypesMaterialsTests);

end.
