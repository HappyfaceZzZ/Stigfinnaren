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
- User communicates in Swedish.
- Priority: fastest possible leveling (XP focus); professions later; Alliance
  first; route is class-agnostic but class quests must be surfaced.
- UX: no button presses (auto-complete from game events), no modes; TUG order is
  the default and deviations need a visible reason. Only button: "Senare".
- Visual reference: the window style of `mockup/stigfinnaren.html` (user found it
  much nicer than a minimal tooltip-like frame). `mockup/ingame.html` uses it.
- No hosting or auto-update: the user tracks updates and reruns installera.ps1.
- Ask before committing.
- Round 2 (2026-12-02): slow quests auto-skipped with a reason; group leveling with
  everyone running Stigfinnaren and one shared route; Senare returns in a group.
- Catch-up help is a CHOICE (user asked): when someone is 1.5+ levels behind, or
  behind in quests (others already did them), the addon asks the group once (Ja/Nej
  card, synced via "C" message); `/sf ikapp`. Ja = that person's most valuable steps first.
- Only TUG quests matter (user: "bara quests som är värda att göra, dvs TUG"); log
  quests outside TUG are ignored.
- Must work when installed mid-zone at any level: everything comes from game state
  (completed quests, log) and Questie prerequisites/requiredLevel. Skip-vs-run-back for a
  gray/old pre-quest is Speed's call (value includes what it unlocks, time includes
  the run back).
- Group step lists only reach ~60 steps ahead: never treat steps beyond someone's
  list ("horizon") as "only one person needs it".
