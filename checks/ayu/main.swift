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

var extra = old
precondition(!extra.schedule && !extra.restoresOffline && !extra.sendsSilently && !extra.promptsForStories)
extra.set(.readOnAction, true)
extra.set(.schedule, true)
precondition(!extra.readOnAction && extra.schedule)
for secret in [true, false] {
    for scheduled in [true, false] {
        for template in [true, false] {
            let delay = extra.schedulingDelay(isSecretChat: secret, alreadyScheduled: scheduled, isTemplate: template)
            precondition(delay == (secret || scheduled || template ? nil : 12))
        }
    }
}
extra.set(.readOnAction, true)
precondition(!extra.schedule && extra.readsOnAction(isSecretChat: false))
extra.set(.offlineAfterAction, true)
precondition(!extra.restoresOffline)
extra.set(.online, true)
precondition(extra.restoresOffline)
extra.set(.askBeforeStories, true)
precondition(!extra.promptsForStories)
extra.silence = .whileHidden
precondition(extra.sendsSilently)
extra.set(.enabled, false)
precondition(extra.promptsForStories && !extra.restoresOffline && !extra.sendsSilently)
extra.silence = .always
precondition(extra.sendsSilently)
let roundTrip = try decoder.decode(ChatModsGhostSettings.self, from: encoder.encode(extra))
precondition(roundTrip == extra)
print("Ayu silent modes, offline, schedule exclusions and story prompt passed")

precondition(fresh.pinnedCount == 0 && old.pinnedCount == 0)
for mask in 0..<64 {
    var privacy = ChatModsGhostSettings()
    for (index, option) in ChatModsGhostSettings.pinnable.enumerated() where mask & (1 << index) != 0 {
        privacy.setPinned(option, true)
    }
    privacy.set(.askBeforeStories, true)
    privacy.set(.enabled, true)
    privacy.set(.enabled, false)
    let pins = try decoder.decode(ChatModsGhostSettings.self, from: encoder.encode(privacy))
    precondition(pins == privacy && !pins.enabled)
    precondition(pins.hidesOnline == (mask & 3 != 0) && pins.restoresOffline == (mask & 2 != 0))
    precondition(pins.hidesReads(isSecretChat: false) == (mask & 4 != 0))
    precondition(pins.hidesTyping == (mask & 8 != 0) && pins.hidesStoryViews == (mask & 16 != 0))
    precondition(pins.hidesPlayback(isSecretChat: false, hasTimer: false) == (mask & 32 != 0))
    precondition(!pins.hidesReads(isSecretChat: true) && !pins.hidesPlayback(isSecretChat: true, hasTimer: false))
    precondition(pins.promptsForStories == !pins.hidesStoryViews && !pins.readsOnAction(isSecretChat: false))
    privacy.set(.online, false)
    precondition(!privacy.isPinned(.online) && !privacy.isPinned(.offlineAfterAction))
    for item in ChatModsGhostSettings.pinnable { privacy.setPinned(item, false) }
    privacy.setPinned(.enabled, true)
    privacy.setPinned(.schedule, true)
    precondition(privacy.pinnedCount == 0 && !privacy.enabled && !privacy.schedule && !privacy.hidesTyping)
}
print("All 64 per-account pin combinations, primary switch, persistence and dependency checks passed")

do {
    precondition(!fresh.autoReadChannels && !old.autoReadChannels)
    var channels = fresh
    channels.set(.autoReadChannels, true)
    precondition(channels.autoReadChannels && !channels.enabled)
    let restored = try decoder.decode(ChatModsGhostSettings.self, from: encoder.encode(channels))
    precondition(restored == channels && restored.autoReadChannels)
    channels.set(.enabled, true)
    channels.set(.readOnAction, true)
    precondition(channels.autoReadChannels && channels.hidesReads(isSecretChat: false))
    channels.setPinned(.reads, true)
    channels.set(.enabled, false)
    precondition(channels.autoReadChannels && channels.hidesReads(isSecretChat: false))
    channels.setPinned(.reads, false)
    precondition(channels.autoReadChannels)
    channels.set(.autoReadChannels, false)
    precondition(!channels.autoReadChannels)
}
print("Ayu channel auto-read defaults, account persistence and read protection passed")

for pinned in [false, true] {
    for enabled in [false, true] {
        var settings = fresh
        settings.set(.enabled, !pinned)
        settings.setPinned(.reads, pinned)
        settings.set(.autoReadChannels, enabled)
        precondition(settings.hidesReads(isSecretChat: false))
        for visible in [false, true] {
            for broadcast in [false, true] {
                precondition(settings.allowsVisibleChannelRead(isVisible: visible, isBroadcast: broadcast) == (enabled && visible && broadcast))
            }
        }
    }
}
print("Visible channel exception passed with active and pinned read protection")
