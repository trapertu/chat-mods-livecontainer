import Foundation

private func fixture(_ i: Int) -> ProxyServerSettings {
    ProxyServerSettings(host: "server-\(i).invalid", port: 1080, connection: .socks5(username: nil, password: nil))
}

let servers = (0..<14).map(fixture)
let original = ProxySettings(enabled: true, servers: servers, activeServer: servers[4], useForCalls: true)
let encoder = JSONEncoder()
let decoder = JSONDecoder()
let originalData = try encoder.encode(original)
precondition(!String(decoding: originalData, as: UTF8.self).contains("exteraBookmarks"))
let legacy = try decoder.decode(ProxySettings.self, from: originalData)
precondition(legacy == original && legacy.chatModsBookmarks.pinned.isEmpty)
var sample = original
let bookOrder = [8, 1, 5, 7, 11, 0, 9, 3, 10, 4]
for i in bookOrder { precondition(sample.chatModsBookmarks.setPinned(servers[i], true)) }
precondition(!sample.chatModsBookmarks.setPinned(servers[2], true))
precondition(sample.chatModsBookmarks.setPinned(servers[8], true))
precondition(sample.servers == original.servers && sample.effectiveActiveServer == original.effectiveActiveServer)
let pinned = bookOrder.map { servers[$0] }
let ordinary = [2, 6, 12, 13].map { servers[$0] }
precondition(sample.chatModsBookmarks.ordered(sample.servers) == pinned + ordinary)
sample.chatModsBookmarks.rename(servers[1], to: "   Дом\n\u{202e}  ")
sample.chatModsBookmarks.rename(servers[2], to: "Работа 👨‍👨‍👦")
sample.chatModsBookmarks.rename(servers[6], to: String(repeating: "я", count: 100))
precondition(sample.chatModsBookmarks.name(for: servers[1]) == "Дом")
precondition(sample.chatModsBookmarks.name(for: servers[2]) == "Работа 👨‍👨‍👦")
precondition(sample.chatModsBookmarks.name(for: servers[6])?.count == 64)
sample.chatModsBookmarks.rename(servers[6], to: " \t   ")
precondition(sample.chatModsBookmarks.name(for: servers[6]) == nil)
let roundTrip = try decoder.decode(ProxySettings.self, from: encoder.encode(sample))
precondition(roundTrip == sample && roundTrip != original)
let archive = try encoder.encode(sample.chatModsBookmarks.records(for: sample.servers))
let metadata = try JSONSerialization.jsonObject(with: archive) as! [[String: Any]]
precondition(metadata.count == 11)
for entry in metadata { precondition(Set(entry.keys).isSubset(of: ["name", "index", "pinned"])) }
precondition(!String(decoding: archive, as: UTF8.self).contains("server-"))
let malformed = [ChatModsProxyBookmarkRecord(index: -1, name: "no", pinned: true), .init(index: 35, name: "no", pinned: true)] +
    (0..<14).map { ChatModsProxyBookmarkRecord(index: $0, name: nil, pinned: true) } +
    [ChatModsProxyBookmarkRecord(index: 0, name: "duplicate", pinned: false)]
let repaired = ChatModsProxyBookmarks(records: malformed, servers: servers)
precondition(repaired.pinned == Array(servers.prefix(10)) && repaired.name(for: servers[0]) == nil)
var moves = 0
for from in 0..<14 {
    for to in -1...14 {
        var changed = sample
        let previous = changed.chatModsBookmarks.ordered(servers)
        let target = previous.indices.contains(to) ? previous[to] : nil
        let server = previous[from]
        changed.chatModsBookmarks.move(server, relativeTo: target, after: from < to, servers: &changed.servers)
        let actual = changed.chatModsBookmarks.ordered(changed.servers)
        var expected = previous
        let dest = from < 10 ? min(9, max(0, to)) : min(13, max(10, to))
        expected.remove(at: from)
        expected.insert(server, at: dest)
        precondition(actual == expected && Set(changed.servers) == Set(servers))
        precondition(changed.effectiveActiveServer == original.effectiveActiveServer)
        let restored = try decoder.decode(ProxySettings.self, from: encoder.encode(changed))
        precondition(restored == changed && restored.chatModsBookmarks.ordered(restored.servers) == expected)
        moves += 1
    }
}
sample.chatModsBookmarks.replace(servers[1], with: fixture(25))
sample.servers[1] = fixture(25)
precondition(sample.chatModsBookmarks.name(for: fixture(25)) == "Дом" && sample.chatModsBookmarks.pinned[1] == fixture(25))
sample.chatModsBookmarks.remove(fixture(25))
precondition(sample.chatModsBookmarks.name(for: fixture(25)) == nil && !sample.chatModsBookmarks.isPinned(fixture(25)))
precondition(sample.chatModsBookmarks.setPinned(servers[2], true))
let duplicate = sample.chatModsBookmarks.ordered(sample.servers + sample.servers)
precondition(duplicate.count == sample.servers.count)
print("Local proxy names, 10 pins, legacy settings and \(moves) reorder/round-trip combinations passed")

