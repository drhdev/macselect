# macselect

macselect ist eine macOS-App, die ausgewählte Dateien, Ordner und Regeln als **Sammlungen** zusammenfasst und jede Sammlung auf Knopfdruck oder per Zeitplan in ein **verschlüsseltes Disk-Image (DMG)** sichert – lokal, auf einen USB-Stick oder auf ein NAS (SMB/NFS). Sie läuft lokal, ohne Apple-Signierung, ohne Cloud.

- Konzept: [docs/concept.md](docs/concept.md)
- Umsetzungsplan: [docs/umsetzungsplan.md](docs/umsetzungsplan.md)
- Projektregeln: [CLAUDE.md](CLAUDE.md)
- Stand: [docs/arbeitsstand.md](docs/arbeitsstand.md)

## Voraussetzungen

Xcode 27 (Swift 6.4), macOS 27, Apple Silicon. Keine weiteren Abhängigkeiten.

## Bauen und prüfen

```bash
scripts/check.sh
```

Baut ausschließlich nach `.build/` im Projektordner. `scripts/clean.sh` entfernt diesen Ordner wieder.

## Installieren und Deinstallieren

Folgt in Phase I (`scripts/install.sh`, `scripts/uninstall.sh`). Die vollständige Liste dessen, was `uninstall.sh` entfernt, wird hier ergänzt.

## Lizenz

GPL-3.0, siehe [LICENSE](LICENSE).
