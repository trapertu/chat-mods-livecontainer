import Foundation

typealias Archive = ChatModsHistoryArchive
typealias Media = ChatModsHistoryMedia
let options = ChatModsHistoryOptions(format: .both, media: [.photo, .voice], maxBytes: 1024, onlyMine: true, since: 2, until: 300, download: false)
precondition(options.allows(timestamp: 2, mine: true) && options.allows(timestamp: 300, mine: true))
precondition(!options.allows(timestamp: 0, mine: true) && !options.allows(timestamp: 9, mine: false))
precondition(options.canCopy(kind: .voice, bytes: 1024))
precondition(!options.canCopy(kind: .photo, bytes: -1) && !options.canCopy(kind: .photo, bytes: 1025))
precondition(!options.canCopy(kind: .file, bytes: 500))
precondition(Media.file.path(id: 5, mime: "../../evil") == "media/file-5.bin")
precondition(Media.roundVideo.path(id: 10, mime: "video/mp4") == "media/roundVideo-10.mp4")

func test(_ format: ChatModsHistoryFormat, empty: Bool) throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    let archive = try Archive(directory: dir, title: "Test \"quoted\" & <tag>", format: format)
    try archive.appendPage([])
    if !empty {
        try archive.appendPage([.init(id: 10, date: 50, author: "X", text: "One\tline\nTwo", media: .photo, attachment: "media/photo-10.jpg", replyTo: 4)])
        try archive.appendPage([.init(id: 5, date: 42, author: "Z", text: "<script>", media: .file, attachment: "media/file-5.jpg/../oops.exe", replyTo: nil), .init(id: 4, date: 40, author: "🍎", text: "first", media: nil, attachment: nil, replyTo: nil)])
    }
    try archive.finish()
    precondition(archive.count == (empty ? 0 : 3))
    let htmlURL = archive.output.appendingPathComponent("messages.html")
    let jsonURL = archive.output.appendingPathComponent("messages.json")
    precondition(FileManager.default.fileExists(atPath: htmlURL.path) == format.htmlEnabled)
    precondition(FileManager.default.fileExists(atPath: jsonURL.path) == format.jsonEnabled)
    if format.jsonEnabled {
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: jsonURL)) as! [String: Any]
        let messages = json["messages"] as! [[String: Any]]
        precondition((json["title"] as? String) == "Test \"quoted\" & <tag>")
        if empty {
            precondition(messages.isEmpty)
        } else {
            precondition(messages.compactMap { $0["id"] as? Int } == [4, 5, 10])
            precondition(messages[1]["attachment"] == nil)
            precondition(messages[2]["attachment"] as? String == "media/photo-10.jpg")
            precondition(messages[2]["replyTo"] as? Int == 4)
        }
    }
    if format.htmlEnabled {
        let html = try String(contentsOf: htmlURL, encoding: .utf8)
        precondition(html.contains("default-src 'none'") && !html.contains("<tag>") && !html.contains("oops.exe"))
        if !empty {
            precondition(html.contains("&lt;script&gt;") && html.contains("href=\"#m4\""))
            precondition(html.range(of: "id=\"m4\"")!.lowerBound < html.range(of: "id=\"m10\"")!.lowerBound)
        }
    }
}
for format in ChatModsHistoryFormat.allCases {
    try test(format, empty: true)
    try test(format, empty: false)
}
print("Chronological HTML/JSON export, media bounds, escaping and safe filenames passed.")

func cancellation() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    let archive = try Archive(directory: dir, title: "Test", format: .both)
    for id in (1 ... 100).reversed() {
        try archive.appendPage([.init(id: Int32(id), date: Int32(id), author: "A", text: "B", media: nil, attachment: nil, replyTo: nil)])
    }
    var steps = 0
    var cancelled = false
    do {
        try archive.finish(cancelled: {
            steps += 1
            return steps == 8
        })
    } catch let error as CocoaError where error.code == .userCancelled {
        cancelled = true
    }
    precondition(cancelled && steps == 8)
    precondition(!FileManager.default.fileExists(atPath: archive.output.appendingPathComponent("messages.json").path))
}
try cancellation()
print("Streaming history export cancellation passed.")
