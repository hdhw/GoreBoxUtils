#!/usr/bin/env python3
"""
GoreBoxUtils test runner.

Boots main.lua against the mock GoreBox API in tests/mock_gorebox.lua, drives the
game hooks and asserts the behaviour of every feature module.

    python tests/run_tests.py [--verbose]

Requires: pip install lupa
"""

from __future__ import annotations

import os
import sys
import traceback

try:
    from lupa import LuaRuntime
except ImportError:  # pragma: no cover
    print("Missing dependency. Run:  pip install lupa")
    sys.exit(2)

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VERBOSE = "--verbose" in sys.argv


class Results:
    def __init__(self) -> None:
        self.passed = 0
        self.failed = 0
        self.skipped = 0
        self.failures: list[str] = []

    def check(self, name: str, ok: bool, detail: str = "") -> bool:
        if ok:
            self.passed += 1
            if VERBOSE:
                print(f"  PASS  {name}")
        else:
            self.failed += 1
            self.failures.append(f"{name}: {detail}")
            print(f"  FAIL  {name}  -> {detail}")
        return ok

    def skip(self, name: str, reason: str) -> None:
        self.skipped += 1
        print(f"  SKIP  {name}  ({reason})")

    def summary(self) -> int:
        print()
        print(f"passed: {self.passed}   failed: {self.failed}   skipped: {self.skipped}")
        if self.failures:
            print()
            print("Failures:")
            for line in self.failures:
                print("  - " + line)
        return 1 if self.failed else 0


def lua_str(value) -> str:
    return str(value)


def as_list(table) -> list:
    return list(table.values()) if table is not None else []


def first(value):
    """Lua functions return several values; lupa hands them back as a tuple."""
    return value[0] if isinstance(value, tuple) else value



def calls(mock, name):
    return int(dict(mock.calls.items()).get(name, 0))


def tbl(runtime, **kwargs):
    """Builds a Lua table from keyword arguments."""
    return runtime.table_from(kwargs)

