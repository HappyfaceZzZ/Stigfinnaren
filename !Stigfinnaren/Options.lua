-- Options: the Stigfinnaren page in the game's options (Esc > Options > AddOns).
-- Every switch here is the same as a /sf command; Main's SF.SetOption does the work.
local _, SF = ...
local O = {}
SF.Options = O

-- { key, label, tooltip }
O.SECTIONS = {
  { "Window", {
    { "shown", "Show the window", "Same as /sf. Key binding: Esc > Key Bindings > AddOns." },
    { "compact", "One-line mode", "Only the current step, in one line (/sf compact)." },
    { "arrow", "Arrow to the next target", "The arrow at the top of the screen (/sf arrow)." },
    { "pins", "Dots on the minimap and world map", "Numbered dots and the dashed path (/sf map)." },
    { "minimap", "Minimap icon", "Left-click: show/hide the window. Right-click: these options (/sf minimap)." },
    { "hideGuidelime", "Hide Guidelime's own window", "Guidelime would show the same guide twice (/sf guidelime)." },
  } },
  { "Speed helpers", {
    { "auto", "Accept and turn in TUG quests", "Only quests the route wants. Hold Shift at the NPC to do it yourself (/sf auto)." },
    { "fly", "Fly to the step's destination", "At the flight master, on a \"Fly to\" step (/sf fly)." },
    { "vendor", "Sell gray items and repair", "When you open a vendor (/sf vendor)." },
    { "buttons", "Quest item and target buttons", "Under the arrow. Shift-drag to move them (/sf buttons)." },
    { "sound", "Sound when a step is done", "Plus a short flash on the window (/sf sound)." },
  } },
}

-- current value of an option (true = on)
function O.Get(key)
  local db = StigfinnarenDB or {}
  if key == "shown" then return not db.hidden end
  if key == "minimap" then return not (db.minimapIcon and db.minimapIcon.hide) end
  return db[key] and true or false
end

function O.Label(key)
  for _, sec in ipairs(O.SECTIONS) do
    for _, it in ipairs(sec[2]) do if it[1] == key then return it[2] end end
  end
  return key
end

-- WoW side ----------------------------------------------------------------------
local panel, checks = nil, {}

local function check(parent, item, y)
  local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  cb:SetSize(24, 24)
  cb:SetPoint("TOPLEFT", 16, y)
  cb.label = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  cb.label:SetPoint("LEFT", cb, "RIGHT", 4, 1)
  cb.label:SetText(item[2])
  cb.key = item[1]
  cb:SetScript("OnClick", function(self) SF.SetOption(self.key, self:GetChecked() and true or false) end)
  cb:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(item[2])
    GameTooltip:AddLine(item[3], 1, 1, 1, true)
    GameTooltip:Show()
  end)
  cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
  checks[#checks + 1] = cb
  return cb
end

local function button(parent, label, width, fn)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(width, 22)
  b:SetText(label)
  b:SetScript("OnClick", fn)
  return b
end

function O.Refresh()
  for _, cb in ipairs(checks) do cb:SetChecked(O.Get(cb.key)) end
  if panel and panel.info then
    local pace = StigfinnarenChar and StigfinnarenChar.pace or {}
    panel.info:SetText(string.format(
      "Your pace: %.0f s per kill/item (%d samples).   Real time measured for %d quests.",
      SF.Speed.Unit(pace), pace.samples or 0, SF.Clock.Count(StigfinnarenDB.questTimes)))
  end
end

function O.Create()
  panel = CreateFrame("Frame")
  panel.name = "Stigfinnaren"
  O.panel = panel

  local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -16)
  title:SetText("Stigfinnaren " .. SF.Colorize(SF.version or "", SF.color.muted))
  local sub = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
  sub:SetText("Smart leveling route built on TUG. Every switch is also a /sf command.")

  local y = -64
  for _, sec in ipairs(O.SECTIONS) do
    local h = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    h:SetPoint("TOPLEFT", 16, y)
    h:SetText(sec[1])
    y = y - 22
    for _, item in ipairs(sec[2]) do
      check(panel, item, y)
      y = y - 26
    end
    y = y - 10
  end

  local reset = button(panel, "Reset positions", 150, function() SlashCmdList.STIGFINNAREN("reset") end)
  reset:SetPoint("TOPLEFT", 20, y)
  local hidden = button(panel, "Show hidden suggestions", 190, function() SlashCmdList.STIGFINNAREN("class") end)
  hidden:SetPoint("LEFT", reset, "RIGHT", 8, 0)
  y = y - 34

  panel.info = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  panel.info:SetPoint("TOPLEFT", 20, y)
  local keys = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  keys:SetPoint("TOPLEFT", panel.info, "BOTTOMLEFT", 0, -6)
  keys:SetText("Key bindings (window, Later, quest item, target): Esc > Key Bindings > AddOns > Stigfinnaren.")

  panel:SetScript("OnShow", O.Refresh)

  if Settings and Settings.RegisterCanvasLayoutCategory then
    local category = Settings.RegisterCanvasLayoutCategory(panel, "Stigfinnaren")
    Settings.RegisterAddOnCategory(category)
    O.category = category
  elseif InterfaceOptions_AddCategory then
    InterfaceOptions_AddCategory(panel)
  end
end

function O.Open()
  if O.category and Settings and Settings.OpenToCategory then
    Settings.OpenToCategory(O.category.GetID and O.category:GetID() or O.category.ID)
  elseif InterfaceOptionsFrame_OpenToCategory then
    -- the old frame needs two calls the first time
    InterfaceOptionsFrame_OpenToCategory(panel)
    InterfaceOptionsFrame_OpenToCategory(panel)
  end
end
SF.OpenOptions = function() O.Open() end
