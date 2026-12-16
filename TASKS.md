# WinFinder — v1 Review & v1.1 Task Plan

Use this file as the handoff for the next OpenCode session.

## Project snapshot

- macOS native file manager, Swift 5.10+, SwiftUI + AppKit, target macOS 14+.
- Build: `swift build`
- Package: `./build_app.sh` → `WinFinder.app`
- Note: launching `WinFinder.app` runs a copied release binary; `swift build` alone leaves it stale. Always run `./build_app.sh` and relaunch the app after source changes.
- No third-party dependencies; use Apple frameworks only.
- Keep source files small and modular (`Models/`, `ViewModels/`, `Views/`, `Services/`).

### Current v1 features

- Browser-style tabs in the title bar (`TabBarView`, `TabState`, `WorkspaceState`).
- Dual-pane split view (`F3`), active-pane routing for shortcuts.
- Sidebar: Quick Access + single “This Mac” tree with indent guides and collapse-all button.
- Details and large-icon views, sorting, name filtering, hidden-file toggle.
- Quick Look thumbnails in details rows (32 px) and icon grid (128 px), cached and toggleable.
- Marquee/rubber-band selection in both views (verify manually).
- Double-click opens files/folders.
- Drag-and-drop moves; cut/copy/paste with collision-safe names.
- Inline rename, new folder, new text file, Trash and permanent delete.
- Quick Look, Open With, Copy Path, Open in Terminal.
- Properties sheet: rename, recursive folder size, dates, POSIX read/write permissions.
- Live directory watcher (`DirectoryWatcher`) with debounced refresh.
- Status bar: item counts, `File Size` for explicitly selected files only, and an on-demand refresh button that computes recursive `Folder Size` for selected folders (no size shown by default).
- Packaged `.app` with usage descriptions and ad-hoc signing.

### Key files

- App: `Sources/WinFinder/App/WinFinderApp.swift`
- Window/toolbar: `Views/MainWindowView.swift`
- Tabs: `Views/TabBarView.swift`, `Models/TabState.swift`, `ViewModels/WorkspaceState.swift`
- Panes: `Views/TabContentView.swift`, `Views/FilePaneView.swift`
- File list/grid: `Views/FileListView.swift`, `Views/IconGridView.swift`
- File model: `Models/FileItem.swift`
- Thumbnails: `Services/ThumbnailService.swift`, `Views/ThumbnailView.swift`
- Explorer state: `ViewModels/ExplorerViewModel*.swift`
- File operations: `Services/FileSystemService.swift`
- Watcher: `Services/DirectoryWatcher.swift`
- Mouse interaction: `Views/DoubleClickCatcher.swift`
- Properties: `Views/PropertiesView.swift`
- Packaging: `build_app.sh`

### Important behavior notes

- Tabs live in the toolbar/title bar; don’t move them back into the content area.
- Sidebar intentionally has one root (`/`); home is under Quick Access and `Users/<name>`.
- Marquee selection must start in **empty space**. Starting on a row is reserved for drag-and-drop.
- Double-click uses a window mouse monitor, not a SwiftUI row gesture.
- `.windowToolbarStyle(.unifiedCompact)` is used; avoid extra vertical toolbar padding (it overlaps content).

---

## Priority 0 — v1.1 core improvements

### 1. Thumbnails in details rows and icon grid

- [x] Add `Services/ThumbnailService.swift` using `QuickLookThumbnailing` (`QLThumbnailGenerator`).
- [x] Cache thumbnails in memory keyed by `path + modificationDate + requested size` (`NSCache`, 400 entries).
- [x] Deduplicate in-flight requests; views use `.task(id:)` so results stop being applied when a row/cell disappears (an in-flight render finishes and warms the cache).
- [x] Row size: 32 px; grid: 128 px.
- [x] Fall back to `NSWorkspace.shared.icon(forFile:)` while loading or on failure.
- [x] Initially request thumbnails only for images, videos, PDFs, and Office documents (extension allowlist in `ThumbnailService`).
- [x] Stop generating `NSWorkspace` icons eagerly in `FileItem.init`; `fallbackIcon` is now lazy and used as fallback.
- [x] Add a “Show thumbnails” setting (toolbar photo button and pane context menu, persisted in `UserDefaults`).

