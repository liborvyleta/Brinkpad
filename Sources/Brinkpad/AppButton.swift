import AppKit

/// Presses buttons of other apps, for apps that have no keyboard shortcut.
/// Needs Accessibility access, the same as pressing keys.
enum AppButton {
    /// - Parameter id: the button's name for assistive apps, the same in every language.
    /// - Returns: false when the app shows no such button.
    static func press(_ id: String, in app: NSRunningApplication) async -> Bool {
        // Asking another app can take a while, so all of this stays off the main thread.
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 1)
        if let button = find(id, in: element) { return press(button) }

        // Call windows hide their buttons, also from assistive apps, until the pointer moves over them.
        guard let window = value(kAXFocusedWindowAttribute, of: element), let frame = frame(of: window as! AXUIElement),
              let start = CGEvent(source: nil)?.location
        else { return false }
        defer { movePointer(to: start) }
        let point = frame.contains(start) ? start : CGPoint(x: frame.midX, y: frame.midY)
        // Long enough for the finger to lift, which takes the click shield away.
        for step in 1...30 {
            movePointer(to: CGPoint(x: point.x + Double(step % 2), y: point.y))
            try? await Task.sleep(for: .milliseconds(50))
            if let button = find(id, in: element) { return press(button) }
        }
        return false
    }

    private static func press(_ button: AXUIElement) -> Bool {
        AXUIElementPerformAction(button, kAXPressAction as CFString) == .success
    }

    private static func find(_ id: String, in app: AXUIElement) -> AXUIElement? {
        // Only in windows and level by level: menus are large and call buttons are near the top.
        var next = value(kAXWindowsAttribute, of: app) as? [AXUIElement] ?? []
        var visited = 0
        while !next.isEmpty, visited < 2000 {
            var children: [AXUIElement] = []
            for element in next {
                visited += 1
                if value(kAXIdentifierAttribute, of: element) as? String == id { return element }
                children += value(kAXChildrenAttribute, of: element) as? [AXUIElement] ?? []
            }
            next = children
        }
        return nil
    }

    private static func frame(of window: AXUIElement) -> CGRect? {
        var origin = CGPoint.zero, size = CGSize.zero
        guard let position = value(kAXPositionAttribute, of: window), let extent = value(kAXSizeAttribute, of: window),
              AXValueGetValue(position as! AXValue, .cgPoint, &origin), AXValueGetValue(extent as! AXValue, .cgSize, &size)
        else { return nil }
        return CGRect(origin: origin, size: size)
    }

    private static func value(_ attribute: String, of element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success ? value : nil
    }

    private static func movePointer(to point: CGPoint) {
        CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left)?
            .post(tap: .cghidEventTap)
    }
}
