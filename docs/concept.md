# macselect – Concept

As of: 2026-12-01 · Target platform: current macOS (27.x, Apple Silicon)

---

## 1. The idea in one sentence

**macselect remembers *what* you want to back up – no matter where it lives on the Mac – and packs it, at the push of a button, on a schedule or when a specific USB drive is plugged in, into a new, encrypted DMG at a destination of your choice (local, NAS, USB).**

The problem it solves:

- Important files are scattered (home folder, `~/Library/...`, subfolders of system folders, app export folders).
- When backing up by hand, you forget things or no longer remember the path.
- Some files are created again and again with a **different name** (e.g. Enpass export `Enpass_2026-11-30.json`). What should be backed up is *the current one*, not the one from last time.
- The result should be **a single, encrypted, portable archive** that you put on a NAS/USB drive and that opens on any Mac without additional software (double-click → password).

## 2. Terms

| Term | Meaning |
|---|---|
| **Collection** | Named list of entries + associated action. Saved as a file (`*.macselect`); name and location can be chosen freely. |
| **Entry** | Something that should be backed up: fixed file, fixed folder or **rule** (dynamic). |
| **Rule** | Describes files instead of naming them explicitly, e.g. “newest file in `~/Documents/Enpass/` matching `*.json`”. Re-evaluated on every run. |
| **Action** | What happens with the resolved collection. Default: *Create encrypted DMG*. |
| **Destination** | Where the result is written: local folder, network share (SMB/NFS/AFP), specific removable drive. |
| **Trigger** | When an action runs: manually, on a schedule, when a specific drive is connected, at login. |
| **Run** | One concrete execution with a log (what was backed up, what was missing, size, duration, checksum). |

## 3. Research: Does this already exist?

Short version: **Parts of it yes, the combination no.**

| Tool | What it can do | What is missing for this purpose |
|---|---|---|
| **Time Machine** | Automatic, versioned, starts when the backup drive is connected | Whole Mac instead of a curated list; no portable single archive; not “quickly onto any USB drive” |
| **Carbon Copy Cloner** | Schedules, filters, destination can also be a disk image, password in keychain | Volume/folder-oriented; the vendor itself advises against writable disk image destinations; no “newest file” rules across many locations |
| **ChronoSync** | Very flexible sync/backup tasks, NAS, filters | Sync mindset (mirror), no fresh encrypted archive per run; complex |
| **Arq** | Versioned, encrypted backups to NAS/cloud | Proprietary format, restore only with Arq; no simple DMG |
| **Hazel / Forel** | React to folders based on rules (“new file → do something”) | No collection/archive concept, no DMG |
| **DropDMG** | Convenient creation of (encrypted) DMGs, password in keychain | No list/rule/schedule concept |
| **CreateEncryptedImage** (GitHub script), Automator/Folder Actions gists | Encrypted DMG via `hdiutil`, start on drive mount | Homemade solutions without UI, hard-coded paths, error-prone |
| Small App Store tools (*Backup*, *Ultimate Backup*, *CLONE*) | Click files/folders together and copy them, some with a schedule | No encrypted DMGs or no dynamic rules |

Finding: The gap is exactly **“curated list across many locations + dynamic rules + a fresh, encrypted, standards-compliant DMG every time + drive triggers”**. macselect should deliberately *not* become yet another full backup tool, but a **complementary tool for the “special files”** that runs alongside Time Machine.

Sources: see section 14.

## 4. Core features (what the app must be able to do)

### 4.1 Managing collections
- Create, rename, duplicate and delete multiple collections.
- Each collection is a standalone file (`Passwords & Keys.macselect`), by default stored locally in the app library (`~/Library/Application Support/macselect/Collections/`). Via “Save As…” it can additionally be saved or exported under its own name at a freely chosen location, and imported (see 12.1).
- Format: readable JSON (versioned, `"schemaVersion": 1`), so that you can check it by hand or put it in Git.

### 4.2 Adding entries – as simple as possible
- **Drag & drop** from the Finder into the list.
- “+” button with a file/folder dialog, **including hidden files** (`⌘⇧.`) and “Go to Folder” (`⌘⇧G`) for paths like `~/Library/Application Support/...`.
- **Finder integration**: right-click → *Add to macselect Collection ▸ [Collection]* (via the Services menu; a real Finder extension is unreliable without an Apple signature, see 7.1.1). Alternatively, drag files onto the menu bar icon.
- **Templates** for typical “forgotten” locations (optional, one click each): `~/.ssh`, `~/.gnupg`, `~/.zshrc` & dotfiles, Enpass export folder, shell history, VPN profiles, license files, `~/Library/Preferences/<App>.plist` of selected apps.

### 4.3 Entry types

