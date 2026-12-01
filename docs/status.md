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
| W0.9 | Contract changes after G2 (E27) | done | All 9 items of E27; `TargetConstraintChecking.problems` takes `fileName:`; `noDestinations` replaces `destinationUnreachable` for an empty list; manifest dates ISO 8601 only; `matches` default is `false`; tabs keep their place and history; check.sh green |
| – | Project language English | done | Docs, code, scripts and commits in English; UI catalogs with English source and German translation (E17) |

## Wave 1 and 2

| Package | Status | Branch | Note |
|---|---|---|---|
| A1 Resolver | merged | ap/A1 | CollectionResolver + RuleSuggester, 45 Stage 1 tests. Open: no EntryStatus for "moved – accept?" (concept 7.4); 2 s result cache |
| A2 Target tree and names | merged | ap/A2 | TreeEditor, FileNameRenderer/Sanitizer, RetentionPlanner, TargetConstraintChecker; 81 Stage 1 tests. Open: error cases (E22) |
| A3 Store | merged | ap/A3 | File{Collection,Settings,History}Store via FileSystemReading/FileWriting; quarantine, migration with .bak, JSONL rotation; 42 Stage 1 tests |
| A4 Disk image adapter | merged | ap/A4 | SystemProcessRunner + HdiutilDiskImageService, 29 Stage 1 tests, 4 Stage 2 disabled. Open: verify needs password (contract change pending) |
| A5 File system adapter | merged | ap/A5 | Reader, Writer, Copier (copyfile + streaming SHA-256), bookmarks, volumes, FDA check (E23); 57 Stage 1 tests, 2 Stage 2 disabled |
| A6 Keychain | merged | ap/A6 | KeychainSecretStore (generic/internet passwords, prefix per E18) + PasswordAssistant; 46 Stage 1 tests, 2 Stage 2 disabled |
| B1 Run pipeline | merged | ap/B1 | RunExecutor with per-collection queue, new-image and continuous modes, cleanup chain, manifest/README; 61 Stage 1 test cases. Integration notes in E24 |
| B2 Destinations | merged | main | Local, removable and network destinations; see E26 |
| B3 Triggers | merged | ap/B3 | ScheduleCalculator (DST, month end, catch-up), TriggerCoordinator (one timer, debouncing, observation only with matching trigger), WorkspaceEventObserver, LoginItemManager; 36 + 7 tests (2 Stage 2 disabled). See E25 |
| B4 Editor: source | merged | main | Source browser, tabs, filter, Go to Folder; 66 catalog keys added. Open: tab order/history per tab and filter scope need EditorModel props, multi-row drag, glob case sensitivity vs. A1 |
| B5 Editor: target and inspector | merged | main | Target tree, inspector with rule sentence editor, undo via TreeEditing, debounced resolve. Integration: `EditorModel+Target.swift` moved from Shell to Editor, B4/B5 highlight logic unified, Show in Source uses `navigateSource`. Open: menu commands for ⇧⌘N, ⌘→, ⌘←, Rename (B6); sidebar edits reach the editor only on selection change |
| B6 Window frame | merged | main | Sidebar, header chips Where/When/History, Back Up Now with progress, history window, menu commands. Integration: sidebar locations use `navigateSource`. Open: menu items for B5 actions (New Folder, Add, Show in Source, Rename) need service access from `Commands`; drag onto sidebar collections; own collection password fixed at version 1 (E24); NFS drops the user name; models published via focused values because the Shell is frozen |
| B7 Assistant and secondary windows | merged | main | Setup assistant, settings, menu bar, restore window. Integration: run start goes through `AppModel.startRun` (B6), Shell injects `AppModel` into the menu bar label. Open: shared manifest date coding with B1 (contract), restore creates its target folder via `FileWriting.createDirectory`; Phase T: Show in Finder in `-nobrowse` mounts, Full Disk Access deep link on macOS 27 |

## Wave 3

