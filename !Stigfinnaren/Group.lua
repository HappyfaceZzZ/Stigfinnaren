-- Group: leveling together. Every member runs Stigfinnaren; they talk over a
-- hidden addon channel in the party:
--   S  state: level, xp, position
--   T  guide steps the member still has to do (from their own sync)
--   L  quest log with progress
--   P  the shared route (only the planner sends it: the highest level among you with the addon;
--      the same level: the party leader, else the alphabetically first)
--   H  hello: "send me everything"
--   C  the group's answer to "help X catch up?" ("Kalle:1" / "Kalle:0")
--   W  the one ahead of a split group waits for the others ("1") or not ("0")
-- A step is done for the group when nobody needs it any more.
-- Everything except GP.transport is pure Lua (tested offline with two "players").
local _, SF = ...
SF = SF or {}
local GP = {}
SF.Group = GP

GP.PREFIX = "Stigfinnaren"
GP.CHUNK = 200          -- addon messages are max 255 bytes
GP.PLAN_FRESH = 15      -- seconds a received plan is trusted
GP.STALE = 120          -- seconds without news = member gone

GP.members = {}         -- name -> { level, xp, xpMax, pos, todo, log, seen }
GP.plan = nil           -- { from, ids, at }
GP.now = function() return GetTime() end
GP.transport = function(text)
  if C_ChatInfo and C_ChatInfo.SendAddonMessage then
    C_ChatInfo.SendAddonMessage(GP.PREFIX, text, "PARTY")
  elseif SendAddonMessage then
    SendAddonMessage(GP.PREFIX, text, "PARTY")
  end
end

-- encoding ---------------------------------------------------------------------
-- "order.index"; a "do" step Sync made from a TUG step (same index) gets a "d"
function GP.StepId(step) return step.guide.order .. "." .. step.index .. (step.made and "d" or "") end

