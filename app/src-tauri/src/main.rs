#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

use serde::Serialize;
use std::fs;
use std::os::windows::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::time::{Duration, Instant};
use tauri::menu::{MenuBuilder, MenuItemBuilder};
use tauri::tray::{MouseButton, MouseButtonState, TrayIconBuilder, TrayIconEvent};
use tauri::{Manager, WindowEvent};

const CREATE_NO_WINDOW: u32 = 0x08000000;

const ALLOWED_URLS: &[&str] = &[
    "https://github.com/NasaRekkim/NR-BREAK",
    "https://github.com/NasaRekkim/NR-BREAK/releases/latest",
    "https://pay.cloudtips.ru/p/6be13391",
];

const CONFLICT_SERVICES: &[&str] = &[
    "zapret",
    "GoodByeDPI",
    "ByeDPI",
    "AmneziaVPN-service",
    "AmneziaVPNSplitTunnel",
    "HappService",
];

#[derive(Serialize)]
struct Status {
    dpi_running: bool,
    autostart: bool,
    gateway_state: String,
    version: String,
    spotify_proxy: String,
}

#[derive(Serialize)]
struct CheckItem {
    name: String,
    ok: bool,
    ms: u128,
}

fn app_root() -> PathBuf {
    let exe = std::env::current_exe().unwrap_or_default();
    exe.parent()
        .map(|p| p.to_path_buf())
        .unwrap_or_else(|| PathBuf::from("."))
}

fn is_service_running() -> bool {
    let out = Command::new("sc.exe")
        .args(["query", "win-dpi-bypass"])
        .creation_flags(CREATE_NO_WINDOW)
        .output();
    if let Ok(o) = out {
        let s = String::from_utf8_lossy(&o.stdout);
        return s.contains("RUNNING");
    }
    false
}

fn is_service_autostart() -> bool {
    let out = Command::new("sc.exe")
        .args(["qc", "win-dpi-bypass"])
        .creation_flags(CREATE_NO_WINDOW)
        .output();
    if let Ok(o) = out {
        if o.status.success() {
            let s = String::from_utf8_lossy(&o.stdout);
            return s.contains("AUTO_START");
        }
    }
    true
}

fn kill_own_processes(root: &Path, names: &[&str]) {
    let root_esc = root.to_string_lossy().replace('\'', "''");
    let joined = names
        .iter()
        .map(|n| format!("'{}'", n))
        .collect::<Vec<_>>()
        .join(",");
    let ps = format!(
        "Get-Process -Name {} -ErrorAction SilentlyContinue | Where-Object {{ $_.Path -like '{}*' }} | Stop-Process -Force -ErrorAction SilentlyContinue",
        joined, root_esc
    );
    let _ = Command::new("powershell.exe")
        .args(["-NoProfile", "-Command", &ps])
        .creation_flags(CREATE_NO_WINDOW)
        .output();
}

fn is_own_tor_running(root: &Path) -> bool {
    let tor_exe = root.join("_cache").join("tor").join("tor").join("tor.exe");
    let tor_esc = tor_exe.to_string_lossy().replace('\'', "''");
    let ps = format!(
        "if (Get-Process -Name tor -ErrorAction SilentlyContinue | Where-Object {{ $_.Path -eq '{}' }}) {{ 'YES' }}",
        tor_esc
    );
    let out = Command::new("powershell.exe")
        .args(["-NoProfile", "-Command", &ps])
        .creation_flags(CREATE_NO_WINDOW)
        .output();
    if let Ok(o) = out {
        return String::from_utf8_lossy(&o.stdout).contains("YES");
    }
    false
}

fn get_gateway_state(root: &Path) -> String {
    let log_path = root.join("_cache").join("tor").join("tor.log");
    if is_own_tor_running(root) {
        if let Ok(content) = fs::read_to_string(&log_path) {
            if content.contains("Bootstrapped 100%") {
                return "ready".to_string();
            }
        }
        return "bootstrapping".to_string();
    }
    if let Ok(content) = fs::read_to_string(&log_path) {
        if content.contains("[err]") && !content.contains("Bootstrapped 100%") {
            return "error".to_string();
        }
    }
    "stopped".to_string()
}

