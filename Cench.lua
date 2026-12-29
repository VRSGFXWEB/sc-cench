-- CenchTools.lua v21.0 -- MERAH HITAM | 404HUB | ALL FEATURES | GRAFIK REALIS + MC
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
    LONGJUMP_MAX = 200,
    KILL_RADIUS = 35,
    KILL_POWER = 200,
    KILL_CD = 0.25,
    SPAMJUMP_BONUS = 15,
    SPAMJUMP_MAX = 350,
}

local state = {
    recording = false, running = false,
    currentFrames = {}, saved = {}, playlist = {},
    trailParts = {}, recordThread = nil, runThread = nil,
    antiAfk = true, espOn = false,
    espHighlights = {}, espLines = {},
    speed = CFG.BASE_SPEED,
    lastTp = 0, menuOpen = false,
    autoRespawn = true, respawnToHighestCP = true,
    followPlayer = nil, followEnabled = false,
    flyEnabled = false, flyThread = nil, flySpeed = 60,
    musicResults = {}, musicPlaying = false, musicSound = nil,
    musicCurrent = nil, musicLoading = false,
    autoWalkRec = false, autoWalkRecTarget = nil, autoWalkRecThread = nil,
    autoWalkRecFrames = {}, autoWalkRunThread = nil, autoWalkStopBtn = nil,
    autoWalkDefaultActive = false,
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
    stats = { startTime = os.clock(), totalRecorded = 0, totalAutoWalk = 0, totalCP = 0, totalMusicPlayed = 0, totalKills = 0 },
}

local RED    = Color3.fromRGB(220, 35, 45)
local RED_D  = Color3.fromRGB(125, 20, 26)
local DARK   = Color3.fromRGB(12, 12, 16)
local DARK2  = Color3.fromRGB(22, 22, 28)
local DARK3  = Color3.fromRGB(36, 36, 46)
local WHITE  = Color3.fromRGB(245, 245, 250)
local GRAY   = Color3.fromRGB(150, 150, 165)
local GREEN  = Color3.fromRGB(50, 175, 85)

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
            sg.IgnoreGuiInset = false
            sg.DisplayOrder = 2147483647
            sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
            sg.Parent = player:WaitForChild("PlayerGui")
        end
        local old = sg:FindFirstChild("Toast"); if old then old:Destroy() end
        local f = Instance.new("Frame")
        f.Name = "Toast"; f.Size = UDim2.new(0, 300, 0, 42)
        f.Position = UDim2.new(0.5, -150, 0, 18)
        f.BackgroundColor3 = DARK2; f.BackgroundTransparency = 0.08
        f.BorderSizePixel = 0; f.ZIndex = 900; f.Parent = sg
        local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 10); c.Parent = f
        local s = Instance.new("UIStroke"); s.Color = RED; s.Thickness = 1.5; s.Parent = f
        local l = Instance.new("TextLabel")
        l.Size = UDim2.new(1, -16, 1, 0); l.Position = UDim2.new(0, 8, 0, 0)
        l.BackgroundTransparency = 1; l.Text = text; l.TextColor3 = WHITE
        l.Font = Enum.Font.GothamBold; l.TextSize = 12; l.ZIndex = 901; l.Parent = f
        task.delay(2.2, function() if f and f.Parent then f:Destroy() end end)
    end)
end

local function encVec(v) if not v then return nil end return {x=v.X, y=v.Y, z=v.Z} end
local function decVec(t) if not t then return nil end return Vector3.new(t.x or 0, t.y or 0, t.z or 0) end
local function encCF(cf) if not cf then return nil end return {pos=encVec(cf.Position), look=encVec(cf.LookVector)} end
local function decCF(t)
    if not t or not t.pos then return nil end
    local pos = decVec(t.pos); local look = decVec(t.look) or Vector3.new(0,0,-1)
    return CFrame.lookAt(pos, pos + look)
end

-- ANTI AFK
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

-- ESP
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

-- SPAM JUMP + LONG JUMP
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

