# Feature reference

Every control in the panel, what it does, which API it needs, and what happens when that API is
missing. Read it as the mod's user manual.

## Target selection (shared)

Every physics / object / GoreDoll / replay action operates on the *current target*. Four modes:

| Mode | How it works | Requires |
|---|---|---|
| Nearest to player | `Transform.Position` of each candidate vs `Player.GetLocal().GetCharacter().Position` | `GameObject.FindAllByTag`, `Player.GetLocal` |
| Look direction ray | `Physic.Raycast(origin, Transform.Forward, maxDistance, LayerMask)` | `Physic.Raycast` |
| By name / tag | `GameObject.FindByName` + `GameObject.FindAllByTag`, else a name-substring scan | `GameObject.FindByName` |
| All spawned objects | `GameObject.FindAllByTag("Untagged")` | `GameObject.FindAllByTag` |

**Search radius** limits the nearest / ray distance. **Name / tag filter** is a case-insensitive
substring match.

If a strategy's API is missing, the strategy still appears in the dropdown but the action reports
“no target selected” rather than failing silently.

## Physics

| Control | Effect | Notes |
|---|---|---|
| Gravity multiplier | Scales `Physic.Gravity` | The world default is captured at startup and multiplied, so 0.5 → 0.5 → restore never compounds. Restored on unload. |
| Link strength multiplier | Multiplies the break-force style fields found on the discovered connections | Applies relative to the values captured at scan time, per object. |
| Keep scanning for connections | Re-probes the scene | Off = the last scan result stands; the initial scan happens at module init and on scene change. |
| Re-scan connections now | Forces a discovery pass and re-arms the strength baseline | Reports how many component types were found. |
| Break connections | Clears the link field on every discovered connection; if no link field is writable, removes the joint component | Reports the number affected. |
| Clear spawned objects | `GameObject.ClearObjects()` | Marked advanced, and destructive. |

Discovery is literal: `JointBridge` prints exactly which components and which fields it found. A
build with no joint components gets the message “no rope/wire/joint components found in this
build”, and the strength / break controls stay listed but report zero affected.

## Objects

| Control | Effect | Requires |
|---|---|---|
| Save target as collection | Appends `{ spawnPath, position, rotation, scale, name }` for every current target to the named collection | `GameObject.GetSpawnPath`, `Transform.Position` |
| Load collection | `GameObject.Instantiate(path)` per entry, then restores the stored transform | `GameObject.Instantiate` (falls back to `GameObject.Create`) |
| Export collections to clipboard | JSON in the log, formatted for re-import | `Debug.Log` |
| Duplicate target | `GameObject.Copy(target)` | `GameObject.Copy` |
| Freeze / unfreeze target | `Rigidbody.isKinematic` on the target or its children | `GameObject.GetComponent`, `Component.SetField` |
| Reset target transform | Restores the position / rotation / scale captured the first time the mod saw the object | `Transform.Position`, `Transform.Rotation`, `Transform.LocalScale` |

Collections are stored in `Collections.data` and, if `File.ExportFile` is available, can be
exported / imported as JSON from the log.

## GoreDolls

| Control | Effect | Requires |
|---|---|---|
| Doll name / team filter | Narrows the list | `GameObject.FindAllByComponent("GoreDollMaster")` |
| Capture pose | Serialises every child `Transform` under the doll into the named pose slot | `Transform.GetChild`, `Transform.LocalPosition/LocalRotation/LocalScale` |
| Apply stored pose | Restores each bone through `Transform.Find(name)`, falling back to `GetChild(index)` | same |
| Paralyzed / Mute / Infected / Condition / Blood | Writes `GoreDollMaster` fields when the doll is targeted | `GameObject.GetGoreDollMaster` |
| Knockout selected doll | `GoreDollMaster.Knockout()` | `GameObject.GetGoreDollMaster` |
| Wake up selected doll | `GoreDollMaster.WakeUp()` | same |
| Take Damage (DamageSystem bridge) | `DamageSystem.TakeDamage(damage, bleed, dismember)` via `CallMethod` | `GameObject.GetDamageSystem` / `AddDamageSystem` |

Pose capture depth is capped at 12 levels and 2048 bones so a pathological hierarchy cannot hang
the frame.

## Sandbox

| Control | Effect | Requires |
|---|---|---|
| Time of day | `EnvironmentMaster.Time` | `EnvironmentMaster` |
| Minutes per second | `EnvironmentMaster.MinutesPerSecond` | same |
| Rain / Thunder / Snow + Apply environment | `EnvironmentMaster.SetWeather(time, cycle, enq, Rain, HasThunder, Snow)` | same |
| Load scene | `EnvironmentMaster.LoadScene(name)` — reloads the level | same |
| Regenerate navmesh | `EnvironmentMaster.GenerateNavMesh()` | same |
| RCV2 spawn path + Set | `PlayerMaster.SpawnablePath` | `PlayerMaster` |
| Tool mode index | `PlayerMaster.RCV2Mode` — a raw index, the layout is game-defined | `PlayerMaster` |
| Creator mode, Invisible, Infinite ammo, Infinite stamina, Noclip permission, Ignored by AI, Hide game HUD | `PlayerMaster` flags | `PlayerMaster` |
| Movement speed | `PlayerMaster.Speed`; the value captured at load is restored on unload | `PlayerMaster` |
| Apply player flags live | Rewrites the flags every module tick while enabled | `PlayerMaster` |
| Mark position / Return to mark | `Player.Teleport(position)` with the stored mark | `Player.GetLocal` |
| Hide game HUD | Convenience for screenshots | `PlayerMaster.HideUI` |

## Replay

| Control | Effect |
|---|---|
| Sample rate | Frames per second captured, 1–60 |
| Start / stop recording | Samples the current target set into the ring buffer (600 frames max) |
| Play / pause | Writes recorded transforms back onto live objects by name |
| Loop playback | Restarts when the last frame is reached |
| Clear recording | Drops every frame |

Playback matches recorded objects by the name reported by `Target.describe`, so the same set of
objects must be present. The camera state captured when recording started is restored on
dispose.

Scope: this records and replays **transforms**. It is not a video encoder, does not hook the
render pipeline, and does not touch the game's own console motion commands.

## Interface

| Control | Effect |
|---|---|
| Toggle hotkey | Unity key name passed to `Input.GetKeyDown`; default `F8` |
| Remember window position | Saves `ui.posX` / `ui.posY` in the config |
| Show log footer | Prints the last action's status line |
| Dim unavailable settings | The System page lists missing API symbols |

## System page

- Live compatibility report: how many symbols were probed, and how many are present, unverified
  (userdata the mod cannot read) or missing.
- Config storage backend and the reason it was chosen.
- Platform and current scene.
- Per-module enable / disable with error counters; a module that throws 25 times is disabled
  automatically and the reason is logged.

## Configuration storage

Backends, in order:

1. `File.GetPlayerPrefsStr / SetPlayerPrefsStr` — no file writes, no `safeMode` change.
2. `File.ExportFile / ImportFile` inside the mod folder.

The payload is JSON, chunked to 3000 bytes per PlayerPrefs key because the Windows backend stores
strings in the registry. Chunk count is stored alongside, so a corrupt or truncated file is
detected and ignored rather than crashing the mod.