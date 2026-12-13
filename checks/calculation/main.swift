import Foundation

// Compile with ChatModsCalculation.swift and ChatModsPills.swift, in a standalone test process.
let store = UserDefaults.standard
let keys = ["calc", "calc.math", "calc.time", "calc.units", "calc.money", "calc.system", "calc.groups", "calc.angle", "calc.currency", "pills", "pills.city", "pills.custom", "pills.taps", "rates.at", "rates", "weather", "weatherRetry"].map { "ChatMods." + $0 }
let snapshot = store.dictionaryRepresentation()
defer { for key in keys { store.set(snapshot[key], forKey: key) } }
for key in keys { store.removeObject(forKey: key) }
store.set(1, forKey: "ChatMods.calc.system")
store.set(false, forKey: "ChatMods.calc.groups")
func normalized(_ value: String?) -> String? { value?.replacingOccurrences(of: ",", with: ".") }

for (expression, expected) in [("(120 + 80) / 4","50"),("√144 + 2^3","20"),("max(12, 40, 7)","40"),("sin(30)","0.5"),("hex(255)","0xFF"),("dec(ff, 16)","255"),("0xff + 1","256"),("2300 - 15%","1955"),("12% от 1200","144"),("300к / 12","25000"),("72°F","22.22 °C"),("5 кг в фунтах","11.02 lb"),("100 км/ч в mph","62.14 mph"),("2 ч + 45 мин","2 ч 45 мин"),("10 миль","16.09 км"),("90 мин","1 ч 30 мин")] {
    let v = ChatModsCalculation.result(expression) ?? "nil"
    print(expression, v)
    precondition(normalized(v) == expected)
}
for invalid in ["", "2/0", "hello", "1+", "dec(ff, 37)", "0x", String(repeating: "-", count: 60) + "5", "5 кг в м"] {
    precondition(ChatModsCalculation.result(invalid) == nil)
}

store.set(["EUR":"0.8", "RUB":"80", "TON":"0.4", "BTC":"0.00001"], forKey: "ChatMods.rates")
store.set(Date().timeIntervalSince1970, forKey: "ChatMods.rates.at")
precondition(ChatModsCalculation.result("100 долларов в евро") == "80 €")
precondition(normalized(ChatModsCalculation.result("5к ₽ в $")) == "62.5 $")
precondition(ChatModsCalculation.result("50$ в GRAM") == "20 GRAM")
precondition(ChatModsCalculation.result("500 звёзд в руб") == nil)
precondition(ChatModsCalculation.result("500 звёзд в руб", starsSellRate: 1500) == "600 ₽")
precondition(ChatModsCalculation.result("2$ в stars", starsSellRate: 2000) == "100 ⭐")
precondition(ChatModsCalculation.result("2 дня + 3 часа + 11 секунд") == "2 д 3 ч 11 сек")
precondition(ChatModsCalculation.result("18:00 utc") == nil)
store.set(true, forKey: "ChatMods.calc.time")
precondition(ChatModsCalculation.result("12:00 в токио") == ChatModsCalculation.result("12:00 в utc+09:00"))
precondition(ChatModsCalculation.result("12:00 в utc+05:30") != nil)
precondition(ChatModsCalculation.result("12:00 в utc+14:30") == nil)
precondition(ChatModsCalculation.result("25:10 utc") == nil)
store.set(false, forKey: "ChatMods.calc")
precondition(ChatModsCalculation.result("1+2") == nil)

ChatModsPills.update(["BTC","missing","BTC","Дата"])
precondition(ChatModsPills.active == ["BTC","Дата"])
ChatModsPills.edit("test", template: "USD {USD} {time}")
precondition(ChatModsPills.active == ["BTC","Дата","test"])
precondition(normalized(ChatModsPills.render("test"))!.hasPrefix("USD 80.00 ₽ "))
precondition(normalized(ChatModsPills.render("GRAM")) == "GRAM 2.500 $")
ChatModsPills.edit("test", template: "{BTC}")
precondition(ChatModsPills.render("test") == "100000 $")
ChatModsPills.edit("test", template: nil)
precondition(!ChatModsPills.all.contains("test") && !ChatModsPills.active.contains("test"))
ChatModsPills.setCity("Example")
store.set(["at": Date().timeIntervalSince1970, "temp": -2.0, "icon": "❄️"] as [String:Any], forKey: "ChatMods.weather")
precondition(ChatModsPills.render("Погода") == "❄️ -2°C")
ChatModsPills.setCity("")
precondition(ChatModsPills.render("Погода") == "Нет города")
ChatModsPills.update(["Время"])
precondition(ChatModsPills.saveWidget(original: nil, name: " my ", template: " {USD} "))
ChatModsPills.setTap("my", .copy)
precondition(ChatModsPills.tap("my") == .copy)
ChatModsPills.update(["my", "Время"])
precondition(!ChatModsPills.saveWidget(original: "my", name: "USD", template: "x"))
precondition(!ChatModsPills.saveWidget(original: nil, name: "my", template: "x"))
precondition(!ChatModsPills.saveWidget(original: nil, name: "bad", template: " "))
precondition(ChatModsPills.saveWidget(original: "my", name: "new", template: "{BTC}"))
precondition(ChatModsPills.active == ["new", "Время"])
precondition(ChatModsPills.tap("new") == .copy && ChatModsPills.tap("my") == .cycle)
precondition(ChatModsPills.render("", preview: "{BTC}") == ChatModsPills.render("new"))
ChatModsPills.edit("new", template: nil)
precondition(ChatModsPills.tap("new") == .cycle)
print("Calculation and Pill Stack tests passed")
