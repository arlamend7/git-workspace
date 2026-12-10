"""Package the complete Flutter Windows x64 release directory."""

import argparse
import hashlib
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

WINDOWS_ZIP = "Git-Workspace-Windows-x64.zip"
WINDOWS_CHECKSUM = WINDOWS_ZIP + ".sha256"
REQUIRED_FILES = (
    "git_workspace.exe",
    "flutter_windows.dll",
    "msvcp140.dll",
    "vcruntime140.dll",
    "vcruntime140_1.dll",
    "data/app.so",
    "data/icudtl.dat",
)


def package(bundle: Path, output: Path) -> None:
    bundle = bundle.resolve()
    output = output.resolve()
    if output == bundle or bundle in output.parents:
        raise ValueError("Archive output must be outside the release bundle.")

    missing = [name for name in REQUIRED_FILES if not (bundle / name).is_file()]
    assets = bundle / "data/flutter_assets"
    if not any(path.is_file() for path in assets.rglob("*")):
        missing.append("data/flutter_assets/")
    if missing:
        raise ValueError(f"Incomplete Windows bundle: {', '.join(missing)}")

    files = sorted(path for path in bundle.rglob("*") if path.is_file())
    output.mkdir(parents=True, exist_ok=True)
    archive = output / WINDOWS_ZIP
    with ZipFile(archive, "w", compression=ZIP_DEFLATED) as zipped:
        for file in files:
            zipped.write(file, file.relative_to(bundle).as_posix())
    with ZipFile(archive) as zipped:
        if zipped.testzip() is not None:
            raise ValueError("Windows archive failed its CRC check.")

    digest = hashlib.sha256()
    with archive.open("rb") as source:
        for chunk in iter(lambda: source.read(1024 * 1024), b""):
            digest.update(chunk)
    (output / WINDOWS_CHECKSUM).write_bytes(
        f"{digest.hexdigest()}  {WINDOWS_ZIP}\n".encode("ascii")
    )


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("bundle", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    try:
        package(args.bundle, args.output)
    except (OSError, ValueError) as error:
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    main()