| Package | Status | Branch | Note |
|---|---|---|---|
| C1 Composition root | merged | main | All real adapters wired; run resolver without cache; mount root below AppPaths; keychain prefix by bundle ID, test prefix with MACSELECT_HOME; ObservedRunExecutor (waits for launch cleanup, notifications incl. passwordMissing, automatic runs mirrored into RunState, cancel on quit, max 30 s); pre-mounted volume filter for triggers (E26); activation policy follows windows. Coordinator added `App/Localizable.xcstrings` (7 notification keys). C3 helper client and the openWindow hook for a notification click were added at G3 (8a35950). Open: no test target for App logic |
| C2 CLI, Shortcuts, Services | merged | ap/C2 (8934562) | CLI `list`/`preview`/`run` with `--json`, `--password-stdin` and exit codes (0/1/2/64/66/75/130); Shortcuts action "Back Up Collection"; Services menu "Add to macselect" and drop on the menu bar icon. Coordinator wired the AppDelegate hooks, `AppModel.openEditor` (so added items reach the open editor and its undo), the helper client in the CLI, the catalogs (incl. new `App/AppShortcuts.xcstrings`, `App/de.lproj/ServicesMenu.strings`). Lock between CLI and app added at G3 (E28). Open for T: CLI shows English error texts unless `MacselectKit_MacselectModel.bundle` is copied next to it (E16, pbxproj); `CLI/Core` is tested through a symlink instead of its own target; the menu bar drop overlay is a workaround and needs checking in Phase T. |
| C3 Root helper | merged | ap/C3 (8537188) | Caller pinning by leaf certificate hash (cdhash for ad-hoc in-bundle builds), root-owned allowlist, image checks on the open descriptor, XPC client wired in `App/CompositionRoot.swift`. Open for G3/T: policy files sit under `Client/` (only write path); helper has no Info.plist, so an unsigned build rejects every caller; images must be sparse and mounted `-nobrowse`; script install and SMAppService share one label, use only one; helper needs Full Disk Access granted by the user. |
| C4 Scripts | merged | main | build.sh, create-signing-cert.sh, install.sh, uninstall.sh, test-env (snapshot, run-system-tests, cleanup, verify-clean), shared lib; all with --help/--dry-run, only dry-run executed; snapshot/verify-clean never run. Open: C3 helper scripts must accept `--dev`/`--dry-run`; signing identifiers vs. C3 caller requirement; login item via SMAppService and notification entry are MANUAL checkpoints; parsers (lsregister, dump-keychain) verified only in T1 |

## Wave 3b – Concept gaps

| Package | Status | Branch | Note |
|---|---|---|---|
| W3b.0 Coordinator prep | done | main | `EditorModel`: `activePane`, source search state, `unapprovedRootFiles` (all additive) |
| D1 Collection options | merged | ap/D1 (c24fc7b) | Options… sheet in the header (image type incl. full image every n weeks, file name template with placeholder menu and live example, compression, check, top-level placement), editable drive subfolder in Where; undoable via updateCollection; 25 tests. Open: template error reason English only (engine); duplicate drive+folder not checked; host name in example is a placeholder |
| D2 Sidebar, menu commands, errors | merged | ap/D2 (71eb306) | Symbol/color popover per collection (undoable), drop onto sidebar rows via CollectionSourceAdder, all editor commands in the menu bar incl. a Go menu (⌘→ = Add to Collection, Show in Target ⌥⌘→, Quick Look ⌘Y, Show History moved to ⇧⌘H), Try Again in progress and history views. Coordinator gave the Go menu its own key `menu.go` ("Gehe zu"). Open for T: ⌘←/⌘→ may be taken from text fields |
| D3 Editor completion | merged | ap/D3 (a78be84) | Source search (debounced, cancellable, 500 matches / 5000 folders), ⌥-drag folder → rule from filter, root-file notice with Open Settings, active pane tint + Tab switching (lists only); toolbar/footer shortcuts left to the D2 menu, Quick Look binding published; 19 tests. Open: allowlist not queryable (notice for every added root file, not for root files inside added folders); Settings opens without selecting Privileges; no ⌘F; Tab/⌥ behavior to verify in Phase T |
| D4 Restore, settings, templates | merged | ap/D4 (bf59f33) | Restore tries the entered password, then all default and own collection password versions (collection recognized by file name before mounting); "Include macselect's Configuration…" in Settings → General (collections folder and settings file only); full template list of concept 4.2 incl. app settings picker; default freshness warning setting. Open: own passwords not tried for renamed images; `{host}` matched as wildcard via `{date}` (check in T); restore picker may not accept `.sparsebundle` |
| D5 Engine and integration | merged | ap/D5 (ef479ad) | Resolver uses `defaultMaxAgeDays` through an init provider (part of the cache key), wired in app and CLI; `.macselect` from the Finder imported via `CollectionDocumentOpener`, selected, main window shown (no undo: `AppModel.importCollection` is internal); CLI error texts localized from the app's `Contents/Resources` model bundle with English fallback (`ErrorTextSpec` mirrors the model texts, tests catch drift). Open for T: double window on cold launch, German CLI texts in the installed bundle |

