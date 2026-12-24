unit PVDCalc.MaskOpt;

interface

uses
  System.SysUtils, System.Classes, System.Math, System.Diagnostics,
  System.SyncObjs, System.Generics.Collections,
  PVDCalc.Types,
  PVDCalc.Mask,
  PVDCalc.Materials,
  PVDCalc.BergReactive,
  PVDCalc.TargetBCA,
  PVDCalc.Geometry,
  PVDCalc.TransportMC,
  PVDCalc.GpuTransport,
  PVDCalc.SheathBipolar,
  PVDCalc.ProjectIO,
  PVDCalc.LFPSO;

type
  TMaskOptProgressInfo = record
    Stage: string;
    Percent: Integer;
    Iteration: Integer;
    MaxIterations: Integer;
    BestCost: Double;
    PvPct: Double;
    RmsPct: Double;
    TransmissionPct: Double;
  end;

  TMaskOptProgressProc = reference to procedure(const AInfo: TMaskOptProgressInfo);

  TMaskProfileMetrics = record
    MeanThicknessA: Double;
    MinThicknessA: Double;
    MaxThicknessA: Double;
    PvPct: Double;
    RmsPct: Double;
    TransmissionPct: Double;
    MinFeatureMm: Double;
  end;

  TMaskSourceOutcome = record
    SourceIndex: Integer;
    SourceName: string;
    MaskIndex: Integer;
    UnmaskedMapA: TArray<Double>;
    ReplayMapA: TArray<Double>;
    VerifiedMapA: TArray<Double>;
    TargetMapA: TArray<Double>;
    RoiMask: TArray<Byte>;
    UnmaskedMetrics: TMaskProfileMetrics;
    ReplayMetrics: TMaskProfileMetrics;
    VerifiedMetrics: TMaskProfileMetrics;
  end;

  TMaskDesignResult = record
    DesignedMasks: TArray<TMaskSpec>;
    UpdatedProject: TPvdProject;
    SourceOutcomes: TArray<TMaskSourceOutcome>;
    GridNx: Integer;
    GridNy: Integer;
    WidthXMm: Double;
    WidthYMm: Double;
    Warnings: TArray<string>;
    InfeasibleAbsoluteTarget: Boolean;
    SuggestedMinDepTimeSec: Double;
    PacketCount: Int64;
    OverflowCount: Int64;
    DeviceUsed: string;
    GpuError: string;
    VerifiedFullMc: Boolean;
    ElapsedMs: Double;
  end;

function EvaluateMaskReplayMap(const APackets: TArray<TMaskHitPacket>;
  const AMasks: TArray<TMaskSpec>; ASourceIdx, AGridNx, AGridNy: Integer;
  AWidthXMm, AWidthYMm: Double; AIsRotate: Boolean;
  const ASheathEtchMapA: TArray<Double> = nil): TArray<Double>;

function BuildTargetMapAndRoi(const ATarget: TMaskTargetSpec;
  AGridNx, AGridNy: Integer; AWidthXMm, AWidthYMm: Double; AIsRotate: Boolean;
  out ATargetMap: TArray<Double>; out ARoiMask: TArray<Byte>;
  out AWarnings: TArray<string>): Boolean;

function ComputeMaskProfileMetrics(const AMap, ATargetMap, AUnmaskedMap: TArray<Double>;
  const ARoiMask: TArray<Byte>; AProfileMode: TMaskProfileMode): TMaskProfileMetrics;

function RunMaskDesign(const AProject: TPvdProject;
  const ASettings: TMaskDesignSettings; const AProjectDir: string = '';
  AProgress: TMaskOptProgressProc = nil;
  ATerminated: PInteger = nil): TMaskDesignResult;

implementation

const
  ROTATE_RADIAL_BINS = 40;

function CloneProjForMask(const ASrc: TPvdProject): TPvdProject;
var
  I: Integer;
begin
  Result := ASrc;
  UniqueString(Result.Name);
  Result.Sources := Copy(ASrc.Sources);
  for I := 0 to High(Result.Sources) do
  begin
    UniqueString(Result.Sources[I].Name);
    UniqueString(Result.Sources[I].MaterialSymbol);
    UniqueString(Result.Sources[I].BFieldCsvPath);
  end;
  Result.MdProbes := Copy(ASrc.MdProbes);
  Result.BladeTrajectory.TimesSec := Copy(ASrc.BladeTrajectory.TimesSec);
  Result.BladeTrajectory.BladePosXMm := Copy(ASrc.BladeTrajectory.BladePosXMm);
  Result.ShutterTrajectory.TimesSec := Copy(ASrc.ShutterTrajectory.TimesSec);
  Result.ShutterTrajectory.AnglesDeg := Copy(ASrc.ShutterTrajectory.AnglesDeg);
  Result.HolderTrajectory.TimesSec := Copy(ASrc.HolderTrajectory.TimesSec);
  Result.HolderTrajectory.AnglesDeg := Copy(ASrc.HolderTrajectory.AnglesDeg);
  Result.CalibrationDatasets := Copy(ASrc.CalibrationDatasets);
  Result.FitBounds := Copy(ASrc.FitBounds);
  Result.Masks := CloneMaskSpecs(ASrc.Masks);
  Result.MaskDesign := CloneMaskDesignSettings(ASrc.MaskDesign);
end;

function EvalTable1D(const APos, AVal: TArray<Double>; X: Double): Double;
var
  N, Lo, Hi, Mid: Integer;
  T: Double;
begin
  N := Min(Length(APos), Length(AVal));
  if N <= 0 then
    Exit(1.0);
  if (N = 1) or (X <= APos[0]) then
    Exit(AVal[0]);
  if X >= APos[N - 1] then
    Exit(AVal[N - 1]);
  Lo := 0;
  Hi := N - 1;
  while Hi - Lo > 1 do
  begin
    Mid := (Lo + Hi) shr 1;
    if APos[Mid] <= X then
      Lo := Mid
    else
      Hi := Mid;
  end;
  if APos[Hi] > APos[Lo] then
    T := (X - APos[Lo]) / (APos[Hi] - APos[Lo])
  else
    T := 0.0;
  Result := AVal[Lo] + T * (AVal[Hi] - AVal[Lo]);
end;

function BuildTargetMapAndRoi(const ATarget: TMaskTargetSpec;
  AGridNx, AGridNy: Integer; AWidthXMm, AWidthYMm: Double; AIsRotate: Boolean;
  out ATargetMap: TArray<Double>; out ARoiMask: TArray<Byte>;
  out AWarnings: TArray<string>): Boolean;
var
  NumCells, Ix, Iy, Idx, P, Sx, Sy: Integer;
  HalfWx, HalfWy, Dx, Dy, Xc, Yc, R, Coord, Val, PowC, Margin, Fx, Fy: Double;
  XMin, XMax, YMin, YMax: Double;
  WarnList: TList<string>;
begin
  NumCells := AGridNx * AGridNy;
  SetLength(ATargetMap, NumCells);
  SetLength(ARoiMask, NumCells);
  WarnList := TList<string>.Create;
  try
    HalfWx := 0.5 * Max(1.0e-6, AWidthXMm);
    HalfWy := 0.5 * Max(1.0e-6, AWidthYMm);
    Dx := AWidthXMm / Max(1, AGridNx);
    Dy := AWidthYMm / Max(1, AGridNy);

    Margin := Max(0.0, ATarget.RoiEdgeMarginMm);
    if ATarget.HasExplicitRectRoi then
    begin
      XMin := ATarget.RoiXMinMm;
      XMax := ATarget.RoiXMaxMm;
      YMin := ATarget.RoiYMinMm;
      YMax := ATarget.RoiYMaxMm;
    end
    else
    begin
      XMin := -HalfWx + Margin;
      XMax := HalfWx - Margin;
      YMin := -HalfWy + Margin;
      YMax := HalfWy - Margin;
    end;

    if AIsRotate and (ATarget.TargetKind = mtkMap2D) then
      WarnList.Add('2D target map is incompatible with smRotate; evaluating radial profile.');

    for Iy := 0 to AGridNy - 1 do
    begin
      Yc := -HalfWy + (Iy + 0.5) * Dy;
      for Ix := 0 to AGridNx - 1 do
      begin
        Xc := -HalfWx + (Ix + 0.5) * Dx;
        Idx := Iy * AGridNx + Ix;
        R := Hypot(Xc, Yc);

        if ATarget.UseCircularRoi then
          ARoiMask[Idx] := Byte(Ord(R <= ATarget.RoiRadiusMm))
        else
          ARoiMask[Idx] := Byte(Ord((Xc >= XMin) and (Xc <= XMax) and (Yc >= YMin) and (Yc <= YMax)));

        if AIsRotate or (ATarget.Axis1D = mtaRadial) then
          Coord := R
        else if ATarget.Axis1D = mtaY then
          Coord := Yc
        else
          Coord := Xc;

        case ATarget.TargetKind of
          mtkUniform:
            Val := Max(1.0e-6, ATarget.BaseThicknessA);
          mtkLinear1D:
            Val := ATarget.BaseThicknessA * (1.0 + ATarget.LinearSlopePerMm * Coord);
          mtkPolynomial1D:
            begin
              Val := 0.0;
              PowC := 1.0;
              for P := 0 to High(ATarget.PolyCoeffs) do
              begin
                Val := Val + ATarget.PolyCoeffs[P] * PowC;
                PowC := PowC * Coord;
              end;
              if Length(ATarget.PolyCoeffs) = 0 then
                Val := Max(1.0e-6, ATarget.BaseThicknessA);
            end;
          mtkTable1D:
            Val := EvalTable1D(ATarget.Table1DPosMm, ATarget.Table1DVal, Coord);
          mtkMap2D:
            begin
              if (ATarget.Map2DNx > 0) and (ATarget.Map2DNy > 0) and
                 (Length(ATarget.Map2DVal) >= ATarget.Map2DNx * ATarget.Map2DNy) then
              begin
                Fx := ((Xc + 0.5 * Max(1.0e-6, ATarget.Map2DWidthXMm)) / Max(1.0e-6, ATarget.Map2DWidthXMm)) * ATarget.Map2DNx;
                Fy := ((Yc + 0.5 * Max(1.0e-6, ATarget.Map2DWidthYMm)) / Max(1.0e-6, ATarget.Map2DWidthYMm)) * ATarget.Map2DNy;
                Sx := EnsureRange(Floor(Fx), 0, ATarget.Map2DNx - 1);
                Sy := EnsureRange(Floor(Fy), 0, ATarget.Map2DNy - 1);
                Val := ATarget.Map2DVal[Sy * ATarget.Map2DNx + Sx];
              end
              else
                Val := Max(1.0e-6, ATarget.BaseThicknessA);
            end;
        else
          Val := Max(1.0e-6, ATarget.BaseThicknessA);
        end;

        ATargetMap[Idx] := Max(1.0e-6, Val);
      end;
    end;

    AWarnings := WarnList.ToArray;
    Result := True;
  finally
    WarnList.Free;
  end;
