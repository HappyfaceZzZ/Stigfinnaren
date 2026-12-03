# Handoff
Updated: 2026-12-03T17:05+01:00 (user asked whether the wrong order is fixed: yes in code and tests, not seen in game; Zoram case can't be retested in game, the fix shows on future routes). 13:30 user retold the case (statue taken, arrow to the island for naga, Talen a short way back unlocks Ruuzel) and wants to talk it through; user said yes, plus "another color" and "the map too". 13:50 built: Router.Unlocks(route, step) (QA later whose q.after is a QT of the step); Main sets info[current].unlocks (names) and info[s].unlocked; Now card line "Unlocks: X - hand in first" in new color SF.color.unlock (teal); Next rows of those steps teal; map pins for them gray dot tinted teal + tooltip "Opens with the step before it". Tests: Unlocks unit (Zoram) + UI card/row color. README paragraph. ALL TESTS OK, installed; not seen in game. 14:10 user: each quest its own color (same for take/do/turn-in), map too. Built: Core.lua SF.QUEST_COLORS (8), SF.AssignQuestColors(ids) (keeps a shown quest's color, new quest gets least-recently-used free color), SF.QuestColor(id), SF.StepQuest(step); Main assigns for shown steps + unlocked ids, info[s].color; UI: Now title + Next row names in quest color, "Unlocks:" names in their color; Map pins = gray dot tinted with quest color (kind no longer shown by pin color; tooltip has the label). Tests: QCOLORS unit, FLOW_COLORS end-to-end, UNLOCK_UI. ALL TESTS OK, installed
Writer: Claude; repo: C:\Users\Rasmus\Documents\EgnaWowAddons (git, branch main)
Status: split-group mode reviewed, fixed, committed and pushed to origin/main (see git log)

## Latest requests and what was done
1. **Logout and Exit blocked.** The user saw "!Stigfinnaren has been blocked from an action only available to the Blizzard UI" and couldn't log out. General.log still had Blizzard_GamepadActionBars "secret boolean (execution tainted by '!Stigfinnaren')" at 12:57–12:59, after the earlier OpenQuest fix, so there were more sources. Fixed (rule recorded in memory.md):
   - Chores.Track (quest tracker follows the route):
     - Called legacy AddQuestWatch/RemoveQuestWatch and `QuestWatch_Update` on every refresh. Questie's TaintWatch polls ObjectiveTrackerFrame.dirty and the ManagedFrameContainers, and treats watch changes as risky.
     - Now does nothing when `G.ModernQuestLog()` (C_QuestLog.SetSelectedQuest exists). The QuestWatch_Update call is removed.
     - Options and README text say the tracker is off on Forever.
   - Game.lua `G.ModernQuestLog()` and `G.SelectQuest(id)`:
     - Modern clients use only C_QuestLog.
     - `ReadLogXP` reads `GetQuestLogRewardXP(questID)` without selecting anything.
     - `ShareQuest` uses SelectQuest + QuestLogPushQuest.
   - Chores.AbandonQuests uses `C_QuestLog.SetAbandonQuest/AbandonQuest` on modern clients.
   - Setup.lua no longer adds to `UISpecialFrames`, because Esc ran Blizzard's window closing tainted.
   - Addons.lua: StaticPopup replaced by its own `A.Ask(message, onYes)` box (`A.asking`).
   - The earlier OpenQuest fix stays (C_QuestLog.SetSelectedQuest + C_Map.OpenWorldMap; nothing in combat or gamepad mode).
2. **Ruuzel.** The user was sent north to the naga before handing in The Ancient Statuette to Talen, and would have to run back and forth.
   - Root cause (general, not quest-specific): Router step 4 only had 2-opt reversals. Greedy nearest-first picked Do Zoram Strand (radius 120, slightly closer than Talen), and no reversal could move it after Do Ruuzel.
   - Fix in Router.lua `improve(ord, from)`:
     - Moves pieces of 1–3 steps (or-opt) plus 2-opt, priced first from the changed legs (cheap), then checked with `valid` and the full `total`.
     - Starts from both the greedy order and TUG's order.
     - Step 5 (keep the Now step) compares against the best route that still starts with it (`improve(keep, 2)`), so the Now step doesn't jump.
   - The user objected to "a test for one case". The general test is 150 random routes (3 quests with a follow-up) checked against brute force:
     - Old router: worst 45%, longer than TUG's order in 7 of 150.
     - New router: average 0.3%, worst 14.1%, never longer than TUG.
     - A window of 24 steps plans in 14 ms (test limit < 60).
   - The real Zoram case is kept as an example test.
3. **Trails (earlier today):** Trails.lua, Map.Path with trails, continuous dot spacing, `/sf trails [forget]`. See README.

