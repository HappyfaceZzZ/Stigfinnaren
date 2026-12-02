# Stigfinnaren

Smart leveling guide for WoW (`_forever_`) built on the TUG guide. It follows you
automatically: no clicks, and it finds the right step even if you did things out of order.

## Install

```powershell
.\install.ps1             # copies the addon into WoW
.\install.ps1 -Dev        # links the project folder, changes show after /reload
.\install.ps1 -Uninstall
```

Needs Guidelime and GuideLime_TUGs_Forever. Questie is strongly recommended: places,
mob levels and elite info come from it. If you level in a group, everyone should have
Stigfinnaren.

## In game

Everything can be set on the **options page** (Esc > Options > AddOns > Stigfinnaren)
or with the **minimap icon**: left-click shows/hides the window, Shift-click switches
to one-line mode, right-click opens the options. The commands below do the same.

| Command | Does |
|---|---|
| `/sf` | show/hide the window |
| `/sf options` | open the options page (also Esc > Options > AddOns > Stigfinnaren) |
| `/sf minimap` | minimap icon on/off |
| `/sf compact` | switch to/from one-line mode (or click `-` in the title) |
| `/sf arrow` | arrow to the next target on/off |
| `/sf map` | dots on the minimap and world map on/off |
| `/sf reset` | move the window and arrow back |
| `/sf guidelime` | keep Guidelime's own window / hide it |
| `/sf class` | show suggestions (class quests, grind) you pressed Later on again |
| `/sf pace` | your measured pace (seconds per kill) |
| `/sf group` | who in the group has Stigfinnaren, and who leads the route |
| `/sf catchup` | change the group's answer to "help the one behind catch up?" |
| `/sf auto` | auto accept / turn in TUG quests on/off |
| `/sf fly` | auto flight to the step's destination on/off |
| `/sf vendor` | sell gray items and repair at vendors on/off |
| `/sf buttons` | quest item and target buttons on/off |
| `/sf sound` | sound when a step is done on/off |
| `/sf debug` | show all errors in chat |

### Speed helpers (all on by default)

- **Auto quests:** TUG quests the route still wants are accepted, and TUG quests
  are handed in, as soon as you talk to the NPC. Hold **Shift** to do it yourself.
  Other quests are never touched.
- **Rewards:** if none of the choices is an upgrade you can use, the one that sells
  for the most is taken. If one looks like an upgrade, you pick (chat says which).
- **Flights:** on a "Fly to" step the flight master flies you there.
- **Vendor and bags:** gray items are sold and your gear repaired when you open a
  vendor. When 3 or fewer bag slots are left, chat warns once and the now card says so.
- **Buttons** (under the arrow, Shift-drag to move): the quest item the step needs,
  and a button that targets the next objective mob.
- **Quest clock:** the time you really spend on each quest is stored per account and
  used instead of the estimate the next time the addon decides whether a quest is
  worth it (`/sf pace` shows how many quests are measured).
- **Group:** when the group is split up, whoever is away from the next step gets a
  "meet the group" card; members in another zone show their zone name.
- **Done:** a sound and a short gold flash when a step is done.
- **Key bindings:** Esc > Key Bindings > AddOns > Stigfinnaren (window, Later, quest
  item, target).

## Test without WoW

```powershell
python tests\run_tests.py
```

Runs the addon's own Lua (5.1, same as WoW) against the real TUG files, and the whole
addon on a fake WoW (`tests/wow_mock.lua`). Needs `pip install --user lupa`.

```powershell
python tests\render_ui.py
```

Draws the real window (solo and group) to `mockup/riktig.html`, from the frames,
sizes and colors the code actually creates. Fonts and the game's icons are approximate.

The addon's own textures (pill, stripes, dot, arrow) are made with
`python tools\make_media.py` and live in `!Stigfinnaren/media/`.

## Files

- `!Stigfinnaren/` – the addon. The folder name starts with `!` because it must load
  before the TUG guide.
- `PLAN.md` – the plan and decisions. `mockup/` – HTML mockups, and `riktig.html`,
  which is drawn from the code.
- `tools/make_media.py` – makes the textures. `tests/` – tests and the renderer.
