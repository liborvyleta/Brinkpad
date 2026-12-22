import BrinkpadCore
import SwiftUI

/// A small bar next to the side of the screen that matches the edge.
struct LevelView: View {
    let level: Double?
    let action: EdgeAction
    let isVertical: Bool

    @Environment(\.colorScheme) private var scheme
    private let length = 170.0

    var body: some View {
        let layout = isVertical ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        Group {
            if let level {
                layout {
                    if isVertical {
                        number(level)
                        bar(level)
                        symbol
                    } else {
                        symbol
                        bar(level)
                        number(level)
                    }
                }
            } else {
                HStack(spacing: 8) {
                    symbol
                    Text("Not available").font(.system(size: 12, weight: .medium))
                }
            }
        }
        .padding(12)
        .floatingGlass(cornerRadius: 20)
        .fixedSize()
    }

    private var symbol: some View {
        Image(systemName: action.symbol(level: level ?? 0))
            .font(.system(size: 15, weight: .semibold))
            .frame(width: 26, height: 22)
    }

    private func number(_ level: Double) -> some View {
        Text(Int((level * 100).rounded()), format: .number)
            .font(.system(size: 12, weight: .semibold).monospacedDigit())
            .frame(width: 28)
    }

    private func bar(_ level: Double) -> some View {
        ZStack(alignment: isVertical ? .bottom : .leading) {
            Capsule().fill(.primary.opacity(0.15))
            Capsule().fill(scheme.barColor)
                .frame(width: isVertical ? 8 : max(8, length * level),
                       height: isVertical ? max(8, length * level) : 8)
                .opacity(level > 0 ? 1 : 0)
        }
        .frame(width: isVertical ? 8 : length, height: isVertical ? length : 8)
    }
}

private extension ColorScheme {
    /// Plain colours: glass would dim `.primary`.
    var barColor: Color { self == .dark ? .white : .black.opacity(0.8) }
}
