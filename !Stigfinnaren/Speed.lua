-- Speed: which quests are worth your time.
-- Every quest you haven't taken yet gets an XP-per-minute value for its whole
-- chain (time = detour + objectives at YOUR pace + talking, or the real time
-- Clock measured for that quest before). Quests far below the
-- route's normal XP/min are skipped, with the reason shown. Elite quests are
-- skipped while you're solo. Pure Lua: positions come in through `o.detour`.
local _, SF = ...
SF = SF or {}
local SP = {}
SF.Speed = SP

SP.DEFAULT_UNIT = 14   -- seconds per objective unit (one kill / one item / one object)
SP.TALK = 15           -- seconds to take or hand in a quest
SP.SLOW_SHARE = 0.4    -- below 40 % of the normal XP/min = slow
SP.MIN_SECS = 180      -- quests shorter than this are never skipped
SP.MIN_CANDIDATES = 4  -- need this many quests to know what "normal" is
SP.CHAIN_DEPTH = 5

-- default number of units when the quest isn't in your log yet
local DEFAULT_UNITS = { creature = 8, item = 12, object = 5, killcredit = 6 }

-- Your pace -------------------------------------------------------------------
function SP.Unit(pace)
  return (pace and pace.unit) or SP.DEFAULT_UNIT
end

-- Learn from a sample: `secs` spent for `units` objective units.
function SP.Learn(pace, secs, units)
  if not (pace and secs and units and units > 0) then return end
  local s = secs / units
  if s < 3 or s > 90 then return end           -- not a real sample (afk, or one-shot loot)
  local old = pace.unit or SP.DEFAULT_UNIT
  pace.unit = old * 0.85 + s * 0.15
  pace.samples = (pace.samples or 0) + 1
end

-- One quest ---------------------------------------------------------------------
-- Objective units left: exact from the log, otherwise a typical amount per type.
function SP.Units(id, Game)
  local lq = Game.LogQuest(id)
  if lq and lq.objectives and #lq.objectives > 0 then
    local n = 0
    for _, o in ipairs(lq.objectives) do
      if not o.done then n = n + math.max(1, (o.need or 1) - (o.have or 0)) end
    end
    return n
  end
  local obj = Game.Questie and Game.Questie(id, "objectives")
  if type(obj) ~= "table" then return DEFAULT_UNITS.creature end
  local n = 0
  n = n + #(obj[1] or {}) * DEFAULT_UNITS.creature
  n = n + #(obj[2] or {}) * DEFAULT_UNITS.object
  n = n + #(obj[3] or {}) * DEFAULT_UNITS.item
  n = n + #(obj[5] or {}) * DEFAULT_UNITS.killcredit
  return n
end

-- Seconds a quest costs: objectives at your pace, the detour, and talking.
function SP.QuestSecs(id, Game, pace, detourYards, speed)
  local secs = SP.Units(id, Game) * SP.Unit(pace) + 2 * SP.TALK
  if detourYards then secs = secs + detourYards / (speed or 7) end
  return secs
end

-- Is this an elite (group) quest?
function SP.IsElite(id, Game)
  if Game.QuestIsElite then return Game.QuestIsElite(id) end
  return false
end

