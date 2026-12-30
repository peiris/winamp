import AVFoundation

// AVPlayer's audio mix supplies PCM on compatible streams. Keep independent filter
// history per channel and publish complete coefficient sets between audio blocks.
final class StreamEqualizer {
    private struct Band {
        var b0 = 1.0, b1 = 0.0, b2 = 0.0, a2 = 0.0
        var active = false

        init() {}
        init(frequency: Double, rate: Double, decibels: Double) {
            guard decibels != 0, frequency < rate * 0.49 else { return }
            let omega = 2 * Double.pi * frequency / rate
            let amplitude = pow(10, decibels / 40)
            // One-octave peaking filter. The normalized a1 and b1 are identical.
            let alpha = sin(omega) / (2 * sqrt(2.0))
            let a0 = 1 + alpha / amplitude
            b0 = (1 + alpha * amplitude) / a0
            b1 = -2 * cos(omega) / a0
            b2 = (1 - alpha * amplitude) / a0
            a2 = (1 - alpha / amplitude) / a0
            active = true
        }
    }

    private let lock = NSLock()
    private var rate = 0.0
    private var requested = [Double](repeating: 0, count: 11)
    private var pending = [Band](repeating: Band(), count: 10)
    private var filters = [Band](repeating: Band(), count: 10)
    private var state = [SIMD2<Double>]()
    private var levels = SIMD2<Double>(repeating: 1)
    private var target = SIMD2<Double>(repeating: 1)
    private var pan = 0.0
    private var channels = 0
    private var changed = false
    private var received = false
    var available: Bool { lock.withLock { received } }

    func configure(_ settings: Settings) {
        lock.withLock {
            requested = settings.eq ? settings.gains : Array(repeating: 0, count: 11)
            pan = settings.balance
            design()
        }
    }

    func prepare(rate: Double, channels: Int) {
        lock.withLock {
            received = false
            self.rate = rate
            self.channels = (1...2).contains(channels) ? channels : 0
            state = Array(repeating: .zero, count: self.channels * 10)
            design()
        }
    }

    private func design() {
        guard rate > 0, requested.count == 11 else { return }
        for i in pending.indices {
            pending[i] = Band(frequency: Double(Deck.frequencies[i]), rate: rate, decibels: requested[i + 1])
        }
        let gain = pow(10, requested[0] / 20)
        target = SIMD2(gain * (1 - max(0, pan)), gain * (1 + min(0, pan)))
        if channels == 1 { target = SIMD2(repeating: gain) }
        changed = true
    }

    func process(_ buffers: UnsafeMutablePointer<AudioBufferList>, frames: Int) {
        guard channels > 0, frames > 0 else { return }
        let list = UnsafeMutableAudioBufferListPointer(buffers)
        guard list.count == channels || list.count == 1 else { return }
        let step = channels / list.count
        for buffer in list {
            guard buffer.mData != nil, Int(buffer.mNumberChannels) == step,
                Int(buffer.mDataByteSize) / MemoryLayout<Float>.stride >= frames * step
            else { return }
        }
        // Never wait for a UI change or allocate storage on the render thread.
        if lock.try() {
            received = true
            if changed {
                for i in filters.indices {
                    filters[i] = pending[i]
                    if !filters[i].active {
                        for c in 0..<channels { state[c * 10 + i] = .zero }
                    }
                }
                levels = target
                changed = false
            }
            lock.unlock()
        }
        for c in 0..<channels {
            let samples = list[c / step].mData!.assumingMemoryBound(to: Float.self).advanced(by: c % step)
            for i in filters.indices where filters[i].active {
                let b = filters[i]
                var memory = state[c * 10 + i]
                for frame in 0..<frames {
                    let x = Double(samples[frame * step])
                    let y = b.b0 * x + memory.x
                    memory.x = b.b1 * (x - y) + memory.y
                    memory.y = b.b2 * x - b.a2 * y
                    samples[frame * step] = Float(y)
                }
                state[c * 10 + i] = memory
            }
            if levels[c] != 1 {
                for frame in 0..<frames { samples[frame * step] *= Float(levels[c]) }
            }
        }
    }
}