fn read_spotify_proxy() -> String {
    if let Ok(appdata) = std::env::var("APPDATA") {
        let prefs = PathBuf::from(appdata).join("Spotify").join("prefs");
        if let Ok(raw) = fs::read_to_string(prefs) {
            let mut mode_four = false;
            let mut addr = String::new();
            for line in raw.lines() {
                if line.trim() == "network.proxy.mode=4" {
                    mode_four = true;
                }
                if let Some(rest) = line.strip_prefix("network.proxy.addr=\"") {
                    if let Some(px) = rest.strip_suffix("@socks5\"") {
                        addr = px.to_string();
                    }
                }
            }
            if mode_four && !addr.is_empty() {
                return addr;
            }
        }
    }
    String::new()
}

fn find_running_conflicts() -> Vec<String> {
    let mut running = Vec::new();
    for svc in CONFLICT_SERVICES {
        if let Ok(o) = Command::new("sc.exe")
            .args(["query", svc])
            .creation_flags(CREATE_NO_WINDOW)
            .output()
        {
            if String::from_utf8_lossy(&o.stdout).contains("RUNNING") {
                running.push((*svc).to_string());
            }
        }
    }
    running
}

#[tauri::command]
async fn get_status() -> Status {
    tauri::async_runtime::spawn_blocking(|| {
        let root = app_root();
        Status {
            dpi_running: is_service_running(),
            autostart: is_service_autostart(),
            gateway_state: get_gateway_state(&root),
            version: env!("CARGO_PKG_VERSION").to_string(),
            spotify_proxy: read_spotify_proxy(),
        }
    })
    .await
    .unwrap_or_else(|_| Status {
        dpi_running: false,
        autostart: true,
        gateway_state: "stopped".to_string(),
        version: env!("CARGO_PKG_VERSION").to_string(),
        spotify_proxy: String::new(),
    })
}

fn has_foreign_windivert_consumer(root: &Path) -> bool {
    let root_esc = root.to_string_lossy().replace('\'', "''");
    let ps = format!(
        "if (Get-Process -Name winws,winws2,goodbyedpi,byedpi -ErrorAction SilentlyContinue | Where-Object {{ $_.Path -and ($_.Path -notlike '{}*') }}) {{ 'YES' }}",
        root_esc
    );
    Command::new("powershell.exe")
        .args(["-NoProfile", "-Command", &ps])
        .creation_flags(CREATE_NO_WINDOW)
        .output()
        .map(|o| String::from_utf8_lossy(&o.stdout).contains("YES"))
        .unwrap_or(false)
}

#[tauri::command]
async fn toggle_dpi(stop_conflicts: bool, autostart: bool) -> Result<bool, String> {
    tauri::async_runtime::spawn_blocking(move || {
        let root = app_root();
        if is_service_running() {
            let _ = Command::new("sc.exe")
                .args(["stop", "win-dpi-bypass"])
                .creation_flags(CREATE_NO_WINDOW)
                .output();
            let _ = Command::new("sc.exe")
                .args(["config", "win-dpi-bypass", "start=", "demand"])
                .creation_flags(CREATE_NO_WINDOW)
                .output();
            kill_own_processes(&root, &["winws2"]);
            if !has_foreign_windivert_consumer(&root) {
                let _ = Command::new("sc.exe")
                    .args(["stop", "WinDivert"])
                    .creation_flags(CREATE_NO_WINDOW)
                    .output();
            }
            Ok(false)
        } else {
            let conflicts = find_running_conflicts();
            if !conflicts.is_empty() && !stop_conflicts {
                return Err(format!("CONFLICTS:{}", conflicts.join(", ")));
            }

            let install_ps1 = root.join("scripts").join("install-service.ps1");
            if !install_ps1.exists() {
                return Err("Не найден scripts/install-service.ps1".to_string());
            }

            let mut args = vec![
                "-NoProfile".to_string(),
                "-ExecutionPolicy".to_string(),
                "Bypass".to_string(),
                "-File".to_string(),
                install_ps1.to_string_lossy().to_string(),
            ];
            if !autostart {
                args.push("-NoAutostart".to_string());
            }
            if stop_conflicts {
                args.push("-ForceConflicts".to_string());
            }

            let out = Command::new("powershell.exe")
                .args(&args)
                .current_dir(&root)
                .creation_flags(CREATE_NO_WINDOW)
                .output()
                .map_err(|e| e.to_string())?;

            if is_service_running() {
                Ok(true)
            } else {
                let err = String::from_utf8_lossy(&out.stderr);
                let msg = err
                    .lines()
                    .find(|l| !l.trim().is_empty())
                    .unwrap_or("Не удалось запустить службу (проверьте logs\\)")
                    .to_string();
                Err(msg)
            }
        }
    })
    .await
    .map_err(|e| e.to_string())?
}

