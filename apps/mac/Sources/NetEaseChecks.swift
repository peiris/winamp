#if CHECKS
    import AppKit
    import WebKit

    extension App {
        // Uses the real service, the real lockdown and empty settings. scripts/check_netease.py starts it.
        func checkNetEase() {
            setbuf(stdout, nil)
            _ = Task { @MainActor in
                @MainActor func wait(_ description: String, seconds: Double = 20, for ready: @MainActor () -> Bool) async {
                    let end = Date().addingTimeInterval(seconds)
                    while Date() < end {
                        if ready() { return }
                        try? await Task.sleep(for: .milliseconds(50))
                    }
                    print("Timed out waiting for", description, status, elapsed, duration, message, library.rows.count)
                    exit(1)
                }
                let store = WKWebsiteDataStore(forIdentifier: NetEaseMusic.storage)
                if CommandLine.arguments.contains("--relaunched") {
                    let kept = await store.httpCookieStore.allCookies().first { $0.name == "MUSIC_U" }
                    precondition(kept?.value == "not-a-real-session", "The sign-in cookie did not outlast the player")
                    print("The sign-in cookie outlasts the player")
                    exit(0)
                }
                let home = getpwuid(getuid()).map { String(cString: $0.pointee.pw_dir) }
                precondition(NSHomeDirectory() != home, "Run this through scripts/check_netease.py")
                prefs.muted = true
                applyVolume()
                lib.resize(NSSize(width: 957.5, height: 419))

                precondition(library.collapsed.contains(NetEaseMusic.section))
                action("searchNetEase")
                precondition(library.section == NetEaseMusic.section && library.search.currentEditor() != nil)
                precondition(!library.collapsed.contains(NetEaseMusic.section) && library.isDirectory && library.rows.isEmpty)
                capture(library, "netease-start")
                @MainActor func find(_ text: String) async {
                    action("searchNetEase")
                    let field = library.search.currentEditor() as! NSTextView
                    field.selectAll(nil)
                    field.insertText(text, replacementRange: field.selectedRange())
                    field.doCommand(by: #selector(NSResponder.insertNewline(_:)))
                    await wait("search for " + text) { !library.rows.isEmpty }
                }
                await find("周杰伦")
                precondition(library.rows.allSatisfy { $0.netease?.kind == .song && $0.duration != nil })
                print("Search found", library.rows.count, "songs, first", library.rows[0].title)
                let page = library.rows.count
                library.offset = library.maxOffset
                await wait("more results") { library.rows.count > page }
                precondition(Set(library.rows.map(\.url)).count == library.rows.count)
                print("Scrolling loaded", library.rows.count, "songs")
                library.offset = 0
                await find("周杰伦 屋顶")

                let free = library.rows.firstIndex { $0.netease?.id == 5_257_138 } ?? 0
                library.reveal(free)
                capture(library, "netease-results")
                library.perform("playSelection")
                precondition(prefs.queue.index == free && prefs.queue.tracks.count == library.rows.count)
                let began = Date()
                await wait("playback") { status == .playing && elapsed > 1 && spectrum.levels.max()! > 0 }
                print("Playing", current!.title, "after", String(format: "%.1f s", -began.timeIntervalSinceNow - elapsed), source!.kbps ?? 0, "kbps")
                precondition(stream != nil && !usingHLS && abs(duration - (current!.duration ?? 0)) < 2)
                precondition(streamSamples?.equalizer.available == true && spectrum.measured, "The equalizer and analyzer need samples")
                capture(player, "netease-playing")
                seek(duration / 2)
                await wait("seek") { status == .playing && elapsed > duration / 2 + 0.5 }
                print("Seek, equalizer and analyzer passed")
                let song = current!
                await wait("offline copy") { offline.file(for: song) != nil }
                await wait("cover") { catalog.art(song) != nil }
                lyrics.toggle()
                await wait("lyrics") { lyrics.showing && lyrics.lines.count > 10 }
                print("Offline copy, cover and", lyrics.lines.count, "lines of lyrics arrived")
                playAt(prefs.queue.index)
                precondition(deck != nil && stream == nil, "The saved copy must play without the connection")

                library.choose("netease:3778678")
                await wait("chart") { library.rows.count > 100 }
                library.treeOffset = 0
                capture(library, "netease-chart")
                let open = library.sidebarLines
                precondition(open.filter { $0.level == 2 }.map(\.id) == netease.items.map(\.id))
                press(library, "fold:" + NetEaseMusic.section)
                precondition(library.sidebarLines.count == open.count - netease.items.count)
                capture(library, "netease-folded")
                precondition(library.section == "netease:3778678" && library.sectionName == "Hot Songs")
                press(library, "fold:" + NetEaseMusic.section)
                precondition(library.sidebarLines.count == open.count)
                let chart = library.rows
                library.navTarget = library.section
                action("navPlay")
                await wait("first playable song of the chart", seconds: 40) { status == .playing && elapsed > 0.5 }
                let first = prefs.queue.index
                precondition(prefs.queue.tracks.map(\.url) == chart.map(\.url))
                next(1)
                await wait("next playable song", seconds: 40) { status == .playing && elapsed > 0.5 && prefs.queue.index > first }
                let second = prefs.queue.index
                seek(duration - 1)
                await wait("automatic advance", seconds: 40) { status == .playing && prefs.queue.index > second && elapsed > 0.5 }
                print("The chart played songs", first + 1, second + 1, prefs.queue.index + 1, "of", chart.count)
                var locked: Int?
                for (i, track) in chart.enumerated().dropFirst() where locked == nil {
                    do { _ = try await netease.source(of: track.netease!) } catch NetEaseService.Failure.membership { locked = i }
                }
                if let locked {
                    prefs.queue.tracks = chart
                    playAt(locked - 1)
                    await wait("song before the locked one") { status == .playing && elapsed > 0.3 }
                    next(1)
                    await wait("song after the locked one", seconds: 40) { status == .playing && elapsed > 0.3 && prefs.queue.index > locked }
                    precondition(offline.file(for: chart[locked]) == nil && NSApp.modalWindow == nil && main.attachedSheet == nil)
                    print("Next went from song", locked, "past", chart[locked].title, "to song", prefs.queue.index + 1)
                    add(Array(chart[locked...]), replace: true)
                    await wait("list that begins with a locked song", seconds: 40) { status == .playing && elapsed > 0.3 && prefs.queue.index > 0 }
                    add([chart[locked]], replace: true)
                    await wait("explanation") { main.attachedSheet != nil && status == .stopped }
                    capture(main.attachedSheet!.contentView!, "netease-membership")
                    main.endSheet(main.attachedSheet!)
                    print("A locked song on its own explains itself")
                } else {
                    print("The chart has no song that needs a membership today")
                }

                enter("https://music.163.com/#/playlist?id=2884035")
                await wait("playlist link", seconds: 40) { status == .playing && elapsed > 0.5 && prefs.queue.tracks.count > 50 }
                enter("https://music.163.com/#/song?id=5257138")
                await wait("song link") { status == .playing && elapsed > 0.5 && current?.title.contains("NetEase") == false }
                print("Pasted links play", current!.title)
                stop()

                let menuItems = netease.items.count
                netease.showProfile("https://music.163.com/#/user/home?id=1")
                await wait("profile") { netease.items.count > menuItems }
                library.choose(netease.items[4].id)
                await wait("playlist of the profile") { !library.rows.isEmpty }
                capture(library, "netease-profile")
                print("The profile has", netease.items.count - 4, "playlists")
                netease.forgetProfile()
                precondition(netease.account == nil && library.section == NetEaseMusic.section)

                netease.showSignIn()
                let window = NSApp.windows.first { $0.title == "NetEase Sign In" }!
                let web = window.contentView!.subviews.lazy.compactMap { $0 as? WKWebView }.first!
                await wait("sign-in page") { web.url?.host == "music.163.com" && !web.isLoading }
                try? await Task.sleep(for: .seconds(3))
                if let image = try? await web.takeSnapshot(configuration: nil), let data = image.tiffRepresentation {
                    try! NSBitmapImageRep(data: data)!.representation(using: .png, properties: [:])!
                        .write(to: URL(fileURLWithPath: ".build/netease-sign-in.png"))
                }
                capture(window.contentView!, "netease-sign-in-window")
                let pages = window.contentView as! BrowserView
                pages.open(URL(string: "about:blank")!)
                await wait("blank page") { web.url?.scheme == "about" && !web.isLoading }
                press(pages, "home")
                await wait("return to the sign-in page") { web.url?.host == "music.163.com" }
                let forged = HTTPCookie(properties: [
                    .name: "MUSIC_U", .value: "not-a-real-session", .domain: ".music.163.com", .path: "/", .secure: "TRUE",
                ])!
                precondition(forged.isSessionOnly)
                await netease.keep(forged)
                try? await Task.sleep(for: .seconds(2))
                precondition(netease.account == nil && window.isVisible, "A cookie that belongs to nobody must not sign in")
                print("The sign-in page opened and refused a forged cookie")
                print("NetEase online checks passed")
                exit(0)
            }
        }
    }
#endif
