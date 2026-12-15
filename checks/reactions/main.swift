import Foundation

typealias Token = ChatModsReactionToken
let available = ["👍", "❤️", "🔥", "👨‍👩‍👧‍👦"]
let input = "hello ❤️ tg://emoji?id=301 🔥 or 👍 ⭐️👨‍👩‍👧‍👦"
let ordered: [Token] = [.builtin("❤️"), .custom(301), .builtin("🔥"), .builtin("👍"), .stars, .builtin("👨‍👩‍👧‍👦")]
precondition(Token.parse(input, available: available, stars: true) == ordered)
precondition(Token.parse(ordered.map { $0.text }.joined(separator: " "), available: available, stars: true) == ordered)
precondition(Token.parse("tg://emoji?id=0 tg://emoji?id=98765432101234567899999 ⭐", available: available, stars: false).isEmpty)
precondition(Token.parse("❤❤️ tg://emoji?id=3 tg://emoji?id=3", available: available, stars: true) == [.builtin("❤️"), .custom(3)])
precondition(Token.parse(String(repeating: "a", count: 65537), available: available, stars: true).isEmpty)
precondition(Token.parse((1 ... 105).map { "tg://emoji?id=\($0)" }.joined(separator: " "), available: [], stars: true).count == 100)
let original = [Token.custom(1), .custom(2), .custom(3)]
let inserted = Token.insert([.custom(1), .custom(4), .custom(4), .stars], into: original, at: NSRange(location: 1, length: 1))
precondition(inserted?.items == [.custom(1), .custom(4), .stars, .custom(3)] && inserted?.caret == 3)
precondition(Token.insert([.custom(1)], into: original, at: NSRange(location: 0, length: 0)) == nil)
precondition(Token.insert([.custom(4)], into: original, at: NSRange(location: NSNotFound, length: 1)) == nil)
precondition(Token.insert([.custom(4)], into: original, at: NSRange(location: 1, length: Int.max)) == nil)
precondition(Token.backupKey(account: 1, peer: 5) != Token.backupKey(account: 2, peer: 5))
precondition(Token.backupKey(account: 1, peer: 5) != Token.backupKey(account: 1, peer: 6))
print("Reaction clipboard, selection, limits and per-chat backup checks passed.")
