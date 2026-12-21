-- Router: puts the next steps in the order that means the least running.
-- Rules:
--  * Only a stretch of quest/walk steps is reordered. Flights, hearth, buying etc.
--    stay where TUG put them, because they move you or need a vendor.
--  * A quest is always taken before its objectives, and done before it is handed in.
--  * Steps left from a part you have outgrown are pulled in only when they are close (R.DETOUR).
--  * TUG's order counts: every pair of steps out of TUG's order costs R.TUG_YARDS, so
--    the route only leaves TUG's order where that saves a real run.
--  * The "now" step only changes if the new order saves a real amount of running, and
--    never while you're at it, so the window doesn't flicker while you move.
--  * In a group, `o.penalty(step)` (yards) makes steps fewer people need come later.
-- `o.prevFirst` / `o.prevOrder` (the last plan's `keys`) keep the route steady between re-plans.
-- Pure Lua: positions and distances come in through `o.point` and `o.dist`.
local _, SF = ...
SF = SF or {}
local R = {}
SF.Router = R

R.WINDOW = 25      -- steps looked at in one go
R.DETOUR = 250     -- yards: old quests this close to the route are added
R.SWITCH = 400     -- yards saved before the current step is replaced
R.TUG_YARDS = 75   -- yards each pair of steps out of TUG's order costs
R.AT = 100         -- yards: you're at the now step (doing it) - it stays
R.NEAR = 60        -- yards: "same area as next"
R.BORDER = 1000    -- Zone mode, yards: steps of a neighbour zone this close to this zone's count as here
R.ZONE_WINDOW = 40 -- Zone mode: steps planned in one go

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
-- Steps left in a part you've outgrown (s.leftover, set by Sync) always wait: the part you're
-- in leads, and they come along only when the route passes within R.DETOUR of them.
-- Also hand-ins from a part you're already above (s.oldPart) that are far away and that no
-- quest on the route needs handed in first: running across the map for one old hand-in
-- loses XP, so it waits until the route goes that way. `onlyOld` (in a group): just those.
-- Returns queue, extras.
R.FAR = 1000       -- yards
-- Old far hand-ins wait: off for now. The play-through bot measured it ~1 h slower over
-- 1-60 (6 seeds); an XP-per-minute rule should decide instead (see handoff.md).
R.WAIT_OLD = false
-- `isLeftover(s)` (optional, a group): whether a step is a leftover for everyone who needs it.
function R.Defer(queue, extras, start, point, dist, inLog, onlyOld, isLeftover)
  if not start then return queue, extras end
  local far, waiting = {}, {}
  -- quests a Take on the route needs handed in first: their hand-ins never wait
  local needed = {}
  for _, s in ipairs(queue) do
    for _, q in ipairs(quests(s)) do
      if q.kind == "QA" then for _, p in ipairs(q.after or {}) do needed[p] = true end end
    end
  end
  local function oldHandIn(s)
    if not (R.WAIT_OLD and s.oldPart and s.kind == "turnin") then return false end
    for _, q in ipairs(quests(s)) do if needed[q.id] or q.unlocks then return false end end
    return true
  end
  -- a step left in a part you've outgrown (Sync: step.leftover): it waits wherever it is,
  -- the part you're in leads; a walk or flight of that old part just goes
  local function leftover(s)
    if isLeftover then
      if not isLeftover(s) then return false end
    elseif not s.leftover then return false end
    for _, q in ipairs(quests(s)) do if needed[q.id] or q.unlocks then return false end end
    return true
  end
  local gone = {}
  for _, s in ipairs(queue) do
    if leftover(s) then
      if #quests(s) == 0 then gone[s] = true else far[s] = true end
    elseif (s.early and not onlyOld) or oldHandIn(s) then
      local p = point(s, start)
      local d = p and dist(start, p)
      if d and d > R.FAR then far[s] = true end
    end
  end
  if not next(far) and not next(gone) then return queue, extras end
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
    if gone[s] then
      dropped[#dropped + 1] = s
    elseif far[s] then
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
  -- Zone mode: zone by zone. The zone you're in (or, with nothing left there, the one with the
  -- step nearest to you) first, in the fastest order; then the other zones, nearest first.
  -- A step that needs one in another zone first (a hand-in for a quest you finish elsewhere)
  -- waits for that zone. Steps with no place (or on another continent) go last.
  local zoneOnly
  if o.zone and start then
    local byMap, maps, later, near = {}, {}, {}, {}
    for _, s in ipairs(queue) do
      local p = MOVABLE[s.kind] and o.point(s, start)
      local d = p and dist(start, p)
      if d and p.map then
        if not byMap[p.map] then byMap[p.map] = {}; maps[#maps + 1] = p.map end
        table.insert(byMap[p.map], s)
        near[p.map] = math.min(near[p.map] or d, d)
      else later[#later + 1] = s end
    end
    -- a step that needs one of those (the hand-in of a quest whose objective has no place)
    -- waits with it, in its order
    local inLater = {}
    for _, s in ipairs(later) do inLater[s] = true end
    local moved = true
    while moved do
      moved = false
      for _, m in ipairs(maps) do
        local keep = {}
        for _, s in ipairs(byMap[m]) do
          local wait = false
          for t in pairs(inLater) do if needs(s, t) then wait = true break end end
          if wait then inLater[s] = true; moved = true else keep[#keep + 1] = s end
        end
        byMap[m] = keep
      end
    end
    later = {}
    for _, s in ipairs(queue) do if inLater[s] then later[#later + 1] = s end end
    local live = {}
    for _, m in ipairs(maps) do if #byMap[m] > 0 then live[#live + 1] = m end end
    maps = live
    -- what each zone can do on its own (no step of another zone needed first)
    local function free(m)
      local own, out = {}, {}
      for _, s in ipairs(byMap[m]) do own[s] = true end
      for _, s in ipairs(byMap[m]) do
        local ok = true
        for _, t in ipairs(queue) do
          if not own[t] and needs(s, t) then ok = false break end
        end
        if ok then out[#out + 1] = s end
      end
      return out
    end
    table.sort(maps, function(a, b) return near[a] < near[b] end)
    local first
    if start.map and byMap[start.map] and #free(start.map) > 0 then first = start.map end
    for _, m in ipairs(maps) do if not first and #free(m) > 0 then first = m end end
    if first then
      -- a zone's border is only a line on the map: what lies just across it is planned together
      -- with this zone, so you don't turn back at the border and come again later
      local reach, here = {}, { start }
      for _, s in ipairs(byMap[first]) do reach[s] = true; here[#here + 1] = o.point(s, start) end
      for _, m in ipairs(maps) do
        if m ~= first then
          for _, s in ipairs(byMap[m]) do
            local p = o.point(s, start)
            for _, h in ipairs(here) do
              local d = dist(h, p)
              if d and d <= R.BORDER then reach[s] = true break end
            end
          end
        end
      end
      local q2, used = {}, {}
      for _, s in ipairs(queue) do
        if reach[s] then
          local ok = true
          for _, t in ipairs(queue) do if not reach[t] and needs(s, t) then ok = false break end end
          if ok then q2[#q2 + 1] = s end
        end
      end
      for _, s in ipairs(q2) do used[s] = true end
      zoneOnly = #q2
      for _, m in ipairs(maps) do
        for _, s in ipairs(byMap[m]) do if not used[s] then q2[#q2 + 1] = s end end
      end
      for _, s in ipairs(later) do q2[#q2 + 1] = s end
      queue = q2
    end
  end
  local window = zoneOnly or (o.zone and R.ZONE_WINDOW) or R.WINDOW
  while i <= #queue and #seg < window do
    local s = queue[i]
    if not MOVABLE[s.kind] then break end
    local p = o.point(s, ref)
    if not p or (start and not dist(start, p)) then break end
    info[s] = { point = p, order = i, reasons = {} }
    if o.ready and s.kind == "turnin" and o.ready(s) then
      info[s].ready = true
      info[s].reasons[1] = "ready to hand in"
    end
    seg[#seg + 1] = s
    ref = p
    i = i + 1
  end
  local rest = {}
  for j = i, #queue do rest[#rest + 1] = queue[j] end

  -- Zone mode: the steps are your quest log's, in no order of TUG's: only the running counts
  local tugYards = o.zone and 0 or R.TUG_YARDS

  -- 1b. a quest that's ready to hand in, further down TUG's list, with its NPC near you or
  -- near the route: hand it in on the way. TUG's order doesn't hold it back (a quest gives
  -- the same XP or more the sooner you hand it in), and what it opens still waits for TUG.
  if start and o.ready and #seg > 0 then
    local keep = {}
    for j, s in ipairs(rest) do
      local took = false
      if s.kind == "turnin" and o.ready(s) then
        local p = o.point(s, start)
        if p and dist(start, p) then
          local close = cost(start, p) <= R.DETOUR
          for _, t in ipairs(seg) do
            if close then break end
            close = cost(info[t].point, p) <= R.DETOUR
          end
          if close then
            info[s] = { point = p, order = i + j - 1, reasons = { "ready to hand in" }, ready = true }
            seg[#seg + 1] = s
            took = true
          end
        end
      end
      if not took then keep[#keep + 1] = s end
    end
    rest = keep
  end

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
        local reach = R.DETOUR
        for _, s in ipairs(seg) do
          local d = dist(info[s].point, p)
          if d and d <= reach then close = true break end
        end
        -- a quest you added from a suggestion always comes along, wherever it is best
        if close or e.always then
          extraCount = extraCount + 1
          info[e] = { point = p, order = 1000 + extraCount, reasons = { e.always and "you added it" or "on the way" }, extra = true }
          seg[#seg + 1] = e
        end
      end
    end
  end

  -- 3. nearest next step that is allowed, small nudge towards TUG's own order
  local penalty = o.penalty or function() return 0 end
  -- steps out of TUG's order (extras have no place in it)
  local function inversions(order)
    local n = 0
    for k = 1, #order do
      local a = info[order[k]]
      if not (a.extra or a.ready) then
        for m = k + 1, #order do
          local b = info[order[m]]
          if not (b.extra or b.ready) and b.order < a.order then n = n + 1 end
        end
      end
    end
    return n
  end
  -- running, the group penalty weighted so early places cost the most, and leaving TUG's order
  local function total(order)
    local sum, cur, n = 0, start, #order
    for k, s in ipairs(order) do
      sum = sum + cost(cur, info[s].point) + penalty(s) * (n - k + 1) / n
      cur = info[s].point
    end
    return sum + (tugYards > 0 and inversions(order) * tugYards or 0)
  end

  local rules = pairsOf(seg)
  local function valid(order) return validWith(order, rules) end

  -- "Follow TUG exactly" (o.strict): TUG's own order. A hand-in that's ready or an old quest
  -- on the way goes right after the step it is nearest to (first when it's nearest to you).
  local function tugOrder()
    local ord, add = {}, {}
    for _, s in ipairs(seg) do
      if info[s].extra or info[s].ready then add[#add + 1] = s else ord[#ord + 1] = s end
    end
    for _, s in ipairs(add) do
      local p = info[s].point
      local at, best = 0, cost(start, p)
      for k, t in ipairs(ord) do
        local c = cost(info[t].point, p)
        if c < best then at, best = k, c end
      end
      local cand = {}
      for k = 0, #ord do
        if k > 0 then cand[#cand + 1] = ord[k] end
        if k == at then cand[#cand + 1] = s end
      end
      if valid(cand) then ord = cand else ord[#ord + 1] = s end
    end
    return ord
  end

  -- nearest allowed step first, from `cur` (the first steps of `order` already placed)
  local function greedy(order, cur)
    local remaining, placed = {}, {}
    for _, s in ipairs(order) do placed[s] = true end
    for _, s in ipairs(seg) do if not placed[s] then remaining[#remaining + 1] = s end end
    while #remaining > 0 do
      local best, bestC
      for k, s in ipairs(remaining) do
        local free = true
        for _, t in ipairs(remaining) do
          if t ~= s and needs(s, t) then free = false break end
        end
        if free then
          -- each step TUG has before this one, still left, is a step out of TUG's order
          local skips = 0
          if not (info[s].extra or info[s].ready) then
            for _, t in ipairs(remaining) do
              if not (info[t].extra or info[t].ready) and info[t].order < info[s].order then skips = skips + 1 end
            end
          end
          local c = cost(cur, info[s].point) + skips * tugYards + penalty(s)
          if not bestC or c < bestC then best, bestC = k, c end
        end
      end
      local s = table.remove(remaining, best or 1)
      order[#order + 1] = s
      cur = info[s].point
    end
    return order
  end
  local order, bestTotal, switched
  if o.strict then
    order = tugOrder()
    bestTotal, switched = total(order), false
  else
  order = greedy({}, start)

  -- 4. improve: move single steps to another place, and reverse pieces of the route (2-opt),
  -- while that makes it shorter. Greedy "nearest first" alone gets stuck: a step that is
  -- nearest now can belong later, next to a quest you can only take after handing one in
  -- elsewhere - moving it there is what saves the run back. `from` keeps steps before it fixed.
  -- Each move is first priced from the few legs it changes (cheap); only a move that looks
  -- shorter is checked against the quest rules and the full cost (with the group penalty).
  local function improve(ord, from)
    local best = total(ord)
    local function pt(k) if k == 0 then return start end return info[ord[k]].point end
    local function edge(i, j) return cost(pt(i), pt(j)) end
    local function try(cand)
      if valid(cand) then
        local t = total(cand)
        if t + 1 < best then ord, best = cand, t return true end
      end
      return false
    end
    for _ = 1, 6 do
      local improved = false
      local n = #ord
      -- move a piece of 1-3 steps elsewhere
      for len = 1, 3 do
        local a = from
        while a <= n - len + 1 do
          local e = a + len - 1
          local gain = edge(a - 1, a) + (e < n and edge(e, e + 1) or 0) - (e < n and edge(a - 1, e + 1) or 0)
          local moved = false
          for j = from - 1, n do
            if j < a - 1 or j > e then
              local add = edge(j, a) + (j < n and (edge(e, j + 1) - edge(j, j + 1)) or 0)
              if add - gain < -1 then
                local cand = {}
                for k = 1, n do
                  if k < a or k > e then cand[#cand + 1] = ord[k] end
                  if k == j then for m = a, e do cand[#cand + 1] = ord[m] end end
                end
                if j == 0 then
                  local c2 = {}
                  for m = a, e do c2[#c2 + 1] = ord[m] end
                  for k = 1, n do if k < a or k > e then c2[#c2 + 1] = ord[k] end end
                  cand = c2
                end
                if try(cand) then improved, moved = true, true break end
              end
            end
          end
          if not moved then a = a + 1 end
        end
      end
      -- reverse a piece (2-opt)
      for a = from, n - 1 do
        local inner = 0
        for b = a + 1, n do
          inner = inner + edge(b, b - 1) - edge(b - 1, b)
          local delta = edge(a - 1, b) - edge(a - 1, a) + inner
            + (b < n and (edge(a, b + 1) - edge(b, b + 1)) or 0)
          if delta < -1 then
            local cand = {}
            for k = 1, a - 1 do cand[#cand + 1] = ord[k] end
            for k = b, a, -1 do cand[#cand + 1] = ord[k] end
            for k = b + 1, n do cand[#cand + 1] = ord[k] end
            if try(cand) then improved = true break end
          end
        end
      end
      if not improved then break end
    end
    return ord, best
  end
  -- start from both the nearest-first order and TUG's own order, keep the shorter result
  order, bestTotal = improve(order, 1)
  if valid(seg) then
    local fromTug, tugTotal = improve({ unpack(seg) }, 1)
    if tugTotal + 1 < bestTotal then order, bestTotal = fromTug, tugTotal end
  end

  -- 5. keep the current step unless switching saves real running (compared with the best
  -- route that still starts with it, so a better optimizer doesn't make the step jump)
  switched = false
  if o.prevFirst and order[1] and order[1].key ~= o.prevFirst then
    local keepIdx
    for k, s in ipairs(order) do if s.key == o.prevFirst then keepIdx = k end end
    -- you're at it (in its area, or by its NPC): it stays until it's done
    local at = keepIdx and cost(start, info[order[keepIdx]].point) <= R.AT
    if keepIdx then
      local first = order[keepIdx]
      local keep = { first }
      for k, s in ipairs(order) do if k ~= keepIdx then keep[#keep + 1] = s end end
      if valid(keep) then
        -- the best route that starts with it, from the same kinds of start as the free one (one
        -- start alone gets stuck and makes a switch look better than it is)
        local kept, keptTotal = improve(keep, 2)
        local seeds = { greedy({ first }, info[first].point) }
        local tugKeep = { first }
        for _, s in ipairs(seg) do if s ~= first then tugKeep[#tugKeep + 1] = s end end
        seeds[#seeds + 1] = tugKeep
        -- the route shown last time (it started with this step): what's still in it, in its
        -- order, the rest after - so staying is never priced worse than what you were following
        if o.prevOrder then
          local byKey, used, prevSeed = {}, {}, {}
          for _, s in ipairs(seg) do byKey[s.key] = s end
          for _, k in ipairs(o.prevOrder) do
            local s = byKey[k]
            if s and not used[s] then used[s] = true; prevSeed[#prevSeed + 1] = s end
          end
          if prevSeed[1] == first then
            for _, s in ipairs(seg) do if not used[s] then prevSeed[#prevSeed + 1] = s end end
            seeds[#seeds + 1] = prevSeed
          end
        end
        for _, sd in ipairs(seeds) do
          if valid(sd) then
            local o2, t2 = improve(sd, 2)
            if t2 < keptTotal then kept, keptTotal = o2, t2 end
          end
        end
        if at or keptTotal <= bestTotal + R.SWITCH then
          order, bestTotal = kept, keptTotal
        else
          switched = true
        end
      else
        switched = true
      end
    end
  end

  end -- not strict

  -- 6. reasons and distances
  local prev = start
  for k, s in ipairs(order) do
    local inf = info[s]
    inf.dist = cost(prev, inf.point)
    prev = inf.point
    if not (inf.extra or inf.ready) then
      local tugRank = 0
      for _, t in ipairs(order) do
        if not (info[t].extra or info[t].ready) and info[t].order < inf.order then tugRank = tugRank + 1 end
      end
      if k == 1 and inf.order > 1 then
        inf.reasons[#inf.reasons + 1] = switched and "you took another path" or "closest right now"
      elseif k - 1 < tugRank and tugYards > 0 then
        inf.reasons[#inf.reasons + 1] = "closer than TUG's order"
      end
    end
    local nxt = order[k + 1]
    if nxt then
      local d = dist(inf.point, info[nxt].point)
      if d and d <= R.NEAR then inf.reasons[#inf.reasons + 1] = "same area as next" end
    end
  end

  -- Zone mode: what comes after the planned stretch keeps the quest rules too (a step goes
  -- after the ones it needs; without this a hand-in could come before its objectives)
  if o.zone then
    for _ = 1, #rest do
      local moved = false
      for k = 1, #rest do
        local last
        for m = k + 1, #rest do if needs(rest[k], rest[m]) then last = m end end
        if last then
          table.insert(rest, last + 1, rest[k])
          table.remove(rest, k)
          moved = true
          break
        end
      end
      if not moved then break end
    end
  end
  local route = {}
  for _, s in ipairs(order) do route[#route + 1] = s end
  for _, s in ipairs(rest) do route[#route + 1] = s end
  local keys = {}
  for k = 1, math.min(#order, R.WINDOW) do keys[k] = order[k].key end
  return { route = route, info = info, switched = switched, yards = bestTotal, keys = keys }
end

-- What handing in `step` opens further along the route: quests taken later whose prerequisite
-- (q.after, from Questie) is a quest this step hands in. Returns the quest ids in route order and
-- a set of the route's steps for those quests (taking, doing and handing them in).
function R.Unlocks(route, step)
  local ids, steps = {}, {}
  if not step then return ids, steps end
  local handsIn = {}
  for _, q in ipairs(quests(step)) do if q.kind == "QT" then handsIn[q.id] = true end end
  if not next(handsIn) then return ids, steps end
  local opened = {}
  for _, s in ipairs(route or {}) do
    if s ~= step then
      for _, q in ipairs(quests(s)) do
        if q.kind == "QA" and not opened[q.id] then
          for _, p in ipairs(q.after or {}) do
            if handsIn[p] then opened[q.id] = true; ids[#ids + 1] = q.id break end
          end
        end
      end
    end
  end
  for _, s in ipairs(route or {}) do
    if s ~= step then
      for _, q in ipairs(quests(s)) do if opened[q.id] then steps[s] = true end end
    end
  end
  return ids, steps
end

return R
