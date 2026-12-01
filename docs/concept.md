# macselect – Konzept

Stand: 01.12.2026 · Zielplattform: aktuelles macOS (27.x, Apple Silicon)

---

## 1. Idee in einem Satz

**macselect merkt sich, *was* du sichern willst – egal wo es auf dem Mac liegt – und packt es auf Knopfdruck, nach Zeitplan oder beim Einstecken eines bestimmten USB-Sticks in ein neues, verschlüsseltes DMG an einem Ziel deiner Wahl (lokal, NAS, USB).**

Das Problem, das gelöst wird:

- Wichtige Dateien liegen verstreut (Home, `~/Library/...`, Unterordner von Systemordnern, App-Exportordner).
- Man vergisst beim manuellen Sichern Dinge oder weiß den Pfad nicht mehr.
- Manche Dateien entstehen immer wieder neu mit **anderem Namen** (z. B. Enpass-Export `Enpass_2026-11-30.json`). Gesichert werden soll *die aktuelle*, nicht die vom letzten Mal.
- Das Ergebnis soll **ein einzelnes, verschlüsseltes, portables Archiv** sein, das man auf NAS/USB ablegt und das sich auf jedem Mac ohne Zusatzsoftware öffnen lässt (Doppelklick → Passwort).

## 2. Begriffe

| Begriff | Bedeutung |
|---|---|
| **Sammlung** (Collection) | Benannte Liste von Einträgen + zugehörige Aktion. Wird als Datei gespeichert (`*.macselect`), Name und Ort frei wählbar. |
| **Eintrag** | Etwas, das gesichert werden soll: feste Datei, fester Ordner oder **Regel** (dynamisch). |
| **Regel** | Beschreibt Dateien statt sie fest zu benennen, z. B. „neueste Datei in `~/Documents/Enpass/` passend zu `*.json`“. Wird bei jedem Lauf neu ausgewertet. |
| **Aktion** | Was mit der aufgelösten Sammlung passiert. Standard: *Verschlüsseltes DMG erstellen*. |
| **Ziel** | Wohin das Ergebnis geschrieben wird: lokaler Ordner, Netzwerkfreigabe (SMB/NFS/AFP), bestimmtes Wechsellaufwerk. |
| **Auslöser** | Wann eine Aktion läuft: manuell, Zeitplan, beim Anschließen eines bestimmten Laufwerks, beim Login. |
| **Lauf** (Run) | Eine konkrete Ausführung mit Protokoll (was wurde gesichert, was fehlte, Größe, Dauer, Prüfsumme). |

## 3. Recherche: Gibt es das schon?

Kurzfassung: **Teile davon ja, die Kombination nein.**

| Werkzeug | Was es kann | Was fehlt für diesen Zweck |
|---|---|---|
| **Time Machine** | Automatisch, versioniert, startet bei Anschluss des Backup-Laufwerks | Ganzer Mac statt kuratierter Liste; kein portables Einzel-Archiv; nicht „mal eben auf irgendeinen Stick“ |
| **Carbon Copy Cloner** | Zeitpläne, Filter, Ziel auch Disk-Image, Passwort im Schlüsselbund | Volume-/Ordner-orientiert; Hersteller rät selbst von beschreibbaren Disk-Image-Zielen ab; keine „neueste Datei“-Regeln über viele Orte |
| **ChronoSync** | Sehr flexible Sync-/Backup-Tasks, NAS, Filter | Sync-Denke (Spiegel), kein frisches verschlüsseltes Archiv je Lauf; komplex |
| **Arq** | Versionierte, verschlüsselte Backups auf NAS/Cloud | Eigenes Format, Wiederherstellung nur mit Arq; kein simples DMG |
| **Hazel / Forel** | Regelbasiert auf Ordner reagieren („neue Datei → tu etwas“) | Kein Sammel-/Archiv-Konzept, kein DMG |
| **DropDMG** | Komfortabel (verschlüsselte) DMGs erzeugen, Passwort im Schlüsselbund | Kein Listen-/Regel-/Zeitplan-Konzept |
| **CreateEncryptedImage** (GitHub-Skript), Automator/Folder-Actions-Gists | Verschlüsseltes DMG per `hdiutil`, Start bei Laufwerks-Mount | Bastellösungen ohne UI, Pfade hart codiert, fehleranfällig |
| Kleine App-Store-Tools (*Backup*, *Ultimate Backup*, *CLONE*) | Dateien/Ordner zusammenklicken und kopieren, teils mit Zeitplan | Keine verschlüsselten DMGs bzw. keine dynamischen Regeln |

Erkenntnis: Die Lücke ist genau **„kuratierte Liste über viele Orte + dynamische Regeln + jedes Mal ein frisches, verschlüsseltes, standardkonformes DMG + Laufwerks-Auslöser“**. macselect sollte bewusst *kein* weiteres Voll-Backup-Tool werden, sondern ein **Ergänzungswerkzeug für die „besonderen Dateien“**, das neben Time Machine läuft.

Quellen: siehe Abschnitt 14.

## 4. Kernfunktionen (Was die App können muss)

### 4.1 Sammlungen verwalten
- Mehrere Sammlungen anlegen, umbenennen, duplizieren, löschen.
- Jede Sammlung ist eine eigenständige Datei (`Passwörter & Schlüssel.macselect`), standardmäßig lokal in der App-Bibliothek (`~/Library/Application Support/macselect/Collections/`). Über „Sichern unter …“ lässt sie sich zusätzlich unter eigenem Namen an einem frei gewählten Ort speichern bzw. exportieren und importieren (siehe 12.1).
- Format: lesbares JSON (versioniert, `"schemaVersion": 1`), damit man es auch mal von Hand prüfen oder in Git legen kann.

### 4.2 Einträge hinzufügen – so einfach wie möglich
- **Drag & Drop** aus dem Finder in die Liste.
- „+“-Knopf mit Datei-/Ordner-Dialog, **inklusive versteckter Dateien** (`⌘⇧.`) und „Gehe zu Ordner“ (`⌘⇧G`) für Pfade wie `~/Library/Application Support/...`.
- **Finder-Integration**: Rechtsklick → *Zu macselect-Sammlung hinzufügen ▸ [Sammlung]* (über das Dienste-Menü; eine echte Finder-Erweiterung ist ohne Apple-Signatur unzuverlässig, siehe 7.1.1). Alternativ Dateien auf das Menüleisten-Symbol ziehen.
- **Vorlagen** für typische „vergessene“ Orte (optional anklickbar): `~/.ssh`, `~/.gnupg`, `~/.zshrc` & Dotfiles, Enpass-Exportordner, Shell-History, VPN-Profile, Lizenzdateien, `~/Library/Preferences/<App>.plist` ausgewählter Apps.

### 4.3 Eintragstypen