-- steps -> "o.i,o.i", behind steps get a "b"
function GP.EncodeSteps(steps, behind)
  local t = {}
  for _, s in ipairs(steps) do t[#t + 1] = GP.StepId(s) .. ((behind and behind[s]) and "b" or "") end
  return table.concat(t, ",")
end

function GP.DecodeSteps(str)
  local out = {}
  for id, b in (str or ""):gmatch("(%d+%.%d+d?)(b?)") do out[#out + 1] = { id = id, behind = b == "b" } end
  return out
end

-- quest log -> "id:c:h/n:h/n;id:..."   (c = 1 complete, 0 not)
function GP.EncodeLog(log)
  local ids = {}
  for id in pairs(log or {}) do ids[#ids + 1] = id end
  table.sort(ids)
  local t = {}
  for _, id in ipairs(ids) do
    local q = log[id]
    local parts = { tostring(id), q.complete and "1" or "0" }
    for _, o in ipairs(q.objectives or {}) do
      parts[#parts + 1] = (o.have or (o.done and 1 or 0)) .. "/" .. (o.need or 1)
    end
    t[#t + 1] = table.concat(parts, ":")
  end
  return table.concat(t, ";")
end

function GP.DecodeLog(str)
  local out = {}
  for entry in (str or ""):gmatch("[^;]+") do
    local id, c, rest = entry:match("^(%d+):(%d)(.*)$")
    if id then
      local q = { complete = c == "1", objectives = {} }
      for h, n in rest:gmatch(":(%d+)/(%d+)") do
        h, n = tonumber(h), tonumber(n)
        q.objectives[#q.objectives + 1] = { have = h, need = n, done = h >= n }
      end
      out[tonumber(id)] = q
    end
  end
  return out
end

-- part = { order, secs, name }: the TUG part you're on and about how long it has left
function GP.EncodeState(p, pos, zone, part)
  local wx, wy, inst = "", "", ""
  if pos then wx, wy, inst = string.format("%.0f", pos.wx), string.format("%.0f", pos.wy), tostring(pos.inst) end
  zone = (zone or ""):gsub(",", " ")
  local order, secs, name = "", "", ""
  if part then order, secs, name = tostring(part.order or ""), tostring(math.floor(part.secs or 0)), (part.name or ""):gsub(",", " ") end
  return table.concat({ p.level, p.xp, p.xpMax, wx, wy, inst, SF.version or "?", zone, order, secs, name }, ",")
end

function GP.DecodeState(str)
  local f = {}
  for v in ((str or "") .. ","):gmatch("([^,]*),") do f[#f + 1] = v end
  local s = { level = tonumber(f[1]) or 1, xp = tonumber(f[2]) or 0, xpMax = tonumber(f[3]) or 1, version = f[7],
              zone = (f[8] and f[8] ~= "") and f[8] or nil }
  if tonumber(f[4]) and tonumber(f[5]) then
    s.pos = { wx = tonumber(f[4]), wy = tonumber(f[5]), inst = tonumber(f[6]) or f[6], radius = 0 }
  end
  if tonumber(f[9]) then
    s.part = { order = tonumber(f[9]), secs = tonumber(f[10]) or 0, name = (f[11] and f[11] ~= "") and f[11] or nil }
  end
  return s
end

-- sending, in chunks -------------------------------------------------------------
local msgId = 0
local lastSent = {}

-- `force`: send even if it's the same as last time
function GP.Send(kind, data, force)
  data = data or ""
  if not force and lastSent[kind] == data then return false end
  lastSent[kind] = data
  msgId = (msgId % 999) + 1
  local n = math.max(1, math.ceil(#data / GP.CHUNK))
  for i = 1, n do
    local part = data:sub((i - 1) * GP.CHUNK + 1, i * GP.CHUNK)
    GP.transport(kind .. "\t" .. msgId .. "\t" .. i .. "\t" .. n .. "\t" .. part)
  end
  return true
end

function GP.ForgetSent() lastSent = {} end

-- receiving ------------------------------------------------------------------------
local buffers = {}

-- A character's first name. WoW Forever has surnames: a message's sender is "Kalle Elunar"
-- (maybe with a realm), while UnitName, and so the party list, says "Kalle".
function GP.First(name)
  return ((name or ""):gsub("%-.*$", ""):gsub("%s.*$", ""))
end

local function member(name)
  local m = GP.members[name]
  if not m then
    m = { name = name, level = 0, xp = 0, xpMax = 1, todo = {}, todoList = {}, log = {} }
    GP.members[name] = m
  end
  m.seen = GP.now()
  return m
end

-- returns the kind of a complete message (or nil while waiting for more chunks)
function GP.OnMessage(sender, text, me, isMe)
  if isMe and isMe(sender or "") then return nil end
  sender = GP.First(sender)
  if sender == "" or sender == me then return nil end
  local kind, id, i, n, part = text:match("^(%a)\t(%d+)\t(%d+)\t(%d+)\t(.*)$")
  if not kind then return nil end
  i, n = tonumber(i), tonumber(n)
  local key = sender .. ":" .. kind .. ":" .. id
  local buf = buffers[key] or { parts = {}, got = 0 }
  buffers[key] = buf
  if not buf.parts[i] then buf.parts[i] = part; buf.got = buf.got + 1 end
  if buf.got < n then return nil end
  buffers[key] = nil
  local data = table.concat(buf.parts, "", 1, n)

  local m = member(sender)
  if kind == "S" then
    local s = GP.DecodeState(data)
    m.level, m.xp, m.xpMax, m.pos, m.version, m.zone, m.part = s.level, s.xp, s.xpMax, s.pos, s.version, s.zone, s.part
  elseif kind == "T" then
    m.todo, m.todoList = {}, GP.DecodeSteps(data)
    for _, e in ipairs(m.todoList) do m.todo[e.id] = e.behind and "behind" or "todo" end
  elseif kind == "L" then
    m.log = GP.DecodeLog(data)
  elseif kind == "P" then
    local ids = {}
    for _, e in ipairs(GP.DecodeSteps(data)) do ids[#ids + 1] = e.id end
    GP.plan = { from = sender, ids = ids, at = GP.now() }
  elseif kind == "H" then
    m.wantsAll = true
  elseif kind == "W" then
    m.waits = data == "1"
  elseif kind == "C" then
    local target, yes = data:match("^(.+):([01])$")
    if target then GP.Choose(GP.First(target), yes == "1", sender) end
  elseif kind == "G" then
    -- someone picked the guide part for the group ("-": back to automatic)
    GP.picked = { from = sender, name = (data ~= "-" and data ~= "") and data or nil }
  end
  return kind
end

-- party changes: drop people who left (or went quiet)
function GP.Prune(partyNames, me)
  local inParty = {}
  for _, n in ipairs(partyNames or {}) do inParty[n] = true end
  local now = GP.now()
  for name, m in pairs(GP.members) do
    if not inParty[name] or name == me or (m.seen and now - m.seen > GP.STALE) then GP.members[name] = nil end
  end
  if GP.plan and not GP.members[GP.plan.from] then GP.plan = nil end
  if GP.choice and GP.choice.target ~= me and not inParty[GP.choice.target] then GP.choice = nil end
  if #(partyNames or {}) == 0 then GP.choice = nil end
end

function GP.Count()
  local n = 0
  for _ in pairs(GP.members) do n = n + 1 end
  return n
end

function GP.Active() return GP.Count() > 0 end

-- who works out the route: the highest level always leads (the same level: the party leader,
-- else the first by name)
function GP.Planner(me, leader, myLevel)
  local best, top = me, myLevel or 0
  for name, m in pairs(GP.members) do
    local l = m.level or 0
    if l > top or (l == top and best ~= leader and (name == leader or name < best)) then best, top = name, l end
  end
  return best
end

-- the shared view ---------------------------------------------------------------------
-- o = { sync (my Sync result), me, stepById(id) -> step }
-- returns { queue, extras, needers = { [step] = {names} }, names = {me, ...} }
-- A step left in a part that's old for the route: the one who leads the route (the planner)
-- decides, as the group levels together. Old for you: Sync's step.leftover; for the others:
-- their level above the part's top level (not while a guide part is picked). When the group helps
-- someone catch up (`catchup`), a step that player needs only waits if it's old for them too.
-- No planner known: it waits only if it's old for everyone who needs it.
function GP.Leftover(view, me, members, planner, catchup, picked, myLevel)
  return function(s)
    local top = s.guide and s.guide.maxLevel
    local n = view.needers[s]
    if not n or #n == 0 then return s.leftover == true end
    local needs = {}
    for _, name in ipairs(n) do needs[name] = true end
    local function old(name)
      -- your own step: Sync knows (it also knows a picked part)
      if name == me and needs[me] then return s.leftover == true end
      if picked then return false end  -- a picked part: the pick says where the route is
      local level = name == me and myLevel or (members[name] and members[name].level)
      return top ~= nil and level ~= nil and level > top
    end
    if planner then
      if not old(planner) then return false end
      if catchup and needs[catchup] and not old(catchup) then return false end
      return true
    end
    for _, name in ipairs(n) do if not old(name) then return false end end
    return true
  end
end

function GP.Build(o)
  local needers, behindFor, list = {}, {}, {}
  local names = { o.me }
  for name in pairs(GP.members) do names[#names + 1] = name end
  table.sort(names, function(a, b) if a == o.me then return true elseif b == o.me then return false end return a < b end)

  -- how far into the guide each person's list reaches: beyond that we don't know
  -- what they need, so nothing there counts as "only one of us needs it"
  local horizon = {}
  local function add(step, name, behind)
    if not step then return end
    if not behind then
      local pos = GP.Pos(step)
      if pos > (horizon[name] or 0) then horizon[name] = pos end
    end
    if not needers[step] then needers[step] = {}; behindFor[step] = 0; list[#list + 1] = step end
    local t = needers[step]
    for _, n in ipairs(t) do if n == name then return end end
    t[#t + 1] = name
    if behind then behindFor[step] = behindFor[step] + 1 end
  end

  for _, s in ipairs(o.sync.queue or {}) do add(s, o.me, false) end
  for _, s in ipairs(o.sync.behindSteps or {}) do add(s, o.me, true) end
  local join = {}   -- step -> name: a quest someone has that you could get shared
  for name, m in pairs(GP.members) do
    for _, e in ipairs(m.todoList or {}) do
      local s = o.stepById(e.id)
      add(s, name, e.behind)
      -- they have it, you don't, and you could take it: do it together
      if s and o.canTake and m.log then
        for _, q in ipairs(s.quests or {}) do
          if (q.kind == "QC" or q.kind == "QT") and m.log[q.id] and o.canTake(q.id) then
            add(s, o.me, e.behind)
            join[s] = join[s] or name
          end
        end
      end
    end
  end

  table.sort(list, function(a, b)
    if a.guide.order ~= b.guide.order then return a.guide.order < b.guide.order end
    return a.index < b.index
  end)
  local queue, extras = {}, {}
  for _, s in ipairs(list) do
    if behindFor[s] == #needers[s] then extras[#extras + 1] = s else queue[#queue + 1] = s end
  end
  return { queue = queue, extras = extras, needers = needers, names = names, join = join, horizon = horizon }
end

-- "Shared quests only": a step everyone in the group still needs. Steps without a quest
-- (flights, hearth, walking) always count; so does a step past someone's horizon (we don't
-- know their list that far yet).
function GP.Shared(view, step)
  local qs = step.quests or {}
  if #qs == 0 then return true end
  local have = {}
  for _, n in ipairs(view.needers[step] or {}) do have[n] = true end
  local pos = GP.Pos(step)
  for _, n in ipairs(view.names) do
    if not have[n] and pos <= (view.horizon[n] or 0) then return false end
  end
  return true
end

-- the queue and extras without the steps not everyone needs; with no shared step left, as they were
function GP.OnlyShared(view, queue, extras)
  local q, e = {}, {}
  for _, s in ipairs(queue) do if GP.Shared(view, s) then q[#q + 1] = s end end
  for _, s in ipairs(extras) do if GP.Shared(view, s) then e[#e + 1] = s end end
  local any = false
  for _, s in ipairs(q) do if #(s.quests or {}) > 0 then any = true break end end
  if not any then return queue, extras, false end
  return q, e, true
end

function GP.Pos(step) return (step.guide.order or 0) * 100000 + (step.index or 0) end

-- is this step inside everyone else's known list (so "only one needs it" is true)?
function GP.WithinHorizon(view, step, name)
  if not view.horizon then return true end
  local pos = GP.Pos(step)
  for _, n in ipairs(view.names) do
    if n ~= name and (view.horizon[n] or 0) < pos then return false end
  end
  return true
end

-- What the card says about the group for one step.
-- returns { who, mine (you need it too), wait = {"Kalle: Turtle Meat 4/10"}, share = { id, names }, progress = the same }
function GP.Annotate(step, view, me, Game)
  local names = view.needers[step] or {}
  local a = { wait = {}, progress = {} }
  if #names == 0 then return a end
  if #names == #view.names then a.who = "all"
  else a.who = table.concat(names, ", ") end
  a.mine = false
  for _, n in ipairs(names) do if n == me then a.mine = true end end

  local function logOf(name, id)
    if name == me then return Game.LogQuest(id) end
    local m = GP.members[name]
    return m and m.log[id]
  end
  -- what a friend still misses, each thing by itself: "Turtle Meat 5/10". The names come from
  -- your own log (the same quest lists its objectives in the same order); numbers only without it
  local function progress(q, id)
    local own = Game.LogQuest(id)
    own = own and own.objectives or {}
    local t, named = {}, false
    for i, o in ipairs(q.objectives or {}) do
      local h, n = o.have or 0, o.need or 1
      if h < n then
        local what = own[i] and (own[i].text or "") or ""
        what = what:gsub(":?%s*%d+%s*/%s*%d+", ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub(" slain$", "")
        if what ~= "" then named = true; what = what .. " " end
        t[#t + 1] = what .. h .. "/" .. n
      end
    end
    if #t == 0 then return nil end
    return (named and ": " or " ") .. table.concat(t, ", ")
  end

  local iNeed = false
  for _, n in ipairs(names) do if n == me then iNeed = true end end
  if not iNeed then
    -- why not me? e.g. a prerequisite you never did (your own sync's reason)
    for _, q in ipairs(step.quests or {}) do
      if q.state == "skip" and q.reason and q.reason:find("^requires first") then a.blocked = q.reason end
    end
  end
  for _, q in ipairs(step.quests or {}) do
    if q.kind == "QT" or q.kind == "QC" then
      local lack, has = {}, nil
      for _, name in ipairs(names) do
        local lq = logOf(name, q.id)
        if lq and not lq.complete then
          local label = name .. (progress(lq, q.id) or "")
          if q.kind == "QT" and name ~= me then a.wait[#a.wait + 1] = label end
          if q.kind == "QC" and name ~= me then a.progress[#a.progress + 1] = label end
        end
        if lq then has = has or name else lack[#lack + 1] = name end
      end
      -- a friend who has theirs already: say so while you still work on it
      if q.kind == "QC" and iNeed then
        for _, name in ipairs(view.names) do
          local lq = name ~= me and logOf(name, q.id)
          if lq and lq.complete then a.progress[#a.progress + 1] = name .. ": done" end
        end
      end
      -- someone joins a quest another one already has: it has to be shared
      if #lack > 0 and has then
        if has == me then a.share = { id = q.id, names = lack }
        else
          for _, n in ipairs(lack) do if n == me then a.getFrom = has end end
        end
      end
    elseif q.kind == "QA" then
      -- I have it, someone who needs it doesn't: share it
      if Game.LogQuest(q.id) then
        local lack = {}
        for _, name in ipairs(names) do
          if name ~= me and not logOf(name, q.id) then lack[#lack + 1] = name end
        end
        if #lack > 0 then a.share = { id = q.id, names = lack } end
      end
    end
  end
  return a
end

-- A step only the others still need and nothing for you to do there: their hand-in or
-- pick-up, a flight or hearth you already did ("Done", or you landed). A quest you have and
-- they lack is yours to share, and kills you can help with stay yours too, unless you said
-- Later to that quest (later = { [questId] = true }).
function GP.OnlyTheirs(step, view, me, Game, later)
  local names = view.needers[step]
  if not names or #names == 0 then return false end
  for _, n in ipairs(names) do if n == me then return false end end
  if step.kind == "do" then
    for _, q in ipairs(step.quests or {}) do if later and later[q.id] then return true end end
    return false
  end
  for _, q in ipairs(step.quests or {}) do
    if q.kind == "QA" and Game.LogQuest(q.id) then return false end
  end
  return true
end

-- Shared quests first, and "help the one behind catch up" ---------------------------
GP.SHARED_PENALTY = 150   -- yards per member who doesn't need a step
GP.CATCHUP_GAP = 1.5      -- levels between lowest and highest before we ask
GP.CATCHUP_BONUS = 250    -- yards: the one behind's steps come sooner
GP.CATCHUP_COST = 400     -- yards: steps the one behind doesn't need come later
GP.choice = nil           -- { target, yes, from }: the group's answer

-- levels with progress, e.g. 21.4, for everyone in the view
function GP.Levels(view, me, myPlayer)
  local out = {}
  for _, name in ipairs(view.names) do
    if name == me then
      out[name] = myPlayer.level + myPlayer.xp / math.max(1, myPlayer.xpMax)
    else
      local m = GP.members[name]
      if m and m.level and m.level > 0 then out[name] = m.level + (m.xp or 0) / math.max(1, m.xpMax or 1) end
    end
  end
  return out
end

-- who is far behind (and by how much, compared with the highest)
function GP.Behind(levels)
  local lowN, low, high
  for name, l in pairs(levels) do
    if not low or l < low or (l == low and name < lowN) then lowN, low = name, l end
    if not high or l > high then high = l end
  end
  if low and high - low >= GP.CATCHUP_GAP then return lowN, high - low end
  return nil
end

-- does the group want to help `target` catch up?
function GP.CatchingUp(target)
  return target ~= nil and GP.choice ~= nil and GP.choice.target == target and GP.choice.yes
end

-- the question hasn't been answered for this person yet
function GP.NeedsAnswer(target)
  return target ~= nil and (GP.choice == nil or GP.choice.target ~= target)
end

-- answer (here or from someone else in the group)
function GP.Choose(target, yes, from)
  GP.choice = { target = target, yes = yes and true or false, from = from }
end

function GP.EncodeChoice()
  if not GP.choice then return nil end
  return GP.choice.target .. ":" .. (GP.choice.yes and "1" or "0")
end

-- extra yards for a step in the shared route (lower = sooner)
GP.UNLOCK_BONUS = 150    -- yards: a step that opens quests the whole group can do

function GP.Penalty(step, view, catchupTarget)
  local names = view.needers[step] or {}
  local p = (#view.names - #names) * GP.SHARED_PENALTY
  if catchupTarget then
    -- helping someone catch up: what they need comes first, the most XP for them
    -- (and anything that opens quests you can all do) first of all; the rest last
    for _, n in ipairs(names) do
      if n == catchupTarget then
        local w = view.worth and view.worth[step]
        local bonus = GP.CATCHUP_BONUS * (w and (0.4 + 0.6 * w) or 1)
        if view.unlocks and view.unlocks[step] then bonus = bonus + GP.UNLOCK_BONUS end
        return -bonus
      end
    end
    return p + GP.CATCHUP_COST
  end
  return p
end

-- XP the one behind gets from each of their steps (0..1, best = 1), and the steps
-- whose quest leads on to one that others also need (a chain you then do together).
function GP.Weigh(view, target, level, Game, XP)
  local worth, unlocks, best = {}, {}, 0
  local needed = {}   -- quest id -> number of people needing it
  for s, names in pairs(view.needers) do
    for _, q in ipairs(s.quests or {}) do needed[q.id] = math.max(needed[q.id] or 0, #names) end
  end
  for s, names in pairs(view.needers) do
    local mine = false
    for _, n in ipairs(names) do if n == target then mine = true end end
    if mine then
      local xp = 0
      for _, q in ipairs(s.quests or {}) do
        local v = XP.QuestXP(q.id, math.floor(level), Game)
        if v then xp = xp + v end
        local nxt = Game.Questie(q.id, "nextQuestInChain")
        if type(nxt) == "number" and nxt > 0 and (needed[nxt] or 0) >= 2 then unlocks[s] = true end
      end
      worth[s] = xp
      if xp > best then best = xp end
    end
  end
  if best > 0 then for s, v in pairs(worth) do worth[s] = v / best end end
  return worth, unlocks
end

-- Behind in quests: someone has lots of quest XP left that nobody else needs
-- (the others did those quests already). Returns name, xp, count.
GP.QUEST_GAP_SHARE = 0.6  -- of that person's current level
GP.QUEST_GAP_MIN = 3      -- quests
function GP.QuestGap(view, levels, xpMax, Game, XP)
  local own, count = {}, {}
  for s, names in pairs(view.needers) do
    if #names == 1 and #view.names > 1 and GP.WithinHorizon(view, s, names[1]) then
      local n = names[1]
      for _, q in ipairs(s.quests or {}) do
        if q.kind == "QT" then
          local v = XP.QuestXP(q.id, math.floor(levels[n] or 1), Game)
          if v then own[n] = (own[n] or 0) + v; count[n] = (count[n] or 0) + 1 end
        end
      end
    end
  end
  local bestN, bestXP
  for n, xp in pairs(own) do
    if count[n] >= GP.QUEST_GAP_MIN and xp >= GP.QUEST_GAP_SHARE * (xpMax[n] or math.huge)
       and (not bestXP or xp > bestXP) then
      bestN, bestXP = n, xp
    end
  end
  if bestN then return bestN, bestXP, count[bestN] end
  return nil
end

-- Kill XP you get on a step only others need (shared kills while helping).
function GP.HelperXP(step, view, me, Game, XP, player)
  local best = 0
  for _, q in ipairs(step.quests or {}) do
    if q.kind == "QC" then
      local obj = Game.Questie(q.id, "objectives")
      local mobs = type(obj) == "table" and obj[1]
      if type(mobs) == "table" then
        for _, name in ipairs(view.needers[step] or {}) do
          local m = name ~= me and GP.members[name]
          local lq = m and m.log and m.log[q.id]
          if lq then
            local xp = 0
            for i, o in ipairs(mobs) do
              local lo = lq.objectives[i]
              local left = lo and lo.need and lo.have and (lo.need - lo.have) or 0
              if left > 0 and type(o) == "table" then
                local lvl = Game.Npc(o[1], "maxLevel") or Game.Npc(o[1], "minLevel")
                xp = xp + left * math.floor(XP.MobXP(lvl, player.level) * XP.GroupShare(player.groupSize))
              end
            end
            if xp > best then best = xp end
          end
        end
      end
    end
  end
  return best
end

-- Turn a received plan back into steps (skipping ones this client doesn't know).
function GP.PlanSteps(stepById)
  local out = {}
  if not GP.plan then return out end
  for _, id in ipairs(GP.plan.ids) do
    local s = stepById(id)
    if s then out[#out + 1] = s end
  end
  return out
end

function GP.PlanFresh()
  return GP.plan ~= nil and (GP.now() - GP.plan.at) <= GP.PLAN_FRESH
end

-- Meeting up ----------------------------------------------------------------------
GP.MEET_SPREAD = 500   -- yards: the group counts as split up beyond this
GP.MEET_NEAR = 200     -- yards: "already at the next step"

-- Is the group split up, and should *I* head for the shared next step?
-- me = { pos }, others = { { name, pos } }, target = the now step's point.
-- Returns nil, or { there = { names at the step }, dist = my yards (nil = other zone) }.
function GP.Meet(me, others, target, dist)
  local all = { { name = "me", pos = me.pos } }
  for _, o in ipairs(others or {}) do all[#all + 1] = o end
  if #all < 2 then return nil end
  local split = false
  for a = 1, #all do
    for b = a + 1, #all do
      local d = all[a].pos and all[b].pos and dist(all[a].pos, all[b].pos)
      if not d or d > GP.MEET_SPREAD then split = true end
    end
  end
  if not split then return nil end
  local myDist = (me.pos and target) and dist(me.pos, target) or nil
  if myDist and myDist <= GP.MEET_NEAR then return nil end   -- I'm there: the others come to me
  local there = {}
  for _, o in ipairs(others or {}) do
    local d = (o.pos and target) and dist(o.pos, target)
    if d and d <= GP.MEET_NEAR then there[#there + 1] = o.name end
  end
  return { there = there, dist = myDist }
end

-- A split group: you're on different TUG parts and not together (another continent, or far
-- apart). Then a shared route makes no sense: everyone follows their own part, and the one
-- ahead can wait - take quests, but keep the ones the others will need for when you're
-- together. mine / others = { name, part = { order, secs, name }, pos }.
GP.SPLIT_FAR = 1500   -- yards apart on different parts = split
-- a part's name short enough for a row or a card title ("20-22 Ruins of Lordaeron&Deadmines"
-- -> "20-22 Ruins of Lordaeron"; longer ones cut with "..")
function GP.ShortPart(name, max)
  if not name then return nil end
  local s = name:gsub("%s*&.*$", "")
  max = max or 26
  if #s > max then s = s:sub(1, max - 2) .. ".." end
  return s
end
GP.myWait = nil       -- ahead of a split group: true = wait for the others, false = go on, nil = not asked
function GP.Split(mine, others, dist)
  if not (mine and mine.part) then return nil end
  local all = { mine }
  for _, o in ipairs(others or {}) do if o.part then all[#all + 1] = o end end
  if #all < 2 then return nil end
  local split = false
  for a = 1, #all do
    for b = a + 1, #all do
      local x, y = all[a], all[b]
      if x.part.order ~= y.part.order then
        local d = x.pos and y.pos and dist(x.pos, y.pos)
        if not d or d > GP.SPLIT_FAR then split = true end
      end
    end
  end
  if not split then return nil end
  local ahead = all[1]
  for _, m in ipairs(all) do if m.part.order > ahead.part.order then ahead = m end end
  local behind = {}
  for _, m in ipairs(all) do
    if m.part.order < ahead.part.order then behind[#behind + 1] = { name = m.name, part = m.part } end
  end
  table.sort(behind, function(a, b) return a.part.order < b.part.order end)
  local iBehind = false
  for _, b in ipairs(behind) do if b.name == mine.name then iBehind = true end end
  return { ahead = ahead.name, aheadPart = ahead.part, behind = behind,
           iAhead = ahead.name == mine.name, iBehind = iBehind }
end

-- The one ahead waits: quests the others still have to do stay out of your route (you'd only
-- do them twice). Taking quests, flight paths, buying and anything only you need still go.
-- todo = { [stepId] = true } per member behind, horizon = their furthest known step (GP.Pos).
function GP.Hold(queue, behindMembers)
  local keep, held = {}, {}
  for _, s in ipairs(queue or {}) do
    local hold = false
    local doing = false
    for _, q in ipairs(s.todoQuests or s.quests or {}) do
      if q.kind == "QC" or q.kind == "QT" then doing = true end
    end
    if doing then
      local id, pos = GP.StepId(s), GP.Pos(s)
      for _, m in ipairs(behindMembers or {}) do
        if (m.todo and m.todo[id]) or pos > (m.horizon or 0) then hold = true end
      end
    end
    if hold then held[#held + 1] = s else keep[#keep + 1] = s end
  end
  return keep, held
end

-- the furthest step a member has told us about (beyond it, they'll need everything)
function GP.Horizon(m)
  local best = 0
  for _, e in ipairs(m and m.todoList or {}) do
    if not e.behind then
      local o, i = tostring(e.id):match("^(%d+)%.(%d+)d?$")
      if o then
        local pos = tonumber(o) * 100000 + tonumber(i)
        if pos > best then best = pos end
      end
    end
  end
  return best
end

return GP
