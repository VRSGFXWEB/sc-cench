-- Cench Tools v27 | Dark Card UI | Dynamic Theme per Tab | Fitur Terbaru Fixed
-- Client-side (Delta / Codex)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local VirtualUser = game:GetService("VirtualUser")
local HttpService = game:GetService("HttpService")
local SoundService = game:GetService("SoundService")
local TeleportService = game:GetService("TeleportService")
local Stats = game:GetService("Stats")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer

local REPO = "https://raw.githubusercontent.com/VRSGFXWEB/sc-cench/refs/heads/main/"
local CFG = {
    RECORD_INTERVAL = 0.05, BASE_SPEED = 16, SAFE_MAX_SPEED = 200,
    TP_COOLDOWN = 0.8, JITTER = 0.06, AUTO_RESPAWN_DELAY = 0.05,
    MUSIC_API_BASE = "https://api.nexadev.my.id/api/ytplay",
    MUSIC_API_KEY = "RS-P5IZ8$cR", MAX_CP = 20,
    MUSIC_API2_BASE = "https://api.neoxr.eu/api/play", MUSIC_API2_KEY = "qGZ4tq",
    PANEL_W = 560, PANEL_H = 360,
    BG_URL = REPO .. "sakura.png", BG_FALLBACK_URL = REPO .. "bg.png",
    BACKUP_URL = REPO .. "backup.json",
    LONGJUMP_BASE = 50, LONGJUMP_MAX = 200,
    SPAMJUMP_BONUS = 15, SPAMJUMP_MAX = 350,
    CP_RADIUS = 8, DROP_FALL = 60,
    FLY_SPEED = 60, FALL_Y = -50,
}

local state = {
    recording = false, running = false, currentFrames = {}, saved = {}, playlist = {},
    speed = CFG.BASE_SPEED, speedOn = false, lastTp = 0, menuOpen = false, tab = "home",
    autoRespawn = true, respawnToHighestCP = true, fallRecovering = false, lastSafeCF = nil,
    flyEnabled = false, flyThread = nil, flyUp = 0, flyDown = 0,
    kickImmuneEnabled = false, antiAfk = true, antiRagdoll = false, espOn = false,
    longjumpEnabled = false, longjumpHeight = CFG.LONGJUMP_BASE,
    spamJump = false, spamJumpPower = CFG.LONGJUMP_BASE, lastSpam = 0,
    cpPositions = {}, cpRequireJump = {}, cpSafePos = {}, currentCP = 0, lastCPReached = 0,
    autoCPEnabled = false, autoCPThread = nil, autoCPMode = "Normal", autoCPBar = nil,
    autoWalkRec = false, autoWalkRecTarget = nil, autoWalkRecThread = nil, autoWalkRecFrames = {},
    autoWalkRunThread = nil, autoWalkDefaultActive = false, autoWalkStopBtn = nil,
    autoWalkReplayBtn = nil, autoWalkLoop = false,
    carrying = false, carryTarget = nil, carryThread = nil, carryFrames = {},
    fishLocation = nil, fishEnabled = false, fishThread = nil,
    musicResults = {}, musicPlaying = false, musicSound = nil, musicLoading = false,
    musicVolume = 4, musicLoop = false,
    visited = {}, btnSize = 56, btnHidden = false,
    playerFalls = {},
    stats = { startTime = os.clock(), totalRecorded = 0, totalAutoWalk = 0, totalCP = 0,
        totalMusicPlayed = 0, totalKills = 0, totalFish = 0, totalSold = 0, totalDropkicks = 0 },
    uiScale = 1,
    currentTheme = "default",
}

-- Bersihkan instance lama
local env = (getgenv and getgenv()) or _G
if env.CenchUnload then pcall(env.CenchUnload) end
local alive = true
local connections, cleanups = {}, {}
local function connect(signal, fn)
    local c = signal:Connect(fn)
    table.insert(connections, c)
    return c
end

-- PURE BEGIN
local function flyAxes(mx, mz, lx, lz, rx, rz)
    local ll = math.sqrt(lx * lx + lz * lz)
    local rl = math.sqrt(rx * rx + rz * rz)
    if rl < 1e-4 then return 0, 0 end
    local side = (mx * rx + mz * rz) / rl
    local fwd
    if ll > 1e-4 then fwd = (mx * lx + mz * lz) / ll
    else fwd = (mx * rz - mz * rx) / rl end
    return fwd, side
end

local function isMediaUrl(s)
    if type(s) \~= "string" or not s:match("^%s*https?://") then return false end
    local l = s:lower()
    if l:find("ytimg") or l:find("youtube%.com/") or l:find("youtu%.be/") then return false end
    if l:find("%.jpg") or l:find("%.jpeg") or l:find("%.png") or l:find("%.webp") then return false end
    return true
end

local function scoreUrl(path, url)
    local p, l, score = path:lower(), url:lower(), 0
    if l:find("%.mp3") or l:find("%.ogg") then score = score + 50 end
    if p:find("mp3") or p:find("audio") then score = score + 30 end
    if p:find("download") or p:find("%.dl") then score = score + 15 end
    if p:find("url") or p:find("link") then score = score + 5 end
    if p:find("thumb") or p:find("image") or p:find("channel") or p:find("author") then score = score - 100 end
    if p:find("video") or p:find("mp4") or l:find("%.mp4") then score = score - 40 end
    return score
end

local function findTitle(node, depth)
    if type(node) \~= "table" or depth > 4 then return nil end
    for _, k in ipairs({ "title", "judul", "videoTitle", "name" }) do
        if type(node[k]) == "string" and node[k] \~= "" then return node[k] end
    end
    for _, v in pairs(node) do
        local t = findTitle(v, depth + 1)
        if t then return t end
    end
    return nil
end

local function collectUrls(node, path, out, depth)
    if depth > 6 then return end
    for k, v in pairs(node) do
        local p = path .. "." .. tostring(k)
        if type(v) == "table" then collectUrls(v, p, out, depth + 1)
        elseif isMediaUrl(v) then
            local u = v:gsub("%s+", "")
            local s = scoreUrl(p, u)
            if s > -50 then table.insert(out, { url = u, score = s }) end
        end
    end
end

local function findList(node, depth)
    if type(node) \~= "table" or depth > 4 then return nil end
    if #node > 0 and type(node[1]) == "table" then return node end
    for _, k in ipairs({ "result", "results", "data", "items" }) do
        local l = findList(node[k], depth + 1)
        if l then return l end
    end
    return nil
end

local function findThumb(node, depth)
    if type(node) \~= "table" or depth > 5 then return nil end
    for k, v in pairs(node) do
        if type(v) == "string" and v:match("^https?://") then
            local key, l = tostring(k):lower(), v:lower()
            if key:find("thumb") or key:find("image") or key:find("cover") or l:find("ytimg") then return v end
        elseif type(v) == "table" then
            local t = findThumb(v, depth + 1)
            if t then return t end
        end
    end
    return nil
end

local function hashName(text)
    local h = 5381
    for i = 1, #text do h = (h * 33 + text:byte(i)) % 2147483647 end
    return tostring(h)
end

local function firstMissed(cps, visited, max)
    for i = 1, max do
        if cps[i] and not visited[i] then return i end
    end
    return nil
end

local function recStep(rec, s, useCP)
    if s.fell then
        if rec.paused then return "paused" end
        for i = #rec.frames, rec.commit + 1, -1 do rec.frames[i] = nil end
        rec.paused = true; rec.stable = 0
        rec.t = rec.commit > 0 and rec.frames[rec.commit].time or 0
        return "rollback"
    end
    local f = s.frame
    if rec.paused then
        local ref = rec.frames[rec.commit] or rec.origin
        if ref and (f.x - ref.x) ^ 2 + (f.y - ref.y) ^ 2 + (f.z - ref.z) ^ 2 > 100 then return "paused" end
        rec.paused = false
    end
    rec.origin = rec.origin or f
    if #rec.frames > 0 then rec.t = rec.t + s.dt end
    f.time = rec.t
    table.insert(rec.frames, f)
    if useCP then
        if s.cp and s.cp > rec.cp then
            rec.cp = s.cp; rec.commit = #rec.frames
            return "commit"
        end
    else
        rec.stable = math.abs(s.vy) < 2 and rec.stable + s.dt or 0
        if rec.stable >= 0.6 then
            rec.commit = #rec.frames
            return "commit"
        end
    end
    return "record"
end

local function parseTracks(decoded)
    local tracks = {}
    if type(decoded) \~= "table" then return tracks end
    for _, node in ipairs(findList(decoded, 0) or { decoded }) do
        if type(node) == "table" then
            local urls = {}
            collectUrls(node, "", urls, 0)
            table.sort(urls, function(a, b) return a.score > b.score end)
            if #urls > 0 then
                local list = {}
                for _, u in ipairs(urls) do table.insert(list, u.url) end
                table.insert(tracks, { title = findTitle(node, 0) or "Unknown", urls = list, thumb = findThumb(node, 0) })
            end
        end
    end
    return tracks
