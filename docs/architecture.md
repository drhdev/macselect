# macselect – Architecture

Status: Gate G0, 01.12.2026. This document summarizes the contracts that are frozen after Wave 0. The code is authoritative. Changes go through the procedure in `docs/implementation-plan.md` §8 and are recorded in `docs/decisions.md`.

## 1. Modules and dependencies

```
MacselectModel ◀── MacselectPorts ◀── MacselectEngine
                        ▲   ▲               ▲
       Adapters ────────┘   │               │
  (Store, DiskImage,        │          MacselectUI ◀── App (composition root)
   FileSystem, Keychain,    │               ▲
   Destinations, Triggers)  └── MacselectTestSupport (tests and #Preview)

MacselectHelperProtocol ──▶ Model, Ports        (app client and helper)
```

| Module | Content | May import |
|---|---|---|
| `MacselectModel` | Pure value types: collection, tree, rules, action, destinations, triggers, resolution, run, history, manifest, errors. No side effects. | Foundation |
| `MacselectPorts` | Protocols for every side effect and the facades of the core logic, plus `AppPaths` and `SecretData`. | Model |
| `MacselectEngine` | Core logic: resolver, target tree, names, run pipeline, schedule. `SystemWallClock`. | Model, Ports |
| Adapters (`MacselectStore`, `MacselectDiskImage`, `MacselectFileSystem`, `MacselectKeychain`, `MacselectDestinations`, `MacselectTriggers`) | Real implementations of the ports. Know no other adapters. | Model, Ports, Apple SDKs |
| `MacselectHelperProtocol` | XPC contract with the root helper, constants, allowlist, later the client (`Client/`). | Model, Ports |
| `MacselectTestSupport` | Fakes for all ports, facade stubs, manual clock, test folders, sample collections. Does not import `Testing`. | Model, Ports |
| `MacselectUI` | SwiftUI interface. Default isolation `MainActor`. | Model, Ports, TestSupport (previews only, E6) |
| App, CLI, Helper (Xcode targets) | Composition root: wire the real adapters. | everything |

Package products: `MacselectKit` (everything, for the app), `MacselectCore` (without UI and test support, for the CLI and helper, E15), `MacselectTestSupport`.

## 2. Ports and facades

All ports are `Sendable`. Methods with side effects throw `MacselectError` (`throws(MacselectError)`). Fakes live in `MacselectTestSupport`.

### Ports (side effects)

| Port | File in `MacselectPorts/` | Real implementation | Fake |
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
| `PrivilegedFileReading` | `System/PrivilegedFileReading.swift` | C3 (client) | `FakePrivilegedFileReader` |
| `RunActivityAsserting` | `System/RunActivityAsserting.swift` | C1 (ProcessInfo); default `NoRunActivity` | `NoRunActivity` |

### Facades (core logic)

| Facade | File in `MacselectPorts/Facades/` | Implementation | Stub |
|---|---|---|---|
| `CollectionResolving`, `RuleSuggesting` | `CollectionResolving.swift` | A1 | `StubCollectionResolver`, `StubRuleSuggester` |
| `TreeEditing` | `TreeEditing.swift` | A2 | `StubTreeEditor` |
| `FileNameRendering`, `RetentionPlanning`, `TargetConstraintChecking` | `Naming.swift` | A2 | `StubFileNameRenderer`, `StubRetentionPlanner`, `StubConstraintChecker` |
| `RunExecuting` | `RunExecuting.swift` | B1 | `StubRunExecutor` |
| `ScheduleCalculating`, `TriggerCoordinating` | `Scheduling.swift` | B3 | `StubScheduleCalculator`, `RecordingTriggerCoordinator` |

### Cross-cutting

- `AppPaths` (`Environment/AppPaths.swift`): the only source of paths. `MACSELECT_HOME` overrides the root folder, dev builds use `macselect-dev`.
- `SecretData` (`Secrets/SecretData.swift`): passwords, never stored as `String`, never logged, `description` is `<secret>`. Passed to `hdiutil` only via stdin (`ProcessRequest.standardInput`).
- `ManifestCoding` (`MacselectModel`): the one date coding (ISO 8601 with fractional seconds) for the image manifest; the run pipeline writes and the restore window reads with it (E27).
- `MacselectError` (`MacselectModel/Errors/`): one error type for all module boundaries, with message, hint on what to do and technical detail. Texts in the model's String Catalog (English source, German translation).

