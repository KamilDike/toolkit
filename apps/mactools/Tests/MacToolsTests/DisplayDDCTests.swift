import XCTest
@testable import MacTools

final class DisplayDDCTests: XCTestCase {
    func testInputWriteTargetsSelectedDisplayByUUID() throws {
        let id = "91889367-1B61-47A7-A3DD-5EEFDE529898"
        let display = DDCDisplay(id: id, name: "24G2W1G4")
        let ddc = DisplayDDC { arguments in
            XCTAssertEqual(arguments, ["display", id, "set", "input", "15"])
            return "Writing 15"
        }

        try ddc.write(DDCInput.displayPort.rawValue, to: "input", on: display)
    }

    func testDisplayListingEnablesOnlyKnownInputOptions() throws {
        let ddc = DisplayDDC { _ in
            """
            [1] 24G2W1G4 (91889367-1B61-47A7-A3DD-5EEFDE529898)
            [2] Other Monitor (384F3B43-3E96-4CDE-9055-D753B5F60CCF)
            """
        }

        let displays = try ddc.displays()
        XCTAssertEqual(displays.map(\.name), ["24G2W1G4", "Other Monitor"])
        XCTAssertEqual(displays.first?.inputs, [.hdmi1, .hdmi2, .displayPort])
        XCTAssertEqual(displays.last?.inputs, [])
    }
}
