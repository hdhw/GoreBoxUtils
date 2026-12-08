# API research

Everything in this document was verified against a real GoreBox installation
(`C:\Program Files (x86)\Steam\steamapps\common\GoreBox`, build 25187180, December 2026),
the shipped `GoreBox_Data\data.unity3d` asset file, published community Lua definition files,
and the community modding documentation. Where a claim could not be verified, it is marked
**UNVERIFIED** and the mod treats it that way.

## 1. Game identity and version

| Item | Value | Source |
|---|---|---|
| Store | `store.steampowered.com/app/2027330` (GoreBox, F2Games) | Steam store page |
| Default branch | **GoreBox Animosity** — single-player sandbox | Steam page + beta announcement |
| Beta branch | **GoreBox 27** — multiplayer rebuild | Steam beta announcement 2026-12-02 |
| Mainline version | Update **2.1.0.x** / **V1.16.5.x** | Steam news, Dec 2026 |
| Engine | Unity, IL2CPP (`GameAssembly.dll`, `il2cpp_data/Metadata/global-metadata.dat`) | local install |
| Scripting for mods | **MoonSharp** (`MoonSharp.Interpreter` present in the binary) | `data.unity3d` string table |
| Workshop | in-game workshop over **mod.io** (not Steam Workshop) | Steam page + `mod.io` strings in the build |

Version numbering caveat: the changelog calls the build “Update 2.1.0.0” while patch notes also
use “V1.16.5.0”. The mod reports the version string the game itself provides
(`File.GetModVersion`) rather than assuming either.

## 2. Modding support — how it works

The Mods folder is discovered at startup. Confirmed paths, quoted directly from the in-game
Mods help screen shipped inside `data.unity3d`:

> “If you've opened this page, you're probably interested in creating your own mod. So, let's
> start with the basics: You'll need any text editor, a file explorer, access to the game's mods
> folder. On Android: `./data/com.F2Games.GBDE/files/Mods`. Windows:
> `C:\Users\YOUR_USERNAME\AppData\LocalLow\F2Games\GoreBox\Mods`. For more information and
> documentation, check out …”

Other Mods-panel strings present in the same asset file: `Mods`, `Addons`, `DownloadM…`,
`LoadMods`, `FindCreateMods`.

Local install confirms the runtime parent directory is created:
`AppData\LocalLow\F2Games\GoreBox\{Maps,outfits,Saves,Screenshots}`. `Mods` is not created until
a mod exists — creating it is safe.

### Language

**Lua**, embedded through MoonSharp. The game exposes a `bit32` module, which pins the dialect
to Lua 5.2/5.3 semantics; the mod is written to run on 5.1–5.5 (`table.unpack or unpack`, no
`goto`, no integer operators, no `table.getn`).

### Manifest

`info.json` in the mod folder root (documented fields):

```json
{
  "name": "Example Mod",
  "description": "Some description",
  "mainScript": "main.lua",
  "version": "1.0.0",
  "active": true,
  "unloadOnError": true,
  "safeMode": false,
  "isPlugin": false
}
```

- `active` — global switch; `false` makes the game ignore the folder.
- `unloadOnError` — unload the mod after a critical Lua error.
- `safeMode` — **kept `true`**: GoreBoxUtils never modifies game files. The documented guidance is
  that `false` needs extra verification for mod.io upload and is only for file-modifying mods.
- `isPlugin` — host-only plugins; `false` here.
- `mainScript` — entry point, relative to the mod folder.

Older community mods use `info.txt` (`name:`, `description:`, `version:`, `safeMode:`,
`active:`, `unloader:`). `info.json` is the current documented format.

### Hooks

Global functions defined by the entry script (verified list):

`Awake`, `Start`, `Update`, `LateUpdate`, `FixedUpdate`, `OnDestroy`, `OnGUI`, `OnGUIOver`,
`OnActiveSceneChanged(oldScene, newScene)`, `OnGetRPC(data)`, `OnPlayerJoined(player)`,
`OnPlayerLeft(player)`, `OnPlayerSpawned(player)`, `OnKilledPlayer(player, killer)`,
`OnChatMessage(message, sender)`, `OnLocalDied`, `OnKilledSelf`, `OnLocalInfected`,
`OnLocalHealed`, `OnLocalWakeUp`, `OnLocalKnockout`, `OnLocalSpawned`, `OnLocalRagdoll`,
`OnLocalGetUp`, `OnLocalEmote(emoteName)`, `OnLocalEndEmote`, `OnTakeDamage(damage, limb, attacker)`,
`OnWeaponHit(hitPos, target)`, `OnWeaponFire`, `OnRC2Spawn(objTransform)`, `OnUnload`.

