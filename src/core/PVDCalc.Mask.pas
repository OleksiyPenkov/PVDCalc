unit PVDCalc.Mask;

interface

uses
  System.SysUtils, System.Math, System.Generics.Collections,
  PVDCalc.Types;

const
  MASK_SDF_RES = 256;
  MAX_COMPILED_MASKS = 16;
  MAX_MASK_CROSSINGS = 4;
  DEFAULT_MAX_MASK_PACKETS = 2000000;
  MASK_SDF_EXTENT_PAD = 1.02;

type
  TMaskMountKind = (mmShutter, mmSourceChimney, mmStandaloneZ);
  TMaskShapeKind = (mskSlitProfile, mskPolarProfile, mskRadialContour, mskPolygon, mskGrid2D);
  TMaskPolarity = (mpApertureCutout, mpShadowBlocker);
  TMaskTargetKind = (mtkUniform, mtkLinear1D, mtkPolynomial1D, mtkTable1D, mtkMap2D);
  TMaskAxis1D = (mtaX, mtaY, mtaRadial);
  TMaskProfileMode = (mpmRelative, mpmAbsolute);
  TMaskMultiSourceMode = (msSingleSource, msPerChimney, msSharedShutter);
  TMaskCosputterObjective = (mcoPerSource, mcoCombinedSum);

  TMaskPoint2D = record
    U, V: Double;
  end;

  TMaskLoop2D = TArray<TMaskPoint2D>;

  TMaskSlitKnot = record
    U, VMin, VMax: Double;
  end;

  TMaskPolarKnot = record
    R, OpenAngleDeg: Double;
  end;

  TMaskCadMountSpec = record
    FlangeMarginMm: Double;
    BoltCount: Integer;
    BoltCircleRadiusMm: Double;
    BoltHoleDiameterMm: Double;
    BoltPhaseDeg: Double;
    AlignmentNotch: Boolean;
  end;

  TMaskSpec = record
    Id: string;
    Name: string;
    Enabled: Boolean;
    Mount: TMaskMountKind;
    SourceIndex: Integer;
    ZMm: Double;
    ZOffsetMm: Double;
    CenterXMm: Double;
    CenterYMm: Double;
    OuterRadiusMm: Double;
    RotationDeg: Double;
    TrackHolderOrbit: Boolean;
    BlockOutsideOuterRadius: Boolean;
    Polarity: TMaskPolarity;
    NumStruts: Integer;
    StrutWidthMm: Double;
    StrutPhaseDeg: Double;
    ShapeKind: TMaskShapeKind;
    SymmetricSlit: Boolean;
    SlitKnots: TArray<TMaskSlitKnot>;
    PolarNumSectors: Integer;
    PolarPhaseDeg: Double;
    PolarKnots: TArray<TMaskPolarKnot>;
    ContourOffsetU: Double;
    ContourOffsetV: Double;
    ContourRadii: TArray<Double>;
    PolygonLoops: TArray<TMaskLoop2D>;
    GridNu: Integer;
    GridNv: Integer;
    GridHalfExtentMm: Double;
    GridOpen: TArray<Byte>;
    CadMount: TMaskCadMountSpec;
  end;

  TCompiledMask = record
    SourceMaskIndex: Integer;
    SourceIndex: Integer;
    Mount: TMaskMountKind;
    Polarity: TMaskPolarity;
    BlockOutsideOuterRadius: Boolean;
    TrackShutterAngle: Boolean;
    TrackHolderOrbit: Boolean;
    RecordOnly: Boolean;
    ZMm: Double;
    ZOffsetMm: Double;
    CenterXMm: Double;
    CenterYMm: Double;
    OuterRadiusMm: Double;
    RotationRad: Double;
    PlaneOrigin: TVec3;
    AxisU: TVec3;
    AxisV: TVec3;
    PlaneNormal: TVec3;
    HasStaticPlane: Boolean;
    GridRes: Integer;
    HalfExtentMm: Double;
    InvCellSize: Double;
    Sdf: TArray<Single>;
  end;

  TMaskHitPacket = packed record
    SubX: Single;
    SubY: Single;
    WeightA: Single;
    Meta: UInt32;
    PackedMaskIdx: UInt32;
    U: array[0..3] of Single;
    V: array[0..3] of Single;
  end;

  TMaskTargetSpec = record
    TargetKind: TMaskTargetKind;
    Axis1D: TMaskAxis1D;
    ProfileMode: TMaskProfileMode;
    BaseThicknessA: Double;
    LinearSlopePerMm: Double;
    PolyCoeffs: TArray<Double>;
    Table1DPosMm: TArray<Double>;
    Table1DVal: TArray<Double>;
    Map2DNx: Integer;
    Map2DNy: Integer;
    Map2DWidthXMm: Double;
    Map2DWidthYMm: Double;
    Map2DVal: TArray<Double>;
    UseCircularRoi: Boolean;
    RoiRadiusMm: Double;
    RoiEdgeMarginMm: Double;
    RoiXMinMm: Double;
    RoiXMaxMm: Double;
    RoiYMinMm: Double;
    RoiYMaxMm: Double;
    HasExplicitRectRoi: Boolean;
  end;

  TMaskDesignSettings = record
    Target: TMaskTargetSpec;
    MultiSourceMode: TMaskMultiSourceMode;
    CosputterObjective: TMaskCosputterObjective;
    SelectedSources: TArray<Integer>;
    Mount: TMaskMountKind;
    AutoSelectShape: Boolean;
    ShapeKind: TMaskShapeKind;
    Polarity: TMaskPolarity;
    ZMm: Double;
    ZOffsetMm: Double;
    OuterRadiusMm: Double;
    MinFeatureWidthMm: Double;
    FrameMarginMm: Double;
    MinTransmission: Double;
    WeightRms: Double;
    WeightPv: Double;
    WeightTrans: Double;
    WeightFlux: Double;
    WeightSmooth: Double;
    NumKnots: Integer;
    PolarNumSectors: Integer;
    GridRes2D: Integer;
    NumStruts: Integer;
    StrutWidthMm: Double;
    Particles: Int64;
    MaxMaskPackets: Integer;
    VerifyFullMc: Boolean;
    UseGPU: Boolean;
    CadMount: TMaskCadMountSpec;
  end;

function MaskMountToStr(AMount: TMaskMountKind): string;
function StrToMaskMount(const AStr: string): TMaskMountKind;
function MaskShapeToStr(AShape: TMaskShapeKind): string;
function StrToMaskShape(const AStr: string): TMaskShapeKind;
function MaskPolarityToStr(APolarity: TMaskPolarity): string;
function StrToMaskPolarity(const AStr: string): TMaskPolarity;
function MaskTargetKindToStr(AKind: TMaskTargetKind): string;
function StrToMaskTargetKind(const AStr: string): TMaskTargetKind;
function MaskAxis1DToStr(AAxis: TMaskAxis1D): string;
function StrToMaskAxis1D(const AStr: string): TMaskAxis1D;
function MaskProfileModeToStr(AMode: TMaskProfileMode): string;
function StrToMaskProfileMode(const AStr: string): TMaskProfileMode;
function MaskMultiSourceModeToStr(AMode: TMaskMultiSourceMode): string;
function StrToMaskMultiSourceMode(const AStr: string): TMaskMultiSourceMode;
function MaskCosputterObjectiveToStr(AObj: TMaskCosputterObjective): string;
function StrToMaskCosputterObjective(const AStr: string): TMaskCosputterObjective;

