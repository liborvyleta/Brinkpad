import BrinkpadCore
import SwiftUI

/// A copy of the macOS 27 indicator, measured from the original. The real one only
/// redraws on key presses and with an animation, so it can't keep up with a finger.
struct SystemLevelView: View {
    let level: Double?
    let action: EdgeAction

    static let size = CGSize(width: 308, height: 66)
    private static let bar = CGRect(x: 62.5, y: 31, width: 214, height: 4)

    var body: some View {
        ZStack(alignment: .topLeading) {
            IndicatorBackground()
            icon
            if let level {
                Self.track.fill(Color(white: 60 / 255))
                Self.track.fill(.white).mask(alignment: .leading) {
                    Rectangle().frame(width: Self.bar.minX + Self.bar.width * level)
                }
                Self.gaps.fill(IndicatorBackground.color)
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

/// Always dark, also in light mode.
private struct IndicatorBackground: View {
    static let color = Color(white: 32 / 255)
    private let shape = RoundedRectangle(cornerRadius: 33, style: .continuous)

    var body: some View {
        shape.fill(Self.color.shadow(.inner(color: .white.opacity(0.13), radius: 3)))
        shape.strokeBorder(.white.opacity(0.18), lineWidth: 1)
        shape.strokeBorder(.white.opacity(0.18), lineWidth: 0.5)
    }
}

/// A few words in the look of the level indicator.
struct MessageView: View {
    let text: String
    let symbol: String
    var color = Color.white

    /// Says whether others can hear you.
    static func microphone(_ state: MicrophoneState) -> MessageView {
        switch state {
        case .muted: return MessageView(text: String(localized: "Microphone Off"), symbol: "mic.slash.fill", color: .red)
        case .live: return MessageView(text: String(localized: "Microphone On"), symbol: "mic.fill")
        case .mixed: return MessageView(text: String(localized: "Some microphones are on"), symbol: "mic.fill")
        case .unavailable: return MessageView(text: String(localized: "Not available"), symbol: "exclamationmark.triangle")
        }
    }

    var body: some View {
        ZStack {
            IndicatorBackground()
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 25, weight: .medium))
                    .foregroundStyle(color)
                    .frame(width: 34)
                Text(verbatim: text)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 20)
        }
        .frame(width: SystemLevelView.size.width, height: SystemLevelView.size.height)
        .environment(\.colorScheme, .dark)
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
