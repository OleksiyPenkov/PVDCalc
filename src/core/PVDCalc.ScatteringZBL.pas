unit PVDCalc.ScatteringZBL;

interface

uses
  System.SysUtils, System.Math, System.SyncObjs,
  PVDCalc.Types;

const
  ZBL_LUT_ENERGY_BINS = 256;
  ZBL_LUT_B_BINS = 256;

type
  TScatteringPairLUT = record
    ProjZ: Integer;
    GasZ: Integer;
    ProjMassAmu: Double;
    GasMassAmu: Double;
    Potential: TPotentialModel;
    ChiMinRad: Double;
    LogEcmMin: Double;
    LogEcmMax: Double;
    BMaxAngstrom: TArray<Double>;
    GridChi: TArray<Double>;
    function SigmaTotAtEnergyMm2(AEcmEv: Double): Double;
    function BMaxAtEnergyAngstrom(AEcmEv: Double): Double;
    function LookupChiRad(AEcmEv, ABNorm: Double): Double;
  end;

  TMultiGasMixture = record
    GasZ: array[0..2] of Integer;
    GasMassAmu: array[0..2] of Double;
    PartialDensityMm3: array[0..2] of Double;
    GasTempK: Double;
  end;

function CreateMultiGasMixture(APressureArPa, APressureO2Pa, APressureN2Pa,
  AGasTempK: Double): TMultiGasMixture;

function BuildScatteringLUT(AProjZ: Integer; AProjMass: Double;
  AGasZ: Integer; AGasMass: Double; APotential: TPotentialModel;
  AChiMinDeg: Double = 1.0): TScatteringPairLUT;

function SampleMaxwellianGasVelocityMmPerUs(var ARng: TXoshiro256;
  AGasMassAmu, AGasTempK: Double): TVec3;

procedure CollideBinary3D(var ARng: TXoshiro256; const ALut: TScatteringPairLUT;
  var AVProjMmUs: TVec3; AGasTempK: Double);

procedure CollideBinary3DWithGasVel(var ARng: TXoshiro256; const ALut: TScatteringPairLUT;
  var AVProjMmUs: TVec3; var AVGasMmUs: TVec3);

function NegativeIonStripCrossSectionMm2(const ASpecies: string;
  AEnergyEv: Double; AGasMassAmu: Double = 0.0): Double;

implementation

const
  LUT_ECM_MIN_EV = 0.005;
  LUT_ECM_MAX_EV = 2000.0;
  ANGSTROM2_TO_MM2 = 1.0e-14;
  GM_ORDER = 16;
  GM_HALF_ORDER = GM_ORDER div 2;
  EXP_CUTOFF = -700.0;

  GAS_Z_AR = 18;
  GAS_Z_O2 = 8;
  GAS_Z_N2 = 7;
  GAS_MASS_AR_AMU = 39.948;
  GAS_MASS_O2_AMU = 31.998;
  GAS_MASS_N2_AMU = 28.014;

type
  TGaussMehlerNodes = record
    CosPhi: array[0..GM_HALF_ORDER - 1] of Double;
    SinPhi: array[0..GM_HALF_ORDER - 1] of Double;
  end;

  TPotentialParams = record
    CoulombFactorEvA: Double;
    InvScreenLengthA: Double;
    Potential: TPotentialModel;
  end;

  TLutCacheEntry = record
    ChiMinDeg: Double;
    Lut: TScatteringPairLUT;
  end;

var
  GLutLock: TCriticalSection;
  GLutCache: TArray<TLutCacheEntry>;

function InitGaussMehlerNodes: TGaussMehlerNodes;
var
  K: Integer;
  Phi: Double;
begin
  for K := 0 to GM_HALF_ORDER - 1 do
  begin
    Phi := (2 * K + 1) * Pi / (2.0 * GM_ORDER);
    Result.CosPhi[K] := Cos(Phi);
    Result.SinPhi[K] := Sin(Phi);
  end;
end;

function ComputeScreeningLengthAngstrom(AZ1, AZ2: Integer;
  APotential: TPotentialModel): Double;
