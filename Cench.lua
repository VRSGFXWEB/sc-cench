-- CenchTools v19.0 -- 404HUB STYLE | MERAH HITAM | RESIZE + DRAG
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
    SAFE_MAX_SPEED = 200,
    TP_COOLDOWN = 0.8,
    JITTER = 0.06,
    AUTO_RESPAWN_DELAY = 0.05,
    MUSIC_API_BASE = "https://api.nexadev.my.id/api/ytplay",
    MUSIC_API_KEY = "RS-P5IZ8$cR",
    FOLLOW_DISTANCE = 5,
    MAX_CP = 20,
    PANEL_W = 540,
    PANEL_H = 400,
    BG_URL = "https://raw.githubusercontent.com/VRSGFXWEB/sc-cench/refs/heads/main/bg.png",
    BACKUP_URL = "https://raw.githubusercontent.com/VRSGFXWEB/sc-cench/refs/heads/main/backup.json",
    LONGJUMP_BASE = 50,
    KILL_RADIUS = 35,
    KILL_POWER = 200,
    KILL_CD = 0.25,
    SPAMJUMP_BONUS = 15,
    SPAMJUMP_MAX = 350,
}

local state = {
    antiAfk = true, espOn = false,
    speed = CFG.BASE_SPEED, lastTp = 0,
    autoRespawn = true, respawnHighest = true,
    flyEnabled = false, flyThread = nil, flySpeed = 60,
    killAura = false, killThread = nil,
    longjumpEnabled = false, longjumpHeight = CFG.LONGJUMP_BASE,
    spamJump = false, spamJumpPower = CFG.LONGJUMP_BASE, spamJumpConn = nil,
    cpPositions = {}, cpSafe = {}, currentCP = 0,
    autoCP = false, autoCPThread = nil, autoCPMode = "Normal", autoCPBar = nil,
    carrying = false, carryTarget = nil, carryThread = nil, carryFrames = {},
    musicSound = nil, musicPlaying = false, musicList = {},
    lastSafeCF = nil, fallRecovering = false,
    saved = {}, playlist = {},
    stats = { start = os.clock(), rec = 0, aw = 0, cp = 0, music = 0, kills = 0 },
}

local RED    = Color3.fromRGB(220, 35, 45)
local RED_D  = Color3.fromRGB(120, 18, 25)
local DARK   = Color3.fromRGB(12, 12, 16)
local DARK2  = Color3.fromRGB(22, 22, 28)
local DARK3  = Color3.fromRGB(36, 36, 46)
local WHITE  = Color3.fromRGB(245, 245, 250)
local GRAY   = Color3.fromRGB(150, 150, 165)

local function getChar()
    local c = player.Character
    if not c then return nil end
    return c, c:FindFirstChild("HumanoidRootPart"), c:FindFirstChildOfClass("Humanoid")
end

local function notify(txt)
    pcall(function()
        local sg = player.PlayerGui:FindFirstChild("CenchNotify")
        if not sg then
            sg = Instance.new("ScreenGui")
            sg.Name = "CenchNotify"; sg.ResetOnSpawn = false
            sg.IgnoreGuiInset = false
            sg.DisplayOrder = 2147483647
            sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
            sg.Parent = player:WaitForChild("PlayerGui")
        end
        local old = sg:FindFirstChild("T"); if old then old:Destroy() end
        local f = Instance.new("Frame")
        f.Name = "T"; f.Size = UDim2.new(0, 300, 0, 42)
        f.Position = UDim2.new(0.5, -150, 0, 18)
        f.BackgroundColor3 = DARK2; f.BackgroundTransparency = 0.08
        f.BorderSizePixel = 0; f.ZIndex = 900; f.Parent = sg
        local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 10); c.Parent = f
        local s = Instance.new("UIStroke"); s.Color = RED; s.Thickness = 1.5; s.Parent = f
        local l = Instance.new("TextLabel")
        l.Size = UDim2.new(1, -16, 1, 0); l.Position = UDim2.new(0, 8, 0, 0)
        l.BackgroundTransparency = 1; l.Text = txt; l.TextColor3 = WHITE
        l.Font = Enum.Font.GothamBold; l.TextSize = 12; l.ZIndex = 901; l.Parent = f
        task.delay(2.2, function() if f and f.Parent then f:Destroy() end end)
    end)
end

-- ANTI AFK
task.spawn(function()
    while true do
        task.wait(25)
        if state.antiAfk then
            pcall(function()
                VirtualUser:CaptureController()
                VirtualUser:ClickButton1(Vector2.new(0, 0))
            end)
        end
    end
end)

-- ESP
local espH, espL = {}, {}
local function buildESP(target)
    local c = target.Character; if not c then return end
    if espH[target] then espH[target]:Destroy(); espH[target] = nil end
    local h = Instance.new("Highlight")
    h.Adornee = c; h.FillColor = RED; h.FillTransparency = 0.65
    h.OutlineColor = WHITE; h.OutlineSize = 2
    h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop; h.Parent = c
    espH[target] = h
end
local function clearESP()
    for _, h in pairs(espH) do if h and h.Parent then h:Destroy() end end
    espH = {}
    for _, l in pairs(espL) do if l and l.Parent then l:Destroy() end end
    espL = {}
