import SwiftUI

/// Large-icon grid view, toggled from the toolbar.
struct IconGridView: View {
	@ObservedObject var viewModel: ExplorerViewModel

	@State private var rowFrames: [URL: CGRect] = [:]
	@State private var marqueeRect: CGRect?

	private let columns = [GridItem(.adaptive(minimum: 148, maximum: 180), spacing: 8)]

	var body: some View {
		ScrollView {
			if viewModel.groups.isEmpty {
				LazyVGrid(columns: columns, spacing: 12) {
					ForEach(viewModel.items) { item in
						IconCell(item: item, viewModel: viewModel)
					}
				}
				.padding(16)
			} else {
				groupedContent
			}
		}
		.coordinateSpace(name: "iconGrid")
		.onPreferenceChange(RowFramePreferenceKey.self) { rowFrames = $0 }
		.frame(maxWidth: .infinity, maxHeight: .infinity)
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
	}

	/// One lazy grid per group so headers span the full width.
	private var groupedContent: some View {
		LazyVStack(alignment: .leading, spacing: 14) {
			ForEach(viewModel.groups) { group in
				GroupHeaderView(group: group, viewModel: viewModel)
					.padding(.horizontal, 4)

				if !viewModel.isGroupCollapsed(group) {
					LazyVGrid(columns: columns, spacing: 12) {
						ForEach(group.items) { item in
							IconCell(item: item, viewModel: viewModel)
						}
					}
				}
			}
		}
		.padding(16)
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
			ThumbnailView(item: item, pointSize: FileListLayout.gridIconSize)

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
		.frame(maxWidth: .infinity, minHeight: 170, alignment: .top)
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
		.background(
			GeometryReader { proxy in
				Color.clear.preference(
					key: RowFramePreferenceKey.self,
					value: [item.url: proxy.frame(in: .named("iconGrid"))]
				)
			}
		)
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
