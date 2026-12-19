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

precondition(ChatModsFolderBadgeMode.all.count(total: 9, unmuted: 4) == 9)
precondition(ChatModsFolderBadgeMode.unmuted.count(total: 9, unmuted: 4) == 4)
precondition(ChatModsFolderBadgeMode.hidden.count(total: 9, unmuted: 4) == 0)
precondition(ChatModsFolderBadgeMode.unmuted.count(total: 3, unmuted: -1) == 0)
precondition(ChatModsChatListTitleMode.username.resolved(standard: "Chats", username: "test", accountName: "Tester", folder: nil) == "@test")
precondition(ChatModsChatListTitleMode.accountName.resolved(standard: "Chats", username: nil, accountName: " ", folder: nil) == "Chats")
precondition(ChatModsChatListTitleMode.folder.resolved(standard: "Chats", username: nil, accountName: nil, folder: "Work") == "Work")

let imported = ChatModsPythonPlugin.installed.first { $0.id == "chatmods_copy_message_id" }
let copyID = imported?.menuItems.first
precondition(copyID?.title == "Copy Message ID")
precondition(copyID?.operation == .copy)
precondition(copyID?.output(messageID: 42, messageText: nil) == "42")
let showTextJSON = #"{"title":"Show","operation":"show","field":"messageText","prefix":"[","suffix":"]","transforms":["trim","uppercase"]}"#
let showText = try JSONDecoder().decode(ChatModsPythonPlugin.MenuItem.self, from: Data(showTextJSON.utf8))
precondition(showText.output(messageID: 42, messageText: "  Привет  ") == "[ПРИВЕТ]")
precondition(showText.output(messageID: 42, messageText: nil) == nil)
let greeting = ChatModsPythonPlugin.installed.first { $0.id == "chatmods_greeting_command" }!.command!
precondition(greeting.result(for: ".greet Anna Maria", template: greeting.template) == .send("Good to see you, Anna Maria!"))
precondition(greeting.result(for: ".greeted Anna", template: greeting.template) == nil)
precondition(greeting.result(for: "  .greet  ", template: greeting.template) == .usage(".greet <name>"))
precondition(greeting.result(for: ".greet " + String(repeating: "a", count: 4096), template: greeting.template) == .tooLong)
precondition(!ChatModsPythonPlugin.Command.isValidTemplate("{name} {name}"))

let pluginSuite = "ChatModsChecks.\(UUID().uuidString)"
let pluginPreferences = UserDefaults(suiteName: pluginSuite)!
defer { pluginPreferences.removePersistentDomain(forName: pluginSuite) }
let package = #"{"version":1,"plugin":{"id":"imported-test","name":"Imported Plugin","author":"Test","description":"Example","menuItems":["#
    + showTextJSON + "]}}"
let installedPlugin = try ChatModsPythonPlugin.install(package: Data(package.utf8), preferences: pluginPreferences)
precondition(ChatModsPythonPlugin.imported(preferences: pluginPreferences) == [installedPlugin])
precondition(!pluginPreferences.bool(forKey: "ChatMods.pythonPlugins.imported-test.enabled"))
pluginPreferences.set(true, forKey: "ChatMods.pythonPlugins.imported-test.enabled")
let updatedPackage = package.replacingOccurrences(of: "Imported Plugin", with: "New Version")
try ChatModsPythonPlugin.install(package: Data(updatedPackage.utf8), preferences: pluginPreferences)
precondition(ChatModsPythonPlugin.imported(preferences: pluginPreferences).first?.name == "New Version")
precondition(!pluginPreferences.bool(forKey: "ChatMods.pythonPlugins.imported-test.enabled"))
do {
    let reservedPackage = package.replacingOccurrences(of: "imported-test", with: "CLEARURLS")
    try ChatModsPythonPlugin.install(package: Data(reservedPackage.utf8), preferences: pluginPreferences)
    preconditionFailure("An imported plugin must not replace a bundled plugin")
} catch ChatModsPythonPlugin.PackageError.reservedID {
}
try ChatModsPythonPlugin.removeImported(id: "imported-test", preferences: pluginPreferences)
precondition(ChatModsPythonPlugin.imported(preferences: pluginPreferences).isEmpty)

