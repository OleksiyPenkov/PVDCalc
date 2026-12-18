program PVDCalcCLI;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  System.Classes,
  PVDCalc.Types in 'src\core\PVDCalc.Types.pas',
  PVDCalc.Materials in 'src\core\PVDCalc.Materials.pas',
  PVDCalc.BergReactive in 'src\core\PVDCalc.BergReactive.pas',
  PVDCalc.TargetBCA in 'src\core\PVDCalc.TargetBCA.pas',
  PVDCalc.ScatteringZBL in 'src\core\PVDCalc.ScatteringZBL.pas',
  PVDCalc.Geometry in 'src\core\PVDCalc.Geometry.pas',
  PVDCalc.TransportMC in 'src\core\PVDCalc.TransportMC.pas',
  PVDCalc.GpuTransport in 'src\core\PVDCalc.GpuTransport.pas',
  PVDCalc.SheathBipolar in 'src\core\PVDCalc.SheathBipolar.pas',
  PVDCalc.ProjectIO in 'src\core\PVDCalc.ProjectIO.pas',
  PVDCalc.AdsTelemetry in 'src\core\PVDCalc.AdsTelemetry.pas',
  PVDCalc.LFPSO in 'src\core\PVDCalc.LFPSO.pas',
  PVDCalc.LammpsExport in 'src\core\PVDCalc.LammpsExport.pas',
  PVDCalc.CliRunner in 'src\cli\PVDCalc.CliRunner.pas';

procedure FlushStreamToText(AMem: TMemoryStream; var ADest: TextFile);
var
  Bytes: TBytes;
begin
  if AMem.Size <= 0 then
    Exit;
  SetLength(Bytes, AMem.Size);
  AMem.Position := 0;
  AMem.ReadBuffer(Bytes[0], AMem.Size);
  Write(ADest, TEncoding.UTF8.GetString(Bytes));
end;

var
  Args: TArray<string>;
  OutMem, ErrMem: TMemoryStream;
  I: Integer;
begin
  {$IFDEF DEBUG}
  ReportMemoryLeaksOnShutdown := True;
  {$ENDIF}
  SetLength(Args, ParamCount);
  for I := 1 to ParamCount do
    Args[I - 1] := ParamStr(I);

  OutMem := TMemoryStream.Create;
  ErrMem := TMemoryStream.Create;
  try
    ExitCode := RunCli(Args, OutMem, ErrMem);
    FlushStreamToText(OutMem, Output);
    FlushStreamToText(ErrMem, ErrOutput);
  finally
    ErrMem.Free;
    OutMem.Free;
  end;
end.
