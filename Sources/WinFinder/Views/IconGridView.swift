import SwiftUI

/// Large-icon grid view, toggled from the toolbar.
struct IconGridView: View {
	@ObservedObject var viewModel: ExplorerViewModel

	private let columns = [GridItem(.adaptive(minimum: 100, maximum: 132), spacing: 8)]

	var body: some View {
		ScrollView {
			LazyVGrid(columns: columns, spacing: 12) {
				ForEach(viewModel.items) { item in
					IconCell(item: item, viewModel: viewModel)
				}
			}
			.padding(16)
		}
		.frame(maxWidth: .infinity, maxHeight: .infinity)
		.contextMenu { BackgroundContextMenu(viewModel: viewModel) }
	}
}

private struct IconCell: View {
	let item: FileItem
	@ObservedObject var viewModel: ExplorerViewModel

	private var isSelected: Bool {
		viewModel.selectedItemIDs.contains(item.url)
	}

	private var isRenaming: Bool {
		viewModel.renamingItemID == item.url
	}

	var body: some View {
		VStack(spacing: 6) {
			Image(nsImage: item.icon)
				.resizable()
				.interpolation(.high)
				.frame(width: 64, height: 64)

			if isRenaming {
				RenameTextField(
					text: $viewModel.renameDraft,
					selectStemOnly: !item.isDirectory && !item.url.pathExtension.isEmpty,
					onCommit: { Task { await viewModel.commitRename() } },
					onCancel: { viewModel.cancelRename() }
				)
				.frame(height: 22)
			} else {
				Text(item.name)
					.font(.caption)
					.multilineTextAlignment(.center)
					.lineLimit(2)
					.truncationMode(.middle)
					.foregroundStyle(isSelected ? Color.white : Color.primary)
			}
		}
		.padding(8)
		.frame(maxWidth: .infinity, minHeight: 110, alignment: .top)
		.background(
			RoundedRectangle(cornerRadius: 6)
				.fill(isSelected ? Color.accentColor : Color.clear)
		)
		.contentShape(RoundedRectangle(cornerRadius: 6))
		.onTapGesture(count: 2) {
			guard !isRenaming else { return }
			Task { await viewModel.activate(item) }
		}
		.onTapGesture(count: 1) {
			guard !isRenaming else { return }
			viewModel.select(item)
		}
		.contextMenu { FileContextMenu(item: item, viewModel: viewModel) }
		.draggable(item.url)
		.modifier(FolderDropModifier(
			viewModel: viewModel,
			destination: item.url,
			enabled: item.isDirectory && !isRenaming
		))
		.opacity(cellOpacity)
		.help(item.name)
	}

	private var cellOpacity: Double {
		if viewModel.cutItemURLs.contains(item.url) {
			return 0.5
		}
		return item.isHidden ? 0.55 : 1
	}
}
