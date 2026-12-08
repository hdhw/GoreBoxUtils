# Testing

## What is tested automatically

```powershell
python -m pip install lupa
python tests/run_tests.py            # add --verbose for per-check output
```

The suite has **87 checks in two scenarios**.

Run from the repository root:
```powershell
python tests/run_tests.py            # summary
python tests/run_tests.py --verbose  # every check named
```

Expected tail of a clean run:
```
passed: 80   failed: 0   skipped: 0
== scenario: unsupported build (no game API) ==
passed: 7   failed: 0   skipped: 0
```

### Scenario 1 â€” mock build

`tests/mock_gorebox.lua` reimplements the documented API (singletons as tables, userdata-like
singletons whose members are not indexable, GameObjects with `Transform`/`GetComponent`/`Copy`/
`Instantiate`, `GoreDollMaster`, `DamageSystem`, joints with `GetFields`/`GetField`/`SetField`,
the GUI immediate-mode calls, `File` with PlayerPrefs and `DoFile`). `main.lua` is loaded for real,
`Awake`/`Start` run, and every hook is driven.

Covered:

- boot: 5/5 modules initialise, config backend chosen, settings restored
- capability probing: N symbols probed, `Input.GetKeyDown` resolvable, `SceneManager` correctly
  reported missing
- settings model: label + description present for every setting; JSON round-trips arrays and
  rejects malformed input
- registry: 5 modules registered, all initialised
- physics: `SpringJoint` discovery, strength baseline captured, gravity scaled and restored to the
  original, break-force multiplied relative to the captured baseline, connections severed
- objects: target resolution, collection save, collection load re-spawning, duplicate, freeze /
  unfreeze writing `isKinematic`, reset
- GoreDolls: doll selection, pose capture, pose application, `Knockout` forwarding,
  `DamageSystem.TakeDamage` bridging
- sandbox: time of day, weather, `PlayerMaster` flag writes, `SpawnablePath`, `RCV2Mode`,
  `LoadScene`, teleport round trip, navmesh regeneration
- replay: start, frames produced, pause, clear
- UI: hotkey opens / unbound key ignored / rebound key closes, draws without throwing, uses
  `ButtonRect`, uses `BeginScrollView`, every category renders, empty search result renders
- graceful degradation: modules disable / re-enable, a throwing event handler is isolated,
  freeze on an object with no Rigidbody reports a reason instead of erroring, severing with no
  joints returns zero
- persistence: save / reload / restore through the mock store
- scene change, unload, and the `GoreBoxUtilsDiagnostics()` entry point

### Scenario 2 â€” unsupported build

The mod is booted with **no game API at all** (bare Lua only). It must not raise; every hook must
be inert afterwards. This is the guarantee that a future patch removing, say, `PlayerMaster` cannot
put a stack trace on the player's screen.

## What is *not* tested (and why)

These need the real game and are honestly marked as manual steps:

1. **The real singletons.** `Physic`, `GameObject`, `GUI`, `PlayerMaster` â€¦ are userdata in the
   live sandbox. Whether `obj[method]` is readable differs from build to build, which is exactly
   why the capability layer distinguishes *present* / *assumed* / *verified*. The mock verifies the
   code paths; it cannot verify MoonSharp's interop.
2. **Joint component names.** `SpringJoint` etc. are candidates until the game confirms them.
3. **Pose serialisation on real GoreDolls.** Real dolls have deep, named hierarchies.
4. **Rendering.** The mock does not draw anything; IMGUI layout is only exercised structurally.
5. **Frame-time behaviour.** No profiler in the harness.

## Manual checklist (run once per game patch)

Open a map (Legacy is the lightest), press `F8`, then:

| # | Check | Pass criteria |
|---|---|---|
| 1 | Panel opens, no console errors | Nothing in the log after `Debug.Log` |
| 2 | System page â†’ probed symbols | Present count matches what `tools/self_test.lua` reports |
| 3 | Physics â†’ Re-scan connections with wires built in-game | Component types + field names listed |
| 4 | Physics â†’ Break connections | Wires detach; nothing else breaks |
| 5 | Physics â†’ Gravity multiplier 0.3 â†’ 1 | Objects fall slower, then return to normal speed |
| 6 | Objects â†’ Save collection â†’ Load | New props appear at the stored transforms |
| 7 | Objects â†’ Duplicate / Freeze / Reset | Each works; frozen objects stay put |
| 8 | GoreDolls â†’ Capture pose â†’ Apply | Doll returns to the exact pose |
| 9 | GoreDolls â†’ Knockout â†’ Wake up | Doll falls, then gets up |
| 10 | Sandbox â†’ Apply environment (rain, night) | Weather changes, time-of-day changes |
| 11 | Sandbox â†’ Set RCV2 spawn â†’ spawn with RCV2 | New prop type comes out |
| 12 | Replay â†’ Record 5 s â†’ Play | Objects move back through the recorded path |
| 13 | Close the game, reopen | Settings are still on, hotkey still works |
| 14 | Extended play (10+ min) with recording on | No console errors, frame rate unchanged, memory flat |
| 15 | Unload the mod from the Mods page | Gravity / speed restored, objects unfrozen |

## Performance notes

- The module tick is a fixed 30 Hz fan-out; `Update` only reads one key state per frame.
- `OnGUI` does one layout pass while the panel is open and nothing at all when it is closed.
- Nothing polls more than once per second except the optional joint re-scan (2 s).
- The recorder allocates one frame per sample interval, bounded at 600 frames; combined object
  transform tables are size-capped in `Objects` (400 entries) and `Transform` walk (2048 bones).

