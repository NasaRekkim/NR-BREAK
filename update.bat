@echo off
chcp 65001 > nul
cd /d "%~dp0"

net session >nul 2>&1
if errorlevel 1 (
    echo [INFO] Запрос прав администратора...
    powershell -NoProfile -Command "Start-Process cmd -ArgumentList '/c `\"%~f0`\" %*' -Verb RunAs"
    exit /b
)

powershell -NoProfile -ExecutionPolicy Bypass -File "scripts\update.ps1"
if errorlevel 1 (
    echo [ERROR] Update failed.
    pause
    exit /b 1
)

echo [OK] Update finished.
pause
