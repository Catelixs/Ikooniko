# Ikooniko: techniek en ontwikkeling

Andere iconen voor apps en mappen, voor macOS 14 en nieuwer. De gewone uitleg staat in de [README](../README.nl.md).

## Bouwen en testen

```sh
Scripts/build-app.sh   # maakt Ikooniko.app, Xcode is niet nodig
Scripts/make-dmg.sh    # maakt dist/Ikooniko.dmg
swift test
```

Met de omgevingsvariabele `IKOONIKO_HOME` gebruikt de app een andere datamap, handig bij testen. In een debugversie maakt
`--snapshot <map>` plaatjes van het venster, en toont `IKOONIKO_DEMO` (paden met een dubbele punt ertussen) alleen die apps.

`--measure` laat zien hoeveel rekentijd elke handeling kost. Dat zegt alleen iets in een snelle build, buiten de projectmap:
`swift build -c release --build-path <map> -Xswiftc -DDEBUG`. Meet voor en na om en om en een paar keer; de uitkomsten schommelen.

De updater neemt alleen versies aan die met het certificaat van de maker zijn ondertekend (`Updater.maker`). Overstappen op een
ander certificaat gaat in twee stappen: eerst een versie met het oude certificaat die beide goedkeurt, daarna pas het nieuwe.

## Een icoon veranderen

- `IconFile.swift` doet wat de Finder ook doet: een verborgen bestand `Icon\r` in de app of map en één bit (byte 8, `0x04`)
  in `com.apple.FinderInfo`. De code van de app verandert niet. `codesign --verify` blijft slagen; met `--strict` niet, tot
  het origineel terug is.
- Had iets al een eigen icoon, dan bewaart `keepBackup` dat eerst in `Backups` en komt het bij terugzetten weer terug.
- Apps waar de gebruiker niet in mag schrijven, gaan samen in één opdracht met de wachtwoordvraag van macOS. Die gebruikt
  alleen `cp`, `chflags`, `xattr`, `rm` en `touch`. Er is geen helper en geen sudo-regel.
- De opdracht met wachtwoord draait onder `authtrampoline`, dat de toestemming voor Appbeheer van Ikooniko niet heeft. Bij sommige
  apps weigert macOS die dus ook als root. Die gaan naar `ByHand.swift`: plakken in het Info-venster van de Finder.
- Apps op de verzegelde systeemschijf krijgen een slotje (`Target.isProtected`) en worden overal overgeslagen.
- `Watcher` luistert met FSEvents naar de mappen met apps. Na een update zet `Library.reapply` het icoon terug. Is daar een
  wachtwoord voor nodig, dan wacht het in `Library.waiting`: er verschijnt nooit zomaar een wachtwoordvraag.

## Ontwerpen en tekenen

- Een `Design` bewaart keuzes, geen plaatje. Met "Origineel" als inhoud past één ontwerp daarom op elke app.
- `Renderer` tekent elke maat apart, van 16 tot 1024 pixels. `Originals` onthoudt hoe iets eruitzag vóór Ikooniko, zodat een
  tweede ontwerp nooit op het eerste wordt gestapeld.
- `Studio` houdt wijzigingen als concept bij, met ongedaan maken. Pas `Library.apply` verandert iets op de Mac.
- `Images` bewaart elke afbeelding één keer als PNG van hooguit 1024 pixels, met een naam op basis van de inhoud.
- Beschadigde of vreemde waarden worden bij het lezen de gewone waarde. Eén kapot onderdeel maakt niet de rest onleesbaar.

## Icoonmaker, bibliotheek en reservekopie

- De Icoonmaker is een gewoon ontwerp, voor het doel `Target.creator` dat niet op de schijf staat. Zo werken voorbeeld, regelaars
  en ongedaan maken vanzelf. `Studio.pending` laat het weg: het hoort nog nergens bij.
- Een icoon in de bibliotheek is een `SavedStyle`: een ontwerp met naam, categorie en favoriet.
- `Backup` maakt een `.ikobackup`: een zip zoals een thema, en wordt bij het lezen net zo weinig vertrouwd. Iconen komen terug als
  concept, dus er verandert niets op de Mac tot Pas toe.

