#if DEBUG
import AppKit
import MaclovingOnboarding
import SwiftUI
import TilewiseCore

/// Debug-only tools. None of this is compiled into Release builds.
///
/// - `--fixture`: sample displays, zones and rules from `FixtureData`, in a temporary settings file.
/// - `--snapshots <dir>`: renders every tab, the preview overlay and every onboarding page in light and dark
///   to PNG files, then quits. Windows are drawn almost transparent, so the screen is not disturbed.
/// - QA channel: `com.macloving.tilewise.qa` distributed notifications with `action.<name>` or `zone.<uuid>`
///   deliver a real Carbon hot key event for that shortcut, exactly as pressing it would.
@MainActor
enum DebugSupport {
    static var qaObserver: (any NSObjectProtocol)?

    /// Returns true when the launch arguments took over (the normal first-run flow is skipped).
    static func handleLaunchArguments(model: AppModel) -> Bool {
        installQAChannel(model: model)
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--snapshots"), i + 1 < args.count {
            let dir = URL(fileURLWithPath: args[i + 1], isDirectory: true)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    do {
                        try writeSnapshots(model: model, to: dir)
                    } catch {
                        FileHandle.standardError.write(Data("snapshot failed: \(error)\n".utf8))
                    }
                    NSApp.terminate(nil)
                }
            }
            return true
        }
        if let i = args.firstIndex(of: "--appearance"), i + 1 < args.count {
            NSApp.appearance = NSAppearance(named: args[i + 1] == "dark" ? .darkAqua : .aqua)
        }
        if let i = args.firstIndex(of: "--tab"), i + 1 < args.count, let tab = MainTab(rawValue: args[i + 1]) {
            model.tab = tab
            if tab == .zones { model.editedDisplayID = FixtureData.studio.id; model.selectedZoneID = FixtureData.preview.id }
        }
        if args.contains("--open-window") { WindowOpener.openMain() }
        return args.contains("--fixture") || args.contains("--qa")
    }

    private static func installQAChannel(model: AppModel) {
        qaObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.macloving.tilewise.qa"), object: nil, queue: .main
        ) { note in
            let command = note.object as? String ?? ""
            MainActor.assumeIsolated {
                if let target = TileTarget(id: command) {
                    model.hotKeys.qaDeliver(target)
                } else if command == "open-window" {
                    WindowOpener.openMain()
                }
            }
        }
    }

    // MARK: Snapshots

    static func writeSnapshots(model: AppModel, to dir: URL) throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let sizes: [(String, CGSize)] = [("small", Metrics.windowMinSize), ("normal", Metrics.windowDefaultSize)]
        model.editedDisplayID = FixtureData.studio.id
        for (appearanceName, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            for tab in MainTab.allCases {
                model.tab = tab
                model.selectedZoneID = tab == .zones ? FixtureData.preview.id : nil
                for (sizeName, size) in sizes where sizeName == "normal" || tab == .zones || tab == .shortcuts {
                    try render(MainWindow(model: model), size: size, appearance: appearance,
                               to: dir.appendingPathComponent("window-\(tab.rawValue)-\(sizeName)-\(appearanceName).png"))
                }
            }
            // The zone editor with nothing selected, and an empty display.
            model.tab = .zones
            model.selectedZoneID = nil
            try render(MainWindow(model: model), size: Metrics.windowDefaultSize, appearance: appearance,
                       to: dir.appendingPathComponent("window-zones-noselection-\(appearanceName).png"))
            // Permission missing: the banner and the status.
            model.accessibility.debugSetTrusted(false)
            model.tab = .general
            try render(MainWindow(model: model), size: Metrics.windowDefaultSize, appearance: appearance,
                       to: dir.appendingPathComponent("window-general-permission-missing-\(appearanceName).png"))
            model.accessibility.debugSetTrusted(true)
            try renderOverlay(appearance: appearance, zones: false, to: dir.appendingPathComponent("overlay-edge-\(appearanceName).png"))
            try renderOverlay(appearance: appearance, zones: true, to: dir.appendingPathComponent("overlay-zones-\(appearanceName).png"))
        }
        let onboarding = dir.appendingPathComponent("onboarding", isDirectory: true)
        try MaclovingOnboarding.writeSnapshots(style: TilewiseOnboarding.style, to: onboarding) {
            TilewiseOnboarding.pages(model: model)
        }
    }

    private static func render<V: View>(_ view: V, size: CGSize, appearance: NSAppearance.Name, to url: URL) throws {
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: appearance)
        window.contentView = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        window.alphaValue = 0.01
        window.setContentSize(size)
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        guard let frameView = window.contentView?.superview else { return }
        frameView.layoutSubtreeIfNeeded()
        guard let rep = frameView.bitmapImageRepForCachingDisplay(in: frameView.bounds) else { return }
        frameView.cacheDisplay(in: frameView.bounds, to: rep)
        try rep.representation(using: .png, properties: [:])?.write(to: url)
        window.orderOut(nil)
    }

    /// The drag preview over a sample desktop: a target at the left edge, or the zones with one targeted.
    private static func renderOverlay(appearance: NSAppearance.Name, zones: Bool, to url: URL) throws {
        let display = FixtureData.studio
        let scale: CGFloat = 0.5
        let size = CGSize(width: display.frame.width * scale, height: display.frame.height * scale)
        let s = FixtureData.settings
        let layout = s.layout(for: display.id)!
        let zoneFrames = layout.zones.map {
            SnapOverlay.Zone(frame: LayoutEngine.frame(unit: layout.unitRect(for: $0.cells), in: display.visibleFrame, gaps: s.gaps), name: $0.name)
        }
        let target = zones ? zoneFrames[1].frame : LayoutEngine.frame(for: .leftHalf, in: display.visibleFrame, gaps: s.gaps)!

        let image = NSImage(size: size)
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2),
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = size
        NSAppearance(named: appearance)!.performAsCurrentDrawingAppearance {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            // A plain desktop with a stand-in window being dragged.
            (appearance == .darkAqua ? NSColor(white: 0.18, alpha: 1) : NSColor(white: 0.78, alpha: 1)).setFill()
            NSRect(origin: .zero, size: size).fill()
            NSColor(white: appearance == .darkAqua ? 0.28 : 0.96, alpha: 1).setFill()
            NSRect(x: size.width * 0.18, y: size.height * 0.3, width: size.width * 0.32, height: size.height * 0.4).fill()
            let context = NSGraphicsContext.current!.cgContext
            context.translateBy(x: 0, y: size.height)
            context.scaleBy(x: scale, y: -scale)
            let view = PreviewView(frame: NSRect(origin: .zero, size: display.frame.size))
            view.appearance = NSAppearance(named: appearance)
            view.update(origin: display.frame.origin, target: target, zones: zones ? zoneFrames : [])
            // PreviewView is flipped; draw its content straight into this flipped context.
            let flip = NSGraphicsContext(cgContext: context, flipped: true)
            NSGraphicsContext.current = flip
            view.draw(view.bounds)
            NSGraphicsContext.restoreGraphicsState()
        }
        image.addRepresentation(rep)
        try rep.representation(using: .png, properties: [:])?.write(to: url)
    }
}

