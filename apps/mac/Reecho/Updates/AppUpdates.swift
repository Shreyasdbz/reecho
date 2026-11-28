// Connects Sparkle to Reecho's settings, menu, and active dictation.

import Foundation
import Observation
import ReechoCore
import Sparkle

@MainActor
@Observable
final class AppUpdates: NSObject, SPUUpdaterDelegate {
    enum Schedule: String, CaseIterable {
        case manual = "Manually"
        case daily = "Daily"
        case weekly = "Weekly"

        var interval: TimeInterval {
            self == .weekly ? 7 * 86_400 : 86_400
        }
    }

    private(set) var canCheck = false
    private(set) var schedule = Schedule.manual
    private(set) var installsAutomatically = false

    @ObservationIgnored private weak var model: AppModel?
    @ObservationIgnored private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: false, updaterDelegate: self, userDriverDelegate: nil)
    @ObservationIgnored private var observations: [NSKeyValueObservation] = []
    @ObservationIgnored private var pendingRelaunch: (() -> Void)?

    private var isBusy: Bool {
        guard let model else { return false }
        return model.isOnboardingOpen || !model.controller.state.isResting
    }

    func start(model: AppModel) {
        self.model = model
        let updater = controller.updater
        observations = [
            updater.observe(\.canCheckForUpdates) { [weak self] _, _ in self?.refreshOnMainActor() },
            updater.observe(\.automaticallyChecksForUpdates) { [weak self] _, _ in self?.refreshOnMainActor() },
            updater.observe(\.updateCheckInterval) { [weak self] _, _ in self?.refreshOnMainActor() },
            updater.observe(\.automaticallyDownloadsUpdates) { [weak self] _, _ in self?.refreshOnMainActor() },
        ]
        controller.startUpdater()
        refresh()
    }

    func checkNow() {
        guard canCheck, !isBusy else { return }
        controller.checkForUpdates(nil)
    }

    func setSchedule(_ schedule: Schedule) {
        let updater = controller.updater
        if schedule == .manual {
            updater.automaticallyChecksForUpdates = false
            updater.automaticallyDownloadsUpdates = false
        } else {
            updater.updateCheckInterval = schedule.interval
            updater.automaticallyChecksForUpdates = true
        }
        refresh()
    }

    func setAutomaticInstallation(_ enabled: Bool) {
        guard schedule != .manual else { return }
        controller.updater.automaticallyDownloadsUpdates = enabled
        refresh()
    }

    private nonisolated func refreshOnMainActor() {
        Task { @MainActor [weak self] in self?.refresh() }
    }

    private func refresh() {
        let updater = controller.updater
        canCheck = updater.canCheckForUpdates
        schedule =
            updater.automaticallyChecksForUpdates
            ? (updater.updateCheckInterval >= Schedule.weekly.interval ? .weekly : .daily)
            : .manual
        installsAutomatically = schedule != .manual && updater.automaticallyDownloadsUpdates
    }

    func updater(_ updater: SPUUpdater, mayPerform updateCheck: SPUUpdateCheck) throws {
        if isBusy {
            throw NSError(
                domain: "app.reecho.mac.updates", code: 1,
                userInfo: [
                    NSLocalizedDescriptionKey: "Finish setup or the current dictation before checking for updates."
                ])
        }
    }

    func updater(
        _ updater: SPUUpdater, shouldPostponeRelaunchForUpdate item: SUAppcastItem,
        untilInvokingBlock installHandler: @escaping () -> Void
    ) -> Bool {
        guard isBusy else { return false }
        pendingRelaunch = installHandler
        return true
    }

    func resumeWhenReady() {
        guard !isBusy, let relaunch = pendingRelaunch else { return }
        pendingRelaunch = nil
        relaunch()
    }
}
