import Foundation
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
