import AppKit
import Combine
import Foundation

/// Alerts presented by the explorer window.
enum ExplorerAlert: Identifiable {
	case confirmPermanentDelete([URL])
	case error(String)
	case info(FileItem)

	var id: String {
		switch self {
		case .confirmPermanentDelete(let urls):
			return "delete:" + urls.map(\.path).joined(separator: "|")
		case .error(let message):
			return "error:" + message
		case .info(let item):
			return "info:" + item.url.path
		}
	}
}

/// Drives the explorer window: location, listing, selection, filtering, sorting and history.
@MainActor
final class ExplorerViewModel: ObservableObject {
	enum SortColumn: String {
		case name
		case dateModified
		case type
		case size
	}

	enum ViewMode: Hashable {
		case details
		case icons
	}

	// MARK: - Published state

	@Published var currentURL: URL
	@Published var items: [FileItem] = []
	@Published var selectedItemIDs: Set<URL> = []
	@Published var showHiddenFiles: Bool
	@Published var viewMode: ViewMode = .details
	@Published var sortColumn: SortColumn = .name
	@Published var sortAscending: Bool = true
	@Published var searchQuery: String = "" {
		didSet {
			guard oldValue != searchQuery else { return }
			applyFilterAndSort()
		}
	}

	/// URL of the item currently being renamed inline, if any.
	@Published var renamingItemID: URL?
	@Published var renameDraft: String = ""

	@Published private(set) var backStack: [URL] = []
	@Published private(set) var forwardStack: [URL] = []
	@Published private(set) var isLoading = false
	@Published var errorMessage: String?
	@Published var activeAlert: ExplorerAlert?
	@Published var propertiesItem: FileItem?

	/// URLs that were cut (Cmd+X) and are awaiting a paste; rendered dimmed until then.
	@Published var cutItemURLs: Set<URL> = []

	let service: FileSystemService
	let clipboard = ClipboardService()
	let quickLook = QuickLookController()
	var allItems: [FileItem] = []

	private var watcher: DirectoryWatcher?
	private var cancellables: Set<AnyCancellable> = []

	init(initialURL: URL? = nil, service: FileSystemService = FileSystemService()) {
		self.service = service
		self.currentURL = initialURL ?? service.homeURL
		self.showHiddenFiles = service.showsHiddenFiles

		let watcher = DirectoryWatcher { [weak self] in
			Task { @MainActor [weak self] in
				await self?.load()
			}
		}
		self.watcher = watcher

		$currentURL
			.sink { [weak self] url in
				self?.watcher?.watch(url: url)
			}
			.store(in: &cancellables)
	}

	// MARK: - Derived state

	var canGoBack: Bool { !backStack.isEmpty }
	var canGoForward: Bool { !forwardStack.isEmpty }
	var canGoUp: Bool { currentURL.path != "/" }

	var selectedItems: [FileItem] {
		items.filter { selectedItemIDs.contains($0.url) }
	}

	// MARK: - Loading

	/// Reads the current directory, applying the hidden-files setting and active filter/sort.
	func load() async {
		let target = currentURL
		isLoading = true

		do {
			let listed = try await service.listDirectory(at: target, includeHidden: showHiddenFiles)
			guard isSameLocation(target, currentURL) else { return }
			allItems = listed
			pruneSelection(keeping: listed)
			applyFilterAndSort()
			errorMessage = nil
		} catch {
			guard isSameLocation(target, currentURL) else { return }
			allItems = []
			items = []
			errorMessage = error.localizedDescription
		}

		if isSameLocation(target, currentURL) {
			isLoading = false
		}
	}

	// MARK: - Navigation

	func navigate(to url: URL) async {
		guard !isSameLocation(url, currentURL) else {
			await load()
			return
		}

		backStack.append(currentURL)
		forwardStack.removeAll()
		currentURL = url
		prepareForNewLocation()
		await load()
	}

	/// Replaces the current location without recording history (used by a freshly split pane).
	func reset(to url: URL) async {
		currentURL = url
		backStack.removeAll()
		forwardStack.removeAll()
		prepareForNewLocation()
		await load()
	}

	func goBack() async {
		guard let previous = backStack.popLast() else { return }
		forwardStack.append(currentURL)
		currentURL = previous
		prepareForNewLocation()
		await load()
	}

	func goForward() async {
		guard let next = forwardStack.popLast() else { return }
		backStack.append(currentURL)
		currentURL = next
		prepareForNewLocation()
		await load()
	}

	func goUp() async {
		let parent = currentURL.deletingLastPathComponent()
		guard !isSameLocation(parent, currentURL) else { return }
		await navigate(to: parent)
	}

	// MARK: - Selection & sorting

	func select(_ item: FileItem) {
		selectedItemIDs = [item.url]
	}

	func toggleSort(_ column: SortColumn) {
		if sortColumn == column {
			sortAscending.toggle()
		} else {
			sortColumn = column
			sortAscending = true
		}
		applyFilterAndSort()
	}

	// MARK: - Preferences

	/// Toggles hidden files via the service and reloads the current directory.
	func toggleHiddenFiles() {
		let newValue = service.toggleHiddenFiles()
		showHiddenFiles = newValue
		Task { await load() }
	}

	// MARK: - Filtering & sorting

	/// Applies the search filter, keeps folders grouped at the top, and sorts by the active column.
	func applyFilterAndSort() {
		let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
		var result = allItems
		if !query.isEmpty {
			result = result.filter { $0.name.localizedCaseInsensitiveContains(query) }
		}

		let column = sortColumn
		let ascending = sortAscending

		result.sort { lhs, rhs in
			if lhs.isDirectory != rhs.isDirectory {
				return lhs.isDirectory
			}

			let ordered: ComparisonResult
			switch column {
			case .name:
				ordered = lhs.name.localizedStandardCompare(rhs.name)
			case .dateModified:
				let left = lhs.dateModified ?? .distantPast
				let right = rhs.dateModified ?? .distantPast
				ordered = left == right ? .orderedSame : (left < right ? .orderedAscending : .orderedDescending)
			case .type:
				ordered = lhs.fileTypeDescription.localizedCaseInsensitiveCompare(rhs.fileTypeDescription)
			case .size:
				ordered = lhs.size == rhs.size ? .orderedSame : (lhs.size < rhs.size ? .orderedAscending : .orderedDescending)
			}

			if ordered == .orderedSame {
				return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
			}
			return ascending ? ordered == .orderedAscending : ordered == .orderedDescending
		}

		items = result
	}

	// MARK: - Private

	private func prepareForNewLocation() {
		selectedItemIDs.removeAll()
		if !searchQuery.isEmpty {
			searchQuery = ""
		}
		renamingItemID = nil
		renameDraft = ""
	}

	/// Keeps the selection intact across refreshes, dropping entries that no longer exist.
	private func pruneSelection(keeping listed: [FileItem]) {
		let existing = Set(listed.map(\.url))
		let valid = selectedItemIDs.filter { existing.contains($0) }
		if valid != selectedItemIDs {
			selectedItemIDs = valid
		}
	}

	private func isSameLocation(_ lhs: URL, _ rhs: URL) -> Bool {
		lhs.standardizedFileURL.path == rhs.standardizedFileURL.path
	}
}
