@echo off
chcp 65001 > nul
cd /d "%~dp0"

echo ==============================================================================
echo    NR-BREAK - Бесплатный шлюз (Tor + Snowflake SOCKS5 127.0.0.1:9050)
echo ==============================================================================
echo.

powershell -NoProfile -ExecutionPolicy Bypass -File "scripts\gateway.ps1" %*

echo.
if /i "%~1" neq "--nopause" pause
