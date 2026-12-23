import SwiftUI

enum SettingsPane: CaseIterable, Identifiable {
    case trackpad, strip, general, about

    var id: Self { self }

    var title: String {
        switch self {
        case .trackpad: return String(localized: "Trackpad")
        case .strip: return String(localized: "Strip")
        case .general: return String(localized: "General")
        case .about: return String(localized: "About")
        }
    }

    var symbol: String {
        switch self {
        case .trackpad: return "rectangle.inset.filled"
        case .strip: return "square.grid.3x1.below.line.grid.1x2.fill"
        case .general: return "gearshape.fill"
        case .about: return "info"
        }
    }

    var color: Color {
        switch self {
        case .trackpad: return .blue
        case .strip: return .indigo
        case .general, .about: return .gray
        }
    }
}

struct SettingsView: View {
    @ObservedObject var store: PreferencesStore
    let preview: TouchPreview
    @ObservedObject var status: AppStatus
    @State var pane = SettingsPane.trackpad

    var body: some View {
        NavigationSplitView {
            Sidebar(status: status, pane: $pane)
                // The split view only respects a width that its content insists on.
                .frame(width: 210)
                .toolbar(removing: .sidebarToggle)
                .navigationSplitViewColumnWidth(210)
        } detail: {
            Group {
                switch pane {
                case .trackpad: TrackpadPane(store: store, preview: preview)
                case .strip: StripPane(store: store)
                case .general: GeneralPane(store: store)
                case .about: AboutPane()
                }
            }
            .navigationTitle(Text(verbatim: pane.title))
        }
        .frame(width: 800, height: 670)
    }
}

/// The main switch and the panes. Quiet highlights keep the coloured icons readable,
/// which the accent colour of a standard list does not.
private struct Sidebar: View {
    @ObservedObject var status: AppStatus
    @Binding var pane: SettingsPane
    @ObservedObject private var updates = UpdateChecker.shared
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            header.padding(.bottom, 14)
            ForEach([SettingsPane.trackpad, .strip, .general]) { SidebarRow(pane: $0, selection: $pane) }
            Spacer()
            if let version = updates.available {
                Link(destination: UpdateChecker.page) {
                    SidebarLabel(symbol: "arrow.down", color: .green, title: String(localized: "Get \(version.description)…"))
                }
                .buttonStyle(.plain)
                .focusable(false)
            }
            SidebarRow(pane: .about, selection: $pane)
        }
        .padding(.horizontal, 10)
        .padding(.top, 6)
        .padding(.bottom, 12)
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        .onAppear { isFocused = true }
        .onMoveCommand { direction in
            let all = SettingsPane.allCases, index = all.firstIndex(of: pane)!
            if direction == .up { pane = all[max(index - 1, 0)] }
            if direction == .down { pane = all[min(index + 1, all.count - 1)] }
        }
    }

    private var header: some View {
        HStack(spacing: 9) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 38, height: 38)
                .saturation(status.isPaused ? 0 : 1)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: "Brinkpad").font(.system(size: 14, weight: .semibold))
                Text(status.isPaused ? "Paused" : "On")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Toggle(isOn: Binding { !status.isPaused } set: { status.isPaused = !$0 }) { Text(verbatim: "Brinkpad") }
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
        }
        .padding(.leading, 4)
        .padding(.trailing, 6)
    }
}

private struct SidebarRow: View {
    let pane: SettingsPane
    @Binding var selection: SettingsPane

    var body: some View {
        let isSelected = pane == selection
        Button { selection = pane } label: {
            SidebarLabel(symbol: pane.symbol, color: pane.color, title: pane.title, isSelected: isSelected)
        }
        .buttonStyle(.plain)
        .focusable(false)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct SidebarLabel: View {
    let symbol: String
    let color: Color
    let title: String
    var isSelected = false
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 9) {
            Tile(symbol: symbol, color: color, size: 24)
            Text(verbatim: title).font(.system(size: 13, weight: isSelected ? .semibold : .regular)).lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 7)
        .frame(height: 36)
        .background(.primary.opacity(isSelected ? 0.12 : isHovered ? 0.05 : 0), in: .rect(cornerRadius: 10, style: .continuous))
        .contentShape(.rect)
        .onHover { isHovered = $0 }
    }
}
