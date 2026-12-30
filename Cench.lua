-- Cench Tools v28 | Dark Card UI + HOROR | satu file, client-side (Delta / Codex)
-- v28: tambah tab HOROR (ESP ungu killer, Killer Mode auto-kill pisau,
--      Grafik Horor, Refleksi Glass) + tombol FLING brutal + preset Horor.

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
    -- HOROR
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
    -- HOROR
    hororEspOn = false, killerMode = false, killerThread = nil,
    flingActive = false, flingThread = nil,
    hororGfxOn = false, refleksiOn = false, refleksiSaved = {},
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

-- HOROR PURE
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
-- HOROR PURE END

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

-- ANTI AFK
local function antiAfkClick()
    if state.antiAfk then
        pcall(function() VirtualUser:CaptureController(); VirtualUser:ClickButton1(Vector2.new(0, 0)) end)
    end
end
task.spawn(function() while alive do task.wait(25); antiAfkClick() end end)
connect(player.Idled, antiAfkClick)

-- ESP (lama: semua merah)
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

-- ============================================================
-- HOROR: ESP UNGU KILLER + ESP MERAH BIASA
-- ============================================================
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

-- ============================================================
-- HOROR: KILLER MODE (auto-kejar + auto-tusuk pisau)
-- ============================================================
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

-- ============================================================
-- HOROR: FLING BRUTAL (1 tombol + analog)
-- ============================================================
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

-- ============================================================
-- HOROR: GRAFIK + REFLEKSI
-- ============================================================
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

-- FLING BUTTON (ngambang, kiri bawah)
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

-- ============================================================
-- HOROR TAB (di sidebar)
-- ============================================================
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
    infoCard(hororPage, "Tombol FLING ada di kiri bawah. Tahan + arahin analog/WASD. Lepas = berhenti. Velocity brutal + spin + trail.", 46, WHITE)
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

-- ============================================================
-- PRESET GRAFIS: tambah "Horor"
-- ============================================================
do
    -- sisipkan preset Horor ke PRESETS (setelah "Malam")
    local hororPreset = { "Horor", "Dark horror mood. Shadows, red tint, bloom.", 0, 1.2, true,
        { 180, 60, 60 }, 0.1, 0.45, 0.8 }
    local inserted = false
    for i, p in ipairs(PRESETS) do
        if p[1] == "Malam" then table.insert(PRESETS, i + 1, hororPreset); inserted = true; break end
    end
    if not inserted then table.insert(PRESETS, hororPreset) end
    -- tombol preset Horor di HOME
    local hb = button(pages.home, "Horor (dark + shadow)", HOROR, function() applyTheme("Horor") end,
        { Size = UDim2.new(1, 0, 0, 32), LayoutOrder = 900, TextSize = 11 })
    make("UIPadding", { PaddingLeft = UDim.new(0, 8) }, hb)
end

-- ============================================================
-- SISA: CHECKPOINT, RECORD, FISHING, VISUAL, UTILITY, EXTRA, TOMBOL PINTAS,
-- DASHBOARD, TOGGLE MENU, SAVE/LOAD, UNLOAD, INIT
-- (identik dengan file lo yang sudah ada, tidak diubah)
-- ============================================================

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
cenchClearMarker = function() setMarker(nil) end
capture = function(getRoot, frames, isActive, noRollback)
    local rec = { frames = frames, commit = 0, cp = 0, paused = false, stable = 0, t = 0 }
    local lastTime, lastPos = os.clock(), nil
    while isActive() do
        local root, hum = getRoot()
        local now = os.clock()
        local dt = math.min(now - lastTime, 0.2)
        lastTime = now
        local pos = root and root.Position
        local safe = rec.frames[rec.commit]
        local gone = not pos or (hum and hum.Health <= 0)
        local fell = not noRollback and (gone or pos.Y < CFG.FALL_Y
            or (lastPos and (pos - lastPos).Magnitude > 25)
            or (safe and pos.Y < safe.y - CFG.DROP_FALL))
        lastPos = pos
        local skip = noRollback and gone
        local sample = { fell = fell, dt = dt }
        if not fell and not skip then
            local st = hum and hum:GetState()
            sample.vy = root.AssemblyLinearVelocity.Y
            sample.cp = cpAt(pos)
            sample.frame = { pos = pos, x = pos.X, y = pos.Y, z = pos.Z, look = root.CFrame.LookVector,
                jumped = st == Enum.HumanoidStateType.Jumping or st == Enum.HumanoidStateType.Freefall }
        end
        local wasPaused = rec.paused
        local result = not skip and recStep(rec, sample, getHighestCP() > 0)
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
    cenchClearMarker()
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
    cenchClearMarker()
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
    if carrier then state.carryLast = os.clock() end
    if carrier and not state.carrying then
        state.carrying = true; state.carryTarget = carrier; state.carryFrames = {}
        notify("CARRY DETECTED: " .. carrier .. " - AUTO REC!")
        state.carryThread = task.spawn(capture, ownRoot, state.carryFrames, function() return state.carrying end, true)
    elseif not carrier and state.carrying and os.clock() - state.carryLast > 1.5 then
        state.carrying = false
        if state.carryThread then task.cancel(state.carryThread); state.carryThread = nil end
        if #state.carryFrames >= 2 then
            local key, n = "CARRIED_" .. state.carryTarget, 2
            while state.saved[key] do key = "CARRIED_" .. state.carryTarget .. "_" .. n; n = n + 1 end
            saveEntry(key, "autowalk", state.carryFrames, state.carryTarget)
            cenchClearMarker()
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
do
    local startY
    connect(RunService.Heartbeat, function()
        local _, rp, hum = getChar()
        if not (rp and hum) or hum.Health <= 0 or not state.autoRespawn or state.flyEnabled or state.carrying
            or state.hidden or hum:GetState() ~= Enum.HumanoidStateType.Freefall
            or rp.AssemblyLinearVelocity.Y > -10 then startY = nil; return end
        startY = startY or rp.Position.Y
        if startY - rp.Position.Y > 40 then
            local cf, name = getRespawnTarget()
            if cf then
                startY = nil
                moveRoot(rp, cf + Vector3.new(0, 4, 0))
                notify("Fell! Respawned to " .. name)
            end
        end
    end)
