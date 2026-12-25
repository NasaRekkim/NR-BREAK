use crate::config::is_newer_version;
use std::time::Duration;

const RELEASES_LATEST_API: &str =
    "https://api.github.com/repos/NasaRekkim/NR-BREAK/releases/latest";

pub fn check_latest_release_tag(current_version: &str) -> Option<String> {
    let client = reqwest::blocking::Client::builder()
        .timeout(Duration::from_secs(4))
        .user_agent("NR-BREAK-App")
        .build()
        .ok()?;
    let resp: serde_json::Value = client
        .get(RELEASES_LATEST_API)
        .send()
        .ok()?
        .json()
        .ok()?;
    let tag = resp.get("tag_name")?.as_str()?.to_string();
    if is_newer_version(&tag, current_version) {
        Some(tag)
    } else {
        None
    }
}