1. **Feste Datei** – genau diese Datei.
2. **Fester Ordner** – rekursiv, optional mit Ausschlussmustern (`*.tmp`, `node_modules`, `.DS_Store`, Caches).
3. **Regel (dynamisch)** – Ordner + Bedingungen, bei jedem Lauf neu ausgewertet:
   - Namensmuster (Glob, optional Regex): `Enpass*.json`
   - Auswahl: **neueste n Dateien** / alle passenden / nur geändert in den letzten X Tagen
   - Sortierung nach Änderungs- oder Erstellungsdatum
   - Optional rekursiv in Unterordnern

   Beispiel Enpass:
   > Ordner `~/Documents/Enpass Exports`, Muster `*.json` oder `*.csv`, **neueste 1 Datei** → bei jedem Lauf landet automatisch der aktuellste Export im DMG, egal wie er heißt.

4. **(Später) Befehlsausgabe** – z. B. `brew bundle dump` oder `crontab -l` vor dem Lauf ausführen und die Ausgabe als Datei mitsichern.

### 4.4 Vorschau („Was würde jetzt gesichert?“)
Wichtigstes Usability-Element: Für jede Sammlung eine **Live-Vorschau** der aufgelösten Dateien mit Anzahl, Gesamtgröße und Status:
- ✅ gefunden
- ⚠️ Regel trifft nichts / Datei fehlt / kein Zugriff
- 🕒 **Frische-Warnung**: „Neueste Datei für Regel *Enpass* ist 47 Tage alt“ (konfigurierbares Höchstalter). Das erinnert daran, mal wieder einen Export zu machen – genau das Problem „nicht vergessen“.

### 4.5 Aktion „Verschlüsseltes DMG“ (Standard)
Einstellungen pro Sammlung:
- **Dateiname-Vorlage**: `{Sammlung}_{yyyy-MM-dd_HH-mm}.dmg` (Platzhalter: Sammlung, Datum, Uhrzeit, laufende Nummer, optional Rechnername).
- **Ziel(e)**: ein oder mehrere (z. B. NAS *und* USB-Stick).
- **Verschlüsselung**: AES-256 (fest; AES-128 nicht anbieten – weniger Optionen = einfacher).
- **Passwort**: einmal festlegen, sicher im **macOS-Schlüsselbund** gespeichert (nötig für unbeaufsichtigte Läufe), Option „bei jedem Lauf fragen“. Passwortstärke-Anzeige, Hinweis: *Ohne Passwort ist das Archiv verloren – im Passwortmanager hinterlegen.*
- **Aufbewahrung** am Ziel: „letzte N behalten“, „nur aktuelles behalten (überschreiben)“ oder „alle behalten“.
- **Struktur im DMG**: legt der Nutzer im Zwei-Fenster-Editor selbst fest (eigene Ordner, siehe 6.0). Wahlweise wird der Originalpfad nachgebildet. Das Manifest merkt sich immer den Originalpfad, damit man beim Wiederherstellen weiß, wohin etwas gehört:
  ```
  Passwörter & Schlüssel/            ← Volume-Name des DMG
  ├── Passwortmanager/
  │   └── Enpass_2026-11-30.json     ← aus Regel „neueste *.json“
  ├── Schlüssel/
  │   ├── .ssh/…
  │   └── pubring.kbx
  ├── Lizenzen/
  └── _macselect/
      ├── README.txt                 ← was ist das, wann erstellt, wie wiederherstellen
      └── manifest.json              ← jede Datei: Zielpfad, Originalpfad, Größe, SHA-256, Datum
  ```
- Metadaten (Rechte, Datum, erweiterte Attribute, Tags) bleiben erhalten.

### 4.6 Auslöser (Automatisierung)
- **Manuell**: Knopf „Jetzt sichern“ im Fenster und im Menüleisten-Symbol.
- **Zeitplan**: täglich/wöchentlich/monatlich zu Uhrzeit; verpasste Läufe (Mac war aus) werden beim nächsten Aufwachen nachgeholt.
- **Beim Anschließen eines bestimmten Laufwerks**: Laufwerk wird über seine **Volume-UUID** erkannt (nicht über den Namen – „USB-Stick“ heißen viele). Optional: danach automatisch auswerfen.
- **Beim Erreichen des NAS**: wenn die Freigabe erreichbar ist (z. B. im Heimnetz), Lauf starten, wenn der letzte erfolgreiche Lauf älter als X Tage ist. („Spätestens alle 7 Tage, sobald das NAS da ist.“)
- **Kurzbefehle/Shortcuts & CLI**: `macselect run "Passwörter & Schlüssel"` – damit lässt sich alles auch aus eigenen Skripten heraus anstoßen.

### 4.7 Protokoll & Benachrichtigungen
- Verlauf je Sammlung: Zeitpunkt, Auslöser, Ziel, Dateien, Größe, Dauer, Ergebnis, fehlende Einträge.
- Mitteilungen: Erfolg (unaufdringlich), Warnung (Einträge fehlten), Fehler (Ziel nicht erreichbar, Passwort fehlt, zu wenig Platz).
- Menüleisten-Symbol zeigt Status (letzter Lauf ok / Warnung / läuft gerade).

## 5. Verbesserungsvorschläge gegenüber der Ursprungsidee

1. **Dynamische Regeln statt nur fester Pfade** (Enpass-Fall) – Kernmehrwert.
2. **Frische-Warnungen**: Nicht nur „Datei fehlt“, sondern „Datei ist veraltet“ → erinnert an den manuellen Export.
3. **Vorschau/Trockenlauf** vor dem ersten echten Lauf: Vertrauen schaffen, dass wirklich alles drin ist.
4. **Manifest + Prüfsummen + Verifikation**: Nach dem Erstellen wird das DMG geprüft (`hdiutil verify`) und optional testweise eingehängt und gegen das Manifest verglichen. Ein Backup, das nicht geprüft ist, ist keins.
5. **Mehrere Ziele pro Sammlung** (3-2-1-Gedanke: NAS + USB).
6. **Aufbewahrungsregeln** statt manuellem Löschen alter DMGs.
7. **Laufwerk nach UUID statt Name** und Prüfung des Dateisystems: Bei FAT32-Sticks Warnung, wenn das DMG > 4 GB würde (exFAT/APFS empfehlen).
8. **Erst lokal bauen, dann kopieren**: DMG wird im lokalen Temp-Ordner erzeugt und dann aufs Ziel kopiert (temporärer Name → nach erfolgreicher Prüfung umbenennen). Dadurch bleiben keine halben Archive auf dem NAS, und SMB-Abbrüche zerstören nichts.
9. **Wiederherstellungs-Hilfe**: In der App ein DMG öffnen → Manifest anzeigen → einzelne Dateien an den Originalort oder woandershin zurückkopieren.
10. **Sammlungsdatei unabhängig vom Passwort**: Die `.macselect`-Datei enthält **nie** das Passwort, nur einen Verweis auf den Schlüsselbund-Eintrag. So kann man Sammlungen gefahrlos teilen/synchronisieren.
11. **Optionale Zertifikats-Verschlüsselung (Experten)**: `hdiutil` kann Images zusätzlich mit einem öffentlichen Schlüssel/Zertifikat schützen. Dann braucht der automatische Lauf gar kein Passwort, geöffnet wird mit dem privaten Schlüssel oder einem Wiederherstellungspasswort. Später, nicht im MVP.
12. **Weitere Aktionen später** (Architektur offen halten): unverschlüsselt kopieren, ZIP, `rsync` auf NAS. Das verschlüsselte, fortlaufende Sparsebundle für große Sammlungen ist bereits fest eingeplant (12.2).

