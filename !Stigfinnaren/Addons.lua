-- Addons: the "Who does what" page (Options > Stigfinnaren > Who does what) and /sf addons.
-- One row per job: who does it now, a red mark when two addons do the same thing, and a
-- "Use Stigfinnaren" button that turns the job off in the other addons (after you say
-- yes) and turns it on in Stigfinnaren. Addons whose setting can't be changed from here
-- (Leatrix Plus, AllClassPlan) get a line saying where to turn it off.
local _, SF = ...
local A = {}
SF.Addons = A

local P = SF.Partners

-- Turn the job off in the other addons and on in Stigfinnaren. Returns changed, manual.
function A.Apply(job)
  local changed, manual = P.TakeOver(P.Env(), job)
  local key = P.JOB_OPTION[job]
  if key and not SF.Options.Get(key) then SF.SetOption(key, true) end
  local label = P.JOB_LABEL[job]
  if #changed > 0 then
    SF.Print(label .. ": turned off in " .. table.concat(changed, ", ") .. ". Stigfinnaren does it now.")
  end
  for _, where in ipairs(manual) do
    SF.Print(label .. ": still on in another addon. Turn it off in " .. where .. ".")
  end
  if SF.Replan then SF.Replan() end
  A.Refresh()
  return changed, manual
end

-- chat lines for /sf addons
function A.Lines()
  local out = {}
  for _, s in ipairs(P.Status(P.Env(), P.Ours)) do
    local who = s.owner or "nobody (off)"
    if s.conflict then who = table.concat(s.names, " + ") .. "  <- two addons do the same" end
    if not s.asRecommended then who = who .. "  (recommended: " .. s.recommended .. ")" end
    out[#out + 1] = s.label .. ": " .. who
  end
  return out
end

-- The page ------------------------------------------------------------------------
local panel, rows = nil, {}

local function ownerText(s)
  if s.conflict then return SF.Colorize(table.concat(s.names, " + "), { 1, 0.31, 0.31 }) end
  if not s.owner then return SF.Colorize("nobody (off)", SF.color.muted) end
  if s.owner == "Stigfinnaren" then return SF.Colorize("Stigfinnaren", SF.color.gold) end
  return s.owner
end

function A.Refresh()
  if not panel then return end
  local status = P.Status(P.Env(), P.Ours)
  for i, s in ipairs(status) do
    local r = rows[i]
    if r then
      r.job = s.job
      r.label:SetText(s.label)
      r.owner:SetText(ownerText(s))
      local note = ""
      if not s.asRecommended then
        note = "Recommended: " .. s.recommended .. " (" .. s.why .. ")."
        if s.partner and not s.fixable then note = note .. " Turn it off in " .. table.concat(s.manual, "; ") .. "." end
      end
      r.note:SetText(SF.Colorize(note, SF.color.muted))
      if s.partner and s.fixable and s.recommended == "Stigfinnaren" then r.button:Show() else r.button:Hide() end
    end
  end
end

local function confirm(job)
  local env = P.Env()
  local names = {}
  for _, s in ipairs(P.Status(env, P.Ours)) do
    if s.job == job then names = s.names end
  end
  A.Ask(("Let Stigfinnaren do \"%s\"?\n\nThis turns it off in %s. You can turn it back on there.")
    :format(P.JOB_LABEL[job] or job, table.concat(names, ", ")), function() SF.Try("addons", A.Apply, job) end)
end
A.Confirm = confirm

-- Our own Yes/No box. Blizzard's StaticPopup is shared with the game's own dialogs (logout,
-- quit...): shown from an addon it carries the addon's taint, and Forever then blocks them.
local ask
function A.Ask(message, onYes)
  if not ask then
    ask = CreateFrame("Frame", nil, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    ask:SetSize(340, 130)
    ask:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
    ask:SetFrameStrata("DIALOG")
    ask:EnableMouse(true)
    if ask.SetBackdrop then
      ask:SetBackdrop({ bgFile = "Interface\Buttons\WHITE8x8", edgeFile = "Interface\Buttons\WHITE8x8", edgeSize = 1 })
      ask:SetBackdropColor(0.11, 0.10, 0.08, 0.97)
      ask:SetBackdropBorderColor(SF.color.border[1], SF.color.border[2], SF.color.border[3], 1)
    end
    ask.text = ask:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    ask.text:SetPoint("TOPLEFT", 14, -14)
    ask.text:SetPoint("TOPRIGHT", -14, -14)
    ask.text:SetJustifyH("LEFT")
    local function btn(label, x, fn)
      local b = CreateFrame("Button", nil, ask, "UIPanelButtonTemplate")
      b:SetSize(90, 22)
      b:SetPoint("BOTTOM", ask, "BOTTOM", x, 12)
      b:SetText(label)
      b:SetScript("OnClick", fn)
      return b
    end
    ask.yes = btn(YES or "Yes", -50, function() ask:Hide(); if ask.onYes then ask.onYes() end end)
    ask.no = btn(NO or "No", 50, function() ask:Hide() end)
  end
  ask.text:SetText(message)
  ask.onYes = onYes
  ask:Show()
  A.asking = ask
  return ask
end

function A.Create()
  if not CreateFrame then return end
  panel = CreateFrame("Frame")
  panel.name = "Who does what"
  panel.parent = "Stigfinnaren"
  A.panel = panel

  local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -16)
  title:SetText("Who does what")
  local sub = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
  sub:SetText("Each job should be done by one addon. Stigfinnaren steps aside where another addon does it.")

  local y = -64
  for i = 1, #P.JOBS do
    local r = {}
    r.label = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    r.label:SetPoint("TOPLEFT", 20, y)
    r.owner = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    r.owner:SetPoint("TOPLEFT", 180, y)
    r.button = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    r.button:SetSize(140, 22)
    r.button:SetPoint("TOPLEFT", 440, y + 4)
    r.button:SetText("Use Stigfinnaren")
    r.button:SetScript("OnClick", function() confirm(r.job) end)
    r.note = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    r.note:SetPoint("TOPLEFT", 180, y - 16)
    rows[i] = r
    y = y - 40
  end
  local foot = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  foot:SetPoint("TOPLEFT", 20, y - 6)
  foot:SetText("Leatrix Plus saves its own settings when you log out, so change those in Leatrix Plus itself.")

  panel:SetScript("OnShow", A.Refresh)

  local parent = SF.Options and SF.Options.category
  if parent and Settings and Settings.RegisterCanvasLayoutSubcategory then
    A.category = Settings.RegisterCanvasLayoutSubcategory(parent, panel, "Who does what")
  elseif InterfaceOptions_AddCategory then
    InterfaceOptions_AddCategory(panel)
  end
  A.Refresh()
end

function A.Open()
  if A.category and Settings and Settings.OpenToCategory then
    Settings.OpenToCategory(A.category.GetID and A.category:GetID() or A.category.ID)
  elseif InterfaceOptionsFrame_OpenToCategory then
    InterfaceOptionsFrame_OpenToCategory(panel)
    InterfaceOptionsFrame_OpenToCategory(panel)
  end
end

return A
