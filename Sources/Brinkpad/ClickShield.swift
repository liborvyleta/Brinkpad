import AppKit

/// Catches the click that a tap or a press in a corner makes, so that muting the
/// microphone never also clicks whatever is under the pointer.
///
/// It is large because the pointer moves a little while a finger presses.
/// An invisible window under the pointer needs no permission, unlike an event tap.
@MainActor
final class ClickShield {
    private let panel: NSPanel
    private var lowering: Task<Void, Never>?

    init() {
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 600),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        // Fully transparent windows let clicks through.
        panel.backgroundColor = NSColor(white: 0.5, alpha: 0.01)
        panel.hasShadow = false
        panel.level = .screenSaver
        panel.ignoresMouseEvents = false
        // It would keep catching clicks while it fades out.
        panel.animationBehavior = .none
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    }

    func raise() {
        lowering?.cancel()
        let pointer = NSEvent.mouseLocation, size = panel.frame.size
        panel.setFrameOrigin(NSPoint(x: pointer.x - size.width / 2, y: pointer.y - size.height / 2))
        panel.orderFrontRegardless()
    }

    func lower(after delay: Double = 0) {
        lowering?.cancel()
        guard delay > 0 else { return panel.orderOut(nil) }
        lowering = Task { [panel] in
            try? await Task.sleep(for: .seconds(delay))
            if !Task.isCancelled { panel.orderOut(nil) }
        }
    }
}
