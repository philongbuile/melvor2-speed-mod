# MODLOG: Melvor Idle 2 speed mod

## Goal
A mod that makes Melvor Idle 2's simulation (gathering, crafting, combat) run faster, with a hotkey to pick the speed.
Done = installed on the user's own copy, measured faster in the real game, install/uninstall scripts in this repo.

## Setup (2026-12-22)
- Melvor Idle 2 (full game), Steam app 3218350, Windows 11 Pro 10.0.26300 x64, GTX 1050 Ti (D3D12).
- Engine: Godot `4.8.stable.mono.official` (first line of godot.log). Game logic C# in
  `data_GamesByMalcs.Melvor2_windows_x86_64/GamesByMalcs.Melvor2.dll` (net10.0). `.pck` embedded in `Melvor2.exe`.
- `um scan`: .NET application, no anti-cheat, no loader installed.
- User folder: `%APPDATA%\Games By Malcs\Melvor Idle 2\`
  - saves: `steam\<steamid>\saves\save_<uuid>.sav` (+ `.bak`)
  - log: `logs\godot.log` (older runs rotated to `godot<timestamp>.log`)
  - settings: `device_settings\override.cfg` (Godot project-settings override the game writes), `deviceSettings.json`
- Online parts: Nakama.dll (presence / cloud profiles), Steamworks. Keep the mod to local single-player.

## Prior work
Knowledge base note `games/melvor-idle-2-demo/timewarp-fast-forward.md` (demo 0.11.2-alpha.4, macOS, Godot 4.7.2):
- `GameDriver._PhysicsProcess` calls `Game.PropagateTick()` once per physics frame and ignores delta.
- So `Engine.time_scale` does nothing; raising `Engine.physics_ticks_per_second` (+ `max_physics_steps_per_frame`) speeds the game up.
- Mod loaded as a GDScript autoload from `user://` via an `[autoload]` block appended to `device_settings/override.cfg`.
- Not yet checked on the full release / Windows / Godot 4.8. That is the first task.

## Route (planned)
GDScript autoload via `override.cfg`, no game files changed, no loader. Fallback: Harmony patch via a loader.