end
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

-- COPY AVATAR
local function copyAvatar(name)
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
fetchTrack = function(track)
    if track.file and isfile and customAsset and isfile(track.file) then
        local ok, id = pcall(customAsset, track.file)
        if ok then return id end
    end
    local reason = "No audio link"
    if #track.urls == 0 and track.query then
        local body, err = httpGet(CFG.MUSIC_API_BASE .. "?q=" .. HttpService:UrlEncode(track.query)
            .. "&apikey=" .. HttpService:UrlEncode(CFG.MUSIC_API_KEY))
        if not body then return nil, "Music API failed: " .. tostring(err):sub(1, 60) end
        local ok, decoded = pcall(function() return HttpService:JSONDecode(body) end)
        local found = ok and parseTracks(decoded)[1]
        if not found then return nil, "Not found: " .. track.title end
        track.urls, track.thumb = found.urls, found.thumb
        markDirty()
    end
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
        local url = CFG.MUSIC_API_BASE .. "?q=" .. HttpService:UrlEncode(query)
            .. "&apikey=" .. HttpService:UrlEncode(CFG.MUSIC_API_KEY)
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
}
local themeFx, hiddenFx, disabledFx = {}, {}, {}
local PRESETS = {
    { "Realis", "Afternoon light, shadows and soft bloom. For strong phones.", 15, 2.5, true, { 255, 250, 245 }, 0.15, 0.30, 0.25 },
    { "MC Kentang", "No shadows, no particles. Best for low-end phones.", 12, 1.5, false, { 255, 255, 255 }, -0.2, 0.1, 0 },
    { "Sakura", "Pink mood with glowing bloom. Medium to strong phones.", 14, 2, true, { 255, 190, 210 }, 0.1, 0.3, 0.7 },
    { "Senja", "Golden sunset with sun rays.", 17.6, 2.2, true, { 255, 214, 180 }, 0.18, 0.32, 0.45 },
    { "Malam", "Blue night. Darker view.", 0, 2, true, { 150, 170, 255 }, 0, 0.25, 0.2 },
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
local statTiles = {}
do
    local c = card(home, 64, Color3.new(1, 1, 1))
    local shine = make("UIGradient", { Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(60, 44, 130)), ColorSequenceKeypoint.new(0.5, Color3.fromRGB(150, 90, 230)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(60, 44, 130)) }) }, c)
    connect(RunService.RenderStepped, function()
        if panel.Visible and state.tab == "home" then shine.Offset = Vector2.new((os.clock() * 0.35) % 2 - 1, 0) end
    end)
    local avatar = make("ImageLabel", { Size = UDim2.new(0, 48, 0, 48), Position = UDim2.new(0, 8, 0, 8),
        BackgroundColor3 = CREAM }, c)
    round(avatar, 24)
    make("UIStroke", { Color = YEL, Thickness = 2 }, avatar)
    label(c, { Size = UDim2.new(1, -74, 0, 22), Position = UDim2.new(0, 66, 0, 10), Text = "Hi, " .. player.DisplayName,
        Font = Enum.Font.GothamBlack, TextSize = 16, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd })
    label(c, { Size = UDim2.new(1, -74, 0, 22), Position = UDim2.new(0, 66, 0, 33),
        Text = "Tap C to open or close. Drag the header to move.", TextSize = 9 })
    task.spawn(function()
        local ok, image = pcall(function()
            return Players:GetUserThumbnailAsync(player.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
        end)
        if ok and avatar.Parent then avatar.Image = image end
    end)
end
do
    local b = buttons(home, { { "ANALISIS MAP", Color3.new(1, 1, 1), function() cenchAnalyze() end } }, 40)[1]
    b.TextSize = 13
    make("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(32, 140, 180), Color3.fromRGB(130, 70, 200)) }, b)
    local stroke = panel:FindFirstChildOfClass("UIStroke")
    stroke.Color = Color3.new(1, 1, 1); stroke.Thickness = 2
    local glow = make("UIGradient", { Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, YEL),
        ColorSequenceKeypoint.new(0.5, Color3.fromRGB(80, 220, 255)), ColorSequenceKeypoint.new(1, YEL) }) }, stroke)
    connect(RunService.RenderStepped, function(dt)
        if panel.Visible then glow.Rotation = (glow.Rotation + dt * 60) % 360 end
    end)
