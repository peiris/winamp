import Accelerate

// A calibrated band meter. Each level is the total power inside its band, so a tone
// reads its own loudness wherever it lands, and 1 is a full-scale sine.
final class Spectrum {
    static let bands = 20
    static let detail = 256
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
        func density(at frequency: Double, rate: Double) -> Float {
            let place = max(1, min(Double(real.count - 2), frequency * Double(count) / rate))
            let k = Int(place)
            func bin(_ k: Int) -> Float { real[k] * real[k] + imag[k] * imag[k] }
            return (bin(k) + (bin(k + 1) - bin(k)) * Float(place - Double(k))) * scale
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
    var fall: Float = 1
    var peakFall: Float = 1
    var isDetailed = false
    private(set) var fine = [[Float]](repeating: [Float](repeating: 0, count: detail), count: 2)
    private(set) var sides = [[Float]](repeating: [Float](repeating: 0, count: detail), count: 2)
    private(set) var finePeaks = [Float](repeating: 0, count: detail)
    private var fineHold = [Double](repeating: 0, count: detail)
    private var finePowers = [[Float]](repeating: [Float](repeating: 0, count: detail), count: 2)
    private static let edges = (0...detail).map { 25 * pow(18000.0 / 25, Double($0) / Double(detail)) }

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
        guard isDetailed else { return }
        for (side, data) in [left, right].enumerated() {
            for i in 0..<Self.detail { sides[side][i] = min(1, max(-1, data[first + (best + i * 2) * step] * gain)) }
        }
    }
    // Each fine band holds the power of about a third of a wide one, so both read alike on music.
    private func analyzeDetail(_ transform: Transform, side: Int, below: Bool, rate: Double, gain: Float) {
        for i in 0..<Self.detail {
            let (low, high) = (Self.edges[i], Self.edges[i + 1])
            guard (high < Self.frequencies[Self.split]) == below else { continue }
            let bins = (high - low) * Double(transform.count) / rate
            let power = bins < 1.5
                ? transform.density(at: (low + high) / 2, rate: rate) * Float(bins)
                : transform.power(from: low, to: high, rate: rate)
            if power.isFinite { finePowers[side][i] += power * 5 * gain * gain }
        }
    }
    private func analyze(_ samples: [Float], bands: Range<Int>, rate: Double, side: Int, gain: Float, both: Bool) {
        let transform = transforms[samples.count] ?? Transform(samples.count)
        transforms[samples.count] = transform
        transform.run(samples)
        for i in bands {
            let power = transform.power(from: Self.frequencies[i], to: Self.frequencies[i + 1], rate: rate)
            // Mixing left and right would hide phase-inverted stereo, so show the stronger one.
            if power.isFinite { strongest[i] = max(strongest[i], power) }
        }
        guard isDetailed else { return }
        for side in both ? [0, 1] : [side] {
            analyzeDetail(transform, side: side, below: bands.lowerBound == 0, rate: rate, gain: gain)
        }
    }
    private func measure(_ input: SampleWindow?, at time: Double?, gain: Float) {
        guard gain > 0, let input, let format = input.read(at: time, left: &left, right: &right) else { return }
        measured = true
        if !format.stereo { right = left }
        let mono = !format.stereo
        for i in strongest.indices { strongest[i] = 0 }
        trace(left, rate: format.rate, gain: gain)
        analyze(left, bands: Self.split..<Self.bands, rate: format.rate, side: 0, gain: gain, both: mono)
        if format.stereo {
            trace(right, rate: format.rate, gain: gain)
            analyze(right, bands: Self.split..<Self.bands, rate: format.rate, side: 1, gain: gain, both: false)
        }
        if let format = input.read(at: time, windows: 2, left: &longLeft, right: &longRight) {
            analyze(longLeft, bands: 0..<Self.split, rate: format.rate, side: 0, gain: gain, both: mono)
            if format.stereo {
                analyze(longRight, bands: 0..<Self.split, rate: format.rate, side: 1, gain: gain, both: false)
            }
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
        for i in 0..<Self.detail {
            finePeaks[i] = 0
            fineHold[i] = 0
        }
        for side in 0..<2 {
            for i in 0..<Self.detail {
                fine[side][i] = 0
                sides[side][i] = 0
            }
        }
    }

    func update(
        input: SampleWindow?, at time: Double? = nil,
        outgoing: SampleWindow? = nil, mix: Float = 1, step: Double = 1.0 / 40
    ) {
        measured = false
        wavePower = 0
        for i in powers.indices { powers[i] = 0 }
        if isDetailed { for side in 0..<2 { for i in 0..<Self.detail { finePowers[side][i] = 0 } } }
        measure(input, at: time, gain: mix)
        measure(outgoing, at: nil, gain: 1 - mix)
        guard measured else {
            reset()
            return
        }
        if wavePower == 0 { for i in wave.indices { wave[i] = 0 } }
        shown = wave
        for i in levels.indices { levels[i] = fallen(levels[i], powers[i], step) }
        lift(&peaks, &hold, over: levels, step)
        guard isDetailed else { return }
        for side in 0..<2 {
            for i in 0..<Self.detail {
                fine[side][i] = fallen(fine[side][i], finePowers[side][i], step)
            }
        }
        lift(&finePeaks, &fineHold, over: zip(fine[0], fine[1]).map(max), step)
    }
    private func fallen(_ old: Float, _ power: Float, _ step: Double) -> Float {
        let level = 1 - 10 * log10(max(1e-12, power)) / Self.floor
        return max(min(1, max(0, level)), old - Float(step) * 2.6 * fall)
    }
    private func lift(_ peaks: inout [Float], _ hold: inout [Double], over levels: [Float], _ step: Double) {
        for i in levels.indices {
            if levels[i] >= peaks[i] {
                peaks[i] = levels[i]
                hold[i] = 0.25
            } else if hold[i] > 0 {
                hold[i] -= step
            } else {
                peaks[i] = max(levels[i], peaks[i] - Float(step) * 1.2 * peakFall)
            }
        }
    }
}