function CreateDefaultCadMountSpec(AOuterRadiusMm: Double): TMaskCadMountSpec;
function CreateDefaultMaskSpec(AMount: TMaskMountKind; AOuterRadiusMm: Double = 55.0): TMaskSpec;
function CreateDefaultMaskTargetSpec: TMaskTargetSpec;
function CreateDefaultMaskDesignSettings: TMaskDesignSettings;

function CloneMaskSpec(const ASrc: TMaskSpec): TMaskSpec;
function CloneMaskSpecs(const ASrc: TArray<TMaskSpec>): TArray<TMaskSpec>;
function CloneMaskDesignSettings(const ASrc: TMaskDesignSettings): TMaskDesignSettings;

function EvalSlitBounds(const AKnots: TArray<TMaskSlitKnot>; AU: Double; out AVMin, AVMax: Double): Boolean;
function EvalPolarOpenAngleDeg(const AKnots: TArray<TMaskPolarKnot>; AR: Double): Double;
function EvalRadialContourRadius(const ARadii: TArray<Double>; AAngleRad: Double): Double;
function PointInPolygonEvenOdd(const ALoops: TArray<TMaskLoop2D>; AU, AV: Double): Boolean;
function IsPointInStruts(const AMask: TMaskSpec; AU, AV: Double): Boolean;
function IsMaskPointOpenAnalytic(const AMask: TMaskSpec; AU, AV: Double): Boolean;

function CompileMaskToSdf(const AMask: TMaskSpec; ASourceMaskIdx: Integer;
  ARecordOnly: Boolean = False; AGridRes: Integer = MASK_SDF_RES): TCompiledMask;
function SampleCompiledMaskSdf(const ACompiled: TCompiledMask; AU, AV: Double): Double;
function IsCompiledMaskOpen(const ACompiled: TCompiledMask; AU, AV: Double): Boolean;

function ExtractMaskContours2D(const AMask: TMaskSpec; ASamplesPerEdge: Integer = 128): TArray<TMaskLoop2D>;

procedure EnforceSlitMachinability(var AKnots: TArray<TMaskSlitKnot>;
  AOuterRadiusMm, AFrameMarginMm, AMinFeatureMm: Double; ASymmetric: Boolean);
procedure EnforcePolarMachinability(var AKnots: TArray<TMaskPolarKnot>;
  ANumSectors: Integer; AOuterRadiusMm, AFrameMarginMm, AMinFeatureMm: Double);

function PackMaskHitPacketMeta(ASourceIdx, ACrossCount, AFlags: Integer): UInt32; inline;
procedure UnpackMaskHitPacketMeta(AMeta: UInt32; out ASourceIdx, ACrossCount, AFlags: Integer); inline;
function PackMaskIndices(const AIdx: array of Byte): UInt32;
function UnpackMaskIndex(APacked: UInt32; ASlot: Integer): Integer; inline;

implementation

const
  INF_DIST = 1.0e20;
  DP_TOL_MM = 0.02;

function MaskMountToStr(AMount: TMaskMountKind): string;
begin
  case AMount of
    mmShutter: Result := 'shutter';
    mmSourceChimney: Result := 'chimney';
    mmStandaloneZ: Result := 'standalone';
  else
    Result := 'shutter';
  end;
end;

function StrToMaskMount(const AStr: string): TMaskMountKind;
var
  S: string;
begin
  S := LowerCase(Trim(AStr));
  if (S = 'chimney') or (S = 'source_chimney') or (S = 'mm_source_chimney') then
    Result := mmSourceChimney
  else if (S = 'standalone') or (S = 'standalone_z') or (S = 'fixed') or (S = 'mm_standalone_z') then
    Result := mmStandaloneZ
  else
    Result := mmShutter;
end;

function MaskShapeToStr(AShape: TMaskShapeKind): string;
begin
  case AShape of
    mskSlitProfile: Result := 'slit';
    mskPolarProfile: Result := 'polar';
    mskRadialContour: Result := 'contour';
    mskPolygon: Result := 'polygon';
    mskGrid2D: Result := 'grid2d';
  else
    Result := 'slit';
  end;
end;

function StrToMaskShape(const AStr: string): TMaskShapeKind;
var
  S: string;
begin
  S := LowerCase(Trim(AStr));
  if (S = 'polar') or (S = 'butterfly') or (S = 'msk_polar') then
    Result := mskPolarProfile
  else if (S = 'contour') or (S = 'radial_contour') or (S = 'radial') then
    Result := mskRadialContour
  else if (S = 'polygon') or (S = 'poly') or (S = 'imported') then
    Result := mskPolygon
  else if (S = 'grid') or (S = 'grid2d') or (S = '2d_grid') then
    Result := mskGrid2D
  else
    Result := mskSlitProfile;
end;

function MaskPolarityToStr(APolarity: TMaskPolarity): string;
begin
  case APolarity of
    mpApertureCutout: Result := 'aperture';
    mpShadowBlocker: Result := 'blocker';
  else
    Result := 'aperture';
  end;
end;

function StrToMaskPolarity(const AStr: string): TMaskPolarity;
var
  S: string;
begin
  S := LowerCase(Trim(AStr));
  if (S = 'blocker') or (S = 'shadow') or (S = 'shadow_blocker') then
    Result := mpShadowBlocker
  else
    Result := mpApertureCutout;
end;

function MaskTargetKindToStr(AKind: TMaskTargetKind): string;
begin
  case AKind of
    mtkUniform: Result := 'uniform';
    mtkLinear1D: Result := 'linear';
    mtkPolynomial1D: Result := 'poly';
    mtkTable1D: Result := 'table1d';
    mtkMap2D: Result := 'map2d';
  else
    Result := 'uniform';
  end;
end;

function StrToMaskTargetKind(const AStr: string): TMaskTargetKind;
var
  S: string;
begin
  S := LowerCase(Trim(AStr));
  if (S = 'linear') or (S = 'linear1d') then
    Result := mtkLinear1D
  else if (S = 'poly') or (S = 'polynomial') or (S = 'polynomial1d') then
    Result := mtkPolynomial1D
  else if (S = 'table') or (S = 'table1d') or (S = 'csv1d') then
    Result := mtkTable1D
  else if (S = 'map2d') or (S = 'csv2d') or (S = '2d') then
    Result := mtkMap2D
  else
    Result := mtkUniform;
end;

function MaskAxis1DToStr(AAxis: TMaskAxis1D): string;
begin
  case AAxis of
    mtaX: Result := 'x';
    mtaY: Result := 'y';
    mtaRadial: Result := 'r';
  else
    Result := 'x';
  end;
end;

function StrToMaskAxis1D(const AStr: string): TMaskAxis1D;
var
  S: string;
begin
  S := LowerCase(Trim(AStr));
  if S = 'y' then
    Result := mtaY
  else if (S = 'r') or (S = 'radial') then
    Result := mtaRadial
  else
    Result := mtaX;
end;

function MaskProfileModeToStr(AMode: TMaskProfileMode): string;
begin
  case AMode of
    mpmRelative: Result := 'relative';
    mpmAbsolute: Result := 'absolute';
  else
    Result := 'relative';
  end;
