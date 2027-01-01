import AVFoundation
import AppKit

enum Playback { case stopped, loading, playing, paused }

extension App {
    var current: Track? { prefs.queue.current }
    var gain: Float { prefs.muted ? 0 : Float(prefs.volume) / 100 }
    private var streamGain: Float {
        guard prefs.evenVolume == true, let loudness = source?.loudness, loudness > 0 else { return gain }
        return gain * pow(10, Float(-loudness) / 20)
    }
    private func setStreamVolume(_ volume: Float) {
        if let stream { streamSamples?.setVolume(volume, of: stream) }
    }
    var visualsRunning: Bool {
        fullscreen != nil || visuals.isRunning || ((scope.milkdrop.map { !$0.isHidden } ?? false || scope.preset != nil) && video.isVisible)
    }
    func changeVolume(_ value: Int) {
        prefs.volume = min(100, max(0, value))
        prefs.muted = false
        applyVolume()
        flash(appleMusic.isStreaming ? Self.fixedVolume : "Volume: \(prefs.volume)%")
    }
    func applyVolume() {
        let progress = outgoing == nil || seamless ? 1 : min(1, max(0, Float(elapsed) / Float(prefs.fadeSeconds)))
        deck?.node.volume = gain * progress * fadeLevel
        setStreamVolume(streamGain * fadeLevel)
        outgoing?.node.volume = seamless ? gain : gain * (1 - progress)
    }
    static let fixedVolume = "Apple Music plays at the Mac’s volume"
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
        catalog.noteAdditions()
        catalog.scan()
        prefs.queue.resetShuffle()
        if replace {
            // A chart may begin with a song that needs a membership.
            playAt(0, advancing: tracks.count > 1 && tracks[0].netease != nil ? (1, false) : nil)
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
            if !usingHLS, source?.canSave != false, let item = stream?.currentItem, item.duration.isNumeric {
                let fetched = (item.asset as? AVURLAsset)?.url
                offline.save(t, from: fetched.flatMap { $0.isFileURL ? $0 : nil } ?? source?.audio ?? t.url)
            }
            prefs.counts[t.location, default: 0] += 1
            catalog.update(t) { $0.played = Date().timeIntervalSince1970 }
            playingTrack = t
            notifier.announce(t)
            if deck?.isLive == false, deck?.media?.hasPictures == false, !t.url.isFileURL, t.youtube == nil {
                offline.save(t, from: t.url)
            }
            if visualsBehindVideo, !video.isVisible { showVideo() }
            refresh()
        }
        status = .playing
        advancing = nil
        passedOver = 0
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
    var isStarted: Bool { status == .playing || status == .loading }
    func playPause() { if status == .stopped { play() } else { pause() } }
    func restorePlayback() {
        guard let track = current else { return }
        playlist.reveal(prefs.queue.index)
        library.select(track)
        guard let position = prefs.resume, let length = track.duration, position < length else { return }
        elapsed = position
        duration = length
        restored = true
        status = .paused
    }
    func playAt(_ index: Int, keepOrder: Bool = false, crossfade: Bool = false, from position: Double? = nil,
        advancing step: (delta: Int, automatic: Bool)? = nil, savedOnly: Bool = false, handover: AVAudioTime? = nil
    ) {
        guard prefs.queue.tracks.indices.contains(index) else { return }
        if crossfade {
            outgoing?.stop()
            outgoing = deck
            outgoing?.finished = nil
            deck = nil
        }
        let previous = playingTrack
        stop(keepTail: crossfade)
        advancing = step
        if !keepOrder { prefs.queue.select(index) }
        guard let track = current else { return }
        var position = position
        if position == nil, previous?.url != track.url, catalog.podcast(owning: track) != nil {
            position = catalog.song(track).position
        }
        playlist.reveal(index)
        library.followPlayback(track)
        refresh()
        status = .loading
        messageUntil = .distantPast
        if let position {
            elapsed = position
            duration = track.duration ?? 0
        }
        let saved = offline.file(for: track)
        let showsVideo = SkinTheme.current.showsVideo
        let watching = track.video == true && (showsVideo || prefs.closedVideo != true) && !savedOnly && !testing
        if saved == nil || watching, let yt = track.youtube {
            resolve(yt, from: position, saved: saved != nil)
            return
        }
        guard let saved else {
            if let song = track.appleMusic {
                playAppleMusic(song, track, from: position ?? 0)
                return
            }
            if let item = track.netease {
                playNetEase(item, from: position)
                return
            }
            if Shoutcast.owns(track.url) {
                let ticket = generation
                resolution = Task { @MainActor in
                    let servers = (try? await Shoutcast.servers(of: track.url)) ?? []
                    guard generation == ticket, !Task.isCancelled else { return }
                    openRemote(servers, for: track)
                }
                return
            }
            if ["pls", "m3u", "xspf"].contains(track.url.pathExtension.lowercased()) {
                let ticket = generation
                resolution = Task { @MainActor in
                    let data = try? await Download.data(from: track.url, limit: 1_000_000)
                    let items = data.map { Playlist.parse(Playlist.text($0), relativeTo: track.url) } ?? []
                    guard generation == ticket, !Task.isCancelled else { return }
                    guard !items.isEmpty,
                        !items.contains(where: { ["m3u", "pls", "xspf"].contains($0.url.pathExtension.lowercased()) })
                    else {
                        failed("Could not open this playlist.")
                        return
                    }
                    let slot = prefs.queue.index
                    guard current?.url == track.url else { return }
                    prefs.queue.tracks.replaceSubrange(slot...slot, with: items)
                    playAt(slot)
                }
                return
            }
            if Self.streamed.contains(track.url.pathExtension.lowercased()) {
                watchStream(track.url, for: track, from: position)
            } else {
                openRemote([track.url], for: track, from: position)
            }
            return
        }
        do {
            begin(try Deck(saved, pictures: !testing), track, from: position, crossfade: crossfade, handover: handover)
        } catch { failed(error.localizedDescription) }
    }
    private func playNetEase(_ item: NetEase, from position: Double?) {
        let ticket = generation
        resolution = Task { @MainActor in
            do {
                var song = item
                if item.kind != .song {
                    let items = try await netease.tracks(of: item)
                    guard generation == ticket, !Task.isCancelled else { return }
                    guard let first = items.first?.netease else {
                        throw NetEaseService.Failure.unavailable("No playable songs in this NetEase playlist.")
                    }
                    let slot = prefs.queue.index
                    prefs.queue.tracks.replaceSubrange(slot...slot, with: items)
                    prefs.queue.resetShuffle()
                    refresh()
                    if items.count > 1, advancing == nil { advancing = (1, false) }
                    song = first
                } else if current?.title.hasPrefix("NetEase • ") == true,
                    let named = try? await netease.tracks(of: item).first
                {
                    // A pasted link has only a number.
                    guard generation == ticket, !Task.isCancelled else { return }
                    metadata(named.title)
                }
                let result = try await netease.source(of: song)
                guard generation == ticket, !Task.isCancelled, let track = current else { return }
                source = YouTubeMusic.PlaybackSource(
                    audio: result.url, hls: nil, title: track.title, duration: result.duration, kbps: result.kbps,
                    sampleRate: result.sampleRate, loudness: nil, isVideo: false,
                    canSave: !result.isPreview && !result.isPaid)
                duration = result.duration
                metadata(track.title)
                startStream(result.url, start: min(position ?? 0, max(0, duration - 0.1)))
                if result.isPreview { flash("Preview. The whole song needs a NetEase VIP membership", seconds: 4) }
            } catch {
                guard generation == ticket, !Task.isCancelled, !passOver(error) else { return }
                unreachable(error)
            }
        }
    }
    // Charts mix in songs that need a membership. Moving through a list goes past them.
    private func passOver(_ error: Error) -> Bool {
        guard let failure = error as? NetEaseService.Failure, failure.concernsOneSong, let step = advancing,
            prefs.queue.loop != 2, passedOver < min(prefs.queue.tracks.count, 100) - 1
        else { return false }
        passedOver += 1
        if prefs.queue.advance(step.delta, automatic: step.automatic) {
            playAt(prefs.queue.index, keepOrder: true, advancing: step)
        } else {
            stop()
            passedOver = 0
        }
        flash("Skipped songs that NetEase can’t play for you", seconds: 4)
        return true
    }
    private func playAppleMusic(_ song: AppleMusicSong, _ track: Track, from position: Double) {
        appleMusic.begin()
        let ticket = generation
        resolution = Task { @MainActor in
            do {
                let length = try await appleMusic.prepare(track, song, at: position)
                guard generation == ticket else { return }
                duration = length ?? track.duration ?? 0
                metadata(track.title)
                if status != .paused { resumeAppleMusic() }
            } catch {
                guard generation == ticket, !Task.isCancelled else { return }
                unreachable(error)
            }
        }
    }
    private func resumeAppleMusic() {
        status = .loading
        let ticket = generation
        Task { @MainActor in
            do {
                try await appleMusic.play()
                if generation != ticket { appleMusic.silence() } else if status == .paused { appleMusic.pause() }
            } catch {
                if generation == ticket { unreachable(error) }
            }
        }
    }
    private func followAppleMusic() {
        guard appleMusic.isReady else { return }
        let position = appleMusic.position
        switch status {
        case .loading where appleMusic.isPlaying, .paused where appleMusic.isResumed: playing()
        case .playing where !appleMusic.isPlaying:
            // A finished song goes back to its start and pauses.
            if elapsed > duration - 3, position < 1 || position > duration - 1 {
                next(1, automatic: true)
            } else {
                status = .paused
            }
            return
        default: break
        }
        if status == .playing { elapsed = position }
    }
    // The system player is best at these. The decoders open every other address.
    private static let streamed: Set = [
        "mp3", "m4a", "aac", "wav", "flac", "aif", "aiff", "mp4", "m4v", "mov", "m3u8",
    ]

