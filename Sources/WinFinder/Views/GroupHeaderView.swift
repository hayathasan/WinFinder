import SwiftUI

/// Collapsible header shown above each group in the details list and icon grid.
/// Clicking it toggles the group; the row itself is never selectable.
struct GroupHeaderView: View {
	let group: FileGroup
	@ObservedObject var viewModel: ExplorerViewModel

	private var isCollapsed: Bool {
		viewModel.isGroupCollapsed(group)
	}

	var body: some View {
		Button {
			viewModel.toggleGroupCollapsed(group)
		} label: {
			HStack(spacing: 6) {
				Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
					.font(.system(size: 9, weight: .semibold))
					.frame(width: 10)

				Text(group.title)
					.font(.caption.weight(.semibold))
					.foregroundStyle(.primary)

				Text("(\(group.items.count))")
					.font(.caption)
					.foregroundStyle(.secondary)
					.monospacedDigit()

				Spacer(minLength: 0)
			}
			.contentShape(Rectangle())
		}
		.buttonStyle(.plain)
		.contextMenu { GroupVisibilityMenu(viewModel: viewModel) }
		.padding(.vertical, 1)
		.help(isCollapsed ? "Expand \(group.title)" : "Collapse \(group.title)")
	}
}

struct GroupVisibilityMenu: View {
	@ObservedObject var viewModel: ExplorerViewModel

	var body: some View {
		Button("Collapse All") {
			viewModel.setAllGroupsCollapsed(true)
		}
		.disabled(viewModel.groups.allSatisfy { viewModel.isGroupCollapsed($0) })

		Button("Expand All") {
			viewModel.setAllGroupsCollapsed(false)
		}
		.disabled(!viewModel.groups.contains { viewModel.isGroupCollapsed($0) })
	}
}
