import json
import re
import struct
import tempfile
import unittest
from pathlib import Path

from package_windows import WINDOWS_ZIP
from stage_pages import release_metadata, stage


class PagesTest(unittest.TestCase):
    repository = "arlamend7/git-workspace"
    site = Path(__file__).resolve().parents[1] / "site"

    def test_stages_brand_assets_for_browsers_and_link_previews(self):
        base_url = "https://arlamend7.github.io/git-workspace/"
        preview = "branding/social-preview.png"
        with tempfile.TemporaryDirectory() as folder:
            output = Path(folder) / "pages"
            stage(self.site, output, {})
            html = (output / "index.html").read_text(encoding="utf-8")
            self.assertIn(f'rel="canonical" href="{base_url}"', html)
            self.assertIn(f'property="og:image" content="{base_url}{preview}"', html)
            self.assertIn('name="twitter:card" content="summary_large_image"', html)
            for asset, size in {
                "favicon.png": (32, 32),
                "apple-touch-icon.png": (180, 180),
                "branding/git-workspace.png": (128, 128),
                preview: (1200, 630),
            }.items():
                with self.subTest(asset=asset):
                    data = (output / asset).read_bytes()
                    self.assertEqual(data[:8], b"\x89PNG\r\n\x1a\n")
                    self.assertEqual(struct.unpack(">II", data[16:24]), size)

    def assets(self, archive=WINDOWS_ZIP):
        checksum = archive + ".sha256"
        return [
            {"name": name, "state": "uploaded", "size": 12}
            for name in (archive, checksum)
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
            self.assertIn('src="branch-flow.webp"', html)
            for font in ("Geist.ttf", "SpaceGrotesk.ttf", "SpaceMono-Regular.ttf"):
                self.assertIn(f'url("fonts/{font}")', html)
                self.assertTrue((output / "fonts" / font).is_file())
            self.assertEqual(
                (output / "branch-flow.webp").read_bytes(),
                (self.site / "branch-flow.webp").read_bytes(),
            )
            self.assertIn(f'href="https://github.com/{self.repository}/releases"', html)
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

    def test_links_macos_and_linux_independently_of_windows(self):
        macos = "Git-Workspace-macOS-universal.dmg"
        linux = "Git-Workspace-Linux-x64.tar.gz"
        for archives in ((macos,), (linux,), (macos, linux, WINDOWS_ZIP)):
            with self.subTest(archives=archives):
                release = {
                    "tag_name": "v0.1.0",
                    "assets": [
                        asset for archive in archives for asset in self.assets(archive)
                    ],
                }
                metadata = release_metadata(self.repository, release)
                self.assertEqual(metadata["version"], "v0.1.0")
                self.assertEqual(
                    {item["url"] for item in metadata["platforms"].values()},
                    {
                        f"https://github.com/{self.repository}/releases/download/v0.1.0/{archive}"
                        for archive in archives
                    },
                )

    def test_skips_a_platform_with_a_missing_empty_or_unuploaded_asset(self):
        macos = "Git-Workspace-macOS-universal.dmg"
        archive, checksum = self.assets(macos)
        for macos_assets in (
            [archive],
            [archive, {**checksum, "size": 0}],
            [{**archive, "state": "new"}, checksum],
        ):
            with self.subTest(macos_assets=macos_assets):
                metadata = release_metadata(
                    self.repository,
                    {"tag_name": "v0.1.0", "assets": self.assets() + macos_assets},
                )
                self.assertEqual(set(metadata["platforms"]), {"windows"})

    def test_incomplete_or_nonpublic_release_omits_the_direct_download(self):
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
