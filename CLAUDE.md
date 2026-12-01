# macselect – Projektregeln

Diese Regeln gelten für jede Sitzung und jeden Subagenten in diesem Projekt. Bei Widerspruch gilt: diese Datei > `docs/umsetzungsplan.md` > `docs/concept.md`.

## 1. Quellen der Wahrheit

- **Was** gebaut wird: `docs/concept.md`
- **In welcher Reihenfolge, von wem, mit welchen Dateien**: `docs/umsetzungsplan.md`
- **Schnittstellen und Module**: `docs/architektur.md` (entsteht in Welle 0)
- **Entscheidungen und Vertragsänderungen**: `docs/entscheidungen.md`
- **Status je Arbeitspaket**: `docs/arbeitsstand.md`
- **Testergebnisse**: `docs/testprotokoll.md`

Nichts wird gebaut, was nicht im Umsetzungsplan einem Arbeitspaket zugeordnet ist. Fehlt etwas, wird zuerst der Plan ergänzt.

## 2. Sprache

- Kommunikation, Dokumentation und Commit-Beschreibungen: **Deutsch**.
- Code, Bezeichner, Kommentare im Code: Englisch.
- UI-Texte: Deutsch als Ausgangssprache im String Catalog (`Localizable.xcstrings`), Englisch als zweite Sprache.

## 3. Technische Standards

Plattform: aktuelles Xcode (27.x) mit der zugehörigen Swift-Toolchain (6.4), Deployment-Target macOS 27, Apple Silicon.

- **Swift 6-Sprachmodus** mit vollständiger Concurrency-Prüfung. Warnungen gelten als Fehler.
- **Nebenläufigkeit:** `async`/`await`, strukturierte Nebenläufigkeit, `actor` für veränderlichen geteilten Zustand. `MacselectUI` und `App` laufen mit `MainActor` als Standard-Isolation. Kein Combine, keine Completion-Handler in neuen APIs, kein `DispatchQueue` außer zur Anbindung alter C-APIs (DiskArbitration, NetFS).
- **SwiftUI nach aktuellem Stand:**
  - Zustand: `@Observable`, `@State`, `@Bindable`, `@Environment` statt `ObservableObject`/`@Published`/`@StateObject`.
  - Bausteine: `NavigationSplitView`, `List`/`OutlineGroup`/`Table`, `.inspector`, `MenuBarExtra`, `Settings`-Szene, `commands`, `Transferable` mit `.draggable`/`.dropDestination`, `#Preview`.
  - Systemlook: Standard-Controls und Materialien, damit der aktuelle Systemlook (Liquid Glass) automatisch greift; eigene Glaseffekte nur sparsam.
  - AppKit nur, wo SwiftUI nichts bietet (z. B. Dienste-Menü), gekapselt in einer eigenen Datei.
- **Tests:** Swift Testing (`import Testing`, `@Test`, `#expect`, Tags, Traits). Kein XCTest für neue Tests.
- **Fehler:** typisierte Fehler (`throws(MacselectError)`) an Modulgrenzen, Meldungen in Alltagssprache mit Handlungshinweis.
- **Logging:** `os.Logger` mit Subsystem `local.macselect` und Kategorie je Modul. Kein `print`. Geheimnisse nie loggen (`privacy: .private` als Standard für Pfade).
- **Verboten im Produktivcode:** `try!`, erzwungenes Entpacken, `fatalError` außer für echte Programmierfehler, `@unchecked Sendable` ohne Begründungskommentar, `UserDefaults`/`@AppStorage` für Fachdaten.
- **Keine Fremdabhängigkeiten.** Nur Apple-SDKs und die Xcode-Toolchain. Keine Homebrew-, npm- oder sonstigen Installationen.
- **Formatierung:** `swift format` (aus der Toolchain) mit der Projektkonfiguration `.swift-format`.

## 3a. Ressourcenschonend programmieren

macselect läuft dauerhaft in der Menüleiste. Im Leerlauf soll es praktisch **0 % CPU, keine Aufwachvorgänge und wenig Speicher** brauchen. Akku und Lüfter dürfen es nicht merken.

