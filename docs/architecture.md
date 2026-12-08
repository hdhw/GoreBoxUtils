# Architecture

```
main.lua                      loader + game hooks
        │
        ├─ src/core/          infrastructure (no gameplay)
        │    Capabilities.lua  runtime API probing: present / assumed / missing
        │    Env.lua           facade over every documented global
        │    Log.lua           levelled logger + bounded ring buffer
        │    Json.lua          self-contained JSON codec
        │    Util.lua          string / table / number helpers
        │    Events.lua        pub/sub for buttons and setting changes
        │    Target.lua        "which object do I act on" resolver
        │    Registry.lua      module lifecycle + error isolation
        │
        ├─ src/config/        settings, persistence, definitions, actions
        │    Settings.lua      model: types, validation, search index
        │    Store.lua         PlayerPrefs / file backend, chunked JSON
        │    Definitions.lua   every setting, declared once
        │    Actions.lua       action → feature call, one place to audit
        │
        ├─ src/ui/            panel built on the documented GUI API
        │    Theme.lua         dark palette + GUIStyle cache
        │    Widgets.lua       button / label / toggle / slider / field
        │    Window.lua        window: category rail, search, scroll list
        │
        └─ src/{physics,objects,goredolls,sandbox,replay}/
                              feature modules, one folder each
```

## Dependency rule

`core` has no dependencies. `config` depends on `core`. `ui` depends on `core` and `config`.
Feature modules depend on `core` (plus `config` for settings access) and **never** on each other.
`main.lua` is the only file that knows about all of them.

Every module reads its dependencies from the global `GBUS` table, which `main.lua` builds
incrementally as files load. That is what lets a malformed build load 6 files and skip the rest
without taking down the ones that worked — and why `loadBatch` reports *which* file failed.

## Error isolation

`Core.Registry` wraps `init`, `tick`, `gui`, `onSceneChanged` and `dispose` in `pcall`. A module
that throws 25 times is disabled, the last error is stored on the module record and shown on the
System page. `Core.Events.fire` does the same per listener so one bad handler cannot block the
others. `Core.Log` never raises even on a broken format string.

## The capability layer

`Core.Capabilities.resolve("GameObject.Copy")` walks `_G`, returns the value and one of:

| State | Meaning |
|---|---|
| `present` | The path resolved to a function, table or userdata member. |
| `assumed` | The container exists but its members cannot be read through an index (MoonSharp hides userdata members). The call is attempted anyway, and on success the path is promoted to `present` and marked verified. |
| `missing` | The container itself is absent. |

`has()` treats `assumed` as usable — with a runtime attempt — while `verified()` is only true after
a real call has succeeded. The UI's compatibility report shows all three counts plus the list of
missing paths. This is what stops the mod from claiming a feature works when it has not.

## Adding a feature

1. Create `src/<area>/<Feature>.lua` returning a table with `init`, `tick`, `gui`,
   `onSceneChanged`, `dispose` (all optional) and a `requires` array of dotted symbol paths.
2. Add one `registerFeature("...", "id", "Name", "description")` block in `main.lua`.
3. Declare the settings in `src/config/Definitions.lua`.
4. Add handlers in `src/config/Actions.lua` keyed `"area.actionKey"`.

No other file changes. If a feature must be removed, delete its folder and the corresponding
`registerFeature` line: the registry entry disappears, the window re-renders without it, and the
config file simply ignores orphaned keys.

## Resource rules

- Ticks are fixed 30 Hz; a module that needs a different rate throttles itself.
- `OnGUI` does one pass only while the panel is open.
- All caches (settings cache, theme styles, capability cache) are invalidated on scene change so
  stale userdata is never reused.
- Table-based tracking (`Objects` baselines / frozen, `Replay` frames, `JointBridge` scans) is
  capped; `OnUnload` restores changed game state before dropping references.