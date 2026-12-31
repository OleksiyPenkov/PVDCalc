unit PVDCalc.LammpsExport;

interface

uses
  System.SysUtils, System.Classes, System.IOUtils, System.Math, System.JSON,
  System.Generics.Collections, System.Generics.Defaults,
  PVDCalc.Types, PVDCalc.TransportMC, PVDCalc.SheathBipolar, PVDCalc.ProjectIO;

type
  TLammpsImpactRow = record
    Index: Integer;
    SpeciesName: string;
    SpeciesTypeId: Integer;
    MassAmu: Double;
    VxAps: Double;
    VyAps: Double;
    VzAps: Double;
    EnergyEv: Double;
    ThetaDeg: Double;
    PhiDeg: Double;
  end;

  TLammpsExportSummary = record
    OutDir: string;
    SummaryJsonPath: string;
    ImpactsSchedulePath: string;
    DepositScriptPath: string;
    Ead3DFiles: TArray<string>;
    Ead2DFiles: TArray<string>;
    TotalExportedRows: Integer;
  end;

function SplitMolecularImpactIfNeeded(const ARow: TLammpsImpactRow;
  ASplitMolecular: Boolean): TArray<TLammpsImpactRow>;

function ExportLammpsBundle(const AOutDir: string; const AProject: TPvdProject;
  const ATransport: TTransportResult; const ASheath: TSheathResult;
  AProbeIndex: Integer; ANumImpacts: Integer; ASeed: UInt64): TLammpsExportSummary;

implementation

const
  MASS_C_AMU = 12.011;
  MASS_N_AMU = 14.007;
  MASS_O_AMU = 15.999;

type
  TJointBinEntry = record
    SpeciesIdx: Integer;
    IE: Integer;
    IT: Integer;
    IP: Integer;
    CumProb: Double;
  end;

  TElementTypeInfo = record
    TypeId: Integer;
    CanonicalName: string;
    MassAmu: Double;
  end;

  TLeditVar = record
    Name: string;
    Value: string;
  end;

function SpeciesKindToStr(AKind: TSpeciesKind): string;
begin
  case AKind of
    skTargetNeutral: Result := 'target_neutral';
    skReflectedGas: Result := 'reflected_gas';
    skPositiveIon: Result := 'positive_ion';
    skNegativeIon: Result := 'negative_ion';
    skCxNeutral: Result := 'cx_neutral';
  else
    Result := 'unknown';
  end;
end;

function SanitizeSpeciesFileName(const ASpeciesName: string): string;
var
  I: Integer;
  C: Char;
  SB: TStringBuilder;
begin
  SB := TStringBuilder.Create;
  try
    for I := 1 to Length(ASpeciesName) do
    begin
      C := ASpeciesName[I];
      if C = '+' then
        SB.Append('plus')
      else if C = '-' then
        SB.Append('minus')
      else if CharInSet(C, ['A'..'Z', 'a'..'z', '0'..'9', '_']) then
        SB.Append(C)
      else
        SB.Append('_');
    end;
    Result := SB.ToString;
    if Result = '' then
      Result := 'species';
  finally
    SB.Free;
  end;
end;

function CanonicalElementKey(const ASpeciesName: string): string;
var
  S: string;
begin
  S := Trim(ASpeciesName);
  if S.EndsWith('_refl', True) then
    S := Copy(S, 1, Length(S) - 5);
  while (Length(S) > 0) and CharInSet(S[Length(S)], ['+', '-']) do
    Delete(S, Length(S), 1);
  if S = '' then
    Result := ASpeciesName
  else
    Result := S;
end;

function ResolveCanonicalElementForProject(const ASpeciesName: string;
  const AProject: TPvdProject): string;
var
  S: string;
begin
  S := Trim(ASpeciesName);
  if SameText(S, 'M+') then
  begin
    if (Length(AProject.Sources) > 0) and (Trim(AProject.Sources[0].MaterialSymbol) <> '') then
      Exit(Trim(AProject.Sources[0].MaterialSymbol));
  end
  else if SameText(S, 'SheathCX') then
  begin
    if AProject.Gas.PressureArMTorr > 0.0 then
      Exit('Ar');
    if AProject.Gas.PressureO2MTorr > 0.0 then
      Exit('O');
    if AProject.Gas.PressureN2MTorr > 0.0 then
      Exit('N');
    Exit('Ar');
  end;
  Result := CanonicalElementKey(ASpeciesName);
end;

function SafeJsonNum(AValue: Double): TJSONNumber; inline;
begin
  if IsNan(AValue) or IsInfinite(AValue) then
    Result := TJSONNumber.Create(0.0)
  else
    Result := TJSONNumber.Create(AValue);
end;

procedure WriteUtf8NoBom(const APath, AContent: string);
var
  Enc: TUTF8Encoding;
begin
  Enc := TUTF8Encoding.Create(False);
  try
    TFile.WriteAllText(APath, AContent, Enc);
  finally
    Enc.Free;
  end;
end;

function SplitMolecularImpactIfNeeded(const ARow: TLammpsImpactRow;
  ASplitMolecular: Boolean): TArray<TLammpsImpactRow>;
var
  UpperName: string;
  TotalMass: Double;