    private func begin(
        _ audio: Deck, _ track: Track, from position: Double?, crossfade: Bool = false, handover: AVAudioTime? = nil
    ) {
        deck = audio
        seamless = crossfade && handover != nil
        audio.startAt = handover
        duration = audio.duration
        if prefs.autoEQ, let gains = prefs.byTrack[track.location] {
            prefs.gains = gains
            prefs.eq = true
        }
        audio.configure(prefs, level: catalog.levelling(track))
        audio.node.volume = crossfade && !seamless ? 0 : gain
        audio.finished = { [weak self] in self?.next(1, automatic: true) }
        audio.titled = { [weak self, weak audio] title in
            guard let self, let audio, self.deck === audio else { return }
            self.announce(title)
        }
        audio.interrupted = { [weak self, weak audio] in
            guard let self, let audio, self.deck === audio, !audio.engine.isRunning else { return }
            do {
                try audio.restart()
                if audio.isSeekable {
                    self.seek(self.elapsed)
                } else {
                    audio.seek(self.elapsed, playing: self.status == .playing)
                }
            } catch { self.failed(error.localizedDescription) }
        }
        if audio.media?.hasPictures == true, !testing, videoWanted || opensVideo {
            showVideo(movie: true)
        }
        let waiting = status == .paused
        audio.seek(min(position ?? Double(track.youtube?.start ?? 0), max(0, duration - 0.1)), playing: !waiting)
        let known = prefs.recent.first {
            $0.youtube?.video != nil && $0.youtube?.video == track.youtube?.video
        }
        if track.title.hasPrefix("NetEase • ") {
            metadata((prefs.recent + prefs.library).first { $0.url == track.url && $0.title != track.title }?.title ?? track.title)
        } else {
            metadata(track.title.hasPrefix("YouTube • ") ? known?.title ?? track.title : track.title)
        }
        if !waiting { playing() }
        if !crossfade, advancing?.automatic != true { fadeIn(prefs.fadeStart) }
    }

