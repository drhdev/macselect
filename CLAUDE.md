# macselect – project rules

These rules apply to every session and every subagent in this project. In case of conflict: this file > `docs/implementation-plan.md` > `docs/concept.md`.

## 1. Sources of truth

- **What** gets built: `docs/concept.md`
- **In which order, by whom, with which files**: `docs/implementation-plan.md`
- **Interfaces and modules**: `docs/architecture.md`
- **Decisions and contract changes**: `docs/decisions.md`
- **Status per work package**: `docs/status.md`
- **Test results**: `docs/test-log.md`

Nothing is built that is not assigned to a work package in the implementation plan. If something is missing, the plan is extended first.

## 2. Language

- The whole project is in **English**: documentation, commit messages, code, identifiers, comments, scripts and their output.
- Conversation with the user in the chat: **German**.
- UI texts: **English as the source language** in the String Catalogs (`Localizable.xcstrings`, `InfoPlist.xcstrings`), **German as the second language**. Every new key gets a German translation.

## 3. Technical standards

Platform: current Xcode (27.x) with its Swift toolchain (6.4), deployment target macOS 27, Apple silicon.

- **Swift 6 language mode** with complete concurrency checking. Warnings are errors.
- **Concurrency:** `async`/`await`, structured concurrency, `actor` for shared mutable state. `MacselectUI` and `App` use `MainActor` as default isolation. No Combine, no completion handlers in new APIs, no `DispatchQueue` except to bridge old C APIs (DiskArbitration, NetFS).
- **SwiftUI, current practice:**
  - State: `@Observable`, `@State`, `@Bindable`, `@Environment` instead of `ObservableObject`/`@Published`/`@StateObject`.
  - Building blocks: `NavigationSplitView`, `List`/`OutlineGroup`/`Table`, `.inspector`, `MenuBarExtra`, `Settings` scene, `commands`, `Transferable` with `.draggable`/`.dropDestination`, `#Preview`.
  - System look: standard controls and materials so the current system look (Liquid Glass) applies automatically; custom glass effects only sparingly.
  - AppKit only where SwiftUI offers nothing (e.g. the Services menu), wrapped in its own file.
- **Tests:** Swift Testing (`import Testing`, `@Test`, `#expect`, tags, traits). No XCTest for new tests.
- **Errors:** typed errors (`throws(MacselectError)`) at module boundaries, messages in plain language with a hint on what to do.
- **Logging:** `os.Logger` with subsystem `local.macselect` and one category per module. No `print`. Never log secrets (`privacy: .private` as default for paths).
- **Forbidden in production code:** `try!`, force unwrapping, `fatalError` except for real programmer errors, `@unchecked Sendable` without a justifying comment, `UserDefaults`/`@AppStorage` for domain data.
- **No third-party dependencies.** Only Apple SDKs and the Xcode toolchain. No Homebrew, npm or other installations.
- **Formatting:** `swift format` (from the toolchain) with the project configuration `.swift-format`.

## 3a. Resource-efficient code

macselect runs permanently in the menu bar. When idle it should use practically **0 % CPU, no wakeups and little memory**. Battery and fans must not notice it.

**Events instead of polling**
- No polling. React to events: DiskArbitration/`NSWorkspace` for volumes, `NWPathMonitor` for the network, `NSWorkspace.didWakeNotification` for wake, `DispatchSource`/FSEvents only where file changes really must be observed (and only while the window is visible).
- Schedules: exactly **one** timer for the next due date, not one timer per collection and no one-second tick. Timers always with tolerance (at least 10 % or ≥ 1 s) and ended immediately when no longer needed. For deferrable background work use `NSBackgroundActivityScheduler`.
- No permanent background observation while no collection has a matching trigger (e.g. reachability observation only if a NAS trigger exists).

**Priority and energy**
- Work at the right priority: UI `userInitiated`, scheduled runs and checksums `utility`, cleanup/retention `background` (`Task(priority:)`, `ProcessInfo.performActivity`).
- During a run, `ProcessInfo.beginActivity` with suitable options (prevents sleep only as long as needed), ended right afterwards. Do not prevent App Nap when idle.
- Start external processes (`hdiutil`) at low priority when the run was not started by the user.

**Memory and file I/O**
- **Stream** files, never load them fully into memory. This applies to SHA-256, copying and the manifest. Fixed buffer sizes (e.g. 1–4 MB).
- Walk directories with `FileManager.enumerator(at:includingPropertiesForKeys:options:)` and **prefetched** resource keys instead of querying attributes per file. Request only the keys that are needed.
- Cache resolver results and recompute only on change. The preview in the window is debounced (e.g. 300 ms) and cancelled when the input changes (check `Task` cancellation).
- Show large lists lazily (`List`/`LazyVStack`), never keep complete file trees in memory. The source browser loads only the visible folder.
- Do not preload images, thumbnails or Quick Look data. Symbols via SF Symbols.
- Copy via `copyfile(3)` (uses APFS clones where possible), not byte by byte in own code.

