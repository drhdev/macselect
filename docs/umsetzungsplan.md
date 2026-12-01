# macselect – Umsetzungsplan

Stand: 01.12.2026 · Grundlage: [concept.md](concept.md) · Verbindliche Regeln: [CLAUDE.md](../CLAUDE.md)

Dieser Plan legt fest, **in welcher Reihenfolge** macselect gebaut wird, **wer** (welches Arbeitspaket bzw. welcher Subagent) **welche Dateien** besitzt und **wann** getestet wird. Er ist so geschnitten, dass

1. zuerst alle **Verträge** (Datenmodell, Schnittstellen, Projektgerüst) entstehen und danach eingefroren sind,
2. alle weiteren Arbeitspakete nur noch gegen diese Verträge programmieren und deshalb **parallel** laufen können, ohne sich gegenseitig zu blockieren oder dieselben Dateien anzufassen,
3. **nichts auf dem Mac ausprobiert wird, bevor die App vollständig umgesetzt ist.** Getestet wird erst in der Testphase T, nach ausdrücklicher Freigabe, mit vollständigem Aufräumen.

---

## 1. Überblick

```
Welle 0  Fundament & Verträge         sequenziell, 1 Agent (Koordinator)
   │      Gate G0: Verträge eingefroren
   ▼
Welle 1  Kernlogik & System-Adapter   A1 … A6 parallel ┐ beide Wellen hängen nur von Welle 0 ab
Welle 2  Ablauf, Ziele, Auslöser, UI   B1 … B7 parallel ┘ und dürfen gleichzeitig laufen
   │      Gate G2: alles gebaut, Stufe-1-Tests grün
   ▼
Welle 3  Integration & Skripte         C1 … C4 parallel (getrennte Ordner)
   │      Gate G3: App vollständig, nie gestartet → Freigabe durch dich
   ▼
Phase T  Testen am Mac                 T1 → T2 → T3, jeweils mit Aufräumen + Nachweis
   │
   ▼
Phase I  Installation                  nur auf ausdrücklichen Wunsch
```

**Umfang von Version 1.0:** Konzept-Phasen 1–5 vollständig (Sammlungen, Zwei-Fenster-Editor, Regeln, DMG-Aktion inkl. fortlaufendem Sparsebundle, lokale/USB/SMB/NFS-Ziele, alle Auslöser, Menüleiste, Wiederherstellen, Dienste-Menü, CLI, Kurzbefehle, root-Helfer). Konzept-Phase 6 (Zertifikats-Verschlüsselung, ZIP, rsync) ist **nicht** Teil von 1.0. Das Datenmodell lässt aber Platz dafür (erweiterbare `ActionType`-Aufzählung).

## 2. Präzisierungen gegenüber dem Konzept

Diese Festlegungen beseitigen „oder“-Stellen im Konzept, damit später nichts umgebaut werden muss:

| Thema | Festlegung | Grund |
|---|---|---|
| Menüleisten-Agent | **Ein einziger App-Prozess** mit `MenuBarExtra` + Fenstern. Er bleibt nach dem Schließen der Fenster in der Menüleiste und wird per `SMAppService.mainApp` zum Anmeldeobjekt. Es gibt keine separate Agent-App. | weniger Targets, weniger Rückstände im System, kein IPC zwischen App und Agent |
| Phase-0-Spike | **Entfällt.** Offene Punkte werden **in beiden Varianten** implementiert. Der root-Helfer bekommt `SMAppService.daemon` *und* ein Installationsskript. Welche Variante Standard wird, entscheidet Test T3. | keine Experimente am Mac vor der Umsetzung |
| Abhängigkeiten | **Keine Fremdpakete.** Nur Apple-SDKs und die Xcode-Toolchain (inkl. `swift format`). Die CLI parst ihre Argumente selbst. | offline baubar, nichts zu installieren |
| Bundle-IDs | Release `local.macselect.app`, Debug/Test `local.macselect.app.dev` (Name „macselect Dev“). Helfer `local.macselect.helper(.dev)`. | Test-Builds sind sauber vom späteren echten Programm getrennt und rückstandsfrei entfernbar |
| Einstellungen | Ausschließlich `settings.json` unter dem App-Ordner, **kein** `UserDefaults`/`@AppStorage` für Fachdaten. | alles an einem Ort, testbar, per Umgebungsvariable umleitbar |
| App-Ordner | `AppPaths` wird injiziert. Die Umgebungsvariable `MACSELECT_HOME` leitet alle Pfade um (Tests). Debug-Builds nutzen ohne Variable `~/Library/Application Support/macselect-dev/`. | Tests berühren nie echte Daten |
| Projektdatei | Xcode-Projekt mit **ordner-synchronisierten Gruppen**. Fast aller Code liegt in einem lokalen Swift-Paket. Nur Welle 0 ändert `project.pbxproj`. | keine Merge-Konflikte in der Projektdatei bei parallelen Agenten |

## 3. Zielstruktur des Repositorys

