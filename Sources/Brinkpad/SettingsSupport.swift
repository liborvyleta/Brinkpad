import BrinkpadCore
import SwiftUI
import UniformTypeIdentifiers

/// Live finger positions for the trackpad picture. They change up to sixty times
/// a second, so they go straight to the view that draws them.
@MainActor
final class TouchPreview: ObservableObject {
    @Published var pad = PadSize(width: 119, height: 80)
    var touches: [Touch] = [] { didSet { onTouches?(touches) } }
    var onTouches: (([Touch]) -> Void)?
}

/// Whether the edges work at all, shared by the menu bar and Settings.
@MainActor
final class AppStatus: ObservableObject {
    @Published var isPaused = false { didSet { onChange?(isPaused) } }
    var onChange: ((Bool) -> Void)?
}

/// A white symbol on a coloured square, as in System Settings.
struct Tile: View {
    let symbol: String
    let color: Color
    let size: Double

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.52, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(color.gradient, in: .rect(cornerRadius: size * 0.25, style: .continuous))
    }
}

/// The start of a row: a tile, a title and an optional explanation.
struct RowLabel: View {
    let title: LocalizedStringKey
    var detail: LocalizedStringKey?
    let symbol: String
    let color: Color

    var body: some View {
        HStack(spacing: 10) {
            Tile(symbol: symbol, color: color, size: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let detail {
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// macOS doesn't announce when the permission changes.
@MainActor
func pollAccess(_ hasAccess: Binding<Bool>) async {
    while !Task.isCancelled {
        if hasAccess.wrappedValue != ItemRunner.canPressKeys { hasAccess.wrappedValue = ItemRunner.canPressKeys }
        try? await Task.sleep(for: .seconds(1))
    }
}

@MainActor
func appName(_ bundleID: String) -> String {
    ItemRunner.title(StripItem(kind: .app(bundleID: bundleID)))
}

@MainActor
func choose(apps: Bool) -> StripItem.Kind? {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = !apps
    if apps {
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
    }
    guard panel.runModal() == .OK, let url = panel.url else { return nil }
    if apps { return Bundle(url: url)?.bundleIdentifier.map { .app(bundleID: $0) } }
    return .file(path: url.path)
}

extension PadCorner {
    var title: String {
        switch self {
        case .topLeft: return String(localized: "Top Left Corner")
        case .topRight: return String(localized: "Top Right Corner")
        case .bottomLeft: return String(localized: "Bottom Left Corner")
        case .bottomRight: return String(localized: "Bottom Right Corner")
        }
    }

    var alignment: Alignment {
        switch self {
        case .topLeft: return .topLeading
        case .topRight: return .topTrailing
        case .bottomLeft: return .bottomLeading
        case .bottomRight: return .bottomTrailing
        }
    }
}

extension PadEdge {
    var title: String {
        switch self {
        case .left: return String(localized: "Left Edge")
        case .right: return String(localized: "Right Edge")
        case .top: return String(localized: "Top Edge")
        case .bottom: return String(localized: "Bottom Edge")
        }
    }
}
