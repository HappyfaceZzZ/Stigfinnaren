-- Sync: decides, from the game's own state, which TUG steps are done,
-- which are skipped (and why), and what you should do now.
-- No clicks: every decision comes from SF.Game.
local _, SF = ...
local S = {}
SF.Sync = S

-- Starting zones only apply to some races. Everything from level 9 up is shared.
local START_ZONES = {
  { match = "northshire",       races = { human = true } },
  { match = "elwynn",           races = { human = true } },
  { match = "coldridge",        races = { dwarf = true, gnome = true } },
  { match = "dun morogh$",      races = { dwarf = true, gnome = true } },
  { match = "shadowglen",       races = { nightelf = true } },
  { match = "teldrassil",       races = { nightelf = true } },
  { match = "valley of trials", races = { orc = true, troll = true } },
  { match = "durotar",          races = { orc = true, troll = true } },
  { match = "mulgore",          races = { tauren = true } },
  { match = "deathknell",       races = { scourge = true, undead = true } },
  { match = "tirisfal",         races = { scourge = true, undead = true } },
}
local KNOWN_RACES = { human = 1, dwarf = 1, gnome = 1, nightelf = 1, orc = 1, troll = 1, tauren = 1, scourge = 1, undead = 1 }

-- Did you play this starting zone? Only quests that belong to it alone count,
-- because starting-zone guides also contain quests shared with later parts.
local function guideHasProgress(guide, Game, shared)
  for _, step in ipairs(guide.steps) do
    for _, q in ipairs(step.quests) do
      if not shared[q.id] and (Game.IsCompleted(q.id) or Game.LogQuest(q.id)) then return true end
    end
  end
  return false
end

