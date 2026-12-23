unit frame_MaskDesign;

interface

uses
  Winapi.Windows, System.SysUtils, System.Classes, System.Math,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.ExtCtrls, Vcl.Grids, Vcl.Dialogs,
  RzCommon, RzPanel, RzLabel, RzEdit, RzCmboBx, RzRadChk, RzButton,
  PVDCalc.Types,
  PVDCalc.Mask,
  PVDCalc.MaskCAD,
  PVDCalc.MaskOpt,
  PVDCalc.ProjectIO,
  PVDCalc.GuiWorker,
  PVDCalc.PlotRenderer;

type
  TframeMaskDesign = class(TFrame)
    pnlMaskTop: TRzPanel;
    lblMount: TRzLabel;
    cmbMount: TRzComboBox;
    lblMultiSource: TRzLabel;
    cmbMultiSource: TRzComboBox;
    lblSource: TRzLabel;
    cmbSource: TRzComboBox;
    lblShape: TRzLabel;
    cmbShape: TRzComboBox;
    lblPolarity: TRzLabel;
    cmbPolarity: TRzComboBox;
    lblTargetKind: TRzLabel;
    cmbTargetKind: TRzComboBox;
    lblAxis: TRzLabel;
    cmbAxis: TRzComboBox;
    lblSlope: TRzLabel;
    edtSlope: TRzEdit;
    lblRoiMargin: TRzLabel;
    edtRoiMargin: TRzEdit;
    chkCircularRoi: TRzCheckBox;
    lblRoiRadius: TRzLabel;
    edtRoiRadius: TRzEdit;
    lblMinFeature: TRzLabel;
    edtMinFeature: TRzEdit;
    lblMinTrans: TRzLabel;
    edtMinTrans: TRzEdit;
    lblParticles: TRzLabel;
    edtParticles: TRzEdit;
    chkVerifyMc: TRzCheckBox;
    lblActiveMask: TRzLabel;
    cmbActiveMask: TRzComboBox;
    btnDesignMask: TRzButton;
    btnApplyMask: TRzButton;
    btnImportMask: TRzButton;
    btnExportDxf: TRzButton;
    btnExportSvg: TRzButton;
    btnExportCsv: TRzButton;
    lblMaskStatus: TRzLabel;
    pnlMaskBody: TRzPanel;
    pnlMaskPlots: TRzPanel;
    pnlMask2D: TRzPanel;
    pbMask2D: TPaintBox;
    splMaskPlots: TSplitter;
    pnlMaskProfile: TRzPanel;
    pbMaskProfile: TPaintBox;
    splMaskMetrics: TSplitter;
    pnlMaskMetrics: TRzPanel;
    grdMaskMetrics: TStringGrid;
    dlgOpenMask: TOpenDialog;
    dlgSaveMask: TSaveDialog;
    procedure btnDesignMaskClick(Sender: TObject);
    procedure btnApplyMaskClick(Sender: TObject);
    procedure btnImportMaskClick(Sender: TObject);
    procedure btnExportDxfClick(Sender: TObject);
    procedure btnExportSvgClick(Sender: TObject);
    procedure btnExportCsvClick(Sender: TObject);
    procedure cmbActiveMaskChange(Sender: TObject);
    procedure pbMask2DPaint(Sender: TObject);
    procedure pbMaskProfilePaint(Sender: TObject);
    procedure pnlMask2DResize(Sender: TObject);
    procedure pnlMaskProfileResize(Sender: TObject);
  private
    FCurrentProject: TPvdProject;
    FLastResult: TMaskDesignResult;
    FHasResult: Boolean;
    FActiveMasks: TArray<TMaskSpec>;
    FMask2DBitmap: TBitmap;
    FProfileBitmap: TBitmap;
    FOnRequestDesignMask: TNotifyEvent;
    FOnApplyProjectUpdate: TProc<TPvdProject>;
    procedure InitControls;
    procedure InitGridHeaders;
    procedure PopulateSourceCombo(const AProject: TPvdProject);
    procedure PopulateActiveMaskCombo;
    procedure RebuildBitmaps;
    procedure UpdateMetricsGrid;
    function GetSelectedMask(out AMask: TMaskSpec): Boolean;
    procedure ExportSelectedMask(const AExt: string);
  protected
    procedure CreateParams(var Params: TCreateParams); override;
    procedure SetParent(AParent: TWinControl); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure LoadFromProject(const AProject: TPvdProject; APreserveResult: Boolean = False);
    procedure SaveToProject(var AProject: TPvdProject);
    function BuildMaskDesignSettings: TMaskDesignSettings;
    procedure BindDesignResult(const ARes: TMaskDesignResult);
    procedure SetBusy(ABusy: Boolean);
    property OnRequestDesignMask: TNotifyEvent read FOnRequestDesignMask write FOnRequestDesignMask;
    property OnApplyProjectUpdate: TProc<TPvdProject> read FOnApplyProjectUpdate write FOnApplyProjectUpdate;
    property Mask2DBitmap: TBitmap read FMask2DBitmap;
    property ProfileBitmap: TBitmap read FProfileBitmap;
  end;

