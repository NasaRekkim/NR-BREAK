# Dependency audit review

The initial RustSec audit of NR-BREAK v2.1 preparation reported four vulnerabilities in zbus 5.19.0 and zvariant 5.15.1. The lockfile was regenerated using Cargo with zbus 5.19.3 and zvariant 5.15.2; the follow-up audit passed. See [audit](https://github.com/NasaRekkim/NR-BREAK/actions/runs/53193259715).
 
The first audit also reported maintenance notices for zbus_names, zvariant and zvariant_derive, and a yanked field-offset release. A passing vulnerability audit is not a claim that the full dependency graph is maintained or safe on every target. Do not ignore these warnings; review the target-specific dependency chains and upstream fixes before stable release. Do not update to incompatible major versions purely to suppress a warning.

The SBOM is a lockfile inventory, inclusive of multiple targets and tooling; it does not prove which crates are linked into a particular binary. The exact upstream binary redistribution obligations remain subject to review.
