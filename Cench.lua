-- CenchTools v17.0 -- FIX TOTAL KLIK MENU (No Double Trigger)
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local VirtualUser = game:GetService("VirtualUser")
local HttpService = game:GetService("HttpService")
local SoundService = game:GetService("SoundService")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local CFG = {
    RECORD_INTERVAL = 0.05,
    BASE_SPEED = 16,
    SAFE_MAX_SPEED = 300,
    TP_COOLDOWN = 0.8,
    JITTER = 0.06,
    AUTO_RESPAWN_DELAY = 0.05,
    MUSIC_API_BASE = "https://api.nexadev.my.id/api/ytplay",
    MUSIC_API_KEY = "RS-P5IZ8$cR",
    FOLLOW_DISTANCE = 5,
    MAX_CP = 20,
    PANEL_W = 560,
    PANEL_H = 420,
    BG_URL = "https://raw.githubusercontent.com/VRSGFXWEB/sc-cench/refs/heads/main/bg.png",
    BACKUP_URL = "https://raw.githubusercontent.com/VRSGFXWEB/sc-cench/refs/heads/main/backup.json",
    DEFAULT_LONGJUMP = 50,
    DEFAULT_KILL_RADIUS = 35,
    DEFAULT_KILL_POWER = 200,
    DEFAULT_KILL_COOLDOWN = 0.25,
}

local state = {
    recording = false, running = false,
    currentFrames = {}, saved = {}, playlist = {},
    trailParts = {}, recordThread = nil, runThread = nil,
    antiAfk = true, espOn = false,
    espHighlights = {}, espLines = {},
    speed = CFG.BASE_SPEED, lastTp = 0, menuOpen = false,
    autoRespawn = true, followPlayer = nil, followEnabled = false,
    flyEnabled = false, flyThread = nil, flySpeed = 60,
    musicResults = {}, musicPlaying = false, musicSound = nil, musicLoading = false,
    autoWalkRec = false, autoWalkRecTarget = nil, autoWalkRecThread = nil,
    autoWalkRecFrames = {}, autoWalkRunThread = nil, autoWalkStopBtn = nil,
    autoWalkDefaultActive = false,
    cpPositions = {}, cpRequireJump = {}, cpSafePos = {},
    currentCP = 0, autoCPEnabled = false, autoCPThread = nil,
    autoCPMode = "Normal", autoCPBar = nil,
    lastSafePos = nil, lastSafeCF = nil, fallRecovering = false,
    respawnToHighestCP = true,
    playerFalls = {},
    killAuraEnabled = false, killAuraThread = nil,
    killAuraRadius = CFG.DEFAULT_KILL_RADIUS, killAuraPower = CFG.DEFAULT_KILL_POWER,
    killAuraCooldown = CFG.DEFAULT_KILL_COOLDOWN,
    longjumpHeight = CFG.DEFAULT_LONGJUMP, longjumpEnabled = false,
    carryingRecord = false, carryTarget = nil, carryThread = nil, carryFrames = {},
    stats = { startTime = os.clock(), totalRecorded = 0, totalAutoWalk = 0, totalCP = 0, totalMusicPlayed = 0, totalKills = 0 },
}

local RED    = Color3.fromRGB(220, 35, 45)
local RED2   = Color3.fromRGB(140, 20, 25)
local DARK   = Color3.fromRGB(12, 12, 16)
local DARK2  = Color3.fromRGB(20, 20, 26)
local DARK3  = Color3.fromRGB(34, 34, 42)
local WHITE  = Color3.fromRGB(245, 245, 250)
local GRAY   = Color3.fromRGB(150, 150, 165)

local function getChar()
    local c = player.Character
    if not c then return nil end
    return c, c:FindFirstChild("HumanoidRootPart"), c:FindFirstChildOfClass("Humanoid")
end

