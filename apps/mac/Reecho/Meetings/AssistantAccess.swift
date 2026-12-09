// Configure library-scoped assistant access and show the signed local plugin helper.
import ReechoCore
import SwiftUI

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
            VStack(alignment: .leading, spacing: 8) {
                Text("What this assistant can read").font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Text("Meeting titles, dates, and IDs; transcripts with estimated speaker labels and any names you add.")
                Text(
                    "Meetings you record are included by default. Memos marked as meetings are included only if you choose Include in Assistant Access. Audio, notes, summaries, and other memos aren’t shared."
                )
                Text(
                    "The assistant may send this data to its provider. Revoking access stops future reads but can’t recall data already shared."
                )
            }
            .fixedSize(horizontal: false, vertical: true)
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
                    if client == .chatGPT {
                        server["type"] = "stdio"
                        server["command"] = "./reecho-meetings"
                    }
                    var configuration: [String: Any] = ["mcpServers": ["reecho": server]]
                    if client == .chatGPT {
                        configuration["$schema"] = "https://agent-plugins.org/schemas/1.0.0/mcp.schema.json"
                    }
                    let data = try JSONSerialization.data(
                        withJSONObject: configuration, options: [.prettyPrinted, .sortedKeys])
                    NSPasteboard.general.prepareForNewContents(with: .currentHostOnly)
                    NSPasteboard.general.setString(String(decoding: data, as: UTF8.self), forType: .string)
                    reload()
                    message =
                        client == .claude
                        ? "Paste the configuration into Claude Desktop’s MCP settings and restart Claude."
                        : "Save this as mcp.json in your private plugin folder. Copy the reecho-meetings helper into the same folder."
                } catch { message = error.localizedDescription }
            }
            if client == .chatGPT, let helper = Bundle.main.url(forAuxiliaryExecutable: "reecho-meetings") {
                Button("Show Plugin Helper in Finder") { NSWorkspace.shared.activateFileViewerSelecting([helper]) }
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
