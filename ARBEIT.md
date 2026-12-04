# Wer macht gerade was

Regeln dazu: [CLAUDE.md](CLAUDE.md). Kurz: **vor jeder Aufgabe** dieses Board auf `origin/main`
lesen, belegte Dateien nicht anfassen, eigene Aufgabe hier eintragen und pushen, *bevor* Code
geschrieben wird.

## Gerade in Arbeit

| Wer | Aufgabe | Branch | Belegte Dateien | Stand |
|---|---|---|---|---|
| Maxi | Archies Werkzeug-Modelle einbauen (Futtereimer → Futtertrog, Kuhglocke, Buerste → Striegel, Schuppen → Werkzeug-Shop) | `feature/werkzeug-meshes` | `src/shared/GearModels.lua`, `src/server/MapBuilder.server.lua` | fertig, PR offen |
| Maxi | Sounds aus den Notizen in `CowData.Config` eintragen | `feature/sounds` | `src/shared/CowData.lua` (nur die 5 Sound-Felder) | in Arbeit |

## Als Nächstes – Archie

1. **Doku nachtragen:** `PROJECT_OVERVIEW.md` um `make_deco.py`, `extract_model.py`, `DecoParts`,
   `DecoModelBuilder` ergänzen, sobald Maxis Werkzeug-Meshes-PR gemergt ist (der ändert die Datei).

## Als Nächstes – Maxi

1. **Archies Werkzeug-Modelle einbauen:** `ToolModelBuilder` in `GearModels.lua` benutzen
   (Futtereimer → Futtertrog, Kuhglocke, Buerste → Striegel, Schuppen → Werkzeug-Shop-Gebäude in
   `MapBuilder.server.lua`), Ersatz aus Parts bleibt. Wie es geht: siehe "Notizen" unten.
   Dateien: `GearModels.lua`, `MapBuilder.server.lua`. Vorher hier eintragen.
2. **Sounds eintragen:** die geprüften IDs aus "Notizen" in `CowData.Config` (5 Felder, sind gerade leer).

## Später (betrifft fast alles – nur nach Absprache, wenn sonst nichts in Arbeit ist)

- `CowManager.server.lua` in Module aufteilen (Melken, Zucht, Kisten, Plots, Inventar).
- Anfrage-Limit pro Spieler für alle Remotes (neues Modul `RateLimit.lua`).
- **Blender-Deko einbauen:** in `FarmBuilder`/`MapBuilder` `DecoModelBuilder` statt `FarmProps` für Bäume, Tannen,
  Laternen, Bänke, Heu, Trog, Zaun nehmen (`local Props = DecoModelBuilder.HasModels() and DecoModelBuilder or FarmProps`).
  Absprechen, wer es macht (Maxis Dateien).
- Balancing: Preis und Tempo vom Auto-Melker-Bauern (`CowData.Farmer`) nach dem Testen abstimmen.

## Erledigt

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