```
macselect/
├── CLAUDE.md                     Projektregeln (verbindlich)
├── README.md
├── .gitignore  .swift-format
├── macselect.xcodeproj           nur Welle 0 ändert diese Datei
├── App/                          Xcode-Target „macselect“: Composition Root, InfoPlist.xcstrings,
│                                 Assets, Localizable.xcstrings, App Intents
├── CLI/                          Xcode-Target „macselect-cli“ (wird in die App eingebettet)
├── Helper/                       Xcode-Target „macselect-helper“
├── Config/                       App-Info.plist, launchd-plists (Release/Dev); eingefroren wie das Projekt
├── Packages/MacselectKit/
│   ├── Package.swift             nur Welle 0 ändert diese Datei
│   ├── Sources/
│   │   ├── MacselectModel/       Datenmodell (W0.4)
│   │   ├── MacselectPorts/       Schnittstellen für alle Seiteneffekte (W0.5)
│   │   ├── MacselectTestSupport/ Fakes für alle Ports (W0.6)
│   │   ├── MacselectEngine/      reine Logik, nur gegen Ports
│   │   │   ├── Resolver/         A1
│   │   │   ├── Tree/  Naming/    A2
│   │   │   ├── Run/  Manifest/   B1
│   │   │   └── Schedule/         B3
│   │   ├── MacselectStore/       A3
│   │   ├── MacselectDiskImage/   A4
│   │   ├── MacselectFileSystem/  A5
│   │   ├── MacselectKeychain/    A6
│   │   ├── MacselectDestinations/ B2
│   │   ├── MacselectTriggers/    B3
│   │   ├── MacselectHelperProtocol/ W0.5 (XPC-Vertrag), Client in C3
│   │   └── MacselectUI/
│   │       ├── Shell/  DesignSystem/   W0.7
│   │       ├── Editor/Source/          B4
│   │       ├── Editor/Target/  Inspector/  B5
│   │       ├── Frame/  History/  Run/  B6
│   │       └── Onboarding/  Settings/  MenuBar/  Restore/  B7
│   └── Tests/<Modul>Tests/       je Modul, Unterordner wie oben
├── scripts/                      check.sh, clean.sh (W0.1); build/install/test-env (C4)
└── docs/                         concept.md, umsetzungsplan.md, architektur.md,
                                  entscheidungen.md, arbeitsstand.md, testprotokoll.md
```

**Abhängigkeitsrichtung der Module (keine Zyklen, von W0 festgelegt):**

```
MacselectModel ◀── MacselectPorts ◀── MacselectEngine
                        ▲   ▲               ▲
       Adapter ─────────┘   │               │
  (Store, DiskImage,        │          MacselectUI ◀── App (Composition Root)
   FileSystem, Keychain,    │               ▲
   Destinations, Triggers)  └── MacselectTestSupport (nur Tests & #Preview)
```

- Die **Engine** und die **UI** kennen nur `Model` und `Ports`, nie einen konkreten Adapter.
- Nur `App/`, `CLI/` und `Helper/` verdrahten die echten Adapter (Composition Root).
- Adapter kennen keine anderen Adapter. Brauchen sie etwas anderes, geht das über einen Port.

## 4. Welle 0 – Fundament & Verträge (sequenziell)

Ein Agent (der Koordinator) arbeitet W0.1–W0.8 nacheinander ab. Danach sind **Modell, Ports, Modulgrenzen, Projektdateien und UI-Gerüst eingefroren** (Gate G0). Welle 0 programmiert die Verträge vollständig, nicht nur als Stubs, denn alle späteren Pakete hängen davon ab.

### W0.1 Repository & Werkzeuge
- Repo existiert bereits (`origin` = github.com/drhdev/macselect, `main`); `.gitignore` liegt vor und wird bei Bedarf ergänzt. `.swift-format` (4 Leerzeichen, Zeilenlänge 120).
- `scripts/check.sh`: führt nacheinander `swift format lint --strict --recursive`, `swift build`, `swift test` (nur Stufe 1) und `xcodebuild build` (alle drei Targets, `-derivedDataPath .build/xcode`, `CODE_SIGNING_ALLOWED=NO`) aus. Ein Fehler stoppt das Skript mit Exit-Code ≠ 0.
- `scripts/clean.sh`: löscht `.build/` und nichts anderes.
- Legt `.build/.metadata_never_index` an, damit Spotlight die Build-Produkte nicht indiziert.
- Legt `docs/entscheidungen.md` (Entscheidungsprotokoll), `docs/arbeitsstand.md` (Status je Arbeitspaket) und `README.md` (kurz) an.

### W0.2 Swift-Paket `MacselectKit`
- `Package.swift` mit `swift-tools-version` der installierten Toolchain (6.4), Plattform macOS 27, **allen** Modulen aus Abschnitt 3 und je einem Test-Target.
- Swift-Einstellungen für alle Targets: Swift-6-Sprachmodus, Warnungen als Fehler (`.treatAllWarnings(as: .error)`).
- `MacselectUI` bekommt `defaultIsolation(MainActor.self)`. Die übrigen Module bleiben `nonisolated`.
- Jedes Modul enthält eine Platzhalterdatei, damit es kompiliert. Später kommen **keine neuen Module** hinzu.

### W0.3 Xcode-Projekt
- `macselect.xcodeproj` (aktuelles Projektformat, ordner-synchronisierte Gruppen `App/`, `CLI/`, `Helper/`), lokales Paket `Packages/MacselectKit` eingebunden.
- Targets:
  - **macselect** (App, SwiftUI-Lebenszyklus) bettet die CLI unter `Contents/Helpers/macselect` und den Helfer samt plist unter `Contents/Library/LaunchDaemons/` ein.
  - **macselect-cli** (Kommandozeilenprogramm)
  - **macselect-helper** (Kommandozeilenprogramm, LaunchDaemon)
- Konfigurationen: Debug (`.dev`-Bundle-IDs, Name „macselect Dev“) und Release.
- Einstellungen: Hardened Runtime an, App-Sandbox aus, Deployment-Target macOS 27, Swift 6, Warnungen als Fehler.
- Info.plist:
  - `LSApplicationCategoryType`, UTType-Deklaration `local.macselect.collection` (Endung `.macselect`), `NSServices`-Eintrag „Zu macselect hinzufügen“
  - Zweck-Texte für Datenschutzabfragen auf Deutsch und Englisch
- Signierung: Debug „Sign to Run Locally“, Release mit Identität „macselect Local Signing“. Gebaut wird während der Umsetzung immer mit `CODE_SIGNING_ALLOWED=NO`.