end;

function StrToMaskProfileMode(const AStr: string): TMaskProfileMode;
var
  S: string;
begin
  S := LowerCase(Trim(AStr));
  if (S = 'abs') or (S = 'absolute') then
    Result := mpmAbsolute
  else
    Result := mpmRelative;
end;

function MaskMultiSourceModeToStr(AMode: TMaskMultiSourceMode): string;
begin
  case AMode of
    msSingleSource: Result := 'single';
    msPerChimney: Result := 'per_chimney';
    msSharedShutter: Result := 'shared_shutter';
  else
    Result := 'single';
  end;
end;

function StrToMaskMultiSourceMode(const AStr: string): TMaskMultiSourceMode;
var
  S: string;
begin
  S := LowerCase(Trim(AStr));
  if (S = 'per_chimney') or (S = 'chimneys') or (S = 'independent') then
    Result := msPerChimney
  else if (S = 'shared_shutter') or (S = 'shared') or (S = 'joint') then
    Result := msSharedShutter
  else
    Result := msSingleSource;
end;

function MaskCosputterObjectiveToStr(AObj: TMaskCosputterObjective): string;
begin
  case AObj of
    mcoPerSource: Result := 'per_source';
    mcoCombinedSum: Result := 'combined_sum';
  else
    Result := 'per_source';
  end;
end;

function StrToMaskCosputterObjective(const AStr: string): TMaskCosputterObjective;
var
  S: string;
begin
  S := LowerCase(Trim(AStr));
  if (S = 'combined') or (S = 'combined_sum') or (S = 'sum') then
    Result := mcoCombinedSum
  else
    Result := mcoPerSource;
end;

function CreateDefaultCadMountSpec(AOuterRadiusMm: Double): TMaskCadMountSpec;
begin
  Result := Default(TMaskCadMountSpec);
  Result.FlangeMarginMm := 8.0;
  Result.BoltCount := 6;
  Result.BoltCircleRadiusMm := Max(5.0, AOuterRadiusMm + 4.0);
  Result.BoltHoleDiameterMm := 3.5;
  Result.BoltPhaseDeg := 0.0;
  Result.AlignmentNotch := True;
end;

function CreateDefaultMaskSpec(AMount: TMaskMountKind; AOuterRadiusMm: Double): TMaskSpec;
begin
  Result := Default(TMaskSpec);
  Result.Id := 'mask_0';
  Result.Name := 'Mask 0';
  Result.Enabled := True;
  Result.Mount := AMount;
  Result.SourceIndex := 0;
  Result.ZMm := 45.0;
  Result.ZOffsetMm := 0.0;
  Result.CenterXMm := 0.0;
  Result.CenterYMm := 0.0;
  Result.OuterRadiusMm := Max(1.0, AOuterRadiusMm);
  Result.RotationDeg := 0.0;
  Result.TrackHolderOrbit := False;
  Result.BlockOutsideOuterRadius := (AMount = mmStandaloneZ);
  Result.Polarity := mpApertureCutout;
  Result.NumStruts := 0;
  Result.StrutWidthMm := 2.0;
  Result.StrutPhaseDeg := 0.0;
  Result.ShapeKind := mskSlitProfile;
  Result.SymmetricSlit := True;
  Result.PolarNumSectors := 2;
  Result.PolarPhaseDeg := 0.0;
  Result.GridNu := 48;
  Result.GridNv := 48;
  Result.GridHalfExtentMm := Result.OuterRadiusMm;
  Result.CadMount := CreateDefaultCadMountSpec(Result.OuterRadiusMm);
end;

function CreateDefaultMaskTargetSpec: TMaskTargetSpec;
begin
  Result := Default(TMaskTargetSpec);
  Result.TargetKind := mtkUniform;
  Result.Axis1D := mtaX;
  Result.ProfileMode := mpmRelative;
  Result.BaseThicknessA := 100.0;
  Result.LinearSlopePerMm := 0.0;
  Result.UseCircularRoi := False;
  Result.RoiRadiusMm := 20.0;
  Result.RoiEdgeMarginMm := 2.0;
  Result.HasExplicitRectRoi := False;
end;

function CreateDefaultMaskDesignSettings: TMaskDesignSettings;
begin
  Result := Default(TMaskDesignSettings);
  Result.Target := CreateDefaultMaskTargetSpec;
  Result.MultiSourceMode := msSingleSource;
  Result.CosputterObjective := mcoPerSource;
  Result.Mount := mmShutter;
  Result.AutoSelectShape := True;
  Result.ShapeKind := mskSlitProfile;
  Result.Polarity := mpApertureCutout;
  Result.ZMm := 45.0;
  Result.ZOffsetMm := 0.0;
  Result.OuterRadiusMm := 0.0;
  Result.MinFeatureWidthMm := 1.0;
  Result.FrameMarginMm := 2.0;
  Result.MinTransmission := 0.25;
  Result.WeightRms := 1.0;
  Result.WeightPv := 0.5;
  Result.WeightTrans := 500.0;
  Result.WeightFlux := 0.05;
  Result.WeightSmooth := 0.02;
  Result.NumKnots := 11;
  Result.PolarNumSectors := 2;
  Result.GridRes2D := 48;
  Result.NumStruts := 3;
  Result.StrutWidthMm := 2.0;
  Result.Particles := 500000;
  Result.MaxMaskPackets := DEFAULT_MAX_MASK_PACKETS;
  Result.VerifyFullMc := True;
  Result.UseGPU := True;
  Result.CadMount := CreateDefaultCadMountSpec(55.0);
end;

function CloneMaskSpec(const ASrc: TMaskSpec): TMaskSpec;
var
  I: Integer;
begin
  Result := ASrc;
  UniqueString(Result.Id);
  UniqueString(Result.Name);
  Result.SlitKnots := Copy(ASrc.SlitKnots);
  Result.PolarKnots := Copy(ASrc.PolarKnots);
  Result.ContourRadii := Copy(ASrc.ContourRadii);
  SetLength(Result.PolygonLoops, Length(ASrc.PolygonLoops));
  for I := 0 to High(ASrc.PolygonLoops) do
    Result.PolygonLoops[I] := Copy(ASrc.PolygonLoops[I]);
  Result.GridOpen := Copy(ASrc.GridOpen);
end;

function CloneMaskSpecs(const ASrc: TArray<TMaskSpec>): TArray<TMaskSpec>;
var
  I: Integer;
begin
  SetLength(Result, Length(ASrc));
  for I := 0 to High(ASrc) do
    Result[I] := CloneMaskSpec(ASrc[I]);
end;

function CloneMaskDesignSettings(const ASrc: TMaskDesignSettings): TMaskDesignSettings;
begin
  Result := ASrc;
  Result.Target.PolyCoeffs := Copy(ASrc.Target.PolyCoeffs);
  Result.Target.Table1DPosMm := Copy(ASrc.Target.Table1DPosMm);
  Result.Target.Table1DVal := Copy(ASrc.Target.Table1DVal);
  Result.Target.Map2DVal := Copy(ASrc.Target.Map2DVal);
  Result.SelectedSources := Copy(ASrc.SelectedSources);
end;

