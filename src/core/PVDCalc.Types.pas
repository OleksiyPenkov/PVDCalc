unit PVDCalc.Types;

interface

uses
  System.SysUtils, System.IOUtils, System.Math;

const
  KB_SI = 1.380649e-23;
  KB_EV_PER_K = 8.617333262e-5;
  E_CHARGE_C = 1.602176634e-19;
  AMU_KG = 1.66053906660e-27;
  ME_KG = 9.1093837015e-31;
  EPS0_SI = 8.8541878128e-12;
  BOHR_ANGSTROM = 0.529177210903;
  COULOMB_EV_ANGSTROM = 14.39964547842567;

type
  TVec3 = record
    X, Y, Z: Double;
    class function Create(AX, AY, AZ: Double): TVec3; static; inline;
    function Add(const AOther: TVec3): TVec3; inline;
    function Sub(const AOther: TVec3): TVec3; inline;
    function Scale(AScalar: Double): TVec3; inline;
    function Dot(const AOther: TVec3): Double; inline;
    function Cross(const AOther: TVec3): TVec3; inline;
    function Norm: Double; inline;
    function Normalized: TVec3;
  end;

  TPvdSourceKind = (pskMagnetron, pskEvaporator);
  TSubstrateMotion = (smStatic, smRotate);
  TStaticFilterMode = (sfmAdaptiveLight, sfmAdaptiveStrong, sfmAxisymmetricAuto, sfmBoth, sfmOff);
  TShutterModel = (shmStandard, shmRotaryAperture);
  TShutterMotionMode = (smmFixed, smmContinuousSpin, smmTrajectory);
  TCarouselMotionMode = (cmmFixed, cmmContinuousOrbit, cmmTrajectory);
  TSourceMode = (srmSequential, srmCosputter);
  TBiasMode = (bmFloating, bmDC, bmPulsedDC, bmRF);
  TPotentialModel = (pmZBL, pmKrC);
  TSpeciesKind = (skTargetNeutral, skReflectedGas, skPositiveIon, skNegativeIon, skCxNeutral);

  TSpeciesFluxPair = record
    SpeciesName: string;
    Kind: TSpeciesKind;
    AtomicNumberZ: Integer;
    MassAmu: Double;
    ChargeSign: ShortInt;
    FluxPerS: Double;
  end;

  TProbeSpeciesEad = record
    SpeciesName: string;
    Kind: TSpeciesKind;
    MassAmu: Double;
    ChargeSign: ShortInt;
    FluxMm2S: Double;
    MeanEnergyEv: Double;
    MeanPolarRad: Double;
    Counts3D: TArray<Double>;
  end;

  TProbeEad3D = record
    Name: string;
    XMm, YMm, RadiusMm: Double;
    NumEnergyBins, NumPolarBins, NumAzimuthBins: Integer;
    EnergyEdgesEv, PolarEdgesRad, AzimuthEdgesRad: TArray<Double>;
    Species: TArray<TProbeSpeciesEad>;
  end;

  TXoshiro256 = record
  private
    FState: array[0..3] of UInt64;
  public
    procedure Seed(ASeed: UInt64);
    function NextUInt64: UInt64;
    function NextDouble: Double; inline;
    procedure Jump;
  end;

function IsDepositingMetalSpecies(AKind: TSpeciesKind; const AName: string): Boolean; inline;
function NmToAngstrom(ANm: Double): Double; inline;
function AngstromToNm(AAngstrom: Double): Double; inline;
function MTorrToPa(AMTorr: Double): Double; inline;
function PaToMTorr(APa: Double): Double; inline;
function PressureToDensityMm3(APressurePa, ATempK: Double): Double;
function EvToVelocityMmPerUs(AEnergyEv, AMassAmu: Double): Double;
function VelocityMmPerUsToEv(AVelMmPerUs, AMassAmu: Double): Double;
function EvToVelocityAps(AEnergyEv, AMassAmu: Double): Double; inline;
function VelocityApsToEv(AVelAps, AMassAmu: Double): Double; inline;
function DeriveStreamSeed(ABaseSeed, AIndex: UInt64): UInt64;
function ResolveDataFilePath(const AFileName: string): string;

implementation

const
  PA_PER_MTORR = 101325.0 / 760000.0;
  INV_2_POW_53 = 1.0 / 9007199254740992.0;

class function TVec3.Create(AX, AY, AZ: Double): TVec3;
begin
  Result.X := AX;
  Result.Y := AY;
  Result.Z := AZ;
end;

