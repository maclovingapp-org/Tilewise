import AppKit
import Observation
import TilewiseCore

/// Carries out shortcuts, drags and app rules on real windows. It only ever touches the window the person
/// acted on: the focused window of the frontmost app for a shortcut, the dragged window for a drag, a newly
/// opened window of an app with an "open in zone" rule.
@Observable
final class WindowEngine {
    /// Timing of the most recent move, for diagnostics and the performance check.
    private(set) var lastMoveMilliseconds: Double?

    @ObservationIgnored private var cycles = CycleTracker<WindowKey>()
    @ObservationIgnored private var restores = RestoreBook<WindowKey>()
    @ObservationIgnored private var ownCycles = CycleTracker<ObjectIdentifier>()
    @ObservationIgnored private var ownRestores = RestoreBook<ObjectIdentifier>()
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let displays: DisplayService
    @ObservationIgnored private let accessibility: AccessibilityMonitor
    @ObservationIgnored private var terminationObserver: (any NSObjectProtocol)?

    init(settings: SettingsStore, displays: DisplayService, accessibility: AccessibilityMonitor) {
        self.settings = settings
        self.displays = displays
        self.accessibility = accessibility
        terminationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let pid = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier
            MainActor.assumeIsolated { if let pid { self?.forget(pid: pid) } }
        }
    }

    // MARK: Shortcuts

    /// Puts the frontmost app's focused window into `target`.
    func perform(_ target: TileTarget) {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        if NSWorkspace.shared.frontmostApplication?.processIdentifier == ownPID {
            performOnOwnWindow(target)
            return
        }
        guard accessibility.isTrusted else {
            // Stop quietly; the menu explains what is missing.
            accessibility.refresh()
            return
        }
        // The app with keyboard focus right now, asked from the window server through Accessibility: it is the
        // app that received the key press, even if another app came forward a moment ago.
        guard let pid = AXWindow.focusedApplicationPID() ?? NSWorkspace.shared.frontmostApplication?.processIdentifier,
              pid != ownPID else { return }
        let bundleID = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier
        if case .ignore = settings.settings.exception(for: bundleID)?.rule { return }
        guard let window = AXWindow.focused(pid: pid) else {
            Log.engine.debug("No focused window")
            return
        }
        guard window.isArrangeable, !window.isFullScreen, !window.isMinimized, let frame = window.frame else {
            Log.engine.debug("Window left alone (full screen, minimised or not a document window)")
            return
        }
        place(window, target: target, current: frame)
    }

    /// Moves a window to a target. Returns the frame it ended up with.
    @discardableResult
    func place(_ window: AXWindow, target: TileTarget, current: CGRect) -> CGRect? {
        let key = WindowKey(window)
        let arrangement = displays.current()
        let displayID = arrangement.display(for: current)?.id ?? ""
        let step = cycles.nextStep(for: key, target: target, currentFrame: current, displayID: displayID)
        let last = cycles.entry(for: key).flatMap { $0.frame.isClose(to: current, tolerance: 4) ? ($0.target, $0.step) : nil }
        let outcome = TilePlanner.plan(target, window: current, displays: arrangement, settings: settings.settings,
                                       step: step, restoreFrame: restores.restoreFrame(for: key, current: current),
                                       lastPlacement: last)
        guard case let .move(plan) = outcome else {
            if case let .nothing(reason) = outcome { Log.engine.debug("\(target.id, privacy: .public): \(reason, privacy: .public)") }
            return nil
        }
        let result = WindowMover.move(window, to: plan.frame, visible: plan.display.visibleFrame, gaps: settings.settings.gaps)
        record(key: key, target: target, plan: plan, before: current, after: result.frame, last: last,
               tracker: &cycles, book: &restores)
        report(result, target: target)
        return result.frame
    }

    /// Places a dragged window where it was dropped.
    func placeDragged(_ window: AXWindow, target: TileTarget, frame: CGRect, display: DisplayInfo, originalFrame: CGRect) {
        let key = WindowKey(window)
        let result = WindowMover.move(window, to: frame, visible: display.visibleFrame, gaps: settings.settings.gaps)
        restores.forget(key)
        restores.noteMove(key, from: originalFrame, to: result.frame)
        cycles.record(key, target: target, step: 0, frame: result.frame, displayID: display.id)
        report(result, target: target)
    }

    /// The frame a window had before Tilewise placed it, if it is still where Tilewise put it.
    func originalFrame(of window: AXWindow, current: CGRect) -> CGRect? {
        restores.restoreFrame(for: WindowKey(window), current: current)
    }

    /// Forgets a window that the person dragged away (its earlier size has been given back).
    func forget(_ window: AXWindow) {
        let key = WindowKey(window)
        restores.forget(key)
        cycles.forget(key)
    }

    private func forget(pid: pid_t) {
        cycles.retain { $0.pid != pid }
        restores.retain { $0.pid != pid }
    }

    private func record<K: Hashable>(key: K, target: TileTarget, plan: TilePlanner.Plan, before: CGRect, after: CGRect,
                                     last: (TileTarget, Int)?, tracker: inout CycleTracker<K>, book: inout RestoreBook<K>) {
        switch target {
        case .action(.restore):
            book.forget(key)
            tracker.forget(key)
        case .action(.nextDisplay), .action(.previousDisplay):
            book.noteMove(key, from: before, to: after)
            if let last {
                tracker.record(key, target: last.0, step: last.1, frame: after, displayID: plan.display.id)
            } else {
                tracker.forget(key)
            }
        default:
            book.noteMove(key, from: before, to: after)
            tracker.record(key, target: target, step: plan.step, frame: after, displayID: plan.display.id)
        }
    }

    private func report(_ result: WindowMover.Result, target: TileTarget) {
        let ms = Double(result.elapsed.components.attoseconds) / 1e15 + Double(result.elapsed.components.seconds) * 1000
        lastMoveMilliseconds = ms
        Log.engine.info("\(target.id, privacy: .public) in \(ms, format: .fixed(precision: 1), privacy: .public) ms\(result.exact ? "" : " (app adjusted the size)", privacy: .public)")
    }

    // MARK: Tilewise's own window

    /// Shortcuts pressed while Tilewise's own window is in front move that window, through AppKit (an app can't
    /// ask itself through the Accessibility API without blocking).
    private func performOnOwnWindow(_ target: TileTarget) {
        guard let window = NSApp.keyWindow ?? NSApp.mainWindow, window.isVisible, !window.styleMask.contains(.fullScreen),
              window.styleMask.contains(.resizable) else { return }
        let primaryHeight = DisplayService.primaryHeight
        let current = ScreenSpace.axRect(fromAppKit: window.frame, primaryHeight: primaryHeight)
        let key = ObjectIdentifier(window)
        let arrangement = displays.current()
        let displayID = arrangement.display(for: current)?.id ?? ""
        let step = ownCycles.nextStep(for: key, target: target, currentFrame: current, displayID: displayID)
        let last = ownCycles.entry(for: key).flatMap { $0.frame.isClose(to: current, tolerance: 4) ? ($0.target, $0.step) : nil }
        guard case let .move(plan) = TilePlanner.plan(target, window: current, displays: arrangement, settings: settings.settings,
                                                      step: step, restoreFrame: ownRestores.restoreFrame(for: key, current: current),
                                                      lastPlacement: last) else { return }
        var frame = plan.frame
        frame.size.width = max(frame.width, window.minSize.width)
        frame.size.height = max(frame.height, window.minSize.height)
        if frame.size != plan.frame.size {
            frame.origin = LayoutEngine.correctedOrigin(actual: frame.size, requested: plan.frame, visible: plan.display.visibleFrame,
                                                        gaps: settings.settings.gaps)
        }
        window.setFrame(ScreenSpace.appKitRect(fromAX: frame, primaryHeight: primaryHeight), display: true, animate: false)
        let after = ScreenSpace.axRect(fromAppKit: window.frame, primaryHeight: primaryHeight)
        record(key: key, target: target, plan: plan, before: current, after: after, last: last, tracker: &ownCycles, book: &ownRestores)
    }
}
