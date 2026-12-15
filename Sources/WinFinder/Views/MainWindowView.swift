import SwiftUI

/// Windows Explorer-style layout: sidebar, address bar, file list, status bar.
struct MainWindowView: View {
	@StateObject private var viewModel = ExplorerViewModel()

	var body: some View {
		HSplitView {
			SidebarView(viewModel: viewModel)
				.frame(minWidth: 190, idealWidth: 230, maxWidth: 320, maxHeight: .infinity)

			VStack(spacing: 0) {
				AddressBarView(viewModel: viewModel)
				Divider()
				FileListView(viewModel: viewModel)
				Divider()
				StatusBarView(items: viewModel.items, selectedItemIDs: viewModel.selectedItemIDs)
			}
			.frame(minWidth: 600, maxWidth: .infinity, maxHeight: .infinity)
		}
		.frame(minWidth: 940, minHeight: 560)
		.background(KeyEventCatcher { event in viewModel.handleKeyDown(event) })
		.focusedValue(\.explorerActions, ExplorerActions(newFolder: {
			Task { await viewModel.createNewFolder() }
		}))
		.toolbar { toolbarContent }
		.alert(item: $viewModel.activeAlert) { alert in
			switch alert {
			case .confirmPermanentDelete(let urls):
				let message = urls.count == 1
					? "“\(urls[0].lastPathComponent)” will be deleted immediately. You can’t undo this action."
					: "\(urls.count) items will be deleted immediately. You can’t undo this action."
				return Alert(
					title: Text("Delete Permanently?"),
					message: Text(message),
					primaryButton: .destructive(Text("Delete")) {
						Task { await viewModel.permanentlyDelete(urls) }
					},
					secondaryButton: .cancel()
				)
			case .error(let message):
				return Alert(
					title: Text("Operation Failed"),
					message: Text(message),
					dismissButton: .default(Text("OK"))
				)
			case .info(let item):
				let details = [
					"Path: \(item.url.path)",
					"Kind: \(item.fileTypeDescription)",
					"Size: \(item.isDirectory ? "--" : item.formattedSize)",
					"Modified: \(item.formattedDate)",
					"Hidden: \(item.isHidden ? "Yes" : "No")"
				].joined(separator: "\n")
				return Alert(
					title: Text(item.name),
					message: Text(details),
					dismissButton: .default(Text("OK"))
				)
			}
		}
		.task { await viewModel.load() }
	}

	// MARK: - Toolbar

	@ToolbarContentBuilder
	private var toolbarContent: some ToolbarContent {
		ToolbarItem(placement: .primaryAction) {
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

		ToolbarItem(placement: .primaryAction) {
			Button {
				Task { await viewModel.createNewFolder() }
			} label: {
				Label("New Folder", systemImage: "folder.badge.plus")
			}
			.help("New Folder (⇧⌘N)")
		}
	}
}
