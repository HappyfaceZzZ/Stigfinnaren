# Handoff
Updated: 2026-12-22T01:32+01:00
Writer: Claude; repo: C:\Users\Rasmus\Documents\EgnaWowAddons (git, branch main)
Status: all 12-21 work (story, zone choice, flow, group, dungeon quests) committed, pushed and installed on the user's word 12-21; older "NOT installed / uncommitted" notes below are history. Next: user tries it in game (/reload; the friend needs the same version)

## Latest request and current task
12-22 NEWEST: the friend's chip said "Lunarae 6/11" (all objectives added up). Now GP.Annotate names what is missing: "Lunarae: Turtle
Meat 5/10" (names from your own log), "Lunarae: done" when theirs is complete. Tests added, all OK. Installed, committed and pushed on the user's word; not tried in game yet.
Group and names work in game now (screenshot: "you lead the route", "Zone Hillsbrad Foothills").
12-21 23:50: the two now find each other (friend's window: "following the group"). User: "he does not get Hillsbrad, it
doesn't follow me". The route DID follow (Hillsbrad steps, "for Grim"); the window misled: "Guide: 36-37Arathi (picked)" in Zone
mode. Changed: Zone mode's line says "Zone <zone of the route>", steps left = the route's, no "Taken early for ...", status
"following <name>". All tests OK. Installed, committed and pushed on the user's word. Not known: what the user's own Now showed.
Older: 23:40 (solved): after the fix they still do not see each other. Screenshot (lvl 29) said "on your own" = `solo` on in a real
group on that computer; user says they have tried `/sf solo`. The user's own saved file had solo=false at 23:30. Waiting for
the status text and `/sf group` output from both computers. No code change.
12-21 LATEST (23:30): user: friend has the newest SF but "is not in our group". Cause: Forever surnames. Addon message
sender = "Kalle Elunar", UnitName("party1") = "Kalle"; GP.Prune dropped the friend at every GROUP_ROSTER_UPDATE (and equal
levels could give two route leaders). Fix: GP.First (first name) for sender and catch-up target in Group.lua; /sf group now
says which case it is (raid, solo, no group, friend silent) and asks again. Tests: pump() sends with a surname in all group
tests, new checks in 15e. The 9d52e62 version was already installed by the user. This fix: INSTALLED on the user's word, committed and pushed,
not tried in game; both players need it. Two people with the same first name in a group still collide (known, rare).
12-21 NEWEST: user installed RestedXP (RXPGuides 4.11.45) and asked whether it is smarter and what we can take. Read only,
no addon change. RXP = hand-written fixed step list, no route calculation; installed Forever guides end at about 20-22.
License CC BY-NC-SA 4.0: take ideas, do not copy code/data/guides. Proposed, awaiting a yes: (1) danger warnings (elites, mobs well above you
near the next step, from Questie data), (2) measured flight times (Chores guesses 25 yd/s), (3) RXPGuides rules in Partners.lua
(it accepts/turns in/flies by default; not handled today). Not worth taking: death skips, hearth batching.
User said "Bygg": all three BUILT. Danger.lua (new; D.Scan by zoneID, D.Near, chip + tooltip on Now, only on Do steps, option `danger`);
Chores: flights timed in StigfinnarenDB.flights["From>To"]={secs,yards}, C.FlightSecs/FlySpeed; Partners: RXPGuides rules, only while
RXPCData.currentGuideName is set and its window shown. Test 23b. Questie may list mobs that are not in Forever (e.g. Stitched Patroller).
User: warnings on 44 of 115 quests "detta gar inte" -> strict rules: elite 3+ above (+2 per friend), other mobs 7+ above (+1 per friend),
only inside the step's area (min 25 yd), never the quest's own targets: 10 of 115 for two at 32, 12 of 119 for two at 29. Committed and pushed on the user's word; NOT installed (user said only commit and push), not tried in game.
12-21 FLOW (newest): user asked for a hard look at the quest flow (no needless running, hand in what you stand next
to), a play-through of Hillsbrad with all quests, and an account of it. Simulated with the real addon + real quest
data (scratch world.py, walk.lua, hb.py, hb2.py, any.py; not in the game). Fixed: Locate = an objective's own mobs before cloth,
shops and chests all over the world; Router R.BORDER = 1000 yd = a neighbour zone's steps just over the border are
planned with this zone; Main HANDIN_PASS = a finished quest whose NPC you walk past goes first; beenThere = a
friend's hand-in no longer flips Now at the 60 yd edge; sharedOnce + SHARED_NEAR = shared quests only: one being
ahead doesn't drop a quest for the other; Story S.OnePerson = cloth donations are no story; story quest only when
closer than the log's nearest step. Hillsbrad+Alterac solo: lvl 32 14 283 -> 10 060 yd, lvl 29 8 203 -> 4 305 yd.
Group 32+29: the back-and-forth is gone, but the two still spend much of the time > 250 yd apart, and the leader
walks 14 470 yd (all quests) vs 10 060 solo. That is the known weak spot. Tests added (24b, 24m, 24m2).
522 checks OK, zone_check errors [].
User asked about XP: the simulation gave too few kills (8 per quest). With likelier kills (hbx.py) lvl 29 starting half
way dings 30 at the first Southshore hand-ins and 31 at Stormwind Ho!, so the 4 305 yd figure is too short: about
12 300 yd and 18 hand-ins, no Lua errors. New quests are picked up as they level. Addon unchanged by this. Install still awaits a yes.
User (firm rule): THE HIGHEST LEVEL ALWAYS LEADS. GP.Planner(me, leader, myLevel): highest level, tie = party leader, then
name; also whose picked guide part counts. README updated. Fixed too: a follower did not know the leader's step when the
same quest has another step id for them (Main known()), so both could wait for each other forever; own kills in the same
place go before helping (SAME_PLACE 60). Group replay 32+29 with XP: 17 of 18 quests done by both, no deadlock, but
still > 250 yd apart in about two thirds of the turns. Both players need the same addon version.
Then replayed with two who KEEP TOGETHER (hb3.py, as the user plays): 18 of 18 quests done by both, arrows at the same
place in 379 of 396 turns (shared only: 360 of 372), never > 250 yd apart, 32 -> 33 and 29 -> almost 31, about 13 000 yd each.
So the "apart" figures above came from the simulation, not the addon. No addon change in that turn. NOT installed (user has not answered the question).
User: DUNGEON QUESTS ARE ABOUT THE MOST IMPORTANT. The old dungeon card needs 3+ in the group, so a duo never saw one, and
Zone mode was silent about them. Built (Zone mode, option `dungeons`, any group size): NextZone.Scan also collects
NZ.dungeon, NZ.Dungeons(); cards dungeontake<zone> (quests within 300 yd) and dungeonleave<zone> (route leaves, dungeon
within 3000 yd, quests in the log); a dungeon Do step says "inside X". Test 24m3, README. 532 checks OK, zone_check errors [].
City of Dalaran (Attune 28-35): An Alarming Request -> Heart of Disruption (key) + Starving Arcane at Modera; A Green Sample
and Power Overwhelming in Stormwind. The simulation does not play inside dungeons. NOT installed, uncommitted.
12-21 NEWEST: user: give choices of next zone when a zone is done (STV has too many Horde). Built: S.Onwards (up to
S.CHOICES=4), S.Asks, rows in the gold box, S.onZone -> StigfinnarenChar.storyNext[map]; storyTake never picks a zone
while d.choose; empty Now card says "Where to next?". In a group the route leader's choice decides (not synced).
All 517 checks OK, zone_check errors []. NOT installed (picture shown), uncommitted.
12-21 LATEST: user asked if lvl 29+32 works in Hillsbrad, then "forsok fixa bada": (1) groupLow(player) in Main.lua:
the zone story and the leads go by the group's lowest level; (2) S.Onward (Story.lua) puts zones with >= S.READY (8)
doable quests first, counted at your level, +S.GAIN (2) while this zone's story isn't told. Hillsbrad -> STV, but told
at 29 -> Wetlands; every other zone in arc.py unchanged. Tests added; the random-routes test lists its orders once
(suite 117 s -> 13 s). NOT installed, uncommitted.
12-21 newest: user: "ta bort group, den ger inget". The whole Group box is REMOVED from UI.lua (solo stays as
/sf solo and in the options); tests and README adjusted. User said "skippa test nu": NOTHING RUN after the
removal (last 514 OK was before it). NOT installed, uncommitted. Run tests before a commit unless told not to.
Slow test (2 min): the "random routes" part in main() builds all 9! orders 150 times; could be built once.
12-21: user wants headings that tell the window's lists apart. Added UI.Heading (gold name + gray
explanation) on Zone story, Group, Now, Next, Suggestions. NOT installed yet: shown first, awaiting OK. Group's text is now "friends' level and distance" (the first one was unclear). All 514 checks OK (12-21).
12-21 BUILT, INSTALLED (user said yes), ALL TESTS OK, UNCOMMITTED: the zone's story. The side
frame is gone; Story.lua now makes a gold section between XP / hour and Now (UI.secStory). S.Arc =
1-3 chapters per zone (score: quests here + 2 x people + 3 x dungeon quests + elite at the end +
ends in another zone; >= 60 % of the best; lowest level first), S.Told = chapter/quest you're on,
S.Onward = next zone (level fit + breadcrumb + where the chapters go; not cities, not told ones).
Main: storyNow/storyTake/storyStep: with nothing left in the log for the zone, Now takes the
story's next quest (main, side stories while main waits for a level, then the breadcrumb, then
the next zone's story). Later skips it. A line in chat + flash when a zone is told. Option
`story`, /sf story. Tests 24n. On real Forever data (scratch flow.py) an empty log at Elwynn led
on by itself: Westfall, Redridge, Duskwood, Wetlands, Dustwallow, Badlands...
Next: user tries it in game (/reload), then ask commit and push.
12-21 later still: v3 look is "better"; user wants ONE main questline per zone (the big one that
leads on). They play FOREVER, not Classic. Looked for data: Questie has no such field; the wiki's
warcraft.wiki.gg/wiki/Forever_campaign says where each zone leads on but its Forever quest pages
(tried Westfall, Duskwood, Hillsbrad) do not exist; whether the client's C_QuestLine has data is
unknown (could be probed in game). Proposed: compute it from Questie's Forever quests: quests in
the zone + 2 x NPCs + 3 x dungeon quests, highest = main story (only worked out by hand so far);
box shows the main story, others folded as side stories. NOT built, awaiting OK.
12-21 later: user wants the story NOT as a side frame but as a small gold-edged box inside the
window, between the XP / hour section (UI.secLevel) and the Now/Next log (sketch): one line per
chain, under it a line with a dot per quest (done = gold, now = big, another zone = blue), hover
= quest + NPC + zone, click = arrow. v2 was unclear (one quest or three?); v3 shown: separate block per story, "quest 5 of 13", what to do now under the dots. NOT built yet:
awaiting OK, then rebuild Story.lua's frame as a section in UI.lua's stack; show before install.
12-21 user: Zone mode did not say to hand in quests right next to them. Reproduced (test 24m)
and fixed in Main plan(): a hand-in finished in MY log within HANDIN_NEAR 120 yd (kept to
HANDIN_KEEP 180) goes first, solo, as planner and as follower; Later/Not now/Already done now
work on log quests in Zone mode; shared-only keeps your own finished hand-ins.
Same turn, user wants the zone's main story/breadcrumb quests in a frame of their own (like
attunements, per zone). Built: new Story.lua (chains of 3+ from Questie pre/next/breadcrumb,
side frame, click = arrow), option `story`, /sf story, G.ZoneMap (caves count as the zone),
test 24n. Full suite incl. 24m and 24n: ALL TESTS OK (12-21). User then said: SHOW ME BEFORE INSTALLING. The install had
already run (told the user, not to /reload); a mockup was shown. Known weak spot: an opened
chain whose quests share one name lists the same text many times. Awaiting the user's view of
the look; then ask before commit/push.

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
Fixed (PUSHED, INSTALLED): Sync.Collect makes a Do step (madeDo cache, key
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

12-07 later (user plays Grim, group of 3 with Lunarae): fixed, PUSHED, INSTALLED, ALL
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
strange; when you start a guide, follow the guide". Built (PUSHED, INSTALLED):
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
outgrown; the leader leads the route". Built (PUSHED, INSTALLED): GP.Leftover(view, me,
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

12-19 user: "Commit å push allt" -> all of 12-18/12-19 work committed and pushed (see git log).
12-19 user: Zone mode shouldn't say "ahead of TUG": it did. Fixed: Main sets ahead=nil in zone
mode (hides the level line text and the behind-TUG grind card). Checked: lvl 26 TUG mode "2,2
levels ahead of TUG", Zone mode none. Test ZONE_AHEAD. PUSHED, INSTALLED, ALL TESTS OK.
12-19 "kör flera tester i andra zoner": tests/zone_check.py (real QuestieDB, 14 TUG parts, log of
20 quests each). Found + fixed in Router zone mode: do steps with no place (talk/explore/item
objectives) went last AFTER their hand-in -> a step needing a no-place step now waits with it;
and rest after the stretch gets a needs-order fix. Now 0 takes, 0 hand-in-before-do, no errors in
all 14. Next-zone card checked in 21 zones (sensible: e.g. Darkshore 15 -> Ashenvale quests,
Ashenvale 24 -> Stonetalon breadcrumbs, Tanaris 44 -> Riverglades). SF.lastRoute exposed.
PUSHED, INSTALLED, ALL TESTS OK.
12-19 GROUP ZONE MODE built (user: "Ja grupp smart pls"). PUSHED, INSTALLED, ALL TESTS OK.
Main zone block: logs = mine + GP.members[n].log; step needers = names holding the quest
(QC: not complete); steps from TUG do/turnin for any holder + logStep(id,k) for the rest; shared
only -> steps all names need; view.needers set, zoneSet filters the follower's plan steps.
logStep/otherStep: byId falls back to log/added steps ("1000001.idx", "1000000.idx"). BUG FIXED
(also TUG mode): Sync's made "do" step had the same GP.StepId as its TUG step -> now "o.i" .. "d"
(DecodeSteps/Horizon accept d; S.MadeDo(key)). Next-zone card uses the lowest group level.
Test 15h group_zone_test (same route both; shared only). Card's lowest-level not unit-tested.
12-19 user asked (sv): must you take quests for them to show; is the route adapted; does it work
in a group with different levels? Answered. GAP FOUND: Zone mode is not group-aware: each
route is built from own log; the planner's order (GP.PlanSteps via stepById, ids "order.index")
can't carry "log:"/added steps (guide order 1000001/1000000 not in stepById) and the follower
gets planner steps it may not have; NextZone uses own level only. Offered fix: group Zone mode
(members' logs shared, log steps encodable by quest id, shared-only respected, next-zone card
only quests everyone can take, by the lowest level).
12-19 NEXT-ZONE CARD built (user: "we should focus on those"). PUSHED, INSTALLED, ALL
TESTS OK. New NextZone.lua (toc after ClassQuests): background scan of Questie ids with
breadcrumbForQuestId>0 or giver~=ender NPC; NZ.Leads(map, player, G, forYou): giver in this
zone, ender in another, CanTake, not negative zoneOrSort (holiday/class/prof), level <= you+4;
breadcrumbs first. Main suggestions(): Zone mode + no quest step of the route in start.map ->
up to 3 cards "Leads on:/Next zone: <quest>" with Add (addQuest) + Go, first mentions TUG's
part. Scan started in questieReady. Real-data check (scratchpad lead2.py, bot world maps =
areaIds): Hillsbrad lvl 30 -> Hints of a New Plague? (Arathi), An Alarming Request (Silverpine),
Talk of the Town (STV). Test LEADS "3,1".
12-18 user: "when it's time to change zone there's usually a questline for that?" Proposed (not
built): Zone mode card when the log has nothing left in the zone: breadcrumb quests you can take
(Questie fields breadcrumbForQuestId/breadcrumbs exist in Questie/QuestieDB) and TUG's next zone.
12-18 user: "Fastest order per zone... not just the log!?" -> asked; answer "Log, zone by zone".
Router o.zone now groups by p.map: the zone you're in (start.map) if it has steps it can do on
its own, else the nearest zone's, = the stretch (fastest order); other zones after, nearest
first; a step needing another zone's step waits for it. Test ZONE "bcaedhn". ALL TESTS OK,
installed, UNCOMMITTED.
12-18 ZONE MODE REDONE (user: "det var ju detta jag vill ha ... Den ska bara strukturera vad som
går snabbast"). PUSHED, INSTALLED, ALL TESTS OK. Zone mode now = your quest log: Main (before
penalty) replaces queue with do/turnin steps whose quests are all in the log (TUG's, extras,
behindSteps) + /sf add steps + own steps "log:QC/QT:id" (LOG_GUIDE "Your quest log") for log
quests no step covers; extras={}. No TUG Take/fly/hearth steps (via-flight/voyage steps still
added). Router o.zone: tugYards=0, window R.ZONE_WINDOW=40, unlocatable/other-continent steps
moved last (no longer end the stretch); old zone-batch code removed. Tests: router ZONE "bcan",
zone_mode_test (24l). The earlier bot 31.2 h was the OLD zone mode; playthrough --zone is not
meaningful now (bot doesn't pick up quests by itself).
12-18 user: no auto Dalaran; "vi vill själv välja vilka quests vi plockar upp ... köra typ allt
för storyn". Proposed (not built, awaiting yes): a third mode "Log mode": route = do/turn-in of
every quest in the log (also non-TUG, via the /sf add step builder), shortest order, no TUG Take
steps; pick-ups via Questie's ! on the map.
12-18 user asked if Zone mode would do Google AI's Hillsbrad/Dalaran plan (lvl 29+32). Answer:
no, TUG has no City of Dalaran part (TUG author recommends it after 34-35); /sf focus City of
Dalaran (Attune 225) brings it. Data (AllClassPlan DungeonData): 92432 An Alarming Request req 30,
Emissary Jacques Hillsbrad 48.3,60.0; Modera 92457/92458 at map 1421 Silverpine 68.6,45.1;
SW quests 92456/92489. Offered: suggest the Dalaran chain in Hillsbrad at the right level.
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
PUSHED, INSTALLED; syntax-checked only, suite not rerun.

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
