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

@Test func previewTracksContactsAndRestoresDirection() {
    let a = Finger(1, 0.3, 0.5)
    let b = Finger(2, 0.7, 0.5)
    #expect(TouchPreview([a,b]) == TouchPreview([b,a]))
    #expect(TouchPreview([a]).count == 1)
    #expect(TouchPreview([a,b,Finger(3,0,0)]).count == 2)
    let forward = TouchPreview([Finger(1,0.3,0.75)])
    #expect(forward.left.y < TouchPreview([a]).left.y)
    #expect(TouchPreview().left.y < TouchPreview(reversed: true).left.y)
    #expect(TouchPreview([a,b], reversed: true) == TouchPreview([a,b]))
}

@Test @MainActor func appearanceFollowsSystemOrOverridesWindow() {
    #expect(Appearance.auto.windowAppearance == nil)
    #expect(Appearance.light.windowAppearance?.name == .aqua)
    #expect(Appearance.dark.windowAppearance?.name == .darkAqua)
}

@Test @MainActor func pauseAndResume() async throws {
    let model = SwipeModel()
    let previous = UserDefaults.standard.object(forKey: "live")
    defer {
        model.stop()
        UserDefaults.standard.set(previous, forKey: "live")
    }
    model.enabled = true
    model.setPaused(true, duration: .milliseconds(50))
    #expect(model.paused)
    #expect(model.scrollStatus == .off)
    try await Task.sleep(for: .milliseconds(150))
    #expect(!model.paused)
    model.setPaused(true)
    model.setPaused(false)
    #expect(!model.paused)
    model.setPaused(true)
    model.enabled = false
    #expect(!model.paused)
}

@Test @MainActor func distanceMenuUsesPlainLabels() throws {
    _ = NSApplication.shared
    let delegate = Liftlet()
    let menu = NSMenu()
    delegate.menuNeedsUpdate(menu)
    let choices = try #require(menu.item(withTitle: "Swipe Distance")?.submenu)
    #expect(choices.items.map(\.title) == ["Light", "Normal", "Firm"])
    #expect(choices.items.filter { $0.state == .on }.count == 1)
    #expect(menu.items.allSatisfy { !$0.title.contains("%") })
}
