-- Main: wires game events to Sync, Speed, Router, Group, the window and the map.
-- Nothing here needs a click.
local _, SF = ...
local G, UI = SF.Game, SF.UI
local GP = SF.Group

local DB_DEFAULTS = { compact = false, hidden = false, hideGuidelime = true, arrow = true, pins = true,
                      auto = true, fly = true, vendor = true, buttons = true, sound = true, questTimes = {},
                      minimapIcon = {}, abandon = true, flightpaths = true, hearth = true, trainer = true,
                      supplies = true, questItems = true, tracker = true, session = true,
                      dungeons = true, talents = true, rested = true, groupWait = true, solo = false,
                      addonPanel = true, upgrades = true, tugOrder = true, story = true, danger = true, flights = {} }
local CHAR_DEFAULTS = { later = {}, postpone = {}, sticky = {}, dismissedClass = {}, pace = {}, clock = {},
                        keepQuests = {}, keepItems = {}, fpIgnore = {}, taxi = {}, bind = {}, upgradeIgnore = {},
                        dungeonIgnore = {}, dungeonRuns = {}, added = {}, doneByHand = {} }
local HEARTH_SNOOZE = 600 -- seconds a dismissed "wrong hearthstone" card stays away
local WAIT_SNOOZE = 120   -- seconds a dismissed "wait for X" card stays away
local waitSnoozed, restDismissed = 0, false
local MEET_SNOOZE = 300  -- seconds a dismissed "meet up" card stays away
local SPLIT_SNOOZE = 600 -- seconds a dismissed "split group" card stays away
local splitSnoozed = 0
local lastUpgrade        -- the bag upgrade on the card
local lastSugg = {}      -- the suggestion cards on screen, by id ("Go" and "Add" look them up)
local PART_STEP = 45     -- seconds per step left in a part (walking and talking), plus objectives
-- "Later" in a group: normally Later quests come back in a group (Later = with friends),
-- but pressing Later while grouped means "not now" for this session
local notNow = {}
local pendingRun  -- { zone, name, part }: the dungeon run the card asks about
local pendingPart  -- { name, order }: the next TUG part the card asks about

