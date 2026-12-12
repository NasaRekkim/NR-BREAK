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
            Ok(is_service_running())
        }
    })
    .await
    .map_err(|e| e.to_string())?
}

fn build_torrc(tor_dir: &PathBuf) -> String {
    let pt_dir = tor_dir.join("tor").join("pluggable_transports");
    let obfs4_exe = pt_dir.join("lyrebird.exe");
    let snowflake_exe = pt_dir.join("snowflake-client.exe");
    let pt_config = pt_dir.join("pt_config.json");
    let data_dir = tor_dir.join("data");
    let _ = fs::create_dir_all(&data_dir);

    let mut lines = vec![
        "SocksPort 9050".to_string(),
        format!(
            "DataDirectory {}",
            data_dir.to_string_lossy().replace('\\', "\\\\")
        ),
        "AvoidDiskWrites 1".to_string(),
        "ConnectionPadding 0".to_string(),
        "NumEntryGuards 3".to_string(),
        "CircuitBuildTimeout 15".to_string(),
        "LearnCircuitBuildTimeout 0".to_string(),
        "UseBridges 1".to_string(),
    ];

    if obfs4_exe.exists() {
        lines.push(format!(
            "ClientTransportPlugin obfs4 exec {}",
            obfs4_exe.to_string_lossy().replace('\\', "\\\\")
        ));
    }
    if snowflake_exe.exists() {
        lines.push(format!(
            "ClientTransportPlugin snowflake exec {}",
            snowflake_exe.to_string_lossy().replace('\\', "\\\\")
        ));
    }

    let mut bridges_added = 0usize;
    if let Ok(raw) = fs::read_to_string(&pt_config) {
        if let Ok(json) = serde_json::from_str::<serde_json::Value>(&raw) {
            if obfs4_exe.exists() {
                if let Some(arr) = json
                    .get("bridges")
                    .and_then(|b| b.get("obfs4"))
                    .and_then(|v| v.as_array())
                {
                    for item in arr {
                        if let Some(s) = item.as_str() {
                            lines.push(format!("Bridge {}", s));
                            bridges_added += 1;
                        }
                    }
                }
            }
            if snowflake_exe.exists() {
                if let Some(arr) = json
                    .get("bridges")
                    .and_then(|b| b.get("snowflake"))
                    .and_then(|v| v.as_array())
                {
                    for item in arr {
                        if let Some(s) = item.as_str() {
                            lines.push(format!("Bridge {}", s));
                            bridges_added += 1;
                        }
                    }
                }
            }
        }
    }

    if bridges_added == 0 {
        lines.push("Bridge obfs4 193.11.166.194:27015 2D82C2E354D531A68469ADF7F878FA6060C6BACA cert=4TLQPJrTSaDffMK7Nbao6LC7G9OW/NHkUwIdjLSS3KYf0Nv4/nQiiI8dY2TcsQx01NniQg iat-mode=0".to_string());
        lines.push("Bridge obfs4 193.11.166.194:27020 86AC7B8D430DAC4117E9F42C9EAED18133863AAF cert=0LDeJH4JzMDtkJJrFphJCiPqKx7loozKN7VNfuukMGfHO0Z8OGdzHVkhVAOfo1mUdv9cMg iat-mode=0".to_string());
        lines.push("Bridge obfs4 85.31.186.98:443 011F2599C0E9B27EE74B353155E244813763C3E5 cert=ayq0XzCwhpdysn5o0EyDUbmSOx3X/oTEbzDMvczHOdBJKlvIdHHLJGkZARtT4dcBFArPPg iat-mode=0".to_string());
    }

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
                .args(["-f", torrc_path.to_string_lossy().as_ref()])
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
            check_update
        ])
        .run(tauri::generate_context!())
        .expect("error while running tauri application");
}
