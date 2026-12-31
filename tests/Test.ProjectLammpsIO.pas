unit Test.ProjectLammpsIO;

interface

uses
  System.SysUtils, System.Classes, System.IOUtils, System.Math, System.JSON,
  System.Generics.Collections, System.Generics.Defaults,
  DUnitX.TestFramework,
  PVDCalc.Types,
  PVDCalc.Geometry,
  PVDCalc.TransportMC,
  PVDCalc.SheathBipolar,
  PVDCalc.ProjectIO,
  PVDCalc.LammpsExport;

type
  [TestFixture]
  TProjectLammpsIOTests = class
  private
    function MakeSyntheticSiO2N2Transport(out AExpectedMeanE, AExpectedMeanThetaDeg,
      AExpectedMeanPhiDeg: Double): TTransportResult;
    function MakeMolecularRow(const ASpecies: string; AMassAmu, AEnergyEv,
      AThetaDeg, APhiDeg: Double): TLammpsImpactRow;
    function SumProbColumnFromEadFile(const AFilePath: string;
      AExpectedColumns: Integer): Double;
    procedure ParseLeditHeaders(const AFilePath: string;
      out ACmdKeys, ACmdVals, AEmbKeys, AEmbVals: TArray<string>);
  public
    [Test]
    procedure TestPvdxRoundTripAndValidation;
    [Test]
    procedure TestV6LammpsBundleAndLEditSync;
    [Test]
    procedure TestMolecularImpactMassWeightedSplit;
    [Test]
    procedure TestMultiKindSpeciesEadFilenameDisambiguation;
    [Test]
    procedure TestPostSheathStressProxiesAndLargeSeedClamping;
    [Test]
    procedure TestLammpsThermostatMassGuardAbsoluteVelocityAndNanReject;
  end;

implementation

function TProjectLammpsIOTests.MakeSyntheticSiO2N2Transport(
  out AExpectedMeanE, AExpectedMeanThetaDeg, AExpectedMeanPhiDeg: Double): TTransportResult;
const
  NE = 64;
  NT = 32;
  NP = 36;
  EMIN = 0.01;
  EMAX = 1000.0;
  SPEC_NAMES: array[0..4] of string = ('Si', 'O-', 'Ar_refl', 'O2+', 'N2+');
  SPEC_KINDS: array[0..4] of TSpeciesKind = (
    skTargetNeutral, skNegativeIon, skReflectedGas, skPositiveIon, skPositiveIon
  );
  SPEC_MASSES: array[0..4] of Double = (28.085, 15.999, 39.948, 31.998, 28.014);
  SPEC_CHARGES: array[0..4] of ShortInt = (0, -1, 0, 1, 1);
  SPEC_FLUXES: array[0..4] of Double = (1.2e14, 1.8e13, 2.5e13, 3.0e13, 2.2e13);
  SPEC_PEAK_E: array[0..4] of Double = (8.0, 220.0, 45.0, 90.0, 110.0);
  SPEC_PEAK_T_DEG: array[0..4] of Double = (32.0, 10.0, 28.0, 5.0, 6.0);
  SPEC_PEAK_P_DEG: array[0..4] of Double = (40.0, 55.0, 35.0, 50.0, 45.0);
var
  Probe: TProbeEad3D;
  I, S, IE, IT, IP, BinIdx: Integer;
  ECenter, TCenterDeg, PCenterDeg: Double;
  WE, WT, WP, W, SpecSumW, SpecSumE, SpecSumT, Scale: Double;
  GrandFlux, GrandE, GrandT, GrandP: Double;
begin
  Result := Default(TTransportResult);
  Result.GridNx := 4;
  Result.GridNy := 4;
  SetLength(Result.DepEnergyPerAtomEv, 16);
  SetLength(Result.PeeningMomentumPStar, 16);
  for I := 0 to 15 do
  begin
    Result.DepEnergyPerAtomEv[I] := 62.5;
    Result.PeeningMomentumPStar[I] := 14.2;
  end;

  Probe := Default(TProbeEad3D);
  Probe.Name := 'center';
  Probe.XMm := 0.0;
  Probe.YMm := 0.0;
  Probe.RadiusMm := 3.0;
  Probe.NumEnergyBins := NE;
  Probe.NumPolarBins := NT;
  Probe.NumAzimuthBins := NP;

  SetLength(Probe.EnergyEdgesEv, NE + 1);
  Probe.EnergyEdgesEv[0] := 0.0;
  for I := 1 to NE do
    Probe.EnergyEdgesEv[I] := EMIN * Power(EMAX / EMIN, (I - 1) / (NE - 1));

  SetLength(Probe.PolarEdgesRad, NT + 1);
  for I := 0 to NT do
    Probe.PolarEdgesRad[I] := (0.5 * Pi) * (I / NT);

  SetLength(Probe.AzimuthEdgesRad, NP + 1);
  for I := 0 to NP do
    Probe.AzimuthEdgesRad[I] := -Pi + (2.0 * Pi) * (I / NP);

  SetLength(Probe.Species, Length(SPEC_NAMES));
  GrandFlux := 0.0;
  GrandE := 0.0;
  GrandT := 0.0;
  GrandP := 0.0;

  for S := 0 to High(SPEC_NAMES) do
  begin
    Probe.Species[S].SpeciesName := SPEC_NAMES[S];
    Probe.Species[S].Kind := SPEC_KINDS[S];
    Probe.Species[S].MassAmu := SPEC_MASSES[S];
    Probe.Species[S].ChargeSign := SPEC_CHARGES[S];
    Probe.Species[S].FluxMm2S := SPEC_FLUXES[S];
    SetLength(Probe.Species[S].Counts3D, NE * NT * NP);

    SpecSumW := 0.0;
    for IE := 0 to NE - 1 do
    begin
      ECenter := 0.5 * (Probe.EnergyEdgesEv[IE] + Probe.EnergyEdgesEv[IE + 1]);
      if ECenter <= 0.0 then
        Continue;
      WE := Exp(-0.5 * Sqr((Ln(ECenter) - Ln(SPEC_PEAK_E[S])) / 0.45));
      if WE < 1.0e-5 then
        Continue;
      for IT := 0 to NT - 1 do
      begin
        TCenterDeg := RadToDeg(0.5 * (Probe.PolarEdgesRad[IT] + Probe.PolarEdgesRad[IT + 1]));
        WT := Exp(-0.5 * Sqr((TCenterDeg - SPEC_PEAK_T_DEG[S]) / 12.0));
        if WT < 1.0e-5 then
          Continue;
        for IP := 0 to NP - 1 do
        begin
          PCenterDeg := RadToDeg(0.5 * (Probe.AzimuthEdgesRad[IP] + Probe.AzimuthEdgesRad[IP + 1]));
          WP := Exp(-0.5 * Sqr((PCenterDeg - SPEC_PEAK_P_DEG[S]) / 30.0));
          if WP < 1.0e-5 then
            Continue;
          W := WE * WT * WP;
          BinIdx := (IE * NT + IT) * NP + IP;
          Probe.Species[S].Counts3D[BinIdx] := W;
          SpecSumW := SpecSumW + W;
        end;
      end;
    end;

    Scale := SPEC_FLUXES[S] / SpecSumW;
    SpecSumE := 0.0;
    SpecSumT := 0.0;
    for IE := 0 to NE - 1 do
    begin
      ECenter := 0.5 * (Probe.EnergyEdgesEv[IE] + Probe.EnergyEdgesEv[IE + 1]);
      for IT := 0 to NT - 1 do
      begin
        TCenterDeg := RadToDeg(0.5 * (Probe.PolarEdgesRad[IT] + Probe.PolarEdgesRad[IT + 1]));
        for IP := 0 to NP - 1 do
        begin
          PCenterDeg := RadToDeg(0.5 * (Probe.AzimuthEdgesRad[IP] + Probe.AzimuthEdgesRad[IP + 1]));
          BinIdx := (IE * NT + IT) * NP + IP;
          W := Probe.Species[S].Counts3D[BinIdx] * Scale;
          Probe.Species[S].Counts3D[BinIdx] := W;
          if W > 0.0 then
          begin
            SpecSumE := SpecSumE + W * ECenter;
            SpecSumT := SpecSumT + W * DegToRad(TCenterDeg);
            GrandFlux := GrandFlux + W;
            GrandE := GrandE + W * ECenter;
            GrandT := GrandT + W * TCenterDeg;
            GrandP := GrandP + W * PCenterDeg;
          end;
        end;
      end;
    end;
    Probe.Species[S].MeanEnergyEv := SpecSumE / SPEC_FLUXES[S];
    Probe.Species[S].MeanPolarRad := SpecSumT / SPEC_FLUXES[S];
  end;

  SetLength(Result.Probe3DEad, 1);
  Result.Probe3DEad[0] := Probe;

  AExpectedMeanE := GrandE / GrandFlux;
  AExpectedMeanThetaDeg := GrandT / GrandFlux;
  AExpectedMeanPhiDeg := GrandP / GrandFlux;
