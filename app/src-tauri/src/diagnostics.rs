use crate::state::{CheckItem, CREATE_NO_WINDOW};
use std::fs;
use std::os::windows::process::CommandExt;
use std::path::Path;
use std::process::Command;
use std::time::{Duration, Instant};

pub const ALLOWED_URLS: &[&str] = &[
    "https://github.com/NasaRekkim/NR-BREAK",
    "https://github.com/NasaRekkim/NR-BREAK/releases/latest",
    "https://pay.cloudtips.ru/p/6be13391",
];

pub fn is_url_allowed(url: &str) -> bool {
    ALLOWED_URLS.contains(&url)
}

pub fn run_http_reachability_checks() -> Vec<CheckItem> {
    let client = reqwest::blocking::Client::builder()
        .timeout(Duration::from_secs(4))
        .build()
        .unwrap_or_else(|_| reqwest::blocking::Client::new());

    let targets = [
        ("YouTube", "https://www.youtube.com"),
        ("Discord", "https://discord.com/api/v10/gateway"),
        ("Steam", "https://steamcommunity.com"),
        ("Hunt", "https://www.huntshowdown.com"),
        ("Vivox", "https://vivox.com"),
    ];

    targets
        .iter()
        .map(|(name, url)| {
            let start = Instant::now();
            let ok = match client.get(*url).send() {
                Ok(resp) => resp.status().as_u16() < 400,
                Err(_) => false,
            };
            CheckItem {
                name: (*name).to_string(),
                ok,
                ms: start.elapsed().as_millis() as u64,
            }
        })
        .collect()
}

pub fn open_allowed_url(url: &str) -> Result<(), String> {
    if !is_url_allowed(url) {
        return Err("URL not allowed".to_string());
    }
    Command::new("explorer.exe")
        .arg(url)
        .creation_flags(CREATE_NO_WINDOW)
        .spawn()
        .map_err(|e| e.to_string())?;
    Ok(())
}

pub fn open_logs_dir(root: &Path) -> Result<(), String> {
    let logs = root.join("logs");
    let _ = fs::create_dir_all(&logs);
    Command::new("explorer.exe")
        .arg(logs.to_string_lossy().as_ref())
        .creation_flags(CREATE_NO_WINDOW)
        .spawn()
        .map_err(|e| e.to_string())?;
    Ok(())
}

pub fn collect_diagnostic_bundle(root: &Path, include_discord: bool) -> Result<String, String> {
    let script = root.join("scripts").join("collect-logs.ps1");
    if !script.exists() {
        return Err("Скрипт collect-logs.ps1 не найден".to_string());
    }
    let mut args = vec![
        "-NoProfile".to_string(),
        "-ExecutionPolicy".to_string(),
        "Bypass".to_string(),
        "-File".to_string(),
        script.to_string_lossy().to_string(),
        "-Quick".to_string(),
    ];
    if include_discord {
        args.push("-IncludeDiscord".to_string());
    }
    let out = Command::new("powershell.exe")
        .args(&args)
        .current_dir(root)
        .creation_flags(CREATE_NO_WINDOW)
        .output()
        .map_err(|e| e.to_string())?;
    if out.status.success() {
        let last = root.join("logs").join("last-export.txt");
        if let Ok(raw) = fs::read_to_string(last) {
            if let Some((_, path)) = raw.trim().split_once('|') {
                return Ok(path.trim().to_string());
            }
        }
        Ok("Архив логов сохранён локально".to_string())
    } else {
        let err = String::from_utf8_lossy(&out.stderr);
        Err(err
            .lines()
            .find(|l| !l.trim().is_empty())
            .unwrap_or("Ошибка сбора диагностических логов")
            .to_string())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn url_allowlist_blocks_unknown_targets() {
        assert!(is_url_allowed("https://github.com/NasaRekkim/NR-BREAK"));
        assert!(is_url_allowed(
            "https://github.com/NasaRekkim/NR-BREAK/releases/latest"
        ));
        assert!(!is_url_allowed("https://example.invalid/phish"));
        assert!(!is_url_allowed("file:///C:/Windows/System32/cmd.exe"));
    }
}
