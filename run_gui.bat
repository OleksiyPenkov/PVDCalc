@echo off
setlocal
set "EXE=%~dp0out\bin\PVDCalc.exe"
if not exist "%EXE%" (
  call "C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\rsvars.bat"
  msbuild "%~dp0PVDCalc.dproj" /t:Build /p:Config=Release /p:Platform=Win64 /nologo /v:minimal
  if errorlevel 1 exit /b %errorlevel%
  if exist "%~dp0data" (
    xcopy "%~dp0data" "%~dp0out\bin\data" /E /I /Y /Q >nul
    if errorlevel 1 exit /b %errorlevel%
  )
  if exist "%~dp0Help" (
    xcopy "%~dp0Help" "%~dp0out\bin\Help" /E /I /Y /Q >nul
    if errorlevel 1 exit /b %errorlevel%
  )
)
start "" "%EXE%" %*