**Ereignisse statt Abfragen**
- Kein Polling. Auf Ereignisse reagieren: DiskArbitration/`NSWorkspace` für Volumes, `NWPathMonitor` für das Netz, `NSWorkspace.didWakeNotification` für das Aufwachen, `DispatchSource`/FSEvents nur, wo wirklich Dateiänderungen beobachtet werden müssen (und nur solange das Fenster sichtbar ist).
- Zeitpläne: genau **ein** Timer auf den nächsten fälligen Termin, nicht ein Timer je Sammlung und kein Sekundentakt. Timer immer mit Toleranz (mindestens 10 % bzw. ≥ 1 s) und beim Wegfall sofort beenden. Für aufschiebbare Hintergrundarbeit `NSBackgroundActivityScheduler`.
- Kein dauerhaftes Beobachten im Hintergrund, solange keine Sammlung einen entsprechenden Auslöser hat (z. B. Erreichbarkeits-Beobachtung nur, wenn ein NAS-Auslöser existiert).

**Priorität und Energie**
- Arbeit mit passender Priorität: UI `userInitiated`, geplante Läufe und Prüfsummen `utility`, Aufräumen/Aufbewahrung `background` (`Task(priority:)`, `ProcessInfo.performActivity`).
- Während eines Laufs `ProcessInfo.beginActivity` mit passenden Optionen (verhindert Ruhezustand nur, solange nötig), danach sofort beenden. App Nap im Leerlauf nicht verhindern.
- Externe Prozesse (`hdiutil`) mit niedriger Priorität starten, wenn der Lauf nicht vom Nutzer ausgelöst wurde.

**Speicher und Datei-I/O**
- Dateien **streamen**, nie ganz in den Speicher laden. Das gilt für SHA-256, Kopieren und Manifest. Feste Puffergrößen (z. B. 1–4 MB).
- Verzeichnisse mit `FileManager.enumerator(at:includingPropertiesForKeys:options:)` und **vorab angeforderten** Ressourcenschlüsseln durchlaufen, statt pro Datei Attribute einzeln nachzufragen. Nur die Schlüssel anfordern, die gebraucht werden.
- Ergebnisse von Auflösungen (Resolver) cachen und nur bei Änderung neu berechnen. Die Vorschau im Fenster wird entprellt (z. B. 300 ms) und abgebrochen, wenn sich die Eingabe ändert (`Task`-Abbruch prüfen).
- Große Listen lazy darstellen (`List`/`LazyVStack`), keine vollständigen Dateibäume im Speicher halten. Der Quell-Browser lädt nur den sichtbaren Ordner.
- Keine Bilder, Vorschaubilder oder Quick-Look-Daten vorab laden. Symbole über SF Symbols.
- Kopieren über `copyfile(3)` (nutzt APFS-Klone, wo möglich), nicht byteweise in eigenem Code.

**SwiftUI-Effizienz**
- `@Observable` so schneiden, dass Views nur lesen, was sie brauchen. Bei Listen eigene Zeilen-Modelle, damit eine Änderung nicht alle Zeilen neu berechnet.
- Keine teuren Berechnungen in `body`. Keine `Environment`-Schreibvorgänge in häufig durchlaufenen Pfaden.
- Stabile Identitäten (`id`) in `ForEach`/`List`, keine Indizes als ID.
- Animationen nur dort, wo das Konzept sie vorsieht. Fortschrittsanzeigen höchstens ~10 Aktualisierungen pro Sekunde (Fortschritt im Kern drosseln, nicht in der View).

**Messen statt vermuten**
- Phase T enthält eine Messung mit Instruments (Time Profiler, SwiftUI, Allocations, Energy Log) bzw. Aktivitätsanzeige → Energie. Zielwerte: Leerlauf 0 % CPU und keine regelmäßigen Aufwachvorgänge; Speicher im Leerlauf mit geschlossenem Fenster < 50 MB; Lauf mit 20 GB ohne wachsenden Speicherverbrauch.

