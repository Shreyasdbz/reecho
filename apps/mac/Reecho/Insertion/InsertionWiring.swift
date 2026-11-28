// InsertionWiring.swift
// Builds the insertion chain from the system bridges and connects it to the
// dictation controller. Wiring only; the logic is in ReechoCore/Insertion.

import AppKit
import ReechoCore
import os

@MainActor
final class InsertionWiring {
    let chain: InsertionChain
    /// Stands in for the history store (issue #10): the most recent transcript, kept so a failed
    /// insertion never loses it.
    let lastTranscript = LastTranscriptStore()
    #if DEBUG
        private(set) var debug: InsertionDebug?
    #endif

    private let log = Logger(subsystem: "app.reecho.mac", category: "insertion")

    init() {
        let accessibility = AccessibilityBridge()
        chain = InsertionChain(
            inspector: accessibility,
            strategies: [
                AccessibilityStrategy(writer: accessibility),
                PasteboardStrategy(driver: PasteboardBridge()),
                KeyEventStrategy(poster: KeyEventPoster()),
            ]
        )
    }

    func connect(to controller: DictationController) {
        let log = self.log
        controller.onInsertion = { outcome in
            // The description never contains the transcript.
            log.info("\(outcome.logDescription, privacy: .public)")
        }
        #if DEBUG
            debug = InsertionDebug(controller: controller, chain: chain)
        #endif
    }

    /// Puts the last transcript on the pasteboard, for pasting by hand after a failed insertion.
    func copyLastTranscript() {
        guard let transcript = lastTranscript.last else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(transcript, forType: .string)
    }
}
