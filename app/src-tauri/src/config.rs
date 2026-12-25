use std::fs;
use std::path::Path;

const DEFAULT_TORRC_TEMPLATE: &str = include_str!("../../../config/torrc.template");

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PlatformTarget {
    Windows,
    Keenetic,
}

pub fn render_profile_args(template: &str, root_safe: &str, target: PlatformTarget) -> Vec<String> {
    template
        .lines()
        .map(str::trim)
        .filter(|line| !line.is_empty())
        .filter(|line| match target {
            PlatformTarget::Windows => true,
            PlatformTarget::Keenetic => !line.starts_with("--wf-"),
        })
        .map(|line| line.replace("{{ROOT}}", root_safe))
        .collect()
}

pub fn validate_profile_args(args: &[String]) -> Result<(), String> {
    if args.is_empty() {
        return Err("Profile argument list is empty".to_string());
    }
    if args.iter().any(|a| a.contains("{{ROOT}}")) {
        return Err("Unresolved {{ROOT}} placeholder in profile".to_string());
    }
    if !args.iter().any(|a| a.contains("user-bypass.txt")) {
        return Err("Profile must include user-bypass.txt".to_string());
    }
    if !args.iter().any(|a| a.contains("user-exclude.txt")) {
        return Err("Profile must include user-exclude.txt".to_string());
    }
    Ok(())
}

pub fn render_torrc(root: &Path, tor_dir: &Path) -> String {
    let pt_dir = tor_dir.join("tor").join("pluggable_transports");
    let lyrebird_exe = pt_dir.join("lyrebird.exe");
    let snowflake_rel = if lyrebird_exe.exists() {
        "tor\\pluggable_transports\\lyrebird.exe"
    } else {
        "tor\\pluggable_transports\\snowflake-client.exe"
    };
    let data_dir = tor_dir.join("data");
    let _ = fs::create_dir_all(&data_dir);

    let disk_template = root.join("config").join("torrc.template");
    let template = fs::read_to_string(&disk_template)
        .ok()
        .filter(|s| !s.trim().is_empty())
        .unwrap_or_else(|| DEFAULT_TORRC_TEMPLATE.to_string());

    let mut rendered = template.replace("{{SNOWFLAKE_EXE}}", snowflake_rel);
    if !rendered.ends_with('\n') {
        rendered.push('\n');
    }
    rendered
}

pub fn parse_semver(s: &str) -> Option<(u64, u64, u64)> {
    let clean = s.trim().trim_start_matches(['v', 'V']);
    let mut parts = clean.split('.');
    let maj = parts.next()?.parse().ok()?;
    let min = parts.next()?.parse().ok()?;
    let pat = parts.next()?.split('-').next()?.parse().ok()?;
    Some((maj, min, pat))
}

pub fn is_newer_version(remote: &str, local: &str) -> bool {
    match (parse_semver(remote), parse_semver(local)) {
        (Some(r), Some(l)) => r > l,
        _ => false,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn semver_parsing_and_order() {
        assert_eq!(parse_semver("1.4.0"), Some((1, 4, 0)));
        assert_eq!(parse_semver("v1.5.0"), Some((1, 5, 0)));
        assert_eq!(parse_semver("V2.0.0-rc1"), Some((2, 0, 0)));
        assert_eq!(parse_semver("bad"), None);
        assert!(is_newer_version("v2.0.0", "1.5.0"));
        assert!(!is_newer_version("v2.0.0", "2.0.0"));
        assert!(!is_newer_version("1.5.0", "2.0.0"));
    }

    #[test]
    fn profile_rendering_and_validation() {
        let tpl = concat!(
            "--wf-tcp-out=80,443,61088\n",
            "--hostlist={{ROOT}}/lists/user-bypass.txt\n",
            "--hostlist-exclude={{ROOT}}/lists/user-exclude.txt\n",
            "--new\n"
        );
        let win = render_profile_args(tpl, "C:/PROGRA~1/NR-BREAK", PlatformTarget::Windows);
        assert_eq!(win.len(), 4);
        assert!(validate_profile_args(&win).is_ok());

        let router = render_profile_args(tpl, "/opt/dpi-bypass", PlatformTarget::Keenetic);
        assert_eq!(router.len(), 3);
        assert!(validate_profile_args(&router).is_ok());

        assert!(validate_profile_args(&[]).is_err());
    }

    #[test]
    fn torrc_renders_from_shared_template() {
        let tmp = std::env::temp_dir().join("nr-break-v20-torrc-test");
        let cfg = render_torrc(&tmp, &tmp);
        assert!(cfg.contains("SocksPort 9050"));
        assert!(cfg.contains("WarnUnsafeSocks 0"));
        assert!(cfg.contains("SafeLogging 1"));
        assert!(cfg.contains("fronts=www.cdn77.com"));
        assert!(!cfg.contains("{{SNOWFLAKE_EXE}}"));
        assert!(!cfg.contains("phpmyadmin.net"));
        let _ = fs::remove_dir_all(&tmp);
    }
}
