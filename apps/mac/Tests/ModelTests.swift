import Foundation

@main struct ModelTests {
    static func main() throws {
        let id = "jNQXAC9IVRw"
        for url in [
            "https://music.youtube.com/watch?v=" + id, "https://youtu.be/" + id,
            "https://youtube.com/shorts/" + id, "https://www.youtube-nocookie.com/embed/" + id,
        ] {
            precondition(Track.link(url)?.youtube?.video == id)
        }
        precondition(Track.link("https://youtu.be/" + id + "?t=2m13s")?.youtube?.start == 133)
        precondition(Track.link("https://www.youtube.com/playlist?list=PLabc")?.youtube?.list == "PLabc")
        precondition(Track.link("https://www.youtube.com/watch?v=bad") == nil)
        precondition(Track.link("https://notyoutube.com/watch?v=" + id)?.youtube == nil)
        precondition(Track.link("javascript:alert(1)") == nil)
        for address in [
            "https://music.163.com/#/song?id=5257138", "https://music.163.com/song?id=5257138&uct2=x", "music.163.com/song/5257138/",
            "https://y.music.163.com/m/song?app_version=9&id=5257138", "http://music.163.com/song/media/outer/url?id=5257138.mp3",
        ] {
            let song = Track.link(address)
            precondition(song?.netease == NetEase(.song, 5_257_138), address)
            precondition(song?.location == "https://music.163.com/song?id=5257138" && song?.title == "NetEase • 5257138")
        }
        for address in [
            "https://music.163.com/#/playlist?id=3778678", "https://music.163.com/#/discover/toplist?id=3778678",
            "https://music.163.com/#/my/m/music/playlist?id=3778678", "https://y.music.163.com/m/playlist?id=3778678",
        ] { precondition(Track.link(address)?.netease == NetEase(.playlist, 3_778_678), address) }
        precondition(Track.link("https://music.163.com/#/album?id=1582613")?.netease?.kind == .album)
        for address in ["https://music.163.com/", "https://music.163.com/#/song?id=x", "https://music.163.com/#/user/home?id=1"] {
            precondition(Track.link(address) == nil, address)
        }
        precondition(Track.link("https://music.163.com.example.org/song?id=1")?.netease == nil)
        let local = URL(fileURLWithPath: "/tmp/playlist.m3u8")
        let tracks = Playlist.parse(
            "#EXTM3U\n#EXTINF:-1,Test\nAudio file.aiff\nhttps://youtu.be/" + id, relativeTo: local)
        precondition(
            tracks.count == 2 && tracks[0].title == "Test" && tracks[0].url.path == "/tmp/Audio file.aiff")
        precondition(Playlist.parse(Playlist.write(tracks), relativeTo: local) == tracks)
        let timed = Playlist.parse("#EXTM3U\n#EXTINF:171,November\ntrack.wav\nnext.wav", relativeTo: local)
        precondition(timed.first?.duration == 171 && timed.last?.duration == nil && trackTime(171) == "2:51")
        precondition(Playlist.parse(Playlist.write(timed), relativeTo: local) == timed)
        let pls = URL(string: "https://example.org/radio.pls")!
        let stream = Playlist.parse(
            "[playlist]\nFile1=radio\nTitle1=Station\nLength1=185\nFile2=file:///private/test.mp3",
            relativeTo: pls)
        precondition(
            stream.count == 1 && stream.first?.duration == 185 && stream[0].title == "Station"
                && stream[0].url.absoluteString == "https://example.org/radio")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let ansi = folder.appendingPathComponent("ansi.m3u")
        try "#EXTM3U\r\n#EXTINF:10,Beyonc\u{e9}\r\nMusic\\Beyonc\u{e9}.mp3\r\n".data(using: .windowsCP1252)!
            .write(to: ansi)
        let imported = Playlist.read(ansi)
        precondition(imported.map(\.title) == ["Beyonc\u{e9}"])
        precondition(imported[0].url.path.hasSuffix("/Music/Beyonc\u{e9}.mp3"))
        precondition(Playlist.read(folder.appendingPathComponent("cover.jpg")).isEmpty)
        precondition(Playlist.read(folder.appendingPathComponent("song.MP3")).count == 1)
        var q = Queue()
        precondition(!q.advance(1))
        q.tracks = tracks
        precondition(q.advance(1) && q.index == 1)
        precondition(!q.advance(1, automatic: true))
        q.loop = 1
        precondition(q.advance(1, automatic: true) && q.index == 0)
        q.loop = 2
        precondition(q.advance(1, automatic: true) && q.index == 0)
        q.tracks = (1...10).map { Track(URL(fileURLWithPath: "/tmp/\($0).wav")) }
        q.shuffle = true
        q.loop = 0
        q.select(5)
        var played = [q.index]
        while q.advance(1, automatic: true) { played.append(q.index) }
        precondition(played.count == 10 && Set(played).count == 10)
        for index in played.dropLast().reversed() { precondition(q.advance(-1) && q.index == index) }
        var prefs = Settings()
        precondition(prefs.scale == 1)
        precondition(Settings.scales == [1, 1.25, 1.5, 2])
        for (versions, oldScale, expected) in [
            ([nil, 2], 1.0, 1.0), ([nil, 2], 1.25, 1.25), ([nil, 2], 1.5, 1.5), ([nil, 2], 2.0, 2.0),
            ([3], 1.25, 1.0), ([3], 1.5625, 1.25), ([3], 1.875, 1.5), ([3], 2.5, 2.0),
        ] as [([Int?], Double, Double)] {
            prefs.scale = oldScale
            var legacy = try JSONSerialization.jsonObject(with: JSONEncoder().encode(prefs)) as! [String: Any]
            for version in versions {
                legacy["scaleDefaultsVersion"] = version
                var migrated = try JSONDecoder().decode(
                    Settings.self, from: JSONSerialization.data(withJSONObject: legacy))
                migrated.migratePlayerScale()
                precondition(migrated.scale == expected)
            }
        }
        for scale in Settings.scales {
            prefs.scale = scale
            var saved = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(prefs))
            saved.migratePlayerScale()
            precondition(saved.scale == scale)
        }
        prefs.frames = ["winamp": "old", "Video": "video"]
        prefs.migrateMainWindowTitle()
        precondition(prefs.frames == ["Winamp": "old", "Video": "video"])
        prefs.frames["WinAmp-mac"] = "stale"
        prefs.migrateMainWindowTitle()
        precondition(prefs.frames == ["Winamp": "old", "Video": "video"])
        prefs.queue = q
        prefs.bookmarks = tracks
        prefs.volume = 36
        let copy = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(prefs))
        precondition(copy.volume == 36 && copy.queue.index == 5 && copy.bookmarks == tracks)
        let music = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: music, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: music) }
        try Data().write(to: music.appendingPathComponent("disc.flac"))
        let sheet = music.appendingPathComponent("disc.cue")
        try Data(
            """
            PERFORMER "Band"
            FILE "disc.wav" WAVE
              TRACK 01 AUDIO
                TITLE "One"
                INDEX 01 00:00:00
              TRACK 02 AUDIO
                TITLE "Two"
                INDEX 01 01:02:15
            """.utf8
        ).write(to: sheet)
        let disc = Playlist.read(sheet)
        precondition(disc.map(\.title) == ["Band - One", "Band - Two"])
        precondition(disc[0].url.range?.end == 62.2 && disc[1].url.range?.start == 62.2 && disc[1].url.range?.end == nil)
        precondition(disc[1].url.whole.path == music.appendingPathComponent("disc.flac").path)
        precondition(Playlist.read(music).map(\.title) == disc.map(\.title))
        let shared = Playlist.parse(
            "<playlist><trackList><track><location>https://a.example/b.mp3</location><creator>A</creator><title>B</title></track></trackList></playlist>",
            relativeTo: music.appendingPathComponent("list.xspf"))
        precondition(shared.map(\.title) == ["A - B"] && shared[0].location == "https://a.example/b.mp3")
        print("Model checks passed")
    }
}