1. **Fixed file** – exactly this file.
2. **Fixed folder** – recursive, optionally with exclusion patterns (`*.tmp`, `node_modules`, `.DS_Store`, caches).
3. **Rule (dynamic)** – folder + conditions, re-evaluated on every run:
   - Name pattern (glob, optionally regex): `Enpass*.json`
   - Selection: **newest n files** / all matching / only modified in the last X days
   - Sorting by modification or creation date
   - Optionally recursive into subfolders

   Enpass example:
   > Folder `~/Documents/Enpass Exports`, pattern `*.json` or `*.csv`, **newest 1 file** → on every run the most recent export automatically ends up in the DMG, no matter what it is called.

4. **(Later) Command output** – e.g. run `brew bundle dump` or `crontab -l` before the run and back up the output as a file.

### 4.4 Preview (“What would be backed up right now?”)
The most important usability element: for each collection a **live preview** of the resolved files with count, total size and status:
- ✅ found
- ⚠️ rule matches nothing / file missing / no access
- 🕒 **Freshness warning**: “Newest file for rule *Enpass* is 47 days old” (configurable maximum age). This reminds you to make an export again – exactly the “don't forget” problem.

### 4.5 Action “Encrypted DMG” (default)
Settings per collection:
- **File name template**: `{Collection}_{yyyy-MM-dd_HH-mm}.dmg` (placeholders: collection, date, time, sequence number, optionally computer name).
- **Destination(s)**: one or more (e.g. NAS *and* USB drive).
- **Encryption**: AES-256 (fixed; do not offer AES-128 – fewer options = simpler).
- **Password**: set once, stored securely in the **macOS keychain** (required for unattended runs), option “ask on every run”. Password strength indicator, note: *Without the password the archive is lost – store it in your password manager.*
- **Retention** at the destination: “keep last N”, “keep only the current one (overwrite)” or “keep all”.
- **Structure inside the DMG**: defined by the user in the two-pane editor (own folders, see 6.0). Optionally the original path is recreated. The manifest always records the original path, so that when restoring you know where something belongs:
  ```
  Passwords & Keys/                  ← volume name of the DMG
  ├── Password Manager/
  │   └── Enpass_2026-11-30.json     ← from rule “newest *.json”
  ├── Keys/
  │   ├── .ssh/…
  │   └── pubring.kbx
  ├── Licenses/
  └── _macselect/
      ├── README.txt                 ← what this is, when it was created, how to restore
      └── manifest.json              ← each file: destination path, original path, size, SHA-256, date
  ```
- Metadata (permissions, dates, extended attributes, tags) is preserved.

### 4.6 Triggers (automation)
- **Manual**: “Back Up Now” button in the window and in the menu bar icon.
- **Schedule**: daily/weekly/monthly at a time; missed runs (Mac was off) are caught up at the next wake.
- **When a specific drive is connected**: the drive is recognized by its **volume UUID** (not by its name – many drives are called “USB Stick”). Optional: eject automatically afterwards.
- **When the NAS becomes reachable**: when the share is reachable (e.g. on the home network), start a run if the last successful run is older than X days. (“At least every 7 days, as soon as the NAS is there.”)
- **Shortcuts & CLI**: `macselect run "Passwords & Keys"` – so everything can also be triggered from your own scripts.

### 4.7 Log & notifications
- History per collection: time, trigger, destination, files, size, duration, result, missing entries.
- Notifications: success (unobtrusive), warning (entries were missing), error (destination not reachable, password missing, not enough space).
- The menu bar icon shows the status (last run OK / warning / currently running).

## 5. Improvements over the original idea

1. **Dynamic rules instead of only fixed paths** (Enpass case) – the core added value.
2. **Freshness warnings**: not only “file missing” but “file is outdated” → reminds you of the manual export.
3. **Preview/dry run** before the first real run: builds trust that everything is really included.
4. **Manifest + checksums + verification**: after creation the DMG is checked (`hdiutil verify`) and optionally mounted as a test and compared against the manifest. A backup that has not been verified is not a backup.
5. **Multiple destinations per collection** (3-2-1 idea: NAS + USB).
6. **Retention rules** instead of deleting old DMGs by hand.
7. **Drive by UUID instead of name** and file system check: for FAT32 drives, a warning if the DMG would be > 4 GB (recommend exFAT/APFS).
8. **Build locally first, then copy**: the DMG is created in the local temp folder and then copied to the destination (temporary name → rename after successful verification). This way no half-written archives remain on the NAS, and SMB interruptions destroy nothing.
9. **Restore helper**: open a DMG in the app → show the manifest → copy individual files back to their original location or elsewhere.
10. **Collection file independent of the password**: the `.macselect` file **never** contains the password, only a reference to the keychain item. This makes it safe to share/sync collections.
11. **Optional certificate encryption (experts)**: `hdiutil` can additionally protect images with a public key/certificate. Then the automatic run needs no password at all; the image is opened with the private key or a recovery password. Later, not in the MVP.
12. **More actions later** (keep the architecture open): copy unencrypted, ZIP, `rsync` to NAS. The encrypted, continuous sparse bundle for large collections is already firmly planned (12.2).

## 6. Interaction concept (UI)

