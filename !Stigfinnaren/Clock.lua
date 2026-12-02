-- Clock: how long quests really take you.
-- Every second you are playing, the time goes to the quests of the step you are on
-- (split evenly when a step has several). When a quest is handed in, its total is
-- stored per account, so Speed can use real minutes instead of an estimate the
-- next time it meets that quest (on this or another character).
-- Pure Lua; Main calls Tick once a second and Finish on QUEST_TURNED_IN.
local _, SF = ...
SF = SF or {}
local CK = {}
SF.Clock = CK

CK.IDLE = 120      -- seconds without moving or progress before time stops counting
CK.MIN = 10        -- shorter totals are not a real measurement
CK.MAX = 3600      -- one quest never counts for more than an hour

-- clock: quest id -> seconds so far (per character, survives /reload)
-- active: false while afk, idle, dead or on a flight
function CK.Tick(clock, step, active, secs)
  if not (active and step) then return end
  local ids, n = {}, 0
  for _, q in ipairs((step.todoQuests and #step.todoQuests > 0) and step.todoQuests or step.quests or {}) do
    if not ids[q.id] then ids[q.id] = true; n = n + 1 end
  end
  if n == 0 then return end
  for id in pairs(ids) do clock[id] = (clock[id] or 0) + (secs or 1) / n end
end

-- times: quest id -> { secs, n } (per account)
function CK.Finish(clock, times, id)
  local s = clock[id]
  clock[id] = nil
  if not s or s < CK.MIN then return nil end
  s = math.min(s, CK.MAX)
  local t = times[id]
  if t then
    t.secs = t.secs * 0.6 + s * 0.4
    t.n = (t.n or 1) + 1
  else
    times[id] = { secs = s, n = 1 }
  end
  return s
end

function CK.Measured(times, id)
  local t = times and times[id]
  return t and t.secs or nil
end

function CK.Count(times)
  local n = 0
  for _ in pairs(times or {}) do n = n + 1 end
  return n
end

return CK