**SwiftUI efficiency**
- Cut `@Observable` types so views read only what they need. Lists get their own row models so one change does not recompute every row.
- No expensive computations in `body`. No `Environment` writes in frequently run paths.
- Stable identities (`id`) in `ForEach`/`List`, never indices as ID.
- Animations only where the concept intends them. Progress displays at most ~10 updates per second (throttle progress in the core, not in the view).

**Measure, don't guess**
- Phase T includes a measurement with Instruments (Time Profiler, SwiftUI, Allocations, Energy Log) or Activity Monitor → Energy. Targets: idle 0 % CPU and no regular wakeups; idle memory with the window closed < 50 MB; a 20 GB run without growing memory use.

## 3b. Standards for Mac apps

- **Apple Human Interface Guidelines (macOS)**: menu bar with all commands and shortcuts, never remap standard shortcuts (⌘, Settings, ⌘W, ⌘Z/⇧⌘Z, ⌘F, ⌘?), undo for every edit, context menus, drag and drop, restore window state, light/dark, system accent color, no custom rebuilds of window chrome.
- **Menu bar extra** per HIG: small template image (template image/SF Symbol), status via the symbol, no permanent animation, one click opens the menu.
- **Accessibility**: VoiceOver labels and values for all controls, full keyboard control, Dynamic Type/text size, respect Increase Contrast and Reduce Motion (`accessibilityReduceMotion`), never convey information by color alone.
- **Localization**: all texts via String Catalog, date, number and size formats via `FormatStyle` (`.formatted()`, `ByteCountFormatStyle`), never assembled by hand.
- **Swift API Design Guidelines** (swift.org): clear names at the call site, no abbreviations, protocols for capabilities with `-ing`/`-able`, prefer value types, `final` for classes without inheritance, access levels as narrow as possible (`private` > `internal` > `public`).
- **Data safety**: atomic writes (`.atomic`), never write into the app bundle, temporary files via `FileManager.url(for: .itemReplacementDirectory, …)` or `AppPaths`, file permissions `0600`/`0700` for configuration.
- **Process security**: Hardened Runtime without exception entitlements unless justified in `docs/decisions.md`. External programs only with an absolute path (`/usr/bin/hdiutil`) and an argument list, never through a shell.
- **Lifecycle**: clean termination (cancel or await running runs, detach images), crash safety by cleaning up orphaned temp images on the next launch.
- **Code organization**: one main type definition per file, files under ~400 lines, small composable views, extensions grouped by protocol, `// MARK:` for sections.

## 4. Architecture rules

- Module boundaries and dependency direction as in `docs/implementation-plan.md` section 3. No cycles, no new modules after Wave 0.
- **Every side effect goes through a port** (protocol in `MacselectPorts`). `MacselectEngine` and `MacselectUI` import no adapter and call no system API directly (no `FileManager`, `Process`, `Security`, `NetFS`, `DiskArbitration`, `SMAppService`).
- Real adapters are wired only in `App/`, `CLI/` and `Helper/` (composition root).
- All paths come from `AppPaths`. No code assembles `~/Library/...` itself.
- Passwords only as `SecretData`, only via stdin to `hdiutil`, never as an argument, in files or logs.

## 5. Way of working (waves, subagents, file ownership)

- Order strictly per the implementation plan: Wave 0 → (Wave 1 ∥ Wave 2) → Wave 3 → Phase T → Phase I. A wave starts only when the gate of the previous one is reached.
- Every work package writes **only to the paths assigned to it**. Frozen files (`Package.swift`, `project.pbxproj`, `Config/`, `MacselectModel`, `MacselectPorts`, `MacselectHelperProtocol` except `Client/`, `UI/Shell`, `UI/DesignSystem`, `Localizable.xcstrings`, `docs/status.md`) are changed only by the coordinator.
- If a package needs a contract change: **stop and report**, do not change it yourself. Procedure: implementation plan section 8. Breaking changes need the user's approval.
- Subagents work in their own Git worktree on branch `ap/<ID>` and use the brief template from the implementation plan.
- A package is done only when the Definition of Done (implementation plan section 12) is met.

## 6. Protecting the Mac during implementation

**Principle: the user's Mac is not a test lab.** Until Phase T is explicitly approved, code is only built and tested in isolation (Stage 0 and 1). Nothing is launched, installed, mounted or registered with the system.