Guiding principle: **Three steps to the first backup – What? Where? When?**
The *What* is the heart of the app and is defined in a **two-pane editor** (like classic file managers): **the source (the Mac) on the left, the destination (the contents of the DMG) on the right**. Everything that ends up in the DMG has a visible, logical path from left to right.

### 6.0 The collection editor: source ⇄ DMG

```
┌──────────────┬──────────────────────────────────────────────────────────────────────────────┐
│ COLLECTIONS  │ 🔐 Passwords & Keys   Where: 🖧 NAS · 💾 KEY-01   When: ⏰ Sun 20:00  [▶ Back Up Now]
│              ├─────────────────────────────────────┬──┬────────────────────────────────────┤
│ 🔐 Passwords │ SOURCE – this Mac                    │  │ DESTINATION – contents of the DMG   │
│ 📄 Documents │ ◀ ▶  ~ › Documents › Enpass Exports  │  │ 💿 Passwords & Keys                 │
│ ⚙️ Dotfiles  │ 🔍 Search   👁 hidden   ⌘⇧G           │  │ ├─ 📁 Password Manager              │
│              │ ─────────────────────────────────── │→ │ │   └─ ✨ Newest *.json             │
│ + New        │ Favorites     │ 📄 Enpass_2026-10-01 │  │ │        from ~/Documents/Enpass…   │
│              │  🏠 Home      │ 📄 Enpass_2026-11-15 │← │ │        → Enpass_2026-11-30.json ⚠ │
│              │  📚 Library   │ 📄 Enpass_2026-11-30 ●│  │ ├─ 📁 Keys                          │
│              │  ⚙️ Dotfiles  │                      │  │ │   ├─ 📁 .ssh      from ~/.ssh ✓   │
│              │  💾 Volumes   │                      │  │ │   └─ 📄 pubring.kbx from ~/.gnupg ✓│
│              │ ───────────────────────────────────  │  │ └─ 📁 Licenses  (empty)             │
│              │ Filter: Name ends with [.json]        │  │ [+ Folder]  [Options…]              │
│              │         only [newest ▾] [1]           │  │                                     │
│              │         [Turn Filter into Rule →]     │  │ 12 files · 3.4 MB · 1 warning       │
│              ├─────────────────────────────────────┴──┴────────────────────────────────────┤
│              │ Inspector: ✨ Rule “Enpass Export” – Back up the [newest▾][1] file(s) in     │
│              │ [Enpass Exports▾], name [ends with▾][.json], warn if older than [30] days    │
└──────────────┴──────────────────────────────────────────────────────────────────────────────┘
```

**Left side – source (built-in mini Finder)**
- Column or list view like in the Finder, with path bar, back/forward, search and **Quick Look** (space bar).
- **Hidden files** can be shown via button/`⌘⇧.`, **“Go to Folder”** (`⌘⇧G`) with autocompletion for paths like `~/Library/Application Support/…`.
- Own **favorites** for typical locations: Home, `~/Library`, dotfiles (`~/.ssh`, `~/.config`, …), Volumes, plus recently used folders.
- Whatever is already in the collection carries a **marker** (●); folders containing entries carry a smaller mark. This shows at a glance what is already covered and what is not.
- **Filter bar** at the bottom: name pattern, “only newest n”, “modified in the last X days”. Matching files are **highlighted live**. With *“Turn Filter into Rule →”* (or by dragging the folder while holding ⌥) this becomes a dynamic rule. This way you create rules by seeing *what* they would match today, instead of formulating them abstractly.

**Right side – destination (contents of the DMG)**
- Tree view with the DMG as the root. **Create your own folders** (`⌘⇧N`, “+ Folder”), rename, nest, reorder via drag & drop.
- Each entry shows its **origin** in gray (“from ~/.ssh”). Rules (✨) additionally show their **current result** (“→ Enpass_2026-11-30.json”) together with the status ✓/⚠.
- Dropping onto a folder places the item there; dropping onto the root places it at the top level. A setting per collection determines what happens when dropping onto the root: “flat” (name only) or **“recreate original path”** (`Users/enrico/.ssh/…`).
- **Name conflicts** (two `config` files in the same destination folder) are shown immediately when dropping, with the suggestion “rename to `config (ssh)`”.
- Footer with a live total: files, size, warnings.

**The logical path between both sides**
- **Drag** from left to right (single items or multiple selection), alternatively selection + arrow button **“→ Add”** into the selected destination folder (without a mouse: `⌘→`).
- **Link in both directions**: when an entry is selected on the right, the left side jumps to its source and highlights it (`⌘←` “Show in Source”). When something is selected on the left that is already in the collection, its destination is highlighted on the right.
- **Removing** only on the right (Delete key); nothing is ever changed on the left. The source is strictly read-only.
- If a source is missing (deleted/moved), the entry on the right turns orange and offers “Reassign…”: choose the new location on the left, done.

**Inspector (at the bottom or as a sidebar on the right, can be shown/hidden)**
Shows details for the entry selected on the right: origin, size, last modification, exclusion patterns for folders, and for rules the rule sentence (see 6.3). Rules are edited here afterwards.