function EvalSlitBounds(const AKnots: TArray<TMaskSlitKnot>; AU: Double; out AVMin, AVMax: Double): Boolean;
var
  N, Lo, Hi, Mid: Integer;
  T: Double;
begin
  N := Length(AKnots);
  if N = 0 then
  begin
    AVMin := 0.0;
    AVMax := 0.0;
    Exit(False);
  end;
  if (AU < AKnots[0].U) or (AU > AKnots[N - 1].U) then
  begin
    AVMin := 0.0;
    AVMax := 0.0;
    Exit(False);
  end;
  if N = 1 then
  begin
    AVMin := AKnots[0].VMin;
    AVMax := AKnots[0].VMax;
    Exit(AVMax > AVMin);
  end;

  Lo := 0;
  Hi := N - 1;
  while Hi - Lo > 1 do
  begin
    Mid := (Lo + Hi) shr 1;
    if AKnots[Mid].U <= AU then
      Lo := Mid
    else
      Hi := Mid;
  end;

  if AKnots[Hi].U > AKnots[Lo].U then
    T := (AU - AKnots[Lo].U) / (AKnots[Hi].U - AKnots[Lo].U)
  else
    T := 0.0;
  AVMin := AKnots[Lo].VMin + T * (AKnots[Hi].VMin - AKnots[Lo].VMin);
  AVMax := AKnots[Lo].VMax + T * (AKnots[Hi].VMax - AKnots[Lo].VMax);
  Result := AVMax > AVMin;
end;

function EvalPolarOpenAngleDeg(const AKnots: TArray<TMaskPolarKnot>; AR: Double): Double;
var
  N, Lo, Hi, Mid: Integer;
  T: Double;
begin
  N := Length(AKnots);
  if N = 0 then
    Exit(0.0);
  if AR <= AKnots[0].R then
    Exit(Max(0.0, AKnots[0].OpenAngleDeg));
  if AR >= AKnots[N - 1].R then
    Exit(Max(0.0, AKnots[N - 1].OpenAngleDeg));

  Lo := 0;
  Hi := N - 1;
  while Hi - Lo > 1 do
  begin
    Mid := (Lo + Hi) shr 1;
    if AKnots[Mid].R <= AR then
      Lo := Mid
    else
      Hi := Mid;
  end;

  if AKnots[Hi].R > AKnots[Lo].R then
    T := (AR - AKnots[Lo].R) / (AKnots[Hi].R - AKnots[Lo].R)
  else
    T := 0.0;
  Result := Max(0.0, AKnots[Lo].OpenAngleDeg + T * (AKnots[Hi].OpenAngleDeg - AKnots[Lo].OpenAngleDeg));
end;

function EvalRadialContourRadius(const ARadii: TArray<Double>; AAngleRad: Double): Double;
var
  N, I0, I1: Integer;
  A, PosF, Frac: Double;
begin
  N := Length(ARadii);
  if N = 0 then
    Exit(0.0);
  if N = 1 then
    Exit(Max(0.0, ARadii[0]));

  A := AAngleRad;
  while A < 0.0 do
    A := A + 2.0 * Pi;
  while A >= 2.0 * Pi do
    A := A - 2.0 * Pi;

  PosF := (A / (2.0 * Pi)) * N;
  I0 := Floor(PosF) mod N;
  I1 := (I0 + 1) mod N;
  Frac := PosF - Floor(PosF);
  Result := Max(0.0, ARadii[I0] + Frac * (ARadii[I1] - ARadii[I0]));
end;

function PointInPolygonEvenOdd(const ALoops: TArray<TMaskLoop2D>; AU, AV: Double): Boolean;
var
  L, I, J, N: Integer;
  Inside: Boolean;
  Xi, Yi, Xj, Yj: Double;
begin
  Inside := False;
  for L := 0 to High(ALoops) do
  begin
    N := Length(ALoops[L]);
    if N < 3 then
      Continue;
    J := N - 1;
    for I := 0 to N - 1 do
    begin
      Xi := ALoops[L][I].U;
      Yi := ALoops[L][I].V;
      Xj := ALoops[L][J].U;
      Yj := ALoops[L][J].V;
      if ((Yi > AV) <> (Yj > AV)) then
      begin
        if AU < (Xj - Xi) * (AV - Yi) / (Yj - Yi) + Xi then
          Inside := not Inside;
      end;
      J := I;
    end;
  end;
  Result := Inside;
end;

function IsPointInStruts(const AMask: TMaskSpec; AU, AV: Double): Boolean;
var
  I: Integer;
  HalfW, Theta, DirX, DirY, Proj, Perp: Double;
begin
  Result := False;
  if (AMask.NumStruts <= 0) or (AMask.StrutWidthMm <= 0.0) then
    Exit;
  HalfW := 0.5 * AMask.StrutWidthMm;
  for I := 0 to AMask.NumStruts - 1 do
  begin
    Theta := DegToRad(AMask.StrutPhaseDeg + (360.0 * I) / AMask.NumStruts);
    DirX := Cos(Theta);
    DirY := Sin(Theta);
    Proj := AU * DirX + AV * DirY;
    if Proj >= -HalfW then
    begin
      Perp := Abs(-AU * DirY + AV * DirX);
      if Perp <= HalfW then
        Exit(True);
    end;
  end;
end;

function IsPointInsideMaskShape(const AMask: TMaskSpec; AU, AV: Double): Boolean;
var
  VMin, VMax, R, Angle, SectorSpan, PhaseRad, RelA, OpenRad, Du, Dv: Double;
  Sectors, Gx, Gy: Integer;
  HalfExt: Double;
begin
  case AMask.ShapeKind of
    mskSlitProfile:
      begin
        if EvalSlitBounds(AMask.SlitKnots, AU, VMin, VMax) then
          Result := (AV >= VMin) and (AV <= VMax)
        else
          Result := False;
      end;
    mskPolarProfile:
      begin
        if Length(AMask.PolarKnots) < 2 then
          Exit(False);
        R := Hypot(AU, AV);
        if (R < AMask.PolarKnots[0].R) or (R > AMask.PolarKnots[High(AMask.PolarKnots)].R) then
          Exit(False);
        Sectors := Max(1, AMask.PolarNumSectors);
        SectorSpan := (2.0 * Pi) / Sectors;
        PhaseRad := DegToRad(AMask.PolarPhaseDeg);
        Angle := ArcTan2(AV, AU) - PhaseRad;
        while Angle < 0.0 do
          Angle := Angle + 2.0 * Pi;
        RelA := Angle - Floor(Angle / SectorSpan) * SectorSpan;
        if RelA > 0.5 * SectorSpan then
          RelA := SectorSpan - RelA;
        OpenRad := DegToRad(EvalPolarOpenAngleDeg(AMask.PolarKnots, R));
        Result := (OpenRad > 0.0) and (RelA <= 0.5 * OpenRad);
      end;
    mskRadialContour:
      begin
        Du := AU - AMask.ContourOffsetU;
        Dv := AV - AMask.ContourOffsetV;
        R := Hypot(Du, Dv);
        Angle := ArcTan2(Dv, Du);
        Result := R <= EvalRadialContourRadius(AMask.ContourRadii, Angle);
      end;
    mskPolygon:
      Result := PointInPolygonEvenOdd(AMask.PolygonLoops, AU, AV);
    mskGrid2D:
      begin
        if (AMask.GridNu <= 0) or (AMask.GridNv <= 0) or
           (Length(AMask.GridOpen) < AMask.GridNu * AMask.GridNv) then
          Exit(False);
        HalfExt := AMask.GridHalfExtentMm;
        if HalfExt <= 0.0 then
          HalfExt := AMask.OuterRadiusMm;
        if (Abs(AU) > HalfExt) or (Abs(AV) > HalfExt) then
          Exit(False);
        Gx := Floor(((AU + HalfExt) / (2.0 * HalfExt)) * AMask.GridNu);
        Gy := Floor(((AV + HalfExt) / (2.0 * HalfExt)) * AMask.GridNv);
        if Gx >= AMask.GridNu then Gx := AMask.GridNu - 1;
        if Gy >= AMask.GridNv then Gy := AMask.GridNv - 1;
        if (Gx < 0) or (Gy < 0) then
          Exit(False);
        Result := AMask.GridOpen[Gy * AMask.GridNu + Gx] <> 0;
      end;
  else
    Result := False;
  end;
