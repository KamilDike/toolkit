import AppKit

final class StayAwakeMenuController: NSObject, NSMenuDelegate {
    private let controller: StayAwakeController
    private let workspace: NSWorkspace
    private weak var toggleItem: NSMenuItem?
    private weak var statusItem: NSMenuItem?

    init(
        controller: StayAwakeController = StayAwakeController(),
        workspace: NSWorkspace = .shared
    ) {
        self.controller = controller
        self.workspace = workspace
        super.init()

        workspace.notificationCenter.addObserver(
            self,
            selector: #selector(systemWillSleep),
            name: NSWorkspace.willSleepNotification,
            object: nil
        )
        workspace.notificationCenter.addObserver(
            self,
            selector: #selector(systemDidWake),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )
    }

    deinit {
        workspace.notificationCenter.removeObserver(self)
    }

    func install(in menu: NSMenu) {
        menu.delegate = self

        let toggle = NSMenuItem(
            title: "Keep Mac Awake While Open",
            action: #selector(toggle),
            keyEquivalent: ""
        )
        toggle.target = self
        menu.addItem(toggle)
        toggleItem = toggle

        let status = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)
        statusItem = status
        updateMenu()
    }

    func menuWillOpen(_ menu: NSMenu) {
        controller.refreshState()
        updateMenu()
    }

    @objc private func toggle() {
        do {
            try controller.setEnabled(!controller.isEnabled)
            controller.refreshState()
            updateMenu()
        } catch {
            updateMenu()
            showError(error)
        }
    }

    @objc private func systemWillSleep() {
        disableForSleep()
    }

    @objc private func systemDidWake() {
        disableForSleep()
    }

    private func disableForSleep() {
        try? controller.setEnabled(false)
        controller.refreshState()
        updateMenu()
    }

    private func updateMenu() {
        toggleItem?.state = controller.isEnabled ? .on : .off
        statusItem?.title = controller.isEnabled
            ? "On. Verified by macOS. Keep the lid open and vents clear."
            : "Off. Closing the lid always sleeps."
    }

    private func showError(_ error: Error) {
        let alert = NSAlert(error: error)
        alert.messageText = "Could Not Keep Mac Awake"
        alert.informativeText = error.localizedDescription + " Turn the option off and try again."
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
        NSApp.setActivationPolicy(.accessory)
    }
}
