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
                .settingAnchor(.syncDictionary)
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
                    sync.canEnable || sync.enabled
                        ? "Turning this on copies your words to the library. Turn it off to use this Mac’s original dictionary."
                        : "Choose iCloud Drive or a shared folder to sync your dictionary."
                )
            }
        }
    }
}
