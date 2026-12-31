@echo off
chcp 65001 >nul
title VoxKey Build and Deploy
cd /d "%~dp0"

rem Add build tools to PATH explicitly
set "PATH=D:\DevTools\flutter\bin;D:\DevTools\Git\cmd;%PATH%"

echo ============================================
echo   VoxKey - Build Release and Deploy
echo ============================================
echo.
echo [1/2] Building release... please wait about 1-2 minutes.
echo.
call build_windows.bat release
if errorlevel 1 (
    echo.
    echo [FAILED] Build failed. Please send the error above to Marvis.
    echo.
    pause
    exit /b 1
)

echo.
echo [2/2] Deploying to D:\VoxKey ...
call deploy_release.bat

echo.
echo ============================================
echo   DONE
echo   Output: D:\VoxKey\voxkey.exe
echo   Double click voxkey.exe to run.
echo ============================================
echo.
pause
