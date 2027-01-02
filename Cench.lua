-- Cench Tools v27 | Dark Card UI | satu file, client-side (Delta / Codex)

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
}

-- Bersihkan instance lama kalau script dieksekusi ulang
local env = (getgenv and getgenv()) or _G
if env.CenchUnload then pcall(env.CenchUnload) end
local alive = true
local connections, cleanups = {}, {}
local function connect(signal, fn)
    local c = signal:Connect(fn)
    table.insert(connections, c)
    return c
end

-- PURE BEGIN (fungsi murni, bisa dites tanpa game)
local function flyAxes(mx, mz, lx, lz, rx, rz)
    -- MoveDirection itu world space: proyeksikan ke arah datar kamera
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

-- Perekam anti jatuh: bagian setelah titik aman terakhir dibuang kalau jatuh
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
-- PURE END
-- ============================================================
-- EXECUTOR HELPERS
-- ============================================================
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
-- GUI PALING ATAS
-- ============================================================
-- Warna sengaja tanpa "local" supaya tidak memakan register level atas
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

-- Global (tanpa local) supaya hemat register
function cenchTween(obj, time, props, style)
    local t = game:GetService("TweenService"):Create(obj,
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
do
    local bg = make("Frame", { Size = UDim2.new(0, 118, 1, -68), Position = UDim2.new(0, 5, 0, 60),
        BackgroundColor3 = Color3.fromRGB(34, 28, 60), ZIndex = 2 }, panel)
    round(bg, 18)
    make("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(90, 80, 140)) }, bg)
end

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

-- Komponen kartu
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
cenchToggles = {} -- global supaya hemat register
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

-- Drag yang cuma ngikutin jari/mouse yang memulai (analog gerak gak ikut geser UI)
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
-- UTIL & LOGIC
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

-- SPEED & JUMP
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
-- Game suka reset nilai humanoid, jadi dipaksa tiap frame selama aktif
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
                and obj.Name ~= "Cench_FlyVel" then obj:Destroy() end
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
        if p ~= player and p.Character then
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

-- ESP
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
        local prp = p ~= player and playerRoot(p) or nil
        if prp then
            local e = esp[p]
            if e and (e.char ~= p.Character or not e.hl.Parent) then removeESP(p); e = nil end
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

-- CHECKPOINT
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

local setAutoCPToggle
local function stopAutoCP()
    state.autoCPEnabled = false
    if state.autoCPThread then task.cancel(state.autoCPThread); state.autoCPThread = nil end
    if state.autoCPBar then state.autoCPBar:Destroy(); state.autoCPBar = nil end
    local _, rp, hum = getChar()
    if rp and hum then hum:MoveTo(rp.Position) end
    if setAutoCPToggle then setAutoCPToggle(false, true) end
end
local function topBar(text, color, y, onStop)
    local bar = make("Frame", { Size = UDim2.new(0, 280, 0, 42), Position = UDim2.new(0.5, -140, 0, y),
        BackgroundColor3 = color, Active = true, ZIndex = 86000 }, gui)
    border(bar, 4)
    local lbl = label(bar, { Size = UDim2.new(1, -100, 1, 0), Position = UDim2.new(0, 10, 0, 0),
        Text = text, Font = Enum.Font.GothamBlack })
    button(bar, "STOP", RED, onStop, { Size = UDim2.new(0, 76, 0, 28), Position = UDim2.new(1, -84, 0.5, -14) })
    return bar, lbl
end
-- Jalan pakai MoveTo; true kalau sampai, false kalau macet 12 detik
local function walkTo(dest, keepGoing)
    local began, lastJump = os.clock(), os.clock()
    while keepGoing() do
        local _, rp, hum = getChar()
        if not rp or not hum then return false end
        local d = dest - rp.Position
        if Vector3.new(d.X, 0, d.Z).Magnitude < 4 and math.abs(d.Y) < 6 then return true end
        hum:MoveTo(dest)
        if os.clock() - lastJump > 1 and (d.Y > 3 or rp.AssemblyLinearVelocity.Magnitude < 2) then
            hum.Jump = true; lastJump = os.clock()
        end
        if os.clock() - began > 12 then return false end
        task.wait(0.1)
    end
    return false
end
local function startAutoCP()
    stopAutoCP()
    if getHighestCP() == 0 then notify("Set at least CP 1 first"); return end
    state.autoCPEnabled = true
    if setAutoCPToggle then setAutoCPToggle(true, true) end
    state.visited = {}
    for i = 1, state.lastCPReached do state.visited[i] = true end
    if not firstMissed(state.cpPositions, state.visited, CFG.MAX_CP) then state.visited = {} end
    local bar, lbl = topBar("Auto CP", WHITE, 100, stopAutoCP)
    state.autoCPBar = bar
    state.autoCPThread = task.spawn(function()
        while state.autoCPEnabled do
            -- selalu ambil CP terkecil yang belum tersentuh, jadi yang kelewat didatangi lagi
            local nxt = firstMissed(state.cpPositions, state.visited, CFG.MAX_CP)
            if not nxt then break end
            local cf = state.cpPositions[nxt]
            lbl.Text = "Auto CP: " .. nxt .. "/" .. getHighestCP()
            local _, rp, hum = getChar()
            local ok = false
            if rp and hum and hum.Health > 0 then
                if state.autoCPMode == "Instant" then
                    moveRoot(rp, cf + Vector3.new(0, 3, 0)); ok = true
                    task.wait(CFG.TP_COOLDOWN)
                else
                    if state.cpRequireJump[nxt] then hum.Jump = true end
                    ok = walkTo(cf.Position, function() return state.autoCPEnabled end)
                end
                if ok then
                    state.visited[nxt] = true
                    state.currentCP = nxt; state.lastCPReached = nxt
                else
                    moveRoot(rp, cf + Vector3.new(0, 3, 0))
                    task.wait(CFG.TP_COOLDOWN)
                end
            else task.wait(1) end
        end
        state.autoCPThread = nil
        notify("Auto CP finished")
        stopAutoCP()
    end)
end

-- RECORD / REPLAY
local recStatus, refreshSavedList
local function nearestIndex(frames)
    local _, rp = getChar()
    if not rp then return 1, math.huge end
    local best, bestD = 1, math.huge
    for i, f in ipairs(frames) do
        local d = (f.pos - rp.Position).Magnitude
        if d < bestD then best, bestD = i, d end
    end
    return best, bestD
end
local capture
do
local resumeMarker
local function setMarker(pos)
    if resumeMarker then resumeMarker:Destroy(); resumeMarker = nil end
    if pos then
        resumeMarker = neonPart(YEL, worldFolder)
        resumeMarker.Size = Vector3.new(2, 8, 2); resumeMarker.Transparency = 0.4
        resumeMarker.CFrame = CFrame.new(pos)
    end
end
capture = function(getRoot, frames, isActive)
    local rec = { frames = frames, commit = 0, cp = 0, paused = false, stable = 0, t = 0 }
    local lastTime, lastPos = os.clock(), nil
    while isActive() do
        local root, hum = getRoot()
        local now = os.clock()
        local dt = math.min(now - lastTime, 0.2)
        lastTime = now
        local pos = root and root.Position
        local safe = rec.frames[rec.commit]
        local fell = not pos or pos.Y < CFG.FALL_Y or (hum and hum.Health <= 0)
            or (lastPos and (pos - lastPos).Magnitude > 25)
            or (safe and pos.Y < safe.y - CFG.DROP_FALL)
        lastPos = pos
        local sample = { fell = fell, dt = dt }
        if not fell then
            local st = hum and hum:GetState()
            sample.vy = root.AssemblyLinearVelocity.Y
            sample.cp = cpAt(pos)
            sample.frame = { pos = pos, x = pos.X, y = pos.Y, z = pos.Z, look = root.CFrame.LookVector,
                jumped = st == Enum.HumanoidStateType.Jumping or st == Enum.HumanoidStateType.Freefall }
        end
        local wasPaused = rec.paused
        local result = recStep(rec, sample, getHighestCP() > 0)
        if result == "rollback" then
            local ref = rec.frames[rec.commit] or rec.origin
            setMarker(ref and ref.pos)
            drawTrail(rec.frames)
            notify("Fall removed. Return to the purple marker")
        elseif wasPaused and not rec.paused then
            setMarker(nil); notify("Recording resumed")
        end
        task.wait(CFG.RECORD_INTERVAL)
    end
    setMarker(nil)
end
end
local function ownRoot() local _, rp, hum = getChar(); return rp, hum end
local function stopRunningSafe()
    state.running = false
    state.autoWalkDefaultActive = false
    if state.autoWalkRunThread then task.cancel(state.autoWalkRunThread); state.autoWalkRunThread = nil end
    if state.autoWalkStopBtn then state.autoWalkStopBtn:Destroy(); state.autoWalkStopBtn = nil end
    local _, rp, hum = getChar()
    if rp and hum then hum:MoveTo(rp.Position) end
end
local playOnce
do
local function cpPathIndex(frames)
    local out = {}
    for c, cf in pairs(state.cpPositions) do
        local best, bestD = nil, CFG.CP_RADIUS + 2
        for i, f in ipairs(frames) do
            local d = (f.pos - cf.Position).Magnitude
            if d < bestD then best, bestD = i, d end
        end
        out[c] = best
    end
    return out
end
local function tpToCP(c)
    local rp = ownRoot()
    if rp and state.cpPositions[c] then
        moveRoot(rp, state.cpPositions[c] + Vector3.new(0, 3, 0))
        state.visited[c] = true
        task.wait(CFG.TP_COOLDOWN)
    end
end
-- Putar frame dengan interpolasi; false kalau karakter mati/hilang
playOnce = function(frames, isActive, fromStart)
    local i, dist = nearestIndex(frames)
    if fromStart then
        i = 1
        local rp = ownRoot()
        if rp then moveRoot(rp, CFrame.new(frames[1].pos)) end
        task.wait(0.3)
    elseif dist > 35 then
        notify("Walking to the path...")
        if not walkTo(frames[i].pos, isActive) then
            local rp = ownRoot()
            if not rp or not isActive() then return false end
            moveRoot(rp, CFrame.new(frames[i].pos))
        end
    end
    local cpIdx = cpPathIndex(frames)
    for c, idx in pairs(cpIdx) do
        if idx < i then state.visited[c] = true end
    end
    local start, base = os.clock(), frames[i].time
    while isActive() and i < #frames do
        local rp, hum = ownRoot()
        if not rp or not hum or hum.Health <= 0 then return false end
        for c = 1, CFG.MAX_CP do
            if cpIdx[c] and cpIdx[c] < i - 20 and not state.visited[c] then
                notify("CP " .. c .. " missed, going back")
                tpToCP(c)
                i = cpIdx[c]; start, base = os.clock(), frames[i].time
                break
            end
        end
        local now = base + (os.clock() - start)
        while i < #frames and frames[i + 1].time <= now do
            i = i + 1
            if frames[i].jumped then hum.Jump = true end
        end
        local a, b = frames[i], frames[math.min(i + 1, #frames)]
        local span = b.time - a.time
        local alpha = span > 0 and math.clamp((now - a.time) / span, 0, 1) or 0
        local pos = a.pos:Lerp(b.pos, alpha) + Vector3.new((math.random() - 0.5) * CFG.JITTER, 0, (math.random() - 0.5) * CFG.JITTER)
        local look = a.look or (b.pos - a.pos)
        local flat = Vector3.new(look.X, 0, look.Z)
        if flat.Magnitude < 0.01 then flat = Vector3.new(0, 0, -1) end
        moveRoot(rp, CFrame.lookAt(pos, pos + flat.Unit))
        RunService.Heartbeat:Wait()
    end
    if not isActive() then return false end
    -- CP yang tidak ada di jalur didatangi di akhir
    local missed = firstMissed(state.cpPositions, state.visited, CFG.MAX_CP)
    while missed and isActive() and ownRoot() do
        tpToCP(missed)
        missed = firstMissed(state.cpPositions, state.visited, CFG.MAX_CP)
    end
    return isActive()
end
end
local function stopAutoWalkDefault()
    stopRunningSafe()
    notify("AutoWalk OFF")
end
local function hideReplayBtn()
    if state.autoWalkReplayBtn then state.autoWalkReplayBtn:Destroy(); state.autoWalkReplayBtn = nil end
end
local startAutoWalkDefault
local function showReplayBtn(name, frames, times)
    hideReplayBtn()
    local box = make("Frame", { Size = UDim2.new(0, 300, 0, 46), Position = UDim2.new(0.5, -150, 0.4, 0),
        BackgroundTransparency = 1, ZIndex = 86000 }, gui)
    button(box, "REPLAY AGAIN: " .. name, GREEN, function() startAutoWalkDefault(frames, name, times) end,
        { Size = UDim2.new(1, -52, 1, 0), TextWrapped = true })
    button(box, "X", RED, hideReplayBtn, { Size = UDim2.new(0, 44, 1, 0), Position = UDim2.new(1, -44, 0, 0) })
    state.autoWalkReplayBtn = box
end
startAutoWalkDefault = function(frames, name, times)
    stopRunningSafe(); hideReplayBtn()
    if not frames then
        for n, data in pairs(state.saved) do
            if data.type == "autowalk" and #data.frames >= 2 then frames, name = data.frames, n; break end
        end
        if not frames and #state.currentFrames >= 2 then frames, name = state.currentFrames, "current" end
    end
    if not frames or #frames < 2 then notify("No AutoWalk data"); return end
    name = name or "default"
    times = times or 1
    state.autoWalkDefaultActive = true
    local bar, lbl = topBar(name, WHITE, 148, stopAutoWalkDefault)
    state.autoWalkStopBtn = bar
    state.autoWalkRunThread = task.spawn(function()
        local active = function() return state.autoWalkDefaultActive end
        local run, fresh = 1, false
        state.visited = {}
        while active() and (run <= times or state.autoWalkLoop) do
            lbl.Text = name .. "  " .. run .. "/" .. (state.autoWalkLoop and "loop" or times)
            if playOnce(frames, active, fresh) then
                state.stats.totalAutoWalk = state.stats.totalAutoWalk + 1
                run = run + 1; fresh = true; state.visited = {}
                task.wait(1)
            else
                -- mati di tengah jalan: tunggu respawn, putaran ini diulang
                fresh = false
                repeat
                    task.wait(1)
                    local rp, hum = ownRoot()
                until not active() or (rp and hum and hum.Health > 0)
            end
        end
        state.autoWalkRunThread = nil
        local done = active()
        stopRunningSafe()
        if done then showReplayBtn(name, frames, times) end
    end)
end
local function runFrames(frames)
    stopRunningSafe()
    if not frames or #frames < 2 then notify("Nothing to play"); return end
    state.running = true
    state.autoWalkRunThread = task.spawn(function()
        playOnce(frames, function() return state.running end)
        state.running = false; state.autoWalkRunThread = nil
        if recStatus then recStatus.Text = "Status: Idle" end
    end)
end
local recordThread
local function stopRecording()
    if not state.recording then return end
    state.recording = false
    if recordThread then task.cancel(recordThread); recordThread = nil end
    drawTrail(state.currentFrames)
    recStatus.Text = "Status: Stopped (" .. #state.currentFrames .. " frames)"
end
local function startRecording()
    stopRecording(); stopRunningSafe(); clearTrail()
    state.currentFrames = {}; state.recording = true
    local frames = state.currentFrames
    recordThread = task.spawn(capture, ownRoot, frames, function() return state.recording end)
    recStatus.Text = "Status: Recording..."
end
local function saveEntry(name, kind, frames, target)
    state.saved[name] = { type = kind, frames = table.clone(frames), target = target, order = os.time() }
    markDirty()
    state.stats.totalRecorded = state.stats.totalRecorded + 1
    refreshSavedList()
    notify("Saved " .. name .. " (" .. #frames .. " frames)")
end
local function deleteAtCharacter()
    stopRecording()
    if #state.currentFrames < 2 then return end
    local cut = nearestIndex(state.currentFrames)
    local rest = {}
    for i = cut, #state.currentFrames do table.insert(rest, state.currentFrames[i]) end
    state.currentFrames = rest
    drawTrail(rest)
    recStatus.Text = "Status: Trimmed to " .. #rest .. " frames"
end
local function stopTargetRec()
    if not state.autoWalkRec then return end
    state.autoWalkRec = false
    if state.autoWalkRecThread then task.cancel(state.autoWalkRecThread); state.autoWalkRecThread = nil end
    local name = state.autoWalkRecTarget
    if #state.autoWalkRecFrames >= 2 then
        saveEntry("AUTOWALK_" .. name, "autowalk", state.autoWalkRecFrames, name)
    else notify("Recording too short") end
end
local function startTargetRec(text)
    stopTargetRec()
    local target = findPlayer(text)
    if not target then notify("Player not found"); return end
    state.autoWalkRec = true; state.autoWalkRecTarget = target.Name; state.autoWalkRecFrames = {}
    state.autoWalkRecThread = task.spawn(capture, function()
        return playerRoot(target), target.Character and target.Character:FindFirstChildOfClass("Humanoid")
    end, state.autoWalkRecFrames, function() return state.autoWalkRec end)
    notify("Recording " .. target.Name)
end

-- AUTO GENDONG
local function findCarrier()
    local c, rp, hum = getChar()
    if not c or not rp then return nil end
    local parts = rp:GetConnectedParts(true)
    if hum and hum.SeatPart then table.insert(parts, hum.SeatPart) end
    for _, part in ipairs(parts) do
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= player and p.Character and part:IsDescendantOf(p.Character) then return p.Name end
        end
    end
    return nil
end
local function checkCarry()
    local carrier = findCarrier()
    if carrier and not state.carrying then
        state.carrying = true; state.carryTarget = carrier; state.carryFrames = {}
        notify("CARRY DETECTED: " .. carrier .. " - AUTO REC!")
        state.carryThread = task.spawn(capture, ownRoot, state.carryFrames, function() return state.carrying end)
    elseif not carrier and state.carrying then
        state.carrying = false
        if state.carryThread then task.cancel(state.carryThread); state.carryThread = nil end
        if #state.carryFrames >= 2 then
            local key = "CARRIED_" .. state.carryTarget
            saveEntry(key, "autowalk", state.carryFrames, state.carryTarget)
            notify("PUT DOWN! SAVED: " .. key .. " (" .. #state.carryFrames .. " frames)")
        end
    end
end
task.spawn(function() while alive do task.wait(0.3); pcall(checkCarry) end end)

-- AUTO RESPAWN + HITUNG JATUH
local function getRespawnTarget()
    if state.respawnToHighestCP then
        local h = getHighestCP()
        if h > 0 and state.cpSafePos[h] then return state.cpSafePos[h], "CP " .. h end
    end
    if state.cpSafePos[state.currentCP] then return state.cpSafePos[state.currentCP], "CP " .. state.currentCP end
    if state.lastSafeCF then return state.lastSafeCF, "safe spot" end
    return nil
end
local wasBelow = {}
task.spawn(function()
    while alive do
        task.wait(0.15)
        for _, p in ipairs(Players:GetPlayers()) do
            local r = playerRoot(p)
            if r then
                local below = r.Position.Y < CFG.FALL_Y
                if below and not wasBelow[p] then state.playerFalls[p.Name] = (state.playerFalls[p.Name] or 0) + 1 end
                wasBelow[p] = below
            end
        end
        local _, rp, hum = getChar()
        if rp and hum and not state.hidden then
            if rp.Position.Y >= CFG.FALL_Y then
                state.fallRecovering = false
                if hum.FloorMaterial ~= Enum.Material.Air then state.lastSafeCF = rp.CFrame end
            elseif state.autoRespawn and not state.fallRecovering then
                local cf, name = getRespawnTarget()
                if cf then
                    state.fallRecovering = true
                    task.wait(CFG.AUTO_RESPAWN_DELAY)
                    moveRoot(rp, cf + Vector3.new(0, 4, 0))
                    notify("Fell! Respawned to " .. name)
                end
            end
        end
    end
end)

-- FISHING (TP SAJA)
local function setFishing(v)
    state.fishEnabled = v
    if state.fishThread then task.cancel(state.fishThread); state.fishThread = nil end
    if not v then return end
    if not state.fishLocation then notify("Save a location first") end
    state.fishThread = task.spawn(function()
        while state.fishEnabled do
            local _, rp = getChar()
            if rp and state.fishLocation then moveRoot(rp, CFrame.new(state.fishLocation)) end
            task.wait(1)
        end
    end)
end

-- COPY AVATAR (hanya terlihat di layar sendiri)
local copyAvatar, resetAvatar = (function()
    local KELAS = { Shirt = true, Pants = true, ShirtGraphic = true, BodyColors = true }
    local asli -- { char, baju = salinan baju sendiri }

    local function ganti(char, daftar)
        for _, o in ipairs(char:GetChildren()) do if KELAS[o.ClassName] then o:Destroy() end end
        for _, o in ipairs(daftar) do o:Clone().Parent = char end
    end
    local function bajuDari(model)
        local out = {}
        for _, o in ipairs(model:GetChildren()) do
            if KELAS[o.ClassName] then o.Archivable = true; table.insert(out, o) end
        end
        return out
    end
    local function reset()
        if asli and asli.char.Parent then ganti(asli.char, asli.baju) end
        asli = nil
    end
    local function salin(name)
        task.spawn(function()
            local mine = player.Character
            if not mine then notify("Character missing"); return end
            local target = Players:FindFirstChild(name)
            local src, buatan = target and target.Character, false
            if not src then
                local ok, hasil = pcall(function()
                    return Players:GetCharacterAppearanceAsync(Players:GetUserIdFromNameAsync(name))
                end)
                if not ok or not hasil then notify("Gagal ambil baju: " .. name); return end
                src, buatan = hasil, true
            end
            local baju = bajuDari(src)
            if #baju == 0 then notify("Tidak ada baju yang bisa disalin")
            else
                if not asli or asli.char ~= mine then
                    local simpan = {}
                    for _, o in ipairs(bajuDari(mine)) do table.insert(simpan, o:Clone()) end
                    asli = { char = mine, baju = simpan }
                end
                ganti(mine, baju)
                notify("Baju disalin (di layar lu): " .. name)
            end
            if buatan then src:Destroy() end
        end)
    end
    return salin, reset
end)()

-- CPY: persis versi awal, hanya baju (terlihat di layar sendiri)
function copyBajuAwal(name) -- global supaya hemat register
    local t = Players:FindFirstChild(name)
    local mine = player.Character
    if not (t and t.Character and mine) then notify("Character missing"); return end
    local classes = { Shirt = true, Pants = true, ShirtGraphic = true, BodyColors = true }
    for _, o in ipairs(mine:GetChildren()) do if classes[o.ClassName] then o:Destroy() end end
    for _, o in ipairs(t.Character:GetChildren()) do if classes[o.ClassName] then o:Clone().Parent = mine end end
    notify("Copied avatar (local only): " .. name)
end

-- ============================================================
-- ASSET & MUSIC
-- ============================================================
local function toAsset(body, fileName)
    local ok, id = pcall(function() writefile(fileName, body); return customAsset(fileName) end)
    if ok then return id end
    return nil
end
task.spawn(function()
    if not (writefile and customAsset) then
        notify("Background needs writefile + getcustomasset")
        return
    end
    for _, url in ipairs({ CFG.BG_URL, CFG.BG_FALLBACK_URL }) do
        local body = httpGet(url .. "?t=" .. os.time())
        local kind = body and fileKind(body)
        if kind == "jpg" or kind == "png" then
            local id = toAsset(body, "cench_bg." .. kind)
            if id then bgImg.Image = id; bgFallback.Visible = false; return end
        end
    end
    notify("Background download failed")
end)

local musicUI = {}
local playMusic, stopMusic, togglePause, fetchTrack
do
local musicRequest = 0
local queue, queueIndex = {}, 0

-- Dynamic bar di tengah atas
local island = make("TextButton", { Size = UDim2.new(0, 190, 0, 36), Position = UDim2.new(0.5, 0, 0, 6),
    AnchorPoint = Vector2.new(0.5, 0), BackgroundColor3 = Color3.new(0, 0, 0), Text = "", AutoButtonColor = false,
    Visible = false, Active = true, ZIndex = 95000 }, gui)
border(island); round(island, 18)
local disc = make("ImageLabel", { BackgroundColor3 = Color3.new(1, 1, 1), ScaleType = Enum.ScaleType.Crop }, island)
round(disc, 100)
local discGradient = make("UIGradient", { Color = ColorSequence.new(YEL, Color3.fromRGB(20, 20, 28)) }, disc)
local hole = make("Frame", { Size = UDim2.new(0, 6, 0, 6), Position = UDim2.new(0.5, -3, 0.5, -3),
    BackgroundColor3 = Color3.new(0, 0, 0) }, disc)
round(hole, 3)
local islandTitle = label(island, { Text = "", TextSize = 10, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd })
local eq = {}
for i = 1, 4 do
    eq[i] = make("Frame", { AnchorPoint = Vector2.new(0, 0.5), Size = UDim2.new(0, 3, 0, 6),
        BackgroundColor3 = TEXT }, island)
end
local extra = make("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Visible = false }, island)
local islandBar = make("Frame", { Size = UDim2.new(1, -24, 0, 5), Position = UDim2.new(0, 12, 0, 66), BackgroundColor3 = CYAN }, extra)
local islandFill = make("Frame", { Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = TEXT }, islandBar)
local islandTime = label(extra, { Size = UDim2.new(1, -24, 0, 14), Position = UDim2.new(0, 12, 0, 74), Text = "",
    TextSize = 9, TextColor3 = SUB, TextXAlignment = Enum.TextXAlignment.Center })
local expanded = false
local function layoutIsland()
    cenchTween(island, 0.3, { Size = expanded and UDim2.new(0, 290, 0, 128) or UDim2.new(0, 190, 0, 36) })
    round(island, expanded and 24 or 18)
    disc.Size = expanded and UDim2.new(0, 48, 0, 48) or UDim2.new(0, 28, 0, 28)
    disc.Position = expanded and UDim2.new(0, 12, 0, 10) or UDim2.new(0, 4, 0, 4)
    islandTitle.Size = expanded and UDim2.new(1, -116, 0, 48) or UDim2.new(1, -72, 1, 0)
    islandTitle.Position = expanded and UDim2.new(0, 68, 0, 10) or UDim2.new(0, 38, 0, 0)
    islandTitle.TextWrapped = expanded
    for i, b in ipairs(eq) do b.Position = UDim2.new(1, -36 + i * 5, 0, expanded and 34 or 18) end
    extra.Visible = expanded
end
layoutIsland()
island.ClipsDescendants = true
do
    local from, moved = nil, false
    draggable(island, function() from = island.Position; moved = false end, function(d)
        if d.Magnitude > 8 then moved = true end
        if moved then
            island.Position = UDim2.new(from.X.Scale, from.X.Offset + d.X, from.Y.Scale, from.Y.Offset + d.Y)
        end
    end)
    island.MouseButton1Click:Connect(function()
        if moved then moved = false; return end
        expanded = not expanded; layoutIsland()
    end)
end
local barHidden = false
musicUI.setBar = function(show)
    barHidden = not show
    island.Visible = show and state.musicSound ~= nil
end

local function isSaved(track)
    for _, t in ipairs(state.playlist) do
        if t == track or (t.file and t.file == track.file) then return true end
    end
    return false
end
local currentTrack
stopMusic = function()
    musicRequest = musicRequest + 1
    if state.musicSound then state.musicSound:Destroy(); state.musicSound = nil end
    state.musicPlaying = false; state.musicLoading = false
    currentTrack = nil
    island.Visible = false
    musicUI.status("Stopped")
end
togglePause = function()
    local s = state.musicSound
    if s then if s.IsPlaying then s:Pause() else s:Resume() end end
end
local function step(delta)
    if #queue == 0 then return end
    local i = (queueIndex - 1 + delta) % #queue + 1
    playMusic(queue[i], queue, i)
end
local function islandButton(text, x, color, cb)
    return button(extra, text, color, cb, { Size = UDim2.new(0, 60, 0, 28), Position = UDim2.new(0, x, 0, 92), TextSize = 10 })
end
islandButton("PREV", 12, CYAN, function() step(-1) end)
islandButton("PAUSE", 80, CYAN, togglePause)
islandButton("NEXT", 148, CYAN, function() step(1) end)
islandButton("X", 218, RED, function()
    musicUI.setBar(false)
    if musicUI.syncBar then musicUI.syncBar(false) end
    notify("Bar hidden, music keeps playing")
end)

connect(RunService.RenderStepped, function(dt)
    if not island.Visible then return end
    local s = state.musicSound
    local playing = s and s.IsPlaying
    if playing then disc.Rotation = (disc.Rotation + dt * 90) % 360 end
    local t = os.clock()
    for i, b in ipairs(eq) do
        b.Size = UDim2.new(0, 3, 0, playing and 5 + math.abs(math.sin(t * (4 + i) + i)) * 14 or 4)
    end
    if s and s.TimeLength > 0 then
        islandFill.Size = UDim2.new(math.clamp(s.TimePosition / s.TimeLength, 0, 1), 0, 1, 0)
        islandTime.Text = string.format("%d:%02d / %d:%02d", s.TimePosition // 60, s.TimePosition % 60,
            s.TimeLength // 60, s.TimeLength % 60)
    end
end)

local function loadPoster(track, myRequest)
    disc.Image = ""; discGradient.Enabled = true
    if not (track.thumb and writefile and customAsset) then return end
    task.spawn(function()
        local body = httpGet(track.thumb)
        local kind = body and fileKind(body)
        if (kind == "jpg" or kind == "png") and myRequest == musicRequest then
            local id = toAsset(body, "cench_cover_" .. hashName(track.thumb) .. "." .. kind)
            if id then disc.Image = id; discGradient.Enabled = false end
        end
    end)
end
local function startSound(soundId, track, myRequest)
    for _, o in ipairs(SoundService:GetChildren()) do
        if o.Name == "Cench_Music" then o:Destroy() end
    end
    local snd = make("Sound", { Name = "Cench_Music", SoundId = soundId, Volume = state.musicVolume,
        Looped = state.musicLoop }, SoundService)
    local began = os.clock()
    while not snd.IsLoaded and os.clock() - began < 10 and myRequest == musicRequest do task.wait(0.1) end
    if myRequest ~= musicRequest or not snd.IsLoaded then snd:Destroy(); return false end
    state.musicSound = snd; state.musicPlaying = true; currentTrack = track
    snd.Ended:Connect(function()
        if myRequest == musicRequest and not snd.Looped then step(1) end
    end)
    snd:Play()
    state.stats.totalMusicPlayed = state.stats.totalMusicPlayed + 1
    islandTitle.Text = track.title; island.Visible = not barHidden
    loadPoster(track, myRequest)
    musicUI.status("Playing: " .. track.title)
    return true
end
-- Unduh lagu ke file supaya bisa diputar Roblox dan playlist tetap ada walau link mati
fetchTrack = function(track)
    if track.file and isfile and customAsset and isfile(track.file) then
        local ok, id = pcall(customAsset, track.file)
        if ok then return id end
    end
    local reason = "No audio link"
    for _, raw in ipairs(track.urls) do
        if raw:match("^rbxassetid://") then return raw end
        if not (writefile and customAsset) then return nil, "Executor lacks writefile/getcustomasset" end
        local tries = { raw }
        local clean = raw:match("^[^?]+")
        if clean ~= raw then table.insert(tries, clean) end
        for _, url in ipairs(tries) do
            local body, err = httpGet(url)
            local kind = body and fileKind(body)
            if kind == "mp3" or kind == "ogg" or kind == "wav" or kind == "flac" then
                local name = "cench_song_" .. hashName(raw) .. "." .. kind
                local id = toAsset(body, name)
                if id then track.file = name; return id end
                reason = "Cannot save the audio file"
            elseif body then reason = "Link returned " .. (kind or "non-audio data") .. ", needs mp3/ogg"
            else reason = "Download failed: " .. tostring(err):sub(1, 60) end
        end
    end
    return nil, reason
end
playMusic = function(track, list, index)
    local previous = currentTrack
    stopMusic()
    if previous and previous ~= track and previous.file and not isSaved(previous) and delfile then
        pcall(delfile, previous.file)
    end
    queue, queueIndex = list or { track }, index or 1
    local myRequest = musicRequest
    state.musicLoading = true
    musicUI.status("Loading: " .. track.title)
    task.spawn(function()
        local id, reason = fetchTrack(track)
        if myRequest ~= musicRequest then return end
        state.musicLoading = false
        if id and startSound(id, track, myRequest) then
            if isSaved(track) then markDirty() end
        elseif myRequest == musicRequest then
            reason = reason or "Roblox could not load this audio"
            musicUI.status(reason); notify(reason)
        end
    end)
end
end

local function searchMusic(query)
    if query == "" then notify("Type a song title"); return end
    musicUI.status("Searching: " .. query)
    task.spawn(function()
        local dua = state.musicApi == 2
        local url = (dua and CFG.MUSIC_API2_BASE or CFG.MUSIC_API_BASE) .. "?q=" .. HttpService:UrlEncode(query)
            .. "&apikey=" .. HttpService:UrlEncode(dua and CFG.MUSIC_API2_KEY or CFG.MUSIC_API_KEY)
        local body, err = httpGet(url)
        if not body then musicUI.status("Music API failed: " .. tostring(err):sub(1, 80)); return end
        if writefile then pcall(writefile, "CenchMusicDebug.txt", body) end
        local ok, decoded = pcall(function() return HttpService:JSONDecode(body) end)
        if not ok then musicUI.status("API did not return JSON (see CenchMusicDebug.txt)"); return end
        state.musicResults = parseTracks(decoded)
        musicUI.refresh()
        musicUI.status(#state.musicResults > 0 and ("Found " .. #state.musicResults .. " track(s)")
            or "No audio link in response (see CenchMusicDebug.txt)")
    end)
end

-- ============================================================
-- GRAFIS
-- ============================================================
local original = {
    ClockTime = Lighting.ClockTime, Brightness = Lighting.Brightness, GlobalShadows = Lighting.GlobalShadows,
    Ambient = Lighting.Ambient, OutdoorAmbient = Lighting.OutdoorAmbient,
    ExposureCompensation = Lighting.ExposureCompensation,
    EnvironmentDiffuseScale = Lighting.EnvironmentDiffuseScale,
    EnvironmentSpecularScale = Lighting.EnvironmentSpecularScale,
}
local airAsli = workspace.Terrain.WaterReflectance
local themeFx, hiddenFx, disabledFx = {}, {}, {}
local PRESETS = {
    { "Realis", "Afternoon light, shadows and soft bloom. For strong phones.", 15, 2.5, true, { 255, 250, 245 }, 0.15, 0.30, 0.25 },
    { "MC Kentang", "No shadows, no particles. Best for low-end phones.", 12, 1.5, false, { 255, 255, 255 }, -0.2, 0.1, 0 },
    { "Sakura", "Pink mood with glowing bloom. Medium to strong phones.", 14, 2, true, { 255, 190, 210 }, 0.1, 0.3, 0.7 },
    { "Senja", "Golden sunset with sun rays.", 17.6, 2.2, true, { 255, 214, 180 }, 0.18, 0.32, 0.45 },
    { "Malam", "Blue night, still easy to see.", 0, 2, true, { 150, 170, 255 }, 0, 0.25, 0.2 },
    { "Pagi", "Soft morning light.", 7, 2, true, { 255, 240, 220 }, 0.05, 0.25, 0.2 },
    { "Siang", "Bright clear noon, rich color.", 13.2, 2.6, true, { 255, 253, 248 }, 0.16, 0.24, 0.2 },
}
local function resetGraphics()
    if #themeFx == 0 then return end
    for _, fx in ipairs(themeFx) do fx:Destroy() end
    themeFx = {}
    for obj, parent in pairs(hiddenFx) do pcall(function() obj.Parent = parent end) end
    hiddenFx = {}
    for obj in pairs(disabledFx) do pcall(function() obj.Enabled = true end) end
    disabledFx = {}
    for k, v in pairs(original) do Lighting[k] = v end
    workspace.Terrain.WaterReflectance = airAsli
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
        end
        if name ~= "MC Kentang" then
            -- nuansa referensi: glow lembut, kabut tipis, warna hidup, pantulan
            Lighting.EnvironmentDiffuseScale = 1
            Lighting.EnvironmentSpecularScale = 1
            workspace.Terrain.WaterReflectance = 1
            bloom.Intensity = math.max(bloom.Intensity, 0.55); bloom.Size = 30; bloom.Threshold = 1.05
            cc.Saturation = math.max(cc.Saturation, 0.18); cc.Contrast = math.max(cc.Contrast, 0.1)
            atmo.Haze = math.max(atmo.Haze, 1.2)
            if name ~= "Senja" and name ~= "Siang" then
                table.insert(themeFx, make("SunRaysEffect", { Intensity = 0.08, Spread = 0.75 }, Lighting))
            end
        end
        if name == "Realis" then
            Lighting.ClockTime = 15.6; Lighting.Brightness = 2.3; Lighting.ExposureCompensation = 0.1
            Lighting.OutdoorAmbient = Color3.fromRGB(125, 135, 125)
            Lighting.Ambient = Color3.fromRGB(80, 85, 90)
            cc.TintColor = Color3.fromRGB(250, 248, 238); cc.Saturation = 0.2; cc.Contrast = 0.18
            atmo.Density = 0.32; atmo.Haze = 1.6; atmo.Glare = 0.3
            atmo.Color = Color3.fromRGB(190, 208, 200); atmo.Decay = Color3.fromRGB(105, 120, 110)
            bloom.Intensity = 0.75; bloom.Size = 36; bloom.Threshold = 0.98
        elseif name == "Malam" then
            -- tetap malam, tapi karakter dan tanah masih jelas
            Lighting.Brightness = 2.8; Lighting.ExposureCompensation = 0.35
            Lighting.OutdoorAmbient = Color3.fromRGB(120, 135, 180)
            Lighting.Ambient = Color3.fromRGB(85, 95, 135)
            cc.TintColor = Color3.fromRGB(185, 200, 255); cc.Contrast = 0.08; cc.Saturation = 0.15
            atmo.Density = 0.22; atmo.Color = Color3.fromRGB(90, 110, 165); atmo.Decay = Color3.fromRGB(50, 60, 100)
            bloom.Intensity = 0.8; bloom.Threshold = 0.95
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

-- ============================================================
-- BACKUP
-- ============================================================
local function encVec(v) if v then return { x = v.X, y = v.Y, z = v.Z } end return nil end
local function num(n) return type(n) == "number" and n == n and math.abs(n) < 1e7 end
local function decVec(t)
    if type(t) == "table" and num(t.x) and num(t.y) and num(t.z) then return Vector3.new(t.x, t.y, t.z) end
    return nil
end
local function encCFMap(map)
    local out = {}
    for i, cf in pairs(map) do out[tostring(i)] = { pos = encVec(cf.Position), look = encVec(cf.LookVector) } end
    return out
end
local function decCFMap(t)
    local out = {}
    if type(t) ~= "table" then return out end
    for k, v in pairs(t) do
        local i = tonumber(k)
        local pos = type(v) == "table" and decVec(v.pos)
        if i and i >= 1 and i <= CFG.MAX_CP and pos then
            out[i] = CFrame.lookAt(pos, pos + (decVec(v.look) or Vector3.new(0, 0, -1)))
        end
    end
    return out
end
local function serializeData()
    local saved = {}
    for name, data in pairs(state.saved) do
        local frames = {}
        for _, f in ipairs(data.frames) do
            table.insert(frames, { pos = encVec(f.pos), look = encVec(f.look), jumped = f.jumped, time = f.time })
        end
        saved[name] = { type = data.type, target = data.target, order = data.order, frames = frames }
    end
    local jumps = {}
    for i, v in pairs(state.cpRequireJump) do jumps[tostring(i)] = v end
    local stats = table.clone(state.stats); stats.startTime = nil
    return { saved = saved, playlist = state.playlist, cpPositions = encCFMap(state.cpPositions),
        cpSafePos = encCFMap(state.cpSafePos), cpRequireJump = jumps, stats = stats }
end
local function restoreText(raw)
    local ok, data = pcall(function() return HttpService:JSONDecode(raw) end)
    if not ok or type(data) ~= "table" or type(data.saved) ~= "table" then notify("Invalid backup data"); return false end
    local saved = {}
    for name, d in pairs(data.saved) do
        if type(d) == "table" and type(d.frames) == "table" then
            local frames = {}
            for _, f in ipairs(d.frames) do
                local pos = type(f) == "table" and decVec(f.pos)
                if pos and num(f.time) then
                    table.insert(frames, { pos = pos, look = decVec(f.look), jumped = f.jumped == true, time = f.time })
                end
            end
            saved[tostring(name)] = { type = d.type == "normal" and "normal" or "autowalk", target = d.target,
                order = num(d.order) and d.order or 0, frames = frames }
        end
    end
    state.saved = saved
    state.playlist = {}
    for _, item in ipairs(type(data.playlist) == "table" and data.playlist or {}) do
        if type(item) == "table" and type(item.title) == "string" and type(item.urls) == "table" then
            table.insert(state.playlist, item)
        end
    end
    state.cpPositions = decCFMap(data.cpPositions); state.cpSafePos = decCFMap(data.cpSafePos)
    state.cpRequireJump = {}
    for k, v in pairs(type(data.cpRequireJump) == "table" and data.cpRequireJump or {}) do
        if tonumber(k) then state.cpRequireJump[tonumber(k)] = v == true end
    end
    for k, v in pairs(type(data.stats) == "table" and data.stats or {}) do
        if k ~= "startTime" and state.stats[k] ~= nil and num(v) then state.stats[k] = v end
    end
    state.currentCP = getHighestCP(); state.lastCPReached = 0
    refreshCPButtons(); refreshSavedList(); musicUI.refresh()
    markDirty()
    notify("Backup restored")
    return true
end

-- ============================================================
-- PAGES
-- ============================================================
local home = pages.home
local hello = infoCard(home, "", 44, ORANGE)
hello.Text = "HI, " .. player.DisplayName:upper() .. "!\nTap C to open or close. Drag the header to move."
hello.Font = Enum.Font.GothamBlack
section(home, "DASHBOARD", YEL)
local statsText = infoCard(home, "Loading...", 100, WHITE)
local deviceText = infoCard(home, "", 58, CYAN)

section(home, "PICK YOUR GRAPHICS", PINK)
local graphicsInfo = infoCard(home, "Current: Game default. Measuring FPS...", 72, WHITE)
local recommended = "MC Kentang"
for i = 1, #PRESETS, 2 do
    local row = {}
    for j = i, math.min(i + 1, #PRESETS) do
        local name = PRESETS[j][1]
        table.insert(row, { name, j == 2 and GREEN or YEL, function() applyTheme(name) end })
    end
    if i == #PRESETS then table.insert(row, { "Game default", WHITE, function() applyTheme("Game default") end }) end
    buttons(home, row)
end
buttons(home, { { "USE RECOMMENDED", ORANGE, function() applyTheme(recommended) end } })
local currentGraphic, fps = "Game default", 0
table.insert(setThemeStatus, function(name) currentGraphic = name; markDirty() end)

section(home, "MENU BUTTON", PINK)
local setBtnSize = slider(home, "Button size", 36, 100, state.btnSize,
    function(v) state.btnSize = v; applyMenuButton(); markDirty() end)
local setBtnHidden = toggle(home, "Hide Button", "Invisible and locked in place. Tap the spot to open.", false,
    function(v) state.btnHidden = v; applyMenuButton(); markDirty() end)

section(home, "AUTO RESPAWN")
toggle(home, "Auto Respawn", "Teleport back when you fall below Y -50.", true, function(v) state.autoRespawn = v end)
toggle(home, "Respawn to Highest CP", "Uses your highest saved checkpoint.", true, function(v) state.respawnToHighestCP = v end)

section(home, "BACKUP / RESTORE")
buttons(home, {
    { "Copy Backup", CYAN, function()
        local ok, text = pcall(function() return HttpService:JSONEncode(serializeData()) end)
        notify((ok and copyText(text)) and "Backup copied" or "Clipboard not available")
    end },
    { "Restore Backup", GREEN, function()
        local ok, raw = pcall(function() return getclipboard() end)
        if ok and type(raw) == "string" and raw ~= "" then restoreText(raw)
        else notify("Cannot read clipboard, use Load GitHub") end
    end },
    { "Load GitHub", PINK, function()
        task.spawn(function()
            local body = httpGet(CFG.BACKUP_URL .. "?t=" .. os.time())
            if body then restoreText(body) else notify("Download failed") end
        end)
    end },
}, 36)

section(home, "TOP ANTI FALL")
infoCard(home, "Fewest falls first. Tap your name for AutoWalk, tap others to teleport.", 34, WHITE)
local topList = listBox(home, 130)
local function refreshTopAntiJatuh()
    clearList(topList)
    local list = {}
    for _, p in ipairs(Players:GetPlayers()) do
        table.insert(list, { name = p.Name, falls = state.playerFalls[p.Name] or 0 })
    end
    table.sort(list, function(a, b)
        if a.falls == b.falls then return a.name < b.name end
        return a.falls < b.falls
    end)
    for i, item in ipairs(list) do
        button(topList, "#" .. i .. "  " .. item.name .. "  (falls: " .. item.falls .. ")",
            item.name == player.Name and GREEN or WHITE, function()
                if item.name ~= player.Name then teleportToPlayer(item.name)
                elseif state.autoWalkDefaultActive then stopAutoWalkDefault()
                else startAutoWalkDefault() end
            end, { Size = UDim2.new(1, 0, 0, 24), LayoutOrder = i, TextSize = 9 })
    end
end

do -- BANNER: cari PNG di repo (nama berisi "banner" diutamakan)
    task.spawn(function()
        if not (writefile and customAsset) then return end
        local body = httpGet("https://api.github.com/repos/VRSGFXWEB/sc-cench/contents")
        local ok, list = pcall(function() return HttpService:JSONDecode(body) end)
        if not ok or type(list) ~= "table" then notify("Banner: cannot read the GitHub repo"); return end
        local pick
        for _, f in ipairs(list) do
            local n = type(f) == "table" and type(f.name) == "string" and f.name:lower() or ""
            if n:sub(-4) == ".png" and n ~= "sakura.png" and n ~= "bg.png" then
                if n:find("banner") then pick = f; break end
                pick = pick or f
            end
        end
        if not pick then notify("Banner: no PNG found in the repo"); return end
        local data = httpGet(pick.download_url)
        if not data or fileKind(data) ~= "png" then notify("Banner download failed"); return end
        local id = toAsset(data, "cench_banner.png")
        if not id or not alive then return end
        local c = card(pages.home, 140, WHITE)
        c.Parent.LayoutOrder = -1
        local img = make("ImageLabel", { Size = UDim2.new(1, -8, 1, -8), Position = UDim2.new(0, 4, 0, 4),
            BackgroundTransparency = 1, Image = id, ScaleType = Enum.ScaleType.Fit, ImageTransparency = 1 }, c)
        cenchTween(img, 0.6, { ImageTransparency = 0 })
        img.Size = UDim2.new(1, 0, 1, 0); img.Position = UDim2.new()
        img.ScaleType = Enum.ScaleType.Crop; round(img, 18); round(c, 18)
        label(img, { Size = UDim2.new(1, -24, 0, 24), Position = UDim2.new(0, 14, 1, -30), Text = "CENCHHUB",
            Font = Enum.Font.GothamBlack, TextSize = 18, TextStrokeTransparency = 0.3 })
        notify("Banner: " .. pick.name)
    end)
end

do -- HIDE: posisi yang terkirim ke server digeser jauh ke atas, di layar sendiri tetap
    local OFFSET = Vector3.new(0, 5000, 0)
    local realCF, movedRoot = nil, nil
    local function restore()
        if movedRoot and movedRoot.Parent then movedRoot.CFrame = realCF end
        movedRoot = nil
    end
    connect(RunService.Heartbeat, function()
        if not state.hidden then return end
        local _, rp = getChar()
        if rp and not movedRoot then
            realCF, movedRoot = rp.CFrame, rp
            rp.CFrame = realCF + OFFSET
        end
    end)
    RunService:BindToRenderStep("CenchHide", Enum.RenderPriority.First.Value, restore)
    connect(RunService.Stepped, restore)
    table.insert(cleanups, function()
        state.hidden = false
        RunService:UnbindFromRenderStep("CenchHide")
        restore()
    end)
    section(pages.survival, "HIDE CHARACTER", PINK)
    local setHide = toggle(pages.survival, "Hide Me", "Others see you far above. Experimental.", false, function(v)
        state.hidden = v
        if not v then restore() end
        notify(v and "Hide ON" or "Hide OFF")
    end)
    connect(player.CharacterAdded, function() state.hidden = false; movedRoot = nil; setHide(false, true) end)
end

;(function() -- MUTAR TENGKURAP: putaran asli (terlihat pemain lain), tanpa velocity putar jadi tidak melempar
    local SPIN_SPEED = 35 -- radian per detik, bisa diatur slider
    local HEIGHT = 1.5 -- tinggi pusat badan di atas lantai
    local on, angle, ignored = false, 0, {}
    local JARAK_BADAN = 3.6 -- badan rebah menyapu lingkaran, jadi kaki/kepala ikut dihitung
    -- PISAH BEGIN: buang gerak yang mendekati (dx, dz) = arah dari lawan ke kita
    local function pisah(dx, dz, vx, vz, minD)
        local d = math.sqrt(dx * dx + dz * dz)
        if d >= minD then return vx, vz end
        local nx, nz = 1, 0
        if d > 1e-3 then nx, nz = dx / d, dz / d end
        local dekat = vx * nx + vz * nz
        local dorong = (minD - d) * 10 -- hanya badan sendiri yang digeser keluar
        if dekat < dorong then
            vx = vx + (dorong - dekat) * nx
            vz = vz + (dorong - dekat) * nz
        end
        return vx, vz
    end
    -- PISAH END
    local btn = make("TextButton", { Size = UDim2.new(0, 76, 0, 76), Position = UDim2.new(1, -190, 0.5, -20),
        BackgroundColor3 = Color3.fromRGB(10, 10, 12), TextColor3 = TEXT, Text = "MUTAR", TextSize = 12,
        Font = Enum.Font.GothamBlack, AutoButtonColor = false, Visible = false, ZIndex = 20 }, gui)
    make("UICorner", { CornerRadius = UDim.new(1, 0) }, btn)
    make("UIStroke", { Thickness = 3, Color = Color3.fromRGB(255, 60, 160),
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, btn)

    local function stop()
        if not on then return end
        on = false; state.spinning = false
        btn.Text = "MUTAR"
        for part in pairs(ignored) do if part.Parent then part.CanCollide = true end end
        ignored = {}
        local _, rp, hum = getChar()
        if rp and hum then
            local look = workspace.CurrentCamera.CFrame.LookVector
            local flat = Vector3.new(look.X, 0, look.Z)
            if flat.Magnitude < 0.01 then flat = Vector3.new(0, 0, -1) end
            rp.CFrame = CFrame.lookAt(rp.Position + Vector3.new(0, 2, 0), rp.Position + Vector3.new(0, 2, 0) + flat.Unit)
            hum.PlatformStand = false
            hum:ChangeState(Enum.HumanoidStateType.GettingUp)
        end
    end
    local function start()
        local _, rp, hum = getChar()
        if not (rp and hum) or hum.Health <= 0 then return end
        if state.flyEnabled then notify("Matikan Fly dulu"); return end
        on = true; state.spinning = true
        btn.Text = "STOP"
    end

    connect(RunService.Stepped, function(_, dt)
        if not on then return end
        local c, rp, hum = getChar()
        if not (rp and hum) or hum.Health <= 0 or state.flyEnabled then stop(); return end
        hum.PlatformStand = true
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= player and p.Character then
                for _, part in ipairs(p.Character:GetChildren()) do
                    if part:IsA("BasePart") and part.CanCollide then ignored[part] = true; part.CanCollide = false end
                end
            end
        end
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = { c, worldFolder }
        params.RespectCanCollide = true
        local hit = workspace:Raycast(rp.Position, Vector3.new(0, -8, 0), params)
        local vy = rp.AssemblyLinearVelocity.Y
        if hit then vy = math.clamp((hit.Position.Y + HEIGHT - rp.Position.Y) * 12, -30, 30) end
        local move = hum.MoveDirection * hum.WalkSpeed
        angle = (angle + SPIN_SPEED * dt) % (math.pi * 2)
        -- rebahan menghadap bawah, lalu diputar pada sumbu tegak
        rp.CFrame = CFrame.new(rp.Position) * CFrame.Angles(0, angle, 0) * CFrame.Angles(-math.pi / 2, 0, 0)
        rp.AssemblyAngularVelocity = Vector3.zero
        local vx, vz = move.X, move.Z
        for _, p in ipairs(Players:GetPlayers()) do
            local r = p ~= player and playerRoot(p)
            if r and math.abs(r.Position.Y - rp.Position.Y) < 5 then
                local d = rp.Position - r.Position
                vx, vz = pisah(d.X, d.Z, vx, vz, JARAK_BADAN)
            end
        end
        rp.AssemblyLinearVelocity = Vector3.new(vx, vy, vz)
    end)

    local startPos, moved = nil, false
    draggable(btn, function() startPos = btn.Position; moved = false end, function(d)
        if d.Magnitude > 8 then moved = true end
        if moved then
            btn.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end)
    connect(btn.MouseButton1Click, function()
        if moved then moved = false; return end
        if on then stop() else start() end
    end)
    connect(player.CharacterAdded, function() on = false; state.spinning = false; ignored = {}; btn.Text = "MUTAR" end)
    table.insert(cleanups, stop)
    section(pages.survival, "MUTAR TENGKURAP", PINK)
    slider(pages.survival, "Kecepatan mutar", 5, 80, SPIN_SPEED, function(v) SPIN_SPEED = v end)
    infoCard(pages.survival, "Tombol bulat bisa digeser. Diam di tempat, jalan pakai analog. Tidak mementalkan pemain.", 34, WHITE)
    toggle(pages.survival, "Tombol Mutar", "Badan tengkurap sambil berputar.", false,
        function(v) btn.Visible = v; if not v then stop() end end)
end)()

do -- SURVIVAL
    local page = pages.survival
    section(page, "SPEED", YEL)
    local setSlider = slider(page, "Walk speed", CFG.BASE_SPEED, CFG.SAFE_MAX_SPEED, state.speed, setSpeed)
    local function preset(v) return function() setSlider(v); setSpeed(v) end end
    buttons(page, { { "Reset 16", WHITE, preset(16) }, { "30", CYAN, preset(30) }, { "60", CYAN, preset(60) } })
    buttons(page, { { "120", CYAN, preset(120) }, { "200", RED, preset(200) } })
    section(page, "MOVEMENT", CYAN)
    local setFly
    setFly = toggle(page, "Fly", "Follows camera. UP/DOWN buttons appear on screen.", false, function(v)
        if v then if not startFly() then setFly(false, true) end else stopFly() end
    end)
    table.insert(cleanups, function() setFly(false, true) end)
    connect(player.CharacterAdded, function() setFly(false, true) end)
    toggle(page, "Long Jump", "Higher jump using the slider below.", false, function(v)
        state.longjumpEnabled = v
        if not v and not state.spamJump then restoreJump() end
    end)
    slider(page, "Jump power", CFG.LONGJUMP_BASE, CFG.LONGJUMP_MAX, state.longjumpHeight,
        function(v) state.longjumpHeight = v end)
    toggle(page, "Spam Jump", "Each jump adds +15 power, max 350.", false, function(v)
        state.spamJump = v
        state.spamJumpPower = state.longjumpHeight
        if not v and not state.longjumpEnabled then restoreJump() end
    end)
    toggle(page, "Kick Immunity", "Removes push forces and stops wild spinning.", false,
        function(v) state.kickImmuneEnabled = v end)

    section(page, "CHECKPOINT", PINK)
    infoCard(page, "Tap an empty CP to save it, tap a saved CP to teleport. Green = saved, purple = jump.", 34, WHITE)
    local c = card(page, 52, WHITE)
    local scroll = make("ScrollingFrame", { Size = UDim2.new(1, -8, 1, -4), Position = UDim2.new(0, 4, 0, 2),
        BackgroundTransparency = 1, ScrollBarThickness = 5, ScrollBarImageColor3 = BLACK,
        CanvasSize = UDim2.new(0, CFG.MAX_CP * 46, 0, 0), ScrollingDirection = Enum.ScrollingDirection.X,
        Active = true }, c)
    for i = 1, CFG.MAX_CP do
        cpButtons[i] = button(scroll, "CP" .. i, CYAN, function()
            if state.cpPositions[i] then teleportCP(i) else setCP(i, false) end
        end, { Size = UDim2.new(0, 40, 0, 34), Position = UDim2.new(0, (i - 1) * 46 + 2, 0, 4), TextSize = 9 })
    end
    buttons(page, { { "Set Next CP", GREEN, function() setNextCP(false) end },
        { "Set Jump CP", YEL, function() setNextCP(true) end },
        { "Clear CP", RED, function()
            stopAutoCP()
            state.cpPositions = {}; state.cpRequireJump = {}; state.cpSafePos = {}
            state.currentCP = 0; state.lastCPReached = 0; state.visited = {}
            refreshCPButtons(); markDirty(); notify("All CP cleared")
        end } })
    setAutoCPToggle = toggle(page, "Auto CP", "Goes through CPs from the last one reached.", false,
        function(v) if v then startAutoCP() else stopAutoCP() end end)
    toggle(page, "Auto CP Instant", "ON = teleport, OFF = walk.", false,
        function(v) state.autoCPMode = v and "Instant" or "Normal" end)
end

do -- RECORD
    local page = pages.record
    section(page, "RECORD & REPLAY", YEL)
    recStatus = infoCard(page, "Status: Idle", 26, WHITE)
    buttons(page, { { "Start Rec", GREEN, startRecording }, { "Stop Rec", RED, stopRecording } })
    buttons(page, { { "Play", CYAN, function() stopRecording(); runFrames(state.currentFrames) end },
        { "Delete Char", YEL, deleteAtCharacter } })
    buttons(page, { { "Stop Run", RED, stopRunningSafe }, { "Save Rec", CYAN, function()
        stopRecording()
        if #state.currentFrames >= 2 then saveEntry("default", "normal", state.currentFrames)
        else notify("Record something first") end
    end } })
    section(page, "AUTOWALK", PINK)
    local c0 = infoCard(page, "Walks your saved path from the nearest point.", 26, WHITE)
    c0.TextSize = 9
    buttons(page, { { "Start AutoWalk", GREEN, function() startAutoWalkDefault() end },
        { "Stop AutoWalk", RED, stopAutoWalkDefault } })
    toggle(page, "AutoWalk Loop", "Replay again when the path ends.", false, function(v) state.autoWalkLoop = v end)
    local c = card(page, 72, WHITE)
    local input = textBox(c, "Target player name...", { Size = UDim2.new(1, -16, 0, 26), Position = UDim2.new(0, 8, 0, 6) })
    button(c, "REC TARGET", GREEN, function() startTargetRec(input.Text) end,
        { Size = UDim2.new(0.5, -12, 0, 26), Position = UDim2.new(0, 8, 0, 39) })
    button(c, "STOP & SAVE", RED, stopTargetRec,
        { Size = UDim2.new(0.5, -12, 0, 26), Position = UDim2.new(0.5, 4, 0, 39) })
    section(page, "SAVED TRAILS", CYAN)
    infoCard(page, "Tap = play once. Hold = choose how many times to push.", 26, WHITE)
    local list = listBox(page, 150)
    local pathMenu
    local function closeMenu() if pathMenu then pathMenu:Destroy(); pathMenu = nil end end
    table.insert(cleanups, closeMenu)
    local function openMenu(name)
        closeMenu()
        local data = state.saved[name]
        if not data then return end
        pathMenu = make("Frame", { Size = UDim2.new(0, 260, 0, 160), Position = UDim2.new(0.5, -130, 0.5, -80),
            BackgroundColor3 = WHITE, Active = true, ZIndex = 96000 }, gui)
        border(pathMenu)
        label(pathMenu, { Size = UDim2.new(1, -52, 0, 30), Position = UDim2.new(0, 10, 0, 6), Text = name,
            Font = Enum.Font.GothamBlack, TextTruncate = Enum.TextTruncate.AtEnd })
        button(pathMenu, "X", RED, closeMenu, { Size = UDim2.new(0, 28, 0, 28), Position = UDim2.new(1, -36, 0, 6) })
        button(pathMenu, "PLAY 1x", GREEN, function() closeMenu(); startAutoWalkDefault(data.frames, name, 1) end,
            { Size = UDim2.new(1, -20, 0, 32), Position = UDim2.new(0, 10, 0, 42) })
        local count = textBox(pathMenu, "How many times?", { Size = UDim2.new(1, -110, 0, 32), Position = UDim2.new(0, 10, 0, 82) })
        button(pathMenu, "PUSH", YEL, function()
            local n = tonumber(count.Text)
            if not n or n < 1 or n > 999 then notify("Enter 1 to 999"); return end
            closeMenu(); startAutoWalkDefault(data.frames, name, math.floor(n))
        end, { Size = UDim2.new(0, 86, 0, 32), Position = UDim2.new(1, -96, 0, 82) })
        button(pathMenu, "DELETE PATH", RED, function()
            closeMenu(); state.saved[name] = nil; clearTrail(); refreshSavedList(); markDirty()
        end, { Size = UDim2.new(1, -20, 0, 28), Position = UDim2.new(0, 10, 0, 122) })
    end
    refreshSavedList = function()
        clearList(list)
        local names = {}
        for name in pairs(state.saved) do table.insert(names, name) end
        -- hasil gendong di paling atas, lalu yang terbaru
        table.sort(names, function(a, b)
            local ca, cb = a:sub(1, 8) == "CARRIED_", b:sub(1, 8) == "CARRIED_"
            if ca ~= cb then return ca end
            local oa, ob = state.saved[a].order or 0, state.saved[b].order or 0
            if oa ~= ob then return oa > ob end
            return a < b
        end)
        for i, name in ipairs(names) do
            local data = state.saved[name]
            local held, long = false, false
            local b
            b = button(list, (name:sub(1, 8) == "CARRIED_" and "TOP  " or "") .. name .. " (" .. #data.frames .. ")",
                data.type == "autowalk" and CYAN or ORANGE, function()
                    if long then long = false; return end
                    drawTrail(data.frames); startAutoWalkDefault(data.frames, name, 1)
                end, { Size = UDim2.new(1, 0, 0, 30), LayoutOrder = i, TextSize = 9, TextTruncate = Enum.TextTruncate.AtEnd })
            b.InputBegan:Connect(function(input)
                local t = input.UserInputType
                if t ~= Enum.UserInputType.MouseButton1 and t ~= Enum.UserInputType.Touch then return end
                local from = input.Position
                held, long = true, false
                local conn
                conn = input.Changed:Connect(function()
                    if input.UserInputState == Enum.UserInputState.End then held = false; conn:Disconnect() end
                end)
                task.delay(0.55, function()
                    if held and b.Parent and (input.Position - from).Magnitude < 10 then
                        held = false; long = true; openMenu(name)
                    end
                end)
            end)
        end
    end
end

do -- FISHING
    local page = pages.fishing
    section(page, "FISHING SPOT", CYAN)
    local status = infoCard(page, "Saved spot: none", 26, WHITE)
    buttons(page, { { "Save Current Location", GREEN, function()
        local _, rp = getChar()
        if rp then
            state.fishLocation = rp.Position
            status.Text = string.format("Saved spot: %.0f, %.0f, %.0f", rp.Position.X, rp.Position.Y, rp.Position.Z)
            notify("Fishing location saved")
        end
    end }, { "Clear Location", RED, function()
        state.fishLocation = nil; status.Text = "Saved spot: none"; notify("Location cleared")
    end } }, 36)
    toggle(page, "Auto Fishing (TP Only)", "Teleports to the spot every second.", false, setFishing)
    infoCard(page, "Auto Fishing: TP to saved location only. No auto menu / no auto cast", 40, YEL)
end

do -- VISUAL
    local page = pages.visual
    section(page, "ESP", PINK)
    toggle(page, "ESP", "Garis tepi badan pemain.", false, function(v)
        state.espOn = v
        if not (v or state.espLine) then clearESP() end
    end)
    toggle(page, "ESP Garis", "Garis dari lu ke pemain.", false, function(v)
        state.espLine = v
        if not (v or state.espOn) then clearESP() end
    end)
    section(page, "AIMLOCK", PINK)
    local aim = { on = false, fov = 150, speed = 12, teamCheck = true, wallCheck = true }
    local aimGui = screenGui("CenchAim", 2147483000)
    aimGui.IgnoreGuiInset = true
    local ring = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 0),
        BackgroundTransparency = 1, Active = false, Visible = false }, aimGui)
    round(ring, 1000)
    make("UIStroke", { Color = YEL, Thickness = 1.5 }, ring)
    local function visible(cam, char, head)
        if not aim.wallCheck then return true end
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = { player.Character, worldFolder }
        local hit = workspace:Raycast(cam.CFrame.Position, head.Position - cam.CFrame.Position, params)
        return not hit or hit.Instance:IsDescendantOf(char)
    end
    local function findHead(cam)
        local center = cam.ViewportSize / 2
        local best, bestDist = nil, aim.fov
        for _, p in ipairs(Players:GetPlayers()) do
            local char = p ~= player and p.Character
            local head = char and char:FindFirstChild("Head")
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            local sameTeam = aim.teamCheck and p.Team ~= nil and p.Team == player.Team
            if head and hum and hum.Health > 0 and not sameTeam then
                local point, onScreen = cam:WorldToViewportPoint(head.Position)
                local dist = (Vector2.new(point.X, point.Y) - center).Magnitude
                if onScreen and dist < bestDist and visible(cam, char, head) then best, bestDist = head, dist end
            end
        end
        return best
    end
    RunService:BindToRenderStep("CenchAim", Enum.RenderPriority.Camera.Value + 1, function(dt)
        ring.Visible = aim.on
        if not aim.on then return end
        ring.Size = UDim2.new(0, aim.fov * 2, 0, aim.fov * 2)
        local cam = workspace.CurrentCamera
        local head = findHead(cam)
        if head then
            local goal = CFrame.lookAt(cam.CFrame.Position, head.Position)
            cam.CFrame = cam.CFrame:Lerp(goal, 1 - math.exp(-aim.speed * dt))
        end
    end)
    table.insert(cleanups, function()
        RunService:UnbindFromRenderStep("CenchAim")
        aimGui:Destroy()
    end)
    toggle(page, "Aimlock Head", "Locks the camera on the nearest head inside the circle.", false,
        function(v) aim.on = v end)
    toggle(page, "Team Check", "Skips players on your team.", true, function(v) aim.teamCheck = v end)
    toggle(page, "Wall Check", "Skips heads behind walls.", true, function(v) aim.wallCheck = v end)
    slider(page, "Aim FOV (px)", 40, 500, aim.fov, function(v) aim.fov = v end)
    slider(page, "Aim speed", 2, 40, aim.speed, function(v) aim.speed = v end)

    section(page, "THEMES", YEL)
    for i, p in ipairs(PRESETS) do
        local c = card(page, 46, WHITE)
        label(c, { Size = UDim2.new(1, -106, 1, -6), Position = UDim2.new(0, 8, 0, 3), Text = p[2], TextSize = 9 })
        button(c, p[1], i == 2 and GREEN or PINK, function() applyTheme(p[1]) end,
            { Size = UDim2.new(0, 90, 0, 32), Position = UDim2.new(1, -96, 0.5, -16), TextSize = 10 })
    end
    buttons(page, { { "Reset to game default", WHITE, function() applyTheme("Game default") end } })
end

do -- UTILITY
    local page = pages.utility
    section(page, "SERVER", CYAN)
    buttons(page, { { "Rejoin Server", GREEN, function()
        local ok = pcall(function() TeleportService:Teleport(game.PlaceId, player) end)
        if not ok then notify("Rejoin failed") end
    end } })
    buttons(page, {
        { "Copy Job ID", YEL, function() notify(copyText(game.JobId) and "Job ID copied" or "Clipboard not available") end },
        { "Copy Game ID", YEL, function() notify(copyText(tostring(game.PlaceId)) and "Clipboard not available") end },
    })
    section(page, "PLAYER LIST", PINK)
    local list = listBox(page, 200)
    local function refresh()
        clearList(list)
        for i, p in ipairs(Players:GetPlayers()) do
            if p ~= player then
                local name = p.Name
                local row = make("Frame", { Size = UDim2.new(1, 0, 0, 28), BackgroundColor3 = CREAM, LayoutOrder = i }, list)
                border(row, 1)
                label(row, { Size = UDim2.new(1, -134, 1, 0), Position = UDim2.new(0, 6, 0, 0), Text = name, TextSize = 9 })
                button(row, "CPY", CYAN, function() copyBajuAwal(name) end,
                    { Size = UDim2.new(0, 44, 0, 22), Position = UDim2.new(1, -124, 0.5, -11), TextSize = 9 })
                local siap, tp = 0, nil
                tp = button(row, "TP", RED, function()
                    if os.clock() - siap > 2 then
                        siap = os.clock(); tp.Text = "YAKIN?"
                        task.delay(2, function() if tp.Parent then tp.Text = "TP" end end)
                    else siap = 0; tp.Text = "TP"; teleportToPlayer(name) end
                end,
                    { Size = UDim2.new(0, 46, 0, 22), Position = UDim2.new(1, -49, 0.5, -11), TextSize = 9 })
            end
        end
    end
    connect(Players.PlayerAdded, function() task.wait(0.5); refresh() end)
    connect(Players.PlayerRemoving, function() task.wait(0.2); refresh() end)
    refresh()
end

do -- EXTRA
    local page = pages.extra
    section(page, "MUSIC PLAYER", ORANGE)
    local now = card(page, 112, YEL)
    local status = label(now, { Size = UDim2.new(1, -16, 0, 30), Position = UDim2.new(0, 8, 0, 4),
        Text = "Stopped", Font = Enum.Font.GothamBlack, TextSize = 10, TextTruncate = Enum.TextTruncate.AtEnd })
    local bar = make("Frame", { Size = UDim2.new(1, -16, 0, 10), Position = UDim2.new(0, 8, 0, 37), BackgroundColor3 = WHITE }, now)
    border(bar, 2)
    local fill = make("Frame", { Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = RED }, bar)
    local timeLbl = label(now, { Size = UDim2.new(1, -16, 0, 14), Position = UDim2.new(0, 8, 0, 51),
        Text = "0:00 / 0:00   Volume 4", TextSize = 9 })
    local function ctl(text, color, x, cb)
        return button(now, text, color, cb, { Size = UDim2.new(0.2, -7, 0, 32), Position = UDim2.new(x, 6, 0, 72), TextSize = 9 })
    end
    local function volume(step)
        state.musicVolume = math.clamp(state.musicVolume + step, 0, 10)
        if state.musicSound then state.musicSound.Volume = state.musicVolume end
        markDirty()
    end
    ctl("PAUSE", CYAN, 0, togglePause)
    ctl("STOP", RED, 0.2, stopMusic)
    ctl("VOL -", WHITE, 0.4, function() volume(-1) end)
    ctl("VOL +", WHITE, 0.6, function() volume(1) end)
    local loopBtn
    loopBtn = ctl("LOOP", WHITE, 0.8, function()
        state.musicLoop = not state.musicLoop
        loopBtn.BackgroundColor3 = state.musicLoop and GREEN or WHITE; markDirty()
        if state.musicSound then state.musicSound.Looped = state.musicLoop end
    end)
    task.spawn(function()
        local function mmss(t) return string.format("%d:%02d", math.floor(t / 60), math.floor(t % 60)) end
        while alive do
            task.wait(0.25)
            local s = state.musicSound
            local pos, len = s and s.TimePosition or 0, s and s.TimeLength or 0
            fill.Size = UDim2.new(len > 0 and math.clamp(pos / len, 0, 1) or 0, 0, 1, 0)
            timeLbl.Text = mmss(pos) .. " / " .. mmss(len) .. "   Volume " .. state.musicVolume
        end
    end)

    local c = card(page, 72, WHITE)
    local search = textBox(c, "Search song...", { Size = UDim2.new(1, -90, 0, 26), Position = UDim2.new(0, 8, 0, 6) })
    button(c, "Search", PINK, function() searchMusic(search.Text) end,
        { Size = UDim2.new(0, 68, 0, 26), Position = UDim2.new(1, -76, 0, 6) })
    local direct = textBox(c, "Or paste audio ID / mp3 link", { Size = UDim2.new(1, -90, 0, 26), Position = UDim2.new(0, 8, 0, 39) })
    button(c, "Play", GREEN, function()
        local t = direct.Text:gsub("%s+", "")
        if t:match("^%d+$") then playMusic({ title = "Audio " .. t, urls = { "rbxassetid://" .. t } })
        elseif t:match("^https?://") or t:match("^rbxassetid://") then playMusic({ title = "Direct link", urls = { t } })
        else notify("Paste an audio ID or link") end
    end, { Size = UDim2.new(0, 68, 0, 26), Position = UDim2.new(1, -76, 0, 39) })

    local apiButtons
    local function paintApi()
        for i, b in ipairs(apiButtons) do b.BackgroundColor3 = (state.musicApi or 1) == i and GREEN or WHITE end
    end
    apiButtons = buttons(page, {
        { "API 1 (Nexa)", WHITE, function() state.musicApi = 1; paintApi() end },
        { "API 2 (Neoxr)", WHITE, function() state.musicApi = 2; paintApi() end },
    })
    paintApi()

    section(page, "RESULTS", CYAN)
    local results = listBox(page, 130)
    section(page, "MY PLAYLIST", PINK)
    local playlist = listBox(page, 110)
    local function fillList(list, tracks, actionText, action)
        clearList(list)
        for i, track in ipairs(tracks) do
            local row = make("Frame", { Size = UDim2.new(1, 0, 0, 28), BackgroundColor3 = CREAM, LayoutOrder = i }, list)
            border(row, 1)
            label(row, { Size = UDim2.new(1, -96, 1, 0), Position = UDim2.new(0, 6, 0, 0), Text = track.title,
                TextSize = 9, TextTruncate = Enum.TextTruncate.AtEnd })
            button(row, "PLAY", GREEN, function() playMusic(track, tracks, i) end,
                { Size = UDim2.new(0, 46, 0, 22), Position = UDim2.new(1, -90, 0.5, -11), TextSize = 9 })
            button(row, actionText, YEL, function() action(i, track) end,
                { Size = UDim2.new(0, 38, 0, 22), Position = UDim2.new(1, -40, 0.5, -11), TextSize = 9 })
        end
    end
    musicUI.status = function(text) status.Text = text end
    local function kunciLagu(t)
        local judul = string.lower((t.title:gsub("%s+", " ")))
        if judul == "unknown" or judul == "direct link" then return tostring(t.urls[1]) end
        return judul
    end
    local function rapikanPlaylist()
        local ada, bersih = {}, {}
        for _, t in ipairs(state.playlist) do
            local k = kunciLagu(t)
            if not ada[k] then ada[k] = true; table.insert(bersih, t) end
        end
        if #bersih ~= #state.playlist then state.playlist = bersih; markDirty() end
        return ada
    end
    musicUI.refresh = function()
        rapikanPlaylist()
        fillList(results, state.musicResults, "SAVE", function(_, track)
            if rapikanPlaylist()[kunciLagu(track)] then notify("Already saved"); return end
            table.insert(state.playlist, track); musicUI.refresh(); markDirty(); notify("Added to playlist")
            if cenchPersist then cenchPersist() end
            task.spawn(function() if fetchTrack(track) then markDirty() end end)
        end)
        fillList(playlist, state.playlist, "DEL", function(i)
            table.remove(state.playlist, i); musicUI.refresh(); markDirty()
            if cenchPersist then cenchPersist() end
        end)
    end

    section(page, "MISC", YEL)
    musicUI.syncBar = toggle(page, "Dynamic Bar", "Show the music bar on screen.", true,
        function(v) musicUI.setBar(v) end)
    toggle(page, "Anti-AFK", "Prevents the idle kick.", true, function(v) state.antiAfk = v end)
    toggle(page, "Anti-Ragdoll", "Gets you up when ragdolled.", false, function(v) state.antiRagdoll = v end)
end

do -- TOMBOL PINTAS
    local row = make("Frame", { Size = UDim2.new(0, 258, 0, 36), Position = UDim2.new(0.5, -129, 1, -60),
        BackgroundTransparency = 1, Visible = false }, gui)
    local items = {}
    for i, d in ipairs({ { "FLY", "Fly" }, { "ESP", "ESP" }, { "AIM", "Aimlock Head" } }) do
        local title = d[2]
        items[title] = button(row, d[1], CYAN, function()
            local t = cenchToggles[title]
            t.set(not t.get()); markDirty()
        end, { Size = UDim2.new(0, 80, 0, 36), Position = UDim2.new(0, (i - 1) * 89, 0, 0) })
    end
    task.spawn(function()
        while alive do
            task.wait(0.2)
            for title, b in pairs(items) do b.BackgroundColor3 = cenchToggles[title].get() and YEL or CYAN end
        end
    end)
    toggle(pages.home, "Shortcut Buttons", "FLY, ESP and AIM buttons on screen.", false,
        function(v) row.Visible = v end)
end
;(function() -- HOROR: ESP killer ungu + grafik ultra
    local page = pages.horror
    local UNGU = Color3.fromRGB(175, 0, 255)
    local KATA_TIM = { "killer", "murder", "beast", "monster", "hunter", "slasher" }
    local KATA_SENJATA = { "knife", "pisau", "axe", "kapak", "machete", "blade", "chainsaw" }
    local espKiller, manual, marks = false, {}, {}
    local folder = make("Folder", {}, worldFolder)

    local function cocok(text, list)
        text = string.lower(text)
        for _, k in ipairs(list) do
            if string.find(text, k, 1, true) then return true end
        end
        return false
    end
    local function punyaSenjata(box)
        if not box then return false end
        for _, t in ipairs(box:GetChildren()) do
            if t:IsA("Tool") and cocok(t.Name, KATA_SENJATA) then return true end
        end
        return false
    end
    local function isKiller(p)
        if manual[p.Name] then return true end
        if p.Team and cocok(p.Team.Name, KATA_TIM) then return true end
        local role = p:GetAttribute("Role")
        if role and cocok(tostring(role), KATA_TIM) then return true end
        return punyaSenjata(p.Character) or punyaSenjata(p:FindFirstChildOfClass("Backpack"))
    end

    local function hapus(model)
        local m = marks[model]
        if not m then return end
        m.hl:Destroy(); m.tag:Destroy()
        marks[model] = nil
    end
    local function hapusSemua()
        for model in pairs(marks) do hapus(model) end
        for _, e in pairs(esp) do e.hl.FillColor = RED; e.hl.OutlineColor = RED; e.line.Color = RED end
    end
    local function tandai(model, nama)
        local root = model:FindFirstChild("HumanoidRootPart")
        if not root then return end
        if not marks[model] then
            local hl = make("Highlight", { Adornee = model, FillColor = UNGU, OutlineColor = UNGU,
                FillTransparency = 0.45, DepthMode = Enum.HighlightDepthMode.AlwaysOnTop }, folder)
            local tag = make("BillboardGui", { Adornee = root, AlwaysOnTop = true,
                Size = UDim2.new(0, 180, 0, 22), StudsOffset = Vector3.new(0, 4.5, 0) }, folder)
            local txt = label(tag, { Size = UDim2.new(1, 0, 1, 0), TextColor3 = UNGU, TextSize = 13,
                TextStrokeTransparency = 0, TextXAlignment = Enum.TextXAlignment.Center })
            marks[model] = { hl = hl, tag = tag, txt = txt }
        end
        local _, rp = getChar()
        local jarak = rp and math.floor((root.Position - rp.Position).Magnitude) or 0
        marks[model].txt.Text = "KILLER " .. nama .. " [" .. jarak .. "]"
    end

    local npc, lastScan = {}, 0
    local function scanNpc()
        npc = {}
        for _, o in ipairs(workspace:GetDescendants()) do
            if o:IsA("Humanoid") and o.Parent and not Players:GetPlayerFromCharacter(o.Parent)
                and (cocok(o.Parent.Name, KATA_TIM) or manual[o.Parent.Name]) then
                table.insert(npc, o.Parent)
            end
        end
    end

    local function update()
        if not espKiller then return end
        if os.clock() - lastScan > 3 then lastScan = os.clock(); scanNpc() end
        local hidup = {}
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= player and p.Character then
                local killer = isKiller(p)
                if esp[p] then
                    esp[p].hl.FillColor = killer and UNGU or RED
                    esp[p].hl.OutlineColor = killer and UNGU or RED
                    esp[p].line.Color = killer and UNGU or RED
                end
                if killer and not esp[p] then
                    hidup[p.Character] = true
                    tandai(p.Character, p.Name)
                end
            end
        end
        for _, m in ipairs(npc) do
            if m.Parent then hidup[m] = true; tandai(m, m.Name) end
        end
        for model in pairs(marks) do
            if not hidup[model] then hapus(model) end
        end
    end
    task.spawn(function()
        while alive do task.wait(0.2); pcall(update) end
    end)

    section(page, "ESP KILLER", PINK)
    toggle(page, "ESP Killer Ungu", "Killer ditandai ungu + jarak.", false, function(v)
        espKiller = v; lastScan = 0
        if not v then hapusSemua() end
    end)
    buttons(page, { { "Tandai Yang Terdekat = Killer", ORANGE, function()
        local _, rp = getChar()
        if not rp then return end
        local nama, jarak = nil, math.huge
        for _, o in ipairs(workspace:GetDescendants()) do
            if o:IsA("Humanoid") and o.Parent and o.Parent ~= player.Character then
                local r = o.Parent:FindFirstChild("HumanoidRootPart")
                if r and (r.Position - rp.Position).Magnitude < jarak then
                    nama, jarak = o.Parent.Name, (r.Position - rp.Position).Magnitude
                end
            end
        end
        if nama then manual[nama] = true; lastScan = 0; notify("Killer: " .. nama) end
    end }, { "Reset Tanda", WHITE, function() manual = {}; lastScan = 0; hapusSemua() end } })

    -- GRAFIK ULTRA + REFLEKSI
    local lama, lamaPart, efek, lamaTech, lamaAir = {}, {}, {}, nil, nil
    local pantau = {}
    local KILAU = { [Enum.Material.Glass] = 0.3, [Enum.Material.Metal] = 0.22,
        [Enum.Material.DiamondPlate] = 0.2, [Enum.Material.Ice] = 0.2, [Enum.Material.Marble] = 0.18 }
    local KILAU_LAIN = 0.08
    local function karakter(o)
        local m = o:FindFirstAncestorOfClass("Model")
        while m do
            if m:FindFirstChildOfClass("Humanoid") then return true end
            m = m:FindFirstAncestorOfClass("Model")
        end
        return false
    end
    local function kilapkan(o)
        if lamaPart[o] or not o:IsA("BasePart") or o:IsA("Terrain") or o.Transparency >= 0.9
            or o.Material == Enum.Material.Neon or o.Material == Enum.Material.ForceField
            or o:IsDescendantOf(worldFolder) or karakter(o) then return end
        lamaPart[o] = o.Reflectance
        o.Reflectance = math.max(o.Reflectance, KILAU[o.Material] or KILAU_LAIN)
    end
    local function ultra(v)
        if not v then
            for _, c in ipairs(pantau) do c:Disconnect() end
            pantau = {}
            for _, e in ipairs(efek) do e:Destroy() end
            efek = {}
            for k, val in pairs(lama) do Lighting[k] = val end
            lama = {}
            for part, r in pairs(lamaPart) do part.Reflectance = r end
            lamaPart = {}
            if lamaAir then workspace.Terrain.WaterReflectance = lamaAir; lamaAir = nil end
            if lamaTech then pcall(sethiddenproperty, Lighting, "Technology", lamaTech); lamaTech = nil end
            return
        end
        if #efek > 0 then return end
        local set = { GlobalShadows = true, ShadowSoftness = 0.15, EnvironmentDiffuseScale = 1,
            EnvironmentSpecularScale = 1, Brightness = 2.6, ExposureCompensation = 0.1 }
        for k, val in pairs(set) do lama[k] = Lighting[k]; Lighting[k] = val end
        if gethiddenproperty and sethiddenproperty then
            pcall(function()
                lamaTech = gethiddenproperty(Lighting, "Technology")
                sethiddenproperty(Lighting, "Technology", Enum.Technology.Future)
            end)
        end
        efek = {
            make("ColorCorrectionEffect", { Contrast = 0.16, Saturation = 0.18 }, Lighting),
            make("BloomEffect", { Intensity = 0.4, Size = 24, Threshold = 1.1 }, Lighting),
            make("SunRaysEffect", { Intensity = 0.08, Spread = 0.7 }, Lighting),
        }
        lamaAir = workspace.Terrain.WaterReflectance
        workspace.Terrain.WaterReflectance = 1
        for _, o in ipairs(workspace:GetDescendants()) do kilapkan(o) end
        -- map NDS ganti tiap ronde, jadi part baru ikut dikilapkan
        pantau = {
            connect(workspace.DescendantAdded, kilapkan),
            connect(workspace.DescendantRemoving, function(o)
                local r = lamaPart[o]
                if r then o.Reflectance = r; lamaPart[o] = nil end
            end),
        }
    end
    section(pages.home, "GRAFIK ULTRA", CYAN)
    toggle(pages.home, "Grafik Ultra", "Shadow halus, bloom, sinar, refleksi.", false, ultra)

    -- AUTO KILLER + ALARM KILLER
    local autoKill, alarm, setAutoKill = false, false, nil
    local RANGE = 6

    local function incaran(lewati)
        local _, rp = getChar()
        local best, jarak = nil, math.huge
        for _, p in ipairs(Players:GetPlayers()) do
            local r = p ~= player and playerRoot(p)
            local h = r and p.Character:FindFirstChildOfClass("Humanoid")
            local seTim = p.Team ~= nil and p.Team == player.Team
            if rp and h and h.Health > 0 and not seTim and (lewati[p] or 0) < os.clock() then
                local d = (r.Position - rp.Position).Magnitude
                if d < jarak then best, jarak = p, d end
            end
        end
        return best, jarak
    end
    local PathfindingService = game:GetService("PathfindingService")
    local function datar(a, b) return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude end
    local function terlihat(dari, p, pos)
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = { player.Character, worldFolder }
        params.RespectCanCollide = true
        local hit = workspace:Raycast(dari, pos - dari, params)
        return not hit or hit.Instance:IsDescendantOf(p.Character)
    end
    -- daftar titik jalan memutari halangan; nil kalau tidak ada rute
    local function cariJalur(dari, ke)
        local path = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = true })
        local ok = pcall(function() path:ComputeAsync(dari, ke) end)
        if not ok or path.Status ~= Enum.PathStatus.Success then return nil end
        return path:GetWaypoints()
    end

    local sesi, modeTp = 0, false
    local function mulaiAutoKill()
        sesi = sesi + 1
        local punyaku = sesi
        autoKill = true
        stopAutoCP(); stopRunningSafe()
        task.spawn(function()
            local lewati, target, sudahTp = {}, nil, nil
            local titik, nomor, tujuan, dibuat = nil, 2, nil, 0
            local cekPos, cekWaktu = nil, 0
            -- tidak pernah mati sendiri: berhenti hanya kalau toggle dimatikan
            while alive and autoKill and sesi == punyaku do
                local _, rp, hum = getChar()
                if rp and hum and hum.Health > 0 and not state.flyEnabled and not state.spinning then
                    local p, d = incaran(lewati)
                    if not p then lewati = {}
                    else
                        if p ~= target then target, titik = p, nil end
                        local pos = playerRoot(p).Position
                        if modeTp then
                            if target ~= sudahTp and os.clock() - state.lastTp >= CFG.TP_COOLDOWN then
                                sudahTp = target
                                state.lastTp = os.clock()
                                local trp = playerRoot(p)
                                moveRoot(rp, trp.CFrame * CFrame.new(0, 0, 3))
                            end
                        elseif d <= RANGE and terlihat(rp.Position, p, pos) then
                            titik = nil
                            hum:MoveTo(pos)
                        else
                            if os.clock() - cekWaktu > 1 then
                                if cekPos and datar(rp.Position, cekPos) < 1.5 then hum.Jump = true; titik = nil end
                                cekPos, cekWaktu = rp.Position, os.clock()
                            end
                            if not titik or nomor > #titik or datar(pos, tujuan) > 6 or os.clock() - dibuat > 2 then
                                titik, nomor, tujuan, dibuat = cariJalur(rp.Position, pos), 2, pos, os.clock()
                                if not (autoKill and sesi == punyaku) then break end
                            end
                            if titik then
                                while titik[nomor] and datar(rp.Position, titik[nomor].Position) < 3 do nomor = nomor + 1 end
                                local w = titik[nomor]
                                if w and w.Action == Enum.PathWaypointAction.Jump then hum.Jump = true end
                                hum:MoveTo(w and w.Position or pos)
                            else
                                hum:MoveTo(pos) -- tanpa rute: tetap coba jalan lurus
                            end
                        end
                    end
                end
                task.wait(0.15)
            end
        end)
    end
    section(page, "KILLER", PINK)
local killOn = false
local killRadius = 200
local lastKill = 0
local function langsungKill()
    while alive and killOn do
        task.wait(0.3)
        local _, rp = getChar()
        if rp then
            local best, bestD = nil, killRadius
            for _, p in ipairs(Players:GetPlayers()) do
                if p ~= player and p.Character then
                    local trp = playerRoot(p)
                    local thum = p.Character:FindFirstChildOfClass("Humanoid")
                    if trp and thum and thum.Health > 0 then
                        local d = (trp.Position - rp.Position).Magnitude
                        if d < bestD then best, bestD = p, d end
                    end
                end
            end
            if best then
                local thum = best.Character and best.Character:FindFirstChildOfClass("Humanoid")
                if thum then
                    pcall(function() thum:TakeDamage(9999) end)
                    if thum.Health > 0 then pcall(function() thum.Health = 0 end) end
                    local trp = playerRoot(best)
                    if trp and thum.Health > 0 then
                        moveRoot(rp, trp.CFrame + Vector3.new(0, 3, 0))
                    end
                end
            end
        end
    end
end
setAutoKill = toggle(page, "Auto Killer", "Langsung kill pemain terdekat. Bukan cuma datangi.", false, function(v)
    killOn = v
    if v then task.spawn(langsungKill) end
end)
slider(page, "Kill radius", 20, 500, killRadius, function(v) killRadius = v end)
    toggle(page, "Killer Mode TP", "ON = teleport sekali per target.", false, function(v) modeTp = v end)
    toggle(page, "Alarm Killer", "Peringatan kalau killer dekat.", false, function(v) alarm = v end)
    task.spawn(function()
        while alive do
            task.wait(0.5)
            local _, rp = getChar()
            if alarm and rp then
                for _, p in ipairs(Players:GetPlayers()) do
                    local r = p ~= player and playerRoot(p)
                    if r and isKiller(p) and (r.Position - rp.Position).Magnitude < 50 then
                        notify("AWAS " .. p.Name .. " [" .. math.floor((r.Position - rp.Position).Magnitude) .. "]")
                        task.wait(3)
                        break
                    end
                end
            end
        end
    end)
    table.insert(cleanups, function() autoKill = false; alarm = false end)

    table.insert(cleanups, function() espKiller = false; hapusSemua(); ultra(false) end)
end)()

;(function() -- PLUS (ditulis ulang)
    local page = pages.plus
    local cam = workspace.CurrentCamera
    section(page, "GERAK", PINK)
    local noclip, changed, infJump, tapTp = false, {}, false, false
    local function setNoclip(v)
        noclip = v
        if not v then
            for part in pairs(changed) do if part.Parent then part.CanCollide = true end end
            changed = {}
        end
    end
    connect(RunService.Stepped, function()
        local c = noclip and player.Character
        if not c then return end
        for _, p in ipairs(c:GetDescendants()) do
            if p:IsA("BasePart") and p.CanCollide then changed[p] = true; p.CanCollide = false end
        end
    end)
    toggle(page, "Noclip", "Tembus tembok.", false, setNoclip)
    connect(UserInputService.JumpRequest, function()
        local _, _, hum = getChar()
        if infJump and hum and hum.Health > 0 then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
    end)
    toggle(page, "Infinite Jump", "Lompat di udara.", false, function(v) infJump = v end)
    connect(UserInputService.TouchTapInWorld, function(pos, used)
        local c, rp = getChar()
        if used or not (tapTp and rp) then return end
        local ray = cam:ScreenPointToRay(pos.X, pos.Y)
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = { c, worldFolder }
        local hit = workspace:Raycast(ray.Origin, ray.Direction * 1000, params)
        if hit then moveRoot(rp, CFrame.new(hit.Position + Vector3.new(0, 4, 0))) end
    end)
    toggle(page, "Tap Teleport", "Ketuk tanah buat pindah.", false, function(v) tapTp = v end)
    local saved
    local function bright(v)
        if v and not saved then
            saved = { Ambient = Lighting.Ambient, Brightness = Lighting.Brightness,
                GlobalShadows = Lighting.GlobalShadows, FogEnd = Lighting.FogEnd }
            Lighting.Ambient = Color3.new(1, 1, 1); Lighting.Brightness = 2
            Lighting.GlobalShadows = false; Lighting.FogEnd = 100000
        elseif not v and saved then
            for k, val in pairs(saved) do Lighting[k] = val end
            saved = nil
        end
    end
    toggle(page, "Fullbright", "Terang total.", false, bright)
    local fov, grav = cam.FieldOfView, workspace.Gravity
    slider(page, "Camera FOV", 40, 120, fov, function(v) cam.FieldOfView = v end)
    slider(page, "Gravity", 20, 250, grav, function(v) workspace.Gravity = v end)

    section(page, "TOOLS", CYAN)
    local instant, holds = false, {}
    local function quick(o)
        if instant and o:IsA("ProximityPrompt") and not holds[o] then holds[o] = o.HoldDuration; o.HoldDuration = 0 end
    end
    local function setInstant(v)
        instant = v
        if v then for _, o in ipairs(workspace:GetDescendants()) do quick(o) end
        else
            for o, d in pairs(holds) do if o.Parent then o.HoldDuration = d end end
            holds = {}
        end
    end
    connect(workspace.DescendantAdded, quick)
    toggle(page, "Instant Interact", "Tombol tahan jadi langsung.", false, setInstant)
    local floor
    local function air(v)
        if floor then floor:Destroy(); floor = nil end
        local _, rp, hum = getChar()
        if not (v and rp and hum) then return end
        local y = rp.Position.Y - rp.Size.Y / 2 - math.max(hum.HipHeight, 2) - 0.5
        floor = make("Part", { Anchored = true, Transparency = 0.7, Size = Vector3.new(8, 1, 8),
            CFrame = CFrame.new(rp.Position.X, y, rp.Position.Z) }, worldFolder)
    end
    connect(RunService.Heartbeat, function()
        local _, rp = getChar()
        if floor and rp then floor.CFrame = CFrame.new(rp.Position.X, floor.Position.Y, rp.Position.Z) end
    end)
    toggle(page, "Air Walk", "Jalan di udara.", false, air)
    local asli, boostConn = {}, nil
    local function ubah(o, prop, val)
        pcall(function()
            local lama = o[prop]
            if lama ~= val then table.insert(asli, { o, prop, lama }); o[prop] = val end
        end)
    end
    local function ringan(o)
        if o:IsDescendantOf(worldFolder) then return end
        if o:IsA("BasePart") and not o:IsA("Terrain") then
            ubah(o, "Material", Enum.Material.SmoothPlastic); ubah(o, "Reflectance", 0); ubah(o, "CastShadow", false)
        elseif o:IsA("ParticleEmitter") or o:IsA("Trail") or o:IsA("Beam") or o:IsA("Smoke") or o:IsA("Fire")
            or o:IsA("Sparkles") or o:IsA("PostEffect") then ubah(o, "Enabled", false)
        elseif o:IsA("Texture") or (o:IsA("Decal") and o.Name ~= "face") then ubah(o, "Transparency", 1) end
    end
    local function boost(v)
        if v and not boostConn then
            for _, o in ipairs(workspace:GetDescendants()) do ringan(o) end
            for _, o in ipairs(Lighting:GetChildren()) do ringan(o) end
            ubah(Lighting, "GlobalShadows", false)
            for _, k in ipairs({ "WaterWaveSize", "WaterWaveSpeed", "WaterReflectance" }) do ubah(workspace.Terrain, k, 0) end
            pcall(function() ubah(settings().Rendering, "QualityLevel", Enum.QualityLevel.Level01) end)
            boostConn = connect(workspace.DescendantAdded, ringan)
        elseif not v and boostConn then
            boostConn:Disconnect(); boostConn = nil
            for i = #asli, 1, -1 do
                local e = asli[i]
                pcall(function() e[1][e[2]] = e[3] end)
            end
            asli = {}
        end
    end
    toggle(page, "FPS Boost", "Matikan bayangan, partikel, tekstur, air.", false, boost)
    local watching = 0
    local function back()
        local _, _, hum = getChar()
        if hum then cam.CameraSubject = hum end
    end
    buttons(page, { { "Spectate Next", CYAN, function()
        local list = {}
        for _, p in ipairs(Players:GetPlayers()) do
            local h = p ~= player and p.Character and p.Character:FindFirstChildOfClass("Humanoid")
            if h then table.insert(list, h) end
        end
        if #list > 0 then watching = watching % #list + 1; cam.CameraSubject = list[watching] end
    end }, { "Stop Spectate", WHITE, back } })
    local spot
    buttons(page, {
        { "Simpan Titik", CYAN, function() local _, rp = getChar(); if rp then spot = rp.CFrame; notify("Disimpan") end end },
        { "Balik ke Titik", YEL, function() local _, rp = getChar(); if rp and spot then moveRoot(rp, spot) end end },
    })
    buttons(page, { { "Server Hop", ORANGE, function()
        task.spawn(function()
            local body = httpGet("https://games.roblox.com/v1/games/" .. game.PlaceId .. "/servers/Public?limit=100")
            local ok, data = pcall(function() return HttpService:JSONDecode(body) end)
            for _, sv in ipairs(ok and data.data or {}) do
                if sv.id ~= game.JobId and (sv.playing or 0) < (sv.maxPlayers or 0) then
                    pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, sv.id, player) end)
                    return
                end
            end
            notify("Server lain tidak ditemukan")
        end)
    end } })

    section(page, "ANALISIS MAP", YEL)
    local list
    local KEYS = { "checkpoint", "stage", "submit", "sell", "claim", "shop", "finish", "reward", "coin", "spawn" }
    local function scan()
        clearList(list)
        local n = 0
        for _, o in ipairs(workspace:GetDescendants()) do
            if n >= 60 then break end
            local target, text
            if o:IsA("ProximityPrompt") and o.Parent:IsA("BasePart") then
                target, text = o.Parent, "Prompt: " .. o.Parent.Name
            elseif o:IsA("BasePart") then
                for _, k in ipairs(KEYS) do
                    if string.find(string.lower(o.Name), k, 1, true) then target, text = o, o.Name; break end
                end
            end
            if target then
                n = n + 1
                local f = make("Frame", { Size = UDim2.new(1, 0, 0, 28), BackgroundColor3 = CREAM, LayoutOrder = n }, list)
                label(f, { Size = UDim2.new(1, -156, 1, 0), Position = UDim2.new(0, 6, 0, 0), Text = text, TextSize = 9 })
                local function btn(t, color, x, cb)
                    button(f, t, color, cb, { Size = UDim2.new(0, 46, 0, 22), Position = UDim2.new(1, x, 0, 3), TextSize = 9 })
                end
                btn("TP", GREEN, -48, function()
                    local _, rp = getChar()
                    if rp then moveRoot(rp, CFrame.new(target.Position + Vector3.new(0, 4, 0))) end
                end)
                btn("JALAN", CYAN, -98, function()
                    task.spawn(walkTo, target.Position, function() return alive and target.Parent ~= nil end)
                end)
                btn("LIHAT", ORANGE, -148, function() cam.CameraSubject = target; task.delay(3, back) end)
            end
        end
        notify(n .. " titik ketemu")
    end
    buttons(page, { { "SCAN MAP", GREEN, scan } })
    list = listBox(page, 160)

    table.insert(cleanups, function()
        setNoclip(false); bright(false); setInstant(false); air(false); boost(false); back()
        cam.FieldOfView = fov; workspace.Gravity = grav
    end)
end)()

if game.PlaceId == 189707 then -- NDS: gerakin puing (tab cuma ada di Natural Disaster Survival)
do
    -- NDS PURE BEGIN
    local SHAPES = { "Bola", "Cincin", "Kubus", "Tornado" }
    -- titik ke-i dari n pada bentuk radius 1; t = waktu untuk putaran
    local function shapePoint(shape, i, n, t)
        local k = (i - 0.5) / n
        if shape == "Cincin" then
            local a = k * math.pi * 2 + t
            return math.cos(a), 0, math.sin(a)
        elseif shape == "Tornado" then
            local a = k * math.pi * 8 + t * 3
            local r = 0.25 + 0.75 * k
            return math.cos(a) * r, k * 2 - 1, math.sin(a) * r
        end
        local y = 1 - 2 * k
        local r = math.sqrt(1 - y * y)
        local a = i * 2.399963 + t
        local x, z = math.cos(a) * r, math.sin(a) * r
        if shape == "Kubus" then
            local m = math.max(math.abs(x), math.abs(y), math.abs(z))
            return x / m, y / m, z / m
        end
        return x, y, z
    end
    -- garis jaring: daftar { x1, y1, z1, x2, y2, z2 } pada radius 1
    local function shapeLines(shape)
        local out = {}
        local function path(steps, fn)
            local ax, ay, az = fn(0)
            for s = 1, steps do
                local bx, by, bz = fn(s / steps)
                table.insert(out, { ax, ay, az, bx, by, bz })
                ax, ay, az = bx, by, bz
            end
        end
        local function circle(y, r)
            path(16, function(u) local a = u * math.pi * 2; return math.cos(a) * r, y, math.sin(a) * r end)
        end
        if shape == "Bola" then
            circle(0, 1); circle(0.6, 0.8); circle(-0.6, 0.8)
            for m = 0, 3 do
                local yaw = m * math.pi / 4
                path(16, function(u)
                    local a = u * math.pi * 2
                    return math.cos(a) * math.cos(yaw), math.sin(a), math.cos(a) * math.sin(yaw)
                end)
            end
        elseif shape == "Cincin" then
            circle(0, 1)
        elseif shape == "Kubus" then
            for a = -1, 1, 2 do
                for b = -1, 1, 2 do
                    table.insert(out, { -1, a, b, 1, a, b })
                    table.insert(out, { a, -1, b, a, 1, b })
                    table.insert(out, { a, b, -1, a, b, 1 })
                end
            end
        else
            path(48, function(u)
                local a = u * math.pi * 8
                local r = 0.25 + 0.75 * u
                return math.cos(a) * r, u * 2 - 1, math.sin(a) * r
            end)
        end
        return out
    end
    -- NDS PURE END

    local MAX_PARTS_PER_PIECE = 40 -- potongan lebih besar dianggap bangunan utuh
    local MAX_PART_SIZE = 80
    local PULL, MAX_SPEED = 8, 150
    local AIM_ABOVE_BUTTON = 130 -- px, supaya jaring tidak ketutup jari

    local shapeIndex, radius, distance, limit = 1, 12, 45, 40
    local holding, pieces, center = false, {}, nil
    local netFolder = make("Folder", { Name = "CenchNet" }, worldFolder)
    local net, netLines = {}, {}

    local btn = make("TextButton", { Size = UDim2.new(0, 72, 0, 72), AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.6, 0, 0.7, 0), BackgroundColor3 = Color3.fromRGB(10, 10, 12), TextColor3 = TEXT,
        Text = "AMBIL", TextSize = 12, Font = Enum.Font.GothamBlack, AutoButtonColor = false,
        Active = true, Visible = false, ZIndex = 20 }, gui)
    make("UICorner", { CornerRadius = UDim.new(1, 0) }, btn)
    make("UIStroke", { Thickness = 3, Color = Color3.fromRGB(255, 50, 50),
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, btn)

    local function clearNet()
        netFolder:ClearAllChildren()
        net = {}
    end
    local function buildNet()
        clearNet()
        netLines = shapeLines(SHAPES[shapeIndex])
        for i = 1, #netLines do
            local p = neonPart(Color3.fromRGB(255, 40, 40), netFolder)
            p.Transparency = 0.2
            net[i] = p
        end
    end

    local function aimPoint()
        local cam = workspace.CurrentCamera
        local x = btn.AbsolutePosition.X + btn.AbsoluteSize.X / 2
        local y = btn.AbsolutePosition.Y + btn.AbsoluteSize.Y / 2 - AIM_ABOVE_BUTTON
        local ray = cam:ScreenPointToRay(x, y)
        return ray.Origin + ray.Direction * distance
    end

    -- hanya part yang disimulasikan client ini yang gerakannya terlihat pemain lain
    local function milikku(part)
        if isnetworkowner then
            local ok, owned = pcall(isnetworkowner, part)
            if ok then return owned == true end
        end
        return part.ReceiveAge == 0 -- cadangan (perkiraan): 0 = tidak menerima update dari server
    end

    local function inCharacter(inst)
        local m = inst:FindFirstAncestorOfClass("Model")
        while m do
            if m:FindFirstChildOfClass("Humanoid") then return true end
            m = m:FindFirstAncestorOfClass("Model")
        end
        return inst:FindFirstAncestorOfClass("Accessory") ~= nil or inst:FindFirstAncestorOfClass("Tool") ~= nil
    end

    -- puing = assembly kecil yang tidak di-anchor dan bukan bagian karakter
    local function findPieces()
        local _, rp = getChar()
        if not rp then return {} end
        local seen, found = {}, {}
        for _, o in ipairs(workspace:GetDescendants()) do
            if o:IsA("BasePart") and not o:IsA("Terrain") and not o.Anchored and not o:IsDescendantOf(worldFolder) then
                local root = o.AssemblyRootPart
                if root and not seen[root] then
                    seen[root] = true
                    local parts = root:GetConnectedParts(true)
                    if not table.find(parts, root) then table.insert(parts, root) end
                    local ok = #parts <= MAX_PARTS_PER_PIECE
                    if ok then
                        for _, p in ipairs(parts) do
                            if p.Anchored or p.Size.Magnitude > MAX_PART_SIZE or inCharacter(p) then ok = false; break end
                        end
                    end
                    if ok then
                        table.insert(found, { root = root, parts = parts, dist = (root.Position - rp.Position).Magnitude })
                    end
                end
            end
        end
        -- yang paling dekat duluan: itu yang paling mungkin jadi milik fisika client lu
        table.sort(found, function(a, b) return a.dist < b.dist end)
        while #found > limit do table.remove(found) end
        return found
    end

    local function release()
        if not holding then return end
        holding = false
        for _, piece in ipairs(pieces) do
            for part, collide in pairs(piece.collide) do
                if part.Parent then part.CanCollide = collide end
            end
            if piece.root.Parent then piece.root.AssemblyLinearVelocity = Vector3.new(0, -5, 0) end
        end
        pieces = {}
        clearNet()
        btn.Text = "AMBIL"
    end

    local function grab()
        local _, rp, hum = getChar()
        if not (rp and hum) or hum.Health <= 0 then return end
        if sethiddenproperty then pcall(sethiddenproperty, player, "SimulationRadius", 1000) end
        local found = findPieces()
        if #found == 0 then
            local lepas, kunci = 0, 0
            for _, o in ipairs(workspace:GetDescendants()) do
                if o:IsA("BasePart") then if o.Anchored then kunci = kunci + 1 else lepas = lepas + 1 end end
            end
            notify("Kosong. Part lepas: " .. lepas .. ", terkunci: " .. kunci)
            return
        end
        for _, piece in ipairs(found) do
            piece.collide = {}
            for _, p in ipairs(piece.parts) do piece.collide[p] = p.CanCollide end
        end
        pieces, holding, center = found, true, aimPoint()
        buildNet()
        btn.Text = "LEPAS"
        notify("Pegang " .. #found .. " puing")
    end

    connect(RunService.Stepped, function()
        if not holding then return end
        for _, piece in ipairs(pieces) do
            for part in pairs(piece.collide) do part.CanCollide = false end
        end
    end)

    connect(RunService.Heartbeat, function(dt)
        if not holding then return end
        local _, _, hum = getChar()
        if not hum or hum.Health <= 0 then release(); return end
        center = center:Lerp(aimPoint(), 1 - math.exp(-12 * dt))
        local shape, t, n = SHAPES[shapeIndex], os.clock() * 0.8, #pieces
        local lift = Vector3.new(0, workspace.Gravity * dt, 0)
        for i = n, 1, -1 do
            local root = pieces[i].root
            if not root.Parent or root.Anchored then
                -- ronde ganti, puing hancur, atau kontrol pindah: keluarkan dari daftar
                for part, collide in pairs(pieces[i].collide) do
                    if part.Parent then part.CanCollide = collide end
                end
                table.remove(pieces, i)
            else
                local x, y, z = shapePoint(shape, i, n, t)
                local v = (center + Vector3.new(x, y, z) * radius - root.AssemblyCenterOfMass) * PULL
                if v.Magnitude > MAX_SPEED then v = v.Unit * MAX_SPEED end
                root.AssemblyLinearVelocity = v + lift
                root.AssemblyAngularVelocity = Vector3.zero
            end
        end
        if #pieces == 0 then release(); return end
        for i, s in ipairs(netLines) do
            stretch(net[i], center + Vector3.new(s[1], s[2], s[3]) * radius,
                center + Vector3.new(s[4], s[5], s[6]) * radius, 0.2)
        end
    end)

    do -- geser tombol = geser jaring, tap = ambil / lepas
        local from, moved = nil, false
        draggable(btn, function() from = btn.Position; moved = false end, function(d)
            if d.Magnitude > 8 then moved = true end
            if moved then
                btn.Position = UDim2.new(from.X.Scale, from.X.Offset + d.X, from.Y.Scale, from.Y.Offset + d.Y)
            end
        end)
        connect(btn.MouseButton1Click, function()
            if moved then moved = false; return end
            if holding then release() else grab() end
        end)
    end

    local page = pages.nds
    section(page, "GERAKIN PUING", PINK)
    infoCard(page, "Nyalakan, tap tombol bulat buat ambil, geser buat mindahin, tap lagi buat jatuhin.", 34, WHITE)
    toggle(page, "Tombol Puing", "Tombol bulat di layar.", false, function(v)
        btn.Visible = v
        if not v then release() end
    end)
    local shapeButton
    shapeButton = buttons(page, { { "Bentuk: " .. SHAPES[shapeIndex], ORANGE, function()
        shapeIndex = shapeIndex % #SHAPES + 1
        shapeButton.Text = "Bentuk: " .. SHAPES[shapeIndex]
        if holding then buildNet() end
    end } })[1]
    slider(page, "Ukuran bentuk", 5, 35, radius, function(v) radius = v end)
    slider(page, "Jarak dari kamera", 20, 150, distance, function(v) distance = v end)
    slider(page, "Maksimal puing", 5, 120, limit, function(v) limit = v end)
    local status = infoCard(page, "Dipegang: 0", 26, WHITE)
    task.spawn(function()
        while alive do
            task.wait(0.5)
            local mine = 0
            for _, piece in ipairs(pieces) do
                if piece.root.Parent and milikku(piece.root) then mine = mine + 1 end
            end
            local text = "Dipegang: " .. #pieces .. " | terlihat orang lain: " .. mine
            status.Text = text
        end
    end)

    connect(player.CharacterAdded, release)
    table.insert(cleanups, release)
end
end

;(function() -- GRAPPLE: tarik badan ke titik di tengah layar
    local SPEED, MAX_DIST, MAX_TIME = 130, 400, 4
    local target, rope, began = nil, nil, 0
    local btn = make("TextButton", { Size = UDim2.new(0, 70, 0, 70), Position = UDim2.new(1, -100, 0.5, -110),
        BackgroundColor3 = Color3.fromRGB(10, 10, 12), TextColor3 = TEXT, Text = "TARIK", TextSize = 12,
        Font = Enum.Font.GothamBlack, AutoButtonColor = false, Visible = false, ZIndex = 20 }, gui)
    make("UICorner", { CornerRadius = UDim.new(1, 0) }, btn)
    make("UIStroke", { Thickness = 3, Color = YEL, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, btn)
    local aim = make("Frame", { Size = UDim2.new(0, 6, 0, 6), AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0), BackgroundColor3 = YEL, Visible = false }, gui)
    round(aim, 3)

    local function lepas()
        target = nil
        btn.Text = "TARIK"
        if rope then rope:Destroy(); rope = nil end
    end
    local function tembak()
        local c, rp = getChar()
        if not rp then return end
        if state.flyEnabled or state.spinning then notify("Matikan Fly / Mutar dulu"); return end
        -- titik bidik dihitung dari posisi penanda supaya pas dengan yang terlihat
        local x = aim.AbsolutePosition.X + 3
        local y = aim.AbsolutePosition.Y + 3
        local ray = workspace.CurrentCamera:ScreenPointToRay(x, y)
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = { c, worldFolder }
        local hit = workspace:Raycast(ray.Origin, ray.Direction * MAX_DIST, params)
        if not hit then notify("Tidak ada yang bisa dikait"); return end
        target, began = hit.Position + Vector3.new(0, 3, 0), os.clock()
        rope = neonPart(YEL, worldFolder)
        btn.Text = "LEPAS"
    end
    connect(RunService.Heartbeat, function()
        if not target then return end
        local _, rp, hum = getChar()
        if not (rp and hum) or hum.Health <= 0 then lepas(); return end
        local d = target - rp.Position
        if d.Magnitude < 5 or os.clock() - began > MAX_TIME or state.flyEnabled or state.spinning then
            rp.AssemblyLinearVelocity = Vector3.new(0, 20, 0)
            lepas(); return
        end
        rp.AssemblyLinearVelocity = d.Unit * math.min(SPEED, d.Magnitude * 6)
        stretch(rope, rp.Position, target, 0.15)
    end)
    connect(btn.MouseButton1Click, function() if target then lepas() else tembak() end end)
    connect(player.CharacterAdded, lepas)
    table.insert(cleanups, lepas)
    section(pages.survival, "GRAPPLE", CYAN)
    toggle(pages.survival, "Grapple", "Bidik titik kuning, tap TARIK.", false, function(v)
        btn.Visible = v; aim.Visible = v
        if not v then lepas() end
    end)
end)()

;(function() -- SET PUNCAK: hanya tampilan di layar sendiri
    -- PUNCAK PURE BEGIN
    local function denganTitik(n, pemisah)
        local s = tostring(n)
        if pemisah == "" then return s end
        s = s:reverse():gsub("(%d%d%d)", "%1" .. pemisah):reverse()
        if s:sub(1, 1) == pemisah then s = s:sub(2) end
        return s
    end
    -- ganti angka di depan kata Puncak/Summit, atau angka yang sama dengan nilai asli
    local function gantiAngka(text, baru, asli)
        local function tulis(lama)
            return denganTitik(baru, lama:match("%d([%.,])%d%d%d") or "")
        end
        local kena = false
        local hasil = text:gsub("(%d[%d%.,]*)(%s*[PpSs]u[nm][cm][ai][kt])", function(angka, kata)
            kena = true
            return tulis(angka) .. kata
        end, 1)
        if not kena and asli then
            hasil = text:gsub("%d[%d%.,]*", function(angka)
                if tonumber((angka:gsub("[%.,]", ""))) == asli then return tulis(angka) end
                return nil
            end)
        end
        return hasil
    end
    -- PUNCAK PURE END

    local angka, catatan = nil, {} -- catatan[obj] = { asli, palsu }
    local function statPuncak()
        local ls = player:FindFirstChild("leaderstats")
        for _, v in ipairs(ls and ls:GetChildren() or {}) do
            local n = v.Name:lower()
            if (n:find("puncak") or n:find("summit")) and v:IsA("ValueBase") then return v end
        end
        return nil
    end
    local function pasang(obj, prop, buat)
        local c = catatan[obj]
        local sekarang = obj[prop]
        if not c then c = { prop = prop, asli = sekarang }; catatan[obj] = c
        elseif sekarang ~= c.palsu then c.asli = sekarang end -- game memperbarui nilainya
        c.palsu = buat(c.asli)
        if sekarang ~= c.palsu then obj[prop] = c.palsu end
    end
    local function labelSendiri()
        local out, char = {}, player.Character
        if not char then return out end
        local function ambil(root)
            for _, o in ipairs(root:GetDescendants()) do
                if o:IsA("TextLabel") then table.insert(out, o) end
            end
        end
        ambil(char)
        -- papan nama kadang disimpan di luar karakter, ditempel lewat Adornee
        for _, root in ipairs({ player:FindFirstChildOfClass("PlayerGui"), workspace }) do
            for _, g in ipairs(root:GetDescendants()) do
                if g:IsA("BillboardGui") and g.Adornee and g.Adornee:IsDescendantOf(char)
                    and not g:IsDescendantOf(char) then ambil(g) end
            end
        end
        return out
    end
    local labels, lastScan = {}, 0
    local function terapkan()
        if not angka then return end
        if os.clock() - lastScan > 2 then lastScan = os.clock(); labels = labelSendiri() end
        local stat, asli = statPuncak(), nil
        if stat then
            local teks = stat:IsA("StringValue")
            pasang(stat, "Value", function() return teks and tostring(angka) or angka end)
            asli = tonumber((tostring(catatan[stat].asli):gsub("[%.,]", "")))
        end
        for _, l in ipairs(labels) do
            if l.Parent then pasang(l, "Text", function(t) return gantiAngka(t, angka, asli) end) end
        end
    end
    local function normal()
        angka = nil
        for obj, c in pairs(catatan) do
            if obj.Parent and obj[c.prop] == c.palsu then obj[c.prop] = c.asli end
        end
        catatan = {}
    end
    task.spawn(function()
        while alive do task.wait(0.2); pcall(terapkan) end
    end)
    table.insert(cleanups, normal)

    local FILE = "cench_puncak_" .. game.PlaceId .. ".txt" -- per game
    local function simpan(n)
        if writefile then pcall(writefile, FILE, n and string.format("%.0f", n) or "") end
    end
    if isfile and readfile and isfile(FILE) then
        local ok, isi = pcall(readfile, FILE)
        local n = ok and tonumber(isi)
        if n and n >= 0 and n <= 1e12 and n % 1 == 0 then angka = n end
    end

    local page = pages.utility
    section(page, "SET PUNCAK (TAMPILAN SENDIRI)", PINK)
    local c = card(page, 36, WHITE)
    local input = textBox(c, "Angka puncak...", { Size = UDim2.new(1, -16, 0, 26), Position = UDim2.new(0, 8, 0, 5) })
    buttons(page, { { "SET", GREEN, function()
        local n = tonumber((input.Text:gsub("[%.,%s]", "")))
        if not n or n < 0 or n > 1e12 or n % 1 ~= 0 then notify("Isi angka bulat 0 sampai 1 triliun"); return end
        angka, lastScan = n, 0
        simpan(n)
        pcall(terapkan)
        notify("Puncak di layar lu: " .. n)
    end }, { "BALIK NORMAL", WHITE, function() normal(); simpan(nil); notify("Puncak kembali normal") end } })
end)()

;(function() -- AUTO COLLECT + FREECAM
    local page = pages.plus
    local PathfindingService = game:GetService("PathfindingService")
    local KATA = { "coin", "koin", "gem", "chest", "peti", "gift", "present", "kado", "orb", "drop", "pickup", "collect" }
    local collect, sesi, custom = false, 0, ""
    local setCollect

    local function cocok(name)
        name = name:lower()
        if custom ~= "" then return name:find(custom, 1, true) ~= nil end
        for _, k in ipairs(KATA) do
            if name:find(k, 1, true) then return true end
        end
        return false
    end
    -- barang = part yang bisa disentuh atau punya ProximityPrompt, dan namanya cocok
    local function cari(lewati)
        local _, rp = getChar()
        if not rp then return nil end
        local best, prompt, jarak = nil, nil, math.huge
        for _, o in ipairs(workspace:GetDescendants()) do
            local part, pr = nil, nil
            if o:IsA("TouchTransmitter") then part = o.Parent
            elseif o:IsA("ProximityPrompt") then part, pr = o.Parent, o end
            if part and part:IsA("BasePart") and not part:IsDescendantOf(worldFolder) and (lewati[part] or 0) < os.clock()
                and (cocok(part.Name) or cocok(part.Parent.Name)) then
                local d = (part.Position - rp.Position).Magnitude
                if d < jarak then best, prompt, jarak = part, pr, d end
            end
        end
        return best, prompt
    end
    local function jalanKe(part, punyaku)
        local _, rp, hum = getChar()
        if not (rp and hum) then return false end
        local path = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = true })
        local ok = pcall(function() path:ComputeAsync(rp.Position, part.Position) end)
        local titik = ok and path.Status == Enum.PathStatus.Success and path:GetWaypoints()
            or { { Position = part.Position } }
        local mulai = os.clock()
        for _, w in ipairs(titik) do
            if w.Action == Enum.PathWaypointAction.Jump then hum.Jump = true end
            while collect and sesi == punyaku and part.Parent and hum.Health > 0 do
                if Vector3.new(w.Position.X - rp.Position.X, 0, w.Position.Z - rp.Position.Z).Magnitude < 3 then break end
                hum:MoveTo(w.Position)
                if os.clock() - mulai > 20 then return false end
                task.wait(0.1)
            end
        end
        return collect and sesi == punyaku
    end
    local function mulai()
        sesi = sesi + 1
        local punyaku = sesi
        collect = true
        stopAutoCP(); stopRunningSafe()
        task.spawn(function()
            local lewati = {}
            while alive and collect and sesi == punyaku do
                local part, prompt = cari(lewati)
                if not part then task.wait(2)
                else
                    if jalanKe(part, punyaku) and prompt and prompt.Parent and fireproximityprompt then
                        pcall(fireproximityprompt, prompt)
                    end
                    lewati[part] = os.clock() + 30 -- jangan balik ke barang yang sama terus
                    task.wait(0.2)
                end
            end
        end)
    end

    section(page, "AUTO COLLECT", GREEN)
    local c = card(page, 36, WHITE)
    local input = textBox(c, "Nama barang (kosong = otomatis)", { Size = UDim2.new(1, -16, 0, 26), Position = UDim2.new(0, 8, 0, 5) })
    input:GetPropertyChangedSignal("Text"):Connect(function() custom = input.Text:lower() end)
    setCollect = toggle(page, "Auto Collect", "Jalan ngambil barang terdekat.", false, function(v)
        if v then mulai() else
            collect = false
            local _, rp, hum = getChar()
            if rp and hum then hum:MoveTo(rp.Position) end
        end
    end)

    -- FREECAM: kamera mengikuti part kosong, jadi geser layar dan zoom tetap normal
    local titik, loop, badan
    local controls
    pcall(function() controls = require(player.PlayerScripts.PlayerModule):GetControls() end)
    local function matikan()
        if loop then loop:Disconnect(); loop = nil end
        if titik then titik:Destroy(); titik = nil end
        if badan and badan.Parent then badan.Anchored = false end
        badan = nil
        local _, _, hum = getChar()
        if hum then workspace.CurrentCamera.CameraSubject = hum end
    end
    local function hidupkan()
        matikan()
        local _, rp = getChar()
        if not rp or state.flyEnabled or state.spinning then notify("Matikan Fly / Mutar dulu"); return false end
        badan = rp; rp.Anchored = true
        titik = make("Part", { Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false,
            Transparency = 1, Size = Vector3.new(1, 1, 1), CFrame = rp.CFrame }, worldFolder)
        workspace.CurrentCamera.CameraSubject = titik
        loop = connect(RunService.RenderStepped, function(dt)
            local _, _, hum = getChar()
            if not hum or hum.Health <= 0 then matikan(); return end
            local cam = workspace.CurrentCamera
            local arah
            if controls then arah = cam.CFrame:VectorToWorldSpace(controls:GetMoveVector())
            else arah = hum.MoveDirection end
            titik.CFrame = titik.CFrame + arah * 60 * dt
        end)
        return true
    end
    section(page, "FREECAM", CYAN)
    local setCam
    setCam = toggle(page, "Freecam", "Kamera terbang, badan diam.", false, function(v)
        if v then if not hidupkan() then setCam(false, true) end else matikan() end
    end)
    connect(player.CharacterAdded, function()
        matikan(); setCam(false, true)
        collect = false; setCollect(false, true)
    end)
    table.insert(cleanups, function() collect = false; matikan() end)
end)()

;(function() -- ALARM ADMIN + TEKS MASUK
    local page = pages.utility
    local FILE = "cench_teks.txt"
    local alarm, rankMin, sudah = false, 200, {}

    -- pembuat game, atau pangkat tinggi di grup pembuat
    local function jenisAdmin(p)
        if game.CreatorType == Enum.CreatorType.User then
            if p.UserId == game.CreatorId then return "pembuat game" end
            return nil
        end
        local ok, rank = pcall(function() return p:GetRankInGroup(game.CreatorId) end)
        if ok and rank >= rankMin then return "rank " .. rank end
        return nil
    end
    local function periksa(p)
        if not alarm or p == player or sudah[p] then return end
        task.spawn(function()
            local jenis = jenisAdmin(p)
            if jenis and alarm and not sudah[p] then
                sudah[p] = true
                for _ = 1, 3 do notify("ADMIN: " .. p.Name .. " (" .. jenis .. ")"); task.wait(3.2) end
            end
        end)
    end
    connect(Players.PlayerAdded, periksa)
    connect(Players.PlayerRemoving, function(p) sudah[p] = nil end)

    local function kirim(teks)
        if teks == "" then return false end
        local ok = pcall(function()
            local tcs = game:GetService("TextChatService")
            if tcs.ChatVersion == Enum.ChatVersion.TextChatService then
                tcs:WaitForChild("TextChannels", 10):WaitForChild("RBXGeneral", 10):SendAsync(teks)
            else
                game:GetService("ReplicatedStorage").DefaultChatSystemChatEvents.SayMessageRequest:FireServer(teks, "All")
            end
        end)
        return ok
    end

    section(page, "ALARM ADMIN", PINK)
    toggle(page, "Alarm Admin", "Peringatan kalau admin ada di server.", false, function(v)
        alarm = v; sudah = {}
        if v then for _, p in ipairs(Players:GetPlayers()) do periksa(p) end end
    end)
    slider(page, "Rank minimal admin", 2, 255, rankMin, function(v) rankMin = v; sudah = {} end)

    section(page, "TEKS MASUK (LEWAT CHAT)", CYAN)
    local c = card(page, 36, WHITE)
    local input = textBox(c, "Teks saat masuk...", { Size = UDim2.new(1, -16, 0, 26), Position = UDim2.new(0, 8, 0, 5) })
    buttons(page, {
        { "SIMPAN", GREEN, function()
            if writefile then pcall(writefile, FILE, input.Text); notify("Teks masuk disimpan")
            else notify("Executor tidak bisa menyimpan file") end
        end },
        { "KIRIM SEKARANG", ORANGE, function()
            task.spawn(function() if not kirim(input.Text) then notify("Chat gagal dikirim") end end)
        end },
        { "HAPUS", WHITE, function()
            input.Text = ""
            if writefile then pcall(writefile, FILE, "") end
        end },
    })
    if isfile and readfile and isfile(FILE) then
        local ok, isi = pcall(readfile, FILE)
        if ok and type(isi) == "string" and isi ~= "" then
            input.Text = isi
            -- sekali per server, execute ulang tidak mengirim lagi
            if env.CenchGreeted ~= game.JobId then
                env.CenchGreeted = game.JobId
                task.delay(3, function() if alive then kirim(isi) end end)
            end
        end
    end
    table.insert(cleanups, function() alarm = false end)
end)()

;(function() -- HOME INFO + NO FALL DAMAGE + MOTION BLUR + AVATAR
    local home = pages.home
    hello.Parent.Parent:Destroy() -- sapaan lama diganti kartu profil
    local function gradasi(obj, a, b)
        make("UIGradient", { Rotation = 25, Color = ColorSequence.new(a, b) }, obj)
    end
    -- kartu profil
    local hero = card(home, 84, Color3.new(1, 1, 1))
    hero.Parent.LayoutOrder = -300
    gradasi(hero, Color3.fromRGB(104, 78, 230), Color3.fromRGB(30, 26, 62))
    local foto = make("ImageLabel", { Size = UDim2.new(0, 62, 0, 62), Position = UDim2.new(0, 11, 0, 11),
        BackgroundColor3 = CREAM, Image = "rbxthumb://type=AvatarHeadShot&id=" .. player.UserId .. "&w=150&h=150" }, hero)
    round(foto, 31)
    make("UIStroke", { Color = TEXT, Thickness = 2 }, foto)
    label(hero, { Size = UDim2.new(1, -96, 0, 24), Position = UDim2.new(0, 86, 0, 14), Text = "Halo, " .. player.DisplayName,
        Font = Enum.Font.GothamBlack, TextSize = 18, TextTruncate = Enum.TextTruncate.AtEnd })
    label(hero, { Size = UDim2.new(1, -96, 0, 16), Position = UDim2.new(0, 86, 0, 40), Text = "@" .. player.Name, TextSize = 11 })
    label(hero, { Size = UDim2.new(1, -96, 0, 16), Position = UDim2.new(0, 86, 0, 58), Text = "CENCHHUB • tap C buat buka/tutup",
        TextSize = 9, TextColor3 = Color3.fromRGB(205, 200, 240) })
    -- angka langsung: FPS, ping, pemain, waktu main
    local strip = card(home, 52, CREAM)
    strip.Parent.LayoutOrder = -290
    local nilai = {}
    for i, judul in ipairs({ "FPS", "PING", "PEMAIN", "WAKTU" }) do
        local k = make("Frame", { Size = UDim2.new(0.25, -6, 1, -8), Position = UDim2.new((i - 1) * 0.25, 3, 0, 4),
            BackgroundColor3 = WHITE }, strip)
        round(k, 10)
        nilai[i] = label(k, { Size = UDim2.new(1, 0, 0, 22), Position = UDim2.new(0, 0, 0, 3), Text = "-",
            Font = Enum.Font.GothamBlack, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Center })
        label(k, { Size = UDim2.new(1, 0, 0, 14), Position = UDim2.new(0, 0, 0, 25), Text = judul, TextSize = 8,
            TextColor3 = SUB, TextXAlignment = Enum.TextXAlignment.Center })
    end
    task.spawn(function()
        while alive do
            local ok, ping = pcall(function() return Stats.Network.ServerStatsItem["Data Ping"]:GetValue() end)
            local t = math.floor(os.clock() - state.stats.startTime)
            nilai[1].Text = tostring(fps)
            nilai[2].Text = ok and tostring(math.floor(ping)) or "-"
            nilai[3].Text = tostring(#Players:GetPlayers())
            nilai[4].Text = string.format("%d:%02d", t // 60, t % 60)
            task.wait(1)
        end
    end)
    -- pintasan ke tiap menu, dua kolom
    local menu = {
        { "SURVIVAL", "Speed, Fly, Anti Hit, Mutar", Color3.fromRGB(46, 150, 110) },
        { "VISUAL", "ESP, Aimlock, Motion Blur", Color3.fromRGB(58, 120, 220) },
        { "UTILITY", "Baju, Puncak, Alarm Admin", Color3.fromRGB(214, 130, 50) },
        { "HORROR", "ESP Killer, Auto Killer", Color3.fromRGB(190, 60, 90) },
        { "PLUS", "Noclip, Collect, Freecam", Color3.fromRGB(140, 90, 210) },
        { "EXTRA", "Musik dan playlist", Color3.fromRGB(40, 150, 170) },
    }
    local grid
    for i, d in ipairs(menu) do
        if i % 2 == 1 then
            grid = card(home, 56, CREAM)
            grid.BackgroundTransparency = 1
            grid:FindFirstChildOfClass("UIStroke").Transparency = 1
            grid.Parent.LayoutOrder = -280 + i
        end
        local tile = button(grid, "", Color3.new(1, 1, 1), function() selectTab(d[1]:lower()) end,
            { Size = UDim2.new(0.5, -4, 1, 0), Position = UDim2.new(i % 2 == 1 and 0 or 0.5, i % 2 == 1 and 0 or 4, 0, 0) })
        gradasi(tile, d[3], Color3.fromRGB(28, 28, 40))
        label(tile, { Size = UDim2.new(1, -24, 0, 20), Position = UDim2.new(0, 12, 0, 8), Text = d[1] .. "  ›",
            Font = Enum.Font.GothamBlack, TextSize = 13 })
        label(tile, { Size = UDim2.new(1, -20, 0, 16), Position = UDim2.new(0, 12, 0, 31), Text = d[2], TextSize = 9 })
    end

    -- NO FALL DAMAGE: batasi kecepatan jatuh dan matikan script fall damage di karakter
    local nofall, dimatikan = false, {}
    local function setNofall(v)
        nofall = v
        if not v then
            for s in pairs(dimatikan) do if s.Parent then s.Disabled = false end end
            dimatikan = {}
        end
    end
    connect(RunService.Heartbeat, function()
        local c, rp = getChar()
        if not (nofall and rp) or state.flyEnabled or state.spinning then return end
        local v = rp.AssemblyLinearVelocity
        if v.Y < -40 then rp.AssemblyLinearVelocity = Vector3.new(v.X, -40, v.Z) end
        for _, o in ipairs(c:GetChildren()) do
            if o:IsA("LocalScript") and o.Name:lower():gsub("[%s_]", ""):find("falldamage") and not o.Disabled then
                dimatikan[o] = true; o.Disabled = true
            end
        end
    end)
    section(pages.survival, "NO FALL DAMAGE", GREEN)
    toggle(pages.survival, "No Fall Damage", "Jatuh diperlambat.", false, setNofall)

    -- MOTION BLUR mengikuti kecepatan putar kamera
    local blur, peka, lastLook = nil, 10, nil
    connect(RunService.RenderStepped, function(dt)
        if not blur then return end
        local look = workspace.CurrentCamera.CFrame.LookVector
        local putar = lastLook and math.acos(math.clamp(look:Dot(lastLook), -1, 1)) / math.max(dt, 1e-3) or 0
        lastLook = look
        local tuju = math.clamp(putar * peka * 0.6, 0, 40)
        blur.Size = blur.Size + (tuju - blur.Size) * math.min(dt * 15, 1)
    end)
    local function setBlur(v)
        if blur then blur:Destroy(); blur = nil end
        if v then blur = make("BlurEffect", { Name = "CenchBlur", Size = 0 }, Lighting); lastLook = nil end
    end
    section(pages.visual, "MOTION BLUR", CYAN)
    toggle(pages.visual, "Motion Blur", "Blur saat kamera digeser.", false, setBlur)
    slider(pages.visual, "Sensitivitas blur", 1, 30, peka, function(v) peka = v end)

    local page = pages.utility
    section(page, "BAJU AVATAR (DI LAYAR SENDIRI)", PINK)
    local c = card(page, 36, WHITE)
    local input = textBox(c, "Username atau nama pemain...", { Size = UDim2.new(1, -16, 0, 26), Position = UDim2.new(0, 8, 0, 5) })
    buttons(page, {
        { "PAKAI BAJU", GREEN, function()
            local nama = input.Text:gsub("%s+", "")
            if nama == "" then notify("Isi username dulu"); return end
            local p = findPlayer(nama)
            copyAvatar(p and p.Name or nama)
        end },
        { "BAJU ASLI", WHITE, function() resetAvatar(); notify("Baju kembali") end },
    })
    table.insert(cleanups, function() setNofall(false); setBlur(false); resetAvatar() end)
end)()

;(function() -- ANTI HIT: teleport pendek menjauh saat penyerang dekat
    local on, radius, terakhir = false, 18, 0
    local npc, scanTerakhir, kabar = {}, 0, 0
    local jauh = 15 -- stud per lompatan menghindar
    local function lari(c, rp, dari)
        local arah = Vector3.new(rp.Position.X - dari.X, 0, rp.Position.Z - dari.Z)
        if arah.Magnitude < 0.1 then arah = Vector3.new(1, 0, 0) end
        arah = arah.Unit
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        local abai = { c, worldFolder }
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= player and p.Character then table.insert(abai, p.Character) end
        end
        params.FilterDescendantsInstances = abai
        params.RespectCanCollide = true
        -- lurus menjauh, lalu serong dan samping; tidak menembus tembok dan harus ada lantai
        for _, sudut in ipairs({ 0, 45, -45, 90, -90, 135, -135 }) do
            local geser = CFrame.Angles(0, math.rad(sudut), 0):VectorToWorldSpace(arah) * jauh
            if not workspace:Raycast(rp.Position, geser, params) then
                local lantai = workspace:Raycast(rp.Position + geser, Vector3.new(0, -20, 0), params)
                if lantai then
                    local tinggi = math.max(rp.Position.Y, lantai.Position.Y + 3)
                    moveRoot(rp, rp.CFrame.Rotation + Vector3.new(lantai.Position.X, tinggi, lantai.Position.Z))
                    return
                end
            end
        end
        moveRoot(rp, rp.CFrame + Vector3.new(0, jauh, 0)) -- terpojok: lompat ke atas
    end
    -- siapa pun yang hidup dan bukan setim, pemain maupun NPC
    local function pendekat(rp)
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= player and not (p.Team and p.Team == player.Team) then
                local r = playerRoot(p)
                local h = r and p.Character:FindFirstChildOfClass("Humanoid")
                if h and h.Health > 0 and (r.Position - rp.Position).Magnitude < radius then return r, p.Name end
            end
        end
        if os.clock() - scanTerakhir > 2 then
            scanTerakhir, npc = os.clock(), {}
            for _, o in ipairs(workspace:GetDescendants()) do
                if o:IsA("Humanoid") and o.Parent and not Players:GetPlayerFromCharacter(o.Parent) then table.insert(npc, o) end
            end
        end
        for _, h in ipairs(npc) do
            local r = h.Parent and h.Parent:FindFirstChild("HumanoidRootPart")
            if r and h.Health > 0 and (r.Position - rp.Position).Magnitude < radius then return r, h.Parent.Name end
        end
        return nil
    end
    connect(RunService.Heartbeat, function()
        if not on or os.clock() - terakhir < 0.3 then return end
        local c, rp, hum = getChar()
        if not (rp and hum) or hum.Health <= 0 then return end
        local r, nama = pendekat(rp)
        if not r then return end
        terakhir = os.clock()
        lari(c, rp, r.Position)
        if os.clock() - kabar > 2 then kabar = os.clock(); notify("Menjauh dari " .. nama) end
    end)
    section(pages.survival, "ANTI HIT", GREEN)
    toggle(pages.survival, "Anti Hit", "Menjauh kalau ada yang dekat.", false, function(v) on = v end)
    slider(pages.survival, "Jarak teleport", 6, 30, jauh, function(v) jauh = v end)
    slider(pages.survival, "Jarak deteksi", 6, 30, radius, function(v) radius = v end)
end)()

;(function() -- AUTO REJOIN saat terputus / kena kick
    local GuiService = game:GetService("GuiService")
    local on, jalan = false, false
    local antre = queue_on_teleport or (syn and syn.queue_on_teleport)
    local function masukLagi()
        if not on or jalan then return end
        jalan = true
        task.spawn(function()
            if antre then
                pcall(antre, 'loadstring(game:HttpGet("' .. REPO .. 'Cench.lua"))()')
            end
            while on and alive do
                task.wait(5)
                pcall(function() TeleportService:Teleport(game.PlaceId, player) end)
            end
            jalan = false
        end)
    end
    connect(GuiService.ErrorMessageChanged, function()
        if GuiService:GetErrorMessage() ~= "" then masukLagi() end
    end)
    section(pages.utility, "AUTO REJOIN", GREEN)
    toggle(pages.utility, "Auto Rejoin", "Masuk lagi kalau terputus.", false, function(v) on = v end)
    table.insert(cleanups, function() on = false end)
end)()

-- DASHBOARD LOOP
local frameCount = 0
connect(RunService.RenderStepped, function() frameCount = frameCount + 1 end)
local function yesNo(v) return v and "OK" or "NO" end
deviceText.Text = "Executor support\nHTTP: " .. yesNo(httpRequest or game.HttpGet)
    .. " | Files: " .. yesNo(writefile) .. " | Custom asset: " .. yesNo(customAsset)
    .. "\nClipboard write: " .. yesNo(setclipboard or toclipboard) .. " | read: " .. yesNo(getclipboard)
local function updateHomeStats()
    local t = os.clock() - state.stats.startTime
    local okPing, ping = pcall(function() return Stats.Network.ServerStatsItem["Data Ping"]:GetValue() end)
    local autoWalkCount = 0
    for _, d in pairs(state.saved) do if d.type == "autowalk" then autoWalkCount = autoWalkCount + 1 end end
    local s = state.stats
    statsText.Text = string.format(
        "Playtime: %02d:%02d:%02d\nFPS: %d | Ping: %d ms | Players: %d\nRecorded: %d | AutoWalk runs: %d | Paths: %d\nMusic played: %d | Highest CP: %d\nFalls: %d",
        math.floor(t / 3600), math.floor(t % 3600 / 60), math.floor(t % 60),
        fps, okPing and math.floor(ping) or 0, #Players:GetPlayers(),
        s.totalRecorded, s.totalAutoWalk, autoWalkCount, s.totalMusicPlayed, getHighestCP(),
        state.playerFalls[player.Name] or 0)
    local why
    if fps < 30 then recommended, why = "MC Kentang", "low FPS, potato phone mode"
    elseif fps < 50 then recommended, why = "Siang", "medium FPS, keep effects light"
    else recommended, why = "Realis", "your FPS is high" end
    graphicsInfo.Text = "Current: " .. currentGraphic .. "\nRecommended: " .. recommended .. " (" .. why
        .. ")\nPotato phone? Pick MC Kentang: no shadows, no particles."
end
task.spawn(function()
    local tick_ = 0
    while alive do
        local began = os.clock()
        frameCount = 0
        task.wait(1)
        fps = math.floor(frameCount / math.max(os.clock() - began, 0.001) + 0.5)
        pcall(updateHomeStats)
        tick_ = tick_ + 1
        if tick_ % 3 == 1 and panel.Visible then pcall(refreshTopAntiJatuh) end
    end
end)

-- ============================================================
-- TOGGLE MENU + DRAG + RESIZE + SCALE
-- ============================================================
local function setScale(v)
    v = math.clamp(v, 0.5, 1.2)
    state.uiScale = v
    panelScale.Scale = v
    scaleFill.Size = UDim2.new((v - 0.5) / 0.7, 0, 1, 0)
    scaleLbl.Text = string.format("Scale: %d%%", math.floor(v * 100 + 0.5))
end
do
    local vp = workspace.CurrentCamera.ViewportSize
    local s = math.clamp(math.min((vp.X - 20) / CFG.PANEL_W, (vp.Y - 70) / CFG.PANEL_H, 1), 0.5, 1)
    setScale(s)
    panel.Position = UDim2.new(0.5, -CFG.PANEL_W * s / 2, 0, math.max(4, (vp.Y - 58 - CFG.PANEL_H * s) / 2))

    local btnStart, moved = nil, false
    draggable(dragBtn, function() btnStart = dragBtn.Position; moved = false end, function(d)
        if d.Magnitude > 8 and not state.btnHidden then moved = true end
        if moved then
            dragBtn.Position = UDim2.new(btnStart.X.Scale, btnStart.X.Offset + d.X, btnStart.Y.Scale, btnStart.Y.Offset + d.Y)
        end
    end, function() markDirty() end)
    dragBtn.MouseButton1Click:Connect(function()
        if moved then moved = false; return end
        panel.Visible = not panel.Visible
        state.menuOpen = panel.Visible
        if panel.Visible then
            panelScale.Scale = state.uiScale * 0.85
            cenchTween(panelScale, 0.3, { Scale = state.uiScale }, Enum.EasingStyle.Back)
            pcall(refreshTopAntiJatuh)
        end
    end)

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

    -- Skala diterapkan saat jari dilepas supaya slider tidak lari dari jari
    local scalePick = panelScale.Scale
    local function pick(x)
        local rel = math.clamp((x - scaleSlider.AbsolutePosition.X) / math.max(scaleSlider.AbsoluteSize.X, 1), 0, 1)
        scalePick = 0.5 + rel * 0.7
        scaleFill.Size = UDim2.new(rel, 0, 1, 0)
        scaleLbl.Text = string.format("Scale: %d%%", math.floor(scalePick * 100 + 0.5))
    end
    draggable(scaleSlider, function(input) pick(input.Position.X) end,
        function(_, input) pick(input.Position.X) end, function() setScale(scalePick) end)
end

-- AUTO SAVE: jalur dan CP per map, playlist dan setelan untuk semua map
-- Fitur yang mengubah posisi (Fly, Hide, Auto CP, Auto Fishing) sengaja tidak disimpan
cenchSavedToggles = { "ESP", "ESP Garis", "Aimlock Head", "Team Check", "Wall Check", "Anti-AFK", "Anti-Ragdoll",
    "Kick Immunity", "Auto Respawn", "Respawn to Highest CP", "AutoWalk Loop", "Auto CP Instant",
    "Tombol Mutar", "Grapple", "Alarm Admin", "No Fall Damage", "Motion Blur", "Auto Rejoin", "Dynamic Bar", "Shortcut Buttons" }
local DATA_FILE = "cench_data_" .. game.PlaceId .. ".json"
local USER_FILE = "cench_user.json"
local function persist()
    if not writefile then return end
    dirty = false
    pcall(function()
        local data = serializeData()
        data.playlist = nil
        writefile(DATA_FILE, HttpService:JSONEncode(data))
        writefile(USER_FILE, HttpService:JSONEncode({ playlist = state.playlist, volume = state.musicVolume,
            loop = state.musicLoop, btnSize = state.btnSize, btnHidden = state.btnHidden,
            btnX = dragBtn.Position.X.Offset, btnY = dragBtn.Position.Y.Offset,
            theme = currentGraphic, toggles = (function()
                local out = {}
                for _, title in ipairs(cenchSavedToggles) do
                    if cenchToggles[title] then out[title] = cenchToggles[title].get() end
                end
                return out
            end)() }))
    end)
end
cenchPersist = persist -- global supaya bisa dipanggil dari tab musik
local function readJson(file)
    if not (isfile and readfile and isfile(file)) then return nil end
    local ok, raw = pcall(readfile, file)
    if not ok then return nil end
    local good, data = pcall(function() return HttpService:JSONDecode(raw) end)
    if good and type(data) == "table" then return data, raw end
    pcall(writefile, file .. ".bak", raw) -- file rusak: simpan salinan sebelum tertimpa
    return nil
end
local function loadSaved()
    local _, raw = readJson(DATA_FILE)
    if raw then restoreText(raw) end
    local u = readJson(USER_FILE)
    if u then
        for _, item in ipairs(type(u.playlist) == "table" and u.playlist or {}) do
            if type(item) == "table" and type(item.title) == "string" and type(item.urls) == "table" then
                table.insert(state.playlist, item)
            end
        end
        if num(u.volume) then state.musicVolume = math.clamp(u.volume, 0, 10) end
        state.musicLoop = u.loop == true
        if num(u.btnSize) then state.btnSize = math.clamp(u.btnSize, 36, 100) end
        state.btnHidden = u.btnHidden == true
        if num(u.btnX) and num(u.btnY) then
            local vp = workspace.CurrentCamera.ViewportSize
            dragBtn.Position = UDim2.new(0, math.clamp(u.btnX, 0, math.max(0, vp.X - 36)),
                0, math.clamp(u.btnY, 0, math.max(0, vp.Y - 60)))
        end
    end
    if u and type(u.toggles) == "table" then
        for _, title in ipairs(cenchSavedToggles) do
            local v, t = u.toggles[title], cenchToggles[title]
            if type(v) == "boolean" and t and t.get() ~= v then t.set(v) end
        end
    end
    if u and type(u.theme) == "string" and u.theme ~= "Game default" then applyTheme(u.theme) end
    setBtnSize(state.btnSize); setBtnHidden(state.btnHidden, true); applyMenuButton()
    musicUI.refresh(); dirty = false
end
task.spawn(function() while alive do task.wait(2); if dirty then persist() end end end)

env.CenchUnload = function()
    if dirty then persist() end
    alive = false
    stopFly(); stopAutoCP(); stopRunningSafe(); stopMusic(); clearESP(); resetGraphics(); restoreJump()
    state.recording = false; state.autoWalkRec = false; state.carrying = false; state.fishEnabled = false
    local _, _, hum = getChar()
    if hum and state.speedOn then hum.WalkSpeed = CFG.BASE_SPEED end
    for _, fn in ipairs(cleanups) do pcall(fn) end
    for _, c in ipairs(connections) do c:Disconnect() end
    worldFolder:Destroy(); gui:Destroy(); notifyGui:Destroy()
end

-- ============================================================
-- BOOMBOX: copy ID audio + cek remote boombox
-- ============================================================
;(function()
    local page = pages["fitur terbaru"]
    section(page, "BOOMBOX / AUDIO ID", CYAN)
    local row = card(page, 32, WHITE)
    local box = textBox(row, "ID audio Roblox", { Size = UDim2.new(1, -12, 0, 24), Position = UDim2.new(0, 6, 0, 4) })
    local preview

    local function stopPreview()
        if preview then preview:Destroy(); preview = nil end
    end
    local function typedId()
        local id = box.Text:match("%d+")
        if not id then notify("Isi ID audio dulu") end
        return id
    end

    buttons(page, {
        { "TES (LOKAL)", WHITE, function()
            local id = typedId()
            if not id then return end
            stopPreview()
            preview = make("Sound", { SoundId = "rbxassetid://" .. id, Volume = 1 }, SoundService)
            preview:Play()
        end },
        { "STOP", WHITE, stopPreview },
        { "COPY ID", WHITE, function()
            local id = typedId()
            if id then copyText(id); notify("ID dicopy") end
        end },
    })
    buttons(page, {
        { "AMBIL ID YANG BUNYI", WHITE, function()
            local _, rp = getChar()
            if not rp then return end
            local best, bestDist
            for _, p in ipairs(Players:GetPlayers()) do
                if p ~= player and p.Character then
                    for _, d in ipairs(p.Character:GetDescendants()) do
                        if d:IsA("Sound") and d.IsPlaying and d.TimeLength > 10 then
                            local root = p.Character:FindFirstChild("HumanoidRootPart")
                            local dist = root and (root.Position - rp.Position).Magnitude
                            if dist and (not bestDist or dist < bestDist) then best, bestDist = d, dist end
                        end
                    end
                end
            end
            local id = best and best.SoundId:match("%d+")
            if id then box.Text = id; copyText(id); notify("ID dicopy: " .. id)
            else notify("Nggak ada boombox yang bunyi") end
        end },
        { "CEK BOOMBOX GW", WHITE, function()
            local char = getChar()
            local tool = char and char:FindFirstChildOfClass("Tool")
            if not tool then notify("Pegang boombox-nya dulu"); return end
            local out = { "Tool: " .. tool.Name }
            for _, d in ipairs(tool:GetDescendants()) do
                if d:IsA("RemoteEvent") or d:IsA("RemoteFunction") or d:IsA("LocalScript") then
                    table.insert(out, d.ClassName .. " " .. d:GetFullName())
                end
            end
            copyText(table.concat(out, "\n"))
            notify("Info boombox dicopy")
        end },
    })

    table.insert(cleanups, stopPreview)
end)()

-- ============================================================
-- ANTI KEPENTAL (hanya karakter sendiri)
-- ============================================================
;(function()
    local page = pages["fitur terbaru"]
    local on, safeCF = false, nil
    local MAX_SPEED, MAX_SPIN = 250, 30 -- belum dikalibrasi untuk map ini

    section(page, "BERTAHAN", CYAN)
    toggle(page, "Anti Kepental", "Rem lonjakan kecepatan, balik ke posisi aman.", false, function(v)
        on = v; safeCF = nil
    end)

    connect(RunService.Heartbeat, function()
        if not on or state.flyEnabled then return end
        local _, rp, hum = getChar()
        if not rp or not hum or hum.Health <= 0 then safeCF = nil; return end
        local speed = rp.AssemblyLinearVelocity.Magnitude
        local spin = rp.AssemblyAngularVelocity.Magnitude
        local limit = math.max(MAX_SPEED, hum.WalkSpeed * 2)
        if speed > limit or spin > MAX_SPIN then
            rp.AssemblyLinearVelocity = Vector3.zero
            rp.AssemblyAngularVelocity = Vector3.zero
            if safeCF and speed > limit then rp.CFrame = safeCF end
        elseif hum.FloorMaterial ~= Enum.Material.Air and speed < 80 then
            safeCF = rp.CFrame
        end
    end)

    connect(player.CharacterAdded, function() safeCF = nil end)
    table.insert(cleanups, function() on = false end)
end)()

-- ============================================================
-- TELEKINESIS v2 — NETWORKED, NO LOCAL VISUAL
-- ============================================================
;(function()
    local page = pages["fitur terbaru"]
    local TK = {
        on = false, mode = "Love", radius = 30, liftHeight = 8, formRadius = 6,
        spinSpeed = 1.2, maxParts = 50, maxSpeed = 40, flingPower = 220,
        held = {}, lastScan = 0, thread = nil,
    }
    local canClaimOwner = pcall(function()
        local _, rp = getChar()
        if rp then rp:SetNetworkOwner(player) end
    end)

    local function usable(part, origin)
        if not part:IsA("BasePart") or part.Anchored then return false end
        if part:IsDescendantOf(worldFolder) then return false end
        if part:IsDescendantOf(player.Character) then return false end
        if part:FindFirstAncestorOfClass("Tool") or part:FindFirstAncestorOfClass("Accessory") then return false end
        local model = part:FindFirstAncestorOfClass("Model")
        if model and model:FindFirstChildOfClass("Humanoid") then return false end
        if part.Size.Magnitude > 20 then return false end
        if (part.Position - origin).Magnitude > TK.radius then return false end
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= player and p.Character and part:IsDescendantOf(p.Character) then return false end
        end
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
        local k = (i - 1) / n
        if TK.mode == "Love" then
            local a = k * math.pi * 2 + t
            local x = 16 * math.sin(a) ^ 3
            local y = 13 * math.cos(a) - 5 * math.cos(2 * a) - 2 * math.cos(3 * a) - math.cos(4 * a)
            return Vector3.new(x / 16, y / 16, 0) * TK.formRadius
        elseif TK.mode == "Ring" then
            local a = k * math.pi * 2 + t
            return Vector3.new(math.cos(a), math.sin(a), 0) * TK.formRadius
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
    end
    local function release(part)
        if part and part.Parent then
            part.GravityScale = 1
            if canClaimOwner then pcall(function() part:SetNetworkOwner(nil) end) end
        end
    end

    connect(RunService.Heartbeat, function()
        if not TK.on then return end
        local _, rp = getChar()
        if not rp then return end
        if os.clock() - TK.lastScan > 2 then
            TK.lastScan = os.clock()
            scan(rp.Position)
            for _, part in ipairs(TK.held) do
                if not part.Parent then table.remove(TK.held, #TK.held) else claim(part) end
            end
        end
        local look = rp.CFrame.LookVector
        local base = CFrame.lookAt(rp.Position, rp.Position + Vector3.new(look.X, 0, look.Z))
        local turn = CFrame.Angles(0, TK.spinSpeed * os.clock(), 0)
        local center = base * CFrame.new(0, TK.liftHeight + TK.formRadius, -10) * turn
        for i, part in ipairs(TK.held) do
            if part.Parent and not part.Anchored then
                local goal = center:PointToWorldSpace(point(i, #TK.held, os.clock() * TK.spinSpeed))
                local move = (goal - part.Position) * 8
                if move.Magnitude > TK.maxSpeed then move = move.Unit * TK.maxSpeed end
                part.AssemblyLinearVelocity = move
                part.AssemblyAngularVelocity = Vector3.zero
            end
        end
    end)

    local function startTK()
        TK.on = true; TK.lastScan = 0
        notify("Telekinesis ON — networked")
    end
    local function stopTK()
        TK.on = false
        for _, part in ipairs(TK.held) do release(part) end
        table.clear(TK.held)
        notify("Telekinesis OFF")
    end

    -- FLING DETAH NOTE — networked, lempar part ke target
    local function flingAt(targetName)
        local target = Players:FindFirstChild(targetName)
        if not target then notify("Target not found: " .. targetName); return end
        local trp = playerRoot(target)
        local _, rp = getChar()
        if not (trp and rp) then notify("No target root"); return end
        scan(rp.Position)
        if #TK.held == 0 then notify("No loose parts nearby"); return end
        local count = math.min(#TK.held, 15)
        for i = 1, count do
            local part = TK.held[i]
            if part and part.Parent then
                claim(part)
                local dir = trp.Position - part.Position
                if dir.Magnitude < 1 then dir = Vector3.new(1, 0, 0) end
                dir = dir.Unit
                local vel = dir * TK.flingPower + Vector3.new(0, 25, 0)
                if vel.Magnitude > TK.maxSpeed * 4 then vel = vel.Unit * TK.maxSpeed * 4 end
                part.AssemblyLinearVelocity = vel
                part.GravityScale = 1
                task.wait(0.08)
            end
        end
        notify("Flinged " .. count .. " parts at " .. targetName)
    end

    section(page, "TELEKINESIS (NETWORKED)", PINK)
    infoCard(page, "Benda lepas diangkat, dibentuk, dan gerakannya KELIHATAN pemain lain. Networked via velocity + SetNetworkOwner. Nggak ada part dekoratif lokal.", 44, WHITE)

    toggle(page, "Telekinesis", "Angkat benda lepas di sekitar.", false, function(v)
        if v then startTK() else stopTK() end
    end)
    toggle(page, "Putar Bentuk", "Bentuk berputar pelan.", false, function(v) TK.spinSpeed = v and 1.2 or 0 end)
    buttons(page, {
        { "LOVE", PINK, function() TK.mode = "Love" end },
        { "LINGKARAN", WHITE, function() TK.mode = "Ring" end },
        { "HURUF I", WHITE, function() TK.mode = "I" end },
    })
    slider(page, "Cari radius", 10, 80, TK.radius, function(v) TK.radius = v end)
    slider(page, "Tinggi angkat", 2, 30, TK.liftHeight, function(v) TK.liftHeight = v end)
    slider(page, "Radius formasi", 2, 20, TK.formRadius, function(v) TK.formRadius = v end)
    slider(page, "Max part", 5, 100, TK.maxParts, function(v) TK.maxParts = v end)
    slider(page, "Max speed", 10, 200, TK.maxSpeed, function(v) TK.maxSpeed = v end)

    section(page, "FLING DETAH NOTE", RED)
    infoCard(page, "Lempar benda lepas ke target. Networked — kelihatan server. Target kena = damage/knockback dari physics.", 44, WHITE)
    local flingCard = card(page, 72, WHITE)
    local flingInput = textBox(flingCard, "Target player name...", {
        Size = UDim2.new(1, -16, 0, 26), Position = UDim2.new(0, 8, 0, 6)
    })
    button(flingCard, "FLING", RED, function()
        local name = flingInput.Text
        if name == "" then notify("Type target name"); return end
        task.spawn(flingAt, name)
    end, { Size = UDim2.new(0.5, -12, 0, 26), Position = UDim2.new(0, 8, 0, 39) })
    button(flingCard, "FLING NEAREST", GREEN, function()
        local _, rp = getChar()
        if not rp then return end
        local best, bestD = nil, math.huge
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= player then
                local prp = playerRoot(p)
                if prp then
                    local d = (prp.Position - rp.Position).Magnitude
                    if d < bestD then best, bestD = p, d end
                end
            end
        end
        if best then task.spawn(flingAt, best.Name) else notify("No player found") end
    end, { Size = UDim2.new(0.5, -12, 0, 26), Position = UDim2.new(0.5, 4, 0, 39) })
    slider(page, "Fling power", 80, 400, TK.flingPower, function(v) TK.flingPower = v end)

    infoCard(page, "Catatan: part anchored di map nggak bisa diangkat (butuh permission server). Part yang dipegang player lain atau part dengan Humanoid nggak ikut. Kalau part nggak gerak, cek Anchored — kalau true, game nge-lock.", 46, YEL)

    table.insert(cleanups, stopTK)
end)()

-- ============================================================
-- TELEKINESIS v3 + FLING + MATA LASER + AUTO KILL
-- Gabungan. Semua networked. Semua kena pemain.
-- ============================================================
;(function()
    local page = pages["fitur terbaru"]
    local canClaimOwner = pcall(function()
        local _, rp = getChar()
        if rp then rp:SetNetworkOwner(player) end
    end)

    -- ============================================================
    -- TELEKINESIS v3 — CINCIN MUTAR KENCANG, KENA SEMUA PEMAIN
    -- ============================================================
    local TK = {
        on = false,
        mode = "Ring",           -- "Ring" | "Love" | "I"
        radius = 40,             -- radius cari part
        formRadius = 8,          -- radius cincin
        spinSpeed = 3.5,         -- rad/s, kenceng
        maxParts = 80,
        maxSpeed = 200,
        killOnHit = true,        -- part yang kena pemain = damage
        damagePerHit = 100,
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
        if part.Size.Magnitude > 20 then return false end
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
        local k = (i - 1) / n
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
        part.CanCollide = true  -- biar kena pemain
        part.Massless = false
    end
    local function release(part)
        if part and part.Parent then
            part.GravityScale = 1
            part.CanCollide = true
            if canClaimOwner then pcall(function() part:SetNetworkOwner(nil) end) end
        end
    end

    -- damage semua pemain yang kena part telekinesis
    local function damageNearby()
        if not TK.killOnHit then return end
        local _, rp = getChar()
        if not rp then return end
        for _, part in ipairs(TK.held) do
            if part and part.Parent then
                for _, p in ipairs(Players:GetPlayers()) do
                    if p ~= player and p.Character then
                        local trp = playerRoot(p)
                        local thum = p.Character:FindFirstChildOfClass("Humanoid")
                        if trp and thum and thum.Health > 0 then
                            local d = (trp.Position - part.Position).Magnitude
                            if d < 4 then
                                -- coba TakeDamage dulu, fallback ke Health
                                pcall(function() thum:TakeDamage(TK.damagePerHit) end)
                                if thum.Health > 0 then
                                    pcall(function() thum.Health = thum.Health - TK.damagePerHit end)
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
        if os.clock() - TK.lastScan > 1 then
            TK.lastScan = os.clock()
            scan(rp.Position)
            for _, part in ipairs(TK.held) do
                if not part.Parent then table.remove(TK.held, #TK.held) else claim(part) end
            end
        end
        local look = rp.CFrame.LookVector
        local base = CFrame.lookAt(rp.Position, rp.Position + Vector3.new(look.X, 0, look.Z))
        local turn = CFrame.Angles(0, TK.spinSpeed * os.clock(), 0)
        local center = base * CFrame.new(0, TK.formRadius + 4, 0) * turn
        for i, part in ipairs(TK.held) do
            if part.Parent and not part.Anchored then
                local goal = center:PointToWorldSpace(point(i, #TK.held, os.clock() * TK.spinSpeed))
                local move = (goal - part.Position) * 10
                if move.Magnitude > TK.maxSpeed then move = move.Unit * TK.maxSpeed end
                part.AssemblyLinearVelocity = move
                part.AssemblyAngularVelocity = Vector3.zero
            end
        end
        damageNearby()
    end)

    local function startTK()
        TK.on = true; TK.lastScan = 0
        notify("Telekinesis ON — cincin mutar, kena semua")
    end
    local function stopTK()
        TK.on = false
        for _, part in ipairs(TK.held) do release(part) end
        table.clear(TK.held)
        notify("Telekinesis OFF")
    end

    -- ============================================================
    -- FLING DETAH NOTE — pake telekinesis, lempar ke target
    -- ============================================================
    local function flingAt(targetName)
        local target = Players:FindFirstChild(targetName)
        if not target then notify("Target not found: " .. targetName); return end
        local trp = playerRoot(target)
        local _, rp = getChar()
        if not (trp and rp) then notify("No target root"); return end
        scan(rp.Position)
        if #TK.held == 0 then notify("No loose parts nearby"); return end
        local count = math.min(#TK.held, 20)
        for i = 1, count do
            local part = TK.held[i]
            if part and part.Parent then
                claim(part)
                local dir = trp.Position - part.Position
                if dir.Magnitude < 1 then dir = Vector3.new(1, 0, 0) end
                dir = dir.Unit
                local vel = dir * 300 + Vector3.new(0, 30, 0)
                if vel.Magnitude > 450 then vel = vel.Unit * 450 end
                part.AssemblyLinearVelocity = vel
                part.AssemblyAngularVelocity = Vector3.zero
                part.GravityScale = 1
                part.CanCollide = true
                -- damage langsung ke target
                local thum = target.Character and target.Character:FindFirstChildOfClass("Humanoid")
                if thum and thum.Health > 0 then
                    pcall(function() thum:TakeDamage(100) end)
                    if thum.Health > 0 then
                        pcall(function() thum.Health = thum.Health - 100 end)
                    end
                end
                task.wait(0.05)
            end
        end
        notify("Flinged " .. count .. " parts at " .. targetName)
    end

    -- ============================================================
    -- MATA LASER v2 — part dari kepala, keluar, damage
    -- ============================================================
    local ML = {
        on = false,
        beamLength = 40,
        partCount = 4,
        flingSpeed = 300,
        scanRadius = 150,
        damagePerHit = 100,
        lastFling = 0,
        parts = {},
    }

    local function findAimTarget(rp)
        local _, _, hum = getChar()
        if not rp or not hum then return nil end
        local look = rp.CFrame.LookVector
        local origin = rp.Position + Vector3.new(0, 1.5, 0)
        local best, bestDot = nil, 0.92
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= player and p.Character then
                local trp = playerRoot(p)
                local thum = p.Character:FindFirstChildOfClass("Humanoid")
                if trp and thum and thum.Health > 0 then
                    local to = trp.Position - origin
                    local dist = to.Magnitude
                    if dist <= ML.scanRadius then
                        local dir = to.Unit
                        local dot = dir:Dot(look)
                        if dot > bestDot then
                            best, bestDot = p, dot
                        end
                    end
                end
            end
        end
        return best
    end

    local function makeLaserPart(i, head)
        local part = Instance.new("Part")
        part.Name = "Cench_Laser_" .. i
        part.Size = Vector3.new(0.5, 0.5, 2)
        part.Material = Enum.Material.Neon
        part.Color = Color3.fromRGB(255, 40, 40)
        part.Transparency = 0.2
        part.CanCollide = true
        part.CanQuery = false
        part.CanTouch = true
        part.Massless = false
        part.Anchored = false
        part.Parent = worldFolder
        if canClaimOwner then pcall(function() part:SetNetworkOwner(player) end) end
        part.GravityScale = 0
        -- posisi awal di depan kepala
        local offset = Vector3.new((i % 2 == 1 and -0.3 or 0.3), 0.1, -0.5)
        part.CFrame = head.CFrame * CFrame.new(offset)
        return part
    end

    local function clearLasers()
        for _, obj in ipairs(worldFolder:GetChildren()) do
            if obj.Name:sub(1, 12) == "Cench_Laser_" then
                obj:Destroy()
            end
        end
        table.clear(ML.parts)
    end

    local function spawnLasers()
        clearLasers()
        local c = getChar()
        if not c then return end
        local head = c:FindFirstChild("Head")
        if not head then return end
        for i = 1, ML.partCount do
            local part = makeLaserPart(i, head)
            if part then
                ML.parts[part] = { index = i, head = head }
            end
        end
    end

    local function flingLaserAt(target)
        if not target then return end
        local trp = playerRoot(target)
        if not trp then return end
        local count = 0
        for part in pairs(ML.parts) do
            if part and part.Parent then
                if canClaimOwner then pcall(function() part:SetNetworkOwner(player) end) end
                local dir = trp.Position - part.Position
                if dir.Magnitude < 1 then dir = Vector3.new(1, 0, 0) end
                dir = dir.Unit
                local vel = dir * ML.flingSpeed + Vector3.new(0, 20, 0)
                if vel.Magnitude > ML.flingSpeed * 1.5 then vel = vel.Unit * ML.flingSpeed * 1.5 end
                part.AssemblyLinearVelocity = vel
                part.AssemblyAngularVelocity = Vector3.zero
                part.GravityScale = 1
                part.CanCollide = true
                -- damage langsung
                local thum = target.Character and target.Character:FindFirstChildOfClass("Humanoid")
                if thum and thum.Health > 0 then
                    pcall(function() thum:TakeDamage(ML.damagePerHit) end)
                    if thum.Health > 0 then
                        pcall(function() thum.Health = thum.Health - ML.damagePerHit end)
                    end
                end
                count = count + 1
                ML.parts[part] = nil
                task.delay(3, function()
                    if part and part.Parent then part:Destroy() end
                end)
            end
        end
        if count > 0 then
            notify("Laser flinged " .. count .. " parts at " .. target.Name)
            task.delay(1, function()
                if ML.on then spawnLasers() end
            end)
        end
    end

    connect(RunService.Heartbeat, function()
        if not ML.on then return end
        local c, rp = getChar()
        if not (c and rp) then return end
        local head = c:FindFirstChild("Head")
        if not head then return end
        local look = rp.CFrame.LookVector
        local now = os.clock()
        if now - ML.lastFling > 1.0 then
            local target = findAimTarget(rp)
            if target then
                ML.lastFling = now
                flingLaserAt(target)
            end
        end
        for part, info in pairs(ML.parts) do
            if not part.Parent then
                ML.parts[part] = nil
            else
                local offset = Vector3.new((info.index % 2 == 1 and -0.3 or 0.3), 0.1, -0.5)
                local startPos = head.CFrame * CFrame.new(offset)
                local endPos = startPos.Position + look * ML.beamLength
                local mid = (startPos.Position + endPos) / 2
                local vel = (mid - part.Position) * 25
                if vel.Magnitude > 80 then vel = vel.Unit * 80 end
                part.AssemblyLinearVelocity = vel
                part.AssemblyAngularVelocity = Vector3.zero
            end
        end
    end)

    local function startML()
        ML.on = true
        spawnLasers()
        notify("Mata Laser ON — keluar dari kepala")
    end
    local function stopML()
        ML.on = false
        clearLasers()
        notify("Mata Laser OFF")
    end

    -- ============================================================
    -- AUTO KILL — langsung kill target (bukan cuma datangi)
    -- ============================================================
    local AK = {
        on = false,
        radius = 100,
        killSpeed = 500,
        lastKill = 0,
    }

    local function killTarget(target)
        if not target or not target.Character then return false end
        local thum = target.Character:FindFirstChildOfClass("Humanoid")
        if not thum or thum.Health <= 0 then return false end
        local _, rp = getChar()
        if not rp then return false end
        -- 1) coba TakeDamage langsung
        pcall(function() thum:TakeDamage(9999) end)
        if thum.Health <= 0 then return true end
        -- 2) fallback: set Health = 0
        pcall(function() thum.Health = 0 end)
        if thum.Health <= 0 then return true end
        -- 3) fallback: fling part ke target
        local trp = playerRoot(target)
        if trp then
            scan(rp.Position)
            for i = 1, math.min(#TK.held, 10) do
                local part = TK.held[i]
                if part and part.Parent then
                    claim(part)
                    local dir = (trp.Position - part.Position)
                    if dir.Magnitude < 1 then dir = Vector3.new(1, 0, 0) end
                    dir = dir.Unit
                    part.AssemblyLinearVelocity = dir * AK.killSpeed
                    part.GravityScale = 1
                    part.CanCollide = true
                end
            end
            -- teleport ke target
            moveRoot(rp, trp.CFrame + Vector3.new(0, 3, 0))
        end
        return false
    end

    connect(RunService.Heartbeat, function()
        if not AK.on then return end
        if os.clock() - AK.lastKill < 0.5 then return end
        local _, rp = getChar()
        if not rp then return end
        -- cari target terdekat
        local best, bestD = nil, AK.radius
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= player and p.Character then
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
    -- UI
    -- ============================================================
    section(page, "TELEKINESIS v3 (CINCIN MUTAR)", PINK)
    infoCard(page, "Semua puing diangkat, mutar kencang bentuk cincin di sekeliling karakter. Kena pemain = damage + kepental. Networked, kelihatan server.", 50, WHITE)
    toggle(page, "Telekinesis v3", "Cincin mutar kencang, kena semua pemain.", false, function(v)
        if v then startTK() else stopTK() end
    end)
    buttons(page, {
        { "CINCIN", PINK, function() TK.mode = "Ring" end },
        { "LOVE", WHITE, function() TK.mode = "Love" end },
        { "HURUF I", WHITE, function() TK.mode = "I" end },
    })
    slider(page, "Cari radius", 10, 100, TK.radius, function(v) TK.radius = v end)
    slider(page, "Radius cincin", 3, 25, TK.formRadius, function(v) TK.formRadius = v end)
    slider(page, "Spin speed", 1, 10, TK.spinSpeed, function(v) TK.spinSpeed = v end)
    slider(page, "Max part", 5, 150, TK.maxParts, function(v) TK.maxParts = v end)
    slider(page, "Max speed", 50, 400, TK.maxSpeed, function(v) TK.maxSpeed = v end)
    slider(page, "Damage per hit", 10, 500, TK.damagePerHit, function(v) TK.damagePerHit = v end)

    section(page, "FLING DETAH NOTE", RED)
    infoCard(page, "Lempar semua puing ke target. Langsung damage + kepental. Kelihatan server.", 50, WHITE)
    local flingCard = card(page, 72, WHITE)
    local flingInput = textBox(flingCard, "Target player name...", {
        Size = UDim2.new(1, -16, 0, 26), Position = UDim2.new(0, 8, 0, 6)
    })
    button(flingCard, "FLING", RED, function()
        local name = flingInput.Text
        if name == "" then notify("Type target name"); return end
        task.spawn(flingAt, name)
    end, { Size = UDim2.new(0.5, -12, 0, 26), Position = UDim2.new(0, 8, 0, 39) })
    button(flingCard, "FLING NEAREST", GREEN, function()
        local _, rp = getChar()
        if not rp then return end
        local best, bestD = nil, math.huge
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= player then
                local prp = playerRoot(p)
                if prp then
                    local d = (prp.Position - rp.Position).Magnitude
                    if d < bestD then best, bestD = p, d end
                end
            end
        end
        if best then task.spawn(flingAt, best.Name) else notify("No player found") end
    end, { Size = UDim2.new(0.5, -12, 0, 26), Position = UDim2.new(0.5, 4, 0, 39) })

    section(page, "MATA LASER v2", RED)
    infoCard(page, "Part laser keluar dari kepala, nembak ke target di garis bidik. Damage + kepental. Kelihatan server.", 50, WHITE)
    toggle(page, "Mata Laser", "Laser keluar dari kepala, auto fling ke target.", false, function(v)
        if v then startML() else stopML() end
    end)
    slider(page, "Panjang beam", 10, 100, ML.beamLength, function(v) ML.beamLength = v end)
    slider(page, "Jumlah part", 1, 8, ML.partCount, function(v) ML.partCount = v; if ML.on then spawnLasers() end end)
    slider(page, "Fling speed", 100, 500, ML.flingSpeed, function(v) ML.flingSpeed = v end)
    slider(page, "Scan radius", 30, 250, ML.scanRadius, function(v) ML.scanRadius = v end)
    slider(page, "Damage laser", 10, 500, ML.damagePerHit, function(v) ML.damagePerHit = v end)

    section(page, "AUTO KILL", RED)
    infoCard(page, "Langsung kill target terdekat. Coba TakeDamage, fallback Health=0, fallback fling part ke target.", 50, WHITE)
    toggle(page, "Auto Kill", "Langsung kill pemain terdekat.", false, function(v) AK.on = v end)
    slider(page, "Kill radius", 20, 300, AK.radius, function(v) AK.radius = v end)

    table.insert(cleanups, function()
        TK.on = false; ML.on = false; AK.on = false
        for _, part in ipairs(TK.held) do release(part) end
        table.clear(TK.held)
        clearLasers()
    end)
end)()

-- TAMPILAN V3 (kosmetik)
;(function()
    local TS = game:GetService("TweenService")
    local C = Color3.fromRGB
    local PUTIH, GELAP, KREM = C(245,245,250), C(10,10,16), C(248,238,210)
    -- atas, bawah, kartu, tombol, aksen, judul, kecil
    local T = {
        home = { C(48,22,96), C(8,6,18), C(34,24,62), C(72,48,140), C(170,130,255), "C E N C H", "Precision. Speed. Style." },
        horror = { C(70,28,16), C(12,5,4), C(32,14,10), C(205,18,24), C(240,40,40), "JANGAN MENOLEH", "DIA NUNGGU DI BELAKANGMU" },
        fishing = { C(150,198,222), C(222,206,170), C(14,52,78), C(28,98,132), C(120,215,240), "DERMAGA", "Lempar, tunggu, angkat." },
        extra = { C(84,124,132), C(20,38,46), C(38,66,76), C(66,106,112), C(120,220,170), "Soundbeats", "Musik dan lirik" },
        survival = { C(20,74,60), C(6,18,18), C(16,42,36), C(34,92,70), C(90,230,160), "SURVIVAL", "Gerak dan bertahan" },
        visual = { C(30,50,110), C(6,8,20), C(20,28,56), C(48,66,132), C(130,170,255), "LENSA", "Grafik dan tampilan" },
        ["fitur terbaru"] = { C(40,20,80), C(4,24,34), C(16,26,46), C(34,86,110), C(70,240,230), "NEON LAB", "Fitur paling baru" },
    }
    local function tema(id)
        return T[id] or { T.home[1], T.home[2], T.home[3], T.home[4], T.home[5], id:upper(), "CenchHub" }
    end

    local function b(p, sx, sy, w, h, warna, bulat, putar, tembus)
        local f = make("Frame", { AnchorPoint = Vector2.new(0.5,0.5), Position = UDim2.new(sx,0,sy,0),
            Size = UDim2.new(0,w,0,h), BackgroundColor3 = warna, Rotation = putar or 0,
            BackgroundTransparency = tembus or 0, Active = false }, p)
        if bulat then round(f, bulat) end
        return f
    end
    local function cincin(p, sx, sy, d, warna, tebal, tembus)
        local f = b(p, sx, sy, d, d, warna, 999, 0, 1)
        make("UIStroke", { Color = warna, Thickness = tebal, Transparency = tembus or 0 }, f)
        return f
    end
    local function kompas(p, sx, sy, d, warna)
        cincin(p, sx, sy, d, warna, 2, 0.2); cincin(p, sx, sy, d*0.72, warna, 1, 0.4)
        for i = 0, 3 do b(p, sx, sy, i < 2 and 3 or 1, d*(i < 2 and 1.2 or 0.9), warna, 2, i < 2 and i*90 or i*90-45) end
        b(p, sx, sy, d*0.18, d*0.18, warna, 2, 45)
    end
    local function jangkar(p, sx, sy, warna)
        local k = b(p, sx, sy, 1, 1, warna, nil, -20, 1)
        cincin(k, 0, -34, 14, warna, 4)
        b(k,0,0,6,58,warna,3); b(k,0,-16,32,5,warna,3)
        b(k,-14,21,30,6,warna,3,40); b(k,14,21,30,6,warna,3,-40)
        b(k,-25,11,10,10,warna,2,45); b(k,25,11,10,10,warna,2,45)
    end
    local function tali(p, x1, y1, x2, y2)
        for i = 0, 34 do
            local u = i/34
            b(p, x1+(x2-x1)*u, y1+(y2-y1)*u + math.sin(u*math.pi*2)*0.03, 20, 7, C(176,146,100), 4, 25)
        end
    end

    local layer = make("Frame", { Name = "TemaLatar", Size = UDim2.new(1,0,1,0), ClipsDescendants = true,
        Active = false, ZIndex = 1, BackgroundColor3 = C(255,255,255) }, panel)
    round(layer, 14)
    local gradLatar = make("UIGradient", { Rotation = 100 }, layer)
    bgImg.ImageTransparency = 1
    local sisi
    for _, o in ipairs(panel:GetChildren()) do
        if o.ClassName == "Frame" and o.ZIndex == 2 then sisi = o end
    end

    -- banner tiap tab
    for id, page in pairs(pages) do
        local t, horor = tema(id), id == "horror"
        local h = make("Frame", { Size = UDim2.new(1,0,0, horor and 100 or 76), LayoutOrder = -1000,
            BackgroundColor3 = C(255,255,255), ClipsDescendants = true }, page)
        round(h, 16)
        make("UIGradient", { Rotation = 20, Color = ColorSequence.new(t[5]:Lerp(GELAP,0.55), t[3]:Lerp(GELAP,0.4)) }, h)
        make("UIStroke", { Color = t[5], Thickness = 1, Transparency = 0.5 }, h)
        label(h, { Size = UDim2.new(1,-90,0,14), Position = UDim2.new(0,16,0,10), Text = t[7], TextSize = 10,
            TextColor3 = KREM, Font = Enum.Font.Gotham })
        label(h, { Size = UDim2.new(1,-90,0, horor and 62 or 40), Position = UDim2.new(0,16,0,28), Text = t[6],
            TextSize = horor and 30 or 24, TextColor3 = horor and KREM or PUTIH,
            Font = horor and Enum.Font.Oswald or Enum.Font.GothamBlack })
        if horor then
            for i = 0, 2 do b(h, 0.22, 0.52 + i*0.06, 190 - i*30, 4, t[5], 3, -7 + i*3, 0.25) end
            b(h,0.88,0.4,34,44,C(30,8,6),18); b(h,0.88,0.8,56,46,C(30,8,6),18)
            b(h,0.86,0.38,6,4,C(255,190,60),4); b(h,0.9,0.38,6,4,C(255,190,60),4)
        elseif id == "fishing" then kompas(h, 0.9, 0.5, 44, KREM)
        elseif id == "extra" then
            cincin(h,0.9,0.5,48,GELAP,9); cincin(h,0.9,0.5,28,GELAP,5); b(h,0.9,0.5,14,14,t[5],20)
        else
            b(h,0.9,0.5,46,46,t[5],999,0,0.15); cincin(h,0.9,0.5,62,t[5],1,0.4); b(h,0.9,0.5,16,16,PUTIH,3,45)
        end
    end

    local dicat = {}
    local function cat(o, t)
        if not (o:IsA("Frame") or o:IsA("TextButton")) then return end
        if o:IsA("TextButton") and o.Text == "" then return end
        local c = o.BackgroundColor3
        if c == WHITE then
            o.BackgroundColor3 = t[3]
            if o:IsA("Frame") then o.BackgroundTransparency = 0.12 end
        elseif c == CREAM or c == CYAN or c == ORANGE then o.BackgroundColor3 = t[4]
        else return end
        local k = o:FindFirstChildOfClass("UICorner")
        if k then k.CornerRadius = UDim.new(0, o:IsA("TextButton") and 999 or 14) end
        local s = o:FindFirstChildOfClass("UIStroke")
        if s then s.Color = t[5]:Lerp(PUTIH, 0.3); s.Transparency = 0.65 end
    end

    local sesi = 0
    local function hias(id)
        local t, jenis = tema(id), id
        sesi = sesi + 1
        local aku = sesi
        layer:ClearAllChildren()
        gradLatar = make("UIGradient", { Rotation = 100, Color = ColorSequence.new(t[1], t[2]) }, layer)
        round(layer, 14)
        header.BackgroundColor3 = t[3]
        if sisi then sisi.BackgroundColor3 = t[3]; sisi:ClearAllChildren(); round(sisi, 18); sisi.BackgroundTransparency = 0.15 end
        panel:FindFirstChildOfClass("UIStroke").Color = t[5]
        for k, btn in pairs(tabButtons) do
            btn.BackgroundColor3 = t[5]:Lerp(GELAP, 0.4)
            btn.BackgroundTransparency = k == id and 0 or 1
            local s = btn:FindFirstChildOfClass("UIStroke")
            if s then s.Transparency = 1 end
        end
        if pages[id] and not dicat[id] then
            dicat[id] = true
            for _, o in ipairs(pages[id]:GetDescendants()) do cat(o, t) end
            connect(pages[id].DescendantAdded, function(o) task.defer(cat, o, t) end)
        end

        if jenis == "fishing" then
            -- peta laut: kompas, tali, jangkar (bisa diganti file cench_bg_fishing.png di folder workspace)
            local f = "cench_bg_fishing.png"
            if isfile and customAsset and isfile(f) then
                make("ImageLabel", { Size = UDim2.new(1,0,1,0), BackgroundTransparency = 1,
                    Image = customAsset(f), ScaleType = Enum.ScaleType.Crop }, layer)
            else
                kompas(layer,0.08,0.9,64,C(30,80,120)); kompas(layer,0.93,0.3,52,C(30,80,120))
                kompas(layer,0.62,0.06,58,C(30,80,120))
                tali(layer,0,0.1,0.5,0); tali(layer,0.45,1,1,0.72); jangkar(layer,0.92,0.86,C(40,120,130))
            end
        elseif jenis == "horror" then
            make("Frame", { Size = UDim2.new(1,0,0,6), BackgroundColor3 = C(125,0,8) }, layer)
        elseif jenis == "extra" then
            b(layer,0.15,0.9,260,260,C(40,110,80),999,0,0.6); b(layer,0.9,0.1,220,220,C(40,90,140),999,0,0.6)
        else
            local d = b(layer,0.6,0.95,520,520,t[5]:Lerp(GELAP,0.5),999,0,0.35)
            make("UIStroke", { Color = t[5]:Lerp(PUTIH,0.5), Thickness = 3, Transparency = 0.4 }, d)
            for i = 1, 5 do
                local batu = b(layer, ({0.06,0.3,0.78,0.94,0.55})[i], 0.3 + (i%3)*0.24, 14+i*4, 12+i*3, t[3], 5, i*37)
                make("UIStroke", { Color = t[5], Transparency = 0.5 }, batu)
                TS:Create(batu, TweenInfo.new(3+i*0.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
                    { Position = batu.Position + UDim2.new(0,0,0,-14), Rotation = i*37 + 25 }):Play()
            end
        end

        if jenis == "horror" or jenis == "fishing" then
            task.spawn(function()
                while alive and sesi == aku do
                    if panel.Visible then
                        local x = math.random()
                        local f, tujuan, lama
                        if jenis == "horror" then
                            f = b(layer, x, 0, math.random(3,6), math.random(10,26), C(150,0,12), 6)
                            tujuan, lama = { Position = UDim2.new(x,0,1.1,0) }, 2.2
                        else
                            local d = math.random(4,11)
                            f = cincin(layer, x, 1.05, d, PUTIH, 1.5, 0.2)
                            tujuan, lama = { Position = UDim2.new(x,0,-0.05,0) }, 5
                        end
                        local tw = TS:Create(f, TweenInfo.new(lama, Enum.EasingStyle.Quad, Enum.EasingDirection.In), tujuan)
                        tw.Completed:Connect(function() f:Destroy() end)
                        tw:Play()
                    end
                    task.wait(0.4)
                end
            end)
        end
    end

    -- suara klik
    local klik = make("Sound", { SoundId = "rbxasset://sounds/clickfast.wav", Volume = 0.6 }, SoundService)
    local function bunyi(o)
        if o:IsA("TextButton") then connect(o.Activated, function() SoundService:PlayLocalSound(klik) end) end
    end
    for _, o in ipairs(gui:GetDescendants()) do bunyi(o) end
    connect(gui.DescendantAdded, bunyi)

    local lama = selectTab
    selectTab = function(id) lama(id); hias(id) end
    table.insert(cleanups, function() sesi = sesi + 1; klik:Destroy() end)
end)()

-- FITUR: auto fish, tombol freecam, mode pindah, clone avatar, lirik
;(function()
    local function bulat(teks, y, cb)
        local btn = button(gui, teks, Color3.fromRGB(30,26,52), cb, { Size = UDim2.new(0,70,0,70),
            Position = UDim2.new(1,-180,0.5,y), Visible = false, TextWrapped = true })
        round(btn, 999)
        return btn
    end

    -- AUTO FISH
    local fishing, jeda, sesi = false, 6, 0
    local function joran()
        local c = player.Character
        for _, box in ipairs({ c, player:FindFirstChildOfClass("Backpack") }) do
            for _, t in ipairs(box and box:GetChildren() or {}) do
                local n = t.Name:lower()
                if t:IsA("Tool") and (n:find("rod") or n:find("pancing") or n:find("fish")) then return t end
            end
        end
    end
    section(pages.fishing, "AUTO FISH", CYAN)
    toggle(pages.fishing, "Auto Fish", "Pakai joran, lempar dan tarik otomatis.", false, function(v)
        fishing = v; sesi = sesi + 1
        local aku = sesi
        if not v then return end
        task.spawn(function()
            while alive and fishing and sesi == aku do
                local t, _, _, hum = joran(), getChar()
                _, _, hum = getChar()
                if t and hum and hum.Health > 0 then
                    if t.Parent ~= player.Character then hum:EquipTool(t); task.wait(0.5) end
                    t:Activate()
                    task.wait(jeda)
                    if fishing and sesi == aku then t:Activate() end
                else notify("Joran nggak ketemu") ; task.wait(4) end
                task.wait(1.5)
            end
        end)
    end)
    slider(pages.fishing, "Lama nunggu ikan (detik)", 2, 30, jeda, function(v) jeda = v end)

    -- TOMBOL FREECAM + MODE PINDAH (matikan = pindah ke posisi kamera)
    local cam = cenchToggles["Freecam"]
    local modePindah = false
    local tFree = bulat("FREECAM", -10, function() modePindah = false; cam.set(not cam.get()) end)
    local tPindah = bulat("PINDAH", 70, function()
        if not cam.get() then cam.set(true); modePindah = cam.get(); return end
        local titik = workspace.CurrentCamera.CameraSubject
        local tujuan = modePindah and titik and titik:IsA("BasePart") and titik.Position
        cam.set(false); modePindah = false
        local _, rp = getChar()
        if tujuan and rp then moveRoot(rp, rp.CFrame.Rotation + tujuan); notify("Pindah") end
    end)
    task.spawn(function()
        while alive do
            task.wait(0.2)
            local on = cam.get()
            if not on then modePindah = false end
            tFree.Text = on and not modePindah and "FREECAM ON" or "FREECAM"
            tPindah.Text = on and modePindah and "TARUH DI SINI" or "PINDAH"
        end
    end)
    toggle(pages.plus, "Tombol Freecam", "Tombol on/off di layar.", false, function(v) tFree.Visible = v end)
    toggle(pages.plus, "Mode Pindah", "Terbang, matikan, badan pindah ke situ.", false, function(v) tPindah.Visible = v end)

    -- CLONE AVATAR (tampil di layar sendiri; respawn = balik normal)
    local page = pages["fitur terbaru"]
    local function tempel(char, acc)
        local h = acc:FindFirstChild("Handle")
        if not h then return end
        local a = h:FindFirstChildOfClass("Attachment")
        local pasangan
        for _, d in ipairs(char:GetDescendants()) do
            if a and d:IsA("Attachment") and d.Name == a.Name and d.Parent.Parent == char then pasangan = d; break end
        end
        local bagian = pasangan and pasangan.Parent or char:FindFirstChild("Head")
        for _, d in ipairs(h:GetChildren()) do if d:IsA("JointInstance") or d:IsA("WeldConstraint") then d:Destroy() end end
        h.CanCollide, h.Massless, h.Anchored = false, true, false
        acc.Parent = char
        make("Weld", { Part0 = bagian, Part1 = h, C0 = pasangan and pasangan.CFrame or CFrame.new(),
            C1 = a and a.CFrame or CFrame.new() }, h)
    end
    local function clone(nama)
        local char, _, hum = getChar()
        if not hum then return end
        local ok, model = pcall(function()
            local p = Players:FindFirstChild(nama)
            local uid = p and p.UserId or Players:GetUserIdFromNameAsync(nama)
            return Players:CreateHumanoidModelFromDescription(Players:GetHumanoidDescriptionFromUserId(uid), hum.RigType)
        end)
        if not ok then notify("Gagal ambil avatar: " .. nama); return end
        for _, o in ipairs(char:GetChildren()) do
            if o:IsA("Accessory") or o:IsA("Shirt") or o:IsA("Pants") or o:IsA("ShirtGraphic")
                or o:IsA("BodyColors") or o:IsA("CharacterMesh") then o:Destroy() end
        end
        for _, o in ipairs(model:GetChildren()) do
            local punyaku = char:FindFirstChild(o.Name)
            if o:IsA("Accessory") then pcall(tempel, char, o)
            elseif o:IsA("Shirt") or o:IsA("Pants") or o:IsA("ShirtGraphic") or o:IsA("BodyColors")
                or o:IsA("CharacterMesh") then o.Parent = char
            elseif o:IsA("BasePart") and punyaku and punyaku:IsA("BasePart") and o.Name ~= "HumanoidRootPart" then
                punyaku.Color = o.Color
                if o:IsA("MeshPart") and punyaku:IsA("MeshPart") then
                    pcall(function() punyaku:ApplyMesh(o); punyaku.TextureID = o.TextureID end)
                end
                if o.Name == "Head" then
                    for _, d in ipairs(punyaku:GetChildren()) do
                        if d:IsA("Decal") or d:IsA("SpecialMesh") or d:IsA("SurfaceAppearance") then d:Destroy() end
                    end
                    for _, d in ipairs(o:GetChildren()) do
                        if d:IsA("Decal") or d:IsA("SpecialMesh") or d:IsA("SurfaceAppearance") then d.Parent = punyaku end
                    end
                end
            end
        end
        model:Destroy()
        notify("Avatar disalin: " .. nama)
    end
    section(page, "CLONE AVATAR", CYAN)
    local c = card(page, 36, WHITE)
    local isi = textBox(c, "Username / nama pemain...", { Size = UDim2.new(1,-16,0,26), Position = UDim2.new(0,8,0,5) })
    buttons(page, { { "CLONE", GREEN, function()
        local teks = isi.Text:gsub("%s+", "")
        local p = findPlayer(teks)
        if teks ~= "" then task.spawn(clone, p and p.Name or teks) end
    end } })

    -- LIRIK SINKRON dari lrclib.net
    local on, baris, pesan, minta = false, {}, "Putar lagu dulu", 0
    local judul = ""
    local kartu = card(pages.extra, 96, WHITE)
    kartu.Parent.LayoutOrder = -900
    local function teksBaris(y, tinggi, ukuran, warna)
        return label(kartu, { Size = UDim2.new(1,-20,0,tinggi), Position = UDim2.new(0,10,0,y), Text = "",
            TextSize = ukuran, TextColor3 = warna, TextXAlignment = Enum.TextXAlignment.Center })
    end
    local lalu, kini, nanti = teksBaris(6,20,11,SUB), teksBaris(28,38,16,TEXT), teksBaris(70,20,11,SUB)
    local layar = label(gui, { Size = UDim2.new(0,360,0,36), Position = UDim2.new(0.5,-180,1,-108), Text = "",
        TextSize = 15, TextStrokeTransparency = 0.2, TextXAlignment = Enum.TextXAlignment.Center, Visible = false })
    local function cariLirik()
        minta = minta + 1
        local aku = minta
        baris, pesan = {}, "Nyari lirik..."
        if judul == "" then pesan = "Putar lagu dulu"; return end
        local q = judul:gsub("%b()", ""):gsub("%b[]", ""):gsub("|.*", "")
        for _, k in ipairs({ "[Oo]fficial", "[Mm]usic [Vv]ideo", "[Ll]yrics?", "[Vv]ideo", "[Aa]udio" }) do q = q:gsub(k, "") end
        task.spawn(function()
            local body = httpGet("https://lrclib.net/api/search?q=" .. HttpService:UrlEncode(q))
            local ok, hasil = pcall(function() return HttpService:JSONDecode(body) end)
            local t0 = os.clock()
            while state.musicLoading and os.clock() - t0 < 20 do task.wait(0.3) end
            if aku ~= minta then return end
            local panjang = state.musicSound and state.musicSound.TimeLength or 0
            local pilih, beda = nil, math.huge
            for _, x in ipairs(ok and type(hasil) == "table" and hasil or {}) do
                if type(x.syncedLyrics) == "string" then
                    local d = panjang > 0 and math.abs((x.duration or 0) - panjang) or 0
                    if d < beda then pilih, beda = x, d end
                end
            end
            if not pilih then pesan = "Di musik ini nggak ada liriknya, bang/kak"; return end
            for m, s, isiBaris in pilih.syncedLyrics:gmatch("%[(%d+):([%d%.]+)%]([^\n]*)") do
                table.insert(baris, { t = tonumber(m)*60 + tonumber(s), s = isiBaris })
            end
        end)
    end
    local putarLama = playMusic
    playMusic = function(track, list, i)
        judul = track.title
        putarLama(track, list, i)
        if on then cariLirik() end
    end
    toggle(pages.extra, "Lirik", "Lirik jalan ngikutin lagu.", false, function(v)
        on = v; layar.Visible = v; kartu.Parent.Visible = v
        if v then cariLirik() end
    end)
    kartu.Parent.Visible = false
    task.spawn(function()
        while alive do
            task.wait(0.1)
            if on then
                local s = state.musicSound
                local pos, n = s and s.TimePosition or 0, 0
                for i, x in ipairs(baris) do if x.t <= pos then n = i end end
                local function ambil(i) return baris[i] and baris[i].s or "" end
                lalu.Text, nanti.Text = ambil(n-1), ambil(n+1)
                kini.Text = #baris == 0 and pesan or ambil(n)
                layar.Text = s and kini.Text or ""
            end
        end
    end)
    table.insert(cleanups, function() fishing = false; on = false end)
end)()

-- INIT
selectTab("home")
refreshSavedList()
musicUI.refresh()
refreshCPButtons()
refreshTopAntiJatuh()
loadSaved()

connect(player.CharacterAdded, function(char)
    stopFly()
    state.fallRecovering = false; jumpDefaults = nil
    local rp = char:WaitForChild("HumanoidRootPart", 10)
    task.wait(0.5)
    if rp and state.autoRespawn and getHighestCP() > 0 then
        local cf = getRespawnTarget()
        if cf then moveRoot(rp, cf + Vector3.new(0, 4, 0)) end
    end
end)
