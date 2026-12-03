# Handoff
Updated: 2026-12-03T12:35+01:00
Writer: Claude; repo: C:\Users\Rasmus\Documents\EgnaWowAddons (git, branch main)
Status: completed slice - first-time setup built + installed (uncommitted on top of 5cde9d6); user testing in WoW

## Latest request and current task
08:10 user: NOW said "Take: Show of Force" (98407) at Lakeshire, no "!" on Deputy Feldon. Its prerequisite is
Encroaching Gnolls (244, TUG 20-22 RoL); after picking 22-23 Redridge the picker kept QA98407 (needed later) but
skipped QA244/QT244. User asked "not hardcoded? probably a sync bug". Fix (generic, from q.after = Questie
prerequisites): Sync.Collect (1) grows neededLater with the prerequisites of kept steps until nothing changes;
(2) safety net: a QA whose prerequisite is not completed, not in the log and has no todo hand-in anywhere in
the route is dropped from its step (step skipped if empty, reason "requires first: X"). Root cause: findBlocked
runs before the picker skip, so it counted the skipped hand-in as "coming". Tests in 29: no Take with a missing
prerequisite; a kept earlier Take keeps its prerequisite (synthetic chain). ALL TESTS OK, reinstalled.
08:15 everything committed locally as 5e3e0f3 (not pushed; origin is at 6160d89).
08:20 user in game after /reload: NOW is Selling Fish (127, Dockmaster Baren, Lakeshire, no prerequisite;
TUG takes it at the end of 20-22 and does it in 22-23). Confirmed correct, no code change.
08:25 user: world map shows pins 2-6 but no 1. Pin 1 (Selling Fish, Dockmaster Baren) sits at the player's
position, under the player arrow (Map.SetPins, HBD world pin). Explained; no code change.
08:40 user: NOW "Take: A Free Lunch" under "20-22 Ruins of Lordaeron&Deadmines" - can't find it, why Deadmines?
A Free Lunch (129): Darcy, Lakeshire inn (21.5, 44.3), handed in to Guard Parker; TUG accepts it at the end of
20-22 and hands it in during 22-23. Built UI.WhereText: a step from a part before the picked one shows
"Taken early for <picked part>" (tooltip keeps the source part). Test added, ALL TESTS OK, reinstalled.
09:00 user: can't take A Free Lunch at all ("sync again"). Cause unknown in game (completed elsewhere,
follow-up 130 done, or a Forever change). Added Game.QuestieDoable/QuestieWhy (QuestieDB.IsDoable /
IsDoableVerbose via QuestieLoader, pcall); Sync questState skips a QA Questie says isn't doable when no
prerequisite is missing (reason S.NOT_OFFERED). New /sf quest <id|name>: log, done, levels, missing
prerequisites, Questie's answer, step status per TUG part. Mock QuestieDB (NOT_DOABLE), tests, README row.
ALL TESTS OK, reinstalled. Waiting for the user's /sf quest 129 output if it still shows.
09:15 user: "2,1 levels ahead of TUG" at level 22.4 in 22-23 Redridge. Cause: Ahead used sync.current (first
todo step in TUG order = a step taken early in 20-22, early in that part, expected ~20.3). SF.AheadFrom(sync):
when that step's part is before the picked part, count from the picked part's start. Test, ALL TESTS OK,
reinstalled. User is roughly on track (~0.4 ahead).
09:20 user asked whether to follow the route or if it adds needless quests. Answered: follow it (TUG's own
quests; gray/slow ones skipped by Sync/Speed). No code change.
09:25 user thinks A Free Lunch had no "!" because too low level. Answered: level 15 is green at 22 (G.IsGray:
gray below 22-7=15), so not the client's gray rule; asked for /sf quest 129. It turns gray at 23.
09:45 user: instead of typing /sf quest, show it on hover; clicking the Now card should open the quest log with
the map. Built: SF.QuestInfo(id, full) (shared by /sf quest and tooltips); UI.Tooltip adds "Why this quest?"
(log/done/level, needs first, Questie's answer when not taken); card click (when not a share card) ->
UI.onOpenStep -> G.OpenQuest(id, point): quest log at the quest (log entries now store index;
QuestLog_SetSelection) then world map at point.map (ToggleWorldMap + SetMapID); skipped in combat.
Unverified in game: whether opening the Classic map closes the quest log panel. Mock: QuestLogFrame,
WorldMapFrame, ToggleWorldMap, ShowUIPanel, tooltip lines. Tests + README. ALL TESTS OK, reinstalled.
10:00 heading renamed "Why this quest?". README images regenerated (tools/make_readme_images.py; attune.png
unchanged). Committed and pushed to origin/main as 7564442.
10:20 user: arrow wrong for "Do: Assessing the Threat" (Mongrels 10/10 done, Poachers 0/6 left). Cause:
Locate objectivePoints used spawns of every objective, including finished ones. Fix: skip an objective whose
quest-log line is done, matched by name (Questie objective text, else Npc/Object/Item name); if nothing is
left, fall back to all. Test with a fake Game (verified it fails without the fix). ALL TESTS OK, reinstalled.
10:35 user unsure the minimap route line works. It does (you -> stop 1 -> stop 2...); the first leg was 51 yd
east and the next went west back through the player, so it looked like it came from behind. Map.RoutePoints
tags each dot with leg; SetRoute draws leg 1 bright (5 px, alpha 1), later legs faint (3 px, alpha 0.45).
Test, ALL TESTS OK, reinstalled.
10:55 user: NOW "Take: A Watchful Eye" 1497 yd away (Theocritus, Tower of Azora, Elwynn; TUG has
Dwarf/Gnome/NE take it in 20-22, hands it in at 26-27). Cause: picker kept earlier Takes needed by ANY later
part. Fix in Sync.Collect: neededLater only from the picked part (plus prerequisite closure); QA dropped by the
picker -> its QC/QT steps elsewhere are skipped unless in log, completed, or taken again later
("not taken (before the guide part you picked)"). Synthetic Collect test (A/B/C parts), verified it fails
without the orphan pass. ALL TESTS OK, reinstalled.
11:00 user asked if anything is hardcoded: grep of addon code for those quest names/ids found only comments
and colour values. Answered no.
11:25 user: NOW "Turn in: The Price of Shoes" 2316 yd away (Smith Argus, Goldshire; TUG hands it in on the way
to Westfall in 20-22, then Return to Verner back in Redridge). Correct per data but a long round trip. Built
Router.Defer (FAR 1000 yd): steps kept from before the picked part (Sync sets step.early) that are far from
you become extras (pulled in within DETOUR when the route passes); steps depending on them (same quest not
in log, or QA whose q.after waits) leave the plan until then. Wired in Main.plan when solo. Test. ALL TESTS
OK, reinstalled. Committed and pushed (see git log).
Uncommitted on top of 7564442 (Locate.lua, Map.lua, Sync.lua, run_tests.py, handoff.md).
Uncommitted on top of 5e3e0f3 (Game, Sync, Main, UI, README, tests, mock, handoff).

07:45 user asked whether order is right/optimized and whether quest state is read correctly. Answered from
code (Game.ScanLog + IsQuestFlaggedCompleted/GetQuestsCompleted; Router window 25 steps, take<do<turnin,
prereq handed in first, 100 yd switch threshold). No changes.

07:40 user: after picking 22-23 Redridge, NOW was "Do: Selling Fish" (not in log). Cause: TUG takes Redridge
quests at the end of 20-22 RoL; picking skipped those Take steps. Fix in Sync.Collect: earlier parts keep todo
steps whose quests the picked part (or later) still needs. Guide line shows the picked part's name. Test picks
22-23 Redridge and checks no orphan Do/Turn-in (verified it fails without the fix). ALL TESTS OK, reinstalled.
Uncommitted on top of 6160d89.

07:20 user in game: "Error in Refresh: Game.lua:393 attempt to compare local 's' (a secret number value)"
(GetUnitSpeed in combat) and Next list confusing (Raene's Cleansing chain, same name for every part). Fixed:
G.Plain (issecretvalue + pcall compare) on speed, facing, player world position; Sync.Part numbers same-name
chain parts "(part n)" in labels (TUG first-appearance order; reset with ClearQuestieCache); Next row tooltip
explains the green line (same area as the step above) and the right column (XP | time). Tests added,
ALL TESTS OK, reinstalled. Uncommitted on top of 6160d89.

07:00 user: clicking the loaded guide should list every guide to switch (it was stuck on RoL). Built: UI guide
line click -> UI.ToggleGuideMenu (DIALOG strata, 18 rows, mouse wheel, "Automatic (TUG order)" first);
SF.PickGuide(name) -> StigfinnarenChar.guideFrom -> store.guideFrom -> Sync.Collect marks todo steps of earlier
parts skip ("before the guide part you picked") unless their quests are in the log; result.picked; line says
(picked). Renderer now honors SetFrameStrata (mock stores _strata). Tests in 29, ALL TESTS OK, README,
reinstalled. Uncommitted on top of 6160d89.

06:35 /sf check from user: Arrow target none (NOW = Take: Bloodied Insignia, a RoL quest taken inside the
dungeon: no map position). Map.SetTarget now keeps a target without a point; the arrow shows the step name and
"no map position for this step". Test added, ALL TESTS OK, reinstalled. User's chat showed the old /sf class
text, so they had not /reloaded the 06:20 build. Uncommitted on top of 6160d89.

06:20 user: route picked TUG's 20-22 Ruins of Lordaeron&Deadmines (a dungeon run) instead of Ashenvale; wants to
see which guide is loaded; wants a question before a dungeon guide, also in a group. Built: G.QuestDungeonZone
(Questie zoneOrSort + ZoneDB.IsDungeonZone, unverified in game for Forever's custom quests), Sync skips dungeon
quests not taken unless StigfinnarenChar.dungeonRuns[zone] == true (reason S.DUNGEON_RUN, q.dungeon); card
"Run <dungeon>?" (ask, id dungeonrun) Yes/No; /sf class clears answers. Window level section: "Guide: <part>"
line with tooltip of nearby parts. Test 29 extended, ALL TESTS OK 06:15, README, reinstalled. Uncommitted on
top of 6160d89. Arrow still unexplained (no /sf check output yet).

05:50 user: solo should have a button in the addon. Added UI.soloBtn in the Group section ("Level solo" /
"Share the route"), shown whenever in a real party (G.InRealParty); section also shows when grouped without a
shared route (note line); header "on your own". Test 29 extended, ALL TESTS OK, README, reinstalled. Uncommitted.

05:35 user screenshot: Later on NOW did nothing (in a group, Later = "with friends" so the quest came back),
dungeon card said Deadmines while the route heads to Ruins of Lordaeron; user is grouped only socially.
Built: option solo ("Level on your own in a group", /sf solo; G.PartyNames returns {} and addon messages
are ignored), session notNow in Main+Sync (Later while grouped hides now; Do now clears), dungeon prefer
(route quests via Attune -> I.Dungeon prefer), chat hint on first group join, /sf check. Test section 29,
NCHECK 24, ALL TESTS OK 05:30, README, reinstalled. Uncommitted on top of 6160d89. Arrow still unexplained:
waiting for /sf check output.

05:10 user testing in game: "no arrow?" and "Later should close the card". Couldn't see WoW (computer-use
cannot grant Wow.exe). Code paths look right (Map.Refresh hides arrow with no target point / in instance /
hidden / arrow off; onDismiss + Replan redraws cards; Later on the NOW card moves to the next step).
Added /sf check (arrow + cards state) and debug prints in onLater/onDismiss; tests OK; reinstalled.
Uncommitted on top of 6160d89. Waiting for user's /sf check output and which card.

04:55 user: "uppdatera readme med allt detta! sen commit å push". README: recommended addons, Questie
tracker button, what stays on screen, OneForAll trainer, Attune picture (docs/images/attune.png, from the
mockup; not generated by make_readme_images). ALL TESTS OK 04:50. Committed and pushed to origin/main
(setup, Guidelime/Questie rules, reward weights, Attune, OneForAll bar) on top of 5cde9d6.

04:40 user: (1) setup button to turn Questie's tracker off; (2) AllClassPlan not needed, OneForAll's bar does it.
Done: Partners Questie tracker rule has fix (trackerEnabled=false + QuestieTracker:Update via env.questieTracker);
new OneForAll trainer rule (qol.infoBar + infoBarItems has "trainer"), recommended trainer owner = OneForAll then;
talents always Stigfinnaren; AllClassPlan rules kept (no fix, where = turn it off under AddOns). Setup: OneForAll
recommended, AllClassPlan kind "notneeded" (only when installed). Tests 25/26 updated, ALL TESTS OK 04:35,
README + images regenerated, reinstalled. OneForAll bar has no talent-point count (only opens the talent frame).

04:15 user clarified: meant what shows on screen. Answered: mostly Stigfinnaren; Guidelime window hidden,
others only when opened, but Questie tracker (manual off), minimap buttons, ACP talent reminder remain. No changes.
04:10 user asked "only Stigfinnaren is enough now?" - answered no: Guidelime+TUG required, partners
must stay installed because Stigfinnaren reads their data. No changes.
04:05 user wanted a mockup of the Attune integration: rendered the real UI with Attune/OneForAll/
GearQuestForever data to mockup/attune-window.png (untracked; script in session scratchpad, not kept).
Shows the "The Deadmines quest" chip and the dungeon card with its quest line. No code changes.

User (Swedish): "Kör allt" to the harness proposal: (1) who-does-what page with conflicts,
(2) fix buttons that turn a job off in other addons (verified settings, after a confirm),
(3) pull info from GearQuestForever / OneForAll / AllClassPlan, plus new QoL: rested-XP
reminder and group "wait for X". All done offline, then committed and pushed on request.

Then (01:15) user: a setup should open the first time; everything we decided should be
"Recommended"; setup should show installed addons and which to install. Built:
- New `!Stigfinnaren/Setup.lua` (toc after Addons.lua): 4 pages in own style (own buttons and
  check boxes, so README pictures render them): 1 your addons (needed Guidelime/TUG; recommended
  Questie, GearQuestForever, AllClassPlan, Leatrix Maps; works-together OneForAll/Leatrix Plus/
  EllesmereUI only when installed; state via IsAddOnLoaded + GetAddOnInfo), 2 settings with
  presets Recommended / Only show the way (+ "recommended: on/off" tag on differing switches),
  3 who does what with recommended owner, Use Stigfinnaren, Use all recommended, 4 commands.
  Opens 2 s after login while StigfinnarenDB.setupDone is nil; Skip/close/finish sets it;
  /sf setup and an options button reopen it.
- Partners: P.RECOMMEND + P.Recommended (trainer -> AllClassPlan when its class part is loaded,
  else Stigfinnaren); Status rows get recommended/why/asRecommended; Who does what page and
  /sf addons show the recommendation.
- Tests: section 25; options tests count only the options panel's boxes. ALL TESTS OK 01:40.
- README: First-time setup section with 3 pictures (setup-addons/settings/jobs.png), /sf setup.
- 01:42 reinstalled with install.ps1 (backup of the previous copy kept).

Then (02:00) "go through my installed addons, maybe we missed something" + "maybe remove Guidelime?":
- Found (by reading installed code + WTF/Account/MINITEGEL/SavedVariables): Guidelime auto accept/
  turn in = "Current" and autoSelectFlight = true (its defaults, also in the user's saved vars):
  it keeps running its own TUG copy with the window hidden -> real conflict with our Auto. Questie:
  auto accept/complete off (default), but its tracker + autoTrackQuests on (default). AllClassPlan
  class part reminds unspent talents. User's Leatrix/Ellesmere tracker/OneForAll QoL keys are off;
  EllesmereUIQoL sell/repair unset = on.
- Built: Partners jobs `fly` and `talents`; rules Guidelime accept/turnin/fly (fix: GuidelimeData
  keys false), Questie accept/turnin (fix) and tracker (manual), AllClassPlan talents (manual,
  recommended owner). Auto.lua TAXIMAP_OPENED steps aside for fly; Main's talent card steps aside.
  Setup page 3 rows 26 px (8 jobs). Tests section 26. 02:25 ALL TESTS OK. README table + "why
  Guidelime can't be removed" (TUG toc depends on Guidelime). Pictures regenerated; reinstalled.
- 02:40 user "Ja, bygg det": reward choice uses OneForAll.GearValue.Change(id, link) (kind up/new/
  down/same, pct of whole gear) via A.GearScore (pcall). PickReward: if every usable gear choice has a
  score, weights decide (upgrade -> left to player with +x%; else best sell taken); otherwise ilvl
  as before. Tests section 27; 02:55 ALL TESTS OK; README; reinstalled.
- Not built (proposals): OneForAll QUEST_MISSABLE /
  DungeonQuestChains / Attune for dungeon quests, Guidelime map markers.

## Repository state
- 01:05 user said "Commit and push": main at 5cde9d6 = origin/main. That commit has: new `!Stigfinnaren/Chores.lua`,
  `Partners.lua`, `Insights.lua`, `Addons.lua`; edits in toc, Auto, Main, Options, UI,
  README, tests (run_tests, wow_mock, render_ui), memory.md, handoff.md.
- toc order: ... Game, Partners, ... Auto, Chores, Insights, Options, Addons, MinimapIcon, Main.

## Implemented and verified (offline)
- Chores.lua (8 chores, see memory.md) - earlier this session.
- Partners.lua: job registry (accept, turnin, sell, repair, tracker, trainer); rules for
  Leatrix Plus (LeaPlusDB, no fix), EllesmereUIQoL (EllesmereUIDB.autoSellJunk/autoRepair,
  nil = on, fix), Ellesmere Quest Tracker (_EQT_DB.profile.questTracker or EllesmereUIDB
  profile fallback; autoAccept/autoTurnIn/autoTrackZone, fix), OneForAll (OneForAllDB.qol
  autoAccept/autoTurnIn/sellJunk/autoRepair, fix), AllClassPlan class part (trainer, no fix).
  Status/TakeOver/Summary (conflict warning). Auto.lua: accept/turnin split; Chores.Track
  steps aside when another addon tracks.
- Addons.lua: "Who does what" options subcategory (rows, red conflict, "Use Stigfinnaren"
  button -> StaticPopup confirm -> TakeOver + our option on + chat line + Replan);
  /sf addons prints the list and opens the page.
- Insights.lua: GearQuestForever hunts -> quest ids (GQ.Data:GetEntryById / RewardQuestId,
  pcall, cached 30 s) -> gold "gear:" chip and never skipped by Speed; OneForAll.DUNGEONS
  dungeon card (3+ in group, level + faction, Later per level); unspent talent points card
  (names AllClassPlan /acp or OneForAll /ofa); rested card (IsResting, session >= 45 min);
  wait card (party member dead/offline, Later = 120 s). Options "Tips" section (23 switches),
  /sf wait | dungeons | talents | rested.
- Card order: meet, catchup, wait, abandon, hearth, fp, dungeon, talents, trainer,
  supplies, items, rest, grind, class (max 2 shown).
- 01:00 `python tests/run_tests.py` -> ALL TESTS OK (sections 23 harness, 24 insights).
- README: Tips table, harness table incl. Ellesmere/OneForAll + fix column, pulled-in
  info, flowchart, commands. Pictures regenerated (unchanged).

## Remaining and next action
- 03:05 user asked if anything else before the first in-game test: gave a checklist (no code change). 03:08 confirmed: page 2 already Recommended by default, page 3 Use all recommended; Questie tracker stays (manual). Then answered: other addons stay visible; only Guidelime's window is hidden.
- 03:30 user "Ja, bygg det" (Attune inside Stigfinnaren): Insights.AttuneDungeons/QuestStatus/QuestLine/Key
  (pure), I.Attune (reads Attune_Data + AttuneLang.DUNGEONS once, pcall), I.QuestDungeon -> route
  chip "<dungeon> quest" (UI, C.info), DungeonNow: OneForAll list or Attune list, plus Attune quest
  status (in log / to pick up + where). Setup lists Attune as recommended. Tests section 28,
  ALL TESTS OK 03:50. README updated. Reinstalled.
- 03:20 user asked to merge AllClassPlan + Attune into Stigfinnaren. Checked: ACP by zodac (GPL-3,
  private ns, only AllClassPlanLoader global), Attune by CixiDelmont (no license = all rights reserved;
  global Attune_Data.attunes/steps with quest ids per dungeon, LEVELS, FACTION). Advised: don't copy;
  offered to show Attune's dungeon quests inside Stigfinnaren (chip + dungeon card). Waiting for answer.
- User is testing in game (setup shows after /reload since setupDone is unset). Wait for findings;
  then ask about committing (setup, Guidelime/Questie rules, reward weights all uncommitted).
- Unverified in game: all Chores APIs (BuyMerchantItem lots, GetTaxiMapID/TaxiNodePosition,
  binder option, ConfirmBinder, AbandonQuest, DeleteCursorItem, quest watch vs Questie);
  whether Ellesmere/OneForAll pick up changed settings without /reload (code reads them
  live); GQ.Data method names/return shapes; OneForAll.DUNGEONS field names on the
  installed version; UnitCharacterPoints on this client; Settings subcategory API.
- Older unverified list: gossip questID APIs, secure buttons, Questie fields, PlaySound id,
  Settings.OpenToCategory, LibDBIcon collected by EllesmereUIMinimap.

11:50 (after push 610213b) user: NOW "Do: A Baying of Gnolls" (124) not in log. 124 requires 119 (Return to
Verner), which Router.Defer put on hold; Defer dropped QA124 but kept its QC/QT. Same gap in Sync's safety
net. Fix: Defer marks quests of dropped steps as waiting and splits mixed steps (copy without them); Sync
has dropOrphans(dropped, why) used for picker drops and safety-net drops. Tests (verified failing without).
ALL TESTS OK, reinstalled. Uncommitted on top of 610213b (Router.lua, Sync.lua, run_tests.py, handoff.md).
12:00 user: "no more quests in Redridge?" (NOW = hearthstone). Answered from TUG: Solomon's Law (91), Shadow
Magic (115), Tharil'zun (19) are taken in 22-23 and done in 26-27 Redridge; Messenger to Stormwind (120) is
handed in in Stormwind (20-22, waits until near); Alther's Mill (2282) isn't in TUG. No code change.
12:20 user: "Turn in: Therylune's Escape" (945; TUG takes it in 18-20 Darkshore, hands in at 23-24 Ashenvale)
but they don't think they have it. General fix: Sync.Collect drops QC/QT steps for quests not in log, not
completed and with no todo QA anywhere on the route ("not in your quest log"). G.LogQuest falls back to
C_QuestLog.IsOnQuest (quests under collapsed headers aren't listed by GetQuestLogTitle; stub without
objectives). Tests. ALL TESTS OK, reinstalled. Uncommitted on top of 610213b (Game, Router, Sync, tests,
handoff). Unverified: whether Forever's client hides collapsed-header quests from GetQuestLogTitle.
12:25 user confused (turn in + accept at the same time?). Explained Take -> Do -> Turn in; chains (turn in part 1,
take part 2 at the same NPC) stay because part 1 is in the log. No code change.
12:30 user: Therylune's Escape turn-in still shown after /reload. Either the client says they're on 945
(IsOnQuest, collapsed header) or a QA945 is todo somewhere on the route. Asked for /sf quest 945 output.
12:35 user confirmed they have Therylune's Escape (under the collapsed Darkshore header): the step was right.
12:40 committed and pushed everything to origin/main (see git log).
