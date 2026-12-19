import Foundation

// Each Postbox owns its own serialized value. Check all switch combinations,
// including deactivation, restoring a preset and a cold start.
let encoder = JSONEncoder()
let decoder = JSONDecoder()
let fresh = ChatModsGhostSettings()
precondition(!fresh.enabled && !fresh.hidesOnline && !fresh.hidesTyping && !fresh.hidesReads(isSecretChat: false))
for mask in 0..<8 {
    var first = fresh
    first.set(.enabled, true)
    first.set(.online, mask & 1 != 0)
    first.set(.reads, mask & 2 != 0)
    first.set(.typing, mask & 4 != 0)
    precondition(first.enabled == (mask != 0))
    precondition(first.hidesOnline == (mask & 1 != 0))
    precondition(first.hidesReads(isSecretChat: false) == (mask & 2 != 0))
    precondition(first.hidesTyping == (mask & 4 != 0))
    precondition(!first.hidesReads(isSecretChat: true))
    let accounts = try [encoder.encode(first), encoder.encode(fresh)]
    var restored = try decoder.decode(ChatModsGhostSettings.self, from: accounts[0])
    let other = try decoder.decode(ChatModsGhostSettings.self, from: accounts[1])
    precondition(first == restored && other == fresh)
    restored.set(.enabled, false)
    precondition(!restored.hidesOnline && !restored.hidesTyping && !restored.hidesReads(isSecretChat: false))
    restored.set(.enabled, true)
    if mask == 0 {
        precondition(restored.hidesOnline && restored.hidesTyping && restored.hidesReads(isSecretChat: false))
    } else {
        precondition(restored == first)
    }
}
print("Ayu settings checks passed")

let oldJSON = Data(#"{"enabled":true,"online":false,"typing":false,"reads":true}"#.utf8)
let old = try decoder.decode(ChatModsGhostSettings.self, from: oldJSON)
precondition(old.enabled && old.reads && !old.online && !old.typing)
precondition(!old.readOnAction && !old.stories && !old.playback)
for bits in 0..<64 {
    var preset = ChatModsGhostSettings()
    for (offset, option) in [ChatModsGhostSettings.Option.online, .reads, .typing, .stories, .playback, .readOnAction].enumerated() {
        preset.set(option, (bits & (1 << offset)) != 0)
    }
    preset.set(.enabled, true)
    let decoded = try decoder.decode(ChatModsGhostSettings.self, from: encoder.encode(preset))
    precondition(decoded == preset)
    precondition(decoded.hidesStoryViews == (bits & 8 != 0))
    precondition(decoded.hidesPlayback(isSecretChat: false, hasTimer: false) == (bits & 16 != 0))
    precondition(!decoded.hidesPlayback(isSecretChat: true, hasTimer: false))
    precondition(!decoded.hidesPlayback(isSecretChat: false, hasTimer: true))
    let reads = decoded.reads && decoded.readOnAction
    for secret in [true, false] {
        for success in [true, false] {
            for scheduled in [true, false] {
                let bound = decoded.receiptId(captured: 41, isSecretChat: secret, delivered: success, scheduled: scheduled)
                precondition(bound == ((reads && !secret && success && !scheduled) ? 41 : nil))
            }
        }
    }
    for badId: Int32? in [nil, 0, -4] {
        precondition(decoded.receiptId(captured: badId, isSecretChat: false, delivered: true, scheduled: false) == nil)
    }
    preset.set(.enabled, false)
    precondition(!preset.readsOnAction(isSecretChat: false) && !preset.hidesStoryViews && !preset.hidesPlayback(isSecretChat: false, hasTimer: false))
    preset.set(.enabled, true)
    precondition(preset == decoded)
}
print("Ghost migration, action boundaries, playback exceptions and account presets passed")