Acceptance:
- Scrolling a folder of images/videos shows thumbnails in both views.
- Large folders stay responsive; no repeated thumbnail requests for the same file.
- Non-previewable files still show normal icons.

### 2. Selection and keyboard completeness

- [ ] `Cmd+A` select all.
- [ ] `Esc` clear selection / cancel inline rename / close Quick Look.
- [ ] `Shift+↑/↓` extend selection; `Home/End/Page Up/Page Down`.
- [ ] Type-ahead selection (type letters to jump to a name).
- [ ] `Cmd+O` open, `Cmd+I` properties, `Cmd+D` duplicate, `Cmd+Shift+G` go to folder.
- [ ] Context actions: Select All, Invert Selection, Select by Pattern.
- [ ] Drag the entire selection, not only the row under the cursor.

Acceptance:
- All shortcuts work in both single-pane and dual-pane mode and target the active pane.
- Shortcuts still work while the address/search field is focused where appropriate.
- Dragging multiple selected rows moves/copies all of them.

### 3. File operation queue, progress, and conflicts

- [ ] Add an operation queue service for copy/move/delete.
- [ ] Show progress in the status bar and allow cancellation.
- [ ] Conflict dialog: Replace / Skip / Keep Both / Apply to all.
- [ ] Batch rename and duplicate.
- [ ] Undo for rename/move/trash where feasible.
- [ ] Partial-failure summary instead of one alert per item.

Acceptance:
- Copying a large folder shows progress and does not freeze the UI.
- Name conflicts can be resolved without cancelling the whole operation.
- Failed items are reported together.

### 4. Preview pane

- [ ] Optional right-side preview pane (`Alt+P`).
- [ ] Show large thumbnail/Quick Look preview plus name, kind, size, dates.
- [ ] Reuse `QuickLookThumbnailing` and existing metadata helpers.
- [ ] Works alongside dual-pane mode.

### 5. Search upgrade

- [ ] Keep instant in-folder name filtering.
- [ ] Add recursive search and Spotlight (`NSMetadataQuery`) search.
- [ ] Add filters: kind, date, size, tags.
- [ ] Add scope toggle: This Folder / This Mac.

---

## Priority 1 — navigation and workspace polish

### Sidebar

- [ ] User-editable favorites with pin/reorder/drag.
- [ ] Recent locations.
- [ ] Mounted volumes with eject controls; “Connect to Server” (`Cmd+K`).
- [ ] iCloud status and file-tag colors.
- [ ] Optional “collapse other branches when navigating”.
- [ ] Back/Forward recent-location menus.

### Tabs and panes

- [ ] Reopen closed tab (`Cmd+Shift+T`).
- [ ] Duplicate tab, pin tab, close other tabs, drag to reorder.
- [ ] Restore tabs and folders on relaunch.
- [ ] Dual-pane: copy/move between panes, swap panes, synchronized navigation.

### Views and columns

- [ ] Resizable/reorderable columns with persisted widths.
- [x] Persist sort column, direction, folders-first, grouping, collapsed groups, and view mode per folder (parent inheritance + last-used fallback).
- [x] Persist view mode and hidden-file preference across launches.
- [x] Adjustable grid icon size per folder.
- [x] Adjustable details row density per folder.
- [ ] Gallery view with larger thumbnails.
- [x] “Folders first” toggle (Windows-style: off by default, folders sort with files) plus natural name sorting.
- [ ] Strict (case/codepoint) name sorting option.

---

## Sorting & grouping scope (Windows Explorer parity)

Status: Phases 1–4 and 6 shipped; Phase 5 open.

