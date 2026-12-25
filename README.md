# NR-BREAK

Локальный обход DPI для Windows (`winws2` + Lua) и роутеров Keenetic (`nfqws2` / Entware) с интерфейсом на Tauri.

[![Release](https://img.shields.io/github/v/release/NasaRekkim/NR-BREAK?style=flat-square)](https://github.com/NasaRekkim/NR-BREAK/releases/latest)
[![License: MIT](https://img.shields.io/badge/license-MIT-grey?style=flat-square)](LICENSE)

<img src="docs/preview.png" alt="NR-BREAK" width="300" />

## Что умеет

- Обходит DPI для YouTube, Discord, Twitch, Steam, Hunt: Showdown (CryCloud TCP `61088`), X, Rutracker, Hugging Face и др. через `winws2` (`zapret2 v1.0.9`) и Lua-оркестратор `circular` (при сбое стратегии переключается на следующую без перезапуска службы).
- Игровые TCP/UDP-порты матчей (PUBG `7000–8999`, Source/CS2 `27015`, Aion `7777`) не фильтруются; по UDP перехватываются только `443` (QUIC) и `19294–19344, 50000–65535` (с фильтром `--filter-l7=discord,stun` для голоса Discord).
- Голос Discord использует 1200-байтный QUIC Initial фейк без обрезки по числу пакетов (`discord_ip_discovery,stun`) и отдельный профиль для `discord.media` (`2053,2083,2087,2096,8443`).
- Опциональный шлюз `Tor + Snowflake` (`127.0.0.1:9050`) для Telegram — по умолчанию выключен, при первом включении скачивает `Tor Expert Bundle 16.0.4` и проверяет его SHA256.
- Экспериментальный опциональный подбор бесплатного не-Tor SOCKS5-прокси для десктопного Spotify (`scripts/spotify-proxy.ps1`) — выключен по умолчанию, запускается только по явному согласию пользователя.
- Устанавливается в `C:\Program Files\NR-BREAK` с правами доступа для службы `LocalSystem` и поддержкой путей с пробелами/кириллицей.

## Установка (Windows)

1. Включите DoH (Secure DNS) в браузере или параметрах сети Windows (`1.1.1.1` или `8.8.8.8`).
2. Скачайте установщик `NR-BREAK_x.x.x_x64-setup.exe` или portable `.zip` из [Releases](https://github.com/NasaRekkim/NR-BREAK/releases/latest) (хэши всех файлов публикуются в `SHA256SUMS.txt`).
3. Запустите `NR-BREAK.exe` (приложение запросит права администратора) и нажмите «ПОДКЛЮЧИТЬ». При закрытии окна приложение сворачивается в трей.

> **SmartScreen и антивирус:** бинарники `NR-BREAK.exe` и `Setup.exe` не имеют коммерческой цифровой подписи, поэтому Windows SmartScreen может показать предупреждение при первом запуске. Драйвер `bin\win\WinDivert64.sys` (`basil00/Divert` 2.2.2) антивирусы часто помечают как `RiskTool.WinDivert` — при ложном срабатывании добавьте каталог установки в исключения.

Для Telegram включите тумблер «Шлюз (127.0.0.1:9050)», дождитесь зелёного индикатора и укажите в настройках прокси Telegram: `SOCKS5`, `127.0.0.1`, порт `9050`.

## Безопасность и происхождение файлов

- `NR-BREAK.exe` и `Setup.exe` собираются в [GitHub Actions](.github/workflows/release.yml) из открытого кода в этом репозитории с публикацией `SHA256SUMS.txt` и build provenance attestation.
- `winws2.exe`, `nfqws2`, `WinDivert` и `cygwin1.dll` — официальные upstream-бинарники; их версии, лицензии и SHA256 указаны в [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
- Проект не аффилирован с Discord, Spotify, Telegram, YouTube, Valve или другими сторонними сервисами.

## Пользовательские списки и скрипты

Свои домены добавляйте в `lists/user-bypass.txt` или `lists/user-exclude.txt` (по одному на строку) — они сохраняются при обновлении и переустановке.

Консольные скрипты (в portable-архиве):
- `menu.bat` — консольное меню
- `service-install.bat` / `service-remove.bat` — установка и удаление службы
- `run-smart.bat` / `run-debug.bat` — запуск в окне без службы из общего профиля `config/profile.args`
- `check.bat` — проверка доступности 12 сервисов
- `gateway.bat` — управление шлюзом `127.0.0.1:9050`
- `scripts/spotify-proxy.ps1` — подбор прокси для Spotify (`-CustomProxy host:port` для своего доверенного прокси, `-Disable` для восстановления исходных настроек)
- `collect-logs.bat` — сбор логов в zip на Рабочий стол (логи Discord исключены по умолчанию; добавьте `-IncludeDiscord` при необходимости)
- `update.bat` — проверяемое обновление по `SHA256SUMS.txt` с автоматическим откатом при ошибке
- `scripts/benchmark.ps1` — воспроизводимый полевой замер HTTP/TLS и ресурсов `winws2` (методика в [docs/BENCHMARKS.md](docs/BENCHMARKS.md))
- Архитектура платформы `v2.0` и матрица поддержки платформ описаны в [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)

## Keenetic (OPKG / Entware)

Для роутеров выпускается отдельный архив `NR-BREAK-v*-keenetic.tar.gz` (требуется OPKG и «Модули ядра Netfilter» / `NFQUEUE`). Конфигурация генерируется из общего `config/profile.args`, управление процессом идёт по PID-файлу `/var/run/nr-break-nfqws2.pid`, а перехват работает по **IPv4 (`iptables`)** — поддержка IPv6 (`ip6tables`) на Keenetic пока не заявляется. Обновление роутера (`keenetic/update.sh`) скачивает релизный `-keenetic.tar.gz`, проверяет `SHA256SUMS.txt` до остановки и откатывается при ошибке.

```sh
chmod +x /opt/tmp/NR-BREAK/keenetic/install.sh
/opt/tmp/NR-BREAK/keenetic/install.sh
```

Если обход работает на роутере, на ПК в той же сети его нужно выключить.

## Частые проблемы

- **`0x8032000a` (`FWP_E_IN_USE`)** — драйвер WinDivert занят другим обходом, VPN или античитом (EasyAntiCheat, Vanguard). Закройте игру/другой обход или перезагрузите ПК.
- **Нет интернета после закрытия стороннего VPN** — в Windows мог остаться включённый системный прокси:
  ```powershell
  Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' -Name ProxyEnable -Value 0
  ```

## Поддержать

- **Карты РФ / СБП (CloudTips):** https://pay.cloudtips.ru/p/6be13391
- **TON / USDT (TON):** `UQAu84nD8AagV4cDTcbMp484xiIAv_vCkYdD6Nrogavplhad`
- **USDT (TRC-20):** `TXRraCBGC7N1kyggL9DA5h2h15Ei2hpZfA`
