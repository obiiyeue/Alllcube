--==================================================
-- YMIR | AUTO BOUNTY HUNT V2
-- Single-file modular Luau implementation
--
-- Settings is the authoritative external configuration.
-- Set _G.YmirSettings before executing this script, or edit DEFAULT_SETTINGS.
-- Existing settings are never overwritten; missing keys are filled in only.
--
-- Runtime adapters may be supplied through _G.YmirRuntime:
--   Data.GetLevel(player), Data.GetBounty(player), Data.GetSea(player)
--   Data.GetRaceEnergy(player), Data.IsRaceTransformed(player)
--   Data.IsCastingSkill(player), DetectTeam(player)
--   Input.Key(key), Input.Click(), UseSkill(group, key), Dash(key), Dodge(key)
--   HopServer()
--==================================================

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local TeleportService = game:GetService("TeleportService")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

local DEFAULT_SETTINGS = {
    Enable = true,
    Team = "Pirate",

    ["Aim Prediction"] = 0.5,
    ["Target Time"] = 20,

    Target = {
        MinLevel = 1,
        MaxLevel = 0,          -- 0 = no maximum
        LevelTolerance = 150,  -- 0 = disable relative level filtering
        MinBounty = 0,
        MaxDistance = 2500,    -- 0 = unlimited
        ScanInterval = 0.75,
        SkipCooldown = 8,
        SelectionDelay = 0.25,
    },

    Movement = {
        Enable = true,
        EngageDistance = 18,
        StopDistance = 10,
        RepathInterval = 0.25,
        FollowHeight = 0,
        TeleportDistance = 0,  -- 0 = disable long-distance teleport follow
    },

    Aimbot = {
        Enable = true,
        TargetPart = "HumanoidRootPart",
        PredictionCap = 80,
        AirMultiplier = 1.15,
        Smoothing = 1,
    },

    ["Method Click"] = {
        Enable = true,
        ["Click Gun"] = true,
        ["Click Melee"] = true,
        ["Click Sword"] = true,
        ["Click Fruit"] = true,
        LowHealth = 35,
        ["Delay Click"] = 0.18,
    },

    ["Method Use Skill"] = {
        Enable = true,
        ["Use Random"] = true,
        ["Use Number"] = false,
        ["Skill Order"] = { "Z", "X", "C", "V", "F" },
        SkillDelay = 0.15,
    },

    ["Use random skill if player target low health"] = {
        Enable = true,
        ["Low Health"] = 30,
    },

    Weapons = {
        Melee = {
            Enable = true,
            Z = true,
            X = true,
            C = true,
        },
        ["Blox Fruit"] = {
            Enable = true,
            Z = true,
            X = true,
            C = true,
            V = true,
            F = true,
        },
        Gun = {
            Enable = true,
            Z = true,
            X = true,
        },
        Sword = {
            Enable = true,
            Z = true,
            X = true,
        },
    },

    SkillCooldowns = {
        Melee = { Z = 0.8, X = 1.2, C = 2.0 },
        ["Blox Fruit"] = { Z = 1.0, X = 1.4, C = 2.2, V = 3.0, F = 4.0 },
        Gun = { Z = 0.7, X = 1.3 },
        Sword = { Z = 0.9, X = 1.5 },
    },

    ["Race V4"] = {
        Enable = true,
        Cooldown = 5,
        RequiredEnergy = 100,
        EnergyAttribute = "RaceEnergy",
        TransformedAttribute = "RaceTransformed",
        Key = "R",
    },

    SafeZone = {
        Enable = true,
        LowHealth = 25,
        MaxHealth = 85,
        ["Teleport Y"] = 500,
        TeleportCooldown = 1.5,
    },

    ["Dodge Skill Player"] = {
        Enable = true,
        Radius = 35,
        Cooldown = 1.0,
        Key = "Space",
    },

    ["Spam Dash"] = {
        Enable = true,
        Delay = 0.35,
        Key = "Space",
    },

    Server = {
        Enable = true,
        ScanAttempts = 2,
        HopDelay = 4,
        HopCooldown = 30,
        AllowTeleportService = false,
    },
}

--==================================================
-- UTILITIES
--==================================================

local State
local MovementManager

local Util = {}

function Util.DeepCopy(value)
    if type(value) ~= "table" then
        return value
    end

    local copy = {}
    for key, child in pairs(value) do
        copy[key] = Util.DeepCopy(child)
    end
    return copy
end

function Util.MergeMissing(target, defaults)
    for key, defaultValue in pairs(defaults) do
        if type(defaultValue) == "table" then
            if type(target[key]) ~= "table" then
                target[key] = {}
            end
            Util.MergeMissing(target[key], defaultValue)
        elseif target[key] == nil then
            target[key] = Util.DeepCopy(defaultValue)
        end
    end
    return target
end

function Util.IsEnabled(value)
    if type(value) == "boolean" then
        return value
    end
    if type(value) == "table" then
        return value.Enable == true
    end
    return false
end

function Util.Clamp(value, minimum, maximum)
    return math.clamp(value, minimum, maximum)
end

function Util.FormatNumber(value)
    value = math.floor(tonumber(value) or 0)
    local sign = value < 0 and "-" or ""
    value = math.abs(value)

    local formatted = tostring(value)
    while true do
        local replacements
        formatted, replacements = string.gsub(formatted, "^(-?%d+)(%d%d%d)", "%1,%2")
        if replacements == 0 then
            break
        end
    end

    return sign .. formatted
end

function Util.FormatTime(seconds)
    seconds = math.max(0, math.floor(tonumber(seconds) or 0))
    local hours = math.floor(seconds / 3600)
    local minutes = math.floor((seconds % 3600) / 60)
    local secs = seconds % 60
    return string.format("%02d:%02d:%02d", hours, minutes, secs)
end

function Util.Lower(value)
    return string.lower(tostring(value or ""))
end

function Util.SafeCall(callback, ...)
    if type(callback) ~= "function" then
        return false, "callback is not a function"
    end
    return pcall(callback, ...)
end

function Util.Guarded(label, callback, ...)
    local success, result = pcall(callback, ...)
    if not success then
        State.ErrorCount = (State.ErrorCount or 0) + 1
        warn("[Ymir][" .. tostring(label) .. "] " .. tostring(result))
        return false, result
    end
    return true, result
end

local Runtime = type(_G.YmirRuntime) == "table" and _G.YmirRuntime or {}
_G.YmirRuntime = Runtime

local CustomUseSkill = type(Runtime.UseSkill) == "function" and Runtime.UseSkill or nil
local CustomDash = type(Runtime.Dash) == "function" and Runtime.Dash or nil
local CustomDodge = type(Runtime.Dodge) == "function" and Runtime.Dodge or nil

local KEY_CODES = {
    Z = Enum.KeyCode.Z,
    X = Enum.KeyCode.X,
    C = Enum.KeyCode.C,
    V = Enum.KeyCode.V,
    F = Enum.KeyCode.F,
    R = Enum.KeyCode.R,
    Space = Enum.KeyCode.Space,
}

function Runtime.PressKey(key)
    if Runtime.Input and type(Runtime.Input.Key) == "function" then
        local success, result = pcall(Runtime.Input.Key, key)
        return success, result
    end

    local keyCode = KEY_CODES[key]
    if not keyCode then
        return false, "unsupported key"
    end

    local success = pcall(function()
        VirtualInputManager:SendKeyEvent(true, keyCode, false, game)
        task.delay(0.05, function()
            pcall(function()
                VirtualInputManager:SendKeyEvent(false, keyCode, false, game)
            end)
        end)
    end)

    return success
end

function Runtime.Click()
    if Runtime.Input and type(Runtime.Input.Click) == "function" then
        local success, result = pcall(Runtime.Input.Click)
        return success, result
    end

    local success = pcall(function()
        VirtualInputManager:SendMouseButtonEvent(
            Enum.UserInputType.MouseButton1,
            true,
            game:GetService("Workspace"),
            Vector3.zero
        )
        task.delay(0.04, function()
            pcall(function()
                VirtualInputManager:SendMouseButtonEvent(
                    Enum.UserInputType.MouseButton1,
                    false,
                    game:GetService("Workspace"),
                    Vector3.zero
                )
            end)
        end)
    end)

    return success
end

function Runtime.UseSkill(group, key)
    if type(Runtime.Skills) == "function" then
        local success, result = pcall(Runtime.Skills, group, key)
        return success, result
    end
    if CustomUseSkill then
        local success, result = pcall(CustomUseSkill, group, key)
        return success, result
    end
    return Runtime.PressKey(key)
end

function Runtime.Dash(key)
    if CustomDash then
        local success, result = pcall(CustomDash, key)
        return success, result
    end
    return Runtime.PressKey(key or "Space")
end

function Runtime.Dodge(key)
    if CustomDodge then
        local success, result = pcall(CustomDodge, key)
        return success, result
    end
    return Runtime.PressKey(key or "Space")
end

--==================================================
-- SHARED STATE
--==================================================

