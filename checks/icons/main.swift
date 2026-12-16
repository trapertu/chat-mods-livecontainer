import Foundation

typealias Icons = ChatModsInterfaceIcons
let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("branding/ExteraInterfaceIcons.plist")
let catalog = try PropertyListDecoder().decode(Icons.Catalog.self, from: Data(contentsOf: url))
precondition(catalog.revision.hasPrefix("b4d852f4") && catalog.masks.count == 997)
precondition(catalog.masks.values.allSatisfy { Icons.isTemplate($0) })
precondition(catalog.names(family: "solar", query: "msg settings").contains("msg_settings_solar"))
precondition(catalog.names(family: "remix", query: "msg sEtTings").contains("msg_settings_remix"))
precondition(Icons.targets.count == 86 && Icons.resources.count == 76)
for destination in Icons.targets {
    precondition(Icons.target(destination.area, destination.key)?.resource == destination.resource)
    for pack in Icons.Pack.builtins {
        precondition(pack.data(destination.resource, catalog: catalog) != nil)
    }
}
let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
let store = Icons.Store(directory: root, catalog: catalog)
defer { try? FileManager.default.removeItem(at: root) }
var draft = Icons.Pack.solar.copy(name: "Моя тема")
let id = draft.id
precondition(!draft.isBuiltin && draft.modifiedCount == 0 && draft.base == "solar")
let key = "tabs_chats_24"
let remix = catalog.mask("msg_settings", family: "remix")!
let original = draft.data(key, catalog: catalog)
draft.replace(key, with: "msg_settings_remix")
precondition(draft.modifiedCount == 1 && draft.data(key, catalog: catalog) == remix)
try store.save(draft)
precondition(store.load(id) == draft)
draft.replace(key, png: remix)
precondition(draft.replacements.isEmpty && draft.modifiedCount == 1)
try store.save(draft)
precondition(store.packs() == [draft])
draft.replace(key, with: nil)
precondition(draft.modifiedCount == 0 && draft.data(key, catalog: catalog) == original)
draft.replace(key, with: "absent")
precondition(!draft.isValid(catalog: catalog))
precondition((try? store.save(draft)) == nil)
precondition((try? store.save(.solar)) == nil)
precondition(store.load("base.solar") == nil && store.load("../other") == nil)
precondition((try? store.remove("../other")) == nil)
try store.remove(id)
precondition(store.packs().isEmpty)
print("All 997 masks, 86 UI destinations, both families, pack changes and disk round trip passed")

let archive = try ChatModsIconArchive.encode(.solar, catalog: catalog)
let decoded = try ChatModsIconArchive.decode(archive) { data, ext in
    return ext == "png" && Icons.isTemplate(data) ? data : nil
}
precondition(decoded.skipped == 0 && decoded.pack.name == "Solar" && decoded.pack.isValid(catalog: catalog))
precondition(decoded.pack.custom.count == Icons.resources.count && decoded.pack.id != Icons.Pack.solar.id)
precondition(decoded.pack.custom["msg_settings"] == catalog.mask("msg_settings", family: "solar"))
for cutoff in [0, 21, 22, 46, archive.count / 2, archive.count - 1] {
    precondition((try? ChatModsIconArchive.decode(archive.prefix(cutoff)) { data, _ in data }) == nil)
}
var broken = archive
let pngRange = broken.range(of: Data([137, 80, 78, 71, 13, 10, 26, 10]))!
broken[pngRange.lowerBound + 35] ^= 0x11
precondition((try? ChatModsIconArchive.decode(broken) { data, _ in data }) == nil)
precondition((try? ChatModsIconArchive.zip(["../bad.png": remix])) == nil)
let meta = Data(#"{"schemaVersion":1,"packId":"android.sample","packName":"Из Android","icons":{"msg_settings":"icons/gear.png","other_android_item":"other.png"}}"#.utf8)
let android = try ChatModsIconArchive.zip(["metadata.json":meta, "icons/gear.png":remix])
let sample = try ChatModsIconArchive.decode(android) { data, _ in data }
precondition(sample.pack.name == "Из Android" && sample.skipped == 1 && sample.pack.custom["msg_settings"] == remix)
if let path = ProcessInfo.processInfo.environment["EXTERA_ICON_FIXTURE"] {
    try archive.write(to: URL(fileURLWithPath: path), options: .atomic)
}
print("Android .icons ZIP, metadata, PNG, integrity and partial mapping checks passed")