local function notify(text)
    pcall(function()
        local sg = player.PlayerGui:FindFirstChild("CenchNotify")
        if not sg then
            sg = Instance.new("ScreenGui")
            sg.Name = "CenchNotify"; sg.ResetOnSpawn = false
            sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
            sg.DisplayOrder = 2147483647
            sg.Parent = player:WaitForChild("PlayerGui")
        end
        local old = sg:FindFirstChild("Toast"); if old then old:Destroy() end
        local f = Instance.new("Frame")
        f.Name = "Toast"; f.Size = UDim2.new(0, 300, 0, 44)
        f.Position = UDim2.new(0.5, -150, 0, 20)
        f.BackgroundColor3 = DARK2; f.BackgroundTransparency = 0.08
        f.BorderSizePixel = 0; f.ZIndex = 800; f.Parent = sg
        local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 10); c.Parent = f
        local s = Instance.new("UIStroke"); s.Color = RED; s.Thickness = 1.5; s.Parent = f
        local l = Instance.new("TextLabel")
        l.Size = UDim2.new(1, -16, 1, 0); l.Position = UDim2.new(0, 8, 0, 0)
        l.BackgroundTransparency = 1; l.Text = text; l.TextColor3 = WHITE
        l.Font = Enum.Font.GothamBold; l.TextSize = 12; l.ZIndex = 801; l.Parent = f
        task.delay(2.5, function() if f and f.Parent then f:Destroy() end end)
    end)
end

-- FITUR DASAR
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

local function stopFly()
    state.flyEnabled = false
    if state.flyThread then task.cancel(state.flyThread); state.flyThread = nil end
    local _, rp, hum = getChar()
    if rp then
        local bv = rp:FindFirstChild("Cench_FlyVel"); if bv then bv:Destroy() end
        local bg = rp:FindFirstChild("Cench_FlyGyro"); if bg then bg:Destroy() end
    end
    if hum then hum.PlatformStand = false end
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

local function applyLongJump()
    local _, _, hum = getChar(); if not hum then return end
    if state.longjumpEnabled then hum.UseJumpPower = true; hum.JumpPower = state.longjumpHeight
    else hum.JumpPower = 50 end
end

local function startKillAura()
    if state.killAuraThread then task.cancel(state.killAuraThread); state.killAuraThread = nil end
    state.killAuraEnabled = true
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
                                    task.delay(0.3, function() bv:Destroy() end)
                                end)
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
end

local themeEffects = { cc = nil, atmo = nil, bloom = nil }
local function applyTheme(themeName)
    if themeEffects.cc then themeEffects.cc:Destroy() end
    if themeEffects.atmo then themeEffects.atmo:Destroy() end
    if themeEffects.bloom then themeEffects.bloom:Destroy() end
    local cc = Instance.new("ColorCorrectionEffect"); cc.Parent = Lighting; themeEffects.cc = cc
    local atmo = Instance.new("Atmosphere"); atmo.Parent = Lighting; themeEffects.atmo = atmo
    local bloom = Instance.new("BloomEffect"); bloom.Parent = Lighting; themeEffects.bloom = bloom
    if themeName == "Sakura" then
        Lighting.ClockTime = 14; Lighting.Brightness = 2
        cc.TintColor = Color3.fromRGB(255,190,210); cc.Saturation = 0.35
        atmo.Color = Color3.fromRGB(255,180,210); atmo.Decay = Color3.fromRGB(180,100,130)
        atmo.Density = 0.35; atmo.Glare = 0.4; atmo.Haze = 1.8
        bloom.Intensity = 0.7; bloom.Size = 26; bloom.Threshold = 0.85
    elseif themeName == "Senja" then
        Lighting.ClockTime = 18; Lighting.Brightness = 1.5
        cc.TintColor = Color3.fromRGB(255,180,120)
    elseif themeName == "Malam" then
        Lighting.ClockTime = 0; Lighting.Brightness = 1
        cc.TintColor = Color3.fromRGB(150,170,255)
    elseif themeName == "Pagi" then
        Lighting.ClockTime = 7; Lighting.Brightness = 2.2
        cc.TintColor = Color3.fromRGB(255,240,220)
    elseif themeName == "Siang" then
        Lighting.ClockTime = 12; Lighting.Brightness = 3
        cc.TintColor = Color3.fromRGB(255,255,255)
    end
    notify("Tema: " .. themeName)
end

-- ================= GUI (NO DOUBLE TRIGGER!) =================
local gui = Instance.new("ScreenGui")
gui.Name = "CenchTools"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = false
gui.DisplayOrder = 2147483647
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")

