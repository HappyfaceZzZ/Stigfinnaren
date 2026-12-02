# Handoff
Updated: 2026-12-03T01:00+01:00
Writer: Claude; repo: C:\Users\Rasmus\Documents\EgnaWowAddons (git, branch main)
Status: completed slice - harness + tips built and tested offline (uncommitted); last push 81b283d; NOT yet tried in WoW

## Latest request and current task
User (Swedish): "Kör allt" to the harness proposal: (1) who-does-what page with conflicts,
(2) fix buttons that turn a job off in other addons (verified settings, after a confirm),
(3) pull info from GearQuestForever / OneForAll / AllClassPlan, plus new QoL: rested-XP
reminder and group "wait for X". All done offline. Next: user decides on commit/push
(ask once; earlier commit questions for Chores/Partners were passed over).

## Repository state
- main at 81b283d (= origin/main). Uncommitted: new `!Stigfinnaren/Chores.lua`,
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
- Ask user about commit + push.
- Unverified in game: all Chores APIs (BuyMerchantItem lots, GetTaxiMapID/TaxiNodePosition,
  binder option, ConfirmBinder, AbandonQuest, DeleteCursorItem, quest watch vs Questie);
  whether Ellesmere/OneForAll pick up changed settings without /reload (code reads them
  live); GQ.Data method names/return shapes; OneForAll.DUNGEONS field names on the
  installed version; UnitCharacterPoints on this client; Settings subcategory API.
- Older unverified list: gossip questID APIs, secure buttons, Questie fields, PlaySound id,
  Settings.OpenToCategory, LibDBIcon collected by EllesmereUIMinimap.
