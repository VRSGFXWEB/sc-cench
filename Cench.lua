-- CenchTools v11.0 -- 404hub UI Style + Sakura Theme + All Fix
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local VirtualUser = game:GetService("VirtualUser")
local HttpService = game:GetService("HttpService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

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
    PANEL_W = 560,
    PANEL_H = 460,
    -- Background sakura pink dari GitHub lu (ganti nama file sesuai upload lu)
    BG_URL = "https://raw.githubusercontent.com/VRSGFXWEB/sc-cench/refs/heads/main/sakura.png",
    BACKUP_URL = "https://raw.githubusercontent.com/VRSGFXWEB/sc-cench/refs/heads/main/backup.json",
    GITHUB_TOKEN = "",
    GITHUB_OWNER = "VRSGFXWEB",
    GITHUB_REPO = "sc-cench",
    GITHUB_PATH = "backup.json",
    DEFAULT_LONGJUMP = 50,
    DEFAULT_KILL_RADIUS = 30,
    DEFAULT_KILL_POWER = 150,
    DEFAULT_KILL_COOLDOWN = 0.3,
}

local state = {
    recording = false, running = false,
    currentFrames = {}, saved = {}, playlist = {},
    trailParts = {}, recordThread = nil, runThread = nil,
    antiAfk = true, espOn = false,
    espHighlights = {}, espLines = {},
    speed = CFG.BASE_SPEED, sunsetOn = false,
    lastTp = 0, menuOpen = false,
    autoRespawn = true, followPlayer = nil, followEnabled = false,
    flyEnabled = false, flyThread = nil, flySpeed = 60,
    musicResults = {}, musicPlaying = false, musicSound = nil,
    musicCurrent = nil, musicLoading = false,
    autoWalkRec = false, autoWalkRecTarget = nil, autoWalkRecThread = nil,
    autoWalkRecFrames = {}, autoWalkRunning = false,
    autoWalkRunThread = nil, autoWalkStopBtn = nil,
    autoWalkDefaultActive = false,
    cpPositions = {}, cpRequireJump = {}, cpSafePos = {},
    currentCP = 0, autoCPEnabled = false, autoCPThread = nil,
    autoCPMode = "Normal", autoCPBar = nil,
    lastSafePos = nil, lastSafeCF = nil, fallRecovering = false,
    respawnToHighestCP = true,
    copyTrailRec = false, copyTrailTarget = nil, copyTrailThread = nil,
    copyTrailFrames = {}, copyTrailRunning = false, copyTrailRunThread = nil,
    playerFalls = {}, topAntiJatuh = {},
    killAuraEnabled = false, killAuraThread = nil,
    killAuraRadius = CFG.DEFAULT_KILL_RADIUS, killAuraPower = CFG.DEFAULT_KILL_POWER,
    killAuraCooldown = CFG.DEFAULT_KILL_COOLDOWN,
    longjumpHeight = CFG.DEFAULT_LONGJUMP, longjumpEnabled = false,
    carryingRecord = false, carryTarget = nil, carryThread = nil, carryFrames = {},
    lastCarryNotif = 0,
    stats = { startTime = os.clock(), totalRecorded = 0, totalAutoWalk = 0, totalCP = 0, totalMusicPlayed = 0, totalKills = 0 },
    currentTheme = "Sakura",
}

local RED    = Color3.fromRGB(255, 70, 100)
local PINK   = Color3.fromRGB(255, 120, 150)
local PINK_D = Color3.fromRGB(180, 50, 80)
local DARK   = Color3.fromRGB(14, 14, 20)
local DARK2  = Color3.fromRGB(22, 22, 30)
local DARK3  = Color3.fromRGB(34, 34, 46)
local WHITE  = Color3.fromRGB(245, 245, 250)
local GRAY   = Color3.fromRGB(150, 150, 170)
local GREEN  = Color3.fromRGB(60, 180, 90)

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
            sg.Name = "CenchNotify"
            sg.ResetOnSpawn = false
            sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
            sg.Parent = player:WaitForChild("PlayerGui")
        end
        local old = sg:FindFirstChild("Toast")
        if old then old:Destroy() end
        local f = Instance.new("Frame")
        f.Name = "Toast"
        f.Size = UDim2.new(0, 300, 0, 44)
        f.Position = UDim2.new(0.5, -150, 0, 16)
        f.BackgroundColor3 = DARK2
        f.BackgroundTransparency = 0.08
        f.BorderSizePixel = 0
        f.ZIndex = 800
        f.Parent = sg
        local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 10); c.Parent = f
        local s = Instance.new("UIStroke"); s.Color = PINK; s.Thickness = 1.5; s.Parent = f
        local l = Instance.new("TextLabel")
        l.Size = UDim2.new(1, -16, 1, 0); l.Position = UDim2.new(0, 8, 0, 0)
        l.BackgroundTransparency = 1
        l.Text = text; l.TextColor3 = WHITE
        l.Font = Enum.Font.GothamBold; l.TextSize = 12
        l.ZIndex = 801
        l.Parent = f
        task.delay(2.5, function() if f and f.Parent then f:Destroy() end end)
    end)
end

-- Vector helpers
local function encVec(v) if not v then return nil end return {x=v.X, y=v.Y, z=v.Z} end
local function decVec(t) if not t then return nil end return Vector3.new(t.x or 0, t.y or 0, t.z or 0) end
local function encCF(cf) if not cf then return nil end return {pos=encVec(cf.Position), look=encVec(cf.LookVector)} end
local function decCF(t)
    if not t or not t.pos then return nil end
    local pos = decVec(t.pos)
    local look = decVec(t.look) or Vector3.new(0,0,-1)
    return CFrame.lookAt(pos, pos + look)
end

-- ================== ANTI-AFK ==================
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

-- ================== ESP ==================
local function buildESP(target)
    local c = target.Character
    if not c then return end
    if state.espHighlights[target] then
        state.espHighlights[target]:Destroy()
        state.espHighlights[target] = nil
    end
    local h = Instance.new("Highlight")
    h.Name = "Cench_ESP"; h.Adornee = c
    h.FillColor = PINK; h.FillTransparency = 0.65
    h.OutlineColor = WHITE; h.OutlineSize = 2
    h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    h.Parent = c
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
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= player then buildESP(p) end
    end
end

local function updateESPLines()
    if not state.espOn then return end
    local _, rp = getChar()
    if not rp then return end
    for _, line in pairs(state.espLines) do
        if line and line.Parent then line:Destroy() end
    end
    state.espLines = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= player and p.Character then
            local prp = p.Character:FindFirstChild("HumanoidRootPart")
            if prp then
                local a, b = rp.Position, prp.Position
                local mid = (a+b)/2
                local len = (a-b).Magnitude
                if len > 0.1 then
                    local part = Instance.new("Part")
                    part.Anchored = true; part.CanCollide = false
                    part.Material = Enum.Material.Neon
                    part.Color = PINK
                    part.Transparency = 0.6
                    part.Size = Vector3.new(0.12, 0.12, len)
                    part.CFrame = CFrame.lookAt(mid, b)
                    part.Parent = workspace
                    table.insert(state.espLines, part)
                end
            end
        end
    end
end
RunService.RenderStepped:Connect(function()
    if state.espOn then updateESPLines() end
end)

local function hookPlayerESP(p)
    if p == player then return end
    p.CharacterAdded:Connect(function()
        if state.espOn then task.wait(0.3); buildESP(p) end
    end)
end
Players.PlayerAdded:Connect(hookPlayerESP)
for _, p in ipairs(Players:GetPlayers()) do hookPlayerESP(p) end

-- ================== SPEED ==================
local function rampSpeed(target)
    task.spawn(function()
        local _, _, hum = getChar()
        if not hum then return end
        local from = hum.WalkSpeed
        for i = 1, 12 do
            if not hum.Parent then break end
            hum.WalkSpeed = from + (target - from) * (i/12)
            task.wait(0.04)
        end
        state.speed = target
    end)
end

-- ================== FLY (BODYVELOCITY + BODYGYRO) ==================
local function stopFly()
    state.flyEnabled = false
    if state.flyThread then task.cancel(state.flyThread); state.flyThread = nil end
    local _, rp, hum = getChar()
    if rp then
        local bv = rp:FindFirstChild("Cench_FlyVel"); if bv then bv:Destroy() end
        local bg = rp:FindFirstChild("Cench_FlyGyro"); if bg then bg:Destroy() end
    end
    if hum then
        hum.PlatformStand = false
        hum:ChangeState(Enum.HumanoidStateType.FallingDown)
    end
    notify("Fly OFF")
end

local function startFly()
    local _, rp, hum = getChar()
    if not rp or not hum then notify("Character tidak ada"); return end
    local oldV = rp:FindFirstChild("Cench_FlyVel"); if oldV then oldV:Destroy() end
    local oldG = rp:FindFirstChild("Cench_FlyGyro"); if oldG then oldG:Destroy() end

    local bv = Instance.new("BodyVelocity")
    bv.Name = "Cench_FlyVel"
    bv.MaxForce = Vector3.new(math.huge, math.huge, math.huge)
    bv.Velocity = Vector3.zero
    bv.Parent = rp

    local bg = Instance.new("BodyGyro")
    bg.Name = "Cench_FlyGyro"
    bg.MaxTorque = Vector3.new(math.huge, math.huge, math.huge)
    bg.P = 12000; bg.D = 500
    bg.CFrame = camera.CFrame
    bg.Parent = rp

    hum.PlatformStand = true
    state.flyEnabled = true
    notify("Fly ON")

    state.flyThread = task.spawn(function()
        while state.flyEnabled do
            task.wait(0.03)
            local _, rpp, hh = getChar()
            if not rpp or not hh then break end
            local v = rpp:FindFirstChild("Cench_FlyVel")
            local g = rpp:FindFirstChild("Cench_FlyGyro")
            if not v or not g then break end
            local camCF = camera.CFrame
            local move = hh.MoveDirection
            local dir = (camCF.LookVector * move.Z) + (camCF.RightVector * move.X)
            local up = UserInputService:IsKeyDown(Enum.KeyCode.Space) and 1 or 0
            local down = UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) and -1 or 0
            local vert = Vector3.new(0, (up + down), 0)
            local finalDir = dir + vert
            if finalDir.Magnitude > 0 then finalDir = finalDir.Unit end
            v.Velocity = finalDir * state.flySpeed
            g.CFrame = camCF
        end
        if state.flyEnabled then stopFly() end
    end)
