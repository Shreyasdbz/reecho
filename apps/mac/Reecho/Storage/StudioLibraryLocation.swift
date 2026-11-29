// Opens the user’s chosen Studio library and exposes recovery when a drive is unavailable.
import AppKit
import Observation
import ReechoCore

// Only this actor touches the store. A slow bookmark or provider never holds up the UI or global key listener.
private actor StudioFolders {
    private let store: LibraryFolderStore

    init(local: URL, suiteName: String?) {
        store = LibraryFolderStore(
            localRoot: local, defaults: suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard)
    }
    func resolve() throws -> LibraryFolder { try store.resolve() }
    func select(_ kind: LibraryFolderKind, in folder: URL?) throws -> LibraryFolder {
        try store.select(kind, in: folder)
    }
}

@MainActor
@Observable
final class StudioLibraryLocation {
    private(set) var folder: LibraryFolder?
    var root: URL? { folder?.root }
    private(set) var revision: UInt = 0
    @ObservationIgnored var onLibraryChange: (() -> Void)?
    @ObservationIgnored var onDictionaryChange: (() -> Void)?
    @ObservationIgnored private var watcher: LibraryFolderWatcher?
    @ObservationIgnored private var memoRefresh: Task<Void, Never>?
    @ObservationIgnored private var rootRefresh: Task<Void, Never>?
    private(set) var locationLabel = "Library unavailable"
    private(set) var failure: String?
    private let defaults: UserDefaults
    var selectedExternalID: UUID? { LibraryFolderStore.selectedExternalID(in: defaults) }
    private let worker: StudioFolders
    private(set) var opening = false
    private var switching = false
    @ObservationIgnored private var lastError: (any Error)?
    private var generation = 0

    init(
        suiteName: String? = nil,
        localRoot: URL = URL.applicationSupportDirectory.appending(path: "Reecho/Library", directoryHint: .isDirectory)
    ) {
        defaults = suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
        worker = StudioFolders(local: localRoot, suiteName: suiteName)
        refresh()
    }

    /// Recheck the saved bookmark after a mount, cloud download or account change.
    func refresh() {
        guard !switching else { return }
        resolve(kind: nil, selected: nil)
    }

    /// Fast snapshot for Studio. Its file operations check the identity again on their worker.
    func requireLibrary() throws -> LibraryFolder {
        if switching { throw LibraryFolderError.opening }
        if let folder { return folder }
        if let lastError { throw lastError }
        throw LibraryFolderError.opening
    }

    func useLocal() {
        select(.local, folder: nil)
    }

    func choose(_ kind: LibraryFolderKind) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Use Folder"
        if kind == .iCloud {
            panel.title = "Choose your iCloud Drive library"
            panel.message =
                "Choose iCloud Drive or a folder inside it. Reecho opens or creates a Reecho folder there for your memo recordings and transcripts."
            // This is a Finder starting location, never a path we create or rely on for access.
            let drive = FileManager.default.homeDirectoryForCurrentUser.appending(
                path: "Library/Mobile Documents/com~apple~CloudDocs", directoryHint: .isDirectory)
            if FileManager.default.isUbiquitousItem(at: drive) { panel.directoryURL = drive }
        } else {
            panel.title = "Choose your Studio library"
            panel.message =
                "Reecho will keep memo recordings and transcripts in this folder. Choose an existing library to open its memos."
            panel.directoryURL = root
        }
        guard panel.runModal() == .OK, let selected = panel.url else { return }
        select(kind, folder: selected)
    }

    func select(_ kind: LibraryFolderKind, folder: URL?) {
        resolve(kind: kind, selected: folder)
    }

    private func resolve(kind: LibraryFolderKind?, selected: URL?) {
        generation += 1
        let request = generation
        opening = true
        switching = kind != nil
        Task {
            do {
                let library: LibraryFolder
                if let kind {
                    library = try await worker.select(kind, in: selected)
                } else {
                    library = try await worker.resolve()
                }
                guard generation == request else { return }
                lastError = nil
                opened(library)
            } catch {
                guard generation == request else { return }
                // A failed switch keeps the previous library active; a disconnected selection stays disconnected.
                if kind == nil || folder == nil {
                    updateFolder(nil)
                    lastError = error
                    locationLabel = "Library unavailable"
                }
                failure = error.localizedDescription
            }
            opening = false
            switching = false
        }
    }

    private func opened(_ library: LibraryFolder) {
        updateFolder(library)
        switch library.kind {
        case .local: locationLabel = "On My Mac"
        case .iCloud: locationLabel = "iCloud Drive"
        case .custom: locationLabel = library.root.lastPathComponent
        }
        failure = nil
    }

    private func updateFolder(_ library: LibraryFolder?) {
        guard library != folder else { return }
        watcher?.stop()
        watcher = nil
        folder = library
        if let library {
            watcher = LibraryFolderWatcher(root: library.root) { [weak self] change in
                Task { @MainActor in self?.changed(change, library: library) }
            }
        }
        onLibraryChange?()
    }

    private func changed(_ change: LibraryFolderWatcher.Change, library: LibraryFolder) {
        guard library == folder else { return }
        switch change {
        case .dictionary:
            onDictionaryChange?()
        case .memos:
            memoRefresh?.cancel()
            memoRefresh = Task {
                try? await Task.sleep(for: .milliseconds(400))
                guard !Task.isCancelled else { return }
                revision &+= 1
            }
        case .root:
            rootRefresh?.cancel()
            rootRefresh = Task {
                try? await Task.sleep(for: .milliseconds(450))
                guard !Task.isCancelled else { return }
                refresh()
            }
        }
    }

    deinit { watcher?.stop() }
}