begin
  if not ASplitMolecular then
  begin
    SetLength(Result, 1);
    Result[0] := ARow;
    Exit;
  end;

  UpperName := UpperCase(Trim(ARow.SpeciesName));
  if (UpperName = 'N2+') or (UpperName = 'N2') then
  begin
    SetLength(Result, 2);
    Result[0] := ARow;
    Result[0].SpeciesName := 'N';
    Result[0].MassAmu := MASS_N_AMU;
    Result[0].EnergyEv := ARow.EnergyEv * 0.5;
    Result[1] := Result[0];
    Exit;
  end;

  if (UpperName = 'O2+') or (UpperName = 'O2') then
  begin
    SetLength(Result, 2);
    Result[0] := ARow;
    Result[0].SpeciesName := 'O';
    Result[0].MassAmu := MASS_O_AMU;
    Result[0].EnergyEv := ARow.EnergyEv * 0.5;
    Result[1] := Result[0];
    Exit;
  end;

  if (UpperName = 'CN-') or (UpperName = 'CN') then
  begin
    TotalMass := MASS_C_AMU + MASS_N_AMU;
    SetLength(Result, 2);
    Result[0] := ARow;
    Result[0].SpeciesName := 'C';
    Result[0].MassAmu := MASS_C_AMU;
    Result[0].EnergyEv := ARow.EnergyEv * (MASS_C_AMU / TotalMass);
    Result[1] := ARow;
    Result[1].SpeciesName := 'N';
    Result[1].MassAmu := MASS_N_AMU;
    Result[1].EnergyEv := ARow.EnergyEv * (MASS_N_AMU / TotalMass);
    Exit;
  end;

  SetLength(Result, 1);
  Result[0] := ARow;
end;

function FindJointBin(const AEntries: TArray<TJointBinEntry>; AU: Double): Integer;
var
  Lo, Hi, Mid: Integer;
begin
  Lo := 0;
  Hi := High(AEntries);
  while Lo < Hi do
  begin
    Mid := (Lo + Hi) shr 1;
    if AEntries[Mid].CumProb < AU then
      Lo := Mid + 1
    else
      Hi := Mid;
  end;
  Result := Lo;
end;

function EnergyBinCenterEv(const AEdges: TArray<Double>; AIndex: Integer): Double;
var
  E0, E1, D0, D1: Double;
begin
  E0 := AEdges[AIndex];
  E1 := AEdges[AIndex + 1];
  if (E0 > 0.0) and (E1 > E0) and (Length(AEdges) >= 4) and
     (AEdges[1] > AEdges[0]) and (AEdges[2] > AEdges[1]) then
  begin
    D0 := AEdges[1] - AEdges[0];
    D1 := AEdges[2] - AEdges[1];
    if Abs(D1 - D0) > 1.0e-4 * Max(Abs(D0), Abs(D1)) then
      Exit(Sqrt(E0 * E1));
  end;
  Result := Max(0.0, 0.5 * (E0 + E1));
end;

procedure WriteEadTablesForSpecies(const AOutDir, AFileStem: string;
  const AProbe: TProbeEad3D; const ASpec: TProbeSpeciesEad; ATotalCounts: Double;
  out APath3D, APath2D: string);
var
  NumE, NumT, NumP, IE, IT, IP, BinIdx: Integer;
  ECenter, TCenterDeg, PCenterDeg, W, Prob, SumPhi: Double;
  InvFS: TFormatSettings;
  SB3D, SB2D: TStringBuilder;
begin
  InvFS := TFormatSettings.Invariant;
  APath3D := TPath.Combine(AOutDir, 'ead3d_' + AFileStem + '.dat');
  APath2D := TPath.Combine(AOutDir, 'ead2d_' + AFileStem + '.dat');

  NumE := AProbe.NumEnergyBins;
  NumT := AProbe.NumPolarBins;
  NumP := AProbe.NumAzimuthBins;

  SB3D := TStringBuilder.Create(65536);
  SB2D := TStringBuilder.Create(16384);
  try
    SB3D.AppendLine('# E_center_eV theta_center_deg phi_center_deg prob');
    SB2D.AppendLine('# E_center_eV theta_center_deg prob');

    for IE := 0 to NumE - 1 do
    begin
      ECenter := EnergyBinCenterEv(AProbe.EnergyEdgesEv, IE);
      for IT := 0 to NumT - 1 do
      begin
        TCenterDeg := RadToDeg(0.5 * (AProbe.PolarEdgesRad[IT] + AProbe.PolarEdgesRad[IT + 1]));
        SumPhi := 0.0;
        for IP := 0 to NumP - 1 do
        begin
          BinIdx := (IE * NumT + IT) * NumP + IP;
          W := ASpec.Counts3D[BinIdx];
          if W <= 0.0 then
            Continue;
          SumPhi := SumPhi + W;
          PCenterDeg := RadToDeg(0.5 * (AProbe.AzimuthEdgesRad[IP] + AProbe.AzimuthEdgesRad[IP + 1]));
          Prob := W / ATotalCounts;
          SB3D.AppendLine(Format('%.8g %.6f %.6f %.15g',
            [ECenter, TCenterDeg, PCenterDeg, Prob], InvFS));
        end;
        if SumPhi > 0.0 then
        begin
          Prob := SumPhi / ATotalCounts;
          SB2D.AppendLine(Format('%.8g %.6f %.15g',
            [ECenter, TCenterDeg, Prob], InvFS));
        end;
      end;
    end;

    WriteUtf8NoBom(APath3D, SB3D.ToString);
    WriteUtf8NoBom(APath2D, SB2D.ToString);
  finally
    SB2D.Free;
    SB3D.Free;
  end;
