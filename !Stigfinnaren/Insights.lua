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
--  * the "From your addons" panel under Suggestions: your GearQuest hunts (and whether their
--    quest is on the route), the dungeon for your level, talent points and AllClassPlan's plan
-- Pure helpers are tested offline; the WoW side reads the other addons' globals.
local _, SF = ...
SF = SF or {}
local I = {}
SF.Insights = I

I.REST_AFTER = 45 * 60   -- the "good place to stop" card after this long a session (s)
I.DUNGEON_GROUP = 3      -- a dungeon card only with at least this many in the group

-- GearQuestForever keeps every hunt you ever picked; only the open ones count
-- (not "completed", not already obtained)
local function open(rec)
  if type(rec) ~= "table" then return rec ~= nil end
  return rec.status ~= "completed" and not rec.obtained
end

-- GearQuestForever: quest id -> item you hunt. hunts = { [entryId] = record },
-- entry(id) -> catalog entry, quest(entry) -> reward quest id
function I.GearQuests(hunts, entry, quest)
  local out = {}
  for id, rec in pairs(hunts or {}) do
    if open(rec) then
      local e = entry(id)
      local q = e and quest(e)
      if q then out[q] = e.itemName or e.name or e.questName or "upgrade" end
    end
  end
  return out
end

-- The open hunts, one per item: { { key, item, slot, level, name, quest } }, lowest level first.
-- A hunt's key is "gen:<class>:<item>:<slot>:<level>:<spec>:<side>"; entry/quest as above.
function I.Hunts(hunts, entry, quest)
  local out = {}
  for id, rec in pairs(hunts or {}) do
    if open(rec) then
      local item, slot, level = tostring(id):match("^%a+:[^:]*:(%d+):([^:]+):(%d+)")
      local e = entry and entry(id)
      out[#out + 1] = { key = tostring(id), item = tonumber(item), slot = slot, level = tonumber(level),
                        name = e and (e.itemName or e.name) or nil, quest = e and quest and quest(e) or nil }
    end
  end
  table.sort(out, function(a, b)
    if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) < (b.level or 0) end
    return a.key < b.key
  end)
  return out
end

