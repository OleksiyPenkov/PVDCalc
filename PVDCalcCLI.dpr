program PVDCalcCLI;

{$APPTYPE CONSOLE}

uses
  Winapi.Windows,
  System.SysUtils,
  System.Classes,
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
  PVDCalc.CliRunner in 'src\cli\PVDCalc.CliRunner.pas';

{$R *.res}

procedure FlushStreamToHandle(AMem: TMemoryStream; AStdHandleId: DWORD);
var
  H: THandle;
  Ptr: PByte;
  Remaining, Written: DWORD;
begin
  if AMem.Size <= 0 then
    Exit;
  H := GetStdHandle(AStdHandleId);
  if (H = 0) or (H = INVALID_HANDLE_VALUE) then
    Exit;
  try
    Ptr := AMem.Memory;
    Remaining := DWORD(AMem.Size);
    while Remaining > 0 do
    begin
      Written := 0;
      if (not WriteFile(H, Ptr^, Remaining, Written, nil)) or (Written = 0) then
        Break;
      Inc(Ptr, Written);
      Dec(Remaining, Written);
    end;
  except
    on Exception do ;
  end;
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
    FlushStreamToHandle(OutMem, STD_OUTPUT_HANDLE);
    FlushStreamToHandle(ErrMem, STD_ERROR_HANDLE);
  finally
    ErrMem.Free;
    OutMem.Free;
  end;
end.