**Where / When / History** appear as compact, clickable chips in the header and each open a popover. History is a separate area, reachable from the header.

### 6.1 Design principles

Goal: **simple, modern, “feels like it's from Apple”** – you should understand the app without instructions.

1. **One thing per screen.** A collection is one window: large, the source ⇄ DMG editor (*What*); small, in the header, *Where*, *When* and *History*. No tabs, no nested dialogs.
2. **Edit directly instead of dialogs.** Rename by clicking the name, add/reorder entries via drag & drop, the Delete key removes, ⌘Z undoes everything. Changes are saved immediately – there is no “Save” button that you could forget.
3. **Sensible defaults, zero required fields except the password.** File name, encryption, compression, verification and retention are preset. If you configure nothing, you get a good result.
4. **Advanced options hidden, not removed.** Exclusion patterns, file name template, verification level etc. sit behind an “Options…” disclosure per area.
5. **Status always visible, in everyday language.** “Last backed up: yesterday 20:00 to NAS ✓” instead of log files. Errors say *what to do*: “NAS not reachable – are you on your home network?” with a “Try Again” button.
6. **Never technical terms in normal mode**: no `hdiutil`, `UDZO`, `ULFO`, `SMB` URL syntax. Destinations are chosen from a list (“Found on the network: DiskStation” via Bonjour), drives with a click (“Currently connected: KEY-01”).
7. **Quiet in the background.** After setup the app lives in the menu bar; notifications only when something needs attention (configurable).

### 6.2 Visual style

**Design reference: ForkLift 4** (dual-pane file manager for macOS). What is adopted is the *look and feel*, not the program: tidy, compact, very Mac-like, for people who work with files a lot.

| ForkLift element | Implementation in macselect |
|---|---|
| Sidebar with favorites, drives, network destinations | Left column split in two: at the top **Collections**, below it **Locations** (favorites, `~/Library`, dotfiles, Volumes, discovered NAS shares). Clicking a location opens it in the source. |
| Two equal panes side by side, active pane clearly marked | Source on the left, DMG on the right. The active pane has a subtly colored header; `Tab` switches between the two. |
| Split either vertical or horizontal | Switchable (side by side / one above the other) for small screens. |
| Path bar, back/forward, tabs per pane | Path bar + back/forward in the source; **tabs in the source** to jump between several locations (e.g. `~/.ssh` and the Enpass folder). |
| Preview column on the right | Hideable preview/inspector column at the far right: Quick Look preview of the selected file, below it origin, size and rule details. |
| Compact toolbar, keyboard shortcuts for everything | Narrow toolbar (view, hidden files, new folder, filter, “Back Up Now”); every action also via shortcut, shortcuts are shown in the menus. |
| Workspaces (two saved locations) | Corresponds to a **collection**: it also remembers which location was last open in the source. |

Scope boundary: macselect gets **no** file manager functions such as renaming, deleting or moving on the source side, no FTP/SFTP connections and no file comparison. The source remains read-only, so that you cannot break anything while assembling a collection.

General:
- Native **SwiftUI** with the current macOS look: `NavigationSplitView` (sidebar + content), translucent sidebar, current materials/“Glass” elements of the system version, SF Symbols, system accent color.
- **Light/Dark** automatically, support for larger text, VoiceOver labels, full keyboard control.
- Per collection a selectable **symbol + color** (like Reminders lists) → quickly recognizable in the sidebar and menu bar.
- Subtle animations: entries “fly” into the list when dragged in, progress ring while backing up, checkmark animation on success.
- Status colors used sparingly: green = OK, orange = warning, red = error – always with an additional symbol and text (not color alone).

### 6.3 Core workflows (usability goals)

| Workflow | Goal |
|---|---|
| First collection including first backup | **under 1 minute**, without a manual |
| Add a file to an existing collection | 1 gesture (drag onto window, sidebar entry or menu bar icon) |
| Start a backup manually | 1 click (menu bar → collection) |
| “Is my backup up to date?” | 0 clicks – the menu bar icon shows it |
| Find a file from a backup | Open DMG in macselect → search field → “Show in Finder”/“Restore” |

**First launch (assistant, 4 steps, can be skipped at any time):**
1. *Welcome* – one sentence on what the app does.
2. *What?* – large drop area “Drag files and folders here” + suggestions as cards (🔑 SSH keys, 🔐 Enpass export, ⚙️ dotfiles), each addable with one click.
3. *Where?* – discovered destinations as tiles: connected drives, NAS on the network, “Choose Folder…”.
4. *Password* – enter twice, strength indicator, “Generate Strong Password” button, note about storing it in the password manager.
   → “Create First Backup Now”. Afterwards a note about Full Disk Access only *if* an entry needs it.

