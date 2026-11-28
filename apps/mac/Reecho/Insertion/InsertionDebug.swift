// InsertionDebug.swift
// Debug builds only: inserts fixed sample text through a real dictation
// session, so insertion can be exercised on a machine without a microphone and
// the insertion matrix (testing/insertion-matrix) can be run. Triggered from
// the menu or by a local distributed notification; nothing leaves the machine.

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

    /// Restricts the chain to one strategy.
    private struct ForcedInserter: DictationTextInserting {
        let chain: InsertionChain
        let strategy: InsertionStrategyKind

        func insert(_ text: String) async -> InsertionOutcome {
            await chain.insert(text, forcing: strategy)
        }
    }

    @MainActor
    final class InsertionDebug {
        /// `userInfo`: "sample" (an `InsertionSample`), optional "strategy" (an `InsertionStrategyKind`),
        /// optional "delay" in seconds.
        static let notification = Notification.Name("app.reecho.mac.debug.insert")

        private let controller: DictationController
        private let chain: InsertionChain
        private var observer: (any NSObjectProtocol)?

        init(controller: DictationController, chain: InsertionChain) {
            self.controller = controller
            self.chain = chain
            observer = DistributedNotificationCenter.default().addObserver(
                forName: Self.notification,
                object: nil,
                queue: .main
            ) { [weak self] notification in
                let info = notification.userInfo ?? [:]
                let sample = (info["sample"] as? String).flatMap(InsertionSample.init) ?? .plain
                let strategy = (info["strategy"] as? String).flatMap(InsertionStrategyKind.init)
                // The notification comes from another process: a delay that is not a small number is ignored.
                let requested = (info["delay"] as? String).flatMap(Double.init) ?? 0
                let delay = requested.isFinite ? min(max(requested, 0), 60) : 0
                Task { @MainActor in self?.insert(sample, strategy: strategy, after: .seconds(delay)) }
            }
        }

        /// Inserts a sample into whatever has focus once `delay` has passed.
        /// - Parameter strategy: `nil` runs the app's own chain.
        func insert(_ sample: InsertionSample, strategy: InsertionStrategyKind? = nil, after delay: Duration) {
            Task {
                try? await Task.sleep(for: delay)
                let inserter = strategy.map { ForcedInserter(chain: chain, strategy: $0) }
                await controller.dictate(transcript: sample.text, using: inserter)
            }
        }
    }
#endif