### W0.4 Datenmodell `MacselectModel` (vollständig)
Alle Typen als `struct`/`enum`, `Codable`, `Sendable`, `Hashable`, ohne Seiteneffekte:
- `Collection` (id, name, symbol, color, layout.rootDrop, tree, action, destinations, triggers, passwordRef, lastSourceLocation), `schemaVersion = 1` mit Migrationshaken.
- `TreeNode` (`folder` | `item` | `rule`) mit stabiler `NodeID`.
- `SourceRef` (Pfad mit `~`-Platzhalter, optional Bookmark-Daten).
- `Rule` (Muster Glob/Regex, Auswahl `newest(n)`/`all`/`modifiedWithin(days)`, Sortierung, rekursiv, `maxAgeDays`), `ExcludePattern`.
- `Action` (`ActionType`: `encryptedDMG`; Modus `newImageEachRun`/`continuousSparsebundle`; `fullImageEveryWeeks`; `fileNameTemplate`; `compression` auto/an/aus; `verify` off/quick/full; `askPasswordEachRun`).
- `Destination` (`localFolder`, `removableVolume(uuid, subfolder, ejectAfterRun)`, `networkShare(url, protocol smb/nfs, credentialRef)`) mit `Retention` (`keepLast(n)`, `keepOnlyLatest`, `keepAll`).
- `Trigger` (`manual`, `schedule(weekday/day, time, catchUp)`, `volumeMount(uuid)`, `shareReachable(maxAgeDays)`, `atLogin`).
- `AppSettings`, `PasswordRef` (`default` | `collection(id)` + Version), `RunRecord`, `RunPhase`, `RunProgress`, `RunOutcome`, `ResolvedEntry`, `EntryStatus` (`ok`, `missing`, `noAccess`, `needsFullDiskAccess`, `needsRoot`, `systemProtected`, `stale(days)`), `Manifest`/`ManifestEntry`.
- `MacselectError` als fachliche Fehleraufzählung mit deutschsprachigen, handlungsorientierten Meldungen (`LocalizedStringResource`).
- Stufe-1-Tests: Codable-Rundreise, Beispieldatei aus Konzept §8 als Fixture, Migrationshaken.

### W0.5 Schnittstellen `MacselectPorts` (vollständig)
Für **jeden** Seiteneffekt ein Protokoll (`Sendable`, async, `throws(MacselectError)` wo sinnvoll). Die Tabelle legt zugleich fest, wer was implementiert:

| Port | Zweck | Echte Implementierung |
|---|---|---|
| `AppPaths` (struct) | alle Verzeichnisse, umleitbar per `MACSELECT_HOME` | W0.5 |
| `FileSystemReading` | Verzeichnis auflisten (inkl. versteckter Dateien), Attribute, Lesbarkeit, root-/SIP-Erkennung | A5 |
| `FileCopying` | Kopieren mit Metadaten, SHA-256 beim Kopieren | A5 |
| `BookmarkResolving` | Bookmark erzeugen/auflösen, „verschoben“ erkennen | A5 |
| `VolumeInfoProviding` | freier Platz, Dateisystemtyp (FAT32/exFAT/APFS), intern/extern | A5 |
| `PermissionChecking` | Festplattenvollzugriff vorhanden? | A5 |
| `ProcessRunning` | Programm starten, stdin-Daten, Abbruch | A4 |
| `DiskImageServicing` | create, attach, detach, convert, verify, chpass, compact, info | A4 |
| `SecretStoring` | Passwörter und Zugangsdaten lesen, schreiben, löschen (Präfix konfigurierbar) | A6 |
| `CollectionStoring` / `SettingsStoring` / `HistoryStoring` | Persistenz | A3 |
| `DestinationResolving` → `DestinationSession` | Ziel bereitstellen (einhängen), Platz prüfen, `.partial` schreiben, umbenennen, Aufbewahrung, freigeben/auswerfen | B2 |
| `NetworkDiscovering` | NAS per Bonjour finden | B2 |
| `ReachabilityObserving` | Erreichbarkeit eines Hosts als `AsyncStream` | B2 |
| `VolumeObserving` | Mount/Unmount-Ereignisse mit Volume-UUID als `AsyncStream` | B2 |
| `WallClock` | aktuelle Zeit, Warten bis Zeitpunkt | Engine (Standard), Fake |
| `SystemEventObserving` | Aufwachen, Anmelden | B3 |
| `LoginItemManaging` | Anmeldeobjekt an/aus/Status | B3 |
| `Notifying` | Mitteilungen | C1 |
| `PrivilegedFileReading` | root-Dateien über den Helfer ins Image kopieren, Helfer-Status/Installation | C3 |

Fachliche Fassaden, die in der Engine implementiert werden (Protokolle hier, damit UI und Agenten parallel arbeiten können):

| Fassade | Implementierung |
|---|---|
| `CollectionResolving` (Sammlung → `ResolvedCollection` mit Zielpfaden, Status, Summen) | A1 |
| `RuleSuggesting` (ähnliche Dateinamen → Regelvorschlag) | A1 |
| `TreeEditing` (reine Transformationen am Zielbaum, Konflikterkennung) | A2 |
| `FileNameRendering`, `RetentionPlanning`, `TargetConstraintChecking` (FAT32/Größe) | A2 |
| `RunExecuting` (Lauf starten → `AsyncStream<RunProgress>`, Abbruch, Warteschlange je Sammlung) | B1 |
| `ScheduleCalculating`, `TriggerCoordinating` | B3 |

`MacselectHelperProtocol`: `@objc`-XPC-Protokoll (Mach-Service-Name, Methoden `copyAllowlisted(paths:intoMountedImage:)`, `version()`), Format der Freigabeliste `allowlist.json`.

Stil-Beispiel (verbindlich für alle Ports):

```swift
public protocol DiskImageServicing: Sendable {
    func create(_ request: CreateImageRequest, password: SecretData) async throws(MacselectError) -> URL
    func attach(_ image: URL, password: SecretData) async throws(MacselectError) -> MountedImage
    func detach(_ mounted: MountedImage, force: Bool) async throws(MacselectError)
    // convert, verify, changePassword, compact, info …
}
```