function TVec3.Add(const AOther: TVec3): TVec3;
begin
  Result.X := X + AOther.X;
  Result.Y := Y + AOther.Y;
  Result.Z := Z + AOther.Z;
end;

function TVec3.Sub(const AOther: TVec3): TVec3;
begin
  Result.X := X - AOther.X;
  Result.Y := Y - AOther.Y;
  Result.Z := Z - AOther.Z;
end;

function TVec3.Scale(AScalar: Double): TVec3;
begin
  Result.X := X * AScalar;
  Result.Y := Y * AScalar;
  Result.Z := Z * AScalar;
end;

function TVec3.Dot(const AOther: TVec3): Double;
begin
  Result := X * AOther.X + Y * AOther.Y + Z * AOther.Z;
end;

function TVec3.Cross(const AOther: TVec3): TVec3;
begin
  Result.X := Y * AOther.Z - Z * AOther.Y;
  Result.Y := Z * AOther.X - X * AOther.Z;
  Result.Z := X * AOther.Y - Y * AOther.X;
end;

function TVec3.Norm: Double;
begin
  Result := Sqrt(X * X + Y * Y + Z * Z);
end;

function TVec3.Normalized: TVec3;
var
  Len: Double;
begin
  Len := Norm;
  if Len > 0.0 then
    Result := Scale(1.0 / Len)
  else
    Result := TVec3.Create(0.0, 0.0, 0.0);
end;

{$IFOPT Q+}{$DEFINE PVDCALC_HAD_Q}{$Q-}{$ENDIF}
{$IFOPT R+}{$DEFINE PVDCALC_HAD_R}{$R-}{$ENDIF}
function SplitMix64Next(var AState: UInt64): UInt64; inline;
var
  Z: UInt64;
begin
  AState := AState + UInt64($9E3779B97F4A7C15);
  Z := AState;
  Z := (Z xor (Z shr 30)) * UInt64($BF58476D1CE4E5B9);
  Z := (Z xor (Z shr 27)) * UInt64($94D049BB133111EB);
  Result := Z xor (Z shr 31);
end;

function RotL64(const X: UInt64; K: Integer): UInt64; inline;
begin
  Result := (X shl K) or (X shr (64 - K));
end;

procedure TXoshiro256.Seed(ASeed: UInt64);
var
  SmState: UInt64;
begin
  SmState := ASeed;
  FState[0] := SplitMix64Next(SmState);
  FState[1] := SplitMix64Next(SmState);
  FState[2] := SplitMix64Next(SmState);
  FState[3] := SplitMix64Next(SmState);
  if (FState[0] = 0) and (FState[1] = 0) and (FState[2] = 0) and (FState[3] = 0) then
    FState[0] := UInt64($9E3779B97F4A7C15);
end;

function TXoshiro256.NextUInt64: UInt64;
var
  T: UInt64;
begin
  Result := RotL64(FState[1] * 5, 7) * 9;
  T := FState[1] shl 17;

  FState[2] := FState[2] xor FState[0];
  FState[3] := FState[3] xor FState[1];
  FState[1] := FState[1] xor FState[2];
  FState[0] := FState[0] xor FState[3];

  FState[2] := FState[2] xor T;
  FState[3] := RotL64(FState[3], 45);
end;

function TXoshiro256.NextDouble: Double;
begin
  Result := Double(NextUInt64 shr 11) * INV_2_POW_53;
end;

procedure TXoshiro256.Jump;
const
  JUMP_POLY: array[0..3] of UInt64 = (
    UInt64($180EC6D33CFD0ABA),
    UInt64($D5A61266F0C9392C),
    UInt64($A9582618E03FC9AA),
    UInt64($39ABDC4529B1661C)
  );
var
  S0, S1, S2, S3: UInt64;
  I, B: Integer;
begin
  S0 := 0;
  S1 := 0;
  S2 := 0;
  S3 := 0;
  for I := 0 to 3 do
  begin
    for B := 0 to 63 do
    begin
      if (JUMP_POLY[I] and (UInt64(1) shl B)) <> 0 then
      begin
        S0 := S0 xor FState[0];
        S1 := S1 xor FState[1];
        S2 := S2 xor FState[2];
        S3 := S3 xor FState[3];
      end;
      NextUInt64;
    end;
  end;
  FState[0] := S0;
  FState[1] := S1;
  FState[2] := S2;
  FState[3] := S3;
