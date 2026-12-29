import AVFoundation
import Accelerate

// Integrated loudness from ITU-R BS.1770-4, the measurement behind Replay Gain 2.
enum Loudness {
    static func measure(_ url: URL) -> (loudness: Double, peak: Double)? {
        guard let file = try? AVAudioFile(forReading: url), file.length > 0 else { return nil }
        let format = file.processingFormat
        let rate = format.sampleRate
        guard Deck.rates.contains(rate) else { return nil }
        let step = Int(rate / 10)
        let channels = min(2, Int(format.channelCount))
        guard step > 0, channels > 0,
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(step * 50))
        else { return nil }
        var filters = (0..<channels).compactMap { _ in
            vDSP.Biquad(
                coefficients: weighting(rate), channelCount: 1, sectionCount: 2, ofType: Float.self)
        }
        guard filters.count == channels else { return nil }
        var powers = [Double]()
        var peak: Float = 0
        while file.framePosition < file.length {
            guard (try? file.read(into: buffer)) != nil, buffer.frameLength > 0,
                let audio = buffer.floatChannelData
            else { break }
            let count = Int(buffer.frameLength)
            let base = powers.count
            powers += Array(repeating: 0, count: count / step)
            for channel in 0..<channels {
                let samples = Array(UnsafeBufferPointer(start: audio[channel], count: count))
                peak = max(peak, vDSP.maximumMagnitude(samples))
                let weighted = filters[channel].apply(input: samples)
                for i in 0..<count / step {
                    powers[base + i] += Double(vDSP.meanSquare(weighted[i * step..<(i + 1) * step]))
                }
            }
        }
        guard powers.count >= 4 else { return nil }
        let blocks = (0...powers.count - 4).map { i in powers[i..<i + 4].reduce(0, +) / 4 }
        func level(_ power: Double) -> Double { -0.691 + 10 * log10(max(power, 1e-12)) }
        func average(_ blocks: [Double]) -> Double { blocks.reduce(0, +) / Double(max(1, blocks.count)) }
        let heard = blocks.filter { level($0) > -70 }
        guard !heard.isEmpty else { return nil }
        let gate = level(average(heard)) - 10
        let loudness = level(average(heard.filter { level($0) > gate }))
        return loudness.isFinite && peak.isFinite ? (loudness, Double(peak)) : nil
    }

    private static func weighting(_ rate: Double) -> [Double] {
        func shape(_ frequency: Double, _ q: Double) -> (k: Double, a0: Double, a1: Double, a2: Double) {
            let k = tan(.pi * frequency / rate)
            let a0 = 1 + k / q + k * k
            return (k, a0, 2 * (k * k - 1) / a0, (1 - k / q + k * k) / a0)
        }
        let shelf = shape(1681.974450955533, 0.7071752369554196)
        let k = shelf.k
        let high = pow(10, 3.999843853973347 / 20)
        let band = pow(high, 0.4996667741545416)
        let q = 0.7071752369554196
        let pass = shape(38.13547087602444, 0.5003270373238773)
        return [
            (high + band * k / q + k * k) / shelf.a0, 2 * (k * k - high) / shelf.a0,
            (high - band * k / q + k * k) / shelf.a0, shelf.a1, shelf.a2, 1, -2, 1, pass.a1, pass.a2,
        ]
    }
}