## Journal
- 2026-12-22: repo created (github.com/philongbuile/melvor2-speed-mod). Recon done. Offline worker briefed to verify the tick model on this build and write the mod.
- 2026-12-22 (offline worker): verified the tick model on the full build and wrote the mod. Method: CIL
  disassembly of `GamesByMalcs.Melvor2.dll` with a dnfile/dncil script; pck directory and `project.binary`
  parsed from the `pck` PE section of `Melvor2.exe` (offset 0x63d8600, format 4, unencrypted). Tools and
  dumps live in the scratch folder, not here.
  - Build: `project.binary` says version `0.11.9`, subversion `alpha.7` (log: "0.11.9-alpha.7", Is Demo False).
  - `GameDriver._PhysicsProcess`: `get_Game`, null check, `Game.PropagateTick()`, ret. Delta never read. One tick per physics frame. (Same as demo.)
  - `Core.Constants..cctor`: `s_ticksPerSecond = Engine.PhysicsTicksPerSecond; TickInterval = 1000.0 / s_ticksPerSecond`. Cached once. (Same as demo.)
  - `Constants.set_TicksPerSecond` calls `Engine.set_PhysicsTicksPerSecond`, but nothing in the DLL calls it. No other Engine setter except `DisplaySettings.UpdateMaxFPS -> Engine.set_MaxFps`. No `TimeScale` or `MaxPhysicsSteps` use anywhere.
  - The Constants cctor very likely runs at startup before our autoload: `LogFactory.LogBuildInformation` reads `Constants.GameVersion` and its "Game Build Information" block is logged one second after "Logging Initialized". Inference; the mod also ignores hotkeys for 5 s after load.
  - Wall clock in the live loop: `SleepDetector` (Core/SleepDetection) sums physics `delta` in `_PhysicsProcess` and, every 5 s (Timer), compares with `Time.GetUnixTimeFromSystem()`. If wall time minus summed delta >= 10 s (MinOffset) it raises `Wake`, and `GameState.OnSleepWake` runs offline progress for the gap. Delta is 1/tps per step, so at higher tps the sum still tracks real time; only dropped steps (game cannot keep up) or a >10 s stall create a gap, and the 5 s window resets each check. Not a blocker; worth watching at x50.
  - Other wall-clock users are cosmetic or real-time by design: Mastery Guild task timers (UtcNow), TimeOfDay (Now), offline view, perf logs.
  - Time statistics (`TotalTimeSpentStatistic`, `PlaytimeStatistic`, combat time stats) add `TickInterval` per tick, so they inflate with speed.
  - `project_settings_override = user://device_settings/override.cfg` confirmed in `project.binary`. Project autoloads: three C# nodes (SmartFormatConfig, CloudConfigurationUpdater, LoggingLoader); nothing that blocks another autoload. No physics settings in project.binary, so defaults (60 tps, 8 max steps). The pck has no .gd files, but the exe contains the GDScript module (`GDScriptLanguage`, `GDScriptNativeClass` strings).
  - **Difference from the demo note:** the game rewrites `override.cfg` from scratch on every quit, not only after display changes. `LocalSettingsManager.OnApplicationExit` (called from quit, go-back and app-paused handlers) does `Display.set_WindowPosition(new Rectangle(window))`; `Rectangle` is a class and the setter compares by reference (`bne.un`), so it always fires a config change; then `SaveDeviceSettings` writes the file with `SettingsOverrideWriter` (StringWriter, only `config_version` and `[display]`) via `File.WriteAllText`. Our block is gone after every normal quit. Hence `install.ps1` must be re-run before each launch, or the mod's self-repair (flag, default off) must re-append the block after the game's write.
  - Input map (`project.binary`): Space (pause_resume, skip_animation), Enter/KP Enter (manual_eat, skip_animation), Alt+Enter and F11 (fullscreen), Ctrl+S, Ctrl+= / Ctrl+-, I, W, S, M, K, B, T, Q, backtick (debug menu), Shift, Ctrl, Meta, Alt alone (interact_with_tooltip). `[`, `]`, `\` are free. The DLL never reads `InputEventKey.Keycode` directly. Chosen hotkeys: Alt+] / Alt+[ / Alt+\ by physical key.
  - Wrote `mod/timewarp.gd`, `install.ps1`, `tests/run-tests.ps1` (92 checks pass, including byte-identical uninstall on a copy of the real override.cfg). Not yet run in game.
- 2026-12-22 20:32 (game worker): in-game test round 1 not started. Melvor2.exe (PID 19224) was already running,
  started by the user at 08:33, thieving Thug Chief; user idle ~210 s, Opera in foreground. Did not close it
  (installer refuses while it runs, and closing the user's live session needs their OK). Backups taken:
  `C:\Users\Admin\.universal-modder\backups\melvor2-saves\20261222-203152.zip` (save + .bak, taken while the game
  was saving every 10 s) and `...\melvor2-settings\20261222-203153.zip` (override.cfg sha256 69f25846...).
  Restore: `um backup restore melvor2-saves` / `um backup restore melvor2-settings` (see `um backup --help`).
- 2026-12-22 20:53-21:12 (game worker): user closed the game (process exit 20:52:57, save mtime 20:52:54).
  Fresh backups: `...\backups\melvor2-saves\20261222-205321.zip`, `...\melvor2-settings\20261222-205322.zip`.
  - Probe 1 PASS: install.ps1 (timewarp.gd sha256 2a224284..., install.ps1 f83e466a...) copied the script to
    `mods\timewarp.gd` and appended the marked [autoload] block (CRLF) after [display]; installer backup
    `override.cfg.timewarp-20261222-205330-739.bak`.
  - Launch gotchas: the Steam game has a launch-option picker (Steam log `ShowLaunchOption`); the user's own launch
    uses `--rendering-driver d3d12`. `steam://rungameid` waits on that picker with nobody to click it. Running the
    exe bare gives Vulkan/Forward Mobile, then the game hands off to Steam (`steam://run/3218350`) and quits after 7 s.
    Working launch: exe with `--rendering-driver d3d12` and env SteamAppId=SteamGameId=3218350 (what Steam sets),
    working dir = game folder. Startup is slow on this PC (~60 s to the menu, "Not Responding" during load).
  - Probe 2 PASS: `[TimeWarp] loaded (base 60 ticks/s, max 8 steps/frame, self-repair off)` in both runs
    (20:54:51 Vulkan run and 21:07 D3D12 run), no parse or autoload errors. Main menu reached, save listed.
  - Blocked at probe 3: a Windows consent prompt (PickerHost.exe PID 25460, "Let Claude turn off the screenshot
    border...") holds the foreground, so WinDrive `focus` fails and input cannot reach the game. Not answered by
    me (it is the user's permission prompt). Game PID 24232 left at the main menu, no save loaded.
  - Rule: launch Melvor2 only via exe + d3d12 arg + Steam env, never `steam://rungameid` unattended.
- 2026-12-22 21:49-22:09 (game worker): probes 3-9 done on the user's save (Thieving).
  - Hotkeys: WinDrive `key 0x12 down`, `key 0xDD`, `key 0x12 up` (VK mode) works. GDScript `print` output
    reaches godot.log late (buffered; it flushes with the C# logger), so wait or read after quit.
  - Probe 3 PASS (Citizen, 100% success, 3.00 s, clean measure from the Skill XP header): x1 151 XP / 62.1 s =
    2.43 XP/s; x10 771 XP / 32.1 s = 24.0 XP/s = 9.9x. Log x10: measured 10.0-10.1 (600 ticks/s, 30 max steps).
  - Probe 4 PASS (Thug Chief, noisy because of stuns and level-ups): x1 ~2.84 XP/s; x25 ~83-87 XP/s; x50
    4834 XP / 32.0 s = 151 XP/s (~53x). Log: x25 24.9-25.2, x50 49.8-50.3 over 46 samples. No Wake / "System
    sleep" line while sped up (one at 21:08:36 during the slow startup, before any speed change). Game CPU at x50:
    29% of one core over 5 s, Responding=True, UI drew normally. Practical max on this PC: x50 (the cap) holds.
  - INCIDENT: at x50 Thug Chief ate the last food (41 -> 0) in about a minute and the character DIED ("You died...
    all your items remain safe"). The save autosaved after it. Pressed Alt+\ and Respawn, then switched to Citizen
    (100% success, no damage) for the clean measurement. Rule: before going above x10, check food and HP; never
    leave a damaging action at x25+ unattended.
  - Probe 5 PASS: Alt+\ -> `speed x1 (60 ticks/s, max 8 steps/frame)`; x1 rate after reset 144 XP / 62.1 s =
    2.32 XP/s (baseline 2.43). Label hides after reset.
  - Probe 6: Space still pauses/resumes the action (seen in screenshots). Enter not tested (no food). Beep not
    checked (no audio capture). Label at x50 sits bottom-right over the left edge of the music icon (minor).
    The in-game clock (top right) runs fast too (2:44 pm -> 12:30 am in ~1.5 min), so TimeOfDay is tick-based.
  - Probe 7 PASS: after "Save and Quit to Desktop" override.cfg = 69f25846... (block gone, byte-identical to before).
  - Probe 8 PASS: `install.ps1 -EnableSelfRepair` (installed timewarp.gd ba27bbea...); log `self-repair on`;
    after quit the file has exactly one TimeWarp block after [display] and the log has `re-added autoload block`;
    relaunch without reinstalling logged `[TimeWarp] loaded (... self-repair on)`; second quit again one block.
    Offline progress on relaunch looked normal (+332 XP for 2 m 18 s away = 2.4 XP/s).
  - Final: game closed, mod installed with self-repair, override.cfg sha256 7bbe4ffe..., save mtime 22:08:49.
    Steam still shows the two unanswered launch-option pickers from 20:53/20:57 (left alone).
  - REFINE LATER: move the label up or left so it clears the music icon; maybe a food/HP guard that drops to x1
    when food runs out.
