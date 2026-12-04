# Handoff
Updated: 2026-12-05T03:20+01:00
Writer: Claude; repo: C:\Users\Rasmus\Documents\EgnaWowAddons (git, branch main, code commit 91b4301 pushed)
Status: b14ce9e pushed (all work); clean tree; ALL TESTS OK; not seen in game

## Latest request and current task
03:05 user: how to test really well without playing WoW, and what about releasing on
CurseForge? Answered (no code). Proposed, awaiting go-ahead: (1) static checks in CI - Lua 5.4
parse / luacheck with WoW globals (catches bad escapes like the logo bug), every API call and
texture path checked against Classic Era lists, strict mock (unknown fields error); (2) a
full-guide simulation bot (level 1->60 in the mock, invariants, timing); (3) in-game
`/sf selftest` + ~15 min smoke checklist; (4) release: LICENSE, .pkgmeta (exclude tests/tools/
docs/mockup/handoff/memory/PLAN), BigWigs packager GitHub Action on tags -> CurseForge (+Wago),
TOC fields (X-Curse-Project-ID, @project-version@), beta channel first. Repo has none of these yet.
Caveats: depends on TUG + Guidelime (never bundle TUG text; check TUG's terms).

02:40 user: Later is a black box; make it two-step with an explanation; and "skip 5 steps is
just an example - the addon must work out when it's good to do it again". Built (uncommitted,
ALL TESTS OK, installed, not seen in game):
- Later (Now card / Next row) opens UI.secAsk (a section under Now, in the stack) via
  UI.AskLater: title "Later: <quest>", Skip for now (primary) + text, second choice by
  UI.laterKind (Main): group "Save for a group" / session "Not today" / added "Remove it" /
  focus "Out of the focus" -> old UI.onLater; Cancel. Closes when its step leaves the route.
- SF.Comeback(step) (Main, uses lastRoute/lastStart saved in plan): first step at least
  SF.COMEBACK_GAP 3 steps on whose point is within SF.COMEBACK_YD 200 of the quest -> waits for
  the step before it ("why near"); else the last step of the same TUG part ("part"); else
  fallback count UI.POSTPONE_STEPS 5 via SF.doneCount. StigfinnarenChar.postpone[id] =
  { after = key, at }. postponed() releases when that step is done/skipped/gone or the quest
  is done; Sync questState skips postponed quests with reason "Later" (not in Skipped list).
- Later list notes: "back in N steps" / "for a group" / "not today"; Do now clears postpone.
- Mock note: unknown frame fields return functions in the mock, so state lives in UI.laterBack.
- Test 24e later_ask_test; 24d focus test clicks the ask's second button. README Later section
  + docs/images/later.png (new scenario in tools/make_readme_images.py).

01:15 user: "easy to remove quests from focus?" + "raw UX/UI review, more good looking and cooler".
Built (uncommitted, ALL TESTS OK, installed, not seen in game):
- Later on the focus tab -> StigfinnarenChar.focusSkip[id] (out of the focus, TUG untouched;
  later[] not set); skipping a quest focus's own quest ends the focus; reset on new focus.
  onLater checks focus before the `added` branch. Test in 24d. README line.
- Look: fade()/paintFade() helpers (alpha strips); window shadow (3 black rings) + light fade
  at top; title gold glow + gold line fading right (UI.titleLine); magnifier moved right next
  to "-", round status dot (pill.tga); logo path bug fixed (single backslashes made it
  "InterfaceIcons..." = missing texture in game); NOW label gold; Now glow = fade 0.20->0
  over 64 px (UI.NOW_GLOW), tint 0.06; Next verbs gray (UI.MutedVerb), meta "~2 150 xp 1m"
  (xp lilac); compact bar accent + glow in quest color, verb gray, distance in C.info;
  suggestion cards gold accent bar + faint top fade.
01:45 user "do it" on the 5 review points. Done (uncommitted, ALL TESTS OK, installed):
stats with no number say "measuring..." (UI.MEASURING, muted, 10 pt); footer links only when
count > 0 (or that drawer is open), footer hidden when none + 12 px bottom room for the grip;
Next rows: quest color as a dot (row.dot, pill.tga) + name tinted 40 % toward it (tests now
read row.dot._color); "Checks off by itself" hidden; "Level solo" is a muted text link (pill
parts hidden, gold on hover). Next: user feedback, then ask to commit/push.

