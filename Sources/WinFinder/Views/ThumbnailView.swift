import SwiftUI

/// Shows a Quick Look thumbnail when one is available, with the file's native
/// icon as an instant placeholder and fallback.
struct ThumbnailView: View {
	let item: FileItem
	let pointSize: CGFloat

	@ObservedObject private var thumbnails = ThumbnailService.shared
	@Environment(\.displayScale) private var displayScale
	@State private var image: NSImage?

	var body: some View {
		Image(nsImage: image ?? item.fallbackIcon)
			.resizable()
			.interpolation(.high)
			.aspectRatio(contentMode: .fit)
			.frame(width: pointSize, height: pointSize)
			.task(id: requestID) {
				let result = await thumbnails.thumbnail(
					for: item,
					pointSize: pointSize,
					displayScale: displayScale
				)
				guard !Task.isCancelled else { return }
				image = result
			}
	}

	/// Re-runs the request when the file, its date, or size, scale, or thumbnail preference changes.
	private var requestID: String {
		"\(item.url.path)|\(item.dateModified?.timeIntervalSince1970 ?? 0)|\(pointSize)|\(displayScale)|\(thumbnails.showsThumbnails)"
	}
}