## 3b. Standards für Mac-Apps

- **Apple Human Interface Guidelines (macOS)**: Menüleiste mit allen Befehlen und Kürzeln, Standardkürzel nicht umbelegen (⌘, Einstellungen, ⌘W, ⌘Z/⇧⌘Z, ⌘F, ⌘?), Rückgängig für jede Bearbeitung, Kontextmenüs, Drag & Drop, Fensterzustand wiederherstellen, Hell/Dunkel, Systemakzentfarbe, keine eigenen Fenster-Chrome-Nachbauten.
- **Menüleisten-Extra** nach HIG: kleines Vorlagensymbol (Template-Image/SF Symbol), Status über das Symbol, keine dauernde Animation, ein Klick öffnet das Menü.
- **Barrierefreiheit**: VoiceOver-Beschriftungen und -Werte für alle Bedienelemente, volle Tastaturbedienung, Dynamic Type/Schriftgröße, Kontrast erhöhen und Bewegung reduzieren respektieren (`accessibilityReduceMotion`), Information nie nur über Farbe.
- **Lokalisierung**: alle Texte über String Catalog, Datums-, Zahlen- und Größenformate über `FormatStyle` (`.formatted()`, `ByteCountFormatStyle`), nie selbst zusammengesetzt.
- **Swift API Design Guidelines** (swift.org): klare Namen an der Aufrufstelle, keine Abkürzungen, Protokolle für Fähigkeiten mit `-ing`/`-able`, Wert-Typen bevorzugen, `final` für Klassen ohne Vererbung, Zugriffsebenen so eng wie möglich (`private` > `internal` > `public`).
- **Datensicherheit**: atomare Schreibvorgänge (`.atomic`), nie in das App-Bundle schreiben, temporäre Dateien über `FileManager.url(for: .itemReplacementDirectory, …)` bzw. `AppPaths`, Dateirechte für Konfiguration `0600`/`0700`.
- **Sicherheit des Prozesses**: Hardened Runtime ohne Ausnahmen-Entitlements, außer sie sind in `docs/entscheidungen.md` begründet. Externe Programme nur mit absolutem Pfad (`/usr/bin/hdiutil`) und Argumentliste, nie über eine Shell.
- **Lebenszyklus**: sauberes Beenden (laufende Läufe abbrechen oder abwarten, Images aushängen), Absturzsicherheit durch Aufräumen verwaister Temp-Images beim nächsten Start.
- **Code-Organisation**: eine Typ-Hauptdefinition pro Datei, Dateien unter ~400 Zeilen, Views klein und zusammensetzbar, Erweiterungen nach Protokoll gruppiert, `// MARK:` für Abschnitte.

## 4. Architekturregeln

- Modulgrenzen und Abhängigkeitsrichtung wie in `docs/umsetzungsplan.md` Abschnitt 3. Keine Zyklen, keine neuen Module nach Welle 0.
- **Jeder Seiteneffekt läuft über einen Port** (Protokoll in `MacselectPorts`). `MacselectEngine` und `MacselectUI` importieren keinen Adapter und rufen kein System-API direkt auf (kein `FileManager`, `Process`, `Security`, `NetFS`, `DiskArbitration`, `SMAppService`).
- Echte Adapter werden nur in `App/`, `CLI/` und `Helper/` verdrahtet (Composition Root).
- Alle Pfade kommen aus `AppPaths`. Kein Code baut `~/Library/...` selbst zusammen.
- Passwörter nur als `SecretData`, nur über stdin an `hdiutil`, nie als Argument, in Dateien oder Logs.

## 5. Arbeitsweise (Wellen, Subagenten, Dateibesitz)

