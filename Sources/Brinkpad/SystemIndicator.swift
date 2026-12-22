import BrinkpadCore
import SwiftUI

/// A copy of the macOS 27 indicator, measured from the original. The real one only
/// redraws on key presses and with an animation, so it can't keep up with a finger.
struct SystemLevelView: View {
    let level: Double?
    let action: EdgeAction

    static let size = CGSize(width: 308, height: 66)
    private static let shape = RoundedRectangle(cornerRadius: 33, style: .continuous)
    private static let bar = CGRect(x: 62.5, y: 31, width: 214, height: 4)
    private static let background = Color(white: 32 / 255)

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Always dark, also in light mode.
            Self.shape.fill(Self.background.shadow(.inner(color: .white.opacity(0.13), radius: 3)))
            Self.shape.strokeBorder(.white.opacity(0.18), lineWidth: 1)
            Self.shape.strokeBorder(.white.opacity(0.18), lineWidth: 0.5)
            icon
            if let level {
                Self.track.fill(Color(white: 60 / 255))
                Self.track.fill(.white).mask(alignment: .leading) {
                    Rectangle().frame(width: Self.bar.minX + Self.bar.width * level)
                }
                Self.gaps.fill(Self.background)
            } else {
                Text("Not available")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(height: Self.size.height)
                    .offset(x: Self.bar.minX)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .environment(\.colorScheme, .dark)
    }

    private var isMuted: Bool { action == .volume && level ?? 0 <= 0 }

    /// Speakers share their left side, so the waves grow to the right. The rest is centred.
    private var icon: some View {
        Image(systemName: action.symbol(level: level ?? 0))
            .font(.system(size: action.indicatorIcon.size, weight: .medium))
            .foregroundStyle(.white)
            .fixedSize()
            .frame(width: 0, height: Self.size.height, alignment: action == .volume ? .leading : .center)
            .offset(
                x: action.indicatorIcon.x - (isMuted ? 0.75 : 0),
                y: action.indicatorIcon.y + (isMuted ? 0.75 : 0))
    }

    private static let track = Path(roundedRect: bar, cornerRadius: 2)
    /// Fifteen cuts make sixteen segments, one for each step of the volume key.
    private static let gaps = Path { path in
        for i in 0..<15 {
            path.addRect(CGRect(x: bar.minX + 13.875 + Double(i) * 13.336, y: bar.minY, width: 0.95, height: bar.height))
        }
    }
}

private extension EdgeAction {
    var indicatorIcon: (size: Double, x: Double, y: Double) {
        switch self {
        case .volume: return (25, 16.5, 0.25)
        case .brightness: return (25, 36.25, 0)
        case .keyboardLight, .strip, .none: return (25, 36, 0.75)
        }
    }
}
