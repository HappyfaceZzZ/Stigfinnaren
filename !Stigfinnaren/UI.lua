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
UI.SUGG_SHOWN, UI.SUGG_MAX = 3, 6  -- suggestion cards: shown, and with "+N more" open
UI.ROW_H = 21
function UI.Rows()
  local n = StigfinnarenDB and StigfinnarenDB.rows or 6
  return math.max(UI.MIN_ROWS, math.min(UI.MAX_ROWS, n))
end
local WHITE = "Interface\\Buttons\\WHITE8x8"
local MEDIA = "Interface\\AddOns\\!Stigfinnaren\\media\\"
UI.MEDIA = MEDIA
-- the look: dark slate surfaces, thin light borders, one gold accent
local T = {
  bg     = { 0.065, 0.07, 0.085, 0.95 },  -- the window
  title  = { 0.05, 0.055, 0.068 },         -- the title bar
  raised = { 0.085, 0.09, 0.11, 0.98 },    -- dropdowns, menus
  surface= { 0.11, 0.115, 0.135 },         -- cards, stat boxes
  field  = { 0.04, 0.045, 0.055 },         -- text fields
  button = { 0.16, 0.17, 0.20 },
  buttonHi = { 0.22, 0.23, 0.27 },
  buttonEdge = { 0.27, 0.28, 0.33 },
}
UI.THEME = T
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

-- A soft fade: n strips going from alpha a0 to a1, top to bottom (or left to right when
-- horizontal), `size` px long, starting x, y from the parent's top left.
local function fade(parent, layer, c, a0, a1, size, horizontal, x, y, n)
  n, x, y = n or 10, x or 0, y or 0
  local strips = {}
  for i = 1, n do
    local a = a0 + (a1 - a0) * (i - 1) / (n - 1)
    local t = solid(parent, layer, c, a)
    t.a = a
    local off = (i - 1) * size / n
    if horizontal then
      t:SetPoint("TOPLEFT", x + off, y); t:SetPoint("BOTTOMLEFT", x + off, 0); t:SetWidth(size / n)
    else
      t:SetPoint("TOPLEFT", x, y - off); t:SetPoint("TOPRIGHT", -x, y - off); t:SetHeight(size / n)
    end
    strips[i] = t
  end
  return strips
end
local function paintFade(strips, c, k)
  for _, t in ipairs(strips) do t:SetVertexColor(c[1], c[2], c[3], t.a * (k or 1)) end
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
  local bg = solid(s, "BACKGROUND", { 0.15, 0.16, 0.19 })
  bg:SetAllPoints()
  return s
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
  for _, t in ipairs(c.fill) do t:SetVertexColor(T.field[1], T.field[2], T.field[3], 1) end
  c.text = text(c, 10, C.text)
  c.text:SetPoint("CENTER", 0, 0)
  return c
end

