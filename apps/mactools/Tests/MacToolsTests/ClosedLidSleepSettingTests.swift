import AppKit
import XCTest
@testable import MacTools

final class ClosedLidSleepSettingTests: XCTestCase {
    @MainActor
    func testSingleKeepMacAwakeItemReflectsSystemSetting() {
        var enabled = false
        let controller = StayAwakeMenuController(setting: ClosedLidSleepSetting(read: { enabled }))
        let menu = NSMenu()
        controller.install(in: menu)

        XCTAssertEqual(menu.items.filter { $0.action != nil }.map(\.title), ["Keep Mac Awake"])
        XCTAssertEqual(menu.items.first?.state, .off)
        XCTAssertTrue(menu.items.last?.title.contains("lid open or closed") == true)

        enabled = true
        controller.refresh()

        XCTAssertEqual(menu.items.first?.state, .on)
        XCTAssertTrue(menu.items.last?.title.contains("Stays on after quitting") == true)
    }

    func testReadsTheSystemWideSleepSetting() {
        XCTAssertTrue(ClosedLidSleepSetting.sleepIsDisabled(in: "System-wide power settings:\n SleepDisabled\t1\n"))
        for output in [" SleepDisabled 0\n", " sleep 1\n", " SleepDisabled 10\n"] {
            XCTAssertFalse(ClosedLidSleepSetting.sleepIsDisabled(in: output))
        }
    }

    func testEnablingAndDisablingConfirmTheSettingWithMacOS() throws {
        var enabled = false
        var reads = 0
        var writes: [Bool] = []
        let setting = ClosedLidSleepSetting(
            read: {
                reads += 1
                return enabled
            },
            write: { value in
                writes.append(value)
                enabled = value
                return true
            }
        )

        try setting.setEnabled(true)
        try setting.setEnabled(false)

        XCTAssertEqual(writes, [true, false])
        XCTAssertEqual(reads, 4)
        XCTAssertFalse(enabled)
    }

    func testCancellingSkipsVerification() throws {
        var reads = 0
        let setting = ClosedLidSleepSetting(
            read: {
                reads += 1
                return false
            },
            write: { _ in false }
        )

        try setting.setEnabled(true)

        XCTAssertEqual(reads, 1)
    }

    func testUnconfirmedWriteThrows() {
        let setting = ClosedLidSleepSetting(read: { false }, write: { _ in true })

        XCTAssertThrowsError(try setting.setEnabled(true))
    }
}
