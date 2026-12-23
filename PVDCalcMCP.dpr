program PVDCalcMCP;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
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
  PVDCalc.McpServer in 'src\mcp\PVDCalc.McpServer.pas',
  PVDCalc.McpJobs in 'src\mcp\PVDCalc.McpJobs.pas',
  PVDCalc.McpTools in 'src\mcp\PVDCalc.McpTools.pas';

{$R *.res}

begin
  {$IFDEF DEBUG}
  ReportMemoryLeaksOnShutdown := True;
  {$ENDIF}
  try
    PVDCalc.McpServer.RunServer;
  except
    on E: Exception do
    begin
      WriteLn(ErrOutput, 'Fatal: ' + E.Message);
      Flush(ErrOutput);
      ExitCode := 1;
    end;
  end;
end.
