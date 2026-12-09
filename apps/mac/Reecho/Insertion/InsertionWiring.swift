// InsertionWiring.swift
// Builds the insertion chain from the system bridges and connects it to the
// dictation controller. Wiring only; the logic is in ReechoCore/Insertion.

import AppKit
import ReechoCore
import os

@MainActor
final class InsertionWiring {
    let chain: InsertionChain
    let processingAccessibility = AccessibilityBridge()
    #if DEBUG
        private(set) var debug: InsertionDebug?
    #endif

    private let log = Logger(subsystem: "app.reecho.mac", category: "insertion")

    init(settings: AppSettings) {
        let accessibility = AccessibilityBridge()
        chain = InsertionChain(
            inspector: accessibility,
            strategies: [
                AccessibilityStrategy(writer: accessibility),
                PasteboardStrategy(driver: PasteboardBridge()),
                KeyEventStrategy(poster: KeyEventPoster()),
            ],
            streamingEnabled: { @MainActor in settings.values.streamDictation }
        )
    }

    func connect(to controller: DictationController, history: TranscriptHistory) {
        let log = self.log
        controller.onInsertion = { outcome in
            // The description never contains the transcript.
            log.info("\(outcome.logDescription, privacy: .public)")
        }
        #if DEBUG
            debug = InsertionDebug(controller: controller, chain: chain, history: history)
        #endif
    }
}
