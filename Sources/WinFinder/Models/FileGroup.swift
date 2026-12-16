import Foundation

/// Windows Explorer-style grouping categories.
enum GroupKey: String, CaseIterable, Codable {
	case none
	case name
	case dateModified
	case dateCreated
	case type
	case size

	var title: String {
		switch self {
		case .none: return "None"
		case .name: return "Name"
		case .dateModified: return "Date Modified"
		case .dateCreated: return "Date Created"
		case .type: return "Type"
		case .size: return "Size"
		}
	}
}

/// One bucket of items, e.g. "Today" or "Large (16 – 128 MB)".
struct FileGroup: Identifiable {
	let key: GroupKey
	/// Bucket position in ascending order; groups are ordered by this value.
	let order: Int
	let title: String
	var items: [FileItem]

	var id: String { "\(key.rawValue)#\(title)" }

	/// Folders are reported by Windows as "Unspecified" when grouping by size.
	var isUnspecified: Bool { key == .size && title == Grouping.unspecifiedTitle }
}

/// The visible order of a pane: group headers interleaved with their items.
enum FileRow: Identifiable {
	case header(FileGroup)
	case item(FileItem)

	var id: String {
		switch self {
		case .header(let group): return "group:\(group.id)"
		case .item(let item): return "item:\(item.url.path)"
		}
	}
}

/// Pure bucketing helpers shared by the view model and tests.
enum Grouping {
	static let unspecifiedTitle = "Unspecified"

	// MARK: - Buckets

	/// Name buckets: numbers, A–Z, then everything else.
	static func nameBucket(_ name: String) -> (order: Int, title: String) {
		guard let first = name.first else { return (27, "Other") }

		if first.isNumber {
			return (0, "0 – 9")
		}

		let letter = String(first).uppercased()
		if let scalar = letter.unicodeScalars.first, ("A"..."Z").contains(letter) {
			return (1 + Int(scalar.value - 65), letter)
		}
		return (27, "Other")
	}

	/// Date buckets follow Windows: Future down to "A long time ago".
	static func dateBucket(
		_ date: Date?,
		now: Date = Date(),
		calendar: Calendar = .current
	) -> (order: Int, title: String) {
		guard let date else { return (1, "A long time ago") }
		if date > now { return (9, "Future") }

		let startOfToday = calendar.startOfDay(for: now)
		if date >= startOfToday { return (8, "Today") }

		if let startOfYesterday = calendar.date(byAdding: .day, value: -1, to: startOfToday),
			date >= startOfYesterday {
			return (7, "Yesterday")
		}

		if let week = calendar.dateInterval(of: .weekOfYear, for: now) {
			if date >= week.start { return (6, "Earlier this week") }
			if let lastWeek = calendar.date(byAdding: .weekOfYear, value: -1, to: week.start),
				date >= lastWeek {
				return (5, "Last week")
			}
		}

		if let month = calendar.dateInterval(of: .month, for: now) {
			if date >= month.start { return (4, "Earlier this month") }
			if let lastMonth = calendar.date(byAdding: .month, value: -1, to: month.start),
				date >= lastMonth {
				return (3, "Last month")
			}
		}

		if let year = calendar.dateInterval(of: .year, for: now), date >= year.start {
			return (2, "Earlier this year")
		}

		return (1, "A long time ago")
	}

	/// Size buckets match Windows Explorer's labels.
	static func sizeBucket(_ size: Int64, isDirectory: Bool) -> (order: Int, title: String) {
		if isDirectory { return (0, unspecifiedTitle) }

		let kb: Int64 = 1024
		let mb = 1024 * kb

		if size == 0 { return (1, "Zero") }
		if size <= 16 * kb { return (2, "Tiny (0 – 16 KB)") }
		if size <= mb { return (3, "Small (16 KB – 1 MB)") }
		if size <= 16 * mb { return (4, "Medium (1 – 16 MB)") }
		if size <= 128 * mb { return (5, "Large (16 – 128 MB)") }
		return (6, "Huge (128 MB +)")
	}

	// MARK: - Groups

	/// Buckets already sorted items, keeping their relative order inside each group.
	/// `ascending` flips the group order, matching the active sort direction.
	static func groups(for items: [FileItem], by key: GroupKey, ascending: Bool) -> [FileGroup] {
		guard key != .none else { return [] }

		if key == .type {
			let byType = Dictionary(grouping: items, by: \.fileTypeDescription)
			return byType.keys
				.sorted { lhs, rhs in
					let ordered = lhs.localizedCaseInsensitiveCompare(rhs)
					return ascending ? ordered == .orderedAscending : ordered == .orderedDescending
				}
				.map { title in
					FileGroup(key: key, order: 0, title: title, items: byType[title] ?? [])
				}
		}

		var buckets: [Int: (title: String, items: [FileItem])] = [:]
		for item in items {
			let bucket: (order: Int, title: String)
			switch key {
			case .name:
				bucket = nameBucket(item.name)
			case .dateModified:
				bucket = dateBucket(item.dateModified)
			case .dateCreated:
				bucket = dateBucket(item.dateCreated)
			case .size:
				bucket = sizeBucket(item.size, isDirectory: item.isDirectory)
			case .none, .type:
				continue
			}

			buckets[bucket.order, default: (bucket.title, [])].items.append(item)
		}

		let orders = buckets.keys.sorted { ascending ? $0 < $1 : $0 > $1 }
		return orders.map { order in
			let bucket = buckets[order] ?? ("", [])
			return FileGroup(key: key, order: order, title: bucket.title, items: bucket.items)
		}
	}
}
