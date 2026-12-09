// Wires opted-in snippet exchange to a Finder selection and Storage settings.

import AppKit
import ReechoCore
import SwiftUI

@MainActor
@Observable
final class SpokenSnippetSync {
    let store: SpokenSnippetStore
    private let defaults: UserDefaults
    private static let bookmarkKey = "snippets.sync.folderBookmark.v1"
    private static let nameKey = "snippets.sync.folderName.v1"
    private(set) var enabled = false
    private(set) var choosing = false
    private(set) var working = false
    private(set) var detail: String?
    private(set) var folderName: String?
    private(set) var conflicts: [SpokenSnippet] = []
    private(set) var localRevision = 0
    private var transport: FileSnippetSyncTransport?
    @ObservationIgnored private var polling: Task<Void, Never>?
    @ObservationIgnored private var transfer: Task<Void, Never>?
    @ObservationIgnored private var pending = false

    init(store: SpokenSnippetStore, defaults: UserDefaults = .standard) {
        self.store = store
        self.defaults = defaults
        do {
            conflicts = try store.syncConflicts()
            guard let expected = try store.syncDestination() else { return }
            enabled = true
            folderName = defaults.string(forKey: Self.nameKey)
            guard let bookmark = defaults.data(forKey: Self.bookmarkKey) else { return }
            var stale = false
            let folder = try URL(
                resolvingBookmarkData: bookmark, options: [.withoutUI, .withoutMounting], relativeTo: nil,
                bookmarkDataIsStale: &stale)
            transport = FileSnippetSyncTransport(folder: folder, expected: expected)
            startPolling()
        } catch {
            detail = "The snippet sync folder or local copy couldn’t be opened."
        }
    }

    var canSync: Bool { transport != nil }

    func chooseFolder() {
        guard !enabled, !choosing else { return }
        let panel = NSOpenPanel()
        panel.title = "Choose a spoken snippet sync folder"
        panel.message =
            "Reecho will copy snippet names and insertion text to this folder. Its storage provider may copy them off this Mac."
        panel.prompt = "Sync Here"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        choosing = true
        panel.begin { [weak self] response in
            guard let self else { return }
            guard response == .OK, let folder = panel.url else {
                self.choosing = false
                return
            }
            Task {
                defer { self.choosing = false }
                do {
                    let (transport, bookmark) = try await Task.detached {
                        try (FileSnippetSyncTransport.select(folder), folder.bookmarkData())
                    }.value
                    try self.store.enableSync(destination: transport.destination)
                    self.defaults.set(bookmark, forKey: Self.bookmarkKey)
                    self.defaults.set(folder.lastPathComponent, forKey: Self.nameKey)
                    self.folderName = folder.lastPathComponent
                    self.transport = transport
                    self.enabled = true
                    self.detail = nil
                    self.localChanged()
                    self.startPolling()
                } catch {
                    self.detail = error.localizedDescription
                }
            }
        }
    }

    func disable() {
        do {
            try store.disableSync()
            enabled = false
            transport = nil
            pending = false
            polling?.cancel()
            transfer?.cancel()
            transfer = nil
            working = false
            detail = nil
        } catch {
            detail = error.localizedDescription
        }
    }

    func localChanged() {
        localRevision += 1
        conflicts = (try? store.syncConflicts()) ?? conflicts
        syncNow()
    }

    func syncNow() {
        guard enabled, let transport else { return }
        guard transfer == nil else {
            pending = true
            return
        }
        working = true
        transfer = Task { [weak self, store] in
            let result = await Task.detached {
                Result { try store.synchronize(using: transport) }
            }.value
            guard !Task.isCancelled, let self else { return }
            self.working = false
            self.transfer = nil
            switch result {
            case .success(let exchanged):
                self.detail = nil
                if exchanged {
                    self.localRevision += 1
                    self.conflicts = (try? store.syncConflicts()) ?? self.conflicts
                }
            case .failure(let error):
                self.detail = error.localizedDescription
            }
            if self.pending {
                self.pending = false
                self.syncNow()
            }
        }
    }

    private func startPolling() {
        syncNow()
        polling?.cancel()
        polling = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(15)) } catch { return }
                self?.syncNow()
            }
        }
    }
}

struct SpokenSnippetSyncSettings: View {
    let sync: SpokenSnippetSync

    var body: some View {
        Section {
            Toggle(
                "Sync spoken snippets",
                isOn: Binding(
                    get: { sync.enabled },
                    set: { if $0 { sync.chooseFolder() } else { sync.disable() } }
                )
            )
            .disabled(sync.choosing)
            if sync.enabled {
                LabeledContent("Sync folder", value: sync.folderName ?? "Unavailable")
                if !sync.canSync {
                    Text("Turn sync off and on to choose the folder again.")
                } else if sync.working {
                    ProgressView("Syncing snippets…").controlSize(.small)
                } else {
                    Button("Sync Now") { sync.syncNow() }
                }
            }
            if let detail = sync.detail { Text(detail).foregroundStyle(.secondary) }
        } header: {
            Text("Spoken Snippets")
        } footer: {
            Text(
                "Only snippet names and insertion text go to the folder you choose. Its storage provider may copy them off this Mac. Turning sync off keeps your snippets here and doesn’t remove copies already shared."
            )
        }
    }
}
