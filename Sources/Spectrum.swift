import Accelerate

final class Spectrum {
    static let bands = 20
    private let fft = vDSP.FFT(log2n: 11, radix: .radix2, ofType: DSPSplitComplex.self)!
    private let window = vDSP.window(
        ofType: Float.self, usingSequence: .hanningDenormalized, count: SampleWindow.length,
        isHalfWindow: false)
    private var signal = [Float](repeating: 0, count: SampleWindow.length)
    private var real = [Float](repeating: 0, count: SampleWindow.length / 2)
    private var imag = [Float](repeating: 0, count: SampleWindow.length / 2)
    private(set) var left = [Float](repeating: 0, count: SampleWindow.length)
    private(set) var right = [Float](repeating: 0, count: SampleWindow.length)
    // Hold the band boundaries in Hz across formats, including 48 kHz video.
    private let frequencies = [
        20.0, 65, 108, 151, 215, 301, 409, 560, 754, 1012, 1357, 1809, 2412,
        3187, 4199, 5469, 7106, 9195, 11844, 15202, 19466,
    ]
    private var magnitudes = [Float](repeating: 0, count: bands)
    private var hold = [Int](repeating: 0, count: bands)
    private(set) var levels = [Float](repeating: 0, count: bands)
    private(set) var peaks = [Float](repeating: 0, count: bands)
    private(set) var wave = [Float](repeating: 0, count: 80)
    private(set) var measured = false
    private var wavePower: Float = 0

    private func analyze(_ samples: [Float], rate: Double, gain: Float) {
        // Display the stronger channel. Mixing L+R would hide phase-inverted stereo.
        let power = vDSP.sumOfSquares(samples) * gain * gain
        guard power.isFinite && power > 0 else { return }
        if power > wavePower {
            wavePower = power
            let step = max(1, min(samples.count / wave.count, Int((rate / 8000).rounded())))
            for i in wave.indices {
                let value = samples[samples.count - 1 - (wave.count - 1 - i) * step]
                wave[i] = min(1, max(-1, value * gain * 2.5))
            }
        }
        vDSP.multiply(samples, window, result: &signal)
        real.withUnsafeMutableBufferPointer { re in
            imag.withUnsafeMutableBufferPointer { im in
                var split = DSPSplitComplex(realp: re.baseAddress!, imagp: im.baseAddress!)
                signal.withUnsafeBytes { raw in
                    vDSP_ctoz(raw.bindMemory(to: DSPComplex.self).baseAddress!, 2, &split, 1, 1024)
                }
                fft.forward(input: split, output: &split)
            }
        }
        let binsPerHz = Double(SampleWindow.length) / rate
        var lower = max(1, Int((frequencies[0] * binsPerHz).rounded()))
        for i in magnitudes.indices {
            let upper = min(real.count, max(lower, Int((frequencies[i + 1] * binsPerHz).rounded())))
            var power: Float = 0
            for k in lower..<upper { power = max(power, real[k] * real[k] + imag[k] * imag[k]) }
            magnitudes[i] = max(magnitudes[i], sqrt(power) * gain / Float(real.count))
            lower = upper
        }
    }

    private func measure(_ input: SampleWindow?, at time: Double?, gain: Float) {
        guard gain > 0, let frame = input?.read(at: time, left: &left, right: &right) else { return }
        measured = true
        analyze(left, rate: frame.rate, gain: gain)
        if frame.stereo { analyze(right, rate: frame.rate, gain: gain) }
    }

    func reset() {
        measured = false
        for i in levels.indices {
            levels[i] = 0
            peaks[i] = 0
            hold[i] = 0
        }
        for i in wave.indices { wave[i] = 0 }
    }

    func update(
        input: SampleWindow?, at time: Double? = nil,
        outgoing: SampleWindow? = nil, mix: Float = 1
    ) {
        measured = false
        wavePower = 0
        for i in magnitudes.indices { magnitudes[i] = 0 }
        measure(input, at: time, gain: mix)
        measure(outgoing, at: nil, gain: 1 - mix)
        guard measured else {
            reset()
            return
        }
        if wavePower == 0 { for i in wave.indices { wave[i] = 0 } }
        for i in levels.indices {
            let db = 20 * log10(max(0.000001, magnitudes[i]))
            let target = min(1, max(0, (db + 68) / 68))
            levels[i] = max(target, levels[i] - 0.09)
            if levels[i] >= peaks[i] {
                peaks[i] = levels[i]
                hold[i] = 5
            } else if hold[i] > 0 {
                hold[i] -= 1
            } else {
                peaks[i] = max(levels[i], peaks[i] - 0.035)
            }
        }
    }
}