## 3. Helper contract

- `HelperXPCProtocol` (`@objc`, `async`): `version()` and `copyAllowlisted(sourcePaths:targetPaths:intoMountedImage:)`; result as JSON `Data` (`HelperCopyResult`), E9.
- `HelperConstants`: Mach service `local.macselect.helper` or `.dev`, allowlist under `/Library/Application Support/macselect(-dev)/allowlist.json`, launchd plist `local.macselect.helper(.dev).plist`.
- `HelperAllowlist`: only exactly approved paths, no `..` components.

## 4. UI skeleton

- `ServiceContainer` (`Shell/`): all ports and facades as existentials, in the environment under `\.services`. The default value is the preview container (E12).
- `AppModel`: collections, selection, `RunState` per collection, settings, displayed error, `load()`.
- `EditorModel`: stored state of the two-pane editor (E11). Behavior in `EditorModel+Source.swift` (B4) and `EditorModel+Target.swift` (B5).
- `MainWindow`, `EditorSplitView`, `MacselectScenes` (main window, restore, history, settings, menu bar), `WindowID`.
- Docking points that packages B4–B7 replace (E10): `SidebarView`, `HeaderBar`, `MacselectCommands`, `RunProgressView(runState:)` (B6); `SourceBrowserView` (B4); `TargetTreeView`, `InspectorView` (B5); `HistoryView` (B6); `OnboardingView`, `SettingsView`, `MenuBarContent`, `MenuBarLabel`, `RestoreView` (B7).
- `DesignSystem/`: `Spacing`, `StatusLevel` (symbol, color and text), mappings for `EntryStatus` and `RunOutcome`, `CollectionColor.color`, `CollectionIcon`, `StatusBadge`, `Chip`, `OriginLine`.

## 5. Xcode project

- Targets `macselect` (app), `macselect-cli` (product `macselect`), `macselect-helper`; shared schemes with the same names.
- Debug: bundle IDs `local.macselect.app.dev`, `local.macselect.cli.dev`, `local.macselect.helper.dev`, display name "macselect Dev", signature "-". Release: without `.dev`, identity "macselect Local Signing".
- Bundle layout: `Contents/Helpers/macselect`, `Contents/Library/LaunchDaemons/macselect-helper` and the matching launchd plist (script phase, E14).
- `Config/App-Info.plist`: document type and UTType `local.macselect.collection` (`.macselect`), Services entry "Add to macselect", Bonjour services for SMB/NFS. Purpose strings in the build settings (English) and translated in `App/InfoPlist.xcstrings` (German).
- Open point: resource bundle of the model for the CLI and helper (E16).

## 6. Ownership and freezing

Path ownership per package: `docs/implementation-plan.md` §5 and §7. From Gate G0 on, only the coordinator changes:

- `Packages/MacselectKit/Package.swift`, `macselect.xcodeproj/`, `Config/`
- `MacselectModel/`, `MacselectPorts/`, `MacselectHelperProtocol/` (except `Client/`)
- `MacselectUI/Shell/`, `MacselectUI/DesignSystem/`
- all `Localizable.xcstrings` (packages report new keys, E13)
- `docs/status.md`

The placeholder files of the docking points belong to the respective package.

## 7. Conventions

- Swift 6, warnings as errors, `swift format` with `.swift-format`. One main type definition per file, files under ~400 lines.
- Concurrency via `async`/`await` and `actor`, in fakes `Synchronization.Mutex`. No completion handlers, no Combine.
- Tests with Swift Testing, one test suite per module in `Tests/<Module>Tests/`. File access only via `TestDirectory.with` (`$TMPDIR/macselect-test-<UUID>`, deleted afterwards). System tests (Stage 2) only with `MACSELECT_SYSTEM_TESTS=1` and the ledger, i.e. only in Phase T.
- UI texts via `Text(_:bundle: .module)` or `LocalizedStringResource(_:bundle: .macselectUI)`, English as key, German translation in the catalog.
- Logging with `os.Logger`, subsystem `local.macselect`, one category per module. Paths `privacy: .private`.
- Build: `swift build/test --scratch-path .build/swiftpm`, `xcodebuild … -derivedDataPath .build/xcode CODE_SIGNING_ALLOWED=NO`. Check: `scripts/check.sh`.