## 6. Bedienkonzept (UI)

Leitlinie: **Drei Schritte bis zum ersten Backup – Was? Wohin? Wann?**
Das *Was* ist das Herzstück und wird in einem **Zwei-Fenster-Editor** (Two-Pane, wie klassische Dateimanager) festgelegt: **links die Quelle (der Mac), rechts das Ziel (der Inhalt des DMG)**. Alles, was im DMG landet, hat einen sichtbaren, logischen Weg von links nach rechts.

### 6.0 Der Sammlungs-Editor: Quelle ⇄ DMG

```
┌──────────────┬──────────────────────────────────────────────────────────────────────────────┐
│ SAMMLUNGEN   │ 🔐 Passwörter & Schlüssel   Wohin: 🖧 NAS · 💾 KEY-01   Wann: ⏰ So 20:00  [▶ Jetzt sichern]
│              ├─────────────────────────────────────┬──┬────────────────────────────────────┤
│ 🔐 Passwörter│ QUELLE – dieser Mac                  │  │ ZIEL – Inhalt des DMG               │
│ 📄 Dokumente │ ◀ ▶  ~ › Documents › Enpass Exports  │  │ 💿 Passwörter & Schlüssel           │
│ ⚙️ Dotfiles  │ 🔍 Suchen   👁 versteckte  ⌘⇧G        │  │ ├─ 📁 Passwortmanager               │
│              │ ─────────────────────────────────── │→ │ │   └─ ✨ Neueste *.json            │
│ + Neue       │ Favoriten     │ 📄 Enpass_2026-10-01 │  │ │        aus ~/Documents/Enpass…    │
│              │  🏠 Privat    │ 📄 Enpass_2026-11-15 │← │ │        → Enpass_2026-11-30.json ⚠ │
│              │  📚 Library   │ 📄 Enpass_2026-11-30 ●│  │ ├─ 📁 Schlüssel                     │
│              │  ⚙️ Dotfiles  │                      │  │ │   ├─ 📁 .ssh      aus ~/.ssh  ✓   │
│              │  💾 Volumes   │                      │  │ │   └─ 📄 pubring.kbx aus ~/.gnupg ✓│
│              │ ───────────────────────────────────  │  │ └─ 📁 Lizenzen  (leer)              │
│              │ Filter: Name endet auf [.json]        │  │ [+ Ordner]  [Optionen…]             │
│              │         nur [neueste ▾] [1]           │  │                                     │
│              │         [Filter als Regel übernehmen →]│ │ 12 Dateien · 3,4 MB · 1 Warnung     │
│              ├─────────────────────────────────────┴──┴────────────────────────────────────┤
│              │ Inspektor: ✨ Regel „Enpass-Export“ – Sichere die [neueste▾][1] Datei(en) in │
│              │ [Enpass Exports▾], Name [endet auf▾][.json], warne wenn älter als [30] Tage  │
└──────────────┴──────────────────────────────────────────────────────────────────────────────┘
```

**Linke Seite – Quelle (eingebauter Mini-Finder)**
- Spalten- oder Listenansicht wie im Finder, mit Pfadleiste, Vor/Zurück, Suche und **Quick Look** (Leertaste).
- **Versteckte Dateien** per Knopf/`⌘⇧.` einblendbar, **„Gehe zu Ordner“** (`⌘⇧G`) mit Autovervollständigung für Pfade wie `~/Library/Application Support/…`.
- Eigene **Favoriten** für typische Orte: Privat, `~/Library`, Dotfiles (`~/.ssh`, `~/.config`, …), Volumes, plus zuletzt benutzte Ordner.
- Was bereits in der Sammlung ist, trägt eine **Markierung** (●), Ordner mit enthaltenen Einträgen ein kleineres Zeichen. So sieht man auf einen Blick, was schon abgedeckt ist und was nicht.
- **Filterleiste** unten: Namensmuster, „nur neueste n“, „geändert in den letzten X Tagen“. Passende Dateien werden **live hervorgehoben**. Mit *„Filter als Regel übernehmen →“* (oder durch Ziehen des Ordners bei gedrückter ⌥-Taste) wird daraus eine dynamische Regel. So legt man Regeln an, indem man sieht, *was* sie heute treffen würden, statt sie abstrakt zu formulieren.

**Rechte Seite – Ziel (Inhalt des DMG)**
- Baumansicht mit dem DMG als Wurzel. **Eigene Ordner anlegen** (`⌘⇧N`, „+ Ordner“), umbenennen, verschachteln, per Drag & Drop umsortieren.
- Jeder Eintrag zeigt grau seine **Herkunft** („aus ~/.ssh“). Regeln (✨) zeigen zusätzlich ihr **aktuelles Ergebnis** („→ Enpass_2026-11-30.json“) samt Status ✓/⚠.
- Ablegen auf einen Ordner legt dort ab, Ablegen auf die Wurzel legt oben ab. Eine Einstellung pro Sammlung bestimmt, was beim Ablegen auf die Wurzel passiert: „flach“ (nur der Name) oder **„Originalpfad nachbilden“** (`Users/enrico/.ssh/…`).
- **Namenskonflikte** (zwei `config`-Dateien im selben Zielordner) werden beim Ablegen sofort angezeigt, mit Vorschlag „umbenennen in `config (ssh)`“.
- Fußzeile mit Live-Summe: Dateien, Größe, Warnungen.

**Der logische Weg zwischen beiden Seiten**
- **Ziehen** von links nach rechts (einzeln oder Mehrfachauswahl), alternativ Auswahl + Pfeiltaste **„→ Hinzufügen“** in den gewählten Zielordner (ohne Maus: `⌘→`).
- **Verbindung in beide Richtungen**: Wird rechts ein Eintrag ausgewählt, springt die linke Seite zur Quelle und hebt sie hervor (`⌘←` „In Quelle zeigen“). Wird links etwas ausgewählt, das schon in der Sammlung ist, wird rechts das Ziel hervorgehoben.
- **Entfernen** nur rechts (Entf-Taste); links wird nie etwas verändert. Die Quelle ist strikt nur lesbar.
- Fehlt eine Quelle (gelöscht/verschoben), wird der Eintrag rechts orange und bietet „Neu zuordnen…“ an: links den neuen Ort wählen, fertig.

**Inspektor (unten oder als Seitenleiste rechts, ein-/ausblendbar)**
Zeigt Details zum rechts gewählten Eintrag: Herkunft, Größe, letzte Änderung, Ausschlussmuster bei Ordnern und bei Regeln den Regel-Satz (siehe 6.3). Hier werden Regeln nachträglich bearbeitet.