    // The system player shows the pictures of a channel itself, where a radio stream only needs its sound.
    private func watchStream(_ url: URL, for track: Track, from position: Double?) {
        let isChannel = track.video == true
        startStream(url, start: position ?? 0, hls: isChannel)
        if isChannel, !testing, videoWanted || opensVideo { showVideo(movie: true) }
    }

    // Tries each address in turn. The system player is the last resort for a single one.
    private func openRemote(_ addresses: [URL], for track: Track, from position: Double? = nil) {
        guard let url = addresses.first else {
            failed("This station is not on the air.")
            return
        }
        triedDecoders = true
        let ticket = generation
        let media = MediaFile()
        opening = media
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { try media.open(url, pictures: true) }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.generation == ticket, self.opening === media else { return }
                self.opening = nil
                if case .success = result, let audio = try? Deck(nil, media) {
                    self.begin(audio, track, from: position)
                } else if addresses.count == 1, !Shoutcast.owns(track.url) {
                    self.watchStream(url, for: track, from: position)
                } else {
                    self.openRemote(Array(addresses.dropFirst()), for: track, from: position)
                }
            }
        }
    }

    func announce(_ title: String) {
        guard title != onAir else { return }
        onAir = title
        player.needsDisplay = true
        redrawLayouts()
    }
    private func resolve(_ link: YouTube, from position: Double?, saved: Bool) {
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
                startSource(result, at: min(position ?? Double(link.start), max(0, duration - 0.1)))
                if !testing, videoWanted || (showsPictures(result) && opensVideo) {
                    showVideo(movie: showsPictures(result))
                }
            } catch {
                guard generation == ticket, !Task.isCancelled else { return }
                if saved {
                    playAt(prefs.queue.index, keepOrder: true, from: position, advancing: advancing, savedOnly: true)
                    return
                }
                unreachable(error)
            }
        }
    }

    private func startSource(_ result: YouTubeMusic.PlaybackSource, at offset: Double) {
        if let url = result.audio {
            startStream(url, start: offset)
        } else if let url = result.hls {
            startStream(url, start: offset, hls: true)
        }
    }

    // A skin that shows the video itself makes the window for it unnecessary.
    private var opensVideo: Bool { prefs.closedVideo != true && !SkinTheme.current.showsVideo }
    // YouTube gives every song a video that only shows its cover, so a song gets the visualizer instead.
    func showsPictures(_ source: YouTubeMusic.PlaybackSource?) -> Bool {
        guard let source else { return usingHLS }
        guard source.hls != nil else { return false }
        return current?.video ?? source.isVideo
    }

    // A saved copy has sound only, so watching its video returns to the online stream.
    func openVideo() {
        if status == .loading, source == nil, current?.youtube != nil {
            videoWanted = true
            return
        }
        if let deck, deck.media?.hasPictures == true {
            showVideo(movie: true)
            if deck.isSeekable { seek(elapsed) }
            return
        }
        guard deck != nil, current?.video != false, let id = current?.youtube?.video else {
            showVideo(movie: showsPictures(source))
            return
        }
        let ticket = generation
        resolution?.cancel()
        resolution = Task { @MainActor in
            let result = try? await music.source(id)
            guard generation == ticket, !Task.isCancelled, !video.isVisible else { return }
            if let result, showsPictures(result) {
                let position = elapsed
                outgoing?.stop()
                outgoing = nil
                deck?.stop()
                deck = nil
                source = result
                startSource(result, at: position)
            }
            showVideo(movie: showsPictures(source))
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
        streamTitles = nil
        streamSamples = nil
        try? FileManager.default.removeItem(at: AudioFeed.folder)
    }

    func startStream(_ url: URL, start: Double = 0, hls: Bool = false) {
        detachStream()
        spectrum.reset()
        if status != .paused { status = .loading }
        usingHLS = hls
        elapsed = start
        if !hls, source != nil, current?.netease == nil {
            // A default mix can deliver only silence on fragmented AAC. Bind
            // the EQ and analyzer to the asset's actual audio track.
            preparing = Task { @MainActor in
                var file: URL?
                do {
                    file = try await AudioFeed.file(of: url)
                } catch is AudioFeed.Refused {
                    if let video = current?.youtube?.video, let fresh = try? await music.freshSource(video),
                        !Task.isCancelled
                    {
                        source = fresh
                        if let audio = fresh.audio { file = try? await AudioFeed.file(of: audio) }
                    }
                } catch {}
                let asset = file.map { AVURLAsset(url: $0) }
                let audio = try? await asset?.loadTracks(withMediaType: .audio).first
                guard !Task.isCancelled else { return }
                if let asset, let audio {
                    installStream(asset, audio: audio)
                } else if let fallback = source?.hls {
                    startStream(fallback, start: elapsed, hls: true)
                } else {
                    failed("Could not load the YouTube audio track.")
                }
            }
        } else {
            let asset = AVURLAsset(
                url: url,
                options: source != nil
                    ? [AVURLAssetHTTPUserAgentKey: YouTubeMusic.agent]
                    : InternetTV.headers[url].map { ["AVURLAssetHTTPHeaderFieldsKey": $0] })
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
        if source == nil {
            let titles = StreamTitles { [weak self] in self?.announce($0) }
            let output = AVPlayerItemMetadataOutput(identifiers: [AVMetadataIdentifier.icyMetadataStreamTitle.rawValue])
            output.setDelegate(titles, queue: .main)
            item.add(output)
            streamTitles = titles
        }
        let p = AVPlayer(playerItem: item)
        p.audioOutputDeviceUniqueID = AudioOutput.present?.uid
        stream = p
        setStreamVolume(streamGain)
        if advancing?.automatic != true { fadeIn(prefs.fadeStart) }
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
    private func unreachable(_ error: Error?) {
        if stream != nil, let track = current, track.youtube != nil, offline.file(for: track) != nil {
            playAt(prefs.queue.index, keepOrder: true, from: elapsed, advancing: advancing, savedOnly: true)
            flash("Video unavailable")
            return
        }
        guard let step = advancing, Self.isConnectionFailure(error) else {
            failed(error?.localizedDescription ?? "The stream is unavailable.")
            return
        }
        var queue = prefs.queue
        for _ in queue.tracks.indices {
            guard queue.advance(step.delta, automatic: step.automatic), let track = queue.current else { break }
            if offline.file(for: track) != nil {
                prefs.queue = queue
                playAt(queue.index, keepOrder: true)
                return
            }
        }
        failed("There is no internet connection, and no other song here is saved offline.")
    }
    private static func isConnectionFailure(_ error: Error?) -> Bool {
        guard let error = error as NSError? else { return false }
        return [NSURLErrorDomain, NSPOSIXErrorDomain].contains(error.domain)
            || isConnectionFailure(error.userInfo[NSUnderlyingErrorKey] as? Error)
    }
    func failed(_ error: String) {
        stop()
        passedOver = 0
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
        case .paused where restored:
            playAt(prefs.queue.index, keepOrder: true, from: elapsed)
        case .paused where deck?.isLive == true:
            playAt(prefs.queue.index, keepOrder: true)
        case .paused:
            deck?.play()
            outgoing?.play()
            stream?.play()
            if appleMusic.isReady {
                resumeAppleMusic()
                return
            }
            if deck != nil { playing() } else { status = stream == nil ? .loading : .playing }
            if fadeLevel < 1 { ramp(to: 1) }
        case .playing, .loading:
            fadeOut(prefs.fadePause) {
                self.deck?.pause()
                self.outgoing?.pause()
                self.stream?.pause()
                self.appleMusic.pause()
                self.status = .paused
                self.spectrum.reset()
                self.scope.needsDisplay = true
            }
        case .stopped: break
        }
    }
    func fadeStop() {
        guard status == .playing, !appleMusic.isStreaming else {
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
            self.setStreamVolume(level)
            if step <= 0 {
                timer.invalidate()
                self.stop()
            }
        }
    }
    // Podcasts continue from where they were left, even after other songs.
    func rememberPosition() {
        guard let track = playingTrack, duration > 0, catalog.podcast(owning: track) != nil else { return }
        let position = elapsed > 15 && elapsed < duration - 30 ? elapsed : nil
        catalog.update(track) { $0.position = position }
    }
    func stop(keepTail: Bool = false) {
        rememberPosition()
        playingTrack = nil
        mediaKeys.cancelScan()
        fadeTimer?.invalidate()
        fadeTimer = nil
        settleFade()
        generation += 1
        if !keepTail {
            outgoing?.stop()
            outgoing = nil
            seamless = false
        }
        deck?.stop()
        deck = nil
        resolution?.cancel()
        resolution = nil
        source = nil
        opening?.cancel()
        opening = nil
        triedDecoders = false
        onAir = nil
        videoWanted = false
        usingHLS = false
        detachStream()
        pictures.release()
        appleMusic.stop()
        if video.contentView is VideoView { hideVideo() }
        spectrum.reset()
        scope.needsDisplay = true
        status = .stopped
        elapsed = 0
        duration = 0
        counted = false
        stopAfter = false
        restored = false
        advancing = nil
        lastIdleTitle = nil
        player.needsDisplay = true
    }
    func next(_ delta: Int, automatic: Bool = false, crossfade: Bool = false) {
        if !automatic { prepareTransport() }
        if automatic && stopAfter {
            stop()
            return
        }
        if automatic && prefs.manualAdvance == true && prefs.queue.loop != 2 {
            let more = prefs.queue.advance(1, automatic: true)
            stop()
            if more { playlist.reveal(prefs.queue.index) }
            refresh()
            return
        }
        if prefs.queue.advance(delta, automatic: automatic) {
            playAt(
                prefs.queue.index, keepOrder: true, crossfade: crossfade, advancing: (delta, automatic))
        } else {
            stop()
        }
    }
    func seek(_ time: Double) {
        guard duration > 0, time.isFinite, deck?.isSeekable != false else { return }
        let value = min(duration, max(time, 0))
        outgoing?.stop()
        outgoing = nil
        seamless = false
        applyVolume()
        deck?.seek(value, playing: status == .playing)
        streamSamples?.clear()
        spectrum.reset()
        scope.needsDisplay = true
        stream?.seek(
            to: CMTime(seconds: value, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero
        )
        appleMusic.seek(value)
        elapsed = value
        if status == .playing { fadeIn(prefs.fadeSeek) }
        mediaKeys.update(afterSeek: true)
    }
    func tick() {
        linkWindows()
        refreshSkin()
        if let d = deck, status == .playing {
            elapsed = d.elapsed
            if seamless, let other = outgoing {
                if elapsed > 0.5 {
                    other.stop()
                    outgoing = nil
                    seamless = false
                }
            } else if let other = outgoing {
                let factor = min(1, Float(elapsed) / Float(prefs.fadeSeconds))
                d.node.volume = gain * factor
                other.node.volume = gain * (1 - factor)
                if factor >= 1 {
                    other.stop()
                    outgoing = nil
                }
            } else if fadeTimer == nil && prefs.crossfade && !stopAfter && prefs.manualAdvance != true
                && duration > Double(prefs.fadeSeconds)
                && duration - elapsed <= Double(prefs.fadeSeconds)
            {
                var nextQueue = prefs.queue
                if nextQueue.advance(1, automatic: true), let track = nextQueue.current,
                    offline.file(for: track) != nil
                {
                    prefs.queue = nextQueue
                    playAt(nextQueue.index, keepOrder: true, crossfade: true)
                }
            } else {
                fadeTail()
                joinNext(after: d)
            }
        }
        if let p = stream {
            if p.currentItem?.status == .failed || p.status == .failed {
                if !usingHLS, let hls = source?.hls {
                    startStream(hls, start: elapsed, hls: true)
                } else if source == nil, !triedDecoders, let track = current, track.youtube == nil,
                    !Self.isConnectionFailure(p.currentItem?.error)
                {
                    let position = elapsed
                    detachStream()
                    openRemote([track.url], for: track, from: position)
                } else if current?.netease != nil, -renewedAt.timeIntervalSinceNow > 60 {
                    // The address of the sound lasts for 20 minutes, which a long pause can outlive.
                    renewedAt = Date()
                    if status == .paused {
                        detachStream()
                        restored = true
                    } else {
                        playAt(prefs.queue.index, keepOrder: true, from: elapsed, advancing: advancing)
                    }
                } else {
                    unreachable(p.currentItem?.error)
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
        if appleMusic.isStreaming { followAppleMusic() }
        pictures.tick()
        visuals.tick()
        mediaKeys.update()
        lyrics.update()
        let title = messageUntil > Date() ? message : nowPlaying ?? ""
        let scrolling = prefs.scrollTitle && player.tickerOverflows
        if status == .stopped && lastIdleTitle == title && !scrolling {
            return
        }
        let moving = status == .playing && (prefs.visual != 2 || deck != nil)
        if prefs.visual != 2 || visualsRunning {
            let active =
                status == .playing && !appleMusic.isStreaming
                && (stream == nil || stream?.timeControlStatus == .playing)
            if active {
                spectrum.fall = Settings.barFalls[prefs.barFall ?? 2]
                spectrum.peakFall = Settings.peakFalls[prefs.peakFall ?? 2]
                spectrum.isDetailed = visualsRunning || prefs.thinBands == true
                let mix = outgoing == nil ? 1 : seamless ? (elapsed > 0 ? 1 : 0) : min(1, max(0, Float(elapsed) / Float(prefs.fadeSeconds)))
                spectrum.update(
                    input: deck?.samples ?? streamSamples, at: stream == nil ? nil : elapsed,
                    outgoing: outgoing?.samples, mix: mix, step: min(0.1, CACurrentMediaTime() - measuredAt))
                measuredAt = CACurrentMediaTime()
            } else if spectrum.measured {
                spectrum.reset()
                redrawLayouts()
            }
        }
        let interval = moving ? 0.0 : (scrolling || lyrics.showing ? 0.04 : 0.35)
        guard -lastDisplayTime.timeIntervalSinceNow >= interval else { return }
        lastDisplayTime = Date()
        lastIdleTitle = status == .stopped ? title : nil
        // Leave static hardware alone during analyzer and ticker updates.
        if player.shaded {
            if !player.shadeDisplay.isEmpty {
                player.setNeedsDisplay(player.shadeDisplay.insetBy(dx: -2, dy: -1))
            }
        } else if player.skinPlan == nil {
            player.setNeedsDisplay(R(14, 57, player.w - 71, 62))
            player.setNeedsDisplay(R(8, 130, player.w - 120, 18))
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
        deck?.configure(prefs, level: current.map(catalog.levelling) ?? 0)
        outgoing?.configure(prefs)
        setStreamVolume(streamGain)
        player.needsDisplay = true
    }
    func reportEQ(_ message: String) {
        if appleMusic.isStreaming {
            flash("Apple Music, EQ unavailable")
        } else if stream != nil && streamSamples?.equalizer.available != true {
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

final class StreamTitles: NSObject, AVPlayerItemMetadataOutputPushDelegate {
    private let found: (String) -> Void
    init(_ found: @escaping (String) -> Void) { self.found = found }
    func metadataOutput(
        _ output: AVPlayerItemMetadataOutput, didOutputTimedMetadataGroups groups: [AVTimedMetadataGroup],
        from track: AVPlayerItemTrack?
    ) {
        guard let item = groups.last?.items.last else { return }
        Task { @MainActor in
            guard let text = try? await item.load(.stringValue) else { return }
            let title = text.components(separatedBy: .controlCharacters).joined(separator: " ")
                .trimmingCharacters(in: .whitespaces)
            if !title.isEmpty { found(String(title.prefix(300))) }
        }
    }
}
