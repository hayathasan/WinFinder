import AppKit
import SwiftUI

/// Window-scoped monitor that reports left double-clicks inside the file list,
/// without consuming the event so selection and dragging behave normally.
struct FileListDoubleClickMonitor: NSViewRepresentable {
	var rowFrames: [URL: CGRect]
	var onDoubleClick: (URL?) -> Void

	func makeNSView(context: Context) -> MonitorView {
		let view = MonitorView()
		view.rowFrames = rowFrames
		view.onDoubleClick = onDoubleClick
		return view
	}

	func updateNSView(_ view: MonitorView, context: Context) {
		view.rowFrames = rowFrames
		view.onDoubleClick = onDoubleClick
	}

	final class MonitorView: NSView {
		var rowFrames: [URL: CGRect] = [:]
		var onDoubleClick: ((URL?) -> Void)?
		private var monitor: Any?

		override func viewDidMoveToWindow() {
			super.viewDidMoveToWindow()
			removeMonitor()
			guard let window else { return }

			monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
				guard let self, event.window === window else { return event }
				guard event.clickCount == 2 else { return event }
				guard !(window.firstResponder is NSTextView) else { return event }

				let point = self.convert(event.locationInWindow, from: nil)
				guard self.bounds.contains(point) else { return event }

				let hitURL = self.rowFrames.first { $0.value.contains(point) }?.key
				self.onDoubleClick?(hitURL)
				return event
			}
		}

		deinit {
			removeMonitor()
		}

		private func removeMonitor() {
			if let monitor {
				NSEvent.removeMonitor(monitor)
			}
			monitor = nil
		}
	}
}

/// Collects the on-screen frames of selectable rows/cells.
struct RowFramePreferenceKey: PreferenceKey {
	static var defaultValue: [URL: CGRect] = [:]

	static func reduce(value: inout [URL: CGRect], nextValue: () -> [URL: CGRect]) {
		value.merge(nextValue(), uniquingKeysWith: { $1 })
	}
}

/// Transparent overlay that only takes mouse input when a drag starts in empty list space.
/// Drags on rows fall through to the list so file drag-and-drop keeps working.
struct MarqueeSelectView: NSViewRepresentable {
	var rowFrames: [URL: CGRect]
	var onMarqueeChange: (CGRect?, Set<URL>) -> Void

	func makeNSView(context: Context) -> MarqueeView {
		let view = MarqueeView()
		view.rowFrames = rowFrames
		view.onMarqueeChange = onMarqueeChange
		return view
	}

	func updateNSView(_ view: MarqueeView, context: Context) {
		view.rowFrames = rowFrames
		view.onMarqueeChange = onMarqueeChange
	}

	final class MarqueeView: NSView {
		var rowFrames: [URL: CGRect] = [:]
		var onMarqueeChange: ((CGRect?, Set<URL>) -> Void)?

		private var startPoint: CGPoint?
		private var lastSelection: Set<URL> = []

		override var isFlipped: Bool { true }

		override func hitTest(_ point: NSPoint) -> NSView? {
			guard let event = NSApp.currentEvent,
				event.type == .leftMouseDown,
				event.clickCount == 1 else {
				return nil
			}
			let localPoint = convert(event.locationInWindow, from: nil)

			// Only take over drags that start clearly below the last row. This guarantees
			// row clicks, selection, and double-clicks are never stolen by the overlay.
			guard let lastRowBottom = rowFrames.values.map(\.maxY).max(),
				localPoint.y > lastRowBottom + 2 else {
				return nil
			}
			return self
		}

		override func mouseDown(with event: NSEvent) {
			let point = convert(event.locationInWindow, from: nil)
			startPoint = point
			lastSelection = []
			onMarqueeChange?(CGRect(origin: point, size: .zero), [])
		}

		override func mouseDragged(with event: NSEvent) {
			guard let start = startPoint else { return }
			let point = convert(event.locationInWindow, from: nil)
			let rect = CGRect(
				x: min(start.x, point.x),
				y: min(start.y, point.y),
				width: abs(point.x - start.x),
				height: abs(point.y - start.y)
			)
			lastSelection = Set(rowFrames.filter { $0.value.intersects(rect) }.keys)
			onMarqueeChange?(rect, lastSelection)
		}

		override func mouseUp(with event: NSEvent) {
			guard startPoint != nil else { return }
			startPoint = nil
			onMarqueeChange?(nil, lastSelection)
			lastSelection = []
		}
	}
}
