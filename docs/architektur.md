# macselect – Architektur

Stand: Gate G0, 01.12.2026. Dieses Dokument fasst die Verträge zusammen, die nach Welle 0 eingefroren sind. Maßgeblich ist der Code. Änderungen laufen über das Verfahren in `docs/umsetzungsplan.md` §8 und werden in `docs/entscheidungen.md` festgehalten.

## 1. Module und Abhängigkeiten

```
MacselectModel ◀── MacselectPorts ◀── MacselectEngine
                        ▲   ▲               ▲
       Adapter ─────────┘   │               │
  (Store, DiskImage,        │          MacselectUI ◀── App (Composition Root)
   FileSystem, Keychain,    │               ▲
   Destinations, Triggers)  └── MacselectTestSupport (Tests und #Preview)

MacselectHelperProtocol ──▶ Model, Ports        (App-Client und Helfer)
```

| Modul | Inhalt | Darf importieren |
|---|---|---|
| `MacselectModel` | Reine Werttypen: Sammlung, Baum, Regeln, Aktion, Ziele, Auslöser, Auflösung, Lauf, Verlauf, Manifest, Fehler. Keine Seiteneffekte. | Foundation |
| `MacselectPorts` | Protokolle für jeden Seiteneffekt und die Fassaden der Kernlogik, dazu `AppPaths` und `SecretData`. | Model |
| `MacselectEngine` | Kernlogik: Resolver, Zielbaum, Namen, Lauf-Pipeline, Zeitplan. `SystemWallClock`. | Model, Ports |
| Adapter (`MacselectStore`, `MacselectDiskImage`, `MacselectFileSystem`, `MacselectKeychain`, `MacselectDestinations`, `MacselectTriggers`) | Echte Implementierungen der Ports. Kennen keine anderen Adapter. | Model, Ports, Apple-SDKs |
| `MacselectHelperProtocol` | XPC-Vertrag zum root-Helfer, Konstanten, Allowlist, später der Client (`Client/`). | Model, Ports |
| `MacselectTestSupport` | Fakes für alle Ports, Stubs der Fassaden, manuelle Uhr, Testordner, Beispiel-Sammlungen. Importiert kein `Testing`. | Model, Ports |
| `MacselectUI` | SwiftUI-Oberfläche. Standard-Isolation `MainActor`. | Model, Ports, TestSupport (nur für Vorschau, E6) |
| App, CLI, Helper (Xcode-Targets) | Composition Root: verdrahten die echten Adapter. | alles |

Paketprodukte: `MacselectKit` (alles, für die App), `MacselectCore` (ohne UI und Testhilfen, für CLI und Helfer, E15), `MacselectTestSupport`.

## 2. Ports und Fassaden

Alle Ports sind `Sendable`. Methoden mit Seiteneffekt werfen `MacselectError` (`throws(MacselectError)`). Fakes liegen in `MacselectTestSupport`.

### Ports (Seiteneffekte)