`SecretData` ist ein eigener Typ, der Passwörter nie über `description`, Logs oder `Codable` preisgibt.

### W0.6 Testhilfen `MacselectTestSupport`
Für jeden Port ein Fake, der alles im Speicher hält: In-Memory-Dateisystem mit Zeitstempeln, aufzeichnender `ProcessRunning`, In-Memory-Schlüsselbund, manuell steuerbare Uhr, steuerbare `AsyncStream`-Quellen für Volumes/Netz. Dazu `ServiceContainer.preview` mit Beispielsammlungen (Enpass-Fall, Dotfiles, große Sammlung) für `#Preview` und Tests, sowie `TestDirectory`, einen Helfer, der einen eigenen Ordner unter `$TMPDIR/macselect-test-<UUID>` anlegt und ihn im Teardown garantiert löscht.

### W0.7 UI-Gerüst `MacselectUI/Shell` + `DesignSystem`
- `ServiceContainer`: alle Ports und Fassaden als Existentials, über `@Environment` injiziert.
- `AppModel` (`@Observable`, `@MainActor`): Sammlungsliste, Auswahl, Laufzustände.
- `EditorModel` (`@Observable`): **nur gespeicherter Zustand** (Quell-Ort, Quell-Auswahl, Ziel-Auswahl, Hervorhebungen, Filter, Undo-Manager). Verhalten kommt später in eigenen Extension-Dateien der Pakete B4/B5.
- Hauptfenster mit `NavigationSplitView`, leeren Platzhalter-Views an allen Andockpunkten (Quelle, Ziel, Inspektor, Kopfzeile, Verlauf, Assistent, Einstellungen, Menüleiste, Wiederherstellen), Szenen `WindowGroup`, `Settings`, `MenuBarExtra`.
- `DesignSystem`: Abstände, Statusfarben + Symbole (ok/Warnung/Fehler immer mit Symbol und Text), Sammlungssymbole/-farben, wiederverwendbare Bausteine (Status-Badge, Chip, Herkunftszeile).
- `Localizable.xcstrings` (Deutsch als Ausgangssprache, Englisch).

### W0.8 Architektur-Dokument & Gate G0
- `docs/architektur.md`: Module, öffentliche Schnittstellen (aus dem Code generiert bzw. zusammengefasst), Besitzverhältnisse (Abschnitt 7), Konventionen.
- `scripts/check.sh` grün. Commit „Welle 0: Verträge“.
- **Ab jetzt sind eingefroren:** `Package.swift`, `project.pbxproj`, `MacselectModel`, `MacselectPorts`, `MacselectHelperProtocol`, `Shell/`, `DesignSystem/`. Änderungen nur noch über das Verfahren in Abschnitt 8.

## 5. Welle 1 und 2 – parallele Arbeitspakete

Alle Pakete hängen **nur von Welle 0** ab. Welle 1 und 2 sind nur eine Priorisierung: Bei genügend Kapazität laufen alle 13 Pakete gleichzeitig. Empfohlen sind höchstens 6–7 gleichzeitige Agenten, damit das Zusammenführen überschaubar bleibt. Jedes Paket testet seine Logik mit den Fakes aus W0.6 (Stufe 1). Echte Systemaufrufe werden erst in Phase T geprüft.

### Welle 1 – Kernlogik & System-Adapter

| ID | Paket | Besitzt (schreibt nur hier) | Lieferumfang |
|---|---|---|---|
| **A1** | Resolver | `Engine/Resolver/`, `Tests/MacselectEngineTests/Resolver/` | `CollectionResolving`: feste Dateien/Ordner (rekursiv, Ausschlussmuster), Regeln (Glob/Regex, neueste n, geändert in X Tagen, Sortierung, rekursiv), Status je Eintrag inkl. root/FDA/SIP, Frische-Warnungen, Summen, deterministische Reihenfolge, Zielpfade gemäß Baum und `rootDrop`. `RuleSuggesting`: erkennt Dateifamilien (`Name_Datum.ext`). |
| **A2** | Zielbaum & Namen | `Engine/Tree/`, `Engine/Naming/` + Tests | `TreeEditing`: hinzufügen, Ordner anlegen, umbenennen, verschieben, entfernen, „Neu zuordnen“ als reine Wert-Transformationen (Undo-fähig), Konflikterkennung mit Vorschlag `config (ssh)`. `FileNameRendering` (`{collection}`, `{date:…}`, `{counter}`, `{host}`, Bereinigung unzulässiger Zeichen). `RetentionPlanning` (nur von macselect erzeugte Dateien, erkennbar an Namensschema + xattr-Marker). `TargetConstraintChecking` (FAT32 4 GB, Platzbedarf inkl. Reserve). |
| **A3** | Speicher | `MacselectStore/` + Tests | `CollectionStoring` (eine JSON-Datei je Sammlung, atomares Schreiben, `~`-Platzhalter), `SettingsStoring`, `HistoryStoring` (JSON Lines je Sammlung, Rotation), Export/Import `.macselect`, Schema-Migration, Schutz vor kaputten Dateien (Sicherheitskopie statt Überschreiben). Arbeitet ausschließlich unter `AppPaths`. |
| **A4** | Disk-Image-Adapter | `MacselectDiskImage/` + Tests | `SystemProcessRunner` (`Process`, async, Abbruch, stdin-Pipe), `HdiutilDiskImageService`: baut Argumentlisten für create (SPARSE/SPARSEBUNDLE, AES-256, APFS, `-stdinpass`), attach (`-nobrowse -mountrandom -plist`), detach (`-force` bei Abbruch), convert (ULFO/LZFSE bzw. UDRO ohne Kompression), verify, chpass, compact, info. Parst `-plist`-Ausgaben. Bildet Fehler auf `MacselectError` ab. **Stufe-1-Tests nur mit aufzeichnendem Runner und Fixture-Ausgaben.** |
| **A5** | Dateisystem-Adapter | `MacselectFileSystem/` + Tests | `FileSystemReading` (URL-Ressourcenwerte, versteckte Dateien, root-/SIP-Erkennung), `FileCopying` (`copyfile(3)` mit Metadaten, xattr, ACL, Tags; streamendes SHA-256 mit CryptoKit), `BookmarkResolving`, `VolumeInfoProviding` (`statfs`, verfügbare Kapazität), `PermissionChecking` (FDA-Heuristik über geschützte Probe-Pfade, nur lesend). Stufe-1-Tests ausschließlich in `TestDirectory`. |
| **A6** | Schlüsselbund | `MacselectKeychain/` + Tests | `SecretStoring` über Security-Framework (generische Passwörter für DMG-Passwörter mit Version, Internet-Passwörter für SMB), konfigurierbares Service-Präfix (Tests: `local.macselect.test.<UUID>`), Passwortgenerator, Stärkeschätzung. Stufe-1-Tests nur für Generator, Stärke und Abfrageaufbau. Echte Schlüsselbundzugriffe erst in T1. |

