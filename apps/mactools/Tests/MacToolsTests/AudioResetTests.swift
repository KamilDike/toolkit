import XCTest
@testable import MacTools

final class AudioResetTests: XCTestCase {
    func testSuccessfulRequest() throws {
        XCTAssertEqual(try AudioResetScript.result(status: 0, output: "restarted\n"), .restarted)
    }

    func testAuthorizationCancellationIsNotFailure() throws {
        XCTAssertEqual(try AudioResetScript.result(status: 0, output: "cancelled\n"), .cancelled)
    }

    func testFailurePreservesRecoveryDetails() {
        XCTAssertThrowsError(try AudioResetScript.result(status: 1, output: "Permission denied\n")) {
            XCTAssertEqual($0.localizedDescription, "Permission denied")
        }
    }

    func testUnknownOutputDoesNotClaimSuccess() {
        XCTAssertThrowsError(try AudioResetScript.result(status: 0, output: ""))
        XCTAssertThrowsError(try AudioResetScript.result(status: 1, output: "restarted"))
    }
}