#[tauri::command]
async fn set_autostart(enable: bool) -> Result<bool, String> {
    tauri::async_runtime::spawn_blocking(move || {
        let mode = if enable { "auto" } else { "demand" };
        let _ = Command::new("sc.exe")
            .args(["config", "win-dpi-bypass", "start=", mode])
            .creation_flags(CREATE_NO_WINDOW)
            .output();
        Ok(is_service_autostart())
    })
    .await
    .map_err(|e| e.to_string())?
}

fn build_torrc(tor_dir: &Path) -> String {
    let pt_dir = tor_dir.join("tor").join("pluggable_transports");
    let lyrebird_exe = pt_dir.join("lyrebird.exe");
    let snowflake_rel = if lyrebird_exe.exists() {
        "tor\\pluggable_transports\\lyrebird.exe"
    } else {
        "tor\\pluggable_transports\\snowflake-client.exe"
    };
    let data_dir = tor_dir.join("data");
    let _ = fs::create_dir_all(&data_dir);

    let lines = vec![
        "SocksPort 9050".to_string(),
        "DataDirectory data".to_string(),
        "AvoidDiskWrites 1".to_string(),
        "ConnectionPadding 0".to_string(),
        "NumEntryGuards 3".to_string(),
        "CircuitBuildTimeout 15".to_string(),
        "LearnCircuitBuildTimeout 0".to_string(),
        "WarnUnsafeSocks 0".to_string(),
        "SafeLogging 1".to_string(),
        "UseBridges 1".to_string(),
        "Log notice file tor.log".to_string(),
        format!("ClientTransportPlugin snowflake exec {}", snowflake_rel),
        "Bridge snowflake 192.0.2.3:80 2B280B23E1107BB62ABFC40DDCC8824814F80A72 fingerprint=2B280B23E1107BB62ABFC40DDCC8824814F80A72 url=https://1098762253.rsc.cdn77.org/ fronts=www.cdn77.com ice=stun:stun.epygi.com:3478,stun:stun.uls.co.za:3478,stun:stun.voipgate.com:3478,stun:stun.mixvoip.com:3478,stun:stun.nextcloud.com:3478,stun:stun.nextcloud.com:443 utls-imitate=hellorandomizedalpn".to_string(),
        "Bridge snowflake 192.0.2.4:80 8838024498816A039FCBBAB14E6F40A0843051FA fingerprint=8838024498816A039FCBBAB14E6F40A0843051FA url=https://1098762253.rsc.cdn77.org/ fronts=www.cdn77.com ice=stun:stun.epygi.com:3478,stun:stun.uls.co.za:3478,stun:stun.voipgate.com:3478,stun:stun.mixvoip.com:3478,stun:stun.nextcloud.com:3478,stun:stun.nextcloud.com:443 utls-imitate=hellorandomizedalpn".to_string(),
    ];

    lines.join("\n") + "\n"
}