end
local function refreshESP()
    clearESP()
    if not state.espOn then return end
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= player then buildESP(p) end
    end
end
RunService.RenderStepped:Connect(function()
    if not state.espOn then return end
    local _, rp = getChar(); if not rp then return end
    for _, l in pairs(espL) do if l and l.Parent then l:Destroy() end end
    espL = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= player and p.Character then
            local prp = p.Character:FindFirstChild("HumanoidRootPart")
            if prp then
                local a, b = rp.Position, prp.Position
                local dist = (a - b).Magnitude
                if dist > 0.1 then
                    local part = Instance.new("Part")
                    part.Anchored = true; part.CanCollide = false
                    part.Material = Enum.Material.Neon; part.Color = RED
                    part.Transparency = 0.6; part.Size = Vector3.new(0.12, 0.12, dist)
                    part.CFrame = CFrame.lookAt((a + b) / 2, b)
                    part.Parent = workspace
                    table.insert(espL, part)
                end
            end
        end
    end
end)
Players.PlayerAdded:Connect(function(p)
    if p ~= player then
        p.CharacterAdded:Connect(function()
            if state.espOn then task.wait(0.3); buildESP(p) end
        end)
    end
end)

-- FLY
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
    if not rp or not hum then notify("Character tidak ada"); return end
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

-- SPAM JUMP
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
        h.UseJumpPower = true
        h.JumpPower = state.spamJumpPower
        if h.Jump then return end
        h.Jump = true
    end)
    notify("Spam Jump ON (max " .. CFG.SPAMJUMP_MAX .. ")")
end
local function stopSpamJump()
    state.spamJump = false
    if state.spamJumpConn then state.spamJumpConn:Disconnect(); state.spamJumpConn = nil end
    local _, _, hum = getChar()
    if hum then hum.JumpPower = state.longjumpEnabled and state.longjumpHeight or 50 end
    notify("Spam Jump OFF")
end
local function applyLongJump()
    local _, _, hum = getChar(); if not hum then return end
    if state.spamJump then return end
    if state.longjumpEnabled then
        hum.UseJumpPower = true; hum.JumpPower = state.longjumpHeight
    else
        hum.JumpPower = 50
    end
end

-- KILL AURA
local function startKillAura()
    if state.killThread then task.cancel(state.killThread); state.killThread = nil end
    state.killAura = true
    notify("Kill Aura ON")
    state.killThread = task.spawn(function()
        while state.killAura do
            task.wait(CFG.KILL_CD)
            local _, rp = getChar()
            if rp then
                for _, p in ipairs(Players:GetPlayers()) do
                    if p ~= player and p.Character then
                        local prp = p.Character:FindFirstChild("HumanoidRootPart")
                        local phum = p.Character:FindFirstChildOfClass("Humanoid")
                        if prp and phum and phum.Health > 0 then
                            if (prp.Position - rp.Position).Magnitude <= CFG.KILL_RADIUS then
                                pcall(function() phum:TakeDamage(phum.MaxHealth) end)
                                pcall(function()
                                    local bv = Instance.new("BodyVelocity")
                                    bv.MaxForce = Vector3.new(1e6, 1e6, 1e6)
                                    bv.Velocity = (prp.Position - rp.Position).Unit * CFG.KILL_POWER + Vector3.new(0, 100, 0)
                                    bv.Parent = prp
                                    task.delay(0.35, function() bv:Destroy() end)
                                end)
                                state.stats.kills = state.stats.kills + 1
                            end
                        end
                    end
                end
            end
        end
    end)
end
local function stopKillAura()
    state.killAura = false
    if state.killThread then task.cancel(state.killThread); state.killThread = nil end
    notify("Kill Aura OFF")
end