GoreBoxUtils uses only `Awake`, `Start`, `Update`, `FixedUpdate`, `OnGUI`, `OnActiveSceneChanged`,
`OnUnload`, `OnDestroy`.

### Modules and files

`File.DoFile(relativePath)` runs a Lua file relative to the mod folder and returns its value.
The loader in `main.lua` tries `<modRoot>/<path>` then `<path>` and falls back to
`loadfile`/`dofile` if `File.DoFile` is unavailable, so a file-loading difference between builds
cannot leave the mod half-loaded.

## 3. Documented API surface

Verified from the game dump and community definitions. Singletons are reached as
`Module.Member(...)` (no `self`), which is the convention the community README calls out.

### Core

| Module | Members used by GoreBoxUtils |
|---|---|
| `Physic` | `Gravity` (r/w Vector3), `IgnoreCollision`, `Raycast`, `RaycastAll`, `SphereCast`, `OverlapSphere`, `CheckSphere`, `ClosestPoint`, `DistanceBetweenColliders` |
| `GameObject` | `Name`, `Active`, `Layer`, `Tag`, `Material`, `Transform`, `IsValid`, `Copy`, `Create`, `Instantiate`, `InstantiateLocal`, `InstantiatePermanent`, `Destroy`, `DestroyLocal`, `ClearObjects`, `FindByName`, `FindAllByTag`, `FindAllByComponent`, `FindByID`, `GetInstanceID`, `GetSpawnPath`, `GetComponent`, `GetComponentInChildren`, `GetComponentInParent`, `GetComponents`, `AddComponent`, `RemoveComponent`, `GetGoreDollMaster`, `GetDamageSystem`, `AddDamageSystem`, `RPC`, `AddEventListener` |
| `Transform` | `Position`, `LocalPosition`, `LocalScale`, `Rotation`, `LocalRotation`, `Forward`, `Right`, `Up`, `ChildCount`, `Parent`, `GetChild`, `Find`, `SetParent`, `DetachChildren`, `GetRoots`, `IsValid` |
| `Component` | `Active`, `Name`, `GetComponents`, `GetField`, `SetField`, `GetFields`, `CallMethod`, `GetMethods`, `GetMethodForm`, `CallMethodWithUnknownRetType`, `GetAsUnknownType` |
| `GoreDollMaster` | `Condition`, `Dizzyness`, `Resistance`, `Crawling`, `Paralyzed`, `BrainDamage`, `Hurt`, `Mute`, `Infected`, `Blood`, `Team`, `TakeBrainDamage`, `StopHeartFunctions`, `SetRandomScale`, `AssignRandomSkin`, `Choke`, `Knockout`, `KnockoutTimed`, `WakeUp`, `DropWeapon`, `StopBrainFunctions`, `TakeDamage(limb, damage, bldMultiper, dismember)` |
| `DamageSystem` | `Health`, `MaxHealth`, `CollisionMagnitude`, `TakeDamage(damage, bldMultiper, dismember)` |
| `EnvironmentMaster` | `Time`, `MinutesPerSecond`, `SetWeather(time, dayNightCycle, enq, Rain, HasThunder, Snow)`, `GenerateNavMesh`, `GetCurrentScene`, `LoadScene` |
| `Player` | `GetLocal`, `GetAllPlayers`, `GetCharacter`, `GetName`, `GetID`, `IsHost`, `Teleport`, `SendChatMessage`, `ShowSubtitles`, `GiveWeapon`, `SendRules`, `SyncWorkout`, `SetObjective`, `SetTimer`, `SetTitle`, `SendAnnouncement`, `Kick`, `Ban` |
| `PlayerMaster` | 51 members: `Speed`, `Endurance`, `Dexterity`, `Stamina`, `Currency`, `CreatorMode`, `Invisible`, `InfiniteStamina`, `InfiniteAmmo`, `NoReloading`, `NoclipPerms`, `IgnoredByAI`, `HideUI`, `ActionCam`, `RenderHands`, `RenderLegs`, `InUI`, `InBoss`, `Adrenaline`, `Pain`, `Poison`, `Dizzyness`, `Air`, `Blood`, `Condition`, `RCV2Mode`, `SpawnablePath`, `CurrentWeaponName`, `CurrentItem`, `Ragdoll(bool)`, `GetInThirdPerson`, `Do3rdPerson`, `GetUp`, `HealFully`, `Knockdown`, `GetLimbs`, `Damage`, `Heal`, `Kill`, `Emote`, `EndEmote`, `GiveWeapon`, `RemoveWeapon`, `DropWeapon`, `ClearWeapons`, `SetScale`, `SetTeam`, `DropCurrency`, `TrirdPersonCameraUp`, `TrirdPersonCameraFollowDistance` |
| `GUI` | `NewStyle`, `SetColor`/`GetColor`, `SetBackgroundColor`, `SetContentColor`, `ResetColors`, `ButtonRect`, `ButtonRectTexture`, `RepeatButtonRect`, `Button`, `RepeatButton`, `Box`, `LabelRect`, `Label`, `ToggleRect`, `Toggle`, `TextField`, `PasswordField`, `TextArea`, `HorizontalSlider`, `VerticalSlider`, `SliderRect`, `GetLastRect`, `BeginArea`, `EndArea`, `BeginHorizontal`, `BeginHorizontal`, `BeginVertical`, `EndVertical`, `BeginScrollView`, `EndScrollView`, `Space`, `FlexibleSpace`, `Separator`, `DrawLine`, `DrawTexture` |
| `GUIStyle` | `background`, `normalTextColor`, `alignment`, `wordWrap`, `fixedWidth`, `fixedHeight`, `stretchWidth`, `stretchHeight`, `padding`, `margin` |
| `Vector3` / `Vector4` / `Vector2` | `New`, `Add`, `Sub`, `Mul`, `Div`, `Lerp`, `ToEuler`, `ToQuanterion`, … |
| `LayerMask` | `New`, `FromName`, `FromNames`, `ContainsLayer`, `AddLayer`, `RemoveLayer`, `Combine`, `Intersect` |
| `Time` | `GetRealTime`, `GetRealTimeMs` (realtime, unscaled) |
| `Input` | `GetKeyDown`, `GetKeyUp`, `GetKey`, `GetButton*`, `GetMouse*`, `GetScreenRect`, `GetMousePosition`, `LockedMouse`, `GetTouchCount`, `GetTouch`, `GetAxis` |
| `Debug` | `Log`, `LogError`, `SendChatMessageError`, `SetConsoleVisible`, `SendConsoleCommand` |
| `File` | `GetModName`, `GetModDescription`, `GetModVersion`, `GetCurrentPlatform`, `GetModSize`, `DoString`, `DoFile`, `GetModRoot`, `GetModsRoot`, `FolderExist`, `FileExist`, `CreateFolder`, `GetAllFolders`, `GetAllFiles`, `ExportFile`, `ImportFile`, `ExportFileBytes`, `ImportFileBytes`, `Get/SetPlayerPrefsVal`, `Get/SetPlayerPrefsStr` |
| `Server` | `SendChatMessage`, `SendServerEvent`, `InMultiplayer`, `SendRules`, `SetObjective`, `SetTimer`, `SetTitle`, `SendAnnouncement`, `AllocateViewID` |
| `SceneManager` | `RegisterSceneLoaded/Unloaded/Created/Cloned/Merged`, `GetAllScenes`, `GetSceneCountInBuildSettings`, `IsSceneValid`, `GetRootObjects`, `GetLoadedScenes`, `GetActiveSceneName`, `SetActiveScene`, `CreateScene`, `CloneScene`, `MergeScenes`, `LoadSceneAdditive`, `UnloadScene`, `ExportSceneOverviewJson`, `MarkDestroyOnNextLoad`, `Dispose` |
| `Event` | `AddListener`, `RemoveListener`, `Clear`, `Invoke`, `New`, `GetSignature` |
| `EventListener` | trigger / collision / mouse callbacks (`InvokeCollisionEnter`, `InvokeTriggerEnter`, …) |
| `Material`, `Mesh`, `Texture`, `Sprite`, `AudioClip`, `ResourceImporter`, `UnknownType` | available, not used by this mod |

