-- MinimapIcon: the Stigfinnaren button by the minimap, next to the other addons'.
-- Uses LibDBIcon (shipped with Guidelime and Questie) so minimap addons that
-- collect buttons pick it up too; draws its own button if the library is missing.
--   Left-click: show/hide the window   Shift-click: one-line mode   Right-click: options
local _, SF = ...
local MI = {}
SF.MinimapIcon = MI

MI.NAME = "Stigfinnaren"
MI.ICON = "Interface\\Icons\\INV_Misc_Map02"

function MI.OnClick(_, button)
  if button == "RightButton" then
    SF.OpenOptions()
  elseif IsShiftKeyDown() then
    SF.SetOption("compact", not StigfinnarenDB.compact)
  else
    SF.SetOption("shown", StigfinnarenDB.hidden and true or false)
  end
end

function MI.Tooltip(tt)
  local C = SF.color
  tt:AddLine("Stigfinnaren", C.gold[1], C.gold[2], C.gold[3])
  local cur = SF.result and SF.result.current
  if cur then tt:AddLine("Now: " .. SF.Sync.Label(cur, SF.Game), 1, 1, 1) end
  tt:AddLine("Left-click: show/hide the window", C.muted[1], C.muted[2], C.muted[3])
  tt:AddLine("Shift-click: one-line mode", C.muted[1], C.muted[2], C.muted[3])
  tt:AddLine("Right-click: options", C.muted[1], C.muted[2], C.muted[3])
end

-- own button, only when LibDBIcon isn't there --------------------------------------
local function place(b, db)
  local a = math.rad(db.minimapPos or 200)
  b:ClearAllPoints()
  b:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * 80, math.sin(a) * 80)
end

local function ownButton(db)
  local b = CreateFrame("Button", "StigfinnarenMinimapButton", Minimap)
  b:SetSize(31, 31)
  b:SetFrameStrata("MEDIUM")
  b:SetFrameLevel(8)
  b:RegisterForClicks("AnyUp")
  b:RegisterForDrag("LeftButton")
  local icon = b:CreateTexture(nil, "BACKGROUND")
  icon:SetTexture(MI.ICON)
  icon:SetSize(20, 20)
  icon:SetPoint("TOPLEFT", 7, -5)
  local border = b:CreateTexture(nil, "OVERLAY")
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  border:SetSize(53, 53)
  border:SetPoint("TOPLEFT")
  b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  b:SetScript("OnClick", MI.OnClick)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    MI.Tooltip(GameTooltip)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- drag around the minimap edge
  b:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
      local mx, my = Minimap:GetCenter()
      local cx, cy = GetCursorPosition()
      local s = Minimap:GetEffectiveScale()
      db.minimapPos = math.deg(math.atan2(cy / s - my, cx / s - mx)) % 360
      place(self, db)
    end)
  end)
  b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  place(b, db)
  b:SetShown(not db.hide)
  return b
end

function MI.Create()
  StigfinnarenDB.minimapIcon = StigfinnarenDB.minimapIcon or {}
  local db = StigfinnarenDB.minimapIcon
  local LDB = LibStub and LibStub("LibDataBroker-1.1", true)
  local DBI = LibStub and LibStub("LibDBIcon-1.0", true)
  if LDB and DBI then
    local obj = LDB:NewDataObject(MI.NAME, {
      type = "launcher", text = MI.NAME, icon = MI.ICON,
      OnClick = MI.OnClick, OnTooltipShow = MI.Tooltip,
    })
    DBI:Register(MI.NAME, obj, db)
    MI.dbi = DBI
  elseif Minimap then
    MI.button = ownButton(db)
  end
end

function MI.SetShown(on)
  local db = StigfinnarenDB.minimapIcon
  db.hide = not on
  if MI.dbi then
    if on then MI.dbi:Show(MI.NAME) else MI.dbi:Hide(MI.NAME) end
  elseif MI.button then
    MI.button:SetShown(on)
  end
end
