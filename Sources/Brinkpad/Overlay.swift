import AppKit
import BrinkpadCore
import SwiftUI

/// The indicator next to the matching screen edge, and the strip at the bottom.
@MainActor
final class Overlay {
    static let shared = Overlay()
    private let panel: NSPanel
    private var hideTask: Task<Void, Never>?

    init() {
        panel = NSPanel(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .screenSaver
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    }

    private enum Place {
        case edge(PadEdge)
        /// Centred below the menu bar, like the indicator of macOS.
        case menuBar
    }

    func showLevel(_ level: Double?, of action: EdgeAction, at edge: PadEdge, style: IndicatorStyle) {
        let shown = Shown(action: action, edge: edge, style: style, isAvailable: level != nil)
        model.level = level
        // While a slide runs only the level changes; laying out the panel again would cost frames.
        if shown == self.shown, hideTask == nil { return }
        switch style {
        case .system: show(LiveLevelView(model: model) { SystemLevelView(level: $0, action: action) }, at: .menuBar)
        case .edge:
            show(LiveLevelView(model: model) {
                LevelView(level: $0, action: action, isVertical: edge.isVertical)
            }, at: .edge(edge))
        }
        self.shown = shown
        withAnimation(.spring(duration: 0.22, bounce: 0.2)) { model.isExpanded = true }
    }

    private struct Shown: Equatable {
        let action: EdgeAction, edge: PadEdge, style: IndicatorStyle, isAvailable: Bool
    }

    private static let shadowPadding = 24.0
    private let model = LevelModel()
    private var shown: Shown?

    func showStrip(_ entries: [StripEntry], selected: Int?, cancelling: Bool) {
        show(StripView(entries: entries, selected: cancelling ? nil : selected), at: .edge(.bottom))
    }

    /// - Parameter isMuted: nil when the microphone can't be turned off.
    func showMicrophone(isMuted: Bool?) {
        show(MessageView.microphone(isMuted: isMuted), at: .menuBar)
        hide(after: 1.4)
    }

    func showMessage(_ text: LocalizedStringKey, symbol: String) {
        show(MessageView(text: text, symbol: symbol), at: .menuBar)
        hide(after: 1.4)
    }

    func hide(after delay: Double = 0) {
        hideTask?.cancel()
        hideTask = Task { [panel, model] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.18)) { model.isExpanded = false }
            NSAnimationContext.beginGrouping()
            NSAnimationContext.current.duration = 0.18
            panel.animator().alphaValue = 0
            NSAnimationContext.endGrouping()
            // Not the animation's own completion, which never comes while the display sleeps.
            try? await Task.sleep(for: .seconds(0.2))
            guard !Task.isCancelled else { return }
            panel.orderOut(nil)
        }
    }

    private var hosting: NSHostingView<AnyView>?

    private func show(_ view: some View, at place: Place) {
        hideTask?.cancel()
        hideTask = nil
        shown = nil
        let root = AnyView(view.padding(Self.shadowPadding))
        let hosting = self.hosting ?? {
            let new = NSHostingView(rootView: root)
            panel.contentView = new
            self.hosting = new
            return new
        }()
        hosting.rootView = root

        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? .main else { return }
        let size = hosting.fittingSize
        let area = screen.visibleFrame
        var origin = NSPoint(x: area.midX - size.width / 2, y: area.midY - size.height / 2)
        switch place {
        case .edge(.left): origin.x = area.minX
        case .edge(.right): origin.x = area.maxX - size.width
        case .edge(.top): origin.y = area.maxY - size.height
        case .edge(.bottom): origin.y = area.minY + 16
        case .menuBar:
            let menuBar = max(screen.frame.maxY - area.maxY, NSStatusBar.system.thickness)
            origin = NSPoint(
                x: screen.frame.midX - size.width / 2,
                y: screen.frame.maxY - menuBar - 10 + Self.shadowPadding - size.height)
        }
        let frame = NSRect(origin: origin, size: size)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        panel.animator().alphaValue = 1
        panel.alphaValue = 1
        panel.orderFrontRegardless()
    }
}

@MainActor
final class LevelModel: ObservableObject {
    @Published var level: Double?
    /// Grows a little when it appears and shrinks when it goes.
    @Published var isExpanded = false
}

private struct LiveLevelView<Content: View>: View {
    @ObservedObject var model: LevelModel
    @ViewBuilder let content: (Double?) -> Content

    var body: some View { content(model.level).scaleEffect(model.isExpanded ? 1 : 0.9) }
}
