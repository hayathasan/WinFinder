## WinFinder 1.0.0

The first public release brings Windows Explorer-style grouping to a native macOS file manager.

- Press **F3** to work in two folders side by side, or **⌘ T** to open a new tab.
- Group by date, name, size, or type. Right-click a heading to collapse or expand every group.
- Adjust list density and grid thumbnails independently. WinFinder remembers each folder’s layout.
- Preview files with Quick Look, filter by name, and calculate folder sizes on demand.

### Install on Apple silicon

Requires **macOS 14 Sonoma or later**. Download **WinFinder-macOS-arm64.zip**, unzip it, and move WinFinder.app to Applications. To verify the archive, run `shasum -a 256 WinFinder-macOS-arm64.zip` and compare the result with SHA256SUMS.txt.

This build is ad-hoc signed and has not been notarized by Apple. If macOS blocks the download or you use an Intel Mac, follow the [source build instructions](https://github.com/hayathasan/WinFinder/tree/v1.0.0#build-from-source).

[Report a problem](https://github.com/hayathasan/WinFinder/issues/new)
