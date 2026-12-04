"""
Draws the REAL Stigfinnaren window offline: runs the addon on the fake WoW API
(tests/wow_mock.lua), lets the mock resolve every SetPoint/SetSize into screen
rectangles, and writes what is on screen as HTML.

    python tests/render_ui.py                -> mockup/riktig.html
    python tests/render_ui.py --wow "D:/World of Warcraft"

What is exact: layout, sizes, colors, texts, chips, bars, stripes, arrow angle,
minimap pins and route dots. What is approximated: WoW's font (Friz Quadrata),
the game's own icons (drawn as simple symbols), and the minimap terrain.
"""
import argparse
import base64
import html
import math
import os
import re
import sys

from lupa import lua51

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from run_tests import DEFAULT_WOW, LEVEL21, make_player, pump, tug_files  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MEDIA_PNG = os.path.join(ROOT, "tests", "render", "media")
OUT = os.path.join(ROOT, "mockup", "riktig.html")
SCREEN_W, SCREEN_H = 1280, 720
LAYERS = {"BACKGROUND": 0, "BORDER": 1, "ARTWORK": 2, "OVERLAY": 3, "HIGHLIGHT": 4}

# minimap: WoW's sits in the top right corner; ~233 yd radius outdoors at zoom 0
MM_R, MM_YD = 70, 233
MM_CX, MM_CY = SCREEN_W - 22 - MM_R, 26 + MM_R


def to_py(x):
    if lua51.lua_type(x) == "table":
        keys = list(x.keys())
        if keys and all(isinstance(k, int) for k in keys) and sorted(keys) == list(range(1, len(keys) + 1)):
            return [to_py(x[k]) for k in sorted(keys)]
        return {k: to_py(x[k]) for k in keys}
    return x


def media_uri(name):
    with open(os.path.join(MEDIA_PNG, name + ".png"), "rb") as f:
        return "data:image/png;base64," + base64.b64encode(f.read()).decode()


MEDIA = {n: media_uri(n) for n in ("pill", "stripes", "dot", "arrow")}


def rgba(c, alpha=1.0):
    if not c:
        return "transparent"
    r, g, b = (max(0, min(255, round(v * 255))) for v in c[:3])
    a = (c[3] if len(c) > 3 and c[3] is not None else 1) * alpha
    return "rgba(%d,%d,%d,%.3f)" % (r, g, b, a)


def wow_text(s):
    """|cAARRGGBB...|r color codes -> spans."""
    out, pos = [], 0
    s = re.sub(r"\|H[^|]*\|h(.*?)\|h", r"\1", s or "")   # item links show their [name]
    for m in re.finditer(r"\|c([0-9a-fA-F]{2})([0-9a-fA-F]{6})(.*?)(\|r|$)", s):
        out.append(html.escape(s[pos:m.start()]))
        out.append('<span style="color:#%s">%s</span>' % (m.group(2), html.escape(m.group(3))))
        pos = m.end()
    out.append(html.escape(s[pos:]))
    return "".join(out).replace("|n", "<br>")


# The game's own icons are not ours to ship; draw a simple stand-in.
ICON = {
    "AvailableQuestIcon": ("#f5c400", "!", None),
    "ActiveQuestIcon": ("#f5c400", "?", None),
    "Ability_DualWield": ("#8a3b2a", "⚔", "#3a1a12"),
    "INV_Misc_Rune_01": ("#6fb0ff", "⌂", "#14263d"),
    "INV_Misc_Map_01": ("#e8d3a0", "⌖", "#3d3220"),
    "INV_Misc_Coin_02": ("#ffd24a", "¢", "#3a2e10"),
    "INV_Misc_PocketWatch_01": ("#e8d3a0", "◷", "#2d2a22"),
    "INV_Misc_Note_01": ("#e8d3a0", "✎", "#2d2a22"),
    "INV_Misc_Book_09": ("#c79cff", "✦", "#2a1d3d"),
    "UI-Taxi-Icon-Green": ("#4fd16b", "✈", None),
    "UI-Taxi-Icon-Yellow": ("#f5c400", "✈", None),
    "Ability_Hunter_SniperShot": ("#ff7a66", "◎", "#3a1512"),   # target button
    "134400": ("#a8e07a", "⚗", "#1f3317"),                       # quest item (GetItemIcon in the mock)
    "INV_Misc_Bag_08": ("#a8e07a", "⚗", "#1f3317"),
    "UI-Searchbox-Icon": ("#b9a77a", "⌕", None),                 # the quest search in the title
}
# button frames drawn as a plain dark rim instead of a stand-in icon
RIMS = {"UI-Quickslot2"}
INDICATOR = {"Yellow": "#f5c400", "Green": "#3fd35a", "Red": "#e8473b", "Gray": "#9a9a9a"}


