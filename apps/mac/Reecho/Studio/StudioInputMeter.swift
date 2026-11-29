// Studio samples the recording level without dispatching audio buffers to the UI.

import ReechoCore
import os

final class StudioInputMeter: Sendable {
    private let level = OSAllocatedUnfairLock(initialState: LevelMeter())

    var value: Float { level.withLock { $0.value } }

    func consume(_ samples: [Float]) {
        guard !samples.isEmpty else { return }
        let block = AudioLevel(samples: samples)
        _ = level.withLock { $0.update(with: block) }
    }

    func reset() { level.withLock { $0.reset() } }
}