begin
  case APotential of
    pmZBL:
      Result := (0.8853 * BOHR_ANGSTROM) / (Power(AZ1, 0.23) + Power(AZ2, 0.23));
    pmKrC:
      Result := (0.8853 * BOHR_ANGSTROM) / Power(Sqrt(AZ1) + Sqrt(AZ2), 2.0 / 3.0);
  else
    raise EArgumentOutOfRangeException.Create('Unsupported potential model');
  end;
end;

function SafeExp(AX: Double): Double; inline;
begin
  if AX > EXP_CUTOFF then
    Result := Exp(AX)
  else
    Result := 0.0;
end;

function EvalPotentialEv(const AParams: TPotentialParams; AR: Double): Double; inline;
var
  X, Phi: Double;
begin
  X := AR * AParams.InvScreenLengthA;
  case AParams.Potential of
    pmZBL:
      Phi := 0.1818 * SafeExp(-3.2 * X) +
             0.5099 * SafeExp(-0.9423 * X) +
             0.2802 * SafeExp(-0.4028 * X) +
             0.02817 * SafeExp(-0.2016 * X);
    pmKrC:
      Phi := 0.190945 * SafeExp(-0.278544 * X) +
             0.473674 * SafeExp(-0.637174 * X) +
             0.335381 * SafeExp(-1.919249 * X);
  else
    Phi := 0.0;
  end;
  Result := (AParams.CoulombFactorEvA / AR) * Phi;
end;

procedure EvalPotentialAndDerivEv(const AParams: TPotentialParams; AR: Double;
  out AV, ADvDr: Double); inline;
var
  X, E1, E2, E3, E4, Phi, DPhi, InvR: Double;
begin
  X := AR * AParams.InvScreenLengthA;
  case AParams.Potential of
    pmZBL:
      begin
        E1 := 0.1818 * SafeExp(-3.2 * X);
        E2 := 0.5099 * SafeExp(-0.9423 * X);
        E3 := 0.2802 * SafeExp(-0.4028 * X);
        E4 := 0.02817 * SafeExp(-0.2016 * X);
        Phi := E1 + E2 + E3 + E4;
        DPhi := -(3.2 * E1 + 0.9423 * E2 + 0.4028 * E3 + 0.2016 * E4);
      end;
    pmKrC:
      begin
        E1 := 0.190945 * SafeExp(-0.278544 * X);
        E2 := 0.473674 * SafeExp(-0.637174 * X);
        E3 := 0.335381 * SafeExp(-1.919249 * X);
        Phi := E1 + E2 + E3;
        DPhi := -(0.278544 * E1 + 0.637174 * E2 + 1.919249 * E3);
      end;
  else
    Phi := 0.0;
    DPhi := 0.0;
  end;

  InvR := 1.0 / AR;
  AV := AParams.CoulombFactorEvA * InvR * Phi;
  ADvDr := AParams.CoulombFactorEvA * InvR * (DPhi * AParams.InvScreenLengthA - Phi * InvR);
end;

function SolveClosestApproachAngstrom(const AParams: TPotentialParams;
  AEcmEv, ABAngstrom: Double): Double;
var
  RLo, RHi, R, RNew, B2, InvE, V, DvDr, FVal, FDeriv: Double;
  Iter: Integer;