**Wohin / Wann / Verlauf** stehen als kompakte, anklickbare Chips in der Kopfzeile und öffnen jeweils ein Popover. Der Verlauf ist ein eigener Bereich, erreichbar über die Kopfzeile.

### 6.1 Gestaltungsprinzipien

Ziel: **einfach, modern, „fühlt sich an wie von Apple“** – man soll die App ohne Anleitung verstehen.

1. **Eine Sache pro Bildschirm.** Eine Sammlung ist ein Fenster: groß der Quelle-⇄-DMG-Editor (*Was*), klein in der Kopfzeile *Wohin*, *Wann* und *Verlauf*. Keine Tabs, keine verschachtelten Dialoge.
2. **Direkt bearbeiten statt Dialoge.** Name per Klick umbenennen, Einträge per Drag & Drop hinzufügen/umsortieren, Entf-Taste entfernt, ⌘Z macht alles rückgängig. Änderungen werden sofort gespeichert – es gibt keinen „Speichern“-Knopf, den man vergessen könnte.
3. **Sinnvolle Vorgaben, null Pflichtfelder außer dem Passwort.** Dateiname, Verschlüsselung, Komprimierung, Prüfung und Aufbewahrung sind vorbelegt. Wer nichts einstellt, bekommt ein gutes Ergebnis.
4. **Fortgeschrittenes versteckt, nicht entfernt.** Ausschlussmuster, Dateinamen-Vorlage, Prüfungsstufe usw. liegen hinter einem „Optionen…“-Aufklapper pro Bereich.
5. **Status immer sichtbar, in Alltagssprache.** „Zuletzt gesichert: gestern 20:00 auf NAS ✓“ statt Logdateien. Fehler sagen, *was zu tun ist*: „NAS nicht erreichbar – bist du im Heimnetz?“ mit Knopf „Erneut versuchen“.
6. **Nie Fachbegriffe im Normalmodus**: kein `hdiutil`, `UDZO`, `ULFO`, `SMB`-URL-Syntax. Ziele wählt man aus einer Liste („Im Netzwerk gefunden: DiskStation“ per Bonjour), Laufwerke per Klick („Aktuell angeschlossen: KEY-01“).
7. **Ruhig im Hintergrund.** Nach der Einrichtung lebt die App in der Menüleiste; Mitteilungen nur, wenn etwas Aufmerksamkeit braucht (konfigurierbar).

### 6.2 Visueller Stil

**Designreferenz: ForkLift 4** (Dual-Pane-Dateimanager für macOS). Übernommen wird die *Anmutung*, nicht das Programm: aufgeräumt, kompakt, sehr Mac-typisch, für Leute, die viel mit Dateien arbeiten.

| ForkLift-Element | Umsetzung in macselect |
|---|---|
| Seitenleiste mit Favoriten, Laufwerken, Netzwerkzielen | Linke Spalte zweigeteilt: oben **Sammlungen**, darunter **Orte** (Favoriten, `~/Library`, Dotfiles, Volumes, erkannte NAS-Freigaben). Klick auf einen Ort öffnet ihn in der Quelle. |
| Zwei gleichwertige Fenster nebeneinander, aktives Fenster deutlich markiert | Quelle links, DMG rechts. Das aktive Fenster hat einen dezent farbigen Kopf, `Tab` wechselt zwischen beiden. |
| Teilung wahlweise vertikal oder horizontal | Umschaltbar (nebeneinander / untereinander) für kleine Bildschirme. |
| Pfadleiste, Vor/Zurück, Tabs pro Fenster | Pfadleiste + Vor/Zurück in der Quelle; **Tabs in der Quelle**, um zwischen mehreren Orten zu springen (z. B. `~/.ssh` und Enpass-Ordner). |
| Vorschau-Spalte rechts | Ausblendbare Vorschau-/Inspektorspalte ganz rechts: Quick-Look-Vorschau der gewählten Datei, darunter Herkunft, Größe und Regel-Details. |
| Kompakte Symbolleiste, Tastaturkürzel für alles | Schmale Symbolleiste (Ansicht, versteckte Dateien, neuer Ordner, Filter, „Jetzt sichern“); jede Aktion auch per Kürzel, Kürzel stehen in den Menüs. |
| Workspaces (zwei Orte gespeichert) | Entspricht einer **Sammlung**: Sie merkt sich auch, welcher Ort zuletzt in der Quelle offen war. |

Abgrenzung: macselect bekommt **keine** Dateimanager-Funktionen wie Umbenennen, Löschen oder Verschieben auf der Quellseite, keine FTP/SFTP-Verbindungen und keinen Dateivergleich. Die Quelle bleibt nur lesbar, damit man beim Zusammenstellen nichts kaputt machen kann.

Allgemein:
- Native **SwiftUI** mit aktuellem macOS-Look: `NavigationSplitView` (Seitenleiste + Inhalt), durchscheinende Seitenleiste, aktuelle Materialien/„Glass“-Elemente der Systemversion, SF Symbols, System-Akzentfarbe.
- **Hell/Dunkel** automatisch, Unterstützung für größere Schrift, VoiceOver-Beschriftungen, volle Tastaturbedienung.
- Pro Sammlung ein wählbares **Symbol + Farbe** (wie Erinnerungen-Listen) → schnell wiedererkennbar in Seitenleiste und Menüleiste.
- Dezente Animationen: Einträge „fliegen“ beim Hineinziehen in die Liste, Fortschrittsring beim Sichern, Häkchen-Animation bei Erfolg.
- Statusfarben sparsam: grün = ok, orange = Warnung, rot = Fehler – immer zusätzlich mit Symbol und Text (nicht nur Farbe).

### 6.3 Kernabläufe (Usability-Ziele)

| Ablauf | Ziel |
|---|---|
| Erste Sammlung inkl. erstem Backup | **unter 1 Minute**, ohne Handbuch |
| Datei zu bestehender Sammlung hinzufügen | 1 Geste (auf Fenster, Seitenleisten-Eintrag oder Menüleisten-Symbol ziehen) |
| Backup manuell starten | 1 Klick (Menüleiste → Sammlung) |
| „Ist mein Backup aktuell?“ | 0 Klicks – Menüleisten-Symbol zeigt es |
| Datei aus Backup wiederfinden | DMG in macselect öffnen → Suchfeld → „Im Finder zeigen“/„Wiederherstellen“ |

