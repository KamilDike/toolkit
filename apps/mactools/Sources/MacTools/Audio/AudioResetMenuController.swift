import AppKit

final class AudioResetMenuController: NSObject, NSMenuItemValidation {
    private weak var resetItem: NSMenuItem?
    private var isRunning = false
    private let restart: () throws -> AudioResetResult

    init(restart: @escaping () throws -> AudioResetResult = AudioResetScript.run) {
        self.restart = restart
        super.init()
    }

    func install(in menu: NSMenu) {
        let item = NSMenuItem(title: "Restart Audio…", action: #selector(resetAudio), keyEquivalent: "")
        item.target = self
        item.toolTip = "Restart the macOS audio service. Sound and microphone input will briefly stop."
        menu.addItem(item)
        resetItem = item
        let note = NSMenuItem(title: "Briefly stops sound and microphone. Requires admin access.", action: nil, keyEquivalent: "")
        note.isEnabled = false
        menu.addItem(note)
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        !isRunning
    }

    @objc private func resetAudio() {
        guard !isRunning else { return }
        isRunning = true
        resetItem?.title = "Restarting Audio…"
        resetItem?.isEnabled = false

        // Authorization can take time. Keep the menu and window switcher responsive.
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            let result = Result { try restart() }
            DispatchQueue.main.async { [self] in
                isRunning = false
                resetItem?.title = "Restart Audio…"
                resetItem?.isEnabled = true
                switch result {
                case .success(.cancelled):
                    break
                case .success(.restarted):
                    showAlert(title: "Audio Restart Requested", message: "Wait a few seconds, then try playing audio. If it still does not work, check your sound output in System Settings.")
                case .failure(let error):
                    showAlert(title: "Could Not Restart Audio", message: "Try again and allow administrator access when macOS asks.\n\n" + error.localizedDescription)
                }
            }
        }
    }

    private func showAlert(title: String, message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
        NSApp.setActivationPolicy(.accessory)
    }
}

enum AudioResetResult: Equatable {
    case restarted
    case cancelled
}

enum AudioResetScript {
    static func run() throws -> AudioResetResult {
        let scriptURL = Bundle.main.url(forResource: "restart-audio", withExtension: "applescript")
            ?? Bundle.module.url(forResource: "restart-audio", withExtension: "applescript")
        guard let script = scriptURL else {
            throw failure("The audio reset script is missing. Rebuild or reinstall MacTools.")
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = [script.path]
        let output = Pipe()
        // Merge stderr to drain both streams without blocking the child process.
        process.standardOutput = output
        process.standardError = output
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return try result(status: process.terminationStatus, output: String(decoding: data, as: UTF8.self))
    }

    static func result(status: Int32, output: String) throws -> AudioResetResult {
        let message = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard status == 0 else {
            throw failure(message.isEmpty ? "The audio reset script failed (exit \(status))." : message)
        }
        switch message {
        case "restarted": return .restarted
        case "cancelled": return .cancelled
        default: throw failure("The audio reset script returned an unexpected response.")
        }
    }

    private static func failure(_ message: String) -> NSError {
        NSError(domain: "MacTools.AudioReset", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }
}
