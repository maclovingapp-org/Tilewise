import AppKit
import CoreGraphics
import Observation
import TilewiseCore

/// The connected displays, in Accessibility coordinates. Reads `NSScreen` fresh for every window move (it is
/// cheap and always reflects the Dock and the menu bar as they are now) and publishes the arrangement for
/// the zone editor when displays change.
@Observable
final class DisplayService {
    private(set) var arrangement: DisplayArrangement
    @ObservationIgnored private var observer: (any NSObjectProtocol)?
    @ObservationIgnored private let fixture: DisplayArrangement?
    @ObservationIgnored var onChange: (() -> Void)?

    /// - Parameter fixture: displays to show in the zone editor instead of the real ones (Debug fixture mode).
    init(fixture: DisplayArrangement? = nil) {
        self.fixture = fixture
        arrangement = fixture ?? Self.read()
    }

    func start() {
        observer = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    func refresh() {
        let next = fixture ?? Self.read()
        if next != arrangement {
            arrangement = next
            Log.app.info("Displays changed: \(next.displays.count, privacy: .public) connected")
            onChange?()
        }
    }

    /// The real displays right now, for moving windows (never the fixture).
    func current() -> DisplayArrangement { Self.read() }

    static func read() -> DisplayArrangement {
        let screens = NSScreen.screens
        guard let primary = screens.first else { return DisplayArrangement([]) }
        let primaryHeight = primary.frame.height
        return DisplayArrangement(screens.map { screen in
            DisplayInfo(
                id: uuid(of: screen),
                name: screen.localizedName,
                frame: ScreenSpace.axRect(fromAppKit: screen.frame, primaryHeight: primaryHeight),
                visibleFrame: ScreenSpace.axRect(fromAppKit: screen.visibleFrame, primaryHeight: primaryHeight),
                scale: screen.backingScaleFactor,
                isPrimary: screen == primary,
                notchHeight: screen.safeAreaInsets.top
            )
        })
    }

    static func displayID(of screen: NSScreen) -> CGDirectDisplayID? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }

    /// The display's UUID, which stays the same across reconnects and rearrangement.
    static func uuid(of screen: NSScreen) -> String {
        guard let id = displayID(of: screen),
              let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue(),
              let string = CFUUIDCreateString(nil, uuid) as String? else {
            return "display-\(displayID(of: screen) ?? 0)"
        }
        return string
    }

    /// The `NSScreen` for a display, for placing the overlay panel.
    static func screen(for display: DisplayInfo) -> NSScreen? {
        NSScreen.screens.first { uuid(of: $0) == display.id }
    }

    static var primaryHeight: CGFloat { NSScreen.screens.first?.frame.height ?? 0 }
}
