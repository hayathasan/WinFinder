import AppKit
import Foundation

/// Reads and writes file URLs on the general pasteboard so items copied or cut in WinFinder
/// can be pasted into Finder (and files copied in Finder can be pasted into WinFinder).
struct ClipboardService {
	struct Content {
		let urls: [URL]
		let isCut: Bool
	}

	/// Private marker written alongside file URLs when the user cuts (Cmd+X).
	private static let cutURLsType = NSPasteboard.PasteboardType("com.winfinder.cut-file-urls")

	private let pasteboard = NSPasteboard.general

	/// Whether the pasteboard currently holds at least one file URL.
	var hasFileURLs: Bool {
		!readFileURLs().isEmpty
	}

	/// Writes file URLs to the pasteboard. When `cut` is true, a cut marker is added too.
	func write(urls: [URL], cut: Bool) {
		guard !urls.isEmpty else { return }
		pasteboard.clearContents()
		pasteboard.writeObjects(urls as [NSURL])

		if cut,
		   let data = try? PropertyListSerialization.data(
				fromPropertyList: urls.map(\.path),
				format: .binary,
				options: 0
		   ) {
			pasteboard.setData(data, forType: Self.cutURLsType)
		}
	}

	/// Returns the file URLs on the pasteboard and whether they were cut from WinFinder.
	func read() -> Content {
		let urls = readFileURLs()
		let isCut = !urls.isEmpty && pasteboard.data(forType: Self.cutURLsType) != nil
		return Content(urls: urls, isCut: isCut)
	}

	/// Rewrites cut URLs as a plain copy so they no longer look like a pending move.
	func clearCutMarker() {
		guard pasteboard.data(forType: Self.cutURLsType) != nil else { return }
		let urls = readFileURLs()
		if urls.isEmpty {
			pasteboard.clearContents()
		} else {
			write(urls: urls, cut: false)
		}
	}

	/// Copies a plain string (used for "Copy Path").
	func writeString(_ string: String) {
		pasteboard.clearContents()
		pasteboard.setString(string, forType: .string)
	}

	// MARK: - Private

	private func readFileURLs() -> [URL] {
		let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
		let objects = pasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL] ?? []
		return objects.filter(\.isFileURL)
	}
}