end;

function IsMaskPointOpenAnalytic(const AMask: TMaskSpec; AU, AV: Double): Boolean;
var
  InsideShape: Boolean;
begin
  if (AU * AU + AV * AV) > Sqr(AMask.OuterRadiusMm) then
    Exit(not AMask.BlockOutsideOuterRadius);

  InsideShape := IsPointInsideMaskShape(AMask, AU, AV);
  if AMask.Polarity = mpApertureCutout then
    Result := InsideShape
  else
  begin
    if InsideShape then
      Result := False
    else
      Result := not IsPointInStruts(AMask, AU, AV);
  end;
end;

procedure Edt1D(const F: TArray<Double>; N: Integer; var D: TArray<Double>;
  var V: TArray<Integer>; var Z: TArray<Double>);
var
  K, Q: Integer;
  S: Double;
begin
  K := 0;
  V[0] := 0;
  Z[0] := -1.0e30;
  Z[1] := 1.0e30;
  for Q := 1 to N - 1 do
  begin
    S := ((F[Q] + Sqr(Double(Q))) - (F[V[K]] + Sqr(Double(V[K])))) / (2.0 * (Q - V[K]));
    while S <= Z[K] do
    begin
      Dec(K);
      S := ((F[Q] + Sqr(Double(Q))) - (F[V[K]] + Sqr(Double(V[K])))) / (2.0 * (Q - V[K]));
    end;
    Inc(K);
    V[K] := Q;
    Z[K] := S;
    Z[K + 1] := 1.0e30;
  end;
  K := 0;
  for Q := 0 to N - 1 do
  begin
    while Z[K + 1] < Q do
      Inc(K);
    D[Q] := Sqr(Double(Q - V[K])) + F[V[K]];
  end;
end;

procedure Edt2D(var Grid: TArray<Double>; N: Integer);
var
  X, Y: Integer;
  F, D, Z: TArray<Double>;
  V: TArray<Integer>;
begin
  SetLength(F, N);
  SetLength(D, N);
  SetLength(V, N);
  SetLength(Z, N + 1);

  for X := 0 to N - 1 do
  begin
    for Y := 0 to N - 1 do
      F[Y] := Grid[Y * N + X];
    Edt1D(F, N, D, V, Z);
    for Y := 0 to N - 1 do
      Grid[Y * N + X] := D[Y];
  end;

  for Y := 0 to N - 1 do
  begin
    for X := 0 to N - 1 do
      F[X] := Grid[Y * N + X];
    Edt1D(F, N, D, V, Z);
    for X := 0 to N - 1 do
      Grid[Y * N + X] := D[X];
  end;
end;

function CompileMaskToSdf(const AMask: TMaskSpec; ASourceMaskIdx: Integer;
  ARecordOnly: Boolean; AGridRes: Integer): TCompiledMask;
var
  Res, Total, Ix, Iy, Idx: Integer;
  HalfExt, CellSize, U, V, DistOut, DistIn: Double;
  OpenFlags: TArray<Byte>;
  GridToBlocked, GridToOpen: TArray<Double>;
  IsOpen: Boolean;
begin
  Result := Default(TCompiledMask);
  Result.SourceMaskIndex := ASourceMaskIdx;
  Result.SourceIndex := AMask.SourceIndex;
  Result.Mount := AMask.Mount;
  Result.Polarity := AMask.Polarity;
  Result.BlockOutsideOuterRadius := AMask.BlockOutsideOuterRadius;
  Result.TrackShutterAngle := (AMask.Mount = mmShutter);
  Result.TrackHolderOrbit := AMask.TrackHolderOrbit;
  Result.RecordOnly := ARecordOnly;
  Result.ZMm := AMask.ZMm;
  Result.ZOffsetMm := AMask.ZOffsetMm;
  Result.CenterXMm := AMask.CenterXMm;
  Result.CenterYMm := AMask.CenterYMm;
  Result.OuterRadiusMm := Max(1.0, AMask.OuterRadiusMm);
  Result.RotationRad := DegToRad(AMask.RotationDeg);

  Res := Max(16, AGridRes);
  HalfExt := Result.OuterRadiusMm * MASK_SDF_EXTENT_PAD;
  CellSize := (2.0 * HalfExt) / Res;
  Result.GridRes := Res;
  Result.HalfExtentMm := HalfExt;
  Result.InvCellSize := 1.0 / CellSize;

  Total := Res * Res;
  SetLength(OpenFlags, Total);
  SetLength(GridToBlocked, Total);
  SetLength(GridToOpen, Total);
  SetLength(Result.Sdf, Total);

  for Iy := 0 to Res - 1 do
  begin
    V := -HalfExt + (Iy + 0.5) * CellSize;
    for Ix := 0 to Res - 1 do
    begin
      U := -HalfExt + (Ix + 0.5) * CellSize;
      Idx := Iy * Res + Ix;
      IsOpen := IsMaskPointOpenAnalytic(AMask, U, V);
      if IsOpen then
      begin
        OpenFlags[Idx] := 1;
        GridToBlocked[Idx] := INF_DIST;
        GridToOpen[Idx] := 0.0;
      end
      else
      begin
        OpenFlags[Idx] := 0;
        GridToBlocked[Idx] := 0.0;
        GridToOpen[Idx] := INF_DIST;
      end;
    end;
  end;

  Edt2D(GridToBlocked, Res);
  Edt2D(GridToOpen, Res);

  for Idx := 0 to Total - 1 do
  begin
    if OpenFlags[Idx] <> 0 then
    begin
      DistOut := Sqrt(Max(0.0, GridToBlocked[Idx])) * CellSize;
      if DistOut >= INF_DIST * 0.1 then
        DistOut := HalfExt;
      Result.Sdf[Idx] := Single(Max(0.0, DistOut - 0.5 * CellSize));
    end
    else
    begin
      DistIn := Sqrt(Max(0.0, GridToOpen[Idx])) * CellSize;
      if DistIn >= INF_DIST * 0.1 then
        DistIn := HalfExt;
      Result.Sdf[Idx] := Single(-Max(1.0e-5, DistIn - 0.5 * CellSize));
    end;
  end;
end;

