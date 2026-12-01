# macselect – Implementation Plan

As of: 01.12.2026 · Basis: [concept.md](concept.md) · Binding rules: [CLAUDE.md](../CLAUDE.md)

This plan defines **in which order** macselect is built, **who** (which work package or which subagent) owns **which files**, and **when** testing happens. It is cut so that

1. all **contracts** (data model, interfaces, project scaffold) are created first and are frozen afterwards,
2. all further work packages only program against these contracts and can therefore run **in parallel** without blocking each other or touching the same files,
3. **nothing is tried out on the Mac before the app is fully implemented.** Testing happens only in test phase T, after explicit approval, with complete cleanup.

---

## 1. Overview

```
Wave 0   Foundation & contracts        sequential, 1 agent (coordinator)
   │      Gate G0: contracts frozen
   ▼
Wave 1   Core logic & system adapters  A1 … A6 parallel ┐ both waves depend only on Wave 0
Wave 2   Run, destinations, triggers, UI  B1 … B7 parallel ┘ and may run at the same time
   │      Gate G2: everything built, Stage 1 tests green
   ▼
Wave 3   Integration & scripts         C1 … C4 parallel (separate folders)
   │      G3 review: gaps found in the concept comparison
   ▼
Wave 3b  Concept gaps                  W3b.0 (coordinator), then D1 … D5 parallel
   │      Gate G3: app complete, never launched → approval by you
   ▼
Phase T  Testing on the Mac            T1 → T2 → T3, each with cleanup + proof
   │
   ▼
Phase I  Installation                  only on explicit request
```

**Scope of version 1.0:** concept phases 1–5 in full (collections, two-pane editor, rules, DMG action incl. continuous sparsebundle, local/USB/SMB/NFS destinations, all triggers, menu bar, restore, Services menu, CLI, Shortcuts, root helper). Concept phase 6 (certificate encryption, ZIP, rsync) is **not** part of 1.0. The data model leaves room for it, though (extensible `ActionType` enumeration).

## 2. Clarifications relative to the concept

These decisions remove the "or" passages in the concept so that nothing has to be rebuilt later:

| Topic | Decision | Reason |
|---|---|---|
| Menu bar agent | **A single app process** with `MenuBarExtra` + windows. It stays in the menu bar after the windows are closed and becomes a login item via `SMAppService.mainApp`. There is no separate agent app. | fewer targets, fewer leftovers in the system, no IPC between app and agent |
| Phase 0 spike | **Dropped.** Open points are implemented **in both variants**. The root helper gets `SMAppService.daemon` *and* an installation script. Which variant becomes the default is decided by test T3. | no experiments on the Mac before implementation |
| Dependencies | **No third-party packages.** Only Apple SDKs and the Xcode toolchain (incl. `swift format`). The CLI parses its arguments itself. | buildable offline, nothing to install |
| Bundle IDs | Release `local.macselect.app`, Debug/Test `local.macselect.app.dev` (name “macselect Dev”). Helper `local.macselect.helper(.dev)`. | test builds are cleanly separated from the later real program and removable without leftovers |
| Settings | Exclusively `settings.json` under the app folder, **no** `UserDefaults`/`@AppStorage` for domain data. | everything in one place, testable, redirectable via environment variable |
| App folder | `AppPaths` is injected. The environment variable `MACSELECT_HOME` redirects all paths (tests). Without the variable, debug builds use `~/Library/Application Support/macselect-dev/`. | tests never touch real data |
| Project file | Xcode project with **folder-synchronized groups**. Almost all code lives in a local Swift package. Only Wave 0 changes `project.pbxproj`. | no merge conflicts in the project file with parallel agents |

## 3. Target structure of the repository

```
macselect/
├── CLAUDE.md                     project rules (binding)
├── README.md
├── .gitignore  .swift-format
├── macselect.xcodeproj           only Wave 0 changes this file
├── App/                          Xcode target “macselect”: composition root, InfoPlist.xcstrings,
│                                 Assets, Localizable.xcstrings, App Intents
├── CLI/                          Xcode target “macselect-cli” (embedded in the app)
├── Helper/                       Xcode target “macselect-helper”
├── Config/                       App Info.plist, launchd plists (Release/Dev); frozen like the project
├── Packages/MacselectKit/
│   ├── Package.swift             only Wave 0 changes this file
│   ├── Sources/
│   │   ├── MacselectModel/       data model (W0.4)
│   │   ├── MacselectPorts/       interfaces for all side effects (W0.5)
│   │   ├── MacselectTestSupport/ fakes for all ports (W0.6)
│   │   ├── MacselectEngine/      pure logic, only against ports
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
│   │   ├── MacselectHelperProtocol/ W0.5 (XPC contract), client in C3
│   │   └── MacselectUI/
│   │       ├── Shell/  DesignSystem/   W0.7
│   │       ├── Editor/Source/          B4
│   │       ├── Editor/Target/  Inspector/  B5
│   │       ├── Frame/  History/  Run/  B6
│   │       └── Onboarding/  Settings/  MenuBar/  Restore/  B7
│   └── Tests/<Module>Tests/      one per module, subfolders as above
├── scripts/                      check.sh, clean.sh (W0.1); build/install/test-env (C4)
└── docs/                         concept.md, implementation-plan.md, architecture.md,
                                  decisions.md, status.md, test-log.md
```

