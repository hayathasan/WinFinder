import AppKit
import Foundation
import QuickLookThumbnailing

/// Generates Quick Look thumbnails off the main thread, caches them by
/// path + modification date + requested pixel size, and de-duplicates
/// concurrent requests for the same file.
///
/// Rows and cells call `thumbnail(for:pointSize:displayScale:)` from a SwiftUI
/// `.task`, so requests stop being displayed when the view goes away. A scan
/// already in flight still finishes so the cache is warm on the next visit.
@MainActor
final class ThumbnailService: ObservableObject {
	static let shared = ThumbnailService()

	private static let showsThumbnailsKey = "WinFinder.showThumbnails"
	private static let cacheLimit = 400

	/// Extensions we ask Quick Look to preview. Everything else uses its icon.
	private static let previewableExtensions: Set<String> = [
		// Images
		"png", "jpg", "jpeg", "gif", "heic", "heif", "webp", "tiff", "tif", "bmp", "svg", "avif",
		// Videos
		"mp4", "mov", "m4v", "avi", "mkv", "webm", "wmv", "flv", "mpg", "mpeg",
		// PDF
		"pdf",
		// Office / iWork documents
		"doc", "docx", "xls", "xlsx", "ppt", "pptx", "pages", "numbers", "key", "rtf"
	]

	/// Mirrors the persisted "Show Thumbnails" preference; views observe it.
	@Published private(set) var showsThumbnails: Bool

	private let cache = NSCache<NSString, NSImage>()
	private var inFlight: [String: Task<NSImage?, Never>] = [:]

	private init() {
		cache.countLimit = Self.cacheLimit
		let defaults = UserDefaults.standard
		showsThumbnails = defaults.object(forKey: Self.showsThumbnailsKey) as? Bool ?? true
	}

	// MARK: - Preference

	func setShowsThumbnails(_ show: Bool) {
		guard show != showsThumbnails else { return }
		showsThumbnails = show
		UserDefaults.standard.set(show, forKey: Self.showsThumbnailsKey)
	}

	func toggleShowsThumbnails() {
		setShowsThumbnails(!showsThumbnails)
	}

	// MARK: - Requests

	func canShowThumbnail(for item: FileItem) -> Bool {
		guard !item.isDirectory else { return false }
		return Self.previewableExtensions.contains(item.url.pathExtension.lowercased())
	}

	/// Returns a cached or freshly generated thumbnail, or `nil` to use the icon.
	func thumbnail(for item: FileItem, pointSize: CGFloat, displayScale: CGFloat) async -> NSImage? {
		guard showsThumbnails, canShowThumbnail(for: item) else { return nil }

		let pixelSize = Int((pointSize * max(displayScale, 1)).rounded())
		guard pixelSize > 0 else { return nil }

		let modified = item.dateModified?.timeIntervalSince1970 ?? 0
		let key = "\(item.url.path)|\(modified)|\(pixelSize)"
		let cacheKey = key as NSString

		if let cached = cache.object(forKey: cacheKey) {
			return cached
		}
		if let existing = inFlight[key] {
			return await existing.value
		}

		let url = item.url
		let size = CGSize(width: pixelSize, height: pixelSize)
		let task = Task.detached(priority: .utility) { () -> NSImage? in
			await Self.render(url: url, pixelSize: size)
		}
		inFlight[key] = task

		let image = await task.value
		inFlight[key] = nil
		if let image {
			cache.setObject(image, forKey: cacheKey)
		}
		return image
	}

	// MARK: - Rendering

	private nonisolated static func render(url: URL, pixelSize: CGSize) async -> NSImage? {
		let request = QLThumbnailGenerator.Request(
			fileAt: url,
			size: pixelSize,
			scale: 1,
			representationTypes: .thumbnail
		)

		return await withCheckedContinuation { continuation in
			QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { representation, _ in
				continuation.resume(returning: representation?.nsImage)
			}
		}
	}
}
