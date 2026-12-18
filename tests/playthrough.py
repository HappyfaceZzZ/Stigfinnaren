"""
Play-through bot: levels a character from 1 to 60 by following Stigfinnaren, with no WoW.

The real addon and the real TUG guide run on the fake WoW (tests/wow_mock.lua). The bot
builds a world from TUG itself: every zone TUG names becomes a map, quest givers, objectives
and hand-ins stand where TUG says. Then it plays: goes to Now, takes / does / hands in the
quest, flies, hearths, grinds when TUG says so, and now and then says Later -> Skip for now.

After every step it checks:
  - no Lua errors in chat
  - Now never gets stuck (the same step after the bot did it)
  - quests put off with Later come back (or are done)
  - how long a refresh takes

    python tests/playthrough.py               full run, 1 -> 60 (or as far as TUG goes)
    python tests/playthrough.py --quick       a few levels (the test suite runs this)
    python tests/playthrough.py --seed 7      other random choices
"""
import argparse
import os
import random
import re
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import run_tests as T  # noqa: E402
import questiedb_loader as QL  # noqa: E402

# Classic XP needed per level (1..59)
XP_MAX = [400, 900, 1400, 2100, 2800, 3600, 4500, 5400, 6500, 7600, 8800, 10100, 11400, 12900, 14400,
          16000, 17700, 19400, 21300, 23200, 25200, 27300, 29400, 31700, 34000, 36400, 38900, 41400,
          44300, 47400, 50800, 54500, 58600, 62800, 67100, 71600, 76100, 80800, 85700, 90700, 95800,
          101000, 106300, 111800, 117500, 123200, 129100, 135100, 141200, 147500, 153900, 160400,
          167100, 173900, 180800, 187900, 195000, 202300, 209800]

QUESTIEDB = os.path.join("_forever_", "Interface", "AddOns", "QuestieDB")
ZONE_ENUM = os.path.join("src", "corrections", "enum", "zones.lua")


def zone_table(qdb_dir):
    """Zone names and continents from QuestieDB's zone list: area id -> (name, continent)."""
    out, cont = {}, 0
    for line in open(os.path.join(qdb_dir, ZONE_ENUM), encoding="utf-8", errors="replace"):
        t = line.strip()
        if t.startswith("--"):
            low = t.lower()
            cont = 1 if "kalimdor:" in low else 0 if "eastern kingdoms:" in low else (
                9 if ("dungeon" in low or "raid" in low or "instance" in low or "battleground" in low) else cont)
            continue
        m = re.match(r"([A-Z0-9_]+)\s*=\s*(\d+)", t)
        if m:
            name = m.group(1).replace("_", " ").title().replace("'S ", "'s ")
            out[int(m.group(2))] = (name, cont)
    return out


