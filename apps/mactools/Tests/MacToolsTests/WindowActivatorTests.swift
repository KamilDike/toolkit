import AppKit
import ApplicationServices
import XCTest
@testable import MacTools

final class WindowActivatorTests: XCTestCase {
    private let window = AXUIElementCreateSystemWide()
    private let applicationElement = AXUIElementCreateSystemWide()

    func testRejectsAWindowWhenBothFocusOperationsFail() {
        let accessibility = FakeWindowAccessibilityClient()
        accessibility.setResult = .attributeUnsupported
        accessibility.performResult = .actionUnsupported
        let application = FakeApplication()

        let result = WindowActivator(accessibility: accessibility).activate(
            window: window,
            applicationElement: applicationElement,
            application: application,
            isMinimized: false
        )

        assertFailure(result, equals: .focusRejected)
    }

    func testAcceptsAWindowWhenRaiseSucceeds() {
        let accessibility = FakeWindowAccessibilityClient()
        accessibility.setResult = .attributeUnsupported
        accessibility.performResult = .success
        let application = FakeApplication()

        let result = WindowActivator(accessibility: accessibility).activate(
            window: window,
            applicationElement: applicationElement,
            application: application,
            isMinimized: false
        )

        guard case .success = result else {
            return XCTFail("Expected the window activation to succeed, got \(result)")
        }
    }

    func testReportsRestoreFailureForAMinimizedWindow() {
        let accessibility = FakeWindowAccessibilityClient()
        accessibility.setResult = .cannotComplete
        let application = FakeApplication()

        let result = WindowActivator(accessibility: accessibility).activate(
            window: window,
            applicationElement: applicationElement,
            application: application,
            isMinimized: true
        )

        assertFailure(result, equals: .couldNotRestore)
    }

    private func assertFailure(
        _ result: Result<Void, WindowActivationError>,
        equals expectedError: WindowActivationError,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        guard case let .failure(error) = result else {
            return XCTFail("Expected failure \(expectedError), got \(result)", file: file, line: line)
        }
        XCTAssertEqual(error, expectedError, file: file, line: line)
    }
}

private final class FakeApplication: ActivatableApplication {
    var isActive = true

    func activate(options: NSApplication.ActivationOptions) -> Bool {
        true
    }
}

private final class FakeWindowAccessibilityClient: WindowAccessibilityClient {
    var setResult = AXError.success
    var performResult = AXError.success

    func set(_ attribute: String, on element: AXUIElement, to value: CFTypeRef) -> AXError {
        setResult
    }

    func perform(_ action: String, on element: AXUIElement) -> AXError {
        performResult
    }
}
