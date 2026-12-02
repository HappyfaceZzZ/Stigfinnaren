# Memory

## Project
EgnaWowAddons: the user's own WoW addons. Current project: "Stigfinnaren"
(working name) – a smart leveling planner built on the TUG guide, see `PLAN.md`.

## Environment
- Game flavor: `_forever_` (Interface 16001), custom zones (Skyborne, Halls of
  Thanes, Riverglades, Dalaran City at 34-35).
- AddOns path: `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns`.
- User's other addon there: GnomeSokerPengar (Swedish naming style).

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
- WoW addons have no internet access: updates go via installera.ps1 /
  scheduled task writing UpdateInfo.lua + in-game addon-message version check.
