@echo off
chcp 65001 > nul
net session >nul 2>&1
if errorlevel 1 (
    echo [INFO] Запрос прав администратора...
    powershell -NoProfile -Command "Start-Process cmd -ArgumentList '/c `\"%~f0`\" %*' -Verb RunAs"
    exit /b
)

sc stop "win-dpi-bypass"
sc delete "win-dpi-bypass"
sc stop "WinDivert" >nul 2>&1
sc delete "WinDivert" >nul 2>&1
echo [INFO] Service removed.
pause
