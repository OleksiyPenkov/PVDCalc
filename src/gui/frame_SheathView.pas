unit frame_SheathView;

interface

uses
  Winapi.Windows, System.SysUtils, System.Classes,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.ExtCtrls, Vcl.Grids, Vcl.StdCtrls,
  RzCommon, RzPanel, RzTabs, RzLabel, RzCmboBx, RzEdit, RzButton,
  PVDCalc.Types,
  PVDCalc.BergReactive,
  PVDCalc.TransportMC,
  PVDCalc.SheathBipolar,
  PVDCalc.GuiWorker,
  PVDCalc.PlotRenderer;

type
  TframeSheathView = class(TFrame)
    pnlWarningBanner: TRzPanel;
    lblWarningBanner: TRzLabel;
    pgSheath: TRzPageControl;
    tsSheathIed: TRzTabSheet;
    pnlSheathPlot: TRzPanel;
    pbSheathIed: TPaintBox;
    splSheath: TSplitter;
    pnlSheathMetrics: TRzPanel;
    lblSheathTitle: TRzLabel;
    grdSheathMetrics: TStringGrid;
    tsProbeEad: TRzTabSheet;
    pnlProbeControls: TRzPanel;
    lblProbe: TRzLabel;
    cmbProbe: TRzComboBox;
    lblProbeSpecies: TRzLabel;
    cmbProbeSpecies: TRzComboBox;
    lblLammpsImpacts: TRzLabel;
    edtLammpsImpacts: TRzEdit;
    lblLammpsDir: TRzLabel;
    edtLammpsDir: TRzEdit;
    btnExportLammps: TRzButton;
    pnlProbePlot: TRzPanel;
    pbProbeEad: TPaintBox;
    tsReactive: TRzTabSheet;
    pnlReactiveControls: TRzPanel;
    lblReactiveGas: TRzLabel;
    cmbReactiveGas: TRzComboBox;
    lblMaxFlow: TRzLabel;
    edtMaxFlowSccm: TRzEdit;
    lblSweepSteps: TRzLabel;
    edtSweepSteps: TRzEdit;
    btnRunSweep: TRzButton;
    pnlReactivePlot: TRzPanel;
    pbReactive: TPaintBox;
    procedure pbSheathIedPaint(Sender: TObject);
    procedure pbProbeEadPaint(Sender: TObject);
    procedure pbReactivePaint(Sender: TObject);
    procedure pnlSheathPlotResize(Sender: TObject);
    procedure pnlProbePlotResize(Sender: TObject);
    procedure pnlReactivePlotResize(Sender: TObject);
    procedure cmbProbeChange(Sender: TObject);
    procedure cmbProbeSpeciesChange(Sender: TObject);
    procedure btnExportLammpsClick(Sender: TObject);
    procedure btnRunSweepClick(Sender: TObject);
  private
    FPipe: TPvdGuiPipelineResult;
    FHasPipe: Boolean;
    FSweep: TPvdGuiReactiveSweepResult;
    FHasSweep: Boolean;
    FProbeIdx: Integer;
    FProbeSpeciesIdx: Integer;
    FSheathIedBitmap: TBitmap;
    FProbeEadBitmap: TBitmap;
    FReactiveCurveBitmap: TBitmap;
    FUpdatingControls: Boolean;
    FOnRequestReactiveSweep: TProc<Boolean, Double, Integer>;
    FOnRequestExportLammps: TProc<Integer, Integer, string>;
    function GetWarningBannerVisible: Boolean;
    function GetWarningBannerText: string;
    procedure UpdateWarningBanner(AFlags: TSheathDiagnosticFlags);
    procedure PopulateSheathMetrics(const ASheath: TSheathResult);
    procedure RefreshProbeSpeciesList;
    procedure RebuildSheathBitmap;
    procedure RebuildProbeBitmap;
    procedure RebuildReactiveBitmap;
  protected
    procedure CreateParams(var Params: TCreateParams); override;
    procedure SetParent(AParent: TWinControl); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure BindPipelineResult(const APipe: TPvdGuiPipelineResult);
    procedure BindReactiveSweep(const ASweep: TPvdGuiReactiveSweepResult);
    procedure ClearResults;
    procedure SetBusy(ABusy: Boolean);
    property OnRequestReactiveSweep: TProc<Boolean, Double, Integer>
      read FOnRequestReactiveSweep write FOnRequestReactiveSweep;
    property OnRequestExportLammps: TProc<Integer, Integer, string>
      read FOnRequestExportLammps write FOnRequestExportLammps;
    property WarningBannerVisible: Boolean read GetWarningBannerVisible;
    property WarningBannerText: string read GetWarningBannerText;
    property SheathIedBitmap: TBitmap read FSheathIedBitmap;
    property ProbeEadBitmap: TBitmap read FProbeEadBitmap;
    property ReactiveCurveBitmap: TBitmap read FReactiveCurveBitmap;
  end;

