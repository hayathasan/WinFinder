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

