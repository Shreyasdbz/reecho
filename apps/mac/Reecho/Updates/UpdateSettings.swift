// Shows update scheduling and manual checks in General settings.

import SwiftUI

struct UpdateSettings: View {
    let updates: AppUpdates
    let isBusy: Bool

    var body: some View {
        Section {
            Picker("Check for updates", selection: Binding(get: { updates.schedule }, set: updates.setSchedule)) {
                ForEach(AppUpdates.Schedule.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .settingAnchor(.checkForUpdates)
            Toggle(
                "Install updates automatically",
                isOn: Binding(get: { updates.installsAutomatically }, set: updates.setAutomaticInstallation)
            )
            .disabled(updates.schedule == .manual)
            .settingAnchor(.installUpdatesAutomatically)
            Button("Check Now…") { updates.checkNow() }
                .disabled(!updates.canCheck || isBusy)
                .settingAnchor(.checkNow)
        } header: {
            Text("Software Updates")
        } footer: {
            Text("Update checks connect to the Reecho website. Dictation stays on this Mac.")
        }
    }
}
