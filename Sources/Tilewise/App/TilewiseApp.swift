import AppKit
import MaclovingKit
import MaclovingOnboarding
import SwiftUI
import TilewiseCore

@main
struct TilewiseApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            MenuBarMenu(model: delegate.model)
        } label: {
            MenuBarLabel(model: delegate.model)
        }
        .menuBarExtraStyle(.menu)

        Window(Brand.name, id: MainWindow.id) {
            MainWindow(model: delegate.model)
        }
        .windowStyle(.hiddenTitleBar)
        .windowBackgroundDragBehavior(.enabled)
        .defaultSize(Metrics.windowDefaultSize)
        .windowResizability(.contentMinSize)
        .defaultLaunchBehavior(.suppressed)
        .commands {
            MaclovingCommands(macloving: delegate.model.macloving)
            MaclovingOnboardingCommand(style: TilewiseOnboarding.style) { TilewiseOnboarding.pages(model: delegate.model) }
            TilewiseCommands(model: delegate.model)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let model: AppModel

    override init() {
        #if DEBUG
        let fixture = CommandLine.arguments.contains("--fixture") || CommandLine.arguments.contains("--snapshots")
            || CommandLine.arguments.contains("--offscreen-shots")
        #else
        let fixture = false
        #endif
        model = AppModel(fixture: fixture)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        // Before start(): no hot keys, drag monitor or Accessibility work while rendering.
        if DebugSupport.handleOffscreenShots(model: model) { return }
        #endif
        model.start()
        #if DEBUG
        if DebugSupport.handleLaunchArguments(model: model) { return }
        #endif
        let shown = MaclovingOnboarding.showIfNeeded(style: TilewiseOnboarding.style) {
            TilewiseOnboarding.pages(model: model)
        }
        if shown { NSApp.setActivationPolicy(.regular) }
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.stop()
    }

    /// Opening Tilewise again from Finder or Spotlight opens its window.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { WindowOpener.openMain() }
        return true
    }
}

/// The menu bar icon. It exists from launch, so it is where Tilewise picks up SwiftUI's `openWindow` for
/// `WindowOpener` (the main window itself may never have been shown yet).
struct MenuBarLabel: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Image(nsImage: MenuBarIcon.image(attention: !model.accessibility.isTrusted))
            .accessibilityLabel(Brand.name)
            .onAppear { WindowOpener.open = { openWindow(id: MainWindow.id) } }
    }
}

/// Opens the main window from places that have no SwiftUI environment (the onboarding, the reopen event).
@MainActor
enum WindowOpener {
    /// Set by the menu bar icon once SwiftUI has built it. A request made before that waits for it.
    static var open: (() -> Void)? {
        didSet {
            if pending, let open {
                pending = false
                open()
                NSApp.activate()
            }
        }
    }
    private static var pending = false

    static func openMain() {
        NSApp.setActivationPolicy(.regular)
        if let open {
            open()
        } else if let window = NSApp.windows.first(where: { $0.identifier?.rawValue.hasPrefix(MainWindow.id) == true }) {
            window.makeKeyAndOrderFront(nil)
        } else {
            pending = true
        }
        NSApp.activate()
    }
}

/// The menu bar icon: a template image (macOS tints it), drawn as a screen split two thirds and one third,
/// with corner ticks. A small mark appears when Tilewise needs Accessibility.
enum MenuBarIcon {
    static func image(attention: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 16), flipped: true) { _ in
            NSColor.black.setFill()
            NSColor.black.setStroke()
            let frame = NSRect(x: 2.5, y: 3.5, width: 13, height: 9)
            let outline = NSBezierPath(rect: frame)
            outline.lineWidth = 1.25
            outline.stroke()
            NSBezierPath(rect: NSRect(x: 4, y: 5, width: 6, height: 6)).fill()
            NSBezierPath(rect: NSRect(x: 11, y: 5, width: 3, height: 6)).fill()
            if attention {
                // A notch cut out of the top right corner, with a dot: "needs attention".
                NSColor.clear.setFill()
                NSGraphicsContext.current?.compositingOperation = .clear
                NSBezierPath(ovalIn: NSRect(x: 11.5, y: 0, width: 7, height: 7)).fill()
                NSGraphicsContext.current?.compositingOperation = .sourceOver
                NSColor.black.setFill()
                NSBezierPath(ovalIn: NSRect(x: 13, y: 1.5, width: 4, height: 4)).fill()
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = attention ? "Tilewise needs Accessibility" : Brand.name
        return image
    }
}

extension KeyCombo {
    /// The combination as a SwiftUI shortcut, to show it in menus.
    var keyboardShortcut: KeyboardShortcut? {
        let key: KeyEquivalent
        typealias C = KeyNames.Code
        switch keyCode {
        case C.leftArrow: key = .leftArrow
        case C.rightArrow: key = .rightArrow
        case C.upArrow: key = .upArrow
        case C.downArrow: key = .downArrow
        case C.returnKey: key = .return
        case C.delete: key = .delete
        case C.forwardDelete: key = .deleteForward
        case C.escape: key = .escape
        case C.tab: key = .tab
        case C.space: key = .space
        case C.home: key = .home
        case C.end: key = .end
        case C.pageUp: key = .pageUp
        case C.pageDown: key = .pageDown
        default:
            let symbol = KeyNames.symbol(for: keyCode)
            guard symbol.count == 1, let character = symbol.lowercased().first else { return nil }
            key = KeyEquivalent(character)
        }
        var mods: EventModifiers = []
        if modifiers.contains(.command) { mods.insert(.command) }
        if modifiers.contains(.option) { mods.insert(.option) }
        if modifiers.contains(.control) { mods.insert(.control) }
        if modifiers.contains(.shift) { mods.insert(.shift) }
        return KeyboardShortcut(key, modifiers: mods)
    }
}

extension View {
    /// Shows a Tilewise shortcut on a menu item, when it has one.
    @ViewBuilder
    func menuShortcut(_ combo: KeyCombo?) -> some View {
        if let shortcut = combo?.keyboardShortcut { keyboardShortcut(shortcut) } else { self }
    }
}