end;

function EvaluateMaskReplayMap(const APackets: TArray<TMaskHitPacket>;
  const AMasks: TArray<TMaskSpec>; ASourceIdx, AGridNx, AGridNy: Integer;
  AWidthXMm, AWidthYMm: Double; AIsRotate: Boolean;
  const ASheathEtchMapA: TArray<Double>): TArray<Double>;
var
  NumCells, I, C, Ix, Iy, SrcIdx, CrossCnt, Flags, MIdx, RBin, NumMasks: Integer;
  HalfWx, HalfWy, InvDx, InvDy, RMax, InvDr, RingArea, CellArea, Px, Py, R: Double;
  Survive: Boolean;
  RingSum, RingAreaAcc: TArray<Double>;
  Dx, Dy, Xc, Yc, PosF, Frac, Val: Double;
  I0, I1: Integer;
begin
  NumCells := AGridNx * AGridNy;
  SetLength(Result, NumCells);
  for I := 0 to NumCells - 1 do
    Result[I] := 0.0;
  if (NumCells <= 0) or (Length(APackets) = 0) then
    Exit;

  HalfWx := 0.5 * Max(1.0e-6, AWidthXMm);
  HalfWy := 0.5 * Max(1.0e-6, AWidthYMm);
  InvDx := AGridNx / Max(1.0e-6, AWidthXMm);
  InvDy := AGridNy / Max(1.0e-6, AWidthYMm);
  CellArea := (AWidthXMm / Max(1, AGridNx)) * (AWidthYMm / Max(1, AGridNy));
  NumMasks := Length(AMasks);

  if AIsRotate then
  begin
    RMax := Hypot(HalfWx, HalfWy);
    InvDr := ROTATE_RADIAL_BINS / Max(1.0e-6, RMax);
    SetLength(RingSum, ROTATE_RADIAL_BINS);
    SetLength(RingAreaAcc, ROTATE_RADIAL_BINS);
    for I := 0 to ROTATE_RADIAL_BINS - 1 do
    begin
      RingSum[I] := 0.0;
      RingArea := Pi * (Sqr((I + 1) / InvDr) - Sqr(I / InvDr));
      RingAreaAcc[I] := Max(1.0e-12, RingArea);
    end;

    for I := 0 to High(APackets) do
    begin
      UnpackMaskHitPacketMeta(APackets[I].Meta, SrcIdx, CrossCnt, Flags);
      if (ASourceIdx >= 0) and (SrcIdx <> ASourceIdx) then
        Continue;
      Survive := True;
      for C := 0 to CrossCnt - 1 do
      begin
        MIdx := UnpackMaskIndex(APackets[I].PackedMaskIdx, C);
        if (MIdx >= 0) and (MIdx < NumMasks) and AMasks[MIdx].Enabled then
        begin
          if not IsMaskPointOpenAnalytic(AMasks[MIdx], APackets[I].U[C], APackets[I].V[C]) then
          begin
            Survive := False;
            Break;
          end;
        end;
      end;
      if Survive then
      begin
        R := Hypot(APackets[I].SubX, APackets[I].SubY);
        RBin := Floor(R * InvDr);
        if (RBin >= 0) and (RBin < ROTATE_RADIAL_BINS) then
          RingSum[RBin] := RingSum[RBin] + Double(APackets[I].WeightA) * CellArea;
      end;
    end;

    for I := 0 to ROTATE_RADIAL_BINS - 1 do
      RingSum[I] := RingSum[I] / RingAreaAcc[I];

    Dx := AWidthXMm / Max(1, AGridNx);
    Dy := AWidthYMm / Max(1, AGridNy);
    for Iy := 0 to AGridNy - 1 do
    begin
      Yc := -HalfWy + (Iy + 0.5) * Dy;
      for Ix := 0 to AGridNx - 1 do
      begin
        Xc := -HalfWx + (Ix + 0.5) * Dx;
        R := Hypot(Xc, Yc);
        PosF := EnsureRange(R * InvDr - 0.5, 0.0, Double(ROTATE_RADIAL_BINS - 1));
        I0 := Floor(PosF);
        I1 := Min(ROTATE_RADIAL_BINS - 1, I0 + 1);
        Frac := PosF - I0;
        Result[Iy * AGridNx + Ix] := Max(0.0, RingSum[I0] * (1.0 - Frac) + RingSum[I1] * Frac);
      end;
    end;
  end
  else
  begin
    for I := 0 to High(APackets) do
    begin
      UnpackMaskHitPacketMeta(APackets[I].Meta, SrcIdx, CrossCnt, Flags);
      if (ASourceIdx >= 0) and (SrcIdx <> ASourceIdx) then
        Continue;
      Survive := True;
      for C := 0 to CrossCnt - 1 do
      begin
        MIdx := UnpackMaskIndex(APackets[I].PackedMaskIdx, C);
        if (MIdx >= 0) and (MIdx < NumMasks) and AMasks[MIdx].Enabled then
        begin
          if not IsMaskPointOpenAnalytic(AMasks[MIdx], APackets[I].U[C], APackets[I].V[C]) then
          begin
            Survive := False;
            Break;
          end;
        end;
      end;
      if Survive then
      begin
        Px := APackets[I].SubX;
        Py := APackets[I].SubY;
        if (Abs(Px) <= HalfWx) and (Abs(Py) <= HalfWy) then
        begin
          Ix := Floor((Px + HalfWx) * InvDx);
          Iy := Floor((Py + HalfWy) * InvDy);
          if Ix >= AGridNx then Ix := AGridNx - 1;
          if Iy >= AGridNy then Iy := AGridNy - 1;
          if (Ix >= 0) and (Iy >= 0) then
            Result[Iy * AGridNx + Ix] := Result[Iy * AGridNx + Ix] + Double(APackets[I].WeightA);
        end;
      end;
    end;
    for I := 0 to NumCells - 1 do
      if Result[I] < 0.0 then
        Result[I] := 0.0;
  end;

  if Length(ASheathEtchMapA) = NumCells then
    for I := 0 to NumCells - 1 do
    begin
      Val := Result[I] - ASheathEtchMapA[I];
      if Val < 0.0 then Val := 0.0;
      Result[I] := Val;
    end;
end;

function ComputeMaskProfileMetrics(const AMap, ATargetMap, AUnmaskedMap: TArray<Double>;
  const ARoiMask: TArray<Byte>; AProfileMode: TMaskProfileMode): TMaskProfileMetrics;
var
  I, N, RoiCount: Integer;
  SumH, SumU, SumHT, SumTT, Alpha, RefMean, H, T, Err, SumErrSq, MinErr, MaxErr: Double;
begin
  Result := Default(TMaskProfileMetrics);
  N := Length(AMap);
  if (N = 0) or (Length(ATargetMap) < N) or (Length(ARoiMask) < N) then
    Exit;

  RoiCount := 0;
  SumH := 0.0;
  SumU := 0.0;
  SumHT := 0.0;
  SumTT := 0.0;
  Result.MinThicknessA := 1.0e30;
  Result.MaxThicknessA := 0.0;

  for I := 0 to N - 1 do
  begin
    if ARoiMask[I] = 0 then
      Continue;
    H := AMap[I];
    T := ATargetMap[I];
    Inc(RoiCount);
    SumH := SumH + H;
    if I <= High(AUnmaskedMap) then
      SumU := SumU + AUnmaskedMap[I];
    SumHT := SumHT + H * T;
    SumTT := SumTT + T * T;
    if H < Result.MinThicknessA then Result.MinThicknessA := H;
    if H > Result.MaxThicknessA then Result.MaxThicknessA := H;
  end;

  if RoiCount = 0 then
  begin
    Result.MinThicknessA := 0.0;
    Exit;
  end;

  Result.MeanThicknessA := SumH / RoiCount;
  if SumU > 1.0e-12 then
    Result.TransmissionPct := 100.0 * (SumH / SumU)
  else
    Result.TransmissionPct := 0.0;

  if (AProfileMode = mpmRelative) and (SumTT > 1.0e-12) then
    Alpha := SumHT / SumTT
  else
    Alpha := 1.0;

  RefMean := Max(1.0e-12, Result.MeanThicknessA);
  SumErrSq := 0.0;
  MinErr := 1.0e30;
  MaxErr := -1.0e30;
  for I := 0 to N - 1 do
  begin
    if ARoiMask[I] = 0 then
      Continue;
    Err := AMap[I] - Alpha * ATargetMap[I];
    SumErrSq := SumErrSq + Err * Err;
    if Err < MinErr then MinErr := Err;
    if Err > MaxErr then MaxErr := Err;
  end;

  Result.RmsPct := 100.0 * Sqrt(SumErrSq / RoiCount) / RefMean;
  Result.PvPct := 100.0 * (MaxErr - MinErr) / (2.0 * RefMean);
end;

function ComputeSmoothPenalty(const AParams: TArray<Double>): Double;
var
  I, N: Integer;
  D2: Double;
begin
  Result := 0.0;
  N := Length(AParams);
  if N < 3 then
    Exit;
  for I := 1 to N - 2 do
  begin
    D2 := AParams[I - 1] - 2.0 * AParams[I] + AParams[I + 1];
    Result := Result + D2 * D2;
  end;
  Result := Result / Max(1, N - 2);
