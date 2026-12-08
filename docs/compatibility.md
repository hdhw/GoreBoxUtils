# Compatibility

## Supported builds

| Branch | Status |
|---|---|
| GoreBox Animosity (default Steam branch) | **Targeted.** Verified against build 25187180 / Update 2.1.0.x. |
| GoreBox 27 (beta, multiplayer) | **Untested.** The Lua API is present, but GoreBox 27 is a separate codebase; run `tools/self_test.lua` there before trusting any feature. |
| Android | Layout-compatible. The panel is built on the game's IMGUI API, which renders on touch devices. Untested on hardware. |

## Version drift

The mod does not pin a game version. At startup it resolves each documented symbol and records
whether it is present, unreadable-but-assumed, or missing. A new patch that removes or renames
something turns that feature off in the UI instead of crashing. The System page tells you exactly
which symbol failed.

Checking compatibility yourself:

```lua
dofile(File.GetModRoot() .. "/../GBUS_SelfTest/self_test.lua")
```

Or `GoreBoxUtilsDiagnostics()` from the console, which logs the same probe results plus per-module
health.

## API symbols the mod depends on

Required for the mod to load at all:

- `File.DoFile` (or `dofile` / `loadfile` as fallbacks)
- `Debug.Log` (optional — the mod prints if absent)

Required by feature (each has a documented fallback):

| Module | Required | Fallback if absent |
|---|---|---|
| Physics | `Physic.Gravity`, `Physic.IgnoreCollision`, `GameObject.FindAllByComponent`, `Component.GetFields`, `Component.SetField` | Gravity scaling, collision ignore and joint tools report unavailable |
| Objects | `GameObject.Copy`, `GameObject.Instantiate`, `GameObject.GetSpawnPath`, `Transform.Position`, `GameObject.Destroy` | Duplicate / save / /load / freeze report unavailable |
| GoreDolls | `GameObject.FindAllByComponent`, `GameObject.GetGoreDollMaster`, `Transform.GetChild/Find` | Doll list and pose tools report unavailable |
| Sandbox | `EnvironmentMaster`, `PlayerMaster`, `Player.GetLocal` | Environment / spawn / player controls report unavailable |
| Replay | `Transform.Position`, `Transform.Rotation`, `Transform.LocalScale` | Recording is refused with a reason |
| UI | `GUI.ButtonRect`, `GUI.BeginArea`, `GUI.EndArea`, `GUI.BeginScrollView`, `GUI.EndScrollView`, `GUI.LabelRect`, `GUI.ToggleRect`, `GUI.SliderRect`, `GUI.TextField` | Window does not draw (logged) |
| Config | `File.GetPlayerPrefsStr/SetPlayerPrefsStr` or `File.ExportFile/ImportFile` | Settings work for the session but do not persist; System page shows “none” |
| Hotkey | `Input.GetKeyDown` | Hotkey inert; open the panel from the mods list / any other route |

## Optional symbols

`SceneManager`, `Main`, `Rect`, `Server`, `LayerMask`, `Time.GetRealTimeMs` are probed when
available and reported on the System page. Nothing breaks without them.

## Known incompatibilities

- **Two mods that both call `GameObject.ClearObjects()` or set `Physic.Gravity`** can fight over
  world state. GoreBoxUtils restores what it changed on unload, but a mod that also overrides
  gravity every frame will win. Disable one of the two.
- **Object-name-based replay matching** breaks if another mod renames props. Re-record.
- **Mods that scan for joint components** (this one) will see wires created by others and vice
  versa. Use “Break connections” deliberately.

## Security / trust

- `safeMode: true` — the mod never writes to the game install, only to PlayerPrefs or its own
  folder.
- No network calls, no `Server.SendServerEvent`, no `GameObject.RPC`, no file access outside the
  mod folder.
- `unloadOnError: true` — a critical Lua error unloads the mod instead of taking the game with it.