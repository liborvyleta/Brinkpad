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
        if model.level != level { model.level = level }
        // While a slide runs only the level changes; laying out the panel again would cost frames.
        if shown == self.shown, hideTask == nil { return }
        let place: Place = style == .system ? .menuBar : .edge(edge)
        if shown == self.shown {
            // The same indicator again: only bring it back.
            present(at: place)
        } else if style == .system {
            show(LiveLevelView(model: model) { SystemLevelView(level: $0, action: action) }, at: place)
        } else {
            show(LiveLevelView(model: model) {
                LevelView(level: $0, action: action, isVertical: edge.isVertical)
            }, at: place)
        }
        self.shown = shown
        scale(from: Self.smallScale, to: 1, with: CASpringAnimation(perceptualDuration: 0.22, bounce: 0.2))
    }

    private struct Shown: Equatable {
        let action: EdgeAction, edge: PadEdge, style: IndicatorStyle, isAvailable: Bool
    }

    private static let shadowPadding = 24.0
    private let model = LevelModel()
    /// What the panel holds, also while it is hidden.
    private var shown: Shown?

    func showStrip(_ entries: [StripEntry], selected: Int?, cancelling: Bool) {
        show(StripView(entries: entries, selected: cancelling ? nil : selected), at: .edge(.bottom))
    }

    /// - Parameter isMuted: nil when the microphone can't be turned off.
    func showMicrophone(isMuted: Bool?) {
        show(MessageView.microphone(isMuted: isMuted), at: .menuBar)
        hide(after: 1.4)
    }

    func showMessage(_ text: String, symbol: String) {
        show(MessageView(text: text, symbol: symbol), at: .menuBar)
        hide(after: 1.4)
    }

    func hide(after delay: Double = 0) {
        hideTask?.cancel()
        hideTask = Task { [self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            if shown != nil {
                let animation = CABasicAnimation()
                animation.duration = 0.18
                animation.timingFunction = CAMediaTimingFunction(name: .easeIn)
                scale(from: 1, to: Self.smallScale, with: animation)
            }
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

    /// Levels grow a little when they appear and shrink when they go. The window server
    /// animates that on its own; in SwiftUI it would draw the indicator again for every frame.
    private static let smallScale = 0.9

    private func scale(from: Double, to: Double, with animation: CABasicAnimation) {
        guard let layer = hosting?.layer else { return }
        func scaled(_ scale: Double) -> CATransform3D {
            // The layer's own anchor is a corner.
            let x = layer.bounds.width * (0.5 - layer.anchorPoint.x), y = layer.bounds.height * (0.5 - layer.anchorPoint.y)
            return CATransform3DTranslate(CATransform3DScale(CATransform3DMakeTranslation(x, y, 0), scale, scale, 1), -x, -y, 0)
        }
        animation.keyPath = "transform"
        animation.fromValue = scaled(from)
        animation.toValue = scaled(to)
        if to != 1 {
            // Stays small until the panel is gone.
            animation.fillMode = .forwards
            animation.isRemovedOnCompletion = false
        }
        layer.add(animation, forKey: "scale")
    }

    private func show(_ view: some View, at place: Place) {
        shown = nil
        let root = AnyView(view.padding(Self.shadowPadding))
        let hosting = self.hosting ?? {
            let new = NSHostingView(rootView: root)
            panel.contentView = new
            self.hosting = new
            return new
        }()
        hosting.rootView = root
        hosting.layer?.removeAnimation(forKey: "scale")
        size = hosting.fittingSize
        present(at: place)
    }

    private var size = CGSize.zero

    private func present(at place: Place) {
        hideTask?.cancel()
        hideTask = nil
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? .main else { return }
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
}

private struct LiveLevelView<Content: View>: View {
    @ObservedObject var model: LevelModel
    @ViewBuilder let content: (Double?) -> Content

    var body: some View { content(model.level) }
}
