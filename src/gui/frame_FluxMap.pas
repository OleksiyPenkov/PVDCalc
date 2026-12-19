unit frame_FluxMap;

interface

uses
  Winapi.Windows, System.SysUtils, System.Classes, System.IOUtils, System.UITypes,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.ExtCtrls, Vcl.Grids,
  Vcl.StdCtrls,
  RzCommon, RzPanel, RzLabel, RzCmboBx, RzButton,
  PVDCalc.Types,
  PVDCalc.TransportMC,
  PVDCalc.GuiWorker,
  PVDCalc.PlotRenderer;

type
  TframeFluxMap = class(TFrame)
    pnlControls: TRzPanel;
    lblField: TRzLabel;
    cmbField: TRzComboBox;
    lblLayer: TRzLabel;
    cmbLayer: TRzComboBox;
    lblSpecies: TRzLabel;
    cmbSpecies: TRzComboBox;
    btnExportCsv: TRzButton;
    btnExportPng: TRzButton;
    pnlBody: TRzPanel;
    pnlPlots: TRzPanel;
    pnlHeatmap: TRzPanel;
    pbHeatmap: TPaintBox;
    splPlots: TSplitter;
    pnlLinecut: TRzPanel;
    pbLinecut: TPaintBox;
    splStats: TSplitter;
    pnlStats: TRzPanel;
    lblStatsTitle: TRzLabel;
    grdFluxStats: TStringGrid;
    dlgSaveCsv: TSaveDialog;
    dlgSavePng: TSaveDialog;
    procedure cmbFieldChange(Sender: TObject);
    procedure cmbLayerChange(Sender: TObject);
    procedure cmbSpeciesChange(Sender: TObject);
    procedure btnExportCsvClick(Sender: TObject);
    procedure btnExportPngClick(Sender: TObject);
    procedure pbHeatmapPaint(Sender: TObject);
    procedure pbLinecutPaint(Sender: TObject);
    procedure pnlPlotsResize(Sender: TObject);
  private
    FPipe: TPvdGuiPipelineResult;
    FHasPipe: Boolean;
    FField: TFluxMapField;
    FLayerIdx: Integer;
    FSpeciesIdx: Integer;
    FHeatmapBitmap: TBitmap;
    FLinecutBitmap: TBitmap;
    FUpdatingControls: Boolean;
    function ExtractActiveFieldGrid(out AData: TArray<Double>; out AUnit: string): Boolean;
    procedure PopulateStatsGrid;
    procedure RebuildPlots;
  protected
    procedure CreateParams(var Params: TCreateParams); override;
    procedure SetParent(AParent: TWinControl); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure BindPipelineResult(const APipe: TPvdGuiPipelineResult);
    procedure ClearResults;
    procedure SelectField(AField: TFluxMapField; ASpeciesIdx: Integer = 0);
    procedure SelectLayer(ALayerIdx: Integer);
    procedure ExportMapCsv(const APath: string);
    procedure ExportMapPng(const APath: string);
    property HeatmapBitmap: TBitmap read FHeatmapBitmap;
    property LinecutBitmap: TBitmap read FLinecutBitmap;
  end;

implementation

uses
  System.Math, System.Generics.Collections;

{$R *.dfm}

procedure TframeFluxMap.CreateParams(var Params: TCreateParams);
begin
  inherited CreateParams(Params);
  if (Parent = nil) and (ParentWindow = 0) then
  begin
    Params.Style := (Params.Style and (not WS_CHILD) and (not WS_VISIBLE)) or WS_POPUP;
    Params.WndParent := HWND_MESSAGE;
  end;
end;

procedure TframeFluxMap.SetParent(AParent: TWinControl);
begin
  if (Parent = nil) and (AParent <> nil) and HandleAllocated then
    DestroyHandle;
  inherited SetParent(AParent);
end;

constructor TframeFluxMap.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FField := fmfThicknessA;
  FLayerIdx := 0;
  FSpeciesIdx := 0;
  FHasPipe := False;
  grdFluxStats.Cells[0, 0] := 'Metric';
  grdFluxStats.Cells[1, 0] := 'Value';
end;

destructor TframeFluxMap.Destroy;
begin
  FHeatmapBitmap.Free;
  FLinecutBitmap.Free;
  inherited Destroy;
end;

procedure TframeFluxMap.ClearResults;
begin
  FHasPipe := False;
  FPipe := Default(TPvdGuiPipelineResult);
  FSpeciesIdx := 0;
  FLayerIdx := 0;
  grdFluxStats.RowCount := 2;
  grdFluxStats.Cells[0, 1] := '';
  grdFluxStats.Cells[1, 1] := '';
  FreeAndNil(FHeatmapBitmap);
  FreeAndNil(FLinecutBitmap);
  pbHeatmap.Invalidate;
  pbLinecut.Invalidate;
