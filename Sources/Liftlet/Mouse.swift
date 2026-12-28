import AppKit
import Subsurface
import SwipeCore

@MainActor
final class Mouse {
    private let monitor = SubsurfaceMonitor()
    private var device: SubsurfaceDevice?
    private var listener: Task<Void, Never>?
    private var poll: Task<Void, Never>?
    var onConnection: (Bool) -> Void = { _ in }
    var onFrame: ([Finger], Int) -> Void = { _,_ in }

    private func refresh() {
        let next = monitor.activeDevices.first { $0.kind == .magicMouse }
        if device !== next {
            device = next
            onConnection(next != nil)
        }
    }

    func start() {
        guard listener == nil else { return }
        let stream = monitor.contacts()
        monitor.start()
        refresh()
        listener = Task {
            for await (source, contacts) in stream {
                guard source.kind == .magicMouse else { continue }
                if source !== device { refresh() }
                guard source === device else { continue }
                let active = SubsurfaceContactFilter.activeTouches(from: contacts)
                let classified = SubsurfaceContactFilter.removePalms(from: active)
                // Report trackpad palm classification separately. Mouse contacts
                // can lack hand labels, so use all active contacts for the rule.
                let fingers = active.map { contact in
                    let p = contact.normalizedVector.position
                    return Finger(Int(contact.id), Double(p.x), Double(p.y))
                }
                onFrame(fingers, active.count - classified.count)
            }
        }
        poll = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                refresh()
            }
        }
    }

    func stop() {
        listener?.cancel()
        poll?.cancel()
        listener = nil
        poll = nil
        monitor.stop()
        device = nil
    }
}

@MainActor
final class ScrollTap {
    private var port: CFMachPort?
    private var source: CFRunLoopSource?
    var filter = SwipeScrollFilter()
    var reversed = false

    var isRunning: Bool {
        guard let port else { return false }
        return CFMachPortIsValid(port) && CGEvent.tapIsEnabled(tap: port)
    }

    func start() -> Bool {
        if isRunning { return true }
        stop()
        // The callback and contact frames share the main run loop. Only
        // subscribe to scroll events, never keys, clicks or pointer motion.
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: 1 << CGEventType.scrollWheel.rawValue,
            callback: { _, type, event, context in
                guard let context else { return Unmanaged.passUnretained(event) }
                let owner = Unmanaged<ScrollTap>.fromOpaque(context).takeUnretainedValue()
                let drop = MainActor.assumeIsolated { owner.handle(type, event) }
                return drop ? nil : Unmanaged.passUnretained(event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()
        ), let source = CFMachPortCreateRunLoopSource(nil, tap, 0) else { return false }
        self.port = tap
        self.source = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        return isRunning
    }

    func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            filter = SwipeScrollFilter()
            if let port { CGEvent.tapEnable(tap: port, enable: true) }
            return false
        }
        guard type == .scrollWheel, let scroll = NSEvent(cgEvent: event),
              scroll.hasPreciseScrollingDeltas else { return false }
        let invert = scroll.isDirectionInvertedFromDevice != reversed
        return filter.suppress(x: scroll.scrollingDeltaX,
                               y: invert ? -scroll.scrollingDeltaY : scroll.scrollingDeltaY,
                               began: scroll.phase.contains(.began),
                               momentum: !scroll.momentumPhase.isEmpty,
                               ended: scroll.momentumPhase.contains(.ended),
                               at: ProcessInfo.processInfo.systemUptime)
    }

    func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let port { CFMachPortInvalidate(port) }
        source = nil
        port = nil
        filter = SwipeScrollFilter()
    }
}
