unit PVDCalc.Geometry;

interface

uses
  System.SysUtils, System.Math,
  PVDCalc.Types;

type
  TSourcePose = record
    Kind: TPvdSourceKind;
    CenterXMm: Double;
    CenterYMm: Double;
    LiftZMm: Double;
    TiltThetaRad: Double;
    TiltPhiRad: Double;
    TargetRadiusMm: Double;
  end;

  TChamberGeometry = record
    ChamberRadiusMm: Double;
    ChamberHeightMm: Double;
    WallAreaMm2: Double;
    ChimneyEnabled: Boolean;
    ChimneyRadiusMm: Double;
    ChimneyHeightMm: Double;
    ShutterOpen: Boolean;
    ShutterZMm: Double;
    SubstrateWidthXMm: Double;
    SubstrateWidthYMm: Double;
    HolderAreaMm2: Double;
    BladeEnabled: Boolean;
    BladeGapZMm: Double;
    BladeEdgeXMm: Double;
  end;

  TBladeTrajectory = record
    TimesSec: TArray<Double>;
    BladePosXMm: TArray<Double>;
  end;

  TGeometryHitKind = (ghNone, ghSubstrate, ghBlade, ghBladePlaneOpen,
    ghChimney, ghShutter, ghChamberWall, ghChamberTop);

  TGeometryHit = record
    Kind: TGeometryHitKind;
    DistanceMm: Double;
    PosMm: TVec3;
  end;

function TransformLocalToWorldPos(const APose: TSourcePose; const ALocalPos: TVec3): TVec3;
function TransformLocalToWorldDir(const APose: TSourcePose; const ALocalDir: TVec3): TVec3;
function InterpolateBladePosX(const ATraj: TBladeTrajectory; ATimeSec: Double): Double;
function TraceRayChamber(const AGeom: TChamberGeometry; const ASourcePose: TSourcePose;
  const AOriginMm, ADirUnit: TVec3; ABladeEdgeXMm: Double; ARecordBladePlane: Boolean): TGeometryHit;

implementation

const
  RAY_EPS_MM = 1.0e-7;
  DIR_EPS = 1.0e-15;
  QUAD_EPS = 1.0e-18;

procedure BuildSourceBasis(const APose: TSourcePose; out AEx, AEy, AEz: TVec3); inline;
var
  SinT, CosT, SinP, CosP: Double;
begin
  SinT := Sin(APose.TiltThetaRad);
  CosT := Cos(APose.TiltThetaRad);
  SinP := Sin(APose.TiltPhiRad);
  CosP := Cos(APose.TiltPhiRad);

  AEx := TVec3.Create(CosT * CosP, CosT * SinP, SinT);
  AEy := TVec3.Create(SinP, -CosP, 0.0);
  AEz := TVec3.Create(SinT * CosP, SinT * SinP, -CosT);
end;

function TransformLocalToWorldDir(const APose: TSourcePose; const ALocalDir: TVec3): TVec3;
var
  Ex, Ey, Ez: TVec3;
begin
  BuildSourceBasis(APose, Ex, Ey, Ez);
  Result.X := Ex.X * ALocalDir.X + Ey.X * ALocalDir.Y + Ez.X * ALocalDir.Z;
  Result.Y := Ex.Y * ALocalDir.X + Ey.Y * ALocalDir.Y + Ez.Y * ALocalDir.Z;
  Result.Z := Ex.Z * ALocalDir.X + Ey.Z * ALocalDir.Y + Ez.Z * ALocalDir.Z;
end;

function TransformLocalToWorldPos(const APose: TSourcePose; const ALocalPos: TVec3): TVec3;
var
  Offset: TVec3;
begin
  Offset := TransformLocalToWorldDir(APose, ALocalPos);
  Result.X := APose.CenterXMm + Offset.X;
  Result.Y := APose.CenterYMm + Offset.Y;
  Result.Z := APose.LiftZMm + Offset.Z;
end;

function InterpolateBladePosX(const ATraj: TBladeTrajectory; ATimeSec: Double): Double;
var
  N, Lo, Hi, Mid: Integer;
  Dt, Frac: Double;
