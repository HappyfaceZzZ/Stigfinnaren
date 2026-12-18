# Handoff
Updated: 2026-12-07 (flight shortcut)
Writer: Claude; repo: C:\Users\Rasmus\Documents\EgnaWowAddons (git, branch main)
Status: pushed 0f57e8c (12-10): Follow TUG exactly, Questie yes-cache, Already done, /sf report

## Latest request and current task
User: "then run the test :)" = build and run the play-through bot (option 2 of the testing
ideas), then fix what it finds. Done. Next: user feedback, then ask to commit and push.
Still only offered, not requested: static checks/CI, in-game `/sf selftest`, CurseForge
packaging (.pkgmeta, BigWigs packager, LICENSE, TOC project id).

16:05 user: "what do we need to fix to get to 60?" Measured (bot report now lists XP in
skipped quests by reason): at 55 the bot needs 826k XP; all skipped quests hold ~448k
(outgrown 142 q / 228k, dungeon runs 36 q / 117k, optional 32k, rest small). So quests alone
can't reach 60. Proposed, awaiting go-ahead: (1) when the route runs dry below max level, a
"Grind to N" Now step (grindFor exists) instead of "All done!"; (2) outgrown-but-not-gray
quests come back when nothing better is left; (3) bot says yes to some dungeon runs;
(4) check the bot's kill-XP model against TUG's level ranges.

12-06 user: "senaste version av värde på github?" Checked: origin/main = a3ac289, local
main in sync but the bot slice is uncommitted; user said push: committed and pushed.

12-06 later: user said "ja kör" on the route-end fixes. Built, UNCOMMITTED, not installed:
Sync S.RunPasses + ctx.keepOld (outgrown non-gray quests return when queue is empty; g.old
keeps their walks/grind steps skipped); Main SF.MaxLevel + END_GUIDE "Grind to level N+1"
step when the route is empty below max (Done = sticky until next level); bot answers
"Run <dungeon>?" yes 50 % (reads SF.UI.extra.suggestions). Bot: level 60 on seeds 1 and 7,
0 stuck/errors. Refresh 78-90 ms today on old and new code alike (machine slower).
Test 24g route_end_test added in run_tests.py; a ONLY_OLD name typo fix was interrupted -
check that run_tests.py parses and passes before anything else.
Then user asked (screenshot, group 24/23 in Westfall): are these quests right? Checked TUG +
QuestieDB: Stalvan 67-70 order is right (chest in Westfall, Daltry in Duskwood, Farley in
Elwynn); Red Leather Bandanas / Messenger to Stormwind / A Dark Threat Looms are old TUG
steps still in the log; Report to Ironforge is the new log hand-in rule (TUG never hands it
in). Problems: cut names hide "(part N)"; log hand-ins are `always` so they drag the route to
Ironforge/Loch Modan for little XP. Proposed fixes, awaiting choice.

