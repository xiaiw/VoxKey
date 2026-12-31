@echo off
rem ============================================================
rem  Deploy VoxKey Release build to an ASCII-only path and
rem  refresh the desktop shortcut.
rem
rem  Why: Flutter Windows engine crashes (0xc0000409 in
rem  flutter_windows.dll) when the exe resides in a non-ASCII
rem  path, so the project under a Chinese folder cannot be run
rem  in place. Run this after every "build_windows.bat release".
rem ============================================================
setlocal
set SRC=%~dp0build\windows\x64\runner\Release
set DST=D:\VoxKey

if not exist "%SRC%\voxkey.exe" (
    echo [ERROR] Release build not found: %SRC%\voxkey.exe
    echo         Run "build_windows.bat release" first.
    exit /b 1
)

if not exist "%DST%" mkdir "%DST%"
robocopy "%SRC%" "%DST%" /E /R:1 /W:1 /NFL /NDL /NJH /NJS
if errorlevel 8 (
    echo [ERROR] robocopy failed with code %errorlevel%
    exit /b 1
)

powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ws = New-Object -ComObject WScript.Shell;" ^
  "$p = [Environment]::GetFolderPath('Desktop') + '\VoxKey.lnk';" ^
  "$s = $ws.CreateShortcut($p);" ^
  "$s.TargetPath = 'D:\VoxKey\voxkey.exe';" ^
  "$s.WorkingDirectory = 'D:\VoxKey';" ^
  "$s.IconLocation = 'D:\VoxKey\voxkey.exe,0';" ^
  "$s.Description = 'VoxKey - Per-App Volume Control';" ^
  "$s.Save();" ^
  "Write-Host ('[OK] shortcut refreshed: ' + $p)"

echo [OK] deployed to %DST%
endlocal
