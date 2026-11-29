// Per-client capabilities for one explicitly selected library, checked again on every transcript request.
import CryptoKit
import Foundation
import ReechoCore

enum MeetingClient: String, CaseIterable, Identifiable {
    case claude = "Claude Desktop"
    case chatGPT = "ChatGPT Desktop"
    var id: Self { self }
}

struct MeetingGrant: Codable {
    let libraryID: UUID
    let bookmark: Data
    let digest: Data

    private static func file(_ client: MeetingClient) -> URL {
        var root = URL.applicationSupportDirectory.appending(path: "Reecho")
        #if DEBUG
            if let path = ProcessInfo.processInfo.environment["REECHO_DEBUG_MCP_ROOT"] { root = URL(filePath: path) }
        #endif
        return root.appending(path: "Assistant Access/\(client.rawValue).json")
    }

    static func read(_ client: MeetingClient) throws -> Self {
        try JSONDecoder().decode(Self.self, from: Data(contentsOf: file(client)))
    }

    static func issue(_ client: MeetingClient, folder: LibraryFolder) throws -> String {
        let token = UUID().uuidString + UUID().uuidString
        let grant = Self(
            libraryID: folder.id, bookmark: try folder.root.bookmarkData(),
            digest: Data(SHA256.hash(data: Data(token.utf8))))
        let url = file(client)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(grant).write(to: url, options: .atomic)
        return token
    }

    static func revoke(_ client: MeetingClient) throws { try FileManager.default.removeItem(at: file(client)) }

    func store(token: String) throws -> MemoStore {
        guard !token.isEmpty, Data(SHA256.hash(data: Data(token.utf8))) == digest else {
            throw CocoaError(.fileReadNoPermission)
        }
        var stale = false
        let root = try URL(
            resolvingBookmarkData: bookmark, options: [.withoutUI, .withoutMounting],
            relativeTo: nil, bookmarkDataIsStale: &stale)
        guard try LibraryFolderStore.identifier(at: root) == libraryID else { throw LibraryFolderError.changedLibrary }
        return MemoStore(library: root, identity: libraryID, drafts: root)
    }
}
