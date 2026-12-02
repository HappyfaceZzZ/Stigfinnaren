# Stigfinnaren

Smart levelingguide för WoW (`_forever_`) byggd på TUG-guiden. Den följer dig
automatiskt: inga klick, och den hittar rätt även om du gjort saker i fel ordning.

## Installera

```powershell
.\installera.ps1          # kopierar addonen till WoW
.\installera.ps1 -Dev     # länkar projektmappen, ändringar syns efter /reload
.\installera.ps1 -Avinstallera
```

Kräver Guidelime och GuideLime_TUGs_Forever. Questie rekommenderas starkt: platser,
mob-levlar och elite-info kommer därifrån. Levlar ni i grupp ska alla ha Stigfinnaren.

## I spelet

| Kommando | Gör |
|---|---|
| `/sf` | visa/dölj fönstret |
| `/sf rad` | växla till/från enradsläge (eller klicka `-` i titeln) |
| `/sf pil` | pilen mot nästa mål på/av |
| `/sf karta` | prickarna på minikartan och världskartan på/av |
| `/sf reset` | flytta tillbaka fönstret och pilen |
| `/sf guidelime` | låt Guidelimes eget fönster vara kvar / dölj det |
| `/sf klass` | visa förslag (klassquests, grind) du tryckt Senare på igen |
| `/sf tempo` | ditt uppmätta tempo (sekunder per kill) |
| `/sf grupp` | vilka i gruppen som har Stigfinnaren, och vem som leder rutten |
| `/sf ikapp` | ändra gruppens svar på "hjälp den som ligger efter ikapp?" |
| `/sf debug` | visa alla fel i chatten |

## Testa utan WoW

```powershell
python tests\run_tests.py
```

Kör addonens egen Lua (5.1, samma som WoW) mot de riktiga TUG-filerna, och hela
addonen på ett låtsas-WoW (`tests/wow_mock.lua`). Kräver `pip install --user lupa`.

```powershell
python tests\render_ui.py
```

Ritar det riktiga fönstret (solo och grupp) till `mockup/riktig.html`, utifrån de
ramar, storlekar och färger koden faktiskt skapar. Typsnitt och spelets ikoner är
ungefärliga.

Addonens egna texturer (piller, ränder, prick, pil) görs med
`python tools\make_media.py` och ligger i `!Stigfinnaren/media/`.

## Filer

- `!Stigfinnaren/` – addonen. Mappnamnet börjar med `!` för att den måste laddas
  före TUG-guiden.
- `PLAN.md` – planen och besluten. `mockup/` – HTML-mockups, och `riktig.html`
  som ritas från koden.
- `tools/make_media.py` – skapar texturerna. `tests/` – tester och ritaren.
