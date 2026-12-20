unit frame_Chamber3D;

interface

uses
  Winapi.Windows, System.SysUtils, System.Classes, System.Types, System.UITypes,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.ExtCtrls, Vcl.Grids,
  Vcl.StdCtrls,
  RzCommon, RzPanel, RzLabel, RzEdit, RzRadChk, RzButton,
  PVDCalc.Types,
  PVDCalc.Geometry,
  PVDCalc.ProjectIO,
  PVDCalc.GuiWorker,
  PVDCalc.PlotRenderer;

type
  TframeChamber3D = class(TFrame)
    pnlControls: TRzPanel;
    lblAzimuth: TRzLabel;
    edtAzimuth: TRzEdit;
    lblElevation: TRzLabel;
    edtElevation: TRzEdit;
    chkCrossSection: TRzCheckBox;
    btnResetView: TRzButton;
    btnExportPng: TRzButton;
    pnlBody: TRzPanel;
    pnlCanvas: TRzPanel;
    pbChamber: TPaintBox;
    splGeom: TSplitter;
    pnlSummary: TRzPanel;
    lblSummaryTitle: TRzLabel;
    grdGeomSummary: TStringGrid;
    dlgSavePng: TSaveDialog;
    procedure pbChamberPaint(Sender: TObject);
    procedure pnlCanvasResize(Sender: TObject);
    procedure edtAngleExit(Sender: TObject);
    procedure edtAngleKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure chkCrossSectionClick(Sender: TObject);
    procedure btnResetViewClick(Sender: TObject);
    procedure btnExportPngClick(Sender: TObject);
    procedure pbChamberMouseDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure pbChamberMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure pbChamberMouseUp(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
  private
    FProject: TPvdProject;
    FHasProject: Boolean;
    FAzimuthDeg: Double;
    FElevationDeg: Double;
    FCrossSection: Boolean;
    FPreviewBitmap: TBitmap;
    FUpdatingControls: Boolean;
    FDragging: Boolean;
    FLastMousePt: TPoint;
    procedure PopulateSummaryGrid;
    procedure RebuildPreview;
    procedure ApplyAngleControls;
  protected
    procedure CreateParams(var Params: TCreateParams); override;
    procedure SetParent(AParent: TWinControl); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure BindProject(const AProject: TPvdProject);
    procedure SetViewAngles(AAzimuthDeg, AElevationDeg: Double; ACrossSection: Boolean);
    procedure ExportCurrentPng(const APath: string);
    property PreviewBitmap: TBitmap read FPreviewBitmap;
  end;

implementation

uses
  System.Math, System.Generics.Collections;

{$R *.dfm}

procedure TframeChamber3D.CreateParams(var Params: TCreateParams);
begin
  inherited CreateParams(Params);
  if (Parent = nil) and (ParentWindow = 0) then
  begin
    Params.Style := (Params.Style and (not WS_CHILD) and (not WS_VISIBLE)) or WS_POPUP;
    Params.WndParent := HWND_MESSAGE;
  end;
end;

procedure TframeChamber3D.SetParent(AParent: TWinControl);
begin
  if (Parent = nil) and (AParent <> nil) and HandleAllocated then
    DestroyHandle;
  inherited SetParent(AParent);
end;

constructor TframeChamber3D.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FAzimuthDeg := 35.0;
  FElevationDeg := 25.0;
  FCrossSection := False;
  FHasProject := False;
  grdGeomSummary.Cells[0, 0] := 'Parameter';
  grdGeomSummary.Cells[1, 0] := 'Value';
end;

destructor TframeChamber3D.Destroy;
begin
  FPreviewBitmap.Free;
  inherited Destroy;
end;

procedure TframeChamber3D.BindProject(const AProject: TPvdProject);
begin
  FProject := ClonePvdProject(AProject);
  FHasProject := True;
  PopulateSummaryGrid;
  RebuildPreview;
end;

procedure TframeChamber3D.SetViewAngles(AAzimuthDeg, AElevationDeg: Double;
  ACrossSection: Boolean);
begin
  FAzimuthDeg := AAzimuthDeg;
  FElevationDeg := EnsureRange(AElevationDeg, -85.0, 85.0);
  FCrossSection := ACrossSection;

  FUpdatingControls := True;
  try
    edtAzimuth.Text := Format('%.1f', [FAzimuthDeg], TFormatSettings.Invariant);
    edtElevation.Text := Format('%.1f', [FElevationDeg], TFormatSettings.Invariant);
    chkCrossSection.Checked := FCrossSection;
  finally
    FUpdatingControls := False;
  end;

  RebuildPreview;
end;

procedure TframeChamber3D.ExportCurrentPng(const APath: string);
begin
  if FPreviewBitmap = nil then
    RebuildPreview;
  if FPreviewBitmap <> nil then
    SaveBitmapAsPng(FPreviewBitmap, APath);
end;

procedure TframeChamber3D.PopulateSummaryGrid;
var
  InvFS: TFormatSettings;
  Rows: TArray<TPair<string, string>>;
  Count, I: Integer;
  SubW, SubH, HolderA: Double;
  Src: TPvdSourceProject;
  ModeStr, ShutterStr, ChimneyStr, BladeStr: string;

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

  SubW := FProject.Substrate.WidthXMm;
  if SubW <= 0.0 then
    SubW := FProject.Chamber.SubstrateWidthXMm;
  SubH := FProject.Substrate.WidthYMm;
  if SubH <= 0.0 then
    SubH := FProject.Chamber.SubstrateWidthYMm;
  HolderA := FProject.Substrate.HolderAreaMm2;
  if HolderA <= 0.0 then
    HolderA := FProject.Chamber.HolderAreaMm2;

  AddRow('Project', FProject.Name);
  AddRow('Chamber', Format('R=%.4g mm, H=%.4g mm, A_wall=%.6g mm'#$00B2,
    [FProject.Chamber.ChamberRadiusMm, FProject.Chamber.ChamberHeightMm,
     FProject.Chamber.WallAreaMm2], InvFS));
  AddRow('Substrate', Format('%.4g '#$00D7' %.4g mm (holder %.6g mm'#$00B2')',
    [SubW, SubH, HolderA], InvFS));

  if FProject.Chamber.ChimneyEnabled then
    ChimneyStr := Format('Enabled (R=%.4g mm, H=%.4g mm)',
      [FProject.Chamber.ChimneyRadiusMm, FProject.Chamber.ChimneyHeightMm], InvFS)
  else
    ChimneyStr := 'Disabled';
  AddRow('Chimney', ChimneyStr);

  if FProject.Chamber.ShutterModel = shmRotaryAperture then
    ShutterStr := Format('Rotary Ap (Z=%.4g, Rd=%.4g, Ra=%.4g, %.4g deg)',
      [FProject.Chamber.ShutterZMm, FProject.Chamber.ShutterDiskRadiusMm,
       FProject.Chamber.ShutterApertureRadiusMm, FProject.Chamber.ShutterAngleDeg], InvFS)
  else if FProject.Chamber.ShutterOpen then
    ShutterStr := Format('Open (Z=%.4g mm)', [FProject.Chamber.ShutterZMm], InvFS)
  else
    ShutterStr := Format('Closed (Z=%.4g mm)', [FProject.Chamber.ShutterZMm], InvFS);
  AddRow('Shutter', ShutterStr);

  if FProject.Chamber.CarouselEnabled then
    AddRow('Carousel', Format('Enabled (R=%.4g mm, %.4g deg)',
      [FProject.Chamber.CarouselOrbitRadiusMm, FProject.Chamber.HolderAngleDeg], InvFS));

  if FProject.Chamber.BladeEnabled then
    BladeStr := Format('Enabled (gap %.4g mm, edge %.4g mm)',
      [FProject.Chamber.BladeGapZMm, FProject.Chamber.BladeEdgeXMm], InvFS)
  else
    BladeStr := 'Disabled';
  AddRow('Blade', BladeStr);

  if FProject.SourceMode = srmCosputter then
    ModeStr := 'Co-sputter'
  else
    ModeStr := 'Sequential';
  AddRow('Source Mode', ModeStr);

  for I := 0 to High(FProject.Sources) do
  begin
    Src := FProject.Sources[I];
    AddRow(Format('Source %d', [I]),
      Format('%s (%s, R=%.4g mm, Z=%.4g mm, %.4g W)',
        [Src.Name, Src.MaterialSymbol, Src.Pose.TargetRadiusMm,
         Src.Pose.LiftZMm, Src.DischargePowerW], InvFS));
  end;

  AddRow('MD Probes', IntToStr(Length(FProject.MdProbes)));

  grdGeomSummary.RowCount := Max(2, Count + 1);
  grdGeomSummary.Cells[0, 0] := 'Parameter';
  grdGeomSummary.Cells[1, 0] := 'Value';
  for I := 0 to Count - 1 do
  begin
    grdGeomSummary.Cells[0, I + 1] := Rows[I].Key;
    grdGeomSummary.Cells[1, I + 1] := Rows[I].Value;
  end;
end;

procedure TframeChamber3D.RebuildPreview;
var
  W, H: Integer;
  NewBmp: TBitmap;
begin
  W := Max(200, pbChamber.Width);
  H := Max(160, pbChamber.Height);
  NewBmp := RenderChamber3DBitmap(FProject, FAzimuthDeg, FElevationDeg, FCrossSection, W, H);
  FPreviewBitmap.Free;
  FPreviewBitmap := NewBmp;
  pbChamber.Invalidate;
end;

procedure TframeChamber3D.ApplyAngleControls;
var
  Az, El: Double;
begin
  if FUpdatingControls then
    Exit;
  if not TryStrToFloat(Trim(edtAzimuth.Text), Az, TFormatSettings.Invariant) then
    Az := FAzimuthDeg;
  if not TryStrToFloat(Trim(edtElevation.Text), El, TFormatSettings.Invariant) then
    El := FElevationDeg;
  SetViewAngles(Az, El, chkCrossSection.Checked);
end;

procedure TframeChamber3D.pbChamberPaint(Sender: TObject);
begin
  if FPreviewBitmap = nil then
    RebuildPreview;
  if FPreviewBitmap <> nil then
    pbChamber.Canvas.Draw(0, 0, FPreviewBitmap);
end;

procedure TframeChamber3D.pnlCanvasResize(Sender: TObject);
begin
  if FHasProject and (pbChamber.Width >= 100) and (pbChamber.Height >= 100) then
    RebuildPreview;
end;

procedure TframeChamber3D.edtAngleExit(Sender: TObject);
begin
  ApplyAngleControls;
end;

procedure TframeChamber3D.edtAngleKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  if Key = VK_RETURN then
  begin
    ApplyAngleControls;
    Key := 0;
  end;
end;

procedure TframeChamber3D.chkCrossSectionClick(Sender: TObject);
begin
  ApplyAngleControls;
end;

procedure TframeChamber3D.btnResetViewClick(Sender: TObject);
begin
  SetViewAngles(35.0, 25.0, False);
end;

procedure TframeChamber3D.btnExportPngClick(Sender: TObject);
begin
  if dlgSavePng.Execute then
  begin
    try
      ExportCurrentPng(dlgSavePng.FileName);
    except
      on E: Exception do
        if Visible then
          MessageDlg('Failed to export PNG: ' + E.Message, mtError, [mbOK], 0);
    end;
  end;
end;

procedure TframeChamber3D.pbChamberMouseDown(Sender: TObject;
  Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if (Button = mbLeft) and (not FCrossSection) then
  begin
    FDragging := True;
    FLastMousePt := Point(X, Y);
  end;
end;

procedure TframeChamber3D.pbChamberMouseMove(Sender: TObject;
  Shift: TShiftState; X, Y: Integer);
var
  Dx, Dy: Integer;
begin
  if not FDragging then
    Exit;
  Dx := X - FLastMousePt.X;
  Dy := Y - FLastMousePt.Y;
  if (Abs(Dx) < 2) and (Abs(Dy) < 2) then
    Exit;
  FLastMousePt := Point(X, Y);
  SetViewAngles(FAzimuthDeg + Dx * 0.5, FElevationDeg + Dy * 0.4, False);
end;

procedure TframeChamber3D.pbChamberMouseUp(Sender: TObject;
  Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if Button = mbLeft then
    FDragging := False;
end;

end.
