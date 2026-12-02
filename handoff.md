# Handoff
Updated: 2026-12-02T21:45+01:00
Writer: Claude; repo: C:\Users\Rasmus\Documents\EgnaWowAddons (git, branch main)
Status: completed slice - Getting started + arrow picture fix committed and pushed to origin/main; NOT yet tried in WoW

## Latest request and current task
User: "What else can we do for speed and QoL? Everything must be in English", then
"Do them all" to the 8 proposed ideas. Both done offline. Then (19:30) "Do we have an
addon menu? And an icon where the others are by the minimap" -> built: Options.lua
(page under Esc > Options > AddOns, 11 switches + reset/hidden-suggestions buttons,
/sf options) and MinimapIcon.lua (LibDBIcon via LibStub, own button fallback; left =
window, Shift = compact, right = options; /sf minimap). Main's SF.SetOption is the one
setter for slash, page and icon. 19:40 tests ALL TESTS OK (new section 20).
19:45 user said "Commit": committed on new branch `stigfinnaren-english-qol` (made from
main 3761cc0, not pushed, no remote). 19:50 user said "Yes": main fast-forwarded to
307e9ce and checked out. Only this handoff edit is uncommitted.
20:10 pushed: remote origin = https://github.com/HappyfaceZzZ/Stigfinnaren.git ;
main (5876d6c, incl. a handoff-only commit after 307e9ce) pushed and tracks origin/main.

Latest (20:15-21:00): "Lets do an awesome readme with some nice pics" -> done, uncommitted:
- README.md rewritten: banner, badges, why, tour (window/screen/compact/group pics),
  speed-helper table, mermaid flow, install, commands, key bindings, development, credits.
- tools/make_readme_images.py (new): renders scenes with tests/render_ui.py and photographs
  them with headless Chrome/Edge into docs/images/ (banner, window, screen, compact,
  group-question, group-catchup, group-meet; 2x scale). Fake minimap icon drawn there.
- tests/render_ui.py: icons for item/target buttons, RIMS, str(tex).
- !Stigfinnaren/Buttons.lua: default button position TOP -215 (was -160, overlapped the
  arrow's text - seen in screen.png).
- 21:00 `python tests/run_tests.py` -> ALL TESTS OK.
21:05 user said "Yes": committed 4a814c6 and pushed to origin/main. Only this handoff edit is uncommitted.

21:15 user asked (Swedish) how a guide is chosen / can it be automatic -> answered: it already is (Sync.SelectGuides: all TUG parts, faction filter, start zones by race or own progress, steps filtered by [A ...]; Sync.Run picks current step across parts by game state). No code change.

21:20 user asked if README has a how-to; 21:25 "yes add it" + "doesn't the arrow point the wrong way?":
- README: new "Getting started" (7 steps) after "Why". Uncommitted.
- Arrow: addon math is RIGHT (checked against installed Guidelime/Libs/HereBeDragons-2.0.lua:
  GetWorldVector = ccw from north like GetPlayerFacing; Map.lua SetRotation(angle - facing)).
  The FAKE WoW (tests/wow_mock.lua HBD:GetWorldVector) had north/south flipped, so README
  pictures showed the arrow wrong. Fixed the mock; new test in run_tests.py "the arrow points
  the right way" (ahead/left/right/behind/turned). Pictures + mockup/riktig.html regenerated.
- 21:40 tests ALL TESTS OK. 21:50 user said "Commit and push": done (see git log).

## Repository state
- main at 307e9ce (= branch `stigfinnaren-english-qol`, merged, can be deleted) has:
  translation (all addon .lua + toc, README, tests, render_ui, riktig.html, install.ps1
  replacing installera.ps1 via git rm) and new files `!Stigfinnaren/Auto.lua`,
  `Buttons.lua`, `Clock.lua`, `Bindings.xml`, `Options.lua`, `MinimapIcon.lua`, edits in Main, UI, Game,
  Group, Speed, Parser, Core, toc, tests/wow_mock.lua, tests/run_tests.py, README, memory.md.
- Artifact (real render) https://claude.ai/artifact/7dZCZxoKGt8zFYPTgqx656 v4 (English;
  new features don't show in its scenes, so not republished).

## Implemented and verified
- Auto.lua: auto accept (only quests in the route's queue/join list), auto hand-in
  (any TUG quest), gossip + greeting frames, Shift pauses; rewards: usable ilvl upgrade
  -> left to player with a chat hint, else highest sell price; TAXIMAP_OPENED flies to
  step.fly; MERCHANT_SHOW sells grays + repairs; bag warning (<=3 free) + now-card chip.
- Buttons.lua: secure item button (Questie sourceItemId/requiredSourceItems you carry
  with a Use effect, current + 3 next steps) and target button (/target from [TAR] tag,
  else first unfinished kill objective, else a mob that drops the objective item).
  Out-of-combat updates only. Bindings.xml: window, Later, item, target.
- Clock.lua + Main: time per quest while active (moved/progress in last 120 s, not afk,
  not on taxi), stored at QUEST_TURNED_IN; Speed.Value uses it instead of the estimate.
- Group: zone name in S message (field 8); GP.Meet -> "Meet the group" card; member row
  shows zone. Done step: PlaySound(878) + gold flash on the now card.
- /sf auto, fly, vendor, buttons, sound toggles; /sf pace shows measured quest count.
- 19:05 `python tests/run_tests.py` -> ALL TESTS OK (new sections 18 pure, 19 fake WoW).
  `python tests/render_ui.py` clean.

## Remaining and next action
- Unverifiable offline (check in game): C_GossipInfo.SelectActive/AvailableQuest taking
  questID on this client, GetQuestItemInfo isUsable, TakeTaxiNode/UseContainerItem
  behaviour, secure button clicks with key bindings (RegisterForClicks AnyUp+AnyDown may
  fire twice), Questie fields sourceItemId/requiredSourceItems/npcDrops, PlaySound id.
  Plus the older list: prereq data, run-back estimate, QuestLogPushQuest, fonts/icons,
  TGA loading, message throttling, EllesmereUIDataBars vs MainMenuExpBar.
- Also unverified in game: Settings.OpenToCategory with the category id on this client,
  UICheckButtonTemplate/UIPanelButtonTemplate look, whether EllesmereUIMinimap collects
  the LibDBIcon button (LibStub picks the newest LibDBIcon loaded by Guidelime/Questie).
- PLAN.md and old hand-made mockups are still Swedish.
- Suggested commit: "README with pictures drawn from the addon; move buttons below arrow text".