let fixtureURL = URL(fileURLWithPath: "checks/fixtures/chatmods-test.plugin")
let importedTest = try ChatModsPythonPlugin.install(source: Data(contentsOf: fixtureURL), preferences: pluginPreferences)
precondition(importedTest.id == "extera_import_id_test")
precondition(importedTest.menuItems.count == 1 && importedTest.menuItems.first?.title == "Тест · скопировать ID")
precondition(importedTest.menuItems.first?.operation == .copy)
precondition(importedTest.menuItems.first?.output(messageID: 73, messageText: nil) == "73")
try ChatModsPythonPlugin.removeImported(id: importedTest.id, preferences: pluginPreferences)

let originalURL = URL(fileURLWithPath: "plugins/copy_message_id.py")
let originalSource = try String(contentsOf: originalURL, encoding: .utf8)
let compiledSource = try ChatModsPythonSource.compile(Data(originalSource.utf8))
precondition(compiledSource == imported)
let fileSource = originalSource
    .replacingOccurrences(of: "chatmods_copy_message_id", with: "direct-source-test")
    .replacingOccurrences(of: "        if message:\n            copy_to_clipboard(str(message.getId()))", with: """
            if not message:
                return
            self.logger.info(f"Text: {str(message.messageOwner.message).strip().upper()!s}.")
    """)
let sourcePlugin = try ChatModsPythonPlugin.install(source: Data(("\u{feff}" + fileSource).utf8), preferences: pluginPreferences)
precondition(sourcePlugin.menuItems.first?.operation == .show)
precondition(sourcePlugin.menuItems.first?.output(messageID: 73, messageText: "  Текст  ") == "Text: ТЕКСТ.")
let bulletinSource = originalSource
    .replacingOccurrences(of: "from android_utils import copy_to_clipboard", with: "from android_utils import run_on_ui_thread\nfrom ui.bulletin import BulletinHelper")
    .replacingOccurrences(of: "copy_to_clipboard(str(message.getId()))", with: #"run_on_ui_thread(lambda: BulletinHelper.show_info(f"ID: {message.getId()}"))"#)
let bulletinPlugin = try ChatModsPythonSource.compile(Data(bulletinSource.utf8))
precondition(bulletinPlugin.menuItems.first?.operation == .bulletin)
precondition(bulletinPlugin.menuItems.first?.output(messageID: 73, messageText: nil) == "ID: 73")
let sourceWithUnload = originalSource.replacingOccurrences(of: "self.add_menu_item(", with: "self.entry = self.add_menu_item(")
    + "\n    def on_plugin_unload(self):\n        if self.entry:\n            self.remove_menu_item(self.entry)\n"
let pluginWithUnload = try ChatModsPythonSource.compile(Data(sourceWithUnload.utf8))
precondition(pluginWithUnload == compiledSource)
do {
    let unsupported = fileSource.replacingOccurrences(of: "self.logger.info", with: "self.upload")
    try ChatModsPythonPlugin.install(source: Data(unsupported.utf8), preferences: pluginPreferences)
    preconditionFailure("An unknown action must not be imported")
} catch ChatModsPythonSource.ParseError.unsupported {
}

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

let archive = ChatModsHTMLArchive.render(title: "<Archive>", languageCode: "ru", entries: [
    .init(id: 73, author: "A & B", timestamp: Date(timeIntervalSince1970: 0), text: "<script>alert(1)</script>\nПривет"),
])
precondition(archive.contains("&lt;Archive&gt;"))
precondition(archive.contains("A &amp; B"))
precondition(archive.contains("&lt;script&gt;alert(1)&lt;/script&gt;\nПривет"))
precondition(!archive.contains("<script>"))
precondition(archive.contains("datetime=\"1970-01-01T00:00:00Z\""))

// Examples from the Android settings. Use locale-independent integer checks.
for (input, expected) in [("(120 + 80) / 4", "50"), ("√144 + 2^3", "20"), ("max(12, 40, 7)", "40"), ("hex(255)", "0xFF"), ("dec(ff, 16)", "255"), ("0xff + 1", "256"), ("12% от 1200", "144"), ("2 ч + 45 мин", "2 ч 45 мин"), ("90 мин", "1 ч 30 мин")] {
    precondition(ChatModsCalculation.result(input) == expected, input)
}
for invalid in ["", "2/0", "1+", "dec(ff, 37)", "0x", String(repeating: "-", count: 60) + "5", "5 кг в м"] {
    precondition(ChatModsCalculation.result(invalid) == nil)
}
