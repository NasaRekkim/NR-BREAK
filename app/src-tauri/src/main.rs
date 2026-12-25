#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

use nr_break::engine::EngineController;
use nr_break::state::{app_root, CheckItem, GatewayState, ServiceState, Status, CREATE_NO_WINDOW};
use nr_break::{diagnostics, gateway, spotify, updater};
use std::os::windows::process::CommandExt;
use std::path::PathBuf;
use std::process::Command;
use tauri::menu::{MenuBuilder, MenuItemBuilder};
use tauri::tray::{MouseButton, MouseButtonState, TrayIconBuilder, TrayIconEvent};
use tauri::{Manager, WindowEvent};

#[tauri::command]
async fn get_status() -> Status {
    tauri::async_runtime::spawn_blocking(|| {
        let root = app_root();
        let ctrl = EngineController::with_default_engine();
        let svc = ctrl.query_status();
        Status {
            dpi_running: svc.state == ServiceState::Running,
            dpi_state: svc.state,
            autostart: svc.autostart,
            gateway_state: gateway::get_gateway_state(&root),
            version: env!("CARGO_PKG_VERSION").to_string(),
            engine: ctrl.metadata(),
            spotify_proxy: spotify::read_spotify_proxy(),
        }
    })
    .await
    .unwrap_or_else(|_| {
        let ctrl = EngineController::with_default_engine();
        Status {
            dpi_running: false,
            dpi_state: ServiceState::Error,
            autostart: false,
            gateway_state: GatewayState::Stopped,
            version: env!("CARGO_PKG_VERSION").to_string(),
            engine: ctrl.metadata(),
            spotify_proxy: String::new(),
        }
    })
}

#[tauri::command]
async fn toggle_dpi(stop_conflicts: bool, autostart: bool) -> Result<bool, String> {
    tauri::async_runtime::spawn_blocking(move || {
        let root = app_root();
        let ctrl = EngineController::with_default_engine();
        ctrl.toggle(&root, stop_conflicts, autostart)
    })
    .await
    .map_err(|e| e.to_string())?
}

#[tauri::command]
async fn set_autostart(enable: bool) -> Result<bool, String> {
    tauri::async_runtime::spawn_blocking(move || {
        let ctrl = EngineController::with_default_engine();
        ctrl.set_autostart(enable)
    })
    .await
    .map_err(|e| e.to_string())
}

#[tauri::command]
async fn set_gateway(enable: bool) -> Result<GatewayState, String> {
    tauri::async_runtime::spawn_blocking(move || {
        let root = app_root();
        gateway::set_gateway_enabled(&root, enable)
    })
    .await
    .map_err(|e| e.to_string())?
}

#[tauri::command]
async fn test_gateway() -> Result<String, String> {
    tauri::async_runtime::spawn_blocking(gateway::test_gateway_exit_ip)
        .await
        .map_err(|e| e.to_string())?
}

#[tauri::command]
async fn run_check() -> Vec<CheckItem> {
    tauri::async_runtime::spawn_blocking(diagnostics::run_http_reachability_checks)
        .await
        .unwrap_or_default()
}

#[tauri::command]
async fn collect_logs(include_discord: bool) -> Result<String, String> {
    tauri::async_runtime::spawn_blocking(move || {
        let root = app_root();
        diagnostics::collect_diagnostic_bundle(&root, include_discord)
    })
    .await
    .map_err(|e| e.to_string())?
}

#[tauri::command]
async fn setup_spotify_proxy(custom_proxy: Option<String>) -> Result<String, String> {
    tauri::async_runtime::spawn_blocking(move || {
        let root = app_root();
        spotify::run_spotify_script(&root, false, custom_proxy)
    })
    .await
    .map_err(|e| e.to_string())?
}

#[tauri::command]
async fn disable_spotify_proxy() -> Result<String, String> {
    tauri::async_runtime::spawn_blocking(|| {
        let root = app_root();
        spotify::run_spotify_script(&root, true, None)
    })
    .await
    .map_err(|e| e.to_string())?
}

#[tauri::command]
fn open_url(url: String) -> Result<(), String> {
    diagnostics::open_allowed_url(&url)
}

#[tauri::command]
fn open_logs() -> Result<(), String> {
    let root = app_root();
    diagnostics::open_logs_dir(&root)
}

#[tauri::command]
async fn check_update() -> Option<String> {
    tauri::async_runtime::spawn_blocking(|| {
        updater::check_latest_release_tag(env!("CARGO_PKG_VERSION"))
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
                let _ = w.unminimize();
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
                            let _ = w.unminimize();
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
                            let _ = w.unminimize();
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
            collect_logs,
            setup_spotify_proxy,
            disable_spotify_proxy,
            open_url,
            open_logs,
            check_update
        ])
        .run(tauri::generate_context!())
        .expect("error while running tauri application");
}
