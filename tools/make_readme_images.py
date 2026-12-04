"""
Pictures for README.md, drawn from the real addon code (same renderer as
tests/render_ui.py) and photographed with headless Chrome or Edge.

    python tools/make_readme_images.py            -> docs/images/*.png
    python tools/make_readme_images.py --wow "D:/World of Warcraft"
"""
import argparse
import html
import os
import re
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tests"))
import render_ui as R  # noqa: E402
from run_tests import DEFAULT_WOW, tug_files  # noqa: E402

OUT = os.path.join(ROOT, "docs", "images")
BROWSERS = [
    r"C:\Program Files\Google\Chrome\Application\chrome.exe",
    r"C:\Program Files (x86)\Google\Chrome\Application\chrome.exe",
    r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
    r"C:\Program Files\Microsoft\Edge\Application\msedge.exe",
]
CSS = re.search(r"<style>(.*?)</style>", R.TEMPLATE, re.S).group(1)
FONTS = '<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Arimo:wght@400;700&family=Inter:wght@400;650;800&display=swap">'

# our minimap icon (LibDBIcon draws it on the minimap ring; the mock doesn't)
ICON_ANGLE = 225


def minimap_icon():
    import math
    a = math.radians(ICON_ANGLE)
    x = R.MM_CX + math.cos(a) * (R.MM_R + 10) - 15
    y = R.MM_CY - math.sin(a) * (R.MM_R + 10) - 15
    return ('<div class="r" style="left:%.0fpx;top:%.0fpx;width:30px;height:30px;border-radius:50%%;'
            'background:radial-gradient(circle at 40%% 35%%,#e8d3a0,#a88b4c 60%%,#4d3d1c);'
            'box-shadow:0 0 0 3px #2a2418,0 0 0 4px #8b7a52,0 2px 5px #000a;display:flex;align-items:center;'
            'justify-content:center;font-size:17px;color:#3d2f12">⌖</div>' % (x, y))


def shot_html(cap, x, y, w, h, icon=True):
    screen = '<div class="world"></div>' + cap["minimap"] + (minimap_icon() if icon else "") + cap["screen"]
    return ("<!doctype html><meta charset='utf-8'>" + FONTS + "<style>" + CSS +
            "body{margin:0;padding:0;background:#121015} .shot{position:relative;width:%dpx;height:%dpx;overflow:hidden}"
            "</style><div class='shot'><div class='screen' style='transform:translate(-%dpx,-%dpx)'>%s</div></div>"
            % (w, h, x, y, screen))


def browser():
    for b in BROWSERS:
        if os.path.exists(b):
            return b
    sys.exit("Needs Chrome or Edge for the screenshots.")


def photo(page, out, w, h, scale=2):
    with tempfile.NamedTemporaryFile("w", suffix=".html", delete=False, encoding="utf-8") as f:
        f.write(page)
        path = f.name
    try:
        subprocess.run([browser(), "--headless=new", "--disable-gpu", "--hide-scrollbars", "--no-first-run",
                        "--window-size=%d,%d" % (w, h), "--force-device-scale-factor=%d" % scale,
                        "--virtual-time-budget=6000", "--screenshot=" + out, "file:///" + path.replace("\\", "/")],
                       check=True, capture_output=True, timeout=120)
    finally:
        os.unlink(path)
    print("wrote", os.path.relpath(out, ROOT))


def window_crop(cap, lua=None, frame="SF.UI.frame"):
    """From the window's left edge to the screen's right edge, top of screen to window bottom."""
    rect = cap["win"]
    if lua is not None and frame != "SF.UI.frame":
        fid = lua.eval(frame + "._id")
        rect = next(e for e in R.to_py(lua.eval("DumpUI()")) if e["id"] == fid)
    x = max(0, int(rect["l"]) - 16)
    h = min(R.SCREEN_H, int(R.SCREEN_H - rect["b"]) + 16)
    return x, 0, R.SCREEN_W - x, h