State = {
    Alive = true,
    Running = false,
    FarmState = "INITIALIZING",

    Settings = nil,
    Target = nil,
    Candidates = {},
    TargetVersion = 0,
    Skipped = {},

    Session = {
        Earned = 0,
        Kills = 0,
        TotalBounty = 0,
        StartTime = os.clock(),
        LastLocalBounty = nil,
    },

    Scan = {
        LastScan = 0,
        NoTargetSince = nil,
        EmptyAttempts = 0,
        LastSuitableCount = 0,
    },

    Movement = {
        Mode = "Stopped",
        Token = 0,
        LastRepath = 0,
        Destination = nil,
    },

    SafeZone = {
        Active = false,
        Phase = "Idle",
        LastTeleport = 0,
    },

    Race = {
        Effective = false,
        Transformed = false,
        LastAttempt = -math.huge,
        AwaitingConfirmationUntil = 0,
    },

    Combat = {
        BusyUntil = 0,
        LastAction = -math.huge,
        LastClick = {},
        LastDash = -math.huge,
        LastDodge = -math.huge,
        NumberIndex = 0,
        MonitorUntil = 0,
        Cooldowns = {},
    },

    Local = nil,
    LastCharacter = nil,
    RecoveringUntil = 0,
    SelectAfter = 0,
    LastHop = -math.huge,
    SkipRequested = false,
    HopRequested = false,
    ErrorCount = 0,
    WarningFlags = {},
    Modules = {},
}

--==================================================
-- SETTINGS MANAGER
--==================================================

local SettingsManager = {}

function SettingsManager.Init()
    local external = _G.YmirSettings
    if type(external) ~= "table" then
        external = Util.DeepCopy(DEFAULT_SETTINGS)
        _G.YmirSettings = external
    else
        Util.MergeMissing(external, DEFAULT_SETTINGS)
    end

    State.Settings = external
    State.Running = external.Enable ~= false
end

function SettingsManager.Refresh()
    local external = _G.YmirSettings
    if type(external) == "table" then
        if external ~= State.Settings then
            Util.MergeMissing(external, DEFAULT_SETTINGS)
            State.Settings = external
        end
    end

    if State.Settings and State.Settings.Enable == false then
        State.Running = false
    end
end

function SettingsManager.Get(path, defaultValue)
    local current = State.Settings
    for _, key in ipairs(path) do
        if type(current) ~= "table" then
            return defaultValue
        end
        current = current[key]
    end

    if current == nil then
        return defaultValue
    end
    return current
end

function SettingsManager.IsEnabled(path)
    return Util.IsEnabled(SettingsManager.Get(path, false))
end

State.Modules.SettingsManager = SettingsManager

--==================================================
-- DATA PROVIDER
--==================================================

local DataProvider = {}

local function ReadNumberAttribute(player, names)
    for _, name in ipairs(names) do
        local value = player:GetAttribute(name)
        if type(value) == "number" then
            return value
        end
    end
    return nil
end

local function ReadLeaderstatNumber(player, names)
    local leaderstats = player:FindFirstChild("leaderstats")
    if not leaderstats then
        return nil
    end

    for _, name in ipairs(names) do
        local value = leaderstats:FindFirstChild(name)
        if value and (value:IsA("IntValue") or value:IsA("NumberValue")) then
            return value.Value
        end
    end
    return nil
end

function DataProvider.Level(player)
    if Runtime.Data and type(Runtime.Data.GetLevel) == "function" then
        local success, value = pcall(Runtime.Data.GetLevel, player)
        if success and type(value) == "number" then
            return value
        end
    end

    local value = ReadNumberAttribute(player, { "Level", "PlayerLevel", "DataLevel" })
    if value ~= nil then
        return value
    end

    value = ReadLeaderstatNumber(player, { "Level", "PlayerLevel" })
    return value or 0
end

function DataProvider.Bounty(player)
    if Runtime.Data and type(Runtime.Data.GetBounty) == "function" then
        local success, value = pcall(Runtime.Data.GetBounty, player)
        if success and type(value) == "number" then
            return value
        end
    end

    local value = ReadNumberAttribute(player, { "Bounty", "BountyValue" })
    if value ~= nil then
        return value
    end

    value = ReadLeaderstatNumber(player, { "Bounty", "BountyValue" })
    return value or 0
end

function DataProvider.Sea(player)
    if Runtime.Data and type(Runtime.Data.GetSea) == "function" then
        local success, value = pcall(Runtime.Data.GetSea, player)
        if success and type(value) == "number" then
            return value
        end
    end

    local value = ReadNumberAttribute(player, { "Sea", "CurrentSea", "World" })
    if value ~= nil then
        return value
    end

    value = ReadLeaderstatNumber(player, { "Sea", "CurrentSea" })
    return value or 0
end

function DataProvider.RaceEnergy(player)
    if Runtime.Data and type(Runtime.Data.GetRaceEnergy) == "function" then
        local success, value = pcall(Runtime.Data.GetRaceEnergy, player)
        if success and type(value) == "number" then
            return value
        end
    end

    local attribute = SettingsManager.Get({ "Race V4", "EnergyAttribute" }, "RaceEnergy")
    local value = player:GetAttribute(attribute)
    if type(value) ~= "number" and player.Character then
        value = player.Character:GetAttribute(attribute)
    end
    return type(value) == "number" and value or 0
end

function DataProvider.RaceTransformed(player)
    if Runtime.Data and type(Runtime.Data.IsRaceTransformed) == "function" then
        local success, value = pcall(Runtime.Data.IsRaceTransformed, player)
        if success then
            return value == true
        end
    end

    local attribute = SettingsManager.Get({ "Race V4", "TransformedAttribute" }, "RaceTransformed")
    local value = player:GetAttribute(attribute)
    if type(value) ~= "boolean" and player.Character then
        value = player.Character:GetAttribute(attribute)
    end
    return value == true
end

function DataProvider.IsCastingSkill(player)
    if Runtime.Data and type(Runtime.Data.IsCastingSkill) == "function" then
        local success, value = pcall(Runtime.Data.IsCastingSkill, player)
        if success then
            return value == true
        end
    end

    local casting = player:GetAttribute("CastingSkill")
        or player:GetAttribute("UsingSkill")
        or player:GetAttribute("InSkillAnimation")

    if type(casting) == "boolean" then
        return casting
    end

    local skillName = player:GetAttribute("SkillName")
    return type(skillName) == "string" and skillName ~= ""
end

State.Modules.DataProvider = DataProvider

--==================================================
-- TEAM DETECTOR
--==================================================

local TeamDetector = {}

function TeamDetector.Detect(player)
    if type(Runtime.DetectTeam) == "function" then
        local success, value = pcall(Runtime.DetectTeam, player)
        if success and type(value) == "string" and value ~= "" then
            return value
        end
    end

    if player.Team and player.Team.Name then
        return player.Team.Name
    end

    local teamAttribute = player:GetAttribute("Team")
        or player:GetAttribute("Faction")
        or player:GetAttribute("Side")

    if type(teamAttribute) == "string" and teamAttribute ~= "" then
        return teamAttribute
    end

    if player.Character then
        local characterTeam = player.Character:GetAttribute("Team")
            or player.Character:GetAttribute("Faction")
        if type(characterTeam) == "string" and characterTeam ~= "" then
            return characterTeam
        end
    end

    return "Unknown"
end

function TeamDetector.Matches(playerTeam, configuredTeam)
    configuredTeam = tostring(configuredTeam or "Any")
    if configuredTeam == "Any" or configuredTeam == "All" then
        return true
    end
    return Util.Lower(playerTeam) == Util.Lower(configuredTeam)
end

State.Modules.TeamDetector = TeamDetector

--==================================================
-- PLAYER DETECTOR
--==================================================

local PlayerDetector = {}

function PlayerDetector.Describe(player)
    local character = player.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local root = character and (
        character:FindFirstChild("HumanoidRootPart")
        or character.PrimaryPart
    )

    local localCharacter = LocalPlayer.Character
    local localRoot = localCharacter and (
        localCharacter:FindFirstChild("HumanoidRootPart")
        or localCharacter.PrimaryPart
    )

    local position = root and root.Position or nil
    local distance = math.huge
    if position and localRoot then
        distance = (position - localRoot.Position).Magnitude
    end

    local health = humanoid and humanoid.Health or 0
    local maxHealth = humanoid and humanoid.MaxHealth or 0
    local alive = humanoid ~= nil
        and health > 0
        and character ~= nil
        and character.Parent ~= nil

    local accessible = root ~= nil
        and root.Parent ~= nil
        and root:IsDescendantOf(Workspace)

    local combatState = player:GetAttribute("InCombat")
    local active = alive and combatState ~= false

    local velocity = root and root.AssemblyLinearVelocity or Vector3.zero
    local airborne = humanoid ~= nil and humanoid.FloorMaterial == Enum.Material.Air

    return {
        Player = player,
        Username = player.Name,
        DisplayName = player.DisplayName,
        UserId = player.UserId,
        Level = DataProvider.Level(player),
        Team = TeamDetector.Detect(player),
        Bounty = DataProvider.Bounty(player),
        Sea = DataProvider.Sea(player),
        Health = health,
        MaxHealth = maxHealth,
        HealthPercent = maxHealth > 0 and (health / maxHealth) * 100 or 0,
        Distance = distance,
        Position = position,
        Velocity = velocity,
        Airborne = airborne,
        Alive = alive,
        Active = active,
        Accessible = accessible,
        Character = character,
        Humanoid = humanoid,
        Root = root,
        Timestamp = os.clock(),
    }
