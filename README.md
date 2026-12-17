# HELLDIVERS Vita – Third Person

> **Beta (v1.0-beta).** Single player has been tested on real hardware.
> Multiplayer is still largely untested: expect issues in co-op and please report them.

A taiHEN plugin that turns **HELLDIVERS on PS Vita** into an over-the-shoulder
third-person shooter, in the style of HELLDIVERS 2.

Inspired by the PC mod *Third Person Overhaul – HD2 Experience* (Nexus Mods,
by yukrsrs). This is an independent Vita implementation and contains no code
from that mod.

## Features

- Over-the-shoulder camera in missions **and** while walking around the Super Destroyer
- Right stick turns and tilts the camera; left stick moves relative to the camera
- Firing (R), grenades and stratagems go where the camera faces; your helldiver
  turns to the view before the first shot; the Vita's built-in auto-aim still works
- Run freely and sprint when you're not shooting, like HELLDIVERS 2
- Stratagem menu (L) works standing still
- Compass strip at the top of the HUD, in the game's own font (north = up on the map)
- Exosuits: higher, further camera that swings behind the mech; the right stick
  turns the mech and its guns fire where the camera looks
- Jump pack: the camera rises and pulls back with the jump
- Hellpod drop stays top-down until you climb out
- Camera collision with walls; on the ship it also stays over walkable floor,
  so it can't slip out through the windows
- View distance capped at 60 m on missions (the levels have no distance LODs,
  so drawing to the horizon costs too much on the Vita), hidden by:
  - a sky gradient, a sun by day and stars at night
  - fog over the last stretch before the limit, in **each level's own haze
    colour** (read from its shading environment; per-planet fallback colours)
- HUD markers behind the camera are hidden instead of being mirrored onto the screen
- Map panning stays north-up while the map is open
- Smooth switch back to the original camera for ship menus, cutscenes and when you're dead
- Gameplay is unchanged: enemy behaviour, spawns, respawns and the "stay together" rule
  still use the original top-down view, running invisibly, so co-op behaves as normal
- Nothing on the memory card is modified

## Requirements

- PS Vita with HENkaku/Enso (taiHEN)
- HELLDIVERS, US digital release **PCSA00134**, with the latest update installed

## Install

1. Copy `hd1_tpv.suprx` to `ur0:tai/` (or `ux0:tai/` if that is where your `config.txt` is).
2. Add these lines at the **very end** of `config.txt`:
   ```
   *PCSA00134
   ur0:tai/hd1_tpv.suprx
   ```
3. Restart the Vita.

To uninstall, remove those two lines and restart.

The plugin writes `ux0:data/tpv_log.txt`. On a game version it doesn't
recognise it changes nothing, logs `SKIPPED` or `not hooking`, and saves the
game's scripts as `ux0:data/tpv_original_*.bin` so support can be added.

## Controls

| Input | Action |
|---|---|
| Left stick | Move (relative to the camera) |
| Right stick | Turn / tilt the camera |
| R | Fire: your helldiver turns to face the view first, then shoots |
| L (hold) | Stratagem menu, also when standing still |
| In an exosuit | Right stick turns the mech, R fires straight away |
| Everything else | Unchanged |

## How it works

The plugin hooks LuaJIT's `lua_loadx` inside the game's eboot (offset `0x8b1e`,
checked against the expected instructions before hooking). When the game loads
`lua/managers/camera_manager.lua` or `lua/components/input_component.lua`, and
only if they are exactly the versions this mod was made for (size + FNV-1a
hash), it substitutes patched bytecode.

The camera keeps the game's original top-down camera running as an invisible
"gameplay view". All screen-based gameplay rules (`is_position_inside_frustum`
and friends) project onto that, while the rendered camera is placed behind
the local helldiver.

Camera settings are at the top of `patches/camera_manager.patch` (`TPV = { ... }`):
distance, height, shoulder offset, field of view, look speed, pitch limits,
view distance, fog, sky, sun, stars, compass, mech and jump-pack settings, and
`in_ship` / `aim_on_look` / `debug_haze` switches.

The sky, fog, sun and stars are see-through rectangles drawn with a world GUI
just inside the view distance (the game has no sky assets: it was only ever
seen from above). HUD markers are fixed by wrapping `Camera.world_to_screen` so
points behind the third-person view land off-screen.

The plugin also ships `hd1_tpv_nosky.suprx`, the same mod without the sky and
fog, as a fallback.

## Building from source

The repository holds only the mod's own code; the game's scripts are not
included. You need your own copies of the two original scripts. Run the plugin
once and it saves them to `ux0:data/tpv_original_0.bin` and `_1.bin` when it
sees a version it doesn't know (or extract them from your own decrypted copy of
the game).

Requirements: Windows, Python 3, Visual Studio with C++ tools, and
[VitaSDK](https://vitasdk.org) (default `C:\vitasdk`).

```powershell
.\get-tools.ps1              # downloads luajit-decompiler-v2, builds LuaJIT 2.0 (32-bit)
# put tpv_original_0.bin and tpv_original_1.bin in .\originals\
.\build.ps1                  # decompile -> apply patches -> offline tests -> build plugin
```

Output: `dist\hd1_tpv.suprx`, plus `dist\hd1_tpv_control.suprx`, a diagnostic
build that swaps in the original scripts recompiled with no changes.

| Path | What |
|---|---|
| `plugin/src/main.c` | taiHEN plugin (hook, version checks, log) |
| `plugin/gen_scripts.py` | embeds compiled bytecode + expected original hashes |
| `patches/*.patch` | the mod's changes to the two game scripts |
| `tools/test_tpv.lua` | offline tests against engine stand-ins (run by `build.ps1`) |
| `tools/apply_patch.py` | strict patch applier |
| `tools/*bundle*.py`, `tools/re_*.py` | Bitsquid bundle and eboot analysis helpers |

## License

The mod's own code is released under the [MIT License](LICENSE). This does not
cover HELLDIVERS itself or the game's scripts.

## Credits

- [LuaJIT](https://luajit.org) by Mike Pall
- [luajit-decompiler-v2](https://github.com/marsinator358/luajit-decompiler-v2) by marsinator358
- [VitaSDK](https://vitasdk.org) and [taiHEN](https://github.com/yifanlu/taiHEN)
- HELLDIVERS © Arrowhead Game Studios / Sony Interactive Entertainment. This is
  an unofficial fan mod.