-- AUTO GENDONG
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
            notify("Digendong " .. carriedBy .. " — mulai rekam")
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
                local key = "GENDONG_" .. target
                state.saved[key] = { type = "autowalk", frames = state.carryFrames, target = target }
                state.stats.aw = state.stats.aw + 1
                notify("Turun! Tersimpan: " .. key .. " (" .. #state.carryFrames .. " frame)")
            else
                notify("Turun! Gendong terlalu pendek (" .. target .. ")")
            end
        end
    end
end
task.spawn(function() while true do task.wait(0.3); pcall(checkCarry) end end)

-- AUTO RESPAWN
local function saveSafe()
    local _, rp = getChar()
    if rp then
        state.lastSafeCF = rp.CFrame
        if state.currentCP > 0 and rp.Position.Y > -50 then state.cpSafe[state.currentCP] = rp.CFrame end
    end
end
local function highestCP()
    local m = 0
    for i = 1, CFG.MAX_CP do if state.cpPositions[i] then m = i end end
    return m
end
local function respawnTarget()
    if state.respawnHighest then
        local h = highestCP()
        if h > 0 and state.cpSafe[h] then return state.cpSafe[h], "CP " .. h end
    end
    if state.currentCP > 0 and state.cpSafe[state.currentCP] then
        return state.cpSafe[state.currentCP], "CP " .. state.currentCP
    end
    if state.lastSafeCF then return state.lastSafeCF, "safe" end
    return nil, nil
end
task.spawn(function()
    while true do
        task.wait(0.15)
        local c, rp, hum = getChar()
        if c and rp and hum and state.autoRespawn then
            if rp.Position.Y > -50 then saveSafe()
            elseif not state.fallRecovering then
                local tgt, lbl = respawnTarget()
                if tgt then
                    state.fallRecovering = true
                    rp.CFrame = tgt + Vector3.new(0, 4, 0)
                    hum:ChangeState(Enum.HumanoidStateType.Jumping)
                    notify("Jatuh! Respawn ke " .. lbl)
                    task.wait(0.4); state.fallRecovering = false
                end
            end
        end
    end
end)

-- AUTO CP + BAR
local function showCPBar()
    if state.autoCPBar then state.autoCPBar:Destroy() end
    local bar = Instance.new("Frame")
    bar.Size = UDim2.new(0, 360, 0, 44)
    bar.Position = UDim2.new(0.5, -180, 0, 90)
    bar.BackgroundColor3 = DARK2; bar.BackgroundTransparency = 0.05
    bar.BorderSizePixel = 0; bar.ZIndex = 80000; bar.Parent = gui
    local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 12); c.Parent = bar
    local s = Instance.new("UIStroke"); s.Color = RED; s.Thickness = 1.5; s.Parent = bar
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -100, 1, 0); lbl.Position = UDim2.new(0, 12, 0, 0)
    lbl.BackgroundTransparency = 1; lbl.Text = "Auto CP: 0/0"
    lbl.TextColor3 = WHITE; lbl.Font = Enum.Font.GothamBold; lbl.TextSize = 12
    lbl.TextXAlignment = Enum.TextXAlignment.Left; lbl.ZIndex = 80001; lbl.Parent = bar
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 80, 0, 28); btn.Position = UDim2.new(1, -90, 0.5, -14)
    btn.BackgroundColor3 = RED_D; btn.TextColor3 = WHITE; btn.Text = "STOP"
    btn.Font = Enum.Font.GothamBold; btn.TextSize = 11; btn.BorderSizePixel = 0
    btn.ZIndex = 80002; btn.Active = true; btn.Parent = bar
    local bc = Instance.new("UICorner"); bc.CornerRadius = UDim.new(0, 8); bc.Parent = btn
    btn.MouseButton1Click:Connect(function() stopAutoCP() end)
    state.autoCPBar = bar
    return lbl
end
function stopAutoCP()
    state.autoCP = false
    if state.autoCPThread then task.cancel(state.autoCPThread); state.autoCPThread = nil end
    if state.autoCPBar then state.autoCPBar:Destroy(); state.autoCPBar = nil end
    local _, _, hum = getChar(); if hum then hum:Move(Vector3.zero) end
    notify("Auto CP OFF")
end
local function startAutoCP()
    if state.autoCPThread then task.cancel(state.autoCPThread); state.autoCPThread = nil end
    state.autoCP = true
    local lbl = showCPBar()
    notify("Auto CP ON (" .. state.autoCPMode .. ")")
    state.autoCPThread = task.spawn(function()
        while state.autoCP do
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
                        lbl.Text = "Auto CP: " .. state.currentCP .. "/" .. highestCP() .. " (" .. state.autoCPMode .. ")"
                    end
                else task.wait(0.5) end
            else task.wait(0.5) end
        end
    end)
end

-- TEMA JEPANG / SAKURA
local tFx = { cc = nil, atmo = nil, bloom = nil }
local function applyTheme(name)
    if tFx.cc then tFx.cc:Destroy() end
    if tFx.atmo then tFx.atmo:Destroy() end
    if tFx.bloom then tFx.bloom:Destroy() end
    local cc = Instance.new("ColorCorrectionEffect"); cc.Parent = Lighting; tFx.cc = cc
    local atmo = Instance.new("Atmosphere"); atmo.Parent = Lighting; tFx.atmo = atmo
    local bloom = Instance.new("BloomEffect"); bloom.Parent = Lighting; tFx.bloom = bloom
    if name == "Sakura" then
        Lighting.ClockTime = 14; Lighting.Brightness = 2
        cc.TintColor = Color3.fromRGB(255, 190, 210); cc.Saturation = 0.35; cc.Contrast = 0.1
        atmo.Color = Color3.fromRGB(255, 180, 210); atmo.Decay = Color3.fromRGB(180, 100, 130)
        atmo.Density = 0.35; atmo.Glare = 0.4; atmo.Haze = 1.8
        bloom.Intensity = 0.7; bloom.Size = 26; bloom.Threshold = 0.85
    elseif name == "Senja" then
        Lighting.ClockTime = 18; Lighting.Brightness = 1.5
        cc.TintColor = Color3.fromRGB(255, 180, 120)
    elseif name == "Malam" then
        Lighting.ClockTime = 0; Lighting.Brightness = 1
        cc.TintColor = Color3.fromRGB(150, 170, 255)
    elseif name == "Pagi" then
        Lighting.ClockTime = 7; Lighting.Brightness = 2.2
        cc.TintColor = Color3.fromRGB(255, 240, 220)
    elseif name == "Siang" then
        Lighting.ClockTime = 12; Lighting.Brightness = 3
        cc.TintColor = Color3.fromRGB(255, 255, 255)
    end
    notify("Tema: " .. name)
