-- NextZone: in Zone mode, when your quest log has nothing left in the zone you're in, the
-- quests here that lead on to another zone (Questie's breadcrumbs first, then any quest you
-- take here and hand in elsewhere). Only suggested: Add puts one in your route.
-- Questie's quest list is scanned once in the background (a few hundred ids per frame).
local _, SF = ...
local NZ = {}
SF.NextZone = NZ

NZ.list = nil        -- { { id, crumb = true/nil } } quests that may lead elsewhere (after scan)
NZ.SHOW = 3          -- quests on the card
NZ.ABOVE = 4         -- levels above you a quest may be
local scanning = false

local function npcs(list) return type(list) == "table" and type(list[1]) == "table" and list[1] or {} end

function NZ.Scan(Game, done)
  if scanning or NZ.list then return end
  local ids = Game.AllQuestIds()
  if not ids then return end
  scanning = true
  local found, i = {}, 1
  local ticker
  ticker = C_Timer.NewTicker(0.02, function()
    local stop = math.min(i + 400, #ids)
    for k = i, stop do
      local id = ids[k]
      local crumb = Game.Questie(id, "breadcrumbForQuestId")
      local giver, ender = npcs(Game.Questie(id, "startedBy"))[1], npcs(Game.Questie(id, "finishedBy"))[1]
      if (type(crumb) == "number" and crumb > 0) or (giver and ender and giver ~= ender) then
        found[#found + 1] = { id = id, crumb = (type(crumb) == "number" and crumb > 0) or nil }
      end
    end
    i = stop + 1
    if i > #ids then
      ticker:Cancel()
      NZ.list, scanning = (#found > 0) and found or nil, false
      if done then done() end
    end
  end)
end

-- the zones (uiMapIDs) an NPC stands in, cached
local mapsCache = {}
local function npcMaps(npc, Game)
  if mapsCache[npc] then return mapsCache[npc] end
  local out = {}
  local spawns = Game.Npc(npc, "spawns")
  if type(spawns) == "table" then
    for areaId in pairs(spawns) do
      local m = Game.UiMapForArea(areaId)
      if m then out[m] = true end
    end
  end
  mapsCache[npc] = out
  return out
end

local function mapName(m)
  local info = m and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(m)
  return info and info.name or nil
end

-- Quests you can take in zone `map` that are handed in in another zone, best first:
-- { { id, name, level, to = zone name, crumb } }
function NZ.Leads(map, player, Game, forYou)
  local out = {}
  if not (NZ.list and map) then return out end
  for _, e in ipairs(NZ.list) do
    local id = e.id
    -- not a holiday, class or profession quest (Questie files those under a negative sort),
    -- and not far above you
    local sort = Game.Questie(id, "zoneOrSort")
    local lvl = Game.QuestLevel(id) or 0
    if not (type(sort) == "number" and sort < 0) and lvl <= player.level + NZ.ABOVE
       and Game.CanTake(id, player.level) and (not forYou or forYou(id)) then
      local giver = npcs(Game.Questie(id, "startedBy"))[1]
      local ender = npcs(Game.Questie(id, "finishedBy"))[1]
      if giver and ender and npcMaps(giver, Game)[map] then
        local endMaps = npcMaps(ender, Game)
        if not endMaps[map] and next(endMaps) then
          local to
          for m in pairs(endMaps) do to = to or mapName(m) end
          out[#out + 1] = { id = id, name = Game.QuestName(id), level = Game.QuestLevel(id) or 0, to = to, crumb = e.crumb }
        end
      end
    end
  end
  table.sort(out, function(a, b)
    if (a.crumb or false) ~= (b.crumb or false) then return a.crumb == true end
    if a.level ~= b.level then return a.level > b.level end
    return a.id < b.id
  end)
  return out
end

return NZ