-- KILL AURA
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
            notify("Digendong " .. carriedBy .. " - auto record!")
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
                state.stats.totalAutoWalk = state.stats.totalAutoWalk + 1
                if refreshSavedList then refreshSavedList() end
                if refreshAutoWalkList then refreshAutoWalkList() end
                notify("Turun! Tersimpan: " .. key .. " (" .. #state.carryFrames .. " frame)")
            else notify("Turun! Terlalu pendek (" .. target .. ")") end
        end
    end
end
task.spawn(function() while true do task.wait(0.3); pcall(checkCarry) end end)

-- AUTO RESPAWN
local function saveSafePos()
    local _, rp = getChar()
    if rp then
        state.lastSafePos = rp.Position; state.lastSafeCF = rp.CFrame
        if state.currentCP > 0 and rp.Position.Y > -50 then state.cpSafePos[state.currentCP] = rp.CFrame end
    end
end
local function getHighestCP()
    local m = 0
    for i = 1, CFG.MAX_CP do if state.cpPositions[i] then m = i end end
    return m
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
                    notify("Jatuh! Respawn ke " .. (label or "pos aman"))
                    task.wait(CFG.AUTO_RESPAWN_DELAY)
                    if not state.autoWalkDefaultActive then task.wait(0.3); state.fallRecovering = false end
                end
            end
        end
    end
end)

-- AUTO CP + BAR STOP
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
local function startAutoCP()
    if state.autoCPThread then task.cancel(state.autoCPThread); state.autoCPThread = nil end
    state.autoCPEnabled = true
    local lbl = showAutoCPBar()
    notify("Auto CP ON (" .. state.autoCPMode .. ")")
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

-- AUTOWALK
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
local function stopAutoWalkDefault()
    state.autoWalkDefaultActive = false
    if state.autoWalkRunThread then task.cancel(state.autoWalkRunThread); state.autoWalkRunThread = nil end
    hideAutoWalkStopBtn()
    local _, _, hum = getChar(); if hum then hum:Move(Vector3.zero) end
    notify("AutoWalk OFF")
end
local function startAutoWalkDefault(frames)
    state.autoWalkDefaultActive = true
    notify("AutoWalk ON")
    showAutoWalkStopBtn()
    state.autoWalkRunThread = task.spawn(function()
        local f = frames
        if not f or #f < 2 then
            for _, data in pairs(state.saved) do
                if data.type == "autowalk" and #data.frames >= 2 then f = data.frames break end
            end
        end
        if not f or #f < 2 then notify("No AutoWalk data"); return end
        while state.autoWalkDefaultActive do
            local start = os.clock(); local base = f[1].time; local i = 1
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
            if state.autoWalkDefaultActive then task.wait(0.5) end
        end
        state.autoWalkDefaultActive = false; hideAutoWalkStopBtn(); notify("AutoWalk OFF")
    end)
