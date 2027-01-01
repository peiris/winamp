import AppKit

extension App: NSMenuDelegate {
    var activeTable: LibraryView {
        (popup.owner as? LibraryView) ?? (NSApp.keyWindow === list ? playlist : library)
    }
    var visualizationNames: [String] {
        if appleMusic.isStreaming || stream?.timeControlStatus == .playing && streamSamples?.equalizer.available != true {
            return ["Spectrum Analyzer (no samples)", "Oscilloscope (no samples)", "Off"]
        }
        return ["Spectrum Analyzer", "Oscilloscope", "Off"]
    }
    func hint(_ id: String) -> String? {
        let hints = [
            "open": "Open file(s) • Right-click for URL", "quit": "Close Winamp", "ml": "Media Library",
            "pl": "Playlist Editor", "video": "Video / Visualization", "config": "Configuration drawer",
            "time": "Elapsed / remaining time", "shade": "Windowshade mode", "mute": "Toggle mute",
            "seek": "Seek", "info": "Click for lyrics, double-click for file info", "repeat": "Repeat • Off / Playlist / Track",
            "shuffle": "Shuffle playlist", "visual": visualName + ", click to change",
            "eq": "Equalizer • Local files and compatible streams",
            "cross": "Crossfade local tracks", "autoEQ": "Remember EQ for this file",
            "fadeUp": "Increase fade time", "fadeDown": "Decrease fade time", "system": "Main menu",
            "about": "About Winamp", "playPause": "Play or pause, hold to stop",
            "top": "Always on top", "ticker": "Scroll title", "hotkeys": "Global hotkeys",
            "themeSwitch": "Apply selected theme", "themePrevious": "Previous theme",
            "themeNext": "Next theme",
            "Add": "Add", "Rem": "Remove", "Sel": "Select", "Misc": "Miscellaneous",
            "search": "Search for music", "searchSubmit": "Search YouTube", "searchClear": "Clear search",
            "libraryMenu": "Library menu", "playSelection": "Play selection",
            "external": "Open on YouTube", "fullscreen": "Fullscreen", "normalVideo": "Video size 1×", "doubleVideo": "Video size 2×",
            "enqueue": "Enqueue selection", "bookmark": "Bookmark selection",
            "edit": "Edit bookmark", "reload": "Reload stations", "remove": "Remove selection",
            "filter": library.filter.isEmpty ? "Filter library" : "Clear filter",
            "music:Songs": "Search songs", "music:Videos": "Search videos",
        ]
        if id.hasPrefix("allBands:") { return "Set all bands to " + id.dropFirst(9) + " dB" }
        if id.hasPrefix("band"), let i = Int(id.dropFirst(4)) {
            return i == 0 ? "Preamp" : "\(Int(Deck.frequencies[i-1])) Hz"
        }
        return hints[id]
            ?? (["play", "stop", "next", "previous", "pause", "minimize", "volume", "balance", "presets"]
                .contains(id) ? id.capitalized : nil)
    }
    func enter(_ text: String, enqueue: Bool = false) {
        if let t = Track.link(text) {
            add([t], replace: !enqueue)
        } else if text.contains("://") {
            flash("Invalid media URL", seconds: 4)
        } else {
            if !lib.isVisible { action("ml") }
            lib.makeKeyAndOrderFront(nil)
            library.findMusic(text, enqueue: enqueue)
        }
    }
    func prompt(_ title: String, placeholder: String, value: String = "") -> String? {
        let dialog = PlayerDialog(title, inputs: [(placeholder, value)], secondary: "Cancel")
        guard dialog.run(), let field = dialog.fields.first else { return nil }
        let result = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        return result.isEmpty ? nil : result
    }
    func edit(_ track: Track) {
        guard let i = prefs.bookmarks.firstIndex(of: track) else { return }
        let dialog = PlayerDialog(
            "Edit Bookmark", inputs: [("Title", track.title), ("URL", track.location)], primary: "Save",
            secondary: "Cancel")
        guard dialog.run() else { return }
        let title = dialog.fields[0]
        let url = dialog.fields[1]
        let location = url.stringValue
        guard let link = location.hasPrefix("/") ? URL(fileURLWithPath: location) : Track.link(location)?.url
        else {
            flash("Invalid URL")
            return
        }
        let name = title.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        prefs.bookmarks[i] = Track(link, title: name.isEmpty ? nil : name)
        refresh()
    }
    func openFiles(append: Bool = false, folder: Bool = false, playlistOnly: Bool = false) {
        let dialog = FileDialog(folder ? .folders : playlistOnly ? .playlists : .audio, append: append)
        if dialog.run() { add(dialog.urls.flatMap(Playlist.read), replace: !append) }
    }
    func savePlaylist() {
        let panel = FileDialog(.save)
        if panel.run(), let dest = panel.urls.first {
            do {
                let data = Data(Playlist.write(prefs.queue.tracks).utf8)
                try data.write(to: dest, options: panel.replacing ? .atomic : .withoutOverwriting)
            } catch { PlayerDialog("Save Playlist", text: error.localizedDescription).showError() }
        }
    }
    func installMenus() {
        let bar = NSMenu()
        for name in ["Winamp", "File", "Edit", "Play", "Options", "View", "Help"] {
            let item = NSMenuItem()
            let sub = menu(name)
            sub.delegate = self
            item.submenu = sub
            bar.addItem(item)
        }
        NSApp.mainMenu = bar
    }
    func menuNeedsUpdate(_ menu: NSMenu) {
        if menu.title == "Edit" { return }
        let fresh = self.menu(menu.title)
        menu.removeAllItems()
        while fresh.numberOfItems > 0 {
            let item = fresh.items[0]
            fresh.removeItem(at: 0)
            menu.addItem(item)
        }
    }
    var presets: [String: [Double]] {
        [
            "Flat": Array(repeating: 0.0, count: 11), "Rock": [-3, 5, 3, -3, -5, -2, 3, 6, 7, 7, 7],
            "Pop": [-2, -1, 3, 5, 6, 4, 0, -2, -2, -1, -1],
            "Classical": [0, 0, 0, 0, 0, 0, 0, -4, -4, -4, -6],
            "Dance": [-3, 6, 5, 2, 0, 0, -4, -5, -5, 0, 0], "Live": [-2, -3, 0, 2, 3, 4, 4, 2, 2, 2, 2],
            "Bass": [-4, 6, 6, 5, 2, 0, 0, 0, 0, 0, 0],
        ].merging(prefs.presets) { _, new in new }
    }
    func menu(_ name: String) -> NSMenu {
        let m = NSMenu(title: name)
        m.autoenablesItems = false
        func item(_ label: String, _ id: String, _ key: String = "", on: Bool = false, enabled: Bool = true) {
            let i = m.addItem(withTitle: label, action: #selector(invoke(_:)), keyEquivalent: key)
            i.target = self
            i.representedObject = id
            i.state = on ? .on : .off
            i.isEnabled = enabled
        }
        func sub(_ title: String, _ id: String? = nil) {
            let i = m.addItem(withTitle: title, action: nil, keyEquivalent: "")
            i.submenu = menu(id ?? title)
        }
        func line() { m.addItem(.separator()) }
        if name.hasPrefix("Smart:"), let dialog = popup.owner as? SmartListDialog {
            for option in dialog.options(name) { item(option.title, option.id, on: option.on) }
            return m
        }
        switch name {
        case "Winamp":
            item("About Winamp", "about")
            item("Check for Updates…", "update", enabled: updates.canCheck)
            line()
            item("Hide Winamp", "hide", "h")
            item("Quit Winamp", "quit", "q")
        case "Edit":
            m.autoenablesItems = true
            for (text, key, sel) in [
                ("Undo", "z", "undo:"), ("Cut", "x", "cut:"), ("Copy", "c", "copy:"),
                ("Paste", "v", "paste:"), ("Select All", "a", "selectAll:"),
            ] { m.addItem(withTitle: text, action: NSSelectorFromString(sel), keyEquivalent: key) }
        case "System":
            for title in ["File", "Play", "Options", "View", "Help"] { sub(title) }
            line()
            item("Exit", "quit")
        case "File", "Library.File":
            item("Play File…", "open", "o")
            item("Play Folder…", "folder")
            item("Play URL…", "url", "l")
            item("Search YouTube", "search", "f")
            item("Search Apple Music", "searchAppleMusic")
            sub(NetEaseMusic.section)
            sub("Play Bookmark")
            line()
            item("Add Files to Library…", "addFiles")
            sub("Watch Folders")
            if !AudioCD.discs.isEmpty { sub("Audio CD") }
            item("Add Podcast…", "newPodcast")
            item("Open Playlist…", "load")
            item("Save Playlist…", "save", "s")
            line()
            item("Close Window", "close", "w")
        case NetEaseMusic.section:
            item("Search NetEase Cloud Music", "searchNetEase")
            line()
            let person = netease.account
            if let person, person.signedIn {
                item("Sign Out" + (person.name.map { " " + $0 } ?? ""), "neteaseSignOut")
            } else {
                item("Sign In…", "neteaseSignIn")
                item("Show Playlists of a Profile…", "neteaseProfile")
                if person != nil { item("Hide Playlists of the Profile", "neteaseForget") }
            }
        case "Audio CD":
            for disc in AudioCD.discs {
                let name = disc.lastPathComponent
                item("Play " + name, "cdPlay:" + disc.path)
                for format in AudioCD.formats {
                    item("Rip \(name) to \(format.name)", "cdRip:\(format.id):" + disc.path, enabled: ripping == nil)
                }
                line()
            }
            item("Stop Ripping", "cdStop", enabled: ripping != nil)
        case "Watch Folders":
            item("Add Folder to Watch…", "watchFolder")
            item("Check for New Songs", "rescan", enabled: !catalog.store.folders.isEmpty)
            if !catalog.store.folders.isEmpty { line() }
            for path in catalog.store.folders {
                item("Stop Watching " + (path as NSString).lastPathComponent, "unwatch:" + path)
            }
        case "Play Bookmark":
            item("Add current as bookmark", "bookmarkCurrent", enabled: current != nil)
            item("Manage Bookmarks", "bookmarks")
            line()
            for (i, t) in prefs.bookmarks.enumerated() { item(t.title, "bm:\(i)") }
        case "Play":
            for (id, key) in [("previous", "Z"), ("play", "X"), ("pause", "C"), ("stop", "V"), ("next", "B")]
            { item(id.capitalized + "     " + key, id) }
            line()
            item("Back 5 Seconds", "back")
            item("Forward 5 Seconds", "forward")
            item("Jump to Time…", "jumpTime")
            item("Jump to File…", "jump")
            item("Stop After Current", "after", on: stopAfter)
            item("Stop After Every Song", "manual", on: prefs.manualAdvance == true)
            line()
            item("Shuffle", "shuffle", on: prefs.queue.shuffle)
            item("Repeat Playlist", "all", on: prefs.queue.loop == 1)
            item("Repeat Track", "one", on: prefs.queue.loop == 2)
            item("Mute", "mute", on: prefs.muted)
        case "View", "Library.View":
            item("Media Library", "ml", on: lib.isVisible)
            item("Playlist Editor", "pl", on: list.isVisible)
            item("Video / Visualization", "video", on: video.isVisible)
            item("Minibrowser", "browser", on: browser.isVisible)
            item(
                "Configuration Drawer", "config", on: prefs.showEQ && player.canOpenDrawer,
                enabled: player.canOpenDrawer)
            item("Windowshade", "shade", on: player.shaded)
            item("Fullscreen", "fullscreen", on: fullscreen != nil)
            item("Bookmarks", "bookmarks")
            line()
            item("Artists and Albums", "browsing", on: catalog.store.browsing)
            item("Song Details", "details", on: catalog.store.details)
            sub("Lyrics")
            sub("Library Columns", "Columns")
            line()
            item("File Info…", "info", enabled: current != nil || !activeTable.selectedTracks.isEmpty)
            item("Arrange Windows", "arrange")
        case "Lyrics":
            item("Show Lyrics", "lyrics", on: lyrics.isOn)
            line()
            item("Earlier", "lyricsEarlier", enabled: lyrics.showing)
            item("Later", "lyricsLater", enabled: lyrics.showing)
            item("Reset Timing", "lyricsReset", enabled: lyrics.showing && lyrics.shift != 0)
        case "Columns":
            for column in Column.allCases {
                item(
                    column.name, "column:" + column.rawValue,
                    on: catalog.store.columns.contains { $0.column == column }, enabled: column != .title)
            }
        case "Nav":
            let target = library.navTarget
            if target.hasPrefix("playlist:") {
                item("Play", "navPlay")
                item("Enqueue", "navEnqueue")
                line()
                item("Rename…", "navRename")
                item("Delete Playlist", "navDelete")
                line()
            } else if target.hasPrefix("smart:") {
                item("Play", "navPlay")
                item("Enqueue", "navEnqueue")
                line()
                item("Edit…", "navRename")
                item("Delete Smart List", "navDelete")
                line()
            } else if target.hasPrefix("music:") || target.hasPrefix("netease:") && target != NetEaseMusic.signIn {
                item("Play", "navPlay")
                item("Enqueue", "navEnqueue")
                line()
            } else if target == NetEaseMusic.section {
                sub(NetEaseMusic.section)
                line()
            } else if target.hasPrefix("podcast:") {
                item("Unsubscribe", "navDelete")
                line()
            }
            item("New Playlist…", "newPlaylist")
            item("New Smart List…", "newSmart")
            item("Add Podcast…", "newPodcast")
            item("Update Podcasts", "updatePodcasts", enabled: !catalog.store.podcasts.isEmpty)
            sub("Watch Folders")
        case "Options":
            item("Always on Top", "top", on: prefs.onTop)
            item("Global Volume Keys", "hotkeys", on: prefs.globalKeys)
            item("Autoscroll Title", "ticker", on: prefs.scrollTitle)
            item("Time Remaining", "time", on: prefs.remaining)
            item("Even Volume", "evenVolume", on: prefs.evenVolume == true)
            item("Song Notifications", "notifications", on: prefs.quietSongs != true)
            sub("Audio Output")
            sub("Fading")
            sub("Plug-ins")
            sub("Skins")
            sub("Scaling")
            sub("Visualization")
            sub("Equalizer Presets", "Presets")
        case "Skins":
            item("Winamp Modern", "skin:", on: prefs.theme == 0)
            for skin in SkinTheme.installed {
                item(
                    skin.name, "skin:" + (skin.folder?.lastPathComponent ?? ""),
                    on: SkinTheme.current === skin)
            }
            line()
            item("Import Skin…", "importSkin")
            item("Let AI Agents Make Skins", "agentSkill", on: AgentSkill.isAdded)
            item("Pick a Part", "pickPart", on: inspector.isOn)
            if !SkinTheme.current.sounds.isEmpty { item("Skin Sounds", "skinSounds", on: skinSounds) }
            item("Open Skins Folder", "skinsFolder")
        case "Plug-ins":
            for plugin in plugins.all {
                item(plugin.info.name, "plugin:" + plugin.id, on: plugins.isEnabled(plugin))
                for (i, title) in plugin.items.enumerated() { item("    " + title, "pluginItem:\(i):" + plugin.id) }
            }
            if !plugins.all.isEmpty { line() }
            item("Reload Plug-ins", "pluginsReload")
            item("Open Plug-ins Folder", "pluginsFolder")
        case "Fading":
            item("Fade In on Start", "fadeStart", on: prefs.fadeStart == true)
            item("Fade on Pause and Stop", "fadePause", on: prefs.fadePause == true)
            item("Fade In after Seeking", "fadeSeek", on: prefs.fadeSeek == true)
            item("Fade Out at End of Song", "fadeEnd", on: prefs.fadeEnd == true)
            line()
            for length in Self.fadeLengths {
                item("\(length) ms", "fadeLength:\(length)", on: (prefs.fadeLength ?? 333) == length)
            }
            line()
            item("Remove Silence Around Songs", "trimSilence", on: prefs.trimSilence == true)
        case "Audio Output":
            let chosen = AudioOutput.present?.uid
            item("System Default", "output:", on: chosen == nil)
            line()
            for device in AudioOutput.devices() { item(device.name, "output:" + device.uid, on: chosen == device.uid) }
            line()
            item("AirPlay Speakers…", "airplay")
        case "Scaling":
            for (i, value) in Settings.scales.enumerated() {
                item("\(Settings.scalePercentages[i])%", "scale\(i)", on: prefs.scale == value)
            }
        case "Visualization":
            for (i, n) in visualizationNames.enumerated() {
                item(n, "vis\(i)", on: prefs.visual == i)
            }
            sub("Analyzer Options")
            sub("Oscilloscope Options")
            let own = MilkdropView.isAvailable ? SkinTheme.current.visualizers : []
            if !own.isEmpty { line() }
            for (i, visual) in own.enumerated() { item(visual.name, "skinScene:\(i)", on: skinScene == i) }
            if MilkdropView.isAvailable {
                line()
                sub("Winamp Classics")
                item("Milkdrop", "milkdrop", on: showsMilkdrop && skinVisual == nil)
                item("Next Scene", "nextScene", enabled: showsMilkdrop || fullscreen != nil)
                sub("Scenes")
            }
            line()
            for kind in PresetKind.allCases { sub(kind.title + " Presets") }
            item("Fullscreen", "fullscreen", on: fullscreen != nil)
        case "Analyzer Options":
            for (title, id) in [("Normal", ""), ("Fire", "fire"), ("Line", "line")] {
                item(title, "analyzerColors:" + id, on: prefs.analyzerColors ?? "" == id)
            }
            line()
            item("Thin Bands", "thinBands", on: prefs.thinBands == true)
            item("Peaks", "peaks", on: prefs.hidePeaks != true)
            line()
            sub("Bar Falloff")
            sub("Peak Falloff")
        case "Bar Falloff", "Peak Falloff":
            let isBar = name == "Bar Falloff"
            for (i, title) in ["Slowest", "Slow", "Medium", "Fast", "Fastest"].enumerated() {
                item(title, "\(isBar ? "barFall" : "peakFall"):\(i)", on: (isBar ? prefs.barFall : prefs.peakFall) ?? 2 == i)
            }
        case "Oscilloscope Options":
            for (title, id) in [("Lines", ""), ("Dots", "dots"), ("Solid", "solid")] {
                item(title, "scopeStyle:" + id, on: prefs.scopeStyle ?? "" == id)
            }
        case "MilkDrop Presets", "AVS Presets":
            let kind = name == "AVS Presets" ? PresetKind.avs : .milkdrop
            let files = kind.files
            let shown = presetKind == kind ? presetFile : nil
            if files.isEmpty && kind == .milkdrop {
                item("projectM", "preset:milkdrop:", on: presetKind == kind)
            }
            for file in files.prefix(400) { item(kind.name(file), "preset:\(kind.rawValue):" + file.path, on: shown == file) }
            line()
            item("Next Preset", "nextScene", enabled: presetKind == kind && files.count > 1)
            item("Open Presets Folder", "presetFolder:" + kind.rawValue)
        case "Winamp Classics":
            for (i, visual) in Self.classics.enumerated() {
                item(visual.name, "classic:\(i)", on: skinVisual?.key == visual.key)
            }
        case "Scenes":
            for (i, scene) in MilkdropScene.all.enumerated() {
                item(scene.name, "scene:\(i)", on: showsMilkdrop && skinVisual == nil && (prefs.scene ?? 0) == i)
            }
        case "Presets", "Load Preset":
            if name == "Presets" {
                item("Save Preset…", "saveEQ")
                item("Load from EQF File…", "loadEQF")
                item("Save as EQF File…", "saveEQF")
                line()
            }
            for name in presets.keys.sorted() {
                item(name, "preset:" + name, on: prefs.gains == presets[name])
            }
        case "Help":
            item("Keyboard Shortcuts", "help")
            item("WinAmp Basics", "guide")
            item("About Winamp", "about")
            item("Check for Updates…", "update", enabled: updates.canCheck)
        case "Playlist":
            sub("Add")
            sub("Remove", "Rem")
            sub("Select", "Sel")
            sub("Manage")
        case "libraryMenu":
            item("New Playlist…", "newPlaylist")
            item("New Smart List…", "newSmart")
            item("Add Podcast…", "newPodcast")
            sub("Watch Folders")
            line()
            item("Add Files…", "addFiles")
            item("Add Folder…", "addFolder")
            item("Add URL…", "addURL")
            item("Open Playlist…", "load")
        case "Add":
            item("Add Files…", "addFiles")
            item("Add Folder…", "addFolder")
            item("Add URL…", "addURL")
            item("Search YouTube", "searchQueue")
            item("Open Playlist…", "load")
        case "Rem":
            item("Remove Selected", "delete")
            item("Remove Unselected", "crop")
            item("Remove All", "clear")
        case "Sel":
            item("Select All", "selectAll")
            item("Select None", "none")
            item("Invert Selection", "invert")
        case "Misc":
            sub("Sort")
            item("Jump to File…", "jump")
            item("File Info", "info")
        case "Sort":
            item("Sort by Title", "sortTitle")
            item("Sort by Filename", "sortFile")
            item("Sort by Path", "sortPath")
            item("Reverse", "reverse")
            item("Randomize", "random")
        case "Manage":
            item("New Playlist", "clear")
            item("Open Playlist…", "load")
            item("Save Playlist…", "save")
            item("Save as Web Page…", "saveWeb", enabled: !prefs.queue.tracks.isEmpty)
            line()
            item("Save to Library…", "saveToLibrary", enabled: !prefs.queue.tracks.isEmpty)
            if !catalog.store.playlists.isEmpty { sub("Open from Library") }
        case "Open from Library":
            for list in catalog.store.playlists { item(list.name, "openList:" + list.id) }
        case "Add to Playlist":
            item("New Playlist…", "listFromSelection")
            if !catalog.store.playlists.isEmpty { line() }
            for list in catalog.store.playlists { item(list.name, "addTo:" + list.id) }
        case "Rate":
            for stars in (0...5).reversed() {
                item(
                    stars == 0 ? "No Rating" : String(repeating: "★", count: stars), "stars:\(stars)",
                    on: activeTable.selectedTracks.first.map { catalog.rating($0) == stars } ?? false)
            }
        case "Rows" where activeTable === library && library.section == "Podcasts":
            item(library.podcastResults == nil ? "Open" : "Subscribe", "playSelection")
            if library.podcastResults == nil { item("Unsubscribe", "delete") }
        case "Rows":
            item("Play", "playSelection")
            item("Enqueue", "enqueue")
            item("Bookmark", "bookmark")
            if activeTable === library && library.section == "Bookmarks" { item("Edit…", "edit") }
            sub("Add to Playlist")
            line()
            sub("Rate")
            item("Song Details…", "info")
            item(
                "Show in Finder", "reveal", enabled: activeTable.selectedTracks.contains { offline.file(for: $0) != nil })
            item("Copy Location", "copyURL")
            item("Remove", "delete", enabled: activeTable === playlist || !library.isDirectory)
        default: break
        }
        return m
    }
    @objc func invoke(_ sender: NSMenuItem) { if let id = sender.representedObject as? String { action(id) } }
    func action(_ id: String, from owner: Surface? = nil) {
        if let dialog = owner as? SmartListDialog {
            dialog.pick(id)
            return
        }
        let table = (owner as? LibraryView) ?? activeTable
        let chosen = table.selectedTracks
        switch id {
        case "fullscreen": toggleFullscreen()
        case "manual":
            prefs.manualAdvance = prefs.manualAdvance != true
            flash(prefs.manualAdvance == true ? "Stop after every song" : "Continuous playback")
        case "evenVolume":
            prefs.evenVolume = prefs.evenVolume != true
            updateEQ()
            catalog.measureAll()
            flash(prefs.evenVolume == true ? "Even volume on" : "Even volume off")
        case "cdStop": ripping = nil
        case "browser": toggleBrowser()
        case "pluginsReload": plugins.reload()
        case "pluginsFolder": NSWorkspace.shared.open(plugins.folder)
        case "airplay":
            if AudioOutput.chosen != nil { setOutput(nil) }
            if let sound = URL(string: "x-apple.systempreferences:com.apple.Sound-Settings.extension?output") {
                NSWorkspace.shared.open(sound)
            }
        case "fadeStart": prefs.fadeStart = prefs.fadeStart != true
        case "fadePause": prefs.fadePause = prefs.fadePause != true
        case "fadeSeek": prefs.fadeSeek = prefs.fadeSeek != true
        case "fadeEnd": prefs.fadeEnd = prefs.fadeEnd != true
        case "trimSilence":
            prefs.trimSilence = prefs.trimSilence != true
            Deck.trimsSilence = prefs.trimSilence == true
        case "notifications": prefs.quietSongs = prefs.quietSongs != true
        case "browsing":
            catalog.store.browsing.toggle()
            library.chosen = [nil, nil]
        case "details": catalog.store.details.toggle()
        case "milkdrop":
            leavePresets()
            prefs.milkdrop = !(showsMilkdrop && skinVisual == nil && video.isVisible)
            skinScene = nil
            prefs.classic = nil
            if !video.isVisible { showVideo() }
            scope.needsDisplay = true
        case "nextScene":
            if presetKind != nil {
                nextPreset()
            } else if let skinScene, SkinTheme.current.visualizers.indices.contains(skinScene) {
                chooseVisual((skinScene + 1) % SkinTheme.current.visualizers.count)
            } else if let index = Self.classics.firstIndex(where: { $0.file == prefs.classic }) {
                chooseClassic((index + 1) % Self.classics.count)
            } else {
                chooseScene((prefs.scene ?? 0) + 1)
            }
            if !video.isVisible && fullscreen == nil { showVideo() }
        case "thinBands": prefs.thinBands = prefs.thinBands == true ? nil : true
        case "peaks": prefs.hidePeaks = prefs.hidePeaks == true ? nil : true
        case "loadEQF": loadEqualizerFile()
        case "saveEQF": saveEqualizerFile()
        case "saveWeb": saveWebPage()
        case "reveal": reveal(chosen)
        case "newSmart": editSmartList(nil)
        case "newPodcast":
            if !lib.isVisible { action("ml") }
            lib.makeKeyAndOrderFront(nil)
            library.choose("Podcasts")
            library.findPodcasts("")
            lib.makeFirstResponder(library.search)
        case "updatePodcasts": catalog.refreshPodcasts()
        case "watchFolder":
            let dialog = FileDialog(.folders, append: true)
            if dialog.run() { dialog.urls.forEach(catalog.addFolder) }
        case "rescan": catalog.rescan()
        case "newPlaylist", "saveToLibrary", "listFromSelection":
            if let name = prompt("New Playlist", placeholder: "Name") {
                let songs = id == "saveToLibrary" ? prefs.queue.tracks : id == "newPlaylist" ? [] : chosen
                let list = catalog.create(name, songs)
                if id == "newPlaylist" { library.choose("playlist:" + list.id) }
                if id != "newPlaylist" { flash("Saved " + name) }
            }
        case "navPlay", "navEnqueue":
            if netease.owns(library.navTarget) {
                netease.queue(library.navTarget, replace: id == "navPlay")
                break
            }
            library.choose(library.navTarget)
            add(library.rows, replace: id == "navPlay")
        case "navRename":
            let target = library.navTarget
            if target.hasPrefix("smart:") {
                editSmartList(String(target.dropFirst(6)))
            } else if let i = catalog.store.playlists.firstIndex(where: { "playlist:" + $0.id == target }),
                let name = prompt("Rename Playlist", placeholder: "Name", value: catalog.store.playlists[i].name)
            {
                catalog.store.playlists[i].name = name
            }
        case "navDelete":
            let target = library.navTarget
            guard confirm("Delete", "Delete “" + library.name(of: target) + "” from the library? Your songs stay.", "Delete")
            else { break }
            catalog.store.playlists.removeAll { "playlist:" + $0.id == target }
            catalog.store.smart.removeAll { "smart:" + $0.id == target }
            catalog.store.podcasts.removeAll { "podcast:" + $0.feed.absoluteString == target }
            if library.section == target { library.choose("Audio") }
        case "quit": NSApp.terminate(nil)
        case "hide": NSApp.hide(nil)
        case "minimize": main.miniaturize(nil)
        case "close":
            if NSApp.keyWindow === lib {
                action("ml")
            } else if NSApp.keyWindow === list {
                action("pl")
            } else if NSApp.keyWindow === video {
                action("video")
            } else if NSApp.keyWindow === main {
                action("quit")
            } else {
                NSApp.keyWindow?.performClose(nil)
            }
        case "about":
            PlayerDialog(
                "About Winamp",
                text:
                    """
                    Winamp for Mac
                    Made by Kasun Peiris @khpeiris

                    A tribute to the original Winamp, created in 1997 by
                    Justin Frankel and Dmitry Boldyrev at Nullsoft.
                    Winamp belongs to Winamp Group. This independent player
                    is not affiliated with or endorsed by Winamp.

                    Winamp Modern++ skin by Eris Lund / WACUP
                    Radio directories by Radio Browser and SHOUTcast
                    TV directory by iptv-org
                    Uses FFmpeg, libopenmpt and Game_Music_Emu
                    """,
                links: [
                    ("GitHub", URL(string: "https://github.com/peiris/winamp")!),
                    ("winamp.com", URL(string: "https://winamp.com/")!),
                ]
            ).run()
        case "guide":
            NSWorkspace.shared.open(
                URL(string: "https://www.ux1.eiu.edu/~bbeakley/howto/winamp/winamp1.htm")!)
        case "help":
            for (index, page) in Shortcuts.helpPages.enumerated() {
                let next = index + 1 < Shortcuts.helpPages.count
                let dialog = PlayerDialog(
                    "Keys • " + page.0, text: page.1, primary: next ? "Next" : "Done",
                    secondary: next ? "Close" : nil)
                if !dialog.run() { break }
            }
        case "previous": next(-1)
        case "next": next(1)
        case "play": play()
        case "pause": pause()
        case "playPause": playPause()
        case "stop": stopPressed()
        case "after":
            stopAfter.toggle()
            flash(stopAfter ? "Stop after current" : "Continuous playback")
        case "forward": seek(elapsed + 5)
        case "back": seek(elapsed - 5)
        case "shuffle": toggleShuffle()
        case "repeat": toggleRepeat()
        case "all": prefs.queue.loop = prefs.queue.loop == 1 ? 0 : 1
        case "one": prefs.queue.loop = prefs.queue.loop == 2 ? 0 : 2
        case "mute":
            prefs.muted.toggle()
            applyVolume()
            flash(appleMusic.isStreaming ? Self.fixedVolume : prefs.muted ? "Mute on" : "Mute off")
        case "time": prefs.remaining.toggle()
        case "open": openFiles()
        case "folder": openFiles(folder: true)
        case "addFiles": openFiles(append: true)
        case "addFolder": openFiles(append: true, folder: true)
        case "load": openFiles(playlistOnly: true)
        case "save": savePlaylist()
        case "url", "addURL":
            if let s = prompt(
                id == "url" ? "Play URL" : "Enqueue", placeholder: "YouTube or NetEase link, station URL or search")
            {
                enter(s, enqueue: id == "addURL")
            }
        case "searchQueue":
            if let query = prompt("Search YouTube", placeholder: "Song, artist or YouTube link") {
                enter(query, enqueue: true)
            }
        case "search", "bookmarks":
            if !lib.isVisible { action("ml") }
            lib.makeKeyAndOrderFront(nil)
            library.choose(id == "search" ? "YouTube" : "Bookmarks")
        case "neteaseSignIn": netease.showSignIn()
        case "neteaseSignOut": netease.signOut()
        case "neteaseForget": netease.forgetProfile()
        case "neteaseProfile":
            if let text = prompt("NetEase Profile", placeholder: "Profile number or the address of its page") {
                netease.showProfile(text)
            }
        case "searchAppleMusic", "searchNetEase":
            if !lib.isVisible { action("ml") }
            lib.makeKeyAndOrderFront(nil)
            library.choose(id == "searchNetEase" ? NetEaseMusic.section : AppleMusic.section)
            lib.makeFirstResponder(library.search)
        case "lyrics": lyrics.toggle()
        case "lyricsEarlier": lyrics.move(to: lyrics.shift + 0.25)
        case "lyricsLater": lyrics.move(to: lyrics.shift - 0.25)
        case "lyricsReset": lyrics.move(to: 0)
        case "bookmarkCurrent": if let t = current { bookmark(t) }
        case "top":
            prefs.onTop.toggle()
            configureWindows()
        case "ticker": prefs.scrollTitle.toggle()
        case "hotkeys":
            prefs.globalKeys.toggle()
            registerKeys()
        case "ml":
            prefs.showLibrary = !lib.isVisible
            if prefs.showLibrary {
                lib.keepOnScreen()
                lib.makeKeyAndOrderFront(nil)
                if list.isVisible { fitPlaylist() }
            } else {
                lib.orderOut(nil)
            }
        case "pl":
            prefs.showPlaylist = !list.isVisible
            if prefs.showPlaylist {
                fitPlaylist()
                list.makeKeyAndOrderFront(nil)
            } else {
                list.orderOut(nil)
            }
        case "shade":
            player.shaded.toggle()
            resizeMain()
        case "config" where !player.canOpenDrawer:
            let key = player.hits.last { $0.0 == "config" }?.1
            popup.open("System", in: player, at: P(x: key?.midX ?? player.w / 2, y: key?.maxY ?? 24))
        case "config":
            if player.shaded {
                player.shaded = false
                prefs.showEQ = true
            } else {
                prefs.showEQ.toggle()
            }
            if player.showingThemes { player.themes.select(prefs.theme) }
            player.eqFocused = prefs.showEQ && player.configTab == 0
            resizeMain()
        case "arrange": position()
        case "video":
            if video.isVisible {
                if video.contentView is VideoView { prefs.closedVideo = true }
                visualsBehindVideo = false
                hideVideo()
            } else {
                prefs.closedVideo = nil
                openVideo()
            }
        case "normalVideo", "doubleVideo":
            video.resizeToFit(id == "normalVideo" ? VideoView.normalSize : VideoView.doubleSize)
            video.keepOnScreen()
        case "external": if let url = current?.url, current?.youtube != nil { NSWorkspace.shared.open(url) }
        case "visual":
            nextVisual()
        case "eq", "autoEQ", "cross", "fadeDown", "fadeUp":
            if id == "eq" { prefs.eq.toggle() }
            if id == "autoEQ" {
                prefs.autoEQ.toggle()
                if prefs.autoEQ, let t = current, t.url.isFileURL {
                    if let saved = prefs.byTrack[t.location] {
                        prefs.gains = saved
                        prefs.eq = true
                    } else {
                        prefs.byTrack[t.location] = prefs.gains
                    }
                }
            }
            if id == "cross" {
                prefs.crossfade.toggle()
                if !prefs.crossfade, outgoing != nil {
                    outgoing?.stop()
                    outgoing = nil
                    applyVolume()
                }
            }
            if (id == "fadeUp" || id == "fadeDown") && !prefs.crossfade { return }
            if id == "fadeDown" { prefs.fadeSeconds = max(1, prefs.fadeSeconds - 1) }
            if id == "fadeUp" { prefs.fadeSeconds = min(20, prefs.fadeSeconds + 1) }
            updateEQ()
            if id == "eq" {
                reportEQ(prefs.eq ? "Equalizer on" : "Equalizer off")
            } else if stream != nil || appleMusic.isStreaming {
                flash("Local files only")
            }
        case "importSkin": importSkin()
        case "agentSkill": AgentSkill.toggle()
        case "update": updates.check()
        case "skinSounds": skinSounds.toggle()
        case "pickPart": inspector.toggle()
        case "skinsFolder": NSWorkspace.shared.open(skins.folder)
        case "saveEQ":
            if let name = prompt("Save Equalizer Preset", placeholder: "Name") {
                prefs.presets[name] = prefs.gains
            }
        case "jumpTime":
            if let text = prompt("Jump to Time", placeholder: "mm:ss") {
                let parts = text.split(separator: ":").map { Double($0) ?? .nan }
                let seconds = parts.reduce(0) { $0 * 60 + $1 }
                if !parts.isEmpty && seconds.isFinite { seek(seconds) } else { flash("Invalid time") }
            }
        case "jump":
            let dialog = JumpDialog()
            if dialog.run(), let i = dialog.chosen { playAt(i) }
        case "info":
            let focused = owner as? LibraryView ?? NSApp.keyWindow?.contentView as? LibraryView
            let picked = focused?.selectedTracks ?? []
            let songs = picked.isEmpty ? current.map { [$0] } ?? chosen : picked
            if songs.isEmpty { flash("No track selected") } else { showInfo(songs) }
        case "playSelection", "bookmark", "enqueue", "edit": table.perform(id)
        case "copyURL":
            if let t = table.selectedTracks.first {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(t.location, forType: .string)
            }
        case "delete":
            if table === playlist || !library.isDirectory {
                table.perform("remove")
            }
        case "crop": removeQueue(IndexSet(playlist.rows.indices).subtracting(playlist.selected))
        case "clear": removeQueue(IndexSet(playlist.rows.indices))
        case "selectAll": table.selected = IndexSet(table.rows.indices)
        case "none": playlist.selected = []
        case "invert": playlist.selected = IndexSet(playlist.rows.indices).subtracting(playlist.selected)
        case "sortTitle", "sortFile", "sortPath", "random", "reverse":
            // Sort indexes so repeated titles and duplicate URLs keep their identity.
            let old = prefs.queue.index
            let tracks = prefs.queue.tracks
            var order = Array(tracks.indices)
            if id == "random" {
                order.shuffle()
            } else if id == "reverse" {
                order.reverse()
            } else {
                func key(_ i: Int) -> String {
                    let t = tracks[i]
                    return id == "sortFile"
                        ? t.url.lastPathComponent : id == "sortPath" ? t.location : t.title
                }
                order.sort { key($0).localizedStandardCompare(key($1)) == .orderedAscending }
            }
            let selected = playlist.selected
            prefs.queue.tracks = order.map { tracks[$0] }
            if let i = order.firstIndex(of: old) {
                prefs.queue.select(i)
                playlist.reveal(i)
                if !selected.isEmpty {
                    playlist.selected = IndexSet(order.indices.filter { selected.contains(order[$0]) })
                    playlist.anchor = playlist.selected.first ?? i
                }
            }
        default:
            if id.hasPrefix("allBands:"), let gain = Double(id.dropFirst(9)), [-12, 0, 12].contains(gain) {
                for index in 1...10 { prefs.gains[index] = gain }
                updateEQ(saveGains: true)
                reportEQ("All bands  " + String(Int(gain)) + " dB")
            }
            if id.hasPrefix("column:"), let column = Column(rawValue: String(id.dropFirst(7))) {
                if catalog.store.columns.contains(where: { $0.column == column }) {
                    catalog.store.columns.removeAll { $0.column == column }
                } else {
                    catalog.store.columns.append(ColumnWidth(column: column, width: column.width))
                }
            }
            if id.hasPrefix("skinScene:"), let i = Int(id.dropFirst(10)) {
                chooseVisual(i)
                if !video.isVisible { showVideo() }
            }
            if id.hasPrefix("classic:"), let i = Int(id.dropFirst(8)), Self.classics.indices.contains(i) {
                chooseClassic(i)
                if !video.isVisible { showVideo() }
            }
            if id.hasPrefix("analyzerColors:") { prefs.analyzerColors = id.last == ":" ? nil : String(id.dropFirst(15)) }
            if id.hasPrefix("scopeStyle:") { prefs.scopeStyle = id.last == ":" ? nil : String(id.dropFirst(11)) }
            if id.hasPrefix("barFall:") { prefs.barFall = Int(id.dropFirst(8)) }
            if id.hasPrefix("peakFall:") { prefs.peakFall = Int(id.dropFirst(9)) }
            if id.hasPrefix("scene:"), let i = Int(id.dropFirst(6)) {
                showScene(i)
                if !video.isVisible && fullscreen == nil { showVideo() }
            }
            if id.hasPrefix("plugin:") { plugins.toggle(String(id.dropFirst(7))) }
            if id.hasPrefix("pluginItem:") {
                let parts = id.dropFirst(11).split(separator: ":", maxSplits: 1).map(String.init)
                if parts.count == 2, let index = Int(parts[0]) { plugins.choose(parts[1], index) }
            }
            if id.hasPrefix("preset:") {
                let parts = id.dropFirst(7).split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
                if parts.count == 2, let kind = PresetKind(rawValue: parts[0]) {
                    showPreset(kind, parts[1].isEmpty ? nil : URL(fileURLWithPath: parts[1]))
                }
            }
            if id.hasPrefix("presetFolder:"), let kind = PresetKind(rawValue: String(id.dropFirst(13))) {
                NSWorkspace.shared.open(kind.folder)
            }
            if id.hasPrefix("cdPlay:") { playDisc(URL(fileURLWithPath: String(id.dropFirst(7)))) }
            if id.hasPrefix("cdRip:") {
                let parts = id.dropFirst(6).split(separator: ":", maxSplits: 1).map(String.init)
                if parts.count == 2 { ripDisc(URL(fileURLWithPath: parts[1]), as: parts[0]) }
            }
            if id.hasPrefix("fadeLength:") { prefs.fadeLength = Int(id.dropFirst(11)) }
            if id.hasPrefix("output:") { setOutput(id.count == 7 ? nil : String(id.dropFirst(7))) }
            if id.hasPrefix("unwatch:") { catalog.removeFolder(String(id.dropFirst(8))) }
            if id.hasPrefix("stars:"), let stars = Int(id.dropFirst(6)) { catalog.rate(chosen, stars) }
            if id.hasPrefix("addTo:") { catalog.add(chosen, to: String(id.dropFirst(6))) }
            if id.hasPrefix("openList:"),
                let list = catalog.store.playlists.first(where: { $0.id == id.dropFirst(9) })
            {
                add(list.tracks, replace: true)
            }
            if id.hasPrefix("bm:"), let i = Int(id.dropFirst(3)), prefs.bookmarks.indices.contains(i) {
                add([prefs.bookmarks[i]], replace: true)
            }
            if id.hasPrefix("preset:"), let gains = presets[String(id.dropFirst(7))] {
                prefs.gains = gains
                prefs.eq = true
                updateEQ(saveGains: true)
                reportEQ("Preset • " + String(id.dropFirst(7)))
            }
            if id.hasPrefix("skin:") {
                let folder = String(id.dropFirst(5))
                selectSkin(folder.isEmpty ? nil : folder)
            } else if !id.contains(":"), let i = Int(id.suffix(1)) {
                if id.hasPrefix("scale") {
                    let logical = main.logicalSize.width
                    prefs.scale = Settings.scales[i]
                    resizeMain(width: logical * prefs.scale)

                }
                if id.hasPrefix("vis") { choosePlain(i) }
            }
        }
        refresh()
    }
}