end;

function TProjectLammpsIOTests.MakeMolecularRow(const ASpecies: string;
  AMassAmu, AEnergyEv, AThetaDeg, APhiDeg: Double): TLammpsImpactRow;
var
  VelAps, ThetaRad, PhiRad: Double;
begin
  Result := Default(TLammpsImpactRow);
  Result.Index := 1;
  Result.SpeciesName := ASpecies;
  Result.SpeciesTypeId := 1;
  Result.MassAmu := AMassAmu;
  Result.EnergyEv := AEnergyEv;
  Result.ThetaDeg := AThetaDeg;
  Result.PhiDeg := APhiDeg;
  VelAps := EvToVelocityAps(AEnergyEv, AMassAmu);
  ThetaRad := DegToRad(AThetaDeg);
  PhiRad := DegToRad(APhiDeg);
  Result.VxAps := VelAps * Sin(ThetaRad) * Cos(PhiRad);
  Result.VyAps := VelAps * Sin(ThetaRad) * Sin(PhiRad);
  Result.VzAps := -VelAps * Cos(ThetaRad);
end;

function TProjectLammpsIOTests.SumProbColumnFromEadFile(const AFilePath: string;
  AExpectedColumns: Integer): Double;
var
  Lines: TArray<string>;
  Line: string;
  Parts: TArray<string>;
  InvFS: TFormatSettings;
  DataRows: Integer;
