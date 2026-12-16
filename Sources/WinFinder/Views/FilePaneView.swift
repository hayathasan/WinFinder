import SwiftUI

/// One independent file pane: address bar, file list, status bar, and alerts.
struct FilePaneView: View {
	@ObservedObject var viewModel: ExplorerViewModel
	let isActive: Bool
	let showsActiveHighlight: Bool
	let onActivate: () -> Void

	var body: some View {
		VStack(spacing: 0) {
			AddressBarView(viewModel: viewModel)
			Divider()
			FileListView(viewModel: viewModel)
			Divider()
			StatusBarView(
				items: viewModel.items,
				selectedItemIDs: viewModel.selectedItemIDs,
				service: viewModel.service,
				isGrid: viewModel.viewMode == .icons,
				itemSize: viewModel.viewMode == .icons ? $viewModel.gridIconSize : $viewModel.rowHeight
			)
		}
		.frame(minWidth: 320, maxWidth: .infinity, maxHeight: .infinity)
		.overlay {
			if showsActiveHighlight {
				Rectangle()
					.strokeBorder(isActive ? Color.accentColor : Color.primary.opacity(0.12), lineWidth: 2)
					.allowsHitTesting(false)
			}
		}
		.contentShape(Rectangle())
		.onChange(of: viewModel.selectedItemIDs) { _, _ in onActivate() }
		.onChange(of: viewModel.currentURL) { _, _ in onActivate() }
		.alert(item: $viewModel.activeAlert) { alert in
			makeAlert(alert)
		}
		.sheet(item: $viewModel.propertiesItem) { item in
			PropertiesView(viewModel: viewModel, item: item)
		}
		.task { await viewModel.load() }
	}

	private func makeAlert(_ alert: ExplorerAlert) -> Alert {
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
}
