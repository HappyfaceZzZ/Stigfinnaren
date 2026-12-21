<p align="center">
  <img src="docs/images/banner.png" alt="Stigfinnaren – the leveling route that follows you" width="100%">
</p>

<p align="center">
  <b>A smart leveling route for World of Warcraft (<code>_forever_</code>), built on the TUG guide.</b><br>
  No clicking through steps. It sees what you have done, finds the fastest order, and keeps your group together.
</p>

<p align="center">
  <img alt="Interface 16001" src="https://img.shields.io/badge/interface-16001-e2b549?style=flat-square">
  <img alt="Version 0.1.0" src="https://img.shields.io/badge/version-0.1.0-8b6fd6?style=flat-square">
  <img alt="Lua 5.1" src="https://img.shields.io/badge/Lua-5.1-2c2d72?style=flat-square">
  <img alt="Tested offline" src="https://img.shields.io/badge/tests-offline%20Lua%20suite-3fa66a?style=flat-square">
</p>

---

## Why Stigfinnaren?

A normal guide is a list you tick off by hand. Do one quest out of order and you are
scrolling to find your place again. Stigfinnaren ("the pathfinder") reads the TUG guide
the same way, but treats it as a **map of what is left** instead of a checklist:

- **It follows you.** Quests you take, finish or hand in are checked off automatically,
  in any order. Walk off-route and it simply picks the nearest thing worth doing.
- **It picks the order.** It keeps to TUG's order and only leaves it where that saves a
  real run, so you stop running back and forth. The Now step stays while you're at it or on
  your way to it; it only changes when you clearly head somewhere else. A quest that is
  ready to hand in and whose NPC is near you or the route is handed in on the way, even when
  TUG has it later (a quest never gives more XP for waiting; what it opens still waits for TUG).
- **It skips slow quests.** Every quest gets an XP-per-minute value for its whole chain,
  learned from *your* pace. Quests far below the route's normal rate are skipped, and it
  tells you why.
- **It knows where you stand.** Your level is compared with where TUG expects you to be,
  with XP/hour, time to next level and steps left.
- **It levels with friends.** Everyone with the addon shares one route, and the one who
  falls behind can be helped to catch up.

## Getting started

