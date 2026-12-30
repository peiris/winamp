import AppKit

// Teaches the AI agents on this Mac to make skins, by adding a skill to the folders they read.
// The lockdown keeps the player out of those folders. Only a launch that hasn't started it yet can write
// there, and it can only write what came inside the app.
enum AgentSkill {
    // macOS drops the launch arguments when an app under a lockdown opens another copy, so the wish is left in a file.
    private static let wish = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true).appendingPathComponent(
        "Library/Application Support/winamp/AgentSkill")
    private static let refusal = wish.appendingPathExtension("off")
    private static let folders = [".agents/skills/winamp-skin", ".claude/skills/winamp-skin"].map {
        URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true).appendingPathComponent($0, isDirectory: true)
    }
    static var isAdded: Bool { folders.contains(where: isOurs) }

    private static func isOurs(_ folder: URL) -> Bool {
        FileManager.default.fileExists(atPath: folder.appendingPathComponent("winamp-app").path)
    }

    static func begin() {
        guard CommandLine.arguments.count == 1 else { return }
        if let text = try? String(contentsOf: wish, encoding: .utf8) {
            let date = (try? wish.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            try? FileManager.default.removeItem(at: wish)
            if let date, abs(date.timeIntervalSinceNow) < 15 {
                do {
                    if text == "add" {
                        try folders.forEach(add)
                        try? FileManager.default.removeItem(at: refusal)
                    } else {
                        try Data().write(to: refusal)
                        for folder in folders where isOurs(folder) { try FileManager.default.removeItem(at: folder) }
                    }
                    exit(0)
                } catch {
                    NSLog("Winamp couldn’t change its agent skill: %@", error.localizedDescription)
                    exit(1)
                }
            }
        }
        guard !FileManager.default.fileExists(atPath: refusal.path) else { return }
        for folder in folders { try? add(folder) }
    }

    private static func add(_ folder: URL) throws {
        guard let source = Bundle.main.url(forResource: "AgentSkill", withExtension: nil),
            let guide = Bundle.main.url(forResource: "SKINS", withExtension: "md")
        else { throw SkinError("The skill is missing from the app.") }
        let files = FileManager.default
        if files.fileExists(atPath: folder.path), !isOurs(folder) {
            throw SkinError("There is already another skill in " + folder.path)
        }
        let parent = folder.deletingLastPathComponent()
        try files.createDirectory(at: parent, withIntermediateDirectories: true)
        let fresh = parent.appendingPathComponent(".winamp-skin-\(getpid())", isDirectory: true)
        defer { try? files.removeItem(at: fresh) }
        try files.copyItem(at: source, to: fresh)
        let text = try String(contentsOf: guide, encoding: .utf8).replacing(
            "/Applications/Winamp.app", with: Bundle.main.bundlePath)
        try Data(text.utf8).write(to: fresh.appendingPathComponent("skin-guide.md"))
        try Data(Bundle.main.bundlePath.utf8).write(to: fresh.appendingPathComponent("winamp-app"))
        if files.fileExists(atPath: folder.path) { try files.removeItem(at: folder) }
        try files.moveItem(at: fresh, to: folder)
    }

    static func toggle() {
        let adding = !isAdded
        try? Data((adding ? "add" : "remove").utf8).write(to: wish)
        let options = NSWorkspace.OpenConfiguration()
        options.createsNewApplicationInstance = true
        options.activates = false
        options.addsToRecentItems = false
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: options)
        finish(adding, tries: 40)
    }
    private static func finish(_ adding: Bool, tries: Int) {
        guard folders.allSatisfy({ isOurs($0) == adding }) else {
            guard tries > 0 else {
                PlayerDialog(
                    "AI Agents", text: "Couldn’t change the skill. Another one named winamp-skin may be in the way in "
                        + "~/.agents/skills or ~/.claude/skills."
                ).showError()
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { finish(adding, tries: tries - 1) }
            return
        }
        guard adding else {
            app.flash("AI agents no longer make skins", seconds: 4)
            return
        }
        PlayerDialog(
            "AI Agents",
            text: """
                AI agents on this Mac can now make skins. Start a new chat in Claude Code, Codex, Gemini CLI or \
                another agent, add a picture and ask in your own words, such as:

                Design a Winamp skin using this picture
                """
        ).run()
    }
}
