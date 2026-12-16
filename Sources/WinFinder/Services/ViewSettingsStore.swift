import Foundation

/// Everything a pane remembers about its list presentation.
struct ViewSettings: Codable, Equatable {
	var sortColumn: ExplorerViewModel.SortColumn = .name
	var sortAscending: Bool = true
	var foldersFirst: Bool = false
	var groupBy: GroupKey = .none
	var viewMode: ExplorerViewModel.ViewMode = .details
	var rowHeight: CGFloat?
	var gridIconSize: CGFloat?
	var collapsedGroupIDs: Set<String> = []
}

/// Stores per-folder view settings with parent-folder inheritance and a global fallback.
@MainActor
final class ViewSettingsStore {
	static let shared = ViewSettingsStore()

	private let defaults: UserDefaults
	private let folderSettingsKey = "WinFinder.folderViewSettings"
	private let sortColumnKey = "WinFinder.sortColumn"
	private let sortAscendingKey = "WinFinder.sortAscending"
	private let foldersFirstKey = "WinFinder.foldersFirst"
	private let groupByKey = "WinFinder.groupBy"
	private let rowHeightKey = "WinFinder.rowHeight"
	private let gridSizeKey = "WinFinder.gridIconSize"
	private let viewModeKey = "WinFinder.viewMode"

	init(defaults: UserDefaults = .standard) {
		self.defaults = defaults
	}

	/// Returns the exact folder's settings, else the nearest saved ancestor, else the last-used state.
	func settings(for url: URL) -> ViewSettings {
		let path = url.standardizedFileURL.path
		let stored = loadFolderSettings()

		if let exact = stored[path] {
			return exact
		}

		var current = URL(fileURLWithPath: path)
		while true {
			let parent = current.deletingLastPathComponent()
			if parent.path == current.path { break }
			if let inherited = stored[parent.path] {
				return inherited
			}
			current = parent
		}

		return lastSettings()
	}

	/// Saves the folder's state and updates the global last-used fallback.
	func save(_ settings: ViewSettings, for url: URL) {
		let path = url.standardizedFileURL.path
		var stored = loadFolderSettings()
		stored[path] = settings
		if let data = try? JSONEncoder().encode(stored) {
			defaults.set(data, forKey: folderSettingsKey)
		}
		saveLast(settings)
	}

	func lastSettings() -> ViewSettings {
		var settings = ViewSettings()
		if let raw = defaults.string(forKey: sortColumnKey),
			let column = ExplorerViewModel.SortColumn(rawValue: raw) {
			settings.sortColumn = column
		}
		if defaults.object(forKey: sortAscendingKey) != nil {
			settings.sortAscending = defaults.bool(forKey: sortAscendingKey)
		}
		if defaults.object(forKey: foldersFirstKey) != nil {
			settings.foldersFirst = defaults.bool(forKey: foldersFirstKey)
		}
		if let raw = defaults.string(forKey: groupByKey),
			let key = GroupKey(rawValue: raw) {
			settings.groupBy = key
		}
		if let raw = defaults.string(forKey: viewModeKey),
			let mode = ExplorerViewModel.ViewMode(rawValue: raw) {
			settings.viewMode = mode
		}
		settings.rowHeight = (defaults.object(forKey: rowHeightKey) as? NSNumber).map { CGFloat($0.doubleValue) }
		settings.gridIconSize = defaults.object(forKey: gridSizeKey) as? CGFloat
		return settings
	}

	private func loadFolderSettings() -> [String: ViewSettings] {
		guard let data = defaults.data(forKey: folderSettingsKey),
			let decoded = try? JSONDecoder().decode([String: ViewSettings].self, from: data) else {
			return [:]
		}
		return decoded
	}

	private func saveLast(_ settings: ViewSettings) {
		defaults.set(settings.sortColumn.rawValue, forKey: sortColumnKey)
		defaults.set(settings.sortAscending, forKey: sortAscendingKey)
		defaults.set(settings.foldersFirst, forKey: foldersFirstKey)
		defaults.set(settings.groupBy.rawValue, forKey: groupByKey)
		defaults.set(settings.rowHeight, forKey: rowHeightKey)
		defaults.set(settings.gridIconSize, forKey: gridSizeKey)
		defaults.set(settings.viewMode.rawValue, forKey: viewModeKey)
	}
}
