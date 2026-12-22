import BrinkpadCore
import SwiftUI
import UniformTypeIdentifiers

/// Live finger positions for the trackpad picture.
@MainActor
final class TouchPreview: ObservableObject {
    @Published var touches: [Touch] = []
    @Published var pad = PadSize(width: 119, height: 80)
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
