unit frame_FitView;

interface

uses
  Winapi.Windows, System.SysUtils, System.Classes,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.ExtCtrls, Vcl.Grids, Vcl.StdCtrls,
  RzCommon, RzPanel, RzTabs, RzLabel, RzEdit, RzRadChk, RzButton,
  PVDCalc.Types,
  PVDCalc.Geometry,
  PVDCalc.ProjectIO,
  PVDCalc.LFPSO,
  PVDCalc.GuiWorker,
  PVDCalc.PlotRenderer;

type
  TframeFitView = class(TFrame)
    pgFit: TRzPageControl;
    tsCalibration: TRzTabSheet;
    pnlFitTop: TRzPanel;
    lblPop: TRzLabel;
    edtLfpsoPop: TRzEdit;
    lblMaxIter: TRzLabel;
    edtLfpsoMaxIter: TRzEdit;
    lblTol: TRzLabel;
    edtLfpsoTol: TRzEdit;
    lblFitParticles: TRzLabel;
    edtLfpsoParticles: TRzEdit;
    lblRelSigma: TRzLabel;
    edtLfpsoRelSigma: TRzEdit;
    chkConstriction: TRzCheckBox;
    chkShake: TRzCheckBox;
    btnRunFit: TRzButton;
    btnApplyFit: TRzButton;
    pnlFitSplitTop: TRzPanel;
    pnlDatasets: TRzPanel;
    lblDatasets: TRzLabel;
    grdDatasets: TStringGrid;
    splDatasetsBounds: TSplitter;
    pnlBounds: TRzPanel;
    lblBounds: TRzLabel;
    grdFitBounds: TStringGrid;
    splFitBottom: TSplitter;
    pnlFitBottom: TRzPanel;
    pnlFitConv: TRzPanel;
    pbFitConv: TPaintBox;
    splFitResults: TSplitter;
    pnlFitResults: TRzPanel;
    lblFitSummary: TRzLabel;
    grdFitResults: TStringGrid;
    tsBladeRamp: TRzTabSheet;
    pnlBladeControls: TRzPanel;
    lblBladeXStart: TRzLabel;
    edtBladeStartX: TRzEdit;
    lblBladeXEnd: TRzLabel;
    edtBladeEndX: TRzEdit;
    lblBladeSegments: TRzLabel;
    edtBladeSegments: TRzEdit;
    lblBladeThickStart: TRzLabel;
    edtBladeTargetStartA: TRzEdit;
    lblBladeThickEnd: TRzLabel;
    edtBladeTargetEndA: TRzEdit;
    lblBladeMinSpeed: TRzLabel;
    edtBladeMinSpeed: TRzEdit;
    lblBladeMaxSpeed: TRzLabel;
    edtBladeMaxSpeed: TRzEdit;
    lblBladeMaxAccel: TRzLabel;
    edtBladeMaxAccel: TRzEdit;
    lblBladePitch: TRzLabel;
    edtBladeStepPitch: TRzEdit;
    lblBladeSmooth: TRzLabel;
    edtBladeSmoothLambda: TRzEdit;
    btnRunBladeOpt: TRzButton;
    btnApplyBlade: TRzButton;
    lblBladeStatus: TRzLabel;
    pnlBladePlot: TRzPanel;
    pbBladeRamp: TPaintBox;
    tsSetpoints: TRzTabSheet;
    pnlSetpointsTop: TRzPanel;
    chkTargetRate: TRzCheckBox;
    edtTargetRate: TRzEdit;
    lblRateWeight: TRzLabel;
    edtRateWeight: TRzEdit;
    chkMaxNonUnif: TRzCheckBox;
    edtMaxNonUnif: TRzEdit;
    lblNonUnifWeight: TRzLabel;
    edtNonUnifWeight: TRzEdit;
    chkTargetDepE: TRzCheckBox;
    edtTargetDepE: TRzEdit;
    lblDepEWeight: TRzLabel;
    edtDepEWeight: TRzEdit;
    chkTargetIonNeutral: TRzCheckBox;
    edtTargetIonNeutral: TRzEdit;
    lblIonNeutralWeight: TRzLabel;
    edtIonNeutralWeight: TRzEdit;
    btnRunSetpoints: TRzButton;
    btnApplySetpoints: TRzButton;
    lblSetpointsStatus: TRzLabel;
    pnlSetpointsBody: TRzPanel;
    pnlSetpointControls: TRzPanel;
    lblSetpointControls: TRzLabel;
    grdSetpointControls: TStringGrid;
    splSetpoints: TSplitter;
    pnlSetpointsResult: TRzPanel;
    lblSetpointsResTitle: TRzLabel;
    grdSetpointsResult: TStringGrid;
    procedure btnRunFitClick(Sender: TObject);
    procedure btnApplyFitClick(Sender: TObject);
    procedure btnRunBladeOptClick(Sender: TObject);
    procedure btnApplyBladeClick(Sender: TObject);
    procedure btnRunSetpointsClick(Sender: TObject);
    procedure btnApplySetpointsClick(Sender: TObject);
    procedure pbFitConvPaint(Sender: TObject);
    procedure pbBladeRampPaint(Sender: TObject);
    procedure pnlFitConvResize(Sender: TObject);
    procedure pnlBladePlotResize(Sender: TObject);
  private
    FBaseDatasets: TArray<TCalibrationDatasetSpec>;
    FBaseBounds: TArray<TFitParamBound>;
    FConvIters: TArray<Integer>;
    FConvCosts: TArray<Double>;
    FConvTitle: string;
    FConvergenceBitmap: TBitmap;
    FLastBladeTargetX: TArray<Double>;
    FLastBladeTargetThickA: TArray<Double>;
    FLastBladePredThickA: TArray<Double>;
    FLastBladeTraj: TBladeTrajectory;
    FBladeRampBitmap: TBitmap;
    FHasFitProject: Boolean;
    FLastFitProject: TPvdProject;
    FHasBladeProject: Boolean;
    FLastBladeProject: TPvdProject;
    FHasSetpointsProject: Boolean;
    FLastSetpointsProject: TPvdProject;
    FOnRequestRunFit: TNotifyEvent;
    FOnRequestRunBladeOpt: TNotifyEvent;
    FOnRequestRunSetpointsOpt: TNotifyEvent;
    FOnApplyProjectUpdate: TProc<TPvdProject>;
    procedure InitGridHeaders;
    procedure PopulateDefaultSetpointControls(const AProject: TPvdProject);
    procedure RebuildConvergenceBitmap;
    procedure RebuildBladeRampBitmap;
  protected
    procedure CreateParams(var Params: TCreateParams); override;
    procedure SetParent(AParent: TWinControl); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure LoadFromProject(const AProject: TPvdProject);
    procedure SaveToProject(var AProject: TPvdProject);
    procedure AppendFitProgress(const AInfo: TLfpsoProgressInfo);
    procedure BindFitResult(const ARes: TFitChamberResult);
    procedure BindBladeRampResult(const ARes: TBladeRampOptimizeResult);
    procedure BindSetpointsResult(const ARes: TProcessSetpointsOptimizeResult);
    function BuildBladeRampInput: TBladeRampOptimizeInput;
    function BuildSetpointControls: TArray<TSetpointControlBound>;
    function BuildSetpointTargets: TProcessSetpointTargets;
    property OnRequestRunFit: TNotifyEvent read FOnRequestRunFit write FOnRequestRunFit;
    property OnRequestRunBladeOpt: TNotifyEvent read FOnRequestRunBladeOpt write FOnRequestRunBladeOpt;
    property OnRequestRunSetpointsOpt: TNotifyEvent
      read FOnRequestRunSetpointsOpt write FOnRequestRunSetpointsOpt;
    property OnApplyProjectUpdate: TProc<TPvdProject>
      read FOnApplyProjectUpdate write FOnApplyProjectUpdate;
    property ConvergenceBitmap: TBitmap read FConvergenceBitmap;
    property BladeRampBitmap: TBitmap read FBladeRampBitmap;
  end;

