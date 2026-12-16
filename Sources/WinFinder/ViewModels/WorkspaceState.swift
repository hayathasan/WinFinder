import Combine
import Foundation

/// Owns the window's tabs, the selected tab, and tab-level commands.
@MainActor
final class WorkspaceState: ObservableObject {
	@Published private(set) var tabs: [TabState] = []
	@Published var selectedTabID: UUID?

	private var observations: [UUID: AnyCancellable] = [:]

	init() {
		let first = TabState()
		tabs = [first]
		selectedTabID = first.id
		observe(first)
	}

	var activeTab: TabState? {
		if let selectedTabID, let match = tabs.first(where: { $0.id == selectedTabID }) {
			return match
		}
		return tabs.first
	}

	// MARK: - Tab management

	func newTab() {
		let tab = TabState()
		observe(tab)
		tabs.append(tab)
		selectedTabID = tab.id
	}

	func selectTab(_ id: UUID) {
		guard tabs.contains(where: { $0.id == id }) else { return }
		selectedTabID = id
	}

	func closeTab(_ id: UUID) {
		guard tabs.count > 1, let index = tabs.firstIndex(where: { $0.id == id }) else { return }
		tabs.remove(at: index)
		observations.removeValue(forKey: id)

		if selectedTabID == id {
			selectedTabID = tabs[min(index, tabs.count - 1)].id
		}
	}

	func closeActiveTab() {
		guard let selectedTabID else { return }
		closeTab(selectedTabID)
	}

	func selectNextTab() {
		guard tabs.count > 1, let currentIndex = tabs.firstIndex(where: { $0.id == selectedTabID }) else { return }
		let nextIndex = (currentIndex + 1) % tabs.count
		selectedTabID = tabs[nextIndex].id
	}

	// MARK: - Active pane actions

	func createNewFolder() {
		guard let viewModel = activeTab?.activeViewModel else { return }
		Task { await viewModel.createNewFolder() }
	}

	func toggleDualPane() {
		activeTab?.toggleDualPane()
	}

	/// Switches to `id` and drops `urls` into that tab's active directory.
	@discardableResult
	func drop(urls: [URL], ontoTab id: UUID) -> Bool {
		guard let tab = tabs.first(where: { $0.id == id }) else { return false }
		selectTab(id)
		let viewModel = tab.activeViewModel
		return viewModel.handleDrop(urls: urls, onto: viewModel.currentURL)
	}

	// MARK: - Observation

	/// Re-publishes tab-level changes so the window's toolbar and focused actions stay current.
	private func observe(_ tab: TabState) {
		observations[tab.id] = tab.objectWillChange.sink { [weak self] _ in
			self?.objectWillChange.send()
		}
	}
}