end

-- ================== LONG JUMP ==================
local function applyLongJump()
    local _, _, hum = getChar()
    if not hum then return end
    if state.longjumpEnabled then
        hum.UseJumpPower = true
        hum.JumpPower = state.longjumpHeight
    else
        hum.JumpPower = 50
    end
end

-- ================== KILL AURA ==================
local function startKillAura()
    if state.killAuraThread then task.cancel(state.killAuraThread); state.killAuraThread = nil end
    state.killAuraEnabled = true
    notify("Kill Aura ON (radius " .. state.killAuraRadius .. ")")
    state.killAuraThread = task.spawn(function()
        while state.killAuraEnabled do
            task.wait(state.killAuraCooldown)
            local _, rp = getChar()
            if not rp then continue end
            for _, p in ipairs(Players:GetPlayers()) do
                if p ~= player and p.Character then
                    local prp = p.Character:FindFirstChild("HumanoidRootPart")
                    local phum = p.Character:FindFirstChildOfClass("Humanoid")
                    if prp and phum and phum.Health > 0 then
                        local dist = (prp.Position - rp.Position).Magnitude
                        if dist <= state.killAuraRadius then
                            -- damage + knockback jauh
                            pcall(function()
                                phum:TakeDamage(phum.MaxHealth)
                            end)
                            pcall(function()
                                local bv = Instance.new("BodyVelocity")
                                bv.MaxForce = Vector3.new(1e6, 1e6, 1e6)
                                bv.Velocity = (prp.Position - rp.Position).Unit * state.killAuraPower + Vector3.new(0, 80, 0)
                                bv.Parent = prp
                                task.delay(0.3, function() bv:Destroy() end)
                            end)
                            state.stats.totalKills = state.stats.totalKills + 1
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

-- ================== FOLLOW ==================
local followThread = nil
local function startFollow(targetName)
    if followThread then task.cancel(followThread); followThread = nil end
    state.followPlayer = targetName
    state.followEnabled = true
    followThread = task.spawn(function()
        while state.followEnabled do
            local t = Players:FindFirstChild(targetName)
            local _, rp, hum = getChar()
            if t and t.Character and rp and hum then
                local trp = t.Character:FindFirstChild("HumanoidRootPart")
                if trp and (trp.Position - rp.Position).Magnitude > CFG.FOLLOW_DISTANCE then
                    rp.CFrame = CFrame.new(trp.Position - trp.CFrame.LookVector * CFG.FOLLOW_DISTANCE + Vector3.new(0, 3, 0))
                end
            end
            task.wait(0.15)
        end
    end)
    notify("Following: " .. targetName)
end

local function stopFollow()
    state.followEnabled = false
    if followThread then task.cancel(followThread); followThread = nil end
    notify("Follow OFF")
end

-- ================== AUTO GENDONG DETECTOR ==================
-- Kalau ada player yang bawa kita (duduk/gendong), auto-record + save
local function checkCarry()
    local c, rp, hum = getChar()
    if not c or not rp then return end
    local carriedBy = nil
    for _, obj in ipairs(rp:GetChildren()) do
        if obj:IsA("Weld") or obj:IsA("Motor6D") or obj:IsA("Attachment") then
            local part0 = obj.Part0
            if part0 and part0.Parent and part0.Parent ~= c then
                local char = part0.Parent
                if char:FindFirstChildOfClass("Humanoid") then
                    local plr = Players:GetPlayerFromCharacter(char)
                    if plr and plr ~= player then
                        carriedBy = plr.Name
                        break
                    end
                end
            end
        end
    end
    -- juga cek SeatWeld
    if not carriedBy then
        local seat = c:FindFirstChildOfClass("Humanoid") and c.Humanoid.SeatPart
        if seat then
            local model = seat.Parent
            if model then
                local plr = Players:GetPlayerFromCharacter(model)
                if plr and plr ~= player then carriedBy = plr.Name end
            end
        end
    end

    if carriedBy then
        if not state.carryingRecord then
            state.carryingRecord = true
            state.carryTarget = carriedBy
            state.carryFrames = {}
            notify("Digendong oleh " .. carriedBy .. " — mulai record!")
            state.carryThread = task.spawn(function()
                while state.carryingRecord do
                    local _, rpp = getChar()
                    if rpp then
                        table.insert(state.carryFrames, {
                            pos = rpp.Position,
                            time = os.clock(),
                        })
                    end
                    task.wait(CFG.RECORD_INTERVAL)
                end
            end)
        end
    else
        if state.carryingRecord then
            state.carryingRecord = false
            if state.carryThread then task.cancel(state.carryThread); state.carryThread = nil end
            local target = state.carryTarget or "unknown"
            if #state.carryFrames >= 2 then
                local key = "GENDONG_" .. target
                state.saved[key] = { type = "autowalk", frames = state.carryFrames, target = target }
                state.stats.totalAutoWalk = state.stats.totalAutoWalk + 1
                if refreshSavedList then refreshSavedList() end
                if refreshAutoWalkList then refreshAutoWalkList() end
                notify("Turun! Tersimpan: " .. key .. " (" .. #state.carryFrames .. " frames)")
            else
                notify("Turun! Data gendong terlalu pendek")
            end
        end
    end
end
task.spawn(function()
    while true do
        task.wait(0.3)
        pcall(checkCarry)
    end
end)

-- ================== AUTOWALK AI ==================
local function hideAutoWalkStopBtn()
    if state.autoWalkStopBtn then pcall(function() state.autoWalkStopBtn:Destroy() end) state.autoWalkStopBtn = nil end
end

local function showAutoWalkStopBtn()
    hideAutoWalkStopBtn()
    local btn = Instance.new("TextButton")
    btn.Name = "CenchAWStop"
    btn.Size = UDim2.new(0, 140, 0, 40)
    btn.Position = UDim2.new(0.5, -70, 0, 80)
    btn.BackgroundColor3 = PINK_D
    btn.TextColor3 = WHITE
    btn.Text = "STOP AUTOWALK"
    btn.Font = Enum.Font.GothamBold; btn.TextSize = 12
    btn.BorderSizePixel = 0; btn.ZIndex = 700
    btn.Active = true; btn.AutoButtonColor = true
    btn.Parent = gui
    local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 10); c.Parent = btn
    local s = Instance.new("UIStroke"); s.Color = WHITE; s.Thickness = 1.5; s.Transparency = 0.4; s.Parent = btn
    btn.Activated:Connect(function() stopAutoWalkDefault() end)
    btn.MouseButton1Click:Connect(function() stopAutoWalkDefault() end)
    state.autoWalkStopBtn = btn
end

local function startAutoWalkDefault(frames)
    state.autoWalkDefaultActive = true
    notify("AutoWalk AI ON")
    showAutoWalkStopBtn()
    state.autoWalkRunThread = task.spawn(function()
        local f = frames
        if not f or #f < 2 then
            for name, data in pairs(state.saved) do
                if data.type == "autowalk" and #data.frames >= 2 then f = data.frames break end
            end
        end
        if not f or #f < 2 then notify("No AutoWalk data"); return end
        while state.autoWalkDefaultActive do
            local start = os.clock()
            local base = f[1].time
            local i = 1
            while state.autoWalkDefaultActive and i <= #f do
                local _, rp, hum = getChar()
                if not rp or not hum then break end
                if state.fallRecovering then
                    local nearIdx = i
                    local best = math.huge
                    for k = i, math.min(i + 20, #f) do
                        local fr = f[k]
                        local dest = fr.pos or fr.targetPos
                        if dest then
                            local d = (dest - rp.Position).Magnitude
                            if d < best then best = d; nearIdx = k end
                        end
                    end
                    local fr = f[nearIdx]
                    local dest = fr.pos or fr.targetPos
                    if dest and (dest - rp.Position).Magnitude > 2 then
                        local dir = (dest - rp.Position).Unit
                        hum:Move(dir, true)
                    else
                        state.fallRecovering = false
                        i = nearIdx
                        start = os.clock() - (f[i].time - base)
                    end
                    task.wait(0.05)
                else
                    local now = os.clock() - start
                    if now >= f[i].time - base then
                        local fr = f[i]
                        local dest = fr.pos or fr.targetPos
                        if dest then
                            local jitter = Vector3.new((math.random()-0.5)*CFG.JITTER, 0, (math.random()-0.5)*CFG.JITTER)
                            if (dest - rp.Position).Magnitude < 35 then
                                rp.CFrame = CFrame.new(dest + jitter)
                            else
                                local dir = (dest - rp.Position).Unit
                                hum:Move(dir, true)
                            end
                        end
                        i = i + 1
                    else
                        task.wait(0.01)
                    end
                end
            end
            if state.autoWalkDefaultActive then task.wait(0.5) end
        end
        state.autoWalkDefaultActive = false
        hideAutoWalkStopBtn()
        notify("AutoWalk AI OFF")
    end)
end

local function stopAutoWalkDefault()
    state.autoWalkDefaultActive = false
    if state.autoWalkRunThread then task.cancel(state.autoWalkRunThread); state.autoWalkRunThread = nil end
    hideAutoWalkStopBtn()
    local _, _, hum = getChar()
    if hum then hum:Move(Vector3.zero) end
    notify("AutoWalk AI OFF")
end

local function startAutoWalkRecord(targetName)
    if state.autoWalkRec then stopAutoWalkRecord() end
    state.autoWalkRec = true
    state.autoWalkRecTarget = targetName
    state.autoWalkRecFrames = {}
    notify("AutoWalk record: " .. targetName)
    state.autoWalkRecThread = task.spawn(function()
        while state.autoWalkRec do
            local _, rp = getChar()
            if rp then
                local t = Players:FindFirstChild(targetName)
                local trp = (t and t.Character) and t.Character:FindFirstChild("HumanoidRootPart") or nil
                table.insert(state.autoWalkRecFrames, {
                    pos = rp.Position,
                    targetPos = trp and trp.Position or nil,
                    offset = trp and (rp.Position - trp.Position) or Vector3.zero,
                    time = os.clock(),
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
    else
        notify("AutoWalk record terlalu pendek")
    end
end

local function runAutoWalk(savedName)
    local data = state.saved[savedName]
    if not data or data.type ~= "autowalk" then notify("AutoWalk tidak ditemukan"); return end
    startAutoWalkDefault(data.frames)
end

-- ================== COPY TRAIL ==================
local function startCopyTrail(targetName)
    if state.copyTrailRec then return end
    state.copyTrailRec = true
    state.copyTrailTarget = targetName
    state.copyTrailFrames = {}
    notify("Copy Trail: " .. targetName)
    state.copyTrailThread = task.spawn(function()
        while state.copyTrailRec do
            local t = Players:FindFirstChild(targetName)
            if t and t.Character then
                local trp = t.Character:FindFirstChild("HumanoidRootPart")
                if trp then
                    table.insert(state.copyTrailFrames, { pos = trp.Position, time = os.clock() })
                end
            end
            task.wait(CFG.RECORD_INTERVAL)
        end
    end)
end

local function stopCopyTrail()
    state.copyTrailRec = false
    if state.copyTrailThread then task.cancel(state.copyTrailThread); state.copyTrailThread = nil end
    local name = state.copyTrailTarget or "unknown"
    if #state.copyTrailFrames >= 2 then
        local key = "COPY_" .. name
        state.saved[key] = { type = "copytrail", frames = state.copyTrailFrames, target = name }
        if refreshSavedList then refreshSavedList() end
        notify("Saved " .. key .. " (" .. #state.copyTrailFrames .. " frames)")
    else
        notify("Copy Trail terlalu pendek")
    end
end

local function runCopyTrail(savedName)
    local data = state.saved[savedName]
    if not data or data.type ~= "copytrail" then notify("Copy Trail tidak ditemukan"); return end
    local frames = data.frames; if #frames < 2 then return end
    stopAutoWalkDefault()
    state.copyTrailRunning = true
    state.copyTrailRunThread = task.spawn(function()
        local start = os.clock(); local base = frames[1].time; local i = 1
        while state.copyTrailRunning and i <= #frames do
            local _, rp, hum = getChar()
            if not rp or not hum then break end
            local now = os.clock() - start
            if now >= frames[i].time - base then
                rp.CFrame = CFrame.new(frames[i].pos)
                i = i + 1
            else task.wait(0.01) end
        end
        state.copyTrailRunning = false
    end)
end

-- ================== AUTO RESPAWN ==================
local function saveSafePos()
    local _, rp = getChar()
    if rp then
        state.lastSafePos = rp.Position
        state.lastSafeCF = rp.CFrame
        if state.currentCP > 0 and rp.Position.Y > -50 then
            state.cpSafePos[state.currentCP] = rp.CFrame
        end
    end
end

local function getHighestCP()
    local maxCP = 0
    for i = 1, CFG.MAX_CP do if state.cpPositions[i] then maxCP = i end end
    return maxCP
end

local function getRespawnTarget()
    if state.respawnToHighestCP then
        local highest = getHighestCP()
        if highest > 0 and state.cpSafePos[highest] then return state.cpSafePos[highest], "CP " .. highest end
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
                    if not state.autoWalkDefaultActive then
                        task.wait(0.3)
                        state.fallRecovering = false
                    end
                end
            end
        end
    end
end)

-- ================== RECORD / REPLAY ==================
local function clearTrail()
    for _, p in ipairs(state.trailParts) do if p and p.Parent then p:Destroy() end end
    state.trailParts = {}
end

local function drawTrail(frames, color)
    clearTrail()
    if #frames < 2 then return end
    color = color or Color3.fromRGB(255, 100, 140)
    for i = 1, #frames - 1 do
        local a, b = frames[i].pos, frames[i+1].pos
        if a and b then
            local mid = (a+b)/2; local len = (a-b).Magnitude
            if len > 0.05 then
                local part = Instance.new("Part")
                part.Anchored = true; part.CanCollide = false
                part.Material = Enum.Material.Neon; part.Color = color
                part.Transparency = 0.25; part.Size = Vector3.new(0.35, 0.35, len)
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
        local start = os.clock(); local base = frames[1].time; local i = 1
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

-- ================== CP SYSTEM ==================
local function setCP(num, requireJump)
    local _, rp = getChar(); if not rp then return end
    if num < 1 or num > CFG.MAX_CP then return end
    state.cpPositions[num] = rp.CFrame
    state.cpRequireJump[num] = requireJump or false
    state.cpSafePos[num] = rp.CFrame
    if state.currentCP < num then state.currentCP = num end
    state.stats.totalCP = math.max(state.stats.totalCP, num)
    notify("CP " .. num .. " tersimpan" .. (requireJump and " (wajib lompat)" or ""))
end

local function teleportCP(num)
    if not state.cpPositions[num] then notify("CP " .. num .. " belum diset"); return end
    if num > 1 and not state.cpPositions[num-1] then
        notify("Harus set CP " .. (num-1) .. " dulu!")
        return
    end
    local _, rp = getChar()
    if rp then
        rp.CFrame = state.cpPositions[num] + Vector3.new(0, 3, 0)
        notify("TP ke CP " .. num)
    end
end

-- ================== AUTO CP (Normal/Instant + Progress Bar) ==================
local function showAutoCPBar()
    if state.autoCPBar then state.autoCPBar:Destroy() end
    local bar = Instance.new("Frame")
    bar.Name = "AutoCPBar"
    bar.Size = UDim2.new(0, 360, 0, 42)
    bar.Position = UDim2.new(0.5, -180, 0, 90)
    bar.BackgroundColor3 = DARK2
    bar.BackgroundTransparency = 0.05
    bar.BorderSizePixel = 0
    bar.ZIndex = 650
    bar.Parent = gui
    local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 12); c.Parent = bar
    local s = Instance.new("UIStroke"); s.Color = PINK; s.Thickness = 1.5; s.Parent = bar
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -100, 1, 0); lbl.Position = UDim2.new(0, 12, 0, 0)
    lbl.BackgroundTransparency = 1; lbl.Text = "Auto CP: CP 0/0"
    lbl.TextColor3 = WHITE; lbl.Font = Enum.Font.GothamBold; lbl.TextSize = 12
    lbl.TextXAlignment = Enum.TextXAlignment.Left; lbl.ZIndex = 651; lbl.Parent = bar
    local stopBtn = Instance.new("TextButton")
    stopBtn.Size = UDim2.new(0, 80, 0, 28); stopBtn.Position = UDim2.new(1, -90, 0.5, -14)
    stopBtn.BackgroundColor3 = PINK_D; stopBtn.TextColor3 = WHITE
    stopBtn.Text = "STOP"; stopBtn.Font = Enum.Font.GothamBold; stopBtn.TextSize = 11
    stopBtn.BorderSizePixel = 0; stopBtn.ZIndex = 652; stopBtn.Active = true; stopBtn.AutoButtonColor = true
    stopBtn.Parent = bar
    local sb = Instance.new("UICorner"); sb.CornerRadius = UDim.new(0, 8); sb.Parent = stopBtn
    stopBtn.Activated:Connect(function() stopAutoCP() end)
    stopBtn.MouseButton1Click:Connect(function() stopAutoCP() end)
    state.autoCPBar = bar
    return lbl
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
                    local targetCF = state.cpPositions[nxt]
                    if state.autoCPMode == "Instant" then
                        state.currentCP = nxt
                        rp.CFrame = targetCF + Vector3.new(0, 3, 0)
                        task.wait(0.4)
                    else -- Normal: jalan/lari ngikutin arah CP
                        local dest = targetCF.Position
                        local dist = (dest - rp.Position).Magnitude
                        local speed = state.speed > 0 and state.speed or 16
                        if dist > 3 then
                            local dir = (dest - rp.Position).Unit
                            hum:Move(dir, true)
                            rp.CFrame = CFrame.new(rp.Position, Vector3.new(dest.X, rp.Position.Y, dest.Z))
                        else
                            state.currentCP = nxt
                        end
                        task.wait(0.1)
                    end
                    if lbl and lbl.Parent then
                        lbl.Text = "Auto CP: CP " .. state.currentCP .. "/" .. getHighestCP() .. " (" .. state.autoCPMode .. ")"
                    end
                else
                    task.wait(0.5)
                end
            else
                task.wait(0.5)
            end
        end
    end)
end

local function stopAutoCP()
    state.autoCPEnabled = false
    if state.autoCPThread then task.cancel(state.autoCPThread); state.autoCPThread = nil end
    if state.autoCPBar then state.autoCPBar:Destroy(); state.autoCPBar = nil end
    local _, _, hum = getChar()
    if hum then hum:Move(Vector3.zero) end
    notify("Auto CP OFF")
end

-- ================== TELEPORT ==================
local function teleportToPlayer(name)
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

-- ================== GRAPHICS / THEMES ==================
local themeEffects = { cc = nil, atmo = nil, bloom = nil }
local function applyTheme(themeName)
    state.currentTheme = themeName
    -- hapus lama
    if themeEffects.cc then themeEffects.cc:Destroy(); themeEffects.cc = nil end
    if themeEffects.atmo then themeEffects.atmo:Destroy(); themeEffects.atmo = nil end
    if themeEffects.bloom then themeEffects.bloom:Destroy(); themeEffects.bloom = nil end

    local cc = Instance.new("ColorCorrectionEffect")
    cc.Name = "Cench_CC"
    cc.Parent = Lighting
    themeEffects.cc = cc

    local atmo = Instance.new("Atmosphere")
    atmo.Name = "Cench_Atmo"
    atmo.Parent = Lighting
    themeEffects.atmo = atmo

    local bloom = Instance.new("BloomEffect")
    bloom.Name = "Cench_Bloom"
    bloom.Parent = Lighting
    themeEffects.bloom = bloom

    if themeName == "Sakura" then
        Lighting.ClockTime = 14; Lighting.Brightness = 2
        cc.TintColor = Color3.fromRGB(255, 190, 210); cc.Saturation = 0.3; cc.Contrast = 0.1; cc.Brightness = 0.05
        atmo.Color = Color3.fromRGB(255, 180, 210); atmo.Decay = Color3.fromRGB(180, 100, 130)
        atmo.Density = 0.35; atmo.Offset = 0.2; atmo.Glare = 0.4; atmo.Haze = 1.8
        bloom.Intensity = 0.7; bloom.Size = 26; bloom.Threshold = 0.85
    elseif themeName == "Senja" then
        Lighting.ClockTime = 18; Lighting.Brightness = 1.5
        cc.TintColor = Color3.fromRGB(255, 180, 120); cc.Saturation = 0.25; cc.Contrast = 0.15
        atmo.Color = Color3.fromRGB(255, 170, 120); atmo.Decay = Color3.fromRGB(160, 90, 60)
        atmo.Density = 0.4; atmo.Glare = 0.3; atmo.Haze = 1.5
        bloom.Intensity = 0.6; bloom.Size = 24; bloom.Threshold = 0.9
    elseif themeName == "Malam" then
        Lighting.ClockTime = 0; Lighting.Brightness = 1
        cc.TintColor = Color3.fromRGB(150, 170, 255); cc.Saturation = 0.15; cc.Contrast = 0.2
        atmo.Color = Color3.fromRGB(40, 50, 90); atmo.Decay = Color3.fromRGB(20, 30, 60)
        atmo.Density = 0.3; atmo.Glare = 0.5; atmo.Haze = 0.8
        bloom.Intensity = 0.4; bloom.Size = 20; bloom.Threshold = 1.0
    elseif themeName == "Pagi" then
        Lighting.ClockTime = 7; Lighting.Brightness = 2.2
        cc.TintColor = Color3.fromRGB(255, 240, 220); cc.Saturation = 0.2
        atmo.Color = Color3.fromRGB(240, 230, 210); atmo.Decay = Color3.fromRGB(180, 160, 140)
        atmo.Density = 0.25; atmo.Glare = 0.2; atmo.Haze = 1.0
        bloom.Intensity = 0.3; bloom.Size = 18; bloom.Threshold = 1.0
    elseif themeName == "Siang" then
        Lighting.ClockTime = 12; Lighting.Brightness = 3
        cc.TintColor = Color3.fromRGB(255, 255, 255); cc.Saturation = 0.1
        atmo.Color = Color3.fromRGB(220, 230, 255); atmo.Decay = Color3.fromRGB(150, 160, 180)
        atmo.Density = 0.2; atmo.Glare = 0.1; atmo.Haze = 0.6
        bloom.Intensity = 0.2; bloom.Size = 16; bloom.Threshold = 1.1
    elseif themeName == "Neon" then
        Lighting.ClockTime = 2; Lighting.Brightness = 1.2
        cc.TintColor = Color3.fromRGB(120, 255, 220); cc.Saturation = 0.6; cc.Contrast = 0.25
        atmo.Color = Color3.fromRGB(80, 200, 255); atmo.Decay = Color3.fromRGB(100, 50, 200)
        atmo.Density = 0.4; atmo.Glare = 0.6; atmo.Haze = 1.2
        bloom.Intensity = 0.9; bloom.Size = 30; bloom.Threshold = 0.7
    end
    notify("Theme: " .. themeName)
end

-- ================== MUSIC FIX ==================
local function extractAudioUrl(track)
    if type(track) ~= "table" then return nil end
    local url = nil
    if track.data and track.data.url then url = track.data.url end
    url = url or track.url or track.audio or track.link or track.download
    if type(url) == "string" then
        url = url:gsub("%s+", "") -- buang spasi
    end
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
    if state.musicSound then
        pcall(function() state.musicSound:Stop(); state.musicSound:Destroy() end)
        state.musicSound = nil
    end
    local audioUrl = extractAudioUrl(track)
    local title = extractTitle(track)
    local thumb = extractThumb(track)
    if not audioUrl then notify("URL audio kosong"); return end
    local snd = Instance.new("Sound")
    snd.Name = "Cench_Music"
    snd.SoundId = audioUrl
    snd.Volume = 4
    snd.Looped = false
    snd.PlayOnRemove = false
    snd.Parent = SoundService
    state.musicSound = snd
    state.musicPlaying = true
    state.musicCurrent = track
    state.stats.totalMusicPlayed = state.stats.totalMusicPlayed + 1
    local ok = pcall(function() snd:Play() end)
    if not ok then
        -- retry sekali lagi dgn SoundId tanpa query
        local clean = audioUrl:match("^[^?]+")
        if clean then
            snd.SoundId = clean
            pcall(function() snd:Play() end)
        end
    end
    if updateDynamicBar then updateDynamicBar(title, thumb) end
    notify("Now playing: " .. title)
    snd.Ended:Connect(function()
        state.musicPlaying = false
        if updateDynamicBar then updateDynamicBar(nil, nil) end
    end)
end

local function stopMusic()
    if state.musicSound then
        pcall(function() state.musicSound:Stop(); state.musicSound:Destroy() end)
        state.musicSound = nil
    end
    state.musicPlaying = false
    if updateDynamicBar then updateDynamicBar(nil, nil) end
end

-- ================== AUTO CLAIM ==================
local function autoClaim()
    for _, obj in ipairs(workspace:GetDescendants()) do
        if obj:IsA("ClickDetector") then
            pcall(function() fireclickdetector(obj) end)
        elseif obj:IsA("ProximityPrompt") then
            pcall(function() if obj.Enabled then fireproximityprompt(obj) end end)
        end
    end
    notify("Auto Claim dijalankan")
end

local function unlockItems()
    for _, obj in ipairs(workspace:GetDescendants()) do
        if obj:IsA("Model") and obj.Name:lower():find("unlock") then
            pcall(function() if obj.SetLocked then obj:SetLocked(false) end end)
        end
    end
    notify("Unlock dijalankan")
end

-- ================== BACKUP / RESTORE ==================
local function serializeData()
    local savedEnc = {}
    for name, data in pairs(state.saved) do
        local framesEnc = {}
        for _, f in ipairs(data.frames) do
            table.insert(framesEnc, {
                pos = encVec(f.pos), targetPos = encVec(f.targetPos),
                offset = encVec(f.offset), jumped = f.jumped, time = f.time,
            })
        end
        savedEnc[name] = { type = data.type, target = data.target, frames = framesEnc }
    end
    local cpEnc = {}
    for i, cf in pairs(state.cpPositions) do cpEnc[tostring(i)] = encCF(cf) end
    local cpSafeEnc = {}
    for i, cf in pairs(state.cpSafePos) do cpSafeEnc[tostring(i)] = encCF(cf) end
    local cpJumpEnc = {}
    for i, v in pairs(state.cpRequireJump) do cpJumpEnc[tostring(i)] = v end
    return {
        saved = savedEnc, playlist = state.playlist,
        cpPositions = cpEnc, cpSafePos = cpSafeEnc, cpRequireJump = cpJumpEnc,
        stats = {
            totalRecorded = state.stats.totalRecorded,
            totalAutoWalk = state.stats.totalAutoWalk,
            totalCP = state.stats.totalCP,
            totalMusicPlayed = state.stats.totalMusicPlayed,
        },
    }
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
                        table.insert(frames, {
                            pos = decVec(f.pos),
                            targetPos = decVec(f.targetPos),
                            offset = decVec(f.offset) or Vector3.zero,
                            jumped = f.jumped or false,
                            time = f.time or os.clock(),
                        })
                    end
                end
                state.saved[name] = { type = d.type or "normal", target = d.target, frames = frames }
            end
        end
    end
    state.playlist = {}
    if type(data.playlist) == "table" then
        for _, item in ipairs(data.playlist) do
            if type(item) == "table" and item.track then table.insert(state.playlist, item) end
        end
    end
    state.cpPositions = {}; state.cpSafePos = {}; state.cpRequireJump = {}
    if type(data.cpPositions) == "table" then
        for k, v in pairs(data.cpPositions) do
            local idx = tonumber(k)
            if idx and type(v) == "table" then
                local cf = decCF(v); if cf then state.cpPositions[idx] = cf end
            end
        end
    end
    if type(data.cpSafePos) == "table" then
        for k, v in pairs(data.cpSafePos) do
            local idx = tonumber(k)
            if idx and type(v) == "table" then
                local cf = decCF(v); if cf then state.cpSafePos[idx] = cf end
            end
        end
    end
    if type(data.cpRequireJump) == "table" then
        for k, v in pairs(data.cpRequireJump) do
            local idx = tonumber(k)
            if idx then state.cpRequireJump[idx] = v and true or false end
        end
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
            if r then return r({Url=CFG.BACKUP_URL, Method="GET"}).Body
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
                    if not silent then notify("Backup dipulihkan dari GitHub!") end
                    return true
                end
            end
        end
        if not silent then notify("Gagal ambil backup GitHub") end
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
                notify("Data dipulihkan dari clipboard!")
                return
            end
        end
    end
    fetchBackupFromGithub(false)
end

task.spawn(function() task.wait(2); fetchBackupFromGithub(true) end)

-- ================== GUI 404HUB STYLE ==================
local gui = Instance.new("ScreenGui")
gui.Name = "CenchTools"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")

-- Floating toggle button
local vBtn = Instance.new("TextButton")
vBtn.Size = UDim2.new(0, 50, 0, 50)
vBtn.Position = UDim2.new(0, 16, 0, 16)
vBtn.BackgroundColor3 = PINK
vBtn.BackgroundTransparency = 0.1
vBtn.TextColor3 = WHITE
vBtn.Text = "C"
vBtn.Font = Enum.Font.GothamBlack
vBtn.TextSize = 22
vBtn.BorderSizePixel = 0
vBtn.ZIndex = 600
vBtn.Active = true
vBtn.AutoButtonColor = true
vBtn.Parent = gui
local vc = Instance.new("UICorner"); vc.CornerRadius = UDim.new(1, 0); vc.Parent = vBtn
local vstroke = Instance.new("UIStroke"); vstroke.Color = WHITE; vstroke.Thickness = 1.5; vstroke.Transparency = 0.3; vstroke.Parent = vBtn

-- Main Panel
local panel = Instance.new("Frame")
panel.Name = "MainPanel"
panel.Size = UDim2.new(0, CFG.PANEL_W, 0, CFG.PANEL_H)
panel.Position = UDim2.new(0, 76, 0, 16)
panel.BackgroundColor3 = DARK
panel.BackgroundTransparency = 0.08
panel.BorderSizePixel = 0
panel.Visible = false
panel.ZIndex = 50
panel.Active = true
panel.Parent = gui
local pc = Instance.new("UICorner"); pc.CornerRadius = UDim.new(0, 16); pc.Parent = panel
local pstroke = Instance.new("UIStroke"); pstroke.Color = PINK; pstroke.Thickness = 1.5; pstroke.Transparency = 0.4; pstroke.Parent = panel

-- Background Image (Sakura pink)
local bgImg = Instance.new("ImageLabel")
bgImg.Size = UDim2.new(1, 0, 1, 0)
bgImg.BackgroundTransparency = 1
bgImg.Image = CFG.BG_URL
bgImg.ScaleType = Enum.ScaleType.Crop
bgImg.ImageTransparency = 0.35
bgImg.ZIndex = 51
bgImg.Parent = panel
local bgc = Instance.new("UICorner"); bgc.CornerRadius = UDim.new(0, 16); bgc.Parent = bgImg
-- fallback gradient jika gambar gagal
local bgFallback = Instance.new("Frame")
bgFallback.Size = UDim2.new(1, 0, 1, 0)
bgFallback.BackgroundColor3 = Color3.fromRGB(30, 15, 25)
bgFallback.BackgroundTransparency = 0.2
bgFallback.BorderSizePixel = 0
bgFallback.ZIndex = 50
bgFallback.Parent = panel
local bfc = Instance.new("UICorner"); bfc.CornerRadius = UDim.new(0, 16); bfc.Parent = bgFallback

-- Top bar (header)
local header = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 44)
header.BackgroundColor3 = DARK2
header.BackgroundTransparency = 0.15
header.BorderSizePixel = 0
header.ZIndex = 55
header.Active = true
header.Parent = panel
local hc = Instance.new("UICorner"); hc.CornerRadius = UDim.new(0, 16); hc.Parent = header

local logo = Instance.new("TextLabel")
logo.Size = UDim2.new(0, 32, 0, 32)
logo.Position = UDim2.new(0, 8, 0, 6)
logo.BackgroundTransparency = 1
logo.Text = "C"; logo.TextColor3 = PINK
logo.TextSize = 22; logo.Font = Enum.Font.GothamBlack
logo.ZIndex = 56; logo.Parent = header

local title = Instance.new("TextLabel")
title.Size = UDim2.new(0, 140, 0, 18)
title.Position = UDim2.new(0, 44, 0, 6)
title.BackgroundTransparency = 1
title.Text = "cenchTools"; title.TextColor3 = WHITE
title.Font = Enum.Font.GothamBold; title.TextSize = 14
title.TextXAlignment = Enum.TextXAlignment.Left
title.ZIndex = 56; title.Parent = header

local ver = Instance.new("TextLabel")
ver.Size = UDim2.new(0, 100, 0, 12)
ver.Position = UDim2.new(0, 44, 0, 24)
ver.BackgroundTransparency = 1
ver.Text = "v11.0 | Sakura"; ver.TextColor3 = GRAY
ver.Font = Enum.Font.Gotham; ver.TextSize = 9
ver.TextXAlignment = Enum.TextXAlignment.Left
ver.ZIndex = 56; ver.Parent = header

-- Search bar
local searchBox = Instance.new("TextBox")
searchBox.Size = UDim2.new(0, 180, 0, 28)
searchBox.Position = UDim2.new(0, 150, 0, 8)
searchBox.BackgroundColor3 = DARK3
searchBox.BackgroundTransparency = 0.1
searchBox.TextColor3 = WHITE
searchBox.PlaceholderText = "Search modules..."
searchBox.PlaceholderColor3 = GRAY
searchBox.Font = Enum.Font.Gotham
searchBox.TextSize = 11
searchBox.Text = ""
searchBox.ZIndex = 56
searchBox.Active = true
searchBox.Parent = header
local sbc = Instance.new("UICorner"); sbc.CornerRadius = UDim.new(0, 8); sbc.Parent = searchBox

-- Window controls
local minBtn = Instance.new("TextButton")
minBtn.Size = UDim2.new(0, 24, 0, 24)
minBtn.Position = UDim2.new(1, -58, 0.5, -12)
minBtn.BackgroundColor3 = DARK3
minBtn.TextColor3 = WHITE; minBtn.Text = "-"
minBtn.Font = Enum.Font.GothamBold; minBtn.TextSize = 14
minBtn.BorderSizePixel = 0; minBtn.ZIndex = 56
minBtn.Active = true; minBtn.AutoButtonColor = true
minBtn.Parent = header
local mnbc = Instance.new("UICorner"); mnbc.CornerRadius = UDim.new(0, 6); mnbc.Parent = minBtn
minBtn.Activated:Connect(function() panel.Visible = false end)
minBtn.MouseButton1Click:Connect(function() panel.Visible = false end)

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0, 24, 0, 24)
closeBtn.Position = UDim2.new(1, -30, 0.5, -12)
closeBtn.BackgroundColor3 = PINK_D
closeBtn.TextColor3 = WHITE; closeBtn.Text = "X"
closeBtn.Font = Enum.Font.GothamBold; closeBtn.TextSize = 11
closeBtn.BorderSizePixel = 0; closeBtn.ZIndex = 56
closeBtn.Active = true; closeBtn.AutoButtonColor = true
closeBtn.Parent = header
local cbc = Instance.new("UICorner"); cbc.CornerRadius = UDim.new(0, 6); cbc.Parent = closeBtn
closeBtn.Activated:Connect(function() panel.Visible = false end)
closeBtn.MouseButton1Click:Connect(function() panel.Visible = false end)

