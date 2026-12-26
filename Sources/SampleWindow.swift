import AVFoundation
import MediaToolbox

// AVPlayer may decode ahead of the speakers. Retain a short stereo history so
// the display can take the FFT window ending at the current playback position.
// The audio thread never allocates a buffer or waits for the display.
final class SampleWindow {
    static let length = 2048
    private static let capacity = 131072
    private var left = [Float](repeating: 0, count: capacity)
    private var right = [Float](repeating: 0, count: capacity)
    private let lock = NSLock()
    private var cursor = 0
    private var count = 0
    private var rate = 0.0
    private var stereo = false
    private var endTime: Double?
    private var arrival: UInt64 = 0
    private var tapRate = 0.0
    let equalizer = StreamEqualizer()

    func clear() {
        lock.withLock {
            count = 0
            endTime = nil
        }
    }

    func push(
        _ buffers: UnsafeMutablePointer<AudioBufferList>, frames: Int, rate: Double,
        start: Double? = nil, discontinuity: Bool = false
    ) {
        let list = UnsafeMutableAudioBufferListPointer(buffers)
        guard rate.isFinite, rate > 0, frames > 0, let first = list.first,
            let l = first.mData?.assumingMemoryBound(to: Float.self)
        else { return }
        let stride = Int(first.mNumberChannels)
        let second = list.count > 1 && stride == 1 ? list[1] : first
        guard stride > 0, first.mDataByteSize >= frames * stride * MemoryLayout<Float>.stride,
            second.mNumberChannels == first.mNumberChannels,
            second.mDataByteSize >= frames * stride * MemoryLayout<Float>.stride,
            let base = second.mData?.assumingMemoryBound(to: Float.self), lock.try()
        else { return }
        defer { lock.unlock() }
        let r = stride > 1 ? l + 1 : base
        if discontinuity || self.rate != rate || stereo != (l != r) {
            count = 0
        } else if let start, let endTime, abs(start - endTime) > 0.002 {
            count = 0
        }
        self.rate = rate
        stereo = l != r
        for i in max(0, frames - Self.capacity)..<frames {
            left[cursor] = l[i * stride]
            if stereo { right[cursor] = r[i * stride] }
            cursor = (cursor + 1) & (Self.capacity - 1)
        }
        count = min(Self.capacity, count + frames)
        endTime = start.map { $0 + Double(frames) / rate }
        arrival = DispatchTime.now().uptimeNanoseconds
    }

    func read(at position: Double?, left l: inout [Float], right r: inout [Float])
        -> (rate: Double, stereo: Bool)?
    {
        lock.lock()
        defer { lock.unlock() }
        guard count > 0 else { return nil }
        var behind = 0
        if let position, let endTime {
            let delta = endTime - position
            guard delta >= -0.15, delta * rate < Double(count) else { return nil }
            behind = max(0, Int((delta * rate).rounded()))
        } else if DispatchTime.now().uptimeNanoseconds - arrival > 180_000_000 {
            return nil
        }
        let available = min(Self.length, count - behind)
        let start = (cursor - behind - available) & (Self.capacity - 1)
        func copy(_ samples: [Float], _ dest: inout [Float]) {
            let padding = Self.length - available
            for i in 0..<padding { dest[i] = 0 }
            for i in 0..<available { dest[padding + i] = samples[(start + i) & (Self.capacity - 1)] }
        }
        copy(left, &l)
        if stereo { copy(right, &r) }
        return (rate, stereo)
    }

    // The default mix also covers continuous radio feeds with no named asset track.
    func attach(to item: AVPlayerItem, track: AVAssetTrack? = nil) {
        var callbacks = MTAudioProcessingTapCallbacks(
            version: kMTAudioProcessingTapCallbacksVersion_0,
            clientInfo: Unmanaged.passUnretained(self).toOpaque(),
            init: { _, info, storage in
                if let info {
                    storage.pointee = Unmanaged<SampleWindow>.fromOpaque(info).retain().toOpaque()
                }
            },
            finalize: { tap in
                Unmanaged<SampleWindow>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).release()
            },
            prepare: { tap, _, format in
                let window = Unmanaged<SampleWindow>.fromOpaque(MTAudioProcessingTapGetStorage(tap))
                    .takeUnretainedValue()
                let audio = format.pointee
                let isFloat =
                    audio.mFormatID == kAudioFormatLinearPCM
                    && audio.mFormatFlags & kAudioFormatFlagIsFloat != 0 && audio.mBitsPerChannel == 32
                window.tapRate = isFloat ? audio.mSampleRate : 0
                window.equalizer.prepare(
                    rate: audio.mSampleRate, channels: isFloat ? Int(audio.mChannelsPerFrame) : 0)
            },
            unprepare: nil,
            process: { tap, frames, _, buffers, count, flags in
                var range = CMTimeRange.invalid
                guard MTAudioProcessingTapGetSourceAudio(tap, frames, buffers, flags, &range, count) == noErr
                else {
                    count.pointee = 0
                    return
                }
                let window = Unmanaged<SampleWindow>.fromOpaque(MTAudioProcessingTapGetStorage(tap))
                    .takeUnretainedValue()
                guard window.tapRate > 0 else { return }
                window.equalizer.process(buffers, frames: count.pointee)
                window.push(
                    buffers, frames: count.pointee, rate: window.tapRate,
                    start: range.start.isNumeric ? range.start.seconds : nil,
                    discontinuity: flags.pointee & kMTAudioProcessingTapFlag_StartOfStream != 0)
            })
        var tap: MTAudioProcessingTap?
        guard
            MTAudioProcessingTapCreate(nil, &callbacks, kMTAudioProcessingTapCreationFlag_PreEffects, &tap)
                == noErr, let tap
        else { return }
        let params = AVMutableAudioMixInputParameters(track: track)
        params.audioTapProcessor = tap
        let mix = AVMutableAudioMix()
        mix.inputParameters = [params]
        item.audioMix = mix
    }
}
