@echo off
rem Shavix diagnostics: starts the app, waits, then opens the log folder.
chcp 65001 >nul
echo Starting Shavix ...
start "" "%~dp0shavix.exe"
echo Waiting 20 seconds ...
timeout /t 20 /nobreak >nul
echo.
tasklist /FI "IMAGENAME eq shavix.exe"
echo.
echo Log folder: %LOCALAPPDATA%\Shavix
echo Please send startup.log, plugins_failed.txt and app.log from this folder.
if exist "%LOCALAPPDATA%\Shavix" explorer "%LOCALAPPDATA%\Shavix"
pause
