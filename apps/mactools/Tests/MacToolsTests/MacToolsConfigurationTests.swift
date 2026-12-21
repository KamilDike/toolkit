import XCTest
@testable import MacTools

final class MacToolsConfigurationTests: XCTestCase {
    func testMissingFileAndGeneratedConfigEnableAllFeatures() throws {
        try withConfigFile { url in
            let allFeatures = Set(MacToolsConfiguration.Feature.allCases)
            XCTAssertEqual(try MacToolsConfiguration.load(from: url).enabledFeatures, allFeatures)

            try MacToolsConfiguration.createIfMissing(at: url)
            XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
            XCTAssertEqual(try MacToolsConfiguration.load(from: url).enabledFeatures, allFeatures)
        }
    }

    func testOpeningConfigurationPreservesSingleFeatureSelection() throws {
        try withConfigFile { url in
            let contents = Data(#"{"enabledFeatures":["localPorts"]}"#.utf8)
            try contents.write(to: url)
            try MacToolsConfiguration.createIfMissing(at: url)

            XCTAssertEqual(try Data(contentsOf: url), contents)
            XCTAssertEqual(try MacToolsConfiguration.load(from: url).enabledFeatures, [.localPorts])
        }
    }

    func testEmptyListAndBrokenConfigurationsDoNotEnableAllTools() throws {
        try withConfigFile { url in
            try Data(#"{"enabledFeatures":[]}"#.utf8).write(to: url)
            XCTAssertTrue(try MacToolsConfiguration.load(from: url).enabledFeatures.isEmpty)

            for contents in ["{", "{}", #"{"enabledFeatures":["typo"]}"#] {
                try Data(contents.utf8).write(to: url)
                XCTAssertThrowsError(try MacToolsConfiguration.load(from: url))
            }
        }
    }

    private func withConfigFile(_ run: (URL) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        try run(directory.appendingPathComponent("config.json"))
    }
}