### Welle 2 – Ablauf, Ziele, Auslöser, Oberfläche

| ID | Paket | Besitzt | Lieferumfang |
|---|---|---|---|
| **B1** | Lauf-Pipeline | `Engine/Run/`, `Engine/Manifest/` + Tests | `RunExecuting` nach Konzept 7.3 für beide Modi: Vorprüfung → Sparse-Image anlegen → einhängen → kopieren entlang Zielbaum (root-Einträge über `PrivilegedFileReading`) → `manifest.json` + `README.txt` → aushängen → konvertieren → prüfen → je Ziel `.partial` + Prüfsumme + umbenennen → Aufbewahrung → aufräumen. Fortlaufender Modus: Sparsebundle am Ziel einhängen, Unterschiede abgleichen, optional periodisches Voll-DMG. Direktbau auf schnellem lokalem Ziel. Fortschritt mit Phasen und Restzeit. **Abbruch und Fehler hinterlassen nachweislich nichts** (Aufräum-Kette, getestet mit Fakes). Eine Warteschlange je Sammlung (Actor). Schreibt `RunRecord`. |
| **B2** | Ziele | `MacselectDestinations/` + Tests | `DestinationResolving` für lokalen Ordner, Wechsellaufwerk (DiskArbitration: UUID → Mount, Auswerfen) und Netzwerkfreigabe (NetFS für `smb://` und `nfs://`, Zugangsdaten über `SecretStoring`, selbst eingehängte Freigaben werden wieder ausgehängt). `NetworkDiscovering` (`NWBrowser`, `_smb._tcp`), `ReachabilityObserving` (`NWPathMonitor` + Verbindungsprobe), `VolumeObserving` (DiskArbitration-Callbacks → `AsyncStream`). Stufe-1-Tests nur für reine Teile (URL-Aufbau, Zustandslogik). |
| **B3** | Auslöser | `Engine/Schedule/`, `MacselectTriggers/` + Tests | `ScheduleCalculating` (nächster Termin, verpasste Läufe, Zeitumstellung), `TriggerCoordinating` (Zeitplan, Volume-UUID, NAS erreichbar + „spätestens alle X Tage“, beim Anmelden; Entprellen; Übergabe an `RunExecuting`), `SystemEventObserving` (`NSWorkspace`-Aufwach-/Mount-Benachrichtigungen), `LoginItemManaging` (`SMAppService.mainApp`, Registrierung **nur** auf ausdrückliche Nutzeraktion). |
| **B4** | Editor: Quelle | `UI/Editor/Source/`, `EditorModel+Source.swift` | Mini-Finder links: Liste/Spalten, Pfadleiste, Vor/Zurück, Tabs, versteckte Dateien (`⌘⇧.`), „Gehe zu Ordner“ (`⌘⇧G`) mit Autovervollständigung, Orte/Favoriten, Markierungen ● für enthaltene Einträge, 🔒 für root, Quick Look (`quickLookPreview`), Filterleiste mit Live-Hervorhebung, „Filter als Regel übernehmen →“, Ziehen als `Transferable`. Strikt nur lesend. |
| **B5** | Editor: Ziel & Inspektor | `UI/Editor/Target/`, `UI/Inspector/`, `EditorModel+Target.swift` | DMG-Baum (`List`/`OutlineGroup`), eigene Ordner (`⌘⇧N`), Umbenennen direkt in der Zeile, Umsortieren per Drag & Drop, Herkunftszeilen, Regel-Ergebnis + Status, Konflikt-Hinweise, Fußzeile mit Summen, Ablegen von links (`dropDestination`), `⌘→`/`⌘←`, gegenseitige Hervorhebung, „Neu zuordnen…“, Regelvorschlag-Banner. Inspektor (`.inspector`) mit Regel-Satz-Editor und Ausschlussmustern. Undo/Redo über `TreeEditing`. |
| **B6** | Fensterrahmen | `UI/Frame/`, `UI/History/`, `UI/Run/` | Seitenleiste (Sammlungen mit Symbol/Farbe, Orte), Kopfzeilen-Chips Wohin/Wann/Verlauf mit Popovers (Ziel-Auswahl mit gefundenen NAS/Laufwerken, Zeitplan-Editor, Aufbewahrung, Passwortwahl je Sammlung), „Jetzt sichern“, Fortschrittsanzeige mit Phasen und Abbrechen, Verlaufsansicht, Symbolleiste, Tastaturkürzel und Menübefehle (`commands`), Teilung nebeneinander/untereinander. |
| **B7** | Assistent & Nebenfenster | `UI/Onboarding/`, `UI/Settings/`, `UI/MenuBar/`, `UI/Restore/` | Einrichtungsassistent (4 Schritte inkl. Vorschlagskarten und Passwort mit Stärkeanzeige/Generator), Einstellungen (Standardpasswort, Mitteilungen, Anmeldeobjekt, root-Helfer-Status, FDA-Hinweis mit Direktlink), Menüleisten-Inhalt (Status je Sammlung, Starten, „Alle jetzt sichern“), Wiederherstellen (DMG öffnen → Manifest → Suche → „Im Finder zeigen“/„Wiederherstellen“). |

