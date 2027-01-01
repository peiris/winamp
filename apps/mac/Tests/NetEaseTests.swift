import Foundation

// Answers every request from a list of saved replies, so these checks need no connection.
final class Replies {
    var waiting: [String]
    var asked: [(path: String, form: [String: String], cookie: String?)] = []
    init(_ waiting: [String]) { self.waiting = waiting }
    func service(cookie: String = "") -> NetEaseService {
        NetEaseService(cookie: cookie) { request in
            var form = URLComponents()
            form.percentEncodedQuery = String(decoding: request.httpBody ?? Data(), as: UTF8.self)
            let fields = (form.queryItems ?? []).map { ($0.name, $0.value ?? "") }
            self.asked.append((request.url!.path, Dictionary(uniqueKeysWithValues: fields), request.value(forHTTPHeaderField: "Cookie")))
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (Data(self.waiting.removeFirst().utf8), response)
        }
    }
}

@main struct NetEaseTests {
    static func song(_ id: Int, _ name: String = "屋顶") -> String {
        """
        {"id":\(id),"name":"\(name)","dt":319039,"fee":8,"ar":[{"id":1,"name":"周杰伦"},{"id":2,"name":"温岚"},{"id":0,"name":null}],
        "al":{"id":3,"name":"有点野","picUrl":"http://p2.music.126.net/a==/1.jpg"}}
        """
    }
    static func failure(_ reply: String) async -> NetEaseService.Failure? {
        do { _ = try await Replies([reply]).service().source(of: 1) } catch { return error as? NetEaseService.Failure }
        return nil
    }
    static func main() async throws {
        let search = Replies([#"{"code":200,"result":{"songCount":120,"songs":[\#(song(5))]}}"#, #"{"code":200,"result":{"songCount":0}}"#])
        let found = try await search.service().search("Q&A + 周杰伦", from: 50)
        precondition(search.asked[0].path == "/api/cloudsearch/pc" && search.asked[0].cookie == nil)
        precondition(search.asked[0].form["s"] == "Q&A + 周杰伦" && search.asked[0].form["offset"] == "50")
        let track = found.songs[0].track
        precondition(found.count == 120 && track.title == "周杰伦, 温岚 - 屋顶" && track.album == "有点野" && track.duration == 319.039)
        precondition(track.location == "https://music.163.com/song?id=5")
        precondition(found.songs[0].cover?.absoluteString == "https://p2.music.126.net/a==/1.jpg?param=600y600")
        let nothing = try await search.service().search("zz")
        precondition(nothing.songs.isEmpty && nothing.count == 0)

        // The reply describes song 2 only. The others follow in the order of the playlist, without the one that is gone.
        let order = [1, 2, 3, 2].map { #"{"id":\#($0)}"# }.joined(separator: ",")
        let list = Replies([
            #"{"code":200,"playlist":{"tracks":[\#(song(2, "b"))],"trackIds":[\#(order)]}}"#, #"{"code":200,"songs":[\#(song(1, "a"))]}"#,
        ])
        let songs = try await list.service().songs(of: NetEase(.playlist, 9))
        precondition(songs.map(\.track.netease?.id) == [1, 2, 2])
        precondition(list.asked[1].form["c"] == #"[{"id":1},{"id":3}]"#)
        let many = (1...450).map { #"{"id":\#($0)}"# }.joined(separator: ",")
        let long = Replies([#"{"code":200,"playlist":{"tracks":[],"trackIds":[\#(many)]}}"#] + Array(repeating: #"{"code":200,"songs":[]}"#, count: 3))
        _ = try await long.service().songs(of: NetEase(.playlist, 9))
        precondition(long.asked.count == 4 && long.waiting.isEmpty)

        let sound = Replies([
            #"{"code":200,"data":[{"url":"http://m7.music.126.net/a.mp3?x=1","br":320001,"sr":44100,"time":319039,"fee":8,"code":200}]}"#
        ])
        let source = try await sound.service(cookie: "secret").source(of: 5)
        precondition(source.url.absoluteString == "https://m7.music.126.net/a.mp3?x=1" && source.duration == 319.039)
        precondition(source.kbps == 320 && source.sampleRate == 44100 && !source.isPreview && !source.isPaid)
        precondition(sound.asked[0].cookie == "MUSIC_U=secret; os=pc" && sound.asked[0].form["ids"] == "[5]")
        let clip = try await Replies([
            #"{"code":200,"data":[{"url":"http://m7.music.126.net/a.mp3","time":30000,"fee":1,"freeTrialInfo":{"start":60,"end":90}}]}"#
        ]).service().source(of: 5)
        precondition(clip.isPreview && clip.isPaid && clip.duration == 30)
        let locked = await failure(#"{"code":200,"data":[{"url":null,"code":-110,"fee":1}]}"#)
        let sold = await failure(#"{"code":200,"data":[{"url":null,"code":-110,"fee":4}]}"#)
        let foreign = await failure(#"{"code":200,"data":[{"url":null,"code":404,"fee":0}]}"#)
        precondition(locked == .membership && sold == .purchase && foreign == .unlicensed)
        // A refusal of the whole request must not skip through the playlist.
        let gone = await failure(#"{"code":"404","message":"歌单不存在"}"#), blocked = await failure(#"{"code":-460}"#), page = await failure("<html>")
        precondition(gone?.concernsOneSong == false && blocked?.concernsOneSong == false && page?.concernsOneSong == false)

        let person = try await Replies([#"{"code":200,"account":{"id":7},"profile":{"userId":7,"nickname":"听众"}}"#]).service().account()
        precondition(person?.id == 7 && person?.name == "听众")
        let nobody = try await Replies([#"{"code":200,"account":null,"profile":null}"#]).service().account()
        precondition(nobody == nil)
        let lists = Replies([
            #"{"code":200,"more":true,"playlist":[{"id":1,"name":"听众喜欢的音乐","specialType":5},{"id":2,"name":" 跑步 ","specialType":0}]}"#,
            #"{"code":200,"more":false,"playlist":[{"id":3,"name":"","specialType":0}]}"#,
        ])
        let named = try await lists.service().lists(of: 7)
        precondition(named.map(\.name) == ["Liked Songs", "跑步", "Untitled Playlist"] && lists.asked[1].form["offset"] == "100")

        let words = try await Replies([#"{"code":200,"lrc":{"lyric":"[00:01.00]半夜睡不着"}}"#, ]).service().lyrics(of: 5)
        let silence = try await Replies([#"{"code":200,"nolyric":true}"#]).service().lyrics(of: 5)
        precondition(words == "[00:01.00]半夜睡不着" && silence.isEmpty)
        print("NetEase checks passed")
    }
}
