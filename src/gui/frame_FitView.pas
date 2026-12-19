unit frame_FitView;

interface

uses
  Winapi.Windows, System.SysUtils, System.Classes,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.ExtCtrls, Vcl.Grids, Vcl.StdCtrls,
  RzCommon, RzPanel, RzTabs, RzLabel, RzEdit, RzCmboBx, RzRadChk, RzButton,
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
    lblSetpointScope: TRzLabel;
    cmbSetpointScope: TRzComboBox;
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
    procedure cmbSetpointScopeChange(Sender: TObject);
    procedure pbFitConvPaint(Sender: TObject);
    procedure pbBladeRampPaint(Sender: TObject);
    procedure pnlFitConvResize(Sender: TObject);
    procedure pnlBladePlotResize(Sender: TObject);
  private
    FBaseDatasets: TArray<TCalibrationDatasetSpec>;
    FBaseBounds: TArray<TFitParamBound>;
    FDatasetOrigIdx: TArray<Integer>;
    FBoundOrigIdx: TArray<Integer>;
    FCurrentProject: TPvdProject;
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
    procedure PopulateSetpointScope(const AProject: TPvdProject);
    procedure PopulateDefaultSetpointControls(const AProject: TPvdProject);
    procedure RebuildConvergenceBitmap;
    procedure RebuildBladeRampBitmap;
  protected
    procedure CreateParams(var Params: TCreateParams); override;
    procedure SetParent(AParent: TWinControl); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure LoadFromProject(const AProject: TPvdProject; APreserveResults: Boolean = False);
    procedure SaveToProject(var AProject: TPvdProject);
    procedure SetBusy(ABusy: Boolean);
    procedure RefreshSetpointControls(const AProject: TPvdProject);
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
  FCurrentProject := Default(TPvdProject);
  PopulateSetpointScope(FCurrentProject);
  PopulateDefaultSetpointControls(FCurrentProject);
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

procedure TframeFitView.PopulateSetpointScope(const AProject: TPvdProject);
var
  PrevText: string;
  S, PrevIdx: Integer;
begin
  PrevText := cmbSetpointScope.Text;
  cmbSetpointScope.Items.BeginUpdate;
  try
    cmbSetpointScope.Items.Clear;
    if Length(AProject.Sources) > 1 then
    begin
      cmbSetpointScope.Items.Add('All Sources (Shared Distance)');
      for S := 0 to High(AProject.Sources) do
        cmbSetpointScope.Items.Add(Format('Source %d: %s (%s)',
          [S, AProject.Sources[S].Name, AProject.Sources[S].MaterialSymbol]));
    end
    else if Length(AProject.Sources) = 1 then
      cmbSetpointScope.Items.Add(Format('Source 0: %s (%s)',
        [AProject.Sources[0].Name, AProject.Sources[0].MaterialSymbol]))
    else
      cmbSetpointScope.Items.Add('All Sources');
  finally
    cmbSetpointScope.Items.EndUpdate;
  end;
  PrevIdx := cmbSetpointScope.Items.IndexOf(PrevText);
  if PrevIdx >= 0 then
    cmbSetpointScope.ItemIndex := PrevIdx
  else if cmbSetpointScope.Items.Count > 0 then
    cmbSetpointScope.ItemIndex := 0;
end;

procedure TframeFitView.cmbSetpointScopeChange(Sender: TObject);
begin
  PopulateDefaultSetpointControls(FCurrentProject);
end;

procedure TframeFitView.RefreshSetpointControls(const AProject: TPvdProject);
begin
  FCurrentProject := ClonePvdProject(AProject);
  PopulateSetpointScope(FCurrentProject);
  PopulateDefaultSetpointControls(FCurrentProject);
end;

