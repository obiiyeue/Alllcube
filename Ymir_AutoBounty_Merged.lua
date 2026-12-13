--==================================================
-- YMIR | AUTO BOUNTY HUNT V2  (UI + LOGIC MERGED)
--==================================================

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local VirtualUser = game:GetService("VirtualUser")
local VirtualInputManager = game:GetService("VirtualInputManager")
local TeleportService = game:GetService("TeleportService")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

-- Stop any previous instance before starting a new one
if _G.YmirStop then
    pcall(_G.YmirStop)
end
if PlayerGui:FindFirstChild("YmirBountyUI") then
    PlayerGui.YmirBountyUI:Destroy()
end

local Running = true
local Connections = {}

local function track(connection)
    table.insert(Connections, connection)
    return connection
end

--==================================================
-- SETTINGS
--==================================================

local Settings = {
    ["Auto Bounty"] = true,
    ["Team"] = "Pirate",
    ["Target Time"] = 20,
    ["Aim Prediction"] = 0.5,

    ["Level"] = {
        ["Enable"] = true,
        ["Min"] = 1,
        ["Max"] = 9999,
        ["Range"] = 800,
    },

    ["Bounty"] = {
        ["Enable"] = true,
        ["Min"] = 0,
    },

    ["Method Click"] = {
        ["Click Gun"] = true,
        ["Click Melee"] = true,
        ["Click Sword"] = true,
        ["Click Fruit"] = true,
        ["LowHealth"] = 30,
        ["Delay Click"] = 0.15,
    },

    ["Method Use Skill"] = {
        ["Use Random"] = true,
        ["Use Number"] = false,
    },

    ["Use random skill if player target low health"] = {
        ["Enabled"] = true,
        ["Low Health"] = 30,
    },

    ["Weapons"] = {
        ["Melee"] = { ["Enable"] = true, ["Z"] = true, ["X"] = true, ["C"] = true },
        ["Blox Fruit"] = { ["Enable"] = true, ["Z"] = true, ["X"] = true, ["C"] = true, ["V"] = true, ["F"] = true },
        ["Gun"] = { ["Enable"] = true, ["Z"] = true, ["X"] = true },
        ["Sword"] = { ["Enable"] = true, ["Z"] = true, ["X"] = true },
    },

    ["Race V4"] = { ["Enable"] = true },
    ["SafeZone"] = {
        ["Enable"] = true,
        ["LowHealth"] = 30,
        ["MaxHealth"] = 80,
        ["Teleport Y"] = 100,
    },

    ["Dodge Skill Player"] = false,
    ["Spam Dash"] = false,

    ["ServerHop"] = {
        ["Enable"] = true,
        ["NoTargets"] = true,
    },
}

_G.AutoRaceV4 = _G.AutoRaceV4 or false

--==================================================
-- SHARED STATE
--==================================================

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

-- Single source of truth for session statistics (UI + logic share it)
local Stats = {
    Earned = 0,
    Kills = 0,
    TotalBounty = 0,
    StartTime = os.clock(),
}

local TargetData = {
    Name = "No Target",
    Level = 0,
    Sea = 0,
    Bounty = 0,
    Health = 0,
    Distance = 0,
    UserId = nil,
}

local function formatNumber(n)
    n = math.floor(tonumber(n) or 0)
    local digits = tostring(math.abs(n))
    local reversed = digits:reverse():gsub("(%d%d%d)", "%1,")
    local formatted = reversed:reverse()
    formatted = formatted:gsub("^,", "")
    if n < 0 then
        formatted = "-" .. formatted
    end
    return formatted
end

--==================================================
-- UI HELPERS
--==================================================

local function Corner(object, radius)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, radius or 16)
    c.Parent = object
    return c
end

local function Stroke(object, color, transparency)
    local s = Instance.new("UIStroke")
    s.Color = color or Theme.Accent
    s.Thickness = 1
    s.Transparency = transparency or 0.7
    s.Parent = object
    return s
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

--==================================================
-- MAIN SCREEN
--==================================================

local Screen = Instance.new("ScreenGui")
Screen.Name = "YmirBountyUI"
Screen.ResetOnSpawn = false
Screen.IgnoreGuiInset = true
Screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
Screen.Parent = PlayerGui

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

--==================================================
-- HEADER
--==================================================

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

local Logo = Label(Header, "▲", UDim2.fromOffset(45, 45), UDim2.fromOffset(108, 10), Theme.Accent, Enum.Font.GothamBold)
Logo.TextSize = 34
Logo.TextXAlignment = Enum.TextXAlignment.Center