end;

function ComputeMaskCost(const AMetrics: TMaskProfileMetrics;
  const ASettings: TMaskDesignSettings; const AParams: TArray<Double>): Double;
var
  TransFrac, Shortfall: Double;
begin
  TransFrac := EnsureRange(AMetrics.TransmissionPct * 0.01, 0.0, 1.0);
  Shortfall := Max(0.0, ASettings.MinTransmission - TransFrac);
  Result := ASettings.WeightRms * Sqr(AMetrics.RmsPct) +
            ASettings.WeightPv * Sqr(AMetrics.PvPct) +
            ASettings.WeightTrans * Sqr(Shortfall) +
            ASettings.WeightFlux * (1.0 - TransFrac) +
            ASettings.WeightSmooth * ComputeSmoothPenalty(AParams);
end;

function PrepareSourceConfigs(const AProj: TPvdProject;
  const AMatLib: TMaterialLibrary;
  out AMats: TArray<TMaterialEntry>;
  out ABergs: TArray<TBergState>;
  out ATotalPowerW: Double;
  out APAr, APO2, APN2: Double): TArray<TSourceConfig>;
var
  I, NumSources: Integer;
  Src: TPvdSourceProject;
  BergInputs: TArray<TBergInput>;
begin
  NumSources := Length(AProj.Sources);
  SetLength(AMats, NumSources);
  SetLength(ABergs, NumSources);
  SetLength(Result, NumSources);
  ATotalPowerW := 0.0;

  for I := 0 to NumSources - 1 do
  begin
    if not AMatLib.FindBySymbol(AProj.Sources[I].MaterialSymbol, AMats[I]) then
      raise EArgumentException.CreateFmt('Unknown material symbol "%s" for source %d',
        [AProj.Sources[I].MaterialSymbol, I]);
  end;

  if AProj.Reactive.Enabled then
  begin
    SetLength(BergInputs, NumSources);
    for I := 0 to NumSources - 1 do
    begin
      Src := AProj.Sources[I];
      BergInputs[I] := Default(TBergInput);
      BergInputs[I].Target := AMats[I];
      BergInputs[I].TargetAreaMm2 := Pi * Sqr(Src.Pose.TargetRadiusMm);
      BergInputs[I].WallAreaMm2 := AProj.Chamber.WallAreaMm2;
      BergInputs[I].PumpSpeedLps := AProj.Gas.PumpSpeedLps;
      BergInputs[I].IonCurrentA := Src.IonCurrentA;
      BergInputs[I].GasTempK := AProj.Gas.GasTempK;
      BergInputs[I].FlowO2Sccm := AProj.Gas.FlowO2Sccm;
      BergInputs[I].FlowN2Sccm := AProj.Gas.FlowN2Sccm;
      BergInputs[I].OxideOverNitrideDisplacementRate := AProj.Reactive.OxideOverNitrideDisplacementRate;
      BergInputs[I].AlphaTargetO2 := AProj.Reactive.AlphaTargetO2;
      BergInputs[I].AlphaWallO2 := AProj.Reactive.AlphaWallO2;
      BergInputs[I].AlphaTargetN2 := AProj.Reactive.AlphaTargetN2;
      BergInputs[I].AlphaWallN2 := AProj.Reactive.AlphaWallN2;
      BergInputs[I].YieldVoltageExp := AProj.Reactive.YieldVoltageExp;
    end;
    if (AProj.SourceMode = srmCosputter) and (NumSources > 1) then
      SolveBergCosputterSteadyState(BergInputs, ABergs,
        AProj.Reactive.InitThetaO, AProj.Reactive.InitThetaN)
    else
      for I := 0 to NumSources - 1 do
        ABergs[I] := SolveBergSteadyState(BergInputs[I],
          AProj.Reactive.InitThetaO, AProj.Reactive.InitThetaN);
  end
  else
  begin
    for I := 0 to NumSources - 1 do
      ABergs[I] := BuildNonReactiveSourceState(AMats[I],
        AProj.Sources[I].IonCurrentA, AProj.Sources[I].DischargePowerW, True);
  end;

  for I := 0 to NumSources - 1 do
  begin
    Src := AProj.Sources[I];
    ATotalPowerW := ATotalPowerW + Src.DischargePowerW;

    Result[I] := Default(TSourceConfig);
    Result[I].Pose := Src.Pose;
    Result[I].Material := AMats[I];
    if Src.UseImportedBField and (Trim(Src.BFieldCsvPath) <> '') then
      Result[I].Racetrack := LoadBFieldCsvToRacetrack(Src.BFieldCsvPath, Src.Pose.TargetRadiusMm)
    else
      Result[I].Racetrack := CreateGaussianRacetrack(Src.Pose.TargetRadiusMm, Src.RacetrackR0Mm, Src.RacetrackSigmaRMm);
    Result[I].IonCurrentA := Src.IonCurrentA;
    Result[I].BergState := ABergs[I];
    Result[I].NegIonYieldOverride := Src.NegIonYieldOverride;
  end;

  APAr := MTorrToPa(AProj.Gas.PressureArMTorr);
  if AProj.Gas.PressureO2MTorr > 0.0 then
    APO2 := MTorrToPa(AProj.Gas.PressureO2MTorr)
  else if AProj.Reactive.Enabled and (NumSources > 0) then
    APO2 := ABergs[0].PartialPressureO2Pa
  else
    APO2 := 0.0;
  if AProj.Gas.PressureN2MTorr > 0.0 then
    APN2 := MTorrToPa(AProj.Gas.PressureN2MTorr)
  else if AProj.Reactive.Enabled and (NumSources > 0) then
    APN2 := ABergs[0].PartialPressureN2Pa
  else
    APN2 := 0.0;
end;

function BuildTransportCfgFromProj(const AProj: TPvdProject;
  const ASrcCfgs: TArray<TSourceConfig>;
  APAr, APO2, APN2: Double; AParticles: Int64; ASeed: UInt64;
  const ACompiledMasks: TArray<TCompiledMask>; ARecordPackets: Boolean;
  AMaxMaskPackets: Integer; ATerminated: PInteger): TTransportConfig;
begin
  Result := Default(TTransportConfig);
  Result.Geometry := AProj.Chamber;
  if AProj.Substrate.WidthXMm > 0.0 then
    Result.Geometry.SubstrateWidthXMm := AProj.Substrate.WidthXMm;
  if AProj.Substrate.WidthYMm > 0.0 then
    Result.Geometry.SubstrateWidthYMm := AProj.Substrate.WidthYMm;
  if AProj.Substrate.HolderAreaMm2 > 0.0 then
    Result.Geometry.HolderAreaMm2 := AProj.Substrate.HolderAreaMm2;
  Result.Geometry.Masks := ACompiledMasks;
  Result.Geometry.SequentialSourceFilter := (AProj.SourceMode = srmSequential);
  Result.SourceMode := AProj.SourceMode;
  Result.Sources := ASrcCfgs;
  Result.SubstrateMotion := AProj.Substrate.Motion;
  Result.StaticFilterMode := AProj.Simulation.StaticFilterMode;
  Result.PressureArPa := APAr;
  Result.PressureO2Pa := APO2;
  Result.PressureN2Pa := APN2;
  Result.GasTempK := AProj.Gas.GasTempK;
  Result.RarefactionAlpha := AProj.Gas.RarefactionAlpha;
  Result.Potential := AProj.Simulation.Potential;
  Result.ChiMinDeg := AProj.Simulation.ChiMinDeg;
  Result.GridNx := Max(8, AProj.Simulation.GridNx);
  Result.GridNy := Max(8, AProj.Simulation.GridNy);
  Result.NumParticles := Max(1000, AParticles);
  Result.DepositionTimeSec := Max(1.0e-3, AProj.Simulation.DepositionTimeSec);
  Result.IncludeResputtering := AProj.Substrate.IncludeResputtering;
  PopulateTransportSubstrateEtchConfig(AProj, Result);
  Result.RecordMaskPackets := ARecordPackets;
  Result.MaxMaskPackets := Max(10000, AMaxMaskPackets);
  Result.ShutterTrajectory := AProj.ShutterTrajectory;
  Result.HolderTrajectory := AProj.HolderTrajectory;
  Result.Seed := ASeed;
  Result.NumThreads := AProj.Simulation.NumThreads;
  Result.CancelFlag := ATerminated;
end;

function ResolveEffectiveOuterRadius(const AProj: TPvdProject;
  const ASettings: TMaskDesignSettings; ASrcIdx: Integer): Double;
var
  ChimEn: Boolean;
  ChimR, ChimH, ChimBotZ: Double;
begin
  if ASettings.OuterRadiusMm > 0.0 then
    Exit(ASettings.OuterRadiusMm);
  case ASettings.Mount of
    mmShutter:
      if AProj.Chamber.ShutterModel = shmRotaryAperture then
        Result := Max(10.0, AProj.Chamber.ShutterApertureRadiusMm)
      else
        Result := Max(30.0, Hypot(0.5 * AProj.Substrate.WidthXMm, 0.5 * AProj.Substrate.WidthYMm) * 1.8);
    mmSourceChimney:
      begin
        if (ASrcIdx >= 0) and (ASrcIdx <= High(AProj.Sources)) then
          ResolveSourceChimney(AProj.Chamber, AProj.Sources[ASrcIdx].Pose, ChimEn, ChimR, ChimH, ChimBotZ)
        else
          ChimR := AProj.Chamber.ChimneyRadiusMm;
        if ChimR > 0.0 then
          Result := ChimR
        else
          Result := 55.0;
      end;
    mmStandaloneZ:
      Result := Max(30.0, Hypot(0.5 * AProj.Substrate.WidthXMm, 0.5 * AProj.Substrate.WidthYMm) * 1.8);
  else
    Result := 55.0;
  end;
end;

function ChooseEffectiveShape(const AProj: TPvdProject;
  const ASettings: TMaskDesignSettings): TMaskShapeKind;
