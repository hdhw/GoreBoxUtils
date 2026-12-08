---
--- GoreBoxUtils test harness - "unsupported build" stub.
---
--- Provides the absolute minimum a MoonSharp sandbox guarantees (no game API
--- at all) so the runner can prove the mod degrades gracefully instead of
--- throwing when a GoreBox build does not expose a subsystem.
---
--- Run with:  python tests/run_tests.py
---

local Stub = {}
Stub.root = ""
Stub.log = {}

-- Deliberately no Physic / GameObject / GUI / Vector3 / File globals.
-- The only globals are the ones a bare Lua interpreter provides.

return Stub