import AppKit
import Observation

/// Whether macOS's own "Drag windows to screen edges to tile" is on (System Settings › Desktop & Dock ›
/// Windows). When it is, macOS tiles a window dragged to an edge after Tilewise has snapped it, so the two
/// fight. Tilewise never changes the setting; it says so in the Snapping tab and opens the right pane.
/// Read when Tilewise becomes active (the person comes back from System Settings).
@Observable
final class SystemTiling {
    private(set) var tilesByEdgeDrag: Bool
    @ObservationIgnored private var observer: (any NSObjectProtocol)?

    static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.Desktop-Settings.extension")!

    init() {
        tilesByEdgeDrag = Self.read()
    }

    func start() {
        observer = NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    func refresh() {
        let now = Self.read()
        if now != tilesByEdgeDrag { tilesByEdgeDrag = now }
    }

    func openSettings() {
        NSWorkspace.shared.open(Self.settingsURL)
    }

    /// macOS leaves the key out until the person changes it; out means on.
    static func read() -> Bool {
        let domain = "com.apple.WindowManager" as CFString
        CFPreferencesAppSynchronize(domain)
        guard let value = CFPreferencesCopyAppValue("EnableTilingByEdgeDrag" as CFString, domain) else { return true }
        return (value as? NSNumber)?.boolValue ?? true
    }
}
