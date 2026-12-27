import AVFoundation
import AppKit

enum Playback { case stopped, loading, playing, paused }

extension App {
    var current: Track? { prefs.queue.current }
    var gain: Float { prefs.muted ? 0 : Float(prefs.volume) / 100 }
    func changeVolume(_ value: Int) {
        prefs.volume = min(100, max(0, value))
        prefs.muted = false
        applyVolume()
        flash("Volume: \(prefs.volume)%")
    }
    func applyVolume() {
        let progress = outgoing == nil ? 1 : min(1, max(0, Float(elapsed) / Float(prefs.fadeSeconds)))
        deck?.node.volume = gain * progress
        stream?.volume = gain
        outgoing?.node.volume = gain * (1 - progress)
    }
    func flash(_ text: String, seconds: Double = 1.4) {
        message = text
        messageUntil = Date().addingTimeInterval(seconds)
        player.needsDisplay = true
    }
    func add(_ tracks: [Track], replace: Bool) {
        guard !tracks.isEmpty else {
            flash("No playable tracks")
            return
        }
        if replace {
            stop()
            prefs.queue.tracks = []
        }
        prefs.queue.tracks += tracks
        var known = Set(prefs.library.map(\.url))
        for t in tracks where t.url.isFileURL && known.insert(t.url).inserted { prefs.library.append(t) }
        prefs.queue.resetShuffle()
        if replace {
            playAt(0)
        } else {
            flash("Enqueued \(tracks.count)")
            refresh()
        }
    }
    func metadata(_ name: String) {
        guard let t = current, name != t.title || (duration > 0 && t.duration == nil) else { return }
        prefs.queue.tracks[prefs.queue.index].title = name
        if duration > 0 { prefs.queue.tracks[prefs.queue.index].duration = duration }
        if let i = prefs.recent.firstIndex(where: { $0.url == t.url }), let updated = current {
            prefs.recent[i] = updated
        }
        refresh()
    }
    func playing() {
        if !counted, let t = current {
            counted = true
            prefs.recent.removeAll { $0.url == t.url }
            prefs.recent.insert(t, at: 0)
            prefs.recent = Array(prefs.recent.prefix(200))
            prefs.counts[t.location, default: 0] += 1
            refresh()
        }
        status = .playing
    }
    func prepareTransport() {
        if status == .stopped && lib.isVisible { library.cueResults() }
    }
    func play() {
        if status != .paused && lib.isVisible { library.cueResults() }
        if current == nil {
            openFiles()
            return
        }
        if status == .paused {
            pause()
            return
        }
        playAt(prefs.queue.index)
    }
    func playAt(_ index: Int, keepOrder: Bool = false, crossfade: Bool = false) {
        guard prefs.queue.tracks.indices.contains(index) else { return }
        if crossfade {
            outgoing?.stop()
            outgoing = deck
            outgoing?.finished = nil
            deck = nil
        }
        stop(keepTail: crossfade)
        if !keepOrder { prefs.queue.select(index) }
        guard let track = current else { return }
        playlist.reveal(index)
        library.followPlayback(track)
        refresh()
        status = .loading
        messageUntil = .distantPast
        if let yt = track.youtube {
            resolve(yt)
            return
        }
        if !track.url.isFileURL {
            if ["pls", "m3u"].contains(track.url.pathExtension.lowercased()) {
                let ticket = generation
                URLSession.shared.dataTask(with: track.url) { data, _, _ in
                    let items =
                        data.map { Playlist.parse(Playlist.text($0), relativeTo: track.url) } ?? []
                    DispatchQueue.main.async {
                        guard self.generation == ticket else { return }
                        guard !items.isEmpty,
                            !items.contains(where: {
                                ["m3u", "pls"].contains($0.url.pathExtension.lowercased())
                            })
                        else {
                            self.failed("Could not open this playlist.")
                            return
                        }
                        let slot = self.prefs.queue.index
                        guard self.current?.url == track.url else { return }
                        self.prefs.queue.tracks.replaceSubrange(slot...slot, with: items)
                        self.playAt(slot)
                    }
                }.resume()
                return
            }
            startStream(track.url)
            return
        }
        do {
            let audio = try Deck(track.url)
            deck = audio
            duration = audio.duration
            if prefs.autoEQ, let saved = prefs.byTrack[track.location] {
                prefs.gains = saved
                prefs.eq = true
            }
            audio.configure(prefs)
            audio.node.volume = crossfade ? 0 : gain
            audio.finished = { [weak self] in self?.next(1, automatic: true) }
            audio.interrupted = { [weak self, weak audio] in
                guard let self, let audio, self.deck === audio, !audio.engine.isRunning else { return }
                do {
                    try audio.restart()
                    self.seek(self.elapsed)
                } catch { self.failed(error.localizedDescription) }
            }
            audio.seek(0, playing: true)
            metadata(track.title)
            playing()
        } catch { failed(error.localizedDescription) }
    }
    private func resolve(_ link: YouTube) {
        let ticket = generation
        resolution = Task { @MainActor in
            do {
                var video = link.video
                if video == nil, let list = link.list {
                    let items = try await music.playlist(list)
                    guard generation == ticket, !Task.isCancelled else { return }
                    let slot = prefs.queue.index
                    prefs.queue.tracks.replaceSubrange(slot...slot, with: items)
                    prefs.queue.resetShuffle()
                    refresh()
                    video = items.first?.youtube?.video
                }
                guard let video else { throw YouTubeMusic.Failure("No playable video found.") }
                let result = try await music.source(video)
                guard generation == ticket, !Task.isCancelled else { return }
                source = result
                duration = result.duration
                if let title = current?.title {
                    metadata(title.hasPrefix("YouTube • ") && !result.title.isEmpty ? result.title : title)
                }
                let offset = min(Double(link.start), max(0, duration - 0.1))
                if let url = result.audio {
                    startStream(url, start: offset)
                } else if let url = result.hls {
                    startStream(url, start: offset, hls: true)
                }
            } catch {
                guard generation == ticket, !Task.isCancelled else { return }
                failed(error.localizedDescription)
            }
        }
    }

