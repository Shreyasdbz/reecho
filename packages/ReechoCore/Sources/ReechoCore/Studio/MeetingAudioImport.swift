// Stream a user-selected call recording through Core Audio's converter into a private 16 kHz mono draft.
#if os(macOS)
    import AudioToolbox
    import Foundation

    public enum MeetingAudioImport {
        public static func copy(from input: URL, to output: URL) throws {
            var sourceRef: ExtAudioFileRef?
            guard ExtAudioFileOpenURL(input as CFURL, &sourceRef) == noErr, let source = sourceRef else {
                throw MemoError.invalidAudio
            }
            defer { ExtAudioFileDispose(source) }
            var format = AudioStreamBasicDescription(
                mSampleRate: 16_000, mFormatID: kAudioFormatLinearPCM,
                mFormatFlags: kLinearPCMFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked,
                mBytesPerPacket: 2, mFramesPerPacket: 1, mBytesPerFrame: 2, mChannelsPerFrame: 1, mBitsPerChannel: 16,
                mReserved: 0)
            guard
                ExtAudioFileSetProperty(
                    source, kExtAudioFileProperty_ClientDataFormat,
                    UInt32(MemoryLayout.size(ofValue: format)), &format) == noErr
            else { throw MemoError.invalidAudio }
            var destinationRef: ExtAudioFileRef?
            guard
                ExtAudioFileCreateWithURL(output as CFURL, kAudioFileCAFType, &format, nil, 0, &destinationRef)
                    == noErr,
                let destination = destinationRef
            else { throw MemoError.cannotRecord }
            var closed = false
            defer { if !closed { ExtAudioFileDispose(destination) } }
            var samples = [Int16](repeating: 0, count: 16_384)
            var wroteAudio = false
            try samples.withUnsafeMutableBytes { bytes in
                while true {
                    try Task.checkCancellation()
                    var frames = UInt32(bytes.count / 2)
                    var buffers = AudioBufferList(
                        mNumberBuffers: 1,
                        mBuffers: AudioBuffer(
                            mNumberChannels: 1,
                            mDataByteSize: UInt32(bytes.count), mData: bytes.baseAddress))
                    guard ExtAudioFileRead(source, &frames, &buffers) == noErr else { throw MemoError.invalidAudio }
                    if frames == 0 { break }
                    guard ExtAudioFileWrite(destination, frames, &buffers) == noErr else {
                        throw MemoError.cannotRecord
                    }
                    wroteAudio = true
                }
            }
            let status = ExtAudioFileDispose(destination)
            closed = true
            guard status == noErr, wroteAudio else { throw MemoError.invalidAudio }
        }
    }
#endif