Alle UI-Pakete (B4–B7) liefern zu jeder View ein `#Preview` mit `ServiceContainer.preview`, VoiceOver-Beschriftungen, volle Tastaturbedienung und Texte im String Catalog. Sie implementieren keine Fachlogik, sondern rufen Fassaden auf.

**Gate G2:** alle 13 Pakete zusammengeführt, `scripts/check.sh` grün, `docs/arbeitsstand.md` aktualisiert.

## 6. Welle 3 – Integration & Skripte

Die vier Pakete besitzen getrennte Ordner und laufen parallel.

| ID | Paket | Besitzt | Lieferumfang |
|---|---|---|---|
| **C1** | Composition Root | `App/` (außer `App/Intents/`) | Verdrahtung aller echten Adapter im `ServiceContainer`, Lebenszyklus (Fenster schließen → Menüleiste bleibt, Aktivierungsrichtlinie umschalten), `Notifying` über UserNotifications, FDA-Erkennung + Direktlink, zentrale Fehlerdarstellung, `Logger` je Subsystem, Auswertung von `MACSELECT_HOME` und Test-Präfix für den Schlüsselbund. |
| **C2** | CLI, Kurzbefehle, Dienste | `CLI/`, `App/Intents/`, `UI/Services/` | `macselect run|list|preview <Sammlung>` (eigene Argumentauswertung, Exit-Codes, `--json`), App Intents „Sammlung sichern“ + `AppEntity` für Sammlungen, Dienste-Menü-Provider „Zu macselect hinzufügen“, Ablegen von Dateien auf das Menüleisten-Symbol. |
| **C3** | root-Helfer | `Helper/`, Client in `MacselectHelperProtocol/Client/` | XPC-Listener mit Code-Signing-Requirement-Prüfung des Aufrufers, Prüfung der root-eigenen `allowlist.json`, Kopieren **nur** in ein von macselect eingehängtes Image (Prüfung über Image-Info), keine Shell, keine sonstigen Befehle. launchd-plist im Bundle. Beide Installationswege: `SMAppService.daemon` und `scripts/helper-install.sh`/`helper-uninstall.sh`. Client-Adapter `PrivilegedFileReading`. |
| **C4** | Build-, Installations- & Testumgebungs-Skripte | `scripts/` (außer `check.sh`, `clean.sh`) | `build.sh` (Release, Signatur mit lokalem Zertifikat, bricht ab, wenn es fehlt), `create-signing-cert.sh`, `install.sh`, `uninstall.sh` (entfernt App, Anmeldeobjekt, Helfer, optional Schlüsselbund-Einträge und Daten nach Rückfrage, TCC-Reset), `test-env/snapshot.sh`, `test-env/run-system-tests.sh`, `test-env/cleanup.sh`, `test-env/verify-clean.sh` (siehe Abschnitt 9). Alle Skripte sind idempotent und unterstützen `--dry-run`. **Ausgeführt wird davon in Welle 3 nichts, außer `--dry-run`.** |

**Gate G3:** `scripts/check.sh` grün, Code-Review des Gesamtstands (`/code-review`), Abgleich mit dem Konzept (jede Funktion aus Konzept-Phase 1–5 ist einem Paket zugeordnet und umgesetzt), `docs/arbeitsstand.md` vollständig. **Die App wurde bis hier nie gestartet.** Danach entscheidest du, ob Phase T beginnt.

## 7. Besitz von Dateien (Konfliktfreiheit)

- Jedes Paket schreibt **nur** in die Pfade der Spalte „Besitzt“ und in seine eigenen Testordner.
- Dateien, die mehrere brauchen, sind eingefroren und gehören dem Koordinator: `Package.swift`, `project.pbxproj`, `Model/`, `Ports/`, `HelperProtocol/` (ohne `Client/`), `Shell/`, `DesignSystem/`, `Localizable.xcstrings` (in UI-Modul: neue Schlüssel entstehen automatisch beim Build aus `String(localized:)`/`Text`. Übersetzungen pflegt der Koordinator nach dem Zusammenführen).
- `docs/arbeitsstand.md` pflegt nur der Koordinator. Jedes Paket liefert seinen Statustext in der Abschlussmeldung.

## 8. Arbeitsweise mit Subagenten

**Koordinator** (Hauptsitzung): führt Welle 0 aus, startet die Pakete, führt zusammen, führt nach jedem Zusammenführen `scripts/check.sh` aus und pflegt `arbeitsstand.md` und `entscheidungen.md`.

**Ablauf je Paket**
1. Subagent startet mit eigener Git-Worktree (Branch `ap/<ID>`, z. B. `ap/A1`) auf dem aktuellen `main`.
2. Er liest `CLAUDE.md`, diesen Plan (seine Zeile), `docs/architektur.md` und die Ports, die er braucht.
3. Er implementiert, schreibt Stufe-1-Tests und führt `scripts/check.sh` in seiner Worktree aus.
4. Er committet auf seinen Branch und meldet: Ergebnis, offene Punkte, Statustext.
5. Der Koordinator führt zusammen (Fast-forward bzw. Merge), führt `check.sh` auf `main` aus und entfernt die Worktree.