**Dependency direction of the modules (no cycles, set by W0):**

```
MacselectModel ◀── MacselectPorts ◀── MacselectEngine
                        ▲   ▲               ▲
       Adapters ────────┘   │               │
  (Store, DiskImage,        │          MacselectUI ◀── App (composition root)
   FileSystem, Keychain,    │               ▲
   Destinations, Triggers)  └── MacselectTestSupport (tests & #Preview only)
```

- The **engine** and the **UI** know only `Model` and `Ports`, never a concrete adapter.
- Only `App/`, `CLI/` and `Helper/` wire up the real adapters (composition root).
- Adapters know no other adapters. If they need something else, it goes through a port.

## 4. Wave 0 – Foundation & contracts (sequential)

One agent (the coordinator) works through W0.1–W0.8 one after another. Afterwards **model, ports, module boundaries, project files and UI scaffold are frozen** (Gate G0). Wave 0 programs the contracts completely, not just as stubs, because all later packages depend on them.

### W0.1 Repository & tools
- The repo already exists (`origin` = github.com/drhdev/macselect, `main`); `.gitignore` is present and is extended as needed. `.swift-format` (4 spaces, line length 120).
- `scripts/check.sh`: runs, in order, `swift format lint --strict --recursive`, `swift build`, `swift test` (Stage 1 only) and `xcodebuild build` (all three targets, `-derivedDataPath .build/xcode`, `CODE_SIGNING_ALLOWED=NO`). Any error stops the script with exit code ≠ 0.
- `scripts/clean.sh`: deletes `.build/` and nothing else.
- Creates `.build/.metadata_never_index` so that Spotlight does not index the build products.
- Creates `docs/decisions.md` (decision log), `docs/status.md` (status per work package) and `README.md` (short).

### W0.2 Swift package `MacselectKit`
- `Package.swift` with the `swift-tools-version` of the installed toolchain (6.4), platform macOS 27, **all** modules from section 3 and one test target each.
- Swift settings for all targets: Swift 6 language mode, warnings as errors (`.treatAllWarnings(as: .error)`).
- `MacselectUI` gets `defaultIsolation(MainActor.self)`. The other modules remain `nonisolated`.
- Each module contains a placeholder file so that it compiles. **No new modules** are added later.

### W0.3 Xcode project
- `macselect.xcodeproj` (current project format, folder-synchronized groups `App/`, `CLI/`, `Helper/`), local package `Packages/MacselectKit` included.
- Targets:
  - **macselect** (app, SwiftUI lifecycle) embeds the CLI under `Contents/Helpers/macselect` and the helper along with its plist under `Contents/Library/LaunchDaemons/`.
  - **macselect-cli** (command-line tool)
  - **macselect-helper** (command-line tool, LaunchDaemon)
- Configurations: Debug (`.dev` bundle IDs, name “macselect Dev”) and Release.
- Settings: Hardened Runtime on, App Sandbox off, deployment target macOS 27, Swift 6, warnings as errors.
- Info.plist:
  - `LSApplicationCategoryType`, UTType declaration `local.macselect.collection` (extension `.macselect`), `NSServices` entry “Add to macselect”
  - Purpose strings for privacy prompts in English and German
- Signing: Debug “Sign to Run Locally”, Release with identity “macselect Local Signing”. During implementation, builds always use `CODE_SIGNING_ALLOWED=NO`.

### W0.4 Data model `MacselectModel` (complete)
All types as `struct`/`enum`, `Codable`, `Sendable`, `Hashable`, without side effects:
- `Collection` (id, name, symbol, color, layout.rootDrop, tree, action, destinations, triggers, passwordRef, lastSourceLocation), `schemaVersion = 1` with migration hook.
- `TreeNode` (`folder` | `item` | `rule`) with stable `NodeID`.
- `SourceRef` (path with `~` placeholder, optional bookmark data).
- `Rule` (pattern glob/regex, selection `newest(n)`/`all`/`modifiedWithin(days)`, sorting, recursive, `maxAgeDays`), `ExcludePattern`.
- `Action` (`ActionType`: `encryptedDMG`; mode `newImageEachRun`/`continuousSparsebundle`; `fullImageEveryWeeks`; `fileNameTemplate`; `compression` auto/on/off; `verify` off/quick/full; `askPasswordEachRun`).
- `Destination` (`localFolder`, `removableVolume(uuid, subfolder, ejectAfterRun)`, `networkShare(url, protocol smb/nfs, credentialRef)`) with `Retention` (`keepLast(n)`, `keepOnlyLatest`, `keepAll`).
- `Trigger` (`manual`, `schedule(weekday/day, time, catchUp)`, `volumeMount(uuid)`, `shareReachable(maxAgeDays)`, `atLogin`).
- `AppSettings`, `PasswordRef` (`default` | `collection(id)` + version), `RunRecord`, `RunPhase`, `RunProgress`, `RunOutcome`, `ResolvedEntry`, `EntryStatus` (`ok`, `missing`, `noAccess`, `needsFullDiskAccess`, `needsRoot`, `systemProtected`, `stale(days)`), `Manifest`/`ManifestEntry`.
- `MacselectError` as a domain error enumeration with localized, action-oriented messages (`LocalizedStringResource`).
- Stage 1 tests: Codable round trip, sample file from concept §8 as fixture, migration hook.

