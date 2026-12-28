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
        let status = ScrollStatus.resolve(requested: enabled && preventScroll,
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
        guard enabled, preventScroll else { return }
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
        scrollTap.stop()
        mouse.stop()
    }

    @Published var enabled = UserDefaults.standard.bool(forKey: "live") {
        didSet {
            swipe = Swipe(sensitivity)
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

    init() {
        modeChanged()
        swipe = Swipe(sensitivity)
        mouse.onConnection = { [weak self] connected in
            guard let self else { return }
            swipe = Swipe(sensitivity)
            self.connected = connected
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
        scrollTap.filter = SwipeScrollFilter()
        refreshScrollFilter()
        result = enabled ? "Ready for a swipe" : "Try a swipe to test detection"
        movement = "Waiting for two fingers"
        excluded = 0
        count = 0
    }

    private func receive(_ fingers: [Finger], _ filtered: Int) {
        let now = ProcessInfo.processInfo.systemUptime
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

struct Panel: View {
    @ObservedObject var model: SwipeModel
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Liftlet").font(.title2.bold())
                    HStack(spacing: 6) {
                        Circle().fill(model.connected ? Color.green : .orange).frame(width: 7,height: 7)
                        Text(model.connected ? "Magic Mouse connected" : "Waiting for Magic Mouse")
                            .foregroundStyle(.secondary)
                    }.font(.callout)
                }
                Spacer()
                Text("v" + (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev")).font(.caption).foregroundStyle(.secondary)
            }.padding(.horizontal, 22).padding(.top, 14)
            Form {
                Section {
                    Toggle("Open Mission Control", isOn: $model.enabled)
                    if model.enabled {
                        Toggle("Prevent scrolling during swipes", isOn: Binding(
                            get: { model.scrollStatus == .active },
                            set: { model.preventScroll = $0 }))
                            .disabled(model.scrollStatus.explanation != nil)
                            .id(model.scrollStatus)
                        if let reason = model.scrollStatus.explanation {
                            VStack(alignment: .leading, spacing: 7) {
                                Label(reason, systemImage: "exclamationmark.triangle.fill")
                                    .font(.callout.weight(.semibold))
                                    .foregroundStyle(.primary, .orange)
                                if model.scrollStatus == .needsAccess {
                                    Text(model.permissionInstructions)
                                        .font(.callout).foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                    if model.settingsError {
                                        Text("Couldn’t open System Settings. Open it from the Apple menu.")
                                            .foregroundStyle(.red)
                                    }
                                }
                                if model.retryFailed {
                                    Text("Still off. If Liftlet is already allowed, quit and reopen it. After an update, you may need to remove its old entry and add this copy from Applications.")
                                        .font(.callout).fixedSize(horizontal: false, vertical: true)
                                }
                                HStack {
                                    if model.scrollStatus == .needsAccess || model.scrollStatus == .failed {
                                        Button("Open Privacy Settings…") { model.openAccessibilitySettings() }
                                        Button("Retry") { model.retryScrollFilter() }
                                    }
                                    Button("Cancel") { model.preventScroll = false }
                                        .accessibilityLabel("Cancel scroll prevention setup")
                                }.buttonStyle(.bordered)
                            }.padding(.vertical, 3)
                        }
                    } else {
                        Label(model.count == 0 ? "Preview · Try a two-finger swipe" : "Detected · \(model.count) " + (model.count == 1 ? "swipe" : "swipes"),
                              systemImage: model.count == 0 ? "hand.draw" : "checkmark.circle.fill")
                            .foregroundStyle(model.count == 0 ? Color.secondary : Color.green)
                            .accessibilityLabel("Preview, \(model.count) swipes detected")
                    }
                } header: {
                    Text("Two-finger swipe")
                } footer: {
                    Text(model.enabled ? "Swipe \(model.reversed ? "toward your wrist" : "toward the front of the mouse") to open Mission Control." : "Test a swipe here, then turn on Open Mission Control when ready.")
                }
                Section {
                    Picker("Swipe distance", selection: $model.sensitivity) {
                        ForEach(Sensitivity.allCases, id: \.self) { setting in
                            Text(setting.label).tag(setting)
                        }
                    }.pickerStyle(.segmented).fixedSize()
                    Toggle("Reverse direction", isOn: $model.reversed)
                } footer: {
                    Text("Both fingers must travel \(model.sensitivity.rawValue)% of the touch surface. Try Light for shorter swipes or Firm to prevent accidental triggers.")
                }
                Section {
                    Toggle("Always on Top", isOn: $model.alwaysOnTop)
                        .help("Keep Liftlet Settings above ordinary windows.")
                    Toggle("Launch at login", isOn: Binding(
                        get: { model.loginStatus == .enabled || model.loginStatus == .requiresApproval },
                        set: { model.setLogin($0) }))
                    if model.loginStatus == .requiresApproval {
                        Button("Approve in Login Items…") { SMAppService.openSystemSettingsLoginItems() }
                    }
                    if let message = model.loginError { Text(message).foregroundStyle(.red) }
                }
                Section {
                    DisclosureGroup("Diagnostics") {
                        HStack {
                            Text("\(model.count) " + (model.count == 1 ? "swipe" : "swipes")).bold()
                            Spacer()
                            Button("Reset count") { model.modeChanged() }
                        }
                        Text(model.result)
                        Text(model.status)
                        Text(model.movement).font(.system(.callout, design: .monospaced))
                        Text("Peak contacts flagged as palms · \(model.excluded)").foregroundStyle(.secondary)
                    }
                }
            }.formStyle(.grouped).toggleStyle(.switch)
            Divider()
            HStack {
                Button("Quit Liftlet") { NSApp.terminate(nil) }
                Spacer()
                Button("Done") { NSApp.keyWindow?.close() }.keyboardShortcut(.defaultAction)
            }.padding(16)
        }.frame(width: 480, height: 650)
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
        window = NSWindow(contentViewController: NSHostingController(rootView: Panel(model: model)))
        window.styleMask = [.titled, .closable]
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
            NSColor.black.setStroke()
            for y: CGFloat in [3, 9] {
                let path = NSBezierPath()
                path.move(to: NSPoint(x: 3, y: y))
                path.line(to: NSPoint(x: 9, y: y + 5))
                path.line(to: NSPoint(x: 15, y: y))
                path.lineCapStyle = .round
                path.lineJoinStyle = .round
                path.lineWidth = 2
                path.stroke()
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
        let summary = !model.connected ? "Waiting for Magic Mouse" : (model.enabled ? "Mission Control enabled" : "Preview mode")
        menu.addItem(withTitle: summary, action: nil, keyEquivalent: "")
        if let reason = model.scrollStatus.explanation {
            menu.addItem(withTitle: reason, action: nil, keyEquivalent: "")
        }
        menu.addItem(.separator())
        _ = add("Liftlet Settings…", #selector(show), ",")
        add("Enable swipe", #selector(toggle)).state = model.enabled ? .on : .off
        menu.addItem(.separator())
        for setting in Sensitivity.allCases {
            let entry = add("\(setting.label) swipe · \(setting.rawValue)%", #selector(selectDistance(_:)))
            entry.tag = setting.rawValue
            entry.state = model.sensitivity == setting ? .on : .off
        }
        menu.addItem(.separator())
        _ = add("Quit Liftlet", #selector(quit), "q")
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
        NSApp.setActivationPolicy(.accessory)
    }

    @objc func quit() { NSApp.terminate(nil) }
    func applicationWillTerminate(_ notification: Notification) { model.stop() }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return true
    }
}