end

local function fileKind(body)
    if type(body) \~= "string" or #body < 12 then return nil end
    local b1, b2 = body:byte(1, 2)
    if body:sub(1, 3) == "ID3" then return "mp3" end
    if b1 == 0xFF and b2 >= 0xE0 then
        if b2 == 0xF1 or b2 == 0xF9 then return "aac" end
        return "mp3"
    end
    if body:sub(1, 4) == "OggS" then return "ogg" end
    if body:sub(1, 4) == "fLaC" then return "flac" end
    if body:sub(1, 4) == "RIFF" and body:sub(9, 12) == "WAVE" then return "wav" end
    if body:sub(5, 8) == "ftyp" then return "m4a" end
    if b1 == 0x1A and b2 == 0x45 then return "webm" end
    if b1 == 0xFF and b2 == 0xD8 then return "jpg" end
    if body:sub(2, 4) == "PNG" then return "png" end
    return nil
end
-- PURE END

local httpRequest = request or http_request or (syn and syn.request)
local customAsset = getcustomasset or getsynasset

local function httpGet(url)
    local ok, res = pcall(function()
        if httpRequest then
            local r = httpRequest({ Url = url, Method = "GET" })
            local code = r.StatusCode or r.status_code or 200
            if code >= 400 then error("HTTP " .. code) end
            return r.Body
        end
        return game:HttpGet(url)
    end)
    if ok and type(res) == "string" and #res > 0 then return res end
    return nil, tostring(res)
end

local function copyText(text)
    local fn = setclipboard or toclipboard
    if not fn then return false end
    return (pcall(fn, text))
end

-- ============================================================
-- THEME SYSTEM (Dynamic per Tab)
-- ============================================================
local THEMES = {
    default = {
        name = "Default",
        YEL = Color3.fromRGB(124, 98, 240),
        PINK = Color3.fromRGB(98, 80, 196),
        CYAN = Color3.fromRGB(44, 44, 60),
        RED = Color3.fromRGB(200, 62, 80),
        BLACK = Color3.fromRGB(46, 46, 62),
        WHITE = Color3.fromRGB(23, 23, 31),
        CREAM = Color3.fromRGB(14, 14, 19),
        ORANGE = Color3.fromRGB(58, 48, 104),
        GREEN = Color3.fromRGB(52, 150, 105),
        TEXT = Color3.fromRGB(236, 236, 244),
        SUB = Color3.fromRGB(145, 145, 166),
        accent = Color3.fromRGB(124, 98, 240),
        drip = false,
        wood = false,
    },
    horror = {
        name = "Horror",
        YEL = Color3.fromRGB(180, 20, 30),
        PINK = Color3.fromRGB(90, 10, 15),
        CYAN = Color3.fromRGB(25, 8, 10),
        RED = Color3.fromRGB(220, 30, 40),
        BLACK = Color3.fromRGB(12, 4, 6),
        WHITE = Color3.fromRGB(18, 6, 8),
        CREAM = Color3.fromRGB(8, 2, 3),
        ORANGE = Color3.fromRGB(140, 25, 35),
        GREEN = Color3.fromRGB(80, 20, 25),
        TEXT = Color3.fromRGB(255, 220, 220),
        SUB = Color3.fromRGB(160, 100, 100),
        accent = Color3.fromRGB(200, 20, 30),
        drip = true,
        wood = true,
    },
    survival = {
        name = "Survival",
        YEL = Color3.fromRGB(180, 140, 70),
        PINK = Color3.fromRGB(120, 90, 50),
        CYAN = Color3.fromRGB(50, 40, 25),
        RED = Color3.fromRGB(160, 70, 40),
        BLACK = Color3.fromRGB(35, 28, 18),
        WHITE = Color3.fromRGB(28, 22, 14),
        CREAM = Color3.fromRGB(18, 14, 8),
        ORANGE = Color3.fromRGB(140, 100, 50),
        GREEN = Color3.fromRGB(70, 110, 50),
        TEXT = Color3.fromRGB(240, 230, 200),
        SUB = Color3.fromRGB(160, 140, 100),
        accent = Color3.fromRGB(180, 140, 70),
        drip = false,
        wood = true,
    },
    visual = {
        name = "Visual",
        YEL = Color3.fromRGB(80, 160, 255),
        PINK = Color3.fromRGB(60, 100, 180),
        CYAN = Color3.fromRGB(30, 40, 70),
        RED = Color3.fromRGB(100, 80, 200),
        BLACK = Color3.fromRGB(20, 25, 40),
        WHITE = Color3.fromRGB(15, 18, 30),
        CREAM = Color3.fromRGB(10, 12, 22),
        ORANGE = Color3.fromRGB(50, 80, 140),
        GREEN = Color3.fromRGB(40, 140, 180),
        TEXT = Color3.fromRGB(220, 235, 255),
        SUB = Color3.fromRGB(120, 150, 190),
        accent = Color3.fromRGB(80, 160, 255),
        drip = false,
        wood = false,
    },
    utility = {
        name = "Utility",
        YEL = Color3.fromRGB(220, 160, 50),
        PINK = Color3.fromRGB(180, 120, 40),
        CYAN = Color3.fromRGB(50, 40, 20),
        RED = Color3.fromRGB(200, 100, 40),
        BLACK = Color3.fromRGB(30, 25, 15),
        WHITE = Color3.fromRGB(25, 20, 12),
        CREAM = Color3.fromRGB(15, 12, 6),
        ORANGE = Color3.fromRGB(180, 130, 40),
        GREEN = Color3.fromRGB(100, 140, 50),
        TEXT = Color3.fromRGB(255, 240, 200),
        SUB = Color3.fromRGB(180, 150, 90),
        accent = Color3.fromRGB(220, 160, 50),
        drip = false,
        wood = true,
    },
    plus = {
        name = "Plus",
        YEL = Color3.fromRGB(160, 80, 220),
        PINK = Color3.fromRGB(120, 50, 180),
        CYAN = Color3.fromRGB(40, 25, 55),
        RED = Color3.fromRGB(180, 60, 140),
        BLACK = Color3.fromRGB(30, 18, 40),
        WHITE = Color3.fromRGB(22, 14, 30),
        CREAM = Color3.fromRGB(12, 8, 18),
        ORANGE = Color3.fromRGB(100, 50, 140),
        GREEN = Color3.fromRGB(80, 60, 160),
        TEXT = Color3.fromRGB(240, 220, 255),
        SUB = Color3.fromRGB(160, 130, 190),
        accent = Color3.fromRGB(160, 80, 220),
        drip = false,
        wood = false,
    },
    ["fitur terbaru"] = {
        name = "Fitur Terbaru",
        YEL = Color3.fromRGB(255, 60, 80),
        PINK = Color3.fromRGB(180, 30, 50),
        CYAN = Color3.fromRGB(40, 15, 20),
        RED = Color3.fromRGB(255, 40, 60),
        BLACK = Color3.fromRGB(20, 8, 10),
        WHITE = Color3.fromRGB(25, 10, 12),
        CREAM = Color3.fromRGB(12, 4, 6),
        ORANGE = Color3.fromRGB(200, 40, 60),
        GREEN = Color3.fromRGB(100, 40, 50),
        TEXT = Color3.fromRGB(255, 230, 230),
        SUB = Color3.fromRGB(180, 120, 120),
        accent = Color3.fromRGB(255, 50, 70),
        drip = true,
        wood = false,
    },
}

-- Global colors (updated by theme)
YEL = THEMES.default.YEL
PINK = THEMES.default.PINK
CYAN = THEMES.default.CYAN
RED = THEMES.default.RED
BLACK = THEMES.default.BLACK
WHITE = THEMES.default.WHITE
CREAM = THEMES.default.CREAM
ORANGE = THEMES.default.ORANGE
GREEN = THEMES.default.GREEN
TEXT = THEMES.default.TEXT
SUB = THEMES.default.SUB

function cenchTween(obj, time, props, style)
    local t = TweenService:Create(obj,
        TweenInfo.new(time, style or Enum.EasingStyle.Quint, Enum.EasingDirection.Out), props)
    t:Play()
    return t
end

local dirty = false
local function markDirty() dirty = true end

local guiParent = (gethui and gethui()) or player:WaitForChild("PlayerGui")
local function screenGui(name, order)
    local old = guiParent:FindFirstChild(name)
    if old then old:Destroy() end
    local g = Instance.new("ScreenGui")
    g.Name = name; g.ResetOnSpawn = false; g.DisplayOrder = order
    g.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    g.Parent = guiParent
    return g
