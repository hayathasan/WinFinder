import AppKit
import Foundation

/// Extra context-menu actions: Open With, Copy Path, Open in Terminal, Get Info, New Text File, Refresh.
extension ExplorerViewModel {
	/// Applications that can open `item`, sorted by name.
	func applications(for item: FileItem) -> [URL] {
		NSWorkspace.shared.urlsForApplications(toOpen: item.url)
			.sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
	}

	func open(_ item: FileItem, withApplicationAt appURL: URL) {
		let configuration = NSWorkspace.OpenConfiguration()
		NSWorkspace.shared.open([item.url], withApplicationAt: appURL, configuration: configuration, completionHandler: nil)
	}

	func copyPath(_ item: FileItem) {
		clipboard.writeString(item.url.path)
	}

	/// Opens Terminal.app in the item's folder (or the item itself when it is a folder).
	func openInTerminal(_ item: FileItem) {
		let folder = item.isDirectory ? item.url : item.url.deletingLastPathComponent()
		guard let terminalURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") else {
			activeAlert = .error("Terminal.app could not be found.")
			return
		}
		let configuration = NSWorkspace.OpenConfiguration()
		NSWorkspace.shared.open([folder], withApplicationAt: terminalURL, configuration: configuration, completionHandler: nil)
	}

	func showInfo(_ item: FileItem) {
		activeAlert = .info(item)
	}

	/// Opens the Properties sheet for a specific item.
	func showProperties(_ item: FileItem) {
		propertiesItem = item
	}

	/// Opens Properties for the single selected item (Alt+Enter).
	func showPropertiesForSelection() {
		guard selectedItemIDs.count == 1, let item = selectedItems.first else { return }
		propertiesItem = item
	}

	/// Refreshes the current directory listing (F5).
	func refresh() async {
		await load()
	}

	/// Creates "New Text File.txt" (uniquely named) in the current folder and starts inline rename.
	func createNewTextFile() async {
		let directory = currentURL
		if !searchQuery.isEmpty {
			searchQuery = ""
		}
		if renamingItemID != nil {
			cancelRename()
		}

		do {
			let url = try await service.createFile(named: "New Text File.txt", contents: Data(), in: directory)
			await load()
			if let item = items.first(where: { $0.url.standardizedFileURL.path == url.standardizedFileURL.path }) {
				beginRename(item)
			}
		} catch {
			activeAlert = .error("Could not create the text file: \(error.localizedDescription)")
		}
	}
}
