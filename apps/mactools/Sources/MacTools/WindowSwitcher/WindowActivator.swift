import AppKit
import ApplicationServices

protocol ActivatableApplication: AnyObject {
    var isActive: Bool { get }
    func activate(options: NSApplication.ActivationOptions) -> Bool
}

extension NSRunningApplication: ActivatableApplication {}

protocol WindowAccessibilityClient {
    func set(_ attribute: String, on element: AXUIElement, to value: CFTypeRef) -> AXError
    func perform(_ action: String, on element: AXUIElement) -> AXError
}

struct SystemWindowAccessibilityClient: WindowAccessibilityClient {
    func set(_ attribute: String, on element: AXUIElement, to value: CFTypeRef) -> AXError {
        AXUIElementSetAttributeValue(element, attribute as CFString, value)
    }

    func perform(_ action: String, on element: AXUIElement) -> AXError {
        AXUIElementPerformAction(element, action as CFString)
    }
}

enum WindowActivationError: LocalizedError, Equatable {
    case couldNotRestore
    case applicationUnavailable
    case focusRejected

    var errorDescription: String? {
        switch self {
        case .couldNotRestore:
            return "The selected window could not be restored."
        case .applicationUnavailable:
            return "The application is no longer available."
        case .focusRejected:
            return "The application did not allow MacTools to focus this window."
        }
    }
}

struct WindowActivator {
    private let accessibility: WindowAccessibilityClient

    init(accessibility: WindowAccessibilityClient = SystemWindowAccessibilityClient()) {
        self.accessibility = accessibility
    }

    func activate(
        window: AXUIElement,
        applicationElement: AXUIElement,
        application: ActivatableApplication,
        isMinimized: Bool
    ) -> Result<Void, WindowActivationError> {
        if isMinimized {
            let result = accessibility.set(
                kAXMinimizedAttribute,
                on: window,
                to: false as CFTypeRef
            )
            guard result == .success else { return .failure(.couldNotRestore) }
        }

        guard application.isActive || application.activate(options: [.activateIgnoringOtherApps]) else {
            return .failure(.applicationUnavailable)
        }

        let focusResult = accessibility.set(
            kAXFocusedWindowAttribute,
            on: applicationElement,
            to: window
        )
        let raiseResult = accessibility.perform(kAXRaiseAction, on: window)
        guard focusResult == .success || raiseResult == .success else {
            return .failure(.focusRejected)
        }
        return .success(())
    }
}