end;

procedure TframeFluxMap.BindPipelineResult(const APipe: TPvdGuiPipelineResult);
var
  I: Integer;
  LayerLabel: string;
begin
  FPipe := APipe;
  FHasPipe := True;

  FUpdatingControls := True;
  try
    cmbLayer.Items.BeginUpdate;
    try
      cmbLayer.Items.Clear;
      cmbLayer.Items.Add('All Layers (Total)');
      for I := 0 to High(FPipe.Transport.SourceThicknessAngstrom) do
      begin
        if I <= High(FPipe.Project.Sources) then
          LayerLabel := Format('Layer %d: %s (%s)',
            [I, FPipe.Project.Sources[I].Name, FPipe.Project.Sources[I].MaterialSymbol])
        else if I <= High(FPipe.Transport.SourceNames) then
          LayerLabel := Format('Layer %d: %s', [I, FPipe.Transport.SourceNames[I]])
        else
          LayerLabel := Format('Layer %d', [I]);
        cmbLayer.Items.Add(LayerLabel);
      end;
      FLayerIdx := EnsureRange(FLayerIdx, 0, cmbLayer.Items.Count - 1);
      cmbLayer.ItemIndex := FLayerIdx;
    finally
      cmbLayer.Items.EndUpdate;
    end;

    cmbSpecies.Items.BeginUpdate;
    try
      cmbSpecies.Items.Clear;
      for I := 0 to High(FPipe.Transport.SpeciesNames) do
        cmbSpecies.Items.Add(FPipe.Transport.SpeciesNames[I]);
      if cmbSpecies.Items.Count > 0 then
      begin
        FSpeciesIdx := EnsureRange(FSpeciesIdx, 0, cmbSpecies.Items.Count - 1);
        cmbSpecies.ItemIndex := FSpeciesIdx;
      end
      else
        FSpeciesIdx := 0;
    finally
      cmbSpecies.Items.EndUpdate;
    end;
    if Ord(FField) < cmbField.Items.Count then
    begin
      cmbField.ItemIndex := -1;
      cmbField.ItemIndex := Ord(FField);
    end;
    cmbLayer.Enabled := (FField = fmfThicknessA) and (Length(FPipe.Transport.SourceThicknessAngstrom) > 1);
    cmbSpecies.Enabled := (FField = fmfSpeciesFlux) and (cmbSpecies.Items.Count > 0);
  finally
    FUpdatingControls := False;
  end;

  PopulateStatsGrid;
  RebuildPlots;
end;

procedure TframeFluxMap.SelectField(AField: TFluxMapField; ASpeciesIdx: Integer);
begin
  FField := AField;
  if cmbSpecies.Items.Count > 0 then
    FSpeciesIdx := EnsureRange(ASpeciesIdx, 0, cmbSpecies.Items.Count - 1)
  else
    FSpeciesIdx := Max(0, ASpeciesIdx);

  FUpdatingControls := True;
  try
    if Ord(FField) < cmbField.Items.Count then
    begin
      cmbField.ItemIndex := -1;
      cmbField.ItemIndex := Ord(FField);
    end;
    if (FSpeciesIdx >= 0) and (FSpeciesIdx < cmbSpecies.Items.Count) then
      cmbSpecies.ItemIndex := FSpeciesIdx;
    cmbLayer.Enabled := (FField = fmfThicknessA) and (Length(FPipe.Transport.SourceThicknessAngstrom) > 1);
    cmbSpecies.Enabled := (FField = fmfSpeciesFlux) and (cmbSpecies.Items.Count > 0);
  finally
    FUpdatingControls := False;
  end;

  if FHasPipe then
    PopulateStatsGrid;
  RebuildPlots;
end;

procedure TframeFluxMap.SelectLayer(ALayerIdx: Integer);
begin
  if cmbLayer.Items.Count > 0 then
    FLayerIdx := EnsureRange(ALayerIdx, 0, cmbLayer.Items.Count - 1)
  else
    FLayerIdx := Max(0, ALayerIdx);

  FUpdatingControls := True;
  try
    if (FLayerIdx >= 0) and (FLayerIdx < cmbLayer.Items.Count) then
      cmbLayer.ItemIndex := FLayerIdx;
    cmbLayer.Enabled := (FField = fmfThicknessA) and (Length(FPipe.Transport.SourceThicknessAngstrom) > 1);
  finally
    FUpdatingControls := False;
  end;

  if FHasPipe then
    PopulateStatsGrid;
  RebuildPlots;
