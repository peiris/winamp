import AVFoundation
import CoreAudio

enum AudioOutput {
    struct Device {
        let id: AudioDeviceID
        let uid: String
        let name: String
    }
    static var chosen: String?
    static var present: Device? { chosen.flatMap { uid in devices().first { $0.uid == uid } } }

    private static func address(_ selector: AudioObjectPropertySelector, output: Bool = false)
        -> AudioObjectPropertyAddress
    {
        AudioObjectPropertyAddress(
            mSelector: selector, mScope: output ? kAudioObjectPropertyScopeOutput : kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
    }
    private static func text(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var at = address(selector)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &at, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }
    private static func hasOutput(_ id: AudioDeviceID) -> Bool {
        var at = address(kAudioDevicePropertyStreamConfiguration, output: true)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &at, 0, nil, &size) == noErr, size > 0 else { return false }
        let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { raw.deallocate() }
        guard AudioObjectGetPropertyData(id, &at, 0, nil, &size, raw) == noErr else { return false }
        let list = UnsafeMutableAudioBufferListPointer(raw.assumingMemoryBound(to: AudioBufferList.self))
        return list.contains { $0.mNumberChannels > 0 }
    }
    static func devices() -> [Device] {
        var at = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &at, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &at, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.filter(hasOutput).compactMap { id in
            guard let uid = text(id, kAudioDevicePropertyDeviceUID), let name = text(id, kAudioObjectPropertyName)
            else { return nil }
            return Device(id: id, uid: uid, name: name)
        }
    }
    private static var systemDefault: AudioDeviceID? {
        var at = address(kAudioHardwarePropertyDefaultOutputDevice)
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &at, 0, nil, &size, &id)
        return status == noErr && id != 0 ? id : nil
    }
    // An engine follows the system until it is given a device, so one that was moved needs the default by name.
    static func route(_ engine: AVAudioEngine, back: Bool = false) {
        guard var id = present?.id ?? (back ? systemDefault : nil), let unit = engine.outputNode.audioUnit else { return }
        AudioUnitSetProperty(
            unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &id,
            UInt32(MemoryLayout<AudioDeviceID>.size))
    }
}

extension App {
    func setOutput(_ uid: String?) {
        prefs.outputDevice = uid
        AudioOutput.chosen = uid
        stream?.audioOutputDeviceUniqueID = AudioOutput.present?.uid
        if let deck {
            deck.engine.stop()
            deck.rerouted = true
            deck.interrupted?()
        }
        flash("Output: " + (AudioOutput.present?.name ?? "System Default"))
    }
}