-- Gear in your bags that is better for you than what you wear there. equipLoc -> the slot
-- (GearQuest's names) and the inventory slots it can go in.
I.SLOTS = {
  INVTYPE_HEAD = { "Head", { 1 } }, INVTYPE_NECK = { "Neck", { 2 } }, INVTYPE_SHOULDER = { "Shoulder", { 3 } },
  INVTYPE_CLOAK = { "Back", { 15 } }, INVTYPE_CHEST = { "Chest", { 5 } }, INVTYPE_ROBE = { "Chest", { 5 } },
  INVTYPE_WRIST = { "Wrist", { 9 } }, INVTYPE_HAND = { "Hands", { 10 } }, INVTYPE_WAIST = { "Waist", { 6 } },
  INVTYPE_LEGS = { "Legs", { 7 } }, INVTYPE_FEET = { "Feet", { 8 } }, INVTYPE_FINGER = { "Finger", { 11, 12 } },
  INVTYPE_TRINKET = { "Trinket", { 13, 14 } }, INVTYPE_WEAPON = { "MainHand", { 16 } },
  INVTYPE_WEAPONMAINHAND = { "MainHand", { 16 } }, INVTYPE_2HWEAPON = { "MainHand", { 16 }, two = true },
  INVTYPE_SHIELD = { "SecondaryHand", { 17 } }, INVTYPE_WEAPONOFFHAND = { "SecondaryHand", { 17 } },
  INVTYPE_HOLDABLE = { "SecondaryHand", { 17 } }, INVTYPE_RANGED = { "Ranged", { 18 } },
  INVTYPE_RANGEDRIGHT = { "Ranged", { 18 } }, INVTYPE_THROWN = { "Ranged", { 18 } },
}
I.UPGRADE_MIN = 3   -- % better before it's worth a card

-- items = { { bag, slot, id, link, equipLoc } }. o = {
--   worn(invSlot) -> link or nil, canEquip(id) -> bool, ignore = { [id] = true },
--   score(link, slotName) -> number (GearQuest; 0 or nil = not known yet),
--   change(link) -> { kind = "up"|"new"|..., pct } (OneForAll, when GearQuest can't score) }
-- Returns the best upgrade per slot, biggest first:
--   { { bag, slot, id, link, slotName, inv, pct, new = true when the slot is empty, vs, source } }
function I.BagUpgrades(items, o)
  local best = {}
  for _, it in ipairs(items or {}) do
    local def = it.equipLoc and I.SLOTS[it.equipLoc]
    if def and it.link and not (o.ignore and o.ignore[it.id]) and (not o.canEquip or o.canEquip(it.id)) then
      local slotName, up = def[1], nil
      local mine = o.score and o.score(it.link, slotName)
      if mine and mine > 0 then
        -- the weakest of the slots it can go in (rings, trinkets); a two-hander replaces both hands
        local worst, inv, vs, known = nil, nil, nil, true
        for _, s in ipairs(def[2]) do
          local w = o.worn(s)
          local ws = 0
          if w then ws = o.score(w, slotName) or 0; if ws <= 0 then known = false end end
          if def.two then
            local off = o.worn(17)
            if off then
              local os = o.score(off, "SecondaryHand") or 0
              if os <= 0 then known = false end
              ws = ws + os
            end
          end
          if not worst or ws < worst then worst, inv, vs = ws, s, w end
        end
        if known then
          if worst == 0 and not vs then
            up = { inv = inv, new = true, source = "GearQuest" }
          elseif worst > 0 and (mine / worst - 1) * 100 >= I.UPGRADE_MIN then
            up = { inv = inv, pct = (mine / worst - 1) * 100, vs = vs, source = "GearQuest" }
          end
        end
      elseif o.change then
        local c = o.change(it.link)
        if c and (c.kind == "up" or c.kind == "new") and (c.kind == "new" or (c.pct or 0) >= I.UPGRADE_MIN / 10) then
          local inv = def[2][1]
          for _, s in ipairs(def[2]) do if not o.worn(s) then inv = s end end
          up = { inv = inv, pct = c.pct, new = c.kind == "new", vs = o.worn(inv), source = "OneForAll", whole = true }
        end
      end
      if up then
        up.bag, up.slot, up.id, up.link, up.slotName = it.bag, it.slot, it.id, it.link, slotName
        local cur = best[slotName]
        local function rank(x) return x.new and 1e9 or (x.pct or 0) end
        if not cur or rank(up) > rank(cur) then best[slotName] = up end
      end
    end
  end
  local out = {}
  for _, u in pairs(best) do out[#out + 1] = u end
  table.sort(out, function(a, b)
    local ra, rb = a.new and 1e9 or (a.pct or 0), b.new and 1e9 or (b.pct or 0)
    if ra ~= rb then return ra > rb end
    return a.slotName < b.slotName
  end)
  return out
end

-- The card for the best one. spec = "Protection" (AllClassPlan) or nil.
function I.UpgradeCard(u, spec, wornName)
  if not u then return nil end
  local how
  if u.new then
    how = "Your " .. u.slotName:lower() .. " slot is empty."
  elseif u.whole then
    how = string.format("Better than your %s (+%.1f%% of your gear, %s).", wornName or u.slotName:lower(), u.pct or 0, u.source)
  else
    how = string.format("+%d%% over your %s by %s%s.", math.floor((u.pct or 0) + 0.5), wornName or u.slotName:lower(),
      u.source, spec and (" (" .. spec .. ")") or "")
  end
  return { id = "upgrade", kind = "ask", title = "Upgrade in your bags: " .. (u.name or u.link or "an item"),
           text = how .. " Equip it? No: not this one." }
end

-- The "From your addons" panel: one line per addon that has something for you now.
-- o = { hunts = { { name, slot, quest, where } }   where: "next" / "route" / "skipped: why" / "not in TUG"
--       dungeon = I.Dungeon result (+ status), talents = { points, plan, spec } }
-- Returns { { id, label, text, tip = { lines } } }
function I.Panel(o)
  local out = {}
  local hunts = o.hunts or {}
  if #hunts > 0 then
    local h = hunts[1]
    local where = h.where == "next" and "next on your route"
               or h.where == "route" and "on your route"
               or (h.where and h.where:match("^skipped")) and h.where
               or h.quest and "its quest isn't in TUG"
               or "not from a quest"
    local tip = {}
    for _, x in ipairs(hunts) do
      tip[#tip + 1] = string.format("%s%s: %s", x.name or ("item " .. tostring(x.item)), x.slot and (" (" .. x.slot .. ")") or "",
        x.where == "next" and "next on your route" or x.where == "route" and "on your route" or x.where or "not on the route")
    end
    tip[#tip + 1] = "Your hunts in GearQuest Forever (/gearquest)."
    out[#out + 1] = { id = "gear", label = "Gear",
      text = string.format("%s%s - %s%s", h.name or "an upgrade", h.slot and (" (" .. h.slot .. ")") or "", where,
        #hunts > 1 and string.format(" (+%d)", #hunts - 1) or ""),
      tip = tip }
  end
  local f = o.focus
  if f then
    local st = f.status
    local parts = {}
    if st and f.total and f.total > 0 then parts[#parts + 1] = string.format("%d of %d done", st.done, f.total) end
    if st and st.log > 0 then parts[#parts + 1] = st.log .. " in log" end
    if (f.steps or 0) > 0 then parts[#parts + 1] = f.steps .. " on your route" end
    local tip = { "The route takes this dungeon's quests first and never skips them." }
    local q = I.QuestLine(st)
    if q then tip[#tip + 1] = q end
    tip[#tip + 1] = "Click: stop the focus (/sf focus off)."
    out[#out + 1] = { id = "focus", label = "Focus",
      text = f.name .. (#parts > 0 and (" - " .. table.concat(parts, ", ")) or ""), tip = tip,
      color = { 1, 0.82, 0.35 } }
  end
  local d = (not f) and o.dungeon
  if d then
    local q = I.QuestLine(d.status)
    out[#out + 1] = { id = "dungeon", label = "Dungeon",
      text = string.format("%s, levels %d-%d%s", d.name, d.lo, d.hi, q and (". " .. q:gsub("^Quests: ", "")) or ""),
      tip = { "The dungeon for your level, from " .. (d.source or "OneForAll") .. ".",
              q or "No dungeon quests left to pick up.", "With 3 or more in the group it becomes a suggestion.",
              "Click: focus the route on its quests (/sf focus)." } }
  end
  local t = o.talents
  if t and (t.points or 0) > 0 then
    out[#out + 1] = { id = "talents", label = "Talents",
      text = string.format("%d point%s to spend%s", t.points, t.points == 1 and "" or "s",
        t.spec and (" - " .. t.spec .. " plan") or ""),
      tip = { t.plan and ("Your talent plan is in " .. t.plan .. ".") or "Press N to spend them." } }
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

-- the open GearQuestForever hunts (re-read with the gear map, every 30 s at most)
local huntsCache, huntsAt = {}, -1000
function I.OpenHunts()
  local now = GetTime()
  if now - huntsAt < 30 then return huntsCache end
  huntsAt = now
  local GQ, char = rawget(_G, "GQ"), rawget(_G, "GearQuestForeverCharDB")
  if not (loaded("GearQuestForever") and type(char) == "table" and type(char.hunts) == "table") then
    huntsCache = {}
    return huntsCache
  end
  local D = type(GQ) == "table" and type(GQ.Data) == "table" and GQ.Data or nil
  local ok, list = pcall(I.Hunts, char.hunts,
    D and function(id) local ok2, e = pcall(D.GetEntryById, D, id); return ok2 and e or nil end,
    D and function(e) local ok2, q = pcall(D.RewardQuestId, D, e); return ok2 and q or nil end)
  huntsCache = ok and list or {}
  for _, h in ipairs(huntsCache) do
    if not h.name and h.item and GetItemInfo then h.name = GetItemInfo(h.item) end
  end
  return huntsCache
end

-- gear in your bags that beats what you wear (GearQuest's score for your spec, else OneForAll's
-- gear value). Bags and gear change rarely: re-read after BAG_UPDATE / PLAYER_EQUIPMENT_CHANGED
-- (I.upgradesDirty) or every 20 s.
I.upgradesDirty = true
local upCache, upAt = {}, -1000
function I.Upgrades(ignore, bagItems)
  local now = GetTime()
  if not I.upgradesDirty and now - upAt < 20 then return upCache end
  I.upgradesDirty, upAt = false, now
  local GQ = loaded("GearQuestForever") and rawget(_G, "GQ")
  local CMP = type(GQ) == "table" and type(GQ.Compare) == "table" and GQ.Compare or nil
  local EQ = type(GQ) == "table" and type(GQ.Equip) == "table" and GQ.Equip or nil
  local ofa = loaded("OneForAll") and rawget(_G, "OneForAll")
  local GV = type(ofa) == "table" and type(ofa.GearValue) == "table" and type(ofa.GearValue.Change) == "function" and ofa.GearValue or nil
  if not (CMP or GV) then upCache = {} return upCache end
  local items = {}
  for _, it in ipairs(bagItems or {}) do
    local loc = it.link and select(9, GetItemInfo(it.link))
    if loc and I.SLOTS[loc] then items[#items + 1] = { bag = it.bag, slot = it.slot, id = it.id, link = it.link, equipLoc = loc } end
  end
  local ok, list = pcall(I.BagUpgrades, items, {
    ignore = ignore,
    worn = function(s) return GetInventoryItemLink("player", s) end,
    canEquip = function(id)
      if EQ and EQ.CanPlayerEquipNow then local ok2, r = pcall(EQ.CanPlayerEquipNow, EQ, id); if ok2 then return r end end
      local req = select(5, GetItemInfo(id))
      return not req or req <= UnitLevel("player")
    end,
    score = CMP and CMP.ScoreItemLinkStats and function(link, slotName)
      local ok2, v = pcall(CMP.ScoreItemLinkStats, CMP, link, slotName)
      return ok2 and tonumber(v) or nil
    end or nil,
    change = GV and function(link)
      local id = tonumber(link:match("item:(%d+)"))
      local ok2, kind, pct = pcall(GV.Change, id, link)
      if ok2 and kind then return { kind = kind, pct = pct } end
    end or nil,
  })
  upCache = ok and list or {}
  -- item data not loaded yet (score 0): look again soon
  if ok and #items > 0 and #upCache == 0 then upAt = now - 15 end
  return upCache
end

-- AllClassPlan's chosen plan ("prot" -> "Protection"), from its saved settings
local SPEC = { prot = "Protection", arms = "Arms", fury = "Fury", holy = "Holy", ret = "Retribution",
  shadow = "Shadow", disc = "Discipline", resto = "Restoration", balance = "Balance", feral = "Feral",
  frost = "Frost", fire = "Fire", arcane = "Arcane", affli = "Affliction", affliction = "Affliction",
  demo = "Demonology", destro = "Destruction", combat = "Combat", assa = "Assassination", sub = "Subtlety",
  bm = "Beast Mastery", mm = "Marksmanship", surv = "Survival", enh = "Enhancement", ele = "Elemental" }
function I.ClassPlanSpec()
  local db = loaded("AllClassPlan") and rawget(_G, "AllClassPlanDB")
  local plan = type(db) == "table" and db.plan
  if type(plan) ~= "string" or plan == "" then return nil end
  return SPEC[plan:lower()] or (plan:sub(1, 1):upper() .. plan:sub(2))
end

function I.Talents()
  local points = UnitCharacterPoints and UnitCharacterPoints("player") or 0
  if not points or points <= 0 then return nil end
  local plan
  if loaded("AllClassPlan") then plan = "AllClassPlan (/allclassplan)"
  elseif loaded("OneForAll") then plan = "OneForAll (/oneforall)" end
  return { points = points, plan = plan, spec = I.ClassPlanSpec() }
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
