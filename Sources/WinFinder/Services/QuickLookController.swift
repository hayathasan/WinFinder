import AppKit
import QuickLookUI

/// Presents and dismisses the shared Quick Look panel for a set of URLs.
@MainActor
final class QuickLookController: NSObject, @preconcurrency QLPreviewPanelDataSource, QLPreviewPanelDelegate {
	private var urls: [URL] = []

	/// Shows Quick Look for `urls`, or closes it when the same selection is previewed again.
	func toggle(urls: [URL], startAt index: Int = 0) {
		guard !urls.isEmpty else { return }
		let panel = QLPreviewPanel.shared()!
		let clampedIndex = min(max(index, 0), urls.count - 1)

		if QLPreviewPanel.sharedPreviewPanelExists(), panel.isVisible {
			if self.urls == urls {
				panel.orderOut(nil)
				return
			}
			self.urls = urls
			panel.currentPreviewItemIndex = clampedIndex
			panel.reloadData()
			panel.makeKeyAndOrderFront(nil)
			return
		}

		self.urls = urls
		panel.dataSource = self
		panel.delegate = self
		panel.currentPreviewItemIndex = clampedIndex
		panel.makeKeyAndOrderFront(nil)
	}

	func close() {
		guard QLPreviewPanel.sharedPreviewPanelExists() else { return }
		QLPreviewPanel.shared().orderOut(nil)
	}

	// MARK: - QLPreviewPanelDataSource

	func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
		urls.count
	}

	func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! {
		guard urls.indices.contains(index) else { return nil }
		return urls[index] as NSURL
	}
}
