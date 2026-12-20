# Contributing

Thanks for helping improve the language switch mod.

## Scope

This project targets the runtime English / Traditional Chinese switch for
The Rise of the Golden Idol 1.0.2 (Godot 4.3). Changes that depend on a
different game version should state the tested build explicitly.

## Before changing an overridden script

Files under `src/language_switch/overrides/` are based on game scripts.
`scripts/build_pck.py` maps each original game script path to its override with a
`.gd.remap` entry, which is required for the Steam official build. When
updating one:

1. Keep the original script's behavior intact.
2. Mark mod-specific additions with a short comment explaining why they exist.
3. Re-check that a normal, non-language-switch playthrough is unaffected.
4. Update the relevant section in `docs/IMPLEMENTATION.md` and
   `docs/IMPLEMENTATION.zh-CN.md`.

Do not add game assets, extracted scenes, translations, or save files to the
repository.

## Build

```bash
python scripts/build_pck.py
python scripts/package_release.py --version X.Y.Z
```

The PCK writer must continue to produce **format 2** for Godot 4.3. Do not
replace it with an editor export from a newer Godot version.

## Manual checks

At minimum, verify:

- the button appears and survives a scenario transition;
- English and Chinese scroll layouts have the expected word order;
- filled phrases survive a language switch;
- sentence punctuation does not accumulate after repeated switches;
- hidden windows refresh when opened;
- no original game files are touched.

## Pull requests

Include:

- what changed and why;
- game version/build tested;
- reproduction steps for the original bug;
- screenshots only if they do not contain copyrighted material you cannot
  redistribute.
