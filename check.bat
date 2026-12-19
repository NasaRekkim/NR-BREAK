@echo off
chcp 65001 > nul
cd /d "%~dp0"

echo [INFO] Running DPI bypass and connectivity check...
if not exist "logs" mkdir logs

powershell -NoProfile -ExecutionPolicy Bypass -File "scripts\test-strategies.ps1" -LogFile "logs\check.log"

echo.
if /i "%~1" neq "--nopause" pause