def css_box(l, top, w, h, alpha, extra=""):
    return "left:%.1fpx;top:%.1fpx;width:%.1fpx;height:%.1fpx;%s%s" % (
        l, top, max(0, w), max(0, h), "" if alpha >= 0.999 else "opacity:%.3f;" % alpha, extra)


def texture_html(e, l, top, w, h):
    tex, color, alpha = e.get("tex"), e.get("color"), e.get("alpha", 1)
    rot = e.get("rot")
    transform = "transform:rotate(%.4frad);" % (-rot) if rot else ""
    if not tex:
        return ""
    tex = str(tex)
    if tex.split("\\")[-1] in RIMS:
        return '<div class="r" style="%s"></div>' % css_box(l + w * 0.22, top + h * 0.22, w * 0.56, h * 0.56, alpha,
            "border:2px solid #0d0b08;border-radius:4px;box-shadow:0 0 0 1px #5a4a2a,0 2px 6px #000a;")
    if tex == "COLOR" or tex.endswith("WHITE8x8"):
        return '<div class="r" style="%s"></div>' % css_box(l, top, w, h, alpha, "background:%s;%s" % (rgba(color or [1, 1, 1, 1]), transform))
    base = tex.split("\\")[-1]
    if base in MEDIA:
        uri = MEDIA[base]
        native = {"pill": (32, 16), "stripes": (32, 32), "dot": (16, 16), "arrow": (64, 64)}[base]
        if e.get("htile") or e.get("vtile"):
            size, pos = "%dpx %dpx" % native, "0 0"
        elif e.get("coord") and len(e["coord"]) >= 4:
            c0, c1, c2, c3 = e["coord"][:4]
            fw, fh = w / max(1e-6, c1 - c0), h / max(1e-6, c3 - c2)
            size, pos = "%.2fpx %.2fpx" % (fw, fh), "%.2fpx %.2fpx" % (-c0 * fw, -c2 * fh)
        else:
            size, pos = "100% 100%", "0 0"
        if color is None:  # untinted: show the image itself (the arrow)
            return '<div class="r" style="%s"></div>' % css_box(l, top, w, h, alpha,
                "background:url(%s) %s/%s repeat;%s" % (uri, pos, size, transform))
        return '<div class="r" style="%s"></div>' % css_box(l, top, w, h, alpha,
            "background:%s;-webkit-mask:url(%s) %s/%s repeat;mask:url(%s) %s/%s repeat;%s" % (
                rgba(color), uri, pos, size, uri, pos, size, transform))
    m = re.search(r"Indicator-(\w+)", tex)
    if m:
        c = INDICATOR.get(m.group(1), "#999")
        return '<div class="r ind" style="%s"></div>' % css_box(l + w * 0.18, top + h * 0.18, w * 0.64, h * 0.64, alpha,
            "background:radial-gradient(circle at 35%% 30%%,#fff8 0,%s 45%%,#0008 100%%);" % c)
    fg, glyph, bg = ICON.get(base, ("#ddd", "?", "#333"))
    style = "color:%s;font-size:%.1fpx;line-height:%.1fpx;" % (fg, h * 0.82, h)
    if bg:
        style += "background:%s;border:1px solid #0009;box-shadow:inset 0 0 0 1px #fff2;" % bg
    else:
        style += "text-shadow:0 0 2px #000,1px 1px 0 #000;font-weight:700;"
    return '<div class="r icon" style="%s">%s</div>' % (css_box(l, top, w, h, alpha, style), glyph)