end;
{$IFDEF PVDCALC_HAD_Q}{$Q+}{$UNDEF PVDCALC_HAD_Q}{$ENDIF}
{$IFDEF PVDCALC_HAD_R}{$R+}{$UNDEF PVDCALC_HAD_R}{$ENDIF}

function IsDepositingMetalSpecies(AKind: TSpeciesKind; const AName: string): Boolean;
begin
  Result := (AKind = skTargetNeutral) and
    (not SameText(AName, 'O')) and
    (not SameText(AName, 'O-')) and
    (not SameText(AName, 'N'));
end;

function NmToAngstrom(ANm: Double): Double;
begin
  Result := ANm * 10.0;
end;

function AngstromToNm(AAngstrom: Double): Double;
begin
  Result := AAngstrom * 0.1;
end;

function MTorrToPa(AMTorr: Double): Double;
begin
  Result := AMTorr * PA_PER_MTORR;
end;

function PaToMTorr(APa: Double): Double;
begin
  Result := APa / PA_PER_MTORR;
end;

function PressureToDensityMm3(APressurePa, ATempK: Double): Double;
begin
  if APressurePa <= 0.0 then
    Exit(0.0);
  if ATempK <= 0.0 then
    raise EArgumentOutOfRangeException.Create('Temperature must be positive');
  Result := (APressurePa / (KB_SI * ATempK)) * 1.0e-9;
end;

function EvToVelocityMmPerUs(AEnergyEv, AMassAmu: Double): Double;
begin
  if AMassAmu <= 0.0 then
    raise EArgumentOutOfRangeException.Create('Mass must be positive');
  if AEnergyEv <= 0.0 then
    Exit(0.0);
  Result := Sqrt((2.0 * AEnergyEv * E_CHARGE_C) / (AMassAmu * AMU_KG)) * 1.0e-3;
end;

function VelocityMmPerUsToEv(AVelMmPerUs, AMassAmu: Double): Double;
var
  VelMs: Double;
begin
  if AMassAmu <= 0.0 then
    raise EArgumentOutOfRangeException.Create('Mass must be positive');
  VelMs := AVelMmPerUs * 1.0e3;
  Result := 0.5 * (AMassAmu * AMU_KG) * VelMs * VelMs / E_CHARGE_C;
end;

function EvToVelocityAps(AEnergyEv, AMassAmu: Double): Double;
begin
  Result := EvToVelocityMmPerUs(AEnergyEv, AMassAmu) * 10.0;
end;

function VelocityApsToEv(AVelAps, AMassAmu: Double): Double;
begin
  Result := VelocityMmPerUsToEv(AVelAps * 0.1, AMassAmu);
end;

function DeriveStreamSeed(ABaseSeed, AIndex: UInt64): UInt64;
{$IFOPT Q+}{$DEFINE PVDCALC_SEED_HAD_Q}{$Q-}{$ENDIF}
{$IFOPT R+}{$DEFINE PVDCALC_SEED_HAD_R}{$R-}{$ENDIF}
var
  S, IdxMix: UInt64;
begin
  IdxMix := AIndex xor UInt64($D1B54A32D192ED03);
  S := ABaseSeed xor SplitMix64Next(IdxMix);
  Result := SplitMix64Next(S);
{$IFDEF PVDCALC_SEED_HAD_R}{$R+}{$UNDEF PVDCALC_SEED_HAD_R}{$ENDIF}
{$IFDEF PVDCALC_SEED_HAD_Q}{$Q+}{$UNDEF PVDCALC_SEED_HAD_Q}{$ENDIF}
end;

function ResolveDataFilePath(const AFileName: string): string;
var
  ExeDir: string;
  Candidates: array[0..4] of string;
  I: Integer;
begin
  if TPath.IsPathRooted(AFileName) then
    Exit(AFileName);

  ExeDir := ExtractFilePath(ParamStr(0));
  Candidates[0] := TPath.Combine(TPath.Combine(ExeDir, 'data'), AFileName);
  Candidates[1] := TPath.GetFullPath(TPath.Combine(TPath.Combine(ExeDir, '..\..\data'), AFileName));
  Candidates[2] := TPath.GetFullPath(TPath.Combine(TPath.Combine(ExeDir, '..\..\..\..\data'), AFileName));
  Candidates[3] := TPath.GetFullPath(TPath.Combine('..\..\data', AFileName));
  Candidates[4] := TPath.GetFullPath(TPath.Combine('data', AFileName));

  for I := Low(Candidates) to High(Candidates) do
    if TFile.Exists(Candidates[I]) then
      Exit(Candidates[I]);

  Result := Candidates[0];
end;

end.