-- Follow-up quests that TUG also has (so their XP counts for this quest).
function SP.Chain(id, Game, inGuide)
  local out, cur, seen = {}, id, { [id] = true }
  for _ = 1, SP.CHAIN_DEPTH do
    local nxt = Game.Questie and Game.Questie(cur, "nextQuestInChain")
    if type(nxt) ~= "number" or nxt == 0 or seen[nxt] or not (inGuide and inGuide[nxt]) then break end
    out[#out + 1] = nxt
    seen[nxt] = true
    cur = nxt
  end
  return out
end

-- XP and seconds for a quest and its chain. A pre-quest that is only done because
-- it opens something (o.unlocks(id) -> ids) counts those quests too, and the
-- running back to it (o.backtrack(id) -> yards) counts as time.
function SP.Value(id, o)
  local Game, player = o.Game, o.player
  local ids, seen = { id }, { [id] = true }
  for _, c in ipairs(SP.Chain(id, Game, o.inGuide)) do ids[#ids + 1] = c; seen[c] = true end
  for _, u in ipairs(o.unlocks and o.unlocks(id) or {}) do
    if not seen[u] then
      seen[u] = true; ids[#ids + 1] = u
      for _, c in ipairs(SP.Chain(u, Game, o.inGuide)) do
        if not seen[c] then seen[c] = true; ids[#ids + 1] = c end
      end
    end
  end
  local xp, secs, known = 0, 0, true
  local back = o.backtrack and o.backtrack(id)
  if back then secs = secs + back / (o.speed or 7) end
  for _, q in ipairs(ids) do
    local qxp = SF.XP.QuestXP(q, player.level, Game)
    if not qxp then known = false else xp = xp + qxp end
    -- real minutes from an earlier run (Clock) beat the estimate; they include the running
    local measured = o.measured and o.measured(q)
    if measured then
      secs = secs + measured
    else
      local detour = o.detour and o.detour(q)
      secs = secs + SP.QuestSecs(q, Game, o.pace, detour, o.speed)
    end
  end
  if not known or xp <= 0 then return nil end
  return xp, secs, ids
end

local function median(list)
  if #list == 0 then return nil end
  table.sort(list)
  local m = math.floor((#list + 1) / 2)
  if #list % 2 == 1 then return list[m] end
  return (list[m] + list[m + 1]) / 2
end

-- How picky to be: ahead of TUG = skip more, behind = skip less.
function SP.Share(ahead)
  local a = math.max(-1, math.min(1, ahead or 0))
  return SP.SLOW_SHARE + a * 0.15
end

-- Decide for a set of candidate quests (QA ids not taken yet).
-- o = { candidates, Game, player, pace, speed, detour(id), inGuide, ahead, groupSize, decided }
-- `decided` (id -> reason or false) is kept: a quest is judged once per level.
-- Returns decided, with new entries added; reason=false means "keep".
function SP.Evaluate(o)
  local decided = o.decided or {}
  local Game = o.Game
  local solo = (o.groupSize or 1) < 2
  local values = {}
  local ratios = {}
  for _, id in ipairs(o.candidates or {}) do
    if decided[id] == nil and not Game.IsCompleted(id) and not Game.LogQuest(id) then
      if solo and SP.IsElite(id, Game) then
        decided[id] = "elite: do in a group"
        for _, c in ipairs(SP.Chain(id, Game, o.inGuide)) do decided[c] = decided[c] or "the chain is elite" end
      else
        local xp, secs, ids = SP.Value(id, o)
        if xp then
          local back = o.backtrack and o.backtrack(id)
          values[#values + 1] = { id = id, xp = xp, secs = secs, ids = ids, ratio = xp / (secs / 60), back = back }
          ratios[#ratios + 1] = xp / (secs / 60)
        end
      end
    end
  end
  -- what is "normal" XP/min here: the median of the route, or your measured rate
  local normal = median(ratios)
  if #ratios < SP.MIN_CANDIDATES then normal = o.measuredPerMin end
  if normal then
    local limit = normal * SP.Share(o.ahead)
    for _, v in ipairs(values) do
      if v.ratio < limit and v.secs > SP.MIN_SECS then
        local mins, xpText = math.floor(v.secs / 60 + 0.5), SF.Num and SF.Num(v.xp) or v.xp
        local why
        if v.back then
          why = string.format("not worth going back: %d min for %s XP", mins, xpText)
        else
          why = string.format("slow: %d min for %s XP", mins, xpText)
          if #v.ids > 1 then why = why .. " (whole chain)" end
        end
        decided[v.id] = why
        for k = 2, #v.ids do decided[v.ids[k]] = decided[v.ids[k]] or "chain is skipped" end
      else
        decided[v.id] = false
      end
    end
  end
  return decided
end

-- Only the quests to avoid (id -> reason).
function SP.Avoid(decided)
  local out = {}
  for id, why in pairs(decided or {}) do if why then out[id] = why end end
  return out
end

return SP
