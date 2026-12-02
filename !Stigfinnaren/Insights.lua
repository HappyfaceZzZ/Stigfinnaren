-- Insights: what Stigfinnaren pulls in from your other addons, plus a few things only
-- it can tell you.
--  * GearQuestForever: quests that reward a gear upgrade you are hunting get a "gear"
--    chip, and the speed check never skips them
--  * OneForAll: a dungeon that fits your level, when you have a group for it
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
function I.Dungeon(list, level, faction, ignore)
  local best
  for _, d in ipairs(list or {}) do
    local lo, hi = tostring(d.level or ""):match("(%d+)%s*%-%s*(%d+)")
    lo, hi = tonumber(lo) or d.minLevel, tonumber(hi) or d.maxLevel
    local side = d.territory or d.side or "Contested"
    local ours = side == "Contested" or side == faction or d.openToBoth
    if lo and hi and ours and level >= lo and level <= hi and not (ignore and ignore[d.name]) then
      -- the one you are most in the middle of
      local mid = math.abs(level - (lo + hi) / 2)
      if not best or mid < best.mid then best = { name = d.name, lo = lo, hi = hi, area = d.area, mid = mid } end
    end
  end
  return best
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
    out[#out + 1] = { id = "dungeon", kind = "chore", title = "Dungeon for your group: " .. d.name,
      text = string.format("Levels %d-%d%s. Good XP and gear while you are grouped (from OneForAll).",
        d.lo, d.hi, d.area and (", " .. d.area) or "") }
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

function I.DungeonNow(level, groupSize, ignore)
  if groupSize < I.DUNGEON_GROUP or not loaded("OneForAll") then return nil end
  local ofa = rawget(_G, "OneForAll")
  if type(ofa) ~= "table" or type(ofa.DUNGEONS) ~= "table" then return nil end
  return I.Dungeon(ofa.DUNGEONS, level, UnitFactionGroup("player"), ignore)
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