implementation

uses
  System.Math, System.Generics.Collections;

{$R *.dfm}

const
  SETPOINT_CONTROL_KEYS: array[TSetpointControlId] of string = (
    'pressure_ar_mTorr',
    'lift_z_mm',
    'discharge_power_W',
    'ion_current_A',
    'bias_V',
    'flow_o2_sccm',
    'flow_n2_sccm'
  );

function CalKindToText(AKind: TCalDatasetKind): string;
begin
  case AKind of
    cdkProfilmProfile: Result := 'profilm_profile';
    cdkXrcxRatePoint: Result := 'xrcx_rate_point';
    cdkReactiveHysteresis: Result := 'reactive_hysteresis';
    cdkTelemetryRun: Result := 'telemetry_run';
  else
    Result := 'profilm_profile';
  end;
end;

function TextToCalKind(const AStr: string): TCalDatasetKind;
var
  S: string;
begin
  S := LowerCase(Trim(AStr));
  if S = 'xrcx_rate_point' then
    Result := cdkXrcxRatePoint
  else if S = 'reactive_hysteresis' then
    Result := cdkReactiveHysteresis
  else if S = 'telemetry_run' then
    Result := cdkTelemetryRun
  else
    Result := cdkProfilmProfile;
end;

function TryTextToSetpointControl(const AStr: string; out AId: TSetpointControlId): Boolean;
var
  S: string;
  C: TSetpointControlId;
begin
  S := Trim(AStr);
  for C := Low(TSetpointControlId) to High(TSetpointControlId) do
    if SameText(S, SETPOINT_CONTROL_KEYS[C]) then
    begin
      AId := C;
      Exit(True);
    end;
  AId := scPressureArMTorr;
  Result := False;
end;

function ParseBoolCell(const AStr: string; ADefault: Boolean): Boolean;
var
  S: string;
