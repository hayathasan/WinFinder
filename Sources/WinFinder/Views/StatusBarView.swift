import SwiftUI

/// Bottom bar: total item count, selected item count, and selected size.
struct StatusBarView: View {
	let items: [FileItem]
	let selectedItemIDs: Set<URL>

	private var selectedItems: [FileItem] {
		items.filter { selectedItemIDs.contains($0.url) }
	}

	var body: some View {
		HStack(spacing: 6) {
			Text(itemCountLabel)
			Text("•").foregroundStyle(.tertiary)
			Text("\(selectedItems.count) selected")

			Spacer(minLength: 12)

			Text(sizeLabel)
		}
		.font(.caption)
		.foregroundStyle(.secondary)
		.monospacedDigit()
		.padding(.horizontal, 12)
		.padding(.vertical, 6)
		.background(Color(nsColor: .windowBackgroundColor))
	}

	private var itemCountLabel: String {
		items.count == 1 ? "1 item" : "\(items.count) items"
	}

	private var sizeLabel: String {
		if selectedItems.isEmpty {
			let total = items.reduce(Int64(0)) { $0 + $1.size }
			return "Total size: \(Self.format(total))"
		}
		let selectedTotal = selectedItems.reduce(Int64(0)) { $0 + $1.size }
		return "Selected size: \(Self.format(selectedTotal))"
	}

	private static func format(_ bytes: Int64) -> String {
		ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
	}
}
