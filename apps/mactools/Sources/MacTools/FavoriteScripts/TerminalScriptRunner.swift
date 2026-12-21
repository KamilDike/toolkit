import Foundation

enum TerminalScriptRunner {
    private static let launch = """
        on run argv
            set workingPath to quoted form of (item 1 of argv)
            set scriptPath to quoted form of (item 2 of argv)
            if (count of argv) is 3 then set scriptPath to (quoted form of (item 3 of argv)) & " --supervise " & scriptPath
            tell application id "com.apple.Terminal"
                do script "cd " & workingPath & " && " & scriptPath
                activate
            end tell
        end run
        """

    static func run(_ script: URL, toggle: Bool = false) throws {
        guard FavoriteScript.isRunnable(script) else {
            throw Failure(message: "Check that the file still exists and is executable. If it moved, remove this favorite and add it from its new location.")
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", launch, script.deletingLastPathComponent().path, script.path]
        if toggle {
            process.arguments?.append(Bundle.main.executableURL!.path)
        }
        let errors = Pipe()
        process.standardOutput = FileHandle.nullDevice
        process.standardError = errors
        try process.run()
        let data = errors.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationReason == .exit, process.terminationStatus == 0 else {
            let detail = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            if detail.hasSuffix("(-1743)") {
                throw Failure(message: "Allow MacTools to control Terminal in System Settings → Privacy & Security → Automation, then try again.")
            }
            throw Failure(message: "Open Terminal and try again.\n\n\(detail)")
        }
    }

    private struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }
}
