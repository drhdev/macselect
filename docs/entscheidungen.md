# Entscheidungsprotokoll

Jede Entscheidung und jede Vertragsänderung bekommt einen Eintrag: Datum, Thema, Entscheidung, Grund, betroffene Pakete.

| Nr. | Datum | Thema | Entscheidung | Grund | Betrifft |
|---|---|---|---|---|---|
| E1 | 01.12.2026 | Stufe-1-Tests | Isolierte Tests (`swift test` mit Fakes, nur in eigenen Temp-Ordnern) laufen während der gesamten Umsetzung. | Freigabe durch den Nutzer | alle |
| E2 | 01.12.2026 | Build-Ordner | SwiftPM baut nach `.build/swiftpm`, Xcode nach `.build/xcode`. | alles Erzeugte an einem Ort, `clean.sh` entfernt es vollständig | W0.1 |
| E3 | 01.12.2026 | Name des Sammlungstyps | `BackupCollection` statt `Collection`. | `Collection` würde `Swift.Collection` verdecken | W0.4, alle |
| E4 | 01.12.2026 | Passwort-Verweis | `PasswordRef` liegt in `Action.password` (wie im JSON aus Konzept §8), nicht direkt in der Sammlung. | Dateiformat entspricht dem Konzept | W0.4, A3, B1 |
| E5 | 01.12.2026 | Netzwerkprotokoll | SMB/NFS wird aus dem URL-Schema abgeleitet, nicht separat gespeichert. Zugangsdaten über `username` + Schlüsselbund. | keine doppelte Angabe, die widersprüchlich werden kann | W0.4, B2 |
| E6 | 01.12.2026 | Vorschau-Daten | `MacselectUI` hängt von `MacselectTestSupport` ab, damit `ServiceContainer.preview` und `#Preview` die Fakes nutzen können. | Previews ohne echte Adapter; Engine und Adapter bleiben davon frei | W0.2, W0.7 |
| E7 | 01.12.2026 | Fehlende IDs in Dateien | Knoten und Ziele ohne `id` bekommen beim Laden eine neue ID, die beim nächsten Speichern festgeschrieben wird. | handgeschriebene und Konzept-Dateien laden | W0.4, A3 |
| E8 | 01.12.2026 | Zusätzliche Ports | `FileWriting` (Ordner, atomares Schreiben, Verschieben, Löschen, xattr) und `PasswordAssisting` (Generator, Stärke) ergänzen die Tabelle in Plan §4 W0.5. Implementierung A5 bzw. A6. | Lauf, Speicher und Aufbewahrung brauchen Schreibzugriffe; der Assistent die Passwortstärke | A3, A5, A6, B1, B7 |
| E9 | 01.12.2026 | Helfer-XPC | `@objc`-Protokoll mit `async`-Methoden statt Reply-Blöcken; Ergebnisse als JSON-`Data`. | entspricht der Regel „keine Completion-Handler“; NSXPC unterstützt das | C3 |
