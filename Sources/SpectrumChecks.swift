#if CHECKS
    import AVFoundation

    extension App {
        // Test-only PCM for the static documentation previews. No audio is played.
        func previewSpectrum() {
            let buffer = AVAudioPCMBuffer(
                pcmFormat: AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!,
                frameCapacity: 2048)!
            buffer.frameLength = 2048
            var noise: UInt32 = 12345
            var value: Float = 0
            for i in 0..<2048 {
                noise = noise &* 1_664_525 &+ 1_013_904_223
                value = 0.985 * value + Float(Int32(bitPattern: noise)) / Float(Int32.max) * 0.056
                buffer.floatChannelData![0][i] = value
            }
            let input = SampleWindow()
            input.push(buffer.mutableAudioBufferList, frames: 2048, rate: 44100)
            spectrum.update(input: input)
        }

        func checkSpectrum() {
            let analyzer = Spectrum()
            let input = SampleWindow()
            for rate in [44100.0, 48000.0, 96000.0] {
                for interleaved in [false, true] {
                    let format = AVAudioFormat(
                        commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 2,
                        interleaved: interleaved)!
                    let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 8192)!
                    buffer.frameLength = 8192
                    let channels = buffer.floatChannelData!
                    let block = 8192 / rate
                    func feed(_ hz: Double, _ left: Float, _ right: Float, at time: Double) {
                        for i in 0..<8192 {
                            let value = Float(sin(2 * Double.pi * hz * Double(i) / rate))
                            channels[0][i * buffer.stride] = left * value
                            channels[1][i * buffer.stride] = right * value
                        }
                        input.push(buffer.mutableAudioBufferList, frames: 8192, rate: rate, start: time)
                    }
                    func dominant(_ index: Int) {
                        precondition(analyzer.measured && analyzer.levels[index] > 0.75)
                        precondition(analyzer.levels.max() == analyzer.levels[index])
                        precondition(analyzer.wave.contains { abs($0) > 0.1 })
                    }
                    func flat() {
                        precondition(analyzer.levels.max() == 0 && analyzer.peaks.max() == 0)
                        precondition(analyzer.wave.allSatisfy { $0 == 0 })
                    }
                    // Queue several blocks ahead of playback, as a decoder does.
                    input.clear()
                    feed(500, 0, 0.5, at: 10)
                    feed(6000, 0.5, -0.5, at: 10 + block)
                    feed(0, 0, 0, at: 10 + 2 * block)
                    analyzer.update(input: input, at: 9)
                    flat()
                    analyzer.update(input: input, at: 10 + 0.5 * block)
                    dominant(6)
                    analyzer.update(input: input, at: 10 + 1.5 * block)
                    dominant(15)
                    for _ in 0..<60 { analyzer.update(input: input, at: 10 + 2.5 * block) }
                    flat()
                    precondition(analyzer.measured)
                    analyzer.update(input: input, at: 14)
                    flat()
                    precondition(!analyzer.measured)
                    feed(2800, 0.3, 0, at: 40)
                    analyzer.update(input: input, at: 40 + 0.5 * block)
                    dominant(12)
                    analyzer.update(input: nil)
                    flat()
                    precondition(!analyzer.measured)
                }
            }
            print(
                "Spectrum passed for stereo, phase inversion, playback timestamps, silence, discontinuities and no samples at 44.1/48/96 kHz"
            )
        }
    }
#endif