#[tauri::command]
async fn set_gateway(enable: bool) -> Result<String, String> {
    tauri::async_runtime::spawn_blocking(move || {
        let root = app_root();
        if !enable {
            let tor_dir = root.join("_cache").join("tor");
            kill_own_processes(&tor_dir, &["tor", "lyrebird", "snowflake-client"]);
            return Ok("stopped".to_string());
        }

        if is_own_tor_running(&root) {
            return Ok(get_gateway_state(&root));
        }

        let tor_dir = root.join("_cache").join("tor");
        let tor_exe = tor_dir.join("tor").join("tor.exe");

        if tor_exe.exists() {
            let log_path = tor_dir.join("tor.log");
            let _ = fs::remove_file(&log_path);
            let torrc_path = tor_dir.join("torrc");
            let torrc = build_torrc(&tor_dir);
            let _ = fs::write(&torrc_path, torrc);
            let _ = Command::new(&tor_exe)
                .args(["-f", "torrc"])
                .current_dir(&tor_dir)
                .creation_flags(CREATE_NO_WINDOW)
                .spawn();
            std::thread::sleep(Duration::from_millis(600));
            return Ok(get_gateway_state(&root));
        }

        let script = root.join("scripts").join("gateway.ps1");
        if script.exists() {
            let out = Command::new("powershell.exe")
                .args([
                    "-NoProfile",
                    "-ExecutionPolicy",
                    "Bypass",
                    "-File",
                    script.to_string_lossy().as_ref(),
                ])
                .current_dir(&root)
                .creation_flags(CREATE_NO_WINDOW)
                .output()
                .map_err(|e| e.to_string())?;
            if !out.status.success() {
                let err = String::from_utf8_lossy(&out.stderr);
                return Err(err.lines().next().unwrap_or("Ошибка запуска Tor").to_string());
            }
        }
        Ok(get_gateway_state(&root))
    })
    .await
    .map_err(|e| e.to_string())?
}

#[tauri::command]
async fn test_gateway() -> Result<String, String> {
    tauri::async_runtime::spawn_blocking(|| {
        let out = Command::new("curl.exe")
            .args([
                "-s",
                "--socks5-hostname",
                "127.0.0.1:9050",
                "--max-time",
                "8",
                "https://api.ipify.org",
            ])
            .creation_flags(CREATE_NO_WINDOW)
            .output()
            .map_err(|e| e.to_string())?;
        let ip = String::from_utf8_lossy(&out.stdout).trim().to_string();
        if !ip.is_empty() && ip.chars().all(|c| c.is_ascii_digit() || c == '.') {
            Ok(ip)
        } else {
            Err("Шлюз ещё подключается или недоступен".to_string())
        }
    })
    .await
    .map_err(|e| e.to_string())?
}

#[tauri::command]
async fn run_check() -> Vec<CheckItem> {
    tauri::async_runtime::spawn_blocking(|| {
        let client = reqwest::blocking::Client::builder()
            .timeout(Duration::from_secs(4))
            .build()
            .unwrap_or_else(|_| reqwest::blocking::Client::new());

        let targets = [
            ("YouTube", "https://www.youtube.com"),
            ("Discord", "https://discord.com/api/v10/gateway"),
            ("Steam", "https://steamcommunity.com"),
            ("PUBG", "https://api.pubg.com"),
            ("Vivox", "https://vivox.com"),
        ];

        targets
            .iter()
            .map(|(name, url)| {
                let start = Instant::now();
                let ok = match client.get(*url).send() {
                    Ok(resp) => {
                        let code = resp.status().as_u16();
                        code < 400 || (*name == "PUBG" && code == 404)
                    }
                    Err(_) => false,
                };
                CheckItem {
                    name: name.to_string(),
                    ok,
                    ms: start.elapsed().as_millis(),
                }
            })
            .collect()
    })
    .await
    .unwrap_or_default()
}

fn run_spotify_script(disable: bool) -> Result<String, String> {
    let root = app_root();
    let script = root.join("scripts").join("spotify-proxy.ps1");
    if !script.exists() {
        return Err("Скрипт spotify-proxy.ps1 не найден".to_string());
    }
    let mut args = vec![
        "-NoProfile".to_string(),
        "-ExecutionPolicy".to_string(),
        "Bypass".to_string(),
        "-File".to_string(),
        script.to_string_lossy().to_string(),
    ];
    if disable {
        args.push("-Disable".to_string());
    }
    let out = Command::new("powershell.exe")
        .args(&args)
        .current_dir(&root)
        .creation_flags(CREATE_NO_WINDOW)
        .output()
        .map_err(|e| e.to_string())?;

    if out.status.success() {
        let stdout = String::from_utf8_lossy(&out.stdout);
        for line in stdout.lines() {
            if let Some(px) = line.strip_prefix("PROXY=") {
                return Ok(px.trim().to_string());
            }
        }
        Ok(String::new())
    } else {
        let stderr = String::from_utf8_lossy(&out.stderr);
        Err(stderr
            .lines()
            .find(|l| !l.trim().is_empty())
            .unwrap_or("Не найден рабочий прокси")
            .to_string())
    }
}

