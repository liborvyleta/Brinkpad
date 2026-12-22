import BrinkpadCore
import SwiftUI

struct TrackpadPane: View {
    @ObservedObject var store: PreferencesStore
    @ObservedObject var preview: TouchPreview

    var body: some View {
        Form {
            if !store.value.setupDismissed { SetupSection(store: store) }
            Section {
                PadEditor(store: store, preview: preview)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            } footer: {
                Text("Slide one finger along an edge, or tap a corner. Hold ⌥ for finer control.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Section {
                Picker(selection: microphoneCorner) {
                    Text("Off").tag(PadCorner?.none)
                    Divider()
                    ForEach(PadCorner.allCases, id: \.self) { Text(verbatim: $0.title).tag(PadCorner?.some($0)) }
                } label: {
                    RowLabel(
                        title: "Mute the microphone with a corner",
                        detail: "For FaceTime and online meetings. One tap turns it off in every app, another one turns it back on.",
                        symbol: "mic.slash.fill", color: .red)
                }
            }
            Section("Feel") {
                Slider(value: $store.value.sensitivity, in: 0.5...2, step: 0.25) {
                    Text("Sensitivity")
                } minimumValueLabel: {
                    Text("Slow")
                } maximumValueLabel: {
                    Text("Fast")
                }
                Slider(value: $store.value.edgeWidth, in: 3...12, step: 1) {
                    Text("Edge width")
                } minimumValueLabel: {
                    Text("Narrow")
                } maximumValueLabel: {
                    Text("Wide")
                }
                Toggle("Move in steps, like the keys", isOn: $store.value.steps)
                Toggle("Haptic feedback", isOn: $store.value.haptics)
                Toggle("Ignore the edges while typing", isOn: $store.value.ignoreWhileTyping)
            }
        }
        .formStyle(.grouped)
    }
}

private extension TrackpadPane {
    var microphoneCorner: Binding<PadCorner?> {
        Binding {
            PadCorner.allCases.first { store.value.corners[$0] == .microphone }
        } set: { corner in
            var corners = store.value.corners.filter { $0.value != .microphone }
            if let corner { corners[corner] = .microphone }
            store.value.corners = corners
        }
    }
}

/// Shown until Brinkpad opens at login or the hint is closed.
private struct SetupSection: View {
    @ObservedObject var store: PreferencesStore
    @State private var opensAtLogin = LoginItem.isOn

    var body: some View {
        if !opensAtLogin {
            Section {
                HStack(spacing: 12) {
                    Tile(symbol: "power", color: .green, size: 30)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Open at login")
                        Text("Brinkpad is ready whenever you start your Mac.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Hide") { store.value.setupDismissed = true }
                    Button("Turn On") { opensAtLogin = LoginItem.set(true) }
                        .buttonStyle(.borderedProminent)
                }
            }
        }
    }
}

/// The trackpad with a menu at each edge and the fingers that touch it.
private struct PadEditor: View {
    @ObservedObject var store: PreferencesStore
    @ObservedObject var preview: TouchPreview

    private let width = 460.0

    var body: some View {
        let height = width * preview.pad.height / preview.pad.width
        let inset = store.value.edgeWidth * width / preview.pad.width + 10
        ZStack {
            PadPicture(preferences: store.value, preview: preview)
            menu(.top).padding(.top, inset).frame(maxHeight: .infinity, alignment: .top)
            menu(.bottom).padding(.bottom, inset).frame(maxHeight: .infinity, alignment: .bottom)
            menu(.left).padding(.leading, inset).frame(maxWidth: .infinity, alignment: .leading)
            menu(.right).padding(.trailing, inset).frame(maxWidth: .infinity, alignment: .trailing)
            ForEach(PadCorner.allCases, id: \.self) { corner in
                cornerMenu(corner)
                    .padding(8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: corner.alignment)
            }
        }
        .frame(width: width, height: height)
    }

