import SwiftUI

/// Shared column metrics so the details header and rows stay aligned.
enum FileListLayout {
	static let spacing: CGFloat = 10
	static let dateWidth: CGFloat = 132
	static let typeWidth: CGFloat = 116
	static let sizeWidth: CGFloat = 82
	static let horizontalPadding: CGFloat = 22
	static func rowIconSize(for height: CGFloat) -> CGFloat { height - 4 }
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
				.padding(.leading, FileListLayout.rowIconSize(for: viewModel.rowHeight) + FileListLayout.spacing)
				.frame(maxWidth: .infinity, alignment: .leading)
			sortButton("Date Modified", column: .dateModified)
				.frame(width: FileListLayout.dateWidth, alignment: .trailing)
			sortButton("Date Created", column: .dateCreated)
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

	@State private var rowFrames: [URL: CGRect] = [:]
	@State private var marqueeRect: CGRect?

	var body: some View {
		Group {
			if viewModel.groups.isEmpty {
				List(viewModel.items, selection: $viewModel.selectedItemIDs) { item in
					row(for: item)
				}
			} else {
				List(selection: $viewModel.selectedItemIDs) {
					ForEach(viewModel.groups) { group in
						Section {
							if !viewModel.isGroupCollapsed(group) {
								ForEach(group.items) { item in
									row(for: item)
								}
							}
						} header: {
							GroupHeaderView(group: group, viewModel: viewModel)
						}
					}
				}
			}
		}
		.coordinateSpace(name: "fileList")
		.onPreferenceChange(RowFramePreferenceKey.self) { rowFrames = $0 }
		.listStyle(.inset)
		.environment(\.defaultMinListRowHeight, viewModel.rowHeight)
		.contextMenu { BackgroundContextMenu(viewModel: viewModel) }
		.overlay {
			if let marqueeRect {
				Rectangle()
					.fill(Color.accentColor.opacity(0.12))
					.overlay(
						Rectangle()
							.strokeBorder(Color.accentColor, lineWidth: 1)
					)
					.frame(width: marqueeRect.width, height: marqueeRect.height)
					.position(x: marqueeRect.midX, y: marqueeRect.midY)
					.allowsHitTesting(false)
			}
		}
		.overlay(MarqueeSelectView(rowFrames: rowFrames) { rect, urls in
			marqueeRect = rect
			viewModel.selectedItemIDs = urls
		})
		.background(FileListDoubleClickMonitor(rowFrames: rowFrames) { url in
			guard viewModel.renamingItemID == nil else { return }

			let target: FileItem?
			if let url, let item = viewModel.items.first(where: { $0.url == url }) {
				viewModel.selectedItemIDs = [url]
				target = item
			} else {
				target = viewModel.selectedItems.first
			}

			guard let target else { return }
			Task { await viewModel.activate(target) }
		})
	}

	private func row(for item: FileItem) -> some View {
		FileRowView(item: item, viewModel: viewModel)
			.tag(item.url)
			.contextMenu { FileContextMenu(item: item, viewModel: viewModel) }
			.draggable(item.url)
			.modifier(FolderDropModifier(
				viewModel: viewModel,
				destination: item.url,
				enabled: item.isDirectory && viewModel.renamingItemID != item.url
			))
			.background(
				GeometryReader { proxy in
					Color.clear.preference(
						key: RowFramePreferenceKey.self,
						value: [item.url: proxy.frame(in: .named("fileList"))]
					)
				}
			)
	}
}



private struct FileRowView: View {
	let item: FileItem
	@ObservedObject var viewModel: ExplorerViewModel

	private var isRenaming: Bool {
		viewModel.renamingItemID == item.url
	}

	var body: some View {
		HStack(spacing: FileListLayout.spacing) {
			ThumbnailView(item: item, pointSize: FileListLayout.rowIconSize(for: viewModel.rowHeight))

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

			Text(item.formattedDateCreated)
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
		.frame(minHeight: viewModel.rowHeight)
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
