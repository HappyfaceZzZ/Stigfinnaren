-- Router: puts the next steps in the order that means the least running.
-- Rules:
--  * Only a stretch of quest/walk steps is reordered. Flights, hearth, buying etc.
--    stay where TUG put them, because they move you or need a vendor.
--  * A quest is always taken before its objectives, and done before it is handed in.
--  * Quests you already have from an older part are pulled in when they are close.
--  * The "now" step only changes if the new order saves a real amount of running,
--    so the window doesn't flicker while you move.
--  * In a group, `o.penalty(step)` (yards) makes steps fewer people need come later.
-- Pure Lua: positions and distances come in through `o.point` and `o.dist`.
local _, SF = ...
SF = SF or {}
local R = {}
SF.Router = R

R.WINDOW = 25      -- steps looked at in one go
R.DETOUR = 250     -- yards: old quests this close to the route are added
R.SWITCH = 100     -- yards saved before the current step is replaced
R.NEAR = 60        -- yards: "same area as next"

local MOVABLE = { accept = true, ["do"] = true, turnin = true, ["goto"] = true }
local RANK = { QA = 1, QC = 2, QT = 3 }

local function quests(s) return (s.todoQuests and #s.todoQuests > 0) and s.todoQuests or s.quests or {} end

-- true if step a has to come after step b
local function needs(a, b)
  for _, qa in ipairs(quests(a)) do
    for _, qb in ipairs(quests(b)) do
      if qa.id == qb.id and RANK[qb.kind] < RANK[qa.kind] then return true end
      -- a follow-up is taken after its prerequisite is handed in (Sync sets q.after)
      if qa.kind == "QA" and qb.kind == "QT" and qa.after then
        for _, p in ipairs(qa.after) do if p == qb.id then return true end end
      end
    end
  end
  return false
end

-- all "b must come before a" pairs inside a set of steps (worked out once per plan)
local function pairsOf(steps)
  local out = {}
  for _, a in ipairs(steps) do
    for _, b in ipairs(steps) do
      if a ~= b and needs(a, b) then out[#out + 1] = { b, a } end
    end
  end
  return out
end

local function validWith(order, rules)
  if #rules == 0 then return true end
  local pos = {}
  for k, s in ipairs(order) do pos[s] = k end
  for _, r in ipairs(rules) do
    local pb, pa = pos[r[1]], pos[r[2]]
    if pb and pa and pb > pa then return false end
  end
  return true
end

-- Steps kept from before the guide part you picked (step.early) that are far from you
-- wait instead of sending you across the map: they become "on the way" extras, pulled in
-- when the route passes them. Steps that can't happen before them (the same quest, not in
-- your log yet, or a quest that needs them handed in) leave this plan until they're done.
-- Returns queue, extras.
R.FAR = 1000       -- yards
function R.Defer(queue, extras, start, point, dist, inLog)
  if not start then return queue, extras end
  local far, waiting = {}, {}
  for _, s in ipairs(queue) do
    if s.early then
      local p = point(s, start)
      local d = p and dist(start, p)
      if d and d > R.FAR then far[s] = true end
    end
  end
  if not next(far) then return queue, extras end
  -- quests the far steps still have to do first
  for s in pairs(far) do for _, q in ipairs(quests(s)) do waiting[q.id] = true end end
  local out, moved, dropped = {}, {}, {}
  local function waits(q)
    if waiting[q.id] and not (inLog and inLog(q.id) and q.kind ~= "QA") then return true end
    if q.kind == "QA" then
      for _, p in ipairs(q.after or {}) do if waiting[p] then return true end end
    end
    return false
  end
  -- the quests of a step that wait; a step with some of each is split (a copy without them)
  local function dependent(s)
    local keep, any = {}, false
    for _, q in ipairs(quests(s)) do
      if waits(q) then any = true; waiting[q.id] = true else keep[#keep + 1] = q end
    end
    if not any then return false end
    if #keep == 0 then return true end
    local c = {}
    for k, v in pairs(s) do c[k] = v end
    c.todoQuests = keep
    return false, c
  end
  for _, s in ipairs(queue) do
    if far[s] then
      -- the first far step of a quest waits as an extra; later ones depend on it
      local first = true
      for _, m in ipairs(moved) do
        for _, q in ipairs(quests(s)) do
          for _, mq in ipairs(quests(m)) do if mq.id == q.id then first = false end end
        end
      end
      for _, q in ipairs(quests(s)) do
        if q.kind == "QA" then for _, p in ipairs(q.after or {}) do if waiting[p] then first = false end end end
      end
      if first then moved[#moved + 1] = s else dropped[#dropped + 1] = s end
    else
      local dep, split = dependent(s)
      if dep then
        dropped[#dropped + 1] = s
      else
        out[#out + 1] = split or s
      end
    end
  end
  local ex = {}
  for _, s in ipairs(moved) do ex[#ex + 1] = s end
  for _, s in ipairs(extras or {}) do ex[#ex + 1] = s end
  return out, ex, dropped
end

function R.Plan(o)
  local queue, dist = o.queue or {}, o.dist
  local info, start = {}, o.start

  local function cost(a, b)
    local d = a and b and dist(a, b)
    if not d then return 1e6 end
    return math.max(0, d - (b.radius or 0))
  end

  -- 1. the stretch we may reorder
  local seg, ref, i = {}, start, 1
  while i <= #queue and #seg < R.WINDOW do
    local s = queue[i]
    if not MOVABLE[s.kind] then break end
    local p = o.point(s, ref)
    if not p or (start and not dist(start, p)) then break end
    info[s] = { point = p, order = i, reasons = {} }
    seg[#seg + 1] = s
    ref = p
    i = i + 1
  end
  local rest = {}
  for j = i, #queue do rest[#rest + 1] = queue[j] end

  if not start or #seg == 0 then
    local route = {}
    for _, s in ipairs(seg) do route[#route + 1] = s end
    for _, s in ipairs(rest) do route[#route + 1] = s end
    return { route = route, info = info }
  end

  -- 2. old quests that are on the way
  local extraCount = 0
  for _, e in ipairs(o.extras or {}) do
    if not info[e] then
      local p = o.point(e, start)
      if p and dist(start, p) then
        local close = false
        for _, s in ipairs(seg) do
          local d = dist(info[s].point, p)
          if d and d <= R.DETOUR then close = true break end
        end
        if close then
          extraCount = extraCount + 1
          info[e] = { point = p, order = 1000 + extraCount, reasons = { "on the way" }, extra = true }
          seg[#seg + 1] = e
        end
      end
    end
  end

  -- 3. nearest next step that is allowed, small nudge towards TUG's own order
  local penalty = o.penalty or function() return 0 end
  -- running, plus the group penalty weighted so early places cost the most
  local function total(order)
    local sum, cur, n = 0, start, #order
    for k, s in ipairs(order) do
      sum = sum + cost(cur, info[s].point) + penalty(s) * (n - k + 1) / n
      cur = info[s].point
    end
    return sum
  end

  local rules = pairsOf(seg)
  local function valid(order) return validWith(order, rules) end

  local remaining, order, cur = {}, {}, start
  for _, s in ipairs(seg) do remaining[#remaining + 1] = s end
  while #remaining > 0 do
    local best, bestC
    for k, s in ipairs(remaining) do
      local free = true
      for _, t in ipairs(remaining) do
        if t ~= s and needs(s, t) then free = false break end
      end
      if free then
        local c = cost(cur, info[s].point) + math.min(info[s].order, 100) * 0.5 + penalty(s)
        if not bestC or c < bestC then best, bestC = k, c end
      end
    end
    local s = table.remove(remaining, best or 1)
    order[#order + 1] = s
    cur = info[s].point
  end

  -- 4. 2-opt: reverse pieces of the route while that makes it shorter
  local bestTotal = total(order)
  for _ = 1, 3 do
    local improved = false
    for a = 1, #order - 1 do
      for b = a + 1, #order do
        local cand = {}
        for k = 1, a - 1 do cand[#cand + 1] = order[k] end
        for k = b, a, -1 do cand[#cand + 1] = order[k] end
        for k = b + 1, #order do cand[#cand + 1] = order[k] end
        if valid(cand) then
          local t = total(cand)
          if t + 1 < bestTotal then order, bestTotal, improved = cand, t, true end
        end
      end
    end
    if not improved then break end
  end

  -- 5. keep the current step unless switching saves real running
  local switched = false
  if o.prevFirst and order[1] and order[1].key ~= o.prevFirst then
    local keepIdx
    for k, s in ipairs(order) do if s.key == o.prevFirst then keepIdx = k end end
    if keepIdx then
      local keep = { order[keepIdx] }
      for k, s in ipairs(order) do if k ~= keepIdx then keep[#keep + 1] = s end end
      if valid(keep) and total(keep) <= bestTotal + R.SWITCH then
        order = keep
      else
        switched = true
      end
    end
  end

  -- 6. reasons and distances
  local prev = start
  for k, s in ipairs(order) do
    local inf = info[s]
    inf.dist = cost(prev, inf.point)
    prev = inf.point
    if not inf.extra then
      local tugRank = 0
      for _, t in ipairs(order) do
        if not info[t].extra and info[t].order < inf.order then tugRank = tugRank + 1 end
      end
      if k == 1 and inf.order > 1 then
        inf.reasons[#inf.reasons + 1] = switched and "you took another path" or "closest right now"
      elseif k - 1 < tugRank then
        inf.reasons[#inf.reasons + 1] = "closer than TUG's order"
      end
    end
    local nxt = order[k + 1]
    if nxt then
      local d = dist(inf.point, info[nxt].point)
      if d and d <= R.NEAR then inf.reasons[#inf.reasons + 1] = "same area as next" end
    end
  end

  local route = {}
  for _, s in ipairs(order) do route[#route + 1] = s end
  for _, s in ipairs(rest) do route[#route + 1] = s end
  return { route = route, info = info, switched = switched, yards = bestTotal }
end

return R
