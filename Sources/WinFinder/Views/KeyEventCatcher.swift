import AppKit
import SwiftUI

/// Installs a window-scoped key-down monitor for the hosting window.
/// Events are only offered to `onKeyDown` while the first responder is not a text view,
/// so typing in the address bar, search field, or inline rename field is never disturbed.
struct KeyEventCatcher: NSViewRepresentable {
	var onKeyDown: (NSEvent) -> Bool

	func makeNSView(context: Context) -> KeyCatcherView {
		let view = KeyCatcherView()
		view.onKeyDown = onKeyDown
		return view
	}

	func updateNSView(_ view: KeyCatcherView, context: Context) {
		view.onKeyDown = onKeyDown
	}

	final class KeyCatcherView: NSView {
		var onKeyDown: ((NSEvent) -> Bool)?
		private var monitor: Any?

		override func viewDidMoveToWindow() {
			super.viewDidMoveToWindow()
			removeMonitor()
			guard window != nil else { return }

			monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
				guard let self, let window = self.window, event.window === window, let onKeyDown = self.onKeyDown else {
					return event
				}
				// Never steal keys while the user is typing in any text field.
				if window.firstResponder is NSTextView {
					return event
				}
				return onKeyDown(event) ? nil : event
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