implementation

uses
  System.Math, System.Generics.Collections;

{$R *.dfm}

procedure TframeSheathView.ClearResults;
begin
  FHasPipe := False;
  FHasSweep := False;
  FPipe := Default(TPvdGuiPipelineResult);
  FSweep := Default(TPvdGuiReactiveSweepResult);
  FProbeIdx := 0;
  FProbeSpeciesIdx := 0;
  UpdateWarningBanner([]);
  grdSheathMetrics.RowCount := 2;
  grdSheathMetrics.Cells[0, 1] := '';
  grdSheathMetrics.Cells[1, 1] := '';
  FreeAndNil(FSheathIedBitmap);
  FreeAndNil(FProbeEadBitmap);
  FreeAndNil(FReactiveCurveBitmap);
  pbSheathIed.Invalidate;
  pbProbeEad.Invalidate;
  pbReactive.Invalidate;
end;

procedure TframeSheathView.SetBusy(ABusy: Boolean);
begin
  btnRunSweep.Enabled := not ABusy;
  btnExportLammps.Enabled := not ABusy;
end;

procedure TframeSheathView.CreateParams(var Params: TCreateParams);
begin
  inherited CreateParams(Params);
  if (Parent = nil) and (ParentWindow = 0) then
  begin
    Params.Style := (Params.Style and (not WS_CHILD) and (not WS_VISIBLE)) or WS_POPUP;
    Params.WndParent := HWND_MESSAGE;
  end;
end;

procedure TframeSheathView.SetParent(AParent: TWinControl);
begin
  if (Parent = nil) and (AParent <> nil) and HandleAllocated then
    DestroyHandle;
  inherited SetParent(AParent);
end;

constructor TframeSheathView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FHasPipe := False;
  FHasSweep := False;
  FProbeIdx := 0;
  FProbeSpeciesIdx := 0;
  grdSheathMetrics.Cells[0, 0] := 'Diagnostic';
  grdSheathMetrics.Cells[1, 0] := 'Value';
end;

destructor TframeSheathView.Destroy;
begin
  FSheathIedBitmap.Free;
  FProbeEadBitmap.Free;
  FReactiveCurveBitmap.Free;
  inherited Destroy;
end;

function TframeSheathView.GetWarningBannerVisible: Boolean;
begin
  Result := pnlWarningBanner.Visible;
end;

function TframeSheathView.GetWarningBannerText: string;
begin
  Result := lblWarningBanner.Caption;
end;

procedure TframeSheathView.UpdateWarningBanner(AFlags: TSheathDiagnosticFlags);
var
  Parts: TArray<string>;
  Count: Integer;

  procedure AddPart(const AMsg: string);
  begin
    SetLength(Parts, Count + 1);
    Parts[Count] := AMsg;
    Inc(Count);
  end;