end

function PlayerDetector.Scan()
    local result = {}
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer then
            local description = PlayerDetector.Describe(player)
            if description.Alive and description.Accessible then
                table.insert(result, description)
            end
        end
    end
    return result
end

State.Modules.PlayerDetector = PlayerDetector

--==================================================
-- TARGET MANAGER
--==================================================

local TargetManager = {}

function TargetManager.IsSkipped(userId, now)
    local expires = State.Skipped[userId]
    return expires ~= nil and expires > now
end

function TargetManager.MarkSkipped(userId, now)
    local cooldown = SettingsManager.Get({ "Target", "SkipCooldown" }, 8)
    State.Skipped[userId] = now + math.max(0, cooldown)
end

function TargetManager.MeetsRequirements(candidate, localLevel, now)
    if not candidate or candidate.Player == LocalPlayer then
        return false
    end
    if not candidate.Alive or not candidate.Accessible then
        return false
    end

    local configuredTeam = SettingsManager.Get({ "Team" }, "Pirate")
    if not TeamDetector.Matches(candidate.Team, configuredTeam) then
        return false
    end

    local level = candidate.Level or 0
    local minLevel = SettingsManager.Get({ "Target", "MinLevel" }, 1)
    local maxLevel = SettingsManager.Get({ "Target", "MaxLevel" }, 0)
    local tolerance = SettingsManager.Get({ "Target", "LevelTolerance" }, 0)

    if level <= 0 then
        return false
    end
    if level < minLevel then
        return false
    end
    if maxLevel > 0 and level > maxLevel then
        return false
    end
    if tolerance > 0 and localLevel and localLevel > 0 then
        if math.abs(level - localLevel) > tolerance then
            return false
        end
    end

    local minBounty = SettingsManager.Get({ "Target", "MinBounty" }, 0)
    if (candidate.Bounty or 0) < minBounty then
        return false
    end

    local maxDistance = SettingsManager.Get({ "Target", "MaxDistance" }, 0)
    if maxDistance > 0 and candidate.Distance > maxDistance then
        return false
    end

    if TargetManager.IsSkipped(candidate.UserId, now) then
        return false
    end

    return true
end

function TargetManager.Score(candidate, localLevel)
    local levelDifference = localLevel and localLevel > 0
        and math.abs((candidate.Level or 0) - localLevel)
        or 0

    local score = 100000 - math.min(levelDifference, 100000)
    score += math.log10(math.max(0, candidate.Bounty or 0) + 1) * 1200

    if candidate.Active then
        score += 400
    end
    if candidate.Team ~= "Unknown" then
        score += 250
    end
    if candidate.Distance < 250 then
        score += 100
    end

    return score
end

function TargetManager.Select(candidates, localLevel, now)
    local suitable = {}

    for _, candidate in ipairs(candidates) do
        if TargetManager.MeetsRequirements(candidate, localLevel, now) then
            table.insert(suitable, candidate)
        end
    end

    table.sort(suitable, function(a, b)
        local scoreA = TargetManager.Score(a, localLevel)
        local scoreB = TargetManager.Score(b, localLevel)
        if scoreA == scoreB then
            return (a.Distance or math.huge) < (b.Distance or math.huge)
        end
        return scoreA > scoreB
    end)

    State.Scan.LastSuitableCount = #suitable

    if #suitable == 0 then
        return nil
    end

    local freshCandidate = PlayerDetector.Describe(suitable[1].Player)
    if not TargetManager.MeetsRequirements(freshCandidate, localLevel, now) then
        return nil
    end

    TargetManager.Set(freshCandidate, now)
    return State.Target
end

function TargetManager.Set(candidate, now)
    now = now or os.clock()
    candidate.AssignedAt = now
    candidate.Version = (State.TargetVersion or 0) + 1
    State.Target = candidate
    State.TargetVersion = candidate.Version
    State.Movement.Token = (State.Movement.Token or 0) + 1
    State.Movement.Destination = nil
    State.Scan.NoTargetSince = nil
    State.SelectAfter = now + SettingsManager.Get({ "Target", "SelectionDelay" }, 0.25)
end

function TargetManager.Update(candidate)
    if not State.Target or not candidate then
        return
    end
    if State.Target.UserId ~= candidate.UserId then
        return
    end

    candidate.AssignedAt = State.Target.AssignedAt
    candidate.Version = State.TargetVersion
    State.Target = candidate
end

function TargetManager.Validate(candidate, localLevel, now)
    return TargetManager.MeetsRequirements(candidate, localLevel, now)
end

function TargetManager.Clear(reason, markSkipped)
    local previous = State.Target
    if previous and markSkipped then
        TargetManager.MarkSkipped(previous.UserId, os.clock())
    end

    State.Target = nil
    State.TargetVersion = (State.TargetVersion or 0) + 1
    State.Movement.Token = (State.Movement.Token or 0) + 1
    State.Movement.Destination = nil
    State.SelectAfter = os.clock() + SettingsManager.Get({ "Target", "SelectionDelay" }, 0.25)

    if MovementManager then
        MovementManager.Cancel(reason or "target cleared")
    end

    return previous
end

function TargetManager.Skip()
    State.SkipRequested = true
end

function TargetManager.Complete(reason)
    local previous = State.Target
    TargetManager.Clear(reason or "completed", true)
    return previous
end

State.Modules.TargetManager = TargetManager

--==================================================
-- MOVEMENT MANAGER
--==================================================

MovementManager = {}

function MovementManager.GetRoot()
    local character = LocalPlayer.Character
    return character and (
        character:FindFirstChild("HumanoidRootPart")
        or character.PrimaryPart
    )
end

function MovementManager.GetHumanoid()
    local character = LocalPlayer.Character
    return character and character:FindFirstChildOfClass("Humanoid")
end

function MovementManager.StopMovement()
    local humanoid = MovementManager.GetHumanoid()
    local root = MovementManager.GetRoot()
    if humanoid and root then
        pcall(function()
            humanoid:MoveTo(root.Position)
            humanoid:Move(Vector3.zero)
        end)
    end
end

function MovementManager.Cancel(reason)
    local hadMovement = State.Movement.Mode ~= "Stopped"
        or State.Movement.Destination ~= nil

    if hadMovement then
        State.Movement.Token = (State.Movement.Token or 0) + 1
        MovementManager.StopMovement()
    end

    State.Movement.Mode = "Stopped"
    State.Movement.Destination = nil
end

function MovementManager.SetRecovering(force)
    local needsReset = force == true
        or State.Movement.Mode ~= "Recovering"
        or State.Movement.Destination ~= nil

    if not needsReset then
        return
    end

    State.Movement.Token = (State.Movement.Token or 0) + 1
    State.Movement.Mode = "Recovering"
    State.Movement.Destination = nil
    MovementManager.StopMovement()
end

function MovementManager.MoveTo(position, mode, now)
    if not position then
        MovementManager.Cancel("missing destination")
        return false
    end

    local humanoid = MovementManager.GetHumanoid()
    local root = MovementManager.GetRoot()
    if not humanoid or not root then
        MovementManager.Cancel("missing character")
        return false
    end

    local interval = SettingsManager.Get({ "Movement", "RepathInterval" }, 0.25)
    if now - State.Movement.LastRepath < interval then
        return true
    end

    local destination = position + Vector3.new(
        0,
        SettingsManager.Get({ "Movement", "FollowHeight" }, 0),
        0
    )

    if State.Movement.Destination and (destination - State.Movement.Destination).Magnitude < 1 then
        State.Movement.Mode = mode
        return true
    end

    local success = pcall(function()
        humanoid:MoveTo(destination)
    end)

    if success then
        State.Movement.LastRepath = now
        State.Movement.Destination = destination
        State.Movement.Mode = mode
    else
        MovementManager.Cancel("move failed")
    end

    return success
end

function MovementManager.TeleportTo(cframe, now)
    local root = MovementManager.GetRoot()
    if not root or not cframe then
        return false
    end

    State.Movement.Token = (State.Movement.Token or 0) + 1
    State.Movement.Destination = nil

    local success = pcall(function()
        root.CFrame = cframe
    end)

    if success then
        State.Movement.Mode = "Recovering"
    end
    return success
end

