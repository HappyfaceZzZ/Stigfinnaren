-- Map: the arrow towards the next step, and numbered dots for the next steps
-- on the minimap and the world map (HereBeDragons-Pins, already loaded by
-- Guidelime/Questie).
local _, SF = ...
local M = {}
SF.Map = M
local C = SF.color

local PINS = 6
local DOT = {
  accept = "Interface\\COMMON\\Indicator-Yellow",
  turnin = "Interface\\COMMON\\Indicator-Green",
  ["do"] = "Interface\\COMMON\\Indicator-Red",
}
local DOT_OTHER = "Interface\\COMMON\\Indicator-Gray"

local function pinsLib() return LibStub and LibStub("HereBeDragons-Pins-2.0", true) end

-- Arrow -----------------------------------------------------------------------
function M.CreateArrow()
  if M.arrow then return end
  local db = StigfinnarenDB
  local f = CreateFrame("Frame", "StigfinnarenArrow", UIParent)
  M.arrow = f
  f:SetSize(160, 78)
  f:SetFrameStrata("MEDIUM")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self) self:StartMoving() end)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint()
    db.arrowPoint = { p, rp, x, y }
  end)
  local pt = db.arrowPoint or { "TOP", "TOP", 0, -100 }
  f:SetPoint(pt[1], UIParent, pt[2], pt[3], pt[4])

  f.tex = f:CreateTexture(nil, "ARTWORK")
  f.tex:SetTexture(SF.UI.MEDIA .. "arrow")
  f.tex:SetSize(52, 52)
  f.tex:SetPoint("TOP", 0, 0)

  f.here = f:CreateTexture(nil, "ARTWORK")
  f.here:SetTexture("Interface\\COMMON\\Indicator-Green")
  f.here:SetSize(22, 22)
  f.here:SetPoint("CENTER", f.tex, "CENTER")

  f.name = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  f.name:SetPoint("TOP", f.tex, "BOTTOM", 0, 2)
  f.name:SetWidth(220)
  f.name:SetWordWrap(false)
  f.name:SetShadowOffset(1, -1)
  f.dist = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  f.dist:SetPoint("TOP", f.name, "BOTTOM", 0, -1)
  f.dist:SetShadowOffset(1, -1)

  local acc = 0
  f:SetScript("OnUpdate", function(self, elapsed)
    acc = acc + elapsed
    if acc < 0.05 then return end
    acc = 0
    M.UpdateArrow()
  end)
  f:Hide()
end

-- What the arrow points at: set by Main after each plan. A step without a place on the
-- map (an NPC inside a dungeon, ...) still shows its name, with "no map position".
function M.SetTarget(step, point, label)
  M.target = (point or (step and label)) and { step = step, point = point, label = label } or nil
  M.Refresh()
end

function M.Refresh()
  local f = M.arrow
  if not f then return end
  local show = M.target and not StigfinnarenDB.hidden and StigfinnarenDB.arrow ~= false and not SF.Game.InInstance()
  f:SetShown(show and true or false)
  if show then f.name:SetText(M.target.label) end
end

function M.UpdateArrow()
  local f, t = M.arrow, M.target
  if not (f and t) then return end
  if not t.point then
    f.tex:Hide(); f.here:Hide()
    f.dist:SetText("no map position for this step")
    return
  end
  local angle, dist = SF.Game.Vector(t.point)
  if not angle then
    f.tex:Hide(); f.here:Hide()
    f.dist:SetText("")
    return
  end
  local left = math.max(0, dist - (t.point.radius or 0))
  if left <= 12 then
    f.tex:Hide(); f.here:Show()
    f.dist:SetText((t.point.radius or 0) > 0 and "in the area" or "arrived")
  else
    f.here:Hide(); f.tex:Show()
    f.tex:SetRotation(angle)
    local secs = left / SF.Game.Speed()
    local eta = secs >= 60 and string.format("  %d min", math.floor(secs / 60 + 0.5)) or ""
    f.dist:SetText(SF.Num(left) .. " yd" .. eta)
  end
end

-- Pins ------------------------------------------------------------------------
local miniPins, worldPins = {}, {}

