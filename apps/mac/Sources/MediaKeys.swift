import AVFoundation
import AppKit
import Carbon
import MediaPlayer

/// System media commands can arrive with no key window, including during text entry.
/// Register once for the player, irrespective of which audio engine owns the track.
final class MediaKeys {
    enum Command {
        case play, pause, toggle, stop, previous, next
        case seek(Double)
        case scan(Double)
        case endScan
    }

    private var targets = [(MPRemoteCommand, Any)]()
    private var scanTimer: Timer?
    private var published: Snapshot?
    private var cover: (song: String, image: NSImage?)?

    func connect() {
        guard targets.isEmpty else { return }
        let center = MPRemoteCommandCenter.shared()
        func bind(_ remote: MPRemoteCommand, _ decode: @escaping (MPRemoteCommandEvent) -> Command?) {
            remote.isEnabled = true
            let token = remote.addTarget { [weak self] event in
                guard let self, let command = decode(event) else { return .commandFailed }
                if Thread.isMainThread { return self.handle(command) }
                // Do not block a MediaPlayer worker while AppKit updates Now Playing.
                DispatchQueue.main.async { self.handle(command) }
                return .success
            }
            targets.append((remote, token))
        }
        bind(center.playCommand) { _ in .play }
        bind(center.pauseCommand) { _ in .pause }
        bind(center.togglePlayPauseCommand) { _ in .toggle }
        bind(center.stopCommand) { _ in .stop }
        bind(center.previousTrackCommand) { _ in .previous }
        bind(center.nextTrackCommand) { _ in .next }
        bind(center.changePlaybackPositionCommand) {
            ($0 as? MPChangePlaybackPositionCommandEvent).map { .seek($0.positionTime) }
        }
        for (remote, step) in [(center.seekBackwardCommand, -5.0), (center.seekForwardCommand, 5.0)] {
            bind(remote) {
                guard let event = $0 as? MPSeekCommandEvent else { return nil }
                return event.type == .beginSeeking ? .scan(step) : .endScan
            }
        }
        enableSeeking(false)
    }

    private func enableSeeking(_ enabled: Bool) {
        let center = MPRemoteCommandCenter.shared()
        center.seekBackwardCommand.isEnabled = enabled
        center.seekForwardCommand.isEnabled = enabled
        center.changePlaybackPositionCommand.isEnabled = enabled
    }

    func disconnect() {
        cancelScan()
        guard !targets.isEmpty else { return }
        for (remote, token) in targets { remote.removeTarget(token) }
        targets.removeAll()
        clear()
    }

    private func clear() {
        guard published != nil else { return }
        MPNowPlayingInfoCenter.default().playbackState = .stopped
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        published = nil
        cover = nil
    }

    func cancelScan() {
        scanTimer?.invalidate()
        scanTimer = nil
    }

    @discardableResult
    func handle(_ command: Command) -> MPRemoteCommandHandlerStatus {
        cancelScan()
        switch command {
        case .endScan: return .success
        case .play, .toggle, .previous, .next:
            if app.current == nil { app.prepareTransport() }
        default: break
        }
        guard app.current != nil else { return .noActionableNowPlayingItem }
        switch command {
        case .play:
            if app.status == .paused || app.status == .stopped { app.play() }
        case .pause:
            if app.status == .playing || app.status == .loading { app.pause() }
        case .toggle: app.playPause()
        case .stop: app.stop()
        case .previous: app.next(-1)
        case .next: app.next(1)
        case .seek(let position):
            guard app.duration > 0, position.isFinite else { return .commandFailed }
            app.seek(position)
        case .scan(let step):
            guard app.duration > 0 else { return .commandFailed }
            app.seek(app.elapsed + step)
            let timer = Timer(timeInterval: 0.35, repeats: true) { timer in
                if app.elapsed + step <= 0 || app.elapsed + step >= app.duration { timer.invalidate() }
                app.seek(app.elapsed + step)
            }
            scanTimer = timer
            RunLoop.main.add(timer, forMode: .common)
        case .endScan: break
        }
        return .success
    }

    // When macOS delivers regular function keys, handle those locally. Hardware
    // volume, mute, brightness and other system events stay with macOS.
    func functionKey(_ event: NSEvent) -> Bool {
        guard event.modifierFlags.intersection([.control, .option, .command, .shift]).isEmpty
        else { return false }
        switch Int(event.keyCode) {
        case kVK_F7: if !event.isARepeat { handle(.previous) }
        case kVK_F8: if !event.isARepeat { handle(.toggle) }
        case kVK_F9: if !event.isARepeat { handle(.next) }
        case kVK_F10: if !event.isARepeat { app.action("mute") }
        case kVK_F11: app.changeVolume(app.prefs.volume - 5)
        case kVK_F12: app.changeVolume(app.prefs.volume + 5)
        default: return false
        }
        return true
    }

    // The system interpolates elapsed time. Only republish when something
    // changes, or after an explicit seek.
    private struct Snapshot: Equatable {
        let title, artist, album: String
        let cover: NSImage?
        let index, count, generation: Int
        let duration: Double
        let status: Playback
        let advancing: Bool
    }
    // A station's own name goes where the album would, below the song it announces.
    private func labels(_ track: Track) -> (title: String, artist: String, album: String) {
        if app.onAir != nil {
            let (artist, title) = app.artistAndTitle
            return (title, artist, track.title)
        }
        let tags = app.catalog.tags(track)
        return (tags[.title].isEmpty ? track.title : tags[.title], tags[.artist], tags[.album])
    }
    // Ask for the cover once a song, because a file without one would be read again and again. Keep it here,
    // because the system empties the catalog's cache when it likes.
    private func picture(_ track: Track) -> NSImage? {
        if cover?.song != track.location { cover = (track.location, app.catalog.art(track)) }
        if let image = app.catalog.loadedArt(track) { cover?.image = image }
        return cover?.image
    }
    func forgetCover(_ track: Track) { if cover?.song == track.location { cover = nil } }
    func update(afterSeek: Bool = false) {
        guard !targets.isEmpty else { return }
        guard let track = app.current, app.status != .stopped || published != nil else {
            if published != nil { enableSeeking(false) }
            clear()
            return
        }
        let advancing =
            app.status == .playing && (app.stream == nil || app.stream?.timeControlStatus == .playing)
        let labels = labels(track)
        let state = Snapshot(
            title: labels.title, artist: labels.artist, album: labels.album, cover: picture(track),
            index: app.prefs.queue.index, count: app.prefs.queue.tracks.count,
            generation: app.generation, duration: app.duration, status: app.status, advancing: advancing)
        guard afterSeek || state != published else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: state.title,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: app.elapsed,
            MPNowPlayingInfoPropertyPlaybackRate: advancing ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyPlaybackQueueIndex: state.index,
            MPNowPlayingInfoPropertyPlaybackQueueCount: state.count,
        ]
        if !state.artist.isEmpty { info[MPMediaItemPropertyArtist] = state.artist }
        if !state.album.isEmpty { info[MPMediaItemPropertyAlbumTitle] = state.album }
        if let image = state.cover {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
        }
        if state.duration > 0 { info[MPMediaItemPropertyPlaybackDuration] = state.duration }
        if ((published?.duration ?? 0) > 0) != (state.duration > 0) { enableSeeking(state.duration > 0) }
        published = state
        let center = MPNowPlayingInfoCenter.default()
        center.nowPlayingInfo = info
        switch app.status {
        case .stopped: center.playbackState = .stopped
        case .paused: center.playbackState = .paused
        case .playing, .loading: center.playbackState = .playing
        }
    }
}