### W0.5 Interfaces `MacselectPorts` (complete)
One protocol for **every** side effect (`Sendable`, async, `throws(MacselectError)` where sensible). The table also defines who implements what:

| Port | Purpose | Real implementation |
|---|---|---|
| `AppPaths` (struct) | all directories, redirectable via `MACSELECT_HOME` | W0.5 |
| `FileSystemReading` | list directory (incl. hidden files), attributes, readability, root/SIP detection | A5 |
| `FileCopying` | copying with metadata, SHA-256 while copying | A5 |
| `BookmarkResolving` | create/resolve bookmark, detect “moved” | A5 |
| `VolumeInfoProviding` | free space, file system type (FAT32/exFAT/APFS), internal/external | A5 |
| `PermissionChecking` | Full Disk Access granted? | A5 |
| `ProcessRunning` | start program, stdin data, cancellation | A4 |
| `DiskImageServicing` | create, attach, detach, convert, verify, chpass, compact, info | A4 |
| `SecretStoring` | read, write, delete passwords and credentials (configurable prefix) | A6 |
| `CollectionStoring` / `SettingsStoring` / `HistoryStoring` | persistence | A3 |
| `DestinationResolving` → `DestinationSession` | provide destination (mount), check space, write `.partial`, rename, retention, release/eject | B2 |
| `NetworkDiscovering` | find NAS via Bonjour | B2 |
| `ReachabilityObserving` | reachability of a host as `AsyncStream` | B2 |
| `VolumeObserving` | mount/unmount events with volume UUID as `AsyncStream` | B2 |
| `WallClock` | current time, wait until a point in time | engine (default), fake |
| `SystemEventObserving` | wake, login | B3 |
| `LoginItemManaging` | login item on/off/status | B3 |
| `Notifying` | notifications | C1 |
| `PrivilegedFileReading` | copy root files into the image via the helper, helper status/installation | C3 |

Domain facades implemented in the engine (protocols here so that UI and agents can work in parallel):

| Facade | Implementation |
|---|---|
| `CollectionResolving` (collection → `ResolvedCollection` with target paths, status, totals) | A1 |
| `RuleSuggesting` (similar file names → rule suggestion) | A1 |
| `TreeEditing` (pure transformations of the target tree, conflict detection) | A2 |
| `FileNameRendering`, `RetentionPlanning`, `TargetConstraintChecking` (FAT32/size) | A2 |
| `RunExecuting` (start run → `AsyncStream<RunProgress>`, cancellation, queue per collection) | B1 |
| `ScheduleCalculating`, `TriggerCoordinating` | B3 |

`MacselectHelperProtocol`: `@objc` XPC protocol (Mach service name, methods `copyAllowlisted(paths:intoMountedImage:)`, `version()`), format of the allowlist `allowlist.json`.

Style example (binding for all ports):

```swift
public protocol DiskImageServicing: Sendable {
    func create(_ request: CreateImageRequest, password: SecretData) async throws(MacselectError) -> URL
    func attach(_ image: URL, password: SecretData) async throws(MacselectError) -> MountedImage
    func detach(_ mounted: MountedImage, force: Bool) async throws(MacselectError)
    // convert, verify, changePassword, compact, info …
}
```

`SecretData` is a dedicated type that never reveals passwords via `description`, logs or `Codable`.

### W0.6 Test support `MacselectTestSupport`
For each port a fake that keeps everything in memory: in-memory file system with timestamps, recording `ProcessRunning`, in-memory keychain, manually controllable clock, controllable `AsyncStream` sources for volumes/network. In addition, `ServiceContainer.preview` with sample collections (Enpass case, dotfiles, large collection) for `#Preview` and tests, as well as `TestDirectory`, a helper that creates its own folder under `$TMPDIR/macselect-test-<UUID>` and guarantees its deletion in teardown.

### W0.7 UI scaffold `MacselectUI/Shell` + `DesignSystem`
- `ServiceContainer`: all ports and facades as existentials, injected via `@Environment`.
- `AppModel` (`@Observable`, `@MainActor`): collection list, selection, run states.
- `EditorModel` (`@Observable`): **stored state only** (source location, source selection, target selection, highlights, filter, undo manager). Behavior comes later in separate extension files of packages B4/B5.
- Main window with `NavigationSplitView`, empty placeholder views at all docking points (source, destination, inspector, header, history, assistant, settings, menu bar, restore), scenes `WindowGroup`, `Settings`, `MenuBarExtra`.
- `DesignSystem`: spacing, status colors + symbols (ok/warning/error always with symbol and text), collection symbols/colors, reusable building blocks (status badge, chip, origin line).
- `Localizable.xcstrings` (English as source language, German).

### W0.8 Architecture document & Gate G0
- `docs/architecture.md`: modules, public interfaces (generated from or summarized from the code), ownership (section 7), conventions.
- `scripts/check.sh` green. Commit “Wave 0: Contracts”.
- **Frozen from now on:** `Package.swift`, `project.pbxproj`, `MacselectModel`, `MacselectPorts`, `MacselectHelperProtocol`, `Shell/`, `DesignSystem/`. Changes only via the procedure in section 8.

