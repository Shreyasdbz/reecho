// Read-only MCP over stdio. This entry point never initializes the menu bar, calendar, or microphone.
import Foundation
import ReechoCore

@main
enum ReechoEntry {
    @MainActor static func main() {
        if CommandLine.arguments.dropFirst().elementsEqual(["--meetings-mcp"]) {
            MeetingMCP().serve()
        } else {
            ReechoApp.main()
        }
    }
}
