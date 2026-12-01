# Arbeitsstand

Pflege nur durch den Koordinator. Status: offen · in Arbeit · fertig · zusammengeführt.

## Welle 0 – Fundament & Verträge

| Schritt | Inhalt | Status | Notiz |
|---|---|---|---|
| W0.1 | Repository & Werkzeuge | fertig | check.sh, clean.sh, .swift-format, Doku-Gerüst |
| W0.2 | Swift-Paket `MacselectKit` | fertig | 12 Module + Test-Targets |
| W0.3 | Xcode-Projekt | fertig | 3 Targets, geteilte Schemata, Dev-/Release-Konfiguration, Info.plist mit UTType und Diensten, Einbettung von CLI und Helfer; alle drei bauen (`CODE_SIGNING_ALLOWED=NO`) |
| W0.4 | Datenmodell | fertig | 18 Stufe-1-Tests grün |
| W0.5 | Ports | fertig | 22 Ports + 9 Fassaden, Helfer-XPC-Vertrag, `SystemWallClock` |
| W0.6 | Testhilfen | fertig | Fakes für alle Ports, Fassaden-Stubs, `SampleCollections`, 48 Tests grün |
| W0.7 | UI-Gerüst | fertig | `ServiceContainer`, `AppModel`, `RunState`, `EditorModel`, Hauptfenster und Szenen, DesignSystem, Platzhalter an allen Andockpunkten, Kataloge DE/EN, 56 Tests grün |
| W0.8 | Architektur-Dokument, Gate G0 | fertig | `docs/architektur.md`, `scripts/check.sh` grün |

## Welle 1 und 2

| Paket | Status | Branch | Notiz |
|---|---|---|---|
| A1 Resolver | offen | | |
| A2 Zielbaum & Namen | offen | | |
| A3 Speicher | offen | | |
| A4 Disk-Image-Adapter | offen | | |
| A5 Dateisystem-Adapter | offen | | |
| A6 Schlüsselbund | offen | | |
| B1 Lauf-Pipeline | offen | | |
| B2 Ziele | offen | | |
| B3 Auslöser | offen | | |
| B4 Editor: Quelle | offen | | |
| B5 Editor: Ziel & Inspektor | offen | | |
| B6 Fensterrahmen | offen | | |
| B7 Assistent & Nebenfenster | offen | | |

## Welle 3

| Paket | Status | Branch | Notiz |
|---|---|---|---|
| C1 Composition Root | offen | | |
| C2 CLI, Kurzbefehle, Dienste | offen | | |
| C3 root-Helfer | offen | | |
| C4 Skripte | offen | | |

## Gates

| Gate | Status |
|---|---|
| G0 Verträge eingefroren | erreicht (01.12.2026) |
| G2 Alles gebaut, Stufe 1 grün | offen |
| G3 App vollständig, nie gestartet | offen |
