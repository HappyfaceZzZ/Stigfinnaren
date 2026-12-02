-- ClassQuests: tells you when a quest for your class is available.
-- The route itself is the same for every class; class quests are only suggested.
-- Questie knows which quests are class-only (requiredClasses). We scan its quest
-- list once in the background (a few hundred ids per frame) and remember the result.
local _, SF = ...
local CQ = {}
SF.ClassQuests = CQ

local CLASS_BIT = { warrior = 1, paladin = 2, hunter = 4, rogue = 8, priest = 16, deathknight = 32,
                    shaman = 64, mage = 128, warlock = 256, monk = 512, druid = 1024 }
local RACE_BIT = { human = 1, orc = 2, dwarf = 4, nightelf = 8, scourge = 16, tauren = 32, gnome = 64, troll = 128 }

local function band(a, b)
  if bit and bit.band then return bit.band(a, b) end
  local r, p = 0, 1
  while a > 0 and b > 0 do
    if a % 2 == 1 and b % 2 == 1 then r = r + p end
    a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2
  end
  return r
end

-- number of classes in a class mask (a quest for 1-2 classes is a class quest)
function CQ.Bits(n)
  local c = 0
  while n > 0 do
    if n % 2 == 1 then c = c + 1 end
    n = math.floor(n / 2)
  end
  return c
end

CQ.list = nil      -- quest ids for this class (after scan)
local scanning = false

-- Start the background scan (once per login).
function CQ.Scan(Game, player, done)
  if scanning or CQ.list then return end
  local classBit = CLASS_BIT[player.class]
  local ids = Game.AllQuestIds()
  if not (classBit and ids) then return end
  scanning = true
  local found, i = {}, 1
  local ticker
  ticker = C_Timer.NewTicker(0.02, function()
    local stop = math.min(i + 400, #ids)
    for k = i, stop do
      local id = ids[k]
      local rc = Game.Questie(id, "requiredClasses")
      if type(rc) == "number" and rc > 0 and band(rc, classBit) > 0 and CQ.Bits(rc) <= 2 then
        found[#found + 1] = id
      end
    end
    i = stop + 1
    if i > #ids then
      ticker:Cancel()
      -- nothing found usually means Questie wasn't ready yet: allow another scan
      CQ.list, scanning = (#found > 0) and found or nil, false
      if done then done() end
    end
  end)
end

local function chainStartDone(id, Game)
  local single = Game.Questie(id, "preQuestSingle")
  if type(single) == "table" and #single > 0 then
    local any = false
    for _, p in ipairs(single) do if Game.IsCompleted(p) then any = true end end
    if not any then return false end
  end
  local group = Game.Questie(id, "preQuestGroup")
  if type(group) == "table" then
    for _, p in ipairs(group) do if not Game.IsCompleted(p) then return false end end
  end
  return true
end

-- Class quests you can pick up right now and have not done.
function CQ.Available(player, Game, dismissed)
  local out = {}
  if not CQ.list then return out end
  local raceBit = RACE_BIT[player.race]
  for _, id in ipairs(CQ.list) do
    if not Game.IsCompleted(id) and not Game.LogQuest(id) and not (dismissed and dismissed[id]) then
      local req = Game.Questie(id, "requiredLevel") or 1
      local ql = Game.Questie(id, "questLevel") or req
      local rr = Game.Questie(id, "requiredRaces") or 0
      local raceOk = (rr == 0) or (not raceBit) or band(rr, raceBit) > 0
      local starts = Game.Questie(id, "startedBy")
      local hasGiver = type(starts) == "table" and ((starts[1] and #starts[1] > 0) or (starts[2] and #starts[2] > 0))
      if raceOk and hasGiver and req <= player.level and ql >= player.level - 6
         and not Game.ExclusiveDone(id) and chainStartDone(id, Game) then
        out[#out + 1] = { id = id, level = ql, name = Game.QuestName(id) }
      end
    end
  end
  table.sort(out, function(a, b) return a.level > b.level end)
  return out
end

-- Where a quest starts, as "Zone" text.
function CQ.StartZone(id, Game)
  local starts = Game.Questie(id, "startedBy")
  local npc = type(starts) == "table" and starts[1] and starts[1][1]
  if not npc then return nil end
  local spawns = Game.Npc(npc, "spawns")
  if type(spawns) ~= "table" then return nil end
  for areaId in pairs(spawns) do
    local map = Game.UiMapForArea(areaId)
    local info = map and C_Map and C_Map.GetMapInfo(map)
    if info and info.name then return info.name end
  end
  return nil
end

return CQ