#[tauri::command]
async fn setup_spotify_proxy() -> Result<String, String> {
    tauri::async_runtime::spawn_blocking(|| run_spotify_script(false))
        .await
        .map_err(|e| e.to_string())?
}

#[tauri::command]
async fn disable_spotify_proxy() -> Result<String, String> {
    tauri::async_runtime::spawn_blocking(|| run_spotify_script(true))
        .await
        .map_err(|e| e.to_string())?
}

#[tauri::command]
fn open_url(url: String) -> Result<(), String> {
    if !ALLOWED_URLS.contains(&url.as_str()) {
        return Err("URL not allowed".to_string());
    }
    Command::new("explorer.exe")
        .arg(&url)
        .creation_flags(CREATE_NO_WINDOW)
        .spawn()
        .map_err(|e| e.to_string())?;
    Ok(())
}

#[tauri::command]
fn open_logs() -> Result<(), String> {
    let logs = app_root().join("logs");
    let _ = fs::create_dir_all(&logs);
    Command::new("explorer.exe")
        .arg(logs.to_string_lossy().as_ref())
        .creation_flags(CREATE_NO_WINDOW)
        .spawn()
        .map_err(|e| e.to_string())?;
    Ok(())
}

fn parse_semver(s: &str) -> Option<(u64, u64, u64)> {
    let clean = s.trim().trim_start_matches(['v', 'V']);
    let mut parts = clean.split('.');
    let maj = parts.next()?.parse().ok()?;
    let min = parts.next()?.parse().ok()?;
    let pat = parts.next()?.split('-').next()?.parse().ok()?;
    Some((maj, min, pat))
}

#[tauri::command]
async fn check_update() -> Option<String> {
    tauri::async_runtime::spawn_blocking(|| {
        let client = reqwest::blocking::Client::builder()
            .timeout(Duration::from_secs(4))
            .user_agent("NR-BREAK-App")
            .build()
            .ok()?;
        let resp: serde_json::Value = client
            .get("https://api.github.com/repos/NasaRekkim/NR-BREAK/releases/latest")
            .send()
            .ok()?
            .json()
            .ok()?;
        let tag = resp.get("tag_name")?.as_str()?.to_string();
        let remote = parse_semver(&tag)?;
        let local = parse_semver(env!("CARGO_PKG_VERSION"))?;
        if remote > local {
            Some(tag)
        } else {
            None
        }
    })
    .await
    .ok()
    .flatten()
}

fn ensure_admin() -> bool {
    let ok = Command::new("net")
        .args(["session"])
        .creation_flags(CREATE_NO_WINDOW)
        .output()
        .map(|o| o.status.success())
        .unwrap_or(false);
    if ok {
        return true;
    }
    if let Ok(exe) = std::env::current_exe() {
        let exe_str = exe.to_string_lossy().replace('\'', "''");
        let ps_cmd = format!("Start-Process -FilePath '{}' -Verb RunAs", exe_str);
        let _ = Command::new("powershell.exe")
            .args(["-NoProfile", "-Command", &ps_cmd])
            .creation_flags(CREATE_NO_WINDOW)
            .spawn();
    }
    false
}

fn ensure_start_menu_shortcut() {
    if let (Ok(appdata), Ok(exe)) = (std::env::var("APPDATA"), std::env::current_exe()) {
        let lnk = PathBuf::from(&appdata)
            .join("Microsoft")
            .join("Windows")
            .join("Start Menu")
            .join("Programs")
            .join("NR-BREAK.lnk");
        let exe_s = exe.to_string_lossy().replace('\'', "''");
        let work_s = app_root().to_string_lossy().replace('\'', "''");
        let lnk_s = lnk.to_string_lossy().replace('\'', "''");
        let ps = format!(
            "$ws = New-Object -ComObject WScript.Shell; $s = $ws.CreateShortcut('{}'); if ($s.TargetPath -ne '{}') {{ $s.TargetPath = '{}'; $s.WorkingDirectory = '{}'; $s.Save() }}",
            lnk_s, exe_s, exe_s, work_s
        );
        let _ = Command::new("powershell.exe")
            .args(["-NoProfile", "-Command", &ps])
            .creation_flags(CREATE_NO_WINDOW)
            .spawn();
    }
}

