-- UI: the Stigfinnaren window. Same look as the mockup:
-- title bar, level + XP, "Now" card, "Next" list, class quest suggestions, and a
-- footer with Skipped / Still in log / Later. Plus a one-line compact mode.
local _, SF = ...
local UI = {}
SF.UI = UI
local C = SF.color

local W, PAD = 300, 10          -- W: the window's width (drag the corner to change it)
UI.MIN_W, UI.MAX_W = 280, 600
UI.MIN_ROWS, UI.MAX_ROWS = 3, 10  -- steps under "Next" (drag the corner down for more)
UI.ROW_H = 21
function UI.Rows()
  local n = StigfinnarenDB and StigfinnarenDB.rows or 6
  return math.max(UI.MIN_ROWS, math.min(UI.MAX_ROWS, n))
end
local WHITE = "Interface\\Buttons\\WHITE8x8"
local MEDIA = "Interface\\AddOns\\!Stigfinnaren\\media\\"
UI.MEDIA = MEDIA
local BACKDROP = BackdropTemplateMixin and "BackdropTemplate" or nil

local ICONS = {
  accept    = "Interface\\GossipFrame\\AvailableQuestIcon",
  turnin    = "Interface\\GossipFrame\\ActiveQuestIcon",
  ["do"]    = "Interface\\Icons\\Ability_DualWield",
  fly       = "Interface\\TaxiFrame\\UI-Taxi-Icon-Green",
  fp        = "Interface\\TaxiFrame\\UI-Taxi-Icon-Yellow",
  hearth    = "Interface\\Icons\\INV_Misc_Rune_01",
  sethearth = "Interface\\Icons\\INV_Misc_Rune_01",
  ["goto"]  = "Interface\\Icons\\INV_Misc_Map_01",
  buy       = "Interface\\Icons\\INV_Misc_Coin_02",
  xp        = "Interface\\Icons\\INV_Misc_PocketWatch_01",
  text      = "Interface\\Icons\\INV_Misc_Note_01",
  class     = "Interface\\Icons\\INV_Misc_Book_09",
}
UI.ICONS = ICONS

-- small builders ---------------------------------------------------------
local function solid(parent, layer, c, a)
  local t = parent:CreateTexture(nil, layer or "BACKGROUND")
  t:SetTexture(WHITE)
  t:SetVertexColor(c[1], c[2], c[3], a or 1)
  return t
end

local function text(parent, size, color, template)
  local f = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
  local font, _, flags = f:GetFont()
  f:SetFont(font, size or 11, flags)
  if color then f:SetTextColor(color[1], color[2], color[3]) end
  f:SetJustifyH("LEFT")
  f:SetWordWrap(false)
  return f
end

local function panel(parent, bg, border, kind)
  local f = CreateFrame(kind or "Frame", nil, parent, BACKDROP)
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    f:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
    f:SetBackdropBorderColor(border[1], border[2], border[3], border[4] or 1)
  end
  return f
end

local function statusBar(parent, color, height)
  local s = CreateFrame("StatusBar", nil, parent)
  s:SetStatusBarTexture(WHITE)
  s:SetStatusBarColor(color[1], color[2], color[3])
  s:SetMinMaxValues(0, 1)
  s:SetHeight(height)
  local bg = solid(s, "BACKGROUND", { 0.05, 0.045, 0.035 })
  bg:SetAllPoints()
  return s
end

local function laterButton(parent, label)
  local b = panel(parent, { 0.16, 0.12, 0.20 }, { 0.36, 0.25, 0.53 }, "Button")
  b.label = text(b, 10, C.later)
  b.label:SetPoint("CENTER")
  b.label:SetText(label or "Later")
  b:SetSize(b.label:GetStringWidth() + 12, 16)
  b:SetScript("OnEnter", function(self) self:SetBackdropColor(0.22, 0.16, 0.27, 1) end)
  b:SetScript("OnLeave", function(self) self:SetBackdropColor(0.16, 0.12, 0.20, 1) end)
  return b
end

local function separator(parent)
  local t = solid(parent, "ARTWORK", C.line)
  t:SetHeight(1)
  t:SetPoint("BOTTOMLEFT", 0, 0)
  t:SetPoint("BOTTOMRIGHT", 0, 0)
  return t
end

local function sectionLabel(parent, label)
  local f = text(parent, 9, C.muted)
  f:SetText(label:upper())
  return f
end

-- a rounded "pill": left cap, stretched middle, right cap (media/pill.tga)
local function pillParts(f, sub, inset, h)
  local cap = h / 2 - inset
  local l = f:CreateTexture(nil, "BACKGROUND", nil, sub)
  local m = f:CreateTexture(nil, "BACKGROUND", nil, sub)
  local r = f:CreateTexture(nil, "BACKGROUND", nil, sub)
  for _, t in ipairs({ l, m, r }) do t:SetTexture(MEDIA .. "pill") end
  l:SetTexCoord(0, 0.25, 0, 1); m:SetTexCoord(0.25, 0.75, 0, 1); r:SetTexCoord(0.75, 1, 0, 1)
  l:SetPoint("TOPLEFT", inset, -inset); l:SetPoint("BOTTOMLEFT", inset, inset); l:SetWidth(cap)
  r:SetPoint("TOPRIGHT", -inset, -inset); r:SetPoint("BOTTOMRIGHT", -inset, inset); r:SetWidth(cap)
  m:SetPoint("TOPLEFT", l, "TOPRIGHT"); m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT")
  return { l, m, r }
end

local CHIP_H = 14
local function makeChip(parent)
  local c = CreateFrame("Frame", nil, parent)
  c:SetHeight(CHIP_H)
  c.border = pillParts(c, 0, 0, CHIP_H)
  c.fill = pillParts(c, 1, 1, CHIP_H)
  for _, t in ipairs(c.fill) do t:SetVertexColor(0.08, 0.07, 0.06, 1) end
  c.text = text(c, 10, C.text)
  c.text:SetPoint("CENTER", 0, 0)
  return c
end

-- Lay chips out left to right, wrapping; returns the height used.
local function layoutChips(parent, pool, chips, left, top, maxW)
  local x, y, rows = 0, top, 0
  for i, ch in ipairs(chips) do
    local c = pool[i] or makeChip(parent)
    pool[i] = c
    local col = ch[2] or C.muted
    c.text:SetText(ch[1])
    c.text:SetTextColor(col[1], col[2], col[3])
    for _, t in ipairs(c.border) do t:SetVertexColor(col[1] * 0.45, col[2] * 0.45, col[3] * 0.45, 1) end
    local w = math.min(maxW, c.text:GetStringWidth() + 12)
    c:SetWidth(w)
    if x > 0 and x + w > maxW then x = 0; y = y - (CHIP_H + 3) end
    if x == 0 then rows = rows + 1 end
    c:ClearAllPoints()
    c:SetPoint("TOPLEFT", parent, "TOPLEFT", left + x, y)
    c:Show()
    x = x + w + 4
  end
  for i = #chips + 1, #pool do pool[i]:Hide() end
  return rows * (CHIP_H + 3)
end

local function minutes(secs)
  if not secs then return "" end
  local m = secs / 60
  if m < 1 then return "<1m" end
  return string.format("%.0fm", m)
end