**Brief-Vorlage für einen Subagenten**
```
Arbeitspaket <ID> – <Name> aus docs/umsetzungsplan.md.
Lies zuerst CLAUDE.md, docs/umsetzungsplan.md (Abschnitt <ID>) und docs/architektur.md.
Du schreibst ausschließlich in: <Pfade>.
Du implementierst: <Ports/Fassaden>. Du nutzt: <Ports> (nur über Protokolle, Fakes aus MacselectTestSupport).
Fertig, wenn: Definition of Done aus CLAUDE.md erfüllt, scripts/check.sh grün.
Verboten: App starten, Systembefehle aus der Sperrliste in CLAUDE.md, Dateien außerhalb deiner Pfade ändern,
eingefrorene Verträge ändern. Brauchst du eine Vertragsänderung: anhalten und melden.
```

**Vertragsänderung** (wenn ein Paket feststellt, dass ein Port oder Modelltyp nicht reicht):
1. Paket hält an und meldet die benötigte Änderung mit Begründung.
2. Der Koordinator entscheidet, trägt sie in `entscheidungen.md` ein, ändert den Vertrag auf `main` und passt die Fakes an.
3. Laufende Pakete übernehmen den neuen `main` (Rebase). Nur additive Änderungen (neue Felder mit Standardwert, neue Methoden mit Standardimplementierung) sind ohne Rückfrage erlaubt. Brechende Änderungen brauchen deine Zustimmung.

**Reihenfolge des Zusammenführens** in Welle 1/2: zuerst Pakete ohne UI (A1–A6, B1–B3), dann UI (B4–B7), weil UI-Pakete in Previews von reiner Logik profitieren. Innerhalb dieser Gruppen in Abschlussreihenfolge.

## 9. Teststufen

| Stufe | Was | Wann erlaubt | Berührt das System? |
|---|---|---|---|
| **0 – Bauen** | `swift build`, `xcodebuild build` mit `-derivedDataPath .build/xcode` und `CODE_SIGNING_ALLOWED=NO` | immer | nein (nur `.build/` im Projekt) |
| **1 – Isolierte Tests** | `swift test` mit Fakes; Dateizugriffe nur in `TestDirectory` unter `$TMPDIR`, im Teardown gelöscht | immer (Teil von `check.sh`) | nein |
| **2 – System-Integration** | echte `hdiutil`-Images, echter Schlüsselbund (Test-Präfix), echtes Kopieren mit Metadaten, Sparsebundle | **nur Phase T**, nach Freigabe | ja, mit Ledger und Aufräumen |
| **3 – App & Hardware** | App im Testmodus starten, USB-Stick, NAS (SMB/NFS), Anmeldeobjekt, root-Helfer, Festplattenvollzugriff | **nur Phase T**, nach Freigabe, Schritt für Schritt | ja, mit Ledger und Aufräumen |

Stufe-2-Tests stehen im Code mit `@Test(.tags(.system), .enabled(if: SystemTests.isEnabled))`. `SystemTests.isEnabled` ist nur wahr, wenn `MACSELECT_SYSTEM_TESTS=1` **und** `MACSELECT_TEST_LEDGER` gesetzt sind. Das tut ausschließlich `scripts/test-env/run-system-tests.sh`. `check.sh` setzt beides nie.

**Ledger-Prinzip:** Jeder Test, der etwas im System anlegt (Image, eingehängtes Volume, Schlüsselbund-Eintrag, Mount, Anmeldeobjekt, Datei außerhalb des Testordners), trägt es **vor** dem Anlegen in die Ledger-Datei ein (JSON Lines: Art, Kennung, Pfad). `cleanup.sh` arbeitet die Ledger rückwärts ab, unabhängig davon, ob der Test erfolgreich war, abgebrochen ist oder abgestürzt ist.

**Nachweis „sauber“:** `snapshot.sh` erfasst vor jedem Testschritt den Ausgangszustand, `verify-clean.sh` vergleicht danach:

| Prüfpunkt | Prüfung |
|---|---|
| Eingehängte Images | `hdiutil info`: keine Images aus Testordnern, keine Volumes `macselect-test*` |
| Netzwerk-Mounts | `mount`: keine Test-Freigaben |
| Temporäre Dateien | kein `$TMPDIR/macselect-test-*` |
| Schlüsselbund | keine Einträge mit Service-Präfix `local.macselect.test.` (laut Ledger einzeln geprüft) |
| launchd / Anmeldeobjekte | `launchctl print gui/<uid>` ohne `local.macselect.*.dev`; `SMAppService`-Status „nicht registriert“; kein `/Library/LaunchDaemons/local.macselect.helper.dev.plist` |
| App-Spuren der Dev-ID | keine `~/Library/Preferences/local.macselect.app.dev.plist`, `Saved Application State`, `Caches`, `HTTPStorages`, `WebKit` für die Dev-ID; kein `~/Library/Application Support/macselect-dev/` |
| Launch Services | Dev-App per `lsregister -u` abgemeldet |
| Datenschutzrechte | `tccutil reset All local.macselect.app.dev` ausgeführt |
| Xcode | kein `~/Library/Developer/Xcode/DerivedData/macselect-*` (alles liegt in `.build/`) |
| Echte Daten | `~/Library/Application Support/macselect/` und echte Schlüsselbund-Einträge unverändert (Prüfsumme bzw. Existenzvergleich) |

Bekannter, nicht per Skript entfernbarer Rest: ein Eintrag der Dev-App unter *Systemeinstellungen → Mitteilungen*, falls in T2/T3 echte Mitteilungen getestet werden. Das wird vorher angekündigt und im Testprotokoll vermerkt.

## 10. Phase T – Testen (nur nach deiner Freigabe)

Jeder Schritt: Freigabe holen → `snapshot.sh` → Test → `cleanup.sh` → `verify-clean.sh` → Ergebnis in `docs/testprotokoll.md`. Schlägt das Aufräumen fehl, wird **sofort angehalten** und gemeldet, nicht weitergetestet.