end;

function TframeFluxMap.ExtractActiveFieldGrid(out AData: TArray<Double>;
  out AUnit: string): Boolean;
var
  I, N, Expected: Integer;
begin
  AData := nil;
  AUnit := '';
  Expected := FPipe.Transport.GridNx * FPipe.Transport.GridNy;
  case FField of
    fmfThicknessA:
      begin
        if (FLayerIdx > 0) and ((FLayerIdx - 1) <= High(FPipe.Transport.SourceThicknessAngstrom)) then
          AData := FPipe.Transport.SourceThicknessAngstrom[FLayerIdx - 1]
        else
          AData := FPipe.Transport.ThicknessAngstrom;
        AUnit := #$00C5;
      end;
    fmfBladeRampA:
      begin
        if FPipe.HasBladeRampMap then
          AData := FPipe.BladeRampThicknessAngstrom;
        AUnit := #$00C5;
      end;
    fmfMeanEnergyEv:
      begin
        AData := FPipe.Transport.MeanEnergyEv;
        AUnit := 'eV';
      end;
    fmfDepEnergyEv:
      begin
        AData := FPipe.Transport.DepEnergyPerAtomEv;
        AUnit := 'eV/atom';
      end;
    fmfPeeningPStar:
      begin
        AData := FPipe.Transport.PeeningMomentumPStar;
        AUnit := 'P*';
      end;
    fmfMeanAngleDeg:
      begin
        N := Length(FPipe.Transport.MeanPolarRad);
        SetLength(AData, N);
        for I := 0 to N - 1 do
          AData[I] := RadToDeg(FPipe.Transport.MeanPolarRad[I]);
        AUnit := 'deg';
      end;
    fmfThetaO:
      begin
        AData := FPipe.Transport.SubstrateThetaO;
        AUnit := 'frac';
      end;
    fmfThetaN:
      begin
        AData := FPipe.Transport.SubstrateThetaN;
        AUnit := 'frac';
      end;
    fmfSpeciesFlux:
      begin
        if (FSpeciesIdx >= 0) and (FSpeciesIdx <= High(FPipe.Transport.FluxBySpecies)) then
          AData := FPipe.Transport.FluxBySpecies[FSpeciesIdx];
        AUnit := 'mm^-2 s^-1';
      end;
  end;
  Result := (FPipe.Transport.GridNx > 0) and (FPipe.Transport.GridNy > 0) and
    (Length(AData) >= Expected);
end;

procedure TframeFluxMap.ExportMapCsv(const APath: string);
var
  Data: TArray<Double>;
  UnitStr: string;
  Lines: TArray<string>;
  RowSB: TStringBuilder;
  Enc: TUTF8Encoding;
  InvFS: TFormatSettings;
  Nx, Ny, R, C, Idx: Integer;
  Val: Double;
begin
  Nx := FPipe.Transport.GridNx;
  Ny := FPipe.Transport.GridNy;
  if (Nx <= 0) or (Ny <= 0) then
    raise Exception.Create('No flux grid available to export');

  if not ExtractActiveFieldGrid(Data, UnitStr) then
    raise Exception.Create('Selected field has no grid data to export');

  InvFS := TFormatSettings.Invariant;
  SetLength(Lines, Ny);
  RowSB := nil;
  Enc := nil;
  try
    RowSB := TStringBuilder.Create;
    Enc := TUTF8Encoding.Create(False);
    for R := 0 to Ny - 1 do
    begin
      RowSB.Clear;
      for C := 0 to Nx - 1 do
      begin
        if C > 0 then
          RowSB.Append(',');
        Idx := R * Nx + C;
        if (Idx < Length(Data)) and (not IsNan(Data[Idx])) and (not IsInfinite(Data[Idx])) then
          Val := Data[Idx]
        else
          Val := 0.0;
        RowSB.Append(Format('%.6g', [Val], InvFS));
      end;
      Lines[R] := RowSB.ToString;
    end;
    TFile.WriteAllLines(APath, Lines, Enc);
  finally
    Enc.Free;
    RowSB.Free;
  end;
end;

procedure TframeFluxMap.ExportMapPng(const APath: string);
begin
  if FHeatmapBitmap = nil then
    RebuildPlots;
  if FHeatmapBitmap <> nil then
    SaveBitmapAsPng(FHeatmapBitmap, APath);
end;

