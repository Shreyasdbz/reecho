// Filters and orders the Studio catalog using saved recording metadata.
#if os(macOS)
    import Foundation

    public enum RecordingFilter: String, CaseIterable {
        case all = "All"
        case memos = "Memos"
        case meetings = "Meetings"
        case hasSummary = "Has summary"

        public func includes(_ entry: MemoEntry) -> Bool {
            switch self {
            case .all: true
            case .memos: entry.memo.meetingOrigin == nil
            case .meetings: entry.memo.meetingOrigin != nil
            case .hasSummary: entry.summaryPreview != nil
            }
        }

        public func revealing(_ entry: MemoEntry) -> Self {
            includes(entry) ? self : .all
        }

        /// Whether a recording appears with the active filter and search text.
        public func includes(_ entry: MemoEntry, matching query: String) -> Bool {
            includes(entry) && entry.matchesSearch(query)
        }
    }

    public enum RecordingSort: String, CaseIterable {
        case newest = "Newest"
        case oldest = "Oldest"
        case longest = "Longest"
        case title = "Title"

        public func orders(_ lhs: MemoEntry, _ rhs: MemoEntry) -> Bool {
            switch self {
            case .newest, .oldest:
                break
            case .longest:
                let left = lhs.memo.duration ?? -.infinity
                let right = rhs.memo.duration ?? -.infinity
                if left != right { return left > right }
            case .title:
                let order = lhs.memo.displayTitle.localizedStandardCompare(rhs.memo.displayTitle)
                if order != .orderedSame { return order == .orderedAscending }
            }
            let left = (lhs.memo.createdAt, lhs.id.uuidString)
            let right = (rhs.memo.createdAt, rhs.id.uuidString)
            return self == .oldest ? left < right : left > right
        }
    }

    /// The visible sections of Studio’s library. Each section follows the same sort order.
    public struct RecordingSections {
        public let pinned: [MemoEntry]
        public let unpinned: [MemoEntry]

        public init(_ entries: [MemoEntry], filter: RecordingFilter, sort: RecordingSort, query: String) {
            let matching = entries.filter { filter.includes($0, matching: query) }.sorted(by: sort.orders)
            pinned = matching.filter { !$0.isDraft && $0.memo.isPinned }
            unpinned = matching.filter { $0.isDraft || !$0.memo.isPinned }
        }
    }
#endif
