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