- Reihenfolge strikt nach Umsetzungsplan: Welle 0 → (Welle 1 ∥ Welle 2) → Welle 3 → Phase T → Phase I. Eine Welle beginnt erst, wenn das Gate der vorigen erreicht ist.
- Jedes Arbeitspaket schreibt **nur in die ihm zugewiesenen Pfade**. Eingefrorene Dateien (`Package.swift`, `project.pbxproj`, `MacselectModel`, `MacselectPorts`, `MacselectHelperProtocol` ohne `Client/`, `UI/Shell`, `UI/DesignSystem`, `Localizable.xcstrings`, `docs/arbeitsstand.md`) ändert nur der Koordinator.
- Braucht ein Paket eine Vertragsänderung: **anhalten und melden**, nicht selbst ändern. Verfahren: Umsetzungsplan Abschnitt 8. Brechende Änderungen brauchen die Zustimmung des Nutzers.
- Subagenten arbeiten in eigener Git-Worktree auf Branch `ap/<ID>` und nutzen die Brief-Vorlage aus dem Umsetzungsplan.
- Fertig ist ein Paket erst, wenn die Definition of Done (Umsetzungsplan Abschnitt 12) erfüllt ist.

## 6. Schutz des Macs während der Umsetzung

**Grundsatz: Der Mac des Nutzers ist kein Testlabor.** Bis zur ausdrücklichen Freigabe von Phase T wird nur gebaut und isoliert getestet (Stufe 0 und 1). Nichts wird gestartet, installiert, eingehängt oder im System registriert.

**Erlaubt** während Welle 0–3:
- Lesende Befehle (`ls`, `cat`, `grep`, `man`, `git status/log/diff`, `xcodebuild -list`, `swift --version`).
- `scripts/check.sh` und `scripts/clean.sh`.
- `swift build`, `swift test` (nur Stufe 1: Fakes, Dateizugriffe nur in `$TMPDIR/macselect-test-<UUID>`, im Teardown gelöscht) im Paketordner. Vom Nutzer am 01.12.2026 ausdrücklich für die gesamte Umsetzung freigegeben. Stufe-2-Tests bleiben deaktiviert bis Phase T.
- `xcodebuild build` **nur** mit `-derivedDataPath .build/xcode` und `CODE_SIGNING_ALLOWED=NO`.
- Schreiben nur im Projektordner und in eigenen Testordnern `$TMPDIR/macselect-test-<UUID>`, die der Test selbst wieder löscht.
- Skripte aus `scripts/` nur mit `--dry-run`.

**Verboten** während Welle 0–3 (Sperrliste):
- Die App, die CLI oder den Helfer starten (`open`, direkter Aufruf aus `.build/`, `swift run`, `xcodebuild test` gegen das App-Target, Xcode „Run“).
- `hdiutil` (außer `hdiutil help` / `man hdiutil`), `diskutil` mit verändernden Unterbefehlen, `mount`/`umount`, `mount_smbfs`, `mount_nfs`.
- `security` mit `add-*`, `delete-*`, `import`, `create-*`, `set-*`, sowie das Anlegen von Zertifikaten.
- `launchctl`, `sfltool`, `tccutil`, `lsregister`, `defaults write/delete`, `pluginkit`, `codesign` auf etwas außerhalb von `.build/`.
- `sudo` und alles, was Admin-Rechte braucht.
- Schreiben nach `/Applications`, `/Library`, `~/Library` (außer den Toolchain-Caches, die Xcode/SwiftPM selbst anlegen), `/usr/local`, `/etc`.
- Installationen von Werkzeugen oder Paketen.
- Netzwerkzugriffe auf NAS oder andere Geräte im Heimnetz.

Wer eine Ausnahme braucht, fragt den Nutzer im Chat und wartet auf ein klares Ja. Ein Ja gilt nur für genau diesen Schritt.

## 7. Testen (Phase T)

