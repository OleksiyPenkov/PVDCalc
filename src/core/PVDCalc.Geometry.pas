unit PVDCalc.Geometry;

interface

uses
  System.SysUtils, System.Math,
  PVDCalc.Types,
  PVDCalc.Mask;

type
  TSourcePose = record
    Kind: TPvdSourceKind;
    CenterXMm: Double;
    CenterYMm: Double;
    LiftZMm: Double;
    TiltThetaRad: Double;
    TiltPhiRad: Double;
    TargetRadiusMm: Double;
    HasChimneyOverride: Boolean;
    ChimneyEnabled: Boolean;
    ChimneyRadiusMm: Double;
    ChimneyHeightMm: Double;
    ChimneyBottomZMm: Double;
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
    ShutterModel: TShutterModel;
    ShutterDiskRadiusMm: Double;
    ShutterApertureRadiusMm: Double;
    ShutterAngleDeg: Double;
    ShutterMotion: TShutterMotionMode;
    CarouselEnabled: Boolean;
    CarouselOrbitRadiusMm: Double;
    HolderAngleDeg: Double;
    HolderMotion: TCarouselMotionMode;
    SubstrateWidthXMm: Double;
    SubstrateWidthYMm: Double;
    HolderAreaMm2: Double;
    BladeEnabled: Boolean;
    BladeGapZMm: Double;
    BladeEdgeXMm: Double;
    Masks: TArray<TCompiledMask>;
    SequentialSourceFilter: Boolean;
  end;

  TBladeTrajectory = record
    TimesSec: TArray<Double>;
    BladePosXMm: TArray<Double>;
  end;

  TAngleTrajectory = record
    TimesSec: TArray<Double>;
    AnglesDeg: TArray<Double>;
  end;

  TGeometryHitKind = (ghNone, ghSubstrate, ghBlade, ghBladePlaneOpen,
    ghChimney, ghShutter, ghChamberWall, ghChamberTop,
    ghMask, ghMaskPlaneRecord);

  TGeometryHit = record
    Kind: TGeometryHitKind;
    DistanceMm: Double;
    PosMm: TVec3;
    MaskIndex: Integer;
    MaskU: Double;
    MaskV: Double;
  end;

function TransformLocalToWorldPos(const APose: TSourcePose; const ALocalPos: TVec3): TVec3;
function TransformLocalToWorldDir(const APose: TSourcePose; const ALocalDir: TVec3): TVec3;
function InterpolateBladePosX(const ATraj: TBladeTrajectory; ATimeSec: Double): Double;
function InterpolateAngleDeg(const ATraj: TAngleTrajectory; ATimeSec: Double): Double;
procedure ResolveSourceChimney(const AGeom: TChamberGeometry; const APose: TSourcePose;
  out AEnabled: Boolean; out ARadiusMm, AHeightMm, ABottomZMm: Double);
procedure WorldToSubstrateLocalXY(const AGeom: TChamberGeometry;
  AWorldX, AWorldY, AHolderAngleRad: Double; out ALocalX, ALocalY: Double);
function ResolveCompiledMaskPlane(const AGeom: TChamberGeometry;
  const AAllSources: TArray<TSourcePose>; const AMask: TCompiledMask;
  AShutterAngleRad, AHolderAngleRad: Double;
  out AOrigin, AAxisU, AAxisV, ANormal: TVec3): Boolean;
function CompileMasksForGeometry(const AGeom: TChamberGeometry;
  const AAllSources: TArray<TSourcePose>; const AMasks: TArray<TMaskSpec>;
  const ARecordOnlyIndices: TArray<Integer> = nil): TArray<TCompiledMask>;
function TraceRayChamberEx(const AGeom: TChamberGeometry; const ASourcePose: TSourcePose;
  const AAllSources: TArray<TSourcePose>; const AOriginMm, ADirUnit: TVec3;
  ABladeEdgeXMm: Double; ARecordBladePlane: Boolean;
  AShutterAngleRad, AHolderAngleRad: Double;
  ARotateSubstrate: Boolean = False;
  AActiveSourceIdx: Integer = -1;
  AIgnoreMaskIdx: Integer = -1): TGeometryHit;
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

