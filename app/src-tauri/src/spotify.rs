use crate::state::CREATE_NO_WINDOW;
use std::fs;
use std::os::windows::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::Command;

pub fn read_spotify_proxy() -> String {
    if let Ok(appdata) = std::env::var("APPDATA") {
        let prefs = PathBuf::from(appdata).join("Spotify").join("prefs");
        if let Ok(raw) = fs::read_to_string(prefs) {
            return parse_spotify_prefs(&raw);
        }
    }
    String::new()
}

pub fn parse_spotify_prefs(raw: &str) -> String {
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
        addr
    } else {
        String::new()
    }
}

pub fn run_spotify_script(
    root: &Path,
    disable: bool,
    custom_proxy: Option<String>,
) -> Result<String, String> {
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
    } else {
        let proxy = custom_proxy.as_deref().map(str::trim).unwrap_or_default();
        if proxy.is_empty() {
            return Err("Укажите доверенный прокси host:port.".to_string());
        }
        args.push("-CustomProxy".to_string());
        args.push(proxy.to_string());
    }

    let out = Command::new("powershell.exe")
        .args(&args)
        .current_dir(root)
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

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_active_spotify_socks5_prefs() {
        let active =
            "app.autostart=true\nnetwork.proxy.mode=4\nnetwork.proxy.addr=\"127.0.0.1:1080@socks5\"\n";
        assert_eq!(parse_spotify_prefs(active), "127.0.0.1:1080");

        let disabled = "network.proxy.mode=1\nnetwork.proxy.addr=\"127.0.0.1:1080@socks5\"\n";
        assert_eq!(parse_spotify_prefs(disabled), "");
    }
}
