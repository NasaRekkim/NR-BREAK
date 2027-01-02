import hashlib
import importlib.util
import io
import pathlib
import tarfile
import tempfile
import unittest
import zipfile

spec = importlib.util.spec_from_file_location("notices", pathlib.Path(__file__).resolve().parents[1] / "scripts" / "package-rust-notices.py")
notices = importlib.util.module_from_spec(spec)
spec.loader.exec_module(notices)


class NoticeTests(unittest.TestCase):
    def test_webview2_sdk_notice_in_both_archives(self):
        left, right = io.BytesIO(), io.BytesIO()
        p = dict(name="webview2-com-sys", version="0.39.1")
        with zipfile.ZipFile(left, "w") as a, zipfile.ZipFile(right, "w") as b:
            row = notices.add_webview2_sdk_notice(p, notices.WEBVIEW2_CRATE_SHA256, a, b)
            self.assertIsNone(notices.add_webview2_sdk_notice(dict(name="other"), "", a, b))
            with self.assertRaisesRegex(ValueError, "Unreviewed WebView2"):
                notices.add_webview2_sdk_notice(p, "bad", a, b)
        for buf in (left, right):
            with zipfile.ZipFile(buf) as z:
                self.assertEqual(hashlib.sha256(z.read(row["path"])).hexdigest(), notices.WEBVIEW2_NOTICE_SHA256)
                self.assertIn("native/webview2-com-sys-0.39.1/WebView2-SDK-origin.json", z.namelist())

    def test_selectors_canonical_mpl_text(self):
        buf = io.BytesIO()
        package = dict(name="selectors", version="0.41.0", license="MPL-2.0")
        with zipfile.ZipFile(buf, "w") as z:
            row = notices.add_canonical_mpl_notice(package, [], "selectors-0.41.0", z)
            self.assertIsNotNone(row)
            self.assertEqual(row["sha256"], notices.MPL_TEXT_SHA256)
            self.assertIsNone(notices.add_canonical_mpl_notice(package, ["LICENSE"], "selectors-0.41.0", z))
            self.assertIsNone(notices.add_canonical_mpl_notice(dict(package, version="0.42.0"), [], "other", z))
        with zipfile.ZipFile(buf) as z:
            data = z.read(row["path"])
            self.assertEqual(hashlib.sha256(data).hexdigest(), notices.MPL_TEXT_SHA256)
            self.assertIn(b"Mozilla Public License Version 2.0", data)

    def test_exact_notice_and_sources_and_checksum_rejection(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            registry = root / "registry"
            crate_dir = registry / "src" / "index" / "example-1.0.0"
            crate_dir.mkdir(parents=True)
            cache = registry / "cache" / "index"
            cache.mkdir(parents=True)
            archive = cache / "example-1.0.0.crate"
            content = b"example copyright\n"
            with tarfile.open(archive, "w:gz") as tar:
                for path, data in [("example-1.0.0/LICENSE-MPL", content), ("example-1.0.0/src/lib.rs", b"test")]:
                    info = tarfile.TarInfo(path)
                    info.size = len(data)
                    tar.addfile(info, io.BytesIO(data))
            digest = hashlib.sha256(archive.read_bytes()).hexdigest()
            source = "registry+https://github.com/rust-lang/crates.io-index"
            lock = root / "Cargo.lock"
            lock.write_text(f'[[package]]\nname="example"\nversion="1.0.0"\nsource="{source}"\nchecksum="{digest}"\n')
            package = dict(id="example", name="example", version="1.0.0", source=source,
                           manifest_path=str(crate_dir / "Cargo.toml"), license="MPL-2.0", license_file=None)
            all_meta = dict(packages=[package], workspace_members=[])
            windows = dict(resolve=dict(nodes=[dict(id="example")]))
            out = root / "out"
            sources = root / "sources.zip"
            rows = notices.collect_notices(all_meta, windows, lock, out, sources)
            self.assertTrue(rows[0]["windows_resolved"])
            with zipfile.ZipFile(out / "RUST-DEPENDENCY-NOTICES.zip") as z:
                self.assertEqual(z.read("crates/example-1.0.0/LICENSE-MPL"), content)
            with zipfile.ZipFile(sources) as z:
                self.assertEqual(z.read("crates/example-1.0.0.crate"), archive.read_bytes())
            with archive.open("ab") as f:
                f.write(b"altered")
            with self.assertRaisesRegex(ValueError, "checksum mismatch"):
                notices.collect_notices(all_meta, windows, lock, out, sources)


if __name__ == "__main__":
    unittest.main()
