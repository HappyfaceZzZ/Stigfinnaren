-- Search: find any quest by name or id (Questie's database), to add it to your route.
-- The name list is built once, on the first search, from Questie's quest ids.
local _, SF = ...
local S = {}
SF.Search = S

S.LIMIT = 6         -- results shown
S.CHAIN_DEPTH = 6   -- quests before it that are added with it

local RACE_BIT = { human = 1, orc = 2, dwarf = 4, nightelf = 8, scourge = 16, tauren = 32, gnome = 64, troll = 128 }
local CLASS_BIT = { warrior = 1, paladin = 2, hunter = 4, rogue = 8, priest = 16, shaman = 64, mage = 128,
                    warlock = 256, druid = 1024 }

local function band(a, b)
  if bit and bit.band then return bit.band(a, b) end
  local r, p = 0, 1
  while a > 0 and b > 0 do
    if a % 2 == 1 and b % 2 == 1 then r = r + p end
    a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2
  end
  return r
end

-- can your race and class take it at all (other faction, other class: no)
function S.ForYou(id, player, Game)
  local rr = Game.Questie(id, "requiredRaces")
  local rb = player and RACE_BIT[player.race or ""]
  if type(rr) == "number" and rr > 0 and rb and band(rr, rb) == 0 then return false end
  local rc = Game.Questie(id, "requiredClasses")
  local cb = player and CLASS_BIT[player.class or ""]
  if type(rc) == "number" and rc > 0 and cb and band(rc, cb) == 0 then return false end
  return true
end

S.index = nil
function S.Build(Game)
  if S.index then return S.index end
  local ids = Game.AllQuestIds()
  if not ids then return nil end
  local out = {}
  for _, id in ipairs(ids) do
    local name = Game.Questie(id, "name")
    if type(name) == "string" and name ~= "" then out[#out + 1] = { id = id, name = name, low = name:lower() } end
  end
  S.index = out
  return out
end

-- Quests matching `text` (part of the name, or an id), best first: the name starting with it,
-- then the level closest to yours. o = { player, limit }
function S.Find(text, Game, o)
  o = o or {}
  local out = {}
  text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if text == "" then return out end
  local player = o.player
  local num = tonumber(text)
  if num then
    local name = Game.Questie(num, "name")
    if type(name) == "string" then out[1] = { id = num, name = name, level = Game.Questie(num, "questLevel") } end
    return out
  end
  local index = S.Build(Game)
  if not index then return out end
  local low = text:lower()
  local lvl = player and player.level or 0
  for _, e in ipairs(index) do
    local at = e.low:find(low, 1, true)
    if at and S.ForYou(e.id, player, Game) then
      local ql = Game.Questie(e.id, "questLevel")
      ql = type(ql) == "number" and ql > 0 and ql or nil
      out[#out + 1] = { id = e.id, name = e.name, level = ql,
                        score = (at == 1 and 0 or 1000) + (e.low == low and -500 or 0) + math.abs((ql or lvl) - lvl) }
    end
  end
  table.sort(out, function(a, b)
    if a.score ~= b.score then return a.score < b.score end
    return a.id < b.id
  end)
  local limit = o.limit or S.LIMIT
  while #out > limit do table.remove(out) end
  return out
end

-- The quest and the ones you have to do before it (not done, not in your log), first to last.
function S.Chain(id, Game)
  local out, seen = {}, {}
  local function visit(q, depth)
    if seen[q] or depth > S.CHAIN_DEPTH then return end
    seen[q] = true
    if depth > 0 and (Game.IsCompleted(q) or Game.LogQuest(q)) then return end
    local miss = Game.MissingPre(q)
    if miss then
      for _, p in ipairs(miss.all or {}) do visit(p, depth + 1) end
      if miss.any then
        -- one of them is enough: the one you already have, or else the first
        local pick
        for _, p in ipairs(miss.any) do if Game.LogQuest(p) then pick = p end end
        visit(pick or miss.any[1], depth + 1)
      end
    end
    out[#out + 1] = q
  end
  visit(id, 0)
  return out
end

-- the quests before this one that aren't done yet (the route takes this one after their hand-in)
function S.After(id, Game)
  local miss = Game.MissingPre(id)
  if not miss then return nil end
  local t = {}
  for _, p in ipairs(miss.all or {}) do t[#t + 1] = p end
  for _, p in ipairs(miss.any or {}) do t[#t + 1] = p end
  return #t > 0 and t or nil
end

return S
