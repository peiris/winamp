import AppKit
import AVFoundation

extension App {
    static let fadeLengths = [100, 200, 333, 500, 1000, 2000]
    var rampSeconds: Double { Double(prefs.fadeLength ?? 333) / 1000 }
    private var canFade: Bool { status == .playing && !appleMusic.isStreaming && (deck != nil || stream != nil) }

    func ramp(to target: Float, then done: (() -> Void)? = nil) {
        ramping?.invalidate()
        let from = fadeLevel
        let began = CACurrentMediaTime()
        let length = rampSeconds
        ramping = Timer.scheduledTimer(withTimeInterval: 0.01, repeats: true) { [weak self] timer in
            guard let self else { return }
            let passed = Float(min(1, (CACurrentMediaTime() - began) / length))
            self.fadeLevel = from + (target - from) * passed
            self.applyVolume()
            guard passed >= 1 else { return }
            timer.invalidate()
            self.ramping = nil
            done?()
        }
    }
    func settleFade() {
        ramping?.invalidate()
        ramping = nil
        fadeLevel = 1
    }
    func fadeIn(_ wanted: Bool?) {
        guard wanted == true, status != .paused, !appleMusic.isStreaming else { return }
        fadeLevel = 0
        applyVolume()
        ramp(to: 1)
    }
    func fadeOut(_ wanted: Bool?, then done: @escaping () -> Void) {
        if wanted == true, canFade, ramping == nil { ramp(to: 0, then: done) } else { done() }
    }
    func stopPressed() {
        fadeOut(prefs.fadePause) { self.stop() }
    }
    func fadeTail() {
        guard prefs.fadeEnd == true, ramping == nil, outgoing == nil, deck?.isLive == false, duration > rampSeconds * 2,
            duration - elapsed < rampSeconds
        else { return }
        fadeLevel = Float(max(0, (duration - elapsed) / rampSeconds))
        applyVolume()
    }
    // The next song is opened a moment early and told the instant the playing one ends.
    func joinNext(after playing: Deck) {
        guard fadeTimer == nil, ramping == nil, !prefs.crossfade, prefs.fadeEnd != true, !stopAfter,
            prefs.manualAdvance != true, !playing.isLive, duration > 3, duration - elapsed <= 0.6,
            let ending = playing.ending
        else { return }
        var queue = prefs.queue
        guard queue.advance(1, automatic: true), let track = queue.current, offline.file(for: track) != nil else { return }
        prefs.queue = queue
        playAt(queue.index, keepOrder: true, crossfade: true, handover: ending)
    }
}
