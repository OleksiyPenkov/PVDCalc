program PVDCalcTests;

{$IFNDEF TESTINSIGHT}
{$APPTYPE CONSOLE}
{$ENDIF}
{$STRONGLINKTYPES ON}

uses
  System.SysUtils,
  Vcl.Forms,
  {$IFDEF TESTINSIGHT}
  TestInsight.DUnitX,
  {$ENDIF}
  DUnitX.Loggers.Console,
  DUnitX.Loggers.Xml.NUnit,
  DUnitX.TestFramework,
  PVDCalc.Types in '..\src\core\PVDCalc.Types.pas',
  PVDCalc.Mask in '..\src\core\PVDCalc.Mask.pas',
  PVDCalc.MaskCAD in '..\src\core\PVDCalc.MaskCAD.pas',
  PVDCalc.Materials in '..\src\core\PVDCalc.Materials.pas',
  PVDCalc.BergReactive in '..\src\core\PVDCalc.BergReactive.pas',
  PVDCalc.TargetBCA in '..\src\core\PVDCalc.TargetBCA.pas',
  PVDCalc.ScatteringZBL in '..\src\core\PVDCalc.ScatteringZBL.pas',
  PVDCalc.Geometry in '..\src\core\PVDCalc.Geometry.pas',
  PVDCalc.TransportMC in '..\src\core\PVDCalc.TransportMC.pas',
  PVDCalc.GpuTransport in '..\src\core\PVDCalc.GpuTransport.pas',
  PVDCalc.SheathBipolar in '..\src\core\PVDCalc.SheathBipolar.pas',
  PVDCalc.ProjectIO in '..\src\core\PVDCalc.ProjectIO.pas',
  PVDCalc.AdsSourcesXml in '..\src\core\PVDCalc.AdsSourcesXml.pas',
  PVDCalc.AdsTelemetry in '..\src\core\PVDCalc.AdsTelemetry.pas',
  PVDCalc.LFPSO in '..\src\core\PVDCalc.LFPSO.pas',
  PVDCalc.MaskOpt in '..\src\core\PVDCalc.MaskOpt.pas',
  PVDCalc.LammpsExport in '..\src\core\PVDCalc.LammpsExport.pas',
  PVDCalc.CliRunner in '..\src\cli\PVDCalc.CliRunner.pas',
  PVDCalc.McpServer in '..\src\mcp\PVDCalc.McpServer.pas',
  PVDCalc.McpJobs in '..\src\mcp\PVDCalc.McpJobs.pas',
  PVDCalc.McpTools in '..\src\mcp\PVDCalc.McpTools.pas',
  PVDCalc.GuiWorker in '..\src\gui\PVDCalc.GuiWorker.pas',
  PVDCalc.PlotRenderer in '..\src\gui\PVDCalc.PlotRenderer.pas',
  frame_Chamber3D in '..\src\gui\frame_Chamber3D.pas' {frameChamber3D: TFrame},
  frame_FluxMap in '..\src\gui\frame_FluxMap.pas' {frameFluxMap: TFrame},
  frame_SheathView in '..\src\gui\frame_SheathView.pas' {frameSheathView: TFrame},
  frame_FitView in '..\src\gui\frame_FitView.pas' {frameFitView: TFrame},
  frame_MaskDesign in '..\src\gui\frame_MaskDesign.pas' {frameMaskDesign: TFrame},
  frm_Main in '..\src\gui\frm_Main.pas' {frmMain},
  Test.TypesMaterials in 'Test.TypesMaterials.pas',
  Test.BergReactive in 'Test.BergReactive.pas',
  Test.TargetBCA in 'Test.TargetBCA.pas',
  Test.ScatteringZBL in 'Test.ScatteringZBL.pas',
  Test.TransportGeometry in 'Test.TransportGeometry.pas',
  Test.PhysicsInvariants in 'Test.PhysicsInvariants.pas',
  Test.AdsCarouselGeometry in 'Test.AdsCarouselGeometry.pas',
  Test.SheathBipolar in 'Test.SheathBipolar.pas',
  Test.ProjectLammpsIO in 'Test.ProjectLammpsIO.pas',
  Test.CliPlan1 in 'Test.CliPlan1.pas',
  Test.ProjectLfpsoSchema in 'Test.ProjectLfpsoSchema.pas',
  Test.AdsTelemetry in 'Test.AdsTelemetry.pas',
  Test.GpuTransport in 'Test.GpuTransport.pas',
  Test.LfpsoBenchmarkV7 in 'Test.LfpsoBenchmarkV7.pas',
  Test.CliPlan2 in 'Test.CliPlan2.pas',
  Test.McpCoreHelpers in 'Test.McpCoreHelpers.pas',
  Test.McpProtocolSandbox in 'Test.McpProtocolSandbox.pas',
  Test.McpJobs in 'Test.McpJobs.pas',
  Test.McpToolsV8 in 'Test.McpToolsV8.pas',
  Test.GuiWorkerPlots in 'Test.GuiWorkerPlots.pas',
  Test.GuiFrames in 'Test.GuiFrames.pas',
  Test.GuiMainForm in 'Test.GuiMainForm.pas',
  Test.GuiCliHelp in 'Test.GuiCliHelp.pas',
  Test.MaskDesign in 'Test.MaskDesign.pas';

type
  THeadlessAppExceptionHandler = class
  public
    procedure OnAppException(Sender: TObject; E: Exception);
  end;

procedure THeadlessAppExceptionHandler.OnAppException(Sender: TObject; E: Exception);
begin
  System.Writeln(System.ErrOutput, '[Application.OnException] ', E.ClassName, ': ', E.Message);
  System.ExitCode := 1;
end;

var
  Runner: ITestRunner;
  Results: IRunResults;
  Logger: ITestLogger;
  NUnitLogger: ITestLogger;
  AppExHandler: THeadlessAppExceptionHandler;
begin
  {$IFDEF DEBUG}
  ReportMemoryLeaksOnShutdown := FindCmdLineSwitch('leak-dialog', ['-', '/'], True);
  {$ENDIF}
  AppExHandler := THeadlessAppExceptionHandler.Create;
  Application.OnException := AppExHandler.OnAppException;
  try
    try
      {$IFDEF TESTINSIGHT}
      TestInsight.DUnitX.RunRegisteredTests;
      Exit;
      {$ENDIF}
      TDUnitX.CheckCommandLine;
      Runner := TDUnitX.CreateRunner;
      Runner.FailsOnNoAsserts := True;

      Logger := TDUnitXConsoleLogger.Create(True);
      Runner.AddLogger(Logger);

      NUnitLogger := TDUnitXXMLNUnitFileLogger.Create(TDUnitX.Options.XMLOutputFile);
      Runner.AddLogger(NUnitLogger);

      Results := Runner.Execute;
      if not Results.AllPassed then
        System.ExitCode := 1;
    except
      on E: Exception do
      begin
        System.Writeln(E.ClassName, ': ', E.Message);
        System.ExitCode := 1;
      end;
    end;
  finally
    Application.OnException := nil;
    AppExHandler.Free;
  end;
end.
