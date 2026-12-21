-- Chores: the small jobs around the route that cost time when you forget them.
--  * gray quests clogging the log: offer to abandon them (you click Yes)
--  * flight masters you haven't talked to, close to you: a reminder card
--  * TUG's "Set hearth" and "Get the flight path" steps check themselves off
--  * the innkeeper binds you on a "Set hearth" step; a warning when the next
--    hearthstone step would take you somewhere else
--  * new spells to train: a reminder, and the cost at the trainer
--  * food, drink and ammo: a warning when low, topped up at vendors
--  * quest items from finished quests: sold, or deleted when you say Yes
--  * a summary of the session; the quest tracker shows the route's quests
-- The decisions are pure functions (tested offline); the WoW side is at the end.
local _, SF = ...
SF = SF or {}
local C = {}
SF.Chores = C

C.TARGET = { food = 20, drink = 20, ammo = 1000 }   -- top up to this many
C.LOW = { food = 5, drink = 5, ammo = 200 }          -- warn below this
C.BUDGET = 0.25       -- spend at most this share of your money per vendor visit
C.SUPPLY_LEVEL = 6    -- no food warnings before this level
C.FP_NEAR = 300       -- remind about a new flight master this close (yards)
C.FP_KNOWN = 150      -- a flight master this close to a flight point you know is known
C.WATCH_MAX = 5       -- the game's quest tracker holds 5 quests
C.FLIGHT_MASTER = 8192
C.CITIES = { ["Stormwind City"] = true, ["Ironforge"] = true, ["Darnassus"] = true,
             ["Orgrimmar"] = true, ["Thunder Bluff"] = true, ["Undercity"] = true }

local function hasFlag(flags, flag)
  return type(flags) == "number" and math.floor(flags / flag) % 2 == 1
end

