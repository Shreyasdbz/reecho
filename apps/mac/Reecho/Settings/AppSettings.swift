// AppSettings.swift
// The app's settings, kept in user defaults. Which settings exist, their
// defaults and their stored forms are defined and tested in ReechoCore
// (`ReechoSettings`); this file gives that codec user defaults to write to
// and passes changes on to the parts of the app that act on them.

import AppKit
import Carbon
import Combine
import Observation
import ReechoCore
import ServiceManagement

/// User defaults as the settings codec's storage.
struct UserDefaultsStorage: SettingsStorage {
    let defaults: UserDefaults

    func string(forKey key: String) -> String? { defaults.string(forKey: key) }
    func bool(forKey key: String) -> Bool? { defaults.object(forKey: key) as? Bool }
    func set(_ value: String?, forKey key: String) { defaults.set(value, forKey: key) }
    func set(_ value: Bool, forKey key: String) { defaults.set(value, forKey: key) }
}

@MainActor
@Observable
final class AppSettings {
    /// Every stored setting. Changing one writes it and tells whoever acts on it.
    var values: ReechoSettings {
        didSet {
            guard values != oldValue else { return }
            var storage = UserDefaultsStorage(defaults: defaults)
            values.write(to: &storage)
            if values.hotkeyConfiguration != oldValue.hotkeyConfiguration {
                onHotkeyChange?(values.hotkeyConfiguration)
            }
            if values.appearance != oldValue.appearance { applyAppearance() }
            if oldValue.automaticSummaries && !values.automaticSummaries { onAutomaticSummariesDisabled?() }
        }
    }

    /// Whether macOS starts Reecho at login. The system owns this; it is read back after every change.
    private(set) var launchesAtLogin: Bool
    /// Why the last change to launch at login did not take, when it did not.
    private(set) var launchAtLoginError: String?

    /// Passes a new key choice, mode or paste-last shortcut to the hotkey listener.
    @ObservationIgnored var onHotkeyChange: ((HotkeyConfiguration) -> Void)?
    @ObservationIgnored var onAutomaticSummariesDisabled: (() -> Void)?
    @ObservationIgnored private let defaults: UserDefaults

    /// Printable keycaps on the user's current keyboard, shared by all shortcut labels.
    private(set) var keyLabels = KeyboardLayout.keyLabels()
    private(set) var commandKeyLabels = KeyboardLayout.keyLabels(holdingCommand: true)
    @ObservationIgnored private var inputSourceObservation: AnyCancellable?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        values = ReechoSettings(storage: UserDefaultsStorage(defaults: defaults))
        launchesAtLogin = SMAppService.mainApp.status == .enabled
        let changed = Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String)
        inputSourceObservation = DistributedNotificationCenter.default().publisher(for: changed).sink { [weak self] _ in
            Task { @MainActor in
                self?.keyLabels = KeyboardLayout.keyLabels()
                self?.commandKeyLabels = KeyboardLayout.keyLabels(holdingCommand: true)
            }
        }
    }

    var hotkeyMode: HotkeyMode {
        get { values.hotkeyMode }
        set { values.hotkeyMode = newValue }
    }

    var soundsEnabled: Bool { values.soundsEnabled }

    var doublePressLocks: Bool {
        get { values.doublePressLocks }
        set { values.doublePressLocks = newValue }
    }

    var pillVisibility: PillVisibility {
        get { values.pillVisibility }
        set { values.pillVisibility = newValue }
    }

    /// Where setup stopped and whether it was finished.
    var onboarding: OnboardingProgress {
        get { values.onboarding }
        set { values.onboarding = newValue }
    }

    /// The hotkey configuration with the chosen keys and mode.
    var hotkeyConfiguration: HotkeyConfiguration { values.hotkeyConfiguration }

    var dictationKeyLabel: String { hotkeyConfiguration.triggerNames(keyLabels: keyLabels) }

    /// Makes every window light, dark or follow the system.
    func applyAppearance() {
        NSApplication.shared.appearance = values.appearance.appearance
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
