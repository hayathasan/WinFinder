import SwiftUI

/// Sidebar plus one or two side-by-side file panes for the active tab.
struct TabContentView: View {
	@ObservedObject var tab: TabState

	var body: some View {
		HSplitView {
			SidebarView(viewModel: tab.activeViewModel)
				.frame(minWidth: 190, idealWidth: 230, maxWidth: 320, maxHeight: .infinity)

			HSplitView {
				paneView(at: 0)
				if tab.isDualPane {
					paneView(at: 1)
				}
			}
			.frame(minWidth: 600, maxWidth: .infinity, maxHeight: .infinity)
		}
	}

	private func paneView(at index: Int) -> some View {
		FilePaneView(
			viewModel: tab.paneViewModel(at: index),
			isActive: tab.activePaneIndex == index,
			showsActiveHighlight: tab.isDualPane,
			onActivate: { tab.activatePane(index) }
		)
	}
}
