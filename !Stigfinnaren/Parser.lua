-- Parser: turns a Guidelime/TUG guide text into a guide table.
-- Pure Lua (no WoW API) so it can be tested outside the game.
local _, SF = ...
SF = SF or {}
local P = {}
SF.Parser = P

local function trim(s)
  s = s:gsub("^%s+", "")
  s = s:gsub("%s+$", "")
  return s
end

local function splitList(s)
  local out = {}
  for part in s:gmatch("[^,]+") do
    local v = trim(part):lower():gsub("%s+", "")
    if v ~= "" then out[#out + 1] = v end
  end
  return out
end

-- "20-22 Ruins of Lordaeron" -> 20, 22   |   "32 Gnomeregan" -> 32, 32
function P.Levels(name)
  local a, b = name:match("^%s*(%d+)%s*%-%s*(%d+)")
  if a then return tonumber(a), tonumber(b) end
  a = name:match("^%s*(%d+)")
  if a then return tonumber(a), tonumber(a) end
  return nil, nil
end

-- Words TUG puts in front of tags that we replace with our own wording.
local FILLER = {
  "^Accept:?", "^TurnIn:?", "^Turn in:?", "^Do:?", "^Fly to", "^Use your", "^Buy:?",
  "^Get the", "^Set your", "^Go to", "^Run to",
}

local function cleanPlain(s)
  s = trim((s:gsub("%s+", " ")))
  for _, f in ipairs(FILLER) do s = trim((s:gsub(f, ""))) end
  s = s:gsub("^[:%-%s]+", "")
  return trim(s)
end

-- Parse one line into a step (or nil for header-only / empty lines).
local function parseLine(line, guide)
  line = line:gsub("%-%-.*$", "")
  if trim(line) == "" then return nil end

  local step = { quests = {}, notes = {} }
  local plain, pos, anyTag = {}, 1, false

  while true do
    local s, e, content = line:find("%[(.-)%]", pos)
    if not s then
      plain[#plain + 1] = line:sub(pos)
      break
    end
    plain[#plain + 1] = line:sub(pos, s - 1)
    pos = e + 1
    anyTag = true

    local code, rest = content:match("^(%u+)(.*)$")
    rest = rest or ""
    if code == "GA" then
      guide.faction = trim(rest)
    elseif code == "N" then
      guide.name = guide.name or trim(rest)
    elseif code == "NX" then
      guide.next = trim(rest)
    elseif code == "D" then
      guide.description = trim(rest)
    elseif code == "QA" or code == "QC" or code == "QT" then
      local id = tonumber(rest:match("^%s*(%d+)"))
      if id then
        step.quests[#step.quests + 1] = {
          kind = code,
          id = id,
          objective = tonumber(rest:match("^%s*%d+,(%d+)")),
          name = rest:match("^%s*%d+[,%d]*%s+(.-)%s*$"),
        }
      end
    elseif code == "G" then
      local x, y, zone = rest:match("^%s*([%d%.]+)%s*,%s*([%d%.]+)%s*(.-)%s*$")
      if x then
        zone = (zone ~= "" and zone) or guide.lastZone
        guide.lastZone = zone
        step.loc = { x = tonumber(x), y = tonumber(y), zone = zone }
      end
    elseif code == "F" then
      step.fly = trim(rest)
      plain[#plain + 1] = ""
    elseif code == "H" then
      step.hearth = true
    elseif code == "S" then
      step.setHearth = true
    elseif code == "P" then
      step.flightPath = true
    elseif code == "A" then
      step.applies = splitList(rest)
    elseif code == "CI" then
      local id, count, name = rest:match("^%s*(%d+)%s*,?%s*(%d*)%s*(.-)%s*$")
      if id then
        step.item = { id = tonumber(id), count = tonumber(count) or 1, name = (name ~= "" and name) or nil }
      end
    elseif code == "XP" then
      step.xp = tonumber(rest:match("^%s*([%d%.]+)"))
    elseif code == "TAR" then
      local id = tonumber(rest:match("^%s*(%d+)"))
      if id then step.targets = step.targets or {}; step.targets[#step.targets + 1] = id end
    elseif code == "O" then
      step.optional = true
    elseif code == "OC" then
      step.optional = true
      step.withNext = true
    end
    -- other tags (SK, SP, T, V, R, L, C) are ignored for now
  end

  step.plain = cleanPlain(table.concat(plain, " "))

  if #step.quests > 0 then
    local has = {}
    for _, q in ipairs(step.quests) do has[q.kind] = true end
    step.kind = (has.QT and "turnin") or (has.QC and "do") or "accept"
  elseif step.xp then step.kind = "xp"
  elseif step.item then step.kind = "buy"
  elseif step.fly then step.kind = "fly"
  elseif step.hearth then step.kind = "hearth"
  elseif step.setHearth then step.kind = "sethearth"
  elseif step.flightPath then step.kind = "fp"
  elseif step.loc then step.kind = "goto"
  elseif step.plain ~= "" then step.kind = "text"
  else
    return nil -- header line ([N], [GA], [D] ...) or tags we don't use
  end

  -- a line that only had header tags + text is still a header
  if step.kind == "text" and anyTag and (guide.name and line:find("%[N")) then return nil end
  return step
end

function P.ParseGuide(text, order)
  local guide = { order = order or 0, steps = {} }
  local notes = {}

  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    line = line:gsub("\r", "")
    local step = parseLine(line, guide)
    if step then
      if step.kind == "text" then
        -- plain text lines become tips on the next real step
        notes[#notes + 1] = step.plain
      else
        step.notes = notes
        notes = {}
        step.index = #guide.steps + 1
        step.guide = guide
        guide.steps[#guide.steps + 1] = step
      end
    end
  end

  guide.name = guide.name or ("Guide " .. (order or 0))
  guide.minLevel, guide.maxLevel = P.Levels(guide.name)
  for _, step in ipairs(guide.steps) do
    step.key = guide.name .. ":" .. step.index
  end
  return guide
end

return P
