// Settings for choosing and recovering the library used for voice memos.
import AppKit
import ReechoCore
import SwiftUI

struct StudioLibrarySettings: View {
    let location: StudioLibraryLocation
    let busy: Bool

    var body: some View {
        Section {
            LabeledContent("Save memos in") {
                Menu(location.opening ? "Opening…" : location.locationLabel) {
                    Button("On My Mac") { location.useLocal() }
                    Button("iCloud Drive…") { location.choose(.iCloud) }
                    Button("Choose Folder…") { location.choose(.custom) }
                }
                .disabled(busy || location.opening)
                .fixedSize()
                .accessibilityLabel("Memo library location")
                .accessibilityValue(location.locationLabel)
            }
            if let root = location.root {
                Button("Show Library in Finder") { NSWorkspace.shared.open(root) }
                    .help(root.path(percentEncoded: false))
            }
            if let failure = location.failure {
                Text(failure).foregroundStyle(.secondary).textSelection(.enabled)
                Button("Check Folder Again") { location.refresh() }.disabled(busy || location.opening)
            }
        } header: {
            Text("Studio Library")
        } footer: {
            Text(
                busy
                    ? "Finish recording or processing audio before switching libraries."
                    : "iCloud Drive syncs this library’s recordings and transcripts through your Apple Account. Switching folders opens a different library. Existing memos stay in their original folder."
            )
        }
    }
}