## 5. Waves 1 and 2 – parallel work packages

All packages depend **only on Wave 0**. Waves 1 and 2 are merely a prioritization: with enough capacity, all 13 packages run at the same time. At most 6–7 concurrent agents are recommended so that merging stays manageable. Each package tests its logic with the fakes from W0.6 (Stage 1). Real system calls are only checked in Phase T.

### Wave 1 – Core logic & system adapters

| ID | Package | Owns (writes only here) | Deliverables |
|---|---|---|---|
| **A1** | Resolver | `Engine/Resolver/`, `Tests/MacselectEngineTests/Resolver/` | `CollectionResolving`: fixed files/folders (recursive, exclude patterns), rules (glob/regex, newest n, modified within X days, sorting, recursive), status per entry incl. root/FDA/SIP, freshness warnings, totals, deterministic order, target paths according to tree and `rootDrop`. `RuleSuggesting`: detects file families (`Name_Date.ext`). |
| **A2** | Target tree & names | `Engine/Tree/`, `Engine/Naming/` + tests | `TreeEditing`: add, create folder, rename, move, remove, “Reassign” as pure value transformations (undoable), conflict detection with suggestion `config (ssh)`. `FileNameRendering` (`{collection}`, `{date:…}`, `{counter}`, `{host}`, sanitizing invalid characters). `RetentionPlanning` (only files created by macselect, recognizable by naming scheme + xattr marker). `TargetConstraintChecking` (FAT32 4 GB, space requirement incl. reserve). |
| **A3** | Store | `MacselectStore/` + tests | `CollectionStoring` (one JSON file per collection, atomic writes, `~` placeholder), `SettingsStoring`, `HistoryStoring` (JSON Lines per collection, rotation), export/import `.macselect`, schema migration, protection against corrupt files (backup copy instead of overwriting). Works exclusively under `AppPaths`. |
| **A4** | Disk image adapter | `MacselectDiskImage/` + tests | `SystemProcessRunner` (`Process`, async, cancellation, stdin pipe), `HdiutilDiskImageService`: builds argument lists for create (SPARSE/SPARSEBUNDLE, AES-256, APFS, `-stdinpass`), attach (`-nobrowse -mountrandom -plist`), detach (`-force` on cancellation), convert (ULFO/LZFSE or UDRO without compression), verify, chpass, compact, info. Parses `-plist` output. Maps errors to `MacselectError`. **Stage 1 tests only with recording runner and fixture output.** |
| **A5** | File system adapter | `MacselectFileSystem/` + tests | `FileSystemReading` (URL resource values, hidden files, root/SIP detection), `FileCopying` (`copyfile(3)` with metadata, xattr, ACL, tags; streaming SHA-256 with CryptoKit), `BookmarkResolving`, `VolumeInfoProviding` (`statfs`, available capacity), `PermissionChecking` (FDA heuristic via protected probe paths, read-only). Stage 1 tests exclusively in `TestDirectory`. |
| **A6** | Keychain | `MacselectKeychain/` + tests | `SecretStoring` via the Security framework (generic passwords for DMG passwords with version, internet passwords for SMB), configurable service prefix (tests: `local.macselect.test.<UUID>`), password generator, strength estimation. Stage 1 tests only for generator, strength and query construction. Real keychain access only in T1. |

### Wave 2 – Run, destinations, triggers, interface

