import BrinkpadCore
import SwiftUI

/// Items that need a few more words before they can be added.
enum ItemSheet: Identifiable {
    case link, keys
    var id: Self { self }
}

/// Everything that can go into the strip or a corner.
struct ItemMenu: View {
    let shortcuts: [String]
    @Binding var sheet: ItemSheet?
    let add: (StripItem.Kind) -> Void

    var body: some View {
        Button("App…") { choose(apps: true).map(add) }
        Button("File or Folder…") { choose(apps: false).map(add) }
        Button("Link…") { sheet = .link }
        Button("Keyboard Shortcut…") { sheet = .keys }
        Menu("Shortcuts App") {
            ForEach(shortcuts, id: \.self) { name in
                Button { add(.shortcut(name: name)) } label: { Text(verbatim: name) }
            }
        }
        .disabled(shortcuts.isEmpty)
        Menu("Meetings") { buttons(SystemAction.meeting) }
        Menu("System") { buttons(SystemAction.allCases.filter { !SystemAction.meeting.contains($0) }) }
    }

    private func buttons(_ actions: [SystemAction]) -> some View {
        ForEach(actions, id: \.self) { action in
            Button { add(.system(action)) } label: {
                Label(ItemRunner.title(action), systemImage: ItemRunner.symbol(action))
            }
        }
    }
}

extension View {
    func itemSheet(_ sheet: Binding<ItemSheet?>, add: @escaping (StripItem.Kind) -> Void) -> some View {
        self.sheet(item: sheet) { sheet in
            switch sheet {
            case .link: LinkSheet { add(.link($0)) }
            case .keys: KeysSheet { add(.keys($0)) }
            }
        }
    }
}