implementation

{$R *.dfm}

function FmtF(AVal: Double): string;
begin
  Result := Format('%.4g', [AVal], TFormatSettings.Invariant);
end;

function ParseF(const AText: string; ADefault: Double): Double;
begin
  if not TryStrToFloat(Trim(AText), Result, TFormatSettings.Invariant) then
    Result := ADefault;
end;

constructor TframeMaskDesign.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  InitControls;
  InitGridHeaders;
end;

destructor TframeMaskDesign.Destroy;
begin
  FreeAndNil(FMask2DBitmap);
  FreeAndNil(FProfileBitmap);
  inherited Destroy;
end;

procedure TframeMaskDesign.CreateParams(var Params: TCreateParams);
begin
  inherited CreateParams(Params);
end;

procedure TframeMaskDesign.SetParent(AParent: TWinControl);
begin
  inherited SetParent(AParent);
end;

procedure TframeMaskDesign.InitControls;
begin
  cmbMount.Items.CommaText := 'Shutter,"Source Chimney","Standalone Z"';
  cmbMount.ItemIndex := 0;
  cmbMultiSource.Items.CommaText := '"Single Source","Per Chimney","Shared Shutter"';
  cmbMultiSource.ItemIndex := 0;
  cmbShape.Items.CommaText := 'Auto,"Slit Profile","Polar Butterfly","Radial Contour","Grid 2D"';
  cmbShape.ItemIndex := 0;
  cmbPolarity.Items.CommaText := '"Aperture Cutout","Shadow Blocker"';
  cmbPolarity.ItemIndex := 0;
  cmbTargetKind.Items.CommaText := 'Uniform,"Linear 1D","Polynomial 1D","Table 1D","Map 2D"';
  cmbTargetKind.ItemIndex := 0;
  cmbAxis.Items.CommaText := 'X,Y,Radial';
  cmbAxis.ItemIndex := 0;
end;

procedure TframeMaskDesign.InitGridHeaders;
begin
  grdMaskMetrics.ColCount := 8;
  grdMaskMetrics.RowCount := 2;
  grdMaskMetrics.Cells[0, 0] := 'Source';
  grdMaskMetrics.Cells[1, 0] := 'Unm PV%';
  grdMaskMetrics.Cells[2, 0] := 'Replay PV%';
  grdMaskMetrics.Cells[3, 0] := 'Replay RMS%';
  grdMaskMetrics.Cells[4, 0] := 'Verif PV%';
  grdMaskMetrics.Cells[5, 0] := 'Verif RMS%';
  grdMaskMetrics.Cells[6, 0] := 'Trans %';
  grdMaskMetrics.Cells[7, 0] := 'Mean A';
  grdMaskMetrics.ColWidths[0] := 140;
  grdMaskMetrics.ColWidths[1] := 86;
  grdMaskMetrics.ColWidths[2] := 92;
  grdMaskMetrics.ColWidths[3] := 96;
  grdMaskMetrics.ColWidths[4] := 86;
  grdMaskMetrics.ColWidths[5] := 92;
  grdMaskMetrics.ColWidths[6] := 74;
  grdMaskMetrics.ColWidths[7] := 90;
end;