begin
  S := LowerCase(Trim(AStr));
  if (S = '1') or (S = 'true') or (S = 'yes') or (S = 'y') then
    Result := True
  else if (S = '0') or (S = 'false') or (S = 'no') or (S = 'n') then
    Result := False
  else
    Result := ADefault;
end;

function BoolToCell(AVal: Boolean): string;
begin
  if AVal then
    Result := 'True'
  else
    Result := 'False';
end;

function ParseDoubleEdit(const AText: string; ADefault: Double): Double;
begin
  if not TryStrToFloat(Trim(AText), Result, TFormatSettings.Invariant) then
    Result := ADefault;
end;

procedure TframeFitView.CreateParams(var Params: TCreateParams);
begin
  inherited CreateParams(Params);
  if (Parent = nil) and (ParentWindow = 0) then
  begin
    Params.Style := (Params.Style and (not WS_CHILD) and (not WS_VISIBLE)) or WS_POPUP;
    Params.WndParent := HWND_MESSAGE;
  end;
end;

procedure TframeFitView.SetParent(AParent: TWinControl);
begin
  if (Parent = nil) and (AParent <> nil) and HandleAllocated then
    DestroyHandle;
  inherited SetParent(AParent);
end;

constructor TframeFitView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FConvTitle := 'LFPSO Convergence';
  InitGridHeaders;
  PopulateDefaultSetpointControls(Default(TPvdProject));
end;

destructor TframeFitView.Destroy;
begin
  FConvergenceBitmap.Free;
  FBladeRampBitmap.Free;
  inherited Destroy;
end;

procedure TframeFitView.InitGridHeaders;
begin
  grdDatasets.Cells[0, 0] := 'Enabled';
  grdDatasets.Cells[1, 0] := 'Name';
  grdDatasets.Cells[2, 0] := 'Kind';
  grdDatasets.Cells[3, 0] := 'Weight';
  grdDatasets.Cells[4, 0] := 'File Path';

  grdFitBounds.Cells[0, 0] := 'Enabled';
  grdFitBounds.Cells[1, 0] := 'Parameter';
  grdFitBounds.Cells[2, 0] := 'SrcIdx';
  grdFitBounds.Cells[3, 0] := 'Min';
  grdFitBounds.Cells[4, 0] := 'Max';
  grdFitBounds.Cells[5, 0] := 'Init';
  grdFitBounds.Cells[6, 0] := 'LogScale';

  grdFitResults.Cells[0, 0] := 'Item';
  grdFitResults.Cells[1, 0] := 'Value';

  grdSetpointControls.Cells[0, 0] := 'Enabled';
  grdSetpointControls.Cells[1, 0] := 'Control';
  grdSetpointControls.Cells[2, 0] := 'SrcIdx';
  grdSetpointControls.Cells[3, 0] := 'Min';
  grdSetpointControls.Cells[4, 0] := 'Max';
  grdSetpointControls.Cells[5, 0] := 'Init';

  grdSetpointsResult.Cells[0, 0] := 'Metric';
  grdSetpointsResult.Cells[1, 0] := 'Achieved';
end;

procedure TframeFitView.PopulateDefaultSetpointControls(const AProject: TPvdProject);
var
  InvFS: TFormatSettings;
  PAr, LiftZ, PowerW, IonA, BiasV, FlowO2, FlowN2: Double;

  procedure SetRow(ARow: Integer; AEnabled: Boolean; ACtrl: TSetpointControlId;
    ASrcIdx: Integer; AMin, AMax, AInit: Double);
  begin
    grdSetpointControls.Cells[0, ARow] := BoolToCell(AEnabled);
    grdSetpointControls.Cells[1, ARow] := SETPOINT_CONTROL_KEYS[ACtrl];
    grdSetpointControls.Cells[2, ARow] := IntToStr(ASrcIdx);
    grdSetpointControls.Cells[3, ARow] := Format('%.4g', [AMin], InvFS);
    grdSetpointControls.Cells[4, ARow] := Format('%.4g', [AMax], InvFS);
    grdSetpointControls.Cells[5, ARow] := Format('%.4g', [AInit], InvFS);
  end;

begin
  InvFS := TFormatSettings.Invariant;
  PAr := Max(0.5, AProject.Gas.PressureArMTorr);
  if Length(AProject.Sources) > 0 then
  begin
    LiftZ := Max(30.0, AProject.Sources[0].Pose.LiftZMm);
    PowerW := Max(50.0, AProject.Sources[0].DischargePowerW);
    IonA := Max(0.1, AProject.Sources[0].IonCurrentA);
  end
  else
  begin
    LiftZ := 100.0;
    PowerW := 250.0;
    IonA := 0.65;
  end;
  BiasV := AProject.Substrate.BiasV;
  FlowO2 := Max(0.0, AProject.Gas.FlowO2Sccm);
  FlowN2 := Max(0.0, AProject.Gas.FlowN2Sccm);

  grdSetpointControls.RowCount := 8;
  SetRow(1, True, scPressureArMTorr, 0, 0.5, 10.0, PAr);
  SetRow(2, True, scLiftZMm, 0, 50.0, 200.0, LiftZ);
  SetRow(3, True, scDischargePowerW, 0, 50.0, 600.0, PowerW);
  SetRow(4, False, scIonCurrentA, 0, 0.1, 2.0, IonA);
  SetRow(5, False, scBiasV, 0, -200.0, 50.0, BiasV);
  SetRow(6, False, scFlowO2Sccm, 0, 0.0, 30.0, FlowO2);
  SetRow(7, False, scFlowN2Sccm, 0, 0.0, 30.0, FlowN2);
