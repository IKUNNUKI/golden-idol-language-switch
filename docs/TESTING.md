# Testing and verification

The game itself is proprietary and is not included here, so the repository
cannot run a fully self-contained UI test in CI. The GitHub workflow only checks
that the PCK builds successfully.

Development verification was performed against the Windows build of
**The Rise of the Golden Idol 1.0.2** with a small temporary test mod that
instantiates real game scenes and switches locale through the actual mod layer.

## Automated smoke tests

The temporary test harness was not shipped in this repository, but the cases
below cover the behavior it checked.

### 1. Mod lifecycle

- Inject the overlay into the game.
- Simulate `ProgressManager.change_screen()`.
- Confirm the overlay survives, remains under `ModManager`, and its button is
  still visible.
- Send a synthetic `L` key and confirm the locale changes.

### 2. Scroll rebuild

Use `BRIDGE_SCROLL_PUZZLE_CONTENT` with the real `ScrollText` scene and puzzle
components.

- Start in `zh_TW`; confirm 8 slots and translated text.
- Fill slot 1 with item 284 and slot 9 with item 289.
- Switch to `en`: confirm both IDs remain and text becomes `Cyril` / `car`.
- Switch back to `zh_TW`: confirm both IDs remain and text becomes
  `西里尔` / `汽车`.
- Count labels attached to slots after each switch; punctuation must not grow.

### 3. Lazy hidden windows

- Add a hidden portrait card with filled names.
- Switch language; confirm its names stay in the old language.
- Show the card; wait two frames; confirm names switch to the current language.
- Repeat with a hidden `UnlockSummary` and a hidden `ScrollText`.

### 4. Discovered window

- Open an `UnlockSummary` containing a phrase item.
- Switch language while it is open.
- Confirm the decorative phrase text changes (`汽车` to `car`) and the
  `DiscoveredLabel` changes (`已发现！` to `discovered!`).

### 5. DLC drag-and-drop

- Load an unsolved DLC scroll puzzle (`legacy_dlc/bunker` was used during
  development) with empty slots.
- Switch from Chinese to English.
- Confirm every scroll slot still appears in `DragAndDropManager`'s receiver
  list with no duplicates.
- Start a drag from an inventory phrase whose color matches an empty slot and
  release over that slot.
- Confirm the phrase is accepted and the slot's `slotted_id` matches the
  dragged phrase ID.

### 6. Steam official build compatibility

The same PCK must work on the Steam export, where game scripts are compiled to
`.gdc` and reached through `.gd.remap` files.

- Confirm the PCK contains `res://shared/ui/.../*.gd.remap` entries pointing to
  `res://language_switch/overrides/...gd`.
- Run the scroll test on the Steam build: the `ScrollText` node must report
  `language_switch_managed` and switching must rebuild the paragraph text as
  well as the phrases.
- Confirm `progress_indicator.gd`, `thinking_ui.gd`, and `thinking_ui_card.gd`
  nodes still refresh through the layer's direct base-script fallback even
  though the engine cached those scripts before mods loaded.

### 7. Performance

A temporary benchmark instantiated six `ScrollText` puzzles with eight slots
each, one visible and five hidden. It measured wall-clock time from
`TranslationServer.set_locale()` through the deferred refresh pass.

The final implementation was in the tens of milliseconds on the development
machine, down from roughly one second in the first version. Treat the numbers as
relative, not as a guaranteed frame budget.

## Manual release checklist

Before publishing a release:

1. Build the PCK with `python scripts/build_pck.py`.
2. Install it into a clean mods folder and test on both the Steam official
   build and a source-based/offline build if available.
3. Launch the game and confirm the log contains `Loaded mod`.
4. Switch languages in the main menu, a scenario, an open scroll puzzle, a
   portrait puzzle, and an open discovered window.
5. Right-drag the language button, restart the game, and confirm the position
   is restored. Resize the window and confirm the button remains reachable.
6. Close and reopen a puzzle after switching; confirm the current language.
7. Restart the game and confirm the selected language persists.
8. Verify no original game files were modified.