**Erster Start (Assistent, 4 Schritte, jederzeit überspringbar):**
1. *Willkommen* – ein Satz, was die App tut.
2. *Was?* – große Ablagefläche „Dateien und Ordner hierher ziehen“ + Vorschläge als Kärtchen (🔑 SSH-Schlüssel, 🔐 Enpass-Export, ⚙️ Dotfiles) mit einem Klick hinzufügbar.
3. *Wohin?* – erkannte Ziele als Kacheln: angeschlossene Laufwerke, NAS im Netzwerk, „Ordner wählen…“.
4. *Passwort* – Eingabe 2×, Stärkeanzeige, Knopf „Starkes Passwort erzeugen“, Hinweis zum Speichern im Passwortmanager.
   → „Jetzt erstes Backup erstellen“. Danach Hinweis auf Festplattenvollzugriff nur, *falls* ein Eintrag ihn braucht.

**Regeln anlegen ohne Fachwissen:** Wer einen Ordner hineinzieht, in dem viele ähnlich benannte Dateien liegen (z. B. `Enpass_2026-10-01.json`, `Enpass_2026-11-30.json`), bekommt den Vorschlag: *„Immer nur die neueste Datei dieser Art sichern?“* → Ein Klick erzeugt die Regel. Der Regel-Editor ist ein Satz mit Auswahlfeldern statt eines Formulars:
> Sichere die **[neueste ▾]** **[1]** Datei(en) in **[Enpass Exports ▾]**, deren Name **[endet auf ▾]** **[.json]** – warne, wenn älter als **[30]** Tage.

**Während eines Laufs:** Fortschritt im Fenster *und* im Menüleisten-Symbol (Ring), Abbrechen jederzeit möglich, verständliche Phasen („Sammle Dateien… · Verschlüssele… · Prüfe… · Kopiere auf NAS…“).

### 6.4 Menüleiste
```
 ⛁ macselect
 ───────────────────────────────
 🔐 Passwörter & Schlüssel   ✓ gestern 20:00    ▶
 📄 Dokumente                ⚠ 1 Datei fehlt    ▶
 ⚙️ Dotfiles                 ✓ vor 3 Tagen      ▶
 ───────────────────────────────
 Alle jetzt sichern
 macselect öffnen…
```
Dateien auf das Menüleisten-Symbol ziehen → Auswahl, zu welcher Sammlung sie sollen.

## 7. Technisches Konzept

### 7.1 Plattform & Verteilung
- **Swift 6 + SwiftUI**, Deployment-Target: aktuelles macOS.
- **Kein Mac App Store, keine App-Sandbox**: Laut Apple DTS lässt sich `hdiutil create` aus einer sandboxed App praktisch nicht nutzen, weil es dabei Images einhängen muss. Außerdem soll die App beliebige Orte lesen können.
- **Keine Apple-Signatur, keine Notarisierung** (kein kostenpflichtiger Developer-Account). Siehe 7.1.1, was das bedeutet und wie man es sauber löst.

#### 7.1.1 Betrieb ohne Apple-Signatur

macOS verlangt nicht, dass eine App von Apple signiert ist. Es gibt aber drei Stellen, an denen die Signatur eine Rolle spielt:

| Stelle | Problem ohne Apple-Signatur | Lösung |
|---|---|---|
| **Gatekeeper** (erster Start) | Heruntergeladene Apps tragen das Quarantäne-Attribut; nicht notarisierte Apps werden blockiert. Rechtsklick → „Öffnen“ reicht seit macOS 15 nicht mehr. | **Selbst bauen**: Mit Xcode/`xcodebuild` lokal gebaute Apps haben kein Quarantäne-Attribut und starten ohne Rückfrage. Wird die App doch heruntergeladen/weitergegeben: einmalig *Systemeinstellungen → Datenschutz & Sicherheit → „Trotzdem öffnen“* oder `xattr -dr com.apple.quarantine macselect.app`. |
| **Datenschutz-Rechte (TCC)**, v. a. *Festplattenvollzugriff* | Rechte hängen an der Code-Identität. Bei reiner **Ad-hoc-Signatur** ändert sich diese mit jedem Build → nach jedem Update ist der Festplattenvollzugriff weg bzw. muss neu erteilt werden. | **Eigenes, lokales Code-Signing-Zertifikat** („macselect Local Signing“, selbst erstellt in der Schlüsselbundverwaltung → Zertifikatsassistent → Typ *Codesignatur*). Damit bleibt die Identität über Updates stabil; Rechte bleiben erhalten. Ein Build-Skript (`scripts/build.sh`) signiert automatisch damit. |
| **Schlüsselbund** (gespeichertes DMG-Passwort, SMB-Zugang) | Zugriffsrechte auf Einträge hängen ebenfalls an der Signatur. Ad-hoc → nach jedem Update erscheint „macselect möchte auf den Schlüsselbund zugreifen“. | Gleiche Lösung: stabiles selbst erstelltes Zertifikat. |

Weitere Folgen:
- **Hardened Runtime** wird trotzdem aktiviert (kostet nichts, schützt vor Code-Injection).
- **Login-Item** über `SMAppService.mainApp` funktioniert auch ohne Apple-Signatur; macOS zeigt ihn unter *Allgemein → Anmeldeobjekte* an.
- **Automatische Updates** (Sparkle o. Ä.) fallen weg; Update = `git pull` + `scripts/build.sh` (kopiert die App nach `/Applications`). Die App kann optional auf GitHub nach neuen Releases schauen und darauf hinweisen.
- **Finder-Erweiterung**: App-Extensions sind ohne gültige Signatur heikel (sie müssen sandboxed sein und werden teils nicht geladen). → Statt Finder-Sync-Extension zunächst den **Dienste-Menü-Eintrag** (*Dienste → Zu macselect hinzufügen*) und **Drag & Drop aufs Menüleisten-Symbol**; beides braucht keine Extension.
- Der erste Start erklärt diese Schritte im Einrichtungsassistenten (Festplattenvollzugriff mit Direktlink, ggf. „Trotzdem öffnen“).
- **Festplattenvollzugriff (Full Disk Access)** wird für geschützte Orte (`~/Library/Mail`, Messages, Teile von `~/Library/Containers` …) benötigt. Die App erkennt fehlende Rechte und zeigt sie pro Eintrag an.
- **Root-only-Dateien** (z. B. Teile von `/private/etc`, `/Library/Keychains`) werden über einen eng begrenzten privilegierten Helfer gelesen, siehe 12.5 (ab Phase 5).

### 7.2 Komponenten

```
macselect.app
├── UI (SwiftUI)               Fenster, Assistent, Einstellungen, Wiederherstellung
├── Menüleiste (MenuBarExtra)  derselbe App-Prozess, Login-Item via SMAppService.mainApp,
│                               bleibt nach Schließen der Fenster aktiv: Zeitpläne,
│                               Laufwerks-Erkennung, Benachrichtigungen
├── MacselectCore (Swift-Package, UI-frei, testbar)
│   ├── CollectionStore        Laden/Speichern der .macselect-Dateien (Codable/JSON)
│   ├── Resolver               Einträge + Regeln → konkrete Dateiliste (+ Warnungen)
│   ├── Actions/               Protokoll `BackupAction`; `EncryptedDMGAction` als erste
│   ├── Destinations/          LocalFolder, NetworkShare, RemovableVolume
│   ├── Triggers/              Manual, Schedule, VolumeMount, ShareReachable
│   ├── DiskImageService       kapselt hdiutil (Process, Passwort via stdin)
│   ├── KeychainService        Passwörter, SMB-Zugangsdaten
│   └── RunLog                 Verlauf (SQLite/SwiftData oder JSON-Lines)
└── macselect (CLI)            `macselect run|list|preview <Sammlung>` – nutzt Core
```

