@echo off
setlocal
if not defined RSVARS set "RSVARS=C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\rsvars.bat"
if not exist "%RSVARS%" (
  echo rsvars.bat not found: "%RSVARS%"
  exit /b 1
)
call "%RSVARS%"
if errorlevel 1 exit /b %errorlevel%
msbuild "%~dp0..\PVDCalc.dproj" /t:Build /p:Config=Debug /p:Platform=Win64 /nologo /v:minimal
if errorlevel 1 exit /b %errorlevel%
msbuild "%~dp0..\PVDCalcCLI.dproj" /t:Build /p:Config=Debug /p:Platform=Win64 /nologo /v:minimal
if errorlevel 1 exit /b %errorlevel%
msbuild "%~dp0..\PVDCalcMCP.dproj" /t:Build /p:Config=Debug /p:Platform=Win64 /nologo /v:minimal
if errorlevel 1 exit /b %errorlevel%
msbuild "%~dp0PVDCalcTests.dproj" /t:Build /p:Config=Debug /p:Platform=Win64 /nologo /v:minimal
if errorlevel 1 exit /b %errorlevel%
if exist "%~dp0..\data" (
  xcopy "%~dp0..\data" "%~dp0..\out\bin\Win64\Debug\data" /E /I /Y /Q >nul
  if errorlevel 1 exit /b %errorlevel%
)
if exist "%~dp0..\Help" (
  xcopy "%~dp0..\Help" "%~dp0..\out\bin\Win64\Debug\Help" /E /I /Y /Q >nul
  if errorlevel 1 exit /b %errorlevel%
)
if "%~1"=="" (
  "%~dp0..\out\bin\Win64\Debug\PVDCalcTests.exe" -exit:Continue --exclude:Benchmark
) else (
  "%~dp0..\out\bin\Win64\Debug\PVDCalcTests.exe" -exit:Continue --run:%1
)
exit /b %errorlevel%
