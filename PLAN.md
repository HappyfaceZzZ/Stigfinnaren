# Stigfinnaren – plan (utkast 2)

## Beslut (2026-12-02)
- **Mål: levla så smidigt och snabbt som möjligt.** Standardläge = Max XP.
- **Fokus nu: XP.** Professions (avsnitt 3d) skjuts till senare.
- **Alliance först** (TUG Alliance 1–60). Horde senare.
- **Klassoberoende rutt**, men den ska *säga till* när en viktig klassquest finns
  (t.ex. Druid Bear/Aquatic Form, Warlock-demoner, Hunter-pet, Paladin Redemption)
  med level, var den startar och ungefär vad den kostar i tid. Klassquests läggs
  in i rutten bara om du säger ja.
- Stigfinnaren har **eget fönster** och döljer Guidelimes (Guidelime + TUG måste
  vara installerade för att guiden ska laddas).
- **Inga tryck.** Allt bockas av automatiskt från spelets händelser (quest tagen,
  mål klart, inlämnad, hearth, landat). Inga lägen eller kryssrutor i fönstret.
- **Rutten räknas om automatiskt** från där du står när du springer en annan väg,
  och väljer bara så många quests som behövs till nästa level (mest XP/min först).
- **Ingen "jag har grupp"-knapp.** Dungeons visas som förslag; man letar grupp
  själv om man vill. Går man in i dungeonen märker addonen det och visar den delen.
- **Den enda knappen: "Senare"** – sparar en quest/dungeon/klassquest till en
  "Senare · med kompisar"-lista. Rutten fyller då ut med annat. "Gör nu" tar
  tillbaka den.
- Klassquests läggs in automatiskt när rutten ändå passerar rätt stad.
- **Inga lägen.** TUG:s ordning är standard ("TUG med en hjärna"). Stigfinnaren
  avviker bara med ett konkret, synligt skäl: redan gjord, du ligger före/efter i
  XP, sparad till Senare, ingen grupp till dungeon, du står närmare ett annat mål.
  Quests värderas med hela sin kedja (låg XP nu kan låsa upp en stor kedja).
  Ersätter "Strikt/Balans/Max XP" i avsnitt 3c.

## Beslut, runda 2 (2026-12-02): "lvla som satan" + grupp
- **Långsamma quests hoppas över automatiskt**, alltid med skäl (t.ex.
  "långsam: 6 min för 400 XP"). Värdet räknas på hela kedjan.
- **Grupp-leveling stöds.** Alla i gruppen har Stigfinnaren. Gruppen märks
  automatiskt (ingen knapp) och får en **gemensam rutt**.
- Senare-quests ("med kompisar") kommer tillbaka av sig själva när du är i grupp.
- I gruppens rutt kommer quests alla behöver före quests bara en behöver.
- **"Hjälp den som ligger efter ikapp" är ett val:** ligger någon 1,5+ level efter
  frågar addonen gruppen en gång (Ja/Nej i fönstret, svaret gäller alla). Ja = allt
  den personen behöver först, resten sist. Ändras med `/sf ikapp`. Undantag från
  "bara en knapp", på användarens begäran.
  Elite-quests hoppas över solo och tas med i grupp.

## Etapp 4: snabbare (2026-12-02)
1. **Ditt tempo:** addonen mäter hur många sekunder du lägger per kill och per steg
   (sparas per karaktär) i stället för att gissa.
2. **XP per minut per quest (med kedja):** tid = omväg + kills × din kill-tid +
   prat. En quest som ger under ~40 % av rutten snitt-XP/min (och tar över 3 min)
   hoppas över: "långsam: 6 min för 400 XP". Om du ligger före TUG hoppas fler
   över, om du ligger efter färre. Beslutet låses per level (inget fladder).
3. **Elite solo:** quests med elite-mål hoppas över solo ("elite: gör i grupp").
4. **Grind smart:** när TUG säger "grinda till X", eller du ligger efter inför
   nästa del, väljs närmaste mob-område med rätt level (Questie): "Döda ~23
   Blackrock Grunt (95 XP st), ca 6 min". Rested XP räknas in.
5. **Hearthstone-cooldown** visas på hearth-steget.

## Etapp 5: grupp (2026-12-02)
- Stigfinnaren pratar med de andras Stigfinnaren via en addon-kanal i gruppen:
  level, XP, position, quests i loggen med progress och vilka guidesteg man har kvar.
