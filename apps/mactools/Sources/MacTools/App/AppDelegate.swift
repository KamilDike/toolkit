import AppKit
import ApplicationServices

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem?
    private var shortcutMonitor: ShortcutMonitor?
    private var shortcutAvailability: ShortcutAvailability?
    private var permissionTimer: Timer?
    private let shortcutStatus = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let switcher = SwitcherCoordinator()
    private let stayAwakeMenu = StayAwakeMenuController()
    private let audioResetMenu = AudioResetMenuController()
    private let localPorts = LocalPortsWindowController()
    @MainActor private lazy var aiUsage = AIUsageWindowController()
    private let favoriteScripts = FavoriteScriptsMenuController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        installStatusItem()
        requestAccessibilityIfNeeded()

        let monitor = ShortcutMonitor(switcher: switcher)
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

    @MainActor private func installStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(
            systemSymbolName: "rectangle.2.swap",
            accessibilityDescription: "MacTools"
        )

        let menu = NSMenu()
        menu.delegate = self
        let windowShortcut = NSMenuItem(title: "Windows", action: nil, keyEquivalent: "")
        windowShortcut.attributedTitle = shortcutLabel(title: "Windows", shortcut: "⌥ Tab")
        windowShortcut.isEnabled = false
        menu.addItem(windowShortcut)
        menu.addItem(shortcutStatus)

        menu.addItem(.separator())
        stayAwakeMenu.install(in: menu)
        menu.addItem(.separator())
        audioResetMenu.install(in: menu)

        menu.addItem(.separator())
        localPorts.install(in: menu)
        aiUsage.install(in: menu)
        favoriteScripts.install(in: menu)

        menu.addItem(.separator())
        menu.addItem(withTitle: "Accessibility Settings…", action: #selector(openAccessibilitySettings), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit MacTools", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        item.menu = menu
        statusItem = item
    }

    func menuWillOpen(_ menu: NSMenu) {
        stayAwakeMenu.refresh()
    }

    private func shortcutLabel(title: String, shortcut: String) -> NSAttributedString {
        let value = NSMutableAttributedString(string: title)
        value.append(NSAttributedString(
            string: "\t\(shortcut)",
            attributes: [.foregroundColor: NSColor.secondaryLabelColor]
        ))
        return value
    }

    private func requestAccessibilityIfNeeded() {
        guard !AXIsProcessTrusted() else { return }
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
    }

    private func refreshShortcutStatus() {
        switch shortcutAvailability?.refresh() {
        case .ready:
            shortcutStatus.title = "Shortcut ready"
        case .needsAccessibility:
            shortcutStatus.title = "Enable Accessibility in System Settings"
        default:
            shortcutStatus.title = "Shortcut unavailable. Retrying…"
        }
        statusItem?.button?.toolTip = "MacTools: \(shortcutStatus.title)"
    }

    @objc private func openAccessibilitySettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        NSWorkspace.shared.open(url)
    }
}