| Schritt | Inhalt | Braucht von dir |
|---|---|---|
| **T1** System-Integration (Stufe 2, automatisiert) | `run-system-tests.sh`: Images anlegen/einhängen/konvertieren/prüfen/Passwort ändern, Sparsebundle-Abgleich, Kopieren mit Metadaten + Prüfsummen, Schlüsselbund mit Test-Präfix, kompletter Lauf in ein lokales Testziel, Abbruch mitten im Lauf → nichts bleibt zurück | Freigabe |
| **T2** App im Testmodus | Dev-Build mit `MACSELECT_HOME=$TMPDIR/macselect-test-<UUID>` starten. Durchgang der Usability-Ziele aus Konzept 6.3: Assistent, erste Sammlung < 1 Minute, Editor, Regeln, Vorschau, Lauf, Verlauf, Wiederherstellen, Menüleiste. Fehler werden notiert, nach dem Aufräumen behoben, dann wird erneut getestet. | Freigabe, ggf. Mitschauen |
| **T3** Hardware, Netz, Rechte | einzeln und nacheinander: USB-Stick (dein Teststick, Unterordner `macselect-test/`), NAS SMB und NFS (Testordner auf der Synology), Auslöser beim Einstecken/Erreichbarkeit, Anmeldeobjekt an/aus, Festplattenvollzugriff, root-Helfer über `SMAppService.daemon` und über das Skript (Entscheidung, welcher Weg Standard wird, → `entscheidungen.md`) | Teststick, NAS-Testfreigabe, Admin-Passwort (gibst du selbst ein), FDA-Freigabe (erteilst du selbst) |

## 11. Phase I – Installation (nur auf ausdrücklichen Wunsch)

Erst wenn T1–T3 bestanden sind und du es willst:
1. `create-signing-cert.sh`: lokales Zertifikat „macselect Local Signing“ anlegen (bewusst dauerhaft).
2. `build.sh`: Release bauen und signieren.
3. `install.sh`: nach `/Applications`, optional Anmeldeobjekt und root-Helfer.
4. Festplattenvollzugriff erteilst du selbst in den Systemeinstellungen.

`uninstall.sh` entfernt alles wieder. Die Liste dessen, was es entfernt, steht in `README.md`.

## 12. Definition of Done (für jedes Paket)

- [ ] Nur eigene Pfade geändert. Keine eingefrorene Datei geändert, außer über das Verfahren in Abschnitt 8.
- [ ] `scripts/check.sh` grün: Formatierung, Bauen ohne Warnungen, Stufe-1-Tests.
- [ ] Jede öffentliche Schnittstelle mit `///`-Doku. Fachlogik mit Stufe-1-Tests (Normalfall, Randfälle, Fehlerfälle).
- [ ] Kein `print`, kein `try!`, kein erzwungenes Entpacken außerhalb von Tests, kein `@unchecked Sendable` ohne begründenden Kommentar.
- [ ] Keine Passwörter in Logs, Fehlermeldungen, Argumentlisten oder Dateien.
- [ ] UI: `#Preview` vorhanden, Texte lokalisierbar, VoiceOver-Beschriftungen, per Tastatur bedienbar, Hell/Dunkel geprüft in der Vorschau.
- [ ] Systemaufrufe nur in Adapter-Modulen. Ihre echten Tests sind als Stufe 2 markiert und deaktiviert.
- [ ] Kein Systembefehl aus der Sperrliste in `CLAUDE.md` ausgeführt.
- [ ] Ressourcenregeln aus `CLAUDE.md` 3a eingehalten: kein Polling, Timer mit Toleranz, passende Priorität, Dateien gestreamt, Listen lazy, Fortschritt gedrosselt.
- [ ] Mac-Standards aus `CLAUDE.md` 3b eingehalten (HIG, Barrierefreiheit, `FormatStyle`, atomare Schreibvorgänge, Swift API Design Guidelines).
- [ ] Commit auf `ap/<ID>` mit aussagekräftiger deutscher Nachricht, ohne Claude-Attribution. Kein Push. Statustext an den Koordinator.

## 13. Zuordnung Konzept → Paket (Vollständigkeitsprüfung)

| Konzept | Paket(e) |
|---|---|
| 4.1 Sammlungen, Speichern unter/Export/Import | W0.4, A3, B6 |
| 4.2 Hinzufügen (Drag & Drop, Dienste, Menüleiste, Vorlagen) | B4, B5, C2, B7 |
| 4.3 Eintragstypen, Regeln | W0.4, A1, B5 |
| 4.4 Vorschau, Frische-Warnungen | A1, B5 |
| 4.5 DMG-Aktion, Dateiname, Aufbewahrung, Struktur, Metadaten | A2, A4, A5, B1 |
| 4.6 Auslöser | B2, B3 |
| 4.7 Protokoll, Mitteilungen, Menüleisten-Status | A3, B6, B7, C1 |
| 6.0 Zwei-Fenster-Editor | W0.7, B4, B5 |
| 6.1–6.2 Gestaltung, ForkLift-Anmutung | W0.7, B4–B7 |
| 6.3 Assistent, Regelvorschlag, Fortschritt | B7, A1, B5, B6 |
| 6.4 Menüleiste | B7, C2 |
| 7.1.1 Betrieb ohne Apple-Signatur | W0.3, C4, Phase I |
| 7.3 Ablauf eines Laufs | B1 |
| 7.4 Bookmarks | A5, B5 |
| 7.5 Ziele | B2 |
| 7.7 Sicherheit | W0.5 (`SecretData`), A4, A6, B1, C3 |
| 12.1 lokale Installation | W0.5 (`AppPaths`), A3 |
| 12.2 große Sammlungen, Sparsebundle | B1, A2, A4 |
| 12.3 Passwortmodell | W0.4, A6, B6, B7 |
| 12.4 SMB/NFS | B2, B6 |
| 12.5 root-Dateien | A1, C3, B7 |
| Wiederherstellen | B7 |
| CLI, Kurzbefehle | C2 |
