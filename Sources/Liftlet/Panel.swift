import SwiftUI
import ServiceManagement
import SwipeCore

enum Appearance: String, CaseIterable {
    case auto = "Auto", light = "Light", dark = "Dark"

    var windowAppearance: NSAppearance? {
        switch self {
        case .auto: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

extension Color {
    init(hex: Int) {
        self.init(red: Double(hex >> 16 & 255) / 255,
                  green: Double(hex >> 8 & 255) / 255,
                  blue: Double(hex & 255) / 255)
    }
}

private struct Palette {
    let dark: Bool
    var surface: Color { Color(hex: dark ? 0x070d24 : 0xfcfdff) }
    var ink: Color { Color(hex: dark ? 0xf6f8ff : 0x0b1431) }
    var secondary: Color { Color(hex: dark ? 0xa5b8de : 0x475a7d) }
    var icon: Color { Color(hex: dark ? 0x54f7ef : 0x007867) }
    var accent: Color { Color(hex: dark ? 0x54f9b9 : 0x007b68) }
    var highlight: Color { dark ? Color(hex: 0x031729) : .white }
    var track: Color { Color(hex: dark ? 0x20283f : 0xe7ebf3) }
    var line: Color { secondary.opacity(dark ? 0.26 : 0.22) }
}

private struct Segments<Value: Hashable>: View {
    let title: String
    let values: [Value]
    @Binding var selection: Value
    let label: (Value) -> String
    @Environment(\.colorScheme) var scheme
    var body: some View {
        let palette = Palette(dark: scheme == .dark)
        HStack(spacing: 0) {
            ForEach(values, id: \.self) { value in
                let selected = selection == value
                Button {
                    selection = value
                } label: {
                    Text(label(value))
                        .font(.system(size: 12.5, weight: selected ? .semibold : .medium))
                        .foregroundStyle(selected ? palette.highlight : palette.ink)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(selected ? palette.accent : .clear, in: RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(1.5)
        .frame(width: 204, height: 26)
        .background(palette.track, in: RoundedRectangle(cornerRadius: 7))
        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(palette.line, lineWidth: 0.75))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}

private struct GlowSwitch: ToggleStyle {
    let palette: Palette
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let on = configuration.isOn
        Button { configuration.isOn.toggle() } label: {
            Capsule()
                .fill(on ? palette.accent : Color(hex: palette.dark ? 0x434e65 : 0xc3cbd7))
                .overlay(alignment: on ? .trailing : .leading) {
                    Circle().fill(.white).padding(2)
                        .shadow(color: .black.opacity(0.18), radius: 1.5, y: 1)
                }
                .frame(width: 43, height: 23)
                .opacity(enabled ? 1 : 0.45)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.13), value: on)
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch)
        }
    }
}

struct Panel: View {
    static let size = CGSize(width: 482, height: 658)
    @ObservedObject var model: SwipeModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var colors: Palette { Palette(dark: scheme == .dark) }

    private var header: some View {
        ZStack(alignment: .leading) {
            RadialGradient(colors: [Color(hex: colors.dark ? 0x1745a4 : 0x93fff0).opacity(0.45), .clear],
                           center: UnitPoint(x:0.72,y:0.57), startRadius: 0, endRadius: 190)
            MouseArtwork(preview: model.preview, reversed: model.reversed, dark: colors.dark, connected: model.connected)
                .animation(reduceMotion ? nil : .easeOut(duration: model.preview.count == 0 ? 0.24 : 0.06),
                           value: model.preview)
            HStack(spacing: 7) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 94, height: 94)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Liftlet").font(.system(size: 36, weight: .bold))
                    HStack(spacing: 7) {
                        Circle().fill(model.connected ? colors.accent : .orange).frame(width: 8, height: 8)
                        Text(model.connected ? "Magic Mouse connected" : "Waiting for Magic Mouse")
                            .font(.system(size: 13, weight: .medium))
                    }.padding(.leading, 2)
                }.padding(.bottom, 7)
            }.padding(.leading, 13).offset(y: 8)
        }
        .frame(width: 482, height: 174)
        .clipped()
    }

    private func separator(_ strong: Bool = false) -> some View {
        Rectangle().fill(strong ? colors.secondary.opacity(0.48) : colors.line).frame(height: 1)
    }

    private func heading(_ title: String) -> some View {
        Text(title).font(.system(size: 15, weight: .bold)).foregroundStyle(colors.secondary)
            .frame(maxWidth: .infinity, alignment: .leading).frame(height: 34)
            .accessibilityAddTraits(.isHeader)
    }