end

-- MUSIC
local function extractURL(track)
    if type(track) ~= "table" then return nil end
    local u = (track.data and track.data.url) or track.url or track.audio or track.link or track.download
    if type(u) == "string" then u = u:gsub("%s+", "") end
    return u
end
local function extractTitle(track)
    if type(track) ~= "table" then return "Unknown" end
    return track.title or track.judul or track.name or "Unknown"
end
local function stopMusic()
    if state.musicSound then
        pcall(function() state.musicSound:Stop(); state.musicSound:Destroy() end)
        state.musicSound = nil
    end
    state.musicPlaying = false
end
local function playMusic(track)
    if not track then return end
    stopMusic()
    local url = extractURL(track)
    if not url then notify("URL audio kosong"); return end
    local snd = Instance.new("Sound")
    snd.Name = "CenchMusic"; snd.SoundId = url
    snd.Volume = 4; snd.Looped = false; snd.Parent = SoundService
    state.musicSound = snd; state.musicPlaying = true
    state.stats.music = state.stats.music + 1
    local ok = pcall(function() snd:Play() end)
    if not ok then
        local clean = url:match("^[^?]+")
        if clean then snd.SoundId = clean; pcall(function() snd:Play() end) end
    end
    notify("Now Playing: " .. extractTitle(track))
    snd.Ended:Connect(function() state.musicPlaying = false end)
end

-- BACKUP GITHUB
local function fetchBackup()
    task.spawn(function()
        local ok, res = pcall(function()
            local r = request or http_request or (syn and syn.request)
            if r then return r({Url = CFG.BACKUP_URL, Method = "GET"}).Body
            elseif game.HttpGet then return game.HttpGet(CFG.BACKUP_URL) end
        end)
        if ok and res then
            local decOk, data = pcall(function() return HttpService:JSONDecode(res) end)
            if decOk and type(data) == "table" and data.saved then
                state.saved = {}
                for k, v in pairs(data.saved) do
                    if v.frames then
                        local fr = {}
                        for _, f in ipairs(v.frames) do
                            local px, py, pz = f.pos.x or 0, f.pos.y or 0, f.pos.z or 0
                            table.insert(fr, { pos = Vector3.new(px, py, pz), time = f.time or os.clock() })
                        end
                        state.saved[k] = { type = v.type or "normal", frames = fr }
                    end
                end
                notify("Backup GitHub loaded")
            end
        end
    end)
end
task.spawn(function() task.wait(2); fetchBackup() end)

-- ================= GUI 404HUB STYLE =================
local gui = Instance.new("ScreenGui")
gui.Name = "CenchTools"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = false
gui.DisplayOrder = 2147483647
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")

-- Tombol Bulat Merah (BISA DIGESER)
local dragBtn = Instance.new("TextButton")
dragBtn.Name = "CenchDragBtn"
dragBtn.Size = UDim2.new(0, 54, 0, 54)
dragBtn.Position = UDim2.new(0, 20, 0, 130)
dragBtn.BackgroundColor3 = RED
dragBtn.BackgroundTransparency = 0.05
dragBtn.TextColor3 = WHITE; dragBtn.Text = "C"
dragBtn.Font = Enum.Font.GothamBlack; dragBtn.TextSize = 22
dragBtn.BorderSizePixel = 0; dragBtn.ZIndex = 99999
dragBtn.Active = true; dragBtn.Parent = gui
local dbc = Instance.new("UICorner"); dbc.CornerRadius = UDim.new(1, 0); dbc.Parent = dragBtn
local dbst = Instance.new("UIStroke"); dbst.Color = WHITE; dbst.Thickness = 2; dbst.Parent = dragBtn

-- Panel Utama (Kecil 540x400, bisa di-resize)
local panel = Instance.new("Frame")
panel.Name = "MainPanel"
panel.Size = UDim2.new(0, CFG.PANEL_W, 0, CFG.PANEL_H)
panel.Position = UDim2.new(0.5, -CFG.PANEL_W/2, 0.5, -CFG.PANEL_H/2)
panel.BackgroundColor3 = DARK
panel.BackgroundTransparency = 0.05
panel.BorderSizePixel = 0
panel.Visible = false
panel.ZIndex = 90000
panel.Active = true
panel.Parent = gui
local pc = Instance.new("UICorner"); pc.CornerRadius = UDim.new(0, 14); pc.Parent = panel
local pst = Instance.new("UIStroke"); pst.Color = RED; pst.Thickness = 1.5; pst.Parent = panel

-- Background PNG
local bgImg = Instance.new("ImageLabel")
bgImg.Size = UDim2.new(1, 0, 1, 0)
bgImg.BackgroundTransparency = 1
bgImg.Image = CFG.BG_URL
bgImg.ScaleType = Enum.ScaleType.Crop
bgImg.ImageTransparency = 0.35
bgImg.ZIndex = 90001
bgImg.Active = false
bgImg.Parent = panel
local bgc = Instance.new("UICorner"); bgc.CornerRadius = UDim.new(0, 14); bgc.Parent = bgImg