procedure TframeMaskDesign.PopulateSourceCombo(const AProject: TPvdProject);
var
  I, OldIdx: Integer;
begin
  OldIdx := cmbSource.ItemIndex;
  cmbSource.Items.BeginUpdate;
  try
    cmbSource.Items.Clear;
    for I := 0 to High(AProject.Sources) do
      cmbSource.Items.Add(Format('%d: %s (%s)',
        [I, AProject.Sources[I].Name, AProject.Sources[I].MaterialSymbol]));
  finally
    cmbSource.Items.EndUpdate;
  end;
  if cmbSource.Items.Count > 0 then
    cmbSource.ItemIndex := EnsureRange(OldIdx, 0, cmbSource.Items.Count - 1)
  else
    cmbSource.ItemIndex := -1;
end;

procedure TframeMaskDesign.PopulateActiveMaskCombo;
var
  I, OldIdx: Integer;
begin
  OldIdx := cmbActiveMask.ItemIndex;
  cmbActiveMask.Items.BeginUpdate;
  try
    cmbActiveMask.Items.Clear;
    for I := 0 to High(FActiveMasks) do
      cmbActiveMask.Items.Add(Format('%d: %s (%s)',
        [I, FActiveMasks[I].Name, MaskMountToStr(FActiveMasks[I].Mount)]));
  finally
    cmbActiveMask.Items.EndUpdate;
  end;
  if cmbActiveMask.Items.Count > 0 then
    cmbActiveMask.ItemIndex := EnsureRange(OldIdx, 0, cmbActiveMask.Items.Count - 1)
  else
    cmbActiveMask.ItemIndex := -1;
end;

procedure TframeMaskDesign.LoadFromProject(const AProject: TPvdProject; APreserveResult: Boolean);
var
  S: TMaskDesignSettings;
begin
  FCurrentProject := ClonePvdProject(AProject);
  PopulateSourceCombo(FCurrentProject);

  S := CloneMaskDesignSettings(FCurrentProject.MaskDesign);
  cmbMount.ItemIndex := Ord(S.Mount);
  cmbMultiSource.ItemIndex := Ord(S.MultiSourceMode);
  if (Length(S.SelectedSources) > 0) and (S.SelectedSources[0] >= 0) and
     (S.SelectedSources[0] < cmbSource.Items.Count) then
    cmbSource.ItemIndex := S.SelectedSources[0];
  if S.AutoSelectShape then
    cmbShape.ItemIndex := 0
  else
    cmbShape.ItemIndex := EnsureRange(Ord(S.ShapeKind) + 1, 1, cmbShape.Items.Count - 1);
  cmbPolarity.ItemIndex := Ord(S.Polarity);
  cmbTargetKind.ItemIndex := Ord(S.Target.TargetKind);
  cmbAxis.ItemIndex := Ord(S.Target.Axis1D);
  edtSlope.Text := FmtF(S.Target.LinearSlopePerMm);
  edtRoiMargin.Text := FmtF(S.Target.RoiEdgeMarginMm);
  chkCircularRoi.Checked := S.Target.UseCircularRoi;
  edtRoiRadius.Text := FmtF(S.Target.RoiRadiusMm);
  edtMinFeature.Text := FmtF(S.MinFeatureWidthMm);
  edtMinTrans.Text := FmtF(S.MinTransmission);
  edtParticles.Text := IntToStr(Max(Int64(1000), S.Particles));
  chkVerifyMc.Checked := S.VerifyFullMc;

  if not APreserveResult then
  begin
    FHasResult := False;
    FActiveMasks := CloneMaskSpecs(FCurrentProject.Masks);
    PopulateActiveMaskCombo;
    UpdateMetricsGrid;
  end;
  RebuildBitmaps;
end;

function TframeMaskDesign.BuildMaskDesignSettings: TMaskDesignSettings;
var
  PVal: Int64;
