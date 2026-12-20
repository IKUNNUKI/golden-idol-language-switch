# Golden Idol Language Switch

**English** | [简体中文](README.zh-CN.md)

An unofficial mod for **The Rise of the Golden Idol** that switches the game
between **English** and **Traditional Chinese (`zh_TW`)** at runtime.

The switch works during play, including inside open scroll-fill puzzles. Filled
phrases are preserved by stable puzzle/slot IDs, so switching language does not
reset the current puzzle.

> This is a fan-made mod. It is not affiliated with or endorsed by the game's
> developers or publishers. No game assets are included in this repository.

## Features

- Small `中文` / `EN` button in the top-right corner.
- Right-drag the button to reposition it; the position is saved between runs.
- Press `L` to toggle the language without using the mouse.
- The mod's manual refresh pass touches only core game windows that are
  currently visible.
- Hidden windows are marked as pending and refreshed when they are opened.
- Preserves filled phrases, slot IDs, slot order semantics, and puzzle state.
- Rebuilds English/Chinese scroll layouts from the game's own translation keys.
- Supports base-game and DLC scroll puzzles; dragged phrases remain usable after
  switching.
- Avoids the large frame hitch caused by rebuilding every hidden puzzle.

## Compatibility

- Game: **The Rise of the Golden Idol 1.0.2**, Godot 4.3 build.
- Supports the **Steam official build** (compiled `.gdc` scripts with `.gd.remap`)
  as well as source-based/offline builds with plain `.gd` scripts.
- Tested on Windows. The Steam/Proton user-data layout is documented in
  [`docs/INSTALL.md`](docs/INSTALL.md).
- Supported language pair: English and Traditional Chinese (`zh_TW`).
- The game's own language menu remains available; this mod adds a faster
  in-game switch.

Game updates can change script paths or signatures. If a future update breaks
the mod, compare the changed scripts with `src/` and update the overrides.

## Installation

1. Download a release zip from the Releases page, or build one with
   `python scripts/package_release.py`.
2. Extract `LanguageSwitch_Realtime` into the game's `mods` directory.
3. Start the game. The mod is loaded automatically by the game's built-in mod
   loader.

The resulting layout should look like:

```text
mods/
└── LanguageSwitch_Realtime/
    ├── mod.cfg
    └── mod.pck
```

See [`docs/INSTALL.md`](docs/INSTALL.md) for the exact Windows and Steam Proton
paths.

## Build from source

Requirements: Python 3.9 or newer. Godot is not required to build the PCK.

```bash
python scripts/build_pck.py
python scripts/package_release.py --version 1.1.0
```

Outputs:

```text
dist/
├── build/LanguageSwitch_Realtime.pck
└── GoldenIdol-LanguageSwitch-v1.1.0.zip
```

The PCK writer targets **PCK format 2 / Godot 4.3** because the shipped game
cannot load PCK format 4 produced by newer Godot versions.

## Project layout

```text
src/
└── language_switch/
    ├── mod_entry.gd              # mod loader entry point
    ├── language_switch_layer.gd  # overlay button and window-level refresh
    └── overrides/                # modified game scripts, remapped in the PCK
        ├── scroll_text.gd
        ├── thinking_ui.gd
        ├── thinking_ui_card.gd
        ├── puzzle_state_indicator.gd
        └── progress_indicator.gd
scripts/
├── build_pck.py                  # Godot 4.3-compatible PCK writer
└── package_release.py            # installable release zip
docs/
├── INSTALL.md
├── IMPLEMENTATION.md             # technical design (English)
└── IMPLEMENTATION.zh-CN.md       # technical design (Chinese)
```

## How it works

The game caches several translated strings when a scene is instantiated:

- `ScrollText` stores the translated scroll line and creates slots from it.
- `PhraseSlot` copies the phrase text from its child `Phrase`.
- `UnlockSummary` creates decorative phrase buttons once.
- The game has no runtime refresh path for these objects.

The mod keeps the original translation keys, rebuilds visible scroll layouts
when the locale changes, restores filled items by slot/item ID, refreshes only
visible windows, and defers hidden windows until they are shown. See
[`docs/IMPLEMENTATION.md`](docs/IMPLEMENTATION.md) for the full design,
failure modes, and performance measurements.

## Tests

The repository does not ship the proprietary game, so automated tests cannot be
run in a clean CI environment. The PCK build is checked by GitHub Actions.
Manual verification steps and the scenarios used during development are
documented in [`docs/TESTING.md`](docs/TESTING.md).

## License

The mod-specific code, documentation, and build scripts are licensed under the
MIT License. See [`LICENSE`](LICENSE).

Some files under `src/language_switch/overrides/` are modified versions of
scripts from the game, required for interoperability. Their original rights remain with the
game's authors. See [`NOTICE.md`](NOTICE.md) before redistributing.
