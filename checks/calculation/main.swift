import Foundation

// Compile with ChatModsCalculation.swift and ChatModsPills.swift, in a standalone test process.
let store = UserDefaults.standard
let keys = ["calc", "calc.math", "calc.time", "calc.units", "calc.money", "calc.system", "calc.groups", "calc.angle", "calc.currency", "pills", "pills.selected", "pills.currency", "pills.city", "pills.custom", "pills.taps", "pills.styles", "rates.at", "rates", "weather", "weatherRetry", "weather.error", "pills.btc", "pills.btc.error"].map { "ChatMods." + $0 }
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
for (expression, expected) in [
    ("5! + fact(3)", "126"), ("2^3^2", "512"), ("0!", "1"), ("cbrt(-27)", "-3"),
    ("log2(256)", "8"), ("atan2(1;1)", "45"), ("asin(0,5)", "30"), ("acos(0)", "90"),
    ("atan(1)", "45"), ("sinh(0) + cosh(0) + tanh(0)", "1"), ("exp(0)", "1"),
    ("sign(-4) + ceil(1,1) + floor(1,9)", "2"), ("100 + 2 * 10%", "100.2"),
    ("200 - (10%)", "180"), ("100 + 10% + 10%", "121"), ("10% of 200", "20"),
    ("2 млрд / 1 million", "2000"), ("3 тысячи + 1kk", "1003000"), ("dec(0xff;16)", "255"),
    ("5 ft + 6 in в см", "167.64 см"), ("1 кг - 250 г в г", "750 г"), ("1 gal в л", "3.79 л"),
    ("1 га в м2", "10000 м²"), ("1 км² в га", "100 га"), ("2 недели в часах", "336 ч"),
    ("1 ч  +  15 мин в сек", "4500 сек"), ("-40°F", "-40 °C"), ("273,15 K в °C", "0 °C"),
    ("1 узел в км/ч", "1.85 км/ч"), ("1 т в кг", "1000 кг"), ("1 л + 500 мл", "1.5 л"),
    ("300k", "300000"), ("1км в м", "1000 м")
] {
    let result = normalized(ChatModsCalculation.result(expression))
    if result != expected { FileHandle.standardError.write(Data("Mismatch \(expression) = \(result ?? "nil"), expected \(expected)\n".utf8)) }
    precondition(result == expected)
}
store.set(1, forKey: "ChatMods.calc.angle")
precondition(normalized(ChatModsCalculation.result("asin(1)")) == "1.57079633")
store.set(0, forKey: "ChatMods.calc.angle")
for invalid in ["171!", "(-1)!", "fact(1,2)", "acos(2)", "1 кг + 3 км", "5 кг +", "90 мин в см", "1 л в кг", "", "2/0", "hello", "1+", "dec(ff, 37)", "0x", String(repeating: "-", count: 60) + "5", "5 кг в м"] {
    precondition(ChatModsCalculation.result(invalid) == nil)
}

store.set(["EUR":"0.8", "RUB":"80", "TON":"0.4", "BTC":"0.00001"], forKey: "ChatMods.rates")
store.set(Date().timeIntervalSince1970, forKey: "ChatMods.rates.at")
store.set(1, forKey: "ChatMods.calc.currency")
precondition(ChatModsCalculation.result("100€") == "10000 ₽")
precondition(ChatModsCalculation.result("500 звёзд", starsSellRate: 1500) == "600 ₽")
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
precondition(ChatModsCalculation.result("18:00 utc") == ChatModsCalculation.result("18:00 UTC+00:00"))
precondition(ChatModsCalculation.result("сейчас в нью-йорке") != nil)
precondition(ChatModsCalculation.result("18:00 UTC+05:30") != nil)
precondition(ChatModsCalculation.result("12:00 в utc+14:30") == nil)
precondition(ChatModsCalculation.result("25:10 utc") == nil)
store.set(false, forKey: "ChatMods.calc")
precondition(ChatModsCalculation.result("1+2") == nil)

