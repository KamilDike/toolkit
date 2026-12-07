import AppKit

final class StayAwakeMenuController: NSObject, NSMenuItemValidation {
    private let setting: ClosedLidSleepSetting
    private weak var toggleItem: NSMenuItem?
    private weak var statusItem: NSMenuItem?
    private var isEnabled: Bool?
    private var isChanging = false

    init(setting: ClosedLidSleepSetting = ClosedLidSleepSetting()) {
        self.setting = setting
    }

    func install(in menu: NSMenu) {
        let toggle = NSMenuItem(
            title: "Keep Mac Awake",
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
        refresh()
    }

    func refresh() {
        guard !isChanging else { return }
        isEnabled = try? setting.read()
        switch isEnabled {
        case true?:
            toggleItem?.state = .on
            statusItem?.title = "On with lid open or closed. Stays on after quitting."
        case false?:
            toggleItem?.state = .off
            statusItem?.title = "Works with lid open or closed. Requires admin access."
        case nil:
            toggleItem?.state = .mixed
            statusItem?.title = "Sleep status unavailable. Reopen this menu to retry."
        }
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        isEnabled != nil && !isChanging
    }

    @objc private func toggle() {
        guard let isEnabled, !isChanging else { return }
        isChanging = true
        toggleItem?.isEnabled = false
        statusItem?.title = "Waiting for macOS…"

        DispatchQueue.global(qos: .userInitiated).async { [self] in
            let result = Result { try setting.setEnabled(!isEnabled) }
            DispatchQueue.main.async { [self] in
                isChanging = false
                refresh()
                if case .failure(let error) = result {
                    showError(error)
                }
            }
        }
    }

    private func showError(_ error: Error) {
        let alert = NSAlert(error: error)
        alert.messageText = "Could Not Change System Sleep"
        alert.informativeText = "Reopen the MacTools menu to check the current setting and try again.\n\n"
            + error.localizedDescription
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
        NSApp.setActivationPolicy(.accessory)
    }
}