begin
  Count := 0;
  if sfInsulatingDcClamped in AFlags then
    AddPart('insulating_dc_clamped: DC bias on an insulating substrate is blocked; surface potential is clamped to floating potential (Vf).');
  if sfElectronSheathActive in AFlags then
    AddPart('electron_sheath_active: Positive bias exceeds plasma potential (A_holder/A_wall < mu_c); electron sheath active with elevated electron heating (W/cm'#$00B2').');
  if sfGlobalAnodeLock in AFlags then
    AddPart('global_anode_lock: Positive bias on large conductive holder (A_holder/A_wall >= mu_c) drives global plasma potential shift (anode lock).');

  if Count > 0 then
  begin
    lblWarningBanner.Caption := string.Join(' | ', Parts);
    pnlWarningBanner.Visible := True;
  end
  else
  begin
    lblWarningBanner.Caption := '';
    pnlWarningBanner.Visible := False;
  end;
end;

procedure TframeSheathView.PopulateSheathMetrics(const ASheath: TSheathResult);
var
  InvFS: TFormatSettings;
  Rows: TArray<TPair<string, string>>;
  Count, I: Integer;
  FlagNames: TArray<string>;
  FlagCount: Integer;

  procedure AddRow(const AKey, AVal: string);
  begin
    if Count >= Length(Rows) then
      SetLength(Rows, Length(Rows) + 20);
    Rows[Count] := TPair<string, string>.Create(AKey, AVal);
    Inc(Count);
  end;

  procedure AddFlagName(const AName: string);
  begin
    SetLength(FlagNames, FlagCount + 1);
    FlagNames[FlagCount] := AName;
    Inc(FlagCount);
  end;

begin
  InvFS := TFormatSettings.Invariant;
  Count := 0;
  FlagCount := 0;

  if sfInsulatingDcClamped in ASheath.Flags then
    AddFlagName('insulating_dc_clamped');
  if sfElectronSheathActive in ASheath.Flags then
    AddFlagName('electron_sheath_active');
  if sfGlobalAnodeLock in ASheath.Flags then
    AddFlagName('global_anode_lock');
  if FlagCount = 0 then
    AddFlagName('none');

  AddRow('Plasma Potential Vp (V)', Format('%.3f V', [ASheath.EffectiveVpV], InvFS));
  AddRow('Surface Potential Vs (V)', Format('%.3f V', [ASheath.EffectiveSurfV], InvFS));
  AddRow('Sheath Drop (V)', Format('%.3f V', [ASheath.SheathDropV], InvFS));
  AddRow('Sheath Thickness (mm)', Format('%.4f mm', [ASheath.SheathThicknessMm], InvFS));
  AddRow('Critical Area Ratio mu_c', Format('%.4g', [ASheath.CriticalAreaRatioMuC], InvFS));
  AddRow('Plasma Density ni (m^-3)', Format('%.4e', [ASheath.LocalPlasmaDensityM3], InvFS));
  AddRow('Eff. Ion Mass (amu)', Format('%.2f', [ASheath.EffectiveIonMassAmu], InvFS));
  AddRow('Bohm Ion Flux (mm^-2 s^-1)', Format('%.4e', [ASheath.BohmIonFluxMm2S], InvFS));
  AddRow('Pos. Ion Flux (mm^-2 s^-1)', Format('%.4e', [ASheath.EffectivePosIonFluxMm2S], InvFS));
  AddRow('Electron Flux (mm^-2 s^-1)', Format('%.4e', [ASheath.ElectronFluxMm2S], InvFS));
  AddRow('Electron Heating (W/cm'#$00B2')', Format('%.4g W/cm'#$00B2, [ASheath.ElectronHeatingWCm2], InvFS));
  AddRow('Ion/Neutral Ratio', Format('%.4g', [ASheath.IonToNeutralRatio], InvFS));
  AddRow('CX Neutral Flux (mm^-2 s^-1)', Format('%.4e', [ASheath.CxNeutralFluxMm2S], InvFS));
  AddRow('RF Bimodal Width (eV)', Format('%.3f eV', [ASheath.RfBimodalWidthEv], InvFS));
  AddRow('Neg-Ion Shift (eV)', Format('%.3f eV', [ASheath.NegIonEnergyShiftEv], InvFS));
  AddRow('Flags', string.Join(', ', FlagNames));

  grdSheathMetrics.RowCount := Max(2, Count + 1);
  grdSheathMetrics.Cells[0, 0] := 'Diagnostic';
  grdSheathMetrics.Cells[1, 0] := 'Value';
  for I := 0 to Count - 1 do
  begin
    grdSheathMetrics.Cells[0, I + 1] := Rows[I].Key;
    grdSheathMetrics.Cells[1, I + 1] := Rows[I].Value;
  end;
end;

procedure TframeSheathView.RefreshProbeSpeciesList;
var
  I: Integer;
begin
  FUpdatingControls := True;
  try
    cmbProbeSpecies.Items.BeginUpdate;
    try
      cmbProbeSpecies.Items.Clear;
      if (FProbeIdx >= 0) and (FProbeIdx <= High(FPipe.Transport.Probe3DEad)) then
      begin
        for I := 0 to High(FPipe.Transport.Probe3DEad[FProbeIdx].Species) do
          cmbProbeSpecies.Items.Add(FPipe.Transport.Probe3DEad[FProbeIdx].Species[I].SpeciesName);
      end;
      if cmbProbeSpecies.Items.Count > 0 then
      begin
        FProbeSpeciesIdx := EnsureRange(FProbeSpeciesIdx, 0, cmbProbeSpecies.Items.Count - 1);
        cmbProbeSpecies.ItemIndex := FProbeSpeciesIdx;
      end
      else
        FProbeSpeciesIdx := 0;
    finally
      cmbProbeSpecies.Items.EndUpdate;
    end;
  finally
    FUpdatingControls := False;
  end;
end;

procedure TframeSheathView.BindPipelineResult(const APipe: TPvdGuiPipelineResult);
var
  I: Integer;
  CombinedFlags: TSheathDiagnosticFlags;
begin
  FPipe := APipe;
  FHasPipe := True;

  CombinedFlags := FPipe.PrimarySheath.Flags;
  for I := 0 to High(FPipe.SheathResults) do
    CombinedFlags := CombinedFlags + FPipe.SheathResults[I].Flags;
  UpdateWarningBanner(CombinedFlags);
  PopulateSheathMetrics(FPipe.PrimarySheath);

  FUpdatingControls := True;
  try
    cmbProbe.Items.BeginUpdate;
    try
      cmbProbe.Items.Clear;
      for I := 0 to High(FPipe.Transport.Probe3DEad) do
        cmbProbe.Items.Add(FPipe.Transport.Probe3DEad[I].Name);
      if cmbProbe.Items.Count > 0 then
      begin
        FProbeIdx := EnsureRange(FProbeIdx, 0, cmbProbe.Items.Count - 1);
        cmbProbe.ItemIndex := FProbeIdx;
      end
      else
        FProbeIdx := 0;
    finally
      cmbProbe.Items.EndUpdate;
    end;
  finally
    FUpdatingControls := False;
  end;

  RefreshProbeSpeciesList;
  RebuildSheathBitmap;
  RebuildProbeBitmap;
end;

procedure TframeSheathView.BindReactiveSweep(const ASweep: TPvdGuiReactiveSweepResult);
begin
  FSweep := ASweep;
  FHasSweep := True;
  FUpdatingControls := True;
  try
    if ASweep.GasIsN2 then
      cmbReactiveGas.ItemIndex := 1
    else
      cmbReactiveGas.ItemIndex := 0;
    edtMaxFlowSccm.Text := Format('%.2f', [ASweep.MaxFlowSccm], TFormatSettings.Invariant);
    edtSweepSteps.Text := IntToStr(ASweep.Steps);
  finally
    FUpdatingControls := False;
  end;
  RebuildReactiveBitmap;
end;

procedure TframeSheathView.RebuildSheathBitmap;
var
  W, H: Integer;
  NewBmp: TBitmap;
begin
  W := Max(200, pbSheathIed.Width);
  H := Max(160, pbSheathIed.Height);
  NewBmp := RenderSheathIedBitmap(FPipe.PrimarySheath, W, H);
  FSheathIedBitmap.Free;
  FSheathIedBitmap := NewBmp;
  pbSheathIed.Invalidate;
end;

procedure TframeSheathView.RebuildProbeBitmap;
var
  W, H: Integer;
  Probe: TProbeEad3D;
  NewBmp: TBitmap;
begin
  W := Max(200, pbProbeEad.Width);
  H := Max(160, pbProbeEad.Height);
  if (FProbeIdx >= 0) and (FProbeIdx <= High(FPipe.Transport.Probe3DEad)) then
    Probe := FPipe.Transport.Probe3DEad[FProbeIdx]
  else
    Probe := Default(TProbeEad3D);
  NewBmp := RenderProbeEadPolarBitmap(Probe, FProbeSpeciesIdx, W, H);
  FProbeEadBitmap.Free;
  FProbeEadBitmap := NewBmp;
  pbProbeEad.Invalidate;
end;

procedure TframeSheathView.RebuildReactiveBitmap;
var
  W, H: Integer;
  NewBmp: TBitmap;
begin
  W := Max(200, pbReactive.Width);
  H := Max(160, pbReactive.Height);
  NewBmp := RenderReactiveCurveBitmap(FSweep.UpSweep, FSweep.DownSweep, FSweep.GasIsN2, W, H);
  FReactiveCurveBitmap.Free;
  FReactiveCurveBitmap := NewBmp;
  pbReactive.Invalidate;
end;

procedure TframeSheathView.pbSheathIedPaint(Sender: TObject);
begin
  if FSheathIedBitmap = nil then
    RebuildSheathBitmap;
  if FSheathIedBitmap <> nil then
    pbSheathIed.Canvas.Draw(0, 0, FSheathIedBitmap);
end;

procedure TframeSheathView.pbProbeEadPaint(Sender: TObject);
begin
  if FProbeEadBitmap = nil then
    RebuildProbeBitmap;
  if FProbeEadBitmap <> nil then
    pbProbeEad.Canvas.Draw(0, 0, FProbeEadBitmap);
end;

procedure TframeSheathView.pbReactivePaint(Sender: TObject);
begin
  if FReactiveCurveBitmap = nil then
    RebuildReactiveBitmap;
  if FReactiveCurveBitmap <> nil then
    pbReactive.Canvas.Draw(0, 0, FReactiveCurveBitmap);
end;

procedure TframeSheathView.pnlSheathPlotResize(Sender: TObject);
begin
  if FHasPipe and (pbSheathIed.Width >= 100) and (pbSheathIed.Height >= 100) then
    RebuildSheathBitmap;
end;

procedure TframeSheathView.pnlProbePlotResize(Sender: TObject);
begin
  if FHasPipe and (pbProbeEad.Width >= 100) and (pbProbeEad.Height >= 100) then
    RebuildProbeBitmap;
end;

procedure TframeSheathView.pnlReactivePlotResize(Sender: TObject);
begin
  if FHasSweep and (pbReactive.Width >= 100) and (pbReactive.Height >= 100) then
    RebuildReactiveBitmap;
end;

procedure TframeSheathView.cmbProbeChange(Sender: TObject);
begin
  if FUpdatingControls or (cmbProbe.ItemIndex < 0) then
    Exit;
  FProbeIdx := cmbProbe.ItemIndex;
  RefreshProbeSpeciesList;
  RebuildProbeBitmap;
end;

procedure TframeSheathView.cmbProbeSpeciesChange(Sender: TObject);
begin
  if FUpdatingControls or (cmbProbeSpecies.ItemIndex < 0) then
    Exit;
  FProbeSpeciesIdx := cmbProbeSpecies.ItemIndex;
  RebuildProbeBitmap;
end;

procedure TframeSheathView.btnExportLammpsClick(Sender: TObject);
var
  NumImpacts: Integer;
begin
  if not Assigned(FOnRequestExportLammps) then
    Exit;
  NumImpacts := Max(1, StrToIntDef(Trim(edtLammpsImpacts.Text), 10000));
  FOnRequestExportLammps(FProbeIdx, NumImpacts, Trim(edtLammpsDir.Text));
end;

procedure TframeSheathView.btnRunSweepClick(Sender: TObject);
var
  GasIsN2: Boolean;
  MaxFlow: Double;
  Steps: Integer;
begin
  if not Assigned(FOnRequestReactiveSweep) then
    Exit;
  GasIsN2 := cmbReactiveGas.ItemIndex = 1;
  if not TryStrToFloat(Trim(edtMaxFlowSccm.Text), MaxFlow, TFormatSettings.Invariant) then
    MaxFlow := 25.0;
  if MaxFlow < 0.0 then
    MaxFlow := 0.0;
  Steps := Max(2, StrToIntDef(Trim(edtSweepSteps.Text), 24));
  FOnRequestReactiveSweep(GasIsN2, MaxFlow, Steps);
end;

end.
