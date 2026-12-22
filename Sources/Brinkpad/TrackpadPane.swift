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
                Text("Slide one finger along an edge, or press a corner. Hold ⌥ for finer control.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            CornerSection(store: store)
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

/// Sets for all four corners at once; single corners are changed in the picture.
private struct CornerSection: View {
    @ObservedObject var store: PreferencesStore

    private enum Choice: Hashable { case off, set(CornerSet), custom }

    private var choice: Binding<Choice> {
        Binding {
            if let set = store.value.cornerSet { return .set(set) }
            return store.value.corners.isEmpty ? .off : .custom
        } set: { choice in
            switch choice {
            case .off: store.value.use(nil)
            case .set(let set):
                store.value.use(set)
                if needsKeyAccess { ItemRunner.requestKeyAccess() }
            case .custom: break
            }
        }
    }

    private var pressesKeys: Bool { store.value.corners.values.contains { ItemRunner.pressesKeys($0.kind) } }
    private var needsKeyAccess: Bool { pressesKeys && !ItemRunner.canPressKeys }

    var body: some View {
        Section {
            Picker(selection: choice) {
                Text("Off").tag(Choice.off)
                Text("Video Calls").tag(Choice.set(.calls))
                Text("Music").tag(Choice.set(.music))
                if choice.wrappedValue == .custom { Text("Custom").tag(Choice.custom) }
            } label: {
                RowLabel(title: "Corners", detail: detail, symbol: symbol, color: .red)
            }
            if !store.value.corners.isEmpty {
                Picker("React to", selection: $store.value.cornerPress) {
                    Text("Press").tag(true)
                    Text("Light Touch").tag(false)
                }
                .pickerStyle(.segmented)
                Slider(value: $store.value.cornerSize, in: 8...20, step: 1) {
                    Text("Corner size")
                } minimumValueLabel: {
                    Text("Small")
                } maximumValueLabel: {
                    Text("Large")
                }
            }
        } footer: {
            if pressesKeys {
                Text("The microphone works in every app. The rest works in Teams, Zoom and Google Meet, as far as they allow it, while they are in front. It needs Accessibility access.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var symbol: String {
        store.value.cornerSet == .music ? "music.note" : store.value.cornerSet == .calls ? "video.fill" : "rectangle.dashed"
    }

    private var detail: LocalizedStringKey {
        switch choice.wrappedValue {
        case .off: return "Mute yourself in a call or skip a song without leaving your work."
        case .set(.calls): return "Microphone, camera, raise hand and blurred background."
        case .set(.music): return "Previous and next track, play or pause, and mute."
        case .custom: return "Click a corner in the picture to change it."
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
    @State private var shortcuts: [String] = []
    @State private var sheet: ItemSheet?
    @State private var sheetCorner = PadCorner.topLeft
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
                    .padding(max(6, (store.value.cornerSize * width / preview.pad.width - 28) / 2))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: corner.alignment)
            }
        }
        .frame(width: width, height: height)
        .task { shortcuts = await ItemRunner.shortcutNames() }
        .itemSheet($sheet) { set($0, at: sheetCorner) }
    }

    private func cornerMenu(_ corner: PadCorner) -> some View {
        let item = store.value.corners[corner]
        return Menu {
            Text(verbatim: corner.title)
            Button("Nothing") { store.value.corners[corner] = nil }
            ItemMenu(shortcuts: shortcuts, sheet: Binding { nil } set: { sheet = $0; sheetCorner = corner }) {
                set($0, at: corner)
            }
        } label: {
            CornerIcon(item: item)
        }
        .buttonStyle(.plain)
        .fixedSize()
        .help(Text(verbatim: "\(corner.title): \(item.map(ItemRunner.title) ?? String(localized: "Nothing"))"))
        .accessibilityLabel(corner.title)
        .accessibilityValue(item.map(ItemRunner.title) ?? String(localized: "Nothing"))
    }

    private func set(_ kind: StripItem.Kind, at corner: PadCorner) {
        store.value.corners[corner] = StripItem(kind: kind)
        if ItemRunner.pressesKeys(kind), !ItemRunner.canPressKeys { ItemRunner.requestKeyAccess() }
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

/// What a corner does, or a plus when it is free.
private struct CornerIcon: View {
    let item: StripItem?

    var body: some View {
        Group {
            switch item.map(ItemRunner.icon) {
            case .image(let image)?: Image(nsImage: image).resizable().frame(width: 28, height: 28)
            case .symbol(let name)?: symbol(name).foregroundStyle(.white).background(color.gradient, in: .circle)
            case .keys?: symbol("command").foregroundStyle(.white).background(Color.indigo.gradient, in: .circle)
            case nil: symbol("plus").foregroundStyle(.tertiary).background(.primary.opacity(0.06), in: .circle)
            }
        }
        .frame(width: 28, height: 28)
        .contentShape(.circle)
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: 11, weight: .semibold)).frame(width: 28, height: 28)
    }

    private var color: Color {
        switch item?.kind {
        case .system(.microphone): return .red
        case .system(.camera): return .green
        case .system(.background), .system(.shareScreen): return .blue
        case .system(.raiseHand): return .orange
        case .system(.leaveCall): return .red
        case .system(.playPause), .system(.nextTrack), .system(.previousTrack), .system(.mute): return .pink
        default: return .gray
        }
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
            let corner = preferences.cornerSize * scale
            let gap = max(preferences.corners.isEmpty ? 40 : corner + 4, strip + 6), pad = 4.0
            for place in preferences.corners.keys {
                let zone = CGRect(
                    x: place.edges.side == .left ? 0 : size.width - corner,
                    y: place.edges.end == .top ? 0 : size.height - corner, width: corner, height: corner)
                let isTouched = preview.touches.contains { preview.pad.corner(of: $0, size: preferences.cornerSize) == place }
                inside.fill(
                    Path(roundedRect: zone, cornerRadius: 14, style: .continuous),
                    with: .color(isTouched ? .accentColor.opacity(0.45) : .primary.opacity(0.07)))
            }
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
