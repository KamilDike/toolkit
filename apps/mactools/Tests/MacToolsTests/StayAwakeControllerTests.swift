import XCTest
import IOKit.pwr_mgt
@testable import MacTools

final class StayAwakeControllerTests: XCTestCase {
    func testEnablingCreatesAndDisablingReleasesOneAssertion() throws {
        let client = FakePowerAssertionClient()
        let controller = StayAwakeController(client: client)

        try controller.setEnabled(true)
        XCTAssertTrue(controller.isEnabled)
        XCTAssertEqual(client.createCount, 1)

        try controller.setEnabled(false)
        XCTAssertFalse(controller.isEnabled)
        XCTAssertEqual(client.releasedIDs, [42])
    }

    func testSettingSameStateDoesNotDuplicateWork() throws {
        let client = FakePowerAssertionClient()
        let controller = StayAwakeController(client: client)

        try controller.setEnabled(true)
        try controller.setEnabled(true)

        XCTAssertEqual(client.createCount, 1)
    }

    func testCreationFailureLeavesControllerDisabled() {
        let client = FakePowerAssertionClient()
        client.createError = TestError.failed
        let controller = StayAwakeController(client: client)

        XCTAssertThrowsError(try controller.setEnabled(true))
        XCTAssertFalse(controller.isEnabled)
    }

    func testVerificationFailureReleasesAssertionAndStaysDisabled() {
        let client = FakePowerAssertionClient()
        client.isAssertionActive = false
        let controller = StayAwakeController(client: client)

        XCTAssertThrowsError(try controller.setEnabled(true))
        XCTAssertFalse(controller.isEnabled)
        XCTAssertEqual(client.releasedIDs, [42])
    }

    func testRefreshDisablesControllerWhenAssertionDisappears() throws {
        let client = FakePowerAssertionClient()
        let controller = StayAwakeController(client: client)
        try controller.setEnabled(true)

        client.isAssertionActive = false
        controller.refreshState()

        XCTAssertFalse(controller.isEnabled)
    }

    func testRealIOKitAssertionCanBeInspectedAndReleased() throws {
        let client = IOKitPowerAssertionClient()
        let assertionID = try client.createIdleSleepPrevention()
        defer { try? client.release(assertionID) }

        XCTAssertTrue(client.isActive(assertionID))
    }
}

private enum TestError: Error {
    case failed
}

private final class FakePowerAssertionClient: PowerAssertionClient {
    var createCount = 0
    var releasedIDs: [UInt32] = []
    var createError: Error?
    var isAssertionActive = true

    func createIdleSleepPrevention() throws -> UInt32 {
        createCount += 1
        if let createError { throw createError }
        return 42
    }

    func isActive(_ assertionID: UInt32) -> Bool {
        isAssertionActive
    }

    func release(_ assertionID: UInt32) throws {
        releasedIDs.append(assertionID)
    }
}