end
local function startAutoWalkRecord(targetName)
    if state.autoWalkRec then stopAutoWalkRecord() end
    state.autoWalkRec = true; state.autoWalkRecTarget = targetName; state.autoWalkRecFrames = {}
    notify("AutoWalk record: " .. targetName)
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
        notify("Saved " .. key .. " (" .. #state.autoWalkRecFrames .. " frame)")
    else notify("AutoWalk terlalu pendek") end
end
local function runAutoWalk(savedName)
    local data = state.saved[savedName]
    if not data or data.type ~= "autowalk" then notify("AutoWalk tidak ada"); return end
    startAutoWalkDefault(data.frames)
end

-- MUSIC FIX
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
local function extractThumb(track)
    if type(track) ~= "table" then return nil end
    return track.thumbnail or track.thumb or track.image or track.cover
end
local function searchMusic(query)
    if not query or query == "" then return end
    state.musicLoading = true
    notify("Cari musik...")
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
            if not decOk then notify("JSON decode gagal"); return end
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
            notify("Ditemukan " .. #items .. " lagu")
        else notify("Music API gagal") end
    end)
end
local function playMusic(track)
    if not track then return end
    if state.musicSound then pcall(function() state.musicSound:Stop(); state.musicSound:Destroy() end); state.musicSound = nil end
    local audioUrl = extractAudioUrl(track)
    local title = extractTitle(track)
    local thumb = extractThumb(track)
    if not audioUrl then notify("URL audio kosong"); return end
    local snd = Instance.new("Sound")
    snd.Name = "Cench_Music"; snd.SoundId = audioUrl; snd.Volume = 4; snd.Looped = false
    snd.Parent = SoundService
    state.musicSound = snd; state.musicPlaying = true; state.musicCurrent = track
    state.stats.totalMusicPlayed = state.stats.totalMusicPlayed + 1
    local ok = pcall(function() snd:Play() end)
    if not ok then
        local clean = audioUrl:match("^[^?]+")
        if clean then snd.SoundId = clean; pcall(function() snd:Play() end) end
    end
    if updateDynamicBar then updateDynamicBar(title, thumb) end
    notify("Now playing: " .. title)
    snd.Ended:Connect(function() state.musicPlaying = false; if updateDynamicBar then updateDynamicBar(nil, nil) end end)
end
local function stopMusic()
    if state.musicSound then pcall(function() state.musicSound:Stop(); state.musicSound:Destroy() end); state.musicSound = nil end
    state.musicPlaying = false
    if updateDynamicBar then updateDynamicBar(nil, nil) end
end

-- AUTO CLAIM / UNLOCK
local function autoClaim()
    for _, obj in ipairs(workspace:GetDescendants()) do
        if obj:IsA("ClickDetector") then pcall(function() fireclickdetector(obj) end)
        elseif obj:IsA("ProximityPrompt") then pcall(function() if obj.Enabled then fireproximityprompt(obj) end end) end
    end
    notify("Auto Claim OK")
end
local function unlockItems()
    for _, obj in ipairs(workspace:GetDescendants()) do
        if obj:IsA("Model") and obj.Name:lower():find("unlock") then
            pcall(function() if obj.SetLocked then obj:SetLocked(false) end end)
        end
    end
    notify("Unlock OK")
end

-- TEMA GRAFIK: REALIS + MC KENTANG + JEPANG SAKURA
local themeFx = { cc = nil, atmo = nil, bloom = nil, colorFx = nil, sun = nil }
local function clearTheme()
    for _, fx in pairs(themeFx) do if fx then fx:Destroy() end end
    themeFx = { cc = nil, atmo = nil, bloom = nil, colorFx = nil, sun = nil }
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
    notify("Tema: " .. themeName)
end

-- BACKUP GITHUB
local function fetchBackupFromGithub(silent)
    task.spawn(function()
        local ok, res = pcall(function()
            local r = request or http_request or (syn and syn.request)
            if r then return r({Url=CFG.BACKUP_URL, Method="GET"}).Body
            elseif game.HttpGet then return game:HttpGet(CFG.BACKUP_URL) end
        end)
        if ok and res then
            local decOk, data = pcall(function() return HttpService:JSONDecode(res) end)
            if decOk and type(data) == "table" and data.saved then
                state.saved = {}
                for k, v in pairs(data.saved) do
                    if type(v) == "table" and type(v.frames) == "table" then
                        local fr = {}
                        for _, f in ipairs(v.frames) do
                            table.insert(fr, { pos = decVec(f.pos), time = f.time or os.clock() })
                        end
                        state.saved[k] = { type = v.type or "normal", frames = fr }
                    end
                end
                if not silent then notify("Backup GitHub loaded") end
            end
        end
    end)
end
task.spawn(function() task.wait(2); fetchBackupFromGithub(true) end)

-- ================= GUI UTAMA =================
local gui = Instance.new("ScreenGui")
gui.Name = "CenchTools"; gui.ResetOnSpawn = false
gui.IgnoreGuiInset = false
gui.DisplayOrder = 2147483647
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")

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

-- BG PNG GitHub
local bgImg = Instance.new("ImageLabel")
bgImg.Size = UDim2.new(1, 0, 1, 0); bgImg.BackgroundTransparency = 1
bgImg.Image = CFG.BG_URL; bgImg.ScaleType = Enum.ScaleType.Crop
bgImg.ImageTransparency = 0.3; bgImg.ZIndex = 90001; bgImg.Active = false
bgImg.Parent = panel
local bgc = Instance.new("UICorner"); bgc.CornerRadius = UDim.new(0, 14); bgc.Parent = bgImg

-- Header
local header = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 40); header.BackgroundColor3 = DARK2
header.BackgroundTransparency = 0.1; header.BorderSizePixel = 0
header.ZIndex = 90002; header.Active = true; header.Parent = panel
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
sub.BackgroundTransparency = 1; sub.Text = "v21 | 404hub"
sub.TextColor3 = GRAY; sub.Font = Enum.Font.Gotham; sub.TextSize = 8
sub.TextXAlignment = Enum.TextXAlignment.Left; sub.ZIndex = 90003; sub.Parent = header