| Port | Datei in `MacselectPorts/` | Echte Umsetzung | Fake |
|---|---|---|---|
| `FileSystemReading`, `FileWriting`, `FileCopying` | `FileSystem/` | A5 | `InMemoryFileSystem` |
| `BookmarkResolving` | `FileSystem/BookmarkResolving.swift` | A5 | `FakeBookmarkResolver` |
| `VolumeInfoProviding` | `FileSystem/VolumeInfoProviding.swift` | A5 | `FakeVolumeInfoProvider` |
| `PermissionChecking` | `FileSystem/PermissionChecking.swift` | A5 | `FakePermissionChecker` |
| `ProcessRunning` | `Process/ProcessRunning.swift` | A4 | `RecordingProcessRunner` |
| `DiskImageServicing` | `Process/DiskImageServicing.swift` | A4 | `FakeDiskImageService` |
| `SecretStoring`, `PasswordAssisting` | `Secrets/SecretStoring.swift` | A6 | `InMemorySecretStore`, `FakePasswordAssistant` |
| `CollectionStoring`, `SettingsStoring`, `HistoryStoring` | `Storage/CollectionStoring.swift` | A3 | `InMemoryCollectionStore`, `InMemorySettingsStore`, `InMemoryHistoryStore` |
| `DestinationResolving`, `DestinationSession` | `Destinations/DestinationResolving.swift` | B2 | `FakeDestinationResolver` |
| `NetworkDiscovering`, `ReachabilityObserving`, `VolumeObserving` | `Destinations/NetworkObserving.swift` | B2 | `FakeNetworkDiscovery`, `FakeReachability`, `FakeVolumeObserver` |
| `WallClock` | `System/WallClock.swift` | `SystemWallClock` (Engine) | `ManualClock` |
| `SystemEventObserving` | `System/SystemEventObserving.swift` | B3 | `FakeSystemEvents` |
| `Notifying` | `System/Notifying.swift` | C1 | `RecordingNotifier` |
| `LoginItemManaging` | `System/LoginItemManaging.swift` | B3 | `FakeLoginItemManager` |
| `PrivilegedFileReading` | `System/PrivilegedFileReading.swift` | C3 (Client) | `FakePrivilegedFileReader` |

### Fassaden (Kernlogik)

| Fassade | Datei in `MacselectPorts/Facades/` | Umsetzung | Stub |
|---|---|---|---|
| `CollectionResolving`, `RuleSuggesting` | `CollectionResolving.swift` | A1 | `StubCollectionResolver`, `StubRuleSuggester` |
| `TreeEditing` | `TreeEditing.swift` | A2 | `StubTreeEditor` |
| `FileNameRendering`, `RetentionPlanning`, `TargetConstraintChecking` | `Naming.swift` | A2 | `StubFileNameRenderer`, `StubRetentionPlanner`, `StubConstraintChecker` |
| `RunExecuting` | `RunExecuting.swift` | B1 | `StubRunExecutor` |
| `ScheduleCalculating`, `TriggerCoordinating` | `Scheduling.swift` | B3 | `StubScheduleCalculator`, `RecordingTriggerCoordinator` |

### Querschnitt

- `AppPaths` (`Environment/AppPaths.swift`): einzige Quelle für Pfade. `MACSELECT_HOME` überschreibt den Wurzelordner, Dev-Builds nutzen `macselect-dev`.
- `SecretData` (`Secrets/SecretData.swift`): Passwörter, nie als `String` gespeichert, nie geloggt, `description` ist `<secret>`. An `hdiutil` nur über stdin (`ProcessRequest.standardInput`).
- `MacselectError` (`MacselectModel/Errors/`): eine Fehlerart für alle Modulgrenzen, mit Meldung, Handlungshinweis und technischem Detail. Texte im String-Katalog des Modells (Deutsch, Englisch).

## 3. Helfer-Vertrag

- `HelperXPCProtocol` (`@objc`, `async`): `version()` und `copyAllowlisted(sourcePaths:targetPaths:intoMountedImage:)`; Ergebnis als JSON-`Data` (`HelperCopyResult`), E9.
- `HelperConstants`: Mach-Service `local.macselect.helper` bzw. `.dev`, Allowlist unter `/Library/Application Support/macselect(-dev)/allowlist.json`, launchd-plist `local.macselect.helper(.dev).plist`.
- `HelperAllowlist`: nur exakt freigegebene Pfade, keine `..`-Bestandteile.

## 4. UI-Gerüst

