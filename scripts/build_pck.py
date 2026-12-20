#!/usr/bin/env python3
"""Build a Godot 4.3-compatible PCK for the language switch mod.

The game (The Rise of the Golden Idol, build 1.0.2) ships with Godot 4.3.
Godot 4.4+ writes PCK format version 4, which 4.3 cannot load. This script
writes the older format 2 directly so the build does not depend on a specific
Godot editor executable.

Usage:
    python scripts/build_pck.py
    python scripts/build_pck.py --output dist/LanguageSwitch_Realtime.pck
"""

from __future__ import annotations

import argparse
import hashlib
import struct
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_SOURCE = REPO_ROOT / "src"
DEFAULT_OUTPUT = REPO_ROOT / "dist" / "build" / "LanguageSwitch_Realtime.pck"

# Official Steam builds ship scripts compiled to .gdc with a "<path>.gd.remap"
# redirect. A loose .gd at the original path is ignored in that case, so each
# override lives in the mod's own namespace and is wired in by overriding the
# remap file. The same PCK also works for source-based/offline builds.
SCRIPT_REMAPS: dict[str, str] = {
    "shared/ui/scroll_text/scroll_text.gd": "language_switch/overrides/scroll_text.gd",
    "shared/ui/thinking_ui/thinking_ui.gd": "language_switch/overrides/thinking_ui.gd",
    "shared/ui/thinking_ui/thinking_ui_card/thinking_ui_card.gd": "language_switch/overrides/thinking_ui_card.gd",
    "shared/ui/puzzle_status_indicator/puzzle_state_indicator.gd": "language_switch/overrides/puzzle_state_indicator.gd",
    "shared/ui/progress_indicator/progress_indicator.gd": "language_switch/overrides/progress_indicator.gd",
}

PCK_FORMAT_VERSION = 2
ENGINE_VERSION = (4, 3, 0)
HEADER_SIZE = 100
PATH_ALIGNMENT = 4
DATA_ALIGNMENT = 16


def align(value: int, boundary: int) -> int:
    return (value + boundary - 1) // boundary * boundary


def collect_files(source: Path) -> list[tuple[str, bytes]]:
    if not source.is_dir():
        raise SystemExit(f"Source directory does not exist: {source}")

    files: dict[str, bytes] = {}
    for path in sorted(source.rglob("*")):
        if path.is_file():
            relative = path.relative_to(source).as_posix()
            files[relative] = path.read_bytes()

    for original_path, override_path in SCRIPT_REMAPS.items():
        if override_path not in files:
            raise SystemExit(f"Missing override script for remap: {override_path}")
        remap = f'[remap]\n\npath="res://{override_path}"\n'.encode("utf-8")
        files[original_path + ".remap"] = remap

    if not files:
        raise SystemExit(f"No files found under: {source}")
    return [(relative, files[relative]) for relative in sorted(files)]


def build_pck(source: Path, output: Path) -> None:
    entries = collect_files(source)

    offsets: list[int] = []
    cursor = 0

    for _relative_path, data in entries:
        cursor = align(cursor, DATA_ALIGNMENT)
        offsets.append(cursor)
        cursor += len(data)

    directory = bytearray()
    for index, (relative_path, data) in enumerate(entries):
        raw_path = ("res://" + relative_path).encode("utf-8")
        padded_path = raw_path + b"\0" * ((PATH_ALIGNMENT - len(raw_path) % PATH_ALIGNMENT) % PATH_ALIGNMENT)
        directory += struct.pack("<I", len(padded_path))
        directory += padded_path
        directory += struct.pack("<QQ", offsets[index], len(data))
        directory += hashlib.md5(data).digest()
        directory += struct.pack("<I", 0)

    data_start = align(HEADER_SIZE + len(directory), DATA_ALIGNMENT)

    header = struct.pack(
        "<4sIIIIIQ16II",
        b"GDPC",
        PCK_FORMAT_VERSION,
        ENGINE_VERSION[0],
        ENGINE_VERSION[1],
        ENGINE_VERSION[2],
        0,
        data_start,
        *([0] * 16),
        len(entries),
    )
    assert len(header) == HEADER_SIZE

    output.parent.mkdir(parents=True, exist_ok=True)
    with output.open("wb") as handle:
        handle.write(header)
        handle.write(directory)
        handle.write(b"\0" * (data_start - handle.tell()))

        for index, (_relative_path, data) in enumerate(entries):
            expected = data_start + offsets[index]
            if handle.tell() < expected:
                handle.write(b"\0" * (expected - handle.tell()))
            if handle.tell() != expected:
                raise RuntimeError("PCK alignment error")
            handle.write(data)

    digest = hashlib.sha256(output.read_bytes()).hexdigest()
    print(f"Built {output}")
    print(f"Files: {len(entries)}")
    print(f"Size:  {output.stat().st_size} bytes")
    print(f"SHA256: {digest}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=DEFAULT_SOURCE, help="Directory whose .gd files are packed")
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT, help="Output .pck path")
    args = parser.parse_args()

    build_pck(args.source.resolve(), args.output.resolve())


if __name__ == "__main__":
    main()
