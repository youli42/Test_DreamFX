@echo off
setlocal
pwsh.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0PackageFurDemo.ps1" -Lite %*
set "status=%errorlevel%"
if not "%status%"=="0" echo Packaging failed. Check the log above and make sure PowerShell 7 is installed.
pause
exit /b %status%
