import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

typealias Action = ChatModsMessageGestureAction
let prefs = UserDefaults.standard
let single = "ChatMods.gestures.swipeAction"
let list = "ChatMods.gestures.swipeActions"
let previous = prefs.dictionaryRepresentation()
defer {
    for key in [single, list] { prefs.set(previous[key], forKey: key) }
}
prefs.removeObject(forKey: single)
prefs.removeObject(forKey: list)
precondition(Action.swipeActions == [.reply])
prefs.set(Action.copy.rawValue, forKey: single)
precondition(Action.swipeActions == [.copy])
prefs.set(Action.disabled.rawValue, forKey: single)
precondition(Action.swipeActions.isEmpty)
prefs.set([2, 1, -8, 3, 2, 99], forKey: list)
precondition(Action.swipeActions == [.reply, .copy])
Action.setSwipeActions([.repeatText, .saveMessage, .translate, .delete])
precondition(Action.swipeActions == [.repeatText, .saveMessage, .translate, .delete])
precondition(prefs.integer(forKey: single) == Action.repeatText.rawValue)
Action.setSwipeActions([])
precondition(Action.swipeActions.isEmpty && prefs.integer(forKey: single) == 1)
var cursor = ChatModsSwipeCursor(loop: false, reversed: false)
precondition(cursor.update(count: 3, progress: 0.7, y: -60) == 0)
precondition(cursor.update(count: 3, progress: 1.0, y: 10) == 0)
precondition(cursor.update(count: 3, progress: 1.1, y: 53) == 0)
precondition(cursor.update(count: 3, progress: 1.1, y: 54) == 1)
precondition(cursor.update(count: 3, progress: 1.2, y: 90) == 2)
precondition(cursor.update(count: 3, progress: 1.2, y: 126) == 2)
precondition(cursor.update(count: 3, progress: 1.2, y: 90) == 1)
precondition(cursor.update(count: 3, progress: 0.8, y: 90) == 0)
var loop = ChatModsSwipeCursor(loop: true, reversed: true)
precondition(loop.update(count: 3, progress: 1.1, y: 0) == 0)
precondition(loop.update(count: 3, progress: 1.1, y: 44) == 2)
precondition(loop.update(count: 3, progress: 1.1, y: 8) == 0)
precondition(loop.update(count: 1, progress: 1.1, y: 120) == 0)
precondition(loop.update(count: 0, progress: 1.1, y: 200) == 0)
print("Message gesture configuration and cursor checks passed")

typealias Sticker = ChatModsStickerLayout
for width: CGFloat in [320, 390, 430, 768] {
    let sizes = Sticker.sizeRange.map { Sticker.side(width: width, maximum: 310, setting: $0) }
    precondition(sizes == sizes.sorted() && sizes.first! > 0 && sizes.last! <= 310)
}
precondition(Sticker.side(width: 390, maximum: 310, setting: 12) == 169)
precondition(Sticker.side(width: 390, maximum: 310, setting: -1) == 65)
precondition(Sticker.side(width: 390, maximum: 310, setting: 70) == 273)
precondition(Sticker.radius(shape: 0, messageRadius: 16) == 0)
precondition(Sticker.radius(shape: 1, messageRadius: 16) == 6)
precondition(Sticker.radius(shape: 2, messageRadius: 13) == 13)
let original = CGRect(x: 130, y: 120, width: 52, height: 18)
let image = CGRect(x: 90, y: 0, width: 100, height: 150)
let share = CGRect(x: 198, y: 108, width: 34, height: 34)
func status(_ incoming: Bool, shareButton: CGRect? = nil, reply: CGRect? = nil, right: CGFloat = 320) -> CGRect {
    Sticker.statusFrame(original: original, image: image, incoming: incoming, left: 8, right: right, share: shareButton, reply: reply)
}
precondition(status(true).minX == 194 && status(false).maxX == 86)
precondition(status(true, shareButton: share).minX == 236)
precondition(status(true, shareButton: share, right: 280) == original)
precondition(status(true, reply: share) == original)
print("Sticker sizing, shape and timestamp checks passed")

