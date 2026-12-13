import Foundation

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
