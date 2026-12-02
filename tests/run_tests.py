"""
Offline tests for Stigfinnaren - no WoW needed.

Runs the addon's own Lua (Parser.lua, Sync.lua) in Lua 5.1 (same as WoW) against
the real TUG guide files from your WoW folder, with a fake "game" for each scenario.

    python tests/run_tests.py
    python tests/run_tests.py --wow "D:/World of Warcraft"
"""
import argparse
import os
import re
import sys

from lupa import lua51

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ADDON = os.path.join(ROOT, "!Stigfinnaren")
DEFAULT_WOW = r"C:\Program Files (x86)\World of Warcraft"

failures = []


def check(cond, msg):
    print(("  ok    " if cond else "  FEL   ") + msg)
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
function Plan(queue, extras, start, prev)
  return SF.Router.Plan({ queue = queue, extras = extras, start = start, prevFirst = prev,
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
    print("\n12) Hela addonen på ett låtsas-WoW (inloggning, fönster, rutt, pil, /sf)")
    files = toc_files()
    check(all(os.path.exists(os.path.join(ADDON, f)) for f in files), "alla %d filer i .toc finns" % len(files))
    lua = make_player(tug)
    g = lua.globals()
    check(len(g.ADDON_NS.raw) > 30, "TUG-texterna fångas när TUG registrerar dem (%d)" % len(g.ADDON_NS.raw))

    lua.execute(LEVEL21 + """
      -- a quest in the log with a kill objective
      QUESTLOG = { { title = 'Underbelly Blues', level = 21, id = 40001, xp = 1650,
                     objectives = { { 'Blackrock Grunt slain: 3/10', 'monster', false } } } }
      SF.Refresh()
      RunTimers()
    """)
    errors = [m for m in g.PRINTED.values() if "Fel i" in m]
    check(not errors, "inga fel i chatten" + ("" if not errors else ": " + errors[0]))
    ui = g.ADDON_NS.UI
    check(len(g.ADDON_NS.guides) > 30, "guiderna tolkas vid inloggning (%d)" % len(g.ADDON_NS.guides))
    check(ui.frame is not None and ui.frame._shown, "fönstret visas")
    title = ui.card.title._text
    check(title not in ("", None, "Allt klart!"), "nu-kortet har ett steg: " + str(title))
    rows = sum(1 for r in ui.rows.values() if r._shown)
    check(rows > 0, "\"Sen\" visar %d steg" % rows)
    check(ui.frame._h > 150, "fönstret får en höjd (%d px)" % ui.frame._h)
    check(any("Synkat med din karaktär" in m for m in g.PRINTED.values()), "en sammanfattning i chatten vid inloggning")
    check(g.GuidelimeDataChar.mainFrameShowing is False, "Guidelimes eget fönster döljs")

    lua.execute("""
      ARROW = SF.Map.arrow
      HAS_TARGET = SF.Map.target ~= nil
      if HAS_TARGET then SF.Map.UpdateArrow() end
      RunTickers(4)
      SUGG = SF.UI.suggCards[1]
    """)
    check(g.HAS_TARGET and g.ARROW._shown and g.ARROW.tex._rot is not False,
          "pilen pekar mot nu-steget (%s, %s)" % (g.ARROW.name._text, g.ARROW.dist._text))
    check(g.PINS.mini > 0 and g.PINS.world > 0, "prickar på minikartan (%d) och världskartan (%d)" % (g.PINS.mini, g.PINS.world))
    check(g.PINS.dots > 3, "streckad väg på minikartan (%d prickar)" % g.PINS.dots)
    check(lua.eval("SF.UI.mainProj ~= nil and SF.UI.mainProj._shown"), "randig rutt-XP på spelets egen XP-bar")
    chip_n = lua.eval("(function() local n = 0 for _, c in ipairs(SF.UI.card.chipPool) do if c._shown then n = n + 1 end end return n end)()")
    check(chip_n >= 2, "nu-kortet har %d chips som piller" % chip_n)
    chips = "   ".join(c.text._text for c in ui.card.chipPool.values() if c._shown)
    print("        nu-kortet: " + re.sub(r"\|c\w{8}|\|r", "", chips))
    check(" yd bort" in chips or "på plats" in chips, "nu-kortet visar avståndet")
    check("XP" in chips, "nu-kortet visar XP")
    check(ui.stats[1].value._text not in ("", "-"), "XP / timme har en uppskattning från rutten (%s)" % ui.stats[1].value._text)
    check(g.SUGG._shown and "Warrior Training" in g.SUGG.title._text, "klassquest föreslås: " + str(g.SUGG.title._text))
    lua.execute("SF.UI.onDismiss(SUGG.id)")
    check(not g.SUGG._shown, "Senare på klassquesten döljer den")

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
      -- Senare on the current step, then bring it back
      local cur = SF.result.current
      LATER_KEY = cur and cur.key
      if cur then SF.UI.onLater(cur) end
      RunTimers()
      AFTER_LATER = SF.result.current and SF.result.current.key
      for id in pairs(StigfinnarenChar.later) do SF.UI.onBringBack(id) end
      RunTimers()
      for _, cmd in ipairs({'', '', 'rad', 'rad', 'pil', 'pil', 'karta', 'karta', 'reset', 'guidelime', 'guidelime', 'klass', 'hjälp'}) do
        SlashCmdList.STIGFINNAREN(cmd)
      end
      RunTimers()
    """)
    errors = [m for m in g.PRINTED.values() if "Fel i" in m]
    check(not errors, "flytta, få XP, levla, en-rad-läge, lådor, Senare och alla /sf-kommandon utan fel" + ("" if not errors else ": " + errors[0]))
    check(g.COMPACT_TEXT not in ("", None), "en-rad-läget visar steget: " + str(g.COMPACT_TEXT))
    check(g.LATER_KEY is None or g.AFTER_LATER != g.LATER_KEY, "Senare byter nu-steg direkt")
    check(ui.frame._shown, "fönstret visas igen efter /sf två gånger")

    lua.execute("""
      PLAYER.x = 0.42; PLAYER.y = 0.65
      local start = { wx = 2420, wy = 650, inst = 0, radius = 0 }
      GBEST = SF.Grind.Best({ player = SF.Game.Player(), start = start, Game = SF.Game, need = 5000,
                              spawns = function(id) return SF.Locate.Spawns(id, SF.Game) end, speed = 7, groupSize = 1 })
      XPSTEP = { kind = 'xp', xp = 22, grind = GBEST, quests = {} }
      GLABEL = SF.Sync.Label(XPSTEP, SF.Game)
      HEARTH_CD = 600
      HLABEL = SF.Sync.Label({ kind = 'hearth', quests = {} }, SF.Game)
    """)
    best = g.GBEST
    check(lua.eval("SF.Grind.byLevel ~= nil"), "mobs indexeras per level i bakgrunden")
    check(best is not None and best.name == "Blackrock Grunt",
          "bästa grindplatsen: %s (inte för låg, inte elite, inte vänlig)" % (best and best.name))
    if best is not None:
        print("        %s: ~%d kills, %d XP st, ca %d min" % (best.name, best.kills, best.perKill, -(-best.secs // 60)))
    check(g.GLABEL.startswith("Grinda: Blackrock Grunt"), "grind-steget säger var: " + g.GLABEL)
    check("redo om 10 min" in g.HLABEL, "hearth på cooldown visas: " + g.HLABEL)


def pump(players):
    """Deliver addon messages between fake clients, like the party channel does."""
    for _ in range(20):
        moved = False
        for name, lua in players.items():
            out = list(lua.globals().OUTBOX.values())
            lua.execute("OUTBOX = {}")
            for msg in out:
                moved = True
                for other, olua in players.items():
                    if other != name:
                        olua.eval("function(p, t, s) FireEvent('CHAT_MSG_ADDON', p, t, 'PARTY', s) end")(msg.prefix, msg.text, name + "-Realm")
        for lua in players.values():
            lua.execute("RunTimers()")
        if not moved:
            return


def group_test(tug):
    print("\n15) Grupp: två spelare med Stigfinnaren (Rasmus leder, Kalle)")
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
        errors = [m for m in lua.globals().PRINTED.values() if "Fel i" in m]
        check(not errors, name + ": inga fel" + ("" if not errors else ": " + errors[0]))
    rk = ras.eval("SF.Group.members.Kalle")
    check(rk is not None and rk.level == 21 and len(rk.todoList) > 0, "Rasmus ser Kalle (level, steg kvar: %d)" % (len(rk.todoList) if rk else 0))
    check(kal.eval("SF.Group.members.Rasmus") is not None, "Kalle ser Rasmus")
    check(kal.eval("SF.Group.plan and SF.Group.plan.from") == "Rasmus", "Rasmus (ledaren) räknar ut rutten och skickar den")
    rc, kc = ras.eval("SF.result.current.key"), kal.eval("SF.result.current.key")
    check(rc == kc, "båda har samma nu-steg (%s)" % rc)
    check(ras.eval("SF.UI.statusText") == "du leder rutten" and kal.eval("SF.UI.statusText") == "följer gruppen",
          "statusraden: \"%s\" / \"%s\"" % (ras.eval("SF.UI.statusText"), kal.eval("SF.UI.statusText")))
    check(ras.eval("SF.UI.secGroup._shown") and "Kalle" in ras.eval("SF.UI.memberRows[1].left._text"),
          "grupprad i fönstret: " + re.sub(r"\|c\w{8}|\|r", "", ras.eval("SF.UI.memberRows[1].left._text") or ""))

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
          "\"Dela med Kalle\" på en quest bara Rasmus har")
    check(list(ras.globals().SHARED.values()) == [share_q], "klick delar questen i spelet")
    check(wa is not None and list(wa.wait.values()) == ["Kalle 3/10"], "\"Vänta på Kalle 3/10\" vid inlämningen")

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
    check(ras.eval(rcard + "._shown and " + rcard + ".yes._shown") and "Kalle ligger 2" in ras.eval(rcard + ".title._text"),
          "Rasmus får frågan: \"%s\" [Ja] [Nej]" % ras.eval(rcard + ".title._text"))
    check(kal.eval(kcard + "._shown") and kal.eval(kcard + ".title._text").startswith("Du ligger"),
          "Kalle får frågan: \"%s\"" % kal.eval(kcard + ".title._text"))
    check(ras.eval("SF.Group.CatchingUp('Kalle')") is False, "inget händer innan någon svarat")

    ras.execute("SF.UI.onAnswer('catchup', true); RunTimers()")
    pump(players)
    for lua in players.values():
        lua.execute("SF.Replan(); RunTimers()")
    pump(players)
    for lua in players.values():
        lua.execute("SF.Replan(); RunTimers()")
    check(kal.eval("SF.Group.CatchingUp('Kalle')") is True, "svaret når Kalle")
    check(not ras.eval(rcard + "._shown or false") or not ras.eval(rcard + ".yes._shown"), "frågan försvinner när den är besvarad")
    check(ras.eval("SF.UI.statusText") == "hjälper Kalle ikapp" and kal.eval("SF.UI.statusText") == "hjälper dig ikapp",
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
    check("R" not in first, "de första stegen är sådana Kalle behöver (%s)" % first)
    check(kal.eval("SF.result.current.key") == ras.eval("SF.result.current.key"), "fortfarande samma nu-steg för båda")
    ras.execute("SlashCmdList.STIGFINNAREN('ikapp'); RunTimers()")
    check(ras.eval("SF.Group.CatchingUp('Kalle')") is False, "/sf ikapp ändrar svaret")

    # Senare comes back in a group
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
    check(ras.globals().IN_GROUP and not ras.globals().SOLO, "Senare-quests kommer tillbaka i grupp, försvinner solo igen")
    check(ras.eval("SF.Group.Active()") is False and ras.eval("SF.UI.statusText") in ("följer dig", "ny väg")
          and not ras.eval("SF.UI.secGroup._shown"), "lämnar gruppen: tillbaka till egen rutt")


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


def prereq_test(tug):
    print("\n16) Förkrav (värda omvägen?), level-krav, bara TUG, start mitt i en zon")
    lua = make_player(tug)
    g = lua.globals()
    lua.execute(LEVEL21 + "SF.Refresh(); RunTimers()" + PICK_ACCEPTS + FIND_Q)
    acc = list(g.ACC.values())
    check(len(acc) >= 6, "sex quests att leka med (%d)" % len(acc))
    a, b, c, d, e, f = acc[:6]

    # B needs A: fine, A is on the way -> B is taken after A is handed in
    lua.execute("QFIELDS[%d] = { preQuestSingle = { %d } }; RESYNC()" % (b, a))
    qb = lua.eval("(FINDQ(%d, 'QA'))" % b)
    check(qb.state == "todo" and qb.after is not None and qb.after[1] == a,
          "en uppföljare tas efter förquesten lämnats in (after = %s)" % (qb.after and list(qb.after.values())))
    ok = lua.eval("""(function()
      local _, sb = FINDQ(%d, 'QA')
      local _, sa = FINDQ(%d, 'QT')
      sa.todoQuests = sa.todoQuests or sa.quests
      local P = SF.Router.Plan({ queue = { sb, sa }, start = { wx = 0, wy = 0, inst = 0 },
        point = function(s) return { wx = (s == sb) and 1 or 50, wy = 0, inst = 0 } end,
        dist = function(p, q) return math.abs(p.wx - q.wx) end })
      return P.route[1] == sa
    end)()""" % (b, a))
    check(ok, "rutten lämnar in förquesten först även om uppföljaren ligger närmare")

    # C needs a quest that is nowhere: can't be taken, and its later steps go too
    lua.execute("QFIELDS[%d] = { preQuestSingle = { 99999 } }; RESYNC()" % c)
    qc = lua.eval("(FINDQ(%d, 'QA'))" % c)
    qct = lua.eval("(FINDQ(%d, 'QT'))" % c)
    check(qc.state == "skip" and qc.reason.startswith("kräver först"), "omöjlig quest hoppas över: \"%s\"" % qc.reason)
    check(qct is None or qct.state == "skip", "...och inlämningen av den också")

    # E needs D, and D is gray: D is done anyway because it opens E
    lua.execute("QFIELDS[%d] = { questLevel = 5 }; QFIELDS[%d] = { preQuestSingle = { %d } }; RESYNC()" % (d, e, d))
    qd = lua.eval("(FINDQ(%d, 'QA'))" % d)
    qe = lua.eval("(FINDQ(%d, 'QA'))" % e)
    check(qd.state == "todo" and qd.unlocks, "grå förquest görs ändå: \"låser upp %s\"" % qd.unlocks)
    check(qe.state == "todo", "...så att uppföljaren går att ta")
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
    check(trade[0] is False, "förquesten nära: värd att göra (den räknas med XP:n den låser upp)")
    check(isinstance(trade[1], str) and trade[1].startswith("inte värd att gå tillbaka"), "förquesten långt bort: \"%s\"" % trade[1])
    lua.execute("SF.Sync.Run(SF.guides, SF.Game, { later = {}, sticky = {}, avoid = { [%d] = 'x' } })" % d)
    qe = lua.eval("(FINDQ(%d, 'QA'))" % e)
    check(qe.state == "skip" and "inte är värd omvägen" in qe.reason, "...då hoppas uppföljaren över: \"%s\"" % qe.reason)
    lua.execute("QFIELDS[%d] = { questLevel = 5 }; QFIELDS[%d] = nil; RESYNC()" % (d, e))
    check(lua.eval("(FINDQ(%d, 'QA'))" % d).state == "skip", "utan uppföljare hoppas den grå questen över som vanligt")

    # F needs level 24
    lua.execute("QFIELDS[%d] = { requiredLevel = 24 }; RESYNC()" % f)
    qf = lua.eval("(FINDQ(%d, 'QA'))" % f)
    check(qf.state == "todo" and qf.minLevel == 24, "quest som kräver level 24 väntar (minLevel %s)" % qf.minLevel)
    check(lua.eval("SF.result.current.todoQuests[1].id") != f or lua.eval("SF.result.current.kind") != "accept",
          "...och blir inte nu-steget")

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
    check(g.OFF == 0, "quests utanför TUG blir inga steg (bara TUG räknas)")
    errors = [m for m in g.PRINTED.values() if "Fel i" in m]
    check(not errors, "inga fel" + ("" if not errors else ": " + errors[0]))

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
      QUESTLOG = { { title = 'Kvar sen förut', level = 27, id = 40778, objectives = {} , complete = true } }
      SF.Game.LoadCompleted(); SF.Refresh(); RunTimers()
      CUR = SF.result.current
    """)
    errors = [m for m in g.PRINTED.values() if "Fel i" in m]
    check(not errors, "level 30 mitt i en zon: inga fel" + ("" if not errors else ": " + errors[0]))
    cur = g.CUR
    check(cur is not None and 27 <= (cur.guide.minLevel or 0) <= 30 and cur.kind != "xp",
          "level 30: nu-steget är i rätt del (%s: %s)" % (cur.guide.name if cur else "-", lua.eval("SF.Sync.Label(CUR, SF.Game)") if cur else "-"))
    check(g.ADDON_NS.UI.frame._shown, "fönstret visas")


def group_prereq_test(tug):
    print("\n17) Grupp: förquests, dela quests, ikapp i quests och XP för den som hjälper")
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
        errors = [m for m in lua.globals().PRINTED.values() if "Fel i" in m]
        check(not errors, name + ": inga fel" + ("" if not errors else ": " + errors[0]))
    check(ras.eval("(FINDQ(%d, 'QA'))" % b).state == "skip" and kal.eval("(FINDQ(%d, 'QA'))" % b).state == "todo",
          "Kalles förquest låser upp en quest för honom, inte för Rasmus")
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
    check(who == "Kalle" and blocked.startswith("kräver först"), "Rasmus ser \"för Kalle\" och varför: \"du: %s\"" % blocked)
    check(set(lneed.split(",")) == {"Rasmus", "Kalle"} and getfrom == "Kalle",
          "Kalle har en gammal TUG-quest Rasmus kan ta: \"be Kalle dela den\"")
    check(helper > 0, "Rasmus får XP för kills på Kalles quest (~%d XP för 6 kills)" % helper)
    share = kal.eval("""(function()
      %s
      local _, st = FINDQ(WQ, 'QC')
      local a = SF.Group.Annotate(st, V, 'Kalle', SF.Game)
      return a.share and table.concat(a.share.names, ',') or ''
    end)()""" % (view % "Kalle"))
    check(share == "Rasmus", "Kalle får \"Dela med Rasmus (klicka)\"")

    # same level, but Rasmus did a bunch of quests Kalle still has
    ras.execute("for i = 2, #ACC do COMPLETED[ACC[i]] = true end; SF.Game.LoadCompleted(); RESYNC()")
    settle(2)
    rt = ras.eval("SF.UI.suggCards[1]._shown and SF.UI.suggCards[1].title._text or ''")
    kt = kal.eval("SF.UI.suggCards[1]._shown and SF.UI.suggCards[1].title._text or ''")
    check("Kalle har" in rt and "quests" in rt, "samma level men efter i quests, Rasmus får frågan: \"%s\"" % rt)
    check(kt.startswith("Du har"), "Kalle får frågan: \"%s\"" % kt)
    ras.execute("SF.UI.onAnswer('catchup', true); RunTimers()")
    settle(2)
    first = ras.eval("""(function()
      %s
      local s = SF.result.current
      for _, n in ipairs(V.needers[s] or {}) do if n == 'Kalle' then return 'K' end end
      return 'R'
    end)()""" % (view % "Rasmus"))
    check(first == "K" and ras.eval("SF.UI.statusText") == "hjälper Kalle ikapp", "efter Ja: Kalles quests först (%s)" % ras.eval("SF.UI.statusText"))


def describe(lua, result):
    cur = result.current
    if not cur:
        return "(inget aktuellt steg)"
    label = lua.eval("function(s) return SF.Sync.Label(s, GAME) end")(cur)
    return "%s  [%s, rad %d]" % (label, cur.guide.name, cur.index)


def run(lua, opts_lua):
    lua.execute("GAME = MakeGame(" + opts_lua + ")")
    lua.execute("RESULT = SF.Sync.Run(GUIDES, GAME, STORE or { later = {}, sticky = {} })")
    return lua.globals().RESULT


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--wow", default=DEFAULT_WOW)
    args = ap.parse_args()

    print("\n1) Alla addon-filer kompilerar i Lua 5.1")
    lua = new_lua()
    compile_ = lua.eval("function(src, name) local f, e = loadstring(src, name); return f ~= nil, e end")
    for name in sorted(os.listdir(ADDON)):
        if name.endswith(".lua"):
            ok, err = compile_(read(os.path.join(ADDON, name)), "@" + name)
            check(ok, name + ("" if ok else ": " + str(err)))

    print("\n2) TUG-guiden läses in")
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
    check(n >= 35, "%d guider med level-intervall" % n)
    check(steps > 2000, "%d steg, %d quest-moment" % (steps, quests))
    kinds = lua.eval("function() local k={} for _,g in ipairs(GUIDES) do for _,s in ipairs(g.steps) do k[s.kind]=(k[s.kind] or 0)+1 end end local o={} for a,b in pairs(k) do o[#o+1]=a..'='..b end table.sort(o) return table.concat(o,', ') end")()
    print("        stegtyper: " + kinds)
    nokind = lua.eval("function() for _,g in ipairs(GUIDES) do for _,s in ipairs(g.steps) do if not s.kind then return g.name..':'..s.index end end end end")()
    check(nokind is None, "alla steg har en typ")
    first = guides[1]
    check(first.minLevel == 1, "första guiden börjar på level 1 (%s)" % first.name)
    dm = lua.eval("GuideNamed(GUIDES, 'Deadmines')")
    check(dm is not None and dm.minLevel == 20 and dm.maxLevel == 22, "Deadmines-delen har level 20-22")

    print("\n3) Ny human, level 1")
    r = run(lua, "{ level = 1, race = 'human', class = 'warrior' }")
    names = [r.guides[i + 1].name for i in range(len(r.guides))]
    check(any("Northshire" in x for x in names), "Northshire är med")
    check(not any("Shadowglen" in x or "Coldridge" in x or "Skyborne" in x for x in names), "andra rasers startzoner är bortvalda")
    check(r.current is not None and "Northshire" in r.current.guide.name, "börjar i Northshire: " + describe(lua, r))

    print("\n4) Ditt fall: Deadmines gjord före guiden, level 21")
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
    check(dm_steps and set(dm_steps.split(",")) == {"done"}, "alla Deadmines-steg räknas som klara (%s)" % dm_steps)
    stuck = lua.eval("""function()
      local g = GuideNamed(GUIDES, 'Deadmines')
      for _, s in ipairs(g.steps) do if s.plain and s.plain:find('Look for a group') then return s.status end
        for _, n in ipairs(s.notes) do if n:find('Look for a group') then return s.status end end end
      return 'saknas' end""")()
    check(stuck == "done", "\"Look for a group for deadmines\" fastnar inte (%s)" % stuck)
    print("        klart: %d av %d steg, hoppas över: %d" % (r.doneSteps, r.totalSteps, len(r.skipped)))
    names = [r.guides[i + 1].name for i in range(len(r.guides))]
    check(not any("Teldrassil" in x or "Skyborne" in x for x in names),
          "andra rasers startzoner följer inte med bara för att de delar quests med senare delar")

    print("\n5) Level 22 med en gammal Darkshore-quest kvar i loggen")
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
    check(old_q in behind_ids, "questen %d ligger under \"Kvar i loggen\"" % old_q)
    check(r.current is not None and "Darkshore" not in r.current.guide.name, "nu-steget är inte i den gamla delen: " + describe(lua, r))
    reasons = set(r.skipped[i + 1].reason for i in range(len(r.skipped)))
    check("du har växt ur den här delen" in reasons, "gamla quests hoppas över med skäl")

    print("\n6) Senare-knappen")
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
    check(r.current is not None and r.current.key != first_key, "nästa steg tar över: " + describe(lua, r))
    later_id = list(lua.globals().LATER.keys())[0]
    still = lua.eval("function(id) for _,g in ipairs(RESULT.guides) do for _,s in ipairs(g.steps) do if s.status=='todo' then for _,q in ipairs(s.todoQuests or {}) do if q.id==id then return true end end end end end return false end")(later_id)
    check(not still, "den sparade questen finns inte kvar som att-göra")
    lua.execute("STORE = nil")

    print("\n7) Alla quests i guiden klara")
    lua.execute("ALL = QuestsUpTo(GUIDES, 60)")
    r = run(lua, "{ level = 60, race = 'human', class = 'warrior', completed = ALL }")
    check(r.current is None, "inget steg kvar (%s)" % describe(lua, r))

    print("\n8) Kön till rutten (Sync)")
    r = run(lua, "{ level = 22, race = 'human', class = 'warrior', completed = DONE5, log = LOG5 }")
    check(len(r.queue) > 0 and r.queue[1].key == r.current.key, "kön börjar med nu-steget (%d steg i kön)" % len(r.queue))
    behind_names = [r.behindSteps[i + 1].guide.name for i in range(len(r.behindSteps))]
    check(len(behind_names) > 0 and all("Darkshore" in x for x in behind_names), "gamla quests ligger som extra steg (%d)" % len(behind_names))
    in_queue = lua.eval("function() for _, s in ipairs(RESULT.queue) do if s.behind then return true end end return false end")()
    check(not in_queue, "kön har inga gamla steg")

    print("\n9) Rutten (Router) med påhittade platser")
    load_addon_file(lua, "Router.lua")
    load_addon_file(lua, "XP.lua")
    lua.execute(ROUTER_HELPERS)
    lua.execute("""
      -- TUG-ordning: ta q1 (0), ta q2 (500), gör q1 (480), lämna q1 (10), lämna q2 (505)
      A = S('A', 'accept', {{'QA', 1}}, 0, 0)
      B = S('B', 'accept', {{'QA', 2}}, 500, 0)
      C = S('C', 'do',     {{'QC', 1}}, 480, 0)
      D = S('D', 'turnin', {{'QT', 1}}, 10, 0)
      E = S('E', 'turnin', {{'QT', 2}}, 505, 0)
      P1 = Plan({A, B, C, D, E}, {}, P(0, 0))
    """)
    order = lua.eval("Keys(P1.route)").split(",")
    check(order.index("A") < order.index("C") < order.index("D"), "q1: ta, göra, lämna i rätt ordning (%s)" % ",".join(order))
    check(order.index("B") < order.index("E"), "q2: ta före lämna")
    tug = lua.eval("Yards({A, B, C, D, E}, P(0, 0))")
    check(lua.globals().P1.yards <= tug, "rutten är inte längre än TUG:s ordning (%d mot %d yd)" % (lua.globals().P1.yards, tug))
    check(lua.eval("P1.info[P1.route[1]].dist") == 0, "första steget är där du står")

    lua.execute("""
      X1 = S('X1', 'accept', {{'QA', 11}}, 100, 0)
      X2 = S('X2', 'accept', {{'QA', 12}}, -110, 0)
      KEEP = Plan({X1, X2}, {}, P(0, 0), 'X2')
      Y1 = S('Y1', 'accept', {{'QA', 21}}, 50, 0)
      Y2 = S('Y2', 'accept', {{'QA', 22}}, 2000, 0)
      SWITCH = Plan({Y1, Y2}, {}, P(0, 0), 'Y2')
    """)
    check(lua.eval("KEEP.route[1].key") == "X2", "behåller nu-steget när ett byte sparar lite (inget fladder)")
    check(lua.eval("SWITCH.route[1].key") == "Y1" and lua.eval("SWITCH.switched") is True, "byter när du gått en annan väg")

    lua.execute("""
      N1 = S('N1', 'accept', {{'QA', 31}}, 0, 0)
      N2 = S('N2', 'turnin', {{'QT', 31}}, 100, 0)
      OLD_NEAR = S('OLD_NEAR', 'turnin', {{'QT', 99}}, 150, 0); OLD_NEAR.behind = true
      OLD_FAR = S('OLD_FAR', 'turnin', {{'QT', 98}}, 3000, 0); OLD_FAR.behind = true
      EXTRA = Plan({N1, N2}, {OLD_NEAR, OLD_FAR}, P(0, 0))
    """)
    order = lua.eval("Keys(EXTRA.route)").split(",")
    check("OLD_NEAR" in order and "OLD_FAR" not in order, "gamla quests på vägen tas med, långt bort gör de inte (%s)" % ",".join(order))
    check(lua.eval("EXTRA.info[OLD_NEAR].reasons[1]") == "på vägen", "skälet \"på vägen\" visas")

    lua.execute("""
      F1 = S('F1', 'accept', {{'QA', 41}}, 900, 0)
      FLY = S('FLY', 'fly', {}, nil, nil)
      F2 = S('F2', 'accept', {{'QA', 42}}, 0, 0)
      FLYP = Plan({F1, FLY, F2}, {}, P(0, 0))
    """)
    check(lua.eval("Keys(FLYP.route)") == "F1,FLY,F2", "en flygning flyttas aldrig, och inget hoppar över den")
    check(lua.eval("Keys(Plan({A, B}, {}, nil).route)") == "A,B", "utan position (t.ex. i en instans) gäller TUG:s ordning")

    print("\n10) Rutten på riktiga guidesteg")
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
    check(g.REAL_N >= g.QUEUE_N, "alla %d steg finns kvar i rutten" % g.QUEUE_N)
    check(g.REAL_OK, "ingen quest lämnas in före den tas eller görs")
    check(g.REAL_MS < 150, "planeringen går snabbt (%.0f ms)" % g.REAL_MS)

    print("\n11) XP")
    X = lua.eval("SF.XP")
    check(X.BaseQuestXP(10) == 1010, "quest level 10 ger ~1010 XP (%s)" % X.BaseQuestXP(10))
    check(X.LowLevelFactor(10, 16) == 0.8 and X.LowLevelFactor(10, 15) == 1, "låg quest ger mindre XP")
    check(X.MobXP(10, 10) == 95, "mob på din level: 95 XP på level 10 (%s)" % X.MobXP(10, 10))
    check(X.MobXP(12, 10) == 104, "högre mob ger mer (%s)" % X.MobXP(12, 10))
    check(X.MobXP(1, 10) == 0, "grå mob ger inget")
    lua.execute("""
      GAME = MakeGame({ level = 21, race = 'human', class = 'warrior', levels = { [501] = 20 } })
      GAME.LogXP = function(id) if id == 502 then return 1234 end end
      GAME.Questie = function() return nil end
      AH = SF.XP.Ahead({ level = 22, xp = 0, xpMax = 1 }, { minLevel = 20, maxLevel = 22, steps = {1,2,3,4} }, 1)
      TURNIN = { kind = 'turnin', todoQuests = { { kind = 'QT', id = 501 }, { kind = 'QT', id = 502 } } }
      SXP, SEXACT = SF.XP.StepXP(TURNIN, GAME.Player(), GAME)
    """)
    check(abs(g.AH - 2) < 0.01, "2 level före TUG i början av 20-22-delen")
    check(g.SXP == 1234 + X.BaseQuestXP(20) and g.SEXACT is False, "inlämning: exakt XP från loggen + uppskattning (%d)" % g.SXP)

    print("\n13) Tempo och långsamma quests (Speed)")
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
    check(isinstance(solo[5], str) and solo[5].startswith("långsam"), "quest med lång omväg hoppas över: \"%s\"" % solo[5])
    check(solo[1] is False and solo[2] is False and solo[4] is False, "vanliga quests behålls")
    check(isinstance(solo[6], str) and "hela kedjan" in solo[6] and solo[9] == "kedjan hoppas över",
          "hela kedjan värderas och hoppas över ihop (%s / %s)" % (solo[6], solo[9]))
    check(solo[3] is False, "kort quest med en bra uppföljare behålls")
    check(solo[7] == "elite: gör i grupp" and lua.eval("GROUP[7]") != "elite: gör i grupp" and lua.eval("GROUP[7]") is False,
          "elite hoppas över solo men inte i grupp")
    check(abs(lua.eval("PACE.unit") - 14.9) < 0.01 and lua.eval("PACE.samples") == 1, "tempot lärs in (%.1f s per kill), afk räknas inte" % lua.eval("PACE.unit"))
    check(lua.eval("SF.Speed.Share(1)") > lua.eval("SF.Speed.Share(0)") > lua.eval("SF.Speed.Share(-1)"), "före TUG = kräsnare, efter TUG = snällare")

    print("\n14) Grind och grupp-XP")
    check(lua.eval("SF.Grind.Kills(1000, 100, 0)") == 10 and lua.eval("SF.Grind.Kills(1000, 100, 600)") == 5
          and lua.eval("SF.Grind.Kills(1000, 100, 200)") == 8, "rested XP räknas in i antal kills")
    check(abs(lua.eval("SF.XP.GroupShare(3)") - 1.166 / 3) < 1e-6, "mob-XP delas i grupp (med gruppbonus)")
    check(lua.eval("SF.XP.XPTo({ level = 21, xp = 3000, xpMax = 10000 }, 22)") == 7000, "XP kvar till nästa level")
    check(lua.eval("SF.XP.XPTo({ level = 21, xp = 3000, xpMax = 10000 }, 21.5)") == 2000, "XP kvar till halva leveln (21.5)")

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
    check(pen[0] < pen[1] and pen[0] < pen[2], "steg alla behöver kommer före steg bara en behöver")
    check(pen[5] == pen[3] < pen[4], "ikapp: allt Kalle behöver först (delat eller inte), resten sist")
    check(lua.globals().BEHIND == "Kalle" and abs(lua.globals().GAP - 2.1) < 0.01 and lua.globals().NOBODY is None,
          "den som ligger 1,5+ level efter hittas (Kalle, 2,1), annars ingen")

    smoke_test(files)
    group_test(files)
    prereq_test(files)
    group_prereq_test(files)

    print("\n" + ("ALLA TESTER OK" if not failures else "%d TEST(ER) MISSLYCKADES" % len(failures)))
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
