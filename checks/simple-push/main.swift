import Foundation

let random = (0..<128).map { _ in ChatModsSimplePushChannel() }
precondition(Set(random.map(\.topic)).count == random.count)
let encoder = JSONEncoder()
let decoder = JSONDecoder()
for channel in random {
    let route = ChatModsPushRoute.simple(channel)
    precondition(route.tokenType == 4 && route.token == "https://ntfy.sh/" + channel.topic)
    precondition(channel.pairingCode == "EXS1." + channel.topic.dropFirst(2) && channel.pairingCode.count == 53)
    let stored = try encoder.encode(channel)
    let saved = try decoder.decode(ChatModsSimplePushChannel.self, from: stored)
    precondition(channel == saved && ChatModsPushRoute.simple(saved).token == route.token)
    precondition(route.registrationSecret().count == 256)
}
let valid = random[0].topic
for invalid in [String(valid.dropFirst()), String(valid.dropLast()), valid + "/a", valid + "?auth=1",
                valid + "\n", valid.uppercased(), "eg" + String(repeating: "/", count: 48),
                "https://example.org", "eg" + String(repeating: "A", count: 48)] {
    let data = try encoder.encode(invalid)
    precondition((try? decoder.decode(ChatModsSimplePushChannel.self, from: data)) == nil)
}
for mode in [false, true] {
    let direct = ChatModsPushRoute.web("{}", privatePreview: mode)
    precondition(direct.tokenType == 10 && direct.token == "{}" && direct.registrationSecret().count == (mode ? 256 : 0))
}
precondition(ChatModsWebPushRPC.failure(code: 400, description: "APP_PUSH_APIKEY_MISSING") == "RPC 400 APP_PUSH_APIKEY_MISSING")
precondition(ChatModsWebPushRPC.failure(code: 400, description: random[0].endpoint) == "RPC 400")
print("Simple Push and Web Push use distinct token types. Verified 128 channel round trips and rejection of malformed endpoints.")
