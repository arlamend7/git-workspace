"""Stage the Git Workspace landing page with links for a complete public release."""

import argparse
import json
from pathlib import Path
import re
import shutil

from package_windows import WINDOWS_CHECKSUM, WINDOWS_ZIP

PLATFORM_ASSETS = {
    "windows": (WINDOWS_ZIP, WINDOWS_CHECKSUM, "Windows 11 · x64 portable ZIP"),
    "macos": (
        "Git-Workspace-macOS-universal.dmg",
        "Git-Workspace-macOS-universal.dmg.sha256",
        "Apple Silicon and Intel · universal DMG",
    ),
    "linux": (
        "Git-Workspace-Linux-x64.tar.gz",
        "Git-Workspace-Linux-x64.tar.gz.sha256",
        "Linux · x64 archive",
    ),
}
RELEASE_PLACEHOLDER = '<script id="release-data" type="application/json">{}</script>'
STABLE_TAG = re.compile(r"v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)")


def release_metadata(repository: str, release: dict) -> dict:
    if not re.fullmatch(r"[A-Za-z0-9-]+/[A-Za-z0-9_.-]+", repository):
        raise ValueError("Expected a GitHub owner/repository name.")

    tag = release.get("tag_name")
    if release.get("draft") or release.get("prerelease"):
        return {}
    if not isinstance(tag, str) or not STABLE_TAG.fullmatch(tag):
        return {}

    names = {
        asset.get("name")
        for asset in release.get("assets", [])
        if asset.get("state") == "uploaded" and asset.get("size", 0) > 0
    }
    release_root = f"https://github.com/{repository}/releases"
    platforms = {
        platform: {
            "url": f"{release_root}/download/{tag}/{archive}",
            "detail": detail,
        }
        for platform, (archive, checksum, detail) in PLATFORM_ASSETS.items()
        if {archive, checksum}.issubset(names)
    }
    if not platforms:
        return {}
    return {
        "version": tag,
        "notesUrl": f"{release_root}/tag/{tag}",
        "platforms": platforms,
    }


def stage(source: Path, target: Path, metadata: dict) -> None:
    html = (source / "index.html").read_text(encoding="utf-8")
    if html.count(RELEASE_PLACEHOLDER) != 1:
        raise ValueError("The landing page must contain one release data placeholder.")
    payload = json.dumps(metadata).replace("<", r"\u003c")
    release_script = RELEASE_PLACEHOLDER.replace("{}", payload)
    shutil.copytree(source, target)
    shutil.copytree(Path(__file__).resolve().parents[1] / "assets" / "fonts", target / "fonts")
    (target / "index.html").write_text(
        html.replace(RELEASE_PLACEHOLDER, release_script), encoding="utf-8"
    )


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("target", type=Path)
    parser.add_argument("--repository", required=True)
    parser.add_argument("--release-json", required=True, type=Path)
    args = parser.parse_args()
    try:
        release = json.loads(args.release_json.read_text(encoding="utf-8"))
        stage(args.source, args.target, release_metadata(args.repository, release))
    except (OSError, ValueError) as error:
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    main()