## Latest: corpse arrow (14:40), fly auto-check + Done button (15:30): committed as 26cdc79 and pushed to origin/main
User: "when you are dead the arrow should point to the corpse". Built: Game.Corpse() (C_DeathInfo.GetCorpseMapPosition on the player's map, then parent maps up to 4 levels, like Guidelime; only while UnitIsDeadOrGhost); Map: M.corpse / M.Current() override the step target with label "Your corpse", refreshed on PLAYER_DEAD/ALIVE/UNGHOST/ZONE_CHANGED_NEW_AREA and checked once a second in UpdateArrow. Test CORPSE (parent-map lookup, back to the step after UNGHOST). README arrow line. ALL TESTS OK, installed; not seen in game. Not committed yet (ask).

14:50 user asked "already back to redridge?" (Next: hearth, Fly to Redridge, Legend of Stalvan). Correct per TUG: 23-24 Ashenvale has 3 steps left, next part 24-25 Duskwood starts "Fly to Redridge Mountains" and walks into Duskwood (no Darkshire flight path yet, it's picked up in that part). No code change. 14:55 user: "leave at 23?" Answered: yes, ~23.45 after the two hand-ins (9 250 + 1 930 + 2 150 of 29 400), about half a level behind TUG; keep going, Duskwood quests fit and the gap closes; no grinding.

15:30 user (screenshot in Lakeshire, Now "Fly to Redridge Mountains", "no map position", not checked off): "add a way to mark done; no arrow; not auto-checked". Built (uncommitted with the corpse arrow): Chores.FlyArrived(dest, zone, subzone) + Main tick marks a fly step sticky-done when you land (UnitOnTaxi true->false) or are in the destination zone/town; Chores.NearestFlightMaster(from, Dist) (known taxi nodes, else Questie flight masters) is the fly step's point (arrow); Now card "Done" button (green, where Later sits) on steps without a quest -> UI.onDone sets StigfinnarenChar.sticky[step.key]. Tests FLY, FLY_TICK. README. ALL TESTS OK, installed.

15:45 user: "anything to make questing together easier? I did Ashenvale (few quests?), now in Duskwood; my friend is about to start Ashenvale - what should he do?" Answered (no code): friend does 23-24 Ashenvale solo (short; mostly hand-ins of Darkshore quests = cheap XP), the user meanwhile does things that don't use up shared Duskwood quests, then party up with the shared route and catch-up. Offered to build a "split group" helper (each member's part + time left in the Group section, a card that says who should wait / what the one ahead can do meanwhile). Awaiting answer.

## Latest: split-group mode (16:30, uncommitted)
User said yes to the split-group helper. Built:
- Group.lua: state message carries part (fields 9-11: order, secs left, name); `GP.Split(mine, others, dist)` (different parts AND >1500 yd / other continent / no position -> {ahead, behind, iAhead, iBehind}); `GP.Hold(queue, behindMembers)` holds QC/QT steps a behind member has in todo or beyond their horizon; `GP.Horizon(m)`; "W" message = waits; `GP.myWait`.
- Main.lua: `partLeft(sync)` (45 s per todo step + objectives at your pace); split -> no shared view, own route, hold when waiting; members rows with part; cards "splitwait" (ask: wait? / keep waiting?) and "split" (behind: who is ahead, waiting or not; Later snoozes 10 min); status "ahead of the group" / "waiting for X" / "X is ahead"; `/sf wait` toggles.
- UI.lua: group row right side "part, ~N min" (part shortened). README paragraph + command.
- Tests 15b: 11 split cases, three players, Hold, horizon, state round trip, two clients end to end (ask, wait holds, No brings back, same part -> shared route). ALL TESTS OK, installed; not seen in game.

16:40 user: "missed many Darkshire quests? very little in Ashenvale". Checked TUG files (no code change): 23-24 Ashenvale is 48 lines, ~11 new quests + ~9 hand-ins of 18-20 Darkshore quests (4763, 2139, 87760, 951, 98013, 993/994 escort, 5713, 967, 945); Ashenvale returns in 27-28 and 34-35. Guidelime shows 18-20 Darkshore was run. Completed-quest list not readable offline; suggested /sf quest <name> in game. Split-group work still uncommitted.

17:05 review before commit (user asked): fixed `/sf wait` clash (already the groupWait option toggle, checked first) -> new command `/sf hold`; GP.myWait reset when the group ends; removed unused lastSplit; README image group-split.png (render_ui.split scenario) showed truncated row name and card text -> GP.ShortPart, XP bar hidden on split rows, shorter card texts. Tests added for /sf hold and reset. ALL TESTS OK, images regenerated, installed. Known limit: a member's part = first todo step's guide, so a leftover non-behind step in an earlier part makes them look behind.

## Repository state
- 14:25 user: "uppdatera readme bilder och sen commita å pusha". README images were regenerated (tests/render_ui.py now tints gray Indicator pins with the quest color), ALL TESTS OK, and everything since 39a31d2 was committed in one commit and pushed to origin/main.

## Implemented and verified
- 13:18 `PYTHONIOENCODING=utf-8 python -W ignore tests/run_tests.py` → ALL TESTS OK. New checks:
  - "on Forever's quest log..." fails without the tracker guard (verified).
  - "asks first, in its own box".
  - The random-route checks.
  - "hand in first when the next quest sends you back".
- install.ps1 run.
- Not verified in game: whether Logout and Exit work now, and whether the gamepad errors are gone. Look at General.log after the next session.

## Remaining and next action
- The user logs in. If the blocked popup or the GamepadActionBars errors still appear, check General.log. Remaining suspects:
  - Settings.OpenToCategory (/sf options, minimap right-click).
  - The auto quest/gossip/taxi calls (Questie does the same and notes them).
  - The secure item/target buttons.