-- Panel Utama (dibuat duluan biar referensinya aman)
local panel = Instance.new("Frame")
panel.Name = "MainPanel"
panel.Size = UDim2.new(0, CFG.PANEL_W, 0, CFG.PANEL_H)
panel.Position = UDim2.new(0.5, -CFG.PANEL_W/2, 0.5, -CFG.PANEL_H/2)
panel.BackgroundColor3 = DARK
panel.BackgroundTransparency = 0.05
panel.BorderSizePixel = 0
panel.Visible = false
panel.ZIndex = 99999
panel.Active = true
panel.Parent = gui
local pc = Instance.new("UICorner"); pc.CornerRadius = UDim.new(0, 14); pc.Parent = panel
local pstroke = Instance.new("UIStroke"); pstroke.Color = RED; pstroke.Thickness = 1.5; pstroke.Parent = panel

local bgFallback = Instance.new("Frame")
bgFallback.Size = UDim2.new(1, 0, 1, 0); bgFallback.BackgroundColor3 = Color3.fromRGB(25, 10, 12)
bgFallback.BackgroundTransparency = 0.1; bgFallback.BorderSizePixel = 0; bgFallback.ZIndex = 100000; bgFallback.Active = false
bgFallback.Parent = panel
local bfc = Instance.new("UICorner"); bfc.CornerRadius = UDim.new(0, 14); bfc.Parent = bgFallback

local bgImg = Instance.new("ImageLabel")
bgImg.Size = UDim2.new(1, 0, 1, 0); bgImg.BackgroundTransparency = 1
bgImg.Image = CFG.BG_URL; bgImg.ScaleType = Enum.ScaleType.Crop
bgImg.ImageTransparency = 0.25; bgImg.ZIndex = 100001; bgImg.Active = false
bgImg.Parent = panel
local bgc = Instance.new("UICorner"); bgc.CornerRadius = UDim.new(0, 14); bgc.Parent = bgImg

-- Tombol Buka Menu (Kiri Atas - Bebas dari Ikon Roblox)
local vBtn = Instance.new("TextButton")
vBtn.Name = "OpenButton"
vBtn.Size = UDim2.new(0, 64, 0, 64)
vBtn.Position = UDim2.new(0, 18, 0, 110)
vBtn.BackgroundColor3 = RED
vBtn.BackgroundTransparency = 0.05
vBtn.TextColor3 = WHITE; vBtn.Text = "C"
vBtn.Font = Enum.Font.GothamBlack; vBtn.TextSize = 26
vBtn.BorderSizePixel = 0
vBtn.ZIndex = 100002
vBtn.Active = true
vBtn.AutoButtonColor = true
vBtn.Parent = gui
local vc = Instance.new("UICorner"); vc.CornerRadius = UDim.new(1, 0); vc.Parent = vBtn
local vstroke = Instance.new("UIStroke"); vstroke.Color = WHITE; vstroke.Thickness = 2; vstroke.Parent = vBtn

-- Tombol Cadangan Kanan Atas "MENU"
local altBtn = Instance.new("TextButton")
altBtn.Name = "AltMenuBtn"
altBtn.Size = UDim2.new(0, 80, 0, 38)
altBtn.Position = UDim2.new(1, -100, 0, 80)
altBtn.BackgroundColor3 = RED2
altBtn.BackgroundTransparency = 0.05
altBtn.TextColor3 = WHITE; altBtn.Text = "MENU"
altBtn.Font = Enum.Font.GothamBlack; altBtn.TextSize = 11
altBtn.BorderSizePixel = 0
altBtn.ZIndex = 100002
altBtn.Active = true
altBtn.AutoButtonColor = true
altBtn.Parent = gui
local abc = Instance.new("UICorner"); abc.CornerRadius = UDim.new(0, 8); abc.Parent = altBtn
local astroke = Instance.new("UIStroke"); astroke.Color = WHITE; astroke.Thickness = 1.5; astroke.Parent = altBtn

-- Header
local header = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 44); header.BackgroundColor3 = DARK2
header.BackgroundTransparency = 0.1; header.BorderSizePixel = 0
header.ZIndex = 100002; header.Active = true; header.Parent = panel
local hc = Instance.new("UICorner"); hc.CornerRadius = UDim.new(0, 14); hc.Parent = header

