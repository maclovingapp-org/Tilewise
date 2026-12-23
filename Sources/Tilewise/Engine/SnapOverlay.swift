import AppKit
import TilewiseCore

/// The drag preview: a borderless, click-through panel over one display that draws where the window will land
/// as a rounded shape in the accent colour with its size, and, with the zone key held, the display's zones.
final class SnapOverlay {
    private var panel: OverlayPanel?
    private var view: PreviewView?
    private var displayID: String?

    struct Zone: Equatable {
        var frame: CGRect
        var name: String
    }

    var isVisible: Bool { panel?.isVisible ?? false }

    /// Shows (or moves) the preview. All rects in Accessibility coordinates.
    func show(target: CGRect?, zones: [Zone], on display: DisplayInfo) {
        let panel = self.panel ?? makePanel()
        if displayID != display.id {
            displayID = display.id
            let appKit = ScreenSpace.appKitRect(fromAX: display.frame, primaryHeight: DisplayService.primaryHeight)
            panel.setFrame(appKit, display: false)
        }
        view?.update(origin: display.frame.origin, target: target, zones: zones)
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    func hide() {
        panel?.orderOut(nil)
        view?.update(origin: .zero, target: nil, zones: [])
        displayID = nil
    }

    private func makePanel() -> OverlayPanel {
        let panel = OverlayPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.level = .floating
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        // On every Space, including over full-screen apps, and never in the window cycle or Mission Control.
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle, .stationary]
        panel.setAccessibilityElement(false)
        let view = PreviewView()
        panel.contentView = view
        self.panel = panel
        self.view = view
        return panel
    }
}

private final class OverlayPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Draws in Accessibility orientation (flipped), relative to the display's top left.
final class PreviewView: NSView {
    private var origin: CGPoint = .zero
    private var target: CGRect?
    private var zones: [SnapOverlay.Zone] = []

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }

    func update(origin: CGPoint, target: CGRect?, zones: [SnapOverlay.Zone]) {
        guard origin != self.origin || target != self.target || zones != self.zones else { return }
        // Only the old and new outlines are redrawn, so the preview keeps up with the pointer.
        let old = dirtyRect(for: self.target)
        self.origin = origin
        self.target = target
        let zonesChanged = zones != self.zones
        self.zones = zones
        if zonesChanged {
            needsDisplay = true
        } else {
            if let old { setNeedsDisplay(old) }
            if let new = dirtyRect(for: target) { setNeedsDisplay(new) }
        }
    }

    private func local(_ rect: CGRect) -> CGRect { rect.offsetBy(dx: -origin.x, dy: -origin.y) }

    private func dirtyRect(for rect: CGRect?) -> CGRect? {
        rect.map { local($0).insetBy(dx: -48, dy: -48) }
    }

    override func draw(_ dirtyRect: NSRect) {
        let accent = Palette.accentNS
        let halo = NSColor.windowBackgroundColor.withAlphaComponent(0.85)

        for zone in zones {
            let r = local(zone.frame).insetBy(dx: 4, dy: 4)
            let isTarget = target.map { $0.isClose(to: zone.frame, tolerance: 1) } ?? false
            if isTarget { continue }
            let shape = NSBezierPath(roundedRect: r, xRadius: 12, yRadius: 12)
            accent.withAlphaComponent(0.06).setFill()
            shape.fill()
            stroke(shape, color: halo, width: 3, dash: nil)
            stroke(shape, color: accent.withAlphaComponent(0.8), width: 1.5, dash: [6, 4])
            drawLabel(zone.name, at: CGPoint(x: r.minX + 12, y: r.minY + 12), anchor: .topLeft)
        }

        guard let target else { return }
        let r = local(target).insetBy(dx: 4, dy: 4)
        let shape = NSBezierPath(roundedRect: r, xRadius: 12, yRadius: 12)
        accent.withAlphaComponent(0.18).setFill()
        shape.fill()
        stroke(shape, color: halo, width: 4, dash: nil)
        stroke(shape, color: accent, width: 2, dash: nil)
        let name = zones.first { $0.frame.isClose(to: target, tolerance: 1) }?.name
        let size = "\(Int(target.width)) × \(Int(target.height))"
        drawLabel(name.map { "\($0)  \(size)" } ?? size, at: CGPoint(x: r.midX, y: r.minY + 14), anchor: .top)
    }

    private func stroke(_ path: NSBezierPath, color: NSColor, width: CGFloat, dash: [CGFloat]?) {
        let path = path.copy() as! NSBezierPath
        path.lineWidth = width
        if let dash { path.setLineDash(dash, count: dash.count, phase: 0) }
        color.setStroke()
        path.stroke()
    }

    private enum Anchor { case top, topLeft }

    private func drawLabel(_ text: String, at point: CGPoint, anchor: Anchor) {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: TextRole.label.nsFont(),
            .foregroundColor: NSColor.labelColor,
        ]
        let string = NSAttributedString(string: text, attributes: attributes)
        let size = string.size()
        let padX: CGFloat = 10, padY: CGFloat = 4
        var box = CGRect(x: point.x, y: point.y, width: size.width + padX * 2, height: size.height + padY * 2)
        if anchor == .top { box.origin.x -= box.width / 2 }
        let shape = NSBezierPath(roundedRect: box, xRadius: box.height / 2, yRadius: box.height / 2)
        NSColor.windowBackgroundColor.withAlphaComponent(0.95).setFill()
        shape.fill()
        NSColor.separatorColor.setStroke()
        shape.lineWidth = 1
        shape.stroke()
        string.draw(at: CGPoint(x: box.minX + padX, y: box.minY + padY))
    }
}