begin
  if not ASettings.AutoSelectShape then
    Exit(ASettings.ShapeKind);
  if AProj.Substrate.Motion = smRotate then
    Result := mskPolarProfile
  else if AProj.Chamber.CarouselEnabled and (AProj.Chamber.HolderMotion <> cmmFixed) then
    Result := mskSlitProfile
  else if ASettings.Target.TargetKind in [mtkLinear1D, mtkPolynomial1D, mtkTable1D] then
    Result := mskSlitProfile
  else
    Result := mskRadialContour;
end;

procedure ApplyParamsToMask(var AMask: TMaskSpec; const AParams: TArray<Double>;
  const ASettings: TMaskDesignSettings);
var
  I, N: Integer;
  SafeR, MaxHalf, HalfW, SpanDeg: Double;
begin
  SafeR := Max(2.0, AMask.OuterRadiusMm - Max(0.0, ASettings.FrameMarginMm));
  case AMask.ShapeKind of
    mskSlitProfile:
      begin
        N := Length(AParams);
        SetLength(AMask.SlitKnots, N);
        for I := 0 to N - 1 do
        begin
          if N > 1 then
            AMask.SlitKnots[I].U := -SafeR * 0.96 + (2.0 * SafeR * 0.96) * (I / (N - 1))
          else
            AMask.SlitKnots[I].U := 0.0;
          MaxHalf := Sqrt(Max(0.0, Sqr(SafeR) - Sqr(AMask.SlitKnots[I].U)));
          HalfW := EnsureRange(AParams[I], 0.0, 1.0) * MaxHalf;
          AMask.SlitKnots[I].VMin := -HalfW;
          AMask.SlitKnots[I].VMax := HalfW;
        end;
        EnforceSlitMachinability(AMask.SlitKnots, AMask.OuterRadiusMm,
          ASettings.FrameMarginMm, ASettings.MinFeatureWidthMm, True);
      end;
    mskPolarProfile:
      begin
        N := Length(AParams);
        AMask.PolarNumSectors := Max(1, ASettings.PolarNumSectors);
        SpanDeg := 360.0 / AMask.PolarNumSectors;
        SetLength(AMask.PolarKnots, N);
        for I := 0 to N - 1 do
        begin
          if N > 1 then
            AMask.PolarKnots[I].R := 0.5 + (SafeR - 0.5) * (I / (N - 1))
          else
            AMask.PolarKnots[I].R := 0.5 * SafeR;
          AMask.PolarKnots[I].OpenAngleDeg := EnsureRange(AParams[I], 0.0, 1.0) * SpanDeg;
        end;
        EnforcePolarMachinability(AMask.PolarKnots, AMask.PolarNumSectors,
          AMask.OuterRadiusMm, ASettings.FrameMarginMm, ASettings.MinFeatureWidthMm);
      end;
    mskRadialContour:
      begin
        N := Length(AParams);
        SetLength(AMask.ContourRadii, N);
        for I := 0 to N - 1 do
          AMask.ContourRadii[I] := EnsureRange(AParams[I], 0.0, 1.0) * SafeR;
      end;
  end;
end;

procedure SmoothArray3Pt(var AArr: TArray<Double>; ACyclic: Boolean; ABlend: Double);
var
  Tmp: TArray<Double>;
  I, N, PrevI, NextI: Integer;
begin
  N := Length(AArr);
  if N < 3 then
    Exit;
  SetLength(Tmp, N);
  for I := 0 to N - 1 do
  begin
    if ACyclic then
    begin
      PrevI := (I + N - 1) mod N;
      NextI := (I + 1) mod N;
      Tmp[I] := AArr[I] * (1.0 - ABlend) + (0.25 * AArr[PrevI] + 0.5 * AArr[I] + 0.25 * AArr[NextI]) * ABlend;
    end
    else
    begin
      if (I = 0) or (I = N - 1) then
        Tmp[I] := AArr[I]
      else
        Tmp[I] := AArr[I] * (1.0 - ABlend) + (0.25 * AArr[I - 1] + 0.5 * AArr[I] + 0.25 * AArr[I + 1]) * ABlend;
    end;
  end;
  AArr := Tmp;
end;

function OptimizeParametricMask(const APackets: TArray<TMaskHitPacket>;
  var AMask: TMaskSpec; const AMaskIdx: Integer;
  const ASrcIndices: TArray<Integer>;
  const ATargetMap, AUnmaskedMap: TArray<Double>;
  const ARoiMask: TArray<Byte>;
  const ASheathEtchMapA: TArray<Double>;
  AGridNx, AGridNy: Integer; AWidthXMm, AWidthYMm: Double; AIsRotate: Boolean;
  const ASettings: TMaskDesignSettings;
  AProgress: TMaskOptProgressProc;
  ATerminated: PInteger): TArray<Double>;
var
  Params, BestParams, Ratios: TArray<Double>;
  AllMasks: TArray<TMaskSpec>;
  ReplayMap: TArray<Double>;
  Metrics: TMaskProfileMetrics;
  Cost, BestCost, StepSize, OrigVal, MaxP, Ratio, WSum, RSum, Pos, Dist2: Double;
  I, K, N, Pass, Iter, Ix, Iy, CellIdx, Cnt: Integer;
  HalfWx, HalfWy, Dx, Dy, Xc, Yc, SafeR, UVal, Ang, SumHT, SumTT, Alpha: Double;
  Improved: Boolean;
  Info: TMaskOptProgressInfo;
  Steps: array[0..3] of Double;

  function EvalMultiCost(const AP: TArray<Double>; out ALastMap: TArray<Double>;
    out ALastMetrics: TMaskProfileMetrics): Double;
  var
    SIdx: Integer;
    WorstPv, SumCost, SCost: Double;
    MMap: TArray<Double>;
    MMet: TMaskProfileMetrics;
  begin
    ApplyParamsToMask(AllMasks[AMaskIdx], AP, ASettings);
    SumCost := 0.0;
    WorstPv := 0.0;
    for SIdx := 0 to High(ASrcIndices) do
    begin
      MMap := EvaluateMaskReplayMap(APackets, AllMasks, ASrcIndices[SIdx],
        AGridNx, AGridNy, AWidthXMm, AWidthYMm, AIsRotate, ASheathEtchMapA);
      MMet := ComputeMaskProfileMetrics(MMap, ATargetMap, AUnmaskedMap, ARoiMask, ASettings.Target.ProfileMode);
      SCost := ComputeMaskCost(MMet, ASettings, AP);
      SumCost := SumCost + SCost;
      if MMet.PvPct > WorstPv then
        WorstPv := MMet.PvPct;
      if SIdx = 0 then
      begin
        ALastMap := MMap;
        ALastMetrics := MMet;
      end;
    end;
    if Length(ASrcIndices) > 1 then
      Result := (SumCost / Length(ASrcIndices)) + 0.5 * ASettings.WeightPv * Sqr(WorstPv)
    else
      Result := SumCost;
  end;

