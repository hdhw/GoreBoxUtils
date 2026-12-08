Modular sandbox toolkit for **GoreBox** (F2Games), written entirely in Lua against the game's
MoonSharp modding API. No DLLs, no executable patches, safeMode: true.

## What is in it

- **Physics** — gravity multiplier, runtime *discovery* of rope/wire/joint components and their
  fields, link strength, break/disconnect, collision ignore, clear spawned objects
- **Objects** — save/load named collections of spawn path + transform, duplicate, freeze/unfreeze, reset
- **GoreDolls** — pose capture & replay across the whole transform hierarchy, behaviour writes,
  knockout/wake-up, damage bridge
- **Sandbox** — time of day, weather, navmesh, scene load, RCV2 spawn options, player flags, teleport marks
- **Replay** — bounded transform-level recorder with playback and looping
- **UI** — dark settings panel with category rail, searchable settings, toggles, sliders,
  descriptions, and a System page showing which API symbols this build actually exposes

## Install

Extract into  %USERPROFILE%\AppData\LocalLow\F2Games\GoreBox\Mods\  so that
Mods\GoreBoxUtils\info.json exists, then launch GoreBox and press F8.

## Honesty note

Every feature is gated behind runtime probing of the documented API. If your build does not
expose something, the panel says so instead of showing a button that does nothing. The release
zip ships the self-test probe so you can check your own build:
	ools/self_test.lua.