local close = Instance.new("TextButton")
close.Size = UDim2.new(0, 22, 0, 22); close.Position = UDim2.new(1, -28, 0.5, -11)
close.BackgroundColor3 = RED_D; close.TextColor3 = WHITE; close.Text = "X"
close.Font = Enum.Font.GothamBold; close.TextSize = 10
close.BorderSizePixel = 0; close.ZIndex = 90003; close.Active = true; close.Parent = header
local cc = Instance.new("UICorner"); cc.CornerRadius = UDim.new(0, 6); cc.Parent = close
close.MouseButton1Click:Connect(function() panel.Visible = false end)

-- Resize Handle
local resizeHandle = Instance.new("Frame")
resizeHandle.Size = UDim2.new(0, 16, 0, 16)
resizeHandle.Position = UDim2.new(1, -16, 1, -16)
resizeHandle.BackgroundColor3 = RED; resizeHandle.BackgroundTransparency = 0.4
resizeHandle.BorderSizePixel = 0; resizeHandle.ZIndex = 90010
resizeHandle.Active = true; resizeHandle.Parent = panel
local rhc = Instance.new("UICorner"); rhc.CornerRadius = UDim.new(0, 4); rhc.Parent = resizeHandle

-- Sidebar kategori
local sidebar = Instance.new("Frame")
sidebar.Size = UDim2.new(0, 122, 1, -40); sidebar.Position = UDim2.new(0, 0, 0, 40)
sidebar.BackgroundColor3 = DARK2; sidebar.BackgroundTransparency = 0.15
sidebar.BorderSizePixel = 0; sidebar.ZIndex = 90002; sidebar.Parent = panel

local categories = {
    { id = "quick", name = "All modules" },
    { id = "tp", name = "Teleports" },
    { id = "visual", name = "Visuals" },
    { id = "killer", name = "Killer" },
    { id = "survival", name = "Survival" },
    { id = "aim", name = "Aim" },
    { id = "univ", name = "Universal" },
}
local catBtns = {}
local content = Instance.new("Frame")
content.Size = UDim2.new(1, -128, 1, -46); content.Position = UDim2.new(0, 124, 0, 44)
content.BackgroundTransparency = 1; content.ZIndex = 90004; content.Parent = panel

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
    b.Size = UDim2.new(1, -6, 0, 28); b.Position = UDim2.new(0, 3, 0, 4 + (i-1)*32)
    b.BackgroundColor3 = DARK3; b.TextColor3 = GRAY
    b.Text = cat.name; b.Font = Enum.Font.GothamBold; b.TextSize = 9
    b.BorderSizePixel = 0; b.ZIndex = 90005; b.Active = true; b.Parent = sidebar
    local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 8); c.Parent = b
    b.MouseButton1Click:Connect(function() selectCat(cat.id) end)
    catBtns[cat.id] = b
end