-- Resize handle
local resizeHandle = Instance.new("Frame")
resizeHandle.Size = UDim2.new(0, 16, 0, 16)
resizeHandle.Position = UDim2.new(1, -16, 1, -16)
resizeHandle.BackgroundColor3 = PINK
resizeHandle.BackgroundTransparency = 0.4
resizeHandle.BorderSizePixel = 0
resizeHandle.ZIndex = 60
resizeHandle.Active = true
resizeHandle.Parent = panel
local rhc = Instance.new("UICorner"); rhc.CornerRadius = UDim.new(0, 4); rhc.Parent = resizeHandle

-- Sidebar kategori
local sidebar = Instance.new("Frame")
sidebar.Size = UDim2.new(0, 130, 1, -44)
sidebar.Position = UDim2.new(0, 0, 0, 44)
sidebar.BackgroundColor3 = DARK2
sidebar.BackgroundTransparency = 0.2
sidebar.BorderSizePixel = 0
sidebar.ZIndex = 55
sidebar.Parent = panel

local categories = {
    { id = "quick",   icon = "#", name = "All Modules", count = 9 },
    { id = "teleport", icon = "T", name = "Teleports", count = 3 },
    { id = "visual",  icon = "V", name = "Visuals", count = 5 },
    { id = "killer",  icon = "K", name = "Killer", count = 4 },
    { id = "survival", icon = "S", name = "Survival", count = 4 },
    { id = "aim",     icon = "A", name = "Aim", count = 2 },
    { id = "universal", icon = "U", name = "Universal", count = 6 },
}
local catButtons = {}
local contentHolder = Instance.new("Frame")
contentHolder.Size = UDim2.new(1, -134, 1, -48)
contentHolder.Position = UDim2.new(0, 132, 0, 46)
contentHolder.BackgroundTransparency = 1
contentHolder.ZIndex = 56
contentHolder.Parent = panel

