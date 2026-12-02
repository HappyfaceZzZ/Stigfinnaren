# Handoff
Updated: 2026-12-02T11:30+01:00
Writer: Claude; repo: C:\Users\Rasmus\Documents\EgnaWowAddons (not a Git repo)
Status: active – plan draft 2 + mockup v1 delivered, waiting for feedback

## Update 2026-12-02 (turn 2)
- User decisions: goal = fastest/smoothest leveling, XP focus now, professions
  later, Alliance only for now, class-agnostic route but notify about class quests.
  Recorded at top of `PLAN.md` ("Beslut").
- Assumed defaults (not yet confirmed by user): own window hiding Guidelime's;
  dungeons as opt-in branch via "Jag har grupp".
- Mockup v1: `mockup/stigfinnaren.html`, published privately at
  https://claude.ai/artifact/5qhTWHkqDRAVvsCwWx3ngX (example scenario: lvl 22,
  Deadmines done, Redridge route; quest names/XP are illustrative, not verified).

## Update 2026-12-02 (turn 3)
- User feedback: smarter, NO button presses, drop "Jag har grupp", add a
  "do later with friends" button. Decisions recorded in PLAN.md "Beslut".
- Mockup v2 published to same URL: self-playing demo (player moves, steps
  auto-complete via toasts, scripted detour triggers re-plan, greedy XP selection
  + nearest-neighbour routing, hearth logic, "Senare" list). Only JS syntax
  checked with `node --check`; not visually reviewed in a browser.

## Update 2026-12-02 (turn 4)
- User asked: difference between "Max XP" and TUG? Explained: TUG = hand-made,
  near-optimal for a perfect run in order; Stigfinnaren wins only where reality
  differs. Proposed: drop modes, TUG order is default, deviate only with a
  concrete reason, and count quest-chain value (not naive XP/min).
  User said yes (turn 5); recorded in PLAN.md "Beslut".

## Update 2026-12-02 (turn 5)
- User wants an install script that "solves everything" + update awareness.
  Designed in PLAN.md "Installation och uppdateringar": installera.ps1
  (find WoW, check deps, install w/ backup, -Dev junction), optional scheduled
  update check writing UpdateInfo.lua, in-game version check via addon messages,
  dependency-change detection. Nothing implemented yet.
- Env: git 2.53 available, `gh` CLI NOT installed; folder not a git repo yet.
- Open question to user: where to host releases (proposed GitHub repo).

## Update 2026-12-02 (turn 6)
- Decision: no hosting, no auto-update; user tracks updates manually
  (PLAN.md updated). Local git repo created (branch main) with initial commit.
- In-game mockup: `mockup/ingame.html`, published privately at
  https://claude.ai/artifact/VdxSN8mccNQobJnLLT7azD (16:9 WoW-like screen:
  frame under minimap, waypoint arrow, minimap route, projected XP bar, chat line,
  one-line mode toggle, numbered callouts). Checked once in browser pane; fixed
  `[hidden]` CSS and a callout overlap after that look (not re-checked).
- Earlier mockup: https://claude.ai/artifact/5qhTWHkqDRAVvsCwWx3ngX.
- Next: user feedback on in-game look, then Etapp 1 (addon skeleton, TUG import,
  sync) + installera.ps1 -Dev., then start Etapp 1 (addon skeleton + TUG import
  + smart sync) and an offline Lua test harness.

## Latest request and current task
User wants their own WoW addon ("Stigfinnaren", working name) that is much smarter
than Guidelime: uses the TUG guide but re-plans from actual state (e.g. Deadmines
done early), shows run route, maximises XP, and levels chosen professions
(e.g. Mining + Blacksmithing) alongside. Order: plan first -> user approves ->
HTML mockup (user does NOT want to start WoW to see it). No addon code yet.

## Repository state
- Only file: `PLAN.md` (plan draft 1, Swedish), plus this handoff and memory.md.
- WoW install: `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns`
  (Interface 16001). Relevant: Guidelime 6.026, GuideLime_TUGs_Forever 1.40,
  Questie 12.15.0 + QuestieDB (GPL-3).

## Findings
- Guidelime current step = first incomplete, non-skipped step
  (`Guidelime/CurrentGuide.lua` ~line 850-945); no re-planning.
- TUG guides are `Guidelime.registerGuide([[...]])` text with tags
  `[QA id]`, `[QC id]`, `[QT id]`, `[F ...]`, `[G x,y zone]`, `[A race]`, `[CI ...]`.
- Guidelime license: All Rights Reserved -> do not copy its code/data.

## Remaining and next action
- Get user answers to open questions in PLAN.md section 7.
- After approval: build HTML mockup (addon window + map route + professions panel).