procedure TframeFluxMap.PopulateStatsGrid;
var
  InvFS: TFormatSettings;
  Rows: TArray<TPair<string, string>>;
  Count, I, L, S, NumCells, LayerLen: Integer;
  FieldData: TArray<Double>;
  UnitStr, LayerName, LayerVal: string;
  FMin, FMax, FSum, Val, SpecSum, LMin, LMax, LSum, LMean, LNu, DepSec, SubWx, SubWy: Double;

  procedure AddRow(const AKey, AVal: string);
  begin
    if Count >= Length(Rows) then
      SetLength(Rows, Length(Rows) + 16);
    Rows[Count] := TPair<string, string>.Create(AKey, AVal);
    Inc(Count);
  end;

begin
  InvFS := TFormatSettings.Invariant;
  Count := 0;

  AddRow('Mean Thickness ('#$00C5')', Format('%.2f '#$00C5, [FPipe.MeanThicknessA], InvFS));
  AddRow('Min / Max ('#$00C5')', Format('%.2f / %.2f '#$00C5,
    [FPipe.MinThicknessA, FPipe.MaxThicknessA], InvFS));
  AddRow('Non-Uniformity (%)', Format('%.2f %%', [FPipe.NonUniformityPct], InvFS));
  if Length(FPipe.Transport.SourceThicknessAngstrom) > 1 then
  begin
    DepSec := FPipe.Project.Simulation.DepositionTimeSec;
    for L := 0 to High(FPipe.Transport.SourceThicknessAngstrom) do
    begin
      LayerLen := Length(FPipe.Transport.SourceThicknessAngstrom[L]);
      if LayerLen = 0 then
        Continue;
      LMin := FPipe.Transport.SourceThicknessAngstrom[L][0];
      LMax := LMin;
      LSum := 0.0;
      for I := 0 to LayerLen - 1 do
      begin
        Val := FPipe.Transport.SourceThicknessAngstrom[L][I];
        if Val < LMin then LMin := Val;
        if Val > LMax then LMax := Val;
        LSum := LSum + Val;
      end;
      LMean := LSum / LayerLen;
      if LMean > 0.0 then
        LNu := ((LMax - LMin) / (2.0 * LMean)) * 100.0
      else
        LNu := 0.0;
      if L <= High(FPipe.Project.Sources) then
        LayerName := Format('Layer %d: %s (%s)',
          [L, FPipe.Project.Sources[L].Name, FPipe.Project.Sources[L].MaterialSymbol])
      else if L <= High(FPipe.Transport.SourceNames) then
        LayerName := Format('Layer %d: %s', [L, FPipe.Transport.SourceNames[L]])
      else
        LayerName := Format('Layer %d', [L]);
      if DepSec > 0.0 then
        LayerVal := Format('Mean %.2f '#$00C5' (%.3f '#$00C5'/s, NU %.2f%%)',
          [LMean, LMean / DepSec, LNu], InvFS)
      else
        LayerVal := Format('Mean %.2f '#$00C5' (NU %.2f%%)',
          [LMean, LNu], InvFS);
      AddRow(LayerName, LayerVal);
    end;
  end;
  SubWx := FPipe.Project.Substrate.WidthXMm;
  if SubWx <= 0.0 then
    SubWx := FPipe.Project.Chamber.SubstrateWidthXMm;
  SubWy := FPipe.Project.Substrate.WidthYMm;
  if SubWy <= 0.0 then
    SubWy := FPipe.Project.Chamber.SubstrateWidthYMm;
  AddRow('Substrate (mm)', Format('%.4g '#$00D7' %.4g mm', [SubWx, SubWy], InvFS));
  AddRow('Grid (Nx '#$00D7' Ny)', Format('%d '#$00D7' %d',
    [FPipe.Transport.GridNx, FPipe.Transport.GridNy]));
  AddRow('Device', FPipe.DeviceUsed);
  AddRow('Elapsed (ms)', Format('%.1f ms', [FPipe.ElapsedMs], InvFS));

  if ExtractActiveFieldGrid(FieldData, UnitStr) then
  begin
    NumCells := FPipe.Transport.GridNx * FPipe.Transport.GridNy;
    FMin := FieldData[0];
    FMax := FieldData[0];
    FSum := 0.0;
    for I := 0 to NumCells - 1 do
    begin
      Val := FieldData[I];
      if Val < FMin then
        FMin := Val;
      if Val > FMax then
        FMax := Val;
      FSum := FSum + Val;
    end;
    AddRow('Field Mean', Format('%.4g %s', [FSum / Max(1, NumCells), UnitStr], InvFS));
    AddRow('Field Min / Max', Format('%.4g / %.4g %s', [FMin, FMax, UnitStr], InvFS));
  end;

  for S := 0 to High(FPipe.Transport.SpeciesNames) do
  begin
    SpecSum := 0.0;
    if (S <= High(FPipe.Transport.FluxBySpecies)) and (Length(FPipe.Transport.FluxBySpecies[S]) > 0) then
    begin
      for I := 0 to High(FPipe.Transport.FluxBySpecies[S]) do
        SpecSum := SpecSum + FPipe.Transport.FluxBySpecies[S][I];
      SpecSum := SpecSum / Length(FPipe.Transport.FluxBySpecies[S]);
    end;
    AddRow('Species: ' + FPipe.Transport.SpeciesNames[S],
      Format('%.4e mm^-2 s^-1', [SpecSum], InvFS));
  end;

  grdFluxStats.RowCount := Max(2, Count + 1);
  grdFluxStats.Cells[0, 0] := 'Metric';
  grdFluxStats.Cells[1, 0] := 'Value';
  for I := 0 to Count - 1 do
  begin
    grdFluxStats.Cells[0, I + 1] := Rows[I].Key;
    grdFluxStats.Cells[1, I + 1] := Rows[I].Value;
  end;
end;

procedure TframeFluxMap.RebuildPlots;
var
  WHeat, HHeat, WLine, HLine: Integer;
  NewHeat, NewLine: TBitmap;
begin
  WHeat := Max(200, pbHeatmap.Width);
  HHeat := Max(160, pbHeatmap.Height);
  WLine := Max(200, pbLinecut.Width);
  HLine := Max(160, pbLinecut.Height);

  NewHeat := RenderFluxMapBitmap(FPipe, FField, FSpeciesIdx, WHeat, HHeat, FLayerIdx);
  FHeatmapBitmap.Free;
  FHeatmapBitmap := NewHeat;

  NewLine := RenderLinecutBitmap(FPipe, FField, FSpeciesIdx, WLine, HLine, FLayerIdx);
  FLinecutBitmap.Free;
  FLinecutBitmap := NewLine;

  pbHeatmap.Invalidate;
  pbLinecut.Invalidate;
end;

procedure TframeFluxMap.cmbFieldChange(Sender: TObject);
begin
  if FUpdatingControls or (cmbField.ItemIndex < 0) then
    Exit;
  SelectField(TFluxMapField(cmbField.ItemIndex), FSpeciesIdx);
end;

procedure TframeFluxMap.cmbLayerChange(Sender: TObject);
begin
  if FUpdatingControls or (cmbLayer.ItemIndex < 0) then
    Exit;
  SelectLayer(cmbLayer.ItemIndex);
end;

procedure TframeFluxMap.cmbSpeciesChange(Sender: TObject);
begin
  if FUpdatingControls or (cmbSpecies.ItemIndex < 0) then
    Exit;
  SelectField(FField, cmbSpecies.ItemIndex);
end;

procedure TframeFluxMap.btnExportCsvClick(Sender: TObject);
begin
  if FHasPipe and dlgSaveCsv.Execute then
  begin
    try
      ExportMapCsv(dlgSaveCsv.FileName);
    except
      on E: Exception do
        if Visible then
          MessageDlg('Failed to export CSV: ' + E.Message, mtError, [mbOK], 0);
    end;
  end;
end;

procedure TframeFluxMap.btnExportPngClick(Sender: TObject);
begin
  if dlgSavePng.Execute then
  begin
    try
      ExportMapPng(dlgSavePng.FileName);
    except
      on E: Exception do
        if Visible then
          MessageDlg('Failed to export PNG: ' + E.Message, mtError, [mbOK], 0);
    end;
  end;
end;

procedure TframeFluxMap.pbHeatmapPaint(Sender: TObject);
begin
  if FHeatmapBitmap = nil then
    RebuildPlots;
  if FHeatmapBitmap <> nil then
    pbHeatmap.Canvas.Draw(0, 0, FHeatmapBitmap);
end;

procedure TframeFluxMap.pbLinecutPaint(Sender: TObject);
begin
  if FLinecutBitmap = nil then
    RebuildPlots;
  if FLinecutBitmap <> nil then
    pbLinecut.Canvas.Draw(0, 0, FLinecutBitmap);
end;

procedure TframeFluxMap.pnlPlotsResize(Sender: TObject);
begin
  if FHasPipe and (pbHeatmap.Width >= 100) and (pbHeatmap.Height >= 100) then
    RebuildPlots;
end;

end.
