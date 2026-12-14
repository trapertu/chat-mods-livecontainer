import Foundation

private func profile(_ app: String, _ environment: String?) -> Data {
    var values = ["application-identifier": app]
    values["aps-environment"] = environment
    let body = try! PropertyListSerialization.data(fromPropertyList: ["Entitlements": values], format: .xml, options: 0)
    return Data([0x30, 0x82, 0xff]) + body + Data([0xfe, 0xff])
}

let appId = "org.example.client"
func read(_ data: Data) -> ChatModsPushProfile {
    ChatModsPushProfile.read(data, bundleId: appId)
}
let prod = read(profile("TEAM.org.example.client", "production"))
let dev = read(profile("TEAM.org.example.client", "development"))
precondition(prod == .production && !prod.sandbox)
precondition(dev == .development && dev.sandbox)
precondition(read(profile("TEAM.*", nil)) == .disabled)
precondition(read(profile("TEAM.org.example.*", "production")) == .production)
precondition(read(profile("TEAM.org.other.*", "production")) == .otherApp)
precondition(read(profile("TEAM.org.example.client2", "production")) == .otherApp)
precondition(read(profile("TEAM.org.example.client", nil)) == .disabled)
precondition(read(profile("TEAM.org.example.client", "x")) == .unavailable)
precondition(read(Data("<plist".utf8)) == .unavailable)
precondition(read(Data()) == .unavailable)
precondition(read(Data(repeating: 0, count: 4194305)) == .unavailable)
ChatModsPushProfile.update(registered: false, error: 3000)
precondition(!ChatModsPushProfile.registered && ChatModsPushProfile.errorCode == 3000)
ChatModsPushProfile.update(registered: true)
precondition(ChatModsPushProfile.registered && ChatModsPushProfile.errorCode == nil)
print("APNs profile and registration status checks passed")