local title = Instance.new("TextLabel")
title.Size = UDim2.new(0, 150, 0, 20); title.Position = UDim2.new(0, 14, 0, 12)
title.BackgroundTransparency = 1; title.Text = "CenchTools v17"; title.TextColor3 = WHITE
title.Font = Enum.Font.GothamBold; title.TextSize = 14
title.TextXAlignment = Enum.TextXAlignment.Left; title.ZIndex = 100003; title.Parent = header

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0, 28, 0, 28); closeBtn.Position = UDim2.new(1, -34, 0.5, -14)
closeBtn.BackgroundColor3 = RED2; closeBtn.TextColor3 = WHITE; closeBtn.Text = "X"
closeBtn.Font = Enum.Font.GothamBold; closeBtn.TextSize = 12
closeBtn.BorderSizePixel = 0; closeBtn.ZIndex = 100003; closeBtn.Active = true; closeBtn.Parent = header
local cbc = Instance.new("UICorner"); cbc.CornerRadius = UDim.new(0, 6); cbc.Parent = closeBtn
closeBtn.MouseButton1Click:Connect(function() panel.Visible = false end)

-- SIDEBAR & KATEGORI
local sidebar = Instance.new("Frame")
sidebar.Size = UDim2.new(0, 120, 1, -44); sidebar.Position = UDim2.new(0, 0, 0, 44)
sidebar.BackgroundColor3 = DARK2; sidebar.BackgroundTransparency = 0.15
sidebar.BorderSizePixel = 0; sidebar.ZIndex = 100002; sidebar.Parent = panel

local categories = {
    { id = "quick", name = "All Modules" },
    { id = "teleport", name = "Teleports" },
    { id = "visual", name = "Visuals" },
    { id = "killer", name = "Killer" },
    { id = "survival", name = "Survival" },
    { id = "universal", name = "Universal" },
}
local catButtons = {}
local contentHolder = Instance.new("Frame")
contentHolder.Size = UDim2.new(1, -124, 1, -50); contentHolder.Position = UDim2.new(0, 122, 0, 48)
contentHolder.BackgroundTransparency = 1; contentHolder.ZIndex = 100003; contentHolder.Parent = panel

local pages = {}
for _, cat in ipairs(categories) do
    local f = Instance.new("Frame")
    f.Size = UDim2.new(1, 0, 1, 0); f.BackgroundTransparency = 1
    f.Visible = false; f.ZIndex = 100004; f.Parent = contentHolder
    pages[cat.id] = f
end

local function selectCategory(id)
    for k, p in pairs(pages) do p.Visible = (k == id) end
    for k, b in pairs(catButtons) do
        b.BackgroundColor3 = (k == id) and RED or DARK3
        b.TextColor3 = (k == id) and WHITE or GRAY
    end
end

for i, cat in ipairs(categories) do
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1, -8, 0, 32); b.Position = UDim2.new(0, 4, 0, 6 + (i-1)*36)
    b.BackgroundColor3 = DARK3; b.TextColor3 = GRAY
    b.Text = cat.name; b.Font = Enum.Font.GothamBold; b.TextSize = 10
    b.BorderSizePixel = 0; b.ZIndex = 100004; b.Active = true; b.Parent = sidebar
    local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 8); c.Parent = b
    b.MouseButton1Click:Connect(function() selectCategory(cat.id) end)
    catButtons[cat.id] = b
end