local function makePin(size, list)
  local b = CreateFrame("Button", nil, UIParent)
  b:SetSize(size, size)
  b.tex = b:CreateTexture(nil, "ARTWORK")
  b.tex:SetAllPoints()
  b.num = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
  b.num:SetPoint("CENTER", 0, 0)
  local font = b.num:GetFont()
  b.num:SetFont(font, size <= 14 and 8 or 10, "OUTLINE")
  b:SetScript("OnEnter", function(self)
    if not self.label then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(self.label)
    GameTooltip:AddLine("Stigfinnaren, step " .. (self.n or ""), C.muted[1], C.muted[2], C.muted[3])
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  list[#list + 1] = b
  return b
end

function M.ClearPins()
  local P = pinsLib()
  if not P then return end
  P:RemoveAllMinimapIcons(M)
  P:RemoveAllWorldMapIcons(M)
end

-- Route line on the minimap: small gold dots every few yards from you through
-- the next targets (same instance only). Minimap icons can't draw lines, so dots it is.
M.DOT_EVERY = 22     -- yards between dots
M.MAX_DOTS = 70
local dots = {}
local function makeDot()
  local d = CreateFrame("Frame", nil, UIParent)
  d:SetSize(4, 4)
  d.tex = d:CreateTexture(nil, "ARTWORK")
  d.tex:SetAllPoints()
  d.tex:SetTexture(SF.UI.MEDIA .. "dot")
  d.tex:SetVertexColor(1, 0.82, 0, 0.9)
  dots[#dots + 1] = d
  return d
end

-- world points along the route: start -> p1 -> p2 ... (leg = 1 for the way to the next stop)
function M.RoutePoints(start, points, every, max)
  local out, prev = {}, start
  for leg, p in ipairs(points) do
    if not (prev and p and p.wx and prev.inst == p.inst) then break end
    local dx, dy = p.wx - prev.wx, p.wy - prev.wy
    local len = math.sqrt(dx * dx + dy * dy)
    local n = math.floor(len / every)
    for k = 1, n do
      if #out >= max then return out end
      out[#out + 1] = { wx = prev.wx + dx * k / (n + 1), wy = prev.wy + dy * k / (n + 1), inst = p.inst, leg = leg }
    end
    prev = p
  end
  return out
end

function M.SetRoute(start, points)
  local P = pinsLib()
  if not (P and P.AddMinimapIconWorld) then return end
  if StigfinnarenDB.hidden or StigfinnarenDB.pins == false or not start then return end
  local pts = M.RoutePoints(start, points, M.DOT_EVERY, M.MAX_DOTS)
  for i, pt in ipairs(pts) do
    local d = dots[i] or makeDot()
    -- the way to the next stop is bright; the stops after it are fainter and smaller
    local first = pt.leg == 1
    d:SetSize(first and 5 or 3, first and 5 or 3)
    d.tex:SetVertexColor(1, 0.82, 0, first and 1 or 0.45)
    P:AddMinimapIconWorld(M, d, pt.inst, pt.wx, pt.wy, false)
  end
end

-- steps: list of { step, point, label }
function M.SetPins(items)
  local P = pinsLib()
  if not P then return end
  M.ClearPins()
  if StigfinnarenDB.hidden or StigfinnarenDB.pins == false then return end
  for i = 1, math.min(PINS, #items) do
    local it = items[i]
    local p = it.point
    if p and p.map and p.x and p.y then
      local mini = miniPins[i] or makePin(14, miniPins)
      local world = worldPins[i] or makePin(18, worldPins)
      for _, pin in ipairs({ mini, world }) do
        pin.tex:SetTexture(DOT[it.step.kind] or DOT_OTHER)
        pin.num:SetText(i)
        pin.label, pin.n = it.label, i
        pin:SetAlpha(i == 1 and 1 or 0.85)
      end
      P:AddMinimapIconMap(M, mini, p.map, p.x / 100, p.y / 100, false, i == 1)
      P:AddWorldMapIconMap(M, world, p.map, p.x / 100, p.y / 100, HBD_PINS_WORLDMAP_SHOW_PARENT)
    end
  end
end

return M
