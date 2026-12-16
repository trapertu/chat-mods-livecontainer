import UIKit
import Display
import TelegramUIPreferences

@main
final class PreviewApp: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: nil, sessionRole: session.role)
        config.delegateClass = PreviewScene.self
        return config
    }
}

final class PreviewScene: UIResponder, UIWindowSceneDelegate {
    private typealias Icons = ChatModsInterfaceIcons
    private let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    private var report = ""
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene)
        self.window = window
        window.overrideUserInterfaceStyle = .light
        let tabs = ChatModsTabEditor(onSave: {})
        let navigation = UINavigationController(rootViewController: tabs)
        window.rootViewController = navigation
        window.makeKeyAndVisible()
        Task { @MainActor in
            do {
                try await self.check(tabs, navigation, window)
                self.note("PASS")
                self.signal("done")
            } catch {
                self.note("FAIL \(error)")
                self.signal("failed")
            }
        }
    }

    private func signal(_ value: String) {
        try? Data(value.utf8).write(to: self.documents.appendingPathComponent("stage.txt"), options: .atomic)
    }

    private func note(_ value: String) {
        self.report += value + "\n"
        try? Data(self.report.utf8).write(to: self.documents.appendingPathComponent("report.txt"), options: .atomic)
    }

    private struct Failure: Error, CustomStringConvertible {
        let description: String
        init(_ value: String) { self.description = value }
    }

    private func assertUI(_ value: Bool, _ label: String) throws {
        if !value { throw Failure(label) }
        self.note("OK \(label)")
    }

    private func capture(_ name: String) async throws {
        try await Task.sleep(nanoseconds: 850_000_000)
        self.window?.layoutIfNeeded()
        self.signal(name)
        for _ in 0..<400 {
            if FileManager.default.fileExists(atPath: self.documents.appendingPathComponent("ack-" + name).path) { return }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        throw Failure("No capture acknowledgement for " + name)
    }

    private func check(_ tabs: ChatModsTabEditor, _ nav: UINavigationController, _ window: UIWindow) async throws {
        self.note("Window \(window.bounds), scale \(window.traitCollection.displayScale)")
        try await self.capture("01-tabs")
        try self.assertUI(tabs.tableView.numberOfRows(inSection: 0) == 6, "Six tabs")
        for (index, tab) in ChatModsNavigation.Tab.allCases.enumerated() {
            let path = IndexPath(row: index, section: 0)
            let cell = tabs.tableView.cellForRow(at: path)
            let content = cell?.contentConfiguration as? UIListContentConfiguration
            try self.assertUI(content?.text == tab.title && cell?.showsReorderControl == true, tab.title)
            if !tab.canHide {
                tabs.tableView(tabs.tableView, didSelectRowAt: path)
                tabs.tableView.layoutIfNeeded()
                try self.assertUI(tabs.tableView.cellForRow(at: path)?.accessibilityValue == "Всегда доступна", "Mandatory tab \(index)")
            }
        }
        let calls = IndexPath(row: 1, section: 0)
        let first = IndexPath(row: 0, section: 0)
        tabs.tableView(tabs.tableView, didSelectRowAt: calls)
        tabs.tableView(tabs.tableView, moveRowAt: calls, to: first)
        tabs.tableView.reloadData()
        try await self.capture("02-hidden")
        try self.assertUI(tabs.tableView.cellForRow(at: first)?.accessibilityValue == "Скрыта", "Hidden tab moved to the top")

        guard let catalog = Icons.catalog else { throw Failure("Missing icon catalog") }
        self.note("Loaded \(catalog.masks.count) masks")
        let pack = Icons.Pack.solar.copy(name: "Мой Solar")
        var saved = false
        let editor = ChatModsIconEditor(pack: pack, onSave: { saved = true })
        nav.setViewControllers([editor], animated: false)
        try await self.capture("03-icons")
        try self.assertUI(editor.tableView.numberOfSections == Icons.Area.allCases.count, "All icon sections")
        window.overrideUserInterfaceStyle = .dark
        try await self.capture("04-dark")
        editor.tableView(editor.tableView, didSelectRowAt: first)
        try await self.capture("05-solar")
        guard let grid = nav.topViewController as? UICollectionViewController, let search = grid.navigationItem.searchController else { throw Failure("Missing glyph picker") }
        let solar = catalog.names(family: "solar", query: "")
        try self.assertUI(grid.collectionView.numberOfItems(inSection: 0) == solar.count && solar.count > 1, "Solar glyphs")
        try self.assertUI(grid.collectionView.visibleCells.filter { $0.accessibilityTraits.contains(.selected) }.count == 1, "One selected glyph")
        search.searchBar.selectedScopeButtonIndex = 1
        search.searchResultsUpdater?.updateSearchResults(for: search)
        try await self.capture("06-remix")
        let remix = catalog.names(family: "remix", query: "")
        try self.assertUI(grid.collectionView.numberOfItems(inSection: 0) == remix.count && remix.count > 1, "Remix glyphs")
        grid.collectionView.delegate?.collectionView?(grid.collectionView, didSelectItemAt: IndexPath(item: 1, section: 0))
        try await self.capture("07-edited")
        try self.assertUI(nav.topViewController === editor && editor.tableView.cellForRow(at: first)?.accessibilityValue == "Заменено", "Replacement visible after pop")
        guard let filter = editor.navigationItem.searchController else { throw Failure("No search") }
        filter.searchBar.text = "no-icon-matches-this-query"
        editor.updateSearchResults(for: filter)
        try await self.capture("08-empty")
        try self.assertUI(editor.tableView.numberOfSections == 0 && editor.tableView.backgroundView != nil, "Empty results")
        filter.searchBar.text = ""
        editor.updateSearchResults(for: filter)
        window.overrideUserInterfaceStyle = .light
        try await self.capture("09-restored")
        guard let save = editor.navigationItem.rightBarButtonItems?.first, let action = save.action else { throw Failure("No save button") }
        UIApplication.shared.sendAction(action, to: save.target, from: save, for: nil)
        try self.assertUI(saved && Icons.packs.contains(where: { $0.id == pack.id && $0.modifiedCount == 1 }), "Saved and reloaded edited pack")

        let svg = Data(##"<svg width="24" height="24" viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg"><path fill="#ffffff" d="M12 2 L22 22 H2 Z"/></svg>"##.utf8)
        guard let vector = ChatModsIconFile.template(svg, extension: "svg") else { throw Failure("SVG rendering") }
        try self.assertUI(Icons.isTemplate(vector), "SVG converted to 84 px mask")
        try self.assertUI(ChatModsIconFile.template(vector, extension: "png") != nil, "PNG import")
        let bytes = try ChatModsIconArchive.encode(pack, catalog: catalog)
        let result = try ChatModsIconArchive.decode(bytes, convert: { ChatModsIconFile.template($0, extension: $1) })
        try self.assertUI(result.skipped == 0 && result.pack.custom.count == Icons.resources.count, "All \(Icons.resources.count) resources survive .icons export/import")
    }
}
