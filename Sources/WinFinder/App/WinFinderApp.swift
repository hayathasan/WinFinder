import SwiftUI

@main
struct WinFinderApp: App {
	var body: some Scene {
		WindowGroup {
			MainWindowView()
		}
		.windowStyle(.titleBar)
		.defaultSize(width: 1120, height: 700)
		.commands {
			NavigationCommands()
		}
	}
}

/// Actions exposed by the focused explorer window to menu commands.
struct ExplorerActions {
	var newFolder: () -> Void
}

private struct ExplorerActionsKey: FocusedValueKey {
	typealias Value = ExplorerActions
}

extension FocusedValues {
	var explorerActions: ExplorerActions? {
		get { self[ExplorerActionsKey.self] }
		set { self[ExplorerActionsKey.self] = newValue }
	}
}

/// Menu commands that forward shortcuts to the focused explorer window.
struct NavigationCommands: Commands {
	@FocusedValue(\.addressBarActions) private var addressActions
	@FocusedValue(\.explorerActions) private var explorerActions

	var body: some Commands {
		CommandMenu("Navigate") {
			Button("Edit Address") {
				addressActions?.beginEditingPath()
			}
			.keyboardShortcut("l", modifiers: .command)

			Button("Search") {
				addressActions?.focusSearch()
			}
			.keyboardShortcut("f", modifiers: .command)

			Divider()

			Button("New Folder") {
				explorerActions?.newFolder()
			}
			.keyboardShortcut("n", modifiers: [.command, .shift])
		}
	}
}
