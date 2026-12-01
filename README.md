# macselect

macselect is a macOS app that groups selected files, folders and rules into **collections** and backs up each collection at the push of a button or on a schedule into an **encrypted disk image (DMG)**: locally, to a USB drive or to a NAS (SMB/NFS). It runs locally, without Apple signing, without a cloud.

- Concept: [docs/concept.md](docs/concept.md)
- Implementation plan: [docs/implementation-plan.md](docs/implementation-plan.md)
- Project rules: [CLAUDE.md](CLAUDE.md)
- Status: [docs/status.md](docs/status.md)

## Requirements

Xcode 27 (Swift 6.4), macOS 27, Apple silicon. No other dependencies.

## Build and check

```bash
scripts/check.sh
```

Builds only into `.build/` inside the project folder. `scripts/clean.sh` removes that folder again.

## Install and uninstall

Done in Phase I with `scripts/build.sh`, `scripts/install.sh` and `scripts/uninstall.sh`, only at your explicit request. Every script supports `--help` and `--dry-run`. See [scripts/README.md](scripts/README.md) for the full list of what `uninstall.sh` removes and how the test environment (`scripts/test-env/`) works.

## License

GPL-3.0, see [LICENSE](LICENSE).