local catScroll = Instance.new("ScrollingFrame")
catScroll.Size = UDim2.new(1, -4, 1, -4)
catScroll.Position = UDim2.new(0, 2, 0, 2)
catScroll.BackgroundTransparency = 1
catScroll.BorderSizePixel = 0
catScroll.ScrollBarThickness = 0
catScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
catScroll.ZIndex = 56
catScroll.Parent = sidebar

local pages = {}
for _, cat in ipairs(categories) do
    local f = Instance.new("Frame")
    f.Size = UDim2.new(1, 0, 1, 0)
    f.BackgroundTransparency = 1
    f.Visible = false
    f.ZIndex = 57
    f.Parent = contentHolder
    pages[cat.id] = f
end

local function selectCategory(id)
    for k, p in pairs(pages) do p.Visible = (k == id) end
    for k, b in pairs(catButtons) do
        b.BackgroundColor3 = (k == id) and PINK or DARK3
        b.TextColor3 = (k == id) and WHITE or GRAY
    end
end

for i, cat in ipairs(categories) do
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1, -4, 0, 32)
    b.Position = UDim2.new(0, 2, 0, 4 + (i-1)*36)
    b.BackgroundColor3 = DARK3
    b.TextColor3 = GRAY
    b.Text = "  " .. cat.icon .. "  " .. cat.name
    b.Font = Enum.Font.GothamBold
    b.TextSize = 10
    b.TextXAlignment = Enum.TextXAlignment.Left
    b.BorderSizePixel = 0
    b.ZIndex = 57
    b.Active = true
    b.AutoButtonColor = true
    b.Parent = catScroll
    local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 8); c.Parent = b
    b.Activated:Connect(function() selectCategory(cat.id) end)
    b.MouseButton1Click:Connect(function() selectCategory(cat.id) end)
    catButtons[cat.id] = b