local function makeModule(parent, titleText, desc, yPos, xPos, callback, toggleState)
    local card = Instance.new("Frame")
    card.Size = UDim2.new(0, 195, 0, 54); card.Position = UDim2.new(0, xPos, 0, yPos)
    card.BackgroundColor3 = DARK2; card.BackgroundTransparency = 0.15
    card.BorderSizePixel = 0; card.ZIndex = 100005; card.Active = true; card.Parent = parent
    local rc = Instance.new("UICorner"); rc.CornerRadius = UDim.new(0, 10); rc.Parent = card
    local st = Instance.new("UIStroke"); st.Color = RED; st.Thickness = 0.5; st.Transparency = 0.5; st.Parent = card

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -45, 0, 16); lbl.Position = UDim2.new(0, 10, 0, 6)
    lbl.BackgroundTransparency = 1; lbl.Text = titleText
    lbl.TextColor3 = WHITE; lbl.Font = Enum.Font.GothamBold; lbl.TextSize = 11
    lbl.TextXAlignment = Enum.TextXAlignment.Left; lbl.ZIndex = 100006; lbl.Parent = card

    local descLbl = Instance.new("TextLabel")
    descLbl.Size = UDim2.new(1, -16, 0, 24); descLbl.Position = UDim2.new(0, 10, 0, 24)
    descLbl.BackgroundTransparency = 1; descLbl.Text = desc
    descLbl.TextColor3 = GRAY; descLbl.Font = Enum.Font.Gotham; descLbl.TextSize = 8
    descLbl.TextXAlignment = Enum.TextXAlignment.Left; descLbl.TextWrapped = true
    descLbl.ZIndex = 100006; descLbl.Parent = card

    local sw = Instance.new("TextButton")
    sw.Size = UDim2.new(0, 34, 0, 18); sw.Position = UDim2.new(1, -42, 0, 6)
    sw.BackgroundColor3 = toggleState and RED or DARK3
    sw.Text = ""; sw.AutoButtonColor = false; sw.BorderSizePixel = 0
    sw.ZIndex = 100006; sw.Active = true; sw.Parent = card
    local swc = Instance.new("UICorner"); swc.CornerRadius = UDim.new(1, 0); swc.Parent = sw

    local knob = Instance.new("Frame")
    knob.Size = UDim2.new(0, 14, 0, 14)
    knob.Position = toggleState and UDim2.new(1, -16, 0.5, -7) or UDim2.new(0, 2, 0.5, -7)
    knob.BackgroundColor3 = WHITE; knob.BorderSizePixel = 0; knob.ZIndex = 100007; knob.Parent = sw
    local kc = Instance.new("UICorner"); kc.CornerRadius = UDim.new(1, 0); kc.Parent = knob

    local on = toggleState or false
    local function toggle()
        on = not on
        sw.BackgroundColor3 = on and RED or DARK3
        knob.Position = on and UDim2.new(1, -16, 0.5, -7) or UDim2.new(0, 2, 0.5, -7)
        if callback then pcall(callback, on) end
    end
    sw.MouseButton1Click:Connect(toggle)
    return card
end

-- QUICK
local quickScroll = Instance.new("ScrollingFrame")
quickScroll.Size = UDim2.new(1, 0, 1, 0); quickScroll.BackgroundTransparency = 1
quickScroll.BorderSizePixel = 0; quickScroll.ScrollBarThickness = 4; quickScroll.ScrollBarImageColor3 = RED
quickScroll.CanvasSize = UDim2.new(0, 0, 0, 400); quickScroll.ZIndex = 100005; quickScroll.Parent = pages.quick
makeModule(quickScroll, "Auto Respawn", "Respawn ke CP aman", 4, 0, function(v) state.autoRespawn = v end, true)
makeModule(quickScroll, "ESP Players", "Highlight + garis player", 4, 205, function(v) state.espOn = v end, false)
makeModule(quickScroll, "Free Fly", "Terbang ikut kamera", 64, 0, function(v) if v then startFly() else stopFly() end end, false)
makeModule(quickScroll, "Kill Aura", "Damage + pental jauh", 64, 205, function(v) if v then startKillAura() else stopKillAura() end end, false)
makeModule(quickScroll, "Anti-AFK", "Cegah kick idle", 124, 0, function(v) state.antiAfk = v end, true)
makeModule(quickScroll, "Long Jump", "Lompat tinggi", 124, 205, function(v) state.longjumpEnabled = v; applyLongJump() end, false)

