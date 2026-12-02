# Handoff
Updated: 2026-12-02T17:10+01:00
Writer: Claude; repo: C:\Users\Rasmus\Documents\EgnaWowAddons (git, branch main)
Status: completed slice - prerequisites with skip-vs-run-back trade-off, TUG only; NOT yet tried in WoW

## Latest request and current task
User: there is always a trade-off between skipping a quest and running back to do
something that unlocks something; and the addon should only care about quests worth
doing, i.e. TUG. Done: off-guide log quests removed; gray/old/optional TUG pre-quests
are judged by Speed (PLAN.md "Etapp 5b").

## Repository state
- HEAD 9fc2a0e (plan + mockups only). Everything else UNCOMMITTED (whole `!Stigfinnaren/`,
  tests/, tools/, installera.ps1, README, PLAN, memory, handoff, mockups).
- Artifacts: mockup v4 https://claude.ai/artifact/VdxSN8mccNQobJnLLT7azD ;
  real render https://claude.ai/artifact/7dZCZxoKGt8zFYPTgqx656 (v3, 17:05).

## Implemented and verified
- Game: MissingPre, RequiredLevel, CanTake. Sync: up to 3 Pass1 rounds; findBlocked
  -> "kräver först: X" (+ ", som inte är värd omvägen" when X is avoided by Speed);
  rescue[pre] = { name, ids } for gray/outgrown/optional TUG pre-quests; q.after for
  Router ordering; q.minLevel (Main penalty); sync.rescue exposed.
- Speed.Value: o.unlocks(id) adds unlocked quests (+their chains) to the value,
  o.backtrack(id) yards (Main: 2 x distance player -> giver, 4000 if another zone) to
  the time; reason "inte värd att gå tillbaka: N min för X XP".
- Off-guide steps (Sync.LogStep etc.) removed everywhere; only TUG quests matter.
- Group: join for TUG quests a friend has that you CanTake (sent in T list),
  share/getFrom/blocked annotations, horizon, QuestGap, Weigh, HelperXP (unchanged).
- 17:08 `python tests/run_tests.py` -> ALLA TESTER OK (16: prereqs, trade-off near/far,
  follow-up reason, level req, TUG only, level 30 mid-zone; 17: group incl. old
  Westfall TUG quest join/share, helper kill XP, quest gap). render_ui.py clean.

## Remaining and next action
- First in-game test. Unverifiable offline: real Questie prereq data on this server,
  how the run-back estimate feels (straight-line distance x2), QuestLogPushQuest,
  fonts/icons, TGA loading, addon-message throttling, EllesmereUIDataBars vs MainMenuExpBar.
- Known gaps: Questie breadcrumbs/parentQuest unused; no meet-up logic for members in
  different zones.
- Ask before committing (work changed since last ask).