    private func row<Control: View>(_ symbol: String, _ title: String,
                                    @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.system(size: 19, weight: .medium))
                .foregroundStyle(colors.icon).frame(width: 26).accessibilityHidden(true)
            Text(title).accessibilityHidden(true)
            Spacer(minLength: 4)
            control()
        }.frame(height: 39)
    }

    private func toggle(_ symbol: String, _ title: String, _ value: Binding<Bool>) -> some View {
        row(symbol, title) {
            Toggle(title, isOn: value).toggleStyle(GlowSwitch(palette: colors))
                .accessibilityLabel(title)
        }
    }

    @ViewBuilder
    private var permission: some View {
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
    }

    private var gesture: some View {
        VStack(spacing: 0) {
            heading("Gesture")
            toggle("macwindow.on.rectangle", "Open Mission Control", $model.enabled)
            separator()
            if model.paused {
                HStack {
                    Label("Swipes paused", systemImage: "pause.circle")
                    Spacer()
                    Button("Resume Swipes") { model.setPaused(false) }
                }.frame(height: 39)
            } else if model.enabled {
                toggle("hand.raised", "Prevent scrolling during swipes", Binding(
                    get: { model.scrollStatus == .active }, set: { model.preventScroll = $0 }))
                    .disabled(model.scrollStatus.explanation != nil)
                    .id(model.scrollStatus)
                permission
            } else {
                Label(model.count == 0 ? "Preview · Try a two-finger swipe" : "Detected · \(model.count) " + (model.count == 1 ? "swipe" : "swipes"),
                      systemImage: model.count == 0 ? "hand.draw" : "checkmark.circle.fill")
                    .foregroundStyle(model.count == 0 ? colors.secondary : colors.icon)
                    .font(.callout).frame(maxWidth: .infinity, alignment: .leading).frame(height: 39)
            }
            separator()
            row("slider.horizontal.3", "Swipe distance") {
                Segments(title: "Swipe distance", values: Sensitivity.allCases, selection: $model.sensitivity, label: { $0.label })
            }.help("Light for shorter swipes, Firm for fewer accidental triggers.")
            separator()
            toggle("arrow.counterclockwise", "Reverse direction", $model.reversed)
                .help(model.reversed ? "Swipe toward your wrist." : "Swipe toward the front of the mouse.")
        }
    }

    private var preferences: some View {
        VStack(spacing: 0) {
            heading("App")
            row("sun.max", "Appearance") {
                Segments(title: "Appearance", values: Appearance.allCases, selection: $model.appearance, label: { $0.rawValue })
            }.help("Auto follows the appearance set in macOS.")
            separator()
            toggle("square.2.layers.3d", "Always on Top", $model.alwaysOnTop)
                .help("Keep Liftlet Settings above ordinary windows.")
            separator()
            toggle("power", "Launch at login", Binding(
                get: { model.loginStatus == .enabled || model.loginStatus == .requiresApproval },
                set: { model.setLogin($0) }))
            if model.loginStatus == .requiresApproval {
                Button("Approve in Login Items…") { SMAppService.openSystemSettingsLoginItems() }
            }
            if let message = model.loginError { Text(message).foregroundStyle(.red) }
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                model.diagnostics.toggle()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: model.diagnostics ? "chevron.down" : "chevron.right")
                        .font(.system(size: 12,weight: .bold)).frame(width: 16)
                    Text("Diagnostics")
                    Spacer()
                }.frame(height: 45).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityValue(model.diagnostics ? "Expanded" : "Collapsed")
            if model.diagnostics {
                HStack {
                    Text("Swipes · \(model.count)").bold()
                    Button("Reset count") { model.modeChanged() }
                    Spacer()
                    Text("Liftlet " + (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"))
                }
                Text(model.paused ? "Swipes paused" : model.result)
                Text(model.status)
                Text("Distance per finger · \(model.sensitivity.rawValue)%")
                Text(model.movement).font(.system(.callout, design: .monospaced))
                Text("Peak contacts flagged as palms · \(model.excluded)").foregroundStyle(colors.secondary)
                    .padding(.bottom, 12)
            }
        }.id("details")
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            separator(true).padding(.horizontal, 21)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        gesture
                        separator(true).padding(.top, 8)
                        preferences
                        separator(true).padding(.top, 8)
                        details
                    }.padding(.horizontal, 21)
                }.scrollBounceBehavior(.basedOnSize)
                .onChange(of: model.diagnostics) { _, open in
                    if open { proxy.scrollTo("details", anchor: .bottom) }
                }
            }
            separator(true).padding(.horizontal, 21)
            HStack {
                Button("Quit Liftlet") { NSApp.terminate(nil) }.buttonStyle(.plain)
                Spacer()
                Button {
                    model.settingsWindow?.close()
                } label: {
                    Text("Done").fontWeight(.semibold).foregroundStyle(colors.highlight)
                        .frame(width: 76, height: 31)
                        .background(colors.accent, in: RoundedRectangle(cornerRadius: 9))
                }.buttonStyle(.plain).keyboardShortcut(.defaultAction)
            }.padding(.horizontal, 21).frame(height: 69)
        }
        .font(.system(size: 15, weight: .regular))
        .foregroundStyle(colors.ink)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(colors.surface)
        .ignoresSafeArea()
    }
}
