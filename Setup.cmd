@echo off
setlocal
set "PS=pwsh.exe"
if exist "%~dp0runtime\pwsh.exe" set "PS=%~dp0runtime\pwsh.exe"
"%PS%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0setup.ps1"
if errorlevel 1 echo Setup failed. Check the messages above and README.md.
pause