def font_html(e, l, top, w, h):
    txt = e.get("text") or ""
    if not txt:
        return ""
    size = e.get("size") or 12
    sides = e.get("sides") or ""
    two_sided = ("L" in sides and "R" in sides) or e.get("fixedw")
    if two_sided:
        align = {"RIGHT": "right", "CENTER": "center"}.get(e.get("justify") or "CENTER", "left")
        if e.get("justify") is None:
            align = "center"
    else:
        align = "right" if sides[:1] == "R" else ("center" if sides[:1] == "C" else "left")
        # free text: let the browser size it, keep the anchored edge where WoW put it
        if align == "right":
            l, w = l + w - 600, 600
        elif align == "center":
            l, w = l + w / 2 - 300, 600
        else:
            w = 600
    color = e.get("color") or [1, 0.82, 0, 1]
    style = "font-size:%.1fpx;color:%s;text-align:%s;justify-content:%s;" % (
        size, rgba(color), align, {"left": "flex-start", "right": "flex-end", "center": "center"}[align])
    if not two_sided:
        style += "overflow:visible;"
    if e.get("wrap"):
        style += "white-space:normal;align-items:flex-start;line-height:1.2;"
        return '<div class="r txt" style="%s"><span class="wrap" style="-webkit-line-clamp:%d">%s</span></div>' % (
            css_box(l, top, w, h, e.get("alpha", 1), style), e.get("maxLines") or 3, wow_text(txt))
    return '<div class="r txt" style="%s"><span>%s</span></div>' % (css_box(l, top, w, h, e.get("alpha", 1), style), wow_text(txt))


def frame_html(e, l, top, w, h):
    parts = []
    if e.get("bg") or e.get("border"):
        parts.append('<div class="r" style="%s"></div>' % css_box(l, top, w, h, e.get("alpha", 1),
            "background:%s;box-shadow:inset 0 0 0 1px %s;" % (rgba(e.get("bg")), rgba(e.get("border")))))
    return "".join(parts)


def barfill_html(e, l, top, w, h):
    bar = e["bar"]
    lo, hi, v = bar.get("min") or 0, bar.get("max") or 1, bar.get("value") or 0
    frac = 0 if hi <= lo else max(0, min(1, (v - lo) / (hi - lo)))
    if frac <= 0:
        return ""
    return '<div class="r" style="%s"></div>' % css_box(l, top, w * frac, h, e.get("alpha", 1),
        "background:%s;" % rgba(bar.get("color") or [0, 0.8, 0, 1]))


STRATA = {"BACKGROUND": 0, "LOW": 1, "MEDIUM": 2, "HIGH": 3, "DIALOG": 4, "FULLSCREEN": 5,
          "FULLSCREEN_DIALOG": 6, "TOOLTIP": 7}


def draw_order(elems):
    by_id = {e["id"]: e for e in elems}
    level = {}
    strata = {}

    def frame_strata(e):
        # a frame's own strata, else its parent's (as in WoW)
        if e is None:
            return STRATA["MEDIUM"]
        if e["id"] in strata:
            return strata[e["id"]]
        st = STRATA.get(e.get("strata")) if e.get("strata") else frame_strata(by_id.get(e.get("parent")))
        strata[e["id"]] = st
        return st

    def frame_level(e):
        if e["id"] in level:
            return level[e["id"]]
        parent = by_id.get(e.get("parent"))
        base = frame_level(parent) + 1 if parent else 1
        lv = max(base, e.get("level") or 0)
        level[e["id"]] = lv
        return lv

    keyed = []
    for e in elems:
        if e["kind"] in ("Texture", "FontString"):
            parent = by_id.get(e.get("parent"))
            lv = frame_level(parent) if parent else 0
            keyed.append(((frame_strata(parent), lv, 1, LAYERS.get(e.get("layer"), 2), e.get("sub") or 0, e["id"]), e))
        else:
            keyed.append(((frame_strata(e), frame_level(e), 0, 0, 0, e["id"]), e))
            if e.get("bar"):  # the status bar's fill is ARTWORK: above its BACKGROUND texture
                keyed.append(((frame_strata(e), frame_level(e), 1, LAYERS["ARTWORK"], -100, e["id"]), dict(e, kind="BarFill")))
    keyed.sort(key=lambda k: k[0])
    return [e for _, e in keyed]


def screen_html(elems, skip=()):
    out = []
    for e in draw_order(elems):
        if e["id"] in skip:
            continue
        if e.get("layer") == "HIGHLIGHT":   # only shown under the mouse
            continue
        l, w = e["l"], e["r"] - e["l"]
        top, h = SCREEN_H - e["t"], e["t"] - e["b"]
        if e["kind"] == "Texture":
            out.append(texture_html(e, l, top, w, h))
        elif e["kind"] == "FontString":
            out.append(font_html(e, l, top, w, h))
        elif e["kind"] == "BarFill":
            out.append(barfill_html(e, l, top, w, h))
        else:
            out.append(frame_html(e, l, top, w, h))
    return "".join(out)


