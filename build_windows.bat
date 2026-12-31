@echo off
rem ============================================================
rem VoxKey Windows build script
rem
rem Why needed:
rem   Flutter shader compilation (impellerc) fails when the project
rem   path contains non-ASCII characters (ShaderCompilerException).
rem   This script maps a temporary ASCII drive letter with subst,
rem   builds there, then releases the mapping.
rem
rem Usage:
rem   build_windows.bat            -> Debug build
rem   build_windows.bat release    -> Release build
rem
rem Prerequisite: flutter on PATH, Visual Studio 2022 with the
rem   "Desktop development with C++" workload installed.
rem
rem NOTE: keep this file pure ASCII. cmd.exe parses .bat in the OEM
rem   code page, so UTF-8 comments corrupt the script.
rem ============================================================
setlocal

set "PROJ=%~dp0"
if "%PROJ:~-1%"=="\" set "PROJ=%PROJ:~0,-1%"

set "DRIVE=V:"

if exist "%DRIVE%\" (
  echo [VoxKey] Virtual drive %DRIVE% already in use. Release it or change DRIVE in this script.
  exit /b 1
)

for %%I in ("%PROJ%") do set "NAME=%%~nxI"
for %%I in ("%PROJ%\..") do set "PARENT=%%~fI"

echo [VoxKey] Project: %PROJ%
echo [VoxKey] Mapping : %DRIVE% -^> %PARENT%

subst %DRIVE% "%PARENT%"
if errorlevel 1 (
  echo [VoxKey] subst failed.
  exit /b 1
)

pushd "%DRIVE%\%NAME%"

if /i "%~1"=="release" (
  echo [VoxKey] Building Release ...
  call flutter build windows --release
) else (
  echo [VoxKey] Building Debug ...
  call flutter build windows --debug
)
set "CODE=%ERRORLEVEL%"

popd
subst %DRIVE% /d

echo.
if "%CODE%"=="0" (
  echo [VoxKey] Build succeeded.
  echo           Output: %PROJ%\build\windows\x64\runner\
) else (
  echo [VoxKey] Build failed, exit code %CODE%.
)
exit /b %CODE%
