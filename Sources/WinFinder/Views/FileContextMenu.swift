import SwiftUI

/// Right-click menu for a file or folder row.
struct FileContextMenu: View {
	let item: FileItem
	@ObservedObject var viewModel: ExplorerViewModel

	var body: some View {
		Button("Open") {
			Task { await viewModel.activate(item) }
		}

		Menu("Open With") {
			let apps = viewModel.applications(for: item)
			if apps.isEmpty {
				Button("No Applications Found") {}
					.disabled(true)
			} else {
				ForEach(apps, id: \.self) { appURL in
					Button(Self.displayName(for: appURL)) {
						viewModel.open(item, withApplicationAt: appURL)
					}
				}
			}
		}

		Divider()

		Button("Cut") { viewModel.cut(item) }
		Button("Copy") { viewModel.copy(item) }
		if viewModel.canPaste {
			Button("Paste") {
				Task { await viewModel.paste() }
			}
		}

		Divider()

		Button("Rename") { viewModel.beginRename(item) }
		Button("Move to Trash") {
			Task { await viewModel.moveToTrash(item) }
		}

		Divider()

		Button("Copy Path") { viewModel.copyPath(item) }
		Button("Open in Terminal") { viewModel.openInTerminal(item) }
		Button("Properties") { viewModel.showProperties(item) }
	}

	private static func displayName(for appURL: URL) -> String {
		let name = FileManager.default.displayName(atPath: appURL.path)
		return name.isEmpty ? appURL.deletingPathExtension().lastPathComponent : name
	}
}

/// Right-click menu for empty space in the file pane.
struct BackgroundContextMenu: View {
	@ObservedObject var viewModel: ExplorerViewModel
	@ObservedObject private var thumbnails = ThumbnailService.shared

	var body: some View {
		Button("New Folder") {
			Task { await viewModel.createNewFolder() }
		}
		Button("New Text File (.txt)") {
			Task { await viewModel.createNewTextFile() }
		}

		Divider()

		if viewModel.canPaste {
			Button("Paste") {
				Task { await viewModel.paste() }
			}
			Divider()
		}

		Button("Refresh") {
			Task { await viewModel.refresh() }
		}

		Button(viewModel.showHiddenFiles ? "Hide Hidden Files" : "Show Hidden Files") {
			viewModel.toggleHiddenFiles()
		}

		Button(thumbnails.showsThumbnails ? "Hide Thumbnails" : "Show Thumbnails") {
			thumbnails.toggleShowsThumbnails()
		}
	}
}
