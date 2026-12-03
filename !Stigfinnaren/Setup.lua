-- Setup: a short guide the first time you log in with Stigfinnaren (and /sf setup).
--  1. Your addons: what Stigfinnaren needs, what we recommend, what else you have
--  2. Settings: "Recommended" (what we decided is best) or "Only show the way"
--  3. Who does what: the recommended addon for each job, "Use Stigfinnaren" on conflicts
--  4. Done: the commands worth knowing
-- Pure helpers first (tested offline), then the window.
local _, SF = ...
SF = SF or {}
local S = {}
SF.Setup = S

-- Addons: { folder, name, kind, what it gives you }. kind: "needed" | "recommended" | "works" | "notneeded"
-- ("works" ones are only listed when installed: they overlap, the next page sorts that out;
-- "notneeded" too: something else already does it better)
S.ADDONS = {
  { "Guidelime", "Guidelime", "needed", "loads the guide" },
  { "GuideLime_TUGs_Forever", "TUG guide", "needed", "the route itself" },
  { "Questie", "Questie", "recommended", "places, mob levels, quest items, elites" },
  { "GearQuestForever", "GearQuestForever", "recommended", "a \"gear\" mark on quests with upgrades" },
  { "Leatrix_Maps", "Leatrix Maps", "recommended", "a better world map; nothing overlaps" },
  { "Attune", "Attune", "recommended", "dungeon quests on the route and the dungeon card" },
  { "OneForAll", "OneForAll", "recommended", "reward stat weights, dungeons, trainer spells on its bar" },
  { "AllClassPlan", "AllClassPlan", "notneeded", "OneForAll's bar does it; its reminders have no switch" },
  { "Leatrix_Plus", "Leatrix Plus", "works", "many small settings" },
  { "EllesmereUI", "EllesmereUI", "works", "the whole interface" },
}