function InterpolateAngleDeg(const ATraj: TAngleTrajectory; ATimeSec: Double): Double;
var
  N, Lo, Hi, Mid: Integer;
  Dt, Frac: Double;
begin
  N := Min(Length(ATraj.TimesSec), Length(ATraj.AnglesDeg));
  if N <= 0 then
    Exit(0.0);
  if (N = 1) or (ATimeSec <= ATraj.TimesSec[0]) then
    Exit(ATraj.AnglesDeg[0]);
  if ATimeSec >= ATraj.TimesSec[N - 1] then
    Exit(ATraj.AnglesDeg[N - 1]);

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
    Result := ATraj.AnglesDeg[Lo] + Frac * (ATraj.AnglesDeg[Hi] - ATraj.AnglesDeg[Lo]);
  end
  else
    Result := ATraj.AnglesDeg[Lo];
end;

procedure ResolveSourceChimney(const AGeom: TChamberGeometry; const APose: TSourcePose;
  out AEnabled: Boolean; out ARadiusMm, AHeightMm, ABottomZMm: Double);
begin
  if APose.HasChimneyOverride then
  begin
    AEnabled := APose.ChimneyEnabled;
    if APose.ChimneyRadiusMm > 0.0 then
      ARadiusMm := APose.ChimneyRadiusMm
    else if AGeom.ChimneyRadiusMm > 0.0 then
      ARadiusMm := AGeom.ChimneyRadiusMm
    else
      ARadiusMm := 68.0;
    if APose.ChimneyHeightMm > 0.0 then
      AHeightMm := APose.ChimneyHeightMm
    else if AGeom.ChimneyHeightMm > 0.0 then
      AHeightMm := AGeom.ChimneyHeightMm
    else
      AHeightMm := 240.0;
    ABottomZMm := APose.ChimneyBottomZMm;
  end
  else
  begin
    AEnabled := AGeom.ChimneyEnabled;
    ARadiusMm := AGeom.ChimneyRadiusMm;
    AHeightMm := AGeom.ChimneyHeightMm;
    ABottomZMm := 0.0;
  end;
end;

procedure WorldToSubstrateLocalXY(const AGeom: TChamberGeometry;
  AWorldX, AWorldY, AHolderAngleRad: Double; out ALocalX, ALocalY: Double);
var
  CosH, SinH, Dx, Dy: Double;
begin
  if AGeom.CarouselEnabled and (AGeom.CarouselOrbitRadiusMm > 0.0) then
  begin
    CosH := Cos(AHolderAngleRad);
    SinH := Sin(AHolderAngleRad);
    Dx := AWorldX - AGeom.CarouselOrbitRadiusMm * CosH;
    Dy := AWorldY - AGeom.CarouselOrbitRadiusMm * SinH;
    ALocalX := Dx * CosH + Dy * SinH;
    ALocalY := -Dx * SinH + Dy * CosH;
  end
  else
  begin
    ALocalX := AWorldX;
    ALocalY := AWorldY;
  end;
end;

function ResolveCompiledMaskPlane(const AGeom: TChamberGeometry;
  const AAllSources: TArray<TSourcePose>; const AMask: TCompiledMask;
  AShutterAngleRad, AHolderAngleRad: Double;
  out AOrigin, AAxisU, AAxisV, ANormal: TVec3): Boolean;
var
  Ex, Ey, Ez, RotU, RotV: TVec3;
  CosR, SinR, Phi, ChimR, ChimH, ChimBotZ, ZVal, ZLoc: Double;
  SrcPose: TSourcePose;
  ChimEn: Boolean;
