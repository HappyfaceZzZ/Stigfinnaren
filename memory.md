# Memory

## Project
EgnaWowAddons: the user's own WoW addons. Current project: "Stigfinnaren"
(working name) – a smart leveling planner built on the TUG guide, see `PLAN.md`.

## Environment
- Game flavor: `_forever_` (Interface 16001), custom zones (Skyborne, Halls of
  Thanes, Riverglades, Dalaran City at 34-35).
- AddOns path: `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns`.
- User's other addon there: GnomeSokerPengar (Swedish naming style).

## Architecture
- Addon source: `!Stigfinnaren/` (the "!" makes it load before TUG so
  Capture.lua can wrap `Guidelime.registerGuide`; Guidelime's guide table is
  private). Game.lua = all WoW API access; Parser, Sync, Router, XP are pure Lua
  and tested by `tests/run_tests.py` (lupa, Lua 5.1) against the real TUG files;
  `tests/wow_mock.lua` fakes the WoW API + Questie to smoke-test the whole addon.
  `tests/playthrough.py` levels a bot 1-60 through the whole addon on the user's real
  QuestieDB (`--quick` is in the suite); use it to find route bugs without playing.
- Flow: Sync.Run (from game state) -> queue -> Router.Plan (Locate points:
  TUG [G] first, else Questie spawns) -> UI + Map (arrow, HBD pins). Main.lua
  re-syncs on quest/XP events and only re-plans the route when you move 40 yd.
- Speed.lua judges untaken quests by XP/min for the whole chain (decisions
  locked per level + solo/group) and feeds `store.avoid` back into Sync.
  Grind.lua indexes Questie mobs by level in the background.
- Group.lua: addon channel "Stigfinnaren" (S state, T todo step ids "order.index",
  L log, P plan, H hello). Party leader (or alphabetically first with the addon)
  plans; others show its order. Step ids require the same TUG version for all.
- `tests/wow_mock.lua` resolves SetPoint/SetSize into screen rects (Rect, DumpUI,
  DumpMinimap); `tests/render_ui.py` turns that into `mockup/riktig.html` (the real
  window, solo + group). Quest names there come from QuestieDB's baked toc
  (`## X-Quest-<id>-S`, base64 CBOR, name = key 1); the server has custom ids (9xxxx).
- Textures are our own TGAs from `tools/make_media.py` (white, tinted in code).
- TUG `[NX]` links are unreliable (wrong/missing targets, a duplicate `[N]`), so
  guide order = TUG toc/capture order, starting zones filtered by race.

## Durable decisions
- Do not copy Guidelime code/data (All Rights Reserved). Read TUG guides at
  runtime (hook `Guidelime.registerGuide` or own parser of the tag format);
  do not redistribute TUG guides.
- Questie (GPL-3) is the runtime data source for coordinates/quest requirements.
- User prefers seeing UI without launching WoW: HTML mockups and an offline
  Lua simulator with mocked WoW API.
- User communicates in Swedish, but ALL addon text is English (user, 2026-12-02:
  "Allt måste vara på engelska"): UI, chat, reasons, slash commands, README, tests,
  installer (`install.ps1`). PLAN.md and old mockups are still Swedish.
- Priority: fastest possible leveling (XP focus); professions later; Alliance
  first; route is class-agnostic but class quests must be surfaced.
- UX: no button presses (auto-complete from game events), no modes; TUG order is
  the default and deviations need a visible reason. Only button: "Later".
- Visual reference: the window style of `mockup/stigfinnaren.html` (user found it
  much nicer than a minimal tooltip-like frame). `mockup/ingame.html` uses it.
- No hosting or auto-update: the user tracks updates and reruns install.ps1.
- Ask before committing.
- Round 2 (2026-12-02): slow quests auto-skipped with a reason; group leveling with
  everyone running Stigfinnaren and one shared route; Later returns in a group.
- Catch-up help is a CHOICE (user asked): when someone is 1.5+ levels behind, or
  behind in quests (others already did them), the addon asks the group once (Yes/No
  card, synced via "C" message); `/sf catchup`. Yes = that person's most valuable steps first.
- Only TUG quests matter (user: "bara quests som är värda att göra, dvs TUG"); log
  quests outside TUG are ignored.
