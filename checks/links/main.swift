import Foundation

typealias Links = ChatModsSettingsLinks
let all = Links.all
precondition(all.count >= 120)
precondition(Set(all.map { $0.alias }).count == all.count)
let suite = "org.exteragram.links." + UUID().uuidString
let defaults = UserDefaults(suiteName: suite)!
defer { defaults.removePersistentDomain(forName: suite) }
for item in all {
    precondition(Links.resolve(item.url) == item)
    precondition(Links.destination(path: item.path) == item)
    precondition(Links.resolve(item.url.replacingOccurrences(of: "https://", with: "")) == item)
    precondition(Links.resolve(item.url.replacingOccurrences(of: "t.me/exteraSettings", with: "T.ME/exterasettings")) == item)
    precondition(Links.byName(item.alias) == item)
    if let title = item.title {
        precondition(Links.find(page: item.page, title: title) == item, item.alias)
        precondition(Links.find(page: item.page, title: title + "   1/4 ⌃") == item, item.alias)
    } else {
        precondition(Links.find(page: .home, title: item.page.rawValue) == item)
    }
}
let prefix = "https://t.me/exteraSettings?s="
for url in [
    "https://t.me.fake.invalid/exteraSettings?s=chats", "https://m.t.me/exteraSettings?s=chats",
    "https://t.me@fake.invalid/exteraSettings?s=chats", "https://user@t.me/exteraSettings?s=chats",
    "https://t.me:8080/exteraSettings?s=chats", "https://t.me/exteraSettings/more?s=chats",
    "https://t.me/exteraSettings", "https://t.me/exteraSettings?p=anything&s=chats",
    "https://t.me/anything?s=chats", "file://t.me/exteraSettings?s=chats",
    prefix, prefix + "unknown", prefix + "chats#anything", prefix + "chats&s=other",
    prefix + "chats&value=1", prefix + "plugins", prefix + "aiChat", prefix + "chat/../other",
    prefix + "deleteAccount", prefix + "chats%0a", prefix + String(repeating: "a", count: 300)
] {
    precondition(Links.resolve(url) == nil, url)
}
precondition(Links.resolve(prefix + "feedWidePosts")?.group == "Широкие посты")
precondition(Links.resolve(prefix + "videoMessagesCamera")?.page == .chats)
let cameraGroup = Links.resolve(prefix + "cameraSettings")!
precondition(cameraGroup.title == "Расширенные настройки")
for child in ["seamlessSwitching", "extendedFramesPerSecond", "cameraStabilization", "cameraMirrorMode", "Camera-ExtendedSettings-StartWithWideAngle"] {
    precondition(Links.resolve(prefix + child)?.group == cameraGroup.title)
}
let day = Date(timeIntervalSince1970: 1_800_000_000)
for alias in Links.newAliases {
    precondition(Links.isNew(alias, now: day, defaults: defaults))
    precondition(Links.isNew(alias, now: day.addingTimeInterval(86400), defaults: defaults))
    precondition(!Links.isNew(alias, now: day.addingTimeInterval(86401), defaults: defaults))
    precondition(!Links.isNew(alias, now: day, defaults: defaults))
}
precondition(!Links.isNew("chatSettings", now: day, defaults: defaults))
precondition(!Links.badge(page: .appearance, title: "Секции", defaults: defaults))
precondition(defaults.persistentDomain(forName: suite)?.keys.allSatisfy { $0.hasPrefix("ChatMods.new.") } == true)
print("\(all.count) exteraSettings destinations, URL boundaries, read-only routing and \(Links.newAliases.count) one-day badges passed")