fn main() {
    if !ensure_admin() {
        return;
    }
    let start_minimized = std::env::args().any(|a| a == "--minimized");
    tauri::Builder::default()
        .plugin(tauri_plugin_single_instance::init(|app, _args, _cwd| {
            if let Some(w) = app.get_webview_window("main") {
                let _ = w.show();
                let _ = w.set_focus();
            }
        }))
        .setup(move |app| {
            ensure_start_menu_shortcut();
            if start_minimized {
                if let Some(w) = app.get_webview_window("main") {
                    let _ = w.hide();
                }
            }
            let show_i = MenuItemBuilder::with_id("show", "Открыть NR-BREAK").build(app)?;
            let quit_i = MenuItemBuilder::with_id("quit", "Выход").build(app)?;
            let menu = MenuBuilder::new(app).items(&[&show_i, &quit_i]).build()?;

            let mut tray_builder = TrayIconBuilder::new()
                .menu(&menu)
                .tooltip("NR-BREAK")
                .on_menu_event(|app, event| match event.id().as_ref() {
                    "show" => {
                        if let Some(w) = app.get_webview_window("main") {
                            let _ = w.show();
                            let _ = w.set_focus();
                        }
                    }
                    "quit" => {
                        app.exit(0);
                    }
                    _ => {}
                })
                .on_tray_icon_event(|tray, event| {
                    if let TrayIconEvent::Click {
                        button: MouseButton::Left,
                        button_state: MouseButtonState::Up,
                        ..
                    } = event
                    {
                        if let Some(w) = tray.app_handle().get_webview_window("main") {
                            let _ = w.show();
                            let _ = w.set_focus();
                        }
                    }
                });

            if let Some(icon) = app.default_window_icon().cloned() {
                tray_builder = tray_builder.icon(icon);
            }
            let _ = tray_builder.build(app)?;
            Ok(())
        })
        .on_window_event(|window, event| {
            if let WindowEvent::CloseRequested { api, .. } = event {
                let _ = window.hide();
                api.prevent_close();
            }
        })
        .invoke_handler(tauri::generate_handler![
            get_status,
            toggle_dpi,
            set_autostart,
            set_gateway,
            test_gateway,
            run_check,
            setup_spotify_proxy,
            disable_spotify_proxy,
            open_url,
            open_logs,
            check_update
        ])
        .run(tauri::generate_context!())
        .expect("error while running tauri application");
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn semver_parsing_and_comparison() {
        assert_eq!(parse_semver("1.3.4"), Some((1, 3, 4)));
        assert_eq!(parse_semver("v1.4.0"), Some((1, 4, 0)));
        assert_eq!(parse_semver("V2.0.0-beta.1"), Some((2, 0, 0)));
        assert_eq!(parse_semver("invalid"), None);
        assert!(parse_semver("v1.4.0") > parse_semver("1.3.4"));
        assert_eq!(parse_semver("v1.4.0"), parse_semver("1.4.0"));
    }

    #[test]
    fn allowed_urls_restrict_external_targets() {
        assert!(ALLOWED_URLS.contains(&"https://github.com/NasaRekkim/NR-BREAK"));
        assert!(!ALLOWED_URLS.contains(&"https://evil.example/"));
    }

    #[test]
    fn torrc_contains_required_safety_and_front() {
        let tmp = std::env::temp_dir().join("nr-break-torrc-test");
        let cfg = build_torrc(&tmp);
        assert!(cfg.contains("SocksPort 9050"));
        assert!(cfg.contains("WarnUnsafeSocks 0"));
        assert!(cfg.contains("SafeLogging 1"));
        assert!(cfg.contains("fronts=www.cdn77.com"));
        assert!(!cfg.contains("phpmyadmin.net"));
        let _ = fs::remove_dir_all(&tmp);
    }
}