| ID | Package | Owns | Deliverables |
|---|---|---|---|
| **B1** | Run pipeline | `Engine/Run/`, `Engine/Manifest/` + tests | `RunExecuting` according to concept 7.3 for both modes: pre-check → create sparse image → mount → copy along target tree (root entries via `PrivilegedFileReading`) → `manifest.json` + `README.txt` → unmount → convert → verify → per destination `.partial` + checksum + rename → retention → clean up. Continuous mode: mount sparsebundle at the destination, sync differences, optional periodic full DMG. Direct build on a fast local destination. Progress with phases and remaining time. **Cancellation and errors demonstrably leave nothing behind** (cleanup chain, tested with fakes). One queue per collection (actor). Writes `RunRecord`. |
| **B2** | Destinations | `MacselectDestinations/` + tests | `DestinationResolving` for local folder, removable drive (DiskArbitration: UUID → mount, eject) and network share (NetFS for `smb://` and `nfs://`, credentials via `SecretStoring`, shares mounted by macselect are unmounted again). `NetworkDiscovering` (`NWBrowser`, `_smb._tcp`), `ReachabilityObserving` (`NWPathMonitor` + connection probe), `VolumeObserving` (DiskArbitration callbacks → `AsyncStream`). Stage 1 tests only for pure parts (URL construction, state logic). |
| **B3** | Triggers | `Engine/Schedule/`, `MacselectTriggers/` + tests | `ScheduleCalculating` (next date, missed runs, daylight saving changes), `TriggerCoordinating` (schedule, volume UUID, NAS reachable + “at least every X days”, at login; debouncing; handoff to `RunExecuting`), `SystemEventObserving` (`NSWorkspace` wake/mount notifications), `LoginItemManaging` (`SMAppService.mainApp`, registration **only** on explicit user action). |
| **B4** | Editor: source | `UI/Editor/Source/`, `EditorModel+Source.swift` | Mini Finder on the left: list/columns, path bar, back/forward, tabs, hidden files (`⌘⇧.`), “Go to Folder” (`⌘⇧G`) with autocompletion, locations/favorites, markers ● for included entries, 🔒 for root, Quick Look (`quickLookPreview`), filter bar with live highlighting, “Turn Filter into Rule →”, dragging as `Transferable`. Strictly read-only. |
| **B5** | Editor: destination & inspector | `UI/Editor/Target/`, `UI/Inspector/`, `EditorModel+Target.swift` | DMG tree (`List`/`OutlineGroup`), custom folders (`⌘⇧N`), inline renaming in the row, reordering via drag & drop, origin lines, rule result + status, conflict hints, footer with totals, dropping from the left (`dropDestination`), `⌘→`/`⌘←`, mutual highlighting, “Reassign…”, rule suggestion banner. Inspector (`.inspector`) with rule sentence editor and exclude patterns. Undo/redo via `TreeEditing`. |
| **B6** | Window frame | `UI/Frame/`, `UI/History/`, `UI/Run/` | Sidebar (collections with symbol/color, locations), header chips Where/When/History with popovers (destination picker with discovered NAS/drives, schedule editor, retention, password choice per collection), “Back Up Now”, progress display with phases and cancel, history view, toolbar, keyboard shortcuts and menu commands (`commands`), split side by side/stacked. |
| **B7** | Assistant & secondary windows | `UI/Onboarding/`, `UI/Settings/`, `UI/MenuBar/`, `UI/Restore/` | Setup assistant (4 steps incl. suggestion cards and password with strength meter/generator), settings (default password, notifications, login item, root helper status, FDA hint with direct link), menu bar content (status per collection, start, “Back Up All Now”), restore (open DMG → manifest → search → “Show in Finder”/“Restore”). |

All UI packages (B4–B7) deliver a `#Preview` with `ServiceContainer.preview` for every view, VoiceOver labels, full keyboard operation and texts in the String Catalog. They implement no domain logic but call facades.

**Gate G2:** all 13 packages merged, `scripts/check.sh` green, `docs/status.md` updated.

## 6. Wave 3 – Integration & scripts

The four packages own separate folders and run in parallel.

| ID | Package | Owns | Deliverables |
|---|---|---|---|
| **C1** | Composition root | `App/` (except `App/Intents/`) | Wiring of all real adapters in the `ServiceContainer`, lifecycle (close windows → menu bar stays, switch activation policy), `Notifying` via UserNotifications, FDA detection + direct link, central error presentation, `Logger` per subsystem, evaluation of `MACSELECT_HOME` and test prefix for the keychain. |
| **C2** | CLI, Shortcuts, Services | `CLI/`, `App/Intents/`, `UI/Services/` | `macselect run|list|preview <collection>` (own argument parsing, exit codes, `--json`), App Intents “Back Up Collection” + `AppEntity` for collections, Services menu provider “Add to macselect”, dropping files onto the menu bar icon. |
| **C3** | Root helper | `Helper/`, client in `MacselectHelperProtocol/Client/` | XPC listener with code signing requirement check of the caller, check of the root-owned `allowlist.json`, copying **only** into an image mounted by macselect (checked via image info), no shell, no other commands. launchd plist in the bundle. Both installation paths: `SMAppService.daemon` and `scripts/helper-install.sh`/`helper-uninstall.sh`. Client adapter `PrivilegedFileReading`. |
| **C4** | Build, installation & test environment scripts | `scripts/` (except `check.sh`, `clean.sh`) | `build.sh` (Release, signing with local certificate, aborts if it is missing), `create-signing-cert.sh`, `install.sh`, `uninstall.sh` (removes app, login item, helper, optionally keychain entries and data after confirmation, TCC reset), `test-env/snapshot.sh`, `test-env/run-system-tests.sh`, `test-env/cleanup.sh`, `test-env/verify-clean.sh` (see section 9). All scripts are idempotent and support `--dry-run`. **None of them is executed in Wave 3, except with `--dry-run`.** |

**Gate G3:** `scripts/check.sh` green, code review of the overall state (`/code-review`), comparison with the concept (every feature from concept phases 1–5 is assigned to a package and implemented), `docs/status.md` complete. **The app has never been launched up to this point.** Then you decide whether Phase T begins.

### Wave 3b – Concept gaps (added 01.12.2026)

The G3 concept comparison found 18 features of concept phases 1–5 that no package covered (list in `status.md`, decision E29). Wave 3b closes them before G3 is checked again. The model already holds every needed field (`symbol`, `color`, `Action.mode`, `fullImageEveryWeeks`, `fileNameTemplate`, `compression`, `verification`, `Layout.rootDrop`, `defaultMaxAgeDays`, removable `subfolder`) and `SecretStoring` already addresses every password version, so no port or model change is planned.

**W3b.0 (coordinator, on `main`, before D1–D5):** additive stored properties `EditorModel.activePane` (source/target), `sourceSearchText`, `sourceSearchResults`, `isSearchingSource` and `unapprovedRootFiles` in `UI/Shell/EditorModel.swift`; status rows for D1–D5. Afterwards the packages run in parallel. New catalog keys are entered by the coordinator after each merge (E13).