-- Header
local header = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 40)
header.BackgroundColor3 = DARK2
header.BackgroundTransparency = 0.1
header.BorderSizePixel = 0
header.ZIndex = 90002
header.Active = true
header.Parent = panel
local hc = Instance.new("UICorner"); hc.CornerRadius = UDim.new(0, 14); hc.Parent = header

local logo = Instance.new("TextLabel")
logo.Size = UDim2.new(0, 32, 0, 32); logo.Position = UDim2.new(0, 6, 0, 4)
logo.BackgroundTransparency = 1; logo.Text = "C"; logo.TextColor3 = RED
logo.Font = Enum.Font.GothamBlack; logo.TextSize = 20; logo.ZIndex = 90003; logo.Parent = header

local title = Instance.new("TextLabel")
title.Size = UDim2.new(0, 140, 0, 16); title.Position = UDim2.new(0, 42, 0, 4)
title.BackgroundTransparency = 1; title.Text = "CenchTools"
title.TextColor3 = WHITE; title.Font = Enum.Font.GothamBold; title.TextSize = 12
title.TextXAlignment = Enum.TextXAlignment.Left; title.ZIndex = 90003; title.Parent = header

local sub = Instance.new("TextLabel")
sub.Size = UDim2.new(0, 140, 0, 12); sub.Position = UDim2.new(0, 42, 0, 20)
sub.BackgroundTransparency = 1; sub.Text = "v19 | 404hub"
sub.TextColor3 = GRAY; sub.Font = Enum.Font.Gotham; sub.TextSize = 8
sub.TextXAlignment = Enum.TextXAlignment.Left; sub.ZIndex = 90003; sub.Parent = header

local close = Instance.new("TextButton")
close.Size = UDim2.new(0, 22, 0, 22); close.Position = UDim2.new(1, -28, 0.5, -11)
close.BackgroundColor3 = RED_D; close.TextColor3 = WHITE; close.Text = "X"
close.Font = Enum.Font.GothamBold; close.TextSize = 10
close.BorderSizePixel = 0; close.ZIndex = 90003; close.Active = true; close.Parent = header
local cc = Instance.new("UICorner"); cc.CornerRadius = UDim.new(0, 6); cc.Parent = close
close.MouseButton1Click:Connect(function() panel.Visible = false end)

-- Sidebar
local sidebar = Instance.new("Frame")
sidebar.Size = UDim2.new(0, 128, 1, -40)
sidebar.Position = UDim2.new(0, 0, 0, 40)
sidebar.BackgroundColor3 = DARK2
sidebar.BackgroundTransparency = 0.15
sidebar.BorderSizePixel = 0
sidebar.ZIndex = 90002
sidebar.Parent = panel

local categories = {
    { id = "quick",   name = "All modules", count = 8 },
    { id = "tp",      name = "Teleports",   count = 3 },
    { id = "visual",  name = "Visuals",     count = 5 },
    { id = "killer",  name = "Killer",      count = 2 },
    { id = "survival",name = "Survival",    count = 3 },
    { id = "aim",     name = "Aim",         count = 2 },
    { id = "univ",    name = "Universal",   count = 4 },
}
local catBtns = {}
local content = Instance.new("Frame")
content.Size = UDim2.new(1, -134, 1, -46)
content.Position = UDim2.new(0, 130, 0, 44)
content.BackgroundTransparency = 1
content.ZIndex = 90004
content.Parent = panel

local pages = {}
for _, cat in ipairs(categories) do
    local f = Instance.new("Frame")
    f.Size = UDim2.new(1, 0, 1, 0); f.BackgroundTransparency = 1
    f.Visible = false; f.ZIndex = 90004; f.Parent = content
    pages[cat.id] = f
end

local function selectCat(id)
    for k, p in pairs(pages) do p.Visible = (k == id) end
    for k, b in pairs(catBtns) do
        b.BackgroundColor3 = (k == id) and RED or DARK3
        b.TextColor3 = (k == id) and WHITE or GRAY
    end
end

for i, cat in ipairs(categories) do
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1, -6, 0, 28)
    b.Position = UDim2.new(0, 3, 0, 4 + (i-1)*32)
    b.BackgroundColor3 = DARK3
    b.TextColor3 = GRAY
    b.Text = cat.name .. "  [" .. cat.count .. "]"
    b.Font = Enum.Font.GothamBold; b.TextSize = 9
    b.TextXAlignment = Enum.TextXAlignment.Left
    b.BorderSizePixel = 0; b.ZIndex = 90005; b.Active = true
    b.Parent = sidebar
    local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 8); c.Parent = b
    b.MouseButton1Click:Connect(function() selectCat(cat.id) end)
    catBtns[cat.id] = b
end