def minimap_html(pins, facing, zone):
    out = ['<div class="mm" style="left:%dpx;top:%dpx;width:%dpx;height:%dpx"></div>' % (
        MM_CX - MM_R, MM_CY - MM_R, MM_R * 2, MM_R * 2)]
    out.append('<div class="mmzone" style="left:%dpx;top:%dpx;width:%dpx">%s</div>' % (
        MM_CX - MM_R - 20, MM_CY - MM_R - 22, MM_R * 2 + 40, html.escape(zone)))
    scale = MM_R / MM_YD
    for p in pins:
        x, y = p["dx"] * scale, p["dy"] * scale
        d = math.hypot(x, y)
        size = p.get("w") or 8
        inside = MM_R - size / 2 - 2
        if d > inside:
            if not p.get("edge"):
                continue
            x, y = x / d * inside, y / d * inside
        cx, cy = MM_CX + x, MM_CY - y
        tex = p.get("tex") or ""
        alpha = p.get("alpha") or 1
        if tex.endswith("dot"):
            out.append('<div class="r" style="%s"></div>' % css_box(cx - size / 2, cy - size / 2, size, size, alpha,
                "background:%s;-webkit-mask:url(%s) 0 0/100%% 100%%;mask:url(%s) 0 0/100%% 100%%;" % (
                    rgba(p.get("color") or [1, 0.82, 0, 0.9]), MEDIA["dot"], MEDIA["dot"])))
            continue
        m = re.search(r"Indicator-(\w+)", tex)
        c = INDICATOR.get(m.group(1), "#999") if m else "#999"
        if p.get("color") and m and m.group(1) == "Gray":  # a quest's own color tints the gray dot
            c = rgba(p["color"])
        out.append('<div class="r mmpin" style="%s">%s</div>' % (css_box(cx - size / 2, cy - size / 2, size, size, alpha,
            "background:radial-gradient(circle at 35%% 30%%,#fffa 0,%s 50%%,#000a 100%%);font-size:%dpx;" % (
                c, 8 if size <= 14 else 10)), html.escape(str(p.get("num") or ""))))
    out.append('<div class="mmme" style="left:%dpx;top:%dpx;transform:rotate(%.4frad)"></div>' % (
        MM_CX - 6, MM_CY - 7, -(facing or 0)))
    return "".join(out)


def capture(lua, zone="Redridge Mountains"):
    lua.execute("RunTickers(20)")   # let the done-flash on the Now card fade
    elems = to_py(lua.eval("DumpUI()"))
    pins, facing = lua.eval("DumpMinimap()")
    win = lua.eval("SF.UI.frame and SF.UI.frame._id")
    rect = next((e for e in elems if e["id"] == win), None)
    return {"screen": screen_html(elems), "minimap": minimap_html(to_py(pins), facing, zone),
            "win": rect}


def game_bar(lua):
    lua.execute("MainMenuExpBar:SetMinMaxValues(0, PLAYER.xpMax); MainMenuExpBar:SetValue(PLAYER.xp); SF.Refresh(); RunTimers()")


QUEST_NAMES = {}


def load_names(wow):
    """Real quest names from the server's QuestieDB (the fake Questie in the mock has none).
    The baked toc stores each quest as '## X-Quest-<id>-S: <base64 CBOR map>', name in key 1."""
    path = os.path.join(wow, "_forever_", "Interface", "AddOns", "QuestieDB", "QuestieDB_Forever.toc")
    if not os.path.exists(path):
        return
    with open(path, encoding="utf-8", errors="replace") as f:
        for line in f:
            if not line.startswith("## X-Quest-") or "-S: " not in line:
                continue
            head, b64 = line.split(": ", 1)
            try:
                raw = base64.b64decode(b64.strip())
            except ValueError:
                continue
            # map header (0xa0..0xb7), key 1, then a byte/text string (short, or 0x58/0x78 + one-byte length)
            if len(raw) < 3 or raw[0] >> 5 != 5 or raw[1] != 0x01:
                continue
            t, pos = raw[2], 3
            if 0x40 <= t <= 0x57 or 0x60 <= t <= 0x77:
                n = t & 0x1f
            elif t in (0x58, 0x78):
                n, pos = raw[3], 4
            else:
                continue
            QUEST_NAMES[int(head.split("-")[2])] = raw[pos:pos + n].decode("utf-8", "replace")


