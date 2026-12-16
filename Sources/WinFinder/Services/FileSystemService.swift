import AppKit
import Foundation

/// Asynchronous wrapper around the local file system.
struct FileSystemService {
	private static let showHiddenDefaultsKey = "WinFinder.showHiddenFiles"

	// MARK: - Well-known locations

	var homeURL: URL {
		FileManager.default.homeDirectoryForCurrentUser
	}

	var desktopURL: URL {
		directoryURL(.desktopDirectory, fallback: "Desktop")
	}

	var documentsURL: URL {
		directoryURL(.documentDirectory, fallback: "Documents")
	}

	var downloadsURL: URL {
		directoryURL(.downloadsDirectory, fallback: "Downloads")
	}

	var applicationsURL: URL {
		URL(fileURLWithPath: "/Applications", isDirectory: true)
	}

	var volumesURL: URL {
		URL(fileURLWithPath: "/Volumes", isDirectory: true)
	}

	// MARK: - Directory listing

	/// Lists the immediate contents of `url`, sorted with folders first and then by name.
	/// The work runs off the caller's actor so large directories never block the UI.
	func listDirectory(at url: URL, includeHidden: Bool) async throws -> [FileItem] {
		try await Task.detached(priority: .userInitiated) {
			try Self.contents(of: url, includeHidden: includeHidden)
		}.value
	}

