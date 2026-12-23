import AppKit
import TilewiseCore

/// Moves and resizes one window: set, read back, correct once. No retry loops.
enum WindowMover {
    struct Result {
        /// The frame the window really has afterwards.
        var frame: CGRect
        /// Whether the app accepted the requested frame (within a point or two).
        var exact: Bool
        var elapsed: Duration
    }

    /// - Parameters:
    ///   - frame: the requested frame, Accessibility coordinates.
    ///   - visible: the destination display's usable area, for the one correction.
    static func move(_ window: AXWindow, to frame: CGRect, visible: CGRect, gaps: Gaps) -> Result {
        let clock = ContinuousClock()
        let start = clock.now
        let result: CGRect = window.withEnhancedUIOff {
            if window.isSizeSettable {
                // Size, position, size: the first size lets the window fit where it is going (moving to a
                // smaller display), the second applies the size the destination allows.
                window.setSize(frame.size)
                window.setPosition(frame.origin)
                window.setSize(frame.size)
            } else if let current = window.frame {
                // A window that can't be resized is placed as well as its fixed size allows.
                window.setPosition(LayoutEngine.correctedOrigin(actual: current.size, requested: frame, visible: visible, gaps: gaps))
                return window.frame ?? frame
            } else {
                window.setPosition(frame.origin)
            }
            guard var actual = window.frame else { return frame }
            if !actual.isClose(to: frame, tolerance: 1) {
                // A minimum size or resize steps: keep it against the edges it was meant for, once.
                let corrected = LayoutEngine.correctedOrigin(actual: actual.size, requested: frame, visible: visible, gaps: gaps)
                if abs(corrected.x - actual.minX) > 0.5 || abs(corrected.y - actual.minY) > 0.5 {
                    window.setPosition(corrected)
                    actual = window.frame ?? CGRect(origin: corrected, size: actual.size)
                }
            }
            return actual
        }
        return Result(frame: result, exact: result.isClose(to: frame, tolerance: 2), elapsed: clock.now - start)
    }
}