-- Module Card
local function makeModule(parent, titleTxt, descTxt, yPos, xPos, cb, initOn)
    local card = Instance.new("Frame")
    card.Size = UDim2.new(0, 190, 0, 56)
    card.Position = UDim2.new(0, xPos, 0, yPos)
    card.BackgroundColor3 = DARK2
    card.BackgroundTransparency = 0.2
    card.BorderSizePixel = 0
    card.ZIndex = 90005
    card.Active = true
    card.Parent = parent
    local c1 = Instance.new("UICorner"); c1.CornerRadius = UDim.new(0, 10); c1.Parent = card
    local s1 = Instance.new("UIStroke"); s1.Color = RED; s1.Thickness = 0.5; s1.Transparency = 0.7; s1.Parent = card

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -44, 0, 16); lbl.Position = UDim2.new(0, 8, 0, 6)
    lbl.BackgroundTransparency = 1; lbl.Text = titleTxt; lbl.TextColor3 = WHITE
    lbl.Font = Enum.Font.GothamBold; lbl.TextSize = 10
    lbl.TextXAlignment = Enum.TextXAlignment.Left; lbl.ZIndex = 90006; lbl.Parent = card

    local subL = Instance.new("TextLabel")
    subL.Size = UDim2.new(1, -14, 0, 24); subL.Position = UDim2.new(0, 8, 0, 24)
    subL.BackgroundTransparency = 1; subL.Text = descTxt; subL.TextColor3 = GRAY
    subL.Font = Enum.Font.Gotham; subL.TextSize = 7; subL.TextWrapped = true
    subL.TextXAlignment = Enum.TextXAlignment.Left; subL.ZIndex = 90006; subL.Parent = card

    local sw = Instance.new("TextButton")
    sw.Size = UDim2.new(0, 34, 0, 16); sw.Position = UDim2.new(1, -40, 0, 8)
    sw.BackgroundColor3 = initOn and RED or DARK3
    sw.Text = ""; sw.AutoButtonColor = false; sw.BorderSizePixel = 0
    sw.ZIndex = 90006; sw.Active = true; sw.Parent = card
    local c2 = Instance.new("UICorner"); c2.CornerRadius = UDim.new(1, 0); c2.Parent = sw

    local knob = Instance.new("Frame")
    knob.Size = UDim2.new(0, 12, 0, 12)
    knob.Position = initOn and UDim2.new(1, -14, 0.5, -6) or UDim2.new(0, 2, 0.5, -6)
    knob.BackgroundColor3 = WHITE; knob.BorderSizePixel = 0
    knob.ZIndex = 90007; knob.Parent = sw
    local c3 = Instance.new("UICorner"); c3.CornerRadius = UDim.new(1, 0); c3.Parent = knob

    local on = initOn or false
    local function toggle()
        on = not on
        sw.BackgroundColor3 = on and RED or DARK3
        knob.Position = on and UDim2.new(1, -14, 0.5, -6) or UDim2.new(0, 2, 0.5, -6)
        if cb then pcall(cb, on) end
    end
    sw.MouseButton1Click:Connect(toggle)
    return card
end

-- QUICK
local qs = Instance.new("ScrollingFrame")
qs.Size = UDim2.new(1, 0, 1, 0); qs.BackgroundTransparency = 1
qs.BorderSizePixel = 0; qs.ScrollBarThickness = 4; qs.ScrollBarImageColor3 = RED
qs.CanvasSize = UDim2.new(0, 0, 0, 380); qs.ZIndex = 90005; qs.Parent = pages.quick
makeModule(qs, "Auto Respawn", "Respawn ke CP aman", 4, 0, function(v) state.autoRespawn = v end, true)
makeModule(qs, "ESP Players", "Highlight + garis player", 4, 198, function(v) state.espOn = v; refreshESP() end, false)
makeModule(qs, "Free Fly", "Terbang camera-relative", 64, 0, function(v) if v then startFly() else stopFly() end end, false)
makeModule(qs, "Kill Aura", "Damage + pental jauh", 64, 198, function(v) if v then startKillAura() else stopKillAura() end end, false)
makeModule(qs, "Anti-AFK", "Cegah kick idle", 124, 0, function(v) state.antiAfk = v end, true)
makeModule(qs, "Long Jump", "Lompat tinggi", 124, 198, function(v) state.longjumpEnabled = v; applyLongJump() end, false)
makeModule(qs, "Spam Jump", "Spam = makin tinggi", 184, 0, function(v) if v then startSpamJump() else stopSpamJump() end end, false)

-- TELEPORT
local ts = Instance.new("ScrollingFrame")
ts.Size = UDim2.new(1, 0, 1, 0); ts.BackgroundTransparency = 1
ts.BorderSizePixel = 0; ts.ScrollBarThickness = 4; ts.ScrollBarImageColor3 = RED
ts.CanvasSize = UDim2.new(0, 0, 0, 300); ts.ZIndex = 90005; ts.Parent = pages.tp
local tpIn = Instance.new("TextBox")
tpIn.Size = UDim2.new(0, 240, 0, 24); tpIn.Position = UDim2.new(0, 0, 0, 8)
tpIn.BackgroundColor3 = DARK3; tpIn.TextColor3 = WHITE
tpIn.PlaceholderText = "Nama player..."; tpIn.PlaceholderColor3 = GRAY
tpIn.Font = Enum.Font.Gotham; tpIn.TextSize = 10; tpIn.ZIndex = 90006; tpIn.Parent = ts
local tpc = Instance.new("UICorner"); tpc.CornerRadius = UDim.new(0, 8); tpc.Parent = tpIn
local tpB = Instance.new("TextButton")
tpB.Size = UDim2.new(0, 100, 0, 24); tpB.Position = UDim2.new(0, 248, 0, 8)
tpB.BackgroundColor3 = RED; tpB.TextColor3 = WHITE; tpB.Text = "TELEPORT"
tpB.Font = Enum.Font.GothamBold; tpB.TextSize = 9; tpB.BorderSizePixel = 0
tpB.ZIndex = 90006; tpB.Active = true; tpB.Parent = ts
local tpc2 = Instance.new("UICorner"); tpc2.CornerRadius = UDim.new(0, 8); tpc2.Parent = tpB

