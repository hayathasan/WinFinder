import AppKit
import Foundation
import UniformTypeIdentifiers

/// A single file system entry (file, package, or directory) shown in the explorer.
struct FileItem: Identifiable, Hashable {
	let url: URL
	let name: String
	let isDirectory: Bool
	let size: Int64
	let dateModified: Date?
	let dateCreated: Date?
	let fileTypeDescription: String
	let isHidden: Bool

	var id: URL { url }

	/// Reads metadata and the native icon for the item at `url`.
	/// Returns `nil` when the item no longer exists or cannot be inspected.
	init?(url: URL) {
		let keys: Set<URLResourceKey> = [
			.isDirectoryKey,
			.fileSizeKey,
			.contentModificationDateKey,
			.isHiddenKey,
			.typeIdentifierKey,
			.creationDateKey
		]
		guard let values = try? url.resourceValues(forKeys: keys) else { return nil }

		let isDirectory = values.isDirectory ?? false
		let typeIdentifier = values.typeIdentifier

		self.url = url
		self.name = url.lastPathComponent
		self.isDirectory = isDirectory
		self.size = isDirectory ? 0 : Int64(values.fileSize ?? 0)
		self.dateModified = values.contentModificationDate
		self.dateCreated = values.creationDate
		self.isHidden = (values.isHidden ?? false) || url.lastPathComponent.hasPrefix(".")
		self.fileTypeDescription = Self.describe(
			isDirectory: isDirectory,
			typeIdentifier: typeIdentifier,
			fileExtension: url.pathExtension
		)
	}

	// MARK: - Formatting helpers

	/// Launch Services lookups are slow enough to be felt when hundreds of cells
	/// re-evaluate their body, so icons are cached per path.
	private static let iconCache: NSCache<NSString, NSImage> = {
		let cache = NSCache<NSString, NSImage>()
		cache.countLimit = 512
		return cache
	}()

	/// Lazily loaded icon, used as an instant placeholder and as the fallback
	/// for files Quick Look cannot preview.
	var fallbackIcon: NSImage {
		let key = url.path as NSString
		if let cached = Self.iconCache.object(forKey: key) {
			return cached
		}

		let icon = NSWorkspace.shared.icon(forFile: url.path)
		Self.iconCache.setObject(icon, forKey: key)
		return icon
	}

	var formattedSize: String {
		guard !isDirectory else { return "--" }
		return ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
	}

	var formattedDate: String {
		dateModified?.formatted(date: .abbreviated, time: .shortened) ?? "--"
	}

	var formattedDateCreated: String {
		dateCreated?.formatted(date: .abbreviated, time: .shortened) ?? "--"
	}

	// MARK: - Equatable / Hashable

	static func == (lhs: FileItem, rhs: FileItem) -> Bool {
		lhs.url == rhs.url
	}

	func hash(into hasher: inout Hasher) {
		hasher.combine(url)
	}

	// MARK: - Private

	private static func describe(isDirectory: Bool, typeIdentifier: String?, fileExtension: String) -> String {
		if let typeIdentifier, typeIdentifier == UTType.applicationBundle.identifier {
			return "Application"
		}
		if isDirectory {
			return "Folder"
		}
		if let typeIdentifier, let type = UTType(typeIdentifier), let description = type.localizedDescription {
			return description
		}
		return fileExtension.isEmpty ? "Document" : "\(fileExtension.uppercased()) file"
	}
}