begin
  B2 := ABAngstrom * ABAngstrom;
  InvE := 1.0 / AEcmEv;

  if ABAngstrom > 0.0 then
    RLo := ABAngstrom
  else
  begin
    RLo := Min(1.0 / AParams.InvScreenLengthA, 0.1 * AParams.CoulombFactorEvA * InvE);
    if RLo <= 0.0 then
      RLo := 1.0e-6;
    Iter := 0;
    while (Iter < 200) and (RLo > 1.0e-300) and ((1.0 - EvalPotentialEv(AParams, RLo) * InvE) >= 0.0) do
    begin
      RLo := RLo * 0.5;
      Inc(Iter);
    end;
  end;

  RHi := Max(ABAngstrom * 1.05, RLo * 2.0);
  if RHi < 1.0e-6 then
    RHi := 1.0e-6;
  Iter := 0;
  while (Iter < 200) and (RHi < 1.0e300) and ((1.0 - EvalPotentialEv(AParams, RHi) * InvE - B2 / (RHi * RHi)) <= 0.0) do
  begin
    RHi := RHi * 2.0;
    Inc(Iter);
  end;

  R := 0.5 * (RLo + RHi);
  for Iter := 1 to 80 do
  begin
    EvalPotentialAndDerivEv(AParams, R, V, DvDr);
    FVal := 1.0 - V * InvE - B2 / (R * R);
    if FVal < 0.0 then
      RLo := R
    else
      RHi := R;

    if (Abs(FVal) < 1.0e-14) or ((RHi - RLo) <= 1.0e-13 * Max(1.0, R)) then
      Break;

    FDeriv := -DvDr * InvE + (2.0 * B2) / (R * R * R);
    if FDeriv > 0.0 then
      RNew := R - FVal / FDeriv
    else
      RNew := 0.5 * (RLo + RHi);

    if (RNew > RLo) and (RNew < RHi) then
      R := RNew
    else
      R := 0.5 * (RLo + RHi);
  end;

  Result := R;
end;

function ComputeChiRad(const AParams: TPotentialParams;
  const ANodes: TGaussMehlerNodes; AEcmEv, ABAngstrom: Double): Double;
var
  R0, Alpha, Alpha2, InvE, SumVal, C, R, V, Denom: Double;
  K: Integer;
begin
  if ABAngstrom <= 0.0 then
    Exit(Pi);

  R0 := SolveClosestApproachAngstrom(AParams, AEcmEv, ABAngstrom);
  Alpha := ABAngstrom / R0;
  Alpha2 := Alpha * Alpha;
  InvE := 1.0 / AEcmEv;

  SumVal := 0.0;
  for K := 0 to GM_HALF_ORDER - 1 do
  begin
    C := ANodes.CosPhi[K];
    R := R0 / C;
    V := EvalPotentialEv(AParams, R);
    Denom := 1.0 - V * InvE - Alpha2 * C * C;
    if Denom < 1.0e-30 then
      Denom := 1.0e-30;
    SumVal := SumVal + ANodes.SinPhi[K] / Sqrt(Denom);
  end;

  Result := Pi - ((2.0 * Pi * Alpha) / GM_ORDER) * SumVal;
  if Result < 0.0 then
    Result := 0.0
  else if Result > Pi then
    Result := Pi;
end;

function FindBMaxAngstrom(const AParams: TPotentialParams;
  const ANodes: TGaussMehlerNodes; AEcmEv, AChiMinRad: Double): Double;
var
  BLo, BHi, BMid, ChiMid: Double;
  Iter: Integer;
begin
  BLo := 0.0;
  BHi := 1.0;
  Iter := 0;
  while (ComputeChiRad(AParams, ANodes, AEcmEv, BHi) > AChiMinRad) and (Iter < 60) do
  begin
    BLo := BHi;
    BHi := BHi * 2.0;
    Inc(Iter);
  end;

  for Iter := 1 to 64 do
  begin
    BMid := 0.5 * (BLo + BHi);
    ChiMid := ComputeChiRad(AParams, ANodes, AEcmEv, BMid);
    if ChiMid > AChiMinRad then
      BLo := BMid
    else
      BHi := BMid;
    if (BHi - BLo) <= 1.0e-12 * Max(1.0, BHi) then
      Break;
  end;

  Result := 0.5 * (BLo + BHi);
end;

function TScatteringPairLUT.BMaxAtEnergyAngstrom(AEcmEv: Double): Double;
var
  FE, T: Double;
  I0, I1: Integer;
