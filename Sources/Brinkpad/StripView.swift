import SwiftUI

struct StripEntry: Identifiable {
    let id: String
    let title: String
    let icon: ItemRunner.Icon
    let run: @MainActor () -> Void
}

struct StripView: View {
    let entries: [StripEntry]
    let selected: Int?
    var iconSize = 40.0

    var body: some View {
        VStack(spacing: 8) {
            Text(caption)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
            if !entries.isEmpty {
                HStack(spacing: 6) {
                    ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                        ItemIcon(icon: entry.icon, size: iconSize)
                            .padding(iconSize * 0.2)
                            .background {
                                if index == selected {
                                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.accentColor.opacity(0.35))
                                    RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.accentColor, lineWidth: 2)
                                }
                            }
                            .opacity(selected == nil ? 0.4 : 1)
                    }
                }
            }
        }
        .padding(12)
        .floatingGlass(cornerRadius: iconSize * 0.6)
        .fixedSize()
    }

    private var caption: String {
        if entries.isEmpty { return String(localized: "The strip is empty. Add items in Settings.") }
        guard let selected else { return String(localized: "Lift to cancel") }
        return entries[selected].title
    }
}

struct ItemIcon: View {
    let icon: ItemRunner.Icon
    let size: Double

    var body: some View {
        switch icon {
        case .image(let image):
            Image(nsImage: image).resizable().frame(width: size, height: size)
        case .symbol(let name):
            Image(systemName: name)
                .font(.system(size: size * 0.45, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: size * 0.84, height: size * 0.84)
                .background(Color.gray.gradient, in: .rect(cornerRadius: size * 0.2, style: .continuous))
                .frame(width: size, height: size)
        case .keys(let label):
            Text(verbatim: label)
                .font(.system(size: size * 0.32, weight: .semibold, design: .rounded))
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .foregroundStyle(.white)
                .padding(.horizontal, size * 0.05)
                .frame(width: size * 0.84, height: size * 0.84)
                .background(Color.indigo.gradient, in: .rect(cornerRadius: size * 0.2, style: .continuous))
                .frame(width: size, height: size)
        }
    }
}