begin
  Result := False;
  AOrigin := TVec3.Create(0.0, 0.0, 0.0);
  AAxisU := TVec3.Create(1.0, 0.0, 0.0);
  AAxisV := TVec3.Create(0.0, 1.0, 0.0);
  ANormal := TVec3.Create(0.0, 0.0, 1.0);

  case AMask.Mount of
    mmShutter:
      begin
        if AGeom.ShutterZMm <= 0.0 then
          Exit(False);
        ZVal := AGeom.ShutterZMm + AMask.ZOffsetMm;
        ANormal := TVec3.Create(0.0, 0.0, 1.0);
        if AGeom.ShutterModel = shmRotaryAperture then
        begin
          CosR := Cos(AShutterAngleRad);
          SinR := Sin(AShutterAngleRad);
          AOrigin := TVec3.Create(
            AGeom.CarouselOrbitRadiusMm * CosR,
            AGeom.CarouselOrbitRadiusMm * SinR,
            ZVal);
          AAxisU := TVec3.Create(CosR, SinR, 0.0);
          AAxisV := TVec3.Create(-SinR, CosR, 0.0);
        end
        else
        begin
          AOrigin := TVec3.Create(AMask.CenterXMm, AMask.CenterYMm, ZVal);
          AAxisU := TVec3.Create(1.0, 0.0, 0.0);
          AAxisV := TVec3.Create(0.0, 1.0, 0.0);
        end;
        Result := True;
      end;

    mmSourceChimney:
      begin
        if (AMask.SourceIndex < 0) or (AMask.SourceIndex > High(AAllSources)) then
          Exit(False);
        SrcPose := AAllSources[AMask.SourceIndex];
        ResolveSourceChimney(AGeom, SrcPose, ChimEn, ChimR, ChimH, ChimBotZ);
        if ChimBotZ > 0.0 then
        begin
          ZVal := ChimBotZ + AMask.ZOffsetMm;
          AOrigin := TVec3.Create(SrcPose.CenterXMm, SrcPose.CenterYMm, ZVal);
          ANormal := TVec3.Create(0.0, 0.0, 1.0);
          if AGeom.CarouselEnabled and (Hypot(SrcPose.CenterXMm, SrcPose.CenterYMm) > 1.0e-6) then
          begin
            Phi := ArcTan2(SrcPose.CenterYMm, SrcPose.CenterXMm);
            AAxisU := TVec3.Create(Cos(Phi), Sin(Phi), 0.0);
            AAxisV := TVec3.Create(-Sin(Phi), Cos(Phi), 0.0);
          end
          else
          begin
            AAxisU := TVec3.Create(1.0, 0.0, 0.0);
            AAxisV := TVec3.Create(0.0, 1.0, 0.0);
          end;
        end
        else
        begin
          BuildSourceBasis(SrcPose, Ex, Ey, Ez);
          // Ez points downward and Ey points -Y at zero tilt; negate so +ZOffsetMm moves toward target and +v aligns with +Y
          ZLoc := ChimH - AMask.ZOffsetMm;
          AOrigin := TransformLocalToWorldPos(SrcPose, TVec3.Create(0.0, 0.0, ZLoc));
          AAxisU := Ex;
          AAxisV := Ey.Scale(-1.0);
          ANormal := Ez.Scale(-1.0);
        end;
        Result := True;
      end;

    mmStandaloneZ:
      begin
        if AMask.ZMm <= 0.0 then
          Exit(False);
        ANormal := TVec3.Create(0.0, 0.0, 1.0);
        if AMask.TrackHolderOrbit and AGeom.CarouselEnabled then
        begin
          CosR := Cos(AHolderAngleRad);
          SinR := Sin(AHolderAngleRad);
          AOrigin := TVec3.Create(
            (AGeom.CarouselOrbitRadiusMm + AMask.CenterXMm) * CosR - AMask.CenterYMm * SinR,
            (AGeom.CarouselOrbitRadiusMm + AMask.CenterXMm) * SinR + AMask.CenterYMm * CosR,
            AMask.ZMm);
          AAxisU := TVec3.Create(CosR, SinR, 0.0);
          AAxisV := TVec3.Create(-SinR, CosR, 0.0);
        end
        else
        begin
          AOrigin := TVec3.Create(AMask.CenterXMm, AMask.CenterYMm, AMask.ZMm);
          AAxisU := TVec3.Create(1.0, 0.0, 0.0);
          AAxisV := TVec3.Create(0.0, 1.0, 0.0);
        end;
        Result := True;
      end;
  end;

  if Result and (Abs(AMask.RotationRad) > 1.0e-12) then
  begin
    CosR := Cos(AMask.RotationRad);
    SinR := Sin(AMask.RotationRad);
    RotU := TVec3.Create(
      AAxisU.X * CosR + AAxisV.X * SinR,
      AAxisU.Y * CosR + AAxisV.Y * SinR,
      AAxisU.Z * CosR + AAxisV.Z * SinR);
    RotV := TVec3.Create(
      -AAxisU.X * SinR + AAxisV.X * CosR,
      -AAxisU.Y * SinR + AAxisV.Y * CosR,
      -AAxisU.Z * SinR + AAxisV.Z * CosR);
    AAxisU := RotU;
    AAxisV := RotV;
  end;
