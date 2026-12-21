-- Game: everything we read from the WoW client, in one place.
-- Sync.lua only talks to this table, so tests can replace it with a fake.
local _, SF = ...
local G = {}
SF.Game = G

local completedCache = {}   -- questID -> true (only ever grows)
local log = {}              -- questID -> { title, level, complete, objectives }

-- Player ------------------------------------------------------------------
function G.Player()
  local _, race = UnitRace("player")
  local _, class = UnitClass("player")
  return {
    level = UnitLevel("player"),
    xp = UnitXP("player"),
    xpMax = UnitXPMax("player"),
    rested = GetXPExhaustion and GetXPExhaustion() or 0,
    race = (race or ""):lower(),
    class = (class or ""):lower(),
    faction = UnitFactionGroup("player"),
  }
end

-- Completed quests --------------------------------------------------------
function G.LoadCompleted()
  local t
  if GetQuestsCompleted then
    t = GetQuestsCompleted()
  elseif C_QuestLog and C_QuestLog.GetAllCompletedQuestIDs then
    t = {}
    for _, id in ipairs(C_QuestLog.GetAllCompletedQuestIDs() or {}) do t[id] = true end
  end
  for id in pairs(t or {}) do completedCache[id] = true end
end

function G.MarkCompleted(id) if id then completedCache[id] = true end end