end
section(home, "MENU CEPAT", YEL)
do
    local items = {
        { "SURVIVAL", "Speed, fly, CP", "survival", Color3.fromRGB(104, 76, 214) },
        { "RECORD", "AutoWalk", "record", Color3.fromRGB(34, 128, 98) },
        { "VISUAL", "ESP, tema", "visual", Color3.fromRGB(36, 110, 172) },
        { "PLUS", "Koin, noclip", "plus", Color3.fromRGB(176, 72, 112) },
        { "MUSIK", "Playlist", "extra", Color3.fromRGB(178, 112, 36) },
        { "HOROR", "Killer, ESP ungu", "horor", Color3.fromRGB(120, 30, 40) },
    }
    order = order + 1
    local grid = make("Frame", { Size = UDim2.new(1, 0, 0, 116), BackgroundTransparency = 1, LayoutOrder = order }, home)
    make("UIGridLayout", { CellSize = UDim2.new(1 / 3, -5, 0, 54), CellPadding = UDim2.new(0, 6, 0, 6),
        SortOrder = Enum.SortOrder.LayoutOrder }, grid)
    for i, d in ipairs(items) do
        local b = button(grid, "", Color3.new(1, 1, 1), function() selectTab(d[3]) end, { LayoutOrder = i })
        make("UIGradient", { Rotation = 35, Color = ColorSequence.new(d[4], d[4]:Lerp(Color3.new(0, 0, 0), 0.6)) }, b)
        label(b, { Size = UDim2.new(1, -16, 0, 20), Position = UDim2.new(0, 9, 0, 8), Text = d[1],
            Font = Enum.Font.GothamBlack, TextSize = 13 })
        label(b, { Size = UDim2.new(1, -16, 0, 14), Position = UDim2.new(0, 9, 0, 31), Text = d[2], TextSize = 9 })
    end
end
section(home, "DASHBOARD", YEL)
for _, defs in ipairs({
    { { "fps", "FPS" }, { "ping", "PING" }, { "players", "PLAYERS" }, { "time", "PLAYTIME" } },
    { { "cp", "TOP CP" }, { "falls", "FALLS" }, { "paths", "PATHS" }, { "runs", "WALK RUNS" } },
}) do
    order = order + 1
    local row = make("Frame", { Size = UDim2.new(1, 0, 0, 48), BackgroundTransparency = 1, LayoutOrder = order }, home)
    for i, d in ipairs(defs) do
        local tile = make("Frame", { Size = UDim2.new(0.25, -5, 0, 46), Position = UDim2.new((i - 1) * 0.25, i > 1 and 2 or 0, 0, 0),
            BackgroundColor3 = WHITE }, row)
        border(tile)
        local accent = make("Frame", { Size = UDim2.new(1, -24, 0, 3), Position = UDim2.new(0, 12, 0, 1),
            BackgroundColor3 = ({ YEL, GREEN, Color3.fromRGB(70, 160, 220), Color3.fromRGB(230, 160, 60) })[i] }, tile)
        round(accent, 2)
        statTiles[d[1]] = label(tile, { Size = UDim2.new(1, -4, 0, 22), Position = UDim2.new(0, 2, 0, 5), Text = "-",
            Font = Enum.Font.GothamBlack, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Center })
        label(tile, { Size = UDim2.new(1, -4, 0, 12), Position = UDim2.new(0, 2, 0, 29), Text = d[2], TextSize = 8,
            TextColor3 = SUB, TextXAlignment = Enum.TextXAlignment.Center })
    end
end

section(home, "GRAPHICS", PINK)
local graphicsInfo = infoCard(home, "Current: Game default. Measuring FPS...", 46, WHITE)
local recommended = "MC Kentang"
do
    local defs = {}
    for i = 1, #PRESETS do
        local name = PRESETS[i][1]
        table.insert(defs, { name, name == "MC Kentang" and GREEN or CYAN, function() applyTheme(name) end })
    end
    table.insert(defs, { "Default", WHITE, function() applyTheme("Game default") end })
    for i = 1, #defs, 4 do
        buttons(home, { defs[i], defs[i + 1], defs[i + 2], defs[i + 3] }, 30)
    end
end
buttons(home, { { "USE RECOMMENDED", ORANGE, function() applyTheme(recommended) end } })
local currentGraphic, fps = "Game default", 0
table.insert(setThemeStatus, function(name) currentGraphic = name; markDirty() end)

section(home, "MENU & SHORTCUT", PINK)
cenchShortcutRow = make("Frame", { Size = UDim2.new(0, 258, 0, 36), Position = UDim2.new(0.5, -129, 1, -60),
    BackgroundTransparency = 1, Visible = false }, gui)
toggle(home, "Shortcut Buttons", "FLY, ESP and AIM buttons on screen.", false,
    function(v) cenchShortcutRow.Visible = v end)
local setBtnHidden = toggle(home, "Hide Button", "Invisible and locked in place. Tap the spot to open.", false,
    function(v) state.btnHidden = v; applyMenuButton(); markDirty() end)
local setBtnSize = slider(home, "Button size", 36, 100, state.btnSize,
    function(v) state.btnSize = v; applyMenuButton(); markDirty() end)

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

section(home, "DEVICE", CYAN)
local deviceText = infoCard(home, "", 58, WHITE)

do -- BANNER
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
        local c = card(pages.home, 110, WHITE)
        c.Parent.LayoutOrder = -1
        local img = make("ImageLabel", { Size = UDim2.new(1, -8, 1, -8), Position = UDim2.new(0, 4, 0, 4),
            BackgroundTransparency = 1, Image = id, ScaleType = Enum.ScaleType.Fit, ImageTransparency = 1 }, c)
        cenchTween(img, 0.6, { ImageTransparency = 0 })
        notify("Banner: " .. pick.name)
    end)
end

do -- HIDE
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

