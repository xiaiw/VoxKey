@echo off
set PUB_CACHE=D:\DevTools\pub-cache
set PATH=C:\Windows\System32;C:\Windows;D:\DevTools\flutter\bin;D:\DevTools\flutter\bin\cache\dart-sdk\bin;%PATH%
set APPDATA=%TEMP%\voxtest_appdata
if not exist "%APPDATA%" mkdir "%APPDATA%"
cd /d V:\
call D:\DevTools\flutter\bin\flutter.bat analyze > "%TEMP%\vk_analyze.log" 2>&1
echo ANALYZE_EXIT=%ERRORLEVEL% >> "%TEMP%\vk_analyze.log"
call D:\DevTools\flutter\bin\flutter.bat test > "%TEMP%\vk_test.log" 2>&1
echo TEST_EXIT=%ERRORLEVEL% >> "%TEMP%\vk_test.log"