local Brand = Label(Header, "Ymir", UDim2.fromOffset(75, 45), UDim2.fromOffset(155, 10), Theme.White, Enum.Font.GothamBold)
Brand.TextSize = 23

local Divider = Instance.new("Frame")
Divider.Size = UDim2.fromOffset(2, 28)
Divider.Position = UDim2.fromOffset(240, 19)
Divider.BackgroundColor3 = Theme.Gray
Divider.BackgroundTransparency = 0.6
Divider.Parent = Header

local Subtitle = Label(Header, "Bounty Hunt", UDim2.fromOffset(160, 45), UDim2.fromOffset(260, 10), Theme.Gray)
Subtitle.TextSize = 19

local Status = Instance.new("Frame")
Status.Size = UDim2.fromOffset(125, 38)
Status.Position = UDim2.new(1, -145, 0, 14)
Status.BackgroundColor3 = Theme.Card
Status.Parent = Header
Corner(Status, 20)

local StatusDot = Instance.new("Frame")
StatusDot.Size = UDim2.fromOffset(12, 12)
StatusDot.Position = UDim2.fromOffset(15, 13)
StatusDot.BackgroundColor3 = Theme.Green
StatusDot.Parent = Status
Corner(StatusDot, 20)

local StatusText = Label(Status, "Running", UDim2.new(1, -38, 1, 0), UDim2.fromOffset(34, 0), Theme.White)
StatusText.TextSize = 15

--==================================================
-- SESSION CARD
--==================================================

local Session = Instance.new("Frame")
Session.Name = "Session"
Session.Size = UDim2.new(0.485, -5, 0.66, 0)
Session.Position = UDim2.new(0, 18, 0, 75)
Session.BackgroundColor3 = Theme.Card
Session.Parent = Main
Corner(Session, 24)

local SessionTitle = Label(Session, "SESSION", UDim2.new(1, -40, 0, 30), UDim2.fromOffset(22, 17), Theme.Gray, Enum.Font.GothamBold)
SessionTitle.TextSize = 16

local EarnedValue = Label(Session, "+0", UDim2.new(1, -40, 0, 65), UDim2.fromOffset(22, 48), Theme.White, Enum.Font.GothamBold)
EarnedValue.TextSize = 39

local EarnedDescription = Label(Session, "Bounty earned", UDim2.new(1, -40, 0, 30), UDim2.fromOffset(22, 108), Theme.Gray)
EarnedDescription.TextSize = 16

local Separator1 = Instance.new("Frame")
Separator1.Size = UDim2.new(1, -44, 0, 1)
Separator1.Position = UDim2.fromOffset(22, 151)
Separator1.BackgroundColor3 = Theme.Gray
Separator1.BackgroundTransparency = 0.75
Separator1.Parent = Session

local function StatRow(parent, y, icon, title, value)
    local iconLabel = Label(parent, icon, UDim2.fromOffset(25, 32), UDim2.fromOffset(22, y), Theme.Accent)
    iconLabel.TextSize = 18

    local name = Label(parent, title, UDim2.new(0.55, 0, 0, 32), UDim2.fromOffset(52, y), Theme.Gray)
    name.TextSize = 16

    local amount = Label(parent, value, UDim2.new(0.35, -15, 0, 32), UDim2.new(0.65, 0, 0, y), Theme.White, Enum.Font.GothamMedium)
    amount.TextSize = 16
    amount.TextXAlignment = Enum.TextXAlignment.Right

    return amount
end

local TimeValue = StatRow(Session, 166, "◷", "Time elapsed", "00:00:00")
local KillsValue = StatRow(Session, 205, "☠", "Kills", "0")
local TotalValue = StatRow(Session, 244, "◇", "Total bounty", "0")

--==================================================
-- TARGET CARD
--==================================================

local Target = Instance.new("Frame")
Target.Name = "Target"
Target.Size = UDim2.new(0.485, -5, 0.66, 0)
Target.Position = UDim2.new(0.515, -13, 0, 75)
Target.BackgroundColor3 = Theme.Card
Target.Parent = Main
Corner(Target, 24)

local TargetTitle = Label(Target, "TARGET", UDim2.new(1, -40, 0, 30), UDim2.fromOffset(22, 17), Theme.Gray, Enum.Font.GothamBold)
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
Avatar.ScaleType = Enum.ScaleType.Crop
Avatar.Parent = AvatarBorder
Corner(Avatar, 100)

