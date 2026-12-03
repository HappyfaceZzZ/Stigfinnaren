-- Insights: what Stigfinnaren pulls in from your other addons, plus a few things only
-- it can tell you.
--  * GearQuestForever: quests that reward a gear upgrade you are hunting get a "gear"
--    chip, and the speed check never skips them
--  * OneForAll / Attune: a dungeon that fits your level, when you have a group for it,
--    with its quests (Attune: done, in your log, still to pick up and where)
--  * Attune: route steps whose quest leads to a dungeon quest get a "<dungeon> quest" chip
--  * unspent talent points (and where your talent plan is: AllClassPlan / OneForAll)
--  * rested XP: a good place to stop when you are resting after a long session
--  * the group: wait for someone who is dead or offline
-- Pure helpers are tested offline; the WoW side reads the other addons' globals.
local _, SF = ...
SF = SF or {}
local I = {}
SF.Insights = I

I.REST_AFTER = 45 * 60   -- the "good place to stop" card after this long a session (s)
I.DUNGEON_GROUP = 3      -- a dungeon card only with at least this many in the group

-- GearQuestForever: quest id -> item you hunt. hunts = { [entryId] = record },
-- entry(id) -> catalog entry, quest(entry) -> reward quest id
function I.GearQuests(hunts, entry, quest)
  local out = {}
  for id in pairs(hunts or {}) do
    local e = entry(id)
    local q = e and quest(e)
    if q then out[q] = e.itemName or e.name or e.questName or "upgrade" end
  end
  return out
end

-- OneForAll: the dungeon for your level and side. "18-23" levels; faction "Alliance".
-- prefer = { [I.Key(name)] = true }: dungeons the route is heading for win over the rest.
function I.Dungeon(list, level, faction, ignore, prefer)
  local best
  for _, d in ipairs(list or {}) do
    local lo, hi = tostring(d.level or ""):match("(%d+)%s*%-%s*(%d+)")
    lo, hi = tonumber(lo) or d.minLevel, tonumber(hi) or d.maxLevel
    local side = d.territory or d.side or "Contested"
    local ours = side == "Contested" or side == faction or d.openToBoth
    if lo and hi and ours and level >= lo and level <= hi and not (ignore and ignore[d.name]) then
      -- the one you are most in the middle of
      local mid = math.abs(level - (lo + hi) / 2)
      local preferred = prefer and prefer[I.Key(d.name)] or false
      if preferred then mid = mid - 1000 end
      if not best or mid < best.mid then
        best = { name = d.name, lo = lo, hi = hi, area = d.area, mid = mid, source = d.source, preferred = preferred }
      end
    end
  end
  return best
end

-- "The Deadmines" and "Deadmines" are the same dungeon
function I.Key(name)
  return (tostring(name or ""):lower():gsub("^the%s+", ""):gsub("[^%w]", ""))
end

