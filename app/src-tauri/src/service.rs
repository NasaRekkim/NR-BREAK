use crate::state::{map_service_status, ServiceState, CREATE_NO_WINDOW, SERVICE_NAME};
use std::os::windows::process::CommandExt;
use std::path::Path;
use std::process::Command;

#[derive(Debug, Clone)]
pub struct ServiceInfo {
    pub state: ServiceState,
    pub autostart: bool,
}

/// Queries service status and start type using invariant .NET enum names
/// via PowerShell Get-Service (independent of Windows OS display locale).
pub fn query_service_info() -> ServiceInfo {
    let ps = format!(
        "$s = Get-Service -Name '{}' -ErrorAction SilentlyContinue; if ($s) {{ \"$($s.Status)|$($s.StartType)\" }} else {{ 'Missing|Manual' }}",
        SERVICE_NAME
    );
    let out = Command::new("powershell.exe")
        .args(["-NoProfile", "-Command", &ps])
        .creation_flags(CREATE_NO_WINDOW)
        .output();

    if let Ok(o) = out {
        let text = String::from_utf8_lossy(&o.stdout);
        let line = text.trim();
        if let Some((status_raw, start_raw)) = line.split_once('|') {
            let state = map_service_status(status_raw);
            let autostart = start_raw.trim().eq_ignore_ascii_case("Automatic");
            return ServiceInfo { state, autostart };
        }
    }

    ServiceInfo {
        state: ServiceState::Stopped,
        autostart: true,
    }
}

pub fn run_process_action(root: &Path, action: &str) -> Result<String, String> {
    let script = root.join("scripts").join("process-identity.ps1");
    if !script.is_file() {
        return Err("Missing process identity helper".to_string());
    }
    let out = Command::new("powershell.exe")
        .args([
            "-NoProfile",
            "-ExecutionPolicy",
            "Bypass",
            "-File",
            script.to_string_lossy().as_ref(),
            "-Root",
            root.to_string_lossy().as_ref(),
            "-Action",
            action,
        ])
        .creation_flags(CREATE_NO_WINDOW)
        .output()
        .map_err(|e| e.to_string())?;
    if !out.status.success() {
        let err = String::from_utf8_lossy(&out.stderr);
        return Err(err
            .lines()
            .find(|l| !l.trim().is_empty())
            .unwrap_or("Process identity action failed")
            .to_string());
    }
    Ok(String::from_utf8_lossy(&out.stdout).trim().to_string())
}

pub fn find_running_conflicts(root: &Path) -> Result<Vec<String>, String> {
    let script = root.join("scripts").join("service-conflicts.ps1");
    if !script.is_file() {
        return Err("Missing service conflict helper".to_string());
    }
    let out = Command::new("powershell.exe")
        .args([
            "-NoProfile",
            "-ExecutionPolicy",
            "Bypass",
            "-File",
            script.to_string_lossy().as_ref(),
            "-ListOnly",
        ])
        .creation_flags(CREATE_NO_WINDOW)
        .output()
        .map_err(|e| e.to_string())?;
    if !out.status.success() {
        return Err("Не удалось проверить конфликтующие службы и сетевые адаптеры.".to_string());
    }
    let text = String::from_utf8_lossy(&out.stdout);
    let mut services = Vec::new();
    for line in text.lines().map(str::trim).filter(|l| !l.is_empty()) {
        if let Some(name) = line.strip_prefix("Service:") {
            services.push(name.to_string());
        } else if let Some(name) = line
            .strip_prefix("VPN:")
            .or_else(|| line.strip_prefix("Manual:"))
        {
            return Err(format!(
                "Активный VPN или служба {name}: отключите конфликт вручную."
            ));
        } else {
            return Err("Некорректный результат проверки конфликтов.".to_string());
        }
    }
    Ok(services)
}

pub fn stop_dpi_service(root: &Path) -> Result<bool, String> {
    run_process_action(root, "StopDpi")?;
    Ok(false)
}

pub fn start_dpi_service(
    root: &Path,
    stop_conflicts: bool,
    autostart: bool,
) -> Result<bool, String> {
    let conflicts = find_running_conflicts(root)?;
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
        .current_dir(root)
        .creation_flags(CREATE_NO_WINDOW)
        .output()
        .map_err(|e| e.to_string())?;

    if out.status.success() && query_service_info().state == ServiceState::Running {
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

pub fn set_service_autostart(enable: bool) -> bool {
    let mode = if enable { "auto" } else { "demand" };
    let _ = Command::new("sc.exe")
        .args(["config", SERVICE_NAME, "start=", mode])
        .creation_flags(CREATE_NO_WINDOW)
        .output();
    query_service_info().autostart
}
