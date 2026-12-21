import Foundation

struct DDCDisplay: Identifiable {
    let id: String
    let name: String

    var inputs: [DDCInput] {
        name == "24G2W1G4" ? [.hdmi1, .hdmi2, .displayPort] : []
    }
}

enum DDCInput: Int, Identifiable {
    case displayPort = 15
    case hdmi1 = 17
    case hdmi2 = 18

    var id: Int { rawValue }

    var name: String {
        switch self {
        case .displayPort: return "DisplayPort"
        case .hdmi1: return "HDMI 1"
        case .hdmi2: return "HDMI 2"
        }
    }
}

struct DisplayDDC {
    enum Failure: LocalizedError {
        case helperMissing
        case communication

        var errorDescription: String? {
            switch self {
            case .helperMissing: return "Install m1ddc to control external displays, then refresh."
            case .communication: return "The display didn’t respond. Check its connection and DDC/CI setting, then refresh."
            }
        }
    }

    var run: ([String]) throws -> String = Self.runHelper

    func displays() throws -> [DDCDisplay] {
        let listing = try run(["display", "list"])
        return listing.split(whereSeparator: \.isNewline).compactMap { line in
            guard let indexEnd = line.firstIndex(of: "]"),
                  let idStart = line.lastIndex(of: "("),
                  indexEnd < idStart, line.hasSuffix(")"),
                  let id = UUID(uuidString: String(line[line.index(after: idStart)..<line.index(before: line.endIndex)]))
            else { return nil }

            let name = line[line.index(after: indexEnd)..<idStart].trimmingCharacters(in: .whitespaces)
            return DDCDisplay(id: id.uuidString, name: name)
        }
    }

    func read(_ control: String, on display: DDCDisplay) throws -> Int {
        let value = try run(["display", display.id, "get", control])
        guard let number = Int(value.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw Failure.communication
        }
        return number
    }

    func write(_ value: Int, to control: String, on display: DDCDisplay) throws {
        _ = try run(["display", display.id, "set", control, String(value)])
    }

    private static func runHelper(_ arguments: [String]) throws -> String {
        let paths = [
            ProcessInfo.processInfo.environment["MACTOOLS_M1DDC"],
            "/opt/homebrew/bin/m1ddc",
            "/usr/local/bin/m1ddc",
        ]
        guard let path = paths.compactMap({ $0 }).first(where: FileManager.default.isExecutableFile(atPath:)) else {
            throw Failure.helperMissing
        }

        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardOutput = output
        process.standardError = output
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let message = String(decoding: data, as: UTF8.self)
        if arguments == ["display", "list"], message.hasPrefix("No external display found") {
            return ""
        }
        guard process.terminationStatus == 0 else { throw Failure.communication }
        return message
    }
}
