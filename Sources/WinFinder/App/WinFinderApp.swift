import SwiftUI

@main
struct WinFinderApp: App {
	var body: some Scene {
		WindowGroup {
			MainWindowView()
		}
		.windowStyle(.titleBar)
		.windowToolbarStyle(.unifiedCompact)
		.defaultSize(width: 1120, height: 700)
		.commands {
			NavigationCommands()
		}
	}
}

/// Actions exposed by the focused explorer window to menu commands.
struct ExplorerActions {
	var newFolder: () -> Void
	var newTab: () -> Void
	var closeTab: () -> Void
	var nextTab: () -> Void
	var toggleDualPane: () -> Void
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

		CommandMenu("Tabs") {
			Button("New Tab") {
				explorerActions?.newTab()
			}
			.keyboardShortcut("t", modifiers: .command)

			Button("Close Tab") {
				explorerActions?.closeTab()
			}
			.keyboardShortcut("w", modifiers: .command)

			Button("Next Tab") {
				explorerActions?.nextTab()
			}
			.keyboardShortcut(.tab, modifiers: .control)

			Divider()

			Button("Toggle Dual Pane") {
				explorerActions?.toggleDualPane()
			}
		}
	}
}
