# GoreBoxUtils

A modular collection of sandbox utilities for **GoreBox** (F2Games) â€” physics, object,
GoreDoll, environment and replay tools behind a single native-feeling settings panel.

The mod is written entirely in Lua against the game's **MoonSharp-based modding API**.
It adds no DLLs, no executable patches and no asset overrides: `safeMode` stays `true` in
`info.json`, so the mod only ever touches what the official API exposes.

| | |
|---|---|
| Mod version | 1.0.0 |
| GoreBox version | V1.16.5.x / Update 2.1.0.x (â€œGoreBox Animosityâ€, default Steam branch) |
| API | MoonSharp Lua (see [docs/api-research.md](docs/api-research.md)) |
| Runtime dependency | none |
| Safe mode | `true` â€” no game file modification |
| License | MIT |

---

## Features

Five feature modules, each independently switchable in the mod's own **System** page.

### Physics
- Gravity multiplier (the build default is captured and restored on unload, never compounded).
- Runtime **discovery** of rope / wire / constraint components. Component names are candidates
  that are probed against the live scene; only fields the build actually reports are read or
  written. If the build exposes none of them, the panel says so instead of showing dead buttons.
- Link strength multiplier, applied relative to the values captured at scan time.
- Break / sever connections (clear the link field, or remove the joint component when the build
  has no writable link field).
- `Physic.IgnoreCollision` helper for the current target vs. the player character.
- `GameObject.ClearObjects()` shortcut for wiping Lua-spawned objects.

### Objects
- Save a target (or every target) as a named collection â€” spawn path + position + rotation + scale.
- Re-spawn a collection through `GameObject.Instantiate` / `InstantiateLocal` / `Create`.
- Export / import collections as JSON from the log.
- Duplicate (`GameObject.Copy`), freeze / unfreeze (`Rigidbody.isKinematic`, probed per object),
  reset transform to the remembered baseline.

### GoreDolls
- Doll enumeration by name / team (`GameObject.FindAllByComponent("GoreDollMaster")`).
- Pose capture and replay: every child `Transform` is stored as
  `(path, localPosition, localRotation, localScale)` and restored through `Transform.Find`.
  Works on any ragdoll regardless of the build's internal pose system.
- Behaviour writes onto `GoreDollMaster`: `Paralyzed`, `Mute`, `Infected`, `Condition`,
  `Blood`, `Dizzyness`, `Resistance`, `Team`.
- Actions: `Knockout`, `WakeUp`, `KnockoutTimed`, `Choke`, `DropWeapon`, `SetRandomScale`,
  `AssignRandomSkin`.
- `DamageSystem.TakeDamage` bridge for scripted damage.

### Sandbox
- Time of day and day speed (`EnvironmentMaster.Time`, `MinutesPerSecond`).
- Weather presets, navmesh regeneration, scene load (`EnvironmentMaster.LoadScene`).
- RCV2 spawn path (`PlayerMaster.SpawnablePath`) and tool-mode index (`PlayerMaster.RCV2Mode`).
- Player flags: creator mode, invisibility, infinite ammo / stamina, noclip permission,
  ignored-by-AI, HUD hiding, movement speed, ragdoll, emote.
- Mark position / return to mark (`Player.Teleport`).

### Replay
A transform-level recorder and player â€” **not** a video encoder:

- Sample position / rotation / scale / active flag of the tracked objects at 1â€“60 Hz into a
  bounded ring buffer (600 frames).
- Scrub and replay with looping, restoring the camera parameters captured before playback.
- Punch a scene back into a recorded state, or scrub between two states.

### Interface
- One dark panel: category rail, searchable setting list, toggle switches, sliders with numeric
  readouts, text fields and a description line under every setting.
- Configurable hotkey (default `F8`).
- System page: live API compatibility report, config backend, per-module health and enable /
  disable switches, the mod log.
- Configuration persists through Unity PlayerPrefs (or the mod folder, if the build allows
  file writes) and is restored on load.

---

## Installation