	/// Lists immediate subdirectories of `url` for the sidebar tree, sorted by name.
	/// Hidden folders, packages, and unreadable entries are skipped.
	func subdirectoryURLs(at url: URL) async -> [URL] {
		await Task.detached(priority: .utility) { () -> [URL] in
			let keys: [URLResourceKey] = [.isDirectoryKey, .isPackageKey, .nameKey]
			guard let urls = try? FileManager.default.contentsOfDirectory(
				at: url,
				includingPropertiesForKeys: keys,
				options: [.skipsHiddenFiles, .skipsPackageDescendants]
			) else {
				return []
			}

			return urls
				.filter { candidate in
					guard let values = try? candidate.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey]) else {
						return false
					}
					return (values.isDirectory ?? false) && !(values.isPackage ?? false)
				}
				.sorted { lhs, rhs in
					lhs.lastPathComponent.localizedCaseInsensitiveCompare(rhs.lastPathComponent) == .orderedAscending
				}
		}.value
	}

	// MARK: - Modifying items

	/// Creates a uniquely named folder inside `directory` and returns its URL.
	func createFolder(named name: String, in directory: URL) async throws -> URL {
		try await Task.detached(priority: .userInitiated) {
			let fileManager = FileManager.default
			var candidate = name
			var counter = 2
			var url = directory.appendingPathComponent(candidate, isDirectory: true)
			while fileManager.fileExists(atPath: url.path) {
				candidate = "\(name) \(counter)"
				url = directory.appendingPathComponent(candidate, isDirectory: true)
				counter += 1
			}
			try fileManager.createDirectory(at: url, withIntermediateDirectories: false)
			return url
		}.value
	}

	func moveItem(at source: URL, to destination: URL) async throws {
		try await Task.detached(priority: .userInitiated) {
			try FileManager.default.moveItem(at: source, to: destination)
		}.value
	}

	/// Moves each URL to the user's Trash.
	func trashItems(at urls: [URL]) async throws {
		try await Task.detached(priority: .userInitiated) {
			for url in urls {
				try FileManager.default.trashItem(at: url, resultingItemURL: nil)
			}
		}.value
	}

	/// Permanently removes each URL. This cannot be undone.
	func removeItemsPermanently(at urls: [URL]) async throws {
		try await Task.detached(priority: .userInitiated) {
			for url in urls {
				try FileManager.default.removeItem(at: url)
			}
		}.value
	}

	/// Copies an item, recursively for folders.
	func copyItem(at source: URL, to destination: URL) async throws {
		try await Task.detached(priority: .userInitiated) {
			try FileManager.default.copyItem(at: source, to: destination)
		}.value
	}

	/// Moves an item, falling back to copy + delete when the destination is on another volume.
	func transferItem(from source: URL, to destination: URL) async throws {
		try await Task.detached(priority: .userInitiated) {
			let fileManager = FileManager.default
			do {
				try fileManager.moveItem(at: source, to: destination)
			} catch {
				try fileManager.copyItem(at: source, to: destination)
				try fileManager.removeItem(at: source)
			}
		}.value
	}

	/// Total size in bytes of all regular files contained in a directory (recursive).
	/// `isCancelled` is polled per file so stale scans stop quickly instead of competing for I/O.
	func recursiveSize(of url: URL, isCancelled: @escaping @Sendable () -> Bool = { false }) async -> Int64 {
		await Task.detached(priority: .background) {
			Self.directorySize(at: url, isCancelled: isCancelled)
		}.value
	}

	private static func directorySize(at url: URL, isCancelled: @Sendable () -> Bool) -> Int64 {
		let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey]
		guard let enumerator = FileManager.default.enumerator(
			at: url,
			includingPropertiesForKeys: keys,
			options: [],
			errorHandler: { _, _ in true }
		) else { return 0 }

		var total: Int64 = 0
		for case let fileURL as URL in enumerator {
			if isCancelled() { return 0 }
			guard let values = try? fileURL.resourceValues(forKeys: Set(keys)),
				values.isRegularFile == true else { continue }
			total += Int64(values.fileSize ?? 0)
		}
		return total
	}

	/// Applies POSIX permission bits (e.g. 0o755) to `url`.
	func setPermissions(_ mode: Int, of url: URL) async throws {
		try await Task.detached(priority: .userInitiated) {
			let attributes: [FileAttributeKey: Any] = [
				.posixPermissions: NSNumber(value: Int16(mode & 0o7777))
			]
			try FileManager.default.setAttributes(attributes, ofItemAtPath: url.path)
		}.value
	}

	/// Creates a new file with a unique name in `directory` and returns its URL.
	func createFile(named name: String, contents: Data = Data(), in directory: URL) async throws -> URL {
		try await Task.detached(priority: .userInitiated) {
			let fileManager = FileManager.default
			let nsName = name as NSString
			let base = nsName.deletingPathExtension
			let ext = nsName.pathExtension
			var counter = 2
			var candidate = name
			var url = directory.appendingPathComponent(candidate)
			while fileManager.fileExists(atPath: url.path) {
				candidate = ext.isEmpty ? "\(base) \(counter)" : "\(base) \(counter).\(ext)"
				url = directory.appendingPathComponent(candidate)
				counter += 1
			}
			try contents.write(to: url, options: .withoutOverwriting)
			return url
		}.value
	}

	// MARK: - Hidden files preference

	/// Whether the user has opted in to seeing hidden files.
	var showsHiddenFiles: Bool {
		UserDefaults.standard.bool(forKey: Self.showHiddenDefaultsKey)
	}

	/// Flips the hidden-files preference, persists it, and mirrors it to Finder's
	/// `AppleShowAllFiles` setting. Returns the new value.
	@discardableResult
	func toggleHiddenFiles() -> Bool {
		let newValue = !showsHiddenFiles
		UserDefaults.standard.set(newValue, forKey: Self.showHiddenDefaultsKey)
		Self.applyFinderHiddenFilesSetting(newValue)
		return newValue
	}

	// MARK: - Private

	private func directoryURL(_ directory: FileManager.SearchPathDirectory, fallback: String) -> URL {
		FileManager.default.urls(for: directory, in: .userDomainMask).first
			?? homeURL.appendingPathComponent(fallback, isDirectory: true)
	}

	private static func contents(of url: URL, includeHidden: Bool) throws -> [FileItem] {
		var options: FileManager.DirectoryEnumerationOptions = [.skipsPackageDescendants]
		if !includeHidden {
			options.insert(.skipsHiddenFiles)
		}

		let keys: [URLResourceKey] = [
			.isDirectoryKey,
			.fileSizeKey,
			.contentModificationDateKey,
			.isHiddenKey,
			.typeIdentifierKey,
			.creationDateKey
		]

		let urls = try FileManager.default.contentsOfDirectory(
			at: url,
			includingPropertiesForKeys: keys,
			options: options
		)

		return urls
			.compactMap(FileItem.init(url:))
			.sorted { lhs, rhs in
				if lhs.isDirectory != rhs.isDirectory {
					return lhs.isDirectory
				}
				return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
			}
	}

	/// Writes `AppleShowAllFiles` and restarts Finder so the change takes effect everywhere.
	private static func applyFinderHiddenFilesSetting(_ show: Bool) {
		let defaults = Process()
		defaults.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
		defaults.arguments = [
			"write", "com.apple.finder", "AppleShowAllFiles", "-bool", show ? "true" : "false"
		]
		guard (try? defaults.run()) != nil else { return }
		defaults.waitUntilExit()

		let killall = Process()
		killall.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
		killall.arguments = ["Finder"]
		try? killall.run()
	}
}
