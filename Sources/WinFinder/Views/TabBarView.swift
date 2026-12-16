import AppKit
import SwiftUI

/// Browser-style tab strip hosted in the window's title bar / toolbar.
struct TabBarView: View {
	let tabs: [TabState]
	let selectedTabID: UUID?
	let onSelect: (UUID) -> Void
	let onClose: (UUID) -> Void
	let onNew: () -> Void
	let onDropFiles: ([URL], UUID) -> Bool

	var body: some View {
		HStack(spacing: 0) {
			ScrollView(.horizontal, showsIndicators: false) {
				HStack(spacing: 4) {
					ForEach(tabs) { tab in
						TabItemView(
							tab: tab,
							isSelected: tab.id == selectedTabID,
							canClose: tabs.count > 1,
							onSelect: { onSelect(tab.id) },
							onClose: { onClose(tab.id) },
							onDropFiles: { urls in onDropFiles(urls, tab.id) }
						)
					}
				}
				.padding(.horizontal, 4)
				.padding(.vertical, 1)
			}

			Button(action: onNew) {
				Image(systemName: "plus")
					.font(.system(size: 11, weight: .semibold))
					.frame(width: 22, height: 22)
					.contentShape(Rectangle())
			}
			.buttonStyle(.plain)
			.help("New Tab (⌘T)")
			.padding(.horizontal, 6)
		}
		.frame(height: 24)
	}
}

// MARK: - Tab item

private struct TabItemView: View {
	@ObservedObject var tab: TabState
	let isSelected: Bool
	let canClose: Bool
	let onSelect: () -> Void
	let onClose: () -> Void
	let onDropFiles: ([URL]) -> Bool

	@State private var isHovering = false
	@State private var isDropTargeted = false

	var body: some View {
		HStack(spacing: 6) {
			TabLabelView(viewModel: tab.activeViewModel)
				.frame(maxWidth: .infinity, alignment: .leading)
				.contentShape(Rectangle())
				.onTapGesture { onSelect() }

			if canClose {
				Button(action: onClose) {
					Image(systemName: "xmark")
						.font(.system(size: 8, weight: .bold))
						.frame(width: 16, height: 16)
						.background(Circle().fill(isHovering ? Color.primary.opacity(0.12) : Color.clear))
						.contentShape(Rectangle())
				}
				.buttonStyle(.plain)
				.help("Close Tab (⌘W)")
			}
		}
		.padding(.leading, 10)
		.padding(.trailing, 6)
		.frame(height: 22)
		.frame(minWidth: 124, maxWidth: 194)
		.background(
			RoundedRectangle(cornerRadius: 6)
				.fill(backgroundColor)
		)
		.overlay(
			RoundedRectangle(cornerRadius: 6)
				.strokeBorder(isDropTargeted ? Color.accentColor : Color.clear, lineWidth: 2)
		)
		.overlay(MiddleClickCatcher { onClose() })
		.onHover { isHovering = $0 }
		.dropDestination(for: URL.self) { urls, _ in
			isDropTargeted = false
			return onDropFiles(urls)
		} isTargeted: { targeted in
			isDropTargeted = targeted
			// Spring-loaded switching: hovering a background tab brings it forward.
			if targeted && !isSelected {
				onSelect()
			}
		}
		.help(tab.activeViewModel.currentURL.path)
	}

	private var backgroundColor: Color {
		if isSelected { return Color.accentColor.opacity(0.18) }
		return isHovering ? Color.primary.opacity(0.07) : Color.clear
	}
}

private struct TabLabelView: View {
	@ObservedObject var viewModel: ExplorerViewModel

	var body: some View {
		HStack(spacing: 6) {
			Image(nsImage: viewModel.folderIcon)
				.resizable()
				.interpolation(.high)
				.frame(width: 16, height: 16)

			Text(viewModel.displayTitle)
				.font(.system(size: 12))
				.lineLimit(1)
				.truncationMode(.middle)
		}
	}
}

// MARK: - Middle click

/// Transparent overlay that only intercepts middle-button clicks; all other events pass through.
private struct MiddleClickCatcher: NSViewRepresentable {
	var onMiddleClick: () -> Void

	func makeNSView(context: Context) -> MiddleClickView {
		let view = MiddleClickView()
		view.onMiddleClick = onMiddleClick
		return view
	}

	func updateNSView(_ view: MiddleClickView, context: Context) {
		view.onMiddleClick = onMiddleClick
	}

	final class MiddleClickView: NSView {
		var onMiddleClick: (() -> Void)?

		override func hitTest(_ point: NSPoint) -> NSView? {
			guard let event = NSApp.currentEvent, event.type == .otherMouseDown, event.buttonNumber == 2 else {
				return nil
			}
			return self
		}

		override func otherMouseDown(with event: NSEvent) {
			if event.buttonNumber == 2 {
				onMiddleClick?()
			} else {
				super.otherMouseDown(with: event)
			}
		}
	}
}