let stack = ["Время", "BTC", "Дата"]
precondition(ChatModsPills.neighbor(of: "BTC", in: stack, forward: true, loop: false) == "Дата")
precondition(ChatModsPills.neighbor(of: "Дата", in: stack, forward: true, loop: false) == nil)
precondition(ChatModsPills.neighbor(of: "Дата", in: stack, forward: true, loop: true) == "Время")
precondition(ChatModsPills.neighbor(of: "Время", in: stack, forward: false, loop: true) == "Дата")
precondition(ChatModsPills.neighbor(of: "Время", in: ["Время"], forward: true, loop: true) == nil)
precondition(!ChatModsPills.completesSwipe(distance: 7, height: 28))
precondition(ChatModsPills.completesSwipe(distance: -8, height: 28))
ChatModsPills.update(stack)
ChatModsPills.select("BTC")
ChatModsPills.update(["Дата", "Время", "BTC"])
precondition(ChatModsPills.selection(in: ChatModsPills.active) == "BTC")
ChatModsPills.update(["Дата", "Время"])
precondition(ChatModsPills.selection(in: ChatModsPills.active) == "Дата")
ChatModsPills.update(["BTC","missing","BTC","Дата"])
precondition(ChatModsPills.active == ["BTC","Дата"])
ChatModsPills.edit("test", template: "USD {USD} {time}")
precondition(ChatModsPills.active == ["BTC","Дата","test"])
precondition(normalized(ChatModsPills.render("test"))!.hasPrefix("USD 80.00 ₽ "))
precondition(normalized(ChatModsPills.render("GRAM")) == "GRAM 2.500 $")
ChatModsPills.setCurrency("GRAM", "RUB")
ChatModsPills.setCurrency("USD", "EUR")
precondition(normalized(ChatModsPills.render("GRAM")) == "GRAM 200.000 ₽")
precondition(normalized(ChatModsPills.render("USD")) == "USD 0.80 €")
precondition(normalized(ChatModsPills.render("test"))!.hasPrefix("USD 80.00 ₽ "))
ChatModsPills.setCurrency("USD", "USD")
precondition(ChatModsPills.currency("USD") == "EUR")
ChatModsPills.setCurrency("BTC", "AUTO")
precondition(ChatModsPills.effectiveCurrency("BTC") != "AUTO")
precondition(ChatModsPills.targets("test").isEmpty)
store.removeObject(forKey: "ChatMods.pills.currency")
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
ChatModsPills.select("my")
precondition(!ChatModsPills.saveWidget(original: "my", name: "USD", template: "x"))
precondition(!ChatModsPills.saveWidget(original: nil, name: "my", template: "x"))
precondition(!ChatModsPills.saveWidget(original: nil, name: "bad", template: " "))
precondition(ChatModsPills.saveWidget(original: "my", name: "new", template: "{BTC}"))
precondition(ChatModsPills.active == ["new", "Время"])
precondition(ChatModsPills.selection(in: ChatModsPills.active) == "new")
precondition(ChatModsPills.tap("new") == .copy && ChatModsPills.tap("my") == .cycle)
precondition(ChatModsPills.render("", preview: "{BTC}") == ChatModsPills.render("new"))
ChatModsPills.edit("new", template: nil)
precondition(ChatModsPills.tap("new") == .cycle)
let sunset = ChatModsPills.Style(color: "#FF9000", emoji: "🌆")
let fixture = #"{"v":1,"id":422,"name":"Deadline","text":"Days {$now|until:2000-01-01}","icon":{"type":"res","value":"filled_poll_deadline_24"},"color":"PURPLE","tap":"none"}"#
let countdown = try! ChatModsPills.importWidget(Data(("\u{feff}" + fixture).utf8))
precondition(countdown.name == "Deadline" && countdown.style.emoji == "⏳" && countdown.tap == .disabled)
precondition(ChatModsPills.render("", preview: countdown.text) == "Days 0")
precondition(ChatModsPills.render("", preview: "{$now|until:2001-01-01} + {$now|until:2001-02-29}") == "0 + —")
precondition(!ChatModsPills.all.contains("Deadline"))
precondition(ChatModsPills.saveWidget(original: nil, name: "Deadline", template: countdown.text, style: sunset, tap: .details))
let data = ChatModsPills.exportWidget("Deadline")!
let another = try! ChatModsPills.importWidget(data)
precondition(another.name == "Deadline 2" && another.text == countdown.text && another.style == sunset && another.tap == .details)
precondition(ChatModsPills.saveWidget(original: "Deadline", name: "Days", template: "🌆 {time}"))
precondition(ChatModsPills.style("Days") == sunset && ChatModsPills.style("Deadline") == .init())
precondition(ChatModsPills.tap("Days") == .details && ChatModsPills.active.last == "Days")
precondition(ChatModsPills.rgb(sunset.color) == 0xff9000 && ChatModsPills.rgb("#123") == nil)
precondition(!ChatModsPills.saveWidget(original: "Days", name: "Days", template: "x", style: .init(emoji: "xx")))
for tap in [ChatModsPills.Tap.cycle, .copy, .refresh, .disabled, .details] {
    ChatModsPills.setTap("Days", tap)
    let copy = try! ChatModsPills.importWidget(ChatModsPills.exportWidget("Days")!)
    precondition(copy.tap == tap && copy.style == sunset)
}
for invalid in ["{}", "[]", "false", String(repeating: " ", count: 65536) + fixture,
                fixture.replacingOccurrences(of: "\"v\":1", with: "\"v\":2"),
                fixture.replacingOccurrences(of: "\"none\"", with: #"{"open":"https://example.org"}"#),
                fixture.replacingOccurrences(of: "\"id\":422", with: "\"request\":{}"),
                fixture.replacingOccurrences(of: "\"id\":422", with: "\"secrets\":[\"test\"]"),
                fixture.replacingOccurrences(of: "PURPLE", with: "#ff00xx")] {
    precondition((try? ChatModsPills.importWidget(Data(invalid.utf8))) == nil)
}
ChatModsPills.edit("Days", template: nil)
precondition(ChatModsPills.style("Days") == .init() && ChatModsPills.exportWidget("Days") == nil)
print("Calculation and Pill Stack tests passed")

typealias Source = ChatModsPills.Feed
let btcData = Data(#"{"bitcoin":{"usd":78400,"usd_24h_change":-1.72}}"#.utf8)
let market = Source.bitcoin.values(btcData)!
precondition(Source.bitcoin.values(Data(#"{"bitcoin":{"usd":true}}"#.utf8)) == nil)
precondition(Source.currency.values(Data(#"{"base_code":"USD","rates":{"RUB":80,"EUR":0.93}}"#.utf8))?["rates.RUB"] == 80)
precondition(Source.github.values(Data(#"{"message":"limit"}"#.utf8)) == nil)
precondition(Source.github.values(Data(#"{"stargazers_count":4567}"#.utf8))?["stargazers_count"] == 4567)
precondition(Source.forecast.values(Data(#"{"current":{"temperature_2m":2,"wind_speed_10m":9}}"#.utf8))?["current.wind_speed_10m"] == 9)
let btcExample = ChatModsPills.fillFeed(Source.bitcoin.preset.text, values: market)
precondition(btcExample == "78.4K $ -1.7%", btcExample)
precondition(ChatModsPills.fillFeed("{x.y|mul:2|fixed:2|sign} {x.y|div:0|default:x}", values: ["x.y":3.5]) == "+7.00 x")
precondition(ChatModsPills.fillFeed("{x.y|compact} {x.y|percent}", values: ["x.y":123456]) == "123K 12345600%")
precondition(Source.bitcoin.preset.style.resolved(market).color == "RED")
precondition(Source.bitcoin.preset.style.resolved(["bitcoin.usd_24h_change":1]).color == "ORANGE_BRIGHT")
let expectedExamples: [Source: String] = [.github:"28.7K", .bitcoin:"78.4K $ -1.7%", .currency:"82.40 ₽", .forecast:"15° · 8 км/ч"]
for source in Source.allCases {
    let draft = source.preset
    let preview = ChatModsPills.render("", preview: draft.text, previewStyle: draft.style)
    precondition(preview == expectedExamples[source], preview)
    precondition(ChatModsPills.saveWidget(original: nil, name: draft.name, template: draft.text, style: draft.style, tap: draft.tap))
    let exported = ChatModsPills.exportWidget(draft.name)!
    let imported = try! ChatModsPills.importWidget(exported)
    precondition(imported.name != draft.name && imported.style == draft.style && imported.tap == draft.tap)
    precondition(imported.text == draft.text)
    var spec = try! JSONSerialization.jsonObject(with: exported) as! [String:Any]
    for request in [["url":source.rawValue, "method":"POST"], ["url":source.rawValue + "&extra=1", "method":"GET"], ["url":source.rawValue, "method":"GET","headers":"x"]] {
        spec["request"] = request
        let rejected = try! JSONSerialization.data(withJSONObject:spec)
        precondition((try? ChatModsPills.importWidget(rejected)) == nil)
    }
    ChatModsPills.edit(draft.name, template:nil)
}
let sample = Source.bitcoin.preset
precondition(ChatModsPills.saveWidget(original: nil, name: sample.name, template: sample.text, style: sample.style, tap: sample.tap))
store.set("Лимит запросов", forKey: "ChatMods.pills.btc.error")
store.set(["at": Date().timeIntervalSince1970, "values": market] as [String:Any], forKey:"ChatMods.pills.btc")
precondition(ChatModsPills.render(sample.name) == btcExample)
precondition(ChatModsPills.details(sample.name).contains("Лимит запросов"))
precondition(ChatModsPills.displayStyle(sample.name).color == "RED")
store.set(["at": Date().timeIntervalSince1970 - 86460, "values": market] as [String:Any], forKey:"ChatMods.pills.btc")
precondition(ChatModsPills.render(sample.name) == "Лимит запросов")
ChatModsPills.edit(sample.name, template:nil)
let originalPreset = #"{"v":1,"name":"GitHub","icon":{"type":"res","value":"pillstack_github"},"color":"GRAY","request":{"method":"GET","url":"https://api.github.com/repos/DrKLO/Telegram"},"text":"{stargazers_count|compact}","tap":{"open":"https://github.com/{full_name}"}}"#
let github = try! ChatModsPills.importWidget(Data(originalPreset.utf8))
precondition(github.tap == .github && github.style.feed == .github)
precondition((try? ChatModsPills.importWidget(Data(originalPreset.replacingOccurrences(of:"{full_name}",with:"other").utf8))) == nil)
print("exteraGram preset import, formatting, caching policy and export checks passed")

let clockURL = URL(fileURLWithPath: "checks/fixtures/chatmods-test.pill")
let clockFileBytes = try ChatModsPills.readWidgetFile(clockURL)
let clockDraft = try ChatModsPills.importWidget(clockFileBytes)
let clipboardDraft = try ChatModsPills.importWidget(Data(contentsOf: clockURL))
precondition(clockDraft.name == clipboardDraft.name && clockDraft.text == clipboardDraft.text && clockDraft.style == clipboardDraft.style && clockDraft.tap == clipboardDraft.tap)
do {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: dir) }
    for ext in ["pill", "PILL", "json", "JSON"] {
        let url = dir.appendingPathComponent("Часы · копия (1)." + ext)
        try clockFileBytes.write(to: url)
        let copy = try ChatModsPills.readWidgetFile(url)
        try FileManager.default.removeItem(at: url)
        let reopened = try ChatModsPills.importWidget(copy)
        precondition(reopened.name == clockDraft.name && reopened.text == clockDraft.text && reopened.tap == .copy)
    }
    let file = dir.appendingPathComponent("clock.pill")
    let wrong = dir.appendingPathComponent("clock.plugin")
    try clockFileBytes.write(to: wrong)
    precondition((try? ChatModsPills.readWidgetFile(wrong)) == nil)
    precondition((try? ChatModsPills.readWidgetFile(file)) == nil)
    try Data().write(to: file)
    precondition((try? ChatModsPills.readWidgetFile(file)) == nil)
    let maxFile = clockFileBytes + Data(repeating: 32, count: ChatModsPills.fileLimit - clockFileBytes.count)
    try maxFile.write(to: file)
    let exact = try ChatModsPills.readWidgetFile(file)
    precondition(exact == maxFile)
    try (maxFile + Data([32])).write(to: file)
    precondition((try? ChatModsPills.readWidgetFile(file)) == nil)
    precondition((try? ChatModsPills.readWidgetFile(URL(string: "https://example.invalid/widget.pill")!)) == nil)
    print("Pill file picker copies, clipboard parity, temporary URL lifetime, names and 64 KiB limit passed")
}
precondition(clockDraft.name == "Часы · тест" && clockDraft.style == .init(color: "INDIGO", emoji: "🌙") && clockDraft.tap == .copy)
precondition(ChatModsPills.saveWidget(original: nil, name: clockDraft.name, template: clockDraft.text, style: clockDraft.style, tap: clockDraft.tap))
let renderedClock = ChatModsPills.render(clockDraft.name)
precondition(!renderedClock.isEmpty && !renderedClock.contains("{") && renderedClock != "—")
let clockCopy = try ChatModsPills.importWidget(ChatModsPills.exportWidget(clockDraft.name)!)
precondition(clockCopy.text == clockDraft.text && clockCopy.style == clockDraft.style && clockCopy.tap == .copy)
ChatModsPills.edit(clockDraft.name, template: nil)
print("Local clock import, render and export passed")
