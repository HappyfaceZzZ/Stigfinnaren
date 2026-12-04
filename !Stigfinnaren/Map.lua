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

-- Dead: the arrow points at your corpse instead of the step, until you're alive again.
M.CORPSE_LABEL = "Your corpse"
local corpseCheck = 0
local function corpseTarget()
  local p = SF.Game.Corpse and SF.Game.Corpse()
  M.corpse = p and { point = p, label = M.CORPSE_LABEL, corpse = true } or nil
  return M.corpse
end
-- "Go" on a suggestion: the arrow shows the way there instead, until you arrive or press it again
function M.SetGoal(id, point, label)
  M.goal = (id and point) and { id = id, point = point, label = label, goal = true } or nil
  M.Refresh()
end
function M.Current() return M.corpse or M.goal or M.target end

function M.Refresh()
  local f = M.arrow
  if not f then return end
  corpseTarget()
  local t = M.Current()
  local show = t and not StigfinnarenDB.hidden and StigfinnarenDB.arrow ~= false and not SF.Game.InInstance()
  f:SetShown(show and true or false)
  if show then f.name:SetText(t.label) end
end
for _, ev in ipairs({ "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "ZONE_CHANGED_NEW_AREA" }) do
  SF.On(ev, function() M.Refresh() end)
end

function M.UpdateArrow()
  -- the corpse position only changes when you die again: look it up now and then
  local now = GetTime and GetTime() or 0
  if now - corpseCheck > 1 then
    corpseCheck = now
    local was = M.corpse ~= nil
    if (corpseTarget() ~= nil) ~= was then M.Refresh() end
  end
  local f, t = M.arrow, M.Current()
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
  if t.goal and left <= 12 then
    -- arrived at the suggestion: back to the route
    M.goal = nil
    M.Refresh()
    if M.onGoalReached then M.onGoalReached(t.id) end
    return
  end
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
    if self.unlocked then
      local c = self.color or C.muted
      GameTooltip:AddLine("Opens when you hand in the Now step", c[1], c[2], c[3])
    end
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

-- Route line on the minimap and the world map: small gold dots from you through the
-- next stops (same instance only). Map icons can't draw lines, so dots it is.
M.DOT_EVERY = 22     -- yards between dots on the minimap
M.MAX_DOTS = 70
M.WORLD_EVERY = 45   -- the world map shows more ground: fewer dots
M.MAX_WORLD_DOTS = 140
M.CLEAR_START = 25   -- no dots right around you...
M.CLEAR_STOP = 15    -- ...or on top of a stop's pin
local dots, worldDots = {}, {}
local function makeDot(list, size)
  local d = CreateFrame("Frame", nil, UIParent)
  d:SetSize(size or 4, size or 4)
  d.tex = d:CreateTexture(nil, "ARTWORK")
  d.tex:SetAllPoints()
  d.tex:SetTexture(SF.UI.MEDIA .. "dot")
  d.tex:SetVertexColor(1, 0.82, 0, 0.9)
  list[#list + 1] = d
  return d
end

-- world points along the route: start -> p1 -> p2 ... (leg = 1 for the way to the next stop),
-- evenly spaced along the whole line (a trail's many short bits don't bunch the dots up).
-- No dots within CLEAR_START of you or CLEAR_STOP of a stop, so pins and your arrow stay clear;
-- points marked via (a zone crossing, a trail's bend) are no pins: the dots run through them.
function M.RoutePoints(start, points, every, max)
  local out, prev, nextAt = {}, start, every
  local lastStop = start
  for i, p in ipairs(points) do
    if not (prev and p and p.wx and prev.inst == p.inst) then break end
    local leg = p.leg or i
    local nextStop = p
    if p.via then
      for j = i + 1, #points do
        local q = points[j]
        if not q or not q.wx or q.inst ~= p.inst then break end
        if not q.via then nextStop = q break end
      end
    end
    local dx, dy = p.wx - prev.wx, p.wy - prev.wy
    local len = math.sqrt(dx * dx + dy * dy)
    while nextAt <= len do
      if #out >= max then return out end
      local f = nextAt / len
      local x, y = prev.wx + dx * f, prev.wy + dy * f
      local clear = (lastStop == start) and M.CLEAR_START or M.CLEAR_STOP
      local nearLast = math.sqrt((x - lastStop.wx) ^ 2 + (y - lastStop.wy) ^ 2) < clear
      local nearNext = not nextStop.via and math.sqrt((x - nextStop.wx) ^ 2 + (y - nextStop.wy) ^ 2) < M.CLEAR_STOP
      if not nearLast and not nearNext then
        out[#out + 1] = { wx = x, wy = y, inst = p.inst, leg = leg }
      end
      nextAt = nextAt + every
    end
    nextAt = nextAt - len
    if not p.via then lastStop = p end
    prev = p
  end
  return out
end

-- Zone crossings, learned from where you walk from one zone into the next (the game has no
-- road data). db[fromMap][toMap] = list of { wx, wy, inst, n }; both directions are stored.
M.CROSS_MERGE = 150   -- yards: crossings this close are the same pass
M.CROSS_MAX = 4       -- passes kept per pair of zones
local function addCrossing(db, from, to, c)
  db[from] = db[from] or {}
  local list = db[from][to] or {}
  db[from][to] = list
  for _, e in ipairs(list) do
    if e.inst == c.inst then
      local dx, dy = e.wx - c.wx, e.wy - c.wy
      if math.sqrt(dx * dx + dy * dy) <= M.CROSS_MERGE then
        local n = math.min((e.n or 1), 20)
        e.wx, e.wy, e.n = (e.wx * n + c.wx) / (n + 1), (e.wy * n + c.wy) / (n + 1), (e.n or 1) + 1
        return
      end
    end
  end
  if #list >= M.CROSS_MAX then
    table.sort(list, function(x, y) return (x.n or 1) > (y.n or 1) end)
    table.remove(list)
  end
  list[#list + 1] = { wx = c.wx, wy = c.wy, inst = c.inst, n = 1 }
end
-- a = where you were (map fromMap), b = where you are now (map toMap), a moment later
function M.LearnCrossing(db, fromMap, toMap, a, b)
  if not (db and fromMap and toMap and fromMap ~= toMap and a and b and a.inst == b.inst) then return false end
  local dx, dy = a.wx - b.wx, a.wy - b.wy
  if math.sqrt(dx * dx + dy * dy) > 60 then return false end  -- a teleport, not a walk
  local c = { wx = (a.wx + b.wx) / 2, wy = (a.wy + b.wy) / 2, inst = a.inst }
  addCrossing(db, fromMap, toMap, c)
  addCrossing(db, toMap, fromMap, c)
  return true
end
-- the known crossing from a's zone to b's zone that makes the walk shortest
function M.Crossing(db, a, b)
  local list = db and a.map and b.map and db[a.map] and db[a.map][b.map]
  local best, bestD
  for _, c in ipairs(list or {}) do
    if c.inst == a.inst and c.inst == b.inst then
      local d = math.sqrt((a.wx - c.wx) ^ 2 + (a.wy - c.wy) ^ 2) + math.sqrt((c.wx - b.wx) ^ 2 + (c.wy - b.wy) ^ 2)
      if not bestD or d < bestD then best, bestD = c, d end
    end
  end
  return best
end
-- The line's points: stops, with the way between them put in when it's known - first a
-- trail you've walked (SF.Trails), else for a leg into another zone a zone crossing you've
-- walked through. With no way known into another zone, the line ends at the last stop before
-- it (no straight line over the mountains). Inside a zone an unknown way is a straight line.
function M.Path(start, stops, db, trails)
  local out, prev = {}, start
  local function via(a, b, leg, map)
    local way = trails and SF.Trails and SF.Trails.Path(trails, a, b)
    for _, w in ipairs(way or {}) do
      out[#out + 1] = { wx = w.wx, wy = w.wy, inst = w.inst, map = map, leg = leg, via = true }
    end
    return way ~= nil
  end
  for leg, p in ipairs(stops) do
    if prev and prev.wx and p.wx and prev.inst == p.inst and not via(prev, p, leg, p.map)
       and prev.map and p.map and prev.map ~= p.map then
      local c = M.Crossing(db, prev, p)
      if not c then break end
      local cp = { wx = c.wx, wy = c.wy, inst = c.inst, map = p.map }
      via(prev, cp, leg, p.map)
      out[#out + 1] = { wx = c.wx, wy = c.wy, inst = c.inst, map = p.map, leg = leg, via = true }
      via(cp, p, leg, p.map)
    elseif prev and prev.map and p.map and prev.map ~= p.map and not (prev.wx and p.wx and prev.inst == p.inst) then
      break
    end
    local q = {}
    for k, v in pairs(p) do q[k] = v end
    q.leg = leg
    out[#out + 1] = q
    prev = p
  end
  return out
end

-- The stops the line goes through: up to the first step without a place, and it ends at a
-- flight, hearthstone or boat (after that you aren't walking: no line across the continent).
M.LINE_ENDS = { fly = true, hearth = true, boat = true }
function M.LineStops(pins)
  local line = {}
  for _, pin in ipairs(pins) do
    if not pin.point then break end
    line[#line + 1] = pin.point
    local s = pin.step
    if s and (M.LINE_ENDS[s.kind] or (s.raw and s.raw:lower():find("boat", 1, true))) then break end
  end
  return line
end

function M.SetRoute(start, points)
  local P = pinsLib()
  if not (P and P.AddMinimapIconWorld) then return end
  if StigfinnarenDB.hidden or StigfinnarenDB.pins == false or not start then return end
  local pts = M.RoutePoints(start, points, M.DOT_EVERY, M.MAX_DOTS)
  for i, pt in ipairs(pts) do
    local d = dots[i] or makeDot(dots)
    -- the way to the next stop is bright; the stops after it are fainter and smaller
    local first = pt.leg == 1
    d:SetSize(first and 5 or 3, first and 5 or 3)
    d.tex:SetVertexColor(1, 0.82, 0, first and 1 or 0.45)
    P:AddMinimapIconWorld(M, d, pt.inst, pt.wx, pt.wy, false)
  end
  -- the same line on the world map (with the numbered pins it shows the order)
  if P.AddWorldMapIconWorld then
    local wpts = M.RoutePoints(start, points, M.WORLD_EVERY, M.MAX_WORLD_DOTS)
    M.worldDotCount = #wpts
    for i, pt in ipairs(wpts) do
      local d = worldDots[i] or makeDot(worldDots)
      local first = pt.leg == 1
      d:SetSize(first and 6 or 4, first and 6 or 4)
      d.tex:SetVertexColor(1, 0.82, 0, first and 1 or 0.55)
      P:AddWorldMapIconWorld(M, d, pt.inst, pt.wx, pt.wy, HBD_PINS_WORLDMAP_SHOW_CURRENT)
    end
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
        -- each quest has its own color, the same as its name in the window
        if it.color then
          pin.tex:SetTexture(DOT_OTHER)
          pin.tex:SetVertexColor(it.color[1], it.color[2], it.color[3])
        else
          pin.tex:SetTexture(DOT[it.step.kind] or DOT_OTHER)
          pin.tex:SetVertexColor(1, 1, 1)
        end
        pin.num:SetText(i)
        pin.label, pin.n = it.label, i
        pin.unlocked, pin.color = it.unlocked, it.color
        pin:SetAlpha(i == 1 and 1 or 0.85)
      end
      P:AddMinimapIconMap(M, mini, p.map, p.x / 100, p.y / 100, false, i == 1)
      P:AddWorldMapIconMap(M, world, p.map, p.x / 100, p.y / 100, HBD_PINS_WORLDMAP_SHOW_PARENT)
    end
  end
end

return M