local function tpTo(name)
    if os.clock() - state.lastTp < CFG.TP_COOLDOWN then return false end
    local t = Players:FindFirstChild(name)
    if not t or not t.Character then return false end
    local trp = t.Character:FindFirstChild("HumanoidRootPart")
    local _, rp = getChar()
    if trp and rp then
        rp.CFrame = trp.CFrame + Vector3.new(0, 3, 0)
        state.lastTp = os.clock()
        return true
    end
    return false
end
tpB.MouseButton1Click:Connect(function()
    if tpIn.Text ~= "" then
        if tpTo(tpIn.Text) then notify("TP ke " .. tpIn.Text) else notify("TP gagal") end
    end
end)

local plFrame = Instance.new("Frame")
plFrame.Size = UDim2.new(1, -8, 0, 140); plFrame.Position = UDim2.new(0, 0, 0, 42)
plFrame.BackgroundColor3 = DARK2; plFrame.BackgroundTransparency = 0.2
plFrame.BorderSizePixel = 0; plFrame.ZIndex = 90005; plFrame.Parent = ts
local plc = Instance.new("UICorner"); plc.CornerRadius = UDim.new(0, 10); plc.Parent = plFrame
local plist = Instance.new("ScrollingFrame")
plist.Size = UDim2.new(1, -8, 1, -8); plist.Position = UDim2.new(0, 4, 0, 4)
plist.BackgroundTransparency = 1; plist.BorderSizePixel = 0
plist.ScrollBarThickness = 4; plist.ScrollBarImageColor3 = RED
plist.CanvasSize = UDim2.new(0, 0, 0, 0); plist.ZIndex = 90006; plist.Parent = plFrame

local function refreshPlayers()
    for _, c in ipairs(plist:GetChildren()) do c:Destroy() end
    local y = 0
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= player then
            local row = Instance.new("Frame")
            row.Size = UDim2.new(1, -4, 0, 24); row.Position = UDim2.new(0, 2, 0, y)
            row.BackgroundColor3 = DARK3; row.BorderSizePixel = 0
            row.ZIndex = 90007; row.Parent = plist
            local rc = Instance.new("UICorner"); rc.CornerRadius = UDim.new(0, 6); rc.Parent = row
            local lb = Instance.new("TextLabel")
            lb.Size = UDim2.new(1, -80, 1, 0); lb.Position = UDim2.new(0, 6, 0, 0)
            lb.BackgroundTransparency = 1; lb.Text = p.Name; lb.TextColor3 = WHITE
            lb.Font = Enum.Font.Gotham; lb.TextSize = 9
            lb.TextXAlignment = Enum.TextXAlignment.Left; lb.ZIndex = 90008; lb.Parent = row
            local tb = Instance.new("TextButton")
            tb.Size = UDim2.new(0, 36, 0, 18); tb.Position = UDim2.new(1, -40, 0.5, -9)
            tb.BackgroundColor3 = RED; tb.TextColor3 = WHITE; tb.Text = "TP"
            tb.Font = Enum.Font.GothamBold; tb.TextSize = 8; tb.BorderSizePixel = 0
            tb.ZIndex = 90008; tb.Active = true; tb.Parent = row
            local tc = Instance.new("UICorner"); tc.CornerRadius = UDim.new(0, 4); tc.Parent = tb
            tb.MouseButton1Click:Connect(function()
                if tpTo(p.Name) then notify("TP ke " .. p.Name) end
            end)
            y = y + 28
        end
    end
    plist.CanvasSize = UDim2.new(0, 0, 0, y + 8)
end
Players.PlayerAdded:Connect(function() task.wait(0.5); refreshPlayers() end)
Players.PlayerRemoving:Connect(function() task.wait(0.2); refreshPlayers() end)

-- VISUAL
local vs = Instance.new("ScrollingFrame")
vs.Size = UDim2.new(1, 0, 1, 0); vs.BackgroundTransparency = 1
vs.BorderSizePixel = 0; vs.ScrollBarThickness = 4; vs.ScrollBarImageColor3 = RED
vs.CanvasSize = UDim2.new(0, 0, 0, 400); vs.ZIndex = 90005; vs.Parent = pages.visual
local themes = {"Sakura", "Senja", "Malam", "Pagi", "Siang"}
for i, th in ipairs(themes) do
    makeModule(vs, "Tema " .. th, "Grafik " .. th,
        math.floor((i-1)/2) * 64, ((i-1)%2) * 198,
        function(v) if v then applyTheme(th) end end, false)
end

