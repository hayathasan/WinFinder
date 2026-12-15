import Foundation

/// Drag-and-drop transfers onto folders in the file pane and the sidebar tree.
extension ExplorerViewModel {
	/// Handles files dropped onto `destination` (a folder row). Returns `true` when accepted.
	func handleDrop(urls: [URL], onto destination: URL) -> Bool {
		let target = destination.standardizedFileURL
		let directoryPath = target.path

		let transferable = urls
			.filter(\.isFileURL)
			.map(\.standardizedFileURL)
			.filter { source in
				guard FileManager.default.fileExists(atPath: source.path) else { return false }
				if source.path == directoryPath { return false }
				if directoryPath.hasPrefix(source.path + "/") { return false } // can't drop a folder into itself
				if source.deletingLastPathComponent().path == directoryPath { return false } // already there
				return true
			}

		guard !transferable.isEmpty else { return false }
		Task { await transfer(transferable, into: target) }
		return true
	}

	private func transfer(_ sources: [URL], into directory: URL) async {
		var movedPaths: Set<String> = []
		do {
			for source in sources {
				let destination = Self.destinationURL(for: source, in: directory)
				try await service.transferItem(from: source, to: destination)
				movedPaths.insert(source.path)
			}
		} catch {
			activeAlert = .error("Could not move the dropped item: \(error.localizedDescription)")
		}

		guard !movedPaths.isEmpty else { return }
		cutItemURLs = cutItemURLs.filter { !movedPaths.contains($0.standardizedFileURL.path) }
		if cutItemURLs.isEmpty {
			clipboard.clearCutMarker()
		}
		await load()
	}
}
