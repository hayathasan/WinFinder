import AppKit

/// Windows Explorer-style keyboard shortcuts.
extension ExplorerViewModel {
	private enum KeyCode {
		static let returnKey: UInt16 = 36
		static let space: UInt16 = 49
		static let backspace: UInt16 = 51
		static let keypadEnter: UInt16 = 76
		static let f5: UInt16 = 96
		static let forwardDelete: UInt16 = 117
		static let f2: UInt16 = 120
		static let leftArrow: UInt16 = 123
		static let rightArrow: UInt16 = 124
		static let downArrow: UInt16 = 125
		static let upArrow: UInt16 = 126
	}

	/// Handles a key-down event for the window. Returns `true` when the key was consumed.
	/// The caller guarantees no text view is first responder, so typing in the address bar,
	/// search box, or inline rename field is never intercepted.
	func handleKeyDown(_ event: NSEvent) -> Bool {
		let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
		let keyCode = event.keyCode
		let character = event.charactersIgnoringModifiers?.lowercased()

		// Cmd+Shift+N: new folder, then inline rename.
		if flags == [.command, .shift], character == "n" {
			Task { await createNewFolder() }
			return true
		}

		// Option+Left / Option+Right / Option+Up: history and parent navigation.
		// Option+Return: open the Properties sheet for the selected item.
		if flags == .option {
			switch keyCode {
			case KeyCode.leftArrow:
				Task { await goBack() }
				return true
			case KeyCode.rightArrow:
				Task { await goForward() }
				return true
			case KeyCode.upArrow:
				Task { await goUp() }
				return true
			case KeyCode.returnKey, KeyCode.keypadEnter:
				showPropertiesForSelection()
				return true
			default:
				break
			}
		}

		// Cmd+C / Cmd+X / Cmd+V: file clipboard operations.
		if flags == .command {
			switch character {
			case "c":
				copySelection()
				return true
			case "x":
				cutSelection()
				return true
			case "v":
				Task { await paste() }
				return true
			default:
				break
			}
		}

		// Cmd+Delete / Cmd+Backspace: move selection to Trash.
		if flags == .command, (keyCode == KeyCode.backspace || keyCode == KeyCode.forwardDelete) {
			Task { await moveSelectionToTrash() }
			return true
		}

		// Shift+Delete: confirm, then delete permanently.
		if flags == .shift, (keyCode == KeyCode.forwardDelete || keyCode == KeyCode.backspace) {
			requestPermanentDelete()
			return true
		}

		guard flags.isEmpty else { return false }

		switch keyCode {
		case KeyCode.returnKey, KeyCode.keypadEnter:
			// Enter opens; rename is F2 only, never Enter.
			Task { await activateSelection() }
			return true
		case KeyCode.backspace, KeyCode.forwardDelete:
			Task { await moveSelectionToTrash() }
			return true
		case KeyCode.f2:
			beginRenameForSelection()
			return true
		case KeyCode.space:
			toggleQuickLook()
			return true
		case KeyCode.f5:
			Task { await refresh() }
			return true
		case KeyCode.downArrow:
			moveSelection(by: 1)
			return true
		case KeyCode.upArrow:
			moveSelection(by: -1)
			return true
		default:
			return false
		}
	}

	private func moveSelection(by delta: Int) {
		let visible = visibleItems
		guard !visible.isEmpty else { return }

		guard let currentIndex = visible.firstIndex(where: { selectedItemIDs.contains($0.url) }) else {
			let index = delta > 0 ? 0 : visible.count - 1
			selectedItemIDs = [visible[index].url]
			return
		}

		let nextIndex = min(max(currentIndex + delta, 0), visible.count - 1)
		selectedItemIDs = [visible[nextIndex].url]
	}
}