procedure TframeFitView.PopulateDefaultSetpointControls(const AProject: TPvdProject);
var
  InvFS: TFormatSettings;
  PAr, MinP, MaxP, ClearanceZ, ChamMaxZ, LiftZ, SumZ, MinZ, MaxZ: Double;
  PowerW, MinW, MaxW, IonA, MinI, MaxI, BiasV, FlowO2, FlowN2: Double;
  RowIdx, S, SelectedSrc: Integer;
  HasO2, HasN2: Boolean;

  procedure AddRow(AEnabled: Boolean; ACtrl: TSetpointControlId;
    ASrcIdx: Integer; AMin, AMax, AInit: Double);
  begin
    if grdSetpointControls.RowCount < RowIdx + 1 then
      grdSetpointControls.RowCount := RowIdx + 1;
    grdSetpointControls.Cells[0, RowIdx] := BoolToCell(AEnabled);
    grdSetpointControls.Cells[1, RowIdx] := SETPOINT_CONTROL_KEYS[ACtrl];
    if ASrcIdx < 0 then
      grdSetpointControls.Cells[2, RowIdx] := 'All'
    else
      grdSetpointControls.Cells[2, RowIdx] := IntToStr(ASrcIdx);
    grdSetpointControls.Cells[3, RowIdx] := Format('%.4g', [AMin], InvFS);
    grdSetpointControls.Cells[4, RowIdx] := Format('%.4g', [AMax], InvFS);
    grdSetpointControls.Cells[5, RowIdx] := Format('%.4g', [AInit], InvFS);
    Inc(RowIdx);
  end;

  procedure AddSourcePowerCurrent(ASrcIdx: Integer);
  begin
    PowerW := Max(20.0, AProject.Sources[ASrcIdx].DischargePowerW);
    MinW := Min(PowerW, Max(20.0, Round(0.4 * PowerW)));
    MaxW := Max(PowerW, Min(1000.0, Round(2.5 * PowerW)));
    IonA := Max(0.05, AProject.Sources[ASrcIdx].IonCurrentA);
    MinI := Min(IonA, Max(0.05, Round(0.4 * IonA * 100.0) / 100.0));
    MaxI := Max(IonA, Min(4.0, Round(2.5 * IonA * 100.0) / 100.0));
    AddRow(True, scDischargePowerW, ASrcIdx, MinW, MaxW, PowerW);
    AddRow(False, scIonCurrentA, ASrcIdx, MinI, MaxI, IonA);
  end;

begin
  InvFS := TFormatSettings.Invariant;
  PAr := Max(0.5, AProject.Gas.PressureArMTorr);
  MinP := Min(PAr, Max(0.3, Min(0.5, 0.4 * PAr)));
  MaxP := Max(PAr, Max(5.0, 2.5 * PAr));
  BiasV := AProject.Substrate.BiasV;
  FlowO2 := Max(0.0, AProject.Gas.FlowO2Sccm);
  FlowN2 := Max(0.0, AProject.Gas.FlowN2Sccm);

  ClearanceZ := 50.0;
  if AProject.Chamber.ChimneyEnabled and (AProject.Chamber.ChimneyHeightMm > 0.0) then
    ClearanceZ := Max(ClearanceZ, AProject.Chamber.ChimneyHeightMm + 15.0);
  if AProject.Chamber.ShutterZMm > 0.0 then
    ClearanceZ := Max(ClearanceZ, AProject.Chamber.ShutterZMm + 10.0);
  if AProject.Chamber.ChamberHeightMm > 100.0 then
    ChamMaxZ := AProject.Chamber.ChamberHeightMm - 50.0
  else
    ChamMaxZ := 200.0;

  if (Length(AProject.Sources) > 1) and
     (cmbSetpointScope.ItemIndex > 0) and
     (cmbSetpointScope.ItemIndex <= Length(AProject.Sources)) then
    SelectedSrc := cmbSetpointScope.ItemIndex - 1
  else if Length(AProject.Sources) = 1 then
    SelectedSrc := 0
  else
    SelectedSrc := -1;

  RowIdx := 1;
  AddRow(True, scPressureArMTorr, -1, MinP, MaxP, PAr);

  if Length(AProject.Sources) > 0 then
  begin
    if SelectedSrc >= 0 then
    begin
      LiftZ := Max(30.0, AProject.Sources[SelectedSrc].Pose.LiftZMm);
      MinZ := Min(LiftZ, ClearanceZ);
      MaxZ := Max(LiftZ, Min(Max(180.0, 1.8 * LiftZ), Max(200.0, ChamMaxZ)));
      AddRow(True, scLiftZMm, SelectedSrc, MinZ, MaxZ, LiftZ);
      AddSourcePowerCurrent(SelectedSrc);
    end
    else
    begin
      SumZ := 0.0;
      for S := 0 to High(AProject.Sources) do
        SumZ := SumZ + Max(30.0, AProject.Sources[S].Pose.LiftZMm);
      LiftZ := SumZ / Length(AProject.Sources);
      MinZ := Min(LiftZ, ClearanceZ);
      MaxZ := Max(LiftZ, Min(Max(180.0, 1.8 * LiftZ), Max(200.0, ChamMaxZ)));
      AddRow(True, scLiftZMm, -1, MinZ, MaxZ, LiftZ);
      for S := 0 to High(AProject.Sources) do
        AddSourcePowerCurrent(S);
    end;
  end
  else
  begin
    AddRow(True, scLiftZMm, -1, 50.0, 200.0, 100.0);
    AddRow(True, scDischargePowerW, 0, 50.0, 600.0, 250.0);
    AddRow(False, scIonCurrentA, 0, 0.1, 2.0, 0.65);
  end;

  if AProject.Substrate.BiasMode in [bmDC, bmPulsedDC, bmRF] then
    AddRow(False, scBiasV, -1, -200.0, 50.0, BiasV);

  if AProject.Reactive.Enabled then
  begin
    HasO2 := (AProject.Gas.FlowO2Sccm > 0.0) or (AProject.Gas.PressureO2MTorr > 0.0) or
      (AProject.Reactive.InitThetaO > 0.0) or (AProject.Reactive.AlphaTargetO2 > 0.0);
    HasN2 := (AProject.Gas.FlowN2Sccm > 0.0) or (AProject.Gas.PressureN2MTorr > 0.0) or
      (AProject.Reactive.InitThetaN > 0.0) or (AProject.Reactive.AlphaTargetN2 > 0.0);
    if (not HasO2) and (not HasN2) then
    begin
      HasO2 := True;
      HasN2 := True;
    end;
    if HasO2 then
      AddRow(False, scFlowO2Sccm, -1, 0.0, Max(30.0, 2.0 * FlowO2), FlowO2);
    if HasN2 then
      AddRow(False, scFlowN2Sccm, -1, 0.0, Max(30.0, 2.0 * FlowN2), FlowN2);
  end;

  grdSetpointControls.RowCount := Max(2, RowIdx);