00:30 user: "focus on any quest?" Built (uncommitted, ALL TESTS OK, installed, not in game):
StigfinnarenChar.focusQuest (id) next to focus (name). SF.FocusChain(id) = quest + undone
prereqs (MissingPre, any-group: in-log or first; depth Search.CHAIN_DEPTH). focusQuests() uses it
(zones from QuestDungeonZone). SF.SetFocus(name, questId, note), SF.FocusQuest(id). Focus ends
by itself when the quest is done (syncWithSpeed prints "Focus done: X"). Search rows 20 px with a
"Focus" pill (UI.onSearchFocus; hidden for done quests). `/sf focus <text>`: dungeon first, else
first quest match. Added quests that are also in the focus count as focus (on both tabs).
Test 24d extended; README "Focus on any quest" + commands. Not yet built: solo dungeon card.

00:05 user asked: how do you set a focus (click a search result?) and do suggestions help if
you missed a dungeon's quests? Answered (no code): focus = `/sf focus <name>` or click the
Dungeon line in Good to know; search only adds the quest + its prereqs (no focus). Missed
quests: focus route already pulls in all of Attune's quests for that dungeon (incl. ones not in
TUG); but solo there is no suggestion card (dungeon card needs I.DUNGEON_GROUP 3). Proposed:
"Focus" on dungeon search rows + a solo card "N <dungeon> quests left - Focus". Awaiting choice.

23:55 user: Now card should stand out in color. Done (uncommitted, tests OK, installed): card
tinted in the quest color (card.tint alpha UI.NOW_TINT 0.08, top band card.glow UI.NOW_GLOW 0.10,
40 px), border = quest color x0.7, accent bar 4 px, verb line at 0.9 of quest color.

23:40 user: "now ska bli tydligare". Done (uncommitted, ALL TESTS OK, installed, not in game):
Now card = small verb line (UI.SplitLabel: TAKE QUEST / HAND IN / DO QUEST / NEXT STEP, in a
dimmed quest color), quest name 15 pt below, distance big on the right (card.dist, no distance
chip), line "NPC - Zone" (UI.NpcFor via Questie startedBy/finishedBy + Npc name, zone from
inf.point.map; "Taken early for X" appended when relevant; UI.NowWhere), route reasons as last
muted chips, "Checks off by itself" muted. Mock: generic NPC names. Test checks verb/dist/where.

23:10 user: "Vi kan göra det snyggare!" Done (uncommitted, ALL TESTS OK, installed, not seen in
game): laterButton is now a rounded pill (pillParts, hover via vertex color; primary=gold for
Done / Yes / Add to route); stats row without boxes (thin dividers, 13 pt values); title logo
INV_Misc_Map02; Next header meta "N steps · ~M" (UI.nextMeta, sum of info.secs); footer links
muted (Later purple only when > 0). Renderer skips HIGHLIGHT layers. Images regenerated.
Next: user feedback, then ask to commit/push everything since 91b4301 (incl. new Search.lua,
docs/images/focus.png).

22:30 user said go on the UX redesign + "more modern" look. Built (uncommitted, ALL TESTS OK,
installed, not seen in game): Focus section removed -> route tabs UI.secTabs (UI.tabTug,
UI.tabFocus "The Deadmines 0/5", UI.focusStop x) over Now, shown only with a focus; tab = route
(SF.SetFocusRoute); tab tooltip lists the dungeon's quests (done / needs X first / inside).
Next row meta shows "inside X" for no-place steps. Search is a dropdown (HIGH strata, over the
window, closes after a pick). Good to know folded by default (addonsCollapsed ~= false).
Theme: UI.THEME T (slate bg/surfaces, neutral borders, flat buttons), SF.color text/muted/line/
border/gold updated, Now card left accent bar in quest color, title font Friz (no Morpheus).
Section order: level, group, tabs, Now, Next, Suggestions, Good to know, footer. Renderer:
capture runs tickers so the done-flash fades. Images regenerated. Next: user feedback / commit.

21:10 user: UX getting cluttered; a list above Now and one under is confusing; which belongs to
Now; are TUG and Focus both shown? Answered (no code): Next = active route's next steps; the
Focus list above Now is a checklist that duplicates Next when Focus is on. Proposed redesign:
tabs [TUG | Deadmines 2/5] above Now (tab only with a focus) replacing the Focus section; Next
shows the active tab's steps with notes (inside X, needs X first); search as a dropdown over the
window; Good to know folded by default; fixed section order. Awaiting go-ahead.

20:00-21:00 built (user asked): quest search + dungeon focus as its own route.
- Search.lua (new, in toc after ClassQuests): S.Find (name part or id, starts-with then level
  closeness, S.ForYou race/class filter), S.Chain (prereqs first, Game.MissingPre), S.After.
  Index built once (S.index). Main: SF.AddQuest (adds chain to StigfinnarenChar.added),
  SF.SearchQuests (note done/added/on your route/in your log, dungeon name), `/sf add <q>`.
  UI: magnifier button in title (UI.searchBtn), secSearch with EditBox + 6 rows, UI.OpenSearch/
  CloseSearch/RunSearch; Enter adds first, Esc closes.