-- VISUAL
local visScroll = Instance.new("ScrollingFrame")
visScroll.Size = UDim2.new(1, 0, 1, 0); visScroll.BackgroundTransparency = 1
visScroll.BorderSizePixel = 0; visScroll.ScrollBarThickness = 4; visScroll.ScrollBarImageColor3 = RED
visScroll.CanvasSize = UDim2.new(0, 0, 0, 400); visScroll.ZIndex = 100005; visScroll.Parent = pages.visual
local themes = {"Sakura", "Senja", "Malam", "Pagi", "Siang"}
for i, th in ipairs(themes) do
    makeModule(visScroll, "Tema " .. th, "Grafik suasana " .. th, math.floor((i-1)/2)*64, ((i-1)%2)*205, function(v) if v then applyTheme(th) end end, false)
end

-- KILLER
local kilScroll = Instance.new("ScrollingFrame")
kilScroll.Size = UDim2.new(1, 0, 1, 0); kilScroll.BackgroundTransparency = 1
kilScroll.BorderSizePixel = 0; kilScroll.ScrollBarThickness = 4; kilScroll.ScrollBarImageColor3 = RED
kilScroll.CanvasSize = UDim2.new(0, 0, 0, 400); kilScroll.ZIndex = 100005; kilScroll.Parent = pages.killer
makeModule(kilScroll, "Kill Aura", "Damage + pental jauh", 4, 0, function(v) if v then startKillAura() else stopKillAura() end end, false)

-- SURVIVAL
local survScroll = Instance.new("ScrollingFrame")
survScroll.Size = UDim2.new(1, 0, 1, 0); survScroll.BackgroundTransparency = 1
survScroll.BorderSizePixel = 0; survScroll.ScrollBarThickness = 4; survScroll.ScrollBarImageColor3 = RED
survScroll.CanvasSize = UDim2.new(0, 0, 0, 400); survScroll.ZIndex = 100005; survScroll.Parent = pages.survival
makeModule(survScroll, "Auto Respawn", "Respawn ke CP aman", 4, 0, function(v) state.autoRespawn = v end, true)
makeModule(survScroll, "Respawn CP Tertinggi", "Selalu ke CP tertinggi", 4, 205, function(v) state.respawnToHighestCP = v end, true)

-- UNIVERSAL
local uniScroll = Instance.new("ScrollingFrame")
uniScroll.Size = UDim2.new(1, 0, 1, 0); uniScroll.BackgroundTransparency = 1
uniScroll.BorderSizePixel = 0; uniScroll.ScrollBarThickness = 4; uniScroll.ScrollBarImageColor3 = RED
uniScroll.CanvasSize = UDim2.new(0, 0, 0, 400); uniScroll.ZIndex = 100005; uniScroll.Parent = pages.universal
makeModule(uniScroll, "Anti-AFK", "Cegah kick idle", 4, 0, function(v) state.antiAfk = v end, true)

-- ================= BUKA MENU - SINGLE TRIGGER ONLY =================
local function togglePanel()
    panel.Visible = not panel.Visible
    if panel.Visible then
        selectCategory("quick")
        panel.ZIndex = 99999
    end
end

-- CUMA PAKAI MouseButton1Click (1x tap = 1x respon)
vBtn.MouseButton1Click:Connect(togglePanel)
altBtn.MouseButton1Click:Connect(togglePanel)

-- DRAG TOMBOL C (TIDAK BENTROK DENGAN KLIK)
local draggingBtn = false
local btnDragStart, btnStartPos
vBtn.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        draggingBtn = true
        btnDragStart = input.Position
        btnStartPos = vBtn.Position
    end
end)
UserInputService.InputChanged:Connect(function(input)
    if draggingBtn and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - btnDragStart
        vBtn.Position = UDim2.new(btnStartPos.X.Scale, btnStartPos.X.Offset + delta.X, btnStartPos.Y.Scale, btnStartPos.Y.Offset + delta.Y)
    end
end)
UserInputService.InputEnded:Connect(function(input)
    if draggingBtn and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
        draggingBtn = false
    end
end)

-- DRAG PANEL HEADER
local draggingPanel = false
local dragStart, startPos
header.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        draggingPanel = true
        dragStart = input.Position
        startPos = panel.Position
    end
end)
UserInputService.InputChanged:Connect(function(input)
    if draggingPanel and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStart
        panel.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
    end
end)
UserInputService.InputEnded:Connect(function(input)
    if draggingPanel and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
        draggingPanel = false
    end
end)

selectCategory("quick")
notify("Cench v17 Ready! Tap C / MENU")
