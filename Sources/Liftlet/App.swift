import SwiftUI
import ServiceManagement
import SwipeCore

@MainActor
final class SwipeModel: ObservableObject {
    let mouse = Mouse()
    private var swipe = Swipe()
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
            status = connected ? "Waiting for a touch" : "Mouse disconnected"
            movement = "Waiting for a pair of fingers"
            excluded = 0
        }
        mouse.onFrame = { [weak self] fingers, filtered in
            self?.receive(fingers, filtered)
        }
    }

    func modeChanged() {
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
                    if !model.enabled {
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
        }.frame(width: 480, height: 600)
    }
}

@main @MainActor
final class Liftlet: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let model = SwipeModel()
    private var item: NSStatusItem!
    private var window: NSWindow!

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
        window.isReleasedWhenClosed = false
        window.level = .normal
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

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector, _ key: String = "") -> NSMenuItem {
            let entry = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            entry.target = self
            return entry
        }
        let summary = !model.connected ? "Waiting for Magic Mouse" : (model.enabled ? "Mission Control enabled" : "Preview mode")
        menu.addItem(withTitle: summary, action: nil, keyEquivalent: "")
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
        model.loginStatus = SMAppService.mainApp.status
    }
    @objc func show() {
        model.loginStatus = SMAppService.mainApp.status
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }
    @objc func quit() { NSApp.terminate(nil) }
    func applicationWillTerminate(_ notification: Notification) { model.mouse.stop() }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return true
    }
}