end;

procedure TframeFitView.LoadFromProject(const AProject: TPvdProject);
var
  InvFS: TFormatSettings;
  I, C: Integer;
  Cloned: TPvdProject;
  SubW: Double;
begin
  InvFS := TFormatSettings.Invariant;
  Cloned := ClonePvdProject(AProject);

  FBaseDatasets := Cloned.CalibrationDatasets;
  FBaseBounds := Cloned.FitBounds;

  edtLfpsoPop.Text := IntToStr(Cloned.Lfpso.Population);
  edtLfpsoMaxIter.Text := IntToStr(Cloned.Lfpso.MaxIterations);
  edtLfpsoTol.Text := Format('%.6g', [Cloned.Lfpso.Tolerance], InvFS);
  edtLfpsoParticles.Text := IntToStr(Cloned.Lfpso.FitParticles);
  edtLfpsoRelSigma.Text := Format('%.6g', [Cloned.Lfpso.RelSigma], InvFS);
  chkConstriction.Checked := Cloned.Lfpso.UseConstriction;
  chkShake.Checked := Cloned.Lfpso.Shake;

  grdDatasets.RowCount := Max(2, Length(FBaseDatasets) + 1);
  if Length(FBaseDatasets) = 0 then
    for C := 0 to grdDatasets.ColCount - 1 do
      grdDatasets.Cells[C, 1] := ''
  else
    for I := 0 to High(FBaseDatasets) do
    begin
      grdDatasets.Cells[0, I + 1] := BoolToCell(FBaseDatasets[I].Enabled);
      grdDatasets.Cells[1, I + 1] := FBaseDatasets[I].Name;
      grdDatasets.Cells[2, I + 1] := CalKindToText(FBaseDatasets[I].Kind);
      grdDatasets.Cells[3, I + 1] := Format('%.4g', [FBaseDatasets[I].Weight], InvFS);
      grdDatasets.Cells[4, I + 1] := FBaseDatasets[I].FilePath;
    end;

  grdFitBounds.RowCount := Max(2, Length(FBaseBounds) + 1);
  if Length(FBaseBounds) = 0 then
    for C := 0 to grdFitBounds.ColCount - 1 do
      grdFitBounds.Cells[C, 1] := ''
  else
    for I := 0 to High(FBaseBounds) do
    begin
      grdFitBounds.Cells[0, I + 1] := BoolToCell(FBaseBounds[I].Enabled);
      grdFitBounds.Cells[1, I + 1] := FitParamIdToStr(FBaseBounds[I].Param);
      grdFitBounds.Cells[2, I + 1] := IntToStr(FBaseBounds[I].SourceIndex);
      grdFitBounds.Cells[3, I + 1] := Format('%.6g', [FBaseBounds[I].MinVal], InvFS);
      grdFitBounds.Cells[4, I + 1] := Format('%.6g', [FBaseBounds[I].MaxVal], InvFS);
      grdFitBounds.Cells[5, I + 1] := Format('%.6g', [FBaseBounds[I].InitVal], InvFS);
      grdFitBounds.Cells[6, I + 1] := BoolToCell(FBaseBounds[I].LogScale);
    end;

  SubW := Cloned.Substrate.WidthXMm;
  if SubW <= 0.0 then
    SubW := Cloned.Chamber.SubstrateWidthXMm;
  if SubW > 0.0 then
  begin
    edtBladeStartX.Text := Format('%.4g', [-0.4 * SubW], InvFS);
    edtBladeEndX.Text := Format('%.4g', [0.4 * SubW], InvFS);
  end;

  PopulateDefaultSetpointControls(Cloned);

  FConvIters := nil;
  FConvCosts := nil;
  FConvTitle := 'LFPSO Convergence';
  FLastBladeTargetX := nil;
  FLastBladeTargetThickA := nil;
  FLastBladePredThickA := nil;
  FLastBladeTraj := Default(TBladeTrajectory);
  FLastFitProject := Default(TPvdProject);
  FLastBladeProject := Default(TPvdProject);
  FLastSetpointsProject := Default(TPvdProject);
  FHasFitProject := False;
  FHasBladeProject := False;
  FHasSetpointsProject := False;
  btnApplyFit.Enabled := False;
  btnApplyBlade.Enabled := False;
  btnApplySetpoints.Enabled := False;

  grdFitResults.RowCount := 2;
  grdFitResults.Cells[0, 0] := 'Item';
  grdFitResults.Cells[1, 0] := 'Value';
  grdFitResults.Cells[0, 1] := '';
  grdFitResults.Cells[1, 1] := '';

  grdSetpointsResult.RowCount := 2;
  grdSetpointsResult.Cells[0, 0] := 'Metric';
  grdSetpointsResult.Cells[1, 0] := 'Achieved';
  grdSetpointsResult.Cells[0, 1] := '';
  grdSetpointsResult.Cells[1, 1] := '';

  lblBladeStatus.Caption := 'Ready';
  lblSetpointsStatus.Caption := 'Ready';

  FreeAndNil(FConvergenceBitmap);
  FreeAndNil(FBladeRampBitmap);
  pbFitConv.Invalidate;
  pbBladeRamp.Invalidate;
