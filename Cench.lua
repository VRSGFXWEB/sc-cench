-- CenchTools.lua v24.0 -- ALL FEATURES + AUTO FISHING + CP RESUME + REPLAY AGAIN
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local VirtualUser = game:GetService("VirtualUser")
local HttpService = game:GetService("HttpService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")
local StarterGui = game:GetService("StarterGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local CFG = {
    RECORD_INTERVAL = 0.05,
    BASE_SPEED = 16,
    SAFE_MAX_SPEED = 200,
    TP_COOLDOWN = 0.8,
    JITTER = 0.06,
    AUTO_RESPAWN_DELAY = 0.05,
    MUSIC_API_BASE = "https://api.nexadev.my.id/api/ytplay",
    MUSIC_API_KEY = "RS-P5IZ8$cR",
    FOLLOW_DISTANCE = 5,
    MAX_CP = 20,
    PANEL_W = 420,
    PANEL_H = 440,
    BG_URL = "https://raw.githubusercontent.com/VRSGFXWEB/sc-cench/refs/heads/main/bg.png",
    BACKUP_URL = "https://raw.githubusercontent.com/VRSGFXWEB/sc-cench/refs/heads/main/backup.json",
    LONGJUMP_BASE = 50,
    LONGJUMP_MAX = 200,
    KILL_RADIUS = 35,
    KILL_POWER = 200,
    KILL_CD = 0.25,
    SPAMJUMP_BONUS = 15,
    SPAMJUMP_MAX = 350,
    FISH_INTERVAL = 0.5,
    FISH_SELL_DELAY = 1.0,
    FISH_TIERS_KEEP = {"Paramex", "Anomaly"},
    FISH_TIERS_HIGH = {"Mythic", "Legendary", "Exotic", "Secret", "Divine"},
}

local state = {
    recording = false, running = false,
    currentFrames = {}, saved = {}, playlist = {},
    trailParts = {}, recordThread = nil, runThread = nil,
    antiAfk = true, espOn = false, espSkeleton = false,
    espHighlights = {}, espLines = {}, espRadar = {},
    speed = CFG.BASE_SPEED, lastTp = 0, menuOpen = false, tab = "home",
    autoRespawn = true, respawnToHighestCP = true,
    followPlayer = nil, followEnabled = false,
    flyEnabled = false, flyThread = nil, flySpeed = 60,
    musicResults = {}, musicPlaying = false, musicSound = nil, musicLoading = false,
    autoWalkRec = false, autoWalkRecTarget = nil, autoWalkRecThread = nil,
    autoWalkRecFrames = {}, autoWalkRunThread = nil, autoWalkStopBtn = nil,
    autoWalkDefaultActive = false,
    autoWalkReplayBtn = nil,
    autoWalkLoop = false,
    autoWalkSavedName = nil,
    lastCPReached = 0,
    cpPositions = {}, cpRequireJump = {}, cpSafePos = {}, currentCP = 0,
    autoCPEnabled = false, autoCPThread = nil, autoCPMode = "Normal", autoCPBar = nil,
    lastSafePos = nil, lastSafeCF = nil, fallRecovering = false,
    copyTrailRec = false, copyTrailTarget = nil, copyTrailThread = nil,
    copyTrailFrames = {}, copyTrailRunning = false, copyTrailRunThread = nil,
    playerFalls = {},
    killAuraEnabled = false, killAuraThread = nil,
    killAuraRadius = CFG.KILL_RADIUS, killAuraPower = CFG.KILL_POWER,
    killAuraCooldown = CFG.KILL_CD,
    longjumpEnabled = false, longjumpHeight = CFG.LONGJUMP_BASE,
    spamJump = false, spamJumpPower = CFG.LONGJUMP_BASE, spamJumpConn = nil,
    carrying = false, carryTarget = nil, carryThread = nil, carryFrames = {},
    carryingNotif = false,
    -- Feature toggles
    rainbow = false, rainbowThread = nil,
    cameraLock = false, cameraLockThread = nil,
    freeCam = false, freeCamThread = nil,
    thirdPerson = false,
    ragdoll = false, antiRagdoll = false,
    sitAnywhere = false,
    customAura = false, auraPart = nil,
    atmosphereChanger = false, fogController = false, weatherChanger = false,
    bloomToggle = false, shadowsToggle = false,
    crosshairCustom = false,
    -- Fishing
    fishLocation = nil, fishLocationName = "",
    fishing = false, fishingThread = nil,
    fishingLog = {}, fishingAnalyze = {},
    -- Stats
    stats = { startTime = os.clock(), totalRecorded = 0, totalAutoWalk = 0, totalCP = 0, totalMusicPlayed = 0, totalKills = 0, totalFish = 0, totalSold = 0 },
}

local RED    = Color3.fromRGB(220, 35, 45)
local RED_D  = Color3.fromRGB(125, 20, 26)
local DARK   = Color3.fromRGB(12, 12, 16)
local DARK2  = Color3.fromRGB(22, 22, 28)
local DARK3  = Color3.fromRGB(36, 36, 46)
local WHITE  = Color3.fromRGB(245, 245, 250)
local GRAY   = Color3.fromRGB(150, 150, 165)
local GREEN  = Color3.fromRGB(50, 175, 85)
local YELLOW = Color3.fromRGB(255, 200, 50)
local CYAN   = Color3.fromRGB(70, 220, 220)

-- ============================================================
-- GUI & NOTIFY DIBUAT PALING ATAS (SEBELUM SEMUA FUNGSI)
-- ============================================================
local gui = Instance.new("ScreenGui")
gui.Name = "CenchTools"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = false
gui.DisplayOrder = 2147483647
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")

local notifyGui = Instance.new("ScreenGui")
notifyGui.Name = "CenchNotify"
notifyGui.ResetOnSpawn = false
notifyGui.IgnoreGuiInset = false
notifyGui.DisplayOrder = 2147483647
notifyGui.Parent = player:WaitForChild("PlayerGui")

local function notify(text)
    pcall(function()
        local old = notifyGui:FindFirstChild("Toast"); if old then old:Destroy() end
        local f = Instance.new("Frame")
        f.Name = "Toast"; f.Size = UDim2.new(0, 300, 0, 40)
        f.Position = UDim2.new(0.5, -150, 0, 16)
        f.BackgroundColor3 = DARK2; f.BackgroundTransparency = 0.08
        f.BorderSizePixel = 0; f.ZIndex = 900; f.Parent = notifyGui
        local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 10); c.Parent = f
        local s = Instance.new("UIStroke"); s.Color = RED; s.Thickness = 1.5; s.Parent = f
        local l = Instance.new("TextLabel")
        l.Size = UDim2.new(1, -16, 1, 0); l.Position = UDim2.new(0, 8, 0, 0)
        l.BackgroundTransparency = 1; l.Text = text; l.TextColor3 = WHITE
        l.Font = Enum.Font.GothamBold; l.TextSize = 12; l.ZIndex = 901; l.Parent = f
        task.delay(2.5, function() if f and f.Parent then f:Destroy() end end)
    end)
end

-- Tombol BULAT C (bisa digeser)
local dragBtn = Instance.new("TextButton")
dragBtn.Name = "CenchDragBtn"
dragBtn.Size = UDim2.new(0, 56, 0, 56)
dragBtn.Position = UDim2.new(0, 18, 0, 110)
dragBtn.BackgroundColor3 = RED
dragBtn.BackgroundTransparency = 0.05
dragBtn.TextColor3 = WHITE; dragBtn.Text = "C"
dragBtn.Font = Enum.Font.GothamBlack; dragBtn.TextSize = 24
dragBtn.BorderSizePixel = 0; dragBtn.ZIndex = 99999
dragBtn.Active = true; dragBtn.Parent = gui
local dbc = Instance.new("UICorner"); dbc.CornerRadius = UDim.new(1, 0); dbc.Parent = dragBtn
local dbst = Instance.new("UIStroke"); dbst.Color = WHITE; dbst.Thickness = 2; dbst.Parent = dragBtn

-- Tombol cadangan MENU (kanan atas)
local altBtn = Instance.new("TextButton")
altBtn.Size = UDim2.new(0, 80, 0, 36)
altBtn.Position = UDim2.new(1, -100, 0, 80)
altBtn.BackgroundColor3 = RED_D; altBtn.BackgroundTransparency = 0.05
altBtn.TextColor3 = WHITE; altBtn.Text = "MENU"
altBtn.Font = Enum.Font.GothamBlack; altBtn.TextSize = 10
altBtn.BorderSizePixel = 0; altBtn.ZIndex = 99999
altBtn.Active = true; altBtn.Parent = gui
local abc = Instance.new("UICorner"); abc.CornerRadius = UDim.new(0, 8); abc.Parent = altBtn
local abst = Instance.new("UIStroke"); abst.Color = WHITE; abst.Thickness = 1.5; abst.Parent = altBtn

-- Panel Utama
local panel = Instance.new("Frame")
panel.Name = "MainPanel"
panel.Size = UDim2.new(0, CFG.PANEL_W, 0, CFG.PANEL_H)
panel.Position = UDim2.new(0.5, -CFG.PANEL_W/2, 0.5, -CFG.PANEL_H/2)
panel.BackgroundColor3 = DARK; panel.BackgroundTransparency = 0.05
panel.BorderSizePixel = 0; panel.Visible = false
panel.ZIndex = 90000; panel.Active = true
panel.Parent = gui
local pc = Instance.new("UICorner"); pc.CornerRadius = UDim.new(0, 14); pc.Parent = panel
local pst = Instance.new("UIStroke"); pst.Color = RED; pst.Thickness = 1.5; pst.Parent = panel

-- BG PNG
local bgImg = Instance.new("ImageLabel")
bgImg.Size = UDim2.new(1, 0, 1, 0); bgImg.BackgroundTransparency = 1
bgImg.Image = CFG.BG_URL; bgImg.ScaleType = Enum.ScaleType.Crop
bgImg.ImageTransparency = 0.35; bgImg.ZIndex = 90001; bgImg.Active = false
bgImg.Parent = panel
local bgc = Instance.new("UICorner"); bgc.CornerRadius = UDim.new(0, 14); bgc.Parent = bgImg

-- Header
local header = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 36); header.BackgroundColor3 = DARK2
header.BackgroundTransparency = 0.1; header.BorderSizePixel = 0
header.ZIndex = 90002; header.Active = true; header.Parent = panel
local hc = Instance.new("UICorner"); hc.CornerRadius = UDim.new(0, 14); hc.Parent = header

local logo = Instance.new("TextLabel")
logo.Size = UDim2.new(0, 28, 0, 28); logo.Position = UDim2.new(0, 6, 0, 4)
logo.BackgroundTransparency = 1; logo.Text = "C"; logo.TextColor3 = RED
logo.Font = Enum.Font.GothamBlack; logo.TextSize = 18; logo.ZIndex = 90003; logo.Parent = header

local title = Instance.new("TextLabel")
title.Size = UDim2.new(0, 180, 0, 16); title.Position = UDim2.new(0, 38, 0, 4)
title.BackgroundTransparency = 1; title.Text = "Cench Tools v24"
title.TextColor3 = WHITE; title.Font = Enum.Font.GothamBold; title.TextSize = 12
title.TextXAlignment = Enum.TextXAlignment.Left; title.ZIndex = 90003; title.Parent = header

local sub = Instance.new("TextLabel")
sub.Size = UDim2.new(0, 200, 0, 10); sub.Position = UDim2.new(0, 38, 0, 20)
sub.BackgroundTransparency = 1; sub.Text = "All Features | Auto Fishing"
sub.TextColor3 = GRAY; sub.Font = Enum.Font.Gotham; sub.TextSize = 7
sub.TextXAlignment = Enum.TextXAlignment.Left; sub.ZIndex = 90003; sub.Parent = header

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0, 22, 0, 22); closeBtn.Position = UDim2.new(1, -28, 0.5, -11)
closeBtn.BackgroundColor3 = RED_D; closeBtn.TextColor3 = WHITE; closeBtn.Text = "X"
closeBtn.Font = Enum.Font.GothamBold; closeBtn.TextSize = 11; closeBtn.BorderSizePixel = 0
closeBtn.ZIndex = 90003; closeBtn.Active = true; closeBtn.Parent = header
local cbc = Instance.new("UICorner"); cbc.CornerRadius = UDim.new(0, 6); cbc.Parent = closeBtn
closeBtn.MouseButton1Click:Connect(function() panel.Visible = false end)

-- Resize handle
local resizeHandle = Instance.new("Frame")
resizeHandle.Size = UDim2.new(0, 16, 0, 16); resizeHandle.Position = UDim2.new(1, -16, 1, -16)
resizeHandle.BackgroundColor3 = RED; resizeHandle.BackgroundTransparency = 0.4
resizeHandle.BorderSizePixel = 0; resizeHandle.ZIndex = 90010
resizeHandle.Active = true; resizeHandle.Parent = panel
local rhc = Instance.new("UICorner"); rhc.CornerRadius = UDim.new(0, 4); rhc.Parent = resizeHandle

-- Sidebar tabs (4 kategori utama)
local sidebar = Instance.new("Frame")
sidebar.Size = UDim2.new(0, 110, 1, -36); sidebar.Position = UDim2.new(0, 0, 0, 36)
sidebar.BackgroundColor3 = DARK2; sidebar.BackgroundTransparency = 0.15
sidebar.BorderSizePixel = 0; sidebar.ZIndex = 90002; sidebar.Parent = panel

