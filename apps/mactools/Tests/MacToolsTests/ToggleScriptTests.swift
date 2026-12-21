import XCTest
@testable import MacTools

final class ToggleScriptTests: XCTestCase {
    private func launch(_ script: URL) throws -> Process {
        let process = Process()
        process.executableURL = Bundle(for: Self.self).bundleURL.deletingLastPathComponent()
            .appendingPathComponent("MacTools")
        process.arguments = ["--supervise", script.path]
        try process.run()
        return process
    }

    func testStopAndDuplicateLaunch() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let script = directory.appendingPathComponent("test job's script")
        let marker = directory.appendingPathComponent("ready")
        try "#!/bin/sh\nsleep 8 &\necho $! > '\(marker.path)'\nwait\n".write(to: script, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: script.path)
        let job = ToggleScript(script: script)
        XCTAssertFalse(job.isRunning)
        let first = try launch(script)
        defer { try? job.stop() }
        for _ in 0..<200 where !FileManager.default.fileExists(atPath: marker.path) {
            usleep(10000)
        }
        XCTAssertTrue(job.isRunning)
        let child = try XCTUnwrap(Int32(try String(contentsOf: marker, encoding: .utf8).trimmingCharacters(in: .newlines)))
        let duplicate = try launch(script)
        duplicate.waitUntilExit()
        XCTAssertNotEqual(duplicate.terminationStatus, 0)
        try ToggleScript(script: script).stop()
        first.waitUntilExit()
        XCTAssertFalse(job.isRunning)
        for _ in 0..<100 where kill(child, 0) == 0 { usleep(10000) }
        XCTAssertEqual(kill(child, 0), -1)
    }

    func testNaturalExitReleasesJob() throws {
        let script = URL(fileURLWithPath: "/usr/bin/true")
        let process = try launch(script)
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0)
        XCTAssertFalse(ToggleScript(script: script).isRunning)
    }
}