end

-- Helper: grid card module
local function makeModule(parent, title, desc, yPos, xPos, callback, toggleState)
    local card = Instance.new("Frame")
    card.Size = UDim2.new(0, 190, 0, 56)
    card.Position = UDim2.new(0, xPos, 0, yPos)
    card.BackgroundColor3 = DARK2
    card.BackgroundTransparency = 0.15
    card.BorderSizePixel = 0
    card.ZIndex = 58
    card.Parent = parent
    local rc = Instance.new("UICorner"); rc.CornerRadius = UDim.new(0, 10); rc.Parent = card
    local st = Instance.new("UIStroke"); st.Color = PINK; st.Thickness = 0.5; st.Transparency = 0.7; st.Parent = card

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -50, 0, 16)
    lbl.Position = UDim2.new(0, 10, 0, 6)
    lbl.BackgroundTransparency = 1
    lbl.Text = title
    lbl.TextColor3 = WHITE
    lbl.Font = Enum.Font.GothamBold
    lbl.TextSize = 11
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.ZIndex = 59
    lbl.Parent = card

    local descLbl = Instance.new("TextLabel")
    descLbl.Size = UDim2.new(1, -20, 0, 24)
    descLbl.Position = UDim2.new(0, 10, 0, 24)
    descLbl.BackgroundTransparency = 1
    descLbl.Text = desc
    descLbl.TextColor3 = GRAY
    descLbl.Font = Enum.Font.Gotham
    descLbl.TextSize = 8
    descLbl.TextXAlignment = Enum.TextXAlignment.Left
    descLbl.TextWrapped = true
    descLbl.ZIndex = 59
    descLbl.Parent = card

    local sw = Instance.new("TextButton")
    sw.Size = UDim2.new(0, 32, 0, 16)
    sw.Position = UDim2.new(1, -42, 0, 8)
    sw.BackgroundColor3 = toggleState and PINK or DARK3
    sw.Text = ""
    sw.AutoButtonColor = false
    sw.BorderSizePixel = 0
    sw.ZIndex = 59
    sw.Active = true
    sw.Parent = card
    local swc = Instance.new("UICorner"); swc.CornerRadius = UDim.new(1, 0); swc.Parent = sw

    local knob = Instance.new("Frame")
    knob.Size = UDim2.new(0, 12, 0, 12)
    knob.Position = toggleState and UDim2.new(1, -14, 0.5, -6) or UDim2.new(0, 2, 0.5, -6)
    knob.BackgroundColor3 = WHITE
    knob.BorderSizePixel = 0
    knob.ZIndex = 60
    knob.Parent = sw
    local kc = Instance.new("UICorner"); kc.CornerRadius = UDim.new(1, 0); kc.Parent = knob

    local on = toggleState or false
    local function toggle()
        on = not on
        sw.BackgroundColor3 = on and PINK or DARK3
        knob.Position = on and UDim2.new(1, -14, 0.5, -6) or UDim2.new(0, 2, 0.5, -6)
        if callback then callback(on) end
    end
    sw.Activated:Connect(toggle)
    sw.MouseButton1Click:Connect(toggle)
    card.Activated:Connect(toggle)
    card.MouseButton1Click:Connect(toggle)
    return card
