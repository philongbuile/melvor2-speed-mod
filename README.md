# Melvor Idle 2 Speed Mod (TimeWarp)

A mod that makes Melvor Idle 2 (Godot 4 / C#) run its simulation faster: x2, x3, x5, x10, x25 or x50,
switched with hotkeys. No game files are changed.

> Status: works in game. Tested on Melvor Idle 2 0.11.9-alpha.7 (Steam, Windows 11): measured x10, x25 and
> x50 in the game's own XP rate; self-repair checked across quits. See `STATUS.md` and `MODLOG.md`.

> **Disclaimer:** this is an unofficial fan mod. It is not affiliated with, endorsed by or supported by
> Games By Malcs or Jagex. Melvor Idle and RuneScape are trademarks of their respective owners. Use it at
> your own risk, on single-player saves only, and back up your saves first.

This repository holds only the mod's own files. It contains no game code or assets: the mod runs on your
own installed copy of the game.

## How it works

The game advances one tick per Godot physics frame and ignores the frame's length. The mod raises the
engine's physics frame rate (`Engine.physics_ticks_per_second`), so more ticks run each real second. It is
a small GDScript file that Godot loads at startup through the game's own settings-override file
(`override.cfg` in your user folder).

## Install

1. Quit the game.
2. In this folder, run:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\install.ps1
   ```

   This copies `mod\timewarp.gd` to `%APPDATA%\Games By Malcs\Melvor Idle 2\mods\` and adds a marked block
   to `%APPDATA%\Games By Malcs\Melvor Idle 2\device_settings\override.cfg` (a backup of that file is made
   first, next to it, named `override.cfg.timewarp-<time>.bak`). Running it again does no harm.
3. Start the game. A line `[TimeWarp] loaded` appears in `logs\godot.log`.

**The game rewrites `override.cfg` every time it quits**, which removes the mod's line. Install with
`-EnableSelfRepair` (recommended; checked in game) and the mod puts its line back each time the game closes:

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1 -EnableSelfRepair
```

Without it, run `install.ps1` again before each launch.

## Uninstall

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Uninstall
```

Removes only the mod's block from `override.cfg` and deletes `mods\timewarp.gd`. Speeds go back to normal
the next time the game starts.

## Hotkeys

| Keys      | Action                              |
|-----------|-------------------------------------|
| `Alt + ]` | faster (1, 2, 3, 5, 10, 25, 50)     |
| `Alt + [` | slower                              |
| `Alt + \` | back to normal speed (x1)           |

The keys are matched by position (the two keys right of `P`, and the one above `Enter` on a US keyboard),
so they work on other layouts too. `AltGr` does not count. Hotkeys are ignored for the first 5 seconds after
the game starts. The game always starts at x1. A small label in the bottom-right corner shows the speed and
the measured speed while it is above x1.

## Notes and limits

- **Single-player only.** Use it on your own local saves. Do not use it with anything online.
- **Watch your food in combat and Thieving.** Everything speeds up, including damage taken. At x50 a full
  stack of food can run out in about a minute, and your character dies.
- Back up your saves (`%APPDATA%\Games By Malcs\Melvor Idle 2\steam\<id>\saves\`) before first use.
- High speeds need CPU time. If the game cannot keep up, it runs slower than asked; the label and log show
  the real speed.
- In-game time statistics (playtime, time spent fighting, etc.) count game ticks, so they grow faster too.
  The in-game clock also runs faster. Offline progress and Mastery Guild task timers use the real clock
  and are not sped up.
- If the game does not load the mod after you changed display settings or quit, run `install.ps1` again.

## License

[PolyForm Noncommercial License 1.0.0](LICENSE.md). You may use, change and share this mod for any
noncommercial purpose. Commercial use is not permitted.

Required Notice: Copyright (c) 2026 philongbuile (https://github.com/philongbuile/melvor2-speed-mod)
