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
    /// Text insertion and what it keeps (the last transcript, the debug sample items).
    let insertion: InsertionWiring

    /// Whether the system lets the app see global key events. Rechecked
    /// continuously, because the user or an OS update can revoke it.
    private(set) var hotkeyPermission = HotkeyPermissionState.missing

    @ObservationIgnored private let listener: HotkeyListener
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []
    @ObservationIgnored private let log = Logger(subsystem: "app.reecho.mac", category: "session")

    /// - Parameter engine: Transcribes each recording, inside `Pipeline.dictation(engine:)`.
    init(engine: any SpeechEngine) {
        let wiring = InsertionWiring()
        let capture = RecorderCapture(source: MicrophoneRecorder())
        // The default graph has no duplicate stage, so building it does not fail.
        let transcriber: any DictationTranscribing =
            (try? PipelineTranscriber(engine: engine)) ?? UnavailableTranscriber()
        let controller = DictationController(
            capture: capture,
            transcriber: transcriber,
            inserter: wiring.chain,
            history: wiring.lastTranscript
        )
        capture.onRecording = { recording in Task { await controller.process(recording: recording) } }
        wiring.connect(to: controller)
        self.insertion = wiring
        let (events, continuation) = AsyncStream.makeStream(of: [DictationEvent].self)
        let listener = HotkeyListener(configuration: HotkeyConfiguration()) { continuation.yield($0) }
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
            Task { [weak self] in
                while !Task.isCancelled {
                    self?.refreshHotkeyPermission()
                    try? await Task.sleep(for: .seconds(2))
                }
            }
        )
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