`SceneManager` is documented but was **absent from the game dump**, so it is treated as
optional: GoreBoxUtils probes it, and if it is missing the sandbox module falls back to
`EnvironmentMaster.LoadScene` / `GetCurrentScene`. The System page lists it as `missing` if the
running build does not expose it.

### `Main`

Referenced in the documentation examples (`Main.Log`, `Main.SendChatMessageLocal`,
`Main.LoadScene`, `Main.AllocateViewID`, `Main.RegisterCommand`, `Main.SendServerEvent`) but not
present in the game dump. GoreBoxUtils does **not** call `Main.*`; it uses `Debug.Log`,
`EnvironmentMaster.LoadScene` and `Server.SendServerEvent` instead, which are documented in the
dump. `Main` is probed and reported but never required.

## 4. What the API does *not* expose

Recorded here because the original feature request included them, and because a mod that
pretends otherwise would be lying:

| Requested feature | Status | What GoreBoxUtils does instead |
|---|---|---|
| Dedicated rope / wire class | **Not in the API** | `JointBridge` probes `SpringJoint`, `ConfigurableJoint`, `HingeJoint`, `FixedJoint`, `CharacterJoint`, `DistanceJoint`, `RopeJoint`, `WireJoint` through `GameObject.FindAllByComponent`, then reads `Component.GetFields()` and only touches fields the build reports. If nothing is found the physics panel reports that and offers no controls. |
| Joint field names (`breakForce`, `connectedBody`, …) | **UNVERIFIED as a set** | Treated as candidates, discovered at runtime. `JointBridge.summary()` reports which components and which fields were actually found. |
| Freeze object | **No direct API** | `Rigidbody.isKinematic` via `GameObject.GetComponent("Rigidbody")` + `Component.SetField`. Probed per object; a target with no Rigidbody produces the message “no Rigidbody component on target”. |
| Native replay / video capture | **Not in the API** | A transform-level recorder: samples of position / rotation / scale / active flag at a configurable rate into a bounded ring buffer, then writes them back. Clearly labelled as a transform replay, not a screen recorder. |
| Built-in `/rstart`, `/rstop`, `/replay` motion recording | Documented for console commands; **the command list is UNVERIFIED for this build** | Not invoked. Deferring to game console commands that might not exist would produce dead buttons. |
| GoreDoll pose save/load | **No dedicated API** | Full transform-hierarchy serialisation through documented `Transform` members. |
| Direct object spawning by asset path | Only via `GetSpawnPath` + `Instantiate` | Collections store the path reported by the game itself, so a saved object always re-spawns with the same asset. |
| `RCV2Mode` enum values | **UNVERIFIED** | Exposed as a raw integer index with the current value displayed; the mod does not invent mode names. |

## 5. Community projects reviewed (to avoid duplication)

- **`vqbish/GoreBox-Explorer`** — object inspector, GUI widget library, tick manager. GoreBoxUtils
  ships its own UI widgets and does not implement an inspector.
- **`GapAPK/Console-GoreBox-Mod`** — adds a `!console` chat command (`Main:SetConsoleVisible`).
  GoreBoxUtils does not register chat commands.
- **`Sillerstone/gorebox-modding-api-definitions`** — VS Code definition files, not a gameplay mod.
- **`GoreBox-Modding/gorebox_modding_api`** — documentation site, source of the hook list above.
- **`gbpiped/goreboxmpmod`, `vqbish/MultiplayerBox`** — multiplayer mods (game removed MP in 2026).
- **`Roadbobek/*hack-leak`, `superman551/*cheat-table`** — external cheats; deliberately not built on.

## 6. Limitation: in-game verification

The unit suite exercises the mod against a mock of the documented API. It cannot prove the real
singletons behave identically. `tools/self_test.lua` exists for exactly that: run it inside the
game, paste the output in an issue, and the probe either confirms a symbol or marks it missing —
which the mod already surfaces on the System page.