-- A TUG part you just finished (its last step done): say so. Parts you outgrew don't count.
local partsWithSteps   -- part name -> true, from the last sync (nil before the first)
local function announceParts(sync)
  local now = {}
  for _, g in ipairs(sync.guides or {}) do
    for _, st in ipairs(g.steps) do
      if st.status == "todo" then now[g.name] = true; break end
    end
  end
  if partsWithSteps then
    for _, g in ipairs(sync.guides or {}) do
      -- done, not just skipped (a dungeon you said no to isn't "complete")
      local done, skipped = 0, 0
      for _, st in ipairs(g.steps) do
        if st.status == "done" then done = done + 1
        elseif st.status == "skip" and #(st.quests or {}) > 0 then skipped = skipped + 1 end
      end
      if partsWithSteps[g.name] and not now[g.name] and not g.outgrown and done >= skipped then
        local nxt = sync.guide and sync.guide.name
        local msg = "Congratz! " .. g.name .. " is complete." .. ((nxt and nxt ~= g.name) and (" Next: " .. nxt) or "")
        SF.Print(msg)
        if UIErrorsFrame then UIErrorsFrame:AddMessage(msg, SF.color.gold[1], SF.color.gold[2], SF.color.gold[3]) end
      end
    end
  end
  partsWithSteps = now
end

local function shownRows() return (SF.UI and SF.UI.Rows and SF.UI.Rows()) or 6 end  -- steps under "Next"
local REPLAN_YARDS = 40  -- re-plan the route after moving this far
local STEP_OVERHEAD = 25 -- seconds per step for talking, looting, etc. (route ETA)
local PLAN_SEND = 10     -- planner re-sends the group route at least this often (s)

local function defaults(t, d)
  for k, v in pairs(d) do
    if t[k] == nil then t[k] = (type(v) == "table") and {} or v end
  end
  return t
end

-- XP per hour, measured over the last 20 minutes of play ------------------
local xpSamples, lastXP, lastMax, sessionStart = {}, nil, nil, nil

-- this play session, for /sf session and the summary at the next login
local session = { xp = 0, quests = 0, steps = 0 }

local function trackXP()
  local xp, max = UnitXP("player"), UnitXPMax("player")
  local now = GetTime()
  sessionStart = sessionStart or now
  if lastXP then
    local gained = (xp >= lastXP) and (xp - lastXP) or (lastMax - lastXP + xp)
    if gained > 0 then
      xpSamples[#xpSamples + 1] = { t = now, xp = gained }
      session.xp = session.xp + gained
    end
  end
  lastXP, lastMax = xp, max
end

local function xpRate()
  local now = GetTime()
  local window = 20 * 60
  while xpSamples[1] and now - xpSamples[1].t > window do table.remove(xpSamples, 1) end
  local elapsed = now - math.max(sessionStart or now, now - window)
  if elapsed < 180 or #xpSamples == 0 then return nil end
  local sum = 0
  for _, s in ipairs(xpSamples) do sum = sum + s.xp end
  return sum / elapsed * 3600
end

-- state -------------------------------------------------------------------
local lastCurrentKey, announced, lastPlanPos, lastAhead = nil, false, nil, nil
local lastOrder          -- the route's step keys from the last plan (keeps it steady)
local viaSteps = {}          -- "Fly to X" steps put before a far step, by key
local voyageSteps = {}       -- "Take the boat to X" steps put before a step on another continent
local lastRoute, lastStart  -- the whole planned route and where you were (for Later's comeback)
local zoneCache, detourCache = {}, {}
local decided, decidedFor = {}, nil     -- Speed decisions, kept per level + solo/group
local stepById, inGuide = {}, {}
SF.inGuide = inGuide
local grindCache = nil
local grindDismissedLevel = nil
local progressSnap, lastProgressAt = {}, nil
local lastPlanSent = 0
local lastBehind = nil
local lastJoin = {}       -- steps of friends' quests you could join (sent with your todo list)
local meetSnoozed = 0     -- GetTime() until which the "meet up" card stays hidden
local lastActiveAt, lastActivePos = nil, nil   -- for the quest clock: moving or making progress
local chores = {}         -- what the chore cards are about (for Yes / Later)
local hearthSnoozed = 0

local function zoneName()
  local zone = G.Position()
  return zone
end

-- a step of the shared order: TUG's, or one of the quest log's / your own (made here, see logStep)
local otherStep
local function byId(id) return stepById[id] or (otherStep and otherStep(id)) end
SF.StepById = byId

local function buildIndexes()
  for _, g in ipairs(SF.guides) do
    for _, s in ipairs(g.steps) do
      stepById[g.order .. "." .. s.index] = s
      for _, q in ipairs(s.quests) do inGuide[q.id] = true end
    end
  end
end

-- Steps done so far (all TUG parts): "Skip 5 steps" counts on this.
SF.doneCount = 0
local function countDone(sync)
  local n = 0
  for _, g in ipairs(sync and sync.guides or {}) do
    for _, s in ipairs(g.steps or {}) do if s.status == "done" then n = n + 1 end end
  end
  return n
end
-- the step with this key in the last sync, and how many route steps are before it
local function stepByKey(key)
  for _, g in ipairs(SF.sync and SF.sync.guides or {}) do
    for _, s in ipairs(g.steps or {}) do if s.key == key then return s end end
  end
end
local function stepsBefore(key)
  local r = SF.result
  if not r then return nil end
  if r.current and r.current.key == key then return 1 end
  for i, s in ipairs(r.upcoming or {}) do if s.key == key then return i + 1 end end
end
-- quests you skipped for a few steps that are still waiting: id -> steps left (or true).
-- One comes back when the step it waits for (Later showed it: "comes back after X") is done,
-- or after that many steps done when there was no such step.
local function postponed()
  local out = {}
  for id, p in pairs(StigfinnarenChar.postpone) do
    local back = G.IsCompleted(id)
    local left
    if p.after then
      local s = stepByKey(p.after)
      if SF.sync and (not s or s.status == "done" or s.status == "skip") then back = true end
      left = stepsBefore(p.after) or true
    else
      left = (p.at or 0) - SF.doneCount
      if left <= 0 then back = true end
    end
    if back then StigfinnarenChar.postpone[id] = nil else out[id] = left end
  end
  return out
end

local function laterList()
  local out = {}
  for id in pairs(StigfinnarenChar.later) do
    out[#out + 1] = { id = id, name = G.QuestName(id), note = "for a group" }
  end
  for id in pairs(notNow) do
    if not StigfinnarenChar.later[id] then out[#out + 1] = { id = id, name = G.QuestName(id), note = "not today" } end
  end
  for id, left in pairs(postponed()) do
    if not StigfinnarenChar.later[id] and not notNow[id] then
      out[#out + 1] = { id = id, name = G.QuestName(id), note = type(left) == "number"
        and string.format("back in %d %s", left, left == 1 and "step" or "steps") or "back soon" }
    end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

local function playerPoint()
  if G.InInstance() then return nil end
  local px, py, inst = G.PlayerWorld()
  if not px then return nil end
  return { wx = px, wy = py, inst = inst, radius = 0, map = G.ZoneMap(G.PlayerMap()) }
end

-- learn where you walk from one zone into another (for the route line)
local lastWalk
local function learnCrossing()
  local here = playerPoint()
  if not here or not here.map or (UnitOnTaxi and UnitOnTaxi("player")) then lastWalk = nil return end
  if lastWalk and lastWalk.map ~= here.map then
    StigfinnarenDB.crossings = StigfinnarenDB.crossings or {}
    SF.Map.LearnCrossing(StigfinnarenDB.crossings, lastWalk.map, here.map, lastWalk, here)
  end
  lastWalk = here
end

-- learn the ground you walk (trails the route line can follow)
local trailState = {}
local function learnTrail()
  if StigfinnarenDB.trails == false then return end
  local here = playerPoint()
  local dead = UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")
  if (UnitOnTaxi and UnitOnTaxi("player")) or dead then here = nil end
  StigfinnarenDB.trails = StigfinnarenDB.trails or {}
  SF.Trails.Record(StigfinnarenDB.trails, trailState, here)
end

local function locate(step, ref)
  local ok, p = pcall(SF.Locate.Point, step, ref, G)
  if ok then return p end
  return nil
end

local function inParty() return G.GroupSize() > 1 end

-- Pace: learn seconds per objective unit from how fast your quest counters move.
local function learnPace()
  local now = GetTime()
  local gained, snap = 0, {}
  for id, q in pairs(G.LogQuests()) do
    snap[id] = {}
    for i, o in ipairs(q.objectives) do
      local h = o.have or 0
      snap[id][i] = h
      local before = progressSnap[id] and progressSnap[id][i]
      if before and h > before then gained = gained + (h - before) end
    end
  end
  progressSnap = snap
  if gained > 0 then
    lastActiveAt = now
    if lastProgressAt and now - lastProgressAt < 120 then
      SF.Speed.Learn(StigfinnarenChar.pace, now - lastProgressAt, gained)
    end
    lastProgressAt = now
  end
end

-- Yards between where a quest is taken and where it is done (there and back).
local function detour(id)
  local c = detourCache[id]
  if c ~= nil then return c or nil end
  local a = locate({ kind = "accept", quests = { { kind = "QA", id = id } } }, nil)
  local d = a and locate({ kind = "do", quests = { { kind = "QC", id = id } } }, a)
  local yd = a and d and G.Distance(a, d)
  detourCache[id] = yd and yd * 2 or false
  return yd and yd * 2 or nil
end

-- Quests you added from a suggestion (class quests are not in TUG): their own take, do and
-- hand-in steps, made from where the quest is now. They always join the route (Router extras
-- with `always`), wherever they fit best. Done or dropped: they leave the list.
local ADDED_GUIDE = { name = "Added by you", order = 1000000, minLevel = 0, maxLevel = 99 }
local addedCache = {}
local LOG_GUIDE = { name = "Your quest log", order = 1000001, minLevel = 0, maxLevel = 99 }
-- Zone mode: a quest log step of its own (objectives "QC" or hand-in "QT"), the same table every time
local function logStep(id, k)
  local key = "log:" .. k .. ":" .. id
  local s = addedCache[key]
  if not s then
    local q = { id = id, kind = k, name = G.QuestName(id) }
    s = { key = key, kind = k == "QC" and "do" or "turnin", index = id * 3 + (k == "QC" and 1 or 2),
          guide = LOG_GUIDE, quests = { q }, todoQuests = { q }, status = "todo" }
    addedCache[key] = s
  end
  return s
end
-- Zone mode: the story's next quest to take, a step of its own
local function storyStep(id)
  local key = "story:QA:" .. id
  local s = addedCache[key]
  if not s then
    local q = { id = id, kind = "QA", name = G.QuestName(id) }
    s = { key = key, kind = "accept", index = id * 3, guide = LOG_GUIDE, quests = { q }, todoQuests = { q },
          status = "todo", story = true }
    addedCache[key] = s
  end
  return s
end
-- ids in the group's shared order ("order.index") for steps that aren't TUG's: a friend's quest
-- log step or added quest; an added step you have yourself is the same table as yours
otherStep = function(id)
  local base = tostring(id):match("^(%d+%.%d+)d$")
  if base then
    local orig = stepById[base]
    return orig and SF.Sync.MadeDo(orig.key .. ":do") or nil
  end
  local order, index = tostring(id):match("^(%d+)%.(%d+)$")
  order, index = tonumber(order), tonumber(index)
  if not order then return nil end
  local qid, r = math.floor(index / 3), index % 3
  if order == ADDED_GUIDE.order then
    local mine = addedCache["add:" .. (r == 0 and "QA" or r == 1 and "QC" or "QT") .. ":" .. qid]
    if mine then return mine end
  elseif order ~= LOG_GUIDE.order then
    return nil
  end
  if r == 0 then return order == LOG_GUIDE.order and storyStep(qid) or nil end
  return logStep(qid, r == 1 and "QC" or "QT")
end
local focusQuests
-- quest ids the route already has steps for (TUG's own)
local function routeQuestIds(sync)
  local t = {}
  for _, list in ipairs({ sync and sync.queue or {}, sync and sync.behindSteps or {} }) do
    for _, s in ipairs(list) do
      for _, q in ipairs(s.todoQuests or s.quests or {}) do t[q.id] = true end
    end
  end
  return t
end
-- a dungeon focus also brings its quests TUG doesn't have (Attune's chains)
local function focusExtras(sync)
  local ids = focusQuests()
  if not ids then return {} end
  local known, out = routeQuestIds(sync), {}
  local player = sync and sync.player
  for id in pairs(ids) do
    if not known[id] and not G.IsCompleted(id) and SF.Search.ForYou(id, player, G) then out[id] = true end
  end
  return out
end
local function addedSteps(sync)
  local out = {}
  local list = StigfinnarenChar.added
  local ids, from = {}, {}
  for id in pairs(list) do ids[#ids + 1] = id; from[id] = "added" end
  for id in pairs(focusExtras(sync)) do
    if not from[id] then ids[#ids + 1] = id end
    from[id] = "focus"   -- added by you and part of the focus: it's on the Focus route
  end
  -- finished quests in your log that no step in the guide hands in (TUG takes a few and
  -- hands them in only in the other faction's files): a hand-in of their own, or they
  -- sit in the log for good. Later works on them like on any TUG step.
  if sync and sync.guides then
    local inGuide = {}
    for _, g in ipairs(sync.guides) do
      for _, st in ipairs(g.steps) do
        if st.status == "todo" then
          for _, q in ipairs(st.todoQuests or {}) do inGuide[q.id] = true end
        end
      end
    end
    local wait = StigfinnarenChar.postpone or {}
    for id, lq in pairs(G.LogQuests() or {}) do
      if lq.complete and not from[id] and not inGuide[id] and not StigfinnarenChar.later[id]
          and not notNow[id] and not wait[id] then
        ids[#ids + 1] = id; from[id] = "log"
      end
    end
  end
  table.sort(ids)
  local needFirst = {}
  for _, g in ipairs(sync and sync.guides or {}) do
    for _, st in ipairs(g.steps) do
      if st.status == "todo" then
        for _, q in ipairs(st.todoQuests or {}) do
          if q.kind == "QA" then for _, p in ipairs(q.after or {}) do needFirst[p] = true end end
        end
      end
    end
  end
  for _, id in ipairs(ids) do
    if G.IsCompleted(id) then
      list[id] = nil
    else
      local lq = G.LogQuest(id)
      local kinds = {}
      if not lq then kinds = { "QA", "QC", "QT" }
      elseif not lq.complete then kinds = { "QC", "QT" }
      else kinds = { "QT" } end
      local objectives = G.Questie(id, "objectives")
      for _, k in ipairs(kinds) do
        if k ~= "QC" or (type(objectives) == "table" and next(objectives) ~= nil) then
          local key = "add:" .. k .. ":" .. id
          local s = addedCache[key]
          if not s then
            local q = { id = id, kind = k, name = G.QuestName(id), after = k == "QA" and SF.Search.After(id, G) or nil }
            s = { key = key, kind = k == "QA" and "accept" or k == "QC" and "do" or "turnin",
                  index = id * 3 + (k == "QA" and 0 or k == "QC" and 1 or 2), guide = ADDED_GUIDE,
                  quests = { q }, todoQuests = { q }, status = "todo", always = true, added = true }
            addedCache[key] = s
          end
          s.focus = from[id] == "focus"
          s.fromLog = from[id] == "log"
          -- a finished quest TUG never hands in: on the way, like an old hand-in, unless a
          -- quest on the route needs it first
          s.always = not s.fromLog or (needFirst[id] == true)
          if s.fromLog then s.oldPart = true end
          out[#out + 1] = s
        end
      end
    end
  end
  return out
end
SF.AddedSteps = function() return addedSteps(SF.sync) end

-- A quest focus: the quest and every quest you still have to do before it (done ones left out),
-- one of an "any of these" group (the one in your log, or else the first).
function SF.FocusChain(id, Game)
  local ids, n = {}, 0
  local function visit(q, depth)
    if ids[q] or depth > SF.Search.CHAIN_DEPTH or Game.IsCompleted(q) then return end
    ids[q] = true; n = n + 1
    local miss = Game.MissingPre(q)
    if not miss then return end
    for _, p in ipairs(miss.all or {}) do visit(p, depth + 1) end
    if miss.any then
      local pick
      for _, p in ipairs(miss.any) do if Game.LogQuest(p) then pick = p end end
      visit(pick or miss.any[1], depth + 1)
    end
  end
  visit(id, 0)
  return ids, n
end

-- Focus (StigfinnarenChar.focus = its name): a dungeon's quests, from Attune's chains and TUG's
-- own dungeon quests, or one quest and the ones before it (StigfinnarenChar.focusQuest = its id).
-- They're never skipped as slow, the dungeon run is on, and their steps go first in the queue
-- the route is planned from (see focusFirst).
local focusCache
function focusQuests()
  local f = StigfinnarenChar.focus
  if not f then return nil end
  local fq = StigfinnarenChar.focusQuest
  if focusCache and focusCache.name == f and focusCache.quest == fq then return focusCache.ids, focusCache.zones end
  local skip = StigfinnarenChar.focusSkip or {}
  if fq then
    local ids = SF.FocusChain(fq, G)
    for id in pairs(skip) do ids[id] = nil end
    local zones = {}
    for id in pairs(ids) do
      local dz = G.QuestDungeonZone(id)
      if dz then zones[dz] = true end
    end
    focusCache = { name = f, quest = fq, ids = ids, zones = zones }
    return ids, zones
  end
  local IN = SF.Insights
  local key = IN.Key(f)
  local ids, zones = {}, {}
  local _, byQuest = IN.Attune()
  for id, name in pairs(byQuest or {}) do if IN.Key(name) == key then ids[id] = true end end
  for _, g in ipairs(SF.guides or {}) do
    for _, st in ipairs(g.steps or {}) do
      for _, q in ipairs(st.quests or {}) do
        if q.dungeon and IN.Key(G.AreaName(q.dungeon) or "") == key then ids[q.id] = true; zones[q.dungeon] = true end
      end
    end
  end
  for id in pairs(skip) do ids[id] = nil end
  focusCache = { name = f, ids = ids, zones = zones }
  return ids, zones
end
SF.FocusQuests = focusQuests

-- The focus dungeon's steps first, in their own order (the route sees them as first in TUG's
-- order). A quest you can't take yet - its prerequisite isn't done and isn't part of the
-- focus - stays where it was.
-- only = true: just the focus steps (the Focus route), nothing from the rest of TUG
function SF.FocusFirst(queue, ids, done, only)
  if not ids then return queue end
  -- quests held back: can't be taken yet (and then neither their objectives nor hand-in)
  local held = {}
  for _, s in ipairs(queue) do
    for _, q in ipairs(s.todoQuests or {}) do
      if ids[q.id] and q.kind == "QA" then
        for _, pre in ipairs(q.after or {}) do if not ids[pre] and not done(pre) then held[q.id] = true end end
      end
    end
  end
  local front, rest = {}, {}
  for _, s in ipairs(queue) do
    local hit, blocked = false, false
    for _, q in ipairs(s.todoQuests or {}) do
      if ids[q.id] then hit = true end
      if held[q.id] then blocked = true end
    end
    if hit and not blocked then front[#front + 1] = s else rest[#rest + 1] = s end
  end
  if only then return front end
  if #front == 0 then return queue end
  for _, s in ipairs(rest) do front[#front + 1] = s end
  return front
end

-- which route is active while you focus on a dungeon: "focus" (its quests only) or "tug"
function SF.FocusRoute()
  if not StigfinnarenChar.focus then return nil end
  return StigfinnarenChar.focusRoute == "tug" and "tug" or "focus"
end
function SF.SetFocusRoute(which)
  StigfinnarenChar.focusRoute = which
  SF.Print(which == "tug" and "Route: TUG. Your focus quests wait in the Focus list." or
           ("Route: " .. (StigfinnarenChar.focus or "focus") .. " quests only."))
  SF.Replan()
end

-- Sync, then let Speed drop slow quests / elite-while-solo, then sync again.
local function syncWithSpeed()
  local p = G.Player()
  local size = G.GroupSize()
  local key = p.level .. ":" .. (size > 1 and "group" or "solo")
  if decidedFor ~= key then decided, decidedFor = {}, key end

  -- a quest focus ends when the quest is done
  local fq = StigfinnarenChar.focusQuest
  if fq and G.IsCompleted(fq) then
    SF.Print("Focus done: " .. (StigfinnarenChar.focus or ("quest " .. fq)) .. ". The route follows TUG again.")
    StigfinnarenChar.focus, StigfinnarenChar.focusQuest, StigfinnarenChar.focusRoute = nil, nil, nil
    StigfinnarenChar.focusSkip = nil
    focusCache = nil
  end
  local fids, fzones = focusQuests()
  local yes = StigfinnarenChar.dungeonRuns
  if fzones and next(fzones) then
    yes = {}
    for k, v in pairs(StigfinnarenChar.dungeonRuns) do yes[k] = v end
    for z in pairs(fzones) do yes[z] = true end
  end
  local store = { later = StigfinnarenChar.later, sticky = StigfinnarenChar.sticky,
                  group = size > 1, notNow = notNow, avoid = SF.Speed.Avoid(decided), postpone = postponed(),
                  dungeonYes = yes, guideFrom = StigfinnarenChar.guideFrom }
  for id in pairs(SF.Insights.Gear()) do decided[id] = false end
  for id in pairs(fids or {}) do decided[id] = false end
  store.avoid = SF.Speed.Avoid(decided)
  if StigfinnarenDB.tugOrder ~= false or StigfinnarenDB.zoneMode then store.avoid = {} end
  local sync = SF.Sync.Run(SF.guides, G, store)
  local rate = xpRate()
  -- "Follow TUG exactly": no quest is left out as slow
  for _ = 1, (StigfinnarenDB.tugOrder == false and not StigfinnarenDB.zoneMode) and 3 or 0 do
    local cands, seen = {}, {}
    for _, s in ipairs(sync.queue) do
      if s.kind == "accept" then
        for _, q in ipairs(s.todoQuests or {}) do
          if decided[q.id] == nil and not seen[q.id] then seen[q.id] = true; cands[#cands + 1] = q.id end
        end
      end
    end
    if #cands == 0 then break end
    local before = 0
    for _ in pairs(store.avoid) do before = before + 1 end
    local player = sync.player
    player.groupSize = size
    -- an old/gray pre-quest kept only because it opens something: worth the run back?
    local rescue = sync.rescue or {}
    local here = playerPoint()
    SF.Speed.Evaluate({
      candidates = cands, Game = G, player = player, pace = StigfinnarenChar.pace,
      speed = G.Speed(), detour = detour, inGuide = inGuide, ahead = lastAhead,
      unlocks = function(id) return rescue[id] and rescue[id].ids end,
      backtrack = function(id)
        if not rescue[id] then return nil end
        local giver = locate({ kind = "accept", quests = { { kind = "QA", id = id } } }, here)
        local d = here and giver and G.Distance(here, giver)
        return d and 2 * d or 4000   -- another zone or continent: a long way
      end,
      groupSize = size, decided = decided, measuredPerMin = rate and rate / 60,
      measured = function(id) return SF.Clock.Measured(StigfinnarenDB.questTimes, id) end,
    })
    for id in pairs(SF.Insights.Gear()) do decided[id] = false end
    for id in pairs(fids or {}) do decided[id] = false end
    local avoid = SF.Speed.Avoid(decided)
    local after = 0
    for _ in pairs(avoid) do after = after + 1 end
    if after == before then break end
    store.avoid = avoid
    sync = SF.Sync.Run(SF.guides, G, store)
  end
  sync.player.groupSize = size
  announceParts(sync)
  return sync
end

-- The TUG part you're on and roughly how long it has left: steps left, plus the objectives
-- of the quests you still have to do at your own pace. Sent to the group.
local function partLeft(sync)
  local g = sync and sync.guide
  if not (g and g.order) then return nil end
  local secs, unit = 0, SF.Speed.Unit(StigfinnarenChar.pace)
  for _, s in ipairs(g.steps or {}) do
    if s.status == "todo" and not s.behind then
      secs = secs + PART_STEP
      for _, q in ipairs(s.todoQuests or {}) do
        if q.kind == "QC" then secs = secs + SF.Speed.Units(q.id, G) * unit end
      end
    end
  end
  return { order = g.order, secs = secs, name = g.name }
end
SF.PartLeft = partLeft

-- Group: tell the others what I have and need -------------------------------
local function publish(sync, force)
  if not (sync and inParty()) then return end
  local steps, behind = {}, {}
  for i, s in ipairs(sync.queue) do if i <= 60 then steps[#steps + 1] = s end end
  for i, s in ipairs(sync.behindSteps) do if i <= 20 then steps[#steps + 1] = s; behind[s] = true end end
  -- quests a friend has that you could join: tell them, so they see "Share with ..."
  for _, s in ipairs(lastJoin) do steps[#steps + 1] = s end
  GP.Send("S", GP.EncodeState(sync.player, playerPoint(), zoneName(), partLeft(sync)), force)
  GP.Send("T", GP.EncodeSteps(steps, behind), force)
  if GP.myWait ~= nil then GP.Send("W", GP.myWait and "1" or "0", force) end
  -- the picked guide part of the one who leads is the group's (also for someone who joins later)
  local leads = G.LeaderName()
  if GP.Active() then leads = GP.Planner(G.MyName(), leads, sync.player.level) end
  if StigfinnarenChar.guideFrom and leads == G.MyName() then GP.Send("G", StigfinnarenChar.guideFrom, force) end
  GP.Send("L", GP.EncodeLog(G.LogQuests()), force)
  local c = GP.EncodeChoice()
  if c then GP.Send("C", c, force) end
end

-- the last level (GetMaxPlayerLevel in game, 60 in classic)
function SF.MaxLevel()
  local ok, n = false, nil
  if GetMaxPlayerLevel then ok, n = pcall(GetMaxPlayerLevel) end
  return (ok and type(n) == "number" and n > 0) and n or 60
end
-- "Grind to level N" when the guide runs out (one step per level, kept so its key stays)
local END_GUIDE = { name = "After the guide", order = 1000001, minLevel = 0, maxLevel = 99, steps = {} }
local endGrind = {}

-- Grind spot for a "grind to X" step (cached until you move 300 yd or level).
local function grindFor(need, start, player)
  if not (SF.Grind.byLevel and start) then return nil end
  local key = player.level .. ":" .. math.floor(need / 500)
  if grindCache and grindCache.key == key then
    local d = G.Distance(grindCache.pos, start)
    if d and d < 300 then return grindCache.best end
  end
  local best = SF.Grind.Best({
    player = player, start = start, Game = G, need = need,
    spawns = function(id) return SF.Locate.Spawns(id, G) end,
    pace = StigfinnarenChar.pace, speed = G.Speed(), groupSize = player.groupSize,
  })
  grindCache = { key = key, pos = start, best = best }
  return best
end

-- in a group: the lowest level among you (a quest should be one everyone can take)
local function groupLow(player)
  local low = player.level
  if GP.Active() then
    for _, m in pairs(GP.members) do if m.level and m.level < low then low = m.level end end
  end
  return low
end

-- the quests of a zone that lead on to another one (looked up again every few seconds at most)
local leadsCache = {}
local function leadsHere(map, player)
  local who, low = player, groupLow(player)
  local c = leadsCache
  if c.map == map and c.level == low and c.list == SF.NextZone.list and GetTime() - c.at < 5 then return c.leads end
  if low < player.level then
    who = {}
    for k, v in pairs(player) do who[k] = v end
    who.level = low
  end
  local forYou = function(id) return SF.Search.ForYou(id, player, G) and G.QuestieDoable(id) ~= false end
  leadsCache = { map = map, level = low, list = SF.NextZone.list, at = GetTime(),
                 leads = SF.NextZone.Leads(map, who, G, forYou) }
  return leadsCache.leads
end

-- Zone mode: where you are in the zone's story, and the zone it leads on to (Story.lua)
local function storyZone(m)
  local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(m)
  return info and info.name or nil
end
local onwardCache = {}
local function storyNow(player, start)
  local db, S = StigfinnarenDB, SF.Story
  if not (db.zoneMode and db.story and start and start.map) then return nil end
  local map = start.map
  local d = { map = map, zone = storyZone(map), zoneName = storyZone, loading = S.data == nil,
              told = { chapters = {}, side = {} } }
  if d.loading then return d end
  local o = {
    level = groupLow(player), zoneName = storyZone, city = function(n) return SF.Chores.CITIES[n] end,
    doable = function(id) return G.QuestieDoable(id) ~= false end,
    forYou = function(id) return SF.Search.ForYou(id, player, G) end,
    leads = leadsHere(map, player),
  }
  o.near = function(m)
    local c = S.Arc(m, G, o.forYou)[1]
    local p = c and locate({ kind = "accept", quests = { { id = c.ids[1], kind = "QA" } } }, start)
    return p and p.inst == start.inst
  end
  d.told = S.Told(map, G, o, (StigfinnarenChar.storyPick or {})[map])
  -- (every zone is weighed: only now and then)
  local c = onwardCache
  if c.map ~= map or c.level ~= o.level or c.leads ~= o.leads or c.data ~= S.data or GetTime() - c.at > 10 then
    c = { map = map, level = o.level, leads = o.leads, data = S.data, at = GetTime(), zones = S.Onwards(map, G, o) }
    onwardCache = c
  end
  -- the next zone is yours to choose; with one only, that is the one
  d.choices = c.zones
  local pick = (StigfinnarenChar.storyNext or {})[map]
  for _, z in ipairs(d.choices) do if z.map == pick then d.onward = z end end
  if not d.onward and #d.choices == 1 then d.onward = d.choices[1] end
  d.choose = not d.onward and #d.choices > 1
  d.opts = o
  return d
end
-- the quest the story wants you to take next, when your log has nothing left in this zone
-- (empty = nothing anywhere: then also the next zone's story, wherever it starts)
local function storyTake(player, start, empty)
  local d = storyNow(player, start)
  if not d or d.loading then return nil end
  local function free(id)
    return id and not G.LogQuest(id) and not G.IsCompleted(id) and not StigfinnarenChar.later[id]
      and not notNow[id] and not (StigfinnarenChar.postpone or {})[id]
  end
  local function from(told)
    local n = told.now and told.now.next
    if n and n.kind == "QA" and free(n.id) then return n.id end
    for _, c in ipairs(told.chapters) do
      if c.next and c.next.kind == "QA" and free(c.next.id) then return c.next.id end
    end
  end
  local function side()
    for _, c in ipairs(d.told.side) do
      if c.next and c.next.kind == "QA" and free(c.next.id) then return c.next.id end
    end
  end
  -- the main story waits for a level: the zone's other stories meanwhile; told: onwards
  local id = from(d.told) or (d.told.now and side())
  if id then return id end
  local on = d.onward
  if on and on.quest and free(on.quest.id) then return on.quest.id end
  if not empty then return nil end
  return on and from(SF.Story.Told(on.map, G, d.opts)) or side()
end

local function suggestions(player, routed)
  local start = routed.start
  local out = {}
  -- the group is on different TUG parts, far apart: who waits, and what to do meanwhile
  local split = routed.split
  if split and GetTime() >= splitSnoozed then
    local function mins(p) return math.max(1, math.ceil((p and p.secs or 0) / 60)) end
    local function names(list)
      local t = {}
      for _, b in ipairs(list) do t[#t + 1] = b.name end
      return table.concat(t, ", ")
    end
    local short = GP.ShortPart
    if split.iAhead then
      local first = split.behind[1]
      local who = names(split.behind)
      local part = short(first.part.name) or "an earlier part"
      local left = string.format("About %d min left there. ", mins(first.part))
      if GP.myWait == nil then
        out[#out + 1] = {
          id = "splitwait", kind = "ask",
          title = who .. (#split.behind == 1 and " is" or " are") .. " still on " .. part,
          text = left .. "Wait? Yes: take quests and flight paths, quests you share wait. No: go on alone.",
        }
      elseif GP.myWait then
        local n = routed.held or 0
        out[#out + 1] = {
          id = "splitwait", kind = "ask",
          title = "Waiting for " .. who,
          text = string.format("~%d min left for %s. %d %s %s needs %s. Keep waiting? No: do them now.",
            mins(first.part), who, n, n == 1 and "step" or "steps", who, n == 1 and "waits" or "wait"),
        }
      end
    elseif split.iBehind then
      local mine = SF.sync and partLeft(SF.sync)
      local ahead = GP.members[split.ahead]
      local waits = ahead and ahead.waits
      local finish = mine and string.format("Finish %s (~%d min), then ", short(mine.name) or "your part", mins(mine)) or "Finish your part, then "
      local where = short(split.aheadPart.name) or "a later part"
      out[#out + 1] = {
        id = "split", kind = "meet",
        title = waits and (split.ahead .. " waits for you in " .. where) or (split.ahead .. " is ahead, in " .. where),
        text = finish .. "join " .. split.ahead .. (waits and ". Your shared quests are kept for you."
                                                         or ". Ask them to wait (they haven't said)."),
      }
    end
  end
  -- the group is split up and I'm not at the shared next step: say where to meet
  local meet = routed.meet
  if meet and GetTime() >= meetSnoozed then
    local label = routed.current and SF.Sync.Label(routed.current, G) or "the next step"
    local zone = routed.current and routed.current.loc and routed.current.loc.zone
    local where = meet.dist and (SF.Num(meet.dist) .. " yd from you") or "in another zone"
    local who = #meet.there > 0 and (table.concat(meet.there, ", ") .. (#meet.there == 1 and " is" or " are") .. " there already. ") or ""
    out[#out + 1] = {
      id = "meet", kind = "meet",
      title = "Meet the group at the next step",
      text = who .. label .. (zone and (" in " .. zone) or "") .. ", " .. where .. ". The arrow shows the way.",
    }
  end
  -- someone in the group is far behind: ask once whether the route should help
  local target = routed.behind
  if target and GP.NeedsAnswer(target) then
    local me = G.MyName()
    local title
    local bq = routed.behindQuests
    if bq then
      -- same level, but quests the others already did
      local what = string.format("%d quests (≈%s XP)", bq.count, SF.Num(bq.xp))
      title = (target == me) and ("You have " .. what .. " the others already did")
                             or (target .. " has " .. what .. " you already did")
    else
      local gap = string.format("%.1f", routed.gap):gsub("%.", ",")
      title = (target == me) and ("You are " .. gap .. " levels behind the group") or (target .. " is " .. gap .. " levels behind")
    end
    out[#out + 1] = {
      id = "catchup", kind = "ask", title = title,
      text = (target == me) and "Should the route help you catch up? Your best quests go first. No: the route follows the highest level's part."
                            or ("Should the route help " .. target .. " catch up? " .. target .. "'s best quests go first, the others get XP from your kills. No: the route follows the highest level's part."),
    }
  end
  local IN, db, ch = SF.Insights, StigfinnarenDB, StigfinnarenChar
  -- the route moved on to a new TUG part by itself: ask before you go along with it
  -- (Yes: go on; No: pick the part yourself). Never when you picked a part.
  pendingPart = nil
  local now = routed.current and routed.current.guide
  if not ch.guideFrom and now and now.maxLevel and now.maxLevel < 99 then
    -- the parts in route order
    local nowAt, okAt
    for i, g in ipairs(SF.sync and SF.sync.guides or {}) do
      if g == now then nowAt = i end
      if ch.partOk and g.name == ch.partOk.name then okAt = i end
    end
    if nowAt and not okAt then
      ch.partOk = { name = now.name }   -- first time (or that part is gone): where you are is fine
    elseif nowAt and nowAt > okAt then
      pendingPart = { name = now.name }
      out[#out + 1] = {
        id = "partnext", kind = "ask", title = "Next guide part: " .. now.name .. "?",
        text = ch.partOk.name .. " is behind you. Yes: go on with " .. now.name
          .. ". No: pick the part you want (the guide line works too).",
      }
    end
  end
  -- gear in your bags that beats what you wear (GearQuest's score for your spec)
  lastUpgrade = nil
  if db.upgrades then
    local u = IN.Upgrades(ch.upgradeIgnore, SF.Chores.BagItems())[1]
    if u then
      u.name = u.link
      local worn = u.vs and GetItemInfo(u.vs)
      local card = IN.UpgradeCard(u, IN.ClassPlanSpec(), worn)
      if card then lastUpgrade = u; out[#out + 1] = card end
    end
  end
  -- TUG's next part is a dungeon run: ask before the route sends you in
  pendingRun = nil
  for _, sk in ipairs((SF.sync and SF.sync.skipped) or {}) do
    local q = sk.quest
    local lvl = q and (G.Questie(q.id, "questLevel") or 0) or 0
    if q and q.dungeon and ch.dungeonRuns[q.dungeon] == nil and player.level <= lvl + 3 then
      pendingRun = { zone = q.dungeon, name = G.AreaName(q.dungeon) or "the dungeon", part = sk.step.guide.name }
      break
    end
  end
  if pendingRun then
    local n = 0
    for _, sk in ipairs(SF.sync.skipped) do if sk.quest.dungeon == pendingRun.zone then n = n + 1 end end
    out[#out + 1] = {
      id = "dungeonrun", kind = "ask", title = "Run " .. pendingRun.name .. "?",
      text = string.format("TUG's %s is a dungeon run (%d %s). Yes: %s the route, find a group. "
        .. "No: the route goes around it.", pendingRun.part, n, n == 1 and "quest" or "quests",
        n == 1 and "it joins" or "they join"),
    }
  end
  local extra = {}
  if db.groupWait and GetTime() >= waitSnoozed and player.groupSize > 1 then extra.waits = IN.Waits(IN.Party()) end
  for _, card in ipairs(IN.Cards(extra)) do out[#out + 1] = card end
  -- chores: gray quests, flight paths, hearthstone, trainer, supplies, old quest items
  local CH = SF.Chores
  chores = {}
  local o = { level = player.level, zone = zoneName(), buys = db.supplies }
  if db.abandon then
    chores.abandon = CH.AbandonList(G.LogQuests(), player.level, G, ch.keepQuests, SF.sync and SF.sync.rescue)
    o.abandon = chores.abandon
  end
  if db.hearth and GetTime() >= hearthSnoozed then
    local steps = { routed.current }
    for _, s in ipairs(routed.upcoming or {}) do steps[#steps + 1] = s end
    o.hearth = CH.HearthWarning(steps, ch.bind)
  end
  if db.flightpaths then
    local list = CH.FlightMasterList()
    chores.fp = list and CH.NewFlightMaster(start, list, CH.Known(), G.Distance, ch.fpIgnore)
    o.fp = chores.fp
  end
  if db.trainer and not SF.Partners.By("trainer")
     and CH.TrainerDue(player.level, ch.trainedLevel) and ch.trainerDismissed ~= player.level then
    o.trainer = true
  end
  local snap = CH.Snapshot()
  if db.supplies and not CH.lowSnoozed then o.low = snap.low end
  if db.questItems then
    chores.items = {}
    for _, it in ipairs(snap.leftovers) do
      local price = select(11, GetItemInfo(it.id)) or 0
      if it.noValue or price == 0 then chores.items[#chores.items + 1] = it end
    end
    o.leftovers = chores.items
  end
  -- from the other addons (OneForAll dungeons, talent plan) and rested XP
  extra = {}
  if db.dungeons then
    local ignore = ch.dungeonIgnore[player.level] or {}
    -- the dungeon the next steps lead to comes first (Attune)
    local prefer, of = {}, IN.QuestDungeon()
    local steps = { routed.current }
    for _, s in ipairs(routed.upcoming or {}) do steps[#steps + 1] = s end
    for _, s in ipairs(steps) do
      for _, q in ipairs(s and s.quests or {}) do
        if of[q.id] then prefer[IN.Key(of[q.id])] = true end
      end
    end
    extra.dungeon = IN.DungeonNow(player.level, player.groupSize or 1, ignore,
      function(id) return G.IsCompleted(id) end, function(id) return G.LogQuest(id) ~= nil end, prefer)
    chores.dungeon = extra.dungeon
    -- solo: the same dungeon as a line in the addons panel (a card only with a group for it)
    chores.dungeonInfo = (not extra.dungeon and db.addonPanel) and IN.DungeonNow(player.level, IN.DUNGEON_GROUP, ignore,
      function(id) return G.IsCompleted(id) end, function(id) return G.LogQuest(id) ~= nil end, prefer) or nil
  else
    chores.dungeonInfo = nil
  end
  -- unspent talent points: a line in the addons panel when it's on, otherwise a card
  if db.talents and not db.addonPanel and not SF.Partners.By("talents") and ch.talentsDismissed ~= player.level then
    extra.talents = IN.Talents()
  end
  if db.rested and not restDismissed and IsResting and IsResting()
     and GetTime() - (session.start or GetTime()) >= IN.REST_AFTER then
    extra.rest = { rested = GetXPExhaustion and GetXPExhaustion() or 0, xpMax = player.xpMax }
  end
  -- order: gray quests, hearth, flight path, dungeon, talents, trainer, supplies, items, rest
  local tips, later = IN.Cards(extra), { trainer = true, supplies = true, items = true }
  local rest = tips[#tips] and tips[#tips].id == "rest" and table.remove(tips) or nil
  for _, card in ipairs(CH.Cards(o)) do
    if later[card.id] then
      for _, t in ipairs(tips) do out[#out + 1] = t end
      tips = {}
    end
    out[#out + 1] = card
  end
  for _, t in ipairs(tips) do out[#out + 1] = t end
  if rest then out[#out + 1] = rest end

  -- behind TUG: grind a little here instead of arriving under-levelled
  if lastAhead and lastAhead < -1 and grindDismissedLevel ~= player.level then
    local need = math.floor(-lastAhead * player.xpMax)
    local g = grindFor(need, start, player)
    if g then
      local behind = string.format("%.1f", -lastAhead):gsub("%.", ",")
      out[#out + 1] = {
        id = "grind", kind = "grind", point = g.point, goLabel = "Grind: " .. g.name,
        title = "You are " .. behind .. " levels behind TUG",
        text = string.format("Grind %s (lvl %d): ~%d kills, about %d min.", g.name, g.level, g.kills, math.ceil(g.secs / 60)),
      }
    end
  end
  local CQ = SF.ClassQuests
  if CQ.list then
    local n = 0
    for _, q in ipairs(CQ.Available(player, G, StigfinnarenChar.dismissedClass)) do
      if n >= 2 then break end
      if not StigfinnarenChar.added[q.id] then
        n = n + 1
        if zoneCache[q.id] == nil then zoneCache[q.id] = CQ.StartZone(q.id, G) or false end
        local zone = zoneCache[q.id]
        q.title = "Class quest: " .. q.name .. " (lvl " .. q.level .. ")"
        q.text = (zone and ("Starts in " .. zone .. ". ") or "") .. "Not in TUG: Add puts it in your route."
        q.point = start and locate({ kind = "accept", quests = { { id = q.id, kind = "QA" } } }, start) or nil
        q.goLabel = "Take: " .. q.name
        q.addQuest = q.id
        out[#out + 1] = q
      end
    end
  end
  -- Zone mode: dungeon quests to take next to you, and a dungeon close by you have quests for when
  -- the route is about to leave (their Do steps have no place on the map, so the route can't say it)
  if db.zoneMode and db.dungeons and start and start.map and SF.NextZone.dungeon then
    local NZ = SF.NextZone
    local function names(list, max)
      local t = {}
      for i, q in ipairs(list) do if i <= max then t[#t + 1] = q.name end end
      return table.concat(t, ", ") .. (#list > max and (" and " .. (#list - max) .. " more") or "")
    end
    local leaving = true
    for _, s in ipairs({ routed.current, unpack(routed.upcoming or {}) }) do
      local q = s and s.quests and s.quests[1]
      -- (its own hand-in waits for the run)
      local p = q and not G.QuestDungeonZone(q.id) and locate(s, start)
      local y = p and G.Distance(start, p)
      if p and (p.map == start.map or (y and y <= SF.Router.BORDER)) then leaving = false break end
    end
    local list = NZ.Dungeons(player, G, {
      forYou = function(id) return SF.Search.ForYou(id, player, G) and G.QuestieDoable(id) ~= false end,
      skip = function(id) return ch.later[id] or notNow[id] or (ch.postpone or {})[id] or false end,
      point = function(id, kind)
        return locate({ kind = kind == "QA" and "accept" or "turnin", quests = { { id = id, kind = kind } } }, start)
      end,
      dist = function(p) return G.Distance(start, p) end,
    })
    for _, d in ipairs(list) do
      local near, far = {}, {}
      for _, q in ipairs(d.take) do
        if q.dist and q.dist <= NZ.TAKE_NEAR then near[#near + 1] = q else far[#far + 1] = q end
      end
      if #near > 0 and not ch.dismissedClass["dungeontake" .. d.zone] then
        out[#out + 1] = { id = "dungeontake" .. d.zone, prio = 2, point = near[1].point, goLabel = "Take: " .. near[1].name,
          title = (#near == 1 and "Dungeon quest close by: " or #near .. " dungeon quests close by: ") .. d.name,
          text = "Take " .. names(near, 3) .. "." }
      end
      if leaving and #d.log > 0 and d.dist and d.dist <= NZ.LEAVE_NEAR and not ch.dismissedClass["dungeonleave" .. d.zone] then
        out[#out + 1] = { id = "dungeonleave" .. d.zone, prio = 2, title = "Before you leave: " .. d.name,
          text = #d.log .. (#d.log == 1 and " quest" or " quests") .. " for it in your log. Find a group now, or come back later."
            .. (#far > 0 and (" Not taken yet: " .. names(far, 3) .. ".") or "") }
      end
    end
  end
  -- Zone mode, nothing left in your log for this zone: the quests here that lead on
  if StigfinnarenDB.zoneMode and start and start.map and SF.NextZone.list then
    local left = false
    for _, s in ipairs({ routed.current, unpack(routed.upcoming or {}) }) do
      local p = s and #(s.quests or {}) > 0 and locate(s, start)
      if p and p.map == start.map then left = true break end
    end
    if not left then
      local n = 0
      for _, q in ipairs(leadsHere(start.map, player)) do
        if n >= SF.NextZone.SHOW then break end
        if not StigfinnarenChar.added[q.id] then
          n = n + 1
          local tug = SF.sync and SF.sync.guide and SF.sync.guide.name
          out[#out + 1] = {
            id = "lead" .. q.id, addQuest = q.id, goLabel = "Take: " .. (q.name or "?"),
            title = (q.crumb and "Leads on: " or "Next zone: ") .. (q.name or "?") .. " (lvl " .. q.level .. ")",
            text = "Nothing left in your log here. Hand in" .. (q.to and (" in " .. q.to) or " elsewhere") .. "."
              .. (n == 1 and tug and (" TUG at your level: " .. tug .. ".") or "") .. " Add puts it in your route.",
            point = locate({ kind = "accept", quests = { { id = q.id, kind = "QA" } } }, start),
          }
        end
      end
    end
  end
  for _, c in ipairs(out) do
    if c.id == "fp" and chores.fp then c.point, c.goLabel = chores.fp.point, "Flight path: " .. (chores.fp.name or "") end
  end
  return SF.RankSuggestions(out, start, G.Distance, G.Speed())
end

-- Most important first: the group, then what costs you time now, then the rest (stable).
-- Cards with a place get how far it is: "1 200 yd, ~3 min." in front of their text.
SF.SUGG_PRIO = { splitwait = 1, split = 1, meet = 1, catchup = 1, wait = 1, partnext = 1, dungeonrun = 2, hearth = 2,
                 upgrade = 3, abandon = 4, fp = 4, dungeon = 4, trainer = 5, talents = 5, supplies = 5,
                 grind = 6, items = 7, rest = 7 }
SF.SUGG_DEFAULT = 6   -- class quests
function SF.RankSuggestions(cards, start, dist, speed)
  for i, c in ipairs(cards) do
    c._i = i
    c.prio = SF.SUGG_PRIO[c.id] or c.prio or SF.SUGG_DEFAULT
    if c.point and start and not c._where then
      local d = dist(start, c.point)
      if d then
        d = math.max(0, d - (c.point.radius or 0))
        c.dist = d
        c._where = string.format("%s yd, ~%d min. ", SF.Num(d), math.max(1, math.ceil(d / math.max(1, speed or 7) / 60)))
      elseif c.point.inst and start.inst and c.point.inst ~= start.inst then
        c._where = "Another continent. "
      end
      if c._where then c.text = c._where .. (c.text or "") end
    end
  end
  table.sort(cards, function(a, b)
    if a.prio ~= b.prio then return a.prio < b.prio end
    return a._i < b._i
  end)
  return cards
end

-- Route + everything the window and the map need, from the last sync.
-- Cheap enough to run every few seconds while you move.
local lastRouteFirst      -- the shared route's first step (may be someone else's hand-in)
local SHARED_NEAR = 2000 -- yards: shared quests only: with something shared this close, your own wait
local sharedOnce = {}     -- quests everyone in the group had: shared until done, also when one is ahead
local beenThere = {}      -- someone else's steps you've been at (key -> true), until they're done
local SAME_PLACE = 60     -- yards between two kill areas that count as one place
local THEIRS_HERE = 60   -- yards: at someone else's hand-in, it's theirs, not your Now
local STORY_LOG = 18     -- quests in your log before the story stops asking you to take more
local HANDIN_NEAR = 120  -- yards: Zone mode, a finished quest's NPC this close is the Now step...
local HANDIN_PASS = 25   -- yards extra: on the way to one of them, another this little out of the way goes first
local HANDIN_KEEP = 180  -- ...and stays it until you're this far away (no flicker at the edge)
-- a hand-in whose quests are all complete in your own log
local function finishedByMe(s)
  local qs = s.kind == "turnin" and (s.todoQuests or s.quests) or {}
  for _, q in ipairs(qs) do
    local lq = q.kind == "QT" and G.LogQuest(q.id)
    if not (lq and lq.complete) then return false end
  end
  return #qs > 0
end
local function plan(sync)
  local player = sync.player
  local start = playerPoint()
  lastPlanPos = start

  -- in a group: everyone's steps, one shared route
  local me = G.MyName()
  local view
  local queue, extras = sync.queue, sync.behindSteps
  -- on different TUG parts and far apart: no shared route, everyone follows their own part
  local split, held
  if GP.Active() then
    local others = {}
    for name, m in pairs(GP.members) do others[#others + 1] = { name = name, part = m.part, pos = m.pos } end
    table.sort(others, function(a, b) return a.name < b.name end)
    split = GP.Split({ name = me, part = partLeft(sync), pos = start }, others, G.Distance)
  end
  if not GP.Active() then GP.myWait = nil end  -- a new group gets asked again
  if split and split.iAhead and GP.myWait then
    -- waiting: the quests the others still need stay for when you're together
    local behindMembers = {}
    for _, b in ipairs(split.behind) do
      local m = GP.members[b.name]
      if m then behindMembers[#behindMembers + 1] = { todo = m.todo, horizon = GP.Horizon(m) } end
    end
    local h1, h2
    queue, h1 = GP.Hold(queue, behindMembers)
    extras, h2 = GP.Hold(extras, behindMembers)
    held = #h1 + #h2
  end
  if GP.Active() and not split then
    view = GP.Build({ sync = sync, me = me, stepById = byId,
                      canTake = function(id) return G.CanTake(id, player.level) end })
    queue, extras = view.queue, view.extras
    -- "Shared quests only": just the steps everyone still needs
    if StigfinnarenDB.sharedOnly then
      queue, extras, view.onlyShared = GP.OnlyShared(view, queue, extras)
    end
    lastJoin = {}
    for s in pairs(view.join) do lastJoin[#lastJoin + 1] = s end
    table.sort(lastJoin, function(a, b) return a.index < b.index end)
  else
    lastJoin = {}
  end
  local planner = view and GP.Planner(me, G.LeaderName(), player.level)
  local behind, gap, catchup, behindQuests
  if view then
    local levels = GP.Levels(view, me, player)
    behind, gap = GP.Behind(levels)
    if not behind then
      -- same level, but lots of quests only one of you still has: behind in quests
      local xpMax = { [me] = player.xpMax }
      for name, m in pairs(GP.members) do xpMax[name] = m.xpMax end
      local n, xp, count = GP.QuestGap(view, levels, xpMax, G, SF.XP)
      if n then behind, behindQuests = n, { xp = xp, count = count } end
    end
    catchup = GP.CatchingUp(behind) and behind or nil
    if catchup then
      view.worth, view.unlocks = GP.Weigh(view, catchup, levels[catchup] or player.level, G, SF.XP)
    end
  end

  -- far-away steps kept from before the part you picked, and steps left in old parts, wait
  -- until you pass them. In a group the one who leads the route decides which parts are old; when the group
  -- helps someone catch up, that player's old steps stay too
  local isLeftover = view and GP.Leftover(view, me, GP.members, planner, catchup,
    StigfinnarenChar.guideFrom ~= nil, player.level) or nil
  queue, extras = SF.Router.Defer(queue, extras, start, locate, G.Distance,
    function(id) return G.LogQuest(id) ~= nil end, view ~= nil, isLeftover)
  if #queue == 0 then queue, extras = extras, {} end
  -- for /sf report: what the router got
  SF.lastPlanInput = { syncQueue = sync.queue, queue = queue, extras = extras, planner = planner,
                       split = split and true or false, group = view ~= nil, catchup = catchup }
  -- a dungeon focus: the Focus route is its quests only (TUG's and Attune's); the TUG route
  -- is TUG as usual and leaves out the Attune quests TUG doesn't have
  local which = SF.FocusRoute()
  local added = {}
  for _, s in ipairs(addedSteps(sync)) do
    if which == "focus" then
      if s.focus then added[#added + 1] = s end
    elseif not s.focus or StigfinnarenChar.added[s.quests[1].id] then
      added[#added + 1] = s
    end
  end
  if which == "focus" then
    local done = function(id) return G.IsCompleted(id) end
    local ids = focusQuests()
    local all = {}
    for _, s in ipairs(queue) do all[#all + 1] = s end
    for _, s in ipairs(extras) do all[#all + 1] = s end
    queue = SF.FocusFirst(all, ids, done, true)
    extras = {}
    -- Attune's quests with a place on the map join the queue (those inside go last, below)
    for _, s in ipairs(added) do
      if start and locate(s, start) then queue[#queue + 1] = s end
    end
  elseif #added > 0 then
    local e = {}
    for _, s in ipairs(extras) do e[#e + 1] = s end
    for _, s in ipairs(added) do e[#e + 1] = s end
    extras = e
    -- TUG has nothing left: your own steps are the route
    if #queue == 0 then queue, extras = extras, {} end
  end

  -- Zone mode: you pick up what you like; the route is the quests in your log (TUG's or not),
  -- their objectives and hand-ins in the fastest order. No Take steps of TUG's, no TUG flights:
  -- travel comes from the "Fly to" / "Take the boat" steps the route adds by itself.
  -- In a group: everyone's logs (each step for the ones who have the quest), or with "shared
  -- quests only" just the quests everyone has.
  local zoneSet
  if StigfinnarenDB.zoneMode and which ~= "focus" then
    local names = view and view.names or { me }
    -- your log, without what you said Later (or Already done) to
    local mine, wait = {}, StigfinnarenChar.postpone or {}
    for id, lq in pairs(G.LogQuests() or {}) do
      if not StigfinnarenChar.later[id] and not notNow[id] and not wait[id] and not G.IsCompleted(id) then
        mine[id] = lq
      end
    end
    local logs = { [me] = mine }
    for _, n in ipairs(names) do
      if n ~= me then logs[n] = (GP.members[n] and GP.members[n].log) or {} end
    end
    -- who still needs this quest step: has it, and (for its objectives) hasn't finished them
    local function holders(q)
      local t = {}
      if q.kind ~= "QC" and q.kind ~= "QT" then return t end
      for _, n in ipairs(names) do
        local lq = logs[n][q.id]
        if lq and (q.kind == "QT" or not lq.complete) then t[#t + 1] = n end
      end
      return t
    end
    local out, covered, who = {}, {}, {}
    local function add(s, force)
      local qs = s.todoQuests or s.quests or {}
      local new, need, seen = false, {}, {}
      for _, q in ipairs(qs) do
        local k = q.id .. q.kind
        if not covered[k] then covered[k] = true; new = true end
        for _, n in ipairs(holders(q)) do if not seen[n] then seen[n] = true; need[#need + 1] = n end end
      end
      if new and (#need > 0 or force) then
        out[#out + 1] = s
        who[s] = #need > 0 and need or { me }
      end
    end
    local function fromLogs(s)
      local qs = s.todoQuests or s.quests or {}
      if #qs == 0 or s.kind == "accept" then return false end
      for _, q in ipairs(qs) do if #holders(q) == 0 then return false end end
      return true
    end
    for _, list in ipairs({ queue, extras, sync.behindSteps or {} }) do
      for _, s in ipairs(list) do
        -- what you added yourself stays, Take and all
        if fromLogs(s) then add(s) elseif s.added and not s.fromLog then add(s, true) end
      end
    end
    -- quests in the logs that no step does or hands in yet: steps of their own
    local ids, seenId = {}, {}
    for _, n in ipairs(names) do
      for id in pairs(logs[n]) do if not seenId[id] then seenId[id] = true; ids[#ids + 1] = id end end
    end
    table.sort(ids)
    for _, id in ipairs(ids) do
      for _, k in ipairs({ "QC", "QT" }) do
        if not covered[id .. k] and #holders({ id = id, kind = k }) > 0 then
          local obj = k == "QC" and G.Questie(id, "objectives")
          if k ~= "QC" or (type(obj) == "table" and next(obj) ~= nil) then add(logStep(id, k)) end
        end
      end
    end
    -- shared quests only: steps everyone needs (nothing shared: everything), and what you have
    -- finished (your friend may have handed it in already)
    if view and StigfinnarenDB.sharedOnly and #names > 1 then
      local shared = {}
      -- (one of you finishing it first doesn't take it from the others' route)
      for _, id in ipairs(ids) do
        local all = true
        for _, n in ipairs(names) do if not logs[n][id] then all = false break end end
        if all then sharedOnce[id] = true end
      end
      for _, s in ipairs(out) do
        local both = false
        for _, q in ipairs(s.todoQuests or s.quests or {}) do both = both or sharedOnce[q.id] end
        if both or #who[s] >= #names or finishedByMe(s) then shared[#shared + 1] = s end
      end
      -- a quest one of you has with nothing shared anywhere near it comes along too: it goes before
      -- you leave the area (often a follow-up the other is about to take). Measured from quest to
      -- quest, not from you: the list doesn't change while you walk
      if #shared > 0 then
        local at, inShared = {}, {}
        for _, s in ipairs(shared) do
          inShared[s] = true
          -- (a hand-in only one of you has left holds nobody up)
          if s.kind == "do" or #who[s] >= #names then at[#at + 1] = start and locate(s, start) or nil end
        end
        for _, s in ipairs(out) do
          local p = start and s.kind == "do" and not inShared[s] and locate(s, start)
          if p then
            local alone = true
            for _, o in ipairs(at) do
              local d = G.Distance(p, o)
              if d and d < SHARED_NEAR then alone = false break end
            end
            if alone then shared[#shared + 1] = s end
          end
        end
        out = shared
      end
    end
    -- nothing left in the logs for this zone: the story's next quest, or the one that leads on
    if start and start.map and StigfinnarenDB.story then
      local here, near = false, nil
      for _, s in ipairs(out) do
        local p = locate(s, start)
        if p and G.ZoneMap(p.map) == start.map then here = true break end
        local d = p and G.Distance(start, p)
        if d and (not near or d < near) then near = d end
      end
      local n = 0
      for _ in pairs(G.LogQuests() or {}) do n = n + 1 end
      local id = not here and n < STORY_LOG and storyTake(player, start, #out == 0)
      local s = id and storyStep(id)
      -- (what your log has left just over the zone's border comes first when that is closer)
      local p = s and near and locate(s, start)
      if p and (G.Distance(start, p) or 0) > near then s = nil end
      if s then
        out[#out + 1] = s
        who[s] = { me }
      end
    end
    zoneSet = {}
    for _, s in ipairs(out) do
      zoneSet[s] = true
      if view then view.needers[s] = who[s] end
    end
    if view then view.onlyShared = nil end
    queue, extras = out, {}
  end

  -- a quest you can't take yet (level too low) waits; in a group, the shared order
  local function penalty(s)
    local p = view and GP.Penalty(s, view, catchup) or 0
    for _, q in ipairs(s.todoQuests or {}) do
      if q.minLevel and q.minLevel > player.level then
        p = p + 400 * (q.minLevel - player.level - player.xp / math.max(1, player.xpMax))
      end
    end
    return p
  end
  local route, info, switched
  if view and planner ~= me and GP.PlanFresh() and GP.plan.from == planner then
    -- follow the planner's order; anything it doesn't list comes after
    route, info = {}, {}
    local used = {}
    -- the same quest can be another step for you (you're in different guide parts): found by its quest
    local mineBy = {}
    for _, s in ipairs(queue) do
      for _, q in ipairs(s.todoQuests or s.quests or {}) do
        local k = q.kind .. q.id
        mineBy[k] = mineBy[k] or s
      end
    end
    local function known(id)
      local s = byId(id)
      if not zoneSet or (s and zoneSet[s]) then return s end
      for _, q in ipairs(s and s.quests or {}) do
        if mineBy[q.kind .. q.id] then return mineBy[q.kind .. q.id] end
      end
      local kind, quest = tostring(id):match("^%a+:(Q%u):(%d+)$")
      return kind and mineBy[kind .. quest] or s
    end
    for _, s in ipairs(GP.PlanSteps(known)) do
      if view.needers[s] and not used[s] and not (view.onlyShared and not GP.Shared(view, s))
         and not (zoneSet and not zoneSet[s]) then
        used[s] = true; route[#route + 1] = s
      end
    end
    for _, s in ipairs(queue) do if not used[s] then route[#route + 1] = s end end
  else
    local ok, r = pcall(SF.Router.Plan, {
      queue = queue, extras = extras, start = start,
      -- TUG mode: TUG's order. Zone mode: your quest log in the fastest order
      strict = StigfinnarenDB.tugOrder ~= false and not StigfinnarenDB.zoneMode,
      zone = StigfinnarenDB.zoneMode or nil,
      inLog = function(id) return G.LogQuest(id) ~= nil end,
      point = locate, dist = G.Distance, prevFirst = (view and lastRouteFirst) or lastCurrentKey, prevOrder = lastOrder,
      -- a hand-in whose quests are all complete in your log (in a group: only yours to hand in)
      ready = function(s)
        if view then
          local n = view.needers[s]
          if not n or #n ~= 1 or n[1] ~= me then return false end
        end
        local qs = s.todoQuests or {}
        if #qs == 0 then return false end
        for _, q in ipairs(qs) do
          local lq = G.LogQuest(q.id)
          if not (lq and lq.complete) then return false end
        end
        return true
      end,
      penalty = penalty,
    })
    if not ok or not r then r = { route = queue, info = {} } end
    route, info, switched = r.route, r.info or {}, r.switched
    lastOrder = r.keys
    if view and planner == me then
      local first = {}
      for i = 1, math.min(12, #route) do first[i] = route[i] end
      local now = GetTime()
      local force = now - lastPlanSent > PLAN_SEND
      if GP.Send("P", GP.EncodeSteps(first), force) then lastPlanSent = now end
    end
  end

  -- added quests with no place on the map (done inside a dungeon): last on your route, or
  -- first while you're inside; the card says where
  if #added > 0 then
    local inRoute, missing = {}, {}
    for _, s in ipairs(route) do inRoute[s] = true end
    for _, s in ipairs(added) do
      if not inRoute[s] and not (start and locate(s, start)) then
        local q = s.quests[1]
        local dz = G.QuestDungeonZone(q.id)
        local of = SF.Insights.QuestDungeon()[q.id]
        local where = (dz and G.AreaName(dz)) or of
        info[s] = info[s] or { reasons = {} }
        info[s].reasons = { where and ("inside " .. where) or "no place on the map" }
        missing[#missing + 1] = s
      end
    end
    if #missing > 0 then
      -- what comes after a missing step of the same quest (its hand-in after the dungeon part)
      local first = {}
      local RANK = { accept = 1, ["do"] = 2, turnin = 3 }
      for _, s in ipairs(missing) do
        local id = s.quests[1].id
        if not first[id] or RANK[s.kind] < first[id] then first[id] = RANK[s.kind] end
      end
      local keep = {}
      for _, s in ipairs(route) do
        local id = s.added and s.quests[1].id
        if id and first[id] and RANK[s.kind] > first[id] then missing[#missing + 1] = s else keep[#keep + 1] = s end
      end
      route = keep
      table.sort(missing, function(a, b)
        if a.quests[1].id ~= b.quests[1].id then return a.index < b.index end
        return RANK[a.kind] < RANK[b.kind]
      end)
      local r = {}
      if G.InInstance() then
        for _, s in ipairs(missing) do r[#r + 1] = s end
        for _, s in ipairs(route) do r[#r + 1] = s end
      else
        for _, s in ipairs(route) do r[#r + 1] = s end
        for _, s in ipairs(missing) do r[#r + 1] = s end
      end
      route = r
    end
  end

  -- a quest done inside a dungeon has no place on the map: the card says which dungeon
  for _, s in ipairs(route) do
    local q = s.kind == "do" and s.quests and s.quests[1]
    local dz = q and G.QuestDungeonZone(q.id)
    if dz and not (start and locate(s, start)) then
      info[s] = info[s] or { reasons = {} }
      if #(info[s].reasons or {}) == 0 then info[s].reasons = { "inside " .. (G.AreaName(dz) or "a dungeon") } end
    end
  end

  -- the others' own hand-ins and pick-ups stay in the shared order (the planner sends them).
  -- Once you are there (you handed yours in) they aren't your steps any more: yours go on,
  -- and the card says who is still handing in. Further away they are where the group goes.
  local theirsNow = {}
  lastRouteFirst = route[1] and route[1].key
  -- Zone mode: you're next to the NPC of a quest you have finished: hand it in now, nearest
  -- first, whatever the route was doing and also when a friend in the group isn't done yet
  if zoneSet and start then
    local near, dist, order, at = {}, {}, {}, {}
    for k, s in ipairs(route) do
      if finishedByMe(s) and not StigfinnarenChar.sticky[s.key] then
        local p = locate(s, start)
        local d = p and G.Distance(start, p)
        if d and d <= (s.key == lastCurrentKey and HANDIN_KEEP or HANDIN_NEAR) then
          near[#near + 1], dist[s], order[s], at[s] = s, d, k, p
        end
      end
    end
    if #near > 0 then
      table.sort(near, function(a, b)
        -- the one you're heading for stays first
        if (a.key == lastCurrentKey) ~= (b.key == lastCurrentKey) then return a.key == lastCurrentKey end
        if dist[a] ~= dist[b] then return dist[a] < dist[b] end
        return order[a] < order[b]
      end)
      -- ...but not past the NPC of another one: that is handed in in passing
      local head, pass, extra = near[1], nil, HANDIN_PASS
      for k = 2, #near do
        local s = near[k]
        local e = dist[s] + (G.Distance(at[s], at[head]) or 1e6) - dist[head]
        if e <= extra and dist[s] < dist[head] then pass, extra = k, e end
      end
      if pass then table.insert(near, 1, table.remove(near, pass)) end
      local r = {}
      for _, s in ipairs(near) do
        info[s] = info[s] or { reasons = {} }
        info[s].reasons = { "finished, and you're next to it" }
        r[#r + 1] = s
      end
      for _, s in ipairs(route) do if not dist[s] then r[#r + 1] = s end end
      route = r
    end
  end
  if view then
    local mine = {}
    local function here(s)
      local p = start and locate(s, start)
      local d = p and G.Distance(start, p)
      if d ~= nil and d - (p.radius or 0) <= THEIRS_HERE then beenThere[s.key] = true end
      -- once there you go on, and aren't called back when you walk away from it
      return beenThere[s.key] == true
    end
    local still = {}
    for _, s in ipairs(route) do still[s.key] = true end
    for k in pairs(beenThere) do if not still[k] then beenThere[k] = nil end end
    local later = {}
    for id in pairs(StigfinnarenChar.later) do later[id] = true end
    for id in pairs(notNow) do later[id] = true end
    local function saidLater(s)
      for _, q in ipairs(s.quests or {}) do if later[q.id] then return true end end
      return false
    end
    for _, s in ipairs(route) do
      -- a flight, hearth or walk you already did, a quest you said Later to, you're there,
      -- or you pressed Done on it (it's theirs: they go there themselves)
      if GP.OnlyTheirs(s, view, me, G, later)
          and (#(s.quests or {}) == 0 or saidLater(s) or here(s) or StigfinnarenChar.sticky[s.key]) then
        if #mine == 0 and #theirsNow < 2 then theirsNow[#theirsNow + 1] = s end
      else
        mine[#mine + 1] = s
      end
    end
    if #mine > 0 then route = mine else theirsNow = {} end
    -- Zone mode: kills only a friend needs, and your own in the same place: yours first. Else you
    -- could each stand there helping the other, and nobody does anything
    local function myKills(s)
      if s.kind ~= "do" then return false end
      for _, q in ipairs(s.todoQuests or s.quests or {}) do
        local lq = q.kind == "QC" and G.LogQuest(q.id)
        if lq and not lq.complete then return true end
      end
      return false
    end
    local at = zoneSet and start and route[1] and route[1].kind == "do" and not myKills(route[1]) and locate(route[1], start)
    if at then
      for k = 2, #route do
        local s = route[k]
        local p = myKills(s) and not StigfinnarenChar.sticky[s.key] and locate(s, start)
        local d = p and G.Distance(at, p)
        if d and d - (at.radius or 0) - (p.radius or 0) <= SAME_PLACE then
          -- (a copy: the group's order isn't yours to change)
          local r = { s }
          for i, o in ipairs(route) do if i ~= k then r[#r + 1] = o end end
          route = r
          break
        end
      end
    end
  end

  -- the guide has nothing left and you're not at max level: grind to the next level
  -- where it's best near you (never "All done!" at 55)
  if #route == 0 and sync and sync.guides and #sync.guides > 0 and player.level < SF.MaxLevel() then
    local to = player.level + 1
    local s = endGrind[to]
    if not s then
      s = { key = "grind:end:" .. to, kind = "xp", xp = to, quests = {}, todoQuests = {}, status = "todo",
            guide = END_GUIDE, index = 0, endGrind = true }
      endGrind[to] = s
    end
    -- Done on it: you're on your own until the next level
    if not StigfinnarenChar.sticky[s.key] then
      route = { s }
      info[s] = info[s] or { reasons = { "the guide has no quests left for you" } }
    end
  end

  -- on another continent: "Take the boat to X" first (gone once you're there; Done to skip it)
  local first = route[1]
  if first and start and not first.via and not first.voyage then
    local key = "voyage:" .. tostring(first.key)
    local p = not StigfinnarenChar.sticky[key] and locate(first, start) or nil
    local v = p and p.inst ~= start.inst and SF.Chores.Voyage(start, p, player.faction, G.World, G.Distance)
    if v then
      local st = voyageSteps[key]
      if not st or st.voyage.to ~= v.to then
        st = { key = key, kind = "voyage", quests = {}, todoQuests = {}, status = "todo",
               guide = first.guide, index = first.index }
        voyageSteps[key] = st
      end
      st.voyage, st.target = v, first
      local withBoat = { st }
      for _, s in ipairs(route) do withBoat[#withBoat + 1] = s end
      route = withBoat
      first = st
    end
  end
  -- far away: a flight you know may beat the walk. Then "Fly to X" is the step before it
  -- (done when you land, or Done on it to walk instead)
  if first and start and not first.via and first.kind ~= "fly" and first.kind ~= "hearth" and first.kind ~= "xp"
     and not (UnitOnTaxi and UnitOnTaxi("player")) then
    local key = "via:" .. tostring(first.key)
    local p = not StigfinnarenChar.sticky[key] and (first.voyage and first.voyage.point or locate(first, start)) or nil
    local cut = p and SF.Chores.FlightShortcut(start, p, G.Distance, G.Speed())
    if cut then
      local v = viaSteps[key]
      if not v or v.fly ~= cut.to then
        v = { key = key, kind = "fly", fly = cut.to, quests = {}, todoQuests = {}, status = "todo",
              guide = first.guide, index = first.index, via = true }
        viaSteps[key] = v
      end
      v.cut, v.target = cut, first
      local withFly = { v }
      for _, s in ipairs(route) do withFly[#withFly + 1] = s end
      route = withFly
    end
  end

  lastRoute, lastStart = route, start
  SF.lastRoute = route
  local current = route[1]
  local upcoming = {}
  for i = 2, math.min(#route, shownRows() + 1) do upcoming[#upcoming + 1] = route[i] end

  -- XP per shown step, distances, time, grind spots, group notes
  local speed = G.Speed()
  local gear = SF.Insights.Gear()
  local dungeonOf = SF.Insights.QuestDungeon()
  local projected, secs = 0, 0
  local shown = { current }
  for _, s in ipairs(upcoming) do shown[#shown + 1] = s end
  for _, s in ipairs(shown) do
    local inf = info[s] or { reasons = {} }
    info[s] = inf
    local xp, exact
    if s.kind == "turnin" then
      xp, exact = SF.XP.StepXP(s, player, G)
      projected = projected + (xp or 0)
    elseif s.kind == "accept" or s.kind == "do" then
      xp, exact = SF.XP.QuestValue(s, player, G)
      if s.kind == "do" then
        local own = SF.XP.StepXP(s, player, G) or 0
        -- helping a friend: you still get XP for the kills
        if own == 0 and view then
          own = GP.HelperXP(s, view, me, G, SF.XP, player)
          if own > 0 and not (xp and xp > 0) then inf.killXP = own end
        end
        projected = projected + own
      end
    elseif s.kind == "xp" then
      local need = SF.XP.XPTo(player, s.xp)
      s.grind = need > 0 and grindFor(need, start, player) or nil
      if s.grind then
        inf.grind = s.grind
        inf.point = s.grind.point
        projected = projected + need
      end
    end
    if xp and xp > 0 then inf.xp, inf.xpExact = xp, exact end
    for _, q in ipairs(s.quests or {}) do
      if gear[q.id] then inf.gear = gear[q.id] end
      if dungeonOf[q.id] then inf.dungeon = dungeonOf[q.id] end
    end
    if s.via and s.cut then inf.point, inf.fly = s.cut.point, s.cut end
    if s.voyage then inf.point = s.voyage.point end
    if not inf.point and start then inf.point = locate(s, start) end
    -- "Fly to": the arrow shows the way to the flight master
    if not inf.point and start and s.kind == "fly" then inf.point = SF.Chores.NearestFlightMaster(start, G.Distance) end
    if inf.point and start and not inf.dist then
      local d = G.Distance(start, inf.point)
      inf.dist = d and math.max(0, d - (inf.point.radius or 0)) or nil
    end
    if inf.grind then
      inf.secs = inf.grind.secs
    elseif s.via and s.cut then
      inf.secs = s.cut.secs - s.cut.last         -- walk to the flight master + the flight
    elseif current.via and current.target == s and current.cut then
      inf.secs = current.cut.last + STEP_OVERHEAD   -- from where you land
    elseif inf.dist then
      inf.secs = inf.dist / speed + STEP_OVERHEAD
    else
      inf.secs = nil
    end
    secs = secs + (inf.secs or STEP_OVERHEAD)
    if view then
      inf.group = GP.Annotate(s, view, me, G)
      if catchup then
        for _, n in ipairs(view.needers[s] or {}) do
          if n == catchup then inf.group.catchup = catchup end
        end
      end
    end
  end

  -- what is dangerous where Now sends you to do something (the people you take and hand in quests at
  -- mostly stand in towns); not while a flight, or the way to one, comes first
  if current and info[current] then
    local inf = info[current]
    local at = StigfinnarenDB.danger and not current.via and not current.voyage and current.kind == "do"
               and inf.point or nil
    inf.danger = at and SF.Danger.Near({ point = at, step = current, player = player, Game = G,
      spawns = function(id) return SF.Locate.Spawns(id, G) end }) or nil
  end

  local routeRate = (secs > 0 and projected > 0) and (projected / secs * 3600) or nil

  -- what the Now step opens further on (hand in the statuette -> Ruuzel): named on the card,
  -- and those quests' steps get their own color in the list and on the map
  local unlockIds, unlockSteps = SF.Router.Unlocks(route, current)
  -- one color per quest on screen (window and map), the same for its take, do and hand-in
  local colorIds = {}
  for _, s in ipairs(shown) do
    local id = SF.StepQuest(s)
    if id then colorIds[#colorIds + 1] = id end
  end
  for _, id in ipairs(unlockIds) do colorIds[#colorIds + 1] = id end
  SF.AssignQuestColors(colorIds)
  for _, s in ipairs(shown) do
    info[s] = info[s] or { reasons = {} }
    info[s].color = SF.QuestColor(SF.StepQuest(s))
  end
  if current and #theirsNow > 0 then
    local t = {}
    for _, s in ipairs(theirsNow) do
      local q = s.quests and s.quests[1]
      local who = table.concat(view.needers[s], ", ")
      if s.kind == "turnin" or s.kind == "accept" then
        t[#t + 1] = who .. (s.kind == "turnin" and " still hands in " or " still takes ")
                    .. ((q and (G.QuestName(q.id) or q.name)) or "a quest") .. (s.kind == "turnin" and " (yours is done)" or "")
      else
        t[#t + 1] = who .. " still has: " .. SF.Sync.Label(s, G)
      end
    end
    info[current] = info[current] or { reasons = {} }
    info[current].theirs = t
  end
  if current and #unlockIds > 0 then
    local opens = {}
    for _, id in ipairs(unlockIds) do opens[#opens + 1] = { name = G.QuestName(id) or ("quest " .. id), color = SF.QuestColor(id) } end
    info[current] = info[current] or { reasons = {} }
    info[current].unlocks = opens
  end
  for s in pairs(unlockSteps) do
    info[s] = info[s] or { reasons = {} }
    info[s].unlocked = true
  end

  -- arrow + pins
  if SF.Map then
    local cinf = current and info[current]
    SF.Map.SetTarget(current, cinf and cinf.point, current and SF.Sync.Label(current, G))
    local pins = {}
    for _, s in ipairs(shown) do
      pins[#pins + 1] = { step = s, point = info[s] and info[s].point, label = SF.Sync.Label(s, G),
                          unlocked = info[s] and info[s].unlocked, color = info[s] and info[s].color }
    end
    SF.Map.SetPins(pins)
    -- dotted route line on the minimap and the world map
    SF.Map.SetRoute(start, SF.Map.Path(start, SF.Map.LineStops(pins), StigfinnarenDB.crossings, StigfinnarenDB.trails or nil))
  end

  -- the group line in the window
  local members, meet
  if split then
    members = {}
    local names = {}
    for name in pairs(GP.members) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do
      local m = GP.members[name]
      local d = m.pos and start and G.Distance(start, m.pos)
      members[#members + 1] = { name = name, level = m.level, frac = (m.xp or 0) / math.max(1, m.xpMax or 1),
                                dist = d, zone = m.zone, part = m.part, waits = m.waits,
                                ahead = name == split.ahead }
    end
  elseif view then
    members = {}
    local others = {}
    for _, name in ipairs(view.names) do
      if name ~= me then
        local m = GP.members[name]
        local d = m and m.pos and start and G.Distance(start, m.pos)
        members[#members + 1] = { name = name, level = m.level, frac = m.xp / math.max(1, m.xpMax),
                                  dist = d, planner = name == planner, catchup = name == catchup, zone = m.zone }
        others[#others + 1] = { name = name, pos = m.pos }
      end
    end
    local target = current and info[current] and info[current].point
    meet = start and GP.Meet({ pos = start }, others, target, G.Distance) or nil
  end

  return {
    current = current, upcoming = upcoming, info = info, left = #route,
    projected = projected, routeRate = routeRate, switched = switched,
    members = members, iPlan = view and planner == me, start = start,
    behind = behind, gap = gap, catchup = catchup, behindQuests = behindQuests, meet = meet,
    split = split, held = held,
  }
end

-- The "Good to know" panel: GearQuest hunts (is their quest on the route?), the dungeon
-- for your level, talent points with AllClassPlan's plan.
local function addonPanel(sync, routed)
  local db = StigfinnarenDB
  if not db.addonPanel then return nil end
  local IN = SF.Insights
  -- where each quest is: next few steps, further on the route, or skipped (and why)
  local next, onRoute, skipped = {}, {}, {}
  local function mark(t, s, v)
    for _, q in ipairs(s and (s.todoQuests or s.quests) or {}) do if t[q.id] == nil then t[q.id] = v or true end end
  end
  mark(next, routed.current)
  for _, s in ipairs(routed.upcoming or {}) do mark(next, s) end
  for _, s in ipairs(sync.queue or {}) do mark(onRoute, s) end
  for _, sk in ipairs(sync.skipped or {}) do
    if sk.quest and skipped[sk.quest.id] == nil then skipped[sk.quest.id] = sk.reason or "skipped" end
  end
  local hunts = {}
  for _, h in ipairs(IN.OpenHunts()) do
    local where
    if h.quest then
      where = next[h.quest] and "next" or onRoute[h.quest] and "route"
           or (G.IsCompleted(h.quest) and "quest already done")
           or (skipped[h.quest] and ("skipped: " .. skipped[h.quest])) or nil
    end
    hunts[#hunts + 1] = { name = h.name, item = h.item, slot = h.slot, quest = h.quest, where = where }
  end
  local talents = db.talents and IN.Talents() or nil
  -- the dungeon you focus on: how far you are with its quests (Attune's pick-ups)
  local focus
  if StigfinnarenChar.focus then
    local key = IN.Key(StigfinnarenChar.focus)
    focus = { name = StigfinnarenChar.focus }
    for _, d in ipairs(IN.Attune()) do
      if d.key == key then
        focus.total = #d.quests
        focus.status = IN.QuestStatus(d.quests, function(id) return G.IsCompleted(id) end,
                                      function(id) return G.LogQuest(id) ~= nil end)
      end
    end
    local ids = focusQuests() or {}
    local n = 0
    for _, s in ipairs(sync.queue or {}) do
      for _, q in ipairs(s.todoQuests or {}) do if ids[q.id] then n = n + 1 break end end
    end
    focus.steps = n
  end
  -- the focus has its own section now (see focusList); the panel only offers the dungeon
  return IN.Panel({ hunts = hunts, dungeon = (not StigfinnarenChar.focus) and chores.dungeonInfo or nil, talents = talents })
end

-- The Focus section: every quest of the dungeon you focus on, what's next for it and where.
local lastFocusRows = {}
local function focusList(sync, start)
  lastFocusRows = {}
  local ids = focusQuests()
  if not ids then return nil end
  local player = sync and sync.player
  local of = SF.Insights.QuestDungeon()
  local rows, done = {}, 0
  for id in pairs(ids) do
    if SF.Search.ForYou(id, player, G) then
      local r = { id = id, name = G.QuestName(id, G.Questie(id, "name")) or ("Quest " .. id) }
      local lq = G.LogQuest(id)
      if G.IsCompleted(id) then
        r.done, r.action = true, "Done"
        done = done + 1
      else
        local kind = (not lq and "QA") or (lq.complete and "QT") or "QC"
        r.action = kind == "QA" and "Take" or kind == "QC" and "Do" or "Hand in"
        r.point = start and locate({ kind = kind == "QA" and "accept" or kind == "QC" and "do" or "turnin",
                                     quests = { { id = id, kind = kind } } }, start) or nil
        r.dist = r.point and G.Distance(start, r.point) or nil
        if r.dist then r.dist = math.max(0, r.dist - (r.point.radius or 0)) end
        if not r.point then
          local dz = G.QuestDungeonZone(id)
          local where = (dz and G.AreaName(dz)) or of[id]
          r.where = where and ("inside " .. where) or "no place on the map"
        end
        if kind == "QA" and G.MissingPre(id) then
          local miss = G.MissingPre(id)
          local p = (miss.all and miss.all[1]) or (miss.any and miss.any[1])
          r.needs = p and (G.QuestName(p, G.Questie(p, "name")) or ("quest " .. p))
        end
      end
      rows[#rows + 1] = r
      lastFocusRows["focus:" .. id] = r
    end
  end
  -- what you can do now, nearest first; waiting on another quest next; done last
  local function rank(r) return r.done and 3 or (r.needs and 2) or 1 end
  table.sort(rows, function(a, b)
    if rank(a) ~= rank(b) then return rank(a) < rank(b) end
    if (a.dist or 1e9) ~= (b.dist or 1e9) then return (a.dist or 1e9) < (b.dist or 1e9) end
    return a.id < b.id
  end)
  return { name = StigfinnarenChar.focus, done = done, total = #rows, rows = rows, route = SF.FocusRoute() }
end
UI.onFocusRoute = function(which) SF.SetFocusRoute(which) end
UI.onFocusStop = function() SF.SetFocus(nil) end
UI.onFocusRow = function(id)
  local r = lastFocusRows["focus:" .. id]
  local M = SF.Map
  if not (r and r.point and M) then return end
  if M.goal and M.goal.id == "focus:" .. id then M.SetGoal(nil)
  else
    M.SetGoal("focus:" .. id, r.point, r.action .. ": " .. r.name)
    SF.Print("Arrow: " .. r.action .. ": " .. r.name .. ". Click it again for the route.")
  end
  UI.goalId = M.goal and M.goal.id
  UI.Render()
end

-- a click on a line in the addons panel
UI.onAddonLine = function(line)
  if line.id == "dungeon" and chores.dungeonInfo then
    SF.SetFocus(chores.dungeonInfo.name)
  elseif line.id == "focus" then
    SF.SetFocus(nil)
  elseif line.tip and line.tip[#line.tip] then
    SF.Print(line.tip[#line.tip])
  end
end

-- the story box's quests can be the arrow's goal; a zone's last chapter done is worth a word
local lastStoryRows, storyOpen, storyAsks = {}, {}, false
local function storyData(player, start)
  lastStoryRows = {}
  local d = storyNow(player, start)
  -- nothing on the route because you haven't chosen the next zone: say so
  if SF.Story.Asks(d) then
    storyAsks = true
    UI.emptyTitle, UI.emptyText = "Where to next?", "Choose a zone in the gold box above."
  elseif storyAsks then
    storyAsks = false
    UI.emptyTitle, UI.emptyText = nil, nil
  end
  if not d or StigfinnarenDB.compact then return nil end
  local t = d.told
  if t.now then
    for _, q in ipairs(t.now.steps) do
      if q.state ~= "done" and q.state ~= "later" then lastStoryRows["story:" .. q.id] = true end
    end
  end
  if d.onward and d.onward.quest then lastStoryRows["story:" .. d.onward.quest.id] = true end
  if t.done and storyOpen[d.map] then
    local on = d.choose and " Choose your next zone." or d.onward and (" On to " .. d.onward.name .. ".") or ""
    UIErrorsFrame:AddMessage("The story of " .. (d.zone or "this zone") .. " is told." .. on, SF.color.gold[1], SF.color.gold[2], SF.color.gold[3])
    SF.Print("The story of " .. (d.zone or "this zone") .. " is told." .. on)
    UI.Flash()
  end
  if #t.chapters > 0 then storyOpen[d.map] = not t.done or nil end
  return d
end
SF.Story.onPick = function(key)
  local d = SF.Story.shown
  if not d then return end
  StigfinnarenChar.storyPick = StigfinnarenChar.storyPick or {}
  StigfinnarenChar.storyPick[d.map] = key
  SF.Replan()
end
-- the zone you want to go to next; the same again: choose anew
SF.Story.onZone = function(zone)
  local d = SF.Story.shown
  if not d then return end
  local t = StigfinnarenChar.storyNext or {}
  StigfinnarenChar.storyNext = t
  t[d.map] = t[d.map] ~= zone and zone or nil
  SF.Replan()
end
-- a click on a quest in it: the arrow shows the way; again goes back to the route
SF.Story.onGo = function(id)
  local M, start = SF.Map, playerPoint()
  if not (M and start) then return end
  local key = "story:" .. id
  if M.goal and M.goal.id == key then
    M.SetGoal(nil)
  else
    local lq = G.LogQuest(id)
    local kind = (not lq and "QA") or (lq.complete and "QT") or "QC"
    local p = locate({ kind = kind == "QA" and "accept" or kind == "QC" and "do" or "turnin",
                       quests = { { id = id, kind = kind } } }, start)
    local what = (kind == "QA" and "Take: " or kind == "QC" and "Do: " or "Hand in: ") .. (G.QuestName(id, G.Questie(id, "name")) or "?")
    if not p then SF.Print(what .. " has no place on the map.") return end
    M.SetGoal(key, p, what)
    SF.Print("Arrow: " .. what .. ". Click it again for the route.")
  end
  UI.goalId = M.goal and M.goal.id
  SF.Story.Paint()
  UI.Render()
end

-- Draw the window from the last sync + a fresh route.
local function draw()
  local sync = SF.sync
  if not sync then return end
  local routed = plan(sync)

  -- the window shows the routed order
  local view = {}
  for k, v in pairs(sync) do view[k] = v end
  view.current, view.upcoming = routed.current, routed.upcoming
  -- "steps left": of the TUG part, or in Zone mode of the whole route
  if StigfinnarenDB.zoneMode then view.leftInGuide = routed.left end

  local rate = xpRate()
  local p = sync.player
  local useRate = rate or routed.routeRate
  local eta = useRate and math.max(1, math.floor((p.xpMax - p.xp) / useRate * 60 + 0.5)) or nil

  -- ahead of / behind TUG: not in Zone mode (you don't follow TUG there); that also hides
  -- the "behind TUG: grind" card
  local ahead
  if sync.current and sync.guide and not StigfinnarenDB.zoneMode then
    local g, idx = SF.AheadFrom(sync)
    ahead = SF.XP.Ahead(p, g, idx)
  end
  lastAhead = ahead

  UI.laterList = laterList()
  lastBehind = routed.behind
  if routed.split then
    local s = routed.split
    if s.iAhead then
      local t = {}
      for _, b in ipairs(s.behind) do t[#t + 1] = b.name end
      UI.statusText = GP.myWait and ("waiting for " .. table.concat(t, ", ")) or "ahead of the group"
    else
      UI.statusText = s.ahead .. " is ahead"
    end
  elseif routed.members then
    if routed.catchup then
      UI.statusText = (routed.catchup == G.MyName()) and "helping you catch up" or ("helping " .. routed.catchup .. " catch up")
    else
      local leads
      for _, m in ipairs(routed.members) do if m.planner then leads = m.name end end
      UI.statusText = routed.iPlan and "you lead the route" or ("following " .. (leads or "the group"))
    end
  elseif StigfinnarenDB.solo and G.InRealParty() then
    UI.statusText = "on your own"
  else
    UI.statusText = routed.switched and "new path" or "following you"
  end
  local sugg = suggestions(p, routed)
  lastSugg = {}
  for _, c in ipairs(sugg) do if c.id then lastSugg[c.id] = c end end
  -- a "Go" whose card is gone (done, dismissed) stops
  local focus = focusList(sync, routed.start)
  local goal = SF.Map and SF.Map.goal
  local story = storyData(p, routed.start)
  if goal and not lastSugg[goal.id] and not lastFocusRows[goal.id] and not lastStoryRows[goal.id] then SF.Map.SetGoal(nil) end
  UI.goalId = SF.Map and SF.Map.goal and SF.Map.goal.id
  SF.Try("story", SF.Story.Show, story)
  UI.Update(view, {
    focus = focus,
    rate = rate, routeRate = (not rate) and routed.routeRate or nil, eta = eta,
    info = routed.info, projected = routed.projected, ahead = ahead,
    suggestions = sugg, members = routed.members,
    addons = addonPanel(sync, routed),
  })

  -- quiet confirmation in the middle of the screen when a step gets done
  local cur = routed.current
  if lastCurrentKey and (not cur or cur.key ~= lastCurrentKey) then
    for _, g in ipairs(sync.guides) do
      for _, step in ipairs(g.steps) do
        if step.key == lastCurrentKey and step.status == "done" then
          session.steps = session.steps + 1
          UIErrorsFrame:AddMessage("Done: " .. SF.Sync.Label(step, G), SF.color.gold[1], SF.color.gold[2], SF.color.gold[3])
          if StigfinnarenDB.sound then
            PlaySound(SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_COMPLETE or 878, "Master")
          end
          UI.Flash()
        end
      end
    end
  end
  lastCurrentKey = cur and cur.key
  SF.doneCount = math.max(SF.doneCount, countDone(sync))
  SF.result = view

  -- what the auto-accept may take, and the quest item / target buttons
  SF.Auto.SetPlan(sync, lastJoin, inGuide)
  SF.Buttons.Update(routed.current, routed.upcoming)
  SF.Chores.Track(routed.current, routed.upcoming)
end

local function refresh()
  if not SF.ready then return end
  G.ScanLog()
  G.ReadLogXP()
  learnPace()
  SF.sync = syncWithSpeed()
  publish(SF.sync)
  draw()

  if not announced then
    announced = true
    local r = SF.sync
    local where = r.guide and r.guide.name or "the end of the guide"
    SF.Print(string.format("Synced with your character: %d of %d steps already done. You are in %s.",
      r.doneSteps, r.totalSteps, SF.Colorize(where, SF.color.text)))
  end
end

function SF.Refresh() SF.Try("Refresh", refresh) end

-- Only the route (you moved, or a group member sent news).
function SF.Replan()
  if SF.ready and SF.sync then SF.Try("Replan", draw) end
end

local function queueRefresh() SF.Debounce("refresh", 0.3, SF.Refresh) end
local function queueReplan() SF.Debounce("replan", 0.5, SF.Replan) end

-- "Later", "Do now", hiding a suggestion, sharing a quest
-- "Done" on a step without a quest (fly, hearth, walk here, a note): you say it's done
UI.onDone = function(step)
  if not (step and step.key) then return end
  StigfinnarenChar.sticky[step.key] = true
  SF.Refresh()
end

UI.onLater = function(step)
  if SF.debug then SF.Print("Later: " .. #(step.todoQuests or {}) .. " quests") end
  -- on the focus tab: Later takes the quest out of the focus (TUG keeps it)
  local fids = SF.FocusRoute() == "focus" and focusQuests()
  if fids then
    local out = {}
    for _, q in ipairs(step.todoQuests or {}) do if fids[q.id] then out[#out + 1] = q.id end end
    if #out > 0 then
      StigfinnarenChar.focusSkip = StigfinnarenChar.focusSkip or {}
      local names = {}
      for _, id in ipairs(out) do
        StigfinnarenChar.focusSkip[id] = true
        names[#names + 1] = G.QuestName(id, G.Questie(id, "name")) or ("quest " .. id)
      end
      focusCache = nil
      local fq = StigfinnarenChar.focusQuest
      if fq and StigfinnarenChar.focusSkip[fq] then return SF.SetFocus(nil) end
      SF.Print(table.concat(names, ", ") .. ": out of the focus (still in TUG). Focus again to get it back.")
      return SF.Refresh()
    end
  end
  if step.added and not step.fromLog then
    -- a quest you added: Later takes it out of the route again
    for _, q in ipairs(step.todoQuests or {}) do StigfinnarenChar.added[q.id] = nil end
    return SF.Refresh()
  end
  local grouped = inParty()
  for _, q in ipairs(step.todoQuests or {}) do
    StigfinnarenChar.later[q.id] = true
    if grouped then notNow[q.id] = true end
  end
  SF.Refresh()
end
-- What the second Later choice does for this step (the first is always "Skip N steps"):
-- "focus" out of the focus, "added" out of your route, "session" not with this group today,
-- "group" saved until you play in a group
UI.laterKind = function(step)
  local fids = SF.FocusRoute() == "focus" and focusQuests()
  if fids then
    for _, q in ipairs(step.todoQuests or {}) do if fids[q.id] then return "focus" end end
  end
  if step.added and not step.fromLog then return "added" end
  return inParty() and "session" or "group"
end
-- Later -> "Skip for now": when is it good to do this quest after all? When the route comes
-- back near it (at least SF.COMEBACK_GAP steps on, within SF.COMEBACK_YD of it): it returns
-- right before that step. Else at the end of the TUG part it's in. Returns
-- { key = the step it waits for, label, steps, why = "near" | "part", part }, or nil.
SF.COMEBACK_YD = 200
SF.COMEBACK_GAP = 3
function SF.Comeback(step)
  local route = lastRoute or {}
  local mine = {}
  for _, q in ipairs(step.todoQuests or {}) do mine[q.id] = true end
  local function own(s)
    for _, q in ipairs(s.todoQuests or s.quests or {}) do if mine[q.id] then return true end end
    return false
  end
  local idx = 0
  for i, s in ipairs(route) do if s == step then idx = i end end
  local p = lastStart and locate(step, lastStart)
  local count, prev, lastOfPart, lastCount = 0, nil, nil, 0
  for i = idx + 1, #route do
    local s = route[i]
    if not own(s) then
      count = count + 1
      if count > SF.COMEBACK_GAP and p and prev then
        local sp = locate(s, lastStart)
        local d = sp and G.Distance(p, sp)
        if d and d <= SF.COMEBACK_YD then
          return { key = prev.key, label = SF.Sync.Label(prev, G), steps = count - 1, why = "near" }
        end
      end
      if s.guide == step.guide then lastOfPart, lastCount = s, count end
      prev = s
    end
  end
  if lastOfPart and lastCount > SF.COMEBACK_GAP then
    return { key = lastOfPart.key, label = SF.Sync.Label(lastOfPart, G), steps = lastCount, why = "part",
             part = step.guide and step.guide.name }
  end
  return nil
end
UI.laterComeback = SF.Comeback

-- "Already done": you did it, but the game doesn't report the quest as done
UI.onAlreadyDone = function(step)
  local names, seen = {}, {}
  for _, q in ipairs(step.quests or {}) do
    if not seen[q.id] then
      seen[q.id] = true
      StigfinnarenChar.doneByHand[q.id] = true
      names[#names + 1] = G.QuestName(q.id, q.name)
    end
  end
  if #names == 0 then return end
  SF.Print(table.concat(names, ", ") .. ": counted as done. /sf undone puts every quest you marked back.")
  SF.Refresh()
end

-- "Skip for now": the quest leaves the route until the step it waits for is done
-- (or, with no such step, until you've done n more steps)
UI.onPostpone = function(step, n, after, afterKey)
  local names = {}
  for _, q in ipairs(step.todoQuests or {}) do
    StigfinnarenChar.postpone[q.id] = { after = afterKey, at = SF.doneCount + n }
    names[#names + 1] = G.QuestName(q.id, q.name)
  end
  SF.Print(table.concat(names, ", ") .. ": back " .. (after and ("after " .. after) or string.format("in %d steps", n))
    .. ". It's under Later at the bottom until then.")
  SF.Refresh()
end

-- focus the route on one dungeon's quests, or on one quest (questId) and the ones before it (nil = off)
function SF.SetFocus(name, questId, note)
  StigfinnarenChar.focus = name
  StigfinnarenChar.focusQuest = name and questId or nil
  focusCache = nil
  decided, decidedFor = {}, nil
  StigfinnarenChar.focusRoute = nil   -- a new focus starts on its own route
  StigfinnarenChar.focusSkip = nil    -- and with all its quests
  SF.Print(name and ("Focus: " .. name .. (note or "") .. ". The route is its quests now; switch between it and TUG in the window. /sf focus off to stop.")
                 or "No focus: the route follows TUG again.")
  SF.Refresh()
end
function SF.FocusQuest(id)
  local name = G.QuestName(id, G.Questie(id, "name")) or ("Quest " .. id)
  if G.IsCompleted(id) then SF.Print(name .. " is done already.") return false end
  local _, n = SF.FocusChain(id, G)
  SF.SetFocus(name, id, n > 1 and string.format(" (and the %d %s before it)", n - 1, n == 2 and "quest" or "quests") or nil)
  return true
end

-- pick the TUG part the route starts from (nil = automatic: TUG's order)
function SF.PickGuide(name, fromGroup)
  -- in a group the part is the group's: the route is shared, so everyone starts there
  if not fromGroup and inParty() then GP.Send("G", name or "-", true) end
  StigfinnarenChar.guideFrom = name
  -- back to automatic: the part you're on now is fine, ask again at the next one
  if not name then StigfinnarenChar.partOk = nil end
  SF.Print(name and ("Route starts at " .. name .. ". Click the guide line again for automatic.")
                 or "Route follows TUG's order again.")
  SF.Refresh()
  -- nothing left for you in that part (all done or skipped): say where the route starts instead
  local r = SF.sync
  local g = r and r.guide
  if name and g and g.name ~= name then
    local pi, gi
    for i, x in ipairs(r.guides or {}) do
      if x.name == name then pi = i end
      if x == g then gi = i end
    end
    if pi and gi and gi > pi then
      SF.Print(name .. " has nothing left for you (done or skipped). The route goes on in " .. g.name .. ".")
    end
  end
end
UI.onPickGuide = SF.PickGuide
-- the mode row in the guide menu: TUG mode <-> Zone mode
UI.onMode = function()
  SF.SetOption("zoneMode", not StigfinnarenDB.zoneMode)
  SF.Print(StigfinnarenDB.zoneMode and "Zone mode: pick up what you like; the route does your quest log in the fastest order."
                                   or "TUG mode: TUG's own order.")
end
UI.onResize = function() SF.Replan() end
-- "Go" on a suggestion: the arrow shows the way there; again (or arriving) goes back to the route
UI.onGo = function(id)
  local c = lastSugg[id]
  local M = SF.Map
  if not (M and c and c.point) then return end
  if M.goal and M.goal.id == id then
    M.SetGoal(nil)
  else
    M.SetGoal(id, c.point, c.goLabel or c.title)
    SF.Print("Arrow: " .. (c.goLabel or c.title or "there") .. ". Press Go again for the route.")
  end
  UI.goalId = M.goal and M.goal.id
  UI.Render()
end
if SF.Map then SF.Map.onGoalReached = function() UI.goalId = nil; SF.Replan() end end
-- "Add" on a class quest: its steps join your route, wherever they fit best
UI.onAdd = function(id)
  local c = lastSugg[id]
  local qid = c and c.addQuest
  if not qid then return end
  StigfinnarenChar.added[qid] = true
  SF.Print((G.QuestName(qid) or "The quest") .. " is in your route now. Later on its step takes it out again.")
  if SF.Map and SF.Map.goal and SF.Map.goal.id == id then SF.Map.SetGoal(nil) end
  SF.Replan()
end

-- Add any quest (and the ones you have to do before it) to your route: the search box (the
-- magnifier in the title) and /sf add <name or id>.
function SF.AddQuest(id)
  local name = G.QuestName(id) or G.Questie(id, "name") or ("quest " .. id)
  if G.IsCompleted(id) then SF.Print(name .. " is done already.") return false end
  local known = routeQuestIds(SF.sync)
  if known[id] then SF.Print(name .. " is on your route already (it's in TUG).") return false end
  local chain = SF.Search.Chain(id, G)
  local before = 0
  for _, q in ipairs(chain) do
    if not known[q] then StigfinnarenChar.added[q] = true; if q ~= id then before = before + 1 end end
  end
  SF.Print(name .. " is in your route now" .. (before > 0 and string.format(" (and the %d %s before it)", before,
    before == 1 and "quest" or "quests") or "") .. ". Later on its step takes it out again.")
  SF.Replan()
  return true
end
-- matches for the search box, with where each one stands
function SF.SearchQuests(text)
  local res = SF.Search.Find(text, G, { player = SF.sync and SF.sync.player })
  local known = routeQuestIds(SF.sync)
  local of = SF.Insights.QuestDungeon()
  for _, r in ipairs(res) do
    r.note = (G.IsCompleted(r.id) and "done") or (StigfinnarenChar.added[r.id] and "added")
          or (known[r.id] and "on your route") or (G.LogQuest(r.id) and "in your log") or nil
    local dz = G.QuestDungeonZone(r.id)
    r.dungeon = (dz and G.AreaName(dz)) or of[r.id]
  end
  return res
end
UI.onSearch = SF.SearchQuests
UI.onSearchPick = function(id) return SF.AddQuest(id) end
UI.onSearchFocus = function(id) return SF.FocusQuest(id) end

UI.onBringBack = function(id)
  StigfinnarenChar.later[id] = nil
  StigfinnarenChar.postpone[id] = nil
  notNow[id] = nil
  SF.Refresh()
end
UI.onDismiss = function(id)
  if SF.debug then SF.Print("Later on card " .. tostring(id)) end
  if id == "meet" then
    meetSnoozed = GetTime() + MEET_SNOOZE
  elseif id == "fp" then
    if chores.fp then StigfinnarenChar.fpIgnore[chores.fp.id] = true end
  elseif id == "hearth" then
    hearthSnoozed = GetTime() + HEARTH_SNOOZE
  elseif id == "trainer" then
    StigfinnarenChar.trainerDismissed = UnitLevel("player")
  elseif id == "supplies" then
    SF.Chores.lowSnoozed = true
  elseif id == "wait" then
    waitSnoozed = GetTime() + WAIT_SNOOZE
  elseif id == "split" then
    splitSnoozed = GetTime() + SPLIT_SNOOZE
  elseif id == "dungeon" then
    local lvl = UnitLevel("player")
    local ign = StigfinnarenChar.dungeonIgnore
    ign[lvl] = ign[lvl] or {}
    if chores.dungeon then ign[lvl][chores.dungeon.name] = true end
  elseif id == "talents" then
    StigfinnarenChar.talentsDismissed = UnitLevel("player")
  elseif id == "rest" then
    restDismissed = true
  elseif id == "grind" then
    grindDismissedLevel = UnitLevel("player")
  else
    StigfinnarenChar.dismissedClass[id] = true
  end
  SF.Replan()
end
UI.onAnswer = function(id, yes)
  if id == "partnext" then
    if pendingPart then StigfinnarenChar.partOk = pendingPart end
    if not yes and UI.ToggleGuideMenu then UI.ToggleGuideMenu() end
    return SF.Refresh()
  end
  if id == "dungeonrun" then
    if pendingRun then
      StigfinnarenChar.dungeonRuns[pendingRun.zone] = yes and true or false
      SF.Print(yes and (pendingRun.name .. ": its quests are in the route. /sf class asks again.")
                   or (pendingRun.name .. ": the route goes around it. /sf class asks again."))
    end
    return SF.Refresh()
  end
  if id == "abandon" then
    if yes then SF.Chores.AbandonQuests(chores.abandon or {})
    else for _, q in ipairs(chores.abandon or {}) do StigfinnarenChar.keepQuests[q.id] = true end end
    return SF.Refresh()
  elseif id == "items" then
    if yes then SF.Chores.DeleteItems(chores.items or {})
    else for _, it in ipairs(chores.items or {}) do StigfinnarenChar.keepItems[it.id] = true end end
    SF.Chores.dirty = true
    return SF.Replan()
  end
  if id == "upgrade" then
    local u = lastUpgrade
    if u and yes then
      if InCombatLockdown and InCombatLockdown() then
        SF.Print("Not in combat - equip it after the fight.")
        return
      end
      EquipItemByName(u.link, u.inv)
      SF.Print("Equipped " .. (u.link or "the upgrade") .. ".")
    elseif u then
      StigfinnarenChar.upgradeIgnore[u.id] = true
      SF.Print("Not suggesting " .. (u.link or "it") .. " again. /sf upgrades turns these cards off.")
    end
    SF.Insights.upgradesDirty = true
    return SF.Replan()
  end
  if id == "splitwait" then
    if GP.myWait and yes then
      splitSnoozed = GetTime() + SPLIT_SNOOZE  -- keep waiting, and stop asking for a while
    else
      GP.myWait = yes and true or false
    end
    GP.Send("W", GP.myWait and "1" or "0", true)
    SF.Print(GP.myWait and "Waiting: the quests the others still need wait for them. /sf hold to stop."
                       or "Going on alone. /sf hold to wait for the group again.")
    return SF.Replan()
  end
  if id ~= "catchup" or not lastBehind then return end
  GP.Choose(lastBehind, yes, G.MyName())
  GP.Send("C", GP.EncodeChoice(), true)
  SF.Print(yes and ("The route helps " .. lastBehind .. " catch up. Change with /sf catchup.")
              or "Playing as usual: the route follows the highest level's part. Change with /sf catchup.")
  SF.Replan()
end
-- Why a quest is (or isn't) on the route, as lines: /sf quest and the "?" part of the tooltips.
-- full = also the quest's steps in each TUG part.
function SF.QuestInfo(id, full)
  local out = {}
  local inLog = G.LogQuest(id)
  out[#out + 1] = string.format("%s (%d): in your log %s, done %s, level %s%s", G.QuestName(id) or "?", id,
    inLog and "yes" or "no", G.IsCompleted(id) and "yes" or "no", tostring(G.QuestLevel(id) or "?"),
    G.RequiredLevel(id) and (", needs level " .. G.RequiredLevel(id)) or "")
  local miss = G.MissingPre(id)
  if miss then
    local names = {}
    for _, p in ipairs(miss.any or {}) do names[#names + 1] = G.QuestName(p) .. " (" .. p .. ")" end
    for _, p in ipairs(miss.all or {}) do names[#names + 1] = G.QuestName(p) .. " (" .. p .. ")" end
    out[#out + 1] = "Needs first: " .. table.concat(names, (miss.any and not miss.all) and " or " or ", ")
  end
  if not inLog and not G.IsCompleted(id) then
    local doable, why = G.QuestieDoable(id), G.QuestieWhy(id)
    out[#out + 1] = "Questie: " .. (doable == nil and "can't tell" or (doable and "you can take it" or "not offered to you"))
      .. ((why and doable == false) and (" - " .. why) or "")
  end
  if full then
    local shown = 0
    for _, gd in ipairs(SF.sync and SF.sync.guides or {}) do
      for _, st in ipairs(gd.steps or {}) do
        for _, q in ipairs(st.quests or {}) do
          if q.id == id and shown < 4 then
            shown = shown + 1
            out[#out + 1] = string.format("%s: %s%s in %s", q.kind, st.status or "?",
              (q.reason or st.reason) and (" (" .. (q.reason or st.reason) .. ")") or "", gd.name)
          end
        end
      end
    end
  end
  return out
end
UI.questInfo = function(id) return SF.QuestInfo(id, false) end
-- a click on the Now card: the map at the step, and the quest log at the quest
UI.onOpenStep = function(step)
  local inf = UI.extra and UI.extra.info and UI.extra.info[step]
  local q = step.todoQuests and step.todoQuests[1]
  local _, why = G.OpenQuest(q and q.id, inf and inf.point)
  if why == "combat" then SF.Print("Can't open the map in combat.")
  elseif why == "gamepad" then SF.Print("Opening the map from Stigfinnaren is off in controller mode.") end
end

UI.onShare = function(id)
  if G.ShareQuest(id) then SF.Print("Sharing " .. G.QuestName(id) .. " with the group.") end
end

-- One place that changes a setting: /sf commands, the options page and the minimap icon.
function SF.SetOption(key, value)
  local db = StigfinnarenDB
  value = value and true or false
  if key == "shown" then
    if (not db.hidden) ~= value and UI.frame then UI.Toggle() end
  elseif key == "compact" then
    UI.SetCompact(value)
  elseif key == "minimap" then
    SF.MinimapIcon.SetShown(value)
  else
    db[key] = value
  end
  if key == "arrow" then SF.Map.Refresh() end
  if key == "solo" then
    -- leave or join the group's shared route
    GP.Prune(G.PartyNames(), G.MyName())
    if inParty() then GP.ForgetSent(); GP.Send("H", "", true) end
    SF.Refresh()
    if SF.Options.Refresh then SF.Options.Refresh() end
    return
  end
  SF.Replan()
  if SF.Options.Refresh then SF.Options.Refresh() end
end

-- key bindings (Bindings.xml)
function SF.ToggleWindow()
  if not UI.frame then return end
  SF.SetOption("shown", StigfinnarenDB.hidden and true or false)
end
function SF.LaterNow()
  local step = UI.nowStep
  if step and step.todoQuests and #step.todoQuests > 0 then UI.onLater(step) end
end

-- Quest clock: playing = not afk, not flying, and moved or made progress lately.
local function clockTick(here)
  local now = GetTime()
  if here and lastActivePos then
    local d = G.Distance(here, lastActivePos)
    if d == nil or d > 3 then lastActiveAt, lastActivePos = now, here end
  elseif here then
    lastActiveAt, lastActivePos = now, here
  end
  local active = lastActiveAt ~= nil and now - lastActiveAt <= SF.Clock.IDLE
    and not (UnitIsAFK and UnitIsAFK("player"))
    and not (UnitOnTaxi and UnitOnTaxi("player"))
  SF.Clock.Tick(StigfinnarenChar.clock, SF.result and SF.result.current, active, 1)
end

-- Once a second: arrived at a "walk here" step? Moved far enough to re-plan?
local ticks = 0
local wasOnTaxi = false
local function tick()
  ticks = ticks + 1
  learnCrossing()
  learnTrail()
  local step = SF.result and SF.result.current
  if step and step.kind == "goto" and step.loc then
    local arrived = false
    local zone, x, y = G.Position()
    if zone and zone == step.loc.zone then
      local dx, dy = x - step.loc.x, y - step.loc.y
      arrived = dx * dx + dy * dy <= 1.5 * 1.5
    end
    local inf = UI.extra and UI.extra.info and UI.extra.info[step]
    if not arrived and inf and inf.point then
      local here = playerPoint()
      local d = here and G.Distance(here, inf.point)
      arrived = d ~= nil and d <= 15
    end
    if arrived then
      StigfinnarenChar.sticky[step.key] = true
      SF.Refresh()
      return
    end
  end

  -- "Fly to X": done once you land, or when you're in X already
  local onTaxi = UnitOnTaxi and UnitOnTaxi("player") or false
  local landed = wasOnTaxi and not onTaxi
  wasOnTaxi = onTaxi
  if step and step.kind == "fly" and not onTaxi then
    local zone = G.Position()
    local sub = GetMinimapZoneText and GetMinimapZoneText() or nil
    if landed or SF.Chores.FlyArrived(step.fly, zone, sub) then
      StigfinnarenChar.sticky[step.key] = true
      SF.Refresh()
      return
    end
  end

  -- "Set hearth" when your hearthstone is already there, "Get the flight path" when you know it
  if step and (step.kind == "sethearth" or step.kind == "fp") then
    local done = SF.Chores.HearthSet(step, StigfinnarenChar.bind)
    if step.kind == "fp" then
      local inf = UI.extra and UI.extra.info and UI.extra.info[step]
      done = inf and inf.point and SF.Chores.KnownNear(inf.point, SF.Chores.Known(), G.Distance)
    end
    if done then
      StigfinnarenChar.sticky[step.key] = true
      SF.Refresh()
      return
    end
  end

  -- position to the group every 3 s (only sent when it changed)
  if ticks % 3 == 0 and SF.sync and inParty() then
    GP.Send("S", GP.EncodeState(SF.sync.player, playerPoint(), zoneName(), partLeft(SF.sync)))
  end

  local here = playerPoint()
  clockTick(here)
  if here and lastPlanPos then
    local d = G.Distance(here, lastPlanPos)
    if d == nil or d >= REPLAN_YARDS then SF.Replan() end
  elseif (here == nil) ~= (lastPlanPos == nil) then
    SF.Replan()
  end
end

-- Guidelime's own window would show the same guide twice; hide it.
local function hideGuidelime()
  if not StigfinnarenDB.hideGuidelime then return end
  if GuidelimeDataChar and GuidelimeDataChar.mainFrameShowing and Guidelime.toggleMainFrame then
    pcall(Guidelime.toggleMainFrame)
  end
end

-- party changed: drop people who left, say hello to new ones
local soloHinted = false
local function rosterChanged()
  GP.Prune(G.PartyNames(), G.MyName())
  if inParty() and not soloHinted then
    soloHinted = true
    SF.Print("In a group: you share one route with the others who have Stigfinnaren. Only grouped "
      .. "for fun? /sf solo levels on your own.")
  end
  if inParty() then
    GP.ForgetSent()
    GP.Send("H", "", true)
  end
  queueRefresh()
end

-- Startup -----------------------------------------------------------------
SF.On("PLAYER_LOGIN", function()
  StigfinnarenDB = defaults(StigfinnarenDB or {}, DB_DEFAULTS)
  StigfinnarenChar = defaults(StigfinnarenChar or {}, CHAR_DEFAULTS)
  G.doneByHand = StigfinnarenChar.doneByHand

  for _, raw in ipairs(SF.raw) do
    local ok, guide = pcall(SF.Parser.ParseGuide, raw.text, raw.order)
    if ok and guide and guide.minLevel then SF.guides[#SF.guides + 1] = guide end
  end
  buildIndexes()

  UI.Create()
  SF.Map.CreateArrow()
  SF.Buttons.Create()
  SF.Options.Create()
  SF.Addons.Create()
  -- first time with Stigfinnaren: the setup guide (after the window and guides are ready)
  if SF.Setup.ShouldShow(StigfinnarenDB) then
    C_Timer.After(2, function() SF.Try("setup", SF.Setup.Open) end)
  end
  SF.MinimapIcon.Create()
  if not SF.captureReady or #SF.guides == 0 then
    UI.emptyTitle = "No TUG guide found"
    UI.emptyText = "Check that Guidelime and GuideLime_TUGs_Forever are enabled."
    if SF.tugLoadedTooEarly then UI.emptyText = "TUG loaded before Stigfinnaren. The folder must be named !Stigfinnaren." end
  end

  if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    C_ChatInfo.RegisterAddonMessagePrefix(GP.PREFIX)
  elseif RegisterAddonMessagePrefix then
    RegisterAddonMessagePrefix(GP.PREFIX)
  end

  G.LoadCompleted()
  trackXP()
  session.start, session.level = GetTime(), UnitLevel("player")
  StigfinnarenChar.trainedLevel = StigfinnarenChar.trainedLevel or UnitLevel("player")
  local last = StigfinnarenChar.lastSession
  if last and StigfinnarenDB.session and (last.secs or 0) >= 60 then
    SF.Print("Last session: " .. SF.Chores.SessionText(last) .. ".")
  end
  SF.ready = true

  -- Questie fills its database a few seconds after login; sync again then.
  -- (the very first login after a Questie update can take longer, hence 30 s too)
  local function questieReady() SF.Try("Questie", function()
    G.ClearQuestieCache()
    SF.Locate.Clear()
    detourCache, grindCache, decided, decidedFor = {}, nil, {}, nil
    SF.Refresh()
    SF.ClassQuests.Scan(G, G.Player(), SF.Replan)
    SF.NextZone.Scan(G, SF.Replan)
    SF.Story.Scan(G, SF.Replan)
    local ids = G.AllNpcIds()
    if ids then
      SF.Grind.Scan({
        ids = ids, get = G.NpcRaw, faction = UnitFactionGroup("player"), perTick = 500,
        after = function(fn) C_Timer.After(0.02, function() SF.Try("Grind", fn) end) end,
        done = SF.Replan,
      })
      SF.Danger.Scan({
        ids = ids, get = G.NpcRaw, faction = UnitFactionGroup("player"), perTick = 500,
        after = function(fn) C_Timer.After(0.02, function() SF.Try("Danger", fn) end) end,
        done = SF.Replan,
      })
      SF.Chores.ScanFlightMasters({
        ids = ids, get = G.NpcRaw, faction = UnitFactionGroup("player"), perTick = 500,
        after = function(fn) C_Timer.After(0.02, function() SF.Try("FlightMasters", fn) end) end,
        done = SF.Replan,
      })
    end
    SF.Chores.ResetItemMap()
  end) end
  C_Timer.After(1, SF.Refresh)
  C_Timer.After(8, questieReady)
  C_Timer.After(30, questieReady)
  C_Timer.After(3, hideGuidelime)
  -- other addons that already do some of our jobs (Leatrix Plus, AllClassPlan)
  C_Timer.After(4, function() SF.Try("partners", function()
    local P = SF.Partners
    local line = P.Summary(P.Handled(), P.Status(P.Env(), P.Ours))
    if line then SF.Print(line) end
  end) end)
  C_Timer.After(2, function() SF.Try("bind", SF.Chores.ReadBind) end)
  C_Timer.After(2, rosterChanged)
  C_Timer.NewTicker(1, function() SF.Try("tick", tick) end)
end)

for _, ev in ipairs({ "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_LOG_UPDATE",
                      "BAG_UPDATE_DELAYED", "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD" }) do
  SF.On(ev, queueRefresh)
end
SF.On("UNIT_QUEST_LOG_CHANGED", function(unit) if unit == "player" then queueRefresh() end end)
SF.On("QUEST_TURNED_IN", function(id)
  G.MarkCompleted(id)
  session.quests = session.quests + 1
  SF.Chores.dirty = true
  SF.Clock.Finish(StigfinnarenChar.clock, StigfinnarenDB.questTimes, id)
  queueRefresh()
end)
-- XP from kills counts as playing too (the quest clock)
SF.On("PLAYER_XP_UPDATE", function() lastActiveAt = GetTime() end)
SF.On("PLAYER_XP_UPDATE", function() trackXP(); queueRefresh() end)
SF.On("PLAYER_LEVEL_UP", function() G.ClearLogXP(); grindCache = nil; queueRefresh() end)
SF.On("GROUP_ROSTER_UPDATE", rosterChanged)

-- Where in TUG you are, for "levels ahead of TUG": the first step left, except that a
-- step from before the part you picked (one TUG takes early) doesn't pull you back there.
function SF.AheadFrom(sync)
  local g, idx = sync.guide, sync.current and sync.current.index or 1
  if sync.picked and g and g.name ~= sync.picked then
    local gi, pi
    for i, gd in ipairs(sync.guides or {}) do
      if gd == g then gi = i end
      if gd.name == sync.picked then pi = i end
    end
    if gi and pi and gi < pi then g, idx = sync.guides[pi], 1 end
  end
  return g, idx
end

function SF.Session()
  local p = G.Player()
  return { secs = GetTime() - (session.start or GetTime()), xp = session.xp, levelFrom = session.level,
           levelTo = p.level, quests = session.quests, steps = session.steps }
end
SF.On("PLAYER_LOGOUT", function()
  if StigfinnarenChar and session.start then StigfinnarenChar.lastSession = SF.Session() end
end)
SF.On("CHAT_MSG_ADDON", function(prefix, text, _, sender)
  if prefix ~= GP.PREFIX or not SF.ready or StigfinnarenDB.solo then return end
  local kind = GP.OnMessage(sender, text, G.MyName(), G.IsMe)
  if kind == "G" and GP.picked then
    local p = GP.picked
    GP.picked = nil
    if p.name ~= StigfinnarenChar.guideFrom then
      SF.Print(p.from .. (p.name and (" picked " .. p.name .. " for the group.") or " set the route back to TUG's order."))
      SF.PickGuide(p.name, true)
    end
    return
  end
  if kind == "H" then
    SF.Debounce("publish", 0.5, function() SF.Try("publish", publish, SF.sync, true) end)
  end
  if kind then queueReplan() end
end)

-- /sf ---------------------------------------------------------------------
local function onOff(v) return v and "on" or "off" end

-- on/off commands: /sf <command> -> option key (labels come from the options page)
local TOGGLES = {
  compact = "compact", arrow = "arrow", map = "pins", guidelime = "hideGuidelime", minimap = "minimap",
  tug = "tugOrder", zone = "zoneMode", shared = "sharedOnly", auto = "auto", fly = "fly", vendor = "vendor", buttons = "buttons", sound = "sound",
  abandon = "abandon", flightpaths = "flightpaths", hearth = "hearth", trainer = "trainer",
  supplies = "supplies", questitems = "questItems", tracker = "tracker",
  dungeons = "dungeons", talents = "talents", rested = "rested", wait = "groupWait", solo = "solo",
  panel = "addonPanel", upgrades = "upgrades", story = "story", danger = "danger",
}

-- bags or gear changed: look for upgrades again
SF.On("BAG_UPDATE_DELAYED", function() SF.Insights.upgradesDirty = true end)
SF.On("PLAYER_EQUIPMENT_CHANGED", function() SF.Insights.upgradesDirty = true end)

SLASH_STIGFINNAREN1 = "/sf"
SLASH_STIGFINNAREN2 = "/stigfinnaren"
SlashCmdList.STIGFINNAREN = function(msg)
  msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  if not UI.frame then return end
  if msg == "" then
    SF.ToggleWindow()
  elseif msg == "options" or msg == "config" then
    SF.OpenOptions()
  elseif TOGGLES[msg] then
    local key = TOGGLES[msg]
    SF.SetOption(key, not SF.Options.Get(key))
    if key ~= "compact" then SF.Print(SF.Options.Label(key) .. ": " .. onOff(SF.Options.Get(key))) end
  elseif msg == "add" or msg:match("^add ") then
    local want = msg:match("^add%s+(.+)$")
    if not want then return UI.OpenSearch() end
    local res = SF.SearchQuests(want)
    if #res == 0 then
      SF.Print("No quest called \"" .. want .. "\" for you. Try part of the name, or its id.")
    elseif #res == 1 or res[1].name:lower() == want then
      SF.AddQuest(res[1].id)
    else
      UI.OpenSearch(want)
      SF.Print(#res .. " quests match - pick one in the window.")
    end
  elseif msg == "focus" or msg:match("^focus ") then
    local want = msg:match("^focus%s+(.+)$")
    local IN = SF.Insights
    if not want then
      SF.Print(StigfinnarenChar.focus and ("Focus: " .. StigfinnarenChar.focus .. ". /sf focus off to stop.")
                                     or "No focus. /sf focus <dungeon or quest>, e.g. /sf focus deadmines")
    elseif want == "off" or want == "none" then
      SF.SetFocus(nil)
    else
      local key, hit = IN.Key(want), nil
      for _, d in ipairs(IN.Attune()) do
        if d.key == key or d.key:find(key, 1, true) then hit = hit or d.name end
      end
      if hit then SF.SetFocus(hit)
      else
        -- not a dungeon: the quest by that name (or id)
        local res = SF.Search.Find(want, G, { player = SF.sync and SF.sync.player, limit = 1 })
        if res[1] then SF.FocusQuest(res[1].id)
        else SF.Print("No dungeon or quest called \"" .. want .. "\".") end
      end
    end
  elseif msg == "reset" then
    StigfinnarenDB.width, StigfinnarenDB.rows, StigfinnarenDB.scale = nil, nil, nil
    UI.ApplySize()
    StigfinnarenDB.point, StigfinnarenDB.arrowPoint = nil, nil
    UI.frame:ClearAllPoints(); UI.frame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -16, -220)
    UI.compact:ClearAllPoints(); UI.compact:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -16, -220)
    if SF.Map.arrow then SF.Map.arrow:ClearAllPoints(); SF.Map.arrow:SetPoint("TOP", UIParent, "TOP", 0, -100) end
    SF.Print("Window and arrow are back in place.")
  elseif msg == "class" then
    StigfinnarenChar.dismissedClass = {}
    StigfinnarenChar.dungeonRuns = {}
    grindDismissedLevel = nil
    SF.Replan()
    SF.Print("Hidden suggestions and dungeon run questions are shown again.")
  elseif msg == "hold" then
    GP.myWait = not GP.myWait
    GP.Send("W", GP.myWait and "1" or "0", true)
    splitSnoozed = 0
    SF.Print(GP.myWait and "Waiting for the group: quests they still need wait for them."
                       or "Not waiting: every quest is on your route.")
    SF.Replan()
  elseif msg == "catchup" then
    if not lastBehind then
      SF.Print("Nobody in the group is behind right now.")
    else
      UI.onAnswer("catchup", not GP.CatchingUp(lastBehind))
    end
  elseif msg == "pace" then
    local pace = StigfinnarenChar.pace
    SF.Print(string.format("Your pace: %.0f s per kill/item (%d samples). Real time measured for %d quests.",
      SF.Speed.Unit(pace), pace.samples or 0, SF.Clock.Count(StigfinnarenDB.questTimes)))
  elseif msg == "group" then
    local party = G.PartyNames()
    if IsInRaid and IsInRaid() then
      SF.Print("You are in a raid: the shared route is for groups of up to 5.")
    elseif StigfinnarenDB.solo then
      SF.Print("You level on your own (/sf solo turns the shared route back on).")
    elseif #party == 0 then
      SF.Print("You are not in a group.")
    else
      for _, name in ipairs(party) do
        if not GP.members[name] then
          SF.Print(name .. " is in your group, but nothing heard from their Stigfinnaren. They need Guidelime "
            .. "and the TUG guide on too, and \"Level on your own\" off (/sf solo). Asking again now.")
        end
      end
      if GP.Count() < #party then GP.Send("H", "", true) end
      for name, m in pairs(GP.members) do
        SF.Print(string.format("%s: level %d, version %s%s", name, m.level or 0, m.version or "?",
          (GP.plan and GP.plan.from == name) and ", leads the route" or ""))
      end
    end
  elseif msg == "setup" then
    SF.Setup.Open()
  elseif msg == "addons" then
    SF.Print("Who does what:")
    for _, line in ipairs(SF.Addons.Lines()) do SF.Print("  " .. line) end
    SF.Addons.Open()
  elseif msg == "session" then
    SF.Print("This session: " .. SF.Chores.SessionText(SF.Session()) .. ".")
  elseif msg:match("^quest%s") then
    -- why a quest is or isn't on the route: /sf quest 129 or /sf quest a free lunch
    local arg = msg:match("^quest%s+(.+)$")
    local id = tonumber(arg)
    if not id then
      for _, gd in ipairs(SF.guides or {}) do
        for _, st in ipairs(gd.steps or {}) do
          for _, q in ipairs(st.quests or {}) do
            if not id and (G.QuestName(q.id, q.name) or ""):lower() == arg then id = q.id end
          end
        end
      end
    end
    if not id then SF.Print("No quest in TUG called \"" .. arg .. "\". Try its id.") return end
    for i, line in ipairs(SF.QuestInfo(id, true)) do SF.Print((i > 1 and "  " or "") .. line) end
  elseif msg == "check" then
    -- what the arrow and the cards are doing right now (for bug reports)
    local M, db = SF.Map, StigfinnarenDB
    local t = M.target
    local f = M.arrow
    SF.Print(string.format("Arrow: target %s, shown %s, hidden %s, arrow option %s, in instance %s",
      t and (t.label or "?") or "none", tostring(f and f:IsShown()), tostring(db.hidden),
      tostring(db.arrow), tostring(SF.Game.InInstance())))
    if t and not t.point then SF.Print("  the step has no place on the map (inside a dungeon?)") end
    if t and t.point then
      local p = t.point
      local px, py, inst = SF.Game.PlayerWorld()
      local angle, dist = SF.Game.Vector(p)
      SF.Print(string.format("  point inst %s wx %s wy %s | you inst %s x %s y %s | angle %s dist %s | facing %s",
        tostring(p.inst), tostring(p.wx), tostring(p.wy), tostring(inst), tostring(px), tostring(py),
        tostring(angle), tostring(dist), tostring(GetPlayerFacing and GetPlayerFacing())))
    end
    if f then
      local pt, _, rp, x, y = f:GetPoint()
      SF.Print(string.format("  frame at %s/%s %s,%s, alpha %s, scale %s, texture shown %s",
        tostring(pt), tostring(rp), tostring(x), tostring(y), tostring(f:GetEffectiveAlpha()),
        tostring(f:GetEffectiveScale()), tostring(f.tex:IsShown())))
    end
    local cur = SF.UI.result and SF.UI.result.current
    SF.Print("Now: " .. (cur and SF.Sync.Label(cur, SF.Game) or "none") .. ", later list "
      .. #(SF.UI.laterList or {}) .. ", ready " .. tostring(SF.ready) .. ", sync " .. tostring(SF.sync ~= nil))
    for i, c in ipairs(SF.UI.suggCards or {}) do
      if c:IsShown() then SF.Print("  card " .. i .. ": id " .. tostring(c.id) .. ", " .. (c.title:GetText() or "")) end
    end
  elseif msg == "trails" or msg == "trails forget" then
    if msg == "trails forget" then
      SF.Trails.Forget(StigfinnarenDB.trails)
      StigfinnarenDB.crossings = {}
      SF.Print("Forgot the trails and zone crossings you've walked.")
    else
      SF.Print(("The route line knows %d trail points you've walked and follows them (/sf trails forget to start over).")
        :format(SF.Trails.Count(StigfinnarenDB.trails)))
    end
    SF.Refresh()
  elseif msg == "report" then
    -- the route's state per TUG part, saved for a bug report (read after /reload or logout)
    local r, sync = SF.UI.result, SF.sync
    local rep = { at = date and date("%Y-%m-%d %H:%M") or "?", level = G.Player().level,
                  guideFrom = StigfinnarenChar.guideFrom, picked = sync and sync.picked,
                  group = G.GroupSize(), parts = {}, route = {}, later = {}, avoid = {} }
    for id in pairs(StigfinnarenChar.later or {}) do rep.later[#rep.later + 1] = id .. " " .. tostring(G.QuestName(id)) end
    for id, why in pairs(SF.Speed.Avoid(decided)) do rep.avoid[#rep.avoid + 1] = id .. " " .. tostring(G.QuestName(id)) .. ": " .. tostring(why) end
    for _, g in ipairs((sync and sync.guides) or {}) do
      local part = { name = g.name, min = g.minLevel, max = g.maxLevel, todo = 0, done = 0, skip = {}, first = nil }
      for _, st in ipairs(g.steps or {}) do
        if st.status == "todo" then
          part.todo = part.todo + 1
          part.first = part.first or SF.Sync.Label(st, G)
        elseif st.status == "done" then part.done = part.done + 1
        elseif st.status == "skip" then
          local why = tostring(st.reason)
          for _, q in ipairs(st.quests or {}) do if q.state == "skip" and q.reason then why = tostring(q.reason) end end
          part.skip[why] = (part.skip[why] or 0) + 1
        end
      end
      rep.parts[#rep.parts + 1] = part
    end
    local function line(st)
      return SF.Sync.Label(st, G) .. " [" .. tostring(st.guide and st.guide.name) .. "]"
        .. (st.leftover and " leftover" or "") .. (st.oldPart and " oldPart" or "") .. (st.via and " via" or "")
    end
    if r and r.current then rep.route[1] = "NOW " .. line(r.current) end
    for _, st in ipairs((r and r.upcoming) or {}) do rep.route[#rep.route + 1] = line(st) end
    for _, st in ipairs(lastRoute or {}) do
      if #rep.route >= 40 then break end
      rep.route[#rep.route + 1] = "plan " .. line(st)
    end
    local pi = SF.lastPlanInput or {}
    rep.planner, rep.split, rep.inGroupView, rep.catchup = pi.planner, pi.split, pi.group, pi.catchup
    rep.members = {}
    for name, m in pairs(GP.members or {}) do rep.members[#rep.members + 1] = name .. " part " .. tostring(m.part) end
    rep.syncQueue, rep.queue, rep.extras = {}, {}, {}
    for _, st in ipairs(pi.syncQueue or {}) do rep.syncQueue[#rep.syncQueue + 1] = line(st) .. (st.early and " early" or "") end
    for _, st in ipairs(pi.queue or {}) do rep.queue[#rep.queue + 1] = line(st) end
    for _, st in ipairs(pi.extras or {}) do rep.extras[#rep.extras + 1] = line(st) end
    rep.postpone = {}
    for id, v in pairs(StigfinnarenChar.postpone or {}) do rep.postpone[#rep.postpone + 1] = id .. " " .. tostring(G.QuestName(id)) .. " at " .. tostring(v.at) end
    rep.questieFlips = {}
    for id, why in pairs(G.questieFlips or {}) do
      rep.questieFlips[#rep.questieFlips + 1] = id .. " " .. tostring(G.QuestName(id)) .. ": " .. tostring(why)
    end
    StigfinnarenDB.report = rep
    SF.Print("Saved a route report. Type /reload so it is written to disk.")
  elseif msg == "undone" then
    local n = 0
    for id in pairs(StigfinnarenChar.doneByHand) do StigfinnarenChar.doneByHand[id] = nil; n = n + 1 end
    SF.Print(n == 0 and "No quests marked as done by hand." or (n .. " quest(s) you marked as done are back in the route."))
    SF.Refresh()
  elseif msg == "debug" then
    SF.debug = not SF.debug
    SF.Print("Debug: " .. onOff(SF.debug))
  else
    SF.Print("/sf - show/hide   |   /sf options - all settings   |   /sf compact - one line   |   /sf arrow   |   /sf map   |   /sf minimap")
    SF.Print("/sf reset - move back   |   /sf class - show hidden suggestions   |   /sf pace   |   /sf group   |   /sf catchup   |   /sf hold   |   /sf focus <dungeon or quest>   |   /sf add <quest>   |   /sf guidelime   |   /sf trails")
    SF.Print("/sf tug   |   /sf auto   |   /sf fly   |   /sf vendor   |   /sf buttons   |   /sf sound   (each turns that part on/off)")
    SF.Print("/sf abandon | flightpaths | hearth | trainer | supplies | questitems | tracker (on/off)   |   /sf session")
    SF.Print("/sf dungeons | danger | talents | rested | wait (on/off)   |   /sf addons - who does what (your other addons)")
    SF.Print("/sf setup - the first-time setup again")
    SF.Print("Key bindings: Esc > Key Bindings > AddOns > Stigfinnaren.")
  end
end
