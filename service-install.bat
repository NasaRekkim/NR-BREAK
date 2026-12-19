@echo off
chcp 65001 > nul
cd /d "%~dp0"

if not exist "bin\win\winws2.exe" (
    echo [ERROR] bin\win\winws2.exe not found!
    if /i "%~1" neq "--nopause" pause
    exit /b 1
)

net session >nul 2>&1
if errorlevel 1 (
    echo [INFO] Запрос прав администратора...
    powershell -NoProfile -Command "Start-Process cmd -ArgumentList '/c `\"%~f0`\" %*' -Verb RunAs"
    exit /b
)

powershell -NoProfile -ExecutionPolicy Bypass -File "scripts\install-service.ps1"

if /i "%~1" neq "--nopause" pause