def with_names(lua):
    names = lua.table_from(QUEST_NAMES)
    lua.globals().QUEST_NAMES = names
    lua.execute("""
      StigfinnarenDB = { setupDone = '0.1.0' }   -- pictures of the window, not the setup guide
      local G = ADDON_NS.Game
      local orig = G.QuestName
      G.QuestName = function(id, fb) return QUEST_NAMES[id] or orig(id, fb) end
      -- a normal bag: some bread, so no "Running low" card takes the space in the pictures
      USABLE[4541] = 'Food'
      BAGS[0][16] = { 1, 'item:4541', 20, false, 4541 }
    """)
    return lua


def solo(tug):
    lua = with_names(make_player(tug))
    lua.execute(LEVEL21 + """
      QUESTLOG = { { title = 'Underbelly Blues', level = 21, id = 40001, xp = 1650,
                     objectives = { { 'Blackrock Grunt slain: 3/10', 'monster', false } } } }
      SF.Refresh(); RunTimers()
      if SF.Map.target then SF.Map.UpdateArrow() end
      RunTickers(4)
    """)
    game_bar(lua)
    lua.execute("if SF.Map.target then SF.Map.UpdateArrow() end")
    return lua


def group(tug):
    ras = with_names(make_player(tug, "PLAYER_NAME = 'Rasmus'"))
    kal = with_names(make_player(tug, "PLAYER_NAME = 'Kalle'; PLAYER.x = 0.45; PLAYER.y = 0.62"))
    for lua in (ras, kal):
        lua.execute(LEVEL21 + "SF.Refresh(); RunTimers()")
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
    # Kalle falls behind: some quests only Rasmus has done, some only Kalle
    ras.execute("""
      ONLY = {}
      local n = 0
      for _, s in ipairs(SF.sync.queue) do
        for _, q in ipairs(s.todoQuests or {}) do
          if s.kind == 'accept' and n < 8 and not ONLY[q.id] then
            n = n + 1; ONLY[q.id] = (n % 2 == 0) and 'kalle_done' or 'rasmus_done'
          end
        end
      end
      for id, who in pairs(ONLY) do if who == 'rasmus_done' then COMPLETED[id] = true end end
      SF.Game.LoadCompleted(); SF.Refresh(); RunTimers()
    """)
    kal.execute("PLAYER.level = 19; PLAYER.xp = 6200; PLAYER.xpMax = 11000")
    for qid, who in to_py(ras.globals().ONLY).items():
        if who == "kalle_done":
            kal.execute("COMPLETED[%d] = true" % qid)
    kal.execute("SF.Game.LoadCompleted(); SF.Refresh(); RunTimers()")
    settle(2)
    for lua in players.values():
        game_bar(lua)
    asked = capture(ras)
    ras.execute("SF.UI.onAnswer('catchup', true); RunTimers()")
    settle(2)
    for lua in players.values():
        game_bar(lua)
        lua.execute("if SF.Map.target then SF.Map.UpdateArrow() end")
    return asked, capture(ras), capture(kal), players


def split(tug):
    """Rasmus has done the part Kalle is on; Kalle is on another continent: Rasmus is asked to wait."""
    ras = with_names(make_player(tug, "PLAYER_NAME = 'Rasmus'"))
    kal = with_names(make_player(tug, "PLAYER_NAME = 'Kalle'; local H = LibStub('HereBeDragons-2.0'); "
                                      "function H:GetPlayerWorldPosition() return 500, 500, 1 end"))
    kal.execute(LEVEL21 + "SF.Refresh(); RunTimers()")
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
    ras.execute("if SF.Map.target then SF.Map.UpdateArrow() end")
    return capture(ras)


