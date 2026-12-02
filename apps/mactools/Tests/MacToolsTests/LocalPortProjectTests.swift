import Foundation
import XCTest
@testable import MacTools

final class LocalPortProjectTests: XCTestCase {
    func testUsesCheckoutNameAndSubfolderForNestedPackageInWorktree() throws {
        let checkout = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let root = checkout.appendingPathComponent("Forma")
        let web = root.appendingPathComponent("apps/web")
        try FileManager.default.createDirectory(at: web, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: checkout) }
        try Data().write(to: root.appendingPathComponent(".git"))
        try Data().write(to: web.appendingPathComponent("package.json"))

        XCTAssertEqual(LocalPortProject.identify(in: web).label, "Forma / apps/web")
        XCTAssertEqual(LocalPortProject.identify(in: root).label, "Forma")
    }

    func testRetainsWorkingDirectoryWhenProjectIsUnavailable() {
        let folder = URL(fileURLWithPath: "/", isDirectory: true)
        let project = LocalPortProject.identify(in: folder)

        XCTAssertNil(project.label)
        XCTAssertEqual(project.workingDirectory, "/")
    }
}