begin
  if Length(BMaxAngstrom) = 0 then
    Exit(0.0);

  if (AEcmEv <= 0.0) or IsNan(AEcmEv) or IsInfinite(AEcmEv) then
    Exit(BMaxAngstrom[0]);

  FE := ((Ln(AEcmEv) - LogEcmMin) / (LogEcmMax - LogEcmMin)) * (ZBL_LUT_ENERGY_BINS - 1);
  if (not (FE > 0.0)) then
    Exit(BMaxAngstrom[0]);
  if FE >= ZBL_LUT_ENERGY_BINS - 1 then
    Exit(BMaxAngstrom[ZBL_LUT_ENERGY_BINS - 1]);

  I0 := Trunc(FE);
  I1 := I0 + 1;
  T := FE - I0;
  Result := BMaxAngstrom[I0] * (1.0 - T) + BMaxAngstrom[I1] * T;
end;

function TScatteringPairLUT.SigmaTotAtEnergyMm2(AEcmEv: Double): Double;
var
  BMax: Double;
begin
  BMax := BMaxAtEnergyAngstrom(AEcmEv);
  Result := Pi * BMax * BMax * ANGSTROM2_TO_MM2;
end;

function TScatteringPairLUT.LookupChiRad(AEcmEv, ABNorm: Double): Double;
var
  FE, TE, BNorm, FB, TB: Double;
  IE0, IE1, IB0, IB1, Row0, Row1: Integer;
  C00, C01, C10, C11, C0, C1: Double;
begin
  if Length(GridChi) = 0 then
    Exit(0.0);

  if (AEcmEv <= 0.0) or IsNan(AEcmEv) or IsInfinite(AEcmEv) then
    FE := 0.0
  else
  begin
    FE := ((Ln(AEcmEv) - LogEcmMin) / (LogEcmMax - LogEcmMin)) * (ZBL_LUT_ENERGY_BINS - 1);
    if (not (FE >= 0.0)) then
      FE := 0.0
    else if FE > ZBL_LUT_ENERGY_BINS - 1 then
      FE := ZBL_LUT_ENERGY_BINS - 1;
  end;

  IE0 := Trunc(FE);
  if IE0 >= ZBL_LUT_ENERGY_BINS - 1 then
  begin
    IE0 := ZBL_LUT_ENERGY_BINS - 1;
    IE1 := IE0;
    TE := 0.0;
  end
  else
  begin
    IE1 := IE0 + 1;
    TE := FE - IE0;
  end;

  if IsNan(ABNorm) or IsInfinite(ABNorm) then
    BNorm := 0.0
  else
    BNorm := EnsureRange(ABNorm, 0.0, 1.0);
  FB := (BNorm * BNorm) * (ZBL_LUT_B_BINS - 1);
  IB0 := Trunc(FB);
  if IB0 >= ZBL_LUT_B_BINS - 1 then
  begin
    IB0 := ZBL_LUT_B_BINS - 1;
    IB1 := IB0;
    TB := 0.0;
  end
  else
  begin
    IB1 := IB0 + 1;
    TB := FB - IB0;
  end;

  Row0 := IE0 * ZBL_LUT_B_BINS;
  Row1 := IE1 * ZBL_LUT_B_BINS;
  C00 := GridChi[Row0 + IB0];
  C01 := GridChi[Row0 + IB1];
  C10 := GridChi[Row1 + IB0];
  C11 := GridChi[Row1 + IB1];

  C0 := C00 * (1.0 - TB) + C01 * TB;
  C1 := C10 * (1.0 - TB) + C11 * TB;
  Result := C0 * (1.0 - TE) + C1 * TE;
end;

function CreateMultiGasMixture(APressureArPa, APressureO2Pa, APressureN2Pa,
  AGasTempK: Double): TMultiGasMixture;
begin
  if AGasTempK <= 0.0 then
    raise EArgumentOutOfRangeException.Create('Gas temperature must be positive');

  Result.GasZ[0] := GAS_Z_AR;
  Result.GasZ[1] := GAS_Z_O2;
  Result.GasZ[2] := GAS_Z_N2;

  Result.GasMassAmu[0] := GAS_MASS_AR_AMU;
  Result.GasMassAmu[1] := GAS_MASS_O2_AMU;
  Result.GasMassAmu[2] := GAS_MASS_N2_AMU;

  Result.PartialDensityMm3[0] := PressureToDensityMm3(APressureArPa, AGasTempK);
  Result.PartialDensityMm3[1] := PressureToDensityMm3(APressureO2Pa, AGasTempK);
  Result.PartialDensityMm3[2] := PressureToDensityMm3(APressureN2Pa, AGasTempK);

  Result.GasTempK := AGasTempK;
