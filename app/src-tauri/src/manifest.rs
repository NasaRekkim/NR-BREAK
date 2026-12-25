use std::collections::HashMap;

/// Parses a standard `sha256sum` manifest (`<64-hex>  <filename>`) into a map
/// keyed by file basename (lowercase hex digest).
pub fn parse_sha256sums(content: &str) -> HashMap<String, String> {
    let mut map = HashMap::new();
    for line in content.lines() {
        let trimmed = line.trim();
        if trimmed.is_empty() || trimmed.starts_with('#') {
            continue;
        }
        let mut parts = trimmed.splitn(2, char::is_whitespace);
        let Some(hash_raw) = parts.next() else {
            continue;
        };
        let Some(name_raw) = parts.next() else {
            continue;
        };
        let hash = hash_raw.trim().to_ascii_lowercase();
        if hash.len() != 64 || !hash.chars().all(|c| c.is_ascii_hexdigit()) {
            continue;
        }
        let name = name_raw.trim().trim_start_matches('*');
        let leaf = name.rsplit(['/', '\\']).next().unwrap_or(name).trim();
        if !leaf.is_empty() {
            map.insert(leaf.to_string(), hash);
        }
    }
    map
}

pub fn verify_digest_entry(manifest: &str, filename: &str, actual_hex: &str) -> Result<(), String> {
    let entries = parse_sha256sums(manifest);
    let expected = entries
        .get(filename)
        .ok_or_else(|| format!("Manifest does not contain SHA-256 entry for '{}'", filename))?;
    let actual = actual_hex.trim().to_ascii_lowercase();
    if actual != *expected {
        return Err(format!(
            "SHA-256 mismatch for '{}': expected {}, got {}",
            filename, expected, actual
        ));
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_and_verifies_sha256sums_manifest() {
        let hash = "9f03a077ddf22cc5704176bd5c2bcbf54246f83bf3f04d001301f91e2408ed2d";
        let manifest = format!(
            "# comment\n{}  NR-BREAK-v2.0.0-portable.zip\n{} *dist/NR-BREAK-v2.0.0-keenetic.tar.gz\n",
            hash, hash
        );
        let parsed = parse_sha256sums(&manifest);
        assert_eq!(parsed.get("NR-BREAK-v2.0.0-portable.zip").map(String::as_str), Some(hash));
        assert_eq!(
            parsed
                .get("NR-BREAK-v2.0.0-keenetic.tar.gz")
                .map(String::as_str),
            Some(hash)
        );
        assert!(verify_digest_entry(&manifest, "NR-BREAK-v2.0.0-portable.zip", hash).is_ok());
        assert!(verify_digest_entry(
            &manifest,
            "NR-BREAK-v2.0.0-portable.zip",
            "0000000000000000000000000000000000000000000000000000000000000000"
        )
        .is_err());
        assert!(verify_digest_entry(&manifest, "missing.zip", hash).is_err());
    }
}