App Intents stellen „Sammlung sichern“ zusätzlich in der Kurzbefehle-App bereit.

### 7.3 Ablauf eines Laufs „Verschlüsseltes DMG“

1. **Auflösen**: Resolver wertet alle Einträge aus → Dateiliste + Warnungen + Gesamtgröße.
2. **Vorprüfung**: Ziel erreichbar? Genug Platz (Ziel und lokal temp)? Dateisystem-Limits (FAT32)? Passwort im Schlüsselbund?
3. **Leeres verschlüsseltes Image anlegen** (lokal, temp):
   `hdiutil create -size <Größe+Reserve> -fs APFS -type SPARSE -encryption AES-256 -stdinpass -volname "<Sammlung>" tmp.sparseimage`
4. **Einhängen ohne Finder-Anzeige**: `hdiutil attach -nobrowse -mountrandom <tmp> -stdinpass`
5. **Kopieren** mit Erhalt der Metadaten (`FileManager`/`copyfile(3)` bzw. `ditto`) entlang des im Editor festgelegten Zielbaums (virtuelle Ordner werden angelegt, Einträge an ihren Zielpfad kopiert), dabei `_macselect/manifest.json` mit SHA-256 schreiben, `README.txt` erzeugen.
6. **Aushängen**, dann **komprimieren & finalisieren**: `hdiutil convert … -format ULFO (LZFSE) -encryption AES-256 -stdinpass` → schreibgeschütztes, kompaktes, verschlüsseltes DMG.
7. **Prüfen**: `hdiutil verify`; optional erneut einhängen und Manifest stichprobenartig/vollständig vergleichen.
8. **Übertragen**: auf jedes Ziel als `name.dmg.partial` kopieren → Größe/Prüfsumme vergleichen → in `name.dmg` umbenennen.
9. **Aufbewahrung** am Ziel anwenden (nur Dateien, die macselect selbst erzeugt hat – erkennbar am Namensschema + Begleitdatei/xattr).
10. **Aufräumen**: temporäre Images sicher löschen, Protokoll schreiben, Mitteilung senden, ggf. Laufwerk auswerfen.

Warum nicht einfach `hdiutil create -srcfolder`? Das geht (auch mehrfach `-srcfolder`), braucht für Einzeldateien und die Pfadstruktur aber einen **unverschlüsselten Zwischenordner** auf der Platte. Der Weg über das sofort verschlüsselte Sparse-Image vermeidet, dass sensible Daten (Passwort-Exporte!) je unverschlüsselt kopiert werden.

Passwörter werden **nie** als Kommandozeilen-Argument übergeben (in der Prozessliste sichtbar), sondern ausschließlich über `-stdinpass` per Pipe.

### 7.4 Dateien zuverlässig wiederfinden
- Feste Einträge speichern **Pfad + Bookmark-Daten** (`URL.bookmarkData`). Wird ein Ordner umbenannt/verschoben, findet das Bookmark ihn trotzdem; die App zeigt dann „verschoben nach … – übernehmen?“.
- Regeln speichern bewusst **nur Pfad + Muster**, weil sie Dinge finden sollen, die es beim Anlegen noch nicht gab.
- `~` wird als Platzhalter für den Benutzerordner gespeichert, damit eine exportierte Sammlung auch nach einem Umzug auf einen neuen Mac oder Benutzer wieder passt.

### 7.5 Ziele
- **Lokaler Ordner / beliebiges Volume**: einfacher Pfad + Bookmark.
- **Netzwerkfreigabe (Synology SMB/NFS)**: gespeichert als URL (`smb://nas.local/backup/mac`); Zugangsdaten im Schlüsselbund. Ist die Freigabe nicht eingehängt, hängt macselect sie selbst ein (NetFS `NetFSMountURLSync`) und danach wieder aus. NFS ebenfalls über NetFS (`nfs://…`), Details und Synology-Einstellungen siehe 12.4.
- **Wechsellaufwerk**: identifiziert über Volume-UUID (DiskArbitration), Unterordner frei wählbar.

### 7.6 Auslöser technisch
- **Ein App-Prozess** mit Menüleisten-Symbol als Login-Item (`SMAppService.mainApp`); keine separate Agent-App.
- **Laufwerks-Erkennung**: `NSWorkspace.didMountNotification` / DiskArbitration-Callbacks im App-Prozess – zuverlässiger und gezielter als launchd `StartOnMount`, das bei *jedem* Mount feuert.
- **Zeitplan**: im App-Prozess per Timer + Nachhol-Logik beim Aufwachen/Start.
- **Netzwerk-Erreichbarkeit**: `NWPathMonitor` + Erreichbarkeitsprüfung des NAS-Hosts.

### 7.7 Sicherheit
- AES-256 durch macOS selbst (kein eigenes Krypto!).
- Passwort im Schlüsselbund, Zugriff nur für macselect (ACL über die Code-Signatur des selbst erstellten Zertifikats, siehe 7.1.1).
- Temporäre Daten nur in verschlüsselten Images; Temp-Ordner im Benutzerbereich.
- Images werden mit `-nobrowse` eingehängt (nicht im Finder sichtbar, nicht von Spotlight indexiert).
- Keine Netzwerkkommunikation außer zu den konfigurierten Zielen, keine Telemetrie.

## 8. Datenmodell (Entwurf)

Die Sammlung speichert den **Zielbaum** des DMG (`tree`). Ordner sind virtuell und existieren nur im DMG. Jeder Eintrag verweist auf seine Quelle auf dem Mac. Das entspricht 1:1 der rechten Seite des Editors.

```json
{
  "schemaVersion": 1,
  "id": "6F1C…",
  "name": "Passwörter & Schlüssel",
  "layout": { "rootDrop": "flat" },
  "tree": [
    { "kind": "folder", "name": "Passwortmanager", "children": [
      { "kind": "rule", "label": "Enpass-Export",
        "source": { "folder": "~/Documents/Enpass Exports", "bookmark": "base64…" },
        "patterns": ["*.json", "*.csv"], "select": { "newest": 1 },
        "recursive": false, "maxAgeDays": 30 }
    ]},
    { "kind": "folder", "name": "Schlüssel", "children": [
      { "kind": "item", "source": { "path": "~/.ssh", "bookmark": "base64…" },
        "exclude": ["known_hosts.old"] },
      { "kind": "item", "source": { "path": "~/.gnupg/pubring.kbx", "bookmark": "base64…" },
        "rename": null }
    ]},
    { "kind": "folder", "name": "Lizenzen", "children": [] }
  ],
  "action": {
    "type": "encryptedDMG",
    "mode": "newImageEachRun",
    "fileNameTemplate": "{collection}_{date:yyyy-MM-dd_HH-mm}.dmg",
    "password": "default",
    "askPasswordEachRun": false,
    "verify": "full"
  },
  "destinations": [
    { "type": "networkShare", "url": "smb://nas.local/backup/mac", "retention": { "keepLast": 5 } },
    { "type": "removableVolume", "volumeUUID": "A1B2…", "subfolder": "macselect",
      "retention": { "keepLast": 1 }, "ejectAfterRun": true }
  ],
  "triggers": [
    { "type": "schedule", "weekday": 7, "time": "20:00", "catchUp": true },
    { "type": "volumeMount", "volumeUUID": "A1B2…" }
  ]
}
```

