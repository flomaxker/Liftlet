import SwiftUI
import ServiceManagement
import SwipeCore

enum ScrollStatus: Equatable {
    case off, needsAccess, waitingForMouse, failed, active

    static func resolve(requested: Bool, trusted: @autoclosure () -> Bool,
                        connected: Bool, start: () -> Bool) -> Self {
        guard requested else { return .off }
        guard connected else { return .waitingForMouse }
        // The preflight checks event posting, not filtering. Trust a working
        // scroll tap even if the advisory check is stale or disagrees.
        if start() { return .active }
        return trusted() ? .failed : .needsAccess
    }

    var explanation: String? {
        switch self {
        case .off, .active: nil
        case .needsAccess: "Scroll prevention is off · Permission required"
        case .waitingForMouse: "Scroll prevention is off · Connect a Magic Mouse"
        case .failed: "Scroll prevention is off · Filter couldn’t start"
        }
    }
}

@MainActor
final class SwipeModel: ObservableObject {
    let mouse = Mouse()
    private var swipe = Swipe()
    private let scrollTap = ScrollTap()
    weak var settingsWindow: NSWindow?
    @Published var appearance = Appearance(rawValue: UserDefaults.standard.string(forKey: "appearance") ?? "") ?? .auto {
        didSet {
            UserDefaults.standard.set(appearance.rawValue, forKey: "appearance")
            settingsWindow?.appearance = appearance.windowAppearance
        }
    }
    @Published private(set) var preview = TouchPreview()
    @Published private(set) var paused = false
    private var resumeTask: Task<Void, Never>?

    func setPaused(_ value: Bool, duration: Duration = .seconds(300)) {
        resumeTask?.cancel()
        resumeTask = nil
        paused = enabled && value
        swipe = Swipe(sensitivity)
        scrollTap.filter = SwipeScrollFilter()
        refreshScrollFilter()
        guard paused else { return }
        resumeTask = Task { [weak self] in
            do { try await Task.sleep(for: duration) } catch { return }
            self?.setPaused(false)
        }
    }