- Phase T beginnt **nur nach ausdrücklicher Freigabe durch den Nutzer**, nach Gate G3. Jeder Schritt T1, T2, T3 und jeder Hardware-Test wird einzeln freigegeben.
- Getestet wird ausschließlich mit **Dev-Builds** (`local.macselect.app.dev`, `local.macselect.helper.dev`) und mit `MACSELECT_HOME` in einem eigenen Testordner. Echte Daten (`~/Library/Application Support/macselect/`, echte Schlüsselbund-Einträge) werden nie berührt.
- Schlüsselbund-Einträge in Tests nur mit Service-Präfix `local.macselect.test.<UUID>`. Volumes und Images in Tests heißen `macselect-test-*`. Auf USB-Stick und NAS nur im Unterordner `macselect-test/`.
- **Ledger-Pflicht:** Alles, was ein Test im System anlegt, wird **vor** dem Anlegen in `MACSELECT_TEST_LEDGER` eingetragen.
- **Ablauf je Testschritt:** `scripts/test-env/snapshot.sh` → Test → `scripts/test-env/cleanup.sh` → `scripts/test-env/verify-clean.sh`. Das Aufräumen läuft immer, auch nach Fehlschlag oder Abbruch (Shell-`trap`, `defer` im Testcode).
- **Kein Rest bleibt zurück.** Meldet `verify-clean.sh` eine Abweichung, wird sofort angehalten, der Nutzer informiert und erst nach vollständigem Aufräumen weitergemacht. Die Prüfpunkte stehen im Umsetzungsplan Abschnitt 9.
- Unvermeidbare Reste (z. B. Eintrag unter Systemeinstellungen → Mitteilungen) werden **vor** dem Test angekündigt und im Testprotokoll vermerkt.
- Admin-Passwort, Festplattenvollzugriff und Freigaben in den Systemeinstellungen erteilt der Nutzer selbst. Es werden keine Berechtigungsdialoge für ihn bestätigt.
- Ergebnisse jedes Schritts kommen in `docs/testprotokoll.md`: Datum, Schritt, Ergebnis, gefundene Fehler, Nachweis „sauber“.

## 8. Installation (Phase I)

Zertifikat anlegen, Release bauen, nach `/Applications` installieren, Anmeldeobjekt und root-Helfer einrichten: nur auf ausdrücklichen Wunsch des Nutzers und nur über die Skripte aus `scripts/`. `scripts/uninstall.sh` muss alles davon wieder entfernen können.

## 9. Git

- Repository: https://github.com/drhdev/macselect (Remote `origin`), Hauptbranch `main` verfolgt `origin/main`. Lizenz: GPL-3.0 (`LICENSE`).
- **Kein Push ohne ausdrückliche Anweisung des Nutzers.** Vor jedem Push `scripts/check.sh` (alle CI-Schritte) lokal grün.
- Nach jedem abgeschlossenen Schritt committen, damit kein Stand verloren geht.
- Welle 0 und Zusammenführungen: direkt auf `main` durch den Koordinator. Arbeitspakete: Branch `ap/<ID>` in eigener Worktree, danach Zusammenführen und Worktree entfernen. Arbeitspaket-Branches werden nicht gepusht.
- Vor jedem Commit auf `main`: `scripts/check.sh` grün (sobald es existiert).
- Commit-Nachrichten auf Deutsch mit aussagekräftiger Beschreibung: erste Zeile mit Paket-ID (`A1: Regeln für neueste n Dateien`), danach kurz was und warum. **Keine Claude-Attribution**: kein `Co-Authored-By`, kein „Generated with“ (in `.claude/settings.json` abgeschaltet).
- Nie committen: Geheimnisse, Zertifikate, `.build/`, `xcuserdata/`, Testordner, Ledger-Dateien, `.claude/settings.local.json`.

## 10. Kontext und Sitzungen

- Früh kompaktieren: Zielwert 25 % Kontextfüllung (`CLAUDE_AUTOCOMPACT_PCT_OVERRIDE=25` in `.claude/settings.json`; greift ab der nächsten Sitzung, sicherer zusätzlich per `export` in der Shell vor dem Start). Der Befehl `/autocompact` nimmt keine Prozente, sondern ein Token-Fenster (mindestens 100k) oder `auto`.
- Damit beim Kompaktieren nichts verloren geht: nach jedem Schritt `docs/arbeitsstand.md` aktualisieren und committen. Der Stand im Repo ist maßgeblich, nicht der Gesprächsverlauf.
- Arbeitspakete an Subagenten delegieren, damit der Koordinator-Kontext klein bleibt.
