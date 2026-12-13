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