**Creating rules without expert knowledge:** If you drag in a folder containing many similarly named files (e.g. `Enpass_2026-10-01.json`, `Enpass_2026-11-30.json`), you get the suggestion: *“Always back up only the newest file of this kind?”* → One click creates the rule. The rule editor is a sentence with pop-up fields instead of a form:
> Back up the **[newest ▾]** **[1]** file(s) in **[Enpass Exports ▾]** whose name **[ends with ▾]** **[.json]** – warn if older than **[30]** days.

**During a run:** progress in the window *and* in the menu bar icon (ring), can be cancelled at any time, understandable phases (“Collecting files… · Encrypting… · Verifying… · Copying to NAS…”).

### 6.4 Menu bar
```
 ⛁ macselect
 ───────────────────────────────
 🔐 Passwords & Keys         ✓ yesterday 20:00  ▶
 📄 Documents                ⚠ 1 file missing   ▶
 ⚙️ Dotfiles                 ✓ 3 days ago       ▶
 ───────────────────────────────
 Back Up All Now
 Open macselect…
```
Drag files onto the menu bar icon → choose which collection they should go to.

## 7. Technical concept

### 7.1 Platform & distribution
- **Swift 6 + SwiftUI**, deployment target: current macOS.
- **No Mac App Store, no App Sandbox**: according to Apple DTS, `hdiutil create` is practically unusable from a sandboxed app because it has to mount images. In addition, the app should be able to read arbitrary locations.
- **No Apple signature, no notarization** (no paid developer account). See 7.1.1 for what this means and how to solve it cleanly.

#### 7.1.1 Operating without an Apple signature

macOS does not require an app to be signed by Apple. But there are three places where the signature matters:

| Place | Problem without an Apple signature | Solution |
|---|---|---|
| **Gatekeeper** (first launch) | Downloaded apps carry the quarantine attribute; non-notarized apps are blocked. Right-click → “Open” is no longer enough since macOS 15. | **Build it yourself**: apps built locally with Xcode/`xcodebuild` have no quarantine attribute and launch without a prompt. If the app is downloaded/passed on after all: once via *System Settings → Privacy & Security → “Open Anyway”* or `xattr -dr com.apple.quarantine macselect.app`. |
| **Privacy permissions (TCC)**, especially *Full Disk Access* | Permissions are tied to the code identity. With a plain **ad-hoc signature** it changes with every build → after every update Full Disk Access is gone or has to be granted again. | **Own, local code signing certificate** (“macselect Local Signing”, created yourself in Keychain Access → Certificate Assistant → type *Code Signing*). This keeps the identity stable across updates; permissions are retained. A build script (`scripts/build.sh`) signs with it automatically. |
| **Keychain** (stored DMG password, SMB credentials) | Access rights to items are also tied to the signature. Ad-hoc → after every update “macselect wants to access the keychain” appears. | Same solution: stable self-created certificate. |

Further consequences:
- **Hardened Runtime** is enabled anyway (costs nothing, protects against code injection).
- **Login item** via `SMAppService.mainApp` works even without an Apple signature; macOS shows it under *General → Login Items*.
- **Automatic updates** (Sparkle or similar) are not available; update = `git pull` + `scripts/build.sh` (copies the app to `/Applications`). Optionally, the app can check GitHub for new releases and point them out.
- **Finder extension**: app extensions are tricky without a valid signature (they must be sandboxed and are sometimes not loaded). → Instead of a Finder Sync extension, initially the **Services menu item** (*Services → Add to macselect*) and **drag & drop onto the menu bar icon**; neither needs an extension.
- The first launch explains these steps in the setup assistant (Full Disk Access with a direct link, “Open Anyway” if necessary).
- **Full Disk Access** is required for protected locations (`~/Library/Mail`, Messages, parts of `~/Library/Containers` …). The app detects missing permissions and shows them per entry.
- **Root-only files** (e.g. parts of `/private/etc`, `/Library/Keychains`) are read via a narrowly scoped privileged helper, see 12.5 (from phase 5).

### 7.2 Components

```
macselect.app
├── UI (SwiftUI)               windows, assistant, settings, restore
├── Menu bar (MenuBarExtra)    same app process, login item via SMAppService.mainApp,
│                               stays active after the windows are closed: schedules,
│                               drive detection, notifications
├── MacselectCore (Swift package, UI-free, testable)
│   ├── CollectionStore        loading/saving the .macselect files (Codable/JSON)
│   ├── Resolver               entries + rules → concrete file list (+ warnings)
│   ├── Actions/               protocol `BackupAction`; `EncryptedDMGAction` as the first
│   ├── Destinations/          LocalFolder, NetworkShare, RemovableVolume
│   ├── Triggers/              Manual, Schedule, VolumeMount, ShareReachable
│   ├── DiskImageService       wraps hdiutil (Process, password via stdin)
│   ├── KeychainService        passwords, SMB credentials
│   └── RunLog                 history (SQLite/SwiftData or JSON Lines)
└── macselect (CLI)            `macselect run|list|preview <Collection>` – uses Core
```

App Intents additionally provide “Back Up Collection” in the Shortcuts app.