end

-- ===== PAGE: QUICK (All Modules) =====
local pQuick = pages.quick
local quickScroll = Instance.new("ScrollingFrame")
quickScroll.Size = UDim2.new(1, 0, 1, 0)
quickScroll.BackgroundTransparency = 1
quickScroll.BorderSizePixel = 0
quickScroll.ScrollBarThickness = 4
quickScroll.ScrollBarImageColor3 = PINK
quickScroll.CanvasSize = UDim2.new(0, 0, 0, 400)
quickScroll.ZIndex = 58
quickScroll.Parent = pQuick

makeModule(quickScroll, "Auto Respawn", "Respawn ke CP tertinggi saat jatuh", 4, 0, function(v)
    state.autoRespawn = v
end, true)
makeModule(quickScroll, "AutoWalk AI", "Jalan otomatis ikut jalur rekaman", 4, 200, function(v)
    if v then startAutoWalkDefault() else stopAutoWalkDefault() end
end, false)
makeModule(quickScroll, "ESP Players", "Highlight semua player + garis", 66, 0, function(v)
    state.espOn = v; refreshESP()
end, false)
makeModule(quickScroll, "Free Fly", "Terbang analog camera-relative", 66, 200, function(v)
    if v then startFly() else stopFly() end
end, false)
makeModule(quickScroll, "Kill Aura", "Damage + knockback player terdekat", 128, 0, function(v)
    if v then startKillAura() else stopKillAura() end
end, false)
makeModule(quickScroll, "Auto CP", "Jalan ke CP sesuai urutan", 128, 200, function(v)
    if v then startAutoCP() else stopAutoCP() end
end, false)
makeModule(quickScroll, "Anti-AFK", "Cegah kick idle", 190, 0, function(v)
    state.antiAfk = v
end, true)
makeModule(quickScroll, "Long Jump", "Lompat lebih tinggi", 190, 200, function(v)
    state.longjumpEnabled = v; applyLongJump()
end, false)

-- ===== PAGE: TELEPORT =====
local pTP = pages.teleport
local tpScroll = Instance.new("ScrollingFrame")
tpScroll.Size = UDim2.new(1, 0, 1, 0)
tpScroll.BackgroundTransparency = 1
tpScroll.BorderSizePixel = 0
tpScroll.ScrollBarThickness = 4
tpScroll.ScrollBarImageColor3 = PINK
tpScroll.CanvasSize = UDim2.new(0, 0, 0, 400)
tpScroll.ZIndex = 58
tpScroll.Parent = pTP

local tpInput = Instance.new("TextBox")
tpInput.Size = UDim2.new(0, 250, 0, 26)
tpInput.Position = UDim2.new(0, 0, 0, 8)
tpInput.BackgroundColor3 = DARK3
tpInput.TextColor3 = WHITE
tpInput.PlaceholderText = "Nama player..."
tpInput.PlaceholderColor3 = GRAY
tpInput.Font = Enum.Font.Gotham; tpInput.TextSize = 10
tpInput.ZIndex = 59; tpInput.Parent = tpScroll
local tic = Instance.new("UICorner"); tic.CornerRadius = UDim.new(0, 8); tic.Parent = tpInput

local tpBtn = Instance.new("TextButton")
tpBtn.Size = UDim2.new(0, 100, 0, 26)
tpBtn.Position = UDim2.new(0, 258, 0, 8)
tpBtn.BackgroundColor3 = PINK
tpBtn.TextColor3 = WHITE; tpBtn.Text = "TELEPORT"
tpBtn.Font = Enum.Font.GothamBold; tpBtn.TextSize = 10
tpBtn.BorderSizePixel = 0; tpBtn.ZIndex = 59
tpBtn.Active = true; tpBtn.AutoButtonColor = true
tpBtn.Parent = tpScroll
local tbc = Instance.new("UICorner"); tbc.CornerRadius = UDim.new(0, 8); tbc.Parent = tpBtn
tpBtn.Activated:Connect(function()
    if tpInput.Text ~= "" then
        if teleportToPlayer(tpInput.Text) then notify("TP ke " .. tpInput.Text)
        else notify("TP gagal") end
    end
end)
tpBtn.MouseButton1Click:Connect(function()
    if tpInput.Text ~= "" then
        if teleportToPlayer(tpInput.Text) then notify("TP ke " .. tpInput.Text)
        else notify("TP gagal") end
    end
end)

-- Player list grid
local pListFrame = Instance.new("Frame")
pListFrame.Size = UDim2.new(1, -8, 0, 140)
pListFrame.Position = UDim2.new(0, 0, 0, 44)
pListFrame.BackgroundColor3 = DARK2
pListFrame.BackgroundTransparency = 0.15
pListFrame.BorderSizePixel = 0
pListFrame.ZIndex = 58
pListFrame.Parent = tpScroll
local plfc = Instance.new("UICorner"); plfc.CornerRadius = UDim.new(0, 10); plfc.Parent = pListFrame

local plist = Instance.new("ScrollingFrame")
plist.Size = UDim2.new(1, -8, 1, -8); plist.Position = UDim2.new(0, 4, 0, 4)
plist.BackgroundTransparency = 1; plist.BorderSizePixel = 0
plist.ScrollBarThickness = 4; plist.ScrollBarImageColor3 = PINK
plist.CanvasSize = UDim2.new(0, 0, 0, 0); plist.ZIndex = 59; plist.Parent = pListFrame

