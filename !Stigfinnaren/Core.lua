-- Core: namespace, events, utilities.
local ADDON, SF = ...
_G.Stigfinnaren = SF

SF.ADDON = ADDON
SF.raw = {}          -- guide texts captured from Guidelime.registerGuide
SF.guides = {}       -- parsed guides (Parser.lua)

local GetMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
SF.version = GetMeta and GetMeta(ADDON, "Version") or "?"

-- Colors used across the UI (r, g, b) - same palette as the mockup.
SF.color = {
  gold  = { 0.89, 0.71, 0.29 },
  text  = { 0.93, 0.89, 0.83 },
  muted = { 0.64, 0.60, 0.53 },
  good  = { 0.44, 0.77, 0.42 },
  info  = { 0.35, 0.66, 0.90 },
  xp    = { 0.61, 0.42, 0.94 },
  later = { 0.77, 0.55, 0.91 },
  unlock= { 0.36, 0.84, 0.86 },   -- a quest the Now step opens (card, Next list, map pins)
  warn  = { 0.91, 0.57, 0.23 },
  line  = { 0.23, 0.20, 0.17 },
  border= { 0.54, 0.43, 0.16 },
}

-- Key bindings (Bindings.xml): names shown in the game's Key Bindings window.
BINDING_HEADER_STIGFINNAREN = "Stigfinnaren"
BINDING_NAME_STIGFINNAREN_TOGGLE = "Show/hide the window"
BINDING_NAME_STIGFINNAREN_LATER = "Later on the current quest"
_G["BINDING_NAME_CLICK StigfinnarenItemButton:LeftButton"] = "Use the quest item"
_G["BINDING_NAME_CLICK StigfinnarenTargetButton:LeftButton"] = "Target the quest mob"

-- One color per quest, the same for its take, do and hand-in, in the window and on the map.
-- A quest keeps its color while it's on screen; a new quest gets a color none of the shown
-- quests has, the one unused the longest, so two quests next to each other never match.
SF.QUEST_COLORS = {
  { 0.40, 0.75, 1.00 },  -- sky
  { 0.45, 0.90, 0.45 },  -- green
  { 1.00, 0.62, 0.25 },  -- orange
  { 1.00, 0.50, 0.78 },  -- pink
  { 0.30, 0.90, 0.85 },  -- teal
  { 0.74, 0.58, 1.00 },  -- violet
  { 0.86, 0.92, 0.35 },  -- lime
  { 1.00, 0.42, 0.38 },  -- coral
}
local questColor, colorUsed, colorTick = {}, {}, 0
-- ids: the quests on screen, in route order
function SF.AssignQuestColors(ids)
  local n = #SF.QUEST_COLORS
  local taken, seen = {}, {}
  for _, id in ipairs(ids) do
    local c = questColor[id]
    if c and not taken[c] then taken[c] = id; seen[id] = true end
  end
  for _, id in ipairs(ids) do
    if not seen[id] then
      local best
      for c = 1, n do
        if not taken[c] and (not best or (colorUsed[c] or 0) < (colorUsed[best] or 0)) then best = c end
      end
      best = best or ((colorTick % n) + 1)
      questColor[id], taken[best], seen[id] = best, id, true
    end
  end
  for _, id in ipairs(ids) do
    colorTick = colorTick + 1
    colorUsed[questColor[id]] = colorTick
  end
end
function SF.QuestColor(id)
  local c = id and questColor[id]
  return c and SF.QUEST_COLORS[c] or nil
end
-- the quest a step is about (the first one it still has to do)
function SF.StepQuest(step)
  local qs = step and ((step.todoQuests and #step.todoQuests > 0) and step.todoQuests or step.quests)
  return qs and qs[1] and qs[1].id or nil
end

function SF.Hex(c) return string.format("ff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255) end
function SF.Colorize(text, c) return "|c" .. SF.Hex(c) .. text .. "|r" end

function SF.Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage(SF.Colorize("[Stigfinnaren]", SF.color.gold) .. " " .. msg)
end

-- Number with space as thousands separator (Swedish style): 21300 -> "21 300"
function SF.Num(n)
  n = math.floor((n or 0) + 0.5)
  local s = tostring(n)
  local out = s:reverse():gsub("(%d%d%d)", "%1 "):reverse()
  return (out:gsub("^ ", ""))
end

-- Event dispatcher -------------------------------------------------------
local frame = CreateFrame("Frame")
local handlers = {}

function SF.On(event, fn)
  if not handlers[event] then
    handlers[event] = {}
    frame:RegisterEvent(event)
  end
  table.insert(handlers[event], fn)
end

-- Errors are caught so one bad event can't break the rest. The first error per
-- event is always shown in chat (so a problem is never silent), the rest with /sf debug.
local reported = {}
frame:SetScript("OnEvent", function(_, event, ...)
  for _, fn in ipairs(handlers[event]) do
    local ok, err = pcall(fn, ...)
    if not ok and (SF.debug or not reported[event]) then
      reported[event] = true
      SF.Print("Error in " .. event .. ": " .. tostring(err))
    end
  end
end)

-- Same protection for code run from timers.
function SF.Try(where, fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok and (SF.debug or not reported[where]) then
    reported[where] = true
    SF.Print("Error in " .. where .. ": " .. tostring(err))
  end
  return ok
end

-- Run fn once after `delay` seconds, collapsing repeated calls (debounce).
local pending = {}
function SF.Debounce(key, delay, fn)
  if pending[key] then return end
  pending[key] = true
  C_Timer.After(delay, function()
    pending[key] = nil
    fn()
  end)
end
