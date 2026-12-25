use crate::config::{render_profile_args, PlatformTarget};
use crate::service::{self, ServiceInfo};
use crate::state::{EngineCapability, EngineMetadata, ServiceState};
use std::path::Path;

/// Pluggable packet engine contract for the NR-BREAK v2 control layer.
/// Allows swapping the underlying DPI engine without changing GUI, IPC, or installer contracts.
pub trait EngineAdapter: Send + Sync {
    fn id(&self) -> &'static str;
    fn display_name(&self) -> &'static str;
    fn version(&self) -> &'static str;
    fn capabilities(&self) -> Vec<EngineCapability>;
    fn query_status(&self) -> ServiceInfo;
    fn start(&self, root: &Path, stop_conflicts: bool, autostart: bool) -> Result<bool, String>;
    fn stop(&self, root: &Path) -> Result<bool, String>;
    fn set_autostart(&self, enable: bool) -> bool;
    fn render_config(
        &self,
        template: &str,
        root_safe: &str,
        target: PlatformTarget,
    ) -> Vec<String>;

    fn metadata(&self) -> EngineMetadata {
        EngineMetadata {
            id: self.id().to_string(),
            display_name: self.display_name().to_string(),
            version: self.version().to_string(),
            capabilities: self.capabilities(),
        }
    }
}

/// Default production adapter backed by upstream `bol-van/zapret2` (`winws2` / `nfqws2`).
pub struct Zapret2Adapter;

impl Zapret2Adapter {
    pub fn new() -> Self {
        Self
    }
}

impl Default for Zapret2Adapter {
    fn default() -> Self {
        Self::new()
    }
}

impl EngineAdapter for Zapret2Adapter {
    fn id(&self) -> &'static str {
        "zapret2"
    }

    fn display_name(&self) -> &'static str {
        "zapret2 (winws2 + Lua)"
    }

    fn version(&self) -> &'static str {
        "1.0.9"
    }

    fn capabilities(&self) -> Vec<EngineCapability> {
        vec![
            EngineCapability::TcpDesync,
            EngineCapability::UdpQuicDesync,
            EngineCapability::DiscordVoiceFix,
            EngineCapability::AutoHostlist,
            EngineCapability::DryRunValidation,
        ]
    }

    fn query_status(&self) -> ServiceInfo {
        service::query_service_info()
    }

    fn start(&self, root: &Path, stop_conflicts: bool, autostart: bool) -> Result<bool, String> {
        service::start_dpi_service(root, stop_conflicts, autostart)
    }

    fn stop(&self, root: &Path) -> Result<bool, String> {
        service::stop_dpi_service(root)
    }

    fn set_autostart(&self, enable: bool) -> bool {
        service::set_service_autostart(enable)
    }

    fn render_config(
        &self,
        template: &str,
        root_safe: &str,
        target: PlatformTarget,
    ) -> Vec<String> {
        render_profile_args(template, root_safe, target)
    }
}

/// High-level coordinator decoupling application commands from any concrete engine adapter.
pub struct EngineController {
    adapter: Box<dyn EngineAdapter>,
}

impl EngineController {
    pub fn new(adapter: Box<dyn EngineAdapter>) -> Self {
        Self { adapter }
    }

    pub fn with_default_engine() -> Self {
        Self::new(Box::new(Zapret2Adapter::new()))
    }

    pub fn metadata(&self) -> EngineMetadata {
        self.adapter.metadata()
    }

    pub fn query_status(&self) -> ServiceInfo {
        self.adapter.query_status()
    }

    pub fn toggle(
        &self,
        root: &Path,
        stop_conflicts: bool,
        autostart: bool,
    ) -> Result<bool, String> {
        if self.adapter.query_status().state == ServiceState::Running {
            self.adapter.stop(root)
        } else {
            self.adapter.start(root, stop_conflicts, autostart)
        }
    }

    pub fn set_autostart(&self, enable: bool) -> bool {
        self.adapter.set_autostart(enable)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::atomic::{AtomicBool, Ordering};

    struct MockAdapter {
        running: AtomicBool,
        autostart: AtomicBool,
    }

    impl MockAdapter {
        fn new() -> Self {
            Self {
                running: AtomicBool::new(false),
                autostart: AtomicBool::new(true),
            }
        }
    }

    impl EngineAdapter for MockAdapter {
        fn id(&self) -> &'static str {
            "mock"
        }

        fn display_name(&self) -> &'static str {
            "Mock Engine"
        }

        fn version(&self) -> &'static str {
            "0.1.0-test"
        }

        fn capabilities(&self) -> Vec<EngineCapability> {
            vec![EngineCapability::TcpDesync]
        }

        fn query_status(&self) -> ServiceInfo {
            ServiceInfo {
                state: if self.running.load(Ordering::SeqCst) {
                    ServiceState::Running
                } else {
                    ServiceState::Stopped
                },
                autostart: self.autostart.load(Ordering::SeqCst),
            }
        }

        fn start(
            &self,
            _root: &Path,
            _stop_conflicts: bool,
            autostart: bool,
        ) -> Result<bool, String> {
            self.running.store(true, Ordering::SeqCst);
            self.autostart.store(autostart, Ordering::SeqCst);
            Ok(true)
        }

        fn stop(&self, _root: &Path) -> Result<bool, String> {
            self.running.store(false, Ordering::SeqCst);
            Ok(false)
        }

        fn set_autostart(&self, enable: bool) -> bool {
            self.autostart.store(enable, Ordering::SeqCst);
            enable
        }

        fn render_config(
            &self,
            template: &str,
            root_safe: &str,
            target: PlatformTarget,
        ) -> Vec<String> {
            render_profile_args(template, root_safe, target)
        }
    }

    #[test]
    fn controller_manages_engine_lifecycle_independently() {
        let ctrl = EngineController::new(Box::new(MockAdapter::new()));
        let root = Path::new(".");

        assert_eq!(ctrl.metadata().id, "mock");
        assert_eq!(ctrl.query_status().state, ServiceState::Stopped);

        assert!(ctrl.toggle(root, false, true).unwrap());
        assert_eq!(ctrl.query_status().state, ServiceState::Running);

        assert!(!ctrl.set_autostart(false));
        assert!(!ctrl.query_status().autostart);

        assert!(!ctrl.toggle(root, false, false).unwrap());
        assert_eq!(ctrl.query_status().state, ServiceState::Stopped);
    }

    #[test]
    fn zapret2_adapter_exposes_expected_metadata() {
        let adapter = Zapret2Adapter::new();
        let meta = adapter.metadata();
        assert_eq!(meta.id, "zapret2");
        assert_eq!(meta.version, "1.0.9");
        assert!(meta.capabilities.contains(&EngineCapability::DryRunValidation));
    }
}