- **Gruppledaren räknar ut rutten** och skickar den till de andra (saknar ledaren
  addonen, gör den med "lägst namn" det). Alla ser samma Nu och Sen.
- Ett steg är klart när alla är klara. Kortet visar vem det gäller: "Kalle 4/10",
  "Vänta på Kalle", "Dela: X med Kalle" (klick på kortet delar questen).
- Mob-XP delas i grupp (kalkylen tar hänsyn till det), quest-XP gör det inte.
- Elite-quests och dungeons tas med när ni är tillräckligt många.
- Liten grupprad i fönstret: namn, level, och om de är med eller släpar.

## Etapp 5b: förkrav, mitt-i-start och ikapp i quests (2026-12-02)
Användaren: addonen ska fungera om man installerar den på level 30 mitt i en zon,
och vara smart både solo och i grupp ("kom ikapp" kan vara level men också quests;
Kalle kan ha hittat en förquest som låser upp något).
- Bara TUG räknas: addonen bryr sig bara om quests som är värda att göra, dvs TUG:s.
  Quests i loggen som TUG inte har blir inga steg.
- Förkrav från Questie (preQuestSingle/preQuestGroup): en quest vars förquest varken
  är gjord eller på väg hoppas över ("kräver först: X"). Rutten lämnar in förquesten
  innan uppföljaren tas.
- Avvägning skippa eller springa tillbaka: en TUG-förquest som var grå, gammal eller
  valfri prövas av tempokollen. Värdet = dess XP + allt den låser upp, tiden = göra den
  + springa dit och tillbaka. Värd det: "låser upp X". Inte värd det: "inte värd att gå
  tillbaka: N min för X XP", och uppföljaren får "kräver först: X, som inte är värd omvägen".
- requiredLevel: questen väntar ("från level N") och blir inte nu-steget för tidigt.
- Grupp: kan du ta en TUG-quest en kompis har (förkrav, level, inte gjord) föreslås att ni
  gör den ihop: hen ser "Dela med dig", du ser "be X dela den". Saknar du en förquest
  ser du varför steget bara är för kompisen.
- Ikapp frågas vid 1,5 level efter ELLER när någon har minst 3 quests och 60 % av en
  level i quest-XP kvar som de andra redan gjort. Ja = den personens bästa quests först
  (mest XP för hen, plus bonus för steg som öppnar kedjor ni sedan kan göra ihop).
  Den som hjälper får kill-XP inräknat i XP/timme.

## Installation och uppdateringar (2026-12-02)
Begränsning: en WoW-addon kan **inte** gå ut på internet. Uppdateringskoll löses
därför i tre lager:
1. **`installera.ps1`** (en körning löser allt):
   - hittar WoW-mappen själv (registret + vanliga sökvägar), väljer `_forever_`;
   - kollar beroenden Guidelime, GuideLime_TUGs_Forever, Questie: finns de,
     vilken version, är de påslagna. Saknas något: säger exakt vad och länkar dit
     (vi laddar inte ner andras addons åt dig);
   - installerar/uppdaterar Stigfinnaren, med backup av föregående version;
   - utvecklarläge: `-Dev` skapar en länk (junction) från projektmappen till
     AddOns, så att en ändring bara kräver `/reload` i spelet.
2. **Automatisk koll utanför spelet:** valfri Windows-schemaläggning (dagligen
   eller vid inloggning) som jämför med senaste release och uppdaterar, eller
   bara skriver en liten fil `Stigfinnaren/UpdateInfo.lua` som addonen läser.
3. **I spelet:**
   - visar "Ny version finns" utifrån `UpdateInfo.lua` (läses vid login/reload);
   - **versionskoll mellan spelare**: addonen skickar sin version i
     grupp/guild (addon-meddelanden). Har en kompis nyare version får du veta det;
   - **beroenden**: märker när TUG, Guidelime eller Questie har uppdaterats och
     läser in guiden på nytt automatiskt (TUG läses ju i spelet, inte kopierat).
   - varnar om en version av TUG/Questie inte är testad med Stigfinnaren.