local TargetName = Label(Target, "No Target", UDim2.new(1, -145, 0, 38), UDim2.fromOffset(135, 57), Theme.White, Enum.Font.GothamBold)
TargetName.TextSize = 23

local TargetLevel = Label(Target, "—", UDim2.new(1, -145, 0, 30), UDim2.fromOffset(135, 93), Theme.Gray)
TargetLevel.TextSize = 16

local DistanceTitle = Label(Target, "Distance", UDim2.new(0.5, 0, 0, 30), UDim2.fromOffset(22, 153), Theme.Gray)
DistanceTitle.TextSize = 16

local DistanceValue = Label(Target, "0 studs", UDim2.new(0.5, -22, 0, 30), UDim2.new(0.5, 0, 0, 153), Theme.White, Enum.Font.GothamMedium)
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

local TargetBounty = StatRow(Target, 211, "♥", "Bounty", "0")
local TargetHealth = StatRow(Target, 250, "♥", "Health", "0%")

--==================================================
-- FOOTER BUTTONS
--==================================================

local FooterY = 0.84

local ResetButton = Button(Main, "↶   Reset", UDim2.new(0.19, 0, 0, 48), UDim2.new(0, 18, FooterY, 0), Color3.fromRGB(39, 46, 65))
local HopButton = Button(Main, "⚒   Hop Server", UDim2.new(0.24, 0, 0, 48), UDim2.new(0.51, 0, FooterY, 0), Color3.fromRGB(39, 43, 64))
local SkipButton = Button(Main, "▶   Skip Target", UDim2.new(0.22, 0, 0, 48), UDim2.new(0.77, -5, FooterY, 0), Color3.fromRGB(248, 247, 255))
SkipButton.TextColor3 = Color3.fromRGB(35, 34, 53)

--==================================================
-- PUBLIC UI API
--==================================================

local Ymir = {}

local function UpdateAvatar(userId)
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

        -- Apply only if this is still the displayed target
        if success and TargetData.UserId == userId then
            Avatar.Image = image
        end
    end)
end

function Ymir.UpdateSession(earned, kills, total)
    Stats.Earned = earned or Stats.Earned
    Stats.Kills = kills or Stats.Kills
    Stats.TotalBounty = total or Stats.TotalBounty

    EarnedValue.Text = "+" .. formatNumber(Stats.Earned)
    KillsValue.Text = tostring(Stats.Kills)
    TotalValue.Text = formatNumber(Stats.TotalBounty)
end

function Ymir.SetTarget(player)
    if not player then
        Ymir.ClearTarget()
        return
    end

    -- Only reload name/avatar when the target actually changes
    if TargetData.UserId ~= player.UserId then
        TargetData.Name = player.Name
        TargetData.UserId = player.UserId
        TargetName.Text = player.Name
        Avatar.Image = ""
        UpdateAvatar(player.UserId)
    end
end

function Ymir.UpdateTarget(level, sea, bounty, health, distance)
    TargetData.Level = level or TargetData.Level
    TargetData.Sea = sea or TargetData.Sea
    TargetData.Bounty = bounty or TargetData.Bounty
    TargetData.Health = health or TargetData.Health
    TargetData.Distance = distance or TargetData.Distance

    TargetLevel.Text = "Lv. " .. formatNumber(TargetData.Level) .. " • Sea " .. tostring(TargetData.Sea)
    TargetBounty.Text = formatNumber(TargetData.Bounty)
    TargetHealth.Text = math.floor(TargetData.Health) .. "%"
    DistanceValue.Text = formatNumber(TargetData.Distance) .. " studs"

    Progress.Size = UDim2.fromScale(math.clamp(TargetData.Distance / 800, 0, 1), 1)
end

function Ymir.ClearTarget()
    TargetData.Name = "No Target"
    TargetData.UserId = nil
    TargetData.Level, TargetData.Sea, TargetData.Bounty = 0, 0, 0
    TargetData.Health, TargetData.Distance = 0, 0

    TargetName.Text = "No Target"
    TargetLevel.Text = "—"
    TargetBounty.Text = "0"
    TargetHealth.Text = "0%"
    DistanceValue.Text = "0 studs"
    Progress.Size = UDim2.fromScale(0, 1)
    Avatar.Image = ""
end

function Ymir.SetStatus(status)
    StatusText.Text = status
    local running = status == "Running"
    StatusDot.BackgroundColor3 = running and Theme.Green or Theme.Red
