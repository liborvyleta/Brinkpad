import BrinkpadCore
import SwiftUI

struct StripPane: View {
    @ObservedObject var store: PreferencesStore
    /// nil edits the main strip.
    @State private var app: String?
    @State private var selection: UUID?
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

    /// The item being edited; the first one until another is clicked.
    private var selected: Binding<StripItem>? {
        let index = items.wrappedValue.firstIndex { $0.id == selection } ?? 0
        guard items.wrappedValue.indices.contains(index) else { return nil }
        return Binding {
            items.wrappedValue.indices.contains(index) ? items.wrappedValue[index] : StripItem(kind: .link(""))
        } set: {
            if items.wrappedValue.indices.contains(index) { items.wrappedValue[index] = $0 }
        }
    }

    var body: some View {
        Form {
            Section {
                Picker("Show", selection: $store.value.stripSource) {
                    Text("My items").tag(StripSource.items)
                    Text("Running apps").tag(StripSource.runningApps)
                }
                .pickerStyle(.segmented)
            }
            if store.value.stripSource == .items { editor } else { runningApps }
        }
        .formStyle(.grouped)
        .task { shortcuts = await ItemRunner.shortcutNames() }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .link: LinkSheet { add(.link($0)) }
            case .keys: KeysSheet { add(.keys($0)) }
            }
        }
    }

    private var runningApps: some View {
        Section {
            MiniScreen {
                StripView(entries: GestureController.runningApps(), selected: 0, iconSize: 28)
                    .padding(.bottom, 14)
                    .accessibilityHidden(true)
            }
            .frame(height: 290)
        } footer: {
            footer("The strip shows your open apps, most recently used first. Lift the finger to switch.")
        }
    }

    @ViewBuilder private var editor: some View {
        Section {
            appPicker
            MiniScreen {
                if items.wrappedValue.isEmpty {
                    empty
                } else {
                    StripEditor(items: items, selection: Binding { selected?.wrappedValue.id } set: { selection = $0 }) { addMenu }
                        .padding(.bottom, 14)
                }
            }
            .frame(height: 290)
            if let selected { details(of: selected) }
        } footer: {
            HStack(alignment: .firstTextBaseline) {
                footer("Drag the icons to reorder them.")
                Spacer()
                Text("\(items.wrappedValue.count) of \(Preferences.maxStripItems)").foregroundStyle(.secondary)
            }
        }
        if let app {
            Section {
                LabeledContent {
                    Button("Remove Strip", role: .destructive) {
                        self.app = nil
                        store.value.appStrips[app] = nil
                    }
                } label: {
                    Text(verbatim: appName(app))
                    Text("An app with its own strip shows it instead of the main one while it is in front.")
                }
            }
        }
    }

    private func footer(_ text: LocalizedStringKey) -> some View {
        Text(text).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
    }

    /// One button for the main strip and one for each app that has its own.
    private var appPicker: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                chip(nil) {
                    Image(systemName: "square.grid.2x2.fill").foregroundStyle(.secondary)
                    Text("All apps")
                }
                ForEach(store.value.appStrips.keys.sorted { appName($0) < appName($1) }, id: \.self) { id in
                    chip(id) {
                        ItemIcon(icon: ItemRunner.icon(StripItem(kind: .app(bundleID: id))), size: 18)
                        Text(verbatim: appName(id))
                    }
                }
                Button("Add App…", systemImage: "plus") { chooseAppForStrip() }
                    .buttonStyle(.borderless)
                    .padding(.horizontal, 6)
                    .help("An app with its own strip shows it instead of the main one while it is in front.")
            }
        }
        .scrollIndicators(.never)
    }

    private func chip(_ id: String?, @ViewBuilder label: () -> some View) -> some View {
        Button {
            app = id
            selection = nil
        } label: {
            HStack(spacing: 6, content: label)
                .frame(height: 18)
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(app == id ? AnyShapeStyle(Color.accentColor.opacity(0.18)) : AnyShapeStyle(.quaternary.opacity(0.6)), in: .capsule)
                .overlay(Capsule().strokeBorder(Color.accentColor, lineWidth: app == id ? 1.5 : 0))
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(app == id ? .isSelected : [])
    }

    private var empty: some View {
        VStack(spacing: 12) {
            Text("No items yet").font(.title3.weight(.semibold))
            if let app, let suggested = SuggestedStrips.items(for: app) {
                Button("Use Suggested Items") {
                    items.wrappedValue = suggested
                    if !ItemRunner.canPressKeys { ItemRunner.requestKeyAccess() }
                }
                .buttonStyle(.borderedProminent)
            }
            Menu("Add Item") { addMenu }.fixedSize()
        }
        .padding(20)
        .floatingGlass(cornerRadius: 22)
        .frame(maxHeight: .infinity)
    }

    private func details(of item: Binding<StripItem>) -> some View {
        HStack(spacing: 12) {
            ItemIcon(icon: ItemRunner.icon(item.wrappedValue), size: 34)
            TextField("Name", text: name(of: item))
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .multilineTextAlignment(.leading)
            Button("Remove", role: .destructive) { remove(item.wrappedValue.id) }
        }
        .id(item.wrappedValue.id)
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

    @ViewBuilder private var addMenu: some View {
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

    private func add(_ kind: StripItem.Kind) {
        let item = StripItem(kind: kind)
        withAnimation(.snappy) { items.wrappedValue.append(item) }
        selection = item.id
        if case .keys = kind, !ItemRunner.canPressKeys { ItemRunner.requestKeyAccess() }
    }

    private func remove(_ id: UUID) {
        guard let index = items.wrappedValue.firstIndex(where: { $0.id == id }) else { return }
        withAnimation(.snappy) { items.wrappedValue.removeSubrange(index...index) }
        // Stay in place, so several items can be removed in a row.
        selection = items.wrappedValue.isEmpty ? nil : items.wrappedValue[min(index, items.wrappedValue.count - 1)].id
    }

    private func chooseAppForStrip() {
        guard case .app(let id) = choose(apps: true) else { return }
        if store.value.appStrips[id] == nil { store.value.appStrips[id] = [] }
        app = id
        selection = nil
    }
}
