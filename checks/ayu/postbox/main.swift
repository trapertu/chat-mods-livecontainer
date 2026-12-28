import Foundation

// The app saves the entire ghost preset in a Postbox PreferencesEntry on each
// action. JSONEncoder alone cannot catch unsupported Postbox containers.
private struct BeforeInteractionSettings: Encodable {
    let enabled = true
    let reads = true
    let online = false
    let typing = false
}

private struct FutureSettings: Encodable {
    let enabled = true
    let reads = true
    let silence: Int32 = 404
    let pins: [Int32] = [-1, 9999, ChatModsGhostSettings.Option.reads.rawValue, ChatModsGhostSettings.Option.reads.rawValue]
}

private func persisted(_ value: ChatModsGhostSettings) -> ChatModsGhostSettings {
    guard let entry = PreferencesEntry(value),
          let decoded = PreferencesEntry(data: entry.data).get(ChatModsGhostSettings.self) else {
        fatalError("Postbox could not restore the stored Ayu preset")
    }
    precondition(decoded == value, "Ayu changed after being saved")
    precondition(PreferencesEntry(decoded)?.data == entry.data, "Repeated writes must be stable")
    return decoded
}

let legacy = PreferencesEntry(BeforeInteractionSettings())!.get(ChatModsGhostSettings.self)!
precondition(!legacy.autoReadChannels)
precondition(legacy.enabled && legacy.reads && !legacy.online && !legacy.typing)
precondition(!legacy.readOnAction && !legacy.offlineAfterAction && !legacy.stories && !legacy.playback)
precondition(legacy.silence == .never && legacy.pinnedCount == 0)
let future = PreferencesEntry(FutureSettings())!.get(ChatModsGhostSettings.self)!
precondition(future.silence == .never && future.isPinned(.reads) && future.pinnedCount == 1)
let allOptions: [ChatModsGhostSettings.Option] = [
    .enabled, .online, .offlineAfterAction, .reads, .readOnAction,
    .typing, .stories, .playback, .schedule, .askBeforeStories, .autoReadChannels
]
var writes = 0
for mode in ChatModsGhostSettings.Silence.allCases {
    for mask in 0..<64 {
        var preset = ChatModsGhostSettings()
        preset.set(.enabled, true)
        preset.silence = mode
        for (index, pin) in ChatModsGhostSettings.pinnable.reversed().enumerated() where mask & (1 << index) != 0 {
            preset.setPinned(pin, true)
        }
        let stored = persisted(preset)
        precondition(stored.silence == mode)
        for option in allOptions {
            var changed = stored
            for value in [true, false, true] {
                changed.set(option, value)
                changed = persisted(changed)
                writes += 1
            }
        }
        for option in ChatModsGhostSettings.pinnable {
            var changed = stored
            for value in [true, false] {
                changed.setPinned(option, value)
                changed = persisted(changed)
                precondition(changed.isPinned(option) == value)
                writes += 1
            }
        }
    }
}
print("Postbox passed \(writes) Ayu setting changes across all switches, pins and silent modes, including old and unknown fields")
