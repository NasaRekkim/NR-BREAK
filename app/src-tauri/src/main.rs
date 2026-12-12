#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

use serde::Serialize;
use std::fs;
use std::os::windows::process::CommandExt;
use std::path::PathBuf;
use std::process::Command;
use std::time::{Duration, Instant};
use tauri::menu::{MenuBuilder, MenuItemBuilder};
use tauri::tray::{MouseButton, MouseButtonState, TrayIconBuilder, TrayIconEvent};
use tauri::{Manager, WindowEvent};

const CREATE_NO_WINDOW: u32 = 0x08000000;

#[derive(Serialize)]
struct Status {
    dpi_running: bool,
    gateway_running: bool,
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

fn service_matches_root(root: &PathBuf) -> bool {
    let conf = root.join("winws2.conf");
    if !conf.exists() {
        return false;
    }
    let out = Command::new("sc.exe")
        .args(["qc", "win-dpi-bypass"])
        .creation_flags(CREATE_NO_WINDOW)
        .output();
    if let Ok(o) = out {
        if o.status.success() {
            let s = String::from_utf8_lossy(&o.stdout).to_lowercase();
            let root_s = root.to_string_lossy().to_lowercase();
            return s.contains(&root_s);
        }
    }
    false
}

fn is_gateway_running() -> bool {
    let out = Command::new("tasklist")
        .args(["/FI", "IMAGENAME eq tor.exe"])
        .creation_flags(CREATE_NO_WINDOW)
        .output();
    if let Ok(o) = out {
        let s = String::from_utf8_lossy(&o.stdout);
        return s.to_lowercase().contains("tor.exe");
    }
    false
}

#[tauri::command]
fn get_status() -> Status {
    Status {
        dpi_running: is_service_running(),
        gateway_running: is_gateway_running(),
    }
}

fn cleanup_conflicts() {
    for svc in [
        "zapret",
        "GoodByeDPI",
        "ByeDPI",
        "AmneziaVPN-service",
        "AmneziaVPNSplitTunnel",
        "HappService",
        "WinDivert",
    ] {
        let _ = Command::new("sc.exe")
            .args(["stop", svc])
            .creation_flags(CREATE_NO_WINDOW)
            .output();
    }
    for proc_name in ["winws.exe", "winws2.exe", "goodbyedpi.exe"] {
        let _ = Command::new("taskkill.exe")
            .args(["/F", "/IM", proc_name])
            .creation_flags(CREATE_NO_WINDOW)
            .output();
    }
}

fn maybe_refresh_spotify_proxy(root: &PathBuf) {
    let script = root.join("scripts").join("spotify-proxy.ps1");
    if script.exists() {
        let root_clone = root.clone();
        std::thread::spawn(move || {
            let _ = Command::new("powershell.exe")
                .args([
                    "-NoProfile",
                    "-ExecutionPolicy",
                    "Bypass",
                    "-File",
                    script.to_string_lossy().as_ref(),
                    "-IfNeeded",
                ])
                .current_dir(&root_clone)
                .creation_flags(CREATE_NO_WINDOW)
                .output();
        });
    }
}

#[tauri::command]
async fn toggle_dpi() -> Result<bool, String> {
    tauri::async_runtime::spawn_blocking(|| {
        let root = app_root();
        if is_service_running() {
            let _ = Command::new("sc.exe")
                .args(["stop", "win-dpi-bypass"])
                .creation_flags(CREATE_NO_WINDOW)
                .output();
            let _ = Command::new("taskkill.exe")
                .args(["/F", "/IM", "winws2.exe"])
                .creation_flags(CREATE_NO_WINDOW)
                .output();
            let _ = Command::new("sc.exe")
                .args(["stop", "WinDivert"])
                .creation_flags(CREATE_NO_WINDOW)
                .output();
            Ok(false)
        } else {
            cleanup_conflicts();
            std::thread::sleep(Duration::from_millis(600));

            if service_matches_root(&root) {
                let start_res = Command::new("sc.exe")
                    .args(["start", "win-dpi-bypass"])
                    .creation_flags(CREATE_NO_WINDOW)
                    .output();
                if let Ok(o) = start_res {
                    if o.status.success() {
                        std::thread::sleep(Duration::from_millis(1200));
                        if is_service_running() {
                            maybe_refresh_spotify_proxy(&root);
                            return Ok(true);
                        }
                    }
                }
            }

            let install_ps1 = root.join("scripts").join("install-service.ps1");
            if install_ps1.exists() {
                let _ = Command::new("powershell.exe")
                    .args([
                        "-NoProfile",
                        "-ExecutionPolicy",
                        "Bypass",
                        "-File",
                        install_ps1.to_string_lossy().as_ref(),
                    ])
                    .current_dir(&root)
                    .creation_flags(CREATE_NO_WINDOW)
                    .output();
                std::thread::sleep(Duration::from_millis(1200));
            }
            let running = is_service_running();
            if running {
                maybe_refresh_spotify_proxy(&root);
            }
            Ok(running)
        }
    })
    .await
    .map_err(|e| e.to_string())?
}

fn build_torrc(tor_dir: &PathBuf) -> String {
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
        "UseBridges 1".to_string(),
        "Log notice file tor.log".to_string(),
        format!("ClientTransportPlugin snowflake exec {}", snowflake_rel),
        "Bridge snowflake 192.0.2.3:80 2B280B23E1107BB62ABFC40DDCC8824814F80A72 fingerprint=2B280B23E1107BB62ABFC40DDCC8824814F80A72 url=https://1098762253.rsc.cdn77.org/ fronts=www.cdn77.com,www.phpmyadmin.net ice=stun:stun.epygi.com:3478,stun:stun.uls.co.za:3478,stun:stun.voipgate.com:3478,stun:stun.mixvoip.com:3478,stun:stun.nextcloud.com:3478,stun:stun.nextcloud.com:443 utls-imitate=hellorandomizedalpn".to_string(),
        "Bridge snowflake 192.0.2.4:80 8838024498816A039FCBBAB14E6F40A0843051FA fingerprint=8838024498816A039FCBBAB14E6F40A0843051FA url=https://1098762253.rsc.cdn77.org/ fronts=www.cdn77.com,www.phpmyadmin.net ice=stun:stun.epygi.com:3478,stun:stun.uls.co.za:3478,stun:stun.voipgate.com:3478,stun:stun.mixvoip.com:3478,stun:stun.nextcloud.com:3478,stun:stun.nextcloud.com:443 utls-imitate=hellorandomizedalpn".to_string(),
    ];

