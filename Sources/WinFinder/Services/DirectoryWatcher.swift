import Darwin
import Foundation

/// Watches a directory using a vnode dispatch source and reports coalesced changes on the main queue.
final class DirectoryWatcher {
	private let queue = DispatchQueue(label: "com.winfinder.directory-watcher", qos: .utility)
	private let onChange: () -> Void
	private var source: DispatchSourceFileSystemObject?
	private var debounceWorkItem: DispatchWorkItem?

	init(onChange: @escaping () -> Void) {
		self.onChange = onChange
	}

	/// Starts watching `url`, replacing any previous watch.
	func watch(url: URL) {
		stop()

		let descriptor = open(url.path, O_EVTONLY)
		guard descriptor >= 0 else { return }

		let source = DispatchSource.makeFileSystemObjectSource(
			fileDescriptor: descriptor,
			eventMask: [.write, .delete, .rename, .revoke],
			queue: queue
		)
		source.setEventHandler { [weak self] in
			self?.scheduleNotification()
		}
		source.setCancelHandler {
			close(descriptor)
		}
		self.source = source
		source.resume()
	}

	/// Stops watching and releases the directory descriptor.
	func stop() {
		debounceWorkItem?.cancel()
		debounceWorkItem = nil

		if let source {
			source.cancel()
		}
		source = nil
	}

	deinit {
		stop()
	}

	private func scheduleNotification() {
		debounceWorkItem?.cancel()

		let workItem = DispatchWorkItem { [weak self] in
			guard let self else { return }
			DispatchQueue.main.async {
				self.onChange()
			}
		}
		debounceWorkItem = workItem
		queue.asyncAfter(deadline: .now() + 0.2, execute: workItem)
	}
}
