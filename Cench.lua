
-- Cench Tools v28 | Dark Card UI + HOROR + FLING
-- BAGIAN 1 DARI 2 (paste ini dulu)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local VirtualUser = game:GetService("VirtualUser")
local HttpService = game:GetService("HttpService")
local SoundService = game:GetService("SoundService")
local TeleportService = game:GetService("TeleportService")
local Stats = game:GetService("Stats")
local player = Players.LocalPlayer

local REPO = "https://raw.githubusercontent.com/VRSGFXWEB/sc-cench/refs/heads/main/"
local CFG = {
    RECORD_INTERVAL = 0.05, BASE_SPEED = 16, SAFE_MAX_SPEED = 200,
    TP_COOLDOWN = 0.8, JITTER = 0.06, AUTO_RESPAWN_DELAY = 0.05,
    MUSIC_API_BASE = "https://api.nexadev.my.id/api/ytplay",
    MUSIC_API_KEY = "RS-P5IZ8$cR", MAX_CP = 20,
    PANEL_W = 560, PANEL_H = 360,
    BG_URL = REPO .. "sakura.png", BG_FALLBACK_URL = REPO .. "bg.png",
    BACKUP_URL = REPO .. "backup.json",
    LONGJUMP_BASE = 50, LONGJUMP_MAX = 200,
    SPAMJUMP_BONUS = 15, SPAMJUMP_MAX = 350,
    CP_RADIUS = 8, DROP_FALL = 60,
    FLY_SPEED = 60, FALL_Y = -50,
    KNIFE_KEYWORDS = { "knife", "pisau", "stab", "blade", "dagger", "tusuk" },
    KILL_RANGE = 6, APPROACH_SPEED = 120, APPROACH_TIMEOUT = 8,
    FLING_VELOCITY = 1200, FLING_SPIN = 200, FLING_DURATION = 2.5,
    ESP_NEAR_COLOR = Color3.fromRGB(255, 60, 60),
    ESP_KILLER_COLOR = Color3.fromRGB(160, 60, 255),
    HOROR_PRESET = {
        ClockTime = 0, Brightness = 1.2, GlobalShadows = true,
        Ambient = Color3.fromRGB(30, 20, 25),
        OutdoorAmbient = Color3.fromRGB(50, 30, 40),
        ExposureCompensation = -0.2,
        Tint = Color3.fromRGB(180, 60, 60),
        Saturation = 0.1, Contrast = 0.25,
        BloomIntensity = 0.8, SunRaysIntensity = 0.2,
        AtmosphereDensity = 0.45,
    },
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
    hororEspOn = false, killerMode = false, killerThread = nil,
    flingActive = false, flingThread = nil,
    hororGfxOn = false, refleksiOn = false, refleksiSaved = {},
    stats = { startTime = os.clock(), totalRecorded = 0, totalAutoWalk = 0, totalCP = 0,
        totalMusicPlayed = 0, totalKills = 0, totalFish = 0, totalSold = 0, totalDropkicks = 0 },
}

local env = (getgenv and getgenv()) or _G
if env.CenchUnload then pcall(env.CenchUnload) end
local alive = true
local connections, cleanups = {}, {}
local function connect(signal, fn)
    local c = signal:Connect(fn)
    table.insert(connections, c)
    return c
end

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
    if type(s) ~= "string" or not s:match("^%s*https?://") then return false end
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
    if type(node) ~= "table" or depth > 4 then return nil end
    for _, k in ipairs({ "title", "judul", "videoTitle", "name" }) do
        if type(node[k]) == "string" and node[k] ~= "" then return node[k] end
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
    if type(node) ~= "table" or depth > 4 then return nil end
    if #node > 0 and type(node[1]) == "table" then return node end
    for _, k in ipairs({ "result", "results", "data", "items" }) do
        local l = findList(node[k], depth + 1)
        if l then return l end
    end
    return nil
end
local function findThumb(node, depth)
    if type(node) ~= "table" or depth > 5 then return nil end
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
    if type(decoded) ~= "table" then return tracks end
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
    if type(body) ~= "string" or #body < 12 then return nil end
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
local function parseTitles(text)
    local out, seen = {}, {}
    for line in tostring(text):gmatch("[^\r\n]+") do
        local t = line:gsub("^%s*%d+[%.%)]%s+", ""):gsub("^%s*[%-%*]%s+", ""):match("^%s*(.-)%s*$")
        if t ~= "" and not seen[t:lower()] and #out < 200 then
            seen[t:lower()] = true
            table.insert(out, t:sub(1, 120))
        end
    end
    return out
end
local function isKnifeTool(tool)
    if not tool or not tool:IsA("Tool") then return false end
    local n = tool.Name:lower()
    for _, k in ipairs(CFG.KNIFE_KEYWORDS) do
        if n:find(k, 1, true) then return true end
    end
    return false
end
local function hasKnife(p)
    if not p or p == player then return false end
    local c = p.Character
    if not c then return false end
    for _, d in ipairs(c:GetDescendants()) do
        if d:IsA("Tool") and isKnifeTool(d) then return true end
    end
    local bp = p:FindFirstChild("Backpack")
    if bp then
        for _, d in ipairs(bp:GetChildren()) do
            if d:IsA("Tool") and isKnifeTool(d) then return true end
        end
    end
    return false
end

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

YEL = Color3.fromRGB(124, 98, 240)
PINK = Color3.fromRGB(98, 80, 196)
CYAN = Color3.fromRGB(44, 44, 60)
RED = Color3.fromRGB(200, 62, 80)
BLACK = Color3.fromRGB(46, 46, 62)
WHITE = Color3.fromRGB(23, 23, 31)
CREAM = Color3.fromRGB(14, 14, 19)
ORANGE = Color3.fromRGB(58, 48, 104)
GREEN = Color3.fromRGB(52, 150, 105)
TEXT = Color3.fromRGB(236, 236, 244)
SUB = Color3.fromRGB(145, 145, 166)
HOROR = Color3.fromRGB(120, 30, 40)
PURPLE = Color3.fromRGB(160, 60, 255)

function cenchTween(obj, time, props, style)
    local t = game:GetService("TweenService"):Create(obj,
        TweenInfo.new(time, style or Enum.EasingStyle.Quint, Enum.EasingDirection.Out), props)
    t:Play()
    return t
end

local dirty = false
local function markDirty() dirty = true end

local guiParent = player:WaitForChild("PlayerGui")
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
    c.CornerRadius = UDim.new(0, r or 9); c.Parent = obj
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
local header = make("Frame", { Size = UDim2.new(1, -12, 0, 44), Position = UDim2.new(0, 6, 0, 6),
    BackgroundColor3 = WHITE, Active = true, ZIndex = 3 }, panel)
border(header)
label(header, { Size = UDim2.new(0, 120, 1, 0), Position = UDim2.new(0, 10, 0, 0),
    Text = "cenchhub v28", Font = Enum.Font.GothamBlack, TextSize = 14 })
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
        pages[id].Position = UDim2.new(0, 28, 0, 0)
        cenchTween(pages[id], 0.3, { Position = UDim2.new(0, 0, 0, 0) })
    end
    for k, b in pairs(tabButtons) do
        local active = (k == id)
        b.BackgroundColor3 = active and ORANGE or WHITE
        b.TextColor3 = active and TEXT or SUB
    end