-- Module Card Builder
local function makeModule(parent, titleText, desc, yPos, xPos, callback, initOn)
    local card = Instance.new("Frame")
    card.Size = UDim2.new(0, 185, 0, 56); card.Position = UDim2.new(0, xPos, 0, yPos)
    card.BackgroundColor3 = DARK2; card.BackgroundTransparency = 0.2
    card.BorderSizePixel = 0; card.ZIndex = 90005; card.Active = true; card.Parent = parent
    local rc = Instance.new("UICorner"); rc.CornerRadius = UDim.new(0, 10); rc.Parent = card
    local st = Instance.new("UIStroke"); st.Color = RED; st.Thickness = 0.5; st.Transparency = 0.7; st.Parent = card

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -44, 0, 16); lbl.Position = UDim2.new(0, 8, 0, 6)
    lbl.BackgroundTransparency = 1; lbl.Text = titleText; lbl.TextColor3 = WHITE
    lbl.Font = Enum.Font.GothamBold; lbl.TextSize = 10
    lbl.TextXAlignment = Enum.TextXAlignment.Left; lbl.ZIndex = 90006; lbl.Parent = card

    local descLbl = Instance.new("TextLabel")
    descLbl.Size = UDim2.new(1, -14, 0, 24); descLbl.Position = UDim2.new(0, 8, 0, 24)
    descLbl.BackgroundTransparency = 1; descLbl.Text = desc; descLbl.TextColor3 = GRAY
    descLbl.Font = Enum.Font.Gotham; descLbl.TextSize = 7; descLbl.TextWrapped = true
    descLbl.TextXAlignment = Enum.TextXAlignment.Left; descLbl.ZIndex = 90006; descLbl.Parent = card

    local sw = Instance.new("TextButton")
    sw.Size = UDim2.new(0, 34, 0, 16); sw.Position = UDim2.new(1, -40, 0, 8)
    sw.BackgroundColor3 = initOn and RED or DARK3
    sw.Text = ""; sw.AutoButtonColor = false; sw.BorderSizePixel = 0
    sw.ZIndex = 90006; sw.Active = true; sw.Parent = card
    local swc = Instance.new("UICorner"); swc.CornerRadius = UDim.new(1, 0); swc.Parent = sw

    local knob = Instance.new("Frame")
    knob.Size = UDim2.new(0, 12, 0, 12)
    knob.Position = initOn and UDim2.new(1, -14, 0.5, -6) or UDim2.new(0, 2, 0.5, -6)
    knob.BackgroundColor3 = WHITE; knob.BorderSizePixel = 0
    knob.ZIndex = 90007; knob.Parent = sw
    local kc = Instance.new("UICorner"); kc.CornerRadius = UDim.new(1, 0); kc.Parent = knob

    local on = initOn or false
    local function toggle()
        on = not on
        sw.BackgroundColor3 = on and RED or DARK3
        knob.Position = on and UDim2.new(1, -14, 0.5, -6) or UDim2.new(0, 2, 0.5, -6)
        if callback then pcall(callback, on) end
    end
    sw.MouseButton1Click:Connect(toggle)
    return card
end

-- QUICK
local qs = Instance.new("ScrollingFrame")
qs.Size = UDim2.new(1, 0, 1, 0); qs.BackgroundTransparency = 1
qs.BorderSizePixel = 0; qs.ScrollBarThickness = 4; qs.ScrollBarImageColor3 = RED
qs.CanvasSize = UDim2.new(0, 0, 0, 400); qs.ZIndex = 90005; qs.Parent = pages.quick
makeModule(qs, "Auto Respawn", "Respawn ke CP aman", 4, 0, function(v) state.autoRespawn = v end, true)
makeModule(qs, "ESP Players", "Highlight + garis player", 4, 192, function(v) state.espOn = v; refreshESP() end, false)
makeModule(qs, "Free Fly", "Terbang camera-relative", 64, 0, function(v) if v then startFly() else stopFly() end end, false)
makeModule(qs, "Kill Aura", "Damage + pental jauh", 64, 192, function(v) if v then startKillAura() else stopKillAura() end end, false)
makeModule(qs, "Anti-AFK", "Cegah kick idle", 124, 0, function(v) state.antiAfk = v end, true)
makeModule(qs, "Long Jump", "Lompat tinggi", 124, 192, function(v) state.longjumpEnabled = v; applyLongJump() end, false)
makeModule(qs, "Spam Jump", "Spam makin tinggi", 184, 0, function(v) if v then startSpamJump() else stopSpamJump() end end, false)
makeModule(qs, "AutoWalk AI", "Jalan ikut jalur rekam", 184, 192, function(v) if v then startAutoWalkDefault() else stopAutoWalkDefault() end end, false)