### 7.3 Sequence of an “Encrypted DMG” run

1. **Resolve**: the resolver evaluates all entries → file list + warnings + total size.
2. **Pre-check**: destination reachable? Enough space (destination and local temp)? File system limits (FAT32)? Password in keychain?
3. **Create an empty encrypted image** (local, temp):
   `hdiutil create -size <size+reserve> -fs APFS -type SPARSE -encryption AES-256 -stdinpass -volname "<collection>" tmp.sparseimage`
4. **Mount without showing it in the Finder**: `hdiutil attach -nobrowse -mountrandom <tmp> -stdinpass`
5. **Copy** while preserving metadata (`FileManager`/`copyfile(3)` or `ditto`) along the destination tree defined in the editor (virtual folders are created, entries are copied to their destination path), writing `_macselect/manifest.json` with SHA-256 along the way and generating `README.txt`.
6. **Unmount**, then **compress & finalize**: `hdiutil convert … -format ULFO (LZFSE) -encryption AES-256 -stdinpass` → read-only, compact, encrypted DMG.
7. **Verify**: `hdiutil verify`; optionally mount again and compare against the manifest by sampling or completely.
8. **Transfer**: copy to each destination as `name.dmg.partial` → compare size/checksum → rename to `name.dmg`.
9. Apply **retention** at the destination (only files that macselect created itself – recognizable by the naming scheme + companion file/xattr).
10. **Clean up**: securely delete temporary images, write the log, send a notification, eject the drive if applicable.

Why not simply `hdiutil create -srcfolder`? It works (even with multiple `-srcfolder`), but for single files and the path structure it needs an **unencrypted intermediate folder** on disk. The route via the immediately encrypted sparse image avoids sensitive data (password exports!) ever being copied unencrypted.

Passwords are **never** passed as a command-line argument (visible in the process list), but exclusively via `-stdinpass` through a pipe.

### 7.4 Reliably finding files again
- Fixed entries store **path + bookmark data** (`URL.bookmarkData`). If a folder is renamed/moved, the bookmark still finds it; the app then shows “moved to … – accept?”.
- Rules deliberately store **only path + pattern**, because they are meant to find things that did not yet exist when the rule was created.
- `~` is stored as a placeholder for the home folder, so that an exported collection still fits after moving to a new Mac or user.

### 7.5 Destinations
- **Local folder / any volume**: simple path + bookmark.
- **Network share (Synology SMB/NFS)**: stored as a URL (`smb://nas.local/backup/mac`); credentials in the keychain. If the share is not mounted, macselect mounts it itself (NetFS `NetFSMountURLSync`) and unmounts it afterwards. NFS also via NetFS (`nfs://…`); for details and Synology settings see 12.4.
- **Removable drive**: identified via volume UUID (DiskArbitration), subfolder freely selectable.

### 7.6 Triggers, technically
- **One app process** with a menu bar icon as a login item (`SMAppService.mainApp`); no separate agent app.
- **Drive detection**: `NSWorkspace.didMountNotification` / DiskArbitration callbacks in the app process – more reliable and more targeted than launchd `StartOnMount`, which fires on *every* mount.
- **Schedule**: in the app process via a timer + catch-up logic on wake/launch.
- **Network reachability**: `NWPathMonitor` + reachability check of the NAS host.

### 7.7 Security
- AES-256 by macOS itself (no custom crypto!).
- Password in the keychain, access only for macselect (ACL via the code signature of the self-created certificate, see 7.1.1).
- Temporary data only in encrypted images; temp folder in the user area.
- Images are mounted with `-nobrowse` (not visible in the Finder, not indexed by Spotlight).
- No network communication except to the configured destinations, no telemetry.

## 8. Data model (draft)

The collection stores the **destination tree** of the DMG (`tree`). Folders are virtual and exist only in the DMG. Each entry refers to its source on the Mac. This corresponds 1:1 to the right side of the editor.

```json
{
  "schemaVersion": 1,
  "id": "6F1C…",
  "name": "Passwords & Keys",
  "layout": { "rootDrop": "flat" },
  "tree": [
    { "kind": "folder", "name": "Password Manager", "children": [
      { "kind": "rule", "label": "Enpass Export",
        "source": { "folder": "~/Documents/Enpass Exports", "bookmark": "base64…" },
        "patterns": ["*.json", "*.csv"], "select": { "newest": 1 },
        "recursive": false, "maxAgeDays": 30 }
    ]},
    { "kind": "folder", "name": "Keys", "children": [
      { "kind": "item", "source": { "path": "~/.ssh", "bookmark": "base64…" },
        "exclude": ["known_hosts.old"] },
      { "kind": "item", "source": { "path": "~/.gnupg/pubring.kbx", "bookmark": "base64…" },
        "rename": null }
    ]},
    { "kind": "folder", "name": "Licenses", "children": [] }
  ],
  "action": {
    "type": "encryptedDMG",
    "mode": "newImageEachRun",
    "fileNameTemplate": "{collection}_{date:yyyy-MM-dd_HH-mm}.dmg",
    "password": "default",
    "askPasswordEachRun": false,
    "verify": "full"
  },
  "destinations": [
    { "type": "networkShare", "url": "smb://nas.local/backup/mac", "retention": { "keepLast": 5 } },
    { "type": "removableVolume", "volumeUUID": "A1B2…", "subfolder": "macselect",
      "retention": { "keepLast": 1 }, "ejectAfterRun": true }
  ],
  "triggers": [
    { "type": "schedule", "weekday": 7, "time": "20:00", "catchUp": true },
    { "type": "volumeMount", "volumeUUID": "A1B2…" }
  ]
}
```

