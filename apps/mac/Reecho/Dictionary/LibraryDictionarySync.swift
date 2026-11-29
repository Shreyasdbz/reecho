// Routes dictation to a local dictionary snapshot and exchanges documents only for an opted-in library.
import Foundation
import Observation
import ReechoCore

/// Stable reference held by the vocabulary stage. In-flight reads can finish on the previously selected store.
final class DictionaryDestination: DictionaryStore, @unchecked Sendable {
    let original: any DictionaryStore
    private let lock = NSLock()
    private var selected: any DictionaryStore

    init(_ store: any DictionaryStore) {
        original = store
        selected = store
    }
    func use(_ store: any DictionaryStore) { lock.withLock { selected = store } }
    private var current: any DictionaryStore { lock.withLock { selected } }
    func entries(matching query: String) throws -> [DictionaryEntry] { try current.entries(matching: query) }
    @discardableResult func save(_ entry: DictionaryEntry) throws -> DictionaryEntry { try current.save(entry) }
    func delete(_ id: UUID) throws { try current.delete(id) }
    func deleteAll() throws { try current.deleteAll() }
}

@MainActor
@Observable
final class LibraryDictionarySync {
    private final class Permission: @unchecked Sendable {
        private let lock = NSLock()
        private var allows = true
        func revoke() { lock.withLock { allows = false } }
        var active: Bool { lock.withLock { allows } }
    }

    private let location: StudioLibraryLocation
    private let destination: DictionaryDestination
    private let defaults: UserDefaults
    private let cacheDirectory: URL
    private let reload: () -> Void
    private static let preference = "dictionary.sync.library.v1"
    private(set) var enabled = false
    private(set) var detail: String?
    private(set) var working = false
    var canEnable: Bool { location.folder.map { $0.kind != .local } ?? false }
    private var activeID: UUID?
    private var replica: SyncedDictionaryStore?
    private var permission = Permission()
    @ObservationIgnored private var scheduled: Task<Void, Never>?
    private var runAgain = false

    init(
        location: StudioLibraryLocation, destination: DictionaryDestination, defaults: UserDefaults = .standard,
        cacheDirectory: URL = URL.applicationSupportDirectory.appending(
            path: "Reecho/Dictionary Libraries", directoryHint: .isDirectory),
        reload: @escaping () -> Void
    ) {
        self.location = location
        self.destination = destination
        self.defaults = defaults
        self.cacheDirectory = cacheDirectory
        self.reload = reload
        location.onLibraryChange = { [weak self] in self?.reconcile() }
        location.onDictionaryChange = { [weak self] in self?.schedule() }
        reconcile()
    }

    func enable() {
        guard let folder = location.folder, folder.kind != .local else { return }
        do {
            try activate(folder.id, seed: destination.original.allEntries())
            defaults.set(folder.id.uuidString, forKey: Self.preference)
            schedule()
        } catch { detail = error.localizedDescription }
    }

    func disable() {
        defaults.removeObject(forKey: Self.preference)
        reset()
    }

    private func reconcile() {
        let saved = defaults.string(forKey: Self.preference).flatMap(UUID.init(uuidString:))
        guard let saved, saved == (location.folder?.id ?? location.selectedExternalID) else {
            reset()
            return
        }
        if activeID != saved {
            do {
                // A restored opt-in must have its previous local copy. A missing cache gets rebuilt from its library.
                try activate(saved, seed: [])
            } catch {
                reset()
                detail = error.localizedDescription
                return
            }
        }
        if location.folder == nil {
            cancelTransfer()
            detail = "Your words are available on this Mac. Reconnect the library to sync edits."
        } else {
            schedule()
        }
    }

    private func activate(_ id: UUID, seed: [DictionaryEntry]) throws {
        let next = try SyncedDictionaryStore(cacheDirectory: cacheDirectory, library: id, seed: seed)
        reset()
        destination.use(next)
        replica = next
        activeID = id
        enabled = true
        detail = nil
        reload()
    }

    private func cancelTransfer() {
        permission.revoke()
        permission = Permission()
        scheduled?.cancel()
        working = false
        runAgain = false
    }

    private func reset() {
        cancelTransfer()
        activeID = nil
        replica = nil
        enabled = false
        detail = nil
        destination.use(destination.original)
        reload()
    }

    /// Debounce a burst of word edits or provider notifications into one background transfer.
    func schedule() {
        guard enabled else { return }
        if working {
            runAgain = true
            return
        }
        scheduled?.cancel()
        scheduled = Task {
            try? await Task.sleep(for: .milliseconds(350))
            if !Task.isCancelled { syncNow() }
        }
    }

    func syncNow() {
        guard let folder = location.folder, activeID == folder.id, let replica else { return }
        if working {
            runAgain = true
            return
        }
        scheduled?.cancel()
        working = true
        detail = nil
        let grant = permission
        Task {
            do {
                try await Task.detached(priority: .utility) {
                    try replica.synchronize(in: folder.root, isActive: { grant.active })
                }.value
                guard grant.active else { return }
                detail = "Library checked. Your storage provider handles delivery to your other Macs."
                reload()
            } catch {
                guard grant.active else { return }
                detail = error.localizedDescription
            }
            working = false
            if runAgain {
                runAgain = false
                schedule()
            }
        }
    }
}
