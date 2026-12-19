@echo off
setlocal
call "C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\rsvars.bat"
del /q "%~dp0PVDCalc.res" "%~dp0PVDCalcCLI.res" "%~dp0PVDCalcMCP.res" 2>nul
msbuild "%~dp0PVDCalc.dproj" /t:Build /p:Config=Debug /p:Platform=Win64 /nologo /v:minimal
if errorlevel 1 exit /b %errorlevel%
msbuild "%~dp0PVDCalc.dproj" /t:Build /p:Config=Release /p:Platform=Win64 /nologo /v:minimal
if errorlevel 1 exit /b %errorlevel%
msbuild "%~dp0PVDCalcCLI.dproj" /t:Build /p:Config=Debug /p:Platform=Win64 /nologo /v:minimal
if errorlevel 1 exit /b %errorlevel%
msbuild "%~dp0PVDCalcCLI.dproj" /t:Build /p:Config=Release /p:Platform=Win64 /nologo /v:minimal
if errorlevel 1 exit /b %errorlevel%
msbuild "%~dp0PVDCalcMCP.dproj" /t:Build /p:Config=Debug /p:Platform=Win64 /nologo /v:minimal
if errorlevel 1 exit /b %errorlevel%
msbuild "%~dp0PVDCalcMCP.dproj" /t:Build /p:Config=Release /p:Platform=Win64 /nologo /v:minimal
if errorlevel 1 exit /b %errorlevel%
msbuild "%~dp0tests\PVDCalcTests.dproj" /t:Build /p:Config=Debug /p:Platform=Win64 /nologo /v:minimal
if errorlevel 1 exit /b %errorlevel%
if exist "%~dp0data" (
  xcopy "%~dp0data" "%~dp0out\bin\data" /E /I /Y /Q >nul
  if errorlevel 1 exit /b %errorlevel%
)
if exist "%~dp0Help" (
  xcopy "%~dp0Help" "%~dp0out\bin\Help" /E /I /Y /Q >nul
  if errorlevel 1 exit /b %errorlevel%
)
exit /b 0