### Windows (Steam)
1. Download `dist/GoreBoxUtils.zip` from the
   [releases page](https://github.com/hdhw/GoreBoxUtils/releases) or build it yourself with
   `python tools/build.py`.
2. Extract it into:
   ```
   %USERPROFILE%\AppData\LocalLow\F2Games\GoreBox\Mods\
   ```
   You must end up with `Mods\GoreBoxUtils\info.json` â€” **not**
   `Mods\GoreBoxUtils\GoreBoxUtils\info.json`.
3. Launch GoreBox. The mods system scans that folder at startup.
4. In game, press `F8` to open the panel.

On Windows you can also run the installer, which does the copy for you:

`powershell
powershell -ExecutionPolicy Bypass -File tools\install.ps1
`

It installs Mods\\GoreBoxUtils plus an optional Mods\\GBUS_SelfTest probe folder, and
replaces an existing install atomically so a failed copy can never leave the mod half-written.
The same layout applies on Linux/macOS; see
[the wiki paths](https://gorebox.wiki/mods/install-pc/) for the LocalLow equivalents.

### Android
Push the folder to `/data/com.F2Games.GBDE/files/Mods/` with ZArchiver or ADB. The mod uses the
same file layout on both platforms; the UI is built on the game's IMGUI API so it renders on
touch devices too.

### Verify the install
Open the in-game console (enable Creator Mode first, `/openConsole`) and run the bundled probe:

```lua
dofile(File.GetModRoot() .. "/../GBUS_SelfTest/self_test.lua")
```

Or simply open the panel and look at the **System** page: it prints how many API symbols it could
resolve, which are missing, and which modules initialised.

---

## Development

```powershell
# 1. tests (no game required - uses the bundled mock API)
python -m pip install lupa
python tests/run_tests.py

# 2. package the mod
python tools/build.py
```

The test suite boots `main.lua` against `tests/mock_gorebox.lua`, a hand-written mock of the
documented API, then drives the game hooks and asserts:

- capability probing and graceful degradation (a second scenario boots the mod with **no game API
  at all**),
- settings validation, search indexing and JSON round-trips,
- configuration save / load / restore,
- every action in every module (physics, objects, GoreDolls, sandbox, replay),
- the UI hotkey, every category rendering, and empty search results,
- module enable / disable, event-bus error isolation, and unload cleanup.

See [docs/testing.md](docs/testing.md) for the full checklist, including what still needs to be
verified inside the real game.

### Project layout

```
GoreBoxUtils/
â”œâ”€â”€ info.json                 mod manifest (name, mainScript, safeMode, ...)
â”œâ”€â”€ icon.png                  mod.io / Steam listing image
â”œâ”€â”€ main.lua                  loader + game hooks
â”œâ”€â”€ src/
â”‚   â”œâ”€â”€ core/                 capabilities, env facade, logging, json, registry,
â”‚   â”‚                         target resolver, settings, persistence, events
â”‚   â”œâ”€â”€ physics/              JointBridge (runtime discovery) + Physics module
â”‚   â”œâ”€â”€ objects/              Collections + Objects module
â”‚   â”œâ”€â”€ goredolls/            GoreDoll module
â”‚   â”œâ”€â”€ sandbox/              Sandbox module
â”‚   â”œâ”€â”€ replay/               Replay module
â”‚   â”œâ”€â”€ ui/                   Theme, Widgets, Window
â”‚   â””â”€â”€ config/               Settings model, Definitions, Store, Actions
â”œâ”€â”€ tests/                    mock GoreBox API + Python runner
â”œâ”€â”€ tools/                    self-test probe + build script
â””â”€â”€ docs/                     API research, features, compatibility, testing, architecture
```

Adding a feature means adding a file under `src/`, one `Registry.register` block in `main.lua`,
and the setting definitions in `src/config/Definitions.lua`. Nothing else in the mod needs to
change. See [docs/architecture.md](docs/architecture.md).

---

## Design rules this project follows

1. **No assumed APIs.** Every symbol the mod uses is resolved at runtime through
   `Core.Capabilities`; a feature whose dependencies are absent is reported as unavailable
   rather than faked. Nothing is hardcoded that has not been verified against the documented
   surface or the game build.
2. **Errors never reach the game.** Registry calls, event handlers and every game call are
   wrapped in `pcall`; a module that repeatedly throws is disabled and logged.
3. **No background loops.** Modules only receive ticks; the tick is a fixed 30 Hz fan-out and
   modules that need a different rate throttle internally. Nothing polls while the panel is closed.
4. **No leaks.** Baselines, frozen-object tables and recordings are capped; `OnUnload` restores
   gravity, movement speed and unfreezes objects before dropping every reference.
5. **Nothing outside the API.** Only `PlayerPrefs` or the mod's own folder is written, and
   `safeMode` stays `true`.

---

## Credits

API surface verified against:

- the GoreBox in-game Mods documentation (extracted from the shipped build),
- published Lua definition files (`Sillerstone/gorebox-modding-api-definitions`),
- the community modding API documentation (`gorebox-modding.github.io/gorebox_modding_api`),
- existing community mods (`vqbish/GoreBox-Explorer`, `GapAPK/Console-GoreBox-Mod`).

See [docs/api-research.md](docs/api-research.md) for the full provenance of every symbol used.


