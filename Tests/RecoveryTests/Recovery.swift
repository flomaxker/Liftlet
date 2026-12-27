import AppKit
import Testing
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