end;

procedure TframeFitView.SaveToProject(var AProject: TPvdProject);
var
  R, Count: Integer;
  NameStr, PathStr, ParamStr: string;
  Ds: TCalibrationDatasetSpec;
  Bnd: TFitParamBound;
  ParsedParam: TFitParamId;
  OutDatasets: TArray<TCalibrationDatasetSpec>;
  OutBounds: TArray<TFitParamBound>;
begin
  AProject.Lfpso.Population := Max(4, StrToIntDef(Trim(edtLfpsoPop.Text), AProject.Lfpso.Population));
  AProject.Lfpso.MaxIterations := Max(1, StrToIntDef(Trim(edtLfpsoMaxIter.Text), AProject.Lfpso.MaxIterations));
  AProject.Lfpso.Tolerance := Max(0.0, ParseDoubleEdit(edtLfpsoTol.Text, AProject.Lfpso.Tolerance));
  AProject.Lfpso.FitParticles := Max(1000, StrToInt64Def(Trim(edtLfpsoParticles.Text), AProject.Lfpso.FitParticles));
  AProject.Lfpso.RelSigma := Max(1e-6, ParseDoubleEdit(edtLfpsoRelSigma.Text, AProject.Lfpso.RelSigma));
  AProject.Lfpso.UseConstriction := chkConstriction.Checked;
  AProject.Lfpso.Shake := chkShake.Checked;

  Count := 0;
  for R := 1 to grdDatasets.RowCount - 1 do
  begin
    NameStr := Trim(grdDatasets.Cells[1, R]);
    PathStr := Trim(grdDatasets.Cells[4, R]);
    if (NameStr = '') and (PathStr = '') then
      Continue;
    if (R - 1) <= High(FBaseDatasets) then
      Ds := FBaseDatasets[R - 1]
    else
      Ds := Default(TCalibrationDatasetSpec);
    Ds.Enabled := ParseBoolCell(grdDatasets.Cells[0, R], True);
    Ds.Name := NameStr;
    Ds.Kind := TextToCalKind(grdDatasets.Cells[2, R]);
    Ds.Weight := Max(0.0, ParseDoubleEdit(grdDatasets.Cells[3, R], 1.0));
    Ds.FilePath := PathStr;
    SetLength(OutDatasets, Count + 1);
    OutDatasets[Count] := Ds;
    Inc(Count);
  end;
  AProject.CalibrationDatasets := OutDatasets;

  Count := 0;
  for R := 1 to grdFitBounds.RowCount - 1 do
  begin
    ParamStr := Trim(grdFitBounds.Cells[1, R]);
    if (ParamStr = '') or (not TryStrToFitParamId(ParamStr, ParsedParam)) then
      Continue;
    if (R - 1) <= High(FBaseBounds) then
      Bnd := FBaseBounds[R - 1]
    else
      Bnd := Default(TFitParamBound);
    Bnd.Enabled := ParseBoolCell(grdFitBounds.Cells[0, R], True);
    Bnd.Param := ParsedParam;
    Bnd.SourceIndex := Max(0, StrToIntDef(Trim(grdFitBounds.Cells[2, R]), 0));
    Bnd.MinVal := ParseDoubleEdit(grdFitBounds.Cells[3, R], Bnd.MinVal);
    Bnd.MaxVal := ParseDoubleEdit(grdFitBounds.Cells[4, R], Bnd.MaxVal);
    Bnd.InitVal := ParseDoubleEdit(grdFitBounds.Cells[5, R], Bnd.InitVal);
    Bnd.LogScale := ParseBoolCell(grdFitBounds.Cells[6, R], False);
    SetLength(OutBounds, Count + 1);
    OutBounds[Count] := Bnd;
    Inc(Count);
  end;
  AProject.FitBounds := OutBounds;
end;

procedure TframeFitView.AppendFitProgress(const AInfo: TLfpsoProgressInfo);
var
  N: Integer;
