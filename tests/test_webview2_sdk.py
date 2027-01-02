import importlib.util
import io
import pathlib
import tarfile
import unittest
import zipfile

spec = importlib.util.spec_from_file_location("sdk", pathlib.Path(__file__).resolve().parents[1] / "scripts" / "verify-webview2-sdk.py")
sdk = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sdk)


class SDKTests(unittest.TestCase):
    def fixture(self, corrupted=False):
        crate, package = io.BytesIO(), io.BytesIO()
        with tarfile.open(fileobj=crate, mode="w:gz") as tar, zipfile.ZipFile(package, "w") as nuget:
            for arch in sdk.ARCHES:
                for leaf in sdk.FILES:
                    data = f"{arch}/{leaf}".encode()
                    member = tarfile.TarInfo(f"webview2-com-sys-{sdk.CRATE_VERSION}/{arch}/{leaf}")
                    member.size = len(data)
                    tar.addfile(member, io.BytesIO(data))
                    nuget.writestr(f"build/native/{arch}/{leaf}", b"wrong" if corrupted and arch == "x64" else data)
            nuget.writestr("LICENSE.txt", b"Microsoft Corporation fixture")
        return crate.getvalue(), package.getvalue()

    def test_exact_files_and_license(self):
        matches, path, text = sdk.compare_sdk(*self.fixture())
        self.assertEqual(len(matches), 9)
        self.assertEqual(path, "LICENSE.txt")
        self.assertEqual(text, b"Microsoft Corporation fixture")

    def test_mismatch_rejected(self):
        with self.assertRaisesRegex(ValueError, "No byte-identical"):
            sdk.compare_sdk(*self.fixture(corrupted=True))


if __name__ == "__main__":
    unittest.main()