    private func cornerMenu(_ corner: PadCorner) -> some View {
        let action = store.value.corners[corner]
        return Menu {
            Picker(corner.title, selection: $store.value.corners[corner]) {
                Text("Nothing").tag(SystemAction?.none)
                ForEach(SystemAction.allCases, id: \.self) { action in
                    Label(ItemRunner.title(action), systemImage: ItemRunner.symbol(action)).tag(SystemAction?.some(action))
                }
            }
            .pickerStyle(.inline)
        } label: {
            Image(systemName: action.map(ItemRunner.symbol) ?? "plus")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(action == nil ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.white))
                .frame(width: 26, height: 26)
                .background(
                    action == nil ? AnyShapeStyle(.primary.opacity(0.06))
                        : AnyShapeStyle((action == .microphone ? Color.red : .gray).gradient),
                    in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .fixedSize()
        .help(Text(verbatim: corner.title))
        .accessibilityLabel(corner.title)
        .accessibilityValue(action.map(ItemRunner.title) ?? String(localized: "Nothing"))
    }

    private func menu(_ edge: PadEdge) -> some View {
        let action = store.value[edge]
        return Menu {
            Picker(edge.title, selection: $store.value[edge]) {
                ForEach(EdgeAction.allCases, id: \.self) { action in
                    Label(action.title, systemImage: action.symbol()).tag(action)
                }
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: 7) {
                Tile(symbol: action.symbol(), color: action.color, size: 22)
                Text(verbatim: action.title)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.leading, 5)
            .padding(.trailing, 9)
            .padding(.vertical, 5)
            .background(.background, in: .capsule)
            .overlay(Capsule().strokeBorder(.primary.opacity(0.12)))
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityLabel(edge.title)
        .accessibilityValue(action.title)
    }
}

private struct PadPicture: View {
    let preferences: Preferences
    @ObservedObject var preview: TouchPreview

    var body: some View {
        Canvas { context, size in
            let scale = size.width / preview.pad.width
            let shape = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 20, style: .continuous)
            context.fill(shape, with: .linearGradient(
                Gradient(colors: [.primary.opacity(0.04), .primary.opacity(0.09)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))

            var inside = context
            inside.clip(to: shape)
            let strip = preferences.edgeWidth * scale
            // Bars stop short of the corners, which have their own buttons.
            let gap = max(40, strip + 6), pad = 4.0
            for edge in PadEdge.allCases where preferences[edge] != .none {
                let zone: CGRect
                switch edge {
                case .left: zone = CGRect(x: pad, y: gap, width: strip - pad, height: size.height - 2 * gap)
                case .right: zone = CGRect(x: size.width - strip, y: gap, width: strip - pad, height: size.height - 2 * gap)
                case .top: zone = CGRect(x: gap, y: pad, width: size.width - 2 * gap, height: strip - pad)
                case .bottom: zone = CGRect(x: gap, y: size.height - strip, width: size.width - 2 * gap, height: strip - pad)
                }
                let touched = preview.touches.contains { preview.pad.inset(of: $0, from: edge) <= preferences.edgeWidth }
                let bar = Path(roundedRect: zone, cornerRadius: min(zone.width, zone.height) / 2, style: .continuous)
                inside.fill(bar, with: .color(preferences[edge].color.opacity(touched ? 1 : 0.55)))
            }
            context.stroke(shape, with: .color(.primary.opacity(0.2)), lineWidth: 1)

            for touch in preview.touches {
                let center = CGPoint(x: touch.x * scale, y: size.height - touch.y * scale)
                let radius = max(4, touch.diameter / 2) * scale
                let dot = Path(ellipseIn: CGRect(
                    x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
                inside.fill(dot, with: .color(.accentColor.opacity(0.75)))
                inside.stroke(dot, with: .color(.white.opacity(0.8)), lineWidth: 1.5)
            }
        }
        .accessibilityHidden(true)
    }
}
