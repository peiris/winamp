import Accelerate

// A calibrated band meter. Each level is the total power inside its band, so a tone
// reads its own loudness wherever it lands, and 1 is a full-scale sine.
final class Spectrum {
    static let bands = 20
    static let floor: Float = -60
    private static let frequencies = [
        20.0, 65, 108, 151, 215, 301, 409, 560, 754, 1012, 1357, 1809, 2412,
        3187, 4199, 5469, 7106, 9195, 11844, 15202, 19466,
    ]
    // Low bands are narrower than a short window can resolve, high bands need its speed.
    private static let split = 8

    private final class Transform {
        let count: Int
        private let fft: vDSP.FFT<DSPSplitComplex>
        private let window: [Float]
        private let scale: Float
        private var signal, real, imag: [Float]
        init(_ count: Int) {
            self.count = count
            fft = vDSP.FFT(log2n: vDSP_Length(count.trailingZeroBitCount), radix: .radix2, ofType: DSPSplitComplex.self)!
            window = vDSP.window(
                ofType: Float.self, usingSequence: .hanningDenormalized, count: count, isHalfWindow: false)
            scale = 1 / (Float(count) * vDSP.sumOfSquares(window))
            signal = [Float](repeating: 0, count: count)
            real = [Float](repeating: 0, count: count / 2)
            imag = real
        }
        func run(_ samples: [Float]) {
            vDSP.multiply(samples, window, result: &signal)
            real.withUnsafeMutableBufferPointer { re in
                imag.withUnsafeMutableBufferPointer { im in
                    var split = DSPSplitComplex(realp: re.baseAddress!, imagp: im.baseAddress!)
                    signal.withUnsafeBytes { raw in
                        vDSP_ctoz(
                            raw.bindMemory(to: DSPComplex.self).baseAddress!, 2, &split, 1, vDSP_Length(count / 2))
                    }
                    fft.forward(input: split, output: &split)
                }
            }
            // The packed format keeps the Nyquist bin in the imaginary part of bin 0.
            imag[0] = 0
        }
        func power(from low: Double, to high: Double, rate: Double) -> Float {
            let binsPerHz = Double(count) / rate
            let start = low * binsPerHz + 0.5
            let end = min(high * binsPerHz + 0.5, Double(real.count))
            guard end > start else { return 0 }
            var sum: Float = 0
            for k in Int(start)...min(real.count - 1, Int(end)) {
                let share = Float(min(end, Double(k + 1)) - max(start, Double(k)))
                if share > 0 { sum += share * (real[k] * real[k] + imag[k] * imag[k]) }
            }
            return sum * scale
        }
    }
    private var transforms: [Int: Transform] = [:]
    private var strongest = [Float](repeating: 0, count: bands)
    private var powers = [Float](repeating: 0, count: bands)
    private var longLeft: [Float] = [], longRight: [Float] = []
    private(set) var left = [Float](repeating: 0, count: SampleWindow.length)
    private(set) var right = [Float](repeating: 0, count: SampleWindow.length)
    private var hold = [Double](repeating: 0, count: bands)
    private(set) var levels = [Float](repeating: 0, count: bands)
    private(set) var peaks = [Float](repeating: 0, count: bands)
    private(set) var wave = [Float](repeating: 0, count: 512)
    private var shown = [Float](repeating: 0, count: 512)
    private var match = [Float](repeating: 0, count: 768)
    private(set) var measured = false
    private var wavePower: Float = 0

    private func trace(_ samples: [Float], rate: Double, gain: Float) {
        let power = vDSP.sumOfSquares(samples) * gain * gain
        guard power.isFinite, power > wavePower else { return }
        wavePower = power
        let step = samples.count / SampleWindow.length
        let slack = match.count
        let first = (samples.count - (wave.count + slack) * step) / 2
        // Line each sweep up with the last one, or a steady note would jump around.
        var best = slack / 2
        if shown.contains(where: { $0 != 0 }) {
            samples.withUnsafeBufferPointer {
                vDSP_conv(
                    $0.baseAddress! + first, vDSP_Stride(step), shown, 1, &match, vDSP_Stride(1), vDSP_Length(slack),
                    vDSP_Length(wave.count))
            }
            var energy: Float = 0
            for i in wave.indices { energy += samples[first + i * step] * samples[first + i * step] }
            var least = Float.infinity
            for i in 0..<slack {
                let error = energy - 2 * match[i] / gain
                if error < least {
                    least = error
                    best = i
                }
                let old = samples[first + i * step], new = samples[first + (i + wave.count) * step]
                energy += new * new - old * old
            }
        }
        for i in wave.indices { wave[i] = min(1, max(-1, samples[first + (best + i) * step] * gain)) }
    }
    private func analyze(_ samples: [Float], bands: Range<Int>, rate: Double) {
        let transform = transforms[samples.count] ?? Transform(samples.count)
        transforms[samples.count] = transform
        transform.run(samples)
        for i in bands {
            let power = transform.power(from: Self.frequencies[i], to: Self.frequencies[i + 1], rate: rate)
            // Mixing left and right would hide phase-inverted stereo, so show the stronger one.
            if power.isFinite { strongest[i] = max(strongest[i], power) }
        }
    }
    private func measure(_ input: SampleWindow?, at time: Double?, gain: Float) {
        guard gain > 0, let input, let format = input.read(at: time, left: &left, right: &right) else { return }
        measured = true
        for i in strongest.indices { strongest[i] = 0 }
        trace(left, rate: format.rate, gain: gain)
        analyze(left, bands: Self.split..<Self.bands, rate: format.rate)
        if format.stereo {
            trace(right, rate: format.rate, gain: gain)
            analyze(right, bands: Self.split..<Self.bands, rate: format.rate)
        }
        if let format = input.read(at: time, windows: 2, left: &longLeft, right: &longRight) {
            analyze(longLeft, bands: 0..<Self.split, rate: format.rate)
            if format.stereo { analyze(longRight, bands: 0..<Self.split, rate: format.rate) }
        }
        for i in powers.indices { powers[i] += strongest[i] * gain * gain }
    }

    func reset() {
        measured = false
        for i in levels.indices {
            levels[i] = 0
            peaks[i] = 0
            hold[i] = 0
        }
        for i in wave.indices {
            wave[i] = 0
            shown[i] = 0
        }
    }

    func update(
        input: SampleWindow?, at time: Double? = nil,
        outgoing: SampleWindow? = nil, mix: Float = 1, step: Double = 1.0 / 40
    ) {
        measured = false
        wavePower = 0
        for i in powers.indices { powers[i] = 0 }
        measure(input, at: time, gain: mix)
        measure(outgoing, at: nil, gain: 1 - mix)
        guard measured else {
            reset()
            return
        }
        if wavePower == 0 { for i in wave.indices { wave[i] = 0 } }
        shown = wave
        for i in levels.indices {
            let level = 1 - 10 * log10(max(1e-12, powers[i])) / Self.floor
            levels[i] = max(min(1, max(0, level)), levels[i] - Float(step) * 2.6)
            if levels[i] >= peaks[i] {
                peaks[i] = levels[i]
                hold[i] = 0.25
            } else if hold[i] > 0 {
                hold[i] -= step
            } else {
                peaks[i] = max(levels[i], peaks[i] - Float(step) * 1.2)
            }
        }
    }
}