end;

function CompileMasksForGeometry(const AGeom: TChamberGeometry;
  const AAllSources: TArray<TSourcePose>; const AMasks: TArray<TMaskSpec>;
  const ARecordOnlyIndices: TArray<Integer>): TArray<TCompiledMask>;
var
  I, J, Count: Integer;
  IsRec: Boolean;
  Orig, AxU, AxV, Norm: TVec3;
begin
  SetLength(Result, Length(AMasks));
  Count := 0;
  for I := 0 to High(AMasks) do
  begin
    if not AMasks[I].Enabled then
      Continue;
    IsRec := False;
    for J := 0 to High(ARecordOnlyIndices) do
      if ARecordOnlyIndices[J] = I then
      begin
        IsRec := True;
        Break;
      end;
    Result[Count] := CompileMaskToSdf(AMasks[I], I, IsRec, MASK_SDF_RES);
    Result[Count].HasStaticPlane :=
      (not ((Result[Count].Mount = mmShutter) and (AGeom.ShutterModel = shmRotaryAperture))) and
      (not (Result[Count].TrackHolderOrbit and AGeom.CarouselEnabled)) and
      ResolveCompiledMaskPlane(AGeom, AAllSources, Result[Count], 0.0, 0.0, Orig, AxU, AxV, Norm);
    if Result[Count].HasStaticPlane then
    begin
      Result[Count].PlaneOrigin := Orig;
      Result[Count].AxisU := AxU;
      Result[Count].AxisV := AxV;
      Result[Count].PlaneNormal := Norm;
    end;
    Inc(Count);
  end;
  SetLength(Result, Count);
end;

function TraceRayChamberEx(const AGeom: TChamberGeometry; const ASourcePose: TSourcePose;
  const AAllSources: TArray<TSourcePose>; const AOriginMm, ADirUnit: TVec3;
  ABladeEdgeXMm: Double; ARecordBladePlane: Boolean;
  AShutterAngleRad, AHolderAngleRad: Double;
  ARotateSubstrate: Boolean = False;
  AActiveSourceIdx: Integer = -1;
  AIgnoreMaskIdx: Integer = -1): TGeometryHit;
var
  BestT, T, Hx, Hy, Hz, Lx, Ly, TopZ, ApX, ApY: Double;
  BestKind: TGeometryHitKind;
  BestMaskIdx: Integer;
  BestMaskU, BestMaskV: Double;
  A, B, C, Disc, SqrtDisc, T1, T2, ZLoc, DLocZ, ChimR, ChimH, ChimBotZ, ChimTopZ: Double;
  Ex, Ey, Ez, RelO, OLoc, DLoc: TVec3;
  MOrig, MAxU, MAxV, MNorm, MRel, MPt: TVec3;
  Denom, MU, MV, MR2: Double;
  K, M: Integer;
  ChimEn: Boolean;
  SrcPoseK: TSourcePose;
