--[[
    ELYSIUM HUB  ·  Snipe For Animals
    ------------------------------------------------------------------
    Main Farm : Training + Snipe Cycle, Auto Snipe, Prefer New Species,
                Auto Collect Index, Auto Training, Auto Tap x2,
                Auto Equip Best, Auto Hatch
    Shop      : Auto Buy Gun, Hold Best Gun, Auto Upgrade Target,
                Auto Upgrade Farm, Auto Free Chest, Redeem Codes
    Rewards   : Daily Quests / Bounty Hunter, Free Reroll,
                Auto Claim Trails, Offline Earnings
    Sell      : Smart Sell, Sell Below Income, Sell All
    Settings  : Catch Popup, Hide Others' Pets, Menu Key, Anti-AFK,
                Auto Rejoin

    How it plays: it walks everywhere (no teleports), only shoots animals
    inside your own range at a human pace, and only sends what a normal
    player's buttons send. It never touches dev/admin/Cmdr remotes,
    Lucky Snipe or anything that costs Robux.

    RightControl = show/hide.  Settings + log: workspace/ElysiumHub/
]]

local CONFIG = {
    NAME = "Elysium Hub",
    VERSION = "v1.0",
    FOLDER = "ElysiumHub",
    CATCH_REST = { 1.0, 2.5 },   -- extra pause after the game's catch scene
    MIN_BETWEEN_CATCHES = 4.3,   -- never faster than this between two catches
    MISS_REST = { 2, 3.5 },
    SMART_SELL_AT = 6,           -- Smart Sell walks to the stall at this many animals...
    SMART_SELL_EVERY = 300,      -- ...or every this many seconds if there is at least one
    KEEP_MUTATIONS = { Rainbow = true, Ruby = true, Frost = true }, -- Smart Sell keeps these
    KEEP_FROM_TIER = "Secret",   -- Smart Sell keeps this tier and higher (also Mystery)
    CODES = { "WINTERISCOMING", "R4NG3", "CRIMSON" },
    QUEST_FALLBACK = 8,          -- no quest/index animal in sight: widen the search after this
    ANY_AFTER = 30,              -- ...and shoot the best animal after this
    MANUAL_PAUSE = 8,            -- you walk yourself (WASD): the hub waits this long
    REJOIN_DELAY = 5,
    HUB_URL = "",                -- Auto Rejoin reloads the hub from this link...
    HUB_FILE = "elysium_hub.lua", -- ...or from this file in your executor's workspace folder
}

local DEFAULTS = {
    Cycle = false, CycleTrain = 120, CycleSnipes = 5,
    AutoSnipe = false, PreferNew = false, CollectIndex = false,
    AutoTrain = false, AutoTap = true,
    EquipBest = true, AutoHatch = false,
    AutoBuyGun = false, EquipBestGun = true, UpTarget = false, UpFarm = false, FreeChest = false,
    DailyQuests = false, FreeReroll = false, ClaimTrails = false, OfflineEarnings = false,
    SmartSell = false, SellIncome = false, SellIncomeLimit = 1000, SellIncomeEvery = 60,
    SellAll = false, SellAllEvery = 120,
    CatchPopup = true, HideOthersPets = false, AntiAFK = true, AutoRejoin = false,
    MenuKey = "RightControl",
}

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local UIS = game:GetService("UserInputService")
local function service(n) local ok, s = pcall(function() return game:GetService(n) end) return ok and s or nil end
local HttpService, TeleportService, GuiService = service("HttpService"), service("TeleportService"), service("GuiService")
local PFS, CoreGui, Tags = service("PathfindingService"), service("CoreGui"), service("CollectionService")
local player = Players.LocalPlayer

-- the big parts of the hub (tables keep Roblox' local-variable limit happy)
local G, N, W, B, UI, F = {}, {}, {}, {}, {}, {}
local STATUS = {}  -- live status line per feature (shown under its toggle)
local STATS = { shots = 0, catches = 0, sold = 0, bought = 0, taps = 0, started = os.clock() }

-- ================== SMALL HELPERS ==================
local function now() return os.clock() end
local function rnd(a, b) return a + math.random() * (b - a) end
local function clamp(x, a, b) if x < a then return a elseif x > b then return b end return x end
local function isA(o, c) local ok, r = pcall(function() return o:IsA(c) end) return ok and r end
local function serverTime()
    local ok, t = pcall(function() return Workspace:GetServerTimeNow() end)
    return (ok and tonumber(t)) or os.time()
end
local function attr(k)
    local ok, v = pcall(function() return player:GetAttribute(k) end)
    if ok then return v end
    return nil
end
local function numAttr(k) return tonumber(attr(k)) or 0 end
local function money() return numAttr("Money") end
local function reach() return tonumber(attr("ReachStage")) or 1 end
local function attrSet(k) -- "a,b,c" -> { a = true, ... }
    local r = {}
    for raw in tostring(attr(k) or ""):gmatch("[^,]+") do
        local x = raw:match("^%s*(.-)%s*$")
        if x ~= "" then r[x] = true end
    end
    return r
end
local function waitUntil(sec, f)
    local t = 0
    while t < sec do
        if f() then return true end
        task.wait(0.2); t = t + 0.2
    end
    return f() and true or false
end
local SUFFIX = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "De" }
local function short(n)
    n = tonumber(n)
    if not n then return "?" end
    if n < 1000 then return tostring(math.floor(n + 0.5)) end
    local i = 1
    while n >= 1000 and i < #SUFFIX do n = n / 1000; i = i + 1 end
    return (n >= 100 and "%.0f%s" or (n >= 10 and "%.1f%s" or "%.2f%s")):format(n, SUFFIX[i])
end
local function parseAmount(t) -- "2.5M" -> 2500000
    local s = tostring(t):lower():gsub("[%s,%$]", ""):gsub("/s$", "")
    local num, suf = s:match("^([%d%.]+)(%a*)$")
    local mult = { [""] = 1, k = 1e3, m = 1e6, b = 1e9, t = 1e12, qa = 1e15, qi = 1e18 }
    num = tonumber(num)
    if not num or not mult[suf] then return nil end
    return num * mult[suf]