private func checkVideoCamera() {
    typealias Camera = ChatModsVideoCamera
    let suite = "ChatMods.CameraTests." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    precondition(Camera.allCases.map { $0.rawValue } == [0, 1, 2])
    precondition(Camera.selected(in: defaults) == .front)
    defaults.set(1, forKey: "ChatMods.camera")
    Camera.remember(front: true, in: defaults)
    precondition(Camera.selected(in: defaults) == .rear)
    defaults.set(true, forKey: "ChatMods.rememberCamera")
    Camera.remember(front: true, in: defaults)
    precondition(Camera.selected(in: defaults) == .front)
    Camera.ask.select(in: defaults)
    precondition(defaults.object(forKey: "ChatMods.lastFront") == nil)
    for front in [true, false, true] {
        Camera.remember(front: front, in: defaults)
        precondition(Camera.selected(in: defaults) == .ask)
        precondition(defaults.object(forKey: "ChatMods.lastFront") == nil)
    }
    defaults.set(false, forKey: "ChatMods.lastFront")
    precondition(Camera.selected(in: defaults) == .ask)
    Camera.front.select(in: defaults)
    precondition(Camera.selected(in: defaults) == .front)
    precondition(defaults.bool(forKey: "ChatMods.rememberCamera"))
    Camera.remember(front: false, in: defaults)
    precondition(Camera.selected(in: defaults) == .rear)
}
checkVideoCamera()
print("Round video camera selection and ask mode checks passed")

do {
    typealias Options = ChatModsRoundOptions
    let suite = "org.exteragram.camera.options." + UUID().uuidString
    let d = UserDefaults(suiteName: suite)!
    defer { d.removePersistentDomain(forName: suite) }
    let bits = [false, true]
    var probes = 0
    var checks = 0
    func supported(_ allowed: Bool) -> Bool {
        probes += 1
        return allowed
    }
    precondition(Options.Option.allCases.map { $0.enabled(in: d) } == [true, false, true, true, false])
    for modern in bits {
        for dual in bits {
            for ultra in bits {
                let shown = Options.visible(modern: modern, multiCam: dual, ultraWide: ultra)
                precondition(shown.contains(.seamless) == dual)
                precondition(shown.contains(.wide) == (ultra && modern))
                precondition(shown.count == (dual ? 1 : 0) + (modern ? 3 : 0) + (modern && ultra ? 1 : 0))
                for seamless in bits {
                    for high in bits {
                        for wide in bits {
                            d.set(seamless, forKey: "ChatMods.roundSeamless")
                            d.set(high, forKey: "ChatMods.round60fps")
                            d.set(wide, forKey: "ChatMods.roundWide")
                            let previous = probes
                            let blocked = modern && (high || (ultra && wide))
                            let allowed = Options.useDualCapture(supported: supported(dual && !blocked), defaults: d)
                            precondition(allowed == (seamless && dual && !blocked))
                            precondition(probes - previous == (seamless ? 1 : 0))
                            let message = Options.note(for: .seamless, modern: modern, ultraWide: ultra, defaults: d)
                            precondition(message.contains("Приостановлено") == (seamless && blocked))
                            precondition(message.contains("60 кадров/с") == (seamless && modern && high))
                            precondition(message.contains("0,5×") == (seamless && modern && ultra && wide))
                            precondition(Options.Option.seamless.enabled(in: d) == seamless)
                            checks += 1
                        }
                    }
                }
            }
        }
    }
    print("Round video group, 8 device profiles and \(checks) dual-camera combinations passed")
}