end;

procedure TframeFitView.SetBusy(ABusy: Boolean);
begin
  btnRunFit.Enabled := not ABusy;
  btnApplyFit.Enabled := (not ABusy) and FHasFitProject;
  btnRunBladeOpt.Enabled := not ABusy;
  btnApplyBlade.Enabled := (not ABusy) and FHasBladeProject;
  btnRunSetpoints.Enabled := not ABusy;
  btnApplySetpoints.Enabled := (not ABusy) and FHasSetpointsProject;
end;

procedure TframeFitView.LoadFromProject(const AProject: TPvdProject; APreserveResults: Boolean);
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
  SetLength(FDatasetOrigIdx, Length(FBaseDatasets));
  for I := 0 to High(FDatasetOrigIdx) do
    FDatasetOrigIdx[I] := I;
  SetLength(FBoundOrigIdx, Length(FBaseBounds));
  for I := 0 to High(FBoundOrigIdx) do
    FBoundOrigIdx[I] := I;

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

  FCurrentProject := ClonePvdProject(Cloned);
  PopulateSetpointScope(FCurrentProject);
  PopulateDefaultSetpointControls(FCurrentProject);

  if APreserveResults then
    Exit;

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
    if ((R - 1) <= High(FDatasetOrigIdx)) and
       (FDatasetOrigIdx[R - 1] >= 0) and
       (FDatasetOrigIdx[R - 1] <= High(FBaseDatasets)) then
      Ds := FBaseDatasets[FDatasetOrigIdx[R - 1]]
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
  FBaseDatasets := Copy(OutDatasets);
  SetLength(FDatasetOrigIdx, Length(FBaseDatasets));
  for R := 0 to High(FDatasetOrigIdx) do
    FDatasetOrigIdx[R] := R;

  Count := 0;
  for R := 1 to grdFitBounds.RowCount - 1 do
  begin
    ParamStr := Trim(grdFitBounds.Cells[1, R]);
    if ParamStr = '' then
      Continue;
    if not TryStrToFitParamId(ParamStr, ParsedParam) then
      raise EArgumentException.CreateFmt('Unknown fit parameter "%s" at row %d', [ParamStr, R]);
    if ((R - 1) <= High(FBoundOrigIdx)) and
       (FBoundOrigIdx[R - 1] >= 0) and
       (FBoundOrigIdx[R - 1] <= High(FBaseBounds)) then
      Bnd := FBaseBounds[FBoundOrigIdx[R - 1]]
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
  FBaseBounds := Copy(OutBounds);
  SetLength(FBoundOrigIdx, Length(FBaseBounds));
  for R := 0 to High(FBoundOrigIdx) do
    FBoundOrigIdx[R] := R;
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
  Rows: TArray<TPair<string, string>>;
  Count, I, S: Integer;

  procedure AddRow(const AKey, AVal: string);
  begin
    if Count >= Length(Rows) then
      SetLength(Rows, Length(Rows) + 16);
    Rows[Count] := TPair<string, string>.Create(AKey, AVal);
    Inc(Count);
  end;

