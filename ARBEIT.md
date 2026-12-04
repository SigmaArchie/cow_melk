# Wer macht gerade was

Regeln dazu: [CLAUDE.md](CLAUDE.md). Kurz: **vor jeder Aufgabe** dieses Board auf `origin/main`
lesen, belegte Dateien nicht anfassen, eigene Aufgabe hier eintragen und pushen, *bevor* Code
geschrieben wird.

## Gerade in Arbeit

| Wer | Aufgabe | Branch | Belegte Dateien | Stand |
|---|---|---|---|---|
| Archie | Holz-Stil fürs Tutorial | `feature/holz-tutorial` | `src/client/TutorialClient.client.lua`, `src/client/Theme.lua` | in Arbeit |

## Als Nächstes – Archie

1. **Holz-Stil fürs Tutorial**: Willkommensfenster und Hinweis-Leiste in `TutorialClient.client.lua`
   (+ evtl. `Theme.lua`). Falls Maxi einen Tutorial-Schritt für Werkzeuge will: vorher hier absprechen.
2. **Funktionierende Sound-IDs suchen** (Melken, Eimer voll, Musik, Shop öffnen, Fanfare) und
   unten unter "Notizen" sammeln. Eintragen in `CowData.lua` macht Maxi (siehe unten).
3. **3D-Deko in Blender** (Bäume, Laternen, Bänke, Heuballen, Fässer, Trog, Zaunstück): erst nur
   die Modelle (`tools/`, `assets/`). Einbau in `MapBuilder` erst nach Absprache.

## Als Nächstes – Maxi

1. **Archies Werkzeug-Modelle einbauen:** `ToolModelBuilder` in `GearModels.lua` benutzen
   (Futtereimer → Futtertrog, Kuhglocke, Buerste → Striegel, Schuppen → Werkzeug-Shop-Gebäude in
   `MapBuilder.server.lua`), Ersatz aus Parts bleibt. Wie es geht: siehe "Notizen" unten.
   Dateien: `GearModels.lua`, `MapBuilder.server.lua`. Vorher hier eintragen.
2. Danach: Sounds aus den Notizen in `CowData.lua` eintragen.

## Später (betrifft fast alles – nur nach Absprache, wenn sonst nichts in Arbeit ist)

- `CowManager.server.lua` in Module aufteilen (Melken, Zucht, Kisten, Plots, Inventar).
- Anfrage-Limit pro Spieler für alle Remotes (neues Modul `RateLimit.lua`).
- Deko-Modelle und Shop-Gebäude als Meshes in `MapBuilder` einbauen.
- Balancing: Preis und Tempo vom Auto-Melker-Bauern (`CowData.Farmer`) nach dem Testen abstimmen.

## Erledigt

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
- Sound-IDs: …
