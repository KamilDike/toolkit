import Foundation

struct LaunchAtLogin {
    private static let label = "local.MacTools.login"
    let directory: URL
    let app: URL

    private var file: URL { directory.appendingPathComponent(Self.label + ".plist") }

    private struct Agent: Codable {
        let Label: String
        let ProgramArguments: [String]
        let RunAtLoad: Bool
    }

    func isEnabled() throws -> Bool {
        guard FileManager.default.fileExists(atPath: file.path) else { return false }
        let data = try Data(contentsOf: file)
        let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        let agent = try PropertyListDecoder().decode(Agent.self, from: data)
        guard plist?.count == 3, agent.Label == Self.label, agent.RunAtLoad,
              agent.ProgramArguments.count == 3,
              agent.ProgramArguments.prefix(2) == ["/usr/bin/open", "-g"],
              URL(fileURLWithPath: agent.ProgramArguments[2]).lastPathComponent == "MacTools.app"
        else { throw CocoaError(.fileReadCorruptFile) }
        return true
    }

    // launchd reads this directory at login. Leave the current session alone.
    func setEnabled(_ enabled: Bool) throws {
        guard try isEnabled() != enabled else { return }
        if enabled {
            guard app.lastPathComponent == "MacTools.app" else {
                throw CocoaError(.executableNotLoadable)
            }
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let agent = Agent(Label: Self.label, ProgramArguments: ["/usr/bin/open", "-g", app.path], RunAtLoad: true)
            let encoder = PropertyListEncoder()
            encoder.outputFormat = .xml
            try encoder.encode(agent).write(to: file, options: .withoutOverwriting)
        } else {
            try FileManager.default.removeItem(at: file)
        }
    }
}
