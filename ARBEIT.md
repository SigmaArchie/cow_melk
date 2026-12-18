# Wer macht gerade was

Regeln dazu: [CLAUDE.md](CLAUDE.md). Kurz: **vor jeder Aufgabe** dieses Board auf `origin/main`
lesen, belegte Dateien nicht anfassen, eigene Aufgabe hier eintragen und pushen, *bevor* Code
geschrieben wird.

## Gerade in Arbeit

| Wer | Aufgabe | Branch | Belegte Dateien | Stand |
|---|---|---|---|---|
| Maxi | Schritt 1 Server: Mist + Biogas (Schnittstelle unten) | `feature/mist-biogas` | neu: `src/server/ManureService.lua`, `src/server/ManureManager.server.lua`; kleine Ergänzungen: `src/server/DataService.lua`, `src/server/FarmBuilder.lua`, `src/server/CowManager.server.lua`, `src/shared/CowData.lua`, `default.project.json` | fertig, PR #13 offen (in Studio noch nicht getestet) |
| Maxi | Schritt 2 Server: Hof-Upgrades, Mutations-Maschine, Milchkanne (Schnittstelle unten), Tutorial erklärt Mist + Strom. Werkzeug-Shop/Hotbar bleiben noch, bis `InventoryClient`/`MenuUI` frei sind | `feature/upgrades-server` (baut auf PR #13 auf) | neu: `src/server/UpgradeService.lua`, `src/server/UpgradeManager.server.lua`, `src/server/MutationService.lua`, `src/server/MutationManager.server.lua`; geändert: alle Dateien aus PR #13, `src/server/FarmerManager.server.lua`, `src/server/PlayerDataManager.server.lua`, `src/client/TutorialClient.client.lua` | fertig, PR #14 offen (zuerst PR #13 mergen; in Studio noch nicht getestet) |
| Maxi | Hof-Ausbau: Farmen viel größer, Biogasanlage neu (groß, bewegt, wächst mit dem Turbo), Schubkarre an der Figur, Mist-Kombo, Goldregen | `feature/hof-ausbau` (baut auf PR #14 auf) | neu: `src/client/BiogasClient.client.lua`, `src/client/CartClient.client.lua`, `src/client/GoldRainClient.client.lua`, `src/server/GoldRainManager.server.lua`; geändert: `src/shared/BiogasModelBuilder.lua`, `src/shared/CowData.lua`, `src/server/FarmBuilder.lua`, `src/server/MapBuilder.server.lua`, `src/server/ManureManager.server.lua`, `src/server/ManureService.lua`, `src/server/GearManager.server.lua`, `src/server/GearService.lua`, `src/client/ManureClient.client.lua`, `src/client/OverviewClient.client.lua`, `src/client/GearClient.client.lua`, `default.project.json` | in Arbeit |
| Archie | UI-Redesign: HUD und Fenster neu gestalten (Stil zentral in Theme/Palette) | `feature/ui-redesign` | `src/client/Theme.lua`, `src/shared/Palette.lua`, `src/client/CoinDisplay.client.lua`, `src/client/MenuUI.client.lua`, `src/client/InventoryClient.client.lua`; `src/client/UpgradeClient.client.lua` erst nach PR #12 | pausiert bis Fr 18.12. (Entwürfe wirkten zu sehr nach KI, neuer Anlauf) |

## Cow Farm 2.0 – der Plan

Das neue Spielprinzip steht im Konzept **"Cow Farm 2.0 – neues Spielprinzip"**
(https://claude.ai/artifact/UZCRuDD52A79MoSySmdbk3, von Archie, Lehrer und Maxi abgestimmt am 11.12.2026):
Kühe machen Mist → einsammeln (Schubkarre) → Biogasanlage → Strom ⚡ → Hof-Upgrades und Mutations-Maschine.
Liegender Mist senkt die Milch (−10 % pro Fladen, höchstens −50 %). Werkzeug-Shop, Hotbar und Milch-Eimer
als Gegenstände fallen weg, statt Raster gibt es einen Stall mit Boxen. Gebaut wird in 5 Schritten,
**Archie** macht vor allem Modelle und Oberfläche (`tools/`, `assets/`, `src/client/`), **Maxi** Server und
Daten (`src/server/`, `CowData`, `default.project.json`).

### Schritt 1: Mist + Biogas – Schnittstelle (beide halten sich daran)

So reden Server (Maxi) und Client (Archie) miteinander. Ändert einer etwas daran, hier zuerst eintragen.

- **Spieler-Attribute** (setzt nur der Server): `Power` (Strom ⚡), `CartManure` (Mist in der Schubkarre),
  `CartCapacity` (Start 25), `MagnetRadius` (Start 4).
- **Kuhfladen** liegen im Ordner `Manure` im Plot des Spielers (`Workspace.CowFarmLayout.Plots.<Plot>.Manure`).
  Jeder ist ein Model mit Tag `Manure` und Attributen `Amount` (Mist), `Golden` (bool), `OwnerUserId`.
  Der Server baut ihn mit `BiogasModelBuilder.BuildManure(cframe, golden)` (Archie, Ersatz aus Parts eingebaut).
- **Einsammeln entscheidet der Server:** Er prüft alle 0,2 s den Abstand Charakter ↔ Fladen (`MagnetRadius`),
  zählt `CartManure` hoch (nicht über `CartCapacity`), löscht den Fladen und schickt
  `Remotes.ManureCollected:FireClient(player, amount, golden, position)` (neues RemoteEvent, S→C).
  Der Client macht nur den Effekt (Fladen fliegt zur Figur, „plopp“, „+3 Mist“).
- **Kuh dreckig:** Der Server setzt am Kuh-Modell das Attribut `Dirty` (0–5 = Fladen neben dieser Kuh)
  und rechnet beim Melken −10 % pro Fladen. Fliegen und rotes „Dreckig −30 %“ macht der Client.
- **Biogasanlage:** `BiogasModelBuilder.BuildPlant(cframe)` (Archie) gibt ein Model mit PrimaryPart `Root`
  (Boden-Mitte, Vorderseite −Z) und den Teilen `DepositPoint` (dort kommt der ProximityPrompt „Abladen“ hin,
  baut der Server) und `Kuppel`. Der Server setzt am Anlagen-Model die Attribute `Tank` (Mist, der noch
  verarbeitet wird) und `TankMax`; der Client lässt die Kuppel danach leuchten und füllen.
- **Abladen:** ProximityPrompt (Server) → `CartManure` → `Tank`, die Anlage macht 1 Mist/s zu 1 ⚡ (`Power`).

**Dazu mit dem Hof-Ausbau** (`feature/hof-ausbau`, Maxi):
- `ManureCollected` schickt zusätzlich `combo` und `bonus`: `(amount, golden, position, combo, bonus)`.
- Fladen: Attribut `Cell` (Feld der Weide); Goldregen-Fladen haben `Rain = true` und `DroppedAt`, kein `Cell`.
- Anlage (`BiogasPlant`): zusätzlich `Rate` (Mist pro Sekunde) und `TurboLevel` (1–3); Effekte macht `BiogasClient`.
- Workspace: `GoldRainAt` / `GoldRainUntil` (Server-Uhr), solange ein Goldregen angekündigt ist oder läuft.
- Farm-Maße: `CowData.Map.PlotBackZ` / `PlotFrontZ`; der Farm-Ursprung ist nicht mehr die Mitte.

### Schritt 2: Hof-Upgrades + Mutations-Maschine – Schnittstelle

Neue Remotes (Maxi trägt sie in `default.project.json` ein, Archies Fenster rufen sie auf):

- `GetUpgrades` (RemoteFunction) → Liste, Reihenfolge = Anzeige:
  `{ { Id = "Cart", Name = "Größere Schubkarre", Description = "Fasst mehr Mist", Level = 1, MaxLevel = 5,
  Cost = 50 (nil wenn fertig), Now = "25 Mist", Next = "50 Mist" (nil wenn fertig) }, ... }`
- `BuyUpgrade` (RemoteFunction, id) → `ok, message` (Server prüft Strom, zieht ab, setzt die Wirkung).
- `GetMutationInfo` (RemoteFunction) → `{ Chances = { { Id = "Gross", Name = "Groß", Chance = 25,
  Effect = "x1,5 Milch" }, ... } (ohne Niete, Niete = Rest), Pity = 2, PityMax = 5,
  Cows = { { Id = "c1", Name = "Trudi", Rarity = "Common", Mutation = "Golden" oder nil, Cost = 500 }, ... } }`
- `RollMutation` (RemoteFunction, cowId) → `ok, result` mit `result = { Mutation = "Golden" oder nil (Niete),
  Previous = "Gross" oder nil, NeedsChoice = true/false }` oder `false, message`.
  `NeedsChoice` = die Kuh hat schon eine Mutation und die neue ist nicht besser → Fenster fragt
  „Behalten oder ersetzen?“ → `ConfirmMutation` (RemoteFunction, cowId, keepNew) → `ok`.
- Mutations-Ids: `Gross`, `Golden`, `Duenger`, `Regenbogen`, `Blitz`. Der Server setzt am Kuh-Modell das
  Attribut `Mutation` (Aussehen macht später Archie in `CowModelBuilder`).
- Fenster öffnen: Server schickt `Remotes.OpenShop:FireClient(player, "Upgrades")` bzw. `"Mutation"`
  (z. B. ProximityPrompt an Biogasanlage/Maschine); der HUD-Knopf HOF (Taste U) öffnet Upgrades.
- **Maschine aufstellen (Maxi, Schritt 2):** `MutationMachineBuilder.Build(cframe)` (Archie) gibt Model
  `MutationMachine` mit Teil `InteractPoint` (dort ProximityPrompt „Mutation“ → `OpenShop(player, "Mutation")`).
  Am besten neben die Biogasanlage. Der Client lässt die nächste Maschine beim Drehen blitzen und leuchten.
- **Milchkanne:** Spieler-Attribute `Milk` (gibt es) und `MilkCapacity` (neu, Start 200). HUD zeigt „120/200“.

## Als Nächstes – Archie

1. Doku in `PROJECT_OVERVIEW.md` (Deko, Biogas, Upgrade-Fenster), sobald niemand sonst die Datei offen hat.
2. **Schritt 3 Modelle:** Stall mit Boxen und Ausbau-Stufen, sobald Schritt 1+2 auf dem Server laufen.

## Als Nächstes – Maxi

1. **Schritt 1 Server** (Schnittstelle oben): neue Module `src/server/ManureService.lua` (Regeln, nur Daten)
   und `src/server/ManureManager.server.lua` (Fladen fallen lassen alle 30 s pro ausgewachsener Kuh,
   3 Mist bei Holstein, mehr bei seltenen; höchstens 5 pro Kuh; 1 % golden = 25-fach; Einsammeln per Abstand;
   Abladen + Biogas 1 Mist/s), `Power`/`CartManure` speichern in `DataService`, Biogasanlage auf jede Farm in
   `FarmBuilder` (`BiogasModelBuilder.BuildPlant`), Milch-Abzug für `Dirty` in `CowManager`,
   RemoteEvent `ManureCollected` in `default.project.json`, Werte in `CowData`.
2. **Schritt 2 Server:** `UpgradeService` (Hof-Upgrades für Strom, Werte in `CowData`), Mutations-Maschine
   (Chancen fest, nicht vom Wetter, Pech-Schutz nach 5 Nieten), Milchkanne statt Eimer,
   Werkzeug-Shop und Hotbar-Code entfernen.

## Später (Schritte 3–5 aus dem Konzept)

- **Schritt 3 Stall:** Boxen statt 36-Felder-Raster, Warteliste, Kühe verkaufen (Archie: Stall-Modell,
  Fenster MEINE KÜHE; Maxi: `CowManager`/`FarmBuilder`, alte Spielstände umrechnen).
- **Schritt 4 Maschinen + offline:** Mist-Roboter, Melkmaschine (= Bauer Sepp), Gastank, Fenster
  „Während du weg warst“.
- **Schritt 5 Ziele:** Tagesaufgaben, Hof-Level, Kuh-Album.
- `CowManager.server.lua` in Module aufteilen, Anfrage-Limit für Remotes (`RateLimit.lua`).
- **Blender-Deko einbauen:** in `FarmBuilder`/`MapBuilder` `DecoModelBuilder` statt `FarmProps`
  (`local Props = DecoModelBuilder.HasModels() and DecoModelBuilder or FarmProps`).

## Erledigt

- Mutations-Maschine: Modell `MachineParts`, `MutationMachineBuilder.Build/Flash`, Effekt beim Drehen (Archie, PR #12). Maxi stellt sie in Schritt 2 auf.
- Sounds aus den Notizen in `CowData.Config` (Spritzer, Eimer voll, Musik, Shop-Glocke, Fanfare) (Maxi, PR #11).
  `feature/werkzeug-meshes` verworfen und gelöscht (Werkzeug-Shop fällt weg).
- Schritt 2 (Archie): `UpgradeClient` mit Fenstern HOF-UPGRADES und MUTATIONS-MASCHINE (Vorschau-Daten, bis die Remotes da sind), Milchkanne „120/200“ und Knopf HOF (U) im HUD (PR #10). **Wartet auf Maxis Server-Teil.**
- Schritt 1 (Archie): Biogasanlage, Kuhfladen, Schubkarre aus Blender (`BiogasParts.rbxmx`), `BiogasModelBuilder` (BuildPlant/BuildManure/BuildCart), `ManureClient` (Einsammel-Effekt, Fliegen + „Dreckig −30 %“, Kuppel), HUD Strom + Schubkarre (PR #9). **Wartet auf Maxis Server-Teil.**
- 3D-Deko aus Blender (19 Teile), `DecoParts.rbxmx`, `DecoModelBuilder` wie FarmProps, `tools/extract_model.py` (Archie, PR #8)
- Sound-IDs gesucht und in Studio geprüft, Liste unter "Notizen" (Archie)
- Holz-Stil fürs Tutorial: Willkommensfenster, Banner, goldener Pfeil (Archie, PR #7)
- Auto-Melker als Bauer: Bauer Sepp (NPC) geht auf der eigenen Weide über die Gassen von Kuh zu Kuh,
  setzt sich auf den Schemel und melkt – absichtlich langsam (ca. 25–30 s pro Kuh, ohne Milch-Mutationen).
  Einstellen im Auto-Melker-Shop (5.000 Coins, Gamepass = gratis), Pause/Weiter, Figur vor der Werkstatt
  (Maxi, `feature/auto-melker`). Neue Dateien: `FarmerModel.lua`, `FarmerService.lua`,
  `FarmerManager.server.lua`, `MilkBridge.lua`, `FarmerClient.client.lua`. Details in PROJECT_OVERVIEW.md
  ("Auto-Melker: Bauer Sepp").
- Werkzeug-Shop als 5. Shop (Heubündel, Striegel, Futtertrog, Kuhglocke, Goldener Trog, Wetterhahn,
  Wunder-Spray), Werkzeug in der Hotbar, frei auf der Farm aufstellen (wirkt auf Kuh-Plätze im Radius),
  Restzeit-Schild, Studio-Testmodus; Fix: gekaufte Kühe alle auf Feld 1 (Maxi, `feature/werkzeug-shop`).
  Neue Dateien: `GearService.lua`, `GearManager.server.lua`, `GearModels.lua`, `GearClient.client.lua`,
  `GearView.lua`. Details in PROJECT_OVERVIEW.md ("Werkzeug-Shop").
- Holz-Stil für Melk-Minispiel und Karte, Theme.grassStrip / Theme.titleSign (Archie, PR #5)
- 3D-Modelle für die Werkzeuge + Schuppen, ToolModelBuilder, Achsen-Fix für Meshes (Archie, PR #4)
- 3D-Eimer + Schemel aus Blender, Holz-Farm-UI, Kisten-Fix (Archie, PR #2)
- Kuh kippt nicht mehr beim Umdrehen (Maxi, PR #3)
- Bauernhof-Karte umgebaut (PR #1)

## Notizen

- **Für Maxi – Werkzeug-Modelle benutzen** (PR #4 ist gemergt, `git pull origin main`):
  `ToolModelBuilder.Build("Futtereimer" | "Kuhglocke" | "Buerste" | "Schuppen", cframe)` gibt ein fertiges
  Modell zurück (PrimaryPart `Root` = Boden-Mitte, Schuppen-Tür zeigt nach -Z wie bei den Shops),
  `ToolModelBuilder.SetSign(schuppen, "WERKZEUGE")` beschriftet das Schild. Zum Animieren: `Buerste_Rolle`
  drehen, `Glocke` pendeln. Ohne `Assets.ToolParts` kommen Ersatz-Blöcke.
- **Sound-IDs** (am 04.12.2026 in Studio geprüft: alle laden, Länge stimmt). Zum Eintragen in
  `CowData.Config` (Maxi, Aufgabe 2). Bevorzugt von den lizenzierten Roblox-Partnern
  ProSoundEffects (PSE) und APMOfficial (APM); Anhören: `https://create.roblox.com/store/asset/<ID>`

  | Feld in CowData.Config | ID | Was | Länge |
  |---|---|---|---|
  | `SquirtSoundId` | `rbxassetid://9125995935` | Spritzflasche, kurzer Strahl (PSE) | 1,4 s |
  | `MilkDoneSoundId` | `rbxassetid://9125703162` | kurzes Platschen (PSE), wird tiefer abgespielt | 0,8 s |
  | `AmbientSoundId` | `rbxassetid://1839752961` | "Banjo Groove", fröhliche Banjo-Musik (APM), Loop | 68 s |
  | `ShopOpenSoundId` | `rbxassetid://127488139302452` | Laden-Türglocke ("Shop Bell open") | 2,0 s |
  | `RareCowSoundId` | `rbxassetid://1844584698` | "Winner", kurze Siegesfanfare (APM) | 4,6 s |

  Ersatz, falls einer nicht gefällt: Spritzer `9125995426` (PSE), Eimer voll `9120501890` (Milchkanne
  schwappt, PSE), Musik `1841093494` "Country Roads (b)" / `1844701070` "Happy Polka" / Naturgeräusche
  `9112777821` "Farmland Presence" (PSE), Shop `111424747937311` (Türglocke), Fanfare `1845411858`
  "Top Prize" (APM). Die vorhandenen `4590662766` (Coins) und `535690488` (Muhen) laden auch.
  Nicht nehmen: Uploads von Spielmusik (Final Fantasy, Mario Kart usw.) – die werden oft gesperrt.