local function refreshPlayerList()
    for _, c in ipairs(plist:GetChildren()) do c:Destroy() end
    local y = 0
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= player then
            local row = Instance.new("Frame")
            row.Size = UDim2.new(1, -4, 0, 26); row.Position = UDim2.new(0, 2, 0, y)
            row.BackgroundColor3 = DARK3; row.BorderSizePixel = 0
            row.ZIndex = 60; row.Parent = plist
            local rc = Instance.new("UICorner"); rc.CornerRadius = UDim.new(0, 6); rc.Parent = row
            local lbl = Instance.new("TextLabel")
            lbl.Size = UDim2.new(1, -90, 1, 0); lbl.Position = UDim2.new(0, 6, 0, 0)
            lbl.BackgroundTransparency = 1; lbl.Text = p.Name
            lbl.TextColor3 = WHITE; lbl.Font = Enum.Font.Gotham
            lbl.TextSize = 9; lbl.TextXAlignment = Enum.TextXAlignment.Left
            lbl.ZIndex = 61; lbl.Parent = row

            local tpB = Instance.new("TextButton")
            tpB.Size = UDim2.new(0, 38, 0, 18); tpB.Position = UDim2.new(1, -84, 0.5, -9)
            tpB.BackgroundColor3 = PINK; tpB.TextColor3 = WHITE; tpB.Text = "TP"
            tpB.Font = Enum.Font.GothamBold; tpB.TextSize = 8
            tpB.BorderSizePixel = 0; tpB.ZIndex = 61; tpB.Active = true
            tpB.Parent = row
            local tpb = Instance.new("UICorner"); tpb.CornerRadius = UDim.new(0, 4); tpb.Parent = tpB
            tpB.Activated:Connect(function()
                if teleportToPlayer(p.Name) then notify("TP ke " .. p.Name)
            end)
            tpB.MouseButton1Click:Connect(function()
                if teleportToPlayer(p.Name) then notify("TP ke " .. p.Name)
            end)

            local flwB = Instance.new("TextButton")
            flwB.Size = UDim2.new(0, 38, 0, 18); flwB.Position = UDim2.new(1, -42, 0.5, -9)
            flwB.BackgroundColor3 = GREEN; flwB.TextColor3 = WHITE; flwB.Text = "FLW"
            flwB.Font = Enum.Font.GothamBold; flwB.TextSize = 8
            flwB.BorderSizePixel = 0; flwB.ZIndex = 61; flwB.Active = true
            flwB.Parent = row
            local flb = Instance.new("UICorner"); flb.CornerRadius = UDim.new(0, 4); flb.Parent = flwB
            flwB.Activated:Connect(function() startFollow(p.Name) end)
            flwB.MouseButton1Click:Connect(function() startFollow(p.Name) end)

            y = y + 30
        end
    end
    plist.CanvasSize = UDim2.new(0, 0, 0, y + 8)
end
Players.PlayerAdded:Connect(function() task.wait(0.5); refreshPlayerList() end)
Players.PlayerRemoving:Connect(function() task.wait(0.2); refreshPlayerList() end)
task.spawn(function() task.wait(1); refreshPlayerList() end)

-- ===== PAGE: VISUAL =====
local pVis = pages.visual
local visScroll = Instance.new("ScrollingFrame")
visScroll.Size = UDim2.new(1, 0, 1, 0)
visScroll.BackgroundTransparency = 1
visScroll.BorderSizePixel = 0
visScroll.ScrollBarThickness = 4
visScroll.ScrollBarImageColor3 = PINK
visScroll.CanvasSize = UDim2.new(0, 0, 0, 400)
visScroll.ZIndex = 58
visScroll.Parent = pVis

local themes = {"Sakura", "Senja", "Malam", "Pagi", "Siang", "Neon"}
for i, th in ipairs(themes) do
    makeModule(visScroll, "Tema " .. th, "Grafik " .. th, ((i-1) % 2) * 62, math.floor((i-1)/2) * 200, function(v)
        if v then applyTheme(th) end
    end, false)
end

-- ===== PAGE: KILLER =====
local pKiller = pages.killer
local kilScroll = Instance.new("ScrollingFrame")
kilScroll.Size = UDim2.new(1, 0, 1, 0)
kilScroll.BackgroundTransparency = 1
kilScroll.BorderSizePixel = 0
kilScroll.ScrollBarThickness = 4
kilScroll.ScrollBarImageColor3 = PINK
kilScroll.CanvasSize = UDim2.new(0, 0, 0, 400)
kilScroll.ZIndex = 58
kilScroll.Parent = pKiller

makeModule(kilScroll, "Kill Aura", "Damage + knockback jauh", 4, 0, function(v)
    if v then startKillAura() else stopKillAura() end
end, false)
makeModule(kilScroll, "Auto Claim", "Ambil semua ClickDetector + Prompt", 4, 200, function(v)
    if v then autoClaim() end
end, false)
makeModule(kilScroll, "Unlock Items", "Coba unlock semua objek unlockable", 66, 0, function(v)
    if v then unlockItems() end
end, false)

-- ===== PAGE: SURVIVAL =====
local pSurv = pages.survival
local survScroll = Instance.new("ScrollingFrame")
survScroll.Size = UDim2.new(1, 0, 1, 0)
survScroll.BackgroundTransparency = 1
survScroll.BorderSizePixel = 0
survScroll.ScrollBarThickness = 4
survScroll.ScrollBarImageColor3 = PINK
survScroll.CanvasSize = UDim2.new(0, 0, 0, 400)
survScroll.ZIndex = 58
survScroll.Parent = pSurv

makeModule(survScroll, "Auto Respawn", "Respawn ke CP tertinggi", 4, 0, function(v)
    state.autoRespawn = v
end, true)
makeModule(survScroll, "Respawn Highest CP", "Selalu ke CP tertinggi", 4, 200, function(v)
    state.respawnToHighestCP = v
end, true)
makeModule(survScroll, "Auto CP", "Jalan ke CP berikutnya", 66, 0, function(v)
    if v then startAutoCP() else stopAutoCP() end
end, false)

-- ===== PAGE: AIM =====
local pAim = pages.aim
local aimScroll = Instance.new("ScrollingFrame")
aimScroll.Size = UDim2.new(1, 0, 1, 0)
aimScroll.BackgroundTransparency = 1
aimScroll.BorderSizePixel = 0
aimScroll.ScrollBarThickness = 4
aimScroll.ScrollBarImageColor3 = PINK
aimScroll.CanvasSize = UDim2.new(0, 0, 0, 400)
aimScroll.ZIndex = 58
aimScroll.Parent = pAim

makeModule(aimScroll, "Kill Aura", "Damage terdekat", 4, 0, function(v)
    if v then startKillAura() else stopKillAura() end
end, false)
makeModule(aimScroll, "ESP", "Highlight player", 4, 200, function(v)
    state.espOn = v; refreshESP()
end, false)

-- ===== PAGE: UNIVERSAL =====
local pUni = pages.universal
local uniScroll = Instance.new("ScrollingFrame")
uniScroll.Size = UDim2.new(1, 0, 1, 0)
uniScroll.BackgroundTransparency = 1
uniScroll.BorderSizePixel = 0
uniScroll.ScrollBarThickness = 4
uniScroll.ScrollBarImageColor3 = PINK
uniScroll.CanvasSize = UDim2.new(0, 0, 0, 500)
uniScroll.ZIndex = 58
uniScroll.Parent = pUni

makeModule(uniScroll, "Anti-AFK", "Cegah idle kick", 4, 0, function(v) state.antiAfk = v end, true)
makeModule(uniScroll, "AutoWalk AI", "Jalan otomatis", 4, 200, function(v)
    if v then startAutoWalkDefault() else stopAutoWalkDefault() end
end, false)
makeModule(uniScroll, "Free Fly", "Terbang", 66, 0, function(v)
    if v then startFly() else stopFly() end
end, false)
makeModule(uniScroll, "Backup GitHub", "Ambil backup dari GitHub", 66, 200, function(v)
    if v then fetchBackupFromGithub(false) end
end, false)
makeModule(uniScroll, "Pulihkan Clipboard", "Ambil dari clipboard", 128, 0, function(v)
    if v then restoreData() end
end, false)

-- ===== SLIDER PANELS =====
-- Speed slider
local speedPanel = Instance.new("Frame")
speedPanel.Size = UDim2.new(0, 200, 0, 70)
speedPanel.Position = UDim2.new(0, 140, 1, -80)
speedPanel.BackgroundColor3 = DARK2
speedPanel.BackgroundTransparency = 0.1
speedPanel.BorderSizePixel = 0
speedPanel.ZIndex = 57
speedPanel.Parent = panel
local spc = Instance.new("UICorner"); spc.CornerRadius = UDim.new(0, 10); spc.Parent = speedPanel

local spLbl = Instance.new("TextLabel")
spLbl.Size = UDim2.new(1, -20, 0, 18); spLbl.Position = UDim2.new(0, 10, 0, 4)
spLbl.BackgroundTransparency = 1; spLbl.Text = "Speed: " .. state.speed
spLbl.TextColor3 = WHITE; spLbl.Font = Enum.Font.GothamBold; spLbl.TextSize = 10
spLbl.TextXAlignment = Enum.TextXAlignment.Left; spLbl.ZIndex = 58; spLbl.Parent = speedPanel

local spSlider = Instance.new("Frame")
spSlider.Size = UDim2.new(1, -20, 0, 16); spSlider.Position = UDim2.new(0, 10, 0, 26)
spSlider.BackgroundColor3 = DARK3; spSlider.BorderSizePixel = 0; spSlider.ZIndex = 58
spSlider.Active = true; spSlider.Parent = speedPanel
local spsC = Instance.new("UICorner"); spsC.CornerRadius = UDim.new(0, 8); spsC.Parent = spSlider

local spFill = Instance.new("Frame")
spFill.Size = UDim2.new(0, 30, 1, 0)
spFill.BackgroundColor3 = PINK; spFill.BorderSizePixel = 0; spFill.ZIndex = 59; spFill.Parent = spSlider
local spfC = Instance.new("UICorner"); spfC.CornerRadius = UDim.new(0, 8); spfC.Parent = spFill

local spKnob = Instance.new("Frame")
spKnob.Size = UDim2.new(0, 14, 0, 16)
spKnob.BackgroundColor3 = WHITE; spKnob.BorderSizePixel = 0; spKnob.ZIndex = 60; spKnob.Parent = spSlider
local spkC = Instance.new("UICorner"); spkC.CornerRadius = UDim.new(0, 8); spkC.Parent = spKnob

