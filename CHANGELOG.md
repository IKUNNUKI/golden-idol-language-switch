# Changelog

## 1.0.1 - 2026-12-02

### Features

- Right-drag the language button to reposition it.
- Persist the button position in `user://language_switch_ui.cfg`.
- Keep the position usable after resizing the game window.

## 1.0.0 - 2026-12-01

Initial public release.

### Features

- Runtime English / Traditional Chinese (`zh_TW`) toggle.
- Compact `中文` / `EN` button in the top-right corner.
- `L` keyboard shortcut.
- Preserves filled phrases and puzzle state across language changes.
- Refresh only currently visible core game windows.
- Deferred refresh for hidden windows when they are opened.
- English and Chinese scroll layouts are rebuilt from the game's translation
  keys, including slot order, widths, and type colors.

### Fixes included before the first public release

- Kept the overlay alive across scenario changes by parenting it to `ModManager`
  instead of the SceneTree root.
- Refreshed character names in the correct order (phrase before slot) to avoid a
  one-language lag or inverted result.
- Refreshed decorative phrases and labels inside an open discovered window.
- Removed stale punctuation labels from reused slots to stop sentence-ending
  punctuation accumulating on every switch.
- Reused slot/phrase nodes and disabled redundant automatic retranslation in
  scroll subtrees to reduce switching stalls.

### Compatibility

- The Rise of the Golden Idol 1.0.2.
- Godot 4.3 PCK format 2.