do -- AUTO KOIN
    local running, thread, ready = false, nil, false
    local page = pages.plus
    local parts, prompts = {}, {}
    local delay, double, setAuto = 2, false, nil
    section(page, "AUTO KOIN", YEL)
    local status = infoCard(page, "Berdiri di tombol/area submit, lalu tekan SET SUBMIT.", 46, WHITE)
    local function coinValue()
        local ls = player:FindFirstChild("leaderstats")
        if not ls then return nil end
        local pick
        for _, v in ipairs(ls:GetChildren()) do
            if v:IsA("ValueBase") then
                local n = v.Name:lower()
                if n:find("coin") or n:find("koin") or n:find("money") or n:find("uang") or n:find("cash") then
                    pick = v; break
                end
                if not pick and tonumber(v.Value) then pick = v end
            end
        end
        if pick then return tonumber(pick.Value), pick.Name end
        return nil
    end
    local function setSubmit()
        local c, rp = getChar()
        if not rp then notify("No character"); return end
        table.clear(parts); table.clear(prompts)
        local params = OverlapParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = { c, worldFolder }
        local best, bestScore = nil, math.huge
        for _, part in ipairs(workspace:GetPartBoundsInBox(rp.CFrame, Vector3.new(6, 9, 6), params)) do
            if part:FindFirstChildOfClass("TouchTransmitter") then
                local n = part.Name:lower()
                local score = (part.Position - rp.Position).Magnitude
                if n:find("submit") or n:find("sell") or n:find("claim") or n:find("finish") or n:find("reward") then
                    score = score - 1000
                end
                if score < bestScore then best, bestScore = part, score end
            end
            for _, d in ipairs(part:GetDescendants()) do
                if d:IsA("ProximityPrompt") and #prompts == 0 then table.insert(prompts, d) end
            end
        end
        if best then table.insert(parts, best) end
        ready = (best ~= nil and firetouchinterest ~= nil) or (#prompts > 0 and fireproximityprompt ~= nil)
        status.Text = ready and ("Submit: " .. (best and best.Name or "prompt")) or "Submit tidak terdeteksi / executor tidak mendukung."
    end
    local function stop()
        running = false
        if thread then task.cancel(thread); thread = nil end
    end
    local function submitOnce()
        local _, rp, hum = getChar()
        if not (rp and hum) or hum.Health <= 0 then return false end
        local fired = false
        for _ = 1, double and 2 or 1 do
            for _, part in ipairs(parts) do
                if firetouchinterest and part.Parent and rp.Parent then
                    firetouchinterest(rp, part, 0); task.wait(); firetouchinterest(rp, part, 1); fired = true
                end
            end
            for _, prompt in ipairs(prompts) do
                if fireproximityprompt and prompt.Parent then fireproximityprompt(prompt); fired = true end
            end
        end
        return fired
    end
    local function start()
        stop()
        if not ready then notify("Tekan SET SUBMIT dulu"); setAuto(false, true); return end
        running = true
        thread = task.spawn(function()
            local first, statName = coinValue()
            local count, last, dry = 0, first, 0
            while running and alive do
                if submitOnce() then
                    count = count + 1
                    task.wait(delay)
                    local now = coinValue()
                    if now and first then
                        dry = now > last and 0 or dry + 1
                        last = now
                        status.Text = "Submit: " .. count .. "x | " .. statName .. ": " .. now .. " (+" .. (now - first) .. ")"
                        if dry == 5 then notify("Koin tidak nambah: server menolak atau masih cooldown") end
                    else
                        status.Text = "Submit: " .. count .. "x | nilai koin tidak terbaca"
                    end
                else task.wait(1) end
            end
        end)
    end
    buttons(page, { { "SET SUBMIT", GREEN, setSubmit } })
    setAuto = toggle(page, "Auto Koin", "Ulang submit terus sampai dimatikan.", false,
        function(v) if v then start() else stop() end end)
    toggle(page, "Submit 2x", "Kirim dua kali. Dobel hanya kalau server tidak menahan.", false, function(v) double = v end)
    slider(page, "Jeda submit (detik)", 1, 15, delay, function(v) delay = v end)
    table.insert(cleanups, stop)
end

do -- PLUS
    local page = pages.plus
    section(page, "GERAK", PINK)
    local noclip, changed = false, {}
    local function setNoclip(v)
        noclip = v
        if not v then
            for part in pairs(changed) do if part.Parent then part.CanCollide = true end end
            table.clear(changed)
        end
    end
    connect(RunService.Stepped, function()
        local c = noclip and player.Character
        if not c then return end
        for _, part in ipairs(c:GetDescendants()) do
            if part:IsA("BasePart") and part.CanCollide then changed[part] = true; part.CanCollide = false end
        end
    end)
    toggle(page, "Noclip", "Tembus tembok dan objek.", false, setNoclip)
    local infJump = false
    connect(UserInputService.JumpRequest, function()
        local _, _, hum = getChar()
        if infJump and hum and hum.Health > 0 then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
    end)
    toggle(page, "Infinite Jump", "Lompat lagi di udara.", false, function(v) infJump = v end)

    local tapTp = false
    local function tapTeleport(pos)
        local c, rp = getChar()
        if not (tapTp and rp) then return end
        local ray = workspace.CurrentCamera:ScreenPointToRay(pos.X, pos.Y)
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = { c, worldFolder }
        local hit = workspace:Raycast(ray.Origin, ray.Direction * 1000, params)
        if hit then moveRoot(rp, rp.CFrame.Rotation + hit.Position + Vector3.new(0, 4, 0)) end
    end
    connect(UserInputService.TouchTapInWorld, function(pos, processed) if not processed then tapTeleport(pos) end end)
    connect(UserInputService.InputBegan, function(input, processed)
        if not processed and input.UserInputType == Enum.UserInputType.MouseButton1 then tapTeleport(input.Position) end
    end)
    toggle(page, "Tap Teleport", "Ketuk tanah untuk pindah ke sana.", false, function(v) tapTp = v end)

    local saved
    local function setBright(v)
        if v and not saved then
            saved = { Ambient = Lighting.Ambient, OutdoorAmbient = Lighting.OutdoorAmbient,
                Brightness = Lighting.Brightness, GlobalShadows = Lighting.GlobalShadows, FogEnd = Lighting.FogEnd }
            Lighting.Ambient = Color3.new(1, 1, 1); Lighting.OutdoorAmbient = Color3.new(1, 1, 1)
            Lighting.Brightness = 2; Lighting.GlobalShadows = false; Lighting.FogEnd = 100000
        elseif not v and saved then
            for k, value in pairs(saved) do Lighting[k] = value end
            saved = nil
        end
    end
    toggle(page, "Fullbright", "Terang total, tanpa bayangan dan kabut.", false, setBright)

    section(page, "KAMERA & DUNIA", CYAN)
    local cam, baseFov, baseGravity = workspace.CurrentCamera, workspace.CurrentCamera.FieldOfView, workspace.Gravity
    slider(page, "Camera FOV", 40, 120, baseFov, function(v) cam.FieldOfView = v end)
    slider(page, "Gravity", 20, 250, baseGravity, function(v) workspace.Gravity = v end)
    table.insert(cleanups, function()
        setNoclip(false); setBright(false)
        cam.FieldOfView = baseFov; workspace.Gravity = baseGravity
    end)
end

do -- PLUS: TOOLS
    local page = pages.plus
    section(page, "TOOLS TAMBAHAN", YEL)
    local instant, holds = false, {}
    local function quick(o)
        if instant and o:IsA("ProximityPrompt") and holds[o] == nil then holds[o] = o.HoldDuration; o.HoldDuration = 0 end
    end
    local function setInstant(v)
        instant = v
        if v then for _, o in ipairs(workspace:GetDescendants()) do quick(o) end
        else
            for o, d in pairs(holds) do if o.Parent then o.HoldDuration = d end end
            table.clear(holds)
        end
    end
    connect(workspace.DescendantAdded, quick)
    toggle(page, "Instant Interact", "Tombol tahan jadi langsung.", false, setInstant)

    local floor
    local function setAir(v)
        if floor then floor:Destroy(); floor = nil end
        local _, rp, hum = getChar()
        if not (v and rp and hum) then return end
        local drop = rp.Size.Y / 2 + (hum.RigType == Enum.HumanoidRigType.R15 and hum.HipHeight or 2)
        local y = rp.Position.Y - drop - 0.5
        floor = make("Part", { Anchored = true, Transparency = 0.7, Color = YEL, Size = Vector3.new(8, 1, 8),
            CFrame = CFrame.new(rp.Position.X, y, rp.Position.Z) }, worldFolder)
    end
    connect(RunService.Heartbeat, function()
        local _, rp = getChar()
        if floor and rp then floor.CFrame = CFrame.new(rp.Position.X, floor.Position.Y, rp.Position.Z) end
    end)
    toggle(page, "Air Walk", "Jalan di udara di ketinggian sekarang.", false, setAir)

    local materials = {}
    local function setBoost(v)
        if v then
            for _, o in ipairs(workspace:GetDescendants()) do
                if o:IsA("BasePart") and not o:IsA("Terrain") and not o:IsDescendantOf(worldFolder) then
                    materials[o] = { o.Material, o.CastShadow }
                    o.Material = Enum.Material.SmoothPlastic; o.CastShadow = false
                end
            end
        else
            for o, m in pairs(materials) do if o.Parent then o.Material, o.CastShadow = m[1], m[2] end end
            table.clear(materials)
        end
    end
    toggle(page, "FPS Boost", "Grafis polos biar lancar.", false, setBoost)

    local watching = 0
    local function spectate()
        local others = {}
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= player and p.Character and p.Character:FindFirstChildOfClass("Humanoid") then table.insert(others, p) end
        end
        if #others == 0 then notify("Tidak ada player lain"); return end
        watching = watching % #others + 1
        workspace.CurrentCamera.CameraSubject = others[watching].Character:FindFirstChildOfClass("Humanoid")
        notify("Spectate: " .. others[watching].Name)
    end
    local function unspectate()
        local _, _, hum = getChar()
        if hum then workspace.CurrentCamera.CameraSubject = hum end
    end
    buttons(page, { { "Spectate Next", CYAN, spectate }, { "Stop Spectate", WHITE, unspectate } })

    local spot
    buttons(page, {
        { "Simpan Titik", CYAN, function()
            local _, rp = getChar()
            if rp then spot = rp.CFrame; notify("Titik disimpan") end
        end },
        { "Balik ke Titik", YEL, function()
            local _, rp = getChar()
            if rp and spot then moveRoot(rp, spot) else notify("Belum ada titik") end
        end },
    })
    buttons(page, { { "Server Hop (cari server lain)", ORANGE, function()
        task.spawn(function()
            local body = httpGet("https://games.roblox.com/v1/games/" .. game.PlaceId .. "/servers/Public?limit=100")
            local ok, data = pcall(function() return HttpService:JSONDecode(body) end)
            local options = {}
            for _, sv in ipairs(ok and type(data) == "table" and data.data or {}) do
                if sv.id ~= game.JobId and (sv.playing or 0) < (sv.maxPlayers or 0) then table.insert(options, sv.id) end
            end
            if #options == 0 then notify("Server lain tidak ditemukan"); return end
            local moved = pcall(function()
                TeleportService:TeleportToPlaceInstance(game.PlaceId, options[math.random(#options)], player)
            end)
            if not moved then notify("Server hop gagal") end
        end)
    end } }, 36)

    connect(player.CharacterAdded, function() if floor then floor:Destroy(); floor = nil end end)
    table.insert(cleanups, function() setInstant(false); setAir(false); setBoost(false); unspectate() end)
end

do -- DASH & FREE CAM
    local page = pages.plus
    local busy = false
    local function ghost(cf)
        local g = make("Part", { Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false,
            Material = Enum.Material.Neon, Color = YEL, Transparency = 0.45, Size = Vector3.new(2, 5, 1), CFrame = cf }, worldFolder)
        cenchTween(g, 0.4, { Transparency = 1, Size = Vector3.new(0.2, 6, 0.2) })
        task.delay(0.45, function() g:Destroy() end)
    end
    local function dash()
        local c, rp, hum = getChar()
        if busy or not (rp and hum) or hum.Health <= 0 then return end
        busy = true
        local dir = hum.MoveDirection.Magnitude > 0.1 and hum.MoveDirection or rp.CFrame.LookVector
        dir = Vector3.new(dir.X, 0, dir.Z).Unit
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = { c, worldFolder }
        local hit = workspace:Raycast(rp.Position, dir * 26, params)
        local dist = hit and hit.Instance.CanCollide and math.max(0, (hit.Position - rp.Position).Magnitude - 2) or 26
        local a0 = make("Attachment", { Position = Vector3.new(0, 2, 0) }, rp)
        local a1 = make("Attachment", { Position = Vector3.new(0, -2, 0) }, rp)
        local trail = make("Trail", { Attachment0 = a0, Attachment1 = a1, Lifetime = 0.35, LightEmission = 1,
            Color = ColorSequence.new(YEL, Color3.fromRGB(90, 220, 255)), Transparency = NumberSequence.new(0, 1) }, rp)
        local cam = workspace.CurrentCamera
        local fov = cam.FieldOfView
        cenchTween(cam, 0.1, { FieldOfView = math.min(fov + 20, 120) })
        for step = 1, 8 do
            if not rp.Parent then break end
            if step % 2 == 1 then ghost(rp.CFrame) end
            moveRoot(rp, rp.CFrame + dir * (dist / 8))
            RunService.Heartbeat:Wait()
        end
        cenchTween(cam, 0.3, { FieldOfView = fov })
        task.wait(0.4)
        trail:Destroy(); a0:Destroy(); a1:Destroy()
        busy = false
    end
    local btn = button(gui, "DASH", YEL, function() task.spawn(dash) end,
        { Size = UDim2.new(0, 68, 0, 68), Position = UDim2.new(1, -180, 1, -110), Visible = false, TextSize = 14 })
    btn:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(1, 0)
    make("UIGradient", { Rotation = 45, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(110, 110, 170)) }, btn)
    section(page, "DASH & FREE CAM", CYAN)
    toggle(page, "Tombol Dash", "Tombol DASH di layar.", false, function(v) btn.Visible = v end)

    local on, look, yaw, pitch, pos, anchored = false, nil, 0, 0, Vector3.zero, nil
    local up, down = 0, 0
    local pad = make("Frame", { Size = UDim2.new(0, 64, 0, 132), Position = UDim2.new(1, -84, 0.5, -140),
        BackgroundTransparency = 1, Visible = false }, gui)
    local upBtn = button(pad, "UP", CYAN, nil, { Size = UDim2.new(1, 0, 0, 60) })
    draggable(upBtn, function() up = 1 end, function() end, function() up = 0 end)
    local downBtn = button(pad, "DOWN", CYAN, nil, { Size = UDim2.new(1, 0, 0, 60), Position = UDim2.new(0, 0, 0, 70) })
    draggable(downBtn, function() down = 1 end, function() end, function() down = 0 end)
    connect(UserInputService.InputBegan, function(input, processed)
        if not on or processed then return end
        local t = input.UserInputType
        if t == Enum.UserInputType.MouseButton2 or (t == Enum.UserInputType.Touch
            and input.Position.X > workspace.CurrentCamera.ViewportSize.X * 0.4) then look = input end
    end)
    connect(UserInputService.InputChanged, function(input)
        if not (on and look) then return end
        if input == look or (look.UserInputType == Enum.UserInputType.MouseButton2
            and input.UserInputType == Enum.UserInputType.MouseMovement) then
            yaw = yaw - input.Delta.X * 0.006
            pitch = math.clamp(pitch - input.Delta.Y * 0.006, -1.4, 1.4)
        end
    end)
    connect(UserInputService.InputEnded, function(input)
        if look and (input == look or input.UserInputType == look.UserInputType and input.UserInputType ~= Enum.UserInputType.Touch) then look = nil end
    end)
    local function setCam(v)
        local cam = workspace.CurrentCamera
        local _, rp = getChar()
        if v == on then return end
        on = v; pad.Visible = v; look = nil; up, down = 0, 0
        if v then
            pos = cam.CFrame.Position
            pitch, yaw = cam.CFrame:ToOrientation()
            cam.CameraType = Enum.CameraType.Scriptable
            if rp then anchored = rp; rp.Anchored = true end
        else
            cam.CameraType = Enum.CameraType.Custom
            if anchored and anchored.Parent then anchored.Anchored = false end
            anchored = nil
        end
    end
    RunService:BindToRenderStep("CenchFreeCam", Enum.RenderPriority.Camera.Value + 2, function(dt)
        if not on then return end
        local _, _, hum = getChar()
        local rot = CFrame.fromOrientation(pitch, yaw, 0)
        local m, l, r = hum and hum.MoveDirection or Vector3.zero, rot.LookVector, rot.RightVector
        local fwd, side = flyAxes(m.X, m.Z, l.X, l.Z, r.X, r.Z)
        pos = pos + (l * fwd + r * side + Vector3.new(0, up - down, 0)) * 50 * dt
        workspace.CurrentCamera.CFrame = rot + pos
    end)
    local setFree = toggle(page, "Free Cam", "Kamera bebas, karakter diam.", false, setCam)
    connect(player.CharacterAdded, function() setFree(false, true); setCam(false) end)
    table.insert(cleanups, function() setCam(false); RunService:UnbindFromRenderStep("CenchFreeCam") end)
end

do -- ANALISIS MAP
    local window
    local function close() if window then window:Destroy(); window = nil end end
    table.insert(cleanups, close)
    local KEYS = { "checkpoint", "stage", "submit", "sell", "claim", "shop", "finish", "reward", "coin", "spawn" }
    cenchAnalyze = function()
        close()
        window = make("Frame", { Size = UDim2.new(0, 360, 0, 270), Position = UDim2.new(0.5, -180, 0.5, -135),
            BackgroundColor3 = CREAM, Active = true, ZIndex = 97000 }, gui)
        border(window); round(window, 14)
        window:FindFirstChildOfClass("UIStroke").Color = YEL
        label(window, { Size = UDim2.new(1, -50, 0, 30), Position = UDim2.new(0, 12, 0, 4), Text = "ANALISIS MAP",
            Font = Enum.Font.GothamBlack, TextSize = 14 })
        button(window, "X", RED, close, { Size = UDim2.new(0, 30, 0, 28), Position = UDim2.new(1, -38, 0, 5) })
        local list = make("ScrollingFrame", { Size = UDim2.new(1, -16, 1, -44), Position = UDim2.new(0, 8, 0, 38),
            BackgroundTransparency = 1, ScrollBarThickness = 4, CanvasSize = UDim2.new(0, 0, 0, 0),
            AutomaticCanvasSize = Enum.AutomaticSize.Y, Active = true }, window)
        make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, list)
        local n = 0
        local function row(text, target)
            n = n + 1
            local f = make("Frame", { Size = UDim2.new(1, -8, 0, 28), BackgroundColor3 = WHITE, LayoutOrder = n }, list)
            border(f)
            label(f, { Size = UDim2.new(1, -60, 1, 0), Position = UDim2.new(0, 8, 0, 0), Text = text, TextSize = 10,
                TextTruncate = Enum.TextTruncate.AtEnd })
            if target then
                button(f, "TP", GREEN, function()
                    local _, rp = getChar()
                    if rp and target.Parent then moveRoot(rp, CFrame.new(target.Position + Vector3.new(0, 4, 0))) end
                end, { Size = UDim2.new(0, 42, 0, 22), Position = UDim2.new(1, -46, 0, 3) })
            end
        end
        local ls = player:FindFirstChild("leaderstats")
        for _, v in ipairs(ls and ls:GetChildren() or {}) do
            if v:IsA("ValueBase") then row("Data: " .. v.Name .. " = " .. tostring(v.Value)) end
        end
        local found, seen = 0, {}
        for _, o in ipairs(workspace:GetDescendants()) do
            if found >= 80 then break end
            if o:IsA("ProximityPrompt") and o.Parent:IsA("BasePart") then
                found = found + 1
                row("Prompt: " .. (o.ActionText ~= "" and o.ActionText or o.Parent.Name), o.Parent)
            elseif o:IsA("BasePart") and not o:IsDescendantOf(worldFolder) then
                local name = o.Name:lower()
                for _, k in ipairs(KEYS) do
                    if name:find(k, 1, true) then
                        if not seen[name] or seen[name] < 4 then
                            seen[name] = (seen[name] or 0) + 1
                            found = found + 1
                            row("Area: " .. o.Name, o)
                        end
                        break
                    end
                end
            end
        end
        if n == 0 then row("Tidak ada yang terdeteksi di map ini") end
    end
end

-- ============================================================
-- SURVIVAL / RECORD / FISHING / VISUAL / UTILITY / EXTRA / PLUS
-- (persis seperti file lo; lihat potongan sebelumnya di riwayat)
-- ============================================================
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
    toggle(page, "Anti Fling", "Others cannot push or launch you.", false,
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
end

do -- VISUAL
    local page = pages.visual
    section(page, "ESP", PINK)
    toggle(page, "ESP", "Highlight, line, name and distance of players.", false, function(v)
        state.espOn = v
        if not v then clearESP() end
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
        { "Copy Game ID", YEL, function() notify(copyText(tostring(game.PlaceId)) and "Game ID copied" or "Clipboard not available") end },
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
                label(row, { Size = UDim2.new(1, -90, 1, 0), Position = UDim2.new(0, 6, 0, 0), Text = name, TextSize = 9 })
                button(row, "CPY", CYAN, function() copyAvatar(name) end,
                    { Size = UDim2.new(0, 38, 0, 22), Position = UDim2.new(1, -82, 0.5, -11), TextSize = 9 })
                button(row, "TP", RED, function() teleportToPlayer(name) end,
                    { Size = UDim2.new(0, 36, 0, 22), Position = UDim2.new(1, -39, 0.5, -11), TextSize = 9 })
            end
        end
    end
    connect(Players.PlayerAdded, function() task.wait(0.5); refresh() end)
    connect(Players.PlayerRemoving, function() task.wait(0.2); refresh() end)
    refresh()
end

do -- EXTRA (Music player)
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
    musicUI.refresh = function()
        fillList(results, state.musicResults, "SAVE", function(_, track)
            if table.find(state.playlist, track) then notify("Already saved"); return end
            table.insert(state.playlist, track); musicUI.refresh(); markDirty(); notify("Added to playlist")
            task.spawn(function() if fetchTrack(track) then markDirty() end end)
        end)
        fillList(playlist, state.playlist, "DEL", function(i)
            table.remove(state.playlist, i); musicUI.refresh(); markDirty()
        end)
    end

    section(page, "IMPORT PLAYLIST", GREEN)
    local ic = card(page, 140, WHITE)
    local bulk = textBox(ic, "Tempel judul lagu, satu baris satu lagu...", { Size = UDim2.new(1, -16, 0, 96),
        Position = UDim2.new(0, 8, 0, 6), MultiLine = true, TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top })
    local function import(text)
        local have, added = {}, 0
        for _, t in ipairs(state.playlist) do have[t.title:lower()] = true end
        for _, title in ipairs(parseTitles(text)) do
            if not have[title:lower()] then
                table.insert(state.playlist, { title = title, query = title, urls = {} })
                added = added + 1
            end
        end
        if added > 0 then musicUI.refresh(); markDirty() end
        notify(added .. " lagu ditambahkan ke playlist")
    end
    button(ic, "IMPORT", GREEN, function() import(bulk.Text); bulk.Text = "" end,
        { Size = UDim2.new(0.5, -12, 0, 28), Position = UDim2.new(0, 8, 0, 106) })
    button(ic, "DARI CLIPBOARD", CYAN, function()
        local ok, raw = pcall(function() return getclipboard() end)
        if ok and type(raw) == "string" and raw ~= "" then import(raw) else notify("Clipboard tidak terbaca") end
    end, { Size = UDim2.new(0.5, -12, 0, 28), Position = UDim2.new(0.5, 4, 0, 106) })

    section(page, "MISC", YEL)
    musicUI.syncBar = toggle(page, "Dynamic Bar", "Show the music bar on screen.", true,
        function(v) musicUI.setBar(v) end)
    toggle(page, "Anti-AFK", "Prevents the idle kick.", true, function(v) state.antiAfk = v end)
    toggle(page, "Anti-Ragdoll", "Gets you up when ragdolled.", false, function(v) state.antiRagdoll = v end)
end

do -- TOMBOL PINTAS
    local row = cenchShortcutRow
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
end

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
    statTiles.fps.Text = tostring(fps)
    statTiles.ping.Text = tostring(okPing and math.floor(ping) or 0)
    statTiles.players.Text = tostring(#Players:GetPlayers())
    statTiles.time.Text = string.format("%02d:%02d:%02d", math.floor(t / 3600), math.floor(t % 3600 / 60), math.floor(t % 60))
    statTiles.cp.Text = tostring(getHighestCP())
    statTiles.falls.Text = tostring(state.playerFalls[player.Name] or 0)
    statTiles.paths.Text = tostring(autoWalkCount)
    statTiles.runs.Text = tostring(s.totalAutoWalk)
    local why
    if fps < 30 then recommended, why = "MC Kentang", "low FPS, potato phone mode"
    elseif fps < 50 then recommended, why = "Siang", "medium FPS, keep effects light"
    else recommended, why = "Realis", "your FPS is high" end
    graphicsInfo.Text = "Current: " .. currentGraphic .. "\nRecommended: " .. recommended .. " (" .. why .. ")"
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

cenchSavedToggles = { "ESP", "Aimlock Head", "Team Check", "Wall Check", "Anti-AFK", "Anti-Ragdoll",
    "Anti Fling", "Auto Respawn", "Respawn to Highest CP", "AutoWalk Loop", "Auto CP Instant",
    "Dynamic Bar", "Shortcut Buttons", "ESP Horor", "Grafik Horor", "Refleksi (Glass)" }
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
local function readJson(file)
    if not (isfile and readfile and isfile(file)) then return nil end
    local ok, raw = pcall(readfile, file)
    if not ok then return nil end
    local good, data = pcall(function() return HttpService:JSONDecode(raw) end)
    if good and type(data) == "table" then return data, raw end
    pcall(writefile, file .. ".bak", raw)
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
    stopKiller(); stopFling(); clearHororESP()
    if state.hororGfxOn then applyHororGraphics(false) end
    if state.refleksiOn then applyRefleksi(false) end
    state.recording = false; state.autoWalkRec = false; state.carrying = false; state.fishEnabled = false
    local _, _, hum = getChar()
    if hum and state.speedOn then hum.WalkSpeed = CFG.BASE_SPEED end
    for _, fn in ipairs(cleanups) do pcall(fn) end
    for _, c in ipairs(connections) do c:Disconnect() end
    worldFolder:Destroy(); gui:Destroy(); notifyGui:Destroy()
end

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