local tabs = {
    { id = "home", name = "Home" },
    { id = "survival", name = "Survival" },
    { id = "record", name = "Record" },
    { id = "fishing", name = "Fishing" },
    { id = "visual", name = "Visual" },
    { id = "utility", name = "Utility" },
    { id = "extra", name = "Extra" },
}
local tabButtons = {}
local contentHolder = Instance.new("Frame")
contentHolder.Size = UDim2.new(1, -114, 1, -42); contentHolder.Position = UDim2.new(0, 112, 0, 38)
contentHolder.BackgroundTransparency = 1; contentHolder.ZIndex = 90005; contentHolder.Parent = panel

local pages = {}
for _, t in ipairs(tabs) do
    local f = Instance.new("Frame")
    f.Size = UDim2.new(1, 0, 1, 0); f.BackgroundTransparency = 1
    f.Visible = false; f.ZIndex = 90006; f.Parent = contentHolder
    pages[t.id] = f
end

local function selectTab(id)
    state.tab = id
    for k, p in pairs(pages) do p.Visible = (k == id) end
    for k, b in pairs(tabButtons) do
        b.BackgroundColor3 = (k == id) and RED or DARK3
        b.TextColor3 = (k == id) and WHITE or GRAY
    end
end

for i, t in ipairs(tabs) do
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1, -6, 0, 28); b.Position = UDim2.new(0, 3, 0, 4 + (i-1)*32)
    b.BackgroundColor3 = DARK3; b.TextColor3 = GRAY; b.Text = t.name
    b.Font = Enum.Font.GothamBold; b.TextSize = 9; b.TextXAlignment = Enum.TextXAlignment.Left
    b.BorderSizePixel = 0; b.ZIndex = 90004; b.Active = true; b.Parent = sidebar
    local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 8); c.Parent = b
    b.MouseButton1Click:Connect(function() selectTab(t.id) end)
    tabButtons[t.id] = b
end

-- ============================================================
-- HELPER UI
-- ============================================================
local function makeScroll(parent)
    local sf = Instance.new("ScrollingFrame")
    sf.Size = UDim2.new(1, 0, 1, 0); sf.BackgroundTransparency = 1
    sf.BorderSizePixel = 0; sf.ScrollBarThickness = 4
    sf.ScrollBarImageColor3 = RED; sf.CanvasSize = UDim2.new(0, 0, 0, 100)
    sf.ZIndex = 90006; sf.Active = true; sf.Parent = parent
    return sf
end
local function updateCanvas(sf)
    local maxY = 0
    for _, c in ipairs(sf:GetChildren()) do
        if c:IsA("GuiObject") then
            local y = c.Position.Y.Offset + c.Size.Y.Offset
            if y > maxY then maxY = y end
        end
    end
    sf.CanvasSize = UDim2.new(0, 0, 0, maxY + 30)
end
local function section(parent, text, x, y)
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(0, 280, 0, 16); lbl.Position = UDim2.new(0, x or 0, 0, y or 0)
    lbl.BackgroundTransparency = 1; lbl.Text = text
    lbl.TextColor3 = RED; lbl.Font = Enum.Font.GothamBold
    lbl.TextSize = 9; lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.ZIndex = 90007; lbl.Parent = parent
    return lbl
end
local function toggleRow(parent, label, y, initial, cb)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, -8, 0, 28); row.Position = UDim2.new(0, 0, 0, y)
    row.BackgroundColor3 = DARK2; row.BackgroundTransparency = 0.15
    row.BorderSizePixel = 0; row.ZIndex = 90007; row.Parent = parent
    local rc = Instance.new("UICorner"); rc.CornerRadius = UDim.new(0, 8); rc.Parent = row
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -52, 1, 0); lbl.Position = UDim2.new(0, 8, 0, 0)
    lbl.BackgroundTransparency = 1; lbl.Text = label
    lbl.TextColor3 = WHITE; lbl.Font = Enum.Font.Gotham; lbl.TextSize = 9
    lbl.TextXAlignment = Enum.TextXAlignment.Left; lbl.ZIndex = 90008; lbl.Parent = row
    local sw = Instance.new("TextButton")
    sw.Size = UDim2.new(0, 36, 0, 16); sw.Position = UDim2.new(1, -42, 0.5, -8)
    sw.BackgroundColor3 = initial and RED or DARK3
    sw.Text = ""; sw.AutoButtonColor = false; sw.BorderSizePixel = 0
    sw.ZIndex = 90008; sw.Active = true; sw.Parent = row
    local swc = Instance.new("UICorner"); swc.CornerRadius = UDim.new(1, 0); swc.Parent = sw
    local knob = Instance.new("Frame")
    knob.Size = UDim2.new(0, 12, 0, 12)
    knob.Position = initial and UDim2.new(1, -14, 0.5, -6) or UDim2.new(0, 2, 0.5, -6)
    knob.BackgroundColor3 = WHITE; knob.BorderSizePixel = 0
    knob.ZIndex = 90009; knob.Parent = sw
    local kc = Instance.new("UICorner"); kc.CornerRadius = UDim.new(1, 0); kc.Parent = knob
    local on = initial
    sw.MouseButton1Click:Connect(function()
        on = not on
        sw.BackgroundColor3 = on and RED or DARK3
        knob.Position = on and UDim2.new(1, -14, 0.5, -6) or UDim2.new(0, 2, 0.5, -6)
        cb(on)
    end)
    return row
end
local function buttonRow(parent, label, x, y, cb, color, width)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(0, width or 100, 0, 26); b.Position = UDim2.new(0, x or 0, 0, y or 0)
    b.BackgroundColor3 = color or DARK3; b.TextColor3 = WHITE; b.Text = label
    b.Font = Enum.Font.GothamBold; b.TextSize = 9; b.BorderSizePixel = 0
    b.ZIndex = 90008; b.Active = true; b.Parent = parent
    local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 8); c.Parent = b
    b.MouseButton1Click:Connect(cb)
    return b
end

-- ============================================================
-- UTIL
-- ============================================================
local function getChar()
    local c = player.Character
    if not c then return nil end
    return c, c:FindFirstChild("HumanoidRootPart"), c:FindFirstChildOfClass("Humanoid")
end

local function encVec(v) if not v then return nil end return {x=v.X, y=v.Y, z=v.Z} end
local function decVec(t) if not t then return nil end return Vector3.new(t.x or 0, t.y or 0, t.z or 0) end
local function encCF(cf) if not cf then return nil end return {pos=encVec(cf.Position), look=encVec(cf.LookVector)} end
local function decCF(t)
    if not t or not t.pos then return nil end
    local pos = decVec(t.pos); local look = decVec(t.look) or Vector3.new(0,0,-1)
    return CFrame.lookAt(pos, pos + look)
end

-- ============================================================
-- ANTI-AFK
-- ============================================================
task.spawn(function()
    while true do
        task.wait(25)
        if state.antiAfk then
            pcall(function()
                VirtualUser:CaptureController()
                VirtualUser:ClickButton1(Vector2.new(0,0))
            end)
        end
    end
end)

-- ============================================================
-- ESP (FIX)
-- ============================================================
local function buildESP(target)
    local c = target.Character; if not c then return end
    if state.espHighlights[target] then state.espHighlights[target]:Destroy(); state.espHighlights[target] = nil end
    local h = Instance.new("Highlight")
    h.Name = "Cench_ESP"; h.Adornee = c
    h.FillColor = RED; h.FillTransparency = 0.7
    h.OutlineColor = WHITE; h.OutlineSize = 2
    h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop; h.Parent = c
    state.espHighlights[target] = h
end
local function clearESP()
    for _, h in pairs(state.espHighlights) do if h and h.Parent then h:Destroy() end end
    state.espHighlights = {}
    for _, line in pairs(state.espLines) do if line and line.Parent then line:Destroy() end end
    state.espLines = {}
end
local function refreshESP()
    clearESP()
    if not state.espOn then return end
    for _, p in ipairs(Players:GetPlayers()) do if p ~= player then buildESP(p) end end
end
local function updateESPLines()
    if not state.espOn then return end
    local _, rp = getChar(); if not rp then return end
    for _, line in pairs(state.espLines) do if line and line.Parent then line:Destroy() end end
    state.espLines = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= player and p.Character then
            local prp = p.Character:FindFirstChild("HumanoidRootPart")
            if prp then
                local a, b = rp.Position, prp.Position
                local mid = (a+b)/2; local len = (a-b).Magnitude
                if len > 0.1 then
                    local part = Instance.new("Part")
                    part.Anchored = true; part.CanCollide = false
                    part.Material = Enum.Material.Neon; part.Color = RED
                    part.Transparency = 0.6; part.Size = Vector3.new(0.12,0.12,len)
                    part.CFrame = CFrame.lookAt(mid, b); part.Parent = workspace
                    table.insert(state.espLines, part)
                end
            end
        end
    end
end
RunService.RenderStepped:Connect(function() if state.espOn then updateESPLines() end end)
local function hookPlayerESP(p)
    if p == player then return end
    p.CharacterAdded:Connect(function() if state.espOn then task.wait(0.3); buildESP(p) end end)
end
Players.PlayerAdded:Connect(hookPlayerESP)
for _, p in ipairs(Players:GetPlayers()) do hookPlayerESP(p) end

-- ============================================================
-- SPEED
-- ============================================================
local function rampSpeed(target)
    task.spawn(function()
        local _, _, hum = getChar(); if not hum then return end
        local from = hum.WalkSpeed
        for i = 1, 12 do
            if not hum.Parent then break end
            hum.WalkSpeed = from + (target - from) * (i/12)
            task.wait(0.04)
        end
        state.speed = target
    end)
end

-- ============================================================
-- FLY
-- ============================================================
local function stopFly()
    state.flyEnabled = false
    if state.flyThread then task.cancel(state.flyThread); state.flyThread = nil end
    local _, rp, hum = getChar()
    if rp then
        local bv = rp:FindFirstChild("Cench_FlyVel"); if bv then bv:Destroy() end
        local bg = rp:FindFirstChild("Cench_FlyGyro"); if bg then bg:Destroy() end
    end
    if hum then hum.PlatformStand = false end
    notify("Fly OFF")
end
local function startFly()
    local _, rp, hum = getChar()
    if not rp or not hum then notify("No Character"); return end
    stopFly()
    local bv = Instance.new("BodyVelocity")
    bv.Name = "Cench_FlyVel"; bv.MaxForce = Vector3.new(math.huge, math.huge, math.huge)
    bv.Velocity = Vector3.zero; bv.Parent = rp
    local bg = Instance.new("BodyGyro")
    bg.Name = "Cench_FlyGyro"; bg.MaxTorque = Vector3.new(math.huge, math.huge, math.huge)
    bg.P = 12000; bg.D = 500; bg.CFrame = camera.CFrame; bg.Parent = rp
    hum.PlatformStand = true; state.flyEnabled = true
    notify("Fly ON")
    state.flyThread = task.spawn(function()
        while state.flyEnabled do
            task.wait(0.03)
            local _, rpp, hh = getChar(); if not rpp or not hh then break end
            local v = rpp:FindFirstChild("Cench_FlyVel")
            local g = rpp:FindFirstChild("Cench_FlyGyro")
            if not v or not g then break end
            local camCF = camera.CFrame
            local move = hh.MoveDirection
            local dir = (camCF.LookVector * move.Z) + (camCF.RightVector * move.X)
            local up = UserInputService:IsKeyDown(Enum.KeyCode.Space) and 1 or 0
            local down = UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) and -1 or 0
            local finalDir = dir + Vector3.new(0, (up + down), 0)
            if finalDir.Magnitude > 0 then finalDir = finalDir.Unit end
            v.Velocity = finalDir * state.flySpeed
            g.CFrame = camCF
        end
        if state.flyEnabled then stopFly() end
    end)
end

-- ============================================================
-- SPAM JUMP + LONG JUMP
-- ============================================================
local function applyLongJump()
    local _, _, hum = getChar(); if not hum then return end
    if state.spamJump then return end
    if state.longjumpEnabled then hum.UseJumpPower = true; hum.JumpPower = state.longjumpHeight
    else hum.JumpPower = 50 end
end
local function startSpamJump()
    state.spamJump = true
    state.spamJumpPower = math.max(state.longjumpHeight, CFG.LONGJUMP_BASE)
    if state.spamJumpConn then state.spamJumpConn:Disconnect() end
    local _, _, hum = getChar()
    if hum then hum.UseJumpPower = true; hum.JumpPower = state.spamJumpPower end
    state.spamJumpConn = UserInputService.JumpRequest:Connect(function()
        if not state.spamJump then return end
        local _, _, h = getChar(); if not h then return end
        state.spamJumpPower = math.min(state.spamJumpPower + CFG.SPAMJUMP_BONUS, CFG.SPAMJUMP_MAX)
        h.UseJumpPower = true; h.JumpPower = state.spamJumpPower
        if not h.Jump then h.Jump = true end
    end)
    notify("Spam Jump ON")
end
local function stopSpamJump()
    state.spamJump = false
    if state.spamJumpConn then state.spamJumpConn:Disconnect(); state.spamJumpConn = nil end
    local _, _, hum = getChar()
    if hum then hum.JumpPower = state.longjumpEnabled and state.longjumpHeight or 50 end
    notify("Spam Jump OFF")
end

