program PVDCalc;

uses
  Winapi.Windows,
  System.SysUtils,
  System.IOUtils,
  Vcl.Forms,
  Vcl.Themes,
  Vcl.Styles,
  PVDCalc.Types in 'src\core\PVDCalc.Types.pas',
  PVDCalc.Mask in 'src\core\PVDCalc.Mask.pas',
  PVDCalc.MaskCAD in 'src\core\PVDCalc.MaskCAD.pas',
  PVDCalc.Materials in 'src\core\PVDCalc.Materials.pas',
  PVDCalc.BergReactive in 'src\core\PVDCalc.BergReactive.pas',
  PVDCalc.TargetBCA in 'src\core\PVDCalc.TargetBCA.pas',
  PVDCalc.ScatteringZBL in 'src\core\PVDCalc.ScatteringZBL.pas',
  PVDCalc.Geometry in 'src\core\PVDCalc.Geometry.pas',
  PVDCalc.TransportMC in 'src\core\PVDCalc.TransportMC.pas',
  PVDCalc.GpuTransport in 'src\core\PVDCalc.GpuTransport.pas',
  PVDCalc.SheathBipolar in 'src\core\PVDCalc.SheathBipolar.pas',
  PVDCalc.ProjectIO in 'src\core\PVDCalc.ProjectIO.pas',
  PVDCalc.AdsSourcesXml in 'src\core\PVDCalc.AdsSourcesXml.pas',
  PVDCalc.AdsTelemetry in 'src\core\PVDCalc.AdsTelemetry.pas',
  PVDCalc.LFPSO in 'src\core\PVDCalc.LFPSO.pas',
  PVDCalc.MaskOpt in 'src\core\PVDCalc.MaskOpt.pas',
  PVDCalc.LammpsExport in 'src\core\PVDCalc.LammpsExport.pas',
  PVDCalc.GuiWorker in 'src\gui\PVDCalc.GuiWorker.pas',
  PVDCalc.PlotRenderer in 'src\gui\PVDCalc.PlotRenderer.pas',
  frame_Chamber3D in 'src\gui\frame_Chamber3D.pas' {frameChamber3D: TFrame},
  frame_FluxMap in 'src\gui\frame_FluxMap.pas' {frameFluxMap: TFrame},
  frame_SheathView in 'src\gui\frame_SheathView.pas' {frameSheathView: TFrame},
  frame_FitView in 'src\gui\frame_FitView.pas' {frameFitView: TFrame},
  frame_MaskDesign in 'src\gui\frame_MaskDesign.pas' {frameMaskDesign: TFrame},
  frm_Main in 'src\gui\frm_Main.pas' {frmMain};

{$R *.res}

function RunHeadlessSmoke(const AStartupPath: string): Integer;
var
  Form: TfrmMain;
  Proj, RoundTripped: TPvdProject;
  Pipe: TPvdGuiPipelineResult;
  Errors: TArray<string>;
begin
  if (AStartupPath <> '') and (not TFile.Exists(AStartupPath)) then
    Exit(1);

  Form := TfrmMain.Create(nil);
  try
    if AStartupPath <> '' then
      Form.OpenProjectFile(AStartupPath);

    if (Form.icMain.Count <> 14) or (Form.vilToolbar.Count <> 14) or (Form.vilMenu.Count <> 14) then
      Exit(2);

    Proj := Form.BuildProjectFromUI;
    if not ValidateProject(Proj, Errors) then
      Exit(3);

    Form.LoadProjectToUI(Proj);
    RoundTripped := Form.BuildProjectFromUI;
    if RoundTripped.Name <> Proj.Name then
      Exit(4);

    Proj.Simulation.NumParticles := 5000;
    Proj.Simulation.GridNx := 12;
    Proj.Simulation.GridNy := 16;
    Proj.Simulation.UseTimeSlicedBlade := False;
    Proj.Simulation.UseGPU := False;

    Pipe := RunGuiForwardPipeline(Proj, ExtractFileDir(AStartupPath), False);
    if Pipe.MeanThicknessA <= 0.0 then
      Exit(5);

    Form.fraChamber3D.BindProject(Pipe.Project);
    Form.fraFluxMap.BindPipelineResult(Pipe);
    Form.fraSheathView.BindPipelineResult(Pipe);
    Form.fraFitView.LoadFromProject(Pipe.Project);

    if (Form.fraChamber3D.PreviewBitmap = nil) or
       (Form.fraFluxMap.HeatmapBitmap = nil) or
       (Form.fraSheathView.SheathIedBitmap = nil) then
      Exit(6);

    Result := 0;
  finally
    Form.Free;
  end;
end;

var
  I: Integer;
  Arg, StartupPath: string;
  HeadlessSmoke: Boolean;
begin
  {$IFDEF DEBUG}
  ReportMemoryLeaksOnShutdown := True;
  {$ENDIF}
  HeadlessSmoke := False;
  StartupPath := '';
  for I := 1 to ParamCount do
  begin
    Arg := Trim(ParamStr(I));
    if SameText(Arg, '--headless-smoke') then
      HeadlessSmoke := True
    else if (StartupPath = '') and (Arg <> '') and (Arg[1] <> '-') then
      StartupPath := Arg;
  end;

  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  TStyleManager.TrySetStyle('Windows10');

  if HeadlessSmoke then
  begin
    ExitCode := RunHeadlessSmoke(StartupPath);
    Exit;
  end;

  Application.CreateForm(TfrmMain, frmMain);
  if StartupPath <> '' then
  begin
    if TFile.Exists(StartupPath) then
    begin
      try
        frmMain.OpenProjectFile(StartupPath);
      except
        on E: Exception do
          Application.MessageBox(
            PChar('Failed to open project file:' + sLineBreak + StartupPath + sLineBreak + E.Message),
            'PVDCalc', MB_OK or MB_ICONERROR);
      end;
    end
    else
      Application.MessageBox(
        PChar('Project file not found:' + sLineBreak + StartupPath),
        'PVDCalc', MB_OK or MB_ICONWARNING);
  end;
  Application.Run;
end.
