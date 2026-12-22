import BrinkpadCore
import SwiftUI

/// The strip as it appears on screen, with icons that can be dragged and a button for more.
struct StripEditor<AddMenu: View>: View {
    @Binding var items: [StripItem]
    @Binding var selection: UUID?
    @ViewBuilder let addMenu: AddMenu

    /// The item under the pointer, where it started and how far it went.
    @State private var drag: (id: UUID, start: Int, distance: Double)?

    private var canAdd: Bool { items.count < Preferences.maxStripItems }
    private var slots: Int { items.count + (canAdd ? 1 : 0) }
    private var slot: Double { min(50, 470 / Double(slots)) }
    private var icon: Double { slot * 0.74 }

    var body: some View {
        VStack(spacing: 8) {
            Text(verbatim: items.first { $0.id == selection }.map(ItemRunner.title) ?? "")
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
            ZStack(alignment: .leading) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    let isDragged = drag?.id == item.id
                    tile(item)
                        .scaleEffect(isDragged ? 1.12 : 1)
                        .shadow(color: .black.opacity(isDragged ? 0.3 : 0), radius: 6, y: 3)
                        .offset(x: position(of: item, at: index))
                        .zIndex(isDragged ? 1 : 0)
                        .animation(isDragged ? nil : .snappy(duration: 0.22), value: index)
                        .gesture(reorder(item, at: index))
                }
                if canAdd {
                    Menu { addMenu } label: {
                        Image(systemName: "plus")
                            .font(.system(size: icon * 0.42, weight: .medium))
                            .frame(width: icon * 0.84, height: icon * 0.84)
                            .background(.primary.opacity(0.1), in: .rect(cornerRadius: icon * 0.2, style: .continuous))
                            .frame(width: slot, height: slot)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .menuIndicator(.hidden)
                    .accessibilityLabel(Text("Add Item"))
                    .offset(x: Double(items.count) * slot)
                }
            }
            .frame(width: Double(slots) * slot, height: slot, alignment: .leading)
        }
        .padding(12)
        .floatingGlass(cornerRadius: 24)
    }

    private func tile(_ item: StripItem) -> some View {
        let isSelected = item.id == selection
        let shape = RoundedRectangle(cornerRadius: slot * 0.26, style: .continuous)
        return ItemIcon(icon: ItemRunner.icon(item), size: icon)
            .frame(width: slot, height: slot)
            .background {
                if isSelected {
                    shape.fill(Color.accentColor.opacity(0.35))
                    shape.strokeBorder(Color.accentColor, lineWidth: 2)
                }
            }
            .contentShape(.rect)
            .onTapGesture { selection = item.id }
            .contextMenu {
                Button("Move Left") { move(item, by: -1) }.disabled(items.first?.id == item.id)
                Button("Move Right") { move(item, by: 1) }.disabled(items.last?.id == item.id)
                Divider()
                Button("Remove", role: .destructive) { withAnimation(.snappy) { items.removeAll { $0.id == item.id } } }
            }
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: ItemRunner.title(item)))
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { selection = item.id }
            .accessibilityAction(named: Text("Move Left")) { move(item, by: -1) }
            .accessibilityAction(named: Text("Move Right")) { move(item, by: 1) }
    }

    private func position(of item: StripItem, at index: Int) -> Double {
        guard let drag, drag.id == item.id else { return Double(index) * slot }
        return min(max(Double(drag.start) * slot + drag.distance, 0), Double(items.count - 1) * slot)
    }

    /// The others make room while the icon is on its way.
    private func reorder(_ item: StripItem, at index: Int) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                if drag?.id != item.id {
                    drag = (item.id, index, 0)
                    selection = item.id
                }
                drag?.distance = value.translation.width
                guard let drag, let now = items.firstIndex(where: { $0.id == item.id }) else { return }
                let target = min(max(drag.start + Int((drag.distance / slot).rounded()), 0), items.count - 1)
                if target != now { move(item, by: target - now) }
            }
            .onEnded { _ in withAnimation(.snappy(duration: 0.2)) { drag = nil } }
    }

    private func move(_ item: StripItem, by steps: Int) {
        guard let from = items.firstIndex(where: { $0.id == item.id }), items.indices.contains(from + steps) else { return }
        var new = items
        new.insert(new.remove(at: from), at: from + steps)
        items = new
    }
}

/// A little desktop for previews.
struct MiniScreen<Content: View>: View {
    var cornerRadius = 12.0
    var alignment = Alignment.bottom
    @ViewBuilder let content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        LinearGradient(
            colors: [Color(red: 0.10, green: 0.32, blue: 0.42), Color(red: 0.36, green: 0.62, blue: 0.66), Color(red: 0.95, green: 0.66, blue: 0.36)],
            startPoint: .topLeading, endPoint: .bottomTrailing)
        .overlay(alignment: alignment) { content }
        .clipShape(shape)
        .overlay(shape.strokeBorder(.primary.opacity(0.12)))
    }
}
