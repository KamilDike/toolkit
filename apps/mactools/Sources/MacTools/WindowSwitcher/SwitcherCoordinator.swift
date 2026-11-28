import AppKit
import ApplicationServices

struct SwitcherItem {
    let title: String
    let icon: NSImage
    let activate: () -> Result<Void, WindowActivationError>
}

final class SwitcherCoordinator: WindowSwitching {
    private let panel = SwitcherPanel()
    private let workspace = NSWorkspace.shared
    private let activator = WindowActivator()
    private var items: [SwitcherItem] = []
    private var selection = Selection(count: 0)

    func advance(backwards: Bool) {
        if items.isEmpty {
            let session = windowItems()
            items = session.items
            selection = Selection(count: items.count, index: session.focusedIndex)
        }

        guard !items.isEmpty else {
            cancel()
            return
        }

        selection.move(backwards: backwards)
        panel.show(items: items, selectedIndex: selection.index)
    }

    func commit() {
        guard items.indices.contains(selection.index) else {
            cancel()
            return
        }
        let action = items[selection.index].activate
        items = []
        selection = Selection(count: 0)
        switch action() {
        case .success:
            panel.hide()
        case let .failure(error):
            panel.showFailure(error.localizedDescription)
        }
    }

    func cancel() {
        reset()
    }

    private func reset() {
        panel.hide()
        items = []
        selection = Selection(count: 0)
    }

    private func windowItems() -> (items: [SwitcherItem], focusedIndex: Int) {
        guard let app = workspace.frontmostApplication else { return ([], 0) }
        let applicationElement = AXUIElementCreateApplication(app.processIdentifier)
        guard let windows: [AXUIElement] = attribute(kAXWindowsAttribute, from: applicationElement) else {
            return ([], 0)
        }
        let focusedWindow: AXUIElement? = attribute(kAXFocusedWindowAttribute, from: applicationElement)
        let icon = app.icon ?? NSImage()

        let targets = windows.compactMap { window -> (AXUIElement, SwitcherItem)? in
            let minimized: Bool = attribute(kAXMinimizedAttribute, from: window) ?? false
            let title: String = attribute(kAXTitleAttribute, from: window) ?? "Untitled"
            let subrole: String = attribute(kAXSubroleAttribute, from: window) ?? ""
            guard subrole != kAXUnknownSubrole as String else { return nil }

            let item = SwitcherItem(
                title: title.isEmpty ? "Untitled" : title,
                icon: icon,
                activate: { [activator] in
                    activator.activate(
                        window: window,
                        applicationElement: applicationElement,
                        application: app,
                        isMinimized: minimized
                    )
                }
            )
            return (window, item)
        }

        let focusedIndex = focusedWindow.flatMap { focused in
            targets.firstIndex { CFEqual($0.0, focused) }
        } ?? 0
        return (targets.map(\.1), focusedIndex)
    }

    private func attribute<T>(_ name: String, from element: AXUIElement) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value as? T
    }
}
