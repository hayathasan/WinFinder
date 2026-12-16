import SwiftUI

/// Fixed metrics for the large-icon grid.
private enum GridMetrics {
	static let minimumCellWidth: CGFloat = 148
	static let cellHeight: CGFloat = 178
	static let cellSpacing: CGFloat = 8
	static let rowSpacing: CGFloat = 12
	static let sectionSpacing: CGFloat = 14
	static let contentPadding: CGFloat = 16
}

/// Large-icon grid view, toggled from the toolbar.
///
/// Items are chunked into fixed-height rows inside a single `LazyVStack`.
/// An earlier version nested one `LazyVGrid` per group inside that stack; nested
/// lazy layouts make SwiftUI re-measure every cell on each layout pass, and
/// combined with per-cell frame preferences that hung folders with hundreds of
/// files (for example Downloads). One lazy axis keeps layout cost proportional
/// to the visible rows.
struct IconGridView: View {
	@ObservedObject var viewModel: ExplorerViewModel

	@State private var rowFrames: [URL: CGRect] = [:]
	@State private var marqueeRect: CGRect?

	var body: some View {
		GeometryReader { proxy in
			let grid = GridSections(width: proxy.size.width, viewModel: viewModel)

			ScrollView {
				LazyVStack(alignment: .leading, spacing: 0) {
					ForEach(grid.sections) { section in
						if let group = section.group {
							GroupHeaderView(group: group, viewModel: viewModel)
								.padding(.horizontal, 4)
								.padding(.top, section.isFirst ? 0 : GridMetrics.sectionSpacing)
								.padding(.bottom, GridMetrics.sectionSpacing)
						}

						ForEach(section.rows) { row in
							IconRow(row: row, cellWidth: grid.cellWidth, viewModel: viewModel)
								.padding(.bottom, GridMetrics.rowSpacing)
						}
					}
				}
				.padding(GridMetrics.contentPadding)
				.frame(maxWidth: .infinity, alignment: .leading)
			}
			.coordinateSpace(name: "iconGrid")
			.onPreferenceChange(RowFramePreferenceKey.self) { rowFrames = $0 }
		}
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
}

// MARK: - Row layout

private struct GridRow: Identifiable {
	let id: String
	let items: [FileItem]
}

private struct GridSection: Identifiable {
	let id: String
	let group: FileGroup?
	let rows: [GridRow]
	let isFirst: Bool
}

/// Chunks the visible items into rows that are at most one screen wide, using the
/// same cell width for every row so each cell can be measured exactly once.
@MainActor
private struct GridSections {
	let cellWidth: CGFloat
	let sections: [GridSection]

	init(width: CGFloat, viewModel: ExplorerViewModel) {
		let spacing = GridMetrics.cellSpacing
		let available = max(width - GridMetrics.contentPadding * 2, GridMetrics.minimumCellWidth)
		let columns = max(1, Int((available + spacing) / (GridMetrics.minimumCellWidth + spacing)))
		let width = (available - spacing * CGFloat(columns - 1)) / CGFloat(columns)
		self.cellWidth = width

		if viewModel.groups.isEmpty {
			sections = [
				GridSection(
					id: "all",
					group: nil,
					rows: Self.rows(for: viewModel.items, columns: columns, idPrefix: "all"),
					isFirst: true
				)
			]
		} else {
			sections = viewModel.groups.enumerated().map { index, group in
				let isCollapsed = viewModel.isGroupCollapsed(group)
				return GridSection(
					id: "group:\(group.id)",
					group: group,
					rows: isCollapsed
						? []
						: Self.rows(for: group.items, columns: columns, idPrefix: group.id),
					isFirst: index == 0
				)
			}
		}
	}

	private static func rows(
		for items: [FileItem],
		columns: Int,
		idPrefix: String
	) -> [GridRow] {
		guard !items.isEmpty else { return [] }
		return stride(from: 0, to: items.count, by: columns).map { start in
			let end = min(start + columns, items.count)
			return GridRow(
				id: "\(idPrefix)#\(start)",
				items: Array(items[start..<end])
			)
		}
	}
}

// MARK: - Rows and cells

private struct IconRow: View {
	let row: GridRow
	let cellWidth: CGFloat
	@ObservedObject var viewModel: ExplorerViewModel

	var body: some View {
		HStack(spacing: GridMetrics.cellSpacing) {
			ForEach(row.items) { item in
				IconCell(item: item, viewModel: viewModel, cellWidth: cellWidth)
			}
		}
		.frame(maxWidth: .infinity, alignment: .leading)
		.background(
			GeometryReader { proxy in
				Color.clear.preference(
					key: RowFramePreferenceKey.self,
					value: frames(in: proxy.frame(in: .named("iconGrid")))
				)
			}
		)
	}

	/// Frames for every cell in the row, derived from the row's own rect so the
	/// grid needs one geometry reader per row instead of one per cell.
	private func frames(in rect: CGRect) -> [URL: CGRect] {
		var frames: [URL: CGRect] = [:]
		frames.reserveCapacity(row.items.count)
		for (index, item) in row.items.enumerated() {
			frames[item.url] = CGRect(
				x: rect.minX + CGFloat(index) * (cellWidth + GridMetrics.cellSpacing),
				y: rect.minY,
				width: cellWidth,
				height: rect.height
			)
		}
		return frames
	}
}

private struct IconCell: View {
	let item: FileItem
	@ObservedObject var viewModel: ExplorerViewModel
	let cellWidth: CGFloat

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
		.frame(width: cellWidth, height: GridMetrics.cellHeight, alignment: .top)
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
