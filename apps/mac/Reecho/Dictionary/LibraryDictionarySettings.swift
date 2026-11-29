// Opts this Mac's dictionary into the chosen library, separately from recorded memos.
import SwiftUI

struct LibraryDictionarySettings: View {
    let dictionary: DictionaryWiring

    var body: some View {
        if let sync = dictionary.librarySync {
            Section {
                Toggle(
                    "Sync dictionary with this library",
                    isOn: Binding(
                        get: { sync.enabled }, set: { if $0 { sync.enable() } else { sync.disable() } }
                    )
                )
                .disabled(!sync.enabled && !sync.canEnable)
                if sync.enabled {
                    LabeledContent("Dictionary sync") {
                        if sync.working {
                            ProgressView().controlSize(.small)
                        } else {
                            Button("Sync Now") { sync.syncNow() }.disabled(!sync.canEnable)
                        }
                    }
                }
                if let detail = sync.detail { Text(detail).font(.callout).foregroundStyle(.secondary) }
            } footer: {
                Text(
                    "Choose iCloud Drive or another synced folder to share your dictionary. Enabling sync for the first time copies your words into that library. Turning it off restores this Mac’s original dictionary."
                )
            }
        }
    }
}