begin
  InvFS := TFormatSettings.Invariant;
  FLastSetpointsProject := ClonePvdProject(ARes.OptimizedProject);
  FHasSetpointsProject := True;
  btnApplySetpoints.Enabled := True;

  lblSetpointsStatus.Caption := Format('Best cost=%.5g in %d iterations (%.1f ms)',
    [ARes.BestCost, ARes.IterationsRun, ARes.ElapsedMs], InvFS);

  Count := 0;
  if cmbSetpointScope.ItemIndex >= 0 then
    AddRow('Scope', cmbSetpointScope.Text);
  AddRow('Best Cost', Format('%.6g', [ARes.BestCost], InvFS));
  AddRow('Deposition Rate ('#$00C5'/s)', Format('%.3f '#$00C5'/s', [ARes.AchievedRateAngstromPerS], InvFS));
  AddRow('Non-Uniformity (%)', Format('%.2f %%', [ARes.AchievedNonUniformityPct], InvFS));
  AddRow('Dep Energy (eV)', Format('%.2f eV', [ARes.AchievedDepEnergyEv], InvFS));
  AddRow('Ion/Neutral Ratio', Format('%.4g', [ARes.AchievedIonToNeutralRatio], InvFS));
  AddRow('Device', ARes.DeviceUsed);
  AddRow('Ar Pressure (mTorr)', Format('%.3f mTorr', [ARes.OptimizedProject.Gas.PressureArMTorr], InvFS));
  for S := 0 to High(ARes.OptimizedProject.Sources) do
    AddRow(Format('Src %d (%s, %s)', [S, ARes.OptimizedProject.Sources[S].Name,
      ARes.OptimizedProject.Sources[S].MaterialSymbol]),
      Format('Z=%.1f mm, P=%.1f W, I=%.3f A',
        [ARes.OptimizedProject.Sources[S].Pose.LiftZMm,
         ARes.OptimizedProject.Sources[S].DischargePowerW,
         ARes.OptimizedProject.Sources[S].IonCurrentA], InvFS));
  if ARes.OptimizedProject.Substrate.BiasMode in [bmDC, bmPulsedDC, bmRF] then
    AddRow('Bias Voltage (V)', Format('%.1f V', [ARes.OptimizedProject.Substrate.BiasV], InvFS));
  if ARes.OptimizedProject.Gas.FlowO2Sccm > 0.0 then
    AddRow('O2 Flow (sccm)', Format('%.2f sccm', [ARes.OptimizedProject.Gas.FlowO2Sccm], InvFS));
  if ARes.OptimizedProject.Gas.FlowN2Sccm > 0.0 then
    AddRow('N2 Flow (sccm)', Format('%.2f sccm', [ARes.OptimizedProject.Gas.FlowN2Sccm], InvFS));

  grdSetpointsResult.RowCount := Max(2, Count + 1);
  grdSetpointsResult.Cells[0, 0] := 'Metric';
  grdSetpointsResult.Cells[1, 0] := 'Achieved';
  for I := 0 to Count - 1 do
  begin
    grdSetpointsResult.Cells[0, I + 1] := Rows[I].Key;
    grdSetpointsResult.Cells[1, I + 1] := Rows[I].Value;
  end;
end;

function TframeFitView.BuildBladeRampInput: TBladeRampOptimizeInput;
var
  StartA, EndA, Frac: Double;
  NumPts, I: Integer;
begin
  Result := Default(TBladeRampOptimizeInput);
  Result.BladeStartXMm := ParseDoubleEdit(edtBladeStartX.Text, -8.0);
  Result.BladeEndXMm := ParseDoubleEdit(edtBladeEndX.Text, 8.0);
  Result.NumSegments := EnsureRange(StrToIntDef(Trim(edtBladeSegments.Text), 16), 2, 2000);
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
  SrcCell: string;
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
    SrcCell := Trim(grdSetpointControls.Cells[2, R]);
    if SameText(SrcCell, 'All') or (SrcCell = '-1') then
      Item.SourceIndex := -1
    else
      Item.SourceIndex := Max(0, StrToIntDef(SrcCell, 0));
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

  if (Length(FCurrentProject.Sources) > 1) and
     (cmbSetpointScope.ItemIndex > 0) and
     (cmbSetpointScope.ItemIndex <= Length(FCurrentProject.Sources)) then
  begin
    Result.HasTargetSource := True;
    Result.TargetSourceIndex := cmbSetpointScope.ItemIndex - 1;
  end
  else
  begin
    Result.HasTargetSource := False;
    Result.TargetSourceIndex := -1;
  end;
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
