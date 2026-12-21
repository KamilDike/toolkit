import Foundation

struct MacToolsConfiguration: Decodable {
    enum Feature: String, CaseIterable, Codable {
        case windowSwitcher
        case stayAwake
        case audioReset
        case localPorts
        case aiUsage
        case favoriteScripts
        case displays
    }

    let enabledFeatures: Set<Feature>

    static var fileURL: URL {
        if let path = ProcessInfo.processInfo.environment["MACTOOLS_CONFIG"], !path.isEmpty {
            return URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
        }
        return URL.applicationSupportDirectory.appendingPathComponent("MacTools/config.json")
    }

    static func load(from url: URL) throws -> Self {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch CocoaError.fileReadNoSuchFile {
            return Self(enabledFeatures: Set(Feature.allCases))
        }
        return try JSONDecoder().decode(Self.self, from: data)
    }

    static func createIfMissing(at url: URL) throws {
        let files = FileManager.default
        guard !files.fileExists(atPath: url.path) else { return }
        let directory = url.deletingLastPathComponent()
        try files.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        var data = try encoder.encode(["enabledFeatures": Feature.allCases])
        data.append(0x0A)

        // Publish the complete file without replacing a config created by another instance.
        let temporary = directory.appendingPathComponent(".config-\(UUID().uuidString).tmp")
        defer { try? files.removeItem(at: temporary) }
        try data.write(to: temporary, options: .withoutOverwriting)
        do {
            try files.linkItem(at: temporary, to: url)
        } catch CocoaError.fileWriteFileExists {
            // Another instance created the file first.
        }
    }
}
