import XCTest
@testable import MacTools

final class SelectionTests: XCTestCase {
    func testMovesForwardAndWraps() {
        var selection = Selection(count: 3)
        selection.move(backwards: false)
        selection.move(backwards: false)
        selection.move(backwards: false)
        XCTAssertEqual(selection.index, 0)
    }

    func testMovesBackwardAndWraps() {
        var selection = Selection(count: 3)
        selection.move(backwards: true)
        XCTAssertEqual(selection.index, 2)
    }

    func testEmptySelectionDoesNotMove() {
        var selection = Selection(count: 0)
        selection.move(backwards: false)
        XCTAssertEqual(selection.index, 0)
    }

    func testNegativeCountNormalizesToAnEmptySelection() {
        let selection = Selection(count: -1)

        XCTAssertEqual(selection.count, 0)
        XCTAssertEqual(selection.index, 0)
    }

    func testMovesFromTheActualFocusedIndex() {
        var selection = Selection(count: 3, index: 2)

        selection.move(backwards: false)

        XCTAssertEqual(selection.index, 0)
    }
}
