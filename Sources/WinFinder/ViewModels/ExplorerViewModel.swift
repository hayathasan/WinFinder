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
	enum SortColumn: String, CaseIterable, Codable {
		case name
		case dateModified
		case dateCreated
		case type
		case size

		var title: String {
			switch self {
			case .name: return "Name"
			case .dateModified: return "Date Modified"
			case .dateCreated: return "Date Created"
			case .type: return "Type"
			case .size: return "Size"
			}
		}
	}

	enum ViewMode: String, Codable, Hashable {
		case details
		case icons
	}

	// MARK: - Published state

	@Published var currentURL: URL
	@Published var items: [FileItem] = []
	/// Buckets of `items` when `groupBy != .none`; empty for a flat list.
	@Published private(set) var groups: [FileGroup] = []
	/// Group IDs the user has collapsed, persisted per folder.
	@Published private(set) var collapsedGroupIDs: Set<String> = []
	@Published var selectedItemIDs: Set<URL> = []
	@Published var showHiddenFiles: Bool
	@Published var rowHeight: CGFloat = 36 {
		didSet {
			guard !isApplyingSettings, oldValue != rowHeight else { return }
			persistSettings()
		}
	}
	@Published var gridIconSize: CGFloat = 128 {
		didSet {
			guard !isApplyingSettings, oldValue != gridIconSize else { return }
			persistSettings()
		}
	}
	@Published var viewMode: ViewMode = .details {
		didSet {
			guard !isApplyingSettings, oldValue != viewMode else { return }
			persistSettings()
		}
	}
	@Published var sortColumn: SortColumn = .name {
		didSet {
			guard !isApplyingSettings, oldValue != sortColumn else { return }
			persistSettings()
			applyFilterAndSort()
		}
	}
	@Published var sortAscending: Bool = true {
		didSet {
			guard !isApplyingSettings, oldValue != sortAscending else { return }
			persistSettings()
			applyFilterAndSort()
		}
	}
	/// Windows-style: off by default so folders sort together with files.
	@Published var foldersFirst: Bool = false {
		didSet {
			guard !isApplyingSettings, oldValue != foldersFirst else { return }
			persistSettings()
			applyFilterAndSort()
		}
	}
	/// Buckets the list under group headers; `.none` keeps a flat list.
	@Published var groupBy: GroupKey = .none {
		didSet {
			guard !isApplyingSettings, oldValue != groupBy else { return }
			collapsedGroupIDs.removeAll()
			persistSettings()
			applyFilterAndSort()
		}
	}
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
	private var isApplyingSettings = false

	init(initialURL: URL? = nil, service: FileSystemService = FileSystemService()) {
		let startURL = initialURL ?? service.homeURL
		self.service = service
		self.currentURL = startURL
		self.showHiddenFiles = service.showsHiddenFiles

		let settings = ViewSettingsStore.shared.settings(for: startURL)
		self.sortColumn = settings.sortColumn
		self.sortAscending = settings.sortAscending
		self.foldersFirst = settings.foldersFirst
		self.groupBy = settings.groupBy
		self.viewMode = settings.viewMode
		rowHeight = settings.rowHeight ?? 36
		gridIconSize = settings.gridIconSize ?? 128
		self.collapsedGroupIDs = settings.collapsedGroupIDs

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

	/// Visible row order: group headers interleaved with their items.
	var rows: [FileRow] {
		guard !groups.isEmpty else { return items.map(FileRow.item) }
		return groups.flatMap { group in
			[FileRow.header(group)] + group.items.map(FileRow.item)
		}
	}

	/// Items currently visible, skipping groups the user collapsed.
	var visibleItems: [FileItem] {
		guard !groups.isEmpty else { return items }
		return groups.filter { !isGroupCollapsed($0) }.flatMap(\.items)
	}

	func isGroupCollapsed(_ group: FileGroup) -> Bool {
		collapsedGroupIDs.contains(group.id)
	}

	/// Collapses or expands a group; hidden items are removed from the selection.
	func toggleGroupCollapsed(_ group: FileGroup) {
		if collapsedGroupIDs.contains(group.id) {
			collapsedGroupIDs.remove(group.id)
		} else {
			collapsedGroupIDs.insert(group.id)
			let hidden = Set(group.items.map(\.url))
			selectedItemIDs = selectedItemIDs.subtracting(hidden)
		}
		persistSettings()
	}

	func setAllGroupsCollapsed(_ collapsed: Bool) {
		let ids = groups.map(\.id)
		if collapsed {
			collapsedGroupIDs.formUnion(ids)
			selectedItemIDs.removeAll()
		} else {
			collapsedGroupIDs.subtract(ids)
		}
		persistSettings()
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
		applyStoredSettings(for: url)
		await load()
	}

	/// Replaces the current location without recording history (used by a freshly split pane).
	func reset(to url: URL) async {
		currentURL = url
		backStack.removeAll()
		forwardStack.removeAll()
		prepareForNewLocation()
		applyStoredSettings(for: url)
		await load()
	}

	func goBack() async {
		guard let previous = backStack.popLast() else { return }
		forwardStack.append(currentURL)
		currentURL = previous
		prepareForNewLocation()
		applyStoredSettings(for: previous)
		await load()
	}

	func goForward() async {
		guard let next = forwardStack.popLast() else { return }
		backStack.append(currentURL)
		currentURL = next
		prepareForNewLocation()
		applyStoredSettings(for: next)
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
	}

	func setSortDirection(ascending: Bool) {
		sortAscending = ascending
	}

	/// Selects a sort key from the menu; unlike a header click it never flips direction.
	func sort(by column: SortColumn) {
		guard sortColumn != column else { return }
		sortColumn = column
		sortAscending = true
	}

	func toggleFoldersFirst() {
		foldersFirst.toggle()
	}

	func setFoldersFirst(_ on: Bool) {
		foldersFirst = on
	}

	func setGroupBy(_ key: GroupKey) {
		groupBy = key
	}

	// MARK: - Preferences

	/// Toggles hidden files via the service and reloads the current directory.
	func toggleHiddenFiles() {
		let newValue = service.toggleHiddenFiles()
		showHiddenFiles = newValue
		Task { await load() }
	}

	// MARK: - Filtering & sorting

	/// Applies the search filter, optional folders-first grouping, and sorts by the active column.
	func applyFilterAndSort() {
		let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
		var result = allItems
		if !query.isEmpty {
			result = result.filter { $0.name.localizedCaseInsensitiveContains(query) }
		}

		let column = sortColumn
		let ascending = sortAscending
		let foldersFirst = self.foldersFirst

		result.sort { lhs, rhs in
			if foldersFirst, lhs.isDirectory != rhs.isDirectory {
				return lhs.isDirectory
			}

			let ordered: ComparisonResult
			switch column {
			case .name:
				ordered = lhs.name.localizedStandardCompare(rhs.name)
			case .dateModified:
				ordered = Self.compareDates(lhs.dateModified, rhs.dateModified)
			case .dateCreated:
				ordered = Self.compareDates(lhs.dateCreated, rhs.dateCreated)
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
		groups = Grouping.groups(for: result, by: groupBy, ascending: sortAscending)
	}

	// MARK: - Private

	private func applyStoredSettings(for url: URL) {
		let settings = ViewSettingsStore.shared.settings(for: url)
		isApplyingSettings = true
		sortColumn = settings.sortColumn
		sortAscending = settings.sortAscending
		foldersFirst = settings.foldersFirst
		groupBy = settings.groupBy
		viewMode = settings.viewMode
		rowHeight = settings.rowHeight ?? 36
		gridIconSize = settings.gridIconSize ?? 128
		collapsedGroupIDs = settings.collapsedGroupIDs
		isApplyingSettings = false
	}

	private func persistSettings() {
		let settings = ViewSettings(
			sortColumn: sortColumn,
			sortAscending: sortAscending,
			foldersFirst: foldersFirst,
			groupBy: groupBy,
			viewMode: viewMode,
			rowHeight: rowHeight,
			gridIconSize: gridIconSize,
			collapsedGroupIDs: collapsedGroupIDs
		)
		ViewSettingsStore.shared.save(settings, for: currentURL)
	}

	private func prepareForNewLocation() {
		selectedItemIDs.removeAll()
		collapsedGroupIDs.removeAll()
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

	private static func compareDates(_ lhs: Date?, _ rhs: Date?) -> ComparisonResult {
		let left = lhs ?? .distantPast
		let right = rhs ?? .distantPast
		if left == right { return .orderedSame }
		return left < right ? .orderedAscending : .orderedDescending
	}
}
