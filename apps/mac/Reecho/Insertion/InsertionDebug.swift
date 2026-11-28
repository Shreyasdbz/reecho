// InsertionDebug.swift
// Debug builds only: inserts fixed sample text through a real dictation
// session, so insertion can be exercised on a machine without a microphone and
// the insertion matrix (testing/insertion-matrix) can be run. Triggered from
// the menu or by a local distributed notification; nothing leaves the machine.
// The notification can also hold an insertion open (to kill the app in the
// middle of one) and trigger paste-last.

#if DEBUG
    import Foundation
    import ReechoCore

    enum InsertionSample: String, CaseIterable {
        case plain
        case unicode
        case multiline

        var title: String {
            switch self {
            case .plain: "Plain sentence"
            case .unicode: "Accents, CJK and emoji"
            case .multiline: "Several lines"
            }
        }

        var text: String {
            switch self {
            case .plain: "The quick brown fox jumps over the lazy dog."
            case .unicode: "Zoë's naïve café in Kraków serves crème brûlée, 東京 ramen and Ελληνικά 👩🏽‍💻🎉."
            case .multiline: "First line\nSecond line with ünïcödé 🎉\n\nFourth line, after an empty one"
            }
        }
    }

    /// Restricts the chain to one strategy, or waits before the chain runs, or both.
    private struct DebugInserter: DictationTextInserting {
        let chain: InsertionChain
        let strategy: InsertionStrategyKind?
        /// Time spent in the inserting state before any text is written.
        let hold: Duration

        func insert(_ text: String) async -> InsertionOutcome {
            try? await Task.sleep(for: hold)
            guard let strategy else { return await chain.insert(text) }
            return await chain.insert(text, forcing: strategy)
        }
    }

    @MainActor
    final class InsertionDebug {
        /// `userInfo`: "sample" (an `InsertionSample`), optional "strategy" (an `InsertionStrategyKind`),
        /// optional "delay" in seconds before the session starts, optional "hold" in seconds during
        /// which the session stays in the inserting state before the text is written, and optional
        /// "action": "pasteLast" to run paste-last instead of inserting a sample.
        static let notification = Notification.Name("app.reecho.mac.debug.insert")

        private let controller: DictationController
        private let chain: InsertionChain
        private let history: TranscriptHistory
        private var observer: (any NSObjectProtocol)?

        init(controller: DictationController, chain: InsertionChain, history: TranscriptHistory) {
            self.controller = controller
            self.chain = chain
            self.history = history
            observer = DistributedNotificationCenter.default().addObserver(
                forName: Self.notification,
                object: nil,
                queue: .main
            ) { [weak self] notification in
                let info = notification.userInfo ?? [:]
                let sample = (info["sample"] as? String).flatMap(InsertionSample.init) ?? .plain
                let strategy = (info["strategy"] as? String).flatMap(InsertionStrategyKind.init)
                // The notification comes from another process: a time that is not a small number is ignored.
                func seconds(_ key: String) -> Duration {
                    let requested = (info[key] as? String).flatMap(Double.init) ?? 0
                    return .seconds(requested.isFinite ? min(max(requested, 0), 60) : 0)
                }
                let delay = seconds("delay")
                let hold = seconds("hold")
                let pasteLast = info["action"] as? String == "pasteLast"
                Task { @MainActor in
                    if pasteLast {
                        self?.pasteLast(after: delay)
                    } else {
                        self?.insert(sample, strategy: strategy, after: delay, hold: hold)
                    }
                }
            }
        }

        /// Inserts a sample into whatever has focus once `delay` has passed.
        /// - Parameter strategy: `nil` runs the app's own chain.
        func insert(
            _ sample: InsertionSample, strategy: InsertionStrategyKind? = nil, after delay: Duration,
            hold: Duration = .zero
        ) {
            Task {
                try? await Task.sleep(for: delay)
                let inserter: DebugInserter? =
                    strategy == nil && hold == .zero ? nil : DebugInserter(chain: chain, strategy: strategy, hold: hold)
                await controller.dictate(transcript: sample.text, using: inserter)
            }
        }

        /// Runs paste-last once `delay` has passed, as the menu item and the hotkey do.
        func pasteLast(after delay: Duration) {
            Task {
                try? await Task.sleep(for: delay)
                await history.pasteLast(through: controller)
            }
        }
    }
#endif
