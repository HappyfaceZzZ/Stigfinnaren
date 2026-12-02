-- Auto: the clicks the guide would have you make anyway.
--  * accepts TUG quests the route still wants, hands in TUG quests that are done
--  * picks a quest reward when the choice is obvious (no upgrade among them:
--    take the one that sells for the most; an upgrade is left to you)
--  * flies to the place the current step says, at the flight master
--  * sells gray items and repairs at vendors; tells you when your bags fill up
-- Hold Shift while talking to an NPC to do it yourself. /sf auto, /sf fly,
-- /sf vendor turn the parts on/off. The pure helpers are tested offline.
local _, SF = ...
SF = SF or {}
local A = {}
SF.Auto = A

A.take = {}       -- quest id -> true: TUG accepts the route still wants
A.inGuide = {}    -- quest id -> true: every quest in TUG
A.BAG_WARN = 3    -- warn when this few bag slots are left

-- What the route wants: every quest still to take in the queue (plus quests a
-- friend has that you could join).
function A.SetPlan(sync, extraSteps, inGuide)
  local take = {}
  local function add(s)
    for _, q in ipairs(s.todoQuests or {}) do
      if q.kind == "QA" then take[q.id] = true end
    end
  end
  for _, s in ipairs(sync and sync.queue or {}) do add(s) end
  for _, s in ipairs(extraSteps or {}) do add(s) end
  A.take, A.inGuide = take, inGuide or A.inGuide
end

-- id is known on modern gossip and quest frames; the old greeting frame only gives titles
local function byTitle(set, title, Game)
  if not title then return nil end
  for id in pairs(set) do
    if Game.QuestName(id) == title then return id end
  end
end

function A.WantTake(id, title, Game)
  if id and id > 0 then return A.take[id] == true end
  return byTitle(A.take, title, Game) ~= nil
end

function A.WantHandIn(id, title, Game)
  if id and id > 0 then return A.inGuide[id] == true end
  -- only titles: the quest has to be in your log, and in TUG
  for qid, q in pairs(Game.LogQuests()) do
    if q.title == title and A.inGuide[qid] then return true end
  end
  return false
end