-- Attune's dungeon quests. attunes = Attune_Data.attunes, steps = Attune_Data.steps,
-- group = the name Attune gives its dungeon group. Returns
--  list: { { name, key, level = "17-26", territory, source, quests = { { id, where } } } }
--        (quests = the ones you pick up for the dungeon, its "Pick Up" steps)
--  byQuest: quest id -> dungeon name, for those and the quests leading up to them
function I.AttuneDungeons(attunes, steps, faction, group)
  local list, byId, byQuest = {}, {}, {}
  for _, a in ipairs(attunes or {}) do
    local side = a.FACTION == "Both" and "Contested" or a.FACTION
    if a.GROUP == group and (side == "Contested" or side == faction) and a.LEVELS then
      local d = { name = a.NAME, key = I.Key(a.NAME), level = a.LEVELS, territory = side, source = "Attune", quests = {} }
      list[#list + 1] = d
      byId[a.ID] = d
    end
  end
  for _, st in ipairs(steps or {}) do
    local d = byId[st.ID_ATTUNE]
    local id = tonumber(st.ID_WOWHEAD)
    if d and id and id > 0 and (st.TYPE == "Pick Up" or st.TYPE == "Quest" or st.TYPE == "Turn In") then
      byQuest[id] = byQuest[id] or d.name
      if st.TYPE == "Pick Up" then
        local seen = false
        for _, q in ipairs(d.quests) do if q.id == id then seen = true end end
        if not seen then d.quests[#d.quests + 1] = { id = id, where = st.LOCATION } end
      end
    end
  end
  return list, byQuest
end

-- How far you are with a dungeon's quests: { done, log, todo = { { id, where } } }
function I.QuestStatus(quests, done, inLog)
  local out = { done = 0, log = 0, todo = {} }
  for _, q in ipairs(quests or {}) do
    if done(q.id) then out.done = out.done + 1
    elseif inLog(q.id) then out.log = out.log + 1
    else out.todo[#out.todo + 1] = q end
  end
  return out
end

-- "Quests: 2 in your log, 1 to pick up in Stormwind City" (nil when nothing is left)
function I.QuestLine(st)
  if not st then return nil end
  local parts = {}
  if st.log > 0 then parts[#parts + 1] = st.log .. " in your log" end
  if #st.todo > 0 then
    local where, seen = {}, {}
    for _, q in ipairs(st.todo) do
      if q.where and q.where ~= "" and not seen[q.where] then seen[q.where] = true; where[#where + 1] = q.where end
    end
    parts[#parts + 1] = #st.todo .. " to pick up" .. (#where > 0 and (" in " .. table.concat(where, ", ")) or "")
  end
  if #parts == 0 then return nil end
  return "Quests: " .. table.concat(parts, ", ")
end

-- Group members to wait for: { { name, dead, offline } } -> names with why
function I.Waits(members)
  local out = {}
  for _, m in ipairs(members or {}) do
    if m.offline then out[#out + 1] = { name = m.name, why = "offline" }
    elseif m.dead then out[#out + 1] = { name = m.name, why = "dead" } end
  end
  return out
end

-- Cards. o = { waits, dungeon, talents = { points, plan }, rest = { rested, xpMax } }
function I.Cards(o)
  local out = {}
  if o.waits and #o.waits > 0 then
    local parts = {}
    for _, w in ipairs(o.waits) do parts[#parts + 1] = w.name .. " is " .. w.why end
    out[#out + 1] = { id = "wait", kind = "chore", title = "Wait for " .. o.waits[1].name ..
      (#o.waits > 1 and (" and " .. (#o.waits - 1) .. " more") or ""),
      text = table.concat(parts, ", ") .. ". Don't pull the next mobs yet." }
  end
  if o.dungeon then
    local d = o.dungeon
    local quests = I.QuestLine(d.status)
    out[#out + 1] = { id = "dungeon", kind = "chore", title = "Dungeon for your group: " .. d.name,
      text = string.format("Levels %d-%d%s. %s (from %s).", d.lo, d.hi, d.area and (", " .. d.area) or "",
        quests or "Good XP and gear while you are grouped", d.source or "OneForAll") }
  end
  if o.talents and o.talents.points > 0 then
    local n = o.talents.points
    out[#out + 1] = { id = "talents", kind = "chore",
      title = string.format("%d unspent talent point%s", n, n == 1 and "" or "s"),
      text = o.talents.plan and ("Your talent plan is in " .. o.talents.plan .. ".") or "Press N to spend them." }
  end
  if o.rest then
    local num = SF.Num or tostring
    local per = math.floor((o.rest.xpMax or 0) * 0.05 + 0.5)
    out[#out + 1] = { id = "rest", kind = "chore", title = "A good place to stop",
      text = string.format("You are resting here. Logging out here earns rested XP: about %s per 8 hours%s.",
        num(per), (o.rest.rested or 0) > 0 and (" (you have " .. num(o.rest.rested) .. " now)") or "") }
  end
  return out
end

-- WoW side ------------------------------------------------------------------------
if not CreateFrame then return I end   -- loaded outside the game (tests)

local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
local function loaded(name) return isLoaded and isLoaded(name) and true or false end

-- quest id -> hunted item, from GearQuestForever (re-read every 30 s at most)
local gearCache, gearAt = {}, -1000
function I.Gear()
  local now = GetTime()
  if now - gearAt < 30 then return gearCache end
  gearAt = now
  local GQ, char = rawget(_G, "GQ"), rawget(_G, "GearQuestForeverCharDB")
  if not (loaded("GearQuestForever") and type(GQ) == "table" and type(GQ.Data) == "table"
          and type(char) == "table" and type(char.hunts) == "table") then
    gearCache = {}
    return gearCache
  end
  local D = GQ.Data
  local ok, map = pcall(I.GearQuests, char.hunts,
    function(id) local ok2, e = pcall(D.GetEntryById, D, id); return ok2 and e or nil end,
    function(e) local ok2, q = pcall(D.RewardQuestId, D, e); return ok2 and q or nil end)
  gearCache = ok and map or {}
  return gearCache
end

-- Attune's dungeons and dungeon quests (its data doesn't change while playing: read once)
local attuneList, attuneByQuest
function I.Attune()
  if attuneList then return attuneList, attuneByQuest end
  local data, lang = rawget(_G, "Attune_Data"), rawget(_G, "AttuneLang")
  if not (loaded("Attune") and type(data) == "table" and type(data.attunes) == "table"
          and type(data.steps) == "table") then
    return {}, {}
  end
  local okGroup, group = pcall(function() return lang and lang["DUNGEONS"] end)
  local ok, list, byQuest = pcall(I.AttuneDungeons, data.attunes, data.steps, UnitFactionGroup("player"),
                                  okGroup and group or "Dungeons")
  if not ok then return {}, {} end
  attuneList, attuneByQuest = list, byQuest
  return list, byQuest
end

function I.ResetAttune() attuneList, attuneByQuest = nil, nil end   -- tests

-- quest id -> dungeon name (Attune), for the chip on route steps
function I.QuestDungeon()
  local _, byQuest = I.Attune()
  return byQuest
end

-- done(id), inLog(id): from Game
-- prefer: dungeons the next steps' quests lead to (Attune), see I.Dungeon
function I.DungeonNow(level, groupSize, ignore, done, inLog, prefer)
  if groupSize < I.DUNGEON_GROUP then return nil end
  local faction = UnitFactionGroup("player")
  local attune = I.Attune()
  local ofa = loaded("OneForAll") and rawget(_G, "OneForAll")
  local best
  if type(ofa) == "table" and type(ofa.DUNGEONS) == "table" then
    best = I.Dungeon(ofa.DUNGEONS, level, faction, ignore, prefer)
    if best then best.source = "OneForAll" end
  end
  if (not best or (prefer and next(prefer) and not best.preferred)) and #attune > 0 then
    local a = I.Dungeon(attune, level, faction, ignore, prefer)
    if a and (not best or a.preferred) then best = a end
  end
  if not best then return nil end
  -- its quests, from Attune
  for _, d in ipairs(attune) do
    if d.key == I.Key(best.name) then
      if done and inLog then best.status = I.QuestStatus(d.quests, done, inLog) end
      if best.source ~= "Attune" then best.source = best.source .. " and Attune" end
      break
    end
  end
  return best
end

function I.Talents()
  local points = UnitCharacterPoints and UnitCharacterPoints("player") or 0
  if not points or points <= 0 then return nil end
  local plan
  if loaded("AllClassPlan") then plan = "AllClassPlan (/acp)"
  elseif loaded("OneForAll") then plan = "OneForAll (/ofa)" end
  return { points = points, plan = plan }
end

function I.Party()
  local out = {}
  for i = 1, 4 do
    local unit = "party" .. i
    local name = UnitName(unit)
    if name and name ~= UNKNOWNOBJECT then
      out[#out + 1] = { name = name, dead = UnitIsDeadOrGhost and UnitIsDeadOrGhost(unit) or false,
                        offline = UnitIsConnected and not UnitIsConnected(unit) or false }
    end
  end
  return out
end

return I