// MARK: Offscreen shots

extension DebugSupport {
    /// `--offscreen-shots <dir>`: the onboarding pages (`onboarding/<n>-light.png`, `<n>-dark.png`) and the
    /// listing screenshots (`listing/<n>-<tab>.png`) with fixture data, then quits. Unlike `--snapshots` it
    /// never activates Tilewise, never orders a window on screen and never starts the model (no hot keys or
    /// mouse monitor), so it can run while someone is using the Mac.
    static func handleOffscreenShots(model: AppModel) -> Bool {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--offscreen-shots"), i + 1 < args.count else { return false }
        let dir = URL(fileURLWithPath: args[i + 1], isDirectory: true)
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                do {
                    try writeOffscreenShots(model: model, to: dir)
                } catch {
                    FileHandle.standardError.write(Data("offscreen shots failed: \(error)\n".utf8))
                }
                NSApp.terminate(nil)
            }
        }
        return true
    }

    private static func writeOffscreenShots(model: AppModel, to dir: URL) throws {
        // cacheDisplay can't draw Liquid Glass; plain fills keep the layout checkable.
        Glass.isEnabled = false
        let onboardingDir = dir.appendingPathComponent("onboarding", isDirectory: true)
        let listingDir = dir.appendingPathComponent("listing", isDirectory: true)
        try FileManager.default.createDirectory(at: onboardingDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: listingDir, withIntermediateDirectories: true)

        // Onboarding, at the template window's content size.
        let pages = TilewiseOnboarding.pages(model: model)
        for index in pages.indices {
            for (label, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                let flow = OnboardingFlow(pages: pages, startAt: index)
                try renderOffscreen(MaclovingOnboardingView(flow: flow, style: TilewiseOnboarding.style),
                                    size: CGSize(width: 600, height: 500), appearance: appearance, settle: 1.6,
                                    hideZoom: true, to: onboardingDir.appendingPathComponent("\(index + 1)-\(label).png"))
            }
        }

        // Every screen in light and dark at the default and minimum sizes, then the states that change the
        // layout: no zone selected, the second display, Accessibility missing.
        let windowDir = dir.appendingPathComponent("window", isDirectory: true)
        try FileManager.default.createDirectory(at: windowDir, withIntermediateDirectories: true)
        model.accessibility.debugSetTrusted(true)
        for (label, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            for tab in MainTab.allCases {
                model.tab = tab
                model.editedDisplayID = FixtureData.studio.id
                model.selectedZoneID = tab == .zones ? FixtureData.preview.id : nil
                try renderOffscreen(MainWindow(model: model), size: Metrics.windowDefaultSize, appearance: appearance, settle: 0.8,
                                    hideZoom: false, to: windowDir.appendingPathComponent("\(tab.rawValue)-\(label).png"))
                try renderOffscreen(MainWindow(model: model), size: Metrics.windowMinSize, appearance: appearance, settle: 0.8,
                                    hideZoom: false, to: windowDir.appendingPathComponent("\(tab.rawValue)-min-\(label).png"))
            }
            model.tab = .zones
            model.selectedZoneID = nil
            model.editedDisplayID = FixtureData.laptop.id
            try renderOffscreen(MainWindow(model: model), size: Metrics.windowDefaultSize, appearance: appearance, settle: 0.8,
                                hideZoom: false, to: windowDir.appendingPathComponent("zones-laptop-noselection-\(label).png"))
            model.accessibility.debugSetTrusted(false)
            model.editedDisplayID = FixtureData.studio.id
            try renderOffscreen(MainWindow(model: model), size: Metrics.windowDefaultSize, appearance: appearance, settle: 0.8,
                                hideZoom: false, to: windowDir.appendingPathComponent("zones-permission-missing-\(label).png"))
            model.tab = .general
            try renderOffscreen(MainWindow(model: model), size: Metrics.windowDefaultSize, appearance: appearance, settle: 0.8,
                                hideZoom: false, to: windowDir.appendingPathComponent("general-permission-missing-\(label).png"))
            model.accessibility.debugSetTrusted(true)
        }

        // The drag preview, at an edge and over the zones.
        for (label, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            try renderOverlay(appearance: appearance, zones: false, to: windowDir.appendingPathComponent("overlay-edge-\(label).png"))
            try renderOverlay(appearance: appearance, zones: true, to: windowDir.appendingPathComponent("overlay-zones-\(label).png"))
        }

        // Overlapping zones: Terminal moved over the corners of Editor and Preview, with nothing selected and
        // with the covered Preview selected (drawn on top). The fixture layout is put back afterwards.
        let studioLayout = model.layout(for: FixtureData.studio.id)
        model.editLayout("Overlap", displayID: FixtureData.studio.id) { layout in
            if let i = layout.zones.firstIndex(where: { $0.id == FixtureData.terminal.id }) {
                layout.zones[i].setCells(GridRect(column: 5, row: 0, columnSpan: 5, rowSpan: 3))
            }
        }
        model.tab = .zones
        model.editedDisplayID = FixtureData.studio.id
        for (label, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            for (name, selection) in [("noselection", UUID?.none), ("covered-selected", FixtureData.preview.id)] {
                model.selectedZoneID = selection
                try renderOffscreen(MainWindow(model: model), size: Metrics.windowDefaultSize, appearance: appearance, settle: 0.8,
                                    hideZoom: false, to: windowDir.appendingPathComponent("zones-overlap-\(name)-\(label).png"))
            }
        }
        model.editLayout("Overlap", displayID: FixtureData.studio.id) { $0 = studioLayout }

        // Listing: the main window with the sample displays and zones, permission granted.
        model.accessibility.debugSetTrusted(true)
        model.editedDisplayID = FixtureData.studio.id
        let size = CGSize(width: 1280, height: 800)
        let shots: [(MainTab, String, NSAppearance.Name)] = [
            (.zones, "1-zones", .aqua), (.shortcuts, "2-shortcuts", .darkAqua), (.snapping, "3-snapping", .aqua),
        ]
        for (tab, name, appearance) in shots {
            model.tab = tab
            model.selectedZoneID = tab == .zones ? FixtureData.preview.id : nil
            try renderOffscreen(MainWindow(model: model), size: size, appearance: appearance, settle: 0.8,
                                hideZoom: false, to: listingDir.appendingPathComponent("\(name).png"))
        }
    }

    /// Draws a view in a window that is never shown, at 2x. The window reports itself as key so controls draw
    /// as they do in the front window.
    private static func renderOffscreen<V: View>(_ view: V, size: CGSize, appearance: NSAppearance.Name,
                                                 settle: TimeInterval, hideZoom: Bool, to url: URL) throws {
        let window = OffscreenWindow(contentRect: NSRect(origin: .zero, size: size),
                                     styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                     backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: appearance)
        if hideZoom {
            window.standardWindowButton(.miniaturizeButton)?.isHidden = true
            window.standardWindowButton(.zoomButton)?.isHidden = true
        }
        window.contentView = NSHostingView(rootView: view.frame(width: size.width, height: size.height)
            .environment(\.controlActiveState, .key))
        RunLoop.main.run(until: Date().addingTimeInterval(settle))
        guard let frameView = window.contentView?.superview else { return }
        frameView.layoutSubtreeIfNeeded()
        let bounds = frameView.bounds
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(bounds.width * 2), pixelsHigh: Int(bounds.height * 2),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return }
        rep.size = bounds.size
        NSAppearance(named: appearance)!.performAsCurrentDrawingAppearance {
            frameView.cacheDisplay(in: bounds, to: rep)
        }
        try rep.representation(using: .png, properties: [:])?.write(to: url)
        window.close()
    }

    private final class OffscreenWindow: NSWindow {
        override var isKeyWindow: Bool { true }
        override var isMainWindow: Bool { true }
    }
}

extension AccessibilityMonitor {
    /// Snapshots only: shows the window as it looks with the permission granted or missing.
    func debugSetTrusted(_ value: Bool) { debugOverride = value }
}
#endif
