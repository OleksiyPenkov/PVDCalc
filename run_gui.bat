@echo off
setlocal
set "OUTDIR=%~dp0out\bin\Win64\Release"
set "EXE=%OUTDIR%\PVDCalc.exe"
if not exist "%EXE%" (
  if "%RSVARS%"=="" set "RSVARS=C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\rsvars.bat"
  if not exist "%RSVARS%" (
    echo rsvars.bat not found: "%RSVARS%"
    exit /b 1
  )
  call "%RSVARS%"
  if errorlevel 1 exit /b %errorlevel%
  msbuild "%~dp0PVDCalc.dproj" /t:Build /p:Config=Release /p:Platform=Win64 /nologo /v:minimal
  if errorlevel 1 exit /b %errorlevel%
)
if exist "%~dp0data" (
  xcopy "%~dp0data" "%OUTDIR%\data" /E /I /Y /Q >nul
  if errorlevel 1 exit /b %errorlevel%
)
if exist "%~dp0Help" (
  xcopy "%~dp0Help" "%OUTDIR%\Help" /E /I /Y /Q >nul
  if errorlevel 1 exit /b %errorlevel%
)
start "" "%EXE%" %*
