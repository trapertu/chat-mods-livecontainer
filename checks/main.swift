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
precondition(imported?.menuTitle == "Copy Message ID")
precondition(imported?.operation == .copyMessageID)
