# Test log

Results of Phase T (CLAUDE.md §7). One entry per run: date, step, result, bugs found, proof of "clean".

## 01.12.2026 – T1 system integration, run 1

**Approval:** user, 01.12.2026 ("Ja, T1 starten").
**Sequence:** `snapshot.sh` → `run-system-tests.sh` (cleanup.sh ran automatically) → `verify-clean.sh`.

### Result: failed, testing stopped

Stage 1: all suites green. Stage 2:

| Test | Result |
|---|---|
| Keychain: image password round trip, network credential round trip (prefix `local.macselect.test.<UUID>`) | passed |
| SystemProcessRunner: stdin reaches the process | passed |
| Volume observer, workspace observer, volume info, permission check, login item status (read only) | passed |
| Helper: refuses a plain folder, mount inspector refuses the boot volume | passed |
| Helper: installed helper answers with the current version | failed, expected: belongs to T3, no helper installed |
| hdiutil: create → attach → write → detach → convert → verify → change password | **failed at `convert`**: `hdiutil: convert canceled (exit code 1)`, plus a deprecation warning for `hdiutil convert -format` |

### Bugs found

1. **Convert of an encrypted image fails** (`HdiutilArguments.convert`). Likely cause: the encrypted source and the encrypted destination each need the passphrase, but stdin carries it only once. This blocks every new-image run (final compressed DMG). macOS 27 also marks `hdiutil convert -format` as deprecated in favor of `diskutil image create from`.
2. **cleanup.sh reports a false failure**: `tccutil reset All <id>` exits with OSStatus -10814 when the bundle ID was never registered, and the script counts that as a failure. The ledger is therefore kept.
3. **Ledger entries can be lost**: the two keychain tests append concurrently (`seekToEnd` + `write` without a lock); the entry of the generic image password is missing from the ledger. The item itself was deleted by the test (keychain checkpoint passed).
4. **T1 coverage incomplete**: there are no Stage 2 tests for sparsebundle sync, copying with metadata and checksums, a complete run into a local test destination, and cancellation in the middle of a run (implementation plan §10, T1).

### Proof of "clean" (verify-clean.sh)

Passed: mounted images, network mounts, temporary files, keychain, launchd, dev app traces, privacy permissions, Xcode DerivedData, real data unchanged.
Failed:
- **Ledger**: unprocessed ledger kept because of bug 2. All its entries (test home, two image files, the image, one keychain item) are verifiably gone.
- **Launch Services**: 24 registrations of `macselect.app` dev builds in removed agent worktrees (`.claude/worktrees/agent-*/.build/xcode/...`). They were already in the snapshot, so they come from the Stage 0 builds of Waves 0–3, not from T1.

Manual checkpoints: no login item and no notification entry expected (nothing was launched or registered).

## 01.12.2026 – Cleanup after T1 run 1 and fix package T1F

- 24 stale Launch Services records of dev builds in removed worktrees unregistered with `lsregister -u <path>` (user approved "Ja, aufräumen + beheben").
- T1F merged: encrypted final image built with `attach -readonly` + `create -srcfolder` instead of `convert` (E31); `cleanup.sh` treats unregistered IDs in `tccutil` as nothing to reset and unregisters with `lsregister -u`; shared `TestLedger` with atomic appends; new Stage 2 tests for sparse bundles, copying with metadata and checksums, a complete run and cancellation. Not run yet.
- `cleanup.sh` (fixed) processed and archived the kept ledger. Its warning "Could not unregister …/.build/xcode/…/macselect.app" (-10814) only means the build was not registered.

**Proof of "clean" (verify-clean.sh):** CLEAN, every checkpoint passed: mounted images, network mounts, temporary files, keychain, launchd, dev app traces, Launch Services, privacy permissions, Xcode DerivedData, real data unchanged, ledger processed and archived. Manual: no login item and no notification entry expected, nothing was launched or registered.

## 01.12.2026 – T1 system integration, run 2

**Approval:** user, 01.12.2026 ("Ja, T1 erneut"). Mac on AC power. Fresh snapshot (`snapshot.sh --force`).

### Result: failed (2 bugs), system clean

Passed (Stage 2): keychain round trips, process stdin, read-only observers, helper refusals, hdiutil create → attach → detach → final image (attach + `create -srcfolder`) → verify → change password → verify with the new password, sparse bundle across attachments with compact, copying 9 MiB into an encrypted image with permissions/dates/xattrs and SHA-256, continuous sparse bundle runs, cancellation in the middle of a run leaves nothing behind. Stage 1 all green.