end;

procedure ComputeProbeSummaryMetrics(const AProject: TPvdProject;
  const ATransport: TTransportResult; const ASheath: TSheathResult;
  const AProbe: TProbeEad3D;
  out AIonToNeutral, AReflRatio, ANegIonRatio, AEdepEv, APStar: Double);
var
  S, Ix, Iy, CellIdx, IE, IT, IP, BinIdx, NumE, NumT, NumP, TotalBins: Integer;
  DepFlux, PosIonFlux, ReflFlux, NegIonFlux, AllNeutralFlux, TotalFlux: Double;
  SumEF, SumMom, FilmMassSum, FilmMassRef, CountSum, SpecSqrtE, ECenter, BinW: Double;
  HalfWx, HalfWy: Double;
  HaveGridStress, HasEadGrid: Boolean;
begin
  DepFlux := 0.0;
  PosIonFlux := 0.0;
  ReflFlux := 0.0;
  NegIonFlux := 0.0;
  AllNeutralFlux := 0.0;
  TotalFlux := 0.0;
  SumEF := 0.0;
  FilmMassSum := 0.0;

  for S := 0 to High(AProbe.Species) do
  begin
    TotalFlux := TotalFlux + AProbe.Species[S].FluxMm2S;
    if AProbe.Species[S].ChargeSign = 0 then
      AllNeutralFlux := AllNeutralFlux + AProbe.Species[S].FluxMm2S;
    if IsDepositingMetalSpecies(AProbe.Species[S].Kind, AProbe.Species[S].SpeciesName) or
       ((AProbe.Species[S].Kind = skPositiveIon) and SameText(AProbe.Species[S].SpeciesName, 'M+')) then
    begin
      DepFlux := DepFlux + AProbe.Species[S].FluxMm2S;
      FilmMassSum := FilmMassSum + AProbe.Species[S].FluxMm2S * AProbe.Species[S].MassAmu;
    end;
    case AProbe.Species[S].Kind of
      skPositiveIon:
        PosIonFlux := PosIonFlux + AProbe.Species[S].FluxMm2S;
      skReflectedGas:
        ReflFlux := ReflFlux + AProbe.Species[S].FluxMm2S;
      skNegativeIon:
        NegIonFlux := NegIonFlux + AProbe.Species[S].FluxMm2S;
    end;
    SumEF := SumEF + AProbe.Species[S].FluxMm2S * AProbe.Species[S].MeanEnergyEv;
  end;

  if DepFlux <= 0.0 then
    DepFlux := AllNeutralFlux;

  if ASheath.IonToNeutralRatio > 0.0 then
    AIonToNeutral := ASheath.IonToNeutralRatio
  else if DepFlux > 0.0 then
    AIonToNeutral := PosIonFlux / DepFlux
  else
    AIonToNeutral := 0.0;

  if DepFlux > 0.0 then
  begin
    AReflRatio := ReflFlux / DepFlux;
    ANegIonRatio := NegIonFlux / DepFlux;
  end
  else if TotalFlux > 0.0 then
  begin
    AReflRatio := ReflFlux / TotalFlux;
    ANegIonRatio := NegIonFlux / TotalFlux;
  end
  else
  begin
    AReflRatio := 0.0;
    ANegIonRatio := 0.0;
  end;

  HaveGridStress := (ATransport.GridNx > 0) and (ATransport.GridNy > 0) and
    (Length(ATransport.DepEnergyPerAtomEv) = ATransport.GridNx * ATransport.GridNy) and
    (Length(ATransport.PeeningMomentumPStar) = ATransport.GridNx * ATransport.GridNy);

  NumE := AProbe.NumEnergyBins;
  NumT := AProbe.NumPolarBins;
  NumP := AProbe.NumAzimuthBins;
  TotalBins := NumE * NumT * NumP;
  HasEadGrid := (TotalBins > 0) and (Length(AProbe.EnergyEdgesEv) = NumE + 1);

  if DepFlux > 0.0 then
  begin
    AEdepEv := SumEF / DepFlux;
    if FilmMassSum > 0.0 then
      FilmMassRef := FilmMassSum / DepFlux
    else
      FilmMassRef := 28.085;
    SumMom := 0.0;
    for S := 0 to High(AProbe.Species) do
    begin
      if AProbe.Species[S].FluxMm2S <= 0.0 then
        Continue;
      if HasEadGrid and (Length(AProbe.Species[S].Counts3D) = TotalBins) then
      begin
        CountSum := 0.0;
        SpecSqrtE := 0.0;
        for IE := 0 to NumE - 1 do
        begin
          ECenter := EnergyBinCenterEv(AProbe.EnergyEdgesEv, IE);
          BinW := 0.0;
          for IT := 0 to NumT - 1 do
            for IP := 0 to NumP - 1 do
            begin
              BinIdx := (IE * NumT + IT) * NumP + IP;
              if AProbe.Species[S].Counts3D[BinIdx] > 0.0 then
                BinW := BinW + AProbe.Species[S].Counts3D[BinIdx];
            end;
          if BinW > 0.0 then
          begin
            CountSum := CountSum + BinW;
            SpecSqrtE := SpecSqrtE + BinW * Sqrt(ECenter);
          end;
        end;
        if CountSum > 0.0 then
          SumMom := SumMom + AProbe.Species[S].FluxMm2S *
            Sqrt(Max(1.0e-6, AProbe.Species[S].MassAmu) / FilmMassRef) * (SpecSqrtE / CountSum)
        else
          SumMom := SumMom + AProbe.Species[S].FluxMm2S *
            Sqrt((Max(1.0e-6, AProbe.Species[S].MassAmu) / FilmMassRef) *
                 Max(0.0, AProbe.Species[S].MeanEnergyEv));
      end
      else
        SumMom := SumMom + AProbe.Species[S].FluxMm2S *
          Sqrt((Max(1.0e-6, AProbe.Species[S].MassAmu) / FilmMassRef) *
               Max(0.0, AProbe.Species[S].MeanEnergyEv));
    end;
    APStar := SumMom / DepFlux;
  end
  else if HaveGridStress then
  begin
    HalfWx := Max(1.0e-6, 0.5 * AProject.Substrate.WidthXMm);
    HalfWy := Max(1.0e-6, 0.5 * AProject.Substrate.WidthYMm);
    Ix := EnsureRange(Floor(((AProbe.XMm + HalfWx) / (2.0 * HalfWx)) * ATransport.GridNx),
      0, ATransport.GridNx - 1);
    Iy := EnsureRange(Floor(((AProbe.YMm + HalfWy) / (2.0 * HalfWy)) * ATransport.GridNy),
      0, ATransport.GridNy - 1);
    CellIdx := Iy * ATransport.GridNx + Ix;
    AEdepEv := ATransport.DepEnergyPerAtomEv[CellIdx];
    APStar := ATransport.PeeningMomentumPStar[CellIdx];
  end
  else
  begin
    AEdepEv := 0.0;
    APStar := 0.0;
  end;
