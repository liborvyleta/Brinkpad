import BrinkpadCore
import SwiftUI

extension EdgeAction {
    var color: Color {
        switch self {
        case .volume: return .pink
        case .brightness: return .orange
        case .keyboardLight: return .teal
        case .strip: return .indigo
        case .none: return .gray
        }
    }

    func symbol(level: Double = 1) -> String {
        switch self {
        case .volume:
            if level <= 0 { return "speaker.slash.fill" }
            return level < 1 / 3 ? "speaker.wave.1.fill" : level < 2 / 3 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"
        case .brightness: return level < 1 / 3 ? "sun.min.fill" : "sun.max.fill"
        case .keyboardLight: return level < 1 / 3 ? "light.min" : "light.max"
        case .strip: return "square.grid.3x1.below.line.grid.1x2"
        case .none: return "minus"
        }
    }

    var title: String {
        switch self {
        case .volume: return String(localized: "Volume")
        case .brightness: return String(localized: "Brightness")
        case .keyboardLight: return String(localized: "Keyboard Light")
        case .strip: return String(localized: "Strip")
        case .none: return String(localized: "Nothing")
        }
    }
}