begin
  N := Length(FConvIters);
  if (N > 0) and (AInfo.Iteration <= FConvIters[N - 1]) then
  begin
    FConvIters := nil;
    FConvCosts := nil;
    N := 0;
  end;
  SetLength(FConvIters, N + 1);
  SetLength(FConvCosts, N + 1);
  FConvIters[N] := AInfo.Iteration;
  FConvCosts[N] := AInfo.BestCost;
  FConvTitle := Format('LFPSO Convergence (iter %d/%d, best=%.5g, %s)',
    [AInfo.Iteration, AInfo.MaxIterations, AInfo.BestCost, AInfo.DeviceUsed],
    TFormatSettings.Invariant);
  RebuildConvergenceBitmap;
end;

procedure TframeFitView.BindFitResult(const ARes: TFitChamberResult);
var
  InvFS: TFormatSettings;
  Rows: TArray<TPair<string, string>>;
  Count, I: Integer;

  procedure AddRow(const AKey, AVal: string);
  begin
    if Count >= Length(Rows) then
      SetLength(Rows, Length(Rows) + 16);
    Rows[Count] := TPair<string, string>.Create(AKey, AVal);
    Inc(Count);
  end;

begin
  InvFS := TFormatSettings.Invariant;
  FLastFitProject := ClonePvdProject(ARes.CalibratedProject);
  FHasFitProject := True;
  btnApplyFit.Enabled := True;

  Count := 0;
  AddRow('Best Chi2', Format('%.6g', [ARes.BestChi2], InvFS));
  AddRow('Iterations', IntToStr(ARes.IterationsRun));
  AddRow('Evaluations', IntToStr(ARes.EvaluationsRun));
  AddRow('Device', ARes.DeviceUsed);
  AddRow('Elapsed (ms)', Format('%.1f ms', [ARes.ElapsedMs], InvFS));

  for I := 0 to High(ARes.FittedParams) do
    AddRow(Format('%s [src %d]', [FitParamIdToStr(ARes.FittedParams[I].Param),
      ARes.FittedParams[I].SourceIndex]),
      Format('%.6g [%.4g..%.4g]',
        [ARes.FittedParams[I].Value, ARes.FittedParams[I].MinVal, ARes.FittedParams[I].MaxVal],
        InvFS));

  for I := 0 to High(ARes.DatasetResiduals) do
    AddRow('Dataset: ' + ARes.DatasetResiduals[I].DatasetName,
      Format('RMSE=%.4g (%.2f%%)',
        [ARes.DatasetResiduals[I].Rmse, ARes.DatasetResiduals[I].RelRmsePct], InvFS));

  grdFitResults.RowCount := Max(2, Count + 1);
  grdFitResults.Cells[0, 0] := 'Item';
  grdFitResults.Cells[1, 0] := 'Value';
  for I := 0 to Count - 1 do
  begin
    grdFitResults.Cells[0, I + 1] := Rows[I].Key;
    grdFitResults.Cells[1, I + 1] := Rows[I].Value;
  end;

  RebuildConvergenceBitmap;
end;

procedure TframeFitView.BindBladeRampResult(const ARes: TBladeRampOptimizeResult);
var
  InvFS: TFormatSettings;
  InputSnap: TBladeRampOptimizeInput;
begin
  InvFS := TFormatSettings.Invariant;
  FLastBladeProject := ClonePvdProject(ARes.UpdatedProject);
  FHasBladeProject := True;
  btnApplyBlade.Enabled := True;

  if Length(FLastBladeTargetX) <> Length(ARes.PredictedAtTargetsAngstrom) then
  begin
    InputSnap := BuildBladeRampInput;
    FLastBladeTargetX := InputSnap.TargetXMm;
    FLastBladeTargetThickA := InputSnap.TargetThicknessAngstrom;
  end;

  FLastBladePredThickA := Copy(ARes.PredictedAtTargetsAngstrom);
  FLastBladeTraj.TimesSec := Copy(ARes.Trajectory.TimesSec);
  FLastBladeTraj.BladePosXMm := Copy(ARes.Trajectory.BladePosXMm);

  lblBladeStatus.Caption := Format(
    'RMSE=%.2f '#$00C5' (%.2f%%), duration=%.1f s, vmax=%.2f mm/s',
    [ARes.RmseAngstrom, ARes.RelRmsePct, ARes.TotalDurationSec, ARes.MaxSpeedUsedMmPerS],
    InvFS);

  RebuildBladeRampBitmap;
end;

procedure TframeFitView.BindSetpointsResult(const ARes: TProcessSetpointsOptimizeResult);
var
  InvFS: TFormatSettings;