begin
  Result := CloneMaskDesignSettings(FCurrentProject.MaskDesign);
  if (cmbMount.ItemIndex >= 0) and (cmbMount.ItemIndex <= Ord(High(TMaskMountKind))) then
    Result.Mount := TMaskMountKind(cmbMount.ItemIndex);
  if (cmbMultiSource.ItemIndex >= 0) and (cmbMultiSource.ItemIndex <= Ord(High(TMaskMultiSourceMode))) then
    Result.MultiSourceMode := TMaskMultiSourceMode(cmbMultiSource.ItemIndex);
  if cmbSource.ItemIndex >= 0 then
    Result.SelectedSources := [cmbSource.ItemIndex]
  else
    Result.SelectedSources := nil;
  if cmbShape.ItemIndex <= 0 then
    Result.AutoSelectShape := True
  else
  begin
    Result.AutoSelectShape := False;
    Result.ShapeKind := TMaskShapeKind(EnsureRange(cmbShape.ItemIndex - 1, 0, Ord(High(TMaskShapeKind))));
  end;
  if (cmbPolarity.ItemIndex >= 0) and (cmbPolarity.ItemIndex <= Ord(High(TMaskPolarity))) then
    Result.Polarity := TMaskPolarity(cmbPolarity.ItemIndex);
  if (cmbTargetKind.ItemIndex >= 0) and (cmbTargetKind.ItemIndex <= Ord(High(TMaskTargetKind))) then
    Result.Target.TargetKind := TMaskTargetKind(cmbTargetKind.ItemIndex);
  if (cmbAxis.ItemIndex >= 0) and (cmbAxis.ItemIndex <= Ord(High(TMaskAxis1D))) then
    Result.Target.Axis1D := TMaskAxis1D(cmbAxis.ItemIndex);
  Result.Target.LinearSlopePerMm := ParseF(edtSlope.Text, Result.Target.LinearSlopePerMm);
  Result.Target.RoiEdgeMarginMm := System.Math.Max(Double(0.0), ParseF(edtRoiMargin.Text, Result.Target.RoiEdgeMarginMm));
  Result.Target.UseCircularRoi := chkCircularRoi.Checked;
  Result.Target.RoiRadiusMm := System.Math.Max(Double(0.5), ParseF(edtRoiRadius.Text, Result.Target.RoiRadiusMm));
  Result.MinFeatureWidthMm := System.Math.Max(Double(0.1), ParseF(edtMinFeature.Text, Result.MinFeatureWidthMm));
  Result.MinTransmission := System.Math.EnsureRange(ParseF(edtMinTrans.Text, Result.MinTransmission), Double(0.01), Double(1.0));
  if TryStrToInt64(Trim(edtParticles.Text), PVal) then
    Result.Particles := Max(Int64(1000), PVal);
  Result.VerifyFullMc := chkVerifyMc.Checked;
  Result.UseGPU := True;
end;

procedure TframeMaskDesign.SaveToProject(var AProject: TPvdProject);
begin
  AProject.MaskDesign := BuildMaskDesignSettings;
  if Length(FActiveMasks) > 0 then
    AProject.Masks := CloneMaskSpecs(FActiveMasks);
end;

procedure TframeMaskDesign.BindDesignResult(const ARes: TMaskDesignResult);
begin
  FLastResult := ARes;
  FHasResult := True;
  FActiveMasks := CloneMaskSpecs(ARes.DesignedMasks);
  PopulateActiveMaskCombo;
  UpdateMetricsGrid;
  RebuildBitmaps;
  if Length(ARes.Warnings) > 0 then
    lblMaskStatus.Caption := Format('Done (%d mask(s), %s) - %s',
      [Length(ARes.DesignedMasks), ARes.DeviceUsed, ARes.Warnings[0]])
  else
    lblMaskStatus.Caption := Format('Done: %d mask(s), %s, %.0f ms',
      [Length(ARes.DesignedMasks), ARes.DeviceUsed, ARes.ElapsedMs], TFormatSettings.Invariant);
end;

procedure TframeMaskDesign.SetBusy(ABusy: Boolean);
begin
  btnDesignMask.Enabled := not ABusy;
  btnApplyMask.Enabled := (not ABusy) and (Length(FActiveMasks) > 0);
  btnImportMask.Enabled := not ABusy;
  btnExportDxf.Enabled := (not ABusy) and (Length(FActiveMasks) > 0);
  btnExportSvg.Enabled := (not ABusy) and (Length(FActiveMasks) > 0);
  btnExportCsv.Enabled := (not ABusy) and (Length(FActiveMasks) > 0);