function SampleCompiledMaskSdf(const ACompiled: TCompiledMask; AU, AV: Double): Double;
var
  Res, Ix0, Iy0, Ix1, Iy1: Integer;
  Fx, Fy, Tx, Ty, V00, V10, V01, V11, Top, Bot: Double;
begin
  if (AU * AU + AV * AV) > Sqr(ACompiled.OuterRadiusMm) then
  begin
    if ACompiled.BlockOutsideOuterRadius then
      Exit(-1.0e3)
    else
      Exit(1.0e3);
  end;

  Res := ACompiled.GridRes;
  if (Res <= 0) or (Length(ACompiled.Sdf) < Res * Res) then
  begin
    if ACompiled.Polarity = mpShadowBlocker then
      Exit(1.0)
    else
      Exit(-1.0);
  end;

  Fx := (AU + ACompiled.HalfExtentMm) * ACompiled.InvCellSize - 0.5;
  Fy := (AV + ACompiled.HalfExtentMm) * ACompiled.InvCellSize - 0.5;
  Fx := EnsureRange(Fx, 0.0, Double(Res - 1));
  Fy := EnsureRange(Fy, 0.0, Double(Res - 1));
  Ix0 := Floor(Fx);
  Iy0 := Floor(Fy);
  Ix1 := Min(Res - 1, Ix0 + 1);
  Iy1 := Min(Res - 1, Iy0 + 1);
  Tx := Fx - Ix0;
  Ty := Fy - Iy0;

  V00 := ACompiled.Sdf[Iy0 * Res + Ix0];
  V10 := ACompiled.Sdf[Iy0 * Res + Ix1];
  V01 := ACompiled.Sdf[Iy1 * Res + Ix0];
  V11 := ACompiled.Sdf[Iy1 * Res + Ix1];
  Top := V00 + Tx * (V10 - V00);
  Bot := V01 + Tx * (V11 - V01);
  Result := Top + Ty * (Bot - Top);
end;

function IsCompiledMaskOpen(const ACompiled: TCompiledMask; AU, AV: Double): Boolean;
begin
  Result := SampleCompiledMaskSdf(ACompiled, AU, AV) >= 0.0;
end;

type
  TSeg2D = record
    P0, P1: TMaskPoint2D;
    Used: Boolean;
  end;

function PointDistSq(const A, B: TMaskPoint2D): Double; inline;
begin
  Result := Sqr(A.U - B.U) + Sqr(A.V - B.V);
end;

function PerpDistToSeg(const P, A, B: TMaskPoint2D): Double;
var
  Dx, Dy, LenSq, T, ProjX, ProjY: Double;
begin
  Dx := B.U - A.U;
  Dy := B.V - A.V;
  LenSq := Dx * Dx + Dy * Dy;
  if LenSq < 1.0e-18 then
    Exit(Sqrt(PointDistSq(P, A)));
  T := EnsureRange(((P.U - A.U) * Dx + (P.V - A.V) * Dy) / LenSq, 0.0, 1.0);
  ProjX := A.U + T * Dx;
  ProjY := A.V + T * Dy;
  Result := Hypot(P.U - ProjX, P.V - ProjY);
end;

procedure DouglasPeuckerMark(const APts: TMaskLoop2D; AStart, AEnd: Integer;
  ATol: Double; var AKeep: TArray<Boolean>);
var
  I, MaxIdx: Integer;
  MaxDist, D: Double;
begin
  if AEnd <= AStart + 1 then
    Exit;
  MaxDist := 0.0;
  MaxIdx := AStart;
  for I := AStart + 1 to AEnd - 1 do
  begin
    D := PerpDistToSeg(APts[I], APts[AStart], APts[AEnd]);
    if D > MaxDist then
    begin
      MaxDist := D;
      MaxIdx := I;
    end;
  end;
  if MaxDist > ATol then
  begin
    AKeep[MaxIdx] := True;
    DouglasPeuckerMark(APts, AStart, MaxIdx, ATol, AKeep);
    DouglasPeuckerMark(APts, MaxIdx, AEnd, ATol, AKeep);
  end;
end;

function SimplifyClosedLoop(const ALoop: TMaskLoop2D; ATol: Double): TMaskLoop2D;
var
  N, I, OutCnt: Integer;
  Keep: TArray<Boolean>;
begin
  N := Length(ALoop);
  if N <= 4 then
    Exit(Copy(ALoop));
  SetLength(Keep, N);
  for I := 0 to N - 1 do
    Keep[I] := False;
  Keep[0] := True;
  Keep[N div 2] := True;
  Keep[N - 1] := True;
  DouglasPeuckerMark(ALoop, 0, N div 2, ATol, Keep);
  DouglasPeuckerMark(ALoop, N div 2, N - 1, ATol, Keep);
  OutCnt := 0;
  for I := 0 to N - 1 do
    if Keep[I] then
      Inc(OutCnt);
  SetLength(Result, OutCnt);
  OutCnt := 0;
  for I := 0 to N - 1 do
    if Keep[I] then
    begin
      Result[OutCnt] := ALoop[I];
      Inc(OutCnt);
    end;
end;

function ExtractMarchingSquaresLoops(const AMask: TMaskSpec; ARes: Integer): TArray<TMaskLoop2D>;
var
  Res, Ix, Iy, MaskCode, I, J, BestSeg, BestEnd, Added: Integer;
  HalfExt, CellSize, U0, V0, U1, V1, S00, S10, S11, S01, EpsDist, BestD, D0, D1: Double;
  Compiled: TCompiledMask;
  Field: TArray<Single>;
  Segs: TList<TSeg2D>;
  Loops: TList<TMaskLoop2D>;
  Chain: TList<TMaskPoint2D>;
  CurPt: TMaskPoint2D;
  Found: Boolean;
  RawLoop: TMaskLoop2D;

  function InterpEdge(AX0, AY0, AS0, AX1, AY1, AS1: Double): TMaskPoint2D;
  var
    Denom, T: Double;
  begin
    Denom := AS1 - AS0;
    if Abs(Denom) > 1.0e-12 then
      T := EnsureRange(-AS0 / Denom, 0.0, 1.0)
    else
      T := 0.5;
    Result.U := AX0 + T * (AX1 - AX0);
    Result.V := AY0 + T * (AY1 - AY0);
  end;

  procedure AddSeg(const P0, P1: TMaskPoint2D);
  var
    S: TSeg2D;
  begin
    if PointDistSq(P0, P1) < 1.0e-10 then
      Exit;
    S.P0 := P0;
    S.P1 := P1;
    S.Used := False;
    Segs.Add(S);
  end;

var
  E0, E1, E2, E3: TMaskPoint2D;
  Arr: TArray<TSeg2D>;
  NumSegs: Integer;
