@echo off
setlocal
set "PS=pwsh.exe"
if exist "%~dp0runtime\pwsh.exe" set "PS=%~dp0runtime\pwsh.exe"
if not exist "%~dp0config.local.json" (
    echo Please run Setup.cmd first.
    pause
    exit /b 1
)
"%PS%" -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0screen.ps1"
if errorlevel 1 pause