| Phase | Work | Status |
|---|---|---|
| 1. Sort core | `SortColumn` gains Date Created; folders-first toggle (default off); “Sort by” submenu with checkmarks and Asc/Desc; sort prefs persisted | done |
| 2. Grouping model | `GroupKey` enum + bucket functions (name letter, date buckets, size buckets, type); `[FileRow]` model (`.header` / `.item`); in-group secondary sort | done (model only, no UI yet) |
| 3. Details grouped UI | `Section(isExpanded:)` headers, collapse state, selection pruning for hidden groups | done (custom collapsible headers; use the “Group by” context submenu) |
| 4. Grid grouped UI | One `LazyVGrid` per group inside a `LazyVStack` (headers span the row); marquee frames unchanged | done |
| 5. Interaction hardening | Keyboard/marquee/drag/Quick Look across headers and collapsed groups; visible vs total counts in status bar | open |
| 6. Per-folder persistence | `ViewSettingsStore` keyed by path with parent inheritance and global fallback | done |
| 7. Metadata attributes | Authors/Tags/Title via `NSMetadataItem` (not available in `URLResourceValues`), async load + cache, columns | optional |

Decisions taken:
- Folders first is a toggle, off by default (Windows mixes folders with files).
- Grouping buckets: Name (0 – 9, A–Z, Other), Date (Future, Today, Yesterday, Earlier this week, Last week, Earlier this month, Last month, Earlier this year, A long time ago), Size (Unspecified, Zero, Tiny, Small, Medium, Large, Huge), Type by kind description.
- Group order follows the active sort direction; items keep the active sort order inside each group.
- XCTest is unavailable with Command Line Tools only, so bucket logic is verified by a scratch `swiftc` harness instead of a test target.
- Grouping is applied after search filtering; empty groups are hidden.
- Collapsing a group deselects its hidden items.
- Per-folder view settings are Phase 6; Phase 1 persists sort globally.

---

## Priority 2 — settings, packaging, and quality

### Settings window

- [ ] Default startup folder and startup behavior.
- [ ] Confirmations for delete/overwrite.
- [ ] Thumbnail toggle.
- [ ] Preferred terminal/editor.
- [ ] Sidebar favorites management.

### Packaging and polish

- [ ] Add `AppIcon.icns` and `CFBundleIconFile`.
- [ ] Universal `arm64 + x86_64` release build.
- [ ] Notarized signing and DMG distribution.
- [ ] Accessibility labels, focus rings, VoiceOver.
- [ ] Permission-denied guidance with a link to System Settings.

### Performance / correctness review

- [ ] Cache or lazy-load `NSWorkspace` icons (currently created per file).
- [x] Status bar no longer scans on navigation: folder size is computed only when the user presses the refresh button, is cancelled when the selection changes, and is discarded so a stale size is never displayed.
- [ ] Watch the selected folder for size changes while a computed folder size is on screen (currently the value resets on selection change instead).
- [ ] Avoid scanning packages when computing folder size if that is not desired.
- [ ] Add unit tests for sorting, paste collisions, recursive size, and file operations.

---

## Manual verification checklist

Run after changes:

```sh
swift build
./build_app.sh
plutil -lint WinFinder.app/Contents/Info.plist
codesign --verify --deep --strict WinFinder.app
```

Verify in the app:

- [ ] Tabs: `Cmd+T`, `Cmd+W`, `Ctrl+Tab`, middle-click close, drag file onto tab.
- [ ] Dual pane: `F3`, active-pane border, shortcuts target active pane.
- [ ] Sidebar: one root tree, indent levels, collapse-all button.
- [ ] Double-click opens folders/files in both views.
- [ ] Marquee selection works in details and icon views.
- [ ] Drag a row onto a folder and onto the sidebar.
- [ ] Thumbnails: images/videos/PDFs show previews in both views; toolbar photo button toggles them off and back on.
- [ ] Grouping: “Group by Name/Date/Type/Size” shows collapsible headers in both details and icon views; collapsing deselects hidden rows and arrows skip collapsed items.
- [ ] Status bar: no size when nothing is selected, `File Size` for selected files, refresh button computes `Folder Size` for selected folders and resets on selection change.
- [ ] Properties rename + permission changes.
- [ ] External file changes refresh automatically without losing selection.

## Known manual checks not yet confirmed

- Marquee selection in both views after the latest overlay implementation.
- Double-click row opening after switching to the window mouse monitor.
- Permission prompt behavior for Desktop/Documents/Downloads.