function MovementManager.Update(target, now)
    if State.SafeZone.Active or now < State.RecoveringUntil then
        MovementManager.SetRecovering()
        return
    end

    if not SettingsManager.IsEnabled({ "Movement", "Enable" }) then
        MovementManager.Cancel("movement disabled")
        return
    end

    if not target or not target.Alive or not target.Accessible or not target.Position then
        MovementManager.Cancel("no valid target")
        State.Movement.Mode = "Stopped"
        return
    end

    local root = MovementManager.GetRoot()
    if not root then
        MovementManager.SetRecovering()
        return
    end

    local distance = (target.Position - root.Position).Magnitude
    local engageDistance = SettingsManager.Get({ "Movement", "EngageDistance" }, 18)
    local stopDistance = SettingsManager.Get({ "Movement", "StopDistance" }, 10)

    if distance <= math.max(stopDistance, engageDistance) then
        if State.Movement.Mode ~= "Engaging" or State.Movement.Destination ~= nil then
            MovementManager.StopMovement()
        end
        State.Movement.Mode = "Engaging"
        State.Movement.Destination = nil
        return
    end

    local teleportDistance = SettingsManager.Get({ "Movement", "TeleportDistance" }, 0)
    if teleportDistance > 0 and distance >= teleportDistance then
        local success = MovementManager.TeleportTo(
            CFrame.new(target.Position + Vector3.new(0, 3, 0)),
            now
        )
        if success then
            State.Movement.Mode = "Moving"
        end
        return
    end

    MovementManager.MoveTo(target.Position, distance > 120 and "Tracking" or "Moving", now)
end

State.Modules.MovementManager = MovementManager

--==================================================
-- SAFE ZONE MANAGER
--==================================================

local SafeZoneManager = {}

function SafeZoneManager.Reset()
    State.SafeZone.Active = false
    State.SafeZone.Phase = "Idle"
    State.SafeZone.LastTeleport = 0
end

function SafeZoneManager.Update(now)
    if not SettingsManager.IsEnabled({ "SafeZone", "Enable" }) then
        SafeZoneManager.Reset()
        return false
    end

    local humanoid = MovementManager.GetHumanoid()
    local root = MovementManager.GetRoot()
    if not humanoid or not root then
        SafeZoneManager.Reset()
        return false
    end

    local maxHealth = humanoid.MaxHealth
    if maxHealth <= 0 then
        SafeZoneManager.Reset()
        return false
    end

    local healthPercent = (humanoid.Health / maxHealth) * 100
    local lowHealth = SettingsManager.Get({ "SafeZone", "LowHealth" }, 25)
    local recoverHealth = SettingsManager.Get({ "SafeZone", "MaxHealth" }, 85)
    local teleportY = SettingsManager.Get({ "SafeZone", "Teleport Y" }, 500)
    local cooldown = SettingsManager.Get({ "SafeZone", "TeleportCooldown" }, 1.5)

    if not State.SafeZone.Active and healthPercent <= lowHealth then
        State.SafeZone.Active = true
        State.SafeZone.Phase = "Evading"
        State.SafeZone.LastTeleport = -math.huge
        State.Combat.BusyUntil = now + 0.75
        MovementManager.SetRecovering()
    end

    if not State.SafeZone.Active then
        return false
    end

    if healthPercent >= recoverHealth then
        State.SafeZone.Active = false
        State.SafeZone.Phase = "Recovered"
        State.Combat.BusyUntil = now + 0.35
        return false
    end

    State.SafeZone.Phase = "Evading"

    if now - State.SafeZone.LastTeleport >= cooldown then
        local currentPosition = root.Position
        local destination = CFrame.new(
            currentPosition.X,
            teleportY,
            currentPosition.Z
        )

        MovementManager.TeleportTo(destination, now)
        State.SafeZone.LastTeleport = now
    end

    return true
end

State.Modules.SafeZoneManager = SafeZoneManager

--==================================================
-- WEAPON MANAGER
--==================================================

local WeaponManager = {}
local GROUP_SKILLS = {
    Melee = { "Z", "X", "C" },
    ["Blox Fruit"] = { "Z", "X", "C", "V", "F" },
    Gun = { "Z", "X" },
    Sword = { "Z", "X" },
}

function WeaponManager.ClassifyTool(tool)
    if not tool then
        return "Melee"
    end

    local hint = Util.Lower(tool.Name .. " " .. (tool.ToolTip or ""))
    if hint:find("fruit") or hint:find("blox") then
        return "Blox Fruit"
    elseif hint:find("gun") or hint:find("flintlock") or hint:find("musket") then
        return "Gun"
    elseif hint:find("sword") or hint:find("katana") or hint:find("cutlass") then
        return "Sword"
    end
    return "Melee"
end

function WeaponManager.CurrentGroup()
    local character = LocalPlayer.Character
    local tool = character and character:FindFirstChildOfClass("Tool")
    return WeaponManager.ClassifyTool(tool)
end

function WeaponManager.IsGroupEnabled(group)
    return SettingsManager.IsEnabled({ "Weapons", group, "Enable" })
end

function WeaponManager.IsSkillEnabled(group, key)
    if not WeaponManager.IsGroupEnabled(group) then
        return false
    end
    return SettingsManager.Get({ "Weapons", group, key }, false) == true
end

function WeaponManager.GetAllowedSkills(group)
    local allowed = {}
    for _, key in ipairs(GROUP_SKILLS[group] or {}) do
        if WeaponManager.IsSkillEnabled(group, key) then
            table.insert(allowed, key)
        end
    end
    return allowed
end

State.Modules.WeaponManager = WeaponManager

--==================================================
-- SKILL MANAGER
--==================================================

local SkillManager = {}

function SkillManager.GetMode()
    local randomEnabled = SettingsManager.Get({ "Method Use Skill", "Use Random" }, false) == true
    local numberEnabled = SettingsManager.Get({ "Method Use Skill", "Use Number" }, false) == true

    if randomEnabled == numberEnabled then
        return "None"
    end
    return randomEnabled and "Random" or "Number"
end

function SkillManager.GetCooldown(group, key)
    return SettingsManager.Get({ "SkillCooldowns", group, key }, 1.0)
end

function SkillManager.IsReady(group, key, now)
    local cooldownKey = tostring(group) .. ":" .. tostring(key)
    local readyAt = State.Combat.Cooldowns[cooldownKey] or 0
    return now >= readyAt
end

function SkillManager.GetReadySkills(group, target, now)
    if not target or not target.Alive or not target.Accessible then
        return {}
    end

    local ready = {}
    for _, key in ipairs(WeaponManager.GetAllowedSkills(group)) do
        if SkillManager.IsReady(group, key, now) then
            table.insert(ready, key)
        end
    end
    return ready
end