- Must work when installed mid-zone at any level: everything comes from game state
  (completed quests, log) and Questie prerequisites/requiredLevel. Skip-vs-run-back for a
  gray/old pre-quest is Speed's call (value includes what it unlocks, time includes
  the run back).
- Group step lists only reach ~60 steps ahead: never treat steps beyond someone's
  list ("horizon") as "only one person needs it".
- QoL/speed (2026-12-02, user: "Do them all"): Auto.lua (auto accept only route-wanted
  TUG quests, hand in TUG quests, Shift pauses; rewards: an upgrade is left to the
  player, otherwise highest sell value; auto flight on "fly" steps; vendor sell/repair;
  bag warning), Buttons.lua (secure quest-item + target buttons, only changed out of
  combat; Bindings.xml), Clock.lua (real seconds per quest, per account in
  StigfinnarenDB.questTimes, used by Speed.Value instead of the estimate), GP.Meet
  (meet-up card when the group is split). Each part has a /sf toggle.
- Settings: Options.lua (options page under AddOns, Settings API with InterfaceOptions
  fallback) and MinimapIcon.lua (LibDBIcon from Guidelime/Questie so EllesmereUIMinimap
  can collect it; own button if missing). All switches go through Main's SF.SetOption.

- README pictures in docs/images/ are generated from the real addon code: `python tools/make_readme_images.py` (needs Chrome/Edge). Regenerate them after UI changes instead of editing PNGs.
- Chores.lua: gray-quest abandon, flight-path reminders, hearth bind, trainer, supplies, old quest items, quest tracker, session summary. Destructive actions (abandon, delete) only after a Yes click on a card. The window shows at most 2 suggestion cards: more runs off screen.
- Partner addons (Partners.lua): when Leatrix Plus or AllClassPlan already does a job, Stigfinnaren steps aside instead of duplicating it. Do not copy their code (AllClassPlan is GPL-3.0).
- Stigfinnaren is the harness (user: "Kör allt", 2026-12-03): one addon per job; Partners.lua reads the other addons' own settings (keys verified in their installed code). Changing another addon's setting only via "Use Stigfinnaren" after a confirm popup, and only where the setting is read live (Ellesmere, OneForAll). Never write LeaPlusDB: Leatrix overwrites it at logout, so only show where to turn it off. Insights.lua pulls data in read-only (GearQuestForever, OneForAll dungeons) and always guards with type checks/pcall.
- First-time setup (Setup.lua, user request 2026-12-03): what we decided is labeled "Recommended" (settings preset, recommended owner per job, recommended addons: Questie, GearQuestForever, Leatrix Maps, Attune, OneForAll). User decision 2026-12-03: AllClassPlan is not needed (OneForAll's info bar element "trainer" does the trainer reminder); setup lists it as "not needed". Questie's tracker is turned off from the setup (flag + QuestieTracker:Update, like its own toggle). Keep new defaults and the RECOMMEND tables in sync when decisions change.
- Guidelime must stay installed and enabled: the TUG toc has `Dependencies: Guidelime`. Stigfinnaren keeps it quiet instead (window hidden; its auto accept/turn-in/flight turned off via Who does what / setup).
- Taint on Forever (learned 2026-12-03): Forever blocks Blizzard actions (gamepad action bars, Logout/Exit) after Blizzard UI code ran with our taint. Never call Blizzard UI Lua from addon code (ShowUIPanel, ToggleWorldMap, WorldMapFrame:SetMapID, QuestLog_*, QuestWatch_Update, StaticPopup_Show, legacy SelectQuestLogEntry/AddQuestWatch), never write Blizzard tables (UISpecialFrames, StaticPopupDialogs). On the modern quest log use only C_QuestLog functions, and only for something the player clicked; the tracker chore is off there. Questie (Modules/TaintWatch, QuestieCompat) is the reference for what is safe.
- Route line terrain (2026-12-03): no addon-readable terrain/road data exists, so walkability is learned from the player's own walking (Trails.lua trails, Map.lua zone crossings) in StigfinnarenDB; nothing hardcoded.
- Follow the part you're in (user, 2026-12-07: "when you start a guide, follow the guide"): steps left in parts you've outgrown (Sync step.leftover) and log hand-ins TUG never does only come along when the route passes within Router.DETOUR, unless a quest on the route needs them first. In a group the route leader's part decides what's old (user 2026-12-07); catch-up Yes keeps the behind player's old steps.
