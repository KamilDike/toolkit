import XCTest
@testable import MacTools

final class ShortcutAvailabilityTests: XCTestCase {
    func testGrantingAccessStartsWithoutRelaunchAndDoesNotDuplicateHook() {
        var trusted = false
        var starts = 0
        let availability = ShortcutAvailability(isTrusted: { trusted }, start: {
            starts += 1
            return true
        }, stop: {})
        XCTAssertEqual(availability.refresh(), .needsAccessibility)
        XCTAssertEqual(starts, 0)
        trusted = true
        XCTAssertEqual(availability.refresh(), .ready)
        XCTAssertEqual(availability.refresh(), .ready)
        XCTAssertEqual(starts, 1)
    }

    func testFailedRegistrationRetriesAndRevokedAccessStopsHook() {
        var trusted = true
        var succeeds = false
        var stops = 0
        let availability = ShortcutAvailability(isTrusted: { trusted }, start: { succeeds }, stop: { stops += 1 })
        XCTAssertEqual(availability.refresh(), .unavailable)
        succeeds = true
        XCTAssertEqual(availability.refresh(), .ready)
        trusted = false
        XCTAssertEqual(availability.refresh(), .needsAccessibility)
        XCTAssertEqual(stops, 1)
        trusted = true
        XCTAssertEqual(availability.refresh(), .ready)
    }
}