begin
  InvFS := TFormatSettings.Invariant;
  FLastSetpointsProject := ClonePvdProject(ARes.OptimizedProject);
  FHasSetpointsProject := True;
  btnApplySetpoints.Enabled := True;

  lblSetpointsStatus.Caption := Format('Best cost=%.5g in %d iterations (%.1f ms)',
    [ARes.BestCost, ARes.IterationsRun, ARes.ElapsedMs], InvFS);

  grdSetpointsResult.RowCount := 7;
  grdSetpointsResult.Cells[0, 0] := 'Metric';
  grdSetpointsResult.Cells[1, 0] := 'Achieved';
  grdSetpointsResult.Cells[0, 1] := 'Best Cost';
  grdSetpointsResult.Cells[1, 1] := Format('%.6g', [ARes.BestCost], InvFS);
  grdSetpointsResult.Cells[0, 2] := 'Deposition Rate ('#$00C5'/s)';
  grdSetpointsResult.Cells[1, 2] := Format('%.3f '#$00C5'/s', [ARes.AchievedRateAngstromPerS], InvFS);
  grdSetpointsResult.Cells[0, 3] := 'Non-Uniformity (%)';
  grdSetpointsResult.Cells[1, 3] := Format('%.2f %%', [ARes.AchievedNonUniformityPct], InvFS);
  grdSetpointsResult.Cells[0, 4] := 'Dep Energy (eV)';
  grdSetpointsResult.Cells[1, 4] := Format('%.2f eV', [ARes.AchievedDepEnergyEv], InvFS);
  grdSetpointsResult.Cells[0, 5] := 'Ion/Neutral Ratio';
  grdSetpointsResult.Cells[1, 5] := Format('%.4g', [ARes.AchievedIonToNeutralRatio], InvFS);
  grdSetpointsResult.Cells[0, 6] := 'Device';
  grdSetpointsResult.Cells[1, 6] := ARes.DeviceUsed;
end;

function TframeFitView.BuildBladeRampInput: TBladeRampOptimizeInput;
var
  StartA, EndA, Frac: Double;
  NumPts, I: Integer;
begin
  Result := Default(TBladeRampOptimizeInput);
  Result.BladeStartXMm := ParseDoubleEdit(edtBladeStartX.Text, -8.0);
  Result.BladeEndXMm := ParseDoubleEdit(edtBladeEndX.Text, 8.0);
  Result.NumSegments := Max(2, StrToIntDef(Trim(edtBladeSegments.Text), 16));
  Result.MinSpeedMmPerS := Max(1e-4, ParseDoubleEdit(edtBladeMinSpeed.Text, 0.05));
  Result.MaxSpeedMmPerS := Max(Result.MinSpeedMmPerS, ParseDoubleEdit(edtBladeMaxSpeed.Text, 10.0));
  Result.MaxAccelMmPerS2 := Max(0.0, ParseDoubleEdit(edtBladeMaxAccel.Text, 50.0));
  Result.StepPitchMm := Max(0.0, ParseDoubleEdit(edtBladeStepPitch.Text, 0.01));
  Result.SmoothnessLambda := Max(0.0, ParseDoubleEdit(edtBladeSmoothLambda.Text, 1.0));

  StartA := Max(0.0, ParseDoubleEdit(edtBladeTargetStartA.Text, 800.0));
  EndA := Max(0.0, ParseDoubleEdit(edtBladeTargetEndA.Text, 2400.0));

  NumPts := Max(3, Result.NumSegments + 1);
  SetLength(Result.TargetXMm, NumPts);
  SetLength(Result.TargetThicknessAngstrom, NumPts);
  for I := 0 to NumPts - 1 do
  begin
    Frac := I / (NumPts - 1);
    Result.TargetXMm[I] := Result.BladeStartXMm + Frac * (Result.BladeEndXMm - Result.BladeStartXMm);
    Result.TargetThicknessAngstrom[I] := StartA + Frac * (EndA - StartA);
  end;

  FLastBladeTargetX := Copy(Result.TargetXMm);
  FLastBladeTargetThickA := Copy(Result.TargetThicknessAngstrom);
end;

function TframeFitView.BuildSetpointControls: TArray<TSetpointControlBound>;
var
  R, Count: Integer;
  CtrlId: TSetpointControlId;
  Item: TSetpointControlBound;
begin
  Result := nil;
  Count := 0;
  for R := 1 to grdSetpointControls.RowCount - 1 do
  begin
    if not ParseBoolCell(grdSetpointControls.Cells[0, R], False) then
      Continue;
    if not TryTextToSetpointControl(grdSetpointControls.Cells[1, R], CtrlId) then
      Continue;
    Item := Default(TSetpointControlBound);
    Item.Control := CtrlId;
    Item.SourceIndex := Max(0, StrToIntDef(Trim(grdSetpointControls.Cells[2, R]), 0));
    Item.MinVal := ParseDoubleEdit(grdSetpointControls.Cells[3, R], 0.0);
    Item.MaxVal := ParseDoubleEdit(grdSetpointControls.Cells[4, R], Item.MinVal + 1.0);
    Item.InitVal := ParseDoubleEdit(grdSetpointControls.Cells[5, R], 0.5 * (Item.MinVal + Item.MaxVal));
    SetLength(Result, Count + 1);
    Result[Count] := Item;
    Inc(Count);
  end;
end;

function TframeFitView.BuildSetpointTargets: TProcessSetpointTargets;
begin
  Result := Default(TProcessSetpointTargets);
  Result.HasTargetRate := chkTargetRate.Checked;
  Result.TargetRateAngstromPerS := Max(0.0, ParseDoubleEdit(edtTargetRate.Text, 5.0));
  Result.RateWeight := Max(0.0, ParseDoubleEdit(edtRateWeight.Text, 1.0));

  Result.HasMaxNonUniformity := chkMaxNonUnif.Checked;
  Result.MaxNonUniformityPct := Max(0.0, ParseDoubleEdit(edtMaxNonUnif.Text, 5.0));
  Result.UniformityWeight := Max(0.0, ParseDoubleEdit(edtNonUnifWeight.Text, 1.0));

  Result.HasTargetDepEnergy := chkTargetDepE.Checked;
  Result.TargetDepEnergyEv := Max(0.0, ParseDoubleEdit(edtTargetDepE.Text, 25.0));
  Result.DepEnergyWeight := Max(0.0, ParseDoubleEdit(edtDepEWeight.Text, 1.0));

  Result.HasTargetIonToNeutral := chkTargetIonNeutral.Checked;
  Result.TargetIonToNeutralRatio := Max(0.0, ParseDoubleEdit(edtTargetIonNeutral.Text, 0.2));
  Result.IonToNeutralWeight := Max(0.0, ParseDoubleEdit(edtIonNeutralWeight.Text, 1.0));
end;

procedure TframeFitView.RebuildConvergenceBitmap;
var
  W, H: Integer;
  NewBmp: TBitmap;
begin
  W := Max(200, pbFitConv.Width);
  H := Max(160, pbFitConv.Height);
  NewBmp := RenderFitConvergenceBitmap(FConvIters, FConvCosts, FConvTitle, W, H);
  FConvergenceBitmap.Free;
  FConvergenceBitmap := NewBmp;
  pbFitConv.Invalidate;
end;

procedure TframeFitView.RebuildBladeRampBitmap;
var
  W, H: Integer;
  NewBmp: TBitmap;
begin
  W := Max(200, pbBladeRamp.Width);
  H := Max(160, pbBladeRamp.Height);
  NewBmp := RenderBladeRampFitBitmap(FLastBladeTargetX, FLastBladeTargetThickA,
    FLastBladePredThickA, FLastBladeTraj, W, H);
  FBladeRampBitmap.Free;
  FBladeRampBitmap := NewBmp;
  pbBladeRamp.Invalidate;
end;

procedure TframeFitView.btnRunFitClick(Sender: TObject);
begin
  if Assigned(FOnRequestRunFit) then
    FOnRequestRunFit(Self);
end;

procedure TframeFitView.btnApplyFitClick(Sender: TObject);
begin
  if FHasFitProject and Assigned(FOnApplyProjectUpdate) then
    FOnApplyProjectUpdate(ClonePvdProject(FLastFitProject));
end;

procedure TframeFitView.btnRunBladeOptClick(Sender: TObject);
begin
  if Assigned(FOnRequestRunBladeOpt) then
    FOnRequestRunBladeOpt(Self);
end;

procedure TframeFitView.btnApplyBladeClick(Sender: TObject);
begin
  if FHasBladeProject and Assigned(FOnApplyProjectUpdate) then
    FOnApplyProjectUpdate(ClonePvdProject(FLastBladeProject));
end;

procedure TframeFitView.btnRunSetpointsClick(Sender: TObject);
begin
  if Assigned(FOnRequestRunSetpointsOpt) then
    FOnRequestRunSetpointsOpt(Self);
end;

procedure TframeFitView.btnApplySetpointsClick(Sender: TObject);
begin
  if FHasSetpointsProject and Assigned(FOnApplyProjectUpdate) then
    FOnApplyProjectUpdate(ClonePvdProject(FLastSetpointsProject));
end;

procedure TframeFitView.pbFitConvPaint(Sender: TObject);
begin
  if FConvergenceBitmap = nil then
    RebuildConvergenceBitmap;
  if FConvergenceBitmap <> nil then
    pbFitConv.Canvas.Draw(0, 0, FConvergenceBitmap);
end;

procedure TframeFitView.pbBladeRampPaint(Sender: TObject);
begin
  if FBladeRampBitmap = nil then
    RebuildBladeRampBitmap;
  if FBladeRampBitmap <> nil then
    pbBladeRamp.Canvas.Draw(0, 0, FBladeRampBitmap);
end;

procedure TframeFitView.pnlFitConvResize(Sender: TObject);
begin
  if (Length(FConvIters) > 0) and (pbFitConv.Width >= 100) and (pbFitConv.Height >= 100) then
    RebuildConvergenceBitmap;
end;

procedure TframeFitView.pnlBladePlotResize(Sender: TObject);
begin
  if (Length(FLastBladeTargetX) > 0) and (pbBladeRamp.Width >= 100) and (pbBladeRamp.Height >= 100) then
    RebuildBladeRampBitmap;
end;

end.