begin
  Result := Default(TGeometryHit);
  Result.MaskIndex := -1;
  BestT := 1.0e300;
  BestKind := ghNone;
  BestMaskIdx := -1;
  BestMaskU := 0.0;
  BestMaskV := 0.0;

  TopZ := AGeom.ChamberHeightMm;
  if TopZ <= 0.0 then
    TopZ := Max(ASourcePose.LiftZMm * 1.5, 500.0)
  else
  begin
    ZLoc := ASourcePose.LiftZMm + Max(0.0, ASourcePose.TargetRadiusMm) * Abs(Sin(ASourcePose.TiltThetaRad)) + 1.0;
    if TopZ < ZLoc then
      TopZ := ZLoc;
  end;
  for K := 0 to High(AAllSources) do
  begin
    ZLoc := AAllSources[K].LiftZMm + Max(0.0, AAllSources[K].TargetRadiusMm) * Abs(Sin(AAllSources[K].TiltThetaRad)) + 1.0;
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
      WorldToSubstrateLocalXY(AGeom, Hx, Hy, AHolderAngleRad, Lx, Ly);
      BestT := T;
      if (AGeom.SubstrateWidthXMm > 0.0) and (AGeom.SubstrateWidthYMm > 0.0) then
      begin
        if ARotateSubstrate then
        begin
          if (Lx * Lx + Ly * Ly) <= 0.25 * (Sqr(AGeom.SubstrateWidthXMm) + Sqr(AGeom.SubstrateWidthYMm)) then
            BestKind := ghSubstrate
          else
            BestKind := ghChamberWall;
        end
        else if (Abs(Lx) <= 0.5 * AGeom.SubstrateWidthXMm) and
                (Abs(Ly) <= 0.5 * AGeom.SubstrateWidthYMm) then
          BestKind := ghSubstrate
        else
          BestKind := ghChamberWall;
      end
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

  if (AGeom.ShutterZMm > 0.0) and (Abs(ADirUnit.Z) > DIR_EPS) then
  begin
    if AGeom.ShutterModel = shmRotaryAperture then
    begin
      T := (AGeom.ShutterZMm - AOriginMm.Z) / ADirUnit.Z;
      if (T > RAY_EPS_MM) and (T < BestT) then
      begin
        Hx := AOriginMm.X + T * ADirUnit.X;
        Hy := AOriginMm.Y + T * ADirUnit.Y;
        if Hx * Hx + Hy * Hy <= Sqr(AGeom.ShutterDiskRadiusMm) then
        begin
          ApX := AGeom.CarouselOrbitRadiusMm * Cos(AShutterAngleRad);
          ApY := AGeom.CarouselOrbitRadiusMm * Sin(AShutterAngleRad);
          if Sqr(Hx - ApX) + Sqr(Hy - ApY) > Sqr(AGeom.ShutterApertureRadiusMm) then
          begin
            BestT := T;
            BestKind := ghShutter;
          end;
        end;
      end;
    end
    else if not AGeom.ShutterOpen then
    begin
      T := (AGeom.ShutterZMm - AOriginMm.Z) / ADirUnit.Z;
      if (T > RAY_EPS_MM) and (T < BestT) then
      begin
        BestT := T;
        BestKind := ghShutter;
      end;
    end;
  end;

  for M := 0 to High(AGeom.Masks) do
  begin
    if M = AIgnoreMaskIdx then
      Continue;
    if (AGeom.Masks[M].Mount = mmSourceChimney) and AGeom.SequentialSourceFilter and
       (AActiveSourceIdx >= 0) and (AGeom.Masks[M].SourceIndex <> AActiveSourceIdx) then
      Continue;
    if (AGeom.Masks[M].Mount = mmShutter) and (AGeom.ShutterModel = shmStandard) and
       (not AGeom.ShutterOpen) then
      Continue;

    if AGeom.Masks[M].HasStaticPlane then
    begin
      MOrig := AGeom.Masks[M].PlaneOrigin;
      MAxU := AGeom.Masks[M].AxisU;
      MAxV := AGeom.Masks[M].AxisV;
      MNorm := AGeom.Masks[M].PlaneNormal;
    end
    else if not ResolveCompiledMaskPlane(AGeom, AAllSources, AGeom.Masks[M],
      AShutterAngleRad, AHolderAngleRad, MOrig, MAxU, MAxV, MNorm) then
      Continue;

    Denom := ADirUnit.Dot(MNorm);
    if Abs(Denom) <= DIR_EPS then
      Continue;
    MRel := TVec3.Create(MOrig.X - AOriginMm.X, MOrig.Y - AOriginMm.Y, MOrig.Z - AOriginMm.Z);
    T := MRel.Dot(MNorm) / Denom;
    if (T <= RAY_EPS_MM) or (T >= BestT) then
      Continue;

    MPt := TVec3.Create(
      AOriginMm.X + T * ADirUnit.X - MOrig.X,
      AOriginMm.Y + T * ADirUnit.Y - MOrig.Y,
      AOriginMm.Z + T * ADirUnit.Z - MOrig.Z);
    MU := MPt.Dot(MAxU);
    MV := MPt.Dot(MAxV);
    MR2 := MU * MU + MV * MV;

    if AGeom.Masks[M].RecordOnly then
    begin
      if (MR2 <= Sqr(AGeom.Masks[M].OuterRadiusMm)) or AGeom.Masks[M].BlockOutsideOuterRadius then
      begin
        BestT := T;
        BestKind := ghMaskPlaneRecord;
        BestMaskIdx := M;
        BestMaskU := MU;
        BestMaskV := MV;
      end;
    end
    else
    begin
      if not IsCompiledMaskOpen(AGeom.Masks[M], MU, MV) then
      begin
        BestT := T;
        BestKind := ghMask;
        BestMaskIdx := M;
        BestMaskU := MU;
        BestMaskV := MV;
      end;
    end;
  end;

  for K := 0 to High(AAllSources) do
  begin
    SrcPoseK := AAllSources[K];
    if SrcPoseK.TargetRadiusMm > 0.0 then
    begin
      BuildSourceBasis(SrcPoseK, Ex, Ey, Ez);
      RelO := TVec3.Create(
        AOriginMm.X - SrcPoseK.CenterXMm,
        AOriginMm.Y - SrcPoseK.CenterYMm,
        AOriginMm.Z - SrcPoseK.LiftZMm);
      DLocZ := ADirUnit.Dot(Ez);
      if Abs(DLocZ) > DIR_EPS then
      begin
        T1 := -RelO.Dot(Ez) / DLocZ;
        if (T1 > RAY_EPS_MM) and (T1 < BestT) then
        begin
          Hx := (RelO.X + T1 * ADirUnit.X) * Ex.X + (RelO.Y + T1 * ADirUnit.Y) * Ex.Y + (RelO.Z + T1 * ADirUnit.Z) * Ex.Z;
          Hy := (RelO.X + T1 * ADirUnit.X) * Ey.X + (RelO.Y + T1 * ADirUnit.Y) * Ey.Y + (RelO.Z + T1 * ADirUnit.Z) * Ey.Z;
          if Hx * Hx + Hy * Hy <= Sqr(SrcPoseK.TargetRadiusMm) then
          begin
            BestT := T1;
            BestKind := ghChamberWall;
          end;
        end;
      end;
    end;
    ResolveSourceChimney(AGeom, SrcPoseK, ChimEn, ChimR, ChimH, ChimBotZ);
    if not ChimEn or (ChimR <= 0.0) then
      Continue;

    if ChimBotZ > 0.0 then
    begin
      ChimTopZ := Max(SrcPoseK.LiftZMm + 5.0, ChimBotZ + Max(ChimH, 120.0));
      A := ADirUnit.X * ADirUnit.X + ADirUnit.Y * ADirUnit.Y;
      if A > QUAD_EPS then
      begin
        Hx := AOriginMm.X - SrcPoseK.CenterXMm;
        Hy := AOriginMm.Y - SrcPoseK.CenterYMm;
        B := Hx * ADirUnit.X + Hy * ADirUnit.Y;
        C := Hx * Hx + Hy * Hy - Sqr(ChimR);
        Disc := B * B - A * C;
        if Disc >= 0.0 then
        begin
          SqrtDisc := Sqrt(Disc);
          T1 := (-B - SqrtDisc) / A;
          if (T1 > RAY_EPS_MM) and (T1 < BestT) then
          begin
            Hz := AOriginMm.Z + T1 * ADirUnit.Z;
            if (Hz >= ChimBotZ) and (Hz <= ChimTopZ) then
            begin
              BestT := T1;
              BestKind := ghChimney;
            end;
          end;
          T2 := (-B + SqrtDisc) / A;
          if (T2 > RAY_EPS_MM) and (T2 < BestT) then
          begin
            Hz := AOriginMm.Z + T2 * ADirUnit.Z;
            if (Hz >= ChimBotZ) and (Hz <= ChimTopZ) then
            begin
              BestT := T2;
              BestKind := ghChimney;
            end;
          end;
        end;
      end;
    end
    else if ChimH > 0.0 then
    begin
      BuildSourceBasis(SrcPoseK, Ex, Ey, Ez);
      RelO := TVec3.Create(
        AOriginMm.X - SrcPoseK.CenterXMm,
        AOriginMm.Y - SrcPoseK.CenterYMm,
        AOriginMm.Z - SrcPoseK.LiftZMm);
      OLoc := TVec3.Create(RelO.Dot(Ex), RelO.Dot(Ey), RelO.Dot(Ez));
      DLoc := TVec3.Create(ADirUnit.Dot(Ex), ADirUnit.Dot(Ey), ADirUnit.Dot(Ez));

      A := DLoc.X * DLoc.X + DLoc.Y * DLoc.Y;
      if A > QUAD_EPS then
      begin
        B := OLoc.X * DLoc.X + OLoc.Y * DLoc.Y;
        C := OLoc.X * OLoc.X + OLoc.Y * OLoc.Y - Sqr(ChimR);
        Disc := B * B - A * C;
        if Disc >= 0.0 then
        begin
          SqrtDisc := Sqrt(Disc);
          T1 := (-B - SqrtDisc) / A;
          if (T1 > RAY_EPS_MM) and (T1 < BestT) then
          begin
            ZLoc := OLoc.Z + T1 * DLoc.Z;
            if (ZLoc >= 0.0) and (ZLoc <= ChimH) then
            begin
              BestT := T1;
              BestKind := ghChimney;
            end;
          end;
          T2 := (-B + SqrtDisc) / A;
          if (T2 > RAY_EPS_MM) and (T2 < BestT) then
          begin
            ZLoc := OLoc.Z + T2 * DLoc.Z;
            if (ZLoc >= 0.0) and (ZLoc <= ChimH) then
            begin
              BestT := T2;
              BestKind := ghChimney;
            end;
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
    Result.MaskIndex := BestMaskIdx;
    Result.MaskU := BestMaskU;
    Result.MaskV := BestMaskV;
    Result.PosMm := TVec3.Create(
      AOriginMm.X + BestT * ADirUnit.X,
      AOriginMm.Y + BestT * ADirUnit.Y,
      AOriginMm.Z + BestT * ADirUnit.Z);
  end;
end;

function TraceRayChamber(const AGeom: TChamberGeometry; const ASourcePose: TSourcePose;
  const AOriginMm, ADirUnit: TVec3; ABladeEdgeXMm: Double; ARecordBladePlane: Boolean): TGeometryHit;
begin
  Result := TraceRayChamberEx(AGeom, ASourcePose, [ASourcePose], AOriginMm, ADirUnit,
    ABladeEdgeXMm, ARecordBladePlane, DegToRad(AGeom.ShutterAngleDeg), DegToRad(AGeom.HolderAngleDeg));
end;

end.