## 9. Umsetzungsplan

Der verbindliche Umsetzungsplan steht in [umsetzungsplan.md](umsetzungsplan.md): Welle 0 legt die Verträge fest (Datenmodell, Schnittstellen, Projektgerüst). Danach entstehen die Arbeitspakete parallel. Getestet wird am Mac erst in Phase T, nach Freigabe und mit vollständigem Aufräumen. Ein vorgezogener Spike entfällt: Offene Punkte (z. B. `SMAppService.daemon` mit selbst signierter App) werden in beiden Varianten umgesetzt und in Phase T entschieden. Version 1.0 umfasst die Funktionen der früheren Phasen 1–5; Zertifikats-Verschlüsselung, ZIP und rsync bleiben optional für später.

## 10. Risiken & offene Punkte

- **Apple ändert `hdiutil`** (Teile sind seit Jahren „deprecated“ zugunsten von `diskutil image`). → Alles hinter `DiskImageService` kapseln, damit man den Unterbau tauschen kann.
- **Ohne Apple-Signatur**: Weitergabe an andere ist umständlich (Gatekeeper), und ein Wechsel des lokalen Zertifikats setzt Festplattenvollzugriff und Schlüsselbund-Freigaben zurück. → Zertifikat sichern (am besten gleich in eine macselect-Sammlung 😉).
- **Festplattenvollzugriff** ist für Nutzer eine Hürde → gut erklären, pro Eintrag anzeigen, was ohne ihn nicht geht.
- **Passwort im Schlüsselbund** ist ein Kompromiss zwischen Automatik und Sicherheit; wer das nicht will, wählt „jedes Mal fragen“ (dann keine unbeaufsichtigten Läufe).
- **Große Sammlungen** (> 20 GB): „jedes Mal ein neues DMG“ wird langsam → Modus „fortlaufendes Sparsebundle“ (12.2), Platz-Vorprüfung, Größenanzeige in der Vorschau.
- **Privilegierter Helfer**: größtes Sicherheitsrisiko der App → minimaler Funktionsumfang, Freigabeliste, Aufruferprüfung (12.5); ob `SMAppService.daemon` mit selbst signierter App geht, klärt Test T3 (beide Wege werden umgesetzt).
- **Gleichzeitige Läufe** (Zeitplan + Stick gleichzeitig) → Warteschlange pro Sammlung.
- **Mac im Ruhezustand** bei Zeitplan → Nachholen statt Aufwecken (Power Nap nicht zuverlässig).

## 11. Bewusst nicht im Umfang

- Kein Vollsystem-Backup, kein bootfähiger Klon (dafür gibt es Time Machine / CCC).
- Keine Cloud-Anbieter-Integration im MVP (ein iCloud-/Dropbox-Ordner funktioniert aber als normales Ziel).
- Keine eigene Kryptografie, kein eigenes Archivformat.

## 12. Entscheidungen (geklärt am 01.12.2026)

| Frage | Entscheidung |
|---|---|
| Mehrere Macs? | **Nein.** Jede Installation ist eigenständig und lokal, mit eigenen Sammlungen und Einstellungen; keine Synchronisation. |
| Größe pro Backup? | **Über 20 GB** möglich. |
| Passwort? | **Ein globales Standardpasswort**, einzelne Sammlungen können ein eigenes bekommen. |
| NAS-Protokoll? | **SMB und NFS.** |
| Root-geschützte Dateien? | **Ja**, sollen gesichert werden können. |

### 12.1 Jede Installation für sich (lokal)
- Jede Installation von macselect ist **eigenständig und lokal**. Es gibt keine Synchronisation zwischen Macs, keinen iCloud-Speicherort und keine geteilten Einstellungen.
- **Alles liegt lokal** unter `~/Library/Application Support/macselect/`:
  - `Collections/` – die Sammlungen (eine JSON-Datei je Sammlung)
  - `settings.json` – App-Einstellungen (Standardziel, Mitteilungen, Ansicht …)
  - `history/` – Verlauf der Läufe
  - Passwörter und NAS-Zugangsdaten im lokalen Schlüsselbund (Anmeldung), nicht im iCloud-Schlüsselbund
- **„Sichern unter …“** bleibt möglich: Eine Sammlung lässt sich zusätzlich unter eigenem Namen an einem selbst gewählten Ort als `.macselect`-Datei speichern bzw. exportieren und wieder importieren (z. B. als Vorlage oder zur Sicherung der Konfiguration). Das ist eine bewusste Handlung, keine automatische Synchronisation.
- Die **App-Konfiguration selbst** (Sammlungen + Einstellungen, ohne Passwörter) kann man mit einem Klick in eine macselect-Sammlung aufnehmen, damit sie im Backup enthalten ist.
- Dateiname-Vorlage ohne Rechnernamen: `{Sammlung}_{Datum}.dmg`. Der Platzhalter `{Rechner}` bleibt optional verfügbar.

### 12.2 Große Sammlungen (> 20 GB)
„Jedes Mal ein neues, komprimiertes DMG“ bleibt der Standard, wird bei dieser Größe aber langsam und braucht viel Platz (Sparse-Image + konvertiertes DMG = bis zu doppelte Größe lokal). Deshalb gibt es pro Sammlung zwei **Modi**:

| Modus | Wie | Wann sinnvoll |
|---|---|---|
| **Neues DMG pro Lauf** (Standard) | wie in 7.3 beschrieben | bis einige GB; Passwort-/Schlüssel-Sammlungen |
| **Fortlaufendes verschlüsseltes Archiv** | Ein **verschlüsseltes Sparsebundle** (AES-256) liegt direkt am Ziel. Jeder Lauf hängt es ein und gleicht nur Änderungen ab (neue/geänderte Dateien kopieren, entfernte löschen). Sparsebundles bestehen aus vielen kleinen Teildateien und vertragen SMB/NFS gut, es werden nur geänderte Teile übertragen. | große Sammlungen, Dokumente, Fotos |