-- TELEPORT
local ts = Instance.new("ScrollingFrame")
ts.Size = UDim2.new(1, 0, 1, 0); ts.BackgroundTransparency = 1
ts.BorderSizePixel = 0; ts.ScrollBarThickness = 4; ts.ScrollBarImageColor3 = RED
ts.CanvasSize = UDim2.new(0, 0, 0, 300); ts.ZIndex = 90005; ts.Parent = pages.tp
local tpIn = Instance.new("TextBox")
tpIn.Size = UDim2.new(0, 235, 0, 24); tpIn.Position = UDim2.new(0, 0, 0, 8)
tpIn.BackgroundColor3 = DARK3; tpIn.TextColor3 = WHITE
tpIn.PlaceholderText = "Nama player..."; tpIn.PlaceholderColor3 = GRAY
tpIn.Font = Enum.Font.Gotham; tpIn.TextSize = 10; tpIn.ZIndex = 90006; tpIn.Parent = ts
local tpc = Instance.new("UICorner"); tpc.CornerRadius = UDim.new(0, 8); tpc.Parent = tpIn
local tpB = Instance.new("TextButton")
tpB.Size = UDim2.new(0, 100, 0, 24); tpB.Position = UDim2.new(0, 243, 0, 8)
tpB.BackgroundColor3 = RED; tpB.TextColor3 = WHITE; tpB.Text = "TELEPORT"
tpB.Font = Enum.Font.GothamBold; tpB.TextSize = 9; tpB.BorderSizePixel = 0
tpB.ZIndex = 90006; tpB.Active = true; tpB.Parent = ts
local tpc2 = Instance.new("UICorner"); tpc2.CornerRadius = UDim.new(0, 8); tpc2.Parent = tpB

local function teleportToPlayer(name)
    if os.clock() - state.lastTp < CFG.TP_COOLDOWN then return false end
    local t = Players:FindFirstChild(name)
    if not t or not t.Character then return false end
    local trp = t.Character:FindFirstChild("HumanoidRootPart")
    local _, rp = getChar()
    if trp and rp then rp.CFrame = trp.CFrame + Vector3.new(0, 3, 0); state.lastTp = os.clock(); return true end
    return false
end
tpB.MouseButton1Click:Connect(function()
    if tpIn.Text ~= "" then
        if teleportToPlayer(tpIn.Text) then notify("TP ke " .. tpIn.Text) else notify("TP gagal") end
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

function refreshPlayerList()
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
                if teleportToPlayer(p.Name) then notify("TP ke " .. p.Name) end
            end)
            y = y + 28
        end
    end
    plist.CanvasSize = UDim2.new(0, 0, 0, y + 8)
end
Players.PlayerAdded:Connect(function() task.wait(0.5); refreshPlayerList() end)
Players.PlayerRemoving:Connect(function() task.wait(0.2); refreshPlayerList() end)

-- VISUAL
local vs = Instance.new("ScrollingFrame")
vs.Size = UDim2.new(1, 0, 1, 0); vs.BackgroundTransparency = 1
vs.BorderSizePixel = 0; vs.ScrollBarThickness = 4; vs.ScrollBarImageColor3 = RED
vs.CanvasSize = UDim2.new(0, 0, 0, 400); vs.ZIndex = 90005; vs.Parent = pages.visual
local themes = {"Realis", "MC Kentang", "Sakura", "Senja", "Malam", "Pagi", "Siang"}
for i, th in ipairs(themes) do
    makeModule(vs, "Tema " .. th, "Grafik " .. th,
        math.floor((i-1)/2) * 64, ((i-1)%2) * 192,
        function(v) if v then applyTheme(th) end end, false)
end

-- KILLER
local ks = Instance.new("ScrollingFrame")
ks.Size = UDim2.new(1, 0, 1, 0); ks.BackgroundTransparency = 1
ks.BorderSizePixel = 0; ks.ScrollBarThickness = 4; ks.ScrollBarImageColor3 = RED
ks.CanvasSize = UDim2.new(0, 0, 0, 400); ks.ZIndex = 90005; ks.Parent = pages.killer
makeModule(ks, "Kill Aura", "Damage + pental jauh", 4, 0, function(v) if v then startKillAura() else stopKillAura() end end, false)
makeModule(ks, "Auto Claim", "Ambil ClickDetector + Prompt", 4, 192, function(v) if v then autoClaim() end end, false)
makeModule(ks, "Unlock Items", "Unlock objek unlockable", 64, 0, function(v) if v then unlockItems() end end, false)

