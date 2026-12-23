import AppKit

// A harmless QA app for Tilewise. It opens windows that behave like awkward real apps, so the window mover can
// be checked against them without touching anyone's documents:
//
//   Plain        resizes freely
//   Minimum      refuses to get smaller than 900 × 600
//   Steps        resizes in steps of 50 × 50 points (like Terminal's character grid)
//   Fixed        cannot be resized at all
//
// Usage: TilewiseFixture [--windows plain,minimum,steps,fixed]

final class FixtureDelegate: NSObject, NSApplicationDelegate {
    var windows: [NSWindow] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        var kinds = ["plain", "minimum", "steps", "fixed"]
        if let index = CommandLine.arguments.firstIndex(of: "--windows"), index + 1 < CommandLine.arguments.count {
            kinds = CommandLine.arguments[index + 1].split(separator: ",").map(String.init)
        }
        for (offset, kind) in kinds.enumerated() {
            let frame = NSRect(x: 120 + offset * 60, y: 160 + offset * 40, width: 640, height: 420)
            var style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .resizable]
            if kind == "fixed" { style.remove(.resizable) }
            let window = NSWindow(contentRect: frame, styleMask: style, backing: .buffered, defer: false)
            window.title = "Tilewise Fixture: \(kind)"
            window.isReleasedWhenClosed = false
            switch kind {
            case "minimum": window.contentMinSize = NSSize(width: 900, height: 600)
            case "steps": window.resizeIncrements = NSSize(width: 50, height: 50)
            default: break
            }
            let label = NSTextField(labelWithString: "Tilewise QA window (\(kind)). Safe to close.")
            label.frame = NSRect(x: 20, y: 20, width: 600, height: 24)
            window.contentView?.addSubview(label)
            window.makeKeyAndOrderFront(nil)
            windows.append(window)
        }
        NSApp.activate()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

let app = NSApplication.shared
let delegate = FixtureDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
