# Third-party and game-code notice

This repository is an unofficial, fan-made compatibility mod for
**The Rise of the Golden Idol**.

It is not affiliated with, endorsed by, or sponsored by the game's developers,
publishers, or rights holders. Game names and trademarks belong to their
respective owners.

## Game code

The following files are modified versions of scripts shipped with the game:

```text
src/shared/ui/scroll_text/scroll_text.gd
src/shared/ui/thinking_ui/thinking_ui.gd
src/shared/ui/thinking_ui/thinking_ui_card/thinking_ui_card.gd
src/shared/ui/puzzle_status_indicator/puzzle_state_indicator.gd
src/shared/ui/progress_indicator/progress_indicator.gd
```

They are included only to provide runtime interoperability with the game's
existing translation and UI systems. The original portions remain the property
of their respective authors and are **not** relicensed by this repository.

The MIT License in `LICENSE` applies to the mod-specific additions, the
standalone overlay, build tooling, and documentation. If you redistribute
this repository or a built PCK, keep this notice and do not represent the game
code as your own.

## Game assets

No game data, translations, artwork, audio, fonts, scenes, or other proprietary
assets are included in this repository or its release archives. The build
process only packs the GDScript files under `src/`.

## Removal

If a rights holder requests removal of the modified game scripts, remove the
`src/shared/ui/` directory and the corresponding files from any published
release.
