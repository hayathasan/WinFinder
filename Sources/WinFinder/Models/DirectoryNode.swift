import Foundation

/// A lazily-loaded node in the sidebar's expandable directory tree.
@MainActor
final class DirectoryNode: ObservableObject, Identifiable {
	let id = UUID()
	let url: URL
	let name: String
	let systemImage: String

	@Published var children: [DirectoryNode] = []
	@Published var isExpanded = false
	@Published private(set) var isLoading = false
	@Published private(set) var hasLoaded = false

	private let service: FileSystemService

	init(url: URL, name: String? = nil, systemImage: String = "folder", service: FileSystemService = FileSystemService()) {
		self.url = url
		self.name = name ?? (url.path == "/" ? "/" : url.lastPathComponent)
		self.systemImage = systemImage
		self.service = service
	}

	/// Loads immediate subdirectories once, the first time the node is expanded.
	func loadChildrenIfNeeded() async {
		guard !hasLoaded, !isLoading else { return }
		isLoading = true

		let urls = await service.subdirectoryURLs(at: url)
		guard !hasLoaded else { return }

		children = urls.map { DirectoryNode(url: $0, service: service) }
		hasLoaded = true
		isLoading = false
	}

	/// Collapses this node and every expanded descendant.
	func collapseAll() {
		isExpanded = false
		for child in children {
			child.collapseAll()
		}
	}

	/// Expands the chain of nodes leading to `target` so it becomes visible in the tree.
	func reveal(_ target: URL) async {
		let targetPath = target.standardizedFileURL.path
		let basePath = url.standardizedFileURL.path
		let prefix = basePath == "/" ? "/" : basePath + "/"
		guard targetPath.hasPrefix(prefix) else { return }

		isExpanded = true
		await loadChildrenIfNeeded()

		let remainder = String(targetPath.dropFirst(prefix.count))
		guard let component = remainder.split(separator: "/").first else { return }
		if let child = children.first(where: { $0.name == String(component) }) {
			await child.reveal(target)
		}
	}
}
