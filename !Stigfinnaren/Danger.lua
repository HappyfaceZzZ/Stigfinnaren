-- Danger: what can really kill you where the next step is. Hostile mobs in that very area that are
-- elite and above you, or far above you, from Questie's own data (level, rank, spawns). Strict on
-- purpose: a warning on every third quest is noise (measured: about one step in 11 for two at 32).
-- The quest's own targets are never warned about: you know you are going there.
-- Nothing here is a hand-written list: it works in every zone Questie knows.
local _, SF = ...
SF = SF or {}
local D = {}
SF.Danger = D

D.NEAR = 25          -- yards: a step's area counts as at least this big
D.ABOVE = 7          -- a normal mob this many levels above you
D.ELITE_ABOVE = 3    -- an elite this many levels above you
D.ELITE_FRIEND = 2   -- every friend with you lifts the elite limit by this many levels
D.MIN_LEVEL = 5
D.MAX_LEVEL = 63     -- above: skull-level raid and event bosses, not something you walk into

D.byZone = nil       -- area id -> { npc ids }
local scanning = false
local byMap          -- ui map -> { npc ids } (built from byZone when first asked)

-- Index every hostile mob by its zone (o as in Grind.Scan).
function D.Scan(o)
  if scanning or D.byZone then return end
  local ids = o.ids
  if not ids or #ids == 0 then return end
  scanning = true
  local letter = (o.faction == "Horde") and "H" or "A"
  local out, i, per = {}, 1, o.perTick or 500
  local function batch()
    local stop = math.min(i + per - 1, #ids)
    for k = i, stop do
      local id = ids[k]
      local lvl = o.get(id, "maxLevel")
      if type(lvl) == "number" and lvl >= D.MIN_LEVEL and lvl <= D.MAX_LEVEL then
        local friend = o.get(id, "friendlyToFaction")
        local zone = o.get(id, "zoneID")
        if type(zone) == "number" and zone > 0 and not (type(friend) == "string" and friend:find(letter, 1, true)) then
          local t = out[zone]
          if not t then t = {}; out[zone] = t end
          t[#t + 1] = id
        end
      end
    end
    i = stop + 1
    if i > #ids then
      D.byZone, byMap, scanning = out, nil, false
      if o.done then o.done() end
    else
      o.after(batch)
    end
  end
  batch()
end
function D.Reset() D.byZone, byMap, scanning = nil, nil, false end

local function mobsOn(map, Game)
  if not byMap then
    byMap = {}
    for zone, ids in pairs(D.byZone) do
      local m = Game.UiMapForArea(zone)
      if m then
        byMap[m] = byMap[m] or {}
        for _, id in ipairs(ids) do table.insert(byMap[m], id) end
      end
    end
  end
  return byMap[map]
end

-- Is this mob a danger for you? (rank: 1 elite, 2 rare elite, 3 boss, 4 rare)
function D.Is(level, rank, player)
  if type(level) ~= "number" then return false end
  local friends = math.max(0, (player.groupSize or 1) - 1)
  if rank == 1 or rank == 2 or rank == 3 then
    return level >= player.level + D.ELITE_ABOVE + D.ELITE_FRIEND * friends, true
  end
  return level >= player.level + D.ABOVE + friends, false
end

-- the mobs a quest sends you to
local function targets(step, Game)
  local own = {}
  for _, q in ipairs(step and step.quests or {}) do
    local obj = Game.Questie(q.id, "objectives")
    if type(obj) == "table" then
      for _, o in ipairs(obj[1] or {}) do own[o[1]] = true end
      for _, o in ipairs(obj[3] or {}) do
        for _, npc in ipairs(Game.Item(o[1], "npcDrops") or {}) do own[npc] = true end
      end
      for _, o in ipairs(obj[5] or {}) do
        for _, npc in ipairs(o[1] or {}) do own[npc] = true end
      end
    end
  end
  return own
end

-- What is dangerous around a point: { { id, name, level, elite, rare } }, worst first.
-- o = { point, step, player, Game, spawns(npc id) -> points }
function D.Near(o)
  local p, Game = o.point, o.Game
  if not (D.byZone and p and p.map and p.wx) then return {} end
  local own = targets(o.step, Game)
  local out, reach = {}, math.max(p.radius or 0, D.NEAR)
  for _, id in ipairs(mobsOn(p.map, Game) or {}) do
    local level, rank = Game.Npc(id, "maxLevel"), Game.Npc(id, "rank")
    local bad, elite = D.Is(level, rank, o.player)
    if bad and not own[id] then
      for _, s in ipairs(o.spawns(id) or {}) do
        local d = Game.Distance(p, s)
        if d and d <= reach then
          out[#out + 1] = { id = id, name = Game.Npc(id, "name") or ("mob " .. id), level = level,
                            elite = elite, rare = rank == 2 or rank == 4 }
          break
        end
      end
    end
  end
  table.sort(out, function(a, b)
    if a.elite ~= b.elite then return a.elite end
    if a.level ~= b.level then return a.level > b.level end
    return a.name < b.name
  end)
  -- the same name with several ids (a mob's variants) is one mob to you
  local seen, uniq = {}, {}
  for _, m in ipairs(out) do
    if not seen[m.name] then seen[m.name] = true; uniq[#uniq + 1] = m end
  end
  return uniq
end

function D.Label(m)
  return m.name .. " (" .. (m.elite and "elite " or "") .. m.level .. (m.rare and ", rare" or "") .. ")"
end

-- The chip on Now: "careful: Narillasanz (elite 44, rare) +2"
function D.Text(list)
  if #list == 0 then return nil end
  return "careful: " .. D.Label(list[1]) .. (#list > 1 and (" +" .. (#list - 1)) or "")
end

return D
