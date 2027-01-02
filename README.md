# NR-BREAK

[English documentation](README.en.md)

Локальная платформа управления обходом DPI для Windows (`winws2` + Lua) и роутеров Keenetic (`nfqws2` / Entware) на базе `zapret2 v1.0.9` с интерфейсом на Tauri.

[![Release](https://img.shields.io/github/v/release/NasaRekkim/NR-BREAK?style=flat-square)](https://github.com/NasaRekkim/NR-BREAK/releases/latest)
[![License: MIT](https://img.shields.io/badge/license-MIT-grey?style=flat-square)](LICENSE)

<img src="docs/preview.png" alt="NR-BREAK" width="300" />

## Что умеет

**Стабильное ядро:**
- Обходит DPI для YouTube, Discord, Twitch, Steam, Hunt: Showdown (CryCloud TCP `61088`), X, Rutracker, Hugging Face, Speedtest и др. через `winws2` (`zapret2 v1.0.9`) и Lua-оркестратор `circular` (при сбое стратегии переключается на следующую без перезапуска службы).
- Игровые TCP/UDP-порты матчей (PUBG `7000–8999`, Source/CS2 `27015`, Aion `7777`, Hunt `UDP 20000–20099`) не фильтруются; по UDP перехватываются только `443` (QUIC) и `19294–19344, 50000–65535` с фильтром `--filter-l7=discord,stun` для голоса Discord.
- Голос Discord использует 1200-байтный QUIC Initial фейк (`discord_ip_discovery,stun`) и отдельный профиль для `discord.media` (`2053,2083,2087,2096,8443`).
- Ставится в `C:\Program Files\NR-BREAK` с правами доступа под `LocalSystem`, проверяет конфиг через `winws2 --dry-run`, сохраняет пользовательские списки и обновляется с проверкой `SHA256SUMS.txt` и автоматическим откатом.

**Опциональные и экспериментальные модули (выключены по умолчанию):**
- **Шлюз `Tor + Snowflake` (`127.0.0.1:9050`, опционально):** для Telegram и Geo-IP ограничений; при первом включении скачивает `Tor Expert Bundle 16.0.4`, проверяет SHA-256 архива и восстанавливает бинарные файлы из проверенного архива перед каждым холодным запуском. Загружается только с официальных серверов Tor; при недоступности скачайте официальный архив через доверенное соединение, остановите шлюз и из каталога установки выполните `powershell -NoProfile -File .\scripts\gateway.ps1 -PrepareOnly -LocalBundle 'C:\path\tor-expert-bundle-windows-x86_64-16.0.4.tar.gz'`. Скрипт проверит закреплённый SHA-256 до замены кеша, не запуская Tor. Проверка TLS остаётся включённой.
- **Spotify без VPN (`scripts/spotify-proxy.ps1`, эксперимент):** прописывает доверенный пользовательский (`-CustomProxy host:port`) SOCKS5-прокси в настройки десктопного Spotify, сохраняя резервную копию исходных настроек для восстановления при отключении.

## Быстрая установка (Windows 10/11 x64)

**Предварительно:** установите официальный GitHub CLI (`gh`) и выполните `gh auth login`. Автоматическая установка и обновление проверяют аттестацию самого дистрибутива по репозиторию, сборочному процессу и тегу. При ошибке проверка завершает операцию до исполнения файла. Для ручной установки предварительно проверьте происхождение файла через [руководство GitHub CLI](https://cli.github.com/manual/gh_attestation_verify).

Откройте **PowerShell** и выполните:

```powershell
irm https://raw.githubusercontent.com/NasaRekkim/NR-BREAK/main/scripts/install.ps1 -OutFile "$env:TEMP\nr-break-install.ps1"; powershell -NoProfile -ExecutionPolicy Bypass -File "$env:TEMP\nr-break-install.ps1"
```

Что делает открытый скрипт [scripts/install.ps1](scripts/install.ps1):
1. Запрашивает права администратора (UAC).
2. Оставляет DNS без изменений по умолчанию. Настройка DNS/DoH доступна по явному согласию или флагу `-ConfigureDoH` после успешной установки.
3. Скачивает последний установщик `NR-BREAK_*_x64-setup.exe` и `SHA256SUMS.txt` из GitHub Releases и **проверяет SHA-256 до запуска**.
4. Не меняет параметры Windows Defender; устаревший флаг `-AddDefenderExclusion` игнорируется.
5. Устанавливает `NR-BREAK` в `C:\Program Files\NR-BREAK` (сохраняя ваши `user-*.txt`), запускает службу `win-dpi-bypass` и открывает приложение.

Для полностью тихой установки без вопросов (без изменения DNS и Defender):
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$env:TEMP\nr-break-install.ps1" -Silent
```

## Ручная установка (Windows 10/11 x64)

1. **Включите DoH (DNS over HTTPS) в Windows** (*Параметры → Сеть и Интернет → Ethernet/Wi-Fi → DNS → Вручную → `8.8.8.8` или `1.1.1.1` / `9.9.9.9`, шифрование «Только зашифрованный DNS»*). Настройка именно в Windows важна для Discord, Steam и игр — одного браузерного DoH для них недостаточно.
2. **Скачайте релиз** из [Releases](https://github.com/NasaRekkim/NR-BREAK/releases/latest):
   - `NR-BREAK_x.x.x_x64-setup.exe` — рекомендуется: ставит в `C:\Program Files\NR-BREAK` с ярлыком в меню «Пуск», ACL под `LocalSystem` и сохранением `user-*.txt` при обновлениях;
   - `NR-BREAK-vx.x.x-portable.zip` — запуск из произвольной папки без установки (обновляется через `update.bat` с проверкой `SHA256SUMS.txt` и откатом).

   Хэши всех файлов публикуются в `SHA256SUMS.txt` (проверка в PowerShell: `Get-FileHash .\NR-BREAK_*.exe -Algorithm SHA256`).
3. **Запустите NR-BREAK** из меню «Пуск» (или `NR-BREAK.exe` в portable), подтвердите запрос UAC и нажмите **«ПОДКЛЮЧИТЬ»**. Если в системе запущен другой обход или VPN-служба, программа предупредит и предложит остановить их. При закрытии окно сворачивается в трей, а служба остаётся работать в фоне.

> **SmartScreen и антивирус:** приложение и установщик пока не имеют Authenticode-подписи. Не отключайте средства защиты и не добавляйте исключения; при предупреждении остановите установку, проверьте происхождение файла и обратитесь к сопровождающему.

### Telegram (опциональный шлюз)

Включите тумблер **«Шлюз (127.0.0.1:9050)»**. При первом включении (или после перехода со старого кеша) скачается `Tor Expert Bundle 16.0.4` (с проверкой SHA-256; архив сохраняется для последующих проверок), и за 30–60 секунд построится цепь Snowflake (индикатор сменится с жёлтого на зелёный; отдельная проверка внешнего IP выполняется только по кнопке **`IP`**).  
В Telegram откройте *Продвинутые настройки → Тип соединения → Использовать собственный прокси → `SOCKS5`*, сервер `127.0.0.1`, порт `9050`.

## Безопасность, архитектура и бенчмарки

- `NR-BREAK.exe` и `NR-BREAK_*_x64-setup.exe` собираются в [GitHub Actions](.github/workflows/release.yml) с зафиксированными lock-файлами (`Cargo.lock`, `package-lock.json`), `SHA256SUMS.txt` и build provenance attestation.
- `winws2.exe`, `nfqws2`, `WinDivert` и `cygwin1.dll` — официальные upstream-бинарники; их точные версии, коммиты, лицензии и SHA-256 указаны в [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) и проверяются в [CI](.github/workflows/ci.yml).
- Архитектура платформы `v2.0` (`EngineAdapter` / `Zapret2Adapter`) и матрица поддержки платформ: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).
- Методика честных полевых замеров и сравнений: [docs/BENCHMARKS.md](docs/BENCHMARKS.md).
- История изменений: [CHANGELOG.md](CHANGELOG.md) · Политика безопасности: [SECURITY.md](SECURITY.md).
- Проект не аффилирован с Discord, Spotify, Telegram, YouTube, Valve, Crytek или другими сторонними сервисами.

## Пользовательские списки и скрипты

Свои домены добавляйте в `lists/user-bypass.txt` или `lists/user-exclude.txt` (по одному на строку) — они сохраняются при обновлении и переустановке.

Консольные утилиты и скрипты:
- `menu.bat` — консольное меню управления
- `service-install.bat` / `service-remove.bat` — установка и удаление службы `win-dpi-bypass`
- `run-smart.bat` / `run-debug.bat` — запуск `winws2` в окне без службы из общего профиля `config/profile.args`
- `check.bat` — быстрая проверка HTTP/TLS-доступности сервисов
- `gateway.bat` — управление шлюзом `127.0.0.1:9050`
- `update.bat` — транзакционное обновление по `SHA256SUMS.txt` с автоматическим откатом (`-Force` для принудительной переустановки)
- `collect-logs.bat` — сбор локального ZIP-архива диагностики на Рабочий стол (логи Discord исключены по умолчанию; добавьте `-IncludeDiscord` при необходимости; пути профиля маскируются)
- `scripts/spotify-proxy.ps1` — прокси для Spotify (`-CustomProxy host:port` для доверенного прокси, `-Disable` для восстановления исходных настроек)
- `scripts/benchmark.ps1` — воспроизводимый замер HTTP/TLS-отклика и ресурсов `winws2` (сохраняет JSON + Markdown в `logs\`)
- `scripts/install.ps1` — автоматический онлайн-установщик с проверкой `SHA256SUMS.txt`

## Keenetic (OPKG / Entware)

Для роутеров выпускается отдельный архив `NR-BREAK-v*-keenetic.tar.gz` (требуется OPKG и «Модули ядра Netfilter» / `NFQUEUE`, архитектуры `arm64` и `mipsel`). Конфигурация генерируется из общего `config/profile.args`, управление процессом идёт по PID-файлу `/var/run/nr-break-nfqws2.pid`, перехват работает по **IPv4 (`iptables`)** — поддержка IPv6 (`ip6tables`) на Keenetic пока не заявляется.

Установка:
```sh
chmod +x /opt/tmp/NR-BREAK/keenetic/install.sh
/opt/tmp/NR-BREAK/keenetic/install.sh
```

Обновление v2.1 и новее использует локальный архив, проверенный на доверенном компьютере через GitHub attestation. После проверки получите SHA-256 самого файла, перенесите архив на роутер и укажите полученный хэш. Автоматическое скачивание по неподписанному файлу контрольных сумм отключено.

```sh
/opt/dpi-bypass/update.sh --local /opt/tmp/NR-BREAK-v2.1.0-keenetic.tar.gz --sha256 YOUR_VERIFIED_SHA256
```

Добавьте `--verify-only`, чтобы проверить файл без изменения системы. Перед установкой и обновлением см. [проверку релиза и аппаратные ограничения](docs/RELEASE_VALIDATION.md).

Если обход работает на роутере, на ПК в той же сети его нужно выключить.

## Частые проблемы

- **`0x8032000a` (`FWP_E_IN_USE`)** — драйвер WinDivert занят другим обходом, VPN или античитом (EasyAntiCheat, Vanguard). Закройте конфликтующее ПО или перезагрузите ПК.
- **Нет интернета после закрытия стороннего VPN** — в Windows мог остаться включённый системный прокси:
  ```powershell
  Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' -Name ProxyEnable -Value 0
  ```
- **Ошибка `0x30001` в Hunt: Showdown** — убедитесь, что в Windows включён DoH (не только в браузере), а `win-dpi-bypass` запущен (`v1.4+` включает домены CryCloud и TCP `61088`).
- **Шлюз Tor долго подключается** — первый холодный старт через Snowflake занимает 30–60 секунд; проверьте лог `_cache\tor\tor.log` и статус кнопкой `IP`.

## Поддержать

- **Карты РФ / СБП (CloudTips):** https://pay.cloudtips.ru/p/6be13391
- **TON / USDT (TON):** `UQAu84nD8AagV4cDTcbMp484xiIAv_vCkYdD6Nrogavplhad`
- **USDT (TRC-20):** `TXRraCBGC7N1kyggL9DA5h2h15Ei2hpZfA`
