// AppSettings.swift
// The settings that have no other home (hotkey mode, double-press lock, pill
// visibility, sounds, launch at login, setup progress), kept in user defaults. The values and their stored
// forms are defined in ReechoCore; this file reads and writes them.

import Observation
import ReechoCore
import ServiceManagement

@MainActor
@Observable
final class AppSettings {
    /// Push-to-talk or toggle. `onHotkeyChange` passes it to the hotkey listener.
    var hotkeyMode: HotkeyMode {
        didSet {
            defaults.set(hotkeyMode.storedValue, forKey: Key.hotkeyMode)
            onHotkeyChange?(hotkeyConfiguration)
        }
    }

    /// Whether a double press locks a push-to-talk recording.
    var doublePressLocks: Bool {
        didSet {
            defaults.set(doublePressLocks, forKey: Key.doublePressLocks)
            onHotkeyChange?(hotkeyConfiguration)
        }
    }

    /// Whether the pill is always there or only around a dictation.
    var pillVisibility: PillVisibility {
        didSet { defaults.set(pillVisibility.storedValue, forKey: Key.pillVisibility) }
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

    @ObservationIgnored var onHotkeyChange: ((HotkeyConfiguration) -> Void)?
    @ObservationIgnored private let defaults: UserDefaults

    private enum Key {
        static let hotkeyMode = "hotkeyMode"
        static let doublePressLocks = "doublePressLocks"
        static let pillVisibility = "pillVisibility"
        static let sounds = "soundsEnabled"
        static let onboarding = "onboarding"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        hotkeyMode = HotkeyMode(storedValue: defaults.string(forKey: Key.hotkeyMode))
        doublePressLocks = defaults.object(forKey: Key.doublePressLocks) as? Bool ?? true
        pillVisibility = PillVisibility(storedValue: defaults.string(forKey: Key.pillVisibility))
        soundsEnabled = defaults.object(forKey: Key.sounds) as? Bool ?? true
        onboarding = OnboardingProgress(storedValue: defaults.string(forKey: Key.onboarding))
        launchesAtLogin = SMAppService.mainApp.status == .enabled
    }

    /// The hotkey configuration with the chosen mode and double-press setting.
    var hotkeyConfiguration: HotkeyConfiguration {
        HotkeyConfiguration(mode: hotkeyMode, doublePressLocks: doublePressLocks)
    }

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
