import Foundation

typealias Registration = ChatModsRegistrationDate
let now = Date(timeIntervalSince1970: 1_798_761_600) // 2027-01-01 UTC
let middle = 1_577_836_800
let raw = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
let original = Registration.Table(raw)!
precondition(original.points.count == 250)
precondition(original.points.allSatisfy { original.estimate($0.id)?.source == .table })
precondition(original.estimate(1)?.source == .earlier)
precondition(original.estimate(Int64.max)?.source == .later)
precondition(original.estimate(0) == nil)
precondition(Registration.Table(Data()) == nil)
precondition(Registration.Table(Data(repeating: 0, count: 131_073)) == nil)
precondition(Registration.Table(raw.dropLast()) == nil)
precondition(Registration.Table(raw.dropFirst(3)) == nil)
precondition(Registration.Table(raw + Data([0, 0])) == nil)
precondition(Registration.Table(raw + Data("\u{2000}".utf8)) == nil)

func encode(_ text: String) -> Data {
    let digits = Array("\u{200a}\u{200b}\u{200c}\u{200f}\u{202f}\u{206a}\u{206b}\u{206c}\u{206d}\u{206e}\u{206f}".unicodeScalars)
    let values = text.utf8.map { byte -> String in
        var n = Int(byte)
        var string = ""
        repeat {
            string = String(digits[n % 11]) + string
            n /= 11
        } while n > 0
        return string
    }
    return Data(("\u{2001}\u{2002}" + values.joined(separator: "\u{2000}")).utf8)
}

for malformed in ["{}", "[]", "{\"1\":0,\"2\":1}", "{\"3\":1577836800}", "{\"03\":1577836800,\"4\":1577836850}", "{\"1\":1577836800,\"0\":1577836850}", "{\"1\":1577836800,\"3\":9223372036854775807}"] {
    precondition(Registration.Table(encode(malformed)) == nil)
}
let table = Registration.Table(encode("{\"500\":1577836800,\"300\":1577836900,\"100\":1577836800}"))!
func date(_ id: Int64 = 200, _ month: String? = nil, _ photo: Int32? = nil) -> Registration? {
    Registration.resolve(id: id, month: month, photoChange: photo, now: now, table: table)
}
precondition(date(-1, "1.2020") == nil)
precondition(date(1)?.source == .earlier)
precondition(date(99)?.source == .earlier)
precondition(date(100)?.source == .table)
precondition(date(200)?.source == .approximate && date(200)?.date.timeIntervalSince1970 == Double(middle + 50))
precondition(date(400)?.date.timeIntervalSince1970 == Double(middle + 50))
precondition(date(500)?.source == .table)
precondition(date(501)?.source == .later)
precondition(date(Int64.max)?.source == .later)
precondition(date(200, "12.2021", Int32(middle))?.source == .telegram)
precondition(date(200, "1.2020")?.date.timeIntervalSince1970 == Double(middle))
precondition(date(200, "01.2020")?.source == .telegram)
precondition(date(200, nil, Int32(middle))?.source == .photograph)
precondition(date(200, nil, 1)?.source == .approximate)
precondition(date(200, nil, Int32.max)?.source == .approximate)
precondition(date(200, "", Int32(middle + 110))?.source == .approximate)
for text in ["", "99", "2.21", "1.2030", "00.2020", "13.2020", "2.1901", "07.2013", "2.2021.", "٠٢.2021", "0+1.2020", ".2021", "1. 2020", "2020-01"] {
    precondition(date(200, text)?.source == .approximate, text)
}
precondition(Registration.resolve(id: 1, month: nil, photoChange: nil, now: now, table: nil) == nil)
precondition(Registration.resolve(id: 1, month: "12.2019", photoChange: nil, now: now, table: nil)?.source == .telegram)
precondition(Registration.resolve(id: 1, month: nil, photoChange: Int32(middle), now: now, table: nil)?.source == .photograph)
precondition(Registration.resolve(id: 1, month: nil, photoChange: nil, now: Date(timeIntervalSince1970: 1), table: table) == nil)
let west = TimeZone(secondsFromGMT: -36000)!
let east = TimeZone(secondsFromGMT: 36000)!
let supplied = date(200, "1.2020")!
precondition(supplied.labels(russian: false, timeZone: west).value == "January 2020")
precondition(supplied.labels(russian: true, timeZone: east).value.lowercased() == "январь 2020")
precondition(date(200)!.labels(russian: true).value.hasPrefix("≈ "))
precondition(date(1)!.labels(russian: true).value == "До января 2020")
precondition(date(501)!.labels(russian: true).value == "После января 2020")
precondition(date(200, nil, Int32(middle))!.labels(russian: true).value == "Не позже января 2020")
let joined = Registration.chat(timestamp: Int32(middle), joined: true, now: now)!
let created = Registration.chat(timestamp: Int32(middle), joined: false, now: now)!
precondition(joined.labels(russian: true, timeZone: west).value == "31 декабря 2019")
precondition(created.labels(russian: true, timeZone: east).value == "1 января 2020")
precondition(joined.labels(russian: true).title == "Дата вступления" && created.labels(russian: true).title == "Дата создания")
precondition(Registration.chat(timestamp: 0, joined: false, now: now) == nil)
precondition(Registration.chat(timestamp: Int32.max, joined: true, now: now) == nil)
print("Registration month, 250 reference points, optional photo bound, invalid inputs, time zones and chat dates passed")