    lines.join("\n") + "\n"
}

#[tauri::command]
async fn set_gateway(enable: bool) -> Result<bool, String> {
    tauri::async_runtime::spawn_blocking(move || {
        let root = app_root();
        if !enable {
            for proc_name in ["tor.exe", "lyrebird.exe", "snowflake-client.exe"] {
                let _ = Command::new("taskkill.exe")
                    .args(["/F", "/IM", proc_name])
                    .creation_flags(CREATE_NO_WINDOW)
                    .output();
            }
            return Ok(false);
        }

        if is_gateway_running() {
            return Ok(true);
        }

        let tor_dir = root.join("_cache").join("tor");
        let tor_exe = tor_dir.join("tor").join("tor.exe");

        if tor_exe.exists() {
            let torrc_path = tor_dir.join("torrc");
            let torrc = build_torrc(&tor_dir);
            let _ = fs::write(&torrc_path, torrc);
            let _ = Command::new(&tor_exe)
                .args(["-f", "torrc"])
                .current_dir(&tor_dir)
                .creation_flags(CREATE_NO_WINDOW)
                .spawn();
            std::thread::sleep(Duration::from_millis(600));
            return Ok(is_gateway_running());
        }

        // First-run download via gateway.ps1 if tor.exe is not yet downloaded
        let script = root.join("scripts").join("gateway.ps1");
        if script.exists() {
            let script_str = script.to_string_lossy();
            let _ = Command::new("powershell.exe")
                .args([
                    "-NoProfile",
                    "-ExecutionPolicy",
                    "Bypass",
                    "-File",
                    script_str.as_ref(),
                ])
                .current_dir(&root)
                .creation_flags(CREATE_NO_WINDOW)
                .output();
        }
        Ok(is_gateway_running())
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
                let ok = client.get(*url).send().is_ok();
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

#[tauri::command]
async fn setup_spotify_proxy() -> Result<String, String> {
    tauri::async_runtime::spawn_blocking(|| {
        let root = app_root();
        let script = root.join("scripts").join("spotify-proxy.ps1");
        if !script.exists() {
            return Err("Скрипт spotify-proxy.ps1 не найден".to_string());
        }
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

        let stdout = String::from_utf8_lossy(&out.stdout);
        for line in stdout.lines() {
            if let Some(px) = line.strip_prefix("PROXY=") {
                return Ok(px.trim().to_string());
            }
        }
        if out.status.success() {
            Ok("обновлён".to_string())
        } else {
            let stderr = String::from_utf8_lossy(&out.stderr);
            Err(stderr.lines().next().unwrap_or("Не найден рабочий прокси").to_string())
        }
    })
    .await
    .map_err(|e| e.to_string())?
}

#[tauri::command]
fn open_url(url: String) {
    if url.starts_with("https://") {
        let _ = Command::new("cmd.exe")
            .args(["/C", "start", "", &url])
            .creation_flags(CREATE_NO_WINDOW)
            .spawn();
    }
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
        let current = format!("v{}", env!("CARGO_PKG_VERSION"));
        if tag != current {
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
    tauri::Builder::default()
        .setup(|app| {
            ensure_start_menu_shortcut();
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
            set_gateway,
            run_check,
            setup_spotify_proxy,
            open_url,
            check_update
        ])
        .run(tauri::generate_context!())
        .expect("error while running tauri application");
}