- Added steps: QA gets q.after (Search.After); steps with no map point go last (first inside an
  instance) with reason "inside <dungeon>"; same-quest later steps move after them.
- Focus: SF.FocusRoute() "focus"(default)/"tug" (StigfinnarenChar.focusRoute, reset on new focus);
  Focus route = FocusFirst(..., only=true) + focus extras (Attune quests not in TUG, s.focus);
  TUG route excludes focus extras. focusList() -> UI secFocus above Now: header (count, Focus|TUG
  switch, x stop, click folds: StigfinnarenDB.focusCollapsed), 8 rows Take/Do/Hand in + yd /
  inside X / needs X first; click = arrow goal "focus:<id>". Good-to-know no longer has a focus line.
- User question 20:40: "we run past a '?' - why not hand it in now? is that data in TUG?" TUG has
  only the order, no reason. Built: Router o.ready(step) (turnin, all quests complete in log; in a
  group only if you're the only needer): ready steps cost nothing for TUG order (info.ready), and
  ready hand-ins beyond the 25-step window whose NPC is within R.DETOUR of you/the route are pulled
  in (reason "ready to hand in"); follow-ups still after them. Random test 120/120.
- Tests: 24b focus section/switch/collapse/stop, 24c, 24d search/add/chain/dungeon/focus extras,
  router ready test. README: Find a quest, Focus on a dungeon (+docs/images/focus.png), order
  bullet, commands. Renderer: UI-Searchbox-Icon glyph.

19:15 user disliked "From your addons": renamed to "Good to know" (UI label, Options, README, comments); tests OK, images regenerated, installed.
18:40 user: "build all (suggestion ideas) BUT Later/Yes/No/Done haven't worked well; Fly to stays
after landing - waiting for everyone?" Yes in a group: sticky-done/Later steps stayed because a
friend still needed them (shared queue needers). Fixed: GP.OnlyTheirs(step, view, me, Game, later)
now covers any non-"do" step (fly, hearth, Done) and "do" steps you said Later to; Main hides them
when no quests / said Later / within 60 yd; chip "Kalle still has: Fly to X". Test 15c extended.
Yes/No: no bug found in code; ask user for a concrete case.
Suggestions built: SF.RankSuggestions (SF.SUGG_PRIO, stable, "N yd, ~M min." from card.point),
UI 6 card slots, 3 shown + "+N more"/"Show less" (UI.suggMore), button row Go/Add to route/Later;
Map.SetGoal/M.goal (arrow override, cleared on arrival or second Go, or card gone);
StigfinnarenChar.added -> addedSteps() synthetic QA/QC/QT steps (guide "Added by you") as Router
extras with `always` (reason "you added it"); Later on an added step removes it. Test 24c.
README + addons.png updated. 19:05 user idea: search any quest (e.g. from Attune) and add a
dungeon's quests to the route - answered: good fit on top of "added"; needs prerequisite order
(q.after from Questie pre-quests); awaiting go-ahead.

18:00 user: QoL ideas "all exist already"; improve Suggestions? Group Now/order better now? Unclear
when you handed in your part of the Now quest but it stays as Now because the friend hasn't.
Built (uncommitted): Group.lua `GP.OnlyTheirs(step, view, me, Game)` (accept/turnin, me not a
needer, no QA of mine to share); Main plan(): such steps within THEIRS_HERE=60 yd drop out of
my displayed route (shared order + plan sent unchanged; planner's prevFirst = `lastRouteFirst`
= unfiltered first step), Now card gets gray chip "Kalle still hands in X (yours is done)"
(info.theirs, UI chips). Test 15c (two clients) + OnlyTheirs pure cases. README group paragraph.
Group order: planner uses the same steadier Router (prevOrder), followers follow its plan.
Suggestions: improvement ideas offered to user, nothing built; awaiting choice.

17:45 user: "more QoL we can add?" Answered with a list of ideas (target macro for the Do step, quest-log-full warning, bag-space/vendor-on-route, corpse run vs spirit healer, elite/group-quest warning, flight landing timer, keybinds for Done/Later/quest item); awaiting which to build. No code change.

User (Swedish; addon text English): "we don't make use of AllClassPlan and the other addons - a
small window under Suggestions? And Stigfinnaren must be resizable", plus: a better item in the
bags (GearQuest) shows in Suggestions; use Attune to focus on one dungeon's quests; "use all my
addons more and show more". Built (below). Next: in-game checks; ideas for the other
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
- Both slices are committed (91b4301) and pushed.
- In-game checks: resize grip, upgrade card equips, `/sf focus deadmines`.
- Known limits: split group part = first todo step's guide; a focus step may pull a
  multi-quest turn-in early.