private func checkSettingsArchive() {
    typealias Archive = ChatModsSettingsArchive
    let name = "ChatMods.BackupTests." + UUID().uuidString
    let d = UserDefaults(suiteName: name)!
    defer { d.removePersistentDomain(forName: name) }
    d.set("PRIVATE_VALUE", forKey: "ChatMods.ayu.history")
    d.set("PRIVATE_VALUE", forKey: "ChatMods.push.token")
    d.set("PRIVATE_VALUE", forKey: "ChatMods.pills.custom")
    d.set(true, forKey: "ChatMods.round60fps")
    d.set(false, forKey: "ChatMods.roundSeamless")
    d.set(false, forKey: "ChatMods.roundMirror")
    d.set(2, forKey: "ChatMods.camera")
    d.set(25, forKey: "ChatMods.roundFlashWarmth")
    d.set(0, forKey: "ChatMods.roundFlashIntensity")
    d.set(20, forKey: "ChatMods.seek")
    d.set(24, forKey: "ChatMods.appearance.avatarRadius")
    d.set(2, forKey: "ChatMods.interfaceIconBase")
    d.set(3, forKey: "ChatMods.tabIcons")
    d.set("PRIVATE_VALUE", forKey: "ChatMods.interfaceIconPack")
    d.set(true, forKey: "ChatMods.seconds")
    let data = try! Archive(sections: [.camera, .appearance], defaults: d).data()
    let text = String(decoding: data, as: UTF8.self)
    precondition(!text.contains("PRIVATE_VALUE") && !text.contains("seconds"))
    let decoded = Archive(data: data)!
    precondition(Set(decoded.sections) == [.camera, .appearance])
    d.set(5, forKey: "ChatMods.appearance.avatarRadius")
    d.set(true, forKey: "ChatMods.lastFront")
    d.set(true, forKey: "ChatMods.roundWide")
    d.set(0, forKey: "ChatMods.camera")
    decoded.restore([.camera, .general], defaults: d)
    precondition(d.integer(forKey: "ChatMods.camera") == 2)
    precondition(d.integer(forKey: "ChatMods.roundFlashWarmth") == 25)
    precondition(d.object(forKey: "ChatMods.roundFlashIntensity") as? Int == 0)
    precondition(d.object(forKey: "ChatMods.roundMirror") as? Bool == false)
    precondition(d.object(forKey: "ChatMods.roundSeamless") as? Bool == false)
    precondition(d.object(forKey: "ChatMods.roundWide") == nil && d.object(forKey: "ChatMods.lastFront") == nil)
    precondition(d.integer(forKey: "ChatMods.appearance.avatarRadius") == 5 && d.bool(forKey: "ChatMods.seconds"))
    precondition(d.string(forKey: "ChatMods.interfaceIconPack") == "PRIVATE_VALUE")
    decoded.restore([.appearance], defaults: d)
    precondition(d.string(forKey: "ChatMods.interfaceIconPack") == "base.remix")
    precondition(d.integer(forKey: "ChatMods.tabIcons") == 3)
    Archive.clear([.appearance], defaults: d)
    precondition(d.object(forKey: "ChatMods.interfaceIconPack") == nil)
    precondition(d.object(forKey: "ChatMods.tabIcons") == nil)
    precondition(Archive(data: Data(repeating: 0, count: Archive.maxBytes + 1)) == nil)
    for invalid in [
        #"{"version":2,"sections":["camera"],"toggles":{},"numbers":{}}"#,
        #"{"version":1,"sections":["camera"],"toggles":{"push.token":true},"numbers":{}}"#,
        #"{"version":1,"sections":["camera"],"toggles":{"seconds":true},"numbers":{}}"#,
        #"{"version":1,"sections":["camera"],"toggles":{},"numbers":{"seek":17}}"#,
        #"{"version":1,"sections":["camera"],"toggles":{},"numbers":{"camera":7}}"#,
        #"{"version":1,"sections":["camera"],"toggles":{},"numbers":{"roundFlashWarmth":101}}"#,
        #"{"version":1,"sections":["camera","camera"],"toggles":{},"numbers":{}}"#,
        #"{"version":1,"sections":["unknown"],"toggles":{},"numbers":{}}"#
    ] {
        precondition(Archive(data: Data(invalid.utf8)) == nil)
    }
    d.set(false, forKey: "ChatMods.quickAttach")
    d.set(true, forKey: "ChatMods.quickStickers")
    let quick = try! Archive(sections: [.chats], defaults: d).data()
    d.removeObject(forKey: "ChatMods.quickAttach")
    d.removeObject(forKey: "ChatMods.quickStickers")
    Archive(data: quick)!.restore([.chats], defaults: d)
    precondition(d.object(forKey: "ChatMods.quickAttach") as? Bool == false)
    precondition(d.object(forKey: "ChatMods.quickStickers") as? Bool == true)
    Archive.clear(Set(Archive.Section.allCases), defaults: d)
    precondition(d.object(forKey: "ChatMods.quickAttach") == nil && d.object(forKey: "ChatMods.quickStickers") == nil)
    precondition(d.object(forKey: "ChatMods.camera") == nil && d.object(forKey: "ChatMods.seconds") == nil)
    precondition(d.string(forKey: "ChatMods.ayu.history") == "PRIVATE_VALUE")
    precondition(d.string(forKey: "ChatMods.push.token") == "PRIVATE_VALUE")
}
checkSettingsArchive()
print("Selective settings archive, validation and reset checks passed")