## 9. Implementation plan

The binding implementation plan is in [implementation-plan.md](implementation-plan.md): wave 0 defines the contracts (data model, interfaces, project scaffold). After that, the work packages are built in parallel. Testing on the Mac only happens in phase T, after approval and with complete cleanup. An upfront spike is dropped: open points (e.g. `SMAppService.daemon` with a self-signed app) are implemented in both variants and decided in phase T. Version 1.0 comprises the features of the former phases 1–5; certificate encryption, ZIP and rsync remain optional for later.

## 10. Risks & open points

- **Apple changes `hdiutil`** (parts have been “deprecated” for years in favor of `diskutil image`). → Wrap everything behind `DiskImageService` so the underlying implementation can be swapped.
- **Without an Apple signature**: passing the app on to others is cumbersome (Gatekeeper), and changing the local certificate resets Full Disk Access and keychain access grants. → Back up the certificate (ideally right away in a macselect collection 😉).
- **Full Disk Access** is a hurdle for users → explain it well, show per entry what does not work without it.
- **Password in the keychain** is a compromise between automation and security; anyone who does not want that chooses “ask every time” (then no unattended runs).
- **Large collections** (> 20 GB): “a new DMG every time” becomes slow → “continuous sparse bundle” mode (12.2), space pre-check, size display in the preview.
- **Privileged helper**: the biggest security risk of the app → minimal functionality, allowlist, caller verification (12.5); whether `SMAppService.daemon` works with a self-signed app is clarified by test T3 (both routes are implemented).
- **Concurrent runs** (schedule + drive at the same time) → queue per collection.
- **Mac asleep** at scheduled time → catch up instead of waking (Power Nap is not reliable).

## 11. Deliberately out of scope

- No full system backup, no bootable clone (Time Machine / CCC exist for that).
- No cloud provider integration in the MVP (an iCloud/Dropbox folder does work as a normal destination, though).
- No custom cryptography, no custom archive format.

## 12. Decisions (settled on 2026-12-01)

| Question | Decision |
|---|---|
| Multiple Macs? | **No.** Each installation is standalone and local, with its own collections and settings; no synchronization. |
| Size per backup? | **Over 20 GB** possible. |
| Password? | **One global default password**; individual collections can get their own. |
| NAS protocol? | **SMB and NFS.** |
| Root-protected files? | **Yes**, it should be possible to back them up. |

### 12.1 Each installation on its own (local)
- Each installation of macselect is **standalone and local**. There is no synchronization between Macs, no iCloud storage location and no shared settings.
- **Everything is stored locally** under `~/Library/Application Support/macselect/`:
  - `Collections/` – the collections (one JSON file per collection)
  - `settings.json` – app settings (default destination, notifications, view …)
  - `history/` – history of runs
  - Passwords and NAS credentials in the local keychain (login), not in the iCloud keychain
- **“Save As…”** remains possible: a collection can additionally be saved or exported under its own name at a self-chosen location as a `.macselect` file, and imported again (e.g. as a template or to back up the configuration). This is a deliberate action, not an automatic synchronization.
- The **app configuration itself** (collections + settings, without passwords) can be added to a macselect collection with one click, so that it is included in the backup.
- File name template without computer name: `{Collection}_{Date}.dmg`. The `{Computer}` placeholder remains optionally available.

### 12.2 Large collections (> 20 GB)
“A new, compressed DMG every time” remains the default, but at this size it becomes slow and needs a lot of space (sparse image + converted DMG = up to double the size locally). Therefore there are two **modes** per collection:

| Mode | How | When it makes sense |
|---|---|---|
| **New DMG per run** (default) | as described in 7.3 | up to a few GB; password/key collections |
| **Continuous encrypted archive** | An **encrypted sparse bundle** (AES-256) sits directly at the destination. Each run mounts it and syncs only changes (copy new/changed files, delete removed ones). Sparse bundles consist of many small band files and work well over SMB/NFS; only changed parts are transferred. | large collections, documents, photos |

