// Per-client capabilities for one explicitly selected library, checked again on every transcript request.
import CryptoKit
import Foundation
import ReechoCore
import SwiftUI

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

struct AssistantAccessSheet: View {
    let folder: LibraryFolder
    @Environment(\.dismiss) private var dismiss
    @State private var client = MeetingClient.claude
    @State private var grant: MeetingGrant?
    @State private var message: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Assistant access").font(.title2)
            Picker("Assistant", selection: $client) { ForEach(MeetingClient.allCases) { Text($0.rawValue).tag($0) } }
            Text(
                "Allow this assistant to list saved meetings and read their transcripts in this library. Meetings detected from ordinary memos require “Include in Assistant Access” on the recording. It may send the text to its provider. Audio, private notes and ordinary voice memos stay outside this connection."
            )
            if let grant {
                Text(
                    grant.libraryID == folder.id
                        ? "Access is on for this library." : "Access is on for another library.")
                Button("Revoke Access", role: .destructive) {
                    do {
                        try MeetingGrant.revoke(client)
                        reload()
                    } catch { message = error.localizedDescription }
                }
            }
            Button(grant == nil ? "Allow & Copy Configuration" : "Replace Key & Copy Configuration") {
                do {
                    guard let command = Bundle.main.executableURL else { throw CocoaError(.fileNoSuchFile) }
                    let token = try MeetingGrant.issue(client, folder: folder)
                    var server: [String: Any] = [
                        "command": command.path, "args": ["--meetings-mcp"],
                        "env": ["REECHO_MCP_CLIENT": client.rawValue, "REECHO_MCP_TOKEN": token],
                    ]
                    if client == .chatGPT { server["type"] = "stdio" }
                    let data = try JSONSerialization.data(
                        withJSONObject: ["mcpServers": ["reecho": server]], options: [.prettyPrinted, .sortedKeys])
                    NSPasteboard.general.prepareForNewContents(with: .currentHostOnly)
                    NSPasteboard.general.setString(String(decoding: data, as: UTF8.self), forType: .string)
                    reload()
                    message =
                        client == .claude
                        ? "Paste the configuration into Claude Desktop’s MCP settings and restart Claude."
                        : "Use this as mcp.json in your private ChatGPT Desktop plugin. The configuration contains your access key."
                } catch { message = error.localizedDescription }
            }
            if let message { Text(message).font(.callout).foregroundStyle(.secondary).textSelection(.enabled) }
            HStack {
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }.padding(20).frame(width: 410)
            .onAppear { reload() }.onChange(of: client) { reload() }
    }
    private func reload() {
        grant = try? MeetingGrant.read(client)
        message = nil
    }
}