end;

function TframeMaskDesign.GetSelectedMask(out AMask: TMaskSpec): Boolean;
var
  Idx: Integer;
begin
  Result := False;
  Idx := cmbActiveMask.ItemIndex;
  if (Idx < 0) or (Idx > High(FActiveMasks)) then
  begin
    if Length(FActiveMasks) > 0 then
      Idx := 0
    else
      Exit;
  end;
  AMask := FActiveMasks[Idx];
  Result := True;
end;

procedure TframeMaskDesign.UpdateMetricsGrid;
var
  I: Integer;
  O: TMaskSourceOutcome;
begin
  if (not FHasResult) or (Length(FLastResult.SourceOutcomes) = 0) then
  begin
    grdMaskMetrics.RowCount := 2;
    for I := 0 to grdMaskMetrics.ColCount - 1 do
      grdMaskMetrics.Cells[I, 1] := '';
    Exit;
  end;
  grdMaskMetrics.RowCount := Length(FLastResult.SourceOutcomes) + 1;
  for I := 0 to High(FLastResult.SourceOutcomes) do
  begin
    O := FLastResult.SourceOutcomes[I];
    grdMaskMetrics.Cells[0, I + 1] := O.SourceName;
    grdMaskMetrics.Cells[1, I + 1] := Format('%.2f', [O.UnmaskedMetrics.PvPct], TFormatSettings.Invariant);
    grdMaskMetrics.Cells[2, I + 1] := Format('%.2f', [O.ReplayMetrics.PvPct], TFormatSettings.Invariant);
    grdMaskMetrics.Cells[3, I + 1] := Format('%.2f', [O.ReplayMetrics.RmsPct], TFormatSettings.Invariant);
    if Length(O.VerifiedMapA) > 0 then
    begin
      grdMaskMetrics.Cells[4, I + 1] := Format('%.2f', [O.VerifiedMetrics.PvPct], TFormatSettings.Invariant);
      grdMaskMetrics.Cells[5, I + 1] := Format('%.2f', [O.VerifiedMetrics.RmsPct], TFormatSettings.Invariant);
    end
    else
    begin
      grdMaskMetrics.Cells[4, I + 1] := '-';
      grdMaskMetrics.Cells[5, I + 1] := '-';
    end;
    grdMaskMetrics.Cells[6, I + 1] := Format('%.1f', [O.ReplayMetrics.TransmissionPct], TFormatSettings.Invariant);
    grdMaskMetrics.Cells[7, I + 1] := Format('%.2f', [O.ReplayMetrics.MeanThicknessA], TFormatSettings.Invariant);
  end;
end;

procedure TframeMaskDesign.RebuildBitmaps;
var
  Mask: TMaskSpec;
  W2D, H2D, WP, HP, OutIdx: Integer;
begin
  W2D := Max(320, pbMask2D.Width);
  H2D := Max(240, pbMask2D.Height);
  WP := Max(320, pbMaskProfile.Width);
  HP := Max(240, pbMaskProfile.Height);

  FreeAndNil(FMask2DBitmap);
  if GetSelectedMask(Mask) then
    FMask2DBitmap := RenderMask2DBitmap(Mask, FCurrentProject.Substrate.WidthXMm,
      FCurrentProject.Substrate.WidthYMm, W2D, H2D);

  FreeAndNil(FProfileBitmap);
  if FHasResult and (Length(FLastResult.SourceOutcomes) > 0) then
  begin
    OutIdx := EnsureRange(cmbActiveMask.ItemIndex, 0, High(FLastResult.SourceOutcomes));
    FProfileBitmap := RenderMaskProfileComparisonBitmap(
      FLastResult.SourceOutcomes[OutIdx],
      FLastResult.GridNx, FLastResult.GridNy,
      FLastResult.WidthXMm, FLastResult.WidthYMm,
      FCurrentProject.Substrate.Motion = smRotate,
      WP, HP);
  end;

  pbMask2D.Invalidate;
  pbMaskProfile.Invalidate;
end;

procedure TframeMaskDesign.btnDesignMaskClick(Sender: TObject);
begin
  if Assigned(FOnRequestDesignMask) then
    FOnRequestDesignMask(Self);
