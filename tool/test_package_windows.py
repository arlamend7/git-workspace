import hashlib
import tempfile
import unittest
from pathlib import Path
from zipfile import ZipFile

from package_windows import REQUIRED_FILES, WINDOWS_CHECKSUM, WINDOWS_ZIP, package


class WindowsPackageTest(unittest.TestCase):
    def test_package_includes_assets_plugins_runtime_and_matching_checksum(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            bundle = root / "release"
            output = root / "out"
            files = (*REQUIRED_FILES, "data/flutter_assets/AssetManifest.bin", "plugin.dll")
            for name in files:
                file = bundle / name
                file.parent.mkdir(parents=True, exist_ok=True)
                file.write_text(name, encoding="ascii")

            package(bundle, output)

            archive = output / WINDOWS_ZIP
            with ZipFile(archive) as zipped:
                self.assertEqual(set(zipped.namelist()), set(files))
                self.assertIsNone(zipped.testzip())
            digest = hashlib.sha256(archive.read_bytes()).hexdigest()
            self.assertEqual(
                (output / WINDOWS_CHECKSUM).read_text(encoding="ascii"),
                f"{digest}  {WINDOWS_ZIP}\n",
            )

    def test_rejects_missing_runtime_and_empty_asset_tree(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / "data/flutter_assets").mkdir(parents=True)
            with self.assertRaisesRegex(ValueError, "vcruntime140.*flutter_assets"):
                package(root, root.parent / "out")
