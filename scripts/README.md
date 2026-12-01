# Scripts

All scripts are bash (`/bin/bash` 3.2 compatible) with `set -euo pipefail`, call system tools only by absolute path, never pass passwords as arguments, are idempotent and support `--help` and `--dry-run`. With `--dry-run` a script prints every system-changing command (`DRY-RUN: …`) and every read-only query it would make (`DRY-RUN (query, not run): …`) without running either, so a dry run neither changes nor reads system state. Shared helpers live in `lib/common.sh` and `test-env/lib/state.sh`.

**During Waves 0–3 only `check.sh`, `clean.sh` and `--dry-run` / `--help` may be run** (CLAUDE.md §6). The test environment scripts belong to Phase T, the installation scripts to Phase I, each only after the user's approval.

| Script | Phase | Purpose |
|---|---|---|
| `check.sh` | always | All CI steps (format lint, build, Stage 1 tests, Xcode build). |
| `clean.sh` | always | Deletes `.build/`. |
| `create-signing-cert.sh [--trust]` | I | Creates the self-signed code signing certificate "macselect Local Signing" in the login keychain (RSA 3072, 10 years, Code Signing EKU; the private key is usable by `codesign` only). Does nothing if it exists. Back it up afterwards (Keychain Access > Export). |
| `build.sh` | I | Release build into `.build/xcode`, then signs CLI, helper and app inside-out with "macselect Local Signing" (Hardened Runtime, no entitlements, no network timestamp) and verifies the signature. Aborts if the certificate is missing. |
| `install.sh [--helper]` | I | Checks bundle ID and signature, copies the build to `/Applications/macselect.app` (replaces an existing one), registers it with Launch Services; `--helper` calls `helper-install.sh`. The login item is switched on in the app (SMAppService). |
| `uninstall.sh [--keychain] [--data] [--yes]` | I | Removes everything again, see below. |
| `helper-install.sh`, `helper-uninstall.sh` | T3, I | Root helper via `/Library/LaunchDaemons` (work package C3). |
| `test-env/snapshot.sh [--force]` | T | Captures the state of every checkpoint (plan §9) into `.build/test-env/snapshot`. Only reads. |
| `test-env/run-system-tests.sh [--build-dev] [--filter <p>]` | T1 | Runs `swift test` with `MACSELECT_SYSTEM_TESTS=1`, a fresh ledger and `MACSELECT_HOME=$TMPDIR/macselect-test-<UUID>`; always runs `cleanup.sh` at the end (trap). `--build-dev` also builds the dev app and refuses any bundle ID other than `local.macselect.app.dev`. |
| `test-env/cleanup.sh [--ledger <file>]` | T | Processes the ledger in reverse, then sweeps all test leftovers. Exits non-zero if anything is left. |
| `test-env/verify-clean.sh` | T | Compares the current state with the snapshot per checkpoint, prints PASS / FAIL / MANUAL, writes `.build/test-env/verify-report.txt`, exits 1 on any difference. Only reads. |

## Test step sequence (Phase T)

```bash
scripts/test-env/snapshot.sh
scripts/test-env/run-system-tests.sh      # or a manual step (T2/T3); cleanup.sh runs at the end
scripts/test-env/cleanup.sh               # always, also after a failure or abort (idempotent)
scripts/test-env/verify-clean.sh          # proof of "clean" for docs/test-log.md
```

If `verify-clean.sh` reports a difference: stop, inform the user, clean up completely before testing on.

State lives in `.build/test-env/` (override with `MACSELECT_TEST_ENV_DIR`): `snapshot/`, `system-tests.ledger`, `archive/` (processed ledgers), `cleanup-report.txt`, `verify-report.txt`.

### Ledger format

JSON Lines, one object per thing a test creates, written **before** it is created: `{"kind": …, "identifier": …, "path": …}`.

| kind | identifier | path | cleanup |
|---|---|---|---|
| `image` | volume name | image file | detach every device of that image, delete the file (test location only) |
| `file`, `directory` | free text | absolute path | delete, only inside a `macselect-test*` location |
| `mount`, `volume` | free text | mount point | `diskutil unmount force`, only `macselect-test*` mount points |
| `keychain-generic-password` | `<service>/<account>` | empty | delete, only services `local.macselect.test.*` |
| `keychain-internet-password` | `<prefix>/<user>@<url>` | empty | delete by security domain and account, only prefixes `local.macselect.test.*` (E18) |
| `launchd`, `login-item` | job label | empty | `launchctl bootout gui/<uid>/<label>`, only `.dev` labels |
| `app` | bundle ID | app bundle | `lsregister -u` |

Unknown kinds and refused entries are reported and make `cleanup.sh` fail, so nothing is silently left behind.

### What cleanup.sh sweeps besides the ledger

Attached images from test folders or on `/Volumes/macselect-test*`; mounts containing `macselect-test`; `$TMPDIR/macselect-test-*` (TMPDIR and the Darwin user temp dir); keychain items whose service or security domain starts with `local.macselect.test.`; dev keychain items (`local.macselect.dev`) that were not in the snapshot; launchd jobs `local.macselect.*.dev` in the GUI session; the dev helper (`helper-uninstall.sh --dev`); dev app traces (`~/Library/Preferences/local.macselect.app.dev.plist`, `Saved Application State`, `Caches`, `HTTPStorages`, `WebKit`, `Application Support/macselect-dev`); Launch Services records of the dev app; `tccutil reset All` for `local.macselect.app.dev` and `local.macselect.cli.dev`; `~/Library/Developer/Xcode/DerivedData/macselect-*`.

Never touched by test scripts: release bundle IDs, the release keychain prefix `local.macselect`, `~/Library/Application Support/macselect/`, `/Applications/macselect.app`. `verify-clean.sh` checks that these are unchanged against the snapshot (keychain attributes and file metadata only; secrets and file contents are never read).

Known leftover that no script can remove: the "macselect Dev" entry under System Settings > Notifications. The SMAppService status ("not registered") is also checked by hand; `verify-clean.sh` prints both as MANUAL.

## What uninstall.sh removes

Always (if present):

- launchd jobs of `local.macselect.app` in the GUI session (login item)
- the root helper via `helper-uninstall.sh` (LaunchDaemon plist, allowlist folder `/Library/Application Support/macselect`)
- the Launch Services registration and `/Applications/macselect.app`
- privacy permissions: `tccutil reset All local.macselect.app` and `local.macselect.cli`
- `~/Library/Preferences/local.macselect.app.plist`, `~/Library/Caches/local.macselect.app`, `~/Library/Saved Application State/local.macselect.app.savedState`, `~/Library/HTTPStorages/local.macselect.app`, `~/Library/WebKit/local.macselect.app`

Optional, each after a confirmation (`--keychain`, `--data`, or asked interactively):

- keychain: image passwords (service `local.macselect.image-password`) and share credentials (security domain `local.macselect`). Cannot be undone.
- data: `~/Library/Application Support/macselect` is moved to the Trash.

Kept: your backup images, dev/test items, and the signing certificate "macselect Local Signing" (delete it in Keychain Access if no longer needed). A login item entry that System Settings still shows disappears with the app or can be switched off there.
