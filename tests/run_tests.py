"""
Offline tests for Stigfinnaren - no WoW needed.

Runs the addon's own Lua (Parser.lua, Sync.lua) in Lua 5.1 (same as WoW) against
the real TUG guide files from your WoW folder, with a fake "game" for each scenario.

    python tests/run_tests.py
    python tests/run_tests.py --wow "D:/World of Warcraft"
"""
import argparse
import math
import os
import re
import sys

from lupa import lua51

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ADDON = os.path.join(ROOT, "!Stigfinnaren")
DEFAULT_WOW = r"C:\Program Files (x86)\World of Warcraft"

failures = []


def check(cond, msg):
    print(("  ok    " if cond else "  FAIL  ") + msg)
    if not cond:
        failures.append(msg)


def read(path):
    with open(path, encoding="utf-8", errors="replace") as f:
        return f.read()


def new_lua():
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute("SF = {}")
    return lua


def load_addon_file(lua, name):
    src = read(os.path.join(ADDON, name))
    fn = lua.eval("function(src, chunk) local f, err = loadstring(src, chunk); if not f then error(err) end; return f end")(src, "@" + name)
    fn("!Stigfinnaren", lua.globals().SF)


def tug_files(wow, faction):
    base = os.path.join(wow, "_forever_", "Interface", "AddOns", "GuideLime_TUGs_Forever")
    toc = read(os.path.join(base, "GuideLime_TUGs_Forever.toc"))
    files = []
    for line in toc.splitlines():
        line = line.strip()
        if line.startswith("TUGs\\" + faction + "\\") and line.endswith(".lua"):
            p = os.path.join(base, *line.split("\\"))
            if os.path.exists(p):
                files.append(p)
    return files


def capture_guides(lua, files):
    """Run the real TUG files with a fake Guidelime.registerGuide, like the addon does in game."""
    lua.execute("CAPTURED = {}; Guidelime = { registerGuide = function(t) CAPTURED[#CAPTURED+1] = t end }")
    for p in files:
        fn = lua.eval("function(src, name) local f, e = loadstring(src, name); if not f then error(e) end; return f end")(read(p), "@" + os.path.basename(p))
        fn()
    lua.execute("""
      GUIDES = {}
      for i, text in ipairs(CAPTURED) do
        local g = SF.Parser.ParseGuide(text, i)
        if g.minLevel then GUIDES[#GUIDES+1] = g end
      end
    """)
    return lua.globals().GUIDES


FAKE_GAME = r"""
function MakeGame(o)
  local G = {}
  local completed, log = o.completed or {}, o.log or {}
  function G.Player() return { level = o.level, xp = o.xp or 0, xpMax = o.xpMax or 1000, rested = 0,
                               race = o.race, class = o.class, faction = "Alliance" } end
  function G.IsCompleted(id) return completed[id] == true end
  function G.LogQuest(id) return log[id] end
  function G.QuestName(id, fallback) return fallback or ("Quest " .. id) end
  function G.QuestLevel(id) return (o.levels or {})[id] end
  function G.ExclusiveDone(id) return false end
  function G.IsGray(ql, pl) if not ql then return false end; return ql < pl - (5 + math.floor(pl / 10)) end
  function G.ItemCount(id) return 0 end
  function G.ItemName(id, f) return f or ("item " .. id) end
  return G
end

-- all quest ids that appear in guides with maxLevel <= n
function QuestsUpTo(guides, n)
  local t = {}
  for _, g in ipairs(guides) do
    if g.maxLevel <= n and (g.minLevel > 6 or g.name:lower():find("northshire") or g.name:lower():find("elwynn")) then
      for _, s in ipairs(g.steps) do for _, q in ipairs(s.quests) do t[q.id] = true end end
    end
  end
  return t
end

function GuideNamed(guides, pat)
  for _, g in ipairs(guides) do if g.name:find(pat, 1, true) then return g end end
end
"""


ROUTER_HELPERS = r"""
function P(x, y) return { wx = x, wy = y, inst = 0, radius = 0 } end
function Dist(a, b)
  if not (a and b) or a.inst ~= b.inst then return nil end
  return math.sqrt((a.wx - b.wx) ^ 2 + (a.wy - b.wy) ^ 2)
end
function S(key, kind, qs, x, y)
  local s = { key = key, kind = kind, quests = {}, todoQuests = {} }
  for _, q in ipairs(qs) do
    local e = { kind = q[1], id = q[2] }
    s.quests[#s.quests + 1] = e; s.todoQuests[#s.todoQuests + 1] = e
  end
  if x then s.pt = P(x, y) end
  return s
end
function Plan(queue, extras, start, prev, prevOrder)
  return SF.Router.Plan({ queue = queue, extras = extras, start = start, prevFirst = prev, prevOrder = prevOrder,
                          point = function(s) return s.pt end, dist = Dist })
end
function Keys(route)
  local t = {}
  for _, s in ipairs(route) do t[#t + 1] = s.key end
  return table.concat(t, ",")
end
function Yards(order, start)
  local sum, cur = 0, start
  for _, s in ipairs(order) do sum = sum + Dist(cur, s.pt); cur = s.pt end
  return sum
end
"""


def toc_files():
    toc = read(os.path.join(ADDON, "!Stigfinnaren.toc"))
    return [l.strip() for l in toc.splitlines() if l.strip().endswith(".lua")]


def make_player(tug, setup_lua=""):
    """A fake WoW client with the whole addon loaded (toc order) and TUG registered."""
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(read(os.path.join(ROOT, "tests", "wow_mock.lua")))
    lua.execute("ADDON_NS = {}")
    lua.execute(setup_lua)
    loader = lua.eval("function(src, chunk) local f, err = loadstring(src, chunk); if not f then error(err) end; f('!Stigfinnaren', ADDON_NS) end")
    for f in toc_files():
        loader(read(os.path.join(ADDON, f)), "@" + f)
    runner = lua.eval("function(src, name) local f, e = loadstring(src, name); if not f then error(e) end; f() end")
    for p in tug:
        runner(read(p), "@" + os.path.basename(p))
    return lua


LEVEL21 = """
      SF = ADDON_NS
      FireEvent('PLAYER_LOGIN')
      RunTimers()
      -- level 21 human: everything up to 20 done, plus Deadmines (except NOT_DONE)
      if PRE_DONE then PRE_DONE() end
      for _, gd in ipairs(SF.guides) do
        if gd.maxLevel <= 20 and (gd.minLevel > 6 or gd.name:lower():find('northshire') or gd.name:lower():find('elwynn')) then
          for _, s in ipairs(gd.steps) do for _, q in ipairs(s.quests) do
            if not (NOT_DONE and NOT_DONE[q.id]) then COMPLETED[q.id] = true end
          end end
        end
      end
      for _, id in ipairs({166, 214, 167, 168, 2040, 373}) do COMPLETED[id] = true end
      SF.Game.LoadCompleted()
"""


def smoke_test(tug):
    """Load the whole addon (toc order) on a fake WoW API, log in, and use it."""
    print("\n12) Whole addon on a fake WoW (login, window, route, arrow, /sf)")
    files = toc_files()
    check(all(os.path.exists(os.path.join(ADDON, f)) for f in files), "all %d files in the .toc exist" % len(files))
    lua = make_player(tug)
    g = lua.globals()
    check(len(g.ADDON_NS.raw) > 30, "TUG texts are captured when TUG registers them (%d)" % len(g.ADDON_NS.raw))

    lua.execute(LEVEL21 + """
      -- a quest in the log with a kill objective
      QUESTLOG = { { title = 'Underbelly Blues', level = 21, id = 40001, xp = 1650,
                     objectives = { { 'Blackrock Grunt slain: 3/10', 'monster', false } } } }
      SF.Refresh()
      RunTimers()
    """)
    errors = [m for m in g.PRINTED.values() if "Error in" in m]
    check(not errors, "no errors in chat" + ("" if not errors else ": " + errors[0]))
    ui = g.ADDON_NS.UI
    check(len(g.ADDON_NS.guides) > 30, "guides are parsed at login (%d)" % len(g.ADDON_NS.guides))
    check(ui.frame is not None and ui.frame._shown, "the window is shown")
    title = ui.card.title._text
    check(title not in ("", None, "All done!"), "the now card has a step: " + str(title))
    rows = sum(1 for r in ui.rows.values() if r._shown)
    check(rows > 0, "\"Next\" shows %d steps" % rows)
    check(ui.frame._h > 150, "the window gets a height (%d px)" % ui.frame._h)
    check(any("Synced with your character" in m for m in g.PRINTED.values()), "a summary in chat at login")
    check(g.GuidelimeDataChar.mainFrameShowing is False, "Guidelime's own window is hidden")

    lua.execute("""
      ARROW = SF.Map.arrow
      HAS_TARGET = SF.Map.target ~= nil
      if HAS_TARGET then SF.Map.UpdateArrow() end
      RunTickers(4)
      for _, c in ipairs(SF.UI.suggCards) do if c._shown and (c.title._text or ''):find('Warrior Training') then SUGG = c end end
      SUGG = SUGG or SF.UI.suggCards[1]
    """)
    check(g.HAS_TARGET and g.ARROW._shown and g.ARROW.tex._rot is not False,
          "the arrow points at the now step (%s, %s)" % (g.ARROW.name._text, g.ARROW.dist._text))
    # direction: the arrow turns counterclockwise (SetRotation) by bearing - facing
    dirs = lua.eval("""(function()
      local G, out = SF.Game, {}
      local px, py, inst = G.PlayerWorld()
      local function rel(dx, dy, facing)
        PLAYER.facing = facing
        local a = G.Vector({ wx = px + dx, wy = py + dy, inst = inst })
        return a
      end
      out.north = rel(0, -100, 0)                -- straight ahead
      out.west = rel(-100, 0, 0)                 -- facing north: to the left
      out.east = rel(100, 0, 0)                  -- to the right
      out.turned = rel(100, 0, -math.pi / 2)     -- facing east: straight ahead
      out.behind = rel(0, 100, 0)                -- south: behind
      PLAYER.facing = 1.0
      return out
    end)()""")
    def near(a, b):
        d = (a - b) % (2 * math.pi)
        return min(d, 2 * math.pi - d) < 0.01
    check(near(dirs.north, 0) and near(dirs.west, math.pi / 2) and near(dirs.east, 3 * math.pi / 2)
          and near(dirs.turned, 0) and near(dirs.behind, math.pi),
          "the arrow points the right way (ahead 0, left 90, right 270, behind 180 degrees)")
    check(g.PINS.mini > 0 and g.PINS.world > 0, "dots on the minimap (%d) and world map (%d)" % (g.PINS.mini, g.PINS.world))
    check(g.PINS.dots > 3, "dashed path on the minimap (%d dots)" % g.PINS.dots)
    check(lua.eval("SF.UI.mainProj ~= nil and SF.UI.mainProj._shown"), "striped route XP on the game's own XP bar")
    chip_n = lua.eval("(function() local n = 0 for _, c in ipairs(SF.UI.card.chipPool) do if c._shown then n = n + 1 end end return n end)()")
    check(chip_n >= 1, "the now card has %d chips as pills" % chip_n)
    chips = "   ".join(c.text._text for c in ui.card.chipPool.values() if c._shown)
    print("        now card: " + re.sub(r"\|c\w{8}|\|r", "", chips))
    dist = ui.card.dist._text or ""
    check(dist.endswith(" yd") or dist == "here", "the now card shows the distance (%s)" % dist)
    check(ui.card.verb._text in ("TAKE QUEST", "HAND IN", "DO QUEST", "NEXT STEP"),
          "the now card says what to do above the quest (%s: %s)" % (ui.card.verb._text, ui.card.title._text))
    where = re.sub(r"\|c\w{8}|\|r", "", ui.card.where._text or "")
    print("        now where: " + where)
    check(where != "", "the now card says who and where")
    check("XP" in chips, "the now card shows XP")
    check(ui.stats[1].value._text not in ("", "-"), "XP / hour has an estimate from the route (%s)" % ui.stats[1].value._text)
    check(g.SUGG._shown and "Warrior Training" in g.SUGG.title._text, "class quest is suggested: " + str(g.SUGG.title._text))
    lua.execute("SF.UI.onDismiss(SUGG.id)")
    still = lua.eval("(function() for _, c in ipairs(SF.UI.suggCards) do if c._shown and (c.title._text or ''):find('Warrior Training') then return true end end return false end)()")
    check(not still, "Later on the class quest hides it")

    lua.execute("""
      PLAYER.x = 0.10; PLAYER.y = 0.10
      RunTickers(2)
      PLAYER.xp = 4500; FireEvent('PLAYER_XP_UPDATE'); RunTimers()
      PLAYER.level = 22; FireEvent('PLAYER_LEVEL_UP'); RunTimers()
      SF.UI.SetCompact(true); SF.UI.Render()
      COMPACT_TEXT = SF.UI.compact.name._text
      SF.UI.SetCompact(false)
      for _, key in ipairs({'skipped', 'behind', 'later'}) do SF.UI.drawer = key; SF.UI.Render() end
      SF.UI.drawer = nil
      -- Later on the current step, then bring it back
      local cur = SF.result.current
      LATER_KEY = cur and cur.key
      if cur then SF.UI.onLater(cur) end
      RunTimers()
      AFTER_LATER = SF.result.current and SF.result.current.key
      for id in pairs(StigfinnarenChar.later) do SF.UI.onBringBack(id) end
      RunTimers()
      for _, cmd in ipairs({'', '', 'compact', 'compact', 'arrow', 'arrow', 'map', 'map', 'reset', 'guidelime', 'guidelime', 'class', 'pace', 'group', 'help', 'check', 'debug', 'debug'}) do
        SlashCmdList.STIGFINNAREN(cmd)
      end
      RunTimers()
    """)
    errors = [m for m in g.PRINTED.values() if "Error in" in m]
    check(not errors, "move, gain XP, level up, compact mode, drawers, Later and all /sf commands without errors" + ("" if not errors else ": " + errors[0]))
    check(g.COMPACT_TEXT not in ("", None), "compact mode shows the step: " + str(g.COMPACT_TEXT))
    check(g.LATER_KEY is None or g.AFTER_LATER != g.LATER_KEY, "Later changes the now step at once")
    check(ui.frame._shown, "the window is shown again after /sf twice")

    lua.execute("""
      PLAYER.x = 0.42; PLAYER.y = 0.65
      local start = { wx = 2420, wy = 650, inst = 0, radius = 0 }
      GBEST = SF.Grind.Best({ player = SF.Game.Player(), start = start, Game = SF.Game, need = 5000,
                              spawns = function(id) return SF.Locate.Spawns(id, SF.Game) end, speed = 7, groupSize = 1 })
      -- far from every spot (just off a flight): the best one further away, not none
      local farStart = { wx = 2420 + SF.Grind.RANGE + 3000, wy = 650, inst = 0, radius = 0 }
      local gfar = SF.Grind.Best({ player = SF.Game.Player(), start = farStart, Game = SF.Game, need = 5000,
                                   spawns = function(id) return SF.Locate.Spawns(id, SF.Game) end, speed = 7, groupSize = 1 })
      GFAR = gfar and gfar.name
      XPSTEP = { kind = 'xp', xp = 22, grind = GBEST, quests = {} }
      GLABEL = SF.Sync.Label(XPSTEP, SF.Game)
      HEARTH_CD = 600
      HLABEL = SF.Sync.Label({ kind = 'hearth', quests = {} }, SF.Game)
    """)
    best = g.GBEST
    check(lua.eval("SF.Grind.byLevel ~= nil"), "mobs are indexed by level in the background")
    check(best is not None and best.name == "Blackrock Grunt",
          "best grind spot: %s (not too low, not elite, not friendly)" % (best and best.name))
    if best is not None:
        print("        %s: ~%d kills, %d XP each, about %d min" % (best.name, best.kills, best.perKill, -(-best.secs // 60)))
    check(g.GLABEL.startswith("Grind: Blackrock Grunt"), "the grind step says where: " + g.GLABEL)
    check(g.GFAR == "Blackrock Grunt", "no spot within range: the grind step still gets the best one further away (%s)" % g.GFAR)
    check("ready in 10 min" in g.HLABEL, "hearth on cooldown is shown: " + g.HLABEL)


# WoW Forever: characters have a surname. UnitName gives "Kalle", the sender of an addon
# message is "Kalle Elunar": every group test runs like that.
SURNAME = " Elunar"


def pump(players, echo=None):
    """Deliver addon messages between fake clients, like the party channel does.
    echo(name): also hand each message back to its sender, under that sender name (the real
    party channel does send your own messages back to you)."""
    for _ in range(20):
        moved = False
        for name, lua in players.items():
            out = list(lua.globals().OUTBOX.values())
            lua.execute("OUTBOX = {}")
            for msg in out:
                moved = True
                for other, olua in players.items():
                    if other != name:
                        olua.eval("function(p, t, s) FireEvent('CHAT_MSG_ADDON', p, t, 'PARTY', s) end")(msg.prefix, msg.text, name + SURNAME)
                    elif echo:
                        olua.eval("function(p, t, s) FireEvent('CHAT_MSG_ADDON', p, t, 'PARTY', s) end")(msg.prefix, msg.text, echo(name))
        for lua in players.values():
            lua.execute("RunTimers()")
        if not moved:
            return


def group_test(tug):
    print("\n15) Group: two players with Stigfinnaren (Rasmus leads, Kalle)")
    ras = make_player(tug, "PLAYER_NAME = 'Rasmus'")
    kal = make_player(tug, "PLAYER_NAME = 'Kalle'; PLAYER.x = 0.45; PLAYER.y = 0.62")
    for lua in (ras, kal):
        lua.execute(LEVEL21 + "SF.Refresh(); RunTimers()")
    # pick quests from Rasmus' own queue: one to share, one to wait for
    ras.execute("""
      SHARE_Q, WAIT_Q = nil, nil
      for _, s in ipairs(SF.sync.queue) do
        for _, q in ipairs(s.todoQuests or {}) do
          if s.kind == 'accept' and not SHARE_Q then SHARE_Q = q.id end
          if s.kind == 'turnin' and not WAIT_Q and q.id ~= SHARE_Q then WAIT_Q = q.id end
        end
      end
    """)
    share_q, wait_q = ras.globals().SHARE_Q, ras.globals().WAIT_Q
    ras.execute("QUESTLOG = { { title = 'Share me', level = 21, id = %d, objectives = {} }, "
                "{ title = 'Wait', level = 21, id = %d, complete = true, objectives = { { 'Ogre: 10/10', 'monster', true } } } }"
                % (share_q, wait_q))
    kal.execute("QUESTLOG = { { title = 'Wait', level = 21, id = %d, objectives = { { 'Ogre: 3/10', 'monster', false } } } }" % wait_q)
    ras.execute("PARTY = { 'Kalle' }; LEADER = 'Rasmus'; FireEvent('GROUP_ROSTER_UPDATE'); RunTimers()")
    kal.execute("PARTY = { 'Rasmus' }; LEADER = 'Rasmus'; FireEvent('GROUP_ROSTER_UPDATE'); RunTimers()")
    players = {"Rasmus": ras, "Kalle": kal}
    for _ in range(3):
        pump(players)
        for lua in players.values():
            lua.execute("SF.Refresh(); RunTimers()")
    pump(players)
    for lua in players.values():
        lua.execute("SF.Replan(); RunTimers()")

    for name, lua in players.items():
        errors = [m for m in lua.globals().PRINTED.values() if "Error in" in m]
        check(not errors, name + ": no errors" + ("" if not errors else ": " + errors[0]))
    rk = ras.eval("SF.Group.members.Kalle")
    check(rk is not None and rk.level == 21 and len(rk.todoList) > 0, "Rasmus sees Kalle (level, steps left: %d)" % (len(rk.todoList) if rk else 0))
    check(kal.eval("SF.Group.members.Rasmus") is not None, "Kalle ser Rasmus")
    check(kal.eval("SF.Group.plan and SF.Group.plan.from") == "Rasmus", "Rasmus (the leader) works out the route and sends it")
    rc, kc = ras.eval("SF.result.current.key"), kal.eval("SF.result.current.key")
    check(rc == kc, "both have the same now step (%s)" % rc)
    check(ras.eval("SF.UI.statusText") == "you lead the route" and kal.eval("SF.UI.statusText") == "following Rasmus",
          "statusraden: \"%s\" / \"%s\"" % (ras.eval("SF.UI.statusText"), kal.eval("SF.UI.statusText")))
    check(ras.eval("SF.UI.secGroup") is None, "no group box in the window")

    ras.execute("""
      local view = SF.Group.Build({ sync = SF.sync, me = 'Rasmus', stepById = SF.StepById })
      SHARE_A, WAIT_A = nil, nil
      for step in pairs(view.needers) do
        for _, q in ipairs(step.quests) do
          if q.id == SHARE_Q and q.kind == 'QA' then SHARE_A = SF.Group.Annotate(step, view, 'Rasmus', SF.Game) end
          if q.id == WAIT_Q and q.kind == 'QT' then WAIT_A = SF.Group.Annotate(step, view, 'Rasmus', SF.Game) end
        end
      end
      SF.UI.onShare(SHARE_Q)
    """)
    sa, wa = ras.globals().SHARE_A, ras.globals().WAIT_A
    check(sa is not None and sa.share is not None and sa.share.names[1] == "Kalle" and sa.who == "Kalle",
          "\"Share with Kalle\" on a quest only Rasmus has")
    check(list(ras.globals().SHARED.values()) == [share_q], "klick delar questen i spelet")
    check(wa is not None and list(wa.wait.values()) == ["Kalle: Ogre 3/10"],
          "\"Wait for Kalle: ... 3/10\" at the turn-in (%s)" % (wa and list(wa.wait.values())))
    # a quest with several objectives: each by its name, what is finished left out; done says done
    ras.execute("""
      local view = { names = { 'Rasmus', 'Kalle' }, needers = {} }
      local step = { kind = 'do', quests = { { id = 555001, kind = 'QC' } } }
      view.needers[step] = { 'Rasmus', 'Kalle' }
      local own = { complete = false, objectives = { { text = 'Turtle Meat: 9/10', have = 9, need = 10 },
                    { text = '1/1 Soothing Spices', have = 1, need = 1 }, { text = 'Murloc slain: 2/8', have = 2, need = 8 } } }
      local game = { LogQuest = function() return own end }
      local keep = SF.Group.members
      local function say(log)
        SF.Group.members = { Kalle = { log = { [555001] = log } } }
        return table.concat(SF.Group.Annotate(step, view, 'Rasmus', game).progress, ' | ')
      end
      PR1 = say(SF.Group.DecodeLog('555001:0:5/10:1/1:8/8')[555001])
      PR2 = say(SF.Group.DecodeLog('555001:0:5/10:1/1:0/8')[555001])
      view.needers[step] = { 'Rasmus' }
      PR3 = say(SF.Group.DecodeLog('555001:1:10/10:1/1:8/8')[555001])
      own = nil; view.needers[step] = { 'Kalle' }
      PR4 = say(SF.Group.DecodeLog('555001:0:5/10:1/1:8/8')[555001])
      SF.Group.members = keep
    """)
    pr = [str(ras.globals()["PR%d" % i]) for i in range(1, 5)]
    check(pr == ["Kalle: Turtle Meat 5/10", "Kalle: Turtle Meat 5/10, Murloc 0/8", "Kalle: done", "Kalle 5/10"],
          "a friend's progress: each thing by its name, not added up (%s)" % pr)

    # Catch-up: Kalle drops to level 19; some steps only Rasmus needs, some only Kalle
    ras.execute("""
      ONLY = {}
      local n = 0
      for _, s in ipairs(SF.sync.queue) do
        for _, q in ipairs(s.todoQuests or {}) do
          if s.kind == 'accept' and q.id ~= SHARE_Q and q.id ~= WAIT_Q and n < 8 and not ONLY[q.id] then
            n = n + 1; ONLY[q.id] = (n % 2 == 0) and 'kalle_done' or 'rasmus_done'
          end
        end
      end
      for id, who in pairs(ONLY) do if who == 'rasmus_done' then COMPLETED[id] = true end end
      SF.Game.LoadCompleted(); SF.Refresh(); RunTimers()
    """)
    only = {k: v for k, v in ras.globals().ONLY.items()}
    kal.execute("PLAYER.level = 19; PLAYER.xp = 100")
    for qid, who in only.items():
        if who == "kalle_done":
            kal.execute("COMPLETED[%d] = true" % qid)
    kal.execute("SF.Game.LoadCompleted(); SF.Refresh(); RunTimers()")
    for _ in range(2):
        pump(players)
        for lua in players.values():
            lua.execute("SF.Refresh(); RunTimers()")
    pump(players)
    for lua in players.values():
        lua.execute("SF.Replan(); RunTimers()")
    rcard, kcard = "SF.UI.suggCards[1]", "SF.UI.suggCards[1]"
    check(ras.eval(rcard + "._shown and " + rcard + ".yes._shown") and "Kalle is 2" in ras.eval(rcard + ".title._text"),
          "Rasmus gets the question: \"%s\" [Yes] [No]" % ras.eval(rcard + ".title._text"))
    check(kal.eval(kcard + "._shown") and kal.eval(kcard + ".title._text").startswith("You are"),
          "Kalle gets the question: \"%s\"" % kal.eval(kcard + ".title._text"))
    check(ras.eval("SF.Group.CatchingUp('Kalle')") is False, "nothing happens before someone answers")

    ras.execute("SF.UI.onAnswer('catchup', true); RunTimers()")
    pump(players)
    for lua in players.values():
        lua.execute("SF.Replan(); RunTimers()")
    pump(players)
    for lua in players.values():
        lua.execute("SF.Replan(); RunTimers()")
    check(kal.eval("SF.Group.CatchingUp('Kalle')") is True, "the answer reaches Kalle")
    catch_left = ras.eval("(function() for _, c in ipairs(SF.UI.suggCards) do if c.id == 'catchup' and c._shown then return true end end return false end)()")
    check(not catch_left, "the question goes away once answered")
    check(ras.eval("SF.UI.statusText") == "helping Kalle catch up" and kal.eval("SF.UI.statusText") == "helping you catch up",
          "statusraden: \"%s\" / \"%s\"" % (ras.eval("SF.UI.statusText"), kal.eval("SF.UI.statusText")))
    first = ras.eval("""(function()
      local view = SF.Group.Build({ sync = SF.sync, me = 'Rasmus', stepById = SF.StepById })
      local out = {}
      for i = 1, 3 do
        local s = SF.result.upcoming[i - 1] or (i == 1 and SF.result.current) or nil
        if i > 1 then s = SF.result.upcoming[i - 1] end
        if s then
          local names = view.needers[s] or {}
          local kalle = false
          for _, n in ipairs(names) do if n == 'Kalle' then kalle = true end end
          out[#out + 1] = kalle and 'K' or 'R'
        end
      end
      return table.concat(out)
    end)()""")
    check("R" not in first, "the first steps are ones Kalle needs (%s)" % first)
    check(kal.eval("SF.result.current.key") == ras.eval("SF.result.current.key"), "still the same now step for both")
    ras.execute("SlashCmdList.STIGFINNAREN('catchup'); RunTimers()")
    check(ras.eval("SF.Group.CatchingUp('Kalle')") is False, "/sf catchup changes the answer")

    # Later comes back in a group
    ras.execute("""
      LATER_Q = nil
      for _, s in ipairs(SF.sync.queue) do
        if s.kind == 'accept' and not LATER_Q then
          for _, q in ipairs(s.todoQuests) do if q.id ~= SHARE_Q then LATER_Q = q.id end end
        end
      end
      StigfinnarenChar.later[LATER_Q] = true
      SF.Refresh(); RunTimers()
      IN_GROUP = false
      for _, s in ipairs(SF.sync.queue) do for _, q in ipairs(s.todoQuests or {}) do if q.id == LATER_Q then IN_GROUP = true end end end
      PARTY = {}; LEADER = nil; FireEvent('GROUP_ROSTER_UPDATE'); RunTimers()
      SOLO = false
      for _, s in ipairs(SF.sync.queue) do for _, q in ipairs(s.todoQuests or {}) do if q.id == LATER_Q then SOLO = true end end end
    """)
    check(ras.globals().IN_GROUP and not ras.globals().SOLO, "Later quests come back in a group, go away solo again")
    check(ras.eval("SF.Group.Active()") is False and ras.eval("SF.UI.statusText") in ("following you", "new path"), "leaving the group: back to own route")


def group_theirs_test(tug):
    print("\n15c) Group: you handed in, your friend hasn't yet")
    ras = make_player(tug, "PLAYER_NAME = 'Rasmus'")
    kal = make_player(tug, "PLAYER_NAME = 'Kalle'")
    players = {"Rasmus": ras, "Kalle": kal}
    for lua in players.values():
        lua.execute(LEVEL21 + "SF.Refresh(); RunTimers()")
    # the first hand-in on the route: its giver stands right where both of you are, the rest is far
    ras.execute("""
      for _, s in ipairs(SF.sync.queue) do
        if s.kind == 'turnin' and not TQ then
          for _, q in ipairs(s.todoQuests or {}) do if q.kind == 'QT' then TQ = q.id end end
        end
      end
    """)
    tq = ras.globals().TQ
    here = """
      local orig = SF.Locate.Point
      local px, py, inst = SF.Game.PlayerWorld()
      SF.Locate.Point = function(step, ref, G)
        for _, q in ipairs(step.quests or {}) do
          if q.id == %d and q.kind == 'QT' then return { wx = px, wy = py, inst = inst, radius = 0 } end
        end
        return { wx = px + 2000, wy = py, inst = inst, radius = 0 }   -- everything else is far away
      end
    """ % tq
    for lua in players.values(): lua.execute("StigfinnarenDB.tugOrder = false")   # nearest-first route
    ras.execute(here + "COMPLETED[%d] = true; SF.Game.LoadCompleted()" % tq)
    kal.execute(here + "QUESTLOG = { { title = 'Done', level = 21, id = %d, complete = true, objectives = {} } }" % tq)
    for lua in players.values():
        lua.execute("PARTY = { '%s' }; LEADER = 'Rasmus'; FireEvent('GROUP_ROSTER_UPDATE'); RunTimers()"
                    % ("Kalle" if lua is ras else "Rasmus"))
    for _ in range(3):
        pump(players)
        for lua in players.values():
            lua.execute("SF.Refresh(); RunTimers()")
    pump(players)
    for lua in players.values():
        lua.execute("SF.Replan(); RunTimers()")
    def now_quests(lua):
        return lua.eval("""(function()
          local t = {}
          for _, q in ipairs(SF.result.current and SF.result.current.quests or {}) do t[#t + 1] = q.kind .. q.id end
          return table.concat(t, ',') end)()""")
    chips = ras.eval("""(function()
      local t = {}
      for _, r in ipairs(REGIONS) do if r._text and r._text:find('still hands in') and r:IsVisible() then t[#t + 1] = PlainText(r._text) end end
      return table.concat(t, ' | ') end)()""")
    print("        Rasmus now: %s, chip: %s / Kalle now: %s" % (now_quests(ras), chips, now_quests(kal)))
    check(("QT%d" % tq) not in now_quests(ras), "Rasmus (handed in) gets his next step, not Kalle's hand-in")
    check(chips.startswith("Kalle still hands in") and "(yours is done)" in chips, "the card says Kalle is still handing it in")
    check(("QT%d" % tq) in now_quests(kal), "Kalle still has the hand-in as his now step")
    # "Done" on a flight (or landing) while your friend hasn't flown yet: your Now goes on
    for lua in players.values():
        lua.execute("""
          FLY = nil
          for _, s in ipairs(SF.sync.queue) do if s.kind == 'fly' and not FLY then FLY = s end end
          -- everything before the flight is done (a flight is never moved before earlier steps)
          for _, s in ipairs(SF.sync.queue) do
            if s == FLY then break end
            for _, q in ipairs(s.quests or {}) do COMPLETED[q.id] = true end
            StigfinnarenChar.sticky[s.key] = true
          end
          QUESTLOG = {}
          SF.Game.LoadCompleted()
          if FLY then
            local orig = SF.Locate.Point
            local px, py, inst = SF.Game.PlayerWorld()
            SF.Locate.Point = function(step, ref, G)
              if step.key == FLY.key then return { wx = px + 5, wy = py, inst = inst, radius = 0 } end
              return orig(step, ref, G)
            end
          end
          SF.Refresh(); RunTimers()
        """)
    for _ in range(2):
        pump(players)
        for lua in players.values():
            lua.execute("SF.Refresh(); RunTimers()")
    fly_now = ras.eval("SF.result.current and SF.result.current.kind")
    ras.execute("if SF.result.current and SF.result.current.kind == 'fly' then SF.UI.onDone(SF.result.current) end; RunTimers()")
    for _ in range(2):
        pump(players)
        for lua in players.values():
            lua.execute("SF.Refresh(); RunTimers()")
    chips = ras.eval("""(function()
      local t = {}
      for _, r in ipairs(REGIONS) do if r._text and r._text:find('still has:') and r:IsVisible() then t[#t + 1] = PlainText(r._text) end end
      return table.concat(t, ' | ') end)()""")
    print("        before Done: %s; after: Rasmus %s, chip: %s / Kalle %s"
          % (fly_now, ras.eval("SF.result.current.kind"), chips, kal.eval("SF.result.current.kind")))
    check(fly_now == "fly" and ras.eval("SF.result.current.kind") != "fly" and kal.eval("SF.result.current.kind") == "fly"
          and chips.startswith("Kalle still has: Fly to"), "Done on Fly to: your Now goes on, Kalle still has his flight")
    # Later on a quest you both need: it leaves your Now (Kalle keeps it)
    ras.execute("""
      LATER_KEY = SF.result.current.key
      SF.UI.onLater(SF.result.current); RunTimers()
    """)
    for _ in range(2):
        pump(players)
        for lua in players.values():
            lua.execute("SF.Refresh(); RunTimers()")
    check(ras.eval("SF.result.current.key") != ras.globals().LATER_KEY, "Later in a group: that step leaves your Now")

    # pure: a quest you have and they don't is yours to share; kills you can help with stay yours
    ras.execute("""
      local GP = SF.Group
      local view = { needers = {} }
      local function st(kind, qk, id) local s = { kind = kind, quests = { { kind = qk, id = id } } }; view.needers[s] = { 'Kalle' }; return s end
      local G = { LogQuest = function(id) return id == 5 and {} or nil end }
      OT = { GP.OnlyTheirs(st('turnin', 'QT', 4), view, 'Rasmus', G), GP.OnlyTheirs(st('accept', 'QA', 5), view, 'Rasmus', G),
             GP.OnlyTheirs(st('accept', 'QA', 6), view, 'Rasmus', G), GP.OnlyTheirs(st('do', 'QC', 7), view, 'Rasmus', G) }
      local both = st('turnin', 'QT', 8); view.needers[both] = { 'Kalle', 'Rasmus' }
      OT[5] = GP.OnlyTheirs(both, view, 'Rasmus', G)
      OT[6] = GP.OnlyTheirs(st('do', 'QC', 9), view, 'Rasmus', G, { [9] = true })
      OT[7] = GP.OnlyTheirs(st('fly', nil, nil), view, 'Rasmus', G)
    """)
    ot = [ras.globals().OT[i] for i in range(1, 8)]
    check(ot == [True, False, True, False, False, True, True],
          "only theirs: their hand-in / pick-up / flight, kills you said Later to: yes; one you can share, kills, a shared hand-in: no (%s)" % ot)
    for name, lua in players.items():
        errors = [m for m in lua.globals().PRINTED.values() if "Error in" in m]
        check(not errors, name + ": no errors" + ("" if not errors else ": " + errors[0]))
    # a Next row only the others need says whose it is; yours say nothing extra
    ras.execute("""
      ROW_THEIRS = SF.UI.RowMeta({}, { group = { who = 'Kalle', mine = false }, secs = 60 })
      ROW_MINE = SF.UI.RowMeta({}, { group = { who = 'Rasmus', mine = true }, secs = 60 })
    """)
    rt, rm = str(ras.globals().ROW_THEIRS), str(ras.globals().ROW_MINE)
    check("for Kalle" in rt and "for " not in rm, "a Next row only a friend needs says \"for Kalle\" (%s | %s)" % (rt, rm))

def split_group_test(tug):
    print("\n15b) Split group: different TUG parts, far apart (who waits, what the one ahead does)")
    # pure rules first: many combinations, not one case
    lua = make_player(tug, "PLAYER_NAME = 'Rasmus'")
    lua.execute(LEVEL21 + """
      local GP = SF.Group
      local function d(a, b) if a.inst ~= b.inst then return nil end return math.abs(a.wx - b.wx) end
      local P = function(o, secs) return { order = o, secs = secs or 600, name = 'part ' .. o } end
      local here, near, far, other = { wx = 0, inst = 0 }, { wx = 300, inst = 0 }, { wx = 4000, inst = 0 }, { wx = 0, inst = 1 }
      SPLIT = {}
      -- same part: never split, wherever you are
      for _, pos in ipairs({ near, far, other }) do
        SPLIT[#SPLIT + 1] = GP.Split({ name = 'A', part = P(5), pos = here }, { { name = 'B', part = P(5), pos = pos } }, d) == nil
      end
      -- different parts, close together: you're playing together, no split
      SPLIT[#SPLIT + 1] = GP.Split({ name = 'A', part = P(6), pos = here }, { { name = 'B', part = P(5), pos = near } }, d) == nil
      -- an old version without parts: no split
      SPLIT[#SPLIT + 1] = GP.Split({ name = 'A', part = P(6), pos = here }, { { name = 'B', pos = other } }, d) == nil
      -- different parts and far / another continent / no position: split, the later part is ahead
      for _, pos in ipairs({ far, other, false }) do
        for _, mine in ipairs({ 4, 7 }) do
          local s = GP.Split({ name = 'A', part = P(mine), pos = here }, { { name = 'B', part = P(5), pos = pos or nil } }, d)
          SPLIT[#SPLIT + 1] = s ~= nil and s.ahead == (mine > 5 and 'A' or 'B') and s.iAhead == (mine > 5) and s.iBehind == (mine < 5)
        end
      end
      -- three: the furthest is ahead, the others behind, earliest part first
      local s3 = GP.Split({ name = 'A', part = P(6), pos = here },
        { { name = 'B', part = P(9), pos = other }, { name = 'C', part = P(3), pos = here } }, d)
      THREE = s3 and s3.ahead == 'B' and #s3.behind == 2 and s3.behind[1].name == 'C' and s3.iBehind and not s3.iAhead

      -- the one ahead waits: steps a behind member still has, or hasn't reached, wait; takes stay
      local g = { order = 7 }
      local function st(i, kind, qk) return { guide = g, index = i, kind = kind, todoQuests = { { id = i, kind = qk } } } end
      local q = { st(1, 'accept', 'QA'), st(2, 'do', 'QC'), st(3, 'turnin', 'QT'), st(4, 'do', 'QC'), st(5, 'fly') }
      q[5].todoQuests = nil
      local keep, held = GP.Hold(q, { { todo = { ['7.2'] = 'todo' }, horizon = GP.Pos(q[3]) } })
      local kept = {}
      for _, x in ipairs(keep) do kept[#kept + 1] = x.index end
      HOLD = table.concat(kept, ',') .. '|' .. #held
      local k2 = GP.Hold(q, {})
      HOLD_NOBODY = #k2 == #q
      -- the horizon is the furthest step a member sent (not behind steps)
      HORIZON = GP.Horizon({ todoList = { { id = '7.3' }, { id = '8.1', behind = false }, { id = '9.9', behind = true } } }) == GP.Pos({ guide = { order = 8 }, index = 1 })

      -- the state carries the part: round trip, a comma in the name, and an old message without it
      local e = GP.EncodeState({ level = 23, xp = 1, xpMax = 2 }, { wx = 1, wy = 2, inst = 0 }, 'Duskwood', { order = 41, secs = 2100.7, name = 'a, b' })
      local dd = GP.DecodeState(e)
      STATE = dd.part and dd.part.order == 41 and dd.part.secs == 2100 and dd.part.name == 'a  b' and dd.zone == 'Duskwood'
      OLD = GP.DecodeState('21,5,10,1,2,0,1.0,Redridge Mountains').part == nil
    """)
    g = lua.globals()
    split = list(g.SPLIT.values())
    check(all(split) and len(split) == 11, "split only on different parts and far apart, the later part is ahead (%d/%d cases)" % (sum(1 for x in split if x), len(split)))
    check(g.THREE, "three players: the furthest is ahead, the others behind (earliest first)")
    check(g.HOLD == "1,3,5|2" and g.HOLD_NOBODY,
          "waiting holds the friend's quests and the ones they haven't reached; takes and flights stay (kept %s)" % g.HOLD)
    check(g.HORIZON, "a member's horizon is the furthest step they sent")
    check(g.STATE and g.OLD, "the state carries part and time left (and old messages still read)")

    # two clients: Rasmus a part ahead, Kalle on another continent
    ras = make_player(tug, "PLAYER_NAME = 'Rasmus'")
    kal = make_player(tug, "PLAYER_NAME = 'Kalle'; local H = LibStub('HereBeDragons-2.0'); "
                           "function H:GetPlayerWorldPosition() return 500, 500, 1 end")
    kal.execute(LEVEL21 + "SF.Refresh(); RunTimers()")
    kpart = kal.eval("SF.sync.guide.name")
    # Rasmus has done the part Kalle is on (as in game: the earlier part is simply done)
    ras.execute(LEVEL21 + """
      SF.Refresh(); RunTimers()
      local cur = SF.sync.guide.order
      for _, gd in ipairs(SF.guides) do
        if gd.order <= cur then
          for _, st in ipairs(gd.steps) do
            StigfinnarenChar.sticky[st.key] = true
            for _, q in ipairs(st.quests) do COMPLETED[q.id] = true end
          end
        end
      end
      SF.Game.LoadCompleted(); SF.Refresh(); RunTimers()
    """)
    rpart = ras.eval("SF.sync.guide.name")
    for lua in (ras, kal):
        lua.execute("PARTY = { '%s' }; LEADER = 'Rasmus'; FireEvent('GROUP_ROSTER_UPDATE'); RunTimers()"
                    % ("Kalle" if lua is ras else "Rasmus"))
    players = {"Rasmus": ras, "Kalle": kal}
    for _ in range(3):
        pump(players)
        for lua in players.values():
            lua.execute("SF.Refresh(); RunTimers()")
    pump(players)
    for lua in players.values():
        lua.execute("SF.Replan(); RunTimers()")
    for name, lua in players.items():
        errors = [m for m in lua.globals().PRINTED.values() if "Error in" in m]
        check(not errors, name + ": no errors" + ("" if not errors else ": " + errors[0]))
    check(rpart != kpart, "Rasmus is on %s, Kalle on %s" % (rpart, kpart))
    card = "SF.UI.suggCards[1]"
    rt = ras.eval(card + ".title._text") or ""
    check(ras.eval(card + "._shown and " + card + ".yes._shown") and rt.startswith("Kalle is still on " + kpart.split("&")[0]),
          "Rasmus is asked whether to wait: \"%s\"" % rt)
    check(ras.eval("SF.UI.statusText") == "ahead of the group", "Rasmus' status: " + str(ras.eval("SF.UI.statusText")))
    kt = kal.eval(card + ".title._text") or ""
    check(kt.startswith("Rasmus is ahead, in " + rpart.split("&")[0]) and kal.eval("SF.UI.statusText") == "Rasmus is ahead",
          "Kalle is told who is ahead: \"%s\"" % kt)

    COUNT_HELD = """
      local m = SF.Group.members.Kalle
      local behind = { { todo = m.todo, horizon = SF.Group.Horizon(m) } }
      local steps = { SF.result.current }
      for _, s in ipairs(SF.result.upcoming) do steps[#steps + 1] = s end
      local _, held = SF.Group.Hold(steps, behind)
      SHOWN_HELD = #held
    """
    ras.execute(COUNT_HELD)
    before = ras.globals().SHOWN_HELD
    ras.execute("SF.UI.onAnswer('splitwait', true); RunTimers()")
    pump(players)
    for lua in players.values():
        lua.execute("SF.Replan(); RunTimers()")
    ras.execute(COUNT_HELD)
    check(before > 0 and ras.globals().SHOWN_HELD == 0,
          "waiting: none of the shown steps are quests Kalle still needs (%d before)" % before)
    check(ras.eval("SF.UI.statusText") == "waiting for Kalle" and (ras.eval(card + ".title._text") or "") == "Waiting for Kalle",
          "Rasmus: \"waiting for Kalle\", card \"%s\"" % ras.eval(card + ".title._text"))
    kt = kal.eval(card + ".title._text") or ""
    check(kt.startswith("Rasmus waits for you in"), "Kalle hears that Rasmus waits: \"%s\"" % kt)
    ras.execute("SF.UI.onAnswer('splitwait', false); RunTimers(); SF.Replan(); RunTimers()")
    ras.execute(COUNT_HELD)
    check(ras.globals().SHOWN_HELD > 0 and ras.eval("SF.UI.statusText") == "ahead of the group",
          "No: the quests come back on Rasmus' route")
    # /sf hold switches it (and doesn't touch the "wait for the group" card option, /sf wait)
    ras.execute("OPT_BEFORE = StigfinnarenDB.groupWait; SlashCmdList.STIGFINNAREN('hold'); RunTimers(); SF.Replan(); RunTimers()")
    ras.execute(COUNT_HELD)
    check(ras.eval("SF.Group.myWait") is True and ras.globals().SHOWN_HELD == 0
          and ras.eval("StigfinnarenDB.groupWait == OPT_BEFORE") and ras.eval("SF.UI.statusText") == "waiting for Kalle",
          "/sf hold waits again (the /sf wait option is untouched)")
    # together again on the same part: no split, the shared route as before
    kal.execute("local H = LibStub('HereBeDragons-2.0'); function H:GetPlayerWorldPosition() return 2000 + PLAYER.x * 1000, PLAYER.y * 1000, 0 end")
    for _ in range(2):
        pump(players)
        for lua in players.values():
            lua.execute("SF.Refresh(); RunTimers()")
    pump(players)
    for lua in players.values():
        lua.execute("SF.Replan(); RunTimers()")
    st = ras.eval("SF.UI.statusText")
    check((st == "you lead the route" or st.startswith("following ")) or "catch up" in st,
          "same part again: the shared route (\"%s\")" % st)
    ras.execute("PARTY = {}; LEADER = nil; FireEvent('GROUP_ROSTER_UPDATE'); RunTimers(); SF.Replan(); RunTimers()")
    check(ras.eval("SF.Group.myWait") is None, "leaving the group forgets the wait answer (a new group is asked again)")


PICK_ACCEPTS = """
  ACC = {}
  local seen = {}
  for _, s in ipairs(SF.sync.queue) do
    if s.kind == 'accept' then
      for _, q in ipairs(s.todoQuests) do
        if not seen[q.id] and #ACC < 8 then seen[q.id] = true; ACC[#ACC + 1] = q.id end
      end
    end
  end
"""

FIND_Q = """
  function FINDQ(id, kind)
    for _, g in ipairs(SF.sync.guides) do
      for _, s in ipairs(g.steps) do
        if s.status ~= 'na' then
          for _, q in ipairs(s.quests) do if q.id == id and q.kind == kind then return q, s end end
        end
      end
    end
  end
  function RESYNC() SF.Game.ClearQuestieCache(); SF.Refresh(); RunTimers() end
"""


def group_self_done_test(tug):
    print("\n15e) Group: your own messages never make you a member; Done on a friend's far hand-in")
    ras = make_player(tug, "PLAYER_NAME = 'Rasmus'")
    kal = make_player(tug, "PLAYER_NAME = 'Kalle'")
    players = {"Rasmus": ras, "Kalle": kal}
    ras.execute("""
      SF = ADDON_NS; local G = SF.Game
      ISME = { G.IsMe('Rasmus'), G.IsMe('Rasmus-Realm'), G.IsMe('Rasmus Steelmount'), G.IsMe('Rasmus Steelmount-Realm'),
               G.IsMe('Kalle'), G.IsMe('Rasmusson'), G.IsMe('') }
    """)
    isme = [ras.globals().ISME[i] for i in range(1, 8)]
    check(isme == [True, True, True, True, False, False, False],
          "IsMe: the name, with a realm, with more after it: me; others and look-alikes: not (%s)" % isme)
    for lua in players.values():
        lua.execute(LEVEL21 + "SF.Refresh(); RunTimers()")
    ras.execute("""
      for _, s in ipairs(SF.sync.queue) do
        if s.kind == 'turnin' and not TQ then
          for _, q in ipairs(s.todoQuests or {}) do if q.kind == 'QT' then TQ = q.id end end
        end
      end
    """)
    tq = ras.globals().TQ
    # the hand-in is 600 yd away, everything else further: Kalle's hand-in is where the route goes
    far = """
      local px, py, inst = SF.Game.PlayerWorld()
      SF.Locate.Point = function(step, ref, G)
        for _, q in ipairs(step.quests or {}) do
          if q.id == %d and q.kind == 'QT' then return { wx = px + 600, wy = py, inst = inst, radius = 0 } end
        end
        return { wx = px + 4000, wy = py, inst = inst, radius = 0 }
      end
    """ % tq
    for lua in players.values(): lua.execute("StigfinnarenDB.tugOrder = false")   # nearest-first route
    ras.execute(far + "COMPLETED[%d] = true; SF.Game.LoadCompleted()" % tq)
    kal.execute(far + "QUESTLOG = { { title = 'Done', level = 21, id = %d, complete = true, objectives = {} } }" % tq)
    for lua in players.values():
        lua.execute("PARTY = { '%s' }; LEADER = 'Rasmus'; FireEvent('GROUP_ROSTER_UPDATE'); RunTimers()"
                    % ("Kalle" if lua is ras else "Rasmus"))
    echo = lambda name: name + " Steelmount-Realm"
    for _ in range(3):
        pump(players, echo)
        for lua in players.values():
            lua.execute("SF.Refresh(); RunTimers()")
    members = ras.eval("(function() local t = {} for n in pairs(SF.Group.members) do t[#t + 1] = n end table.sort(t) return table.concat(t, ',') end)()")
    print("        Rasmus's group members: " + str(members))
    check(members == "Kalle", "your own messages coming back (as 'Rasmus Steelmount') don't make you a member")
    # the game says "the group changed" all the time (zones, levels, offline): nobody is lost by it
    kal.execute("OUTBOX = {}")
    ras.execute("FireEvent('GROUP_ROSTER_UPDATE')")
    check(ras.eval("SF.Group.members['Kalle'] ~= nil"), "a group update keeps a friend whose messages come with a surname")
    check(ras.eval("SF.Group.First('Kalle Elunar')") == "Kalle" and ras.eval("SF.Group.First('Kalle-Realm')") == "Kalle"
          and ras.eval("SF.Group.First('Kalle Elunar-Realm')") == "Kalle", "surname and realm are left out of the name")
    # /sf group says what is wrong: alone, on your own, or the friend's addon is silent
    said = lambda lua: "\n".join(str(m) for m in lua.globals().PRINTED.values())
    def group_says(setup):
        ras.execute("for k in pairs(PRINTED) do PRINTED[k] = nil end " + setup + " SlashCmdList.STIGFINNAREN('group')")
        return said(ras)
    check("Kalle: level" in group_says(""), "/sf group: lists the friend")
    text = group_says("KEEP = SF.Group.members; SF.Group.members = {}")
    check("Kalle is in your group" in text and "nothing heard" in text, "/sf group: a silent friend is named")
    check("on your own" in group_says("StigfinnarenDB.solo = true"), "/sf group: says when you level on your own")
    text = group_says("StigfinnarenDB.solo = false; KEEPP = PARTY; PARTY = {}")
    check("not in a group" in text, "/sf group: says when you are not in a group")
    ras.execute("PARTY = KEEPP; SF.Group.members = KEEP; SF.Refresh(); RunTimers()")
    def now_has(lua):
        return lua.eval("(function() for _, q in ipairs(SF.result.current and SF.result.current.quests or {}) do if q.id == %d then return true end end return false end)()" % tq)
    before = now_has(ras)
    done_shown = ras.eval("SF.UI.card.done:IsShown()")
    ras.execute("SF.UI.card.done:GetScript('OnClick')(SF.UI.card.done); RunTimers()")
    for _ in range(2):
        pump(players, echo)
        for lua in players.values():
            lua.execute("SF.Refresh(); RunTimers()")
    print("        Rasmus Now is Kalle's hand-in: %s, Done shown: %s, after Done: %s / Kalle: %s"
          % (before, done_shown, now_has(ras), now_has(kal)))
    check(before and done_shown, "a far hand-in only Kalle needs: your Now, with a Done button")
    check(not now_has(ras) and now_has(kal), "Done on it: your Now goes on, Kalle still has it")


def group_zone_test(tug):
    print("\n15h) Group in Zone mode: everyone's logs, one route; shared quests only")
    ras = make_player(tug, "PLAYER_NAME = 'Rasmus'")
    kal = make_player(tug, "PLAYER_NAME = 'Kalle'")
    players = {"Rasmus": ras, "Kalle": kal}
    for lua in players.values():
        lua.execute(LEVEL21 + "SF.Refresh(); RunTimers()")
    # Y: a TUG quest you both have; X: a quest TUG doesn't have, only Rasmus has it
    ras.execute("""
      local inTug = {}
      for _, gd in ipairs(SF.guides) do for _, st in ipairs(gd.steps) do
        for _, q in ipairs(st.quests) do inTug[q.id] = true end
      end end
      for _, s in ipairs(SF.sync.queue) do
        if s.kind == 'accept' and not Y then Y = s.quests[1].id end
      end
      for id = 1, 3000 do
        if not X and not inTug[id] and not COMPLETED[id] and SF.Game.QuestName(id) then
          local obj = SF.Game.Questie(id, 'objectives')
          if type(obj) == 'table' and next(obj) then X = id end
        end
      end
    """)
    x, y = ras.globals().X, ras.globals().Y
    ras.execute("QUESTLOG = { { title = 'Y', level = 21, id = %d, objectives = { { 'a: 0/5', 'monster', false } } }, "
                "{ title = 'X', level = 21, id = %d, objectives = { { 'b: 0/5', 'monster', false } } } }" % (y, x))
    kal.execute("QUESTLOG = { { title = 'Y', level = 21, id = %d, objectives = { { 'a: 0/5', 'monster', false } } } }" % y)
    for lua in players.values():
        lua.execute("StigfinnarenDB.zoneMode = true")
        lua.execute("PARTY = { '%s' }; LEADER = 'Rasmus'; FireEvent('GROUP_ROSTER_UPDATE'); RunTimers()"
                    % ("Kalle" if lua is ras else "Rasmus"))
    def sync_all():
        for _ in range(4):
            pump(players)
            for lua in players.values():
                lua.execute("SF.Refresh(); RunTimers()")
        pump(players)
        for lua in players.values():
            lua.execute("SF.Replan(); RunTimers()")
    def route(lua):
        return lua.eval("""(function()
          local r, out = SF.UI.result, {}
          local all = { r.current }
          for _, s in ipairs(r.upcoming or {}) do all[#all + 1] = s end
          for _, s in ipairs(all) do
            for _, q in ipairs(s.quests or {}) do
              if q.id == X then out[#out + 1] = 'X' .. s.kind elseif q.id == Y then out[#out + 1] = 'Y' .. s.kind .. '[' .. tostring(s.key) .. ']'
              elseif s.kind == 'accept' then out[#out + 1] = 'take' end
            end
          end
          return table.concat(out, ',')
        end)()""")
    for lua in players.values():
        lua.execute("X, Y = %d, %d" % (x, y))
    sync_all()
    r1, k1 = route(ras), route(kal)
    # Zone mode goes by the logs, not by a TUG part: the line under the level names the zone
    line = lambda lua: str(lua.eval("(SF.UI.guideText._text:gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', ''))"))
    for lua in players.values():
        lua.execute("StigfinnarenChar.guideFrom = SF.sync.guides[#SF.sync.guides].name; SF.Refresh(); RunTimers()")
    where = [line(lua) for lua in players.values()]
    left = [(lua.eval("SF.result.leftInGuide"), lua.eval("1 + #SF.result.upcoming")) for lua in players.values()]
    check(all(a >= b for a, b in left), "group Zone mode: steps left is the route's, not a TUG part's (%s)" % left)
    print("        the zone line: %s" % where)
    check(all(w.startswith("Zone  ") and "Guide" not in w and "picked" not in w and len(w) > 9 for w in where),
          "group Zone mode: the window names the route's zone, not a picked TUG part")
    for lua in players.values():
        lua.execute("StigfinnarenChar.guideFrom = nil; SF.Refresh(); RunTimers()")
    for lua in players.values():
        lua.execute("StigfinnarenDB.sharedOnly = true")
    sync_all()
    r2, k2 = route(ras), route(kal)
    for name, lua in players.items():
        errors = [m for m in lua.globals().PRINTED.values() if "Error in" in m]
        check(not errors, name + ": no errors" + ("" if not errors else ": " + errors[0]))
    print("        Rasmus: %s | Kalle: %s || shared only: Rasmus %s | Kalle %s" % (r1, k1, r2, k2))
    check("Xdo" in r1 and "Ydo" in r1 and "Xdo" in k1 and "Ydo" in k1 and "take" not in r1 + k1,
          "group Zone mode: one route from both logs, also a quest TUG doesn't have and only one of you has")
    check("Ydo" in r2 and "Ydo" in k2 and "X" not in r2 + k2,
          "group Zone mode, shared quests only: just the quests you both have")
    check(r1 == k1 and r2 == k2, "group Zone mode: the same steps in the same order for both (a made do step keeps its own id)")

    # the zone's story goes by the lowest level in the group; on your own, by yours
    levels = []
    for party in (True, False):
        if party:
            kal.execute("PLAYER.level = 19")
        else:
            ras.execute("PARTY = {}; LEADER = nil; FireEvent('GROUP_ROSTER_UPDATE'); RunTimers()")
        if party:
            sync_all()
        levels.append(ras.eval("""(function()
          local S, seen = SF.Story, nil
          S.data = S.data or {}
          local real = S.Told
          S.Told = function(m, G, o, pick) seen = o.level; return real(m, G, o, pick) end
          SF.Refresh(); RunTimers()
          S.Told = real
          return seen
        end)()"""))
    check(levels == [19, 21], "the story goes by the lowest level in the group, alone by yours (%s)" % levels)


def group_pick_test(tug):
    print("\n15f) Group: a guide part someone picks is the group's")
    ras = make_player(tug, "PLAYER_NAME = 'Rasmus'")
    kal = make_player(tug, "PLAYER_NAME = 'Kalle'")
    players = {"Rasmus": ras, "Kalle": kal}
    for lua in players.values():
        lua.execute(LEVEL21 + "SF.Refresh(); RunTimers()")
    def sync_all():
        for _ in range(3):
            pump(players)
            for lua in players.values():
                lua.execute("SF.Refresh(); RunTimers()")
    def part(lua):
        return lua.eval("(function() return tostring(StigfinnarenChar.guideFrom) .. ' | ' .. tostring(SF.UI.GuideLineName(SF.result)) .. ' | ' .. (SF.result.current and SF.result.current.guide.name or '-') end)()")
    ras.execute("SF.PickGuide('24-25 Duskwood'); RunTimers()")   # picked before the group
    for lua in players.values():
        lua.execute("PARTY = { '%s' }; LEADER = 'Rasmus'; FireEvent('GROUP_ROSTER_UPDATE'); RunTimers()"
                    % ("Kalle" if lua is ras else "Rasmus"))
    sync_all()
    joined = part(kal)
    kal.execute("SF.PickGuide('30-31 Duskwood'); RunTimers()")   # anyone can pick
    sync_all()
    picked_r, picked_k = part(ras), part(kal)
    ras.execute("SF.PickGuide(nil); RunTimers()")
    sync_all()
    auto_k = kal.eval("StigfinnarenChar.guideFrom == nil")
    print("        Kalle after joining: %s / after Kalle's pick: Rasmus %s, Kalle %s" % (joined, picked_r, picked_k))
    check(joined.startswith("24-25 Duskwood"), "the leader's pick reaches someone who joins later")
    check(picked_r.startswith("30-31 Duskwood | 30-31 Duskwood") and picked_k.startswith("30-31 Duskwood | 30-31 Duskwood")
          and "20-22" not in picked_r + picked_k, "a pick in a group moves the whole group's route there")
    check(auto_k, "back to automatic: for everyone")


def prereq_test(tug):
    print("\n16) Prerequisites (worth the detour?), level requirements, TUG only, start mid-zone")
    lua = make_player(tug)
    g = lua.globals()
    lua.execute(LEVEL21 + "SF.Refresh(); RunTimers()" + PICK_ACCEPTS + FIND_Q)
    acc = list(g.ACC.values())
    check(len(acc) >= 6, "six quests to play with (%d)" % len(acc))
    a, b, c, d, e, f = acc[:6]

    # B needs A: fine, A is on the way -> B is taken after A is handed in
    lua.execute("QFIELDS[%d] = { preQuestSingle = { %d } }; RESYNC()" % (b, a))
    qb = lua.eval("(FINDQ(%d, 'QA'))" % b)
    check(qb.state == "todo" and qb.after is not None and qb.after[1] == a,
          "a follow-up is taken after the pre-quest is turned in (after = %s)" % (qb.after and list(qb.after.values())))
    ok = lua.eval("""(function()
      local _, sb = FINDQ(%d, 'QA')
      local _, sa = FINDQ(%d, 'QT')
      sa.todoQuests = sa.todoQuests or sa.quests
      local P = SF.Router.Plan({ queue = { sb, sa }, start = { wx = 0, wy = 0, inst = 0 },
        point = function(s) return { wx = (s == sb) and 1 or 50, wy = 0, inst = 0 } end,
        dist = function(p, q) return math.abs(p.wx - q.wx) end })
      return P.route[1] == sa
    end)()""" % (b, a))
    check(ok, "the route turns in the pre-quest first even if the follow-up is closer")

    # C needs a quest that is nowhere: can't be taken, and its later steps go too
    lua.execute("QFIELDS[%d] = { preQuestSingle = { 99999 } }; RESYNC()" % c)
    qc = lua.eval("(FINDQ(%d, 'QA'))" % c)
    qct = lua.eval("(FINDQ(%d, 'QT'))" % c)
    check(qc.state == "skip" and qc.reason.startswith("requires first"), "impossible quest is skipped: \"%s\"" % qc.reason)
    check(qct is None or qct.state == "skip", "...and its turn-in too")

    # E needs D, and D is gray: D is done anyway because it opens E
    lua.execute("QFIELDS[%d] = { questLevel = 5 }; QFIELDS[%d] = { preQuestSingle = { %d } }; RESYNC()" % (d, e, d))
    qd = lua.eval("(FINDQ(%d, 'QA'))" % d)
    qe = lua.eval("(FINDQ(%d, 'QA'))" % e)
    check(qd.state == "todo" and qd.unlocks, "gray pre-quest is done anyway: \"unlocks %s\"" % qd.unlocks)
    check(qe.state == "todo", "...so the follow-up can be taken")
    # worth running back for? Speed weighs the XP it opens against the time
    trade = lua.eval("""(function()
      local inGuide = {}
      for _, gd in ipairs(SF.guides) do for _, s in ipairs(gd.steps) do for _, q in ipairs(s.quests) do inGuide[q.id] = true end end end
      local cands = {}
      for _, id in ipairs(ACC) do if id ~= %d then cands[#cands + 1] = id end end
      local function judge(back)
        return SF.Speed.Evaluate({ candidates = cands, Game = SF.Game, player = SF.sync.player,
          pace = StigfinnarenChar.pace, speed = 7, inGuide = inGuide, decided = {},
          unlocks = function(id) if id == %d then return { %d } end end,
          backtrack = function(id) if id == %d then return back end end })[%d]
      end
      return judge(60), judge(20000)
    end)()""" % (e, d, e, d, d))
    check(trade[0] is False, "pre-quest nearby: worth doing (it counts the XP it unlocks)")
    check(isinstance(trade[1], str) and trade[1].startswith("not worth going back"), "pre-quest far away: \"%s\"" % trade[1])
    lua.execute("SF.Sync.Run(SF.guides, SF.Game, { later = {}, sticky = {}, avoid = { [%d] = 'x' } })" % d)
    qe = lua.eval("(FINDQ(%d, 'QA'))" % e)
    check(qe.state == "skip" and "not worth the detour" in qe.reason, "...then the follow-up is skipped: \"%s\"" % qe.reason)
    lua.execute("QFIELDS[%d] = { questLevel = 5 }; QFIELDS[%d] = nil; RESYNC()" % (d, e))
    check(lua.eval("(FINDQ(%d, 'QA'))" % d).state == "skip", "without a follow-up the gray quest is skipped as usual")

    # F needs level 24
    lua.execute("QFIELDS[%d] = { requiredLevel = 24 }; RESYNC()" % f)
    qf = lua.eval("(FINDQ(%d, 'QA'))" % f)
    check(qf.state == "todo" and qf.minLevel == 24, "quest that requires level 24 waits (minLevel %s)" % qf.minLevel)
    check(lua.eval("SF.result.current.todoQuests[1].id") != f or lua.eval("SF.result.current.kind") != "accept",
          "...and does not become the now step")

    # a quest in the log that TUG doesn't have
    lua.execute("""
      table.insert(QUESTLOG, { title = 'Hittad quest', level = 21, id = 40777,
                               objectives = { { 'Kobold slain: 2/8', 'monster', false } } })
      RESYNC()
      OFF = 0
      for _, list in ipairs({ SF.sync.queue, SF.sync.behindSteps }) do
        for _, s in ipairs(list) do for _, q in ipairs(s.todoQuests or {}) do if q.id == 40777 then OFF = OFF + 1 end end end
      end
    """)
    check(g.OFF == 0, "quests outside TUG become no steps (only TUG counts)")
    errors = [m for m in g.PRINTED.values() if "Error in" in m]
    check(not errors, "no errors" + ("" if not errors else ": " + errors[0]))

    # installed at level 30, in the middle of a zone
    lua = make_player(tug)
    g = lua.globals()
    lua.execute("""
      SF = ADDON_NS
      PLAYER.level = 30; PLAYER.xp = 20000; PLAYER.xpMax = 40000
      FireEvent('PLAYER_LOGIN')
      RunTimers()
      -- the fake Questie says level 21 for everything: give quests their TUG part's level
      for _, gd in ipairs(SF.guides) do
        for _, s in ipairs(gd.steps) do for _, q in ipairs(s.quests) do
          if not QFIELDS[q.id] then
            QFIELDS[q.id] = { questLevel = gd.minLevel + 1, requiredLevel = math.max(1, gd.minLevel - 3) }
          end
        end end
      end
      SF.Game.ClearQuestieCache()
      local half = false
      for _, gd in ipairs(SF.guides) do
        if gd.maxLevel <= 29 then
          for _, s in ipairs(gd.steps) do for _, q in ipairs(s.quests) do
            if gd.maxLevel <= 28 or half then COMPLETED[q.id] = true end
            half = not half
          end end
        end
      end
      QUESTLOG = { { title = 'Left from before', level = 27, id = 40778, objectives = {} , complete = true } }
      SF.Game.LoadCompleted(); SF.Refresh(); RunTimers()
      CUR = SF.result.current
    """)
    errors = [m for m in g.PRINTED.values() if "Error in" in m]
    check(not errors, "level 30 mid-zone: no errors" + ("" if not errors else ": " + errors[0]))
    cur = g.CUR
    check(cur is not None and 27 <= (cur.guide.minLevel or 0) <= 30 and cur.kind != "xp",
          "level 30: the now step is in the right part (%s: %s)" % (cur.guide.name if cur else "-", lua.eval("SF.Sync.Label(CUR, SF.Game)") if cur else "-"))
    check(g.ADDON_NS.UI.frame._shown, "the window is shown")


def group_prereq_test(tug):
    print("\n17) Group: pre-quests, sharing quests, catching up in quests and XP for the helper")
    # a TUG quest from an old part (Westfall) that neither has done
    pre = """
      function PRE_DONE()
        for _, gd in ipairs(SF.guides) do
          if gd.name:find('Westfall') then
            for _, s in ipairs(gd.steps) do for _, q in ipairs(s.quests) do
              if q.kind == 'QC' and not WQ then WQ = q.id end
            end end
          end
        end
        NOT_DONE = { [WQ] = true }
      end
    """
    ras = make_player(tug, "PLAYER_NAME = 'Rasmus'" + pre)
    kal = make_player(tug, "PLAYER_NAME = 'Kalle'; PLAYER.x = 0.45; PLAYER.y = 0.62" + pre)
    for lua in (ras, kal):
        lua.execute(LEVEL21 + "SF.Refresh(); RunTimers()" + PICK_ACCEPTS + FIND_Q)
    acc = list(ras.globals().ACC.values())
    b = acc[0]
    # Kalle found a pre-quest outside TUG that opens B; Rasmus never did it
    for lua in (ras, kal):
        lua.execute("QFIELDS[%d] = { preQuestSingle = { 40888 } }" % b)
    # Kalle still has it in his log
    kal.execute("""
      COMPLETED[40888] = true; SF.Game.LoadCompleted()
      QUESTLOG = { { title = 'Gammal quest', level = 21, id = WQ,
                     objectives = { { 'Kobold slain: 2/8', 'monster', false } } } }
    """)
    for lua in (ras, kal):
        lua.execute("RESYNC()")
    ras.execute("PARTY = { 'Kalle' }; LEADER = 'Rasmus'; FireEvent('GROUP_ROSTER_UPDATE'); RunTimers()")
    kal.execute("PARTY = { 'Rasmus' }; LEADER = 'Rasmus'; FireEvent('GROUP_ROSTER_UPDATE'); RunTimers()")
    players = {"Rasmus": ras, "Kalle": kal}

    def settle(n=3):
        for _ in range(n):
            pump(players)
            for lua in players.values():
                lua.execute("SF.Refresh(); RunTimers()")
        pump(players)
        for lua in players.values():
            lua.execute("SF.Replan(); RunTimers()")

    settle()
    for name, lua in players.items():
        errors = [m for m in lua.globals().PRINTED.values() if "Error in" in m]
        check(not errors, name + ": no errors" + ("" if not errors else ": " + errors[0]))
    check(ras.eval("(FINDQ(%d, 'QA'))" % b).state == "skip" and kal.eval("(FINDQ(%d, 'QA'))" % b).state == "todo",
          "Kalle's pre-quest unlocks a quest for Kalle, not for Rasmus")
    view = """
      local V = SF.Group.Build({ sync = SF.sync, me = '%s', stepById = SF.StepById,
        canTake = function(id) return SF.Game.CanTake(id, SF.sync.player.level) end })
    """
    res = ras.eval("""(function()
      %s
      local _, sb = FINDQ(%d, 'QA')
      local names = V.needers[sb] or {}
      local a = SF.Group.Annotate(sb, V, 'Rasmus', SF.Game)
      local _, lstep = FINDQ(WQ, 'QC')
      local ln = V.needers[lstep] or {}
      local la = SF.Group.Annotate(lstep, V, 'Rasmus', SF.Game)
      local hx = SF.Group.HelperXP(lstep, V, 'Rasmus', SF.Game, SF.XP, SF.sync.player)
      return table.concat(names, ','), a.blocked or '', table.concat(ln, ','), la.getFrom or '', hx
    end)()""" % (view % "Rasmus", b))
    who, blocked, lneed, getfrom, helper = res
    check(who == "Kalle" and blocked.startswith("requires first"), "Rasmus sees \"for Kalle\" and why: \"you: %s\"" % blocked)
    check(set(lneed.split(",")) == {"Rasmus", "Kalle"} and getfrom == "Kalle",
          "Kalle har en gammal TUG-quest Rasmus kan ta: \"be Kalle dela den\"")
    check(helper > 0, "Rasmus gets XP for kills on Kalle's quest (~%d XP for 6 kills)" % helper)
    share = kal.eval("""(function()
      %s
      local _, st = FINDQ(WQ, 'QC')
      local a = SF.Group.Annotate(st, V, 'Kalle', SF.Game)
      return a.share and table.concat(a.share.names, ',') or ''
    end)()""" % (view % "Kalle"))
    check(share == "Rasmus", "Kalle gets \"Share with Rasmus (click)\"")

    # same level, but Rasmus did a bunch of quests Kalle still has
    ras.execute("for i = 2, #ACC do COMPLETED[ACC[i]] = true end; SF.Game.LoadCompleted(); RESYNC()")
    settle(2)
    rt = ras.eval("SF.UI.suggCards[1]._shown and SF.UI.suggCards[1].title._text or ''")
    kt = kal.eval("SF.UI.suggCards[1]._shown and SF.UI.suggCards[1].title._text or ''")
    check("Kalle has" in rt and "quests" in rt, "same level but behind in quests, Rasmus gets the question: \"%s\"" % rt)
    check(kt.startswith("You have"), "Kalle gets the question: \"%s\"" % kt)
    ras.execute("SF.UI.onAnswer('catchup', true); RunTimers()")
    settle(2)
    first = ras.eval("""(function()
      %s
      local s = SF.result.current
      for _, n in ipairs(V.needers[s] or {}) do if n == 'Kalle' then return 'K' end end
      return 'R'
    end)()""" % (view % "Rasmus"))
    check(first == "K" and ras.eval("SF.UI.statusText") == "helping Kalle catch up", "after Yes: Kalle's quests first (%s)" % ras.eval("SF.UI.statusText"))


def qol_pure_test():
    print("\n18) Speed and QoL helpers (rewards, flights, quest clock, buttons, meeting up)")
    lua = new_lua()
    for f in ("Parser.lua", "XP.lua", "Speed.lua", "Clock.lua", "Auto.lua", "Buttons.lua", "Group.lua"):
        load_addon_file(lua, f)
    lua.execute("""
      local A = SF.Auto
      PICK_UP = A.PickReward({
        { index = 1, usable = true, equipLoc = 'INVTYPE_CHEST', ilvl = 20, equippedIlvl = 22, sell = 900 },
        { index = 2, usable = true, equipLoc = 'INVTYPE_FEET', ilvl = 24, equippedIlvl = 15, sell = 300 },
        { index = 3, usable = false, equipLoc = 'INVTYPE_HEAD', ilvl = 30, equippedIlvl = 0, sell = 2000 } })
      PICK_SELL = A.PickReward({
        { index = 1, usable = true, equipLoc = 'INVTYPE_CHEST', ilvl = 20, equippedIlvl = 22, sell = 900 },
        { index = 2, usable = false, equipLoc = 'INVTYPE_HEAD', ilvl = 30, equippedIlvl = 0, sell = 2000 },
        { index = 3, usable = true, equipLoc = '', ilvl = 25, equippedIlvl = 0, sell = 50 } })
      TAXI1 = A.MatchTaxi('Lakeshire', { 'Stormwind, Elwynn', 'Lakeshire, Redridge', 'Sentinel Hill, Westfall' })
      TAXI2 = A.MatchTaxi('Sentinel Hill, Westfall', { 'Stormwind, Elwynn', 'Lakeshire, Redridge', 'Sentinel Hill, Westfall' })
      TAXI3 = A.MatchTaxi('Booty Bay', { 'Stormwind, Elwynn' })
      MONEY1, MONEY2 = A.Money(12345), A.Money(0)

      -- quest clock: two quests on one step share the time; a short one is no measurement
      local CK = SF.Clock
      CLOCK, TIMES = {}, {}
      local step = { todoQuests = { { id = 1 }, { id = 2 } } }
      for _ = 1, 120 do CK.Tick(CLOCK, step, true, 1) end
      CK.Tick(CLOCK, step, false, 1000)                 -- afk / flying: nothing
      CK.Tick(CLOCK, { todoQuests = { { id = 3 } } }, true, 5)
      SECS1 = CK.Finish(CLOCK, TIMES, 1)
      CK.Finish(CLOCK, TIMES, 3)
      CLOCK[1] = 300; CK.Finish(CLOCK, TIMES, 1)
      MEAS1, MEAS3 = CK.Measured(TIMES, 1), CK.Measured(TIMES, 3)

      -- Speed: a measured quest uses the real time instead of the estimate
      local Game = { Questie = function() return nil end, LogQuest = function() return nil end,
                     IsCompleted = function() return false end, QuestLevel = function() return 21 end }
      local o = { Game = Game, player = { level = 21 }, speed = 7, detour = function() return 900 end }
      SF.XP.QuestXP = SF.XP.QuestXP or function() return 1000 end
      local _, est = SF.Speed.Value(500, o)
      o.measured = function(id) return 60 end
      local _, real = SF.Speed.Value(500, o)
      EST, REAL = est, real

      -- buttons
      local G2 = {
        Questie = function(id, f)
          if id == 7 and f == 'sourceItemId' then return 5001 end
          if id == 8 and f == 'requiredSourceItems' then return { 5002 } end
          if f == 'objectives' then
            if id == 9 then return { { { 100 }, { 101 } } } end
            if id == 10 then return { nil, nil, { { 6001 } } } end
          end
        end,
        ItemCount = function(id) return (id == 5001 or id == 5002) and 1 or 0 end,
        ItemUsable = function(id) return id == 5002 end,
        Npc = function(id, f) return ({ [100] = 'Murloc Raider', [101] = 'Murloc Hunter', [200] = 'Gnoll Brute', [300] = 'Tide Crab' })[id] end,
        Item = function(id, f)
          if f == 'name' then return 'Crab Claw' end
          if f == 'npcDrops' then return { 300 } end
        end,
        LogQuest = function(id)
          if id == 9 then return { objectives = { { text = 'Murloc Raider slain: 8/8', done = true },
                                                   { text = 'Murloc Hunter slain: 2/6', done = false } } } end
        end,
      }
      ITEM1 = B and nil
      local B = SF.Buttons
      ITEM_A = B.ItemFor({ { kind = 'do', quests = { { id = 7 } } }, { kind = 'do', quests = { { id = 8 } } } }, G2)
      ITEM_B = B.ItemFor({ { kind = 'goto', quests = {} } }, G2)
      TARGET_TAR = B.TargetFor({ kind = 'do', targets = { 200 }, quests = { { id = 9 } } }, G2)
      TARGET_OBJ = B.TargetFor({ kind = 'do', quests = { { id = 9 } } }, G2)
      TARGET_DROP = B.TargetFor({ kind = 'do', quests = { { id = 10 } } }, G2)
      TARGET_NONE = B.TargetFor({ kind = 'turnin', quests = { { id = 9 } } }, G2)

      -- TUG's [TAR] tag is read
      local g = SF.Parser.ParseGuide('[N 20-22 Test]\\n[QC123] Kill murlocs [TAR4567]\\n', 1)
      TAR = g.steps[1].targets and g.steps[1].targets[1]

      -- meeting up
      local GP = SF.Group
      local function d(a, b) if a.inst ~= b.inst then return nil end return math.abs(a.wx - b.wx) end
      local step = { wx = 0, inst = 0 }
      MEET_AWAY = GP.Meet({ pos = { wx = 1500, inst = 0 } }, { { name = 'Kalle', pos = { wx = 50, inst = 0 } } }, step, d)
      MEET_THERE = GP.Meet({ pos = { wx = 20, inst = 0 } }, { { name = 'Kalle', pos = { wx = 1500, inst = 0 } } }, step, d)
      MEET_TOGETHER = GP.Meet({ pos = { wx = 900, inst = 0 } }, { { name = 'Kalle', pos = { wx = 1000, inst = 0 } } }, step, d)
      MEET_ZONE = GP.Meet({ pos = { wx = 900, inst = 1 } }, { { name = 'Kalle', pos = { wx = 10, inst = 0 } } }, step, d)
      local s = GP.EncodeState({ level = 21, xp = 5, xpMax = 10 }, { wx = 1, wy = 2, inst = 0 }, 'Redridge Mountains')
      STATE_ZONE = GP.DecodeState(s).zone
    """)
    g = lua.globals()
    check(g.PICK_UP.index == 2 and g.PICK_UP.upgrade is True,
          "reward: a usable upgrade is found and left to you (not the unusable or lower one)")
    check(g.PICK_SELL.index == 2 and g.PICK_SELL.upgrade is False,
          "reward: no upgrade, so the one that sells for the most is taken")
    check(g.TAXI1 == 2 and g.TAXI2 == 3 and g.TAXI3 is None, "flight: TUG's place name finds the right flight point")
    check(g.MONEY1 == "1g 23s 45c" and g.MONEY2 == "0c", "money is shown as gold/silver/copper (%s)" % g.MONEY1)
    check(abs(g.SECS1 - 60) < 0.01, "quest clock: a step with two quests splits the time (%.0f s each)" % g.SECS1)
    check(g.MEAS3 is None, "quest clock: a few seconds is not a measurement, afk/flying is not counted")
    check(abs(g.MEAS1 - (60 * 0.6 + 300 * 0.4)) < 0.01, "quest clock: new runs are blended in (%.0f s)" % g.MEAS1)
    check(g.REAL < g.EST, "Speed uses the measured time instead of the estimate (%.0f s vs %.0f s)" % (g.REAL, g.EST))
    check(g.ITEM_A == 5002 and g.ITEM_B is None, "quest item: only an item you carry that has a Use: effect")
    check(g.TARGET_TAR == "Gnoll Brute", "target: TUG's [TAR] tag comes first")
    check(g.TARGET_OBJ == "Murloc Hunter", "target: the mob of the first objective that isn't done")
    check(g.TARGET_DROP == "Tide Crab" and g.TARGET_NONE is None, "target: a mob that drops the objective item; none for a turn-in")
    check(g.TAR == 4567, "TUG [TAR] tags are read")
    check(g.MEET_AWAY is not None and list(g.MEET_AWAY.there.values()) == ["Kalle"] and g.MEET_AWAY.dist == 1500,
          "meet up: split group, Kalle is at the next step, you are 1500 yd away")
    check(g.MEET_THERE is None and g.MEET_TOGETHER is None, "meet up: nothing when you are there, or the group is together")
    check(g.MEET_ZONE is not None and g.MEET_ZONE.dist is None, "meet up: you are in another zone")
    check(g.STATE_ZONE == "Redridge Mountains", "the zone name is sent to the group")


def qol_game_test(tug):
    print("\n19) Speed and QoL in the fake WoW (auto quests, rewards, flights, vendor, buttons, clock)")
    lua = make_player(tug)
    g = lua.globals()
    lua.execute(LEVEL21 + """
      QUESTLOG = { { title = 'Underbelly Blues', level = 21, id = 40001, xp = 1650,
                     objectives = { { 'Blackrock Grunt slain: 3/10', 'monster', false } } } }
      SF.Refresh()
      RunTimers()
      -- a quest the route wants, one it doesn't (TUG, but already done), one outside TUG
      for id in pairs(SF.Auto.take) do WANT = WANT and math.min(WANT, id) or id end
      for id in pairs(SF.Auto.inGuide) do if not SF.Auto.take[id] and COMPLETED[id] then DONE_ID = id; break end end
      DIALOG = { id = WANT }; FireEvent('QUEST_DETAIL')
      DIALOG = { id = DONE_ID }; FireEvent('QUEST_DETAIL')
      DIALOG = { id = 99999 }; FireEvent('QUEST_DETAIL')
      SHIFT = true; DIALOG = { id = WANT }; FireEvent('QUEST_DETAIL'); SHIFT = false
      ACCEPTS = table.concat(DID, ','); DID = {}

      DIALOG = { id = DONE_ID, completable = true }; FireEvent('QUEST_PROGRESS')
      DIALOG = { id = 99999, completable = true }; FireEvent('QUEST_PROGRESS')
      DIALOG = { id = DONE_ID, choices = {} }; FireEvent('QUEST_COMPLETE')
      HANDIN = table.concat(DID, ','); DID = {}

      -- rewards: nothing better than what you wear -> the one that sells best
      EQUIPPED = { [5] = 'chest:old', [8] = 'feet:old' }
      ITEMINFO['chest:old'] = { name = 'Old Vest', ilvl = 25 }
      ITEMINFO['feet:old'] = { name = 'Old Boots', ilvl = 25 }
      ITEMINFO['r1'] = { name = 'Vest', ilvl = 20, equipLoc = 'INVTYPE_CHEST', sell = 500 }
      ITEMINFO['r2'] = { name = 'Boots', ilvl = 21, equipLoc = 'INVTYPE_FEET', sell = 800 }
      DIALOG = { id = DONE_ID, choices = { { name = 'Vest', usable = true, link = 'r1' }, { name = 'Boots', usable = true, link = 'r2' } } }
      FireEvent('QUEST_COMPLETE')
      REWARD_SELL = table.concat(DID, ','); DID = {}
      ITEMINFO['r2'].ilvl = 30
      FireEvent('QUEST_COMPLETE')
      REWARD_UPGRADE = table.concat(DID, ','); DID = {}

      -- gossip: hand in first, then take
      GOSSIP = { active = { { questID = DONE_ID, title = 'x', isComplete = true } }, available = { { questID = WANT, title = 'y' } } }
      FireEvent('GOSSIP_SHOW')
      GOSSIP.active = {}
      FireEvent('GOSSIP_SHOW')
      GOSSIPS = table.concat(DID, ','); DID = {}

      -- flight master on a "Fly to" step
      SF.result.current = { kind = 'fly', fly = 'Lakeshire', quests = {} }
      TAXI = { { 'Stormwind, Elwynn', 'REACHABLE' }, { 'Lakeshire, Redridge', 'REACHABLE' } }
      FireEvent('TAXIMAP_OPENED')
      FLIGHT = table.concat(DID, ','); DID = {}

      -- vendor: grays sold, repaired; bags almost full warns once and shows a chip
      ITEMINFO['gray1'] = { name = 'Broken Fang', sell = 15 }
      ITEMINFO['gray2'] = { name = 'Torn Cloth', sell = 0 }
      BAGS[0] = { [1] = { 0, 'gray1', 3 }, [2] = { 0, 'gray2', 1 }, [3] = { 1, 'white', 1 } }
      for k = 4, 14 do BAGS[0][k] = { 1, 'white', 1 } end
      FireEvent('BAG_UPDATE_DELAYED'); FireEvent('BAG_UPDATE_DELAYED'); RunTimers()
      SF.Refresh(); RunTimers()
      BAG_CHIP = false
      for _, c in ipairs(SF.UI.card.chipPool) do if c._shown and c.text._text:find('bags: 2 free') then BAG_CHIP = true end end
      REPAIR = 2500
      FireEvent('MERCHANT_SHOW')
      VENDOR = table.concat(DID, ','); DID = {}
    """)
    check(g.WANT is not None and g.ACCEPTS == "accept:%d" % g.WANT,
          "auto accept: only the quest the route wants; done, non-TUG and Shift are left alone (%s)" % g.ACCEPTS)
    check(g.HANDIN == "complete:%d,reward:0" % g.DONE_ID, "auto turn-in: TUG quests are handed in, others are not (%s)" % g.HANDIN)
    check(g.REWARD_SELL == "reward:2", "reward: nothing beats your gear, so the one that sells best is taken")
    check(g.REWARD_UPGRADE == "", "reward: an upgrade is left for you to pick")
    check(any("looks like an upgrade" in m for m in g.PRINTED.values()), "...and the chat says which one")
    check(g.GOSSIPS == "gossip-active:%d,gossip-available:%d" % (g.DONE_ID, g.WANT), "gossip: hand in first, then take")
    check(g.FLIGHT == "taxi:Lakeshire, Redridge", "flight master: flies to the step's place (%s)" % g.FLIGHT)
    warns = [m for m in g.PRINTED.values() if "Bags almost full" in m]
    check(len(warns) == 1, "bags almost full: one warning in chat (%d)" % len(warns))
    check(g.BAG_CHIP, "bags almost full: a chip on the now card")
    check(g.VENDOR == "sell:gray1,repair:2500", "vendor: grays with a value sold, then repaired (%s)" % g.VENDOR)
    check(any("Sold 1 gray item for 45c, repaired for 25s" in m for m in g.PRINTED.values()), "vendor: one line in chat")

    lua.execute("""
      BAGS[0] = {}; FireEvent('BAG_UPDATE_DELAYED')
      SF.Refresh(); RunTimers()
      -- buttons: the current quest needs an item you carry, and has a kill objective
      CUR = SF.result.current
      local qid = CUR and CUR.quests[1] and CUR.quests[1].id
      CURQ = qid
      if qid then QFIELDS[qid] = { sourceItemId = 7001 } end
      ITEMS[7001] = 1; USABLE[7001] = 'Use'
      SF.Game.ClearQuestieCache()
      SF.Replan(); RunTimers()
      IB, TB = SF.Buttons.item, SF.Buttons.target
      ITEM_ATTR = IB:GetAttribute('item')
      ITEM_SHOWN = IB._shown
      TARGET_ON_ACCEPT = TB._shown
      -- a "do" step whose objective is to kill Blackrock Grunts
      local doStep
      for _, s in ipairs(SF.result.upcoming) do if s.kind == 'do' and not doStep then doStep = s end end
      if doStep then
        QFIELDS[doStep.quests[1].id] = { objectives = { { { 90002 } } } }
        SF.Game.ClearQuestieCache()
        SF.Buttons.Update(doStep, {})
      end
      TARGET_TEXT = TB:GetAttribute('macrotext')
      TARGET_SHOWN = TB._shown
      -- the clock runs while you play the step, and is stored at turn-in
      PLAYER.x = PLAYER.x + 0.01; RunTickers(30)
      CLOCKED = qid and StigfinnarenChar.clock[qid] or 0
      if qid then
        StigfinnarenChar.clock[qid] = 240
        FireEvent('QUEST_TURNED_IN', qid); RunTimers()
        MEASURED = StigfinnarenDB.questTimes[qid] and StigfinnarenDB.questTimes[qid].secs
      end
      -- a step gets done: sound + flash
      SOUNDS = {}
      local before = SF.result.current
      if before then StigfinnarenChar.later[before.quests[1].id] = nil; for _, q in ipairs(before.quests) do COMPLETED[q.id] = true end end
      SF.Game.LoadCompleted(); SF.Refresh(); RunTimers()
      for _, cmd in ipairs({'auto', 'auto', 'fly', 'fly', 'vendor', 'vendor', 'buttons', 'buttons', 'sound', 'sound'}) do
        SlashCmdList.STIGFINNAREN(cmd)
      end
      SF.ToggleWindow(); SF.ToggleWindow(); SF.LaterNow(); RunTimers()
    """)
    check(g.CURQ is not None and g.ITEM_SHOWN and g.ITEM_ATTR == "item:7001",
          "quest item button: shows the item for the current quest (%s)" % g.ITEM_ATTR)
    check(not g.TARGET_ON_ACCEPT and g.TARGET_SHOWN and (g.TARGET_TEXT or "").endswith("/target Blackrock Grunt"),
          "target button: hidden on an accept step, the objective mob on a do step (%s)" % (g.TARGET_TEXT or "").replace("\n", " | "))
    check(g.CLOCKED >= 25, "quest clock counts while you play (%.0f s)" % g.CLOCKED)
    check(g.MEASURED == 240, "quest clock: stored per account at turn-in (%s s)" % g.MEASURED)
    check(len(list(g.SOUNDS.values())) >= 1, "a sound when a step is done")
    errors = [m for m in g.PRINTED.values() if "Error in" in m]
    check(not errors, "the new /sf commands and key bindings run without errors" + ("" if not errors else ": " + errors[0]))
    bindings = read(os.path.join(ADDON, "Bindings.xml"))
    check("CLICK StigfinnarenItemButton:LeftButton" in bindings and "STIGFINNAREN_LATER" in bindings,
          "Bindings.xml: window, Later, quest item and target can be bound to keys")


def options_test(tug):
    print("\n20) Options page and minimap icon")
    lua = make_player(tug)
    g = lua.globals()
    lua.execute(LEVEL21 + """
      SF.Refresh(); RunTimers()
      O = SF.Options
      CAT = SETTINGS.categories[1]
      NCHECK = 0
      for _, r in ipairs(REGIONS) do if r._kind == 'CheckButton' and r._parent == SF.Options.panel and r.key then NCHECK = NCHECK + 1 end end
      O.panel._scripts.OnShow(O.panel)
      -- untick "Accept and turn in" and "Arrow" on the page
      for _, r in ipairs(REGIONS) do
        if r._kind == 'CheckButton' and r._parent == SF.Options.panel and (r.key == 'auto' or r.key == 'arrow') then
          r:SetChecked(false); r:Click()
        end
      end
      AUTO_OFF, ARROW_OFF = StigfinnarenDB.auto, StigfinnarenDB.arrow
      SlashCmdList.STIGFINNAREN('auto')
      AUTO_BOX = nil
      for _, r in ipairs(REGIONS) do if r._kind == 'CheckButton' and r._parent == SF.Options.panel and r.key == 'auto' then AUTO_BOX = r._checked end end
      SlashCmdList.STIGFINNAREN('options')
      -- minimap icon: registered with LibDBIcon, clicks, tooltip, hide/show
      ICON = DBICON.registered['Stigfinnaren']
      ICON.OnClick(nil, 'LeftButton'); HIDDEN_AFTER_CLICK = StigfinnarenDB.hidden
      ICON.OnClick(nil, 'LeftButton'); SHOWN_AGAIN = not StigfinnarenDB.hidden
      SETTINGS.opened = nil
      ICON.OnClick(nil, 'RightButton'); OPENED_BY_ICON = SETTINGS.opened
      SHIFT = true; ICON.OnClick(nil, 'LeftButton'); SHIFT = false; COMPACT_BY_ICON = StigfinnarenDB.compact
      ICON.OnClick(nil, 'LeftButton') ; ICON.OnClick(nil, 'LeftButton')
      SHIFT = true; ICON.OnClick(nil, 'LeftButton'); SHIFT = false
      local lines = {}
      local tt = { AddLine = function(_, t) lines[#lines + 1] = t end }
      ICON.OnTooltipShow(tt)
      TIP = table.concat(lines, ' | ')
      SlashCmdList.STIGFINNAREN('minimap'); ICON_HIDDEN = DBICON.shown['Stigfinnaren'] == false and StigfinnarenDB.minimapIcon.hide
      SlashCmdList.STIGFINNAREN('minimap')
    """)
    check(g.CAT is not None and g.CAT.name == "Stigfinnaren", "options page is registered under AddOns")
    check(g.NCHECK == 31, "options page has a switch for every setting (%d)" % g.NCHECK)
    check(g.AUTO_OFF is False and g.ARROW_OFF is False, "unticking a switch turns that part off")
    check(g.AUTO_BOX is True, "a /sf command updates the switch on the page")
    check(g.SETTINGS.opened == "Stigfinnaren", "/sf options opens the page")
    check(g.ICON is not None and g.ICON.icon and g.ICON.type == "launcher", "minimap icon is registered with LibDBIcon (like the other addons)")
    check(g.HIDDEN_AFTER_CLICK is True and g.SHOWN_AGAIN, "icon left-click hides and shows the window")
    check(g.OPENED_BY_ICON == "Stigfinnaren", "icon right-click opens the options")
    check(g.COMPACT_BY_ICON is True, "icon Shift-click switches to one-line mode")
    check(g.TIP.startswith("Stigfinnaren | Now: ") and "Right-click: options" in g.TIP, "icon tooltip: current step and clicks")
    check(g.ICON_HIDDEN is True and g.DBICON.shown["Stigfinnaren"] is True, "/sf minimap hides and shows the icon")
    errors = [m for m in g.PRINTED.values() if "Error in" in m]
    check(not errors, "options and icon without errors" + ("" if not errors else ": " + errors[0]))

    lua = make_player(tug, "NO_DBI = true")
    g = lua.globals()
    lua.execute(LEVEL21 + "SF.Refresh(); RunTimers()")
    check(lua.eval("StigfinnarenMinimapButton ~= nil and StigfinnarenMinimapButton._shown and StigfinnarenMinimapButton._parent == Minimap"),
          "without LibDBIcon: an own button on the minimap")


def describe(lua, result):
    cur = result.current
    if not cur:
        return "(no current step)"
    label = lua.eval("function(s) return SF.Sync.Label(s, GAME) end")(cur)
    return "%s  [%s, rad %d]" % (label, cur.guide.name, cur.index)


def run(lua, opts_lua):
    lua.execute("GAME = MakeGame(" + opts_lua + ")")
    lua.execute("RESULT = SF.Sync.Run(GUIDES, GAME, STORE or { later = {}, sticky = {} })")
    return lua.globals().RESULT


def chores_pure_test():
    print("\n21) Chores: gray quests, flight paths, hearthstone, trainer, supplies, quest items, session, tracker")
    lua = new_lua()
    load_addon_file(lua, "Chores.lua")
    lua.execute("""
      local C = SF.Chores
      local Game = {
        QuestLevel = function(id) return 10 end, QuestName = function(id) return 'Q' .. id end,
        IsGray = function(ql, pl) return ql < pl - 7 end,
        IsCompleted = function(id) return DONE[id] == true end,
        LogQuest = function(id) return LOG[id] end,
        Questie = function(id, field)
          if id == 500 and field == 'sourceItemId' then return 7777 end
          if id == 501 and field == 'objectives' then return { {}, {}, { { 8888 } } } end
          return nil
        end,
      }
      DONE, LOG = { [500] = true, [501] = true }, {}

      -- gray quests: finished ones, kept ones and rescued ones stay
      local log = {
        [1] = { title = 'Old Gray', level = 9, complete = false },
        [2] = { title = 'Old Done', level = 9, complete = true },
        [3] = { title = 'Fresh', level = 20, complete = false },
        [4] = { title = 'Kept', level = 8, complete = false },
        [5] = { title = 'Opens More', level = 8, complete = false },
      }
      local ab = C.AbandonList(log, 21, Game, { [4] = true }, { [5] = {} })
      ABANDON = #ab == 1 and ab[1].id == 1

      -- flight paths: the closest unknown flight master within 300 yd
      local function dist(a, b) return math.sqrt((a.wx - b.wx) ^ 2 + (a.wy - b.wy) ^ 2) end
      local here = { wx = 0, wy = 0, inst = 0 }
      local masters = {
        { id = 1, name = 'Far', points = { { wx = 400, wy = 0 } } },
        { id = 2, name = 'Known', points = { { wx = 100, wy = 0 } } },
        { id = 3, name = 'New', points = { { wx = 0, wy = 200 } } },
      }
      local known = { { wx = 150, wy = 0 } }
      local fp = C.NewFlightMaster(here, masters, known, dist, {})
      FP_NEW = fp and fp.name == 'New' and math.floor(fp.dist) == 200
      FP_IGNORED = C.NewFlightMaster(here, masters, known, dist, { [3] = true }) == nil
      FP_FLAG = C.IsFlightMaster(8192 + 2) and C.IsFlightMaster(8192) and not C.IsFlightMaster(2)

      -- hearthstone: the target is the last "Set hearth" before the hearth step
      local g = { steps = {} }
      local function st(kind, zone)
        local s = { kind = kind, guide = g, index = #g.steps + 1, loc = zone and { zone = zone } }
        g.steps[#g.steps + 1] = s
        return s
      end
      st('sethearth', 'Elwynn Forest'); st('do'); local set = st('sethearth', 'Redridge Mountains'); st('do')
      local hs = st('hearth')
      HEARTH_TARGET = C.HearthTarget(hs)
      local w = C.HearthWarning({ g.steps[4], hs }, { zone = 'Elwynn Forest' })
      HEARTH_WARN = w and w.want == 'Redridge Mountains' and w.now == 'Elwynn Forest'
      HEARTH_OK = C.HearthWarning({ hs }, { zone = 'Redridge Mountains' }) == nil
      HEARTH_SETFIRST = C.HearthWarning({ set, hs }, { zone = 'Elwynn Forest' }) == nil
      HEARTH_UNKNOWN = C.HearthWarning({ hs }, { name = 'Somewhere' }) == nil
      HEARTH_SET = C.HearthSet(set, { zone = 'Redridge Mountains' }) and not C.HearthSet(set, { zone = 'Elwynn Forest' })
      BINDER = C.BinderOption({ { name = 'Gossip', icon = 132053, gossipOptionID = 1 },
                                { name = 'Inn', icon = 132052, gossipOptionID = 77 } })

      TRAINER = C.TrainerDue(22, 20) and C.TrainerDue(22, 21) and not C.TrainerDue(21, 20)
                and not C.TrainerDue(22, 22) and not C.TrainerDue(22, nil)

      -- supplies
      KINDS = table.concat({ C.SupplyKind('Food'), C.SupplyKind('Drink'), C.SupplyKind('Refreshment'),
        C.SupplyKind(nil, 6, 2), C.SupplyKind(nil, 6, 3), tostring(C.SupplyKind('Bandage', 0, 7)) }, ',')
      AMMO = table.concat({ C.AmmoFor(2, 2), C.AmmoFor(2, 18), C.AmmoFor(2, 3), tostring(C.AmmoFor(2, 7)) }, ',')
      local needs = C.Needs(true, 'arrow')
      local have = C.Count({ { kind = 'food', count = 3 }, { kind = 'both', count = 2 },
                             { kind = 'drink', count = 30, minLevel = 45 }, { kind = 'arrow', count = 150 },
                             { kind = 'bullet', count = 999 } }, needs, 21)
      COUNT = have.food == 5 and have.drink == 2 and have.ammo == 150
      local low = C.Low(have, needs, 21)
      LOW = #low == 2 and low[1].kind == 'drink' and low[2].kind == 'ammo'
      LOW_YOUNG = #C.Low(have, needs, 3) == 0
      local offers = {
        { index = 1, kind = 'food', minLevel = 5, price = 25, lot = 1, maxStack = 20 },
        { index = 2, kind = 'food', minLevel = 15, price = 200, lot = 1, maxStack = 20 },
        { index = 3, kind = 'drink', minLevel = 15, price = 200, lot = 1, maxStack = 20 },
        { index = 4, kind = 'drink', minLevel = 35, price = 400, lot = 1, maxStack = 20 },
        { index = 5, kind = 'arrow', price = 10, lot = 200, maxStack = 200 },
      }
      local buy = C.Shopping({ have = { food = 12, drink = 0, ammo = 150 }, needs = needs, level = 21,
                               money = 100000, offers = offers })
      local got = {}
      for _, b in ipairs(buy) do got[#got + 1] = b.index .. 'x' .. b.count end
      SHOP = table.concat(got, ',')              -- food 12 >= 10: no; best drink you can use; 5 lots of arrows
      local poor = C.Shopping({ have = { food = 0, drink = 0, ammo = 0 }, needs = needs, level = 21,
                                money = 2000, offers = offers })
      local spent = 0
      for _, b in ipairs(poor) do spent = spent + b.cost end
      BUDGET = spent <= 500 and spent > 0

      -- old quest items: class 12 only, all their quests done, none in the log
      local map = C.ItemQuests({ [500] = true, [501] = true, [502] = true }, Game)
      local items = {
        { id = 7777, classID = 12 }, { id = 8888, classID = 12 }, { id = 9999, classID = 12 },
        { id = 7777, classID = 0 }, { id = 4444, classID = 12 },
      }
      local left = C.Leftovers(items, map, Game, function(id) return id == 4444 and 503 or nil end)
      local ids = {}
      for _, it in ipairs(left) do ids[#ids + 1] = it.id end
      LEFT = table.concat(ids, ',')
      LOG[501] = { title = 'again' }
      LEFT_INLOG = #C.Leftovers({ { id = 8888, classID = 12 } }, map, Game) == 0
      DONE[503] = true
      LEFT_START = #C.Leftovers({ { id = 4444, classID = 12 } }, map, Game, function() return 503 end) == 1

      SESSION = C.SessionText({ secs = 4800, xp = 45300, levelFrom = 20, levelTo = 22, quests = 18, steps = 41 })
      SESSION_SHORT = C.SessionText({ secs = 120, xp = 0, levelFrom = 20, levelTo = 20, quests = 1, steps = 0 })

      -- tracker: the next steps' quests that are in the log, at most 5, in order
      LOG = { [11] = {}, [12] = {}, [13] = {}, [14] = {}, [15] = {}, [16] = {}, [17] = {} }
      local steps = { { todoQuests = { { id = 11 }, { id = 99 } } }, { quests = { { id = 12 }, { id = 11 } } },
                      { todoQuests = { { id = 13 }, { id = 14 }, { id = 15 }, { id = 16 } } } }
      WATCH = table.concat(C.WatchList(steps, Game), ',')

      CARDS = {}
      for _, c in ipairs(C.Cards({ abandon = ab, fp = fp, hearth = w, trainer = true, level = 22,
                                   zone = 'Ironforge', low = low, buys = true,
                                   leftovers = { { id = 1, name = 'Old Letter' } } })) do
        CARDS[#CARDS + 1] = c.id .. ':' .. c.kind .. ':' .. c.title .. ' / ' .. c.text
      end
      CARDS = table.concat(CARDS, ' | ')
    """)
    g = lua.globals()
    check(g.ABANDON, "gray quests: offers only unfinished gray ones (not kept, not ones that open better quests)")
    check(g.FP_NEW and g.FP_IGNORED and g.FP_FLAG, "flight paths: closest unknown flight master within 300 yd; known and ignored ones stay quiet")
    check(g.HEARTH_TARGET == "Redridge Mountains", "hearth: the target is the last \"Set hearth\" before it (%s)" % g.HEARTH_TARGET)
    check(g.HEARTH_WARN and g.HEARTH_OK and g.HEARTH_SETFIRST and g.HEARTH_UNKNOWN,
          "hearth: warns only when set elsewhere (not when a \"Set hearth\" comes first or the place is unknown)")
    check(g.HEARTH_SET and g.BINDER == 77, "hearth: \"Set hearth\" is done when already set there; finds the innkeeper's option")
    check(g.TRAINER, "trainer: due at even levels above the last visit")
    check(g.KINDS == "food,drink,both,arrow,bullet,nil" and g.AMMO == "arrow,arrow,bullet,nil", "supplies: food, drink, ammo by item (%s / %s)" % (g.KINDS, g.AMMO))
    check(g.COUNT and g.LOW and g.LOW_YOUNG, "supplies: counts what you can use, warns when low (not before level 6)")
    check(g.SHOP == "3x20,5x1000", "supplies: buys below half the target, best usable item, up to the target (%s)" % g.SHOP)
    check(g.BUDGET, "supplies: never more than a quarter of your money")
    check(g.LEFT == "7777,8888" and g.LEFT_INLOG and g.LEFT_START,
          "quest items: only quest items whose quests are all done and not in the log (%s)" % g.LEFT)
    print("        " + g.SESSION)
    check("1 h 20 min" in g.SESSION and "45 300 XP" in g.SESSION.replace(",", " ") or "45" in g.SESSION,
          "session: time, XP, levels, quests, steps")
    check("level 20 -> 22" in g.SESSION and "18 quests" in g.SESSION and "XP/hour" in g.SESSION
          and "level" not in g.SESSION_SHORT and "1 quest," in g.SESSION_SHORT, "session: levels only when gained, rate only after 5 min")
    check(g.WATCH == "11,12,13,14,15", "tracker: the next steps' quests in the log, at most 5 (%s)" % g.WATCH)
    print("        " + g.CARDS.replace(" | ", "\n        "))
    check(all(k in g.CARDS for k in ("abandon:ask", "fp:chore", "hearth:chore", "trainer:chore", "supplies:chore", "items:ask"))
          and "your trainer is here" in g.CARDS, "cards for every chore (Yes/No for abandon and delete)")


def chores_game_test(tug):
    print("\n22) Chores in the fake WoW")
    lua = make_player(tug)
    g = lua.globals()
    lua.execute(LEVEL21 + """
      SF.Refresh(); RunTimers()
      local function cards()
        local t = {}
        for _, c in ipairs(SF.UI.suggCards) do if c._shown then t[#t + 1] = c.title._text end end
        return table.concat(t, ' | ')
      end
      DID = {}

      -- 1) a gray quest in the log: a card, Yes abandons it
      table.insert(QUESTLOG, { title = 'Lost Gray', level = 9, id = 40991, objectives = { { 'x: 0/5', 'monster', false } } })
      SF.Refresh(); RunTimers()
      CARD_ABANDON = cards()
      SF.UI.onAnswer('abandon', true); RunTimers()
      ABANDONED = table.concat(DID, ','); DID = {}
      STILL = false
      for _, q in ipairs(QUESTLOG) do if q.id == 40991 then STILL = true end end

      -- 2) a flight master next to you that you don't know; then the flight map
      local px, py = PLAYER.x * 100, PLAYER.y * 100
      NFIELDS[90006] = { npcFlags = 8192 + 2, friendlyToFaction = 'A', name = 'Ariena Stormfeather',
                         spawns = { [44] = { { px + 3, py } } } }
      NFIELDS[90007] = { npcFlags = 8192, friendlyToFaction = 'H', name = 'Horde Flyer', spawns = { [44] = { { px, py + 1 } } } }
      SF.Chores.flightMasters = nil
      SF.Chores.ScanFlightMasters({ ids = { 90001, 90006, 90007 }, get = SF.Game.NpcRaw, faction = 'Alliance',
                                    after = function(f) f() end })
      SF.Replan(); RunTimers()
      CARD_FP = cards()
      TAXI = { { 'Lakeshire, Redridge', 'CURRENT', PLAYER.x + 0.02, PLAYER.y } }
      FireEvent('TAXIMAP_OPENED'); RunTimers()
      SF.Replan(); RunTimers()
      CARD_FP_AFTER = cards()
      DID = {}

      -- 3) "Set hearth": the innkeeper binds you
      local real = SF.result.current
      SF.result.current = { kind = 'sethearth', loc = { zone = 'Redridge Mountains' }, quests = {} }
      GOSSIP = { active = {}, available = {}, options = { { name = 'Make this inn your home.', icon = 132052, gossipOptionID = 55 } } }
      FireEvent('GOSSIP_SHOW')
      NEWBIND = 'Lakeshire'
      FireEvent('CONFIRM_BINDER'); RunTimers()
      BIND_DID = table.concat(DID, ','); DID = {}
      BIND_ZONE = StigfinnarenChar.bind.zone
      SF.result.current = real
      GOSSIP.options = nil

      -- 4) trainer: cost at the trainer, a reminder two levels later
      TRAINER = { { 'Battle Shout', 'available', 150 }, { 'Cleave', 'unavailable', 900 }, { 'Rend', 'available', 50 } }
      FireEvent('TRAINER_SHOW')
      TRAINED = StigfinnarenChar.trainedLevel
      for _, m in ipairs(PRINTED) do if tostring(m):find('new spells for') then TRAIN_LINE = m end end
      PLAYER.level = 22
      SF.Refresh(); RunTimers()
      CARD_TRAINER = cards()
      SF.UI.onDismiss('trainer'); RunTimers()
      CARD_TRAINER_AFTER = cards()

      -- 5) supplies: no food -> a card; the vendor tops you up
      SF.Chores.dirty = true; SF.Replan(); RunTimers()
      CARD_LOW = cards()
      MERCHANT = { { 'item:4540', 'Tough Hunk of Bread', 25, 1, 20 }, { 'item:4541', 'Freshly Baked Bread', 200, 1, 20 },
                   { 'item:159', 'Refreshing Spring Water', 25, 1, 20 } }
      USABLE[4540], USABLE[4541], USABLE[159] = 'Food', 'Food', 'Drink'
      ITEMINFO[4541] = { name = 'Freshly Baked Bread', sell = 10 }
      DID = {}
      FireEvent('MERCHANT_SHOW')
      BOUGHT = table.concat(DID, ','); DID = {}

      -- 6) an old quest item that can't be sold: a card, Yes deletes it
      local qid
      for id in pairs(SF.inGuide) do if COMPLETED[id] then qid = id; break end end
      QFIELDS[qid] = { sourceItemId = 7777 }
      SF.Game.ClearQuestieCache(); SF.Chores.ResetItemMap()
      INSTANT[7777] = { 12, 0 }
      ITEMINFO[7777] = { name = 'Sealed Letter', sell = 0 }
      BAGS[0] = { [1] = { 1, 'item:7777', 1, true, 7777 } }
      FireEvent('BAG_UPDATE_DELAYED'); RunTimers()
      SF.Replan(); RunTimers()
      CARD_ITEMS = cards()
      SF.UI.onAnswer('items', true); RunTimers()
      DELETED = table.concat(DID, ','); DID = {}

      -- 7) tracker: the route's quests are watched, others not
      QUESTLOG = { { title = 'Underbelly Blues', level = 21, id = 40001, objectives = { { 'Grunt: 3/10', 'monster', false } } },
                   { title = 'Not Mine', level = 21, id = 49999, objectives = { { 'x: 0/1', 'monster', false } } } }
      WATCHED = { [49999] = true }
      SF.Refresh(); RunTimers()
      local inRoute = false
      for _, s in ipairs({ SF.result.current, unpack(SF.result.upcoming or {}) }) do
        for _, q in ipairs(s.todoQuests or s.quests or {}) do if q.id == 40001 then inRoute = true end end
      end
      TRACK_ROUTE, TRACK_MINE, TRACK_OTHER = inRoute, WATCHED[40001] == true, WATCHED[49999] == nil

      -- 8) session: /sf session, saved at logout, shown at the next login
      NOW = NOW + 1800
      PLAYER.xp = PLAYER.xp + 4000; FireEvent('PLAYER_XP_UPDATE'); RunTimers()
      PRINTED = {}
      SlashCmdList.STIGFINNAREN('session')
      SESSION_LINE = PRINTED[#PRINTED]
      FireEvent('PLAYER_LOGOUT')
      LAST = StigfinnarenChar.lastSession
      for _, cmd in ipairs({ 'abandon', 'flightpaths', 'hearth', 'trainer', 'supplies', 'questitems', 'tracker',
                             'abandon', 'flightpaths', 'hearth', 'trainer', 'supplies', 'questitems', 'tracker' }) do
        SlashCmdList.STIGFINNAREN(cmd)
      end
      SF.Refresh(); RunTimers()
      ERRORS = 0
      for _, m in pairs(PRINTED) do if tostring(m):find('Error in') then ERRORS = ERRORS + 1 end end
    """)
    print("        cards: " + str(g.CARD_ABANDON))
    check("Abandon 1 gray quest" in (g.CARD_ABANDON or ""), "a gray quest in the log gets an \"Abandon?\" card")
    check(g.ABANDONED == "abandon:40991" and not g.STILL, "Yes abandons it (%s)" % g.ABANDONED)
    check("New flight path nearby" in (g.CARD_FP or ""), "a flight master you don't know nearby: reminder card")
    check("New flight path nearby" not in (g.CARD_FP_AFTER or ""), "after the flight map has it: no more reminder")
    check(g.BIND_DID == "gossip-option:55,bind" and g.BIND_ZONE == "Redridge Mountains",
          "\"Set hearth\": picks the innkeeper's option, confirms, remembers the zone (%s, %s)" % (g.BIND_DID, g.BIND_ZONE))
    check(g.TRAINED == 21 and g.TRAIN_LINE and "2 new spells for 2s" in g.TRAIN_LINE, "trainer: shows the cost of new spells (%s)" % g.TRAIN_LINE)
    check("New spells at level 22" in (g.CARD_TRAINER or "") and "New spells" not in (g.CARD_TRAINER_AFTER or ""),
          "trainer: reminder at level 22, Later hides it")
    check("Running low" in (g.CARD_LOW or ""), "no food: \"Running low\" card")
    check(g.BOUGHT == "buy:2x20", "the vendor buys 20 of the best food you can use, no drink for a warrior (%s)" % g.BOUGHT)
    check("Delete 1 old quest item" in (g.CARD_ITEMS or "") and g.DELETED == "delete:7777",
          "an old quest item that can't be sold: card, Yes deletes it (%s)" % g.DELETED)
    check(g.TRACK_MINE and g.TRACK_OTHER if g.TRACK_ROUTE else g.TRACK_OTHER,
          "quest tracker: the route's quest is watched, another one is not")
    check(g.SESSION_LINE and "This session:" in g.SESSION_LINE and "XP" in g.SESSION_LINE, "/sf session: %s" % g.SESSION_LINE)
    check(g.LAST is not None and g.LAST.xp >= 4000, "the session is saved at logout")
    check(g.ERRORS == 0, "chores and their /sf commands without errors")


def restedxp_test(tug):
    print("\n23b) RestedXP: steps aside while it runs a guide, measured flights, dangerous mobs")
    setup = """
      LOADED['RXPGuides'] = true
      RXPSettings = { profileKeys = { ['Someone Else'] = 'other', [UnitName('player') .. ' - ' .. (GetRealmName and GetRealmName() or '')] = 'mine' },
                      profiles = { other = { enableQuestAutomation = false }, mine = {} } }
    """
    lua = make_player(tug, setup)
    g = lua.globals()
    lua.execute(LEVEL21 + """
      SF = ADDON_NS
      local P, me = SF.Partners, RXPSettings.profiles.mine
      local function by() return tostring(P.By('accept')) .. '/' .. tostring(P.By('turnin')) .. '/' .. tostring(P.By('fly')) .. '/' .. tostring(P.By('sell')) end
      NOGUIDE = by()                                     -- installed, but no guide for you: ours
      RXPCData = { currentGuideName = 'Some zone' }
      GUIDE = by()
      me.autoSellJunk = true; SELL = P.By('sell'); me.autoSellJunk = nil
      me.hideGuideWindow = true; HIDDEN = by(); me.hideGuideWindow = nil
      me.enableQuestAutomation = false; QOFF = by(); me.enableQuestAutomation = nil
      SUM = P.Summary(P.Handled())
      P.TakeOver(P.Env(), 'accept')
      TOOK = tostring(me.enableQuestAutomation) .. '/' .. by()

      -- flights: the first is a guess, your own is measured; the way back too
      local CH, G = SF.Chores, SF.Game
      StigfinnarenDB.flights = {}
      StigfinnarenChar.taxi = { A = { wx = 0, wy = 0, inst = 0 }, B = { wx = 5000, wy = 0, inst = 0 }, C = { wx = 9000, wy = 0, inst = 0 } }
      local x, real = 0, G.PlayerWorld
      G.PlayerWorld = function() return x, 0, 0 end
      local function fly(from, to, secs)
        x = StigfinnarenChar.taxi[from].wx
        CH.FlightMapOpened(from); NOW = NOW + 3; FireEvent('PLAYER_CONTROL_LOST')
        x = StigfinnarenChar.taxi[to].wx + 20; NOW = NOW + secs; FireEvent('PLAYER_CONTROL_GAINED')
      end
      local function secs(a, b) return math.floor((CH.FlightSecs(a, b, 5000))) end
      GUESS = secs('A', 'B')
      fly('A', 'B', 400)
      MEASURED = secs('A', 'B') .. '/' .. secs('B', 'A') .. '/' .. secs('B', 'C')
      -- a fear next to the flight master, or losing control long after: not a flight
      x = 0; CH.FlightMapOpened('A'); NOW = NOW + 3; FireEvent('PLAYER_CONTROL_LOST'); NOW = NOW + 20; FireEvent('PLAYER_CONTROL_GAINED')
      CH.FlightMapOpened('A'); NOW = NOW + 60; FireEvent('PLAYER_CONTROL_LOST'); x = 9000; NOW = NOW + 60; FireEvent('PLAYER_CONTROL_GAINED')
      local n = 0 for _ in pairs(StigfinnarenDB.flights) do n = n + 1 end
      NOFLIGHT = n
      fly('B', 'C', 320); fly('A', 'C', 720)
      LEARNED = math.floor(CH.FlySpeed() * 10 + 0.5)
      -- a slow flight you know isn't suggested again; one never timed still is
      StigfinnarenDB.flights = {}
      local function cut() return CH.FlightShortcut({ wx = 0, wy = 0, inst = 0 }, { wx = 5000, wy = 0, inst = 0 }, G.Distance, 7) ~= nil end
      SLOW = tostring(cut()); StigfinnarenDB.flights['A>B'] = { secs = 690, yards = 5000 }; SLOW = SLOW .. '/' .. tostring(cut())
      G.PlayerWorld = real

      -- danger, on made-up mobs
      local D = SF.Danger
      local M = { -- level, rank, friendly to, yards from the place, zone
        [1] = { 'Big', 25, 1, nil, 22, 7 }, [2] = { 'High', 28, 0, nil, 20, 7 }, [3] = { 'Same', 21, 0, nil, 10, 7 },
        [4] = { 'Ours', 60, 1, 'A', 10, 7 }, [5] = { 'Theirs', 55, 0, 'H', 24, 7 }, [6] = { 'Far', 30, 1, nil, 60, 7 },
        [7] = { 'Skull', 9999, 3, nil, 10, 7 }, [8] = { 'Target', 30, 1, nil, 10, 7 }, [9] = { 'My level elite', 22, 1, nil, 10, 7 },
        [10] = { 'Elsewhere', 30, 1, nil, 10, 8 }, [11] = { 'Big', 25, 1, nil, 20, 7 }, [12] = { 'Bit higher', 26, 0, nil, 10, 7 } }
      local F = { name = 1, maxLevel = 2, rank = 3, friendlyToFaction = 4, zoneID = 6 }
      local function get(id, f) return M[id][F[f]] end
      local Game = { Npc = get, Item = function() end, UiMapForArea = function(a) return a * 100 end, Distance = G.Distance,
                     Questie = function() return { { { 8 } } } end }
      D.Reset()
      D.Scan({ ids = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 }, get = get, faction = 'Alliance', perTick = 2, after = function(f) f() end })
      local function near(size, step)
        local list = D.Near({ point = { map = 700, wx = 0, wy = 0, inst = 0, radius = 0 }, step = step, Game = Game,
          player = { level = 21, groupSize = size }, spawns = function(id) return { { wx = M[id][5], wy = 0, inst = 0 } } end })
        local t = {} for _, m in ipairs(list) do t[#t + 1] = m.name end
        return table.concat(t, ','), D.Text(list)
      end
      local quest = { kind = 'do', quests = { { id = 1 } } }
      SOLO, SOLOTEXT = near(1, quest)
      DUO = near(2, quest); FIVE = near(5, quest)

      -- in the window: on a Do step, gone with the option off
      local saw
      D.Near = function(o) saw = o.step.kind; return { { id = 1, name = 'Big', level = 24, elite = true } } end
      local function chip()
        SF.Refresh(); RunTimers()
        local c = SF.UI.result.current
        return c, SF.UI.extra.info[c] and SF.UI.extra.info[c].danger
      end
      local id = 40991
      QUESTLOG = { { title = 'Test', level = 21, id = id, objectives = { { 'x: 0/5', 'monster', false } } } }
      local pt = SF.Locate.Point
      SF.Locate.Point = function(st, ref, Gm)
        if st.kind == 'do' then local wx, wy, inst = Gm.PlayerWorld() return { wx = wx + 200, wy = wy, inst = inst, map = Gm.PlayerMap(), radius = 0 } end
        return pt(st, ref, Gm)
      end
      StigfinnarenDB.zoneMode = true
      local c, d = chip()
      WINDOW = tostring(c and c.kind) .. '/' .. tostring(d and #d) .. '/' .. tostring(saw)
      SlashCmdList.STIGFINNAREN('danger'); c, d = chip()
      WINDOWOFF = tostring(d)
    """)
    errors = [m for m in g.PRINTED.values() if "Error in" in m]
    check(not errors, "no errors" + ("" if not errors else ": " + errors[0]))
    check(g.NOGUIDE == "nil/nil/nil/nil", "RestedXP without a guide for you: the jobs stay ours (%s)" % g.NOGUIDE)
    check(g.GUIDE == "RestedXP/RestedXP/RestedXP/nil" and g.SELL == "RestedXP", "it runs a guide: it takes, hands in and flies (%s)" % g.GUIDE)
    check(g.HIDDEN == "nil/nil/nil/nil" and g.QOFF == "nil/nil/RestedXP/nil", "its window hidden, or its switch off: ours (%s, %s)" % (g.HIDDEN, g.QOFF))
    check("RestedXP handles" in g.SUM and "own guide's quests" in g.SUM, "the login line says so (%s)" % g.SUM)
    check(g.TOOK == "false/nil/nil/RestedXP/nil", "Use Stigfinnaren turns it off there (%s)" % g.TOOK)
    check(g.GUESS == 245 and g.MEASURED == "415/415/245", "a flight you took counts with its own time, both ways (%s, then %s)" % (g.GUESS, g.MEASURED))
    check(g.NOFLIGHT == 1, "a fear, or control lost long after the flight map, is no flight (%s)" % g.NOFLIGHT)
    check(g.LEARNED == 125, "after three flights the guess uses your own speed (%s)" % g.LEARNED)
    check(g.SLOW == "true/false", "a flight known to be slow is not worth it (%s)" % g.SLOW)
    check(g.SOLO == "Big,Theirs,High", "elites above you and mobs far above you; not the quest's own target, your side, far off, your level or skulls (%s)" % g.SOLO)
    check(g.SOLOTEXT == "careful: Big (elite 25) +2", "said on Now (%s)" % g.SOLOTEXT)
    check(g.DUO == "Theirs" and g.FIVE == "Theirs", "friends with you: less is dangerous (%s | %s)" % (g.DUO, g.FIVE))
    check(g.WINDOW == "do/1/do" and g.WINDOWOFF == "nil", "on a Do step, and /sf danger turns it off (%s, %s)" % (g.WINDOW, g.WINDOWOFF))


def partners_test(tug):
    print("\n23) The harness: who does what (Leatrix Plus, EllesmereUI, OneForAll, AllClassPlan)")
    lua = new_lua()
    load_addon_file(lua, "Partners.lua")
    lua.execute("""
      local P = SF.Partners
      local function env(loaded, t)
        t = t or {}
        t.loaded = function(n) return loaded[n] == true end
        return t
      end
      NONE = next(P.Evaluate(env({}, { classPart = 'Warrior' }))) == nil
      OFF = next(P.Evaluate(env({ Leatrix_Plus = true }, { lea = { AutomateQuests = 'Off', AutoSellJunk = 'Off' } }))) == nil
      -- settings left over from an addon that is no longer loaded don't count
      GONE = next(P.Evaluate(env({}, { lea = { AutomateQuests = 'On' }, eui = {} }))) == nil
      local h = P.Evaluate(env({ Leatrix_Plus = true, AllClassPlan = true, AllClassPlan_Warrior = true },
        { lea = { AutomateQuests = 'On', AutoSellJunk = 'On', AutoRepairGear = 'Off' }, classPart = 'Warrior' }))
      ALL = h.accept == 'Leatrix Plus' and h.turnin == 'Leatrix Plus' and h.sell == 'Leatrix Plus'
            and h.repair == nil and h.trainer == 'AllClassPlan'
      OTHER_CLASS = P.Evaluate(env({ AllClassPlan = true, AllClassPlan_Mage = true }, { classPart = 'Warrior' })).trainer == nil
      OPT_AUTO, OPT_VENDOR, OPT_TRAINER = P.ForOption(h, 'auto'), P.ForOption(h, 'vendor'), P.ForOption(h, 'trainer')
      h.repair = 'Leatrix Plus'
      OPT_VENDOR2 = P.ForOption(h, 'vendor')
      SUMMARY = P.Summary(h)
      SUMMARY_NONE = P.Summary({})

      -- EllesmereUI sells and repairs by default (nil = on); its tracker only when switched on
      local e1 = env({ EllesmereUIQoL = true, EllesmereUIQuestTracker = true }, { eui = {}, eqt = {} })
      local he = P.Evaluate(e1)
      EUI = he.sell == 'EllesmereUI' and he.repair == 'EllesmereUI' and he.accept == nil and he.tracker == nil
      e1.eqt.autoAccept = true; e1.eqt.autoTrackZone = true
      he = P.Evaluate(e1)
      EQT = he.accept == 'Ellesmere Quest Tracker' and he.turnin == nil and he.tracker == 'Ellesmere Quest Tracker'
      -- OneForAll: only what is switched on
      local o = env({ OneForAll = true }, { ofa = { autoTurnIn = true, sellJunk = true } })
      local ho = P.Evaluate(o)
      OFA = ho.turnin == 'OneForAll' and ho.sell == 'OneForAll' and ho.accept == nil and ho.repair == nil

      -- two addons sell junk: a conflict; the fix turns off only what can be changed from here
      local both = env({ EllesmereUIQoL = true, OneForAll = true, Leatrix_Plus = true },
                       { eui = {}, ofa = { sellJunk = true }, lea = { AutoSellJunk = 'On' } })
      local st = P.Status(both, function(job) return job == 'tracker' end)
      local byJob = {}
      for _, s in ipairs(st) do byJob[s.job] = s end
      CONFLICT = byJob.sell.conflict and #byJob.sell.names == 3 and not byJob.sell.fixable
                 and byJob.repair.owner == 'EllesmereUI' and not byJob.repair.conflict and byJob.repair.fixable
                 and byJob.tracker.owner == 'Stigfinnaren' and not byJob.tracker.partner
                 and byJob.accept.owner == nil
      SUMMARY_CLASH = P.Summary(P.Evaluate(both), st)
      local changed, manual = P.TakeOver(both, 'sell')
      TAKE = table.concat(changed, ',') .. '|' .. #manual
      TAKE_SET = both.eui.autoSellJunk == false and both.ofa.sellJunk == false and both.lea.AutoSellJunk == 'On'
      AFTER = P.Evaluate(both).sell
    """)
    g = lua.globals()
    check(g.NONE and g.OFF and g.GONE, "nothing is handed over when the other addons are missing, off, or not loaded")
    check(g.ALL and g.OTHER_CLASS, "Leatrix Plus: quests + junk (repair off stays ours); AllClassPlan: trainer, only with this class's part")
    check(g.OPT_AUTO == "Leatrix Plus" and g.OPT_VENDOR is None and g.OPT_VENDOR2 == "Leatrix Plus" and g.OPT_TRAINER == "AllClassPlan",
          "options say \"done by\" only when the other addon does all of it")
    print("        " + str(g.SUMMARY))
    check(g.SUMMARY and "Leatrix Plus handles" in g.SUMMARY and "AllClassPlan handles the trainer reminder" in g.SUMMARY
          and "accepts every quest" in g.SUMMARY and g.SUMMARY_NONE is None, "one chat line says who does what")
    check(g.EUI and g.EQT and g.OFA, "EllesmereUI (on by default), its quest tracker and OneForAll are read from their own settings")
    check(g.CONFLICT, "who does what: conflicts, owners, and which can be fixed from here")
    print("        " + str(g.SUMMARY_CLASH))
    check("Two addons do the same" in g.SUMMARY_CLASH and "/sf addons" in g.SUMMARY_CLASH, "the login line warns about a conflict")
    check(g.TAKE == "EllesmereUI,OneForAll|1" and g.TAKE_SET and g.AFTER == "Leatrix Plus",
          "Use Stigfinnaren turns it off in EllesmereUI and OneForAll; Leatrix Plus gets instructions (%s)" % g.TAKE)

    # in the fake WoW
    lua = make_player(tug, """
      LOADED['Leatrix_Plus'] = true; LOADED['AllClassPlan'] = true; LOADED['AllClassPlan_Warrior'] = true
      LeaPlusDB = { AutomateQuests = 'On', AutoSellJunk = 'On', AutoRepairGear = 'On' }
    """)
    g = lua.globals()
    lua.execute(LEVEL21 + """
      SF.Refresh(); RunTimers()
      DID = {}
      for id in pairs(SF.Auto.take) do WANT = WANT and math.min(WANT, id) or id end
      DIALOG = { id = WANT }; FireEvent('QUEST_DETAIL')
      GOSSIP = { active = {}, available = { { questID = WANT, title = 'y' } } }; FireEvent('GOSSIP_SHOW')
      DIALOG = { id = WANT, choices = {} }; FireEvent('QUEST_COMPLETE')
      QUESTS_DID = table.concat(DID, ','); DID = {}
      -- a real choice: still ours
      EQUIPPED = { [5] = 'chest:old', [8] = 'feet:old' }
      ITEMINFO['chest:old'] = { name = 'Old Vest', ilvl = 25 }
      ITEMINFO['feet:old'] = { name = 'Old Boots', ilvl = 25 }
      ITEMINFO['r1'] = { name = 'Vest', ilvl = 5, equipLoc = 'INVTYPE_CHEST', sell = 500 }
      ITEMINFO['r2'] = { name = 'Boots', ilvl = 5, equipLoc = 'INVTYPE_FEET', sell = 800 }
      for id in pairs(SF.Auto.inGuide) do if COMPLETED[id] then DONE_ID = id; break end end
      DIALOG = { id = DONE_ID, choices = { { name = 'Vest', usable = true, link = 'r1' }, { name = 'Boots', usable = true, link = 'r2' } } }
      FireEvent('QUEST_COMPLETE')
      REWARD_DID = table.concat(DID, ','); DID = {}
      -- vendor: Leatrix sells and repairs
      ITEMINFO['gray1'] = { name = 'Broken Fang', sell = 15 }
      BAGS[0] = { [1] = { 0, 'gray1', 3 } }
      REPAIR = 2500
      FireEvent('MERCHANT_SHOW')
      VENDOR_DID = table.concat(DID, ','); DID = {}
      -- trainer: AllClassPlan reminds
      PLAYER.level = 22; SF.Refresh(); RunTimers()
      TRAINER_CARD = false
      for _, c in ipairs(SF.UI.suggCards) do if c._shown and c.title._text:find('New spells') then TRAINER_CARD = true end end
      PARTNER_LINE = nil
      for _, m in ipairs(PRINTED) do if tostring(m):find('Working together') then PARTNER_LINE = m end end
      SF.Options.Refresh()
    """)
    labels = lua.eval("""(function()
      local t = {}
      for _, r in ipairs(REGIONS) do
        if r._text and r._text:find('done by') then t[#t + 1] = PlainText(r._text) end
      end
      return table.concat(t, ' | ')
    end)()""")
    check(g.QUESTS_DID == "", "Leatrix Plus automates quests: Stigfinnaren clicks nothing (%s)" % g.QUESTS_DID)
    check(g.REWARD_DID == "reward:2", "a reward choice is still made by Stigfinnaren (%s)" % g.REWARD_DID)
    check(g.VENDOR_DID == "", "Leatrix Plus sells junk and repairs: Stigfinnaren doesn't (%s)" % g.VENDOR_DID)
    check(not g.TRAINER_CARD, "AllClassPlan reminds about the trainer: no card from Stigfinnaren")
    check(g.PARTNER_LINE is not None, "a chat line at login says who does what")
    print("        " + labels)
    check("Accept and turn in TUG quests  (done by Leatrix Plus)" in labels and "Sell gray items and repair  (done by Leatrix Plus)" in labels
          and "Remind me to train new spells  (done by AllClassPlan)" in labels, "the options page shows what the other addons do")

    # EllesmereUI + OneForAll both sell junk: the "Who does what" page and its fix button
    lua = make_player(tug, """
      LOADED['EllesmereUIQoL'] = true; LOADED['OneForAll'] = true
      EllesmereUIDB = {}
      OneForAllDB = { qol = { sellJunk = true, autoAccept = true } }
    """)
    g = lua.globals()
    lua.execute(LEVEL21 + """
      SF.Refresh(); RunTimers()
      SUB = SF.Addons.category and SF.Addons.category.ID
      PAGE_TEXT = {}
      local function pageText()
        local t = {}
        for _, r in ipairs(REGIONS) do
          if r._text and r._parent == SF.Addons.panel then t[#t + 1] = PlainText(r._text) end
        end
        return table.concat(t, ' | ')
      end
      SF.Addons.Refresh()
      BEFORE = pageText()
      -- the button for "Sell junk" (row 3) asks first
      local sellRow
      for _, c in ipairs(SF.Addons.panel._children or {}) do end
      SF.Addons.Confirm('sell')
      -- our own box, not Blizzard's StaticPopup (that one taints the game's logout dialog)
      local box = SF.Addons.asking
      ASKED = box and box:IsShown() and PlainText(box.text:GetText() or '') or nil
      NO_STATIC = POPUP == nil
      PRINTED = {}
      box.yes:Click()
      FIXED = EllesmereUIDB.autoSellJunk == false and OneForAllDB.qol.sellJunk == false
      FIX_LINE = PRINTED[1] and PlainText(PRINTED[1]) or ''
      AFTER = pageText()
      -- the vendor is ours again
      DID = {}
      ITEMINFO['gray1'] = { name = 'Broken Fang', sell = 15 }
      BAGS[0] = { [1] = { 0, 'gray1', 3 } }
      FireEvent('MERCHANT_SHOW')
      SOLD = table.concat(DID, ',')
      PRINTED = {}
      SlashCmdList.STIGFINNAREN('addons')
      LINES = {}
      for _, m in ipairs(PRINTED) do LINES[#LINES + 1] = PlainText(m) end
      LINES = table.concat(LINES, ' | ')
      OPENED = SETTINGS.opened
    """)
    print("        before: " + str(g.BEFORE))
    check(g.SUB == "Stigfinnaren/Who does what", "the Who does what page sits under Stigfinnaren in the options (%s)" % g.SUB)
    check("EllesmereUI + OneForAll" in g.BEFORE and "Accept quests | OneForAll" in g.BEFORE,
          "the page shows the conflict and who does each job")
    check(g.ASKED and '"Sell junk"' in g.ASKED and "EllesmereUI, OneForAll" in g.ASKED and g.NO_STATIC,
          "Use Stigfinnaren asks first, in its own box (%s)" % g.ASKED)
    print("        " + g.FIX_LINE)
    check(g.FIXED and "turned off in EllesmereUI, OneForAll" in g.FIX_LINE, "after Yes the job is off in both other addons")
    check("Sell junk | Stigfinnaren" in g.AFTER, "and the page shows Stigfinnaren as the owner")
    check(g.SOLD.startswith("sell:"), "Stigfinnaren sells junk again (%s)" % g.SOLD)
    print("        " + g.LINES)
    check("Accept quests: OneForAll" in g.LINES and g.OPENED == "Stigfinnaren/Who does what", "/sf addons prints the list and opens the page")


def insights_test(tug):
    print("\n24) Pulled in from other addons, and group/rest tips")
    lua = new_lua()
    load_addon_file(lua, "Insights.lua")
    lua.execute("""
      local I = SF.Insights
      local catalog = { [7] = { itemName = 'Sturdy Belt', q = 1001 }, [8] = { itemName = 'Nothing' } }
      local map = I.GearQuests({ [7] = {}, [8] = {}, [9] = {} },
        function(id) return catalog[id] end, function(e) return e.q end)
      GEAR = map[1001] == 'Sturdy Belt' and next(map, next(map)) == nil
      local list = {
        { name = 'Deadmines', level = '18-23', territory = 'Alliance' },
        { name = 'Wailing Caverns', level = '17-24', territory = 'Horde' },
        { name = 'Shadowfang Keep', level = '22-30', territory = 'Contested' },
        { name = 'Ragefire Chasm', level = '13-18', territory = 'Horde', openToBoth = true },
      }
      D20 = I.Dungeon(list, 20, 'Alliance').name
      D23 = I.Dungeon(list, 23, 'Alliance').name
      D23i = I.Dungeon(list, 23, 'Alliance', { ['Deadmines'] = true }).name
      D15 = I.Dungeon(list, 15, 'Alliance').name
      D40 = I.Dungeon(list, 40, 'Alliance')
      local w = I.Waits({ { name = 'Kalle', dead = true }, { name = 'Olle', offline = true, dead = true }, { name = 'Pia' } })
      WAITS = #w == 2 and w[1].why == 'dead' and w[2].why == 'offline'
      local cards = I.Cards({ waits = w, dungeon = I.Dungeon(list, 20, 'Alliance'), talents = { points = 2, plan = 'AllClassPlan (/acp)' },
                              rest = { rested = 0, xpMax = 10000 } })
      local t = {}
      for _, c in ipairs(cards) do t[#t + 1] = c.id .. ': ' .. c.title .. ' - ' .. c.text end
      CARDS = table.concat(t, ' || ')
    """)
    g = lua.globals()
    check(g.GEAR, "GearQuestForever hunts become quest id -> item")
    check(g.D20 == "Deadmines" and g.D23 == "Deadmines" and g.D23i == "Shadowfang Keep" and g.D15 == "Ragefire Chasm" and g.D40 is None,
          "the dungeon fits level and side (%s, %s, %s, %s)" % (g.D20, g.D23, g.D23i, g.D15))
    check(g.WAITS, "dead and offline group members are found")
    print("        " + g.CARDS)
    check("wait: Wait for Kalle and 1 more" in g.CARDS and "dungeon: Dungeon for your group: Deadmines" in g.CARDS
          and "talents: 2 unspent talent points - Your talent plan is in AllClassPlan" in g.CARDS
          and "rest: A good place to stop" in g.CARDS and "about 500 per 8 hours" in g.CARDS, "the cards read well")

    # in the fake WoW
    lua = make_player(tug, """
      LOADED['GearQuestForever'] = true; LOADED['OneForAll'] = true
      OneForAll = { DUNGEONS = { { name = 'Deadmines', level = '18-23', territory = 'Alliance' } } }
      OneForAllDB = { qol = {} }
      GearQuestForeverCharDB = { hunts = {} }
      GQ = { Data = {
        GetEntryById = function(self, id) return GQ_ENTRIES[id] end,
        RewardQuestId = function(self, e) return e.quest end,
      } }
      GQ_ENTRIES = {}
    """)
    g = lua.globals()
    lua.execute(LEVEL21 + """
      SF.Refresh(); RunTimers()
      -- the gear hunt points at the current step's quest
      CUR_Q = SF.UI.result.current.quests[1].id
      GQ_ENTRIES[5] = { itemName = 'Sturdy Belt', quest = CUR_Q }
      GearQuestForeverCharDB.hunts[5] = { }
      NOW = NOW + 60
      SF.Refresh(); RunTimers()
      local function chipText()
        local t = {}
        for _, r in ipairs(REGIONS) do if r._text and r._text:find('gear:') and r:IsVisible() then t[#t + 1] = PlainText(r._text) end end
        return table.concat(t, ' | ')
      end
      CHIP = chipText()
      local function cards()
        local t = {}
        for _, c in ipairs(SF.UI.suggCards) do if c._shown then t[#t + 1] = PlainText(c.title._text) end end
        return table.concat(t, ' | ')
      end
      SOLO = cards()
      -- folded at first: only the header; open it for the rest of the test
      FOLDED_FIRST = SF.UI.secAddons._shown and not SF.UI.addonRows[1]._shown
      StigfinnarenDB.addonsCollapsed = false; SF.UI.Render()
      local function panel()
        local t = {}
        for _, r in ipairs(SF.UI.addonRows) do
          if r._shown and SF.UI.secAddons._shown then t[#t + 1] = PlainText(r.label._text) .. ': ' .. PlainText(r.text._text) end
        end
        return table.concat(t, ' | ')
      end
      PANEL_SOLO = panel()
      -- a group of three, one dead
      PARTY = { 'Kalle', 'Olle' }; DEADUNITS['Kalle'] = true
      FireEvent('GROUP_ROSTER_UPDATE'); RunTimers(); SF.Replan(); RunTimers()
      GROUP = cards()
      SF.UI.onDismiss('wait'); RunTimers()
      AFTER_WAIT = cards()
      SF.UI.onDismiss('dungeon'); RunTimers()
      AFTER_DUNGEON = cards()
      PARTY = {}; DEADUNITS = {}
      FireEvent('GROUP_ROSTER_UPDATE'); RunTimers()
      -- talents and rest
      TALENTPOINTS = 3; SF.Replan(); RunTimers()
      TALENTS = cards()
      PANEL_TALENTS = panel()
      -- without the panel: a card, as before
      SlashCmdList.STIGFINNAREN('panel'); RunTimers()
      TALENTS_CARD = cards()
      PANEL_OFF = SF.UI.secAddons._shown
      SlashCmdList.STIGFINNAREN('panel'); RunTimers()
      -- collapsed: only the header, with how many lines there are
      StigfinnarenDB.addonsCollapsed = true; SF.UI.Render()
      COLLAPSED = PlainText(SF.UI.addonsCount._text or '') .. '|' .. tostring(SF.UI.addonRows[1]._shown)
      StigfinnarenDB.addonsCollapsed = false; SF.UI.Render()
      -- a finished hunt is no longer a hunt
      GearQuestForeverCharDB.hunts[5] = { status = 'completed', obtained = true }
      NOW = NOW + 60; SF.Refresh(); RunTimers()
      CHIP_DONE = chipText(); PANEL_DONE = panel()
      SF.UI.onDismiss('talents')
      RESTING = true; NOW = NOW + 3600; SF.Replan(); RunTimers()
      REST = cards()
    """)
    check(g.FOLDED_FIRST, "Good to know starts folded (just its header)")
    print("        chip: %s" % g.CHIP)
    check("gear: Sturdy Belt" in g.CHIP, "a quest that rewards a hunted upgrade (GearQuestForever) gets a gear chip")
    print("        solo: %s" % g.SOLO)
    check("Dungeon" not in g.SOLO and "Wait for" not in g.SOLO, "solo: no dungeon or wait card")
    print("        group: %s" % g.GROUP)
    check("Wait for Kalle" in g.GROUP and "Dungeon for your group: Deadmines" in g.GROUP, "group of 3 with someone dead: wait + dungeon")
    check("Wait for" not in g.AFTER_WAIT and "Dungeon" not in g.AFTER_DUNGEON, "Later hides them")
    print("        talents: %s | rest: %s" % (g.TALENTS, g.REST))
    print("        panel solo: %s" % g.PANEL_SOLO)
    check("Gear: Sturdy Belt - next on your route" in g.PANEL_SOLO and "Dungeon: Deadmines, levels 18-23" in g.PANEL_SOLO,
          "the addons panel: the hunt (its quest is next) and the dungeon for your level, solo")
    print("        panel talents: %s" % g.PANEL_TALENTS)
    check("Talents: 3 points to spend" in g.PANEL_TALENTS and "talent" not in g.TALENTS,
          "unspent talent points are a line in the panel, not a card")
    check("3 unspent talent points" in g.TALENTS_CARD and not g.PANEL_OFF, "/sf panel off: no panel, talent points get a card again")
    check(g.COLLAPSED.startswith("%d - click to show" % len(g.PANEL_TALENTS.split(" | "))) and g.COLLAPSED.endswith("false"),
          "the panel folds to its header (%s)" % g.COLLAPSED)
    print("        after the hunt is done: chip [%s] panel [%s]" % (g.CHIP_DONE, g.PANEL_DONE))
    check("gear:" not in g.CHIP_DONE and "Gear:" not in g.PANEL_DONE, "a completed hunt gives no chip and no line")
    check("A good place to stop" in g.REST and "talent" not in g.REST, "resting after 45 min: a good place to stop")


def addons_more_test(tug):
    print("\n24b) Upgrades in your bags, dungeon focus, resizing the window")
    lua = new_lua()
    load_addon_file(lua, "Insights.lua")
    lua.execute("""
      local I = SF.Insights
      -- scores by link (GearQuest); 0 = not loaded yet
      local SC = { chest10 = 10, chest12 = 12, chest102 = 10.2, chestNew = 7, ring10 = 10, ring5 = 5, ring8 = 8,
                   mh10 = 10, oh6 = 6, two15 = 15, two18 = 18, unknown = 0, legsA = 9, legsB = 11 }
      local function run(items, worn, extra)
        local o = { worn = function(s) return worn[s] end, score = function(l) return SC[l] end,
                    canEquip = function(id) return id ~= 99 end, ignore = { [98] = true } }
        for k, v in pairs(extra or {}) do o[k] = v end
        return I.BagUpgrades(items, o)
      end
      local function it(id, link, loc) return { bag = 0, slot = id, id = id, link = link, equipLoc = loc } end
      R = {}
      local u = run({ it(1, 'chest12', 'INVTYPE_CHEST') }, { [5] = 'chest10' })
      R.better = #u == 1 and math.floor(u[1].pct + 0.5) == 20 and u[1].inv == 5 and u[1].source == 'GearQuest'
      R.small = #run({ it(1, 'chest102', 'INVTYPE_CHEST') }, { [5] = 'chest10' }) == 0
      u = run({ it(1, 'chestNew', 'INVTYPE_ROBE') }, {})
      R.empty = #u == 1 and u[1].new
      R.notLoaded = #run({ it(1, 'chest12', 'INVTYPE_CHEST') }, { [5] = 'unknown' }) == 0
      R.cantWear = #run({ it(99, 'chest12', 'INVTYPE_CHEST') }, { [5] = 'chest10' }) == 0
      R.ignored = #run({ it(98, 'chest12', 'INVTYPE_CHEST') }, { [5] = 'chest10' }) == 0
      u = run({ it(1, 'ring8', 'INVTYPE_FINGER') }, { [11] = 'ring10', [12] = 'ring5' })
      R.ring = #u == 1 and u[1].inv == 12 and math.floor(u[1].pct + 0.5) == 60
      R.twoNo = #run({ it(1, 'two15', 'INVTYPE_2HWEAPON') }, { [16] = 'mh10', [17] = 'oh6' }) == 0
      u = run({ it(1, 'two18', 'INVTYPE_2HWEAPON') }, { [16] = 'mh10', [17] = 'oh6' })
      R.twoYes = #u == 1 and math.floor(u[1].pct + 0.5) == 13
      R.notGear = #run({ it(1, 'chest12', 'INVTYPE_BAG') }, {}) == 0
      -- best per slot, biggest first
      u = run({ it(1, 'chest12', 'INVTYPE_CHEST'), it(2, 'legsB', 'INVTYPE_LEGS'), it(3, 'chest102', 'INVTYPE_CHEST') },
              { [5] = 'chest10', [7] = 'legsA' })
      R.order = #u == 2 and u[1].slotName == 'Legs' and u[2].slotName == 'Chest' and u[2].link == 'chest12'
      -- no GearQuest score: OneForAll's gear value decides
      u = run({ it(1, 'ofa', 'INVTYPE_HEAD') }, { [1] = 'oldhat' },
              { score = function() return nil end, change = function() return { kind = 'up', pct = 1.2 } end })
      R.ofa = #u == 1 and u[1].source == 'OneForAll' and u[1].whole
      local card = I.UpgradeCard({ link = 'chest12', name = '[Mail Vest]', slotName = 'Chest', pct = 20, source = 'GearQuest' }, 'Protection', 'Rusty Vest')
      CARD = card.title .. ' / ' .. card.text
    """)
    g = lua.globals()
    bad = [k for k, v in g.R.items() if not v]
    check(not bad and len(list(g.R.items())) == 12, "bag upgrades: better, too small, empty slot, not loaded, can't wear, said No, rings, two-handers, not gear, per slot, OneForAll (failed: %s)" % (bad or "none"))
    print("        " + g.CARD)
    check(g.CARD.startswith("Upgrade in your bags: [Mail Vest] / +20% over your Rusty Vest by GearQuest (Protection)."), "the upgrade card reads well")

    # in the game: GearQuest scores, the card, Yes equips, No hides it for good
    lua = make_player(tug, """
      LOADED['GearQuestForever'] = true; LOADED['AllClassPlan'] = true
      AllClassPlanDB = { plan = 'prot' }
      GearQuestForeverCharDB = { hunts = {} }
      GQ = { Data = { GetEntryById = function() return nil end, RewardQuestId = function() return nil end },
             Compare = { ScoreItemLinkStats = function(self, link) return ({ ['item:7001'] = 10, ['item:7002'] = 14 })[link] or 0 end },
             Equip = { CanPlayerEquipNow = function() return true end } }
      ITEMINFO['item:7001'] = { name = 'Old Vest', equipLoc = 'INVTYPE_CHEST' }
      ITEMINFO['item:7002'] = { name = 'Better Vest', equipLoc = 'INVTYPE_CHEST' }
      EQUIPPED = { [5] = 'item:7001' }
      BAGS[0][3] = { 2, 'item:7002', 1 }
    """)
    lua.execute(LEVEL21 + """
      SF.Refresh(); RunTimers()
      local function card()
        for _, c in ipairs(SF.UI.suggCards) do if c._shown and c.id == 'upgrade' then return PlainText(c.title._text) .. ' / ' .. PlainText(c.body._text) end end
        return ''
      end
      UP = card()
      DID = {}
      SF.UI.onAnswer('upgrade', true); RunTimers()
      EQUIP = table.concat(DID, ',')
      -- No: never again for that item
      SF.UI.onAnswer('upgrade', false); RunTimers()
      FireEvent('BAG_UPDATE_DELAYED'); SF.Replan(); RunTimers()
      AFTER_NO = card()
    """)
    g = lua.globals()
    print("        " + g.UP)
    check(g.UP.startswith("Upgrade in your bags: item:7002 / +40% over your Old Vest by GearQuest (Protection)"),
          "a better chest in the bags gets a card (GearQuest's score, AllClassPlan's plan)")
    check(g.EQUIP == "equip:item:7002:5", "Yes equips it in the right slot (%s)" % g.EQUIP)
    check(g.AFTER_NO == "", "No: that item is not suggested again")

    # dungeon focus: a quest far down the queue becomes Attune's dungeon quest
    lua = make_player(tug, """
      LOADED['Attune'] = true
      AttuneLang = { DUNGEONS = 'Dungeons' }
      Attune_Data = { attunes = { { ID = 1, NAME = 'Deadmines', GROUP = 'Dungeons', FACTION = 'Alliance', LEVELS = '17-26' } },
                      steps = {} }
    """)
    lua.execute(LEVEL21 + """
      SF.Refresh(); RunTimers()
      local function shown()
        local t = { SF.result.current }
        for _, s in ipairs(SF.result.upcoming) do t[#t + 1] = s end
        return t
      end
      local seen = {}
      for _, s in ipairs(shown()) do for _, q in ipairs(s.todoQuests or {}) do seen[q.id] = true end end
      -- the last quest taken in the queue that isn't shown and has no prerequisite
      for _, s in ipairs(SF.sync.queue) do
        if s.kind == 'accept' then
          for _, q in ipairs(s.todoQuests or {}) do
            if not seen[q.id] and not (q.after and #q.after > 0) then FQ = q.id end
          end
        end
      end
      table.insert(Attune_Data.steps, { ID_ATTUNE = 1, ID_WOWHEAD = FQ, TYPE = 'Pick Up', LOCATION = 'Westfall' })
      SF.Insights.ResetAttune()
      SlashCmdList.STIGFINNAREN('focus dead'); RunTimers()
      FOCUS = StigfinnarenChar.focus
      FIRST = nil
      for _, s in ipairs(shown()) do for _, q in ipairs(s.todoQuests or {}) do if q.id == FQ then FIRST = true end end end
      -- the tabs: TUG | Deadmines 0/1, Deadmines picked
      local function tabs()
        if not SF.UI.secTabs._shown then return '' end
        local t = {}
        for _, b in ipairs({ SF.UI.tabTug, SF.UI.tabFocus }) do
          t[#t + 1] = PlainText(b.label._text) .. (b.bar._shown and '*' or '')
        end
        return table.concat(t, ' | ')
      end
      PANEL = tabs()
      ON_FOCUS = SF.FocusRoute()
      -- Focus route: every step shown is a focus quest
      local function onlyFocus()
        for _, s in ipairs(shown()) do
          local hit = false
          for _, q in ipairs(s.todoQuests or {}) do if q.id == FQ then hit = true end end
          if not hit then return false end
        end
        return true
      end
      ONLY_FOCUS = onlyFocus()
      -- the TUG tab
      SF.UI.tabTug:GetScript('OnClick')(SF.UI.tabTug); RunTimers()
      ON_TUG = SF.FocusRoute()
      TUG_MIXED = not onlyFocus() and tabs() == 'TUG* | Deadmines  0/1'
      SF.UI.tabFocus:GetScript('OnClick')(SF.UI.tabFocus); RunTimers()
      BACK_FOCUS = SF.FocusRoute() == 'focus' and onlyFocus()
      -- the tooltip on the focus tab lists the dungeon's quests
      SF.UI.tabFocus:GetScript('OnEnter')(SF.UI.tabFocus)
      COLLAPSED = true
      SF.UI.focusStop:GetScript('OnClick')(SF.UI.focusStop); RunTimers()
      STOPPED = StigfinnarenChar.focus == nil and not SF.UI.secTabs._shown
      SlashCmdList.STIGFINNAREN('focus dead'); RunTimers()
      SlashCmdList.STIGFINNAREN('focus off'); RunTimers()
      OFF = StigfinnarenChar.focus == nil
    """)
    g = lua.globals()
    check(g.FOCUS == "Deadmines" and g.FIRST, "/sf focus dead: Deadmines, and its quest (far down the queue) is now in the first steps")
    print("        tabs: " + g.PANEL)
    check(g.PANEL == "TUG | Deadmines  0/1*", "tabs over Now: TUG | Deadmines 0/1, the dungeon's tab picked")
    check(g.ON_FOCUS == "focus" and g.ONLY_FOCUS, "the dungeon's tab: Now and Next are only its quests")
    check(g.ON_TUG == "tug" and g.TUG_MIXED and g.BACK_FOCUS, "the TUG tab follows TUG; back to the dungeon's tab")
    check(g.STOPPED, "x stops the focus and the tabs go away")
    check(g.OFF, "/sf focus off stops it")
    # the focus never pulls a quest whose prerequisite isn't done (and isn't part of the focus)
    lua.execute("""
      local function S(key, kind, q, after) return { key = key, kind = kind, todoQuests = { { id = q, kind = kind == 'accept' and 'QA' or 'QT', after = after } } } end
      local Q = { S('a', 'accept', 1), S('b', 'accept', 2, { 50 }), S('c', 'turnin', 2), S('d', 'accept', 3, { 60 }), S('e', 'turnin', 1) }
      local out = SF.FocusFirst(Q, { [2] = true, [3] = true, [60] = true }, function(id) return false end)
      local t = {}
      for _, s in ipairs(out) do t[#t + 1] = s.key end
      FF = table.concat(t, ',')
    """)
    check(g.FF == "d,a,b,c,e", "focus first: a quest whose prerequisite is in the focus goes first, one waiting on another quest stays (%s)" % g.FF)

    # resizing: drag the corner right and down
    lua.execute("""
      local f = SF.UI.frame
      W0 = f:GetWidth()
      ROWS0 = SF.UI.Rows()
      CURSOR = { 1000, 400 }
      f.__grip = SF.UI.grip
      SF.UI.grip:GetScript('OnMouseDown')(SF.UI.grip)
      CURSOR = { 1100, 400 - 3 * SF.UI.ROW_H }
      SF.UI.grip:GetScript('OnUpdate')(SF.UI.grip)
      SF.UI.grip:GetScript('OnMouseUp')(SF.UI.grip)
      RunTimers()
      W1, ROWS1, SAVED = f:GetWidth(), SF.UI.Rows(), StigfinnarenDB.point and StigfinnarenDB.point[1]
      NUP = #SF.result.upcoming
      local n = 0
      for _, r in ipairs(SF.UI.rows) do if r._shown then n = n + 1 end end
      ROWSHOWN = n
      -- too far: stops at the limits
      SF.UI.grip:GetScript('OnMouseDown')(SF.UI.grip)
      CURSOR = { 5000, -5000 }
      SF.UI.grip:GetScript('OnUpdate')(SF.UI.grip)
      SF.UI.grip:GetScript('OnMouseUp')(SF.UI.grip)
      W2, ROWS2 = f:GetWidth(), SF.UI.Rows()
      CTRL = true
      local title = SF.UI.frame
      SlashCmdList.STIGFINNAREN('reset'); RunTimers()
      W3, ROWS3 = f:GetWidth(), SF.UI.Rows()
      ERRS = 0
      for _, m in pairs(PRINTED) do if m:find('Error in') then ERRS = ERRS + 1 end end
    """)
    print("        width %d -> %d (max %d, reset %d), Next rows %d -> %d (max %d, reset %d), %d shown"
          % (g.W0, g.W1, g.W2, g.W3, g.ROWS0, g.ROWS1, g.ROWS2, g.ROWS3, g.ROWSHOWN))
    check(g.W1 == g.W0 + 100 and g.ROWS1 == g.ROWS0 + 3 and g.ROWSHOWN == g.ROWS1 and g.NUP == g.ROWS1,
          "dragging the corner: 100 px wider, 3 more steps under Next (and the route shows them)")
    check(g.SAVED == "TOPLEFT", "the top-left corner stays put and the place is saved")
    check(g.W2 == 600 and g.ROWS2 == 10 and g.W3 == 300 and g.ROWS3 == 6, "limits (600 px, 10 rows) and /sf reset puts the size back")
    check(g.ERRS == 0, "no errors")


def suggestions_test(tug):
    print("\n24c) Suggestions: most important first, how far, Go, Add to route, +N more")
    lua = make_player(tug, "")
    lua.execute("""
      SF = ADDON_NS
      local cards = { { id = 4711, title = 'Class quest' }, { id = 'rest', title = 'Rest' }, { id = 'catchup', title = 'Catch up' },
                      { id = 'upgrade', title = 'Upgrade' }, { id = 'grind', title = 'Grind', text = 'Kill boars.',
                        point = { wx = 300, wy = 0, inst = 0, radius = 50 } },
                      { id = 'fp', title = 'Far', text = 'x', point = { wx = 0, wy = 0, inst = 1 } } }
      local out = SF.RankSuggestions(cards, { wx = 0, wy = 0, inst = 0 }, function(a, b)
        if a.inst ~= b.inst then return nil end
        return math.sqrt((a.wx - b.wx) ^ 2 + (a.wy - b.wy) ^ 2) end, 7)
      local t = {}
      for _, c in ipairs(out) do t[#t + 1] = c.title end
      ORDER = table.concat(t, ',')
      for _, c in ipairs(out) do if c.id == 'grind' then GRIND = c.text end; if c.id == 'fp' then FAR = c.text end end
    """)
    g = lua.globals()
    check(g.ORDER == "Catch up,Upgrade,Far,Class quest,Grind,Rest", "most important first, same rank keeps its order (%s)" % g.ORDER)
    check(g.GRIND == "250 yd, ~1 min. Kill boars." and g.FAR.startswith("Another continent."), "how far, minus the area's size: %s / %s" % (g.GRIND, g.FAR))

    lua.execute(LEVEL21 + """
      SF.Refresh(); RunTimers()
      RunTickers(4); SF.Replan(); RunTimers()   -- the class quest scan runs in the background
      local function find(pat)
        for _, c in ipairs(SF.UI.suggCards) do if c._shown and (c.title._text or ''):find(pat) then return c end end
      end
      local c = find('Warrior Training')
      CQ_ID = c and c.id
      BODY = c and PlainText(c.body._text) or ''
      BTN = c and ((c.go._shown and 'Go ' or '') .. (c.add._shown and 'Add ' or '') .. (c.later._shown and 'Later' or '')) or ''
      -- Go: the arrow points there, the button says Stop; Go again: back to the route
      ROUTE_LABEL = SF.Map.Current() and SF.Map.Current().label
      SF.UI.onGo(CQ_ID); RunTimers()
      GOAL = SF.Map.Current() and SF.Map.Current().label
      STOP = find('Warrior Training').go.label._text
      SF.UI.onGo(CQ_ID); RunTimers()
      BACK = SF.Map.Current() and SF.Map.Current().label
      -- Go, then walk there: the arrow is back on the route by itself
      SF.UI.onGo(CQ_ID)
      local p = SF.Map.goal.point
      local px, py = SF.Game.PlayerWorld()
      SF.Locate_test_offset = { p.wx - px, p.wy - py }
      local orig = SF.Game.PlayerWorld
      SF.Game.PlayerWorld = function() local x, y, i = orig(); return x + SF.Locate_test_offset[1], y + SF.Locate_test_offset[2], i end
      SF.Map.UpdateArrow(); RunTimers()
      ARRIVED = SF.Map.goal == nil and SF.Map.Current() and SF.Map.Current().label
      SF.Game.PlayerWorld = orig
      SF.Replan(); RunTimers()
      -- Add to route: its take step is planned in, the card goes away
      SF.UI.onAdd(CQ_ID); RunTimers()
      ADDED = StigfinnarenChar.added[CQ_ID] == true and not find('Warrior Training')
      local steps = SF.AddedSteps()
      ADD_STEPS = #steps
      local inf = steps[1] and SF.UI.extra.info[steps[1]]
      PLANNED = inf and inf.reasons[1]
      -- Later on the added step takes it out again
      SF.UI.onLater(steps[1]); RunTimers()
      REMOVED = StigfinnarenChar.added[CQ_ID] == nil and find('Warrior Training') ~= nil
      -- more cards than fit: 3, and "+N more"
      local orig = SF.RankSuggestions
      SF.RankSuggestions = function(cards, ...)
        for i = 1, 4 do cards[#cards + 1] = { id = 'x' .. i, title = 'Extra ' .. i, text = 'Something.' } end
        return orig(cards, ...)
      end
      SF.Replan(); RunTimers()
      local function n() local k = 0 for _, c in ipairs(SF.UI.suggCards) do if c._shown then k = k + 1 end end return k end
      SHOWN, MORE = n(), SF.UI.suggMore._shown and SF.UI.suggMore.label._text
      SF.UI.suggMore:GetScript('OnClick')(SF.UI.suggMore)
      OPEN, LESS = n(), SF.UI.suggMore.label._text
      SF.RankSuggestions = orig
      ERRS = 0
      for _, m in pairs(PRINTED) do if m:find('Error in') then ERRS = ERRS + 1 end end
    """)
    print("        class quest card: %s [%s]" % (g.BODY, g.BTN))
    check(re.match(r"[\d ]+ yd, ~\d+ min\. ", g.BODY or "") and g.BTN == "Go Add Later", "the class quest card says how far, with Go, Add to route and Later")
    print("        arrow: %s -> Go: %s (button %s) -> Go again: %s, walked there: %s" % (g.ROUTE_LABEL, g.GOAL, g.STOP, g.BACK, g.ARRIVED))
    check(g.GOAL and g.GOAL.startswith("Take: Warrior Training") and g.STOP == "Stop" and g.BACK == g.ROUTE_LABEL,
          "Go: the arrow shows the way there; Go again: back to the route")
    check(g.ARRIVED == g.ROUTE_LABEL, "arriving puts the arrow back on the route")
    check(g.ADDED and g.ADD_STEPS >= 2 and g.PLANNED == "you added it", "Add to route: its steps are planned in (%s steps, %s)" % (g.ADD_STEPS, g.PLANNED))
    check(g.REMOVED, "Later on an added step takes the quest out again")
    check(g.SHOWN == 3 and g.MORE and g.MORE.startswith("+") and g.OPEN > 3 and g.LESS == "Show less",
          "3 cards, \"%s\" opens the rest (%s), \"Show less\"" % (g.MORE, g.OPEN))
    check(g.ERRS == 0, "no errors")


def quest_search_test(tug):
    print("\n24d) Find any quest and add it to the route (with the quests before it), dungeon focus brings Attune's quests")
    lua = make_player(tug, "")
    lua.execute("""
      SF = ADDON_NS
      local S = SF.Search
      local Q = { [1] = { name = 'Gnoll Hunt', questLevel = 22 }, [2] = { name = 'The Gnoll Leader', questLevel = 24, preQuestSingle = { 1 } },
                  [3] = { name = 'Bad Gnolls', questLevel = 30 }, [4] = { name = 'Gnolls for the Horde', questLevel = 22, requiredRaces = 2 },
                  [5] = { name = 'Kill the Gnoll King', questLevel = 25, preQuestGroup = { 2, 6 } }, [6] = { name = 'Gnoll Scouts', questLevel = 24 },
                  [7] = { name = 'Old Gnolls', questLevel = 22 } }
      local done = { [7] = true }
      local G = {
        AllQuestIds = function() return { 1, 2, 3, 4, 5, 6, 7 } end,
        Questie = function(id, f) return Q[id] and Q[id][f] end,
        IsCompleted = function(id) return done[id] end, LogQuest = function() return nil end,
      }
      G.MissingPre = function(id)
        local miss
        local single = Q[id].preQuestSingle
        if single then
          local ok = false
          for _, p in ipairs(single) do if done[p] then ok = true end end
          if not ok then miss = { any = single } end
        end
        if Q[id].preQuestGroup then
          local all = {}
          for _, p in ipairs(Q[id].preQuestGroup) do if not done[p] then all[#all + 1] = p end end
          if #all > 0 then miss = miss or {}; miss.all = all end
        end
        return miss
      end
      local player = { level = 22, race = 'human', class = 'warrior' }
      local function names(t) local o = {} for _, r in ipairs(t) do o[#o + 1] = r.id end return table.concat(o, ',') end
      FIND = names(S.Find('gnoll', G, { player = player }))
      START = names(S.Find('Gnoll', G, { player = player, limit = 2 }))
      BYID = names(S.Find('5', G, { player = player }))
      NONE = #S.Find('troll', G, { player = player })
      CHAIN = table.concat(S.Chain(5, G), ',')
      AFTER = table.concat(S.After(2, G) or {}, ',')
    """)
    g = lua.globals()
    check(g.FIND == "1,6,7,2,5,3", "part of the name: starting with it first, then closest to your level, not the Horde's (%s)" % g.FIND)
    check(g.START == "1,6" and g.BYID == "5" and g.NONE == 0, "limit, by id, nothing found")
    check(g.CHAIN == "1,2,6,5" and g.AFTER == "1", "a quest comes with the ones before it, first to last (%s)" % g.CHAIN)

    lua.execute(LEVEL21 + """
      QFIELDS[40601] = { name = 'Gnoll Hunt', questLevel = 21 }
      QFIELDS[40600] = { name = 'The Gnoll Leader', questLevel = 22, preQuestSingle = { 40601 } }
      QFIELDS[40602] = { name = 'Into the Ruins', questLevel = 22, zoneOrSort = 1581, objectives = { {} } }
      QFIELDS[40603] = { name = 'Gnolls for the Horde', questLevel = 21, requiredRaces = 2 }
      QFIELDS[40604] = { name = 'Deadmines Extra', questLevel = 22 }
      SF.Search.index = nil   -- the names above are new
      SF.Refresh(); RunTimers()
      -- the magnifier opens the search; typing finds them
      SF.UI.searchBtn:GetScript('OnClick')(SF.UI.searchBtn)
      OPEN = SF.UI.secSearch._shown
      SF.UI.searchBox:SetText('gnoll'); SF.UI.searchBox:GetScript('OnTextChanged')(SF.UI.searchBox)
      local function rows()
        local t = {}
        for _, r in ipairs(SF.UI.searchRows) do if r._shown then t[#t + 1] = PlainText(r.text._text) .. (r.note._text ~= '' and (' [' .. r.note._text .. ']') or '') end end
        return table.concat(t, ' | ')
      end
      ROWS = rows()
      -- click the leader: it and the hunt before it go into the route
      for _, r in ipairs(SF.UI.searchRows) do if r._shown and r.res.id == 40600 then r:GetScript('OnClick')(r) end end
      RunTimers()
      ADDED = (StigfinnarenChar.added[40600] and StigfinnarenChar.added[40601]) and true or false
      PICK_CLOSES = not SF.UI.secSearch._shown
      SF.UI.OpenSearch('gnoll')
      AFTER_CLICK = rows()
      local leaderTake
      for _, s in ipairs(SF.AddedSteps()) do if s.key == 'add:QA:40600' then leaderTake = s end end
      AFTER_Q = leaderTake and leaderTake.quests[1].after and leaderTake.quests[1].after[1]
      SF.UI.searchBox:GetScript('OnEscapePressed')(SF.UI.searchBox)
      CLOSED = not SF.UI.secSearch._shown
      -- /sf add: a dungeon quest whose objective is inside: last on the route, says where
      SlashCmdList.STIGFINNAREN('add into the ruins'); RunTimers()
      local inf, last = SF.UI.extra.info
      for _, s in ipairs(SF.AddedSteps()) do
        if s.key == 'add:QC:40602' then DUNGEON = inf[s] and inf[s].reasons[1] end
      end
      -- its hand-in waits for the dungeon part
      local order = {}
      SF.Replan(); RunTimers()
      SLASH_NONE = nil
      SlashCmdList.STIGFINNAREN('add zzzz'); RunTimers()
      for _, m in pairs(PRINTED) do if m:find('No quest called') then SLASH_NONE = true end end
      -- dungeon focus: Attune's quest that TUG doesn't have joins the route
      LOADED['Attune'] = true
      AttuneLang = { DUNGEONS = 'Dungeons' }
      Attune_Data = { attunes = { { ID = 1, NAME = 'Deadmines', GROUP = 'Dungeons', FACTION = 'Alliance', LEVELS = '17-26' } },
                      steps = { { ID_ATTUNE = 1, ID_WOWHEAD = 40604, TYPE = 'Pick Up', LOCATION = 'Westfall' } } }
      SF.Insights.ResetAttune()
      SF.SetFocus('Deadmines'); RunTimers()
      FOCUS_ADDED = false
      for _, s in ipairs(SF.AddedSteps()) do if s.key == 'add:QA:40604' and s.focus then FOCUS_ADDED = true end end
      FOCUS_NOW = SF.result.current and SF.result.current.key
      -- Later on the focus tab: the quest leaves the focus, not TUG
      SF.UI.card.later:GetScript('OnClick')(SF.UI.card.later)
      ASK_FOCUS = PlainText(SF.UI.laterAsk.other.label._text)
      SF.UI.laterAsk.other:GetScript('OnClick')(SF.UI.laterAsk.other); RunTimers()
      SKIP_OUT = not (SF.FocusQuests() or {})[40604] and StigfinnarenChar.later[40604] == nil
        and StigfinnarenChar.focus == 'Deadmines'
      for _, m in pairs(PRINTED) do if m:find('out of the focus') then SKIP_SAID = true end end
      SKIP_NOW = SF.result.current and SF.result.current.key
      SF.SetFocus('Deadmines'); RunTimers()
      SKIP_BACK = (SF.FocusQuests() or {})[40604] and true or false
      SF.SetFocus(nil); RunTimers()
      FOCUS_GONE = true
      for _, s in ipairs(SF.AddedSteps()) do if s.quests[1].id == 40604 then FOCUS_GONE = false end end
      -- focus on any quest: Focus on a search row; the route is that quest and the one before it
      StigfinnarenChar.added = {}
      SF.UI.OpenSearch('gnoll leader')
      for _, r in ipairs(SF.UI.searchRows) do
        if r._shown and r.res.id == 40600 then QF_BUTTON = r.focus:IsShown(); r.focus:GetScript('OnClick')(r.focus) end
      end
      RunTimers()
      QF_ID = StigfinnarenChar.focusQuest
      QF_TAB = SF.UI.secTabs._shown and PlainText(SF.UI.tabFocus.label._text)
      local ids = SF.FocusQuests() or {}
      QF_IDS = (ids[40600] and ids[40601]) and true or false
      QF_NOW = SF.result.current and SF.result.current.todoQuests[1].id
      QF_ONLY = true
      for _, s in ipairs(SF.result.upcoming or {}) do
        local q = s.todoQuests and s.todoQuests[1]
        if not (q and ids[q.id]) then QF_ONLY = false end
      end
      -- the quest is done: the focus ends by itself
      COMPLETED[40600] = true; COMPLETED[40601] = true; SF.Game.LoadCompleted()
      SF.Refresh(); RunTimers()
      QF_END = StigfinnarenChar.focus == nil and StigfinnarenChar.focusQuest == nil
      for _, m in pairs(PRINTED) do if m:find('Focus done: The Gnoll Leader') then QF_SAID = true end end
      -- /sf focus with a quest name
      SlashCmdList.STIGFINNAREN('focus into the ruins'); RunTimers()
      QF_SLASH = StigfinnarenChar.focusQuest
      SF.SetFocus(nil); RunTimers()
      ERRS = 0
      for _, m in pairs(PRINTED) do if m:find('Error in') then ERRS = ERRS + 1 end end
    """)
    print("        search 'gnoll': " + str(g.ROWS))
    check(g.OPEN and "The Gnoll Leader" in g.ROWS and "Gnoll Hunt" in g.ROWS and "Horde" not in g.ROWS,
          "the magnifier opens the search, typing lists your quests (not the Horde's)")
    print("        after the click: " + str(g.AFTER_CLICK))
    check(g.ADDED and g.PICK_CLOSES and "The Gnoll Leader" in g.AFTER_CLICK and "[added]" in g.AFTER_CLICK and g.AFTER_Q == 40601,
          "a click adds it and the quest before it (the dropdown closes); it's taken after that one is handed in")
    check(g.CLOSED, "Esc closes the search")
    check(g.DUNGEON == "inside Ruins of Lordaeron", "/sf add: a quest done inside a dungeon says so (%s)" % g.DUNGEON)
    check(g.SLASH_NONE, "/sf add with no match says so")
    check(g.FOCUS_ADDED and g.FOCUS_GONE and g.FOCUS_NOW == "add:QA:40604", "focus on Deadmines brings its quest TUG doesn't have (it is Now: %s); focus off takes it out" % g.FOCUS_NOW)
    check(g.ASK_FOCUS == "Out of the focus", "Later on the focus tab asks first: %s" % g.ASK_FOCUS)
    check(g.SKIP_OUT and g.SKIP_SAID and g.SKIP_NOW != "add:QA:40604" and g.SKIP_BACK,
          "Later on the focus tab takes the quest out of the focus (not TUG); focusing again brings it back")
    check(g.QF_BUTTON and g.QF_ID == 40600 and g.QF_IDS and g.QF_TAB and "The Gnoll Leader" in g.QF_TAB,
          "Focus on a search row: the route tab is the quest and the one before it (%s)" % g.QF_TAB)
    check(g.QF_NOW in (40600, 40601) and g.QF_ONLY, "Now and Next are only the focus quests (Now: %s)" % g.QF_NOW)
    check(g.QF_END and g.QF_SAID, "the focus ends by itself when the quest is done")
    check(g.QF_SLASH == 40602, "/sf focus <quest name> focuses that quest (%s)" % g.QF_SLASH)
    check(g.ERRS == 0, "no errors")


def later_ask_test(tug):
    print("\n24e) Later asks first: skip for now (back when the route comes near it again) or the other choice")
    lua = make_player(tug, "")
    lua.execute(LEVEL21 + """
      SF = ADDON_NS
      SF.Refresh(); RunTimers()
      local cur = SF.result.current
      local q = cur and cur.todoQuests and cur.todoQuests[1]
      QID = q and q.id
      -- Later only asks; nothing moves yet
      SF.UI.card.later:GetScript('OnClick')(SF.UI.card.later)
      local ask = SF.UI.laterAsk
      ASK = SF.UI.secAsk:IsShown() and PlainText(ask.title._text) .. ' | ' .. PlainText(ask.skip.label._text) .. ' | '
        .. PlainText(ask.skip.desc._text) .. ' | ' .. PlainText(ask.other.label._text)
      STILL = SF.result.current == cur
      BACK = SF.UI.laterBack
      -- the comeback step is further on the route, never this quest's own step
      BACK_OK = true
      if BACK then
        BACK_OK = BACK.steps > SF.COMEBACK_GAP and (BACK.why == 'near' or BACK.why == 'part')
      end
      -- Cancel: nothing happens
      ask.cancel:GetScript('OnClick')(ask.cancel)
      CANCEL = not SF.UI.secAsk:IsShown() and SF.result.current == cur and StigfinnarenChar.postpone[QID] == nil
      -- Skip for now: out of the route, in the Later list with when it's back
      SF.UI.card.later:GetScript('OnClick')(SF.UI.card.later)
      ask.skip:GetScript('OnClick')(ask.skip); RunTimers()
      GONE = true
      for _, s in ipairs({ SF.result.current, unpack(SF.result.upcoming or {}) }) do
        for _, x in ipairs(s.todoQuests or {}) do if x.id == QID then GONE = false end end
      end
      LIST = ''
      for _, l in ipairs(SF.UI.laterList or {}) do if l.id == QID then LIST = l.note end end
      -- the step it waits for gets done: it's back on the route
      local doneKey
      for _, g in ipairs(SF.sync.guides) do for _, st in ipairs(g.steps) do if st.status == 'done' then doneKey = doneKey or st.key end end end
      StigfinnarenChar.postpone[QID].after = doneKey
      SF.Refresh(); RunTimers()
      BACK_AGAIN = StigfinnarenChar.postpone[QID] == nil
      ERRS = 0
      for _, m in pairs(PRINTED) do if m:find('Error in') then ERRS = ERRS + 1 end end
    """)
    g = lua.globals()
    print("        ask: " + str(g.ASK))
    check(g.ASK and g.ASK.startswith("Later: ") and "Skip for now" in g.ASK and "Back " in g.ASK and g.STILL,
          "Later opens a question that says when the quest comes back; nothing moves yet")
    check(g.BACK_OK, "the comeback is a step further on (near the quest again, or the part's end)")
    check(g.CANCEL, "Cancel leaves everything as it was")
    check(g.GONE and str(g.LIST).startswith("back"), "Skip for now: out of the route, under Later with when it's back (%s)" % g.LIST)
    check(g.BACK_AGAIN, "when the step it waits for is done, the quest is back")
    check(g.ERRS == 0, "no errors")


def log_full_test():
    print("\n24f) A full quest log holds new quests back; a hand-in waits for its Take")
    lua = new_lua()
    load_addon_file(lua, "Parser.lua")
    load_addon_file(lua, "Sync.lua")
    lua.execute(FAKE_GAME)
    lua.execute("""
      local text = '[N 20-22 Test]\\n[QA101] Take one\\n[QT102] Hand in two\\n[QA102] Take two\\n'
        .. '[QC101] Do one\\n[QT101] Hand in one\\n'
      G1 = { SF.Parser.ParseGuide(text, 1) }
      local function game(n, extra)
        local log = {}
        for i = 1, n do log[900 + i] = { complete = false, objectives = {} } end
        for id, q in pairs(extra or {}) do log[id] = q end
        local G = MakeGame({ level = 20, log = log })
        G.LogQuests = function() return log end
        G.LogCount = function() local c = 0; for _ in pairs(log) do c = c + 1 end; return c end
        G.LogMax = function() return 20 end
        return G
      end
      local function order(r)
        local out = {}
        for _, s in ipairs(r.queue) do out[#out + 1] = SF.Sync.Label(s, GAME) end
        return table.concat(out, ' / ')
      end
      GAME = game(0)
      local r = SF.Sync.Run(G1, GAME, { later = {}, sticky = {} })
      ROOM = order(r); ROOM_FULL = r.logFull
      GAME = game(20)
      r = SF.Sync.Run(G1, GAME, { later = {}, sticky = {} })
      FULL = order(r); FULL_INFO = r.logFull
      FULL_SKIPPED = #r.skipped
      -- full, but quest 101 is already in the log: its own steps go on
      GAME = game(19, { [101] = { complete = false, objectives = {} } })
      r = SF.Sync.Run(G1, GAME, { later = {}, sticky = {} })
      HAS = order(r); HAS_IDLE = #r.logFull.idle
    """)
    g = lua.globals()
    print("        room: " + str(g.ROOM))
    print("        full: " + str(g.FULL))
    print("        full, 101 in log: " + str(g.HAS))
    check(str(g.ROOM).index("Take: Quest 102") < str(g.ROOM).index("Turn in: Quest 102") and g.ROOM_FULL is None,
          "a hand-in TUG puts before its Take waits until the quest is taken")
    check("Take" not in str(g.FULL) and g.FULL_INFO.count == 20 and g.FULL_INFO.max == 20,
          "20/20 in the log: no Take on the route, and the result says the log is full")
    check(g.FULL_SKIPPED == 0, "quests held by a full log are not listed as skipped")
    check(g.FULL_INFO.idle[1] == 901 and len(list(g.FULL_INFO.idle.values())) == 20,
          "log quests no step uses are named as safe to drop")
    check("Do: Quest 101" in str(g.HAS) and "Take" not in str(g.HAS) and g.HAS_IDLE == 19,
          "a quest already in a full log keeps its own steps")


def playthrough_quick(wow):
    """The play-through bot (tests/playthrough.py) to level 6: a real level-up on the real
    TUG and QuestieDB, through the whole addon. Skipped without QuestieDB."""
    print("\n40) Play-through bot, quick (level 1 to 6)")
    import subprocess
    qdb = os.path.join(wow, "_forever_", "Interface", "AddOns", "QuestieDB")
    if not os.path.isdir(qdb):
        print("        QuestieDB not installed: skipped")
        return
    here = os.path.dirname(os.path.abspath(__file__))
    env = dict(os.environ, PYTHONIOENCODING="utf-8")
    p = subprocess.run([sys.executable, "-W", "ignore", os.path.join(here, "playthrough.py"), "--quick", "--wow", wow],
                       capture_output=True, text=True, encoding="utf-8", env=env)
    for l in p.stdout.splitlines():
        if l.startswith(("End:", "Level ", "Stuck", "Errors")):
            print("        " + l)
    check(p.returncode == 0, "the bot levels to 6 with no errors, no stuck step and no full log"
          + ("" if p.returncode == 0 else ": " + (p.stdout + p.stderr)[-400:]))


def route_end_test(tug):
    print("\n24g) When the guide runs out: outgrown quests come back, then a grind step to the next level")
    lua = new_lua()
    load_addon_file(lua, "Parser.lua")
    load_addon_file(lua, "Sync.lua")
    lua.execute(FAKE_GAME)
    lua.execute("""
      local old = '[N 10-12 Old]NN[QA201] Take old oneNNRun to [G40,50Elwynn Forest]NN[QT201] Hand in old oneNN[QA202] Take gray oneNN'
      local new = '[N 20-22 New]NN[QA301] Take new oneNN'
      local function run(newDone)
        local G = MakeGame({ level = 20, levels = { [201] = 17, [202] = 9, [301] = 21 },
                             completed = { [301] = newDone or nil } })
        GAME = G
        return SF.Sync.Run({ SF.Parser.ParseGuide(old, 1), SF.Parser.ParseGuide(new, 2) }, G, { later = {}, sticky = {} })
      end
      local function labels(r)
        local out = {}
        for _, s in ipairs(r.queue) do out[#out + 1] = SF.Sync.Label(s, GAME) end
        return table.concat(out, ' / ')
      end
      local r = run(false)
      WITH_NEW = labels(r); WITH_NEW_KEPT = r.keptOld
      r = run(true)
      ONLY_OLD = labels(r); ONLY_OLD_KEPT = r.keptOld
    """.replace("NN", "\\n"))
    g = lua.globals()
    print("        newer part left: " + str(g.WITH_NEW))
    print("        nothing newer:   " + str(g.ONLY_OLD))
    check(g.WITH_NEW == "Take: Quest 301" and not g.WITH_NEW_KEPT,
          "a part you outgrew stays out while the guide has newer steps")
    check(g.ONLY_OLD_KEPT and "Take: Quest 201" in str(g.ONLY_OLD) and "Quest 202" not in str(g.ONLY_OLD)
          and "Go to" not in str(g.ONLY_OLD) and "Run to" not in str(g.ONLY_OLD),
          "nothing newer: its quests come back (gray ones and its walks stay out)")

    lua = make_player(tug, "")
    lua.execute(LEVEL21 + """
      for _, gd in ipairs(SF.guides) do
        for _, s in ipairs(gd.steps) do
          for _, q in ipairs(s.quests) do COMPLETED[q.id] = true; SF.Game.MarkCompleted(q.id) end
          if #s.quests == 0 then StigfinnarenChar.sticky[s.key] = true end  -- TUG's own grind and walk steps
        end
      end
      SF.Refresh(); RunTimers()
      local cur = SF.result.current
      END_WHY = cur and string.format('%s guide=%s added=%s', tostring(cur.key), tostring(cur.guide and cur.guide.name), tostring(cur.added))
      END_LABEL = cur and SF.Sync.Label(cur, SF.Game)
      END_KIND = cur and cur.kind
      END_XP = cur and cur.xp
      SF.UI.card.done:GetScript('OnClick')(SF.UI.card.done); RunTimers()
      AFTER_DONE = SF.result.current == nil
    """)
    g = lua.globals()
    print("        every quest done at 21: " + str(g.END_LABEL) + "  " + str(g.END_WHY))
    check(g.END_KIND == "xp" and g.END_XP == 22 and str(g.END_LABEL).startswith("Grind"),
          "the guide is done below max level: Now is a grind step to the next level")
    check(g.AFTER_DONE, "Done on it: no grind step until the next level")


def unfinished_handin_test():
    print("\n24h) A hand-in for an unfinished quest gets a Do step first (TUG only says it in text)")
    lua = new_lua()
    load_addon_file(lua, "Parser.lua")
    load_addon_file(lua, "Sync.lua")
    lua.execute(FAKE_GAME)
    lua.execute("""
      local text = '[N 20-22 Test]\\n[QT400] Hand in the old one\\n[QA401] Take it\\nGo upstairs and loot the Box.\\n'
        .. '[QT401] Hand in it\\n[QA402] Take next\\n'
      local function run(log)
        GAME = MakeGame({ level = 20, log = log, completed = { [400] = true } })
        local r = SF.Sync.Run({ SF.Parser.ParseGuide(text, 1) }, GAME, { later = {}, sticky = {} })
        local out = {}
        for _, st in ipairs(r.queue) do out[#out + 1] = SF.Sync.Label(st, GAME) end
        return table.concat(out, ' / '), r
      end
      local r
      OPEN, r = run({ [401] = { complete = false, objectives = { { text = 'Letter', done = false } } } })
      local first = r.queue[1]
      OPEN_TIP = first and first.notes and first.notes[1]
      DONE = run({ [401] = { complete = true, objectives = { { text = 'Letter', done = true } } } })
      TALK = run({ [401] = { complete = true, objectives = {} } })
    """)
    g = lua.globals()
    print("        letter not looted: " + str(g.OPEN))
    print("        letter looted:     " + str(g.DONE))
    check(str(g.OPEN).startswith("Do: Quest 401 / Turn in: Quest 401"),
          "unfinished in the log, no Do step in the guide: Do comes before the hand-in")
    check(g.OPEN_TIP == "Go upstairs and loot the Box.", "the Do step carries TUG's tip")
    check(str(g.DONE).startswith("Turn in: Quest 401") and str(g.TALK).startswith("Turn in: Quest 401"),
          "finished (or nothing to do): straight to the hand-in")
    # a dungeon quest in your log: off the route until you say yes to the run (or it's finished)
    lua.execute("""
      local text = '[N 24-26 Test]\\n[QC500] Kill in the dungeon\\n[QT500] Hand it in\\n[QA501] Take next\\n'
      local function run(log, yes)
        GAME = MakeGame({ level = 25, log = log })
        GAME.QuestDungeonZone = function(id) return id == 500 and 717 or nil end
        local r = SF.Sync.Run({ SF.Parser.ParseGuide(text, 1) }, GAME, { later = {}, sticky = {}, dungeonYes = yes })
        local out = {}
        for _, st in ipairs(r.queue) do out[#out + 1] = SF.Sync.Label(st, GAME) end
        return table.concat(out, ' / ')
      end
      local open = { [500] = { complete = false, objectives = { { text = 'Kills', done = false } } } }
      DNO = run(open)
      DYES = run(open, { [717] = true })
      DDONE = run({ [500] = { complete = true, objectives = { { text = 'Kills', done = true } } } })
    """)
    print("        dungeon quest, no run: %s | yes: %s | finished: %s" % (g.DNO, g.DYES, g.DDONE))
    check(g.DNO == "Take: Quest 501", "unfinished dungeon quest in your log, no yes to the run: not on the route")
    check(str(g.DYES).startswith("Do: Quest 500") and str(g.DDONE).startswith("Turn in: Quest 500"),
          "yes to the run: its steps are back; finished: its hand-in is on the route")


def leftover_test():
    print("\n24j) Follow the part you're in: steps left in outgrown parts wait until they're on the way")
    lua = new_lua()
    load_addon_file(lua, "Parser.lua")
    load_addon_file(lua, "Sync.lua")
    load_addon_file(lua, "Router.lua")
    lua.execute(FAKE_GAME)
    lua.execute("""
      local text1 = '[N 10-12 Old]\\n[QA399] Take old\\n[QT400] Hand in the old one\\n'
      local text2 = '[N 13-15 Now]\\n[QA401] Take it\\n[QT401] Hand in it\\n'
      GAME = MakeGame({ level = 13, log = { [400] = { complete = true, objectives = {} } }, completed = { [399] = true } })
      local r = SF.Sync.Run({ SF.Parser.ParseGuide(text1, 1), SF.Parser.ParseGuide(text2, 2) }, GAME, { later = {}, sticky = {} })
      local old, take
      for _, st in ipairs(r.queue) do
        for _, q in ipairs(st.todoQuests or {}) do
          if q.id == 400 then old = st elseif q.id == 401 and q.kind == 'QA' then take = st end
        end
      end
      FLAGS = tostring(old and old.leftover) .. ',' .. tostring(take and take.leftover)
      -- positions on a line: you at 0, the part you're in close, the old hand-in far or close
      local X = {}
      local function pt(s) return { _x = X[s] } end
      local function dist(a, b) return math.abs(a._x - b._x) end
      local function plan(oldAt)
        X[old], X[take] = oldAt, 50
        for _, st in ipairs(r.queue) do X[st] = X[st] or 60 end
        local q, ex = SF.Router.Defer(r.queue, {}, { _x = 0 }, pt, dist, function(id) return id == 400 end)
        if #q == 0 then q, ex = ex, {} end
        local p = SF.Router.Plan({ queue = q, extras = ex, start = { _x = 0 }, point = pt, dist = dist })
        local out = {}
        for _, st in ipairs(p.route) do out[#out + 1] = SF.Sync.Label(st, GAME) end
        return table.concat(out, ' / ')
      end
      FAR = plan(3000)
      NEAR = plan(150)
      -- a Take on the route needs the old one handed in first: it doesn't wait
      take.todoQuests[1].after = { 400 }
      NEEDED = plan(3000)
    """)
    g = lua.globals()
    print("        far: %s | close: %s | needed: %s" % (g.FAR, g.NEAR, g.NEEDED))
    check(g.FLAGS == "true,nil", "a step left in an outgrown part is a leftover, the part you're in is not (%s)" % g.FLAGS)
    check(str(g.FAR).startswith("Take: Quest 401") and "Quest 400" not in str(g.FAR),
          "a far leftover hand-in doesn't lead the route, it waits")
    check("Turn in: Quest 400" in str(g.NEAR), "a leftover hand-in close to the route comes along on the way")
    check(str(g.NEEDED).startswith("Turn in: Quest 400"), "a leftover a quest on the route needs stays on the route")
    # "Follow TUG exactly": TUG's order stays; a ready hand-in goes next to the step it is nearest to
    lua.execute("""
      local function st(key, x, kind, qk) return { key = key, kind = kind or 'do', _x = x,
        quests = { { id = #key + x, kind = qk or 'QC' } }, todoQuests = { { id = #key + x, kind = qk or 'QC' } } } end
      local a, b, c, d = st('a', 100), st('b', 900), st('c', 200), st('d', 800)
      local h = st('h', 210, 'turnin', 'QT')
      local function pt(s) return { _x = s._x } end
      local function dist(p, q) return math.abs(p._x - q._x) end
      local function keys(r) local t = {} for _, s in ipairs(r.route) do t[#t + 1] = s.key end return table.concat(t, '') end
      local o = { queue = { a, b, c, d, h }, start = { _x = 0 }, point = pt, dist = dist,
                  ready = function(s) return s == h end }
      FREE = keys(SF.Router.Plan(o))
      o.strict = true
      STRICT = keys(SF.Router.Plan(o))
    """)
    print("        nearest first: %s | TUG exactly: %s" % (g.FREE, g.STRICT))
    check(g.FREE != "abcdh" and g.STRICT == "abchd",
          "Follow TUG exactly: TUG's order, a ready hand-in next to the nearest step (%s)" % g.STRICT)
    # Zone mode in the router: only the running counts; a step with no place goes last
    lua.execute("""
      local function st(key, x, map, kind, qk, id) local q = { id = id or (#key + (x or 0)), kind = qk or 'QC' }
        return { key = key, kind = kind or 'do', _x = x, _map = map, quests = { q }, todoQuests = { q } } end
      -- zone 1 (you're in it): a, b, c and a hand-in h for a quest done in zone 2 (d); zone 2: e, d
      local a, n, b, c = st('a', 900, 1), st('n'), st('b', 100, 1), st('c', 500, 1)
      local d, h, e = st('d', 300, 2, 'do', 'QC', 77), st('h', 110, 1, 'turnin', 'QT', 77), st('e', 50, 2)
      local function pt(s) return s._x and { _x = s._x, map = s._map } or nil end
      local function dist(p, q) return math.abs(p._x - q._x) end
      local function keys(r) local k = {} for _, s in ipairs(r.route) do k[#k + 1] = s.key end return table.concat(k, '') end
      -- a quest whose objective has no place: its hand-in (here in zone 1) waits for it
      local nd, nt = st('p', nil, nil, 'do', 'QC', 99), st('P', 120, 1, 'turnin', 'QT', 99)
      local function plan() return keys(SF.Router.Plan({ queue = { a, nt, n, e, d, b, h, nd, c }, start = { _x = 0, map = 1 },
        point = pt, dist = dist, zone = true })) end
      -- zone 2 just over the border: planned together with zone 1 (d before its hand-in h)
      BORDER = plan()
      -- zone 2 far away: zone 1 first
      d._x, e._x = -9000, -9100
      ZONE = plan()
    """)
    print("        zone mode: %s" % g.ZONE)
    check(g.ZONE[:3] == "bca" and g.ZONE[3:5] in ("ed", "de") and g.ZONE[5:] in ("hnpP", "hpPn", "hpnP") and g.ZONE.index("p") < g.ZONE.index("P"),
          "Zone mode: the zone you're in first (fastest order), then the next zone; a hand-in waits for its zone (%s)" % g.ZONE)
    check(g.BORDER.index("e") < g.BORDER.index("a") and g.BORDER.index("d") < g.BORDER.index("h"),
          "Zone mode: what lies just over the zone's border is done on the same trip (%s)" % g.BORDER)
    # a group: a step waits only when its part is old for everyone who still needs it
    load_addon_file(lua, "Group.lua")
    # "Shared quests only": just what everyone needs; flights stay; past someone's horizon counts as shared
    lua.execute("""
      local GP = SF.Group
      local g = { order = 1 }
      local function st(i, nq) return { index = i, guide = g, quests = nq == 0 and {} or { { id = i } } } end
      local both, mine, fly, far = st(1), st(2), st(3, 0), st(50)
      local view = { names = { 'Me', 'Friend' }, horizon = { Me = 100050, Friend = 100010 },
                     needers = { [both] = { 'Me', 'Friend' }, [mine] = { 'Me' }, [fly] = { 'Me' }, [far] = { 'Me' } } }
      local q, _, on = GP.OnlyShared(view, { both, mine, fly, far }, {})
      local out = {}
      for _, s in ipairs(q) do out[#out + 1] = s.index end
      SHARED = table.concat(out, ',') .. '/' .. tostring(on)
      local q2, _, on2 = GP.OnlyShared(view, { mine, fly }, {})
      SHARED = SHARED .. ' | ' .. #q2 .. '/' .. tostring(on2)
    """)
    check(g.SHARED == "1,3,50/true | 2/false",
          "shared quests only: what everyone needs, plus flights; nothing shared -> everything (%s)" % g.SHARED)
    lua.execute("""
      local GP = SF.Group
      local part = { maxLevel = 12 }
      local mine = { guide = part, leftover = true }
      local view = { needers = { [mine] = { 'Me', 'Friend' } } }
      local function ask(friendLevel)
        return tostring(GP.Leftover(view, 'Me', { Friend = { level = friendLevel } })(mine))
      end
      GROUP_LEFT = ask(12) .. ',' .. ask(13)
      view.needers[mine] = { 'Friend' }
      mine.leftover = nil
      GROUP_THEIRS = tostring(GP.Leftover(view, 'Me', { Friend = { level = 14 } })(mine))
      -- the leader leads: old for the leader is old for the route, unless the group helps the
      -- friend catch up; a picked part overrides levels
      local slow = { Friend = { level = 12 } }
      view.needers[mine] = { 'Me', 'Friend' }
      mine.leftover = true
      local a = tostring(GP.Leftover(view, 'Me', slow, 'Me', nil, false, 13)(mine))
      local b = tostring(GP.Leftover(view, 'Me', slow, 'Me', 'Friend', false, 13)(mine))
      view.needers[mine] = { 'Friend' }
      mine.leftover = nil
      local c = tostring(GP.Leftover(view, 'Me', slow, 'Me', nil, false, 13)(mine))
      local d = tostring(GP.Leftover(view, 'Me', slow, 'Me', nil, true, 13)(mine))
      local e = tostring(GP.Leftover(view, 'Me', { Lead = { level = 12 } }, 'Lead', nil, false, 13)(mine))
      LEAD = table.concat({ a, b, c, d, e }, ',')
    """)
    print("        leader leads: %s" % g.LEAD)
    check(g.LEAD == "true,false,true,false,false",
          "the leader's part decides what's old; catch-up Yes keeps the slower player's old steps; a pick overrides levels (%s)" % g.LEAD)
    print("        group: friend still in the part / above it: %s | only the friend's, above it: %s" % (g.GROUP_LEFT, g.GROUP_THEIRS))
    check(g.GROUP_LEFT == "false,true", "in a group an old step only waits when it's old for everyone who needs it")
    check(g.GROUP_THEIRS == "true", "a step only a friend needs waits when the friend has outgrown its part")


def zone_mode_test(tug):
    print("\n24l) Zone mode: your quest log, fastest order, no Take steps")
    lua = make_player(tug)
    g = lua.globals()
    lua.execute(LEVEL21 + """
      SF.Refresh(); RunTimers()
      -- a quest TUG takes next, and one TUG never has, both in your log
      local inTug = {}
      for _, gd in ipairs(SF.guides) do for _, st in ipairs(gd.steps) do
        for _, q in ipairs(st.quests) do inTug[q.id] = true end
      end end
      local A
      for _, s in ipairs(SF.sync.queue) do
        if s.kind == 'accept' and not A then A = s.quests[1].id end
      end
      local B
      for id = 1, 3000 do
        if not B and not inTug[id] and not COMPLETED[id] and SF.Game.QuestName(id) then
          local obj = SF.Game.Questie(id, 'objectives')
          if type(obj) == 'table' and next(obj) and SF.Game.Questie(id, 'requiredRaces') ~= 178 then B = id end
        end
      end
      QUESTLOG = { { title = 'A', level = 20, id = A, objectives = { { 'x: 0/5', 'monster', false } } },
                   { title = 'B', level = 20, id = B, objectives = { { 'y: 0/5', 'monster', false } } } }
      StigfinnarenDB.zoneMode = true
      SF.Refresh(); RunTimers()
      local r = SF.UI.result
      local all = { r.current }
      for _, s in ipairs(r.upcoming or {}) do all[#all + 1] = s end
      local takes, hasA, hasB, other = 0, false, false, 0
      for _, s in ipairs(all) do
        if s.kind == 'accept' then takes = takes + 1 end
        for _, q in ipairs(s.quests or {}) do
          if q.id == A then hasA = true elseif q.id == B then hasB = true elseif s.kind == 'do' or s.kind == 'turnin' then other = other + 1 end
        end
      end
      ZONE_AHEAD = tostring(SF.UI.lvl and SF.UI.lvl._text and SF.UI.lvl._text:find('TUG') ~= nil)
      ZONE_MAIN = takes .. '/' .. tostring(hasA) .. '/' .. tostring(hasB) .. '/' .. other .. ' (A=' .. tostring(A) .. ', B=' .. tostring(B) .. ')'
      StigfinnarenDB.zoneMode = false
      SF.Refresh(); RunTimers()
      ZONE_BACK = SF.UI.result.current and SF.UI.result.current.kind
    """)
    print("        " + str(g.ZONE_MAIN) + " | TUG mode again: " + str(g.ZONE_BACK))
    check(str(g.ZONE_MAIN).startswith("0/true/true/0"),
          "Zone mode: the route is your quest log (TUG's quests and others), no Take steps (%s)" % g.ZONE_MAIN)
    check(g.ZONE_BACK is not None, "back to TUG mode: TUG's route again")
    check(g.ZONE_AHEAD == "false", "Zone mode: no \"levels ahead of/behind TUG\" (%s)" % g.ZONE_AHEAD)
    # the quests here that lead on: given in this zone, handed in in another; Questie's breadcrumbs first
    lua.execute("""
      local NZ = SF.NextZone
      local Q = {
        [1] = { startedBy = { { 10 } }, finishedBy = { { 20 } }, level = 25 },                      -- leads on
        [2] = { startedBy = { { 10 } }, finishedBy = { { 11 } }, level = 28 },                      -- stays here
        [3] = { startedBy = { { 10 } }, finishedBy = { { 20 } }, level = 22, breadcrumbForQuestId = 9 }, -- breadcrumb
        [4] = { startedBy = { { 30 } }, finishedBy = { { 20 } }, level = 27 },                      -- given elsewhere
        [5] = { startedBy = { { 10 } }, finishedBy = { { 20 } }, level = 26, taken = true },        -- can't take
      }
      local NPC = { [10] = { [1] = {} }, [11] = { [1] = {} }, [20] = { [2] = {} }, [30] = { [2] = {} } }
      local Game = {
        Questie = function(id, f) local q = Q[id] if not q then return nil end
          if f == 'breadcrumbForQuestId' then return q.breadcrumbForQuestId or 0 end return q[f] end,
        Npc = function(id, f) return f == 'spawns' and NPC[id] or nil end,
        UiMapForArea = function(a) return 100 + a end,
        CanTake = function(id) return not Q[id].taken end,
        QuestName = function(id) return 'Q' .. id end,
        QuestLevel = function(id) return Q[id].level end,
      }
      NZ.list = { { id = 1 }, { id = 2 }, { id = 3, crumb = true }, { id = 4 }, { id = 5 } }
      local ids = {}
      for _, q in ipairs(NZ.Leads(101, { level = 26 }, Game)) do ids[#ids + 1] = q.id end
      LEADS = table.concat(ids, ',')
      NZ.list = nil
    """)
    check(g.LEADS == "3,1", "next zone: quests here handed in elsewhere, breadcrumbs first (%s)" % g.LEADS)


def zone_near_test(tug):
    print("\n24m) Zone mode: a finished quest is handed in when you're next to its NPC")
    # places by quest and kind, in yards east of you; everything else as usual
    setup = """
      SF = ADDON_NS
      AT = {}
      local real = SF.Locate.Point
      SF.Locate.Point = function(step, ref, Game)
        local qs = (step.todoQuests and #step.todoQuests > 0) and step.todoQuests or step.quests or {}
        for _, q in ipairs(qs) do
          local d = AT[q.id .. q.kind]
          if d then
            local x, y, inst = Game.PlayerWorld()
            return { wx = x + d, wy = y, inst = inst, map = Game.PlayerMap(), radius = 0 }
          end
        end
        return real(step, ref, Game)
      end
      function Entry(id, done)
        return { title = 'Q' .. id, level = 21, id = id, complete = done or nil,
                 objectives = { { done and 'x: 5/5' or 'x: 0/5', 'monster', done or false } } }
      end
      function Now()
        local c = SF.UI.result.current
        return c and (c.kind .. ':' .. tostring(c.quests[1] and c.quests[1].id)) or 'nil'
      end
      function InRoute(id)
        for _, s in ipairs(SF.lastRoute or {}) do for _, q in ipairs(s.quests or {}) do if q.id == id then return true end end end
        return false
      end
    """
    lua = make_player(tug)
    g = lua.globals()
    lua.execute(LEVEL21 + setup + """
      StigfinnarenDB.zoneMode = true
      local A, B = 1, 2
      -- you're on A's mobs, B's NPC is 60 yards off; B gets done
      AT = { [A .. 'QC'] = 10, [A .. 'QT'] = -900, [B .. 'QC'] = 300, [B .. 'QT'] = 60 }
      QUESTLOG = { Entry(A), Entry(B) }
      SF.Refresh(); RunTimers(); SF.Refresh(); RunTimers()
      BEFORE = Now():gsub(':' .. A .. '$', ':A')
      -- done, but far away: no reason to leave what you're doing
      AT[B .. 'QT'] = 700
      QUESTLOG = { Entry(A), Entry(B, true) }
      SF.Refresh(); RunTimers()
      FARAWAY = Now():gsub(':' .. A .. '$', ':A')
      -- its NPC is next to you: now; and it stays while you're a little further off
      AT[B .. 'QT'] = 60
      SF.Refresh(); RunTimers()
      NEAR = Now():gsub(':' .. B .. '$', ':B')
      AT[B .. 'QT'] = 150
      SF.Refresh(); RunTimers()
      KEEP = Now():gsub(':' .. B .. '$', ':B')
      -- Later on a quest in your log: it stays away
      AT = { [A .. 'QC'] = 10, [A .. 'QT'] = 900, [B .. 'QC'] = 300, [B .. 'QT'] = 60 }
      QUESTLOG = { Entry(A), Entry(B, true) }
      StigfinnarenChar.later[B] = true
      SF.Refresh(); RunTimers()
      LATER = tostring(InRoute(A)) .. '/' .. tostring(InRoute(B))
    """)
    print("        before %s | done, 60 yd: %s | 700 yd: %s | later: %s"
          % (g.BEFORE, g.NEAR, g.FARAWAY, g.LATER))
    check(g.NEAR == "turnin:B", "a finished quest whose NPC is next to you is the Now step (%s)" % g.NEAR)
    check(g.KEEP == "turnin:B", "and it stays the Now step a little further off (%s)" % g.KEEP)
    check(g.FARAWAY == "do:A", "a finished quest far away doesn't pull you off what you're doing (%s)" % g.FARAWAY)
    check(g.LATER == "true/false", "Later works on a quest in your log in Zone mode (%s)" % g.LATER)

    # two finished quests: the one whose NPC you walk past goes first, one out of the way doesn't
    lua.execute("""
      StigfinnarenChar.later[2] = nil
      AT = { ['1QC'] = 3000, ['1QT'] = 3000, ['2QT'] = 110, ['3QT'] = 900 }
      QUESTLOG = { Entry(1), Entry(2, true), Entry(3, true) }
      SF.Refresh(); RunTimers(); FIRST = Now()
      AT['3QT'] = -60
      SF.Refresh(); RunTimers(); ASIDE = Now()
      AT['3QT'] = 50
      SF.Refresh(); RunTimers(); PASSING = Now()
    """)
    check(g.FIRST == "turnin:2" and g.ASIDE == "turnin:2" and g.PASSING == "turnin:3",
          "a finished quest whose NPC you walk past is handed in in passing, one behind you waits (%s, %s, %s)"
          % (g.FIRST, g.ASIDE, g.PASSING))

    # a friend's hand-in you have no part in: once you've been there you go on, and aren't called back
    ras = make_player(tug, "PLAYER_NAME = 'Rasmus'")
    kal = make_player(tug, "PLAYER_NAME = 'Kalle'")
    for name, lua in (("Rasmus", ras), ("Kalle", kal)):
        lua.execute(LEVEL21 + setup + """
          StigfinnarenDB.zoneMode = true
          AT = { ['1QC'] = 3000, ['1QT'] = 3000, ['2QT'] = 500 }
          QUESTLOG = { Entry(1)%s }
          PARTY = { '%s' }; LEADER = 'Rasmus'; FireEvent('GROUP_ROSTER_UPDATE'); RunTimers()
        """ % ((", Entry(2, true)", "Kalle") if name == "Rasmus" else ("", "Rasmus")))
    def walk(d):
        kal.execute("AT['2QT'] = %d" % d)
        for _ in range(3):
            pump({"Rasmus": ras, "Kalle": kal})
            for lua in (ras, kal):
                lua.execute("SF.Refresh(); RunTimers()")
        return kal.eval("Now()")
    went = [walk(d) for d in (40, 100, 40, 100, 300)]
    check(len(set(went)) == 1 and went[0] == "do:1",
          "group: a friend's hand-in you've been at doesn't call you back and forth (%s)" % ", ".join(went))

    # the highest level leads, whoever is party leader; the same level: the party leader
    lua.execute("""
      local GP, keep = SF.Group, SF.Group.members
      GP.members = { Anna = { level = 29 }, Kalle = { level = 33 }, Olle = { level = 33 } }
      LEADS = table.concat({ GP.Planner('Me', 'Anna', 32), GP.Planner('Me', 'Olle', 32), GP.Planner('Me', 'Anna', 34),
        GP.Planner('Me', 'Me', 33), GP.Planner('Me', 'Me', 29) }, ',')
      GP.members = keep
    """)
    check(lua.eval("LEADS") == "Kalle,Olle,Me,Me,Kalle", "group: the highest level always leads the route (%s)" % lua.eval("LEADS"))
    ras = make_player(tug, "PLAYER_NAME = 'Rasmus'")
    kal = make_player(tug, "PLAYER_NAME = 'Kalle'")
    for lua, other in ((ras, "Kalle"), (kal, "Rasmus")):
        lua.execute(LEVEL21 + setup + ("PLAYER.level = 24" if lua is ras else "") + """
          StigfinnarenDB.zoneMode = true
          AT = { ['1QC'] = 500, ['2QC'] = 900, ['1QT'] = 3000, ['2QT'] = 3000 }
          QUESTLOG = { Entry(1), Entry(2) }
          PARTY = { '%s' }; LEADER = 'Kalle'; FireEvent('GROUP_ROSTER_UPDATE'); RunTimers()
        """ % other)
    for _ in range(4):
        pump({"Rasmus": ras, "Kalle": kal})
        for lua in (ras, kal):
            lua.execute("SF.Refresh(); RunTimers()")
    lead = (ras.eval("tostring(SF.lastPlanInput.planner)"), kal.eval("tostring(SF.lastPlanInput.planner)"))
    check(lead == ("Rasmus", "Rasmus"), "group: level 24 leads though level 21 is party leader (%s, %s)" % lead)
    # the leader's step for a quest can have another id than yours: still followed, in that order
    kal.execute("""
      SF.Group.plan = { from = 'Rasmus', ids = { 'other:QC:2', 'other:QC:1' }, at = SF.Group.now() }
      SF.Replan(); RunTimers()
    """)
    check(kal.eval("Now()") == "do:2", "group: the leader's order holds when a quest is another step for you (%s)" % kal.eval("Now()"))

    # each has a kill quest the other lacks, in the same place: nobody waits for the other
    ras = make_player(tug, "PLAYER_NAME = 'Rasmus'")
    kal = make_player(tug, "PLAYER_NAME = 'Kalle'")
    for lua, mine, theirs, other in ((ras, 1, 2, "Kalle"), (kal, 2, 1, "Rasmus")):
        lua.execute(LEVEL21 + setup + """
          StigfinnarenDB.zoneMode = true
          AT = { ['%dQC'] = 60, ['%dQC'] = 10, ['1QT'] = 900, ['2QT'] = 900 }
          QUESTLOG = { Entry(%d) }
          PARTY = { '%s' }; LEADER = 'Kalle'; FireEvent('GROUP_ROSTER_UPDATE'); RunTimers()
        """ % (mine, theirs, mine, other))
    for _ in range(4):
        pump({"Rasmus": ras, "Kalle": kal})
        for lua in (ras, kal):
            lua.execute("SF.Refresh(); RunTimers()")
    both = (ras.eval("Now()"), kal.eval("Now()"), ras.eval("tostring(InRoute(2))"))
    check(both == ("do:1", "do:2", "true"),
          "group: your own kills go before helping with a friend's in the same place (%s, %s, theirs in route %s)" % both)

    # a group: yours is done, your friend's isn't - yours still goes in when you're next to the NPC
    for shared in ("false", "true"):
        ras = make_player(tug, "PLAYER_NAME = 'Rasmus'")
        kal = make_player(tug, "PLAYER_NAME = 'Kalle'")
        players = {"Rasmus": ras, "Kalle": kal}
        for name, lua in players.items():
            done = "true" if name == "Kalle" else "false"
            lua.execute(LEVEL21 + setup + """
              StigfinnarenDB.zoneMode = true; StigfinnarenDB.sharedOnly = %s
              AT = { ['1QC'] = 10, ['1QT'] = -900, ['2QC'] = 300, ['2QT'] = 60 }
              QUESTLOG = { Entry(1), Entry(2, %s) }
              PARTY = { '%s' }; LEADER = 'Rasmus'; FireEvent('GROUP_ROSTER_UPDATE'); RunTimers()
            """ % (shared, done, "Kalle" if name == "Rasmus" else "Rasmus"))
        for _ in range(4):
            pump(players)
            for lua in players.values():
                lua.execute("SF.Refresh(); RunTimers()")
        r, k = ras.eval("Now()"), kal.eval("Now()")
        print("        group, shared only %s: Rasmus (not done) %s | Kalle (done) %s" % (shared, r, k))
        check(k == "turnin:2" and r != "turnin:2",
              "group: the one who is done hands in, the other goes on (shared only %s: %s / %s)" % (shared, r, k))


def objective_place_test(tug):
    print("\n24m2) Where to go for an objective: its own mobs before cloth, shops and chests")
    lua = make_player(tug)
    g = lua.globals()
    lua.execute("""
      SF = ADDON_NS
      -- mob 1: the quest's own; mob 2: drops cloth in eight zones; object 1: chests in eight zones; mob 3: a shop
      local all = {}
      for a = 1, 8 do all[a] = { { 50, 50 } } end
      local npc = { [1] = { [1] = { { 10, 10 } } }, [2] = all, [3] = { [1] = { { 90, 90 } } } }
      local item = { [1] = { npcDrops = { 1 } }, [2] = { npcDrops = { 2 } }, [3] = { objectDrops = { 1 } }, [4] = { vendors = { 3 } } }
      local OBJ
      local fake = setmetatable({
        HasQuestie = function() return true end,
        UiMapForArea = function(a) return a end,
        World = function(m, x, y) return m * 10000 + x * 10, y * 10, 0 end,
        Npc = function(id, f) if f == 'spawns' then return npc[id] end end,
        Object = function(id, f) if f == 'spawns' then return all end end,
        Item = function(id, f) return item[id][f] end,
        Questie = function(id, f) if f == 'objectives' then return OBJ end end,
        LogQuest = function() return nil end,
        Distance = function(a, b) return math.abs(a.wx - b.wx) end,
      }, { __index = SF.Game })
      local function where(...)
        SF.Locate.Clear()
        local items = {}
        for _, i in ipairs({ ... }) do items[#items + 1] = { i } end
        OBJ = { nil, nil, items }
        local q = { id = 1, kind = 'QC' }
        local p = SF.Locate.Point({ kind = 'do', quests = { q }, todoQuests = { q } }, nil, fake)
        if not p then return 'none' end
        local x = p.wx % 10000
        return x == 100 and 'mob' or x == 900 and 'shop' or 'anywhere'
      end
      PLACES = table.concat({ where(2, 1), where(3, 1), where(4, 1), where(4, 2), where(3, 4), where(3), where(2) }, ',')
    """)
    check(g.PLACES == "mob,mob,mob,anywhere,shop,anywhere,anywhere",
          "the quest's own mobs come first; chests all over the world only when it's all there is (%s)" % g.PLACES)
    lua.execute("""
      local who = { [1] = 7, [2] = 7, [3] = 8 }
      local fake = { Npc = function(id, f) return f == 'name' and 'N' .. id or nil end,
                     Questie = function(id) return { { who[id] } } end }
      ONE = tostring(SF.Story.OnePerson({ ids = { 1, 2 } }, fake)) .. '/' .. tostring(SF.Story.OnePerson({ ids = { 1, 2, 3 } }, fake))
    """)
    check(g.ONE == "true/false", "a chain with one person all the way (a collection) is no zone story (%s)" % g.ONE)


def dungeon_quest_test(tug):
    print("\n24m3) Zone mode: dungeon quests close by, and a dungeon before you leave the area")
    lua = make_player(tug)
    g = lua.globals()
    lua.execute(LEVEL21 + """
      SF = ADDON_NS
      StigfinnarenDB.zoneMode = true
      local G = SF.Game
      -- quests 1 and 2: dungeon 77, taken from someone D yards away; 3: too high; 4: an ordinary quest, far off
      D, FAR4, DUNGEON = 100, 9000, { [1] = 77, [2] = 77, [3] = 77 }
      LVL = { [1] = 21, [2] = 22, [3] = 40, [4] = 21 }
      local dz, take, lvl, name, area, you = G.QuestDungeonZone, G.CanTake, G.QuestLevel, G.QuestName, G.AreaName, SF.Search.ForYou
      G.QuestDungeonZone = function(id) if LVL[id] then return DUNGEON[id] end return dz(id) end
      G.CanTake = function(id, l) if LVL[id] then return not G.LogQuest(id) end return take(id, l) end
      G.QuestLevel = function(id) return LVL[id] or lvl(id) end
      G.QuestName = function(id, d) return LVL[id] and 'Q' .. id or name(id, d) end
      G.AreaName = function(a) return a == 77 and 'The Hole' or area(a) end
      G.QuestieDoable = function() return true end
      SF.Search.ForYou = function(id, p, q) return LVL[id] and true or you(id, p, q) end
      local real = SF.Locate.Point
      SF.Locate.Point = function(step, ref, Game)
        local q = step.quests and step.quests[1]
        if q and LVL[q.id] then
          if DUNGEON[q.id] and q.kind == 'QC' then return nil end
          local x, y, inst = Game.PlayerWorld()
          return { wx = x + (q.id == 4 and FAR4 or D), wy = y, inst = inst, map = q.id == 4 and -1 or Game.PlayerMap(), radius = 0 }
        end
        return real(step, ref, Game)
      end
      SF.NextZone.list, SF.NextZone.dungeon = SF.NextZone.list or {}, { [77] = { 1, 2, 3 } }
      local function E(id) return { title = 'Q' .. id, level = 21, id = id, objectives = { { 'x: 0/5', 'monster', false } } } end
      local function cards()
        SF.Refresh(); RunTimers()
        local t = {}
        for _, s in ipairs(SF.UI.extra.suggestions or {}) do
          if tostring(s.id):find('^dungeontake') or tostring(s.id):find('^dungeonleave') then t[#t + 1] = s.title .. ' ' .. s.text:gsub('^.-min%. ', '') end
        end
        return table.concat(t, ' || ')
      end
      QUESTLOG = { E(4) }; CLOSE = cards()
      D = 2000; AWAY = cards()
      QUESTLOG = { E(1), E(4) }; LEAVE = cards()
      FAR4 = 200; STAY = cards()
      FAR4 = 9000; StigfinnarenDB.dungeons = false; OFF = cards(); StigfinnarenDB.dungeons = true
      SF.UI.onDismiss('dungeonleave77'); GONE = cards()
      local inf
      for _, s in ipairs(SF.lastRoute or {}) do if s.kind == 'do' and s.quests[1].id == 1 then inf = SF.UI.extra.info[s] end end
      INSIDE = inf and inf.reasons and inf.reasons[1]
    """)
    errors = [m for m in g.PRINTED.values() if "Error in" in m]
    check(not errors, "no errors" + ("" if not errors else ": " + errors[0]))
    check(g.CLOSE == "2 dungeon quests close by: The Hole Take Q1, Q2.", "dungeon quests next to you, at any group size, not those far above you (%s)" % g.CLOSE)
    check(g.AWAY == "", "not when they are far away (%s)" % g.AWAY)
    check(g.LEAVE.startswith("Before you leave: The Hole 1 quest for it in your log.") and "Not taken yet: Q2." in g.LEAVE,
          "the route leaves the area with a dungeon quest undone: said first (%s)" % g.LEAVE)
    check(g.STAY == "" and g.OFF == "" and g.GONE == "", "quiet while there is more to do here, with the option off and after Later (%s|%s|%s)" % (g.STAY, g.OFF, g.GONE))
    check(g.INSIDE == "inside The Hole", "a dungeon quest's step says where it is done (%s)" % g.INSIDE)


def story_test(tug):
    print("\n24n) Zone mode: the zone's story: chapters, dots, and on to the next zone")
    lua = make_player(tug)
    g = lua.globals()
    lua.execute(LEVEL21 + """
      SF = ADDON_NS
      local S = SF.Story
      -- 1 > 2 > 3 (one name), 4 on its own, 5 > 6 > 7 where 7 needs level 40, 8 > 9 > 10 for another faction,
      -- 3 leads to 11 in another zone by a breadcrumb; 21 and 22 can't both be done
      local Q = {
        [1] = { name = 'The Lost Mine', zoneOrSort = 1, questLevel = 20 },
        [2] = { name = 'The Lost Mine', zoneOrSort = 1, questLevel = 21, preQuestSingle = { 1 } },
        [3] = { name = 'The Lost Mine', zoneOrSort = 1, questLevel = 22, preQuestSingle = { 2 }, breadcrumbForQuestId = 11 },
        [4] = { name = 'Alone', zoneOrSort = 1, questLevel = 20 },
        [5] = { name = 'Wolves', zoneOrSort = 1, questLevel = 18, nextQuestInChain = 6 },
        [6] = { name = 'More Wolves', zoneOrSort = 1, questLevel = 19 },
        [7] = { name = 'The Pack Leader', zoneOrSort = 1, questLevel = 42, preQuestGroup = { 6 }, requiredLevel = 40 },
        [8] = { name = 'H', zoneOrSort = 1 }, [9] = { name = 'H', zoneOrSort = 1, preQuestSingle = { 8 } },
        [10] = { name = 'H', zoneOrSort = 1, preQuestSingle = { 9 } },
        [11] = { name = 'Report Abroad', zoneOrSort = 2, questLevel = 24 },
      }
      local LOG, DONE = {}, {}
      local Game = {
        Questie = function(id, f) return Q[id] and Q[id][f] end, QuestName = function(id) return Q[id] and Q[id].name end,
        UiMapForArea = function(a) return 100 + a end, AllQuestIds = function() local t = {} for i = 1, 11 do t[i] = i end return t end,
        LogQuest = function(id) return LOG[id] end, IsCompleted = function(id) return DONE[id] == true end,
        ExclusiveDone = function() return false end, RequiredLevel = function(id) return Q[id].requiredLevel end,
        MissingPre = function(id)
          for _, f in ipairs({ 'preQuestSingle', 'preQuestGroup' }) do
            for _, p in ipairs(Q[id][f] or {}) do if not DONE[p] then return { any = { p } } end end
          end
        end,
      }
      local o = { level = 21, forYou = function(id) return id < 8 or id > 10 end }
      local realData = S.data
      for _ = 1, 400 do RunTickers(1) end   -- the real scan is over
      S.data = nil; S.Scan(Game); for _ = 1, 10 do RunTickers(1) end
      SCANNED = tostring(S.data ~= nil and S.data ~= realData)
      local function text()
        local t = {}
        for _, st in ipairs(S.Zone(101, Game, o)) do
          t[#t + 1] = st.title .. ' ' .. st.done .. '/' .. st.total .. ' ' .. st.state .. (st.next and (' ' .. st.next.action .. ' ' .. st.next.id) or st.level and (' ' .. st.level) or '')
        end
        return table.concat(t, ' | ')
      end
      FRESH = text()
      LOG[2] = { complete = false }; DONE[5] = true; DONE[6] = true
      MID = text()
      LOG[2] = { complete = true }
      READY = text()
      ORDER = table.concat(S.Chains(101, Game, o.forYou)[1].ids, ',')
      S.Set(realData)
    """)
    print("        " + g.FRESH + "\n        " + g.MID + "\n        " + g.READY + "\n        order " + g.ORDER)
    check(g.FRESH == "The Lost Mine 0/4 take Take 1 | Wolves 0/3 take Take 5" or
          g.FRESH == "The Lost Mine 0/4 take Take 1 | The Pack Leader 0/3 take Take 5",
          "chains of three or more in the zone, named, where to start; not single quests or the other faction's")
    check(g.MID.startswith("The Lost Mine 1/4 active Do 2 | ") and g.MID.endswith("2/3 wait 40"),
          "how far you are: what came before is behind you; the level a chain goes on at")
    check("active Hand in 2" in g.READY, "a finished quest in a chain: hand in")
    check(g.ORDER == "1,2,3,11", "in order, and on into the next zone (%s)" % g.ORDER)

    # the main story: zone 1 has two big chains and a small one, a level 60 chain, and a same-person chain
    lua = make_player(tug)
    g = lua.globals()
    lua.execute(LEVEL21 + """
      SF = ADDON_NS
      local S = SF.Story
      for _ = 1, 400 do RunTickers(1) end
      Q, NPC = {}, {}
      local id = 0
      -- a chain of n quests in a zone, `people` different npcs, the last one ending in zone `to`
      local function chain(name, zone, level, n, people, to, boss)
        local first = id + 1
        for k = 1, n do
          id = id + 1
          local a, b = zone * 1000 + first * 10 + (k - 1) % people, zone * 1000 + first * 10 + k % people
          NPC[a] = NPC[a] or { name = 'N' .. a, spawns = { [zone] = {} } }
          NPC[b] = NPC[b] or { name = 'N' .. b, spawns = { [zone] = {} } }
          if k == n and to then b = 900000 + id; NPC[b] = { name = 'Far', spawns = { [to] = {} } } end
          Q[id] = { name = name, zoneOrSort = zone, questLevel = level, startedBy = { { a } }, finishedBy = { { b } },
                    preQuestSingle = k > 1 and { id - 1 } or nil }
          if boss and k == n then NPC[800000 + id] = { name = 'Boss', rank = 1 }; Q[id].objectives = { { { 800000 + id } } } end
        end
        return first
      end
      FIRST = {}
      FIRST.big = chain('The Big One', 1, 24, 8, 6, 2, true)
      FIRST.early = chain('The Early One', 1, 20, 7, 6)
      FIRST.small = chain('Small', 1, 20, 3, 2)
      FIRST.raid = chain('Raid', 1, 60, 12, 9)
      FIRST.same = chain('Over and Over', 1, 21, 14, 1)
      FIRST.next = chain('Next Zone', 2, 30, 8, 5)
      FIRST.back = chain('Back Again', 3, 15, 9, 5)
      FIRST.city = chain('Town', 4, 28, 9, 5)
      LOG, DONE = {}, {}
      local realG = SF.Game
      Fake = {
        Questie = function(i, f) return Q[i] and Q[i][f] end, QuestName = function(i) return Q[i] and Q[i].name end,
        Npc = function(i, f) return NPC[i] and NPC[i][f] end,
        UiMapForArea = function(a) return 100 + a end, AllQuestIds = function() local t = {} for i = 1, id do t[i] = i end return t end,
        LogQuest = function(i) return LOG[i] end, IsCompleted = function(i) return DONE[i] == true end,
        ExclusiveDone = function() return false end, RequiredLevel = function() end,
        MissingPre = function(i) local p = Q[i].preQuestSingle if p and not DONE[p[1]] then return { any = p } end end,
      }
      local o = { level = 25, forYou = function() return true end, city = function(n) return n == 'Zone 4' end,
                  zoneName = function(m) return 'Zone ' .. (m - 100) end }
      S.data = nil; S.Scan(Fake); for _ = 1, 10 do RunTickers(1) end
      local t = {}
      for _, c in ipairs(S.Arc(101, Fake, o.forYou)) do t[#t + 1] = c.title end
      ARC = table.concat(t, ' > ')
      local function told(pick)
        local r = S.Told(101, Fake, o, pick)
        return (r.now and r.now.title or '-') .. ' ' .. tostring(r.n) .. '/' .. #r.chapters .. ' side ' .. #r.side .. (r.done and ' done' or '')
      end
      TOLD = told()
      PICK = told(FIRST.small)
      for i = FIRST.early, FIRST.early + 6 do DONE[i] = true end
      TOLD2 = told()
      for i = FIRST.big, FIRST.big + 7 do DONE[i] = true end
      TOLD3 = told()
      local on = S.Onward(101, Fake, o)
      ONWARD = on and on.name or 'nil'
      local on2 = S.Onward(101, Fake, { level = 25, forYou = o.forYou, city = o.city, zoneName = o.zoneName,
                                        leads = { { id = 5, name = 'Go West', map = 102 } } })
      ONWARD2 = on2.name .. ' by ' .. on2.quest.name
      -- a zone whose quests are still too hard comes after one with quests you can do; with levels
      -- left to gain in this zone (its story isn't told) it can be the next one
      local hard = chain('Hard', 5, 28, 9, 5)
      for i = hard, hard + 8 do Q[i].requiredLevel = 23 end
      local easy = chain('Easy', 6, 22, 9, 5)
      Fake.RequiredLevel = function(i) return Q[i].requiredLevel end
      S.data = nil; S.Scan(Fake); for _ = 1, 10 do RunTickers(1) end
      local function onto(level)
        local r = S.Onward(101, Fake, { level = level, forYou = o.forYou, zoneName = o.zoneName, skip = { [102] = true, [103] = true, [104] = true },
                                        leads = { { id = 6, name = 'Too Soon', map = 105 } } })
        return r and r.name or 'nil'
      end
      HARD_TOLD = onto(22) .. ', ' .. onto(25)
      for i = FIRST.big, FIRST.big + 7 do DONE[i] = nil end
      HARD_UNTOLD = onto(23)
    """)
    print("        %s | %s | pick: %s | %s | %s | on to %s, %s" % (g.ARC, g.TOLD, g.PICK, g.TOLD2, g.TOLD3, g.ONWARD, g.ONWARD2))
    check(g.ARC == "The Early One > The Big One",
          "a zone's chapters: its big chains, lowest level first; no raid chain, no repeats, no small ones (%s)" % g.ARC)
    check(g.TOLD.startswith("The Early One 1/2") and g.TOLD2.startswith("The Big One 2/2") and g.TOLD3.endswith("done")
          and g.TOLD3.startswith("- "), "chapter by chapter, then the zone is done")
    check(g.PICK.startswith("Small "), "you can follow another story instead (%s)" % g.PICK)
    check(g.ONWARD == "Zone 2" and g.ONWARD2 == "Zone 2 by Go West",
          "it leads on: a zone of the next levels, not back, not a city; with the quest that takes you there")

    check(g.HARD_TOLD == "Zone 6, Zone 5" and g.HARD_UNTOLD == "Zone 5",
          "the next zone has quests you can do at your level (told at 22, 25: %s; 23 with story left: %s)" % (g.HARD_TOLD, g.HARD_UNTOLD))

    # in the window: only in Zone mode, between XP / hour and Now; a click on a dot, the other stories, off
    lua = make_player(tug)
    g = lua.globals()
    lua.execute(LEVEL21 + """
      SF = ADDON_NS
      SF.Refresh(); RunTimers()
      local S = SF.Story
      STORY_TUG = tostring(S.section:IsShown())
      local map = SF.Game.ZoneMap(SF.Game.PlayerMap())
      local x, y, inst = SF.Game.PlayerWorld()
      S.data = S.data or {}
      local function st(key, title, done, total, state, kind)
        local steps = {}
        for k = 1, total do steps[k] = { id = key * 100 + k, name = title, state = k <= done and 'done' or k == done + 1 and kind or 'later' } end
        return { key = key, title = title, done = done, total = total, state = state, steps = steps,
                 next = kind and { id = key * 100 + done + 1, name = title, kind = kind == 'take' and 'QA' or 'QC' } or nil }
      end
      local one, two, side = st(1, 'One', 2, 5, 'active', 'do'), st(2, 'Two', 0, 4, 'take', 'take'), st(3, 'Side', 0, 3, 'take', 'take')
      DONE_ALL = false
      S.Told = function(m, G, o, pick)
        STORY_MAP = tostring(m == map)
        if DONE_ALL then one.next, two.next = nil, nil; return { chapters = { one, two }, side = { side }, done = true } end
        if pick == 3 then return { chapters = { one, two }, side = { side }, now = side, picked = true } end
        return { chapters = { one, two }, side = { side }, n = 1, now = one }
      end
      S.Onwards = function() return { { map = 9, name = 'Elsewhere', fits = 12, quest = { id = 901, name = 'The Road' } }, MORE } end
      local real = SF.Locate.Point
      SF.Locate.Point = function(step, ref, Game)
        local id = step.quests and step.quests[1] and step.quests[1].id
        if id == 103 or id == 201 or id == 901 then return { wx = x + 300, wy = y, inst = inst, map = map, radius = 0 } end
        return real(step, ref, Game)
      end
      StigfinnarenDB.zoneMode = true
      SF.Refresh(); RunTimers()
      local b = S.box
      local function words() return table.concat({ b.zone.right:GetText(), b.title.t:GetText(), b.title.right:GetText(), b.what.t:GetText(), b.next.t:GetText(), b.next.right:GetText() }, ' | ') end
      local function dots() local n = 0 for _, d in ipairs(b.dots) do if d:IsShown() then n = n + 1 end end return n end
      WORDS, DOTS = words(), dots()
      HEADS = table.concat({ S.head:GetText(), SF.UI.headNow:GetText(), SF.UI.headNext:GetText(), SF.UI.headSugg:GetText() }, ', ')
      for _, d in ipairs(b.dots) do d:GetScript('OnEnter')(d); d:GetScript('OnLeave')(d) end
      b.dots[3]:GetScript('OnClick')(b.dots[3]); SF.Refresh(); RunTimers()
      STORY_GOAL = tostring(SF.Map.goal and SF.Map.goal.id)
      b.dots[3]:GetScript('OnClick')(b.dots[3])
      STORY_NOGOAL = tostring(SF.Map.goal and SF.Map.goal.id)
      b.dots[1]:GetScript('OnClick')(b.dots[1])
      STORY_DONEDOT = tostring(SF.Map.goal and SF.Map.goal.id)
      local h = S.section:GetHeight()
      b.next:GetScript('OnClick')(b.next); LISTED = tostring(S.section:GetHeight() > h) .. ' ' .. tostring(b.rows[1].t:GetText())
      b.rows[1]:GetScript('OnClick')(b.rows[1]); RunTimers()
      SF.Refresh(); RunTimers(); PICKED = words()
      StigfinnarenChar.storyPick = nil
      -- a quest you're on: its first objective that isn't done
      QUESTLOG = { { title = 'One', level = 20, id = 103, objectives = { { 'a: 5/5', 'monster', true }, { 'b: 1/5', 'monster', false } } } }
      SF.Refresh(); RunTimers()
      OBJECTIVE = b.what.t:GetText()
      -- an empty log: the route takes the story's next quest; all told: the quest that leads on
      QUESTLOG = {}
      SF.Refresh(); RunTimers()
      local function now() local c = SF.UI.result.current return c and (c.kind .. ':' .. tostring(c.quests[1] and c.quests[1].id)) or 'nil' end
      TAKE = now()
      local said = 0
      local realPrint = SF.Print
      SF.Print = function(t) if tostring(t):find('is told') then said = said + 1 end return realPrint(t) end
      DONE_ALL = true
      SF.Refresh(); RunTimers(); SF.Refresh(); RunTimers()
      LEAD, ALLDONE, SAID = now(), words(), said
      -- two zones to go to: nothing is chosen for you; a click chooses, the same again undoes it
      MORE = { map = 8, name = 'Quiet Place', fits = 9 }
      local function redo() NOW = NOW + 11; SF.Refresh(); RunTimers(); SF.Refresh(); RunTimers() end
      local function zones() local t = {} for _, r in ipairs(b.rows) do if r:IsShown() and r.zone then t[#t + 1] = r.t:GetText() .. ' ' .. r.right:GetText() end end return table.concat(t, ', ') end
      redo()
      ASK_NOW, ASK_ROWS, ASK_NEXT, ASK_EMPTY = now(), zones(), b.next.t:GetText(), tostring(SF.UI.emptyTitle)
      for _, r in ipairs(b.rows) do if r:IsShown() then r:GetScript('OnEnter')(r) end end
      b.rows[2]:GetScript('OnClick')(b.rows[2]); redo()
      CHOSE_NOW, CHOSE, CHOSE_ROWS, CHOSE_EMPTY = now(), words(), zones(), tostring(SF.UI.emptyTitle)
      b.next:GetScript('OnClick')(b.next)
      b.rows[1]:GetScript('OnClick')(b.rows[1]); redo()
      CHANGED = now()
      b.next:GetScript('OnClick')(b.next)
      b.rows[1]:GetScript('OnClick')(b.rows[1]); redo()
      UNDONE = zones()
      MORE = nil; redo()
      StigfinnarenChar.later[901] = true
      SF.Refresh(); RunTimers()
      LATERED = now()
      SF.SetOption('story', false)
      SF.Refresh(); RunTimers()
      STORY_OFF = tostring(S.section:IsShown())
      -- a cave's own map counts as its zone
      local realInfo = C_Map.GetMapInfo
      C_Map.GetMapInfo = function(id) return id == 5 and { mapType = 5, parentMapID = 6 } or { mapType = 3, parentMapID = 7 } end
      CAVE = SF.Game.ZoneMap(5)
      C_Map.GetMapInfo = realInfo
    """)
    print("        %s (%s dots) | goal %s, %s, %s | listed %s\n        picked: %s\n        take %s | lead %s: %s (said %s) | later %s"
          % (g.WORDS, g.DOTS, g.STORY_GOAL, g.STORY_NOGOAL, g.STORY_DONEDOT, g.LISTED, g.PICKED, g.TAKE, g.LEAD, g.ALLDONE, g.SAID, g.LATERED))
    check(g.STORY_TUG == "false" and g.STORY_MAP == "true" and g.STORY_OFF == "false", "the box shows in Zone mode only, and can be turned off")
    check(g.WORDS.startswith("chapter 1 of 2 | One | quest 3 of 5 | ") and g.WORDS.endswith("Then: Two | +1 more") and g.DOTS == 5,
          "chapter, title, how far, what to do, what comes after; a dot per quest")
    check(g.HEADS == "Zone story, Now, Next, Suggestions", "every part of the window has a heading (%s)" % g.HEADS)
    check(g.STORY_GOAL == "story:103" and g.STORY_NOGOAL == "nil" and g.STORY_DONEDOT == "nil", "a click on a dot: the arrow; again: the route; a done one: nothing")
    check(g.LISTED == "true Side" and g.PICKED.startswith("side story | Side | 3 quests"), "the other stories: listed, and followed on a click")
    check(g.OBJECTIVE == "b: 1/5", "a quest you're on: what is left to do in it (%s)" % g.OBJECTIVE)
    check(g.TAKE == "accept:201", "nothing left in the log here: the route takes the story's next quest (%s)" % g.TAKE)
    check(g.LEAD == "accept:901" and "Take The Road to Elsewhere" in g.ALLDONE and g.SAID == 1,
          "the zone's story is told: said once, and the route goes on to the next zone (%s)" % g.LEAD)
    print("        choose: now %s | %s | %s | %s; chose: %s | %s; changed: %s" % (g.ASK_NOW, g.ASK_ROWS, g.ASK_NEXT, g.ASK_EMPTY, g.CHOSE_NOW, g.CHOSE, g.CHANGED))
    check(g.ASK_NOW != "accept:901" and g.ASK_ROWS == "Elsewhere 12 quests for you, Quiet Place 9 quests for you"
          and g.ASK_NEXT == "Where do you want to go next?" and g.ASK_EMPTY == "Where to next?", "more zones to go to: you choose, nothing is chosen for you")
    check(g.CHOSE_NOW != "accept:901" and "Go to Quiet Place" in g.CHOSE and g.CHOSE.endswith("change zone") and g.CHOSE_ROWS == ""
          and g.CHOSE_EMPTY == "nil", "your choice holds, and the list folds")
    check(g.CHANGED == "accept:901" and g.UNDONE == g.ASK_ROWS, "you can change it, or undo it")
    check(g.LATERED != "accept:901", "Later on it: it is not asked again (%s)" % g.LATERED)
    check(g.CAVE == 6, "inside a cave it is still the zone's story")


def questie_flip_test(tug):
    print("\n24k) Questie's yes holds for the session")
    lua = make_player(tug, """
      QNO = {}
      QuestieLoader = { ImportModule = function(self, name)
        if name == 'QuestieDB' then
          return { IsDoable = function(id) return not QNO[id] end, IsDoableVerbose = function() return 'flipped' end }
        end
      end }
    """)
    lua.execute("""
      local G = ADDON_NS.Game
      local a = tostring(G.QuestieDoable(70001))
      QNO[70001], QNO[70002] = true, true
      FLIP = a .. ',' .. tostring(G.QuestieDoable(70001)) .. ',' .. tostring(G.QuestieDoable(70002))
        .. ',' .. tostring(G.questieFlips[70001])
    """)
    g = lua.globals()
    check(g.FLIP == "true,true,false,flipped",
          "Questie turning a yes into a no mid-session is ignored, a no from the start counts (%s)" % g.FLIP)


def part_question_test(tug):
    print("\n24i) The route moves on to a new guide part: it asks first")
    lua = make_player(tug, "")
    lua.execute(LEVEL21 + """
      SF.Refresh(); RunTimers()
      StigfinnarenChar.partOk = nil   -- the setup logged in before its quests were done
      SF.Refresh(); RunTimers()
      local function card()
        for _, c in ipairs(SF.UI.extra and SF.UI.extra.suggestions or {}) do if c.id == 'partnext' then return c end end
      end
      local now = SF.result.current.guide
      FIRST_OK = StigfinnarenChar.partOk and StigfinnarenChar.partOk.name == now.name and card() == nil
      -- you were on the part before this one: the route moved on by itself
      local before
      for i, g in ipairs(SF.sync.guides) do if g == now then before = SF.sync.guides[i - 1] end end
      StigfinnarenChar.partOk = { name = before.name }
      SF.Refresh(); RunTimers()
      local c = card()
      ASK = c and c.title
      ASK_SHOWN = false
      for _, k in ipairs(SF.UI.suggCards) do if k.id == 'partnext' and k._shown and k.yes._shown then ASK_SHOWN = true end end
      SF.UI.onAnswer('partnext', true); RunTimers()
      YES = StigfinnarenChar.partOk.name == now.name and card() == nil
      -- No: the part picker opens
      StigfinnarenChar.partOk = { name = before.name }
      SF.Refresh(); RunTimers()
      SF.UI.onAnswer('partnext', false); RunTimers()
      MENU = SF.UI.guideMenu ~= nil and SF.UI.guideMenu:IsShown() and card() == nil
      -- a part you picked yourself: no question
      SF.PickGuide(now.name); StigfinnarenChar.partOk = { name = before.name }
      SF.Refresh(); RunTimers()
      PICKED_QUIET = card() == nil
    """)
    g = lua.globals()
    print("        asks: " + str(g.ASK))
    check(g.FIRST_OK, "first time: the part you're on is fine, no question")
    check(str(g.ASK).startswith("Next guide part: ") and g.ASK_SHOWN, "the route moved to a new part: a Yes/No card asks")
    check(g.YES, "Yes: that part is fine now, the card goes")
    check(g.MENU, "No: the part picker opens")
    check(g.PICKED_QUIET, "a part you picked yourself: no question")
    # finish the part you're on: a congratulation, and "(complete)" in the part picker
    lua.execute("""
      SF.PickGuide(nil); RunTimers()
      local g = SF.result.current.guide
      DONE_PART = g.name
      for k in pairs(PRINTED) do PRINTED[k] = nil end
      for _, st in ipairs(g.steps) do
        for _, q in ipairs(st.quests) do COMPLETED[q.id] = true; SF.Game.MarkCompleted(q.id) end
        if #st.quests == 0 then StigfinnarenChar.sticky[st.key] = true end
      end
      QUESTLOG = {}
      SF.Refresh(); RunTimers()
      CONGRATZ = ''
      for _, m in pairs(PRINTED) do if m:find('Congratz') then CONGRATZ = PlainText(m) end end
      SF.UI.ToggleGuideMenu()
      LABEL = ''
      for _, it in ipairs(SF.UI.guideMenu.items) do if it.name == DONE_PART then LABEL = it.label end end
      OPEN_LABEL = SF.UI.guideMenu.items[#SF.UI.guideMenu.items].label
      -- a dungeon part you said no to: its quests skipped, not done
      local real = SF.UI.result
      local DR = SF.Sync.DUNGEON_RUN
      SF.UI.result = { guides = {
        { name = 'Dungeon part', steps = { { status = 'done', quests = { {} } },
          { status = 'skip', reason = DR, quests = { { reason = DR } } }, { status = 'skip', reason = DR, quests = { { reason = DR } } } } },
        { name = 'Skipped part', steps = { { status = 'skip', reason = 'x', quests = { {} } } } } } }
      SF.UI.FillGuideMenu()
      BFD_LABEL = SF.UI.guideMenu.items[3].label .. ' / ' .. SF.UI.guideMenu.items[4].label
      SF.UI.result = real
      SF.UI.FillGuideMenu()
    """)
    print("        " + str(g.CONGRATZ) + " | picker: " + str(g.LABEL))
    check(("Congratz! %s is complete." % g.DONE_PART) in str(g.CONGRATZ), "finishing a part: Congratz, and where the route goes next")
    check(str(g.LABEL).endswith("(done)") and not str(g.OPEN_LABEL).endswith(")"),
          "the part picker marks finished parts (done), not the ones with steps left")
    check(g.BFD_LABEL == "Dungeon part  (dungeon: you said no) / Skipped part  (skipped)",
          "a dungeon part you said no to isn't shown as done (%s)" % g.BFD_LABEL)


def setup_test(tug):
    print("\n25) First-time setup")
    lua = new_lua()
    load_addon_file(lua, "Setup.lua")
    lua.execute("""
      local S = SF.Setup
      local st = { Guidelime = 'on', GuideLime_TUGs_Forever = 'on', Questie = 'off', OneForAll = 'on' }
      NO_ACP = true
      for _, a in ipairs(S.AddonList(function(f) return st[f] or 'missing' end)) do
        if a.name == 'AllClassPlan' then NO_ACP = false end
      end
      ACP_ON = ''
      for _, a in ipairs(S.AddonList(function(f) return f == 'AllClassPlan' and 'on' or 'missing' end)) do
        if a.name == 'AllClassPlan' then ACP_ON = a.kind end
      end
      local list = S.AddonList(function(f) return st[f] or 'missing' end)
      local t = {}
      for _, a in ipairs(list) do t[#t + 1] = a.name .. '=' .. a.kind .. '/' .. a.state end
      LIST = table.concat(t, ' ')
      local on = {}
      for k, v in pairs(S.PRESETS.recommended) do on[k] = v end
      REC = S.Matching(function(k) return on[k] end)
      on.auto = false
      MIX = S.Matching(function(k) return on[k] end)
      FIRST, AGAIN = S.ShouldShow({}), S.ShouldShow({ setupDone = '0.1.0' })
    """)
    g = lua.globals()
    print("        " + g.LIST)
    check("Questie=recommended/off" in g.LIST and "GearQuestForever=recommended/missing" in g.LIST
          and "OneForAll=recommended/on" in g.LIST and "Leatrix Plus" not in g.LIST,
          "the addon list: needed, recommended (also when missing), and works-together ones only when installed")
    check(g.NO_ACP is not False and g.ACP_ON == "notneeded", "AllClassPlan: listed as not needed, only when installed")
    check(g.REC == "recommended" and g.MIX is None and g.FIRST and not g.AGAIN, "presets are recognised; shown only the first time")

    lua = make_player(tug, """
      LOADED['Guidelime'] = true; LOADED['GuideLime_TUGs_Forever'] = true; LOADED['Questie'] = true
      LOADED['EllesmereUIQoL'] = true; LOADED['EllesmereUI'] = true; LOADED['OneForAll'] = true
      INSTALLED['Leatrix_Maps'] = true
      EllesmereUIDB = {}
      OneForAllDB = { qol = { autoAccept = true } }
    """)
    g = lua.globals()
    lua.execute(LEVEL21 + """
      SF.Refresh(); RunTimers()
      S = SF.Setup
      SHOWN = S.frame ~= nil and S.frame:IsShown()
      local function pageText()
        local t = {}
        for _, r in ipairs(REGIONS) do
          if r._text and r._text ~= '' and r._kind == 'FontString' and r:IsVisible() then
            local p = r
            while p and p ~= S.frame do p = p._parent end
            if p then t[#t + 1] = PlainText(r._text) end
          end
        end
        return table.concat(t, ' | ')
      end
      P1 = pageText()
      SF.SetOption('supplies', false)
      S.Open(2)
      P2 = pageText()
      S.Open(3)
      P3 = pageText()
      PRINTED = {}
      S.UseRecommended()
      FIXED = EllesmereUIDB.autoSellJunk == false and EllesmereUIDB.autoRepair == false and OneForAllDB.qol.autoAccept == false
      S.Open(3)
      P3b = pageText()
      S.Open(4)
      S.frame.next:Click()
      DONE = StigfinnarenDB.setupDone ~= nil and not S.frame:IsShown()
      -- next login: not again; /sf setup opens it
      SF.Setup.frame:Hide()
      SlashCmdList.STIGFINNAREN('setup')
      AGAIN = S.frame:IsShown() and S.Page() == 1
    """)
    check(g.SHOWN, "the setup opens by itself the first time")
    print("        page 1: " + g.P1)
    check("installed   Questie" in g.P1 and "not installed   GearQuestForever" in g.P1 and "turned off   Leatrix Maps" in g.P1
          and "works together" in g.P1, "page 1 lists installed, missing and recommended addons")
    print("        page 2: " + g.P2)
    check("Buy food, drink and ammo" in g.P2 and "recommended: on" in g.P2 and "Your own mix" in g.P2,
          "page 2 marks what differs from Recommended")
    print("        page 3: " + g.P3)
    check("Use Stigfinnaren" in g.P3 and "Use all recommended" in g.P3 and "EllesmereUI" in g.P3, "page 3 shows who does each job and the recommended one")
    print("        after: " + g.P3b)
    check(g.FIXED and "Use Stigfinnaren" not in g.P3b, "Use all recommended moves every job to the recommended addon")
    check(g.DONE and g.AGAIN, "Start leveling closes it for good; /sf setup opens it again")


def guidelime_questie_test(tug):
    print("\n26) Guidelime and Questie: their own quest clicks, flights and tracker")
    lua = new_lua()
    load_addon_file(lua, "Partners.lua")
    lua.execute("""
      local P = SF.Partners
      local function env(loaded, t) t.loaded = function(n) return loaded[n] == true end; return t end
      -- Guidelime's defaults: accept/turn in "Current", auto flight on; Questie's: tracker on, auto off
      local e = env({ Guidelime = true, Questie = true },
        { gl = { autoAcceptQuests = 'Current', autoTurnInQuests = 'Current', autoSelectFlight = true },
          qp = { autoAccept = { enabled = false }, autocomplete = false, trackerEnabled = true, autoTrackQuests = true } })
      local h = P.Evaluate(e)
      DEFAULTS = h.accept == 'Guidelime' and h.turnin == 'Guidelime' and h.fly == 'Guidelime' and h.tracker == 'Questie'
      local st = {}
      for _, s in ipairs(P.Status(e, function() return true end)) do st[s.job] = s end
      REC = st.accept.recommended == 'Stigfinnaren' and st.accept.fixable and st.tracker.fixable
      local updated = false
      e.questieTracker = function() updated = true end
      P.TakeOver(e, 'tracker')
      TRACKER_OFF = e.qp.trackerEnabled == false and updated and P.Evaluate(e).tracker == nil
      e.qp.trackerEnabled = true
      P.TakeOver(e, 'accept'); P.TakeOver(e, 'turnin'); P.TakeOver(e, 'fly')
      FIXED = e.gl.autoAcceptQuests == false and e.gl.autoTurnInQuests == false and e.gl.autoSelectFlight == false
      h = P.Evaluate(e)
      AFTER = h.accept == nil and h.fly == nil and h.tracker == 'Questie'
      -- Questie with auto accept on
      local q = env({ Questie = true }, { qp = { autoAccept = { enabled = true }, autocomplete = true, trackerEnabled = false } })
      h = P.Evaluate(q)
      QUESTIE = h.accept == 'Questie' and h.turnin == 'Questie' and h.tracker == nil
      P.TakeOver(q, 'accept'); P.TakeOver(q, 'turnin')
      QFIX = q.qp.autoAccept.enabled == false and q.qp.autocomplete == false
      -- AllClassPlan's class part reminds too, but isn't recommended: OneForAll's info bar does the trainer
      local a = env({ AllClassPlan = true, AllClassPlan_Mage = true }, { classPart = 'Mage' })
      for _, s in ipairs(P.Status(a, function() return true end)) do st[s.job] = s end
      ACP = st.talents.owner == 'AllClassPlan' and st.talents.recommended == 'Stigfinnaren'
            and not st.talents.asRecommended and not st.talents.fixable
      local o = env({ OneForAll = true }, { ofa = { infoBar = true, infoBarItems = { 'clock', 'trainer' } } })
      for _, s in ipairs(P.Status(o, function() return true end)) do st[s.job] = s end
      OFA_BAR = st.trainer.owner == 'OneForAll' and st.trainer.recommended == 'OneForAll' and st.trainer.asRecommended
      o.ofa.infoBar = false
      for _, s in ipairs(P.Status(o, function() return true end)) do st[s.job] = s end
      OFA_OFF = st.trainer.owner == 'Stigfinnaren' and st.trainer.asRecommended
    """)
    g = lua.globals()
    check(g.DEFAULTS, "Guidelime's defaults accept, turn in and fly; Questie's tracker tracks every quest")
    check(g.REC, "recommended: Stigfinnaren; Guidelime and Questie's tracker can be fixed from here")
    check(g.TRACKER_OFF, "Use Stigfinnaren turns Questie's tracker off and hides it at once")
    check(g.FIXED and g.AFTER, "Use Stigfinnaren turns Guidelime's auto quests and flights off")
    check(g.QUESTIE and g.QFIX, "Questie's auto accept / turn in (when on) are seen and can be turned off")
    check(g.ACP, "AllClassPlan's reminders are seen, but not recommended (no switch: turn it off)")
    check(g.OFA_BAR and g.OFA_OFF, "OneForAll's info bar with New trainer spells does the trainer reminder (recommended)")

    # in the fake WoW: Guidelime as installed by default
    lua = make_player(tug, """
      LOADED['Guidelime'] = true
      GuidelimeData = { autoAcceptQuests = 'Current', autoTurnInQuests = 'Current', autoSelectFlight = true }
    """)
    g = lua.globals()
    lua.execute(LEVEL21 + """
      SF.Refresh(); RunTimers()
      DID = {}
      for id in pairs(SF.Auto.take) do WANT = WANT and math.min(WANT, id) or id end
      DIALOG = { id = WANT }; FireEvent('QUEST_DETAIL')
      BEFORE = table.concat(DID, ','); DID = {}
      SF.Setup.Open(3); SF.Setup.UseRecommended()
      FireEvent('QUEST_DETAIL')
      AFTER = table.concat(DID, ',')
      OFF = GuidelimeData.autoAcceptQuests == false and GuidelimeData.autoSelectFlight == false and StigfinnarenDB.auto
    """)
    check(g.BEFORE == "", "while Guidelime accepts quests, Stigfinnaren doesn't click too (%s)" % g.BEFORE)
    check(g.AFTER.startswith("accept") and g.OFF, "after Use all recommended: Guidelime is quiet, Stigfinnaren accepts (%s)" % g.AFTER)


def reward_weights_test(tug):
    print("\n27) Quest rewards by OneForAll's stat weights")
    lua = new_lua()
    load_addon_file(lua, "Auto.lua")
    lua.execute("""
      local A = SF.Auto
      -- higher item level, wrong stats (int plate for a warrior): not an upgrade by weights
      local plate = { index = 1, usable = true, equipLoc = 'INVTYPE_CHEST', ilvl = 30, equippedIlvl = 20, sell = 900,
                      score = { kind = 'down', pct = 1.5 } }
      local boots = { index = 2, usable = true, equipLoc = 'INVTYPE_FEET', ilvl = 22, equippedIlvl = 22, sell = 300,
                      score = { kind = 'up', pct = 2.4 } }
      local ring = { index = 3, usable = true, equipLoc = 'INVTYPE_FINGER', ilvl = 22, equippedIlvl = 0, sell = 100,
                     score = { kind = 'up', pct = 0.8 } }
      W_UP = A.PickReward({ plate, boots, ring })
      boots.score = { kind = 'same' }; ring.score = { kind = 'down', pct = 0.2 }
      W_NONE = A.PickReward({ plate, boots, ring })
      ring.score = { kind = 'new', pct = 0.5 }
      W_NEW = A.PickReward({ plate, boots, ring })
      -- one piece without a score (not cached in OneForAll yet): item level decides, as before
      ring.score = nil
      W_MIXED = A.PickReward({ plate, boots, ring })
    """)
    g = lua.globals()
    check(g.W_UP.index == 2 and g.W_UP.upgrade and g.W_UP.weights and abs(g.W_UP.pct - 2.4) < 1e-9,
          "the biggest gain by stat weights wins, not the highest item level")
    check(g.W_NONE.index == 1 and g.W_NONE.upgrade is False and g.W_NONE.weights,
          "no upgrade by weights: the reward that sells best is taken")
    check(g.W_NEW.index == 3 and g.W_NEW.upgrade, "an empty slot counts as an upgrade")
    check(g.W_MIXED.index == 3 and g.W_MIXED.upgrade and not g.W_MIXED.weights, "without a score for every piece: item level, as before")

    lua = make_player(tug, """
      LOADED['OneForAll'] = true
      OneForAll = { GearValue = { Change = function(id, link)
        if id == 501 then return 'down', 3.0 elseif id == 502 then return 'up', 1.7 end
      end } }
    """)
    g = lua.globals()
    lua.execute(LEVEL21 + """
      SF.Refresh(); RunTimers()
      EQUIPPED = { [5] = 'chest:old', [8] = 'feet:old' }
      ITEMINFO['chest:old'] = { name = 'Old Vest', ilvl = 15 }
      ITEMINFO['feet:old'] = { name = 'Old Boots', ilvl = 25 }
      ITEMINFO['item:501'] = { name = 'Robe of Intellect', ilvl = 30, equipLoc = 'INVTYPE_CHEST', sell = 500 }
      ITEMINFO['item:502'] = { name = 'Sturdy Boots', ilvl = 22, equipLoc = 'INVTYPE_FEET', sell = 800 }
      for id in pairs(SF.Auto.inGuide) do if COMPLETED[id] then DONE_ID = id; break end end
      DIALOG = { id = DONE_ID, choices = { { name = 'Robe', usable = true, link = 'item:501' }, { name = 'Boots', usable = true, link = 'item:502' } } }
      DID = {}; PRINTED = {}
      FireEvent('QUEST_COMPLETE')
      UP_DID = table.concat(DID, ','); UP_LINE = PlainText(tostring(PRINTED[#PRINTED] or ''))
      OneForAll.GearValue.Change = function(id) return 'down', 1.0 end
      DID = {}; PRINTED = {}
      FireEvent('QUEST_COMPLETE')
      SELL_DID = table.concat(DID, ','); SELL_LINE = PlainText(tostring(PRINTED[#PRINTED] or ''))
    """)
    print("        " + g.UP_LINE)
    check(g.UP_DID == "" and "item:502" in g.UP_LINE and "+1.7%" in g.UP_LINE,
          "the robe has the higher item level, but the boots are the upgrade for this class: left to you, with the %")
    print("        " + g.SELL_LINE)
    check(g.SELL_DID == "reward:2" and "OneForAll's stat weights" in g.SELL_LINE,
          "no upgrade for this class: the best-selling reward is taken (%s)" % g.SELL_DID)


def attune_test(tug):
    print("\n28) Attune: dungeon quests on the route and on the dungeon card")
    lua = new_lua()
    load_addon_file(lua, "Insights.lua")
    lua.execute("""
      local I = SF.Insights
      local attunes = {
        { ID = '170', NAME = 'The Deadmines', GROUP = 'Dungeons', FACTION = 'Alliance', LEVELS = '17-26' },
        { ID = '180', NAME = 'Wailing Caverns', GROUP = 'Dungeons', FACTION = 'Horde', LEVELS = '15-24' },
        { ID = '125', NAME = 'Scarlet Key', GROUP = 'Keys', FACTION = 'Both' },
      }
      local steps = {
        { ID_ATTUNE = '170', TYPE = 'Level', ID_WOWHEAD = '14' },
        { ID_ATTUNE = '170', TYPE = 'Pick Up', ID_WOWHEAD = '168', LOCATION = 'Stormwind City' },
        { ID_ATTUNE = '170', TYPE = 'Quest', ID_WOWHEAD = '65', LOCATION = 'Westfall' },
        { ID_ATTUNE = '170', TYPE = 'Pick Up', ID_WOWHEAD = '167', LOCATION = 'Stormwind City' },
        { ID_ATTUNE = '170', TYPE = 'Pick Up', ID_WOWHEAD = '2040', LOCATION = 'Ironforge' },
        { ID_ATTUNE = '170', TYPE = 'Turn In', ID_WOWHEAD = '168', LOCATION = 'Westfall' },
        { ID_ATTUNE = '170', TYPE = 'Item', ID_WOWHEAD = '1894' },
        { ID_ATTUNE = '180', TYPE = 'Pick Up', ID_WOWHEAD = '914' },
      }
      local list, byQuest = I.AttuneDungeons(attunes, steps, 'Alliance', 'Dungeons')
      LIST = #list == 1 and list[1].key == 'deadmines' and #list[1].quests == 3
      BYQ = byQuest[65] == 'The Deadmines' and byQuest[168] == 'The Deadmines' and byQuest[1894] == nil
            and byQuest[914] == nil and byQuest[14] == nil
      KEY = I.Key('The Deadmines') == I.Key('Deadmines')
      local st = I.QuestStatus(list[1].quests, function(id) return id == 168 end, function(id) return id == 167 end)
      LINE = I.QuestLine(st)
      NONE = I.QuestLine(I.QuestStatus(list[1].quests, function() return true end, function() return false end))
      local d = I.Dungeon(list, 20, 'Alliance')
      d.status = st
      CARD = I.Cards({ dungeon = d })[1].text
    """)
    g = lua.globals()
    check(g.LIST and g.BYQ and g.KEY, "Attune's dungeons for your side, their quests, and the quests leading to them")
    print("        " + str(g.LINE))
    check(g.LINE == "Quests: 1 in your log, 1 to pick up in Ironforge" and g.NONE is None, "the quest line says what is left and where")
    print("        " + g.CARD)
    check("Quests: 1 in your log" in g.CARD and "(from Attune)" in g.CARD, "the dungeon card shows the quests")

    lua = make_player(tug, """
      LOADED['Attune'] = true
      AttuneLang = { DUNGEONS = 'Dungeons' }
      Attune_Data = { attunes = {
        { ID = '170', NAME = 'The Deadmines', GROUP = 'Dungeons', FACTION = 'Alliance', LEVELS = '17-26' } },
        steps = {} }
    """)
    g = lua.globals()
    lua.execute(LEVEL21 + """
      SF.Refresh(); RunTimers()
      -- the current step's quest leads to the Deadmines (Attune)
      CUR_Q = SF.UI.result.current.quests[1].id
      table.insert(Attune_Data.steps, { ID_ATTUNE = '170', TYPE = 'Quest', ID_WOWHEAD = tostring(CUR_Q), LOCATION = 'Westfall' })
      table.insert(Attune_Data.steps, { ID_ATTUNE = '170', TYPE = 'Pick Up', ID_WOWHEAD = '99001', LOCATION = 'Stormwind City' })
      SF.Insights.ResetAttune()
      SF.Refresh(); RunTimers()
      local t = {}
      for _, r in ipairs(REGIONS) do if r._text and r._text:find('Deadmines quest') then t[#t + 1] = PlainText(r._text) end end
      CHIP = table.concat(t, ' | ')
      PARTY = { 'Kalle', 'Olle' }
      FireEvent('GROUP_ROSTER_UPDATE'); RunTimers(); SF.Replan(); RunTimers()
      local c = {}
      for _, card in ipairs(SF.UI.suggCards) do
        if card._shown then c[#c + 1] = PlainText(card.title._text) end
      end
      for _, r in ipairs(REGIONS) do if r._text and r._text:find('to pick up') then c[#c + 1] = PlainText(r._text) end end
      CARDS = table.concat(c, ' || ')
    """)
    print("        chip: " + g.CHIP)
    check("The Deadmines quest" in g.CHIP, "a route step whose quest leads to a dungeon gets a chip (Attune)")
    print("        " + g.CARDS)
    check("Dungeon for your group: The Deadmines" in g.CARDS and "1 to pick up in Stormwind City" in g.CARDS,
          "with only Attune installed, the dungeon card comes from Attune with its quests")


def social_group_test(tug):
    print("\n29) A social group: level on your own, Later while grouped, the route's dungeon")
    lua = new_lua()
    load_addon_file(lua, "Insights.lua")
    lua.execute("""
      local I = SF.Insights
      local list = { { name = 'The Deadmines', level = '17-26', territory = 'Alliance' },
                     { name = 'Ruins of Lordaeron', level = '20-26', territory = 'Contested' } }
      PLAIN = I.Dungeon(list, 22, 'Alliance').name
      PREF = I.Dungeon(list, 22, 'Alliance', nil, { [I.Key('Ruins of Lordaeron')] = true }).name
    """)
    g = lua.globals()
    check(g.PLAIN == "The Deadmines" and g.PREF == "Ruins of Lordaeron",
          "the dungeon the route leads to comes first (%s / %s)" % (g.PLAIN, g.PREF))

    lua = make_player(tug)
    g = lua.globals()
    lua.execute(LEVEL21 + """
      SF.Refresh(); RunTimers()
      PARTY = { 'Kalle', 'Olle' }
      FireEvent('GROUP_ROSTER_UPDATE'); RunTimers(); SF.Refresh(); RunTimers()
      local function has(id)
        for _, s in ipairs(SF.sync.queue) do for _, q in ipairs(s.todoQuests or {}) do if q.id == id then return true end end end
        return false
      end
      -- Later while grouped: gone now, even in the group
      local cur = SF.UI.nowStep
      LQ = cur and cur.todoQuests and cur.todoQuests[1] and cur.todoQuests[1].id
      if LQ then SF.UI.onLater(cur); RunTimers() end
      GONE = LQ ~= nil and not has(LQ)
      IN_LIST = false
      for _, l in ipairs(SF.UI.laterList or {}) do if l.id == LQ then IN_LIST = true end end
      SF.UI.onBringBack(LQ); RunTimers()
      BACK = has(LQ)
      -- /sf solo: the group counts as no group
      GROUPED = SF.Game.GroupSize()
      SlashCmdList.STIGFINNAREN('solo'); RunTimers()
      SOLO = SF.Game.GroupSize() == 1 and StigfinnarenDB.solo == true and not SF.Group.Active()
      SlashCmdList.STIGFINNAREN('solo'); RunTimers()
      AGAIN = SF.Game.GroupSize() == 3 and StigfinnarenDB.solo == false
      PARTY = {}; FireEvent('GROUP_ROSTER_UPDATE'); RunTimers(); SF.Refresh(); RunTimers()
      -- which TUG part: a line in the window
      GUIDE = PlainText(SF.UI.guideText._text)
      -- a dungeon quest (Questie files it under a dungeon): out of the route until you say yes
      local cur = SF.UI.result.current
      DQ = nil
      for _, q in ipairs(cur.todoQuests or {}) do if not SF.Game.LogQuest(q.id) then DQ = q.id end end
      QFIELDS[DQ] = { zoneOrSort = 1581 }
      SF.Game.ClearQuestieCache(); SF.Refresh(); RunTimers()
      DOUT = not has(DQ)
      local function card(id)
        for _, c in ipairs(SF.UI.suggCards) do if c._shown and c.id == id then return c end end
      end
      local c = card('dungeonrun')
      ASK = c and (PlainText(c.title._text) .. ' - ' .. PlainText(c.body._text)) or 'no card'
      if c then c.no:Click(); RunTimers() end
      NO = not has(DQ) and card('dungeonrun') == nil and StigfinnarenChar.dungeonRuns[1581] == false
      SlashCmdList.STIGFINNAREN('class'); RunTimers()
      c = card('dungeonrun')
      if c then c.yes:Click(); RunTimers() end
      YES = has(DQ) and StigfinnarenChar.dungeonRuns[1581] == true and card('dungeonrun') == nil
      -- a step without a place on the map: the arrow still shows its name, and says why
      SF.Map.SetTarget(SF.UI.result.current, nil, 'Take: Bloodied Insignia'); SF.Map.UpdateArrow()
      NOPOS = SF.Map.arrow:IsShown() and PlainText(SF.Map.arrow.name._text) .. ' / ' .. PlainText(SF.Map.arrow.dist._text)
      -- dead: the arrow points at your corpse (here in the zone above, Eastern Kingdoms), and back
      -- at the step once you're alive
      local me = UnitName('player')
      C_DeathInfo = { GetCorpseMapPosition = function(map) if map == 1415 then return { x = 0.4, y = 0.6 } end end }
      local oldInfo = C_Map.GetMapInfo
      C_Map.GetMapInfo = function(map) if map == 1433 then return { mapID = 1433, parentMapID = 1415 } end return { mapID = map, parentMapID = 0 } end
      DEADUNITS[me] = true
      FireEvent('PLAYER_ALIVE'); SF.Map.UpdateArrow()
      local cp = SF.Map.Current()
      CORPSE = tostring(SF.Map.arrow:IsShown()) .. ' / ' .. PlainText(SF.Map.arrow.name._text) .. ' / '
        .. tostring(cp and cp.point and cp.point.map) .. ' / ' .. tostring(cp and cp.point and math.floor(cp.point.x + 0.5))
      DEADUNITS[me] = nil
      FireEvent('PLAYER_UNGHOST'); SF.Map.UpdateArrow()
      CORPSE = CORPSE .. ' | ' .. PlainText(SF.Map.arrow.name._text)
      C_Map.GetMapInfo, C_DeathInfo = oldInfo, nil
      -- "Fly to": done in the destination zone (or town), the arrow goes to the nearest flight master,
      -- and a step without a quest has a Done button
      local CH = SF.Chores
      FLY = tostring(CH.FlyArrived('Redridge Mountains', 'Redridge Mountains', 'Lakeshire')) .. '/'
        .. tostring(CH.FlyArrived('Redridge Mountains', 'Elwynn Forest', 'Goldshire')) .. '/'
        .. tostring(CH.FlyArrived('Lakeshire, Redridge', 'Redridge Mountains', 'Lakeshire'))
      StigfinnarenChar.taxi = { ['Far'] = { wx = 5000, wy = 0, inst = 0 }, ['Near'] = { wx = 100, wy = 0, inst = 0 },
                                ['Other continent'] = { wx = 10, wy = 0, inst = 1 } }
      local fm = CH.NearestFlightMaster({ wx = 0, wy = 0, inst = 0 }, SF.Game.Distance)
      FLY = FLY .. ' | ' .. tostring(fm and fm.wx)
      -- far away: walk to a known flight point, fly to the one nearest the step; close by: walk
      local o = { wx = 0, wy = 0, inst = 0 }
      local cut = CH.FlightShortcut(o, { wx = 5100, wy = 0, inst = 0 }, SF.Game.Distance, 7)
      FLYCUT = tostring(cut and cut.from) .. '>' .. tostring(cut and cut.to) .. ' ' .. tostring(cut and math.floor(cut.secs))
        .. ' | ' .. tostring(CH.FlightShortcut(o, { wx = 300, wy = 0, inst = 0 }, SF.Game.Distance, 7))
        .. ' | ' .. tostring(CH.FlightShortcut(o, { wx = 2600, wy = 0, inst = 0 }, SF.Game.Distance, 7))
        .. ' | ' .. PlainText(SF.UI.NowWhere({ kind = 'fly', via = true, cut = cut, guide = SF.UI.result.current.guide }, {}, nil, SF.Game))
      -- another continent: the boat that makes the walk on both sides shortest
      do
        local function World(map, x, y)
          local ek = (map == 1437 or map == 1434 or map == 1420 or map == 1453)
          return x * 10 + map, y * 10, ek and 0 or 1
        end
        local dist = SF.Game.Distance
        local v = CH.Voyage({ wx = 1763, wy = 438, inst = 1 }, { wx = 1490, wy = 575, inst = 0 }, 'Alliance', World, dist)
        VOYAGE = tostring(v and v.kind) .. ' ' .. tostring(v and v.from) .. '>' .. tostring(v and v.to)
          .. ' | ' .. tostring(CH.Voyage({ wx = 0, wy = 0, inst = 0 }, { wx = 5, wy = 5, inst = 0 }, 'Alliance', World, dist))
          .. ' | ' .. SF.Sync.Label({ kind = 'voyage', voyage = v }, SF.Game)
      end
      -- in the route: a far Now step gets "Fly to X" before it; Done on it walks instead
      do
        local cur0 = SF.UI.result.current
        local ci = SF.UI.extra and SF.UI.extra.info and SF.UI.extra.info[cur0]
        local px, py, pi = SF.Game.PlayerWorld()
        local oldSpeed = SF.Game.Speed
        if ci and ci.point and px then
          StigfinnarenChar.taxi = { ['Here Town, Zone'] = { wx = px + 5, wy = py, inst = pi },
                                    ['There Town, Zone'] = { wx = ci.point.wx, wy = ci.point.wy, inst = ci.point.inst } }
          SF.Game.Speed = function() return 1 end
          SF.Refresh(); RunTimers()
          local c = SF.UI.result.current
          FLYSTEP = tostring(math.floor(ci.dist or -1)) .. ' | ' .. SF.Sync.Label(c, SF.Game) .. ' | '
            .. tostring(((SF.UI.result.upcoming or SF.UI.extra.upcoming or {})[1]) == cur0) .. ' | ' .. PlainText(SF.UI.card.where._text or '')
          SF.UI.card.done:Click(); SF.Refresh(); RunTimers()
          FLYSTEP = FLYSTEP .. ' | ' .. tostring(SF.UI.result.current == cur0)
          StigfinnarenChar.sticky[c.key] = nil
        end
        SF.Game.Speed = oldSpeed
        StigfinnarenChar.taxi = {}
        SF.Refresh(); RunTimers()
      end
      -- "Already done": a quest the game doesn't report as done leaves the route; /sf undone brings it back
      do
        local cur = SF.UI.result.current
        local q = cur and cur.quests and cur.quests[1]
        if q then
          SF.UI.onAlreadyDone(cur); SF.Refresh(); RunTimers()
          DONEHAND = tostring(SF.Game.IsCompleted(q.id)) .. ',' .. tostring(SF.UI.result.current ~= cur)
          SlashCmdList.STIGFINNAREN('undone'); SF.Refresh(); RunTimers()
          DONEHAND = DONEHAND .. ',' .. tostring(SF.Game.IsCompleted(q.id)) .. ',' .. tostring(SF.UI.result.current == cur)
        end
      end
      local res = SF.UI.result
      local realCur = res.current
      local flyStep = { kind = 'fly', fly = 'Redridge Mountains', key = 'test-fly-1', quests = {}, guide = realCur.guide }
      res.current = flyStep
      SF.UI.Render()
      FLY = FLY .. ' | ' .. tostring(SF.UI.card.done:IsShown()) .. '/' .. tostring(SF.UI.card.later:IsShown())
      SF.UI.card.done:Click()
      FLY = FLY .. ' | ' .. tostring(StigfinnarenChar.sticky['test-fly-1'])
      StigfinnarenChar.sticky['test-fly-1'] = nil
      -- the once-a-second check: you're in Redridge, so the step checks itself off
      SF.result.current = flyStep
      RunTickers(1)
      FLY_TICK = tostring(StigfinnarenChar.sticky['test-fly-1'])
      StigfinnarenChar.sticky['test-fly-1'] = nil
      SF.Refresh(); RunTimers()
      FLY = FLY .. ' | ' .. tostring(SF.UI.card.done:IsShown() == false or SF.UI.result.current.todoQuests == nil)
      SlashCmdList.STIGFINNAREN('check')
      -- the guide line opens a list of every part; picking one starts the route there
      SF.Refresh(); RunTimers()
      local r = SF.UI.result
      local curName = r.current.guide.name
      local ci = 1
      for i, gd in ipairs(r.guides) do if gd.name == curName then ci = i end end
      PICK = r.guides[ci + 2].name
      for _, gd in ipairs(r.guides) do if gd.name == '22-23 Redridge Mountains' then PICK = gd.name end end
      SF.UI.ToggleGuideMenu()
      local m = SF.UI.guideMenu
      MENU_OPEN = m:IsShown()
      MENU_FIRST = m.items[2].label .. ' / ' .. #m.items
      local row
      for _ = 1, 10 do
        for _, rw in ipairs(m.rows) do if rw._shown and rw.item and rw.item.name == PICK then row = rw end end
        if row then break end
        m:GetScript('OnMouseWheel')(m, -1)
      end
      if row then row:Click(); RunTimers() end
      PICKED_NOW = SF.UI.result.current and SF.UI.result.current.guide.name
      -- every quest the route works on or turns in is in your log, or taken earlier in the route
      local taken, orphan = {}, {}
      for _, st in ipairs(SF.sync.queue) do
        for _, q in ipairs(st.todoQuests or {}) do
          if q.kind == 'QA' then taken[q.id] = true
          elseif not taken[q.id] and not SF.Game.LogQuest(q.id) and not SF.Game.IsCompleted(q.id) then
            orphan[#orphan + 1] = q.kind .. q.id
          end
        end
      end
      ORPHANS = table.concat(orphan, ',')
      -- every Take whose prerequisite isn't done has its hand-in in the route
      local function preCheck()
        local handed, early, n = {}, {}, 0
        for id in pairs(SF.Game.LogQuests()) do handed[id] = true end
        for _, gd in ipairs(SF.sync.guides) do
          for _, st in ipairs(gd.steps) do
            if st.status == 'todo' then
              for _, q in ipairs(st.todoQuests or {}) do if q.kind == 'QT' then handed[q.id] = true end end
            end
          end
        end
        for _, gd in ipairs(SF.sync.guides) do
          for _, st in ipairs(gd.steps) do
            if st.status == 'todo' then
              for _, q in ipairs(st.todoQuests or {}) do
                for _, p in ipairs(q.kind == 'QA' and q.after or {}) do
                  n = n + 1
                  if not handed[p] and not SF.Game.IsCompleted(p) then early[#early + 1] = 'QA' .. q.id .. '<' .. p end
                end
              end
            end
          end
        end
        return table.concat(early, ','), n
      end
      PRE_EARLY, PRE_COUNT = preCheck()
      -- no step anywhere in the route for a quest you haven't got and won't take
      local takes, lost = {}, {}
      for _, gd in ipairs(SF.sync.guides) do
        for _, st in ipairs(gd.steps) do
          if st.status == 'todo' then
            for _, q in ipairs(st.todoQuests or {}) do if q.kind == 'QA' then takes[q.id] = true end end
          end
        end
      end
      local pickIdx
      for i, gd in ipairs(SF.sync.guides) do if gd.name == PICK then pickIdx = i end end
      local earlierTake = {}
      for i = 1, (pickIdx or 1) - 1 do
        for _, st in ipairs(SF.sync.guides[i].steps) do
          for _, q in ipairs(st.quests or {}) do if q.kind == 'QA' then earlierTake[q.id] = true end end
        end
      end
      local onlyPicked = true
      for i, gd in ipairs(SF.sync.guides) do
        for _, st in ipairs(gd.steps) do
          if st.status == 'todo' then
            for _, q in ipairs(st.todoQuests or {}) do
              if q.kind ~= 'QA' and earlierTake[q.id] and not takes[q.id] and not SF.Game.LogQuest(q.id)
                  and not SF.Game.IsCompleted(q.id) then lost[#lost + 1] = q.kind .. q.id end
            end
          end
        end
      end
      LOST = table.concat(lost, ',')
      -- three parts: A takes 1 (done in B, the picked part) and 2 (handed in at C, far later)
      local function st(kind, k, id, g) return { kind = kind, status = 'todo', index = 1,
        quests = { { id = id, kind = k } }, todoQuests = { { id = id, kind = k } }, guide = g } end
      local A, B, C = { name = 'A', steps = {} }, { name = 'B', steps = {} }, { name = 'C', steps = {} }
      A.steps = { st('accept', 'QA', 1, A), st('accept', 'QA', 2, A) }
      B.steps = { st('do', 'QC', 1, B), st('turnin', 'QT', 1, B) }
      C.steps = { st('turnin', 'QT', 2, C) }
      local FG = { LogQuest = function() end, LogQuests = function() return {} end,
                   IsCompleted = function() return false end, QuestName = function(id) return 'Q' .. id end }
      SF.Sync.Collect({ A, B, C }, { level = 22, xp = 0, xpMax = 1 }, FG, 'B')
      -- a far step kept from before the picked part waits; what depends on it leaves the plan
      local function rs(kind, k, id, x, early, after) return { kind = kind, key = kind .. id, early = early,
        todoQuests = { { id = id, kind = k, after = after } }, quests = { { id = id, kind = k } }, _x = x } end
      local shoes = rs('turnin', 'QT', 118, 2300, true)
      local verner = rs('accept', 'QA', 119, 2300, true, { 118 })
      local vernerIn = rs('turnin', 'QT', 119, 50, false)
      local gnolls = rs('accept', 'QA', 89, 40, false)
      local fish = rs('turnin', 'QT', 127, 300, true)
      -- A Baying of Gnolls needs Return to Verner: its Take, and then its Do and Turn-in, wait too;
      -- a step that also works on another quest keeps that one
      local baying = rs('accept', 'QA', 124, 60, false, { 119 })
      local bayingDo = rs('do', 'QC', 124, 70, false)
      bayingDo.todoQuests[2] = { id = 89, kind = 'QC' }
      local bayingIn = rs('turnin', 'QT', 124, 60, false)
      local q2, ex2, dr2 = SF.Router.Defer({ shoes, verner, vernerIn, gnolls, baying, bayingDo, bayingIn, fish }, {}, { _x = 0 },
        function(s) return { _x = s._x } end, function(a, b) return math.abs(a._x - b._x) end,
        function(id) return id == 118 end)
      local names = {}
      for _, s in ipairs(q2) do
        local ids = {}
        for _, q in ipairs(s.todoQuests) do ids[#ids + 1] = q.id end
        names[#names + 1] = s.key .. (#ids > 1 and '' or '') .. ((s.kind == 'do') and ('[' .. table.concat(ids, '+') .. ']') or '')
      end
      local exn = {}
      for _, s in ipairs(ex2) do exn[#exn + 1] = s.key end
      DEFER = table.concat(names, ',') .. ' | ' .. table.concat(exn, ',') .. ' | ' .. #(dr2 or {})
      -- the guide line: the picked part until the route moves past it, then the part you're in
      local gl = { guides = { A, B, C }, picked = 'B' }
      gl.current = { guide = A }; local n1, p1 = SF.UI.GuideLineName(gl)
      gl.current = { guide = B }; local n2, p2 = SF.UI.GuideLineName(gl)
      gl.current = { guide = C }; local n3, p3 = SF.UI.GuideLineName(gl)
      GLINE = n1 .. tostring(p1) .. ',' .. n2 .. tostring(p2) .. ',' .. n3 .. tostring(p3)
      PICK3 = A.steps[1].status .. ',' .. A.steps[2].status .. ',' .. C.steps[1].status
      -- a Take whose prerequisite is nowhere on the route goes, and so do its Do and Turn-in
      local D = { name = 'D', steps = {} }
      local take = st('accept', 'QA', 5, D); take.todoQuests[1].after = { 6 }
      D.steps = { take, st('do', 'QC', 5, D), st('turnin', 'QT', 5, D) }
      SF.Sync.Collect({ D }, { level = 22, xp = 0, xpMax = 1 }, FG, nil)
      -- a Turn-in for a quest you never took (its Take is in a part that isn't loaded) goes;
      -- one for a quest you have (even under a collapsed header) stays
      local E = { name = 'E', steps = { st('turnin', 'QT', 945, nil), st('turnin', 'QT', 946, nil) } }
      E.steps[1].guide, E.steps[2].guide = E, E
      local FG2 = { LogQuest = function(id) if id == 946 then return { objectives = {} } end end,
                    LogQuests = function() return { [946] = {} } end,
                    IsCompleted = function() return false end, QuestName = function(id) return 'Q' .. id end }
      SF.Sync.Collect({ E }, { level = 22, xp = 0, xpMax = 1 }, FG2, nil)
      NOTHAD = E.steps[1].status .. ',' .. E.steps[2].status .. ',' .. tostring(E.steps[1].reason)
      local oldOn = C_QuestLog and C_QuestLog.IsOnQuest
      C_QuestLog = C_QuestLog or {}
      C_QuestLog.IsOnQuest = function(id) return id == 4242 end
      HIDDEN_LOG = SF.Game.LogQuest(4242) ~= nil and SF.Game.LogQuest(4243) == nil
      C_QuestLog.IsOnQuest = oldOn
      ORPH = D.steps[1].status .. ',' .. D.steps[2].status .. ',' .. D.steps[3].status
      -- a Take the picked part keeps (taken one part early) whose prerequisite is in an
      -- earlier part: the prerequisite stays in the route too (Show of Force / Encroaching Gnolls)
      local qa, qt, gq
      for gi, gd in ipairs(SF.sync.guides) do
        if gd.name == PICK then break end
        for _, st in ipairs(gd.steps) do
          for _, q in ipairs(st.quests) do
            if q.kind == 'QA' and not qa and not SF.Game.LogQuest(q.id) and not SF.Game.IsCompleted(q.id) then qa = q.id; gq = gi
            elseif q.kind == 'QA' and qa and not qt and q.id ~= qa and gi == gq then qt = q.id end
          end
        end
      end
      local oldPre, oldQS = SF.Game.MissingPre, SF.Sync.Run
      SF.Game.MissingPre = function(id) if id == qt then return { all = { qa } } end return oldPre(id) end
      local pg = SF.guides
      -- the picked part works on qt, so its earlier Take stays
      local extra = { kind = 'turnin', quests = { { id = qt, kind = 'QT' } }, raw = 'TurnIn: [QT' .. qt .. ']' }
      for _, gd in ipairs(pg) do if gd.name == PICK then table.insert(gd.steps, 1, extra) end end
      SF.Refresh(); RunTimers()
      local keptQT, keptQA
      for _, st in ipairs(SF.sync.queue) do
        for _, q in ipairs(st.todoQuests or {}) do
          if q.id == qt and q.kind == 'QA' then keptQA = true end
          if q.id == qa and q.kind == 'QT' then keptQT = true end
        end
      end
      PRE_CHAIN = tostring(qa) .. '>' .. tostring(qt) .. ' takeKept=' .. tostring(keptQA) .. ' preKept=' .. tostring(keptQT)
      PRE_CHAIN_OK = (not keptQA) or keptQT
      PRE_EARLY2 = preCheck()
      for _, gd in ipairs(pg) do if gd.name == PICK then table.remove(gd.steps, 1) end end
      SF.Game.MissingPre = oldPre
      SF.Refresh(); RunTimers()
      PICKED_LINE = PlainText(SF.UI.guideText._text)
      -- a Take Questie says isn't offered to you (follow-up done, race...) leaves the route
      local nowQA
      for _, st in ipairs(SF.sync.queue) do
        for _, q in ipairs(st.todoQuests or {}) do if q.kind == 'QA' and not nowQA then nowQA = q.id end end
      end
      NOT_DOABLE = { [nowQA] = true }
      SF.Game.ClearQuestieCache(); SF.Refresh(); RunTimers()
      local still = false
      for _, st in ipairs(SF.sync.queue) do
        for _, q in ipairs(st.todoQuests or {}) do if q.id == nowQA and q.kind == 'QA' then still = true end end
      end
      DOABLE_GONE = nowQA and not still
      local out = {}
      local oldPrint = SF.Print
      SF.Print = function(t) out[#out + 1] = t end
      SlashCmdList.STIGFINNAREN('quest ' .. nowQA)
      SF.Print = oldPrint
      DOABLE_TEXT = table.concat(out, ' | ')
      NOT_DOABLE = nil
      SF.Game.ClearQuestieCache(); SF.Refresh(); RunTimers()
      -- hovering a step shows "? Why this quest"; clicking the Now card opens the map and the log
      GameTooltip:Hide()
      SF.UI.card:GetScript('OnEnter')(SF.UI.card)
      local tip = {}
      for _, l in ipairs(GameTooltip._lines or {}) do tip[#tip + 1] = type(l) == 'table' and (l.text or l[1]) or l end
      WHY_TIP = table.concat(tip, ' | ')
      -- in the real flow: the Next rows' names have their quest's color, the same for one quest's steps
      do
        SF.Refresh(); RunTimers()
        local byQuest, ok, colored = {}, true, 0
        for _, row in ipairs(SF.UI.rows) do
          local id = row:IsShown() and SF.StepQuest(row.step)
          if id then
            local c = row.dot:IsShown() and row.dot._color or nil
            if c and c[1] ~= SF.color.text[1] then colored = colored + 1 end
            if byQuest[id] and byQuest[id] ~= (c and c[1] .. ',' .. c[2]) then ok = false end
            byQuest[id] = c and c[1] .. ',' .. c[2]
          end
        end
        FLOW_COLORS = colored .. '/' .. tostring(ok)
      end
      do
      local function idx(id) for k, c in ipairs(SF.QUEST_COLORS) do if c == SF.QuestColor(id) then return k end end end
      SF.AssignQuestColors({ 901, 902, 901, 903 })
      local a1, a2, a3 = idx(901), idx(902), idx(903)
      SF.AssignQuestColors({ 902, 903, 904 })
      local b2, b3, b4 = idx(902), idx(903), idx(904)
      QCOLORS = tostring(a1 ~= a2 and a2 ~= a3 and a1 ~= a3) .. '/' .. tostring(b2 == a2 and b3 == a3)
        .. '/' .. tostring(b4 ~= b2 and b4 ~= b3 and b4 ~= a1)
      end
      -- a hand-in that opens a quest further on: a line on the card, that quest's row and map pin colored
      do
        local res, inf = SF.UI.result, SF.UI.extra.info
        local cur, nxt = res.current, res.upcoming[1]
        inf[cur] = inf[cur] or { reasons = {} }
        inf[nxt] = inf[nxt] or { reasons = {} }
        inf[cur].unlocks = { { name = 'Ruuzel', color = SF.QUEST_COLORS[5] } }
        inf[nxt].unlocked, inf[nxt].color = true, SF.QUEST_COLORS[5]
        SF.UI.Render()
        local card, row = SF.UI.card, SF.UI.rows[1]
        local c = row.dot._color or {}
        local u = SF.QUEST_COLORS[5]
        UNLOCK_UI = tostring(card.unlock:IsShown()) .. ' | ' .. PlainText(card.unlock:GetText() or '') .. ' | '
          .. tostring(c[1] == u[1] and c[3] == u[3])
        inf[cur].unlocks, inf[nxt].unlocked, inf[nxt].color = nil, nil, nil
        SF.UI.Render()
        UNLOCK_UI = UNLOCK_UI .. ' | ' .. tostring(card.unlock:IsShown()) .. '/' .. tostring(not row.dot:IsShown() or (row.dot._color or {})[1] ~= u[1])
        local pinsSeen = {}
        SF.Map.SetPins({ { step = cur, point = { map = 1429, x = 50, y = 50 }, label = 'a' },
                         { step = nxt, point = { map = 1429, x = 51, y = 50 }, label = 'b', unlocked = true } })
      end
      OPENED_MAP, SELECTED_QUEST = nil, nil
      C_QuestLog = C_QuestLog or {}
      C_QuestLog.SetSelectedQuest = function(id) SELECTED_QUEST = id end
      local st = SF.UI.nowStep
      local inLogStep
      for _, s in ipairs(SF.sync.queue) do
        for _, q in ipairs(s.todoQuests or {}) do if SF.Game.LogQuest(q.id) and not inLogStep then inLogStep = s end end
      end
      SF.UI.card:GetScript('OnMouseUp')(SF.UI.card)
      -- only the client's own calls: no Blizzard panels shown from addon code (that taints Forever's UI)
      OPENED = tostring(OPENED_MAP ~= nil) .. '/' .. tostring(WorldMapFrame:IsShown() or QuestLogFrame:IsShown())
      -- a quest you have: the log opens at it
      local qid = st.todoQuests[1].id
      QUESTLOG[#QUESTLOG + 1] = { title = 'Have', level = 20, id = qid, objectives = {} }
      SF.Game.ScanLog()
      local got = SF.Game.OpenQuest(qid, nil)
      local oldLock = InCombatLockdown
      InCombatLockdown = function() return true end
      local none, why = SF.Game.OpenQuest(qid, { map = 1433 })
      InCombatLockdown = oldLock
      OPENED = OPENED .. ' | ' .. table.concat(got, ',') .. '/' .. tostring(SELECTED_QUEST == qid) .. ' | ' .. #none .. tostring(why)
      -- the modern quest log (Forever): the tracker leaves watches alone, nothing selects log
      -- entries on its own, and abandon goes through C_QuestLog (no Blizzard UI code from us)
      local touched, selected = false, false
      local oA, oR, oS, oU = AddQuestWatch, RemoveQuestWatch, SelectQuestLogEntry, QuestWatch_Update
      AddQuestWatch = function() touched = true end; RemoveQuestWatch = function() touched = true end
      QuestWatch_Update = function() touched = true end
      SelectQuestLogEntry = function() selected = true end
      local oldTrack = StigfinnarenDB.chores and StigfinnarenDB.chores.tracker
      SF.Chores.Track(SF.result.current, SF.result.upcoming)
      SF.Game.ReadLogXP()
      local abandoned = {}
      C_QuestLog.SetAbandonQuest = function() abandoned[#abandoned + 1] = 'set' end
      C_QuestLog.AbandonQuest = function() abandoned[#abandoned + 1] = 'abandon:' .. tostring(SELECTED_QUEST) end
      SF.Chores.AbandonQuests({ { id = qid } })
      AddQuestWatch, RemoveQuestWatch, SelectQuestLogEntry, QuestWatch_Update = oA, oR, oS, oU
      MODERN = tostring(SF.Game.ModernQuestLog()) .. '/' .. tostring(touched) .. '/' .. tostring(selected)
        .. '/' .. table.concat(abandoned, ',')
      MODERN_QID = qid
      table.remove(QUESTLOG); SF.Game.ScanLog()
      WorldMapFrame:Hide(); QuestLogFrame:Hide()
      local early = { guide = SF.UI.result.guides[1] }
      EARLY_WHERE = SF.UI.WhereText(early, SF.UI.result)
      local ag, ai = SF.AheadFrom({ guide = SF.UI.result.guides[1], current = { index = 3 },
                                    picked = PICK, guides = SF.UI.result.guides })
      AHEAD_FROM = ag.name .. ' #' .. ai
      local bg, bi = SF.AheadFrom({ guide = SF.UI.result.guides[#SF.UI.result.guides], current = { index = 3 },
                                    picked = PICK, guides = SF.UI.result.guides })
      AHEAD_LATER = bi == 3 and bg ~= nil and bg.name ~= PICK
      LATE_WHERE = SF.UI.WhereText({ guide = { name = PICK } }, SF.UI.result)
      MENU_CLOSED = not m:IsShown()
      SF.UI.ToggleGuideMenu()
      m.offset = 0; SF.UI.FillGuideMenu()
      m.rows[2]:Click(); RunTimers()
      AUTO_NOW = SF.UI.result.current.guide.name
      AUTO_SAVED = StigfinnarenChar.guideFrom
      WORLD_DOTS = SF.Map.worldDotCount
      -- the route line: the way to the next stop is leg 1, the rest come after; no dots
      -- right around you or on a stop
      local rp = SF.Map.RoutePoints({ wx = 0, wy = 0, inst = 0 },
        { { wx = 100, wy = 0, inst = 0 }, { wx = -200, wy = 0, inst = 0 } }, 22, 70)
      local l1, l2, nearYou, nearStop = 0, 0, false, false
      for _, p in ipairs(rp) do
        if p.leg == 1 then l1 = l1 + 1 elseif p.leg == 2 then l2 = l2 + 1 end
        if p.leg == 1 and math.abs(p.wx) < SF.Map.CLEAR_START then nearYou = true end
        if math.abs(p.wx - 100) < SF.Map.CLEAR_STOP or math.abs(p.wx + 200) < SF.Map.CLEAR_STOP then nearStop = true end
      end
      LEGS = l1 .. '/' .. l2 .. (nearYou and ' near you' or '') .. (nearStop and ' on a stop' or '')
      -- the line ends at a flight / hearthstone / boat
      local stops = SF.Map.LineStops({
        { step = { kind = 'turnin' }, point = { wx = 1 } },
        { step = { kind = 'fly' }, point = { wx = 2 } },
        { step = { kind = 'turnin' }, point = { wx = 3 } } })
      local stops2 = SF.Map.LineStops({
        { step = { kind = 'text', raw = 'Take the boat to Auberdine' }, point = { wx = 1 } },
        { step = { kind = 'turnin' }, point = { wx = 2 } } })
      LINE_STOPS = #stops .. '/' .. #stops2
      -- zone crossings: learned from walking, used for a leg into another zone
      local db = {}
      local learned = SF.Map.LearnCrossing(db, 1429, 1433, { wx = 1000, wy = 0, inst = 0 }, { wx = 1010, wy = 0, inst = 0 })
      local teleport = SF.Map.LearnCrossing(db, 1429, 1453, { wx = 0, wy = 0, inst = 0 }, { wx = 900, wy = 0, inst = 0 })
      SF.Map.LearnCrossing(db, 1433, 1429, { wx = 1004, wy = 2, inst = 0 }, { wx = 996, wy = 2, inst = 0 })
      local here = { wx = 0, wy = 500, inst = 0, map = 1429 }
      local path = SF.Map.Path(here, { { wx = 300, wy = 500, inst = 0, map = 1429 },
                                       { wx = 2000, wy = 0, inst = 0, map = 1433 } }, db)
      local unknown = SF.Map.Path(here, { { wx = 300, wy = 500, inst = 0, map = 1429 },
                                          { wx = 0, wy = 3000, inst = 0, map = 1431 } }, db)
      CROSS = tostring(learned) .. '/' .. tostring(teleport) .. '/' .. #db[1429][1433] .. '/' .. db[1429][1433][1].n
        .. ' | ' .. #path .. (path[2] and path[2].via and ' via' or '') .. ' | ' .. #unknown
      -- trails: the ground you walk; a leg follows it around a mountain when it isn't a big detour
      local function walk(tdb, st, pts)
        for _, q in ipairs(pts) do
          local x0, y0, x1, y1 = q[1], q[2], q[3], q[4]
          local len = math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2)
          for k = 0, math.floor(len / 10) do
            SF.Trails.Record(tdb, st, { wx = x0 + (x1 - x0) * k * 10 / len, wy = y0 + (y1 - y0) * k * 10 / len, inst = 0 })
          end
        end
      end
      local tdb, st = {}, {}
      walk(tdb, st, { { 0, 0, 0, 150 }, { 0, 150, 400, 150 }, { 400, 150, 400, 0 } })
      local around = SF.Trails.Path(tdb, { wx = 0, wy = 0, inst = 0 }, { wx = 400, wy = 0, inst = 0 })
      local high = 0
      for _, w in ipairs(around or {}) do high = math.max(high, w.wy) end
      local far, fst = {}, {}
      walk(far, fst, { { 0, 0, 0, 300 }, { 0, 300, 400, 300 }, { 400, 300, 400, 0 } })
      local detour = SF.Trails.Path(far, { wx = 0, wy = 0, inst = 0 }, { wx = 400, wy = 0, inst = 0 })
      -- a teleport (hearth) doesn't link the two places
      local tp, tst = {}, {}
      walk(tp, tst, { { 0, 0, 100, 0 } })
      SF.Trails.Record(tp, tst, { wx = 3000, wy = 0, inst = 0 })
      walk(tp, tst, { { 3000, 0, 3100, 0 } })
      local jumped = SF.Trails.Path(tp, { wx = 0, wy = 0, inst = 0 }, { wx = 3100, wy = 0, inst = 0 })
      -- the route line's dots follow the trail
      local tpath = SF.Map.Path({ wx = 0, wy = 0, inst = 0, map = 1429 }, { { wx = 400, wy = 0, inst = 0, map = 1429 } }, {}, tdb)
      local tdots = SF.Map.RoutePoints({ wx = 0, wy = 0, inst = 0 }, tpath, 22, 70)
      local onTrail = #tdots > 0
      for _, d in ipairs(tdots) do
        if not (math.abs(d.wx) < 20 or math.abs(d.wx - 400) < 20 or math.abs(d.wy - 150) < 20) then onTrail = false end
      end
      TRAILS = tostring(around ~= nil) .. '/' .. math.floor(high) .. ' | ' .. tostring(detour == nil) .. ' | '
        .. tostring(jumped == nil) .. ' | ' .. tostring(onTrail) .. '/' .. tostring(tpath[#tpath].via == nil)
        .. ' | ' .. tostring(SF.Trails.Count(tdb) > 20 and SF.Trails.Count(tdb) < 50)
      -- the arrow skips objectives you've finished (Assessing the Threat: Mongrels done, Poachers left)
      local FG = {
        HasQuestie = function() return true end,
        Questie = function(id, f) if f == 'objectives' then return { { { 1, 'Mongrel' }, { 2, 'Poacher' } } } end end,
        Npc = function(id, f) if f == 'spawns' then return { [44] = { id == 1 and { 10, 10 } or { 80, 80 } } } end end,
        Object = function() end, Item = function() end,
        UiMapForArea = function() return 1433 end,
        World = function(map, x, y) return x * 10, y * 10, 0 end,
        Distance = function(a, b) return math.sqrt((a.wx - b.wx) ^ 2 + (a.wy - b.wy) ^ 2) end,
        LogQuest = function() return { objectives = { { text = 'Mongrel slain: 10/10', done = true },
                                                      { text = 'Poacher slain: 0/6', done = false } } } end,
      }
      local pt = SF.Locate.Point({ kind = 'do', todoQuests = { { id = 20, kind = 'QC' } } }, { wx = 100, wy = 100, inst = 0 }, FG)
      OBJ_TARGET = pt and pt.wx
      FG.LogQuest = function() return nil end
      local pt2 = SF.Locate.Point({ kind = 'do', todoQuests = { { id = 20, kind = 'QC' } } }, { wx = 100, wy = 100, inst = 0 }, FG)
      OBJ_TARGET_ALL = pt2 and pt2.wx
      -- a quest an item starts: where the item drops; in your bags, right where you are,
      -- with the item on the quest-item button
      local bags = 0
      local IG = {
        HasQuestie = function() return true end,
        Questie = function(id, f) if f == 'startedBy' then return { nil, nil, { 555 } } end end,
        Item = function(id, f)
          if f == 'npcDrops' then return { 7 } end
          if f == 'name' then return 'Nibbled-On Book' end
        end,
        Npc = function(id, f)
          if f == 'spawns' then return { [44] = { { 60, 40 } } } end
          if f == 'name' then return 'Kobold Digger' end
        end,
        Object = function() end,
        ItemCount = function() return bags end, ItemUsable = function() return false end,
        UiMapForArea = function() return 1433 end,
        World = function(map, x, y) return x * 10, y * 10, 0 end,
        Distance = function(a, b) return math.sqrt((a.wx - b.wx) ^ 2 + (a.wy - b.wy) ^ 2) end,
      }
      local take = { kind = 'accept', todoQuests = { { id = 30, kind = 'QA' } } }
      local from = { wx = 100, wy = 100, inst = 0, map = 1433 }
      local p1 = SF.Locate.Point(take, from, IG)
      local w1, b1 = SF.UI.NpcFor(take, IG), SF.Buttons.ItemFor({ take }, IG)
      bags = 1
      local p2 = SF.Locate.Point(take, from, IG)
      ITEM_START = tostring(p1 and p1.wx) .. ',' .. tostring(p2 and p2.wx and p2.here) .. ' | ' .. tostring(w1) .. ' | '
        .. tostring(SF.UI.NpcFor(take, IG)) .. ' | ' .. tostring(b1) .. ',' .. tostring(SF.Buttons.ItemFor({ take }, IG))
      -- the client's "secret" values (in combat): not compared, no error
      local oldSpeed = GetUnitSpeed
      GetUnitSpeed = function() return setmetatable({}, {}) end
      SECRET_OK = pcall(function() SF.Game.Speed(); SF.Refresh(); RunTimers() end)
      GetUnitSpeed = oldSpeed
      -- a chain whose parts share one name: "(part n)" in the label
      local ids = {}
      for _, gd in ipairs(SF.guides) do
        for _, st in ipairs(gd.steps) do
          for _, q in ipairs(st.quests) do if #ids < 2 and q.id ~= ids[1] then ids[#ids + 1] = q.id end end
        end
      end
      local oldName = SF.Game.QuestName
      SF.Game.QuestName = function(id, n) if id == ids[1] or id == ids[2] then return 'Same Name' end return oldName(id, n) end
      SF.Sync.ResetParts()
      PART = SF.Sync.Label({ kind = 'accept', quests = { { id = ids[2] } }, todoQuests = { { id = ids[2] } } }, SF.Game)
      SF.Game.QuestName = oldName
      SF.Sync.ResetParts()
    """)
    check(g.GONE and g.IN_LIST and g.BACK, "Later while grouped hides the quest now; Do now brings it back")
    check(g.GROUPED == 3 and g.SOLO and g.AGAIN, "/sf solo: a social group counts as no group, and back")
    print("        " + str(g.GUIDE))
    check(str(g.GUIDE).startswith("Guide: ") and "-" in str(g.GUIDE)[7:12], "the window says which TUG part the step is from")
    print("        " + str(g.ASK))
    check(g.DQ is not None and g.DOUT and str(g.ASK).startswith("Run Ruins of Lordaeron?"),
          "a dungeon run stays out of the route, and a card asks first")
    check(g.NO and g.YES, "No keeps the route around it; Yes (after /sf class) puts its quests in")
    print("        picked " + str(g.PICK) + ": now " + str(g.PICKED_NOW) + " | " + str(g.PICKED_LINE))
    check(g.MENU_OPEN and "Automatic" in str(g.MENU_FIRST) and g.MENU_CLOSED,
          "clicking the guide line opens the list of every part")
    check(g.ORPHANS == "", "after picking a part, no step for a quest you haven't taken (%s)" % g.ORPHANS)
    check(str(g.EARLY_WHERE) == "Taken early for " + str(g.PICK)
          and g.LATE_WHERE == g.PICK, "a step TUG takes one part early says so on the card (%s)" % g.EARLY_WHERE)
    check(g.AHEAD_FROM == str(g.PICK) + " #1" and g.AHEAD_LATER,
          "levels ahead of TUG counts from the picked part, not a step taken early (%s)" % g.AHEAD_FROM)
    check("Why this quest?" in str(g.WHY_TIP) and "in your log" in str(g.WHY_TIP) and "Click: open the map" in str(g.WHY_TIP),
          "hovering a step shows why the quest is on the route (%s)" % str(g.WHY_TIP)[-160:])
    check(str(g.MODERN) == "true/false/false/set,abandon:%s" % g.MODERN_QID,
          "on Forever's quest log: no tracker changes, no log selection by itself, abandon via C_QuestLog (%s)" % g.MODERN)
    check(g.QCOLORS == "true/true/true",
          "each quest on screen has its own color, keeps it while shown, and a new one doesn't reuse a just-gone color (%s)" % g.QCOLORS)
    check(str(g.FLOW_COLORS).split("/")[0] != "0" and str(g.FLOW_COLORS).endswith("/true"),
          "in the window each quest's steps share one color (%s)" % g.FLOW_COLORS)
    check(str(g.UNLOCK_UI) == "true | Unlocks: Ruuzel - hand in first | true | false/true",
          "the Now card says what a hand-in opens, and that quest's row has its own color (%s)" % g.UNLOCK_UI)
    check(str(g.OPENED) == "true/false | log/true | 0combat", "clicking the Now card opens the map with the quest, safely, not in combat (%s)" % g.OPENED)
    check(g.DOABLE_GONE, "a Take Questie says isn't offered to you leaves the route")
    check("not offered to you" in str(g.DOABLE_TEXT) and "QA: skip" in str(g.DOABLE_TEXT),
          "/sf quest says why (%s)" % str(g.DOABLE_TEXT)[:160])
    check(g.DEFER == "accept89,do124[89],turnin127 | turnin118 | 4",
          "a far step from before the picked part waits until you pass it (%s)" % g.DEFER)
    check(g.NOTHAD == "skip,todo,not in your quest log",
          "a Turn-in for a quest you never took leaves the route, one you have stays (%s)" % g.NOTHAD)
    check(g.HIDDEN_LOG, "a quest under a collapsed quest log header still counts as in your log")
    check(g.ORPH == "skip,skip,skip", "a Take that can't happen takes its Do and Turn-in with it (%s)" % g.ORPH)
    check(g.GLINE == "Btrue,Btrue,Cfalse", "the guide line shows the part you're in once past the picked one (%s)" % g.GLINE)
    check(g.PICK3 == "todo,skip,skip",
          "picking a part keeps Takes it needs, and drops a far-later quest's Take and hand-in (%s)" % g.PICK3)
    check(g.LOST == "", "after picking a part, no later step for a quest you left behind (%s)" % g.LOST)
    check(g.PRE_EARLY == "", "after picking a part, no Take whose prerequisite is left out (%s, %d checked)"
          % (g.PRE_EARLY, g.PRE_COUNT))
    check(g.PRE_CHAIN_OK and g.PRE_EARLY2 == "",
          "a Take kept from an earlier part keeps its prerequisite too (%s | %s)" % (g.PRE_CHAIN, g.PRE_EARLY2))
    check(str(g.PICKED_LINE).startswith("Guide: " + str(g.PICK)) and "(picked)" in str(g.PICKED_LINE),
          "picking a part starts the route there")
    check(g.AUTO_SAVED is None and g.AUTO_NOW != g.PICK, "Automatic goes back to TUG's order (%s)" % g.AUTO_NOW)
    print("        item-started quest: " + str(g.ITEM_START))
    check(g.ITEM_START == "600,true | Nibbled-On Book, drops from Kobold Digger | Use Nibbled-On Book from your bags | nil,555",
          "a quest an item starts: the arrow goes to where it drops; in your bags it starts where you are, on the item button (%s)" % g.ITEM_START)
    check(g.OBJ_TARGET == 800 and g.OBJ_TARGET_ALL == 100,
          "the arrow skips objectives you've finished (%s, without the log %s)" % (g.OBJ_TARGET, g.OBJ_TARGET_ALL))
    check(g.TRAILS == "true/150 | true | true | true/true | true",
          "the route line follows trails you've walked, not a big detour or a teleport (%s)" % g.TRAILS)
    check(g.LEGS == "2/12", "the route line: next stop bright, no dots around you or on a stop (%s)" % g.LEGS)
    check(g.CROSS == "true/false/1/2 | 3 via | 1",
          "the line goes through a zone crossing you've walked, and stops where it knows none (%s)" % g.CROSS)
    check(g.LINE_STOPS == "2/1", "the route line ends at a flight, hearthstone or boat (%s)" % g.LINE_STOPS)
    check(g.WORLD_DOTS and g.WORLD_DOTS > 0, "the route line is on the world map too (%s dots)" % g.WORLD_DOTS)
    check(g.SECRET_OK, "a secret value from the client (in combat) gives no error")
    check(g.PART == "Take: Same Name (part 2)", "chain parts with the same name are numbered (%s)" % g.PART)
    fs = str(g.FLYSTEP).split(' | ')
    check(len(fs) == 5 and fs[1] == "Fly to There Town, Zone" and fs[2] == "true" and fs[4] == "true"
          and re.match(r"From Here Town  -  ~1 min, not \d+ walking$", fs[3]) is not None, "a far Now step: Fly to X first, Done walks instead (%s)" % g.FLYSTEP)
    check(g.DONEHAND == "true,true,false,true", "Already done: the quest leaves the route, /sf undone brings it back (%s)" % g.DONEHAND)
    check(g.VOYAGE == "boat Auberdine>Menethil Harbor | nil | Take the boat to Menethil Harbor",
          "another continent: take the boat from the nearest dock (%s)" % g.VOYAGE)
    check(g.FLYCUT == "Near>Far 269 | nil | nil | From Near  -  ~4 min, not 12 walking",
          "a known flight beats a long walk, not a short one (%s)" % g.FLYCUT)
    check(g.FLY_TICK == "true", "Fly to Redridge checks itself off when you are in Redridge (%s)" % g.FLY_TICK)
    check(g.FLY == "true/false/true | 100 | true/false | true | true",
          "Fly to: done in the destination, arrow to the nearest flight master, Done button on steps without a quest (%s)" % g.FLY)
    check(g.CORPSE == "true / Your corpse / 1415 / 40 | Take: Bloodied Insignia",
          "dead: the arrow points at your corpse, then back at the step (%s)" % g.CORPSE)
    check(g.NOPOS == "Take: Bloodied Insignia / no map position for this step",
          "no place on the map: the arrow says so instead of hiding (%s)" % g.NOPOS)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--wow", default=DEFAULT_WOW)
    args = ap.parse_args()

    print("\n1) All addon files compile in Lua 5.1")
    lua = new_lua()
    compile_ = lua.eval("function(src, name) local f, e = loadstring(src, name); return f ~= nil, e end")
    for name in sorted(os.listdir(ADDON)):
        if name.endswith(".lua"):
            ok, err = compile_(read(os.path.join(ADDON, name)), "@" + name)
            check(ok, name + ("" if ok else ": " + str(err)))

    print("\n2) The TUG guide is read")
    lua = new_lua()
    load_addon_file(lua, "Parser.lua")
    load_addon_file(lua, "Sync.lua")
    files = tug_files(args.wow, "Alliance")
    check(len(files) > 30, "%d Alliance-filer hittade i TUG" % len(files))
    guides = capture_guides(lua, files)
    lua.execute(FAKE_GAME)
    n = len(guides)
    steps = sum(len(guides[i + 1].steps) for i in range(n))
    quests = lua.eval("function() local c=0 for _,g in ipairs(GUIDES) do for _,s in ipairs(g.steps) do c=c+#s.quests end end return c end")()
    check(n >= 35, "%d guides with level ranges" % n)
    check(steps > 2000, "%d steps, %d quest moments" % (steps, quests))
    kinds = lua.eval("function() local k={} for _,g in ipairs(GUIDES) do for _,s in ipairs(g.steps) do k[s.kind]=(k[s.kind] or 0)+1 end end local o={} for a,b in pairs(k) do o[#o+1]=a..'='..b end table.sort(o) return table.concat(o,', ') end")()
    print("        step kinds: " + kinds)
    nokind = lua.eval("function() for _,g in ipairs(GUIDES) do for _,s in ipairs(g.steps) do if not s.kind then return g.name..':'..s.index end end end end")()
    check(nokind is None, "every step has a kind")
    first = guides[1]
    check(first.minLevel == 1, "the first guide starts at level 1 (%s)" % first.name)
    dm = lua.eval("GuideNamed(GUIDES, 'Deadmines')")
    check(dm is not None and dm.minLevel == 20 and dm.maxLevel == 22, "Deadmines-delen har level 20-22")

    print("\n3) New human, level 1")
    r = run(lua, "{ level = 1, race = 'human', class = 'warrior' }")
    names = [r.guides[i + 1].name for i in range(len(r.guides))]
    check(any("Northshire" in x for x in names), "Northshire is included")
    check(not any("Shadowglen" in x or "Coldridge" in x or "Skyborne" in x for x in names), "other races' starting zones are left out")
    check(r.current is not None and "Northshire" in r.current.guide.name, "starts in Northshire: " + describe(lua, r))

    print("\n4) Your case: Deadmines done before the guide, level 21")
    lua.execute("""
      local done = QuestsUpTo(GUIDES, 20)
      for _, id in ipairs({166, 214, 167, 168, 2040, 373}) do done[id] = true end
      DM_DONE = done
    """)
    r = run(lua, "{ level = 21, race = 'human', class = 'warrior', completed = DM_DONE }")
    check(r.current is not None and "Deadmines" in r.current.guide.name, "hamnar i 20-22-delen: " + describe(lua, r))
    dm_steps = lua.eval("""function()
      local g = GuideNamed(GUIDES, 'Deadmines'); local out = {}
      for _, s in ipairs(g.steps) do
        for _, q in ipairs(s.quests) do
          if q.id == 166 or q.id == 214 or q.id == 2040 or q.id == 373 then out[#out+1] = s.status end
        end
      end
      return table.concat(out, ',') end""")()
    check(dm_steps and set(dm_steps.split(",")) == {"done"}, "all Deadmines steps count as done (%s)" % dm_steps)
    stuck = lua.eval("""function()
      local g = GuideNamed(GUIDES, 'Deadmines')
      for _, s in ipairs(g.steps) do if s.plain and s.plain:find('Look for a group') then return s.status end
        for _, n in ipairs(s.notes) do if n:find('Look for a group') then return s.status end end end
      return 'saknas' end""")()
    check(stuck == "done", "\"Look for a group for deadmines\" does not get stuck (%s)" % stuck)
    print("        done: %d of %d steps, skipped: %d" % (r.doneSteps, r.totalSteps, len(r.skipped)))
    names = [r.guides[i + 1].name for i in range(len(r.guides))]
    check(not any("Teldrassil" in x or "Skyborne" in x for x in names),
          "other races' starting zones are not pulled in just because they share quests with later parts")

    print("\n5) Level 22 with an old Darkshore quest still in the log")
    lua.execute("""
      local done = QuestsUpTo(GUIDES, 16)
      local g = GuideNamed(GUIDES, '18-20 Darkshore')
      local first
      for _, s in ipairs(g.steps) do for _, q in ipairs(s.quests) do if q.kind == 'QA' then first = first or q.id end end end
      OLD_Q = first
      LOG5 = { [first] = { title = 'Old', level = 18, complete = false, objectives = {} } }
      DONE5 = done
    """)
    r = run(lua, "{ level = 22, race = 'human', class = 'warrior', completed = DONE5, log = LOG5 }")
    old_q = lua.globals().OLD_Q
    behind_ids = [r.behind[i + 1].quest.id for i in range(len(r.behind))]
    check(old_q in behind_ids, "quest %d is under \"Still in log\"" % old_q)
    check(r.current is not None and "Darkshore" not in r.current.guide.name, "the now step is not in the old part: " + describe(lua, r))
    reasons = set(r.skipped[i + 1].reason for i in range(len(r.skipped)))
    check("you outgrew this part" in reasons, "old quests are skipped with a reason")

    print("\n6) The Later button")
    lua.execute("""
      GAME = MakeGame({ level = 21, race = 'human', class = 'warrior', completed = DM_DONE })
      local r = SF.Sync.Run(GUIDES, GAME, { later = {}, sticky = {} })
      FIRST = r.current
      LATER = {}
      for _, q in ipairs(FIRST.todoQuests) do LATER[q.id] = true end
      STORE = { later = LATER, sticky = {} }
    """)
    first_key = lua.globals().FIRST.key
    r = run(lua, "{ level = 21, race = 'human', class = 'warrior', completed = DM_DONE }")
    check(r.current is not None and r.current.key != first_key, "the next step takes over: " + describe(lua, r))
    later_id = list(lua.globals().LATER.keys())[0]
    still = lua.eval("function(id) for _,g in ipairs(RESULT.guides) do for _,s in ipairs(g.steps) do if s.status=='todo' then for _,q in ipairs(s.todoQuests or {}) do if q.id==id then return true end end end end end return false end")(later_id)
    check(not still, "the saved quest is no longer a to-do")
    lua.execute("STORE = nil")

    print("\n7) All quests in the guide done")
    lua.execute("ALL = QuestsUpTo(GUIDES, 60)")
    r = run(lua, "{ level = 60, race = 'human', class = 'warrior', completed = ALL }")
    check(r.current is None, "no steps left (%s)" % describe(lua, r))

    print("\n8) The route queue (Sync)")
    r = run(lua, "{ level = 22, race = 'human', class = 'warrior', completed = DONE5, log = LOG5 }")
    check(len(r.queue) > 0 and r.queue[1].key == r.current.key, "the queue starts with the now step (%d steps in the queue)" % len(r.queue))
    behind_names = [r.behindSteps[i + 1].guide.name for i in range(len(r.behindSteps))]
    check(len(behind_names) > 0 and all("Darkshore" in x for x in behind_names), "old quests are extra steps (%d)" % len(behind_names))
    in_queue = lua.eval("function() for _, s in ipairs(RESULT.queue) do if s.behind then return true end end return false end")()
    check(not in_queue, "the queue has no old steps")

    print("\n9) The route (Router) with made-up places")
    load_addon_file(lua, "Router.lua")
    load_addon_file(lua, "XP.lua")
    lua.execute(ROUTER_HELPERS)
    # a quest ready to hand in, far down TUG's list, with its NPC near the route: handed in on the way
    lua.execute("""
      math.randomseed(7)
      READY = { early = 0, kept = 0, follow = 0, reason = 0, n = 120 }
      for trial = 1, READY.n do
        local q = {}
        for k = 1, 34 do
          q[k] = S('s' .. k, k % 2 == 0 and 'turnin' or 'accept', { { k % 2 == 0 and 'QT' or 'QA', 100 + k } },
                   math.random(0, 2000), math.random(0, 2000))
        end
        -- the ready hand-in is TUG's 32nd step; its NPC is near one of the first steps
        local near = q[math.random(1, 20)].pt
        local R = S('ready', 'turnin', { { 'QT', 999 } }, near.wx + math.random(-80, 80), near.wy + math.random(-80, 80))
        table.insert(q, 32, R)
        -- a follow-up TUG takes early, after the ready quest is handed in
        local F = S('follow', 'accept', { { 'QA', 998 } }, near.wx, near.wy)
        F.quests[1].after = { 999 }
        table.insert(q, 3, F)
        local function pos(route, s) for k, t in ipairs(route) do if t == s then return k end end end
        local start = P(1000, 1000)
        local yes = SF.Router.Plan({ queue = q, start = start, point = function(s) return s.pt end, dist = Dist,
                                     ready = function(s) return s == R end })
        local no = SF.Router.Plan({ queue = q, start = start, point = function(s) return s.pt end, dist = Dist,
                                    ready = function() return false end })
        if pos(yes.route, R) <= 27 then READY.early = READY.early + 1 end
        if pos(no.route, R) > 27 then READY.kept = READY.kept + 1 end
        if pos(yes.route, R) < pos(yes.route, F) then READY.follow = READY.follow + 1 end
        if yes.info[R] and yes.info[R].reasons[1] == 'ready to hand in' then READY.reason = READY.reason + 1 end
      end
    """)
    rd = lua.globals().READY
    check(rd.early == rd.n and rd.kept == rd.n and rd.reason == rd.n,
          "a quest ready to hand in near the route is handed in on the way, not later in TUG's order (%d/%d; not ready: stays %d/%d)"
          % (rd.early, rd.n, rd.kept, rd.n))
    check(rd.follow == rd.n, "what it opens still comes after it (%d/%d)" % (rd.follow, rd.n))
    lua.execute("""
      -- TUG order: take q1 (0), take q2 (500), do q1 (480), turn in q1 (10), turn in q2 (505)
      A = S('A', 'accept', {{'QA', 1}}, 0, 0)
      B = S('B', 'accept', {{'QA', 2}}, 500, 0)
      C = S('C', 'do',     {{'QC', 1}}, 480, 0)
      D = S('D', 'turnin', {{'QT', 1}}, 10, 0)
      E = S('E', 'turnin', {{'QT', 2}}, 505, 0)
      P1 = Plan({A, B, C, D, E}, {}, P(0, 0))
    """)
    order = lua.eval("Keys(P1.route)").split(",")
    check(order.index("A") < order.index("C") < order.index("D"), "q1: take, do, turn in in the right order (%s)" % ",".join(order))
    check(order.index("B") < order.index("E"), "q2: take before turn-in")
    tug = lua.eval("Yards({A, B, C, D, E}, P(0, 0))")
    check(lua.globals().P1.yards <= tug, "the route is not longer than TUG's order (%d vs %d yd)" % (lua.globals().P1.yards, tug))
    check(lua.eval("P1.info[P1.route[1]].dist") == 0, "the first step is where you stand")

    lua.execute("""
      X1 = S('X1', 'accept', {{'QA', 11}}, 100, 0)
      X2 = S('X2', 'accept', {{'QA', 12}}, -110, 0)
      KEEP = Plan({X1, X2}, {}, P(0, 0), 'X2')
      Y1 = S('Y1', 'accept', {{'QA', 21}}, 50, 0)
      Y2 = S('Y2', 'accept', {{'QA', 22}}, 2000, 0)
      SWITCH = Plan({Y1, Y2}, {}, P(0, 0), 'Y2')
    """)
    check(lua.eval("KEEP.route[1].key") == "X2", "keeps the now step when a switch saves little (no flicker)")
    check(lua.eval("SWITCH.route[1].key") == "Y1" and lua.eval("SWITCH.switched") is True, "switches when you took another path")

    lua.execute("""
      N1 = S('N1', 'accept', {{'QA', 31}}, 0, 0)
      N2 = S('N2', 'turnin', {{'QT', 31}}, 100, 0)
      OLD_NEAR = S('OLD_NEAR', 'turnin', {{'QT', 99}}, 150, 0); OLD_NEAR.behind = true
      OLD_FAR = S('OLD_FAR', 'turnin', {{'QT', 98}}, 3000, 0); OLD_FAR.behind = true
      EXTRA = Plan({N1, N2}, {OLD_NEAR, OLD_FAR}, P(0, 0))
    """)
    order = lua.eval("Keys(EXTRA.route)").split(",")
    check("OLD_NEAR" in order and "OLD_FAR" not in order, "old quests on the way are included, far away ones are not (%s)" % ",".join(order))
    check(lua.eval("EXTRA.info[OLD_NEAR].reasons[1]") == "on the way", "the reason \"on the way\" is shown")

    lua.execute("""
      F1 = S('F1', 'accept', {{'QA', 41}}, 900, 0)
      FLY = S('FLY', 'fly', {}, nil, nil)
      F2 = S('F2', 'accept', {{'QA', 42}}, 0, 0)
      FLYP = Plan({F1, FLY, F2}, {}, P(0, 0))
    """)
    check(lua.eval("Keys(FLYP.route)") == "F1,FLY,F2", "a flight is never moved, and nothing jumps past it")
    # Zoram Strand (Ashenvale): statuette picked up; Talen is 410 yd back, the naga for the
    # heads are a bit closer but next to Ruuzel, which Talen only gives once the statuette is in
    lua.execute("""
      ZT1007 = S('T1007', 'turnin', {{'QT', 1007}}, 0, 0)
      ZA1009 = S('A1009', 'accept', {{'QA', 1009}}, 0, 0); ZA1009.quests[1].after = { 1007 }
      ZD1009 = S('D1009', 'do', {{'QC', 1009}}, 688, 425)
      ZD1008 = S('D1008', 'do', {{'QC', 1008}}, 688, 425); ZD1008.pt.radius = 120
      ZT1009 = S('T1009', 'turnin', {{'QT', 1009}}, 0, 0)
      ZT1008 = S('T1008', 'turnin', {{'QT', 1008}}, 3000, -2000)
      ZORAM = Plan({ZT1007, ZA1009, ZD1009, ZD1008, ZT1009, ZT1008}, {}, P(410, 34))
    """)
    z = lua.eval("Keys(ZORAM.route)")
    check(z.startswith("T1007,A1009"), "hand in first when the next quest sends you back to the same place (%s)" % z)
    lua.execute("""
      local ids, steps = SF.Router.Unlocks(ZORAM.route, ZT1007)
      local keys = {}
      for _, st in ipairs(ZORAM.route) do if steps[st] then keys[#keys + 1] = st.key end end
      UNLOCKS = table.concat(ids, ',') .. ' | ' .. table.concat(keys, ',')
      local none = SF.Router.Unlocks(ZORAM.route, ZD1008)
      UNLOCKS = UNLOCKS .. ' | ' .. #none
    """)
    check(lua.globals().UNLOCKS == "1009 | A1009,D1009,T1009 | 0",
          "handing in the statuette shows what it opens: Ruuzel's steps (%s)" % lua.globals().UNLOCKS)
    # in general: random places for two quests and a follow-up (take, do, hand in each), compared
    # with the best order there is (every order tried)
    lua.execute("""
      math.randomseed(7)
      local function perms(list, n, out, used, cur)
        if #cur == n then out[#out + 1] = { unpack(cur) } return end
        for i = 1, n do
          if not used[i] then used[i] = true; cur[#cur + 1] = list[i]; perms(list, n, out, used, cur); cur[#cur] = nil; used[i] = false end
        end
      end
      local function ok(order)
        local pos = {}
        for k, s in ipairs(order) do pos[s.key] = k end
        return pos.A1 < pos.D1 and pos.D1 < pos.T1 and pos.T1 < pos.A3 and pos.A3 < pos.D3 and pos.D3 < pos.T3
           and pos.A2 < pos.D2 and pos.D2 < pos.T2
      end
      -- (which orders are allowed is the same every time: listed once)
      local ORDERS = {}
      do
        local keys, all = {}, {}
        for i, k in ipairs({ 'A1', 'D1', 'T1', 'A2', 'D2', 'T2', 'A3', 'D3', 'T3' }) do keys[i] = { key = k, i = i } end
        perms(keys, #keys, all, {}, {})
        for _, o in ipairs(all) do if ok(o) then ORDERS[#ORDERS + 1] = o end end
      end
      WORST, WORSE_THAN_TUG, SUMR = 1, 0, 0
      for run = 1, 150 do
        local function r() return math.random(0, 1500) end
        local st = {
          S('A1', 'accept', {{'QA', 1}}, r(), r()), S('D1', 'do', {{'QC', 1}}, r(), r()), S('T1', 'turnin', {{'QT', 1}}, r(), r()),
          S('A2', 'accept', {{'QA', 2}}, r(), r()), S('D2', 'do', {{'QC', 2}}, r(), r()), S('T2', 'turnin', {{'QT', 2}}, r(), r()),
          S('A3', 'accept', {{'QA', 3}}, r(), r()), S('D3', 'do', {{'QC', 3}}, r(), r()), S('T3', 'turnin', {{'QT', 3}}, r(), r()) }
        st[7].quests[1].after = { 1 }
        local start = P(r(), r())
        local plan = Plan(st, {}, start)
        local got = Yards(plan.route, start)
        local best = math.huge
        for _, order in ipairs(ORDERS) do
          local o = {}
          for k, x in ipairs(order) do o[k] = st[x.i] end
          best = math.min(best, Yards(o, start))
        end
        WORST = math.max(WORST, got / best); SUMR = SUMR + got / best
        if got > Yards(st, start) + 1 then WORSE_THAN_TUG = WORSE_THAN_TUG + 1 end
      end
      -- a full window of 25 steps (12 quests) plans fast enough to redo every second
      local big = {}
      for q = 1, 12 do
        big[#big + 1] = S('BA' .. q, 'accept', {{'QA', 100 + q}}, math.random(0, 3000), math.random(0, 3000))
        big[#big + 1] = S('BT' .. q, 'turnin', {{'QT', 100 + q}}, math.random(0, 3000), math.random(0, 3000))
      end
      local t0 = os.clock()
      for _ = 1, 5 do Plan(big, {}, P(0, 0)) end
      BIG_MS = (os.clock() - t0) * 1000 / 5
    """)
    worst, avg = lua.globals().WORST, lua.globals().SUMR / 150
    print("        random routes: average %.1f%% over the best, worst %.1f%%; 24 steps plan in %.0f ms" % ((avg - 1) * 100, (worst - 1) * 100, lua.globals().BIG_MS))
    check(worst <= 1.15 and avg <= 1.02 and lua.globals().WORSE_THAN_TUG == 0,
          "150 random routes: never longer than TUG's order, close to the best order there is (avg %.1f%%, worst %.1f%%, longer than TUG: %d)"
          % ((avg - 1) * 100, (worst - 1) * 100, lua.globals().WORSE_THAN_TUG))
    check(lua.globals().BIG_MS < 60, "a full window plans fast (%.0f ms)" % lua.globals().BIG_MS)
    # the now step holds still: walk towards it in 40 yd steps (a re-plan each time, like in
    # game), with every "do" area's point jumping up to 80 yd per re-plan (nearest spawn moves);
    # and TUG's order counts: compare with the order that only counts yards
    lua.execute("""
      math.randomseed(11)
      local R = SF.Router
      local function inv(route)
        local n = 0
        for k = 1, #route do for m = k + 1, #route do
          if route[m].tug < route[k].tug then n = n + 1 end
        end end
        return n
      end
      JUMPS, WALKS, AT_JUMPS, INV_TUG, INV_YARDS, YARDS_TUG, YARDS_ONLY = 0, 0, 0, 0, 0, 0, 0
      for run = 1, 150 do
        local function r() return math.random(0, 1500) end
        local st = {}
        for q = 1, 4 do
          st[#st + 1] = S('A' .. q, 'accept', {{'QA', q}}, r(), r())
          st[#st + 1] = S('D' .. q, 'do', {{'QC', q}}, r(), r()); st[#st].pt.radius = 80
          st[#st + 1] = S('T' .. q, 'turnin', {{'QT', q}}, r(), r())
        end
        for k, x in ipairs(st) do x.tug = k; x.home = { wx = x.pt.wx, wy = x.pt.wy } end
        local function jiggle()
          for _, x in ipairs(st) do
            if x.kind == 'do' then
              x.pt = P(x.home.wx + math.random(-80, 80), x.home.wy + math.random(-80, 80)); x.pt.radius = 80
            end
          end
        end
        local me = P(r(), r())
        local plan = Plan(st, {}, me)
        -- TUG's order vs only yards, on the same places
        local keep = R.TUG_YARDS
        R.TUG_YARDS = 0
        local only = Plan(st, {}, me)
        R.TUG_YARDS = keep
        INV_TUG, INV_YARDS = INV_TUG + inv(plan.route), INV_YARDS + inv(only.route)
        YARDS_TUG, YARDS_ONLY = YARDS_TUG + Yards(plan.route, me), YARDS_ONLY + Yards(only.route, me)
        -- walk to the now step
        local now = plan.route[1]
        local target = now.pt
        for _ = 1, 60 do
          local dx, dy = target.wx - me.wx, target.wy - me.wy
          local d = math.sqrt(dx * dx + dy * dy)
          if d <= (target.radius or 0) + 5 then break end
          local stepLen = math.min(40, d)
          me = P(me.wx + dx / d * stepLen, me.wy + dy / d * stepLen)
          jiggle()
          local p2 = Plan(st, {}, me, now.key, plan.keys)
          plan = p2
          WALKS = WALKS + 1
          if p2.route[1] ~= now then JUMPS = JUMPS + 1 break end
        end
        -- at it: a much better start appears right next to you, the now step still stays
        local lure = S('L', 'accept', {{'QA', 99}}, me.wx + 30, me.wy)
        lure.tug = 0
        local all = { lure }
        for _, x in ipairs(st) do all[#all + 1] = x end
        local p3 = Plan(all, {}, P(now.pt.wx, now.pt.wy), now.key)
        if p3.route[1] ~= now then AT_JUMPS = AT_JUMPS + 1 end
      end
    """)
    g = lua.globals()
    print("        walking to the now step: %d re-plans, %d jumps; out of TUG's order: %.1f pairs per route (only yards: %.1f), %+.1f%% yards"
          % (g.WALKS, g.JUMPS, g.INV_TUG / 150, g.INV_YARDS / 150, (g.YARDS_TUG / g.YARDS_ONLY - 1) * 100))
    check(g.JUMPS == 0, "walking towards the now step, it never changes (%d re-plans, area points moving)" % g.WALKS)
    check(g.AT_JUMPS == 0, "at the now step, it stays even when something closer turns up (%d of 150 jumped)" % g.AT_JUMPS)
    check(g.INV_TUG < g.INV_YARDS * 0.6 and g.YARDS_TUG <= g.YARDS_ONLY * 1.1,
          "the route keeps closer to TUG's order (%.1f vs %.1f pairs out of order) for at most 10%% more running (%+.1f%%)"
          % (g.INV_TUG / 150, g.INV_YARDS / 150, (g.YARDS_TUG / g.YARDS_ONLY - 1) * 100))
    check(lua.eval("Keys(Plan({A, B}, {}, nil).route)") == "A,B", "without a position (e.g. in an instance) TUG's order applies")

    print("\n10) The route on real guide steps")
    lua.execute("""
      GAME = MakeGame({ level = 21, race = 'human', class = 'warrior', completed = DM_DONE })
      local r = SF.Sync.Run(GUIDES, GAME, { later = {}, sticky = {} })
      local function fake(s)
        local qs = (s.todoQuests and #s.todoQuests > 0) and s.todoQuests or s.quests
        if not qs[1] then return nil end
        local id = qs[1].id
        return { wx = (id * 37) % 1500, wy = (id * 91) % 1500, inst = 0, radius = 0 }
      end
      local t0 = os.clock()
      REAL = SF.Router.Plan({ queue = r.queue, extras = r.behindSteps, start = P(700, 700),
                              point = function(s) return fake(s) end, dist = Dist })
      REAL_MS = (os.clock() - t0) * 1000
      REAL_OK = true
      local seen = {}
      for _, s in ipairs(REAL.route) do
        for _, q in ipairs((s.todoQuests and #s.todoQuests > 0) and s.todoQuests or s.quests) do
          local rank = ({QA = 1, QC = 2, QT = 3})[q.kind]
          if seen[q.id] and seen[q.id] > rank then REAL_OK = false end
          seen[q.id] = math.max(seen[q.id] or 0, rank)
        end
      end
      REAL_N = #REAL.route; QUEUE_N = #r.queue
    """)
    g = lua.globals()
    check(g.REAL_N >= g.QUEUE_N, "all %d steps are still in the route" % g.QUEUE_N)
    check(g.REAL_OK, "no quest is turned in before it is taken or done")
    check(g.REAL_MS < 150, "planning is fast (%.0f ms)" % g.REAL_MS)

    print("\n11) XP")
    X = lua.eval("SF.XP")
    check(X.BaseQuestXP(10) == 1010, "quest level 10 ger ~1010 XP (%s)" % X.BaseQuestXP(10))
    check(X.LowLevelFactor(10, 16) == 0.8 and X.LowLevelFactor(10, 15) == 1, "low quest gives less XP")
    check(X.MobXP(10, 10) == 95, "mob at your level: 95 XP at level 10 (%s)" % X.MobXP(10, 10))
    check(X.MobXP(12, 10) == 104, "higher mob gives more (%s)" % X.MobXP(12, 10))
    check(X.MobXP(1, 10) == 0, "gray mob gives nothing")
    lua.execute("""
      GAME = MakeGame({ level = 21, race = 'human', class = 'warrior', levels = { [501] = 20 } })
      GAME.LogXP = function(id) if id == 502 then return 1234 end end
      GAME.Questie = function() return nil end
      AH = SF.XP.Ahead({ level = 22, xp = 0, xpMax = 1 }, { minLevel = 20, maxLevel = 22, steps = {1,2,3,4} }, 1)
      TURNIN = { kind = 'turnin', todoQuests = { { kind = 'QT', id = 501 }, { kind = 'QT', id = 502 } } }
      SXP, SEXACT = SF.XP.StepXP(TURNIN, GAME.Player(), GAME)
    """)
    check(abs(g.AH - 2) < 0.01, "2 levels ahead of TUG at the start of the 20-22 part")
    check(g.SXP == 1234 + X.BaseQuestXP(20) and g.SEXACT is False, "turn-in: exact XP from the log + estimate (%d)" % g.SXP)

    print("\n13) Pace and slow quests (Speed)")
    load_addon_file(lua, "Speed.lua")
    load_addon_file(lua, "Grind.lua")
    lua.execute("""
      SG = MakeGame({ level = 20, race = 'human', class = 'warrior' })
      CHAIN = { [3] = 8, [6] = 9 }
      SG.Questie = function(id, field)
        if field == 'objectives' then return { { { 1, 'x' } } } end
        if field == 'nextQuestInChain' then return CHAIN[id] end
      end
      SG.QuestLevel = function() return 20 end
      SG.QuestIsElite = function(id) return id == 7 end
      DET = { [1] = 100, [2] = 150, [3] = 120, [4] = 80, [5] = 6000, [6] = 3000, [9] = 3000, [7] = 100 }
      local function opts(size)
        return { candidates = {1, 2, 3, 4, 5, 6, 7}, Game = SG, player = SG.Player(), pace = {},
                 speed = 7, detour = function(id) return DET[id] end, inGuide = { [8] = true, [9] = true },
                 ahead = 0, groupSize = size, decided = {} }
      end
      SOLO = SF.Speed.Evaluate(opts(1))
      GROUP = SF.Speed.Evaluate(opts(2))
      PACE = {}
      SF.Speed.Learn(PACE, 100, 5)
      SF.Speed.Learn(PACE, 500, 1)   -- afk: ignored
    """)
    solo = lua.eval("SOLO")
    check(isinstance(solo[5], str) and solo[5].startswith("slow"), "quest with a long detour is skipped: \"%s\"" % solo[5])
    check(solo[1] is False and solo[2] is False and solo[4] is False, "normal quests are kept")
    check(isinstance(solo[6], str) and "whole chain" in solo[6] and solo[9] == "chain is skipped",
          "the whole chain is valued and skipped together (%s / %s)" % (solo[6], solo[9]))
    check(solo[3] is False, "short quest with a good follow-up is kept")
    check(solo[7] == "elite: do in a group" and lua.eval("GROUP[7]") != "elite: do in a group" and lua.eval("GROUP[7]") is False,
          "elite is skipped solo but not in a group")
    check(abs(lua.eval("PACE.unit") - 14.9) < 0.01 and lua.eval("PACE.samples") == 1, "pace is learned (%.1f s per kill), afk does not count" % lua.eval("PACE.unit"))
    check(lua.eval("SF.Speed.Share(1)") > lua.eval("SF.Speed.Share(0)") > lua.eval("SF.Speed.Share(-1)"), "ahead of TUG = pickier, behind TUG = kinder")

    print("\n14) Grind and group XP")
    check(lua.eval("SF.Grind.Kills(1000, 100, 0)") == 10 and lua.eval("SF.Grind.Kills(1000, 100, 600)") == 5
          and lua.eval("SF.Grind.Kills(1000, 100, 200)") == 8, "rested XP counts in the number of kills")
    check(abs(lua.eval("SF.XP.GroupShare(3)") - 1.166 / 3) < 1e-6, "mob XP is split in a group (with group bonus)")
    check(lua.eval("SF.XP.XPTo({ level = 21, xp = 3000, xpMax = 10000 }, 22)") == 7000, "XP left to next level")
    check(lua.eval("SF.XP.XPTo({ level = 21, xp = 3000, xpMax = 10000 }, 21.5)") == 2000, "XP left to half the level (21.5)")

    load_addon_file(lua, "Group.lua")
    lua.execute("""
      local GP = SF.Group
      GP.members = { Kalle = {}, Mirelle = {} }
      local s1, s2, s3 = {}, {}, {}
      V = { names = { 'Rasmus', 'Kalle', 'Mirelle' },
            needers = { [s1] = { 'Rasmus', 'Kalle', 'Mirelle' }, [s2] = { 'Rasmus' }, [s3] = { 'Kalle' } } }
      PEN = { GP.Penalty(s1, V), GP.Penalty(s2, V), GP.Penalty(s3, V),
              GP.Penalty(s1, V, 'Kalle'), GP.Penalty(s2, V, 'Kalle'), GP.Penalty(s3, V, 'Kalle') }
      BEHIND, GAP = GP.Behind({ Rasmus = 22.5, Kalle = 20.4, Mirelle = 22.0 })
      NOBODY = GP.Behind({ Rasmus = 22.5, Kalle = 21.4 })
      GP.members = {}
    """)
    pen = list(lua.globals().PEN.values())
    check(pen[0] < pen[1] and pen[0] < pen[2], "steps everyone needs come before steps only one needs")
    check(pen[5] == pen[3] < pen[4], "catch-up: everything Kalle needs first (shared or not), the rest last")
    check(lua.globals().BEHIND == "Kalle" and abs(lua.globals().GAP - 2.1) < 0.01 and lua.globals().NOBODY is None,
          "whoever is 1.5+ levels behind is found (Kalle, 2.1), otherwise nobody")

    smoke_test(files)
    group_test(files)
    group_theirs_test(files)
    group_self_done_test(files)
    group_pick_test(files)
    group_zone_test(files)
    split_group_test(files)
    prereq_test(files)
    group_prereq_test(files)
    qol_pure_test()
    qol_game_test(files)
    options_test(files)
    chores_pure_test()
    chores_game_test(files)
    partners_test(files)
    restedxp_test(files)
    insights_test(files)
    addons_more_test(files)
    suggestions_test(files)
    quest_search_test(files)
    later_ask_test(files)
    log_full_test()
    route_end_test(files)
    unfinished_handin_test()
    leftover_test()
    questie_flip_test(files)
    zone_mode_test(files)
    zone_near_test(files)
    objective_place_test(files)
    dungeon_quest_test(files)
    story_test(files)
    part_question_test(files)
    setup_test(files)
    guidelime_questie_test(files)
    reward_weights_test(files)
    attune_test(files)
    social_group_test(files)
    playthrough_quick(args.wow)

    print("\n" + ("ALL TESTS OK" if not failures else "%d TEST(S) FAILED" % len(failures)))
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
