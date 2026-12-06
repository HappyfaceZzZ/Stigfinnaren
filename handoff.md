# Handoff
Updated: 2026-12-06 (user asked if GitHub has the latest)
Writer: Claude; repo: C:\Users\Rasmus\Documents\EgnaWowAddons (git, branch main)
Status: bot slice committed and pushed on 12-06 (user said "Ja, pusha")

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
