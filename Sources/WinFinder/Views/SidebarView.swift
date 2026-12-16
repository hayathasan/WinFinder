import SwiftUI

/// Left pane: Quick Access shortcuts and an expandable "This Mac" folder tree.
struct SidebarView: View {
	@ObservedObject var viewModel: ExplorerViewModel

	@State private var rootNode: DirectoryNode

	private let service = FileSystemService()

	init(viewModel: ExplorerViewModel) {
		self.viewModel = viewModel

		let service = FileSystemService()
		let rootURL = URL(fileURLWithPath: "/", isDirectory: true)
		let rootName = FileManager.default.displayName(atPath: "/")
		let root = DirectoryNode(
			url: rootURL,
			name: rootName.isEmpty ? "/" : rootName,
			systemImage: "internaldrive",
			service: service
		)
		_rootNode = State(initialValue: root)
	}

	var body: some View {
		ScrollView {
			VStack(alignment: .leading, spacing: 2) {
				sectionHeader("Quick Access")

				ForEach(quickAccess) { entry in
					SidebarRow(
						icon: entry.icon,
						title: entry.title,
						tint: entry.tint,
						isSelected: isSelected(entry.url)
					) {
						Task { await viewModel.navigate(to: entry.url) }
					}
					.modifier(FolderDropModifier(viewModel: viewModel, destination: entry.url, enabled: true))
				}

				HStack(spacing: 4) {
					sectionHeader("This Mac")
					Spacer(minLength: 0)
					TreeExpansionButton(node: rootNode)
						.padding(.trailing, 8)
						.padding(.bottom, 4)
				}
				.padding(.top, 14)

				DirectoryTreeRow(node: rootNode, viewModel: viewModel)
			}
			.padding(.horizontal, 8)
			.padding(.vertical, 10)
			.frame(maxWidth: .infinity, alignment: .leading)
		}
		.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
		.background(.regularMaterial)
		.task(id: viewModel.currentURL) {
			await rootNode.reveal(viewModel.currentURL)
		}
	}

	// MARK: - Quick Access

	private struct QuickAccessEntry: Identifiable {
		let title: String
		let icon: String
		let tint: Color
		let url: URL
		var id: String { title }
	}

	private var quickAccess: [QuickAccessEntry] {
		[
			QuickAccessEntry(title: "Home", icon: "house.fill", tint: .blue, url: service.homeURL),
			QuickAccessEntry(title: "Desktop", icon: "desktopcomputer", tint: .teal, url: service.desktopURL),
			QuickAccessEntry(title: "Documents", icon: "doc.fill", tint: .orange, url: service.documentsURL),
			QuickAccessEntry(title: "Downloads", icon: "arrow.down.circle.fill", tint: .green, url: service.downloadsURL),
			QuickAccessEntry(title: "Applications", icon: "square.grid.2x2.fill", tint: .pink, url: service.applicationsURL),
			QuickAccessEntry(title: "Volumes", icon: "externaldrive.fill", tint: .gray, url: service.volumesURL)
		]
	}

	// MARK: - Helpers

	private func sectionHeader(_ title: String) -> some View {
		Text(title)
			.font(.caption.weight(.semibold))
			.foregroundStyle(.secondary)
			.padding(.horizontal, 8)
			.padding(.bottom, 4)
	}

	private func isSelected(_ url: URL) -> Bool {
		viewModel.currentURL.standardizedFileURL.path == url.standardizedFileURL.path
	}
}

// MARK: - Tree header

/// Collapses the whole tree, or re-expands the root when everything is collapsed.
private struct TreeExpansionButton: View {
	@ObservedObject var node: DirectoryNode

	var body: some View {
		Button {
			if node.isExpanded {
				node.collapseAll()
			} else {
				node.isExpanded = true
				Task { await node.loadChildrenIfNeeded() }
			}
		} label: {
			Image(systemName: node.isExpanded ? "chevron.up" : "chevron.down")
				.font(.system(size: 9, weight: .bold))
				.foregroundStyle(.secondary)
				.frame(width: 18, height: 18)
				.contentShape(Rectangle())
		}
		.buttonStyle(.plain)
		.help(node.isExpanded ? "Collapse All Folders" : "Expand Folders")
	}
}

// MARK: - Tree row

private struct DirectoryTreeRow: View {
	@ObservedObject var node: DirectoryNode
	@ObservedObject var viewModel: ExplorerViewModel
	var depth: Int = 0

	private let indentPerLevel: CGFloat = 14

	var body: some View {
		VStack(alignment: .leading, spacing: 2) {
			HStack(spacing: 2) {
				Button {
					node.isExpanded.toggle()
				} label: {
					Image(systemName: "chevron.right")
						.font(.system(size: 9, weight: .bold))
						.foregroundStyle(.secondary)
						.rotationEffect(.degrees(node.isExpanded ? 90 : 0))
						.frame(width: 18, height: 18)
						.contentShape(Rectangle())
				}
				.buttonStyle(.plain)
				.help(node.isExpanded ? "Collapse" : "Expand")
				.opacity(showsDisclosure ? 1 : 0)

				SidebarRow(
					icon: node.systemImage,
					title: node.name,
					tint: .accentColor,
					isSelected: isSelected
				) {
					Task { await viewModel.navigate(to: node.url) }
				}
				.modifier(FolderDropModifier(viewModel: viewModel, destination: node.url, enabled: node.url.path != "/"))
			}
			.padding(.leading, CGFloat(depth) * indentPerLevel)

			if node.isExpanded {
				ForEach(node.children) { child in
					DirectoryTreeRow(node: child, viewModel: viewModel, depth: depth + 1)
				}
			}
		}
		.onChange(of: node.isExpanded) { _, expanded in
			guard expanded else { return }
			Task { await node.loadChildrenIfNeeded() }
		}
	}

	private var showsDisclosure: Bool {
		!node.hasLoaded || !node.children.isEmpty
	}

	private var isSelected: Bool {
		viewModel.currentURL.standardizedFileURL.path == node.url.standardizedFileURL.path
	}
}

// MARK: - Row

private struct SidebarRow: View {
	let icon: String
	let title: String
	let tint: Color
	let isSelected: Bool
	let action: () -> Void

	@State private var isHovering = false

	var body: some View {
		Button(action: action) {
			HStack(spacing: 8) {
				Image(systemName: icon)
					.foregroundStyle(isSelected ? Color.white : tint)
					.frame(width: 18)
				Text(title)
					.lineLimit(1)
					.truncationMode(.middle)
					.foregroundStyle(isSelected ? Color.white : Color.primary)
				Spacer(minLength: 0)
			}
			.padding(.vertical, 5)
			.padding(.horizontal, 8)
			.frame(maxWidth: .infinity, alignment: .leading)
			.background(
				RoundedRectangle(cornerRadius: 5)
					.fill(backgroundColor)
			)
			.contentShape(RoundedRectangle(cornerRadius: 5))
		}
		.buttonStyle(.plain)
		.onHover { isHovering = $0 }
	}

	private var backgroundColor: Color {
		if isSelected { return .accentColor }
		return isHovering ? Color.primary.opacity(0.08) : .clear
	}
}
