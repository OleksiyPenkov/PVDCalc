unit frm_Main;

interface

uses
  Winapi.Windows, Winapi.ShellAPI,
  System.SysUtils, System.Classes, System.IOUtils, System.Math, System.StrUtils,
  System.Actions, System.ImageList, System.UITypes,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.ExtCtrls, Vcl.StdCtrls,
  Vcl.Grids, Vcl.Menus, Vcl.ActnList, Vcl.ImgList,
  Vcl.BaseImageCollection, Vcl.ImageCollection, Vcl.VirtualImageList,
  RzCommon, RzPanel, RzTabs, RzLabel, RzEdit, RzCmboBx, RzRadChk, RzButton,
  RzStatus,
  PVDCalc.Types,
  PVDCalc.Mask,
  PVDCalc.MaskOpt,
  PVDCalc.Materials,
  PVDCalc.Geometry,
  PVDCalc.BergReactive,
  PVDCalc.TransportMC,
  PVDCalc.GpuTransport,
  PVDCalc.SheathBipolar,
  PVDCalc.ProjectIO,
  PVDCalc.AdsSourcesXml,
  PVDCalc.LFPSO,
  PVDCalc.LammpsExport,
  PVDCalc.GuiWorker,
  frame_Chamber3D,
  frame_FluxMap,
  frame_SheathView,
  frame_FitView,
  frame_MaskDesign;