| ID | Package | Owns (writes only here) | Deliverables (gap numbers from `status.md`) |
|---|---|---|---|
| **D1** | Collection options | new `UI/Frame/Options/`, `UI/Frame/HeaderBar.swift`, `HeaderModel.swift`, `WherePopover.swift`, `DestinationRow.swift`, `AddDestinationSection.swift`, `Tests/MacselectUITests/Frame/Options/` | “Options…” per collection (concept 6.1 principle 4): image mode single DMG / continuous sparse bundle with “full image every n weeks” (2); file name template with placeholder list and live example via `FileNameRendering` (3); compression and verification level (3); `Layout.rootDrop` (4). Editable subfolder of a removable-drive destination (14). All edits undoable. |
| **D2** | Sidebar, menu commands, errors | `UI/Frame/SidebarView.swift`, `SidebarCollectionRow.swift`, `SidebarLocation.swift`, `MacselectCommands.swift`, new `UI/Frame/Sidebar/`, `UI/Run/`, `UI/History/` + tests | Symbol and color picker per collection (9); dropping files and folders onto a sidebar row adds them to that collection (10); every editor command in the menu bar with its shortcut: New Folder ⇧⌘N, Rename, Reassign…, Show in Source ⌘←/⌘→, Go to Folder ⇧⌘G, Show Hidden Files ⇧⌘., Quick Look, New Tab ⌘T (6); “Try Again” on a failed run in the progress and history views (18). |
| **D3** | Editor completion | `UI/Editor/`, `UI/Inspector/`, `EditorModel+*.swift` + tests | One-time notice when an entry dropped into the tree needs root and the helper has not approved it yet, with a link to Settings → Privileges (1); search field in the source toolbar, searching the visible folder and its subfolders through `FileSystemReading`, debounced, cancellable, result count capped (13); ⌥-drag of a folder into the tree creates a rule from the active filter (16); active pane with subtly colored header, `Tab` switches between source and target (17, uses `activePane` from W3b.0). |
| **D4** | Restore, settings, templates | `UI/Restore/`, `UI/Settings/`, `UI/Onboarding/` + tests | Restore tries the entered password, then all stored default password versions newest first, then the collection's own password when the manifest names the collection (5); “Include macselect's Configuration…” adds the collections and settings folders from `AppPaths` (not temporary files, logs or passwords) to a chosen collection with one click (8); the full template list of concept 4.2 (11); default freshness warning (`defaultMaxAgeDays`) in Settings → General (15, UI part). |
| **D5** | Engine and integration | `Engine/Resolver/`, `App/`, `CLI/` + tests | Resolver uses `defaultMaxAgeDays` for rules without their own `maxAgeDays`, passed in through its initializer, wired in app and CLI (15); opening a `.macselect` file from the Finder imports it and selects it (`application(_:open:)`, document type already in `Config/App-Info.plist`) (7); CLI error texts localized by finding the model resource bundle through the enclosing app bundle (12, E16). If this needs a `project.pbxproj` change: stop and report. |

**Gate G3 (again):** all of D1–D5 merged, `scripts/check.sh` green, `/code-review` of the Wave 3b changes, concept comparison without gaps, `docs/status.md` complete. The app has still never been launched. Then you decide whether Phase T begins.

## 7. File ownership (conflict freedom)

- Each package writes **only** to the paths in the “Owns” column and to its own test folders.
- Files needed by several packages are frozen and belong to the coordinator: `Package.swift`, `project.pbxproj`, `Model/`, `Ports/`, `HelperProtocol/` (without `Client/`), `Shell/`, `DesignSystem/`, `Localizable.xcstrings` (in the UI module: new keys are created automatically during the build from `String(localized:)`/`Text`. The coordinator maintains translations after merging).
- Only the coordinator maintains `docs/status.md`. Each package supplies its status text in its completion report.

## 8. Working with subagents

**Coordinator** (main session): carries out Wave 0, starts the packages, merges, runs `scripts/check.sh` after every merge and maintains `status.md` and `decisions.md`.

**Procedure per package**
1. The subagent starts with its own Git worktree (branch `ap/<ID>`, e.g. `ap/A1`) on the current `main`.
2. It reads `CLAUDE.md`, this plan (its row), `docs/architecture.md` and the ports it needs.
3. It implements, writes Stage 1 tests and runs `scripts/check.sh` in its worktree.
4. It commits to its branch and reports: result, open points, status text.
5. The coordinator merges (fast-forward or merge), runs `check.sh` on `main` and removes the worktree.

**Brief template for a subagent**
```
Work package <ID> – <Name> from docs/implementation-plan.md.
First read CLAUDE.md, docs/implementation-plan.md (section <ID>) and docs/architecture.md.
You write exclusively in: <paths>.
You implement: <ports/facades>. You use: <ports> (only via protocols, fakes from MacselectTestSupport).
Done when: Definition of Done from CLAUDE.md met, scripts/check.sh green.
Forbidden: launching the app, system commands from the deny list in CLAUDE.md, changing files outside your paths,
changing frozen contracts. If you need a contract change: stop and report.
```

