import Foundation

/// Reconciles permission changes with the keyboard hook without restarting the app.
final class ShortcutAvailability {
    enum Status: Equatable {
        case needsAccessibility, unavailable, ready
    }

    private let isTrusted: () -> Bool
    private let start: () -> Bool
    private let stop: () -> Void
    private var started = false

    init(isTrusted: @escaping () -> Bool, start: @escaping () -> Bool, stop: @escaping () -> Void) {
        self.isTrusted = isTrusted
        self.start = start
        self.stop = stop
    }

    func refresh() -> Status {
        guard isTrusted() else {
            if started { stop() }
            started = false
            return .needsAccessibility
        }
        if !started { started = start() }
        return started ? .ready : .unavailable
    }
}
