-- Grind: when you need XP that quests don't give (TUG's "grind to X", or you're
-- behind before the next part), pick the best mob spot close to you.
-- Questie knows every mob's level, rank and spawns. We index normal hostile mobs
-- by level once (in the background), then score spots near you by
-- XP per kill x how packed they are / how far away.
local _, SF = ...
SF = SF or {}
local GR = {}
SF.Grind = GR

GR.RANGE = 1800      -- yards: spots further away are not considered
GR.AREA = 100        -- yards: spawns this close count as one spot
GR.MAX_IDS = 400     -- mobs looked at per suggestion

GR.byLevel = nil     -- level -> { npcIds }
local scanning = false

local function wanted(npcFlags, rank, friendly, factionLetter)
  if rank and rank ~= 0 then return false end                 -- elites, rares, bosses
  if npcFlags and npcFlags ~= 0 then return false end         -- vendors, quest givers, trainers
  if type(friendly) == "string" and friendly:find(factionLetter, 1, true) then return false end
  return true
end

-- Build the index (o = { ids, get(id, field), faction, perTick, after(fn), done }).
-- `after` schedules the next batch (C_Timer in game, direct call in tests).
function GR.Scan(o)
  if scanning or GR.byLevel then return end
  local ids = o.ids
  if not ids or #ids == 0 then return end
  scanning = true
  local letter = (o.faction == "Horde") and "H" or "A"
  local byLevel, i, per = {}, 1, o.perTick or 500
  local function batch()
    local stop = math.min(i + per - 1, #ids)
    for k = i, stop do
      local id = ids[k]
      local lo, hi = o.get(id, "minLevel"), o.get(id, "maxLevel")
      if type(lo) == "number" and lo >= 1 and lo <= 63 then
        hi = (type(hi) == "number" and hi >= lo) and hi or lo
        if wanted(o.get(id, "npcFlags"), o.get(id, "rank"), o.get(id, "friendlyToFaction"), letter) then
          for l = lo, math.min(hi, 63) do
            byLevel[l] = byLevel[l] or {}
            local t = byLevel[l]
            t[#t + 1] = id
          end
        end
      end
    end
    i = stop + 1
    if i > #ids then
      GR.byLevel, scanning = byLevel, false
      if o.done then o.done() end
    else
      o.after(batch)
    end
  end
  batch()
end

function GR.Reset() GR.byLevel, scanning = nil, false end

-- Kills needed for `need` XP at `perKill`, with rested XP doubling kills.
function GR.Kills(need, perKill, rested)
  if not perKill or perKill <= 0 then return nil end
  rested = rested or 0
  if rested >= need / 2 then return math.ceil(need / (2 * perKill)) end
  return math.ceil((need - rested) / perKill)
end


-- Best spot. o = { player, start, Game, spawns(npcId) -> points, need, pace, speed, groupSize }
-- returns { npc, name, level, point, perKill, kills, secs } or nil
local function bestWithin(o, range)
  local p, Game = o.player, o.Game
  local seen, cand = {}, {}
  -- mobs your level and 1 below give the best XP per second; 2 below still ok
  for _, l in ipairs({ p.level, p.level - 1, p.level + 1, p.level - 2 }) do
    for _, id in ipairs(GR.byLevel[l] or {}) do
      if not seen[id] and #cand < GR.MAX_IDS then seen[id] = true; cand[#cand + 1] = id end
    end
  end
  local unit = (SF.Speed and SF.Speed.Unit(o.pace)) or 14
  local speed = o.speed or 7
  local share = SF.XP.GroupShare(o.groupSize)
  local best, bestScore
  for _, id in ipairs(cand) do
    local pts = o.spawns(id)
    if pts and #pts > 0 then
      -- nearest spawn, then how many are packed around it
      local seed, seedD
      for _, pt in ipairs(pts) do
        local d = Game.Distance(o.start, pt)
        if d and d <= range and (not seedD or d < seedD) then seed, seedD = pt, d end
      end
      if seed then
        local n = 0
        for _, pt in ipairs(pts) do
          local d = Game.Distance(seed, pt)
          if d and d <= GR.AREA then n = n + 1 end
        end
        local lvl = Game.Npc(id, "maxLevel") or p.level
        local perKill = math.floor(SF.XP.MobXP(lvl, p.level) * share)
        if perKill > 0 and n >= 3 then
          -- more mobs packed = less running between kills
          local packed = math.min(n, 12) / 12
          local killSecs = unit * (1.4 - 0.5 * packed)
          -- the spot that gets you the XP soonest, running there included
          local kills = GR.Kills(math.max(1, o.need or 0), perKill, p.rested)
          local secs = kills * killSecs + seedD / speed
          if not bestScore or secs < bestScore then
            bestScore = secs
            best = { npc = id, name = Game.Npc(id, "name") or ("mob " .. id), level = lvl, point = seed,
                     perKill = perKill, kills = kills, secs = secs, count = n }
          end
        end
      end
    end
  end
  return best
end

-- nothing within GR.RANGE (just after a flight, say): the best spot further away on the
-- same continent, the way there counted in its time
function GR.Best(o)
  if not (GR.byLevel and o.start) then return nil end
  return bestWithin(o, GR.RANGE) or bestWithin(o, math.huge)
end

return GR
