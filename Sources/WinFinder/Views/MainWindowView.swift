import AppKit
import SwiftUI

/// Windows Explorer-style layout: tab strip, sidebar, address bar, file list(s), status bar.
struct MainWindowView: View {
	@StateObject private var workspace = WorkspaceState()

	var body: some View {
		VStack(spacing: 0) {
			if let tab = workspace.activeTab {
				TabContentView(tab: tab)
			}
		}
		.frame(minWidth: 940, minHeight: 560)
		.navigationTitle("")
		.background(KeyEventCatcher(
			onKeyDown: { event in
				guard let tab = workspace.activeTab else { return false }
				return tab.activeViewModel.handleKeyDown(event)
			},
			onGlobalKeyDown: { event in handleGlobalKey(event) }
		))
		.focusedValue(\.explorerActions, ExplorerActions(
			newFolder: { workspace.createNewFolder() },
			newTab: { workspace.newTab() },
			closeTab: { workspace.closeActiveTab() },
			nextTab: { workspace.selectNextTab() },
			toggleDualPane: { workspace.toggleDualPane() }
		))
		.toolbar { toolbarContent }
	}

	// MARK: - Keyboard

	/// Tab-level shortcuts that also work while a text field has focus.
	private func handleGlobalKey(_ event: NSEvent) -> Bool {
		let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
		let keyCode = event.keyCode
		let character = event.charactersIgnoringModifiers?.lowercased()

		if flags == .command {
			switch character {
			case "t":
				workspace.newTab()
				return true
			case "w":
				workspace.closeActiveTab()
				return true
			default:
				break
			}
		}

		// Ctrl+Tab: cycle to the next tab.
		if flags == .control, keyCode == 48 {
			workspace.selectNextTab()
			return true
		}

		// F3: toggle dual-pane split view.
		if flags.isEmpty, keyCode == 99 {
			workspace.toggleDualPane()
			return true
		}

		return false
	}

	// MARK: - Toolbar

	private var tabBarWidth: CGFloat {
		min(max(CGFloat(workspace.tabs.count) * 160 + 44, 200), 520)
	}

	@ToolbarContentBuilder
	private var toolbarContent: some ToolbarContent {
		ToolbarItem(placement: .navigation) {
			HStack(spacing: 16) {
				Text("WinFinder")
					.font(.system(size: 13, weight: .semibold))
					.lineLimit(1)
					.fixedSize()
					.padding(.leading, 6)

				TabBarView(
					tabs: workspace.tabs,
					selectedTabID: workspace.selectedTabID,
					onSelect: { workspace.selectTab($0) },
					onClose: { workspace.closeTab($0) },
					onNew: { workspace.newTab() },
					onDropFiles: { urls, tabID in workspace.drop(urls: urls, ontoTab: tabID) }
				)
				.frame(width: tabBarWidth, height: 24)
			}
			.padding(.trailing, 8)
		}

		ToolbarItem(placement: .primaryAction) {
			if let viewModel = workspace.activeTab?.activeViewModel {
				ViewModePicker(viewModel: viewModel)
			}
		}

		ToolbarItem(placement: .primaryAction) {
			ThumbnailToggleButton()
		}

		ToolbarItem(placement: .primaryAction) {
			Button {
				workspace.toggleDualPane()
			} label: {
				Label(
					"Dual Pane",
					systemImage: workspace.activeTab?.isDualPane == true
						? "rectangle.split.2x1.fill"
						: "rectangle.split.2x1"
				)
			}
			.help("Toggle Dual Pane (F3)")
		}

		ToolbarItem(placement: .primaryAction) {
			Button {
				workspace.createNewFolder()
			} label: {
				Label("New Folder", systemImage: "folder.badge.plus")
			}
			.help("New Folder (⇧⌘N)")
		}
	}
}

/// View-mode picker bound to the active pane so it refreshes when panes switch.
private struct ViewModePicker: View {
	@ObservedObject var viewModel: ExplorerViewModel

	var body: some View {
		Picker("View Mode", selection: $viewModel.viewMode) {
			Image(systemName: "list.bullet")
				.help("Details")
				.tag(ExplorerViewModel.ViewMode.details)
			Image(systemName: "square.grid.2x2")
				.help("Large Icons")
				.tag(ExplorerViewModel.ViewMode.icons)
		}
		.pickerStyle(.segmented)
		.labelsHidden()
		.frame(width: 84)
		.help("Switch between Details and Large Icons views")
	}
}

/// Toggles Quick Look thumbnails in rows and grid cells; the choice persists.
private struct ThumbnailToggleButton: View {
	@ObservedObject private var thumbnails = ThumbnailService.shared

	var body: some View {
		Button {
			thumbnails.toggleShowsThumbnails()
		} label: {
			Label(
				"Thumbnails",
				systemImage: thumbnails.showsThumbnails ? "photo.fill" : "photo"
			)
		}
		.help(thumbnails.showsThumbnails ? "Hide Thumbnails" : "Show Thumbnails")
	}
}