-- KILLER
local ks = Instance.new("ScrollingFrame")
ks.Size = UDim2.new(1, 0, 1, 0); ks.BackgroundTransparency = 1
ks.BorderSizePixel = 0; ks.ScrollBarThickness = 4; ks.ScrollBarImageColor3 = RED
ks.CanvasSize = UDim2.new(0, 0, 0, 400); ks.ZIndex = 90005; ks.Parent = pages.killer
makeModule(ks, "Kill Aura", "Damage + pental jauh", 4, 0, function(v) if v then startKillAura() else stopKillAura() end end, false)

-- SURVIVAL
local ss = Instance.new("ScrollingFrame")
ss.Size = UDim2.new(1, 0, 1, 0); ss.BackgroundTransparency = 1
ss.BorderSizePixel = 0; ss.ScrollBarThickness = 4; ss.ScrollBarImageColor3 = RED
ss.CanvasSize = UDim2.new(0, 0, 0, 400); ss.ZIndex = 90005; ss.Parent = pages.survival
makeModule(ss, "Auto Respawn", "Respawn ke CP aman", 4, 0, function(v) state.autoRespawn = v end, true)
makeModule(ss, "Respawn CP Tertinggi", "Selalu ke CP tertinggi", 4, 198, function(v) state.respawnHighest = v end, true)
makeModule(ss, "Auto CP", "Jalan ke CP berikutnya", 64, 0, function(v) if v then startAutoCP() else stopAutoCP() end end, false)

-- AIM
local as = Instance.new("ScrollingFrame")
as.Size = UDim2.new(1, 0, 1, 0); as.BackgroundTransparency = 1
as.BorderSizePixel = 0; as.ScrollBarThickness = 4; as.ScrollBarImageColor3 = RED
as.CanvasSize = UDim2.new(0, 0, 0, 400); as.ZIndex = 90005; as.Parent = pages.aim
makeModule(as, "Kill Aura", "Damage terdekat", 4, 0, function(v) if v then startKillAura() else stopKillAura() end end, false)
makeModule(as, "ESP", "Highlight player", 4, 198, function(v) state.espOn = v; refreshESP() end, false)

-- UNIVERSAL
local us = Instance.new("ScrollingFrame")
us.Size = UDim2.new(1, 0, 1, 0); us.BackgroundTransparency = 1
us.BorderSizePixel = 0; us.ScrollBarThickness = 4; us.ScrollBarImageColor3 = RED
us.CanvasSize = UDim2.new(0, 0, 0, 400); us.ZIndex = 90005; us.Parent = pages.univ
makeModule(us, "Anti-AFK", "Cegah kick idle", 4, 0, function(v) state.antiAfk = v end, true)

-- Resize Handle (pojok kanan bawah)
local resizeHandle = Instance.new("TextButton")
resizeHandle.Size = UDim2.new(0, 18, 0, 18)
resizeHandle.Position = UDim2.new(1, -18, 1, -18)
resizeHandle.BackgroundColor3 = RED
resizeHandle.BackgroundTransparency = 0.4
resizeHandle.BorderSizePixel = 0
resizeHandle.Text = ""
resizeHandle.ZIndex = 90010
resizeHandle.Active = true
resizeHandle.Parent = panel
local rhc = Instance.new("UICorner"); rhc.CornerRadius = UDim.new(0, 4); rhc.Parent = resizeHandle

-- Toggle Panel (single click)
local function togglePanel()
    panel.Visible = not panel.Visible
    if panel.Visible then
        selectCat("quick")
        panel.ZIndex = 90000
    end
end
dragBtn.MouseButton1Click:Connect(togglePanel)

-- Drag Tombol C (bulat)
local draggingBtn, btnDragStart, btnStartPos = false, nil, nil
dragBtn.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        draggingBtn = true
        btnDragStart = input.Position
        btnStartPos = dragBtn.Position
    end
end)
UserInputService.InputChanged:Connect(function(input)
    if draggingBtn and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - btnDragStart
        dragBtn.Position = UDim2.new(btnStartPos.X.Scale, btnStartPos.X.Offset + delta.X,
            btnStartPos.Y.Scale, btnStartPos.Y.Offset + delta.Y)
    end
end)
UserInputService.InputEnded:Connect(function(input)
    if draggingBtn and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
        draggingBtn = false
    end
end)

-- Drag Panel (header)
local draggingPanel, dragStart, startPos = false, nil, nil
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
        panel.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X,
            startPos.Y.Scale, startPos.Y.Offset + delta.Y)
    end
end)
UserInputService.InputEnded:Connect(function(input)
    if draggingPanel and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
        draggingPanel = false
    end
end)

-- Resize Panel (pojok kanan bawah)
local resizingPanel, resizeStart, startSize = false, nil, nil
resizeHandle.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        resizingPanel = true
        resizeStart = input.Position
        startSize = panel.Size
    end
end)
UserInputService.InputChanged:Connect(function(input)
    if resizingPanel and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - resizeStart
        local newW = math.clamp(startSize.X.Offset + delta.X, 420, 700)
        local newH = math.clamp(startSize.Y.Offset + delta.Y, 320, 550)
        panel.Size = UDim2.new(0, newW, 0, newH)
    end
end)
UserInputService.InputEnded:Connect(function(input)
    if resizingPanel and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
        resizingPanel = false
    end
end)

selectCat("quick")
refreshPlayers()
notify("Cench v19 Ready! Tap C untuk buka")