**Beslut (2026-12-02):** ingen hosting och ingen automatisk uppdateringskoll.
Användaren håller koll på uppdateringar själv. Kvar blir: `installera.ps1`
(hitta WoW, kolla beroenden, installera med backup, `-Dev`-junction) och att
addonen i spelet märker när TUG/Guidelime/Questie ändrats och läser om guiden.
Schemalagt jobb, `UpdateInfo.lua` och versionskoll mellan spelare stryks tills
vidare. Projektet ligger i ett lokalt git-repo.

## Synk utan att användaren gör något (spec för etapp 1)
**Källor (spelet berättar själv):**
| Vad | Hur | När |
|---|---|---|
| Alla quests du någonsin lämnat in | `GetQuestsCompleted()` / `C_QuestLog.IsQuestFlaggedCompleted` (servern) | login, reload, efter inlämning |
| Questloggen + mål (6/10) | `QUEST_ACCEPTED`, `QUEST_REMOVED`, `QUEST_TURNED_IN`, `QUEST_LOG_UPDATE` | direkt |
| Level, XP, vilo-XP | `PLAYER_XP_UPDATE`, `PLAYER_LEVEL_UP`, `GetXPExhaustion` | direkt |
| Var du står | `C_Map.GetBestMapForUnit` + position (HereBeDragons) | ca 4 ggr/s |
| Hearth-plats och cooldown | `GetBindLocation`, item-cooldown på Hearthstone | händelse/login |
| Flyg | `UnitOnTaxi`, landning, kända flygvägar när flygkartan öppnas (sparas) | direkt |
| Dungeon | `IsInInstance`, `ZONE_CHANGED_NEW_AREA` | direkt |
| Väskor (quest-items, köp) | `BAG_UPDATE` | direkt |

**Så blir varje TUG-steg klart automatiskt:**
- `Accept [QA]` → questen finns i loggen eller är redan inlämnad.
- `Do [QC]` → alla mål klara i loggen (eller redan inlämnad).
- `TurnIn [QT]` → servern säger inlämnad.
- `Fly [F]` / `Goto [G]` → du har landat / är inom radien.
- `Hearth [H]` → du står vid hearth-platsen / cooldown startade.
- `Get flight path [P]` → flygvägen finns bland kända (eller du stod vid flygmästaren).
- Köp/item → saken finns i väskan.
- Textsteg ("köp mat", "leta grupp") → knyts till närmaste quest-steg och blir
  klara med det.
- "Grind till level X" → level/XP-koll.

**Specialfall, fortfarande utan klick:**
- *Första gången du startar* (t.ex. lvl 22): hela historiken hämtas från servern
  vid login. Det är så Deadmines upptäcks. Ingen setup.
- *Alternativa quests* (gjorde du A kan du inte göra B): Questie vet vilka som
  utesluter varandra → B hoppas över med skäl.
- *Saknad prequest* → hoppas över eller kedjan läggs in om den är värd det.
- *Avbruten quest* (abandon) → planeraren räknar om.
- *Steg som spelet inte kan se* (sälja skräp, laga, träna): räknas som klara när
  du går vidare och ett senare steg blir klart. Hamnar de i vägen skriver
  Stigfinnaren en rad i chatten om vad den hoppade över.
- *Allt sparas per karaktär* i SavedVariables, men servern är alltid facit.

## Status etapp 1-3 (2026-12-02)
Byggt i `!Stigfinnaren/`, testat offline, ej provat i WoW:
- Etapp 1: inläsning av TUG, synk (klart / hoppas över / kvar i loggen / Senare),
  fönster i mockupens stil med enradsläge, `installera.ps1`.
- Etapp 2: rutt (närmaste steg i tur, ta före göra före lämna, 2-opt, byter inte
  nu-steg för småsaker, gamla quests "på vägen"), pil mot målet, numrerade prickar
  på minikartan och världskartan. Platser från TUG, annars Questie.
- Etapp 3: XP per steg (exakt från loggen, annars "~"), randig XP på XP-baren,
  XP/timme och tid till level från rutten tills 20 min är mätt, "före/efter TUG",
  förslag på klassquests (Senare döljer).
- Tester: `tests/run_tests.py` (12 delar, inkl. hela addonen på låtsas-WoW).
Etapp 4 (snabbare) och 5 (grupp) byggda samma dag, testade offline (15 delar,
inkl. två låtsas-spelare som delar rutt). Kvar: första test i spelet (solo och
i grupp), sedan professions (etapp 6).