local spDrag = false
local function setSpeedFromX(xAbs)
    local abs = spSlider.AbsolutePosition.X
    local size = spSlider.AbsoluteSize.X - 14
    local rel = math.clamp((xAbs - abs) / size, 0, 1)
    local value = math.floor(1 + rel * (CFG.SAFE_MAX_SPEED - 1))
    spFill.Size = UDim2.new(0, rel * size + 14, 1, 0)
    spKnob.Position = UDim2.new(0, rel * size, 0, 0)
    spLbl.Text = "Speed: " .. value
    local _, _, hum = getChar(); if hum then hum.WalkSpeed = value end
    state.speed = value
end
spSlider.InputBegan:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
        spDrag = true; setSpeedFromX(inp.Position.X)
    end
end)
UserInputService.InputChanged:Connect(function(inp)
    if spDrag and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
        setSpeedFromX(inp.Position.X)
    end
end)
UserInputService.InputEnded:Connect(function(inp)
    if spDrag and (inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch) then
        spDrag = false
    end
end)

-- Long jump slider
local ljPanel = Instance.new("Frame")
ljPanel.Size = UDim2.new(0, 200, 0, 70)
ljPanel.Position = UDim2.new(0, 350, 1, -80)
ljPanel.BackgroundColor3 = DARK2
ljPanel.BackgroundTransparency = 0.1
ljPanel.BorderSizePixel = 0
ljPanel.ZIndex = 57
ljPanel.Parent = panel
local ljc = Instance.new("UICorner"); ljc.CornerRadius = UDim.new(0, 10); ljc.Parent = ljPanel

local ljLbl = Instance.new("TextLabel")
ljLbl.Size = UDim2.new(1, -20, 0, 18); ljLbl.Position = UDim2.new(0, 10, 0, 4)
ljLbl.BackgroundTransparency = 1; ljLbl.Text = "LongJump: " .. state.longjumpHeight
ljLbl.TextColor3 = WHITE; ljLbl.Font = Enum.Font.GothamBold; ljLbl.TextSize = 10
ljLbl.TextXAlignment = Enum.TextXAlignment.Left; ljLbl.ZIndex = 58; ljLbl.Parent = ljPanel

local ljSlider = Instance.new("Frame")
ljSlider.Size = UDim2.new(1, -20, 0, 16); ljSlider.Position = UDim2.new(0, 10, 0, 26)
ljSlider.BackgroundColor3 = DARK3; ljSlider.BorderSizePixel = 0; ljSlider.ZIndex = 58
ljSlider.Active = true; ljSlider.Parent = ljPanel
local ljsC = Instance.new("UICorner"); ljsC.CornerRadius = UDim.new(0, 8); ljsC.Parent = ljSlider

local ljFill = Instance.new("Frame")
ljFill.Size = UDim2.new(0, 30, 1, 0)
ljFill.BackgroundColor3 = PINK; ljFill.BorderSizePixel = 0; ljFill.ZIndex = 59; ljFill.Parent = ljSlider
local ljfC = Instance.new("UICorner"); ljfC.CornerRadius = UDim.new(0, 8); ljfC.Parent = ljFill

local ljKnob = Instance.new("Frame")
ljKnob.Size = UDim2.new(0, 14, 0, 16)
ljKnob.BackgroundColor3 = WHITE; ljKnob.BorderSizePixel = 0; ljKnob.ZIndex = 60; ljKnob.Parent = ljSlider
local ljkC = Instance.new("UICorner"); ljkC.CornerRadius = UDim.new(0, 8); ljkC.Parent = ljKnob

local ljDrag = false
local function setLjFromX(xAbs)
    local abs = ljSlider.AbsolutePosition.X
    local size = ljSlider.AbsoluteSize.X - 14
    local rel = math.clamp((xAbs - abs) / size, 0, 1)
    local value = math.floor(50 + rel * 150)
    ljFill.Size = UDim2.new(0, rel * size + 14, 1, 0)
    ljKnob.Position = UDim2.new(0, rel * size, 0, 0)
    ljLbl.Text = "LongJump: " .. value
    state.longjumpHeight = value
    applyLongJump()
end
ljSlider.InputBegan:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
        ljDrag = true; setLjFromX(inp.Position.X)
    end
end)
UserInputService.InputChanged:Connect(function(inp)
    if ljDrag and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
        setLjFromX(inp.Position.X)
    end
end)
UserInputService.InputEnded:Connect(function(inp)
    if ljDrag and (inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch) then
        ljDrag = false
    end
end)

-- ================== MUSIC PANEL ==================
-- Dynamic music bar
local dynBar = Instance.new("Frame")
dynBar.Name = "CenchMusicBar"
dynBar.Size = UDim2.new(0, 300, 0, 42)
dynBar.Position = UDim2.new(0.5, -150, 0, 6)
dynBar.BackgroundColor3 = DARK2
dynBar.BackgroundTransparency = 0.08
dynBar.BorderSizePixel = 0
dynBar.Visible = false
dynBar.ZIndex = 300
dynBar.Parent = gui
local dbc = Instance.new("UICorner"); dbc.CornerRadius = UDim.new(0, 12); dbc.Parent = dynBar
local dbs = Instance.new("UIStroke"); dbs.Color = PINK; dbs.Thickness = 1.5; dbs.Transparency = 0.3; dbs.Parent = dynBar

local albumFrame = Instance.new("Frame")
albumFrame.Size = UDim2.new(0, 32, 0, 32); albumFrame.Position = UDim2.new(0, 4, 0.5, -16)
albumFrame.BackgroundColor3 = DARK3; albumFrame.BorderSizePixel = 0
albumFrame.ZIndex = 301; albumFrame.Parent = dynBar
local afc = Instance.new("UICorner"); afc.CornerRadius = UDim.new(0, 6); afc.Parent = albumFrame

local albumImg = Instance.new("ImageLabel")
albumImg.Size = UDim2.new(1, 0, 1, 0); albumImg.BackgroundTransparency = 1
albumImg.Image = ""; albumImg.ZIndex = 302; albumImg.Parent = albumFrame
local aic = Instance.new("UICorner"); aic.CornerRadius = UDim.new(0, 6); aic.Parent = albumImg

local dynTitle = Instance.new("TextLabel")
dynTitle.Size = UDim2.new(1, -90, 0, 16); dynTitle.Position = UDim2.new(0, 42, 0, 4)
dynTitle.BackgroundTransparency = 1; dynTitle.Text = ""
dynTitle.TextColor3 = WHITE; dynTitle.Font = Enum.Font.GothamBold
dynTitle.TextSize = 10; dynTitle.TextXAlignment = Enum.TextXAlignment.Left
dynTitle.TextTruncate = Enum.TextTruncate.AtEnd
dynTitle.ZIndex = 302; dynTitle.Parent = dynBar

local dynSub = Instance.new("TextLabel")
dynSub.Size = UDim2.new(1, -90, 0, 12); dynSub.Position = UDim2.new(0, 42, 0, 22)
dynSub.BackgroundTransparency = 1; dynSub.Text = "Now Playing"
dynSub.TextColor3 = GRAY; dynSub.Font = Enum.Font.Gotham
dynSub.TextSize = 8; dynSub.TextXAlignment = Enum.TextXAlignment.Left
dynSub.ZIndex = 302; dynSub.Parent = dynBar

local dynProg = Instance.new("Frame")
dynProg.Size = UDim2.new(0, 0, 0, 2); dynProg.Position = UDim2.new(0, 0, 1, -2)
dynProg.BackgroundColor3 = PINK; dynProg.BorderSizePixel = 0
dynProg.ZIndex = 303; dynProg.Parent = dynBar

local dynClose = Instance.new("TextButton")
dynClose.Size = UDim2.new(0, 20, 0, 20); dynClose.Position = UDim2.new(1, -24, 0.5, -10)
dynClose.BackgroundColor3 = PINK_D; dynClose.TextColor3 = WHITE
dynClose.Text = "X"; dynClose.Font = Enum.Font.GothamBold
dynClose.TextSize = 10; dynClose.BorderSizePixel = 0
dynClose.ZIndex = 304; dynClose.Active = true; dynClose.AutoButtonColor = true
dynClose.Parent = dynBar
local dcc = Instance.new("UICorner"); dcc.CornerRadius = UDim.new(1, 0); dcc.Parent = dynClose
dynClose.Activated:Connect(function() stopMusic(); dynBar.Visible = false end)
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

-- ================== INIT ==================
selectCategory("quick")
refreshESP()
refreshPlayerList()
notify("Cench Tools v11 loaded | Sakura Theme")

-- drag panel
local draggingPanel = false
local dragStart, startPos
header.InputBegan:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
        draggingPanel = true; dragStart = inp.Position; startPos = panel.Position
    end
end)
UserInputService.InputChanged:Connect(function(inp)
    if draggingPanel and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
        local delta = inp.Position - dragStart
        panel.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
    end
end)
UserInputService.InputEnded:Connect(function(inp)
    if draggingPanel and (inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch) then
        draggingPanel = false
    end
end)

-- resize
local resizing = false
local resizeStart, startSize
resizeHandle.InputBegan:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
        resizing = true; resizeStart = inp.Position; startSize = panel.Size
    end
end)
UserInputService.InputChanged:Connect(function(inp)
    if resizing and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
        local delta = inp.Position - resizeStart
        local newW = math.clamp(startSize.X.Offset + delta.X, 400, 800)
        local newH = math.clamp(startSize.Y.Offset + delta.Y, 300, 650)
        panel.Size = UDim2.new(0, newW, 0, newH)
    end
end)
UserInputService.InputEnded:Connect(function(inp)
    if resizing and (inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch) then
        resizing = false
    end
end)

-- toggle panel via vBtn
vBtn.Activated:Connect(function()
    state.menuOpen = not state.menuOpen
    panel.Visible = state.menuOpen
end)
vBtn.MouseButton1Click:Connect(function()
    state.menuOpen = not state.menuOpen
    panel.Visible = state.menuOpen
end)
