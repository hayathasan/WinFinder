import SwiftUI

/// Bottom bar: total item count, selected item count, and an on-demand size readout.
/// No size is shown until something is selected; folder sizes are only calculated
/// when the user explicitly asks for them.
struct StatusBarView: View {
	let items: [FileItem]
	let selectedItemIDs: Set<URL>
	let service: FileSystemService
	let isGrid: Bool
	@Binding var itemSize: CGFloat

	@State private var folderSize: Int64?
	@State private var isCalculatingFolderSize = false
	@State private var calculationTask: Task<Void, Never>?

	private var selectedItems: [FileItem] {
		items.filter { selectedItemIDs.contains($0.url) }
	}

	private var selectedFiles: [FileItem] {
		selectedItems.filter { !$0.isDirectory }
	}

	private var selectedFolders: [FileItem] {
		selectedItems.filter(\.isDirectory)
	}

	private var selectionKey: String {
		selectedItemIDs.map(\.path).sorted().joined(separator: "|")
	}

	var body: some View {
		HStack(spacing: 6) {
			Text(itemCountLabel)
			Text("•").foregroundStyle(.tertiary)
			Text("\(selectedItems.count) selected")

			Spacer(minLength: 12)

			if !selectedFiles.isEmpty {
				Text(fileSizeLabel)
			}

			if !selectedFolders.isEmpty {
				if !selectedFiles.isEmpty {
					Text("•").foregroundStyle(.tertiary)
				}
				if isCalculatingFolderSize {
					ProgressView()
						.controlSize(.small)
						.scaleEffect(0.6)
					Text("Folder Size: Calculating…")
				} else if let folderSize {
					Text("Folder Size: \(Self.format(folderSize))")
					folderSizeButton
				} else {
					folderSizeButton
				}
			}

			ItemSizeControl(size: $itemSize, isGrid: isGrid)
		}
		.font(.caption)
		.foregroundStyle(.secondary)
		.monospacedDigit()
		.padding(.horizontal, 12)
		.padding(.vertical, 6)
		.background(Color(nsColor: .windowBackgroundColor))
		.onChange(of: selectionKey) { _, _ in resetFolderSize() }
		.onDisappear { calculationTask?.cancel() }
	}

	private var folderSizeButton: some View {
		Button {
			calculateFolderSize()
		} label: {
			Label("Calculate Folder Size", systemImage: "arrow.clockwise")
				.labelStyle(.iconOnly)
		}
		.buttonStyle(.borderless)
		.controlSize(.small)
		.disabled(isCalculatingFolderSize)
		.help(isCalculatingFolderSize ? "Calculating folder size…" : "Calculate folder size")
	}

	private var itemCountLabel: String {
		items.count == 1 ? "1 item" : "\(items.count) items"
	}

	private var fileSizeLabel: String {
		let total = selectedFiles.reduce(Int64(0)) { $0 + $1.size }
		return "File Size: \(Self.format(total))"
	}

	private func calculateFolderSize() {
		calculationTask?.cancel()
		let folders = selectedFolders.map(\.url)
		guard !folders.isEmpty else { return }

		isCalculatingFolderSize = true
		folderSize = nil
		calculationTask = Task {
			var total: Int64 = 0
			for url in folders {
				if Task.isCancelled { return }
				total += await service.recursiveSize(of: url)
			}
			guard !Task.isCancelled else { return }
			folderSize = total
			isCalculatingFolderSize = false
		}
	}

	private func resetFolderSize() {
		calculationTask?.cancel()
		calculationTask = nil
		folderSize = nil
		isCalculatingFolderSize = false
	}

	private static func format(_ bytes: Int64) -> String {
		ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
	}
}

private struct ItemSizeControl: View {
	@Binding var size: CGFloat
	let isGrid: Bool
	private var range: ClosedRange<CGFloat> { isGrid ? 64...256 : 20...68 }
	private var step: CGFloat { isGrid ? 16 : 4 }
	private var decrease: String { isGrid ? "Smaller icons" : "Decrease row height" }
	private var increase: String { isGrid ? "Larger icons" : "Increase row height" }
	private var title: String { isGrid ? "Grid icon size" : "Row height" }

	var body: some View {
		HStack(spacing: 5) {
			Button(decrease, systemImage: "minus") {
				size = max(range.lowerBound, size - step)
			}
			.disabled(size <= range.lowerBound)
			.help(decrease)

			Slider(value: $size, in: range, step: step) {
				Text(title)
			}
			.labelsHidden()
			.frame(width: 90)
			.help("\(title) (\(Int(size)) pt)")

			Button(increase, systemImage: "plus") {
				size = min(range.upperBound, size + step)
			}
			.disabled(size >= range.upperBound)
			.help(increase)
		}
		.labelStyle(.iconOnly)
		.buttonStyle(.borderless)
		.controlSize(.small)
	}
}