def page(scenes):
    blocks = []
    for key, title, note, cap in scenes:
        win = cap["win"]
        # crop: from the window's left edge to the screen's right edge, minimap to window bottom
        cx = max(0, (win["l"] if win else SCREEN_W - 330) - 14)
        cy = 0
        ch = min(SCREEN_H, (SCREEN_H - win["b"] if win else 600) + 14)
        cw = SCREEN_W - cx
        blocks.append("""
<section class="scene" id="%(key)s">
  <header><h2>%(title)s</h2><p>%(note)s</p></header>
  <div class="views">
    <figure class="crop">
      <div class="cropbox" style="--cw:%(cw)d;--ch:%(ch)d">
        <div class="screen" style="transform:translate(-%(cx)dpx,-%(cy)dpx)">%(world)s%(mm)s%(ui)s</div>
      </div>
      <figcaption>The window and the minimap, 1:1 at 1280×720</figcaption>
    </figure>
    <figure class="full">
      <div class="fullbox"><div class="screen scaled">%(world)s%(mm)s%(ui)s</div></div>
      <figcaption>Full screen: the arrow at the top center, striped route XP on the game's XP bar at the bottom</figcaption>
    </figure>
  </div>
</section>""" % {"key": key, "title": html.escape(title), "note": note, "cw": cw, "ch": ch, "cx": cx, "cy": cy,
                 "world": '<div class="world"></div>', "mm": cap["minimap"], "ui": cap["screen"]})
    return TEMPLATE.replace("{{SCENES}}", "".join(blocks))


