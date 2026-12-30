import Foundation

// Skins, songs and feeds come from strangers. If one ever takes over the player through a flaw in a decoder,
// it still can't start programs, install anything, or read keys, browsers, mail and messages.
enum Lockdown {
    private typealias Start =
        @convention(c) (UnsafePointer<CChar>, UInt64, UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> Int32

    static func begin() {
        #if CHECKS
            if CommandLine.arguments.contains("--test") { return }
        #endif
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "sandbox_init"),
            let program = Bundle.main.executablePath.map(real)
        else {
            NSLog("Winamp runs without its lockdown")
            return
        }
        let failed = unsafeBitCast(symbol, to: Start.self)(rules(program), 0, nil) != 0
        // A lyrics helper inherits the rules of the player that started it and can't set them again.
        if failed, !CommandLine.arguments.contains(LyricSheet.flag) { NSLog("Winamp runs without its lockdown") }
    }

    // Foundation hides the /private at the start of a path, and the rules need it.
    private static func real(_ path: String) -> String {
        guard let found = realpath(path, nil) else { return path }
        defer { free(found) }
        return String(cString: found)
    }

    private static func rules(_ program: String) -> String {
        let home = real(NSHomeDirectory())
        func text(_ path: String) -> String {
            "\"" + path.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
        }
        func folders(_ names: [String]) -> String {
            names.map { "(subpath " + text($0.hasPrefix("/") ? $0 : home + "/" + $0) + ")" }.joined(separator: " ")
        }
        func pattern(_ rest: String) -> String {
            "(regex #\"^" + NSRegularExpression.escapedPattern(for: home) + rest + "\")"
        }
        let support = "Library/Application Support/"
        let secrets =
            ["Keychains", "Cookies", "Safari", "Messages", "Mail", "Containers", "Group Containers", "Calendars"].map {
                "Library/" + $0
            }
            + [
                "Google", "Chromium", "Firefox", "BraveSoftware", "Microsoft Edge", "Arc", "Vivaldi", "com.operasoftware.Opera",
                "AddressBook", "1Password", "Bitwarden", "Slack", "discord", "Signal", "Telegram Desktop",
            ].map { support + $0 }
        // Foundation writes a hidden file beside the real one first when it saves in one step.
        return """
            (version 1)
            (allow default)
            (deny process-exec*)
            (allow process-exec* (literal \(text(program))))
            (deny appleevent-send)
            (deny file-write* \(folders(["Library", "Applications", "/Applications", "/Library", "/usr/local", "/opt"])))
            (allow file-write*
                \(folders([support + "winamp", support + "WinAmp-mac", "Library/Caches", "Library/Mobile Documents", "Library/CloudStorage"]))
                \(pattern(#"/Library/[^/]+/com\.khpeiris\.winamp"#)))
            (deny file-write* \(folders(["Library/LaunchAgents"])))
            (deny file-read-data file-write* \(pattern(#"/\."#)))
            (allow file-read-data file-write* \(folders([".Trash"])) \(pattern(#"/\.dat\.nosync"#)))
            (allow file-read-data (literal \(text(home + "/.CFUserTextEncoding"))))
            (deny file-read-data file-write* \(folders(secrets)))
            (deny file-write*
                (regex #"\\.(app|bundle|plugin|workflow|pkg|mpkg)(/|$)")
                (regex #"\\.(command|terminal|tool|sh|scpt|applescript|inetloc|fileloc)$"))
            """
    }
}