function G.IsCompleted(id)
  if completedCache[id] then return true end
  -- you said "Already done" (the game doesn't flag every quest, e.g. some Forever ones)
  if G.doneByHand and G.doneByHand[id] then return true end
  local fn = (C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted) or IsQuestFlaggedCompleted
  if fn and fn(id) then
    completedCache[id] = true
    return true
  end
  return false
end

-- Quest log ---------------------------------------------------------------
local function readObjectives(index, questID)
  local out = {}
  if GetNumQuestLeaderBoards and GetQuestLogLeaderBoard then
    for j = 1, (GetNumQuestLeaderBoards(index) or 0) do
      local text, _, finished = GetQuestLogLeaderBoard(j, index)
      local have, need = (text or ""):match("(%d+)%s*/%s*(%d+)")
      out[#out + 1] = { text = text or "", done = finished and true or false,
                        have = tonumber(have), need = tonumber(need) }
    end
  elseif C_QuestLog and C_QuestLog.GetQuestObjectives then
    for _, o in ipairs(C_QuestLog.GetQuestObjectives(questID) or {}) do
      out[#out + 1] = { text = o.text or "", done = o.finished and true or false,
                        have = o.numFulfilled, need = o.numRequired }
    end
  end
  return out
end

function G.ScanLog()
  wipe(log)
  if GetQuestLogTitle then
    local n = GetNumQuestLogEntries()
    for i = 1, n do
      local title, level, _, isHeader, _, isComplete, _, questID = GetQuestLogTitle(i)
      if not isHeader and questID and questID > 0 then
        log[questID] = { title = title, level = level, complete = (isComplete == 1), index = i,
                         objectives = readObjectives(i, questID) }
      end
    end
  elseif C_QuestLog and C_QuestLog.GetNumQuestLogEntries then
    for i = 1, C_QuestLog.GetNumQuestLogEntries() do
      local info = C_QuestLog.GetInfo(i)
      if info and not info.isHeader and info.questID and info.questID > 0 then
        log[info.questID] = { title = info.title, level = info.level, index = i,
                              complete = C_QuestLog.IsComplete(info.questID) and true or false,
                              objectives = readObjectives(i, info.questID) }
      end
    end
  end
  -- a quest with no objectives that is in the log is "ready" as soon as you have it
  for _, q in pairs(log) do
    if not q.complete and #q.objectives == 0 then q.complete = true end
  end
end

-- A quest under a collapsed header in the quest log isn't listed by GetQuestLogTitle;
-- the client still knows you're on it (no objective details then).
local hiddenLog = {}
function G.LogQuest(id)
  if log[id] then return log[id] end
  if id and C_QuestLog and C_QuestLog.IsOnQuest then
    local ok, on = pcall(C_QuestLog.IsOnQuest, id)
    if ok and on then
      hiddenLog[id] = hiddenLog[id] or { title = nil, objectives = {}, complete = false, hidden = true }
      return hiddenLog[id]
    end
  end
  return nil
end

-- Open the world map at a step's place, with the quest selected (Forever's map shows the
-- quest log beside it). Only through the client's own calls: opening Blizzard's panels or
-- setting the map from addon code taints Forever's UI (its gamepad action bars then error
-- and protected actions get blocked) - the same way Questie does it. Not in combat, and
-- not in controller mode. Returns what it did ("log", "map") and a reason when it can't.
function G.OpenQuest(id, point)
  local opened = {}
  if InCombatLockdown and InCombatLockdown() then return opened, "combat" end
  if InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() then return opened, "gamepad" end
  local have = id and log[id]
  if have and C_QuestLog and C_QuestLog.SetSelectedQuest then
    if pcall(C_QuestLog.SetSelectedQuest, id) then opened[#opened + 1] = "log" end
  end
  if point and point.map and C_Map and C_Map.OpenWorldMap then
    if pcall(C_Map.OpenWorldMap, point.map) then opened[#opened + 1] = "map" end
  elseif have and QuestUtil and QuestUtil.OpenQuestDetails then
    if pcall(QuestUtil.OpenQuestDetails, id) then opened[#opened + 1] = "details" end
  end
  return opened
end
function G.LogQuests() return log end
-- how many quests the log holds, and how many it can hold (20 in classic)
function G.LogCount()
  local n = 0
  for _ in pairs(log) do n = n + 1 end
  return n
end
function G.LogMax()
  local f = C_QuestLog and C_QuestLog.GetMaxNumQuestsCanAccept
  local ok, n = false, nil
  if f then ok, n = pcall(f) end
  return (ok and type(n) == "number" and n > 0) and n or 20
end

-- Questie database (optional) ----------------------------------------------
-- QuestieDB exposes LibQuestieDB.<Quest|Npc|Object|Item>.Get(id, field).
-- Older Questie versions only have QuestieDB.Query*Single; both are supported.
local legacy
local function entity(kind)
  local lib = _G.LibQuestieDB
  if lib and lib[kind] and lib[kind].Get then return lib[kind].Get end
  if not legacy and QuestieLoader and QuestieLoader.ImportModule then
    local ok, db = pcall(QuestieLoader.ImportModule, QuestieLoader, "QuestieDB")
    if ok and type(db) == "table" and db.QueryQuestSingle then legacy = db end
  end
  if legacy then
    local fn = ({ Quest = legacy.QueryQuestSingle, Npc = legacy.QueryNPCSingle,
                  Object = legacy.QueryObjectSingle, Item = legacy.QueryItemSingle })[kind]
    return fn
  end
end

local cache = { Quest = {}, Npc = {}, Object = {}, Item = {} }
local NONE = {}
local function query(kind, id, field)
  if not id then return nil end
  local key = id .. ":" .. field
  local v = cache[kind][key]
  if v ~= nil then if v == NONE then return nil end return v end
  local get = entity(kind)
  if not get then return nil end  -- not loaded yet: don't cache, try again later
  local ok, res = pcall(get, id, field)
  if not ok then res = nil end
  cache[kind][key] = (res == nil) and NONE or res
  return res
end

-- Questie builds its database a little after login; forget empty answers from before that.
function G.ClearQuestieCache()
  for _, t in pairs(cache) do for k in pairs(t) do t[k] = nil end end
  if SF.Sync and SF.Sync.ResetParts then SF.Sync.ResetParts() end
  if G.ClearElite then G.ClearElite() end
  if G.ResetDoable then G.ResetDoable() end
end

function G.Questie(id, field) return query("Quest", id, field) end

-- A dungeon quest (Questie files it under a dungeon: "zoneOrSort" is the dungeon's area),
-- e.g. the Ruins of Lordaeron quests you take inside the dungeon.
-- Returns the dungeon's area id, or nil.
local zoneDB
local dungeonCache = {}
function G.QuestDungeonZone(id)
  if dungeonCache[id] ~= nil then return dungeonCache[id] or nil end
  local zone = G.Questie(id, "zoneOrSort")
  if type(zone) ~= "number" or zone <= 0 then return nil end  -- unknown yet: ask again later
  if not zoneDB and QuestieLoader and QuestieLoader.ImportModule then
    local ok, z = pcall(QuestieLoader.ImportModule, QuestieLoader, "ZoneDB")
    zoneDB = ok and type(z) == "table" and z or false
  end
  local is = false
  if zoneDB and zoneDB.IsDungeonZone then
    local ok, res = pcall(zoneDB.IsDungeonZone, zone)
    is = ok and res and true or false
  end
  dungeonCache[id] = is and zone or false
  return is and zone or nil
end
function G.IsDungeonQuest(id) return G.QuestDungeonZone(id) ~= nil end

-- an area's name ("Ruins of Lordaeron")
function G.AreaName(area)
  local ok, name = pcall(function() return C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(area) end)
  return ok and name or nil
end
function G.Npc(id, field) return query("Npc", id, field) end
function G.Object(id, field) return query("Object", id, field) end
function G.Item(id, field) return query("Item", id, field) end
function G.HasQuestie() return entity("Quest") ~= nil end

function G.AllQuestIds()
  local lib = _G.LibQuestieDB
  if lib and lib.Quest and lib.Quest.GetAllIds then
    local ok, ids = pcall(lib.Quest.GetAllIds)
    if ok and type(ids) == "table" then return ids end
  end
  return nil
end

-- Questie stores spawns per AreaTable id; the map API wants uiMapIDs.
local zoneDB
function G.UiMapForArea(areaId)
  if not zoneDB and QuestieLoader and QuestieLoader.ImportModule then
    local ok, z = pcall(QuestieLoader.ImportModule, QuestieLoader, "ZoneDB")
    if ok and type(z) == "table" and z.GetUiMapIdByAreaId then zoneDB = z end
  end
  if not zoneDB then return nil end
  local ok, id = pcall(zoneDB.GetUiMapIdByAreaId, zoneDB, areaId)
  return ok and id or nil
end

-- Names and levels --------------------------------------------------------
function G.QuestName(id, fallback)
  local q = log[id]
  if q and q.title then return q.title end
  if C_QuestLog and C_QuestLog.GetTitleForQuestID then
    local t = C_QuestLog.GetTitleForQuestID(id)
    if t and t ~= "" then return t end
  end
  local t = G.Questie(id, "name")
  if type(t) == "string" and t ~= "" then return t end
  return fallback or ("Quest " .. id)
end

function G.QuestLevel(id)
  local q = log[id]
  if q and q.level and q.level > 0 then return q.level end
  local l = G.Questie(id, "questLevel")
  if type(l) == "number" and l > 0 then return l end
  return nil
end

-- Quests that can't both be done: Questie lists them as exclusiveTo.
function G.ExclusiveDone(id)
  local ex = G.Questie(id, "exclusiveTo")
  if type(ex) ~= "table" then return false end
  for _, other in ipairs(ex) do
    if G.IsCompleted(other) or log[other] then return true end
  end
  return false
end

-- Questie's own "can you take it?": done, hidden, race/class, reputation, profession,
-- an alternative quest done, the follow-up already done, parent quest. nil = Questie can't say.
local questieDB
local function questieModule()
  if questieDB == nil then
    questieDB = false
    if QuestieLoader and QuestieLoader.ImportModule then
      local ok, m = pcall(QuestieLoader.ImportModule, QuestieLoader, "QuestieDB")
      if ok and type(m) == "table" and m.IsDoable then questieDB = m end
    end
  end
  return questieDB or nil
end
-- Questie's answer can turn from yes to no during a session for no reason we can see (the
-- whole next zone at once; right again after /reload). A yes is kept for the session: what
-- really makes a quest unavailable later (done, an alternative done, in your log) we check
-- ourselves. Flips are kept with Questie's reason, for /sf report.
local doableSeen = {}
G.questieFlips = {}
function G.ResetDoable() doableSeen = {} end
function G.QuestieDoable(id)
  local db = questieModule()
  if not db then return nil end
  local ok, r = pcall(db.IsDoable, id)
  if not ok then return nil end
  if r then doableSeen[id] = true return true end
  if doableSeen[id] then
    if not G.questieFlips[id] then G.questieFlips[id] = G.QuestieWhy(id) or "?" end
    return true
  end
  return false
end
-- Questie's reason in words (for /sf quest)
function G.QuestieWhy(id)
  local db = questieModule()
  if not (db and db.IsDoableVerbose) then return nil end
  local ok, t = pcall(db.IsDoableVerbose, id, false, true, false)
  return ok and t ~= nil and tostring(t) or nil
end

-- Prerequisites you still lack (Questie: preQuestSingle = any one of them,
-- preQuestGroup = all of them). nil when nothing is missing.
function G.MissingPre(id)
  local miss
  local single = G.Questie(id, "preQuestSingle")
  if type(single) == "table" and #single > 0 then
    local ok = false
    for _, p in ipairs(single) do if G.IsCompleted(p) then ok = true break end end
    if not ok then miss = { any = single } end
  end
  local group = G.Questie(id, "preQuestGroup")
  if type(group) == "table" then
    local all = {}
    for _, p in ipairs(group) do if not G.IsCompleted(p) then all[#all + 1] = p end end
    if #all > 0 then miss = miss or {}; miss.all = all end
  end
  return miss
end

function G.RequiredLevel(id)
  local r = G.Questie(id, "requiredLevel")
  return type(r) == "number" and r > 0 and r or nil
end

-- the zone a map belongs to: inside a cave or a starting valley the game gives a smaller map
-- (mapType above 3), and quests are filed under the zone
function G.ZoneMap(map)
  local get = C_Map and C_Map.GetMapInfo
  for _ = 1, 4 do
    local info = map and get and get(map)
    if not (info and info.mapType and info.mapType > 3 and info.parentMapID and info.parentMapID > 0) then break end
    map = info.parentMapID
  end
  return map
end

-- Could you take this quest right now (e.g. if a friend shares it)?
function G.CanTake(id, playerLevel)
  if G.IsCompleted(id) or log[id] then return false end
  local req = G.RequiredLevel(id)
  if req and req > playerLevel then return false end
  if G.IsGray(G.QuestLevel(id), playerLevel) then return false end
  if G.ExclusiveDone(id) then return false end
  return G.MissingPre(id) == nil
end

function G.IsGray(questLevel, playerLevel)
  if not questLevel then return false end
  local range = GetQuestGreenRange and GetQuestGreenRange()
  if not range then
    range = (playerLevel <= 5 and 5) or (playerLevel <= 39 and 5 + math.floor(playerLevel / 10)) or 9
  end
  return questLevel < playerLevel - range
end

-- Items -------------------------------------------------------------------
function G.ItemCount(id)
  local fn = (C_Item and C_Item.GetItemCount) or GetItemCount
  return fn and fn(id) or 0
end

function G.ItemName(id, fallback)
  local name = GetItemInfo and GetItemInfo(id)
  if not name and C_Item and C_Item.GetItemNameByID then name = C_Item.GetItemNameByID(id) end
  return name or fallback or ("item " .. id)
end

-- Items with a "Use:" effect have a spell.
function G.ItemUsable(id)
  local fn = (C_Item and C_Item.GetItemSpell) or GetItemSpell
  return fn and fn(id) ~= nil or false
end

function G.ItemIcon(id)
  local fn = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
  return fn and fn(id) or "Interface\\Icons\\INV_Misc_QuestionMark"
end

-- Forever runs the modern quest log (C_QuestLog). Its old global functions (SelectQuestLogEntry,
-- AddQuestWatch, QuestWatch_Update...) run Blizzard's own UI code; called from an addon that
-- code is tainted and Forever then blocks Blizzard actions later (gamepad action bars, Logout).
-- So on such a client only C_QuestLog's own functions are used, and never on a timer or event
-- for something the player didn't click.
function G.ModernQuestLog()
  return C_QuestLog ~= nil and C_QuestLog.SetSelectedQuest ~= nil
end
-- select a quest in the log for a following call (abandon, share); true when selected
function G.SelectQuest(id)
  if G.ModernQuestLog() then return pcall(C_QuestLog.SetSelectedQuest, id) end
  if not (SelectQuestLogEntry and GetQuestLogTitle) then return false end
  for i = 1, GetNumQuestLogEntries() do
    local _, _, _, isHeader, _, _, _, questID = GetQuestLogTitle(i)
    if not isHeader and questID == id then SelectQuestLogEntry(i) return true end
  end
  return false
end

-- Quest XP straight from the quest log (exact, includes the low-level penalty).
-- Modern log: asked by quest id, nothing is selected. Old log: selecting a log entry fires
-- QUEST_LOG_UPDATE, so each quest is read only once.
local logXP = {}
function G.ReadLogXP()
  if G.ModernQuestLog() then
    if not (GetQuestLogRewardXP and GetQuestLogTitle) then return end
    for i = 1, GetNumQuestLogEntries() do
      local _, _, _, isHeader, _, _, _, questID = GetQuestLogTitle(i)
      if not isHeader and questID and questID > 0 and logXP[questID] == nil then
        local ok, xp = pcall(GetQuestLogRewardXP, questID)
        logXP[questID] = ok and type(xp) == "number" and xp or 0
      end
    end
    return
  end
  if not (GetQuestLogRewardXP and SelectQuestLogEntry and GetQuestLogSelection and GetQuestLogTitle) then return end
  if QuestLogFrame and QuestLogFrame:IsShown() then return end
  if InCombatLockdown and InCombatLockdown() then return end
  local prev, changed = GetQuestLogSelection(), false
  for i = 1, GetNumQuestLogEntries() do
    local _, _, _, isHeader, _, _, _, questID = GetQuestLogTitle(i)
    if not isHeader and questID and questID > 0 and logXP[questID] == nil then
      SelectQuestLogEntry(i)
      logXP[questID] = GetQuestLogRewardXP() or 0
      changed = true
    end
  end
  if changed then SelectQuestLogEntry(prev or 0) end
end

-- quest XP drops as you level, so read it again after a level up
function G.ClearLogXP() for k in pairs(logXP) do logXP[k] = nil end end

function G.LogXP(id)
  local v = logXP[id]
  if v and v > 0 then return v end
  return nil
end

-- World positions (HereBeDragons, loaded by Guidelime and Questie) ----------
local HBD
local function hbd()
  if not HBD and LibStub then HBD = LibStub("HereBeDragons-2.0", true) end
  return HBD
end

-- uiMapID, x, y (0-100) -> world x, y, instance
function G.World(mapID, x, y)
  local h = hbd()
  if not (h and mapID and x and y) then return nil end
  local wx, wy, inst = h:GetWorldCoordinatesFromZone(x / 100, y / 100, mapID)
  if not wx then return nil end
  return wx, wy, inst
end

-- Where your corpse is, while you're dead or a ghost (nil when alive or unknown). The game
-- gives it per map, so the zone you're in is asked first, then the maps above it (the
-- corpse can be in the next zone over from the graveyard).
function G.Corpse()
  if not (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) then return nil end
  if not (C_DeathInfo and C_DeathInfo.GetCorpseMapPosition) then return nil end
  local map = G.PlayerMap()
  for _ = 1, 4 do
    if not map then break end
    local ok, pos = pcall(C_DeathInfo.GetCorpseMapPosition, map)
    local x, y = ok and pos and G.Plain(pos.x), ok and pos and G.Plain(pos.y)
    if x and y and (x > 0 or y > 0) then
      local wx, wy, inst = G.World(map, x * 100, y * 100)
      if wx then return { map = map, x = x * 100, y = y * 100, wx = wx, wy = wy, inst = inst, radius = 0 } end
    end
    local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
    map = info and info.parentMapID
    if map == 0 then map = nil end
  end
  return nil
end

-- world x, y -> map x, y (0-100) on the given uiMapID
function G.ZoneCoords(wx, wy, mapID)
  local h = hbd()
  if not (h and mapID) then return nil end
  local x, y = h:GetZoneCoordinatesFromWorld(wx, wy, mapID, true)
  if not x then return nil end
  return x * 100, y * 100
end

function G.PlayerWorld()
  local h = hbd()
  if not h then return nil end
  local x, y, inst = h:GetPlayerWorldPosition()
  return G.Plain(x), G.Plain(y), inst
end

-- yards between two world points (nil if on different continents)
function G.Distance(a, b)
  if not (a and b and a.inst == b.inst) then return nil end
  local dx, dy = a.wx - b.wx, a.wy - b.wy
  return math.sqrt(dx * dx + dy * dy)
end

-- angle (radians, counter-clockwise from facing) and yards from player to a point
function G.Vector(p)
  local h = hbd()
  local px, py, inst = G.PlayerWorld()
  if not (h and px and p and p.inst == inst) then return nil end
  local angle, dist = h:GetWorldVector(inst, px, py, p.wx, p.wy)
  if not angle then return nil end
  local facing = G.Plain(GetPlayerFacing and GetPlayerFacing())
  if not facing then return nil end
  return angle - facing, dist
end

-- Zone name (as written in TUG) -> uiMapID, built once from the map tree.
local mapByName
function G.MapIdByName(name)
  if not name then return nil end
  if not mapByName then
    mapByName = {}
    if C_Map and C_Map.GetMapChildrenInfo then
      for _, root in ipairs({ 947, 946, 1414, 1415, 1945 }) do
        local ok, kids = pcall(C_Map.GetMapChildrenInfo, root, nil, true)
        if ok and kids then
          for _, m in ipairs(kids) do
            local key = m.name and m.name:lower()
            if key and (not mapByName[key] or m.mapType == 3) then mapByName[key] = m.mapID end
          end
        end
      end
    end
  end
  return mapByName[name:lower()]
end

-- Running speed in yards per second (remembers the last speed while moving).
local lastSpeed = 7
-- The client can hand out "secret" values (e.g. in combat) that addons may not compare:
-- treat them as unknown.
function G.Plain(v)
  if v == nil then return nil end
  if issecretvalue and issecretvalue(v) then return nil end
  local ok = pcall(function() return v > -1 end)
  return ok and v or nil
end
function G.Speed()
  local s = G.Plain(GetUnitSpeed and GetUnitSpeed("player"))
  if s and s > 0 and not (UnitOnTaxi and UnitOnTaxi("player")) then lastSpeed = math.max(7, math.min(s, 14)) end
  return lastSpeed
end

-- Speed / grind helpers -----------------------------------------------------
-- Raw NPC field without our cache (for the one-time background scan of all mobs).
function G.NpcRaw(id, field)
  local get = entity("Npc")
  if not get then return nil end
  local ok, v = pcall(get, id, field)
  return ok and v or nil
end

function G.AllNpcIds()
  local lib = _G.LibQuestieDB
  if lib and lib.Npc and lib.Npc.GetAllIds then
    local ok, ids = pcall(lib.Npc.GetAllIds)
    if ok and type(ids) == "table" then return ids end
  end
  return nil
end

-- Elite quest: Questie's own tag if it has one, else "an objective mob is elite".
local eliteCache = {}
function G.ClearElite() for k in pairs(eliteCache) do eliteCache[k] = nil end end
function G.QuestIsElite(id)
  if eliteCache[id] ~= nil then return eliteCache[id] end
  local elite = false
  if QuestieLoader and QuestieLoader.ImportModule then
    local ok, db = pcall(QuestieLoader.ImportModule, QuestieLoader, "QuestieDB")
    if ok and type(db) == "table" and db.IsGroupQuest then
      local ok2, v = pcall(db.IsGroupQuest, id)
      if ok2 and v then elite = true end
    end
  end
  if not elite then
    local obj = G.Questie(id, "objectives")
    for _, o in ipairs(type(obj) == "table" and obj[1] or {}) do
      local rank = G.Npc(o[1], "rank")
      if type(rank) == "number" and rank >= 1 and rank ~= 4 then elite = true end
    end
  end
  eliteCache[id] = elite
  return elite
end

-- Seconds until the hearthstone is ready (0 = ready).
function G.HearthCooldown()
  local fn = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
  if not fn then return 0 end
  local start, duration = fn(6948)
  if not (start and duration) or start == 0 or duration <= 1.5 then return 0 end
  return math.max(0, start + duration - GetTime())
end

-- Group ---------------------------------------------------------------------
function G.MyName() return UnitName("player") end
-- Is this sender me? Addon messages come back to the one who sent them, and the sender's
-- name can be written differently than UnitName gives it (with a realm, or with more
-- after the name, "Grim Steelmount" for Grim). Me must never count as a group member.
function G.IsMe(name)
  if not name or name == "" then return false end
  local me = UnitName("player")
  if not me or me == "" then return false end
  if name == me then return true end
  local bare = name:gsub("%-.*$", "")
  if bare == me then return true end
  if GetUnitName then
    local full = GetUnitName("player", true)
    if full and (name == full or bare == full) then return true end
  end
  if bare:sub(1, #me + 1) == me .. " " or me:sub(1, #bare + 1) == bare .. " " then return true end
  return false
end

-- party members' names (not raids: a route for 40 people makes no sense)
-- in a party at all (also with "Level on your own" on; not in a raid)
function G.InRealParty()
  if IsInRaid and IsInRaid() then return false end
  for i = 1, 4 do
    local name = UnitName("party" .. i)
    if name and name ~= UNKNOWNOBJECT then return true end
  end
  return false
end

-- "Level on your own" (/sf solo): a group that's only social counts as no group
function G.PartyNames()
  local out = {}
  if IsInRaid and IsInRaid() then return out end
  if StigfinnarenDB and StigfinnarenDB.solo then return out end
  for i = 1, 4 do
    local name = UnitName("party" .. i)
    if name and name ~= UNKNOWNOBJECT then out[#out + 1] = name end
  end
  return out
end

function G.GroupSize() return #G.PartyNames() + 1 end

function G.LeaderName()
  if UnitIsGroupLeader and UnitIsGroupLeader("player") then return G.MyName() end
  for i = 1, 4 do
    if UnitIsGroupLeader and UnitIsGroupLeader("party" .. i) then return UnitName("party" .. i) end
  end
  return nil
end

-- Share a quest from your log with the group (the game asks them to accept).
function G.ShareQuest(id)
  if not QuestLogPushQuest or not log[id] then return false end
  if not G.SelectQuest(id) then return false end
  QuestLogPushQuest()
  return true
end

function G.InInstance()
  return IsInInstance and IsInInstance() and true or false
end

-- Position ----------------------------------------------------------------
function G.PlayerMap()
  return C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player") or nil
end

-- returns zoneName, x, y (0-100) or nil
function G.Position()
  if not (C_Map and C_Map.GetBestMapForUnit) then return nil end
  local mapID = C_Map.GetBestMapForUnit("player")
  if not mapID then return nil end
  local pos = C_Map.GetPlayerMapPosition(mapID, "player")
  local info = C_Map.GetMapInfo(mapID)
  if not (pos and info) then return nil end
  local x, y = pos:GetXY()
  return info.name, x * 100, y * 100
end
