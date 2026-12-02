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
local OUTGROWN = "du har växt ur den här delen"
local GRAY = "grå quest, ger nästan ingen XP"
-- skipped for one of these, a quest is still done if it unlocks something worth it
local RESCUABLE = { [OUTGROWN] = true, [GRAY] = true, valfri = true }

local function questState(q, guide, player, Game, ctx)
  local id = q.id
  local later, skippedIds, avoid, group = ctx.later, ctx.skippedIds, ctx.avoid, ctx.group
  -- "Senare" means "with friends": in a group those quests are back
  if later[id] and not group and not Game.IsCompleted(id) then return "skip", "Senare" end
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
  end

  if inLog then
    -- you have it: still to do, even if the guide part is old
    return "todo", nil, guide.outgrown
  end
  -- a prerequisite is neither done nor on the way: can't be taken
  if ctx.blocked[id] then return "skip", ctx.blocked[id] end
  if Game.ExclusiveDone(id) then return "skip", "du gjorde en alternativ quest" end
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
            blocked[id] = "kräver först: " .. Game.QuestName(why)
              .. ((avoid and avoid[why]) and ", som inte är värd omvägen" or "")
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
  local ctx = { later = later, avoid = avoid, group = group, blocked = {}, rescue = {} }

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
  local result = S.Collect(selected, player, Game)
  result.rescue = ctx.rescue
  return result
end

function S.Pass1(selected, player, Game, ctx, sticky)
  local skippedIds = ctx.skippedIds
  for _, g in ipairs(selected) do
    g.outgrown = g.maxLevel ~= nil and player.level >= g.maxLevel + 2
    for _, step in ipairs(g.steps) do
      step.status, step.reason, step.behind, step.todoQuests = nil, nil, nil, nil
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
            step.status, step.reason = "skip", "valfri"
            for _, q in ipairs(todo) do
              q.state, q.reason = "skip", "valfri"
              if q.kind == "QA" then skippedIds[q.id] = "valfri" end
            end
          end
        end
      elseif step.kind == "xp" then
        local lvl = math.floor(step.xp or 0)
        local frac = (step.xp or 0) - lvl
        local reached = player.level > lvl or (player.level == lvl and (frac == 0 or player.xp / math.max(1, player.xpMax) >= frac))
        step.status = reached and "done" or (g.outgrown and "skip" or "todo")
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
        if g.outgrown then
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

-- collect what the UI needs
function S.Collect(selected, player, Game)
  local result = { player = player, guides = selected, upcoming = {}, behind = {}, skipped = {},
                   queue = {}, behindSteps = {}, doneSteps = 0, totalSteps = 0 }
  local seenSkip, seenBehind = {}, {}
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
        if #result.queue < 60 then result.queue[#result.queue + 1] = step end
        if not result.current then
          result.current = step
          result.guide = g
          result.guideIndex = gi
        elseif #result.upcoming < 8 then
          result.upcoming[#result.upcoming + 1] = step
        end
      elseif step.status == "skip" and #step.quests > 0 and step.reason ~= "Senare"
          and (not result.guideIndex or gi <= result.guideIndex) then
        for _, q in ipairs(step.quests) do
          if q.state == "skip" and q.reason ~= "valfri" and not seenSkip[q.id] then
            seenSkip[q.id] = true
            result.skipped[#result.skipped + 1] = { step = step, quest = q, reason = q.reason }
          end
        end
      end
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
local VERB = { accept = "Ta", ["do"] = "Gör", turnin = "Lämna in" }

function S.Label(step, Game)
  local k = step.kind
  if VERB[k] then
    local qs = (step.todoQuests and #step.todoQuests > 0) and step.todoQuests or step.quests
    local first = Game.QuestName(qs[1].id, qs[1].name)
    if #qs == 1 then return VERB[k] .. ": " .. first end
    return VERB[k] .. ": " .. first .. " + " .. (#qs - 1) .. " till"
  elseif k == "fly" then return "Flyg till " .. (step.fly or "")
  elseif k == "hearth" then
    local cd = Game.HearthCooldown and Game.HearthCooldown() or 0
    if cd > 0 then return string.format("Hearthstone (redo om %d min)", math.ceil(cd / 60)) end
    return "Använd hearthstone"
  elseif k == "sethearth" then return "Sätt hearth här"
  elseif k == "fp" then return "Ta flygvägen" .. ((step.loc and step.loc.zone) and (" i " .. step.loc.zone) or "")
  elseif k == "buy" then
    local n = Game.ItemName(step.item.id, step.item.name)
    return "Köp: " .. n .. ((step.item.count or 1) > 1 and (" x" .. step.item.count) or "")
  elseif k == "xp" then
    if step.grind then
      return string.format("Grinda: %s (lvl %d) till level %s", step.grind.name, step.grind.level, tostring(step.xp))
    end
    return "Grinda till level " .. tostring(step.xp)
  elseif k == "goto" then
    if step.plain and step.plain ~= "" then return step.plain end
    return string.format("Gå till %s %.0f, %.0f", step.loc.zone or "", step.loc.x, step.loc.y)
  end
  return step.plain or ""
end

S.PASSIVE = PASSIVE
return S