begin
  if AMask.ShapeKind = mskRadialContour then
    N := Max(12, Min(36, ASettings.NumKnots * 2))
  else
    N := Max(5, Min(31, ASettings.NumKnots));

  SetLength(Params, N);
  for I := 0 to N - 1 do
    Params[I] := 0.85;

  SetLength(AllMasks, AMaskIdx + 1);
  AllMasks[AMaskIdx] := CloneMaskSpec(AMask);
  SafeR := Max(2.0, AMask.OuterRadiusMm - Max(0.0, ASettings.FrameMarginMm));
  HalfWx := 0.5 * AWidthXMm;
  HalfWy := 0.5 * AWidthYMm;
  Dx := AWidthXMm / Max(1, AGridNx);
  Dy := AWidthYMm / Max(1, AGridNy);

  // Stage 1: Damped multiplicative ratio deconvolution
  SetLength(Ratios, N);
  for Iter := 1 to 14 do
  begin
    if (ATerminated <> nil) and (TInterlocked.CompareExchange(ATerminated^, 0, 0) <> 0) then
      Break;
    ApplyParamsToMask(AllMasks[AMaskIdx], Params, ASettings);
    ReplayMap := EvaluateMaskReplayMap(APackets, AllMasks, ASrcIndices[0],
      AGridNx, AGridNy, AWidthXMm, AWidthYMm, AIsRotate, ASheathEtchMapA);

    SumHT := 0.0; SumTT := 0.0;
    for CellIdx := 0 to High(ReplayMap) do
      if ARoiMask[CellIdx] <> 0 then
      begin
        SumHT := SumHT + ReplayMap[CellIdx] * ATargetMap[CellIdx];
        SumTT := SumTT + Sqr(ATargetMap[CellIdx]);
      end;
    if (ASettings.Target.ProfileMode = mpmRelative) and (SumTT > 1.0e-12) then
      Alpha := SumHT / SumTT
    else
      Alpha := 1.0;

    for K := 0 to N - 1 do
    begin
      WSum := 0.0;
      RSum := 0.0;
      Cnt := 0;
      for Iy := 0 to AGridNy - 1 do
      begin
        Yc := -HalfWy + (Iy + 0.5) * Dy;
        for Ix := 0 to AGridNx - 1 do
        begin
          CellIdx := Iy * AGridNx + Ix;
          if (ARoiMask[CellIdx] = 0) or (ReplayMap[CellIdx] <= 1.0e-6) then
            Continue;
          Xc := -HalfWx + (Ix + 0.5) * Dx;
          Ratio := (Alpha * ATargetMap[CellIdx]) / ReplayMap[CellIdx];
          if AMask.ShapeKind = mskSlitProfile then
          begin
            UVal := -SafeR * 0.96 + (2.0 * SafeR * 0.96) * (K / Max(1, N - 1));
            Pos := Xc;
            Dist2 := Sqr((Pos - UVal) / Max(2.0, SafeR * 0.35));
          end
          else if AMask.ShapeKind = mskPolarProfile then
          begin
            UVal := 0.5 + (SafeR - 0.5) * (K / Max(1, N - 1));
            Pos := Hypot(Xc, Yc);
            Dist2 := Sqr((Pos - UVal) / Max(2.0, SafeR * 0.25));
          end
          else
          begin
            Ang := (2.0 * Pi * K) / N;
            Dist2 := Sqr(Sin(0.5 * (ArcTan2(Yc, Xc) - Ang)) * 2.5);
          end;
          RSum := RSum + Exp(-Dist2) * Ratio;
          WSum := WSum + Exp(-Dist2);
          Inc(Cnt);
        end;
      end;
      if (Cnt > 0) and (WSum > 1.0e-9) then
        Ratios[K] := EnsureRange(RSum / WSum, 0.4, 2.2)
      else
        Ratios[K] := 1.0;
    end;

    for K := 0 to N - 1 do
    begin
      if AMask.Polarity = mpApertureCutout then
        Params[K] := EnsureRange(Params[K] * Power(Ratios[K], 0.55), 0.05, 1.0)
      else
        Params[K] := EnsureRange(Params[K] * Power(1.0 / Ratios[K], 0.45), 0.05, 0.95);
    end;

    SmoothArray3Pt(Params, AMask.ShapeKind = mskRadialContour, 0.35);

    if (ASettings.Target.ProfileMode = mpmRelative) and (AMask.Polarity = mpApertureCutout) then
    begin
      MaxP := 0.0;
      for K := 0 to N - 1 do
        if Params[K] > MaxP then MaxP := Params[K];
      if (MaxP > 0.05) and (MaxP < 0.98) then
        for K := 0 to N - 1 do
          Params[K] := EnsureRange(Params[K] * (0.98 / MaxP), 0.0, 1.0);
    end;
  end;

  // Stage 2: Multi-scale coordinate/pattern refinement
  BestParams := Copy(Params);
  BestCost := EvalMultiCost(BestParams, ReplayMap, Metrics);

  Steps[0] := 0.12;
  Steps[1] := 0.05;
  Steps[2] := 0.02;
  Steps[3] := 0.008;

  for Pass := 0 to High(Steps) do
  begin
    if (ATerminated <> nil) and (TInterlocked.CompareExchange(ATerminated^, 0, 0) <> 0) then
      Break;
    StepSize := Steps[Pass];
    for Iter := 0 to 2 do
    begin
      Improved := False;
      for K := 0 to N - 1 do
      begin
        if (ATerminated <> nil) and (TInterlocked.CompareExchange(ATerminated^, 0, 0) <> 0) then
          Break;
        OrigVal := BestParams[K];
        if OrigVal + StepSize <= 1.0 then
        begin
          BestParams[K] := OrigVal + StepSize;
          Cost := EvalMultiCost(BestParams, ReplayMap, Metrics);
          if Cost < BestCost - 1.0e-6 then
          begin
            BestCost := Cost;
            Improved := True;
            Continue;
          end;
        end;
        if OrigVal - StepSize >= 0.0 then
        begin
          BestParams[K] := OrigVal - StepSize;
          Cost := EvalMultiCost(BestParams, ReplayMap, Metrics);
          if Cost < BestCost - 1.0e-6 then
          begin
            BestCost := Cost;
            Improved := True;
            Continue;
          end;
        end;
        BestParams[K] := OrigVal;
      end;
      if not Improved then
        Break;
    end;

    if Assigned(AProgress) then
    begin
      EvalMultiCost(BestParams, ReplayMap, Metrics);
      Info := Default(TMaskOptProgressInfo);
      Info.Stage := Format('Optimizing mask (pass %d/4)', [Pass + 1]);
      Info.Percent := 40 + (Pass + 1) * 10;
      Info.Iteration := Pass + 1;
      Info.MaxIterations := 4;
      Info.BestCost := BestCost;
      Info.PvPct := Metrics.PvPct;
      Info.RmsPct := Metrics.RmsPct;
      Info.TransmissionPct := Metrics.TransmissionPct;
      AProgress(Info);
    end;
  end;

  ApplyParamsToMask(AMask, BestParams, ASettings);
  Result := EvaluateMaskReplayMap(APackets, AllMasks, ASrcIndices[0],
    AGridNx, AGridNy, AWidthXMm, AWidthYMm, AIsRotate, ASheathEtchMapA);
end;

function OptimizeGrid2DMaskFista(const APackets: TArray<TMaskHitPacket>;
  var AMask: TMaskSpec; AMaskIdx, ASourceIdx: Integer;
  const ATargetMap, AUnmaskedMap: TArray<Double>;
  const ARoiMask: TArray<Byte>;
  const ASheathEtchMapA: TArray<Double>;
  AGridNx, AGridNy: Integer; AWidthXMm, AWidthYMm: Double;
  const ASettings: TMaskDesignSettings): TArray<Double>;
type
  TSparseEntry = record
    Cell: Integer;
    Pix: Integer;
    W: Double;
  end;
var
  Nu, Nv, NPix, NumCells, I, C, SrcIdx, CrossCnt, Flags, MIdx, Gx, Gy, Pix, Iter: Integer;
  HalfExt, InvCell, HalfWx, HalfWy, InvDx, InvDy, Px, Py, SumA, TargetScale: Double;
  Entries: TDictionary<Int64, Double>;
  Pair: TPair<Int64, Double>;
  Sparse: TArray<TSparseEntry>;
  NumSparse: Integer;
  T, TPrev, Y, Grad, Pred, Resid, AtV, BestT: TArray<Double>;
  LVal, Step, Lambda, Beta, TNew, TOld, Thresh, BestThresh, BestCost, Cost, MaxVal, SumHT, SumTT: Double;
  Key: Int64;
  AllMasks: TArray<TMaskSpec>;
  ReplayMap: TArray<Double>;
  Metrics: TMaskProfileMetrics;
  Ix, Iy: Integer;
begin
  Nu := EnsureRange(ASettings.GridRes2D, 16, 48);
  Nv := Nu;
  NPix := Nu * Nv;
  NumCells := AGridNx * AGridNy;
  HalfExt := AMask.OuterRadiusMm;
  InvCell := Nu / Max(1.0e-6, 2.0 * HalfExt);
  HalfWx := 0.5 * AWidthXMm;
  HalfWy := 0.5 * AWidthYMm;
  InvDx := AGridNx / Max(1.0e-6, AWidthXMm);
  InvDy := AGridNy / Max(1.0e-6, AWidthYMm);

  AMask.ShapeKind := mskGrid2D;
  AMask.GridNu := Nu;
  AMask.GridNv := Nv;
  AMask.GridHalfExtentMm := HalfExt;
  SetLength(AMask.GridOpen, NPix);

  Entries := TDictionary<Int64, Double>.Create;
  try
    for I := 0 to High(APackets) do
    begin
      UnpackMaskHitPacketMeta(APackets[I].Meta, SrcIdx, CrossCnt, Flags);
      if (ASourceIdx >= 0) and (SrcIdx <> ASourceIdx) then
        Continue;
      Px := APackets[I].SubX;
      Py := APackets[I].SubY;
      if (Abs(Px) > HalfWx) or (Abs(Py) > HalfWy) then
        Continue;
      Ix := EnsureRange(Floor((Px + HalfWx) * InvDx), 0, AGridNx - 1);
      Iy := EnsureRange(Floor((Py + HalfWy) * InvDy), 0, AGridNy - 1);
      C := Iy * AGridNx + Ix;
      if ARoiMask[C] = 0 then
        Continue;
      for Iter := 0 to CrossCnt - 1 do
      begin
        MIdx := UnpackMaskIndex(APackets[I].PackedMaskIdx, Iter);
        if MIdx <> AMaskIdx then
          Continue;
        Gx := EnsureRange(Floor((APackets[I].U[Iter] + HalfExt) * InvCell), 0, Nu - 1);
        Gy := EnsureRange(Floor((APackets[I].V[Iter] + HalfExt) * InvCell), 0, Nv - 1);
        Pix := Gy * Nu + Gx;
        Key := (Int64(C) shl 24) or Int64(Pix);
        if Entries.ContainsKey(Key) then
          Entries[Key] := Entries[Key] + Double(APackets[I].WeightA)
        else
          Entries.Add(Key, Double(APackets[I].WeightA));
        Break;
      end;
    end;

    SetLength(Sparse, Entries.Count);
    NumSparse := 0;
    for Pair in Entries do
    begin
      Sparse[NumSparse].Cell := Integer(Pair.Key shr 24);
      Sparse[NumSparse].Pix := Integer(Pair.Key and $FFFFFF);
      Sparse[NumSparse].W := Pair.Value;
      Inc(NumSparse);
    end;
  finally
    Entries.Free;
  end;

  SetLength(T, NPix);
  SetLength(TPrev, NPix);
  SetLength(Y, NPix);
  SetLength(Grad, NPix);
  SetLength(AtV, NPix);
  SetLength(Pred, NumCells);
  SetLength(Resid, NumCells);

  for I := 0 to NPix - 1 do
  begin
    T[I] := 0.85;
    TPrev[I] := 0.85;
    Y[I] := 0.85;
  end;

  // Compute target scale from unmasked ROI
  SumHT := 0.0; SumTT := 0.0;
  for C := 0 to NumCells - 1 do
    if ARoiMask[C] <> 0 then
    begin
      SumHT := SumHT + AUnmaskedMap[C] * ATargetMap[C];
      SumTT := SumTT + Sqr(ATargetMap[C]);
    end;
  if (ASettings.Target.ProfileMode = mpmRelative) and (SumTT > 1.0e-12) then
    TargetScale := 0.65 * (SumHT / SumTT)
  else
    TargetScale := 1.0;

  // Estimate Lipschitz constant via power iteration
  LVal := 1.0;
  for Iter := 0 to 11 do
  begin
    for C := 0 to NumCells - 1 do Pred[C] := 0.0;
    for I := 0 to NumSparse - 1 do
      Pred[Sparse[I].Cell] := Pred[Sparse[I].Cell] + Sparse[I].W * Y[Sparse[I].Pix];
    for I := 0 to NPix - 1 do AtV[I] := 0.0;
    for I := 0 to NumSparse - 1 do
      AtV[Sparse[I].Pix] := AtV[Sparse[I].Pix] + Sparse[I].W * Pred[Sparse[I].Cell];
    MaxVal := 0.0;
    for I := 0 to NPix - 1 do MaxVal := MaxVal + Sqr(AtV[I]);
    SumA := 0.0;
    for I := 0 to NPix - 1 do SumA := SumA + Sqr(Y[I]);
    if SumA > 1.0e-18 then
      LVal := Max(1.0e-6, Sqrt(MaxVal / SumA));
    MaxVal := Sqrt(Max(1.0e-18, MaxVal));
    for I := 0 to NPix - 1 do Y[I] := AtV[I] / MaxVal;
  end;

  for I := 0 to NPix - 1 do Y[I] := 0.85;
  Lambda := Max(1.0e-4, ASettings.WeightSmooth) * LVal * 0.15;
  Step := 1.0 / Max(1.0e-6, LVal + 8.0 * Lambda);
  TOld := 1.0;

  for Iter := 1 to 100 do
  begin
    for C := 0 to NumCells - 1 do Pred[C] := 0.0;
    for I := 0 to NumSparse - 1 do
      Pred[Sparse[I].Cell] := Pred[Sparse[I].Cell] + Sparse[I].W * Y[Sparse[I].Pix];
    for C := 0 to NumCells - 1 do
      if ARoiMask[C] <> 0 then
        Resid[C] := Pred[C] - TargetScale * ATargetMap[C]
      else
        Resid[C] := 0.0;
    for I := 0 to NPix - 1 do Grad[I] := 0.0;
    for I := 0 to NumSparse - 1 do
      Grad[Sparse[I].Pix] := Grad[Sparse[I].Pix] + Sparse[I].W * Resid[Sparse[I].Cell];

    for Gy := 0 to Nv - 1 do
      for Gx := 0 to Nu - 1 do
      begin
        I := Gy * Nu + Gx;
        if Gx > 0 then Grad[I] := Grad[I] + Lambda * (Y[I] - Y[I - 1]);
        if Gx < Nu - 1 then Grad[I] := Grad[I] + Lambda * (Y[I] - Y[I + 1]);
        if Gy > 0 then Grad[I] := Grad[I] + Lambda * (Y[I] - Y[I - Nu]);
        if Gy < Nv - 1 then Grad[I] := Grad[I] + Lambda * (Y[I] - Y[I + Nu]);
      end;

    TNew := 0.5 * (1.0 + Sqrt(1.0 + 4.0 * TOld * TOld));
    Beta := (TOld - 1.0) / TNew;
    TOld := TNew;
    for I := 0 to NPix - 1 do
    begin
      TPrev[I] := T[I];
      T[I] := EnsureRange(Y[I] - Step * Grad[I], 0.0, 1.0);
      Y[I] := T[I] + Beta * (T[I] - TPrev[I]);
    end;
  end;

  // Sweep binary threshold against exact recorded-trajectory replay
  SetLength(AllMasks, AMaskIdx + 1);
  AllMasks[AMaskIdx] := CloneMaskSpec(AMask);
  BestThresh := 0.5;
  BestCost := 1.0e30;
  SetLength(BestT, 0);
  Thresh := 0.2;
  while Thresh <= 0.801 do
  begin
    for I := 0 to NPix - 1 do
      AllMasks[AMaskIdx].GridOpen[I] := Byte(Ord(T[I] >= Thresh));
    ReplayMap := EvaluateMaskReplayMap(APackets, AllMasks, ASourceIdx,
      AGridNx, AGridNy, AWidthXMm, AWidthYMm, False, ASheathEtchMapA);
    Metrics := ComputeMaskProfileMetrics(ReplayMap, ATargetMap, AUnmaskedMap, ARoiMask, ASettings.Target.ProfileMode);
    Cost := ComputeMaskCost(Metrics, ASettings, BestT);
    if Cost < BestCost then
    begin
      BestCost := Cost;
      BestThresh := Thresh;
    end;
    Thresh := Thresh + 0.1;
  end;

  for I := 0 to NPix - 1 do
    AMask.GridOpen[I] := Byte(Ord(T[I] >= BestThresh));
  AllMasks[AMaskIdx] := CloneMaskSpec(AMask);
  Result := EvaluateMaskReplayMap(APackets, AllMasks, ASourceIdx,
    AGridNx, AGridNy, AWidthXMm, AWidthYMm, False, ASheathEtchMapA);