end
local LOG = { lines = {}, dirty = false }
local function log(s)
    LOG.lines[#LOG.lines + 1] = os.date("%H:%M:%S") .. "  " .. tostring(s)
    if #LOG.lines > 500 then table.remove(LOG.lines, 1) end
    LOG.dirty = true
end
local function writeFile(path, body)
    pcall(function() if makefolder and isfolder and not isfolder(CONFIG.FOLDER) then makefolder(CONFIG.FOLDER) end end)
    return pcall(writefile, path, body)
end

-- ================== SETTINGS ==================
local S, LEARN = {}, {}
for k, v in pairs(DEFAULTS) do S[k] = v end
local CONFIG_PATH = CONFIG.FOLDER .. "/config.json"
local configLoaded = false
pcall(function()
    if isfile and readfile and HttpService and isfile(CONFIG_PATH) then
        local d = HttpService:JSONDecode(readfile(CONFIG_PATH))
        if type(d) == "table" then
            for k, v in pairs(DEFAULTS) do if type(d[k]) == type(v) then S[k] = d[k] end end
            if type(d.LEARN) == "table" then LEARN = d.LEARN end
            configLoaded = true
        end
    end
end)
local function save()
    if not (writefile and HttpService) then return end
    pcall(function()
        local d = {}
        for k in pairs(DEFAULTS) do d[k] = S[k] end
        d.LEARN = LEARN
        writeFile(CONFIG_PATH, HttpService:JSONEncode(d))
    end)
end

-- ================== GAME DATA (read only) ==================
do
    local shared = RS:FindFirstChild("Shared")
    function G.mod(...)
        local o = shared
        for _, n in ipairs({ ... }) do o = o and o:FindFirstChild(n) end
        if not (o and isA(o, "ModuleScript")) then return nil end
        local ok, r = pcall(require, o)
        return ok and type(r) == "table" and r or nil
    end
end
G.Afk, G.Herd, G.Farm, G.Gun = G.mod("AfkStation"), G.mod("Herd"), G.mod("Farm"), G.mod("GunShop")
G.Eggs, G.Quests, G.Index, G.AnimalIndex = G.mod("Eggs"), G.mod("Quests"), G.mod("Creatures", "Data", "Index"), G.mod("AnimalIndex")
G.KILL_LOCK = tonumber(G.Herd and G.Herd.KillLock) or 4
G.SHOT_CD = tonumber(G.Herd and G.Herd.ShotCooldown) or 0.3
G.TAP_GAP, G.TAP_CD = { 3, 5.5 }, 2.5
pcall(function()
    local g = G.Afk.Boost.Tap.Gap
    if tonumber(g[1]) and tonumber(g[2]) then G.TAP_GAP = { tonumber(g[1]), tonumber(g[2]) } end
    G.TAP_CD = tonumber(G.Afk.Boost.Cooldown) or G.TAP_CD
end)
G.TAP_GAP[1] = math.max(G.TAP_GAP[1], G.TAP_CD + 0.2)
G.QUEST_STAGE = tonumber(G.Quests and G.Quests.UnlockStage) or 5
G.BAG = tonumber(G.Eggs and G.Eggs.BagHolds) or 1000
G.DUMMY_PRICE = { 1, 1500, 5000, 15000, 60000, 250000, 1e6, 4e6, 15e6, 60e6, 250e6, 1e9, 4e9, 15e9, 60e9, 250e9,
    1e12, 3e12, 10e12, 50e12, 200e12, 1e15, 4e15, 15e15, 50e15, 200e15, 750e15, 2.5e18, 7.5e18, 25e18, 100e18, 400e18 }
G.DUMMY_NAME = {}
pcall(function()
    for i, l in pairs(G.Afk.Levels) do
        if tonumber(l.Price) then G.DUMMY_PRICE[i] = tonumber(l.Price) end
        G.DUMMY_NAME[i] = l.Name
    end
end)
G.FARM_PRICE = { [2] = 20000, [3] = 40e6, [4] = 50e9, [5] = 30e12, [6] = 10e15 }
pcall(function() for i, p in pairs(G.Farm.Prices) do if tonumber(p) then G.FARM_PRICE[i] = tonumber(p) end end end)
G.TIER_RANK = { Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5, Mythic = 6, Humanoid = 7, Secret = 8,
    Ancient = 9, Divine = 10, Ethereal = 11, Cosmic = 12, Eternal = 13, Infinite = 14, Mystery = 15, Scaled = 16, Event = 17 }
pcall(function() for k, v in pairs(G.Eggs.TierRank) do if tonumber(v) then G.TIER_RANK[k] = tonumber(v) end end end)
G.KEEP_RANK = G.TIER_RANK[CONFIG.KEEP_FROM_TIER] or 8
G.INDEX = {} -- name -> { stage, tier, shown }
pcall(function()
    for _, a in pairs(G.Index) do
        if type(a) == "table" and type(a.name) == "string" and not (a.hidden or a.Hidden) then
            G.INDEX[a.name] = { stage = a.stage, tier = a.tier, shown = a.shown or a.name }
        end
    end
end)
G.STAGE_Z, G.STAGE_NO = {}, {}
for i, n in ipairs({ "Farm", "Forest", "Savanna", "Jungle", "Desert", "Snow", "Swamp", "Ocean", "Deep Sea", "Dino",
    "Circus", "Spooky", "Volcano", "Sakura", "Robot City", "Kingdom", "Myth", "Alien Planet" }) do G.STAGE_NO[n] = i end
function G.readStages()
    local f = Workspace:FindFirstChild("Stages")
    local fog = {}
    for _, s in ipairs(f and f:GetChildren() or {}) do
        local okA, at = pcall(function() return s:GetAttributes() end)
        at = okA and type(at) == "table" and at or {}
        local i = tonumber(at.StageIndex) or tonumber(tostring(s.Name):match("^Stage(%d+)$"))
        if i then
            G.STAGE_Z[i] = { tonumber(at.StartZ) or (28 + (i - 1) * 96), tonumber(at.EndZ) or (124 + (i - 1) * 96) }
            if type(at.StageName) == "string" then G.STAGE_NO[at.StageName] = i end
            if at.Fogged == true then fog[i] = true end
        end
    end
    return fog
end
pcall(G.readStages)
function G.stageOfZ(z)
    for i, r in pairs(G.STAGE_Z) do if z >= r[1] and z < r[2] then return i end end
    if z < 28 then return nil end
    return math.floor((z - 28) / 96) + 1
end
function G.tier(name)
    local a = G.INDEX[name]
    if a then return a.tier end
    if G.Eggs and type(G.Eggs.tierOf) == "function" then
        local ok, t = pcall(G.Eggs.tierOf, name)
        if ok then return t end
    end
    return nil
end
function G.rank(name) return G.TIER_RANK[G.tier(name) or ""] or 0 end
function G.shown(name) local a = G.INDEX[name] return a and a.shown or tostring(name) end
G.cashCache = {}
function G.cash(name)
    if G.cashCache[name] then return G.cashCache[name] end
    local c = 0
    if G.Eggs and type(G.Eggs.petCash) == "function" then
        local ok, v = pcall(G.Eggs.petCash, name)
        if ok and tonumber(v) then c = tonumber(v) end
    end
    G.cashCache[name] = c
    return c
end

-- ================== REMOTES (only these, never anything else) ==================
N.remotes = RS:FindFirstChild("Remotes")
if not N.remotes then pcall(function() N.remotes = RS:WaitForChild("Remotes", 10) end) end
N.ALLOWED = {
    ShotFx = true, HerdShoot = true, EggAction = true, AfkBoost = true, AfkLeave = true, AfkUpgrade = true,
    FarmUpgrade = true, GunShopBuy = true, GunShopEquip = true, FreeChestClaim = true, RedeemCode = true,
    ClaimTrail = true, Bounty = true, OfflineEarnings = true,
}
N.herd, N.pets, N.answer, N.own = {}, nil, { text = "-", t = 0 }, false
function N.remote(name) return N.remotes and N.remotes:FindFirstChild(name) or nil end
function N.send(name, ...)
    if not N.ALLOWED[name] then log("BLOCKED (not allowed): " .. tostring(name)) return false end
    local r = N.remote(name)
    if not r then return false end
    local args, n = { ... }, select("#", ...)
    N.own = true
    local ok, err = pcall(function() r:FireServer(table.unpack(args, 1, n)) end)
    N.own = false
    if not ok then log("error sending " .. name .. ": " .. tostring(err)) end
    return ok
end
function N.ask(name, ...)
    if not N.ALLOWED[name] then log("BLOCKED (not allowed): " .. tostring(name)) return false end
    local r = N.remote(name)
    if not r then return false, "no remote" end
    local args, n = { ... }, select("#", ...)
    local done, ok, a = false, false, nil
    task.spawn(function()
        N.own = true
        ok, a = pcall(function() return r:InvokeServer(table.unpack(args, 1, n)) end)
        N.own = false
        done = true
    end)
    waitUntil(10, function() return done end)
    if not done then return false, "no answer" end
    return ok, a
end
function N.listen(name, f)
    local r = N.remote(name)
    if not r then return end
    pcall(function()
        r.OnClientEvent:Connect(function(...)
            local ok, err = pcall(f, ...)
            if not ok then log("error in " .. name .. ": " .. tostring(err)) end
        end)
    end)
end
N.listen("HerdSpawn", function(d)
    if type(d) == "table" and d.Id then d.seenAt = now(); N.herd[d.Id] = d end
end)
N.listen("HerdKill", function(id, owner, name, scale, mutation, mystery, petId)
    N.herd[id] = nil
    if owner ~= player.UserId then return end
    N.lastCatch = { id = id, name = name, scale = scale, mutation = mutation, petId = petId, t = now() }
    STATS.catches = STATS.catches + 1
    log(("caught %s x%s%s"):format(G.shown(name), tostring(scale), mutation and (" " .. tostring(mutation)) or ""))
    if F.onIndexCatch then F.onIndexCatch(tostring(name)) end
    if S.CatchPopup and UI.catchCard then
        task.spawn(UI.catchCard, { name = tostring(name), scale = tonumber(scale) or 1, mutation = mutation, petId = petId })
    end
end)
N.listen("HerdRefused", function(...)
    local t = {}
    for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end
    N.lastRefusal = { text = table.concat(t, ", "), t = now() }
    log("shot refused: " .. N.lastRefusal.text)
end)
N.listen("EggState", function(d) if type(d) == "table" then N.pets, N.petsAt = d, now() end end)
N.listen("EggResult", function(d)
    if type(d) == "table" then N.answer = { text = tostring(d.Text or ""), ok = d.Ok, t = now() } end
end)
N.listen("GunShopResult", function(...)
    local t = {}
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        t[#t + 1] = type(v) == "table" and tostring(v.Text or v.Message or "") or tostring(v)
    end
    N.answer = { text = table.concat(t, " "), t = now() }
end)
N.listen("FreeChestClaim", function(a) N.chest = { text = tostring(a), t = now() } end)

-- ================== YOUR STUFF IN THE WORLD ==================
function W.human()
    local c = player.Character
    local h = c and c:FindFirstChildOfClass("Humanoid")
    local r = c and (c:FindFirstChild("HumanoidRootPart") or c.PrimaryPart)
    return h, r
end
function W.pos(o)
    if not o then return nil end
    if isA(o, "BasePart") then return o.Position end
    local ok, p = pcall(function() return o:GetPivot().Position end)
    return ok and p or nil
end
function W.spawnPart(name)
    local s = Workspace:FindFirstChild("Spawn")
    return s and s:FindFirstChild(name) or nil
end
function W.station()
    local f = Workspace:FindFirstChild("AfkStations")
    return f and f:FindFirstChild(tostring(player.UserId)) or nil
end
function W.farm()
    local f = Workspace:FindFirstChild("Farms")
    for _, m in ipairs(f and f:GetChildren() or {}) do
        local ok, o = pcall(function() return m:GetAttribute("Owner") end)
        if ok and tonumber(o) == player.UserId then return m end
    end
    return nil
end
function W.prompt(o)
    if not o then return nil end
    local ok, des = pcall(function() return o:GetDescendants() end)
    for _, d in ipairs(ok and des or {}) do if isA(d, "ProximityPrompt") then return d end end
    return nil
end
function W.stationSpot()
    local s = W.station()
    if not s then return nil end
    local p = W.pos(s:FindFirstChild("Zone"))
    if p then return p end
    local okO, o = pcall(function() return s:GetAttribute("Origin") end)
    if okO and typeof(o) == "CFrame" then return o.Position end
    return nil
end
function W.training() return attr("AfkTraining") == true end
W.manualUntil = 0
function W.manual() return now() < W.manualUntil end
local function flat(a, b) return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude end
function W.straight(goal, within, stop, maxT)
    local hum, root = W.human()
    if not hum or not root then return false end
    goal = Vector3.new(goal.X, root.Position.Y, goal.Z)
    local ws = math.max(8, tonumber(hum.WalkSpeed) or 16)
    maxT = maxT or (flat(goal, root.Position) / ws + 6)
    local t, again, stuck, last = 0, 0, 0, root.Position
    pcall(function() hum:MoveTo(goal) end)
    while t < maxT do
        if stop and stop() then return false end
        local h2, r2 = W.human()
        if not h2 or not r2 then return false end
        local p = r2.Position
        if flat(goal, p) <= within then return true end
        task.wait(0.2); t = t + 0.2; again = again + 0.2
        if again >= 1 then
            again = 0
            if (p - last).Magnitude < 0.5 then
                stuck = stuck + 1
                if stuck >= 2 then pcall(function() h2.Jump = true end) end
            else
                stuck = 0
            end
            last = p
            pcall(function() h2:MoveTo(goal) end)
        end
    end
    local _, r3 = W.human()
    return r3 ~= nil and flat(goal, r3.Position) <= within
end
-- would a straight line cross your own training circle? then go around it
function W.detour(from, to)
    local c = W.stationSpot()
    if not c or flat(to, c) < 8 or flat(from, c) < 8 then return nil end
    local d = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
    local len = d.Magnitude
    if len < 1 then return nil end
    local t = clamp(((c.X - from.X) * d.X + (c.Z - from.Z) * d.Z) / (len * len), 0, 1)
    local x = Vector3.new(from.X + d.X * t, 0, from.Z + d.Z * t)
    if flat(x, c) >= 8 then return nil end
    local side = Vector3.new(x.X - c.X, 0, x.Z - c.Z)
    if side.Magnitude < 0.5 then side = Vector3.new(-d.Z, 0, d.X) end
    side = side.Unit
    return Vector3.new(c.X + side.X * 11, from.Y, c.Z + side.Z * 11)
end
function W.inFarm(p)
    local f = Workspace:FindFirstChild("Farms")
    for _, m in ipairs(f and f:GetChildren() or {}) do
        local okA, area = pcall(function() return m:GetAttribute("Area") end)
        local okS, size = pcall(function() return m:GetAttribute("AreaSize") end)
        local c = (okA and typeof(area) == "CFrame" and area.Position) or W.pos(m)
        if c and okS and typeof(size) == "Vector3" and math.abs(p.X - c.X) <= size.X / 2 + 1.5
            and math.abs(p.Z - c.Z) <= size.Z / 2 + 1.5 then return true end
    end
    return false
end
-- a spot next to a sign: not in your training circle and not inside a fence
function W.standSpot(goal, radius)
    if not goal then return nil end
    local zone = W.stationSpot()
    local _, root = W.human()
    local best, bd = nil, math.huge
    for i = 0, 11 do
        local a = i * math.pi / 6
        local p = Vector3.new(goal.X + math.cos(a) * radius, goal.Y, goal.Z + math.sin(a) * radius)
        if (not zone or flat(p, zone) >= 8) and not W.inFarm(p) then
            local d = root and flat(p, root.Position) or 0
            if d < bd then best, bd = p, d end
        end
    end
    return best or goal
end
-- walk like a player; long walks use the game's own pathfinding when it can
function W.walkTo(goal, within, stop)
    local hum, root = W.human()
    if not (hum and root and goal) then return false end
    if W.manual() then return false end
    pcall(function() if hum.Sit then hum.Sit = false end end)
    if flat(goal, root.Position) <= within then return true end
    for _ = 1, 2 do
        local _, r = W.human()
        local around = r and W.detour(r.Position, goal)
        if not around then break end
        W.straight(around, 2.5, stop)
    end
    hum, root = W.human()
    if not (hum and root) then return false end
    if PFS and flat(goal, root.Position) > 25 then
        local ok, path = pcall(function()
            local p = PFS:CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = true })
            p:ComputeAsync(root.Position, Vector3.new(goal.X, root.Position.Y, goal.Z))
            return p
        end)
        if ok and path and path.Status == Enum.PathStatus.Success then
            local okW, pts = pcall(function() return path:GetWaypoints() end)
            if okW and type(pts) == "table" and #pts > 1 then
                for i, w in ipairs(pts) do
                    if (stop and stop()) or W.manual() then return false end
                    local jump = w.Action == Enum.PathWaypointAction.Jump
                    if i > 1 and (i % 3 == 0 or i == #pts or jump) then
                        if jump then pcall(function() hum.Jump = true end) end
                        W.straight(w.Position, 3, stop, 6)
                    end
                end
            end
        end
    end
    return W.straight(goal, within, stop)
end

-- ================== PRESSING THE GAME'S OWN BUTTONS ==================
function B.press(k) -- fires the signal the game listens to, like your click
    local hit = false
    for _, name in ipairs({ "MouseButton1Click", "Activated", "MouseButton1Down", "MouseButton1Up" }) do
        local okS, sig = pcall(function() return k[name] end)
        if okS and sig ~= nil then
            if getconnections then
                local okc, cs = pcall(getconnections, sig)
                for _, c in ipairs(okc and type(cs) == "table" and cs or {}) do
                    if pcall(function() if c.Fire then c:Fire() else c.Function() end end) then hit = true end
                end
                if hit then break end
            elseif firesignal and name ~= "MouseButton1Down" and name ~= "MouseButton1Up" then
                if pcall(firesignal, sig) then hit = true end
            end
        end
    end
    return hit
end
function B.text(d)
    local ok, t = pcall(function() return d.Text end)
    return ok and type(t) == "string" and t:gsub("<[^>]->", ""):lower():match("^%s*(.-)%s*$") or ""
end
function B.label(d)
    local t = isA(d, "TextButton") and B.text(d) or ""
    if t ~= "" then return t end
    local ok, des = pcall(function() return d:GetDescendants() end)
    for _, x in ipairs(ok and des or {}) do
        if isA(x, "TextLabel") then
            local lt = B.text(x)
            if lt ~= "" then return lt end
        end
    end
    return ""
end
function B.visible(d)
    local p = d
    while p do
        local okv, v = pcall(function() return p.Visible end)
        if okv and v == false then return false end
        if isA(p, "ScreenGui") then
            local oke, e = pcall(function() return p.Enabled end)
            if oke and e == false then return false end
        end
        local okp, o = pcall(function() return p.Parent end)
        p = okp and o or nil
    end
    return true
end

-- ================== LEARNING HATCH (only watches your own click) ==================
-- Eggs are rare, so the hub learns which EggAction your own hatch sends and
-- repeats that. Nothing is changed or blocked while it watches.
do
    local KNOWN = { HoldPet = true, PlacePet = true, EquipBest = true, Sell = true, SellAll = true, Unequip = true, Hold = true, Sync = true }
    local NEVER = { EquipBest = true, Sell = true, SellAll = true, Unequip = true, Sync = true }
    local hookOld, buf = nil, nil
    function F.eggs()
        local r = {}
        local e = N.pets and N.pets.Eggs
        if type(e) ~= "table" then return r end
        for k, v in pairs(e) do
            if type(v) == "table" then
                r[#r + 1] = { key = k, id = v.Id or v.Key or k, kind = v.Kind or v.Egg or v.Name, n = tonumber(v.Count or v.Amount) or 1 }
            elseif type(v) == "number" and v > 0 then
                r[#r + 1] = { key = k, id = k, kind = k, n = v }
            elseif type(v) == "string" then
                r[#r + 1] = { key = k, id = v, kind = v, n = 1 }
            end
        end
        return r
    end
    function F.eggCount() local n = 0 for _, e in ipairs(F.eggs()) do n = n + e.n end return n end
    local function learnEgg(verb, arg)
        if typeof(arg) == "Vector3" then
            if buf and now() - buf.t < 15 then
                LEARN.hatch = { hold = buf.hold, kind = buf.kind, place = verb }
                buf = nil
                log(("learned hatching: %s + %s"):format(LEARN.hatch.hold, verb))
                save()
            end
            return
        end
        local kind = "raw"
        if arg == nil then
            if KNOWN[verb] then return end
            kind = "none"
        else
            if verb == "HoldPet" or verb == "Hold" then
                for _, p in pairs(N.pets and N.pets.Pets or {}) do
                    if type(p) == "table" and p.Id == arg then return end
                end
            end
            for _, e in ipairs(F.eggs()) do
                if arg == e.id then kind = "id" break elseif arg == e.key then kind = "key" break elseif arg == e.kind then kind = "kind" break end
            end
            if kind == "raw" then return end
        end
        buf = { hold = verb, kind = kind, t = now() }
        local mine = buf
        task.delay(8, function()
            if buf == mine and not LEARN.hatch then
                LEARN.hatch = { hold = mine.hold, kind = mine.kind }
                buf = nil
                log("learned hatching: " .. mine.hold)
                save()
            end
        end)
    end
    local eggRemote = N.remote("EggAction")
    local function seen(self, ...)
        if eggRemote and self == eggRemote then
            local w = (...)
            if type(w) == "string" and not NEVER[w] then learnEgg(w, (select(2, ...))) end
        end
    end
    function F.watchOn()
        if hookOld or not (hookmetamethod and getnamecallmethod) then return end
        local wrap = newcclosure or function(f) return f end
        local orig -- own copy: stays valid even after watchOff
        local ok, o = pcall(hookmetamethod, game, "__namecall", wrap(function(self, ...)
            local m = getnamecallmethod()
            if m == "FireServer" and not N.own and not (checkcaller and checkcaller()) and hookOld then
                pcall(seen, self, ...)
                if setnamecallmethod then setnamecallmethod(m) end
            end
            return orig(self, ...)
        end))
        if ok and o then orig = o; hookOld = o; log("watching your hatch (learning)") end
    end
    function F.watchOff()
        if not hookOld then return end
        pcall(hookmetamethod, game, "__namecall", hookOld)
        hookOld = nil
        log("stopped watching")
    end
    function F.watching() return hookOld ~= nil end
end

-- ================== SNIPING ==================
F.blocked = {}
function F.gun()
    local c = player.Character
    if not c then return nil end
    for _, t in ipairs(c:GetChildren()) do
        if isA(t, "Tool") and t:GetAttribute("GunId") then return t end
    end
    local bp = player:FindFirstChild("Backpack")
    for _, t in ipairs(bp and bp:GetChildren() or {}) do
        if isA(t, "Tool") and t:GetAttribute("GunId") then
            local h = W.human()
            if h then pcall(function() h:EquipTool(t) end) task.wait(0.3) end
            return t
        end
    end
    return nil
end
function F.lineSpot()
    local l = W.spawnPart("ScopeLine")
    local p = W.pos(l) or Vector3.new(0, 1, 20)
    local minX, maxX = -30, 30
    if l then
        local a, b = math.huge, -math.huge
        for _, d in ipairs(l:GetChildren()) do
            if isA(d, "BasePart") then a = math.min(a, d.Position.X); b = math.max(b, d.Position.X) end
        end
        if a < b then minX, maxX = a + 4, b - 4 end
    end
    local _, root = W.human()
    local x = root and clamp(root.Position.X, minX, maxX) or p.X
    return Vector3.new(x, p.Y, p.Z + 2.5)
end
function F.wallZ()
    local m = Workspace:FindFirstChild("ReachWall")
    if m and isA(m, "BasePart") and m.Position.Z > 40 then return m.Position.Z end
    return nil
end
function F.candidates()
    local hv = Workspace:FindFirstChild("HerdView")
    if not hv then return {}, 0 end
    local r, wall = reach(), F.wallZ()
    local okF, fog = pcall(G.readStages)
    fog = okF and fog or {}
    if wall and G.STAGE_Z[r] and wall < G.STAGE_Z[r][1] then wall = nil end -- wall in front of your own stage? ignore it
    local list, far = {}, 0
    for _, m in ipairs(hv:GetChildren()) do
        local okI, id = pcall(function() return m:GetAttribute("HerdId") end)
        local hit = m:FindFirstChild("Hitbox") or m:FindFirstChild("Root")
        if okI and id and hit and isA(hit, "BasePart") and (F.blocked[id] or 0) < now() then
            local d = N.herd[id]
            local name = (d and d.Name) or m.Name
            local p = hit.Position
            local st = (d and tonumber(d.Stage)) or G.stageOfZ(p.Z)
            if not st and G.INDEX[name] then st = G.STAGE_NO[G.INDEX[name].stage] end
            if st and st <= r and not fog[st] and p.Z > 25 and math.abs(p.X) <= 33 and (not wall or p.Z < wall - 2) then
                list[#list + 1] = { id = id, name = name, hit = hit, stage = st, rank = G.rank(name), cash = G.cash(name) }
            elseif st then
                far = far + 1
            end
        end
    end
    return list, far
end
function F.pick(list, filter)
    local have = S.PreferNew and attrSet("UnlockedAnimals") or nil
    local best, bk = nil, nil
    for _, c in ipairs(list) do
        if not filter or filter(c) then
            c.new = have ~= nil and not have[c.name]
            local key = (c.new and 1e9 or 0) + c.stage * 1e6 + c.rank * 1e3
            if not best or key > bk or (key == bk and c.cash > best.cash) then best, bk = c, key end
        end
    end
    return best
end
function F.stopTraining()
    if not W.training() then return true end
    N.send("AfkLeave")
    return waitUntil(4, function() return not W.training() end)
end
function F.putAway() -- puts a held animal/egg back in your bag, so you hold your gun again
    if attr("HeldPet") or attr("HeldEgg") then
        N.send("EggAction", "Hold", nil)
        waitUntil(2, function() return not attr("HeldPet") and not attr("HeldEgg") end)
    end
end
function F.toLine()
    if attr("OnScopeLine") == true then return true end
    STATUS.AutoSnipe = "Walking to the scope line..."
    for _, extra in ipairs({ 0, -1.5, 1.5 }) do
        W.walkTo(F.lineSpot() + Vector3.new(0, 0, extra), 1, function() return W.manual() end)
        if waitUntil(2, function() return attr("OnScopeLine") == true end) then return true end
    end
    return false
end
function F.bagFull()
    local n = 0
    for _, p in pairs(N.pets and N.pets.Pets or {}) do if type(p) == "table" then n = n + 1 end end
    return n >= G.BAG
end
F.modeSince = {}
F.lastShot = 0
function F.snipeStep(mode)
    if W.training() then STATUS.AutoSnipe = "Leaving the target..." F.stopTraining() end
    F.putAway()
    if not F.toLine() then STATUS.AutoSnipe = "Can't reach the scope line - walk there once" task.wait(2) return end
    F.gun()
    local list, far = F.candidates()
    local target = F.pick(list, mode and mode.filter)
    if mode then
        if target then
            F.modeSince[mode.label] = nil
        else
            local since = F.modeSince[mode.label] or now()
            F.modeSince[mode.label] = since
            local waited = now() - since
            if waited >= CONFIG.QUEST_FALLBACK and mode.wide then target = F.pick(list, mode.wide) end
            if not target and waited >= CONFIG.ANY_AFTER then target = F.pick(list) end
            if not target then STATUS.AutoSnipe = ("Waiting for %s (%ds)"):format(mode.want or "a quest animal", math.floor(waited)) task.wait(0.5) return end
        end
    end
    if not target then
        STATUS.AutoSnipe = ("No animal in your range (stage %d)%s"):format(reach(), far > 0 and (" · " .. far .. " too far") or "")
        task.wait(1)
        return
    end
    if now() - F.lastShot < G.SHOT_CD + 0.2 then task.wait(G.SHOT_CD + 0.2) end
    local tier = G.tier(target.name)
    STATUS.AutoSnipe = ("Sniping %s%s (stage %d%s)"):format(G.shown(target.name), target.new and " 🆕" or "", target.stage, tier and (", " .. tier) or "")
    local p = target.hit.Position + Vector3.new(rnd(-0.3, 0.3), rnd(-0.3, 0.3), rnd(-0.3, 0.3))
    local beforeCatch, beforeRefusal = N.lastCatch, N.lastRefusal
    N.send("ShotFx", p)
    N.send("HerdShoot", target.id)
    F.lastShot = now()
    STATS.shots = STATS.shots + 1
    waitUntil(1.5, function() return N.lastCatch ~= beforeCatch or N.lastRefusal ~= beforeRefusal end)
    if N.lastCatch ~= beforeCatch then
        local caught = N.lastCatch
        STATUS.AutoSnipe = ("Caught %s · %d total"):format(G.shown(caught.name), STATS.catches)
        waitUntil(15, function() return attr("CutsceneQuiet") == nil end) -- let the game's catch scene finish
        local rest = math.max(CONFIG.MIN_BETWEEN_CATCHES, G.KILL_LOCK + 0.3) - (now() - caught.t)
        task.wait(math.max(0, rest) + rnd(CONFIG.CATCH_REST[1], CONFIG.CATCH_REST[2]))
    else
        F.blocked[target.id] = now() + 10
        if N.lastRefusal ~= beforeRefusal then STATUS.AutoSnipe = "Refused: " .. N.lastRefusal.text end
        task.wait(rnd(CONFIG.MISS_REST[1], CONFIG.MISS_REST[2]))
    end
end

-- ================== TRAINING ==================
function F.trainStep(why)
    local lv = numAttr("AfkTargetLevel")
    if lv < 1 then STATUS.AutoTrain = "No training target yet - turn on Auto Upgrade Target" task.wait(2) return end
    F.putAway()
    if W.training() then
        STATUS.AutoTrain = ("Training on %s · Range %s · stage %d%s"):format(G.DUMMY_NAME[lv] or ("level " .. lv),
            short(attr("ScopePoints")), reach(), why and (" · " .. why) or "")
        task.wait(1)
        return
    end
    local spot = W.stationSpot()
    if not spot then STATUS.AutoTrain = "Can't find your training target" task.wait(2) return end
    STATUS.AutoTrain = "Walking onto your target's circle..."
    W.walkTo(spot, 2, function() return W.manual() end)
    if not waitUntil(4, W.training) then STATUS.AutoTrain = "On the circle, but training doesn't start" task.wait(2) end
end
local TAP = { done = {}, bubbleAt = 0, trainSince = nil, last = 0, nextAt = 0 }
function F.tapStep()
    if not W.training() then TAP.trainSince = nil; TAP.nextAt = 0; STATUS.AutoTap = "Waits until you train" return end
    TAP.trainSince = TAP.trainSince or now()
    -- 1) the game's own x2 bubbles: press them like a tap
    local pg = player:FindFirstChild("PlayerGui")
    local gui = pg and pg:FindFirstChild("AfkStation")
    for _, t in ipairs(gui and gui:GetChildren() or {}) do
        local b = t.Name == "Tap" and t:FindFirstChild("Button")
        if b and not TAP.done[t] then
            TAP.done[t], TAP.bubbleAt = true, now()
            task.wait(rnd(0.3, 0.7))
            if t.Parent then
                if not B.press(b) and now() - TAP.last >= G.TAP_CD then N.send("AfkBoost") end
                TAP.last = now()
                STATS.taps = STATS.taps + 1
            end
        end
    end
    for t in pairs(TAP.done) do if t.Parent == nil then TAP.done[t] = nil end end
    -- 2) no bubbles to see? tap at the same rhythm the bubbles come
    if now() - TAP.bubbleAt > 12 and now() - TAP.trainSince > 12 then
        if TAP.nextAt == 0 then TAP.nextAt = now() + rnd(G.TAP_GAP[1], G.TAP_GAP[2]) end
        if now() >= TAP.nextAt and now() - TAP.last >= G.TAP_CD then
            N.send("AfkBoost")
            TAP.last = now()
            TAP.nextAt = now() + rnd(G.TAP_GAP[1], G.TAP_GAP[2])
            STATS.taps = STATS.taps + 1
        end
    end
    STATUS.AutoTap = ("Tapping along · %d taps"):format(STATS.taps)
end

-- ================== EQUIP BEST + SELLING ==================
local EQ = { seen = {}, last = 0, farm = nil }
function F.petCount()
    local on, loose, minOn = 0, {}, math.huge
    for _, p in pairs(N.pets and N.pets.Pets or {}) do
        if type(p) == "table" then
            if p.Equipped then on = on + 1; minOn = math.min(minOn, tonumber(p.Cash) or 0)
            else loose[#loose + 1] = p end
        end
    end
    return on, loose, minOn
end
function F.equipStep()
    if not N.pets then STATUS.EquipBest = "Waiting for your animal list..." return end
    local fl = numAttr("FarmLevel")
    if EQ.farm ~= fl then EQ.farm = fl; EQ.seen = {} end
    local on, loose, minOn = F.petCount()
    local fresh, better = false, false
    for _, p in ipairs(loose) do
        if not EQ.seen[p.Id] then fresh = true end
        if on == 0 or (tonumber(p.Cash) or 0) > minOn then better = true end
    end
    if fresh and now() - EQ.last >= 4 then
        if better or on < (tonumber(N.pets.MaxEquipped) or 8) then
            N.send("EggAction", "EquipBest")
            EQ.last = now()
            log("Equip Best")
        end
        for _, p in ipairs(loose) do EQ.seen[p.Id] = now() end
    end
    STATUS.EquipBest = ("%d on your farm · %d in your bag · $%s/s"):format(on, #loose, short(attr("PetIncome")))
end
local SELL = { smartAt = now() + CONFIG.SMART_SELL_EVERY, incomeAt = 0, allAt = 0 }
function F.sellDue()
    local due, modes, smartN, pending = {}, {}, 0, 0
    if not N.pets then return due, modes, smartN, pending end
    local on, loose, minOn = F.petCount()
    local t = now()
    local allDue = S.SellAll and t >= SELL.allAt
    local incDue = S.SellIncome and t >= SELL.incomeAt
    local smart, picked = {}, {}
    for _, p in ipairs(loose) do
        local g = EQ.seen[p.Id]
        local settled = not S.EquipBest or (g and t - g >= 4) -- Equip Best had its look first
        if not settled then pending = pending + 1 end
        if settled and not p.NoSell and (tonumber(p.Sell) or 0) > 0 then
            local cash = tonumber(p.Cash) or 0
            if allDue then picked[p] = true; modes.all = true end
            if incDue and cash < S.SellIncomeLimit then picked[p] = true; modes.income = true end
            if S.SmartSell and on > 0 and cash <= minOn and not (p.Mutation and CONFIG.KEEP_MUTATIONS[p.Mutation])
                and G.rank(p.Animal) < G.KEEP_RANK then smart[#smart + 1] = p end
        end
    end
    smartN = #smart
    if smartN >= CONFIG.SMART_SELL_AT or (smartN > 0 and t >= SELL.smartAt) then
        modes.smart = true
        for _, p in ipairs(smart) do picked[p] = true end
    end
    for _, p in ipairs(loose) do if picked[p] then due[#due + 1] = p end end
    return due, modes, smartN, pending
end
function F.sellNeeded()
    local due, modes, smartN, pending = F.sellDue()
    if S.SmartSell then STATUS.SmartSell = ("%d worse than your farm · sold %d"):format(smartN, STATS.sold) end
    if S.SellIncome then STATUS.SellIncome = ("Under $%s/s · next check in %ds"):format(short(S.SellIncomeLimit), math.max(0, math.floor(SELL.incomeAt - now()))) end
    if S.SellAll then STATUS.SellAll = ("Next sell in %ds · sold %d"):format(math.max(0, math.floor(SELL.allAt - now())), STATS.sold) end
    if #due == 0 then
        -- timers that came due with nothing to sell: start them again (not while new animals wait for Equip Best)
        if pending > 0 then return nil end
        if S.SellAll and now() >= SELL.allAt then SELL.allAt = now() + S.SellAllEvery end
        if S.SellIncome and now() >= SELL.incomeAt then SELL.incomeAt = now() + S.SellIncomeEvery end
        return nil
    end
    return { due = due, modes = modes }
end
function F.stillLoose(id)
    for _, p in pairs(N.pets and N.pets.Pets or {}) do
        if type(p) == "table" and p.Id == id then return not p.Equipped end
    end
    return false
end
function F.sellRun(job)
    local p = W.pos(W.spawnPart("SellShop"))
    local function later() SELL.allAt = now() + 60; SELL.incomeAt = now() + 60; SELL.smartAt = now() + 60 end
    if not p then later() UI.notify("Sell", "can't find the SELL stall") return end
    if not W.walkTo(p + Vector3.new(0, 0, -6), 4, function() return W.manual() end) then later() return end
    local n, value = 0, 0
    for _, pet in ipairs(job.due) do
        if n >= 40 then break end
        if F.stillLoose(pet.Id) then
            N.send("EggAction", "Sell", pet.Id)
            n = n + 1; value = value + (tonumber(pet.Sell) or 0)
            STATS.sold = STATS.sold + 1
            task.wait(rnd(0.35, 0.7))
        end
    end
    if job.modes.all then SELL.allAt = now() + S.SellAllEvery end
    if job.modes.income then SELL.incomeAt = now() + S.SellIncomeEvery end
    if job.modes.smart then SELL.smartAt = now() + CONFIG.SMART_SELL_EVERY end
    log(("sold %d animals for $%s"):format(n, short(value)))
    UI.notify("Sell", ("%d animals sold for $%s"):format(n, short(value)))
end

-- ================== BUYING ==================
F.gunCache = nil
function F.guns()
    if F.gunCache then return F.gunCache end
    local r = {}
    pcall(function()
        for id, g in pairs(G.Gun.ById) do
            if type(g) == "table" and type(g.Price) == "number" and not (g.Product or g.ProductId or g.Robux
                or g.Pass or g.GamePass or g.Premium or g.Limited or g.Event) then
                r[#r + 1] = { Id = tonumber(g.Id) or tonumber(id), Name = tostring(g.Name or id), Price = g.Price, Order = tonumber(g.Order) or tonumber(id) or 999 }
            end
        end
    end)
    if #r == 0 then
        local fixed = { { 1, 0 }, { 2, 30 }, { 3, 2000 }, { 4, 25000 }, { 5, 3e5 }, { 6, 1.5e6 }, { 7, 2e7 }, { 8, 3e8 }, { 9, 3e9 },
            { 10, 4e10 }, { 11, 5e11 }, { 12, 6e12 }, { 13, 7.5e13 }, { 14, 7.5e14 }, { 15, 6e15 }, { 16, 4e16 }, { 17, 3e17 },
            { 18, 1.5e18 }, { 19, 6e18 }, { 20, 2e19 }, { 24, 3e20 } }
        for i, g in ipairs(fixed) do r[#r + 1] = { Id = g[1], Name = "gun " .. g[1], Price = g[2], Order = i } end
    end
    table.sort(r, function(a, b) return a.Order < b.Order end)
    local clean, top = {}, -1 -- only a rising price line (a Robux gun with a tiny "price" falls out)
    for _, g in ipairs(r) do
        if g.Id and g.Price >= top then clean[#clean + 1] = g; top = g.Price end
    end
    F.gunCache = clean
    return clean
end
function F.nextGun()
    local own = attrSet("OwnedGuns")
    for _, g in ipairs(F.guns()) do if not own[tostring(g.Id)] then return g end end
    return nil
end
function F.bestGun()
    local own, best = attrSet("OwnedGuns"), nil
    for _, g in ipairs(F.guns()) do if own[tostring(g.Id)] then best = g end end
    return best
end
local BUY = { block = {} }
function F.purchases()
    local r = {}
    local function gunSpot() local k = W.pos(W.spawnPart("GunShop")) return k and (k + Vector3.new(0, 0, -6)) end
    if S.UpTarget then
        local lv = numAttr("AfkTargetLevel")
        if G.DUMMY_PRICE[lv + 1] then
            r[#r + 1] = { kind = "target", name = "target " .. (G.DUMMY_NAME[lv + 1] or ("level " .. (lv + 1))), price = G.DUMMY_PRICE[lv + 1],
                remote = "AfkUpgrade", attrName = "AfkTargetLevel", status = "UpTarget", within = 2.5,
                spot = function() local s = W.station() return W.standSpot(W.pos(s and s:FindFirstChild("Sign")), 6) end }
        end
    end
    if S.UpFarm then
        local farm = W.farm()
        local fl = math.max(1, numAttr("FarmLevel"))
        local max = farm and tonumber(farm:GetAttribute("MaxLevel")) or 6
        if fl < max and G.FARM_PRICE[fl + 1] then
            r[#r + 1] = { kind = "farm", name = "farm level " .. (fl + 1), price = G.FARM_PRICE[fl + 1], remote = "FarmUpgrade",
                attrName = "FarmLevel", status = "UpFarm", within = 2.5,
                spot = function() local f = W.farm() return W.standSpot(W.pos(f and f:FindFirstChild("Upgrade")), 6) end }
        end
    end
    if S.AutoBuyGun then
        local g = F.nextGun()
        if g then
            r[#r + 1] = { kind = "gun" .. g.Id, name = g.Name, price = g.Price, remote = "GunShopBuy", arg = g.Id,
                attrName = "OwnedGuns", status = "AutoBuyGun", within = 4, spot = gunSpot }
        end
    end
    if S.EquipBestGun then
        local best, cur = F.bestGun(), numAttr("GunId")
        if best and cur > 0 and cur ~= best.Id then
            r[#r + 1] = { kind = "equip", name = "hold " .. best.Name, price = 0, remote = "GunShopEquip", arg = best.Id,
                attrName = "GunId", status = "EquipBestGun", within = 4, spot = gunSpot }
        end
    end
    table.sort(r, function(a, b) return a.price < b.price end)
    return r
end
function F.buyNeeded()
    local list, m = F.purchases(), money()
    local pick = nil
    for _, a in ipairs(list) do
        if (BUY.block[a.kind] or 0) < now() and a.price <= m then pick = a break end
    end
    for _, key in ipairs({ "UpTarget", "UpFarm", "AutoBuyGun" }) do
        if S[key] then
            local shown = false
            for _, a in ipairs(list) do
                if a.status == key and not shown then
                    STATUS[key] = ("Next: %s for $%s (you: $%s)"):format(a.name, short(a.price), short(m))
                    shown = true
                end
            end
            if not shown then STATUS[key] = key == "AutoBuyGun" and "You own every gun" or "Maxed out" end
        end
    end
    if S.EquipBestGun then
        local best = F.bestGun()
        STATUS.EquipBestGun = best and ("Best gun: %s"):format(best.Name) or "-"
    end
    return pick
end
function F.buyRun(a)
    local spot = a.spot()
    if not spot then STATUS[a.status] = "Can't find the sign/shop" BUY.block[a.kind] = now() + 60 return end
    STATUS[a.status] = ("Walking to %s..."):format(a.kind == "target" and "your target's sign" or (a.kind == "farm" and "your farm sign" or "the Gun Shop"))
    if not W.walkTo(spot, a.within, function() return W.manual() end) then
        STATUS[a.status] = "Couldn't get there" BUY.block[a.kind] = now() + 30 return
    end
    if money() < a.price then return end
    if W.training() then F.stopTraining() end
    local before, beforeAnswer = tostring(attr(a.attrName)), N.answer
    if a.arg ~= nil then N.send(a.remote, a.arg) else N.send(a.remote) end
    if waitUntil(4, function() return tostring(attr(a.attrName)) ~= before end) then
        if a.kind ~= "equip" then STATS.bought = STATS.bought + 1 end
        STATUS[a.status] = ("Done: %s%s"):format(a.name, a.price > 0 and (" for $" .. short(a.price)) or "")
        log(("bought: %s for $%s"):format(a.name, short(a.price)))
        UI.notify(a.kind == "equip" and "Gun" or "Bought", a.name)
    else
        local why = N.answer ~= beforeAnswer and N.answer.text or "no answer"
        STATUS[a.status] = ("%s didn't work: %s"):format(a.name, why)
        log(("buy failed: %s (%s)"):format(a.name, why))
        BUY.block[a.kind] = now() + 90
    end
end

-- ================== FREE CHEST ==================
local CHEST = { next = 0 }
function F.chestNeeded()
    local til, t = numAttr("ChestBoostUntil"), serverTime()
    if til > t then STATUS.FreeChest = ("2x boost active · %d:%02d left"):format(math.floor((til - t) / 60), math.floor(til - t) % 60) return false end
    if now() < CHEST.next then return false end
    return W.spawnPart("FreeChest") ~= nil
end
function F.chestRun()
    local chest = W.spawnPart("FreeChest")
    local pr = W.prompt(chest)
    local p = W.pos(pr and pr.Parent) or W.pos(chest)
    local within = math.max(3, (pr and tonumber(pr.MaxActivationDistance) or 10) - 3)
    STATUS.FreeChest = "Walking to the Free Chest..."
    if not W.walkTo(p, within, function() return W.manual() end) then STATUS.FreeChest = "Couldn't reach the chest" CHEST.next = now() + 120 return end
    N.chest = nil
    N.send("FreeChestClaim")
    waitUntil(5, function() return N.chest ~= nil end)
    local a = N.chest and N.chest.text or "no answer"
    if a == "claimed" then
        STATUS.FreeChest = "Claimed: 2x money and 2x range!"
        UI.notify("Free Chest", "claimed")
        CHEST.next = now() + 60
    elseif a == "join" then
        STATUS.FreeChest = "Join the community group first (in the Free Chest)"
        CHEST.next = now() + 1800
    else
        STATUS.FreeChest = "Not ready yet (" .. a .. ") - tries again later"
        CHEST.next = now() + 3600
    end
    log("free chest: " .. a)
end

-- ================== HATCHING ==================
local HATCH = { block = 0, miss = 0 }
function F.hatchNeeded()
    local n = F.eggCount()
    if n == 0 then STATUS.AutoHatch = LEARN.hatch and ("Learned (" .. LEARN.hatch.hold .. ") · no eggs") or "No eggs · learns from your first hatch" return false end
    if not LEARN.hatch then STATUS.AutoHatch = ("%d egg(s) · hatch one yourself, then it takes over"):format(n) return false end
    if now() < HATCH.block then return false end
    STATUS.AutoHatch = ("%d egg(s) ready to hatch"):format(n)
    return true
end
function F.hatchRun()
    local farm = W.farm()
    local okA, area = pcall(function() return farm:GetAttribute("Area") end)
    local okS, size = pcall(function() return farm:GetAttribute("AreaSize") end)
    local mid = (okA and typeof(area) == "CFrame" and area.Position) or W.pos(farm)
    local drop = attr("PetDrop")
    if typeof(drop) ~= "Vector3" then drop = mid end
    if not drop then STATUS.AutoHatch = "Can't find your farm" HATCH.block = now() + 60 return end
    STATUS.AutoHatch = "Walking to your farm..."
    if not W.walkTo(drop, 18, function() return W.manual() end) then STATUS.AutoHatch = "Couldn't reach your farm" HATCH.block = now() + 60 return end
    local done = 0
    for _ = 1, 5 do
        local e = F.eggs()[1]
        if not e or not S.AutoHatch then break end
        local before = F.eggCount()
        local L = LEARN.hatch
        local arg = (L.kind == "id" and e.id) or (L.kind == "key" and e.key) or (L.kind == "kind" and e.kind) or nil
        if L.kind ~= "none" and arg == nil then break end
        if arg ~= nil then N.send("EggAction", L.hold, arg) else N.send("EggAction", L.hold) end
        if L.place then
            task.wait(rnd(0.6, 1.2))
            local pos = drop + Vector3.new(rnd(-4, 4), 0, rnd(-4, 4))
            if mid and okS and typeof(size) == "Vector3" then
                pos = Vector3.new(clamp(pos.X, mid.X - size.X / 2 + 2, mid.X + size.X / 2 - 2), drop.Y,
                    clamp(pos.Z, mid.Z - size.Z / 2 + 2, mid.Z + size.Z / 2 - 2))
            end
            local _, root = W.human()
            if root then -- never further than 22 studs from you (the game allows 26)
                local v = Vector3.new(pos.X - root.Position.X, 0, pos.Z - root.Position.Z)
                if v.Magnitude > 22 then pos = Vector3.new(root.Position.X + v.Unit.X * 22, pos.Y, root.Position.Z + v.Unit.Z * 22) end
            end
            N.send("EggAction", L.place, pos)
        end
        if waitUntil(5, function() return F.eggCount() < before end) then
            done = done + 1; HATCH.miss = 0
            log("egg hatched")
            task.wait(rnd(1.5, 3))
        else
            HATCH.miss = HATCH.miss + 1
            if HATCH.miss >= 2 then
                log("hatching doesn't work with what was learned - learning again")
                LEARN.hatch = nil; save(); HATCH.miss = 0
                STATUS.AutoHatch = "Didn't work: hatch one yourself, it learns again"
            end
            HATCH.block = now() + 120
            break
        end
    end
    if done > 0 then STATUS.AutoHatch = ("%d hatched"):format(done) UI.notify("Hatch", done .. " egg(s) hatched") end
end

-- ================== DAILY QUESTS ==================
local Q = { json = nil, data = nil, next = 0 }
local QUEST_ORDER = { Target = 1, Kinds = 2, Tier = 3, Train = 4, Snipe = 5, Silver = 5, Gold = 5, Large = 5, Huge = 5, BigMutated = 5 }
local LUCK_QUESTS = { "Gold", "Huge", "Large", "BigMutated", "Silver" }
function F.questData()
    local j = attr("DailyQuests")
    if type(j) ~= "string" or j == "" or not HttpService then return nil end
    if j ~= Q.json then
        Q.json, Q.data = j, nil
        local ok, d = pcall(function() return HttpService:JSONDecode(j) end)
        if ok and type(d) == "table" and type(d.Slots) == "table" then Q.data = d end
    end
    return Q.data
end
local function slotDone(s) return (tonumber(s.Got) or 0) >= (tonumber(s.Goal) or math.huge) end
function F.activeQuest()
    if not S.DailyQuests or reach() < G.QUEST_STAGE then return nil end
    local d = F.questData()
    if not d then return nil end
    local best, bp = nil, nil
    for _, s in pairs(d.Slots) do
        local p = type(s) == "table" and not slotDone(s) and QUEST_ORDER[s.Id]
        if p and (not bp or p < bp) then best, bp = s, p end
    end
    return best
end
function F.questMode(s)
    local label = "quest " .. tostring(s.Id) .. tostring(s.Animal or s.Stage or s.Tier or "")
    if s.Id == "Target" then
        return { label = label, want = G.shown(s.Animal), filter = function(c) return c.name == s.Animal end }
    elseif s.Id == "Kinds" then
        local seenSet = {}
        for _, n in ipairs(type(s.Seen) == "table" and s.Seen or {}) do seenSet[n] = true end
        local need = G.STAGE_NO[s.Stage]
        return { label = label, want = "a new kind from " .. tostring(s.Stage),
            filter = function(c) return not seenSet[c.name] and need ~= nil and c.stage >= need end }
    elseif s.Id == "Tier" then
        local need = G.TIER_RANK[s.Tier]
        return { label = label, want = "a " .. tostring(s.Tier) .. "+ animal", filter = function(c) return need ~= nil and c.rank >= need end }
    end
    return nil -- luck quests: just snipe the best
end
function F.questStep()
    if not S.DailyQuests then return end
    if reach() < G.QUEST_STAGE then STATUS.DailyQuests = ("Opens at the Desert (stage %d) · you: stage %d"):format(G.QUEST_STAGE, reach()) return end
    local d = F.questData()
    if not d then STATUS.DailyQuests = "Waiting for your quests (talk to the Bounty Hunter once)" return end
    local total, done = 0, 0
    for _, s in pairs(d.Slots) do
        if type(s) == "table" then total = total + 1; if slotDone(s) then done = done + 1 end end
    end
    local claimed = tonumber(d.Claimed) or 0
    if claimed < done and now() >= Q.next then
        N.send("Bounty", "Reward", claimed + 1)
        local ok = waitUntil(4, function() local q = F.questData() return q and (tonumber(q.Claimed) or 0) > claimed end)
        log(("quest reward %d: %s"):format(claimed + 1, ok and "claimed" or "no change"))
        if ok then UI.notify("Daily Quest", "reward " .. (claimed + 1) .. " claimed") else Q.next = now() + 30 end
        return
    end
    if S.FreeReroll and d.FreeRoll == true and now() >= Q.next then
        for _, kind in ipairs(LUCK_QUESTS) do
            for idx, s in pairs(d.Slots) do
                if type(s) == "table" and s.Id == kind and (tonumber(s.Got) or 0) == 0 and tonumber(idx) then
                    local before = Q.json
                    N.send("Bounty", "Reroll", tonumber(idx))
                    local ok = waitUntil(4, function() F.questData() return Q.json ~= before end)
                    log(("free reroll of %s: %s"):format(kind, ok and "done" or "no change"))
                    Q.next = now() + (ok and 2 or 60)
                    return
                end
            end
        end
    end
    local q = F.activeQuest()
    STATUS.DailyQuests = q and ("Doing %s %s/%s · %d/%d done · %d claimed"):format(q.Id, tostring(q.Got or 0), tostring(q.Goal or "?"), done, total, claimed)
        or ("All %d done · %d claimed"):format(total, claimed)
end

-- ================== COLLECT INDEX ==================
local IDX = { tries = {}, skip = {}, text = "" }
function F.indexMode()
    if not S.CollectIndex then return nil end
    local have, r = attrSet("UnlockedAnimals"), reach()
    local missing, lowest = {}, nil
    for name, a in pairs(G.INDEX) do
        if not have[name] and not IDX.skip[name] then
            local st = G.STAGE_NO[a.stage]
            if a.tier == "Mystery" then
                if st and st <= r then missing[name] = "mystery" end
            elseif st and st <= r then
                missing[name] = st
                if not lowest or st < lowest then lowest = st end
            end
        end
    end
    if not lowest then
        STATUS.CollectIndex = next(missing) and "Only mystery animals left in range" or "Every stage in your range is complete!"
        if not next(missing) then return nil end
    end
    local names = {}
    for name, st in pairs(missing) do if st == lowest then names[#names + 1] = G.shown(name) end end
    table.sort(names)
    STATUS.CollectIndex = lowest and ("Stage %d missing: %s"):format(lowest, table.concat(names, ", ")) or STATUS.CollectIndex
    return {
        label = "index", want = table.concat(names, "/"),
        filter = function(c) local m = missing[c.name] return m == "mystery" or (m ~= nil and m == lowest) end,
        wide = function(c) return missing[c.name] ~= nil end,
    }
end
function F.onIndexCatch(name)
    if not S.CollectIndex or attrSet("UnlockedAnimals")[name] then return end
    IDX.tries[name] = (IDX.tries[name] or 0) + 1
    task.delay(4, function()
        if attrSet("UnlockedAnimals")[name] then IDX.tries[name] = nil
        elseif (IDX.tries[name] or 0) >= 2 then IDX.skip[name] = true log("index: " .. name .. " doesn't register, skipping") end
    end)
end

-- ================== TRAILS + OFFLINE ==================
local TRAIL = { tried = {} }
function F.trailStep()
    local AI = G.AnimalIndex
    local claimed = attrSet("ClaimedTrails")
    local count = 0
    for _ in pairs(claimed) do count = count + 1 end
    if AI and type(AI.claimable) == "function" then
        local ok, list = pcall(AI.claimable, player)
        if ok and type(list) == "table" then
            local n = 0
            for k, v in pairs(list) do
                local key = type(k) == "string" and k or v
                if key ~= nil and (TRAIL.tried[key] or 0) < now() then
                    N.send("ClaimTrail", key)
                    TRAIL.tried[key] = now() + 60
                    n = n + 1
                    log("trail claimed: " .. tostring(key))
                    task.wait(0.4)
                end
            end
            if n > 0 then UI.notify("Trails", n .. " claimed") end
            STATUS.ClaimTrails = ("%d claimed%s"):format(count + n, n > 0 and (" · +" .. n) or " · nothing new")
            return
        end
    end
    -- the game's list isn't readable: claim a stage when every (non-mystery) animal of it is unlocked
    local ok, trails = pcall(function() return AI.Trails end)
    if not (ok and type(trails) == "table") then STATUS.ClaimTrails = "Can't read the trail list" return end
    local have, waiting = attrSet("UnlockedAnimals"), 0
    for stage, trail in pairs(trails) do
        if not claimed[stage] and not claimed[trail] then
            local n, complete = 0, true
            for name, a in pairs(G.INDEX) do
                if a.stage == stage and a.tier ~= "Mystery" then n = n + 1; if not have[name] then complete = false end end
            end
            if complete and n > 0 then
                waiting = waiting + 1
                if (TRAIL.tried[stage] or 0) < now() then
                    local before = tostring(attr("ClaimedTrails"))
                    N.send("ClaimTrail", stage)
                    if waitUntil(5, function() return tostring(attr("ClaimedTrails")) ~= before end) then
                        log("trail claimed: " .. tostring(trail))
                        UI.notify("Trails", tostring(trail) .. " claimed")
                    else
                        TRAIL.tried[stage] = now() + 900
                    end
                    return
                end
            end
        end
    end
    STATUS.ClaimTrails = ("%d claimed%s"):format(count, waiting > 0 and (" · " .. waiting .. " waiting") or " · no stage complete yet")
end
local OFFLINE = { next = now() + 10 }
function F.offlineStep()
    if now() < OFFLINE.next then return end
    OFFLINE.next = now() + 600
    N.send("OfflineEarnings", "claim")
    STATUS.OfflineEarnings = "Claimed the free offline cash at " .. os.date("%H:%M")
    log("offline earnings claimed")
end

-- ================== HIDE OTHERS' PETS (only on your screen) ==================
local HIDE = { objs = {}, attrSaved = nil, active = false }
function F.hideObj(o)
    if HIDE.objs[o] ~= nil then return end
    if isA(o, "BasePart") then HIDE.objs[o] = { "LocalTransparencyModifier", o.LocalTransparencyModifier }; o.LocalTransparencyModifier = 1
    elseif isA(o, "Decal") then HIDE.objs[o] = { "Transparency", o.Transparency }; o.Transparency = 1
    elseif isA(o, "BillboardGui") or isA(o, "ParticleEmitter") or isA(o, "Beam") or isA(o, "Trail") or isA(o, "Highlight") or isA(o, "Light") then
        HIDE.objs[o] = { "Enabled", o.Enabled }; o.Enabled = false
    end
end
function F.hideTree(root)
    pcall(F.hideObj, root)
    for _, d in ipairs(root:GetDescendants()) do pcall(F.hideObj, d) end
end
function F.unhide()
    for o, saved in pairs(HIDE.objs) do pcall(function() o[saved[1]] = saved[2] end) end
    HIDE.objs, HIDE.active = {}, false
    if HIDE.attrSaved then
        local v = HIDE.attrSaved[1]
        HIDE.attrSaved = nil
        pcall(function() player:SetAttribute("ShowOtherPets", v) end)
    end
end
function F.hideStep()
    if not S.HideOthersPets then if HIDE.active then F.unhide() end return end
    HIDE.active = true
    if not HIDE.attrSaved then HIDE.attrSaved = { attr("ShowOtherPets") } end
    pcall(function() if attr("ShowOtherPets") ~= false then player:SetAttribute("ShowOtherPets", false) end end)
    local pv = Workspace:FindFirstChild("PetsView")
    local mine = tostring(player.UserId)
    for _, m in ipairs(pv and pv:GetChildren() or {}) do
        local okO, owner = pcall(function() return m:GetAttribute("Owner") end)
        if m.Name ~= "MyPets" and m.Name ~= mine and not (okO and tonumber(owner) == player.UserId) then F.hideTree(m) end
    end
    if Tags then
        local ok, tools = pcall(function() return Tags:GetTagged("HeldPetTool") end)
        for _, t in ipairs(ok and tools or {}) do
            local who = t.Parent and Players:GetPlayerFromCharacter(t.Parent)
            if who and who ~= player then F.hideTree(t) end
        end
    end
    for o in pairs(HIDE.objs) do if o.Parent == nil then HIDE.objs[o] = nil end end
    STATUS.HideOthersPets = "Hidden on your screen"
end

-- ================== CODES ==================
F.codesBusy = false
function F.redeemCodes()
    if F.codesBusy then return "busy" end
    F.codesBusy = true
    task.spawn(function()
        local used, out = attrSet("RedeemedCodes"), {}
        for _, c in ipairs(CONFIG.CODES) do
            if used[c] then out[#out + 1] = c .. ": already used"
            else
                local ok, a = N.ask("RedeemCode", c)
                local t = ok and (type(a) == "table" and tostring(a.Text or a.Message or "ok") or tostring(a)) or tostring(a)
                out[#out + 1] = c .. ": " .. t
                log("code " .. c .. ": " .. t)
                task.wait(1.5)
            end
        end
        UI.notify("Codes", table.concat(out, " · "))
        F.codesBusy = false
    end)
    return "redeeming..."
end

-- ================== ANTI-AFK + AUTO REJOIN ==================
local AFK = { count = 0 }
do
    local VirtualUser, VIM = service("VirtualUser"), service("VirtualInputManager")
    function F.afkPoke()
        local hit = false
        if VirtualUser then
            hit = pcall(function()
                VirtualUser:CaptureController()
                local cam = Workspace.CurrentCamera
                local cf = cam and cam.CFrame or CFrame.new()
                VirtualUser:Button2Down(Vector2.new(0, 0), cf)
                task.wait(0.1)
                VirtualUser:Button2Up(Vector2.new(0, 0), cf)
            end) or hit
        end
        if VIM then
            hit = pcall(function()
                local v = Workspace.CurrentCamera.ViewportSize
                VIM:SendMouseMoveEvent(math.floor(v.X / 2), math.floor(v.Y / 2), game)
            end) or hit
        end
        if hit then AFK.count = AFK.count + 1 end
    end
    local function onIdle() if S.AntiAFK then task.spawn(F.afkPoke) end end
    function F.idleConnections(enable)
        if not getconnections then return end
        local ok, cs = pcall(getconnections, player.Idled)
        for _, c in ipairs(ok and type(cs) == "table" and cs or {}) do
            local okF, f = pcall(function() return c.Function end)
            if not (okF and f == onIdle) then pcall(function() if enable then c:Enable() else c:Disable() end end) end
        end
    end
    pcall(function() player.Idled:Connect(onIdle) end)
end
local REJOIN = { busy = false, queued = false }
function F.queueReload()
    if REJOIN.queued then return end
    local q = queue_on_teleport or (syn and syn.queue_on_teleport)
    if not q then return end
    local code
    if CONFIG.HUB_URL ~= "" then
        code = ("loadstring(game:HttpGet(%q))()"):format(CONFIG.HUB_URL)
    elseif isfile and pcall(isfile, CONFIG.HUB_FILE) and isfile(CONFIG.HUB_FILE) then
        code = ("loadstring(readfile(%q))()"):format(CONFIG.HUB_FILE)
    end
    if code and pcall(q, "if not game:IsLoaded() then game.Loaded:Wait() end task.wait(6) " .. code) then
        REJOIN.queued = true
        log("the hub reloads itself after a rejoin")
    end
end
function F.planRejoin(why)
    if not S.AutoRejoin or REJOIN.busy then return end
    REJOIN.busy = true
    log("connection lost (" .. tostring(why) .. ") - rejoining in " .. CONFIG.REJOIN_DELAY .. " s")
    save()
    task.spawn(function()
        task.wait(CONFIG.REJOIN_DELAY)
        F.queueReload()
        for _ = 1, 30 do
            pcall(function() TeleportService:Teleport(game.PlaceId, player) end)
            task.wait(20)
        end
    end)
end
pcall(function()
    GuiService.ErrorMessageChanged:Connect(function(m) if type(m) == "string" and m ~= "" then F.planRejoin(m) end end)
end)
pcall(function()
    CoreGui.RobloxPromptGui.promptOverlay.ChildAdded:Connect(function(c)
        if c.Name == "ErrorPrompt" then F.planRejoin("ErrorPrompt") end
    end)
end)

-- ================== TURNING THINGS ON AND OFF ==================
local CYC = { phase = "train", since = now(), base = 0 }
F.ON = {
    AntiAFK = function(on) F.idleConnections(not on) end,
    AutoRejoin = function(on) if on then F.queueReload() end end,
    HideOthersPets = function(on) if not on then F.unhide() end end,
    Cycle = function(on) if on then CYC.phase, CYC.since, CYC.base = "train", now(), STATS.catches end end,
    AutoTrain = function(on) if on and S.AutoSnipe and not S.Cycle then UI.notify("Heads up", "turn on Training + Snipe Cycle to do both") end end,
    AutoSnipe = function(on) if on and S.AutoTrain and not S.Cycle then UI.notify("Heads up", "turn on Training + Snipe Cycle to do both") end end,
}
function F.set(id, value, quiet)
    S[id] = value
    if F.ON[id] then pcall(F.ON[id], value) end
    if not quiet then save() end
end
local RECOMMENDED = { "Cycle", "AutoTap", "PreferNew", "EquipBest", "AutoHatch", "SmartSell", "AutoBuyGun", "EquipBestGun",
    "UpTarget", "UpFarm", "FreeChest", "DailyQuests", "FreeReroll", "ClaimTrails", "OfflineEarnings", "AntiAFK" }
local FARM_FEATURES = { "Cycle", "AutoSnipe", "PreferNew", "CollectIndex", "AutoTrain", "AutoTap", "EquipBest", "AutoHatch",
    "AutoBuyGun", "EquipBestGun", "UpTarget", "UpFarm", "FreeChest", "DailyQuests", "FreeReroll", "ClaimTrails",
    "OfflineEarnings", "SmartSell", "SellIncome", "SellAll" }
function F.startFarm()
    for _, id in ipairs(RECOMMENDED) do F.set(id, true, true) end
    save()
    return "recommended setup on"
end
function F.stopAll()
    for _, id in ipairs(FARM_FEATURES) do F.set(id, false, true) end
    save()
    task.spawn(F.stopTraining)
    return "everything off"
end

-- ================== MENU ==================
do
    local C = {
        bg = Color3.fromRGB(10, 17, 13), side = Color3.fromRGB(13, 23, 17), surf = Color3.fromRGB(18, 30, 23),
        row = Color3.fromRGB(23, 38, 29), line = Color3.fromRGB(30, 50, 38), text = Color3.fromRGB(232, 245, 237),
        muted = Color3.fromRGB(140, 166, 151), dim = Color3.fromRGB(96, 120, 106), green = Color3.fromRGB(52, 211, 124),
        green2 = Color3.fromRGB(26, 150, 86), track = Color3.fromRGB(34, 52, 42), knob = Color3.fromRGB(150, 172, 160),
        dark = Color3.fromRGB(8, 20, 13),
    }
    UI.C = C
    local function new(class, props, parent)
        local o = Instance.new(class)
        for k, v in pairs(props or {}) do o[k] = v end
        if parent then o.Parent = parent end
        return o
    end
    local function round(o, r) new("UICorner", { CornerRadius = UDim.new(0, r) }, o) return o end
    local function edge(o, c, t) new("UIStroke", { Color = c, Thickness = t or 1 }, o) return o end
    local function label(parent, props)
        props.BackgroundTransparency = 1
        props.Font = props.Font or Enum.Font.GothamBold
        props.TextColor3 = props.TextColor3 or C.text
        props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
        props.TextTruncate = props.TextTruncate or Enum.TextTruncate.AtEnd
        return new("TextLabel", props, parent)
    end
    UI.new, UI.label = new, label

    local TABS = {
        { id = "home", label = "Home", hint = "Overview & quick start", icon = "🏠", sections = {
            { title = "QUICK START", items = {
                { t = "button", id = "StartFarm", name = "Start Auto Farm", desc = "Turns on the recommended setup", run = function() return F.startFarm() end },
                { t = "button", id = "StopAll", name = "Stop Everything", desc = "Turns every farm feature off", run = function() return F.stopAll() end },
            } },
            { title = "HOW IT PLAYS", info = {
                "Walks everywhere - no teleports.",
                "Only shoots animals inside your own range, at a human pace.",
                "Never touches dev/admin tools, Lucky Snipe or Robux items.",
                "Settings are saved in workspace/ElysiumHub/config.json",
            } },
        } },
        { id = "farm", label = "Main Farm", hint = "Sniping, training & animals", icon = "🎯", sections = {
            { title = "TRAINING + SNIPE CYCLE", items = {
                { t = "toggle", id = "Cycle", name = "Training + Snipe Cycle", desc = "Train, snipe a few, repeat" },
                { t = "stepper", id = "CycleTrain", name = "Training Time", min = 15, max = 1800, step = 15, unit = " s" },
                { t = "stepper", id = "CycleSnipes", name = "Snipes per Cycle", min = 1, max = 50, step = 1, unit = " catches" },
            } },
            { title = "SNIPING", items = {
                { t = "toggle", id = "AutoSnipe", name = "Auto Snipe", desc = "Best animal inside your range" },
                { t = "toggle", id = "PreferNew", name = "Prefer New Species", desc = "Animals missing from your Index go first" },
                { t = "toggle", id = "CollectIndex", name = "Auto Collect Index", desc = "Hunts missing animals, lowest stage first" },
            } },
            { title = "TRAINING", items = {
                { t = "toggle", id = "AutoTrain", name = "Auto Training", desc = "Walks onto your own training target" },
                { t = "toggle", id = "AutoTap", name = "Auto Tap x2", desc = "Taps the x2 bubbles while training" },
            } },
            { title = "ANIMALS", items = {
                { t = "toggle", id = "EquipBest", name = "Auto Equip Best", desc = "After every new animal" },
                { t = "toggle", id = "AutoHatch", name = "Auto Hatch", desc = "Learns from your first own hatch" },
            } },
        } },
        { id = "shop", label = "Shop", hint = "Buys only when you can afford it", icon = "🛒", sections = {
            { title = "GUNS", items = {
                { t = "toggle", id = "AutoBuyGun", name = "Auto Buy Gun", desc = "Next gun, walks to the Gun Shop" },
                { t = "toggle", id = "EquipBestGun", name = "Hold Best Gun", desc = "Switches back to your best owned gun" },
            } },
            { title = "UPGRADES", items = {
                { t = "toggle", id = "UpTarget", name = "Auto Upgrade Target", desc = "Your training target" },
                { t = "toggle", id = "UpFarm", name = "Auto Upgrade Farm", desc = "More animal slots" },
            } },
            { title = "FREEBIES", items = {
                { t = "toggle", id = "FreeChest", name = "Auto Free Chest", desc = "2x money + 2x range boost" },
                { t = "button", id = "RedeemCodes", name = "Redeem Codes", desc = table.concat(CONFIG.CODES, ", "), run = function() return F.redeemCodes() end },
            } },
        } },
        { id = "rewards", label = "Rewards", hint = "Automatic claims", icon = "🎁", sections = {
            { title = "DAILY QUESTS", items = {
                { t = "toggle", id = "DailyQuests", name = "Daily Quests / Bounty Hunter", desc = "Does quests first, claims rewards (Desert+)" },
                { t = "toggle", id = "FreeReroll", name = "Free Reroll", desc = "Only free rerolls, for luck quests at 0" },
            } },
            { title = "CLAIMS", items = {
                { t = "toggle", id = "ClaimTrails", name = "Auto Claim Trails", desc = "Trails of completed stages" },
                { t = "toggle", id = "OfflineEarnings", name = "Offline Earnings", desc = "Claims the free offline cash" },
            } },
        } },
        { id = "sell", label = "Sell", hint = "Animals on your farm are never sold", icon = "💰", sections = {
            { title = "SMART SELL", items = {
                { t = "toggle", id = "SmartSell", name = "Smart Sell", desc = "Worse than your farm; keeps rare & mutated" },
            } },
            { title = "SELL BELOW INCOME", items = {
                { t = "toggle", id = "SellIncome", name = "Sell Below Income", desc = "Every animal under the limit" },
                { t = "amount", id = "SellIncomeLimit", name = "Income Limit ($/s)", desc = "Type 500, 10K, 2.5M, 1B" },
                { t = "stepper", id = "SellIncomeEvery", name = "Interval", min = 10, max = 900, step = 10, unit = " s" },
            } },
            { title = "SELL ALL", items = {
                { t = "toggle", id = "SellAll", name = "Sell All", desc = "Every animal not on your farm" },
                { t = "stepper", id = "SellAllEvery", name = "Interval", min = 10, max = 900, step = 10, unit = " s" },
            } },
        } },
        { id = "settings", label = "Settings", hint = "Interface & system", icon = "⚙️", sections = {
            { title = "INTERFACE", items = {
                { t = "toggle", id = "CatchPopup", name = "Catch Popup", desc = "A card for every catch" },
                { t = "toggle", id = "HideOthersPets", name = "Hide Others' Pets", desc = "Only on your screen" },
                { t = "key", id = "MenuKey", name = "Menu Key", desc = "Click to change" },
            } },
            { title = "SYSTEM", items = {
                { t = "toggle", id = "AntiAFK", name = "Anti-AFK", desc = "No idle kicks" },
                { t = "toggle", id = "AutoRejoin", name = "Auto Rejoin", desc = "Rejoins and reloads the hub" },
            } },
        } },
    }
    UI.TABS = TABS
    local MENU_KEYS = { "RightControl", "RightShift", "LeftControl", "Insert", "F", "G", "X" }
    local W_, H_, SIDE = 720, 470, 190

    local parent
    pcall(function() parent = gethui and gethui() end)
    if not parent then parent = CoreGui end
    if not parent then parent = player:WaitForChild("PlayerGui") end
    local old = parent:FindFirstChild("ElysiumHub")
    if old then old:Destroy() end
    local screen = new("ScreenGui", { Name = "ElysiumHub", ResetOnSpawn = false, DisplayOrder = 999, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, parent)
    UI.screen = screen
    local win = round(new("Frame", { Name = "Window", Size = UDim2.new(0, W_, 0, H_), Position = UDim2.new(0.5, -W_ / 2, 0.5, -H_ / 2),
        BackgroundColor3 = C.bg, BorderSizePixel = 0, Active = true, Draggable = true }, screen), 14)
    edge(win, C.green2, 1.5)
    UI.window = win

    -- sidebar
    local side = round(new("Frame", { Size = UDim2.new(0, SIDE, 1, 0), BackgroundColor3 = C.side, BorderSizePixel = 0 }, win), 14)
    new("Frame", { Size = UDim2.new(0, 1, 1, 0), Position = UDim2.new(1, 0, 0, 0), BackgroundColor3 = C.line, BorderSizePixel = 0 }, side)
    local logo = round(new("Frame", { Size = UDim2.new(0, 38, 0, 38), Position = UDim2.new(0, 14, 0, 14), BackgroundColor3 = C.green }, side), 19)
    label(logo, { Size = UDim2.new(1, 0, 1, 0), Text = "🌿", TextSize = 20, TextXAlignment = Enum.TextXAlignment.Center })
    label(side, { Size = UDim2.new(1, -66, 0, 18), Position = UDim2.new(0, 60, 0, 15), Text = CONFIG.NAME, TextSize = 15, Font = Enum.Font.GothamBlack })
    label(side, { Size = UDim2.new(1, -66, 0, 14), Position = UDim2.new(0, 60, 0, 34), Text = "Snipe For Animals · " .. CONFIG.VERSION, TextSize = 11, TextColor3 = C.green, Font = Enum.Font.GothamMedium })
    local tabList = new("Frame", { Size = UDim2.new(1, -16, 0, 6 * 40), Position = UDim2.new(0, 8, 0, 66), BackgroundTransparency = 1 }, side)
    local stats = new("Frame", { Size = UDim2.new(1, -24, 0, 132), Position = UDim2.new(0, 12, 1, -140), BackgroundTransparency = 1 }, side)
    new("Frame", { Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = C.line, BorderSizePixel = 0 }, stats)
    local function stat(name, x, y)
        label(stats, { Size = UDim2.new(0.5, -4, 0, 12), Position = UDim2.new(x, 0, 0, y), Text = name, TextSize = 10, TextColor3 = C.muted })
        return label(stats, { Name = "Stat_" .. name, Size = UDim2.new(0.5, -4, 0, 18), Position = UDim2.new(x, 0, 0, y + 12), Text = "-", TextSize = 15, Font = Enum.Font.GothamBlack })
    end
    local stMoney, stIncome = stat("MONEY", 0, 8), stat("INCOME", 0.5, 8)
    local stStage, stCatches = stat("STAGE", 0, 44), stat("CATCHES", 0.5, 44)
    local stState = label(stats, { Name = "State", Size = UDim2.new(1, 0, 0, 30), Position = UDim2.new(0, 0, 0, 82), Text = "", TextSize = 11,
        TextColor3 = C.green, TextWrapped = true, TextTruncate = Enum.TextTruncate.None, TextYAlignment = Enum.TextYAlignment.Top })

    -- header
    local main = new("Frame", { Size = UDim2.new(1, -SIDE, 1, 0), Position = UDim2.new(0, SIDE, 0, 0), BackgroundTransparency = 1 }, win)
    local title = label(main, { Size = UDim2.new(1, -260, 0, 22), Position = UDim2.new(0, 20, 0, 12), Text = "", TextSize = 18, Font = Enum.Font.GothamBlack })
    local hint = label(main, { Size = UDim2.new(1, -260, 0, 14), Position = UDim2.new(0, 20, 0, 35), Text = "", TextSize = 12, TextColor3 = C.muted })
    local searchBox = edge(round(new("Frame", { Size = UDim2.new(0, 170, 0, 32), Position = UDim2.new(1, -250, 0, 13), BackgroundColor3 = C.surf }, main), 8), C.line)
    local search = new("TextBox", { Name = "Search", Size = UDim2.new(1, -20, 1, 0), Position = UDim2.new(0, 10, 0, 0), BackgroundTransparency = 1,
        Text = "", PlaceholderText = "Search features...", PlaceholderColor3 = C.dim, TextColor3 = C.text, Font = Enum.Font.GothamBold,
        TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, ClearTextOnFocus = false }, searchBox)
    local minimize = edge(round(new("TextButton", { Name = "Minimize", Size = UDim2.new(0, 32, 0, 32), Position = UDim2.new(1, -74, 0, 13),
        BackgroundColor3 = C.surf, Text = "–", TextColor3 = C.muted, Font = Enum.Font.GothamBold, TextSize = 16, AutoButtonColor = false }, main), 8), C.line)
    local close = edge(round(new("TextButton", { Name = "Close", Size = UDim2.new(0, 32, 0, 32), Position = UDim2.new(1, -38, 0, 13),
        BackgroundColor3 = C.surf, Text = "×", TextColor3 = C.muted, Font = Enum.Font.GothamBold, TextSize = 18, AutoButtonColor = false }, main), 8), C.line)
    new("Frame", { Size = UDim2.new(1, 0, 0, 1), Position = UDim2.new(0, 0, 0, 58), BackgroundColor3 = C.line, BorderSizePixel = 0 }, main)
    local content = new("ScrollingFrame", { Name = "Content", Size = UDim2.new(1, 0, 1, -98), Position = UDim2.new(0, 0, 0, 59), BackgroundTransparency = 1,
        BorderSizePixel = 0, ScrollBarThickness = 3, ScrollBarImageColor3 = C.green2, CanvasSize = UDim2.new(0, 0, 0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y }, main)
    new("Frame", { Size = UDim2.new(1, 0, 0, 1), Position = UDim2.new(1, 0, 1, -40), BackgroundColor3 = C.line, BorderSizePixel = 0 }, main)
    local footer = label(main, { Name = "Footer", Size = UDim2.new(1, -150, 0, 40), Position = UDim2.new(0, 20, 1, -40), Text = "", TextSize = 12,
        TextColor3 = C.muted, Font = Enum.Font.GothamMedium })
    local keyHint = label(main, { Size = UDim2.new(0, 130, 0, 40), Position = UDim2.new(1, -145, 1, -40), Text = "", TextSize = 11,
        TextColor3 = C.dim, TextXAlignment = Enum.TextXAlignment.Right })
    local pill = edge(round(new("TextButton", { Name = "Pill", Size = UDim2.new(0, 150, 0, 40), Position = UDim2.new(0.5, -75, 0, 12),
        BackgroundColor3 = C.bg, Text = "🌿  " .. CONFIG.NAME, TextColor3 = C.green, Font = Enum.Font.GothamBlack, TextSize = 13,
        AutoButtonColor = false, Visible = false }, screen), 20), C.green2, 1.5)

    function UI.notify(t, body)
        log("menu: " .. tostring(t) .. ": " .. tostring(body))
        pcall(function() footer.Text = ("%s  ·  %s  ·  %s"):format(tostring(t), tostring(body), os.date("%H:%M")) end)
    end

    local state = { tab = "home", search = "", rows = {} }
    local renderTabs, renderPage
    local function makeToggle(row, item)
        local track = round(new("TextButton", { Name = "Toggle_" .. item.id, Size = UDim2.new(0, 42, 0, 22), Position = UDim2.new(1, -58, 0, 12),
            BackgroundColor3 = C.track, Text = "", AutoButtonColor = false }, row), 11)
        local knob = round(new("Frame", { Size = UDim2.new(0, 16, 0, 16), Position = UDim2.new(0, 3, 0, 3), BackgroundColor3 = C.knob, BorderSizePixel = 0 }, track), 8)
        local function paint()
            local on = S[item.id] and true or false
            track.BackgroundColor3 = on and C.green or C.track
            knob.Position = on and UDim2.new(0, 23, 0, 3) or UDim2.new(0, 3, 0, 3)
            knob.BackgroundColor3 = on and C.dark or C.knob
        end
        track.MouseButton1Click:Connect(function()
            F.set(item.id, not S[item.id])
            paint()
            UI.notify(item.name, S[item.id] and "on" or "off")
        end)
        paint()
        return paint
    end
    local function makeRow(item, order)
        local tall = (item.t == "toggle" or item.desc) and 58 or 46
        local row = new("Frame", { Name = "Row_" .. item.id, Size = UDim2.new(1, -24, 0, tall), BackgroundColor3 = C.row, BorderSizePixel = 0, LayoutOrder = order }, nil)
        round(row, 9)
        label(row, { Size = UDim2.new(1, -190, 0, 18), Position = UDim2.new(0, 14, 0, 8), Text = item.name, TextSize = 14, Font = Enum.Font.GothamBlack })
        local sub = nil
        if item.desc or item.t == "toggle" then
            sub = label(row, { Name = "Sub", Size = UDim2.new(1, -170, 0, 16), Position = UDim2.new(0, 14, 0, 29), Text = item.desc or "", TextSize = 12, TextColor3 = C.muted })
        end
        local paint = nil
        if item.t == "toggle" then
            local p = makeToggle(row, item)
            paint = function()
                p()
                if sub then
                    local live = S[item.id] and (STATUS[item.id] or "On")
                    sub.Text = live and ("● " .. live) or (item.desc or "")
                    sub.TextColor3 = live and C.green or C.muted
                end
            end
        elseif item.t == "stepper" then
            local box = round(new("TextBox", { Name = "Value_" .. item.id, Size = UDim2.new(0, 84, 0, 26), Position = UDim2.new(1, -142, 0.5, -13),
                BackgroundColor3 = C.surf, Text = "", TextColor3 = C.text, Font = Enum.Font.GothamBlack, TextSize = 13, ClearTextOnFocus = false }, row), 6)
            local function show() box.Text = tostring(S[item.id]) .. item.unit end
            local function setv(v)
                F.set(item.id, math.floor(clamp(v, item.min, item.max) + 0.5))
                show()
            end
            local minus = round(new("TextButton", { Name = "Minus_" .. item.id, Size = UDim2.new(0, 26, 0, 26), Position = UDim2.new(1, -170, 0.5, -13),
                BackgroundColor3 = C.surf, Text = "−", TextColor3 = C.green, Font = Enum.Font.GothamBlack, TextSize = 16 }, row), 6)
            local plus = round(new("TextButton", { Name = "Plus_" .. item.id, Size = UDim2.new(0, 26, 0, 26), Position = UDim2.new(1, -52, 0.5, -13),
                BackgroundColor3 = C.surf, Text = "+", TextColor3 = C.green, Font = Enum.Font.GothamBlack, TextSize = 16 }, row), 6)
            minus.MouseButton1Click:Connect(function() setv(S[item.id] - item.step) end)
            plus.MouseButton1Click:Connect(function() setv(S[item.id] + item.step) end)
            box.FocusLost:Connect(function()
                local v = tonumber((tostring(box.Text):gsub("[^%d%.]", "")))
                if v then setv(v) UI.notify(item.name, "set to " .. tostring(S[item.id]) .. item.unit) else show() end
            end)
            show()
        elseif item.t == "amount" then
            local box = round(new("TextBox", { Name = "Value_" .. item.id, Size = UDim2.new(0, 110, 0, 28), Position = UDim2.new(1, -124, 0.5, -14),
                BackgroundColor3 = C.surf, Text = short(S[item.id]), TextColor3 = C.text, Font = Enum.Font.GothamBlack, TextSize = 13, ClearTextOnFocus = true }, row), 6)
            box.FocusLost:Connect(function()
                local v = parseAmount(box.Text)
                if v then F.set(item.id, v) UI.notify(item.name, "set to $" .. short(v) .. "/s") end
                box.Text = short(S[item.id])
            end)
        elseif item.t == "button" then
            local b = round(new("TextButton", { Name = "Run_" .. item.id, Size = UDim2.new(0, 64, 0, 28), Position = UDim2.new(1, -78, 0.5, -14),
                BackgroundColor3 = C.green, Text = "Run", TextColor3 = C.dark, Font = Enum.Font.GothamBlack, TextSize = 12, AutoButtonColor = true }, row), 8)
            b.MouseButton1Click:Connect(function()
                local ok, r = pcall(item.run)
                UI.notify(item.name, ok and tostring(r or "done") or ("failed: " .. tostring(r)))
                if renderPage then pcall(renderPage) end
            end)
        elseif item.t == "key" then
            local b = round(new("TextButton", { Name = "Key_" .. item.id, Size = UDim2.new(0, 110, 0, 26), Position = UDim2.new(1, -124, 0.5, -13),
                BackgroundColor3 = C.surf, Text = tostring(S[item.id]), TextColor3 = C.text, Font = Enum.Font.Code, TextSize = 12 }, row), 6)
            b.MouseButton1Click:Connect(function()
                local idx = 0
                for i, k in ipairs(MENU_KEYS) do if k == S[item.id] then idx = i end end
                F.set(item.id, MENU_KEYS[idx % #MENU_KEYS + 1])
                b.Text = S[item.id]
                UI.notify("Menu Key", S[item.id])
            end)
        end
        return row, paint
    end
    function renderTabs()
        for _, c in ipairs(tabList:GetChildren()) do c:Destroy() end
        for i, tab in ipairs(TABS) do
            local active = tab.id == state.tab and state.search == ""
            local b = round(new("TextButton", { Name = "Tab_" .. tab.id, Size = UDim2.new(1, 0, 0, 36), Position = UDim2.new(0, 0, 0, (i - 1) * 40),
                BackgroundColor3 = active and C.green or C.side, Text = "", AutoButtonColor = false }, tabList), 9)
            label(b, { Size = UDim2.new(1, -16, 1, 0), Position = UDim2.new(0, 12, 0, 0), Text = tab.icon .. "  " .. tab.label, TextSize = 14,
                Font = Enum.Font.GothamBlack, TextColor3 = active and C.dark or C.muted })
            b.MouseButton1Click:Connect(function()
                state.tab, state.search = tab.id, ""
                search.Text = ""
                renderTabs()
                renderPage()
            end)
        end
    end
    function renderPage()
        for _, c in ipairs(content:GetChildren()) do c:Destroy() end
        state.rows = {}
        new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center }, content)
        new("UIPadding", { PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10) }, content)
        local query = state.search:lower()
        local sections = {}
        if query ~= "" then
            for _, tab in ipairs(TABS) do
                for _, sec in ipairs(tab.sections) do
                    local hits = {}
                    for _, it in ipairs(sec.items or {}) do
                        if it.name:lower():find(query, 1, true) or (it.desc or ""):lower():find(query, 1, true) then hits[#hits + 1] = it end
                    end
                    if #hits > 0 then sections[#sections + 1] = { title = tab.label:upper() .. " · " .. sec.title, items = hits } end
                end
            end
            title.Text, hint.Text = "Search results", #sections .. " group(s) found"
        else
            for _, tab in ipairs(TABS) do
                if tab.id == state.tab then sections = tab.sections; title.Text, hint.Text = tab.label, tab.hint end
            end
        end
        if #sections == 0 then
            label(content, { Size = UDim2.new(1, -24, 0, 24), Text = 'Nothing matches "' .. state.search .. '"', TextSize = 13, TextColor3 = C.muted, LayoutOrder = 1 })
            return
        end
        local order = 0
        for _, sec in ipairs(sections) do
            order = order + 1
            label(content, { Size = UDim2.new(1, -24, 0, 20), Text = sec.title, TextSize = 11, Font = Enum.Font.GothamBlack, TextColor3 = C.green, LayoutOrder = order })
            for _, line in ipairs(sec.info or {}) do
                order = order + 1
                label(content, { Size = UDim2.new(1, -24, 0, 18), Text = "•  " .. line, TextSize = 12, TextColor3 = C.muted, LayoutOrder = order })
            end
            for _, it in ipairs(sec.items or {}) do
                order = order + 1
                local row, paint = makeRow(it, order)
                row.Parent = content
                if paint then state.rows[#state.rows + 1] = paint end
            end
        end
    end
    pcall(function()
        search:GetPropertyChangedSignal("Text"):Connect(function()
            if search.Text ~= state.search then state.search = search.Text renderTabs() renderPage() end
        end)
    end)
    search.FocusLost:Connect(function()
        if search.Text ~= state.search then state.search = search.Text renderTabs() renderPage() end
    end)
    local function setOpen(open) win.Visible = open; pill.Visible = not open end
    minimize.MouseButton1Click:Connect(function() setOpen(false) end)
    pill.MouseButton1Click:Connect(function() setOpen(true) end)
    close.MouseButton1Click:Connect(function() F.shutdown() end)
    UI.toggleOpen = function() setOpen(not win.Visible) end

    -- catch card, bottom right
    local cards = new("Frame", { Name = "Catches", Size = UDim2.new(0, 260, 0, 300), Position = UDim2.new(1, -276, 1, -330), BackgroundTransparency = 1 }, screen)
    new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Bottom }, cards)
    local cardNo = 0
    local SIZES = { { 30, "Colossal" }, { 20, "Gigantic" }, { 10, "Massive" }, { 5, "Huge" }, { 3, "Large" }, { 2, "Big" } }
    function UI.catchCard(info)
        if not screen.Parent then return end
        task.wait(0.8) -- the animal list arrives right after the catch
        local cash = G.cash(info.name)
        for _, p in pairs(N.pets and N.pets.Pets or {}) do
            if type(p) == "table" and info.petId ~= nil and p.Id == info.petId then cash = tonumber(p.Cash) or cash end
        end
        local list = {}
        for _, c in ipairs(cards:GetChildren()) do if isA(c, "Frame") then list[#list + 1] = c end end
        table.sort(list, function(a, b) return (a.LayoutOrder or 0) < (b.LayoutOrder or 0) end)
        while #list >= 4 do table.remove(list, 1):Destroy() end
        cardNo = cardNo + 1
        local card = edge(round(new("Frame", { Name = "Card", Size = UDim2.new(1, 0, 0, 62), BackgroundColor3 = C.surf, LayoutOrder = cardNo }, cards), 10), C.green, 1.5)
        local size = nil
        for _, s in ipairs(SIZES) do if not size and info.scale >= s[1] - 0.001 then size = s[2] end end
        label(card, { Size = UDim2.new(1, -20, 0, 18), Position = UDim2.new(0, 12, 0, 6), Text = "🌿 " .. G.shown(info.name), TextSize = 14, Font = Enum.Font.GothamBlack })
        label(card, { Size = UDim2.new(1, -20, 0, 14), Position = UDim2.new(0, 12, 0, 25), Text = ("%s%s%s"):format(G.tier(info.name) or "?",
            size and (" · " .. size) or "", info.mutation and (" · ✦ " .. tostring(info.mutation)) or ""), TextSize = 12, TextColor3 = C.muted })
        label(card, { Size = UDim2.new(1, -20, 0, 14), Position = UDim2.new(0, 12, 0, 42), Text = "$" .. short(cash) .. "/s", TextSize = 12, TextColor3 = C.green })
        task.delay(5, function() pcall(function() card:Destroy() end) end)
    end

    -- live refresh every half second
    function UI.refresh()
        stMoney.Text = "$" .. short(money())
        stIncome.Text = "$" .. short(attr("PetIncome")) .. "/s"
        stStage.Text = tostring(reach()) .. " · " .. short(attr("ScopePoints"))
        stCatches.Text = tostring(STATS.catches)
        stState.Text = "Now: " .. tostring(F.doing or "-") .. (F.watching() and " · watching to learn" or "")
        keyHint.Text = "Toggle: " .. tostring(S.MenuKey)
        for _, p in ipairs(state.rows) do pcall(p) end
    end
    renderTabs()
    renderPage()
end

-- ================== YOUR OWN INPUT ==================
do
    local WALK_KEYS = { W = true, A = true, S = true, D = true, Up = true, Down = true, Left = true, Right = true, Space = true }
    pcall(function()
        UIS.InputBegan:Connect(function(input, processed)
            local k = tostring(input.KeyCode):match("([%w]+)$")
            if k and k == S.MenuKey and not processed and UI.screen.Parent then UI.toggleOpen() return end
            if not processed and k and WALK_KEYS[k] then W.manualUntil = now() + CONFIG.MANUAL_PAUSE end
        end)
    end)
end

-- ================== THE PLANNER ==================
-- One thing at a time with your character: errands first (chest, buying, eggs,
-- selling), then quests, the Index, the cycle, sniping or training.
local ERRANDS = {
    { key = "FreeChest", need = F.chestNeeded, run = F.chestRun },
    { key = nil, need = F.buyNeeded, run = F.buyRun },
    { key = "AutoHatch", need = F.hatchNeeded, run = F.hatchRun },
    { key = nil, need = F.sellNeeded, run = F.sellRun },
}
local P = { lastReach = nil, errors = {} }
local function guarded(name, status, f, ...)
    local ok, r = pcall(f, ...)
    if not ok then
        local msg = tostring(r)
        if P.errors[name] ~= msg then P.errors[name] = msg; log(("ERROR in %s: %s"):format(name, msg)) end
        if status then STATUS[status] = "Error: " .. msg end
        task.wait(1)
        return nil
    end
    P.errors[name] = nil
    return r
end
function F.decide()
    local r = reach()
    if P.lastReach and r > P.lastReach then
        log(("new stage: %d"):format(r))
        UI.notify("New stage", "you can now reach stage " .. r)
        CYC.phase, CYC.base = "snipe", STATS.catches
    end
    P.lastReach = r
    local dummy = numAttr("AfkTargetLevel") >= 1
    local any = S.Cycle or S.AutoSnipe or S.AutoTrain or S.DailyQuests or S.CollectIndex
    if not any then return nil end
    if F.bagFull() then
        if dummy then return "train", nil, "bag full - training" end
        return "idle", nil, "bag full"
    end
    local q = F.activeQuest()
    if q then
        if q.Id == "Train" then
            if dummy then return "train", nil, "quest: train" end
        else
            return "snipe", F.questMode(q), "quest: " .. tostring(q.Id)
        end
    end
    local im = F.indexMode()
    if im then return "snipe", im, "collect index" end
    if S.Cycle then
        if not dummy then return "snipe", nil, "cycle (no target yet)" end
        if CYC.phase == "train" then
            local left = S.CycleTrain - (now() - CYC.since)
            if left > 0 then return "train", nil, ("cycle: training, %ds left"):format(math.floor(left)) end
            CYC.phase, CYC.base = "snipe", STATS.catches
            log("cycle: snipe")
        end
        local got = STATS.catches - CYC.base
        if got >= S.CycleSnipes then
            CYC.phase, CYC.since = "train", now()
            log("cycle: train")
            return "train", nil, "cycle: training"
        end
        return "snipe", nil, ("cycle: snipe %d/%d"):format(got, S.CycleSnipes)
    end
    if S.AutoSnipe then return "snipe", nil, "auto snipe" end
    if S.AutoTrain then return "train", nil, "auto training" end
    return nil
end
function F.ready()
    if attr("DataLoaded") == false then return false, "waiting for your data" end
    local tut = tonumber(attr("Tutorial"))
    if tut and tut < 8 then return false, "finish the game's tutorial first" end
    return true
end
function F.plan()
    local ok, why = F.ready()
    if not ok then F.doing = why task.wait(1) return end
    if W.manual() then F.doing = "you're walking - waiting" task.wait(0.5) return end
    for _, e in ipairs(ERRANDS) do
        if e.key == nil or S[e.key] then
            local job = guarded("errand", e.key, e.need)
            if job then
                F.doing = e.key or "errand"
                if W.training() then F.stopTraining() end
                guarded("errand", e.key, e.run, job)
                return
            end
        end
    end
    local what, mode, why2 = F.decide()
    F.doing = why2 or "idle"
    if what == "snipe" then
        if S.AutoTrain and not S.Cycle then STATUS.AutoTrain = "Waiting: " .. tostring(why2) end
        guarded("snipe", "AutoSnipe", F.snipeStep, mode)
        if S.Cycle then STATUS.Cycle = STATUS.AutoSnipe end
    elseif what == "train" then
        if S.AutoSnipe and not S.Cycle then STATUS.AutoSnipe = "Waiting: " .. tostring(why2) end
        guarded("train", "AutoTrain", F.trainStep, why2)
        if S.Cycle then STATUS.Cycle = ("%s · %s"):format(why2, STATUS.AutoTrain or "") end
    else
        task.wait(0.5)
    end
end
local function loop(pause, f)
    task.spawn(function()
        while UI.screen.Parent do
            f()
            task.wait(pause)
        end
    end)
end
function F.shutdown()
    for k in pairs(DEFAULTS) do if type(DEFAULTS[k]) == "boolean" then S[k] = false end end
    pcall(F.idleConnections, true)
    F.watchOff()
    pcall(F.unhide)
    pcall(function() if writefile then writeFile(CONFIG.FOLDER .. "/log.txt", table.concat(LOG.lines, "\n")) end end)
    UI.screen:Destroy()
end
F.watchNeeded = function() return S.AutoHatch and not LEARN.hatch end
loop(0.1, F.plan)
loop(0.25, function() if S.AutoTap then guarded("tap", "AutoTap", F.tapStep) end end)
loop(1, function() if S.EquipBest then guarded("equip", "EquipBest", F.equipStep) end end)
loop(2, function() if S.DailyQuests then guarded("quests", "DailyQuests", F.questStep) end end)
loop(15, function() if S.ClaimTrails then guarded("trails", "ClaimTrails", F.trailStep) end end)
loop(5, function() if S.OfflineEarnings then guarded("offline", "OfflineEarnings", F.offlineStep) end end)
loop(0.5, function() guarded("hide", "HideOthersPets", F.hideStep) end)
loop(1, function() if F.watchNeeded() then F.watchOn() else F.watchOff() end end)
loop(10, function()
    if S.AntiAFK then
        F.idleConnections(false)
        F.afkPoke()
        STATUS.AntiAFK = ("Active · %d nudges"):format(AFK.count)
    end
    if S.AutoRejoin then STATUS.AutoRejoin = REJOIN.queued and "On · the hub reloads after a rejoin" or ("On (save the hub as " .. CONFIG.HUB_FILE .. " in your workspace)") end
end)
loop(30, function()
    local t = now()
    for id, d in pairs(N.herd) do if t - (d.seenAt or t) > 900 then N.herd[id] = nil end end
    for id, b in pairs(F.blocked) do if b < t then F.blocked[id] = nil end end
end)
loop(10, function()
    if LOG.dirty and writefile then LOG.dirty = false writeFile(CONFIG.FOLDER .. "/log.txt", table.concat(LOG.lines, "\n")) end
end)
loop(0.5, function() pcall(UI.refresh) end)
task.spawn(function() -- menu gone (closed or the hub started again): clean up
    while UI.screen.Parent do task.wait(1) end
    F.watchOff()
    pcall(F.unhide)
    pcall(F.idleConnections, true)
end)

-- start: switches that were on last time come back on
for k, v in pairs(DEFAULTS) do if type(v) == "boolean" and S[k] and F.ON[k] then pcall(F.ON[k], true) end end
N.send("EggAction", "Sync") -- ask the game for your animal list
UI.notify(CONFIG.NAME, configLoaded and "loaded (settings restored)" or "loaded")
log(("Elysium Hub started · stage %d · $%s · KillLock %ss · tap %.1f-%.1f s · range wall z=%s"):format(reach(), short(money()),
    tostring(G.KILL_LOCK), G.TAP_GAP[1], G.TAP_GAP[2], tostring(F.wallZ() or "?")))