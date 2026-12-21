-- Locate: where on the map each step happens.
-- 1) TUG's own [G x,y Zone] coordinates when the line has them.
-- 2) Otherwise Questie: who starts the quest (accept), who ends it (turn in),
--    and where the mobs / objects / drops are (do).
-- A point is { map, x, y, wx, wy, inst, radius }. World coordinates are in yards.
local _, SF = ...
local L = {}
SF.Locate = L

local MAX_POINTS = 250   -- spawns per entity we look at
local AREA = 120         -- yards: spawns this close to the nearest one form the area

local spawnCache = {}

local function toPoints(spawns, Game, out)
  if type(spawns) ~= "table" then return out end
  local n = 0
  for areaId, list in pairs(spawns) do
    local map = Game.UiMapForArea(areaId)
    if map and type(list) == "table" then
      for _, c in ipairs(list) do
        local x, y = c[1], c[2]
        if x and y and x >= 0 and y >= 0 then
          local wx, wy, inst = Game.World(map, x, y)
          if wx then
            out[#out + 1] = { map = map, x = x, y = y, wx = wx, wy = wy, inst = inst }
            n = n + 1
            if n >= MAX_POINTS then return out end
          end
        end
      end
    end
  end
  return out
end

local function spawnsOf(kind, id, Game)
  local key = kind .. id
  if spawnCache[key] then return spawnCache[key] end
  local pts = {}
  if kind == "npc" then toPoints(Game.Npc(id, "spawns"), Game, pts)
  elseif kind == "obj" then toPoints(Game.Object(id, "spawns"), Game, pts) end
  spawnCache[key] = pts
  return pts
end

local function addAll(dst, src) for _, p in ipairs(src) do dst[#dst + 1] = p end end

-- quest giver / receiver: { {npcIds}, {objectIds}, {itemIds} }
local function giverPoints(list, Game)
  local pts = {}
  if type(list) ~= "table" then return pts end
  for _, id in ipairs(list[1] or {}) do addAll(pts, spawnsOf("npc", id, Game)) end
  for _, id in ipairs(list[2] or {}) do addAll(pts, spawnsOf("obj", id, Game)) end
  return pts
end

-- a quest an item starts: where the item drops (mobs or objects), unless you already carry it
-- (then `true`: it starts wherever you are)
local function starterItems(list, Game)
  local pts = {}
  if type(list) ~= "table" or type(list[3]) ~= "table" then return pts, false end
  for _, item in ipairs(list[3]) do
    if Game.ItemCount and Game.ItemCount(item) > 0 then return pts, true end
    for _, npc in ipairs(Game.Item(item, "npcDrops") or {}) do addAll(pts, spawnsOf("npc", npc, Game)) end
    for _, ob in ipairs(Game.Item(item, "objectDrops") or {}) do addAll(pts, spawnsOf("obj", ob, Game)) end
  end
  return pts, false
end
L.StarterItems = starterItems

-- objectives: [1] creatures {{npcId, text}}, [2] objects {{objId, text}},
-- [3] items {{itemId, text}}, [5] kill credit {{{npcIds}, baseNpc, text}}
-- An objective you have finished (its line in your quest log is done), found by name:
-- the log says "Redridge Mongrel slain: 10/10", Questie knows the mob as "Redridge Mongrel".
local function finished(name, logQ)
  if not (logQ and type(name) == "string" and name ~= "") then return false end
  local low = name:lower()
  for _, o in ipairs(logQ.objectives or {}) do
    if o.done and (o.text or ""):lower():find(low, 1, true) then return true end
  end
  return false
end

-- Where an item comes from: its drops (mobs, objects) and whether that is anywhere at all: cloth
-- or a crafted thing lies in chests all over the world, and a chest is no place to go for it.
local ANYWHERE = 5     -- zones
local itemCache = {}
local function itemSource(item, Game)
  local c = itemCache[item]
  if c then return c end
  c = { drops = {}, vendors = {} }
  for _, npc in ipairs(Game.Item(item, "npcDrops") or {}) do addAll(c.drops, spawnsOf("npc", npc, Game)) end
  c.mobs = #c.drops > 0
  for _, ob in ipairs(Game.Item(item, "objectDrops") or {}) do addAll(c.drops, spawnsOf("obj", ob, Game)) end
  local zones, n = {}, 0
  for _, p in ipairs(c.drops) do
    if p.map and not zones[p.map] then zones[p.map] = true; n = n + 1 end
  end
  c.anywhere = n > ANYWHERE
  itemCache[item] = c
  return c
end
-- the shops that sell it (your faction's)
local function shops(item, Game)
  local out = {}
  local mine = Game.Player and (Game.Player() or {}).faction == "Horde" and "H" or "A"
  local list = Game.Item(item, "vendors")
  for _, npc in ipairs(type(list) == "table" and list or {}) do
    local to = Game.Npc(npc, "friendlyToFaction")
    if type(to) ~= "string" or to:find(mine, 1, true) then addAll(out, spawnsOf("npc", npc, Game)) end
  end
  return out
end

-- where to go for what's left of a quest: its own mobs, objects and drops first; then what drops
-- in many zones; then what a shop sells. What only lies in chests here and there gives no place,
-- unless it's all the quest asks for.
local function objectivePoints(obj, Game, logQ)
  local pts, common, buy, chests, left = {}, {}, {}, {}, 0
  if type(obj) ~= "table" then return pts end
  local function name(kind, id, text)
    if type(text) == "string" and text ~= "" then return text end
    local fn = kind == "npc" and Game.Npc or kind == "obj" and Game.Object or Game.Item
    return fn and fn(id, "name") or nil
  end
  for _, o in ipairs(obj[1] or {}) do
    if not finished(name("npc", o[1], o[2]), logQ) then addAll(pts, spawnsOf("npc", o[1], Game)) end
  end
  for _, o in ipairs(obj[2] or {}) do
    if not finished(name("obj", o[1], o[2]), logQ) then addAll(pts, spawnsOf("obj", o[1], Game)) end
  end
  for _, o in ipairs(obj[3] or {}) do
    local item = o[1]
    if not finished(name("item", item, o[2]), logQ) then
      local src = itemSource(item, Game)
      if #src.drops == 0 then addAll(buy, shops(item, Game))
      else addAll(not src.anywhere and pts or src.mobs and common or chests, src.drops) end
    end
  end
  for _, o in ipairs(obj[5] or {}) do
    if not finished(o[3], logQ) then
      for _, npc in ipairs(o[1] or {}) do addAll(pts, spawnsOf("npc", npc, Game)) end
    end
  end
  if #pts > 0 then return pts end
  if #common > 0 then return common end
  if #buy > 0 then return buy end
  for _, k in ipairs({ 1, 2, 3, 5 }) do left = left + #(obj[k] or {}) end
  return left == 1 and chests or pts
end

local function nearest(pts, ref, Game)
  local best, bestD
  for _, p in ipairs(pts) do
    local d = ref and Game.Distance(ref, p)
    if d and (not bestD or d < bestD) then best, bestD = p, d end
  end
  return best or pts[1]
end

-- the group of spawns around the nearest one, as one point with a radius
local function area(pts, ref, Game)
  local seed = nearest(pts, ref, Game)
  if not seed then return nil end
  local sx, sy, n, members = 0, 0, 0, {}
  for _, p in ipairs(pts) do
    local d = Game.Distance(seed, p)
    if d and d <= AREA then
      sx, sy, n = sx + p.wx, sy + p.wy, n + 1
      members[#members + 1] = p
    end
  end
  local c = { wx = sx / n, wy = sy / n, inst = seed.inst, map = seed.map, x = seed.x, y = seed.y, radius = 0 }
  for _, p in ipairs(members) do
    local d = Game.Distance(c, p)
    if d and d > c.radius then c.radius = d end
  end
  c.radius = math.min(c.radius, AREA)
  if Game.ZoneCoords then
    local zx, zy = Game.ZoneCoords(c.wx, c.wy, c.map)
    if zx then c.x, c.y = zx, zy end
  end
  return c
end

local function fromTug(loc, Game)
  local map = Game.MapIdByName(loc.zone)
  if not map then return nil end
  local wx, wy, inst = Game.World(map, loc.x, loc.y)
  if not wx then return nil end
  return { map = map, x = loc.x, y = loc.y, wx = wx, wy = wy, inst = inst, radius = 0 }
end

-- Point for one step. `ref` is where you will be coming from (for picking the
-- closest of several spawns).
function L.Point(step, ref, Game)
  if step.loc then
    step._tugPoint = step._tugPoint or fromTug(step.loc, Game) or false
    if step._tugPoint then return step._tugPoint end
  end
  local qs = (step.todoQuests and #step.todoQuests > 0) and step.todoQuests or step.quests
  if not qs or #qs == 0 or not Game.HasQuestie() then return nil end

  local pts = {}
  for _, q in ipairs(qs) do
    if q.kind == "QA" then
      local by = Game.Questie(q.id, "startedBy")
      local g = giverPoints(by, Game)
      if #g == 0 then
        local drops, carried = starterItems(by, Game)
        -- in your bags: right where you are (or will be); else where the item drops
        if carried and ref then return { map = ref.map, x = ref.x, y = ref.y, wx = ref.wx, wy = ref.wy, inst = ref.inst, radius = 0, here = true } end
        local a = #drops > 0 and area(drops, ref, Game)
        if a then pts[#pts + 1] = a end
      end
      addAll(pts, g)
    elseif q.kind == "QT" then addAll(pts, giverPoints(Game.Questie(q.id, "finishedBy"), Game))
    else
      local objectives = Game.Questie(q.id, "objectives")
      local o = objectivePoints(objectives, Game, Game.LogQuest and Game.LogQuest(q.id))
      if #o == 0 then o = objectivePoints(objectives, Game) end  -- nothing matched: all of them
      if #o > 0 then
        local a = area(o, ref, Game)
        if a then pts[#pts + 1] = a end
      end
    end
  end
  if #pts == 0 then return nil end
  if step.kind == "do" then return nearest(pts, ref, Game) end
  local p = nearest(pts, ref, Game)
  return { map = p.map, x = p.x, y = p.y, wx = p.wx, wy = p.wy, inst = p.inst, radius = 0 }
end

-- All spawn points of one NPC (used by Grind).
function L.Spawns(npcId, Game) return spawnsOf("npc", npcId, Game) end

function L.Clear() wipe(spawnCache); wipe(itemCache) end

return L
