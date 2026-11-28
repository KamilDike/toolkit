import XCTest
import CoreGraphics
@testable import MacTools

final class ShortcutMonitorTests: XCTestCase {
    func testOptionTabAdvancesAndReleasingOptionCommits() throws {
        let switcher = FakeWindowSwitcher()
        let monitor = ShortcutMonitor(switcher: switcher)
        let event = try XCTUnwrap(CGEvent(keyboardEventSource: nil, virtualKey: 48, keyDown: true))
        event.flags = [.maskAlternate, .maskShift]
        XCTAssertNil(monitor.handle(type: .keyDown, event: event))
        XCTAssertEqual(switcher.advanceCount, 1)
        XCTAssertTrue(switcher.backwards)
        event.flags = []
        XCTAssertNotNil(monitor.handle(type: .flagsChanged, event: event))
        XCTAssertEqual(switcher.commitCount, 1)
    }

    func testCommandTabPassesThroughAndEscapeCancels() throws {
        let switcher = FakeWindowSwitcher()
        let monitor = ShortcutMonitor(switcher: switcher)
        let event = try XCTUnwrap(CGEvent(keyboardEventSource: nil, virtualKey: 48, keyDown: true))
        event.flags = [.maskCommand]
        XCTAssertNotNil(monitor.handle(type: .keyDown, event: event))
        XCTAssertEqual(switcher.advanceCount, 0)
        event.flags = [.maskAlternate]
        XCTAssertNil(monitor.handle(type: .keyDown, event: event))
        event.setIntegerValueField(.keyboardEventKeycode, value: 53)
        XCTAssertNil(monitor.handle(type: .keyDown, event: event))
        XCTAssertEqual(switcher.cancelCount, 1)
        event.flags = []
        _ = monitor.handle(type: .flagsChanged, event: event)
        XCTAssertEqual(switcher.commitCount, 0)
    }

    func testDisabledTapRecoveryCancelsAnActiveSession() {
        let switcher = FakeWindowSwitcher()
        let monitor = ShortcutMonitor(switcher: switcher)

        monitor.beginSwitching(backwards: false)
        monitor.recoverFromDisabledTap()

        XCTAssertEqual(switcher.advanceCount, 1)
        XCTAssertEqual(switcher.cancelCount, 1)
    }
}

private final class FakeWindowSwitcher: WindowSwitching {
    var advanceCount = 0
    var cancelCount = 0
    var commitCount = 0
    var backwards = false

    func advance(backwards: Bool) {
        advanceCount += 1
        self.backwards = backwards
    }

    func commit() { commitCount += 1 }

    func cancel() {
        cancelCount += 1
    }
}
