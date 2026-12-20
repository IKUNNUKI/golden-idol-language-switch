# Implementation

This document describes how the mod provides a runtime English/Traditional
Chinese switch in a Godot 4.3 game that was not designed to refresh cached
puzzle text at runtime.

## Constraints

The shipped game:

- is a Godot 4.3 export (`The Rise of the Golden Idol 1.0.2`);
- uses its own `user://mods` loader, which mounts `.pck` or `.zip` files with
  Godot's resource-pack API;
- builds scroll-fill puzzles from translated text keys at scene load;
- caches the resulting text in several different controls;
- has no public API for rebuilding an already-instantiated puzzle.

The mod therefore works as a resource overlay plus a small runtime layer.

```text
mod.pck
├── language_switch/mod_entry.gd
├── language_switch/language_switch_layer.gd
├── language_switch/overrides/*.gd    # modified game scripts
└── shared/ui/.../*.gd.remap          # redirect original paths to the overrides
```

## Official Steam build compatibility

The Steam build is a normal Godot export: every script is compiled to a `.gdc`
binary-tokens file and the original `.gd` path exists only as a `.gd.remap`
file that points to the `.gdc`. A mod that ships a loose `.gd` at the original
path is therefore ignored on the official build, even though it works on
source-based/offline builds that keep plain `.gd` files.

The build script handles this by keeping the modified scripts under
`res://language_switch/overrides/` and generating a `.gd.remap` for every
overridden game script path, pointing at the override. The PCK loader mounts
the mod after the base pack, so the mod's remap replaces the game's remap.

Three UI scripts (`thinking_ui.gd`, `thinking_ui_card.gd`, and
`progress_indicator.gd`) are referenced by autoloads that run before
`ModManager` mounts mod PCKs, so the engine has already cached the original
scripts by the time the remap could take effect. The refresh layer therefore
also recognizes nodes still running those base scripts and refreshes their
labels directly (`update_progress_visually()`, the inventory label, and card
titles). All other overridden scripts, including `ScrollText` and
`puzzle_state_indicator.gd`, are loaded after mods mount and use the remap.

## Runtime architecture

```mermaid
flowchart TD
    A[ModManager loads mod.pck] --> B[mod_entry.gd]
    B --> C[CanvasLayer parented to ModManager]
    C --> D[LanguageSwitchLayer]
    D --> E[Top-right 中文 / EN button]
    D --> F[Hidden-window visibility watchers]
    D --> G[Visible-window refresh pass]
    G --> H[Phrase / PhraseSlot]
    G --> I[UnlockSummary]
    G --> J[Thinking / status UI]
    K[ScrollText] --> L[Own dirty flag and rebuild]
```

### Why the overlay is parented to `ModManager`

`ProgressManager.change_screen()` in the game frees the **last child of the
SceneTree root** as the previous screen. The first version of this mod added its
CanvasLayer to the root, making it the last child. Entering a scenario therefore
freed the overlay; the button and the `L` shortcut disappeared.

The overlay is now parented to the persistent `ModManager` autoload instead.
A fallback places it at the front of the root if `ModManager` is unavailable.

## Why the game text goes stale

`ScrollText` is the core of the game's fill-in-the-blank puzzles. During scene
instantiation it does roughly this:

1. Receive a translation key through the exported `text` property.
2. Replace it with `tr(key)`.
3. Parse `[id=...]` tokens from the translated string.
4. Create phrase slots and plain labels in the translated word order.

The original script does not retain the key and does not listen for
`NOTIFICATION_TRANSLATION_CHANGED`. Reopening a scene works only because a new
scene instance is created in the new locale.

A second cache exists in `PhraseSlot`: it copies text from a child `Phrase` into
its button. If the slot is refreshed before the phrase, it copies the previous
language. This caused the reported "first switch does nothing, later switches
lag by one language" behavior.

`UnlockSummary` has a third cache: it creates `DecorativePhrase` buttons once
and never updates them.

## ScrollText rebuild pipeline

The overridden `scroll_text.gd` (shipped as
`language_switch/overrides/scroll_text.gd` and remapped from
`shared/ui/scroll_text/scroll_text.gd`) keeps the source key and adds a
language lifecycle.

### Source retention

```gdscript
var _source_text: String
var _source_extra_segments: Array[String]

func _set_text(value: String) -> void:
    _source_text = value
    text = tr(value)
```

`_source_text` is the key, not the translated result. It survives any number of
switches.

### Visibility and dirty state

`NOTIFICATION_TRANSLATION_CHANGED` marks the scroll as dirty. A visible scroll
requests a deferred rebuild. A hidden scroll waits until its
`visibility_changed` signal reports that it is visible again.

This avoids rebuilding every hidden thinking-card window after a switch.

### Node reuse

Before rebuilding, the old slots are detached from the old segment tree. The
dictionary `slot_id -> PhraseSlot` is retained. During token parsing, a slot with
the same ID is reused rather than instantiated from `PhraseSlotScene`.

Reusing these nodes is important because each slot owns a `Phrase`, a
`Draggable`, a `PuzzlePiece`, drop receivers, and font/layout state.

Before a reused slot is attached to the new text, all children except the
phrase `Button` are removed. This is required because punctuation after a slot
(for example the `.` in English) is attached as an extra `Label` child of the
slot. Without this cleanup, every switch added another punctuation mark.

### Restoration by IDs

The filled-item map is captured before the rebuild:

```gdscript
saved_slots[slot_id] = slot.slotted_id
```

After the new token stream creates the new order:

1. For each saved slot, update the child `Phrase` text from the item database.
2. Call `PhraseSlot.use_phrase()` to copy the new text into the slot button.
3. Reconnect each `PuzzleComponent` to the new drop receiver.
4. Reapply segment visibility.
5. Call `puzzle.validate()` once.

No item is restored by visual position, so English and Chinese word-order
differences do not swap names or objects.

### Re-registering drop receivers

Reusing a slot requires detaching it from the old segment. Removing a node from
the tree calls `_exit_tree()` on its descendants, and `DropReceiver` unregisters
itself there. Godot does not call `_ready()` again when the slot is added to the
new segment, so the slot still looked correct (including its color and accepted
tags) but was invisible to drag-and-drop hit testing.

After every rebuild, all current slot receivers are therefore removed from and
registered again with `DragAndDropManager`. Newly created slots and reused slots
end up with exactly one registration each.

### Automatic retranslation is disabled inside ScrollText

The reconstructed labels already contain translated text. Leaving Godot's
automatic retranslation enabled caused the engine to traverse thousands of
generated labels during `TranslationServer.set_locale()`, even though the mod
was about to rebuild them.

The scroll subtree sets:

```gdscript
auto_translate_mode = Control.AUTO_TRANSLATE_MODE_DISABLED
```

All content is still generated with `tr()` from the retained source keys.

## Window-level refresh

`language_switch_layer.gd` walks the SceneTree two frames after a locale change.
The delay allows scroll rebuilds and layout work to finish.

### Visible windows

For a visible node, the layer refreshes the relevant cached state:

| Node | Action |
| --- | --- |
| `ScrollText` | skipped; it owns its rebuild |
| `Phrase` | update text/font from item ID |
| `PhraseSlot` | update child phrase first, then copy to slot |
| `UnlockSummary` | refresh decorative phrases and "discovered!" labels |
| Thinking/status/progress UI | call its refresh method if available |

### Hidden windows

For a hidden `CanvasItem`, the layer does not refresh its subtree. It attaches a
`visibility_changed` callback to the highest hidden node it encounters. When
that node becomes visible, it is disconnected and the subtree is refreshed once.

This is deliberately based on **visibility**, not on node names or scene type, so
portrait cards, phrase grids, popup summaries, and future containers all follow
the same rule.

### UnlockSummary identification

Summary popups can have duplicate node names when several are stacked. The
implementation identifies summaries by the `show_summary()` method rather than
by `node.name`.

Decorative phrase buttons are mapped in creation order to the summary's
`item_ids` array, then rebuilt from `Phrase.get_tr_key()`. Hypothetical phrases
receive the same trailing question mark treatment as the original UI.

## Performance

The initial implementation rebuilt every ScrollText after every switch and then
walked the entire slot tree a second time. A development benchmark with six
scroll puzzles (one visible, eight slots each) produced:

| Version | Switch to English | Switch to Chinese |
| --- | ---: | ---: |
| Full rebuild, global refresh | 723 ms | 1033 ms |
| Visible-only + node reuse | 238 ms | 326 ms |
| Disable redundant auto-translation | 69 ms | 91 ms |

Measurements are wall-clock time from `TranslationServer.set_locale()` through
the deferred refresh pass in a headless run. Absolute numbers vary by machine;
the relative reduction is the relevant result.

The remaining cost is mainly the visible puzzle rebuild and font layout, not the
hidden windows.

## Button positioning

The overlay button can be moved with a right-mouse drag. The button normally
uses right-anchored offsets, so the first drag converts it to absolute
coordinates inside the full-screen overlay. While dragging, the position is
clamped to the viewport and a short `_process` poll tracks the right mouse
button, which keeps dragging reliable even when the cursor leaves the button.

The release position is stored as a normalized `Vector2` in
`user://language_switch_ui.cfg`. On startup it is restored and re-expanded
against the current viewport, so the button remains reachable after a window
resize. Left-click toggling and the `L` shortcut are unchanged.

## PCK compatibility

The game ships with Godot 4.3. PCK files produced by Godot 4.4+ use pack format
version 4, which 4.3 rejects. `scripts/build_pck.py` writes format 2 directly:

- header size 100 bytes;
- `GDPC` magic;
- format version `2`;
- engine version `4.3.0`;
- path records padded to 4 bytes;
- file offsets aligned to 16 bytes;
- MD5 digest per file.

The build does not require a Godot executable.

## Failure cases considered

- **Scene transition frees the overlay**: parent it to a persistent autoload.
- **Locale change before a scroll is ready**: ignore notifications until the
  script has completed initialization, then rebuild from the retained key.
- **Hidden puzzle switched while closed**: mark dirty, rebuild on visibility.
- **Filled phrase lost after reorder**: restore by slot ID, never by position.
- **Name slot copies old language**: update the phrase child before the slot.
- **Punctuation accumulation**: remove non-button children from reused slots.
- **Duplicate summary names**: detect by method, not name.
- **Godot 4.7 PCK incompatible with 4.3**: write format 2 in Python.

## Known limitations

- Only English and Traditional Chinese are supported by the toggle.
- The game's native language menu handles other locales; this mod does not
  lazily refresh every custom UI for those languages.
- Godot's built-in labels still receive the engine-wide translation
  notification. The lazy policy applies to the mod-managed cached puzzle
  content, which is the expensive part.
- Future game updates can rename scripts or change method signatures. The
  overridden files must then be re-diffed against the game version.
- The mod intentionally relies on the game's own mod loader and settings path.
