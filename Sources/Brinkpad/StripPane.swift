import BrinkpadCore
import SwiftUI

struct StripPane: View {
    @ObservedObject var store: PreferencesStore
    /// nil edits the main strip.
    @State private var app: String?
    @State private var shortcuts: [String] = []
    @State private var sheet: Sheet?

    private enum Sheet: Identifiable {
        case link, keys
        var id: Self { self }
    }

    private var items: Binding<[StripItem]> {
        Binding {
            if let app { return store.value.appStrips[app] ?? [] }
            return store.value.strip
        } set: { new in
            if let app { store.value.appStrips[app] = new } else { store.value.strip = new }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("Show", selection: $store.value.stripSource) {
                Text("My items").tag(StripSource.items)
                Text("Running apps").tag(StripSource.runningApps)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: .infinity)

            if store.value.stripSource == .items { editor } else { runningApps }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task { shortcuts = await ItemRunner.shortcutNames() }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .link: LinkSheet { add(.link($0)) }
            case .keys: KeysSheet { add(.keys($0)) }
            }
        }
    }

    private var runningApps: some View {
        ContentUnavailableView {
            Label("Running apps", systemImage: "macwindow.on.rectangle")
        } description: {
            Text("The strip shows your open apps, most recently used first. Lift the finger to switch.")
        }
    }

    @ViewBuilder private var editor: some View {
        HStack {
            Picker("Strip for", selection: $app) {
                Text("All apps").tag(String?.none)
                ForEach(store.value.appStrips.keys.sorted(), id: \.self) { id in
                    Text(verbatim: appName(id)).tag(Optional(id))
                }
            }
            .fixedSize()
            Button("Add App…") { chooseAppForStrip() }
            Spacer()
            if let app {
                Button("Remove Strip", role: .destructive) {
                    self.app = nil
                    store.value.appStrips[app] = nil
                }
            }
        }
        Text("An app with its own strip shows it instead of the main one while it is in front.")
            .font(.callout)
            .foregroundStyle(.secondary)

        if items.wrappedValue.isEmpty {
            ContentUnavailableView {
                Label("No items yet", systemImage: "square.dashed")
            } actions: {
                if let app, let suggested = SuggestedStrips.items(for: app) {
                    Button("Use Suggested Items") {
                        items.wrappedValue = suggested
                        if !ItemRunner.canPressKeys { ItemRunner.requestKeyAccess() }
                    }
                    .buttonStyle(.borderedProminent)
                }
                addMenu
            }
        } else {
            StripView(entries: items.wrappedValue.map(GestureController.entry), selected: 0, iconSize: 30)
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
            list
            HStack {
                addMenu
                Spacer()
                Text("\(items.wrappedValue.count) of \(Preferences.maxStripItems)")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var list: some View {
        List {
            ForEach(items) { $item in
                HStack(spacing: 10) {
                    ItemIcon(icon: ItemRunner.icon(item), size: 28)
                    TextField("Name", text: name(of: $item))
                        .labelsHidden()
                        .textFieldStyle(.plain)
                    Button("Remove", systemImage: "minus.circle.fill") {
                        items.wrappedValue.removeAll { $0.id == item.id }
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .foregroundStyle(.tertiary)
                    Image(systemName: "line.3.horizontal")
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
                .padding(.vertical, 3)
            }
            .onMove { items.wrappedValue.move(fromOffsets: $0, toOffset: $1) }
        }
        .listStyle(.inset)
        .clipShape(.rect(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.primary.opacity(0.1)))
    }

    /// Shows the automatic name until it is changed; clearing the field brings it back.
    private func name(of item: Binding<StripItem>) -> Binding<String> {
        let automatic = ItemRunner.title(StripItem(kind: item.wrappedValue.kind))
        return Binding {
            item.wrappedValue.title.isEmpty ? automatic : item.wrappedValue.title
        } set: {
            item.wrappedValue.title = $0 == automatic ? "" : $0
        }
    }

    private var addMenu: some View {
        Menu("Add Item") {
            Button("App…") { choose(apps: true).map { add($0) } }
            Button("File or Folder…") { choose(apps: false).map { add($0) } }
            Button("Link…") { sheet = .link }
            Button("Keyboard Shortcut…") { sheet = .keys }
            Menu("Shortcuts App") {
                ForEach(shortcuts, id: \.self) { name in
                    Button { add(.shortcut(name: name)) } label: { Text(verbatim: name) }
                }
            }
            .disabled(shortcuts.isEmpty)
            Menu("System") {
                ForEach(SystemAction.allCases, id: \.self) { action in
                    Button { add(.system(action)) } label: { Text(verbatim: ItemRunner.title(action)) }
                }
            }
        }
        .fixedSize()
        .disabled(items.wrappedValue.count >= Preferences.maxStripItems)
    }

    private func add(_ kind: StripItem.Kind) {
        items.wrappedValue.append(StripItem(kind: kind))
        if case .keys = kind, !ItemRunner.canPressKeys { ItemRunner.requestKeyAccess() }
    }

    private func chooseAppForStrip() {
        guard case .app(let id) = choose(apps: true) else { return }
        if store.value.appStrips[id] == nil { store.value.appStrips[id] = [] }
        app = id
    }
}

private struct LinkSheet: View {
    let onAdd: (String) -> Void
    @State private var text = "https://"
    @Environment(\.dismiss) private var dismiss

    private var isValid: Bool {
        guard let url = URL(string: text), let scheme = url.scheme else { return false }
        return !scheme.isEmpty && text.count > scheme.count + 3
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            TextField("Address", text: $text).frame(width: 320)
            SheetButtons(canAdd: isValid) { onAdd(text) }
        }
        .padding(20)
    }
}

private struct KeysSheet: View {
    let onAdd: (KeyCombo) -> Void
    @State private var combo: KeyCombo?
    @State private var monitor: Any?

    var body: some View {
        VStack(spacing: 16) {
            Text("Press the keyboard shortcut")
            Text(verbatim: combo?.label ?? "–")
                .font(.system(size: 28, weight: .medium))
                .frame(width: 280, height: 56)
                .background(.quaternary, in: .rect(cornerRadius: 10))
            Text("macOS will ask for Accessibility access, which is needed to press keys for you.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(width: 280)
                .fixedSize(horizontal: false, vertical: true)
            SheetButtons(canAdd: combo != nil) { combo.map(onAdd) }
        }
        .padding(20)
        .onAppear {
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
                // Plain Return and Escape still work the buttons.
                if flags.isEmpty, event.keyCode == 36 || event.keyCode == 53 { return event }
                combo = KeyCombo(keyCode: event.keyCode, modifiers: flags.rawValue, label: Self.label(event, flags))
                return nil
            }
        }
        .onDisappear { monitor.map(NSEvent.removeMonitor) }
    }

    private static func label(_ event: NSEvent, _ flags: NSEvent.ModifierFlags) -> String {
        let names: [UInt16: String] = [
            36: "↩", 48: "⇥", 49: "␣", 51: "⌫", 53: "⎋", 117: "⌦", 115: "↖", 119: "↘", 116: "⇞", 121: "⇟",
            123: "←", 124: "→", 125: "↓", 126: "↑",
            122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6",
            98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
        ]
        return flags.symbols + (names[event.keyCode] ?? event.characters(byApplyingModifiers: [])?.uppercased() ?? "?")
    }
}

private struct SheetButtons: View {
    let canAdd: Bool
    let add: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        HStack {
            Spacer()
            Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
            Button("Add") {
                add()
                dismiss()
            }
            .keyboardShortcut(.defaultAction)
            .disabled(!canAdd)
        }
    }
}
