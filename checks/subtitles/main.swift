import Foundation

typealias Track = ChatModsSubtitleTrack
typealias Attachment = ChatModsSubtitleAttachment
let sample = """
1
00:00:01,000 --> 00:00:03,000
<i>Привет</i> &amp; привет 👋
вторая строка

2
00:00:02,500 --> 00:00:04,000
Тест

3
00:00:06,100 --> 00:00:06,400
Финал
"""
let bytes = Data(("\u{FEFF}" + sample.replacingOccurrences(of: "\n", with: "\r\n")).utf8)
let track = try Track(data: bytes, fileExtension: "SRT")
precondition(track.count == 3)
precondition(track.text(at: 0.99) == nil)
precondition(track.text(at: 1) == "Привет & привет 👋\nвторая строка")
precondition(track.text(at: 2.5) == "Привет & привет 👋\nвторая строка\nТест")
precondition(track.text(at: 3) == "Тест")
precondition(track.text(at: 5) == nil)
precondition(track.text(at: 6.1) == "Финал")
precondition(track.text(at: 6.4) == nil)
precondition(track.text(at: .nan) == nil)
precondition(track.text(at: 1.1, delayMilliseconds: 200) == nil)
precondition(track.text(at: 0.9, delayMilliseconds: -200) != nil)
precondition(track.text(at: 3.2) == "Тест")

let web = """
WEBVTT

NOTE ignore
00:00.000 --> 00:09.000
hidden

STYLE
::cue { color: red; }

late
00:09.8 --> 00:10.20 align:start
<v Bob>Finish</v>

early
00:01.100 --> 00:02.030 line:90%
<c.green>OK</c> &lt;3

00:03.000 --> 00:02.000
bad
"""
let vtt = try Track(data: Data(web.utf8), fileExtension: "vtt")
precondition(vtt.count == 2 && vtt.text(at: 9.9) == "Finish" && vtt.text(at: 1.5) == "OK <3")
precondition(vtt.text(at: 0.5) == nil)
let unicode = try Track(data: sample.data(using: .utf16)!, fileExtension: "srt")
precondition(unicode.text(at: 6.2) == "Финал")
for (data, ext, expected) in [(bytes, "txt", Track.Failure.unsupported), (Data("WEBVTT\n".utf8), "vtt", .invalid), (Data([0xff, 0x13]), "srt", .unreadable), (Data("00:66:77,000 --> 00:68:01,000\nBad".utf8), "srt", .invalid), (Data(repeating: 32, count: Track.maxBytes + 1), "vtt", .tooLarge)] {
    do { _ = try Track(data: data, fileExtension: ext); fatalError("accepted invalid subtitle") }
    catch let error as Track.Failure { precondition(error == expected) }
}

precondition(Track.position(timestamp: 5, generation: 3, now: 5, rate: 1.5, playing: true, duration: 10) == 8)
precondition(Track.position(timestamp: 5, generation: 3, now: 5, rate: 1.5, playing: false, duration: 10) == 5)
precondition(Track.position(timestamp: 3, generation: 0, now: 15, rate: 1, playing: true, duration: 10) == 3)
precondition(Track.position(timestamp: 3, generation: 5, now: 15, rate: 1, playing: true, duration: 10) == 10)
let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
defer { try? FileManager.default.removeItem(at: dir) }
let key = Attachment.Key(account: 1, namespace: 5, file: 21)
let file = key.url(in: dir)
precondition(file != Attachment.Key(account: 3, namespace: 5, file: 21).url(in: dir))
precondition(file != Attachment.Key(account: 1, namespace: 5, file: 23).url(in: dir))
let attachment = Attachment(name: "directory/пример.srt", data: bytes, delayMilliseconds: 250)
try attachment.write(to: file)
let saved = try Attachment.read(from: file)
let reloaded = try saved.track()
precondition(saved.delayMilliseconds == 250 && saved.name == "пример.srt" && reloaded.count == 3)
print("SRT, WebVTT, seeking, speed, delay and per-video cache checks passed")