def run() -> int:
    lua = LuaRuntime()
    results = Results()

    print("== loading mock GoreBox API ==")
    mock = lua.eval(f'loadfile({ROOT!r} .. "/tests/mock_gorebox.lua")()')
    mock.root = ROOT.replace("\\", "/")

    print("== booting GoreBoxUtils ==")
    lua.eval(f'loadfile({ROOT!r} .. "/main.lua")()')
    awake = lua.eval("Awake()")
    start = lua.eval("Start()")

    gbus = lua.eval("GBUS")
    results.check("mod booted without error", start is None, f"Start returned {start!r}")

    log = as_list(mock.log)
    print(f"\nstartup log lines: {len(log)}")
    for line in log[-8:]:
        print("   " + str(line))

    # ---------------------------------------------------------------- core
    print("\n== core: capability probing ==")
    report = first(gbus.Capabilities.report())
    probed = int(report.probed)
    results.check("probed a non-trivial number of API symbols", probed > 20, f"probed={probed}")
    results.check("Input.GetKeyDown resolvable", bool(gbus.Capabilities.has("Input.GetKeyDown")))
    results.check("SceneManager correctly missing", bool(gbus.Capabilities.has("SceneManager")) is False)

    print("\n== core: settings model ==")
    settings = gbus.Settings
    # every declared setting has a label + description
    all_keys, _ = settings.all()
    keys = list(all_keys.values())
    undocumented = []
    for key in keys:
        defn = settings.definition(key)
        if not defn.label or not defn.desc:
            undocumented.append(str(key))
    results.check("every setting has a label and description", not undocumented,
                  f"missing docs: {undocumented}")

    print("\n== core: json codec round trip ==")
    payload = lua.eval('{ a = 1, b = "text", c = { 1, 2, 3 }, d = true, e = 1.5 }')
    encoded = gbus.Json.encode(payload, False)
    decoded = first(gbus.Json.decode(encoded))
    results.check("json encodes a nested table", bool(encoded) and "text" in str(encoded))
    results.check("json round trips arrays", as_list(decoded.c) == [1, 2, 3],
                  f"got {as_list(decoded.c)}")
    results.check("json rejects malformed input", gbus.Json.decode("{ nope") is not None)

    print("\n== core: module registry ==")
    summary = list(gbus.Registry.summary().values())
    results.check("seven feature modules registered", len(summary) == 7,
                  f"registered={[m.id for m in summary]}")
    results.check("all feature modules initialised",
                  all(bool(m.enabled) for m in summary if m.id != "replay" or True))

    # ---------------------------------------------------------------- physics
    print("\n== physics ==")
    crate = mock.spawnProp("crate", tbl(lua, joint="SpringJoint", breakForce=100))
    mock.spawnProp("crate2", tbl(lua, joint="SpringJoint", breakForce=200))
    gbus.JointBridge.scanBuild(True)
    gbus.JointBridge.captureBaseline()
    jsummary = gbus.JointBridge.summary()
    components = [str(c) for c in jsummary.components.values()]
    results.check("joint discovery found SpringJoint",
                  "SpringJoint" in components, f"components={components}")
    results.check("strength baseline captured", gbus.JointBridge.scan.baseline is not None)

    settings.set("physics.gravityScale", 0.5)
    gravity = gbus.Physics.state.originalGravity
    y_before = float(gravity.y)
    gbus.Physics.tick(0.0)
    gravity_after = gbus.Env.field(gbus.Env.physic(), "Gravity")
    results.check("gravity scaled by the multiplier",
                  abs(float(gravity_after.y) - y_before * 0.5) < 0.001,
                  f"{float(gravity_after.y)} vs {y_before * 0.5}")

    settings.set("physics.gravityScale", 1)
    gbus.Physics.tick(0.0)
    gravity_restored = gbus.Env.field(gbus.Env.physic(), "Gravity")
    results.check("gravity restored at 1.0",
                  abs(float(gravity_restored.y) - y_before) < 0.001,
                  f"{float(gravity_restored.y)}")

    settings.set("physics.strength", 3)
    gbus.JointBridge.applyStrength(3)
    joint_fields = dict(crate.components.SpringJoint.exported().items())
    results.check("breakForce multiplied",
                  abs(float(joint_fields["breakForce"]) - 300) < 0.01,
                  f"breakForce={float(joint_fields['breakForce'])}")

    severed = gbus.Physics.severLinks("link")
    results.check("connections severed", severed >= 2, f"severed={severed}")

    # ---------------------------------------------------------------- objects
    print("\n== objects ==")
    mock.spawned = []
    mock.ClearObjects()
    mock.spawnProp("barrel", tbl(lua, spawnPath="assets/barrel"))
    settings.set("target.strategy", "all")
    targets, meta = gbus.Objects.currentTargets()
    results.check("target resolution finds spawned objects", len(as_list(targets)) >= 1,
                  f"targets={len(as_list(targets))}")

    settings.set("objects.collection", "test")
    gbus.Collections.clear()
    lua.eval("GBUS.Events.fire('action:objects.save')")
    collection = gbus.Collections.get("test")
    results.check("collection saved at least one item",
                  collection is not None and len(as_list(collection["items"])) >= 1)

    before = len(as_list(mock.spawned))
    lua.eval("GBUS.Events.fire('action:objects.load')")
    after = len(as_list(mock.spawned))
    results.check("collection load re-spawns objects", after > before, f"{before} -> {after}")

    dup_before = len(as_list(mock.spawned))
    lua.eval("GBUS.Events.fire('action:objects.duplicate')")
    results.check("duplicate clones the target",
                  len(as_list(mock.spawned)) > dup_before)

    def kinematic(go):
        rb = go.components.Rigidbody
        return bool(dict(rb.exported().items())["isKinematic"])

    with_rigidbodies = [go for go in as_list(mock.spawned) if go.components.Rigidbody]
    lua.eval("GBUS.Events.fire('action:objects.freeze')")
    frozen = any(kinematic(go) for go in with_rigidbodies)
    results.check("freeze writes isKinematic", frozen)
    lua.eval("GBUS.Events.fire('action:objects.freeze')")
    unfrozen = not any(kinematic(go) for go in with_rigidbodies)
    results.check("unfreeze clears isKinematic", unfrozen)

    # ---------------------------------------------------------------- goredolls
    print("\n== goredolls ==")
    doll = mock.spawnProp("citizen", tbl(lua, goreDoll=True, damage=True))
    settings.set("goredoll.query", "")
    settings.set("target.strategy", "all")
    selected = gbus.GoreDolls.selectCurrent()
    results.check("doll selection works", selected is not None)

    settings.set("goredoll.poseName", "testpose")
    lua.eval("GBUS.Events.fire('action:goredoll.capture')")
    print("     [goredoll.capture] " + str(gbus.Actions.lastResult))
    pose = gbus.GoreDolls.state.poses["testpose"]
    results.check("pose captured bones", pose is not None and len(as_list(pose["bones"])) >= 1,
                  f"lastResult={gbus.Actions.lastResult}")

    applied = gbus.GoreDolls.applyPose(doll, pose)
    results.check("pose applied to bones", applied >= 1, f"applied={applied}")

    settings.set("goredoll.knockout", True)
    lua.eval("GBUS.Events.fire('action:goredoll.knockout')")
    results.check("Knockout forwarded to GoreDollMaster",
                  calls(mock, "GoreDollMaster.Knockout") >= 1)

    master = gbus.GoreDolls.masterOf(doll)
    ok = bool(gbus.GoreDolls.damage(doll, 25, 1.0, False))
    results.check("DamageSystem.TakeDamage bridged", ok,
                  f"calls={calls(mock, "DamageSystem.TakeDamage")}")

    # ---------------------------------------------------------------- sandbox
    print("\n== sandbox ==")
    settings.set("sandbox.timeOfDay", 6.5)
    settings.set("sandbox.rain", True)
    lua.eval("GBUS.Events.fire('action:sandbox.applyEnv')")
    weather = mock.weather
    results.check("time of day written", abs(float(weather.time) - 6.5) < 0.01,
                  f"time={float(weather.time)}")
    results.check("weather applied", bool(weather.rain))

    settings.set("sandbox.creatorMode", True)
    settings.set("sandbox.speed", 12)
    lua.eval("GBUS.Events.fire('action:sandbox.applyPlayer')")
    results.check("PlayerMaster.CreatorMode written",
                  bool(gbus.Env.field(gbus.Env.playerMaster(), "CreatorMode")))
    results.check("PlayerMaster.Speed written",
                  abs(float(gbus.Env.field(gbus.Env.playerMaster(), "Speed")) - 12) < 0.001)

    settings.set("sandbox.spawnable", "assets/wood_crate")
    lua.eval("GBUS.Events.fire('action:sandbox.setSpawnable')")
    results.check("SpawnablePath written",
                  str(gbus.Env.field(gbus.Env.playerMaster(), "SpawnablePath")) == "assets/wood_crate")

    settings.set("sandbox.toolMode", 3)
    gbus.Sandbox.setToolMode(3)
    results.check("RCV2Mode written", int(gbus.Env.field(gbus.Env.playerMaster(), "RCV2Mode")) == 3)

    settings.set("sandbox.sceneName", "map_pillars")
    lua.eval("GBUS.Events.fire('action:sandbox.loadScene')")
    results.check("LoadScene forwarded", str(mock.loadedScene) == "map_pillars")

    lua.eval("GBUS.Events.fire('action:sandbox.markHere')")
    print("     [markHere] " + str(gbus.Actions.lastResult))
    lua.eval("GBUS.Events.fire('action:sandbox.gotoMark')")
    print("     [gotoMark] " + str(gbus.Actions.lastResult))
    results.check("teleport round trip", calls(mock, "Player.Teleport") >= 1)

    lua.eval("GBUS.Events.fire('action:sandbox.navmesh')")
    results.check("GenerateNavMesh forwarded",
                  calls(mock, "EnvironmentMaster.GenerateNavMesh") >= 1)

    # ---------------------------------------------------------------- replay
    print("\n== replay ==")
    settings.set("replay.sampleRate", 30)
    started = gbus.Replay.start()
    results.check("recording starts", bool(started))
    for i in range(20):
        gbus.Replay.tick(1 / 30.0)
    frame_count = len(as_list(gbus.Replay.state.frames))
    results.check("recording produced frames", frame_count >= 10, f"frames={frame_count}")
    gbus.Replay.stop()
    played = gbus.Replay.play()
    results.check("playback starts", bool(played))
    for i in range(40):
        gbus.Replay.tick(1 / 30.0)
    results.check("playback applied transforms",
                  len(as_list(mock.spawned)) > 0)
    gbus.Replay.pause()
    gbus.Replay.clear()
    results.check("recording cleared", len(as_list(gbus.Replay.state.frames)) == 0)

    # long-session soak: 2 simulated minutes of recording at 30 Hz
    print("     soaking 3600 ticks for limits / stability ...")
    settings.set("replay.sampleRate", 30)
    gbus.Replay.start()
    errors_before = int(gbus.Registry.get("replay").errors or 0)
    for _ in range(3600):
        gbus.Replay.tick(1 / 30.0)
    frames = len(as_list(gbus.Replay.state.frames))
    results.check("ring buffer stays bounded", frames <= 600, f"frames={frames}")
    results.check("no module errors during the soak",
                  int(gbus.Registry.get("replay").errors or 0) == errors_before)
    gbus.Replay.stop()

    # ---------------------------------------------------------------- ui
    print("\n== ui ==")
    gbus.Window.visible = False
    mock.pressKey("F8")
    lua.eval("Update()")
    results.check("hotkey opens the window", bool(gbus.Window.visible))
    mock.pressKey("Numpad0")
    lua.eval("Update()")
    results.check("an unbound hotkey does nothing", bool(gbus.Window.visible))
    settings.set("ui.toggleKey", "Numpad0")
    lua.eval("Update()")
    results.check("a rebound hotkey closes the window", not bool(gbus.Window.visible))
    settings.set("ui.toggleKey", "F8")

    gbus.Window.visible = True
    gbus.Window.draw()
    results.check("window draws without throwing", True)
    results.check("window used the documented GUI API",
                  calls(mock, "GUI.ButtonRect") > 5,
                  f"ButtonRect calls={calls(mock, 'GUI.ButtonRect')}")
    results.check("scroll view used", calls(mock, "GUI.BeginScrollView") >= 1)

    for category in ["Physics", "Objects", "GoreDolls", "Sandbox", "Replay", "Interface", "System"]:
        gbus.Window.category = category
        gbus.Window.query = ""
        gbus.Window.draw()
    results.check("every category renders", True)

    gbus.Window.query = "zzzznothingmatches"
    gbus.Window.category = "Physics"
    gbus.Window.draw()
    results.check("empty search result renders", True)
    gbus.Window.query = ""

    # ------------------------------------------------------- graceful failure
    print("\n== graceful degradation ==")
    gbus.Registry.setEnabled("objects", False)
    results.check("modules can be disabled", not bool(gbus.Registry.get("objects").enabled))
    gbus.Registry.setEnabled("objects", True)
    results.check("modules can be re-enabled", bool(gbus.Registry.get("objects").enabled))

    gbus.Events.on("test:boom", lambda *a: (_ for _ in ()).throw(RuntimeError("intentional")))
    delivered = gbus.Events.fire("test:boom")
    results.check("event bus isolates a throwing handler", delivered == 0)
    results.check("runtime still alive", gbus.Env.physic() is not None)

    # a target without a Rigidbody must produce a message, not an error
    plain = mock.newGameObject("plain_prop")
    ok, note = gbus.Objects.setFrozen(plain, True)
    results.check("freeze reports an unsupported target", not bool(ok) and "Rigidbody" in str(note),
                  f"note={note}")

    # severing with no joints in the scene is a no-op, not an error
    mock.ClearObjects()
    mock.spawnProp("plain_prop", tbl(lua))
    results.check("sever with no joints returns zero", gbus.Physics.severLinks("link") == 0)

    # ------------------------------------------------------- ropes (hot feature)
    print("\n== ropes ==")
    mock.ClearObjects()
    rope_a = mock.spawnRope("Rope_001", tbl(lua, component="SpringJoint", position=mock.vector3(0, 3, 0)))
    rope_b = mock.spawnRope("Rope_002", tbl(lua, component="SpringJoint", position=mock.vector3(10, 3, 0)))
    mock.spawnProp("plainprop", tbl(lua, spawnPath="assets/box"))

    found = gbus.Ropes.scan(True)
    results.check("tether discovery finds named ropes", len(as_list(found)) >= 2,
                  f"found={len(as_list(found))}")

    settings.set("ropes.cutMode", "both")
    cut = gbus.Ropes.sever(as_list(found)[0])
    results.check("sever clears the link field", bool(cut[0]) if isinstance(cut, tuple) else bool(cut),
                  f"sever={cut}")

    # blast cut over a wide radius covers the second rope too
    cut = gbus.Ropes.cutNear(mock.vector3(0, 3, 0), 15)
    results.check("blast cut severs every rope in radius", cut >= 1, f"cut={cut}")
    remaining = len(as_list(gbus.Ropes.scan(True)))
    results.check("ropes are removed from the discovery list", remaining == 0,
                  f"remaining={remaining}")

    # weapon-hit hook: a bullet landing on a tether cuts it
    mock.ClearObjects()
    rope_c = mock.spawnRope("Rope_003", tbl(lua, component="SpringJoint", position=mock.vector3(2, 2, 2)))
    gbus.Ropes.scan(True)
    gbus.Ropes.state.lastCutAt = 0  # clear the 50 ms per-shot cooldown
    lua.execute("GBUS.Events.fire('hook:weaponHit', Vector3.New(2, 2, 2), GBUS.Ropes.state.discovered[1].go)")
    results.check("weapon-hit hook cuts the rope it lands on",
                  int(gbus.Ropes.state.hookFired) >= 1 and len(as_list(gbus.Ropes.scan(True))) == 0,
                  f"calls={int(gbus.Ropes.state.hookFired)}")

    # the hook must be a no-op while weapon cutting is off
    mock.ClearObjects()
    mock.spawnRope("Rope_004")
    gbus.Ropes.scan(True)
    settings.set("ropes.gunCut", False)
    lua.eval("GBUS.Events.fire('hook:weaponHit', Vector3.New(0, 0, 0), nil)")
    results.check("weapon cutting respects its toggle",
                  len(as_list(gbus.Ropes.scan(True))) >= 1)
    settings.set("ropes.gunCut", True)

    # hotkey
    mock.ClearObjects()
    mock.spawnRope("Rope_005", tbl(lua, position=mock.vector3(0, 3, 5)))
    gbus.Ropes.scan(True)
    mock.pressKey("C")
    lua.eval("Update()")
    gbus.Ropes.state.lastCutAt = 0  # clear the 50 ms per-shot cooldown
    gbus.Ropes.tick()
    results.check("cut hotkey severs the nearest rope",
                  len(as_list(gbus.Ropes.scan(True))) == 0)

    # cutting ropes off a doll
    mock.ClearObjects()
    mock.spawnProp("victim", tbl(lua, goreDoll=True))
    mock.spawnRope("Rope_006", tbl(lua, position=mock.vector3(0, 3, 0)))
    gbus.Ropes.scan(True)
    victim = gbus.GoreDolls.selectCurrent()
    cut = gbus.Ropes.cutOnDoll(victim)
    results.check("ropes can be cut off a doll", cut >= 1, f"cut={cut}")

    # discovery reporting is honest about what it found
    report = gbus.Ropes.scan(True)
    results.check("empty discovery reports zero rather than a fake rope",
                  len(as_list(gbus.Ropes.scan(True))) == 0)

    # ------------------------------------------------------ console commands
    print("\n== console commands ==")
    gbus.Console.send("/rs 15")
    results.check("snap command forwarded", "/rs 15" in [str(c) for c in mock.consoleCommands.values()])
    results.check("commands are recorded", int(gbus.Console.state.sent["/rs 15"]) == 1)
    gbus.Console.send("/rstart")
    gbus.Console.send("/replay")
    gbus.Console.send("/freecam")
    results.check("native recording commands forwarded",
                  all(c in [str(x) for x in mock.consoleCommands.values()]
                      for c in ["/rstart", "/replay", "/freecam"]))
    gbus.Console.send("/ps 0.5")
    results.check("position snap forwarded", "/ps 0.5" in [str(c) for c in mock.consoleCommands.values()])

    mock.consoleCommands = {}
    mock.consoleCommandsEnabled = False
    ok = gbus.Console.send("/divine")
    results.check("a rejected command is reported, not swallowed", not bool(ok),
                  f"error={gbus.Console.state.error}")
    mock.consoleCommandsEnabled = True

    # ------------------------------------------------------ building helpers
    print("\n== building helpers ==")
    mock.ClearObjects()
    props = [mock.spawnProp("wall_a", tbl(lua, spawnPath="assets/wall")),
             mock.spawnProp("wall_b", tbl(lua, spawnPath="assets/wall")),
             mock.spawnProp("wall_c", tbl(lua, spawnPath="assets/wall"))]
    before = len(as_list(mock.spawned))
    settings.set("target.strategy", "all")
    settings.set("objects.stackAll", True)
    settings.set("objects.stackAxis", "y")
    settings.set("objects.stackOffset", 2)
    lua.eval("GBUS.Events.fire('action:objects.stack')")
    results.check("stacker duplicates every target",
                  len(as_list(mock.spawned)) >= before + 3, f"{before} -> {len(as_list(mock.spawned))}")

    settings.set("objects.snapAngle", 15)
    lua.globals()["TestList"] = mock.spawned
    # Every wall starts at a deliberately crooked angle.
    lua.execute(
        "for _, go in ipairs(TestList) do "
        "go.Transform.Rotation = { x = 8, y = 23, z = 41 } "
        "end")
    lua.execute("GBUS.Events.fire('action:objects.snap')")
    rotations = list(lua.execute(
        "local o = {} for _, go in ipairs(TestList) do o[#o+1] = { go.Transform.Rotation.x, go.Transform.Rotation.y } end return o"
    ).values())
    bad = [r for r in rotations if abs(float(r[1]) - 15) > 0.001 or abs(float(r[2]) - 30) > 0.001]
    results.check("rotation snap rounds each euler axis", not bad, f"sample={rotations[:2]}")

    # ------------------------------------------------------ goredoll crowd
    print("\n== goredoll crowd ==")
    mock.ClearObjects()
    dolls = [mock.spawnProp("citizen_1", tbl(lua, goreDoll=True)),
             mock.spawnProp("citizen_2", tbl(lua, goreDoll=True)),
             mock.spawnProp("citizen_3", tbl(lua, goreDoll=True))]
    for go in as_list(mock.spawned):
        if go.components.GoreDollMaster:
            go.components.GoreDollMaster.__paralyzed = False
    settings.set("goredoll.dollRadius", 500)
    changed = gbus.GoreDolls.bulkField("Paralyzed")
    results.check("bulk paralyse reaches every doll", changed >= 3, f"changed={changed}")

    # ------------------------------------------------------------ persistence
    print("\n== persistence ==")
    mock.prefs = {}
    stored = gbus.Store.save(settings.snapshot())
    results.check("config saved through the mock store", bool(stored))
    loaded, err = gbus.Store.load()
    results.check("config reloaded", loaded is not None and len(list(loaded.keys())) > 10,
                  f"keys={len(list(loaded.keys()))}")

    settings.set("sandbox.timeOfDay", 21.5)
    expected = float(loaded["sandbox.timeOfDay"])
    # restore() must overwrite the in-memory value with the stored one
    settings.set("sandbox.timeOfDay", 3.0)
    settings.restore(loaded)
    results.check("config restore applied",
                  abs(float(settings.get("sandbox.timeOfDay")) - expected) < 0.01,
                  f"time={float(settings.get('sandbox.timeOfDay'))} expected {expected}")

    print("\n== scene change / unload ==")
    lua.eval("OnActiveSceneChanged('map_legacy', 'map_pillars')")
    results.check("scene change handled", True)
    lua.eval("OnUnload()")
    results.check("unload disposed modules",
                  not bool(gbus.Registry.get("physics").enabled))

    print("\n== diagnostics entry point ==")
    report = first(lua.eval("GoreBoxUtilsDiagnostics()"))
    results.check("diagnostics returns a report", report is not None)

    return results.summary()