begin
  N := Min(Length(ATraj.TimesSec), Length(ATraj.BladePosXMm));
  if N <= 0 then
    Exit(0.0);
  if (N = 1) or (ATimeSec <= ATraj.TimesSec[0]) then
    Exit(ATraj.BladePosXMm[0]);
  if ATimeSec >= ATraj.TimesSec[N - 1] then
    Exit(ATraj.BladePosXMm[N - 1]);

  Lo := 0;
  Hi := N - 1;
  while Hi - Lo > 1 do
  begin
    Mid := (Lo + Hi) shr 1;
    if ATraj.TimesSec[Mid] <= ATimeSec then
      Lo := Mid
    else
      Hi := Mid;
  end;

  Dt := ATraj.TimesSec[Hi] - ATraj.TimesSec[Lo];
  if Dt > 0.0 then
  begin
    Frac := (ATimeSec - ATraj.TimesSec[Lo]) / Dt;
    Result := ATraj.BladePosXMm[Lo] + Frac * (ATraj.BladePosXMm[Hi] - ATraj.BladePosXMm[Lo]);
  end
  else
    Result := ATraj.BladePosXMm[Lo];
end;

function TraceRayChamber(const AGeom: TChamberGeometry; const ASourcePose: TSourcePose;
  const AOriginMm, ADirUnit: TVec3; ABladeEdgeXMm: Double; ARecordBladePlane: Boolean): TGeometryHit;
var
  BestT, T, Hx, Hy, Hz, TopZ: Double;
  BestKind: TGeometryHitKind;
  A, B, C, Disc, SqrtDisc, T1, T2, ZLoc: Double;
  Ex, Ey, Ez, RelO, OLoc, DLoc: TVec3;
