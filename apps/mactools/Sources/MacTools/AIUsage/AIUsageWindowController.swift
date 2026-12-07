import SwiftUI

@MainActor
final class AIUsageWindowController: NSObject {
    private let monitor = AIUsageMonitor()
    private var window: NSWindow?

    func install(in menu: NSMenu) {
        let item = NSMenuItem(title: "AI Usage…", action: #selector(show), keyEquivalent: "")
        item.target = self
        menu.addItem(item)
        monitor.start()
    }

    @objc private func show() {
        if window == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 440, height: 450),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered,
                defer: false
            )
            window.title = "AI Usage"
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: AIUsageView(monitor: monitor))
            window.center()
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
