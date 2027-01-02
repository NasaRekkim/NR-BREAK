use crate::config::render_torrc;
use crate::service::run_process_action;
use crate::state::{GatewayState, CREATE_NO_WINDOW};
use std::fs;
use std::os::windows::process::CommandExt;
use std::path::Path;
use std::process::Command;
use std::time::Duration;

pub fn is_own_tor_running(root: &Path) -> bool {
    run_process_action(root, "GatewayStatus")
        .map(|out| out.lines().any(|line| line.trim() == "YES"))
        .unwrap_or(false)
}

pub fn get_gateway_state(root: &Path) -> GatewayState {
    let log_path = root.join("_cache").join("tor").join("tor.log");
    if is_own_tor_running(root) {
        if let Ok(content) = fs::read_to_string(&log_path) {
            if content.contains("Bootstrapped 100%") {
                return GatewayState::Ready;
            }
        }
        return GatewayState::Bootstrapping;
    }
    if let Ok(content) = fs::read_to_string(&log_path) {
        if content.contains("[err]") {
            return GatewayState::Error;
        }
    }
    GatewayState::Stopped
}

pub fn set_gateway_enabled(root: &Path, enable: bool) -> Result<GatewayState, String> {
    let tor_dir = root.join("_cache").join("tor");
    if !enable {
        run_process_action(root, "GatewayStop")?;
        return Ok(GatewayState::Stopped);
    }

    if is_own_tor_running(root) {
        return Ok(get_gateway_state(root));
    }

    let script = root.join("scripts").join("gateway.ps1");
    if !script.is_file() {
        return Err("Missing gateway preparation script".to_string());
    }
    let out = Command::new("powershell.exe")
        .args([
            "-NoProfile",
            "-ExecutionPolicy",
            "Bypass",
            "-File",
            script.to_string_lossy().as_ref(),
            "-PrepareOnly",
        ])
        .current_dir(root)
        .creation_flags(CREATE_NO_WINDOW)
        .output()
        .map_err(|e| e.to_string())?;
    if !out.status.success() {
        let err = String::from_utf8_lossy(&out.stderr);
        return Err(err
            .lines()
            .next()
            .unwrap_or("Gateway preparation failed")
            .to_string());
    }
    if is_own_tor_running(root) {
        return Ok(get_gateway_state(root));
    }
    let tor_exe = tor_dir.join("tor").join("tor.exe");
    let log_path = tor_dir.join("tor.log");
    match fs::remove_file(&log_path) {
        Err(e) if e.kind() != std::io::ErrorKind::NotFound => return Err(e.to_string()),
        _ => {}
    }
    let torrc = render_torrc(root, &tor_dir);
    fs::write(tor_dir.join("torrc"), torrc).map_err(|e| e.to_string())?;
    Command::new(&tor_exe)
        .args(["-f", "torrc"])
        .current_dir(&tor_dir)
        .creation_flags(CREATE_NO_WINDOW)
        .spawn()
        .map_err(|e| e.to_string())?;
    std::thread::sleep(Duration::from_millis(600));

    Ok(get_gateway_state(root))
}

pub fn test_gateway_exit_ip() -> Result<String, String> {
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
}
