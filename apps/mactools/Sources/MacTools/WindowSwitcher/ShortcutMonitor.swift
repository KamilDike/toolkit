import AppKit

protocol WindowSwitching: AnyObject {
    func advance(backwards: Bool)
    func commit()
    func cancel()
}

final class ShortcutMonitor {
    private let switcher: WindowSwitching
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var isSwitching = false

    init(switcher: WindowSwitching) {
        self.switcher = switcher
    }

    deinit {
        stop()
    }

    func start() -> Bool {
        if let eventTap, CFMachPortIsValid(eventTap) { return true }
        stop()
        let mask = (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.keyUp.rawValue)
            | (1 << CGEventType.flagsChanged.rawValue)

        eventTap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(mask),
            callback: { _, type, event, context in
                guard let context else { return Unmanaged.passUnretained(event) }
                let monitor = Unmanaged<ShortcutMonitor>.fromOpaque(context).takeUnretainedValue()
                return monitor.handle(type: type, event: event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        )

        guard let eventTap else { return false }
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, eventTap, 0)
        runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: eventTap, enable: true)
        return true
    }

    func stop() {
        if isSwitching {
            isSwitching = false
            switcher.cancel()
        }
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        if let eventTap {
            CFMachPortInvalidate(eventTap)
        }
        runLoopSource = nil
        eventTap = nil
    }

    func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            recoverFromDisabledTap()
            return Unmanaged.passUnretained(event)
        }

        let flags = event.flags

        if type == .flagsChanged, isSwitching, !flags.contains(.maskAlternate) {
            isSwitching = false
            switcher.commit()
            return Unmanaged.passUnretained(event)
        }

        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        if type == .keyDown, keyCode == 53, isSwitching {
            isSwitching = false
            switcher.cancel()
            return nil
        }

        guard keyCode == 48 else { return Unmanaged.passUnretained(event) }
        guard flags.contains(.maskAlternate), !flags.contains(.maskCommand) else {
            return Unmanaged.passUnretained(event)
        }
        if type == .keyDown {
            beginSwitching(backwards: flags.contains(.maskShift))
        }
        return nil
    }

    func beginSwitching(backwards: Bool) {
        isSwitching = true
        switcher.advance(backwards: backwards)
    }

    func recoverFromDisabledTap() {
        if isSwitching {
            isSwitching = false
            switcher.cancel()
        }
        if let eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: true)
        }
    }
}