end;

procedure WriteArrivalSummaryJson(const APath: string; const AProject: TPvdProject;
  const ASheath: TSheathResult; const AProbe: TProbeEad3D; AProbeIndex: Integer;
  AIonToNeutral, AReflRatio, ANegIonRatio, AEdepEv, APStar: Double;
  ARequestedImpacts, AExportedRows: Integer; ASeed: UInt64);
var
  Root, ProbeObj, SpecObj, RatiosObj, StressObj, SheathObj, ExportObj: TJSONObject;
  SpecArr, FlagsArr: TJSONArray;
  S: Integer;
begin
  Root := TJSONObject.Create;
  try
    Root.AddPair('schema_version', TJSONNumber.Create(PVDX_SCHEMA_VERSION));
    Root.AddPair('project_name', AProject.Name);
    Root.AddPair('probe_index', TJSONNumber.Create(AProbeIndex));

    ProbeObj := TJSONObject.Create;
    ProbeObj.AddPair('name', AProbe.Name);
    ProbeObj.AddPair('x_mm', SafeJsonNum(AProbe.XMm));
    ProbeObj.AddPair('y_mm', SafeJsonNum(AProbe.YMm));
    ProbeObj.AddPair('radius_mm', SafeJsonNum(AProbe.RadiusMm));
    Root.AddPair('probe', ProbeObj);

    SpecArr := TJSONArray.Create;
    for S := 0 to High(AProbe.Species) do
    begin
      SpecObj := TJSONObject.Create;
      SpecObj.AddPair('species', AProbe.Species[S].SpeciesName);
      SpecObj.AddPair('kind', SpeciesKindToStr(AProbe.Species[S].Kind));
      SpecObj.AddPair('mass_amu', SafeJsonNum(AProbe.Species[S].MassAmu));
      SpecObj.AddPair('charge_sign', TJSONNumber.Create(AProbe.Species[S].ChargeSign));
      SpecObj.AddPair('flux_mm2_s', SafeJsonNum(AProbe.Species[S].FluxMm2S));
      SpecObj.AddPair('mean_energy_eV', SafeJsonNum(AProbe.Species[S].MeanEnergyEv));
      SpecObj.AddPair('mean_polar_deg', SafeJsonNum(RadToDeg(AProbe.Species[S].MeanPolarRad)));
      SpecArr.AddElement(SpecObj);
    end;
    Root.AddPair('species_fluxes', SpecArr);

    RatiosObj := TJSONObject.Create;
    RatiosObj.AddPair('ion_to_neutral_Ji_Jn', SafeJsonNum(AIonToNeutral));
    RatiosObj.AddPair('reflected_neutral_ratio', SafeJsonNum(AReflRatio));
    RatiosObj.AddPair('negative_ion_ratio', SafeJsonNum(ANegIonRatio));
    Root.AddPair('ratios', RatiosObj);

    StressObj := TJSONObject.Create;
    StressObj.AddPair('E_dep_eV', SafeJsonNum(AEdepEv));
    StressObj.AddPair('P_star', SafeJsonNum(APStar));
    Root.AddPair('stress_proxies', StressObj);

    SheathObj := TJSONObject.Create;
    SheathObj.AddPair('effective_Vp_V', SafeJsonNum(ASheath.EffectiveVpV));
    SheathObj.AddPair('effective_surf_V', SafeJsonNum(ASheath.EffectiveSurfV));
    SheathObj.AddPair('sheath_drop_V', SafeJsonNum(ASheath.SheathDropV));
    SheathObj.AddPair('sheath_thickness_mm', SafeJsonNum(ASheath.SheathThicknessMm));
    SheathObj.AddPair('q_e_Wcm2', SafeJsonNum(ASheath.ElectronHeatingWCm2));
    FlagsArr := TJSONArray.Create;
    if sfInsulatingDcClamped in ASheath.Flags then
      FlagsArr.Add('insulating_dc_clamped');
    if sfGlobalAnodeLock in ASheath.Flags then
      FlagsArr.Add('global_anode_lock');
    if sfElectronSheathActive in ASheath.Flags then
      FlagsArr.Add('electron_sheath_active');
    SheathObj.AddPair('flags', FlagsArr);
    Root.AddPair('sheath', SheathObj);

    ExportObj := TJSONObject.Create;
    ExportObj.AddPair('requested_impacts', TJSONNumber.Create(ARequestedImpacts));
    ExportObj.AddPair('exported_rows', TJSONNumber.Create(AExportedRows));
    ExportObj.AddPair('split_molecular_impacts', TJSONBool.Create(AProject.Simulation.SplitMolecularImpacts));
    ExportObj.AddPair('seed', TJSONNumber.Create(ASeed));
    Root.AddPair('export', ExportObj);

    WriteUtf8NoBom(APath, Root.Format(2) + sLineBreak);
  finally
    Root.Free;
  end;
