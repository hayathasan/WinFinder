# Project Rules: WinFinder (macOS Native File Manager)

## Tech Stack & Constraints
- **Language:** Swift 5.10+ / Swift 6
- **UI Framework:** SwiftUI + AppKit (`NSViewRepresentable` where needed for performance, drag-and-drop, and precise keyboard shortcuts)
- **Target OS:** macOS 14.0+ (Sonoma and newer)
- **Build System:** Swift Package Manager (`Package.swift`) so it compiles cleanly via `swift build` and `swift run` from the CLI without needing manual Xcode `.xcodeproj` generation.
- **No Third-Party Dependencies:** Use only Apple system frameworks (`Foundation`, `SwiftUI`, `AppKit`, `UniformTypeIdentifiers`, `QuickLookThumbnailing`, `QuickLookUI`).

## Coding Standards
- Keep files small, modular, and under ~250 lines per file to avoid context/token bloat.
- Use MVVM architecture (`Models/`, `ViewModels/`, `Views/`, `Services/`).
- All file I/O must use `FileManager.default` asynchronously (`Task.detached` or `async/await`) so the UI never freezes on large folders.
- Always request/handle macOS permissions gracefully (show a clear permission banner if `/Users/.../Desktop` or `Documents` is restricted).

## Build & Commit Workflow (required on every build)

1. `swift build` — must finish with no errors.
2. `./build_app.sh` — refreshes the `WinFinder.app` bundle (the app runs the copied release binary; `swift build` alone leaves it stale).
3. Quit and relaunch `WinFinder.app` (`osascript -e 'quit app "WinFinder"'` then `open WinFinder.app`).
4. `git commit` the change with a descriptive message. Never commit `WinFinder.app/` or `.build/`.