**Contract change** (when a package finds that a port or model type is not sufficient):
1. The package stops and reports the required change with its reasoning.
2. The coordinator decides, records it in `decisions.md`, changes the contract on `main` and adjusts the fakes.
3. Running packages adopt the new `main` (rebase). Only additive changes (new fields with a default value, new methods with a default implementation) are allowed without asking. Breaking changes need your approval.

**Merge order** in Waves 1/2: first packages without UI (A1–A6, B1–B3), then UI (B4–B7), because UI packages benefit from pure logic in previews. Within these groups, in order of completion.

## 9. Test stages

| Stage | What | When allowed | Touches the system? |
|---|---|---|---|
| **0 – Build** | `swift build`, `xcodebuild build` with `-derivedDataPath .build/xcode` and `CODE_SIGNING_ALLOWED=NO` | always | no (only `.build/` in the project) |
| **1 – Isolated tests** | `swift test` with fakes; file access only in `TestDirectory` under `$TMPDIR`, deleted in teardown | always (part of `check.sh`) | no |
| **2 – System integration** | real `hdiutil` images, real keychain (test prefix), real copying with metadata, sparsebundle | **Phase T only**, after approval | yes, with Ledger and cleanup |
| **3 – App & hardware** | launch the app in test mode, USB stick, NAS (SMB/NFS), login item, root helper, Full Disk Access | **Phase T only**, after approval, step by step | yes, with Ledger and cleanup |

Stage 2 tests are marked in code with `@Test(.tags(.system), .enabled(if: SystemTests.isEnabled))`. `SystemTests.isEnabled` is only true if `MACSELECT_SYSTEM_TESTS=1` **and** `MACSELECT_TEST_LEDGER` are set. Only `scripts/test-env/run-system-tests.sh` does that. `check.sh` never sets either.

**Ledger principle:** Every test that creates something in the system (image, mounted volume, keychain entry, mount, login item, file outside the test folder) records it in the Ledger file **before** creating it (JSON Lines: kind, identifier, path). `cleanup.sh` processes the Ledger in reverse, regardless of whether the test succeeded, was cancelled or crashed.

**Proof of “clean”:** `snapshot.sh` captures the initial state before each test step, `verify-clean.sh` compares afterwards:

| Checkpoint | Check |
|---|---|
| Mounted images | `hdiutil info`: no images from test folders, no volumes `macselect-test*` |
| Network mounts | `mount`: no test shares |
| Temporary files | no `$TMPDIR/macselect-test-*` |
| Keychain | no entries with service prefix `local.macselect.test.` (checked individually according to the Ledger) |
| launchd / login items | `launchctl print gui/<uid>` without `local.macselect.*.dev`; `SMAppService` status “not registered”; no `/Library/LaunchDaemons/local.macselect.helper.dev.plist` |
| App traces of the dev ID | no `~/Library/Preferences/local.macselect.app.dev.plist`, `Saved Application State`, `Caches`, `HTTPStorages`, `WebKit` for the dev ID; no `~/Library/Application Support/macselect-dev/` |
| Launch Services | dev app unregistered via `lsregister -u` |
| Privacy permissions | `tccutil reset All local.macselect.app.dev` executed |
| Xcode | no `~/Library/Developer/Xcode/DerivedData/macselect-*` (everything lives in `.build/`) |
| Real data | `~/Library/Application Support/macselect/` and real keychain entries unchanged (checksum or existence comparison) |

Known leftover that cannot be removed by script: an entry for the dev app under *System Settings → Notifications*, if real notifications are tested in T2/T3. This is announced beforehand and noted in the test log.

## 10. Phase T – Testing (only after your approval)

Each step: obtain approval → `snapshot.sh` → test → `cleanup.sh` → `verify-clean.sh` → result in `docs/test-log.md`. If cleanup fails, work **stops immediately** and is reported; no further testing.

| Step | Content | Needs from you |
|---|---|---|
| **T1** System integration (Stage 2, automated) | `run-system-tests.sh`: create/mount/convert/verify images/change password, sparsebundle sync, copying with metadata + checksums, keychain with test prefix, complete run into a local test destination, cancellation in the middle of a run → nothing remains | approval |
| **T2** App in test mode | Launch the dev build with `MACSELECT_HOME=$TMPDIR/macselect-test-<UUID>`. Walk through the usability goals from concept 6.3: assistant, first collection < 1 minute, editor, rules, preview, run, history, restore, menu bar. Errors are noted, fixed after cleanup, then tested again. | approval, possibly watching along |
| **T3** Hardware, network, permissions | individually and one after another: USB stick (your test stick, subfolder `macselect-test/`), NAS SMB and NFS (test folder on the Synology), triggers on plug-in/reachability, login item on/off, Full Disk Access, root helper via `SMAppService.daemon` and via the script (decision on which path becomes the default → `decisions.md`) | test stick, NAS test share, admin password (you enter it yourself), FDA permission (you grant it yourself) |

### T1F – Fixes after T1 run 1 (added 01.12.2026, E30)

