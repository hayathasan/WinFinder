import SwiftUI

/// Accepts dropped file URLs (from WinFinder, Finder, or other apps) onto a folder row.
/// Items are moved when possible, falling back to copy + delete across volumes.
struct FolderDropModifier: ViewModifier {
	@ObservedObject var viewModel: ExplorerViewModel
	let destination: URL
	let enabled: Bool

	@State private var isTargeted = false

	func body(content: Content) -> some View {
		Group {
			if enabled {
				content
					.dropDestination(for: URL.self) { urls, _ in
						viewModel.handleDrop(urls: urls, onto: destination)
					} isTargeted: { targeted in
						isTargeted = targeted
					}
			} else {
				content
			}
		}
		.overlay(
			RoundedRectangle(cornerRadius: 6)
				.strokeBorder(isTargeted && enabled ? Color.accentColor : Color.clear, lineWidth: 2)
		)
	}
}