## UI-riktning (2026-12-02)
Clean och kompakt som mockupen. Se `mockup/ingame.html`: litet fönster under
minikartan, en tydlig "Nu"-rad, få rader "Sen", pil mot målet, väg på minikartan,
projicerad XP på XP-baren och ett enradsläge. Allt i mockupen ska gå att bygga med
vanliga WoW-frames (Frame, FontString, StatusBar, Texture) + HereBeDragons-pins.

En smart levelingguide för WoW `_forever_` (Interface 16001) som använder TUG-guiden
som *ryggrad*, men räknar ut din väg själv utifrån var du faktiskt är.

## 1. Vad som är fel med Guidelime idag (från koden)

- Guiden är en **linjär lista**. "Aktuellt steg" = första steg som inte är klart
  (`CurrentGuide.lua`, `updateStepCompletion`). Den planerar aldrig om.
- Klart-kontrollen är per steg: quest i loggen/klar, level, skill, och GOTO-avstånd.
  Text-steg ("Look for a group for deadmines"), GOTO-steg och steg vars quest blivit
  omöjliga blir kvar och "låser" guiden tills du klickar bort dem manuellt.
- Gjorde du Deadmines tidigt: stegen som är klara bockas av, men guiden vet inte
  att du nu har *mer XP än planerat*, att efterföljande "grind till X" är onödiga,
  eller att det finns bättre quests att fylla luckan med. Den följer bara listan.
- Ingen ruttoptimering: ordningen är TUG:s handskrivna ordning, även när du står
  på andra sidan zonen.
- Professions: TUG har bara en stump (`Professions/Tailoring.lua` = "Craft 50 st").

## 2. Grundidé: från checklista till planerare

```
 Spelets läge ──┐
 (level, XP, quest-  │   ┌──────────────┐   ┌────────────┐   ┌──────────┐
 logg, klara quests, ├──▶│ Världsmodell  │──▶│  Planerare  │──▶│  UI/pil  │
 väskor, skills, FP, │   └──────────────┘   │ (rutt + XP) │   │ karta    │
 hearth, position)  ─┘          ▲           └────────────┘   └──────────┘
                                │                 ▲
        Questie-data (NPC/objekt-koordinater,     │
        quest-krav, XP)  ───────┘     TUG-guiden som "preferens"
```

1. **Världsmodell** – läser allt som är sant *just nu* (klara quests via
   `C_QuestLog.IsQuestFlaggedCompleted`, questloggen, level/XP, vilo-XP, väskor,
   kända flygvägar, hearth-plats, professions och skill).
2. **Quest-graf** – TUG-guiden kompileras till noder: *ta quest → gör mål → lämna in*,
   med koordinater från Questie, krav (prequests, level, ras/klass) och XP-belöning.
   TUG:s ordning blir en **preferens/vikt**, inte ett tvång.
3. **Planerare** – väljer *vilka* quests (XP-värde) och *i vilken ordning* (rutt).
   Körs om automatiskt när något händer (quest klar, level up, du går åt fel håll).
4. **UI** – ett kompakt fönster "Nu / Sen", en pil, och en ritad väg på
   världskartan/minikartan med numrerade punkter.

## 3. Smartheten, konkret

### 3a. Synk: "Var är jag i guiden?" (löser Deadmines-problemet)
- Varje steg markeras automatiskt som *klart*, *onödigt* (quest redan gjord,
  quest grå, prequest-kedja bruten) eller *kvar*. Text-steg knyts till närmaste
  quest-steg och försvinner med det.
- Steg som blir onödiga tas bort ur planen istället för att blocka den.
- Om du ligger *före* planen i XP: guiden hoppar fram till den del av TUG som
  passar din level och tar med sig de quests du fortfarande har i loggen.
- Om du ligger *efter*: föreslår fler quests i närheten (från Questie) innan "grind".

### 3b. Rutt (hur du ska springa)
- Ruttproblem med ordningskrav (accept före mål före inlämning) – löses med
  närmaste-granne + 2-opt-förbättring inom ett fönster på ca 20–40 noder.
- Kostnad = **tid**: avstånd / springfart (mount/ras/klass-buff), plus flygvägar
  (FlightmasterDB), hearth (cooldown!), båtar/zeppelin, terrängstraff i berg.
- Grupperar mål som ligger i samma område ("döda vargar *medan* du plockar svamp").
- Räknas i små bitar över flera frames (coroutine) så spelet inte hackar.