end;

procedure TframeMaskDesign.btnApplyMaskClick(Sender: TObject);
var
  Updated: TPvdProject;
begin
  if Length(FActiveMasks) = 0 then
    Exit;
  Updated := ClonePvdProject(FCurrentProject);
  Updated.Masks := CloneMaskSpecs(FActiveMasks);
  Updated.MaskDesign := BuildMaskDesignSettings;
  FCurrentProject := ClonePvdProject(Updated);
  lblMaskStatus.Caption := Format('Applied %d mask(s) to project.', [Length(Updated.Masks)]);
  if Assigned(FOnApplyProjectUpdate) then
    FOnApplyProjectUpdate(Updated);
end;

procedure TframeMaskDesign.btnImportMaskClick(Sender: TObject);
var
  Mask: TMaskSpec;
  Err: string;
begin
  if not dlgOpenMask.Execute then
    Exit;
  Mask := CreateDefaultMaskSpec(mmShutter);
  if not ImportMaskFromFile(dlgOpenMask.FileName, Mask, Err) then
  begin
    lblMaskStatus.Caption := 'Import failed: ' + Err;
    Exit;
  end;
  SetLength(FActiveMasks, Length(FActiveMasks) + 1);
  FActiveMasks[High(FActiveMasks)] := Mask;
  PopulateActiveMaskCombo;
  cmbActiveMask.ItemIndex := High(FActiveMasks);
  RebuildBitmaps;
  lblMaskStatus.Caption := 'Imported ' + ExtractFileName(dlgOpenMask.FileName);
end;

procedure TframeMaskDesign.ExportSelectedMask(const AExt: string);
var
  Mask: TMaskSpec;
  Sum: TMaskExportSummary;
begin
  if not GetSelectedMask(Mask) then
    Exit;
  dlgSaveMask.DefaultExt := AExt;
  dlgSaveMask.FileName := Mask.Id + '.' + AExt;
  dlgSaveMask.Filter := Format('%s Files (*.%s)|*.%s|All Files (*.*)|*.*',
    [UpperCase(AExt), AExt, AExt]);
  if not dlgSaveMask.Execute then
    Exit;
  if SameText(AExt, 'dxf') then
    ExportMaskToDxf(Mask, dlgSaveMask.FileName)
  else if SameText(AExt, 'svg') then
  begin
    Sum := Default(TMaskExportSummary);
    Sum.MaskName := Mask.Name;
    Sum.MountLabel := MaskMountToStr(Mask.Mount);
    ExportMaskToSvg(Mask, dlgSaveMask.FileName, Sum);
  end
  else
    ExportMaskToCsv(Mask, dlgSaveMask.FileName);
  lblMaskStatus.Caption := 'Exported ' + ExtractFileName(dlgSaveMask.FileName);
end;

procedure TframeMaskDesign.btnExportDxfClick(Sender: TObject);
begin
  ExportSelectedMask('dxf');
end;

procedure TframeMaskDesign.btnExportSvgClick(Sender: TObject);
begin
  ExportSelectedMask('svg');
end;

procedure TframeMaskDesign.btnExportCsvClick(Sender: TObject);
begin
  ExportSelectedMask('csv');
end;

procedure TframeMaskDesign.cmbActiveMaskChange(Sender: TObject);
begin
  RebuildBitmaps;
end;

procedure TframeMaskDesign.pbMask2DPaint(Sender: TObject);
begin
  if FMask2DBitmap <> nil then
    pbMask2D.Canvas.Draw(0, 0, FMask2DBitmap);
end;

procedure TframeMaskDesign.pbMaskProfilePaint(Sender: TObject);
begin
  if FProfileBitmap <> nil then
    pbMaskProfile.Canvas.Draw(0, 0, FProfileBitmap);
end;

procedure TframeMaskDesign.pnlMask2DResize(Sender: TObject);
begin
  if HandleAllocated then
    RebuildBitmaps;
end;

procedure TframeMaskDesign.pnlMaskProfileResize(Sender: TObject);
begin
  if HandleAllocated then
    RebuildBitmaps;
end;

end.
