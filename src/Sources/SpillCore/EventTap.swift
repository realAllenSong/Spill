import CoreGraphics
import Foundation

/// A minimal CGEvent tap on the main run loop.
final class EventTap {
    enum Location {
        case session
        case pid(pid_t)
    }

    typealias Handler = (EventTap, CGEventType, CGEvent) -> Unmanaged<CGEvent>?

    private var port: CFMachPort?
    private var source: CFRunLoopSource?
    fileprivate let handler: Handler

    init?(options: CGEventTapOptions, location: Location, types: [CGEventType], handler: @escaping Handler) {
        self.handler = handler
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << CGEventMask($1.rawValue)) }
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let tap = Unmanaged<EventTap>.fromOpaque(refcon).takeUnretainedValue()
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                tap.enable()
                return Unmanaged.passUnretained(event)
            }
            return tap.handler(tap, type, event)
        }
        let port: CFMachPort?
        switch location {
        case .session:
            port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap, options: options,
                                     eventsOfInterest: mask, callback: callback, userInfo: refcon)
        case .pid(let pid):
            port = CGEvent.tapCreateForPid(pid: pid, place: .tailAppendEventTap, options: options,
                                           eventsOfInterest: mask, callback: callback, userInfo: refcon)
        }
        guard let port, let source = CFMachPortCreateRunLoopSource(nil, port, 0) else { return nil }
        self.port = port
        self.source = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    }

    func enable() { if let port { CGEvent.tapEnable(tap: port, enable: true) } }
    func disable() { if let port { CGEvent.tapEnable(tap: port, enable: false) } }

    func invalidate() {
        disable()
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let port { CFMachPortInvalidate(port) }
        port = nil
        source = nil
    }

    deinit { invalidate() }
}