-- Which guides apply to this character, in TUG order.
function S.SelectGuides(guides, player, Game)
  local out = {}
  local shared = {}
  for _, g in ipairs(guides) do
    if g.minLevel and g.minLevel > 6 then
      for _, step in ipairs(g.steps) do
        for _, q in ipairs(step.quests) do shared[q.id] = true end
      end
    end
  end
  for _, g in ipairs(guides) do
    local ok = g.minLevel ~= nil and (not g.faction or g.faction == player.faction)
    if ok and g.minLevel <= 6 then
      local name = g.name:lower()
      local zoneRule
      for _, z in ipairs(START_ZONES) do
        if name:find(z.match) then zoneRule = z break end
      end
      if zoneRule then
        ok = zoneRule.races[player.race] or guideHasProgress(g, Game, shared)
      else
        -- unknown starting zone (e.g. Skyborne): for races we don't know, or if you started there
        ok = (not KNOWN_RACES[player.race]) or guideHasProgress(g, Game, shared)
      end
    end
    if ok then out[#out + 1] = g end
  end
  return out
end

local function applies(step, player)
  if not step.applies then return true end
  for _, a in ipairs(step.applies) do
    if a == player.race or a == player.class or a == (player.faction or ""):lower() then return true end
  end
  return false
end

-- State of one quest element: "done", "todo", or "skip" + reason.
local OUTGROWN = "you outgrew this part"
local GRAY = "gray quest, almost no XP"
-- skipped for one of these, a quest is still done if it unlocks something worth it
local RESCUABLE = { [OUTGROWN] = true, [GRAY] = true, valfri = true }
local DUNGEON_RUN = "dungeon run (you haven't said yes to it)"
S.DUNGEON_RUN = DUNGEON_RUN

-- a full quest log: new quests wait until you hand something in (not a real skip)
local LOG_FULL = "quest log full"
S.LOG_FULL = LOG_FULL
local NOT_OFFERED = "not offered to you (Questie: /sf quest <id> says why)"
S.NOT_OFFERED = NOT_OFFERED

local function questState(q, guide, player, Game, ctx)
  local id = q.id
  local later, skippedIds, avoid, group = ctx.later, ctx.skippedIds, ctx.avoid, ctx.group
  -- "Later" means "with friends": in a group those quests are back
  if later[id] and not group and not Game.IsCompleted(id) then return "skip", "Later" end
  -- dungeon quests only when you said yes to that dungeon run (a card asks): TUG's dungeon
  -- parts like "Ruins of Lordaeron & Deadmines" would otherwise send you into a dungeon alone
  if not Game.IsCompleted(id) and not Game.LogQuest(id) and Game.QuestDungeonZone then
    local dz = Game.QuestDungeonZone(id)
    if dz and not (ctx.dungeonYes and ctx.dungeonYes[dz]) then
      q.dungeon = dz
      return "skip", DUNGEON_RUN
    end
  end
  -- Later pressed while grouped: not now, even in the group (this session)
  if ctx.notNow and ctx.notNow[id] and not Game.IsCompleted(id) then return "skip", "Later" end
  -- "Skip N steps": out of the route until you've done that many steps
  if ctx.postpone and ctx.postpone[id] and not Game.IsCompleted(id) then return "skip", "Later" end
  local inLog = Game.LogQuest(id)
  -- too slow for the XP, or elite while solo (decided by Speed); only before you take it
  if avoid[id] and not inLog and not Game.IsCompleted(id) then return "skip", avoid[id] end
  if not inLog and q.kind ~= "QA" and skippedIds[id] and not Game.IsCompleted(id) then
    return "skip", skippedIds[id]
  end

  if q.kind == "QT" then
    if Game.IsCompleted(id) then return "done" end
  elseif q.kind == "QC" then
    if Game.IsCompleted(id) then return "done" end
    if inLog then
      local o = q.objective and inLog.objectives[q.objective]
      if (o and o.done) or (not o and inLog.complete) then return "done" end
    end
  else -- QA
    if Game.IsCompleted(id) or inLog then return "done" end
    if ctx.logFull then return "skip", LOG_FULL end
  end

  if inLog then
    -- a dungeon quest you have but haven't said yes to that run for: its Do steps are inside
    -- (no place on the map) and would hold the route there. Finished, it's handed in as usual.
    if not inLog.complete and Game.QuestDungeonZone then
      local dz = Game.QuestDungeonZone(id)
      if dz and not (ctx.dungeonYes and ctx.dungeonYes[dz]) then
        q.dungeon = dz
        return "skip", DUNGEON_RUN
      end
    end
    -- you have it: still to do, even if the guide part is old
    return "todo", nil, guide.outgrown
  end
  -- a prerequisite is neither done nor on the way: can't be taken
  if ctx.blocked[id] then return "skip", ctx.blocked[id] end
  if Game.ExclusiveDone(id) then return "skip", "you did an alternative quest" end
  -- Questie knows more reasons a quest isn't offered (follow-up done, race, reputation...).
  -- Missing prerequisites are left out of it: the route hands those in first.
  if q.kind == "QA" and Game.QuestieDoable and not (Game.MissingPre and Game.MissingPre(id))
      and Game.QuestieDoable(id) == false then
    return "skip", NOT_OFFERED
  end
  -- an old or gray quest that opens a better one later: do it anyway
  if ctx.rescue[id] then
    q.unlocks = ctx.rescue[id].name
    return "todo"
  end
  if guide.outgrown then return "skip", OUTGROWN end
  if Game.IsGray(Game.QuestLevel(id), player.level) then return "skip", GRAY end
  if q.kind == "QA" and Game.RequiredLevel then
    local req = Game.RequiredLevel(id)
    if req and req > player.level then q.minLevel = req end
  end
  return "todo"
end

-- Which untaken quests can't be reached because a prerequisite is neither done
-- nor coming (in your log, or a turn-in still in the route). Prerequisites that
-- were only skipped for being old/gray/optional are "rescued" instead.
-- Returns blocked[id] = reason, after[id] = { prereq ids to hand in first },
-- rescue[pre] = { name = first quest it unlocks, ids = { quests it unlocks } }.
-- Whether a rescued quest is worth running back for is Speed's call (it becomes a
-- candidate like any other untaken quest; its value includes what it unlocks).
local function findBlocked(selected, Game, prevRescue, avoid)
  local coming, skippedQA, accepts = {}, {}, {}
  for id in pairs(Game.LogQuests and Game.LogQuests() or {}) do coming[id] = true end
  for _, g in ipairs(selected) do
    for _, step in ipairs(g.steps) do
      for _, q in ipairs(step.quests) do
        if q.state == "todo" then
          if q.kind == "QT" then coming[q.id] = true end
          if q.kind == "QA" then accepts[#accepts + 1] = q end
        elseif q.state == "skip" and q.kind == "QA" and RESCUABLE[q.reason] then
          skippedQA[q.id] = true
        end
      end
    end
  end
  local blocked, after, rescue = {}, {}, {}
  for id, v in pairs(prevRescue or {}) do rescue[id] = v end
  local changed = true
  while changed do
    changed = false
    for _, q in ipairs(accepts) do
      local id = q.id
      if not blocked[id] and not Game.LogQuest(id) and Game.MissingPre then
        local miss = Game.MissingPre(id)
        if miss then
          local wait, ok, why = {}, true, nil
          local function usable(p)
            if coming[p] and not blocked[p] then return true end
            if skippedQA[p] and not blocked[p] and not (Game.MissingPre(p)) then
              local r = rescue[p] or { name = Game.QuestName(id, q.name), ids = {} }
              rescue[p] = r
              local has = false
              for _, x in ipairs(r.ids) do if x == id then has = true end end
              if not has then r.ids[#r.ids + 1] = id end
              return true
            end
            return false
          end
          if miss.any then
            local one
            for _, p in ipairs(miss.any) do if usable(p) then one = p break end end
            if one then wait[#wait + 1] = one else ok = false; why = miss.any[1] end
          end
          for _, p in ipairs(miss.all or {}) do
            if usable(p) then wait[#wait + 1] = p else ok = false; why = why or p end
          end
          if ok then
            after[id] = wait
          else
            blocked[id] = "requires first: " .. Game.QuestName(why)
              .. ((avoid and avoid[why]) and ", not worth the detour" or "")
            coming[id] = nil
            changed = true
          end
        end
      end
    end
  end
  return blocked, after, rescue
end

local PASSIVE = { fly = true, hearth = true, sethearth = true, fp = true, ["goto"] = true }

-- Run the whole sync. Returns a result table for the UI.
function S.Run(guides, Game, store)
  local player = Game.Player()
  local later = store.later or {}
  local sticky = store.sticky or {}
  local avoid = store.avoid or {}
  local group = store.group and true or false
  local selected = S.SelectGuides(guides, player, Game)
  local ctx = { later = later, avoid = avoid, group = group, notNow = store.notNow, postpone = store.postpone,
                dungeonYes = store.dungeonYes, blocked = {}, rescue = {} }
  local logN = Game.LogCount and Game.LogCount() or 0
  local logMax = Game.LogMax and Game.LogMax() or 20
  ctx.logFull = logN >= logMax
  ctx.logN, ctx.logMax = logN, logMax

  local result = S.RunPasses(selected, player, Game, ctx, sticky, avoid, store)
  -- TUG has nothing left for you: quests from parts you outgrew come back (gray ones stay
  -- out), so the route offers the XP still there before it says to grind
  if #result.queue == 0 then
    local old = false
    for _, g in ipairs(selected) do
      if g.outgrown then old = true end
    end
    if old then
      ctx.keepOld = true
      ctx.blocked, ctx.rescue = {}, {}
      result = S.RunPasses(selected, player, Game, ctx, sticky, avoid, store)
      result.keptOld = true
    end
  end
  return result
end

function S.RunPasses(selected, player, Game, ctx, sticky, avoid, store)
  local logN, logMax = ctx.logN, ctx.logMax
  -- pass 1: quest steps and checkable steps. Run again when prerequisites change
  -- the picture (a follow-up you can't reach, or an old quest that opens a good one).
  local after = {}
  for round = 1, 3 do
    ctx.skippedIds = {}  -- questID -> reason, so later steps of a skipped quest are skipped too
    S.Pass1(selected, player, Game, ctx, sticky)
    local blocked, aft, rescue = findBlocked(selected, Game, ctx.rescue, avoid)
    after = aft
    local same = true
    for k in pairs(blocked) do if not ctx.blocked[k] then same = false end end
    for k in pairs(rescue) do if not ctx.rescue[k] then same = false end end
    if same then break end
    for k, v in pairs(blocked) do ctx.blocked[k] = v end
    for k, v in pairs(rescue) do ctx.rescue[k] = v end
  end
  -- the router hands in a prerequisite before taking what it unlocks
  for _, g in ipairs(selected) do
    for _, step in ipairs(g.steps) do
      for _, q in ipairs(step.todoQuests or {}) do
        if q.kind == "QA" then q.after = after[q.id] end
      end
    end
  end

  S.Pass2(selected)
  local result = S.Collect(selected, player, Game, store.guideFrom)
  result.rescue = ctx.rescue
  if ctx.logFull then
    -- quests in your log that no step left in the route does anything with: the ones to drop
    local used = {}
    for _, g in ipairs(selected) do
      for _, step in ipairs(g.steps) do
        if step.status == "todo" then
          for _, q in ipairs(step.todoQuests or {}) do used[q.id] = true end
        end
      end
    end
    local idle = {}
    for id in pairs(Game.LogQuests and Game.LogQuests() or {}) do
      if not used[id] then idle[#idle + 1] = id end
    end
    table.sort(idle)
    result.logFull = { count = logN, max = logMax, idle = idle }
  end
  return result
end

function S.Pass1(selected, player, Game, ctx, sticky)
  local skippedIds = ctx.skippedIds
  for _, g in ipairs(selected) do
    local outgrown = g.maxLevel ~= nil and player.level >= g.maxLevel + 2
    -- keepOld: its quests count again, but its flights, walks and grind steps stay done
    g.outgrown = outgrown and not ctx.keepOld
    g.old = outgrown and ctx.keepOld or nil
    for _, step in ipairs(g.steps) do
      step.status, step.reason, step.behind, step.todoQuests, step.early, step.leftover = nil, nil, nil, nil, nil, nil
      if not applies(step, player) then
        step.status = "na"
      elseif #step.quests > 0 then
        local allDone, anyTodo, reason, behind = true, false, nil, false
        local todo = {}
        for _, q in ipairs(step.quests) do
          q.unlocks, q.minLevel, q.after = nil, nil, nil
          local st, why, isBehind = questState(q, g, player, Game, ctx)
          q.state, q.reason = st, why
          if st == "skip" and q.kind == "QA" then skippedIds[q.id] = why end
          if st ~= "done" then allDone = false end
          if st == "todo" then
            anyTodo = true
            todo[#todo + 1] = q
            if isBehind then behind = true end
          end
          if st == "skip" then reason = reason or why end
        end
        step.todoQuests = todo
        if allDone then step.status = "done"
        elseif anyTodo then step.status = "todo"; step.behind = behind
        else step.status = "skip"; step.reason = reason end
        if step.status == "todo" and step.optional and not step.behind then
          local inLog = false
          for _, q in ipairs(todo) do if Game.LogQuest(q.id) or q.unlocks then inLog = true end end
          if not inLog then
            step.status, step.reason = "skip", "optional"
            for _, q in ipairs(todo) do
              q.state, q.reason = "skip", "optional"
              if q.kind == "QA" then skippedIds[q.id] = "optional" end
            end
          end
        end
      elseif step.kind == "xp" then
        local lvl = math.floor(step.xp or 0)
        local frac = (step.xp or 0) - lvl
        local reached = player.level > lvl or (player.level == lvl and (frac == 0 or player.xp / math.max(1, player.xpMax) >= frac))
        step.status = reached and "done" or ((g.outgrown or g.old) and "skip" or "todo")
      elseif step.kind == "buy" then
        if Game.ItemCount(step.item.id) >= (step.item.count or 1) then step.status = "done" end
      end
      if sticky[step.key] and step.status ~= "done" and #step.quests == 0 then step.status = "done" end
    end
  end
end

-- pass 2: steps the game can't confirm (fly, hearth, flight path, walk somewhere, buy)
-- count as done once the next quest step after them is done or skipped.
function S.Pass2(selected)
  for _, g in ipairs(selected) do
    local nextQuestStatus = nil
    local allQuestsSettled = true
    for _, step in ipairs(g.steps) do
      if #step.quests > 0 and step.status == "todo" then allQuestsSettled = false end
    end
    for i = #g.steps, 1, -1 do
      local step = g.steps[i]
      if #step.quests > 0 and step.status ~= "na" then
        nextQuestStatus = step.status
      elseif step.status == nil then
        if g.outgrown or g.old then
          step.status = "skip"
        elseif nextQuestStatus == "done" or nextQuestStatus == "skip" then
          step.status = "done"
        elseif nextQuestStatus == nil and allQuestsSettled then
          step.status = "done"
        else
          step.status = "todo"
        end
      end
    end
  end
end

-- Do steps made for hand-ins of unfinished quests (kept, so their keys and tables stay)
local madeDo = {}
-- a "do" step made from a TUG step (key = that step's key .. ":do"), for the group's shared order
function S.MadeDo(key) return madeDo[key] end

-- collect what the UI needs
-- from = name of a guide part you picked: the route starts there. Earlier parts only keep
-- the steps for quests already in your log.
function S.Collect(selected, player, Game, from)
  local result = { player = player, guides = selected, upcoming = {}, behind = {}, skipped = {},
                   queue = {}, behindSteps = {}, doneSteps = 0, totalSteps = 0 }
  local seenSkip, seenBehind = {}, {}
  local fromIndex
  for gi, g in ipairs(selected) do if from and g.name == from then fromIndex = gi end end
  result.picked = fromIndex and from or nil
  local function inLog(step)
    for _, q in ipairs(step.todoQuests or {}) do if Game.LogQuest(q.id) then return true end end
    return false
  end
  -- quests the picked part works on: their earlier "Take" steps stay (TUG takes some
  -- quests one part early, e.g. Redridge quests at the end of 20-22). Only the picked
  -- part: a quest a much later part hands in (A Watchful Eye in Elwynn, handed in at
  -- 26-27) would otherwise send you back across the map right now.
  local neededLater = {}
  if fromIndex then
    for gi = fromIndex, fromIndex do
      for _, step in ipairs(selected[gi].steps) do
        if step.status == "todo" then
          for _, q in ipairs(step.todoQuests or {}) do neededLater[q.id] = true end
        end
      end
    end
  end
  local function needed(step)
    for _, q in ipairs(step.todoQuests or {}) do if neededLater[q.id] then return true end end
    return false
  end
  -- ...and the quests those need first (Show of Force needs Encroaching Gnolls handed in)
  if fromIndex then
    local grew = true
    while grew do
      grew = false
      for gi = 1, fromIndex - 1 do
        for _, step in ipairs(selected[gi].steps) do
          if step.status == "todo" and needed(step) then
            for _, q in ipairs(step.todoQuests or {}) do
              for _, p in ipairs(q.after or {}) do
                if not neededLater[p] then neededLater[p] = true; grew = true end
              end
            end
          end
        end
      end
    end
  end
  local droppedTake = {}
  if fromIndex then
    for gi = 1, fromIndex - 1 do
      for _, step in ipairs(selected[gi].steps) do
        if step.status == "todo" then step.early = true end  -- kept from before the picked part
        if step.status == "todo" and not inLog(step) and not needed(step) then
          step.status, step.reason = "skip", "before the guide part you picked"
          for _, q in ipairs(step.todoQuests or {}) do if q.kind == "QA" then droppedTake[q.id] = true end end
        end
      end
    end
  end
  -- a quest whose Take left the route (and that isn't in your log, done, or taken again
  -- later in TUG) can't be done or handed in: its later steps go too
  local function dropOrphans(dropped, why)
    if not next(dropped) then return end
    local takeLater = {}
    for _, g in ipairs(selected) do
      for _, step in ipairs(g.steps) do
        if step.status == "todo" then
          for _, q in ipairs(step.todoQuests or {}) do if q.kind == "QA" then takeLater[q.id] = true end end
        end
      end
    end
    for _, g in ipairs(selected) do
      for _, step in ipairs(g.steps) do
        if step.status == "todo" and step.todoQuests then
          local keep = {}
          for _, q in ipairs(step.todoQuests) do
            if q.kind ~= "QA" and dropped[q.id] and not takeLater[q.id]
                and not Game.LogQuest(q.id) and not Game.IsCompleted(q.id) then
              q.state, q.reason = "skip", why
            else
              keep[#keep + 1] = q
            end
          end
          if #keep < #step.todoQuests then
            step.todoQuests = keep
            if #keep == 0 then step.status, step.reason = "skip", why end
          end
        end
      end
    end
  end
  dropOrphans(droppedTake, "not taken (before the guide part you picked)")
  -- safety net: a "Take" whose prerequisite will never be handed in (not done, not in the
  -- log, no hand-in step left in the route) can't be taken, so it leaves the route.
  -- (The router puts the hand-in first, so it may come later in TUG's order.)
  local handIn, cantTake = {}, {}
  for id in pairs(Game.LogQuests and Game.LogQuests() or {}) do handIn[id] = true end
  for _, g in ipairs(selected) do
    for _, step in ipairs(g.steps) do
      if step.status == "todo" then
        for _, q in ipairs(step.todoQuests or {}) do if q.kind == "QT" then handIn[q.id] = true end end
      end
    end
  end
  for _, g in ipairs(selected) do
    for _, step in ipairs(g.steps) do
      if step.status == "todo" and step.todoQuests then
        local keep, why = {}, nil
        for _, q in ipairs(step.todoQuests) do
          local ok = true
          if q.kind == "QA" and q.after then
            for _, p in ipairs(q.after) do
              if not handIn[p] and not Game.IsCompleted(p) then
                ok = false
                why = "requires first: " .. Game.QuestName(p)
                q.state, q.reason = "skip", why
                cantTake[q.id] = true
              end
            end
          end
          if ok then keep[#keep + 1] = q end
        end
        if #keep < #step.todoQuests then
          step.todoQuests = keep
          if #keep == 0 then step.status, step.reason = "skip", why end
        end
      end
    end
  end
  dropOrphans(cantTake, "can't take it yet (requires a quest that isn't on the route)")
  -- and in general: a Do or Turn-in for a quest you don't have, haven't done, and that the
  -- route never takes (its Take was in an older part, or you skipped it) can't happen
  local notHad = {}
  for _, g in ipairs(selected) do
    for _, step in ipairs(g.steps) do
      if step.status == "todo" then
        for _, q in ipairs(step.todoQuests or {}) do
          if q.kind ~= "QA" and not Game.LogQuest(q.id) and not Game.IsCompleted(q.id) then notHad[q.id] = true end
        end
      end
    end
  end
  -- the Take is only held back by a full log: its steps wait too (not a skip)
  local held = {}
  for _, g in ipairs(selected) do
    for _, step in ipairs(g.steps) do
      for _, q in ipairs(step.quests) do
        if q.kind == "QA" and q.reason == LOG_FULL and notHad[q.id] then held[q.id] = true; notHad[q.id] = nil end
      end
    end
  end
  dropOrphans(held, LOG_FULL)
  dropOrphans(notHad, "not in your quest log")
  local ordered, firstGi = {}, nil
  -- quests the route still has a Do step for
  local hasDo = {}
  for _, g in ipairs(selected) do
    for _, step in ipairs(g.steps) do
      if step.status == "todo" then
        for _, q in ipairs(step.todoQuests or {}) do if q.kind == "QC" then hasDo[q.id] = true end end
      end
    end
  end
  -- a hand-in for a quest in your log that isn't finished, and that the guide has no Do step
  -- for (TUG says "loot the box upstairs" in plain text): a Do step of its own comes first,
  -- with TUG's tips, so the route doesn't send you to hand in a quest you can't hand in yet
  local function needsDo(step)
    local out = {}
    if step.kind ~= "turnin" then return out end
    for _, q in ipairs(step.todoQuests or {}) do
      local lq = Game.LogQuest(q.id)
      if q.kind == "QT" and not hasDo[q.id] and lq and not lq.complete and #(lq.objectives or {}) > 0 then
        out[#out + 1] = q
      end
    end
    return out
  end
  -- Follow the part you're in: steps still left in parts you've already outgrown (a hand-in
  -- TUG put in an old part, an old quest still in your log) are leftovers. They don't lead
  -- the route; Router.Defer makes them "on the way" unless a quest on the route needs them.
  local liveGi
  if not fromIndex then
    for gi, g in ipairs(selected) do
      local old = g.maxLevel ~= nil and player.level > g.maxLevel
      if not old then
        for _, step in ipairs(g.steps) do
          if step.status == "todo" and not step.behind then liveGi = gi break end
        end
      end
      if liveGi then break end
    end
  end
  for gi, g in ipairs(selected) do
    for _, step in ipairs(g.steps) do
      if step.status ~= "na" then
        result.totalSteps = result.totalSteps + 1
        if step.status == "done" then result.doneSteps = result.doneSteps + 1 end
      end
      if step.status == "todo" and step.behind then
        result.behindSteps[#result.behindSteps + 1] = step
        for _, q in ipairs(step.todoQuests or {}) do
          if not seenBehind[q.id] then
            seenBehind[q.id] = true
            result.behind[#result.behind + 1] = { step = step, quest = q }
          end
        end
      elseif step.status == "todo" then
        -- a part you're already above: its far hand-ins can wait (Router.Defer)
        step.oldPart = (g.maxLevel ~= nil and player.level > g.maxLevel) or nil
        step.leftover = (liveGi ~= nil and gi < liveGi) or nil
        for _, q in ipairs(needsDo(step)) do
          local key = step.key .. ":do"
          local d = madeDo[key]
          if not d then
            local qc = { id = q.id, kind = "QC", name = q.name }
            d = { key = key, kind = "do", quests = { qc }, todoQuests = { qc }, guide = g,
                  index = step.index, notes = step.notes, made = true }
            madeDo[key] = d
          end
          d.status, d.oldPart, d.leftover = "todo", step.oldPart, step.leftover
          hasDo[q.id] = true
          ordered[#ordered + 1] = { step = d, g = g, gi = gi }
        end
        ordered[#ordered + 1] = { step = step, g = g, gi = gi }
        firstGi = firstGi or gi
      elseif step.status == "skip" and #step.quests > 0 and step.reason ~= "Later" and step.reason ~= LOG_FULL
          and (not firstGi or gi <= firstGi) then
        for _, q in ipairs(step.quests) do
          if q.state == "skip" and q.reason ~= "optional" and q.reason ~= LOG_FULL and not seenSkip[q.id] then
            seenSkip[q.id] = true
            result.skipped[#result.skipped + 1] = { step = step, quest = q, reason = q.reason }
          end
        end
      end
    end
  end

  -- a Do or Turn-in for a quest you don't have yet waits for its Take (TUG hands in a
  -- quest or two a part before it takes them); the router only keeps that order nearby
  local takeAt = {}
  for i, o in ipairs(ordered) do
    for _, q in ipairs(o.step.todoQuests or {}) do
      if q.kind == "QA" and not takeAt[q.id] then takeAt[q.id] = i end
    end
  end
  local waitFor = {}
  for i, o in ipairs(ordered) do
    local at
    for _, q in ipairs(o.step.todoQuests or {}) do
      local t = q.kind ~= "QA" and takeAt[q.id]
      if t and t > i and not Game.LogQuest(q.id) and not Game.IsCompleted(q.id) then
        at = math.max(at or 0, t)
      end
    end
    if at then
      waitFor[at] = waitFor[at] or {}
      table.insert(waitFor[at], o)
      o.moved = true
    end
  end
  local final = {}
  for i, o in ipairs(ordered) do
    if not o.moved then final[#final + 1] = o end
    for _, w in ipairs(waitFor[i] or {}) do final[#final + 1] = w end
  end
  for _, o in ipairs(final) do
    if #result.queue < 60 then result.queue[#result.queue + 1] = o.step end
    if not result.current then
      result.current, result.guide, result.guideIndex = o.step, o.g, o.gi
    elseif #result.upcoming < 8 then
      result.upcoming[#result.upcoming + 1] = o.step
    end
  end

  -- steps left in the current guide part
  if result.guide then
    local left = 0
    for _, step in ipairs(result.guide.steps) do if step.status == "todo" and not step.behind then left = left + 1 end end
    result.leftInGuide = left
  end

  return result
end

-- Human readable label for a step (Swedish).
local VERB = { accept = "Take", ["do"] = "Do", turnin = "Turn in" }

-- Quest chains where every part has the same name ("Raene's Cleansing"): which part this is,
-- in the order the parts first show up in TUG. nil when the name is used once.
local partCache = {}
function S.Part(id, name, Game)
  local cached = partCache[id]
  if cached ~= nil then return cached or nil end
  if not (name and SF.guides) then return nil end
  local ids, seen = {}, {}
  for _, g in ipairs(SF.guides) do
    for _, step in ipairs(g.steps or {}) do
      for _, q in ipairs(step.quests or {}) do
        if not seen[q.id] then
          seen[q.id] = true
          if Game.QuestName(q.id, q.name) == name then ids[#ids + 1] = q.id end
        end
      end
    end
  end
  for i, qid in ipairs(ids) do partCache[qid] = (#ids > 1) and i or false end
  if partCache[id] == nil then partCache[id] = false end
  return partCache[id] or nil
end
function S.ResetParts() partCache = {} end

function S.Label(step, Game)
  local k = step.kind
  if VERB[k] then
    local qs = (step.todoQuests and #step.todoQuests > 0) and step.todoQuests or step.quests
    local first = Game.QuestName(qs[1].id, qs[1].name)
    local n = S.Part(qs[1].id, first, Game)
    if n then first = first .. " (part " .. n .. ")" end
    if #qs == 1 then return VERB[k] .. ": " .. first end
    return VERB[k] .. ": " .. first .. " + " .. (#qs - 1) .. " more"
  elseif k == "fly" then return "Fly to " .. (step.fly or "")
  elseif k == "voyage" then
    local v = step.voyage or {}
    return (v.kind == "zeppelin" and "Take the zeppelin to " or "Take the boat to ") .. (v.to or "?")
  elseif k == "hearth" then
    local cd = Game.HearthCooldown and Game.HearthCooldown() or 0
    if cd > 0 then return string.format("Hearthstone (ready in %d min)", math.ceil(cd / 60)) end
    return "Use hearthstone"
  elseif k == "sethearth" then return "Set hearth here"
  elseif k == "fp" then return "Get the flight path" .. ((step.loc and step.loc.zone) and (" in " .. step.loc.zone) or "")
  elseif k == "buy" then
    local n = Game.ItemName(step.item.id, step.item.name)
    return "Buy: " .. n .. ((step.item.count or 1) > 1 and (" x" .. step.item.count) or "")
  elseif k == "xp" then
    if step.grind then
      return string.format("Grind: %s (lvl %d) to level %s", step.grind.name, step.grind.level, tostring(step.xp))
    end
    return "Grind to level " .. tostring(step.xp)
  elseif k == "goto" then
    if step.plain and step.plain ~= "" then return step.plain end
    return string.format("Go to %s %.0f, %.0f", step.loc.zone or "", step.loc.x, step.loc.y)
  end
  return step.plain or ""
end

S.PASSIVE = PASSIVE
return S
