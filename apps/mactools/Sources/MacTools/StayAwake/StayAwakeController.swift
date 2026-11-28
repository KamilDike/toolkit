import Foundation
import IOKit.pwr_mgt

protocol PowerAssertionClient {
    func createIdleSleepPrevention() throws -> UInt32
    func isActive(_ assertionID: UInt32) -> Bool
    func release(_ assertionID: UInt32) throws
}

enum PowerAssertionError: LocalizedError {
    case operationFailed(operation: String, code: IOReturn)
    case verificationFailed

    var errorDescription: String? {
        switch self {
        case let .operationFailed(operation, code):
            return "Could not \(operation) the power assertion. macOS returned error \(code)."
        case .verificationFailed:
            return "macOS did not confirm the power assertion."
        }
    }
}

struct IOKitPowerAssertionClient: PowerAssertionClient {
    func createIdleSleepPrevention() throws -> UInt32 {
        var assertionID = IOPMAssertionID(kIOPMNullAssertionID)
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "MacTools is keeping this Mac awake for ongoing work" as CFString,
            &assertionID
        )
        guard result == kIOReturnSuccess else {
            throw PowerAssertionError.operationFailed(operation: "enable", code: result)
        }
        return assertionID
    }

    func isActive(_ assertionID: UInt32) -> Bool {
        guard let properties = IOPMAssertionCopyProperties(assertionID)?
            .takeRetainedValue() as? [String: Any],
            properties[kIOPMAssertionTypeKey] as? String
                == kIOPMAssertionTypePreventUserIdleSystemSleep as String,
            let level = properties[kIOPMAssertionLevelKey] as? NSNumber
        else {
            return false
        }
        return level.uint32Value == IOPMAssertionLevel(kIOPMAssertionLevelOn)
    }

    func release(_ assertionID: UInt32) throws {
        let result = IOPMAssertionRelease(assertionID)
        guard result == kIOReturnSuccess else {
            throw PowerAssertionError.operationFailed(operation: "disable", code: result)
        }
    }
}

final class StayAwakeController {
    private let client: PowerAssertionClient
    private var assertionID: UInt32?
    private(set) var isEnabled = false

    init(client: PowerAssertionClient = IOKitPowerAssertionClient()) {
        self.client = client
    }

    deinit {
        if let assertionID {
            try? client.release(assertionID)
        }
    }

    func setEnabled(_ enabled: Bool) throws {
        guard enabled != isEnabled else { return }

        if enabled {
            let assertionID = try client.createIdleSleepPrevention()
            guard client.isActive(assertionID) else {
                try? client.release(assertionID)
                throw PowerAssertionError.verificationFailed
            }
            self.assertionID = assertionID
            isEnabled = true
        } else if let assertionID {
            try client.release(assertionID)
            self.assertionID = nil
            isEnabled = false
        }
    }

    func refreshState() {
        guard let assertionID else {
            isEnabled = false
            return
        }
        guard client.isActive(assertionID) else {
            self.assertionID = nil
            isEnabled = false
            return
        }
        isEnabled = true
    }
}
