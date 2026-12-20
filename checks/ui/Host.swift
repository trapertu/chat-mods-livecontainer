import UIKit
import CryptoKit
@preconcurrency import WebKit
import AVFoundation
import AudioToolbox
import Display
import TelegramUIPreferences
import ProfileModel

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
        let container = UIViewController()
        window.rootViewController = container
        container.addChild(navigation)
        navigation.view.frame = container.view.bounds
        navigation.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        container.view.addSubview(navigation.view)
        navigation.didMove(toParent: container)
        window.makeKeyAndVisible()
        Task { @MainActor in
            do {
                if UserDefaults.standard.string(forKey: "ExteraPreviewScope") == "web-push" {
                    try await Task.sleep(nanoseconds: 650_000_000)
                    try await self.checkWebPush(window)
                } else {
                    try await self.check(tabs, navigation, window)
                }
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
        // A single simctl screenshot can take minutes on a busy runner. Save
        // the settled UIKit frame locally, keeping the raw simctl video too.
        if UserDefaults.standard.string(forKey: "ExteraPreviewScope") != "all-simctl" {
            guard let window = self.window else { throw Failure("No window for " + name) }
            let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                _ = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            guard let data = image.pngData(), !data.isEmpty else { throw Failure("No image for " + name) }
            try data.write(to: self.documents.appendingPathComponent(name + ".png"), options: .atomic)
            self.note("Frame " + name)
            return
        }
        self.signal(name)
        // A cold simctl screenshot can take over 100 seconds on a busy runner.
        // Keep the frame still until the runner has actually saved the PNG.
        let first = name == "01-tabs" || name == "46-webpush"
        for _ in 0..<(first ? 1800 : 900) {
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
        guard let grid = nav.topViewController as? UICollectionViewController, grid.navigationItem.searchController != nil else { throw Failure("Missing glyph picker") }
        let solar = catalog.names(family: "solar", query: "")
        try self.assertUI(grid.collectionView.numberOfItems(inSection: 0) == solar.count && solar.count > 1, "Solar glyphs")
        try self.assertUI(grid.collectionView.visibleCells.filter { $0.accessibilityTraits.contains(.selected) }.count == 1, "One selected glyph")
        let headers = grid.collectionView.visibleSupplementaryViews(ofKind: UICollectionView.elementKindSectionHeader)
        guard let family = headers.flatMap({ $0.subviews }).compactMap({ $0 as? UISegmentedControl }).first(where: { $0.accessibilityIdentifier == "exteraGram.iconFamily" }) else { throw Failure("No icon family selector") }
        family.selectedSegmentIndex = 1
        family.sendActions(for: .valueChanged)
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

        for width: CGFloat in [212, 244, 288, 354] {
            for sticker in [false, true] {
                let title = sticker ? "Размер стикеров" : "Закругление аватарок"
                let badge = UILabel()
                badge.text = sticker ? "200" : "Круг"
                let header = ChatModsRowLayout.sliderHeader(title, page: sticker ? .chats : .appearance, badge: badge, reset: sticker ? UIButton(type: .system) : nil)
                let size = header.systemLayoutSizeFitting(CGSize(width: width, height: 0), withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
                header.frame = CGRect(x: 0, y: 0, width: width, height: size.height)
                header.layoutIfNeeded()
                let caption = header.arrangedSubviews[0] as! UILabel
                let chip = header.arrangedSubviews[1]
                try self.assertUI(caption.frame.minX == 0 && caption.frame.width >= 110 && caption.frame.maxX <= chip.frame.minX, "Slider title and value fit")
                try self.assertUI(badge.bounds.width + 1 >= badge.intrinsicContentSize.width && caption.frame.height + 1 >= caption.sizeThatFits(CGSize(width: caption.frame.width, height: 500)).height, "Slider label is not cropped")
            }
        }

        let showcase = UIView(frame: window.bounds)
        showcase.backgroundColor = .systemGroupedBackground
        window.addSubview(showcase)
        let samples = UIStackView()
        samples.axis = .vertical
        samples.spacing = 16
        samples.frame = CGRect(x: 18, y: window.safeAreaInsets.top + 24, width: window.bounds.width - 36, height: 390)
        showcase.addSubview(samples)
        let heading = UILabel()
        heading.font = .systemFont(ofSize: 24, weight: .bold)
        heading.text = "Pill Stack"
        samples.addArrangedSubview(heading)
        let field = UIView()
        field.backgroundColor = .secondarySystemGroupedBackground
        field.layer.cornerRadius = 22
        field.heightAnchor.constraint(equalToConstant: 44).isActive = true
        samples.addArrangedSubview(field)
        let hint = UILabel(frame: CGRect(x: 16, y: 0, width: 120, height: 44))
        hint.text = "Поиск"
        hint.textColor = .secondaryLabel
        field.addSubview(hint)
        for demo in [["BTC", "BTC 78 400 $", "USD", "USD 82.40 ₽"], ["GRAM", "GRAM 2.500 $", "Время", "19:42"]] {
            let row = UIStackView()
            row.axis = .horizontal
            row.alignment = .center
            row.spacing = 12
            for index in [0, 2] {
                let face = ChatModsPillFace(frame: .zero)
                face.display(demo[index], text: demo[index + 1])
                face.setContentHuggingPriority(.required, for: .horizontal)
                row.addArrangedSubview(face)
            }
            row.addArrangedSubview(UIView())
            samples.addArrangedSubview(row)
        }
        for sticker in [false, true] {
            let card = ChatModsRowLayout.stack(.vertical, 8)
            ChatModsRowLayout.inset(card, 14)
            card.backgroundColor = .secondarySystemGroupedBackground
            card.layer.cornerRadius = 14
            let badge = UILabel()
            badge.text = sticker ? "150" : "Круг"
            card.addArrangedSubview(ChatModsRowLayout.sliderHeader(sticker ? "Размер стикеров" : "Закругление аватарок", page: sticker ? .chats : .appearance, badge: badge, reset: sticker ? UIButton(type: .system) : nil))
            let slider = UISlider()
            slider.value = sticker ? 0.64 : 1
            card.addArrangedSubview(slider)
            samples.addArrangedSubview(card)
        }
        samples.addArrangedSubview(UIView())
        samples.layoutIfNeeded()
        // A copy in the app container may disappear after Files dismisses.
        // The editor must only use data captured in the picker callback.
        guard let clock = Bundle.main.url(forResource: "chatmods-test", withExtension: "pill") else {
            throw Failure("No pill import fixture")
        }
        let temporaryClock = self.documents.appendingPathComponent("Часы (1).PILL")
        try FileManager.default.copyItem(at: clock, to: temporaryClock)
        let pickedData = try ChatModsPills.readWidgetFile(temporaryClock)
        try FileManager.default.removeItem(at: temporaryClock)
        let imported = try ChatModsPills.importWidget(pickedData)
        try self.assertUI(imported.name == "Часы · тест" && imported.tap == .copy && imported.style.emoji == "🌙", "Files copy opens the clock after the temporary URL disappears")
        let stackKeys = ["Время", "Дата", "Использование памяти"]
        ChatModsPills.update(stackKeys)
        ChatModsPills.select("Время")
        let pills = ChatModsPillStackView(frame: CGRect(x: field.bounds.width - 192, y: 0, width: 184, height: 44))
        pills.reload(stackKeys)
        field.addSubview(pills)
        pills.layoutIfNeeded()
        try self.assertUI(pills.point(inside: CGPoint(x: 176, y: 22), with: nil) && !pills.point(inside: CGPoint(x: 8, y: 22), with: nil), "Only the visible widget takes touches")
        pills.advance()
        try await Task.sleep(nanoseconds: 650_000_000)
        try self.assertUI(pills.selected == "Дата" && ChatModsPills.selection(in: stackKeys) == "Дата", "Pill Stack advances and remembers selection")
        try await self.capture("09-pills")
        let snow = ChatModsSnowView.updateList(in: window, size: window.bounds.size, existing: nil, enabled: true)
        snow?.layoutIfNeeded()
        try self.assertUI(snow?.bounds == window.bounds && snow?.isUserInteractionEnabled == false, "Snow covers the list and passes touches through")
        if !UIAccessibility.isReduceMotionEnabled && !ProcessInfo.processInfo.isLowPowerModeEnabled && UIApplication.shared.applicationState == .active {
            let flakes = snow?.layer.sublayers ?? []
            try self.assertUI(flakes.count >= 18 && flakes.allSatisfy { $0.animation(forKey: "snowfall") != nil }, "All snow particles have a full-height animation")
        }
        try await self.capture("09-snow")
        let removed = ChatModsSnowView.updateList(in: window, size: window.bounds.size, existing: snow, enabled: false)
        try self.assertUI(removed == nil && snow?.superview == nil, "Disabling snow removes the layer")

        showcase.removeFromSuperview()
        let menu = ChatModsDrawerEditor(onSave: {})
        nav.setViewControllers([menu], animated: false)
        try await self.capture("10-menu")
        let visible = menu.tableView.numberOfRows(inSection: 0)
        menu.tableView(menu.tableView, didSelectRowAt: first)
        try self.assertUI(menu.tableView.numberOfRows(inSection: 0) == visible - 1, "Removed archive")
        menu.tableView(menu.tableView, didSelectRowAt: IndexPath(row: 0, section: 1))
        try self.assertUI(menu.tableView.numberOfRows(inSection: 0) == visible, "Reinserted archive")
        menu.tableView(menu.tableView, didSelectRowAt: IndexPath(row: 1, section: 2))
        menu.tableView.setContentOffset(.zero, animated: false)
        var selected: [ChatModsDrawerPlan.Item] = []
        guard let host = nav.view.superview, host.window === window else { throw Failure("No visible tab container") }
        self.note("Drawer host \(host.bounds) safe area \(host.safeAreaInsets)")
        let drawer = ChatModsDrawer(host: host, canOpen: { true }, content: { nav.view }, style: { window.overrideUserInterfaceStyle }, model: {
            let users = ["Алексей", "Работа"].enumerated().map { index, name in
                ChatModsDrawerContent.Profile(name: name, subtitle: index == 0 ? "@alex" : "Номер скрыт", selected: index == 0, premium: index == 0, avatar: { side in
                    let image = UILabel()
                    image.text = String(name.prefix(1))
                    image.backgroundColor = index == 0 ? .systemIndigo : .systemTeal
                    image.textColor = .white
                    image.textAlignment = .center
                    image.font = .systemFont(ofSize: side * 0.4, weight: .medium)
                    image.layer.cornerRadius = side / 2
                    image.clipsToBounds = true
                    return image
                }, activate: {})
            }
            return ChatModsDrawerContent(profiles: users, background: .systemBackground, foreground: .label, secondary: .secondaryLabel, accent: .systemBlue, separator: .separator, toggleTheme: {}, restoreTheme: {}, appearance: {}, proxy: {}, addAccount: {})
        }, perform: { selected.append($0) })
        let edge = CGPoint(x: 8, y: host.bounds.midY)
        UserDefaults.standard.set(false, forKey: ChatModsDrawerPlan.enabledKey)
        try self.assertUI(!drawer.wantsEdge(edge), "Inactive drawer leaves gestures alone")
        UserDefaults.standard.set(true, forKey: ChatModsDrawerPlan.enabledKey)
        try self.assertUI(drawer.wantsEdge(edge), "Active left edge")
        let simulated = UIEdgeInsets(top: 54, left: 0, bottom: 34, right: 0)
        try self.assertUI(ChatModsDrawer.combinedInsets(view: .zero, window: .zero, layout: simulated) == simulated, "Zero UIKit insets use Telegram's status bar")
        try self.assertUI(ChatModsDrawer.combinedInsets(view: .zero, window: simulated, layout: .zero) == simulated, "Window insets protect a zero-inset tab node")
        try self.assertUI(ChatModsDrawer.combinedInsets(view: simulated, window: simulated, layout: simulated) == simulated, "Overlapping status bar insets counted once")
        drawer.updateLayoutInsets(simulated)
        try self.assertUI(!drawer.wantsEdge(CGPoint(x: 8, y: 30)), "No drawer gesture under the status bar")
        drawer.updateLayoutInsets(.zero)
        try self.assertUI(!drawer.wantsEdge(CGPoint(x: host.safeAreaInsets.left + 64, y: edge.y)), "Interior swipe remains available")
        try await self.capture("11-ready")
        for (index, immersive) in [false, true].enumerated() {
            UserDefaults.standard.set(immersive, forKey: ChatModsDrawerPlan.immersiveKey)
            window.overrideUserInterfaceStyle = immersive ? .dark : .light
            drawer.present()
            try await self.capture(index == 0 ? "12-drawer" : "14-immersive")
            guard let panel = host.subviews.last, let table = self.drawerTable(panel) else { throw Failure("Drawer table missing") }
            let expected = ChatModsDrawerPlan.width(available: window.bounds.width) * (immersive ? 1 : 0.3)
            try self.assertUI(UIAccessibility.isReduceMotionEnabled || abs(nav.view.transform.tx - expected) < 0.5, "Content offset \(expected)")
            try self.assertUI(table.numberOfSections == 2, "Menu divider")
            let tableRect = table.convert(table.bounds, to: panel)
            let statusBottom = max(panel.safeAreaInsets.top, window.safeAreaInsets.top, window.windowScene?.statusBarManager?.statusBarFrame.height ?? 0)
            try self.assertUI(abs(tableRect.minY - statusBottom - 16.0) < 0.5, "Drawer content starts sixteen points below the status area")
            let raisedBar = UIEdgeInsets(top: statusBottom + 18, left: 0, bottom: 34, right: 0)
            drawer.updateLayoutInsets(raisedBar)
            panel.layoutIfNeeded()
            let withCall = table.convert(table.bounds, to: panel)
            try self.assertUI(abs(withCall.minY - raisedBar.top - 16.0) < 0.5 && abs(withCall.maxY - panel.bounds.maxY) < 0.5, "Open drawer follows a taller Telegram status area")
            drawer.updateLayoutInsets(.zero)
            panel.layoutIfNeeded()
            try self.assertUI(abs(table.convert(table.bounds, to: panel).minY - tableRect.minY) < 0.5, "Drawer returns to its normal inset")
            try self.assertUI(abs(tableRect.maxY - panel.bounds.maxY) < 0.5, "Drawer fits above the bottom edge")
            guard let header = table.tableHeaderView, let picker = header.subviews.compactMap({ $0 as? UIButton }).first(where: { $0.accessibilityIdentifier == "exteraDrawer.accounts" }) else { throw Failure("Drawer identity missing") }
            let appearance = header.subviews.compactMap { $0 as? UIButton }.first { $0.accessibilityIdentifier == "exteraDrawer.theme" }
            try self.assertUI(appearance?.menu?.children.count == 2, "Drawer offers the original theme schedule and appearance settings")
            try self.assertUI(header.bounds.height == 160 && picker.accessibilityLabel == "Алексей, @alex", "Current account and username")
            if !immersive {
                picker.sendActions(for: .touchUpInside)
                try await self.capture("12-accounts")
                try self.assertUI(header.bounds.height == 308, "Accounts expand inside the menu")
                picker.sendActions(for: .touchUpInside)
                try await Task.sleep(nanoseconds: 350_000_000)
                try self.assertUI(header.bounds.height == 160, "Accounts collapse")
            }
            if immersive {
                try self.assertUI(panel.accessibilityPerformEscape(), "Escape closes drawer")
            } else {
                table.delegate?.tableView?(table, didSelectRowAt: first)
            }
            try await self.capture(index == 0 ? "13-closed" : "15-closed")
            try self.assertUI(selected == [.archive] && nav.view.transform.isIdentity && !drawer.isVisible, "Dismissal restores original geometry")
        }
        try await self.checkWindowMotion(host)
        try await self.checkPlayer(host)
        try await self.checkCoverPalette(host)
        try self.checkMusicSpeed()
        try await self.checkProfileTint(host)
        try await self.checkBrowser(host)
        try await self.checkBookmarks(host)
        try await self.checkLanguages()
        try await self.checkSettingsLinks(host)
        try await self.checkRegistrationDates(host)
        try await self.checkDirectConnection()
        try await self.checkRoundOptions(host)
        try await self.checkWebPush(window)
        try await self.checkLocalImageRules()
    }

    // Visualize the production AOSP samples using a real editor as the
    // foreground. The Telegram navigation coordinator is covered by the IPA.
    private func checkWindowMotion(_ host: UIView) async throws {
        let foreground = UINavigationController(rootViewController: ChatModsTabEditor(onSave: {}))
        guard let parent = self.window?.rootViewController else { throw Failure("No foreground container") }
        parent.addChild(foreground)
        foreground.view.frame = host.bounds
        host.addSubview(foreground.view)
        foreground.didMove(toParent: parent)
        let layer = foreground.view.layer
        for open in [true, false] {
            let progress = (0...54).map { CGFloat($0) / 54 }
            let samples = ChatModsWindowMotion.frames(open: open, progress: progress, width: host.bounds.width)
            let x = CAKeyframeAnimation(keyPath: "position.x")
            x.values = samples.map { NSNumber(value: Double(host.bounds.midX + $0.x)) }
            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = samples.map { NSNumber(value: Double($0.alpha)) }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.opacity = open ? 1 : 0
            layer.position.x = host.bounds.midX + (open ? 0 : ChatModsWindowMotion.distance)
            for effect in [x, fade] {
                effect.duration = ChatModsWindowMotion.duration
                effect.calculationMode = .linear
                layer.add(effect, forKey: effect.keyPath)
            }
            CATransaction.commit()
            try await self.capture(open ? "16-slidein" : "17-slideout")
            // The simulator can defer the Core Animation completion by several
            // frames during video capture. Wait for the actual animation keys.
            for _ in 0..<50 {
                if layer.animation(forKey: "position.x") == nil && layer.animation(forKey: "opacity") == nil { break }
                try await Task.sleep(nanoseconds: 50_000_000)
            }
            let settled = layer.animation(forKey: "position.x") == nil && layer.animation(forKey: "opacity") == nil
            let finalX = host.bounds.midX + (open ? 0 : ChatModsWindowMotion.distance)
            try self.assertUI(settled && abs(layer.position.x - finalX) < 0.5 && layer.opacity == (open ? 1 : 0), open ? "Enter settled" : "Exit settled")
        }
        foreground.willMove(toParent: nil)
        foreground.view.removeFromSuperview()
        foreground.removeFromParent()
    }

    // Only the production artwork/lyrics/queue selector is hosted here. No
    // mock Telegram playlist or account, and no outbound lyrics requests.
    private func checkPlayer(_ host: UIView) async throws {
        typealias Mode = ChatModsPlayerMode
        let d = UserDefaults.standard
        let network = "ChatMods.player.lyrics"
        let keys = [network, Mode.key, "ChatMods.player.subtitle", "ChatMods.player.betterLyrics", "ChatMods.player.LrcMux", "ChatMods.player.LRCLIB", "ChatMods.player.progress"]
        let original = d.dictionaryRepresentation()
        defer { for key in keys { d.set(original[key], forKey: key) } }
        for key in keys { d.removeObject(forKey: key) }
        guard let parent = self.window?.rootViewController else { throw Failure("No player container") }
        let canvas = UIView(frame: host.bounds)
        canvas.backgroundColor = .systemGroupedBackground
        canvas.overrideUserInterfaceStyle = .light
        host.addSubview(canvas)
        defer { canvas.removeFromSuperview() }
        let deck = ChatModsPlayerDeck()
        let normalFrame = CGRect(x: 16, y: host.safeAreaInsets.top + 26, width: host.bounds.width - 32, height: host.bounds.height - host.safeAreaInsets.top - 280)
        var networkCalls = 0
        var position = 4.5
        deck.parentController = { [weak parent] in parent }
        deck.makeLyrics = { networkCalls += 1; return nil }
        deck.onModeChanged = { [weak deck] in
            guard let deck else { return }
            deck.frame = normalFrame
            if deck.mode == .queue { deck.frame.size.height = 44 }
            deck.layoutIfNeeded()
        }
        deck.frame = normalFrame
        deck.updateTrack(version: 1, title: "Тест плеера", artist: "exteraGram")
        canvas.addSubview(deck)
        deck.layoutIfNeeded()
        guard let selector = deck.subviews.compactMap({ $0 as? UISegmentedControl }).first else { throw Failure("Missing player tabs") }
        func tab(_ mode: Mode) {
            selector.selectedSegmentIndex = mode.rawValue
            selector.sendActions(for: .valueChanged)
        }
        func find(_ view: UIView, _ id: String) -> UIView? {
            if view.accessibilityIdentifier == id { return view }
            for child in view.subviews { if let match = find(child, id) { return match } }
            return nil
        }
        guard let load = find(deck, "exteraGram.player.load") as? UIButton else { throw Failure("Missing lyrics action") }
        try self.assertUI(Mode.read() == .cover && selector.numberOfSegments == 3, "Artwork is the initial mode")
        try await self.capture("18-cover")
        tab(.lyrics)
        try self.assertUI(Mode.read() == .lyrics && load.isHidden && networkCalls == 0, "Opening lyrics with network off is local only")
        try await self.capture("19-offline")
        guard let url = Bundle.main.url(forResource: "lyrics-check", withExtension: "m4a") else { throw Failure("Missing M4A fixture") }
        let lines = await ChatModsEmbeddedLyrics.read(url)
        try self.assertUI(lines.map { $0.time ?? -1 } == [0, 2, 4, 6, 8] && lines[2].text == "Слышен утренний трамвай", "Read five timestamps and Cyrillic text from local M4A")
        let ignored = await ChatModsEmbeddedLyrics.read(URL(string: "https://example.invalid/test.m4a")!)
        try self.assertUI(ignored.isEmpty, "Rejected remote URL without opening it")
        try self.assertUI(ChatModsEmbeddedLyrics.audioExtension(name: "MUSIC.MP3", mimeType: "") == "mp3" && ChatModsEmbeddedLyrics.audioExtension(name: nil, mimeType: "audio/mp4") == "m4a" && ChatModsEmbeddedLyrics.audioExtension(name: "playlist.m3u8", mimeType: "text/plain") == nil, "Audio allowlist excludes playlists")
        var localShows = 0
        deck.setLocalLyrics(version: 1) {
            localShows += 1
            return ChatModsLyricsSheet(song: "Тест плеера", artist: "exteraGram", duration: 10, embedded: true, local: lines, position: { position }, seek: { position = $0 })
        }
        try await self.capture("20-lyrics")
        guard let sheet = parent.children.compactMap({ $0 as? ChatModsLyricsSheet }).first else { throw Failure("No embedded lyric sheet") }
        let table = sheet.tableView!
        let current = table.cellForRow(at: IndexPath(row: 2, section: 0))
        try self.assertUI(table.numberOfRows(inSection: 0) == 5 && current?.accessibilityTraits.contains(.selected) == true && networkCalls == 0, "Highlighted third line at 4.5 seconds without network")
        sheet.tableView(table, didSelectRowAt: IndexPath(row: 3, section: 0))
        try self.assertUI(position == 6, "Selecting line four seeks to 6s")
        canvas.overrideUserInterfaceStyle = .dark
        try await self.capture("21-seek")
        try self.assertUI(table.cellForRow(at: IndexPath(row: 3, section: 0))?.accessibilityTraits.contains(.selected) == true, "Selection follows playback")
        tab(.queue)
        try self.assertUI(Mode.read() == .queue && ChatModsPlayerDeck().mode == .queue && deck.frame.height == 44 && !deck.frame.contains(CGPoint(x: deck.frame.midX, y: deck.frame.maxY + 1)), "Queue leaves space for Telegram and restores on reopen")
        tab(.lyrics)
        try self.assertUI(localShows == 1, "Reuse local text on tab change")
        deck.isHidden = true
        deck.clearLyrics()
        try self.assertUI(sheet.parent == nil, "Detached embedded controller when vertical space runs out")
        deck.isHidden = false
        try self.assertUI(localShows == 2, "Restored local text when space returned")
        d.set(true, forKey: network)
        deck.updateTrack(version: 2, title: "Без встроенного текста", artist: "exteraGram")
        deck.setLocalLyrics(version: 1) { localShows += 1; return nil }
        try self.assertUI(localShows == 2 && networkCalls == 0 && !load.isHidden && self.drawerTable(deck) == nil, "Track change rejects stale lines and requests no data")
        try await self.capture("22-confirm")
        deck.frame = CGRect(x: normalFrame.minX, y: normalFrame.minY, width: 280, height: 234)
        deck.layoutIfNeeded()
        try await self.capture("23-small")
        let buttonBounds = load.convert(load.bounds, to: deck)
        try self.assertUI(buttonBounds.width <= 280 && buttonBounds.height > 0 && buttonBounds.minX >= 0 && buttonBounds.maxX <= 280, "Lyrics action fits narrow layout")
        load.sendActions(for: .touchUpInside)
        try self.assertUI(networkCalls == 1, "Only the explicit action reaches the network factory stub")
        deck.updateTrack(version: 3, title: nil, artist: nil)
        try self.assertUI(load.isHidden && networkCalls == 1, "No action for missing metadata")
        d.set(false, forKey: network)
        let xml = """
        <tt xmlns:it="urn:example"><head><metadata>
        <translation xml:lang="ru"><text for="L1">Город просыпается</text><text for="L2">В окнах горит рассвет</text><text for="L3">Слышен утренний трамвай</text></translation>
        <transliteration><text for="L1">Machi ga mezameru</text><text for="L2">Mado ni asahi ga sasu</text><text for="L3">Asa no densha ga kikoeru</text></transliteration>
        </metadata></head><body><div>
        <p it:key="L1" begin="0s">街が目覚める</p>
        <p it:key="L2" begin="2s">窓に朝日が差す</p>
        <p it:key="L3" begin="4s">朝の電車が聞こえる</p>
        <p it:key="L4" begin="6s">Строка без отдельного перевода</p>
        </div></body></tt>
        """
        let tagged = ChatModsLyrics.parseDocument(xml, language: "ru-RU")
        try self.assertUI(tagged.count == 4 && tagged[0].subtitle(mode: .translation, language: "de") == nil, "Respect Telegram language and missing TTML translations")
        position = 3
        deck.frame = normalFrame
        for mode in [ChatModsLyrics.Subtitle.translation, .romanization] {
            d.set(mode.rawValue, forKey: "ChatMods.player.subtitle")
            d.set(mode == .translation ? 1 : 2, forKey: "ChatMods.player.progress")
            let version = mode.rawValue + 3
            deck.updateTrack(version: version, title: "Тест плеера", artist: "exteraGram")
            deck.setLocalLyrics(version: version) {
                ChatModsLyricsSheet(song: "Тест плеера", artist: "exteraGram", duration: 10, language: "ru", embedded: true, local: tagged, position: { position }, seek: { position = $0 })
            }
            try await self.capture(mode == .translation ? "24-translation" : "25-romanized")
            let label = self.drawerTable(deck)?.cellForRow(at: IndexPath(row: 1, section: 0))?.accessibilityLabel
            try self.assertUI(label?.contains(mode == .translation ? "В окнах горит рассвет" : "Mado ni asahi ga sasu") == true, "Rendered \(mode.title) below TTML line")
        }
        try self.assertUI(networkCalls == 1, "Local translation and romanization require no additional lookup")
        tab(.cover)
        deck.removeFromSuperview()
        try self.assertUI(!parent.children.contains(where: { $0 is ChatModsLyricsSheet }), "No retained child after removing player")
    }


    private func checkCoverPalette(_ host: UIView) async throws {
        typealias Palette = ChatModsCoverPalette
        let colors: [UIColor] = [.systemRed, .systemOrange, .systemYellow, .systemGreen, .systemTeal, .systemBlue, .systemIndigo, .systemPink]
        let backgrounds: [UIColor] = [.white, UIColor(white: 0.06, alpha: 1), UIColor(white: 0.46, alpha: 1)]
        func swatch(_ color: UIColor) -> CGImage {
            return UIGraphicsImageRenderer(size: CGSize(width: 32, height: 32)).image { output in
                color.setFill()
                output.fill(CGRect(x: 0, y: 0, width: 32, height: 32))
            }.cgImage!
        }
        try self.assertUI([UIColor.black, .white, .clear, .gray].allSatisfy({ Palette.seed(swatch($0)) == nil }), "Transparent and neutral covers keep the existing theme")
        let canvas = UIView(frame: host.bounds)
        canvas.backgroundColor = .systemGroupedBackground
        host.addSubview(canvas)
        defer { canvas.removeFromSuperview() }
        let title = UILabel()
        title.text = "Цвета мини-плеера"
        title.font = .preferredFont(forTextStyle: .title2)
        title.frame = CGRect(x: 20, y: host.safeAreaInsets.top + 10, width: host.bounds.width - 40, height: 44)
        canvas.addSubview(title)
        let height = floor((host.bounds.height - title.frame.maxY - host.safeAreaInsets.bottom - 20) / CGFloat(colors.count))
        let width = floor((host.bounds.width - 42) / 2)
        var cases = 0
        for (row, color) in colors.enumerated() {
            let image = swatch(color)
            guard let seed = Palette.seed(image) else { throw Failure("No swatch for \(row)") }
            for (column, bg) in backgrounds.enumerated() {
                guard let palette = Palette(seed: seed, background: bg),
                      Palette.contrast(palette.accent, against: bg) >= 3,
                      Palette.contrast(palette.title, against: bg) >= 4.5,
                      Palette.contrast(palette.subtitle, against: bg) >= 4.5 else {
                    throw Failure("Insufficient contrast in row \(row), column \(column)")
                }
                cases += 1
                if column == 2 { continue }
                let view = UIView(frame: CGRect(x: 16 + CGFloat(column) * (width + 10), y: title.frame.maxY + 6 + CGFloat(row) * height, width: width, height: height - 8))
                view.backgroundColor = bg
                view.layer.cornerRadius = 12
                canvas.addSubview(view)
                let sample = UIImageView(image: UIImage(cgImage: image))
                sample.frame = CGRect(x: 10, y: view.bounds.midY - 15, width: 30, height: 30)
                sample.layer.cornerRadius = 7
                sample.clipsToBounds = true
                view.addSubview(sample)
                for index in 0...1 {
                    let text = UILabel()
                    text.font = .systemFont(ofSize: index == 0 ? 12 : 10)
                    text.text = index == 0 ? "Тест плеера" : "exteraGram"
                    text.textColor = index == 0 ? palette.title : palette.subtitle
                    text.frame = CGRect(x: 48, y: view.bounds.midY + CGFloat(index) * 16 - 16, width: width - 58, height: 16)
                    view.addSubview(text)
                }
                let line = UIView(frame: CGRect(x: 10, y: view.bounds.maxY - 8, width: width - 20, height: 2))
                line.backgroundColor = palette.accent
                view.addSubview(line)
            }
        }
        try self.assertUI(cases == 24, "Checked accent and text contrast on 24 cover/surface pairs")
        try await self.capture("26-palette")
    }


    private func checkMusicSpeed() throws {
        typealias Speed = ChatModsMusicSpeed
        let suite = "exteraGram.preview.speed." + UUID().uuidString
        guard let defaults = UserDefaults(suiteName: suite) else { throw Failure("No isolated music settings") }
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: Speed.key)
        try self.assertUI(!Speed.linkedPitch(music: true, defaults: defaults), "Standard player keeps the native time-stretch unit")
        defaults.set(true, forKey: ChatModsPlayerMode.enabledKey)
        try self.assertUI(Speed.linkedPitch(music: true, defaults: defaults) && !Speed.linkedPitch(music: false, defaults: defaults), "Pitch follows rate only in the extended music player")
        try self.assertUI(Speed.description(linkedPitch: false).componentSubType == kAudioUnitSubType_AUiPodTimeOther, "Voice and video keep their original audio component")

        let sampleRate = 44100.0
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2),
              let tone = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 88200),
              let destination = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1024),
              let channels = tone.floatChannelData else { throw Failure("Cannot prepare PCM buffers") }
        tone.frameLength = tone.frameCapacity
        for i in 0..<Int(tone.frameLength) {
            let value = Float(0.35 * sin(2 * Double.pi * 440.0 * Double(i) / sampleRate))
            channels[0][i] = value
            channels[1][i] = value
        }
        for rate in [0.75, 1.0, 1.5] {
            let engine = AVAudioEngine()
            let source = AVAudioPlayerNode()
            let unit = AVAudioUnitVarispeed()
            let actual = unit.audioComponentDescription
            let expected = Speed.description(linkedPitch: true)
            guard actual.componentType == expected.componentType, actual.componentSubType == expected.componentSubType, actual.componentManufacturer == expected.componentManufacturer else { throw Failure("Unexpected speed component") }
            engine.attach(source)
            engine.attach(unit)
            engine.connect(source, to: unit, format: format)
            engine.connect(unit, to: engine.mainMixerNode, format: format)
            try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 1024)
            engine.prepare()
            try engine.start()
            defer { source.stop(); engine.stop() }
            guard Speed.apply(rate, to: unit.audioUnit, linkedPitch: true) == noErr else { throw Failure("Could not set playback rate") }
            source.scheduleBuffer(tone)
            source.play()
            var previous: Float = 0
            var crossings = 0
            var frames = 0
            for block in 0..<32 {
                let status = try engine.renderOffline(1024, to: destination)
                guard status == .success, let samples = destination.floatChannelData?[0] else { throw Failure("Offline render failed") }
                if block < 4 { continue }
                for i in 0..<Int(destination.frameLength) {
                    if previous <= 0 && samples[i] > 0 { crossings += 1 }
                    previous = samples[i]
                }
                frames += Int(destination.frameLength)
            }
            let measured = Double(crossings) * sampleRate / Double(max(1, frames))
            try self.assertUI(frames > 20000 && abs(measured - 440 * rate) < 4, "Offline 440 Hz tone at \(rate)x rendered at \(Int(measured.rounded())) Hz")
        }
    }


    // Render the actual ProfileModel's colors over anonymous samples. The
    // logged-in ProfileScreen layout and Telegram gestures stay in the IPA.
    private func checkProfileTint(_ host: UIView) async throws {
        let suite = "exteraGram.preview.profile." + UUID().uuidString
        guard let defaults = UserDefaults(suiteName: suite) else { throw Failure("No isolated profile defaults") }
        defer { defaults.removePersistentDomain(forName: suite) }
        let source = ProfileLook.colorful(ProfileBackdropColors(center: ProfileRGB(rgb24: 0x8069cf), edge: ProfileRGB(rgb24: 0x294074), text: ProfileRGB(rgb24: 0xdcd8ff)))
        let fallback = ChatModsProfileTint.resolve(.standard, extent: .page)
        try self.assertUI(fallback == .standard && ChatModsProfileTint.card(fallback) == nil, "Profiles with no source color stay standard")
        let bright = profileColorLook(main: .white, secondary: ProfileRGB(rgb24: 0xffc936))
        let adjusted = ChatModsProfileTint.resolve(bright, extent: .page)
        guard case let .colorful(colors) = adjusted, let style = ChatModsProfileTint.card(adjusted) else { throw Failure("Missing profile style") }
        try self.assertUI(style.value.contrast(with: style.cardColor(over: colors.edge)) >= 4.5, "Bright profile background adjusted for readable white content")
        try self.assertUI(profileShownLook(source, tabsPinned: true, onChatTab: true) == .standard && profileShownLook(source, tabsPinned: true, onChatTab: false) == source, "Pinned chat reveals wallpaper and media retains profile color")
        let canvas = UIView(frame: host.bounds)
        canvas.overrideUserInterfaceStyle = .light
        canvas.backgroundColor = .systemGroupedBackground
        host.addSubview(canvas)
        defer { canvas.removeFromSuperview() }
        func color(_ rgb: ProfileRGB) -> UIColor { UIColor(red: rgb.r, green: rgb.g, blue: rgb.b, alpha: 1) }
        let layer = CAGradientLayer()
        layer.frame = canvas.bounds
        canvas.layer.addSublayer(layer)
        let first = host.safeAreaInsets.top + 252
        let box = UIView(frame: CGRect(x: 16, y: first, width: canvas.bounds.width - 32, height: 150))
        box.layer.cornerRadius = 24
        box.layer.cornerCurve = .continuous
        canvas.addSubview(box)
        func label(_ text: String, _ origin: CGFloat, _ font: UIFont) -> UILabel {
            let item = UILabel(frame: CGRect(x: 34, y: origin, width: canvas.bounds.width - 68, height: 30))
            item.font = font
            item.text = text
            canvas.addSubview(item)
            return item
        }
        let picture = UIImageView(image: UIImage(systemName: "person.crop.circle.fill"))
        picture.frame = CGRect(x: canvas.bounds.midX - 56, y: first - 200, width: 112, height: 112)
        picture.tintColor = .white
        canvas.addSubview(picture)
        let heading = label("Цвет профиля", first - 69, .systemFont(ofSize: 24, weight: .semibold))
        heading.textAlignment = .center
        heading.textColor = .white
        let values = [label("О себе", first + 12, .systemFont(ofSize: 14)), label("Тонирование профиля", first + 37, .systemFont(ofSize: 17)), label("Цвет из подарка", first + 80, .systemFont(ofSize: 14)), label("Образец оформления", first + 105, .systemFont(ofSize: 17))]
        let separator = UIView(frame: CGRect(x: 34, y: first + 74, width: canvas.bounds.width - 52, height: 0.5))
        canvas.addSubview(separator)
        let tabs = label("Медиа       Файлы       Музыка", first + 178, .systemFont(ofSize: 16, weight: .medium))
        tabs.textAlignment = .center
        for enabled in [false, true] {
            defaults.set(enabled, forKey: ChatModsProfileTint.key)
            let extent = ChatModsProfileTint.extent(defaults: defaults)
            let look = ChatModsProfileTint.resolve(source, extent: extent)
            let page = profilePageLook(look, extent: extent)
            guard case let .colorful(background) = look else { throw Failure("Missing sample backdrop") }
            let gradient = ProfileGradient(background)
            let fade = ProfileHeaderColorFade(firstCardMinY: first)
            let style = ChatModsProfileTint.card(page)
            try self.assertUI((style != nil) == enabled, "Full-page profile tint \(enabled ? "on" : "off")")
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.colors = (0...96).map { i in
                let y = canvas.bounds.height * CGFloat(i) / 96
                return color(gradient.color(atY: y)).withAlphaComponent(enabled ? 1 : fade.alpha(atY: y)).cgColor
            }
            box.backgroundColor = style.map { color($0.cardColor(over: gradient.color(atY: box.frame.midY))) } ?? .white
            for (index, item) in values.enumerated() {
                item.textColor = style.map { color(index % 2 == 0 ? $0.label : $0.value) } ?? (index % 2 == 0 ? .secondaryLabel : .label)
            }
            tabs.textColor = style.map { color($0.value) } ?? .systemBlue
            separator.backgroundColor = style.map { UIColor.white.withAlphaComponent($0.separatorAlpha) } ?? .separator
            CATransaction.commit()
            try await self.capture(enabled ? "28-profile" : "27-header")
        }
    }


    @MainActor
    private func checkBrowser(_ host: UIView) async throws {
        let d = UserDefaults.standard
        let key = ChatModsBrowserFilter.key
        let original = d.object(forKey: key)
        d.set(false, forKey: key)
        defer { d.set(original, forKey: key) }
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let web = WKWebView(frame: host.bounds, configuration: configuration)
        web.overrideUserInterfaceStyle = .light
        host.addSubview(web)
        defer { web.stopLoading(); web.removeFromSuperview() }
        let content = web.configuration.userContentController
        let filter = ChatModsBrowserFilter.bind(content)
        try self.assertUI(filter === ChatModsBrowserFilter.bind(content) && !filter.isActive && !filter.isEnabled, "One disabled binding per WebKit controller")
        guard let bundled = ChatModsBrowserRules.bundled() else { throw Failure("No bundled browser rules") }
        try self.assertUI(bundled.selectors.contains(".ad-leaderboard") && bundled.domains.count >= 20000, "Pinned WebKit data, \(bundled.domains.count) hosts, \(bundled.selectors.count) selectors")
        let html = """
        <!doctype html><html lang="ru"><head>
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'">
        <style>
        body { margin: 0; padding: 82px 22px; background: #f3f5f8; color: #172433; font: 17px/1.45 -apple-system, sans-serif }
        h1 { font-size: 30px; letter-spacing: -0.5px; line-height: 1.1; margin: 18px 0 }
        p { margin: 12px 0 }
        article { background: white; padding: 20px; border-radius: 18px }
        aside { background: #ffe4a8; border: 1px solid #edc06a; padding: 24px; border-radius: 16px; margin-bottom: 16px }
        small { font-size: 13px; font-weight: 600; color: #476283 }
        </style></head>
        <body><small>ПРОВЕРКА БРАУЗЕРА</small><h1>Новости города</h1>
        <aside id="testbanner" class="ad-leaderboard">Рекламный блок</aside>
        <article id="story"><small>СЕГОДНЯ</small><h1>Открылась новая набережная</h1>
        <p>Пешеходная дорожка соединила два парка. Теперь от моста до пристани можно дойти за десять минут.</p></article>
        </body></html>
        """
        func load() async throws -> String {
            web.loadHTMLString(html, baseURL: URL(string: "https://exteragram-test.invalid/"))
            for _ in 0..<240 {
                try await Task.sleep(nanoseconds: 100_000_000)
                if !web.isLoading {
                    let script = "document.getElementById('story') ? [getComputedStyle(document.getElementById('testbanner')).display, getComputedStyle(document.getElementById('story')).display].join('/') : 'pending'"
                    if let result = try? await web.evaluateJavaScript(script) as? String, result != "pending" { return result }
                }
            }
            throw Failure("Local browser fixture timeout")
        }
        let before = try await load()
        try self.assertUI(before == "block/block", "Unfiltered local page shows the ad and article")
        try await self.capture("29-unfiltered")
        let started = CACurrentMediaTime()
        var callbacks = 0
        filter.toggle { callbacks += 1 }
        filter.whenReady { callbacks += 1 }
        for _ in 0..<1200 {
            if filter.isActive && callbacks == 2 { break }
            if filter.status.contains("Не удалось") { break }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        self.note("WebKit prepare: \(String(format: "%.2f", CACurrentMediaTime() - started))s, \(filter.status)")
        try self.assertUI(filter.isActive && callbacks == 2, "WebKit compiled and applied bundled filters; pending requests resumed exactly once")
        let after = try await load()
        try self.assertUI(after == "none/block", "Ad hidden, ordinary article unchanged")
        try await self.capture("30-filtered")
        filter.toggle { callbacks += 1 }
        let restored = try await load()
        try self.assertUI(restored == "block/block" && !filter.isActive && callbacks == 3, "Disabling removes only the exteraGram rule list")
        let otherController = WKUserContentController()
        let other = ChatModsBrowserFilter.bind(otherController)
        defer { withExtendedLifetime(otherController) {} }
        let loaded = CACurrentMediaTime()
        filter.toggle { callbacks += 1 }
        try self.assertUI(filter.isActive && callbacks == 4 && CACurrentMediaTime() - loaded < 2, "Re-enable uses a warm compiled list")
        other.whenReady {}
        try self.assertUI(other.isActive && other.isEnabled, "A second WebKit controller uses the same setting")
        filter.toggle { callbacks += 1 }
        other.whenReady {}
        try self.assertUI(!filter.isActive && callbacks == 5 && !other.isEnabled && !other.isActive, "Restored browser switch state")
    }


    private func checkBookmarks(_ host: UIView) async throws {
        let canvas = UIView(frame: host.bounds)
        canvas.overrideUserInterfaceStyle = .light
        canvas.backgroundColor = .systemGroupedBackground
        host.addSubview(canvas)
        defer { canvas.removeFromSuperview() }
        var bookmarks = ChatModsProxyBookmarks<String>()
        let servers = ["first.invalid", "second.invalid", "third.invalid/base", "fourth.invalid"]
        bookmarks.rename(servers[2], to: " Работа ")
        bookmarks.rename(servers[1], to: "Дом")
        bookmarks.setPinned(servers[2], true)
        bookmarks.setPinned(servers[1], true)
        let data = try JSONEncoder().encode(bookmarks.records(for: servers))
        let restored = ChatModsProxyBookmarks(records: try JSONDecoder().decode([ChatModsProxyBookmarkRecord].self, from: data), servers: servers)
        try self.assertUI(restored == bookmarks && restored.ordered(servers) == [servers[2], servers[1], servers[0], servers[3]], "Proxy pin order and local names survive a round trip")
        let top = host.safeAreaInsets.top + 52
        let header = UILabel(frame: CGRect(x: 32, y: top, width: canvas.bounds.width - 64, height: 24))
        header.font = .systemFont(ofSize: 14, weight: .medium)
        header.text = "СОХРАНЁННЫЕ ПРОКСИ"
        header.textColor = .secondaryLabel
        canvas.addSubview(header)
        let group = UIView(frame: CGRect(x: 16, y: top + 32, width: canvas.bounds.width - 32, height: 4 * 72))
        group.backgroundColor = .secondarySystemGroupedBackground
        group.layer.cornerRadius = 22
        group.layer.cornerCurve = .continuous
        canvas.addSubview(group)
        let titles = ["📌 Работа", "📌 Дом", "first.invalid:1080", "fourth.invalid:1080"]
        for (i, server) in restored.ordered(servers).enumerated() {
            let item = ChatModsProxyEditor.title(address: server, port: server == servers[2] ? nil : 1080, name: restored.name(for: server), pinned: restored.isPinned(server), font: .systemFont(ofSize: 17), primary: .label, secondary: .secondaryLabel)
            try self.assertUI(item.string == titles[i], "Proxy title and port formatting \(i + 1)")
            let y = CGFloat(i) * 72
            let title = UILabel(frame: CGRect(x: 22, y: y + 13, width: group.bounds.width - 44, height: 22))
            title.attributedText = item
            group.addSubview(title)
            let detail = UILabel(frame: CGRect(x: 22, y: y + 37, width: group.bounds.width - 44, height: 20))
            detail.text = server == servers[2] ? "WEB" : "SOCKS5"
            detail.font = .systemFont(ofSize: 15)
            detail.textColor = .secondaryLabel
            group.addSubview(detail)
            if i > 0 {
                let separator = UIView(frame: CGRect(x: 22, y: y, width: group.bounds.width - 22, height: 0.5))
                separator.backgroundColor = .separator
                group.addSubview(separator)
            }
        }
        try await self.capture("31-proxies")
        guard let root = self.window?.rootViewController else { throw Failure("No presenter") }
        let dialog = ChatModsProxyEditor.rename(name: restored.name(for: servers[1]), russian: true, cancel: "Отмена", apply: { _ in })
        dialog.overrideUserInterfaceStyle = .light
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            root.present(dialog, animated: true) { done.resume() }
        }
        try await self.capture("32-rename")
        try self.assertUI(dialog.textFields?.first?.text == "Дом" && dialog.preferredAction?.title == "Сохранить", "Native proxy editor opens with existing name")
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            dialog.dismiss(animated: true) { done.resume() }
        }
        let maxPins = ChatModsProxyEditor.limit(russian: true)
        try self.assertUI(maxPins.title?.contains("10") == true && maxPins.actions.count == 1, "Limit alert explains how to free a pin")
    }


    private func checkLanguages() async throws {
        guard let root = self.window?.rootViewController else { throw Failure("No language picker presenter") }
        var selection: String?
        let picker = ChatModsLanguagePicker(
            title: "Язык черновиков",
            codes: ["en", "ja", "pt", "pt-BR", "de", "fr", "it", "ru", "tr", "ro", "es", "ko", "vi", "uk", "fi", "ar", "ja"],
            selected: "ja", recent: ["ja", "fr", "pt-BR"], locale: Locale(identifier: "ru")
        ) { selection = $0 }
        let nav = UINavigationController(rootViewController: picker)
        nav.overrideUserInterfaceStyle = .light
        nav.modalPresentationStyle = .pageSheet
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            root.present(nav, animated: true) { done.resume() }
        }
        try await self.capture("33-languages")
        try self.assertUI(picker.tableView.numberOfSections == 3 && picker.tableView.numberOfRows(inSection: 1) == 3 && picker.tableView.numberOfRows(inSection: 2) == 13, "Three recent languages with no duplicates")
        let top = IndexPath(row: 0, section: 1)
        try self.assertUI(picker.tableView.cellForRow(at: top)?.accessoryType == .checkmark, "Draft language is checked independently")
        picker.filter("日本語")
        try self.assertUI(picker.tableView.numberOfSections == 1 && picker.tableView.numberOfRows(inSection: 0) == 1, "Search by native name")
        picker.filter("xx-invalid")
        try self.assertUI(picker.tableView.numberOfSections == 0 && picker.tableView.backgroundView != nil, "Empty language search result")
        picker.navigationItem.searchController?.searchBar.text = "pt-BR"
        picker.filter("pt-BR")
        try self.assertUI(picker.tableView.numberOfSections == 1 && picker.tableView.numberOfRows(inSection: 0) == 1, "Brazilian Portuguese stays distinct")
        try await self.capture("34-code")
        picker.tableView(picker.tableView, didSelectRowAt: IndexPath(row: 0, section: 0))
        try self.assertUI(selection == "pt-BR", "Selection returns the Telegram language code")
        try await Task.sleep(nanoseconds: 650_000_000)
    }


    @MainActor
    private func checkLocalImageRules() async throws {
        let portFile = self.documents.appendingPathComponent("loopback-port.txt")
        guard let port = UInt16(try String(contentsOf: portFile, encoding: .ascii)), port > 0 else { throw Failure("No local image fixture") }
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 320, height: 480), configuration: config)
        defer { web.stopLoading() }
        func images(_ page: String, host: String) async throws -> String {
            guard host == "127.0.0.1" || host == "localhost", let url = URL(string: "http://\(host):\(port)/\(page)") else { throw Failure("Loopback URL") }
            web.load(URLRequest(url: url))
            for _ in 0..<160 {
                try await Task.sleep(nanoseconds: 100_000_000)
                if !web.isLoading {
                    let script = "document.getElementById('page')?.textContent === '\(page)' ? Array.from(document.images, image => image.naturalWidth).join('/') : 'pending'"
                    if let result = try? await web.evaluateJavaScript(script) as? String, result != "pending" { return result }
                }
            }
            throw Failure("Loopback page timed out: \(page)")
        }
        let initial = try await images("off", host: "localhost")
        try self.assertUI(initial == "1/1", "Two 1 px loopback images loaded without a list: \(initial)")
        // Same generator as the bundled filters. The only test host is
        // loopback; localhost is a different site in WebKit's load-type check.
        let rules = ChatModsBrowserRules(domains: ["127.0.0.1"], selectors: [], version: "fixture")
        let ruleStore: WKContentRuleListStore? = WKContentRuleListStore.default()
        guard let json = rules.encoded(), let store = ruleStore else { throw Failure("No local test rules") }
        let list: WKContentRuleList = try await withCheckedThrowingContinuation { continuation in
            store.compileContentRuleList(forIdentifier: rules.identifier, encodedContentRuleList: json) { list, _ in
                if let list { continuation.resume(returning: list) }
                else { continuation.resume(throwing: Failure("Loopback rules failed to compile")) }
            }
        }
        let content = web.configuration.userContentController
        content.add(list)
        let filtered = try await images("on", host: "localhost")
        try self.assertUI(filtered == "1/0", "Only the third-party HTTP image is blocked: \(filtered)")
        let firstParty = try await images("same", host: "127.0.0.1")
        try self.assertUI(firstParty == "1/1", "First-party image and top-level page are allowed: \(firstParty)")
        content.remove(list)
        let restored = try await images("again", host: "localhost")
        try self.assertUI(restored == "1/1", "Removing rules restores the HTTP image: \(restored)")
    }


    private func checkSettingsLinks(_ host: UIView) async throws {
        let suite = "org.exteragram.test.badge." + UUID().uuidString
        guard let defaults = UserDefaults(suiteName: suite) else { throw Failure("No badge defaults") }
        defer { defaults.removePersistentDomain(forName: suite) }
        let canvas = UIView(frame: host.bounds)
        canvas.overrideUserInterfaceStyle = .light
        canvas.backgroundColor = .systemGroupedBackground
        host.addSubview(canvas)
        defer { canvas.removeFromSuperview() }
        let heading = UILabel(frame: CGRect(x: 22, y: host.safeAreaInsets.top + 10, width: canvas.bounds.width - 44, height: 40))
        heading.font = .systemFont(ofSize: 24, weight: .bold)
        heading.text = "Настройки чатов"
        canvas.addSubview(heading)
        let scroll = UIScrollView(frame: CGRect(x: 0, y: heading.frame.maxY + 10, width: host.bounds.width, height: host.bounds.height - heading.frame.maxY - 50))
        scroll.contentInsetAdjustmentBehavior = .never
        canvas.addSubview(scroll)
        let entries = ChatModsSettingsLinks.all.filter { $0.page == .chats && $0.title != nil && $0.group == nil }
        let panel = UIView(frame: CGRect(x: 15, y: 0, width: host.bounds.width - 30, height: CGFloat(entries.count) * 62))
        panel.backgroundColor = .secondarySystemGroupedBackground
        panel.layer.cornerRadius = 20
        panel.layer.cornerCurve = .continuous
        scroll.addSubview(panel)
        scroll.contentSize = CGSize(width: scroll.bounds.width, height: panel.bounds.height)
        let tint = UIColor(red: 0.13, green: 0.61, blue: 0.95, alpha: 1)
        var buttonForTarget: UIButton?
        var tapped = false
        for (i, entry) in entries.enumerated() {
            let row = UIButton(type: .custom)
            row.frame = CGRect(x: 0, y: CGFloat(i) * 62, width: panel.bounds.width, height: 62)
            row.addAction(UIAction { _ in tapped = true }, for: .touchUpInside)
            panel.addSubview(row)
            ChatModsSettingsLinkUI.attach(entry, to: row)
            if entry.alias == "videoMessagesCamera" { buttonForTarget = row }
            let title = entry.title ?? ""
            let label = UILabel()
            label.font = .systemFont(ofSize: 16)
            label.text = title
            label.numberOfLines = 2
            let stack = UIStackView()
            stack.axis = .horizontal
            stack.alignment = .center
            stack.isUserInteractionEnabled = false
            stack.spacing = 6
            stack.frame = row.bounds.insetBy(dx: 18, dy: 3)
            row.addSubview(stack)
            stack.addArrangedSubview(label)
            if ChatModsSettingsLinks.badge(page: .chats, title: title, defaults: defaults) {
                stack.addArrangedSubview(ChatModsSettingsLinkUI.newBadge(tint: tint))
            }
            stack.addArrangedSubview(UIView())
            let line = UIView(frame: CGRect(x: 18, y: 61.5, width: row.bounds.width - 36, height: 0.5))
            line.backgroundColor = .separator
            row.addSubview(line)
        }
        try await self.capture("35-badges")
        let url = "https://t.me/exteraSettings?s=videoMessagesCamera"
        guard let link = ChatModsSettingsLinks.resolve(url), let target = link.title, let button = buttonForTarget else { throw Failure("Camera setting alias missing") }
        try self.assertUI(button.menu?.children.count == 1 && !button.showsMenuAsPrimaryAction && button.accessibilityCustomActions?.count == 1, "Settings copy menu leaves the normal tap intact")
        let revealed = ChatModsSettingsLinkUI.reveal(target, in: panel, scroll: scroll, tint: tint)
        let frame = button.convert(button.bounds, to: canvas)
        try self.assertUI(revealed && frame.minY >= scroll.frame.minY && frame.maxY < scroll.frame.maxY && !tapped, "Read-only link scrolls to the camera choice without tapping")
        let overlay = button.subviews.first { $0.accessibilityIdentifier == "exteraSettingHighlight" }
        try self.assertUI(overlay?.frame == button.bounds && overlay?.isUserInteractionEnabled == false, "Link highlight covers the row and cannot intercept taps")
        try await self.capture("36-link")
        try await Task.sleep(nanoseconds: 1_500_000_000)
        try self.assertUI(overlay?.superview == nil, "Link highlight is removed after the fade")
        button.sendActions(for: .touchUpInside)
        try self.assertUI(tapped, "Manual tap still works on a linked row")
    }


    private func checkRegistrationDates(_ host: UIView) async throws {
        typealias Registration = ChatModsRegistrationDate
        let now = Date(timeIntervalSince1970: 1_798_761_600)
        guard let exact = Registration.user(id: 1, month: "03.2019", photoChange: nil, now: now),
              let earlier = Registration.user(id: 1, month: nil, photoChange: nil, now: now),
              let later = Registration.user(id: .max, month: nil, photoChange: nil, now: now),
              let bound = Registration.user(id: .max, month: nil, photoChange: 1_577_836_800, now: now),
              let joined = Registration.chat(timestamp: 1_615_377_600, joined: true, now: now),
              let created = Registration.chat(timestamp: 1_568_203_200, joined: false, now: now),
              let estimate = Registration.user(id: 1_230_000_100, month: nil, photoChange: nil, now: now) else { throw Failure("Profile date data missing") }
        try self.assertUI(exact.source == .telegram && earlier.source == .earlier && later.source == .later && bound.source == .photograph && estimate.source == .approximate, "Bundled registration data and Telegram month priority")
        let canvas = UIView(frame: host.bounds)
        canvas.overrideUserInterfaceStyle = .dark
        canvas.backgroundColor = .systemGroupedBackground
        host.addSubview(canvas)
        defer { canvas.removeFromSuperview() }
        let heading = UILabel(frame: CGRect(x: 22, y: host.safeAreaInsets.top + 10, width: canvas.bounds.width - 44, height: 40))
        heading.font = .systemFont(ofSize: 24, weight: .bold)
        heading.text = "Даты в профиле"
        canvas.addSubview(heading)
        let samples = [exact, estimate, earlier, later, bound, joined, created]
        let card = UIView(frame: CGRect(x: 18, y: heading.frame.maxY + 10, width: canvas.bounds.width - 36, height: CGFloat(samples.count) * 70))
        card.backgroundColor = .secondarySystemGroupedBackground
        card.layer.cornerRadius = 20
        card.layer.cornerCurve = .continuous
        canvas.addSubview(card)
        for (index, sample) in samples.enumerated() {
            let item = sample.labels(russian: true, timeZone: TimeZone(secondsFromGMT: 0)!)
            let y = CGFloat(index) * 70
            let title = UILabel(frame: CGRect(x: 18, y: y + 11, width: card.bounds.width - 72, height: 23))
            title.font = .systemFont(ofSize: 17)
            title.text = item.title
            card.addSubview(title)
            let value = UILabel(frame: CGRect(x: 18, y: y + 35, width: card.bounds.width - 72, height: 21))
            value.font = .systemFont(ofSize: 15)
            value.text = item.value
            value.textColor = .secondaryLabel
            card.addSubview(value)
            let icon = UIImageView(image: UIImage(systemName: "calendar"))
            icon.frame = CGRect(x: card.bounds.width - 44, y: y + 24, width: 23, height: 23)
            icon.tintColor = .label
            card.addSubview(icon)
            if index != 0 {
                let separator = UIView(frame: CGRect(x: 18, y: y, width: card.bounds.width - 36, height: 0.5))
                separator.backgroundColor = .separator
                card.addSubview(separator)
            }
            guard title.intrinsicContentSize.width <= title.bounds.width && value.intrinsicContentSize.width <= value.bounds.width else { throw Failure("Date label clipped") }
        }
        let info = UILabel(frame: CGRect(x: 32, y: card.frame.maxY + 12, width: canvas.bounds.width - 64, height: 86))
        info.numberOfLines = 0
        info.font = .systemFont(ofSize: 15)
        info.textColor = .secondaryLabel
        info.text = estimate.labels(russian: true).detail
        canvas.addSubview(info)
        try await self.capture("37-dates")
        try self.assertUI(info.frame.maxY < canvas.bounds.height, "Registration labels fit, including the source note")
    }

    private func checkDirectConnection() async throws {
        guard let root = self.window?.rootViewController else { throw Failure("No rule presenter") }
        var rules = ChatModsProxyRules()
        for transport: ChatModsProxyTransport in [.wifi, .mobile] {
            let labels = ChatModsProxyRules.confirmation(transport, russian: true)
            let dialog = ChatModsProxyEditor.directConnection(labels: labels, cancel: "Отмена", apply: {
                rules.setDirect(true, for: transport)
            })
            dialog.overrideUserInterfaceStyle = transport == .wifi ? .light : .dark
            try self.assertUI(dialog.preferredAction?.style == .cancel && dialog.actions.count == 2 && dialog.message?.contains(transport.title(russian: true)) == true, "Direct connection prompt identifies the network and defaults to Cancel")
            await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
                root.present(dialog, animated: true) { done.resume() }
            }
            try await self.capture(transport == .wifi ? "38-wifi" : "39-mobile")
            await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
                dialog.dismiss(animated: true) { done.resume() }
            }
            try self.assertUI(rules.isEmpty, "Dismissing the network prompt does not enable a direct connection")
        }
    }

    private func checkRoundOptions(_ host: UIView) async throws {
        typealias Camera = ChatModsRoundOptions
        let suite = "org.exteragram.camera." + UUID().uuidString
        guard let defaults = UserDefaults(suiteName: suite) else { throw Failure("No camera suite") }
        defer { defaults.removePersistentDomain(forName: suite) }
        let rows = ChatModsSettingRows(page: .chats, searchActive: false, defaults: defaults)
        let canvas = UIView(frame: host.bounds)
        canvas.overrideUserInterfaceStyle = .light
        canvas.backgroundColor = .systemGroupedBackground
        host.addSubview(canvas)
        defer { canvas.removeFromSuperview() }
        let title = ChatModsRowLayout.label("Камера", 14, ChatModsRowLayout.tint, .semibold)
        title.frame = CGRect(x: 28, y: host.safeAreaInsets.top + 16, width: canvas.bounds.width - 56, height: 24)
        canvas.addSubview(title)
        let stack = ChatModsRowLayout.stack()
        stack.backgroundColor = .secondarySystemGroupedBackground
        stack.layer.cornerRadius = 20
        stack.layer.cornerCurve = .continuous
        stack.clipsToBounds = true
        stack.translatesAutoresizingMaskIntoConstraints = false
        canvas.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 8),
            stack.leadingAnchor.constraint(equalTo: canvas.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: canvas.trailingAnchor, constant: -16)
        ])
        var expanded = false
        var changed = 0
        func render(multi: Bool = true, wide: Bool = true) {
            for v in stack.arrangedSubviews { v.removeFromSuperview() }
            let options = Camera.visible(modern: true, multiCam: multi, ultraWide: wide)
            let notes = Dictionary(uniqueKeysWithValues: options.map { option in
                (option.rawValue, Camera.note(for: option, modern: true, ultraWide: wide, defaults: defaults))
            })
            let group = rows.group(Camera.group, options.map { ($0.title, $0.rawValue, $0.initial) }, open: expanded, notes: notes, expand: { expanded.toggle() }, changed: { changed += 1 })
            for (index, item) in group.enumerated() {
                if index > 0 {
                    let divider = UIView()
                    divider.backgroundColor = .separator
                    divider.heightAnchor.constraint(equalToConstant: 0.5).isActive = true
                    stack.addArrangedSubview(divider)
                }
                stack.addArrangedSubview(item)
            }
            canvas.layoutIfNeeded()
        }
        func controls(_ view: UIView) -> [UIControl] {
            if let control = view as? UIControl { return [control] }
            return view.subviews.flatMap { controls($0) }
        }
        func control(_ name: String, master: Bool = false) throws -> UIControl {
            let id = (master ? "exteraSettingGroup." : "exteraSetting.") + name
            guard let c = controls(stack).first(where: { $0.accessibilityIdentifier == id }) else { throw Failure("Camera control missing: " + name) }
            return c
        }
        func verify(_ count: String, children: Int) throws {
            let header = try control(Camera.group)
            let items = controls(stack)
            try self.assertUI(header.accessibilityLabel?.contains(count) == true && items.count == children + 2, "Camera group reports " + count)
            guard stack.frame.maxY < canvas.bounds.height - host.safeAreaInsets.bottom else { throw Failure("Camera content exceeds sample") }
            for item in items {
                let rect = item.convert(item.bounds, to: stack)
                let identifier = item.accessibilityIdentifier ?? "no id"
                let fit = item.intrinsicContentSize
                let full = stack.bounds.insetBy(dx: -1, dy: -1)
                let metric = "\(count) \(identifier) frame \(rect), intrinsic \(fit), parent \(stack.bounds)"
                if item is UISwitch || !full.contains(rect) || rect.height < 30 || rect.width < 42 {
                    self.note("Geometry " + metric)
                }
                guard full.contains(rect) else { throw Failure("Control exceeds its group. " + metric) }
                if item is UISwitch {
                    // UIKit supplies both dimensions and can vary them between iOS releases.
                    guard fit.width > 0, fit.height > 0, rect.width + 1 >= fit.width, rect.height + 1 >= fit.height else {
                        throw Failure("System switch compressed below its ideal size. " + metric)
                    }
                } else {
                    guard rect.width >= 44, rect.height >= 44 else { throw Failure("Small custom control. " + metric) }
                }
                let center = CGPoint(x: rect.midX, y: rect.midY)
                let hit = stack.hitTest(center, with: nil)
                guard hit === item || hit?.isDescendant(of: item) == true else {
                    throw Failure("The control cannot receive a center tap. " + metric)
                }
            }
        }
        render()
        try verify("3/5", children: 0)
        try control(Camera.group).sendActions(for: .touchUpInside)
        render()
        try verify("3/5", children: 5)
        try self.assertUI(expanded && changed == 0, "Opening camera options preserves preferences")
        try await self.capture("40-camera")
        try control(Camera.Option.highRate.title).sendActions(for: .touchUpInside)
        render()
        try control(Camera.Option.wide.title).sendActions(for: .touchUpInside)
        render()
        try verify("5/5", children: 5)
        let note = try control(Camera.Option.seamless.title).accessibilityLabel ?? ""
        try self.assertUI(changed == 2 && note.contains("60 кадров/с и 0,5×") && Camera.Option.seamless.enabled(in: defaults), "Both conflicting formats are explained without losing the MultiCam preference")
        try await self.capture("41-formats")
        try control(Camera.group, master: true).sendActions(for: .touchUpInside)
        canvas.overrideUserInterfaceStyle = .dark
        render()
        try verify("0/5", children: 5)
        try self.assertUI(changed == 3 && Camera.Option.allCases.allSatisfy { !$0.enabled(in: defaults) }, "Camera master clears the visible options")
        try await self.capture("42-disabled")
        defaults.set(false, forKey: "ChatMods.md.switches")
        render(multi: false, wide: false)
        guard let master = try control(Camera.group, master: true) as? UISwitch else { throw Failure("Native switch missing") }
        master.isOn = true
        master.sendActions(for: .valueChanged)
        render(multi: false, wide: false)
        try await self.capture("43-single")
        try verify("3/3", children: 3)
        try self.assertUI(changed == 4 && !Camera.Option.wide.enabled(in: defaults) && !Camera.Option.seamless.enabled(in: defaults), "Native master leaves absent lenses unchanged")
        // Repeat on a narrow phone with all lenses. Verify in both switch styles.
        let original = canvas.frame
        canvas.frame = CGRect(x: 0, y: 0, width: 320, height: original.height)
        title.frame.size.width = canvas.bounds.width - 56
        render()
        try await self.capture("44-narrow")
        try verify("3/5", children: 5)
        defaults.set(true, forKey: "ChatMods.md.switches")
        canvas.overrideUserInterfaceStyle = .light
        render()
        try await self.capture("45-compact")
        try verify("3/5", children: 5)
        canvas.frame = original
        title.frame.size.width = canvas.bounds.width - 56
        defaults.set(false, forKey: "ChatMods.md.switches")
        render(multi: false, wide: false)
        try control(Camera.group).sendActions(for: .touchUpInside)
        render(multi: false, wide: false)
        try verify("3/3", children: 0)
    }

    private func checkWebPush(_ window: UIWindow) async throws {
        typealias Token = ChatModsWebPushToken
        typealias Pairing = ChatModsWebPushPairing
        typealias Store = ChatModsWebPushStore
        struct Fixture: Decodable {
            let code: String
            let text: String
            let fingerprint: String
            let token: Token
        }
        guard let file = Bundle.main.url(forResource: "webpush-test", withExtension: "json"),
              let root = window.rootViewController else { throw Failure("Web Push fixture or presenter missing") }
        let fixture = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: file))
        let key = SymmetricKey(data: try Token.decode(String(fixture.code.dropFirst(5)), length: 32))
        let pairing = Pairing(key: key)
        try self.assertUI(pairing.code == fixture.code, "One-time Web Push key encoding matches WebCrypto")
        let expired = Pairing(key: key, now: Date(timeIntervalSince1970: 0))
        try self.assertUI((try? expired.open(fixture.text)) == nil && expired.code == nil, "Expired Web Push key is discarded")
        let tampered = "EXR1." + (fixture.text.dropFirst(5).first == "A" ? "B" : "A") + String(fixture.text.dropFirst(6))
        try self.assertUI((try? pairing.open(tampered)) == nil && (try? Pairing().open(fixture.text)) == nil, "Modified or foreign Web Push answer rejected")
        let token = try pairing.open(fixture.text)
        try self.assertUI(token == fixture.token && token.fingerprint == fixture.fingerprint, "WebCrypto envelope opens in CryptoKit with the same fingerprint")
        try self.assertUI(pairing.code == nil && (try? pairing.open(fixture.text)) == nil, "Consumed Web Push answer cannot be replayed")
        let unsafe = ["https://web.push.apple.com.evil.example/1234567890abcdef", "https://web.push.apple.com:443/1234567890abcdef",
            "https://user@web.push.apple.com/1234567890abcdef", "https://web.push.apple.com/../1234567890abcdef",
            "http://web.push.apple.com/1234567890abcdef", token.endpoint + "?key=x", token.endpoint + "#fragment"]
        try self.assertUI(unsafe.allSatisfy { (try? Token(endpoint: $0, keys: token.keys, vapid: true).json()) == nil }, "Invalid Web Push endpoints rejected")
        var invalidPoint = Data(repeating: 0, count: 65)
        invalidPoint[0] = 4
        let invalid = Token(endpoint: token.endpoint, keys: Token.Keys(p256dh: Token.encode(invalidPoint), auth: token.keys.auth), vapid: true)
        try self.assertUI((try? invalid.json()) == nil, "Invalid P-256 point rejected")
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = Store(accountPath: directory.path)
        let empty = try store.read()
        try self.assertUI(empty == nil, "Empty Web Push account is disconnected")
        let json = try token.json()
        var copied = ""
        var incoming = "unrelated clipboard"
        var registrations: [String] = []
        var privateModes: [Bool] = []
        var result: String?
        let encrypted = ChatModsWebPushRPC.secret(privatePreview: true)
        try self.assertUI(encrypted.count == 256 && encrypted != ChatModsWebPushRPC.secret(privatePreview: true) && ChatModsWebPushRPC.secret(privatePreview: false).isEmpty, "Distinct private and ordinary Telegram Web secrets")
        try self.assertUI(ChatModsWebPushRPC.failure(code: 400, description: "WEBPUSH_SECRET_INVALID") == "RPC 400 WEBPUSH_SECRET_INVALID", "Symbolic Web Push error is preserved")
        try self.assertUI(ChatModsWebPushRPC.failure(code: 500, description: token.endpoint) == "RPC 500" && ChatModsWebPushRPC.failure(code: 400, description: token.keys.auth) == "RPC 400", "Only safe Web Push status codes are displayed")
        try self.assertUI(ChatModsWebPushRPC.failure(code: 420, description: "FLOOD_WAIT_77") == "RPC 420 FLOOD_WAIT", "Web Push flood wait details are suppressed")
        func makeScreen() -> ChatModsWebPushController {
            return ChatModsWebPushController(accountPath: directory.path, copyCode: { code, _ in
                copied = code
            }, readResponse: { incoming }) { value, connect, privatePreview, done in
                registrations.append(value)
                privateModes.append(privatePreview)
                done(connect ? result : "REJECTED")
            }
        }
        let screen = makeScreen()
        let nav = UINavigationController(rootViewController: screen)
        nav.overrideUserInterfaceStyle = .light
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            root.present(nav, animated: true) { done.resume() }
        }
        try await self.capture("46-webpush")
        let first = IndexPath(row: 0, section: 1)
        let second = IndexPath(row: 1, section: 1)
        let table = screen.tableView!
        try self.assertUI(table.numberOfSections == 3 && table.numberOfRows(inSection: 1) == 1, "No Web Push import before generating a code")
        screen.tableView(table, didSelectRowAt: first)
        nav.overrideUserInterfaceStyle = .dark
        try await self.capture("47-code")
        try self.assertUI(copied.hasPrefix("EXW1.") && copied.count == 48 && table.numberOfRows(inSection: 1) == 2, "Web Push reveal and local code length")
        try self.assertUI(table.rectForRow(at: second).height >= 44 && table.rectForRow(at: first).height >= 44, "Web Push actions have usable tap targets")
        screen.tableView(table, didSelectRowAt: second)
        try self.assertUI(registrations.isEmpty && screen.presentedViewController == nil, "No RPC or prompt on unrelated clipboard")
        let currentKey = SymmetricKey(data: try Token.decode(String(copied.dropFirst(5)), length: 32))
        let box = try AES.GCM.seal(Data(json.utf8), using: currentKey, authenticating: Data("exteraGram Web Push v1".utf8))
        guard let combined = box.combined else { throw Failure("Missing combined Web Push box") }
        incoming = "EXR1." + Token.encode(combined)
        screen.tableView(table, didSelectRowAt: second)
        try await self.capture("48-verify")
        guard let confirm = screen.presentedViewController as? UIAlertController else { throw Failure("Web Push confirmation missing") }
        try self.assertUI(registrations.isEmpty && confirm.title?.contains(token.fingerprint) == true && confirm.actions.count == 2, "Pairing requires explicit fingerprint confirmation")
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            confirm.dismiss(animated: true) { done.resume() }
        }
        // The build 44 record had no mode, failure, attempt, or operation fields.
        let legacy = Data(("{\"token\":" + json + "}").utf8)
        let oldRecord = try JSONDecoder().decode(Store.Record.self, from: legacy)
        try self.assertUI(oldRecord.usePrivatePreview && oldRecord.lastFailure == nil && oldRecord.accepted == nil, "Existing unconfirmed build 44 subscription opens without re-pairing")
        try store.save(oldRecord)
        let pending = try store.read()
        let other = try Store(accountPath: directory.appendingPathComponent("another").path).read()
        try self.assertUI(pending?.token == token && pending?.accepted == nil && other == nil, "Pending revocation handle is scoped to one account")
        let linked = makeScreen()
        nav.overrideUserInterfaceStyle = .light
        nav.setViewControllers([linked], animated: false)
        linked.loadViewIfNeeded()
        let retry = IndexPath(row: 1, section: 1)
        result = "RPC 400 INPUT_REQUEST_INVALID"
        linked.tableView(linked.tableView, didSelectRowAt: retry)
        try await self.capture("49-rejected")
        let rejected = try store.read()
        try self.assertUI(rejected?.lastFailure == result && rejected?.accepted == nil && rejected?.usePrivatePreview == true, "Unconfirmed subscription retains safe RPC error across launches")
        linked.tableView(linked.tableView, didSelectRowAt: IndexPath(row: 0, section: 1))
        try await self.capture("50-standard")
        guard let consent = linked.presentedViewController as? UIAlertController else { throw Failure("Web Push privacy confirmation missing") }
        try self.assertUI(consent.actions.count == 2 && consent.message?.contains("текст сообщений") == true && privateModes == [true], "Ordinary Telegram Web mode requires consent before sending")
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            consent.dismiss(animated: true) { done.resume() }
        }
        result = nil
        linked.send(token, connect: true, privatePreview: false)
        try await self.capture("51-linked")
        let confirmed = try store.read()
        try self.assertUI(registrations == [json, json] && privateModes == [true, false] && confirmed?.accepted != nil && confirmed?.usePrivatePreview == false && confirmed?.lastFailure == nil, "Simulated registration uses the original JSON and persists acceptance")
        let status = linked.tableView.cellForRow(at: IndexPath(row: 0, section: 0))?.contentConfiguration as? UIListContentConfiguration
        try self.assertUI(status?.text == "Telegram принял подписку" && status?.secondaryText?.contains(token.fingerprint) == true, "Acceptance status does not claim delivery")
        linked.tableView(linked.tableView, didSelectRowAt: IndexPath(row: 1, section: 2))
        try await self.capture("52-revoke")
        guard let revoke = linked.presentedViewController as? UIAlertController else { throw Failure("Web Push removal confirmation missing") }
        try self.assertUI(revoke.actions.contains(where: { $0.style == .destructive }) && registrations.count == 2, "Web Push disconnect asks before RPC")
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            revoke.dismiss(animated: true) { done.resume() }
        }
        var channelCalls: [(ChatModsSimplePushChannel, Bool)] = []
        var receiverCalls: [Bool] = []
        var receiverError: String? = "NTFY_HTTP_503"
        var relayResult: String? = "TIMEOUT"
        let relayStore = ChatModsSimplePushStore(accountPath: directory.path)
        func makeRelay() -> ChatModsSimplePushController {
            return ChatModsSimplePushController(accountPath: directory.path, copyValue: { text, _ in copied = text }, readValue: { incoming }, relay: { _, _, connect, done in
                receiverCalls.append(connect)
                done(receiverError)
            }, simple: { channel, enabled, done in
                channelCalls.append((channel, enabled))
                done(relayResult)
            }, direct: { _, _, _, done in done("REJECTED") })
        }
        let relay = makeRelay()
        nav.setViewControllers([relay], animated: false)
        relay.loadViewIfNeeded()
        try await self.capture("53-simple")
        relay.tableView(relay.tableView, didSelectRowAt: IndexPath(row: 0, section: 0))
        try await self.capture("54-consent")
        guard let dialog = relay.presentedViewController as? UIAlertController else { throw Failure("Simple Push consent not presented") }
        let beforeConsent = try relayStore.read()
        try self.assertUI(dialog.message?.contains("ntfy.sh") == true && beforeConsent == nil && channelCalls.isEmpty, "No relay activation before consent")
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            dialog.dismiss(animated: true) { done.resume() }
        }
        relay.createChannel()
        try await self.capture("55-channel")
        guard let draft = try relayStore.read() else { throw Failure("No Simple Push draft") }
        try self.assertUI(copied.hasPrefix("EXS2." + draft.fingerprint + ".") && copied.count == 57 && !copied.contains(draft.channel.topic) && channelCalls.isEmpty && receiverCalls.isEmpty, "Simple Push draft copies a one-time pairing code without its topic")
        let relayKey = SymmetricKey(data: try Token.decode(String(copied.suffix(43)), length: 32))
        let relayAAD = Data(("exteraGram Simple Push v2\n" + draft.fingerprint).utf8)
        let relayBox = try AES.GCM.seal(Data(json.utf8), using: relayKey, authenticating: relayAAD)
        guard let relayEnvelope = relayBox.combined else { throw Failure("No Simple Push envelope") }
        incoming = "EXN2." + Token.encode(relayEnvelope)
        relay.tableView(relay.tableView, didSelectRowAt: IndexPath(row: 0, section: 1))
        try await self.capture("57-confirm")
        guard let verification = relay.presentedViewController as? UIAlertController else { throw Failure("Receiver confirmation missing") }
        try self.assertUI(verification.title?.contains(token.fingerprint) == true && receiverCalls.isEmpty && channelCalls.isEmpty, "Encrypted receiver requires local confirmation before either request")
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            verification.dismiss(animated: true) { done.resume() }
        }
        let request = try ChatModsSimplePushRelay.request(channel: draft.channel, receiver: token, connect: true)
        let payload = try JSONSerialization.jsonObject(with: request.httpBody ?? Data()) as? [String: Any]
        try self.assertUI(request.httpMethod == "POST" && request.url?.absoluteString == "https://ntfy.sh/v1/webpush" && payload?["topics"] as? [String] == [draft.channel.topic] && payload?["endpoint"] as? String == token.endpoint && payload?.count == 4, "Relay binds a single topic with the validated Apple subscription")
        let revokeRequest = try ChatModsSimplePushRelay.request(channel: draft.channel, receiver: token, connect: false)
        let revokePayload = try JSONSerialization.jsonObject(with: revokeRequest.httpBody ?? Data()) as? [String: Any]
        try self.assertUI(revokeRequest.httpMethod == "DELETE" && revokePayload?["auth"] as? String == token.keys.auth && revokePayload?.count == 2, "Unsubscribe uses only endpoint and auth")
        try self.assertUI(ChatModsSimplePushRelay.failure(status: 200, data: Data("{\"success\":true}".utf8)) == nil && ChatModsSimplePushRelay.failure(status: 403, data: nil) == "NTFY_HTTP_403" && ChatModsSimplePushRelay.failure(status: 200, data: Data()) != nil, "Only genuine ntfy success is trusted")
        relay.attach(token)
        let noReceiver = try relayStore.read()
        try self.assertUI(channelCalls.isEmpty && receiverCalls == [true] && noReceiver?.relayError == receiverError && noReceiver?.synced == nil, "No Telegram registration while receiver setup fails")
        receiverError = nil
        relay.syncReceiver(connect: true)
        let timedOut = try relayStore.read()
        try self.assertUI(timedOut?.channel == draft.channel && timedOut?.failure == "TIMEOUT" && timedOut?.accepted == nil, "Timeout keeps the original revocation handle")
        let restored = makeRelay()
        nav.setViewControllers([restored], animated: false)
        restored.loadViewIfNeeded()
        relayResult = nil
        restored.send(connect: true)
        try await self.capture("56-connected")
        let registered = try relayStore.read()
        try self.assertUI(registered?.accepted != nil && registered?.failure == nil && registered?.needsRefresh(at: Date()) == false && registered?.needsRefresh(at: Date().addingTimeInterval(15 * 86400)) == true, "Simple Push confirmed on retry and renewal is throttled")
        relayResult = "REJECTED"
        restored.send(connect: false)
        let rejectedRemoval = try relayStore.read()
        try self.assertUI(rejectedRemoval?.disconnecting == true && rejectedRemoval?.accepted != nil, "Rejected removal can be retried")
        relayResult = nil
        restored.send(connect: false)
        let afterRemoval = try relayStore.read()
        let original = try store.read()
        try self.assertUI(afterRemoval == nil && original == confirmed && receiverCalls == [true, true, false] && channelCalls.allSatisfy({ $0.0 == draft.channel }) && channelCalls.map({ $0.1 }) == [true, true, false, false], "Simple Push revocation removes the receiver and leaves the direct subscription intact")
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            nav.dismiss(animated: true) { done.resume() }
        }
        try store.remove()
        let removed = try store.read()
        try self.assertUI(removed == nil, "Web Push local revocation handle removed")
    }

    private func drawerTable(_ view: UIView) -> UITableView? {
        if let table = view as? UITableView { return table }
        for child in view.subviews {
            if let table = self.drawerTable(child) { return table }
        }
        return nil
    }
}