-- SURVIVAL
local ss = Instance.new("ScrollingFrame")
ss.Size = UDim2.new(1, 0, 1, 0); ss.BackgroundTransparency = 1
ss.BorderSizePixel = 0; ss.ScrollBarThickness = 4; ss.ScrollBarImageColor3 = RED
ss.CanvasSize = UDim2.new(0, 0, 0, 400); ss.ZIndex = 90005; ss.Parent = pages.survival
makeModule(ss, "Auto Respawn", "Respawn ke CP aman", 4, 0, function(v) state.autoRespawn = v end, true)
makeModule(ss, "Respawn Highest CP", "Selalu ke CP tertinggi", 4, 192, function(v) state.respawnToHighestCP = v end, true)
makeModule(ss, "Auto CP", "Jalan ke CP berikutnya", 64, 0, function(v) if v then startAutoCP() else stopAutoCP() end end, false)

-- AIM
local as = Instance.new("ScrollingFrame")
as.Size = UDim2.new(1, 0, 1, 0); as.BackgroundTransparency = 1
as.BorderSizePixel = 0; as.ScrollBarThickness = 4; as.ScrollBarImageColor3 = RED
as.CanvasSize = UDim2.new(0, 0, 0, 400); as.ZIndex = 90005; as.Parent = pages.aim
makeModule(as, "Kill Aura", "Damage terdekat", 4, 0, function(v) if v then startKillAura() else stopKillAura() end end, false)
makeModule(as, "ESP", "Highlight player", 4, 192, function(v) state.espOn = v; refreshESP() end, false)

-- UNIVERSAL
local us = Instance.new("ScrollingFrame")
us.Size = UDim2.new(1, 0, 1, 0); us.BackgroundTransparency = 1
us.BorderSizePixel = 0; us.ScrollBarThickness = 4; us.ScrollBarImageColor3 = RED
us.CanvasSize = UDim2.new(0, 0, 0, 400); us.ZIndex = 90005; us.Parent = pages.univ
makeModule(us, "Anti-AFK", "Cegah kick idle", 4, 0, function(v) state.antiAfk = v end, true)
makeModule(us, "Backup GitHub", "Ambil backup dari GitHub", 4, 192, function(v) if v then fetchBackupFromGithub(false) end end, false)

