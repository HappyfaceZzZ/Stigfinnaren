-- A small fake of the WoW API: enough to load the whole addon, log in,
-- and draw the window, so nil errors show up without starting the game.
-- Every frame/texture/fontstring is a "stub": unknown methods do nothing.

CALLS = {}          -- method name -> count (for checks)
FRAMES = {}         -- frames that listen to events
TIMERS = {}         -- pending C_Timer callbacks
TICKERS = {}
PRINTED = {}

REGIONS = {}        -- every frame/texture/fontstring, in creation order (for the renderer)

local function stub(kind, parent)
  local o = { _kind = kind, _parent = parent, _shown = true, _text = "", _scripts = {}, _events = {},
              _rot = false, _value = false, _tex = false, _points = {}, _children = {},
              _size = 12, _layer = "ARTWORK", _sub = 0, _min = 0, _max = 1, _id = #REGIONS + 1 }
  REGIONS[#REGIONS + 1] = o
  if parent and rawget(parent, "_children") then table.insert(parent._children, o) end
  return setmetatable(o, { __index = function(t, k)
    return function(self, ...)
      CALLS[k] = (CALLS[k] or 0) + 1
      return nil
    end
  end })
end

local Methods = {}
function Methods:CreateTexture(name, layer, _, sub)
  local t = NewRegion("Texture", self); t._layer = layer or "ARTWORK"; t._sub = sub or 0; return t
end
function Methods:CreateFontString(name, layer)
  local t = NewRegion("FontString", self); t._layer = layer or "OVERLAY"; return t
end
function Methods:GetFont() return "Fonts\\FRIZQT__.TTF", self._size or 12, "" end
function Methods:SetText(t) self._text = t and tostring(t) or "" end
function Methods:GetText() return self._text end
function PlainText(t) return ((t or ""):gsub("|H[^|]*|h(.-)|h", "%1"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
function Methods:GetStringWidth()
  local n = 0
  for _ in PlainText(self._text):gmatch("[^\128-\191]") do n = n + 1 end   -- UTF-8 characters
  return n * (self._size or 12) * 0.52
end
function Methods:SetWordWrap(v) self._wrap = v and true or false end
function Methods:SetMaxLines(n) self._maxLines = n end
function Methods:GetStringHeight()
  local line = math.floor((self._size or 12) * 1.2)
  if self._wrap and self._w and self._w > 0 then
    local lines = math.max(1, math.ceil(Methods.GetStringWidth(self) / self._w))
    if self._maxLines and self._maxLines > 0 then lines = math.min(lines, self._maxLines) end
    return line * lines
  end
  return line
end
function Methods:SetWidth(w) self._w = w end
function Methods:SetHeight(h) self._h = h end
function Methods:SetSize(w, h) self._w, self._h = w, h end
function Methods:Show() self._shown = true end
function Methods:Hide() self._shown = false end
function Methods:SetShown(v) self._shown = v and true or false end
function Methods:IsShown() return self._shown end
function Methods:IsVisible()
  local r = self
  while r do if not r._shown then return false end r = r._parent end
  return true
end
function Methods:IsMouseOver() return false end
function Methods:GetPoint()
  local p = self._points[1]
  if not p then return "TOPRIGHT", UIParent, "TOPRIGHT", -16, -220 end
  return p.point, p.rel or UIParent, p.relPoint, p.x, p.y
end
function Methods:SetScript(name, fn) self._scripts[name] = fn end
function Methods:HookScript(name, fn) self._scripts[name] = fn end
function Methods:GetScript(name) return self._scripts[name] end
function Methods:RegisterEvent(ev) self._events[ev] = true end
function Methods:SetFont(f, size, flags)
  if type(size) ~= "number" then error("SetFont needs a size") end
  self._size = size; self._fontFile = f; self._outline = flags
end
function Methods:SetTexture(t) self._tex = t end
function Methods:SetColorTexture(r, g, b, a) self._tex = "COLOR"; self._color = { r, g, b, a or 1 } end
function Methods:SetVertexColor(r, g, b, a) self._color = { r, g, b, a or 1 } end
function Methods:SetTextColor(r, g, b, a) self._color = { r, g, b, a or 1 } end
function Methods:SetTexCoord(...) self._coord = { ... } end
function Methods:SetJustifyH(j) self._justify = j end
function Methods:SetJustifyV(j) self._justifyV = j end
function Methods:SetAlpha(a) self._alpha = a end
function Methods:SetHorizTile(v) self._htile = v end
function Methods:SetVertTile(v) self._vtile = v end
function Methods:SetBackdrop(b) self._backdrop = b end
function Methods:SetBackdropColor(r, g, b, a) self._bg = { r, g, b, a or 1 } end
function Methods:SetBackdropBorderColor(r, g, b, a) self._border = { r, g, b, a or 1 } end
function Methods:SetStatusBarColor(r, g, b, a) self._barColor = { r, g, b, a or 1 } end
function Methods:SetStatusBarTexture(t) self._barTex = t end
function Methods:SetMinMaxValues(a, b) self._min, self._max = a, b end
function Methods:SetFrameLevel(l) self._level = l end
function Methods:SetFrameStrata(s) self._strata = s end
function Methods:GetFrameStrata() return self._strata or "MEDIUM" end
function Methods:GetFrameLevel() return self._level or 0 end
function Methods:GetParent() return self._parent end
function Methods:SetParent(p)
  local old = self._parent
  if old and old._children then
    for i, c in ipairs(old._children) do if c == self then table.remove(old._children, i) break end end
  end
  self._parent = p
  if p and p._children then table.insert(p._children, self) end
end
function Methods:SetRotation(a)
  if type(a) ~= "number" or a ~= a then error("SetRotation needs a number") end
  self._rot = a
end
function Methods:SetValue(v)
  if type(v) ~= "number" or v ~= v then error("SetValue needs a number, got " .. tostring(v)) end
  self._value = v
end

-- anchors ------------------------------------------------------------------
function Methods:ClearAllPoints() self._points = {} end
function Methods:SetPoint(point, a, b, c, d)
  local rel, relPoint, x, y
  if a == nil then rel, relPoint, x, y = nil, point, 0, 0
  elseif type(a) == "number" then rel, relPoint, x, y = nil, point, a, b or 0
  else
    rel = (type(a) == "string") and _G[a] or a
    if type(b) == "string" then relPoint, x, y = b, c or 0, d or 0
    else relPoint, x, y = point, b or 0, c or 0 end
  end
  for i = #self._points, 1, -1 do if self._points[i].point == point then table.remove(self._points, i) end end
  table.insert(self._points, { point = point, rel = rel, relPoint = relPoint, x = x, y = y })
end
function Methods:SetAllPoints(rel)
  self._points = {}
  self:SetPoint("TOPLEFT", rel or self._parent, "TOPLEFT", 0, 0)
  self:SetPoint("BOTTOMRIGHT", rel or self._parent, "BOTTOMRIGHT", 0, 0)
end

local H = { TOPLEFT = "L", LEFT = "L", BOTTOMLEFT = "L", TOPRIGHT = "R", RIGHT = "R", BOTTOMRIGHT = "R",
            TOP = "C", CENTER = "C", BOTTOM = "C" }
local V = { TOPLEFT = "T", TOP = "T", TOPRIGHT = "T", BOTTOMLEFT = "B", BOTTOM = "B", BOTTOMRIGHT = "B",
            LEFT = "C", CENTER = "C", RIGHT = "C" }

local function ownW(r)
  if r._w then return r._w end
  if r._kind == "FontString" then return Methods.GetStringWidth(r) end
end
local function ownH(r)
  if r._h then return r._h end
  if r._kind == "FontString" then return Methods.GetStringHeight(r) end
end

-- rectangle in UIParent coordinates (y grows upwards): left, right, bottom, top
local resolving = {}
function Rect(r)
  if r == UIParent then return 0, 1280, 0, 720 end
  if resolving[r] then return 0, 0, 0, 0 end
  resolving[r] = true
  local xs, ys = {}, {}
  for _, p in ipairs(r._points) do
    local rel = p.rel or r._parent or UIParent
    if type(rel) ~= "table" or (rel ~= UIParent and not rawget(rel, "_points")) then rel = UIParent end
    local l, rr, b, t = Rect(rel)
    local px = ({ L = l, R = rr, C = (l + rr) / 2 })[H[p.relPoint] or "C"] + (p.x or 0)
    local py = ({ T = t, B = b, C = (b + t) / 2 })[V[p.relPoint] or "C"] + (p.y or 0)
    xs[H[p.point] or "C"] = px
    ys[V[p.point] or "C"] = py
  end
  local w, h = ownW(r) or 0, ownH(r) or 0
  local left, right, bottom, top
  if xs.L and xs.R then left, right = xs.L, xs.R
  elseif xs.L then left = xs.L; right = left + w
  elseif xs.R then right = xs.R; left = right - w
  elseif xs.C then left = xs.C - w / 2; right = left + w
  else left, right = 0, w end
  if ys.T and ys.B then top, bottom = ys.T, ys.B
  elseif ys.T then top = ys.T; bottom = top - h
  elseif ys.B then bottom = ys.B; top = bottom + h
  elseif ys.C then bottom = ys.C - h / 2; top = bottom + h
  else bottom, top = 0, h end
  resolving[r] = nil
  return left, right, bottom, top
end
function Methods:GetWidth()
  if #self._points < 2 then return ownW(self) or 280 end
  local l, r = Rect(self); return r - l
end
function Methods:GetHeight()
  if #self._points < 2 then return ownH(self) or 20 end
  local _, _, b, t = Rect(self); return t - b
end

function NewRegion(kind, parent)
  local o = stub(kind, parent)
  local mt = getmetatable(o)
  local fallback = mt.__index
  mt.__index = function(t, k)
    if type(k) == "string" and k:sub(1, 1) == "_" then return nil end
    return Methods[k] or fallback(t, k)
  end
  return o
end

function CreateFrame(kind, name, parent, template)
  local f = NewRegion(kind or "Frame", parent or UIParent)
  FRAMES[#FRAMES + 1] = f
  if name then _G[name] = f end
  return f
end

UIParent = CreateFrame("Frame")
UIParent._w, UIParent._h = 1280, 720
MainMenuExpBar = CreateFrame("StatusBar", "MainMenuExpBar", UIParent)
MainMenuExpBar:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 128, 0)
MainMenuExpBar:SetSize(1024, 13)
MainMenuExpBar:SetStatusBarColor(0.58, 0.0, 0.55)

-- Flat list of what is visible on screen, for tests/render_ui.py.
function DumpUI()
  local out = {}
  local function colorOf(c) return c and { c[1], c[2], c[3], c[4] or 1 } or nil end
  local function walk(r, depth, alpha)
    if not r._shown then return end
    if r ~= UIParent and #r._points == 0 then return end   -- never placed: not on screen (minimap pins, tooltip)
    local a = alpha * (r._alpha or 1)
    if r ~= UIParent then
      local l, rr, b, t = Rect(r)
      out[#out + 1] = {
        id = r._id, kind = r._kind, depth = depth, layer = r._layer, sub = r._sub,
        level = r._level or 0, strata = r._strata, parent = r._parent and r._parent._id or 0,
        l = l, r = rr, b = b, t = t, alpha = a, fixedw = r._w ~= nil,
        sides = (function()
          local s = ""
          for _, p in ipairs(r._points) do
            local pt = p.point
            s = s .. ((pt:find("LEFT") and "L") or (pt:find("RIGHT") and "R") or "C")
          end
          return s
        end)(),
        tex = r._tex or nil, color = colorOf(r._color), coord = r._coord,
        htile = r._htile, vtile = r._vtile,
        text = (r._kind == "FontString") and r._text or nil, size = r._size,
        justify = r._justify, rot = r._rot or nil, wrap = r._wrap or nil, maxLines = r._maxLines,
        bg = colorOf(r._bg), border = colorOf(r._border),
        bar = (r._kind == "StatusBar") and { min = r._min, max = r._max, value = r._value or 0,
               color = colorOf(r._barColor), tex = r._barTex } or nil,
      }
    end
    for _, c in ipairs(r._children) do walk(c, depth + 1, a) end
  end
  walk(UIParent, 0, 1)
  return out
end

GameTooltip = CreateFrame("GameTooltip")
function GameTooltip:SetOwner(o) self._lines = {}; self._owner = o end
function GameTooltip:AddLine(t) self._lines = self._lines or {}; self._lines[#self._lines + 1] = tostring(t) end
UIErrorsFrame = CreateFrame("Frame")
BackdropTemplateMixin = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) PRINTED[#PRINTED + 1] = msg end }

function FireEvent(ev, ...)
  for _, f in ipairs(FRAMES) do
    if f._events[ev] and f._scripts.OnEvent then f._scripts.OnEvent(f, ev, ...) end
  end
end

C_Timer = {
  After = function(d, fn) TIMERS[#TIMERS + 1] = fn end,
  NewTicker = function(d, fn)
    local t = { fn = fn, Cancel = function(self) self.cancelled = true end }
    TICKERS[#TICKERS + 1] = t
    return t
  end,
}
function RunTimers()
  local n = 0
  while #TIMERS > 0 and n < 500 do
    local fn = table.remove(TIMERS, 1)
    fn(); n = n + 1
  end
end
function RunTickers(times)
  for _ = 1, times or 1 do
    NOW = NOW + 1
    for _, t in ipairs(TICKERS) do if not t.cancelled then t.fn() end end
    RunTimers()
  end
end

-- player
PLAYER = { level = 21, xp = 3000, xpMax = 15000, race = "Human", class = "WARRIOR", x = 0.42, y = 0.65, facing = 1.0 }
function UnitLevel() return PLAYER.level end
function UnitXP() return PLAYER.xp end
function UnitXPMax() return PLAYER.xpMax end
function GetXPExhaustion() return 1200 end
function UnitRace() return PLAYER.race, PLAYER.race end
function UnitClass() return PLAYER.class, PLAYER.class end
function UnitFactionGroup() return "Alliance" end
NOW = 1000
function GetTime() return NOW end

-- party: PLAYER.name, PARTY = { names }, LEADER = name
PLAYER_NAME = "Rasmus"
PARTY = {}
LEADER = nil
UNKNOWNOBJECT = "Unknown"
function UnitName(unit)
  if unit == "player" then return PLAYER_NAME end
  local i = tonumber((unit or ""):match("^party(%d)$"))
  return i and PARTY[i] or nil
end
function IsInRaid() return false end
function IsInGroup() return #PARTY > 0 end
function UnitIsGroupLeader(unit) return LEADER ~= nil and UnitName(unit) == LEADER end
OUTBOX = {}
C_ChatInfo = {
  RegisterAddonMessagePrefix = function() return true end,
  SendAddonMessage = function(prefix, text, channel) OUTBOX[#OUTBOX + 1] = { prefix = prefix, text = text } end,
}
SHARED = {}
function QuestLogPushQuest() SHARED[#SHARED + 1] = selectedQuestLog() end
HEARTH_CD = 0
function GetItemCooldown(id) if HEARTH_CD > 0 then return NOW - 10, HEARTH_CD + 10, 1 end return 0, 0, 1 end
function GetPlayerFacing() return PLAYER.facing end
function GetUnitSpeed() return 7 end
function UnitOnTaxi() return false end
function IsInInstance() return false end
function InCombatLockdown() return false end
function GetItemCount() return 0 end
function GetItemInfo() return nil end

-- completed quests and the quest log
COMPLETED = {}
QUESTLOG = {}   -- { {title, level, id, objectives = {{text, type, done}}} }
function GetQuestsCompleted() local t = {}; for id in pairs(COMPLETED) do t[id] = true end; return t end
function GetNumQuestLogEntries() return #QUESTLOG, #QUESTLOG end
function GetQuestLogTitle(i)
  local q = QUESTLOG[i]
  if not q then return nil end
  return q.title, q.level, nil, false, false, q.complete and 1 or nil, nil, q.id
end
function GetNumQuestLeaderBoards(i) return #(QUESTLOG[i] and QUESTLOG[i].objectives or {}) end
function GetQuestLogLeaderBoard(k, i)
  local o = QUESTLOG[i].objectives[k]
  return o[1], o[2], o[3]
end
local selected = 0
function SelectQuestLogEntry(i) selected = i end
QuestLogFrame = CreateFrame("Frame"); QuestLogFrame:Hide()
WorldMapFrame = CreateFrame("Frame"); WorldMapFrame:Hide()
function WorldMapFrame:SetMapID(m) self._map = m end
function ToggleWorldMap() if WorldMapFrame:IsShown() then WorldMapFrame:Hide() else WorldMapFrame:Show() end end
function ShowUIPanel(f) f:Show() end
function QuestLog_SetSelection(i) selected = i end
function selectedQuestLog() return QUESTLOG[selected] and QUESTLOG[selected].id end
function GetQuestLogSelection() return selected end
function GetQuestLogRewardXP() local q = QUESTLOG[selected]; return q and q.xp or 0 end
function GetQuestGreenRange() return 7 end

-- maps: Elwynn = 1429, Westfall = 1436, Redridge = 1433, Duskwood = 1431
OPENED_MAP, SELECTED_QUEST = nil, nil
C_Map = {
  OpenWorldMap = function(m) OPENED_MAP = m end,
  GetAreaInfo = function(area) return area == 1581 and "Ruins of Lordaeron" or nil end,
  GetMapChildrenInfo = function(root)
    if root ~= 947 then return {} end
    return {
      { mapID = 1429, name = "Elwynn Forest", mapType = 3 },
      { mapID = 1436, name = "Westfall", mapType = 3 },
      { mapID = 1433, name = "Redridge Mountains", mapType = 3 },
      { mapID = 1431, name = "Duskwood", mapType = 3 },
      { mapID = 1453, name = "Stormwind City", mapType = 3 },
      { mapID = 1426, name = "Dun Morogh", mapType = 3 },
      { mapID = 1432, name = "Loch Modan", mapType = 3 },
      { mapID = 1439, name = "Darkshore", mapType = 3 },
      { mapID = 1437, name = "Wetlands", mapType = 3 },
    }
  end,
  GetBestMapForUnit = function() return 1433 end,
  GetPlayerMapPosition = function()
    return { GetXY = function() return PLAYER.x, PLAYER.y end }
  end,
  GetMapInfo = function(id) return { name = ({ [1433] = "Redridge Mountains" })[id] or "Zone" } end,
}

-- HereBeDragons: each map is a 1000x1000 yard square placed side by side.
local OFFSET = { [1429] = 0, [1436] = 1000, [1433] = 2000, [1431] = 3000, [1453] = 4000 }
local HBD = {}
function HBD:GetWorldCoordinatesFromZone(x, y, map)
  local off = OFFSET[map] or 5000
  return off + x * 1000, y * 1000, 0
end
function HBD:GetZoneCoordinatesFromWorld(wx, wy, map)
  local off = OFFSET[map] or 5000
  return (wx - off) / 1000, wy / 1000
end
function HBD:GetPlayerWorldPosition()
  return 2000 + PLAYER.x * 1000, PLAYER.y * 1000, 0
end
-- Same result as the real HereBeDragons: angle counterclockwise from north, like
-- GetPlayerFacing. The mock's world has +x east and +y SOUTH (zone coordinates),
-- the real one +x west and +y north.
function HBD:GetWorldVector(inst, ox, oy, dx, dy)
  local x, y = dx - ox, dy - oy
  local east, north = x, -y
  return (-math.atan2(east, north)) % (2 * math.pi), math.sqrt(x * x + y * y)
end
PINS = { mini = 0, world = 0, onMini = {} }   -- onMini: what the minimap shows, for the renderer
local Pins = {}
function Pins:AddMinimapIconMap(ref, icon, map, x, y, showInParent, floatOnEdge)
  assert(x >= 0 and x <= 1 and y >= 0 and y <= 1, "pin outside map")
  PINS.mini = PINS.mini + 1
  local wx, wy = HBD:GetWorldCoordinatesFromZone(x, y, map)
  table.insert(PINS.onMini, { icon = icon, wx = wx, wy = wy, edge = floatOnEdge and true or false })
end
function Pins:AddWorldMapIconMap() PINS.world = PINS.world + 1 end
PINS.dots = 0
function Pins:AddMinimapIconWorld(ref, icon, inst, wx, wy, floatOnEdge)
  assert(type(wx) == "number" and type(wy) == "number", "dot needs world coords")
  PINS.dots = PINS.dots + 1
  table.insert(PINS.onMini, { icon = icon, wx = wx, wy = wy, edge = floatOnEdge and true or false })
end
function Pins:RemoveAllMinimapIcons() PINS.mini = 0; PINS.dots = 0; PINS.onMini = {} end
PINS.worldDots = 0
function Pins:AddWorldMapIconWorld(ref, icon, inst, wx, wy) assert(type(wx) == 'number', 'world dot needs coords'); PINS.worldDots = PINS.worldDots + 1 end
HBD_PINS_WORLDMAP_SHOW_CURRENT = 1

-- minimap contents relative to the player (yards; +x east, +y north), for tests/render_ui.py
function DumpMinimap()
  local px, py = HBD:GetPlayerWorldPosition()
  local out = {}
  for _, p in ipairs(PINS.onMini) do
    local ic = p.icon
    out[#out + 1] = {
      dx = p.wx - px, dy = -(p.wy - py), edge = p.edge, alpha = ic._alpha or 1,
      w = ic._w or 8, tex = rawget(ic, "tex") and ic.tex._tex or nil,
      color = rawget(ic, "tex") and ic.tex._color or nil,
      num = rawget(ic, "num") and ic.num._text or nil,
    }
  end
  return out, PLAYER.facing
end
function Pins:RemoveAllWorldMapIcons() PINS.world = 0 end
HBD_PINS_WORLDMAP_SHOW_PARENT = 1

function LibStub(name, silent)
  if name == "HereBeDragons-2.0" then return HBD end
  if name == "HereBeDragons-Pins-2.0" then return Pins end
end

-- Questie: every quest starts at NPC id, ends at NPC id + 1000000, kill objective NPC id + 2000000.
-- All spawns are in Redridge (area 44 -> uiMap 1433). Quest 40500 is a warrior quest.
local function spot(id, salt) return { [44] = { { (id * 7 + salt) % 90 + 5, (id * 13 + salt) % 90 + 5 } } } end
QFIELDS = {}   -- tests override single Questie quest fields: QFIELDS[id] = { preQuestSingle = {...} }
LibQuestieDB = {
  Quest = {
    Get = function(id, field)
      if QFIELDS[id] and QFIELDS[id][field] ~= nil then return QFIELDS[id][field] end
      if field == "startedBy" then return { { id } } end
      if field == "finishedBy" then return { { id + 1000000 } } end
      if field == "objectives" then return { { { id + 2000000, "kill" } } } end
      if field == "questLevel" then return (id == 40500) and 20 or 21 end
      if field == "requiredLevel" then return (id == 40500) and 20 or 18 end
      if field == "requiredClasses" then return (id == 40500) and 1 or 0 end
      if field == "name" then return (id == 40500) and "Warrior Training" or nil end
      return nil
    end,
    GetAllIds = function() local t = {}; for i = 40000, 41000 do t[#t + 1] = i end; return t end,
  },
  -- 90001-90003: normal hostile mobs in packs (grind spots); 90004 elite; 90005 friendly
  Npc = {
    Get = function(id, field)
      if id >= 90001 and id <= 90005 then
        local cx, cy = ({ 20, 60, 50, 30, 40 })[id - 90000], ({ 20, 70, 50, 30, 40 })[id - 90000]
        if field == "spawns" then
          local t = {}
          for k = 0, 9 do t[#t + 1] = { cx + (k % 4) * 1.5, cy + math.floor(k / 4) * 1.5 } end
          return { [44] = t }
        end
        if field == "minLevel" then return ({ 20, 21, 12, 21, 21 })[id - 90000] end
        if field == "maxLevel" then return ({ 21, 22, 13, 22, 22 })[id - 90000] end
        if field == "rank" then return id == 90004 and 1 or 0 end
        if field == "npcFlags" then return 0 end
        if field == "friendlyToFaction" then return id == 90005 and "AH" or nil end
        if field == "name" then return ({ "Murloc Raider", "Blackrock Grunt", "Kobold", "Elite Ogre", "Guard" })[id - 90000] end
        return nil
      end
      if field == "spawns" then return spot(id, 0) end
      if field == "maxLevel" or field == "minLevel" then return 21 end
      if field == "npcFlags" then return 2 end
      if field == "name" then return ({ "Foreman Oslow", "Marshal Marris", "Magistrate Solomon", "Darcy Parker" })[id % 4 + 1] end
    end,
    GetAllIds = function() return { 90001, 90002, 90003, 90004, 90005, 12345 } end,
  },
  Object = { Get = function() return nil end },
  Item = { Get = function() return nil end },
}
QuestieLoader = { ImportModule = function(self, name)
  if name == "QuestieDB" then return { IsDoable = function(id) return not (NOT_DOABLE and NOT_DOABLE[id]) end,
    IsDoableVerbose = function(id) return (NOT_DOABLE and NOT_DOABLE[id]) and "Unavailable: follow-up done" or "Available" end } end
  if name == "ZoneDB" then return { GetUiMapIdByAreaId = function(_, area) return 1433 end,
                                    IsDungeonZone = function(area) return area == 1581 end } end
end }

-- Guidelime
GuidelimeDataChar = { mainFrameShowing = true }
Guidelime = { registerGuide = function() end, toggleMainFrame = function() GuidelimeDataChar.mainFrameShowing = false end }

SlashCmdList = {}
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
bit = nil

-- Speed / QoL APIs (Auto.lua, Buttons.lua, Clock) ----------------------------------
function Methods:SetAttribute(k, v) self._attr = self._attr or {}; self._attr[k] = v end
function Methods:GetAttribute(k) return self._attr and self._attr[k] end
ITEMS = {}            -- item id -> count in bags
ITEMINFO = {}         -- link or id -> { name, ilvl, equipLoc, sell }
USABLE = {}           -- item id -> spell name (has a "Use:" effect)
function GetItemCount(id) return ITEMS[id] or 0 end
function GetItemInfo(x)
  local i = ITEMINFO[x]
  if not i then return nil end
  return i.name, x, 2, i.ilvl, 1, "Armor", "Mail", 1, i.equipLoc or "", 134400, i.sell or 0
end
function GetItemSpell(id) return USABLE[id] end
function GetItemIcon() return 134400 end
SHIFT = false
function IsShiftKeyDown() return SHIFT end
function GetBindingKey() return nil end
function UnitIsAFK() return false end
SOUNDS = {}
function PlaySound(id) SOUNDS[#SOUNDS + 1] = id end
SOUNDKIT = { IG_QUEST_LIST_COMPLETE = 878 }
-- the quest frame: DIALOG = { id, title, completable, choices = { {name, usable, link} } }
DIALOG = {}
DID = {}              -- what the addon clicked: { 'accept', id } ...
function GetQuestID() return DIALOG.id or 0 end
function GetTitleText() return DIALOG.title or "" end
function AcceptQuest() DID[#DID + 1] = 'accept:' .. tostring(DIALOG.id) end
function IsQuestCompletable() return DIALOG.completable end
function CompleteQuest() DID[#DID + 1] = 'complete:' .. tostring(DIALOG.id) end
function GetNumQuestChoices() return #(DIALOG.choices or {}) end
function GetQuestItemInfo(kind, i) local c = DIALOG.choices[i]; return c.name, 134400, 1, 2, c.usable end
function GetQuestItemLink(kind, i) return DIALOG.choices[i].link end
function GetQuestReward(i) DID[#DID + 1] = 'reward:' .. tostring(i) end
function GetInventoryItemLink(unit, slot) return EQUIPPED and EQUIPPED[slot] end
GOSSIP = { active = {}, available = {} }
C_GossipInfo = {
  GetActiveQuests = function() return GOSSIP.active end,
  GetAvailableQuests = function() return GOSSIP.available end,
  SelectActiveQuest = function(id) DID[#DID + 1] = 'gossip-active:' .. id end,
  SelectAvailableQuest = function(id) DID[#DID + 1] = 'gossip-available:' .. id end,
}
TAXI = {}             -- { {name, type} }
function NumTaxiNodes() return #TAXI end
function TaxiNodeName(i) return TAXI[i][1] end
function TaxiNodeGetType(i) return TAXI[i][2] end
function TakeTaxiNode(i) DID[#DID + 1] = 'taxi:' .. TAXI[i][1] end
BAGS = { [0] = {} }   -- bag -> slot -> { quality, link, count, noValue }
BAGSIZE = 16
C_Container = {
  GetContainerNumSlots = function(bag) return BAGS[bag] and BAGSIZE or 0 end,
  GetContainerNumFreeSlots = function(bag)
    if not BAGS[bag] then return 0, 0 end
    local used = 0
    for _ in pairs(BAGS[bag]) do used = used + 1 end
    return BAGSIZE - used, 0
  end,
  GetContainerItemInfo = function(bag, slot)
    local i = BAGS[bag] and BAGS[bag][slot]
    if not i then return nil end
    return { quality = i[1], hyperlink = i[2], stackCount = i[3] or 1, hasNoValue = i[4] }
  end,
  UseContainerItem = function(bag, slot) DID[#DID + 1] = 'sell:' .. BAGS[bag][slot][2]; BAGS[bag][slot] = nil end,
  GetItemCooldown = function(id) if id == 6948 and HEARTH_CD > 0 then return NOW - 10, HEARTH_CD + 10, 1 end return 0, 0, 1 end,
}
REPAIR = 0
MONEY = 100000
function CanMerchantRepair() return true end
function GetRepairAllCost() return REPAIR, REPAIR > 0 end
function RepairAllItems() DID[#DID + 1] = 'repair:' .. REPAIR; REPAIR = 0 end
function GetMoney() return MONEY end

-- Options page and minimap icon -------------------------------------------------------
function Methods:SetChecked(v) self._checked = v and true or false end
function Methods:GetChecked() return self._checked end
function Methods:Click(button) local fn = self._scripts.OnClick; if fn then fn(self, button or "LeftButton") end end
Minimap = CreateFrame("Frame", "Minimap", UIParent)
CURSOR = { 0, 0 }
function GetCursorPosition() return CURSOR[1], CURSOR[2] end
function IsControlKeyDown() return CTRL or false end
-- edges in UIParent coordinates (bottom-left origin), scale
function Methods:GetLeft() local l = Rect(self); return l end
function Methods:GetTop() local _, _, _, t = Rect(self); return t end
function Methods:SetScale(s) self._scale = s end
function Methods:GetScale() return self._scale or 1 end
function Methods:GetEffectiveScale() return self._scale or 1 end
function EquipItemByName(item, slot) DID[#DID + 1] = 'equip:' .. tostring(item) .. ':' .. tostring(slot) end
SETTINGS = { categories = {}, opened = nil }
Settings = {
  RegisterCanvasLayoutCategory = function(frame, name)
    local c = { frame = frame, name = name, ID = name }
    function c:GetID() return self.ID end
    return c
  end,
  RegisterAddOnCategory = function(c) table.insert(SETTINGS.categories, c) end,
  OpenToCategory = function(id) SETTINGS.opened = id end,
}
-- LibDataBroker / LibDBIcon (set NO_DBI = true before loading to test the own button)
DBICON = { registered = {}, shown = {} }
local LDB = { NewDataObject = function(self, name, obj) obj.name = name; return obj end }
local DBI = {
  Register = function(self, name, obj, db) DBICON.registered[name] = obj; DBICON.db = db; DBICON.shown[name] = not db.hide end,
  Show = function(self, name) DBICON.shown[name] = true end,
  Hide = function(self, name) DBICON.shown[name] = false end,
}
local baseLibStub = LibStub
function LibStub(name, silent)
  if not NO_DBI and name == "LibDataBroker-1.1" then return LDB end
  if not NO_DBI and name == "LibDBIcon-1.0" then return DBI end
  return baseLibStub(name, silent)
end

-- Chores.lua: gray quests, flight paths, hearthstone, trainer, supplies, quest items, tracker
NFIELDS, IFIELDS = {}, {}   -- tests override Questie NPC / item fields
do
  local npcGet, itemGet = LibQuestieDB.Npc.Get, LibQuestieDB.Item.Get
  LibQuestieDB.Npc.Get = function(id, field)
    if NFIELDS[id] and NFIELDS[id][field] ~= nil then return NFIELDS[id][field] end
    return npcGet(id, field)
  end
  LibQuestieDB.Item.Get = function(id, field)
    if IFIELDS[id] and IFIELDS[id][field] ~= nil then return IFIELDS[id][field] end
    return itemGet(id, field)
  end
end
function SetAbandonQuest() end
function AbandonQuest()
  local id = selectedQuestLog()
  for i, q in ipairs(QUESTLOG) do if q.id == id then table.remove(QUESTLOG, i) break end end
  DID[#DID + 1] = 'abandon:' .. tostring(id)
end
BIND, NEWBIND = "Goldshire", nil
function GetBindLocation() return BIND end
function ConfirmBinder() DID[#DID + 1] = 'bind'; if NEWBIND then BIND = NEWBIND end end
C_GossipInfo.GetOptions = function() return GOSSIP.options or {} end
C_GossipInfo.SelectOption = function(id) DID[#DID + 1] = 'gossip-option:' .. id end
function GetTaxiMapID() return 1433 end
function TaxiNodePosition(i) return TAXI[i][3], TAXI[i][4] end
TRAINER = {}          -- { {name, category, cost} }
function IsTradeskillTrainer() return false end
function GetNumTrainerServices() return #TRAINER end
function GetTrainerServiceInfo(i) return TRAINER[i][1], "", TRAINER[i][2] end
function GetTrainerServiceCost(i) return TRAINER[i][3] end
MERCHANT = {}         -- { {link, name, price, lot, maxStack} }
function GetMerchantNumItems() return #MERCHANT end
function GetMerchantItemInfo(i) local m = MERCHANT[i]; return m[2], 134400, m[3], m[4], -1, true, true end
function GetMerchantItemLink(i) return MERCHANT[i][1] end
function GetMerchantItemMaxStack(i) return MERCHANT[i][5] end
function BuyMerchantItem(i, n) DID[#DID + 1] = 'buy:' .. i .. 'x' .. n; MONEY = MONEY - MERCHANT[i][3] * n / MERCHANT[i][4] end
INSTANT = {}          -- item id -> { classID, subClassID }
function GetItemInfoInstant(id)
  local t = INSTANT[id]
  if not t then return id, "Misc", "Junk", "", 134400, 15, 0 end
  return id, "x", "y", "", 134400, t[1], t[2]
end
POWER = 1             -- 0 = mana
function UnitPowerType() return POWER end
local itemInfo = C_Container.GetContainerItemInfo
C_Container.GetContainerItemInfo = function(bag, slot)
  local i = itemInfo(bag, slot)
  if i then
    local raw = BAGS[bag][slot]
    i.itemID = raw[5] or tonumber(tostring(raw[2]):match("item:(%d+)"))
  end
  return i
end
CURSOR = nil
C_Container.PickupContainerItem = function(bag, slot) CURSOR = { bag, slot } end
function ClearCursor() CURSOR = nil end
function DeleteCursorItem()
  local raw = CURSOR and BAGS[CURSOR[1]][CURSOR[2]]
  if raw then DID[#DID + 1] = 'delete:' .. tostring(raw[5]); BAGS[CURSOR[1]][CURSOR[2]] = nil end
  CURSOR = nil
end
WATCHED = {}          -- quest id -> true
function IsQuestWatched(i) return QUESTLOG[i] and WATCHED[QUESTLOG[i].id] or false end
function AddQuestWatch(i) WATCHED[QUESTLOG[i].id] = true end
function RemoveQuestWatch(i) WATCHED[QUESTLOG[i].id] = nil end

-- Partners.lua: which other addons are loaded
LOADED = {}
function IsAddOnLoaded(name) return LOADED[name] or false end

-- Insights.lua / Addons.lua: party state, resting, talents, popups
DEADUNITS, OFFLINE = {}, {}   -- unit name -> true
function UnitIsDeadOrGhost(unit) return DEADUNITS[UnitName(unit) or ""] or false end
function UnitIsConnected(unit) return not OFFLINE[UnitName(unit) or ""] end
RESTING = false
function IsResting() return RESTING end
TALENTPOINTS = 0
function UnitCharacterPoints() return TALENTPOINTS end
YES, NO = "Yes", "No"
StaticPopupDialogs = {}
POPUP = nil
function StaticPopup_Show(name, a, b, data) POPUP = { name = name, a = a, b = b, data = data } end
function AcceptPopup() local d = StaticPopupDialogs[POPUP.name]; d.OnAccept(nil, POPUP.data); POPUP = nil end
Settings.RegisterCanvasLayoutSubcategory = function(parent, frame, name)
  local c = { frame = frame, name = name, ID = parent.ID .. "/" .. name, parent = parent }
  function c:GetID() return self.ID end
  return c
end

-- Setup.lua: installed addons, enabled buttons, Esc-closable frames
INSTALLED = {}   -- folder -> true (installed but maybe not loaded); LOADED counts as installed
function GetAddOnInfo(name)
  if LOADED[name] or INSTALLED[name] then return name, name, "", true, nil end
  return nil, nil, nil, false, "MISSING"
end
function Methods:SetEnabled(v) self._enabled = v and true or false end
function Methods:IsEnabled() return self._enabled ~= false end
UISpecialFrames = {}
