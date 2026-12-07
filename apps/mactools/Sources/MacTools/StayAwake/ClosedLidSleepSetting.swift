import Foundation

struct ClosedLidSleepSetting {
    var read: () throws -> Bool = {
        sleepIsDisabled(in: try run("/usr/bin/pmset", arguments: ["-g"]))
    }

    var write: (Bool) throws -> Bool = { enabled in
        let value = enabled ? "1" : "0"
        let script = """
        try
            do shell script "/usr/bin/pmset -a disablesleep \(value)" with administrator privileges
            return "changed"
        on error errorMessage number errorNumber
            if errorNumber is -128 then return "cancelled"
            error errorMessage number errorNumber
        end try
        """
        let response = try run("/usr/bin/osascript", arguments: ["-e", script])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        switch response {
        case "changed": return true
        case "cancelled": return false
        default: throw Failure(message: "macOS returned an unexpected response.")
        }
    }

    func setEnabled(_ enabled: Bool) throws {
        guard try read() != enabled, try write(enabled) else { return }
        guard try read() == enabled else {
            throw Failure(message: "macOS did not confirm the requested sleep setting.")
        }
    }

    static func sleepIsDisabled(in output: String) -> Bool {
        output.split(whereSeparator: \.isNewline).contains { line in
            line.split(whereSeparator: \.isWhitespace) == ["SleepDisabled", "1"]
        }
    }

    private static func run(_ executable: String, arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let output = Pipe()
        process.standardOutput = output
        process.standardError = output
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let message = String(decoding: data, as: UTF8.self)
        guard process.terminationStatus == 0 else {
            let detail = message.trimmingCharacters(in: .whitespacesAndNewlines)
            throw Failure(message: detail.isEmpty ? "The command exited with status \(process.terminationStatus)." : detail)
        }
        return message
    }

    private struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }
}