-- A rounded button. primary = the main choice on a card (gold).
local BTN_H = 18
local function laterButton(parent, label, primary)
  local b = CreateFrame("Button", nil, parent)
  b.edge = pillParts(b, 0, 0, BTN_H)
  b.fill = pillParts(b, 1, 1, BTN_H)
  local fill = primary and { 0.30, 0.23, 0.09 } or T.button
  local hi = primary and { 0.40, 0.31, 0.12 } or T.buttonHi
  local edge = primary and { 0.62, 0.48, 0.18 } or T.buttonEdge
  for _, t in ipairs(b.edge) do t:SetVertexColor(edge[1], edge[2], edge[3], 1) end
  local function paint(c) for _, t in ipairs(b.fill) do t:SetVertexColor(c[1], c[2], c[3], 1) end end
  paint(fill)
  b.label = text(b, 10, primary and C.gold or C.text)
  b.label:SetPoint("CENTER", 0, 0)
  b.label:SetText(label or "Later")
  b:SetSize(b.label:GetStringWidth() + 18, BTN_H)
  b:SetScript("OnEnter", function() paint(hi) end)
  b:SetScript("OnLeave", function() paint(fill) end)
  return b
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

  local f = panel(UIParent, T.bg, C.border)
  UI.frame = f
  -- a soft shadow around the window
  for k, a in ipairs({ 0.22, 0.12, 0.06 }) do
    local s = f:CreateTexture(nil, "BACKGROUND", nil, -8)
    s:SetTexture(WHITE); s:SetVertexColor(0, 0, 0, a)
    s:SetPoint("TOPLEFT", -k * 2, k * 2); s:SetPoint("BOTTOMRIGHT", k * 2, -k * 2)
  end
  -- light from above: the window is a bit brighter at the top
  fade(f, "BACKGROUND", { 1, 1, 1 }, 0.035, 0, 120, false, 1, -25)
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
  solid(title, "BACKGROUND", T.title):SetAllPoints()
  fade(title, "BORDER", C.gold, 0, 0.07, 24)
  local tl = solid(title, "ARTWORK", C.border); tl:SetHeight(1)
  tl:SetPoint("BOTTOMLEFT"); tl:SetPoint("BOTTOMRIGHT")
  -- a gold line under the name that fades out to the right
  local gl = CreateFrame("Frame", nil, title)
  gl:SetPoint("BOTTOMLEFT", 0, 0); gl:SetSize(180, 1)
  UI.titleLine = fade(gl, "OVERLAY", C.gold, 0.9, 0, 180, true)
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
  name:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 13, "")
  local logo = title:CreateTexture(nil, "ARTWORK")
  logo:SetSize(16, 16); logo:SetPoint("LEFT", 8, 0)
  logo:SetTexture("Interface\\Icons\\INV_Misc_Map02"); logo:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  name:SetPoint("LEFT", logo, "RIGHT", 6, 0)
  name:SetText("Stigfinnaren")

  -- the magnifier: find any quest and add it to your route
  local find = CreateFrame("Button", nil, title)
  UI.searchBtn = find
  find:SetSize(15, 15)
  find.t = find:CreateTexture(nil, "ARTWORK"); find.t:SetAllPoints()
  find.t:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
  find.t:SetVertexColor(C.muted[1], C.muted[2], C.muted[3])
  find:SetScript("OnClick", function() if UI.searchOpen then UI.CloseSearch() else UI.OpenSearch() end end)
  find:SetScript("OnEnter", function(self)
    self.t:SetVertexColor(C.gold[1], C.gold[2], C.gold[3])
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Find a quest")
    GameTooltip:AddLine("Any quest by name or id, also ones TUG doesn't have (Attune's dungeon quests, class quests). Click one to add it to your route, with the quests you need before it.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  find:SetScript("OnLeave", function(self) self.t:SetVertexColor(C.muted[1], C.muted[2], C.muted[3]); GameTooltip:Hide() end)

  local min = CreateFrame("Button", nil, title)
  min:SetSize(18, 18); min:SetPoint("RIGHT", -4, 0)
  min.t = text(min, 14, C.muted); min.t:SetPoint("CENTER", 0, 1); min.t:SetText("-")
  min:SetScript("OnClick", function() UI.SetCompact(true) end)
  min:SetScript("OnEnter", function(self)
    self.t:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine("Show as one line"); GameTooltip:Show()
  end)
  min:SetScript("OnLeave", function(self) self.t:SetTextColor(C.muted[1], C.muted[2], C.muted[3]); GameTooltip:Hide() end)

  find:SetPoint("RIGHT", min, "LEFT", -3, 0)
  UI.status = text(title, 10, C.good)
  UI.status:SetPoint("RIGHT", find, "LEFT", -8, 0)
  UI.statusDot = title:CreateTexture(nil, "ARTWORK")
  UI.statusDot:SetTexture(MEDIA .. "pill"); UI.statusDot:SetVertexColor(C.good[1], C.good[2], C.good[3], 1)
  UI.statusDot:SetSize(6, 6)
  UI.statusDot:SetPoint("RIGHT", UI.status, "LEFT", -4, 0)

  -- quest search (the magnifier in the title)
  -- a dropdown over the window, under the title; it closes when you pick a quest
  local se = panel(f, T.raised, C.border)
  UI.secSearch = se
  se:Hide()
  se:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -26); se:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -26)
  se:SetFrameLevel((f:GetFrameLevel() or 0) + 30)
  se:EnableMouse(true)
  se:SetFrameStrata("HIGH")   -- over the rest of the window
  local boxBg = panel(se, T.field, C.line)
  boxBg:SetPoint("TOPLEFT", PAD, -6); boxBg:SetPoint("TOPRIGHT", -PAD, -6); boxBg:SetHeight(20)
  local box = CreateFrame("EditBox", nil, boxBg)
  UI.searchBox = box
  box:SetPoint("TOPLEFT", 6, -2); box:SetPoint("BOTTOMRIGHT", -6, 2)
  box:SetAutoFocus(false)
  box:SetFontObject(GameFontHighlightSmall)
  box:SetScript("OnTextChanged", function() UI.RunSearch() end)
  box:SetScript("OnEnterPressed", function()
    local r = UI.searchResults and UI.searchResults[1]
    if r and UI.onSearchPick then UI.onSearchPick(r.id); UI.CloseSearch() end
  end)
  box:SetScript("OnEscapePressed", function() UI.CloseSearch() end)
  UI.searchHint = text(se, 10, C.muted); UI.searchHint:SetPoint("TOPLEFT", PAD + 2, -30)
  UI.searchRows = {}
  for i = 1, 6 do
    local r = CreateFrame("Button", nil, se)
    r:SetHeight(UI.SEARCH_ROW_H)
    r:SetPoint("TOPLEFT", PAD - 4, -30 - (i - 1) * UI.SEARCH_ROW_H); r:SetPoint("TOPRIGHT", -PAD + 4, -30 - (i - 1) * UI.SEARCH_ROW_H)
    local hl = solid(r, "HIGHLIGHT", { 1, 1, 1 }, 0.05); hl:SetAllPoints()
    -- Focus: the route takes just this quest (and the ones before it) until it's done
    r.focus = laterButton(r, "Focus")
    r.focus:SetPoint("RIGHT", -2, 0)
    r.focus:SetScript("OnClick", function()
      if r.res and UI.onSearchFocus then UI.onSearchFocus(r.res.id); UI.CloseSearch() end
    end)
    r.note = text(r, 10, C.muted); r.note:SetPoint("RIGHT", r.focus, "LEFT", -6, 0); r.note:SetJustifyH("RIGHT")
    r.text = text(r, 11, C.text); r.text:SetPoint("LEFT", 4, 0); r.text:SetPoint("RIGHT", r.note, "LEFT", -6, 0)
    r:SetScript("OnEnter", function(self)
      if not self.res then return end
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      GameTooltip:AddLine(self.res.name)
      GameTooltip:AddLine("Click: add it to your route, with the quests you need before it. Later on its step takes it out.", 1, 1, 1, true)
      GameTooltip:AddLine("Focus: the route is just this quest and the ones before it, until it's done.", 1, 1, 1, true)
      if self.res.dungeon then GameTooltip:AddLine("Done inside " .. self.res.dungeon .. ": that step has no arrow.", 0.6, 0.8, 1, true) end
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:SetScript("OnClick", function(self)
      if self.res and UI.onSearchPick then UI.onSearchPick(self.res.id); UI.CloseSearch() end
    end)
    UI.searchRows[i] = r
  end

  -- Later, step two: what Later will do, before it does it
  -- (a section of its own right under Now: it pushes the rest down instead of covering it)
  local sa = CreateFrame("Frame", nil, f)
  UI.secAsk = sa
  sa:Hide()
  local ask = panel(sa, T.raised, { C.gold[1] * 0.6, C.gold[2] * 0.6, C.gold[3] * 0.6 })
  ask:SetPoint("TOPLEFT", PAD, -2); ask:SetPoint("TOPRIGHT", -PAD, -2)
  UI.laterAsk = ask
  ask:EnableMouse(true)
  ask.title = text(ask, 11, C.gold, "GameFontNormalSmall")
  ask.title:SetPoint("TOPLEFT", 10, -8); ask.title:SetPoint("TOPRIGHT", -30, -8)
  ask.cancel = laterButton(ask, "Cancel"); ask.cancel:SetPoint("TOPRIGHT", -6, -5)
  ask.cancel:SetScript("OnClick", function() UI.CloseAsk() end)
  local function option(label, primary)
    local b = laterButton(ask, label, primary)
    b.desc = text(ask, 10, C.muted)
    b.desc:SetWordWrap(true); b.desc:SetJustifyV("TOP"); b.desc:SetMaxLines(3)
    return b
  end
  ask.skip = option("Skip for now", true)
  ask.skip:SetScript("OnClick", function()
    local s, back = ask.step, UI.laterBack
    UI.CloseAsk()
    if s and UI.onPostpone then UI.onPostpone(s, UI.POSTPONE_STEPS, back and back.label, back and back.key) end
  end)
  ask.other = option("Save for a group")
  ask.other:SetScript("OnClick", function()
    local s = ask.step
    UI.CloseAsk()
    if s and UI.onLater then UI.onLater(s) end
  end)
  ask.done = option("Already done")
  ask.done.desc:SetText("You did it, but the game doesn't say so. The route counts it as done (/sf undone puts it back).")
  ask.done:SetScript("OnClick", function()
    local s = ask.step
    UI.CloseAsk()
    if s and UI.onAlreadyDone then UI.onAlreadyDone(s) end
  end)

  -- Route tabs (only while you focus on a dungeon): TUG | Deadmines 2/5. The tab you pick is
  -- the route: Now, Next and the arrow below follow it.
  local tb = CreateFrame("Frame", nil, f)
  UI.secTabs = tb
  tb:Hide()
  tb:SetHeight(30)
  local tabLine = solid(tb, "ARTWORK", C.line); tabLine:SetHeight(1)
  tabLine:SetPoint("BOTTOMLEFT", PAD, 2); tabLine:SetPoint("BOTTOMRIGHT", -PAD, 2)
  local function tab(which)
    local b = CreateFrame("Button", nil, tb)
    b:SetHeight(22)
    b.which = which
    b.bg = solid(b, "BACKGROUND", { 1, 1, 1 }, 0.06); b.bg:SetAllPoints()
    b.bar = solid(b, "ARTWORK", C.gold); b.bar:SetHeight(2)
    b.bar:SetPoint("BOTTOMLEFT"); b.bar:SetPoint("BOTTOMRIGHT")
    b.label = text(b, 11, C.muted); b.label:SetPoint("CENTER")
    b:SetScript("OnClick", function() if UI.onFocusRoute then UI.onFocusRoute(which) end end)
    b:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      if which == "tug" then
        GameTooltip:AddLine("TUG")
        GameTooltip:AddLine("Now, Next and the arrow follow TUG.", 1, 1, 1, true)
      else
        local fx = UI.extra and UI.extra.focus
        GameTooltip:AddLine(fx and fx.name or "Focus")
        GameTooltip:AddLine("Now, Next and the arrow follow only this dungeon's quests.", 1, 1, 1, true)
        for _, e in ipairs(fx and fx.rows or {}) do
          local note = e.done and "done" or e.needs and ("needs " .. e.needs .. " first") or e.where or nil
          GameTooltip:AddDoubleLine(e.action .. ": " .. e.name, note or "",
            e.done and 0.5 or 1, e.done and 0.5 or 1, e.done and 0.5 or 1, 0.6, 0.62, 0.68)
        end
      end
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
  end
  UI.tabTug = tab("tug"); UI.tabTug:SetPoint("BOTTOMLEFT", PAD, 2)
  UI.tabFocus = tab("focus"); UI.tabFocus:SetPoint("LEFT", UI.tabTug, "RIGHT", 2, 0)
  -- stop the focus
  local stop = CreateFrame("Button", nil, tb)
  UI.focusStop = stop
  stop:SetSize(16, 16); stop:SetPoint("LEFT", UI.tabFocus, "RIGHT", 4, 0)
  stop.t = text(stop, 12, C.muted); stop.t:SetPoint("CENTER"); stop.t:SetText("x")
  stop:SetScript("OnClick", function() if UI.onFocusStop then UI.onFocusStop() end end)
  stop:SetScript("OnEnter", function(self)
    self.t:SetTextColor(C.text[1], C.text[2], C.text[3])
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine("Stop the focus"); GameTooltip:Show()
  end)
  stop:SetScript("OnLeave", function(self) self.t:SetTextColor(C.muted[1], C.muted[2], C.muted[3]); GameTooltip:Hide() end)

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
    local s = CreateFrame("Frame", nil, lv)
    s:SetSize(sw, 26)
    if i > 1 then
      local d = solid(s, "ARTWORK", C.line); d:SetWidth(1)
      d:SetPoint("TOPLEFT", -3, -2); d:SetPoint("BOTTOMLEFT", -3, 2)
    end
    s:SetPoint("TOPLEFT", PAD + (i - 1) * (sw + 4), -34)
    local l = sectionLabel(s, label); l:SetPoint("TOPLEFT", i > 1 and 5 or 0, -2)
    s.value = text(s, 13, C.text, "NumberFontNormalSmall"); s.value:SetPoint("BOTTOMLEFT", i > 1 and 5 or 0, 1)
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
  -- a quiet text link, not a button: it's a setting, not the next thing to do
  UI.soloBtn = laterButton(gs, "Level solo")
  UI.soloBtn:SetPoint("TOPRIGHT", -PAD + 6, -4)
  for _, t in ipairs(UI.soloBtn.edge) do t:Hide() end
  for _, t in ipairs(UI.soloBtn.fill) do t:Hide() end
  UI.soloBtn.label:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
  UI.soloBtn:HookScript("OnEnter", function(self) self.label:SetTextColor(C.gold[1], C.gold[2], C.gold[3]) end)
  UI.soloBtn:HookScript("OnLeave", function(self) self.label:SetTextColor(C.muted[1], C.muted[2], C.muted[3]) end)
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
  nl:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
  local card = panel(now, T.surface, C.line)
  UI.card = card
  -- a thin bar on the left in the quest's color
  card.accent = solid(card, "ARTWORK", C.gold); card.accent:SetWidth(4)
  -- the whole card is tinted in the quest's color, stronger at the top, so Now stands out
  card.tint = solid(card, "BACKGROUND", C.gold, UI.NOW_TINT); card.tint:SetAllPoints()
  card.glow = fade(card, "BORDER", C.gold, UI.NOW_GLOW, 0, 64, false, 1, -1)
  card.accent:SetPoint("TOPLEFT", 1, -1); card.accent:SetPoint("BOTTOMLEFT", 1, 1)
  card:SetPoint("TOPLEFT", PAD, -20); card:SetPoint("TOPRIGHT", -PAD, -20)
  card:EnableMouse(true)
  card:SetScript("OnEnter", function(self) UI.Tooltip(self, UI.nowStep) end)
  card:SetScript("OnMouseUp", function()
    if UI.nowShare and UI.onShare then UI.onShare(UI.nowShare)
    elseif UI.nowStep and UI.onOpenStep then GameTooltip:Hide(); UI.onOpenStep(UI.nowStep) end
  end)
  card:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- what to do (TAKE QUEST / HAND IN / DO), the quest big below it, the distance on the right
  card.icon = card:CreateTexture(nil, "ARTWORK"); card.icon:SetSize(24, 24); card.icon:SetPoint("TOPLEFT", 9, -10)
  card.verb = text(card, 9, C.muted)
  card.verb:SetPoint("TOPLEFT", card.icon, "TOPRIGHT", 8, 1)
  card.dist = text(card, 12, C.info, "NumberFontNormalSmall"); card.dist:SetJustifyH("RIGHT")
  card.dist:SetPoint("TOPRIGHT", -10, -9)
  card.title = text(card, 15, C.text, "GameFontHighlight")
  card.title:SetPoint("TOPLEFT", card.verb, "BOTTOMLEFT", 0, -2); card.title:SetPoint("RIGHT", card, "RIGHT", -10, 0)
  card.title:SetWordWrap(false)
  -- who and where: the quest giver and the zone
  card.where = text(card, 11, C.muted)
  card.where:SetPoint("TOPLEFT", 10, -42); card.where:SetPoint("TOPRIGHT", -10, -42)
  card.unlock = text(card, 11, C.unlock)
  card.tip = text(card, 11, C.text)
  card.tip:SetWordWrap(true); card.tip:SetJustifyV("TOP"); card.tip:SetMaxLines(3)
  card.chipPool = {}
  card.objLabel = text(card, 10, C.muted)
  card.objBar = statusBar(card, C.good, 5)
  card.objCount = text(card, 10, C.text, "NumberFontNormalSmall"); card.objCount:SetJustifyH("RIGHT")
  card.auto = text(card, 10, C.muted); card.auto:SetText("Checks off by itself")
  -- gold glow when a step is done (UI.Flash)
  card.flash = solid(card, "OVERLAY", C.gold, 0.35); card.flash:SetAllPoints(); card.flash:Hide()
  card.later = laterButton(card)
  card.later:SetScript("OnClick", function() if UI.nowStep then UI.AskLater(UI.nowStep, card) end end)
  -- a step without a quest (fly, hearth, a note) can be checked off by hand
  card.done = laterButton(card, "Done", true)
  card.done.label:SetTextColor(C.good[1], C.good[2], C.good[3])
  card.done:SetScript("OnClick", function() if UI.onDone and UI.nowStep then UI.onDone(UI.nowStep) end end)

  -- "Next" section
  local nx = CreateFrame("Frame", nil, f)
  UI.secNext = nx
  separator(nx)
  local sl = sectionLabel(nx, "Next"); sl:SetPoint("TOPLEFT", PAD, -7)
  UI.nextMeta = text(nx, 9, C.muted); UI.nextMeta:SetPoint("TOPRIGHT", -PAD, -7); UI.nextMeta:SetJustifyH("RIGHT")
  UI.rows = {}
  for i = 1, UI.MAX_ROWS do
    local r = CreateFrame("Button", nil, nx)
    r:SetHeight(20)
    r:SetPoint("TOPLEFT", PAD - 4, -20 - (i - 1) * 21); r:SetPoint("TOPRIGHT", -PAD + 4, -20 - (i - 1) * 21)
    local hl = solid(r, "HIGHLIGHT", { 1, 1, 1 }, 0.05); hl:SetAllPoints()
    r.grp = solid(r, "ARTWORK", C.good); r.grp:SetWidth(2)
    r.grp:SetPoint("TOPLEFT"); r.grp:SetPoint("BOTTOMLEFT")
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(16, 16); r.icon:SetPoint("LEFT", 5, 0)
    -- the quest's color (same as its dot on the map), as a small dot after the icon
    r.dot = r:CreateTexture(nil, "ARTWORK"); r.dot:SetTexture(MEDIA .. "pill"); r.dot:SetSize(6, 6)
    r.dot:SetPoint("LEFT", r.icon, "RIGHT", 5, 0)
    r.meta = text(r, 10, C.muted, "NumberFontNormalSmall"); r.meta:SetPoint("RIGHT", -4, 0); r.meta:SetJustifyH("RIGHT")
    r.name = text(r, 12, C.text); r.name:SetPoint("LEFT", r.dot, "RIGHT", 6, 0); r.name:SetPoint("RIGHT", r.meta, "LEFT", -6, 0)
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
    r.later:SetScript("OnClick", function() if r.step then UI.AskLater(r.step, r) end end)
    UI.rows[i] = r
  end

  -- suggestions (class quests)
  local sg = CreateFrame("Frame", nil, f)
  UI.secSugg = sg
  separator(sg)
  local sgl = sectionLabel(sg, "Suggestions"); sgl:SetPoint("TOPLEFT", PAD, -7)
  UI.suggCards = {}
  for i = 1, UI.SUGG_MAX do
    local c = panel(sg, T.surface, C.line)
    c:SetHeight(42)
    c:SetPoint("TOPLEFT", PAD, -20 - (i - 1) * 46); c:SetPoint("TOPRIGHT", -PAD, -20 - (i - 1) * 46)
    c.accent = solid(c, "ARTWORK", C.gold, 0.55); c.accent:SetWidth(2)
    c.accent:SetPoint("TOPLEFT", 1, -1); c.accent:SetPoint("BOTTOMLEFT", 1, 1)
    fade(c, "BORDER", C.gold, 0.06, 0, 30, false, 1, -1)
    c.title = text(c, 11, C.gold, "GameFontNormalSmall"); c.title:SetPoint("TOPLEFT", 8, -6); c.title:SetPoint("TOPRIGHT", -8, -6)
    c.body = text(c, 10, C.text); c.body:SetPoint("TOPLEFT", 8, -22); c.body:SetWidth(W - 2 * PAD - 16)
    c.body:SetWordWrap(true); c.body:SetJustifyV("TOP"); c.body:SetMaxLines(3)
    -- buttons in a row under the text, from the right: Later or No/Yes, then Add, then Go
    c.later = laterButton(c); c.later:SetPoint("BOTTOMRIGHT", -6, 5)
    c.later:SetScript("OnClick", function() if UI.onDismiss and c.id then UI.onDismiss(c.id) end end)
    c.no = laterButton(c, "No"); c.no:SetPoint("BOTTOMRIGHT", -6, 5)
    c.no:SetScript("OnClick", function() if UI.onAnswer and c.id then UI.onAnswer(c.id, false) end end)
    c.yes = laterButton(c, "Yes", true); c.yes:SetPoint("RIGHT", c.no, "LEFT", -4, 0)
    c.yes:SetScript("OnClick", function() if UI.onAnswer and c.id then UI.onAnswer(c.id, true) end end)
    c.add = laterButton(c, "Add to route", true)
    c.add:SetScript("OnClick", function() if UI.onAdd and c.id then UI.onAdd(c.id) end end)
    c.go = laterButton(c, "Stop")   -- sized for the longer label
    c.go:SetScript("OnClick", function() if UI.onGo and c.id then UI.onGo(c.id) end end)
    UI.suggCards[i] = c
  end
  -- "+2 more" / "Show less"
  UI.suggMore = CreateFrame("Button", nil, sg)
  UI.suggMore:SetHeight(14)
  UI.suggMore.label = text(UI.suggMore, 10, C.later); UI.suggMore.label:SetPoint("LEFT")
  UI.suggMore:SetScript("OnClick", function() UI.suggExpanded = not UI.suggExpanded; UI.Render() end)

  -- from your other addons: one line each (GearQuest, Attune/OneForAll, AllClassPlan...)
  local ad = CreateFrame("Frame", nil, f)
  UI.secAddons = ad
  separator(ad)
  local head = CreateFrame("Button", nil, ad)
  head:SetPoint("TOPLEFT", PAD, -4); head:SetPoint("TOPRIGHT", -PAD, -4); head:SetHeight(14)
  UI.addonsLabel = sectionLabel(head, "Good to know"); UI.addonsLabel:SetPoint("LEFT")
  UI.addonsCount = text(head, 9, C.muted); UI.addonsCount:SetPoint("RIGHT"); UI.addonsCount:SetJustifyH("RIGHT")
  head:SetScript("OnClick", function()
    StigfinnarenDB.addonsCollapsed = not (StigfinnarenDB.addonsCollapsed ~= false)   -- folded until you open it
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
    b.t = text(b, 11, C.muted)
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
  local cp = panel(UIParent, T.bg, C.border, "Button")
  UI.compact = cp
  cp:SetSize(W, 34)
  cp:SetFrameStrata("MEDIUM")
  cp:SetClampedToScreen(true)
  cp:SetMovable(true)
  cp:RegisterForDrag("LeftButton")
  cp:SetScript("OnDragStart", function(self) self:StartMoving() end)
  cp:SetScript("OnDragStop", savePos)
  cp:SetPoint(pt[1], UIParent, pt[2], pt[3], pt[4])
  cp.accent = solid(cp, "ARTWORK", C.gold); cp.accent:SetWidth(3)
  cp.accent:SetPoint("TOPLEFT", 1, -1); cp.accent:SetPoint("BOTTOMLEFT", 1, 1)
  cp.glow = fade(cp, "BORDER", C.gold, 0.16, 0, 34, false, 1, -1)
  cp.icon = cp:CreateTexture(nil, "ARTWORK"); cp.icon:SetSize(16, 16); cp.icon:SetPoint("LEFT", cp, "TOPLEFT", 10, -14)
  cp.meta = text(cp, 11, C.info, "NumberFontNormalSmall"); cp.meta:SetPoint("RIGHT", cp, "TOPRIGHT", -8, -14); cp.meta:SetJustifyH("RIGHT")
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
  for _, c in ipairs(UI.suggCards) do c.body:SetWidth(W - 2 * PAD - 16) end
  local sc = db.scale or 1
  UI.frame:SetScale(sc); UI.compact:SetScale(sc)
end

-- while dragging the corner: cursor position (screen pixels) -> width and rows
-- the quest search under the title
function UI.OpenSearch(text)
  if not UI.searchBox then return end
  UI.searchOpen = true
  if StigfinnarenDB.compact then UI.SetCompact(false) end
  UI.searchBox:SetText(text or "")
  UI.searchBox:SetFocus()
  UI.RunSearch()
end
function UI.CloseSearch()
  UI.searchOpen = false
  UI.searchResults = nil
  if UI.searchBox then UI.searchBox:ClearFocus() end
  UI.Render()
end
-- the second choice of Later, by what the step is (Main's UI.laterKind)
local LATER_OTHER = {
  group   = { "Save for a group", "Out of your route until you group up. Find it under Later at the bottom." },
  session = { "Not today", "Out of the route for this session. Find it under Later at the bottom." },
  added   = { "Remove it", "You added this quest. This takes it out of your route again." },
  focus   = { "Out of the focus", "Leaves the focus tab; it stays in TUG. Focus again to get it back." },
}
-- what "Skip for now" says: when the quest comes back (Main works it out: UI.laterComeback)
function UI.ComebackText(back)
  if not back then return "Back after " .. UI.POSTPONE_STEPS .. " more steps." end
  local steps = string.format(" (~%d steps)", back.steps)
  if back.why == "near" then
    return "Back when the route passes it again, after " .. back.label .. steps .. "."
  end
  return "Back at the end of " .. (back.part or "this part") .. ", after " .. back.label .. steps .. "."
end

-- Later: first say what it will do (skip a few steps, or the other choice), then do it
function UI.AskLater(step, anchor)
  local ask = UI.laterAsk
  if not ask then return end
  if UI.secAsk:IsShown() and ask.step == step then return UI.CloseAsk() end
  ask.step = step
  local q = step.todoQuests and step.todoQuests[1]
  ask.title:SetText("Later: " .. (q and SF.Game.QuestName(q.id, q.name) or SF.Sync.Label(step, SF.Game)))
  UI.laterBack = UI.laterComeback and UI.laterComeback(step) or nil
  ask.skip.desc:SetText(UI.ComebackText(UI.laterBack))
  local o = LATER_OTHER[(UI.laterKind and UI.laterKind(step)) or "group"] or LATER_OTHER.group
  ask.other.label:SetText(o[1]); ask.other:SetWidth(ask.other.label:GetStringWidth() + 18)
  ask.other.desc:SetText(o[2])
  -- lay it out: title, then each choice with what it does under it
  local y = -30
  local choices = { ask.skip, ask.other }
  ask.done:SetShown(#(step.quests or {}) > 0)
  ask.done.desc:SetShown(#(step.quests or {}) > 0)
  if #(step.quests or {}) > 0 then choices[#choices + 1] = ask.done end
  for _, b in ipairs(choices) do
    b:ClearAllPoints(); b:SetPoint("TOPLEFT", 8, y)
    b.desc:ClearAllPoints(); b.desc:SetPoint("TOPLEFT", 10, y - 22); b.desc:SetPoint("TOPRIGHT", -10, y - 22)
    -- wrapped height: the game's own, or a guess from the length (before it has measured)
    local guess = math.ceil(#(b.desc:GetText() or "") * 5.3 / math.max(100, W - 2 * PAD - 20)) * 12
    local h = math.max(12, b.desc:GetStringHeight() or 12, guess)
    b.desc:SetHeight(h)
    y = y - 22 - h - 10
  end
  ask:SetHeight(-y)
  UI.secAsk:SetHeight(-y + 8)
  UI.secAsk:Show()
  UI.Render()
end
function UI.CloseAsk()
  if not UI.laterAsk then return end
  UI.laterAsk.step = nil
  if UI.secAsk:IsShown() then UI.secAsk:Hide(); UI.Render() end
end

function UI.RunSearch()
  if not UI.searchOpen then return end
  local t = UI.searchBox:GetText() or ""
  UI.searchResults = (UI.onSearch and t ~= "") and UI.onSearch(t) or {}
  UI.Render()
end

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
  -- a step with no place on the map: say where it's done instead
  local where = inf and inf.reasons and inf.reasons[1]
  if where and (where:find("^inside ") or where == "no place on the map") then return where end
  local parts = {}
  -- in a group: a step only the others need says whose it is
  local grp = inf and inf.group
  if grp and grp.mine == false and grp.who then parts[#parts + 1] = SF.Colorize("for " .. grp.who, C.later) end
  local xp = inf and xpText(inf.xp, inf.xpExact)
  if xp then parts[#parts + 1] = SF.Colorize(xp .. " xp", { 0.66, 0.60, 0.88 }) end
  if inf and inf.secs then parts[#parts + 1] = minutes(inf.secs) end
  return table.concat(parts, "  ")
end

UI.RowMeta = rowMeta

-- Guide menu: every TUG part for you; click one to start the route there -----------------
local MENU_ROWS = 18
function UI.FillGuideMenu()
  local m, r = UI.guideMenu, UI.result
  if not (m and r) then return end
  local zone = StigfinnarenDB.zoneMode
  local items = {
    { label = zone and "Mode: Zone  (click for TUG mode)" or "Mode: TUG  (click for Zone mode)", mode = true },
    { label = "Automatic (TUG order)", name = nil } }
  for _, g in ipairs(r.guides or {}) do
    -- nothing left for you there: done, or skipped (a dungeon you said no to, outgrown...)
    local left, done, skipped, dungeon = false, 0, 0, 0
    for _, st in ipairs(g.steps or {}) do
      if st.status == "todo" then left = true; break end
      if st.status == "done" then done = done + 1
      elseif st.status == "skip" and #(st.quests or {}) > 0 then
        skipped = skipped + 1
        local dr = st.reason == SF.Sync.DUNGEON_RUN
        for _, q in ipairs(st.quests or {}) do if q.reason == SF.Sync.DUNGEON_RUN then dr = true end end
        if dr then dungeon = dungeon + 1 end
      end
    end
    local tag = ""
    if not left then
      tag = (dungeon > 0 and dungeon >= done) and "  (dungeon: you said no)"
         or (skipped > done) and "  (skipped)" or "  (done)"
    end
    items[#items + 1] = { label = g.name .. tag, name = g.name, complete = not left }
  end
  m.items = items
  m.offset = math.max(0, math.min(m.offset or 0, #items - MENU_ROWS))
  local cur = r.current and r.current.guide
  for i, row in ipairs(m.rows) do
    local it = items[i + m.offset]
    if it then
      local picked = not it.mode and ((it.name == nil and not r.picked) or (it.name and it.name == r.picked))
      local c = it.mode and C.gold or (cur and it.name == cur.name) and C.gold or (it.name == nil and C.good or (it.complete and C.muted or C.text))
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
    m = panel(UIParent, T.raised, C.border)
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
        if self.item and self.item.mode then
          if UI.onMode then UI.onMode() end
        elseif UI.onPickGuide and self.item then UI.onPickGuide(self.item.name) end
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
  for i, g in ipairs(r and r.guides or {}) do if g == cur then m.offset = math.max(0, i + 2 - 4) end end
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
-- "VERB" and the rest of the label ("Take: X" -> "TAKE QUEST", "X")
local VERB_LINE = { Take = "TAKE QUEST", ["Turn in"] = "HAND IN", Do = "DO QUEST" }
function UI.SplitLabel(label)
  local v, rest = (label or ""):match("^([%a ]+): (.+)$")
  if v and VERB_LINE[v] then return VERB_LINE[v], rest end
  return nil, label
end

-- "Take: X" with "Take:" in gray, so the quest names stand out in a list
function UI.MutedVerb(label)
  local v, rest = (label or ""):match("^([%a ]+): (.+)$")
  if v and VERB_LINE[v] then return SF.Colorize(v .. ":", C.muted) .. " " .. rest end
  return label
end

-- who to talk to: the quest giver (take) or the one you hand in to (turn in)
function UI.NpcFor(step, G)
  local field = (step.kind == "accept" and "startedBy") or (step.kind == "turnin" and "finishedBy")
  local qs = (step.todoQuests and #step.todoQuests > 0) and step.todoQuests or step.quests
  if not (field and qs and qs[1] and G.HasQuestie and G.HasQuestie()) then return nil end
  local by = G.Questie(qs[1].id, field)
  local npc = type(by) == "table" and by[1] and by[1][1]
  local name = npc and G.Npc(npc, "name")
  if type(name) == "string" and name ~= "" then return name end
  -- a quest an item starts: use it from your bags, or where it drops
  local item = field == "startedBy" and type(by) == "table" and type(by[3]) == "table" and by[3][1]
  if item then
    local iname = G.Item(item, "name")
    iname = type(iname) == "string" and iname ~= "" and iname or ("item " .. item)
    if G.ItemCount and G.ItemCount(item) > 0 then return "Use " .. iname .. " from your bags" end
    local from = (G.Item(item, "npcDrops") or {})[1]
    local who = from and G.Npc(from, "name")
    if type(who) == "string" and who ~= "" then return iname .. ", drops from " .. who end
    return iname .. " (a drop)"
  end
  return nil
end

local function zoneName(point)
  local info = point and point.map and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(point.map)
  return info and info.name or nil
end

-- the line under the quest: "Foreman Oslow - Redridge Mountains", or why it is taken early
function UI.NowWhere(step, inf, r, G)
  if step.voyage then
    -- "Take the boat to X": from which dock, and what for
    return "From " .. step.voyage.from .. (step.target and ("  -  for " .. SF.Sync.Label(step.target, G)) or "")
  end
  if step.via and step.cut then
    -- "Fly to X" put before a far step: from where, and the time it saves
    local cut = step.cut
    return string.format("From %s  -  %s", cut.from:match("^([^,]+)") or cut.from,
      SF.Colorize(string.format("~%d min, not %d walking", math.max(1, math.floor(cut.secs / 60 + 0.5)),
        math.floor(cut.walk / 60 + 0.5)), C.info))
  end
  local parts = {}
  local npc = UI.NpcFor(step, G)
  if npc then parts[#parts + 1] = SF.Colorize(npc, C.text) end
  local zone = zoneName(inf and inf.point)
  if zone then parts[#parts + 1] = zone end
  local w = UI.WhereText(step, r)
  if w ~= step.guide.name then parts[#parts + 1] = w end
  if #parts == 0 then return w end
  return table.concat(parts, "  -  ")
end

UI.SEARCH_ROW_H = 20
UI.POSTPONE_STEPS = 5   -- Later -> "Skip for now" when the route never comes back near it
UI.MEASURING = "measuring..."   -- a stat with no number yet
UI.NOW_TINT = 0.06   -- quest color over the Now card
UI.NOW_GLOW = 0.20   -- and more at its top, fading out (verb, quest, distance)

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


-- "Quest log full (20/20): new quests wait. Not on the route: X, Y"
function UI.LogFullText(full, G)
  local t = string.format("Quest log full (%d/%d): new quests wait until you hand in.", full.count, full.max)
  local names = {}
  for i, id in ipairs(full.idle or {}) do
    if i > 3 then names[#names + 1] = "+" .. (#full.idle - 3) .. " more"; break end
    names[#names + 1] = G.QuestName(id)
  end
  if #names > 0 then t = t .. " Not on the route, safe to drop: " .. table.concat(names, ", ") end
  return t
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
  -- no number yet: say so quietly instead of a lone "-"
  local function stat(i, v)
    local s = UI.stats[i].value
    s:SetText(v or UI.MEASURING)
    local c = v and C.text or C.muted
    s:SetTextColor(c[1], c[2], c[3])
    local font, _, flags = s:GetFont()
    s:SetFont(font, v and 13 or 10, flags)
  end
  stat(1, x.rate and SF.Num(x.rate) or (x.routeRate and ("~" .. SF.Num(x.routeRate))) or nil)
  stat(2, x.eta and ("~" .. x.eta .. " min") or nil)
  stat(3, r.leftInGuide and tostring(r.leftInGuide) or nil)
  local gname, gpicked = UI.GuideLineName(r)
  UI.guideText:SetText((StigfinnarenDB.zoneMode and SF.Colorize("Zone  ", C.gold) or "") .. "Guide: " .. SF.Colorize(gname or "-", C.text)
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
    local verb, rest = UI.SplitLabel(SF.Sync.Label(step, G))
    card.verb:SetText(verb or "NEXT STEP")
    card.title:SetText(rest)
    local tc = (inf and inf.color) or C.text
    card.title:SetTextColor(tc[1], tc[2], tc[3])
    card.verb:SetTextColor(tc[1] * 0.9, tc[2] * 0.9, tc[3] * 0.9)
    local ac = (inf and inf.color) or C.gold
    card.accent:SetVertexColor(ac[1], ac[2], ac[3], 1)
    card.tint:SetVertexColor(ac[1], ac[2], ac[3], UI.NOW_TINT)
    paintFade(card.glow, ac)
    if card.SetBackdropBorderColor then card:SetBackdropBorderColor(ac[1] * 0.7, ac[2] * 0.7, ac[3] * 0.7, 1) end
    card.where:SetText(UI.NowWhere(step, inf, r, G))
    local d = inf and inf.dist
    card.dist:SetText(d and (d < 15 and "here" or (SF.Num(d) .. " yd")) or "")
  else
    card.icon:SetTexture(ICONS.text)
    card.tint:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], UI.NOW_TINT)
    paintFade(card.glow, C.gold)
    if card.SetBackdropBorderColor then card:SetBackdropBorderColor(C.line[1], C.line[2], C.line[3], 1) end
    card.verb:SetText("")
    card.dist:SetText("")
    local full = r.logFull
    card.title:SetText(full and "Quest log full" or UI.emptyTitle or "All done!")
    card.title:SetTextColor(C.text[1], C.text[2], C.text[3])
    card.where:SetText(full and UI.LogFullText(full, G) or UI.emptyText or "No steps left in the guide.")
  end
  y = -42 - 17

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

  -- TUG's tips for this step (plain lines in the guide, like "Go upstairs and loot the Box."):
  -- all of them, the last three at most
  local tip
  if step and step.notes and #step.notes > 0 then
    local t = {}
    for i = math.max(1, #step.notes - 2), #step.notes do
      if step.notes[i] and step.notes[i] ~= "" then t[#t + 1] = step.notes[i] end
    end
    tip = table.concat(t, "\n")
  end
  -- a full log holds back new quests: say so, and which quests are only taking room
  if step and r.logFull then
    tip = SF.Colorize(UI.LogFullText(r.logFull, G), C.gold) .. ((tip and tip ~= "") and ("\n" .. tip) or "")
  end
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
    if not (inf and inf.dist) and inLog(step) and step.kind ~= "accept" then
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
    for _, t in ipairs(inf and inf.theirs or {}) do chips[#chips + 1] = { t, C.muted } end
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
    -- why this step now: last and quiet, it explains the order
    for _, reason in ipairs(inf and inf.reasons or {}) do chips[#chips + 1] = { reason, C.muted } end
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
  card.auto:Hide()   -- most steps check off by themselves; the Done button says when not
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
      row.name:SetText(UI.MutedVerb(SF.Sync.Label(s, G)))
      local qc = si and si.color
      row.dot:SetShown(qc ~= nil)
      if qc then row.dot:SetVertexColor(qc[1], qc[2], qc[3], 1) end
      -- the quest's name a bit tinted with its color: calm, but the link to the map stays
      local nc = qc and { C.text[1] * 0.6 + qc[1] * 0.4, C.text[2] * 0.6 + qc[2] * 0.4, C.text[3] * 0.6 + qc[3] * 0.4 } or C.text
      -- only the others need it: dimmed, yours stand out
      local theirs = si and si.group and si.group.mine == false
      if theirs then nc = C.muted end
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
  local nsecs = 0
  for k = 1, shown do nsecs = nsecs + ((info[r.upcoming[k]] or {}).secs or 0) end
  UI.nextMeta:SetText(shown > 0 and nsecs > 0 and string.format("%d %s · ~%s", shown, shown == 1 and "step" or "steps", minutes(nsecs)) or "")
  UI.secNext:SetShown(shown > 0)
  UI.secNext:SetHeight(20 + shown * UI.ROW_H + 6)

  -- suggestions
  local sugg = x.suggestions or {}
  local sy = 20
  local limit = UI.suggExpanded and UI.SUGG_MAX or UI.SUGG_SHOWN
  for i, c in ipairs(UI.suggCards) do
    local s = i <= limit and sugg[i] or nil
    c.id = s and s.id
    if s then
      c.title:SetText(s.title or s.name or "")
      local ask = s.kind == "ask"
      c.yes:SetShown(ask); c.no:SetShown(ask); c.later:SetShown(not ask)
      local right = ask and c.yes or c.later
      c.add:SetShown(s.addQuest ~= nil)
      if s.addQuest then c.add:ClearAllPoints(); c.add:SetPoint("RIGHT", right, "LEFT", -4, 0); right = c.add end
      c.go:SetShown(s.point ~= nil)
      if s.point then
        c.go.label:SetText(UI.goalId == s.id and "Stop" or "Go")
        c.go:ClearAllPoints(); c.go:SetPoint("RIGHT", right, "LEFT", -4, 0)
      end
      c.body:SetText(s.text or "")
      -- the body wraps (up to 3 lines) above the row of buttons; the card grows with it
      local h = 22 + math.ceil(c.body:GetStringHeight() or 12) + 4 + 20
      c:SetHeight(h)
      c:ClearAllPoints()
      c:SetPoint("TOPLEFT", PAD, -sy); c:SetPoint("TOPRIGHT", -PAD, -sy)
      sy = sy + h + 4
      c:Show()
    else
      c:Hide()
    end
  end
  local more = #sugg - UI.SUGG_SHOWN
  if more > 0 then
    UI.suggMore.label:SetText(UI.suggExpanded and "Show less" or ("+" .. more .. " more"))
    UI.suggMore:SetWidth(UI.suggMore.label:GetStringWidth() + 4)
    UI.suggMore:ClearAllPoints(); UI.suggMore:SetPoint("TOPLEFT", PAD + 2, -sy)
    UI.suggMore:Show()
    sy = sy + 16
  else
    UI.suggMore:Hide()
  end
  UI.secSugg:SetShown(#sugg > 0)
  UI.secSugg:SetHeight(sy + 4)

  -- good to know
  local lines = x.addons or {}
  local collapsed = StigfinnarenDB.addonsCollapsed ~= false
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
    else local c = (counts[b.key] > 0 and b.key == "later") and C.later or C.muted; b.t:SetTextColor(c[1], c[2], c[3]) end
    b:SetWidth(b.t:GetStringWidth() + 2)
    b:ClearAllPoints(); b:SetPoint("TOPLEFT", xPos, -6)
    -- only links with something in them (or the drawer that's open)
    local visible = counts[b.key] > 0 or UI.drawer == b.key
    b:SetShown(visible)
    if visible then xPos = xPos + b:GetWidth() + 12 end
  end
  local anyLink = xPos > PAD

  local items = {}
  if UI.drawer == "skipped" then
    for _, s in ipairs(r.skipped) do items[#items + 1] = { G.QuestName(s.quest.id, s.quest.name), s.reason } end
  elseif UI.drawer == "behind" then
    for _, s in ipairs(r.behind) do items[#items + 1] = { G.QuestName(s.quest.id, s.quest.name), s.step.guide.name:match("^[%d%-]+%s*(.*)$") or "" } end
  elseif UI.drawer == "later" then
    for _, l in ipairs(UI.laterList or {}) do
      items[#items + 1] = { l.name .. (l.note and SF.Colorize("  " .. l.note, C.muted) or ""), nil, l.id }
    end
    if #items == 0 then items[1] = { SF.Colorize("Nothing here. Later on a quest puts it here.", C.muted) } end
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
  UI.secFoot:SetShown(anyLink)

  -- route tabs
  local fx = x.focus
  if fx then
    UI.tabTug.label:SetText("TUG")
    UI.tabFocus.label:SetText(string.format("%s  %d/%d", fx.name or "Focus", fx.done or 0, fx.total or 0))
    for _, b in ipairs({ UI.tabTug, UI.tabFocus }) do
      local on = fx.route == b.which
      local c = on and C.text or C.muted
      b.label:SetTextColor(c[1], c[2], c[3])
      b.bar:SetShown(on)
      b.bg:SetAlpha(on and 1 or 0)
      b:SetWidth(math.min(W - 2 * PAD - 60, b.label:GetStringWidth() + 20))
    end
  end
  UI.secTabs:SetShown(fx ~= nil)

  -- quest search
  if UI.searchOpen then
    local res = UI.searchResults or {}
    local typed = (UI.searchBox:GetText() or "") ~= ""
    UI.searchHint:SetText(#res == 0 and (typed and "No quest by that name for you." or "Type part of a quest's name, or its id.") or "")
    UI.searchHint:SetShown(#res == 0)
    for i, r in ipairs(UI.searchRows) do
      local e = res[i]
      r.res = e
      if e then
        r.text:SetText(e.name .. (e.level and ("  |cff9d9d9d" .. e.level .. "|r") or ""))
        local note = e.note or ""
        if e.dungeon then note = (note ~= "" and (note .. ", ") or "") .. "inside " .. e.dungeon end
        r.note:SetText(note)
        local c = (e.note == "added" or e.note == "on your route") and C.good or (e.note == "done" and C.muted) or C.info
        r.note:SetTextColor(c[1], c[2], c[3])
        r.focus:SetShown(e.note ~= "done")
        r:Show()
      else
        r:Hide()
      end
    end
    UI.secSearch:SetHeight(30 + math.max(1, math.min(#res, #UI.searchRows)) * UI.SEARCH_ROW_H + 4)
  end
  UI.secSearch:SetShown(UI.searchOpen and true or false)

  -- stack sections
  local top = -25
  for _, sec in ipairs({ UI.secLevel, UI.secGroup, UI.secTabs, UI.secNow, UI.secAsk, UI.secNext, UI.secSugg, UI.secAddons, UI.secFoot }) do
    if sec:IsShown() then
      sec:ClearAllPoints()
      sec:SetPoint("TOPLEFT", UI.frame, "TOPLEFT", 1, top)
      sec:SetPoint("TOPRIGHT", UI.frame, "TOPRIGHT", -1, top)
      top = top - sec:GetHeight()
    end
  end
  -- no footer: room at the bottom for the resize corner
  UI.frame:SetHeight(-top + 1 + (UI.secFoot:IsShown() and 0 or 12))

  -- the Later question is about a step that's no longer on the route: close it
  local ask = UI.laterAsk
  if ask and UI.secAsk:IsShown() then
    local still = ask.step == r.current
    for _, s in ipairs(r.upcoming or {}) do if s == ask.step then still = true end end
    if not still then UI.CloseAsk() end
  end

  -- compact line
  local cp = UI.compact
  cp.icon:SetTexture(step and (ICONS[step.kind] or ICONS.text) or ICONS.text)
  cp.name:SetText(step and UI.MutedVerb(SF.Sync.Label(step, G)) or (UI.emptyTitle or "All done!"))
  local cc = (step and inf and inf.color) or C.gold
  cp.name:SetTextColor(step and cc[1] or C.text[1], step and cc[2] or C.text[2], step and cc[3] or C.text[3])
  cp.accent:SetVertexColor(cc[1], cc[2], cc[3], 1)
  paintFade(cp.glow, cc)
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