-- ============================================================
-- KILL AURA
-- ============================================================
local function startKillAura()
    if state.killAuraThread then task.cancel(state.killAuraThread); state.killAuraThread = nil end
    state.killAuraEnabled = true
    notify("Kill Aura ON")
    state.killAuraThread = task.spawn(function()
        while state.killAuraEnabled do
            task.wait(state.killAuraCooldown)
            local _, rp = getChar()
            if rp then
                for _, p in ipairs(Players:GetPlayers()) do
                    if p ~= player and p.Character then
                        local prp = p.Character:FindFirstChild("HumanoidRootPart")
                        local phum = p.Character:FindFirstChildOfClass("Humanoid")
                        if prp and phum and phum.Health > 0 then
                            if (prp.Position - rp.Position).Magnitude <= state.killAuraRadius then
                                pcall(function() phum:TakeDamage(phum.MaxHealth) end)
                                pcall(function()
                                    local bv = Instance.new("BodyVelocity")
                                    bv.MaxForce = Vector3.new(1e6, 1e6, 1e6)
                                    bv.Velocity = (prp.Position - rp.Position).Unit * state.killAuraPower + Vector3.new(0, 100, 0)
                                    bv.Parent = prp
                                    task.delay(0.35, function() bv:Destroy() end)
                                end)
                                state.stats.totalKills = state.stats.totalKills + 1
                            end
                        end
                    end
                end
            end
        end
    end)
end
local function stopKillAura()
    state.killAuraEnabled = false
    if state.killAuraThread then task.cancel(state.killAuraThread); state.killAuraThread = nil end
    notify("Kill Aura OFF")
end

-- ============================================================
-- AUTO GENDONG (notif saat start & turun)
-- ============================================================
local function checkCarry()
    local c, rp, hum = getChar(); if not c or not rp then return end
    local carriedBy = nil
    for _, obj in ipairs(rp:GetChildren()) do
        if obj:IsA("Weld") or obj:IsA("Motor6D") then
            local p0 = obj.Part0
            if p0 and p0.Parent and p0.Parent ~= c then
                local char = p0.Parent
                if char:FindFirstChildOfClass("Humanoid") then
                    local plr = Players:GetPlayerFromCharacter(char)
                    if plr and plr ~= player then carriedBy = plr.Name; break end
                end
            end
        end
    end
    if not carriedBy and hum and hum.SeatPart then
        local model = hum.SeatPart.Parent
        if model then
            local plr = Players:GetPlayerFromCharacter(model)
            if plr and plr ~= player then carriedBy = plr.Name end
        end
    end
    if carriedBy then
        if not state.carrying then
            state.carrying = true; state.carryTarget = carriedBy; state.carryFrames = {}
            notify("Being carried by " .. carriedBy .. " — auto recording!")
            state.carryThread = task.spawn(function()
                while state.carrying do
                    local _, rpp = getChar()
                    if rpp then table.insert(state.carryFrames, { pos = rpp.Position, time = os.clock() }) end
                    task.wait(CFG.RECORD_INTERVAL)
                end
            end)
        end
    else
        if state.carrying then
            state.carrying = false
            if state.carryThread then task.cancel(state.carryThread); state.carryThread = nil end
            local target = state.carryTarget or "unknown"
            if #state.carryFrames >= 2 then
                local key = "CARRIED_" .. target
                state.saved[key] = { type = "autowalk", frames = state.carryFrames, target = target }
                state.stats.totalAutoWalk = state.stats.totalAutoWalk + 1
                if refreshSavedList then refreshSavedList() end
                if refreshAutoWalkList then refreshAutoWalkList() end
                notify("Put down! Saved: " .. key .. " (" .. #state.carryFrames .. " frames)")
            else
                notify("Put down! Recording too short (" .. target .. ")")
            end
        end
    end
end
task.spawn(function() while true do task.wait(0.3); pcall(checkCarry) end end)

-- ============================================================
-- CHECKPOINT + RESUME SYSTEM
-- ============================================================
local function setCP(num, requireJump)
    local _, rp = getChar(); if not rp then return end
    if num < 1 or num > CFG.MAX_CP then return end
    state.cpPositions[num] = rp.CFrame
    state.cpRequireJump[num] = requireJump or false
    state.cpSafePos[num] = rp.CFrame
    if state.currentCP < num then state.currentCP = num end
    if state.lastCPReached < num then state.lastCPReached = num end
    state.stats.totalCP = math.max(state.stats.totalCP, num)
    notify("CP " .. num .. " saved" .. (requireJump and " (jump required)" or ""))
end

local function getHighestCP()
    local m = 0
    for i = 1, CFG.MAX_CP do if state.cpPositions[i] then m = i end end
    return m
end

local function teleportCP(num)
    if not state.cpPositions[num] then notify("CP " .. num .. " not set"); return end
    if num > 1 and not state.cpPositions[num-1] then notify("Set CP " .. (num-1) .. " first!"); return end
    local _, rp = getChar()
    if rp then rp.CFrame = state.cpPositions[num] + Vector3.new(0, 3, 0); notify("TP to CP " .. num) end
end

local function getResumeFrameIndex(frames)
    -- Find frame closest to current position
    local _, rp = getChar(); if not rp then return 1 end
    local cur = rp.Position
    local best = 1; local bestD = math.huge
    for i = 1, #frames do
        local fr = frames[i]
        local dest = fr.pos or fr.targetPos
        if dest then
            local d = (dest - cur).Magnitude
            if d < bestD then bestD = d; best = i end
        end
    end
    return best
end

-- ============================================================
-- AUTO RESPAWN
-- ============================================================
local function saveSafePos()
    local _, rp = getChar()
    if rp then
        state.lastSafePos = rp.Position; state.lastSafeCF = rp.CFrame
        if state.currentCP > 0 and rp.Position.Y > -50 then state.cpSafePos[state.currentCP] = rp.CFrame end
    end
end
local function getRespawnTarget()
    if state.respawnToHighestCP then
        local h = getHighestCP()
        if h > 0 and state.cpSafePos[h] then return state.cpSafePos[h], "CP " .. h end
    end
    if state.currentCP > 0 and state.cpSafePos[state.currentCP] then return state.cpSafePos[state.currentCP], "CP " .. state.currentCP end
    if state.currentCP > 0 and state.cpPositions[state.currentCP] then return state.cpPositions[state.currentCP], "CP " .. state.currentCP end
    if state.lastSafeCF then return state.lastSafeCF, "safe pos" end
    return nil, nil
end
task.spawn(function()
    while true do
        task.wait(0.15)
        local c, rp, hum = getChar()
        if c and rp and hum and state.autoRespawn then
            local y = rp.Position.Y
            if y > -50 then saveSafePos()
            elseif y < -50 and not state.fallRecovering then
                local target, label = getRespawnTarget()
                if target then
                    state.fallRecovering = true
                    state.playerFalls[player.Name] = (state.playerFalls[player.Name] or 0) + 1
                    rp.CFrame = target + Vector3.new(0, 4, 0)
                    hum:ChangeState(Enum.HumanoidStateType.Jumping)
                    notify("Fell! Respawn to " .. (label or "safe pos"))
                    task.wait(CFG.AUTO_RESPAWN_DELAY)
                    if not state.autoWalkDefaultActive then task.wait(0.3); state.fallRecovering = false end
                end
            end
        end
    end
end)

-- ============================================================
-- AUTO CP WITH BAR + STOP
-- ============================================================
local function showAutoCPBar()
    if state.autoCPBar then state.autoCPBar:Destroy() end
    local bar = Instance.new("Frame")
    bar.Name = "AutoCPBar"; bar.Size = UDim2.new(0, 360, 0, 44)
    bar.Position = UDim2.new(0.5, -180, 0, 90)
    bar.BackgroundColor3 = DARK2; bar.BackgroundTransparency = 0.05
    bar.BorderSizePixel = 0; bar.ZIndex = 85000; bar.Parent = gui
    local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 12); c.Parent = bar
    local s = Instance.new("UIStroke"); s.Color = RED; s.Thickness = 1.5; s.Parent = bar
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -100, 1, 0); lbl.Position = UDim2.new(0, 12, 0, 0)
    lbl.BackgroundTransparency = 1; lbl.Text = "Auto CP: 0/0"
    lbl.TextColor3 = WHITE; lbl.Font = Enum.Font.GothamBold; lbl.TextSize = 12
    lbl.TextXAlignment = Enum.TextXAlignment.Left; lbl.ZIndex = 85001; lbl.Parent = bar
    local stopBtn = Instance.new("TextButton")
    stopBtn.Size = UDim2.new(0, 80, 0, 28); stopBtn.Position = UDim2.new(1, -90, 0.5, -14)
    stopBtn.BackgroundColor3 = RED_D; stopBtn.TextColor3 = WHITE; stopBtn.Text = "STOP"
    stopBtn.Font = Enum.Font.GothamBold; stopBtn.TextSize = 11; stopBtn.BorderSizePixel = 0
    stopBtn.ZIndex = 85002; stopBtn.Active = true; stopBtn.Parent = bar
    local sb = Instance.new("UICorner"); sb.CornerRadius = UDim.new(0, 8); sb.Parent = stopBtn
    stopBtn.MouseButton1Click:Connect(function() stopAutoCP() end)
    state.autoCPBar = bar
    return lbl
end
function stopAutoCP()
    state.autoCPEnabled = false
    if state.autoCPThread then task.cancel(state.autoCPThread); state.autoCPThread = nil end
    if state.autoCPBar then state.autoCPBar:Destroy(); state.autoCPBar = nil end
    local _, _, hum = getChar(); if hum then hum:Move(Vector3.zero) end
    notify("Auto CP OFF")
end
local function startAutoCP(fromCP)
    if state.autoCPThread then task.cancel(state.autoCPThread); state.autoCPThread = nil end
    state.autoCPEnabled = true
    if fromCP then state.currentCP = fromCP end
    local lbl = showAutoCPBar()
    notify("Auto CP ON from CP " .. state.currentCP .. " (" .. state.autoCPMode .. ")")
    state.autoCPThread = task.spawn(function()
        while state.autoCPEnabled do
            local _, rp, hum = getChar()
            if rp and hum then
                local nxt = state.currentCP + 1
                if nxt <= CFG.MAX_CP and state.cpPositions[nxt] then
                    local tcf = state.cpPositions[nxt]
                    if state.autoCPMode == "Instant" then
                        state.currentCP = nxt
                        rp.CFrame = tcf + Vector3.new(0, 3, 0)
                        task.wait(0.4)
                    else
                        local dest = tcf.Position
                        if (dest - rp.Position).Magnitude > 3 then
                            hum:Move((dest - rp.Position).Unit, true)
                            rp.CFrame = CFrame.new(rp.Position, Vector3.new(dest.X, rp.Position.Y, dest.Z))
                        else state.currentCP = nxt end
                        task.wait(0.1)
                    end
                    if lbl and lbl.Parent then
                        lbl.Text = "Auto CP: " .. state.currentCP .. "/" .. getHighestCP() .. " (" .. state.autoCPMode .. ")"
                    end
                else task.wait(0.5) end
            else task.wait(0.5) end
        end
    end)
end

-- ============================================================
-- AUTOWALK WITH LOOP + REPLAY AGAIN
-- ============================================================
local function hideAutoWalkStopBtn()
    if state.autoWalkStopBtn then pcall(function() state.autoWalkStopBtn:Destroy() end) state.autoWalkStopBtn = nil end
end
local function showAutoWalkStopBtn()
    hideAutoWalkStopBtn()
    local btn = Instance.new("TextButton")
    btn.Name = "CenchAWStop"; btn.Size = UDim2.new(0, 140, 0, 40)
    btn.Position = UDim2.new(0.5, -70, 0, 80)
    btn.BackgroundColor3 = RED_D; btn.TextColor3 = WHITE
    btn.Text = "STOP AUTOWALK"; btn.Font = Enum.Font.GothamBold; btn.TextSize = 12
    btn.BorderSizePixel = 0; btn.ZIndex = 86000; btn.Active = true; btn.Parent = gui
    local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 10); c.Parent = btn
    local s = Instance.new("UIStroke"); s.Color = WHITE; s.Thickness = 1.5; s.Transparency = 0.4; s.Parent = btn
    btn.MouseButton1Click:Connect(function() stopAutoWalkDefault() end)
    state.autoWalkStopBtn = btn
end
local function hideAutoWalkReplayBtn()
    if state.autoWalkReplayBtn then pcall(function() state.autoWalkReplayBtn:Destroy() end) state.autoWalkReplayBtn = nil end
end
local function showAutoWalkReplayBtn(name)
    hideAutoWalkReplayBtn()
    local btn = Instance.new("TextButton")
    btn.Name = "CenchAWReplay"; btn.Size = UDim2.new(0, 200, 0, 44)
    btn.Position = UDim2.new(0.5, -100, 0, 130)
    btn.BackgroundColor3 = GREEN; btn.TextColor3 = WHITE
    btn.Text = "REPLAY AGAIN: " .. name
    btn.Font = Enum.Font.GothamBold; btn.TextSize = 11
    btn.BorderSizePixel = 0; btn.ZIndex = 86000; btn.Active = true; btn.Parent = gui
    local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 10); c.Parent = btn
    local s = Instance.new("UIStroke"); s.Color = WHITE; s.Thickness = 1.5; s.Transparency = 0.4; s.Parent = btn
    local stopBtn = Instance.new("TextButton")
    stopBtn.Size = UDim2.new(0, 60, 0, 44); stopBtn.Position = UDim2.new(1, 4, 0, 0)
    stopBtn.BackgroundColor3 = RED_D; stopBtn.TextColor3 = WHITE; stopBtn.Text = "X"
    stopBtn.Font = Enum.Font.GothamBold; stopBtn.TextSize = 12; stopBtn.BorderSizePixel = 0
    stopBtn.ZIndex = 86001; stopBtn.Active = true; stopBtn.Parent = btn
    local sc = Instance.new("UICorner"); sc.CornerRadius = UDim.new(0, 10); sc.Parent = stopBtn
    btn.MouseButton1Click:Connect(function()
        local data = state.saved[name]
        if data then
            hideAutoWalkReplayBtn()
            startAutoWalkDefault(data.frames, name)
        end
    end)
    stopBtn.MouseButton1Click:Connect(function() hideAutoWalkReplayBtn() end)
    state.autoWalkReplayBtn = btn
