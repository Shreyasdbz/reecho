// Read the default Core Audio input independently of the app selected for playback capture.
import AudioToolbox
import Foundation
import ReechoCore

final class CallMicrophone {
    private var input: AudioQueueRef?

    func start(
        on queue: DispatchQueue, receive: @escaping @Sendable ([Float], Double) -> Void,
        onError: @escaping @Sendable () -> Void
    ) throws {
        let rate = Double(MeetingAudioTimeline.rate)
        var format = AudioStreamBasicDescription(
            mSampleRate: rate, mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked,
            mBytesPerPacket: 2, mFramesPerPacket: 1, mBytesPerFrame: 2, mChannelsPerFrame: 1,
            mBitsPerChannel: 16, mReserved: 0)
        var audioQueue: AudioQueueRef?
        let status = AudioQueueNewInputWithDispatchQueue(&audioQueue, &format, 0, queue) {
            input, buffer, timestamp, _, _ in
            let count = Int(buffer.pointee.mAudioDataByteSize) / MemoryLayout<Int16>.size
            let samples = UnsafeBufferPointer(
                start: buffer.pointee.mAudioData.assumingMemoryBound(to: Int16.self), count: count)
            receive(samples.map { Float($0) / 32768 }, timestamp.pointee.mSampleTime / rate)
            if AudioQueueEnqueueBuffer(input, buffer, 0, nil) != noErr { onError() }
        }
        guard status == noErr, let audioQueue else { throw MemoError.cannotRecord }
        input = audioQueue
        do {
            for _ in 0..<3 {
                var buffer: AudioQueueBufferRef?
                guard AudioQueueAllocateBuffer(audioQueue, 1024, &buffer) == noErr, let buffer,
                    AudioQueueEnqueueBuffer(audioQueue, buffer, 0, nil) == noErr
                else { throw MemoError.cannotRecord }
            }
            guard AudioQueueStart(audioQueue, nil) == noErr else { throw MemoError.cannotRecord }
        } catch {
            stop()
            throw error
        }
    }

    func stop() {
        guard let input else { return }
        self.input = nil
        AudioQueueDispose(input, true)
    }
}
