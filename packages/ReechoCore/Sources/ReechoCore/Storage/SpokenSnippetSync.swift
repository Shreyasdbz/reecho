// Merges portable spoken snippet revisions without putting transport on the dictation path.

import Foundation

/// Exchanges one opaque versioned document per writer for an explicitly selected destination.
public protocol SnippetSyncTransport: Sendable {
    var destination: UUID { get }
    func snapshots() throws -> [UUID: Data]
    func publish(
        _ data: Data, writer: UUID, replacing previous: Data?, authorize: (_ write: () throws -> Void) throws -> Void
    ) throws
}

/// Errors that leave the local copy available.
public enum SnippetSyncError: LocalizedError {
    case invalid, changedFolder, changedDuringSync, retiredSnippet, staleDraft

    public var errorDescription: String? {
        switch self {
        case .invalid: "A snippet sync file is invalid or too large."
        case .changedFolder: "The selected snippet sync folder changed. Choose it again to reconnect."
        case .changedDuringSync: "A snippet sync file changed during sync. Try again."
        case .retiredSnippet: "This snippet was deleted. Add it again as a new snippet."
        case .staleDraft: "This snippet changed while you were editing. Copy your draft before closing the editor."
        }
    }
}

extension SpokenSnippetStore {
    /// The opted-in destination, if any. A missing or unreadable replica never starts sync.
    public func syncDestination() throws -> UUID? {
        try lock.withLock { try loadReplica().flatMap { $0.session == nil ? nil : $0.destination } }
    }

    /// Saved alternate revisions from concurrent edits and same-name collisions.
    public func syncConflicts() throws -> [SpokenSnippet] {
        try lock.withLock { try loadReplica()?.conflicts ?? [] }
    }

    /// Enables exchange with this destination and migrates existing snippets without rewriting the legacy file.
    public func enableSync(destination: UUID) throws {
        try lock.withLock {
            let old = try loadReplica()
            var next: SnippetReplica
            if let old, old.destination == destination {
                next = old
            } else {
                next = SnippetReplica(destination: destination, archivedConflicts: old?.conflicts ?? [])
                if let old { next.previouslyRetiredIDs = old.retiredIDs }
                try next.replace(try (old?.visible ?? legacyEntries()).map { try $0.validated() })
            }
            next.session = UUID()
            try saveReplica(next)
        }
    }

    /// Stops future exchanges while leaving the merged local copy and its revisions intact.
    public func disableSync() throws {
        try lock.withLock {
            guard var replica = try loadReplica(), replica.session != nil else { return }
            replica.session = nil
            try saveReplica(replica)
        }
    }

    /// Imports available snapshots and publishes this Mac's revisions; call from a background task.
    @discardableResult public func synchronize(using transport: any SnippetSyncTransport) throws -> Bool {
        try exchangeLock.withLock {
            guard let start = try lock.withLock({ try loadReplica() }), let session = start.session,
                start.destination == transport.destination
            else { return false }
            let snapshots = try transport.snapshots()
            var remote: [UUID: [UUID: SnippetRevision]] = [:]
            for (writer, bytes) in snapshots {
                let document: SnippetSyncDocument = try SnippetSyncDocument.decode(bytes)
                guard document.schema == 1, document.destination == start.destination, document.writer == writer
                else { throw SnippetSyncError.invalid }
                for (id, revision) in document.revisions { try revision.validate(id: id, writer: writer) }
                remote[writer] = document.revisions
            }
            let outbound = try lock.withLock {
                guard var replica = try loadReplica(), replica.session == session else { throw CancellationError() }
                let original = replica.revisions
                for (writer, revisions) in remote {
                    for (id, incoming) in revisions { try replica.merge(incoming, id: id, writer: writer) }
                }
                try replica.retireReturningIDs()
                if replica.revisions != original { try saveReplica(replica) }
                return replica.revisions[replica.writer] ?? [:]
            }
            if remote[start.writer] != outbound, !(remote[start.writer] == nil && outbound.isEmpty) {
                let document = SnippetSyncDocument(
                    destination: start.destination, writer: start.writer, revisions: outbound)
                try transport.publish(
                    try SnippetSyncDocument.encode(document), writer: start.writer, replacing: snapshots[start.writer]
                ) { write in
                    try lock.withLock {
                        guard try loadReplica()?.session == session else { throw CancellationError() }
                        try write()
                    }
                }
            }
            return true
        }
    }

    private var replicaURL: URL { url.deletingLastPathComponent().appending(path: "snippet-replica-v1.json") }

    func loadReplica() throws -> SnippetReplica? {
        do {
            let replica: SnippetReplica = try SnippetSyncDocument.decode(Data(contentsOf: replicaURL))
            guard replica.schema == 1 else { throw SnippetSyncError.invalid }
            return replica
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        }
    }

    func saveReplica(_ replica: SnippetReplica) throws {
        try Self.writeLocal(SnippetSyncDocument.encode(replica), to: replicaURL)
    }
}

struct SnippetSyncDocument: Codable {
    static let maxBytes = 16 * 1024 * 1024
    var schema = 1
    let destination: UUID
    let writer: UUID
    let revisions: [UUID: SnippetRevision]

    static func decode<T: Decodable>(_ data: Data) throws -> T {
        guard data.count <= maxBytes else { throw SnippetSyncError.invalid }
        return try JSONDecoder().decode(T.self, from: data)
    }

    static func encode<T: Encodable>(_ value: T) throws -> Data {
        let data = try JSONEncoder().encode(value)
        guard data.count <= maxBytes else { throw SnippetSyncError.invalid }
        return data
    }
}

