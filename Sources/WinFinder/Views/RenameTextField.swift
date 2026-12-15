import AppKit
import SwiftUI

/// Borderless text field used for inline file/folder renaming.
/// When editing starts, only the base name is selected (file extension excluded).
struct RenameTextField: NSViewRepresentable {
	@Binding var text: String
	var selectStemOnly: Bool = true
	var onCommit: () -> Void
	var onCancel: () -> Void

	func makeCoordinator() -> Coordinator {
		Coordinator(self)
	}

	func makeNSView(context: Context) -> NSTextField {
		let field = NSTextField()
		field.isBordered = false
		field.isBezeled = false
		field.drawsBackground = true
		field.backgroundColor = .textBackgroundColor
		field.textColor = .textColor
		field.focusRingType = .none
		field.font = .systemFont(ofSize: 13)
		field.lineBreakMode = .byTruncatingMiddle
		field.usesSingleLineMode = true
		field.cell?.wraps = false
		field.cell?.isScrollable = true
		field.stringValue = text
		field.delegate = context.coordinator
		return field
	}

	func updateNSView(_ field: NSTextField, context: Context) {
		context.coordinator.parent = self

		guard !context.coordinator.hasFocused else { return }

		// While editing, the field editor owns the string; never overwrite it mid-typing.
		guard field.currentEditor() == nil else { return }
		if field.stringValue != text {
			field.stringValue = text
		}

		let selectStemOnly = selectStemOnly
		let coordinator = context.coordinator
		DispatchQueue.main.async {
			guard let window = field.window, field.currentEditor() == nil else { return }
			window.makeFirstResponder(field)
			guard let editor = field.currentEditor() as? NSTextView else { return }
			editor.selectedRange = Self.initialSelection(for: field.stringValue, selectStemOnly: selectStemOnly)
			coordinator.hasFocused = true
		}
	}

	/// Range covering the name without its extension (or the whole string for folders).
	static func initialSelection(for value: String, selectStemOnly: Bool) -> NSRange {
		let ns = value as NSString
		let ext = ns.pathExtension
		guard selectStemOnly, !ext.isEmpty, ns.length > ext.count else {
			return NSRange(location: 0, length: ns.length)
		}
		return NSRange(location: 0, length: ns.length - ext.count - 1)
	}

	final class Coordinator: NSObject, NSTextFieldDelegate {
		var parent: RenameTextField
		var hasFocused = false

		init(_ parent: RenameTextField) {
			self.parent = parent
		}

		func controlTextDidChange(_ notification: Notification) {
			guard let field = notification.object as? NSTextField else { return }
			parent.text = field.stringValue
		}

		func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
			switch commandSelector {
			case #selector(NSResponder.insertNewline(_:)):
				parent.onCommit()
				return true
			case #selector(NSResponder.cancelOperation(_:)):
				parent.onCancel()
				return true
			default:
				return false
			}
		}
	}
}