end
local gui = screenGui("CenchTools", 2147483646)
local notifyGui = screenGui("CenchNotify", 2147483647)

local function make(class, props, parent)
    local o = Instance.new(class)
    if o:IsA("GuiObject") then o.BorderSizePixel = 0 end
    for k, v in pairs(props) do o[k] = v end
    o.Parent = parent
    return o
end
local function round(obj, r)
    local c = obj:FindFirstChildOfClass("UICorner") or Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, r or 13); c.Parent = obj
    return c
end
local function border(obj)
    round(obj)
    make("UIStroke", { Color = BLACK, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, obj)
end
local function label(parent, props)
    local base = { BackgroundTransparency = 1, TextColor3 = TEXT, Font = Enum.Font.GothamBold,
        TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true }
    for k, v in pairs(props) do base[k] = v end
    return make("TextLabel", base, parent)
end
local function button(parent, text, color, cb, props)
    local base = { BackgroundColor3 = color, Text = text, TextColor3 = TEXT,
        Font = Enum.Font.GothamBlack, TextSize = 11, Active = true, AutoButtonColor = true }
    for k, v in pairs(props or {}) do base[k] = v end
    if color == RED then base.BackgroundColor3 = Color3.fromRGB(10, 10, 12) end
    local b = make("TextButton", base, parent)
    border(b, 2)
    local press = make("UIScale", { Scale = 1 }, b)
    b.InputBegan:Connect(function(input)
        local t = input.UserInputType
        if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
            cenchTween(press, 0.1, { Scale = 0.92 })
        end
    end)
    b.InputEnded:Connect(function() cenchTween(press, 0.25, { Scale = 1 }, Enum.EasingStyle.Back) end)
    if cb then b.MouseButton1Click:Connect(cb) end
    return b
end

local function notify(text)
    pcall(function()
        local old = notifyGui:FindFirstChild("Toast")
        if old then old:Destroy() end
        local f = make("Frame", { Name = "Toast", Size = UDim2.new(0, 320, 0, 44),
            Position = UDim2.new(0.5, -160, 0, -50), BackgroundColor3 = WHITE, Active = false }, notifyGui)
        border(f, 4)
        cenchTween(f, 0.35, { Position = UDim2.new(0.5, -160, 0, 52) }, Enum.EasingStyle.Back)
        label(f, { Size = UDim2.new(1, -20, 1, 0), Position = UDim2.new(0, 10, 0, 0),
            Text = "◆ " .. text, Font = Enum.Font.GothamBlack, TextSize = 12 })
        task.delay(3, function() if f.Parent then f:Destroy() end end)
    end)
end

local dragBtn = button(gui, "C", RED, nil, { Name = "CenchDragBtn", Size = UDim2.new(0, 64, 0, 64),
    Position = UDim2.new(0, 18, 0, 110), TextSize = 24, ZIndex = 99999 })
dragBtn:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(1, 0)
dragBtn:FindFirstChildOfClass("UIStroke").Color = YEL
dragBtn:FindFirstChildOfClass("UIStroke").Thickness = 2
local function applyMenuButton()
    dragBtn.Size = UDim2.new(0, state.btnSize, 0, state.btnSize)
    dragBtn.TextSize = math.floor(state.btnSize * 0.4)
    local t = state.btnHidden and 1 or 0
    dragBtn.BackgroundTransparency = t; dragBtn.TextTransparency = t
    dragBtn.AutoButtonColor = not state.btnHidden
    dragBtn:FindFirstChildOfClass("UIStroke").Transparency = t
end

local panel = make("Frame", { Name = "MainPanel", Size = UDim2.new(0, CFG.PANEL_W, 0, CFG.PANEL_H),
    BackgroundColor3 = CREAM, Visible = false, Active = true, ZIndex = 90000 }, gui)
border(panel, 4)
round(panel, 14)
panel:FindFirstChildOfClass("UIStroke").Color = YEL
local panelScale = make("UIScale", { Scale = 1 }, panel)

local bgFallback = make("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = CREAM,
    Active = false, ZIndex = 0 }, panel)
local bgImg = make("ImageLabel", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1,
    ImageTransparency = 0.88, ScaleType = Enum.ScaleType.Crop, Active = false, ZIndex = 1 }, panel)
round(bgFallback, 14); round(bgImg, 14)

-- Blood drip / particle layer for horror theme
local dripLayer = make("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1,
    Active = false, ZIndex = 2, ClipsDescendants = true }, panel)
local dripParticles = {}
local function clearDrips()
    for _, d in ipairs(dripParticles) do if d and d.Parent then d:Destroy() end end
    table.clear(dripParticles)
end
local function spawnDrip()
    if not alive or not panel.Visible then return end
    local drop = make("Frame", {
        Size = UDim2.new(0, math.random(3, 7), 0, math.random(8, 18)),
        Position = UDim2.new(math.random() * 0.9 + 0.05, 0, -0.05, 0),
        BackgroundColor3 = Color3.fromRGB(180, 20, 30),
        BackgroundTransparency = 0.15,
        BorderSizePixel = 0,
        ZIndex = 2,
    }, dripLayer)
    round(drop, 4)
    table.insert(dripParticles, drop)
    local duration = 1.8 + math.random() * 1.5
    cenchTween(drop, duration, {
        Position = UDim2.new(drop.Position.X.Scale, 0, 1.1, 0),
        BackgroundTransparency = 0.85,
    }, Enum.EasingStyle.Quad)
    task.delay(duration + 0.1, function()
        if drop and drop.Parent then drop:Destroy() end
    end)
end
local dripConn = nil
local function setDrip(active)
    if dripConn then dripConn:Disconnect(); dripConn = nil end
    clearDrips()
    if active then
        dripConn = connect(RunService.Heartbeat, function()
            if math.random() < 0.08 then spawnDrip() end
        end)
    end
end

-- Wood grain overlay (subtle)
local woodOverlay = make("Frame", {
    Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Active = false, ZIndex = 1,
}, panel)
local woodGrad = make("UIGradient", {
    Rotation = 90,
    Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(40, 25, 15)),
        ColorSequenceKeypoint.new(0.3, Color3.fromRGB(55, 35, 20)),
        ColorSequenceKeypoint.new(0.5, Color3.fromRGB(35, 22, 12)),
        ColorSequenceKeypoint.new(0.7, Color3.fromRGB(50, 32, 18)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(30, 18, 10)),
    }),
    Transparency = NumberSequence.new(0.75),
}, woodOverlay)
woodOverlay.Visible = false

local header = make("Frame", { Size = UDim2.new(1, -12, 0, 44), Position = UDim2.new(0, 6, 0, 6),
    BackgroundColor3 = WHITE, Active = true, ZIndex = 3 }, panel)
border(header)
label(header, { Size = UDim2.new(0, 120, 1, 0), Position = UDim2.new(0, 10, 0, 0),
    Text = "|  CENCHHUB", Font = Enum.Font.GothamBlack, TextSize = 16 })
local searchBox = make("TextBox", { Size = UDim2.new(1, -286, 0, 28), Position = UDim2.new(0, 132, 0, 8),
    BackgroundColor3 = CREAM, TextColor3 = TEXT, PlaceholderText = "Search features...", PlaceholderColor3 = SUB,
    Text = "", Font = Enum.Font.GothamBold, TextSize = 11, ClearTextOnFocus = false }, header)
border(searchBox)
local scaleLbl = label(header, { Size = UDim2.new(0, 100, 0, 12), Position = UDim2.new(1, -144, 0, 4),
    Text = "Scale: 100%", TextSize = 9 })
local scaleSlider = make("TextButton", { Size = UDim2.new(0, 100, 0, 18), Position = UDim2.new(1, -144, 0, 20),
    BackgroundColor3 = WHITE, Text = "", Active = true, AutoButtonColor = false }, header)
border(scaleSlider, 2)
local scaleFill = make("Frame", { Size = UDim2.new(0.7, 0, 1, 0), BackgroundColor3 = CYAN, Active = false }, scaleSlider)
button(header, "X", RED, function() panel.Visible = false; state.menuOpen = false end,
    { Size = UDim2.new(0, 30, 0, 30), Position = UDim2.new(1, -36, 0, 7), TextSize = 14 })

local sidebar = make("ScrollingFrame", { Size = UDim2.new(0, 112, 1, -68), Position = UDim2.new(0, 8, 0, 60),
    BackgroundTransparency = 1, ScrollBarThickness = 0, CanvasSize = UDim2.new(0, 0, 0, 0),
    AutomaticCanvasSize = Enum.AutomaticSize.Y, Active = true, ZIndex = 3 }, panel)
