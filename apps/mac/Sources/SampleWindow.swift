import AVFoundation
import MediaToolbox
import os

// Audio is rendered ahead of the speakers. Retain a short stereo history so the
// display can take the FFT window around the sound that is being heard now.
// The audio thread never allocates, and waits at most for one short copy.
final class SampleWindow {
    static let length = 2048
    private static let capacity = 131072
    private var left = [Float](repeating: 0, count: capacity)
    private var right = [Float](repeating: 0, count: capacity)
    private let lock = OSAllocatedUnfairLock()
    private var cursor = 0
    private var count = 0
    private var rate = 0.0
    private var stereo = false
    private var endTime: Double?
    private var arrival: UInt64 = 0
    private var heard: Double?
    private var tapRate = 0.0
    private var restore: Float = 1
    let equalizer = StreamEqualizer()

    // A tap on the whole mix hears the player's volume, so undo it to show the music itself.
    // Muting keeps an inaudible trace, because silence could not be restored.
    func setVolume(_ volume: Float, of player: AVPlayer) {
        let mixed = player.currentItem?.audioMix?.inputParameters.first?.trackID == kCMPersistentTrackID_Invalid
        player.volume = mixed ? max(volume, 0.0001) : volume
        lock.lock()
        defer { lock.unlock() }
        restore = mixed ? 1 / player.volume : 1
    }

    func clear() {
        lock.lock()
        defer { lock.unlock() }
        count = 0
        endTime = nil
    }

    func push(
        _ buffers: UnsafeMutablePointer<AudioBufferList>, frames: Int, rate: Double,
        start: Double? = nil, heard: Double? = nil, discontinuity: Bool = false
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
            let base = second.mData?.assumingMemoryBound(to: Float.self)
        else { return }
        lock.lock()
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
            left[cursor] = l[i * stride] * restore
            if stereo { right[cursor] = r[i * stride] * restore }
            cursor = (cursor + 1) & (Self.capacity - 1)
        }
        count = min(Self.capacity, count + frames)
        endTime = start.map { $0 + Double(frames) / rate }
        self.heard = heard.map { $0 + Double(frames) / rate }
        arrival = DispatchTime.now().uptimeNanoseconds
    }

    // Higher sample rates get longer windows, so every rate has the same resolution.
    func read(at position: Double?, windows: Int = 1, left l: inout [Float], right r: inout [Float])
        -> (rate: Double, stereo: Bool)?
    {
        lock.lock()
        defer { lock.unlock() }
        guard count > 0 else { return nil }
        let length = Self.length * windows * (rate > 128000 ? 4 : rate > 64000 ? 2 : 1)
        var ahead = 0
        if let position, let endTime {
            let delta = endTime - position
            guard delta >= -0.15, delta * rate < Double(count) else { return nil }
            ahead = Int((delta * rate).rounded())
        } else if DispatchTime.now().uptimeNanoseconds - arrival > 180_000_000 {
            return nil
        } else if let heard {
            ahead = Int((heard - CACurrentMediaTime()) * rate)
        }
        let behind = min(count - 1, max(0, ahead - length / 2))
        let available = min(length, count - behind)
        let start = (cursor - behind - available) & (Self.capacity - 1)
        func copy(_ samples: [Float], _ dest: inout [Float]) {
            if dest.count != length { dest = [Float](repeating: 0, count: length) }
            let padding = length - available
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