-- state(folder) -> "on" | "off" (installed, turned off) | "missing"
-- -> { { name, kind, why, state } } (works-with addons only when installed)
function S.AddonList(state)
  local out = {}
  for _, a in ipairs(S.ADDONS) do
    local st = state(a[1])
    if (a[3] ~= "works" and a[3] ~= "notneeded") or st ~= "missing" then
      out[#out + 1] = { folder = a[1], name = a[2], kind = a[3], why = a[4], state = st }
    end
  end
  return out
end

-- the switches on page 2: { key, label, what it does }
S.CHOICES = {
  { "auto", "Accept and turn in TUG quests", "only the quests the route wants" },
  { "fly", "Fly to the step's destination", "at the flight master" },
  { "vendor", "Sell gray items and repair", "when you open a vendor" },
  { "supplies", "Buy food, drink and ammo", "at most a quarter of your money" },
  { "abandon", "Offer to abandon gray quests", "a card asks first" },
  { "tracker", "Quest tracker follows the route", "the next steps' quests" },
  { "hideGuidelime", "Hide Guidelime's own window", "otherwise the guide shows twice" },
  { "minimap", "Minimap icon", "left: window, right: options" },
}

-- presets: "recommended" = what we decided is best for fast leveling; "route" = only show the way
S.PRESETS = {
  recommended = { auto = true, fly = true, vendor = true, supplies = true, abandon = true, tracker = true,
                  hideGuidelime = true, minimap = true },
  route = { auto = false, fly = false, vendor = false, supplies = false, abandon = false, tracker = true,
            hideGuidelime = true, minimap = true },
}

-- which preset the current switches match (nil = your own mix)
function S.Matching(get)
  for _, name in ipairs({ "recommended", "route" }) do
    local same = true
    for key, v in pairs(S.PRESETS[name]) do if (get(key) and true or false) ~= v then same = false; break end end
    if same then return name end
  end
  return nil
end

-- show at login? Only the first time (or after /sf setup)
function S.ShouldShow(db) return not (db and db.setupDone) end

-- WoW side ------------------------------------------------------------------------
if not CreateFrame then return S end   -- loaded outside the game (tests)

local C = SF.color
local RED = { 1, 0.31, 0.31 }
local WHITE = "Interface\\Buttons\\WHITE8x8"
local BACKDROP = BackdropTemplateMixin and "BackdropTemplate" or nil
local W, H = 520, 430
local PAGES = 4
local frame, pages, page = nil, {}, 1
local checks, rows = {}, {}

local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
local getInfo = (C_AddOns and C_AddOns.GetAddOnInfo) or GetAddOnInfo
function S.State(folder)
  if isLoaded and isLoaded(folder) then return "on" end
  if not getInfo then return "missing" end
  local name, _, _, _, reason = getInfo(folder)
  if not name or reason == "MISSING" then return "missing" end
  return "off"
end

local function text(parent, size, color, template)
  local f = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlight")
  local font, _, flags = f:GetFont()
  f:SetFont(font, size or 12, flags)
  if color then f:SetTextColor(color[1], color[2], color[3]) end
  f:SetJustifyH("LEFT")
  return f
end

local function box(f, bg, border)
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    f:SetBackdropColor(bg[1], bg[2], bg[3], 1)
    f:SetBackdropBorderColor(border[1], border[2], border[3], 1)
  end
end

-- buttons in the window's own style (primary = gold)
local function button(parent, label, width, fn, primary)
  local b = CreateFrame("Button", nil, parent, BACKDROP)
  b:SetSize(width, 24)
  local bg = primary and { 0.30, 0.23, 0.07 } or { 0.17, 0.15, 0.12 }
  local hover = primary and { 0.40, 0.31, 0.10 } or { 0.24, 0.21, 0.16 }
  box(b, bg, primary and C.border or C.line)
  b.label = text(b, 12, primary and C.gold or C.text)
  b.label:SetPoint("CENTER")
  b.label:SetJustifyH("CENTER")
  b.label:SetText(label)
  b.SetText = function(self, t) self.label:SetText(t) end
  local setEnabled = b.SetEnabled
  b.SetEnabled = function(self, on)
    setEnabled(self, on)
    self.label:SetAlpha(on and 1 or 0.35)
  end
  b:SetScript("OnEnter", function(self) if self:IsEnabled() then self:SetBackdropColor(hover[1], hover[2], hover[3], 1) end end)
  b:SetScript("OnLeave", function(self) self:SetBackdropColor(bg[1], bg[2], bg[3], 1) end)
  b:SetScript("OnClick", fn)
  return b
end

-- a check box in the same style: a small box with a gold square when on
local function checkbox(parent)
  local cb = CreateFrame("CheckButton", nil, parent, BACKDROP)
  cb:SetSize(16, 16)
  box(cb, { 0.07, 0.06, 0.05 }, C.border)
  cb.mark = cb:CreateTexture(nil, "ARTWORK")
  cb.mark:SetTexture(WHITE)
  cb.mark:SetVertexColor(C.gold[1], C.gold[2], C.gold[3])
  cb.mark:SetPoint("TOPLEFT", 4, -4); cb.mark:SetPoint("BOTTOMRIGHT", -4, 4)
  local setChecked = cb.SetChecked
  cb.SetChecked = function(self, on)
    setChecked(self, on)
    self.mark:SetShown(on and true or false)
  end
  return cb
end

local function para(parent, y, msg, color, size, lines)
  size = size or 12
  local t = text(parent, size, color or C.text)
  t:SetPoint("TOPLEFT", 20, y); t:SetPoint("TOPRIGHT", -20, y)
  t:SetHeight((lines or 3) * (size + 4))
  t:SetJustifyV("TOP")
  t:SetWordWrap(true)
  t:SetMaxLines(lines or 3)
  t:SetText(msg)
  return t
end

-- page 1: your addons ---------------------------------------------------------------
local ADDON_ROWS = #S.ADDONS
local function buildAddonList(p)
  para(p, -4, "Stigfinnaren follows the TUG guide for you: the best next step from where you stand, "
    .. "slow quests skipped, an arrow to the target and the small chores done. It works together "
    .. "with these addons:")
  p.lines = {}
  for i = 1, ADDON_ROWS do
    local t = text(p, 12)
    t:SetPoint("TOPLEFT", 24, -62 - (i - 1) * 21)
    t:SetPoint("RIGHT", -16, 0)
    t:SetWordWrap(false)
    p.lines[i] = t
  end
  p.foot = para(p, -62 - ADDON_ROWS * 21 - 4, "", C.muted, 11, 2)
end

local STATE_TEXT = { on = { "installed", C.good }, off = { "turned off", C.warn }, missing = { "not installed", C.muted } }
local KIND_TEXT = { needed = "needed", recommended = "recommended", works = "works together", notneeded = "not needed" }

local function refreshAddonList(p)
  local list = S.AddonList(S.State)
  local missing = 0
  for i = 1, ADDON_ROWS do
    local a, t = list[i], p.lines[i]
    if a then
      local st = STATE_TEXT[a.state]
      local color = (a.kind == "needed" and a.state ~= "on") and RED
                    or (a.kind == "notneeded" and a.state == "on") and C.warn or st[2]
      if a.state ~= "on" and (a.kind == "needed" or a.kind == "recommended") then missing = missing + 1 end
      t:SetText(SF.Colorize(st[1], color) .. "   " .. a.name .. SF.Colorize("  " .. KIND_TEXT[a.kind] .. ": " .. a.why, C.muted))
      t:Show()
    else
      t:Hide()
    end
  end
  p.foot:SetText(missing > 0
    and "Install the missing ones from CurseForge (or turn them on under AddOns at the character screen), then /reload."
    or "You have everything we recommend.")
end

-- page 2: settings -----------------------------------------------------------------
local function refreshChoices(p)
  for _, cb in ipairs(checks) do
    local on = SF.Options.Get(cb.key)
    cb:SetChecked(on)
    local rec = S.PRESETS.recommended[cb.key]
    local tag = (on ~= rec) and SF.Colorize("  recommended: " .. (rec and "on" or "off"), C.gold) or ""
    cb.label:SetText(cb.text .. SF.Colorize("  " .. cb.what, C.muted) .. tag)
  end
  local m = S.Matching(SF.Options.Get)
  p.status:SetText(m == "recommended" and SF.Colorize("Recommended settings", C.good)
                   or m == "route" and "Only showing the way" or "Your own mix")
end

local function buildChoices(p)
  para(p, -4, "How much should Stigfinnaren do for you? Recommended is what we tuned for the fastest leveling.", nil, 12, 2)
  p.recommended = button(p, "Recommended", 140, function()
    for k, v in pairs(S.PRESETS.recommended) do SF.SetOption(k, v) end
    refreshChoices(p)
  end, true)
  p.recommended:SetPoint("TOPLEFT", 20, -40)
  p.route = button(p, "Only show the way", 150, function()
    for k, v in pairs(S.PRESETS.route) do SF.SetOption(k, v) end
    refreshChoices(p)
  end)
  p.route:SetPoint("LEFT", p.recommended, "RIGHT", 8, 0)
  p.status = text(p, 12, C.text)
  p.status:SetPoint("LEFT", p.route, "RIGHT", 12, 0)
  for i, item in ipairs(S.CHOICES) do
    local cb = checkbox(p)
    cb:SetPoint("TOPLEFT", 24, -76 - (i - 1) * 23)
    cb.key, cb.text, cb.what = item[1], item[2], item[3]
    cb.label = text(cb, 12, C.text)
    cb.label:SetPoint("LEFT", cb, "RIGHT", 8, 0)
    cb:SetScript("OnClick", function(self)
      SF.SetOption(self.key, self:GetChecked() and true or false)
      refreshChoices(p)
    end)
    checks[#checks + 1] = cb
  end
end

-- page 3: who does what ---------------------------------------------------------------
local function refreshJobs(p)
  local P = SF.Partners
  local status = P.Status(P.Env(), P.Ours)
  local clash, off, fixes = false, false, 0
  for i, s in ipairs(status) do
    local r = rows[i]
    if s.conflict then clash = true end
    if not s.asRecommended then off = true end
    local who
    if s.conflict then who = SF.Colorize(table.concat(s.names, " + "), RED)
    elseif s.owner == "Stigfinnaren" then who = SF.Colorize("Stigfinnaren", C.gold)
    elseif s.owner then who = s.owner
    else who = SF.Colorize("nobody (off)", C.muted) end
    r.job = s.job
    r.label:SetText(s.label)
    r.owner:SetText(who)
    r.rec:SetText(s.asRecommended and SF.Colorize("recommended", C.good)
                  or SF.Colorize("recommended: " .. s.recommended, C.gold))
    local canFix = s.recommended == "Stigfinnaren" and not s.asRecommended and (s.fixable or not s.partner)
    if canFix then fixes = fixes + 1; r.button:Show(); r.rec:Hide() else r.button:Hide(); r.rec:Show() end
  end
  if fixes > 1 then p.all:Show() else p.all:Hide() end
  if clash then
    p.intro:SetText("Red: two addons do the same job and click the same buttons. \"Use Stigfinnaren\" turns "
      .. "it off in the other addons (Leatrix Plus: change it there, /sf addons says where).")
  elseif off then
    p.intro:SetText("Each job should be done by one addon. Gold shows what we recommend.")
  else
    p.intro:SetText("Each job is done by one addon, the way we recommend.")
  end
end

local function buildJobs(p)
  p.intro = para(p, -4, "", nil, 12, 2)
  for i = 1, #SF.Partners.JOBS do
    local y = -50 - (i - 1) * 26
    local r = {}
    r.label = text(p, 12, C.text); r.label:SetPoint("TOPLEFT", 24, y)
    r.owner = text(p, 12, C.text); r.owner:SetPoint("TOPLEFT", 150, y)
    r.rec = text(p, 11, C.muted); r.rec:SetPoint("TOPRIGHT", -20, y - 1); r.rec:SetJustifyH("RIGHT")
    r.button = button(p, "Use Stigfinnaren", 120, function()
      SF.Addons.Apply(r.job)
      refreshJobs(p)
      refreshChoices(pages[2])
    end, true)
    r.button:SetPoint("TOPRIGHT", -16, y + 5)
    rows[i] = r
  end
  local all = button(p, "Use all recommended", 170, function() S.UseRecommended(); refreshJobs(p); refreshChoices(pages[2]) end, true)
  p.all = all
  all:SetPoint("TOPLEFT", 20, -50 - #SF.Partners.JOBS * 26 - 2)
end

-- every job whose recommended owner is Stigfinnaren and that can be fixed from here
function S.UseRecommended()
  local P = SF.Partners
  for _, s in ipairs(P.Status(P.Env(), P.Ours)) do
    if s.recommended == "Stigfinnaren" and not s.asRecommended and (s.fixable or not s.partner) then
      SF.Addons.Apply(s.job)
    end
  end
end

-- page 4: done -----------------------------------------------------------------------
local function buildDone(p)
  para(p, -4, "All set. Walk to the step in the window and follow the arrow.")
  local lines = {
    { "/sf", "show or hide the window" },
    { "/sf options", "every setting" },
    { "/sf addons", "who does what among your addons" },
    { "/sf setup", "this guide again" },
  }
  for i, l in ipairs(lines) do
    local t = text(p, 12, C.text)
    t:SetPoint("TOPLEFT", 28, -40 - (i - 1) * 22)
    t:SetText(SF.Colorize(l[1], C.gold) .. "   " .. l[2])
  end
  para(p, -136, "Suggestions (gray quests, flight paths, a good place to stop, ...) show up as cards in "
    .. "the window. Later hides a card.", C.muted)
end

local TITLES = { "Welcome to Stigfinnaren", "How much should it do?", "Who does what", "Ready" }
local REFRESH = { refreshAddonList, refreshChoices, refreshJobs, function() end }

local function show(n)
  page = math.max(1, math.min(PAGES, n))
  for i, p in ipairs(pages) do if i == page then p:Show() else p:Hide() end end
  frame.title:SetText(TITLES[page])
  frame.step:SetText(page .. " / " .. PAGES)
  REFRESH[page](pages[page])
  frame.back:SetEnabled(page > 1)
  frame.next:SetText(page == PAGES and "Start leveling" or "Next")
end

function S.Finish()
  StigfinnarenDB.setupDone = SF.version or true
  if frame then frame:Hide() end
  if StigfinnarenDB.hidden then SF.SetOption("shown", true) end
end

function S.Create()
  if frame then return frame end
  frame = CreateFrame("Frame", "StigfinnarenSetup", UIParent, BACKDROP)
  S.frame = frame
  frame:SetSize(W, H)
  frame:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
  frame:SetFrameStrata("DIALOG")
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
  frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
  if frame.SetBackdrop then
    frame:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    frame:SetBackdropColor(0.11, 0.10, 0.08, 0.97)
    frame:SetBackdropBorderColor(C.border[1], C.border[2], C.border[3], 1)
  end
  -- not in UISpecialFrames: Esc then runs Blizzard's window closing with our taint, and
  -- Forever blocks the game menu's Logout / Exit after that. The window has its own buttons.

  local brand = text(frame, 15, C.gold, "GameFontNormal")
  brand:SetFont("Fonts\\MORPHEUS.TTF", 15, "")
  brand:SetPoint("TOPLEFT", 16, -12)
  brand:SetText("Stigfinnaren")
  frame.step = text(frame, 11, C.muted)
  frame.step:SetPoint("TOPRIGHT", -16, -15)
  frame.title = text(frame, 16, C.text, "GameFontNormalLarge")
  frame.title:SetPoint("TOPLEFT", 16, -38)

  local builders = { buildAddonList, buildChoices, buildJobs, buildDone }
  for i, build in ipairs(builders) do
    local p = CreateFrame("Frame", nil, frame)
    p:SetPoint("TOPLEFT", 0, -62); p:SetPoint("BOTTOMRIGHT", 0, 44)
    pages[i] = p
    build(p)
  end

  frame.next = button(frame, "Next", 130, function()
    if page == PAGES then S.Finish() else show(page + 1) end
  end, true)
  frame.next:SetPoint("BOTTOMRIGHT", -16, 12)
  frame.back = button(frame, "Back", 90, function() show(page - 1) end)
  frame.back:SetPoint("RIGHT", frame.next, "LEFT", -8, 0)
  local skip = button(frame, "Skip", 90, function() S.Finish() end)
  skip:SetPoint("BOTTOMLEFT", 16, 12)
  frame:SetScript("OnHide", function() StigfinnarenDB.setupDone = StigfinnarenDB.setupDone or SF.version or true end)
  return frame
end

function S.Open(n)
  S.Create()
  frame:Show()
  show(n or 1)
end

function S.Next() show(page + 1) end
function S.Page() return page end

return S
