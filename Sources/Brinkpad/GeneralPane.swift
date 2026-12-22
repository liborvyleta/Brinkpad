import BrinkpadCore
import SwiftUI

struct GeneralPane: View {
    @ObservedObject var store: PreferencesStore
    @State private var opensAtLogin = LoginItem.isOn
    @State private var hasAccess = ItemRunner.canPressKeys

    var body: some View {
        Form {
            Section {
                Toggle("Open at login", isOn: Binding { opensAtLogin } set: { opensAtLogin = LoginItem.set($0) })
                Picker(selection: Binding { AppLanguage.current } set: { AppLanguage.change(to: $0) }) {
                    Text("System Default").tag(String?.none)
                    Divider()
                    ForEach(AppLanguage.available, id: \.self) { code in
                        Text(verbatim: AppLanguage.name(code)).tag(Optional(code))
                    }
                } label: {
                    Text("Language")
                    Text("Brinkpad restarts to change the language.")
                }
            }
            Section {
                Picker("Indicator", selection: $store.value.indicator) {
                    Text("Like macOS").tag(IndicatorStyle.system)
                    Text("Bar at the screen edge").tag(IndicatorStyle.edge)
                }
                LabeledContent {
                    if hasAccess {
                        Label("Allowed", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    } else {
                        Button("Allow…") { ItemRunner.requestKeyAccess() }
                    }
                } label: {
                    Text("Accessibility")
                    Text("Lets Brinkpad press the keyboard shortcuts in your strip. Everything else works without it.")
                }
            }
            Section {
                ForEach(store.value.pausedApps, id: \.self) { id in
                    HStack(spacing: 10) {
                        ItemIcon(icon: ItemRunner.icon(StripItem(kind: .app(bundleID: id))), size: 24)
                        Text(verbatim: appName(id))
                        Spacer()
                        Button("Remove", systemImage: "minus.circle.fill") {
                            store.value.pausedApps.removeAll { $0 == id }
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .foregroundStyle(.tertiary)
                    }
                }
                Button("Add App…") {
                    if case .app(let id) = choose(apps: true), !store.value.pausedApps.contains(id) {
                        store.value.pausedApps.append(id)
                    }
                }
            } header: {
                Text("Pause in these apps")
            } footer: {
                Text("Useful for games and drawing apps, where you need the whole trackpad.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .formStyle(.grouped)
        .task { await pollAccess($hasAccess) }
    }
}