private func checkPlayerLyrics() {
    typealias Lyrics = ChatModsLyrics
    let lines = Lyrics.parseLRC("[ar:Artist]\n[00:04.25]Second\n[00:01.00][01:00.500]Repeated\n[offset:250]")
    precondition(lines.map { $0.time } == [0.75, 4, 60.25])
    precondition(Lyrics.activeIndex(at: 0, in: lines) == nil)
    precondition(Lyrics.activeIndex(at: 60.25, in: lines) == 2)
    precondition(Lyrics.activeIndex(at: 3.99, in: lines) == 0)
    precondition(Lyrics.activeIndex(at: 4, in: lines) == 1)
    let pair = Lyrics.parseLRC("[00:02]first\n[00:04]second")
    precondition(Lyrics.progress(at: 3, index: 0, in: pair, duration: 10) == 0.5)
    precondition(Lyrics.progress(at: 7, index: 1, in: pair, duration: 10) == 0.5)
    precondition(Lyrics.progress(at: 12, index: 1, in: pair, duration: 10) == 1)
    precondition(Lyrics.progress(at: .nan, index: 1, in: pair, duration: 10) == 0)
    precondition(Lyrics.progress(at: 1, index: 0, in: pair, duration: 10) == 0)
    precondition(Lyrics.activeIndex(at: 6, in: Lyrics.parseLRC("Plain\nText")) == nil)
    let mux = Data(#"{"meta":{"level":"word"},"lines":[{"start":1250,"words":[{"text":"a "},{"text":"b"}]},{"start":2100,"text":"c"}]}"#.utf8)
    let muxLines = Lyrics.Provider.lrcmux.parse(mux, duration: 180)
    precondition(muxLines.map { $0.time } == [1.25, 2.1] && muxLines.first?.text == "a b")
    let lrclib = Data(#"{"duration":187,"syncedLyrics":"[00:03.02]Test","plainLyrics":"Plain"}"#.utf8)
    precondition(Lyrics.Provider.lrclib.parse(lrclib, duration: 187).first?.text == "Test")
    precondition(Lyrics.Provider.lrclib.parse(lrclib, duration: 30).isEmpty)
    for provider in Lyrics.Provider.allCases {
        let url = provider.url(title: "One + Two & Three", artist: "А Б", duration: 180)!
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
        precondition(query.first?.value == "One + Two & Three" && query[1].value == "А Б")
        precondition(provider.parse(Data("{}".utf8), duration: 0).isEmpty)
        precondition(provider.parse(Data(repeating: 0, count: 1048577), duration: 1).isEmpty)
    }
}
checkPlayerLyrics()
print("Timed lyrics, seek, provider parsing and URL checks passed")

private func checkFeedFilters() {
    typealias Filters = ChatModsFeedFilters
    let name = "ChatMods.FeedTests." + UUID().uuidString
    let d = UserDefaults(suiteName: name)!
    defer { d.removePersistentDomain(forName: name) }
    var feed = Filters.read(account: 101, defaults: d)
    precondition(feed.includes(42) && feed.categories.isEmpty)
    feed.toggle(42)
    precondition(!feed.includes(42))
    precondition(!feed.create("  "))
    precondition(feed.create("  Music  "))
    precondition(!feed.create("music"))
    precondition(!feed.includes(42) && !feed.includes(13))
    feed.toggle(42)
    precondition(feed.includes(42) && !feed.includes(13))
    precondition(feed.matchesRole(creator: false, administrator: false))
    feed.role = .owner
    precondition(feed.matchesRole(creator: true, administrator: true))
    precondition(!feed.matchesRole(creator: false, administrator: true))
    feed.role = .admin
    precondition(feed.matchesRole(creator: false, administrator: true))
    precondition(!feed.matchesRole(creator: true, administrator: true))
    feed.save(account: 101, defaults: d)
    let other = Filters.read(account: 102, defaults: d)
    precondition(other.categories.isEmpty && other.includes(13) && other.role == nil)
    precondition(Filters.read(account: 101, defaults: d).role == .admin)
    feed = Filters.read(account: 101, defaults: d)
    precondition(feed.selected == "Music" && feed.includes(42) && !feed.includes(13))
    feed.selected = nil
    feed.toggle(42)
    feed.selected = "Music"
    precondition(!feed.includes(42))
    feed.toggle(42)
    precondition(feed.includes(42))
    feed.removeSelected()
    precondition(feed.categories.isEmpty && feed.selected == nil && feed.includes(13))
}
checkFeedFilters()
print("Channel feed filter and account isolation checks passed")

private func testRootTabs() {
    typealias Navigation = ChatModsNavigation
    typealias Tab = Navigation.Tab
    let suite = "exteraGram.tab-layout." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    var plan = Navigation.read(defaults: defaults)
    precondition(plan == Navigation())
    plan.move(from: 5, to: 0)
    plan.initial = .calls
    plan.mode = .floating
    plan.setHidden(true, for: .contacts)
    plan.setHidden(true, for: .chats)
    plan.setHidden(true, for: .settings)
    precondition(plan.hidden == Set([.contacts]))
    plan.save(defaults: defaults)
    precondition(Navigation.read(defaults: defaults) == plan)
    let available: Set<Tab> = [.contacts, .chats, .settings, .feed]
    let order = plan.visible(available: available)
    precondition(order == [.settings, .chats, .feed])
    precondition(plan.initialIndex(visible: order, restoringSettings: false) == 1)
    precondition(plan.initialIndex(visible: order, restoringSettings: true) == 0)
    plan.setHidden(true, for: .calls)
    precondition(plan.initial == .chats)
    plan.setHidden(false, for: .contacts)
    let malformed = Navigation(order: [.settings, .settings, .feed, .feed], hidden: Set(Tab.allCases))
    precondition(malformed.visible(available: Set(Tab.allCases)) == [.settings, .chats])
    precondition(malformed.order.count == Tab.allCases.count)
    precondition(Navigation.decodeOrder(112345) == nil && Navigation.decodeOrder(-12345) == nil)
    var checks = 0
    func iterate(_ prefix: [Tab], _ remaining: [Tab]) {
        if remaining.isEmpty {
            let code = prefix.reduce(0) { $0 * 10 + $1.rawValue }
            precondition(Navigation.decodeOrder(code) == prefix)
            let current = Navigation(order: prefix, hidden: [.news, .feed], initial: .feed)
            let shown = current.visible(available: Set(Tab.allCases))
            precondition(shown[current.initialIndex(visible: shown, restoringSettings: false)] == .chats)
            precondition(shown[current.initialIndex(visible: shown, restoringSettings: true)] == .settings)
            checks += 1
        } else {
            for tab in remaining { iterate(prefix + [tab], remaining.filter { $0 != tab }) }
        }
    }
    iterate([], Tab.allCases)
    precondition(checks == 720)
    for width: CGFloat in [0, 320, 375, 390, 430, 850, 1024] {
        for count in 2...6 {
            for mode in Navigation.BarMode.allCases {
                for flags in 0...15 {
                    let layout = Navigation.BarLayout(mode: mode, width: width, itemCount: count, search: flags & 1 != 0, activeSearch: flags & 2 != 0, vertical: flags & 4 != 0, toolbar: flags & 8 != 0)
                    precondition(layout.width >= 0 && layout.width <= width)
                    precondition(layout.collapsed == (mode == .menu && flags < 2))
                    precondition(layout.compact == (mode == .floating && flags < 2))
                }
            }
        }
    }
    let backup = try! ChatModsSettingsArchive(sections: [.appearance], defaults: defaults).data()
    ChatModsSettingsArchive.clear([.appearance], defaults: defaults)
    precondition(Navigation.read(defaults: defaults) == Navigation())
    ChatModsSettingsArchive(data: backup)!.restore([.appearance], defaults: defaults)
    precondition(Navigation.read(defaults: defaults).mode == .floating)
    let badOrder = Data(#"{"version":1,"sections":["appearance"],"toggles":{},"numbers":{"navigation.order":123455}}"#.utf8)
    precondition(ChatModsSettingsArchive(data: badOrder) == nil)
    print("All 720 tab permutations, 1680 bar layouts, unavailable tabs and settings restoration passed")
}
testRootTabs()

do {
    typealias Plan = ChatModsDrawerPlan
    let suite = "check.drawer.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    var plan = Plan.read(defaults: defaults)
    precondition(plan.items == Plan.defaultItems && plan.sections.count == 2)
    precondition(Plan(encoded: []) == nil && Plan(encoded: [-1]) == nil)
    precondition(Plan(encoded: [14, 14]) == nil && Plan(encoded: [14, 999]) == nil)
    precondition(Plan(encoded: [14] + Array(repeating: -1, count: Plan.maxDividers + 1)) == nil)
    precondition(Plan(encoded: [-1, -1, 14, -1, -1, 6, -1])?.sections == [[.archive], [.contacts]])
    for entry in Plan.Item.allCases where entry != .divider {
        plan.add(entry)
        plan.add(entry)
        precondition(plan.items.filter { $0 == entry }.count == 1)
    }
    precondition(plan.hidden.isEmpty)
    for _ in 0..<20 { plan.add(.divider) }
    precondition(!plan.canAddDivider)
    for start in plan.items.indices {
        for end in plan.items.indices {
            var moved = plan
            moved.move(from: start, to: end)
            precondition(moved.items[end] == plan.items[start])
            precondition(Plan(encoded: moved.encoded) == moved)
            moved.move(from: end, to: start)
            precondition(moved == plan)
        }
    }
    for _ in 0..<50 { plan.remove(at: 0) }
    precondition(plan.actionCount == 1 && plan.sections.count == 1)
    plan.add(.profile)
    plan.add(.archive)
    plan.move(from: 0, to: plan.items.count - 1)
    plan.save(defaults: defaults)
    defaults.set(true, forKey: Plan.enabledKey)
    defaults.set(true, forKey: Plan.immersiveKey)
    let archive = ChatModsSettingsArchive(sections: [.appearance], defaults: defaults)
    let data = try archive.data()
    ChatModsSettingsArchive.clear([.appearance], defaults: defaults)
    precondition(Plan.read(defaults: defaults) == Plan() && !defaults.bool(forKey: Plan.enabledKey))
    let copy = ChatModsSettingsArchive(data: data)!
    copy.restore([.appearance], defaults: defaults)
    precondition(Plan.read(defaults: defaults) == plan && defaults.bool(forKey: Plan.enabledKey) && defaults.bool(forKey: Plan.immersiveKey))
    var malformed = try JSONSerialization.jsonObject(with: data) as! [String: Any]
    malformed["drawerItems"] = [14, 14, 2]
    let bad = try JSONSerialization.data(withJSONObject: malformed)
    precondition(ChatModsSettingsArchive(data: bad) == nil)
    let legacy = Data(#"{"sections":["appearance"],"version":1,"numbers":{},"toggles":{}}"#.utf8)
    precondition(ChatModsSettingsArchive(data: legacy) != nil)
    precondition(Plan.width(available: 0) == 0 && Plan.width(available: 320) == 264 && Plan.width(available: 428) == 300)
    precondition(Plan.settle(open: false, progress: 0.21, velocity: .zero))
    precondition(!Plan.settle(open: true, progress: 0.79, velocity: .zero))
    precondition(!Plan.settle(open: false, progress: 0.99, velocity: CGPoint(x: -520, y: 1)))
    precondition(Plan.settle(open: true, progress: 0.02, velocity: CGPoint(x: 520, y: 1)))
    precondition(!Plan.settle(open: false, progress: 0.02, velocity: CGPoint(x: 520, y: 800)))
    print("Side menu editing, 441 reorder pairs, archive compatibility and gesture thresholds passed")
}

do {
    typealias Mode = ChatModsPlayerMode
    let suite = "ChatMods.player.check." + UUID().uuidString
    let d = UserDefaults(suiteName: suite)!
    defer { d.removePersistentDomain(forName: suite) }
    precondition(Mode.allCases == [.cover, .lyrics, .queue])
    precondition(Mode.read(defaults: d) == .cover && !d.bool(forKey: Mode.enabledKey))
    precondition(Mode.lyricsAccess(hasSong: true, defaults: d) == .disabled)
    for value in [-1, 3, 500] {
        d.set(value, forKey: Mode.key)
        precondition(Mode.read(defaults: d) == .cover)
    }
    for mode in Mode.allCases {
        mode.save(defaults: d)
        precondition(Mode.read(defaults: d) == mode)
        precondition(!mode.title.isEmpty)
    }
    let network = "ChatMods.player.lyrics"
    d.set(true, forKey: network)
    precondition(Mode.lyricsAccess(hasSong: false, defaults: d) == .missingTrack)
    precondition(Mode.lyricsAccess(hasSong: true, defaults: d) == .available(["LRCLIB", "LrcMux"]))
    d.set(false, forKey: "ChatMods.player.LRCLIB")
    precondition(Mode.lyricsAccess(hasSong: true, defaults: d) == .available(["LrcMux"]))
    d.set(false, forKey: "ChatMods.player.LrcMux")
    precondition(Mode.lyricsAccess(hasSong: true, defaults: d) == .noSource)
    d.set(true, forKey: Mode.enabledKey)
    d.set(true, forKey: "ChatMods.player.miniColors")
    d.set(true, forKey: "ChatMods.profile.tint")
    let data = try ChatModsSettingsArchive(sections: [.appearance], defaults: d).data()
    precondition(!String(decoding: data, as: UTF8.self).contains("player.lyrics"))
    ChatModsSettingsArchive.clear([.appearance], defaults: d)
    precondition(Mode.read(defaults: d) == .cover && !d.bool(forKey: Mode.enabledKey))
    d.set(false, forKey: network)
    let archive = ChatModsSettingsArchive(data: data)!
    archive.restore([.appearance], defaults: d)
    precondition(Mode.read(defaults: d) == .queue && d.bool(forKey: Mode.enabledKey))
    precondition(d.bool(forKey: "ChatMods.player.miniColors") && !d.bool(forKey: "ChatMods.player.colors"))
    precondition(d.bool(forKey: "ChatMods.profile.tint"))
    precondition(Mode.lyricsAccess(hasSong: true, defaults: d) == .disabled)
    var invalid = try JSONSerialization.jsonObject(with: data) as! [String: Any]
    for mode in [-1, 3, Int.max] {
        invalid["numbers"] = ["player.mode": mode]
        let bad = try JSONSerialization.data(withJSONObject: invalid)
        precondition(ChatModsSettingsArchive(data: bad) == nil)
    }
    invalid["toggles"] = ["player.lyrics": true]
    invalid["numbers"] = ["player.mode": 1]
    let bad = try JSONSerialization.data(withJSONObject: invalid)
    precondition(ChatModsSettingsArchive(data: bad) == nil)
    precondition(Mode.canPresent(width: 280, height: 600, top: 54, controls: 280))
    precondition(!Mode.canPresent(width: 279, height: 600, top: 54, controls: 280))
    precondition(!Mode.canPresent(width: 280, height: 599, top: 54, controls: 280))
    precondition(!Mode.canPresent(width: 812, height: 375, top: 0, controls: 223))
    precondition(!Mode.canPresent(width: .nan, height: 930, top: 45, controls: 280))
    precondition(!Mode.canPresent(width: 375, height: .infinity, top: 45, controls: 280))
    print("Player modes, consent, providers, layout thresholds and archive validation passed")
}

do {
    typealias Lyrics = ChatModsLyrics
    let xml = """
    <tt xmlns:ttm="http://www.w3.org/ns/ttml#metadata" xmlns:it="urn:example" xml:lang="ja">
      <head><metadata>
        <translation xml:lang="en"><text for="L1">Morning</text></translation>
        <translation xml:lang="ru-RU"><text for="L1"> Утро &amp; свет </text><text for="L2">Вечер</text></translation>
        <transliteration><text for="L1">asa</text></transliteration>
      </metadata></head>
      <body><div>
        <p it:key="L2" begin="00:04.25">夕方<span ttm:role="x-roman">yūgata</span></p>
        <p it:key="L1"><span begin="1000ms">朝</span><span ttm:role="x-bg">backing</span></p>
        <p begin="0.1m">光<br/>空<span ttm:role="x-translation" xml:lang="ru">Свет и небо</span></p>
        <p begin="0:00:07.5">星<span ttm:role="x-translation" xml:lang="es">estrella</span></p>
        <p begin="NaNs">Ignored</p><p begin="-2">Ignored</p>
      </div></body>
    </tt>
    """
    let lines = Lyrics.parseDocument(xml, language: "ru_RU")
    precondition(lines.map(\.time) == [1, 4.25, 6, 7.5])
    precondition(lines.map(\.text) == ["朝", "夕方", "光 空", "星"])
    precondition(lines[0].subtitle(mode: .translation, language: "RU") == "Утро & свет")
    precondition(lines[0].subtitle(mode: .translation, language: "uk") == nil)
    precondition(lines[0].subtitle(mode: .romanization, language: "uk") == "asa")
    precondition(lines[1].subtitle(mode: .romanization, language: "ru") == "yūgata")
    precondition(lines[2].subtitle(mode: .translation, language: "ru") == "Свет и небо")
    precondition(lines[3].subtitle(mode: .translation, language: "ru") == nil)
    precondition(lines[0].subtitle(mode: .none, language: "ru") == nil)
    precondition(Lyrics.parseDocument(xml, language: "en").first?.translation == "Morning")
    precondition(Lyrics.parseDocument(xml, language: "ja").allSatisfy { $0.translation == nil })
    precondition(Lyrics.parseDocument("\u{FEFF}[00:01.00]Текст", language: "ru").first?.time == 1)
    let provider = Lyrics.Provider.betterLyrics
    let object = try JSONSerialization.data(withJSONObject: ["ttml": xml])
    precondition(provider.parse(object, duration: 10, language: "ru") == lines)
    precondition(provider.url(title: "Без исполнителя", artist: "", duration: 9) == nil)
    let suite = "ChatMods.subtitle." + UUID().uuidString
    let d = UserDefaults(suiteName: suite)!
    defer { d.removePersistentDomain(forName: suite) }
    precondition(!provider.enabled(defaults: d) && Lyrics.Subtitle.read(defaults: d) == .translation)
    d.set(true, forKey: "ChatMods.player.lyrics")
    d.set(true, forKey: provider.key)
    d.set(2, forKey: "ChatMods.player.subtitle")
    precondition(ChatModsPlayerMode.lyricsAccess(hasSong: true, defaults: d) == .available(["LRCLIB", "LrcMux", "Better Lyrics"]))
    let backup = try ChatModsSettingsArchive(sections: [.appearance], defaults: d).data()
    d.removePersistentDomain(forName: suite)
    ChatModsSettingsArchive(data: backup)!.restore([.appearance], defaults: d)
    precondition(Lyrics.Subtitle.read(defaults: d) == .romanization && !provider.enabled(defaults: d) && !d.bool(forKey: "ChatMods.player.lyrics"))
    let bad = [
        "<tt><body><p begin=\"0\">unfinished", "<tt><body>" + String(repeating: "<div>", count: 40) + "<p begin=\"0\">x</p>" + String(repeating: "</div>", count: 40) + "</body></tt>",
        "<?xml version=\"1.0\"?><!DOCTYPE tt><tt><body><p begin=\"0\">x</p></body></tt>", "<tt>" + String(repeating: "x", count: 524289) + "</tt>"
    ]
    for input in bad { precondition(Lyrics.parseDocument(input, language: "ru").isEmpty) }
    let timed = Data(#"{"meta":{"level":"word"},"lines":[{"start":0,"text":"Sun Sky","words":[{"text":"Sun ","start":0,"end":1000},{"text":"Sky","start":3000,"end":4000}]}]}"#.utf8)
    let words = Lyrics.Provider.lrcmux.parse(timed, duration: 6)
    func fill(_ time: Double) -> Double { Lyrics.progress(at: time, index: 0, in: words, duration: 6) }
    precondition(abs(fill(0.5) - 1.5 / 7) < 0.0001)
    precondition(fill(1) == fill(2.5) && fill(3.2) > 0.5 && fill(4.5) == 1)
    let unordered = Data(#"{"meta":{"level":"word"},"lines":[{"start":0,"text":"Sun Sky","words":[{"text":"Sun","start":3000},{"text":"Sky","start":1000}]}]}"#.utf8)
    let fallback = Lyrics.Provider.lrcmux.parse(unordered, duration: 4)
    precondition(Lyrics.progress(at: 2, index: 0, in: fallback, duration: 4) == 0.5)
    print("TTML, locale, subtitle display, provider opt-in, word timing and malformed documents passed")
}

var senderChoices = 0
for hidden in [false, true] {
    for count in 0...5 {
        for quick in [false, true] {
            for available in [false, true] {
                for slowMode in [false, true] {
                    let result = ChatModsComposerHold.emoji(hiddenSender: hidden, senderCount: count, quickStickers: quick, stickersAvailable: available, slowMode: slowMode)
                    if count >= 2 && hidden {
                        precondition(result == .sendAs)
                    } else if available && quick && !slowMode {
                        precondition(result == .stickers)
                    } else {
                        precondition(result == nil)
                    }
                    senderChoices += 1
                }
            }
        }
    }
}
print("Hidden Send As and sticker menu priority, \(senderChoices) combinations passed")

do {
    let suite = "org.exteragram.check.draft." + UUID().uuidString
    let d = UserDefaults(suiteName: suite)!
    defer { d.removePersistentDomain(forName: suite) }
    typealias Target = ChatModsDraftLanguage
    typealias Archive = ChatModsSettingsArchive
    let codes = ["ru", "en", "pt", "pt-BR", "zh", "ja", "de", "fr", "it", "ceb"]
    precondition(Target.preferred(supported: codes, defaults: d) == "en")
    precondition(Target.preferred(supported: ["fr"], defaults: d) == nil)
    for code in ["fr", "ru", "pt-BR", "fr", "de", "xx"] { Target.select(code, supported: codes, defaults: d) }
    precondition(Target.preferred(supported: codes, defaults: d) == "de")
    precondition(Target.recent(supported: codes, defaults: d) == ["de", "fr", "pt-BR"])
    precondition(Target.recent(supported: ["en", "pt-BR"], defaults: d) == ["pt-BR"])
    Target.select(Target.followApp, supported: codes, defaults: d)
    precondition(Target.preferred(supported: codes, defaults: d) == nil)
    precondition(Target.recent(supported: codes, defaults: d) == ["de", "fr", "pt-BR"])
    Target.select("ja", supported: codes, defaults: d)
    d.set(true, forKey: "ChatMods.profile.registrationDate")
    let data = try! Archive(sections: [.general], defaults: d).data()
    let text = String(decoding: data, as: UTF8.self)
    precondition(text.contains("draftLanguage") && !text.contains("pt-BR") && !text.contains("recentDraft"))
    Archive.clear([.general], defaults: d)
    precondition(!d.bool(forKey: "ChatMods.profile.registrationDate"))
    precondition(Target.recent(supported: codes, defaults: d).isEmpty)
    Archive(data: data)!.restore([.general], defaults: d)
    precondition(d.bool(forKey: "ChatMods.profile.registrationDate"))
    precondition(Target.preferred(supported: codes, defaults: d) == "ja")
    for value in ["ja;", "ja-JP", "none", "../ja", "de\n", "", "AA"] {
        precondition(!Target.isValid(value))
    }
    let invalid = Data(text.replacingOccurrences(of: "\"ja\"", with: "\"../ja\"").utf8)
    precondition(Archive(data: invalid) == nil)
    let partial = Data(text.replacingOccurrences(of: "\"general\"", with: "\"camera\"").utf8)
    precondition(Archive(data: partial) == nil)
    precondition(!Target.name("pt-BR", locale: Locale(identifier: "ru")).isEmpty)
    print("Separate draft target, last three languages, app fallback and archive checks passed")
}