## Ontwikkelaarsmodus

- Staat uit en is alleen een schakelaar. `Inspector` kijkt alleen en verandert niets; `Log` bewaart de laatste 500 regels in
  `history.json`. In het rapport staan geen namen van apps, mappen of accounts.

## Thema's (in de code: pakketten)

- Het formaat staat in [pack-spec.md](pack-spec.md). Een pakket is van een ander en wordt dus niet vertrouwd: `PackFile`
  kijkt eerst naar aantal en grootte, laat alleen echte bestanden binnen het pakket toe en tekent elke afbeelding opnieuw.
- De kant-en-klare stijlen in `Looks.swift` zijn ook pakketten. Nooit hun `id` veranderen.
- Originele iconen van apps komen nooit in een `.iko`.

### Hele pakketten van anderen

`OnlinePacks.swift` haalt één vaste commit van GitHub op (alles tegelijk, zodat niet te zien is welke apps iemand heeft), leest het archief zelf
en bewaart alleen de tekeningen van apps en mappen in `Online/<id>`. Links in het archief zijn alleen een tweede naam. `Fitting` meet de vorm en
achtergrond van een pakket en maakt daarmee iconen voor apps die er niet in zitten; dat werkt voor elk thema. Echt downloaden test je met
`IKOONIKO_LIVE=1 swift test --filter reallyDownloads`, het venster onder druk met `--stress <map met mappen>` (debug, met `IKOONIKO_HOME`).

## De familie

- `NuvikoLink.swift`, `NuvikoFamily.swift`, `NuvikoOffline.swift` en `NuvikoCoffee.swift` zijn in elke app hetzelfde: verander ze alleen in `Nuviko/Shared` en kopieer ze.
- `Backdrop` leest (en verandert nooit) de instellingen van Velieko om te weten wat er op het bureaublad staat, en maakt
  daar vier stijlen van. Zonder Velieko telt de achtergrond van macOS. Bestanden in Bureaublad, Documenten en Downloads
  slaat hij over, omdat macOS daar toestemming voor vraagt. Testen kan met `IKOONIKO_WALLPAPER`.

## Verbruik

- `Originals.prepare` leest de iconen voor de lijst op alle processorkernen, voordat het venster ze nodig heeft.
- Een icoon tekenen voor op de Mac gebeurt op de achtergrond, zodat het venster blijft werken.
- De caches hebben een grens, en `Pictures.rest` leegt ze als het venster dichtgaat.

## Venster

- Een zijbalk zoals in Nuviko, met de onderdelen uit `Tab`. `Look.swift`, `LookPage.swift`, `Controls.swift`,
  `Updater.swift` en `Tour.swift` komen uit Widiko; houd ze zoveel mogelijk gelijk.
- `L("English")` geeft de tekst in de gekozen taal; de Engelse tekst is de sleutel in `Localization.swift`. Een test
  controleert of elke tekst een vertaling heeft.
- `Local` vervangt `@State`, omdat de macro daarvan alleen met de volledige Xcode werkt.

## Handtekening

- `build-app.sh` ondertekent met het familiecertificaat "Catelixs Self-Signed" uit de sleutelhanger, als dat er is. macOS herkent elke
  versie dan als dezelfde app en onthoudt de toestemming bij Appbeheer. Het haalt de waarschuwing over malware niet weg.
- Maak elke release op de Mac met dit certificaat. Raakt het kwijt, dan moet iedereen één keer opnieuw toestemming geven.

## Een nieuwe versie

1. Verhoog `VERSION` en `BUILD` in `Scripts/build-app.sh`.
2. `swift test` en daarna `Scripts/make-dmg.sh`.
3. Maak op GitHub een release met een tag zoals `v0.1.0` en voeg `dist/Ikooniko.dmg` toe. De naam moet precies zo blijven:
   de downloadlink en de updater zoeken ernaar.