-- window ------------------------------------------------------------------
function UI.Create()
  if UI.frame then return end
  local db = StigfinnarenDB

  local f = panel(UIParent, { 0.11, 0.10, 0.08, 0.96 }, C.border)
  UI.frame = f
  f:SetSize(W, 300)
  f:SetFrameStrata("MEDIUM")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)

  local function savePos(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint()
    db.point = { p, rp, x, y }
    local other = (self == f) and UI.compact or f
    other:ClearAllPoints()
    other:SetPoint(p, UIParent, rp, x, y)
  end
  local pt = db.point or { "TOPRIGHT", "TOPRIGHT", -16, -220 }
  f:SetPoint(pt[1], UIParent, pt[2], pt[3], pt[4])

  -- title bar
  local title = CreateFrame("Frame", nil, f)
  title:SetPoint("TOPLEFT", 1, -1); title:SetPoint("TOPRIGHT", -1, -1); title:SetHeight(24)
  solid(title, "BACKGROUND", { 0.07, 0.06, 0.04 }):SetAllPoints()
  local tl = solid(title, "ARTWORK", C.border); tl:SetHeight(1)
  tl:SetPoint("BOTTOMLEFT"); tl:SetPoint("BOTTOMRIGHT")
  title:EnableMouse(true)
  title:RegisterForDrag("LeftButton")
  title:SetScript("OnDragStart", function() f:StartMoving() end)
  title:SetScript("OnDragStop", function() savePos(f) end)
  -- Ctrl + mouse wheel on the title bar: the whole window bigger or smaller
  title:EnableMouseWheel(true)
  title:SetScript("OnMouseWheel", function(_, delta)
    if not (IsControlKeyDown and IsControlKeyDown()) then return end
    db.scale = math.max(0.7, math.min(1.5, (db.scale or 1) + 0.05 * delta))
    UI.ApplySize()
  end)

  -- the corner: drag sideways for width, down for more steps under "Next"
  local grip = CreateFrame("Button", nil, f)
  UI.grip = grip
  grip:SetSize(14, 14); grip:SetPoint("BOTTOMRIGHT", -1, 1)
  grip:SetFrameLevel((f:GetFrameLevel() or 0) + 10)
  grip.t = grip:CreateTexture(nil, "OVERLAY"); grip.t:SetAllPoints()
  grip.t:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  grip:SetScript("OnEnter", function(self)
    self.t:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Resize")
    GameTooltip:AddLine("Drag sideways: wider or narrower. Down: more steps under Next.", 1, 1, 1, true)
    GameTooltip:AddLine("Ctrl + mouse wheel on the title: the whole window bigger or smaller.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  grip:SetScript("OnLeave", function(self)
    self.t:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up"); GameTooltip:Hide()
  end)
  grip:SetScript("OnMouseDown", function()
    -- keep the top-left corner where it is while the size changes
    local l, t = f:GetLeft(), f:GetTop()
    if l and t then f:ClearAllPoints(); f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t) end
    local sc = f:GetEffectiveScale() or 1
    local x, y = GetCursorPosition()
    UI.sizing = { x = x / sc, y = y / sc, w = W, rows = UI.Rows(), sc = sc }
    grip:SetScript("OnUpdate", function() UI.ResizeTo(GetCursorPosition()) end)
  end)
  grip:SetScript("OnMouseUp", function()
    grip:SetScript("OnUpdate", nil)
    if UI.sizing then UI.sizing = nil; savePos(f) end
  end)

  local name = text(title, 14, C.gold, "GameFontNormal")
  name:SetFont("Fonts\\MORPHEUS.TTF", 15, "")
  name:SetPoint("LEFT", 9, 0)
  name:SetText("Stigfinnaren")

  local min = CreateFrame("Button", nil, title)
  min:SetSize(18, 18); min:SetPoint("RIGHT", -4, 0)
  min.t = text(min, 14, C.muted); min.t:SetPoint("CENTER", 0, 1); min.t:SetText("-")
  min:SetScript("OnClick", function() UI.SetCompact(true) end)
  min:SetScript("OnEnter", function(self)
    self.t:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine("Show as one line"); GameTooltip:Show()
  end)
  min:SetScript("OnLeave", function(self) self.t:SetTextColor(C.muted[1], C.muted[2], C.muted[3]); GameTooltip:Hide() end)

  UI.status = text(title, 10, C.good)
  UI.status:SetPoint("RIGHT", min, "LEFT", -4, 0)
  UI.statusDot = solid(title, "ARTWORK", C.good)
  UI.statusDot:SetSize(5, 5)
  UI.statusDot:SetPoint("RIGHT", UI.status, "LEFT", -4, 0)

  -- level section
  local lv = CreateFrame("Frame", nil, f)
  UI.secLevel = lv
  lv:SetHeight(80)
  separator(lv)
  UI.lvl = text(lv, 11, C.muted); UI.lvl:SetPoint("TOPLEFT", PAD, -7)
  UI.xpText = text(lv, 11, C.muted); UI.xpText:SetPoint("TOPRIGHT", -PAD, -7); UI.xpText:SetJustifyH("RIGHT")
  UI.xpBar = statusBar(lv, C.xp, 8)
  UI.xpBar:SetPoint("TOPLEFT", PAD, -22); UI.xpBar:SetPoint("TOPRIGHT", -PAD, -22)
  UI.xpBar:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("XP")
    GameTooltip:AddLine("Purple: your XP. Striped: XP from the steps shown.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  UI.xpBar:SetScript("OnLeave", function() GameTooltip:Hide() end)
  UI.projected = UI.xpBar:CreateTexture(nil, "ARTWORK")
  UI.projected:SetTexture(MEDIA .. "stripes", "REPEAT", "REPEAT")
  UI.projected:SetHorizTile(true); UI.projected:SetVertTile(true)
  UI.projected:SetVertexColor(0.61, 0.42, 0.94, 0.8)
  UI.projected:SetHeight(8)
  UI.stats = {}
  local sw = (W - 2 * PAD - 8) / 3
  for i, label in ipairs({ "XP / hour", "Next level", "Steps left" }) do
    local s = panel(lv, { 0.14, 0.13, 0.11 }, C.line)
    s:SetSize(sw, 26)
    s:SetPoint("TOPLEFT", PAD + (i - 1) * (sw + 4), -34)
    local l = sectionLabel(s, label); l:SetPoint("TOPLEFT", 5, -3)
    s.value = text(s, 11, C.text, "NumberFontNormalSmall"); s.value:SetPoint("BOTTOMLEFT", 5, 3)
    UI.stats[i] = s
  end
  -- which TUG part the step comes from; hover: every part the route uses now
  UI.guideLine = CreateFrame("Frame", nil, lv)
  UI.guideLine:SetPoint("TOPLEFT", PAD, -63); UI.guideLine:SetPoint("TOPRIGHT", -PAD, -63)
  UI.guideLine:SetHeight(13)
  UI.guideText = text(UI.guideLine, 10, C.muted)
  UI.guideText:SetPoint("LEFT"); UI.guideText:SetPoint("RIGHT")
  UI.guideText:SetWordWrap(false)
  UI.guideLine:SetScript("OnEnter", function(self)
    local r = UI.result
    if not r then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("TUG guide parts in the route")
    -- the part of the step now and the next few in TUG's order
    local cur = UI.nowStep and UI.nowStep.guide
    local list, from = r.guides or {}, 1
    for i, g in ipairs(list) do if g == cur then from = math.max(1, i - 2) end end
    for i = from, math.min(#list, from + 7) do
      local g = list[i]
      local c = (g == cur) and C.gold or C.text
      GameTooltip:AddLine(g.name, c[1], c[2], c[3])
    end
    GameTooltip:AddLine("Stigfinnaren picks the parts for your level, faction and race, and the best step among them.",
      C.muted[1], C.muted[2], C.muted[3], true)
    GameTooltip:AddLine("Click: pick the part to start from.", C.gold[1], C.gold[2], C.gold[3], true)
    GameTooltip:Show()
  end)
  UI.guideLine:SetScript("OnLeave", function() GameTooltip:Hide() end)
  UI.guideLine:EnableMouse(true)
  UI.guideLine:SetScript("OnMouseUp", function() GameTooltip:Hide(); UI.ToggleGuideMenu() end)

  -- group section: one line per friend
  local gs = CreateFrame("Frame", nil, f)
  UI.secGroup = gs
  separator(gs)
  local gl = sectionLabel(gs, "Group"); gl:SetPoint("TOPLEFT", PAD, -7)
  UI.memberRows = {}
  for i = 1, 4 do
    local r = CreateFrame("Frame", nil, gs)
    r:SetHeight(16)
    r:SetPoint("TOPLEFT", PAD, -20 - (i - 1) * 17); r:SetPoint("TOPRIGHT", -PAD, -20 - (i - 1) * 17)
    r.right = text(r, 10, C.muted, "NumberFontNormalSmall"); r.right:SetPoint("RIGHT"); r.right:SetJustifyH("RIGHT")
    r.bar = statusBar(r, C.xp, 3); r.bar:SetWidth(50); r.bar:SetPoint("RIGHT", r.right, "LEFT", -8, 0)
    r.left = text(r, 11, C.text); r.left:SetPoint("LEFT"); r.left:SetPoint("RIGHT", r.bar, "LEFT", -6, 0)
    UI.memberRows[i] = r
  end
  -- level solo / share the route: for a group that's only social (same as /sf solo)
  UI.soloBtn = laterButton(gs, "Level solo")
  UI.soloBtn:SetPoint("TOPRIGHT", -PAD, -4)
  UI.soloBtn:SetScript("OnClick", function() SF.SetOption("solo", not StigfinnarenDB.solo) end)
  UI.soloBtn:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    if StigfinnarenDB.solo then
      GameTooltip:AddLine("Share the route")
      GameTooltip:AddLine("Level together: one route for everyone in the group with Stigfinnaren.", 1, 1, 1, true)
    else
      GameTooltip:AddLine("Level solo")
      GameTooltip:AddLine("Only grouped for fun? Keep your own route; Later and the cards work as when you play alone.", 1, 1, 1, true)
    end
    GameTooltip:Show()
  end)
  UI.soloBtn:HookScript("OnLeave", function() GameTooltip:Hide() end)
  UI.soloNote = text(gs, 11, C.muted)
  UI.soloNote:SetPoint("TOPLEFT", PAD, -22)
  gs:Hide()

  -- "Now" section
  local now = CreateFrame("Frame", nil, f)
  UI.secNow = now
  separator(now)
  local nl = sectionLabel(now, "Now"); nl:SetPoint("TOPLEFT", PAD, -7)
  local card = panel(now, { 0.14, 0.13, 0.11 }, C.border)
  UI.card = card
  card:SetPoint("TOPLEFT", PAD, -20); card:SetPoint("TOPRIGHT", -PAD, -20)
  card:EnableMouse(true)
  card:SetScript("OnEnter", function(self) UI.Tooltip(self, UI.nowStep) end)
  card:SetScript("OnMouseUp", function()
    if UI.nowShare and UI.onShare then UI.onShare(UI.nowShare)
    elseif UI.nowStep and UI.onOpenStep then GameTooltip:Hide(); UI.onOpenStep(UI.nowStep) end
  end)
  card:SetScript("OnLeave", function() GameTooltip:Hide() end)
  card.icon = card:CreateTexture(nil, "ARTWORK"); card.icon:SetSize(20, 20); card.icon:SetPoint("TOPLEFT", 8, -8)
  card.title = text(card, 14, C.text, "GameFontHighlight")
  card.title:SetPoint("LEFT", card.icon, "RIGHT", 7, 0); card.title:SetWidth(W - 2 * PAD - 43)
  card.where = text(card, 11, C.muted)
  card.where:SetPoint("TOPLEFT", 8, -32); card.where:SetPoint("TOPRIGHT", -8, -32)
  card.unlock = text(card, 11, C.unlock)
  card.tip = text(card, 11, C.text)
  card.tip:SetWordWrap(true); card.tip:SetJustifyV("TOP"); card.tip:SetMaxLines(3)
  card.chipPool = {}
  card.objLabel = text(card, 10, C.muted)
  card.objBar = statusBar(card, C.good, 5)
  card.objCount = text(card, 10, C.text, "NumberFontNormalSmall"); card.objCount:SetJustifyH("RIGHT")
  card.auto = text(card, 10, C.good); card.auto:SetText("Checked off automatically")
  -- gold glow when a step is done (UI.Flash)
  card.flash = solid(card, "OVERLAY", C.gold, 0.35); card.flash:SetAllPoints(); card.flash:Hide()
  card.later = laterButton(card)
  card.later:SetScript("OnClick", function() if UI.onLater and UI.nowStep then UI.onLater(UI.nowStep) end end)
  -- a step without a quest (fly, hearth, a note) can be checked off by hand
  card.done = laterButton(card, "Done")
  card.done.label:SetTextColor(C.good[1], C.good[2], C.good[3])
  card.done:SetScript("OnClick", function() if UI.onDone and UI.nowStep then UI.onDone(UI.nowStep) end end)

  -- "Next" section
  local nx = CreateFrame("Frame", nil, f)
  UI.secNext = nx
  separator(nx)
  local sl = sectionLabel(nx, "Next"); sl:SetPoint("TOPLEFT", PAD, -7)
  UI.rows = {}
  for i = 1, UI.MAX_ROWS do
    local r = CreateFrame("Button", nil, nx)
    r:SetHeight(20)
    r:SetPoint("TOPLEFT", PAD - 4, -20 - (i - 1) * 21); r:SetPoint("TOPRIGHT", -PAD + 4, -20 - (i - 1) * 21)
    local hl = solid(r, "HIGHLIGHT", { 1, 1, 1 }, 0.05); hl:SetAllPoints()
    r.grp = solid(r, "ARTWORK", C.good); r.grp:SetWidth(2)
    r.grp:SetPoint("TOPLEFT"); r.grp:SetPoint("BOTTOMLEFT")
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(16, 16); r.icon:SetPoint("LEFT", 5, 0)
    r.meta = text(r, 10, C.muted, "NumberFontNormalSmall"); r.meta:SetPoint("RIGHT", -4, 0); r.meta:SetJustifyH("RIGHT")
    r.name = text(r, 12, C.text); r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0); r.name:SetPoint("RIGHT", r.meta, "LEFT", -6, 0)
    r.later = laterButton(r); r.later:SetPoint("RIGHT", -4, 0); r.later:Hide()
    local function leave()
      if not r:IsMouseOver() then r.later:Hide(); r.meta:Show(); GameTooltip:Hide() end
    end
    r:SetScript("OnEnter", function(self)
      if self.step and self.step.todoQuests and #self.step.todoQuests > 0 then self.later:Show(); self.meta:Hide() end
      UI.Tooltip(self, self.step)
    end)
    r:SetScript("OnLeave", leave)
    r.later:HookScript("OnLeave", leave)
    r.later:SetScript("OnClick", function() if UI.onLater and r.step then UI.onLater(r.step) end end)
    UI.rows[i] = r
  end

  -- suggestions (class quests)
  local sg = CreateFrame("Frame", nil, f)
  UI.secSugg = sg
  separator(sg)
  local sgl = sectionLabel(sg, "Suggestions"); sgl:SetPoint("TOPLEFT", PAD, -7)
  UI.suggCards = {}
  for i = 1, 2 do
    local c = panel(sg, { 0.16, 0.13, 0.08 }, { 0.48, 0.31, 0.13 })
    c:SetHeight(42)
    c:SetPoint("TOPLEFT", PAD, -20 - (i - 1) * 46); c:SetPoint("TOPRIGHT", -PAD, -20 - (i - 1) * 46)
    c.title = text(c, 11, C.warn, "GameFontNormalSmall"); c.title:SetPoint("TOPLEFT", 8, -6); c.title:SetPoint("TOPRIGHT", -8, -6)
    c.body = text(c, 10, C.text); c.body:SetPoint("TOPLEFT", 8, -22); c.body:SetWidth(W - 2 * PAD - 80)
    c.body:SetWordWrap(true); c.body:SetJustifyV("TOP"); c.body:SetMaxLines(3)
    c.later = laterButton(c); c.later:SetPoint("BOTTOMRIGHT", -6, 5)
    c.later:SetScript("OnClick", function() if UI.onDismiss and c.id then UI.onDismiss(c.id) end end)
    c.no = laterButton(c, "No"); c.no:SetPoint("BOTTOMRIGHT", -6, 5)
    c.no:SetScript("OnClick", function() if UI.onAnswer and c.id then UI.onAnswer(c.id, false) end end)
    c.yes = laterButton(c, "Yes"); c.yes:SetPoint("RIGHT", c.no, "LEFT", -4, 0)
    c.yes:SetScript("OnClick", function() if UI.onAnswer and c.id then UI.onAnswer(c.id, true) end end)
    UI.suggCards[i] = c
  end

  -- from your other addons: one line each (GearQuest, Attune/OneForAll, AllClassPlan...)
  local ad = CreateFrame("Frame", nil, f)
  UI.secAddons = ad
  separator(ad)
  local head = CreateFrame("Button", nil, ad)
  head:SetPoint("TOPLEFT", PAD, -4); head:SetPoint("TOPRIGHT", -PAD, -4); head:SetHeight(14)
  UI.addonsLabel = sectionLabel(head, "From your addons"); UI.addonsLabel:SetPoint("LEFT")
  UI.addonsCount = text(head, 9, C.muted); UI.addonsCount:SetPoint("RIGHT"); UI.addonsCount:SetJustifyH("RIGHT")
  head:SetScript("OnClick", function()
    StigfinnarenDB.addonsCollapsed = not StigfinnarenDB.addonsCollapsed
    UI.Render()
  end)
  UI.addonsHead = head
  UI.addonRows = {}
  for i = 1, 6 do
    local r = CreateFrame("Button", nil, ad)
    r:SetHeight(17)
    r:SetPoint("TOPLEFT", PAD - 4, -20 - (i - 1) * 17); r:SetPoint("TOPRIGHT", -PAD + 4, -20 - (i - 1) * 17)
    local hl = solid(r, "HIGHLIGHT", { 1, 1, 1 }, 0.05); hl:SetAllPoints()
    r.label = text(r, 10, C.gold); r.label:SetPoint("LEFT", 4, 0); r.label:SetWidth(58)
    r.text = text(r, 11, C.text); r.text:SetPoint("LEFT", r.label, "RIGHT", 4, 0); r.text:SetPoint("RIGHT", -4, 0)
    r:SetScript("OnEnter", function(self)
      if not self.line then return end
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      GameTooltip:AddLine(self.line.label)
      for _, l in ipairs(self.line.tip or {}) do GameTooltip:AddLine(l, 1, 1, 1, true) end
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:SetScript("OnClick", function(self)
      if self.line and UI.onAddonLine then GameTooltip:Hide(); UI.onAddonLine(self.line) end
    end)
    UI.addonRows[i] = r
  end

  -- footer + drawer
  local ft = CreateFrame("Frame", nil, f)
  UI.secFoot = ft
  UI.footBtns = {}
  for i, key in ipairs({ "skipped", "behind", "later" }) do
    local b = CreateFrame("Button", nil, ft)
    b.t = text(b, 11, key == "later" and C.later or C.muted)
    b.t:SetPoint("LEFT")
    b:SetHeight(16)
    b.key = key
    b:SetScript("OnClick", function(self)
      UI.drawer = (UI.drawer ~= self.key) and self.key or nil
      UI.Render()
    end)
    b:SetScript("OnEnter", function(self) self.t:SetAlpha(0.75) end)
    b:SetScript("OnLeave", function(self) self.t:SetAlpha(1) end)
    UI.footBtns[i] = b
  end
  UI.drawerRows = {}
  for i = 1, 10 do
    local r = CreateFrame("Frame", nil, ft)
    r:SetHeight(18)
    r.right = text(r, 10, C.muted); r.right:SetPoint("RIGHT", -2, 0); r.right:SetJustifyH("RIGHT")
    r.left = text(r, 11, C.text); r.left:SetPoint("LEFT", 2, 0); r.left:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
    r.btn = laterButton(r, "Do now"); r.btn:SetPoint("RIGHT", -2, 0)
    r.btn:SetScript("OnClick", function() if UI.onBringBack and r.questId then UI.onBringBack(r.questId) end end)
    UI.drawerRows[i] = r
  end
  UI.drawerMore = text(ft, 10, C.muted)

  -- compact one-line mode
  local cp = panel(UIParent, { 0.11, 0.10, 0.08, 0.96 }, C.border, "Button")
  UI.compact = cp
  cp:SetSize(W, 34)
  cp:SetFrameStrata("MEDIUM")
  cp:SetClampedToScreen(true)
  cp:SetMovable(true)
  cp:RegisterForDrag("LeftButton")
  cp:SetScript("OnDragStart", function(self) self:StartMoving() end)
  cp:SetScript("OnDragStop", savePos)
  cp:SetPoint(pt[1], UIParent, pt[2], pt[3], pt[4])
  cp.icon = cp:CreateTexture(nil, "ARTWORK"); cp.icon:SetSize(16, 16); cp.icon:SetPoint("LEFT", cp, "TOPLEFT", 8, -14)
  cp.meta = text(cp, 10, C.later, "NumberFontNormalSmall"); cp.meta:SetPoint("RIGHT", cp, "TOPRIGHT", -8, -14); cp.meta:SetJustifyH("RIGHT")
  cp.name = text(cp, 12, C.text, "GameFontHighlight"); cp.name:SetPoint("LEFT", cp.icon, "RIGHT", 6, 0); cp.name:SetPoint("RIGHT", cp.meta, "LEFT", -6, 0)
  cp.bar = statusBar(cp, C.good, 3); cp.bar:SetPoint("BOTTOMLEFT", 8, 5); cp.bar:SetPoint("BOTTOMRIGHT", -8, 5)
  cp:SetScript("OnClick", function() UI.SetCompact(false) end)
  cp:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("Stigfinnaren")
    GameTooltip:AddLine("Click to show the full window.", 1, 1, 1)
    GameTooltip:Show()
  end)
  cp:SetScript("OnLeave", function() GameTooltip:Hide() end)
  UI.ApplySize()

  UI.SetCompact(db.compact)
end

-- the width and the number of "Next" rows from the saved settings
function UI.ApplySize()
  local db = StigfinnarenDB or {}
  W = math.max(UI.MIN_W, math.min(UI.MAX_W, math.floor(db.width or 300)))
  if not UI.frame then return end
  UI.frame:SetWidth(W)
  UI.compact:SetWidth(W)
  if UI.guideMenu then UI.guideMenu:SetWidth(W) end
  local sw = (W - 2 * PAD - 8) / 3
  for i, st in ipairs(UI.stats) do
    st:SetWidth(sw)
    st:ClearAllPoints(); st:SetPoint("TOPLEFT", PAD + (i - 1) * (sw + 4), -34)
  end
  UI.card.title:SetWidth(W - 2 * PAD - 43)
  for _, c in ipairs(UI.suggCards) do c.body:SetWidth(W - 2 * PAD - 80) end
  local sc = db.scale or 1
  UI.frame:SetScale(sc); UI.compact:SetScale(sc)
end

-- while dragging the corner: cursor position (screen pixels) -> width and rows
function UI.ResizeTo(cx, cy)
  local z = UI.sizing
  if not z then return end
  local db = StigfinnarenDB
  cx, cy = cx / z.sc, cy / z.sc
  local w = math.max(UI.MIN_W, math.min(UI.MAX_W, math.floor(z.w + (cx - z.x) + 0.5)))
  local rows = math.max(UI.MIN_ROWS, math.min(UI.MAX_ROWS, z.rows + math.floor((z.y - cy) / UI.ROW_H + 0.5)))
  local moreRows = rows ~= UI.Rows()
  if w == W and not moreRows then return end
  db.width, db.rows = w, rows
  UI.ApplySize()
  if moreRows and UI.onResize then UI.onResize() else UI.Render() end
end

function UI.SetCompact(on)
  StigfinnarenDB.compact = on and true or false
  if not UI.frame then return end
  if StigfinnarenDB.hidden then UI.frame:Hide(); UI.compact:Hide(); return end
  UI.frame:SetShown(not on)
  UI.compact:SetShown(on and true or false)
end

function UI.Toggle()
  StigfinnarenDB.hidden = not StigfinnarenDB.hidden
  UI.SetCompact(StigfinnarenDB.compact)
  if SF.Map then SF.Map.Refresh() end
end

-- A short gold glow over the now card when a step gets done.
local flashTicker
function UI.Flash()
  local f = UI.card and UI.card.flash
  if not f then return end
  if flashTicker then flashTicker:Cancel() end
  local n, steps = 0, 12
  f:SetAlpha(1); f:Show()
  flashTicker = C_Timer.NewTicker(0.05, function()
    n = n + 1
    f:SetAlpha(1 - n / steps)
    if n >= steps then f:Hide(); flashTicker:Cancel(); flashTicker = nil end
  end, steps)
end

function UI.Tooltip(owner, step)
  if not step then return end
  GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
  GameTooltip:AddLine(SF.Sync.Label(step, SF.Game), C.text[1], C.text[2], C.text[3])
  GameTooltip:AddLine(step.guide.name, C.muted[1], C.muted[2], C.muted[3])
  local inf = UI.extra and UI.extra.info and UI.extra.info[step]
  if inf and inf.reasons and #inf.reasons > 0 then
    GameTooltip:AddLine(table.concat(inf.reasons, ", "), C.good[1], C.good[2], C.good[3], true)
  end
  for _, n in ipairs(step.notes or {}) do GameTooltip:AddLine(n, 1, 1, 1, true) end
  if type(owner.grp) == "table" and owner.grp:IsShown() then
    GameTooltip:AddLine("Green line: same area as the step above.", C.good[1], C.good[2], C.good[3], true)
  end
  if type(owner.meta) == "table" then
    GameTooltip:AddLine("Right: XP from the step and about how long it takes.", C.muted[1], C.muted[2], C.muted[3], true)
  end
  -- why this quest is on the route (the same as /sf quest)
  local q = step.todoQuests and step.todoQuests[1]
  if q and UI.questInfo then
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Why this quest?", C.gold[1], C.gold[2], C.gold[3])
    for _, line in ipairs(UI.questInfo(q.id)) do GameTooltip:AddLine(line, C.muted[1], C.muted[2], C.muted[3], true) end
  end
  if owner == UI.card and not UI.nowShare then
    GameTooltip:AddLine("Click: open the map here, with the quest selected.", C.muted[1], C.muted[2], C.muted[3], true)
  end
  GameTooltip:Show()
end

-- render --------------------------------------------------------------------
local function objectiveFor(step)
  if not step or step.kind ~= "do" then return nil end
  for _, q in ipairs(step.todoQuests or {}) do
    local lq = SF.Game.LogQuest(q.id)
    if lq then
      for i, o in ipairs(lq.objectives) do
        if (not q.objective or q.objective == i) and not o.done then return o end
      end
    end
  end
  return nil
end

local function inLog(step)
  for _, q in ipairs(step.todoQuests or {}) do
    if SF.Game.LogQuest(q.id) then return true end
  end
  return false
end

local function xpText(xp, exact)
  if not xp or xp <= 0 then return nil end
  return (exact and "+" or "~") .. SF.Num(xp)
end

local function rowMeta(step, inf)
  local parts = {}
  local xp = inf and xpText(inf.xp, inf.xpExact)
  if xp then parts[#parts + 1] = xp end
  if inf and inf.secs then parts[#parts + 1] = minutes(inf.secs) end
  return table.concat(parts, " | ")
end

-- Guide menu: every TUG part for you; click one to start the route there -----------------
local MENU_ROWS = 18
function UI.FillGuideMenu()
  local m, r = UI.guideMenu, UI.result
  if not (m and r) then return end
  local items = { { label = "Automatic (TUG order)", name = nil } }
  for _, g in ipairs(r.guides or {}) do items[#items + 1] = { label = g.name, name = g.name } end
  m.items = items
  m.offset = math.max(0, math.min(m.offset or 0, #items - MENU_ROWS))
  local cur = r.current and r.current.guide
  for i, row in ipairs(m.rows) do
    local it = items[i + m.offset]
    if it then
      local picked = (it.name == nil and not r.picked) or (it.name and it.name == r.picked)
      local c = (cur and it.name == cur.name) and C.gold or (it.name == nil and C.good or C.text)
      row.t:SetText((picked and "> " or "   ") .. it.label)
      row.t:SetTextColor(c[1], c[2], c[3])
      row.item = it
      row:Show()
    else
      row:Hide()
    end
  end
  m.more:SetText((#items > MENU_ROWS) and string.format("%d-%d of %d  (mouse wheel)", m.offset + 1,
    math.min(#items, m.offset + MENU_ROWS), #items) or "")
end

function UI.ToggleGuideMenu()
  local m = UI.guideMenu
  if not m then
    m = panel(UIParent, { 0.09, 0.08, 0.07 }, C.border)
    UI.guideMenu = m
    m:SetFrameStrata("DIALOG")
    m:SetSize(W, MENU_ROWS * 16 + 30)
    m:EnableMouse(true)
    m:EnableMouseWheel(true)
    m.title = text(m, 10, C.muted); m.title:SetPoint("TOPLEFT", 8, -6)
    m.title:SetText("START THE ROUTE AT")
    m.rows = {}
    for i = 1, MENU_ROWS do
      local b = CreateFrame("Button", nil, m)
      b:SetHeight(16)
      b:SetPoint("TOPLEFT", 4, -20 - (i - 1) * 16); b:SetPoint("TOPRIGHT", -4, -20 - (i - 1) * 16)
      b.hl = b:CreateTexture(nil, "BACKGROUND"); b.hl:SetAllPoints(); b.hl:SetColorTexture(1, 1, 1, 0.08); b.hl:Hide()
      b.t = text(b, 11, C.text); b.t:SetPoint("LEFT", 4, 0); b.t:SetPoint("RIGHT", -4, 0); b.t:SetWordWrap(false)
      b:SetScript("OnEnter", function(self) self.hl:Show() end)
      b:SetScript("OnLeave", function(self) self.hl:Hide() end)
      b:SetScript("OnClick", function(self)
        m:Hide()
        if UI.onPickGuide and self.item then UI.onPickGuide(self.item.name) end
      end)
      m.rows[i] = b
    end
    m.more = text(m, 9, C.muted); m.more:SetPoint("BOTTOMRIGHT", -8, 5)
    m:SetScript("OnMouseWheel", function(self, delta)
      self.offset = (self.offset or 0) - delta * 3
      UI.FillGuideMenu()
    end)

    m:Hide()
  end
  if m:IsShown() then m:Hide(); return end
  m:ClearAllPoints()
  m:SetPoint("TOPRIGHT", UI.guideLine, "BOTTOMRIGHT", PAD, -4)
  -- open with the current part in view
  local r, cur = UI.result, UI.result and UI.result.current and UI.result.current.guide
  m.offset = 0
  for i, g in ipairs(r and r.guides or {}) do if g == cur then m.offset = math.max(0, i + 1 - 4) end end
  UI.FillGuideMenu()
  m:Show()
end

-- The part shown on the guide line: the one you're in. While the route is still in (or
-- before) the part you picked, that part with "(picked)" (the first steps can be its "Take"
-- steps from the part before). Returns name, picked.
function UI.GuideLineName(r)
  local cur = r.current and r.current.guide
  if not r.picked then return cur and cur.name, false end
  if not cur then return r.picked, true end
  local ci, pi
  for i, g in ipairs(r.guides or {}) do
    if g == cur then ci = i end
    if g.name == r.picked then pi = i end
  end
  if ci and pi and ci > pi then return cur.name, false end
  return r.picked, true
end

-- Which TUG part a step is for. A step from a part before the one you picked is
-- one TUG takes early (Redridge quests at the end of 20-22): say so.
function UI.WhereText(step, r)
  local name = step.guide.name
  if r and r.picked and name ~= r.picked then
    for _, g in ipairs(r.guides or {}) do
      if g.name == name then return "Taken early for " .. r.picked end
      if g.name == r.picked then break end
    end
  end
  return name
end

function UI.Render()
  local r, x = UI.result, UI.extra or {}
  if not (UI.frame and r) then return end
  local G = SF.Game
  local p = r.player
  local info = x.info or {}

  UI.status:SetText(UI.statusText or "following you")

  -- level + xp
  local lvl = "Level " .. SF.Colorize(tostring(p.level), C.text)
  if x.ahead and math.abs(x.ahead) >= 0.2 then
    local s = string.format("%.1f", math.abs(x.ahead)):gsub("%.", ",")
    lvl = lvl .. "   " .. (x.ahead > 0 and SF.Colorize(s .. " levels ahead of TUG", C.good)
                                       or SF.Colorize(s .. " levels behind TUG", C.warn))
  end
  UI.lvl:SetText(lvl)
  UI.xpText:SetText(SF.Num(p.xp) .. " / " .. SF.Num(p.xpMax))
  local frac = p.xp / math.max(1, p.xpMax)
  UI.xpBar:SetValue(frac)
  local bw = UI.xpBar:GetWidth()
  local proj = math.min(x.projected or 0, p.xpMax - p.xp) / math.max(1, p.xpMax)
  UI.projected:ClearAllPoints()
  UI.projected:SetPoint("LEFT", UI.xpBar, "LEFT", bw * frac, 0)
  UI.projected:SetWidth(math.max(0.01, bw * proj))
  UI.projected:SetShown(proj > 0)
  UI.MainBarStripes(frac, proj)
  UI.stats[1].value:SetText(x.rate and SF.Num(x.rate) or (x.routeRate and ("~" .. SF.Num(x.routeRate))) or "-")
  UI.stats[2].value:SetText(x.eta and ("~" .. x.eta .. " min") or "-")
  UI.stats[3].value:SetText(r.leftInGuide and tostring(r.leftInGuide) or "-")
  local gname, gpicked = UI.GuideLineName(r)
  UI.guideText:SetText("Guide: " .. SF.Colorize(gname or "-", C.text)
    .. (gpicked and SF.Colorize("  (picked)", C.gold) or "") .. SF.Colorize("  v", C.muted))
  if UI.guideMenu and UI.guideMenu:IsShown() then UI.FillGuideMenu() end

  -- group
  local members = x.members
  local party = G.InRealParty and G.InRealParty()
  local function soloButton(label)
    UI.soloBtn.label:SetText(label)
    UI.soloBtn:SetWidth(UI.soloBtn.label:GetStringWidth() + 12)
    UI.soloBtn:SetShown(party and true or false)
  end
  UI.soloNote:Hide()
  if members and #members > 0 then
    soloButton("Level solo")
    for i, row in ipairs(UI.memberRows) do
      local m = members[i]
      if m then
        local name = SF.Colorize(m.name, C.text) .. SF.Colorize("  lvl " .. (m.level or "?"), C.muted)
        if m.planner then name = name .. SF.Colorize("  leads", C.gold) end
        if m.catchup then name = name .. SF.Colorize("  catching up", C.good) end
        if m.ahead then name = name .. SF.Colorize(m.waits and "  waits" or "  ahead", C.gold) end
        row.left:SetText(name)
        local far = m.dist and m.dist > 100
        local c = (m.dist == nil or far) and C.warn or C.muted
        if m.part and m.part.name then
          -- a split group: which part they're on and about how long it has left
          -- (no XP bar then: the name needs the room)
          row.right:SetText(string.format("%s, ~%d min", SF.Group.ShortPart(m.part.name, 18), math.max(1, math.ceil((m.part.secs or 0) / 60))))
          c = C.muted
          row.bar:SetWidth(1)
          row.bar:SetAlpha(0)
        else
          row.right:SetText(m.dist and (SF.Num(m.dist) .. " yd") or m.zone or "other zone")
          row.bar:SetWidth(50)
          row.bar:SetAlpha(1)
        end
        row.right:SetTextColor(c[1], c[2], c[3])
        row.bar:SetValue(m.frac or 0)
        row:Show()
      else
        row:Hide()
      end
    end
    local n = math.min(#members, #UI.memberRows)
    UI.secGroup:SetHeight(20 + n * 17 + 4)
    UI.secGroup:Show()
  elseif party then
    -- in a group without a shared route: you level solo, or nobody else has Stigfinnaren
    for _, row in ipairs(UI.memberRows) do row:Hide() end
    local solo = StigfinnarenDB.solo
    soloButton(solo and "Share the route" or "Level solo")
    UI.soloNote:SetText(solo and "Levelling on your own" or "Nobody else here has Stigfinnaren")
    UI.soloNote:Show()
    UI.secGroup:SetHeight(20 + 17 + 4)
    UI.secGroup:Show()
  else
    UI.secGroup:Hide()
  end

  -- now card
  local card, step = UI.card, r.current
  UI.nowStep = step
  UI.nowShare = nil
  local inf = step and info[step]
  local y = -32
  if step then
    card.icon:SetTexture(ICONS[step.kind] or ICONS.text)
    card.title:SetText(SF.Sync.Label(step, G))
    local tc = (inf and inf.color) or C.text
    card.title:SetTextColor(tc[1], tc[2], tc[3])
    card.where:SetText(UI.WhereText(step, r))
  else
    card.icon:SetTexture(ICONS.text)
    card.title:SetText(UI.emptyTitle or "All done!")
    card.title:SetTextColor(C.text[1], C.text[2], C.text[3])
    card.where:SetText(UI.emptyText or "No steps left in the guide.")
  end
  y = y - 15

  -- what this hand-in opens further along (in the same color as those steps below and on the map)
  local opens = inf and inf.unlocks
  if opens and #opens > 0 then
    local names = {}
    for _, o in ipairs(opens) do names[#names + 1] = SF.Colorize(o.name, o.color or C.unlock) end
    card.unlock:SetText(SF.Colorize("Unlocks: ", C.muted) .. table.concat(names, ", ")
      .. SF.Colorize(" - hand in first", C.muted))
    card.unlock:ClearAllPoints(); card.unlock:SetPoint("TOPLEFT", 8, y); card.unlock:SetPoint("TOPRIGHT", -8, y)
    card.unlock:Show()
    y = y - 15
  else
    card.unlock:Hide()
  end

  local tip = step and step.notes and step.notes[#step.notes]
  if tip and tip ~= "" then
    card.tip:SetText(tip)
    card.tip:ClearAllPoints(); card.tip:SetPoint("TOPLEFT", 8, y); card.tip:SetPoint("TOPRIGHT", -8, y)
    card.tip:Show()
    y = y - card.tip:GetStringHeight() - 4
  else
    card.tip:Hide()
  end

  local chips = {}
  if step then
    local xp = inf and xpText(inf.value or inf.xp, inf.xpExact)
    if xp then
      local tail = (step.kind == "turnin") and " XP" or " XP on turn-in"
      chips[#chips + 1] = { xp .. tail, { 0.80, 0.71, 1 } }
    elseif inf and inf.killXP then
      chips[#chips + 1] = { "~" .. SF.Num(inf.killXP) .. " XP from kills", { 0.80, 0.71, 1 } }
    end
    if inf and inf.dist then
      chips[#chips + 1] = { inf.dist < 15 and "here" or (SF.Num(inf.dist) .. " yd away"), C.info }
    elseif inLog(step) and step.kind ~= "accept" then
      chips[#chips + 1] = { "in log", C.info }
    end
    local g = inf and inf.grind
    if g then
      chips[#chips + 1] = { string.format("~%d kills, %d XP each, about %d min", g.kills, g.perKill, math.ceil(g.secs / 60)), { 0.80, 0.71, 1 } }
    end
    local grp = inf and inf.group
    if grp then
      if grp.who and grp.who ~= "all" then chips[#chips + 1] = { "for " .. grp.who, C.later } end
      if grp.catchup then chips[#chips + 1] = { "helping " .. grp.catchup .. " catch up", C.good } end
      if grp.share then
        chips[#chips + 1] = { "Share with " .. table.concat(grp.share.names, ", ") .. " (click)", C.gold }
        UI.nowShare = grp.share.id
      end
      if grp.getFrom then chips[#chips + 1] = { "ask " .. grp.getFrom .. " to share", C.gold } end
      if grp.blocked then chips[#chips + 1] = { "you: " .. grp.blocked, C.muted } end
      if #grp.wait > 0 then chips[#chips + 1] = { "Wait for " .. table.concat(grp.wait, ", "), C.warn } end
      if #grp.progress > 0 then chips[#chips + 1] = { table.concat(grp.progress, ", "), C.info } end
    end
    for _, reason in ipairs(inf and inf.reasons or {}) do chips[#chips + 1] = { reason, C.good } end
    if inf and inf.gear then chips[#chips + 1] = { "gear: " .. inf.gear, C.gold } end
    if inf and inf.dungeon then chips[#chips + 1] = { inf.dungeon .. " quest", C.info } end
    for _, q in ipairs(step.todoQuests or {}) do
      if q.unlocks then chips[#chips + 1] = { "unlocks " .. q.unlocks, C.good } end
      if q.minLevel and q.minLevel > ((UI.result and UI.result.player and UI.result.player.level) or 0) then
        chips[#chips + 1] = { "from level " .. q.minLevel, C.warn }
      end
    end
    if SF.Sync.PASSIVE[step.kind] then chips[#chips + 1] = { "done when the next quest is done", C.muted } end
    if step.behind then chips[#chips + 1] = { "left from an earlier part", C.warn } end
    local A = SF.Auto
    if A and A.free and A.free <= A.BAG_WARN then
      chips[#chips + 1] = { string.format("bags: %d free", A.free), C.warn }
    end
  end
  local used = layoutChips(card, card.chipPool, chips, 8, y, W - 2 * PAD - 16)
  if used > 0 then y = y - used - 1 end

  local o = objectiveFor(step)
  if o then
    local label = (o.text or ""):gsub(":?%s*%d+%s*/%s*%d+", "")
    card.objLabel:SetText(label)
    card.objLabel:ClearAllPoints(); card.objLabel:SetPoint("TOPLEFT", 8, y)
    card.objLabel:SetWidth(W - 2 * PAD - 16 - 36 - 86)
    card.objCount:SetText((o.have or 0) .. "/" .. (o.need or 1))
    card.objCount:ClearAllPoints(); card.objCount:SetPoint("TOPRIGHT", -8, y)
    card.objBar:ClearAllPoints()
    card.objBar:SetPoint("TOPRIGHT", card.objCount, "TOPLEFT", -6, -4)
    card.objBar:SetWidth(80)
    card.objBar:SetValue((o.have or 0) / math.max(1, o.need or 1))
    card.objLabel:Show(); card.objBar:Show(); card.objCount:Show()
    y = y - 16
  else
    card.objLabel:Hide(); card.objBar:Hide(); card.objCount:Hide()
  end

  card.auto:ClearAllPoints(); card.auto:SetPoint("TOPLEFT", 8, y - 3)
  card.later:ClearAllPoints(); card.later:SetPoint("TOPRIGHT", -8, y)
  card.auto:SetShown(step ~= nil)
  local hasQuest = step ~= nil and step.todoQuests ~= nil and #step.todoQuests > 0
  card.later:SetShown(hasQuest)
  card.done:ClearAllPoints(); card.done:SetPoint("TOPRIGHT", -8, y)
  card.done:SetShown(step ~= nil and not hasQuest)
  y = y - 22
  card:SetHeight(-y)
  UI.secNow:SetHeight(-y + 20 + 9)

  -- next list
  local shown = 0
  for i, row in ipairs(UI.rows) do
    local s = r.upcoming[i]
    row.step = s
    if s then
      shown = i
      local si = info[s]
      row.icon:SetTexture(ICONS[s.kind] or ICONS.text)
      row.name:SetText(SF.Sync.Label(s, G))
      local nc = (si and si.color) or C.text
      row.name:SetTextColor(nc[1], nc[2], nc[3])
      row.meta:SetText(rowMeta(s, si))
      local grouped = false
      for _, reason in ipairs((i == 1 and inf or info[r.upcoming[i - 1]] or {}).reasons or {}) do
        if reason == "same area as next" then grouped = true end
      end
      row.grp:SetShown(grouped)
      row:Show()
    else
      row:Hide()
    end
  end
  UI.secNext:SetShown(shown > 0)
  UI.secNext:SetHeight(20 + shown * UI.ROW_H + 6)

  -- suggestions
  local sugg = x.suggestions or {}
  local sy = 20
  for i, c in ipairs(UI.suggCards) do
    local s = sugg[i]
    c.id = s and s.id
    if s then
      c.title:SetText(s.title or s.name or "")
      local ask = s.kind == "ask"
      c.yes:SetShown(ask); c.no:SetShown(ask); c.later:SetShown(not ask)
      c.body:SetText(s.text or "")
      -- the body wraps (up to 3 lines); the card grows with it
      local h = math.max(42, 22 + math.ceil(c.body:GetStringHeight() or 12) + 7)
      c:SetHeight(h)
      c:ClearAllPoints()
      c:SetPoint("TOPLEFT", PAD, -sy); c:SetPoint("TOPRIGHT", -PAD, -sy)
      sy = sy + h + 4
      c:Show()
    else
      c:Hide()
    end
  end
  local ns = math.min(#sugg, #UI.suggCards)
  UI.secSugg:SetShown(ns > 0)
  UI.secSugg:SetHeight(sy + 4)

  -- from your addons
  local lines = x.addons or {}
  local collapsed = StigfinnarenDB.addonsCollapsed
  local ay = 20
  for i, row in ipairs(UI.addonRows) do
    local l = (not collapsed) and lines[i]
    row.line = l or nil
    if l then
      row.label:SetText(l.label or "")
      row.text:SetText(l.text or "")
      local c = l.color or C.text
      row.text:SetTextColor(c[1], c[2], c[3])
      row:Show()
      ay = ay + 17
    else
      row:Hide()
    end
  end
  UI.addonsCount:SetText(collapsed and (#lines .. " - click to show") or "")
  UI.secAddons:SetShown(#lines > 0)
  UI.secAddons:SetHeight(collapsed and 22 or (ay + 4))

  -- footer
  local counts = { skipped = #r.skipped, behind = #r.behind, later = #(UI.laterList or {}) }
  local labels = { skipped = "Skipped", behind = "Still in log", later = "Later" }
  local xPos = PAD
  for _, b in ipairs(UI.footBtns) do
    b.t:SetText(labels[b.key] .. " (" .. counts[b.key] .. ")")
    if UI.drawer == b.key then b.t:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
    else local c = (b.key == "later") and C.later or C.muted; b.t:SetTextColor(c[1], c[2], c[3]) end
    b:SetWidth(b.t:GetStringWidth() + 2)
    b:ClearAllPoints(); b:SetPoint("TOPLEFT", xPos, -6)
    local visible = counts[b.key] > 0 or b.key == "later"
    b:SetShown(visible)
    if visible then xPos = xPos + b:GetWidth() + 12 end
  end

  local items = {}
  if UI.drawer == "skipped" then
    for _, s in ipairs(r.skipped) do items[#items + 1] = { G.QuestName(s.quest.id, s.quest.name), s.reason } end
  elseif UI.drawer == "behind" then
    for _, s in ipairs(r.behind) do items[#items + 1] = { G.QuestName(s.quest.id, s.quest.name), s.step.guide.name:match("^[%d%-]+%s*(.*)$") or "" } end
  elseif UI.drawer == "later" then
    for _, l in ipairs(UI.laterList or {}) do items[#items + 1] = { l.name, nil, l.id } end
    if #items == 0 then items[1] = { SF.Colorize("Press Later on a quest you want to do with friends.", C.muted) } end
  end
  local dy = -26
  for i, row in ipairs(UI.drawerRows) do
    local it = items[i]
    if it then
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", PAD, dy); row:SetPoint("TOPRIGHT", -PAD, dy)
      row.left:SetText(it[1])
      row.right:SetText(it[2] or "")
      row.questId = it[3]
      row.btn:SetShown(it[3] ~= nil)
      row.right:SetShown(it[3] == nil)
      row:Show()
      dy = dy - 18
    else
      row:Hide()
    end
  end
  if #items > #UI.drawerRows then
    UI.drawerMore:SetText("+ " .. (#items - #UI.drawerRows) .. " more")
    UI.drawerMore:ClearAllPoints(); UI.drawerMore:SetPoint("TOPLEFT", PAD, dy)
    UI.drawerMore:Show()
    dy = dy - 16
  else
    UI.drawerMore:Hide()
  end
  UI.secFoot:SetHeight(-dy + 2)

  -- stack sections
  local top = -25
  for _, sec in ipairs({ UI.secLevel, UI.secGroup, UI.secNow, UI.secNext, UI.secSugg, UI.secAddons, UI.secFoot }) do
    if sec:IsShown() then
      sec:ClearAllPoints()
      sec:SetPoint("TOPLEFT", UI.frame, "TOPLEFT", 1, top)
      sec:SetPoint("TOPRIGHT", UI.frame, "TOPRIGHT", -1, top)
      top = top - sec:GetHeight()
    end
  end
  UI.frame:SetHeight(-top + 1)

  -- compact line
  local cp = UI.compact
  cp.icon:SetTexture(step and (ICONS[step.kind] or ICONS.text) or ICONS.text)
  cp.name:SetText(step and SF.Sync.Label(step, G) or (UI.emptyTitle or "All done!"))
  local meta = ""
  if o then meta = (o.have or 0) .. "/" .. (o.need or 1)
  elseif inf and inf.dist and inf.dist >= 15 then meta = SF.Num(inf.dist) .. " yd"
  elseif inf then meta = xpText(inf.value or inf.xp, inf.xpExact) or "" end
  cp.meta:SetText(meta)
  cp.bar:SetValue(o and ((o.have or 0) / math.max(1, o.need or 1)) or 0)
  cp.bar:SetShown(o ~= nil)
end

-- Stripes on the game's own XP bar too: what the shown steps will give you.
function UI.MainBarStripes(frac, proj)
  local bar = _G.MainMenuExpBar
  if not (bar and bar.CreateTexture) then return end
  if not UI.mainProj then
    UI.mainProj = bar:CreateTexture(nil, "OVERLAY")
    UI.mainProj:SetTexture(MEDIA .. "stripes", "REPEAT", "REPEAT")
    UI.mainProj:SetHorizTile(true); UI.mainProj:SetVertTile(true)
    UI.mainProj:SetVertexColor(0.64, 0.44, 0.94, 0.75)
  end
  local t = UI.mainProj
  local w = bar:GetWidth() or 0
  local show = proj > 0 and w > 0 and bar:IsShown() and not StigfinnarenDB.hidden
  t:SetShown(show and true or false)
  if show then
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", bar, "TOPLEFT", w * frac, 0)
    t:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", w * frac, 0)
    t:SetWidth(math.max(1, w * proj))
  end
end

function UI.Update(result, extra)
  UI.result, UI.extra = result, extra
  UI.Render()
end