end
for i, name in ipairs({ "HOME", "SURVIVAL", "RECORD", "FISHING", "VISUAL", "UTILITY", "EXTRA", "PLUS", "HOROR" }) do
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
    if not row or row.order ~= order then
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
        if p ~= player and (p.Name:lower():sub(1, #text) == text or p.DisplayName:lower():sub(1, #text) == text) then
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

local jumpDefaults = nil
local function rememberJump(hum)
    if not jumpDefaults or jumpDefaults.hum ~= hum then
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
    state.speed = v; state.speedOn = v ~= CFG.BASE_SPEED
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

local function protectStep()
    local c, rp, hum = getChar()
    if not (c and rp and hum) then return end
    if state.kickImmuneEnabled then
        for _, obj in ipairs(c:GetDescendants()) do
            if (obj:IsA("BodyVelocity") or obj:IsA("BodyAngularVelocity") or obj:IsA("BodyThrust"))
                and obj.Name ~= "Cench_FlyVel" and obj.Name ~= "Cench_FlingVel"
                and obj.Name ~= "Cench_FlingSpin" then obj:Destroy() end
        end
        if not state.flyEnabled and rp.AssemblyAngularVelocity.Magnitude > 40 then
            rp.AssemblyAngularVelocity = Vector3.zero
            rp.AssemblyLinearVelocity = Vector3.zero
        end
    end
    if (state.kickImmuneEnabled or state.antiRagdoll) and not state.flyEnabled and hum.PlatformStand then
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
        if p ~= player and p.Character then
            for _, part in ipairs(p.Character:GetDescendants()) do
                if part:IsA("BasePart") then part.CanCollide = false end
            end
        end
    end
end)
do
    local MAX_LINEAR, MAX_UP, MAX_ANGULAR = 300, 500, 40
    local lastGood, lastRoot
    connect(RunService.Heartbeat, function()
        local _, rp = getChar()
        if not (state.kickImmuneEnabled and rp) or state.flyEnabled or state.hidden then lastGood = nil; return end
        if rp ~= lastRoot then lastRoot, lastGood = rp, nil end
        local v = rp.AssemblyLinearVelocity
        local flung = Vector3.new(v.X, 0, v.Z).Magnitude > MAX_LINEAR or v.Y > MAX_UP
            or rp.AssemblyAngularVelocity.Magnitude > MAX_ANGULAR
        if not flung then lastGood = rp.CFrame; return end
        rp.AssemblyAngularVelocity = Vector3.zero
        rp.AssemblyLinearVelocity = Vector3.zero
        if lastGood then rp.CFrame = lastGood end
    end)
end

local function antiAfkClick()
    if state.antiAfk then
        pcall(function() VirtualUser:CaptureController(); VirtualUser:ClickButton1(Vector2.new(0, 0)) end)
    end
end
task.spawn(function() while alive do task.wait(25); antiAfkClick() end end)
connect(player.Idled, antiAfkClick)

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
    if not state.espOn then return end
    local _, rp = getChar()
    for _, p in ipairs(Players:GetPlayers()) do
        local prp = p ~= player and playerRoot(p) or nil
        if prp then
            local e = esp[p]
            if e and (e.char ~= p.Character or not e.hl.Parent) then removeESP(p); e = nil end
            if not e then
                local hl = make("Highlight", { Adornee = p.Character, FillColor = RED, FillTransparency = 0.7,
                    OutlineColor = TEXT, DepthMode = Enum.HighlightDepthMode.AlwaysOnTop }, espFolder)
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
                e.txt.Text = p.Name .. " [" .. math.floor((prp.Position - rp.Position).Magnitude) .. "]"
            end
        else removeESP(p) end
    end
end
connect(RunService.RenderStepped, updateESP)
connect(Players.PlayerRemoving, removeESP)

local hororEspFolder = Instance.new("Folder"); hororEspFolder.Parent = worldFolder
local hororEsp = {}
local function removeHororESP(p)
    local e = hororEsp[p]
    if e then
        if e.hl then e.hl:Destroy() end
        if e.line then e.line:Destroy() end
        if e.tag then e.tag:Destroy() end
        hororEsp[p] = nil
    end
end
local function clearHororESP() for p in pairs(hororEsp) do removeHororESP(p) end end
local function updateHororESP()
    if not state.hororEspOn then return end
    local _, rp = getChar()
    for _, p in ipairs(Players:GetPlayers()) do
        local prp = p ~= player and playerRoot(p) or nil
        if prp then
            local killer = hasKnife(p)
            local color = killer and CFG.ESP_KILLER_COLOR or CFG.ESP_NEAR_COLOR
            local e = hororEsp[p]
            if e and (e.char ~= p.Character or not e.hl.Parent) then removeHororESP(p); e = nil end
            if not e then
                local hl = make("Highlight", { Adornee = p.Character,
                    FillColor = color, FillTransparency = 0.65,
                    OutlineColor = color:Lerp(Color3.new(1,1,1), 0.35),
                    DepthMode = Enum.HighlightDepthMode.AlwaysOnTop }, hororEspFolder)
                local line = neonPart(color, hororEspFolder); line.Transparency = 0.55
                local tag = make("BillboardGui", { Adornee = prp, AlwaysOnTop = true,
                    Size = UDim2.new(0, 160, 0, 24), StudsOffset = Vector3.new(0, 3.8, 0) }, hororEspFolder)
                local txt = label(tag, { Size = UDim2.new(1, 0, 1, 0), TextColor3 = color, TextSize = 11,
                    TextStrokeTransparency = 0, TextStrokeColor3 = Color3.new(0,0,0),
                    TextXAlignment = Enum.TextXAlignment.Center })
                e = { char = p.Character, hl = hl, line = line, tag = tag, txt = txt }
                hororEsp[p] = e
            end
            e.hl.FillColor = color
            e.hl.OutlineColor = color:Lerp(Color3.new(1,1,1), 0.35)
            e.line.Color = color
            e.txt.TextColor3 = color
            if rp then
                stretch(e.line, rp.Position, prp.Position, 0.12)
                e.txt.Text = (killer and "[KILLER] " or "") .. p.Name ..
                    " [" .. math.floor((prp.Position - rp.Position).Magnitude) .. "]"
            end
        else removeHororESP(p) end
    end
end
connect(RunService.RenderStepped, updateHororESP)
connect(Players.PlayerRemoving, removeHororESP)

local killStatus = "Idle"
local function findKnifeInChar()
    local c = getChar()
    if not c then return nil end
    for _, d in ipairs(c:GetDescendants()) do
        if d:IsA("Tool") and isKnifeTool(d) then return d end
    end
    local bp = player:FindFirstChild("Backpack")
    if bp then
        for _, d in ipairs(bp:GetChildren()) do
            if d:IsA("Tool") and isKnifeTool(d) then return d end
        end
    end
    return nil
end
local function tryKill(target)
    local _, rp, hum = getChar()
    local trp = target.Character and target.Character:FindFirstChild("HumanoidRootPart")
    local thum = target.Character and target.Character:FindFirstChildOfClass("Humanoid")
    if not (rp and hum and trp and thum) then return false end
    if thum.Health <= 0 then return false end
    if (rp.Position - trp.Position).Magnitude > CFG.KILL_RANGE then return false end
    local knife = findKnifeInChar()
    if knife then
        if knife.Parent ~= player.Character then
            hum:EquipTool(knife)
            task.wait(0.05)
        end
        pcall(function() knife:Activate() end)
    end
    if fireproximityprompt then
        for _, d in ipairs(target.Character:GetDescendants()) do
            if d:IsA("ProximityPrompt") then
                pcall(fireproximityprompt, d)
            end
        end
    end
    state.stats.totalKills = state.stats.totalKills + 1
    return true
end
local function autoKillLoop()
    while state.killerMode and alive do
        local _, rp, hum = getChar()
        if not (rp and hum) or hum.Health <= 0 then task.wait(0.3); continue end
        local best, bestD = nil, math.huge
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= player then
                local prp = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
                local ph = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
                if prp and ph and ph.Health > 0 then
                    local d = (rp.Position - prp.Position).Magnitude
                    if d < bestD then best, bestD = p, d end
                end
            end
        end
        if best then
            killStatus = "Target: " .. best.Name .. " (" .. math.floor(bestD) .. ")"
            if bestD > CFG.KILL_RANGE then
                hum.WalkSpeed = CFG.APPROACH_SPEED
                local prp = best.Character:FindFirstChild("HumanoidRootPart")
                if prp then hum:MoveTo(prp.Position) end
                local t0 = os.clock()
                while state.killerMode and os.clock() - t0 < CFG.APPROACH_TIMEOUT do
                    local _, rp2 = getChar()
                    local prp2 = best.Character and best.Character:FindFirstChild("HumanoidRootPart")
                    if not (rp2 and prp2) then break end
                    if (rp2.Position - prp2.Position).Magnitude <= CFG.KILL_RANGE then break end
                    hum:MoveTo(prp2.Position)
                    task.wait(0.05)
                end
            end
            if state.killerMode then
                tryKill(best)
                task.wait(0.15)
            end
        else
            killStatus = "No target"
            task.wait(0.3)
        end
    end
    local _, _, h2 = getChar()
    if h2 and not state.speedOn then h2.WalkSpeed = CFG.BASE_SPEED end
end
local function startKiller()
    if state.killerThread then task.cancel(state.killerThread); state.killerThread = nil end
    state.killerMode = true
    state.killerThread = task.spawn(autoKillLoop)
end
local function stopKiller()
    state.killerMode = false
    if state.killerThread then task.cancel(state.killerThread); state.killerThread = nil end
    local _, rp, hum = getChar()
    if rp and hum then hum:MoveTo(rp.Position) end
    if hum and not state.speedOn then hum.WalkSpeed = CFG.BASE_SPEED end
end

local function doFling(dir)
    local _, rp, hum = getChar()
    if not (rp and hum) then return end
    local d = Vector3.new(dir.X, 0, dir.Z)
    if d.Magnitude < 0.01 then d = rp.CFrame.LookVector end
    d = d.Unit
    local bv = make("BodyVelocity", { Name = "Cench_FlingVel",
        MaxForce = Vector3.new(math.huge, math.huge, math.huge),
        Velocity = d * CFG.FLING_VELOCITY + Vector3.new(0, 80, 0) }, rp)
    local bav = make("BodyAngularVelocity", { Name = "Cench_FlingSpin",
        MaxTorque = Vector3.new(math.huge, math.huge, math.huge),
        AngularVelocity = Vector3.new(
            math.random(-CFG.FLING_SPIN, CFG.FLING_SPIN),
            math.random(-CFG.FLING_SPIN, CFG.FLING_SPIN),
            math.random(-CFG.FLING_SPIN, CFG.FLING_SPIN)) }, rp)
    local a0 = make("Attachment", { Position = Vector3.new(0, 2, 0) }, rp)
    local a1 = make("Attachment", { Position = Vector3.new(0, -2, 0) }, rp)
    local trail = make("Trail", { Attachment0 = a0, Attachment1 = a1, Lifetime = 0.5, LightEmission = 1,
        Color = ColorSequence.new(Color3.fromRGB(255, 50, 50), PURPLE),
        Transparency = NumberSequence.new(0, 1) }, rp)
    task.delay(CFG.FLING_DURATION, function()
        if bv.Parent then bv:Destroy() end
        if bav.Parent then bav:Destroy() end
        if trail.Parent then trail:Destroy() end
        if a0.Parent then a0:Destroy() end
        if a1.Parent then a1:Destroy() end
    end)
end
local function startFlingAnalog()
    if state.flingThread then task.cancel(state.flingThread); state.flingThread = nil end
    state.flingActive = true
    state.flingThread = task.spawn(function()
        while state.flingActive and alive do
            local c, rp, h = getChar()
            if not (rp and h) then break end
            local dir = h.MoveDirection
            if dir.Magnitude < 0.05 then dir = rp.CFrame.LookVector end
            doFling(dir)
            task.wait(0.25)
        end
    end)
end
local function stopFling()
    state.flingActive = false
    if state.flingThread then task.cancel(state.flingThread); state.flingThread = nil end
    local _, rp = getChar()
    if rp then
        for _, n in ipairs({ "Cench_FlingVel", "Cench_FlingSpin" }) do
            local o = rp:FindFirstChild(n)
            if o then o:Destroy() end
        end
    end
end

local hororOrig = nil
local hororFx = {}
local function saveHororLighting()
    if hororOrig then return end
    hororOrig = {}
    for _, k in ipairs({ "ClockTime", "Brightness", "GlobalShadows", "Ambient",
        "OutdoorAmbient", "ExposureCompensation" }) do
        hororOrig[k] = Lighting[k]
    end
end
local function applyHororGraphics(on)
    if on == state.hororGfxOn then return end
    state.hororGfxOn = on
    if not on then
        for _, fx in ipairs(hororFx) do if fx.Parent then fx:Destroy() end end
        hororFx = {}
        if hororOrig then
            for k, v in pairs(hororOrig) do Lighting[k] = v end
            hororOrig = nil
        end
        return
    end
    saveHororLighting()
    local P = CFG.HOROR_PRESET
    Lighting.ClockTime = P.ClockTime
    Lighting.Brightness = P.Brightness
    Lighting.GlobalShadows = P.GlobalShadows
    Lighting.Ambient = P.Ambient
    Lighting.OutdoorAmbient = P.OutdoorAmbient
    Lighting.ExposureCompensation = P.ExposureCompensation
    local cc = make("ColorCorrectionEffect", { TintColor = P.Tint, Saturation = P.Saturation, Contrast = P.Contrast }, Lighting)
    local bloom = make("BloomEffect", { Intensity = P.BloomIntensity }, Lighting)
    local rays = make("SunRaysEffect", { Intensity = P.SunRaysIntensity }, Lighting)
    local atmo = make("Atmosphere", { Density = P.AtmosphereDensity, Color = P.Tint }, Lighting)
    hororFx = { cc, bloom, rays, atmo }
end
local function applyRefleksi(on)
    if on == state.refleksiOn then return end
    state.refleksiOn = on
    if on then
        local params = OverlapParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = { worldFolder }
        local _, rp = getChar()
        if not rp then return end
        local parts = workspace:GetPartBoundsInBox(rp.CFrame, Vector3.new(200, 200, 200), params)
        for _, part in ipairs(parts) do
            if part:IsA("BasePart") and not part:IsA("Terrain") and not part:IsDescendantOf(worldFolder) then
                state.refleksiSaved[part] = { Material = part.Material, Reflectance = part.Reflectance }
                part.Material = Enum.Material.Glass
                part.Reflectance = 0.15
            end
        end
    else
        for part, data in pairs(state.refleksiSaved) do
            if part.Parent then
                part.Material = data.Material
                part.Reflectance = data.Reflectance
            end
        end
        table.clear(state.refleksiSaved)
    end
end

local flingBtn = make("TextButton", { Size = UDim2.new(0, 78, 0, 78),
    Position = UDim2.new(1, -110, 1, -210), BackgroundColor3 = HOROR,
    Text = "FLING", TextColor3 = TEXT, Font = Enum.Font.GothamBlack, TextSize = 13,
    AutoButtonColor = false, Active = true, ZIndex = 99998 }, gui)
round(flingBtn, 39)
make("UIStroke", { Color = PURPLE, Thickness = 2 }, flingBtn)
flingBtn.InputBegan:Connect(function(input)
    local t = input.UserInputType
    if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
        startFlingAnalog()
    end
end)
flingBtn.InputEnded:Connect(function(input)
    local t = input.UserInputType
    if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
        stopFling()
    end
end)
table.insert(cleanups, stopFling)

local hororPage = pages.horor
do
    section(hororPage, "MODE HOROR", HOROR)
    toggle(hororPage, "ESP Horor", "Killer (pisau) ungu, biasa merah.", false,
        function(v) state.hororEspOn = v; if not v then clearHororESP() end end)
    toggle(hororPage, "Killer Mode", "Auto kejar + auto tusuk pakai pisau.", false,
        function(v) if v then startKiller() else stopKiller() end end)
    section(hororPage, "GRAFIS", PURPLE)
    toggle(hororPage, "Grafik Horor", "Shadow, gelap, tint merah, bloom, sunrays.", false,
        applyHororGraphics)
    toggle(hororPage, "Refleksi (Glass)", "Ganti material part sekitar jadi Glass. Bisa turunin FPS.", false,
        applyRefleksi)
    section(hororPage, "FLING", HOROR)
    infoCard(hororPage, "Tombol FLING di kiri bawah. Tahan + arahin analog/WASD. Lepas = berhenti.", 46, WHITE)
    section(hororPage, "STATUS", CYAN)
    local statusLbl = infoCard(hororPage, "Idle", 26, WHITE)
    task.spawn(function()
        while alive do
            task.wait(0.2)
            if hororPage.Visible then
                statusLbl.Text = "Killer: " .. (state.killerMode and killStatus or "OFF") ..
                    "\nESP: " .. (state.hororEspOn and "ON" or "OFF") ..
                    " | Fling: " .. (state.flingActive and "ON" or "OFF") ..
                    " | Gfx: " .. (state.hororGfxOn and "ON" or "OFF") ..
                    " | Glass: " .. (state.refleksiOn and "ON" or "OFF")
            end
        end
    end)
    table.insert(cleanups, function()
        stopKiller(); stopFling(); clearHororESP()
        if state.hororGfxOn then applyHororGraphics(false) end
        if state.refleksiOn then applyRefleksi(false) end
    end)
end

local PRESETS = {
    { "Realis", "Afternoon light, shadows and soft bloom.", 15, 2.5, true, { 255, 250, 245 }, 0.15, 0.30, 0.25 },
    { "MC Kentang", "No shadows, no particles.", 12, 1.5, false, { 255, 255, 255 }, -0.2, 0.1, 0 },
    { "Sakura", "Pink mood with glowing bloom.", 14, 2, true, { 255, 190, 210 }, 0.1, 0.3, 0.7 },
    { "Senja", "Golden sunset with sun rays.", 17.6, 2.2, true, { 255, 214, 180 }, 0.18, 0.32, 0.45 },
    { "Malam", "Blue night. Darker view.", 0, 2, true, { 150, 170, 255 }, 0, 0.25, 0.2 },
    { "Horor", "Dark horror mood. Shadows, red tint, bloom.", 0, 1.2, true, { 180, 60, 60 }, 0.1, 0.45, 0.8 },
    { "Pagi", "Soft morning light.", 7, 2, true, { 255, 240, 220 }, 0.05, 0.25, 0.2 },
    { "Siang", "Bright clear noon, rich color.", 13.2, 2.6, true, { 255, 253, 248 }, 0.16, 0.24, 0.2 },
}
local original = {
    ClockTime = Lighting.ClockTime, Brightness = Lighting.Brightness, GlobalShadows = Lighting.GlobalShadows,
    Ambient = Lighting.Ambient, OutdoorAmbient = Lighting.OutdoorAmbient,
    ExposureCompensation = Lighting.ExposureCompensation,
}
local themeFx, hiddenFx, disabledFx = {}, {}, {}
local function resetGraphics()
    if #themeFx == 0 then return end
    for _, fx in ipairs(themeFx) do fx:Destroy() end
    themeFx = {}
    for obj, parent in pairs(hiddenFx) do pcall(function() obj.Parent = parent end) end
    hiddenFx = {}
    for obj in pairs(disabledFx) do pcall(function() obj.Enabled = true end) end
    disabledFx = {}
    for k, v in pairs(original) do Lighting[k] = v end
end
local function disableFx(obj)
    if obj:IsA("ParticleEmitter") or obj:IsA("Trail") or obj:IsA("Smoke") or obj:IsA("Fire")
        or obj:IsA("Sparkles") or obj:IsA("PostEffect") then
        if obj.Enabled then disabledFx[obj] = true; obj.Enabled = false end
    end
end
local setThemeStatus = {}
local function applyTheme(name)
    local p
    for _, q in ipairs(PRESETS) do if q[1] == name then p = q end end
    resetGraphics()
    if p then
        for _, o in ipairs(Lighting:GetChildren()) do
            if o:IsA("Atmosphere") then hiddenFx[o] = Lighting; o.Parent = nil
            elseif o:IsA("PostEffect") then disableFx(o) end
        end
        Lighting.ClockTime = p[3]; Lighting.Brightness = p[4]; Lighting.GlobalShadows = p[5]
        local tint = Color3.fromRGB(p[6][1], p[6][2], p[6][3])
        local cc = make("ColorCorrectionEffect", { TintColor = tint, Saturation = p[7],
            Contrast = name == "Realis" and 0.18 or 0 }, Lighting)
        local atmo = make("Atmosphere", { Density = p[8] }, Lighting)
        if name == "Sakura" then atmo.Color = tint end
        local bloom = make("BloomEffect", { Intensity = p[9] }, Lighting)
        themeFx = { cc, atmo, bloom }
        if name == "Senja" then
            cc.Contrast = 0.12
            atmo.Color = Color3.fromRGB(255, 190, 140); atmo.Decay = Color3.fromRGB(190, 90, 70)
            atmo.Haze = 1.8; atmo.Glare = 0.6
            Lighting.OutdoorAmbient = Color3.fromRGB(150, 110, 100)
            Lighting.Ambient = Color3.fromRGB(90, 65, 70)
            table.insert(themeFx, make("SunRaysEffect", { Intensity = 0.14, Spread = 0.8 }, Lighting))
        elseif name == "Siang" then
            cc.Contrast = 0.14
            atmo.Color = Color3.fromRGB(199, 220, 255); atmo.Decay = Color3.fromRGB(106, 140, 190)
            atmo.Haze = 0.6; atmo.Glare = 0.1
            Lighting.OutdoorAmbient = Color3.fromRGB(140, 145, 155)
            Lighting.ExposureCompensation = 0.05
            table.insert(themeFx, make("SunRaysEffect", { Intensity = 0.05, Spread = 0.6 }, Lighting))
        elseif name == "Horor" then
            cc.Contrast = 0.25
            atmo.Color = Color3.fromRGB(180, 60, 60); atmo.Decay = Color3.fromRGB(90, 40, 50)
            atmo.Haze = 2.0; atmo.Glare = 0.5
            Lighting.OutdoorAmbient = Color3.fromRGB(50, 30, 40)
            Lighting.Ambient = Color3.fromRGB(30, 20, 25)
            table.insert(themeFx, make("SunRaysEffect", { Intensity = 0.2, Spread = 0.9 }, Lighting))
        end
        if name == "MC Kentang" then
            bloom.Enabled = false
            for _, o in ipairs(workspace:GetDescendants()) do
                if not o:IsDescendantOf(worldFolder) then disableFx(o) end
            end
        end
    end
    for _, fn in ipairs(setThemeStatus) do fn(name) end
    notify("Graphics: " .. name)
end
-- BAGIAN 1 DARI 2 SELESAI. Lanjut paste BAGIAN 2 tepat di bawah baris ini.
-- Cench Tools v28 | Dark Card UI + HOROR + FLING
-- BAGIAN 1 DARI 2 (paste ini dulu)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local VirtualUser = game:GetService("VirtualUser")
local HttpService = game:GetService("HttpService")
local SoundService = game:GetService("SoundService")
local TeleportService = game:GetService("TeleportService")
local Stats = game:GetService("Stats")
local player = Players.LocalPlayer

local REPO = "https://raw.githubusercontent.com/VRSGFXWEB/sc-cench/refs/heads/main/"
local CFG = {
    RECORD_INTERVAL = 0.05, BASE_SPEED = 16, SAFE_MAX_SPEED = 200,
    TP_COOLDOWN = 0.8, JITTER = 0.06, AUTO_RESPAWN_DELAY = 0.05,
    MUSIC_API_BASE = "https://api.nexadev.my.id/api/ytplay",
    MUSIC_API_KEY = "RS-P5IZ8$cR", MAX_CP = 20,
    PANEL_W = 560, PANEL_H = 360,
    BG_URL = REPO .. "sakura.png", BG_FALLBACK_URL = REPO .. "bg.png",
    BACKUP_URL = REPO .. "backup.json",
    LONGJUMP_BASE = 50, LONGJUMP_MAX = 200,
    SPAMJUMP_BONUS = 15, SPAMJUMP_MAX = 350,
    CP_RADIUS = 8, DROP_FALL = 60,
    FLY_SPEED = 60, FALL_Y = -50,
    KNIFE_KEYWORDS = { "knife", "pisau", "stab", "blade", "dagger", "tusuk" },
    KILL_RANGE = 6, APPROACH_SPEED = 120, APPROACH_TIMEOUT = 8,
    FLING_VELOCITY = 1200, FLING_SPIN = 200, FLING_DURATION = 2.5,
    ESP_NEAR_COLOR = Color3.fromRGB(255, 60, 60),
    ESP_KILLER_COLOR = Color3.fromRGB(160, 60, 255),
    HOROR_PRESET = {
        ClockTime = 0, Brightness = 1.2, GlobalShadows = true,
        Ambient = Color3.fromRGB(30, 20, 25),
        OutdoorAmbient = Color3.fromRGB(50, 30, 40),
        ExposureCompensation = -0.2,
        Tint = Color3.fromRGB(180, 60, 60),
        Saturation = 0.1, Contrast = 0.25,
        BloomIntensity = 0.8, SunRaysIntensity = 0.2,
        AtmosphereDensity = 0.45,
    },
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
    hororEspOn = false, killerMode = false, killerThread = nil,
    flingActive = false, flingThread = nil,
    hororGfxOn = false, refleksiOn = false, refleksiSaved = {},
    stats = { startTime = os.clock(), totalRecorded = 0, totalAutoWalk = 0, totalCP = 0,
        totalMusicPlayed = 0, totalKills = 0, totalFish = 0, totalSold = 0, totalDropkicks = 0 },
}

local env = (getgenv and getgenv()) or _G
if env.CenchUnload then pcall(env.CenchUnload) end
local alive = true
local connections, cleanups = {}, {}
local function connect(signal, fn)
    local c = signal:Connect(fn)
    table.insert(connections, c)
    return c
end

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
    if type(s) ~= "string" or not s:match("^%s*https?://") then return false end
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
    if type(node) ~= "table" or depth > 4 then return nil end
    for _, k in ipairs({ "title", "judul", "videoTitle", "name" }) do
        if type(node[k]) == "string" and node[k] ~= "" then return node[k] end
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
    if type(node) ~= "table" or depth > 4 then return nil end
    if #node > 0 and type(node[1]) == "table" then return node end
    for _, k in ipairs({ "result", "results", "data", "items" }) do
        local l = findList(node[k], depth + 1)
        if l then return l end
    end
    return nil
end
local function findThumb(node, depth)
    if type(node) ~= "table" or depth > 5 then return nil end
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
    if type(decoded) ~= "table" then return tracks end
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
    if type(body) ~= "string" or #body < 12 then return nil end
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
local function parseTitles(text)
    local out, seen = {}, {}
    for line in tostring(text):gmatch("[^\r\n]+") do
        local t = line:gsub("^%s*%d+[%.%)]%s+", ""):gsub("^%s*[%-%*]%s+", ""):match("^%s*(.-)%s*$")
        if t ~= "" and not seen[t:lower()] and #out < 200 then
            seen[t:lower()] = true
            table.insert(out, t:sub(1, 120))
        end
    end
    return out
end
local function isKnifeTool(tool)
    if not tool or not tool:IsA("Tool") then return false end
    local n = tool.Name:lower()
    for _, k in ipairs(CFG.KNIFE_KEYWORDS) do
        if n:find(k, 1, true) then return true end
    end
    return false
end
local function hasKnife(p)
    if not p or p == player then return false end
    local c = p.Character
    if not c then return false end
    for _, d in ipairs(c:GetDescendants()) do
        if d:IsA("Tool") and isKnifeTool(d) then return true end
    end
    local bp = p:FindFirstChild("Backpack")
    if bp then
        for _, d in ipairs(bp:GetChildren()) do
            if d:IsA("Tool") and isKnifeTool(d) then return true end
        end
    end
    return false
end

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

YEL = Color3.fromRGB(124, 98, 240)
PINK = Color3.fromRGB(98, 80, 196)
CYAN = Color3.fromRGB(44, 44, 60)
RED = Color3.fromRGB(200, 62, 80)
BLACK = Color3.fromRGB(46, 46, 62)
WHITE = Color3.fromRGB(23, 23, 31)
CREAM = Color3.fromRGB(14, 14, 19)
ORANGE = Color3.fromRGB(58, 48, 104)
GREEN = Color3.fromRGB(52, 150, 105)
TEXT = Color3.fromRGB(236, 236, 244)
SUB = Color3.fromRGB(145, 145, 166)
HOROR = Color3.fromRGB(120, 30, 40)
PURPLE = Color3.fromRGB(160, 60, 255)

function cenchTween(obj, time, props, style)
    local t = game:GetService("TweenService"):Create(obj,
        TweenInfo.new(time, style or Enum.EasingStyle.Quint, Enum.EasingDirection.Out), props)
    t:Play()
    return t
end

local dirty = false
local function markDirty() dirty = true end

local guiParent = player:WaitForChild("PlayerGui")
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
    c.CornerRadius = UDim.new(0, r or 9); c.Parent = obj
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
local header = make("Frame", { Size = UDim2.new(1, -12, 0, 44), Position = UDim2.new(0, 6, 0, 6),
    BackgroundColor3 = WHITE, Active = true, ZIndex = 3 }, panel)
border(header)
label(header, { Size = UDim2.new(0, 120, 1, 0), Position = UDim2.new(0, 10, 0, 0),
    Text = "cenchhub v28", Font = Enum.Font.GothamBlack, TextSize = 14 })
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
        pages[id].Position = UDim2.new(0, 28, 0, 0)
        cenchTween(pages[id], 0.3, { Position = UDim2.new(0, 0, 0, 0) })
    end
    for k, b in pairs(tabButtons) do
        local active = (k == id)
        b.BackgroundColor3 = active and ORANGE or WHITE
        b.TextColor3 = active and TEXT or SUB
    end
end
for i, name in ipairs({ "HOME", "SURVIVAL", "RECORD", "FISHING", "VISUAL", "UTILITY", "EXTRA", "PLUS", "HOROR" }) do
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
    if not row or row.order ~= order then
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
        if p ~= player and (p.Name:lower():sub(1, #text) == text or p.DisplayName:lower():sub(1, #text) == text) then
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

local jumpDefaults = nil
local function rememberJump(hum)
    if not jumpDefaults or jumpDefaults.hum ~= hum then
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
    state.speed = v; state.speedOn = v ~= CFG.BASE_SPEED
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

local function protectStep()
    local c, rp, hum = getChar()
    if not (c and rp and hum) then return end
    if state.kickImmuneEnabled then
        for _, obj in ipairs(c:GetDescendants()) do
            if (obj:IsA("BodyVelocity") or obj:IsA("BodyAngularVelocity") or obj:IsA("BodyThrust"))
                and obj.Name ~= "Cench_FlyVel" and obj.Name ~= "Cench_FlingVel"
                and obj.Name ~= "Cench_FlingSpin" then obj:Destroy() end
        end
        if not state.flyEnabled and rp.AssemblyAngularVelocity.Magnitude > 40 then
            rp.AssemblyAngularVelocity = Vector3.zero
            rp.AssemblyLinearVelocity = Vector3.zero
        end
    end
    if (state.kickImmuneEnabled or state.antiRagdoll) and not state.flyEnabled and hum.PlatformStand then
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
        if p ~= player and p.Character then
            for _, part in ipairs(p.Character:GetDescendants()) do
                if part:IsA("BasePart") then part.CanCollide = false end
            end
        end
    end
end)
do
    local MAX_LINEAR, MAX_UP, MAX_ANGULAR = 300, 500, 40
    local lastGood, lastRoot
    connect(RunService.Heartbeat, function()
        local _, rp = getChar()
        if not (state.kickImmuneEnabled and rp) or state.flyEnabled or state.hidden then lastGood = nil; return end
        if rp ~= lastRoot then lastRoot, lastGood = rp, nil end
        local v = rp.AssemblyLinearVelocity
        local flung = Vector3.new(v.X, 0, v.Z).Magnitude > MAX_LINEAR or v.Y > MAX_UP
            or rp.AssemblyAngularVelocity.Magnitude > MAX_ANGULAR
        if not flung then lastGood = rp.CFrame; return end
        rp.AssemblyAngularVelocity = Vector3.zero
        rp.AssemblyLinearVelocity = Vector3.zero
        if lastGood then rp.CFrame = lastGood end
    end)
end

local function antiAfkClick()
    if state.antiAfk then
        pcall(function() VirtualUser:CaptureController(); VirtualUser:ClickButton1(Vector2.new(0, 0)) end)
    end
end
task.spawn(function() while alive do task.wait(25); antiAfkClick() end end)
connect(player.Idled, antiAfkClick)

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
    if not state.espOn then return end
    local _, rp = getChar()
    for _, p in ipairs(Players:GetPlayers()) do
        local prp = p ~= player and playerRoot(p) or nil
        if prp then
            local e = esp[p]
            if e and (e.char ~= p.Character or not e.hl.Parent) then removeESP(p); e = nil end
            if not e then
                local hl = make("Highlight", { Adornee = p.Character, FillColor = RED, FillTransparency = 0.7,
                    OutlineColor = TEXT, DepthMode = Enum.HighlightDepthMode.AlwaysOnTop }, espFolder)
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
                e.txt.Text = p.Name .. " [" .. math.floor((prp.Position - rp.Position).Magnitude) .. "]"
            end
        else removeESP(p) end
    end
end
connect(RunService.RenderStepped, updateESP)
connect(Players.PlayerRemoving, removeESP)

local hororEspFolder = Instance.new("Folder"); hororEspFolder.Parent = worldFolder
local hororEsp = {}
local function removeHororESP(p)
    local e = hororEsp[p]
    if e then
        if e.hl then e.hl:Destroy() end
        if e.line then e.line:Destroy() end
        if e.tag then e.tag:Destroy() end
        hororEsp[p] = nil
    end
end
local function clearHororESP() for p in pairs(hororEsp) do removeHororESP(p) end end
local function updateHororESP()
    if not state.hororEspOn then return end
    local _, rp = getChar()
    for _, p in ipairs(Players:GetPlayers()) do
        local prp = p ~= player and playerRoot(p) or nil
        if prp then
            local killer = hasKnife(p)
            local color = killer and CFG.ESP_KILLER_COLOR or CFG.ESP_NEAR_COLOR
            local e = hororEsp[p]
            if e and (e.char ~= p.Character or not e.hl.Parent) then removeHororESP(p); e = nil end
            if not e then
                local hl = make("Highlight", { Adornee = p.Character,
                    FillColor = color, FillTransparency = 0.65,
                    OutlineColor = color:Lerp(Color3.new(1,1,1), 0.35),
                    DepthMode = Enum.HighlightDepthMode.AlwaysOnTop }, hororEspFolder)
                local line = neonPart(color, hororEspFolder); line.Transparency = 0.55
                local tag = make("BillboardGui", { Adornee = prp, AlwaysOnTop = true,
                    Size = UDim2.new(0, 160, 0, 24), StudsOffset = Vector3.new(0, 3.8, 0) }, hororEspFolder)
                local txt = label(tag, { Size = UDim2.new(1, 0, 1, 0), TextColor3 = color, TextSize = 11,
                    TextStrokeTransparency = 0, TextStrokeColor3 = Color3.new(0,0,0),
                    TextXAlignment = Enum.TextXAlignment.Center })
                e = { char = p.Character, hl = hl, line = line, tag = tag, txt = txt }
                hororEsp[p] = e
            end
            e.hl.FillColor = color
            e.hl.OutlineColor = color:Lerp(Color3.new(1,1,1), 0.35)
            e.line.Color = color
            e.txt.TextColor3 = color
            if rp then
                stretch(e.line, rp.Position, prp.Position, 0.12)
                e.txt.Text = (killer and "[KILLER] " or "") .. p.Name ..
                    " [" .. math.floor((prp.Position - rp.Position).Magnitude) .. "]"
            end
        else removeHororESP(p) end
    end
end
connect(RunService.RenderStepped, updateHororESP)
connect(Players.PlayerRemoving, removeHororESP)

local killStatus = "Idle"
local function findKnifeInChar()
    local c = getChar()
    if not c then return nil end
    for _, d in ipairs(c:GetDescendants()) do
        if d:IsA("Tool") and isKnifeTool(d) then return d end
    end
    local bp = player:FindFirstChild("Backpack")
    if bp then
        for _, d in ipairs(bp:GetChildren()) do
            if d:IsA("Tool") and isKnifeTool(d) then return d end
        end
    end
    return nil
end
local function tryKill(target)
    local _, rp, hum = getChar()
    local trp = target.Character and target.Character:FindFirstChild("HumanoidRootPart")
    local thum = target.Character and target.Character:FindFirstChildOfClass("Humanoid")
    if not (rp and hum and trp and thum) then return false end
    if thum.Health <= 0 then return false end
    if (rp.Position - trp.Position).Magnitude > CFG.KILL_RANGE then return false end
    local knife = findKnifeInChar()
    if knife then
        if knife.Parent ~= player.Character then
            hum:EquipTool(knife)
            task.wait(0.05)
        end
        pcall(function() knife:Activate() end)
    end
    if fireproximityprompt then
        for _, d in ipairs(target.Character:GetDescendants()) do
            if d:IsA("ProximityPrompt") then
                pcall(fireproximityprompt, d)
            end
        end
    end
    state.stats.totalKills = state.stats.totalKills + 1
    return true
end
local function autoKillLoop()
    while state.killerMode and alive do
        local _, rp, hum = getChar()
        if not (rp and hum) or hum.Health <= 0 then task.wait(0.3); continue end
        local best, bestD = nil, math.huge
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= player then
                local prp = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
                local ph = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
                if prp and ph and ph.Health > 0 then
                    local d = (rp.Position - prp.Position).Magnitude
                    if d < bestD then best, bestD = p, d end
                end
            end
        end
        if best then
            killStatus = "Target: " .. best.Name .. " (" .. math.floor(bestD) .. ")"
            if bestD > CFG.KILL_RANGE then
                hum.WalkSpeed = CFG.APPROACH_SPEED
                local prp = best.Character:FindFirstChild("HumanoidRootPart")
                if prp then hum:MoveTo(prp.Position) end
                local t0 = os.clock()
                while state.killerMode and os.clock() - t0 < CFG.APPROACH_TIMEOUT do
                    local _, rp2 = getChar()
                    local prp2 = best.Character and best.Character:FindFirstChild("HumanoidRootPart")
                    if not (rp2 and prp2) then break end
                    if (rp2.Position - prp2.Position).Magnitude <= CFG.KILL_RANGE then break end
                    hum:MoveTo(prp2.Position)
                    task.wait(0.05)
                end
            end
            if state.killerMode then
                tryKill(best)
                task.wait(0.15)
            end
        else
            killStatus = "No target"
            task.wait(0.3)
        end
    end
    local _, _, h2 = getChar()
    if h2 and not state.speedOn then h2.WalkSpeed = CFG.BASE_SPEED end
end
local function startKiller()
    if state.killerThread then task.cancel(state.killerThread); state.killerThread = nil end
    state.killerMode = true
    state.killerThread = task.spawn(autoKillLoop)
end
local function stopKiller()
    state.killerMode = false
    if state.killerThread then task.cancel(state.killerThread); state.killerThread = nil end
    local _, rp, hum = getChar()
    if rp and hum then hum:MoveTo(rp.Position) end
    if hum and not state.speedOn then hum.WalkSpeed = CFG.BASE_SPEED end
end

local function doFling(dir)
    local _, rp, hum = getChar()
    if not (rp and hum) then return end
    local d = Vector3.new(dir.X, 0, dir.Z)
    if d.Magnitude < 0.01 then d = rp.CFrame.LookVector end
    d = d.Unit
    local bv = make("BodyVelocity", { Name = "Cench_FlingVel",
        MaxForce = Vector3.new(math.huge, math.huge, math.huge),
        Velocity = d * CFG.FLING_VELOCITY + Vector3.new(0, 80, 0) }, rp)
    local bav = make("BodyAngularVelocity", { Name = "Cench_FlingSpin",
        MaxTorque = Vector3.new(math.huge, math.huge, math.huge),
        AngularVelocity = Vector3.new(
            math.random(-CFG.FLING_SPIN, CFG.FLING_SPIN),
            math.random(-CFG.FLING_SPIN, CFG.FLING_SPIN),
            math.random(-CFG.FLING_SPIN, CFG.FLING_SPIN)) }, rp)
    local a0 = make("Attachment", { Position = Vector3.new(0, 2, 0) }, rp)
    local a1 = make("Attachment", { Position = Vector3.new(0, -2, 0) }, rp)
    local trail = make("Trail", { Attachment0 = a0, Attachment1 = a1, Lifetime = 0.5, LightEmission = 1,
        Color = ColorSequence.new(Color3.fromRGB(255, 50, 50), PURPLE),
        Transparency = NumberSequence.new(0, 1) }, rp)
    task.delay(CFG.FLING_DURATION, function()
        if bv.Parent then bv:Destroy() end
        if bav.Parent then bav:Destroy() end
        if trail.Parent then trail:Destroy() end
        if a0.Parent then a0:Destroy() end
        if a1.Parent then a1:Destroy() end
    end)
end
local function startFlingAnalog()
    if state.flingThread then task.cancel(state.flingThread); state.flingThread = nil end
    state.flingActive = true
    state.flingThread = task.spawn(function()
        while state.flingActive and alive do
            local c, rp, h = getChar()
            if not (rp and h) then break end
            local dir = h.MoveDirection
            if dir.Magnitude < 0.05 then dir = rp.CFrame.LookVector end
            doFling(dir)
            task.wait(0.25)
        end
    end)
end
local function stopFling()
    state.flingActive = false
    if state.flingThread then task.cancel(state.flingThread); state.flingThread = nil end
    local _, rp = getChar()
    if rp then
        for _, n in ipairs({ "Cench_FlingVel", "Cench_FlingSpin" }) do
            local o = rp:FindFirstChild(n)
            if o then o:Destroy() end
        end
    end
end

local hororOrig = nil
local hororFx = {}
local function saveHororLighting()
    if hororOrig then return end
    hororOrig = {}
    for _, k in ipairs({ "ClockTime", "Brightness", "GlobalShadows", "Ambient",
        "OutdoorAmbient", "ExposureCompensation" }) do
        hororOrig[k] = Lighting[k]
    end
end
local function applyHororGraphics(on)
    if on == state.hororGfxOn then return end
    state.hororGfxOn = on
    if not on then
        for _, fx in ipairs(hororFx) do if fx.Parent then fx:Destroy() end end
        hororFx = {}
        if hororOrig then
            for k, v in pairs(hororOrig) do Lighting[k] = v end
            hororOrig = nil
        end
        return
    end
    saveHororLighting()
    local P = CFG.HOROR_PRESET
    Lighting.ClockTime = P.ClockTime
    Lighting.Brightness = P.Brightness
    Lighting.GlobalShadows = P.GlobalShadows
    Lighting.Ambient = P.Ambient
    Lighting.OutdoorAmbient = P.OutdoorAmbient
    Lighting.ExposureCompensation = P.ExposureCompensation
    local cc = make("ColorCorrectionEffect", { TintColor = P.Tint, Saturation = P.Saturation, Contrast = P.Contrast }, Lighting)
    local bloom = make("BloomEffect", { Intensity = P.BloomIntensity }, Lighting)
    local rays = make("SunRaysEffect", { Intensity = P.SunRaysIntensity }, Lighting)
    local atmo = make("Atmosphere", { Density = P.AtmosphereDensity, Color = P.Tint }, Lighting)
    hororFx = { cc, bloom, rays, atmo }
end
local function applyRefleksi(on)
    if on == state.refleksiOn then return end
    state.refleksiOn = on
    if on then
        local params = OverlapParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = { worldFolder }
        local _, rp = getChar()
        if not rp then return end
        local parts = workspace:GetPartBoundsInBox(rp.CFrame, Vector3.new(200, 200, 200), params)
        for _, part in ipairs(parts) do
            if part:IsA("BasePart") and not part:IsA("Terrain") and not part:IsDescendantOf(worldFolder) then
                state.refleksiSaved[part] = { Material = part.Material, Reflectance = part.Reflectance }
                part.Material = Enum.Material.Glass
                part.Reflectance = 0.15
            end
        end
    else
        for part, data in pairs(state.refleksiSaved) do
            if part.Parent then
                part.Material = data.Material
                part.Reflectance = data.Reflectance
            end
        end
        table.clear(state.refleksiSaved)
    end
end

local flingBtn = make("TextButton", { Size = UDim2.new(0, 78, 0, 78),
    Position = UDim2.new(1, -110, 1, -210), BackgroundColor3 = HOROR,
    Text = "FLING", TextColor3 = TEXT, Font = Enum.Font.GothamBlack, TextSize = 13,
    AutoButtonColor = false, Active = true, ZIndex = 99998 }, gui)
round(flingBtn, 39)
make("UIStroke", { Color = PURPLE, Thickness = 2 }, flingBtn)
flingBtn.InputBegan:Connect(function(input)
    local t = input.UserInputType
    if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
        startFlingAnalog()
    end
end)
flingBtn.InputEnded:Connect(function(input)
    local t = input.UserInputType
    if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
        stopFling()
    end
end)
table.insert(cleanups, stopFling)

local hororPage = pages.horor
do
    section(hororPage, "MODE HOROR", HOROR)
    toggle(hororPage, "ESP Horor", "Killer (pisau) ungu, biasa merah.", false,
        function(v) state.hororEspOn = v; if not v then clearHororESP() end end)
    toggle(hororPage, "Killer Mode", "Auto kejar + auto tusuk pakai pisau.", false,
        function(v) if v then startKiller() else stopKiller() end end)
    section(hororPage, "GRAFIS", PURPLE)
    toggle(hororPage, "Grafik Horor", "Shadow, gelap, tint merah, bloom, sunrays.", false,
        applyHororGraphics)
    toggle(hororPage, "Refleksi (Glass)", "Ganti material part sekitar jadi Glass. Bisa turunin FPS.", false,
        applyRefleksi)
    section(hororPage, "FLING", HOROR)
    infoCard(hororPage, "Tombol FLING di kiri bawah. Tahan + arahin analog/WASD. Lepas = berhenti.", 46, WHITE)
    section(hororPage, "STATUS", CYAN)
    local statusLbl = infoCard(hororPage, "Idle", 26, WHITE)
    task.spawn(function()
        while alive do
            task.wait(0.2)
            if hororPage.Visible then
                statusLbl.Text = "Killer: " .. (state.killerMode and killStatus or "OFF") ..
                    "\nESP: " .. (state.hororEspOn and "ON" or "OFF") ..
                    " | Fling: " .. (state.flingActive and "ON" or "OFF") ..
                    " | Gfx: " .. (state.hororGfxOn and "ON" or "OFF") ..
                    " | Glass: " .. (state.refleksiOn and "ON" or "OFF")
            end
        end
    end)
    table.insert(cleanups, function()
        stopKiller(); stopFling(); clearHororESP()
        if state.hororGfxOn then applyHororGraphics(false) end
        if state.refleksiOn then applyRefleksi(false) end
    end)
end

local PRESETS = {
    { "Realis", "Afternoon light, shadows and soft bloom.", 15, 2.5, true, { 255, 250, 245 }, 0.15, 0.30, 0.25 },
    { "MC Kentang", "No shadows, no particles.", 12, 1.5, false, { 255, 255, 255 }, -0.2, 0.1, 0 },
    { "Sakura", "Pink mood with glowing bloom.", 14, 2, true, { 255, 190, 210 }, 0.1, 0.3, 0.7 },
    { "Senja", "Golden sunset with sun rays.", 17.6, 2.2, true, { 255, 214, 180 }, 0.18, 0.32, 0.45 },
    { "Malam", "Blue night. Darker view.", 0, 2, true, { 150, 170, 255 }, 0, 0.25, 0.2 },
    { "Horor", "Dark horror mood. Shadows, red tint, bloom.", 0, 1.2, true, { 180, 60, 60 }, 0.1, 0.45, 0.8 },
    { "Pagi", "Soft morning light.", 7, 2, true, { 255, 240, 220 }, 0.05, 0.25, 0.2 },
    { "Siang", "Bright clear noon, rich color.", 13.2, 2.6, true, { 255, 253, 248 }, 0.16, 0.24, 0.2 },
}
local original = {
    ClockTime = Lighting.ClockTime, Brightness = Lighting.Brightness, GlobalShadows = Lighting.GlobalShadows,
    Ambient = Lighting.Ambient, OutdoorAmbient = Lighting.OutdoorAmbient,
    ExposureCompensation = Lighting.ExposureCompensation,
}
local themeFx, hiddenFx, disabledFx = {}, {}, {}
local function resetGraphics()
    if #themeFx == 0 then return end
    for _, fx in ipairs(themeFx) do fx:Destroy() end
    themeFx = {}
    for obj, parent in pairs(hiddenFx) do pcall(function() obj.Parent = parent end) end
    hiddenFx = {}
    for obj in pairs(disabledFx) do pcall(function() obj.Enabled = true end) end
    disabledFx = {}
    for k, v in pairs(original) do Lighting[k] = v end
end
local function disableFx(obj)
    if obj:IsA("ParticleEmitter") or obj:IsA("Trail") or obj:IsA("Smoke") or obj:IsA("Fire")
        or obj:IsA("Sparkles") or obj:IsA("PostEffect") then
        if obj.Enabled then disabledFx[obj] = true; obj.Enabled = false end
    end
end
local setThemeStatus = {}
local function applyTheme(name)
    local p
    for _, q in ipairs(PRESETS) do if q[1] == name then p = q end end
    resetGraphics()
    if p then
        for _, o in ipairs(Lighting:GetChildren()) do
            if o:IsA("Atmosphere") then hiddenFx[o] = Lighting; o.Parent = nil
            elseif o:IsA("PostEffect") then disableFx(o) end
        end
        Lighting.ClockTime = p[3]; Lighting.Brightness = p[4]; Lighting.GlobalShadows = p[5]
        local tint = Color3.fromRGB(p[6][1], p[6][2], p[6][3])
        local cc = make("ColorCorrectionEffect", { TintColor = tint, Saturation = p[7],
            Contrast = name == "Realis" and 0.18 or 0 }, Lighting)
        local atmo = make("Atmosphere", { Density = p[8] }, Lighting)
        if name == "Sakura" then atmo.Color = tint end
        local bloom = make("BloomEffect", { Intensity = p[9] }, Lighting)
        themeFx = { cc, atmo, bloom }
        if name == "Senja" then
            cc.Contrast = 0.12
            atmo.Color = Color3.fromRGB(255, 190, 140); atmo.Decay = Color3.fromRGB(190, 90, 70)
            atmo.Haze = 1.8; atmo.Glare = 0.6
            Lighting.OutdoorAmbient = Color3.fromRGB(150, 110, 100)
            Lighting.Ambient = Color3.fromRGB(90, 65, 70)
            table.insert(themeFx, make("SunRaysEffect", { Intensity = 0.14, Spread = 0.8 }, Lighting))
        elseif name == "Siang" then
            cc.Contrast = 0.14
            atmo.Color = Color3.fromRGB(199, 220, 255); atmo.Decay = Color3.fromRGB(106, 140, 190)
            atmo.Haze = 0.6; atmo.Glare = 0.1
            Lighting.OutdoorAmbient = Color3.fromRGB(140, 145, 155)
            Lighting.ExposureCompensation = 0.05
            table.insert(themeFx, make("SunRaysEffect", { Intensity = 0.05, Spread = 0.6 }, Lighting))
        elseif name == "Horor" then
            cc.Contrast = 0.25
            atmo.Color = Color3.fromRGB(180, 60, 60); atmo.Decay = Color3.fromRGB(90, 40, 50)
            atmo.Haze = 2.0; atmo.Glare = 0.5
            Lighting.OutdoorAmbient = Color3.fromRGB(50, 30, 40)
            Lighting.Ambient = Color3.fromRGB(30, 20, 25)
            table.insert(themeFx, make("SunRaysEffect", { Intensity = 0.2, Spread = 0.9 }, Lighting))
        end
        if name == "MC Kentang" then
            bloom.Enabled = false
            for _, o in ipairs(workspace:GetDescendants()) do
                if not o:IsDescendantOf(worldFolder) then disableFx(o) end
            end
        end
    end
    for _, fn in ipairs(setThemeStatus) do fn(name) end
    notify("Graphics: " .. name)
end