-- Rewards ---------------------------------------------------------------------
-- choices = { { index, usable, equipLoc, ilvl, equippedIlvl, sell, score } }
-- score (from OneForAll's stat weights for your class and spec, when it is installed):
-- { kind = "up" | "new" | "down" | "same" | "worn", pct = change in % of your whole gear }
-- With a score for every usable piece of gear, that decides; otherwise item level does.
-- Returns { index, upgrade = true/false, pct, weights = true } or nil when nothing is known.
local NOT_GEAR = { [""] = true, INVTYPE_BAG = true, INVTYPE_AMMO = true, INVTYPE_QUIVER = true,
                   INVTYPE_TABARD = true, INVTYPE_BODY = true, INVTYPE_NON_EQUIP = true }
local function isGear(c) return c.usable and c.equipLoc and not NOT_GEAR[c.equipLoc] end
function A.PickReward(choices)
  local scored, anyGear = true, false
  for _, c in ipairs(choices or {}) do
    if isGear(c) then
      anyGear = true
      if not c.score then scored = false end
    end
  end
  scored = scored and anyGear
  local best, bestGain, richest, bestSell
  for _, c in ipairs(choices or {}) do
    if isGear(c) then
      local gain
      if scored then
        local k = c.score.kind
        -- "new": nothing of value worn there (an empty slot): always worth it
        if k == "up" then gain = c.score.pct or 0.1 elseif k == "new" then gain = 1000 + (c.score.pct or 0) end
      elseif c.ilvl then
        gain = c.ilvl - (c.equippedIlvl or 0)
        if gain <= 0 then gain = nil end
      end
      if gain and (not bestGain or gain > bestGain) then best, bestGain = c, gain end
    end
    if c.sell and (not bestSell or c.sell > bestSell) then richest, bestSell = c, c.sell end
  end
  if best then
    return { index = best.index, upgrade = true, weights = scored or nil, pct = scored and best.score.pct or nil }
  end
  if richest then return { index = richest.index, upgrade = false, weights = scored or nil } end
  return nil
end

-- OneForAll's Gear Planner Value: the change this item makes to your gear (nil = not installed / no data)
function A.GearScore(link)
  if not link then return nil end
  local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
  if not (isLoaded and isLoaded("OneForAll")) then return nil end
  local ofa = rawget(_G, "OneForAll")
  local GV = type(ofa) == "table" and ofa.GearValue
  local id = tonumber(link:match("item:(%d+)"))
  if type(GV) ~= "table" or type(GV.Change) ~= "function" or not id then return nil end
  local ok, kind, pct = pcall(GV.Change, id, link)
  if not ok or not kind then return nil end
  return { kind = kind, pct = pct }
end

-- Flights ---------------------------------------------------------------------
-- TUG writes "[F Lakeshire]"; the flight master says "Lakeshire, Redridge".
function A.MatchTaxi(target, names)
  if not target or target == "" then return nil end
  local want = target:lower():gsub("^%s+", ""):gsub("%s+$", "")
  local wantTown = want:match("^([^,]+)") or want
  for i, n in ipairs(names) do
    local name = (n or ""):lower()
    if name == want or (name:match("^([^,]+)") or name) == wantTown then return i end
  end
  for i, n in ipairs(names) do
    if (n or ""):lower():find(wantTown, 1, true) then return i end
  end
  return nil
end

-- Money -----------------------------------------------------------------------
function A.Money(copper)
  copper = math.floor(copper or 0)
  local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
  local out = {}
  if g > 0 then out[#out + 1] = g .. "g" end
  if s > 0 then out[#out + 1] = s .. "s" end
  if c > 0 or #out == 0 then out[#out + 1] = c .. "c" end
  return table.concat(out, " ")
end

-- Bags --------------------------------------------------------------------------
local CT = C_Container
local function numSlots(bag) return (CT and CT.GetContainerNumSlots or GetContainerNumSlots)(bag) or 0 end
local function freeSlots(bag)
  local fn = (CT and CT.GetContainerNumFreeSlots) or GetContainerNumFreeSlots
  if not fn then return 0, 0 end
  return fn(bag)
end
local function itemAt(bag, slot)
  if CT and CT.GetContainerItemInfo then
    local i = CT.GetContainerItemInfo(bag, slot)
    if i then return i.quality, i.hyperlink, i.stackCount, i.hasNoValue end
    return nil
  end
  if GetContainerItemInfo then
    local _, count, _, quality, _, _, link, _, noValue = GetContainerItemInfo(bag, slot)
    return quality, link, count, noValue
  end
end
local function useAt(bag, slot) (CT and CT.UseContainerItem or UseContainerItem)(bag, slot) end

-- free slots in normal bags (not quivers, soul bags etc.)
function A.FreeSlots()
  local free = 0
  for bag = 0, 4 do
    local n, kind = freeSlots(bag)
    if (kind or 0) == 0 then free = free + (n or 0) end
  end
  return free
end

-- WoW side ----------------------------------------------------------------------
if not CreateFrame then return A end   -- loaded outside the game (tests)

local function db() return StigfinnarenDB or {} end
local function paused(key) return not db()[key] or (IsShiftKeyDown and IsShiftKeyDown()) end
-- another addon (Leatrix Plus, Ellesmere, OneForAll) already does this job: leave it to them
local function partner(job) return SF.Partners and SF.Partners.By(job) end
local function takePaused() return paused("auto") or partner("accept") end
local function handInPaused() return paused("auto") or partner("turnin") end
local G = SF.Game

local function questId() return GetQuestID and GetQuestID() or 0 end

SF.On("GOSSIP_SHOW", function()
  local GI = C_GossipInfo
  if not (GI and GI.GetActiveQuests) then return end
  if not handInPaused() then
    for _, q in ipairs(GI.GetActiveQuests() or {}) do
      if q.isComplete and A.WantHandIn(q.questID, q.title, G) then return GI.SelectActiveQuest(q.questID) end
    end
  end
  if takePaused() then return end
  for _, q in ipairs(GI.GetAvailableQuests() or {}) do
    if A.WantTake(q.questID, q.title, G) then return GI.SelectAvailableQuest(q.questID) end
  end
end)

SF.On("QUEST_GREETING", function()
  if not handInPaused() then
    for i = 1, (GetNumActiveQuests and GetNumActiveQuests() or 0) do
      local title, complete = GetActiveTitle(i)
      if complete and A.WantHandIn(nil, title, G) then return SelectActiveQuest(i) end
    end
  end
  if takePaused() then return end
  for i = 1, (GetNumAvailableQuests and GetNumAvailableQuests() or 0) do
    if A.WantTake(nil, GetAvailableTitle(i), G) then return SelectAvailableQuest(i) end
  end
end)

SF.On("QUEST_DETAIL", function()
  if takePaused() then return end
  if A.WantTake(questId(), GetTitleText and GetTitleText(), G) then AcceptQuest() end
end)

SF.On("QUEST_PROGRESS", function()
  if handInPaused() then return end
  if IsQuestCompletable() and A.WantHandIn(questId(), GetTitleText and GetTitleText(), G) then CompleteQuest() end
end)

-- equipped item level for an equip location (the lower one for rings/trinkets)
local SLOTS = {
  INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 },
  INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 },
  INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 },
  INVTYPE_CLOAK = { 15 }, INVTYPE_WEAPON = { 16, 17 }, INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 },
  INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 },
  INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 },
}
local function equippedIlvl(loc)
  local low
  for _, slot in ipairs(SLOTS[loc] or {}) do
    local link = GetInventoryItemLink("player", slot)
    local lvl = link and select(4, GetItemInfo(link)) or 0
    if not low or lvl < low then low = lvl end
  end
  return low or 0
