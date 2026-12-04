# Handoff
Updated: 2026-12-04T17:30+01:00
Writer: Claude; repo: C:\Users\Rasmus\Documents\EgnaWowAddons (git, branch main, HEAD e640a0b pushed)
Status: committed and pushed to origin/main (user asked 17:35)

## Latest request and current task
User (Swedish; addon text English): "we don't make use of AllClassPlan and the other addons - a
small window under Suggestions? And Stigfinnaren must be resizable", plus: a better item in the
bags (GearQuest) shows in Suggestions; use Attune to focus on one dungeon's quests; "use all my
addons more and show more". Built (below). Next: user decides on commit/push; ideas for the other
addons (Auctionator, Syndicator, GnomeSokerPengar, Questie, Leatrix, AllClassPlan profCache) were
listed to the user, none built.

## Uncommitted work (two slices)
1. **Steadier Now step** (earlier today): Router.lua R.TUG_YARDS 75 / R.SWITCH 400 / R.AT 100,
   inversions in total(), seeds incl. `o.prevOrder` (Main `lastOrder`). Tests: 0 jumps in 2206
   walking re-plans, TUG-order and brute-force checks.
2. **From your addons / upgrades / focus / resize:**
   - Insights.lua: `I.Panel` lines (gear hunts + where on route, dungeon / focus status,
     talents), `I.BagUpgrades` (GearQuest score vs weakest slot, 2H vs MH+OH, OneForAll
     fallback, min 3 %), `I.UpgradeCard`, `I.Upgrades` (20 s cache), `I.OpenHunts`,
     `I.ClassPlanSpec`, `I.Talents`.
   - Main.lua: options `addonPanel`, `upgrades` (`/sf panel`, `/sf upgrades`), char
     `upgradeIgnore`; `SF.FocusFirst` (focus quests first; quests with an undone prereq outside
     the focus held back), `SF.SetFocus`, `/sf focus <name|off>`; upgrade card Yes =
     EquipItemByName (not in combat), No = ignore item; `/sf reset` also resets size.
   - UI.lua: section secAddons (foldable), resize grip (width 280-600, Next rows 3-10), Ctrl+wheel
     scale 0.7-1.5, `UI.ApplySize`, `UI.ResizeTo`.
   - Tests 24b (bag upgrade cases, in-game card Yes/No, focus via /sf focus + panel line,
     FocusFirst ordering, resize drag/limits/reset). Mock: cursor, ctrl, scale, EquipItemByName,
     PlainText strips |H links. render_ui strips |H links.
   - README: Size paragraph, "From your addons" + upgrade section with docs/images/addons.png
     (new scenario in tools/make_readme_images.py), commands, talent tip. Images regenerated.

## Verified
`PYTHONIOENCODING=utf-8 python -W ignore tests/run_tests.py` -> ALL TESTS OK (17:25).
install.ps1 run. Nothing seen in game yet.

## Remaining and next action
- Ask user to commit + push both slices (suggested message: "Addons panel, bag upgrades,
  dungeon focus, resizable window; steadier Now step").
- In-game checks: resize grip, upgrade card equips, `/sf focus deadmines`.
- Known limits: split group part = first todo step's guide; a focus step may pull a
  multi-quest turn-in early.
