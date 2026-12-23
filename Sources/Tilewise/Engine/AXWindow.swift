import AppKit
import ApplicationServices
import TilewiseCore

/// One window of another app, reached through the Accessibility API. Frames are in Accessibility coordinates
/// (origin top left of the primary display).
struct AXWindow {
    let element: AXUIElement
    let pid: pid_t

    /// How long Tilewise waits for an app to answer before giving up on it, so a hung app never freezes Tilewise.
    static let messagingTimeout: Float = 0.25

    // MARK: Finding windows

    /// The focused window of the app with this process id.
    static func focused(pid: pid_t) -> AXWindow? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, messagingTimeout)
        for attribute in [kAXFocusedWindowAttribute, kAXMainWindowAttribute] {
            if let window: AXUIElement = app.copy(attribute) {
                AXUIElementSetMessagingTimeout(window, messagingTimeout)
                return AXWindow(element: window, pid: pid)
            }
        }
        return nil
    }

    /// The process of the app with keyboard focus, from the system-wide Accessibility element.
    static func focusedApplicationPID() -> pid_t? {
        let systemWide = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(systemWide, messagingTimeout)
        guard let app: AXUIElement = systemWide.copy(kAXFocusedApplicationAttribute) else { return nil }
        var pid: pid_t = 0
        return AXUIElementGetPid(app, &pid) == .success && pid > 0 ? pid : nil
    }

    /// The window under a point on screen (Accessibility coordinates).
    static func at(_ point: CGPoint) -> AXWindow? {
        let systemWide = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(systemWide, messagingTimeout)
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(systemWide, Float(point.x), Float(point.y), &hit) == .success, let hit else { return nil }
        var element = hit
        // Walk up to the window: most elements answer kAXWindowAttribute directly.
        if element.role != kAXWindowRole {
            if let window: AXUIElement = element.copy(kAXWindowAttribute) {
                element = window
            } else {
                var depth = 0
                while element.role != kAXWindowRole, depth < 12, let parent: AXUIElement = element.copy(kAXParentAttribute) {
                    element = parent
                    depth += 1
                }
            }
        }
        guard element.role == kAXWindowRole else { return nil }
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        AXUIElementSetMessagingTimeout(element, messagingTimeout)
        return AXWindow(element: element, pid: pid)
    }

    // MARK: Reading

    var frame: CGRect? {
        guard let position: CGPoint = element.value(kAXPositionAttribute),
              let size: CGSize = element.value(kAXSizeAttribute) else { return nil }
        return CGRect(origin: position, size: size)
    }

    var subrole: String? { element.copy(kAXSubroleAttribute) }

    /// Whether this is an ordinary window Tilewise should arrange: not a sheet, a system dialog, a floating
    /// palette or a popover.
    var isArrangeable: Bool {
        guard let subrole else { return true } // Some apps leave it out on normal windows.
        return subrole == kAXStandardWindowSubrole || subrole == kAXDialogSubrole
    }

    var isFullScreen: Bool { (element.copy("AXFullScreen") as Bool?) ?? false }
    var isMinimized: Bool { (element.copy(kAXMinimizedAttribute) as Bool?) ?? false }

    var isSizeSettable: Bool {
        var settable: DarwinBoolean = false
        return AXUIElementIsAttributeSettable(element, kAXSizeAttribute as CFString, &settable) == .success && settable.boolValue
    }

    var isPositionSettable: Bool {
        var settable: DarwinBoolean = false
        return AXUIElementIsAttributeSettable(element, kAXPositionAttribute as CFString, &settable) == .success && settable.boolValue
    }

    // MARK: Changing

    @discardableResult
    func setPosition(_ point: CGPoint) -> Bool {
        var p = point
        guard let value = AXValueCreate(.cgPoint, &p) else { return false }
        return AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, value) == .success
    }

    @discardableResult
    func setSize(_ size: CGSize) -> Bool {
        var s = size
        guard let value = AXValueCreate(.cgSize, &s) else { return false }
        return AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, value) == .success
    }

    func raise() {
        AXUIElementPerformAction(element, kAXRaiseAction as CFString)
    }

    // MARK: The app

    /// Chromium and Electron apps animate every accessibility resize while "enhanced user interface" is on
    /// (it is switched on by assistive apps). Tilewise turns it off for the move and back on after.
    func withEnhancedUIOff<T>(_ body: () -> T) -> T {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, Self.messagingTimeout)
        let attribute = "AXEnhancedUserInterface" as CFString
        let wasOn = (app.copy("AXEnhancedUserInterface") as Bool?) ?? false
        if wasOn { AXUIElementSetAttributeValue(app, attribute, kCFBooleanFalse) }
        defer { if wasOn { AXUIElementSetAttributeValue(app, attribute, kCFBooleanTrue) } }
        return body()
    }
}

/// Identifies one window across calls, for cycling and restore. Two AXUIElements for the same window are
/// `CFEqual`, so this hashes and compares through Core Foundation.
struct WindowKey: Hashable {
    let element: AXUIElement
    let pid: pid_t

    init(_ window: AXWindow) {
        element = window.element
        pid = window.pid
    }

    static func == (a: WindowKey, b: WindowKey) -> Bool { a.pid == b.pid && CFEqual(a.element, b.element) }
    func hash(into hasher: inout Hasher) {
        hasher.combine(pid)
        hasher.combine(CFHash(element))
    }
}

extension AXUIElement {
    func copy<T>(_ attribute: String) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self, attribute as CFString, &value) == .success, let value else { return nil }
        if T.self == AXUIElement.self {
            guard CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
            return (value as! T)
        }
        if T.self == Bool.self {
            return (value as? NSNumber)?.boolValue as? T
        }
        return value as? T
    }

    func value<T>(_ attribute: String) -> T? {
        var raw: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self, attribute as CFString, &raw) == .success, let raw,
              CFGetTypeID(raw) == AXValueGetTypeID() else { return nil }
        let axValue = raw as! AXValue
        if T.self == CGPoint.self {
            var p = CGPoint.zero
            return AXValueGetValue(axValue, .cgPoint, &p) ? p as? T : nil
        }
        if T.self == CGSize.self {
            var s = CGSize.zero
            return AXValueGetValue(axValue, .cgSize, &s) ? s as? T : nil
        }
        return nil
    }

    var role: String? { copy(kAXRoleAttribute) }
}
