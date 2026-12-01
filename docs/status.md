# Status

Maintained by the coordinator only. Status: open · in progress · done · merged.

## Wave 0 – Foundation and contracts

| Step | Content | Status | Note |
|---|---|---|---|
| W0.1 | Repository and tools | done | check.sh, clean.sh, .swift-format, doc skeleton |
| W0.2 | Swift package `MacselectKit` | done | 12 modules + test targets |
| W0.3 | Xcode project | done | 3 targets, shared schemes, Dev/Release configuration, Info.plist with UTType and Services, embedding of CLI and helper; all three build (`CODE_SIGNING_ALLOWED=NO`) |
| W0.4 | Data model | done | 18 Stage 1 tests green |
| W0.5 | Ports | done | 22 ports + 9 facades, helper XPC contract, `SystemWallClock` |
| W0.6 | Test support | done | Fakes for all ports, facade stubs, `SampleCollections`, 48 tests green |
| W0.7 | UI skeleton | done | `ServiceContainer`, `AppModel`, `RunState`, `EditorModel`, main window and scenes, DesignSystem, placeholders at all docking points, catalogs EN/DE, 56 tests green |
| W0.8 | Architecture document, Gate G0 | done | `docs/architecture.md`, `scripts/check.sh` green |
| – | Project language English | done | Docs, code, scripts and commits in English; UI catalogs with English source and German translation (E17) |

## Wave 1 and 2

| Package | Status | Branch | Note |
|---|---|---|---|
| A1 Resolver | in progress | ap/A1 | |
| A2 Target tree and names | in progress | ap/A2 | |
| A3 Store | in progress | ap/A3 | |
| A4 Disk image adapter | in progress | ap/A4 | |
| A5 File system adapter | in progress | ap/A5 | |
| A6 Keychain | merged | ap/A6 | KeychainSecretStore (generic/internet passwords, prefix per E18) + PasswordAssistant; 46 Stage 1 tests, 2 Stage 2 disabled |
| B1 Run pipeline | in progress | ap/B1 | |
| B2 Destinations | open | | |
| B3 Triggers | open | | |
| B4 Editor: source | open | | |
| B5 Editor: target and inspector | open | | |
| B6 Window frame | open | | |
| B7 Assistant and secondary windows | open | | |

## Wave 3

| Package | Status | Branch | Note |
|---|---|---|---|
| C1 Composition root | open | | |
| C2 CLI, Shortcuts, Services | open | | |
| C3 Root helper | open | | |
| C4 Scripts | open | | |

## Gates

| Gate | Status |
|---|---|
| G0 Contracts frozen | reached (01.12.2026) |
| G2 Everything built, Stage 1 green | open |
| G3 App complete, never launched | open |