end;

function RunMaskDesign(const AProject: TPvdProject;
  const ASettings: TMaskDesignSettings; const AProjectDir: string;
  AProgress: TMaskOptProgressProc; ATerminated: PInteger): TMaskDesignResult;
var
  SW: TStopwatch;
  MatLib: TMaterialLibrary;
  Mats: TArray<TMaterialEntry>;
  Bergs: TArray<TBergState>;
  SrcCfgs: TArray<TSourceConfig>;
  ProjWork, ProjVer: TPvdProject;
  Selected: TArray<Integer>;
  WarnList: TList<string>;
  BaseMasks, OptMasks: TArray<TMaskSpec>;
  CompiledRec, CompiledVer: TArray<TCompiledMask>;
  RecCfg, VerCfg: TTransportConfig;
  RecRes, VerRes, PreSheathRes: TTransportResult;
  TotalPowerW, PAr, PO2, PN2, WidthX, WidthY, MaxUnmaskedRoi, MaxTargetRoi, AzDeg: Double;
  I, K, SIdx, GridNx, GridNy, NumCells: Integer;
  TargetMap, UnmaskedMap, SheathEtchMap, ReplayMap: TArray<Double>;
  RoiMask: TArray<Byte>;
  TgtWarns: TArray<string>;
  EffShape: TMaskShapeKind;
  DevUsed, GpuErr: string;
  AllPoses: TArray<TSourcePose>;
  Info: TMaskOptProgressInfo;
  M: TMaskSpec;
  RecIdx: TArray<Integer>;
  IsRot, NeedPerSourceCarouselIndex: Boolean;
  PassRecRes, PassVerRes: TTransportResult;
  UnmaskedMapsBySel, VerifiedMapsBySel: TArray<TArray<Double>>;
  BaseOutLen, PIdx, CrossCnt, SrcMeta, FlagsMeta, CSlot: Integer;
  SingleMaskArr: TArray<TMaskSpec>;
  SingleRecIdx: TArray<Integer>;
  SingleSrcCfg: TArray<TSourceConfig>;
  SingleProj: TPvdProject;
  CurMaskIdx: Integer;
  PackedNew: array[0..3] of Byte;