- `ServiceContainer` (`Shell/`): alle Ports und Fassaden als Existentials, in der Umgebung unter `\.services`. Standardwert ist der Vorschau-Container (E12).
- `AppModel`: Sammlungen, Auswahl, `RunState` je Sammlung, Einstellungen, angezeigter Fehler, `load()`.
- `EditorModel`: gespeicherter Zustand des Zwei-Fenster-Editors (E11). Verhalten in `EditorModel+Source.swift` (B4) und `EditorModel+Target.swift` (B5).
- `MainWindow`, `EditorSplitView`, `MacselectScenes` (Hauptfenster, Wiederherstellen, Verlauf, Einstellungen, Menüleiste), `WindowID`.
- Andockpunkte, die die Pakete B4–B7 ersetzen (E10): `SidebarView`, `HeaderBar`, `MacselectCommands`, `RunProgressView(runState:)` (B6); `SourceBrowserView` (B4); `TargetTreeView`, `InspectorView` (B5); `HistoryView` (B6); `OnboardingView`, `SettingsView`, `MenuBarContent`, `MenuBarLabel`, `RestoreView` (B7).
- `DesignSystem/`: `Spacing`, `StatusLevel` (Symbol, Farbe und Text), Zuordnungen für `EntryStatus` und `RunOutcome`, `CollectionColor.color`, `CollectionIcon`, `StatusBadge`, `Chip`, `OriginLine`.

## 5. Xcode-Projekt

- Targets `macselect` (App), `macselect-cli` (Produkt `macselect`), `macselect-helper`; geteilte Schemata gleichen Namens.
- Debug: Bundle-IDs `local.macselect.app.dev`, `local.macselect.cli.dev`, `local.macselect.helper.dev`, Anzeigename „macselect Dev“, Signatur „-“. Release: ohne `.dev`, Identität „macselect Local Signing“.
- Bundle-Aufbau: `Contents/Helpers/macselect`, `Contents/Library/LaunchDaemons/macselect-helper` und die passende launchd-plist (Skript-Phase, E14).
- `Config/App-Info.plist`: Dokumenttyp und UTType `local.macselect.collection` (`.macselect`), Dienste-Eintrag „Zu macselect hinzufügen“, Bonjour-Dienste für SMB/NFS. Zweck-Texte in den Build-Einstellungen (Deutsch) und `App/InfoPlist.xcstrings` (Englisch).
- Offener Punkt: Ressourcen-Bundle des Modells für CLI und Helfer (E16).

## 6. Besitz und Einfrieren

Besitz der Pfade je Paket: `docs/umsetzungsplan.md` §5 und §7. Ab Gate G0 ändert nur der Koordinator:

- `Packages/MacselectKit/Package.swift`, `macselect.xcodeproj/`, `Config/`
- `MacselectModel/`, `MacselectPorts/`, `MacselectHelperProtocol/` (außer `Client/`)
- `MacselectUI/Shell/`, `MacselectUI/DesignSystem/`
- alle `Localizable.xcstrings` (neue Schlüssel melden die Pakete mit, E13)
- `docs/arbeitsstand.md`

Die Platzhalter-Dateien der Andockpunkte gehören dem jeweiligen Paket.

## 7. Konventionen

- Swift 6, Warnungen als Fehler, `swift format` mit `.swift-format`. Eine Haupttyp-Definition pro Datei, Dateien unter ~400 Zeilen.
- Nebenläufigkeit über `async`/`await` und `actor`, in Fakes `Synchronization.Mutex`. Keine Completion-Handler, kein Combine.
- Tests mit Swift Testing, eine Testsuite je Modul in `Tests/<Modul>Tests/`. Dateizugriffe nur über `TestDirectory.with` (`$TMPDIR/macselect-test-<UUID>`, wird gelöscht). Systemtests (Stufe 2) nur mit `MACSELECT_SYSTEM_TESTS=1` und Ledger, also erst in Phase T.
- UI-Texte über `Text(_:bundle: .module)` bzw. `LocalizedStringResource(_:bundle: .macselectUI)`, Deutsch als Schlüssel.
- Logging mit `os.Logger`, Subsystem `local.macselect`, Kategorie je Modul. Pfade `privacy: .private`.
- Bauen: `swift build/test --scratch-path .build/swiftpm`, `xcodebuild … -derivedDataPath .build/xcode CODE_SIGNING_ALLOWED=NO`. Prüfen: `scripts/check.sh`.
