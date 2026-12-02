# Handoff
Updated: 2026-12-02T19:50+01:00
Writer: Claude; repo: C:\Users\Rasmus\Documents\EgnaWowAddons (git, branch main)
Status: completed slice - English translation, 8 speed/QoL features, options page + minimap icon; committed (307e9ce) and merged into main; NOT yet tried in WoW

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
20:00 user: "Push to github". Blocked: no git remote and no GitHub CLI (gh) installed;
Git Credential Manager is set up. Asked the user to create an empty repo on GitHub
(private recommended, no README) and paste its URL; then `git remote add origin <url>`
and `git push -u origin main`. Repo files checked: no secrets or personal data.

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
- Suggested commit: "English UI and speed/QoL helpers (auto quests, buttons, quest clock)".
