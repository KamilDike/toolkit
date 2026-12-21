import XCTest
@testable import MacTools

final class LaunchAtLoginTests: XCTestCase {
    func testLoginAgentRoundTrip() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let app = URL(fileURLWithPath: "/My Apps/MacTools.app")
        let login = LaunchAtLogin(directory: directory, app: app)
        let file = directory.appendingPathComponent("local.MacTools.login.plist")
        XCTAssertFalse(try login.isEnabled())
        try login.setEnabled(true)
        XCTAssertTrue(try login.isEnabled())
        let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: file), format: nil) as? [String: Any]
        XCTAssertEqual(plist?["ProgramArguments"] as? [String], ["/usr/bin/open", "-g", app.path])
        XCTAssertEqual(plist?["RunAtLoad"] as? Bool, true)
        try login.setEnabled(false)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        let invalid = Data("unexpected".utf8)
        try invalid.write(to: file)
        XCTAssertThrowsError(try login.setEnabled(false))
        XCTAssertThrowsError(try login.setEnabled(true))
        XCTAssertEqual(try Data(contentsOf: file), invalid)
    }
}
