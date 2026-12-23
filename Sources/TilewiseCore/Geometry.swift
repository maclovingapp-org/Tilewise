import CoreGraphics

/// The one place where Tilewise converts between the two coordinate systems macOS uses for screens.
///
/// - **AppKit** (`NSScreen.frame`, `NSEvent.mouseLocation`, `NSWindow.frame`): origin at the bottom left of
///   the primary display, y grows upwards.
/// - **Accessibility / Quartz** (`kAXPositionAttribute`, `CGWindowListCopyWindowInfo`, `CGEvent.location`):
///   origin at the top left of the primary display, y grows downwards.
///
/// Everything in TilewiseCore works in Accessibility coordinates ("AX"), because that is what windows are
/// moved with. Only screen frames and the overlay panel cross over, through these functions.
public enum ScreenSpace {
    /// Converts a rect from AppKit global coordinates to Accessibility global coordinates.
    /// `primaryHeight` is the height of the primary display (`NSScreen.screens[0].frame.height`).
    public static func axRect(fromAppKit rect: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    /// Converts a rect from Accessibility global coordinates to AppKit global coordinates.
    /// The conversion is its own inverse; the two names exist so call sites say which way they go.
    public static func appKitRect(fromAX rect: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    public static func axPoint(fromAppKit point: CGPoint, primaryHeight: CGFloat) -> CGPoint {
        CGPoint(x: point.x, y: primaryHeight - point.y)
    }

    public static func appKitPoint(fromAX point: CGPoint, primaryHeight: CGFloat) -> CGPoint {
        CGPoint(x: point.x, y: primaryHeight - point.y)
    }
}

public extension CGRect {
    /// Whether two rects are the same within `tolerance` points on every edge. Apps round sizes to whole
    /// points or to their own resize steps, so exact comparison is never right for window frames.
    func isClose(to other: CGRect, tolerance: CGFloat = 2) -> Bool {
        abs(minX - other.minX) <= tolerance && abs(minY - other.minY) <= tolerance
            && abs(width - other.width) <= tolerance && abs(height - other.height) <= tolerance
    }

    var center: CGPoint { CGPoint(x: midX, y: midY) }

    /// The area two rects share, or 0.
    func overlapArea(with other: CGRect) -> CGFloat {
        let i = intersection(other)
        return i.isNull ? 0 : i.width * i.height
    }

    /// Rounded to whole points, keeping edges where they were (so neighbouring tiles still meet).
    var roundedToPoints: CGRect {
        let x0 = minX.rounded(), y0 = minY.rounded(), x1 = maxX.rounded(), y1 = maxY.rounded()
        return CGRect(x: x0, y: y0, width: max(0, x1 - x0), height: max(0, y1 - y0))
    }
}