12-07 user: "old far hand-ins should wait until the route goes that way, unless they unlock
something - important, we lose XP". Built (UNCOMMITTED, NOT installed): Sync marks
step.oldPart (part maxLevel < your level); Router.Defer also defers far (>R.FAR 1000 yd)
old hand-ins no route Take needs (q.after) - also in a group (onlyOld); Router pulls an
oldPart extra back when the next 25 steps come within R.FAR; log hand-ins (fromLog) no longer
`always` unless a route Take needs them. Route-end test 24g fixed (MarkCompleted, sticky TUG
grind steps). ALL TESTS OK. Bot now charges ZONE_SECS 180 per zone trip, prints played
hours; flag --old-handins-now = compare without the rule. Result over seeds 1,2,3,4,5,7:
with rule avg 32.3 h, without 31.3 h (rule ~1 h slower, more zone trips) - not a gain in
the bot. Bot travel model is crude (flat cost per zone, zones in a grid). Asked user how to
go on: proposed an XP-per-minute rule (do the old hand-in now if its XP / detour time beats
the route's current XP rate) and/or real zone distances in the bot.

12-07 later, user screenshot: Now said "Hand in Legend of Stalvan (part 5)" at Folsom in
Stormwind while the log showed "An Undelivered Letter 0/1". Cause: TUG's "Go upstairs and
loot the Box." is a plain text line (Parser makes it a note on the next step), no QC step.
Fixed (UNCOMMITTED, INSTALLED): Sync.Collect makes a Do step (madeDo cache, key
"<QT key>:do", notes = the hand-in's notes) before a hand-in whose log quest is unfinished
with objectives and has no todo QC on the route; UI Now card shows the last 3 TUG tips, not
just the last. Test 24h. Router.WAIT_OLD = false: old-far-hand-in waiting kept in code but
off (bot ~1 h slower); fromLog hand-ins still not `always` (on the way unless needed).
ALL TESTS OK; bot seed 1: level 60, 30.7 h, 0 stuck/errors/notes. Next: user's answer on the
XP-per-minute rule + real zone distances in the bot; ask before commit/push.

12-07 user screenshot (group of 3: you lead, Grim 25 at 1 yd, Lunarae 24): Now "Hand in
Stalvan (part 5)" with chip "for Grim Steelmount" + Done; Next = part 6/7. User: "we already
did 5 and 6?" Answer: those are Grim's steps (GP.Annotate who = only Grim needs it; no wait
chip, so Grim has the letter). Problem: Next rows don't say whose a step is. Proposed: mark
rows only others need ("for Grim", dimmed). Also "Turn in: A Dark Threat Looms 17m" still in
Next (old far hand-in; WAIT_OLD is off). Awaiting answer.

12-07 later (user plays Grim, group of 3 with Lunarae): fixed, UNCOMMITTED, INSTALLED, ALL
TESTS OK, bot seed 1 level 60 30.7 h:
- G.IsMe (name, realm, or more after the name, e.g. "Grim Steelmount"); GP.OnMessage(...,
  isMe) drops your own echoed messages; GP.Prune drops me. Suspected cause of "for Grim
  Steelmount" on a step Grim already did (own stale copy as a member at 1 yd). Unconfirmed -
  ask the user whether the group list still shows Grim himself. Test 15e (pump echo param).
- Done on a quest step only others need now hides it for you (sticky key in OnlyTheirs filter).
- Sync: an unfinished in-log dungeon quest without yes to that run skips (DUNGEON_RUN) - it
  held Now on Stockade (Do steps inside have no map point). Finished: hand-in stays. Test in 24h.
- "Next guide part: X?" card (id partnext, prio 1) when the route moves to a later part in
  automatic mode; StigfinnarenChar.partOk = {name}; Yes accepts, No opens UI.ToggleGuideMenu;
  PickGuide(nil) resets partOk. Test 24i. Catch-up test now finds its card by id.

12-07 later: "can't change from Stockades to Duskwood" - reproduced: in a group a pick only
changed your own steps; the shared route kept the friend's part. Fixed: PickGuide sends "G"
(name or "-"), GP.picked on receive -> SF.PickGuide(name, true) + chat line; the leader also
sends its pick in publish (someone who joins later). PickGuide says when the picked part has
nothing left ("... goes on in X"). User then asked: tell me when a part is done + "(complete)"
in the picker: announceParts(sync) prints/flashes "Congratz! X is complete. Next: Y" (not for
outgrown parts); FillGuideMenu labels parts with no todo step "(complete)" (muted). Tests 15f,
24i extended. ALL TESTS OK, bot OK, INSTALLED, UNCOMMITTED.

12-07 latest: user: "more based on TUG; the Ironforge quest and the old message to SW were
strange; when you start a guide, follow the guide". Built (UNCOMMITTED, INSTALLED):
- Sync.Collect (auto mode): liveGi = first part you're not above (level <= maxLevel) with
  todo steps; todo steps of earlier parts get step.leftover (also madeDo steps).
- Router.Defer: leftover steps always wait as extras (walk/fly of that part dropped), unless
  a route Take needs them (q.after) or q.unlocks; also in a group. Plan pulls extras back only
  within R.DETOUR 250 (the R.FAR 1000 reach for oldPart/fromLog extras is gone, so Report to
  Ironforge style log hand-ins only come along on the way).
- (Parts 2+ levels below were already "behind" -> extras.) Test 24j leftover_test.
ALL TESTS OK. Bot (same code, rule on vs off): seed 1 32.9 h vs 33.0 h; seed 7 36.5 h vs
34.4 h (dungeon answers differ). All 4 runs level 60, 0 stuck/errors.
Committed + pushed as ccf6327 (user: "commit and push"). Then group check: the leftover flag
was only your own level, so a part old for you but current for a friend was deferred on the
shared route. Fixed: GP.Leftover(view, me, members) -> Router.Defer isLeftover arg; a step
waits only if old for every needer (others: level > part maxLevel). Test 24j group checks.
ALL TESTS OK, installed; committed and pushed as 2cfd3ba.
Then user: "when we click No on the level-up (catch-up) card we shouldn't wait on the
outgrown; the leader leads the route". Built (UNCOMMITTED, INSTALLED): GP.Leftover(view, me,
members, planner, catchup, picked, myLevel): the planner's part decides (planner's own step:
Sync leftover, else level > part maxLevel); catch-up Yes: a step the behind player needs waits
only if old for them too; a picked part: only Sync's flags. No planner: old for everyone.
Main computes planner/catchup before Defer. Catch-up card and "Playing as usual" chat line say
No = the route follows the leader's part. Test 24j extended. ALL TESTS OK. User: "Commit and push" - done.

