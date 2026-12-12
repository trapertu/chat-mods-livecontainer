import Foundation

let plugin = ChatModsMessagePlugin.textStatistics
precondition(plugin.title(languageCode: "ru") == "Статистика текста")
precondition(plugin.result(for: "Привет, мир!", languageCode: "ru") == "Слов: 2\nСимволов: 12")
precondition(plugin.result(for: "one\ntwo", languageCode: "en") == "Words: 2\nCharacters: 7")
precondition(plugin.result(for: "👩‍💻", languageCode: "en").hasSuffix("Characters: 1"))
let wasEnabled = plugin.isEnabled
plugin.setEnabled(!wasEnabled)
precondition(plugin.isEnabled == !wasEnabled)
plugin.setEnabled(wasEnabled)
precondition(plugin.isEnabled == wasEnabled)

let originalAppearance = ChatModsAppearanceOption.hideGreetingSticker.isEnabled
ChatModsAppearanceOption.hideGreetingSticker.setEnabled(!originalAppearance)
precondition(ChatModsAppearanceOption.hideGreetingSticker.isEnabled == !originalAppearance)
ChatModsAppearanceOption.hideGreetingSticker.setEnabled(originalAppearance)

let imported = ChatModsPythonPlugin.installed.first { $0.id == "chatmods_copy_message_id" }
let copyID = imported?.menuItems.first
precondition(copyID?.title == "Copy Message ID")
precondition(copyID?.operation == .copy)
precondition(copyID?.output(messageID: 42, messageText: nil) == "42")
let showTextJSON = #"{"title":"Show","operation":"show","field":"messageText","prefix":"[","suffix":"]","transforms":["trim","uppercase"]}"#
let showText = try JSONDecoder().decode(ChatModsPythonPlugin.MenuItem.self, from: Data(showTextJSON.utf8))
precondition(showText.output(messageID: 42, messageText: "  Привет  ") == "[ПРИВЕТ]")
precondition(showText.output(messageID: 42, messageText: nil) == nil)

precondition(ChatModsClearURLs.cleanedURL("https://example.com/a?utm_source=feed&id=1#part") == "https://example.com/a?id=1#part")
precondition(ChatModsClearURLs.cleanedURL("https://m.youtube.com/watch?v=abc&si=ref&t=25") == "https://m.youtube.com/watch?v=abc&t=25")
precondition(ChatModsClearURLs.cleanedURL("https://example.com/?si=useful") == nil)
precondition(ChatModsClearURLs.cleanedURL("https://example.com/?utm_source=feed&%73ignature=abc") == nil)
precondition(ChatModsClearURLs.cleanedURL("https://example.com/a?k=a%20b&gclid=x&k=a+b&q=") == "https://example.com/a?k=a%20b&k=a+b&q=")
precondition(ChatModsClearURLs.cleanedURL("https://example.com/a?%75tm_source=x") == "https://example.com/a")
let draft = "🧪 (https://example.com/foo(bar)?utm_source=x). https://example.com/b?gclid=y#z"
let edits = ChatModsClearURLs.edits(in: draft)
precondition(edits.count == 2)
precondition((draft as NSString).substring(with: edits[0].range) == "https://example.com/foo(bar)?utm_source=x")
let cleanedDraft = NSMutableString(string: draft)
for edit in edits.reversed() {
    cleanedDraft.replaceCharacters(in: edit.range, with: edit.replacement)
}
precondition(cleanedDraft as String == "🧪 (https://example.com/foo(bar)). https://example.com/b#z")
