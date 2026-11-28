// AppModel.swift
// Wires the hotkey listener to the dictation controller and tracks the
// hotkey permission. Wiring only; the logic is in ReechoCore.

import ApplicationServices
import Observation
import ReechoCore
import SwiftUI
import os

@MainActor
@Observable
final class AppModel {
    let controller: DictationController
    /// Text insertion and the debug sample items.
    let insertion: InsertionWiring
    /// The transcript history and its settings.
    let history: HistoryWiring

    /// Whether the system lets the app see global key events. Rechecked
    /// continuously, because the user or an OS update can revoke it.
    private(set) var hotkeyPermission = HotkeyPermissionState.missing

    @ObservationIgnored private let listener: HotkeyListener
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []
    @ObservationIgnored private let log = Logger(subsystem: "app.reecho.mac", category: "session")

    /// - Parameter engine: Transcribes each recording, inside `Pipeline.dictation(engine:)`.
    init(engine: any SpeechEngine) {
        let wiring = InsertionWiring()
        let history = HistoryWiring()
        let capture = RecorderCapture(source: MicrophoneRecorder())
        // The default graph has no duplicate stage, so building it does not fail.
        let transcriber: any DictationTranscribing =
            (try? PipelineTranscriber(engine: engine, language: { DictationLanguage.current }))
            ?? UnavailableTranscriber()
        let controller = DictationController(
            capture: capture,
            transcriber: transcriber,
            inserter: wiring.chain,
            history: history.history
        )
        capture.onRecording = { recording in Task { await controller.process(recording: recording) } }
        wiring.connect(to: controller, history: history.history)
        self.insertion = wiring
        self.history = history
        let (events, continuation) = AsyncStream.makeStream(of: [DictationEvent].self)
        let (pastes, pasteContinuation) = AsyncStream.makeStream(of: Void.self)
        let listener = HotkeyListener(
            configuration: HotkeyConfiguration(),
            onEvents: { continuation.yield($0) },
            onPasteLast: { pasteContinuation.yield() }
        )
        self.controller = controller
        self.listener = listener

        let log = self.log
        controller.onTransition = { transition in
            listener.sessionStateChanged(transition.to)
            log.info(
                """
                \(String(describing: transition.from), privacy: .public) \
                --\(String(describing: transition.event), privacy: .public)--> \
                \(String(describing: transition.to), privacy: .public)
                """
            )
        }
        // Ask for the microphone before the first hotkey press, which cannot wait for a prompt.
        tasks.append(Task { _ = await MicrophoneRecorder.requestPermission() })
        tasks.append(
            Task {
                for await batch in events {
                    for event in batch { controller.handle(event) }
                }
            }
        )
        tasks.append(
            Task {
                for await _ in pastes { await history.history.pasteLast(through: controller) }
            }
        )
        tasks.append(
            Task { [weak self] in
                while !Task.isCancelled {
                    self?.refreshHotkeyPermission()
                    try? await Task.sleep(for: .seconds(2))
                }
            }
        )
    }

    /// Inserts the most recent transcript again into whatever has focus.
    /// - Parameter delay: Time for the menu to close and focus to return to the app underneath.
    func pasteLast(after delay: Duration = .milliseconds(300)) {
        Task {
            try? await Task.sleep(for: delay)
            await history.history.pasteLast(through: controller)
        }
    }

    /// Asks the system for the permissions the hotkey needs and opens the settings pane.
    func requestHotkeyPermission() {
        CGRequestListenEventAccess()
        let prompt = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        AXIsProcessTrustedWithOptions(prompt)
        refreshHotkeyPermission()
    }

    /// Starts or restarts the listener when the granted access changes.
    private func refreshHotkeyPermission() {
        let available: HotkeyPermissionState =
            AXIsProcessTrusted() ? .granted : CGPreflightListenEventAccess() ? .listenOnly : .missing
        guard available != hotkeyPermission else { return }
        let actual = available == .missing ? .missing : listener.start()
        if actual == .missing {
            listener.stop()
            // Without the listener the release would never arrive; do not leave a recording running.
            controller.handle(.cancelRequested)
        }
        if actual != hotkeyPermission {
            log.info("hotkey permission: \(String(describing: actual), privacy: .public)")
        }
        hotkeyPermission = actual
    }
}
