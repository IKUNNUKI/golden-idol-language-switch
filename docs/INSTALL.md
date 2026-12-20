# Installation

> Version 1.1.0 supports both the Steam official build (scripts compiled to
> `.gdc` with `.gd.remap` redirects) and source-based/offline builds with plain
> `.gd` scripts.

## Windows

1. Close the game.
2. Open the game's user-data directory:

   ```text
   %APPDATA%\The Rise of the Golden Idol\mods
   ```

   This is usually:

   ```text
   C:\Users\<your-name>\AppData\Roaming\The Rise of the Golden Idol\mods
   ```

3. Extract the `LanguageSwitch_Realtime` folder so its files are laid out as:

   ```text
   mods\LanguageSwitch_Realtime\mod.cfg
   mods\LanguageSwitch_Realtime\mod.pck
   ```

4. Start the game.

The game creates the `mods` directory automatically the first time it starts.
Do not confuse this with `AppData\Roaming\Godot\app_userdata`; this game uses a
custom user directory (`AppData\Roaming\The Rise of the Golden Idol`).

## Steam / Proton (Linux)

The game uses Steam app id `3324020`. For the default Steam installation:

```text
~/.steam/steam/steamapps/compatdata/3324020/pfx/drive_c/users/steamuser/AppData/Roaming/The Rise of the Golden Idol/mods
```

On some systems the library is under `~/.local/share/Steam/...`. Adjust the
Steam library path if the game is installed elsewhere.

## Usage

- Click the small `中文` or `EN` button in the upper-right corner.
- Or press `L`.
- Right-drag the button to move it; the position is remembered.
- The selected language is written through the game's normal settings path.
- The mod does not replace or modify `game.pck`.

## Verify the installation

The game writes a log under the user-data directory:

```text
logs/godot.log
```

Look for lines similar to:

```text
Loaded mod "LanguageSwitch_Realtime"
Mod "English / Traditional Chinese Live Switch" set up
```

If those lines are absent, the folder layout is wrong or the mod is disabled.

## Uninstall

Close the game and remove the `LanguageSwitch_Realtime` folder from `mods`.
The game's language button and settings will remain unchanged.