begin
  SW := TStopwatch.StartNew;
  Result := Default(TMaskDesignResult);
  WarnList := TList<string>.Create;
  MatLib := TMaterialLibrary.Create;
  try
    MatLib.LoadFromFile(ResolveDataFilePath('materials.json'));
    ProjWork := CloneProjForMask(AProject);
    GridNx := Max(8, ProjWork.Simulation.GridNx);
    GridNy := Max(8, ProjWork.Simulation.GridNy);
    NumCells := GridNx * GridNy;
    WidthX := ProjWork.Substrate.WidthXMm;
    if WidthX <= 0.0 then WidthX := ProjWork.Chamber.SubstrateWidthXMm;
    WidthY := ProjWork.Substrate.WidthYMm;
    if WidthY <= 0.0 then WidthY := ProjWork.Chamber.SubstrateWidthYMm;
    IsRot := (ProjWork.Substrate.Motion = smRotate);

    Result.GridNx := GridNx;
    Result.GridNy := GridNy;
    Result.WidthXMm := WidthX;
    Result.WidthYMm := WidthY;

    if Length(ProjWork.Sources) = 0 then
      raise EArgumentException.Create('At least one source is required for mask design');

    // Resolve selected source indices
    if Length(ASettings.SelectedSources) > 0 then
    begin
      SetLength(Selected, Length(ASettings.SelectedSources));
      for I := 0 to High(ASettings.SelectedSources) do
        Selected[I] := EnsureRange(ASettings.SelectedSources[I], 0, High(ProjWork.Sources));
    end
    else if ASettings.MultiSourceMode = msSingleSource then
      Selected := [0]
    else
    begin
      SetLength(Selected, Length(ProjWork.Sources));
      for I := 0 to High(ProjWork.Sources) do
        Selected[I] := I;
    end;

    // Build target map and ROI
    BuildTargetMapAndRoi(ASettings.Target, GridNx, GridNy, WidthX, WidthY, IsRot, TargetMap, RoiMask, TgtWarns);
    for I := 0 to High(TgtWarns) do
      WarnList.Add(TgtWarns[I]);

    EffShape := ChooseEffectiveShape(ProjWork, ASettings);

    // Build candidate record-only masks
    if ASettings.MultiSourceMode = msPerChimney then
    begin
      SetLength(BaseMasks, Length(Selected));
      SetLength(RecIdx, Length(Selected));
      for I := 0 to High(Selected) do
      begin
        SIdx := Selected[I];
        M := CreateDefaultMaskSpec(mmSourceChimney, ResolveEffectiveOuterRadius(ProjWork, ASettings, SIdx));
        M.Id := Format('mask_ch_%d', [SIdx]);
        M.Name := Format('Chimney Mask (%s)', [ProjWork.Sources[SIdx].Name]);
        M.SourceIndex := SIdx;
        M.ZOffsetMm := ASettings.ZOffsetMm;
        M.Polarity := ASettings.Polarity;
        M.ShapeKind := EffShape;
        M.PolarNumSectors := Max(1, ASettings.PolarNumSectors);
        M.BlockOutsideOuterRadius := False;
        if M.Polarity = mpShadowBlocker then
        begin
          M.NumStruts := ASettings.NumStruts;
          M.StrutWidthMm := ASettings.StrutWidthMm;
        end;
        M.CadMount := ASettings.CadMount;
        BaseMasks[I] := M;
        RecIdx[I] := I;
      end;
    end
    else
    begin
      SetLength(BaseMasks, 1);
      SetLength(RecIdx, 1);
      SIdx := Selected[0];
      M := CreateDefaultMaskSpec(ASettings.Mount, ResolveEffectiveOuterRadius(ProjWork, ASettings, SIdx));
      M.Id := 'mask_0';
      M.Name := Format('%s Mask', [MaskMountToStr(ASettings.Mount)]);
      M.SourceIndex := SIdx;
      M.ZMm := ASettings.ZMm;
      M.ZOffsetMm := ASettings.ZOffsetMm;
      M.Polarity := ASettings.Polarity;
      M.ShapeKind := EffShape;
      M.PolarNumSectors := Max(1, ASettings.PolarNumSectors);
      M.BlockOutsideOuterRadius := (ASettings.Mount = mmStandaloneZ) or
        ((ASettings.Mount = mmShutter) and (ProjWork.Chamber.ShutterModel = shmStandard));
      if M.Polarity = mpShadowBlocker then
      begin
        M.NumStruts := ASettings.NumStruts;
        M.StrutWidthMm := ASettings.StrutWidthMm;
      end;
      M.CadMount := ASettings.CadMount;
      BaseMasks[0] := M;
      RecIdx[0] := 0;
    end;

    SrcCfgs := PrepareSourceConfigs(ProjWork, MatLib, Mats, Bergs, TotalPowerW, PAr, PO2, PN2);
    SetLength(AllPoses, Length(SrcCfgs));
    for I := 0 to High(SrcCfgs) do
      AllPoses[I] := SrcCfgs[I].Pose;

    NeedPerSourceCarouselIndex :=
      ProjWork.Chamber.CarouselEnabled and
      (ProjWork.Chamber.ShutterModel = shmRotaryAperture) and
      (ProjWork.Chamber.ShutterMotion = smmFixed);

    if Assigned(AProgress) then
    begin
      Info := Default(TMaskOptProgressInfo);
      Info.Stage := 'Recording mask-crossing trajectories';
      Info.Percent := 5;
      AProgress(Info);
    end;

    SetLength(UnmaskedMapsBySel, Length(Selected));
    RecRes := Default(TTransportResult);

    if NeedPerSourceCarouselIndex then
    begin
      WarnList.Add(Format('Carousel fixed rotary shutter auto-indexed per source (%d sources).', [Length(Selected)]));
      for I := 0 to High(Selected) do
      begin
        SIdx := Selected[I];
        SingleProj := CloneProjForMask(ProjWork);
        if Hypot(SingleProj.Sources[SIdx].Pose.CenterXMm, SingleProj.Sources[SIdx].Pose.CenterYMm) > 1.0e-3 then
        begin
          AzDeg := RadToDeg(ArcTan2(SingleProj.Sources[SIdx].Pose.CenterYMm, SingleProj.Sources[SIdx].Pose.CenterXMm));
          SingleProj.Chamber.ShutterAngleDeg := AzDeg;
          if SingleProj.Chamber.HolderMotion = cmmFixed then
            SingleProj.Chamber.HolderAngleDeg := AzDeg;
        end;
        SingleProj.SourceMode := srmSequential;
        SetLength(SingleSrcCfg, 1);
        SingleSrcCfg[0] := SrcCfgs[SIdx];
        if ASettings.MultiSourceMode = msPerChimney then
        begin
          SingleMaskArr := [CloneMaskSpec(BaseMasks[I])];
          SingleMaskArr[0].SourceIndex := 0;
          CurMaskIdx := I;
        end
        else
        begin
          SingleMaskArr := [CloneMaskSpec(BaseMasks[0])];
          SingleMaskArr[0].SourceIndex := 0;
          CurMaskIdx := 0;
        end;
        SingleRecIdx := [0];
        CompiledRec := CompileMasksForGeometry(SingleProj.Chamber, [SingleSrcCfg[0].Pose], SingleMaskArr, SingleRecIdx);
        RecCfg := BuildTransportCfgFromProj(SingleProj, SingleSrcCfg, PAr, PO2, PN2,
          ASettings.Particles, SingleProj.Simulation.Seed + UInt64(SIdx), CompiledRec, True,
          ASettings.MaxMaskPackets div Max(1, Length(Selected)), ATerminated);
        PassRecRes := RunTransportAuto(RecCfg, ASettings.UseGPU, DevUsed, GpuErr);
        Result.DeviceUsed := DevUsed;
        Result.GpuError := GpuErr;
        Result.OverflowCount := Result.OverflowCount + PassRecRes.MaskCrossingOverflowCount;
        UnmaskedMapsBySel[I] := Copy(PassRecRes.ThicknessAngstrom);

        BaseOutLen := Length(RecRes.MaskPackets);
        SetLength(RecRes.MaskPackets, BaseOutLen + Length(PassRecRes.MaskPackets));
        for PIdx := 0 to High(PassRecRes.MaskPackets) do
        begin
          UnpackMaskHitPacketMeta(PassRecRes.MaskPackets[PIdx].Meta, SrcMeta, CrossCnt, FlagsMeta);
          PassRecRes.MaskPackets[PIdx].Meta := PackMaskHitPacketMeta(SIdx, CrossCnt, FlagsMeta);
          PackedNew[0] := 0; PackedNew[1] := 0; PackedNew[2] := 0; PackedNew[3] := 0;
          for CSlot := 0 to Min(3, CrossCnt - 1) do
            PackedNew[CSlot] := Byte(CurMaskIdx and $FF);
          PassRecRes.MaskPackets[PIdx].PackedMaskIdx := PackMaskIndices(PackedNew);
          RecRes.MaskPackets[BaseOutLen + PIdx] := PassRecRes.MaskPackets[PIdx];
        end;
      end;
      Result.PacketCount := Length(RecRes.MaskPackets);
    end
    else
    begin
      CompiledRec := CompileMasksForGeometry(ProjWork.Chamber, AllPoses, BaseMasks, RecIdx);
      RecCfg := BuildTransportCfgFromProj(ProjWork, SrcCfgs, PAr, PO2, PN2,
        ASettings.Particles, ProjWork.Simulation.Seed, CompiledRec, True,
        ASettings.MaxMaskPackets, ATerminated);
      RecRes := RunTransportAuto(RecCfg, ASettings.UseGPU, DevUsed, GpuErr);
      Result.DeviceUsed := DevUsed;
      Result.GpuError := GpuErr;
      Result.PacketCount := Length(RecRes.MaskPackets);
      Result.OverflowCount := RecRes.MaskCrossingOverflowCount;
      for I := 0 to High(Selected) do
        UnmaskedMapsBySel[I] := Copy(RecRes.SourceThicknessAngstrom[Selected[I]]);
    end;

    // Optional sheath ion-bias resputtering etch map (unmasked baseline)
    SetLength(SheathEtchMap, NumCells);
    for I := 0 to NumCells - 1 do
      SheathEtchMap[I] := 0.0;
    if ProjWork.Substrate.IncludeIonBiasResputtering and (not NeedPerSourceCarouselIndex) then
    begin
      PreSheathRes := Default(TTransportResult);
      PreSheathRes.GridNx := RecRes.GridNx;
      PreSheathRes.GridNy := RecRes.GridNy;
      PreSheathRes.ThicknessAngstrom := Copy(RecRes.ThicknessAngstrom);
      PreSheathRes.SourceThicknessAngstrom := Copy(RecRes.SourceThicknessAngstrom);
      for I := 0 to High(RecRes.SourceThicknessAngstrom) do
        PreSheathRes.SourceThicknessAngstrom[I] := Copy(RecRes.SourceThicknessAngstrom[I]);
      PreSheathRes.FluxBySpecies := RecRes.FluxBySpecies;
      PreSheathRes.SpeciesKinds := RecRes.SpeciesKinds;
      PreSheathRes.SpeciesNames := RecRes.SpeciesNames;
      PreSheathRes.SubstrateThetaO := RecRes.SubstrateThetaO;
      PreSheathRes.SubstrateThetaN := RecRes.SubstrateThetaN;
      ApplySheathResputteringForProject(ProjWork, Mats, TotalPowerW, PAr, PO2, PN2, PreSheathRes);
      for I := 0 to Min(NumCells - 1, High(RecRes.ThicknessAngstrom)) do
        SheathEtchMap[I] := Max(0.0, RecRes.ThicknessAngstrom[I] - PreSheathRes.ThicknessAngstrom[I]);
    end;

    // Optimize mask(s) via exact recorded-trajectory replay
    OptMasks := CloneMaskSpecs(BaseMasks);
    SetLength(Result.SourceOutcomes, Length(Selected));

    if ASettings.MultiSourceMode = msSharedShutter then
    begin
      UnmaskedMap := Copy(UnmaskedMapsBySel[0]);
      if EffShape = mskGrid2D then
        ReplayMap := OptimizeGrid2DMaskFista(RecRes.MaskPackets, OptMasks[0], 0, Selected[0],
          TargetMap, UnmaskedMap, RoiMask, SheathEtchMap, GridNx, GridNy, WidthX, WidthY, ASettings)
      else
        ReplayMap := OptimizeParametricMask(RecRes.MaskPackets, OptMasks[0], 0, Selected,
          TargetMap, UnmaskedMap, RoiMask, SheathEtchMap, GridNx, GridNy, WidthX, WidthY, IsRot,
          ASettings, AProgress, ATerminated);

      for I := 0 to High(Selected) do
      begin
        SIdx := Selected[I];
        Result.SourceOutcomes[I].SourceIndex := SIdx;
        Result.SourceOutcomes[I].SourceName := ProjWork.Sources[SIdx].Name;
        Result.SourceOutcomes[I].MaskIndex := 0;
        Result.SourceOutcomes[I].TargetMapA := Copy(TargetMap);
        Result.SourceOutcomes[I].RoiMask := Copy(RoiMask);
        Result.SourceOutcomes[I].UnmaskedMapA := Copy(UnmaskedMapsBySel[I]);
        Result.SourceOutcomes[I].ReplayMapA := EvaluateMaskReplayMap(RecRes.MaskPackets, OptMasks,
          SIdx, GridNx, GridNy, WidthX, WidthY, IsRot, SheathEtchMap);
        Result.SourceOutcomes[I].UnmaskedMetrics := ComputeMaskProfileMetrics(
          Result.SourceOutcomes[I].UnmaskedMapA, TargetMap, Result.SourceOutcomes[I].UnmaskedMapA,
          RoiMask, ASettings.Target.ProfileMode);
        Result.SourceOutcomes[I].ReplayMetrics := ComputeMaskProfileMetrics(
          Result.SourceOutcomes[I].ReplayMapA, TargetMap, Result.SourceOutcomes[I].UnmaskedMapA,
          RoiMask, ASettings.Target.ProfileMode);
      end;
    end
    else
    begin
      for I := 0 to High(Selected) do
      begin
        SIdx := Selected[I];
        K := 0;
        if I <= High(OptMasks) then K := I;
        UnmaskedMap := Copy(UnmaskedMapsBySel[I]);
        if EffShape = mskGrid2D then
          ReplayMap := OptimizeGrid2DMaskFista(RecRes.MaskPackets, OptMasks[K], K, SIdx,
            TargetMap, UnmaskedMap, RoiMask, SheathEtchMap, GridNx, GridNy, WidthX, WidthY, ASettings)
        else
          ReplayMap := OptimizeParametricMask(RecRes.MaskPackets, OptMasks[K], K, [SIdx],
            TargetMap, UnmaskedMap, RoiMask, SheathEtchMap, GridNx, GridNy, WidthX, WidthY, IsRot,
            ASettings, AProgress, ATerminated);

        Result.SourceOutcomes[I].SourceIndex := SIdx;
        Result.SourceOutcomes[I].SourceName := ProjWork.Sources[SIdx].Name;
        Result.SourceOutcomes[I].MaskIndex := K;
        Result.SourceOutcomes[I].TargetMapA := Copy(TargetMap);
        Result.SourceOutcomes[I].RoiMask := Copy(RoiMask);
        Result.SourceOutcomes[I].UnmaskedMapA := UnmaskedMap;
        Result.SourceOutcomes[I].ReplayMapA := ReplayMap;
        Result.SourceOutcomes[I].UnmaskedMetrics := ComputeMaskProfileMetrics(
          UnmaskedMap, TargetMap, UnmaskedMap, RoiMask, ASettings.Target.ProfileMode);
        Result.SourceOutcomes[I].ReplayMetrics := ComputeMaskProfileMetrics(
          ReplayMap, TargetMap, UnmaskedMap, RoiMask, ASettings.Target.ProfileMode);
      end;
    end;

    // Check mpmAbsolute feasibility without mutating DepositionTimeSec
    if ASettings.Target.ProfileMode = mpmAbsolute then
    begin
      MaxUnmaskedRoi := 0.0;
      MaxTargetRoi := 0.0;
      for I := 0 to NumCells - 1 do
        if RoiMask[I] <> 0 then
        begin
          if Result.SourceOutcomes[0].UnmaskedMapA[I] > MaxUnmaskedRoi then
            MaxUnmaskedRoi := Result.SourceOutcomes[0].UnmaskedMapA[I];
          if TargetMap[I] > MaxTargetRoi then
            MaxTargetRoi := TargetMap[I];
        end;
      if (MaxTargetRoi > 0.0) and (MaxUnmaskedRoi < MaxTargetRoi) then
      begin
        Result.InfeasibleAbsoluteTarget := True;
        if MaxUnmaskedRoi > 1.0e-9 then
          Result.SuggestedMinDepTimeSec := ProjWork.Simulation.DepositionTimeSec * (MaxTargetRoi / MaxUnmaskedRoi)
        else
          Result.SuggestedMinDepTimeSec := 0.0;
        WarnList.Add(Format('Absolute target exceeds unmasked flux (max %.2f A < %.2f A). DepositionTimeSec kept unchanged; suggested min time %.1f s.',
          [MaxUnmaskedRoi, MaxTargetRoi, Result.SuggestedMinDepTimeSec]));
      end;
    end;

    Result.DesignedMasks := CloneMaskSpecs(OptMasks);
    Result.UpdatedProject := CloneProjForMask(AProject);
    Result.UpdatedProject.Masks := CloneMaskSpecs(OptMasks);
    Result.UpdatedProject.MaskDesign := CloneMaskDesignSettings(ASettings);

    // Step 4: Mandatory independent-seed full-MC verification
    if ASettings.VerifyFullMc and
       ((ATerminated = nil) or (TInterlocked.CompareExchange(ATerminated^, 0, 0) = 0)) then
    begin
      if Assigned(AProgress) then
      begin
        Info := Default(TMaskOptProgressInfo);
        Info.Stage := 'Verifying final mask with full MC';
        Info.Percent := 85;
        AProgress(Info);
      end;
      if NeedPerSourceCarouselIndex then
      begin
        SetLength(VerifiedMapsBySel, Length(Selected));
        for I := 0 to High(Selected) do
        begin
          SIdx := Selected[I];
          SingleProj := CloneProjForMask(ProjWork);
          if Hypot(SingleProj.Sources[SIdx].Pose.CenterXMm, SingleProj.Sources[SIdx].Pose.CenterYMm) > 1.0e-3 then
          begin
            AzDeg := RadToDeg(ArcTan2(SingleProj.Sources[SIdx].Pose.CenterYMm, SingleProj.Sources[SIdx].Pose.CenterXMm));
            SingleProj.Chamber.ShutterAngleDeg := AzDeg;
            if SingleProj.Chamber.HolderMotion = cmmFixed then
              SingleProj.Chamber.HolderAngleDeg := AzDeg;
          end;
          SingleProj.SourceMode := srmSequential;
          SetLength(SingleSrcCfg, 1);
          SingleSrcCfg[0] := SrcCfgs[SIdx];
          if ASettings.MultiSourceMode = msPerChimney then
          begin
            SingleMaskArr := [CloneMaskSpec(OptMasks[I])];
            SingleMaskArr[0].SourceIndex := 0;
          end
          else
          begin
            SingleMaskArr := [CloneMaskSpec(OptMasks[0])];
            SingleMaskArr[0].SourceIndex := 0;
          end;
          CompiledVer := CompileMasksForGeometry(SingleProj.Chamber, [SingleSrcCfg[0].Pose], SingleMaskArr);
          VerCfg := BuildTransportCfgFromProj(SingleProj, SingleSrcCfg, PAr, PO2, PN2,
            ASettings.Particles, (SingleProj.Simulation.Seed + UInt64(SIdx)) xor UInt64($A5A5A5A5),
            CompiledVer, False, 0, ATerminated);
          PassVerRes := RunTransportAuto(VerCfg, ASettings.UseGPU, DevUsed, GpuErr);
          VerifiedMapsBySel[I] := Copy(PassVerRes.ThicknessAngstrom);
        end;
        Result.VerifiedFullMc := True;
        for I := 0 to High(Result.SourceOutcomes) do
        begin
          Result.SourceOutcomes[I].VerifiedMapA := VerifiedMapsBySel[I];
          Result.SourceOutcomes[I].VerifiedMetrics := ComputeMaskProfileMetrics(
            Result.SourceOutcomes[I].VerifiedMapA, TargetMap,
            Result.SourceOutcomes[I].UnmaskedMapA, RoiMask, ASettings.Target.ProfileMode);
        end;
      end
      else
      begin
        ProjVer := CloneProjForMask(ProjWork);
        ProjVer.Masks := CloneMaskSpecs(OptMasks);
        CompiledVer := CompileMasksForGeometry(ProjVer.Chamber, AllPoses, ProjVer.Masks);
        VerCfg := BuildTransportCfgFromProj(ProjVer, SrcCfgs, PAr, PO2, PN2,
          ASettings.Particles, ProjVer.Simulation.Seed xor UInt64($A5A5A5A5),
          CompiledVer, False, 0, ATerminated);
        VerRes := RunTransportAuto(VerCfg, ASettings.UseGPU, DevUsed, GpuErr);
        if ProjVer.Substrate.IncludeIonBiasResputtering then
          ApplySheathResputteringForProject(ProjVer, Mats, TotalPowerW, PAr, PO2, PN2, VerRes);

        Result.VerifiedFullMc := True;
        for I := 0 to High(Result.SourceOutcomes) do
        begin
          SIdx := Result.SourceOutcomes[I].SourceIndex;
          if SIdx <= High(VerRes.SourceThicknessAngstrom) then
            Result.SourceOutcomes[I].VerifiedMapA := Copy(VerRes.SourceThicknessAngstrom[SIdx])
          else
            Result.SourceOutcomes[I].VerifiedMapA := Copy(VerRes.ThicknessAngstrom);
          Result.SourceOutcomes[I].VerifiedMetrics := ComputeMaskProfileMetrics(
            Result.SourceOutcomes[I].VerifiedMapA, TargetMap,
            Result.SourceOutcomes[I].UnmaskedMapA, RoiMask, ASettings.Target.ProfileMode);
        end;
      end;
    end;

    if Assigned(AProgress) then
    begin
      Info := Default(TMaskOptProgressInfo);
      Info.Stage := 'Mask design complete';
      Info.Percent := 100;
      if Length(Result.SourceOutcomes) > 0 then
      begin
        if Result.VerifiedFullMc then
        begin
          Info.PvPct := Result.SourceOutcomes[0].VerifiedMetrics.PvPct;
          Info.RmsPct := Result.SourceOutcomes[0].VerifiedMetrics.RmsPct;
          Info.TransmissionPct := Result.SourceOutcomes[0].VerifiedMetrics.TransmissionPct;
        end
        else
        begin
          Info.PvPct := Result.SourceOutcomes[0].ReplayMetrics.PvPct;
          Info.RmsPct := Result.SourceOutcomes[0].ReplayMetrics.RmsPct;
          Info.TransmissionPct := Result.SourceOutcomes[0].ReplayMetrics.TransmissionPct;
        end;
      end;
      AProgress(Info);
    end;

    Result.Warnings := WarnList.ToArray;
    SW.Stop;
    Result.ElapsedMs := SW.Elapsed.TotalMilliseconds;
  finally
    MatLib.Free;
    WarnList.Free;
  end;
end;

end.