| ID | Package | Owns (writes only here) | Deliverables |
|---|---|---|---|
| **T1F** | T1 fixes | `MacselectDiskImage/` + tests, `scripts/test-env/`, `MacselectTestSupport/Environment/` (shared ledger writer), the Stage 2 test files and new `Tests/MacselectIntegrationTests/` | (1) `convert` of an encrypted image works with the passphrase via stdin only (check `man hdiutil`; macOS 27 deprecates `convert -format`, decide and record whether `diskutil image` is used instead); (2) `cleanup.sh` treats `tccutil` "no such bundle identifier" as nothing to reset, and unregisters missing bundles with `lsregister -u <path>`; (3) one ledger writer for all Stage 2 tests that appends safely under concurrent tests (lock or `O_APPEND` single write); (4) Stage 2 tests: sparse bundle sync, copying with metadata and checksums, a complete run into a local test destination, cancellation in the middle of a run leaving nothing behind. Never runs `hdiutil` itself; the coordinator runs T1 again after the user's approval. |

### T1G – Fixes after T1 run 2 (added 01.12.2026, E32)

| ID | Package | Owns (writes only here) | Deliverables |
|---|---|---|---|
| **T1G** | T1 fixes 2 | `MacselectFileSystem/Writing/` + tests, `MacselectDiskImage/HdiutilErrorMapping.swift` + tests | (1) `LocalFileWriter` never creates `.TemporaryItems` on a mounted image: same-folder hidden temporary file + `rename(2)` when the target is not on the volume of the temporary directory; Stage 1 tests. (2) `HdiutilErrorMapping` recognizes authentication, no space, file exists and no such file in English and in the current language via Foundation's POSIX error descriptions; Stage 1 tests with German texts as observed (`Authentifizierungsfehler`). The coordinator runs T1 again after the user's approval. |

## 11. Phase I – Installation (only on explicit request)

Only once T1–T3 have passed and you want it:
1. `create-signing-cert.sh`: create the local certificate “macselect Local Signing” (deliberately permanent).
2. `build.sh`: build and sign the Release.
3. `install.sh`: to `/Applications`, optionally login item and root helper.
4. You grant Full Disk Access yourself in System Settings.

`uninstall.sh` removes everything again. The list of what it removes is in `README.md`.

## 12. Definition of Done (for every package)

- [ ] Only own paths changed. No frozen file changed, except via the procedure in section 8.
- [ ] `scripts/check.sh` green: formatting, building without warnings, Stage 1 tests.
- [ ] Every public interface with `///` documentation. Domain logic with Stage 1 tests (normal case, edge cases, error cases).
- [ ] No `print`, no `try!`, no force unwrapping outside of tests, no `@unchecked Sendable` without a justifying comment.
- [ ] No passwords in logs, error messages, argument lists or files.
- [ ] UI: `#Preview` present, texts localizable, VoiceOver labels, keyboard operable, light/dark checked in the preview.
- [ ] System calls only in adapter modules. Their real tests are marked as Stage 2 and disabled.
- [ ] No system command from the deny list in `CLAUDE.md` executed.
- [ ] Resource rules from `CLAUDE.md` 3a followed: no polling, timers with tolerance, appropriate priority, files streamed, lists lazy, progress throttled.
- [ ] Mac standards from `CLAUDE.md` 3b followed (HIG, accessibility, `FormatStyle`, atomic writes, Swift API Design Guidelines).
- [ ] Commit on `ap/<ID>` with a meaningful English message, without Claude attribution. No push. Status text to the coordinator.

## 13. Mapping concept → package (completeness check)

| Concept | Package(s) |
|---|---|
| 4.1 Collections, Save As/export/import | W0.4, A3, B6 |
| 4.2 Adding (drag & drop, Services, menu bar, templates) | B4, B5, C2, B7, D2, D4 |
| 4.3 Entry types, rules | W0.4, A1, B5 |
| 4.4 Preview, freshness warnings | A1, B5, D4, D5 |
| 4.5 DMG action, file name, retention, structure, metadata | A2, A4, A5, B1, D1 |
| 4.6 Triggers | B2, B3 |
| 4.7 Log, notifications, menu bar status | A3, B6, B7, C1 |
| 6.0 Two-pane editor | W0.7, B4, B5, D3 |
| 6.1–6.2 Design, ForkLift look and feel | W0.7, B4–B7 |
| 6.3 Assistant, rule suggestion, progress | B7, A1, B5, B6 |
| 6.4 Menu bar | B7, C2 |
| 7.1.1 Operation without Apple signing | W0.3, C4, Phase I |
| 7.3 Flow of a run | B1 |
| 7.4 Bookmarks | A5, B5 |
| 7.5 Destinations | B2 |
| 7.7 Security | W0.5 (`SecretData`), A4, A6, B1, C3 |
| 12.1 Local installation | W0.5 (`AppPaths`), A3 |
| 12.2 Large collections, sparsebundle | B1, A2, A4 |
| 12.3 Password model | W0.4, A6, B6, B7 |
| 12.4 SMB/NFS | B2, B6 |
| 12.5 Root files | A1, C3, B7, D3 |
| Restore | B7, D4 |
| CLI, Shortcuts | C2, D5 |
| 6.1 Design principles (options, “Try Again”), sidebar symbol/color | B6, D1, D2 |
| 12.1 App configuration in a collection | D4 |
| Opening `.macselect` from the Finder | A3, D5 |