end;

procedure WriteDepositStreamScript(const APath: string; const AProject: TPvdProject;
  const AElementTypes: TArray<TElementTypeInfo>; AExportedRows: Integer;
  ASeed: UInt64; AIonToNeutral: Double);
var
  Vars: TArray<TLeditVar>;
  I: Integer;
  ScriptSeed: UInt64;
  InvFS: TFormatSettings;
  SB: TStringBuilder;
begin
  InvFS := TFormatSettings.Invariant;
  ScriptSeed := (ASeed mod UInt64(900000)) + 1;

  SetLength(Vars, 7);
  Vars[0].Name := 'N_IMPACTS';
  Vars[0].Value := IntToStr(AExportedRows);
  Vars[1].Name := 'SEED';
  Vars[1].Value := UIntToStr(ScriptSeed);
  Vars[2].Name := 'Z_RELEASE_A';
  Vars[2].Value := '35.0';
  Vars[3].Name := 'STEPS_PER_IMPACT';
  Vars[3].Value := '1000';
  Vars[4].Name := 'T_SUBSTRATE_K';
  Vars[4].Value := Format('%.1f', [Max(1.0, AProject.Gas.GasTempK)], InvFS);
  Vars[5].Name := 'ION_TO_NEUTRAL';
  Vars[5].Value := Format('%.6f', [AIonToNeutral], InvFS);
  Vars[6].Name := 'N_TYPES';
  Vars[6].Value := IntToStr(Max(1, Length(AElementTypes)));

  SB := TStringBuilder.Create(4096);
  try
    for I := 0 to High(Vars) do
      SB.AppendLine(Format('## %s:%s', [Vars[I].Name, Vars[I].Value]));

    SB.AppendLine('#var--->');
    for I := 0 to High(Vars) do
      SB.AppendLine(Format('variable %s equal %s', [Vars[I].Name, Vars[I].Value]));
    SB.AppendLine('#<---var');
    SB.AppendLine('');
    SB.AppendLine('units metal');
    SB.AppendLine('dimension 3');
    SB.AppendLine('boundary p p f');
    SB.AppendLine('atom_style atomic');
    SB.AppendLine('');
    SB.AppendLine('# Species type mapping');
    for I := 0 to High(AElementTypes) do
      SB.AppendLine(Format('# Type %d: %s (%.4f amu)',
        [AElementTypes[I].TypeId, AElementTypes[I].CanonicalName, AElementTypes[I].MassAmu], InvFS));
    SB.AppendLine('');
    SB.AppendLine('# Substrate box and release slab (replace create_box with read_data for your substrate;');
    SB.AppendLine('# keep Z_RELEASE_A ~8-12 A above the growing surface and sim_box zhi >= Z_RELEASE_A + 20 A)');
    SB.AppendLine('region sim_box block 0.0 40.0 0.0 40.0 0.0 60.0 units box');
    SB.AppendLine('create_box ${N_TYPES} sim_box');
    for I := 0 to High(AElementTypes) do
      SB.AppendLine(Format('mass %d %.4f',
        [AElementTypes[I].TypeId, AElementTypes[I].MassAmu], InvFS));
    SB.AppendLine('');
    SB.AppendLine('variable z_rel_hi equal ${Z_RELEASE_A}+0.5');
    SB.AppendLine('region dep_region block 0.0 40.0 0.0 40.0 ${Z_RELEASE_A} ${z_rel_hi} units box');
    SB.AppendLine('');
    SB.AppendLine('variable v_sp file impacts_sp.dat');
    SB.AppendLine('variable v_vx file impacts_vx.dat');
    SB.AppendLine('variable v_vy file impacts_vy.dat');
    SB.AppendLine('variable v_vz file impacts_vz.dat');
    SB.AppendLine('variable i_imp loop ${N_IMPACTS}');
    SB.AppendLine('');
    SB.AppendLine('timestep 0.001');
    SB.AppendLine('region thermo_layer block INF INF INF INF 0.0 5.0 units box');
    SB.AppendLine('group thermo_atoms region thermo_layer');
    SB.AppendLine('fix nve_all all nve');
    SB.AppendLine('fix thermo_sub thermo_atoms langevin ${T_SUBSTRATE_K} ${T_SUBSTRATE_K} 0.1 ${SEED}');
    SB.AppendLine('fix dt_adapt all dt/reset 1 1.0e-5 0.001 0.05 units box');
    SB.AppendLine('thermo 100');
    SB.AppendLine('thermo_modify lost ignore');
    SB.AppendLine('');
    SB.AppendLine('label dep_loop');
    SB.AppendLine('variable v_seed_raw equal ${SEED}+${i_imp}');
    SB.AppendLine('variable v_seed format v_seed_raw %.0f');
    SB.AppendLine('group prior_atoms union all');
    SB.AppendLine('create_atoms ${v_sp} random 1 ${v_seed} dep_region overlap 2.0 maxtry 50');
    SB.AppendLine('group newatom subtract all prior_atoms');
    SB.AppendLine('velocity newatom set ${v_vx} ${v_vy} ${v_vz} units box');
    SB.AppendLine('group newatom delete');
    SB.AppendLine('group prior_atoms delete');
    SB.AppendLine('run ${STEPS_PER_IMPACT}');
    SB.AppendLine('next v_sp v_vx v_vy v_vz');
    SB.AppendLine('next i_imp');
    SB.AppendLine('jump SELF dep_loop');

    WriteUtf8NoBom(APath, SB.ToString);
  finally
    SB.Free;
  end;
