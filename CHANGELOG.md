## 1.0.0 â€” 2026-12-07

First release.

**Core**
- Runtime API capability probing (present / assumed / verified / missing) with a live report on
  the System page.
- Defensive `Env` facade over every documented GoreBox global.
- Self-contained JSON codec (no dependency on the game's optional `json` module).
- Module registry with per-module error isolation and automatic disable after repeated failures.
- Configurable storage: Unity PlayerPrefs (chunked JSON) with a file fallback.
- Declarative settings model shared by every module: validation, search index, persistence.

**Physics**
- Gravity multiplier with baseline capture and restore on unload.
- Runtime discovery of rope / wire / joint components and their fields.
- Link strength multiplier, break / sever connections, clear spawned objects.

**Objects**
- Named collections: save / load / export of spawn path + transform.
- Duplicate, freeze / unfreeze, reset transform.

**GoreDolls**
- Doll enumeration by name / team.
- Pose capture / replay across the whole transform hierarchy.
- `GoreDollMaster` behaviour writes, knockout / wake-up, `DamageSystem.TakeDamage` bridge.

**Sandbox**
- Time of day, day speed, weather, navmesh, scene load.
- RCV2 spawn path and tool mode, player flags, movement speed, teleport marks.

**Replay**
- Bounded transform-level recorder with playback, looping and clear.
- Camera state captured on record start and restored on unload.

**UI**
- Dark settings panel: category rail, searchable setting list, toggles, sliders, text fields,
  description per setting, system page with module health.

**Testing**
- 70-check suite across two scenarios: a mock of the documented API, and a bare-Lua build with no
  game API at all.
- `tools/self_test.lua` in-game probe, `tools/build.py` packager.

