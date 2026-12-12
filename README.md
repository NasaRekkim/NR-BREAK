# NR-BREAK

Локальный обход DPI для Windows (`winws2` + Lua) и роутеров Keenetic (`nfqws2` / Entware) с простым окном на Tauri, чтобы не возиться с батниками.

[![Release](https://img.shields.io/github/v/release/NasaRekkim/NR-BREAK?style=flat-square)](https://github.com/NasaRekkim/NR-BREAK/releases/latest)
[![License: MIT](https://img.shields.io/badge/license-MIT-grey?style=flat-square)](LICENSE)

<img src="docs/preview.png" alt="NR-BREAK" width="300" />

## Что умеет

- Обходит DPI для YouTube, Discord, Twitch, Steam, X, Rutracker, Hugging Face и др. через `winws2` и Lua-оркестратор `circular` (если стратегия не проходит — сам переключается на следующую без перезапуска службы).
- Не трогает игровой трафик матчей (Hunt: Showdown, PUBG, CS2, Aion) — фильтруются только веб/API-порты и голос.
- Голос Discord (`19294-19344, 50000-65535`) работает по точному фильтру `discord_ip_discovery,stun` без обрезки по числу пакетов, поэтому пинг не улетает в 5000 мс каждые 45 секунд.
- Встроенный шлюз `Tor + Snowflake` (`127.0.0.1:9050`) для Telegram — при первом включении сам скачивает `Tor Expert Bundle` с зеркала.
- Автоподбор бесплатного не-Tor SOCKS5-прокси для десктопного Spotify (`scripts/spotify-proxy.ps1`) — системный VPN не нужен, игры и Discord этот прокси не видят.
- Работает из любого пути, включая `Program Files` и русские имена пользователей Windows.

## Установка (Windows)

1. Включите DoH (Secure DNS) в браузере или Windows (`1.1.1.1` или `8.8.8.8`).
2. Скачайте установщик `NR-BREAK_x.x.x_x64-setup.exe` или portable `.zip` из [Releases](https://github.com/NasaRekkim/NR-BREAK/releases/latest).
3. Запустите `NR-BREAK.exe` и нажмите «ПОДКЛЮЧИТЬ». Окно можно закрыть — оно свернётся в трей, служба `win-dpi-bypass` останется в фоне.

Для Telegram включите тумблер «Шлюз (127.0.0.1:9050)» и укажите в настройках прокси Telegram: `SOCKS5`, `127.0.0.1`, порт `9050`.

## Антивирус

`bin\win\WinDivert64.sys` — официальный драйвер перехвата пакетов (`basil00/Divert`), тот же самый, что используется в `zapret` и `GoodbyeDPI`. Defender и другие антивирусы часто ругаются на него (`RiskTool.WinDivert`) — добавьте папку в исключения.

Все релизные бинарники собираются автоматически в [GitHub Actions](.github/workflows/release.yml) из открытого кода в этом репозитории.

## Скрипты (если удобнее без GUI)

- `menu.bat` — консольное меню
- `service-install.bat` / `service-remove.bat` — установка и удаление службы
- `run-smart.bat` / `run-debug.bat` — запуск в окне без службы
- `check.bat` — проверка доступности 12 сервисов
- `gateway.bat` — запуск/остановка шлюза `127.0.0.1:9050`
- `scripts/spotify-proxy.ps1` — подбор прокси для Spotify (`-Disable` чтобы отключить)
- `collect-logs.bat` — сбор логов в zip на Рабочий стол

Свои домены можно дописывать в `lists/domains-bypass.txt` (по одному на строку), после чего перезапустить службу `win-dpi-bypass`.

## Keenetic (OPKG / Entware)

Нужен OPKG и компонент «Модули ядра Netfilter» (`NFQUEUE`). Бинарники для `mipsel` и `arm64` уже лежат в `bin/`.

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

