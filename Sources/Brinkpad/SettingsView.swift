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
    @ObservedObject var preview: TouchPreview
    @State var pane = SettingsPane.trackpad

    var body: some View {
        NavigationSplitView {
            List(SettingsPane.allCases, selection: Binding($pane)) { pane in
                Label {
                    Text(verbatim: pane.title)
                } icon: {
                    Tile(symbol: pane.symbol, color: pane.color, size: 20)
                }
                .tag(pane)
            }
            .navigationSplitViewColumnWidth(180)
            .toolbar(removing: .sidebarToggle)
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
        .frame(width: 760, height: 670)
    }
}
