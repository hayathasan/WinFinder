import AppKit
import Foundation

/// A single explorer tab: one primary pane plus an optional side-by-side secondary pane.
@MainActor
final class TabState: ObservableObject, Identifiable {
	let id = UUID()
	let primaryPane: ExplorerViewModel
	let secondaryPane: ExplorerViewModel

	@Published var isDualPane = false
	@Published var activePaneIndex = 0

	private var hasSynchronizedSecondaryPane = false

	init(initialURL: URL? = nil) {
		primaryPane = ExplorerViewModel(initialURL: initialURL)
		secondaryPane = ExplorerViewModel(initialURL: initialURL)
	}

	/// The pane that receives keyboard shortcuts, toolbar actions, and sidebar navigation.
	var activeViewModel: ExplorerViewModel {
		(isDualPane && activePaneIndex == 1) ? secondaryPane : primaryPane
	}

	var title: String {
		activeViewModel.displayTitle
	}

	var folderIcon: NSImage {
		activeViewModel.folderIcon
	}

	func paneViewModel(at index: Int) -> ExplorerViewModel {
		index == 1 ? secondaryPane : primaryPane
	}

	func activatePane(_ index: Int) {
		let target = (isDualPane && index == 1) ? 1 : 0
		guard activePaneIndex != target else { return }
		activePaneIndex = target
	}

	/// Splits or unsplits the tab. The first split starts the secondary pane in the primary's folder.
	func toggleDualPane() {
		isDualPane.toggle()
		activePaneIndex = 0

		guard isDualPane, !hasSynchronizedSecondaryPane else { return }
		hasSynchronizedSecondaryPane = true
		let target = primaryPane.currentURL
		Task { await secondaryPane.reset(to: target) }
	}
}

extension ExplorerViewModel {
	/// Human-readable tab title derived from the current folder.
	var displayTitle: String {
		guard currentURL.path != "/" else { return "/" }
		let name = FileManager.default.displayName(atPath: currentURL.path)
		return name.isEmpty ? currentURL.lastPathComponent : name
	}

	/// Finder-style folder icon for the current directory.
	var folderIcon: NSImage {
		NSWorkspace.shared.icon(forFile: currentURL.path)
	}
}