begin
  Res := Max(32, ARes);
  Compiled := CompileMaskToSdf(AMask, 0, False, Res);
  HalfExt := Compiled.HalfExtentMm;
  CellSize := 2.0 * HalfExt / Res;
  Field := Compiled.Sdf;

  Segs := TList<TSeg2D>.Create;
  Loops := TList<TMaskLoop2D>.Create;
  Chain := TList<TMaskPoint2D>.Create;
  try
    for Iy := 0 to Res - 2 do
    begin
      V0 := -HalfExt + (Iy + 0.5) * CellSize;
      V1 := V0 + CellSize;
      for Ix := 0 to Res - 2 do
      begin
        U0 := -HalfExt + (Ix + 0.5) * CellSize;
        U1 := U0 + CellSize;
        S00 := Field[Iy * Res + Ix];
        S10 := Field[Iy * Res + Ix + 1];
        S11 := Field[(Iy + 1) * Res + Ix + 1];
        S01 := Field[(Iy + 1) * Res + Ix];
        MaskCode := 0;
        if S00 >= 0.0 then MaskCode := MaskCode or 1;
        if S10 >= 0.0 then MaskCode := MaskCode or 2;
        if S11 >= 0.0 then MaskCode := MaskCode or 4;
        if S01 >= 0.0 then MaskCode := MaskCode or 8;
        if (MaskCode = 0) or (MaskCode = 15) then
          Continue;

        E0 := InterpEdge(U0, V0, S00, U1, V0, S10);
        E1 := InterpEdge(U1, V0, S10, U1, V1, S11);
        E2 := InterpEdge(U1, V1, S11, U0, V1, S01);
        E3 := InterpEdge(U0, V1, S01, U0, V0, S00);

        case MaskCode of
          1, 14: AddSeg(E3, E0);
          2, 13: AddSeg(E0, E1);
          3, 12: AddSeg(E3, E1);
          4, 11: AddSeg(E1, E2);
          5: begin AddSeg(E3, E0); AddSeg(E1, E2); end;
          6, 9:  AddSeg(E0, E2);
          7, 8:  AddSeg(E3, E2);
          10: begin AddSeg(E0, E1); AddSeg(E3, E2); end;
        end;
      end;
    end;

    Arr := Segs.ToArray;
    NumSegs := Length(Arr);
    EpsDist := Sqr(0.35 * CellSize);

    for I := 0 to NumSegs - 1 do
    begin
      if Arr[I].Used then
        Continue;
      Arr[I].Used := True;
      Chain.Clear;
      Chain.Add(Arr[I].P0);
      Chain.Add(Arr[I].P1);
      CurPt := Arr[I].P1;
      Added := 0;

      repeat
        Found := False;
        BestSeg := -1;
        BestEnd := 0;
        BestD := EpsDist;
        for J := 0 to NumSegs - 1 do
        begin
          if Arr[J].Used then
            Continue;
          D0 := PointDistSq(CurPt, Arr[J].P0);
          if D0 < BestD then
          begin
            BestD := D0;
            BestSeg := J;
            BestEnd := 1;
            Found := True;
          end;
          D1 := PointDistSq(CurPt, Arr[J].P1);
          if D1 < BestD then
          begin
            BestD := D1;
            BestSeg := J;
            BestEnd := 0;
            Found := True;
          end;
        end;
        if Found then
        begin
          Arr[BestSeg].Used := True;
          if BestEnd = 1 then
            CurPt := Arr[BestSeg].P1
          else
            CurPt := Arr[BestSeg].P0;
          Chain.Add(CurPt);
          Inc(Added);
          if (Added > 2) and (PointDistSq(CurPt, Chain[0]) < EpsDist) then
            Break;
        end;
      until not Found;

      if Chain.Count >= 4 then
      begin
        RawLoop := Chain.ToArray;
        if PointDistSq(RawLoop[0], RawLoop[High(RawLoop)]) < EpsDist then
          SetLength(RawLoop, High(RawLoop));
        if Length(RawLoop) >= 3 then
          Loops.Add(SimplifyClosedLoop(RawLoop, DP_TOL_MM));
      end;
    end;

    Result := Loops.ToArray;
  finally
    Chain.Free;
    Loops.Free;
    Segs.Free;
  end;
end;

function ExtractMaskContours2D(const AMask: TMaskSpec; ASamplesPerEdge: Integer): TArray<TMaskLoop2D>;
var
  I, J, N, Sectors, Samples: Integer;
  Loop: TMaskLoop2D;
  Loops: TList<TMaskLoop2D>;
  CenterA, OpenHalf, Angle, R, R0, R1, MaxR: Double;
  P: TMaskPoint2D;
begin
  if (AMask.Polarity = mpShadowBlocker) and (AMask.NumStruts > 0) and (AMask.StrutWidthMm > 0.0) then
    Exit(ExtractMarchingSquaresLoops(AMask, 128));

  case AMask.ShapeKind of
    mskSlitProfile:
      begin
        N := Length(AMask.SlitKnots);
        if N < 2 then
          Exit(nil);
        SetLength(Loop, N * 2);
        for I := 0 to N - 1 do
        begin
          Loop[I].U := AMask.SlitKnots[I].U;
          Loop[I].V := AMask.SlitKnots[I].VMax;
        end;
        for I := 0 to N - 1 do
        begin
          J := N - 1 - I;
          Loop[N + I].U := AMask.SlitKnots[J].U;
          Loop[N + I].V := AMask.SlitKnots[J].VMin;
        end;
        Result := [Loop];
      end;
    mskPolarProfile:
      begin
        N := Length(AMask.PolarKnots);
        if N < 2 then
          Exit(nil);
        Sectors := Max(1, AMask.PolarNumSectors);
        R0 := AMask.PolarKnots[0].R;
        R1 := AMask.PolarKnots[N - 1].R;
        Samples := Max(12, ASamplesPerEdge div 2);
        Loops := TList<TMaskLoop2D>.Create;
        try
          for I := 0 to Sectors - 1 do
          begin
            CenterA := DegToRad(AMask.PolarPhaseDeg + (360.0 * I) / Sectors);
            SetLength(Loop, Samples * 2 + 32);
            for J := 0 to Samples - 1 do
            begin
              R := R0 + (R1 - R0) * (J / (Samples - 1));
              OpenHalf := 0.5 * DegToRad(EvalPolarOpenAngleDeg(AMask.PolarKnots, R));
              Angle := CenterA + OpenHalf;
              P.U := R * Cos(Angle);
              P.V := R * Sin(Angle);
              Loop[J] := P;
            end;
            OpenHalf := 0.5 * DegToRad(EvalPolarOpenAngleDeg(AMask.PolarKnots, R1));
            for J := 0 to 15 do
            begin
              Angle := CenterA + OpenHalf - (2.0 * OpenHalf) * ((J + 1) / 17.0);
              P.U := R1 * Cos(Angle);
              P.V := R1 * Sin(Angle);
              Loop[Samples + J] := P;
            end;
            for J := 0 to Samples - 1 do
            begin
              R := R1 - (R1 - R0) * (J / (Samples - 1));
              OpenHalf := 0.5 * DegToRad(EvalPolarOpenAngleDeg(AMask.PolarKnots, R));
              Angle := CenterA - OpenHalf;
              P.U := R * Cos(Angle);
              P.V := R * Sin(Angle);
              Loop[Samples + 16 + J] := P;
            end;
            OpenHalf := 0.5 * DegToRad(EvalPolarOpenAngleDeg(AMask.PolarKnots, R0));
            for J := 0 to 15 do
            begin
              Angle := CenterA - OpenHalf + (2.0 * OpenHalf) * ((J + 1) / 17.0);
              P.U := R0 * Cos(Angle);
              P.V := R0 * Sin(Angle);
              Loop[Samples * 2 + 16 + J] := P;
            end;
            Loops.Add(Loop);
          end;
          Result := Loops.ToArray;
        finally
          Loops.Free;
        end;
      end;
    mskRadialContour:
      begin
        N := Length(AMask.ContourRadii);
        if N < 3 then
          Exit(nil);
        MaxR := Max(0.0, AMask.OuterRadiusMm);
        SetLength(Loop, N);
        for I := 0 to N - 1 do
        begin
          Angle := (2.0 * Pi * I) / N;
          R := EnsureRange(AMask.ContourRadii[I], 0.0, MaxR);
          Loop[I].U := AMask.ContourOffsetU + R * Cos(Angle);
          Loop[I].V := AMask.ContourOffsetV + R * Sin(Angle);
        end;
        Result := [Loop];
      end;
    mskPolygon:
      begin
        SetLength(Result, Length(AMask.PolygonLoops));
        for I := 0 to High(AMask.PolygonLoops) do
          Result[I] := Copy(AMask.PolygonLoops[I]);
      end;
    mskGrid2D:
      Result := ExtractMarchingSquaresLoops(AMask, 128);
  else
    Result := nil;
  end;
