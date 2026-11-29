// Build an isolated synthetic library and two client grants for the stdio integration test.
import CryptoKit
import Foundation

let root = URL(filePath: CommandLine.arguments[1])
let library = root.appending(path: "Library")
let libraryID = UUID()
let files = FileManager.default
try files.createDirectory(at: library, withIntermediateDirectories: true)
try JSONEncoder().encode(libraryID).write(to: library.appending(path: "Reecho Library.json"))
struct Grant: Codable {
    let libraryID: UUID
    let bookmark: Data
    let digest: Data
}
let grants = root.appending(path: "Assistant Access")
try files.createDirectory(at: grants, withIntermediateDirectories: true)
for name in ["Claude Desktop", "ChatGPT Desktop"] {
    let grant = Grant(
        libraryID: libraryID, bookmark: try library.bookmarkData(),
        digest: Data(SHA256.hash(data: Data(("test-only-" + name).utf8))))
    try JSONEncoder().encode(grant).write(to: grants.appending(path: name + ".json"))
}

for (index, kind) in ["recorded", "detected", ""].enumerated() {
    let id = String(format: "00000000-0000-4000-8000-%012d", index + 1)
    let folder = library.appending(path: "Memos/" + id)
    try files.createDirectory(at: folder, withIntermediateDirectories: true)
    var manifest: [String: Any] = ["id": id, "createdAt": 0, "customTitle": "Fixture \(index)"]
    if !kind.isEmpty { manifest["meetingOrigin"] = kind }
    try JSONSerialization.data(withJSONObject: manifest).write(to: folder.appending(path: "memo.json"))
    try Data(String(repeating: "Meeting text. ", count: 1000).utf8).write(to: folder.appending(path: "transcript.txt"))
    let words = String(repeating: "Meeting text. ", count: 1000)
    let turns: [[String: Any]] = [
        ["speaker": 1, "start": 0, "end": 2, "name": "Ari"],
        ["speaker": 2, "start": 2, "end": 4],
    ]
    let passages: [[String: Any]] = [
        ["start": 0, "end": 2, "text": "Meeting text."],
        ["start": 2, "end": 4, "text": String(words.dropFirst(14))],
    ]
    try JSONSerialization.data(withJSONObject: turns).write(to: folder.appending(path: "speaker-turns.json"))
    try JSONSerialization.data(withJSONObject: passages).write(to: folder.appending(path: "passages.json"))
    try Data("PRIVATE NOTES".utf8).write(to: folder.appending(path: "notes.txt"))
}
