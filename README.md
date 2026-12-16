# WinFinder

**A native dual-pane file manager for macOS with Windows Explorer-style grouping.** Keep two folders side by side, browse photos as large thumbnails, and switch back to a compact list for documents. WinFinder remembers the layout you choose for each folder.

[Download the latest release](https://github.com/hayathasan/WinFinder/releases/latest) · [Build from source](#build-from-source) · [Report an issue](https://github.com/hayathasan/WinFinder/issues/new)

**macOS 14 Sonoma or later** · SwiftUI and AppKit · No third-party runtime dependencies

## Install

1. On the [Releases page](https://github.com/hayathasan/WinFinder/releases), download the **macOS-arm64.zip** app archive for Apple silicon.
2. Unzip it and drag **WinFinder.app** into Applications.
3. Open WinFinder. macOS may ask for access when you browse protected folders such as Desktop or Documents.

The downloadable app is ad-hoc signed and has not been notarized by Apple. macOS may block it on first launch. If that happens, or if you use an Intel Mac, [build from source](#build-from-source).

## Try it in Downloads

Right-click empty space and choose **Group by → Date Modified**. Right-click a group heading and choose **Collapse All**, then expand just the date you need. Use the **− / +** slider at the bottom to fit more rows on screen. Switch to the icon grid and the same slider adjusts thumbnail size independently.

## Features

| Task | What you can do |
| --- | --- |
| Navigate | Open tabs, split the window into two panes, browse the folder tree, or type a path directly. |
| Organize | Group by name, type, size, creation date, or modification date. Sort naturally, put folders first, and expand or collapse all groups. |
| Customize | Save sorting, grouping, collapsed groups, view mode, row height, and icon size per folder. New folders inherit settings from the nearest configured parent. |
| Preview | Use Quick Look and thumbnail previews for supported images, videos, PDFs, and Office files. Toggle previews with the photo button. |
| Find files | Filter the current folder by name, show hidden files, and see directory changes as they happen. |
| Manage files | Drag to move, cut, copy, paste, rename inline, create folders and text files, or move items to Trash. |
| Inspect | Copy paths, open a folder in Terminal, inspect permissions, or calculate selected folder sizes on demand from the status bar. |

## Keyboard shortcuts

| Shortcut | Action |
| --- | --- |
| F3 (Fn + F3 on some keyboards) | Toggle dual panes |
| ⌘ T / ⌘ W | Open / close a tab |
| Control + Tab | Next tab |
| ⌘ L | Edit the address |
| ⌘ F | Filter files in the current folder |
| ⇧ ⌘ N | Create a folder |

## Build from source

Use a Mac with macOS 14 or later and Swift 5.10 or newer. Install the Xcode Command Line Tools with `xcode-select --install` if needed.

```sh
git clone https://github.com/hayathasan/WinFinder.git
cd WinFinder
swift build
./build_app.sh
open WinFinder.app
```

For development, run `swift run WinFinder` from the repository root. Run `./build_app.sh` again after changes to refresh the standalone app.

## Feedback

[Open an issue](https://github.com/hayathasan/WinFinder/issues/new) with your macOS version, Mac chip, view mode, and steps to reproduce the problem. Please hide private file names and paths in screenshots.