struct SnippetRevision: Codable, Equatable {
    let writer: UUID
    let clock: [UUID: Int64]
    let snippet: SpokenSnippet?

    var time: Int64 { clock[writer] ?? 0 }

    func precedes(_ other: Self) -> Bool {
        if time != other.time { return time < other.time }
        return writer.uuidString < other.writer.uuidString
    }

    func sees(_ other: Self) -> Bool {
        clock[other.writer, default: 0] >= other.time
    }

    func validate(id: UUID, writer: UUID) throws {
        guard self.writer == writer, time > 0, time < Int64.max,
            clock.values.allSatisfy({ $0 > 0 && $0 <= time })
        else { throw SnippetSyncError.invalid }
        if let snippet {
            guard snippet.id == id, try snippet.validated() == snippet else { throw SnippetSyncError.invalid }
        }
    }
}

struct SnippetReplica: Codable {
    var schema = 1
    let destination: UUID
    var writer = UUID()
    var session: UUID?
    var revisions: [UUID: [UUID: SnippetRevision]] = [:]
    var archivedConflicts: [SpokenSnippet]
    var previouslyRetiredIDs: Set<UUID>?

    private var byID: [UUID: [SnippetRevision]] {
        var result: [UUID: [SnippetRevision]] = [:]
        for records in revisions.values {
            for (id, record) in records { result[id, default: []].append(record) }
        }
        return result
    }

    private var live: [SnippetRevision] {
        byID.values.compactMap(Self.latestLiveRevision)
    }

    func liveSnippet(id: UUID) -> SpokenSnippet? {
        Self.latestLiveRevision(in: revisions.values.compactMap { $0[id] })?.snippet
    }

    private static func latestLiveRevision(in versions: [SnippetRevision]) -> SnippetRevision? {
        guard versions.allSatisfy({ $0.snippet != nil }) else { return nil }
        return versions.max { $0.precedes($1) }
    }

    var retiredIDs: Set<UUID> {
        (previouslyRetiredIDs ?? []).union(byID.filter { $0.value.contains { $0.snippet == nil } }.keys)
    }

    mutating func retireReturningIDs() throws {
        guard let previouslyRetiredIDs, !previouslyRetiredIDs.isEmpty else { return }
        for (id, versions) in byID
        where previouslyRetiredIDs.contains(id) && versions.allSatisfy({ $0.snippet != nil }) {
            try record(id: id, snippet: nil)
        }
    }

    private var winners: [String: SnippetRevision] {
        var winners: [String: SnippetRevision] = [:]
        for version in live {
            guard let snippet = version.snippet else { continue }
            let key = snippet.name.lowercased()
            if let prior = winners[key] {
                if prior.precedes(version)
                    || (prior.time == version.time && prior.writer == version.writer
                        && (prior.snippet?.id.uuidString ?? "") < snippet.id.uuidString)
                {
                    winners[key] = version
                }
            } else {
                winners[key] = version
            }
        }
        return winners
    }

    var visible: [SpokenSnippet] {
        winners.values.compactMap(\.snippet).sorted { $0.name.lowercased() < $1.name.lowercased() }
    }

    var conflicts: [SpokenSnippet] {
        let winners = winners
        var result = archivedConflicts
        for versions in byID.values {
            guard let latest = Self.latestLiveRevision(in: versions), let snippet = latest.snippet else { continue }
            if winners[snippet.name.lowercased()]?.snippet != snippet { result.append(snippet) }
            for revision in versions where !latest.sees(revision) {
                if let alternate = revision.snippet, alternate != snippet { result.append(alternate) }
            }
        }
        return result
    }

    mutating func merge(_ incoming: SnippetRevision, id: UUID, writer: UUID) throws {
        if let old = revisions[writer]?[id] {
            if old.time == incoming.time, old != incoming { throw SnippetSyncError.invalid }
            if old.time >= incoming.time { return }
            guard old.snippet != nil || incoming.snippet == nil else { throw SnippetSyncError.invalid }
        }
        revisions[writer, default: [:]][id] = incoming
    }

    mutating func replace(_ entries: [SpokenSnippet]) throws {
        guard Set(entries.map(\.id)).count == entries.count else { throw SnippetSyncError.invalid }
        guard Set(entries.map { $0.name.lowercased() }).count == entries.count else {
            throw SpokenSnippet.ValidationError.duplicateName
        }
        let before = Dictionary(uniqueKeysWithValues: visible.map { ($0.id, $0) })
        let after = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
        let living = live.compactMap(\.snippet)
        for (id, entry) in before where after[id] == nil {
            try record(id: id, snippet: nil)
            for duplicate in living
            where duplicate.id != id && duplicate.name.lowercased() == entry.name.lowercased() {
                try record(id: duplicate.id, snippet: nil)
            }
        }
        for entry in entries where entry != before[entry.id] {
            try record(id: entry.id, snippet: entry)
        }
    }

    private mutating func record(id: UUID, snippet: SpokenSnippet?) throws {
        if snippet != nil, previouslyRetiredIDs?.contains(id) == true { throw SnippetSyncError.retiredSnippet }
        var clock: [UUID: Int64] = [:]
        for version in byID[id] ?? [] {
            guard snippet == nil || version.snippet != nil else { throw SnippetSyncError.retiredSnippet }
            for (writer, time) in version.clock { clock[writer] = max(clock[writer, default: 0], time) }
        }
        let current = clock.values.max() ?? 0
        guard current < Int64.max - 1 else { throw SnippetSyncError.invalid }
        clock[writer] = current + 1
        revisions[writer, default: [:]][id] = SnippetRevision(writer: writer, clock: clock, snippet: snippet)
    }
}