-- Dynamic Music Bar
local dynBar = Instance.new("Frame")
dynBar.Name = "CenchMusicBar"
dynBar.Size = UDim2.new(0, 280, 0, 40)
dynBar.Position = UDim2.new(0.5, -140, 0, 6)
dynBar.BackgroundColor3 = DARK2; dynBar.BackgroundTransparency = 0.08
dynBar.BorderSizePixel = 0; dynBar.Visible = false; dynBar.ZIndex = 300
dynBar.Parent = gui
local dbc2 = Instance.new("UICorner"); dbc2.CornerRadius = UDim.new(0, 12); dbc2.Parent = dynBar
local dbs = Instance.new("UIStroke"); dbs.Color = RED; dbs.Thickness = 1.5; dbs.Transparency = 0.3; dbs.Parent = dynBar
local albumFrame = Instance.new("Frame")
albumFrame.Size = UDim2.new(0, 30, 0, 30); albumFrame.Position = UDim2.new(0, 4, 0.5, -15)
albumFrame.BackgroundColor3 = DARK3; albumFrame.BorderSizePixel = 0
albumFrame.ZIndex = 301; albumFrame.Parent = dynBar
local afc = Instance.new("UICorner"); afc.CornerRadius = UDim.new(0, 6); afc.Parent = albumFrame
local albumImg = Instance.new("ImageLabel")
albumImg.Size = UDim2.new(1, 0, 1, 0); albumImg.BackgroundTransparency = 1; albumImg.Image = ""
albumImg.ZIndex = 302; albumImg.Parent = albumFrame
local aic = Instance.new("UICorner"); aic.CornerRadius = UDim.new(0, 6); aic.Parent = albumImg
local dynTitle = Instance.new("TextLabel")
dynTitle.Size = UDim2.new(1, -92, 0, 14); dynTitle.Position = UDim2.new(0, 40, 0, 4)
dynTitle.BackgroundTransparency = 1; dynTitle.Text = ""
dynTitle.TextColor3 = WHITE; dynTitle.Font = Enum.Font.GothamBold; dynTitle.TextSize = 9
dynTitle.TextXAlignment = Enum.TextXAlignment.Left; dynTitle.TextTruncate = Enum.TextTruncate.AtEnd
dynTitle.ZIndex = 302; dynTitle.Parent = dynBar
local dynSub = Instance.new("TextLabel")
dynSub.Size = UDim2.new(1, -92, 0, 12); dynSub.Position = UDim2.new(0, 40, 0, 20)
dynSub.BackgroundTransparency = 1; dynSub.Text = "Now Playing"
dynSub.TextColor3 = GRAY; dynSub.Font = Enum.Font.Gotham; dynSub.TextSize = 8
dynSub.TextXAlignment = Enum.TextXAlignment.Left; dynSub.ZIndex = 302; dynSub.Parent = dynBar
local dynProg = Instance.new("Frame")
dynProg.Size = UDim2.new(0, 0, 0, 2); dynProg.Position = UDim2.new(0, 0, 1, -2)
dynProg.BackgroundColor3 = RED; dynProg.BorderSizePixel = 0
dynProg.ZIndex = 303; dynProg.Parent = dynBar
local dynClose = Instance.new("TextButton")
dynClose.Size = UDim2.new(0, 18, 0, 18); dynClose.Position = UDim2.new(1, -22, 0.5, -9)
dynClose.BackgroundColor3 = RED_D; dynClose.TextColor3 = WHITE; dynClose.Text = "X"
dynClose.Font = Enum.Font.GothamBold; dynClose.TextSize = 9
dynClose.BorderSizePixel = 0; dynClose.ZIndex = 304; dynClose.Active = true; dynClose.Parent = dynBar
local dcc = Instance.new("UICorner"); dcc.CornerRadius = UDim.new(1, 0); dcc.Parent = dynClose
dynClose.MouseButton1Click:Connect(function() stopMusic(); dynBar.Visible = false end)

function updateDynamicBar(title, thumb)
    if title then
        dynBar.Visible = true; dynTitle.Text = title
        dynSub.Text = "Now Playing"
        if thumb and thumb ~= "" then pcall(function() albumImg.Image = thumb end)
        else albumImg.Image = "" end
    else
        dynBar.Visible = false; dynProg.Size = UDim2.new(0, 0, 0, 2)
    end
end
task.spawn(function()
    while true do
        task.wait(0.3)
        if state.musicSound and state.musicSound.IsPlaying then
            local t = state.musicSound.TimePosition
            local l = state.musicSound.TimeLength
            if l and l > 0 then
                local rel = math.clamp(t / l, 0, 1)
                dynProg.Size = UDim2.new(rel, 0, 0, 2)
            end
        end
    end
end)

-- TOGGLE PANEL (SINGLE CLICK)
local function togglePanel()
    panel.Visible = not panel.Visible
    if panel.Visible then
        selectCat("quick")
        panel.ZIndex = 90000
    end
end
dragBtn.MouseButton1Click:Connect(togglePanel)

-- Drag Tombol C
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

-- Drag Panel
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

-- Resize Panel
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
        local newW = math.clamp(startSize.X.Offset + delta.X, 380, 700)
        local newH = math.clamp(startSize.Y.Offset + delta.Y, 300, 520)
        panel.Size = UDim2.new(0, newW, 0, newH)
    end
end)
UserInputService.InputEnded:Connect(function(input)
    if resizingPanel and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
        resizingPanel = false
    end
end)

selectCat("quick")
refreshESP()
refreshPlayerList()
notify("Cench Tools v21 loaded")

player.CharacterAdded:Connect(function()
    task.wait(0.5)
    if state.espOn then refreshESP() end
    if state.flyEnabled then stopFly() end
end)
