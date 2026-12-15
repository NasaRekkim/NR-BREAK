@echo off
chcp 65001 > nul
cd /d "%~dp0"

if not exist "bin\win\winws2.exe" (
    echo [ERROR] bin\win\winws2.exe not found!
    pause
    exit /b 1
)

net session >nul 2>&1
if errorlevel 1 (
    echo [INFO] Запрос прав администратора...
    powershell -NoProfile -Command "Start-Process cmd -ArgumentList '/c `\"%~f0`\" %*' -Verb RunAs"
    exit /b
)

sc stop "win-dpi-bypass" >nul 2>&1
taskkill /F /IM winws2.exe >nul 2>&1
sc stop "WinDivert" >nul 2>&1
timeout /t 1 /nobreak >nul

powershell -NoProfile -ExecutionPolicy Bypass -File "scripts\install-service.ps1" -ConfOnly
if errorlevel 1 (
    echo [ERROR] Profile validation failed!
    pause
    exit /b 1
)

echo [INFO] Starting winws2 in debug mode (logs\winws2.log, logs\hostlist-auto.log)...
"bin\win\winws2.exe" --debug=@logs\winws2.log @winws2.conf