# The world: each zone is a square of ZONE_YD yards, side by side on its continent. Quest
# givers, mobs and hand-ins come from the real QuestieDB (your WoW folder).
WORLD = r"""
local ZONE_YD = 3000
BOT = { offset = {}, perCont = {} }
local function place(id)
  local z = BOT.offset[id]
  if z then return z end
  local info = ZONEINFO[id]
  local cont = info and info.cont or 9
  local n = BOT.perCont[cont] or 0
  BOT.perCont[cont] = n + 1
  z = { id = id, name = info and info.name or ("Area " .. id), inst = cont,
        ox = (n % 10) * (ZONE_YD + 500), oy = math.floor(n / 10) * (ZONE_YD + 500) }
  BOT.offset[id] = z
  return z
end
BOT.place = place

C_Map.GetMapChildrenInfo = function(root)
  if root ~= 947 then return {} end
  local t = {}
  for id, info in pairs(ZONEINFO) do t[#t + 1] = { mapID = id, name = info.name, mapType = 3 } end
  return t
end
C_Map.GetBestMapForUnit = function() return PLAYER.map end
C_Map.GetMapInfo = function(id) return { name = place(id).name } end
C_Map.GetAreaInfo = function(area) return place(area).name end
local HBD = LibStub("HereBeDragons-2.0")
function HBD:GetWorldCoordinatesFromZone(x, y, map)
  if not map then return nil end
  local z = place(map)
  return z.ox + x * ZONE_YD, z.oy + y * ZONE_YD, z.inst
end
function HBD:GetZoneCoordinatesFromWorld(wx, wy, map)
  local z = place(map)
  return (wx - z.ox) / ZONE_YD, (wy - z.oy) / ZONE_YD
end
function HBD:GetPlayerWorldPosition()
  local z = place(PLAYER.map)
  return z.ox + PLAYER.x * ZONE_YD, z.oy + PLAYER.y * ZONE_YD, z.inst
end
BOT.ZONE_YD = ZONE_YD

-- Questie's zone module: an area is its own map here; dungeons are the instance areas
QuestieLoader = { ImportModule = function(self, name)
  if name == "ZoneDB" then
    return { GetUiMapIdByAreaId = function(_, area) return area end,
             IsDungeonZone = function(area) local i = ZONEINFO[area]; return i ~= nil and i.cont == 9 end }
  end
  if name == "QuestieDB" then
    return { IsDoable = function() return true end, IsDoableVerbose = function() return "Available" end }
  end
end }

-- quests: level and whether there is something to do (kill, loot, use) before the hand-in
function BotQuest(id)
  local Q = LibQuestieDB.Quest.Get
  local obj = Q(id, "objectives")
  local hasDo = false
  if type(obj) == "table" then
    for _, part in pairs(obj) do if type(part) == "table" and next(part) ~= nil then hasDo = true end end
  end
  return { name = Q(id, "name") or ("Quest " .. id), level = Q(id, "questLevel") or PLAYER.level, hasDo = hasDo }
end

-- the character: a level 1 human warrior in Northshire
PLAYER.level, PLAYER.xp, PLAYER.xpMax = 1, 0, XP_MAX[1]
PLAYER.race, PLAYER.class = "Human", "WARRIOR"
PLAYER.map, PLAYER.x, PLAYER.y = 12, 0.48, 0.42
COMPLETED, QUESTLOG = {}, {}
StigfinnarenDB = { setupDone = true }
"""