## Phase T

| Step | Status | Note |
|---|---|---|
| T1 System integration | run 1 failed (01.12.2026); system verified clean afterwards | 4 bugs, see test log; stale Launch Services records removed; fixed by T1F; run 2 (01.12.2026) failed with 2 bugs (final image in a full run canceled by hdiutil; German hdiutil messages not mapped), system clean; diagnosis found the causes (root-owned `.TemporaryItems` from atomic writes, localized hdiutil texts), fix package T1G (E32); **run 3 (01.12.2026) passed** apart from the expected helper test (T3); verify-clean only flagged the system's own Time Machine SMB mount, left untouched |
| T1F Fixes after T1 run 1 | merged | ap/T1F (c31aa75): attach + create instead of convert (E31), cleanup.sh tccutil/lsregister, shared TestLedger, Stage 2 tests for sparse bundle, copy with metadata, complete run, cancellation. Risks for run 2: `create -srcfolder` with `-anyowners`/`-noatomic` untested, `compact` may fail on battery, cancellation timing depends on copy speed |
| T1G Fixes after T1 run 2 | merged | ap/T1G (0587247): atomic writes through a hidden file in the target folder (no `.TemporaryItems`), hdiutil errors matched in English, German and the process language (E32). Risk for run 3: a crash mid-write leaves a hidden `.*.tmp` next to the target |

## Gates

| Gate | Status |
|---|---|
| G0 Contracts frozen | reached (01.12.2026) |
| G2 Everything built, Stage 1 green | reached (01.12.2026): all 13 packages merged, check.sh green |
| G3 App complete, never launched | reached (01.12.2026): Wave 3b (D1–D5) merged, check.sh green; review of Wave 3b found 11 issues, all fixed in G3b (affd571, merged 2f2ff83); concept comparison: all 18 gaps below are covered by D1–D5. Phase T only after the user's approval |

## G3 concept comparison (01.12.2026)

About 60 features of concept phases 1–5 were implemented at the first check. The 18 gaps below were closed in Wave 3b (D1: 2, 3, 4, 14; D2: 6, 9, 10, 18; D3: 1, 13, 16, 17; D4: 5, 8, 11; D5: 7, 12, 15). Remaining items are Phase T checks, listed in the package rows and below.

| # | Gap | Concept area |
|---|---|---|
| 1 | One-time admin notice when a root file is dragged in (approval itself is in Settings → Privileges since G3) | root helper |
| 2 | No UI for the continuous sparse bundle mode and `fullImageEveryWeeks` | image format |
| 3 | No UI for file name template, compression and verification level | collection settings |
| 4 | No UI for the `Layout.rootDrop` option | target tree |
| 5 | Restore tries only the current default password, not older versions or the collection's own password | restore |
| 6 | Editor commands missing from the menu bar; ⇧⌘G and ⇧⌘. shortcuts missing there | HIG / commands |
| 7 | Opening a `.macselect` file from the Finder is not handled | import/export |
| 8 | No one-click "add macselect's own configuration to a collection" | templates |
| 9 | No symbol/color picker per collection | sidebar |
| 10 | No drop onto sidebar rows | drag and drop |
| 11 | Only 3 collection templates | templates |
| 12 | CLI error texts English only (E16) | CLI |
| 13 | No search field in the source browser | source pane |
| 14 | Subfolder on a removable drive cannot be edited | destinations |
| 15 | `defaultMaxAgeDays` setting is never used | settings |
| 16 | No ⌥-drag to create a rule | drag and drop |
| 17 | No active-pane highlight and Tab switching between panes | editor |
| 18 | No "Try Again" action on errors | errors |

## G3b review fixes (01.12.2026)

Fixed: include-configuration undo on the main window's undo manager; arrow menu shortcuts disabled while text is edited or a sheet is up (`TextEditingShortcutGate`); single-flight `AppModel.load()`; Finder import reuses a minimized window, `handlesExternalEvents(matching: [])`, undoable via `AppModel.addImportedCollections`; `defaultMaxAgeDays` from memory (app) or cached once (CLI); freshness stepper synchronous with re-resolve; `{host}` case-insensitive; a keychain error skips only one restore candidate; search results drive the source selection; column view activates the source pane; popovers use the main window's undo manager.

Phase T checks from G3: focused values from sheets/popovers reach the commands; no second window on Finder open; Tab/⌥ behavior; German CLI texts in the installed bundle; Finder import without an open main window is not undoable.
