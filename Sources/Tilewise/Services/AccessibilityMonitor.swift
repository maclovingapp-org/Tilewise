import AppKit
import ApplicationServices
import Observation

/// Whether Tilewise may use the Accessibility API, kept current without polling: macOS posts
/// `com.apple.accessibility.api` when the list in Privacy & Security › Accessibility changes, and the app
/// checks again when it becomes active.
@Observable
final class AccessibilityMonitor {
    private(set) var isTrusted: Bool
    @ObservationIgnored var onChange: ((Bool) -> Void)?
    @ObservationIgnored private var observers: [any NSObjectProtocol] = []

    static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!

    init(trusted: Bool? = nil) {
        isTrusted = trusted ?? AXIsProcessTrusted()
    }

    #if DEBUG
    /// Snapshots only: draw the interface as if the permission were granted or missing.
    @ObservationIgnored var debugOverride: Bool? {
        didSet { if let debugOverride { isTrusted = debugOverride } }
    }
    #endif

    func start() {
        let distributed = DistributedNotificationCenter.default()
        observers.append(distributed.addObserver(forName: Notification.Name("com.apple.accessibility.api"), object: nil, queue: .main) { [weak self] _ in
            // The new value is visible a moment after the notification.
            MainActor.assumeIsolated {
                self?.refresh(after: 0.3)
                self?.refresh(after: 1.5)
            }
        })
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        })
    }

    func refresh(after delay: TimeInterval = 0) {
        guard delay > 0 else { update(AXIsProcessTrusted()); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            MainActor.assumeIsolated { self?.update(AXIsProcessTrusted()) }
        }
    }

    private func update(_ value: Bool) {
        guard value != isTrusted else { return }
        isTrusted = value
        Log.app.notice("Accessibility \(value ? "granted" : "not granted", privacy: .public)")
        onChange?(value)
    }

    /// Adds Tilewise to the Accessibility list (without the system alert) and opens that pane.
    func openSettings() {
        let options = ["AXTrustedCheckOptionPrompt": false] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        NSWorkspace.shared.open(Self.settingsURL)
    }
}