function SkillManager.Pick(group, target, now)
    if not SettingsManager.IsEnabled({ "Method Use Skill", "Enable" }) then
        return nil
    end
    if not WeaponManager.IsGroupEnabled(group) then
        return nil
    end

    local mode = SkillManager.GetMode()
    if mode == "None" then
        if not State.WarningFlags.SkillModeConflict then
            State.WarningFlags.SkillModeConflict = true
            warn("[Ymir] Method Use Skill: enable exactly one of Use Random or Use Number.")
        end
        return nil
    end
    State.WarningFlags.SkillModeConflict = false

    local ready = SkillManager.GetReadySkills(group, target, now)
    if #ready == 0 then
        return nil
    end

    local lowHealthEnabled = SettingsManager.IsEnabled({ "Use random skill if player target low health", "Enable" })
    local lowHealthThreshold = SettingsManager.Get({ "Use random skill if player target low health", "Low Health" }, 30)
    local targetLow = target.HealthPercent <= lowHealthThreshold

    if mode == "Random" or (lowHealthEnabled and targetLow) then
        return ready[math.random(1, #ready)]
    end

    local order = SettingsManager.Get({ "Method Use Skill", "Skill Order" }, {})
    if type(order) ~= "table" then
        return nil
    end

    for offset = 0, #order - 1 do
        local index = ((State.Combat.NumberIndex + offset) % #order) + 1
        local key = order[index]
        for _, readyKey in ipairs(ready) do
            if readyKey == key then
                State.Combat.NumberIndex = index % #order
                return key
            end
        end
    end

    return nil
end

function SkillManager.Execute(group, key, now)
    if not key or not WeaponManager.IsSkillEnabled(group, key) then
        return false
    end

    local success = Runtime.UseSkill(group, key)
    if success then
        local cooldown = SkillManager.GetCooldown(group, key)
        local cooldownKey = tostring(group) .. ":" .. tostring(key)
        State.Combat.Cooldowns[cooldownKey] = now + math.max(0, cooldown)
        State.Combat.LastAction = now
        State.Combat.BusyUntil = now + SettingsManager.Get({ "Method Use Skill", "SkillDelay" }, 0.15)
        State.Combat.MonitorUntil = now + 0.3
    end
    return success
end

State.Modules.SkillManager = SkillManager

--==================================================
-- AIM MANAGER
--==================================================

local AimManager = {}

function AimManager.Update(target, now)
    if not SettingsManager.IsEnabled({ "Aimbot", "Enable" }) then
        return
    end
    if not target or not target.Alive or not target.Accessible then
        return
    end

    local character = target.Character
    if not character then
        return
    end

    local partName = SettingsManager.Get({ "Aimbot", "TargetPart" }, "HumanoidRootPart")
    local aimPart = character:FindFirstChild(partName) or target.Root
    if not aimPart then
        return
    end

    local camera = Workspace.CurrentCamera
    if not camera then
        return
    end

    local basePosition = aimPart.Position
    local predictedPosition = basePosition

    if target.Root and now - (target.Timestamp or now) <= 0.25 then
        local velocity = target.Root.AssemblyLinearVelocity
        local speed = velocity.Magnitude

        if speed > 0.1 then
            local prediction = SettingsManager.Get({ "Aim Prediction" }, 0.5)
            local airMultiplier = target.Airborne
                and SettingsManager.Get({ "Aimbot", "AirMultiplier" }, 1.15)
                or 1

            local offset = velocity * prediction * airMultiplier
            local cap = SettingsManager.Get({ "Aimbot", "PredictionCap" }, 80)
            if cap > 0 and offset.Magnitude > cap then
                offset = offset.Unit * cap
            end

            predictedPosition = basePosition + offset
        end
    end

    local cameraPosition = camera.CFrame.Position
    local currentLook = camera.CFrame.LookVector
    local desiredLook = (predictedPosition - cameraPosition)
    if desiredLook.Magnitude < 0.001 then
        return
    end
    desiredLook = desiredLook.Unit

    local smoothing = Util.Clamp(
        SettingsManager.Get({ "Aimbot", "Smoothing" }, 1),
        0,
        1
    )
    local blendedLook = currentLook:Lerp(desiredLook, smoothing).Unit

    pcall(function()
        camera.CFrame = CFrame.lookAt(
            cameraPosition,
            cameraPosition + blendedLook * 10
        )
    end)
end

State.Modules.AimManager = AimManager

--==================================================
-- COMBAT MANAGER
--==================================================

local CombatManager = {}
local CLICK_GROUPS = {
    { Group = "Gun", Setting = "Click Gun" },
    { Group = "Melee", Setting = "Click Melee" },
    { Group = "Sword", Setting = "Click Sword" },
    { Group = "Blox Fruit", Setting = "Click Fruit" },
}

function CombatManager.UpdateClick(target, now)
    if not SettingsManager.IsEnabled({ "Method Click", "Enable" }) then
        return false
    end
    if not target or not target.Alive or not target.Accessible then
        return false
    end

    local currentGroup = WeaponManager.CurrentGroup()
    local lowHealth = SettingsManager.Get({ "Method Click", "LowHealth" }, 35)
    if lowHealth > 0 and target.HealthPercent > lowHealth then
        return false
    end

    local delay = SettingsManager.Get({ "Method Click", "Delay Click" }, 0.18)

    for _, entry in ipairs(CLICK_GROUPS) do
        if entry.Group == currentGroup
            and WeaponManager.IsGroupEnabled(entry.Group)
            and SettingsManager.Get({ "Method Click", entry.Setting }, false) == true then

            local lastClick = State.Combat.LastClick[entry.Group] or -math.huge
            if now - lastClick >= delay then
                local success = Runtime.Click()
                if success then
                    State.Combat.LastClick[entry.Group] = now
                    State.Combat.LastAction = now
                    State.Combat.BusyUntil = now + delay
                    State.Combat.MonitorUntil = now + 0.2
                    return true
                end
            end
        end
    end

    return false
end

function CombatManager.UpdateDash(now)
    if not SettingsManager.IsEnabled({ "Spam Dash" }) then
        return false
    end

    local settings = State.Settings["Spam Dash"]
    local delay = type(settings) == "table" and settings.Delay or 0.35
    local key = type(settings) == "table" and settings.Key or "Space"

    if now - State.Combat.LastDash < delay then
        return false
    end

    local success = Runtime.Dash(key)
    if success then
        State.Combat.LastDash = now
        State.Combat.LastAction = now
        State.Combat.BusyUntil = now + 0.12
    end
    return success
end

function CombatManager.UpdateDodge(now)
    if not SettingsManager.IsEnabled({ "Dodge Skill Player" }) then
        return false
    end

    local radius = SettingsManager.Get({ "Dodge Skill Player", "Radius" }, 35)
    local cooldown = SettingsManager.Get({ "Dodge Skill Player", "Cooldown" }, 1.0)
    local key = SettingsManager.Get({ "Dodge Skill Player", "Key" }, "Space")
    local root = MovementManager.GetRoot()

    if not root or now - State.Combat.LastDodge < cooldown then
        return false
    end

    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer and DataProvider.IsCastingSkill(player) then
            local character = player.Character
            local targetRoot = character and (
                character:FindFirstChild("HumanoidRootPart")
                or character.PrimaryPart
            )

            if targetRoot and (targetRoot.Position - root.Position).Magnitude <= radius then
                local success = Runtime.Dodge(key)
                if success then
                    State.Combat.LastDodge = now
                    State.Combat.LastAction = now
                    State.Combat.BusyUntil = now + 0.15
                    return true
                end
            end
        end
    end

    return false
end

function CombatManager.Update(target, now, safeZoneActive)
    if safeZoneActive or not target then
        return
    end

    CombatManager.UpdateDodge(now)

    local group = WeaponManager.CurrentGroup()
    local skill = SkillManager.Pick(group, target, now)
    if skill and SkillManager.Execute(group, skill, now) then
        return
    end

    CombatManager.UpdateClick(target, now)
    CombatManager.UpdateDash(now)
end

State.Modules.CombatManager = CombatManager

--==================================================
-- RACE MANAGER
--==================================================

local RaceManager = {}

function RaceManager.Update(now)
    local effective = SettingsManager.IsEnabled({ "Race V4", "Enable" }) and State.Running
    State.Race.Effective = effective

    -- Settings is authoritative. This public variable mirrors the unified state.
    _G.AutoRaceV4 = effective

    if not effective then
        State.Race.AwaitingConfirmationUntil = 0
        State.Race.Transformed = false
        return
    end

    State.Race.Transformed = DataProvider.RaceTransformed(LocalPlayer)
    if State.Race.Transformed then
        State.Race.AwaitingConfirmationUntil = 0
        return
    end

    local energy = DataProvider.RaceEnergy(LocalPlayer)
    local requiredEnergy = SettingsManager.Get({ "Race V4", "RequiredEnergy" }, 100)
    local cooldown = SettingsManager.Get({ "Race V4", "Cooldown" }, 5)

    if energy < requiredEnergy then
        return
    end
    if now - State.Race.LastAttempt < cooldown then
        return
    end

    local key = SettingsManager.Get({ "Race V4", "Key" }, "R")
    local success = Runtime.UseSkill("Race V4", key)
    if success then
        State.Race.LastAttempt = now
        State.Race.AwaitingConfirmationUntil = now + 0.75
    end
end

State.Modules.RaceManager = RaceManager

--==================================================
-- SERVER MANAGER
--==================================================

local ServerManager = {}

function ServerManager.RequestHop()
    State.HopRequested = true
end

function ServerManager.CanAutoHop(now)
    if not SettingsManager.IsEnabled({ "Server", "Enable" }) then
        return false
    end
    if State.Target or State.SafeZone.Active then
        return false
    end
    if now < State.Combat.BusyUntil then
        return false
    end
    if not State.Scan.NoTargetSince then
        return false
    end

    local hopDelay = SettingsManager.Get({ "Server", "HopDelay" }, 4)
    local requiredAttempts = SettingsManager.Get({ "Server", "ScanAttempts" }, 2)
    local hopCooldown = SettingsManager.Get({ "Server", "HopCooldown" }, 30)

    return State.Scan.EmptyAttempts >= requiredAttempts
        and now - State.Scan.NoTargetSince >= hopDelay
        and now - State.LastHop >= hopCooldown
end

function ServerManager.Execute(now, forced)
    if not forced and not ServerManager.CanAutoHop(now) then
        return false
    end
    if not forced and State.Target then
        return false
    end

    State.FarmState = "SERVER CHECK"
    State.LastHop = now

    local success = false
    local result

    if type(Runtime.HopServer) == "function" then
        success, result = pcall(Runtime.HopServer)
    elseif SettingsManager.Get({ "Server", "AllowTeleportService" }, false) == true then
        success, result = pcall(function()
            TeleportService:TeleportToPlaceInstance(
                game.PlaceId,
                game.JobId,
                LocalPlayer
            )
        end)
    else
        warn("[Ymir] No server-hop adapter is configured. Set _G.YmirRuntime.HopServer or enable Server.AllowTeleportService.")
        return false
    end

    if success then
        TargetManager.Clear("server hop", false)
        State.Scan.NoTargetSince = nil
        State.Scan.EmptyAttempts = 0
        State.Candidates = {}
        State.RecoveringUntil = now + 1
        State.FarmState = "INITIALIZING"
        State.HopRequested = false
    else
        warn("[Ymir] Server hop failed: " .. tostring(result))
    end

    return success
end

function ServerManager.Update(now)
    if State.HopRequested then
        State.HopRequested = false
        TargetManager.Clear("manual server hop", false)
        MovementManager.Cancel("manual server hop")
        return ServerManager.Execute(now, true)
    end

    return ServerManager.Execute(now, false)
end

State.Modules.ServerManager = ServerManager

--==================================================
-- FARM CONTROLLER / STATE MACHINE
--==================================================

local FarmController = {}

function FarmController.ResetSession()
    State.Session.Earned = 0
    State.Session.Kills = 0
    State.Session.StartTime = os.clock()
    State.Session.LastLocalBounty = DataProvider.Bounty(LocalPlayer)
end

function FarmController.Start()
    if State.Settings and State.Settings.Enable == false then
        return false
    end

    State.Running = true
    State.FarmState = "INITIALIZING"
    State.RecoveringUntil = os.clock() + 0.25
    return true
end

function FarmController.Stop()
    State.Running = false
    State.FarmState = "COMPLETED"
    TargetManager.Clear("stopped", false)
    MovementManager.Cancel("stopped")
    SafeZoneManager.Reset()
    State.Combat.BusyUntil = 0
    _G.AutoRaceV4 = false
end

function FarmController.ToggleRunning()
    if State.Running then
        FarmController.Stop()
    else
        FarmController.Start()
    end
end

function FarmController.UpdateSessionBounty()
    local currentBounty = DataProvider.Bounty(LocalPlayer)
    State.Session.TotalBounty = currentBounty

    if State.Session.LastLocalBounty == nil then
        State.Session.LastLocalBounty = currentBounty
    elseif currentBounty > State.Session.LastLocalBounty then
        State.Session.Earned += currentBounty - State.Session.LastLocalBounty
        State.Session.LastLocalBounty = currentBounty
    elseif currentBounty < State.Session.LastLocalBounty then
        State.Session.LastLocalBounty = currentBounty
    end
end

function FarmController.CheckCharacter(now)
    if LocalPlayer.Character ~= State.LastCharacter then
        State.LastCharacter = LocalPlayer.Character
        State.RecoveringUntil = now + 0.75
        State.FarmState = "INITIALIZING"
        State.SafeZone.Active = false
        State.SafeZone.Phase = "Idle"
        State.Combat.Cooldowns = {}
        TargetManager.Clear("character changed", false)
        MovementManager.SetRecovering()
    end
end

function FarmController.HandleSkip(now)
    if not State.SkipRequested then
        return
    end

    State.SkipRequested = false
    TargetManager.Complete("skipped")
    State.FarmState = "NEXT TARGET"
    State.Scan.NoTargetSince = nil
    State.Scan.EmptyAttempts = 0
end

function FarmController.UpdateTarget(now, localLevel)
    if State.Target then
        local updated = PlayerDetector.Describe(State.Target.Player)
        local valid = TargetManager.Validate(updated, localLevel, now)

        if not valid then
            local wasEngaged = State.FarmState == "ENGAGING"
                or State.FarmState == "MONITORING"
                or State.Movement.Mode == "Engaging"
                or now - State.Combat.LastAction <= 5

            if not updated.Alive and wasEngaged then
                State.Session.Kills += 1
            end

            TargetManager.Clear(updated.Alive and "no longer valid" or "target died", true)
            State.FarmState = "NEXT TARGET"
            State.Scan.NoTargetSince = nil
            State.Scan.EmptyAttempts = 0
        else
            TargetManager.Update(updated)

            local targetTime = SettingsManager.Get({ "Target Time" }, 20)
            if targetTime > 0
                and now - (State.Target.AssignedAt or now) >= targetTime
                and now >= State.Combat.BusyUntil then
                TargetManager.Complete("target time")
                State.FarmState = "NEXT TARGET"
                State.Scan.NoTargetSince = nil
                State.Scan.EmptyAttempts = 0
            end
        end
    end
end

function FarmController.SelectTarget(now, localLevel)
    if State.Target or now < State.SelectAfter then
        return
    end

    State.FarmState = #State.Candidates > 0 and "FILTERING" or "SCANNING"

    local selected = TargetManager.Select(State.Candidates, localLevel, now)
    if selected then
        State.FarmState = "TRACKING"
        State.Scan.NoTargetSince = nil
        State.Scan.EmptyAttempts = 0
    else
        local selectionDelay = SettingsManager.Get({ "Target", "SelectionDelay" }, 0.25)
        State.SelectAfter = now + selectionDelay

        if State.Scan.NoTargetSince == nil then
            State.Scan.NoTargetSince = now
        end
        State.Scan.EmptyAttempts += 1
        State.FarmState = "SERVER CHECK"
    end
end

function FarmController.Tick(now)
    SettingsManager.Refresh()

    if State.Settings.Enable == false then
        State.Running = false
    end

    if not State.Running then
        if State.Target or State.Movement.Mode ~= "Stopped" or State.SafeZone.Active then
            FarmController.Stop()
        end
        return
    end

    FarmController.CheckCharacter(now)

    if now < State.RecoveringUntil then
        State.FarmState = "INITIALIZING"
        MovementManager.SetRecovering()
        return
    end

    local localCharacter = LocalPlayer.Character
    local localHumanoid = localCharacter and localCharacter:FindFirstChildOfClass("Humanoid")
    if not localHumanoid or localHumanoid.Health <= 0 then
        State.FarmState = "INITIALIZING"
        State.RecoveringUntil = now + 0.5
        MovementManager.SetRecovering(true)
        return
    end

    Util.Guarded("SessionBounty", function()
        FarmController.UpdateSessionBounty()
    end)

    FarmController.HandleSkip(now)

    local safeZoneActive = false
    Util.Guarded("SafeZoneManager", function()
        safeZoneActive = SafeZoneManager.Update(now)
    end)

    Util.Guarded("RaceManager", function()
        RaceManager.Update(now)
    end)

    local scanInterval = SettingsManager.Get({ "Target", "ScanInterval" }, 0.75)
    if now - State.Scan.LastScan >= scanInterval then
        local scanSuccess = Util.Guarded("PlayerDetector", function()
            State.Candidates = PlayerDetector.Scan()
        end)
        if not scanSuccess then
            State.Candidates = {}
        end
        State.Scan.LastScan = now
        State.FarmState = State.Target and "TRACKING" or "SCANNING"
    end

    local localSnapshotSuccess = Util.Guarded("LocalSnapshot", function()
        State.Local = PlayerDetector.Describe(LocalPlayer)
    end)
    if not localSnapshotSuccess or not State.Local then
        TargetManager.Clear("local snapshot failed", false)
        return
    end
    local localLevel = State.Local.Level

    local targetUpdateSuccess = Util.Guarded("TargetManager", function()
        FarmController.UpdateTarget(now, localLevel)
    end)
    if not targetUpdateSuccess then
        TargetManager.Clear("target update failed", false)
    end

    Util.Guarded("TargetManager.Select", function()
        FarmController.SelectTarget(now, localLevel)
    end)

    if State.Target then
        local target = State.Target

        Util.Guarded("MovementManager", function()
            MovementManager.Update(target, now)
        end)

        if safeZoneActive then
            State.FarmState = "MONITORING"
        else
            Util.Guarded("AimManager", function()
                AimManager.Update(target, now)
            end)

            Util.Guarded("CombatManager", function()
                CombatManager.Update(target, now, false)
            end)

            if now < State.Combat.MonitorUntil then
                State.FarmState = "MONITORING"
            elseif State.Movement.Mode == "Engaging" then
                State.FarmState = "ENGAGING"
            else
                State.FarmState = "TRACKING"
            end
        end
    else
        MovementManager.Cancel("no target")

        if State.Scan.NoTargetSince then
            State.FarmState = "SERVER CHECK"
        else
            State.FarmState = "NEXT TARGET"
        end
    end

    Util.Guarded("ServerManager", function()
        ServerManager.Update(now)
    end)
end

State.Modules.FarmController = FarmController

--==================================================
-- YMIR UI
--==================================================

local YmirUI = {}

function YmirUI.Create()
    if PlayerGui:FindFirstChild("YmirBountyUI") then
        PlayerGui.YmirBountyUI:Destroy()
    end

    local Theme = {
        Background = Color3.fromRGB(18, 21, 34),
        Card = Color3.fromRGB(35, 40, 59),
        CardDark = Color3.fromRGB(27, 32, 49),
        Accent = Color3.fromRGB(177, 147, 255),
        AccentDark = Color3.fromRGB(119, 83, 220),
        White = Color3.fromRGB(248, 248, 255),
        Gray = Color3.fromRGB(165, 168, 193),
        Green = Color3.fromRGB(49, 226, 111),
        Red = Color3.fromRGB(255, 78, 100),
    }

    local function Corner(object, radius)
        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0, radius or 16)
        corner.Parent = object
        return corner
    end

    local function Stroke(object, color, transparency)
        local stroke = Instance.new("UIStroke")
        stroke.Color = color or Theme.Accent
        stroke.Thickness = 1
        stroke.Transparency = transparency or 0.7
        stroke.Parent = object
        return stroke
    end

    local function Label(parent, text, size, position, color, font)
        local label = Instance.new("TextLabel")
        label.BackgroundTransparency = 1
        label.Text = text
        label.Size = size
        label.Position = position
        label.TextColor3 = color or Theme.White
        label.Font = font or Enum.Font.Gotham
        label.TextSize = 14
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.Parent = parent
        return label
    end

    local function Button(parent, text, size, position, background)
        local button = Instance.new("TextButton")
        button.Size = size
        button.Position = position
        button.BackgroundColor3 = background
        button.Text = text
        button.TextColor3 = Theme.White
        button.TextSize = 16
        button.Font = Enum.Font.GothamMedium
        button.AutoButtonColor = false
        button.Parent = parent

        Corner(button, 17)

        button.MouseEnter:Connect(function()
            TweenService:Create(button, TweenInfo.new(0.15), {
                BackgroundColor3 = Theme.AccentDark,
            }):Play()
        end)

        button.MouseLeave:Connect(function()
            TweenService:Create(button, TweenInfo.new(0.15), {
                BackgroundColor3 = background,
            }):Play()
        end)

        return button
    end

    local Screen = Instance.new("ScreenGui")
    Screen.Name = "YmirBountyUI"
    Screen.ResetOnSpawn = false
    Screen.IgnoreGuiInset = true
    Screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    Screen.Parent = PlayerGui

    local inputConnections = {}

    Screen.Destroying:Connect(function()
        State.Alive = false
        State.Running = false
        _G.AutoRaceV4 = false
        for _, connection in ipairs(inputConnections) do
            pcall(function()
                connection:Disconnect()
            end)
        end
    end)

    local Main = Instance.new("Frame")
    Main.Name = "Main"
    Main.Size = UDim2.fromScale(0.76, 0.61)
    Main.Position = UDim2.fromScale(0.5, 0.5)
    Main.AnchorPoint = Vector2.new(0.5, 0.5)
    Main.BackgroundColor3 = Theme.Background
    Main.BorderSizePixel = 0
    Main.Parent = Screen

    Corner(Main, 26)
    Stroke(Main, Color3.fromRGB(80, 75, 125), 0.55)

    local SizeConstraint = Instance.new("UISizeConstraint")
    SizeConstraint.MinSize = Vector2.new(650, 380)
    SizeConstraint.MaxSize = Vector2.new(1100, 560)
    SizeConstraint.Parent = Main

    local Header = Instance.new("Frame")
    Header.Size = UDim2.new(1, -36, 0, 65)
    Header.Position = UDim2.fromOffset(18, 5)
    Header.BackgroundTransparency = 1
    Header.Parent = Main

    local function WindowDot(x, color)
        local dot = Instance.new("Frame")
        dot.Size = UDim2.fromOffset(16, 16)
        dot.Position = UDim2.fromOffset(x, 25)
        dot.BackgroundColor3 = color
        dot.BorderSizePixel = 0
        dot.Parent = Header
        Corner(dot, 20)
    end

    WindowDot(5, Color3.fromRGB(255, 75, 91))
    WindowDot(32, Color3.fromRGB(255, 190, 47))
    WindowDot(59, Color3.fromRGB(40, 220, 103))

    local Logo = Label(
        Header,
        "▲",
        UDim2.fromOffset(45, 45),
        UDim2.fromOffset(108, 10),
        Theme.Accent,
        Enum.Font.GothamBold
    )
    Logo.TextSize = 34
    Logo.TextXAlignment = Enum.TextXAlignment.Center

    local Brand = Label(
        Header,
        "Ymir",
        UDim2.fromOffset(75, 45),
        UDim2.fromOffset(155, 10),
        Theme.White,
        Enum.Font.GothamBold
    )
    Brand.TextSize = 23

    local Divider = Instance.new("Frame")
    Divider.Size = UDim2.fromOffset(2, 28)
    Divider.Position = UDim2.fromOffset(240, 19)
    Divider.BackgroundColor3 = Theme.Gray
    Divider.BackgroundTransparency = 0.6
    Divider.Parent = Header

    local Subtitle = Label(
        Header,
        "Bounty Hunt",
        UDim2.fromOffset(160, 45),
        UDim2.fromOffset(260, 10),
        Theme.Gray
    )
    Subtitle.TextSize = 19

    local Status = Instance.new("TextButton")
    Status.Name = "RunStatus"
    Status.Size = UDim2.fromOffset(145, 38)
    Status.Position = UDim2.new(1, -165, 0, 14)
    Status.BackgroundColor3 = Theme.Card
    Status.Text = ""
    Status.TextTransparency = 1
    Status.AutoButtonColor = false
    Status.Parent = Header
    Corner(Status, 20)

    local StatusDot = Instance.new("Frame")
    StatusDot.Size = UDim2.fromOffset(12, 12)
    StatusDot.Position = UDim2.fromOffset(15, 13)
    StatusDot.BackgroundColor3 = Theme.Green
    StatusDot.BorderSizePixel = 0
    StatusDot.Parent = Status
    Corner(StatusDot, 20)

    local StatusText = Label(
        Status,
        "Running",
        UDim2.new(1, -58, 1, 0),
        UDim2.fromOffset(34, 0),
        Theme.White
    )
    StatusText.TextSize = 15

    local RaceBadge = Label(
        Status,
        "",
        UDim2.fromOffset(24, 18),
        UDim2.new(1, -29, 0.5, -9),
        Theme.Accent,
        Enum.Font.GothamBold
    )
    RaceBadge.TextSize = 11
    RaceBadge.TextXAlignment = Enum.TextXAlignment.Center

    Status.MouseButton1Click:Connect(function()
        FarmController.ToggleRunning()
    end)

    local Session = Instance.new("Frame")
    Session.Name = "Session"
    Session.Size = UDim2.new(0.485, -5, 0.66, 0)
    Session.Position = UDim2.new(0, 18, 0, 75)
    Session.BackgroundColor3 = Theme.Card
    Session.Parent = Main
    Corner(Session, 24)

    local SessionTitle = Label(
        Session,
        "SESSION",
        UDim2.new(1, -40, 0, 30),
        UDim2.fromOffset(22, 17),
        Theme.Gray,
        Enum.Font.GothamBold
    )
    SessionTitle.TextSize = 16

    local EarnedValue = Label(
        Session,
        "+0",
        UDim2.new(1, -40, 0, 65),
        UDim2.fromOffset(22, 48),
        Theme.White,
        Enum.Font.GothamBold
    )
    EarnedValue.TextSize = 39

    local EarnedDescription = Label(
        Session,
        "Bounty earned",
        UDim2.new(1, -40, 0, 30),
        UDim2.fromOffset(22, 108),
        Theme.Gray
    )
    EarnedDescription.TextSize = 16

    local Separator1 = Instance.new("Frame")
    Separator1.Size = UDim2.new(1, -44, 0, 1)
    Separator1.Position = UDim2.fromOffset(22, 151)
    Separator1.BackgroundColor3 = Theme.Gray
    Separator1.BackgroundTransparency = 0.75
    Separator1.Parent = Session

    local function StatRow(parent, y, icon, title, value)
        local iconLabel = Label(
            parent,
            icon,
            UDim2.fromOffset(25, 32),
            UDim2.fromOffset(22, y),
            Theme.Accent
        )
        iconLabel.TextSize = 18

        local name = Label(
            parent,
            title,
            UDim2.new(0.55, 0, 0, 32),
            UDim2.fromOffset(52, y),
            Theme.Gray
        )
        name.TextSize = 16

        local amount = Label(
            parent,
            value,
            UDim2.new(0.35, -15, 0, 32),
            UDim2.new(0.65, 0, 0, y),
            Theme.White,
            Enum.Font.GothamMedium
        )
        amount.TextSize = 16
        amount.TextXAlignment = Enum.TextXAlignment.Right
        return amount
    end

    local TimeValue = StatRow(Session, 166, "◷", "Time elapsed", "00:00:00")
    local KillsValue = StatRow(Session, 205, "☠", "Kills", "0")
    local TotalValue = StatRow(Session, 244, "◇", "Total bounty", "0")

    local Target = Instance.new("Frame")
    Target.Name = "Target"
    Target.Size = UDim2.new(0.485, -5, 0.66, 0)
    Target.Position = UDim2.new(0.515, -13, 0, 75)
    Target.BackgroundColor3 = Theme.Card
    Target.Parent = Main
    Corner(Target, 24)

    local TargetTitle = Label(
        Target,
        "TARGET",
        UDim2.new(1, -40, 0, 30),
        UDim2.fromOffset(22, 17),
        Theme.Gray,
        Enum.Font.GothamBold
    )
    TargetTitle.TextSize = 16

    local AvatarBorder = Instance.new("Frame")
    AvatarBorder.Size = UDim2.fromOffset(94, 94)
    AvatarBorder.Position = UDim2.fromOffset(22, 49)
    AvatarBorder.BackgroundColor3 = Theme.AccentDark
    AvatarBorder.Parent = Target
    Corner(AvatarBorder, 100)

    local Avatar = Instance.new("ImageLabel")
    Avatar.Size = UDim2.new(1, -8, 1, -8)
    Avatar.Position = UDim2.fromOffset(4, 4)
    Avatar.BackgroundColor3 = Theme.CardDark
    Avatar.Parent = AvatarBorder
    Avatar.ScaleType = Enum.ScaleType.Crop
    Corner(Avatar, 100)

    local TargetName = Label(
        Target,
        "No Target",
        UDim2.new(1, -145, 0, 38),
        UDim2.fromOffset(135, 57),
        Theme.White,
        Enum.Font.GothamBold
    )
    TargetName.TextSize = 23

    local TargetLevel = Label(
        Target,
        "Waiting for a valid player",
        UDim2.new(1, -145, 0, 30),
        UDim2.fromOffset(135, 93),
        Theme.Gray
    )
    TargetLevel.TextSize = 16

    local DistanceTitle = Label(
        Target,
        "Distance",
        UDim2.new(0.5, 0, 0, 30),
        UDim2.fromOffset(22, 153),
        Theme.Gray
    )
    DistanceTitle.TextSize = 16

    local DistanceValue = Label(
        Target,
        "—",
        UDim2.new(0.5, -22, 0, 30),
        UDim2.new(0.5, 0, 0, 153),
        Theme.White,
        Enum.Font.GothamMedium
    )
    DistanceValue.TextSize = 16
    DistanceValue.TextXAlignment = Enum.TextXAlignment.Right

    local ProgressBG = Instance.new("Frame")
    ProgressBG.Size = UDim2.new(1, -44, 0, 6)
    ProgressBG.Position = UDim2.fromOffset(22, 188)
    ProgressBG.BackgroundColor3 = Color3.fromRGB(72, 76, 102)
    ProgressBG.Parent = Target
    Corner(ProgressBG, 10)

    local Progress = Instance.new("Frame")
    Progress.Size = UDim2.fromScale(0, 1)
    Progress.BackgroundColor3 = Theme.Accent
    Progress.Parent = ProgressBG
    Corner(Progress, 10)

    local TargetBounty = StatRow(Target, 211, "♥", "Bounty", "—")
    local TargetHealth = StatRow(Target, 250, "♥", "Health", "—")

    local FooterY = 0.84

    local ResetButton = Button(
        Main,
        "↶   Reset",
        UDim2.new(0.19, 0, 0, 48),
        UDim2.new(0, 18, FooterY, 0),
        Color3.fromRGB(39, 46, 65)
    )

    local HopButton = Button(
        Main,
        "⚒   Hop Server",
        UDim2.new(0.24, 0, 0, 48),
        UDim2.new(0.51, 0, FooterY, 0),
        Color3.fromRGB(39, 43, 64)
    )

    local SkipButton = Button(
        Main,
        "▶   Skip Target",
        UDim2.new(0.22, 0, 0, 48),
        UDim2.new(0.77, -5, FooterY, 0),
        Color3.fromRGB(248, 247, 255)
    )
    SkipButton.TextColor3 = Color3.fromRGB(35, 34, 53)

    ResetButton.MouseButton1Click:Connect(function()
        FarmController.ResetSession()
    end)

    HopButton.MouseButton1Click:Connect(function()
        ServerManager.RequestHop()
    end)

    SkipButton.MouseButton1Click:Connect(function()
        TargetManager.Skip()
    end)

    local Ymir = {}
    local lastAvatarUserId = nil
    local avatarRequestToken = 0

    function Ymir.UpdateAvatar(userId)
        if userId == lastAvatarUserId then
            return
        end

        lastAvatarUserId = userId
        avatarRequestToken += 1
        local requestToken = avatarRequestToken

        if not userId then
            Avatar.Image = ""
            return
        end

        task.spawn(function()
            local success, image = pcall(function()
                return Players:GetUserThumbnailAsync(
                    userId,
                    Enum.ThumbnailType.HeadShot,
                    Enum.ThumbnailSize.Size150x150
                )
            end)

            if success and requestToken == avatarRequestToken and lastAvatarUserId == userId then
                Avatar.Image = image
            end
        end)
    end

    function Ymir.SetRaceState(active, transformed)
        if active then
            RaceBadge.Text = transformed and "V4✓" or "V4"
            RaceBadge.TextColor3 = transformed and Theme.Green or Theme.Accent
        else
            RaceBadge.Text = ""
        end
    end

    function Ymir.SetStatus(status)
        local running = status == "Running"
        StatusText.Text = running and "Running" or "Stopped"
        StatusDot.BackgroundColor3 = running and Theme.Green or Theme.Red
    end

    function Ymir.UpdateSession(earned, kills, total)
        EarnedValue.Text = "+" .. Util.FormatNumber(earned or 0)
        KillsValue.Text = Util.FormatNumber(kills or 0)
        TotalValue.Text = Util.FormatNumber(total or 0)
    end

    function Ymir.SetTarget(candidate)
        if not candidate then
            TargetName.Text = "No Target"
            TargetLevel.Text = "Waiting for a valid player"
            TargetBounty.Text = "—"
            TargetHealth.Text = "—"
            DistanceValue.Text = "—"
            Progress.Size = UDim2.fromScale(0, 1)
            Ymir.UpdateAvatar(nil)
            return
        end

        TargetName.Text = candidate.DisplayName or candidate.Username or "Unknown"
        local seaText = (candidate.Sea or 0) > 0 and ("Sea " .. candidate.Sea) or "Sea ?"
        TargetLevel.Text = "Lv. " .. tostring(candidate.Level or 0) .. " • " .. seaText
        TargetBounty.Text = Util.FormatNumber(candidate.Bounty or 0)
        TargetHealth.Text = string.format("%.0f%%", candidate.HealthPercent or 0)
        DistanceValue.Text = candidate.Distance and candidate.Distance < math.huge
            and (string.format("%.0f", candidate.Distance) .. " studs")
            or "—"

        local distanceRatio = candidate.Distance and candidate.Distance < math.huge
            and Util.Clamp(candidate.Distance / 800, 0, 1)
            or 0
        Progress.Size = UDim2.fromScale(distanceRatio, 1)
        Ymir.UpdateAvatar(candidate.UserId)
    end

    function Ymir.UpdateTarget(candidate)
        Ymir.SetTarget(candidate)
    end

    function Ymir.Refresh()
        Ymir.SetStatus(State.Running and "Running" or "Stopped")
        Ymir.UpdateSession(
            State.Session.Earned,
            State.Session.Kills,
            State.Session.TotalBounty
        )

        local elapsed = os.clock() - State.Session.StartTime
        TimeValue.Text = Util.FormatTime(elapsed)

        Ymir.SetTarget(State.Target)
        Ymir.SetRaceState(State.Race.Effective, State.Race.Transformed)
    end

    _G.YmirBountyUI = Ymir

    task.spawn(function()
        while Screen.Parent do
            Ymir.Refresh()
            task.wait(0.2)
        end
    end)

    local dragging = false
    local dragStart
    local startPosition

    Header.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPosition = Main.Position
        end
    end)

    table.insert(inputConnections, UserInputService.InputChanged:Connect(function(input)
        if dragging and (
            input.UserInputType == Enum.UserInputType.MouseMovement
            or input.UserInputType == Enum.UserInputType.Touch
        ) then
            local delta = input.Position - dragStart
            Main.Position = UDim2.new(
                startPosition.X.Scale,
                startPosition.X.Offset + delta.X,
                startPosition.Y.Scale,
                startPosition.Y.Offset + delta.Y
            )
        end
    end))

    table.insert(inputConnections, UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end))

    print("[Ymir] Bounty Hunt V2 UI loaded")
end

State.Modules.YmirUI = YmirUI

--==================================================
-- BOOTSTRAP
--==================================================

SettingsManager.Init()
FarmController.ResetSession()
State.LastCharacter = LocalPlayer.Character
State.Scan.LastScan = 0
State.RecoveringUntil = os.clock() + 0.25

YmirUI.Create()

_G.YmirBounty = {
    Start = FarmController.Start,
    Stop = FarmController.Stop,
    Toggle = FarmController.ToggleRunning,
    ResetSession = FarmController.ResetSession,
    SkipTarget = TargetManager.Skip,
    HopServer = ServerManager.RequestHop,
    GetState = function()
        return State
    end,
    Modules = State.Modules,
}

task.spawn(function()
    while State.Alive do
        local now = os.clock()
        local success, err = pcall(function()
            FarmController.Tick(now)
        end)

        if not success then
            State.ErrorCount += 1
            warn("[Ymir][Controller] " .. tostring(err))
        end

        task.wait(0.1)
    end
end)

print("[Ymir] Auto Bounty Hunt V2 initialized")