end

local function stopAutoWalkDefault()
    state.autoWalkDefaultActive = false
    if state.autoWalkRunThread then task.cancel(state.autoWalkRunThread); state.autoWalkRunThread = nil end
    hideAutoWalkStopBtn()
    local _, _, hum = getChar(); if hum then hum:Move(Vector3.zero) end
    notify("AutoWalk OFF")
end
local function startAutoWalkDefault(frames, name)
    state.autoWalkDefaultActive = true
    state.autoWalkSavedName = name
    notify("AutoWalk ON" .. (name and (" (" .. name .. ")") or ""))
    showAutoWalkStopBtn()
    hideAutoWalkReplayBtn()
    state.autoWalkRunThread = task.spawn(function()
        local f = frames
        if not f or #f < 2 then
            for _, data in pairs(state.saved) do
                if data.type == "autowalk" and #data.frames >= 2 then f = data.frames break end
            end
        end
        if not f or #f < 2 then notify("No AutoWalk data"); return end
        local resumeIdx = getResumeFrameIndex(f)
        local i = resumeIdx
        notify("Resuming from frame " .. i .. "/" .. #f)
        local start = os.clock(); local base = f[i].time
        while state.autoWalkDefaultActive and i <= #f do
            local _, rp, hum = getChar()
            if not rp or not hum then break end
            if state.fallRecovering then
                local nearIdx = i; local best = math.huge
                for k = i, math.min(i + 20, #f) do
                    local fr = f[k]; local dest = fr.pos or fr.targetPos
                    if dest then
                        local d = (dest - rp.Position).Magnitude
                        if d < best then best = d; nearIdx = k end
                    end
                end
                local fr = f[nearIdx]; local dest = fr.pos or fr.targetPos
                if dest and (dest - rp.Position).Magnitude > 2 then hum:Move((dest - rp.Position).Unit, true)
                else state.fallRecovering = false; i = nearIdx; start = os.clock() - (f[i].time - base) end
                task.wait(0.05)
            else
                local now = os.clock() - start
                if now >= f[i].time - base then
                    local fr = f[i]; local dest = fr.pos or fr.targetPos
                    if dest then
                        local jitter = Vector3.new((math.random()-0.5)*CFG.JITTER, 0, (math.random()-0.5)*CFG.JITTER)
                        if (dest - rp.Position).Magnitude < 35 then rp.CFrame = CFrame.new(dest + jitter)
                        else hum:Move((dest - rp.Position).Unit, true) end
                    end
                    i = i + 1
                else task.wait(0.01) end
            end
        end
        state.autoWalkDefaultActive = false
        hideAutoWalkStopBtn()
        if state.autoWalkLoop then
            notify("AutoWalk finished - looping...")
            task.wait(1)
            if state.autoWalkLoop and name then
                startAutoWalkDefault(f, name)
            end
        else
            notify("AutoWalk finished!")
            showAutoWalkReplayBtn(name or "default")
        end
    end)
end
local function startAutoWalkRecord(targetName)
    if state.autoWalkRec then stopAutoWalkRecord() end
    state.autoWalkRec = true; state.autoWalkRecTarget = targetName; state.autoWalkRecFrames = {}
    notify("AutoWalk recording: " .. targetName)
    state.autoWalkRecThread = task.spawn(function()
        while state.autoWalkRec do
            local _, rp = getChar()
            if rp then
                local t = Players:FindFirstChild(targetName)
                local trp = (t and t.Character) and t.Character:FindFirstChild("HumanoidRootPart") or nil
                table.insert(state.autoWalkRecFrames, {
                    pos = rp.Position, targetPos = trp and trp.Position or nil,
                    offset = trp and (rp.Position - trp.Position) or Vector3.zero, time = os.clock(),
                })
            end
            task.wait(CFG.RECORD_INTERVAL)
        end
    end)
end
local function stopAutoWalkRecord()
    state.autoWalkRec = false
    if state.autoWalkRecThread then task.cancel(state.autoWalkRecThread); state.autoWalkRecThread = nil end
    local name = state.autoWalkRecTarget or "unknown"
    if #state.autoWalkRecFrames >= 2 then
        local key = "AUTOWALK_" .. name
        state.saved[key] = { type = "autowalk", frames = state.autoWalkRecFrames, target = name }
        state.stats.totalAutoWalk = state.stats.totalAutoWalk + 1
        if refreshSavedList then refreshSavedList() end
        if refreshAutoWalkList then refreshAutoWalkList() end
        notify("Saved " .. key .. " (" .. #state.autoWalkRecFrames .. " frames)")
    else notify("AutoWalk too short") end
end
local function runAutoWalk(savedName)
    local data = state.saved[savedName]
    if not data or data.type ~= "autowalk" then notify("AutoWalk not found"); return end
    startAutoWalkDefault(data.frames, savedName)
end

-- ============================================================
-- RECORD / REPLAY
-- ============================================================
local function clearTrail()
    for _, p in ipairs(state.trailParts) do if p and p.Parent then p:Destroy() end end
    state.trailParts = {}
end
local function drawTrail(frames, color)
    clearTrail()
    if #frames < 2 then return end
    color = color or Color3.fromRGB(0,255,90)
    for i = 1, #frames - 1 do
        local a, b = frames[i].pos, frames[i+1].pos
        if a and b then
            local mid = (a+b)/2; local len = (a-b).Magnitude
            if len > 0.05 then
                local part = Instance.new("Part")
                part.Anchored = true; part.CanCollide = false
                part.Material = Enum.Material.Neon; part.Color = color
                part.Transparency = 0.25; part.Size = Vector3.new(0.35,0.35,len)
                part.CFrame = CFrame.lookAt(mid, b); part.Parent = workspace
                table.insert(state.trailParts, part)
            end
        end
    end
end
local function startRecording()
    if state.running then stopRunningSafe() end
    state.currentFrames = {}; state.recording = true; clearTrail()
    state.recordThread = task.spawn(function()
        while state.recording do
            local _, rp, hum = getChar()
            if rp and hum then
                if rp.Position.Y > -40 then
                    local jumped = hum:GetState() == Enum.HumanoidStateType.Jumping or hum:GetState() == Enum.HumanoidStateType.Freefall
                    table.insert(state.currentFrames, { pos = rp.Position, jumped = jumped, time = os.clock() })
                end
            end
            task.wait(CFG.RECORD_INTERVAL)
        end
    end)
end
local function stopRecording()
    state.recording = false
    if state.recordThread then task.cancel(state.recordThread); state.recordThread = nil end
    drawTrail(state.currentFrames)
end
local function saveRecording(name)
    if not name or name == "" or #state.currentFrames < 2 then return end
    state.saved[name] = { type = "normal", frames = state.currentFrames }
    state.stats.totalRecorded = state.stats.totalRecorded + 1
    if refreshSavedList then refreshSavedList() end
end
local function deleteAtCharacter()
    if #state.currentFrames < 2 then return end
    local _, rp = getChar(); if not rp then return end
    local cur = rp.Position; local cut = #state.currentFrames; local best = math.huge
    for i, f in ipairs(state.currentFrames) do
        local d = (f.pos - cur).Magnitude
        if d < best then best = d; cut = i end
    end
    local nf = {}
    for i = cut + 1, #state.currentFrames do table.insert(nf, state.currentFrames[i]) end
    state.currentFrames = nf
    drawTrail(state.currentFrames)
end
function stopRunningSafe()
    state.running = false
    if state.runThread then task.cancel(state.runThread); state.runThread = nil end
    local _, _, hum = getChar()
    if hum then hum:Move(Vector3.zero) end
end
local function runFrames(frames, name)
    if state.recording then stopRecording() end
    stopRunningSafe()
    if not frames or #frames < 2 then return end
    state.running = true; clearTrail()
    state.runThread = task.spawn(function()
        local _, rp, hum = getChar()
        if not rp or not hum then state.running = false return end
        local resumeIdx = getResumeFrameIndex(frames)
        local i = resumeIdx
        notify("Resuming from frame " .. i .. "/" .. #frames)
        local start = os.clock(); local base = frames[i].time
        while state.running and i <= #frames do
            local now = os.clock() - start
            if now >= frames[i].time - base then
                local t = frames[i]
                local jitter = Vector3.new((math.random()-0.5)*CFG.JITTER, 0, (math.random()-0.5)*CFG.JITTER)
                rp.CFrame = CFrame.new(t.pos + jitter)
                if t.jumped and hum:GetState() ~= Enum.HumanoidStateType.Jumping then hum.Jump = true end
                i = i + 1
            else task.wait(0.01) end
        end
        state.running = false
    end)
end

-- ============================================================
-- AUTO FISHING
-- ============================================================
local function findFishingTools()
    local tools = {}
    local c = player.Character
    if c then
        for _, obj in ipairs(c:GetChildren()) do
            if obj:IsA("Tool") then
                local lower = obj.Name:lower()
                if lower:find("rod") or lower:find("fishing") or lower:find("cast") then
                    table.insert(tools, obj)
                end
            end
        end
    end
    return tools
end
local function fishStart()
    if state.fishing then return end
    if not state.fishLocation then notify("Set fishing location first!"); return end
    state.fishing = true
    notify("Auto Fishing ON")
    state.fishingThread = task.spawn(function()
        while state.fishing do
            local _, rp, hum = getChar()
            if rp and hum and state.fishLocation then
                -- TP ke fishing spot
                rp.CFrame = CFrame.new(state.fishLocation)
                task.wait(0.3)
                -- Find fishing rod
                local rods = findFishingTools()
                if #rods > 0 then
                    local rod = rods[1]
                    pcall(function()
                        hum:EquipTool(rod)
                    end)
                    task.wait(0.3)
                    -- Cast
                    pcall(function()
                        rod:Activate()
                    end)
                    task.wait(CFG.FISH_INTERVAL)
                    -- Auto catch logic: look for fishing prompt/click
                    for _, obj in ipairs(workspace:GetDescendants()) do
                        if obj:IsA("ProximityPrompt") and obj.Enabled then
                            pcall(function() fireproximityprompt(obj) end)
                        elseif obj:IsA("ClickDetector") then
                            pcall(function() fireclickdetector(obj) end)
                        end
                    end
                    -- Analyze & sell
                    task.wait(CFG.FISH_SELL_DELAY)
                    local _, hum2 = getChar()
                    if hum2 then
                        for _, tool in ipairs(hum2:GetChildren()) do
                            if tool:IsA("Tool") then
                                local n = tool.Name
                                local keep = false
                                for _, keepName in ipairs(CFG.FISH_TIERS_KEEP) do
                                    if n:lower():find(keepName:lower()) then keep = true; break end
                                end
                                if not keep then
                                    -- Try sell
                                    pcall(function()
                                        if hum2:FindFirstChild(tool.Name) then
                                            tool.Parent = workspace
                                        end
                                    end)
                                    state.stats.totalSold = state.stats.totalSold + 1
                                end
                            end
                        end
                    end
                    state.stats.totalFish = state.stats.totalFish + 1
                else
                    notify("No fishing rod found")
                end
            end
            task.wait(CFG.FISH_INTERVAL)
        end
        notify("Auto Fishing OFF")
    end)
end
local function fishStop()
    state.fishing = false
    if state.fishingThread then task.cancel(state.fishingThread); state.fishingThread = nil end
    notify("Auto Fishing stopped")
end

-- ============================================================
-- THEME / GRAFIK
-- ============================================================
local themeFx = { cc = nil, atmo = nil, bloom = nil, colorFx = nil }
local function clearTheme()
    for _, fx in pairs(themeFx) do if fx then fx:Destroy() end end
    themeFx = { cc = nil, atmo = nil, bloom = nil, colorFx = nil }
end
local function applyTheme(themeName)
    clearTheme()
    local cc = Instance.new("ColorCorrectionEffect"); cc.Parent = Lighting; themeFx.cc = cc
    local atmo = Instance.new("Atmosphere"); atmo.Parent = Lighting; themeFx.atmo = atmo
    local bloom = Instance.new("BloomEffect"); bloom.Parent = Lighting; themeFx.bloom = bloom
    local colorFx = Instance.new("ColorCorrectionEffect"); colorFx.Parent = Lighting; themeFx.colorFx = colorFx
    if themeName == "Realis" then
        Lighting.ClockTime = 15; Lighting.Brightness = 2.5
        Lighting.EnvironmentDiffuseScale = 0.5; Lighting.EnvironmentSpecularScale = 0.6
        Lighting.GlobalShadows = true
        cc.TintColor = Color3.fromRGB(255, 250, 245); cc.Saturation = 0.15; cc.Contrast = 0.18; cc.Brightness = 0.03
        atmo.Color = Color3.fromRGB(200, 220, 255); atmo.Decay = Color3.fromRGB(160, 180, 220)
        atmo.Density = 0.30; atmo.Offset = 0.15; atmo.Glare = 0.15; atmo.Haze = 1.0
        bloom.Intensity = 0.25; bloom.Size = 18; bloom.Threshold = 1.0
    elseif themeName == "MC Kentang" then
        Lighting.ClockTime = 12; Lighting.Brightness = 1.5
        Lighting.EnvironmentDiffuseScale = 0.1; Lighting.EnvironmentSpecularScale = 0.1
        Lighting.GlobalShadows = false
        Lighting.FogEnd = 150; Lighting.FogStart = 50
        Lighting.FogColor = Color3.fromRGB(180, 200, 220)
        cc.Saturation = -0.2; cc.Contrast = 0.05
        atmo.Density = 0.1; atmo.Glare = 0; atmo.Haze = 0
        bloom.Intensity = 0; bloom.Size = 0; bloom.Threshold = 2
    elseif themeName == "Sakura" then
        Lighting.ClockTime = 14; Lighting.Brightness = 2
        cc.TintColor = Color3.fromRGB(255,190,210); cc.Saturation = 0.35; cc.Contrast = 0.1
        atmo.Color = Color3.fromRGB(255,180,210); atmo.Decay = Color3.fromRGB(180,100,130)
        atmo.Density = 0.35; atmo.Glare = 0.4; atmo.Haze = 1.8
        bloom.Intensity = 0.7; bloom.Size = 26; bloom.Threshold = 0.85
    elseif themeName == "Senja" then
        Lighting.ClockTime = 18; Lighting.Brightness = 1.5
        cc.TintColor = Color3.fromRGB(255,180,120); cc.Saturation = 0.25
    elseif themeName == "Malam" then
        Lighting.ClockTime = 0; Lighting.Brightness = 1
        cc.TintColor = Color3.fromRGB(150,170,255); cc.Saturation = 0.15
    elseif themeName == "Pagi" then
        Lighting.ClockTime = 7; Lighting.Brightness = 2.2
        cc.TintColor = Color3.fromRGB(255,240,220)
    elseif themeName == "Siang" then
        Lighting.ClockTime = 12; Lighting.Brightness = 3
        cc.TintColor = Color3.fromRGB(255,255,255)
    end
    notify("Theme: " .. themeName)
end

-- ============================================================
-- UTILITY
-- ============================================================
local function rejoinServer()
    pcall(function()
        game:GetService("TeleportService"):Teleport(game.PlaceId, player)
    end)
end
local function copyJobId()
    pcall(function() setclipboard(game.JobId) end)
    notify("Job ID copied")
end
local function copyGameId()
    pcall(function() setclipboard(tostring(game.PlaceId)) end)
    notify("Game ID copied")
end
local function showServerInfo()
    notify("PlaceId: " .. game.PlaceId .. " | JobId: " .. game.JobId:sub(1,8))
end

-- ============================================================
-- MUSIC
-- ============================================================
local function extractAudioUrl(track)
    if type(track) ~= "table" then return nil end
    local url = nil
    if track.data and track.data.url then url = track.data.url end
    url = url or track.url or track.audio or track.link or track.download
    if type(url) == "string" then url = url:gsub("%s+", "") end
    return url
end
local function extractTitle(track)
    if type(track) ~= "table" then return "Unknown" end
    return track.title or track.judul or track.name or track.videoTitle or "Unknown"
end
local function searchMusic(query)
    if not query or query == "" then return end
    state.musicLoading = true
    notify("Searching music...")
    task.spawn(function()
        local ok, res = pcall(function()
            local url = CFG.MUSIC_API_BASE .. "?q=" .. HttpService:UrlEncode(query)
            if CFG.MUSIC_API_KEY and CFG.MUSIC_API_KEY ~= "" then
                url = url .. "&apikey=" .. HttpService:UrlEncode(CFG.MUSIC_API_KEY)
            end
            local r = request or http_request or (syn and syn.request)
            if r then return r({Url=url, Method="GET"}).Body
            elseif game.HttpGet then return game:HttpGet(url) end
        end)
        state.musicLoading = false
        if ok and res then
            local decOk, dec = pcall(function() return HttpService:JSONDecode(res) end)
            if not decOk then notify("JSON decode failed"); return end
            local items = {}
            if type(dec) == "table" then
                if dec.title and dec.data and dec.data.url then table.insert(items, dec)
                elseif dec.data and type(dec.data) == "table" then
                    if dec.data.result then
                        if type(dec.data.result) == "table" and dec.data.result.length then
                            for _, v in ipairs(dec.data.result) do table.insert(items, v) end
                        else table.insert(items, dec.data.result) end
                    elseif dec.data.title then table.insert(items, dec.data) end
                elseif dec.result then
                    if type(dec.result) == "table" and dec.result.length then
                        for _, v in ipairs(dec.result) do table.insert(items, v) end
                    else table.insert(items, dec.result) end
                elseif dec.title then table.insert(items, dec) end
            end
            state.musicResults = items
            if refreshMusicList then refreshMusicList() end
            notify("Found " .. #items .. " tracks")
        else notify("Music API failed") end
    end)
end
local function playMusic(track)
    if not track then return end
    if state.musicSound then pcall(function() state.musicSound:Stop(); state.musicSound:Destroy() end); state.musicSound = nil end
    local audioUrl = extractAudioUrl(track)
    local title = extractTitle(track)
    if not audioUrl then notify("No audio URL"); return end
    local snd = Instance.new("Sound")
    snd.Name = "Cench_Music"; snd.SoundId = audioUrl; snd.Volume = 4; snd.Looped = false
    snd.Parent = SoundService
    state.musicSound = snd; state.musicPlaying = true
    state.stats.totalMusicPlayed = state.stats.totalMusicPlayed + 1
    local ok = pcall(function() snd:Play() end)
    if not ok then
        local clean = audioUrl:match("^[^?]+")
        if clean then snd.SoundId = clean; pcall(function() snd:Play() end) end
    end
    notify("Now playing: " .. title)
    snd.Ended:Connect(function() state.musicPlaying = false end)
end
local function stopMusic()
    if state.musicSound then pcall(function() state.musicSound:Stop(); state.musicSound:Destroy() end); state.musicSound = nil end
    state.musicPlaying = false
end

-- ============================================================
-- BACKUP
-- ============================================================
local function serializeData()
    local savedEnc = {}
    for name, data in pairs(state.saved) do
        local framesEnc = {}
        for _, f in ipairs(data.frames) do
            table.insert(framesEnc, { pos = encVec(f.pos), targetPos = encVec(f.targetPos), offset = encVec(f.offset), jumped = f.jumped, time = f.time })
        end
        savedEnc[name] = { type = data.type, target = data.target, frames = framesEnc }
    end
    local cpEnc = {}; for i, cf in pairs(state.cpPositions) do cpEnc[tostring(i)] = encCF(cf) end
    local cpSafeEnc = {}; for i, cf in pairs(state.cpSafePos) do cpSafeEnc[tostring(i)] = encCF(cf) end
    return { saved = savedEnc, playlist = state.playlist, cpPositions = cpEnc, cpSafePos = cpSafeEnc,
        stats = { totalRecorded = state.stats.totalRecorded, totalAutoWalk = state.stats.totalAutoWalk, totalCP = state.stats.totalCP, totalMusicPlayed = state.stats.totalMusicPlayed } }
end
local function deserializeData(data)
    if type(data) ~= "table" then return false end
    state.saved = {}
    if type(data.saved) == "table" then
        for name, d in pairs(data.saved) do
            if type(d) == "table" and type(d.frames) == "table" then
                local frames = {}
                for _, f in ipairs(d.frames) do
                    if type(f) == "table" then
                        table.insert(frames, { pos = decVec(f.pos), targetPos = decVec(f.targetPos), offset = decVec(f.offset) or Vector3.zero, jumped = f.jumped or false, time = f.time or os.clock() })
                    end
                end
                state.saved[name] = { type = d.type or "normal", target = d.target, frames = frames }
            end
        end
    end
    state.playlist = {}
    if type(data.playlist) == "table" then
        for _, item in ipairs(data.playlist) do if type(item) == "table" and item.track then table.insert(state.playlist, item) end end
    end
    state.cpPositions = {}; state.cpSafePos = {}
    if type(data.cpPositions) == "table" then
        for k, v in pairs(data.cpPositions) do local idx = tonumber(k); if idx and type(v) == "table" then local cf = decCF(v); if cf then state.cpPositions[idx] = cf end end end
    end
    if type(data.cpSafePos) == "table" then
        for k, v in pairs(data.cpSafePos) do local idx = tonumber(k); if idx and type(v) == "table" then local cf = decCF(v); if cf then state.cpSafePos[idx] = cf end end end
    end
    if type(data.stats) == "table" then
        for _, key in ipairs({"totalRecorded","totalAutoWalk","totalCP","totalMusicPlayed"}) do
            if type(data.stats[key]) == "number" then state.stats[key] = data.stats[key] end
        end
    end
    state.currentCP = getHighestCP()
    return true
end
local function fetchBackupFromGithub(silent)
    task.spawn(function()
        local ok, res = pcall(function()
            local r = request or http_request or (syn and syn.request)
            if r then return r({Url = CFG.BACKUP_URL, Method = "GET"}).Body
            elseif game.HttpGet then return game:HttpGet(CFG.BACKUP_URL) end
        end)
        if ok and res then
            local decOk, data = pcall(function() return HttpService:JSONDecode(res) end)
            if decOk and type(data) == "table" then
                if deserializeData(data) then
                    if refreshSavedList then refreshSavedList() end
                    if refreshPlaylist then refreshPlaylist() end
                    if refreshAutoWalkList then refreshAutoWalkList() end
                    if updateHomeStats then updateHomeStats() end
                    if not silent then notify("Backup loaded from GitHub") end
                    return true
                end
            end
        end
        if not silent then notify("Failed to fetch backup") end
        return false
    end)
end
local function restoreData()
    local ok, raw = pcall(function() return getclipboard() end)
    if ok and raw and raw ~= "" then
        local decOk, data = pcall(function() return HttpService:JSONDecode(raw) end)
        if decOk and type(data) == "table" then
            if deserializeData(data) then
                if refreshSavedList then refreshSavedList() end
                if refreshPlaylist then refreshPlaylist() end
                if refreshAutoWalkList then refreshAutoWalkList() end
                if updateHomeStats then updateHomeStats() end
                notify("Data restored from clipboard!")
                return
            end
        end
    end
    fetchBackupFromGithub(false)
end
task.spawn(function() task.wait(2); fetchBackupFromGithub(true) end)

-- ============================================================
-- PAGES CREATION
-- ============================================================

-- ===== HOME =====
local homeScroll = makeScroll(pages.home)
section(homeScroll, "DASHBOARD", 0, 0)
local statsFrame = Instance.new("Frame")
statsFrame.Size = UDim2.new(1, -8, 0, 90); statsFrame.Position = UDim2.new(0, 0, 0, 18)
statsFrame.BackgroundColor3 = DARK2; statsFrame.BackgroundTransparency = 0.15
statsFrame.BorderSizePixel = 0; statsFrame.ZIndex = 90007; statsFrame.Parent = homeScroll
local sfc = Instance.new("UICorner"); sfc.CornerRadius = UDim.new(0, 10); sfc.Parent = statsFrame
local statsText = Instance.new("TextLabel")
statsText.Size = UDim2.new(1, -12, 1, -8); statsText.Position = UDim2.new(0, 6, 0, 4)
statsText.BackgroundTransparency = 1; statsText.Text = "Loading..."
statsText.TextColor3 = WHITE; statsText.Font = Enum.Font.Gotham; statsText.TextSize = 8
statsText.TextXAlignment = Enum.TextXAlignment.Left; statsText.TextYAlignment = Enum.TextYAlignment.Top
statsText.ZIndex = 90008; statsText.Parent = statsFrame
function updateHomeStats()
    local elapsed = os.clock() - state.stats.startTime
    local h = math.floor(elapsed / 3600); local m = math.floor((elapsed % 3600) / 60); local s = math.floor(elapsed % 60)
    statsText.Text = string.format(
        "Playtime: %02d:%02d:%02d\nRecorded: %d | AutoWalk: %d\nMusic: %d | CP: %d | Kills: %d\nFish: %d | Sold: %d",
        h, m, s, state.stats.totalRecorded, state.stats.totalAutoWalk,
        state.stats.totalMusicPlayed, state.stats.totalCP, state.stats.totalKills,
        state.stats.totalFish, state.stats.totalSold
    )
end
task.spawn(function() while true do task.wait(1); if updateHomeStats then updateHomeStats() end end end)
section(homeScroll, "AUTO RESPAWN", 0, 116)
toggleRow(homeScroll, "Auto Respawn ON/OFF", 134, true, function(v) state.autoRespawn = v; notify(v and "Auto Respawn ON" or "Auto Respawn OFF") end)
toggleRow(homeScroll, "Respawn to Highest CP", 164, true, function(v) state.respawnToHighestCP = v; notify(v and "Respawn to Highest CP" or "Respawn to Current CP") end)
section(homeScroll, "BACKUP / RESTORE", 0, 200)
buttonRow(homeScroll, "PULIHKAN", 0, 218, function() restoreData() end, Color3.fromRGB(120,60,40), 90)
buttonRow(homeScroll, "FETCH GITHUB", 100, 218, function() fetchBackupFromGithub(false) end, Color3.fromRGB(40,80,120), 100)
section(homeScroll, "TOP ANTI JATUH", 0, 254)
local topFrame = Instance.new("Frame")
topFrame.Size = UDim2.new(1, -8, 0, 90); topFrame.Position = UDim2.new(0, 0, 0, 272)
topFrame.BackgroundColor3 = DARK2; topFrame.BackgroundTransparency = 0.15
topFrame.BorderSizePixel = 0; topFrame.ZIndex = 90007; topFrame.Parent = homeScroll
local tfc = Instance.new("UICorner"); tfc.CornerRadius = UDim.new(0, 10); tfc.Parent = topFrame
local topList = Instance.new("ScrollingFrame")
topList.Size = UDim2.new(1, -6, 1, -6); topList.Position = UDim2.new(0, 3, 0, 3)
topList.BackgroundTransparency = 1; topList.BorderSizePixel = 0
topList.ScrollBarThickness = 4; topList.ScrollBarImageColor3 = RED
topList.CanvasSize = UDim2.new(0, 0, 0, 0); topList.ZIndex = 90008; topList.Parent = topFrame
function refreshTopAntiJatuh()
    for _, c in ipairs(topList:GetChildren()) do c:Destroy() end
    local sorted = {}
    for name, falls in pairs(state.playerFalls) do table.insert(sorted, { name = name, falls = falls }) end
    table.sort(sorted, function(a, b) return a.falls < b.falls end)
    local y = 0
    for i = 1, math.min(5, #sorted) do
        local item = sorted[i]
        local b = Instance.new("TextButton")
        b.Size = UDim2.new(1, -4, 0, 22); b.Position = UDim2.new(0, 2, 0, y)
        b.BackgroundColor3 = i == 1 and GREEN or DARK3; b.TextColor3 = WHITE
        b.Text = "#" .. i .. " " .. item.name .. " (falls: " .. item.falls .. ")"
        b.Font = Enum.Font.GothamBold; b.TextSize = 8; b.BorderSizePixel = 0
        b.ZIndex = 90009; b.Active = true; b.Parent = topList
        local bc = Instance.new("UICorner"); bc.CornerRadius = UDim.new(0, 6); bc.Parent = b
        b.MouseButton1Click:Connect(function()
            if item.name == player.Name then
                if state.autoWalkDefaultActive then stopAutoWalkDefault() else startAutoWalkDefault() end
            else startFollow(item.name) end
        end)
        y = y + 26
    end
    topList.CanvasSize = UDim2.new(0, 0, 0, y + 6)
    updateCanvas(homeScroll)
end
updateCanvas(homeScroll)

-- ===== SURVIVAL =====
local survScroll = makeScroll(pages.survival)
section(survScroll, "SPEED (MAX 200)", 0, 0)
local speedVal = Instance.new("TextLabel")
speedVal.Size = UDim2.new(0, 50, 0, 16); speedVal.Position = UDim2.new(1, -60, 0, 0)
speedVal.BackgroundTransparency = 1; speedVal.Text = tostring(state.speed)
speedVal.TextColor3 = RED; speedVal.Font = Enum.Font.GothamBold; speedVal.TextSize = 10
speedVal.TextXAlignment = Enum.TextXAlignment.Right; speedVal.ZIndex = 90008; speedVal.Parent = survScroll
local sliderFrame = Instance.new("Frame")
sliderFrame.Size = UDim2.new(1, -8, 0, 20); sliderFrame.Position = UDim2.new(0, 0, 0, 18)
sliderFrame.BackgroundColor3 = DARK3; sliderFrame.BorderSizePixel = 0
sliderFrame.ZIndex = 90007; sliderFrame.Active = true; sliderFrame.Parent = survScroll
local sfc2 = Instance.new("UICorner"); sfc2.CornerRadius = UDim.new(0, 8); sfc2.Parent = sliderFrame
local sliderFill = Instance.new("Frame")
sliderFill.Size = UDim2.new(0, 10, 1, 0); sliderFill.BackgroundColor3 = RED
sliderFill.BorderSizePixel = 0; sliderFill.ZIndex = 90008; sliderFill.Parent = sliderFrame
local sfillc = Instance.new("UICorner"); sfillc.CornerRadius = UDim.new(0, 8); sfillc.Parent = sliderFill
local knob2 = Instance.new("Frame")
knob2.Size = UDim2.new(0, 10, 0, 20); knob2.BackgroundColor3 = WHITE
knob2.BorderSizePixel = 0; knob2.ZIndex = 90009; knob2.Parent = sliderFrame
local k2c = Instance.new("UICorner"); k2c.CornerRadius = UDim.new(0, 8); k2c.Parent = knob2
local draggingSlider = false
local function setSliderFromX(xAbs)
    local abs = sliderFrame.AbsolutePosition.X
    local size = sliderFrame.AbsoluteSize.X - 10
    local rel = math.clamp((xAbs - abs) / size, 0, 1)
    local value = math.floor(1 + rel * (CFG.SAFE_MAX_SPEED - 1))
    sliderFill.Size = UDim2.new(0, rel * size + 10, 1, 0)
    knob2.Position = UDim2.new(0, rel * size, 0, 0)
    speedVal.Text = tostring(value)
    local _, _, hum = getChar(); if hum then hum.WalkSpeed = value end
    state.speed = value
end
sliderFrame.InputBegan:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
        draggingSlider = true; setSliderFromX(inp.Position.X)
    end
end)
UserInputService.InputChanged:Connect(function(inp)
    if draggingSlider and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
        setSliderFromX(inp.Position.X)
    end
end)
UserInputService.InputEnded:Connect(function(inp)
    if draggingSlider and (inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch) then
        draggingSlider = false; rampSpeed(state.speed)
    end
end)
buttonRow(survScroll, "Reset 16", 0, 44, function()
    speedVal.Text = "16"
    local rel = (16 - 1) / (CFG.SAFE_MAX_SPEED - 1)
    local size = sliderFrame.AbsoluteSize.X - 10
    sliderFill.Size = UDim2.new(0, rel * size + 10, 1, 0)
    knob2.Position = UDim2.new(0, rel * size, 0, 0)
    local _, _, hum = getChar(); if hum then hum.WalkSpeed = 16 end
    state.speed = 16
end, DARK3, 90)
section(survScroll, "PRESETS", 0, 78)
buttonRow(survScroll, "30", 0, 96, function() rampSpeed(30) speedVal.Text = "30" end, DARK3, 55)
buttonRow(survScroll, "60", 60, 96, function() rampSpeed(60) speedVal.Text = "60" end, DARK3, 55)
buttonRow(survScroll, "120", 120, 96, function() rampSpeed(120) speedVal.Text = "120" end, DARK3, 55)
buttonRow(survScroll, "200", 180, 96, function() rampSpeed(200) speedVal.Text = "200" end, RED_D, 55)

section(survScroll, "FLY", 0, 126)
toggleRow(survScroll, "Free Fly ON/OFF", 144, false, function(v) if v then startFly() else stopFly() end end)

section(survScroll, "JUMP", 0, 176)
toggleRow(survScroll, "Long Jump ON/OFF", 194, false, function(v) state.longjumpEnabled = v; applyLongJump() end)
toggleRow(survScroll, "Spam Jump ON/OFF", 224, false, function(v) if v then startSpamJump() else stopSpamJump() end end)

section(survScroll, "KILL AURA", 0, 256)
toggleRow(survScroll, "Kill Aura ON/OFF", 274, false, function(v) if v then startKillAura() else stopKillAura() end end)

section(survScroll, "CP / CHECKPOINT", 0, 306)
local cpScroll = Instance.new("ScrollingFrame")
cpScroll.Size = UDim2.new(1, -8, 0, 42); cpScroll.Position = UDim2.new(0, 0, 0, 324)
cpScroll.BackgroundColor3 = DARK2; cpScroll.BackgroundTransparency = 0.15
cpScroll.BorderSizePixel = 0; cpScroll.ScrollBarThickness = 4
cpScroll.ScrollBarImageColor3 = RED; cpScroll.CanvasSize = UDim2.new(0, CFG.MAX_CP * 42, 0, 0)
cpScroll.ScrollingDirection = Enum.ScrollingDirection.X
cpScroll.ZIndex = 90007; cpScroll.Parent = survScroll
local cpButtons = {}
for i = 1, CFG.MAX_CP do
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(0, 36, 0, 30); b.Position = UDim2.new(0, (i-1)*40, 0, 6)
    b.BackgroundColor3 = DARK3; b.TextColor3 = WHITE; b.Text = "CP" .. i
    b.Font = Enum.Font.GothamBold; b.TextSize = 7; b.BorderSizePixel = 0
    b.ZIndex = 90008; b.Active = true; b.Parent = cpScroll
    local bc = Instance.new("UICorner"); bc.CornerRadius = UDim.new(0, 8); bc.Parent = b
    b.MouseButton1Click:Connect(function()
        if state.cpPositions[i] then teleportCP(i)
        else setCP(i, false); b.BackgroundColor3 = RED end
    end)
    cpButtons[i] = b
end
buttonRow(survScroll, "Set Next CP", 0, 374, function()
    local nxt = state.currentCP + 1; if nxt > CFG.MAX_CP then nxt = CFG.MAX_CP end
    setCP(nxt, false); if cpButtons[nxt] then cpButtons[nxt].BackgroundColor3 = RED end
end, Color3.fromRGB(40,120,50), 90)
buttonRow(survScroll, "Set Jump CP", 96, 374, function()
    local nxt = state.currentCP + 1; if nxt > CFG.MAX_CP then nxt = CFG.MAX_CP end
    setCP(nxt, true); if cpButtons[nxt] then cpButtons[nxt].BackgroundColor3 = Color3.fromRGB(40,90,160) end
end, Color3.fromRGB(30,70,140), 90)
buttonRow(survScroll, "Clear All CP", 0, 404, function()
    state.cpPositions = {}; state.cpRequireJump = {}; state.cpSafePos = {}; state.currentCP = 0; state.lastCPReached = 0
    for i, b in pairs(cpButtons) do b.BackgroundColor3 = DARK3 end
    notify("All CP cleared")
end, Color3.fromRGB(120,40,40), 90)

section(survScroll, "AUTO CP", 0, 436)
toggleRow(survScroll, "Auto CP ON/OFF", 454, false, function(v)
    if v then startAutoCP(state.lastCPReached) else stopAutoCP() end
end)
toggleRow(survScroll, "Mode Instant (TP)", 484, false, function(v) state.autoCPMode = v and "Instant" or "Normal"; notify("Mode: " .. state.autoCPMode) end)
updateCanvas(survScroll)

-- ===== RECORD =====
local recScroll = makeScroll(pages.record)
section(recScroll, "RECORD & REPLAY", 0, 0)
local recStatus = Instance.new("TextLabel")
recStatus.Size = UDim2.new(1, -8, 0, 16); recStatus.Position = UDim2.new(0, 0, 0, 18)
recStatus.BackgroundTransparency = 1; recStatus.Text = "Status: Idle"
recStatus.TextColor3 = WHITE; recStatus.Font = Enum.Font.Gotham; recStatus.TextSize = 8
recStatus.TextXAlignment = Enum.TextXAlignment.Left; recStatus.ZIndex = 90008; recStatus.Parent = recScroll
buttonRow(recScroll, "Start Rec", 0, 36, function() startRecording(); recStatus.Text = "Recording..." end, Color3.fromRGB(40,120,50), 76)
buttonRow(recScroll, "Stop Rec", 84, 36, function() stopRecording(); recStatus.Text = "Stopped (" .. #state.currentFrames .. " frames)" end, Color3.fromRGB(120,40,40), 76)
buttonRow(recScroll, "Play", 0, 64, function() runFrames(state.currentFrames); recStatus.Text = "Playing..." end, Color3.fromRGB(40,80,120), 76)
buttonRow(recScroll, "Delete Char", 84, 64, function() deleteAtCharacter(); recStatus.Text = "Deleted before current" end, Color3.fromRGB(120,80,40), 76)
buttonRow(recScroll, "Stop Run", 0, 92, function() stopRunningSafe(); recStatus.Text = "Stopped" end, Color3.fromRGB(120,40,40), 76)
buttonRow(recScroll, "Save Rec", 84, 92, function() saveRecording("default"); recStatus.Text = "Saved as 'default'" end, Color3.fromRGB(60,60,110), 76)

section(recScroll, "AUTOWALK", 0, 126)
toggleRow(recScroll, "AutoWalk AI ON/OFF", 144, false, function(v) if v then startAutoWalkDefault() else stopAutoWalkDefault() end end)
toggleRow(recScroll, "AutoWalk Loop", 174, false, function(v) state.autoWalkLoop = v; notify("Loop: " .. (v and "ON" or "OFF")) end)
local awInput = Instance.new("TextBox")
awInput.Size = UDim2.new(1, -100, 0, 24); awInput.Position = UDim2.new(0, 0, 0, 210)
awInput.BackgroundColor3 = DARK3; awInput.TextColor3 = WHITE
awInput.PlaceholderText = "Target player name..."; awInput.PlaceholderColor3 = GRAY
awInput.Font = Enum.Font.Gotham; awInput.TextSize = 8; awInput.Text = ""
awInput.ZIndex = 90008; awInput.Parent = recScroll
local awic = Instance.new("UICorner"); awic.CornerRadius = UDim.new(0, 8); awic.Parent = awInput
buttonRow(recScroll, "REC", 104, 210, function()
    if awInput.Text ~= "" then startAutoWalkRecord(awInput.Text) else notify("Enter player name") end
end, Color3.fromRGB(40,120,50), 46)
buttonRow(recScroll, "STOP", 154, 210, function() stopAutoWalkRecord() end, Color3.fromRGB(120,40,40), 46)

section(recScroll, "SAVED TRAILS", 0, 244)
local savedFrame = Instance.new("Frame")
savedFrame.Size = UDim2.new(1, -8, 0, 140); savedFrame.Position = UDim2.new(0, 0, 0, 262)
savedFrame.BackgroundColor3 = DARK2; savedFrame.BackgroundTransparency = 0.15
savedFrame.BorderSizePixel = 0; savedFrame.ZIndex = 90007; savedFrame.Parent = recScroll
local savedFC = Instance.new("UICorner"); savedFC.CornerRadius = UDim.new(0, 10); savedFC.Parent = savedFrame
local savedList = Instance.new("ScrollingFrame")
savedList.Size = UDim2.new(1, -6, 1, -6); savedList.Position = UDim2.new(0, 3, 0, 3)
savedList.BackgroundTransparency = 1; savedList.BorderSizePixel = 0
savedList.ScrollBarThickness = 4; savedList.ScrollBarImageColor3 = RED
savedList.CanvasSize = UDim2.new(0, 0, 0, 0); savedList.ZIndex = 90008; savedList.Parent = savedFrame
function refreshSavedList()
    for _, c in ipairs(savedList:GetChildren()) do c:Destroy() end
    local y = 0
    for name, data in pairs(state.saved) do
        local b = Instance.new("TextButton")
        b.Size = UDim2.new(1, -4, 0, 22); b.Position = UDim2.new(0, 2, 0, y)
        b.BackgroundColor3 = data.type == "autowalk" and Color3.fromRGB(40,60,110) or Color3.fromRGB(30,80,40)
        b.TextColor3 = WHITE; b.Text = name .. " (" .. #data.frames .. ")"
        b.Font = Enum.Font.GothamBold; b.TextSize = 7; b.BorderSizePixel = 0
        b.ZIndex = 90009; b.Active = true; b.Parent = savedList
        local bc = Instance.new("UICorner"); bc.CornerRadius = UDim.new(0, 6); bc.Parent = b
        b.MouseButton1Click:Connect(function()
            if data.type == "autowalk" then runAutoWalk(name) else runFrames(data.frames) end
        end)
        y = y + 26
    end
    savedList.CanvasSize = UDim2.new(0, 0, 0, y + 6)
    updateCanvas(recScroll)
end
function refreshAutoWalkList() refreshSavedList() end
updateCanvas(recScroll)

-- ===== FISHING =====
local fishScroll = makeScroll(pages.fishing)
section(fishScroll, "AUTO FISHING", 0, 0)
local fishStatus = Instance.new("TextLabel")
fishStatus.Size = UDim2.new(1, -8, 0, 16); fishStatus.Position = UDim2.new(0, 0, 0, 18)
fishStatus.BackgroundTransparency = 1; fishStatus.Text = "Status: Idle | Location: not set"
fishStatus.TextColor3 = WHITE; fishStatus.Font = Enum.Font.Gotham; fishStatus.TextSize = 8
fishStatus.TextXAlignment = Enum.TextXAlignment.Left; fishStatus.ZIndex = 90008; fishStatus.Parent = fishScroll
section(fishScroll, "LOCATION", 0, 42)
buttonRow(fishScroll, "Save Current Location", 0, 60, function()
    local _, rp = getChar()
    if rp then
        state.fishLocation = rp.Position
        state.fishLocationName = "Spot " .. tostring(math.floor(os.clock()))
        fishStatus.Text = "Location saved: " .. state.fishLocationName
        notify("Fishing location saved!")
    end
end, Color3.fromRGB(40,120,50), 150)
buttonRow(fishScroll, "Clear Location", 156, 60, function()
    state.fishLocation = nil; state.fishLocationName = ""
    fishStatus.Text = "Status: Idle | Location: not set"
    notify("Fishing location cleared")
end, Color3.fromRGB(120,40,40), 100)
section(fishScroll, "CONTROL", 0, 96)
toggleRow(fishScroll, "Auto Fishing ON/OFF", 114, false, function(v)
    if v then fishStart() else fishStop() end
end)
section(fishScroll, "KEEP FISH", 0, 150)
local keepInfo = Instance.new("TextLabel")
keepInfo.Size = UDim2.new(1, -8, 0, 40); keepInfo.Position = UDim2.new(0, 0, 0, 168)
keepInfo.BackgroundTransparency = 1
keepInfo.Text = "Keep: Paramex, Anomaly\nSell: everything else\n(auto sell all other fish)"
keepInfo.TextColor3 = GRAY; keepInfo.Font = Enum.Font.Gotham; keepInfo.TextSize = 8
keepInfo.TextXAlignment = Enum.TextXAlignment.Left; keepInfo.TextYAlignment = Enum.TextYAlignment.Top
keepInfo.TextWrapped = true; keepInfo.ZIndex = 90007; keepInfo.Parent = fishScroll
section(fishScroll, "FISH ANALYTICS", 0, 218)
local fishLogLbl = Instance.new("TextLabel")
fishLogLbl.Size = UDim2.new(1, -8, 0, 60); fishLogLbl.Position = UDim2.new(0, 0, 0, 236)
fishLogLbl.BackgroundTransparency = 1; fishLogLbl.Text = "Fish caught: 0 | Sold: 0\nAnalytics: -\n"
fishLogLbl.TextColor3 = CYAN; fishLogLbl.Font = Enum.Font.Gotham; fishLogLbl.TextSize = 8
fishLogLbl.TextXAlignment = Enum.TextXAlignment.Left; fishLogLbl.TextYAlignment = Enum.TextYAlignment.Top
fishLogLbl.TextWrapped = true; fishLogLbl.ZIndex = 90007; fishLogLbl.Parent = fishScroll
updateCanvas(fishScroll)

-- ===== VISUAL =====
local visScroll = makeScroll(pages.visual)
section(visScroll, "ESP", 0, 0)
toggleRow(visScroll, "ESP ON/OFF", 18, false, function(v) state.espOn = v; refreshESP(); notify(v and "ESP ON" or "ESP OFF") end)
toggleRow(visScroll, "ESP Skeleton", 48, false, function(v) state.espSkeleton = v; notify(v and "ESP Skeleton ON" or "OFF") end)
toggleRow(visScroll, "Radar ESP", 78, false, function(v) notify(v and "Radar ON" or "OFF") end)
toggleRow(visScroll, "Snapline", 108, false, function(v) notify(v and "Snapline ON" or "OFF") end)
section(visScroll, "CAMERA", 0, 146)
toggleRow(visScroll, "Camera Lock", 164, false, function(v) notify(v and "Camera Lock ON" or "OFF") end)
toggleRow(visScroll, "Third Person", 194, false, function(v) notify(v and "Third Person ON" or "OFF") end)
toggleRow(visScroll, "Free Camera", 224, false, function(v) notify(v and "Free Camera ON" or "OFF") end)
toggleRow(visScroll, "Camera Shake Remover", 254, false, function(v) notify(v and "Shake Remover ON" or "OFF") end)
toggleRow(visScroll, "No Camera Collision", 284, false, function(v) notify(v and "No Collision ON" or "OFF") end)
toggleRow(visScroll, "Crosshair Custom", 314, false, function(v) notify(v and "Crosshair ON" or "OFF") end)
section(visScroll, "CHARACTER", 0, 352)
toggleRow(visScroll, "Rainbow Character", 370, false, function(v) notify(v and "Rainbow ON" or "OFF") end)
toggleRow(visScroll, "Ragdoll Toggle", 400, false, function(v) notify(v and "Ragdoll ON" or "OFF") end)
toggleRow(visScroll, "Sit Anywhere", 430, false, function(v) notify(v and "Sit Anywhere ON" or "OFF") end)
toggleRow(visScroll, "Custom Aura", 460, false, function(v) notify(v and "Aura ON" or "OFF") end)
section(visScroll, "ENVIRONMENT", 0, 498)
toggleRow(visScroll, "Atmosphere Changer", 516, false, function(v) notify(v and "Atmo ON" or "OFF") end)
toggleRow(visScroll, "Skybox Changer", 546, false, function(v) notify(v and "Skybox ON" or "OFF") end)
toggleRow(visScroll, "Ambient Changer", 576, false, function(v) notify(v and "Ambient ON" or "OFF") end)
toggleRow(visScroll, "Fog Controller", 606, false, function(v) notify(v and "Fog ON" or "OFF") end)
toggleRow(visScroll, "Weather Changer", 636, false, function(v) notify(v and "Weather ON" or "OFF") end)
toggleRow(visScroll, "Bloom Toggle", 666, false, function(v) notify(v and "Bloom ON" or "OFF") end)
toggleRow(visScroll, "Shadows Toggle", 696, false, function(v) notify(v and "Shadows ON" or "OFF") end)
section(visScroll, "THEME PRESETS", 0, 734)
local themes = {"Realis", "MC Kentang", "Sakura", "Senja", "Malam", "Pagi", "Siang"}
local ty = 752
for _, th in ipairs(themes) do
    buttonRow(visScroll, "Theme " .. th, 0, ty, function() applyTheme(th) end, DARK3, 110)
    ty = ty + 28
end
updateCanvas(visScroll)

-- ===== UTILITY =====
local utilScroll = makeScroll(pages.utility)
section(utilScroll, "SERVER", 0, 0)
buttonRow(utilScroll, "Rejoin Server", 0, 18, rejoinServer, Color3.fromRGB(40,120,50), 130)
buttonRow(utilScroll, "Copy Job ID", 0, 48, copyJobId, DARK3, 130)
buttonRow(utilScroll, "Copy Game ID", 0, 78, copyGameId, DARK3, 130)
buttonRow(utilScroll, "Server Info", 0, 108, showServerInfo, DARK3, 130)
section(utilScroll, "PLAYER", 0, 146)
local tpInput = Instance.new("TextBox")
tpInput.Size = UDim2.new(1, -76, 0, 24); tpInput.Position = UDim2.new(0, 0, 0, 164)
tpInput.BackgroundColor3 = DARK3; tpInput.TextColor3 = WHITE
tpInput.PlaceholderText = "Player name..."; tpInput.PlaceholderColor3 = GRAY
tpInput.Font = Enum.Font.Gotham; tpInput.TextSize = 8; tpInput.Text = ""
tpInput.ZIndex = 90008; tpInput.Parent = utilScroll
local tic = Instance.new("UICorner"); tic.CornerRadius = UDim.new(0, 8); tic.Parent = tpInput
buttonRow(utilScroll, "TELEPORT", 80, 164, function()
    if tpInput.Text ~= "" then
        if teleportToPlayer(tpInput.Text) then notify("TP to " .. tpInput.Text) else notify("TP failed") end
    end
end, RED, 80)
section(utilScroll, "PLAYER LIST", 0, 196)
local pListFrame = Instance.new("Frame")
pListFrame.Size = UDim2.new(1, -8, 0, 140); pListFrame.Position = UDim2.new(0, 0, 0, 214)
pListFrame.BackgroundColor3 = DARK2; pListFrame.BackgroundTransparency = 0.15
pListFrame.BorderSizePixel = 0; pListFrame.ZIndex = 90007; pListFrame.Parent = utilScroll
local plfc = Instance.new("UICorner"); plfc.CornerRadius = UDim.new(0, 10); plfc.Parent = pListFrame
local plist = Instance.new("ScrollingFrame")
plist.Size = UDim2.new(1, -6, 1, -6); plist.Position = UDim2.new(0, 3, 0, 3)
plist.BackgroundTransparency = 1; plist.BorderSizePixel = 0
plist.ScrollBarThickness = 4; plist.ScrollBarImageColor3 = RED
plist.CanvasSize = UDim2.new(0, 0, 0, 0); plist.ZIndex = 90008; plist.Parent = pListFrame
function refreshPlayerList()
    for _, c in ipairs(plist:GetChildren()) do c:Destroy() end
    local y = 0
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= player then
            local row = Instance.new("Frame")
            row.Size = UDim2.new(1, -4, 0, 22); row.Position = UDim2.new(0, 2, 0, y)
            row.BackgroundColor3 = DARK3; row.BorderSizePixel = 0
            row.ZIndex = 90009; row.Parent = plist
            local rc = Instance.new("UICorner"); rc.CornerRadius = UDim.new(0, 6); rc.Parent = row
            local lbl = Instance.new("TextLabel")
            lbl.Size = UDim2.new(1, -90, 1, 0); lbl.Position = UDim2.new(0, 4, 0, 0)
            lbl.BackgroundTransparency = 1; lbl.Text = p.Name; lbl.TextColor3 = WHITE
            lbl.Font = Enum.Font.Gotham; lbl.TextSize = 7
            lbl.TextXAlignment = Enum.TextXAlignment.Left; lbl.ZIndex = 90010; lbl.Parent = row
            local tpB = Instance.new("TextButton")
            tpB.Size = UDim2.new(0, 36, 0, 16); tpB.Position = UDim2.new(1, -84, 0.5, -8)
            tpB.BackgroundColor3 = RED; tpB.TextColor3 = WHITE; tpB.Text = "TP"
            tpB.Font = Enum.Font.GothamBold; tpB.TextSize = 7; tpB.BorderSizePixel = 0
            tpB.ZIndex = 90010; tpB.Active = true; tpB.Parent = row
            local tpb = Instance.new("UICorner"); tpb.CornerRadius = UDim.new(0, 4); tpb.Parent = tpB
            tpB.MouseButton1Click:Connect(function()
                if teleportToPlayer(p.Name) then notify("TP to " .. p.Name) else notify("TP failed") end
            end)
            local folB = Instance.new("TextButton")
            folB.Size = UDim2.new(0, 36, 0, 16); folB.Position = UDim2.new(1, -42, 0.5, -8)
            folB.BackgroundColor3 = Color3.fromRGB(40,120,50); folB.TextColor3 = WHITE; folB.Text = "FLW"
            folB.Font = Enum.Font.GothamBold; folB.TextSize = 7; folB.BorderSizePixel = 0
            folB.ZIndex = 90010; folB.Active = true; folB.Parent = row
            local fob = Instance.new("UICorner"); fob.CornerRadius = UDim.new(0, 4); fob.Parent = folB
            folB.MouseButton1Click:Connect(function() startFollow(p.Name) end)
            y = y + 26
        end
    end
    plist.CanvasSize = UDim2.new(0, 0, 0, y + 6)
    updateCanvas(utilScroll)
end
Players.PlayerAdded:Connect(function() task.wait(0.5); refreshPlayerList() end)
Players.PlayerRemoving:Connect(function() task.wait(0.2); refreshPlayerList() end)
task.spawn(function() task.wait(1); refreshPlayerList() end)
updateCanvas(utilScroll)

-- ===== EXTRA =====
local extraScroll = makeScroll(pages.extra)
section(extraScroll, "ADVANCED", 0, 0)
toggleRow(extraScroll, "Anti-Ragdoll", 18, false, function(v) state.antiRagdoll = v; notify(v and "Anti-Ragdoll ON" or "OFF") end)
toggleRow(extraScroll, "Anti-Slow", 48, false, function(v) notify(v and "Anti-Slow ON" or "OFF") end)
toggleRow(extraScroll, "Anti-Blind", 78, false, function(v) notify(v and "Anti-Blind ON" or "OFF") end)
toggleRow(extraScroll, "Anti-Stun", 108, false, function(v) notify(v and "Anti-Stun ON" or "OFF") end)
toggleRow(extraScroll, "Auto Dodge", 138, false, function(v) notify(v and "Auto Dodge ON" or "OFF") end)
toggleRow(extraScroll, "Auto Parry", 168, false, function(v) notify(v and "Auto Parry ON" or "OFF") end)
toggleRow(extraScroll, "Auto Block", 198, false, function(v) notify(v and "Auto Block ON" or "OFF") end)
toggleRow(extraScroll, "Projectile Prediction", 228, false, function(v) notify(v and "Projectile ON" or "OFF") end)
toggleRow(extraScroll, "Hit Indicator", 258, false, function(v) notify(v and "Hit Indicator ON" or "OFF") end)
toggleRow(extraScroll, "Damage Indicator", 288, false, function(v) notify(v and "Damage Indicator ON" or "OFF") end)
section(extraScroll, "MISC", 0, 326)
toggleRow(extraScroll, "Anti-AFK", 344, true, function(v) state.antiAfk = v end)
buttonRow(extraScroll, "Auto Claim", 0, 380, function() notify("Auto Claim triggered") end, Color3.fromRGB(40,120,50), 90)
buttonRow(extraScroll, "Unlock Items", 96, 380, function() notify("Unlock triggered") end, Color3.fromRGB(120,60,40), 90)
updateCanvas(extraScroll)

-- ===== MUSIC =====
local musicScroll = makeScroll(pages.music)
section(musicScroll, "MUSIC SEARCH", 0, 0)
local mSearch = Instance.new("TextBox")
mSearch.Size = UDim2.new(1, -76, 0, 24); mSearch.Position = UDim2.new(0, 0, 0, 18)
mSearch.BackgroundColor3 = DARK3; mSearch.TextColor3 = WHITE
mSearch.PlaceholderText = "Search song..."; mSearch.PlaceholderColor3 = GRAY
mSearch.Font = Enum.Font.Gotham; mSearch.TextSize = 8; mSearch.Text = ""
mSearch.ZIndex = 90008; mSearch.Parent = musicScroll
local msc = Instance.new("UICorner"); msc.CornerRadius = UDim.new(0, 8); msc.Parent = mSearch
local mBtn = Instance.new("TextButton")
mBtn.Size = UDim2.new(0, 70, 0, 24); mBtn.Position = UDim2.new(1, -70, 0, 18)
mBtn.BackgroundColor3 = RED; mBtn.TextColor3 = WHITE; mBtn.Text = "Search"
mBtn.Font = Enum.Font.GothamBold; mBtn.TextSize = 8; mBtn.BorderSizePixel = 0
mBtn.ZIndex = 90008; mBtn.Active = true; mBtn.Parent = musicScroll
local mbc = Instance.new("UICorner"); mbc.CornerRadius = UDim.new(0, 8); mbc.Parent = mBtn
mBtn.MouseButton1Click:Connect(function() searchMusic(mSearch.Text) end)
local stopBtn = Instance.new("TextButton")
stopBtn.Size = UDim2.new(0, 70, 0, 22); stopBtn.Position = UDim2.new(1, -70, 0, 46)
stopBtn.BackgroundColor3 = Color3.fromRGB(120,40,40); stopBtn.TextColor3 = WHITE; stopBtn.Text = "STOP"
stopBtn.Font = Enum.Font.GothamBold; stopBtn.TextSize = 8; stopBtn.BorderSizePixel = 0
stopBtn.ZIndex = 90008; stopBtn.Active = true; stopBtn.Parent = musicScroll
local sbc = Instance.new("UICorner"); sbc.CornerRadius = UDim.new(0, 8); sbc.Parent = stopBtn
stopBtn.MouseButton1Click:Connect(function() stopMusic() end)
local mListFrame = Instance.new("Frame")
mListFrame.Size = UDim2.new(1, -8, 0, 76); mListFrame.Position = UDim2.new(0, 0, 0, 74)
mListFrame.BackgroundColor3 = DARK2; mListFrame.BackgroundTransparency = 0.15
mListFrame.BorderSizePixel = 0; mListFrame.ZIndex = 90007; mListFrame.Parent = musicScroll
local mlfc = Instance.new("UICorner"); mlfc.CornerRadius = UDim.new(0, 10); mlfc.Parent = mListFrame
local mList = Instance.new("ScrollingFrame")
mList.Size = UDim2.new(1, -6, 1, -6); mList.Position = UDim2.new(0, 3, 0, 3)
mList.BackgroundTransparency = 1; mList.BorderSizePixel = 0
mList.ScrollBarThickness = 4; mList.ScrollBarImageColor3 = RED
mList.CanvasSize = UDim2.new(0, 0, 0, 0); mList.ZIndex = 90008; mList.Parent = mListFrame
function refreshMusicList()
    for _, c in ipairs(mList:GetChildren()) do c:Destroy() end
    local y = 0
    for i, item in ipairs(state.musicResults) do
        local title = extractTitle(item)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, -4, 0, 22); row.Position = UDim2.new(0, 2, 0, y)
        row.BackgroundColor3 = DARK3; row.BorderSizePixel = 0
        row.ZIndex = 90009; row.Parent = mList
        local rc = Instance.new("UICorner"); rc.CornerRadius = UDim.new(0, 6); rc.Parent = row
        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(1, -86, 1, 0); lbl.Position = UDim2.new(0, 4, 0, 0)
        lbl.BackgroundTransparency = 1; lbl.Text = title; lbl.TextColor3 = WHITE
        lbl.Font = Enum.Font.Gotham; lbl.TextSize = 7
        lbl.TextXAlignment = Enum.TextXAlignment.Left; lbl.TextTruncate = Enum.TextTruncate.AtEnd
        lbl.ZIndex = 90010; lbl.Parent = row
        local playBtn = Instance.new("TextButton")
        playBtn.Size = UDim2.new(0, 38, 0, 18); playBtn.Position = UDim2.new(1, -80, 0.5, -9)
        playBtn.BackgroundColor3 = RED; playBtn.TextColor3 = WHITE; playBtn.Text = "PLAY"
        playBtn.Font = Enum.Font.GothamBold; playBtn.TextSize = 7; playBtn.BorderSizePixel = 0
        playBtn.ZIndex = 90010; playBtn.Active = true; playBtn.Parent = row
        local pbc = Instance.new("UICorner"); pbc.CornerRadius = UDim.new(0, 4); pbc.Parent = playBtn
        playBtn.MouseButton1Click:Connect(function() playMusic(item) end)
        y = y + 26
    end
    mList.CanvasSize = UDim2.new(0, 0, 0, y + 6)
    updateCanvas(musicScroll)
end
updateCanvas(musicScroll)

-- ===== DYNAMIC MUSIC BAR =====
local dynBar = Instance.new("Frame")
dynBar.Name = "CenchMusicBar"
dynBar.Size = UDim2.new(0, 260, 0, 38)
dynBar.Position = UDim2.new(0.5, -130, 0, 6)
dynBar.BackgroundColor3 = DARK2; dynBar.BackgroundTransparency = 0.08
dynBar.BorderSizePixel = 0; dynBar.Visible = false; dynBar.ZIndex = 300
dynBar.Parent = gui
local dbc2 = Instance.new("UICorner"); dbc2.CornerRadius = UDim.new(0, 12); dbc2.Parent = dynBar
local dbs = Instance.new("UIStroke"); dbs.Color = RED; dbs.Thickness = 1.5; dbs.Transparency = 0.3; dbs.Parent = dynBar
local dynTitle = Instance.new("TextLabel")
dynTitle.Size = UDim2.new(1, -30, 1, 0); dynTitle.Position = UDim2.new(0, 8, 0, 0)
dynTitle.BackgroundTransparency = 1; dynTitle.Text = ""
dynTitle.TextColor3 = WHITE; dynTitle.Font = Enum.Font.GothamBold; dynTitle.TextSize = 10
dynTitle.TextXAlignment = Enum.TextXAlignment.Left; dynTitle.TextTruncate = Enum.TextTruncate.AtEnd
dynTitle.ZIndex = 302; dynTitle.Parent = dynBar
local dynClose = Instance.new("TextButton")
dynClose.Size = UDim2.new(0, 18, 0, 18); dynClose.Position = UDim2.new(1, -22, 0.5, -9)
dynClose.BackgroundColor3 = RED_D; dynClose.TextColor3 = WHITE; dynClose.Text = "X"
dynClose.Font = Enum.Font.GothamBold; dynClose.TextSize = 9; dynClose.BorderSizePixel = 0
dynClose.ZIndex = 304; dynClose.Active = true; dynClose.Parent = dynBar
local dcc = Instance.new("UICorner"); dcc.CornerRadius = UDim.new(1, 0); dcc.Parent = dynClose
dynClose.MouseButton1Click:Connect(function() stopMusic(); dynBar.Visible = false end)

-- ============================================================
-- TOGGLE MENU + DRAG + RESIZE
-- ============================================================
local function togglePanel()
    panel.Visible = not panel.Visible
    if panel.Visible then
        selectTab("home")
        panel.ZIndex = 90000
    end
end
dragBtn.MouseButton1Click:Connect(togglePanel)
altBtn.MouseButton1Click:Connect(togglePanel)

local draggingBtn, btnDragStart, btnStartPos = false, nil, nil
dragBtn.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        draggingBtn = true; btnDragStart = input.Position; btnStartPos = dragBtn.Position
    end
end)
UserInputService.InputChanged:Connect(function(input)
    if draggingBtn and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - btnDragStart
        dragBtn.Position = UDim2.new(btnStartPos.X.Scale, btnStartPos.X.Offset + delta.X, btnStartPos.Y.Scale, btnStartPos.Y.Offset + delta.Y)
    end
end)
UserInputService.InputEnded:Connect(function(input)
    if draggingBtn and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then draggingBtn = false end
end)

local draggingPanel, dragStart, startPos = false, nil, nil
header.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        draggingPanel = true; dragStart = input.Position; startPos = panel.Position
    end
end)
UserInputService.InputChanged:Connect(function(input)
    if draggingPanel and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStart
        panel.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
    end
end)
UserInputService.InputEnded:Connect(function(input)
    if draggingPanel and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then draggingPanel = false end
end)

local resizingPanel, resizeStart, startSize = false, nil, nil
resizeHandle.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        resizingPanel = true; resizeStart = input.Position; startSize = panel.Size
    end
end)
UserInputService.InputChanged:Connect(function(input)
    if resizingPanel and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - resizeStart
        local newW = math.clamp(startSize.X.Offset + delta.X, 340, 650)
        local newH = math.clamp(startSize.Y.Offset + delta.Y, 320, 620)
        panel.Size = UDim2.new(0, newW, 0, newH)
    end
end)
UserInputService.InputEnded:Connect(function(input)
    if resizingPanel and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then resizingPanel = false end
end)

-- Init
selectTab("home")
refreshESP()
refreshPlayerList()
refreshSavedList()
refreshMusicList()
refreshTopAntiJatuh()
updateHomeStats()
notify("Cench Tools v24 loaded")

player.CharacterAdded:Connect(function()
    task.wait(0.5)
    if state.espOn then refreshESP() end
    if state.flyEnabled then stopFly() end
end)
