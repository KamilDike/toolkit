import AppKit

final class FavoriteScriptsMenuController: NSObject, NSMenuDelegate {
    private let store = FavoriteScriptsStore()
    private let favoritesMenu = NSMenu(title: "Favorite Scripts")

    override init() {
        super.init()
        favoritesMenu.delegate = self
    }

    func install(in menu: NSMenu) {
        let item = NSMenuItem(title: "Favorite Scripts", action: nil, keyEquivalent: "")
        item.submenu = favoritesMenu
        menu.addItem(item)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let favorites: [URL]
        do {
            favorites = try store.scripts()
        } catch {
            let item = NSMenuItem(title: "Couldn’t load favorites. Reopen this menu.", action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
            return
        }
        let names = Dictionary(grouping: favorites, by: \.lastPathComponent)
        let removeMenu = NSMenu(title: "Remove Favorite")

        for script in favorites {
            let name = script.lastPathComponent
            let title = names[name, default: []].count > 1
                ? (script.path as NSString).abbreviatingWithTildeInPath
                : name
            menu.addItem(scriptItem(title, action: #selector(run(_:)), script: script))
            removeMenu.addItem(scriptItem(title, action: #selector(remove(_:)), script: script))
        }

        if !favorites.isEmpty { menu.addItem(.separator()) }
        let addItem = NSMenuItem(title: "Add Script…", action: #selector(add), keyEquivalent: "")
        addItem.target = self
        menu.addItem(addItem)
        if !favorites.isEmpty {
            let removeItem = NSMenuItem(title: "Remove Favorite", action: nil, keyEquivalent: "")
            removeItem.submenu = removeMenu
            menu.addItem(removeItem)
        }
    }

    private func scriptItem(_ title: String, action: Selector, script: URL) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.representedObject = script
        item.toolTip = script.path
        return item
    }

    @objc private func add() {
        let panel = NSOpenPanel()
        panel.title = "Add Favorite Script"
        panel.prompt = "Add Script"
        panel.canChooseDirectories = false
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let script = panel.url else { return }
        do {
            try store.add(script)
        } catch {
            showError("Could Not Add Script", message: error.localizedDescription)
        }
    }

    @objc private func remove(_ item: NSMenuItem) {
        guard let script = item.representedObject as? URL else { return }
        do {
            try store.remove(script)
        } catch {
            showError("Could Not Remove Favorite", message: error.localizedDescription)
        }
    }

    @objc private func run(_ item: NSMenuItem) {
        guard let script = item.representedObject as? URL else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try TerminalScriptRunner.run(script)
            } catch {
                DispatchQueue.main.async {
                    self.showError("Could Not Run \(script.lastPathComponent)", message: error.localizedDescription)
                }
            }
        }
    }

    private func showError(_ title: String, message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