end

SF.On("QUEST_COMPLETE", function()
  if paused("auto") then return end
  if not A.WantHandIn(questId(), GetTitleText and GetTitleText(), G) then return end
  local n = GetNumQuestChoices() or 0
  -- another addon hands in quests without a choice itself; choosing a reward is still ours
  if n <= 1 then
    if partner("turnin") then return end
    return GetQuestReward(n)
  end
  local choices = {}
  for i = 1, n do
    local _, _, _, _, usable = GetQuestItemInfo("choice", i)
    local link = GetQuestItemLink("choice", i)
    local name, _, _, ilvl, _, _, _, _, loc, _, sell = GetItemInfo(link or "")
    if not name then return end            -- item not cached yet: let the player choose
    choices[i] = { index = i, usable = usable, equipLoc = loc, ilvl = ilvl, sell = sell,
                   equippedIlvl = equippedIlvl(loc), link = link, score = A.GearScore(link) }
  end
  local pick = A.PickReward(choices)
  if not pick then return end
  local link = choices[pick.index].link
  if pick.upgrade then
    local how = pick.weights and (pick.pct and string.format(" (+%.1f%% for your gear, OneForAll's stat weights)", pick.pct)
                                  or " (an empty slot, OneForAll's stat weights)") or ""
    SF.Print("Pick your reward: " .. link .. " looks like an upgrade" .. how .. ".")
  else
    SF.Print("Took " .. link .. " (sells for " .. A.Money(choices[pick.index].sell) .. ")"
      .. (pick.weights and "; no upgrade for your class by OneForAll's stat weights." or "."))
    GetQuestReward(pick.index)
  end
end)

SF.On("TAXIMAP_OPENED", function()
  if paused("fly") or partner("fly") then return end
  local step = SF.result and SF.result.current
  if not (step and step.kind == "fly" and step.fly) then return end
  local names, reach = {}, {}
  for i = 1, NumTaxiNodes() do
    names[i] = TaxiNodeName(i)
    reach[i] = TaxiNodeGetType(i) == "REACHABLE"
  end
  local i = A.MatchTaxi(step.fly, names)
  if i and reach[i] then
    SF.Print("Flying to " .. names[i] .. ".")
    TakeTaxiNode(i)
  end
end)

SF.On("MERCHANT_SHOW", function()
  if paused("vendor") then return end
  local sold, value = 0, 0
  for bag = 0, partner("sell") and -1 or 4 do
    for slot = 1, numSlots(bag) do
      local quality, link, count, noValue = itemAt(bag, slot)
      if quality == 0 and link and not noValue then
        local price = select(11, GetItemInfo(link)) or 0
        if price > 0 then
          useAt(bag, slot)
          sold, value = sold + 1, value + price * (count or 1)
        end
      end
    end
  end
  local repaired = 0
  if not partner("repair") and CanMerchantRepair and CanMerchantRepair() then
    local cost, can = GetRepairAllCost()
    if can and cost and cost > 0 and GetMoney() >= cost then
      RepairAllItems()
      repaired = cost
    end
  end
  local parts = {}
  if sold > 0 then parts[#parts + 1] = string.format("sold %d gray item%s for %s", sold, sold == 1 and "" or "s", A.Money(value)) end
  if repaired > 0 then parts[#parts + 1] = "repaired for " .. A.Money(repaired) end
  if #parts > 0 then SF.Print(table.concat(parts, ", "):gsub("^%l", string.upper) .. ".") end
end)

-- bags: warn once each time they get (almost) full
local warned = false
SF.On("BAG_UPDATE_DELAYED", function()
  local free = A.FreeSlots()
  A.free = free
  if free <= A.BAG_WARN and not warned then
    warned = true
    SF.Print(string.format("Bags almost full: %d free slot%s. Gray items are sold at the next vendor.",
      free, free == 1 and "" or "s"))
  elseif free > A.BAG_WARN + 2 then
    warned = false
  end
end)

return A
