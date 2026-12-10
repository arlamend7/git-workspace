import json
import re
import tempfile
import unittest
from pathlib import Path

from package_windows import WINDOWS_CHECKSUM, WINDOWS_ZIP
from stage_pages import release_metadata, stage


class PagesTest(unittest.TestCase):
    repository = "arlamend7/git-workspace"
    site = Path(__file__).resolve().parents[1] / "site"

    def assets(self):
        return [
            {"name": name, "state": "uploaded", "size": 12}
            for name in (WINDOWS_ZIP, WINDOWS_CHECKSUM)
        ]

    def test_stages_the_public_zip_from_the_versioned_release(self):
        release = {
            "tag_name": "v0.1.0",
            "draft": False,
            "prerelease": False,
            "assets": self.assets(),
        }
        with tempfile.TemporaryDirectory() as folder:
            output = Path(folder) / "pages"
            stage(self.site, output, release_metadata(self.repository, release))
            html = (output / "index.html").read_text(encoding="utf-8")
            snippet = re.search(
                r'<script id="release-data" type="application/json">(.*?)</script>', html
            )
            self.assertIsNotNone(snippet)
            metadata = json.loads(snippet.group(1))
            self.assertEqual(metadata["version"], "v0.1.0")
            self.assertEqual(
                metadata["platforms"]["windows"]["url"],
                f"https://github.com/{self.repository}/releases/download/v0.1.0/{WINDOWS_ZIP}",
            )
            self.assertEqual(set(metadata["platforms"]), {"windows"})

    def test_incomplete_or_nonpublic_release_hides_the_download(self):
        complete = {"tag_name": "v0.1.0", "assets": self.assets()}
        for release in (
            {},
            {**complete, "assets": self.assets()[:1]},
            {**complete, "draft": True},
            {**complete, "prerelease": True},
            {**complete, "tag_name": "v0.1.0-preview"},
        ):
            with self.subTest(release=release):
                self.assertEqual(release_metadata(self.repository, release), {})
