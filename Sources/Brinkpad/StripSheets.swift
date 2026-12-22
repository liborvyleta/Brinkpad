import BrinkpadCore
import SwiftUI

struct LinkSheet: View {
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

struct KeysSheet: View {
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
