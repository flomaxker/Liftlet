import AppKit
import Testing
import SwipeCore
@testable import Liftlet

// Opt-in integration test. Only the test process receives these notifications.
@Test(.enabled(if: ProcessInfo.processInfo.environment["SWIPE_HARDWARE"] == "1"))
@MainActor func monitorRecovery() async throws {
    let source = Mouse()
    var connections = 0
    var connected = false
    source.onConnection = { value in
        if value { connections += 1 }
        connected = value
    }
    source.start()
    defer { source.stop() }
    func waitFor(_ predicate: () -> Bool) async throws {
        for _ in 0..<70 {
            if predicate() { return }
            try await Task.sleep(for: .milliseconds(100))
        }
        try #require(predicate())
    }
    try await waitFor { connected }
    let center = NSWorkspace.shared.notificationCenter
    center.post(name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
    try await waitFor { !connected }
    center.post(name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
    try await waitFor { connected }
    let before = connections
    center.post(name: NSWorkspace.didWakeNotification, object: nil)
    try await waitFor { connected && connections > before }
}

// Exercise the actual AppKit conversion without installing a tap or posting events.
@Test @MainActor func scrollEventRouting() throws {
    let tap = ScrollTap()
    var swipe = Swipe()
    _ = swipe.update([Finger(1, 0.3, 0.5), Finger(2, 0.7, 0.5)], at: 0)
    func scroll(_ unit: CGScrollEventUnit, _ y: Int32) throws -> CGEvent {
        try #require(CGEvent(scrollWheelEvent2Source: nil, units: unit,
                             wheelCount: 1, wheel1: y, wheel2: 0, wheel3: 0))
    }
    let up = try scroll(.pixel, 10)
    let down = try scroll(.pixel, -10)
    let wheel = try scroll(.line, 10)
    #expect(!tap.handle(.scrollWheel, up))
    tap.filter.observe(swipe, at: ProcessInfo.processInfo.systemUptime)
    #expect(!tap.handle(.scrollWheel, wheel))
    #expect(tap.handle(.scrollWheel, up))
    #expect(!tap.handle(.scrollWheel, down))
    tap.reversed = true
    #expect(!tap.handle(.scrollWheel, up))
    #expect(tap.handle(.scrollWheel, down))
    tap.stop()
    #expect(!tap.handle(.scrollWheel, down))
}

@Test func scrollSetupRequiresPermissionAndAnActiveFilter() {
    var attempts = 0
    func resolve(_ requested: Bool, _ trusted: Bool, _ connected: Bool, starts: Bool = true) -> ScrollStatus {
        ScrollStatus.resolve(requested: requested, trusted: trusted, connected: connected) {
            attempts += 1
            return starts
        }
    }

    #expect(resolve(false, true, true) == .off)
    #expect(resolve(true, false, true, starts: false) == .needsAccess)
    #expect(resolve(true, true, false) == .waitingForMouse)
    #expect(attempts == 1)
    #expect(resolve(true, true, true, starts: false) == .failed)
    #expect(resolve(true, true, true) == .active)
    #expect(resolve(true, false, true, starts: false) == .needsAccess)
    #expect(resolve(false, false, true) == .off)
    #expect(attempts == 4)
    for status in [ScrollStatus.needsAccess, .waitingForMouse, .failed] {
        #expect(status.explanation?.contains("off") == true)
    }
    #expect(ScrollStatus.active.explanation == nil)
    #expect(ScrollStatus.off.explanation == nil)
}


@Test func workingScrollTapWinsOverStalePostingCheck() {
    let status = ScrollStatus.resolve(requested: true, trusted: false, connected: true) { true }
    #expect(status == .active)
}