In addition:
- In continuous mode, optionally **“additionally a complete DMG every N weeks”** as an immutable snapshot.
- **Space pre-check** locally and at the destination before every run, with a clear message (“12 GB missing on KEY-01”).
- **Compression can be turned off** or is automatic: already compressed data (photos, videos, ZIPs) is not compressed again; the default is LZFSE (fast).
- If the destination is a fast local drive (USB SSD), the DMG is built directly there as `*.partial` instead of locally first – saves space and time.
- **USB drives with FAT32** (max. 4 GB per file) are rejected for large collections, with the note “Format the drive as exFAT or APFS”.
- Progress with remaining-time estimate; a run can be cancelled and leaves nothing half-finished.

### 12.3 Password model
- **Global default password** in the settings (in the local keychain).
- Each collection: “Use default password” (default) or “Own password”.
- Changing the default password applies only to **new** DMGs. Old backups keep their old password; the app records per run which password (not its value, but version/identifier) was used and points this out when restoring. For continuous sparse bundles the password is changed with `hdiutil chpass`.

### 12.4 SMB and NFS
- **SMB** (default): `smb://nas.local/backup` with user/password in the keychain, mounted via NetFS.
- **NFS**: `nfs://nas.local/volume1/backup`, also mountable via NetFS as a normal user (no root required). Notes in the setup dialog for Synology:
  - In the share's NFS rule, enable **“Allow connections from non-privileged ports”** (macOS connects as a user via ports > 1024).
  - Choose **squash/user mapping** appropriately (e.g. “Map all users to admin” or the UID of the Mac user), otherwise write permissions are missing.
  - NFS has no user login – protection relies solely on the IP permission on the NAS. Since the DMGs are encrypted anyway, this is acceptable.
- Both are discovered in the destination picker via Bonjour (Synology announces itself as `_smb._tcp`; NFS is offered as an option for the discovered device).

### 12.5 Root-protected files
Now becomes part of the scope (phase 5 instead of optional). Implementation within a deliberately narrow security framework:
- **Privileged helper** (`macselect-helper`, LaunchDaemon) – performs only one single task: **read allowed root paths and copy them into the macselect image that is already mounted.** No shell, no arbitrary commands.
- **Allowlist**: which root paths may be read is defined once with the admin password; the list is owned by root under `/Library/Application Support/macselect/allowlist.json`. New root entries in a collection require another admin confirmation.
- **Caller verification**: communication via XPC; the helper only accepts connections from programs signed with the local macselect certificate (code signing requirement). The destination must be an image mounted by macselect.
- **Installation**: preferably via `SMAppService.daemon` (approval in *System Settings → General → Login Items*). **Open point for test T3:** whether this works reliably with a self-signed app. Both routes are implemented; fallback: a one-time installation script that places the LaunchDaemon plist in `/Library/LaunchDaemons` (with admin password).
- The helper also needs **Full Disk Access** (root is not exempt from the macOS privacy rules).
- In the UI: root files are marked with 🔒 in the source on the left; when dragging one in, “Administrator privileges are required for this file” appears once.
- Files that even root cannot read (SIP-protected system areas) remain unsupported; these are shown as “protected by the system”.

## 13. Name idea / positioning

“macselect – The important files. Encrypted. Anywhere.”
A small tool that complements Time Machine: for password exports, keys, licenses, configurations and everything you need back *immediately* and *on any Mac* in an emergency.

## 14. Sources

- Carbon Copy Cloner on disk image destinations: https://bombich.com/node/1300
- Apple DTS on `hdiutil` in sandboxed apps: https://developer.apple.com/forums/thread/741722
- `hdiutil` manual (including `-stdinpass`, `-pubkey`, multiple `-srcfolder`): https://keith.github.io/xcode-man-pages/hdiutil.1.html
- CreateEncryptedImage (script approach): https://github.com/fraune/CreateEncryptedImage
- DropDMG, encrypted images: https://c-command.com/dropdmg/help/protecting-your-files-w
- Backup on USB mount via Folder Action: https://gist.github.com/jstrobel/9756702
- FreeFileSync forum, start on drive mount on macOS: https://freefilesync.org/forum/viewtopic.php?p=50234
- Apple Forums, LaunchDaemon & external drives / `StartOnMount`: https://developer.apple.com/forums/thread/786316
- SMAppService: https://developer.apple.com/forums/thread/802443
- Automated encrypted password manager backups (experience report): https://levelup.gitconnected.com/how-i-automated-encrypted-proton-pass-backups-on-my-mac-before-i-forget-how-i-did-it-a33e70963a88
- Arq review: https://www.macworld.com/article/3181431/arq-review-offers-an-archiving-alternative-to-time-machine-and-hosted-cloud-backup-services.html
- ChronoSync vs. CCC: https://www.sourceforge.net/software/compare/Carbon-Copy-Cloner-vs-ChronoSync
- Forel (Hazel alternative): https://forel-app.github.io/
- ForkLift 4 (design reference): https://www.binarynights.com/ · Manual: https://binarynights.com/manual
- App Store examples: https://apps.apple.com/us/app/id1270635822 · https://apps.apple.com/app/clone-sync-folders-backup/id6754220372 · https://apps.apple.com/ai/app/backup/id599283805?mt=12
