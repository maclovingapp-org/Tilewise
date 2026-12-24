import AppKit
import ApplicationServices
import TilewiseCore

/// "Always open in a zone": for each app with that rule, listens for its new windows (an Accessibility
/// observer on that app only) and places each new window in the zone. Apps without a rule are never observed.
final class AppRuleObserver {
    private struct Watch {
        let observer: AXObserver
        let app: AXUIElement
    }

    private var watches: [pid_t: Watch] = [:]
    private var workspaceObservers: [any NSObjectProtocol] = []
    private let settings: SettingsStore
    private let engine: WindowEngine
    private var isRunning = false

    init(settings: SettingsStore, engine: WindowEngine) {
        self.settings = settings
        self.engine = engine
    }

    func start() {
        guard !isRunning else { return }
        isRunning = true
        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers.append(center.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated { if let app { self?.watchIfNeeded(app) } }
        })
        workspaceObservers.append(center.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated { if let app { self?.unwatch(app.processIdentifier) } }
        })
        rulesChanged()
    }

    func stop() {
        isRunning = false
        workspaceObservers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        workspaceObservers.removeAll()
        for pid in Array(watches.keys) { unwatch(pid) }
    }

    /// Call when the exceptions change: watches exactly the running apps that have a zone rule.
    func rulesChanged() {
        guard isRunning else { return }
        let wanted = Set(zoneRules.keys)
        for (pid, _) in watches {
            let bundleID = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier
            if bundleID == nil || !wanted.contains(bundleID!) { unwatch(pid) }
        }
        for app in NSWorkspace.shared.runningApplications { watchIfNeeded(app) }
    }

    private var zoneRules: [String: UUID] {
        var rules: [String: UUID] = [:]
        for exception in settings.settings.exceptions {
            if case let .openInZone(_, zoneID) = exception.rule { rules[exception.bundleID] = zoneID }
        }
        return rules
    }

    private func watchIfNeeded(_ app: NSRunningApplication, attempt: Int = 1) {
        guard let bundleID = app.bundleIdentifier, zoneRules[bundleID] != nil,
              watches[app.processIdentifier] == nil, app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
        let pid = app.processIdentifier
        var observer: AXObserver?
        let callback: AXObserverCallback = { _, element, _, refcon in
            guard let refcon else { return }
            let me = Unmanaged<AppRuleObserver>.fromOpaque(refcon).takeUnretainedValue()
            nonisolated(unsafe) let window = element
            MainActor.assumeIsolated { me.windowCreated(window) }
        }
        guard AXObserverCreate(pid, callback, &observer) == .success, let observer else { return }
        let appElement = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(appElement, AXWindow.messagingTimeout)
        let status = AXObserverAddNotification(observer, appElement, kAXWindowCreatedNotification as CFString,
                                               Unmanaged.passUnretained(self).toOpaque())
        guard status == .success else {
            // An app that is still starting often can't answer yet: ask again a few times, then leave it.
            if status == .cannotComplete, attempt < 6 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                    MainActor.assumeIsolated {
                        guard let self, self.isRunning, !app.isTerminated else { return }
                        self.watchIfNeeded(app, attempt: attempt + 1)
                    }
                }
            }
            return
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        watches[pid] = Watch(observer: observer, app: appElement)
        Log.engine.info("Watching new windows of \(bundleID, privacy: .public)")
    }

    private func unwatch(_ pid: pid_t) {
        guard let watch = watches.removeValue(forKey: pid) else { return }
        AXObserverRemoveNotification(watch.observer, watch.app, kAXWindowCreatedNotification as CFString)
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(watch.observer), .defaultMode)
    }

    private func windowCreated(_ element: AXUIElement) {
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        guard let bundleID = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier,
              let zoneID = zoneRules[bundleID] else { return }
        AXUIElementSetMessagingTimeout(element, AXWindow.messagingTimeout)
        let window = AXWindow(element: element, pid: pid)
        // Give the app a moment to finish setting the window up (its own frame restoration runs first).
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, window.isArrangeable, !window.isFullScreen, let frame = window.frame else { return }
                self.engine.place(window, target: .zone(zoneID), current: frame)
            }
        }
    }
}
