import SwiftUI

/// Shared column metrics so the details header and rows stay aligned.
enum FileListLayout {
	static let spacing: CGFloat = 10
	static let dateWidth: CGFloat = 132
	static let typeWidth: CGFloat = 116
	static let sizeWidth: CGFloat = 82
	static let horizontalPadding: CGFloat = 22
}

/// Center pane: sortable details table (default) or large-icon grid.
struct FileListView: View {
	@ObservedObject var viewModel: ExplorerViewModel

	var body: some View {
		Group {
			if let errorMessage = viewModel.errorMessage, viewModel.items.isEmpty {
				ContentUnavailableView(
					"Cannot Open Folder",
					systemImage: "exclamationmark.triangle",
					description: Text(errorMessage)
				)
			} else if viewModel.items.isEmpty && !viewModel.isLoading {
				ContentUnavailableView(
					"Empty Folder",
					systemImage: "folder",
					description: Text(emptyDescription)
				)
			} else {
				switch viewModel.viewMode {
				case .details:
					VStack(spacing: 0) {
						DetailsHeader(viewModel: viewModel)
						Divider()
						DetailsList(viewModel: viewModel)
					}
				case .icons:
					IconGridView(viewModel: viewModel)
				}
			}
		}
		.frame(maxWidth: .infinity, maxHeight: .infinity)
		.contextMenu { BackgroundContextMenu(viewModel: viewModel) }
	}

	private var emptyDescription: String {
		let query = viewModel.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
		if query.isEmpty {
			return "There are no items here."
		}
		return "No items match \"\(query)\"."
	}
}

// MARK: - Sortable column headers

private struct DetailsHeader: View {
	@ObservedObject var viewModel: ExplorerViewModel

	var body: some View {
		HStack(spacing: FileListLayout.spacing) {
			sortButton("Name", column: .name)
				.padding(.leading, 30)
				.frame(maxWidth: .infinity, alignment: .leading)
			sortButton("Date Modified", column: .dateModified)
				.frame(width: FileListLayout.dateWidth, alignment: .trailing)
			sortButton("Type", column: .type)
				.frame(width: FileListLayout.typeWidth, alignment: .leading)
			sortButton("Size", column: .size)
				.frame(width: FileListLayout.sizeWidth, alignment: .trailing)
		}
		.font(.caption.weight(.medium))
		.padding(.horizontal, FileListLayout.horizontalPadding)
		.padding(.vertical, 5)
		.background(Color(nsColor: .windowBackgroundColor))
	}

	private func sortButton(_ title: String, column: ExplorerViewModel.SortColumn) -> some View {
		Button {
			viewModel.toggleSort(column)
		} label: {
			HStack(spacing: 3) {
				Text(title)
				if viewModel.sortColumn == column {
					Image(systemName: viewModel.sortAscending ? "chevron.up" : "chevron.down")
						.font(.system(size: 8, weight: .bold))
				}
			}
			.foregroundStyle(viewModel.sortColumn == column ? Color.primary : Color.secondary)
			.contentShape(Rectangle())
		}
		.buttonStyle(.plain)
		.help("Sort by \(title)")
	}
}

// MARK: - Details list

private struct DetailsList: View {
	@ObservedObject var viewModel: ExplorerViewModel

	var body: some View {
		List(viewModel.items, selection: $viewModel.selectedItemIDs) { item in
			FileRow(item: item, viewModel: viewModel)
				.tag(item.url)
				.contextMenu { FileContextMenu(item: item, viewModel: viewModel) }
				.draggable(item.url)
				.modifier(FolderDropModifier(
					viewModel: viewModel,
					destination: item.url,
					enabled: item.isDirectory && viewModel.renamingItemID != item.url
				))
				.simultaneousGesture(
					TapGesture(count: 2).onEnded {
						guard viewModel.renamingItemID != item.url else { return }
						Task { await viewModel.activate(item) }
					}
				)
		}
		.listStyle(.inset)
		.contextMenu { BackgroundContextMenu(viewModel: viewModel) }
	}
}

private struct FileRow: View {
	let item: FileItem
	@ObservedObject var viewModel: ExplorerViewModel

	private var isRenaming: Bool {
		viewModel.renamingItemID == item.url
	}

	var body: some View {
		HStack(spacing: FileListLayout.spacing) {
			Image(nsImage: item.icon)
				.resizable()
				.interpolation(.high)
				.frame(width: 20, height: 20)

			if isRenaming {
				RenameTextField(
					text: $viewModel.renameDraft,
					selectStemOnly: !item.isDirectory && !item.url.pathExtension.isEmpty,
					onCommit: { Task { await viewModel.commitRename() } },
					onCancel: { viewModel.cancelRename() }
				)
				.frame(maxWidth: .infinity)
			} else {
				Text(item.name)
					.lineLimit(1)
					.truncationMode(.middle)
					.frame(maxWidth: .infinity, alignment: .leading)
			}

			Text(item.formattedDate)
				.font(.caption)
				.foregroundStyle(.secondary)
				.frame(width: FileListLayout.dateWidth, alignment: .trailing)

			Text(item.fileTypeDescription)
				.font(.caption)
				.foregroundStyle(.secondary)
				.lineLimit(1)
				.truncationMode(.tail)
				.frame(width: FileListLayout.typeWidth, alignment: .leading)

			Text(item.formattedSize)
				.font(.caption)
				.foregroundStyle(.secondary)
				.monospacedDigit()
				.frame(width: FileListLayout.sizeWidth, alignment: .trailing)
		}
		.padding(.vertical, 2)
		.opacity(rowOpacity)
	}

	/// Cut items render at 0.5 opacity, matching Windows Explorer, until pasted.
	private var rowOpacity: Double {
		if viewModel.cutItemURLs.contains(item.url) {
			return 0.5
		}
		return item.isHidden ? 0.55 : 1
	}
}
