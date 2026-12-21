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
    { "zoneMode", "Zone mode", "You pick up the quests you like; the route does the ones in your log in the fastest order. Off: TUG mode, TUG's quests in TUG's order. Also in the guide menu (/sf zone)." },
    { "story", "Zone mode: the zone's story", "A gold box above Now: the zone's biggest quest chains as chapters, a dot per quest, and the zone it leads on to. With nothing left in your log here, the route takes the story's next quest (/sf story)." },
    { "sharedOnly", "Group: shared quests only", "In a group, only the quests everyone still needs (and flights, hearth). Off: everyone's quests, shared ones first (/sf shared)." },
    { "tugOrder", "Follow TUG's order exactly", "Steps in TUG's order, no quests left out as slow. Off: the nearest step first and slow quests left out (/sf tug)." },
    { "auto", "Accept and turn in TUG quests", "Only quests the route wants. Hold Shift at the NPC to do it yourself (/sf auto)." },
    { "fly", "Fly to the step's destination", "At the flight master, on a \"Fly to\" step (/sf fly)." },
    { "vendor", "Sell gray items and repair", "When you open a vendor (/sf vendor)." },
    { "buttons", "Quest item and target buttons", "Under the arrow. Shift-drag to move them (/sf buttons)." },
    { "sound", "Sound when a step is done", "Plus a short flash on the window (/sf sound)." },
  } },
  { "Tips", {
    { "solo", "Level on your own in a group", "For a group that's only social: no shared route, no group cards; Later works as solo (/sf solo)." },
    { "groupWait", "Wait for the group", "A card when someone in the group is dead or offline (/sf wait)." },
    { "danger", "Dangerous mobs at the next step", "On Now, only for what can really kill you: elites above your level, and mobs far above you, right where the quest is. Levels from Questie (/sf danger)." },
    { "dungeons", "Dungeon for your group", "With 3+ in the group, a dungeon that fits your level (the one the route leads to first), from OneForAll or Attune (/sf dungeons)." },
    { "talents", "Unspent talent points", "Says where your talent plan is: AllClassPlan or OneForAll (/sf talents)." },
    { "upgrades", "Upgrades in your bags", "A card when something in your bags beats what you wear, by GearQuest's score for your spec (or OneForAll's). Yes equips it (/sf upgrades)." },
    { "addonPanel", "\"Good to know\" panel", "Under Suggestions: your GearQuest hunts and whether their quest is on the route, the dungeon for your level, talent points (/sf panel)." },
    { "rested", "A good place to stop", "After 45 min, when you are in an inn or a city: logging out earns rested XP (/sf rested)." },
  } },
  { "Chores", {
    { "abandon", "Offer to abandon gray quests", "A card asks first; No keeps them (/sf abandon)." },
    { "flightpaths", "Remind me of new flight paths", "When a flight master you don't know is close (/sf flightpaths)." },
    { "hearth", "Set the hearthstone for the route", "The innkeeper binds you on a \"Set hearth\" step, and a warning when it is in the wrong place (/sf hearth)." },
    { "trainer", "Remind me to train new spells", "At even levels; the trainer shows the cost (/sf trainer)." },
    { "supplies", "Buy food, drink and ammo", "Warns when low and tops up at vendors, with at most a quarter of your money (/sf supplies)." },
    { "questItems", "Clean up old quest items", "Sold at vendors; the ones that can't be sold are deleted when you say Yes (/sf questitems)." },
    { "tracker", "Quest tracker follows the route", "The game's tracker shows the quests of the next steps (/sf tracker). Not on Forever's new quest log: it would get Logout blocked." },
    { "session", "Session summary at login", "XP, levels and quests of your last session (/sf session shows this one)." },
  }, column = 2 },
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

local function check(parent, item, y, x)
  local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  cb:SetSize(24, 24)
  cb:SetPoint("TOPLEFT", x or 16, y)
  cb.label = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  cb.label:SetPoint("LEFT", cb, "RIGHT", 4, 1)
  cb.label:SetText(item[2])
  cb.key, cb.text = item[1], item[2]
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
  local handled = SF.Partners and SF.Partners.Handled() or {}
  for _, cb in ipairs(checks) do
    cb:SetChecked(O.Get(cb.key))
    -- another addon does this job: say so (the switch still works when that one is turned off)
    local who = SF.Partners and SF.Partners.ForOption(handled, cb.key)
    cb.label:SetText(who and (cb.text .. SF.Colorize("  (done by " .. who .. ")", SF.color.muted)) or cb.text)
  end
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

  -- two columns: window + speed helpers on the left, chores on the right
  local y, bottom = -64, -64
  for _, sec in ipairs(O.SECTIONS) do
    local x = (sec.column == 2) and 330 or 16
    if sec.column == 2 then y = -64 end
    local h = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    h:SetPoint("TOPLEFT", x, y)
    h:SetText(sec[1])
    y = y - 22
    for _, item in ipairs(sec[2]) do
      check(panel, item, y, x)
      y = y - 26
    end
    y = y - 10
    bottom = math.min(bottom, y)
  end
  y = bottom

  local reset = button(panel, "Reset positions", 150, function() SlashCmdList.STIGFINNAREN("reset") end)
  reset:SetPoint("TOPLEFT", 20, y)
  local hidden = button(panel, "Show hidden suggestions", 190, function() SlashCmdList.STIGFINNAREN("class") end)
  hidden:SetPoint("LEFT", reset, "RIGHT", 8, 0)
  local setup = button(panel, "Run setup again", 150, function() SlashCmdList.STIGFINNAREN("setup") end)
  setup:SetPoint("LEFT", hidden, "RIGHT", 8, 0)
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