Ergänzend:
- Im fortlaufenden Modus optional **„zusätzlich alle N Wochen ein vollständiges DMG“** als unveränderlicher Stand.
- **Platz-Vorprüfung** lokal und am Ziel vor jedem Lauf, mit klarer Meldung („Es fehlen 12 GB auf KEY-01“).
- **Komprimierung abschaltbar** bzw. automatisch: bereits komprimierte Daten (Fotos, Videos, ZIPs) werden nicht nochmal komprimiert; Standard ist LZFSE (schnell).
- Ist das Ziel ein schnelles lokales Laufwerk (USB-SSD), wird das DMG direkt dort als `*.partial` gebaut statt erst lokal – spart Platz und Zeit.
- **USB-Sticks mit FAT32** (max. 4 GB pro Datei) werden bei großen Sammlungen abgelehnt, mit Hinweis „Stick als exFAT oder APFS formatieren“.
- Fortschritt mit Restzeit-Schätzung; ein Lauf lässt sich abbrechen und hinterlässt nichts Halbes.

### 12.3 Passwortmodell
- **Globales Standardpasswort** in den Einstellungen (im lokalen Schlüsselbund).
- Jede Sammlung: „Standardpasswort verwenden“ (Vorgabe) oder „eigenes Passwort“.
- Wechsel des Standardpassworts gilt nur für **neue** DMGs. Alte Backups behalten ihr altes Passwort; die App merkt sich pro Lauf, welches Passwort (nicht dessen Wert, sondern Version/Kennung) benutzt wurde, und weist beim Wiederherstellen darauf hin. Bei fortlaufenden Sparsebundles wird das Passwort mit `hdiutil chpass` umgestellt.

### 12.4 SMB und NFS
- **SMB** (Standard): `smb://nas.local/backup` mit Benutzer/Passwort im Schlüsselbund, Einhängen über NetFS.
- **NFS**: `nfs://nas.local/volume1/backup`, ebenfalls über NetFS als normaler Benutzer einhängbar (kein root nötig). Hinweise im Einrichtungsdialog für Synology:
  - In der NFS-Regel der Freigabe **„Verbindungen von nicht privilegierten Ports zulassen“** aktivieren (macOS verbindet als Benutzer über Ports > 1024).
  - **Squash/Benutzerzuordnung** passend wählen (z. B. „Alle Benutzer zu admin zuordnen“ oder UID des Mac-Benutzers), sonst fehlen Schreibrechte.
  - NFS hat keine Benutzeranmeldung – der Schutz liegt allein in der IP-Freigabe am NAS. Da die DMGs ohnehin verschlüsselt sind, ist das vertretbar.
- Beide werden in der Ziel-Auswahl per Bonjour gefunden (Synology meldet sich als `_smb._tcp`; NFS wird als Option zum gefundenen Gerät angeboten).

### 12.5 Root-geschützte Dateien
Wird jetzt Teil des Umfangs (Phase 5 statt optional). Umsetzung mit bewusst engem Sicherheitsrahmen:
- **Privilegierter Helfer** (`macselect-helper`, LaunchDaemon) – erledigt nur eine einzige Aufgabe: **freigegebene root-Pfade lesen und in das bereits eingehängte macselect-Image kopieren.** Keine Shell, keine beliebigen Befehle.
- **Freigabeliste**: Welche root-Pfade gelesen werden dürfen, legt man einmalig mit Admin-Passwort fest; die Liste liegt root-eigen unter `/Library/Application Support/macselect/allowlist.json`. Neue root-Einträge in einer Sammlung erfordern erneute Admin-Bestätigung.
- **Aufruferprüfung**: Kommunikation per XPC; der Helfer akzeptiert nur Verbindungen von Programmen, die mit dem lokalen macselect-Zertifikat signiert sind (Code-Signing-Requirement). Das Ziel muss ein von macselect eingehängtes Image sein.
- **Installation**: bevorzugt über `SMAppService.daemon` (Freigabe in *Systemeinstellungen → Allgemein → Anmeldeobjekte*). **Offener Punkt für Test T3:** ob das mit selbst signierter App zuverlässig funktioniert. Beide Wege werden umgesetzt, Fallback: einmaliges Installationsskript, das die LaunchDaemon-plist nach `/Library/LaunchDaemons` legt (mit Admin-Passwort).
- Auch der Helfer braucht **Festplattenvollzugriff** (root ist von den macOS-Datenschutzregeln nicht ausgenommen).
- In der UI: root-Dateien sind links in der Quelle mit 🔒 markiert; beim Hineinziehen erscheint einmalig „Für diese Datei werden Administratorrechte benötigt“.
- Nicht unterstützt bleiben Dateien, die selbst root nicht lesen kann (SIP-geschützte Systembereiche); diese werden als „vom System geschützt“ angezeigt.

## 13. Namensidee / Positionierung

„macselect – Die wichtigen Dateien. Verschlüsselt. Überall hin.“
Ein kleines Werkzeug, das Time Machine ergänzt: für Passwort-Exporte, Schlüssel, Lizenzen, Konfigurationen und alles, was man im Ernstfall *sofort* und *auf jedem Mac* wieder braucht.

## 14. Quellen

- Carbon Copy Cloner zu Disk-Image-Zielen: https://bombich.com/node/1300
- Apple DTS zu `hdiutil` in sandboxed Apps: https://developer.apple.com/forums/thread/741722
- `hdiutil`-Handbuch (u. a. `-stdinpass`, `-pubkey`, mehrfaches `-srcfolder`): https://keith.github.io/xcode-man-pages/hdiutil.1.html
- CreateEncryptedImage (Skript-Ansatz): https://github.com/fraune/CreateEncryptedImage
- DropDMG, verschlüsselte Images: https://c-command.com/dropdmg/help/protecting-your-files-w
- Backup bei USB-Mount per Folder Action: https://gist.github.com/jstrobel/9756702
- FreeFileSync-Forum, Start bei Laufwerks-Mount auf macOS: https://freefilesync.org/forum/viewtopic.php?p=50234
- Apple Forums, LaunchDaemon & externe Laufwerke / `StartOnMount`: https://developer.apple.com/forums/thread/786316
- SMAppService: https://developer.apple.com/forums/thread/802443
- Automatisierte verschlüsselte Passwortmanager-Backups (Erfahrungsbericht): https://levelup.gitconnected.com/how-i-automated-encrypted-proton-pass-backups-on-my-mac-before-i-forget-how-i-did-it-a33e70963a88
- Arq-Review: https://www.macworld.com/article/3181431/arq-review-offers-an-archiving-alternative-to-time-machine-and-hosted-cloud-backup-services.html
- ChronoSync vs. CCC: https://www.sourceforge.net/software/compare/Carbon-Copy-Cloner-vs-ChronoSync
- Forel (Hazel-Alternative): https://forel-app.github.io/
- ForkLift 4 (Designreferenz): https://www.binarynights.com/ · Handbuch: https://binarynights.com/manual
- App-Store-Beispiele: https://apps.apple.com/us/app/id1270635822 · https://apps.apple.com/app/clone-sync-folders-backup/id6754220372 · https://apps.apple.com/ai/app/backup/id599283805?mt=12