    private func detachStream() {
        preparing?.cancel()
        preparing = nil
        if let observer = streamEnd { NotificationCenter.default.removeObserver(observer) }
        streamEnd = nil
        stream?.pause()
        stream?.replaceCurrentItem(with: nil)
        stream = nil
        streamSamples = nil
    }

    func startStream(_ url: URL, start: Double = 0, hls: Bool = false) {
        detachStream()
        spectrum.reset()
        if status != .paused { status = .loading }
        usingHLS = hls
        elapsed = start
        let asset = AVURLAsset(
            url: url, options: source == nil ? nil : [AVURLAssetHTTPUserAgentKey: YouTubeMusic.agent])
        if !hls, source != nil {
            // A default mix can deliver only silence on fragmented AAC. Bind
            // the EQ and analyzer to the asset's actual audio track.
            preparing = Task { @MainActor in
                let audio = try? await asset.loadTracks(withMediaType: .audio).first
                guard !Task.isCancelled else { return }
                if let audio {
                    installStream(asset, audio: audio)
                } else if let fallback = source?.hls {
                    startStream(fallback, start: elapsed, hls: true)
                } else {
                    failed("Could not load the YouTube audio track.")
                }
            }
        } else {
            installStream(asset, audio: nil)
        }
    }

    private func installStream(_ asset: AVURLAsset, audio: AVAssetTrack?) {
        let item = AVPlayerItem(asset: asset)
        // AVFoundation can count both the MP4 header duration and all AAC fragments.
        if !usingHLS, let seconds = source?.duration, seconds > 0 {
            item.forwardPlaybackEndTime = CMTime(seconds: seconds, preferredTimescale: 1000)
        }
        let samples = SampleWindow()
        samples.equalizer.configure(prefs)
        samples.attach(to: item, track: audio)
        streamSamples = samples
        let p = AVPlayer(playerItem: item)
        stream = p
        p.volume = gain
        if usingHLS, let container = video.contentView as? VideoView {
            container.detach()
            container.movie.player = p
        }
        streamEnd = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main
        ) { [weak self, weak p] _ in
            guard let self, let p, self.stream === p else { return }
            self.next(1, automatic: true)
        }
        if elapsed > 0 {
            p.seek(
                to: CMTime(seconds: elapsed, preferredTimescale: 600), toleranceBefore: .zero,
                toleranceAfter: .zero)
        }
        if status != .paused { p.play() }
    }
    func failed(_ error: String) {
        stop()
        flash(error, seconds: 8)
        if testing {
            print("ERROR", error)
            return
        }
        let dialog = PlayerDialog(
            "Playback Error", text: "Unable to play \(current?.title ?? "track")\n" + error)
        dialog.showError()
    }
    func pause() {
        switch status {
        case .paused:
            deck?.node.play()
            outgoing?.node.play()
            stream?.play()
            status = deck == nil && stream == nil ? .loading : .playing
        case .playing, .loading:
            deck?.node.pause()
            outgoing?.node.pause()
            stream?.pause()
            status = .paused
            spectrum.reset()
            scope.needsDisplay = true
        case .stopped: break
        }
    }
    func fadeStop() {
        guard status == .playing else {
            stop()
            return
        }
        fadeTimer?.invalidate()
        outgoing?.stop()
        outgoing = nil
        let initial = gain
        var step = 20
        fadeTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { timer in
            step -= 1
            let level = initial * Float(step) / 20
            self.deck?.node.volume = level
            self.stream?.volume = level
            if step <= 0 {
                timer.invalidate()
                self.stop()
            }
        }
    }
    func stop(keepTail: Bool = false) {
        mediaKeys.cancelScan()
        fadeTimer?.invalidate()
        fadeTimer = nil
        generation += 1
        if !keepTail {
            outgoing?.stop()
            outgoing = nil
        }
        deck?.stop()
        deck = nil
        resolution?.cancel()
        resolution = nil
        source = nil
        usingHLS = false
        detachStream()
        if video.contentView is VideoView { hideVideo() }
        spectrum.reset()
        scope.needsDisplay = true
        status = .stopped
        elapsed = 0
        duration = 0
        counted = false
        stopAfter = false
        lastIdleTitle = nil
        player.needsDisplay = true
    }
    func next(_ delta: Int, automatic: Bool = false, crossfade: Bool = false) {
        if !automatic { prepareTransport() }
        if automatic && stopAfter {
            stop()
            return
        }
        if prefs.queue.advance(delta, automatic: automatic) {
            playAt(prefs.queue.index, keepOrder: true, crossfade: crossfade)
        } else {
            stop()
        }
    }
    func seek(_ time: Double) {
        guard duration > 0, time.isFinite else { return }
        let value = min(duration, max(time, 0))
        outgoing?.stop()
        outgoing = nil
        deck?.node.volume = gain
        deck?.seek(value, playing: status == .playing)
        streamSamples?.clear()
        spectrum.reset()
        scope.needsDisplay = true
        stream?.seek(
            to: CMTime(seconds: value, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero
        )
        elapsed = value
        mediaKeys.update(afterSeek: true)
    }
    func tick() {
        refreshSkin()
        if let d = deck, status == .playing {
            elapsed = d.elapsed
            if let other = outgoing {
                let factor = min(1, Float(elapsed) / Float(prefs.fadeSeconds))
                d.node.volume = gain * factor
                other.node.volume = gain * (1 - factor)
                if factor >= 1 {
                    other.stop()
                    outgoing = nil
                }
            } else if fadeTimer == nil && prefs.crossfade && !stopAfter
                && duration > Double(prefs.fadeSeconds)
                && duration - elapsed <= Double(prefs.fadeSeconds)
            {
                var nextQueue = prefs.queue
                if nextQueue.advance(1, automatic: true), nextQueue.current?.url.isFileURL == true {
                    prefs.queue = nextQueue
                    playAt(nextQueue.index, keepOrder: true, crossfade: true)
                }
            }
        }
        if let p = stream {
            if p.currentItem?.status == .failed || p.status == .failed {
                if !usingHLS, let hls = source?.hls {
                    startStream(hls, start: elapsed, hls: true)
                } else {
                    failed(p.currentItem?.error?.localizedDescription ?? "The stream is unavailable.")
                }
                return
            }
            if p.timeControlStatus == .playing && status != .paused { playing() }
            (video.contentView as? VideoView)?.synchronize(to: p)
            let time = p.currentTime().seconds
            let total = p.currentItem?.duration.seconds ?? 0
            elapsed = time.isFinite ? time : 0
            if let source, !usingHLS && source.duration > 0 {
                duration = source.duration
            } else {
                duration = total.isFinite && total > 0 ? total : source?.duration ?? 0
            }
        }
        mediaKeys.update()
        let title = messageUntil > Date() ? message : current?.title ?? ""
        let scrolling = prefs.scrollTitle && player.tickerOverflows
        if status == .stopped && lastIdleTitle == title && !scrolling {
            return
        }
        let moving = status == .playing && (prefs.visual != 2 || deck != nil)
        if prefs.visual != 2 {
            let active = status == .playing && (stream == nil || stream?.timeControlStatus == .playing)
            if active {
                let mix = outgoing == nil ? 1 : min(1, max(0, Float(elapsed) / Float(prefs.fadeSeconds)))
                spectrum.update(
                    input: deck?.samples ?? streamSamples, at: stream == nil ? nil : elapsed,
                    outgoing: outgoing?.samples, mix: mix)
            } else if spectrum.measured {
                spectrum.reset()
                redrawLayouts()
            }
        }
        let interval = moving ? 0.0 : (scrolling ? 0.04 : 0.35)
        guard -lastDisplayTime.timeIntervalSinceNow >= interval else { return }
        lastDisplayTime = Date()
        lastIdleTitle = status == .stopped ? title : nil
        // Leave static hardware alone during analyzer and ticker updates.
        if player.shaded {
            if !player.shadeDisplay.isEmpty {
                player.setNeedsDisplay(player.shadeDisplay.insetBy(dx: -2, dy: -1))
            }
        } else if player.skinPlan == nil {
            player.setNeedsDisplay(R(12, 48, player.w - 60, 51))
            player.setNeedsDisplay(R(7, 110, player.w - 101, 14))
        }
        if video.isVisible && video.contentView === scope { scope.needsDisplay = true }
        if video.isVisible, let view = video.contentView as? VideoView {
            view.setNeedsDisplay(view.footerRect)
        }

    }
    func bookmark(_ t: Track) {
        if let i = prefs.bookmarks.firstIndex(where: { $0.url == t.url }) {
            prefs.bookmarks[i] = t
        } else {
            prefs.bookmarks.append(t)
        }
        flash("Bookmark saved")
        refresh()
    }
    func updateEQ(saveGains: Bool = false) {
        if saveGains, prefs.autoEQ, let t = current, t.url.isFileURL {
            prefs.byTrack[t.location] = prefs.gains
        }
        streamSamples?.equalizer.configure(prefs)
        deck?.configure(prefs)
        outgoing?.configure(prefs)
        player.needsDisplay = true
    }
    func reportEQ(_ message: String) {
        if stream != nil && streamSamples?.equalizer.available != true {
            flash("Stream • EQ unavailable")
        } else {
            flash(message)
        }
    }
    func toggleShuffle() {
        prefs.queue.shuffle.toggle()
        prefs.queue.resetShuffle()
        flash("Shuffle " + (prefs.queue.shuffle ? "on" : "off"))
    }
    func toggleRepeat() {
        prefs.queue.loop = (prefs.queue.loop + 1) % 3
        flash(["Repeat off", "Repeat playlist", "Repeat track"][prefs.queue.loop])
    }
}
