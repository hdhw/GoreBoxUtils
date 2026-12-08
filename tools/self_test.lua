---
--- GoreBoxUtils in-game self test.
---
--- This file is NOT loaded by the mod. Copy it into the game's Mods folder next
--- to GoreBoxUtils (its own folder is fine), open the console, and run it to
--- verify the live API surface of the build you are on:
---
---     Mods/GBUS_SelfTest/self_test.lua
---
--- It prints, and never writes to, the game. Every check is read-only.
---

local function section(title)
    print("")
    print("== " .. title .. " ==")
end

local function line(label, value)
    print(string.format("   %-38s %s", tostring(label), tostring(value)))
end

local function probe(path)
    local obj = _G
    local parts = {}
    for part in tostring(path):gmatch("[^%.]+") do parts[#parts + 1] = part end
    for i = 1, #parts do
        local ok, value = pcall(function() return obj[parts[i]] end)
        if not ok then return false, "unreadable" end
        if value == nil then return false, "absent" end
        obj = value
    end
    return true, "ok(" .. type(obj) .. ")"
end

section("GoreBox build")
line("File.GetCurrentPlatform", File and File.GetCurrentPlatform() or "File API absent")
line("File.GetModRoot", File and File.GetModRoot() or "absent")
line("File.GetModVersion", File and File.GetModVersion() or "absent")
line("EnvironmentMaster.GetCurrentScene",
    EnvironmentMaster and EnvironmentMaster.GetCurrentScene() or "EnvironmentMaster absent")

section("API surface used by GoreBoxUtils")
local required = {
    "Physic.Gravity", "Physic.IgnoreCollision", "Physic.Raycast", "Physic.OverlapSphere",
    "GameObject.Copy", "GameObject.Create", "GameObject.Instantiate", "GameObject.InstantiateLocal",
    "GameObject.Destroy", "GameObject.DestroyLocal", "GameObject.ClearObjects",
    "GameObject.FindByName", "GameObject.FindAllByTag", "GameObject.FindAllByComponent",
    "GameObject.GetSpawnPath", "GameObject.GetComponent", "GameObject.GetComponentInChildren",
    "GameObject.GetGoreDollMaster", "GameObject.GetDamageSystem", "GameObject.AddDamageSystem",
    "GameObject.AddComponent", "GameObject.GetInstanceID",
    "Transform.Position", "Transform.LocalPosition", "Transform.LocalScale",
    "Transform.Rotation", "Transform.LocalRotation", "Transform.ChildCount",
    "Transform.GetChild", "Transform.Find", "Transform.Forward",
    "Vector3.New", "Vector4.New", "Vector2.New",
    "GUI.ButtonRect", "GUI.LabelRect", "GUI.ToggleRect", "GUI.SliderRect", "GUI.TextField",
    "GUI.BeginArea", "GUI.EndArea", "GUI.BeginScrollView", "GUI.EndScrollView",
    "GUI.NewStyle", "GUI.Box", "GUI.SetColor", "GUI.ResetColors",
    "Debug.Log", "Debug.LogError", "Debug.SetConsoleVisible",
    "Player.GetLocal", "Player.Teleport", "Player.SendChatMessage",
    "PlayerMaster.SpawnablePath", "PlayerMaster.RCV2Mode", "PlayerMaster.Speed",
    "PlayerMaster.CreatorMode", "PlayerMaster.Ragdoll", "PlayerMaster.Do3rdPerson",
    "PlayerMaster.TrirdPersonCameraUp", "PlayerMaster.TrirdPersonCameraFollowDistance",
    "EnvironmentMaster.Time", "EnvironmentMaster.MinutesPerSecond", "EnvironmentMaster.SetWeather",
    "EnvironmentMaster.LoadScene", "EnvironmentMaster.GetCurrentScene",
    "EnvironmentMaster.GenerateNavMesh",
    "File.DoFile", "File.GetModRoot", "File.ExportFile", "File.ImportFile",
    "File.SetPlayerPrefsStr", "File.GetPlayerPrefsStr",
    "Input.GetKeyDown", "Input.GetScreenRect",
    "Time.GetRealTimeMs",
    "Server.SendRules",
    "SceneManager", "SceneManager.GetLoadedScenes", "SceneManager.LoadSceneAdditive",
}

local okCount, missing = 0, {}
for _, path in ipairs(required) do
    local ok, detail = probe(path)
    if ok then
        okCount = okCount + 1
    else
        missing[#missing + 1] = path .. " (" .. detail .. ")"
    end
    line(path, detail)
end

section("Summary")
line("available", okCount .. " / " .. #required)
if #missing > 0 then
    line("missing", "")
    for _, entry in ipairs(missing) do print("      - " .. entry) end
end
print("")
print("Features whose required symbols are listed above are shown as")
print("'unavailable' in the GoreBoxUtils panel; everything else is enabled.")