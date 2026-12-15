import Foundation

/// Windows-style cut / copy / paste of files, synchronized with the general pasteboard.
extension ExplorerViewModel {
	/// Whether the pasteboard currently holds files that Paste can act on.
	var canPaste: Bool {
		clipboard.hasFileURLs
	}

	// MARK: - Copy / Cut

	func copy(_ item: FileItem) {
		selectIfNeeded(item)
		copySelection()
	}

	func cut(_ item: FileItem) {
		selectIfNeeded(item)
		cutSelection()
	}

	func copySelection() {
		let urls = selectedItems.map(\.url)
		guard !urls.isEmpty else { return }
		clipboard.write(urls: urls, cut: false)
		cutItemURLs.removeAll()
	}

	func cutSelection() {
		let urls = selectedItems.map(\.url)
		guard !urls.isEmpty else { return }
		clipboard.write(urls: urls, cut: true)
		cutItemURLs = Set(urls)
	}

	// MARK: - Paste

	/// Pastes files from the pasteboard into the current folder.
	/// Cut items are moved; copied items are duplicated, auto-renaming on collisions.
	func paste() async {
		let content = clipboard.read()
		guard !content.urls.isEmpty else { return }

		let pastedPaths = Set(content.urls.map { $0.standardizedFileURL.path })
		let cutPaths = Set(cutItemURLs.map { $0.standardizedFileURL.path })
		let isMove = content.isCut || (!cutPaths.isEmpty && pastedPaths == cutPaths)

		let directory = currentURL
		let directoryPath = directory.standardizedFileURL.path
		var movedPaths: Set<String> = []
		var pastedURLs: [URL] = []

		for source in content.urls {
			guard FileManager.default.fileExists(atPath: source.path) else { continue }
			if isMove, source.standardizedFileURL.deletingLastPathComponent().path == directoryPath {
				continue // already in this folder
			}

			let destination = Self.destinationURL(for: source, in: directory)
			do {
				if isMove {
					try await service.transferItem(from: source, to: destination)
					movedPaths.insert(source.standardizedFileURL.path)
				} else {
					try await service.copyItem(at: source, to: destination)
				}
				pastedURLs.append(destination)
			} catch {
				activeAlert = .error("Paste failed for “\(source.lastPathComponent)”: \(error.localizedDescription)")
			}
		}

		if !movedPaths.isEmpty {
			cutItemURLs = cutItemURLs.filter { !movedPaths.contains($0.standardizedFileURL.path) }
			if cutItemURLs.isEmpty {
				clipboard.clearCutMarker()
			}
		}

		guard !pastedURLs.isEmpty else { return }
		await load()
		let newPaths = Set(pastedURLs.map { $0.standardizedFileURL.path })
		selectedItemIDs = Set(items.filter { newPaths.contains($0.url.standardizedFileURL.path) }.map(\.url))
	}

	// MARK: - Helpers

	/// Destination for pasting or dropping `source` into `directory`. Uses the original
	/// name when free, otherwise "Name - Copy.ext", "Name - Copy 2.ext", and so on.
	static func destinationURL(for source: URL, in directory: URL) -> URL {
		let fileManager = FileManager.default
		let direct = directory.appendingPathComponent(source.lastPathComponent)
		if !fileManager.fileExists(atPath: direct.path) {
			return direct
		}

		let base = source.deletingPathExtension().lastPathComponent
		let ext = source.pathExtension
		var counter = 1
		while true {
			let suffix = counter == 1 ? " - Copy" : " - Copy \(counter)"
			let name = ext.isEmpty ? "\(base)\(suffix)" : "\(base)\(suffix).\(ext)"
			let candidate = directory.appendingPathComponent(name)
			if !fileManager.fileExists(atPath: candidate.path) {
				return candidate
			}
			counter += 1
		}
	}

	private func selectIfNeeded(_ item: FileItem) {
		if !selectedItemIDs.contains(item.url) {
			selectedItemIDs = [item.url]
		}
	}
}
