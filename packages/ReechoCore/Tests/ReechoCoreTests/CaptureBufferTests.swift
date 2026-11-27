import Testing

@testable import ReechoCore

@Suite struct CaptureBufferTests {
    @Test func collectsBlocksInOrderAndReportsLevels() {
        let buffer = CaptureBuffer(sampleRate: 4)
        let level = buffer.append([0.5, -0.5])
        buffer.append([0.25, 0.25])
        #expect(level == AudioLevel(rms: 0.5, peak: 0.5))
        #expect(buffer.duration == 1)
        #expect(buffer.payload() == PipelinePayload(samples: [0.5, -0.5, 0.25, 0.25], sampleRate: 4))
    }

    @Test func dropsSamplesBeyondTheMaximumDuration() {
        let buffer = CaptureBuffer(sampleRate: 10, maximumDuration: 0.3)
        buffer.append([1, 1])
        let level = buffer.append([0.5, 0.5])
        buffer.append([0.1])
        #expect(buffer.payload().samples == [1, 1, 0.5])
        #expect(level.peak == 0.5)
    }

    @Test func zeroSampleRateHasNoDuration() {
        let buffer = CaptureBuffer(sampleRate: 0)
        buffer.append([1])
        #expect(buffer.duration == 0)
        #expect(buffer.payload().samples.isEmpty)
    }

    @Test func appendsFromSeveralThreadsAreAllKept() async {
        let buffer = CaptureBuffer(sampleRate: 16_000)
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<8 {
                group.addTask { for _ in 0..<100 { buffer.append([0.1, 0.1, 0.1, 0.1]) } }
            }
        }
        #expect(buffer.payload().samples.count == 3_200)
    }
}