begin
  InvFS := TFormatSettings.Invariant;
  Result := 0.0;
  DataRows := 0;
  Lines := TFile.ReadAllLines(AFilePath, TEncoding.UTF8);
  for Line in Lines do
  begin
    if (Trim(Line) = '') or Line.StartsWith('#') then
      Continue;
    Parts := Trim(Line).Split([' ', #9], TStringSplitOptions.ExcludeEmpty);
    Assert.AreEqual<Integer>(AExpectedColumns, Length(Parts),
      Format('Unexpected column count in %s: %s', [AFilePath, Line]));
    Result := Result + StrToFloat(Parts[AExpectedColumns - 1], InvFS);
    Inc(DataRows);
  end;
  Assert.IsTrue(DataRows > 0, 'EAD file has zero data rows: ' + AFilePath);
end;

procedure TProjectLammpsIOTests.ParseLeditHeaders(const AFilePath: string;
  out ACmdKeys, ACmdVals, AEmbKeys, AEmbVals: TArray<string>);
var
  Lines: TArray<string>;
  CmdK, CmdV, EmbK, EmbV: TList<string>;
  I, ColonPos, SpPos: Integer;
  S, Rest, VarName, VarVal: string;
  InEmbBlock: Boolean;
begin
  Lines := TFile.ReadAllLines(AFilePath, TEncoding.UTF8);
  CmdK := TList<string>.Create;
  CmdV := TList<string>.Create;
  EmbK := TList<string>.Create;
  EmbV := TList<string>.Create;
  try
    I := 0;
    while (I < Length(Lines)) and Lines[I].StartsWith('## ') do
    begin
      S := Copy(Lines[I], 4, MaxInt);
      ColonPos := Pos(':', S);
      Assert.IsTrue(ColonPos > 1, 'Malformed ## header line: ' + Lines[I]);
      CmdK.Add(Copy(S, 1, ColonPos - 1));
      CmdV.Add(Copy(S, ColonPos + 1, MaxInt));
      Inc(I);
    end;

    InEmbBlock := False;
    while I < Length(Lines) do
    begin
      S := Trim(Lines[I]);
      if S = '#var--->' then
      begin
        InEmbBlock := True;
        Inc(I);
        Continue;
      end;
      if InEmbBlock then
      begin
        if S = '#<---var' then
          Break;
        Assert.IsTrue(S.StartsWith('variable '), 'Expected variable statement inside #var---> block: ' + S);
        Rest := Copy(S, 10, MaxInt);
        SpPos := Pos(' ', Rest);
        Assert.IsTrue(SpPos > 1, 'Malformed variable line: ' + S);
        VarName := Copy(Rest, 1, SpPos - 1);
        Rest := Trim(Copy(Rest, SpPos + 1, MaxInt));
        Assert.IsTrue(Rest.StartsWith('equal '), 'Expected equal keyword in variable line: ' + S);
        VarVal := Trim(Copy(Rest, 7, MaxInt));
        EmbK.Add(VarName);
        EmbV.Add(VarVal);
      end;
      Inc(I);
    end;

    ACmdKeys := CmdK.ToArray;
    ACmdVals := CmdV.ToArray;
    AEmbKeys := EmbK.ToArray;
    AEmbVals := EmbV.ToArray;
  finally
    EmbV.Free;
    EmbK.Free;
    CmdV.Free;
    CmdK.Free;
  end;
end;

procedure TProjectLammpsIOTests.TestPvdxRoundTripAndValidation;
var
  DefaultPath, TempPath: string;
  Proj, Reloaded, BadProj: TPvdProject;
  Errors: TArray<string>;
  HasNotImplError: Boolean;
  I: Integer;
begin
  DefaultPath := ResolveDataFilePath('default_ads.pvdx');
  Assert.IsTrue(TFile.Exists(DefaultPath), 'Missing default_ads.pvdx at ' + DefaultPath);

  Proj := LoadProjectFromFile(DefaultPath);
  Assert.IsTrue(ValidateProject(Proj, Errors), 'Default ADS preset failed validation');
  Assert.AreEqual<Integer>(0, Length(Errors));

  Assert.AreEqual(PVDX_SCHEMA_VERSION, Proj.SchemaVersion);
  Assert.AreEqual<Integer>(1, Length(Proj.Sources));
  Assert.AreEqual('Si', Proj.Sources[0].MaterialSymbol);
  Assert.AreEqual(50.8, Proj.Sources[0].Pose.TargetRadiusMm, 1.0e-9);
  Assert.AreEqual(100.0, Proj.Sources[0].Pose.LiftZMm, 1.0e-9);
  Assert.AreEqual(30.0, Proj.Sources[0].RacetrackR0Mm, 1.0e-9);
  Assert.AreEqual(7.0, Proj.Sources[0].RacetrackSigmaRMm, 1.0e-9);
  Assert.IsTrue(Proj.Chamber.BladeEnabled);
  Assert.AreEqual(0.3, Proj.Chamber.BladeGapZMm, 1.0e-9);
  Assert.AreEqual(20.0, Proj.Substrate.WidthXMm, 1.0e-9);
  Assert.AreEqual(36.0, Proj.Substrate.WidthYMm, 1.0e-9);
  Assert.AreEqual(0.5, Proj.Substrate.ThicknessMm, 1.0e-9);
  Assert.IsTrue(Proj.Substrate.IsInsulating);
  Assert.AreEqual<Integer>(1, Length(Proj.MdProbes));
  Assert.IsTrue(Length(Proj.BladeTrajectory.BladePosXMm) >= 2);
  Assert.AreEqual(15.0,
    Abs(Proj.BladeTrajectory.BladePosXMm[High(Proj.BladeTrajectory.BladePosXMm)] -
        Proj.BladeTrajectory.BladePosXMm[0]),
    1.0e-9);

  Proj.Chamber.WallAreaMm2 := 412345.5;
  Proj.Chamber.HolderAreaMm2 := 2750.25;
  Proj.Substrate.HolderAreaMm2 := 2750.25;
  Proj.Gas.PressureO2MTorr := 0.65;
  Proj.Gas.PressureN2MTorr := 0.35;
  Proj.Gas.FlowO2Sccm := 6.2;
  Proj.Gas.FlowN2Sccm := 4.8;
  Proj.Substrate.BiasMode := bmPulsedDC;
  Proj.Substrate.BiasV := -85.0;
  Proj.Substrate.BiasOffV := 20.0;
  Proj.Substrate.BiasFreqKHz := 50.0;
  Proj.Substrate.BiasDuty := 0.65;
  SetLength(Proj.MdProbes, 2);
  Proj.MdProbes[1].Name := 'edge_x';
  Proj.MdProbes[1].XMm := 6.5;
  Proj.MdProbes[1].YMm := -2.0;
  Proj.MdProbes[1].RadiusMm := 2.5;
  Proj.Simulation.Seed := UInt64(9876543210);
  Proj.Simulation.SplitMolecularImpacts := False;

  TempPath := TPath.Combine(TPath.GetTempPath,
    Format('pvdcalc_roundtrip_%s.pvdx', [TGUID.NewGuid.ToString]));
  try
    SaveProjectToFile(Proj, TempPath);
    Assert.IsTrue(TFile.Exists(TempPath));
    Reloaded := LoadProjectFromFile(TempPath);

    Assert.AreEqual(Proj.SchemaVersion, Reloaded.SchemaVersion);
    Assert.AreEqual(Proj.Name, Reloaded.Name);
    Assert.AreEqual(Proj.Chamber.ChamberRadiusMm, Reloaded.Chamber.ChamberRadiusMm, 1.0e-9);
    Assert.AreEqual(Proj.Chamber.WallAreaMm2, Reloaded.Chamber.WallAreaMm2, 1.0e-9);
    Assert.AreEqual(Proj.Chamber.HolderAreaMm2, Reloaded.Chamber.HolderAreaMm2, 1.0e-9);
    Assert.AreEqual(Proj.Chamber.BladeGapZMm, Reloaded.Chamber.BladeGapZMm, 1.0e-9);
    Assert.AreEqual(Ord(Proj.SourceMode), Ord(Reloaded.SourceMode));
    Assert.AreEqual(Length(Proj.Sources), Length(Reloaded.Sources));
    Assert.AreEqual(Proj.Sources[0].Name, Reloaded.Sources[0].Name);
    Assert.AreEqual(Proj.Sources[0].IonCurrentA, Reloaded.Sources[0].IonCurrentA, 1.0e-9);
    Assert.AreEqual(Proj.Gas.PressureO2MTorr, Reloaded.Gas.PressureO2MTorr, 1.0e-9);
    Assert.AreEqual(Proj.Gas.PressureN2MTorr, Reloaded.Gas.PressureN2MTorr, 1.0e-9);
    Assert.AreEqual(Proj.Gas.FlowO2Sccm, Reloaded.Gas.FlowO2Sccm, 1.0e-9);
    Assert.AreEqual(Proj.Gas.FlowN2Sccm, Reloaded.Gas.FlowN2Sccm, 1.0e-9);
    Assert.AreEqual(Proj.Reactive.Enabled, Reloaded.Reactive.Enabled);
    Assert.AreEqual(Proj.Reactive.AlphaTargetO2, Reloaded.Reactive.AlphaTargetO2, 1.0e-9);
    Assert.AreEqual(Proj.Substrate.HolderAreaMm2, Reloaded.Substrate.HolderAreaMm2, 1.0e-9);
    Assert.AreEqual(Ord(Proj.Substrate.BiasMode), Ord(Reloaded.Substrate.BiasMode));
    Assert.AreEqual(Proj.Substrate.BiasV, Reloaded.Substrate.BiasV, 1.0e-9);
    Assert.AreEqual(Proj.Substrate.BiasOffV, Reloaded.Substrate.BiasOffV, 1.0e-9);
    Assert.AreEqual(Proj.Substrate.BiasFreqKHz, Reloaded.Substrate.BiasFreqKHz, 1.0e-9);
    Assert.AreEqual(Proj.Substrate.BiasDuty, Reloaded.Substrate.BiasDuty, 1.0e-9);
    Assert.AreEqual(Proj.Plasma.Vp0V, Reloaded.Plasma.Vp0V, 1.0e-9);
    Assert.AreEqual<Integer>(2, Length(Reloaded.MdProbes));
    Assert.AreEqual('edge_x', Reloaded.MdProbes[1].Name);
    Assert.AreEqual(6.5, Reloaded.MdProbes[1].XMm, 1.0e-9);
    Assert.AreEqual(Length(Proj.BladeTrajectory.TimesSec), Length(Reloaded.BladeTrajectory.TimesSec));
    Assert.AreEqual(Proj.BladeTrajectory.BladePosXMm[1], Reloaded.BladeTrajectory.BladePosXMm[1], 1.0e-9);
    Assert.AreEqual(Proj.Simulation.Seed, Reloaded.Simulation.Seed);
    Assert.AreEqual(Proj.Simulation.SplitMolecularImpacts, Reloaded.Simulation.SplitMolecularImpacts);
  finally
    if TFile.Exists(TempPath) then
      TFile.Delete(TempPath);
  end;

  BadProj := CreateDefaultAdsProject;
  BadProj.Sources[0].Kind := pskEvaporator;
  BadProj.Sources[0].Pose.Kind := pskEvaporator;
  Assert.IsFalse(ValidateProject(BadProj, Errors));
  HasNotImplError := False;
  for I := 0 to High(Errors) do
    if Pos('source_kind_not_implemented', Errors[I]) > 0 then
      HasNotImplError := True;
  Assert.IsTrue(HasNotImplError, 'Expected source_kind_not_implemented error for evaporator source');

  BadProj := CreateDefaultAdsProject;
  BadProj.Chamber.BladeEnabled := True;
  BadProj.Substrate.Motion := smRotate;
  Assert.IsFalse(ValidateProject(BadProj, Errors));
  Assert.IsTrue(Length(Errors) > 0, 'Expected LVF interlock error for BladeEnabled + smRotate');

  BadProj := CreateDefaultAdsProject;
  BadProj.Chamber.ChamberRadiusMm := 0.0;
  BadProj.Chamber.WallAreaMm2 := -10.0;
  BadProj.Substrate.HolderAreaMm2 := 0.0;
  BadProj.Simulation.GridNx := 0;
  BadProj.Simulation.NumParticles := 0;
  BadProj.Substrate.BiasDuty := 1.2;
  Assert.IsFalse(ValidateProject(BadProj, Errors));
  Assert.IsTrue(Length(Errors) >= 5);

  BadProj := CreateDefaultAdsProject;
  BadProj.Gas.GasTempK := NaN;
  Assert.IsFalse(ValidateProject(BadProj, Errors), 'NaN gas_temp_K must be rejected');

  BadProj := CreateDefaultAdsProject;
  BadProj.Chamber.ChamberRadiusMm := Infinity;
  Assert.IsFalse(ValidateProject(BadProj, Errors), 'Infinite chamber_radius_mm must be rejected');

  BadProj := CreateDefaultAdsProject;
  BadProj.Substrate.IsInsulating := True;
  BadProj.Substrate.ThicknessMm := 0.0;
  Assert.IsFalse(ValidateProject(BadProj, Errors), 'Insulating substrate with thickness_mm=0 must be rejected');

  BadProj := CreateDefaultAdsProject;
  BadProj.Substrate.IsInsulating := True;
  BadProj.Substrate.EpsilonR := 0.0;
  Assert.IsFalse(ValidateProject(BadProj, Errors), 'Insulating substrate with epsilon_r=0 must be rejected');

  BadProj := CreateDefaultAdsProject;
  BadProj.Sources[0].UseImportedBField := False;
  BadProj.Sources[0].RacetrackSigmaRMm := 0.0;
  Assert.IsFalse(ValidateProject(BadProj, Errors), 'RacetrackSigmaRMm=0 without imported B-field must be rejected');

  BadProj := CreateDefaultAdsProject;
  BadProj.Sources[0].UseImportedBField := True;
  BadProj.Sources[0].BFieldCsvPath := '';
  Assert.IsFalse(ValidateProject(BadProj, Errors), 'Empty BFieldCsvPath with UseImportedBField=True must be rejected');

  BadProj := CreateDefaultAdsProject;
  BadProj.Simulation.ChiMinDeg := 180.0;
  Assert.IsFalse(ValidateProject(BadProj, Errors), 'ChiMinDeg >= 180 must be rejected');

  BadProj := CreateDefaultAdsProject;
  BadProj.Simulation.DepositionTimeSec := -1.0;
  Assert.IsFalse(ValidateProject(BadProj, Errors), 'Negative DepositionTimeSec must be rejected');

  BadProj := CreateDefaultAdsProject;
  BadProj.Chamber.BladeEnabled := True;
  BadProj.BladeTrajectory.TimesSec := [0.0, 10.0];
  BadProj.BladeTrajectory.BladePosXMm := [-5.0];
  Assert.IsFalse(ValidateProject(BadProj, Errors), 'Mismatched BladeTrajectory lengths must be rejected');

  BadProj := CreateDefaultAdsProject;
  BadProj.Chamber.BladeEnabled := True;
  BadProj.BladeTrajectory.TimesSec := [10.0, 5.0];
  BadProj.BladeTrajectory.BladePosXMm := [-5.0, 5.0];
  Assert.IsFalse(ValidateProject(BadProj, Errors), 'Decreasing BladeTrajectory TimesSec must be rejected');
end;

procedure TProjectLammpsIOTests.TestV6LammpsBundleAndLEditSync;
var
  Proj: TPvdProject;
  Transport: TTransportResult;
  SheathIn: TSheathInput;
  SheathRes: TSheathResult;
  SummaryUnsplit, SummarySplit: TLammpsExportSummary;
  OutDirUnsplit, OutDirSplit: string;
  ExpMeanE, ExpMeanTheta, ExpMeanPhi: Double;
  I, RowCount, TypeId, MaxTypeId: Integer;
  ProbSum, SumE, SumTheta, SumPhi, MeanE, MeanTheta, MeanPhi: Double;
  Vx, Vy, Vz, MassAmu, EnergyEv, VelAps, CalcE: Double;
  Lines, Parts: TArray<string>;
  Line, ScriptText: string;
  InvFS: TFormatSettings;
  CmdKeys, CmdVals, EmbKeys, EmbVals: TArray<string>;
  JsonText: string;
  JsonVal: TJSONValue;
  JsonObj: TJSONObject;
  HasO, HasN: Boolean;
  SeenTypes: TDictionary<Integer, Boolean>;
begin
  InvFS := TFormatSettings.Invariant;
  Proj := CreateDefaultAdsProject;
  Proj.Gas.PressureN2MTorr := 0.25;
  Proj.Simulation.SplitMolecularImpacts := False;

  Transport := MakeSyntheticSiO2N2Transport(ExpMeanE, ExpMeanTheta, ExpMeanPhi);

  SheathIn := Default(TSheathInput);
  SheathIn.BiasMode := bmDC;
  SheathIn.BiasV := -80.0;
  SheathIn.HolderAreaMm2 := Proj.Substrate.HolderAreaMm2;
  SheathIn.WallAreaMm2 := Proj.Chamber.WallAreaMm2;
  SheathIn.PlasmaVp0V := Proj.Plasma.Vp0V;
  SheathIn.ElectronTempEv := Proj.Plasma.ElectronTempEv;
  SheathIn.NiScale := Proj.Plasma.NiScale;
  SheathIn.PressureArPa := MTorrToPa(Proj.Gas.PressureArMTorr);
  SheathIn.PressureO2Pa := MTorrToPa(Proj.Gas.PressureO2MTorr);
  SheathIn.PressureN2Pa := MTorrToPa(Proj.Gas.PressureN2MTorr);
  SheathIn.GasTempK := Proj.Gas.GasTempK;
  SheathIn.DischargePowerW := 250.0;
  SheathIn.LiftDMm := 100.0;
  SheathIn.TargetMassAmu := 28.085;
  SheathRes := SolveBipolarSheath(SheathIn, 1.2e14, 42);

  OutDirUnsplit := TPath.Combine(TPath.GetTempPath,
    Format('pvdcalc_v6_unsplit_%s', [TGUID.NewGuid.ToString]));
  OutDirSplit := TPath.Combine(TPath.GetTempPath,
    Format('pvdcalc_v6_split_%s', [TGUID.NewGuid.ToString]));
  try
    SummaryUnsplit := ExportLammpsBundle(OutDirUnsplit, Proj, Transport, SheathRes, 0, 10000, 42);

    Assert.IsTrue(TFile.Exists(SummaryUnsplit.SummaryJsonPath));
    Assert.IsTrue(TFile.Exists(SummaryUnsplit.ImpactsSchedulePath));
    Assert.IsTrue(TFile.Exists(SummaryUnsplit.DepositScriptPath));
    Assert.AreEqual<Integer>(5, Length(SummaryUnsplit.Ead3DFiles));
    Assert.AreEqual<Integer>(5, Length(SummaryUnsplit.Ead2DFiles));
    Assert.AreEqual<Integer>(10000, SummaryUnsplit.TotalExportedRows);

    for I := 0 to High(SummaryUnsplit.Ead3DFiles) do
    begin
      Assert.IsTrue(TFile.Exists(SummaryUnsplit.Ead3DFiles[I]));
      ProbSum := SumProbColumnFromEadFile(SummaryUnsplit.Ead3DFiles[I], 4);
      Assert.AreEqual(1.0, ProbSum, 1.0e-9,
        '3D EAD normalization failed for ' + SummaryUnsplit.Ead3DFiles[I]);
    end;

    for I := 0 to High(SummaryUnsplit.Ead2DFiles) do
    begin
      Assert.IsTrue(TFile.Exists(SummaryUnsplit.Ead2DFiles[I]));
      ProbSum := SumProbColumnFromEadFile(SummaryUnsplit.Ead2DFiles[I], 3);
      Assert.AreEqual(1.0, ProbSum, 1.0e-9,
        '2D EAD normalization failed for ' + SummaryUnsplit.Ead2DFiles[I]);
    end;

    Lines := TFile.ReadAllLines(SummaryUnsplit.ImpactsSchedulePath, TEncoding.UTF8);
    RowCount := 0;
    SumE := 0.0;
    SumTheta := 0.0;
    SumPhi := 0.0;
    for Line in Lines do
    begin
      if (Trim(Line) = '') or Line.StartsWith('#') then
        Continue;
      Parts := Trim(Line).Split([' ', #9], TStringSplitOptions.ExcludeEmpty);
      Assert.AreEqual<Integer>(10, Length(Parts));
      MassAmu := StrToFloat(Parts[3], InvFS);
      Vx := StrToFloat(Parts[4], InvFS);
      Vy := StrToFloat(Parts[5], InvFS);
      Vz := StrToFloat(Parts[6], InvFS);
      EnergyEv := StrToFloat(Parts[7], InvFS);
      Assert.IsTrue(Vz <= 0.0, 'Impact Vz must be directed downward (-Z)');
      VelAps := Sqrt(Vx * Vx + Vy * Vy + Vz * Vz);
      CalcE := VelocityApsToEv(VelAps, MassAmu);
      Assert.IsTrue(Abs(CalcE - EnergyEv) / Max(1.0e-9, EnergyEv) < 1.0e-5,
        'Velocity-energy mismatch in impacts_schedule.dat');
      SumE := SumE + EnergyEv;
      SumTheta := SumTheta + StrToFloat(Parts[8], InvFS);
      SumPhi := SumPhi + StrToFloat(Parts[9], InvFS);
      Inc(RowCount);
    end;
    Assert.AreEqual<Integer>(10000, RowCount);

    MeanE := SumE / RowCount;
    MeanTheta := SumTheta / RowCount;
    MeanPhi := SumPhi / RowCount;
    Assert.IsTrue(Abs(MeanE - ExpMeanE) / ExpMeanE < 0.01,
      Format('Sampled mean E %.4f deviates >1%% from EAD mean %.4f', [MeanE, ExpMeanE]));
    Assert.IsTrue(Abs(MeanTheta - ExpMeanTheta) / ExpMeanTheta < 0.01,
      Format('Sampled mean theta %.4f deviates >1%% from EAD mean %.4f', [MeanTheta, ExpMeanTheta]));
    Assert.IsTrue(Abs(MeanPhi - ExpMeanPhi) / Abs(ExpMeanPhi) < 0.01,
      Format('Sampled mean phi %.4f deviates >1%% from EAD mean %.4f', [MeanPhi, ExpMeanPhi]));

    ParseLeditHeaders(SummaryUnsplit.DepositScriptPath, CmdKeys, CmdVals, EmbKeys, EmbVals);
    Assert.IsTrue(Length(CmdKeys) >= 6, 'Expected at least 6 LEdit header variables');
    Assert.AreEqual(Length(CmdKeys), Length(EmbKeys), 'LEdit header count mismatch');
    for I := 0 to High(CmdKeys) do
    begin
      Assert.AreEqual(CmdKeys[I], EmbKeys[I], Format('LEdit key mismatch at %d', [I]));
      Assert.AreEqual(CmdVals[I], EmbVals[I], Format('LEdit value mismatch for %s', [CmdKeys[I]]));
      if CmdKeys[I] = 'STEPS_PER_IMPACT' then
        Assert.AreEqual('1000', CmdVals[I], 'STEPS_PER_IMPACT default must be 1000');
    end;

    ScriptText := TFile.ReadAllText(SummaryUnsplit.DepositScriptPath, TEncoding.UTF8);
    Assert.IsTrue(Pos('units metal', ScriptText) > 0);
    Assert.IsTrue(Pos('label dep_loop', ScriptText) > 0);
    Assert.IsTrue(Pos('create_atoms ${v_sp} random 1 ${v_seed} dep_region overlap 2.0 maxtry 50', ScriptText) > 0,
      'Expected overlap guard on create_atoms');
    Assert.IsTrue(Pos('fix dt_adapt all dt/reset 1 1.0e-5 0.001 0.05 units box', ScriptText) > 0,
      'Expected bounded dt_min in fix dt/reset');
    Assert.IsTrue(Pos('velocity newatom set', ScriptText) > 0);
    Assert.IsTrue(Pos('run ${STEPS_PER_IMPACT}', ScriptText) > 0);
    Assert.AreEqual<Integer>(0, Pos('next v_sp v_vx v_vy v_vz i_imp', ScriptText),
      'Must not mix file-style and loop-style variables in a single next command');
    Assert.IsTrue(Pos('next v_sp v_vx v_vy v_vz' + sLineBreak + 'next i_imp' + sLineBreak + 'jump SELF dep_loop', ScriptText) > 0,
      'Expected split next statements immediately before jump SELF dep_loop');
    Assert.IsTrue(Pos('thermo_modify lost ignore', ScriptText) > 0,
      'Expected thermo_modify lost ignore');
    Assert.IsTrue(Pos('variable v_seed format v_seed_raw %.0f', ScriptText) > 0,
      'Expected integer-formatted v_seed variable');
    Assert.IsTrue(Pos('group prior_atoms union all', ScriptText) > 0,
      'Expected prior_atoms snapshot group');
    Assert.IsTrue(Pos('group newatom subtract all prior_atoms', ScriptText) > 0,
      'Expected newatom difference group');
    Assert.AreEqual<Integer>(0, Pos(': M (', ScriptText),
      'Found unmapped generic M species type');
    Assert.AreEqual<Integer>(0, Pos(': SheathCX (', ScriptText),
      'Found unmapped SheathCX species type');

    JsonText := TFile.ReadAllText(SummaryUnsplit.SummaryJsonPath, TEncoding.UTF8);
    JsonVal := TJSONObject.ParseJSONValue(JsonText);
    try
      Assert.IsNotNull(JsonVal);
      JsonObj := JsonVal as TJSONObject;
      Assert.IsNotNull(JsonObj.GetValue('species_fluxes'));
      Assert.IsNotNull(JsonObj.GetValue('ratios'));
      Assert.IsNotNull(JsonObj.GetValue('stress_proxies'));
      Assert.IsNotNull(JsonObj.GetValue('sheath'));
      Assert.IsNotNull(JsonObj.GetValue('probe'));
    finally
      JsonVal.Free;
    end;

    Proj.Simulation.SplitMolecularImpacts := True;
    SummarySplit := ExportLammpsBundle(OutDirSplit, Proj, Transport, SheathRes, 0, 10000, 42);
    Assert.IsTrue(SummarySplit.TotalExportedRows > 10000,
      'Molecular splitting should emit additional elemental rows for O2+ and N2+');

    Lines := TFile.ReadAllLines(SummarySplit.ImpactsSchedulePath, TEncoding.UTF8);
    RowCount := 0;
    SumE := 0.0;
    HasO := False;
    HasN := False;
    MaxTypeId := 0;
    SeenTypes := TDictionary<Integer, Boolean>.Create;
    try
      for Line in Lines do
      begin
        if (Trim(Line) = '') or Line.StartsWith('#') then
          Continue;
        Parts := Trim(Line).Split([' ', #9], TStringSplitOptions.ExcludeEmpty);
        Assert.AreNotEqual('O2+', Parts[1]);
        Assert.AreNotEqual('N2+', Parts[1]);
        if Parts[1] = 'O' then
          HasO := True;
        if Parts[1] = 'N' then
          HasN := True;
        TypeId := StrToInt(Parts[2]);
        Assert.IsTrue(TypeId >= 1);
        SeenTypes.AddOrSetValue(TypeId, True);
        if TypeId > MaxTypeId then
          MaxTypeId := TypeId;
        SumE := SumE + StrToFloat(Parts[7], InvFS);
        Inc(RowCount);
      end;
      Assert.AreEqual(SummarySplit.TotalExportedRows, RowCount);
      Assert.IsTrue(HasO and HasN, 'Split schedule must contain elemental O and N atoms');
      Assert.AreEqual<Integer>(SeenTypes.Count, MaxTypeId, 'SpeciesTypeId must be contiguous 1..N_unique');
      Assert.IsTrue(Abs((SumE / 10000.0) - ExpMeanE) / ExpMeanE < 0.01,
        'Total energy per original arrival must be conserved after molecular splitting');
    finally
      SeenTypes.Free;
    end;

    ParseLeditHeaders(SummarySplit.DepositScriptPath, CmdKeys, CmdVals, EmbKeys, EmbVals);
    Assert.AreEqual(Length(CmdKeys), Length(EmbKeys));
    for I := 0 to High(CmdKeys) do
    begin
      Assert.AreEqual(CmdKeys[I], EmbKeys[I]);
      Assert.AreEqual(CmdVals[I], EmbVals[I]);
      if CmdKeys[I] = 'N_IMPACTS' then
        Assert.AreEqual(IntToStr(SummarySplit.TotalExportedRows), CmdVals[I]);
    end;
  finally
    if TDirectory.Exists(OutDirUnsplit) then
      TDirectory.Delete(OutDirUnsplit, True);
    if TDirectory.Exists(OutDirSplit) then
      TDirectory.Delete(OutDirSplit, True);
  end;
end;

procedure TProjectLammpsIOTests.TestMolecularImpactMassWeightedSplit;
var
  RowN2, RowO2, RowCN, RowSi: TLammpsImpactRow;
  Unsplit, Split: TArray<TLammpsImpactRow>;
  ExpectedEC, ExpectedEN: Double;
  PxIn, PyIn, PzIn, PxOut, PyOut, PzOut: Double;
  VelC, VelN: Double;
begin
  RowN2 := MakeMolecularRow('N2+', 28.014, 100.0, 20.0, 35.0);
  Unsplit := SplitMolecularImpactIfNeeded(RowN2, False);
  Assert.AreEqual<Integer>(1, Length(Unsplit));
  Assert.AreEqual('N2+', Unsplit[0].SpeciesName);
  Assert.AreEqual(100.0, Unsplit[0].EnergyEv, 1.0e-12);

  Split := SplitMolecularImpactIfNeeded(RowN2, True);
  Assert.AreEqual<Integer>(2, Length(Split));
  Assert.AreEqual('N', Split[0].SpeciesName);
  Assert.AreEqual('N', Split[1].SpeciesName);
  Assert.AreEqual(14.007, Split[0].MassAmu, 1.0e-12);
  Assert.AreEqual(14.007, Split[1].MassAmu, 1.0e-12);
  Assert.AreEqual(50.0, Split[0].EnergyEv, 1.0e-12);
  Assert.AreEqual(50.0, Split[1].EnergyEv, 1.0e-12);
  Assert.AreEqual(RowN2.VxAps, Split[0].VxAps, 1.0e-12);
  Assert.AreEqual(RowN2.VyAps, Split[0].VyAps, 1.0e-12);
  Assert.AreEqual(RowN2.VzAps, Split[0].VzAps, 1.0e-12);
  Assert.AreEqual(RowN2.VxAps, Split[1].VxAps, 1.0e-12);
  Assert.AreEqual(RowN2.VyAps, Split[1].VyAps, 1.0e-12);
  Assert.AreEqual(RowN2.VzAps, Split[1].VzAps, 1.0e-12);
  Assert.AreEqual(RowN2.EnergyEv, Split[0].EnergyEv + Split[1].EnergyEv, 1.0e-12);

  RowO2 := MakeMolecularRow('O2+', 31.998, 120.0, 15.0, -40.0);
  Unsplit := SplitMolecularImpactIfNeeded(RowO2, False);
  Assert.AreEqual<Integer>(1, Length(Unsplit));
  Assert.AreEqual('O2+', Unsplit[0].SpeciesName);

  Split := SplitMolecularImpactIfNeeded(RowO2, True);
  Assert.AreEqual<Integer>(2, Length(Split));
  Assert.AreEqual('O', Split[0].SpeciesName);
  Assert.AreEqual('O', Split[1].SpeciesName);
  Assert.AreEqual(15.999, Split[0].MassAmu, 1.0e-12);
  Assert.AreEqual(15.999, Split[1].MassAmu, 1.0e-12);
  Assert.AreEqual(60.0, Split[0].EnergyEv, 1.0e-12);
  Assert.AreEqual(60.0, Split[1].EnergyEv, 1.0e-12);
  Assert.AreEqual(RowO2.VxAps, Split[0].VxAps, 1.0e-12);
  Assert.AreEqual(RowO2.VyAps, Split[0].VyAps, 1.0e-12);
  Assert.AreEqual(RowO2.VzAps, Split[0].VzAps, 1.0e-12);
  Assert.AreEqual(RowO2.EnergyEv, Split[0].EnergyEv + Split[1].EnergyEv, 1.0e-12);

  RowCN := MakeMolecularRow('CN-', 26.018, 300.0, 10.0, 60.0);
  Unsplit := SplitMolecularImpactIfNeeded(RowCN, False);
  Assert.AreEqual<Integer>(1, Length(Unsplit));
  Assert.AreEqual('CN-', Unsplit[0].SpeciesName);
  Assert.AreEqual(300.0, Unsplit[0].EnergyEv, 1.0e-12);

  Split := SplitMolecularImpactIfNeeded(RowCN, True);
  Assert.AreEqual<Integer>(2, Length(Split));
  ExpectedEC := 300.0 * (12.011 / 26.018);
  ExpectedEN := 300.0 * (14.007 / 26.018);
  Assert.AreEqual('C', Split[0].SpeciesName);
  Assert.AreEqual('N', Split[1].SpeciesName);
  Assert.AreEqual(12.011, Split[0].MassAmu, 1.0e-12);
  Assert.AreEqual(14.007, Split[1].MassAmu, 1.0e-12);
  Assert.AreEqual(ExpectedEC, Split[0].EnergyEv, 1.0e-12);
  Assert.AreEqual(ExpectedEN, Split[1].EnergyEv, 1.0e-12);
  Assert.AreEqual(RowCN.VxAps, Split[0].VxAps, 1.0e-12);
  Assert.AreEqual(RowCN.VyAps, Split[0].VyAps, 1.0e-12);
  Assert.AreEqual(RowCN.VzAps, Split[0].VzAps, 1.0e-12);
  Assert.AreEqual(RowCN.VxAps, Split[1].VxAps, 1.0e-12);
  Assert.AreEqual(RowCN.VyAps, Split[1].VyAps, 1.0e-12);
  Assert.AreEqual(RowCN.VzAps, Split[1].VzAps, 1.0e-12);

  PxIn := RowCN.MassAmu * RowCN.VxAps;
  PyIn := RowCN.MassAmu * RowCN.VyAps;
  PzIn := RowCN.MassAmu * RowCN.VzAps;
  PxOut := Split[0].MassAmu * Split[0].VxAps + Split[1].MassAmu * Split[1].VxAps;
  PyOut := Split[0].MassAmu * Split[0].VyAps + Split[1].MassAmu * Split[1].VyAps;
  PzOut := Split[0].MassAmu * Split[0].VzAps + Split[1].MassAmu * Split[1].VzAps;
  Assert.IsTrue(Abs(PxIn - PxOut) / Max(1.0, Abs(PxIn)) < 1.0e-12);
  Assert.IsTrue(Abs(PyIn - PyOut) / Max(1.0, Abs(PyIn)) < 1.0e-12);
  Assert.IsTrue(Abs(PzIn - PzOut) / Max(1.0, Abs(PzIn)) < 1.0e-12);
  Assert.AreEqual(RowCN.EnergyEv, Split[0].EnergyEv + Split[1].EnergyEv, 1.0e-12);

  VelC := Sqrt(Sqr(Split[0].VxAps) + Sqr(Split[0].VyAps) + Sqr(Split[0].VzAps));
  VelN := Sqrt(Sqr(Split[1].VxAps) + Sqr(Split[1].VyAps) + Sqr(Split[1].VzAps));
  Assert.AreEqual(ExpectedEC, VelocityApsToEv(VelC, Split[0].MassAmu), 1.0e-11);
  Assert.AreEqual(ExpectedEN, VelocityApsToEv(VelN, Split[1].MassAmu), 1.0e-11);

  RowSi := MakeMolecularRow('Si', 28.085, 25.0, 25.0, 10.0);
  Split := SplitMolecularImpactIfNeeded(RowSi, True);
  Assert.AreEqual<Integer>(1, Length(Split));
  Assert.AreEqual('Si', Split[0].SpeciesName);
  Assert.AreEqual(25.0, Split[0].EnergyEv, 1.0e-12);
end;

procedure TProjectLammpsIOTests.TestMultiKindSpeciesEadFilenameDisambiguation;
const
  NE = 16;
  NT = 8;
  NP = 12;
var
  Proj: TPvdProject;
  Transport: TTransportResult;
  SheathRes: TSheathResult;
  Probe: TProbeEad3D;
  Summary: TLammpsExportSummary;
  OutDir: string;
  I, BinA, BinB, BinSi: Integer;
  Seen3D, Seen2D: TDictionary<string, Boolean>;
  ProbSum, MeanE1, MeanE2, RowE, RowP: Double;
  Lines, Parts: TArray<string>;
  Line, FileO1, FileO2: string;
  InvFS: TFormatSettings;
begin
  InvFS := TFormatSettings.Invariant;
  Proj := CreateDefaultAdsProject;
  SheathRes := Default(TSheathResult);
  Transport := Default(TTransportResult);

  Probe := Default(TProbeEad3D);
  Probe.Name := 'center';
  Probe.XMm := 0.0;
  Probe.YMm := 0.0;
  Probe.RadiusMm := 3.0;
  Probe.NumEnergyBins := NE;
  Probe.NumPolarBins := NT;
  Probe.NumAzimuthBins := NP;

  SetLength(Probe.EnergyEdgesEv, NE + 1);
  for I := 0 to NE do
    Probe.EnergyEdgesEv[I] := I * 10.0;
  SetLength(Probe.PolarEdgesRad, NT + 1);
  for I := 0 to NT do
    Probe.PolarEdgesRad[I] := (0.5 * Pi) * (I / NT);
  SetLength(Probe.AzimuthEdgesRad, NP + 1);
  for I := 0 to NP do
    Probe.AzimuthEdgesRad[I] := -Pi + (2.0 * Pi) * (I / NP);

  SetLength(Probe.Species, 3);
  Probe.Species[0].SpeciesName := 'O';
  Probe.Species[0].Kind := skTargetNeutral;
  Probe.Species[0].MassAmu := 15.999;
  Probe.Species[0].ChargeSign := 0;
  Probe.Species[0].FluxMm2S := 4.0e13;
  Probe.Species[0].MeanEnergyEv := 15.0;
  Probe.Species[0].MeanPolarRad := 0.3;
  SetLength(Probe.Species[0].Counts3D, NE * NT * NP);
  BinA := (1 * NT + 2) * NP + 3;
  Probe.Species[0].Counts3D[BinA] := 4.0e13;

  Probe.Species[1].SpeciesName := 'O';
  Probe.Species[1].Kind := skReflectedGas;
  Probe.Species[1].MassAmu := 15.999;
  Probe.Species[1].ChargeSign := 0;
  Probe.Species[1].FluxMm2S := 2.0e13;
  Probe.Species[1].MeanEnergyEv := 85.0;
  Probe.Species[1].MeanPolarRad := 0.5;
  SetLength(Probe.Species[1].Counts3D, NE * NT * NP);
  BinB := (8 * NT + 4) * NP + 6;
  Probe.Species[1].Counts3D[BinB] := 2.0e13;

  Probe.Species[2].SpeciesName := 'Si';
  Probe.Species[2].Kind := skTargetNeutral;
  Probe.Species[2].MassAmu := 28.085;
  Probe.Species[2].ChargeSign := 0;
  Probe.Species[2].FluxMm2S := 1.0e14;
  Probe.Species[2].MeanEnergyEv := 25.0;
  Probe.Species[2].MeanPolarRad := 0.4;
  SetLength(Probe.Species[2].Counts3D, NE * NT * NP);
  BinSi := (2 * NT + 3) * NP + 5;
  Probe.Species[2].Counts3D[BinSi] := 1.0e14;

  SetLength(Transport.Probe3DEad, 1);
  Transport.Probe3DEad[0] := Probe;

  OutDir := TPath.Combine(TPath.GetTempPath,
    Format('pvdcalc_multikind_%s', [TGUID.NewGuid.ToString]));
  Seen3D := TDictionary<string, Boolean>.Create(TIStringComparer.Ordinal);
  Seen2D := TDictionary<string, Boolean>.Create(TIStringComparer.Ordinal);
  try
    Summary := ExportLammpsBundle(OutDir, Proj, Transport, SheathRes, 0, 500, 77);
    Assert.AreEqual<Integer>(3, Length(Summary.Ead3DFiles));
    Assert.AreEqual<Integer>(3, Length(Summary.Ead2DFiles));

    for I := 0 to 2 do
    begin
      Assert.IsTrue(TFile.Exists(Summary.Ead3DFiles[I]));
      Assert.IsTrue(TFile.Exists(Summary.Ead2DFiles[I]));
      Assert.IsFalse(Seen3D.ContainsKey(Summary.Ead3DFiles[I]),
        'Duplicate 3D EAD path emitted: ' + Summary.Ead3DFiles[I]);
      Assert.IsFalse(Seen2D.ContainsKey(Summary.Ead2DFiles[I]),
        'Duplicate 2D EAD path emitted: ' + Summary.Ead2DFiles[I]);
      Seen3D.Add(Summary.Ead3DFiles[I], True);
      Seen2D.Add(Summary.Ead2DFiles[I], True);

      ProbSum := SumProbColumnFromEadFile(Summary.Ead3DFiles[I], 4);
      Assert.AreEqual(1.0, ProbSum, 1.0e-9);
      ProbSum := SumProbColumnFromEadFile(Summary.Ead2DFiles[I], 3);
      Assert.AreEqual(1.0, ProbSum, 1.0e-9);
    end;

    FileO1 := TPath.Combine(OutDir, 'ead3d_O_target_neutral.dat');
    FileO2 := TPath.Combine(OutDir, 'ead3d_O_reflected_gas.dat');
    Assert.IsTrue(TFile.Exists(FileO1), 'Missing disambiguated O target_neutral EAD file');
    Assert.IsTrue(TFile.Exists(FileO2), 'Missing disambiguated O reflected_gas EAD file');
    Assert.IsTrue(TFile.Exists(TPath.Combine(OutDir, 'ead3d_Si.dat')),
      'Non-colliding Si EAD filename should remain unadorned');

    MeanE1 := 0.0;
    Lines := TFile.ReadAllLines(FileO1, TEncoding.UTF8);
    for Line in Lines do
    begin
      if (Trim(Line) = '') or Line.StartsWith('#') then
        Continue;
      Parts := Trim(Line).Split([' ', #9], TStringSplitOptions.ExcludeEmpty);
      RowE := StrToFloat(Parts[0], InvFS);
      RowP := StrToFloat(Parts[3], InvFS);
      MeanE1 := MeanE1 + RowE * RowP;
    end;

    MeanE2 := 0.0;
    Lines := TFile.ReadAllLines(FileO2, TEncoding.UTF8);
    for Line in Lines do
    begin
      if (Trim(Line) = '') or Line.StartsWith('#') then
        Continue;
      Parts := Trim(Line).Split([' ', #9], TStringSplitOptions.ExcludeEmpty);
      RowE := StrToFloat(Parts[0], InvFS);
      RowP := StrToFloat(Parts[3], InvFS);
      MeanE2 := MeanE2 + RowE * RowP;
    end;

    Assert.AreEqual(15.0, MeanE1, 1.0e-9);
    Assert.AreEqual(85.0, MeanE2, 1.0e-9);
  finally
    Seen2D.Free;
    Seen3D.Free;
    if TDirectory.Exists(OutDir) then
      TDirectory.Delete(OutDir, True);
  end;
end;

procedure TProjectLammpsIOTests.TestPostSheathStressProxiesAndLargeSeedClamping;
const
  LARGE_SEED: UInt64 = 9876543210;
  NE = 64;
  NT = 32;
  NP = 36;
  EMIN = 0.01;
  EMAX = 1000.0;
var
  Proj: TPvdProject;
  TransportFloat, TransportNeg: TTransportResult;
  BaseProbe: TProbeEad3D;
  SheathIn: TSheathInput;
  SheathFloat, SheathNeg: TSheathResult;
  OutDirFloat, OutDirNeg: string;
  SummaryFloat, SummaryNeg: TLammpsExportSummary;
  JsonValFloat, JsonValNeg: TJSONValue;
  StressFloat, StressNeg, ExportNeg: TJSONObject;
  EdepFloat, PStarFloat, EdepNeg, PStarNeg: Double;
  CmdKeys, CmdVals, EmbKeys, EmbVals: TArray<string>;
  I, IE, IT, IP: Integer;
  FoundSeed: Boolean;
  ParsedSeed, ExpectedScriptSeed, JsonSeed: UInt64;
begin
  Proj := CreateDefaultAdsProject;
  Proj.Substrate.IsInsulating := False;
  Proj.Simulation.SplitMolecularImpacts := False;

  BaseProbe := Default(TProbeEad3D);
  BaseProbe.Name := 'center';
  BaseProbe.XMm := 0.0;
  BaseProbe.YMm := 0.0;
  BaseProbe.RadiusMm := 3.0;
  BaseProbe.NumEnergyBins := NE;
  BaseProbe.NumPolarBins := NT;
  BaseProbe.NumAzimuthBins := NP;
  SetLength(BaseProbe.EnergyEdgesEv, NE + 1);
  BaseProbe.EnergyEdgesEv[0] := 0.0;
  for I := 1 to NE do
    BaseProbe.EnergyEdgesEv[I] := EMIN * Power(EMAX / EMIN, (I - 1) / (NE - 1));
  SetLength(BaseProbe.PolarEdgesRad, NT + 1);
  for I := 0 to NT do
    BaseProbe.PolarEdgesRad[I] := (0.5 * Pi) * (I / NT);
  SetLength(BaseProbe.AzimuthEdgesRad, NP + 1);
  for I := 0 to NP do
    BaseProbe.AzimuthEdgesRad[I] := -Pi + (2.0 * Pi) * (I / NP);

  SetLength(BaseProbe.Species, 2);
  BaseProbe.Species[0] := Default(TProbeSpeciesEad);
  BaseProbe.Species[0].SpeciesName := 'Si';
  BaseProbe.Species[0].Kind := skTargetNeutral;
  BaseProbe.Species[0].MassAmu := 28.085;
  BaseProbe.Species[0].ChargeSign := 0;
  BaseProbe.Species[0].FluxMm2S := 2.0e13;
  BaseProbe.Species[0].MeanEnergyEv := 8.0;
  BaseProbe.Species[0].MeanPolarRad := 0.35;
  SetLength(BaseProbe.Species[0].Counts3D, NE * NT * NP);
  IE := EnsureRange(1 + Floor((Ln(8.0) - Ln(EMIN)) * ((NE - 1) / (Ln(EMAX) - Ln(EMIN)))), 0, NE - 1);
  IT := EnsureRange(Floor(0.35 / (0.5 * Pi) * NT), 0, NT - 1);
  for IP := 0 to NP - 1 do
    BaseProbe.Species[0].Counts3D[(IE * NT + IT) * NP + IP] := 2.0e13 / NP;

  BaseProbe.Species[1] := Default(TProbeSpeciesEad);
  BaseProbe.Species[1].SpeciesName := 'Ar_refl';
  BaseProbe.Species[1].Kind := skReflectedGas;
  BaseProbe.Species[1].MassAmu := 39.948;
  BaseProbe.Species[1].ChargeSign := 0;
  BaseProbe.Species[1].FluxMm2S := 2.0e12;
  BaseProbe.Species[1].MeanEnergyEv := 40.0;
  BaseProbe.Species[1].MeanPolarRad := 0.4;
  SetLength(BaseProbe.Species[1].Counts3D, NE * NT * NP);
  IE := EnsureRange(1 + Floor((Ln(40.0) - Ln(EMIN)) * ((NE - 1) / (Ln(EMAX) - Ln(EMIN)))), 0, NE - 1);
  IT := EnsureRange(Floor(0.4 / (0.5 * Pi) * NT), 0, NT - 1);
  for IP := 0 to NP - 1 do
    BaseProbe.Species[1].Counts3D[(IE * NT + IT) * NP + IP] := 2.0e12 / NP;

  TransportFloat := Default(TTransportResult);
  TransportFloat.GridNx := 4;
  TransportFloat.GridNy := 4;
  SetLength(TransportFloat.DepEnergyPerAtomEv, 16);
  SetLength(TransportFloat.PeeningMomentumPStar, 16);
  for I := 0 to 15 do
  begin
    TransportFloat.DepEnergyPerAtomEv[I] := 12.0;
    TransportFloat.PeeningMomentumPStar[I] := 3.5;
  end;
  SetLength(TransportFloat.Probe3DEad, 1);
  TransportFloat.Probe3DEad[0] := BaseProbe;
  TransportFloat.Probe3DEad[0].Species := Copy(BaseProbe.Species);
  for I := 0 to High(BaseProbe.Species) do
    TransportFloat.Probe3DEad[0].Species[I].Counts3D := Copy(BaseProbe.Species[I].Counts3D);

  TransportNeg := Default(TTransportResult);
  TransportNeg.GridNx := 4;
  TransportNeg.GridNy := 4;
  TransportNeg.DepEnergyPerAtomEv := Copy(TransportFloat.DepEnergyPerAtomEv);
  TransportNeg.PeeningMomentumPStar := Copy(TransportFloat.PeeningMomentumPStar);
  SetLength(TransportNeg.Probe3DEad, 1);
  TransportNeg.Probe3DEad[0] := BaseProbe;
  TransportNeg.Probe3DEad[0].Species := Copy(BaseProbe.Species);
  for I := 0 to High(BaseProbe.Species) do
    TransportNeg.Probe3DEad[0].Species[I].Counts3D := Copy(BaseProbe.Species[I].Counts3D);

  SheathIn := Default(TSheathInput);
  SheathIn.IsInsulating := False;
  SheathIn.HolderAreaMm2 := Proj.Substrate.HolderAreaMm2;
  SheathIn.WallAreaMm2 := Proj.Chamber.WallAreaMm2;
  SheathIn.PlasmaVp0V := 15.0;
  SheathIn.ElectronTempEv := 2.5;
  SheathIn.NiScale := 1.0e16;
  SheathIn.PressureArPa := MTorrToPa(2.0);
  SheathIn.PressureO2Pa := MTorrToPa(0.5);
  SheathIn.PressureN2Pa := 0.0;
  SheathIn.GasTempK := 300.0;
  SheathIn.DischargePowerW := 250.0;
  SheathIn.LiftDMm := 100.0;
  SheathIn.TargetMassAmu := 28.085;

  SheathIn.BiasMode := bmFloating;
  SheathIn.BiasV := 0.0;
  SheathFloat := SolveBipolarSheath(SheathIn, 2.0e13, 101);
  ApplySheathToProbeEad(SheathFloat, TransportFloat.Probe3DEad[0]);

  SheathIn.BiasMode := bmDC;
  SheathIn.BiasV := -100.0;
  SheathNeg := SolveBipolarSheath(SheathIn, 2.0e13, 102);
  ApplySheathToProbeEad(SheathNeg, TransportNeg.Probe3DEad[0]);

  OutDirFloat := TPath.Combine(TPath.GetTempPath,
    Format('pvdcalc_stress_float_%s', [TGUID.NewGuid.ToString]));
  OutDirNeg := TPath.Combine(TPath.GetTempPath,
    Format('pvdcalc_stress_neg_%s', [TGUID.NewGuid.ToString]));
  try
    SummaryFloat := ExportLammpsBundle(OutDirFloat, Proj, TransportFloat, SheathFloat, 0, 500, 42);
    SummaryNeg := ExportLammpsBundle(OutDirNeg, Proj, TransportNeg, SheathNeg, 0, 500, LARGE_SEED);

    JsonValFloat := TJSONObject.ParseJSONValue(TFile.ReadAllText(SummaryFloat.SummaryJsonPath, TEncoding.UTF8));
    JsonValNeg := TJSONObject.ParseJSONValue(TFile.ReadAllText(SummaryNeg.SummaryJsonPath, TEncoding.UTF8));
    try
      Assert.IsNotNull(JsonValFloat);
      Assert.IsNotNull(JsonValNeg);
      StressFloat := TJSONObject(JsonValFloat).GetValue<TJSONObject>('stress_proxies', nil);
      StressNeg := TJSONObject(JsonValNeg).GetValue<TJSONObject>('stress_proxies', nil);
      ExportNeg := TJSONObject(JsonValNeg).GetValue<TJSONObject>('export', nil);
      Assert.IsNotNull(StressFloat);
      Assert.IsNotNull(StressNeg);
      Assert.IsNotNull(ExportNeg);

      EdepFloat := StressFloat.GetValue<Double>('E_dep_eV', 0.0);
      PStarFloat := StressFloat.GetValue<Double>('P_star', 0.0);
      EdepNeg := StressNeg.GetValue<Double>('E_dep_eV', 0.0);
      PStarNeg := StressNeg.GetValue<Double>('P_star', 0.0);

      Assert.IsTrue(EdepNeg > EdepFloat,
        Format('Expected -100 V bias E_dep_eV (%.3f) > floating E_dep_eV (%.3f)', [EdepNeg, EdepFloat]));
      Assert.IsTrue(PStarNeg > PStarFloat,
        Format('Expected -100 V bias P_star (%.3f) > floating P_star (%.3f)', [PStarNeg, PStarFloat]));

      JsonSeed := StrToUInt64(Trim(ExportNeg.GetValue('seed').Value));
      Assert.AreEqual(LARGE_SEED, JsonSeed,
        'arrival_summary.json must preserve full 64-bit export.seed');
    finally
      JsonValNeg.Free;
      JsonValFloat.Free;
    end;

    ParseLeditHeaders(SummaryNeg.DepositScriptPath, CmdKeys, CmdVals, EmbKeys, EmbVals);
    Assert.AreEqual(Length(CmdKeys), Length(EmbKeys));
    ExpectedScriptSeed := (LARGE_SEED mod UInt64(900000)) + 1;
    FoundSeed := False;
    for I := 0 to High(CmdKeys) do
    begin
      Assert.AreEqual(CmdKeys[I], EmbKeys[I]);
      Assert.AreEqual(CmdVals[I], EmbVals[I]);
      if CmdKeys[I] = 'SEED' then
      begin
        FoundSeed := True;
        ParsedSeed := StrToUInt64(CmdVals[I]);
        Assert.IsTrue((ParsedSeed >= 1) and (ParsedSeed <= 900000),
          Format('deposit_stream.in SEED %d outside [1, 900000]', [ParsedSeed]));
        Assert.AreEqual(ExpectedScriptSeed, ParsedSeed);
      end;
    end;
    Assert.IsTrue(FoundSeed, 'SEED variable missing from deposit_stream.in headers');
  finally
    if TDirectory.Exists(OutDirFloat) then
      TDirectory.Delete(OutDirFloat, True);
    if TDirectory.Exists(OutDirNeg) then
      TDirectory.Delete(OutDirNeg, True);
  end;
end;

procedure TProjectLammpsIOTests.TestLammpsThermostatMassGuardAbsoluteVelocityAndNanReject;
var
  OutDir, ScriptText: string;
  Tr: TTransportResult;
  Proj, NanProj: TPvdProject;
  SheathRes: TSheathResult;
  Summary: TLammpsExportSummary;
  MeanE, MeanTheta, MeanPhi, VelAr100: Double;
  RaisedNan: Boolean;
  Obj: TJSONObject;
begin
  VelAr100 := EvToVelocityAps(100.0, 39.948);
  Assert.AreEqual(219.805, VelAr100, 0.05,
    '100 eV Ar absolute velocity must equal 219.805 A/ps');

  OutDir := TPath.Combine(TPath.GetTempPath, 'PVDCalcLammpsM8_' + TGuid.NewGuid.ToString);
  TDirectory.CreateDirectory(OutDir);
  try
    Proj := CreateDefaultAdsProject;
    Tr := MakeSyntheticSiO2N2Transport(MeanE, MeanTheta, MeanPhi);
    SheathRes := Default(TSheathResult);
    Assert.IsTrue((MeanE > 0.0) and (MeanTheta >= 0.0) and (MeanPhi >= -360.0));
    Summary := ExportLammpsBundle(OutDir, Proj, Tr, SheathRes, 0, 400, 777);
    ScriptText := TFile.ReadAllText(Summary.DepositScriptPath, TEncoding.UTF8);
    Assert.IsTrue(Pos('fix nve_all all nve', ScriptText) > 0,
      'deposit_stream.in must include NVE time integration');
    Assert.IsTrue(Pos('langevin', ScriptText) > 0,
      'deposit_stream.in must include substrate Langevin thermostat');
    Assert.IsTrue(Pos('dt/reset', ScriptText) > 0,
      'deposit_stream.in must include adaptive dt/reset');
  finally
    if TDirectory.Exists(OutDir) then
      TDirectory.Delete(OutDir, True);
  end;

  NanProj := CreateDefaultAdsProject;
  NanProj.Gas.PressureArMTorr := NaN;
  RaisedNan := False;
  Obj := nil;
  try
    try
      Obj := ProjectToJsonObject(NanProj);
    except
      on E: EArgumentOutOfRangeException do
        RaisedNan := True;
    end;
  finally
    Obj.Free;
  end;
  Assert.IsTrue(RaisedNan, 'ProjectToJsonObject must reject NaN instead of writing 0.0');
end;

initialization
  TDUnitX.RegisterTestFixture(TProjectLammpsIOTests);

end.
