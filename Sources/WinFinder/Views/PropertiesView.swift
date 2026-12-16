import AppKit
import SwiftUI

/// Modal properties sheet: editable name, path, recursive folder size, dates, and permissions.
struct PropertiesView: View {
	@ObservedObject var viewModel: ExplorerViewModel
	let item: FileItem
	@Environment(\.dismiss) private var dismiss

	@State private var itemURL: URL
	@State private var name: String
	@State private var isDirectory: Bool
	@State private var size: Int64?
	@State private var createdDate: Date?
	@State private var modifiedDate: Date?
	@State private var mode: Int = 0
	@State private var isCalculatingSize = false
	@State private var isApplying = false
	@State private var errorMessage: String?
	@State private var statusMessage: String?

	init(viewModel: ExplorerViewModel, item: FileItem) {
		self.viewModel = viewModel
		self.item = item
		_itemURL = State(initialValue: item.url)
		_name = State(initialValue: item.name)
		_isDirectory = State(initialValue: item.isDirectory)
	}

	var body: some View {
		VStack(alignment: .leading, spacing: 14) {
			header
			Divider()

			Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 8) {
				infoRow("Path") {
					Text(itemURL.path)
						.textSelection(.enabled)
						.lineLimit(3)
						.truncationMode(.middle)
				}
				infoRow("Size") {
					Text(sizeText)
						.foregroundStyle(size == nil && !isCalculatingSize ? Color.secondary : Color.primary)
				}
				infoRow("Created") {
					Text(formatted(createdDate))
				}
				infoRow("Modified") {
					Text(formatted(modifiedDate))
				}
			}

			Divider()
			permissionsSection

			if let errorMessage {
				Text(errorMessage)
					.font(.caption)
					.foregroundStyle(.red)
			}
			if let statusMessage {
				Text(statusMessage)
					.font(.caption)
					.foregroundStyle(.secondary)
			}

			Spacer(minLength: 0)

			HStack {
				Spacer()
				Button("Cancel") { dismiss() }
					.keyboardShortcut(.cancelAction)
				Button("Apply") {
					Task { await applyChanges() }
				}
				.keyboardShortcut(.defaultAction)
				.disabled(isApplying || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
			}
		}
		.padding(20)
		.frame(width: 500, height: 470)
		.task(id: itemURL) {
			await loadMetadata()
		}
	}

	// MARK: - Sections

	private var header: some View {
		HStack(spacing: 14) {
			Image(nsImage: NSWorkspace.shared.icon(forFile: itemURL.path))
				.resizable()
				.interpolation(.high)
				.frame(width: 64, height: 64)

			VStack(alignment: .leading, spacing: 6) {
				TextField("Name", text: $name)
					.textFieldStyle(.roundedBorder)
					.font(.system(size: 14, weight: .medium))
				Text(item.fileTypeDescription)
					.font(.caption)
					.foregroundStyle(.secondary)
			}
		}
	}

	private var permissionsSection: some View {
		VStack(alignment: .leading, spacing: 8) {
			Text("Permissions")
				.font(.caption.weight(.semibold))
				.foregroundStyle(.secondary)

			Grid(alignment: .leading, horizontalSpacing: 28, verticalSpacing: 6) {
				GridRow {
					Text("")
					Text("Read").font(.caption).foregroundStyle(.secondary)
					Text("Write").font(.caption).foregroundStyle(.secondary)
				}
				permissionRow("Owner", readBit: 0o400, writeBit: 0o200)
				permissionRow("Group", readBit: 0o040, writeBit: 0o020)
				permissionRow("Everyone", readBit: 0o004, writeBit: 0o002)
			}
		}
	}

	@ViewBuilder
	private func infoRow<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
		GridRow {
			Text(title)
				.font(.caption)
				.foregroundStyle(.secondary)
				.gridColumnAlignment(.trailing)
			content()
				.font(.system(size: 12))
		}
	}

	private func permissionRow(_ title: String, readBit: Int, writeBit: Int) -> some View {
		GridRow {
			Text(title)
				.font(.system(size: 12))
			Toggle("", isOn: permissionBinding(readBit))
				.labelsHidden()
				.toggleStyle(.checkbox)
			Toggle("", isOn: permissionBinding(writeBit))
				.labelsHidden()
				.toggleStyle(.checkbox)
		}
	}

	private func permissionBinding(_ bit: Int) -> Binding<Bool> {
		Binding(
			get: { (mode & bit) != 0 },
			set: { isOn in
				if isOn {
					mode |= bit
				} else {
					mode &= ~bit
				}
				statusMessage = nil
			}
		)
	}

	// MARK: - Formatting

	private var sizeText: String {
		if isCalculatingSize { return "Calculating…" }
		guard let size else { return "--" }
		return ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
	}

	private func formatted(_ date: Date?) -> String {
		guard let date else { return "--" }
		return date.formatted(date: .long, time: .shortened)
	}

	// MARK: - Loading

	@MainActor
	private func loadMetadata() async {
		let url = itemURL
		statusMessage = nil

		let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
		mode = ((attributes?[.posixPermissions] as? NSNumber)?.intValue ?? 0) & 0o777
		createdDate = attributes?[.creationDate] as? Date
		modifiedDate = attributes?[.modificationDate] as? Date

		let directory = (attributes?[.type] as? FileAttributeType) == .typeDirectory
		isDirectory = directory

		if directory {
			isCalculatingSize = true
			size = nil
			let calculated = await viewModel.service.recursiveSize(of: url)
			guard itemURL == url else { return }
			size = calculated
			isCalculatingSize = false
		} else {
			size = (attributes?[.size] as? NSNumber)?.int64Value ?? 0
		}
	}

	// MARK: - Applying edits

	@MainActor
	private func applyChanges() async {
		errorMessage = nil
		statusMessage = nil
		isApplying = true
		defer { isApplying = false }

		let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !trimmed.isEmpty else {
			errorMessage = "Name can’t be empty."
			return
		}
		guard !trimmed.contains("/") else {
			errorMessage = "Name can’t contain “/”."
			return
		}

		var targetURL = itemURL
		if trimmed != itemURL.lastPathComponent {
			let destination = itemURL.deletingLastPathComponent().appendingPathComponent(trimmed)
			if FileManager.default.fileExists(atPath: destination.path) {
				errorMessage = "An item named “\(trimmed)” already exists in this folder."
				return
			}

			do {
				try await viewModel.service.moveItem(at: itemURL, to: destination)
				itemURL = destination
				targetURL = destination
				name = trimmed
				await viewModel.load()
				viewModel.selectedItemIDs = [destination]
			} catch {
				errorMessage = "Could not rename the item: \(error.localizedDescription)"
				return
			}
		}

		let attributes = try? FileManager.default.attributesOfItem(atPath: targetURL.path)
		let currentMode = ((attributes?[.posixPermissions] as? NSNumber)?.intValue ?? 0) & 0o777
		let desiredMode = mode & 0o777
		if currentMode != desiredMode {
			do {
				try await viewModel.service.setPermissions(desiredMode, of: targetURL)
			} catch {
				errorMessage = "Could not change permissions: \(error.localizedDescription)"
				return
			}
		}

		statusMessage = "Changes saved."
	}
}