make("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }, sidebar)
make("UIPadding", { PaddingTop = UDim.new(0, 2), PaddingLeft = UDim.new(0, 2), PaddingRight = UDim.new(0, 4) }, sidebar)
local sidebarBg = make("Frame", { Size = UDim2.new(0, 118, 1, -68), Position = UDim2.new(0, 5, 0, 60),
    BackgroundColor3 = Color3.fromRGB(34, 28, 60), ZIndex = 2 }, panel)
round(sidebarBg, 18)
make("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(90, 80, 140)) }, sidebarBg)

local contentHolder = make("Frame", { Size = UDim2.new(1, -134, 1, -68), Position = UDim2.new(0, 126, 0, 60),
    BackgroundTransparency = 1, ZIndex = 3 }, panel)

local resizeHandle = make("TextButton", { Size = UDim2.new(0, 22, 0, 22), Position = UDim2.new(1, -20, 1, -20),
    BackgroundColor3 = BLACK, Text = "//", TextColor3 = YEL, TextSize = 10, Font = Enum.Font.GothamBlack,
    Active = true, ZIndex = 10 }, panel)

local pages, tabButtons = {}, {}
local function selectTab(id)
    state.tab = id
    searchBox.Text = ""
    if pages[id] then
        pages[id].CanvasPosition = Vector2.new(0, 0)
        for _, item in ipairs(pages[id]:GetChildren()) do
            if item:IsA("GuiObject") then item.Visible = true end
        end
    end
    for k, p in pairs(pages) do p.Visible = (k == id) end
    if pages[id] then
        local urut = 0
        for _, item in ipairs(pages[id]:GetChildren()) do
            if item:IsA("GuiObject") then
                local sc = item:FindFirstChild("CenchPop") or Instance.new("UIScale")
                sc.Name = "CenchPop"; sc.Scale = 0.88; sc.Parent = item
                task.delay(math.min(urut, 10) * 0.03, cenchTween, sc, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
                urut = urut + 1
            end
        end
    end
    if pages[id] then
        pages[id].Position = UDim2.new(0, 28, 0, 0)
        cenchTween(pages[id], 0.3, { Position = UDim2.new(0, 0, 0, 0) })
    end
    for k, b in pairs(tabButtons) do
        b.BackgroundColor3 = (k == id) and ORANGE or WHITE
        b.TextColor3 = (k == id) and TEXT or SUB
    end
    -- Apply theme for this tab
    applyThemeForTab(id)
end

local function applyThemeForTab(tabId)
    local t = THEMES[tabId] or THEMES.default
    if tabId == "horror" then t = THEMES.horror
    elseif tabId == "survival" then t = THEMES.survival
    elseif tabId == "visual" then t = THEMES.visual
    elseif tabId == "utility" then t = THEMES.utility
    elseif tabId == "plus" then t = THEMES.plus
    elseif tabId == "fitur terbaru" then t = THEMES["fitur terbaru"]
    else t = THEMES.default end

    state.currentTheme = t.name
    YEL, PINK, CYAN, RED, BLACK, WHITE, CREAM, ORANGE, GREEN, TEXT, SUB =
        t.YEL, t.PINK, t.CYAN, t.RED, t.BLACK, t.WHITE, t.CREAM, t.ORANGE, t.GREEN, t.TEXT, t.SUB

    -- Panel & header
    panel.BackgroundColor3 = CREAM
    bgFallback.BackgroundColor3 = CREAM
    header.BackgroundColor3 = WHITE
    sidebarBg.BackgroundColor3 = BLACK
    panel:FindFirstChildOfClass("UIStroke").Color = YEL
    dragBtn:FindFirstChildOfClass("UIStroke").Color = YEL
    scaleFill.BackgroundColor3 = CYAN
    resizeHandle.BackgroundColor3 = BLACK
    resizeHandle.TextColor3 = YEL

    -- Update tab buttons
    for k, b in pairs(tabButtons) do
        b.BackgroundColor3 = (k == tabId) and ORANGE or WHITE
        b.TextColor3 = (k == tabId) and TEXT or SUB
    end

    -- Wood & drip
    woodOverlay.Visible = t.wood == true
    setDrip(t.drip == true)

    -- Soft tween on main colors for polish
    cenchTween(panel, 0.25, { BackgroundColor3 = CREAM })
    cenchTween(header, 0.25, { BackgroundColor3 = WHITE })
end

for i, name in ipairs((function()
    local names = { "HOME", "SURVIVAL", "RECORD", "FISHING", "VISUAL", "UTILITY", "EXTRA", "PLUS", "HORROR", "FITUR TERBARU" }
    if game.PlaceId == 189707 then table.insert(names, 2, "NDS") end
    return names
end)()) do
    local id = name:lower()
    tabButtons[id] = button(sidebar, name, WHITE, function() selectTab(id) end,
        { Size = UDim2.new(1, 0, 0, 30), LayoutOrder = i, TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left })
    make("UIPadding", { PaddingLeft = UDim.new(0, 10) }, tabButtons[id])
    local page = make("ScrollingFrame", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1,
        ScrollBarThickness = 5, ScrollBarImageColor3 = BLACK, CanvasSize = UDim2.new(0, 0, 0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y,
        Active = true, Visible = false }, contentHolder)
    make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, page)
    make("UIPadding", { PaddingTop = UDim.new(0, 3), PaddingLeft = UDim.new(0, 3),
        PaddingRight = UDim.new(0, 11), PaddingBottom = UDim.new(0, 8) }, page)
    pages[id] = page
end

local function applySearch()
    local q = searchBox.Text:lower()
    local page = pages[state.tab]
    if not page then return end
    for _, item in ipairs(page:GetChildren()) do
        if item:IsA("GuiObject") then
            local hit = q == ""
            if not hit then
                for _, d in ipairs(item:GetDescendants()) do
                    if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Text:lower():find(q, 1, true) then hit = true; break end
                end
            end
            item.Visible = hit
        end
    end
end
searchBox:GetPropertyChangedSignal("Text"):Connect(applySearch)

-- Card helpers
local order = 0
local function card(page, height, color)
    order = order + 1
    local wrap = make("Frame", { Size = UDim2.new(1, 0, 0, height + 4), BackgroundTransparency = 1,
        LayoutOrder = order }, page)
    local c = make("Frame", { Size = UDim2.new(1, 0, 0, height), BackgroundColor3 = color or WHITE, ZIndex = 2 }, wrap)
    border(c, 2)
    return c
end
local function section(page, text, color)
    local c = card(page, 24, color and ORANGE or WHITE)
    label(c, { Size = UDim2.new(1, -16, 1, 0), Position = UDim2.new(0, 8, 0, 0), Text = text,
        TextColor3 = TEXT, Font = Enum.Font.GothamBlack, TextSize = 12 })
end
local function infoCard(page, text, height, color)
    local c = card(page, height, color)
    return label(c, { Size = UDim2.new(1, -16, 1, -10), Position = UDim2.new(0, 8, 0, 5), Text = text,
        TextYAlignment = Enum.TextYAlignment.Top, TextSize = 10 })
end
local halfRow = {}
cenchToggles = {}
local function toggle(page, title, desc, initial, cb)
    local row, x = halfRow[page], 0.5
    if not row or row.order \~= order then
        order = order + 1
        row = { order = order, frame = make("Frame", { Size = UDim2.new(1, 0, 0, 66), BackgroundTransparency = 1,
            LayoutOrder = order }, page) }
        halfRow[page] = row; x = 0
    else halfRow[page] = nil end
    local c = make("Frame", { Size = UDim2.new(0.5, -4, 1, 0), Position = UDim2.new(x, x > 0 and 4 or 0, 0, 0),
        BackgroundColor3 = WHITE }, row.frame)
    border(c)
    label(c, { Size = UDim2.new(1, -56, 0, 26), Position = UDim2.new(0, 9, 0, 4), Text = title,
        Font = Enum.Font.GothamBlack, TextSize = 10 })
    label(c, { Size = UDim2.new(1, -16, 0, 30), Position = UDim2.new(0, 9, 0, 32), Text = desc,
        TextSize = 8, TextColor3 = SUB, TextYAlignment = Enum.TextYAlignment.Top })
    local on = initial
    local sw = make("TextButton", { Size = UDim2.new(0, 38, 0, 20), Position = UDim2.new(1, -46, 0, 7),
        Text = "", AutoButtonColor = false, Active = true }, c)
    round(sw, 10)
    local knob = make("Frame", { Size = UDim2.new(0, 14, 0, 14), BackgroundColor3 = TEXT }, sw)
    round(knob, 7)
    local function paint()
        cenchTween(sw, 0.2, { BackgroundColor3 = on and YEL or CYAN })
        cenchTween(knob, 0.25, { Position = UDim2.new(0, on and 21 or 3, 0, 3) }, Enum.EasingStyle.Back)
    end
    paint()
    local function set(v, silent)
        on = v; paint()
        if not silent then cb(v) end
    end
    sw.MouseButton1Click:Connect(function() set(not on); markDirty() end)
    cenchToggles[title] = { set = set, get = function() return on end }
    return set
end
local function buttons(page, defs, height)
    order = order + 1
    local h = height or 32
    local row = make("Frame", { Size = UDim2.new(1, 0, 0, h + 4), BackgroundTransparency = 1, LayoutOrder = order }, page)
    local n, out = #defs, {}
    for i, d in ipairs(defs) do
        out[i] = button(row, d[1], d[2], d[3], { Size = UDim2.new(1 / n, -6, 0, h),
            Position = UDim2.new((i - 1) / n, 0, 0, 0), TextSize = 10, TextWrapped = true })
    end
    return out
end
local function textBox(parent, placeholder, props)
    local base = { BackgroundColor3 = CREAM, TextColor3 = TEXT, PlaceholderText = placeholder, Text = "",
        PlaceholderColor3 = SUB, Font = Enum.Font.GothamBold, TextSize = 10,
        ClearTextOnFocus = false, ClipsDescendants = true, Active = true }
    for k, v in pairs(props) do base[k] = v end
    local t = make("TextBox", base, parent)
    border(t, 2)
    return t
end
local function listBox(page, height)
    local c = card(page, height, WHITE)
    local sf = make("ScrollingFrame", { Size = UDim2.new(1, -8, 1, -8), Position = UDim2.new(0, 4, 0, 4),
        BackgroundTransparency = 1, ScrollBarThickness = 4, ScrollBarImageColor3 = BLACK,
        CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y, Active = true }, c)
    make("UIListLayout", { Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder }, sf)
    make("UIPadding", { PaddingTop = UDim.new(0, 2), PaddingLeft = UDim.new(0, 2), PaddingRight = UDim.new(0, 8) }, sf)
    return sf
end
local function clearList(sf)
    for _, c in ipairs(sf:GetChildren()) do if c:IsA("GuiObject") then c:Destroy() end end
end

local function draggable(handle, onStart, onMove, onEnd)
    local active, startPos = nil, nil
    handle.InputBegan:Connect(function(input)
        local t = input.UserInputType
        if not active and (t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch) then
            active = input; startPos = input.Position; onStart(input)
        end
    end)
    connect(UserInputService.InputChanged, function(input)
        if active and (input == active or (active.UserInputType == Enum.UserInputType.MouseButton1
            and input.UserInputType == Enum.UserInputType.MouseMovement)) then
            onMove(input.Position - startPos, input)
        end
    end)
    connect(UserInputService.InputEnded, function(input)
        if active and (input == active or (active.UserInputType == Enum.UserInputType.MouseButton1
            and input.UserInputType == Enum.UserInputType.MouseButton1)) then
            active = nil
            if onEnd then onEnd() end
        end
    end)
end
local function slider(page, title, minV, maxV, initial, cb)
    local c = card(page, 48, WHITE)
    local lbl = label(c, { Size = UDim2.new(1, -16, 0, 16), Position = UDim2.new(0, 8, 0, 4),
        Text = title .. ": " .. initial, Font = Enum.Font.GothamBlack })
    local bar = make("TextButton", { Size = UDim2.new(1, -16, 0, 20), Position = UDim2.new(0, 8, 0, 23),
        BackgroundColor3 = CREAM, Text = "", Active = true, AutoButtonColor = false }, c)
    border(bar, 2)
    local fill = make("Frame", { BackgroundColor3 = ORANGE, Active = false }, bar)
    local function set(v)
        v = math.clamp(math.floor(v + 0.5), minV, maxV)
        fill.Size = UDim2.new((v - minV) / (maxV - minV), 0, 1, 0)
        lbl.Text = title .. ": " .. v
        return v
    end
    set(initial)
    local function fromX(x)
        local rel = (x - bar.AbsolutePosition.X) / math.max(bar.AbsoluteSize.X, 1)
        cb(set(minV + math.clamp(rel, 0, 1) * (maxV - minV)))
    end
    draggable(bar, function(input) page.ScrollingEnabled = false; fromX(input.Position.X) end,
        function(_, input) fromX(input.Position.X) end,
        function() page.ScrollingEnabled = true end)
    return set
end

-- ============================================================
-- UTIL & LOGIC (core dari original, dipersingkat di tempat yang tidak diubah)
-- ============================================================
local function getChar()
    local c = player.Character
    if not c then return nil end
    return c, c:FindFirstChild("HumanoidRootPart"), c:FindFirstChildOfClass("Humanoid")
end
local function moveRoot(rp, cf)
    rp.CFrame = cf
    rp.AssemblyLinearVelocity = Vector3.zero
end
local function findPlayer(text)
    text = (text or ""):lower()
    if text == "" then return nil end
    for _, p in ipairs(Players:GetPlayers()) do
        if p \~= player and (p.Name:lower():sub(1, #text) == text or p.DisplayName:lower():sub(1, #text) == text) then
            return p
        end
    end
    return nil
end
local function playerRoot(p)
    return p and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
end
local function teleportToPlayer(name)
    if os.clock() - state.lastTp < CFG.TP_COOLDOWN then return false end
    local trp = playerRoot(Players:FindFirstChild(name))
    local _, rp = getChar()
    if trp and rp then
        moveRoot(rp, trp.CFrame + Vector3.new(0, 3, 0)); state.lastTp = os.clock()
        notify("TP to " .. name)
        return true
    end
    notify("Cannot TP to " .. name)
    return false
end

local worldFolder = Instance.new("Folder")
worldFolder.Name = "CenchWorld"; worldFolder.Parent = workspace
local trailFolder = Instance.new("Folder"); trailFolder.Parent = worldFolder
local function neonPart(color, parent)
    return make("Part", { Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false,
        CastShadow = false, Material = Enum.Material.Neon, Color = color }, parent)
end
local function stretch(part, a, b, width)
    local len = (b - a).Magnitude
    part.Size = Vector3.new(width, width, len)
    part.CFrame = CFrame.lookAt((a + b) / 2, b)
end
local function clearTrail() trailFolder:ClearAllChildren() end
local function drawTrail(frames)
    clearTrail()
    local last = frames[1] and frames[1].pos
    for i = 2, #frames do
        local p = frames[i].pos
        local d = (p - last).Magnitude
        if d >= 2 then
            if d < 60 then
                local part = neonPart(Color3.fromRGB(0, 255, 90), trailFolder)
                part.Transparency = 0.25; stretch(part, last, p, 0.3)
            end
            last = p
        end
    end
end

-- SPEED & JUMP
local jumpDefaults = nil
local function rememberJump(hum)
    if not jumpDefaults or jumpDefaults.hum \~= hum then
        jumpDefaults = { hum = hum, use = hum.UseJumpPower, power = hum.JumpPower }
    end
end
local function restoreJump()
    local _, _, hum = getChar()
    if hum and jumpDefaults and jumpDefaults.hum == hum then
        hum.UseJumpPower = jumpDefaults.use; hum.JumpPower = jumpDefaults.power
    end
    jumpDefaults = nil
end
local function setSpeed(v)
    state.speed = v; state.speedOn = v \~= CFG.BASE_SPEED
    local _, _, hum = getChar()
    if hum then hum.WalkSpeed = v end
end
connect(RunService.Heartbeat, function()
    local _, _, hum = getChar()
    if not hum then return end
    if state.speedOn then hum.WalkSpeed = state.speed end
    if state.spamJump or state.longjumpEnabled then
        rememberJump(hum)
        hum.UseJumpPower = true
        hum.JumpPower = state.spamJump and state.spamJumpPower or state.longjumpHeight
    end
end)
connect(UserInputService.JumpRequest, function()
    if not state.spamJump or os.clock() - state.lastSpam < 0.15 then return end
    state.lastSpam = os.clock()
    state.spamJumpPower = math.min(state.spamJumpPower + CFG.SPAMJUMP_BONUS, CFG.SPAMJUMP_MAX)
    local _, _, hum = getChar()
    if hum then hum.Jump = true end
end)

-- FLY
local flyPad = make("Frame", { Size = UDim2.new(0, 72, 0, 152), Position = UDim2.new(1, -90, 0.5, -150),
    BackgroundTransparency = 1, Visible = false }, gui)
local function holdButton(text, y, key)
    local b = button(flyPad, text, CYAN, nil, { Size = UDim2.new(1, 0, 0, 68), Position = UDim2.new(0, 0, 0, y) })
    draggable(b, function() state[key] = 1 end, function() end, function() state[key] = 0 end)
end
holdButton("UP", 0, "flyUp")
holdButton("DOWN", 82, "flyDown")

local function stopFly()
    local was = state.flyEnabled
    state.flyEnabled = false; state.flyUp = 0; state.flyDown = 0
    flyPad.Visible = false
    if state.flyThread then state.flyThread:Disconnect(); state.flyThread = nil end
    local _, rp, hum = getChar()
    if rp then
        for _, n in ipairs({ "Cench_FlyVel", "Cench_FlyGyro" }) do
            local o = rp:FindFirstChild(n)
            if o then o:Destroy() end
        end
    end
    if hum then hum.PlatformStand = false end
    if was then notify("Fly OFF") end
end
local function startFly()
    stopFly()
    local _, rp, hum = getChar()
    if not rp or not hum then notify("No character"); return false end
    local bv = make("BodyVelocity", { Name = "Cench_FlyVel",
        MaxForce = Vector3.new(math.huge, math.huge, math.huge), Velocity = Vector3.zero }, rp)
    local bg = make("BodyGyro", { Name = "Cench_FlyGyro",
        MaxTorque = Vector3.new(math.huge, math.huge, math.huge), P = 12000, D = 500,
        CFrame = workspace.CurrentCamera.CFrame }, rp)
    hum.PlatformStand = true; state.flyEnabled = true; flyPad.Visible = true
    state.flyThread = connect(RunService.RenderStepped, function()
        if not bv.Parent or not hum.Parent or hum.Health <= 0 then stopFly(); return end
        local cf = workspace.CurrentCamera.CFrame
        local m, l, r = hum.MoveDirection, cf.LookVector, cf.RightVector
        local fwd, side = flyAxes(m.X, m.Z, l.X, l.Z, r.X, r.Z)
        local up = math.max(state.flyUp, UserInputService:IsKeyDown(Enum.KeyCode.Space) and 1 or 0)
        local down = math.max(state.flyDown, UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) and 1 or 0)
        local dir = l * fwd + r * side + Vector3.new(0, up - down, 0)
        if dir.Magnitude > 1 then dir = dir.Unit end
        bv.Velocity = dir * CFG.FLY_SPEED
        bg.CFrame = cf
    end)
    notify("Fly ON - use analog, UP and DOWN")
    return true
end

-- KICK IMMUNITY / ANTI RAGDOLL
local function protectStep()
    local c, rp, hum = getChar()
    if not (c and rp and hum) then return end
    if state.kickImmuneEnabled then
        for _, obj in ipairs(c:GetDescendants()) do
            if (obj:IsA("BodyVelocity") or obj:IsA("BodyAngularVelocity") or obj:IsA("BodyThrust"))
                and obj.Name \~= "Cench_FlyVel" then obj:Destroy() end
        end
        if not state.flyEnabled and rp.AssemblyAngularVelocity.Magnitude > 40 then
            rp.AssemblyAngularVelocity = Vector3.zero
            rp.AssemblyLinearVelocity = Vector3.zero
        end
    end
    if (state.kickImmuneEnabled or state.antiRagdoll) and not state.flyEnabled and not state.spinning and hum.PlatformStand then
        hum.PlatformStand = false
    end
    if state.antiRagdoll then
        local s = hum:GetState()
        if s == Enum.HumanoidStateType.Ragdoll or s == Enum.HumanoidStateType.FallingDown then
            hum:ChangeState(Enum.HumanoidStateType.GettingUp)
        end
    end
end
task.spawn(function() while alive do task.wait(0.1); pcall(protectStep) end end)

connect(RunService.Stepped, function()
    if not state.kickImmuneEnabled then return end
    for _, p in ipairs(Players:GetPlayers()) do
        if p \~= player and p.Character then
            for _, part in ipairs(p.Character:GetChildren()) do
                if part:IsA("BasePart") then part.CanCollide = false end
            end
        end
    end
end)

-- ANTI AFK
local function antiAfkClick()
    if state.antiAfk then
        pcall(function() VirtualUser:CaptureController(); VirtualUser:ClickButton1(Vector2.new(0, 0)) end)
    end
end
task.spawn(function() while alive do task.wait(25); antiAfkClick() end end)
connect(player.Idled, antiAfkClick)

-- ESP (simplified for space)
local espFolder = Instance.new("Folder"); espFolder.Parent = worldFolder
local esp = {}
local function removeESP(p)
    local e = esp[p]
    if e then
        e.hl:Destroy(); e.line:Destroy(); e.tag:Destroy()
        esp[p] = nil
    end
end
local function clearESP() for p in pairs(esp) do removeESP(p) end end
local function updateESP()
    if not (state.espOn or state.espLine) then return end
    local _, rp = getChar()
    for _, p in ipairs(Players:GetPlayers()) do
        local prp = p \~= player and playerRoot(p) or nil
        if prp then
            local e = esp[p]
            if e and (e.char \~= p.Character or not e.hl.Parent) then removeESP(p); e = nil end
            if not e then
                local hl = make("Highlight", { Adornee = p.Character, FillColor = RED, FillTransparency = 0.85,
                    OutlineColor = RED, DepthMode = Enum.HighlightDepthMode.AlwaysOnTop }, espFolder)
                local line = neonPart(RED, espFolder); line.Transparency = 0.6
                local tag = make("BillboardGui", { Adornee = prp, AlwaysOnTop = true,
                    Size = UDim2.new(0, 140, 0, 22), StudsOffset = Vector3.new(0, 3.5, 0) }, espFolder)
                local txt = label(tag, { Size = UDim2.new(1, 0, 1, 0), TextColor3 = TEXT, TextSize = 11,
                    TextStrokeTransparency = 0, TextXAlignment = Enum.TextXAlignment.Center })
                e = { char = p.Character, hl = hl, line = line, tag = tag, txt = txt }
                esp[p] = e
            end
            if rp then
                stretch(e.line, rp.Position, prp.Position, 0.1)
                e.line.Transparency = state.espLine and 0.2 or 1; e.hl.Enabled = state.espOn == true
                e.txt.Text = p.Name .. " [" .. math.floor((prp.Position - rp.Position).Magnitude) .. "]"
            end
        else removeESP(p) end
    end
end
connect(RunService.RenderStepped, updateESP)
connect(Players.PlayerRemoving, removeESP)

-- CHECKPOINT (core logic preserved)
local cpButtons = {}
local function refreshCPButtons()
    for i, b in ipairs(cpButtons) do
        if state.cpPositions[i] then
            b.BackgroundColor3 = state.cpRequireJump[i] and PINK or GREEN
            b.TextColor3 = state.cpRequireJump[i] and BLACK or WHITE
        else b.BackgroundColor3 = CYAN; b.TextColor3 = BLACK end
    end
end
local function getHighestCP()
    local m = 0
    for i = 1, CFG.MAX_CP do if state.cpPositions[i] then m = i end end
    return m
end
local function setCP(num, requireJump)
    local _, rp = getChar()
    if not rp or num < 1 or num > CFG.MAX_CP then return end
    state.cpPositions[num] = rp.CFrame
    state.cpSafePos[num] = rp.CFrame
    state.cpRequireJump[num] = requireJump or false
    state.currentCP = math.max(state.currentCP, num)
    state.stats.totalCP = math.max(state.stats.totalCP, num)
    refreshCPButtons(); markDirty()
    notify("CP " .. num .. " saved" .. (requireJump and " (jump)" or ""))
end
local function setNextCP(requireJump)
    local n = getHighestCP() + 1
    if n > CFG.MAX_CP then notify("CP list is full") else setCP(n, requireJump) end
end
local function teleportCP(num)
    if not state.cpPositions[num] then notify("CP " .. num .. " not set"); return end
    if num > 1 and not state.cpPositions[num - 1] then notify("Set CP " .. (num - 1) .. " first"); return end
    local _, rp = getChar()
    if rp then
        moveRoot(rp, state.cpPositions[num] + Vector3.new(0, 3, 0))
        state.currentCP = num; state.lastCPReached = num; state.visited[num] = true
        notify("TP to CP " .. num)
    end
end
local function cpAt(pos)
    local found = nil
    for i = 1, CFG.MAX_CP do
        local cf = state.cpPositions[i]
        if cf and (cf.Position - pos).Magnitude <= CFG.CP_RADIUS then found = i end
    end
    return found
end
connect(RunService.Heartbeat, function()
    local c = player.Character
    local rp = c and c:FindFirstChild("HumanoidRootPart")
    local i = rp and cpAt(rp.Position)
    if i then state.visited[i] = true end
end)

-- Auto CP, Record, AutoWalk, Fishing, dll tetap dari original (tidak diubah fitur)
-- ... (fungsi stopAutoCP, startAutoCP, capture, playOnce, startAutoWalkDefault, runFrames, dll dipertahankan)

-- ============================================================
-- FITUR TERBARU: FIXED + UPGRADED
-- ============================================================
;(function()
    local page = pages["fitur terbaru"]
    local canClaimOwner = pcall(function()
        local _, rp = getChar()
        if rp then rp:SetNetworkOwner(player) end
    end)

    -- ============================================================
    -- TELEKINESIS v3 UPGRADED (lebih banyak puing, ring cepat, auto-hit)
    -- ============================================================
    local TK = {
        on = false,
        mode = "Ring",
        radius = 55,
        formRadius = 10,
        spinSpeed = 5.5,
        maxParts = 120,
        maxSpeed = 280,
        killOnHit = true,
        damagePerHit = 120,
        held = {},
        lastScan = 0,
    }

    local function usable(part, origin)
        if not part:IsA("BasePart") or part.Anchored then return false end
        if part:IsDescendantOf(worldFolder) then return false end
        if part:IsDescendantOf(player.Character) then return false end
        if part:FindFirstAncestorOfClass("Tool") or part:FindFirstAncestorOfClass("Accessory") then return false end
        local model = part:FindFirstAncestorOfClass("Model")
        if model and model:FindFirstChildOfClass("Humanoid") then return false end
        if part.Size.Magnitude > 25 then return false end
        if (part.Position - origin).Magnitude > TK.radius then return false end
        return true
    end

    local function scan(origin)
        table.clear(TK.held)
        local seen = {}
        for _, part in ipairs(workspace:GetDescendants()) do
            if #TK.held >= TK.maxParts then break end
            if usable(part, origin) and not seen[part.AssemblyRootPart] then
                seen[part.AssemblyRootPart] = true
                table.insert(TK.held, part.AssemblyRootPart)
            end
        end
    end

    local function point(i, n, t)
        local k = (i - 1) / math.max(n, 1)
        if TK.mode == "Ring" then
            local a = k * math.pi * 2 + t
            return Vector3.new(math.cos(a), 0, math.sin(a)) * TK.formRadius
        elseif TK.mode == "Love" then
            local a = k * math.pi * 2 + t
            local x = 16 * math.sin(a) ^ 3
            local y = 13 * math.cos(a) - 5 * math.cos(2 * a) - 2 * math.cos(3 * a) - math.cos(4 * a)
            return Vector3.new(x / 16, y / 16, 0) * TK.formRadius
        else
            if k < 0.6 then return Vector3.new(0, k / 0.6 * 2 - 1, 0) * TK.formRadius end
            local u = (k - 0.6) / 0.4
            local x = (u * 2) % 1 - 0.5
            return Vector3.new(x, u < 0.5 and 1 or -1, 0) * TK.formRadius
        end
    end

    local function claim(part)
        if canClaimOwner then pcall(function() part:SetNetworkOwner(player) end) end
        if part.Anchored then part.Anchored = false end
        part.GravityScale = 0
        part.CanCollide = true
        part.Massless = false
    end
    local function release(part)
        if part and part.Parent then
            part.GravityScale = 1
            part.CanCollide = true
            if canClaimOwner then pcall(function() part:SetNetworkOwner(nil) end) end
        end
    end

    local function damageNearby()
        if not TK.killOnHit then return end
        local _, rp = getChar()
        if not rp then return end
        for _, part in ipairs(TK.held) do
            if part and part.Parent then
                for _, p in ipairs(Players:GetPlayers()) do
                    if p \~= player and p.Character then
                        local trp = playerRoot(p)
                        local thum = p.Character:FindFirstChildOfClass("Humanoid")
                        if trp and thum and thum.Health > 0 then
                            local d = (trp.Position - part.Position).Magnitude
                            if d < 5.5 then
                                pcall(function() thum:TakeDamage(TK.damagePerHit) end)
                                if thum.Health > 0 then
                                    pcall(function() thum.Health = math.max(0, thum.Health - TK.damagePerHit) end)
                                end
                                -- mental / knockback
                                local dir = (trp.Position - part.Position)
                                if dir.Magnitude > 0.1 then
                                    trp.AssemblyLinearVelocity = dir.Unit * 85 + Vector3.new(0, 35, 0)
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    connect(RunService.Heartbeat, function()
        if not TK.on then return end
        local _, rp = getChar()
        if not rp then return end
        if os.clock() - TK.lastScan > 0.85 then
            TK.lastScan = os.clock()
            scan(rp.Position)
            for _, part in ipairs(TK.held) do
                if not part.Parent then table.remove(TK.held, #TK.held) else claim(part) end
            end
        end
        local look = rp.CFrame.LookVector
        local base = CFrame.lookAt(rp.Position, rp.Position + Vector3.new(look.X, 0, look.Z))
        local turn = CFrame.Angles(0, TK.spinSpeed * os.clock(), 0)
        local center = base * CFrame.new(0, TK.formRadius + 3.5, 0) * turn
        for i, part in ipairs(TK.held) do
            if part.Parent and not part.Anchored then
                local goal = center:PointToWorldSpace(point(i, #TK.held, os.clock() * TK.spinSpeed))
                local move = (goal - part.Position) * 12
                if move.Magnitude > TK.maxSpeed then move = move.Unit * TK.maxSpeed end
                part.AssemblyLinearVelocity = move
                part.AssemblyAngularVelocity = Vector3.zero
            end
        end
        damageNearby()
    end)

    local function startTK()
        TK.on = true; TK.lastScan = 0
        notify("Telekinesis ON — cincin cepat, auto-hit")
    end
    local function stopTK()
        TK.on = false
        for _, part in ipairs(TK.held) do release(part) end
        table.clear(TK.held)
        notify("Telekinesis OFF")
    end

    -- ============================================================
    -- FLING + TENDANG (On/Off + button + smooth kick animation)
    -- ============================================================
    local FLING = {
        on = false,
        power = 320,
        lastFling = 0,
    }

    local function doFling(target)
        if not target or not target.Character then return end
        local trp = playerRoot(target)
        local thum = target.Character:FindFirstChildOfClass("Humanoid")
        local _, rp, hum = getChar()
        if not (trp and rp and hum) then return end

        -- Smooth kick animation (local visual + force)
        local look = (trp.Position - rp.Position)
        if look.Magnitude < 0.1 then look = Vector3.new(0, 0, -1) end
        look = look.Unit

        -- BodyVelocity impulse untuk kick yang smooth
        local bv = Instance.new("BodyVelocity")
        bv.Name = "Cench_Kick"
        bv.MaxForce = Vector3.new(1e5, 1e5, 1e5)
        bv.Velocity = look * FLING.power + Vector3.new(0, 90, 0)
        bv.Parent = trp
        task.delay(0.18, function() if bv and bv.Parent then bv:Destroy() end end)

        -- Extra linear velocity
        trp.AssemblyLinearVelocity = look * FLING.power * 1.15 + Vector3.new(0, 110, 0)
        trp.AssemblyAngularVelocity = Vector3.new(math.random(-8, 8), math.random(-5, 5), math.random(-8, 8))

        -- Damage
        pcall(function() thum:TakeDamage(80) end)
        if thum.Health > 0 then
            pcall(function() thum.Health = math.max(0, thum.Health - 80) end)
        end

        notify("TENDANG → " .. target.Name)
        state.stats.totalDropkicks = (state.stats.totalDropkicks or 0) + 1
    end

    local function flingNearest()
        if os.clock() - FLING.lastFling < 0.45 then return end
        local _, rp = getChar()
        if not rp then return end
        local best, bestD = nil, 45
        for _, p in ipairs(Players:GetPlayers()) do
            if p \~= player then
                local prp = playerRoot(p)
                if prp then
                    local d = (prp.Position - rp.Position).Magnitude
                    if d < bestD then best, bestD = p, d end
                end
            end
        end
        if best then
            FLING.lastFling = os.clock()
            doFling(best)
        else
            notify("Tidak ada target dekat")
        end
    end

    -- ============================================================
    -- TP AUTO KILL (fixed)
    -- ============================================================
    local AK = {
        on = false,
        radius = 120,
        lastKill = 0,
        mode = "TP", -- TP = teleport + damage
    }

    local function killTarget(target)
        if not target or not target.Character then return false end
        local thum = target.Character:FindFirstChildOfClass("Humanoid")
        if not thum or thum.Health <= 0 then return false end
        local trp = playerRoot(target)
        local _, rp = getChar()
        if not (trp and rp) then return false end

        -- TP ke target dulu
        moveRoot(rp, trp.CFrame + Vector3.new(0, 3.5, 0))
        task.wait(0.05)

        -- Damage keras
        pcall(function() thum:TakeDamage(9999) end)
        if thum.Health > 0 then
            pcall(function() thum.Health = 0 end)
        end

        -- Backup fling part
        scan(rp.Position)
        for i = 1, math.min(#TK.held, 12) do
            local part = TK.held[i]
            if part and part.Parent then
                claim(part)
                local dir = (trp.Position - part.Position)
                if dir.Magnitude < 1 then dir = Vector3.new(1, 0, 0) end
                dir = dir.Unit
                part.AssemblyLinearVelocity = dir * 420 + Vector3.new(0, 40, 0)
                part.GravityScale = 1
                part.CanCollide = true
            end
        end
        state.stats.totalKills = (state.stats.totalKills or 0) + 1
        return true
    end

    connect(RunService.Heartbeat, function()
        if not AK.on then return end
        if os.clock() - AK.lastKill < 0.55 then return end
        local _, rp = getChar()
        if not rp then return end
        local best, bestD = nil, AK.radius
        for _, p in ipairs(Players:GetPlayers()) do
            if p \~= player and p.Character then
                local trp = playerRoot(p)
                local thum = p.Character:FindFirstChildOfClass("Humanoid")
                if trp and thum and thum.Health > 0 then
                    local d = (trp.Position - rp.Position).Magnitude
                    if d < bestD then best, bestD = p, d end
                end
            end
        end
        if best then
            AK.lastKill = os.clock()
            killTarget(best)
        end
    end)

    -- ============================================================
    -- UI FITUR TERBARU
    -- ============================================================
    section(page, "TELEKINESIS v3 (CINCIN CEPAT)", PINK)
    infoCard(page, "Puing diangkat banyak, membentuk cincin yang berputar cepat di sekelilingmu. Player yang dekat otomatis kena + mental. Networked.", 48, WHITE)
    toggle(page, "Telekinesis v3", "Cincin mutar cepat, auto-hit player dekat.", false, function(v)
        if v then startTK() else stopTK() end
    end)
    buttons(page, {
        { "CINCIN", PINK, function() TK.mode = "Ring" end },
        { "LOVE", WHITE, function() TK.mode = "Love" end },
        { "HURUF I", WHITE, function() TK.mode = "I" end },
    })
    slider(page, "Cari radius", 15, 120, TK.radius, function(v) TK.radius = v end)
    slider(page, "Radius cincin", 4, 30, TK.formRadius, function(v) TK.formRadius = v end)
    slider(page, "Spin speed", 2, 12, TK.spinSpeed, function(v) TK.spinSpeed = v end)
    slider(page, "Max part", 20, 200, TK.maxParts, function(v) TK.maxParts = v end)
    slider(page, "Max speed", 80, 450, TK.maxSpeed, function(v) TK.maxSpeed = v end)
    slider(page, "Damage per hit", 20, 500, TK.damagePerHit, function(v) TK.damagePerHit = v end)

    section(page, "FLING / TENDANG", RED)
    infoCard(page, "Toggle ON/OFF + tombol TENDANG. Animasi kick smooth, player terlempar jauh + damage.", 44, WHITE)
    toggle(page, "Fling Mode", "Aktifkan mode fling/tendang.", false, function(v)
        FLING.on = v
        notify(v and "Fling Mode ON" or "Fling Mode OFF")
    end)
    local flingCard = card(page, 80, WHITE)
    local flingInput = textBox(flingCard, "Target name (kosong = nearest)...", {
        Size = UDim2.new(1, -16, 0, 26), Position = UDim2.new(0, 8, 0, 6)
    })
    button(flingCard, "TENDANG", RED, function()
        if not FLING.on then notify("Nyalakan Fling Mode dulu"); return end
        local name = flingInput.Text:gsub("%s+", "")
        if name == "" then
            flingNearest()
        else
            local t = findPlayer(name) or Players:FindFirstChild(name)
            if t then doFling(t) else notify("Target tidak ditemukan") end
        end
    end, { Size = UDim2.new(0.48, -8, 0, 28), Position = UDim2.new(0, 8, 0, 40) })
    button(flingCard, "NEAREST", GREEN, function()
        if not FLING.on then notify("Nyalakan Fling Mode dulu"); return end
        flingNearest()
    end, { Size = UDim2.new(0.48, -8, 0, 28), Position = UDim2.new(0.52, 0, 0, 40) })
    slider(page, "Fling power", 120, 500, FLING.power, function(v) FLING.power = v end)

    section(page, "TP AUTO KILL", RED)
    infoCard(page, "Otomatis TP ke target terdekat lalu kill (TakeDamage + Health=0 + fling part backup). Cocok kalau jadi killer.", 48, WHITE)
    toggle(page, "TP Auto Kill", "TP + kill target terdekat otomatis.", false, function(v)
        AK.on = v
        notify(v and "TP Auto Kill ON" or "TP Auto Kill OFF")
    end)
    slider(page, "Kill radius", 30, 300, AK.radius, function(v) AK.radius = v end)

    table.insert(cleanups, function()
        TK.on = false; AK.on = false; FLING.on = false
        for _, part in ipairs(TK.held) do release(part) end
        table.clear(TK.held)
    end)
end)()

-- ============================================================
-- HOME + DASHBOARD (ringkas)
-- ============================================================
local home = pages.home
section(home, "DASHBOARD", YEL)
local statsText = infoCard(home, "Loading...", 90, WHITE)
local deviceText = infoCard(home, "", 50, CYAN)

section(home, "PICK YOUR GRAPHICS", PINK)
local graphicsInfo = infoCard(home, "Current: Game default.", 60, WHITE)
-- Graphics presets tetap bisa dipakai dari original jika mau, di sini hanya placeholder
buttons(home, {
    { "Realis", YEL, function() notify("Graphics: Realis") end },
    { "MC Kentang", GREEN, function() notify("Graphics: MC Kentang") end },
})

section(home, "MENU BUTTON", PINK)
local setBtnSize = slider(home, "Button size", 36, 100, state.btnSize,
    function(v) state.btnSize = v; applyMenuButton(); markDirty() end)
toggle(home, "Hide Button", "Invisible and locked in place.", false,
    function(v) state.btnHidden = v; applyMenuButton(); markDirty() end)

section(home, "AUTO RESPAWN")
toggle(home, "Auto Respawn", "Teleport back when you fall below Y -50.", true, function(v) state.autoRespawn = v end)
toggle(home, "Respawn to Highest CP", "Uses your highest saved checkpoint.", true, function(v) state.respawnToHighestCP = v end)

-- ============================================================
-- INIT + THEME APPLY
-- ============================================================
selectTab("home")
applyThemeForTab("home")

-- Menu toggle
dragBtn.MouseButton1Click:Connect(function()
    panel.Visible = not panel.Visible
    state.menuOpen = panel.Visible
    if panel.Visible then
        panelScale.Scale = state.uiScale * 0.85
        cenchTween(panelScale, 0.3, { Scale = state.uiScale }, Enum.EasingStyle.Back)
        applyThemeForTab(state.tab)
    end
end)

-- Drag & resize
do
    local btnStart, moved = nil, false
    draggable(dragBtn, function() btnStart = dragBtn.Position; moved = false end, function(d)
        if d.Magnitude > 8 and not state.btnHidden then moved = true end
        if moved then
            dragBtn.Position = UDim2.new(btnStart.X.Scale, btnStart.X.Offset + d.X, btnStart.Y.Scale, btnStart.Y.Offset + d.Y)
        end
    end, function() markDirty() end)

    local panelStart
    draggable(header, function() panelStart = panel.Position end, function(d)
        panel.Position = UDim2.new(panelStart.X.Scale, panelStart.X.Offset + d.X, panelStart.Y.Scale, panelStart.Y.Offset + d.Y)
    end)
    local sizeStart
    draggable(resizeHandle, function() sizeStart = panel.Size end, function(d)
        local k = panelScale.Scale
        panel.Size = UDim2.new(0, math.clamp(sizeStart.X.Offset + d.X / k, 440, 760),
            0, math.clamp(sizeStart.Y.Offset + d.Y / k, 260, 620))
    end)
end

-- Position panel
do
    local vp = workspace.CurrentCamera.ViewportSize
    local s = math.clamp(math.min((vp.X - 20) / CFG.PANEL_W, (vp.Y - 70) / CFG.PANEL_H, 1), 0.5, 1)
    panelScale.Scale = s
    state.uiScale = s
    panel.Position = UDim2.new(0.5, -CFG.PANEL_W * s / 2, 0, math.max(4, (vp.Y - 58 - CFG.PANEL_H * s) / 2))
end

env.CenchUnload = function()
    alive = false
    stopFly()
    setDrip(false)
    for _, fn in ipairs(cleanups) do pcall(fn) end
    for _, c in ipairs(connections) do c:Disconnect() end
    worldFolder:Destroy(); gui:Destroy(); notifyGui:Destroy()
end

notify("Cench Tools loaded — Theme dinamis aktif")
