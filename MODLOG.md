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