**Allowed** during Waves 0–3:
- Read-only commands (`ls`, `cat`, `grep`, `man`, `git status/log/diff`, `xcodebuild -list`, `swift --version`).
- `scripts/check.sh` and `scripts/clean.sh`.
- `swift build`, `swift test` (Stage 1 only: fakes, file access only in `$TMPDIR/macselect-test-<UUID>`, deleted in teardown) in the package folder. Explicitly approved by the user on 01.12.2026 for the whole implementation. Stage 2 tests stay disabled until Phase T.
- `xcodebuild build` **only** with `-derivedDataPath .build/xcode` and `CODE_SIGNING_ALLOWED=NO`.
- Writing only inside the project folder and in own test folders `$TMPDIR/macselect-test-<UUID>` that the test deletes itself.
- Scripts from `scripts/` only with `--dry-run`.

**Forbidden** during Waves 0–3 (deny list):
- Launching the app, the CLI or the helper (`open`, calling directly from `.build/`, `swift run`, `xcodebuild test` against the app target, Xcode "Run").
- `hdiutil` (except `hdiutil help` / `man hdiutil`), `diskutil` with modifying subcommands, `mount`/`umount`, `mount_smbfs`, `mount_nfs`.
- `security` with `add-*`, `delete-*`, `import`, `create-*`, `set-*`, as well as creating certificates.
- `launchctl`, `sfltool`, `tccutil`, `lsregister`, `defaults write/delete`, `pluginkit`, `codesign` on anything outside `.build/`.
- `sudo` and anything that needs admin rights.
- Writing to `/Applications`, `/Library`, `~/Library` (except the toolchain caches Xcode/SwiftPM create themselves), `/usr/local`, `/etc`.
- Installing tools or packages.
- Network access to the NAS or other devices on the home network.

Anyone who needs an exception asks the user in the chat and waits for a clear yes. A yes applies only to exactly that step.

## 7. Testing (Phase T)

- Phase T starts **only after explicit approval by the user**, after Gate G3. Each step T1, T2, T3 and each hardware test is approved individually.
- Testing uses **dev builds** only (`local.macselect.app.dev`, `local.macselect.helper.dev`) with `MACSELECT_HOME` in a dedicated test folder. Real data (`~/Library/Application Support/macselect/`, real keychain items) is never touched.
- Keychain items in tests only with service prefix `local.macselect.test.<UUID>`. Volumes and images in tests are named `macselect-test-*`. On the USB drive and NAS only in the subfolder `macselect-test/`.
- **Ledger rule:** everything a test creates in the system is recorded in `MACSELECT_TEST_LEDGER` **before** it is created.
- **Sequence per test step:** `scripts/test-env/snapshot.sh` → test → `scripts/test-env/cleanup.sh` → `scripts/test-env/verify-clean.sh`. Cleanup always runs, also after failure or abort (shell `trap`, `defer` in test code).
- **Nothing is left behind.** If `verify-clean.sh` reports a difference, stop immediately, inform the user and continue only after a complete cleanup. The checkpoints are in implementation plan section 9.
- Unavoidable leftovers (e.g. an entry under System Settings → Notifications) are announced **before** the test and recorded in the test log.
- The user grants the admin password, Full Disk Access and approvals in System Settings personally. No permission dialogs are confirmed for them.
- Results of every step go into `docs/test-log.md`: date, step, result, bugs found, proof of "clean".

## 8. Installation (Phase I)

Creating the certificate, building the release, installing to `/Applications`, setting up the login item and root helper: only at the user's explicit request and only via the scripts in `scripts/`. `scripts/uninstall.sh` must be able to remove all of it again.

## 9. Git

- Repository: https://github.com/drhdev/macselect (remote `origin`), main branch `main` tracks `origin/main`. License: GPL-3.0 (`LICENSE`).
- **No push without an explicit instruction from the user.** Before every push, `scripts/check.sh` (all CI steps) green locally.
- Commit after every completed step so no state is lost.
- Wave 0 and merges: directly on `main` by the coordinator. Work packages: branch `ap/<ID>` in their own worktree, then merge and remove the worktree. Work package branches are not pushed.
- Before every commit on `main`: `scripts/check.sh` green.
- Commit messages in English with a meaningful description: first line with the package ID (`A1: Rules for newest n files`), then briefly what and why. **No Claude attribution**: no `Co-Authored-By`, no "Generated with" (disabled in `.claude/settings.json`).
- Never commit: secrets, certificates, `.build/`, `xcuserdata/`, test folders, ledger files, `.claude/settings.local.json`.

## 10. Context and sessions

- Compact early: target 25 % context usage (`CLAUDE_AUTOCOMPACT_PCT_OVERRIDE=25` in `.claude/settings.json`; takes effect from the next session, safer additionally via `export` in the shell before starting). The `/autocompact` command takes no percentage but a token window (at least 100k) or `auto`.
- So nothing is lost when compacting: update `docs/status.md` after every step and commit. The state in the repo is authoritative, not the conversation.
- Delegate work packages to subagents to keep the coordinator context small.