type
  TfrmMain = class(TForm)
    tlbMain: TRzToolbar;
    btnNewPreset: TRzToolButton;
    btnOpenProject: TRzToolButton;
    btnSaveProject: TRzToolButton;
    btnSaveAs: TRzToolButton;
    spcFile: TRzSpacer;
    btnRunCalc: TRzToolButton;
    btnReactiveSweep: TRzToolButton;
    btnRunFit: TRzToolButton;
    btnOptimize: TRzToolButton;
    btnCancel: TRzToolButton;
    spcSim: TRzSpacer;
    btnExportLammps: TRzToolButton;
    btnMaterialsDb: TRzToolButton;
    btnGpuInfo: TRzToolButton;
    spcHelp: TRzSpacer;
    btnHelpManual: TRzToolButton;
    btnAbout: TRzToolButton;
    stsBar: TRzStatusBar;
    stsProject: TRzStatusPane;
    stsStatus: TRzStatusPane;
    stsProgress: TRzProgressStatus;
    stsGpu: TRzStatusPane;
    pnlMain: TRzPanel;
    pnlLeft: TRzPanel;
    pgcInspector: TRzPageControl;
    tsChamber: TRzTabSheet;
    sbChamber: TScrollBox;
    grpProjectMeta: TRzGroupBox;
    lblProjectName: TRzLabel;
    edtProjectName: TRzEdit;
    grpChamberGeom: TRzGroupBox;
    lblChamberRadius: TRzLabel;
    edtChamberRadius: TRzEdit;
    lblChamberHeight: TRzLabel;
    edtChamberHeight: TRzEdit;
    lblWallArea: TRzLabel;
    edtWallArea: TRzEdit;
    chkChimneyEnabled: TRzCheckBox;
    lblChimneyRadius: TRzLabel;
    edtChimneyRadius: TRzEdit;
    lblChimneyHeight: TRzLabel;
    edtChimneyHeight: TRzEdit;
    chkShutterOpen: TRzCheckBox;
    lblShutterZ: TRzLabel;
    edtShutterZ: TRzEdit;
    grpCarouselShutter: TRzGroupBox;
    chkCarouselEnabled: TRzCheckBox;
    lblOrbitRadius: TRzLabel;
    edtOrbitRadius: TRzEdit;
    lblHolderMotion: TRzLabel;
    cmbHolderMotion: TRzComboBox;
    lblHolderAngleDeg: TRzLabel;
    edtHolderAngleDeg: TRzEdit;
    lblShutterModel: TRzLabel;
    cmbShutterModel: TRzComboBox;
    lblShutterDiskRadius: TRzLabel;
    edtShutterDiskRadius: TRzEdit;
    lblShutterApRadius: TRzLabel;
    edtShutterApRadius: TRzEdit;
    lblShutterMotion: TRzLabel;
    cmbShutterMotion: TRzComboBox;
    lblShutterAngleDeg: TRzLabel;
    edtShutterAngleDeg: TRzEdit;
    grpBladeInterlock: TRzGroupBox;
    chkBladeEnabled: TRzCheckBox;
    lblBladeGapZ: TRzLabel;
    edtBladeGapZ: TRzEdit;
    lblBladeEdgeX: TRzLabel;
    edtBladeEdgeX: TRzEdit;
    lblInterlockHint: TRzLabel;
    tsSources: TRzTabSheet;
    sbSources: TScrollBox;
    grpSourceList: TRzGroupBox;
    lblSourceMode: TRzLabel;
    cmbSourceMode: TRzComboBox;
    lblSourceSelect: TRzLabel;
    cmbSourceSelect: TRzComboBox;
    btnAddSource: TRzButton;
    btnRemoveSource: TRzButton;
    btnImportSourcesXml: TRzButton;
    grpSourcePose: TRzGroupBox;
    lblSrcName: TRzLabel;
    edtSrcName: TRzEdit;
    lblSrcKind: TRzLabel;
    cmbSrcKind: TRzComboBox;
    lblSrcMaterial: TRzLabel;
    cmbSrcMaterial: TRzComboBox;
    lblSrcCenterX: TRzLabel;
    edtSrcCenterX: TRzEdit;
    lblSrcCenterY: TRzLabel;
    edtSrcCenterY: TRzEdit;
    lblSrcLiftZ: TRzLabel;
    edtSrcLiftZ: TRzEdit;
    lblSrcTiltTheta: TRzLabel;
    edtSrcTiltThetaDeg: TRzEdit;
    lblSrcTiltPhi: TRzLabel;
    edtSrcTiltPhiDeg: TRzEdit;
    lblSrcTargetRadius: TRzLabel;
    edtSrcTargetRadius: TRzEdit;
    chkSrcChimneyOverride: TRzCheckBox;
    chkSrcChimneyEnabled: TRzCheckBox;
    lblSrcChimneyRadius: TRzLabel;
    edtSrcChimneyRadius: TRzEdit;
    lblSrcChimneyBottomZ: TRzLabel;
    edtSrcChimneyBottomZ: TRzEdit;
    lblSrcChimneyHeight: TRzLabel;
    edtSrcChimneyHeight: TRzEdit;
    grpSourceDischarge: TRzGroupBox;
    chkSrcUseBField: TRzCheckBox;
    lblSrcBFieldPath: TRzLabel;
    edtSrcBFieldPath: TRzEdit;
    lblSrcRacetrackR0: TRzLabel;
    edtSrcRacetrackR0: TRzEdit;
    lblSrcRacetrackSigma: TRzLabel;
    edtSrcRacetrackSigma: TRzEdit;
    lblSrcIonCurrent: TRzLabel;
    edtSrcIonCurrent: TRzEdit;
    lblSrcPowerW: TRzLabel;
    edtSrcPowerW: TRzEdit;
    lblSrcNegIonOverride: TRzLabel;
    edtSrcNegIonOverride: TRzEdit;
    tsGasReactive: TRzTabSheet;
    sbGasReactive: TScrollBox;
    grpGas: TRzGroupBox;
    lblPressureAr: TRzLabel;
    edtPressureAr: TRzEdit;
    lblPressureO2: TRzLabel;
    edtPressureO2: TRzEdit;
    lblPressureN2: TRzLabel;
    edtPressureN2: TRzEdit;
    lblFlowAr: TRzLabel;
    edtFlowAr: TRzEdit;
    lblFlowO2: TRzLabel;
    edtFlowO2: TRzEdit;
    lblFlowN2: TRzLabel;
    edtFlowN2: TRzEdit;
    lblPumpSpeed: TRzLabel;
    edtPumpSpeed: TRzEdit;
    lblGasTempK: TRzLabel;
    edtGasTempK: TRzEdit;
    lblRarefactionAlpha: TRzLabel;
    edtRarefactionAlpha: TRzEdit;
    grpReactive: TRzGroupBox;
    chkReactiveEnabled: TRzCheckBox;
    lblInitThetaO: TRzLabel;
    edtInitThetaO: TRzEdit;
    lblInitThetaN: TRzLabel;
    edtInitThetaN: TRzEdit;
    lblDispRate: TRzLabel;
    edtDispRate: TRzEdit;
    lblAlphaTargetO2: TRzLabel;
    edtAlphaTargetO2: TRzEdit;
    lblAlphaWallO2: TRzLabel;
    edtAlphaWallO2: TRzEdit;
    lblAlphaTargetN2: TRzLabel;
    edtAlphaTargetN2: TRzEdit;
    lblAlphaWallN2: TRzLabel;
    edtAlphaWallN2: TRzEdit;
    lblYieldVoltageExp: TRzLabel;
    edtYieldVoltageExp: TRzEdit;
    tsSubstratePlasma: TRzTabSheet;
    sbSubstratePlasma: TScrollBox;
    grpSubstrateGeom: TRzGroupBox;
    grpSubstrate: TRzGroupBox;
    lblSubWidthX: TRzLabel;
    edtSubWidthX: TRzEdit;
    lblSubWidthY: TRzLabel;
    edtSubWidthY: TRzEdit;
    lblHolderArea: TRzLabel;
    edtHolderArea: TRzEdit;
    lblSubMotion: TRzLabel;
    cmbSubstrateMotion: TRzComboBox;
    chkSubInsulating: TRzCheckBox;
    lblSubThicknessMm: TRzLabel;
    edtSubThicknessMm: TRzEdit;
    lblSubEpsilonR: TRzLabel;
    edtSubEpsilonR: TRzEdit;
    lblBiasMode: TRzLabel;
    cmbBiasMode: TRzComboBox;
    lblBiasV: TRzLabel;
    edtBiasV: TRzEdit;
    lblBiasOffV: TRzLabel;
    edtBiasOffV: TRzEdit;
    lblBiasFreqKHz: TRzLabel;
    edtBiasFreqKHz: TRzEdit;
    lblBiasDuty: TRzLabel;
    edtBiasDuty: TRzEdit;
    chkIncludeResputter: TRzCheckBox;
    chkIncludeIonBiasResputter: TRzCheckBox;
    grpPlasma: TRzGroupBox;
    lblPlasmaVp0: TRzLabel;
    edtPlasmaVp0: TRzEdit;
    lblPlasmaTe: TRzLabel;
    edtPlasmaTe: TRzEdit;
    lblPlasmaNiScale: TRzLabel;
    edtPlasmaNiScale: TRzEdit;
    lblPlasmaMetalIonFrac: TRzLabel;
    edtPlasmaMetalIonFrac: TRzEdit;
    lblPlasmaDissocO2: TRzLabel;
    edtPlasmaDissocO2: TRzEdit;
    lblPlasmaDissocN2: TRzLabel;
    edtPlasmaDissocN2: TRzEdit;
    tsProbesSolver: TRzTabSheet;
    sbProbesSolver: TScrollBox;
    grpSim: TRzGroupBox;
    lblPotential: TRzLabel;
    cmbPotential: TRzComboBox;
    lblChiMinDeg: TRzLabel;
    edtChiMinDeg: TRzEdit;
    lblGridNx: TRzLabel;
    edtGridNx: TRzEdit;
    edtGridNy: TRzEdit;
    lblNumParticles: TRzLabel;
    edtNumParticles: TRzEdit;
    lblDepTimeSec: TRzLabel;
    edtDepTimeSec: TRzEdit;
    lblSeed: TRzLabel;
    edtSeed: TRzEdit;
    lblNumThreads: TRzLabel;
    edtNumThreads: TRzEdit;
    chkRecordBladePackets: TRzCheckBox;
    chkTimeSlicedBlade: TRzCheckBox;
    chkSplitMolecular: TRzCheckBox;
    chkUseGpu: TRzCheckBox;
    lblStaticFilter: TRzLabel;
    cmbStaticFilter: TRzComboBox;
    grpProbes: TRzGroupBox;
    pnlProbeBtns: TRzPanel;
    btnAddProbe: TRzButton;
    btnRemoveProbe: TRzButton;
    grdProbes: TStringGrid;
    grpBladeTraj: TRzGroupBox;
    pnlTrajBtns: TRzPanel;
    btnAddTrajPt: TRzButton;
    btnRemoveTrajPt: TRzButton;
    grdBladeTraj: TStringGrid;
    grpShutterTraj: TRzGroupBox;
    pnlShutterTrajBtns: TRzPanel;
    btnAddShutterTrajPt: TRzButton;
    btnRemoveShutterTrajPt: TRzButton;
    grdShutterTraj: TStringGrid;
    grpHolderTraj: TRzGroupBox;
    pnlHolderTrajBtns: TRzPanel;
    btnAddHolderTrajPt: TRzButton;
    btnRemoveHolderTrajPt: TRzButton;
    grdHolderTraj: TStringGrid;
    splMain: TSplitter;
    pnlRight: TRzPanel;
    pnlRightTop: TRzPanel;
    pgcViews: TRzPageControl;
    tsChamber3D: TRzTabSheet;
    fraChamber3D: TframeChamber3D;
    tsFluxMap: TRzTabSheet;
    fraFluxMap: TframeFluxMap;
    tsSheathView: TRzTabSheet;
    fraSheathView: TframeSheathView;
    tsFitView: TRzTabSheet;
    fraFitView: TframeFitView;
    tsMaskDesign: TRzTabSheet;
    fraMaskDesign: TframeMaskDesign;
    splLog: TSplitter;
    pnlLog: TRzPanel;
    lblLogTitle: TRzLabel;
    mmoLog: TRzMemo;
    mmMain: TMainMenu;
    mniFile: TMenuItem;
    mniNewPreset: TMenuItem;
    mniDemoProjects: TMenuItem;
    mniOpenDemosFolder: TMenuItem;
    mniSepDemos: TMenuItem;
    mniOpenProject: TMenuItem;
    mniImportSourcesXml: TMenuItem;
    mniSaveProject: TMenuItem;
    mniSaveAs: TMenuItem;
    mniSepFile: TMenuItem;
    mniExit: TMenuItem;
    mniSimulation: TMenuItem;
    mniRunCalc: TMenuItem;
    mniReactiveSweep: TMenuItem;
    mniRunFit: TMenuItem;
    mniOptimize: TMenuItem;
    mniSepSim1: TMenuItem;
    mniCancel: TMenuItem;
    mniSepSim2: TMenuItem;
    mniExportLammps: TMenuItem;
    mniTools: TMenuItem;
    mniMaterialsDb: TMenuItem;
    mniGpuInfo: TMenuItem;
    mniHelp: TMenuItem;
    mniHelpManual: TMenuItem;
    mniSepHelp: TMenuItem;
    mniAbout: TMenuItem;
    actList: TActionList;
    actNewPreset: TAction;
    actOpenDemosFolder: TAction;
    actOpenProject: TAction;
    actSaveProject: TAction;
    actSaveAs: TAction;
    actRunCalc: TAction;
    actReactiveSweep: TAction;
    actRunFit: TAction;
    actOptimize: TAction;
    actCancel: TAction;
    actExportLammps: TAction;
    actMaterialsDb: TAction;
    actGpuInfo: TAction;
    actHelpManual: TAction;
    actAbout: TAction;
    dlgOpenProject: TOpenDialog;
    dlgOpenSourcesXml: TOpenDialog;
    dlgSaveProject: TSaveDialog;
    icMain: TImageCollection;
    vilToolbar: TVirtualImageList;
    vilMenu: TVirtualImageList;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure chkBladeEnabledClick(Sender: TObject);
    procedure chkCarouselEnabledClick(Sender: TObject);
    procedure mniImportSourcesXmlClick(Sender: TObject);
    procedure btnAddShutterTrajPtClick(Sender: TObject);
    procedure btnRemoveShutterTrajPtClick(Sender: TObject);
    procedure btnAddHolderTrajPtClick(Sender: TObject);
    procedure btnRemoveHolderTrajPtClick(Sender: TObject);
    procedure chkReactiveEnabledClick(Sender: TObject);
    procedure cmbBiasModeChange(Sender: TObject);
    procedure cmbSubstrateMotionChange(Sender: TObject);
    procedure cmbSourceSelectChange(Sender: TObject);
    procedure btnAddSourceClick(Sender: TObject);
    procedure btnRemoveSourceClick(Sender: TObject);
    procedure edtGeomParamExit(Sender: TObject);
    procedure edtSourceParamExit(Sender: TObject);
    procedure btnAddProbeClick(Sender: TObject);
    procedure btnRemoveProbeClick(Sender: TObject);
    procedure btnAddTrajPtClick(Sender: TObject);
    procedure btnRemoveTrajPtClick(Sender: TObject);
    procedure mniFileClick(Sender: TObject);
    procedure actNewPresetExecute(Sender: TObject);
    procedure actOpenDemosFolderExecute(Sender: TObject);
    procedure actOpenProjectExecute(Sender: TObject);
    procedure actSaveProjectExecute(Sender: TObject);
    procedure actSaveAsExecute(Sender: TObject);
    procedure mniExitClick(Sender: TObject);
    procedure actRunCalcExecute(Sender: TObject);
    procedure actReactiveSweepExecute(Sender: TObject);
    procedure actRunFitExecute(Sender: TObject);
    procedure actOptimizeExecute(Sender: TObject);
    procedure actCancelExecute(Sender: TObject);
    procedure actExportLammpsExecute(Sender: TObject);
    procedure actMaterialsDbExecute(Sender: TObject);
    procedure actGpuInfoExecute(Sender: TObject);
    procedure actHelpManualExecute(Sender: TObject);
    procedure actAboutExecute(Sender: TObject);
  private
    FBaseProject: TPvdProject;
    FSources: TArray<TPvdSourceProject>;
    FSelectedSourceIdx: Integer;
    FCurrentProjectPath: string;
    FDemosDir: string;
    FDemoEntries: TArray<TDemoProjectEntry>;
    FWorker: TPvdGuiWorkerThread;
    FLastPipeline: TPvdGuiPipelineResult;
    FHasPipeline: Boolean;
    FUpdatingUI: Boolean;
    procedure InitGridHeaders;
    procedure LoadMaterialsList;
    procedure RefreshGpuStatus;
    procedure ApplyBladeMotionInterlock;
    procedure PopulateSourceSelector;
    procedure LoadSelectedSourceToUI;
    procedure CommitCurrentSourceFromUI;
    procedure RefreshChamberPreview;
    procedure AppendLog(const AMsg: string);
    procedure UpdateWindowCaption;
    procedure UpdateUiBusyState;
    function ValidateForRun(const AProj: TPvdProject): Boolean;
    function CurrentProjectDir: string;
    function ResolveDefaultSaveDir: string;
    procedure PopulateDemoProjectsMenu;
    procedure HandleDemoProjectMenuClick(Sender: TObject);
    procedure HandleWorkerLog(const AMessage: string);
    procedure HandleWorkerStatusProgress(APercent: Integer; const AStage: string);
    procedure HandleWorkerProgress(const AInfo: TLfpsoProgressInfo);
    procedure HandleWorkerDone(const AOutcome: TPvdGuiWorkerOutcome);
    procedure HandleRequestReactiveSweep(AGasIsN2: Boolean; AMaxFlowSccm: Double; ASteps: Integer);
    procedure HandleRequestExportLammps(AProbeIdx, ANumImpacts: Integer; AOutDir: string);
    procedure HandleRequestRunFit(Sender: TObject);
    procedure HandleRequestRunBladeOpt(Sender: TObject);
    procedure HandleRequestRunSetpointsOpt(Sender: TObject);
    procedure HandleRequestDesignMask(Sender: TObject);
    procedure HandleApplyProjectUpdate(AProject: TPvdProject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    function ProjectsMatchForBladePackets(const AA, AB: TPvdProject): Boolean;
  public
    procedure LoadProjectToUI(const AProject: TPvdProject; APreserveFitResults: Boolean = False);
    function BuildProjectFromUI: TPvdProject;
    procedure OpenProjectFile(const AFilePath: string);
    procedure SaveProjectFile(const AFilePath: string);
    procedure StartForwardCalc;
    procedure StartReactiveSweep(AGasIsN2: Boolean; AMaxFlowSccm: Double; ASteps: Integer);
    procedure StartFitChamber;
    procedure StartOptimizeBladeRamp;
    procedure StartOptimizeSetpoints;
    procedure StartExportLammps(AProbeIdx, ANumImpacts: Integer; const AOutDir: string);
    procedure CancelAndJoinWorker;
    function IsWorkerBusy: Boolean;
    class function ResolveHelpIndexPath: string; static;
    property CurrentProjectPath: string read FCurrentProjectPath;
    property DemosDir: string read FDemosDir;
    property LastPipelineResult: TPvdGuiPipelineResult read FLastPipeline;
  end;

var
  frmMain: TfrmMain;

implementation

uses
  System.Generics.Collections, System.Generics.Defaults;

{$R *.dfm}

function FmtNum(AVal: Double): string;
begin
  Result := Format('%.15g', [AVal], TFormatSettings.Invariant);
end;

function ParseDbl(const AText: string; ADefault: Double): Double;
begin
  if not TryStrToFloat(Trim(AText), Result, TFormatSettings.Invariant) then
    Result := ADefault;
end;

function ParseIntVal(const AText: string; ADefault: Integer): Integer;
begin
  if not TryStrToInt(Trim(AText), Result) then
    Result := ADefault;
end;

function ParseInt64Val(const AText: string; ADefault: Int64): Int64;
begin
  if not TryStrToInt64(Trim(AText), Result) then
    Result := ADefault;
end;

function ParseUInt64Val(const AText: string; ADefault: UInt64): UInt64;
begin
  if not TryStrToUInt64(Trim(AText), Result) then
    Result := ADefault;
end;

procedure TfrmMain.InitGridHeaders;
begin
  grdProbes.Cells[0, 0] := 'Name';
  grdProbes.Cells[1, 0] := 'X (mm)';
  grdProbes.Cells[2, 0] := 'Y (mm)';
  grdProbes.Cells[3, 0] := 'R (mm)';

  grdBladeTraj.Cells[0, 0] := 'Time (s)';
  grdBladeTraj.Cells[1, 0] := 'Blade X (mm)';

  grdShutterTraj.Cells[0, 0] := 'Time (s)';
  grdShutterTraj.Cells[1, 0] := 'Shutter (deg)';

  grdHolderTraj.Cells[0, 0] := 'Time (s)';
  grdHolderTraj.Cells[1, 0] := 'Holder (deg)';
end;

procedure TfrmMain.LoadMaterialsList;
var
  MatLib: TMaterialLibrary;
  MatPath: string;
  Entries: TArray<TMaterialEntry>;
  Entry: TMaterialEntry;
  Symbols: TList<string>;
  Sym: string;
begin
  cmbSrcMaterial.Items.BeginUpdate;
  try
    cmbSrcMaterial.Items.Clear;
    MatPath := ResolveDataFilePath('materials.json');
    if TFile.Exists(MatPath) then
    begin
      MatLib := TMaterialLibrary.Create;
      Symbols := TList<string>.Create;
      try
        MatLib.LoadFromFile(MatPath);
        Entries := MatLib.GetEntries;
        for Entry in Entries do
          if not Entry.IsGas then
            Symbols.Add(Entry.Symbol);
        Symbols.Sort(TIStringComparer.Ordinal);
        for Sym in Symbols do
          cmbSrcMaterial.Items.Add(Sym);
      finally
        Symbols.Free;
        MatLib.Free;
      end;
    end;
    if cmbSrcMaterial.Items.Count = 0 then
    begin
      cmbSrcMaterial.Items.Add('Al');
      cmbSrcMaterial.Items.Add('B4C');
      cmbSrcMaterial.Items.Add('C');
      cmbSrcMaterial.Items.Add('Si');
      cmbSrcMaterial.Items.Add('Ti');
      cmbSrcMaterial.Items.Add('W');
    end;
  finally
    cmbSrcMaterial.Items.EndUpdate;
  end;
end;

procedure TfrmMain.RefreshGpuStatus;
var
  AdapterName, GpuErr: string;
begin
  if TGpuTransportEvaluator.Available(AdapterName, GpuErr) then
    stsGpu.Caption := 'GPU: ' + AdapterName
  else
  begin
    if Trim(GpuErr) <> '' then
      stsGpu.Caption := 'CPU only (' + GpuErr + ')'
    else
      stsGpu.Caption := 'CPU only (DirectCompute unavailable)';
  end;
end;

procedure TfrmMain.FormCreate(Sender: TObject);
var
  PresetPath: string;
  Proj: TPvdProject;
begin
  FSelectedSourceIdx := -1;
  FHasPipeline := False;
  FUpdatingUI := False;

  InitGridHeaders;
  LoadMaterialsList;

  fraSheathView.OnRequestReactiveSweep := HandleRequestReactiveSweep;
  fraSheathView.OnRequestExportLammps := HandleRequestExportLammps;
  fraFitView.OnRequestRunFit := HandleRequestRunFit;
  fraFitView.OnRequestRunBladeOpt := HandleRequestRunBladeOpt;
  fraFitView.OnRequestRunSetpointsOpt := HandleRequestRunSetpointsOpt;
  fraFitView.OnApplyProjectUpdate := HandleApplyProjectUpdate;
  fraMaskDesign.OnRequestDesignMask := HandleRequestDesignMask;
  fraMaskDesign.OnApplyProjectUpdate := HandleApplyProjectUpdate;

  RefreshGpuStatus;

  FDemosDir := EnsureUserDemosSeeded;
  PopulateDemoProjectsMenu;
  if TDirectory.Exists(FDemosDir) then
    dlgOpenProject.InitialDir := FDemosDir;
  if TDirectory.Exists(ResolveDefaultSaveDir) then
    dlgSaveProject.InitialDir := ResolveDefaultSaveDir;

  PresetPath := ResolveDataFilePath('default_ads.pvdx');
  if TFile.Exists(PresetPath) then
  begin
    try
      Proj := LoadProjectFromFile(PresetPath);
    except
      on E: Exception do
      begin
        AppendLog('Failed to load default preset, using built-in defaults: ' + E.Message);
        Proj := CreateDefaultAdsProject;
      end;
    end;
  end
  else
    Proj := CreateDefaultAdsProject;

  OnCloseQuery := FormCloseQuery;
  FCurrentProjectPath := '';
  LoadProjectToUI(Proj);
  UpdateUiBusyState;
end;

procedure TfrmMain.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  CanClose := True;
  if IsWorkerBusy and Visible then
  begin
    CanClose := MessageDlg(
      'A background calculation is currently running. Cancel it and exit?',
      mtConfirmation, [mbYes, mbNo], 0) = mrYes;
  end;
end;

procedure TfrmMain.FormDestroy(Sender: TObject);
begin
  CancelAndJoinWorker;
end;

procedure TfrmMain.ApplyBladeMotionInterlock;
begin
  if chkBladeEnabled.Checked then
  begin
    cmbSubstrateMotion.ItemIndex := Ord(smStatic);
    cmbSubstrateMotion.Enabled := False;
    chkCarouselEnabled.Checked := False;
    chkCarouselEnabled.Enabled := False;
  end
  else
  begin
    cmbSubstrateMotion.Enabled := True;
    chkCarouselEnabled.Enabled := True;
  end;
  chkBladeEnabled.Enabled := not chkCarouselEnabled.Checked;
end;

procedure TfrmMain.chkBladeEnabledClick(Sender: TObject);
begin
  if FUpdatingUI then
    Exit;
  ApplyBladeMotionInterlock;
  RefreshChamberPreview;
end;

procedure TfrmMain.chkCarouselEnabledClick(Sender: TObject);
begin
  if FUpdatingUI then
    Exit;
  if chkCarouselEnabled.Checked then
    chkBladeEnabled.Checked := False;
  ApplyBladeMotionInterlock;
  RefreshChamberPreview;
end;

procedure TfrmMain.mniImportSourcesXmlClick(Sender: TObject);
var
  Proj: TPvdProject;
  MatLib: TMaterialLibrary;
  MatPath: string;
  ImportedCount: Integer;
  Warnings: TArray<string>;
begin
  if not dlgOpenSourcesXml.Execute then
    Exit;
  Proj := BuildProjectFromUI;
  MatLib := TMaterialLibrary.Create;
  try
    MatPath := ResolveDataFilePath('materials.json');
    if TFile.Exists(MatPath) then
      MatLib.LoadFromFile(MatPath);
    if ImportAdsSourcesXmlIntoProject(dlgOpenSourcesXml.FileName, MatLib, Proj,
      ImportedCount, Warnings) then
    begin
      LoadProjectToUI(Proj);
      AppendLog(Format('Imported %d magnetron source(s) from %s',
        [ImportedCount, dlgOpenSourcesXml.FileName]));
      if Length(Warnings) > 0 then
        AppendLog('Sources.xml warnings: ' + string.Join('; ', Warnings));
      stsStatus.Caption := Format('Imported %d sources from Sources.xml', [ImportedCount]);
    end
    else
    begin
      AppendLog('Sources.xml import failed: ' + string.Join('; ', Warnings));
      if Visible then
        MessageDlg('Sources.xml import failed:' + sLineBreak +
          string.Join(sLineBreak, Warnings), mtWarning, [mbOK], 0);
    end;
  finally
    MatLib.Free;
  end;
end;

procedure TfrmMain.chkReactiveEnabledClick(Sender: TObject);
begin
  if FUpdatingUI then
    Exit;
  fraFitView.RefreshSetpointControls(BuildProjectFromUI);
end;

procedure TfrmMain.cmbBiasModeChange(Sender: TObject);
begin
  if FUpdatingUI then
    Exit;
  fraFitView.RefreshSetpointControls(BuildProjectFromUI);
end;

procedure TfrmMain.cmbSubstrateMotionChange(Sender: TObject);
begin
  if FUpdatingUI then
    Exit;
  if chkBladeEnabled.Checked and (cmbSubstrateMotion.ItemIndex = Ord(smRotate)) then
  begin
    cmbSubstrateMotion.ItemIndex := Ord(smStatic);
    AppendLog('LVF hardware interlock: substrate rotation is locked while linear blade is enabled.');
  end;
end;

procedure TfrmMain.PopulateSourceSelector;
var
  I: Integer;
begin
  cmbSourceSelect.Items.BeginUpdate;
  try
    cmbSourceSelect.Items.Clear;
    for I := 0 to High(FSources) do
      cmbSourceSelect.Items.Add(Format('%d: %s (%s)',
        [I, FSources[I].Name, FSources[I].MaterialSymbol]));
  finally
    cmbSourceSelect.Items.EndUpdate;
  end;
  if (FSelectedSourceIdx < 0) or (FSelectedSourceIdx > High(FSources)) then
    FSelectedSourceIdx := 0;
  if Length(FSources) > 0 then
    cmbSourceSelect.ItemIndex := FSelectedSourceIdx
  else
    cmbSourceSelect.ItemIndex := -1;
end;

procedure TfrmMain.LoadSelectedSourceToUI;
var
  Src: TPvdSourceProject;
  PrevUpdating: Boolean;
  MatIdx: Integer;
begin
  if (FSelectedSourceIdx < 0) or (FSelectedSourceIdx > High(FSources)) then
    Exit;
  Src := FSources[FSelectedSourceIdx];
  PrevUpdating := FUpdatingUI;
  FUpdatingUI := True;
  try
    edtSrcName.Text := Src.Name;
    cmbSrcKind.ItemIndex := Ord(Src.Kind);
    MatIdx := cmbSrcMaterial.Items.IndexOf(Src.MaterialSymbol);
    if MatIdx >= 0 then
      cmbSrcMaterial.ItemIndex := MatIdx
    else
    begin
      cmbSrcMaterial.ItemIndex := -1;
      cmbSrcMaterial.Text := Src.MaterialSymbol;
    end;
    edtSrcCenterX.Text := FmtNum(Src.Pose.CenterXMm);
    edtSrcCenterY.Text := FmtNum(Src.Pose.CenterYMm);
    edtSrcLiftZ.Text := FmtNum(Src.Pose.LiftZMm);
    edtSrcTiltThetaDeg.Text := FmtNum(RadToDeg(Src.Pose.TiltThetaRad));
    edtSrcTiltPhiDeg.Text := FmtNum(RadToDeg(Src.Pose.TiltPhiRad));
    edtSrcTargetRadius.Text := FmtNum(Src.Pose.TargetRadiusMm);
    chkSrcChimneyOverride.Checked := Src.Pose.HasChimneyOverride;
    chkSrcChimneyEnabled.Checked := Src.Pose.ChimneyEnabled;
    edtSrcChimneyRadius.Text := FmtNum(Src.Pose.ChimneyRadiusMm);
    edtSrcChimneyBottomZ.Text := FmtNum(Src.Pose.ChimneyBottomZMm);
    edtSrcChimneyHeight.Text := FmtNum(Src.Pose.ChimneyHeightMm);
    chkSrcUseBField.Checked := Src.UseImportedBField;
    edtSrcBFieldPath.Text := Src.BFieldCsvPath;
    edtSrcRacetrackR0.Text := FmtNum(Src.RacetrackR0Mm);
    edtSrcRacetrackSigma.Text := FmtNum(Src.RacetrackSigmaRMm);
    edtSrcIonCurrent.Text := FmtNum(Src.IonCurrentA);
    edtSrcPowerW.Text := FmtNum(Src.DischargePowerW);
    edtSrcNegIonOverride.Text := FmtNum(Src.NegIonYieldOverride);
  finally
    FUpdatingUI := PrevUpdating;
  end;
end;

procedure TfrmMain.CommitCurrentSourceFromUI;
var
  Src: TPvdSourceProject;
  NewLabel: string;
  SavedIdx: Integer;
begin
  if (FSelectedSourceIdx < 0) or (FSelectedSourceIdx > High(FSources)) then
    Exit;
  Src := FSources[FSelectedSourceIdx];
  Src.Name := Trim(edtSrcName.Text);
  if (cmbSrcKind.ItemIndex >= 0) and (cmbSrcKind.ItemIndex <= Ord(High(TPvdSourceKind))) then
    Src.Kind := TPvdSourceKind(cmbSrcKind.ItemIndex)
  else
    Src.Kind := pskMagnetron;
  Src.Pose.Kind := Src.Kind;
  Src.MaterialSymbol := Trim(cmbSrcMaterial.Text);
  Src.Pose.CenterXMm := ParseDbl(edtSrcCenterX.Text, Src.Pose.CenterXMm);
  Src.Pose.CenterYMm := ParseDbl(edtSrcCenterY.Text, Src.Pose.CenterYMm);
  Src.Pose.LiftZMm := ParseDbl(edtSrcLiftZ.Text, Src.Pose.LiftZMm);
  Src.Pose.TiltThetaRad := DegToRad(ParseDbl(edtSrcTiltThetaDeg.Text, RadToDeg(Src.Pose.TiltThetaRad)));
  Src.Pose.TiltPhiRad := DegToRad(ParseDbl(edtSrcTiltPhiDeg.Text, RadToDeg(Src.Pose.TiltPhiRad)));
  Src.Pose.TargetRadiusMm := ParseDbl(edtSrcTargetRadius.Text, Src.Pose.TargetRadiusMm);
  Src.Pose.HasChimneyOverride := chkSrcChimneyOverride.Checked;
  Src.Pose.ChimneyEnabled := chkSrcChimneyEnabled.Checked;
  Src.Pose.ChimneyRadiusMm := ParseDbl(edtSrcChimneyRadius.Text, Src.Pose.ChimneyRadiusMm);
  Src.Pose.ChimneyBottomZMm := ParseDbl(edtSrcChimneyBottomZ.Text, Src.Pose.ChimneyBottomZMm);
  Src.Pose.ChimneyHeightMm := ParseDbl(edtSrcChimneyHeight.Text, Src.Pose.ChimneyHeightMm);
  Src.UseImportedBField := chkSrcUseBField.Checked;
  Src.BFieldCsvPath := Trim(edtSrcBFieldPath.Text);
  Src.RacetrackR0Mm := ParseDbl(edtSrcRacetrackR0.Text, Src.RacetrackR0Mm);
  Src.RacetrackSigmaRMm := ParseDbl(edtSrcRacetrackSigma.Text, Src.RacetrackSigmaRMm);
  Src.IonCurrentA := ParseDbl(edtSrcIonCurrent.Text, Src.IonCurrentA);
  Src.DischargePowerW := ParseDbl(edtSrcPowerW.Text, Src.DischargePowerW);
  Src.NegIonYieldOverride := ParseDbl(edtSrcNegIonOverride.Text, Src.NegIonYieldOverride);
  FSources[FSelectedSourceIdx] := Src;

  if (FSelectedSourceIdx >= 0) and (FSelectedSourceIdx < cmbSourceSelect.Items.Count) then
  begin
    NewLabel := Format('%d: %s (%s)',
      [FSelectedSourceIdx, Src.Name, Src.MaterialSymbol]);
    if cmbSourceSelect.Items[FSelectedSourceIdx] <> NewLabel then
    begin
      SavedIdx := cmbSourceSelect.ItemIndex;
      cmbSourceSelect.Items[FSelectedSourceIdx] := NewLabel;
      cmbSourceSelect.ItemIndex := SavedIdx;
    end;
  end;
end;

procedure TfrmMain.cmbSourceSelectChange(Sender: TObject);
var
  NewIdx: Integer;
begin
  if FUpdatingUI then
    Exit;
  NewIdx := cmbSourceSelect.ItemIndex;
  if (NewIdx < 0) or (NewIdx > High(FSources)) then
    Exit;
  if NewIdx = FSelectedSourceIdx then
    Exit;
  CommitCurrentSourceFromUI;
  FSelectedSourceIdx := NewIdx;
  LoadSelectedSourceToUI;
  cmbSourceSelect.ItemIndex := FSelectedSourceIdx;
end;

procedure TfrmMain.btnAddSourceClick(Sender: TObject);
var
  NewSrc: TPvdSourceProject;
  NewIdx: Integer;
begin
  CommitCurrentSourceFromUI;
  if Length(FSources) > 0 then
    NewSrc := FSources[High(FSources)]
  else
    NewSrc := CreateDefaultAdsProject.Sources[0];
  NewIdx := Length(FSources);
  NewSrc.Name := Format('Source_%d', [NewIdx + 1]);
  SetLength(FSources, NewIdx + 1);
  FSources[NewIdx] := NewSrc;
  FSelectedSourceIdx := NewIdx;
  FUpdatingUI := True;
  try
    PopulateSourceSelector;
    LoadSelectedSourceToUI;
  finally
    FUpdatingUI := False;
  end;
  RefreshChamberPreview;
  if not FUpdatingUI then
    fraFitView.RefreshSetpointControls(BuildProjectFromUI);
end;

procedure TfrmMain.btnRemoveSourceClick(Sender: TObject);
var
  I: Integer;
begin
  if Length(FSources) <= 1 then
    Exit;
  CommitCurrentSourceFromUI;
  for I := FSelectedSourceIdx to High(FSources) - 1 do
    FSources[I] := FSources[I + 1];
  SetLength(FSources, Length(FSources) - 1);
  if FSelectedSourceIdx > High(FSources) then
    FSelectedSourceIdx := High(FSources);
  FUpdatingUI := True;
  try
    PopulateSourceSelector;
    LoadSelectedSourceToUI;
  finally
    FUpdatingUI := False;
  end;
  RefreshChamberPreview;
  if not FUpdatingUI then
    fraFitView.RefreshSetpointControls(BuildProjectFromUI);
end;

procedure TfrmMain.edtGeomParamExit(Sender: TObject);
begin
  if FUpdatingUI then
    Exit;
  RefreshChamberPreview;
end;

procedure TfrmMain.edtSourceParamExit(Sender: TObject);
begin
  if FUpdatingUI then
    Exit;
  CommitCurrentSourceFromUI;
  RefreshChamberPreview;
end;

procedure TfrmMain.btnAddProbeClick(Sender: TObject);
var
  Row: Integer;
begin
  if (grdProbes.RowCount = 2) and (Trim(grdProbes.Cells[0, 1]) = '') then
    Row := 1
  else
  begin
    Row := grdProbes.RowCount;
    grdProbes.RowCount := Row + 1;
  end;
  grdProbes.Cells[0, Row] := Format('probe_%d', [Row]);
  grdProbes.Cells[1, Row] := '0';
  grdProbes.Cells[2, Row] := '0';
  grdProbes.Cells[3, Row] := '3';
end;

procedure TfrmMain.btnRemoveProbeClick(Sender: TObject);
var
  R, C: Integer;
begin
  if grdProbes.RowCount <= 2 then
  begin
    for C := 0 to grdProbes.ColCount - 1 do
      grdProbes.Cells[C, 1] := '';
    Exit;
  end;
  R := grdProbes.Row;
  if R < 1 then
    R := grdProbes.RowCount - 1;
  while R < grdProbes.RowCount - 1 do
  begin
    for C := 0 to grdProbes.ColCount - 1 do
      grdProbes.Cells[C, R] := grdProbes.Cells[C, R + 1];
    Inc(R);
  end;
  grdProbes.RowCount := grdProbes.RowCount - 1;
end;

procedure TfrmMain.btnAddTrajPtClick(Sender: TObject);
var
  Row: Integer;
begin
  if (grdBladeTraj.RowCount = 2) and (Trim(grdBladeTraj.Cells[0, 1]) = '') then
    Row := 1
  else
  begin
    Row := grdBladeTraj.RowCount;
    grdBladeTraj.RowCount := Row + 1;
  end;
  grdBladeTraj.Cells[0, Row] := '0';
  grdBladeTraj.Cells[1, Row] := '0';
end;

procedure TfrmMain.btnRemoveTrajPtClick(Sender: TObject);
var
  R, C: Integer;
begin
  if grdBladeTraj.RowCount <= 2 then
  begin
    for C := 0 to grdBladeTraj.ColCount - 1 do
      grdBladeTraj.Cells[C, 1] := '';
    Exit;
  end;
  R := grdBladeTraj.Row;
  if R < 1 then
    R := grdBladeTraj.RowCount - 1;
  while R < grdBladeTraj.RowCount - 1 do
  begin
    for C := 0 to grdBladeTraj.ColCount - 1 do
      grdBladeTraj.Cells[C, R] := grdBladeTraj.Cells[C, R + 1];
    Inc(R);
  end;
  grdBladeTraj.RowCount := grdBladeTraj.RowCount - 1;
end;

procedure TfrmMain.btnAddShutterTrajPtClick(Sender: TObject);
var
  Row: Integer;
begin
  if (grdShutterTraj.RowCount = 2) and (Trim(grdShutterTraj.Cells[0, 1]) = '') then
    Row := 1
  else
  begin
    Row := grdShutterTraj.RowCount;
    grdShutterTraj.RowCount := Row + 1;
  end;
  grdShutterTraj.Cells[0, Row] := '0';
  grdShutterTraj.Cells[1, Row] := '0';
end;

procedure TfrmMain.btnRemoveShutterTrajPtClick(Sender: TObject);
var
  R, C: Integer;
begin
  if grdShutterTraj.RowCount <= 2 then
  begin
    for C := 0 to grdShutterTraj.ColCount - 1 do
      grdShutterTraj.Cells[C, 1] := '';
    Exit;
  end;
  R := grdShutterTraj.Row;
  if R < 1 then
    R := grdShutterTraj.RowCount - 1;
  while R < grdShutterTraj.RowCount - 1 do
  begin
    for C := 0 to grdShutterTraj.ColCount - 1 do
      grdShutterTraj.Cells[C, R] := grdShutterTraj.Cells[C, R + 1];
    Inc(R);
  end;
  grdShutterTraj.RowCount := grdShutterTraj.RowCount - 1;
end;

procedure TfrmMain.btnAddHolderTrajPtClick(Sender: TObject);
var
  Row: Integer;
begin
  if (grdHolderTraj.RowCount = 2) and (Trim(grdHolderTraj.Cells[0, 1]) = '') then
    Row := 1
  else
  begin
    Row := grdHolderTraj.RowCount;
    grdHolderTraj.RowCount := Row + 1;
  end;
  grdHolderTraj.Cells[0, Row] := '0';
  grdHolderTraj.Cells[1, Row] := '0';
end;

procedure TfrmMain.btnRemoveHolderTrajPtClick(Sender: TObject);
var
  R, C: Integer;
begin
  if grdHolderTraj.RowCount <= 2 then
  begin
    for C := 0 to grdHolderTraj.ColCount - 1 do
      grdHolderTraj.Cells[C, 1] := '';
    Exit;
  end;
  R := grdHolderTraj.Row;
  if R < 1 then
    R := grdHolderTraj.RowCount - 1;
  while R < grdHolderTraj.RowCount - 1 do
  begin
    for C := 0 to grdHolderTraj.ColCount - 1 do
      grdHolderTraj.Cells[C, R] := grdHolderTraj.Cells[C, R + 1];
    Inc(R);
  end;
  grdHolderTraj.RowCount := grdHolderTraj.RowCount - 1;
end;

procedure TfrmMain.RefreshChamberPreview;
begin
  fraChamber3D.BindProject(BuildProjectFromUI);
end;

procedure TfrmMain.AppendLog(const AMsg: string);
begin
  if csDestroying in ComponentState then
    Exit;
  mmoLog.Lines.Add(Format('[%s] %s', [FormatDateTime('hh:nn:ss', Now), AMsg]));
end;

procedure TfrmMain.UpdateWindowCaption;
var
  TitleName: string;
begin
  if FCurrentProjectPath <> '' then
    TitleName := ExtractFileName(FCurrentProjectPath)
  else
    TitleName := Trim(edtProjectName.Text);
  if TitleName = '' then
    TitleName := 'Untitled';
  Caption := 'PVDCalc - ' + TitleName;
  stsProject.Caption := TitleName;
end;

procedure TfrmMain.UpdateUiBusyState;
var
  Busy: Boolean;
begin
  Busy := FWorker <> nil;
  actNewPreset.Enabled := not Busy;
  mniDemoProjects.Enabled := not Busy;
  actOpenProject.Enabled := not Busy;
  actRunCalc.Enabled := not Busy;
  actReactiveSweep.Enabled := not Busy;
  actRunFit.Enabled := not Busy;
  actOptimize.Enabled := not Busy;
  actExportLammps.Enabled := not Busy;
  actGpuInfo.Enabled := not Busy;
  actCancel.Enabled := Busy;
  fraFitView.SetBusy(Busy);
  fraMaskDesign.SetBusy(Busy);
  fraSheathView.SetBusy(Busy);
  stsProgress.Visible := Busy;
  if not Busy then
    stsProgress.Percent := 0;
end;

procedure TfrmMain.LoadProjectToUI(const AProject: TPvdProject; APreserveFitResults: Boolean);
var
  Cloned: TPvdProject;
  I, C, TrajLen: Integer;
begin
  Cloned := ClonePvdProject(AProject);
  if Length(Cloned.Sources) = 0 then
    Cloned.Sources := CreateDefaultAdsProject.Sources;

  FUpdatingUI := True;
  try
    FBaseProject := Cloned;
    FSources := Copy(Cloned.Sources);
    FSelectedSourceIdx := 0;

    edtProjectName.Text := Cloned.Name;
    cmbSourceMode.ItemIndex := Ord(Cloned.SourceMode);

    edtChamberRadius.Text := FmtNum(Cloned.Chamber.ChamberRadiusMm);
    edtChamberHeight.Text := FmtNum(Cloned.Chamber.ChamberHeightMm);
    edtWallArea.Text := FmtNum(Cloned.Chamber.WallAreaMm2);
    chkChimneyEnabled.Checked := Cloned.Chamber.ChimneyEnabled;
    edtChimneyRadius.Text := FmtNum(Cloned.Chamber.ChimneyRadiusMm);
    edtChimneyHeight.Text := FmtNum(Cloned.Chamber.ChimneyHeightMm);
    chkShutterOpen.Checked := Cloned.Chamber.ShutterOpen;
    edtShutterZ.Text := FmtNum(Cloned.Chamber.ShutterZMm);
    chkCarouselEnabled.Checked := Cloned.Chamber.CarouselEnabled;
    edtOrbitRadius.Text := FmtNum(Cloned.Chamber.CarouselOrbitRadiusMm);
    cmbHolderMotion.ItemIndex := Ord(Cloned.Chamber.HolderMotion);
    edtHolderAngleDeg.Text := FmtNum(Cloned.Chamber.HolderAngleDeg);
    cmbShutterModel.ItemIndex := Ord(Cloned.Chamber.ShutterModel);
    edtShutterDiskRadius.Text := FmtNum(Cloned.Chamber.ShutterDiskRadiusMm);
    edtShutterApRadius.Text := FmtNum(Cloned.Chamber.ShutterApertureRadiusMm);
    cmbShutterMotion.ItemIndex := Ord(Cloned.Chamber.ShutterMotion);
    edtShutterAngleDeg.Text := FmtNum(Cloned.Chamber.ShutterAngleDeg);
    chkBladeEnabled.Checked := Cloned.Chamber.BladeEnabled;
    edtBladeGapZ.Text := FmtNum(Cloned.Chamber.BladeGapZMm);
    edtBladeEdgeX.Text := FmtNum(Cloned.Chamber.BladeEdgeXMm);

    PopulateSourceSelector;
    LoadSelectedSourceToUI;

    edtPressureAr.Text := FmtNum(Cloned.Gas.PressureArMTorr);
    edtPressureO2.Text := FmtNum(Cloned.Gas.PressureO2MTorr);
    edtPressureN2.Text := FmtNum(Cloned.Gas.PressureN2MTorr);
    edtFlowAr.Text := FmtNum(Cloned.Gas.FlowArSccm);
    edtFlowO2.Text := FmtNum(Cloned.Gas.FlowO2Sccm);
    edtFlowN2.Text := FmtNum(Cloned.Gas.FlowN2Sccm);
    edtPumpSpeed.Text := FmtNum(Cloned.Gas.PumpSpeedLps);
    edtGasTempK.Text := FmtNum(Cloned.Gas.GasTempK);
    edtRarefactionAlpha.Text := FmtNum(Cloned.Gas.RarefactionAlpha);

    chkReactiveEnabled.Checked := Cloned.Reactive.Enabled;
    edtInitThetaO.Text := FmtNum(Cloned.Reactive.InitThetaO);
    edtInitThetaN.Text := FmtNum(Cloned.Reactive.InitThetaN);
    edtDispRate.Text := FmtNum(Cloned.Reactive.OxideOverNitrideDisplacementRate);
    edtAlphaTargetO2.Text := FmtNum(Cloned.Reactive.AlphaTargetO2);
    edtAlphaWallO2.Text := FmtNum(Cloned.Reactive.AlphaWallO2);
    edtAlphaTargetN2.Text := FmtNum(Cloned.Reactive.AlphaTargetN2);
    edtAlphaWallN2.Text := FmtNum(Cloned.Reactive.AlphaWallN2);
    edtYieldVoltageExp.Text := FmtNum(Cloned.Reactive.YieldVoltageExp);

    edtSubWidthX.Text := FmtNum(Cloned.Substrate.WidthXMm);
    edtSubWidthY.Text := FmtNum(Cloned.Substrate.WidthYMm);
    edtHolderArea.Text := FmtNum(Cloned.Substrate.HolderAreaMm2);
    cmbSubstrateMotion.ItemIndex := Ord(Cloned.Substrate.Motion);
    ApplyBladeMotionInterlock;
    chkSubInsulating.Checked := Cloned.Substrate.IsInsulating;
    edtSubThicknessMm.Text := FmtNum(Cloned.Substrate.ThicknessMm);
    edtSubEpsilonR.Text := FmtNum(Cloned.Substrate.EpsilonR);
    cmbBiasMode.ItemIndex := Ord(Cloned.Substrate.BiasMode);
    edtBiasV.Text := FmtNum(Cloned.Substrate.BiasV);
    edtBiasOffV.Text := FmtNum(Cloned.Substrate.BiasOffV);
    edtBiasFreqKHz.Text := FmtNum(Cloned.Substrate.BiasFreqKHz);
    edtBiasDuty.Text := FmtNum(Cloned.Substrate.BiasDuty);
    chkIncludeResputter.Checked := Cloned.Substrate.IncludeResputtering;
    chkIncludeIonBiasResputter.Checked := Cloned.Substrate.IncludeIonBiasResputtering;

    edtPlasmaVp0.Text := FmtNum(Cloned.Plasma.Vp0V);
    edtPlasmaTe.Text := FmtNum(Cloned.Plasma.ElectronTempEv);
    edtPlasmaNiScale.Text := FmtNum(Cloned.Plasma.NiScale);
    edtPlasmaMetalIonFrac.Text := FmtNum(Cloned.Plasma.MetalIonFrac);
    edtPlasmaDissocO2.Text := FmtNum(Cloned.Plasma.DissocO2Frac);
    edtPlasmaDissocN2.Text := FmtNum(Cloned.Plasma.DissocN2Frac);

    cmbPotential.ItemIndex := Ord(Cloned.Simulation.Potential);
    edtChiMinDeg.Text := FmtNum(Cloned.Simulation.ChiMinDeg);
    edtGridNx.Text := IntToStr(Cloned.Simulation.GridNx);
    edtGridNy.Text := IntToStr(Cloned.Simulation.GridNy);
    edtNumParticles.Text := IntToStr(Cloned.Simulation.NumParticles);
    edtDepTimeSec.Text := FmtNum(Cloned.Simulation.DepositionTimeSec);
    edtSeed.Text := UIntToStr(Cloned.Simulation.Seed);
    edtNumThreads.Text := IntToStr(Cloned.Simulation.NumThreads);
    chkRecordBladePackets.Checked := Cloned.Simulation.RecordBladePackets;
    chkTimeSlicedBlade.Checked := Cloned.Simulation.UseTimeSlicedBlade;
    chkSplitMolecular.Checked := Cloned.Simulation.SplitMolecularImpacts;
    chkUseGpu.Checked := Cloned.Simulation.UseGPU;
    cmbStaticFilter.ItemIndex := Ord(Cloned.Simulation.StaticFilterMode);

    grdProbes.RowCount := Max(2, Length(Cloned.MdProbes) + 1);
    if Length(Cloned.MdProbes) = 0 then
      for C := 0 to grdProbes.ColCount - 1 do
        grdProbes.Cells[C, 1] := ''
    else
      for I := 0 to High(Cloned.MdProbes) do
      begin
        grdProbes.Cells[0, I + 1] := Cloned.MdProbes[I].Name;
        grdProbes.Cells[1, I + 1] := FmtNum(Cloned.MdProbes[I].XMm);
        grdProbes.Cells[2, I + 1] := FmtNum(Cloned.MdProbes[I].YMm);
        grdProbes.Cells[3, I + 1] := FmtNum(Cloned.MdProbes[I].RadiusMm);
      end;

    TrajLen := Min(Length(Cloned.BladeTrajectory.TimesSec),
      Length(Cloned.BladeTrajectory.BladePosXMm));
    grdBladeTraj.RowCount := Max(2, TrajLen + 1);
    if TrajLen = 0 then
      for C := 0 to grdBladeTraj.ColCount - 1 do
        grdBladeTraj.Cells[C, 1] := ''
    else
      for I := 0 to TrajLen - 1 do
      begin
        grdBladeTraj.Cells[0, I + 1] := FmtNum(Cloned.BladeTrajectory.TimesSec[I]);
        grdBladeTraj.Cells[1, I + 1] := FmtNum(Cloned.BladeTrajectory.BladePosXMm[I]);
      end;

    TrajLen := Min(Length(Cloned.ShutterTrajectory.TimesSec),
      Length(Cloned.ShutterTrajectory.AnglesDeg));
    grdShutterTraj.RowCount := Max(2, TrajLen + 1);
    if TrajLen = 0 then
      for C := 0 to grdShutterTraj.ColCount - 1 do
        grdShutterTraj.Cells[C, 1] := ''
    else
      for I := 0 to TrajLen - 1 do
      begin
        grdShutterTraj.Cells[0, I + 1] := FmtNum(Cloned.ShutterTrajectory.TimesSec[I]);
        grdShutterTraj.Cells[1, I + 1] := FmtNum(Cloned.ShutterTrajectory.AnglesDeg[I]);
      end;

    TrajLen := Min(Length(Cloned.HolderTrajectory.TimesSec),
      Length(Cloned.HolderTrajectory.AnglesDeg));
    grdHolderTraj.RowCount := Max(2, TrajLen + 1);
    if TrajLen = 0 then
      for C := 0 to grdHolderTraj.ColCount - 1 do
        grdHolderTraj.Cells[C, 1] := ''
    else
      for I := 0 to TrajLen - 1 do
      begin
        grdHolderTraj.Cells[0, I + 1] := FmtNum(Cloned.HolderTrajectory.TimesSec[I]);
        grdHolderTraj.Cells[1, I + 1] := FmtNum(Cloned.HolderTrajectory.AnglesDeg[I]);
      end;

    fraFitView.LoadFromProject(Cloned, APreserveFitResults);
    fraMaskDesign.LoadFromProject(Cloned, APreserveFitResults);
    fraChamber3D.BindProject(Cloned);
    UpdateWindowCaption;
  finally
    FUpdatingUI := False;
  end;
end;

function TfrmMain.BuildProjectFromUI: TPvdProject;
var
  R, Count: Integer;
  ProbeName, TimeStr, PosStr: string;
  Probe: TMdProbeSpec;
  TVal, XVal: Double;
begin
  CommitCurrentSourceFromUI;
  Result := ClonePvdProject(FBaseProject);
  if Result.SchemaVersion <= 0 then
    Result.SchemaVersion := PVDX_SCHEMA_VERSION;

  Result.Name := Trim(edtProjectName.Text);
  if (cmbSourceMode.ItemIndex >= 0) and (cmbSourceMode.ItemIndex <= Ord(High(TSourceMode))) then
    Result.SourceMode := TSourceMode(cmbSourceMode.ItemIndex)
  else
    Result.SourceMode := srmSequential;

  Result.Chamber.ChamberRadiusMm := ParseDbl(edtChamberRadius.Text, Result.Chamber.ChamberRadiusMm);
  Result.Chamber.ChamberHeightMm := ParseDbl(edtChamberHeight.Text, Result.Chamber.ChamberHeightMm);
  Result.Chamber.WallAreaMm2 := ParseDbl(edtWallArea.Text, Result.Chamber.WallAreaMm2);
  Result.Chamber.ChimneyEnabled := chkChimneyEnabled.Checked;
  Result.Chamber.ChimneyRadiusMm := ParseDbl(edtChimneyRadius.Text, Result.Chamber.ChimneyRadiusMm);
  Result.Chamber.ChimneyHeightMm := ParseDbl(edtChimneyHeight.Text, Result.Chamber.ChimneyHeightMm);
  Result.Chamber.ShutterOpen := chkShutterOpen.Checked;
  Result.Chamber.ShutterZMm := ParseDbl(edtShutterZ.Text, Result.Chamber.ShutterZMm);
  Result.Chamber.CarouselEnabled := chkCarouselEnabled.Checked;
  Result.Chamber.CarouselOrbitRadiusMm := ParseDbl(edtOrbitRadius.Text, Result.Chamber.CarouselOrbitRadiusMm);
  if (cmbHolderMotion.ItemIndex >= 0) and (cmbHolderMotion.ItemIndex <= Ord(High(TCarouselMotionMode))) then
    Result.Chamber.HolderMotion := TCarouselMotionMode(cmbHolderMotion.ItemIndex)
  else
    Result.Chamber.HolderMotion := cmmFixed;
  Result.Chamber.HolderAngleDeg := ParseDbl(edtHolderAngleDeg.Text, Result.Chamber.HolderAngleDeg);
  if (cmbShutterModel.ItemIndex >= 0) and (cmbShutterModel.ItemIndex <= Ord(High(TShutterModel))) then
    Result.Chamber.ShutterModel := TShutterModel(cmbShutterModel.ItemIndex)
  else
    Result.Chamber.ShutterModel := shmStandard;
  Result.Chamber.ShutterDiskRadiusMm := ParseDbl(edtShutterDiskRadius.Text, Result.Chamber.ShutterDiskRadiusMm);
  Result.Chamber.ShutterApertureRadiusMm := ParseDbl(edtShutterApRadius.Text, Result.Chamber.ShutterApertureRadiusMm);
  if (cmbShutterMotion.ItemIndex >= 0) and (cmbShutterMotion.ItemIndex <= Ord(High(TShutterMotionMode))) then
    Result.Chamber.ShutterMotion := TShutterMotionMode(cmbShutterMotion.ItemIndex)
  else
    Result.Chamber.ShutterMotion := smmFixed;
  Result.Chamber.ShutterAngleDeg := ParseDbl(edtShutterAngleDeg.Text, Result.Chamber.ShutterAngleDeg);
  Result.Chamber.BladeEnabled := chkBladeEnabled.Checked;
  Result.Chamber.BladeGapZMm := ParseDbl(edtBladeGapZ.Text, Result.Chamber.BladeGapZMm);
  Result.Chamber.BladeEdgeXMm := ParseDbl(edtBladeEdgeX.Text, Result.Chamber.BladeEdgeXMm);

  Result.Sources := Copy(FSources);

  Result.Gas.PressureArMTorr := ParseDbl(edtPressureAr.Text, Result.Gas.PressureArMTorr);
  Result.Gas.PressureO2MTorr := ParseDbl(edtPressureO2.Text, Result.Gas.PressureO2MTorr);
  Result.Gas.PressureN2MTorr := ParseDbl(edtPressureN2.Text, Result.Gas.PressureN2MTorr);
  Result.Gas.FlowArSccm := ParseDbl(edtFlowAr.Text, Result.Gas.FlowArSccm);
  Result.Gas.FlowO2Sccm := ParseDbl(edtFlowO2.Text, Result.Gas.FlowO2Sccm);
  Result.Gas.FlowN2Sccm := ParseDbl(edtFlowN2.Text, Result.Gas.FlowN2Sccm);
  Result.Gas.PumpSpeedLps := ParseDbl(edtPumpSpeed.Text, Result.Gas.PumpSpeedLps);
  Result.Gas.GasTempK := ParseDbl(edtGasTempK.Text, Result.Gas.GasTempK);
  Result.Gas.RarefactionAlpha := ParseDbl(edtRarefactionAlpha.Text, Result.Gas.RarefactionAlpha);

  Result.Reactive.Enabled := chkReactiveEnabled.Checked;
  Result.Reactive.InitThetaO := ParseDbl(edtInitThetaO.Text, Result.Reactive.InitThetaO);
  Result.Reactive.InitThetaN := ParseDbl(edtInitThetaN.Text, Result.Reactive.InitThetaN);
  Result.Reactive.OxideOverNitrideDisplacementRate := ParseDbl(edtDispRate.Text, Result.Reactive.OxideOverNitrideDisplacementRate);
  Result.Reactive.AlphaTargetO2 := ParseDbl(edtAlphaTargetO2.Text, Result.Reactive.AlphaTargetO2);
  Result.Reactive.AlphaWallO2 := ParseDbl(edtAlphaWallO2.Text, Result.Reactive.AlphaWallO2);
  Result.Reactive.AlphaTargetN2 := ParseDbl(edtAlphaTargetN2.Text, Result.Reactive.AlphaTargetN2);
  Result.Reactive.AlphaWallN2 := ParseDbl(edtAlphaWallN2.Text, Result.Reactive.AlphaWallN2);
  Result.Reactive.YieldVoltageExp := ParseDbl(edtYieldVoltageExp.Text, Result.Reactive.YieldVoltageExp);

  Result.Substrate.WidthXMm := ParseDbl(edtSubWidthX.Text, Result.Substrate.WidthXMm);
  Result.Substrate.WidthYMm := ParseDbl(edtSubWidthY.Text, Result.Substrate.WidthYMm);
  Result.Substrate.HolderAreaMm2 := ParseDbl(edtHolderArea.Text, Result.Substrate.HolderAreaMm2);
  Result.Chamber.SubstrateWidthXMm := Result.Substrate.WidthXMm;
  Result.Chamber.SubstrateWidthYMm := Result.Substrate.WidthYMm;
  Result.Chamber.HolderAreaMm2 := Result.Substrate.HolderAreaMm2;

  if (cmbSubstrateMotion.ItemIndex >= 0) and (cmbSubstrateMotion.ItemIndex <= Ord(High(TSubstrateMotion))) then
    Result.Substrate.Motion := TSubstrateMotion(cmbSubstrateMotion.ItemIndex)
  else
    Result.Substrate.Motion := smStatic;
  Result.Substrate.IsInsulating := chkSubInsulating.Checked;
  Result.Substrate.ThicknessMm := ParseDbl(edtSubThicknessMm.Text, Result.Substrate.ThicknessMm);
  Result.Substrate.EpsilonR := ParseDbl(edtSubEpsilonR.Text, Result.Substrate.EpsilonR);
  if (cmbBiasMode.ItemIndex >= 0) and (cmbBiasMode.ItemIndex <= Ord(High(TBiasMode))) then
    Result.Substrate.BiasMode := TBiasMode(cmbBiasMode.ItemIndex)
  else
    Result.Substrate.BiasMode := bmFloating;
  Result.Substrate.BiasV := ParseDbl(edtBiasV.Text, Result.Substrate.BiasV);
  Result.Substrate.BiasOffV := ParseDbl(edtBiasOffV.Text, Result.Substrate.BiasOffV);
  Result.Substrate.BiasFreqKHz := ParseDbl(edtBiasFreqKHz.Text, Result.Substrate.BiasFreqKHz);
  Result.Substrate.BiasDuty := ParseDbl(edtBiasDuty.Text, Result.Substrate.BiasDuty);
  Result.Substrate.IncludeResputtering := chkIncludeResputter.Checked;
  Result.Substrate.IncludeIonBiasResputtering := chkIncludeIonBiasResputter.Checked;

  Result.Plasma.Vp0V := ParseDbl(edtPlasmaVp0.Text, Result.Plasma.Vp0V);
  Result.Plasma.ElectronTempEv := ParseDbl(edtPlasmaTe.Text, Result.Plasma.ElectronTempEv);
  Result.Plasma.NiScale := ParseDbl(edtPlasmaNiScale.Text, Result.Plasma.NiScale);
  Result.Plasma.MetalIonFrac := ParseDbl(edtPlasmaMetalIonFrac.Text, Result.Plasma.MetalIonFrac);
  Result.Plasma.DissocO2Frac := ParseDbl(edtPlasmaDissocO2.Text, Result.Plasma.DissocO2Frac);
  Result.Plasma.DissocN2Frac := ParseDbl(edtPlasmaDissocN2.Text, Result.Plasma.DissocN2Frac);

  if (cmbPotential.ItemIndex >= 0) and (cmbPotential.ItemIndex <= Ord(High(TPotentialModel))) then
    Result.Simulation.Potential := TPotentialModel(cmbPotential.ItemIndex)
  else
    Result.Simulation.Potential := pmZBL;
  Result.Simulation.ChiMinDeg := ParseDbl(edtChiMinDeg.Text, Result.Simulation.ChiMinDeg);
  Result.Simulation.GridNx := ParseIntVal(edtGridNx.Text, Result.Simulation.GridNx);
  Result.Simulation.GridNy := ParseIntVal(edtGridNy.Text, Result.Simulation.GridNy);
  Result.Simulation.NumParticles := ParseInt64Val(edtNumParticles.Text, Result.Simulation.NumParticles);
  Result.Simulation.DepositionTimeSec := ParseDbl(edtDepTimeSec.Text, Result.Simulation.DepositionTimeSec);
  Result.Simulation.Seed := ParseUInt64Val(edtSeed.Text, Result.Simulation.Seed);
  Result.Simulation.NumThreads := ParseIntVal(edtNumThreads.Text, Result.Simulation.NumThreads);
  Result.Simulation.RecordBladePackets := chkRecordBladePackets.Checked;
  Result.Simulation.UseTimeSlicedBlade := chkTimeSlicedBlade.Checked;
  Result.Simulation.SplitMolecularImpacts := chkSplitMolecular.Checked;
  Result.Simulation.UseGPU := chkUseGpu.Checked;
  if (cmbStaticFilter.ItemIndex >= 0) and (cmbStaticFilter.ItemIndex <= Ord(High(TStaticFilterMode))) then
    Result.Simulation.StaticFilterMode := TStaticFilterMode(cmbStaticFilter.ItemIndex)
  else
    Result.Simulation.StaticFilterMode := sfmBoth;

  Result.MdProbes := nil;
  Count := 0;
  for R := 1 to grdProbes.RowCount - 1 do
  begin
    ProbeName := Trim(grdProbes.Cells[0, R]);
    if (ProbeName = '') and (Trim(grdProbes.Cells[3, R]) = '') then
      Continue;
    Probe := Default(TMdProbeSpec);
    Probe.Name := ProbeName;
    Probe.XMm := ParseDbl(grdProbes.Cells[1, R], 0.0);
    Probe.YMm := ParseDbl(grdProbes.Cells[2, R], 0.0);
    Probe.RadiusMm := ParseDbl(grdProbes.Cells[3, R], 3.0);
    SetLength(Result.MdProbes, Count + 1);
    Result.MdProbes[Count] := Probe;
    Inc(Count);
  end;

  Result.BladeTrajectory.TimesSec := nil;
  Result.BladeTrajectory.BladePosXMm := nil;
  Count := 0;
  for R := 1 to grdBladeTraj.RowCount - 1 do
  begin
    TimeStr := Trim(grdBladeTraj.Cells[0, R]);
    PosStr := Trim(grdBladeTraj.Cells[1, R]);
    if (TimeStr = '') and (PosStr = '') then
      Continue;
    if TryStrToFloat(TimeStr, TVal, TFormatSettings.Invariant) and
       TryStrToFloat(PosStr, XVal, TFormatSettings.Invariant) then
    begin
      SetLength(Result.BladeTrajectory.TimesSec, Count + 1);
      SetLength(Result.BladeTrajectory.BladePosXMm, Count + 1);
      Result.BladeTrajectory.TimesSec[Count] := TVal;
      Result.BladeTrajectory.BladePosXMm[Count] := XVal;
      Inc(Count);
    end;
  end;

  Result.ShutterTrajectory.TimesSec := nil;
  Result.ShutterTrajectory.AnglesDeg := nil;
  Count := 0;
  for R := 1 to grdShutterTraj.RowCount - 1 do
  begin
    TimeStr := Trim(grdShutterTraj.Cells[0, R]);
    PosStr := Trim(grdShutterTraj.Cells[1, R]);
    if (TimeStr = '') and (PosStr = '') then
      Continue;
    if TryStrToFloat(TimeStr, TVal, TFormatSettings.Invariant) and
       TryStrToFloat(PosStr, XVal, TFormatSettings.Invariant) then
    begin
      SetLength(Result.ShutterTrajectory.TimesSec, Count + 1);
      SetLength(Result.ShutterTrajectory.AnglesDeg, Count + 1);
      Result.ShutterTrajectory.TimesSec[Count] := TVal;
      Result.ShutterTrajectory.AnglesDeg[Count] := XVal;
      Inc(Count);
    end;
  end;

  Result.HolderTrajectory.TimesSec := nil;
  Result.HolderTrajectory.AnglesDeg := nil;
  Count := 0;
  for R := 1 to grdHolderTraj.RowCount - 1 do
  begin
    TimeStr := Trim(grdHolderTraj.Cells[0, R]);
    PosStr := Trim(grdHolderTraj.Cells[1, R]);
    if (TimeStr = '') and (PosStr = '') then
      Continue;
    if TryStrToFloat(TimeStr, TVal, TFormatSettings.Invariant) and
       TryStrToFloat(PosStr, XVal, TFormatSettings.Invariant) then
    begin
      SetLength(Result.HolderTrajectory.TimesSec, Count + 1);
      SetLength(Result.HolderTrajectory.AnglesDeg, Count + 1);
      Result.HolderTrajectory.TimesSec[Count] := TVal;
      Result.HolderTrajectory.AnglesDeg[Count] := XVal;
      Inc(Count);
    end;
  end;

  fraFitView.SaveToProject(Result);
  fraMaskDesign.SaveToProject(Result);
end;

procedure TfrmMain.OpenProjectFile(const AFilePath: string);
var
  Proj: TPvdProject;
  Errors: TArray<string>;
  HasWarnings: Boolean;
begin
  Proj := LoadProjectFromFile(AFilePath);
  HasWarnings := not ValidateProject(Proj, Errors);
  if HasWarnings then
  begin
    AppendLog('Project validation warning(s): ' + string.Join('; ', Errors));
    if Length(Errors) > 0 then
      stsStatus.Caption := 'Validation warning: ' + Errors[0]
    else
      stsStatus.Caption := 'Validation warning';
    if Visible then
      MessageDlg('Loaded project has validation issues:' + sLineBreak +
        string.Join(sLineBreak, Errors), mtWarning, [mbOK], 0);
  end;
  FHasPipeline := False;
  FLastPipeline := Default(TPvdGuiPipelineResult);
  fraFluxMap.ClearResults;
  fraSheathView.ClearResults;
  FCurrentProjectPath := AFilePath;
  LoadProjectToUI(Proj);
  AppendLog('Opened project: ' + AFilePath);
  if not HasWarnings then
    stsStatus.Caption := 'Loaded ' + ExtractFileName(AFilePath);
end;

procedure TfrmMain.SaveProjectFile(const AFilePath: string);
var
  Proj: TPvdProject;
begin
  try
    Proj := BuildProjectFromUI;
    SaveProjectToFile(Proj, AFilePath);
    FCurrentProjectPath := AFilePath;
    UpdateWindowCaption;
    AppendLog('Saved project: ' + AFilePath);
    stsStatus.Caption := 'Saved ' + ExtractFileName(AFilePath);
  except
    on E: Exception do
    begin
      AppendLog('Failed to save project: ' + E.Message);
      stsStatus.Caption := 'Save failed: ' + E.Message;
      if Visible then
        MessageDlg('Failed to save project:' + sLineBreak + E.Message, mtError, [mbOK], 0)
      else
        raise;
    end;
  end;
end;

function TfrmMain.CurrentProjectDir: string;
begin
  if FCurrentProjectPath <> '' then
    Result := ExtractFileDir(FCurrentProjectPath)
  else
    Result := '';
end;

function TfrmMain.ValidateForRun(const AProj: TPvdProject): Boolean;
var
  Errors: TArray<string>;
begin
  Result := ValidateProject(AProj, Errors);
  if not Result then
  begin
    AppendLog('Validation failed: ' + string.Join('; ', Errors));
    stsStatus.Caption := 'Validation failed: ' + Errors[0];
    if Visible then
      MessageDlg('Cannot run simulation due to validation errors:' + sLineBreak +
        string.Join(sLineBreak, Errors), mtError, [mbOK], 0);
  end;
end;

procedure TfrmMain.StartForwardCalc;
var
  Proj: TPvdProject;
  ParsedRays: Int64;
begin
  if IsWorkerBusy then
  begin
    AppendLog('A calculation is already running.');
    Exit;
  end;
  Proj := BuildProjectFromUI;
  if (not TryStrToInt64(Trim(edtNumParticles.Text), ParsedRays)) or (ParsedRays <= 0) then
  begin
    AppendLog('Warning: invalid Monte Carlo Rays text "' + edtNumParticles.Text +
      '" ignored; using ' + IntToStr(Proj.Simulation.NumParticles));
    edtNumParticles.Text := IntToStr(Proj.Simulation.NumParticles);
  end;
  if not ValidateForRun(Proj) then
    Exit;
  fraChamber3D.BindProject(Proj);
  stsProgress.Percent := 0;
  stsProgress.Visible := True;
  stsStatus.Caption := 'Running forward Monte Carlo transport & sheath... (0%)';
  FWorker := TPvdGuiWorkerThread.CreateForward(Proj, CurrentProjectDir, Proj.Simulation.UseGPU,
    HandleWorkerLog, HandleWorkerDone, HandleWorkerStatusProgress);
  UpdateUiBusyState;
end;

procedure TfrmMain.StartReactiveSweep(AGasIsN2: Boolean; AMaxFlowSccm: Double; ASteps: Integer);
var
  Proj: TPvdProject;
begin
  if IsWorkerBusy then
  begin
    AppendLog('A calculation is already running.');
    Exit;
  end;
  Proj := BuildProjectFromUI;
  if not ValidateForRun(Proj) then
    Exit;
  stsStatus.Caption := 'Running Berg reactive hysteresis sweep...';
  FWorker := TPvdGuiWorkerThread.CreateReactiveSweep(Proj, AGasIsN2, AMaxFlowSccm, ASteps,
    HandleWorkerLog, HandleWorkerDone);
  UpdateUiBusyState;
end;

procedure TfrmMain.StartFitChamber;
var
  Proj: TPvdProject;
begin
  if IsWorkerBusy then
  begin
    AppendLog('A calculation is already running.');
    Exit;
  end;
  Proj := BuildProjectFromUI;
  if not ValidateForRun(Proj) then
    Exit;
  stsStatus.Caption := 'Running LFPSO chamber parameter calibration...';
  FWorker := TPvdGuiWorkerThread.CreateFitChamber(Proj, CurrentProjectDir,
    HandleWorkerLog, HandleWorkerProgress, HandleWorkerDone);
  UpdateUiBusyState;
end;

function TfrmMain.ProjectsMatchForBladePackets(const AA, AB: TPvdProject): Boolean;
var
  I: Integer;
begin
  if (AA.SourceMode <> AB.SourceMode) or
     (Length(AA.Sources) <> Length(AB.Sources)) or
     (AA.Substrate.Motion <> AB.Substrate.Motion) or
     (AA.Substrate.WidthXMm <> AB.Substrate.WidthXMm) or
     (AA.Substrate.WidthYMm <> AB.Substrate.WidthYMm) or
     (AA.Chamber.ChamberRadiusMm <> AB.Chamber.ChamberRadiusMm) or
     (AA.Chamber.ChamberHeightMm <> AB.Chamber.ChamberHeightMm) or
     (AA.Chamber.BladeEnabled <> AB.Chamber.BladeEnabled) or
     (AA.Chamber.BladeGapZMm <> AB.Chamber.BladeGapZMm) or
     (AA.Chamber.BladeEdgeXMm <> AB.Chamber.BladeEdgeXMm) or
     (AA.Gas.PressureArMTorr <> AB.Gas.PressureArMTorr) or
     (AA.Gas.PressureO2MTorr <> AB.Gas.PressureO2MTorr) or
     (AA.Gas.PressureN2MTorr <> AB.Gas.PressureN2MTorr) or
     (AA.Gas.FlowO2Sccm <> AB.Gas.FlowO2Sccm) or
     (AA.Gas.FlowN2Sccm <> AB.Gas.FlowN2Sccm) or
     (AA.Gas.GasTempK <> AB.Gas.GasTempK) or
     (AA.Gas.RarefactionAlpha <> AB.Gas.RarefactionAlpha) or
     (AA.Simulation.DepositionTimeSec <> AB.Simulation.DepositionTimeSec) then
    Exit(False);
  for I := 0 to High(AA.Sources) do
  begin
    if (not SameText(AA.Sources[I].MaterialSymbol, AB.Sources[I].MaterialSymbol)) or
       (AA.Sources[I].Pose.CenterXMm <> AB.Sources[I].Pose.CenterXMm) or
       (AA.Sources[I].Pose.CenterYMm <> AB.Sources[I].Pose.CenterYMm) or
       (AA.Sources[I].Pose.LiftZMm <> AB.Sources[I].Pose.LiftZMm) or
       (AA.Sources[I].Pose.TiltThetaRad <> AB.Sources[I].Pose.TiltThetaRad) or
       (AA.Sources[I].Pose.TiltPhiRad <> AB.Sources[I].Pose.TiltPhiRad) or
       (AA.Sources[I].Pose.TargetRadiusMm <> AB.Sources[I].Pose.TargetRadiusMm) or
       (AA.Sources[I].IonCurrentA <> AB.Sources[I].IonCurrentA) or
       (AA.Sources[I].DischargePowerW <> AB.Sources[I].DischargePowerW) or
       (AA.Sources[I].RacetrackR0Mm <> AB.Sources[I].RacetrackR0Mm) or
       (AA.Sources[I].RacetrackSigmaRMm <> AB.Sources[I].RacetrackSigmaRMm) then
      Exit(False);
  end;
  Result := True;
end;

procedure TfrmMain.StartOptimizeBladeRamp;
var
  Proj: TPvdProject;
  BladeIn: TBladeRampOptimizeInput;
  Packets: TArray<TBladePlanePacket>;
begin
  if IsWorkerBusy then
  begin
    AppendLog('A calculation is already running.');
    Exit;
  end;
  Proj := BuildProjectFromUI;
  if not ValidateForRun(Proj) then
    Exit;
  BladeIn := fraFitView.BuildBladeRampInput;
  if FHasPipeline and (Length(FLastPipeline.Transport.BladePackets) > 0) and
     ProjectsMatchForBladePackets(Proj, FLastPipeline.Project) then
    Packets := FLastPipeline.Transport.BladePackets
  else
    Packets := nil;
  stsStatus.Caption := 'Optimizing LVF blade ramp trajectory (NNLS)...';
  FWorker := TPvdGuiWorkerThread.CreateOptimizeBladeRamp(Proj, BladeIn, Packets,
    HandleWorkerLog, HandleWorkerDone);
  UpdateUiBusyState;
end;

procedure TfrmMain.StartOptimizeSetpoints;
var
  Proj: TPvdProject;
  Controls: TArray<TSetpointControlBound>;
  Targets: TProcessSetpointTargets;
begin
  if IsWorkerBusy then
  begin
    AppendLog('A calculation is already running.');
    Exit;
  end;
  Proj := BuildProjectFromUI;
  if not ValidateForRun(Proj) then
    Exit;
  Controls := fraFitView.BuildSetpointControls;
  Targets := fraFitView.BuildSetpointTargets;
  stsStatus.Caption := 'Optimizing process setpoints (LFPSO)...';
  FWorker := TPvdGuiWorkerThread.CreateOptimizeSetpoints(Proj, Controls, Targets,
    HandleWorkerLog, HandleWorkerProgress, HandleWorkerDone);
  UpdateUiBusyState;
end;

procedure TfrmMain.StartExportLammps(AProbeIdx, ANumImpacts: Integer; const AOutDir: string);
var
  Proj: TPvdProject;
  ResolvedDir: string;
begin
  if IsWorkerBusy then
  begin
    AppendLog('A calculation is already running.');
    Exit;
  end;
  Proj := BuildProjectFromUI;
  if not ValidateForRun(Proj) then
    Exit;
  ResolvedDir := Trim(AOutDir);
  if ResolvedDir = '' then
    ResolvedDir := TPath.Combine(TPath.GetTempPath, 'pvdcalc_lammps');
  stsProgress.Percent := 0;
  stsProgress.Visible := True;
  stsStatus.Caption := 'Exporting LAMMPS MD deposition bundle... (0%)';
  FWorker := TPvdGuiWorkerThread.CreateExportLammps(Proj, CurrentProjectDir, ResolvedDir,
    AProbeIdx, ANumImpacts, Proj.Simulation.Seed, HandleWorkerLog, HandleWorkerDone,
    HandleWorkerStatusProgress);
  UpdateUiBusyState;
end;

procedure TfrmMain.CancelAndJoinWorker;
var
  W: TPvdGuiWorkerThread;
begin
  W := FWorker;
  if W = nil then
    Exit;
  FWorker := nil;
  W.RequestCancel;
  W.WaitFor;
  TThread.RemoveQueuedEvents(W);
  W.Free;
  if not (csDestroying in ComponentState) then
  begin
    UpdateUiBusyState;
    stsStatus.Caption := 'Cancelled';
  end;
end;

function TfrmMain.IsWorkerBusy: Boolean;
begin
  Result := FWorker <> nil;
end;

procedure TfrmMain.HandleWorkerLog(const AMessage: string);
begin
  if (csDestroying in ComponentState) or (FWorker = nil) then
    Exit;
  AppendLog(AMessage);
end;

procedure TfrmMain.HandleWorkerStatusProgress(APercent: Integer; const AStage: string);
var
  Clamped: Integer;
begin
  if (csDestroying in ComponentState) or (FWorker = nil) then
    Exit;
  Clamped := EnsureRange(APercent, 0, 100);
  stsProgress.Visible := True;
  stsProgress.Percent := Word(Clamped);
  stsStatus.Caption := Format('%s (%d%%)', [AStage, Clamped]);
end;

procedure TfrmMain.HandleWorkerProgress(const AInfo: TLfpsoProgressInfo);
var
  Pct: Integer;
begin
  if (csDestroying in ComponentState) or (FWorker = nil) then
    Exit;
  Pct := EnsureRange(Round(100.0 * AInfo.Iteration / Max(1, AInfo.MaxIterations)), 0, 100);
  stsProgress.Visible := True;
  stsProgress.Percent := Word(Pct);
  fraFitView.AppendFitProgress(AInfo);
  stsStatus.Caption := Format('LFPSO iter %d/%d  best=%.5g  (%s)',
    [AInfo.Iteration, AInfo.MaxIterations, AInfo.BestCost, AInfo.DeviceUsed],
    TFormatSettings.Invariant);
end;

procedure TfrmMain.HandleWorkerDone(const AOutcome: TPvdGuiWorkerOutcome);
var
  W: TPvdGuiWorkerThread;
begin
  W := FWorker;
  if W = nil then
    Exit;
  FWorker := nil;
  W.WaitFor;
  TThread.RemoveQueuedEvents(W);
  W.Free;
  if csDestroying in ComponentState then
    Exit;

  UpdateUiBusyState;

  if AOutcome.Cancelled then
  begin
    AppendLog('Calculation cancelled.');
    stsStatus.Caption := 'Cancelled';
    Exit;
  end;

  if AOutcome.ErrorMessage <> '' then
  begin
    AppendLog('Error: ' + AOutcome.ErrorMessage);
    stsStatus.Caption := 'Error: ' + AOutcome.ErrorMessage;
    Exit;
  end;

  case AOutcome.Kind of
    gwkTransportAndSheath:
      begin
        FLastPipeline := AOutcome.Pipeline;
        FHasPipeline := True;
        fraChamber3D.BindProject(FLastPipeline.Project);
        fraFluxMap.BindPipelineResult(FLastPipeline);
        fraSheathView.BindPipelineResult(FLastPipeline);
        if FLastPipeline.LowStatisticsWarning then
          stsStatus.Caption := Format('Done (%s, %.1f ms): Mean %.2f '#$00C5', NU %.2f%%, %d hits ('#$00B1'%.2f%% - LOW HITS!)',
            [FLastPipeline.DeviceUsed, FLastPipeline.ElapsedMs,
             FLastPipeline.MeanThicknessA, FLastPipeline.NonUniformityPct,
             FLastPipeline.TotalSubstrateHits, FLastPipeline.McRelStdErrPct],
            TFormatSettings.Invariant)
        else
          stsStatus.Caption := Format('Done (%s, %.1f ms): Mean %.2f '#$00C5', NU %.2f%%, %d hits ('#$00B1'%.2f%%)',
            [FLastPipeline.DeviceUsed, FLastPipeline.ElapsedMs,
             FLastPipeline.MeanThicknessA, FLastPipeline.NonUniformityPct,
             FLastPipeline.TotalSubstrateHits, FLastPipeline.McRelStdErrPct],
            TFormatSettings.Invariant);
      end;

    gwkReactiveSweep:
      begin
        fraSheathView.BindReactiveSweep(AOutcome.ReactiveSweep);
        stsStatus.Caption := Format('Reactive sweep finished in %.1f ms.',
          [AOutcome.ReactiveSweep.ElapsedMs], TFormatSettings.Invariant);
      end;

    gwkFitChamber:
      begin
        fraFitView.BindFitResult(AOutcome.FitResult);
        stsStatus.Caption := Format('Chamber fit finished: chi2=%.5g (%d iters, %s)',
          [AOutcome.FitResult.BestChi2, AOutcome.FitResult.IterationsRun,
           AOutcome.FitResult.DeviceUsed], TFormatSettings.Invariant);
      end;

    gwkOptimizeBladeRamp:
      begin
        fraFitView.BindBladeRampResult(AOutcome.BladeOptResult);
        stsStatus.Caption := Format('Blade ramp optimized: RMSE=%.2f '#$00C5' (%.2f%%)',
          [AOutcome.BladeOptResult.RmseAngstrom, AOutcome.BladeOptResult.RelRmsePct],
          TFormatSettings.Invariant);
      end;

    gwkOptimizeSetpoints:
      begin
        fraFitView.BindSetpointsResult(AOutcome.SetpointsOptResult);
        stsStatus.Caption := Format('Setpoints optimized: cost=%.5g (rate %.3f '#$00C5'/s)',
          [AOutcome.SetpointsOptResult.BestCost, AOutcome.SetpointsOptResult.AchievedRateAngstromPerS],
          TFormatSettings.Invariant);
      end;

    gwkExportLammps:
      begin
        FLastPipeline := AOutcome.Pipeline;
        FHasPipeline := True;
        fraFluxMap.BindPipelineResult(FLastPipeline);
        fraSheathView.BindPipelineResult(FLastPipeline);
        stsStatus.Caption := Format('Exported %d LAMMPS impacts to %s',
          [AOutcome.LammpsSummary.TotalExportedRows, AOutcome.LammpsSummary.OutDir]);
      end;

    gwkDesignMask:
      begin
        fraMaskDesign.BindDesignResult(AOutcome.MaskDesignResult);
        pgcViews.ActivePage := tsMaskDesign;
        stsStatus.Caption := Format('Mask design finished: %d mask(s) (%s, %.0f ms)',
          [Length(AOutcome.MaskDesignResult.DesignedMasks),
           AOutcome.MaskDesignResult.DeviceUsed,
           AOutcome.MaskDesignResult.ElapsedMs],
          TFormatSettings.Invariant);
      end;
  end;
end;

procedure TfrmMain.HandleRequestReactiveSweep(AGasIsN2: Boolean; AMaxFlowSccm: Double; ASteps: Integer);
begin
  StartReactiveSweep(AGasIsN2, AMaxFlowSccm, ASteps);
end;

procedure TfrmMain.HandleRequestExportLammps(AProbeIdx, ANumImpacts: Integer; AOutDir: string);
begin
  StartExportLammps(AProbeIdx, ANumImpacts, AOutDir);
end;

procedure TfrmMain.HandleRequestRunFit(Sender: TObject);
begin
  StartFitChamber;
end;

procedure TfrmMain.HandleRequestRunBladeOpt(Sender: TObject);
begin
  StartOptimizeBladeRamp;
end;

procedure TfrmMain.HandleRequestRunSetpointsOpt(Sender: TObject);
begin
  StartOptimizeSetpoints;
end;

procedure TfrmMain.HandleRequestDesignMask(Sender: TObject);
var
  Proj: TPvdProject;
  Settings: TMaskDesignSettings;
begin
  if IsWorkerBusy then
  begin
    AppendLog('A calculation is already running.');
    Exit;
  end;
  Proj := BuildProjectFromUI;
  if not ValidateForRun(Proj) then
    Exit;
  Settings := fraMaskDesign.BuildMaskDesignSettings;
  stsProgress.Percent := 0;
  stsProgress.Visible := True;
  stsStatus.Caption := 'Designing mask... (0%)';
  FWorker := TPvdGuiWorkerThread.CreateDesignMask(Proj, Settings, CurrentProjectDir,
    HandleWorkerLog, HandleWorkerDone, HandleWorkerStatusProgress);
  UpdateUiBusyState;
end;

procedure TfrmMain.HandleApplyProjectUpdate(AProject: TPvdProject);
begin
  if IsWorkerBusy then
    Exit;
  LoadProjectToUI(AProject, True);
  AppendLog('Applied optimized/calibrated project parameters to workbench.');
end;

class function TfrmMain.ResolveHelpIndexPath: string;
var
  ExeDir, Candidate: string;
begin
  ExeDir := ExtractFileDir(ParamStr(0));
  Candidate := TPath.Combine(ExeDir, 'Help\index.html');
  if TFile.Exists(Candidate) then
    Exit(Candidate);
  Candidate := TPath.GetFullPath(TPath.Combine(ExeDir, '..\..\Help\index.html'));
  if TFile.Exists(Candidate) then
    Exit(Candidate);
  Candidate := TPath.GetFullPath(TPath.Combine(ExeDir, '..\..\..\..\Help\index.html'));
  if TFile.Exists(Candidate) then
    Exit(Candidate);
  Candidate := TPath.GetFullPath(TPath.Combine(GetCurrentDir, 'Help\index.html'));
  if TFile.Exists(Candidate) then
    Exit(Candidate);
  Result := TPath.Combine(ExeDir, 'Help\index.html');
end;

procedure TfrmMain.actNewPresetExecute(Sender: TObject);
var
  PresetPath: string;
  Proj: TPvdProject;
begin
  PresetPath := ResolveDataFilePath('default_ads.pvdx');
  if TFile.Exists(PresetPath) then
  begin
    try
      Proj := LoadProjectFromFile(PresetPath);
    except
      on E: Exception do
      begin
        AppendLog('Failed to load preset file, using built-in defaults: ' + E.Message);
        Proj := CreateDefaultAdsProject;
      end;
    end;
  end
  else
    Proj := CreateDefaultAdsProject;
  FHasPipeline := False;
  FLastPipeline := Default(TPvdGuiPipelineResult);
  fraFluxMap.ClearResults;
  fraSheathView.ClearResults;
  FCurrentProjectPath := '';
  LoadProjectToUI(Proj);
  AppendLog('Loaded default chamber preset.');
  stsStatus.Caption := 'Loaded default preset';
end;

procedure TfrmMain.PopulateDemoProjectsMenu;
var
  I: Integer;
  Item: TMenuItem;
begin
  mniDemoProjects.Clear;
  FDemoEntries := ListDemoProjects(FDemosDir);
  if Length(FDemoEntries) = 0 then
  begin
    Item := TMenuItem.Create(mniDemoProjects);
    Item.Caption := '(No demo projects found)';
    Item.Enabled := False;
    mniDemoProjects.Add(Item);
    Exit;
  end;

  for I := 0 to High(FDemoEntries) do
  begin
    Item := TMenuItem.Create(mniDemoProjects);
    Item.Caption := StringReplace(FDemoEntries[I].DisplayName, '&', '&&', [rfReplaceAll]);
    Item.Hint := FDemoEntries[I].FilePath;
    Item.Tag := I;
    Item.OnClick := HandleDemoProjectMenuClick;
    mniDemoProjects.Add(Item);
  end;
end;

function TfrmMain.ResolveDefaultSaveDir: string;
var
  UserDir: string;
begin
  UserDir := GetUserProjectsDir;
  if (UserDir <> '') and TDirectory.Exists(UserDir) then
    Result := UserDir
  else
    Result := FDemosDir;
end;

procedure TfrmMain.mniFileClick(Sender: TObject);
begin
  PopulateDemoProjectsMenu;
end;

procedure TfrmMain.HandleDemoProjectMenuClick(Sender: TObject);
var
  Idx: Integer;
begin
  if IsWorkerBusy or (not (Sender is TMenuItem)) then
    Exit;
  Idx := TMenuItem(Sender).Tag;
  if (Idx < 0) or (Idx > High(FDemoEntries)) then
    Exit;
  if not TFile.Exists(FDemoEntries[Idx].FilePath) then
  begin
    AppendLog('Demo project not found: ' + FDemoEntries[Idx].FilePath);
    Exit;
  end;
  try
    OpenProjectFile(FDemoEntries[Idx].FilePath);
  except
    on E: Exception do
    begin
      AppendLog('Failed to open demo project: ' + E.Message);
      if Visible then
        MessageDlg('Failed to open demo project:' + sLineBreak + E.Message, mtError, [mbOK], 0);
    end;
  end;
end;

procedure TfrmMain.actOpenDemosFolderExecute(Sender: TObject);
begin
  FDemosDir := EnsureUserDemosSeeded;
  PopulateDemoProjectsMenu;
  if TDirectory.Exists(FDemosDir) then
  begin
    ShellExecute(Handle, 'open', PChar(FDemosDir), nil, nil, SW_SHOWNORMAL);
    AppendLog('Opened demo projects folder: ' + FDemosDir);
  end
  else
    AppendLog('Demo projects folder not found: ' + FDemosDir);
end;

procedure TfrmMain.actOpenProjectExecute(Sender: TObject);
begin
  if (FCurrentProjectPath <> '') and TDirectory.Exists(ExtractFileDir(FCurrentProjectPath)) then
    dlgOpenProject.InitialDir := ExtractFileDir(FCurrentProjectPath)
  else if TDirectory.Exists(FDemosDir) then
    dlgOpenProject.InitialDir := FDemosDir;
  if dlgOpenProject.Execute then
    OpenProjectFile(dlgOpenProject.FileName);
end;

procedure TfrmMain.actSaveProjectExecute(Sender: TObject);
begin
  if FCurrentProjectPath <> '' then
    SaveProjectFile(FCurrentProjectPath)
  else
    actSaveAsExecute(Sender);
end;

procedure TfrmMain.actSaveAsExecute(Sender: TObject);
var
  SaveDir: string;
begin
  if FCurrentProjectPath <> '' then
  begin
    if TDirectory.Exists(ExtractFileDir(FCurrentProjectPath)) then
      dlgSaveProject.InitialDir := ExtractFileDir(FCurrentProjectPath);
    dlgSaveProject.FileName := ExtractFileName(FCurrentProjectPath);
  end
  else
  begin
    SaveDir := ResolveDefaultSaveDir;
    if TDirectory.Exists(SaveDir) then
      dlgSaveProject.InitialDir := SaveDir;
    dlgSaveProject.FileName := 'project.pvdx';
  end;
  if dlgSaveProject.Execute then
    SaveProjectFile(dlgSaveProject.FileName);
end;

procedure TfrmMain.mniExitClick(Sender: TObject);
begin
  Close;
end;

procedure TfrmMain.actRunCalcExecute(Sender: TObject);
begin
  StartForwardCalc;
end;

procedure TfrmMain.actReactiveSweepExecute(Sender: TObject);
begin
  pgcViews.ActivePage := tsSheathView;
  fraSheathView.pgSheath.ActivePage := fraSheathView.tsReactive;
  StartReactiveSweep(fraSheathView.cmbReactiveGas.ItemIndex = 1,
    ParseDbl(fraSheathView.edtMaxFlowSccm.Text, 25.0),
    Max(2, ParseIntVal(fraSheathView.edtSweepSteps.Text, 24)));
end;

procedure TfrmMain.actRunFitExecute(Sender: TObject);
begin
  pgcViews.ActivePage := tsFitView;
  fraFitView.pgFit.ActivePage := fraFitView.tsCalibration;
  StartFitChamber;
end;

procedure TfrmMain.actOptimizeExecute(Sender: TObject);
begin
  pgcViews.ActivePage := tsFitView;
  fraFitView.pgFit.ActivePage := fraFitView.tsBladeRamp;
  StartOptimizeBladeRamp;
end;

procedure TfrmMain.actCancelExecute(Sender: TObject);
begin
  if FWorker <> nil then
  begin
    FWorker.RequestCancel;
    actCancel.Enabled := False;
    stsStatus.Caption := 'Cancelling...';
  end;
end;

procedure TfrmMain.actExportLammpsExecute(Sender: TObject);
var
  OutDir: string;
  ProbeIdx, NumImpacts: Integer;
begin
  pgcViews.ActivePage := tsSheathView;
  fraSheathView.pgSheath.ActivePage := fraSheathView.tsProbeEad;
  ProbeIdx := Max(0, fraSheathView.cmbProbe.ItemIndex);
  NumImpacts := Max(100, ParseIntVal(fraSheathView.edtLammpsImpacts.Text, 10000));
  OutDir := Trim(fraSheathView.edtLammpsDir.Text);
  if OutDir = '' then
    OutDir := TPath.Combine(TPath.GetTempPath, 'pvdcalc_lammps');
  StartExportLammps(ProbeIdx, NumImpacts, OutDir);
end;

procedure TfrmMain.actMaterialsDbExecute(Sender: TObject);
var
  MatPath: string;
  MatLib: TMaterialLibrary;
  Symbols: TArray<string>;
begin
  MatPath := ResolveDataFilePath('materials.json');
  if not TFile.Exists(MatPath) then
  begin
    AppendLog('materials.json not found.');
    Exit;
  end;
  MatLib := TMaterialLibrary.Create;
  try
    MatLib.LoadFromFile(MatPath);
    Symbols := MatLib.ListSymbols;
    AppendLog(Format('Loaded %d materials from %s: %s',
      [Length(Symbols), MatPath, string.Join(', ', Symbols)]));
    if Visible then
      MessageDlg(Format('Materials Library (%d entries):' + sLineBreak + '%s' + sLineBreak + sLineBreak + 'Source: %s',
        [Length(Symbols), string.Join(', ', Symbols), MatPath]), mtInformation, [mbOK], 0);
  finally
    MatLib.Free;
  end;
end;

procedure TfrmMain.actGpuInfoExecute(Sender: TObject);
var
  AdapterName, GpuErr, Msg: string;
begin
  RefreshGpuStatus;
  if TGpuTransportEvaluator.Available(AdapterName, GpuErr) then
    Msg := Format('DirectCompute GPU available: %s (shader mode: %s)',
      [AdapterName, TGpuTransportEvaluator.ShaderMode])
  else
    Msg := 'DirectCompute GPU unavailable; CPU fallback active. ' + GpuErr;
  AppendLog(Msg);
  if Visible then
    MessageDlg(Msg, mtInformation, [mbOK], 0);
end;

procedure TfrmMain.actHelpManualExecute(Sender: TObject);
var
  HelpPath: string;
begin
  HelpPath := ResolveHelpIndexPath;
  if TFile.Exists(HelpPath) then
    ShellExecute(Handle, 'open', PChar(HelpPath), nil, nil, SW_SHOWNORMAL)
  else
  begin
    AppendLog('Help manual not found at: ' + HelpPath);
    if Visible then
      MessageDlg('User manual not found at:' + sLineBreak + HelpPath, mtInformation, [mbOK], 0);
  end;
end;

procedure TfrmMain.actAboutExecute(Sender: TObject);
var
  Msg: string;
begin
  Msg := 'PVDCalc 1.1.1' + sLineBreak +
    '3D Magnetron Sputtering, Bipolar Sheath, Reactive Berg & LVF Blade Simulator' + sLineBreak +
    'Copyright (C) 2026 Oleksiy Penkov / MultilayerLab';
  AppendLog('PVDCalc 1.1.1');
  if Visible then
    MessageDlg(Msg, mtInformation, [mbOK], 0);
end;

end.