end;

function ExportLammpsBundle(const AOutDir: string; const AProject: TPvdProject;
  const ATransport: TTransportResult; const ASheath: TSheathResult;
  AProbeIndex: Integer; ANumImpacts: Integer; ASeed: UInt64): TLammpsExportSummary;
var
  Probe: TProbeEad3D;
  NumE, NumT, NumP, TotalBins: Integer;
  S, IE, IT, IP, BinIdx, I, J, SwapIdx, TypeId: Integer;
  SpecCountSums: TArray<Double>;
  SafeNames: TArray<string>;
  Path3D, Path2D, CanonKey, BaseStem, FileStem: string;
  Ead3DList, Ead2DList: TList<string>;
  NameCounts, UsedStems: TDictionary<string, Integer>;
  StemUseCount, NameUseCount: Integer;
  JointList: TList<TJointBinEntry>;
  JointEntries: TArray<TJointBinEntry>;
  Entry: TJointBinEntry;
  TotalFluxWeight, RunningWeight, U: Double;
  Rng: TXoshiro256;
  RawRows: TArray<TLammpsImpactRow>;
  TmpRow: TLammpsImpactRow;
  SplitRows: TArray<TLammpsImpactRow>;
  EmittedList: TList<TLammpsImpactRow>;
  TypeMap: TDictionary<string, Integer>;
  TypeList: TList<TElementTypeInfo>;
  TypeInfo: TElementTypeInfo;
  EnergyEv, ThetaRad, PhiRad, VelAps: Double;
  InvFS: TFormatSettings;
  SBSched, SBSp, SBVx, SBVy, SBVz: TStringBuilder;
  IonToNeutral, ReflRatio, NegIonRatio, EdepEv, PStar: Double;
