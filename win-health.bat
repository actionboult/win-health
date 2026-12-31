@echo off
setlocal EnableExtensions

:: win-health Windows launcher (read-only; Admin unlocks SMART SSD wear & event counts)
set "SCRIPT_DIR=%~dp0"
set "PS_SCRIPT=%SCRIPT_DIR%src\Invoke-WinHealth.ps1"

if not exist "%PS_SCRIPT%" (
    echo [ERROR] Could not find "%PS_SCRIPT%".
    pause
    exit /b 1
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%PS_SCRIPT%" %*
if %errorlevel% neq 0 (
    echo.
    echo win-health exited with error code %errorlevel%.
    pause
)
endlocal
