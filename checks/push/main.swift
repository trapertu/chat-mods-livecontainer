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
precondition(!ChatModsPushProfile.unavailable.sandbox)
precondition(ChatModsPushProfile.resolve(signed: .production, embedded: .development) == .production)
precondition(ChatModsPushProfile.resolve(signed: .development, embedded: .unavailable) == .development)
precondition(ChatModsPushProfile.resolve(signed: .unavailable, embedded: .development) == .development)

// Thin arm64 fixture with one LC_CODE_SIGNATURE and a single XML entitlement slot.
private func image(_ id: String, _ env: String?) -> Data {
    var values = ["application-identifier": id]
    values["aps-environment"] = env
    let xml = try! PropertyListSerialization.data(fromPropertyList: values, format: .xml, options: 0)
    let length = UInt32(xml.count + 28)
    let header: [UInt32] = [0xfeedfacf, 0x0100000c, 0, 2, 1, 16, 0, 0, 0x1d, 16, 48, length]
    let blob: [UInt32] = [0xfade0cc0, length, 1, 5, 20, 0xfade7171, length - 20]
    return header.map { $0.littleEndian }.withUnsafeBytes { Data($0) }
        + blob.map { $0.bigEndian }.withUnsafeBytes { Data($0) } + xml
}
private func checkImages() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: url) }
    func inspect(_ data: Data) -> ChatModsPushProfile {
        try! data.write(to: url)
        return ChatModsPushProfile.readSignature(url, bundleId: appId)
    }
    let fixture = image("TEAM." + appId, "production")
    precondition(inspect(fixture) == .production)
    let matching = ChatModsPushProfile.inspectSignature(url, bundleId: appId)
    precondition(matching.identifierStatus == "Совпадает")
    precondition(!matching.identifierStatus.contains(appId))
    precondition(inspect(image("TEAM." + appId, "development")) == .development)
    precondition(inspect(image("TEAM." + appId, nil)) == .disabled)
    precondition(inspect(image("TEAM.wrong.id", "production")) == .otherApp)
    let different = ChatModsPushProfile.inspectSignature(url, bundleId: appId)
    precondition(different.bundlePattern == "wrong.id" && different.environment == .production)
    precondition(different.identifierStatus == "Не совпадает" && !different.identifierStatus.contains("wrong.id"))
    precondition(inspect(image("TEAM.wrong.id", "development")) == .otherApp)
    let sandbox = ChatModsPushProfile.inspectSignature(url, bundleId: appId)
    precondition(sandbox.profile == .otherApp && sandbox.environment == .development)
    precondition(ChatModsPushProfile.resolve(signed: sandbox.environment, embedded: .production).sandbox)
    precondition(inspect(image("TEAM.org.example.*", "production")) == .production)
    precondition(inspect(image("TEAM.*", "development")) == .development)
    precondition(ChatModsPushProfile.inspectSignature(url, bundleId: appId).identifierStatus == "Шаблон (*)")
    precondition(inspect(image("TEAM.bad id", "production")) == .unavailable)
    precondition(ChatModsPushProfile.inspectSignature(url, bundleId: appId).bundlePattern == nil)
    precondition(ChatModsPushProfile.inspectSignature(url, bundleId: appId).identifierStatus == "Нет данных")
    precondition(inspect(image("TEAM.", "production")) == .unavailable)
    precondition(ChatModsPushProfile.resolve(signed: .disabled, embedded: .production) == .disabled)
    for size in [0, 30, 39, 49, 61, 72, fixture.count - 1] {
        precondition(inspect(fixture.prefix(size)) == .unavailable)
    }
    for offset in [0, 20, 32, 36, 40, 48, 52, 56, 60, 64, 68, 72] {
        var damaged = fixture
        damaged.replaceSubrange(offset..<(offset + 4), with: [255, 255, 255, 255])
        precondition(inspect(damaged) == .unavailable)
    }
}
try checkImages()
ChatModsPushProfile.update(registered: false, error: 3000)
precondition(!ChatModsPushProfile.registered && ChatModsPushProfile.errorCode == 3000)
ChatModsPushProfile.update(registered: true)
precondition(ChatModsPushProfile.registered && ChatModsPushProfile.errorCode == nil)
print("APNs profile and registration status checks passed")

typealias Refresh = ChatModsBackgroundRefresh
precondition(Refresh.identifier(bundle: appId, allowed: [appId + ".refresh", appId + ".cleanup"], modes: ["fetch"]) == appId + ".refresh")
precondition(Refresh.identifier(bundle: "changed.by.signer", allowed: [appId + ".refresh", appId + ".upload.*"], modes: ["audio", "fetch"]) == appId + ".refresh")
precondition(Refresh.identifier(bundle: appId, allowed: ["one.refresh", "two.refresh"], modes: ["fetch"]) == nil)
precondition(Refresh.identifier(bundle: appId, allowed: ["*.refresh", appId + ".cleanup"], modes: ["fetch"]) == nil)
precondition(Refresh.identifier(bundle: appId, allowed: [appId + ".refresh"], modes: ["processing"]) == nil)
precondition(Refresh.interval == 900 && Refresh.budget > 0 && Refresh.budget < 30)
let t0 = Date(timeIntervalSince1970: 1_800_000_000)
let t1 = t0.addingTimeInterval(12)
Refresh.markScheduled(true)
Refresh.record(.running, now: t0)
Refresh.record(.completed, now: t1)
Refresh.record(.running, now: t1.addingTimeInterval(900))
Refresh.record(.timedOut, now: t1.addingTimeInterval(924))
precondition(Refresh.lastStarted == t1.addingTimeInterval(900))
precondition(Refresh.lastCompleted == t1 && Refresh.result == .timedOut && Refresh.scheduled)
Refresh.markScheduled(false)
precondition(!Refresh.scheduled)
print("Background refresh permission, re-signing, timeout and completion diagnostics passed")
