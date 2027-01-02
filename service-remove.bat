@echo off
chcp 65001 > nul
net session >nul 2>&1
if errorlevel 1 (
    echo [INFO] Запрос прав администратора...
    powershell -NoProfile -Command "Start-Process cmd -ArgumentList '/c `\"%~f0`\" %*' -Verb RunAs"
    exit /b
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\process-identity.ps1" -Root "%~dp0." -Action RemoveService
if errorlevel 1 (
    echo [ERROR] Service cleanup failed.
    pause
    exit /b 1
)
echo [INFO] Service removed; shared WinDivert may have been retained.
pause
