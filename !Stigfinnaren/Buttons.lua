-- Buttons: two action buttons under the arrow, both bindable to keys.
--  * Quest item: the item the current (or a coming) step needs you to use.
--  * Target: targets the mob of the first objective that isn't done yet.
-- They are secure buttons, so they only change outside combat (the game's rule);
-- a change in combat waits until combat ends. Shift-drag to move them.
-- B.ItemFor and B.TargetFor are pure and tested offline.
local _, SF = ...
SF = SF or {}
local B = {}
SF.Buttons = B

B.LOOK_AHEAD = 3   -- also look this many steps ahead for a quest item

local function questsOf(step)
  return (step.todoQuests and #step.todoQuests > 0) and step.todoQuests or step.quests or {}
end

-- Item to use: an item in your bags that starts the quest (Take steps), Questie's item that
-- starts the quest work (sourceItemId) or that the
-- quest needs (requiredSourceItems), if you carry it and it has a "Use:" effect.
function B.ItemFor(steps, Game)
  for k = 1, math.min(#steps, B.LOOK_AHEAD + 1) do
    local s = steps[k]
    if s.kind == "do" or s.kind == "accept" or s.kind == "turnin" then
      for _, q in ipairs(questsOf(s)) do
        local cands = {}
        local src = Game.Questie(q.id, "sourceItemId")
        if type(src) == "number" and src > 0 then cands[#cands + 1] = src end
        local req = Game.Questie(q.id, "requiredSourceItems")
        if type(req) == "table" then for _, i in ipairs(req) do cands[#cands + 1] = i end end
        -- an item that starts the quest: using it opens the quest
        if s.kind == "accept" and q.kind == "QA" then
          local by = Game.Questie(q.id, "startedBy")
          for _, i in ipairs(type(by) == "table" and type(by[3]) == "table" and by[3] or {}) do
            if Game.ItemCount(i) > 0 then return i, q.id end
          end
        end
        for _, item in ipairs(cands) do
          if Game.ItemCount(item) > 0 and Game.ItemUsable(item) then return item, q.id end
        end
      end
    end
  end
  return nil
end

local function unfinishedText(Game, qid)
  local lq = Game.LogQuest(qid)
  if not lq then return nil end
  local out = {}
  for _, o in ipairs(lq.objectives or {}) do
    if not o.done then out[#out + 1] = (o.text or ""):lower() end
  end
  return out
end

-- Mob to target: TUG's own [TAR] tag first, else the quest's objectives (kill
-- objectives, then mobs that drop the objective item). Mobs whose objective is
-- already done are passed over.
function B.TargetFor(step, Game)
  if not step then return nil end
  for _, id in ipairs(step.targets or {}) do
    local name = Game.Npc(id, "name")
    if type(name) == "string" and name ~= "" then return name end
  end
  if step.kind ~= "do" then return nil end
  for _, q in ipairs(questsOf(step)) do
    local open = unfinishedText(Game, q.id)
    local function wanted(name)
      if not open then return true end          -- not in the log yet: anything goes
      for _, t in ipairs(open) do
        if t:find(name:lower(), 1, true) then return true end
      end
      return false
    end
    local obj = Game.Questie(q.id, "objectives")
    local first
    if type(obj) == "table" then
      for _, o in ipairs(obj[1] or {}) do
        local name = Game.Npc(o[1], "name")
        if type(name) == "string" and name ~= "" then
          first = first or name
          if wanted(name) then return name end
        end
      end
      for _, o in ipairs(obj[3] or {}) do
        local itemName = Game.Item(o[1], "name")
        if type(itemName) == "string" and wanted(itemName) then
          for _, npc in ipairs(Game.Item(o[1], "npcDrops") or {}) do
            local name = Game.Npc(npc, "name")
            if type(name) == "string" and name ~= "" then return name end
          end
        end
      end
    end
    if first and not open then return first end
  end
  return nil
end

-- WoW side ----------------------------------------------------------------------
if not CreateFrame then return B end

local SIZE = 36
local holder, itemBtn, targetBtn
local want = {}        -- what the buttons should show, applied outside combat

local function makeButton(name, icon)
  local b = CreateFrame("Button", name, holder, "SecureActionButtonTemplate")
  b:SetSize(SIZE, SIZE)
  b:RegisterForClicks("AnyUp", "AnyDown")
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetAllPoints()
  b.icon:SetTexture(icon)
  b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  local border = b:CreateTexture(nil, "OVERLAY")
  border:SetTexture("Interface\\Buttons\\UI-Quickslot2")
  border:SetPoint("TOPLEFT", -12, 12); border:SetPoint("BOTTOMRIGHT", 12, -12)
  b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  b.key = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmallGray")
  b.key:SetPoint("TOPRIGHT", -2, -2)
  b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
  b.count:SetPoint("BOTTOMRIGHT", -2, 2)
  b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
  if b.cd then b.cd:SetAllPoints() end
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- Shift-drag moves both buttons
  b:RegisterForDrag("LeftButton")
  b:SetScript("OnDragStart", function() if IsShiftKeyDown() and not InCombatLockdown() then holder:StartMoving() end end)
  b:SetScript("OnDragStop", function()
    holder:StopMovingOrSizing()
    local p, _, rp, x, y = holder:GetPoint()
    StigfinnarenDB.buttonsPoint = { p, rp, x, y }
  end)
  b:Hide()
  return b
end

local function keyText(command)
  local key = GetBindingKey and GetBindingKey(command)
  if not key then return "" end
  return (key:gsub("SHIFT%-", "s"):gsub("CTRL%-", "c"):gsub("ALT%-", "a"))
end

local function apply()
  if InCombatLockdown() or not holder then return false end
  if want.item then
    itemBtn:SetAttribute("type", "item")
    itemBtn:SetAttribute("item", "item:" .. want.item)
    itemBtn.icon:SetTexture(SF.Game.ItemIcon(want.item))
    itemBtn.itemId = want.item
    itemBtn:Show()
  else
    itemBtn:SetAttribute("type", nil)
    itemBtn.itemId = nil
    itemBtn:Hide()
  end
  if want.target then
    targetBtn:SetAttribute("type", "macro")
    targetBtn:SetAttribute("macrotext", "/cleartarget\n/target " .. want.target)
    targetBtn.target = want.target
    targetBtn:Show()
  else
    targetBtn:SetAttribute("type", nil)
    targetBtn.target = nil
    targetBtn:Hide()
  end
  -- the target button sits where the item button is when there is no item
  targetBtn:ClearAllPoints()
  if itemBtn:IsShown() then targetBtn:SetPoint("LEFT", itemBtn, "RIGHT", 6, 0)
  else targetBtn:SetPoint("LEFT", holder, "LEFT", 0, 0) end
  itemBtn.key:SetText(keyText("CLICK StigfinnarenItemButton:LeftButton"))
  targetBtn.key:SetText(keyText("CLICK StigfinnarenTargetButton:LeftButton"))
  return true
end

local function refreshCount()
  if itemBtn and itemBtn.itemId then
    local n = SF.Game.ItemCount(itemBtn.itemId)
    itemBtn.count:SetText(n > 1 and n or "")
    local fn = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
    if fn and itemBtn.cd and itemBtn.cd.SetCooldown then
      local start, dur = fn(itemBtn.itemId)
      if start and dur then itemBtn.cd:SetCooldown(start, dur) end
    end
  end
end

function B.Create()
  holder = CreateFrame("Frame", "StigfinnarenButtons", UIParent)
  holder:SetSize(SIZE * 2 + 6, SIZE)
  holder:SetMovable(true)
  holder:SetClampedToScreen(true)
  local pt = StigfinnarenDB.buttonsPoint
  if pt then holder:SetPoint(pt[1], UIParent, pt[2], pt[3], pt[4])
  else holder:SetPoint("TOP", UIParent, "TOP", 0, -215) end   -- below the arrow and its two text lines
  itemBtn = makeButton("StigfinnarenItemButton", "Interface\\Icons\\INV_Misc_Bag_08")
  itemBtn:SetPoint("LEFT", holder, "LEFT", 0, 0)
  itemBtn:SetScript("OnEnter", function(self)
    if not self.itemId then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if GameTooltip.SetItemByID then GameTooltip:SetItemByID(self.itemId) else GameTooltip:AddLine(SF.Game.ItemName(self.itemId)) end
    GameTooltip:AddLine("Stigfinnaren: quest item for this step. Shift-drag to move.", 0.64, 0.60, 0.53, true)
    GameTooltip:Show()
  end)
  targetBtn = makeButton("StigfinnarenTargetButton", "Interface\\Icons\\Ability_Hunter_SniperShot")
  targetBtn:SetScript("OnEnter", function(self)
    if not self.target then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Target: " .. self.target)
    GameTooltip:AddLine("Stigfinnaren: the next mob for this step. Shift-drag to move.", 0.64, 0.60, 0.53, true)
    GameTooltip:Show()
  end)
  B.item, B.target = itemBtn, targetBtn
  SF.On("PLAYER_REGEN_ENABLED", function() if want.dirty and apply() then want.dirty = false end end)
  SF.On("BAG_UPDATE_COOLDOWN", refreshCount)
  SF.On("BAG_UPDATE_DELAYED", refreshCount)
  SF.On("UPDATE_BINDINGS", function() if not InCombatLockdown() then apply() end end)
end

-- Main calls this after each plan with the current step and the ones after it.
function B.Update(current, upcoming)
  if not holder then return end
  local G = SF.Game
  local steps = { current }
  for _, s in ipairs(upcoming or {}) do steps[#steps + 1] = s end
  local item = (current and StigfinnarenDB.buttons) and B.ItemFor(steps, G) or nil
  local target = (current and StigfinnarenDB.buttons) and B.TargetFor(current, G) or nil
  if item ~= want.item or target ~= want.target or want.dirty then
    want.item, want.target = item, target
    want.dirty = not apply()
  end
  refreshCount()
end

return B