begin
  if (AProbeIndex < 0) or (AProbeIndex > High(ATransport.Probe3DEad)) then
    raise EArgumentOutOfRangeException.CreateFmt('Probe index %d out of range', [AProbeIndex]);
  if ANumImpacts <= 0 then
    raise EArgumentOutOfRangeException.Create('ANumImpacts must be positive');

  if not TDirectory.Exists(AOutDir) then
    TDirectory.CreateDirectory(AOutDir);

  Probe := ATransport.Probe3DEad[AProbeIndex];
  NumE := Probe.NumEnergyBins;
  NumT := Probe.NumPolarBins;
  NumP := Probe.NumAzimuthBins;
  TotalBins := NumE * NumT * NumP;

  if (TotalBins <= 0) or (Length(Probe.EnergyEdgesEv) <> NumE + 1) or
     (Length(Probe.PolarEdgesRad) <> NumT + 1) or
     (Length(Probe.AzimuthEdgesRad) <> NumP + 1) then
    raise EArgumentException.Create('Probe 3D EAD grid is uninitialized or malformed');

  Result := Default(TLammpsExportSummary);
  Result.OutDir := AOutDir;
  Result.SummaryJsonPath := TPath.Combine(AOutDir, 'arrival_summary.json');
  Result.ImpactsSchedulePath := TPath.Combine(AOutDir, 'impacts_schedule.dat');
  Result.DepositScriptPath := TPath.Combine(AOutDir, 'deposit_stream.in');

  SetLength(SpecCountSums, Length(Probe.Species));
  SetLength(SafeNames, Length(Probe.Species));
  Ead3DList := TList<string>.Create;
  Ead2DList := TList<string>.Create;
  NameCounts := TDictionary<string, Integer>.Create(TIStringComparer.Ordinal);
  UsedStems := TDictionary<string, Integer>.Create(TIStringComparer.Ordinal);
  JointList := TList<TJointBinEntry>.Create;
  EmittedList := TList<TLammpsImpactRow>.Create;
  TypeMap := TDictionary<string, Integer>.Create(TIStringComparer.Ordinal);
  TypeList := TList<TElementTypeInfo>.Create;
  try
    TotalFluxWeight := 0.0;
    for S := 0 to High(Probe.Species) do
    begin
      SpecCountSums[S] := 0.0;
      SafeNames[S] := SanitizeSpeciesFileName(Probe.Species[S].SpeciesName);
      if Length(Probe.Species[S].Counts3D) = TotalBins then
        for I := 0 to TotalBins - 1 do
          if Probe.Species[S].Counts3D[I] > 0.0 then
            SpecCountSums[S] := SpecCountSums[S] + Probe.Species[S].Counts3D[I];

      if (SpecCountSums[S] > 0.0) and (Probe.Species[S].FluxMm2S > 0.0) then
      begin
        if NameCounts.TryGetValue(SafeNames[S], NameUseCount) then
          NameCounts[SafeNames[S]] := NameUseCount + 1
        else
          NameCounts.Add(SafeNames[S], 1);
        TotalFluxWeight := TotalFluxWeight + Probe.Species[S].FluxMm2S;
      end;
    end;

    if TotalFluxWeight <= 0.0 then
      raise EArgumentException.Create('Probe has no species with positive flux and histogram counts');

    for S := 0 to High(Probe.Species) do
    begin
      if (SpecCountSums[S] <= 0.0) or (Probe.Species[S].FluxMm2S <= 0.0) then
        Continue;
      if NameCounts[SafeNames[S]] > 1 then
        BaseStem := SafeNames[S] + '_' + SpeciesKindToStr(Probe.Species[S].Kind)
      else
        BaseStem := SafeNames[S];

      if UsedStems.TryGetValue(BaseStem, StemUseCount) then
      begin
        Inc(StemUseCount);
        UsedStems[BaseStem] := StemUseCount;
        FileStem := Format('%s_%d', [BaseStem, StemUseCount]);
      end
      else
      begin
        UsedStems.Add(BaseStem, 1);
        FileStem := BaseStem;
      end;

      WriteEadTablesForSpecies(AOutDir, FileStem, Probe, Probe.Species[S],
        SpecCountSums[S], Path3D, Path2D);
      Ead3DList.Add(Path3D);
      Ead2DList.Add(Path2D);
    end;

    Result.Ead3DFiles := Ead3DList.ToArray;
    Result.Ead2DFiles := Ead2DList.ToArray;

    RunningWeight := 0.0;
    for S := 0 to High(Probe.Species) do
    begin
      if (SpecCountSums[S] <= 0.0) or (Probe.Species[S].FluxMm2S <= 0.0) then
        Continue;
      for IE := 0 to NumE - 1 do
        for IT := 0 to NumT - 1 do
          for IP := 0 to NumP - 1 do
          begin
            BinIdx := (IE * NumT + IT) * NumP + IP;
            if Probe.Species[S].Counts3D[BinIdx] <= 0.0 then
              Continue;
            RunningWeight := RunningWeight +
              (Probe.Species[S].FluxMm2S * (Probe.Species[S].Counts3D[BinIdx] / SpecCountSums[S]));
            Entry.SpeciesIdx := S;
            Entry.IE := IE;
            Entry.IT := IT;
            Entry.IP := IP;
            Entry.CumProb := RunningWeight / TotalFluxWeight;
            JointList.Add(Entry);
          end;
    end;

    JointEntries := JointList.ToArray;
    JointEntries[High(JointEntries)].CumProb := 1.0;

    Rng.Seed(ASeed);
    SetLength(RawRows, ANumImpacts);
    for I := 0 to ANumImpacts - 1 do
    begin
      U := (I + Rng.NextDouble) / ANumImpacts;
      J := FindJointBin(JointEntries, U);
      S := JointEntries[J].SpeciesIdx;
      IE := JointEntries[J].IE;
      IT := JointEntries[J].IT;
      IP := JointEntries[J].IP;

      EnergyEv := Probe.EnergyEdgesEv[IE] +
        Rng.NextDouble * (Probe.EnergyEdgesEv[IE + 1] - Probe.EnergyEdgesEv[IE]);
      ThetaRad := Probe.PolarEdgesRad[IT] +
        Rng.NextDouble * (Probe.PolarEdgesRad[IT + 1] - Probe.PolarEdgesRad[IT]);
      PhiRad := Probe.AzimuthEdgesRad[IP] +
        Rng.NextDouble * (Probe.AzimuthEdgesRad[IP + 1] - Probe.AzimuthEdgesRad[IP]);

      RawRows[I] := Default(TLammpsImpactRow);
      RawRows[I].SpeciesName := Probe.Species[S].SpeciesName;
      RawRows[I].MassAmu := Probe.Species[S].MassAmu;
      RawRows[I].EnergyEv := EnergyEv;
      RawRows[I].ThetaDeg := RadToDeg(ThetaRad);
      RawRows[I].PhiDeg := RadToDeg(PhiRad);

      VelAps := EvToVelocityAps(EnergyEv, RawRows[I].MassAmu);
      RawRows[I].VxAps := VelAps * Sin(ThetaRad) * Cos(PhiRad);
      RawRows[I].VyAps := VelAps * Sin(ThetaRad) * Sin(PhiRad);
      RawRows[I].VzAps := -VelAps * Cos(ThetaRad);
    end;

    for I := ANumImpacts - 1 downto 1 do
    begin
      SwapIdx := Integer(Rng.NextUInt64 mod UInt64(I + 1));
      if SwapIdx <> I then
      begin
        TmpRow := RawRows[I];
        RawRows[I] := RawRows[SwapIdx];
        RawRows[SwapIdx] := TmpRow;
      end;
    end;

    for I := 0 to ANumImpacts - 1 do
    begin
      SplitRows := SplitMolecularImpactIfNeeded(RawRows[I], AProject.Simulation.SplitMolecularImpacts);
      for J := 0 to High(SplitRows) do
      begin
        CanonKey := ResolveCanonicalElementForProject(SplitRows[J].SpeciesName, AProject);
        if not TypeMap.TryGetValue(CanonKey, TypeId) then
        begin
          TypeId := TypeList.Count + 1;
          TypeMap.Add(CanonKey, TypeId);
          TypeInfo.TypeId := TypeId;
          TypeInfo.CanonicalName := CanonKey;
          TypeInfo.MassAmu := SplitRows[J].MassAmu;
          TypeList.Add(TypeInfo);
        end
        else if Abs(TypeList[TypeId - 1].MassAmu - SplitRows[J].MassAmu) > 0.05 then
        begin
          CanonKey := Format('%s_%.1f', [CanonKey, SplitRows[J].MassAmu], TFormatSettings.Invariant);
          if not TypeMap.TryGetValue(CanonKey, TypeId) then
          begin
            TypeId := TypeList.Count + 1;
            TypeMap.Add(CanonKey, TypeId);
            TypeInfo.TypeId := TypeId;
            TypeInfo.CanonicalName := CanonKey;
            TypeInfo.MassAmu := SplitRows[J].MassAmu;
            TypeList.Add(TypeInfo);
          end;
        end;
        SplitRows[J].SpeciesTypeId := TypeId;
        SplitRows[J].Index := EmittedList.Count + 1;
        EmittedList.Add(SplitRows[J]);
      end;
    end;

    Result.TotalExportedRows := EmittedList.Count;

    InvFS := TFormatSettings.Invariant;
    SBSched := TStringBuilder.Create(Integer(Min(Int64(EmittedList.Count) * 80, Int64(16 * 1024 * 1024))));
    SBSp := TStringBuilder.Create(Integer(Min(Int64(EmittedList.Count) * 8, Int64(4 * 1024 * 1024))));
    SBVx := TStringBuilder.Create(Integer(Min(Int64(EmittedList.Count) * 16, Int64(4 * 1024 * 1024))));
    SBVy := TStringBuilder.Create(Integer(Min(Int64(EmittedList.Count) * 16, Int64(4 * 1024 * 1024))));
    SBVz := TStringBuilder.Create(Integer(Min(Int64(EmittedList.Count) * 16, Int64(4 * 1024 * 1024))));
    try
      SBSched.AppendLine('# index species type_id mass_amu vx_Aps vy_Aps vz_Aps energy_eV theta_deg phi_deg');
      for I := 0 to EmittedList.Count - 1 do
      begin
        TmpRow := EmittedList[I];
        SBSched.AppendLine(Format('%d %s %d %.6f %.9g %.9g %.9g %.9g %.6f %.6f',
          [TmpRow.Index, TmpRow.SpeciesName, TmpRow.SpeciesTypeId, TmpRow.MassAmu,
           TmpRow.VxAps, TmpRow.VyAps, TmpRow.VzAps, TmpRow.EnergyEv,
           TmpRow.ThetaDeg, TmpRow.PhiDeg], InvFS));
        SBSp.AppendLine(IntToStr(TmpRow.SpeciesTypeId));
        SBVx.AppendLine(Format('%.9g', [TmpRow.VxAps], InvFS));
        SBVy.AppendLine(Format('%.9g', [TmpRow.VyAps], InvFS));
        SBVz.AppendLine(Format('%.9g', [TmpRow.VzAps], InvFS));
      end;

      WriteUtf8NoBom(Result.ImpactsSchedulePath, SBSched.ToString);
      WriteUtf8NoBom(TPath.Combine(AOutDir, 'impacts_sp.dat'), SBSp.ToString);
      WriteUtf8NoBom(TPath.Combine(AOutDir, 'impacts_vx.dat'), SBVx.ToString);
      WriteUtf8NoBom(TPath.Combine(AOutDir, 'impacts_vy.dat'), SBVy.ToString);
      WriteUtf8NoBom(TPath.Combine(AOutDir, 'impacts_vz.dat'), SBVz.ToString);
    finally
      SBVz.Free;
      SBVy.Free;
      SBVx.Free;
      SBSp.Free;
      SBSched.Free;
    end;

    ComputeProbeSummaryMetrics(AProject, ATransport, ASheath, Probe,
      IonToNeutral, ReflRatio, NegIonRatio, EdepEv, PStar);

    WriteArrivalSummaryJson(Result.SummaryJsonPath, AProject, ASheath, Probe, AProbeIndex,
      IonToNeutral, ReflRatio, NegIonRatio, EdepEv, PStar,
      ANumImpacts, Result.TotalExportedRows, ASeed);

    WriteDepositStreamScript(Result.DepositScriptPath, AProject, TypeList.ToArray,
      Result.TotalExportedRows, ASeed, IonToNeutral);
  finally
    TypeList.Free;
    TypeMap.Free;
    EmittedList.Free;
    JointList.Free;
    UsedStems.Free;
    NameCounts.Free;
    Ead2DList.Free;
    Ead3DList.Free;
  end;
end;

end.