end;

procedure EnforceSlitMachinability(var AKnots: TArray<TMaskSlitKnot>;
  AOuterRadiusMm, AFrameMarginMm, AMinFeatureMm: Double; ASymmetric: Boolean);
var
  I: Integer;
  SafeR, MaxV, Width, MidV, HalfW: Double;
begin
  SafeR := Max(1.0, AOuterRadiusMm - Max(0.0, AFrameMarginMm));
  for I := 0 to High(AKnots) do
  begin
    AKnots[I].U := EnsureRange(AKnots[I].U, -SafeR, SafeR);
    if Abs(AKnots[I].U) < SafeR then
      MaxV := Sqrt(Max(0.0, Sqr(SafeR) - Sqr(AKnots[I].U)))
    else
      MaxV := 0.0;

    if ASymmetric then
    begin
      HalfW := 0.5 * (AKnots[I].VMax - AKnots[I].VMin);
      HalfW := EnsureRange(HalfW, 0.0, MaxV);
      if (AMinFeatureMm > 0.0) and (2.0 * HalfW < 0.5 * AMinFeatureMm) then
        HalfW := 0.0
      else if (AMinFeatureMm > 0.0) and (2.0 * HalfW < AMinFeatureMm) then
      begin
        if AMinFeatureMm <= 2.0 * MaxV then
          HalfW := 0.5 * AMinFeatureMm
        else
          HalfW := 0.0;
      end;
      AKnots[I].VMin := -HalfW;
      AKnots[I].VMax := HalfW;
    end
    else
    begin
      AKnots[I].VMin := EnsureRange(AKnots[I].VMin, -MaxV, MaxV);
      AKnots[I].VMax := EnsureRange(AKnots[I].VMax, -MaxV, MaxV);
      if AKnots[I].VMax < AKnots[I].VMin then
      begin
        MidV := 0.5 * (AKnots[I].VMin + AKnots[I].VMax);
        AKnots[I].VMin := MidV;
        AKnots[I].VMax := MidV;
      end;
      Width := AKnots[I].VMax - AKnots[I].VMin;
      if (AMinFeatureMm > 0.0) and (Width < 0.5 * AMinFeatureMm) then
      begin
        MidV := 0.5 * (AKnots[I].VMin + AKnots[I].VMax);
        AKnots[I].VMin := MidV;
        AKnots[I].VMax := MidV;
      end
      else if (AMinFeatureMm > 0.0) and (Width < AMinFeatureMm) then
      begin
        if AMinFeatureMm <= 2.0 * MaxV then
        begin
          MidV := EnsureRange(0.5 * (AKnots[I].VMin + AKnots[I].VMax),
            -MaxV + 0.5 * AMinFeatureMm, MaxV - 0.5 * AMinFeatureMm);
          AKnots[I].VMin := MidV - 0.5 * AMinFeatureMm;
          AKnots[I].VMax := MidV + 0.5 * AMinFeatureMm;
        end
        else
        begin
          MidV := 0.5 * (AKnots[I].VMin + AKnots[I].VMax);
          AKnots[I].VMin := MidV;
          AKnots[I].VMax := MidV;
        end;
      end;
    end;
  end;
end;

procedure EnforcePolarMachinability(var AKnots: TArray<TMaskPolarKnot>;
  ANumSectors: Integer; AOuterRadiusMm, AFrameMarginMm, AMinFeatureMm: Double);
var
  I, Sectors: Integer;
  SafeR, SectorSpanDeg, MinBridgeDeg, MaxAngleDeg, MinAngleDeg: Double;
begin
  Sectors := Max(1, ANumSectors);
  SectorSpanDeg := 360.0 / Sectors;
  SafeR := Max(1.0, AOuterRadiusMm - Max(0.0, AFrameMarginMm));
  for I := 0 to High(AKnots) do
  begin
    AKnots[I].R := EnsureRange(AKnots[I].R, 0.5, SafeR);
    if AMinFeatureMm > 0.0 then
    begin
      MinBridgeDeg := RadToDeg(AMinFeatureMm / Max(1.0, AKnots[I].R));
      MinAngleDeg := RadToDeg(AMinFeatureMm / Max(1.0, AKnots[I].R));
    end
    else
    begin
      MinBridgeDeg := 0.0;
      MinAngleDeg := 0.0;
    end;
    MaxAngleDeg := Max(0.0, SectorSpanDeg - MinBridgeDeg);
    AKnots[I].OpenAngleDeg := EnsureRange(AKnots[I].OpenAngleDeg, 0.0, MaxAngleDeg);
    if (AKnots[I].OpenAngleDeg > 0.0) and (AKnots[I].OpenAngleDeg < 0.5 * MinAngleDeg) then
      AKnots[I].OpenAngleDeg := 0.0
    else if (AKnots[I].OpenAngleDeg > 0.0) and (AKnots[I].OpenAngleDeg < MinAngleDeg) and
            (MinAngleDeg <= MaxAngleDeg) then
      AKnots[I].OpenAngleDeg := MinAngleDeg;
  end;
end;

function PackMaskHitPacketMeta(ASourceIdx, ACrossCount, AFlags: Integer): UInt32;
begin
  Result := (UInt32(ASourceIdx and $FFFF)) or
            (UInt32(ACrossCount and $FF) shl 16) or
            (UInt32(AFlags and $FF) shl 24);
end;

procedure UnpackMaskHitPacketMeta(AMeta: UInt32; out ASourceIdx, ACrossCount, AFlags: Integer);
begin
  ASourceIdx := Integer(AMeta and $FFFF);
  ACrossCount := Integer((AMeta shr 16) and $FF);
  AFlags := Integer((AMeta shr 24) and $FF);
end;

function PackMaskIndices(const AIdx: array of Byte): UInt32;
var
  I, Lim: Integer;
begin
  Result := 0;
  Lim := Min(3, High(AIdx));
  for I := 0 to Lim do
    Result := Result or (UInt32(AIdx[I]) shl (I * 8));
end;

function UnpackMaskIndex(APacked: UInt32; ASlot: Integer): Integer;
begin
  if (ASlot < 0) or (ASlot > 3) then
    Exit(0);
  Result := Integer((APacked shr (ASlot * 8)) and $FF);
end;

end.