Failed:
1. **Complete new-image run** (`RunSystemTests.newImageRunLandsVerifiedAtTheDestination`): the run ends with `diskImageFailed(operation: "convert", detail: "hdiutil: create failed - Vorgang abgebrochen (exit code 1)")`. The same `create -srcfolder` call succeeds in the hdiutil test with one small file; in the run the volume also holds the copied tree and the manifest. "Abgebrochen" (user canceled) suggests hdiutil asked for something interactively (likely authorization for files it cannot read, e.g. root-owned volume metadata such as `.fseventsd`). Cause not yet confirmed.
2. **Wrong password not recognized on a German system**: `verify` with a wrong passphrase ends as `verificationFailed` instead of `passwordIncorrect`, because `HdiutilErrorMapping` matches English hdiutil messages ("authentication error") and hdiutil prints localized text. The same affects every message-based mapping (no space, file exists, no such file).
3. Expected: helper version test (T3, no helper installed).

### Proof of "clean" (verify-clean.sh)

CLEAN, every checkpoint passed: mounted images, network mounts, temporary files, keychain (2 ledger items checked individually), launchd, dev app traces, Launch Services, privacy permissions, Xcode DerivedData, real data unchanged, ledger processed and archived. Manual: no login item and no notification entry expected.

## 01.12.2026 – T1 diagnosis after run 2

**Approval:** user, 01.12.2026 ("Ja, Diagnose"). Every experiment in `$TMPDIR/macselect-test-<UUID>`, recorded in the ledger first, followed by `cleanup.sh` and `verify-clean.sh` (CLEAN after each).

1. A manual replay (create, attach, copy with `cp -Rp`, write manifest, detach, attach read-only, `create -srcfolder` with and without `-anyowners -noatomic`, with and without encryption) succeeded. Folders with mode 0700 also succeed.
2. The full-run test alone (`--filter newImageRunLandsVerifiedAtTheDestination`) fails the same way, so it is not interference between parallel tests.
3. System log: `authd` "Failed to authorize right 'system.privilege.admin' by client '/usr/bin/hdiutil' … (-60006)"; SecurityAgent was started for about 10 seconds. A password dialog may have been visible; nobody confirmed it.
4. A temporary listing (not committed) showed the cause at the volume root: `d-wx--x--t root wheel .TemporaryItems`. It is created when `LocalFileWriter` writes the manifest and README atomically through `itemReplacementDirectory` on the image volume. `man hdiutil`: `create -srcfolder` "prompts for authentication if it detects an unreadable file".
5. `verify` with a wrong passphrase prints `hdiutil: verify failed - Authentifizierungsfehler`: only the error text is localized, `LANG=C LC_ALL=C` does not change it, `-AppleLanguages` is not accepted.

**Proof of "clean":** verify-clean.sh CLEAN after every experiment.

## 01.12.2026 – T1 system integration, run 3

**Approval:** user, 01.12.2026 ("Ja, T1 Lauf 3"). Mac on AC power. Fresh snapshot (`snapshot.sh --force`). Code at 1cbbcbd (T1G merged).

### Result: passed (apart from the expected helper test)

Stage 1 all green. Stage 2 passed: keychain round trips, process stdin, read-only observers, helper refusals, hdiutil create → attach → detach → final image → verify → change password → **wrong password recognized as `passwordIncorrect` on the German system** → verify with the new password, wrong password leaves nothing attached, sparse bundle across attachments, copying into an encrypted image, **complete new-image run lands verified at the destination**, continuous sparse bundle runs, cancellation leaves nothing behind. No administrator prompt.

Expected failure: `installedHelperAnswersWithTheCurrentVersion` (belongs to T3, no helper installed).

### Proof of "clean" (verify-clean.sh)

Every checkpoint passed except **Network mounts**: `//enrico@syndyn02._smb._tcp.local./tm_mbpm2` on `/Volumes/.timemachine/…` (smbfs, nobrowse). This is the system's own Time Machine backup to the NAS, which started during the run (`tmutil status`: `Running = 1`, client `com.apple.backupd`). macselect tests mount no shares; it was left untouched. Everything else: mounted images, temporary files, keychain (2 ledger items checked individually), launchd, dev app traces, Launch Services, privacy permissions, Xcode DerivedData, real data unchanged, ledger processed and archived. Manual: no login item and no notification entry expected.
