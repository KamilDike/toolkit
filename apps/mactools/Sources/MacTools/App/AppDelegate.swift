import AppKit
import ApplicationServices

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let configurationURL: URL
    private var statusItem: NSStatusItem?
    private var shortcutMonitor: ShortcutMonitor?
    private var shortcutAvailability: ShortcutAvailability?
    private var permissionTimer: Timer?
    private let login = LaunchAtLogin(
        directory: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents"),
        app: Bundle.main.bundleURL
    )
    private let loginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLogin), keyEquivalent: "")
    private let windowSwitchingPreference = "windowSwitchingEnabled"
    private let windowSwitchingItem = NSMenuItem(title: "Option–Tab Window Switching", action: #selector(toggleWindowSwitching), keyEquivalent: "")
    private let shortcutStatus = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private var stayAwakeMenu: StayAwakeMenuController?
    private lazy var audioResetMenu = AudioResetMenuController()
    private lazy var localPorts = LocalPortsWindowController()
    @MainActor private lazy var aiUsage = AIUsageWindowController()
    private lazy var displays = DisplaysWindowController()
    private lazy var favoriteScripts = FavoriteScriptsMenuController()

    init(configurationURL: URL) {
        self.configurationURL = configurationURL
        super.init()
    }

    @MainActor func applicationDidFinishLaunching(_ notification: Notification) {
        let configuration = Result { try MacToolsConfiguration.load(from: configurationURL) }
        let features = (try? configuration.get().enabledFeatures) ?? []
        installStatusItem(features: features, configuration: configuration)
        if features.contains(.windowSwitcher) {
            let enabled = UserDefaults.standard.object(forKey: windowSwitchingPreference) as? Bool ?? true
            setWindowSwitchingEnabled(enabled)
        }
    }

    @objc private func toggleWindowSwitching() {
        let enabled = windowSwitchingItem.state != .on
        UserDefaults.standard.set(enabled, forKey: windowSwitchingPreference)
        setWindowSwitchingEnabled(enabled)
    }

    private func setWindowSwitchingEnabled(_ enabled: Bool) {
        windowSwitchingItem.state = enabled ? .on : .off
        if enabled {
            startWindowSwitcher()
        } else {
            permissionTimer?.invalidate()
            permissionTimer = nil
            shortcutMonitor?.stop()
            shortcutAvailability = nil
            shortcutMonitor = nil
            shortcutStatus.isHidden = true
            statusItem?.button?.toolTip = "MacTools"
        }
    }

    private func startWindowSwitcher() {
        requestAccessibilityIfNeeded()

        let monitor = ShortcutMonitor(switcher: SwitcherCoordinator())
        shortcutMonitor = monitor
        shortcutAvailability = ShortcutAvailability(
            isTrusted: { AXIsProcessTrusted() },
            start: { monitor.start() },
            stop: { monitor.stop() }
        )
        refreshShortcutStatus()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            self?.refreshShortcutStatus()
        }
        permissionTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    @MainActor private func installStatusItem(
        features: Set<MacToolsConfiguration.Feature>,
        configuration: Result<MacToolsConfiguration, Error>
    ) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let markURL = Bundle.main.url(forResource: "MenuBarIcon", withExtension: "pdf")
            ?? Bundle.module.url(forResource: "MenuBarIcon", withExtension: "pdf")
        let image = markURL.flatMap { NSImage(contentsOf: $0) }
        image?.isTemplate = true
        item.button?.image = image
        item.button?.setAccessibilityLabel("MacTools")
        item.button?.toolTip = "MacTools"

        let menu = NSMenu()
        menu.delegate = self
        if case .failure(let error) = configuration {
            let note = NSMenuItem(title: "Couldn’t load configuration. Edit it and reopen MacTools.", action: nil, keyEquivalent: "")
            note.toolTip = error.localizedDescription
            menu.addItem(note)
        }
        if !features.isDisjoint(with: [.localPorts, .aiUsage, .favoriteScripts, .displays]) {
            addSeparatorIfNeeded(to: menu)
            if features.contains(.displays) { displays.install(in: menu) }
            if features.contains(.localPorts) { localPorts.install(in: menu) }
            if features.contains(.aiUsage) { aiUsage.install(in: menu) }
            if features.contains(.favoriteScripts) { favoriteScripts.install(in: menu) }
        }

        if !features.isDisjoint(with: [.windowSwitcher, .stayAwake, .audioReset]) {
            addSeparatorIfNeeded(to: menu)
            let utilities = NSMenu(title: "Utilities")
            utilities.delegate = self
            if features.contains(.windowSwitcher) {
                windowSwitchingItem.target = self
                utilities.addItem(windowSwitchingItem)
                utilities.addItem(shortcutStatus)
            }
            if features.contains(.stayAwake) {
                addSeparatorIfNeeded(to: utilities)
                let controller = StayAwakeMenuController()
                controller.install(in: utilities)
                stayAwakeMenu = controller
            }
            if features.contains(.audioReset) {
                addSeparatorIfNeeded(to: utilities)
                audioResetMenu.install(in: utilities)
            }
            let item = NSMenuItem(title: utilities.title, action: nil, keyEquivalent: "")
            item.submenu = utilities
            menu.addItem(item)
        }

        addSeparatorIfNeeded(to: menu)
        if features.contains(.windowSwitcher) {
            menu.addItem(withTitle: "Accessibility Settings…", action: #selector(openAccessibilitySettings), keyEquivalent: "")
        }
        loginItem.target = self
        menu.addItem(loginItem)
        menu.addItem(withTitle: "Open Configuration…", action: #selector(openConfiguration), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit MacTools", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        item.menu = menu
        statusItem = item
    }

    func menuWillOpen(_ menu: NSMenu) {
        if menu === statusItem?.menu {
            refreshLoginItem()
        } else {
            stayAwakeMenu?.refresh()
        }
    }

    private func refreshLoginItem() {
        do {
            loginItem.state = try login.isEnabled() ? .on : .off
        } catch {
            loginItem.state = .mixed
        }
    }

    @objc private func toggleLogin() {
        defer { refreshLoginItem() }
        do {
            try login.setEnabled(loginItem.state != .on)
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = "Couldn’t Change Launch at Login"
            alert.informativeText = "Open MacTools.app and check local.MacTools.login.plist in ~/Library/LaunchAgents.\n\n\(error.localizedDescription)"
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }

    private func addSeparatorIfNeeded(to menu: NSMenu) {
        if !menu.items.isEmpty { menu.addItem(.separator()) }
    }

    private func requestAccessibilityIfNeeded() {
        guard !AXIsProcessTrusted() else { return }
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
    }

    private func refreshShortcutStatus() {
        guard let shortcutAvailability else { return }
        let status = shortcutAvailability.refresh()
        shortcutStatus.isHidden = status == .ready
        switch status {
        case .ready:
            shortcutStatus.title = "Shortcut ready"
        case .needsAccessibility:
            shortcutStatus.title = "Enable Accessibility in System Settings"
        case .unavailable:
            shortcutStatus.title = "Shortcut unavailable. Retrying…"
        }
        statusItem?.button?.toolTip = "MacTools: \(shortcutStatus.title)"
    }

    @objc private func openAccessibilitySettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        NSWorkspace.shared.open(url)
    }

    @objc private func openConfiguration() {
        do {
            try MacToolsConfiguration.createIfMissing(at: configurationURL)
            if NSWorkspace.shared.open(configurationURL) { return }
            NSWorkspace.shared.activateFileViewerSelecting([configurationURL])
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = "Could Not Open MacTools Configuration"
            alert.informativeText = "Check that you can write to \(configurationURL.deletingLastPathComponent().path) and try again.\n\n\(error.localizedDescription)"
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }
}