### 3c. XP-optimering
- Värde per quest = XP (med gråquest-avdrag efter din level) + rep/belöning.
- Mått: **XP per minut**. Quests under en tröskel föreslås hoppas över
  ("Skippa: 450 XP, 9 min bort – 50 XP/min, under din snitt 180").
- Mob-XP inräknat för kill-quests och en "grinda här X min"-kalkyl när det är bäst.
- Vilo-XP och dungeon-förslag (Deadmines, RFC, WC...) som valbara grenar:
  "Har du grupp? +7 800 XP på ~45 min".
- Visar en prognos: "Level 23 om ~38 min med denna rutt".

### 3d. Professions (t.ex. Mining + Blacksmithing samtidigt)
- Du väljer professions i inställningarna (eller de läses av automatiskt).
- **Insamling** (mining/herb/skinning): rutten får "bonuspunkter" för noder på
  vägen. Nod-positioner: egen databas som fylls när *du* samlar + startdata.
  Visar "Copper Vein 40 m till vänster – ta den" och vilka noder som ger skill-ups
  (orange/gul/grön).
- **Tillverkning**: skill-plan per intervall (1–75 Copper → 75–125 Bronze ...),
  materiallista som kopplas till vad du minar, "craft nu" när du har material och
  är i stad/vid smedja, och tränarbesök läggs in i rutten när du ändå passerar
  staden (Journeyman lvl 10, Expert lvl 20, Artisan lvl 35).
- Inköpslista för det du inte kan samla (Weak Flux, Coal ...).
- Förslag om när en gathering-avstickare lönar sig vs. tappad XP.

### 3e. Förklarbart
Varje förslag har ett "varför": *+1 450 XP · 2 min bort · på vägen till turn-in*.
Du kan alltid låsa en quest ("jag vill göra denna"), blocka en, eller köra
"strikt TUG-läge".

## 4. Data och licenser (viktigt)
- **Guidelime** är *All Rights Reserved* → vi kopierar ingen kod eller data därifrån.
  Vi läser TUG-guiden **i spelet** genom att fånga `Guidelime.registerGuide`-anropen
  (eller tolkar TUG-textformatet själva – det är enkla taggar som `[QA95195]`).
  Guiderna levereras alltså inte med vår addon.
- **Questie** (GPL-3) används som beroende i spelet för koordinater, quest-krav, XP.
- Egen data vi bygger: profession-planer, recept/material, gathering-noder,
  ruttvikter. Forever har egna zoner (Skyborne, Halls of Thanes, Riverglades) →
  noder/recept där måste samlas in.

## 5. Måste man starta WoW? Nej – för det mesta.
- **Mockup**: en HTML-sida som ser ut som addon-fönstret + karta, med klickbar demo.
- **Simulator** (utanför spelet): Lua 5.1 + en fejkad WoW-API. Vi matar in en
  karaktär ("lvl 22, Deadmines klar, står i Westfall") och ser vilken rutt
  planeraren väljer, ritat på en karta i webbläsaren.
- **Tester** för planeraren och guide-tolken körs på datorn.
- WoW behövs bara för slutlig koll av UI och riktiga API-anrop, vid milstolparna.

## 6. Etapper
| # | Etapp | Resultat |
|---|-------|----------|
| 0 | Mockup (HTML) | Du ser och tycker till om utseendet |
| 1 | Skelett + TUG-import + smart synk | Guiden "hittar rätt" även efter Deadmines – största vinsten direkt |
| 2 | Rutt + pil + väg på kartan | Visar hur du ska springa |
| 3 | XP-optimering | XP per steg, före/efter TUG, klassquests |
| 4 | Snabbare | Ditt tempo, XP/min per quest-kedja, smart grind, elite solo |
| 5 | Grupp | Gemensam rutt via addon-kanal, vänta/dela, Senare i grupp |
| 6 | Professions | Mining+BS m.fl. inbakat i rutten |

## 7. Öppna frågor
1. Ska Stigfinnaren **ersätta** Guidelime-fönstret helt, eller köras bredvid?
2. Faction/klass du spelar nu (för första testfallet)?
3. Vilka professions först – Mining + Blacksmithing?
4. Hur fritt får den avvika från TUG? (Strikt / Balanserat / Max XP)
5. Dungeons: föreslå alltid, eller bara när du säger att du har grupp?
