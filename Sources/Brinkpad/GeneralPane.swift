import BrinkpadCore
import SwiftUI

struct GeneralPane: View {
    @ObservedObject var store: PreferencesStore
    @State private var opensAtLogin = LoginItem.isOn
    @State private var hasAccess = ItemRunner.canPressKeys

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding { opensAtLogin } set: { opensAtLogin = LoginItem.set($0) }) {
                    RowLabel(title: "Open at login", symbol: "power", color: .green)
                }
                Picker(selection: Binding { AppLanguage.current } set: { AppLanguage.change(to: $0) }) {
                    Text("System Default").tag(String?.none)
                    Divider()
                    ForEach(AppLanguage.available, id: \.self) { code in
                        Text(verbatim: AppLanguage.name(code)).tag(Optional(code))
                    }
                } label: {
                    RowLabel(title: "Language", detail: "Brinkpad restarts to change the language.", symbol: "globe", color: .blue)
                }
                Toggle(isOn: $store.value.checksForUpdates) {
                    RowLabel(
                        title: "Check for updates", detail: "Once a day Brinkpad asks GitHub for the newest version.",
                        symbol: "arrow.down", color: .indigo)
                }
                LabeledContent {
                    if hasAccess {
                        Label("Allowed", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    } else {
                        Button("Allow…") { ItemRunner.requestKeyAccess() }
                    }
                } label: {
                    RowLabel(
                        title: "Accessibility",
                        detail: "Lets Brinkpad press the keys of your shortcuts and of meeting apps. Everything else works without it.",
                        symbol: "accessibility", color: .blue)
                }
            }
            Section("Indicator") {
                HStack(spacing: 16) {
                    IndicatorOption(style: .system, title: "Like macOS", selection: $store.value.indicator)
                    IndicatorOption(style: .edge, title: "Bar at the screen edge", selection: $store.value.indicator)
                }
                .padding(.vertical, 4)
            }
            Section {
                LabeledContent {
                    Button("Add App…") {
                        if case .app(let id) = choose(apps: true), !store.value.pausedApps.contains(id) {
                            store.value.pausedApps.append(id)
                        }
                    }
                } label: {
                    RowLabel(
                        title: "Pause in these apps",
                        detail: "Useful for games and drawing apps, where you need the whole trackpad.",
                        symbol: "pause.fill", color: .orange)
                }
                ForEach(store.value.pausedApps, id: \.self) { id in
                    HStack(spacing: 10) {
                        ItemIcon(icon: ItemRunner.icon(StripItem(kind: .app(bundleID: id))), size: 26)
                        Text(verbatim: appName(id))
                        Spacer()
                        Button("Remove", systemImage: "minus.circle.fill") {
                            store.value.pausedApps.removeAll { $0 == id }
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .task { await pollAccess($hasAccess) }
    }
}

/// A picture of the indicator on a little screen, to choose it by its look.
private struct IndicatorOption: View {
    let style: IndicatorStyle
    let title: LocalizedStringKey
    @Binding var selection: IndicatorStyle

    var body: some View {
        let isSelected = selection == style
        Button { selection = style } label: {
            VStack(spacing: 8) {
                MiniScreen(cornerRadius: 10, alignment: style == .system ? .top : .trailing) {
                    // Real indicators, only smaller.
                    if style == .system {
                        SystemLevelView(level: 0.625, action: .volume).scaleEffect(0.55, anchor: .top).padding(.top, 9)
                    } else {
                        LevelView(level: 0.625, action: .volume, isVertical: true).scaleEffect(0.5, anchor: .trailing).padding(.trailing, 8)
                    }
                }
                .frame(height: 140)
                .padding(4)
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.accentColor, lineWidth: isSelected ? 3 : 0))
                HStack(spacing: 5) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(isSelected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.tertiary))
                    Text(title)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement()
        .accessibilityLabel(Text(title))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { selection = style }
    }
}