PLAY = r"""
local SF = ADDON_NS
BOTLOG = {}            -- what happened (for the report)
local function note(s) BOTLOG[#BOTLOG + 1] = s end

function BotLogIndex(id) for i, q in ipairs(QUESTLOG) do if q.id == id then return i end end end

function BotGo(point)
  local z = point and point.map and BOT.place(point.map)
  if not (z and point.wx and point.wy) then return 0 end
  local fromInst, oldMap = BOT.place(PLAYER.map).inst, PLAYER.map
  local px, py = HBD_POS()
  local tx, ty = point.wx, point.wy
  PLAYER.map = point.map
  PLAYER.x = (tx - z.ox) / BOT.ZONE_YD
  PLAYER.y = (ty - z.oy) / BOT.ZONE_YD
  local sameZone = oldMap == point.map
  local d = math.sqrt((tx - px) ^ 2 + (ty - py) ^ 2)
  if not sameZone or fromInst ~= z.inst then
    -- another zone: the world map here has no real distances between zones, so a trip
    -- there costs a fixed time (a run plus a flight, on average)
    ZONE_CHANGES = (ZONE_CHANGES or 0) + 1; d = 0
    NOW = NOW + ZONE_SECS
  end
  NOW = NOW + d / 7
  return d
end
function HBD_POS()
  local z = BOT.place(PLAYER.map)
  return z.ox + PLAYER.x * BOT.ZONE_YD, z.oy + PLAYER.y * BOT.ZONE_YD
end

function BotGainXP(n)
  if PLAYER.level >= 60 then return end
  PLAYER.xp = PLAYER.xp + math.floor(n)
  while PLAYER.level < 60 and PLAYER.xp >= PLAYER.xpMax do
    PLAYER.xp = PLAYER.xp - PLAYER.xpMax
    PLAYER.level = PLAYER.level + 1
    PLAYER.xpMax = XP_MAX[PLAYER.level] or PLAYER.xpMax
    FireEvent("PLAYER_LEVEL_UP", PLAYER.level)
  end
  if PLAYER.level >= 60 then PLAYER.xp = 0 end
  FireEvent("PLAYER_XP_UPDATE", "player")
end

-- the quest's real XP (QuestieDB's QuestXP table), with the classic low-level cut
function BotQuestXP(id, level)
  local xdb = LibQuestieDB.Support and LibQuestieDB.Support.Get("QuestXP")
  local row = xdb and xdb.db and xdb.db[id]
  local ql, xp = level, nil
  if row then ql, xp = row[1], row[2] end
  xp = xp or SF.XP.BaseQuestXP(ql)
  return math.floor(xp * SF.XP.LowLevelFactor(ql, PLAYER.level))
end

function BotAccept(id)
  if COMPLETED[id] or BotLogIndex(id) then return end
  -- the real game: 20 quests at most
  if #QUESTLOG >= 20 then
    LOGFULL_N = (LOGFULL_N or 0) + 1
    if not LOGFULL_SHOWN then
      LOGFULL_SHOWN = true
      note("log full (20) at level " .. PLAYER.level .. ", could not take quest " .. id .. ":\n" .. BotLogReport())
    end
    return
  end
  local b = BotQuest(id)
  local q = { title = b.name or ("Quest " .. id), level = b.level, id = id,
              xp = BotQuestXP(id, b.level), objectives = {} }
  if b.hasDo then
    q.objectives = { { (b.name or "Mob") .. " slain: 0/8", "monster", false } }
  else
    q.complete = true
  end
  QUESTLOG[#QUESTLOG + 1] = q
  FireEvent("QUEST_ACCEPTED", #QUESTLOG, id)
  FireEvent("QUEST_LOG_UPDATE")
end
function BotDo(id)
  local i = BotLogIndex(id)
  if not i then return end
  local q = QUESTLOG[i]
  if not q.complete then
    for _, o in ipairs(q.objectives) do o[1] = o[1]:gsub("0/8", "8/8"); o[3] = true end
    q.complete = true
    -- the kills give XP too
    BotGainXP(8 * SF.XP.MobXP(q.level, PLAYER.level))
  end
  FireEvent("QUEST_LOG_UPDATE")
end
function BotTurnIn(id)
  local i = BotLogIndex(id)
  if not i then return end
  local q = table.remove(QUESTLOG, i)
  COMPLETED[id] = true
  local xp = BotQuestXP(id, q.level)
  FireEvent("QUEST_TURNED_IN", id, xp, 0)
  FireEvent("QUEST_REMOVED", id)
  FireEvent("QUEST_LOG_UPDATE")
  BotGainXP(xp)
end

-- why each quest in the log has no step on the route: its steps' status and reason
function BotLogReport()
  local out = {}
  for _, lq in ipairs(QUESTLOG) do
    local seen = {}
    for _, gd in ipairs(SF.sync and SF.sync.guides or {}) do
      for _, st in ipairs(gd.steps) do
        for _, q in ipairs(st.quests or {}) do
          if q.id == lq.id then
            seen[#seen + 1] = q.kind .. ":" .. tostring(st.status) .. (q.reason and ("/" .. q.reason) or (st.reason and ("/" .. st.reason) or "")) .. "@" .. gd.name:sub(1, 18)
          end
        end
      end
    end
    local own
    for _, st in ipairs(SF.AddedSteps and SF.AddedSteps() or {}) do
      if st.quests[1].id == lq.id then own = (own and own .. "," or "") .. st.kind end
    end
    local held = (StigfinnarenChar.later[lq.id] and " later" or "") .. ((StigfinnarenChar.postpone or {})[lq.id] and " postponed" or "")
    out[#out + 1] = string.format("%s (lvl %s, %s): %s%s%s", lq.title, tostring(lq.level), lq.complete and "complete" or "not done",
      #seen > 0 and table.concat(seen, " ") or "in no selected TUG part", own and (" own:" .. own) or "", held)
  end
  return table.concat(out, "\n")
end
-- skipped quests by reason
function BotSkipReport()
  local n = {}
  for _, s in ipairs(SF.result and SF.result.skipped or SF.sync and SF.sync.skipped or {}) do
    local r = s.reason or "?"
    n[r] = (n[r] or 0) + 1
  end
  local out = {}
  for r, c in pairs(n) do out[#out + 1] = c .. "x " .. r end
  table.sort(out)
  return table.concat(out, "\n")
end

-- one move: do whatever Now says. Returns a short text of what was done.
function BotStep(rng)
  local r = SF.result
  -- "Run <dungeon>?": the bot says yes to about half of them, like a player who finds a group
  for _, c in ipairs(SF.UI.extra and SF.UI.extra.suggestions or {}) do
    if c.id == "dungeonrun" then
      local yes = rng < DUNGEON_YES
      DUNGEON_ANSWERS[#DUNGEON_ANSWERS + 1] = (yes and "yes: " or "no: ") .. tostring(c.title)
      SF.UI.onAnswer("dungeonrun", yes)
      r = SF.result
      break
    end
  end
  local s = r and r.current
  if not s then return "none" end
  local inf = SF.UI.extra and SF.UI.extra.info and SF.UI.extra.info[s]
  local point = inf and inf.point
  local walked = 0
  if point and point.map then walked = BotGo(point) else NOPOINT[#NOPOINT + 1] = SF.Sync.Label(s, SF.Game) end
  local did = s.kind
  -- now and then: Later -> Skip for now on a quest you'd take
  if s.kind == "accept" and rng < LATER_RATE and SF.UI.card.later:IsShown() then
    SF.UI.card.later:GetScript("OnClick")(SF.UI.card.later)
    if SF.UI.secAsk:IsShown() then
      local ids = {}
      for _, q in ipairs(s.todoQuests or {}) do ids[#ids + 1] = q.id end
      SF.UI.laterAsk.skip:GetScript("OnClick")(SF.UI.laterAsk.skip)
      for _, id in ipairs(ids) do POSTPONED[id] = POSTPONED[id] or { at = STEPS_DONE } end
      return "later", walked
    end
  end
  if s.kind == "accept" or s.kind == "do" or s.kind == "turnin" then
    for _, q in ipairs(s.todoQuests or s.quests or {}) do
      if q.kind == "QA" then BotAccept(q.id)
      elseif q.kind == "QC" then BotDo(q.id)
      elseif q.kind == "QT" then
        if not BotLogIndex(q.id) then BotAccept(q.id) ; note("hand-in without the quest in the log: " .. q.id) end
        BotDo(q.id); BotTurnIn(q.id)
      end
    end
  elseif s.kind == "xp" and s.xp then
    if s.endGrind then GRIND_END = (GRIND_END or 0) + 1 end
    local target = tonumber(s.xp) or 0
    local guard = 0
    while PLAYER.level + PLAYER.xp / PLAYER.xpMax < target and PLAYER.level < 60 and guard < 200 do
      BotGainXP(math.max(50, PLAYER.xpMax / 10)); guard = guard + 1
    end
    NOW = NOW + 60 * guard
  end
  -- steps you check off yourself (fly, hearth, a note): Done
  if SF.UI.card.done:IsShown() then SF.UI.card.done:GetScript("OnClick")(SF.UI.card.done); did = did .. "+done" end
  return did, walked
end
"""


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--wow", default=T.DEFAULT_WOW)
    ap.add_argument("--quick", action="store_true", help="a few levels only")
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--max-moves", type=int, default=6000)
    ap.add_argument("--to-level", type=int, default=60)
    ap.add_argument("--zone-secs", type=int, default=180, help="time one trip to another zone costs")
    ap.add_argument("--trace", default="", help="print every Now step between two levels, e.g. 30-37")
    ap.add_argument("--zone", action="store_true", help="Zone mode instead of TUG mode")
    ap.add_argument("--old-handins-now", action="store_true",
                    help="compare: far hand-ins from old parts don't wait for the route")
    args = ap.parse_args()
    to_level = 6 if args.quick else args.to_level
    rng = random.Random(args.seed)

    tug = T.tug_files(args.wow, "Alliance")
    print("Play-through: %d TUG files, seed %d, to level %d" % (len(tug), args.seed, to_level))
    qdb_dir = os.path.join(args.wow, QUESTIEDB)
    if not os.path.isdir(qdb_dir):
        print("QuestieDB not found in " + qdb_dir + " - the bot needs it for quest givers and mobs")
        return 2
    lua = T.make_player(tug, "XP_MAX = {" + ",".join(map(str, XP_MAX)) + "}")
    lua.execute("SF = ADDON_NS; LibQuestieDB = nil")
    QL.load(lua, qdb_dir, T.read)
    zones = zone_table(qdb_dir)
    lua.execute("ZONEINFO = {}")
    zi = lua.globals().ZONEINFO
    mk = lua.eval("function(n, c) return { name = n, cont = c } end")
    for k, (n, c) in zones.items():
        zi[k] = mk(n, c)
    lua.execute(WORLD)
    g = lua.globals()
    print("World: %d zones from QuestieDB, %d quests" % (len(zones), lua.eval("#LibQuestieDB.Quest.GetAllIds()")))
    lua.execute("ZONE_SECS = %d" % args.zone_secs)
    if args.old_handins_now:
        lua.execute("""
          local defer = SF.Router.Defer
          SF.Router.Defer = function(queue, extras, ...)
            for _, s in ipairs(queue) do s.oldPart = nil end
            return defer(queue, extras, ...)
          end
        """)
    lua.execute("DUNGEON_YES = 0.5; DUNGEON_ANSWERS = {}; LATER_RATE = 0.04; POSTPONED = {}; STEPS_DONE = 0; NOPOINT = {}")
    lua.execute(PLAY)
    lua.execute("FireEvent('PLAYER_LOGIN'); RunTimers()")
    if args.zone:
        lua.execute("StigfinnarenDB.zoneMode = true")
    lua.execute("SF.Refresh(); RunTimers()")

    trace = [int(x) for x in args.trace.split("-")] if args.trace else None
    errors, stuck, times = {}, [], []
    same_key, same_n = None, 0
    walked_total = 0.0
    level_at = {}
    later_back = later_done = 0
    moves = 0
    NOW0 = lua.eval("NOW")
    started = time.time()
    end_reason = "max moves"
    last_label = ""
    while moves < args.max_moves:
        moves += 1
        cur = lua.eval("SF.result and SF.result.current")
        if cur is None:
            end_reason = "no Now step left"
            break
        key = cur.key
        last_label = lua.eval("SF.Sync.Label(SF.result.current, SF.Game)")
        if key == same_key:
            same_n += 1
        else:
            same_key, same_n = key, 0
        if same_n == 3:
            stuck.append("lvl %d: %s [%s] (%s)" % (g.PLAYER.level, last_label, cur.kind, key))
        if same_n >= 3:
            # get past it the way a player would: Later -> its second choice, or Done
            lua.execute("""
              local s = SF.result.current
              if SF.UI.card.done:IsShown() then SF.UI.card.done:GetScript('OnClick')(SF.UI.card.done)
              elseif s.todoQuests and #s.todoQuests > 0 then SF.UI.onLater(s)
              else StigfinnarenChar.sticky[s.key] = true; SF.Refresh() end
            """)
        if trace and trace[0] <= g.PLAYER.level <= trace[1]:
            print("    [%d %d/%d %.2fh] %s" % (g.PLAYER.level, g.PLAYER.xp, g.PLAYER.xpMax,
                  (lua.eval("NOW") - NOW0) / 3600, last_label))
        did, walked = lua.eval("BotStep")(rng.random())
        walked_total += walked or 0
        lua.execute("STEPS_DONE = STEPS_DONE + 1")
        t0 = time.perf_counter()
        lua.execute("RunTickers(1); RunTimers(); SF.Refresh(); RunTimers()")
        times.append((time.perf_counter() - t0) * 1000)
        for m in list(g.PRINTED.values()):
            if "Error in" in m or "error" in m.lower() and "stack" in m.lower():
                errors[m] = errors.get(m, 0) + 1
        lua.execute("for k in pairs(PRINTED) do PRINTED[k] = nil end")
        lvl = g.PLAYER.level
        if lvl not in level_at:
            level_at[lvl] = moves
            print("  level %2d after %4d moves, %5.1f h played  (%.0fs)  Now: %s" % (
                lvl, moves, (lua.eval("NOW") - NOW0) / 3600, time.time() - started, last_label))
        if lvl >= to_level:
            end_reason = "reached level %d" % to_level
            break

    # quests put off with Later: back on the route, done, or still waiting (and why)
    waiting = lua.eval("""(function()
      local out = {}
      for id, p in pairs(POSTPONED) do
        local st = COMPLETED[id] and 'done' or (StigfinnarenChar.postpone[id] and 'waiting' or 'back')
        out[#out + 1] = st
      end
      return table.concat(out, ',')
    end)()""") or ""
    states = [w for w in waiting.split(",") if w]
    later_done = states.count("done")
    later_back = states.count("back")
    later_wait = states.count("waiting")

    log = [str(x) for x in lua.eval("BOTLOG").values()]
    times_sorted = sorted(times)
    p95 = times_sorted[int(len(times_sorted) * 0.95)] if times_sorted else 0
    print("\n==== Play-through report ====")
    print("End: %s after %d moves (%.0f s)" % (end_reason, moves, time.time() - started))
    print("Level %d (%d/%d xp), %d quests done, %d in log" % (
        g.PLAYER.level, g.PLAYER.xp, g.PLAYER.xpMax, len(list(g.COMPLETED.keys())), len(list(g.QUESTLOG.values()))))
    print("Played: %.1f h of game time (zone trip = %d s)" % ((lua.eval("NOW") - NOW0) / 3600, args.zone_secs))
    print("Walked ~%d yards inside zones, %s zone changes; last Now: %s" % (walked_total, lua.eval("ZONE_CHANGES") or 0, last_label))
    print("Refresh: avg %.1f ms, p95 %.1f ms, max %.1f ms" % (sum(times) / max(1, len(times)), p95, max(times or [0])))
    print("Later -> Skip for now: %d (done %d, back on the route %d, still waiting %d)" % (
        len(states), later_done, later_back, later_wait))
    nopoint = [str(x) for x in lua.eval("NOPOINT").values()]
    print("Now steps with no place on the map: %d of %d" % (len(nopoint), moves))
    for s_ in (nopoint if args.trace else nopoint[:8]):
        print("   " + s_)
    answers = [str(x) for x in lua.eval("DUNGEON_ANSWERS").values()]
    print("Dungeon runs asked: %d (%d yes)" % (len(answers), sum(1 for a_ in answers if a_.startswith("yes"))))
    for a_ in answers[:12]:
        print("   " + a_)
    grind_end = lua.eval("GRIND_END or 0")
    print("Grind steps after the guide ran out: %d" % grind_end)
    print("Stuck steps: %d" % len(stuck))
    for s in stuck[:40]:
        print("   " + s)
    print("Errors: %d" % len(errors))
    for m, n in list(errors.items())[:20]:
        print("   (%dx) %s" % (n, m[:300]))
    print("Quest log full (20), could not take a quest: %s times" % (lua.eval("LOGFULL_N") or 0))
    print("Skipped quests at the end, by reason:")
    for line_ in (lua.eval("BotSkipReport()") or "").split(chr(10)):
        if line_: print("   " + line_)
    print("Quests left in the log at the end:")
    for line_ in (lua.eval("BotLogReport()") or "").split(chr(10)):
        if line_: print("   " + line_)
    uniq = sorted(set(log))
    print("Notes: %d" % len(uniq))
    for s in uniq[:30]:
        print("   " + s)

    if end_reason == "no Now step left" or g.PLAYER.level < to_level:
        # where the XP to the target level could come from: skipped quests, by reason
        rep = lua.eval("""(function()
          local need = PLAYER.xpMax - PLAYER.xp
          for l = PLAYER.level + 1, %d - 1 do need = need + (XP_MAX[l] or 0) end
          local by, seen = {}, {}
          for _, gd in ipairs(SF.sync and SF.sync.guides or {}) do
            for _, st in ipairs(gd.steps) do
              for _, q in ipairs(st.quests) do
                if q.kind == "QA" and q.state == "skip" and not seen[q.id] and not COMPLETED[q.id] then
                  seen[q.id] = true
                  local r = (q.reason or "?"):gsub(":.*", "")
                  local x = BotQuestXP(q.id, PLAYER.level)
                  by[r] = by[r] or { n = 0, xp = 0 }
                  by[r].n = by[r].n + 1; by[r].xp = by[r].xp + x
                end
              end
            end
          end
          local keys = {}
          for k in pairs(by) do keys[#keys + 1] = k end
          table.sort(keys, function(a, b) return by[a].xp > by[b].xp end)
          local out = { "XP still needed to level %d: " .. need }
          for _, k in ipairs(keys) do
            out[#out + 1] = string.format("%%4d quests, %%7d xp (now): %%s", by[k].n, by[k].xp, k)
          end
          return table.concat(out, string.char(10))
        end)()""" % (to_level, to_level)) or ""
        print("XP in skipped quests, by reason (taken at your level now):")
        for line_ in rep.split(chr(10)):
            if line_: print("   " + line_)
    if end_reason == "no Now step left":
        # why the route ran dry: the last guide parts, steps by status and reason
        print("Last guide parts at the end (steps by status):")
        rep = lua.eval("""(function()
          local out, gs = {}, SF.sync and SF.sync.guides or {}
          for i = math.max(1, #gs - 2), #gs do
            local n, keys = {}, {}
            for _, st in ipairs(gs[i].steps) do
              local k = tostring(st.status) .. (st.reason and (" / " .. st.reason) or "")
              if not n[k] then n[k] = 0; keys[#keys + 1] = k end
              n[k] = n[k] + 1
            end
            local parts = {}
            for _, k in ipairs(keys) do parts[#parts + 1] = n[k] .. "x " .. k end
            out[#out + 1] = gs[i].name .. ": " .. table.concat(parts, "; ")
          end
          return table.concat(out, string.char(10))
        end)()""") or ""
        for line_ in rep.split(chr(10)):
            if line_: print("   " + line_)

    # passes when nothing broke: no errors, no step the bot couldn't get past, and the log
    # never blocked a quest. TUG running out of steps before the target level is reported,
    # not a failure (the rest is dungeons, elites and slow chains a solo bot says no to).
    full_n = lua.eval("LOGFULL_N") or 0
    ok = not errors and not stuck and full_n == 0 and (
        g.PLAYER.level >= to_level or end_reason == "no Now step left")
    print("\nPLAYTHROUGH " + ("OK" if ok else "FAILED"))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