def banner(cap):
    x, y, w, h = window_crop(cap)
    inner = shot_html(cap, x, y, w, h)
    inner = inner.split("<div class='shot'>", 1)[1].rsplit("</div>", 1)[0]
    page = ("<!doctype html><meta charset='utf-8'>" + FONTS + "<style>" + CSS + """
body{margin:0;padding:0;background:#121015}
.b{position:relative;width:1280px;height:620px;overflow:hidden;font-family:Inter,system-ui,sans-serif;
  background:radial-gradient(90% 120% at 0% 0%,#2a2233 0,#15121a 55%,#0f0d12 100%)}
.b:before{content:"";position:absolute;inset:0;background:
  radial-gradient(40% 60% at 85% 40%,#e2b54922,transparent 70%),
  repeating-linear-gradient(115deg,#ffffff05 0 2px,transparent 2px 22px)}
.t{position:absolute;left:72px;top:150px;width:560px;color:#efe8f4}
.t .k{font-size:15px;letter-spacing:.22em;text-transform:uppercase;color:#e2b549;font-weight:650}
.t h1{font-size:76px;line-height:1;margin:14px 0 18px;font-weight:800;letter-spacing:-.02em}
.t p{font-size:22px;line-height:1.45;color:#b9b0c3;margin:0}
.t .pills{display:flex;gap:10px;margin-top:30px;flex-wrap:wrap}
.t .pills span{border:1px solid #4a3d5c;border-radius:999px;padding:6px 14px;font-size:15px;color:#d9d0e3;background:#1c1824}
.f{position:absolute;right:90px;top:30px;width:@W@px;height:@H@px;overflow:hidden;border-radius:14px;
  box-shadow:0 30px 80px #000c,0 0 0 1px #3a3144;transform:scale(@S@);transform-origin:top right}
</style>
<div class="b">
  <div class="t">
    <div class="k">World of Warcraft addon &middot; TUG guide</div>
    <h1>Stigfinnaren</h1>
    <p>The leveling route that follows you. It knows what you have done, picks the fastest order, and plays well with friends.</p>
    <div class="pills"><span>No clicks</span><span>Smart route</span><span>Group leveling</span><span>Auto quests</span></div>
  </div>
  <div class="f">@INNER@</div>
</div>""")
    page = (page.replace("@W@", str(w)).replace("@H@", str(h))
                .replace("@S@", "%.3f" % min(1.0, 560.0 / h)).replace("@INNER@", inner))
    return page


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--wow", default=DEFAULT_WOW)
    args = ap.parse_args()
    tug = tug_files(args.wow, "Alliance")
    if not tug:
        sys.exit("Cannot find the TUG guide under " + args.wow)
    R.load_names(args.wow)
    os.makedirs(OUT, exist_ok=True)

    # solo, with a quest item for the current step so the action buttons show
    s = R.solo(tug)
    s.execute("""
      local cur = SF.result.current
      local qid = cur and cur.quests[1] and cur.quests[1].id
      if qid then QFIELDS[qid] = { sourceItemId = 7001 } end
      ITEMS[7001] = 3; USABLE[7001] = 'Use'
      SF.Game.ClearQuestieCache(); SF.Replan(); RunTimers()
      if SF.Map.target then SF.Map.UpdateArrow() end
    """)
    solo_cap = R.capture(s)
    photo(banner(solo_cap), os.path.join(OUT, "banner.png"), 1280, 620)
    x, y, w, h = window_crop(solo_cap)
    photo(shot_html(solo_cap, x, y, w, h), os.path.join(OUT, "window.png"), w, h)
    photo(shot_html(solo_cap, 0, 0, R.SCREEN_W, R.SCREEN_H), os.path.join(OUT, "screen.png"), R.SCREEN_W, R.SCREEN_H)

    # one-line mode
    s.execute("SF.UI.SetCompact(true); SF.UI.Render(); RunTimers()")
    comp = R.capture(s)
    x, y, w, h = window_crop(comp, s, "SF.UI.compact")
    photo(shot_html(comp, x, y, w, max(h, 230)), os.path.join(OUT, "compact.png"), w, max(h, 230))

    # the first-time setup: your addons, and who does what (EllesmereUI sells and repairs too)
    s.execute("""
      SF.UI.SetCompact(false); SF.UI.Render()
      for _, n in ipairs({ 'Guidelime', 'GuideLime_TUGs_Forever', 'Questie', 'AllClassPlan', 'EllesmereUI',
                           'EllesmereUIQoL', 'OneForAll' }) do LOADED[n] = true end
      EllesmereUIDB = {}; OneForAllDB = { qol = {} }
      SF.Map.arrow:Hide(); if StigfinnarenButtons then StigfinnarenButtons:Hide() end
      SF.Setup.Open(1); RunTimers()
    """)
    for n, name in ((1, "setup-addons.png"), (2, "setup-settings.png"), (3, "setup-jobs.png")):
        s.execute("SF.Setup.Open(%d)" % n)
        cap = R.capture(s)
        fid = s.eval("SF.Setup.frame._id")
        rect = next(e for e in R.to_py(s.eval("DumpUI()")) if e["id"] == fid)
        x, y = int(rect["l"]) - 20, int(R.SCREEN_H - rect["t"]) - 20
        w, h = int(rect["r"] - rect["l"]) + 40, int(rect["t"] - rect["b"]) + 40
        photo(shot_html(cap, x, y, w, h, icon=False), os.path.join(OUT, name), w, h)

    # your other addons: a gear hunt on the route, a better chest in the bags, talent points to spend
    s.execute("""
      SF.Setup.frame:Hide()
      for _, n in ipairs({ 'GearQuestForever', 'OneForAll', 'AllClassPlan', 'Attune' }) do LOADED[n] = true end
      OneForAll = OneForAll or {}; OneForAllDB = OneForAllDB or { qol = {} }
      OneForAll.DUNGEONS = { { name = 'The Deadmines', level = '17-26', territory = 'Alliance' } }
      AllClassPlanDB = { plan = 'prot' }
      OLD = '|cffffffff|Hitem:7001::::|h[Rough Leather Vest]|h|r'
      NEW = '|cff1eff00|Hitem:7002::::|h[Stitched Vest]|h|r'
      local q = SF.result.upcoming[2] and SF.result.upcoming[2].quests[1]
      GQ = { Data = { GetEntryById = function(self, id) return id == 5 and { itemName = 'Sturdy Belt', quest = q and q.id } or nil end,
                      RewardQuestId = function(self, e) return e.quest end },
             Compare = { ScoreItemLinkStats = function(self, l) return ({ [OLD] = 10, [NEW] = 13 })[l] or 0 end },
             Equip = { CanPlayerEquipNow = function() return true end } }
      GearQuestForeverCharDB = { hunts = { [5] = {} } }
      ITEMINFO[OLD] = { name = 'Rough Leather Vest', equipLoc = 'INVTYPE_CHEST' }
      ITEMINFO[NEW] = { name = 'Stitched Vest', equipLoc = 'INVTYPE_CHEST' }
      EQUIPPED = { [5] = OLD }
      BAGS[0][3] = { 2, NEW, 1 }
      TALENTPOINTS = 1
      SF.Insights.upgradesDirty = true
      NOW = NOW + 60
      SF.Game.ClearQuestieCache(); SF.Replan(); RunTimers()
      SF.UI.frame:ClearAllPoints(); SF.UI.frame:SetPoint('TOPLEFT', UIParent, 'TOPLEFT', 40, -20)
    """)
    cap = R.capture(s)
    r = cap["win"]
    x, y = max(0, int(r["l"]) - 16), max(0, int(R.SCREEN_H - r["t"]) - 16)
    w, h = int(r["r"] - r["l"]) + 32, int(r["t"] - r["b"]) + 32
    photo(shot_html(cap, x, y, w, h), os.path.join(OUT, "addons.png"), w, h)
    if "Upgrade in your bags" not in cap["screen"] or "Gear" not in cap["screen"]:
        print("note: the upgrade card or the addons panel did not show in addons.png")

    # dungeon focus (Attune) with its own route, and the quest search open
    s.execute("""
      TALENTPOINTS = 0
      BAGS[0][3] = nil; SF.Insights.upgradesDirty = true
      local ids = {}
      for _, st in ipairs(SF.sync.queue) do
        for _, q in ipairs(st.todoQuests or {}) do
          if st.kind == 'accept' and #ids < 3 and not (q.after and #q.after > 0) then ids[#ids + 1] = q.id end
        end
      end
      QFIELDS[40610] = { name = 'Oh Brother. . .', questLevel = 20, zoneOrSort = 1581, objectives = { {} } }
      QFIELDS[40611] = { name = 'Underground Assault', questLevel = 20 }
      local steps = {}
      for _, id in ipairs(ids) do steps[#steps + 1] = { ID_ATTUNE = 1, ID_WOWHEAD = id, TYPE = 'Pick Up', LOCATION = 'Westfall' } end
      steps[#steps + 1] = { ID_ATTUNE = 1, ID_WOWHEAD = 40610, TYPE = 'Pick Up', LOCATION = 'Westfall' }
      steps[#steps + 1] = { ID_ATTUNE = 1, ID_WOWHEAD = 40611, TYPE = 'Pick Up', LOCATION = 'Westfall' }
      AttuneLang = { DUNGEONS = 'Dungeons' }
      Attune_Data = { attunes = { { ID = 1, NAME = 'The Deadmines', GROUP = 'Dungeons', FACTION = 'Alliance', LEVELS = '17-26' } },
                      steps = steps }
      SF.Insights.ResetAttune()
      SF.UI.onDismiss(40500)                -- no class quest card here
      StigfinnarenDB.rows = 4
      SF.SetFocus('The Deadmines'); RunTimers()
      SF.Search.index = nil
      RunTimers()
    """)
    cap = R.capture(s)
    r = cap["win"]
    x, y = max(0, int(r["l"]) - 16), max(0, int(R.SCREEN_H - r["t"]) - 16)
    w, h = int(r["r"] - r["l"]) + 32, int(r["t"] - r["b"]) + 32
    photo(shot_html(cap, x, y, w, h), os.path.join(OUT, "focus.png"), w, h)
    if "Deadmines" not in cap["screen"]:
        print("note: the route tabs did not show in focus.png")
    s.execute("SF.UI.CloseSearch(); SF.SetFocus(nil); StigfinnarenDB.rows = nil; RunTimers()")

    # Later asks first: when the quest comes back, or save it for a group
    s.execute("""
      StigfinnarenDB.rows = 4
      SF.Refresh(); RunTimers()
      SF.UI.card.later:GetScript('OnClick')(SF.UI.card.later)
    """)
    cap = R.capture(s)
    r = cap["win"]
    x, y = max(0, int(r["l"]) - 16), max(0, int(R.SCREEN_H - r["t"]) - 16)
    w, h = int(r["r"] - r["l"]) + 32, int(r["t"] - r["b"]) + 32
    photo(shot_html(cap, x, y, w, h), os.path.join(OUT, "later.png"), w, h)
    s.execute("SF.UI.CloseAsk(); StigfinnarenDB.rows = nil; RunTimers()")

    # group: the catch-up question, then the route after "Yes"
    asked, ras_after, kal_after, players = R.group(tug)
    for name, cap in (("group-question.png", asked), ("group-catchup.png", ras_after)):
        x, y, w, h = window_crop(cap)
        photo(shot_html(cap, x, y, w, h), os.path.join(OUT, name), w, h)

    # group split up: Kalle runs off, gets the "meet the group" card
    kal = players["Kalle"]
    kal.execute("PLAYER.x = 0.98; PLAYER.y = 0.05; SF.Refresh(); RunTimers()")
    R.pump(players)
    for lua in players.values():
        lua.execute("SF.Refresh(); RunTimers()")
    R.pump(players)
    kal.execute("SF.Replan(); RunTimers(); if SF.Map.target then SF.Map.UpdateArrow() end")
    R.game_bar(kal)
    meet = R.capture(kal)
    shown = "Meet the group" in meet["screen"]
    x, y, w, h = window_crop(meet)
    photo(shot_html(meet, x, y, w, h), os.path.join(OUT, "group-meet.png"), w, h)
    if not shown:
        print("note: the meet-up card did not show in group-meet.png")

    # split group: Rasmus is a part ahead, Kalle on another continent; Rasmus is asked to wait
    sp = R.split(tug)
    x, y, w, h = window_crop(sp)
    photo(shot_html(sp, x, y, w, h), os.path.join(OUT, "group-split.png"), w, h)
    if "still on" not in sp["screen"]:
        print("note: the wait card did not show in group-split.png")


if __name__ == "__main__":
    main()
