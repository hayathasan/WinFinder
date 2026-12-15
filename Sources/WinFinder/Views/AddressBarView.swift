import SwiftUI

/// Actions exposed to menu commands (Cmd+L, Cmd+F) via focused values.
struct AddressBarActions {
	var beginEditingPath: () -> Void
	var focusSearch: () -> Void
}

private struct AddressBarActionsKey: FocusedValueKey {
	typealias Value = AddressBarActions
}

extension FocusedValues {
	var addressBarActions: AddressBarActions? {
		get { self[AddressBarActionsKey.self] }
		set { self[AddressBarActionsKey.self] = newValue }
	}
}

/// Navigation buttons, an editable breadcrumb/path bar, and an instant search field.
struct AddressBarView: View {
	@ObservedObject var viewModel: ExplorerViewModel

	@State private var isEditingPath = false
	@State private var pathDraft = ""
	@FocusState private var focusedField: Field?

	private enum Field {
		case path
		case search
	}

	var body: some View {
		HStack(spacing: 6) {
			navButton("chevron.left", help: "Back", enabled: viewModel.canGoBack) {
				await viewModel.goBack()
			}
			navButton("chevron.right", help: "Forward", enabled: viewModel.canGoForward) {
				await viewModel.goForward()
			}
			navButton("arrow.up", help: "Up", enabled: viewModel.canGoUp) {
				await viewModel.goUp()
			}

			pathBar
			searchBox
		}
		.padding(.horizontal, 10)
		.padding(.vertical, 8)
		.background(Color(nsColor: .windowBackgroundColor))
		.background {
			// Alt+D fallback shortcut for editing the address bar.
			Button("") { beginEditingPath() }
				.keyboardShortcut("d", modifiers: .option)
				.frame(width: 0, height: 0)
				.opacity(0)
				.accessibilityHidden(true)
		}
		.focusedValue(\.addressBarActions, AddressBarActions(
			beginEditingPath: beginEditingPath,
			focusSearch: focusSearch
		))
		.onChange(of: viewModel.currentURL) { _, _ in
			if isEditingPath {
				isEditingPath = false
				focusedField = nil
			}
		}
	}

	// MARK: - Navigation buttons

	private func navButton(
		_ systemImage: String,
		help: String,
		enabled: Bool,
		action: @escaping () async -> Void
	) -> some View {
		Button {
			Task { await action() }
		} label: {
			Image(systemName: systemImage)
				.font(.system(size: 13, weight: .semibold))
				.frame(width: 26, height: 24)
				.contentShape(Rectangle())
		}
		.buttonStyle(.borderless)
		.disabled(!enabled)
		.help(help)
	}

	// MARK: - Path / breadcrumb bar

	@ViewBuilder
	private var pathBar: some View {
		Group {
			if isEditingPath {
				TextField("Type a path, e.g. ~/Downloads", text: $pathDraft)
					.textFieldStyle(.plain)
					.font(.system(size: 13))
					.focused($focusedField, equals: .path)
					.onSubmit(commitPath)
					.onExitCommand { cancelEditingPath() }
					.padding(.horizontal, 6)
			} else {
				HStack(spacing: 0) {
					ForEach(breadcrumbs) { crumb in
						breadcrumbButton(crumb)
						if crumb.id != breadcrumbs.last?.id {
							Image(systemName: "chevron.right")
								.font(.system(size: 9, weight: .semibold))
								.foregroundStyle(.tertiary)
						}
					}
					Color.clear
						.frame(maxWidth: .infinity, maxHeight: .infinity)
						.contentShape(Rectangle())
						.onTapGesture { beginEditingPath() }
						.help("Click to edit the path (⌘L or ⌥D)")
				}
				.padding(.horizontal, 4)
			}
		}
		.frame(height: 26)
		.background(
			RoundedRectangle(cornerRadius: 6)
				.fill(Color(nsColor: .textBackgroundColor))
		)
		.overlay(
			RoundedRectangle(cornerRadius: 6)
				.strokeBorder(isEditingPath ? Color.accentColor : Color.primary.opacity(0.12), lineWidth: 1)
		)
		.frame(maxWidth: .infinity)
	}

	private struct Breadcrumb: Identifiable {
		let id: String
		let title: String
		let url: URL
	}

	private var breadcrumbs: [Breadcrumb] {
		let path = viewModel.currentURL.standardizedFileURL.path
		let components = path.split(separator: "/").map(String.init)

		var result: [Breadcrumb] = [
			Breadcrumb(id: "/", title: "This Mac", url: URL(fileURLWithPath: "/", isDirectory: true))
		]
		var running = URL(fileURLWithPath: "/", isDirectory: true)
		for component in components {
			running.appendPathComponent(component, isDirectory: true)
			result.append(Breadcrumb(id: running.path, title: component, url: running))
		}
		return result
	}

	private func breadcrumbButton(_ crumb: Breadcrumb) -> some View {
		let isCurrent = crumb.id == viewModel.currentURL.standardizedFileURL.path
		return Button {
			guard !isCurrent else { return }
			Task { await viewModel.navigate(to: crumb.url) }
		} label: {
			Text(crumb.title)
				.font(.system(size: 13, weight: isCurrent ? .semibold : .regular))
				.lineLimit(1)
				.truncationMode(.middle)
				.padding(.horizontal, 6)
				.padding(.vertical, 4)
				.contentShape(RoundedRectangle(cornerRadius: 4))
		}
		.buttonStyle(.plain)
		.help(crumb.url.path)
	}

	// MARK: - Path editing

	private func beginEditingPath() {
		pathDraft = viewModel.currentURL.path
		isEditingPath = true
		DispatchQueue.main.async { focusedField = .path }
	}

	private func cancelEditingPath() {
		isEditingPath = false
		focusedField = nil
	}

	private func commitPath() {
		let raw = pathDraft.trimmingCharacters(in: .whitespacesAndNewlines)
		isEditingPath = false
		focusedField = nil
		guard !raw.isEmpty else { return }

		let expanded: String
		if raw.hasPrefix("~") {
			expanded = (raw as NSString).expandingTildeInPath
		} else if raw.hasPrefix("/") {
			expanded = raw
		} else {
			expanded = viewModel.currentURL.appendingPathComponent(raw).path
		}

		let url = URL(fileURLWithPath: expanded, isDirectory: true).standardizedFileURL
		Task { await viewModel.navigate(to: url) }
	}

	// MARK: - Search

	private var searchBox: some View {
		HStack(spacing: 4) {
			Image(systemName: "magnifyingglass")
				.font(.system(size: 12))
				.foregroundStyle(.secondary)

			TextField("Search", text: $viewModel.searchQuery)
				.textFieldStyle(.plain)
				.font(.system(size: 13))
				.focused($focusedField, equals: .search)

			if !viewModel.searchQuery.isEmpty {
				Button {
					viewModel.searchQuery = ""
				} label: {
					Image(systemName: "xmark.circle.fill")
						.foregroundStyle(.secondary)
				}
				.buttonStyle(.plain)
				.help("Clear search")
			}
		}
		.padding(.horizontal, 8)
		.frame(width: 200, height: 26)
		.background(
			RoundedRectangle(cornerRadius: 6)
				.fill(Color(nsColor: .textBackgroundColor))
		)
		.overlay(
			RoundedRectangle(cornerRadius: 6)
				.strokeBorder(focusedField == .search ? Color.accentColor : Color.primary.opacity(0.12), lineWidth: 1)
		)
	}

	private func focusSearch() {
		DispatchQueue.main.async { focusedField = .search }
	}
}