end;

function FindLutCacheIndex(AProjZ: Integer; AProjMass: Double;
  AGasZ: Integer; AGasMass: Double; APotential: TPotentialModel;
  AChiMinDeg: Double): Integer;
var
  CIdx: Integer;
begin
  for CIdx := 0 to High(GLutCache) do
  begin
    if (GLutCache[CIdx].Lut.ProjZ = AProjZ) and
       (GLutCache[CIdx].Lut.GasZ = AGasZ) and
       (GLutCache[CIdx].Lut.Potential = APotential) and
       (GLutCache[CIdx].Lut.ProjMassAmu = AProjMass) and
       (GLutCache[CIdx].Lut.GasMassAmu = AGasMass) and
       (GLutCache[CIdx].ChiMinDeg = AChiMinDeg) then
      Exit(CIdx);
  end;
  Result := -1;
end;

function BuildScatteringLUT(AProjZ: Integer; AProjMass: Double;
  AGasZ: Integer; AGasMass: Double; APotential: TPotentialModel;
  AChiMinDeg: Double): TScatteringPairLUT;
const
  MAX_LUT_CACHE = 64;
var
  Params: TPotentialParams;
  Nodes: TGaussMehlerNodes;
  IE, IB, RowOffset, CIdx, CacheLen: Integer;
  LogE, EcmEv, BMax, SVal, BVal: Double;
  Entry: TLutCacheEntry;
begin
  if (AProjZ <= 0) or (AGasZ <= 0) then
    raise EArgumentOutOfRangeException.Create('Atomic numbers must be positive');
  if (AProjMass <= 0.0) or (AGasMass <= 0.0) then
    raise EArgumentOutOfRangeException.Create('Atomic masses must be positive');
  if (AChiMinDeg <= 0.0) or (AChiMinDeg >= 180.0) then
    raise EArgumentOutOfRangeException.Create('Minimum scattering angle must be in (0, 180) degrees');

  GLutLock.Acquire;
  try
    CIdx := FindLutCacheIndex(AProjZ, AProjMass, AGasZ, AGasMass, APotential, AChiMinDeg);
    if CIdx >= 0 then
    begin
      Result := GLutCache[CIdx].Lut;
      Result.BMaxAngstrom := Copy(GLutCache[CIdx].Lut.BMaxAngstrom);
      Result.GridChi := Copy(GLutCache[CIdx].Lut.GridChi);
      Exit;
    end;
  finally
    GLutLock.Release;
  end;

  Result.ProjZ := AProjZ;
  Result.GasZ := AGasZ;
  Result.ProjMassAmu := AProjMass;
  Result.GasMassAmu := AGasMass;
  Result.Potential := APotential;
  Result.ChiMinRad := DegToRad(AChiMinDeg);
  Result.LogEcmMin := Ln(LUT_ECM_MIN_EV);
  Result.LogEcmMax := Ln(LUT_ECM_MAX_EV);

  SetLength(Result.BMaxAngstrom, ZBL_LUT_ENERGY_BINS);
  SetLength(Result.GridChi, ZBL_LUT_ENERGY_BINS * ZBL_LUT_B_BINS);

  Params.CoulombFactorEvA := Double(AProjZ) * Double(AGasZ) * COULOMB_EV_ANGSTROM;
  if ((AGasZ = GAS_Z_O2) and (AGasMass > 24.0)) or
     ((AGasZ = GAS_Z_N2) and (AGasMass > 20.0)) then
    Params.CoulombFactorEvA := Params.CoulombFactorEvA * 2.0;
  if (AProjZ = 7) and (AProjMass > 20.0) then
    Params.CoulombFactorEvA := Params.CoulombFactorEvA * 2.0;
  Params.InvScreenLengthA := 1.0 / ComputeScreeningLengthAngstrom(AProjZ, AGasZ, APotential);
  Params.Potential := APotential;
  Nodes := InitGaussMehlerNodes;

  for IE := 0 to ZBL_LUT_ENERGY_BINS - 1 do
  begin
    LogE := Result.LogEcmMin +
      (Result.LogEcmMax - Result.LogEcmMin) * (IE / (ZBL_LUT_ENERGY_BINS - 1));
    EcmEv := Exp(LogE);

    BMax := FindBMaxAngstrom(Params, Nodes, EcmEv, Result.ChiMinRad);
    Result.BMaxAngstrom[IE] := BMax;

    RowOffset := IE * ZBL_LUT_B_BINS;
    Result.GridChi[RowOffset] := Pi;
    for IB := 1 to ZBL_LUT_B_BINS - 2 do
    begin
      SVal := IB / (ZBL_LUT_B_BINS - 1);
      BVal := BMax * Sqrt(SVal);
      Result.GridChi[RowOffset + IB] := ComputeChiRad(Params, Nodes, EcmEv, BVal);
    end;
    Result.GridChi[RowOffset + ZBL_LUT_B_BINS - 1] := Result.ChiMinRad;
  end;

  GLutLock.Acquire;
  try
    if FindLutCacheIndex(AProjZ, AProjMass, AGasZ, AGasMass, APotential, AChiMinDeg) < 0 then
    begin
      CacheLen := Length(GLutCache);
      if CacheLen >= MAX_LUT_CACHE then
      begin
        for CIdx := 0 to CacheLen - 2 do
          GLutCache[CIdx] := GLutCache[CIdx + 1];
        CIdx := CacheLen - 1;
      end
      else
      begin
        SetLength(GLutCache, CacheLen + 1);
        CIdx := CacheLen;
      end;
      Entry.ChiMinDeg := AChiMinDeg;
      Entry.Lut := Result;
      Entry.Lut.BMaxAngstrom := Copy(Result.BMaxAngstrom);
      Entry.Lut.GridChi := Copy(Result.GridChi);
      GLutCache[CIdx] := Entry;
    end;
  finally
    GLutLock.Release;
  end;