    @Published var alwaysOnTop = UserDefaults.standard.object(forKey: "alwaysOnTop") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(alwaysOnTop, forKey: "alwaysOnTop")
            applyWindowLevel()
        }
    }

    func applyWindowLevel() {
        settingsWindow?.level = alwaysOnTop ? .floating : .normal
    }

    @Published private(set) var scrollStatus = ScrollStatus.off
    @Published private(set) var settingsError = false
    @Published private(set) var retryFailed = false
    @Published var preventScroll = UserDefaults.standard.bool(forKey: "preventScroll") {
        didSet {
            UserDefaults.standard.set(preventScroll, forKey: "preventScroll")
            refreshScrollFilter()
        }
    }

    private var hasScrollAccess: Bool {
        // On 27.3 AXIsProcessTrusted can also mean access to one app.
        // Session-wide active taps require event control across applications.
        if #available(macOS 27.3, *) { return CGPreflightPostEventAccess() }
        return AXIsProcessTrusted()
    }

    var permissionInstructions: String {
        if #available(macOS 27.3, *) {
            let dutch = Locale.preferredLanguages.first?.hasPrefix("nl") == true
            let pane = dutch ? "Opheffing systeem- en appbeveiliging" : "System & App Protection Override"
            return "In “\(pane)”, use + to select Liftlet from Applications. The five warnings describe one broad permission. Liftlet uses it only to filter scrolling. Mission Control works without it."
        }
        return "Turn on Liftlet in Privacy & Security → Accessibility. If it’s missing, click + and add Liftlet from Applications."
    }

    func refreshScrollFilter() {
        scrollTap.reversed = reversed
        let status = ScrollStatus.resolve(requested: enabled && !paused && preventScroll,
                                          trusted: hasScrollAccess, connected: connected) {
            scrollTap.start()
        }
        if status != .active { scrollTap.stop() }
        if status != scrollStatus {
            scrollStatus = status
            settingsError = false
            retryFailed = false
        }
    }

    func checkScrollStatus() {
        // Refresh on permission changes without repeatedly creating a failed tap.
        guard enabled, !paused, preventScroll else { return }
        switch scrollStatus {
        case .needsAccess where hasScrollAccess,
             .failed where !hasScrollAccess,
             .active where !scrollTap.isRunning:
            refreshScrollFilter()
        default: break
        }
    }

    func retryScrollFilter() {
        refreshScrollFilter()
        retryFailed = scrollStatus == .needsAccess || scrollStatus == .failed
    }

    func openAccessibilitySettings() {
        // A permission prompt can be suppressed after the first request.
        // Go straight to the pane, keeping a pinned window out of its way.
        settingsWindow?.level = .normal
        let pane = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        settingsError = !NSWorkspace.shared.open(pane)
        if settingsError { applyWindowLevel() }
    }

    func stop() {
        resumeTask?.cancel()
        scrollTap.stop()
        mouse.stop()
    }

    @Published var enabled = UserDefaults.standard.bool(forKey: "live") {
        didSet {
            swipe = Swipe(sensitivity)
            if paused { setPaused(false) }
            UserDefaults.standard.set(enabled, forKey: "live")
            modeChanged()
        }
    }
    @Published var sensitivity = Sensitivity(rawValue: UserDefaults.standard.integer(forKey: "distance")) ?? .normal {
        didSet {
            UserDefaults.standard.set(sensitivity.rawValue, forKey: "distance")
            swipe = Swipe(sensitivity)
            modeChanged()
        }
    }
    @Published var reversed = UserDefaults.standard.bool(forKey: "reversed") {
        didSet {
            UserDefaults.standard.set(reversed, forKey: "reversed")
            swipe = Swipe(sensitivity)
            modeChanged()
        }
    }
    @Published var status = "Looking for Magic Mouse"
    @Published var movement = "Waiting for a pair of fingers"
    @Published var result = "Swipe toward the front of the mouse"
    @Published var count = 0
    @Published var excluded = 0
    @Published var diagnostics = false
    @Published var connected = false
    @Published var loginStatus = SMAppService.mainApp.status
    @Published var loginError: String?
    func setLogin(_ on: Bool) {
        loginError = nil
        do {
            if on { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch { loginError = error.localizedDescription }
        loginStatus = SMAppService.mainApp.status
    }

    private var lastPaint = -1.0
    private var lastPreview = -1.0

    init() {
        modeChanged()
        swipe = Swipe(sensitivity)
        mouse.onConnection = { [weak self] connected in
            guard let self else { return }
            swipe = Swipe(sensitivity)
            self.connected = connected
            preview = TouchPreview(reversed: reversed)
            scrollTap.filter = SwipeScrollFilter()
            refreshScrollFilter()
            status = connected ? "Waiting for a touch" : "Mouse disconnected"
            movement = "Waiting for a pair of fingers"
            excluded = 0
        }
        mouse.onFrame = { [weak self] fingers, filtered in
            self?.receive(fingers, filtered)
        }
    }

    func modeChanged() {
        preview = TouchPreview(reversed: reversed)
        scrollTap.filter = SwipeScrollFilter()
        refreshScrollFilter()
        result = enabled ? "Ready for a swipe" : "Try a swipe to test detection"
        movement = "Waiting for two fingers"
        excluded = 0
        count = 0
    }

    func resetPreview() {
        preview = TouchPreview(reversed: reversed)
    }

    private func receive(_ fingers: [Finger], _ filtered: Int) {
        let now = ProcessInfo.processInfo.systemUptime
        if settingsWindow?.isVisible == true && (fingers.isEmpty || now - lastPreview > 0.025) {
            lastPreview = now
            let frame = TouchPreview(fingers, reversed: reversed)
            if frame != preview { preview = frame }
        }
        guard !paused else { return }
        let points = reversed ? fingers.map { Finger($0.id,$0.x,-$0.y) } : fingers
        let wasTracking = swipe.phase == .tracking
        let fired = swipe.update(points, at: now)
        if scrollStatus == .active { scrollTap.filter.observe(swipe, at: now) }
        excluded = max(excluded, filtered)
        if fired || fingers.isEmpty || now - lastPaint > 0.045 || wasTracking != (swipe.phase == .tracking) {
            lastPaint = now
            status = "Connected · \(points.count) active · \(swipe.phase.rawValue)"
            if swipe.movement.count == 2 {
                movement = swipe.movement.enumerated().map { index, p in
                    String(format: "F%d   X %+.0f%%   Y %+.0f%%", index+1, 100*p.x, 100*p.y)
                }.joined(separator: "     ")
            }
        }
        guard fired else { return }
        count += 1
        result = enabled ? "Requested Mission Control" : "Swipe detected"
        guard enabled else { return }
        let url = URL(fileURLWithPath: "/System/Applications/Mission Control.app")
        NSWorkspace.shared.openApplication(at: url, configuration: .init()) { _, error in
            if let message = error?.localizedDescription {
                Task { @MainActor in self.result = message }
            }
        }
    }
}

@main @MainActor
final class Liftlet: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private let model = SwipeModel()
    private var item: NSStatusItem!
    private var window: NSWindow!
    private var statusCheck: Task<Void, Never>?

    static func main() {
        let app = NSApplication.shared
        let delegate = Liftlet()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let host = NSHostingController(rootView: Panel(model: model))
        host.sizingOptions = []
        window = NSWindow(contentRect: NSRect(origin: .zero, size: Panel.size),
                          styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        window.contentViewController = host
        window.setFrame(NSRect(origin: .zero, size: Panel.size), display: false)
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.appearance = model.appearance.windowAppearance
        window.title = "Liftlet"
        window.delegate = self
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        model.settingsWindow = window
        model.applyWindowLevel()
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(frontAppChanged(_:)),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)
        window.center()
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let icon = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.set()
            for (x,y) in [(CGFloat(8),CGFloat(11)), (14,14)] {
                let trail = NSBezierPath()
                trail.move(to: NSPoint(x:x-6, y:y-10))
                trail.curve(to:NSPoint(x:x, y:y-1), controlPoint1:NSPoint(x:x-2,y:y-7), controlPoint2:NSPoint(x:x,y:y-4))
                trail.lineWidth = 2
                trail.lineCapStyle = .round
                trail.stroke()
                NSBezierPath(ovalIn:NSRect(x:x-2.1, y:y-2.1, width:4.2, height:4.2)).fill()
            }
            return true
        }
        icon.isTemplate = true
        icon.accessibilityDescription = "Liftlet"
        item.button?.image = icon
        item.button?.toolTip = "Liftlet"
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        menuNeedsUpdate(menu)
        model.mouse.start()
        let defaults = UserDefaults.standard
        if !defaults.bool(forKey: "introduced") {
            // Existing installations already chose a mode. Keep them silent.
            if defaults.object(forKey: "live") == nil { show() }
            defaults.set(true, forKey: "introduced")
        }
    }

    @objc private func frontAppChanged(_ notification: Notification) {
        guard window.isVisible, model.alwaysOnTop, window.level == .normal,
              let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              app.bundleIdentifier != "com.apple.systempreferences" else { return }
        model.applyWindowLevel()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        model.checkScrollStatus()
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector, _ key: String = "") -> NSMenuItem {
            let entry = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            entry.target = self
            return entry
        }
        let summary = model.paused ? "Swipes paused" : !model.connected ? "Waiting for Magic Mouse"
            : (model.enabled ? "Mission Control enabled" : "Preview mode")
        menu.addItem(withTitle: summary, action: nil, keyEquivalent: "")
        if let reason = model.scrollStatus.explanation {
            menu.addItem(withTitle: reason, action: nil, keyEquivalent: "")
        }
        menu.addItem(.separator())
        _ = add("Liftlet Settings…", #selector(show), ",")
        add("Open Mission Control", #selector(toggle)).state = model.enabled ? .on : .off
        if model.enabled {
            _ = add(model.paused ? "Resume Swipes" : "Pause for 5 Minutes", #selector(togglePause))
            if !model.paused {
                let title = model.scrollStatus.explanation == nil ? "Prevent Scrolling" : "Set Up Scroll Prevention…"
                add(title, #selector(toggleScroll)).state = model.scrollStatus == .active ? .on : .off
            }
        }
        let distance = NSMenu(title: "Swipe Distance")
        for setting in Sensitivity.allCases {
            let entry = distance.addItem(withTitle: setting.label, action: #selector(selectDistance(_:)), keyEquivalent: "")
            entry.target = self
            entry.tag = setting.rawValue
            entry.state = model.sensitivity == setting ? .on : .off
        }
        menu.addItem(withTitle: "Swipe Distance", action: nil, keyEquivalent: "").submenu = distance
        menu.addItem(.separator())
        _ = add("Quit Liftlet", #selector(quit), "q")
    }

    @objc func togglePause() { model.setPaused(!model.paused) }
    @objc func toggleScroll() {
        if model.scrollStatus.explanation == nil { model.preventScroll.toggle() }
        if model.scrollStatus.explanation != nil { show() }
    }

    @objc func selectDistance(_ sender: NSMenuItem) {
        if let value = Sensitivity(rawValue: sender.tag) { model.sensitivity = value }
    }
    @objc func toggle() { model.enabled.toggle() }
    func applicationDidBecomeActive(_ notification: Notification) {
        model.applyWindowLevel()
        model.loginStatus = SMAppService.mainApp.status
        model.refreshScrollFilter()
    }
    private func installMainMenu() {
        let bar = NSMenu()
        let appMenu = NSMenu(title: "Liftlet")
        bar.addItem(withTitle: "Liftlet", action: nil, keyEquivalent: "").submenu = appMenu
        appMenu.addItem(withTitle: "Hide Liftlet", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Liftlet", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let file = NSMenu(title: "File")
        bar.addItem(withTitle: "File", action: nil, keyEquivalent: "").submenu = file
        file.addItem(withTitle: "Close Settings", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        NSApp.mainMenu = bar
    }

    @objc func show() {
        // Keep login launches silent. Only an open Settings window belongs in
        // the Dock and Command-Tab, including when another app has focus.
        if NSApp.activationPolicy() != .regular {
            NSApp.setActivationPolicy(.regular)
            installMainMenu()
        }
        model.applyWindowLevel()
        model.loginStatus = SMAppService.mainApp.status
        model.refreshScrollFilter()
        NSApp.unhide(nil)
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        statusCheck?.cancel()
        statusCheck = Task { [weak window, weak model] in
            while window?.isVisible == true {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                model?.checkScrollStatus()
            }
        }
    }
    func windowWillClose(_ notification: Notification) {
        statusCheck?.cancel()
        statusCheck = nil
        model.resetPreview()
        NSApp.setActivationPolicy(.accessory)
    }

    @objc func quit() { NSApp.terminate(nil) }
    func applicationWillTerminate(_ notification: Notification) { model.stop() }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return true
    }
}
