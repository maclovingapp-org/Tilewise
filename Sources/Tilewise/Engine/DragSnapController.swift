import AppKit
import TilewiseCore

/// Drag to snap. Watches the mouse with a global event monitor (no Input Monitoring; the drag itself is read
/// through Accessibility, which Tilewise already has), notices when a window is being moved, shows the preview
/// at screen edges or over zones, and places the window on release.
///
/// Cost when idle: nothing runs until the mouse button goes down. A plain click costs nothing; the window under
/// the pointer is looked up only once the pointer starts dragging.
final class DragSnapController {
    private enum Phase {
        case idle
        /// Button down; nothing known yet.
        case pressed
        /// Dragging something; finding out whether it is a window being moved.
        case probing(window: AXWindow, start: CGRect, checks: Int, lastCheck: ContinuousClock.Instant)
        /// A window is being moved.
        case moving(window: AXWindow, original: CGRect)
        /// Not a window move (a resize, a selection, a drag inside a document): ignored until the button is up.
        case ignoring
    }

    private var phase: Phase = .idle
    private var monitor: Any?
    private var target: (target: TileTarget, frame: CGRect, display: DisplayInfo)?
    private let overlay = SnapOverlay()
    private let clock = ContinuousClock()

    private let settings: SettingsStore
    private let displays: DisplayService
    private let engine: WindowEngine

    init(settings: SettingsStore, displays: DisplayService, engine: WindowEngine) {
        self.settings = settings
        self.displays = displays
        self.engine = engine
    }

    var isRunning: Bool { monitor != nil }

    func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp, .flagsChanged]) { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
        }
        Log.drag.info("Drag monitor on")
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        phase = .idle
        overlay.hide()
        Log.drag.info("Drag monitor off")
    }

    private var isEnabled: Bool {
        let drag = settings.settings.drag
        return drag.snapToEdges || drag.zoneModifier != .none || drag.restoreSizeOnDragAway
    }

    private func handle(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            phase = isEnabled ? .pressed : .ignoring
        case .leftMouseDragged:
            dragged(event)
        case .leftMouseUp:
            released()
        case .flagsChanged:
            if case .moving = phase { updateTarget(held: HotKeyService.modifiers(from: event.modifierFlags)) }
        default:
            break
        }
    }

    private var cursor: CGPoint {
        ScreenSpace.axPoint(fromAppKit: NSEvent.mouseLocation, primaryHeight: DisplayService.primaryHeight)
    }

    private func dragged(_ event: NSEvent) {
        switch phase {
        case .idle, .ignoring:
            return
        case .pressed:
            guard let window = AXWindow.at(cursor), window.pid != ProcessInfo.processInfo.processIdentifier,
                  window.isArrangeable, !window.isFullScreen, let frame = window.frame else {
                phase = .ignoring
                return
            }
            if let bundleID = NSRunningApplication(processIdentifier: window.pid)?.bundleIdentifier,
               case .ignore = settings.settings.exception(for: bundleID)?.rule {
                phase = .ignoring
                return
            }
            phase = .probing(window: window, start: frame, checks: 0, lastCheck: clock.now)
        case let .probing(window, start, checks, lastCheck):
            // Read the window's frame at most once per frame of the display until it is clear what kind of drag this is.
            guard clock.now - lastCheck >= .milliseconds(12) else { return }
            guard let now = window.frame else { phase = .ignoring; return }
            if abs(now.width - start.width) > 1 || abs(now.height - start.height) > 1 {
                phase = .ignoring // a resize
            } else if abs(now.minX - start.minX) > 2 || abs(now.minY - start.minY) > 2 {
                beganMoving(window, start: start, now: now)
            } else if checks > 30 {
                phase = .ignoring // dragging inside the window, not the window
            } else {
                phase = .probing(window: window, start: start, checks: checks + 1, lastCheck: clock.now)
            }
        case .moving:
            updateTarget(held: HotKeyService.modifiers(from: event.modifierFlags))
        }
    }

    private func beganMoving(_ window: AXWindow, start: CGRect, now: CGRect) {
        var original = start
        if settings.settings.drag.restoreSizeOnDragAway, let earlier = engine.originalFrame(of: window, current: start),
           earlier.size != start.size {
            // Dragging a placed window away gives it back its earlier size, under the pointer.
            let restored = DragRestore.frame(restoring: earlier.size, from: now, cursor: cursor)
            window.setSize(restored.size)
            window.setPosition(restored.origin)
            engine.forget(window)
            original = earlier
            Log.drag.info("Gave a dragged window its earlier size back")
        }
        phase = .moving(window: window, original: original)
        updateTarget(held: HotKeyService.modifiers(from: NSEvent.modifierFlags))
    }

    private func updateTarget(held: KeyModifiers) {
        let arrangement = displays.current()
        let point = cursor
        let s = settings.settings
        let next = TilePlanner.dragTarget(cursor: point, displays: arrangement, settings: s, held: held)
        target = next

        let zoneKeyHeld = s.drag.zoneModifier != .none && s.drag.zoneModifier.isSatisfied(by: held)
        guard let display = next?.display ?? arrangement.display(containing: point) else { overlay.hide(); return }
        var zones: [SnapOverlay.Zone] = []
        if zoneKeyHeld, let layout = s.layout(for: display.id) {
            zones = layout.zones.map {
                SnapOverlay.Zone(frame: LayoutEngine.frame(unit: layout.unitRect(for: $0.cells), in: display.visibleFrame, gaps: s.gaps),
                                 name: $0.name)
            }
        }
        if next == nil && zones.isEmpty {
            overlay.hide()
        } else {
            overlay.show(target: next?.frame, zones: zones, on: display)
        }
    }

    private func released() {
        defer {
            phase = .idle
            target = nil
            overlay.hide()
        }
        guard case let .moving(window, original) = phase, let target else { return }
        // Let the window server finish the drag before placing the window.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) { [engine] in
            MainActor.assumeIsolated {
                engine.placeDragged(window, target: target.target, frame: target.frame, display: target.display, originalFrame: original)
                window.raise()
            }
        }
    }
}