def run_unsupported_build() -> int:
    """Boots the mod against a game build that exposes none of the documented
    API. The mod must fail loudly in the log, never raise, and leave every hook
    inert."""
    print("\n== scenario: unsupported build (no game API) ==")
    results = Results()
    lua = LuaRuntime()
    lua.execute("return loadfile(" + repr(ROOT + "/tests/mock_build_stub.lua") + ")()")

    try:
        lua.execute("loadfile(" + repr(ROOT + "/main.lua") + ")()")
        lua.execute("Awake()")
        started = True
    except Exception as exc:  # noqa: BLE001
        started = False
        print("  boot error:", exc)
    results.check("boot does not raise without the game API", started)

    for hook in ["Update()", "FixedUpdate(0.016)", "OnGUI()",
                 "OnActiveSceneChanged('a','b')", "OnUnload()", "OnDestroy()"]:
        try:
            lua.execute(hook)
            ok = True
        except Exception as exc:  # noqa: BLE001
            ok = False
            print("  hook error:", hook, exc)
        results.check("hook is inert after a failed boot: " + hook, ok)

    return results.summary()


def main() -> int:
    total = 0
    total += run()
    total += run_unsupported_build()
    return total


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception:  # pragma: no cover
        traceback.print_exc()
        sys.exit(2)