end;

function SampleMaxwellianGasVelocityMmPerUs(var ARng: TXoshiro256;
  AGasMassAmu, AGasTempK: Double): TVec3;
var
  SigmaV, U1, U2, U3, U4, R1, R2, Theta1, Theta2: Double;
begin
  if AGasMassAmu <= 0.0 then
    raise EArgumentOutOfRangeException.Create('Gas mass must be positive');
  if AGasTempK <= 0.0 then
    Exit(TVec3.Create(0.0, 0.0, 0.0));

  SigmaV := Sqrt((KB_SI * AGasTempK) / (AGasMassAmu * AMU_KG)) * 1.0e-3;

  U1 := ARng.NextDouble;
  if U1 < 1.0e-300 then
    U1 := 1.0e-300;
  U2 := ARng.NextDouble;

  U3 := ARng.NextDouble;
  if U3 < 1.0e-300 then
    U3 := 1.0e-300;
  U4 := ARng.NextDouble;

  R1 := Sqrt(-2.0 * Ln(U1));
  Theta1 := 2.0 * Pi * U2;
  R2 := Sqrt(-2.0 * Ln(U3));
  Theta2 := 2.0 * Pi * U4;

  Result.X := SigmaV * R1 * Cos(Theta1);
  Result.Y := SigmaV * R1 * Sin(Theta1);
  Result.Z := SigmaV * R2 * Cos(Theta2);
end;

procedure CollideBinary3DWithGasVel(var ARng: TXoshiro256; const ALut: TScatteringPairLUT;
  var AVProjMmUs: TVec3; var AVGasMmUs: TVec3);
var
  Mp, Mg, MTot, InvMTot, MuAmu: Double;
  Vcm, GVec, E3, RefAxis, E1, E2, GPrime: TVec3;
  RelSpeed, EcmEv, BNorm, Chi, Psi, CosChi, SinChi, CosPsi, SinPsi: Double;