12-10 user asked why 28-29 BFD was skipped: by design. Char dungeonRuns[719]=false (they
answered No on the "Run Blackfathom Deeps?" card); TUG itself forks there (BFD or continue to
Wetlands). /sf class asks again. Then user: "it says complete, i havent done that dungeon": the
part picker said "(complete)" for any part without todo steps. Fixed (PUSHED, INSTALLED,
ALL TESTS OK): UI.FillGuideMenu tags "(dungeon: you said no)" / "(skipped)" / "(done)";
Main.announceParts only says "Congratz ... is complete" when done steps >= skipped quest steps.

12-18 user: "commit and push" -> Zone mode + shared-only committed and pushed (see git log).
12-18 SHARED QUESTS ONLY (user: "party smart? only quests the party have in common? option").
Built (PUSHED, INSTALLED, ALL TESTS OK): StigfinnarenDB.sharedOnly (default off), /sf shared,
option "Group: shared quests only". GP.Shared/GP.OnlyShared (Group.lua): keep steps all
view.names need, quest-less steps, and steps past someone's horizon; nothing shared -> unfiltered.
Main filters view.queue/extras after GP.Build and the planner's list. Before: group route had
everyone's quests, fewer-needers later (GP.SHARED_PENALTY). Options count 29. Test SHARED.
12-18 user happy Zone mode is faster (bot); push question passed over, don't re-ask.
12-18 ZONE MODE (user: "två lägen. TUG Mode eller Zone Mode"; then "not just the zone you
are IN ... one quest leads to another zone"). Built (PUSHED, INSTALLED, ALL TESTS OK):
StigfinnarenDB.zoneMode (default off = TUG mode). Router.Plan o.zone: zone = map of TUG's next
step; batch = that zone's steps in the current part + steps of in-log quests (in zone or part)
+ where batch quests lead (their do/turnin anywhere, follow-up QA whose `after` is handed in
in the batch); a step needing a left-out one stays out; window R.ZONE_WINDOW=40; optimized with
tugYards=0 (greedy+improve+switch), rest after in TUG order. Main passes zone/inLog, strict off
in zone mode, no slow-quest avoid. Toggle: guide menu first row "Mode: TUG/Zone", /sf zone,
options "Zone mode"; guide line prefixed "Zone". Bot seed 1: TUG 44.5 h, Zone 31.2 h, 0 stuck
(playthrough.py --zone). Test ZONE "blkKncaxytm"; options count 28; menu tests shifted by 1.

12-11 NEW CHAR Gorm-Bloodmount (lvl 1 human warlock): user says route sends them to
Redridge and clicking a guide in the picker does nothing. Mock repro (lvl1 human warlock, fresh
state) is fine: Northshire, click works (scratchpad gorm.py). No SV for Gorm yet. Asked user
for /sf report + /reload + screenshot, then read StigfinnarenDB.report.

12-10 user said "Yes, push": voyage step + part-picker labels committed and pushed (see git log).

12-10 voyage step (user: Ashenvale done, "hur kommer jag dit?" Wetlands). Built (PUSHED,
INSTALLED, ALL TESTS OK, bot 1-60 ok but bot never crosses continents): Chores.VOYAGES (world
data: Menethil-Auberdine, Menethil-Theramore, Booty Bay-Ratchet, Horde zeppelins; dock coords
approximate, Forever's Stormwind-Auberdine boat NOT included - SW dock unknown) + C.Voyage
(shortest walk both sides). Main: route[1] on another continent -> step {kind="voyage",
key="voyage:"..first.key, voyage, target} first; arrow to dock; the flight shortcut then
applies to the dock (fly to Auberdine). Gone once on the other continent; Done skips (sticky).
Sync.Label "Take the boat/zeppelin to X"; UI.NowWhere "From <dock> - for <target>". Test VOYAGE.

12-10 ROOT CAUSE of the route jumps (report 14:09): Sync skipped QA steps as NOT_OFFERED
because Questie's QuestieDB.IsDoable said no mid-session: 46 in 29-30 Wetlands, 18 in 30-31,
28 in 31-32 (+ "requires first" cascades); right again after /reload. Fix (pushed in 0f57e8c,
INSTALLED, ALL TESTS OK): G.QuestieDoable keeps a yes for the session (doableSeen; reset in
ClearQuestieCache when Questie is ready); later no's are logged in G.questieFlips with
QuestieWhy, shown in /sf report (questieFlips). Test 24k questie_flip_test. Which Questie
check flips is still unknown: read questieFlips from the next report.
Necklace: user was wrong, 98027 is NOT done yet; the route showing it is correct. Nothing marked.

12-10 Gleaming Crescent Necklace (QA98027): user did it, /dump IsQuestFlaggedCompleted(98027)
= false, still on the route after /reload (game doesn't flag it / other id on Forever). Built
(pushed in 0f57e8c, ALL TESTS OK): Later -> third choice "Already done" (quest steps only)
-> StigfinnarenChar.doneByHand[id] for all the step's quests; G.IsCompleted checks
G.doneByHand (set at PLAYER_LOGIN). /sf undone clears them. Test DONEHAND.
Bot 1-60 strict mode: level 60, 0 stuck/errors, 44.2 h (vs ~33-34 h nearest-first).

12-10 "Follow TUG exactly" (user: "varför följer den inte bara tug??!!!!", "den är ju verkligen
inte smartare? hoppar allt hela tiden"). Built (pushed in 0f57e8c, ALL TESTS OK):
StigfinnarenDB.tugOrder (default true; option "Follow TUG's order exactly", /sf tug).
Router.Plan o.strict: TUG order (no greedy/2-opt/switch); ready hand-ins and on-the-way
extras go right after the seg step nearest to them (fallback: end). Main: strict passed to
Plan; Speed slow-skip loop not run and store.avoid = {} when on. Kept: done/level/class
skips, dungeons said no to, Defer of old far steps, flight step. Tests: router strict check;
group nearest-first tests set tugOrder=false; options count 27. Bot 1-60 seed 1 running.

12-10 same jump again (user: "den känns heltokig???", lvl 27 in Ashenvale, 27-28 Ashenvale
picked, Steps left 3): Next after Ruins of Stardust = Items of Some Consequence, Hillsbrad FP,
hearth, Worgen in the Woods, Look to the Stars, Welcome to the Jungle; 29-30 Wetlands missing.
Char save: sticky has "via:29-30 Wetlands:20" (a flight step was done), postpone 1033/1070/98461.
/sf report extended (PUSHED, INSTALLED, syntax-checked only): syncQueue (with early),
queue/extras after Defer (SF.lastPlanInput), planner/split/group view, members' parts, postpone.
Waiting for the user's report while the list is wrong. 12-10 later screenshot: list looked
right again (27-28 Ashenvale: Gleaming Crescent Necklace, Stonetalon, Kayneth); user asked
whether to skip the Now step: answered no (TUG order, ~2.7k XP).

12-08 route jump (lvl 27, after 26-27 Redridge picked: route showed 30-31 Duskwood/STV).
After a /reload it was fine. /sf report (16:05): guideFrom = picked = 27-28 Ashenvale, Now =
Take Raene's Cleansing 3, route follows 27-28 Ashenvale then 29-30 Wetlands. Postponed ("Skip
N steps", StigfinnarenChar.postpone at=643): 1033 Elune's Tear, 1070, 98461. Speed avoid: 1025,
299 (slow). Cause of the earlier jump NOT reproduced (state gone; before, guideFrom was still
26-27 Redridge; notNow/group Laters are session-only). If it recurs: /sf report BEFORE reload.
`/sf report` (Main.lua slash, writes StigfinnarenDB.report, account SavedVariables) is
UNCOMMITTED, INSTALLED; syntax-checked only, suite not rerun.

12-07 flight shortcut (user screenshot: Stormwind, Now = hand in at Redridge, walk 9 min:
"how come the addon dont know that we can fly to redridge??"; then "fly should be its own DO
step"). Cause: only TUG "[F x]" steps used flights. Pushed in ae315cb, ALL TESTS OK:
Chores.FlightShortcut(from,to,Dist,speed) over known named taxi nodes (char.taxi, not @here):
walk->A + 45 s + A->B at 25 yd/s + walk B->step; used if it saves >=120 s. Main: before the
route's first step (not fly/hearth/xp, not on a taxi) it puts a step {kind="fly", via=true,
key="via:"..first.key, fly=B, cut, target}; arrow -> flight master A; ETA split (flight on the
fly step, B->step on the target). Card line "From A - ~N min, not M walking". Existing fly
logic: auto-picks B at the taxi map, done on landing/arrival, Done = walk instead (sticky).
Tests FLYCUT + FLYSTEP. Needs the destination known (taxi map opened once).

12-07 QoL/bug hunt (user: "more QoL and maybe bugfixes?"). Pushed up to 39e6e59 before this.
Pushed in ae315cb, ALL TESTS OK:
- Quests an item starts (startedBy[3]): Locate.Point -> where the item drops (npc/object
  drops), or {here=true} at ref if in your bags; Buttons.ItemFor offers the starter item on
  Take steps; UI.NpcFor says "Use X from your bags" / "X, drops from <mob>". Test in 29.
- Grind.Best: nothing within GR.RANGE 1800 -> best spot anywhere on the continent (travel
  counted). Test after the grind spot check.
- Group: Next rows only others need say "for <name>" (UI.RowMeta, exposed) and are dimmed;
  GP.Annotate sets a.mine. Test in 15c.
- Bot: --trace L1-L2 prints every Now step in a level range (and lists all no-point steps).
Bot seed 1: level 60, 34.0 h (32.9 before; 4 vs 5 dungeon yes, noise), 0 stuck/errors; Now
steps without a map point 89 -> 58. Found, not fixed: bot is ~5 levels under TUG pace at
31-37 (TUG "Grind till [XP37]" then shows a 6-level grind) - the bot's kill-XP model, not the
addon. Dungeon Do steps still have no point (entrance would need dungeon coords).

## Repository state
HEAD a3ac289 (pushed; feature work in b14ce9e). Uncommitted, all from this slice:
- New: tests/playthrough.py, tests/questiedb_loader.py
- Changed: !Stigfinnaren/Game.lua (CRLF), Main.lua, Sync.lua, UI.lua, tests/run_tests.py,
  README.md, handoff.md

## Implemented and verified
- Bot (tests/playthrough.py): the real addon, real TUG and the user's real QuestieDB
  (questiedb_loader: baked TOC metadata, C_EncodingUtil stand-ins, own CBOR decoder). Levels a
  human warrior. Real quest XP (QuestieDB QuestXP table, low-level cut). The log holds 20
  quests. Report: stuck steps, errors, log-full refusals, quests left in the log (with own
  steps / later / postponed), last guide parts by status when the route runs dry. Passes when
  there are no errors, no stuck steps and no log-full refusals. `--quick` (level 6) runs in the
  suite as test 40, skipped without QuestieDB.
- Addon fixes the bot found:
  1. Full log: Game.LogCount/LogMax (C_QuestLog.GetMaxNumQuestsCanAccept, else 20). Sync
     holds Takes with reason S.LOG_FULL (not listed as skipped; their later steps wait too).
     result.logFull = {count, max, idle = log quests no route step uses}. Now card tip (or
     empty card) says "Quest log full (20/20)... Not on the route, safe to drop: ...".
  2. Finished quests in the log that no guide step hands in (Alliance TUG takes Hardened
     Shells, Salt Flat Venom etc. and only Horde files hand them in) get their own hand-in
     step (addedSteps, from "log", s.fromLog; Later acts on them like TUG steps).
  3. When TUG has nothing left, added steps become the route (they were stuck in extras).
  4. A Do/Turn-in TUG lists before its Take (QT2925 in 33-34, QA in 34-35) now waits until
     after the Take (Sync.Collect reorders `ordered` before filling queue/current).
- Test 24f log_full_test (general, synthetic guide). README Development: bot paragraph.
- Results 15:45: `tests/run_tests.py` -> ALL TESTS OK. Full bot seed 1: level 55, 627 quests,
  0 in log, 0 stuck, 0 errors, 0 log-full, refresh avg 51 ms / p95 93 ms. Seed 7: level 54,
  611 quests, same zeros. Before the fixes: 380 quests, 105 stuck, 387 log-full refusals.
  install.ps1 run. Nothing seen in game.

## Remaining and next action
- Ask the user to commit and push this slice.
- Known limits: the solo route ends at 54-55 (rest is dungeons the bot never says yes to,
  elites, slow chains); 44-59 Now steps have no map place (hearth, buy, item-started quests).
- Bash tool note: `\\` inside heredocs reaches Python as `\`; use chr(92) for backslashes.
