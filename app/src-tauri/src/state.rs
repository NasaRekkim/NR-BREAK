use serde::Serialize;
use std::path::PathBuf;

pub const CREATE_NO_WINDOW: u32 = 0x08000000;

pub const SERVICE_NAME: &str = "win-dpi-bypass";

pub const CONFLICT_SERVICES: &[&str] = &[
    "zapret",
    "GoodByeDPI",
    "ByeDPI",
    "Amnezia VPN (tunnel)",
    "AmneziaVPNSplitTunnel",
    "HappService",
];

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
#[serde(rename_all = "lowercase")]
pub enum ServiceState {
    Stopped,
    Starting,
    Running,
    Error,
    Recovering,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
#[serde(rename_all = "lowercase")]
pub enum GatewayState {
    Stopped,
    Bootstrapping,
    Ready,
    Error,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
#[serde(rename_all = "lowercase")]
pub enum FeatureTier {
    Stable,
    Optional,
    Experimental,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
#[serde(rename_all = "snake_case")]
pub enum EngineCapability {
    TcpDesync,
    UdpQuicDesync,
    DiscordVoiceFix,
    AutoHostlist,
    DryRunValidation,
}

#[derive(Debug, Clone, Serialize)]
pub struct EngineMetadata {
    pub id: String,
    pub display_name: String,
    pub version: String,
    pub capabilities: Vec<EngineCapability>,
}

#[derive(Debug, Clone, Serialize)]
pub struct Status {
    pub dpi_running: bool,
    pub dpi_state: ServiceState,
    pub autostart: bool,
    pub gateway_state: GatewayState,
    pub version: String,
    pub engine: EngineMetadata,
    pub spotify_proxy: String,
}

#[derive(Debug, Clone, Serialize)]
pub struct CheckItem {
    pub name: String,
    pub ok: bool,
    pub ms: u64,
}

pub fn app_root() -> PathBuf {
    std::env::current_exe()
        .ok()
        .and_then(|p| p.parent().map(|d| d.to_path_buf()))
        .unwrap_or_else(|| PathBuf::from("."))
}

pub fn map_service_status(raw: &str) -> ServiceState {
    match raw.trim().to_ascii_lowercase().as_str() {
        "running" => ServiceState::Running,
        "startpending" | "continuepending" => ServiceState::Starting,
        "stoppending" | "pausepending" => ServiceState::Recovering,
        "stopped" | "paused" | "" | "missing" => ServiceState::Stopped,
        _ => ServiceState::Error,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn service_state_mapping_is_locale_independent() {
        assert_eq!(map_service_status("Running"), ServiceState::Running);
        assert_eq!(map_service_status("StartPending"), ServiceState::Starting);
        assert_eq!(map_service_status("StopPending"), ServiceState::Recovering);
        assert_eq!(map_service_status("Stopped"), ServiceState::Stopped);
        assert_eq!(map_service_status("missing"), ServiceState::Stopped);
        assert_eq!(map_service_status("unexpected"), ServiceState::Error);
    }
}
