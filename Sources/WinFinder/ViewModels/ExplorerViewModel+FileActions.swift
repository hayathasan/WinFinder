import AppKit
import Foundation

/// File operations: open, inline rename, new folder, Trash, permanent delete, Quick Look.
extension ExplorerViewModel {
	// MARK: - Open

	/// Double-click behavior: enter folders, open files with their default app.
	func activate(_ item: FileItem) async {
		if item.isDirectory {
			await navigate(to: item.url)
		} else {
			NSWorkspace.shared.open(item.url)
		}
	}

	/// Enter/Return behavior: opens the selected folder, or launches selected file(s).
	func activateSelection() async {
		let selection = selectedItems
		guard !selection.isEmpty else { return }

		if selection.count == 1, let item = selection.first, item.isDirectory {
			await navigate(to: item.url)
			return
		}
		for item in selection where !item.isDirectory {
			NSWorkspace.shared.open(item.url)
		}
	}

	// MARK: - Inline rename

	func beginRename(_ item: FileItem) {
		selectedItemIDs = [item.url]
		renamingItemID = item.url
		renameDraft = item.name
	}

	func beginRenameForSelection() {
		guard selectedItemIDs.count == 1, let item = selectedItems.first else { return }
		beginRename(item)
	}

	func cancelRename() {
		renamingItemID = nil
		renameDraft = ""
	}

	func commitRename() async {
		guard let originalURL = renamingItemID else { return }
		let newName = renameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
		renamingItemID = nil
		renameDraft = ""

		guard !newName.isEmpty, newName != originalURL.lastPathComponent, !newName.contains("/") else {
			return
		}

		let destination = originalURL.deletingLastPathComponent().appendingPathComponent(newName)
		if FileManager.default.fileExists(atPath: destination.path) {
			activeAlert = .error("An item named “\(newName)” already exists in this folder.")
			return
		}

		do {
			try await service.moveItem(at: originalURL, to: destination)
			cutItemURLs.remove(originalURL)
			if selectedItemIDs.remove(originalURL) != nil {
				selectedItemIDs.insert(destination)
			}
			await load()
		} catch {
			activeAlert = .error("Could not rename the item: \(error.localizedDescription)")
		}
	}

	// MARK: - New folder

	/// Creates a uniquely named folder in the current directory and starts inline rename.
	func createNewFolder() async {
		let directory = currentURL
		if !searchQuery.isEmpty {
			searchQuery = ""
		}
		if renamingItemID != nil {
			cancelRename()
		}

		do {
			let url = try await service.createFolder(named: "New Folder", in: directory)
			await load()
			if let item = items.first(where: { $0.url.standardizedFileURL.path == url.standardizedFileURL.path }) {
				beginRename(item)
			}
		} catch {
			activeAlert = .error("Could not create the folder: \(error.localizedDescription)")
		}
	}

	// MARK: - Trash & permanent delete

	/// Context-menu helper: trashes the right-clicked item (or the whole selection if it is part of it).
	func moveToTrash(_ item: FileItem) async {
		if !selectedItemIDs.contains(item.url) {
			selectedItemIDs = [item.url]
		}
		await moveSelectionToTrash()
	}

	/// Moves the selected items to the Trash.
	func moveSelectionToTrash() async {
		let urls = selectedItems.map(\.url)
		guard !urls.isEmpty else { return }

		cancelRename()
		do {
			try await service.trashItems(at: urls)
			selectedItemIDs.subtract(urls)
			cutItemURLs.subtract(urls)
			await load()
		} catch {
			selectedItemIDs.subtract(urls)
			cutItemURLs.subtract(urls)
			await load()
			activeAlert = .error("Could not move to Trash: \(error.localizedDescription)")
		}
	}

	/// Asks for confirmation before permanently deleting the selected items (Shift+Delete).
	func requestPermanentDelete() {
		let urls = selectedItems.map(\.url)
		guard !urls.isEmpty else { return }
		activeAlert = .confirmPermanentDelete(urls)
	}

	/// Permanently removes `urls`; called after the confirmation alert is accepted.
	func permanentlyDelete(_ urls: [URL]) async {
		guard !urls.isEmpty else { return }

		cancelRename()
		do {
			try await service.removeItemsPermanently(at: urls)
			selectedItemIDs.subtract(urls)
			cutItemURLs.subtract(urls)
			await load()
		} catch {
			selectedItemIDs.subtract(urls)
			cutItemURLs.subtract(urls)
			await load()
			activeAlert = .error("Could not delete: \(error.localizedDescription)")
		}
	}

	// MARK: - Quick Look

	func toggleQuickLook() {
		let selection = selectedItems
		guard !selection.isEmpty else { return }
		quickLook.toggle(urls: selection.map(\.url))
	}
}
