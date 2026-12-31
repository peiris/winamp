import AppKit

extension App {
    var skinSounds: Bool {
        get { prefs.skinSounds ?? true }
        set { prefs.skinSounds = newValue }
    }
    // A sound can be named for one control, or for "click", "hover", "menu", "start" and "track".
    @discardableResult
    func playSound(_ names: String...) -> Bool {
        let sounds = SkinTheme.current.sounds
        guard !sounds.isEmpty, skinSounds, !testing, !SkinPreview.isRequested, !prefs.muted,
            let sound = names.lazy.compactMap({ sounds[$0] }).first
        else { return false }
        sound.stop()
        sound.volume = Float(prefs.volume) / 100
        sound.playbackDeviceIdentifier = AudioOutput.present?.uid
        return sound.play()
    }
}