-- Gray quests -----------------------------------------------------------------
-- Quests in the log that are gray and not finished. Finished ones are still worth
-- handing in; `keep` (id -> true) are ones you said No to; `rescue` are old quests
-- the route keeps because they open a better one.
function C.AbandonList(log, playerLevel, Game, keep, rescue)
  local out = {}
  for id, q in pairs(log or {}) do
    if not q.complete and not (keep and keep[id]) and not (rescue and rescue[id]) then
      local level = q.level or Game.QuestLevel(id)
      if level and Game.IsGray(level, playerLevel) then
        out[#out + 1] = { id = id, title = q.title or Game.QuestName(id), level = level }
      end
    end
  end
  table.sort(out, function(a, b) return a.title < b.title end)
  return out
end

-- Flight paths ------------------------------------------------------------------
function C.IsFlightMaster(flags) return hasFlag(flags, C.FLIGHT_MASTER) end

-- known = list of world points of flight points you can fly to
function C.KnownNear(point, known, Distance, yards)
  if not point then return false end
  for _, k in ipairs(known or {}) do
    local d = Distance(point, k)
    if d and d <= (yards or C.FP_KNOWN) then return true end
  end
  return false
end

-- The closest flight master you don't know yet, within C.FP_NEAR.
-- masters = { { id, name, points = { world points } } }
function C.NewFlightMaster(here, masters, known, Distance, ignore)
  if not here then return nil end
  local best
  for _, m in ipairs(masters or {}) do
    if not (ignore and ignore[m.id]) then
      for _, p in ipairs(m.points or {}) do
        local d = Distance(here, p)
        if d and d <= C.FP_NEAR and (not best or d < best.dist) and not C.KnownNear(p, known, Distance) then
          best = { id = m.id, name = m.name, dist = d, point = p }
        end
      end
    end
  end
  return best
end

-- Walk all Questie NPCs in small batches (like Grind.Scan) for friendly flight masters.
-- o = { ids, get(id, field), faction, perTick, after(fn), done() }
local scanning = false
function C.ScanFlightMasters(o)
  if scanning or C.flightMasters then return end
  local ids = o.ids
  if not ids or #ids == 0 then return end
  scanning = true
  local letter = (o.faction == "Horde") and "H" or "A"
  local found, i, per = {}, 1, o.perTick or 500
  local function batch()
    local stop = math.min(i + per - 1, #ids)
    for k = i, stop do
      local id = ids[k]
      if C.IsFlightMaster(o.get(id, "npcFlags")) then
        local friendly = o.get(id, "friendlyToFaction")
        if type(friendly) == "string" and friendly:find(letter, 1, true) then found[#found + 1] = id end
      end
    end
    i = stop + 1
    if i > #ids then
      C.flightMasters, C.fmList, scanning = found, nil, false
      if o.done then o.done() end
    else
      o.after(batch)
    end
  end
  batch()
end

-- Hearthstone -------------------------------------------------------------------
-- Where the guide expects your hearthstone to be at a "Use hearthstone" step:
-- the zone of the last "Set hearth" step before it in the same guide part.
function C.HearthTarget(step)
  local g = step and step.guide
  if not (g and step.index) then return nil end
  for i = step.index - 1, 1, -1 do
    local s = g.steps[i]
    if s.kind == "sethearth" then return s.loc and s.loc.zone end
  end
  return nil
end

-- The first hearthstone step in `steps` would take you somewhere else than where
-- your hearthstone is (bind = { zone }). A "Set hearth" step first fixes it.
function C.HearthWarning(steps, bind)
  if not (bind and bind.zone) then return nil end
  for _, s in ipairs(steps or {}) do
    if s.kind == "sethearth" then return nil end
    if s.kind == "hearth" then
      local want = C.HearthTarget(s)
      if want and want ~= bind.zone then return { want = want, now = bind.zone, step = s } end
      return nil
    end
  end
  return nil
end

-- A "Set hearth" step is done when your hearthstone is already in its zone.
function C.HearthSet(step, bind)
  return step and step.kind == "sethearth" and step.loc and bind and bind.zone ~= nil
     and bind.zone == step.loc.zone or false
end

-- The innkeeper's "make this inn your home" option.
-- options = C_GossipInfo.GetOptions() (type "binder" on old clients, the binder icon on new)
function C.BinderOption(options)
  for i, o in ipairs(options or {}) do
    if o.type == "binder" or o.icon == 132052 then return o.gossipOptionID or i end
  end
  return nil
end

-- Trainer -------------------------------------------------------------------------
-- New spells come at even levels.
function C.TrainerDue(level, trainedLevel)
  if not (level and trainedLevel) then return false end
  return level > trainedLevel and level % 2 == 0
end

-- Supplies ------------------------------------------------------------------------
-- What an item is for: "food", "drink", "both" (by its Use: spell), or the ammo kind.
function C.SupplyKind(spellName, classID, subClassID)
  if classID == 6 then
    if subClassID == 2 then return "arrow" end
    if subClassID == 3 then return "bullet" end
    return nil
  end
  if spellName == "Food" then return "food" end
  if spellName == "Drink" then return "drink" end
  if spellName == "Refreshment" then return "both" end
  return nil
end

-- Ammo a ranged weapon shoots (item class 2 = weapon: 2 bows, 18 crossbows, 3 guns).
function C.AmmoFor(classID, subClassID)
  if classID ~= 2 then return nil end
  if subClassID == 2 or subClassID == 18 then return "arrow" end
  if subClassID == 3 then return "bullet" end
  return nil
end

-- What this character needs: { food = true, drink = true/false, ammo = "arrow"/"bullet"/nil }
function C.Needs(usesMana, ammo)
  return { food = true, drink = usesMana and true or false, ammo = ammo }
end

-- Count supplies. items = { { kind, count, minLevel } }; too high level items don't count.
function C.Count(items, needs, level)
  local have = { food = 0, drink = 0, ammo = 0 }
  for _, it in ipairs(items or {}) do
    if (it.minLevel or 0) <= level then
      local n = it.count or 1
      if it.kind == "food" or it.kind == "both" then have.food = have.food + n end
      if it.kind == "drink" or it.kind == "both" then have.drink = have.drink + n end
      if needs.ammo and it.kind == needs.ammo then have.ammo = have.ammo + n end
    end
  end
  return have
end

-- What is running low: list of { kind, have } (kind = food / drink / ammo).
function C.Low(have, needs, level)
  local out = {}
  if level < C.SUPPLY_LEVEL then return out end
  for _, k in ipairs({ "food", "drink", "ammo" }) do
    if needs[k] and (have[k] or 0) < C.LOW[k] then out[#out + 1] = { kind = k, have = have[k] or 0 } end
  end
  return out
end

-- What to buy at a vendor. Only when below half the target, then up to the target,
-- with the best item you can use (highest level), and never more than C.BUDGET of money.
-- o = { have, needs, level, money, offers = { { index, kind, minLevel, price, lot, maxStack } } }
-- price is for one lot (`lot` items). Returns { { index, count (items), cost, kind } }.
function C.Shopping(o)
  local out, budget = {}, math.floor((o.money or 0) * C.BUDGET)
  for _, k in ipairs({ "food", "drink", "ammo" }) do
    local want = o.needs[k] and k
    if want == "ammo" then want = o.needs.ammo end
    local have = o.have[k] or 0
    if want and have < C.TARGET[k] / 2 then
      local best
      for _, of in ipairs(o.offers or {}) do
        local fits = of.kind == want or (of.kind == "both" and (k == "food" or k == "drink"))
        if fits and (of.minLevel or 0) <= o.level and of.price and of.price > 0 then
          if not best or (of.minLevel or 0) > (best.minLevel or 0)
             or ((of.minLevel or 0) == (best.minLevel or 0) and of.price / (of.lot or 1) < best.price / (best.lot or 1)) then
            best = of
          end
        end
      end
      if best then
        local lot = best.lot or 1
        local lots = math.ceil((C.TARGET[k] - have) / lot)
        lots = math.min(lots, math.floor(budget / best.price))
        if lots > 0 then
          local cost = lots * best.price
          budget = budget - cost
          out[#out + 1] = { index = best.index, count = lots * lot, cost = cost, kind = k, lot = lot,
                            maxStack = best.maxStack }
        end
      end
    end
  end
  return out
end

-- Old quest items ---------------------------------------------------------------
-- item id -> quest ids that use it, for every quest in TUG (built once).
function C.ItemQuests(inGuide, Game)
  local map = {}
  local function add(item, q)
    if type(item) ~= "number" then return end
    map[item] = map[item] or {}
    table.insert(map[item], q)
  end
  for q in pairs(inGuide or {}) do
    local obj = Game.Questie(q, "objectives")
    for _, o in ipairs(type(obj) == "table" and obj[3] or {}) do add(o[1], q) end
    add(Game.Questie(q, "sourceItemId"), q)
    local req = Game.Questie(q, "requiredSourceItems")
    for _, it in ipairs(type(req) == "table" and req or {}) do add(it, q) end
  end
  return map
end

-- Quest items (item class 12) whose quests are all done and none in your log.
-- items = { { bag, slot, id, classID, noValue, count, name } }; startQuest(id) -> quest it starts
function C.Leftovers(items, map, Game, startQuest)
  local out = {}
  for _, it in ipairs(items or {}) do
    if it.classID == 12 then
      local quests = {}
      for _, q in ipairs(map[it.id] or {}) do quests[#quests + 1] = q end
      local starts = startQuest and startQuest(it.id)
      if type(starts) == "number" then quests[#quests + 1] = starts end
      if #quests > 0 then
        local finished = true
        for _, q in ipairs(quests) do
          if not Game.IsCompleted(q) or Game.LogQuest(q) then finished = false; break end
        end
        if finished then out[#out + 1] = it end
      end
    end
  end
  return out
end

-- Session -----------------------------------------------------------------------
local function duration(secs)
  local m = math.floor((secs or 0) / 60 + 0.5)
  if m < 60 then return m .. " min" end
  return string.format("%d h %d min", math.floor(m / 60), m % 60)
end

-- s = { secs, xp, levelFrom, levelTo, quests, steps }
function C.SessionText(s)
  local num = SF.Num or tostring
  local parts = { duration(s.secs), num(s.xp or 0) .. " XP" }
  if s.levelTo and s.levelFrom and s.levelTo > s.levelFrom then
    parts[#parts + 1] = string.format("level %d -> %d", s.levelFrom, s.levelTo)
  end
  parts[#parts + 1] = string.format("%d quest%s", s.quests or 0, (s.quests == 1) and "" or "s")
  parts[#parts + 1] = string.format("%d step%s", s.steps or 0, (s.steps == 1) and "" or "s")
  local text = table.concat(parts, ", ")
  if (s.secs or 0) >= 300 and (s.xp or 0) > 0 then
    text = text .. string.format(" (%s XP/hour)", num(math.floor(s.xp / s.secs * 3600 + 0.5)))
  end
  return text
end

-- Quest tracker -------------------------------------------------------------------
-- The quests to watch: those in your log that the current and next steps need, in order.
function C.WatchList(steps, Game)
  local out, seen = {}, {}
  for _, s in ipairs(steps or {}) do
    local qs = (s.todoQuests and #s.todoQuests > 0) and s.todoQuests or s.quests or {}
    for _, q in ipairs(qs) do
      if not seen[q.id] and Game.LogQuest(q.id) then
        seen[q.id] = true
        out[#out + 1] = q.id
        if #out >= C.WATCH_MAX then return out end
      end
    end
  end
  return out
end

-- Cards for the window ------------------------------------------------------------
-- o = { abandon, fp, hearth, trainer, low, leftovers, zone, level, buys } (each may be nil)
function C.Cards(o)
  local out = {}
  if o.abandon and #o.abandon > 0 then
    local names = {}
    for i, q in ipairs(o.abandon) do if i <= 3 then names[#names + 1] = q.title end end
    local more = #o.abandon > 3 and string.format(" and %d more", #o.abandon - 3) or ""
    out[#out + 1] = { id = "abandon", kind = "ask",
      title = string.format("Abandon %d gray quest%s?", #o.abandon, #o.abandon == 1 and "" or "s"),
      text = table.concat(names, ", ") .. more .. ". They give almost no XP and fill your log." }
  end
  if o.fp then
    out[#out + 1] = { id = "fp", kind = "chore", title = "New flight path nearby",
      text = string.format("%s, %s yd from you. Talk to them once so you can fly here later.",
        o.fp.name or "A flight master", (SF.Num or tostring)(math.floor(o.fp.dist + 0.5))) }
  end
  if o.hearth then
    out[#out + 1] = { id = "hearth", kind = "chore", title = "Your hearthstone is in the wrong place",
      text = string.format("It is set to %s, but the route hearths to %s. Set it at the inn there first.",
        o.hearth.now, o.hearth.want) }
  end
  if o.trainer then
    local where = (o.zone and C.CITIES[o.zone]) and ("You are in " .. o.zone .. ": your trainer is here.")
                  or "Visit your class trainer the next time you are in town."
    out[#out + 1] = { id = "trainer", kind = "chore", title = "New spells at level " .. o.level, text = where }
  end
  if o.low and #o.low > 0 then
    local words = { food = "food", drink = "drinks", ammo = "ammo" }
    local parts = {}
    for _, l in ipairs(o.low) do parts[#parts + 1] = l.have .. " " .. words[l.kind] end
    out[#out + 1] = { id = "supplies", kind = "chore", title = "Running low",
      text = table.concat(parts, ", ") .. " left. " ..
        (o.buys and "The next vendor that sells them tops you up." or "Buy more at the next vendor.") }
  end
  if o.leftovers and #o.leftovers > 0 then
    local names = {}
    for i, it in ipairs(o.leftovers) do if i <= 3 then names[#names + 1] = it.name or ("item " .. it.id) end end
    local more = #o.leftovers > 3 and string.format(" and %d more", #o.leftovers - 3) or ""
    out[#out + 1] = { id = "items", kind = "ask",
      title = string.format("Delete %d old quest item%s?", #o.leftovers, #o.leftovers == 1 and "" or "s"),
      text = table.concat(names, ", ") .. more .. ". Their quests are done and they can't be sold." }
  end
  return out
end

-- WoW side ------------------------------------------------------------------------
if not CreateFrame then return C end   -- loaded outside the game (tests)

local G = SF.Game
local function db() return StigfinnarenDB or {} end
local function char() return StigfinnarenChar or {} end
local function on(key) return db()[key] and not (IsShiftKeyDown and IsShiftKeyDown()) end

local CT = C_Container
local function numSlots(bag) return (CT and CT.GetContainerNumSlots or GetContainerNumSlots)(bag) or 0 end
local function slotInfo(bag, slot)
  if CT and CT.GetContainerItemInfo then
    local i = CT.GetContainerItemInfo(bag, slot)
    if i then return i.itemID, i.stackCount, i.hasNoValue, i.hyperlink end
    return nil
  end
  if GetContainerItemInfo then
    local _, count, _, _, _, _, link, _, noValue, id = GetContainerItemInfo(bag, slot)
    return id, count, noValue, link
  end
end
local function itemInstant(id)
  local fn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
  if not fn then return nil end
  local _, _, _, _, _, classID, subClassID = fn(id)
  return classID, subClassID
end
local function itemSpell(id)
  local fn = (C_Item and C_Item.GetItemSpell) or GetItemSpell
  return fn and fn(id) or nil
end
local function itemMinLevel(id) return select(5, GetItemInfo(id)) or 0 end
local function idFromLink(link) return link and tonumber(link:match("item:(%d+)")) end

-- everything in your bags, once per call
function C.BagItems()
  local out = {}
  for bag = 0, 4 do
    for slot = 1, numSlots(bag) do
      local id, count, noValue, link = slotInfo(bag, slot)
      id = id or idFromLink(link)
      if id then
        local classID, subClassID = itemInstant(id)
        out[#out + 1] = { bag = bag, slot = slot, id = id, count = count or 1, noValue = noValue,
                          classID = classID, subClassID = subClassID, link = link,
                          name = GetItemInfo(id) or (link and link:match("%[(.-)%]")) }
      end
    end
  end
  return out
end

function C.MyNeeds()
  local usesMana = UnitPowerType and UnitPowerType("player") == 0
  local _, class = UnitClass("player")
  local ammo
  if class == "HUNTER" then
    local link = GetInventoryItemLink("player", 18)
    local id = idFromLink(link)
    if id then ammo = C.AmmoFor(itemInstant(id)) end
  end
  return C.Needs(usesMana, ammo)
end

function C.Supplies(items)
  local needs, level = C.MyNeeds(), UnitLevel("player")
  local list = {}
  for _, it in ipairs(items or C.BagItems()) do
    local kind = C.SupplyKind(itemSpell(it.id), it.classID, it.subClassID)
    if kind then list[#list + 1] = { kind = kind, count = it.count, minLevel = itemMinLevel(it.id) } end
  end
  return C.Count(list, needs, level), needs, level
end

-- leftover quest items (the item -> quest map is built the first time it is needed)
local itemMap
function C.ResetItemMap() itemMap = nil end
function C.FindLeftovers(items)
  if not itemMap then itemMap = C.ItemQuests(SF.inGuide, G) end
  local ignore = char().keepItems or {}
  local out = {}
  for _, it in ipairs(C.Leftovers(items or C.BagItems(), itemMap, G, function(id) return G.Item(id, "startQuest") end)) do
    if not ignore[it.id] then out[#out + 1] = it end
  end
  return out
end

-- Bags read once after they change: supplies running low and leftover quest items.
C.dirty = true
local snap = { low = {}, leftovers = {} }
function C.Snapshot()
  if C.dirty then
    C.dirty = false
    local items = C.BagItems()
    local have, needs, level = C.Supplies(items)
    snap = { low = C.Low(have, needs, level), leftovers = C.FindLeftovers(items), have = have }
  end
  return snap
end
SF.On("BAG_UPDATE_DELAYED", function() C.dirty = true end)

-- Gray quests: abandon on Yes ---------------------------------------------------------
function C.AbandonQuests(list)
  local done = 0
  local CQ = G.ModernQuestLog() and C_QuestLog
  local setAb = CQ and CQ.SetAbandonQuest or SetAbandonQuest
  local abandon = CQ and CQ.AbandonQuest or AbandonQuest
  for _, q in ipairs(list) do
    if G.LogQuest(q.id) and setAb and abandon and G.SelectQuest(q.id) then
      setAb()
      abandon()
      done = done + 1
    end
  end
  if done > 0 then SF.Print(string.format("Abandoned %d gray quest%s.", done, done == 1 and "" or "s")) end
  return done
end

function C.DeleteItems(list)
  local pickup = (CT and CT.PickupContainerItem) or PickupContainerItem
  local done = 0
  for _, it in ipairs(list) do
    local id = slotInfo(it.bag, it.slot)
    if id == it.id and pickup and DeleteCursorItem then
      ClearCursor()
      pickup(it.bag, it.slot)
      DeleteCursorItem()
      done = done + 1
    end
  end
  if done > 0 then SF.Print(string.format("Deleted %d old quest item%s.", done, done == 1 and "" or "s")) end
  return done
end

-- Flight points you know (from the flight map) -------------------------------------------
function C.Known()
  local out = {}
  for _, p in pairs(char().taxi or {}) do out[#out + 1] = p end
  return out
end

-- The flight master to walk to on a "Fly to" step: the nearest one you've flown from (a
-- known taxi node), else the nearest flight master Questie knows on this continent.
function C.NearestFlightMaster(from, Dist)
  if not from then return nil end
  local best, bestD
  local function try(p)
    if p and p.wx and p.inst == from.inst then
      local d = Dist(from, p)
      if d and (not bestD or d < bestD) then best, bestD = p, d end
    end
  end
  for _, p in ipairs(C.Known()) do try(p) end
  if not best then
    for _, fm in ipairs(C.FlightMasterList() or {}) do
      for _, p in ipairs(fm.points or {}) do try(p) end
    end
  end
  return best and { wx = best.wx, wy = best.wy, inst = best.inst, map = best.map, x = best.x, y = best.y, radius = 0 } or nil
end

-- Flight shortcut: walk to a flight point you know, fly to the known point nearest the
-- step, walk the rest. Returns { point, from, to, secs, walk } when that saves real time.
C.FLY_YPS = 25        -- yards per second on a gryphon, counting the bends in the path
C.FLY_OVERHEAD = 45   -- seconds: talk to the flight master, take off, land
C.FLY_TALK = 15       -- seconds around a flight whose own time is known (the talking)
C.FLY_LEARN = 3       -- flights of your own before their speed replaces FLY_YPS
C.FLY_MIN_SAVE = 120  -- seconds a flight must save before it is worth the trouble
function C.KnownNamed()
  local out = {}
  for name, p in pairs(char().taxi or {}) do
    if type(name) == "string" and not name:find("^@here:") and p.wx then
      out[#out + 1] = { name = name, wx = p.wx, wy = p.wy, inst = p.inst }
    end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

-- Flights you have taken, timed: StigfinnarenDB.flights["From>To"] = { secs, yards }.
local function flights() return StigfinnarenDB and StigfinnarenDB.flights or {} end
function C.FlySpeed()
  local yards, secs, n = 0, 0, 0
  for _, f in pairs(flights()) do yards, secs, n = yards + f.yards, secs + f.secs, n + 1 end
  return n >= C.FLY_LEARN and secs > 0 and yards / secs or C.FLY_YPS
end
-- seconds from one flight point to another, talking included: timed (either way), else guessed
function C.FlightSecs(a, b, yards, speed)
  local f = flights()[a .. ">" .. b] or flights()[b .. ">" .. a]
  if f then return f.secs + C.FLY_TALK, true end
  return C.FLY_OVERHEAD + yards / (speed or C.FlySpeed()), false
end
C.FLY_LAND = 300      -- yards: the flight point you landed at is the nearest one within this
C.FLY_WAIT = 15       -- seconds from the flight map to taking off
local flight = nil    -- { from, map (when the map opened), start, wx, wy, inst }
function C.FlightMapOpened(from) flight = { from = from, map = GetTime() } end
function C.TookOff()
  if not flight or flight.start or GetTime() - flight.map > C.FLY_WAIT then return end
  local wx, wy, inst = G.PlayerWorld()
  if wx then flight.start, flight.wx, flight.wy, flight.inst = GetTime(), wx, wy, inst end
end
function C.Landed()
  local f = flight
  if not (f and f.start) then return nil end
  flight = nil
  local wx, wy, inst = G.PlayerWorld()
  if not wx or inst ~= f.inst then return nil end
  local here, secs = { wx = wx, wy = wy, inst = inst }, GetTime() - f.start
  -- a stun or a fear right after the flight map: you haven't gone anywhere
  local yards = G.Distance({ wx = f.wx, wy = f.wy, inst = f.inst }, here)
  if not yards or yards < C.FLY_LAND or secs < 10 then return nil end
  local best, bestD
  for _, p in ipairs(C.KnownNamed()) do
    local d = p.name ~= f.from and G.Distance(here, p)
    if d and d <= C.FLY_LAND and (not bestD or d < bestD) then best, bestD = p.name, d end
  end
  if not (best and f.from) then return nil end
  StigfinnarenDB.flights = StigfinnarenDB.flights or {}
  StigfinnarenDB.flights[f.from .. ">" .. best] = { secs = math.floor(secs + 0.5), yards = math.floor(yards + 0.5) }
  return best
end
SF.On("PLAYER_CONTROL_LOST", function() C.TookOff() end)
SF.On("PLAYER_CONTROL_GAINED", function() if C.Landed() then SF.Replan() end end)

function C.FlightShortcut(from, to, Dist, speed, known)
  if not (from and to and Dist) then return nil end
  speed = math.max(1, speed or 7)
  local direct = Dist(from, to)
  if not direct then return nil end
  local walk = math.max(0, direct - (to.radius or 0)) / speed
  if walk < C.FLY_MIN_SAVE + C.FLY_TALK then return nil end
  known = known or C.KnownNamed()
  local best
  local pace = C.FlySpeed()
  for _, a in ipairs(known) do
    local da = Dist(from, a)
    if da and da / speed < walk then
      for _, b in ipairs(known) do
        if b ~= a then
          local db, ab = Dist(b, to), Dist(a, b)
          if db and ab then
            local last = math.max(0, db - (to.radius or 0)) / speed
            local secs = da / speed + C.FlightSecs(a.name, b.name, ab, pace) + last
            if not best or secs < best.secs then best = { a = a, b = b, secs = secs, last = last } end
          end
        end
      end
    end
  end
  if not best or walk - best.secs < C.FLY_MIN_SAVE then return nil end
  local a = best.a
  return { point = { wx = a.wx, wy = a.wy, inst = a.inst, radius = 0 }, from = a.name, to = best.b.name,
           secs = best.secs, walk = walk, last = best.last }
end

-- Boats and zeppelins between the continents: when the next step is on another continent,
-- a "Take the boat to X" step goes first (the arrow shows the dock). World data, not quests.
-- { faction (nil = both), kind, { uiMapID, x, y, town }, { uiMapID, x, y, town } }, both ways
C.VOYAGES = {
  { "Alliance", "boat", { 1437, 4.6, 57.0, "Menethil Harbor" }, { 1439, 32.4, 43.8, "Auberdine" } },
  { "Alliance", "boat", { 1437, 5.0, 63.5, "Menethil Harbor" }, { 1445, 71.5, 56.4, "Theramore" } },
  { nil, "boat", { 1434, 25.8, 73.1, "Booty Bay" }, { 1413, 63.7, 38.6, "Ratchet" } },
  { "Horde", "zeppelin", { 1420, 60.7, 58.8, "the zeppelin tower in Tirisfal" }, { 1411, 50.9, 13.8, "the zeppelin tower by Orgrimmar" } },
  { "Horde", "zeppelin", { 1411, 50.6, 12.6, "the zeppelin tower by Orgrimmar" }, { 1434, 31.4, 29.0, "Grom'gol" } },
}
-- the crossing that makes the walk on both sides shortest: { point, kind, from, to } or nil
function C.Voyage(from, to, faction, World, Dist)
  if not (from and to and World and Dist) or from.inst == to.inst then return nil end
  local best, bestD
  for _, v in ipairs(C.VOYAGES) do
    if not v[1] or v[1] == faction then
      for _, dir in ipairs({ { v[3], v[4] }, { v[4], v[3] } }) do
        local a, b = dir[1], dir[2]
        local ax, ay, ai = World(a[1], a[2], a[3])
        local bx, by, bi = World(b[1], b[2], b[3])
        if ax and bx and ai == from.inst and bi == to.inst then
          local pa = { wx = ax, wy = ay, inst = ai, radius = 0, map = a[1], x = a[2], y = a[3] }
          local d1, d2 = Dist(from, pa), Dist({ wx = bx, wy = by, inst = bi }, to)
          if d1 and d2 and (not bestD or d1 + d2 < bestD) then
            best, bestD = { point = pa, kind = v[2], from = a[4], to = b[4] }, d1 + d2
          end
        end
      end
    end
  end
  return best
end

-- A "Fly to X" step is done when you're in X: its zone (or the town in it) is where you are.
function C.FlyArrived(dest, zone, subzone)
  if not dest or dest == "" then return false end
  local d = dest:lower()
  for _, here in ipairs({ zone, subzone }) do
    if type(here) == "string" and here ~= "" then
      local h = here:lower()
      if d == h or d:find(h, 1, true) or h:find((d:match("^([^,]+)") or d), 1, true) then return true end
    end
  end
  return false
end

function C.FlightMasterList()
  if not C.flightMasters then return nil end
  if C.fmList then return C.fmList end
  local list = {}
  for _, id in ipairs(C.flightMasters) do
    list[#list + 1] = { id = id, name = G.Npc(id, "name"), points = SF.Locate.Spawns(id, G) }
  end
  C.fmList = list
  return list
end

SF.On("TAXIMAP_OPENED", function()
  local c = char()
  c.taxi = c.taxi or {}
  local mapID = GetTaxiMapID and GetTaxiMapID()
  local from
  for i = 1, (NumTaxiNodes and NumTaxiNodes() or 0) do
    local kind = TaxiNodeGetType(i)
    if (kind == "CURRENT" or kind == "REACHABLE") and TaxiNodePosition and mapID then
      local x, y = TaxiNodePosition(i)
      local wx, wy, inst = G.World(mapID, (x or 0) * 100, (y or 0) * 100)
      if wx then c.taxi[TaxiNodeName(i)] = { wx = wx, wy = wy, inst = inst } end
    end
    if kind == "CURRENT" then from = TaxiNodeName(i) end
  end
  C.FlightMapOpened(from)
  -- the flight master you are talking to is known in any case
  local here = G.PlayerWorld and { G.PlayerWorld() }
  if here and here[1] then c.taxi["@here:" .. math.floor(here[1]) .. "," .. math.floor(here[2])] = { wx = here[1], wy = here[2], inst = here[3] } end
  SF.Replan()
end)

-- Hearthstone: the innkeeper binds you on a "Set hearth" step ------------------------------
local pendingZone
local function readBind()
  local c = char()
  local name = GetBindLocation and GetBindLocation()
  c.bind = c.bind or {}
  if pendingZone and name and name ~= c.bind.name then
    c.bind = { name = name, zone = pendingZone }
    pendingZone = nil
    SF.Refresh()
  elseif name and c.bind.name and name ~= c.bind.name then
    c.bind = { name = name }   -- changed somewhere we didn't see: zone unknown
  elseif name and not c.bind.name then
    c.bind.name = name
  end
end
C.ReadBind = readBind

SF.On("GOSSIP_SHOW", function()
  if not on("hearth") then return end
  local step = SF.result and SF.result.current
  if not (step and step.kind == "sethearth") then return end
  local GI = C_GossipInfo
  if not (GI and GI.GetOptions) then return end
  local opt = C.BinderOption(GI.GetOptions())
  if opt then
    if GI.SelectOption then GI.SelectOption(opt) elseif SelectGossipOption then SelectGossipOption(opt) end
  end
end)

SF.On("CONFIRM_BINDER", function()
  pendingZone = G.Position()
  local step = SF.result and SF.result.current
  if on("hearth") and step and step.kind == "sethearth" then
    if ConfirmBinder then ConfirmBinder()
    elseif C_PlayerInteractionManager and C_PlayerInteractionManager.ConfirmationInteraction and Enum
       and Enum.PlayerInteractionType then
      C_PlayerInteractionManager.ConfirmationInteraction(Enum.PlayerInteractionType.Binder)
    end
  end
  C_Timer.After(1, readBind)
  C_Timer.After(5, readBind)
end)

-- Trainer -------------------------------------------------------------------------------
SF.On("TRAINER_SHOW", function()
  if IsTradeskillTrainer and IsTradeskillTrainer() then return end
  local n, cost = 0, 0
  for i = 1, (GetNumTrainerServices and GetNumTrainerServices() or 0) do
    local _, _, category = GetTrainerServiceInfo(i)
    if category == "available" then
      n = n + 1
      cost = cost + (GetTrainerServiceCost(i) or 0)
    end
  end
  char().trainedLevel = UnitLevel("player")
  if db().trainer and n > 0 and not (SF.Partners and SF.Partners.By("trainer")) then
    SF.Print(string.format("%d new spell%s for %s (you have %s).", n, n == 1 and "" or "s",
      SF.Auto.Money(cost), SF.Auto.Money(GetMoney())))
  end
  SF.Replan()
end)

-- Vendor: old quest items that sell, and supplies ------------------------------------------
local function buyAll(list)
  local bought = {}
  for _, b in ipairs(list) do
    local left = b.count
    local max = math.max(b.lot, b.maxStack or b.lot)
    while left > 0 do
      local n = math.min(left, max)
      n = n - n % b.lot
      if n <= 0 then break end
      BuyMerchantItem(b.index, n)
      left = left - n
    end
    bought[#bought + 1] = string.format("%d %s", b.count, ({ food = "food", drink = "drinks", ammo = "ammo" })[b.kind])
  end
  return bought
end

SF.On("MERCHANT_SHOW", function()
  local items = C.BagItems()
  -- quest items from finished quests that have a price: sell them
  if on("questItems") and on("vendor") then
    local sold = 0
    for _, it in ipairs(C.FindLeftovers(items)) do
      local price = select(11, GetItemInfo(it.id)) or 0
      if not it.noValue and price > 0 then
        (CT and CT.UseContainerItem or UseContainerItem)(it.bag, it.slot)
        sold = sold + 1
      end
    end
    if sold > 0 then SF.Print(string.format("Sold %d old quest item%s.", sold, sold == 1 and "" or "s")) end
  end
  if not on("supplies") then return end
  local have, needs, level = C.Supplies(items)
  local offers = {}
  for i = 1, (GetMerchantNumItems and GetMerchantNumItems() or 0) do
    local _, _, price, lot, available, _, usable = GetMerchantItemInfo(i)
    local id = idFromLink(GetMerchantItemLink(i))
    if id and usable ~= false and (available == nil or available ~= 0) then
      local classID, subClassID = itemInstant(id)
      local kind = C.SupplyKind(itemSpell(id), classID, subClassID)
      if kind then
        offers[#offers + 1] = { index = i, kind = kind, minLevel = itemMinLevel(id), price = price,
                                lot = lot or 1, maxStack = GetMerchantItemMaxStack and GetMerchantItemMaxStack(i) }
      end
    end
  end
  local list = C.Shopping({ have = have, needs = needs, level = level, money = GetMoney(), offers = offers })
  if #list > 0 then
    local cost = 0
    for _, b in ipairs(list) do cost = cost + b.cost end
    SF.Print("Bought " .. table.concat(buyAll(list), ", ") .. " for " .. SF.Auto.Money(cost) .. ".")
  end
  C.lowSnoozed = nil
end)

-- Quest tracker ---------------------------------------------------------------------------
function C.Track(current, upcoming)
  if SF.Partners and SF.Partners.By("tracker") then return end
  -- the modern tracker (Forever): changing watches from an addon taints Blizzard's tracker
  -- and the frames laid out with it (action bars, Logout gets blocked), so leave it alone
  if G.ModernQuestLog() then return end
  if not db().tracker or not (AddQuestWatch and RemoveQuestWatch and IsQuestWatched and GetQuestLogTitle) then return end
  if InCombatLockdown and InCombatLockdown() then return end
  local steps = { current }
  for _, s in ipairs(upcoming or {}) do steps[#steps + 1] = s end
  local want = {}
  for _, id in ipairs(C.WatchList(steps, G)) do want[id] = true end
  local changed = false
  for i = 1, GetNumQuestLogEntries() do
    local _, _, _, isHeader, _, _, _, questID = GetQuestLogTitle(i)
    if not isHeader and questID then
      local watched = IsQuestWatched(i) and true or false
      if want[questID] and not watched then AddQuestWatch(i); changed = true
      elseif not want[questID] and watched then RemoveQuestWatch(i); changed = true end
    end
  end
end

return C
