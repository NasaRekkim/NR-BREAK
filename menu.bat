@echo off
chcp 65001 > nul
setlocal EnableDelayedExpansion
cd /d "%~dp0"

:: Проверка прав администратора и авто-повышение (UAC)
net session >nul 2>&1
if errorlevel 1 (
    echo [INFO] Запрос прав администратора...
    powershell -NoProfile -Command "Start-Process cmd -ArgumentList '/c `\"%~f0`\"' -Verb RunAs"
    exit /b
)

:MENU_LOOP
cls
set "APP_VER=unknown"
if exist "VERSION" (
    set /p APP_VER=<VERSION
)

:: Определение статуса службы
set "SVC_STATUS=НЕ УСТАНОВЛЕНА"
sc query "win-dpi-bypass" >nul 2>&1
if not errorlevel 1 (
    sc query "win-dpi-bypass" | find /i "RUNNING" >nul 2>&1
    if not errorlevel 1 (
        set "SVC_STATUS=РАБОТАЕТ (Автозапуск)"
    ) else (
        set "SVC_STATUS=ОСТАНОВЛЕНА"
    )
)

:: Определение статуса процесса winws2
set "PROC_STATUS=НЕ АКТИВЕН"
tasklist /fi "imagename eq winws2.exe" 2>nul | find /i "winws2.exe" >nul 2>&1
if not errorlevel 1 (
    set "PROC_STATUS=АКТИВЕН"
)

:: Подсчет автоматически добавленных доменов
set "AUTO_COUNT=0"
if exist "lists\domains-auto.txt" (
    for /f %%a in ('find /c /v "" ^< "lists\domains-auto.txt"') do set "AUTO_COUNT=%%a"
)

echo ==============================================================================
echo    NR-BREAK [%APP_VER%] - Панель управления (by NasaRekkim)
echo ==============================================================================
echo   Служба Windows:  !SVC_STATUS!
echo   Процесс ядра:    !PROC_STATUS!
echo   Авто-доменов:    !AUTO_COUNT! обнаружено и разблокировано
echo ==============================================================================
echo.
echo   [1] Запустить обход в окне (Smart Multi-ISP режим)
echo   [2] Запустить с полной отладкой (Debug-режим в logs\winws2.log)
echo.
echo   [3] Установить и запустить постоянную службу Windows
echo   [4] Остановить и удалить службу Windows
echo.
echo   [5] Проверить доступность сайтов (YouTube, Discord, Spotify, Игры)
echo   [6] Собрать архив логов на Рабочий стол (Диагностика)
echo   [7] Проверить и установить обновление (с GitHub)
echo   [8] Открыть папку со списками сайтов (lists\)
echo   [9] Бесплатный шлюз (Tor + Snowflake SOCKS5 127.0.0.1:9050)
echo.
echo   [0] Выход
echo ==============================================================================
set /p "CHOICE=Выберите действие [0-9]: "

if "%CHOICE%"=="1" (
    cls
    echo [INFO] Запуск run-smart.bat...
    call "run-smart.bat"
    goto MENU_LOOP
)
if "%CHOICE%"=="2" (
    cls
    echo [INFO] Запуск run-debug.bat...
    call "run-debug.bat"
    goto MENU_LOOP
)
if "%CHOICE%"=="3" (
    cls
    echo [INFO] Установка службы win-dpi-bypass...
    call "service-install.bat" --nopause
    echo.
    echo [OK] Нажмите любую клавишу для возврата в меню...
    pause >nul
    goto MENU_LOOP
)
if "%CHOICE%"=="4" (
    cls
    echo [INFO] Удаление службы win-dpi-bypass...
    call "service-remove.bat"
    echo.
    echo [OK] Нажмите любую клавишу для возврата в меню...
    pause >nul
    goto MENU_LOOP
)
if "%CHOICE%"=="5" (
    cls
    call "check.bat" --nopause
    echo.
    echo [OK] Нажмите любую клавишу для возврата в меню...
    pause >nul
    goto MENU_LOOP
)
if "%CHOICE%"=="6" (
    cls
    call "collect-logs.bat"
    echo.
    echo [OK] Нажмите любую клавишу для возврата в меню...
    pause >nul
    goto MENU_LOOP
)
if "%CHOICE%"=="7" (
    cls
    call "update.bat"
    echo.
    echo [OK] Нажмите любую клавишу для возврата в меню...
    pause >nul
    goto MENU_LOOP
)
if "%CHOICE%"=="8" (
    explorer "lists"
    goto MENU_LOOP
)
if "%CHOICE%"=="9" (
    cls
    call "gateway.bat" --nopause
    echo.
    echo [OK] Нажмите любую клавишу для возврата в меню...
    pause >nul
    goto MENU_LOOP
)
if "%CHOICE%"=="0" (
    exit /b 0
)

echo [!] Неверный выбор, попробуйте снова.
timeout /t 1 >nul
goto MENU_LOOP
