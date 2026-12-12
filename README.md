<div align="center">

# NR-BREAK

**B**ypass **R**outing & **E**vasion **A**nti-DPI **K**ernel

Десктопное приложение для **Windows** (`winws2` + Lua + Tauri) и роутеров **Keenetic** (`nfqws2`):  
YouTube, Discord (чат и стабильный голос без 5000 мс), Twitch, Steam, игры, **Telegram** и **Spotify без VPN** — из одного установщика и одной кнопкой.

[![Latest Release](https://img.shields.io/github/v/release/NasaRekkim/NR-BREAK?style=flat-square&color=3b82f6)](https://github.com/NasaRekkim/NR-BREAK/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/NasaRekkim/NR-BREAK/total?style=flat-square&color=10b981)](https://github.com/NasaRekkim/NR-BREAK/releases)
[![Windows](https://img.shields.io/badge/Windows-10%20%2F%2011%20x64-0ea5e9?style=flat-square)](https://github.com/NasaRekkim/NR-BREAK/releases/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-64748b?style=flat-square)](LICENSE)

<br />

<img src="docs/preview.png" alt="NR-BREAK UI" width="320" />

<br />

[**Скачать установщик Windows (`.exe`)**](https://github.com/NasaRekkim/NR-BREAK/releases/latest) · [**Portable-архив (`.zip`)**](https://github.com/NasaRekkim/NR-BREAK/releases/latest) · [**Keenetic (OPKG)**](#keenetic-opkg--entware)

</div>

---

## Чем NR-BREAK отличается от обычных `.bat`-сборок

| Возможность | Обычные `.bat`-сборки | **NR-BREAK** |
| :--- | :---: | :---: |
| Установка через обычный `Setup.exe` + ярлык и трей | ❌ | ✅ |
| Одна кнопка «Подключить» (фоновая служба Windows) | ❌ | ✅ |
| Стабильный голос Discord без циклов `5000 мс` | ⚠️ часто слетает | ✅ `discord_ip_discovery,stun` |
| Игры без лагов (игровой трафик не идёт через DPI-фильтр) | ⚠️ зависит от конфига | ✅ |
| Встроенный бесплатный шлюз **Tor + Snowflake** для Telegram | ❌ | ✅ (`127.0.0.1:9050`) |
| **Spotify без VPN** (автоподбор бесплатного не-Tor SOCKS5) | ❌ | ✅ в 1 клик + автопроверка |
| Поддержка путей с пробелами и кириллицей (`Program Files`) | ❌ | ✅ (8.3 ShortPath) |
| Открытая сборка в GitHub Actions (Reproducible CI) | ⚠️ не всегда | ✅ |

---

## Быстрый старт (Windows 10 / 11)

1. Включите **Secure DNS (DoH)** в браузере или настройках сети Windows (Cloudflare `1.1.1.1` или Google `8.8.8.8`).
2. Скачайте **`NR-BREAK_x.x.x_x64-setup.exe`** (или portable `.zip`) на странице [**Releases**](https://github.com/NasaRekkim/NR-BREAK/releases/latest).
3. Запустите **NR-BREAK** (приложение само запросит права администратора) и нажмите **«ПОДКЛЮЧИТЬ»**.
   - Окно можно закрыть — приложение свернётся в трей, а служба `win-dpi-bypass` продолжит работать в фоне.
   - Для **Telegram** включите тумблер **«Шлюз (127.0.0.1:9050)»** и укажите в настройках Telegram: `SOCKS5`, хост `127.0.0.1`, порт `9050`.
   - Для **Spotify без VPN** прокси подбирается автоматически при подключении (или вручную кнопкой **«Найти»**), системный VPN при этом не нужен.

---

## Как это работает под капотом

* **TCP / QUIC (`winws2` + Lua `circular`):** для каждого домена подбирается рабочая стратегия десинхронизации на лету (`multidisorder`, `tls_client_hello_clone`, `fakeddisorder`, `multisplit`, `hostfakesplit`, `ipfrag2`). Неизвестные заблокированные домены автоматически добавляются в `lists/domains-auto.txt`.
* **Голос Discord без 5000 мс:** для UDP `19294-19344,50000-65535` используется точный stateless-фильтр `--payload=discord_ip_discovery,stun` с `ip_autottl` без обрезки по количеству пакетов (`--out-range`) и без фрагментации голосового потока — keepalive-пакеты не режутся провайдером, а SRTP-аудио идёт напрямую.
* **Игры без потерь:** матчевые порты (Hunt: Showdown, PUBG, CS2/Source, Aion) не перехватываются WinDivert.
* **Автономный шлюз Tor + Snowflake (`127.0.0.1:9050`):** при первом включении автоматически скачивает официальный `Tor Expert Bundle 16.0.4` (`lyrebird.exe`) с быстрого зеркала GitHub Releases и подключается через рабочие domain-fronting хосты Snowflake.
* **Spotify без VPN:** `scripts/spotify-proxy.ps1` проверяет свежие бесплатные не-Tor SOCKS5-прокси на доступность `apresolve.spotify.com` и `open.spotify.com` и прописывает рабочий прокси напрямую в `%APPDATA%\Spotify\prefs`, не затрагивая систему, Discord и игры.

---

## Безопасность и антивирусы

* Весь исходный код открыт под лицензией **MIT**. Бинарники `NR-BREAK.exe` и `Setup.exe` собираются автоматически в публичном **GitHub Actions** ([release.yml](.github/workflows/release.yml)) — без ручных локальных сборок.
* Драйвер `bin\win\WinDivert64.sys` — официальный подписанный драйвер перехвата пакетов (`basil00/Divert`), используемый в `zapret` и `GoodbyeDPI`. Windows Defender и часть антивирусов помечают его как `RiskTool.WinDivert` — это стандартное ложное срабатывание, просто добавьте папку с программой в исключения.

---

## Консольный режим (для продвинутых)

* `menu.bat` — интерактивное меню (статус, служба, тест, обновление, логи)
* `service-install.bat` / `service-remove.bat` — установка и удаление службы Windows
* `run-smart.bat` / `run-debug.bat` — ручной запуск в консоли
* `check.bat` — экспресс-проверка 12 сервисов (HTTP, задержка, скорость)
* `gateway.bat` — управление шлюзом Tor + Snowflake (`127.0.0.1:9050`)
* `scripts/spotify-proxy.ps1` — автоподбор прокси для Spotify (`-Disable` чтобы отключить)
* `collect-logs.bat` — сбор диагностики в архив на Рабочий стол

Добавить свой домен: впишите его с новой строки в `lists/domains-bypass.txt` и перезапустите службу (`Restart-Service win-dpi-bypass`).

---

## Keenetic (OPKG / Entware)

Требуется OPKG и компонент **«Модули ядра Netfilter»** (`NFQUEUE`). Бинарники для `linux-mipsel` и `linux-arm64` лежат в `bin/`.

```sh
chmod +x /opt/tmp/NR-BREAK/keenetic/install.sh
/opt/tmp/NR-BREAK/keenetic/install.sh
```

*(Если обход работает на роутере, на ПК в этой же сети его нужно выключить.)*

---

## Частые проблемы

* **Ошибка `0x8032000a` (`FWP_E_IN_USE`):** драйвер WinDivert занят другим обходом, VPN или античитом (EasyAntiCheat / Vanguard). `NR-BREAK` сам останавливает конфликтующие службы (`zapret`, `GoodByeDPI`, `AmneziaVPN`, `HappService`), но если запущен античит — закройте игру или перезагрузите ПК.
* **«Нет интернета» после падения стороннего VPN:** отключите залипший системный прокси в PowerShell:
  ```powershell
  Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' -Name ProxyEnable -Value 0
  ```

---

## Поддержать проект

Если **NR-BREAK** сэкономил вам нервы и время — поставьте ⭐ **Star** репозиторию на GitHub, это лучшая мотивация развивать проект дальше!