begin
  Result := Default(TGeometryHit);
  BestT := 1.0e300;
  BestKind := ghNone;

  TopZ := AGeom.ChamberHeightMm;
  if TopZ <= 0.0 then
    TopZ := Max(ASourcePose.LiftZMm * 1.5, 500.0)
  else
  begin
    ZLoc := ASourcePose.LiftZMm + Max(0.0, ASourcePose.TargetRadiusMm) * Abs(Sin(ASourcePose.TiltThetaRad)) + 1.0;
    if TopZ < ZLoc then
      TopZ := ZLoc;
  end;

  if ADirUnit.Z < -DIR_EPS then
  begin
    T := -AOriginMm.Z / ADirUnit.Z;
    if (T > RAY_EPS_MM) and (T < BestT) then
    begin
      Hx := AOriginMm.X + T * ADirUnit.X;
      Hy := AOriginMm.Y + T * ADirUnit.Y;
      BestT := T;
      if (AGeom.SubstrateWidthXMm > 0.0) and (AGeom.SubstrateWidthYMm > 0.0) and
         (Abs(Hx) <= 0.5 * AGeom.SubstrateWidthXMm) and
         (Abs(Hy) <= 0.5 * AGeom.SubstrateWidthYMm) then
        BestKind := ghSubstrate
      else
        BestKind := ghChamberWall;
    end;
  end;

  if AGeom.BladeEnabled and (AGeom.BladeGapZMm > 0.0) and (Abs(ADirUnit.Z) > DIR_EPS) then
  begin
    T := (AGeom.BladeGapZMm - AOriginMm.Z) / ADirUnit.Z;
    if (T > RAY_EPS_MM) and (T < BestT) then
    begin
      Hx := AOriginMm.X + T * ADirUnit.X;
      if Hx <= ABladeEdgeXMm then
      begin
        BestT := T;
        BestKind := ghBlade;
      end
      else if ARecordBladePlane and (ADirUnit.Z < 0.0) then
      begin
        BestT := T;
        BestKind := ghBladePlaneOpen;
      end;
    end;
  end;

  if (not AGeom.ShutterOpen) and (AGeom.ShutterZMm > 0.0) and (Abs(ADirUnit.Z) > DIR_EPS) then
  begin
    T := (AGeom.ShutterZMm - AOriginMm.Z) / ADirUnit.Z;
    if (T > RAY_EPS_MM) and (T < BestT) then
    begin
      BestT := T;
      BestKind := ghShutter;
    end;
  end;

  if AGeom.ChimneyEnabled and (AGeom.ChimneyRadiusMm > 0.0) and (AGeom.ChimneyHeightMm > 0.0) then
  begin
    BuildSourceBasis(ASourcePose, Ex, Ey, Ez);
    RelO := TVec3.Create(
      AOriginMm.X - ASourcePose.CenterXMm,
      AOriginMm.Y - ASourcePose.CenterYMm,
      AOriginMm.Z - ASourcePose.LiftZMm);
    OLoc := TVec3.Create(RelO.Dot(Ex), RelO.Dot(Ey), RelO.Dot(Ez));
    DLoc := TVec3.Create(ADirUnit.Dot(Ex), ADirUnit.Dot(Ey), ADirUnit.Dot(Ez));

    A := DLoc.X * DLoc.X + DLoc.Y * DLoc.Y;
    if A > QUAD_EPS then
    begin
      B := OLoc.X * DLoc.X + OLoc.Y * DLoc.Y;
      C := OLoc.X * OLoc.X + OLoc.Y * OLoc.Y - Sqr(AGeom.ChimneyRadiusMm);
      Disc := B * B - A * C;
      if Disc >= 0.0 then
      begin
        SqrtDisc := Sqrt(Disc);
        T1 := (-B - SqrtDisc) / A;
        if (T1 > RAY_EPS_MM) and (T1 < BestT) then
        begin
          ZLoc := OLoc.Z + T1 * DLoc.Z;
          if (ZLoc >= 0.0) and (ZLoc <= AGeom.ChimneyHeightMm) then
          begin
            BestT := T1;
            BestKind := ghChimney;
          end;
        end;
        T2 := (-B + SqrtDisc) / A;
        if (T2 > RAY_EPS_MM) and (T2 < BestT) then
        begin
          ZLoc := OLoc.Z + T2 * DLoc.Z;
          if (ZLoc >= 0.0) and (ZLoc <= AGeom.ChimneyHeightMm) then
          begin
            BestT := T2;
            BestKind := ghChimney;
          end;
        end;
      end;
    end;
  end;

  if ADirUnit.Z > DIR_EPS then
  begin
    T := (TopZ - AOriginMm.Z) / ADirUnit.Z;
    if (T > RAY_EPS_MM) and (T < BestT) then
    begin
      BestT := T;
      BestKind := ghChamberTop;
    end;
  end;

  if AGeom.ChamberRadiusMm > 0.0 then
  begin
    A := ADirUnit.X * ADirUnit.X + ADirUnit.Y * ADirUnit.Y;
    if A > QUAD_EPS then
    begin
      B := AOriginMm.X * ADirUnit.X + AOriginMm.Y * ADirUnit.Y;
      C := AOriginMm.X * AOriginMm.X + AOriginMm.Y * AOriginMm.Y - Sqr(AGeom.ChamberRadiusMm);
      Disc := B * B - A * C;
      if Disc >= 0.0 then
      begin
        SqrtDisc := Sqrt(Disc);
        T1 := (-B - SqrtDisc) / A;
        if (T1 > RAY_EPS_MM) and (T1 < BestT) then
        begin
          Hz := AOriginMm.Z + T1 * ADirUnit.Z;
          if (Hz >= -RAY_EPS_MM) and (Hz <= TopZ + RAY_EPS_MM) then
          begin
            BestT := T1;
            BestKind := ghChamberWall;
          end;
        end;
        T2 := (-B + SqrtDisc) / A;
        if (T2 > RAY_EPS_MM) and (T2 < BestT) then
        begin
          Hz := AOriginMm.Z + T2 * ADirUnit.Z;
          if (Hz >= -RAY_EPS_MM) and (Hz <= TopZ + RAY_EPS_MM) then
          begin
            BestT := T2;
            BestKind := ghChamberWall;
          end;
        end;
      end;
    end;
  end;

  if BestKind <> ghNone then
  begin
    Result.Kind := BestKind;
    Result.DistanceMm := BestT;
    Result.PosMm := TVec3.Create(
      AOriginMm.X + BestT * ADirUnit.X,
      AOriginMm.Y + BestT * ADirUnit.Y,
      AOriginMm.Z + BestT * ADirUnit.Z);
  end;
end;

end.