end

_G.YmirBountyUI = Ymir

--==================================================
-- DRAGGABLE WINDOW
--==================================================

local dragging = false
local dragStart
local startPosition

track(Header.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        startPosition = Main.Position
    end
end))

track(UserInputService.InputChanged:Connect(function(input)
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

track(UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        dragging = false
    end
end))

--==================================================
-- LIVE TIMER
--==================================================

task.spawn(function()
    while Running and Screen.Parent do
        local elapsed = math.floor(os.clock() - Stats.StartTime)
        TimeValue.Text = string.format(
            "%02d:%02d:%02d",
            math.floor(elapsed / 3600),
            math.floor((elapsed % 3600) / 60),
            elapsed % 60
        )
        task.wait(1)
    end
end)

--==================================================
--  ============  LOGIC SECTION  ============
--==================================================

--==================================================
-- COMMON HELPERS
--==================================================

local function getRoot(plr)
    if not plr or not plr.Character then return nil end
    return plr.Character:FindFirstChild("HumanoidRootPart")
        or plr.Character:FindFirstChild("UpperTorso")
        or plr.Character:FindFirstChild("Torso")
end

local function getHumanoid(plr)
    if not plr or not plr.Character then return nil end
    return plr.Character:FindFirstChildOfClass("Humanoid")
end

local function getLevel(plr)
    local ls = plr:FindFirstChild("leaderstats")
    local lv = ls and ls:FindFirstChild("Level")
    return lv and tonumber(lv.Value) or 0
end

local function getBounty(plr)
    local ls = plr:FindFirstChild("leaderstats")
    local b = ls and (ls:FindFirstChild("Bounty") or ls:FindFirstChild("BountyValue"))
    return b and tonumber(b.Value) or 0
end

local function getSea(plr)
    local v = plr:GetAttribute("Sea") or (plr.Character and plr.Character:GetAttribute("Sea"))
    return tonumber(v) or 0
end

local function getTeamName(plr)
    local team = plr.Team
    if team then return team.Name end
    return "Neutral"
end

local function teamMatches(plr)
    local wanted = tostring(Settings["Team"]):lower()
    local name = getTeamName(plr):lower()
    if wanted == "pirate" then
        return string.find(name, "pirate") ~= nil
    elseif wanted == "marine" then
        return string.find(name, "marine") ~= nil
    end
    return true
end

local function isAlive(plr)
    if not plr or not plr.Parent then return false end
    local hum = getHumanoid(plr)
    local root = getRoot(plr)
    return hum ~= nil and hum.Health > 0 and root ~= nil
end

local function getDistance(plr)
    local myRoot = getRoot(LocalPlayer)
    local targetRoot = getRoot(plr)
    if not myRoot or not targetRoot then return math.huge end
    return (myRoot.Position - targetRoot.Position).Magnitude
end

local function getTargetData(plr)
    local hum = getHumanoid(plr)
    local dist = getDistance(plr)
    return {
        Name = plr.Name,
        Level = getLevel(plr),
        Sea = getSea(plr),
        Bounty = getBounty(plr),
        Health = (hum and hum.MaxHealth > 0) and math.floor((hum.Health / hum.MaxHealth) * 100) or 0,
        Distance = dist == math.huge and 0 or math.floor(dist),
        UserId = plr.UserId,
    }
end

--==================================================
-- PLAYER DETECTION
--==================================================

local PlayerDetector = {}

function PlayerDetector.GetPlayers()
    local list = {}
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and isAlive(plr) then
            table.insert(list, plr)
        end
    end
    return list
end

local TeamDetector = {}

function TeamDetector.Matches(plr)
    return teamMatches(plr)
end

--==================================================
-- TARGET MANAGER
--==================================================

local TargetManager = {}
TargetManager.Current = nil
TargetManager.Skipped = {}

function TargetManager.IsSkipped(plr)
    local untilTime = TargetManager.Skipped[plr.UserId]
    if untilTime and os.clock() < untilTime then
        return true
    end
    if untilTime then
        TargetManager.Skipped[plr.UserId] = nil
    end
    return false
end

function TargetManager.Clear()
    TargetManager.Current = nil
end

function TargetManager.Skip()
    local target = TargetManager.Current
    if target then
        TargetManager.Skipped[target.UserId] = os.clock() + 10
    end
    TargetManager.Clear()
end

function TargetManager.Select()
    local best = nil
    local bestScore = -math.huge
    local myLevel = getLevel(LocalPlayer)

    for _, plr in ipairs(PlayerDetector.GetPlayers()) do
        if TeamDetector.Matches(plr) and not TargetManager.IsSkipped(plr) then
            local level = getLevel(plr)
            local bounty = getBounty(plr)
            local levelOk = true
            local bountyOk = true

            if Settings["Level"]["Enable"] then
                levelOk = level >= Settings["Level"]["Min"] and level <= Settings["Level"]["Max"]
                local range = tonumber(Settings["Level"]["Range"]) or 0
                if range > 0 then
                    levelOk = levelOk and math.abs(level - myLevel) <= range
                end
            end

            if Settings["Bounty"]["Enable"] then
                bountyOk = bounty >= Settings["Bounty"]["Min"]
            end

            if levelOk and bountyOk then
                local dist = getDistance(plr)
                local score = bounty - dist * 0.1 - math.abs(level - myLevel) * 0.5
                if score > bestScore then
                    bestScore = score
                    best = plr
                end
            end
        end
    end

    return best
end

-- Defined AFTER TargetManager so the reference resolves correctly
local function updateUI()
    Ymir.UpdateSession(Stats.Earned, Stats.Kills, Stats.TotalBounty)

    local current = TargetManager.Current
    if current and isAlive(current) then
        local data = getTargetData(current)
        Ymir.SetTarget(current)
        Ymir.UpdateTarget(data.Level, data.Sea, data.Bounty, data.Health, data.Distance)
    else
        Ymir.ClearTarget()
    end
end

--==================================================
-- MOVEMENT
--==================================================

local MovementManager = {}
MovementManager.State = "Stopped"
MovementManager.Target = nil
MovementManager.BodyVelocity = nil

function MovementManager.Stop()
    if MovementManager.BodyVelocity then
        MovementManager.BodyVelocity:Destroy()
        MovementManager.BodyVelocity = nil
    end
    MovementManager.State = "Stopped"
    MovementManager.Target = nil
end

function MovementManager.Start(plr)
    if not plr then return end
    if MovementManager.Target == plr and MovementManager.State ~= "Stopped" then return end

    MovementManager.Stop()
    MovementManager.Target = plr
    MovementManager.State = "Moving"

    task.spawn(function()
        while Running and MovementManager.Target == plr and MovementManager.State ~= "Stopped" do
            local root = getRoot(LocalPlayer)
            local targetRoot = getRoot(plr)
            local hum = getHumanoid(LocalPlayer)

            if not root or not targetRoot or not hum or hum.Health <= 0 then
                break
            end

            if not MovementManager.BodyVelocity or MovementManager.BodyVelocity.Parent ~= root then
                local bv = Instance.new("BodyVelocity")
                bv.Name = "YmirFly"
                bv.MaxForce = Vector3.new(math.huge, math.huge, math.huge)
                bv.P = 5000
                bv.Parent = root
                MovementManager.BodyVelocity = bv
            end

            local delta = targetRoot.Position - root.Position
            local dist = delta.Magnitude

            if dist > 5 then
                local speed = 50
                if dist > 200 then
                    speed = 100
                elseif dist > 50 then
                    speed = 80
                end
                MovementManager.BodyVelocity.Velocity = delta.Unit * speed
                MovementManager.State = "Moving"
            else
                MovementManager.BodyVelocity.Velocity = Vector3.zero
                MovementManager.State = "Engaging"
            end

            task.wait(0.1)
        end

        -- Only clean up if this loop still owns the movement state
        if MovementManager.Target == plr or MovementManager.Target == nil then
            MovementManager.Stop()
        end
    end)
end

--==================================================
-- WEAPONS
--==================================================

local WeaponManager = {}

local MeleeNames = {
    "combat", "black leg", "electro", "fishman karate", "superhuman", "death step",
    "sharkman karate", "dragon talon", "godhuman", "sanguine art",
}

local SwordNames = {
    "sword", "blade", "katana", "cutlass", "saber", "dark blade", "true triple katana",
    "cursed dual katana", "yoru", "shisui", "rengoku", "koko", "bisento", "trident",
    "staff", "pole",
}

local GunNames = {
    "flintlock", "cannon", "musket", "slingshot", "serpent bow", "acidum rifle",
    "bizarre rifle", "kabucha", "skull guitar", "gun", "rifle", "bow",
}

local FruitNames = {
    "fruit", "dragon", "dough", "kitsune", "leopard", "venom", "shadow", "control",
    "spirit", "mammoth", "gas", "t-rex", "portal", "rumble", "phoenix", "buddha",
    "magma", "ice", "light", "dark", "love", "spider", "sound", "blizzard", "pain",
    "gravity", "quake", "rubber", "barrier", "revive", "creation", "eagle", "lightning",
}

local function containsAny(text, list)
    local lower = string.lower(text)
    for _, word in ipairs(list) do
        if string.find(lower, word, 1, true) then
            return true
        end
    end
    return false
end

local function getToolCategory(tool)
    if not tool or not tool:IsA("Tool") then return nil end

    local name = tool.Name
    if containsAny(name, FruitNames) then return "Blox Fruit" end
    if containsAny(name, SwordNames) then return "Sword" end
    if containsAny(name, GunNames) then return "Gun" end
    if containsAny(name, MeleeNames) then return "Melee" end
    return nil
end

function WeaponManager.GetTools()
    local tools = {}
    local char = LocalPlayer.Character
    local backpack = LocalPlayer:FindFirstChild("Backpack")

    if char then
        for _, item in ipairs(char:GetChildren()) do
            if item:IsA("Tool") then table.insert(tools, item) end
        end
    end

    if backpack then
        for _, item in ipairs(backpack:GetChildren()) do
            if item:IsA("Tool") then table.insert(tools, item) end
        end
    end

    return tools
end

function WeaponManager.GetTool(category)
    for _, tool in ipairs(WeaponManager.GetTools()) do
        if getToolCategory(tool) == category then
            return tool
        end
    end
    return nil
end

function WeaponManager.Equip(category)
    local tool = WeaponManager.GetTool(category)
    if not tool then return false end

    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hum then return false end

    if tool.Parent ~= char then
        hum:EquipTool(tool)
    end
    return true
end

function WeaponManager.Click(category)
    if not Settings["Method Click"] then return end

    local clickKey = (category == "Blox Fruit") and "Click Fruit" or ("Click " .. category)
    if not Settings["Method Click"][clickKey] then return end
    if not WeaponManager.Equip(category) then return end

    task.wait(tonumber(Settings["Method Click"]["Delay Click"]) or 0.15)

    local cam = workspace.CurrentCamera
    if not cam then return end

    VirtualUser:CaptureController()
    local viewport = cam.ViewportSize
    VirtualUser:ClickButton1(Vector2.new(viewport.X / 2, viewport.Y / 2))
end

--==================================================
-- SKILLS
--==================================================

local SkillManager = {}
SkillManager.Index = 0
local LastSkill = {}

local SkillKeys = {
    Z = Enum.KeyCode.Z,
    X = Enum.KeyCode.X,
    C = Enum.KeyCode.C,
    V = Enum.KeyCode.V,
    F = Enum.KeyCode.F,
}

local function pressKey(key)
    VirtualUser:CaptureController()
    VirtualInputManager:SendKeyEvent(true, key, false, game)
    task.wait(0.05)
    VirtualInputManager:SendKeyEvent(false, key, false, game)
end

function SkillManager.GetEnabledSkills()
    local list = {}

    local function add(category, key)
        local weapon = Settings["Weapons"][category]
        if weapon and weapon["Enable"] and weapon[key] then
            table.insert(list, { Category = category, Key = key })
        end
    end

    add("Melee", "Z")
    add("Melee", "X")
    add("Melee", "C")

    add("Blox Fruit", "Z")
    add("Blox Fruit", "X")
    add("Blox Fruit", "C")
    add("Blox Fruit", "V")
    add("Blox Fruit", "F")

    add("Gun", "Z")
    add("Gun", "X")

    add("Sword", "Z")
    add("Sword", "X")

    return list
end

function SkillManager.Use(plr)
    if not plr then return end

    local list = SkillManager.GetEnabledSkills()
    if #list == 0 then return end

    local hum = getHumanoid(plr)
    if not hum or hum.Health <= 0 or hum.MaxHealth <= 0 then return end

    local healthPct = (hum.Health / hum.MaxHealth) * 100
    local lowConfig = Settings["Use random skill if player target low health"]
    local low = healthPct <= tonumber(lowConfig["Low Health"] or 30)

    local useRandom = Settings["Method Use Skill"]["Use Random"]
    local useNumber = Settings["Method Use Skill"]["Use Number"]

    if low and lowConfig["Enabled"] then
        useRandom = true
    end

    if not useRandom and not useNumber then return end

    local chosen
    if useRandom then
        chosen = list[math.random(1, #list)]
    else
        SkillManager.Index = SkillManager.Index + 1
        chosen = list[((SkillManager.Index - 1) % #list) + 1]
    end

    if not chosen then return end

    local id = chosen.Category .. "_" .. chosen.Key
    local now = os.clock()

    if LastSkill[id] and now - LastSkill[id] < 0.8 then
        return
    end

    LastSkill[id] = now
    WeaponManager.Equip(chosen.Category)
    task.wait(0.05)
    pressKey(SkillKeys[chosen.Key])
end

--==================================================
-- AIM
--==================================================

local AimManager = {}

function AimManager.Update(plr)
    if not plr then return end

    local root = getRoot(plr)
    local cam = workspace.CurrentCamera
    if not root or not cam then return end

    local velocity = root.AssemblyLinearVelocity or Vector3.zero
    local prediction = tonumber(Settings["Aim Prediction"]) or 0.5
    local aimPosition = root.Position + velocity * prediction

    cam.CFrame = CFrame.new(cam.CFrame.Position, aimPosition)
end

--==================================================
-- RACE V4
--==================================================

local RaceManager = {}
RaceManager.LastUse = 0

function RaceManager.Update()
    if not Settings["Race V4"]["Enable"] then return end
    if not _G.AutoRaceV4 then return end

    local char = LocalPlayer.Character
    if not char then return end

    local energy = char:GetAttribute("RaceEnergy") or LocalPlayer:GetAttribute("RaceEnergy") or 0
    local transformed = char:GetAttribute("RaceTransformed") or LocalPlayer:GetAttribute("RaceTransformed") or false

    if transformed then return end
    if tonumber(energy) and tonumber(energy) >= 100 and os.clock() - RaceManager.LastUse > 2 then
        RaceManager.LastUse = os.clock()
        VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Y, false, game)
        task.wait(0.1)
        VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Y, false, game)
    end
end

--==================================================
-- SAFEZONE
--==================================================

local SafeZoneManager = {}
SafeZoneManager.Active = false

function SafeZoneManager.Stop()
    SafeZoneManager.Active = false
end

function SafeZoneManager.Update()
    if not Settings["SafeZone"]["Enable"] then
        SafeZoneManager.Stop()
        return
    end

    local hum = getHumanoid(LocalPlayer)
    if not hum or hum.MaxHealth <= 0 then return end

    local healthPct = (hum.Health / hum.MaxHealth) * 100
    local low = tonumber(Settings["SafeZone"]["LowHealth"]) or 30
    local max = tonumber(Settings["SafeZone"]["MaxHealth"]) or 80

    if healthPct <= low and not SafeZoneManager.Active then
        SafeZoneManager.Active = true
        MovementManager.Stop()
        local root = getRoot(LocalPlayer)
        if root then
            local y = tonumber(Settings["SafeZone"]["Teleport Y"]) or 100
            root.CFrame = CFrame.new(root.Position.X, y, root.Position.Z)
        end
    elseif SafeZoneManager.Active and healthPct >= max then
        SafeZoneManager.Active = false
    end
end

--==================================================
-- DASH
--==================================================

local DashManager = {}
DashManager.LastDash = 0

function DashManager.Update()
    if Settings["Spam Dash"] then
        if os.clock() - DashManager.LastDash > 0.3 then
            DashManager.LastDash = os.clock()
            VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.LeftShift, false, game)
            task.wait(0.05)
            VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.LeftShift, false, game)
        end
    end

    -- "Dodge Skill Player" is a placeholder: it needs a separate module that
    -- tracks other players' skill states, which is not part of the source files.
end

--==================================================
-- SERVER
--==================================================

local ServerManager = {}

function ServerManager.Hop()
    if not Settings["ServerHop"]["Enable"] then return end
    Ymir.SetStatus("Hopping")
    pcall(function()
        TeleportService:Teleport(game.PlaceId, LocalPlayer)
    end)
end

--==================================================
-- BUTTON EVENTS (connected once, after all managers exist)
--==================================================

ResetButton.MouseButton1Click:Connect(function()
    Stats.Earned = 0
    Stats.Kills = 0
    Stats.TotalBounty = 0
    Stats.StartTime = os.clock()
    Ymir.UpdateSession(0, 0, 0)
end)

HopButton.MouseButton1Click:Connect(function()
    ServerManager.Hop()
end)

SkipButton.MouseButton1Click:Connect(function()
    TargetManager.Skip()
    MovementManager.Stop()
end)

--==================================================
-- MAIN LOOP
--==================================================

local State = "INITIALIZING"
local StateStarted = os.clock()
local TargetStarted = os.clock()

local function tick_()
    SafeZoneManager.Update()
    RaceManager.Update()
    DashManager.Update()

    local now = os.clock()

    if State == "INITIALIZING" then
        State = "SCANNING"
        StateStarted = now

    elseif State == "SCANNING" then
        State = "FILTERING"
        StateStarted = now

    elseif State == "FILTERING" then
        State = "SELECTING"
        StateStarted = now

    elseif State == "SELECTING" then
        local target = TargetManager.Select()
        if target then
            TargetManager.Current = target
            TargetStarted = now
            State = "TRACKING"
            MovementManager.Start(target)
        else
            State = "SERVER_CHECK"
        end
        StateStarted = now

    elseif State == "TRACKING" or State == "ENGAGING" or State == "MONITORING" then
        local target = TargetManager.Current

        if not target or not isAlive(target) or not TeamDetector.Matches(target) then
            if target then
                local hum = getHumanoid(target)
                if hum and hum.Health <= 0 then
                    local gained = getBounty(target)
                    Stats.Kills = Stats.Kills + 1
                    Stats.Earned = Stats.Earned + gained
                    Stats.TotalBounty = Stats.TotalBounty + gained
                end
            end

            TargetManager.Clear()
            MovementManager.Stop()
            State = "NEXT_TARGET"
            StateStarted = now
        else
            local dist = getDistance(target)
            if dist <= 30 then
                State = "ENGAGING"
            else
                State = "TRACKING"
                MovementManager.Start(target)
            end

            AimManager.Update(target)

            if State == "ENGAGING" then
                local hum = getHumanoid(target)
                local healthPct = (hum and hum.MaxHealth > 0) and (hum.Health / hum.MaxHealth) * 100 or 100
                local lowClick = tonumber(Settings["Method Click"]["LowHealth"]) or 30

                if healthPct <= lowClick then
                    WeaponManager.Click("Gun")
                    WeaponManager.Click("Melee")
                    WeaponManager.Click("Sword")
                    WeaponManager.Click("Blox Fruit")
                else
                    if Settings["Method Click"]["Click Gun"] then WeaponManager.Click("Gun") end
                    if Settings["Method Click"]["Click Melee"] then WeaponManager.Click("Melee") end
                    if Settings["Method Click"]["Click Sword"] then WeaponManager.Click("Sword") end
                    if Settings["Method Click"]["Click Fruit"] then WeaponManager.Click("Blox Fruit") end
                end

                SkillManager.Use(target)
            end

            if now - TargetStarted > tonumber(Settings["Target Time"]) then
                TargetManager.Skip()
                MovementManager.Stop()
                State = "NEXT_TARGET"
                StateStarted = now
            end
        end

    elseif State == "NEXT_TARGET" then
        TargetManager.Clear()
        MovementManager.Stop()
        State = "SCANNING"
        StateStarted = now

    elseif State == "SERVER_CHECK" then
        if Settings["ServerHop"]["Enable"] and Settings["ServerHop"]["NoTargets"] then
            ServerManager.Hop()
            State = "INITIALIZING"
        else
            State = "SCANNING"
        end
        StateStarted = now
    end

    updateUI()
end

task.spawn(function()
    Ymir.SetStatus("Running")

    while Running and Screen.Parent do
        if not Settings["Auto Bounty"] then
            Ymir.SetStatus("Stopped")
            MovementManager.Stop()
            SafeZoneManager.Stop()
            task.wait(0.5)
        else
            Ymir.SetStatus("Running")

            -- pcall keeps the loop alive if a single tick errors
            local ok, err = pcall(tick_)
            if not ok then
                warn("[Ymir] loop error: " .. tostring(err))
            end

            task.wait(0.1)
        end
    end
end)

--==================================================
-- CLEANUP (called automatically on re-execute)
--==================================================

_G.YmirStop = function()
    Running = false
    MovementManager.Stop()
    for _, c in ipairs(Connections) do
        pcall(function() c:Disconnect() end)
    end
    if Screen and Screen.Parent then
        Screen:Destroy()
    end
end

print("[Ymir] Auto Bounty Hunt (UI + Logic) loaded")
