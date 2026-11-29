// Serve the same transcript protocol from the app and the standalone desktop plugin helper.
import Foundation
import ReechoCore

final class MeetingMCP {
    typealias Object = [String: Any]
    private let env = ProcessInfo.processInfo.environment
    private var initialized = false

    func serve() {
        var line = Data()
        while true {
            let chunk = FileHandle.standardInput.availableData
            if chunk.isEmpty { return }
            for byte in chunk {
                if byte == 10 {
                    if let reply = response(line), let data = try? JSONSerialization.data(withJSONObject: reply) {
                        FileHandle.standardOutput.write(data + Data([10]))
                    }
                    line.removeAll(keepingCapacity: true)
                } else {
                    guard line.count < 65_536 else { return }
                    line.append(byte)
                }
            }
        }
    }

    private func response(_ line: Data) -> Object? {
        guard let request = try? JSONSerialization.jsonObject(with: line) as? Object else {
            return failure(NSNull(), -32700, "Parse error")
        }
        let id = request["id"] ?? NSNull()
        guard request["jsonrpc"] as? String == "2.0", let method = request["method"] as? String else {
            return failure(id, -32600, "Invalid request")
        }
        guard request["id"] != nil else { return nil }
        guard id is String || id is NSNumber else { return failure(NSNull(), -32600, "Invalid request ID") }
        let params = request["params"] as? Object ?? [:]
        let result: Object
        switch method {
        case "initialize":
            let supported = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]
            let requested = params["protocolVersion"] as? String ?? ""
            result = [
                "protocolVersion": supported.contains(requested) ? requested : supported[0],
                "capabilities": ["tools": [:]], "serverInfo": ["name": "Reecho Meetings", "version": "0.1"],
            ]
            initialized = true
        case "ping": result = [:]
        default:
            guard initialized else { return failure(id, -32002, "Initialize first") }
            switch method {
            case "tools/list": result = ["tools": Self.tools]
            case "tools/call":
                guard let name = params["name"] as? String,
                    ["search_meetings", "get_meeting_transcript"].contains(name)
                else { return failure(id, -32602, "Unknown tool") }
                let args = params["arguments"] as? Object ?? [:]
                guard params["arguments"] == nil || params["arguments"] is Object,
                    Self.validArguments(args, for: name)
                else { return failure(id, -32602, "Invalid tool arguments") }
                do {
                    guard let client = env["REECHO_MCP_CLIENT"].flatMap(MeetingClient.init(rawValue:)),
                        let token = env["REECHO_MCP_TOKEN"]
                    else { throw CocoaError(.fileReadNoPermission) }
                    let store = try MeetingGrant.read(client).store(token: token)
                    result = try call(name, args, store)
                } catch {
                    result = [
                        "isError": true,
                        "content": [
                            [
                                "type": "text",
                                "text":
                                    "Meeting access is unavailable. Check the library and the assistant’s access in Reecho.",
                            ]
                        ],
                    ]
                }
            default: return failure(id, -32601, "Method not found")
            }
        }
        return ["jsonrpc": "2.0", "id": id, "result": result]
    }

    private func call(_ name: String, _ args: Object, _ store: MemoStore) throws -> Object {
        let offset = args["offset"] as? Int ?? 0
        let payload: Object
        if name == "search_meetings" {
            let query = args["query"] as? String ?? ""
            let matches = try store.publishedMeetings().filter {
                query.isEmpty || $0.displayTitle.localizedCaseInsensitiveContains(query)
            }
            let batch = matches.dropFirst(min(offset, matches.count)).prefix(25)
            let rows: [Object] = batch.map {
                ["id": $0.id.uuidString, "title": $0.displayTitle, "date": $0.createdAt.ISO8601Format()]
            }
            var page: Object = ["meetings": rows]
            if offset < matches.count - rows.count { page["nextOffset"] = offset + rows.count }
            payload = page
        } else {
            guard let id = (args["id"] as? String).flatMap(UUID.init(uuidString:)) else { throw MemoError.invalidMemo }
            var text = try store.meetingTranscript(id)
            let turns = try store.speakerTurns(id) ?? []
            if let original = text, !turns.isEmpty, let passages = try store.passages(id),
                passages.map(\.text).joined(separator: " ") == original
            {
                text = zip(passages, MeetingTurn.passageNames(for: passages, turns: turns)).map { passage, label in
                    label.map { "\($0) (estimate): " + passage.text } ?? passage.text
                }.joined(separator: "\n")
            }
            guard let text else {
                return ["isError": true, "content": [["type": "text", "text": "Transcription is not ready."]]]
            }
            let start = text.index(text.startIndex, offsetBy: offset, limitedBy: text.endIndex) ?? text.endIndex
            let slice = text[start...].prefix(12_000)
            var page: Object = ["id": id.uuidString, "text": String(slice)]
            if offset == 0 {
                let names = MeetingTurn.speakerNames(in: turns)
                page["speakers"] = names.sorted { $0.key < $1.key }.map {
                    ["number": $0.key, "name": $0.value] as Object
                }
            }
            if slice.endIndex != text.endIndex { page["nextOffset"] = offset + slice.count }
            payload = page
        }
        let bytes = try JSONSerialization.data(withJSONObject: payload)
        return ["content": [["type": "text", "text": String(decoding: bytes, as: UTF8.self)]]]
    }

    private static func validArguments(_ args: Object, for name: String) -> Bool {
        if let value = args["offset"] {
            guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
                let offset = value as? Int, offset >= 0
            else { return false }
        }
        if name == "search_meetings" {
            return args.keys.allSatisfy { ["query", "offset"].contains($0) }
                && (args["query"] == nil || args["query"] is String)
        }
        return args.keys.allSatisfy { ["id", "offset"].contains($0) }
            && (args["id"] as? String).flatMap(UUID.init(uuidString:)) != nil
    }

    private static var tools: [Object] {
        let offset: Object = ["type": "integer", "minimum": 0]
        return [
            tool(
                "search_meetings", "List saved meetings by title, newest first.",
                ["query": ["type": "string"], "offset": offset], []),
            tool(
                "get_meeting_transcript",
                "Read a shared transcript with speaker names from this meeting. The first page lists named speakers. Pass nextOffset to continue.",
                ["id": ["type": "string"], "offset": offset], ["id"]),
        ]
    }

    private static func tool(_ name: String, _ description: String, _ properties: Object, _ required: [String])
        -> Object
    {
        [
            "name": name, "description": description, "annotations": ["readOnlyHint": true],
            "inputSchema": [
                "type": "object", "properties": properties, "required": required, "additionalProperties": false,
            ],
        ]
    }
    private func failure(_ id: Any, _ code: Int, _ message: String) -> Object {
        ["jsonrpc": "2.0", "id": id, "error": ["code": code, "message": message]]
    }
}
