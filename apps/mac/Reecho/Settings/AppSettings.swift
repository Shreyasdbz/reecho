// AppSettings.swift
// The settings that have no other home (hotkey mode, sounds, launch at
// login, setup progress), kept in user defaults. The values and their stored
// forms are defined in ReechoCore; this file reads and writes them.

import Observation
import ReechoCore
import ServiceManagement

@MainActor
@Observable
final class AppSettings {
    /// Push-to-talk or toggle. `onHotkeyModeChange` passes it to the hotkey listener.
    var hotkeyMode: HotkeyMode {
        didSet {
            defaults.set(hotkeyMode.storedValue, forKey: Key.hotkeyMode)
            onHotkeyModeChange?(hotkeyMode)
        }
    }

    var soundsEnabled: Bool {
        didSet { defaults.set(soundsEnabled, forKey: Key.sounds) }
    }

    /// Where setup stopped and whether it was finished.
    var onboarding: OnboardingProgress {
        didSet { defaults.set(onboarding.storedValue, forKey: Key.onboarding) }
    }

    /// Whether macOS starts Reecho at login. The system owns this; it is read back after every change.
    private(set) var launchesAtLogin: Bool
    /// Why the last change to launch at login did not take, when it did not.
    private(set) var launchAtLoginError: String?

    @ObservationIgnored var onHotkeyModeChange: ((HotkeyMode) -> Void)?
    @ObservationIgnored private let defaults: UserDefaults

    private enum Key {
        static let hotkeyMode = "hotkeyMode"
        static let sounds = "soundsEnabled"
        static let onboarding = "onboarding"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        hotkeyMode = HotkeyMode(storedValue: defaults.string(forKey: Key.hotkeyMode))
        soundsEnabled = defaults.object(forKey: Key.sounds) as? Bool ?? true
        onboarding = OnboardingProgress(storedValue: defaults.string(forKey: Key.onboarding))
        launchesAtLogin = SMAppService.mainApp.status == .enabled
    }

    /// The hotkey configuration with the chosen mode.
    var hotkeyConfiguration: HotkeyConfiguration { HotkeyConfiguration(mode: hotkeyMode) }

    func setLaunchesAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLoginError = nil
        } catch {
            launchAtLoginError = error.localizedDescription
        }
        launchesAtLogin = SMAppService.mainApp.status == .enabled
    }
}