begin
  Mp := ALut.ProjMassAmu;
  Mg := ALut.GasMassAmu;
  MTot := Mp + Mg;
  InvMTot := 1.0 / MTot;

  Vcm := AVProjMmUs.Scale(Mp * InvMTot).Add(AVGasMmUs.Scale(Mg * InvMTot));
  GVec := AVProjMmUs.Sub(AVGasMmUs);
  RelSpeed := GVec.Norm;
  if RelSpeed <= 1.0e-15 then
    Exit;

  MuAmu := (Mp * Mg) * InvMTot;
  EcmEv := VelocityMmPerUsToEv(RelSpeed, MuAmu);
  BNorm := Sqrt(ARng.NextDouble);
  Chi := ALut.LookupChiRad(EcmEv, BNorm);
  Psi := 2.0 * Pi * ARng.NextDouble;

  E3 := GVec.Scale(1.0 / RelSpeed);
  if Abs(E3.Z) < 0.9 then
    RefAxis := TVec3.Create(0.0, 0.0, 1.0)
  else
    RefAxis := TVec3.Create(1.0, 0.0, 0.0);

  E1 := RefAxis.Cross(E3).Normalized;
  E2 := E3.Cross(E1);

  CosChi := Cos(Chi);
  SinChi := Sin(Chi);
  CosPsi := Cos(Psi);
  SinPsi := Sin(Psi);

  GPrime := E3.Scale(CosChi)
    .Add(E1.Scale(SinChi * CosPsi))
    .Add(E2.Scale(SinChi * SinPsi))
    .Scale(RelSpeed);

  AVProjMmUs := Vcm.Add(GPrime.Scale(Mg * InvMTot));
  AVGasMmUs := Vcm.Sub(GPrime.Scale(Mp * InvMTot));
end;

procedure CollideBinary3D(var ARng: TXoshiro256; const ALut: TScatteringPairLUT;
  var AVProjMmUs: TVec3; AGasTempK: Double);
var
  VGas: TVec3;
begin
  VGas := SampleMaxwellianGasVelocityMmPerUs(ARng, ALut.GasMassAmu, AGasTempK);
  CollideBinary3DWithGasVel(ARng, ALut, AVProjMmUs, VGas);
end;

function NegativeIonStripCrossSectionMm2(const ASpecies: string;
  AEnergyEv: Double; AGasMassAmu: Double = 0.0): Double;
var
  SpeciesTrimmed: string;
  ThresholdEv, SigmaMaxA2, EHalfEv, ProjMass, EcmEv, DeltaE, SigmaA2: Double;
begin
  if AEnergyEv <= 0.0 then
    Exit(0.0);

  SpeciesTrimmed := Trim(ASpecies);
  if SameText(SpeciesTrimmed, 'O-') then
  begin
    ThresholdEv := 1.461;
    SigmaMaxA2 := 8.5;
    EHalfEv := 35.0;
    ProjMass := 15.999;
  end
  else if SameText(SpeciesTrimmed, 'CN-') then
  begin
    ThresholdEv := 3.862;
    SigmaMaxA2 := 6.5;
    EHalfEv := 50.0;
    ProjMass := 26.018;
  end
  else
    Exit(0.0);

  if AGasMassAmu > 0.0 then
    EcmEv := AEnergyEv * (AGasMassAmu / (ProjMass + AGasMassAmu))
  else
    EcmEv := AEnergyEv;

  DeltaE := EcmEv - ThresholdEv;
  if DeltaE <= 0.0 then
    Exit(0.0);

  SigmaA2 := SigmaMaxA2 * (DeltaE / (DeltaE + EHalfEv)) *
    Sqrt(DeltaE / (DeltaE + ThresholdEv));
  Result := SigmaA2 * ANGSTROM2_TO_MM2;
end;

initialization
  GLutLock := TCriticalSection.Create;

finalization
  GLutCache := nil;
  FreeAndNil(GLutLock);

end.