1. **Install the guide.** With the CurseForge app, install
   [Guidelime](https://www.curseforge.com/wow/addons/guidelime), the TUG guide
   (GuideLime_TUGs_Forever) and, strongly recommended,
   [Questie](https://www.curseforge.com/wow/addons/questie). Also recommended:
   GearQuestForever, Leatrix Maps, Attune and OneForAll (the setup shows which you have).
2. **Install Stigfinnaren.** Download this repository and run `.\install.ps1` in
   PowerShell. It finds WoW, checks the addons above and copies Stigfinnaren in.
3. **Log in.** The first time, a short setup opens (see below). Then the window appears
   below the minimap. There is no guide to pick:
   Stigfinnaren chooses the TUG parts for your faction and race, reads your quest log
   and finished quests, and starts at the right step, even on a character you have
   played before.
4. **Follow the arrow.** It points at the current target and shows the distance. Talk to
   the quest givers: TUG quests are accepted and handed in for you (hold **Shift** to do
   it yourself). Steps check themselves off as you go.
5. **Use the buttons.** When a step needs a quest item, it appears under the arrow; the
   button next to it targets the mob you need. Both can be put on keys
   (Esc > Key Bindings > AddOns > Stigfinnaren).
6. **Skip what you don't want.** Press **Later** on any step or suggestion: it asks first and
   says what happens (see *Later* below).
   Right-click the minimap icon for the options.
7. **Bring friends.** If everyone in the party has Stigfinnaren, you share one route
   automatically. Nothing to set up.
   Only grouped for fun? `/sf solo` (or **Level on your own in a group** in the
   options) keeps your own route, and the group cards stay away. **Later** while grouped hides a quest for
   now; solo, Later quests are kept for when you play with friends.

Type `/sf help` in game for every command.

### First-time setup

The first time you log in, four short pages:

1. **Your addons:** what Stigfinnaren needs (Guidelime, TUG), what we **recommend**
   (Questie, GearQuestForever, Leatrix Maps, Attune, OneForAll), and the ones you already have
   that work together with it. Missing ones are marked, so you know what to install.
   AllClassPlan shows up as *not needed* if you have it: OneForAll's info bar already shows
   new trainer spells, and AllClassPlan's reminders can't be switched off.
2. **How much should it do?** **Recommended** is what we tuned for the fastest leveling;
   **Only show the way** keeps just the window and the arrow. Any switch that differs from
   the recommended setup is marked.
3. **Who does what:** each job (accepting quests, selling junk, ...) with the addon that
   does it now and the one we recommend. **Use Stigfinnaren** (or **Use all recommended**)
   moves a job over and turns it off in the other addon. That includes Questie's own quest
   tracker, which is hidden at once (no `/reload`), so you don't get two quest lists.
4. **Ready:** the few commands worth knowing.

<p>
  <img src="docs/images/setup-addons.png" width="32%" alt="Setup: your addons">
  <img src="docs/images/setup-settings.png" width="32%" alt="Setup: recommended settings">
  <img src="docs/images/setup-jobs.png" width="32%" alt="Setup: who does what">
</p>

Run it again any time with `/sf setup` or the button on the options page.

**What stays on screen:** after **Use all recommended**, the Stigfinnaren window is the one
to follow. Guidelime's window is hidden and Questie's tracker is off. Still shown: Questie's
quest marks on the map and minimap, the minimap buttons of your addons (OneForAll or Leatrix
Plus can gather them), and the other addons' own windows when you open them.

## A tour

### The window

<table>
<tr>
<td width="340" valign="top"><img src="docs/images/window.png" alt="The Stigfinnaren window" width="332"></td>
<td valign="top">

**Top:** your level and how far ahead of (or behind) TUG you are. The striped part of
the bar is the XP waiting in quests you can already hand in.

**Now:** the one thing to do next, with the XP it gives, how far away it is, and why it
was picked. Click the card to open the map at the step
with the quest selected (not in combat or controller mode).

**Later** never moves a quest without saying where it goes. It opens a small question under Now
(on a Next row: hover it, then Later):
- **Skip for now**: the quest leaves the route and comes back by itself at a good time: when the
  route passes near it again (at least a few steps on), or else at the end of the TUG part it's
  in. The question names that step, e.g. *Back when the route passes it again, after Turn in:
  Encroaching Gnolls (~17 steps).*
- The second choice depends on the quest: **Save for a group** (solo: out of your route until you
  group up), **Not today** (in a group: out for this session), **Remove it** (a quest you added)
  or **Out of the focus** (on the focus tab).
- **Cancel** leaves everything as it was.

Every quest you put off is listed under **Later** at the bottom, with *back in 3 steps*, *for a
group* or *not today*; **Do now** brings it back at once.

<p><img src="docs/images/later.png" width="45%" alt="Later asks: skip for now or save for a group"></p>

Steps without a quest check themselves off where they can: **Fly to** when you land or are
already in that zone (the arrow shows the way to the nearest flight master meanwhile).
Anything else has a **Done** button on the card.

Each quest has its own color, the same for taking, doing and handing it in, in the window
and on the map pins, so you can see which pin belongs to which quest. When handing something
in opens a quest further along (hand in the statuette, then Talen gives you Ruuzel), the card
says **Unlocks: …** in that quest's color, so you hand in first instead of running past.

Hover any step for **Why this quest?**: whether it's in your log or done, what it needs
first, and whether Questie says you can take it.

**Next:** the following steps with XP and time estimates. Icons show the kind of step:
take `!`, hand in `?`, kill, use the hearthstone, fly.

**Suggestions:** class quests and grind spots that are not in TUG but are worth knowing
about. **Later** hides them until `/sf class`. A better item in your bags shows up here too
(see below). The most important cards come first (the group, then what costs you time now),
three at a time; **+2 more** shows the rest. Cards with a place say how far it is
("705 yd, ~2 min"), and **Go** points the arrow there until you arrive or press it again.
**Add to route** on a class quest puts its take, do and hand-in steps into your route, wherever
they fit best ("you added it"); **Later** on one of those steps takes it out again.

**Find a quest:** the magnifier next to the title opens a search box over the window. Type part of any
quest's name (or its id): also quests TUG doesn't have, like Attune's dungeon quests or class
quests. Each result says whether it's done, in your log, on your route or added, and
*inside Deadmines* when it's done in a dungeon. Click one to add it to your route, together
with the quests you need before it, in the right order (the box closes), or press **Focus** on it (below). A step done inside a dungeon has no
arrow; it waits at the end of your route (and comes first while you're inside), with an
"inside …" chip. **Later** on one of its steps takes the quest out again.

**Focus on a dungeon:** click the dungeon line under *Good to know* (or `/sf focus deadmines`).
Two tabs show up over Now: **TUG** and **The Deadmines 2/5**. The tab you pick is the route:
Now, Next and the arrow below it follow either TUG or only that dungeon's quests (from Attune
and TUG, also the ones TUG doesn't have, with the quests they need first). A step done inside
the dungeon says *inside The Deadmines* in Next. Hover the dungeon's tab for all its quests
(done, *needs X first*, *inside …*); **x** stops the focus and the tabs go away.
**Later** on a step while the focus tab is on takes that quest out of the focus (TUG keeps it);
focus again to get it back.

**Focus on any quest:** **Focus** on a search result (or `/sf focus <quest name>`) does the same
for one quest: its tab is the quest and the quests you still have to do before it, and the route
is only those until it's handed in. Then the focus ends by itself and you're back on TUG.

<p><img src="docs/images/focus.png" width="45%" alt="The TUG and dungeon tabs over Now"></p>

**Size:** drag the bottom-right corner to make the window wider and show more steps under
Next (3 to 10). Ctrl + mouse wheel on the title makes it bigger or smaller. `/sf reset` puts
it all back.

</td>
</tr>
</table>

### On screen

<p align="center">
  <img src="docs/images/screen.png" alt="The full screen: arrow, item button, minimap route and window" width="100%">
</p>

- **The arrow** points at the current target and shows the distance. When you die it points
  at your corpse until you are alive again.
- **The item button** under it holds the quest item the step needs (here 3 left). A second
  button targets the next mob for the objective. Shift-drag to move them.
- **Minimap and world map** get a dotted route through the next targets. The way to the
  next stop is bright, later legs are faint, and the line ends where you fly, hearth or take a boat.
  The game has no road or terrain data, so Stigfinnaren learns from where you walk: it
  remembers the ground you've covered as trails, and a leg follows a trail you've walked when
  one connects the stops (around the mountain instead of over it). A leg into another zone goes
  through a pass you've used, and until it knows one the line stops at the last stop in your
  zone. The more you play, the better the line gets (`/sf trails`).
- **The minimap icon:** left-click shows the window, Shift-click switches to one-line mode,
  right-click opens the options.

### One-line mode

<p align="center">
  <img src="docs/images/compact.png" alt="One-line mode" width="332">
</p>

When you want the screen to yourself, `/sf compact` (or the `-` in the title) shrinks the
window to the current step only.

### Leveling in a group

<table>
<tr>
<td align="center" width="33%"><img src="docs/images/group-question.png" alt="Catch-up question" width="260"><br><sub><b>Someone is behind.</b> The group is asked once whether to help them catch up.</sub></td>
<td align="center" width="33%"><img src="docs/images/group-catchup.png" alt="Catch-up route" width="260"><br><sub><b>"Yes":</b> the shared route puts the quests the one behind still needs first.</sub></td>
<td align="center" width="33%"><img src="docs/images/group-meet.png" alt="Meet the group card" width="260"><br><sub><b>Split up?</b> Whoever wandered off gets a "meet the group" card.</sub></td>
</tr>
<tr>
<td align="center" width="33%"><img src="docs/images/group-split.png" alt="Wait for the group card" width="260"><br><sub><b>On different parts?</b> The one ahead sees how long the others have left and is asked whether to wait.</sub></td>
</tr>
</table>

Everyone in the party who runs Stigfinnaren shares progress through addon messages. The
window lists each member with their level, XP and distance, or the zone they are in when
it differs from yours. Elite quests are only kept while you are in a group.

**Who leads?** The highest level among you always leads the route, whoever is party leader. At the
same level the party leader does. `/sf group` tells you who it is.

**Dungeon quests (Zone mode):** a quest for a dungeon you can take close by gets a card, and so does a
dungeon you still have quests for when the route is about to leave the area. Any group size.

**Handed yours in?** When you stand at a hand-in (or pick-up) that only a friend still needs,
it is no longer your Now step: you get your next step, with a gray chip
"Kalle still hands in *quest* (yours is done)". The shared order doesn't change, so your
friend still has it as theirs. Further away it stays on your route, marked "for Kalle", since
that is where the group goes. The same goes for a **Fly to** you already landed from, a step
you pressed **Done** on, and a quest you pressed **Later** on: they leave your Now even while a
friend still has them ("Kalle still has: Fly to Redridge Mountains").

**On different parts?** When you are on different TUG parts and far apart (another
continent, or more than 1 500 yards), there is no shared route: everyone follows their own
part. The group rows show each friend's part and about how long it has left
("23-24 Ashenvale, ~35 min"). Whoever is ahead is asked whether to wait. **Yes**: the
route keeps taking quests, flight paths and anything only you need, but the quests the
others still have to do wait until you are together, so you do them once, as a group.
**No**: you keep going on your own. The ones behind get a card saying who is ahead and
whether they are waiting. `/sf hold` switches waiting on or off.

## Speed helpers

All of these are on by default, and each can be turned off on the options page.

| | Helper | What it does |
|---|---|---|
| ⚡ | **Auto quests** | TUG quests the route still wants are accepted and handed in as soon as you talk to the NPC. Hold **Shift** to do it yourself. Other quests are never touched. |
| 🎁 | **Rewards** | If no choice is an upgrade you can use, the one that sells for the most is taken. If one is an upgrade, you pick (chat says which). With OneForAll installed, "upgrade" means by its stat weights for your class and spec (chat shows the % gain), not just a higher item level. |
| 🦅 | **Flights** | On a "Fly to" step, opening the flight master flies you there. |
| 💰 | **Vendor** | Gray items are sold and gear repaired when you open a vendor. A warning when 3 or fewer bag slots are left. |
| ⏲️ | **Flight times** | Your own flights are timed, and those times decide whether flying beats walking (also for the way back). A flight you never took is estimated, from your own flights once you have three. |
| 🎯 | **Buttons** | The step's quest item, and a button that targets the next objective mob. Both can be key-bound. |
| ⏱️ | **Quest clock** | The real time you spend on each quest is stored and used instead of the estimate next time a quest is judged. |
| 🔔 | **Done** | A sound and a short gold flash when a step is done. |

## Chores

The small jobs that cost time when you forget them. They show up as cards under
**Suggestions** (at most two at a time, most important first), and each can be turned off.

| | Chore | What happens |
|---|---|---|
| 🗑️ | **Gray quests** | Unfinished gray quests in your log get an "Abandon?" card. **Yes** abandons them, **No** keeps them for good. Finished ones and old quests that open a better one are left alone. |
| 🗺️ | **Flight paths** | A flight master you haven't talked to within 300 yards gets a reminder card. TUG's "Get the flight path" steps check themselves off once you know the flight point. |
| 🏠 | **Hearthstone** | On a "Set hearth" step the innkeeper binds you. If the next hearthstone step would take you somewhere else than where your hearthstone is set, a card says so. |
| 📖 | **Trainer** | A reminder at every even level, with "your trainer is here" in a capital. The trainer prints what the new spells cost. With *New trainer spells* on OneForAll's info bar, OneForAll does this instead. |
| 🍞 | **Supplies** | A warning when food, drink (if you use mana) or ammo (hunters) runs low. Vendors top you up with the best item you can use, never spending more than a quarter of your money. |
| 📜 | **Old quest items** | Quest items from finished quests are sold at vendors. The ones that can't be sold get a "Delete?" card. |
| 📌 | **Quest tracker** | The game's tracker shows the quests of the next steps, and nothing else. Off on Forever's new quest log: changing it from an addon there gets Logout blocked. |
| 📊 | **Session** | `/sf session` shows time, XP, levels, quests and XP/hour for this session; the last one is shown when you log in. |

## Tips

Cards too, for things only Stigfinnaren can see. Each can be turned off.

| | Tip | When |
|---|---|---|
| ⏳ | **Wait for the group** | Someone in the group is dead or offline: don't pull the next mobs yet. |
| ⚠️ | **Danger** | On Now, only for what can really kill you right where the quest is: an elite 3+ levels above you or another mob 7+ above: "careful: Narillasanz (elite 44, rare)". Hover for all of them. Friends with you raise the limits, and the quest's own targets are never warned about. Levels and places from Questie (`/sf danger`). |
| 📚 | **Guide part** | Under the XP bar: the TUG part the step is from. Click it for every part and pick where the route starts (*Automatic* follows TUG's order again). Quests already in your log from earlier parts stay in the route. |
| 🗝️ | **Dungeon runs** | Some TUG parts are dungeon runs (like *Ruins of Lordaeron & Deadmines*). Their quests stay out of the route until a card asks "Run Ruins of Lordaeron?": **Yes** puts them in, **No** keeps the route around it, solo or in a group. `/sf class` asks again. |
| 🏰 | **Dungeon for your group** | 3+ in the group and a dungeon fits your level and side (from OneForAll or Attune; the one the next steps lead to comes first), with its quests: how many are in your log and where to pick up the rest (Attune). |
| ⭐ | **Talent points** | You have unspent points; the card says where your talent plan is (AllClassPlan or OneForAll). With *Good to know* on, it's a line there instead. |
| 🛏️ | **A good place to stop** | After 45 minutes, when you are resting in an inn or a city: logging out here earns rested XP. |

## Works with your other addons

Stigfinnaren is the harness for your leveling addons. Every job should be done by **one**
addon, so it reads the other addons' own settings and steps aside where they already do it:

| Addon | When this is on there… | …Stigfinnaren leaves it to them | Fix from Stigfinnaren |
|---|---|---|---|
| **Leatrix Plus** | *Automate quests* | accepting and turning in quests | no (Leatrix saves its settings at logout) |
| **Leatrix Plus** | *Sell junk* / *Repair automatically* | selling gray items / repairing | no |
| **EllesmereUI** | *Auto sell junk* / *Auto repair* (on by default) | selling gray items / repairing | yes |
| **Ellesmere Quest Tracker** | *Auto accept* / *Auto turn in* / *Auto track zone* | accepting / turning in / the quest tracker | yes |
| **OneForAll** | *Auto accept* / *Auto turn in* / *Sell junk* / *Auto repair* | the same jobs | yes |
| **Guidelime** | *Auto accept / turn in* ("Current", on by default) / *Auto select flight* | accepting / turning in / picking the flight | yes |
| **RestedXP** | *Quest automation* / *Flight path automation* (on by default) / *Sell junk*, while it runs a guide with its window open | accepting / turning in / picking the flight / selling | yes |
| **Questie** | *Auto accept* / *Auto complete* (off by default) | accepting / turning in | yes |
| **Questie** | its tracker with *Auto track quests* (on by default) | the quest tracker | yes (turns its tracker off, no reload) |
| **OneForAll** | its info bar with *New trainer spells* | the trainer reminder (recommended: OneForAll) | – |
| **AllClassPlan** | always | the trainer and talent reminders | no (no switch; not needed, turn it off under AddOns) |
| **Leatrix Maps** | – | nothing overlaps; use both | – |

Choosing between quest rewards always stays with Stigfinnaren.

**Why Guidelime can't just be removed:** the TUG guide is a Guidelime guide (its toc needs
Guidelime), so WoW only loads TUG when Guidelime is on. Stigfinnaren hides Guidelime's window
and arrow, and the setup turns off its own quest clicks and flights, so it only loads the guide.

**Who does what** (`/sf addons`, or Options > Stigfinnaren > Who does what) lists every job,
who does it now, and marks it red when two addons do the same thing. **Use Stigfinnaren**
asks first, then turns the job off in the other addons and on in Stigfinnaren. Where that
can't be done from outside, it says where to turn it off. At login one chat line says who
does what and warns about conflicts.

**Good to know:** a small section under Suggestions (`/sf panel`): one line each from your other addons.
It starts folded; click its header to open it.
Click its header to fold it away.

<table>
<tr>
<td width="340" valign="top"><img src="docs/images/addons.png" alt="An upgrade in the bags and the Good to know section" width="332"></td>
<td valign="top">

- **Gear** (GearQuestForever): the items you hunt that are still missing, and where their
  quest is: *next on your route*, *on your route*, *skipped* (and why), or *not in TUG*.
  Hover for the whole list.
- **Dungeon** (OneForAll, Attune): the dungeon that fits your level. Click it to **focus** on
  it (or `/sf focus deadmines`).
- **Talents** (AllClassPlan, OneForAll): points to spend, and your plan's spec.

**Upgrade in your bags:** when an item in your bags is at least 3 % better than what you wear
in that slot (GearQuestForever's score for your AllClassPlan spec, or OneForAll's stat weights),
a card names it and how much better. **Yes** puts it on (never in combat), **No** never asks
about that item again. Rings and trinkets are checked against your weaker one, and a two-hander
against main hand + off hand together. `/sf upgrades` turns it off.

</td>
</tr>
</table>

**Pulled in from other addons:**

- **GearQuestForever:** a quest that rewards an upgrade you are hunting gets a gold
  "gear: …" chip, and the speed check never skips it.
- **OneForAll:** its dungeon list feeds the dungeon card, and its stat weights (Gear Planner
  Value) decide which quest reward is an upgrade for your class.
- **OneForAll:** with *New trainer spells* on its info bar, it does the trainer reminder and
  Stigfinnaren's stays quiet. Named on the talent card as where your talent plan is.
- **Attune:** route steps whose quest leads to a dungeon quest get a blue "The Deadmines quest"
  chip, and the dungeon card lists that dungeon's quests: how many are in your log and where
  to pick up the rest. Attune's own window still works as before; Stigfinnaren only reads its data.

<p><img src="docs/images/attune.png" width="45%" alt="The Deadmines quest chip and the dungeon card with Attune"></p>

## How it works

```mermaid
flowchart LR
    TUG[TUG guide<br/>via Guidelime] --> Parser
    Questie[(Questie data)] --> Sync
    Parser --> Sync[Sync<br/><sub>what you have done</sub>]
    Sync --> Speed[Speed<br/><sub>is it worth it?</sub>]
    Clock[Clock<br/><sub>your real times</sub>] --> Speed
    Speed --> Router[Router<br/><sub>best order from here</sub>]
    Group[Group<br/><sub>party members' state</sub>] <--> Router
    Router --> UI[Window]
    Router --> Map[Arrow & map]
    Router --> Buttons[Item & target buttons]
    Router --> Auto[Auto quests, flights, vendor]
    Router --> Chores[Chores: hearth, flight paths,<br/>supplies, tracker]
    Partners[Partners<br/><sub>who does what</sub>] --> Auto
    Others[(Your other addons:<br/>Leatrix, Ellesmere, OneForAll,<br/>GearQuestForever)] --> Partners
    Others --> Insights[Insights: gear, dungeons,<br/>talents, rest, wait]
    Insights --> UI
```

Each module in [`!Stigfinnaren/`](!Stigfinnaren) is plain Lua 5.1. The decision code
(parsing, syncing, speed, routing, group logic) never touches the WoW API directly, which is
what makes the offline tests below possible.

## Install

```powershell
.\install.ps1             # copies the addon into WoW
.\install.ps1 -Dev        # links the project folder, changes show after /reload
.\install.ps1 -Uninstall
```

The script finds your WoW folder, checks that the addons below are installed and enabled,
and backs up an older Stigfinnaren before replacing it. Use `-WowPath "D:\World of Warcraft"`
if it cannot find WoW.

**Needs:** [Guidelime](https://www.curseforge.com/wow/addons/guidelime) and
GuideLime_TUGs_Forever (the TUG guide).
**Strongly recommended:** [Questie](https://www.curseforge.com/wow/addons/questie), which
supplies places, mob levels, quest items and elite info.
**Recommended:** GearQuestForever (gear chips), Leatrix Maps, Attune (dungeon quests) and
OneForAll (reward stat weights, dungeons, trainer spells on its info bar). AllClassPlan is
not needed.
If you level in a group, everyone should have Stigfinnaren.

## Commands

Everything is also on the **options page** (Esc > Options > AddOns > Stigfinnaren) and
the minimap icon.

| Command | Does |
|---|---|
| `/sf` | show/hide the window |
| `/sf options` | open the options page |
| `/sf minimap` | minimap icon on/off |
| `/sf compact` | switch to/from one-line mode |
| `/sf arrow` | arrow to the next target on/off |
| `/sf map` | dots on the minimap and world map on/off |
| `/sf reset` | move the window and arrow back, and its size |
| `/sf focus <dungeon or quest>` · `focus off` | focus on one dungeon's quests (Attune), or one quest and the ones before it / stop |
| `/sf add <quest name or id>` | add any quest to your route (the magnifier in the title does the same) |
| `/sf panel` | the *Good to know* section on/off |
| `/sf upgrades` | the "upgrade in your bags" card on/off |
| `/sf guidelime` | keep Guidelime's own window / hide it |
| `/sf pace` | your measured pace and how many quests are timed |
| `/sf group` | who in the group has Stigfinnaren, and who leads the route |
| `/sf solo` | level on your own while in a group (a group that's only social) |
| `/sf class` | show hidden suggestions and the dungeon run questions again |
| `/sf check` | what the arrow and the cards are doing right now (for bug reports) |
| `/sf quest <id or name>` | why a quest is (or isn't) on the route: your log, done, prerequisites, and Questie's answer (hovering a step shows the same under "Why this quest?") |
| `/sf catchup` | change the group's answer to "help the one behind catch up?" |
| `/sf hold` | ahead of a split group: wait for the others (their quests wait), or go on alone |
| `/sf auto` · `fly` · `vendor` · `buttons` · `sound` | turn each speed helper on/off |
| `/sf abandon` · `flightpaths` · `hearth` · `trainer` · `supplies` · `questitems` · `tracker` | turn each chore on/off |
| `/sf trails` | how much ground the route line has learned from your walking (`/sf trails forget` starts over) |
| `/sf session` | what this session gave: time, XP, levels, quests |
| `/sf wait` · `dungeons` · `talents` · `rested` | turn each tip on/off |
| `/sf addons` | who does what among your addons, and the page to fix conflicts |
| `/sf setup` | the first-time setup again |
| `/sf debug` | show all errors in chat |

**Key bindings** (Esc > Key Bindings > AddOns > Stigfinnaren): show/hide the window,
Later on the current step, use the quest item, target the objective mob.

## Development

```powershell
python tests\run_tests.py
```

Runs the addon's own Lua (5.1, same as WoW, via `pip install --user lupa`) against the real
TUG files, and the whole addon on a fake WoW (`tests/wow_mock.lua`): events, frames, quest
dialogs, flight masters, vendors, secure buttons and the options page.

```powershell
python tests\playthrough.py            # level 1 to 60 (about 90 s)
python tests\playthrough.py --quick    # level 1 to 6, also part of run_tests
```

The play-through bot levels a human warrior through the whole addon, on a world built from
your installed QuestieDB: it walks to each Now step, takes, kills and hands in, gains real
quest XP, and sometimes presses Later. The quest log holds 20 quests, like the game. The
report covers stuck steps, errors, a full quest log, quests left in the log, steps with no
place on the map, Later outcomes and refresh times. It passes when nothing broke; TUG
running out of solo steps before 60 (dungeons, elites, slow chains) is reported, not failed.

```powershell
python tests\render_ui.py
python tools\make_readme_images.py
```

The first draws the real window (solo and group) to `mockup/riktig.html`, from the frames,
sizes and colors the code actually creates. The second photographs the same scenes with
headless Chrome or Edge into `docs/images/`, so **every picture in this README is drawn by
the addon's own code**. Fonts and the game's icons are approximations.

The addon's own textures (pill, stripes, dot, arrow) are made with
`python tools\make_media.py` and live in `!Stigfinnaren/media/`.

### Layout

| Path | What |
|---|---|
| `!Stigfinnaren/` | the addon. The `!` makes it load before the TUG guide. |
| `tests/` | the test suite, the fake WoW and the renderer |
| `tools/` | texture and README-picture generators |
| `docs/images/` | the pictures above |
| `PLAN.md`, `mockup/` | early plan and HTML mockups |

## Credits

The route comes from the **TUG** guide for Guidelime, and quest data from **Questie**.
Neither is included here; install them separately. Stigfinnaren only reads them.
