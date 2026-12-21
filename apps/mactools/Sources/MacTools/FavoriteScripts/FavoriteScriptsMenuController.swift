import AppKit

final class FavoriteScriptsMenuController: NSObject, NSMenuDelegate {
    private var starting = Set<URL>()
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
        let favorites: [FavoriteScript]
        do {
            favorites = try store.scripts()
        } catch {
            let item = NSMenuItem(title: "Couldn’t load favorites. Reopen this menu.", action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
            return
        }
        let names = Dictionary(grouping: favorites, by: \.name)
        let removeMenu = NSMenu(title: "Remove Favorite")

        for script in favorites {
            let name = script.name
            let title = names[name, default: []].count > 1
                ? (script.path as NSString).abbreviatingWithTildeInPath
                : name
            let running = script.toggle && ToggleScript(script: script.url).isRunning
            if running { starting.remove(script.url) }
            let action = running ? #selector(stop(_:)) : #selector(run(_:))
            let label = running ? "Stop " + title : script.toggle ? "Start " + title : title
            let item = scriptItem(label, action: action, script: script)
            item.state = running ? .on : .off
            if !running && starting.contains(script.url) {
                item.title = "Starting " + title + "…"
                item.action = nil
            }
            menu.addItem(item)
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

    private func scriptItem(_ title: String, action: Selector, script: FavoriteScript) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.representedObject = script
        item.image = script.icon.flatMap(FavoriteScript.image(for:)) ?? FavoriteScript.image(for: "terminal")
        item.toolTip = [script.description, script.path].compactMap { $0 }.joined(separator: "\n")
        return item
    }

    @objc private func add() {
        let panel = NSOpenPanel()
        panel.title = "Add Favorite Script"
        panel.prompt = "Continue"
        panel.canChooseDirectories = false
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let script = panel.url?.standardizedFileURL else { return }
        do {
            let existing = try store.scripts().first { $0.path == script.path }
            editDetails(for: script, existing: existing)
        } catch {
            showError("Could Not Load Favorites", message: error.localizedDescription)
        }
    }

    private func editDetails(for script: URL, existing: FavoriteScript?) {
        let icon = NSTextField(string: existing?.icon ?? "")
        icon.placeholderString = "SF Symbol name, e.g. terminal"
        icon.setAccessibilityLabel("Icon")
        icon.widthAnchor.constraint(greaterThanOrEqualToConstant: 240).isActive = true
        let description = NSTextField(string: existing?.description ?? "")
        description.setAccessibilityLabel("Description")
        let toggle = NSButton(checkboxWithTitle: "Show Start and Stop in the menu", target: nil, action: nil)
        toggle.state = existing?.toggle == true ? .on : .off
        let fields = NSGridView(views: [
            [NSTextField(labelWithString: "Icon"), icon],
            [NSTextField(labelWithString: "Description"), description],
            [NSGridCell.emptyContentView, toggle],
        ])
        fields.column(at: 0).xPlacement = .trailing
        fields.column(at: 1).xPlacement = .fill
        fields.rowSpacing = 8
        fields.setFrameSize(fields.fittingSize)

        let alert = NSAlert()
        alert.messageText = existing == nil ? "Add Favorite Script" : "Edit Favorite Script"
        alert.informativeText = script.lastPathComponent
        alert.accessoryView = fields
        alert.addButton(withTitle: existing == nil ? "Add Script" : "Save")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = icon

        while alert.runModal() == .alertFirstButtonReturn {
            do {
                try store.add(
                    script,
                    icon: icon.stringValue == (existing?.icon ?? "") ? nil : icon.stringValue,
                    description: description.stringValue == (existing?.description ?? "") ? nil : description.stringValue,
                    toggle: toggle.state == .on
                )
                return
            } catch {
                showError("Could Not Save Favorite", message: error.localizedDescription)
            }
        }
    }

    @objc private func remove(_ item: NSMenuItem) {
        guard let script = item.representedObject as? FavoriteScript else { return }
        do {
            try store.remove(script.url)
        } catch {
            showError("Could Not Remove Favorite", message: error.localizedDescription)
        }
    }

    @objc private func stop(_ item: NSMenuItem) {
        guard let script = item.representedObject as? FavoriteScript else { return }
        do {
            try ToggleScript(script: script.url).stop()
        } catch {
            showError("Could Not Stop " + script.name, message: "Press Control-C in Terminal. " + error.localizedDescription)
        }
    }

    @objc private func run(_ item: NSMenuItem) {
        guard let script = item.representedObject as? FavoriteScript else { return }
        if script.toggle && !starting.insert(script.url).inserted { return }
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try TerminalScriptRunner.run(script.url, toggle: script.toggle)
                if script.toggle {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        self.starting.remove(script.url)
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    self.starting.remove(script.url)
                    self.showError("Could Not Run \(script.name)", message: error.localizedDescription)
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
