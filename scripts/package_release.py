#!/usr/bin/env python3
"""Build the PCK and package a ready-to-install release zip."""

from __future__ import annotations

import argparse
import hashlib
import zipfile
from pathlib import Path

from build_pck import REPO_ROOT, build_pck

DEFAULT_VERSION = "1.0.1"
FIXED_DATE_TIME = (2026, 12, 1, 0, 0, 0)
MOD_FOLDER = "LanguageSwitch_Realtime"


def add_file(archive: zipfile.ZipFile, source: Path, archive_name: str) -> None:
    info = zipfile.ZipInfo(archive_name, FIXED_DATE_TIME)
    info.compress_type = zipfile.ZIP_DEFLATED
    info.external_attr = 0o644 << 16
    archive.writestr(info, source.read_bytes())


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--version", default=DEFAULT_VERSION)
    parser.add_argument("--output", type=Path, default=None)
    args = parser.parse_args()

    version = args.version
    dist = REPO_ROOT / "dist"
    pck = dist / "build" / "LanguageSwitch_Realtime.pck"
    build_pck(REPO_ROOT / "src", pck)

    output = args.output or dist / f"GoldenIdol-LanguageSwitch-v{version}.zip"
    output.parent.mkdir(parents=True, exist_ok=True)

    with zipfile.ZipFile(output, "w", zipfile.ZIP_DEFLATED) as archive:
        add_file(archive, REPO_ROOT / "mod.cfg", f"{MOD_FOLDER}/mod.cfg")
        add_file(archive, pck, f"{MOD_FOLDER}/mod.pck")
        add_file(archive, REPO_ROOT / "LICENSE", "LICENSE")
        add_file(archive, REPO_ROOT / "NOTICE.md", "NOTICE.md")
        add_file(archive, REPO_ROOT / "docs" / "INSTALL.md", "INSTALL.md")

    digest = hashlib.sha256(output.read_bytes()).hexdigest()
    print(f"Packaged {output}")
    print(f"Size:  {output.stat().st_size} bytes")
    print(f"SHA256: {digest}")


if __name__ == "__main__":
    main()