TEMPLATE = r"""<title>Stigfinnaren in game</title>
<meta name="claude:viewport-fit-sides" content="cover">
<style>
/* Layout: a quiet dark workbench; the rendered game screens are the only loud thing on the page */
:root {
  --bg: #121015; --panel: #1b1820; --line: #2e2935; --fg: #e9e4ee; --muted: #a49cad; --gold: #e2b549;
  --font: "Inter", system-ui, -apple-system, "Segoe UI", sans-serif;
  --wow: "Arimo", Arial, "Liberation Sans", sans-serif;
  color-scheme: dark;
}
body { background: var(--bg); color: var(--fg); font-family: var(--font); font-size: 15px; line-height: 1.5;
  padding-left: max(16px, env(safe-area-inset-left, 0px)); padding-right: max(16px, env(safe-area-inset-right, 0px)); padding-block: 28px 48px; }
main { max-width: 1180px; margin: 0 auto; display: grid; gap: 40px; }
.intro { display: grid; gap: 8px; max-width: 70ch; }
h1 { font-size: 26px; line-height: 1.2; margin: 0; text-wrap: balance; letter-spacing: -0.01em; }
h1 b { color: var(--gold); font-weight: 650; }
.intro p { margin: 0; color: var(--muted); }
.tabs { display: flex; flex-wrap: wrap; gap: 8px; }
.tabs a { color: var(--fg); text-decoration: none; border: 1px solid var(--line); border-radius: 999px; padding: 4px 12px; font-size: 13px; }
.tabs a:hover, .tabs a:focus-visible { border-color: var(--gold); outline: none; }
.scene { display: grid; gap: 14px; }
.scene header { display: grid; gap: 4px; max-width: 75ch; }
.scene h2 { font-size: 18px; margin: 0; }
.scene header p { margin: 0; color: var(--muted); font-size: 14px; }
.views { display: grid; grid-template-columns: auto minmax(0, 1fr); gap: 20px; align-items: start; }
@media (max-width: 900px) { .views { grid-template-columns: minmax(0, 1fr); } }
figure { margin: 0; display: grid; gap: 6px; min-width: 0; }
figcaption { color: var(--muted); font-size: 12px; }
.crop { overflow-x: auto; }
.cropbox { position: relative; width: calc(var(--cw) * 1px); height: calc(var(--ch) * 1px); overflow: hidden;
  border: 1px solid var(--line); border-radius: 6px; }
.fullbox { position: relative; width: 100%; aspect-ratio: 16 / 9; max-width: 100%; overflow: hidden; border: 1px solid var(--line); border-radius: 6px; }
.screen { position: absolute; left: 0; top: 0; width: 1280px; height: 720px; transform-origin: 0 0; font-family: var(--wow); }
.screen.scaled { transform: scale(var(--s, 0.5)); }
.world { position: absolute; inset: 0;
  background:
    radial-gradient(120% 60% at 30% 100%, #3d4a2a 0, #2b3520 40%, transparent 70%),
    radial-gradient(80% 50% at 80% 90%, #4a3f2a 0, transparent 70%),
    linear-gradient(#6b7f95 0, #8b9a8c 38%, #55603f 52%, #3a4428 100%); }
.r { position: absolute; box-sizing: border-box; }
.txt { display: flex; align-items: center; white-space: nowrap; overflow: hidden; line-height: 1;
  text-shadow: 1px -1px 0 #000, 1px 1px 0 #000; }
.txt span { overflow: hidden; text-overflow: ellipsis; }
.txt span.wrap { display: -webkit-box; -webkit-box-orient: vertical; }
.icon { display: flex; align-items: center; justify-content: center; text-align: center; border-radius: 2px; font-family: var(--font); }
.ind { border-radius: 50%; }
.mm { position: absolute; border-radius: 50%; box-shadow: 0 0 0 3px #3a3326, 0 0 0 5px #8b7a52, 0 2px 8px 5px #0008;
  background: radial-gradient(circle at 40% 45%, #5d6b3b 0, #4c5a30 35%, #3c4626 70%, #2c331c 100%); }
.mmzone { position: absolute; text-align: center; color: #ffd100; font-size: 12px; text-shadow: 1px 1px 0 #000; font-family: var(--wow); }
.mmpin { border-radius: 50%; display: flex; align-items: center; justify-content: center; color: #fff; font-weight: 700;
  text-shadow: 1px 1px 0 #000, -1px -1px 0 #000; }
.mmme { position: absolute; width: 0; height: 0; border-left: 6px solid transparent; border-right: 6px solid transparent;
  border-bottom: 14px solid #fff; filter: drop-shadow(0 0 1px #000); transform-origin: 6px 8px; }
.honest { display: grid; gap: 6px; max-width: 75ch; color: var(--muted); font-size: 14px; border-top: 1px solid var(--line); padding-top: 18px; }
.honest h2 { font-size: 15px; color: var(--fg); margin: 0; }
.honest ul { margin: 0; padding-left: 18px; display: grid; gap: 4px; }
</style>
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Arimo:wght@400;700&family=Inter:wght@400;650&display=swap">
<main>
  <div class="intro">
    <h1>This is how <b>Stigfinnaren</b> looks when the code draws it</h1>
    <p>Not a sketch: the addon's own Lua runs on a fake WoW, and every frame, text, color and size is drawn exactly where the code puts it. Real TUG guide, character at level 21 in Redridge.</p>
    <nav class="tabs"><a href="#solo">Solo</a><a href="#question">Group: the question</a><a href="#catchup">Group: catch-up, Rasmus</a><a href="#kalle">Group: catch-up, Kalle</a></nav>
  </div>
  {{SCENES}}
  <div class="honest">
    <h2>What differs from the game</h2>
    <ul>
      <li>The font is Arimo instead of WoW's Friz Quadrata, so texts are a bit narrower here.</li>
      <li>The game's own icons (question mark, exclamation mark, sword, clock) are replaced with simple symbols.</li>
      <li>The minimap terrain and the background are made up. The dots, numbers and dashed path are where the addon puts them.</li>
    </ul>
  </div>
</main>
<script>
(function () {
  function fit() {
    document.querySelectorAll('.fullbox').forEach(function (b) {
      b.firstElementChild.style.setProperty('--s', (b.clientWidth / 1280).toFixed(4));
    });
  }
  fit();
  window.addEventListener('resize', fit);
})();
</script>
"""


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--wow", default=DEFAULT_WOW)
    ap.add_argument("--out", default=OUT)
    args = ap.parse_args()
    tug = tug_files(args.wow, "Alliance")
    load_names(args.wow)
    if not tug:
        sys.exit("Cannot find the TUG guide under " + args.wow)
    s = solo(tug)
    solo_cap = capture(s)
    asked, ras_after, kal_after, _ = group(tug)
    scenes = [
        ("solo", "Solo, level 21",
         "The now card with pills for distance and XP, the next steps below, the class quest as a suggestion. The arrow and the dashed path on the minimap point at the same step.",
         solo_cap),
        ("question", "Group: Kalle has fallen behind",
         "Rasmus leads. Kalle is almost two levels behind, so both get asked whether to help Kalle catch up. Nothing changes until someone answers.",
         asked),
        ("catchup", "Group: Rasmus answered Yes",
         "The route puts Kalle's steps first. The status line says who you are helping.",
         ras_after),
        ("kalle", "The same moment on Kalle's screen",
         "Kalle follows the group route and sees the same now step.",
         kal_after),
    ]
    os.makedirs(os.path.dirname(args.out), exist_ok=True)
    with open(args.out, "w", encoding="utf-8", newline="\n") as f:
        f.write(page(scenes))
    print("wrote", args.out)


if __name__ == "__main__":
    main()
