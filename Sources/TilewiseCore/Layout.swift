import CoreGraphics

/// Space between tiled windows and at the screen's edges, in points.
public struct Gaps: Codable, Equatable, Sendable {
    /// Between two windows that meet.
    public var inner: Double
    /// Between a window and the edge of the usable screen.
    public var outer: Double

    public init(inner: Double = 0, outer: Double = 0) {
        self.inner = inner
        self.outer = outer
    }

    public static let none = Gaps()
    public static let range: ClosedRange<Double> = 0...64

    public func clamped() -> Gaps {
        Gaps(inner: min(max(inner, Self.range.lowerBound), Self.range.upperBound),
             outer: min(max(outer, Self.range.lowerBound), Self.range.upperBound))
    }
}

/// Turns positions into window frames. Pure geometry in Accessibility coordinates.
public enum LayoutEngine {
    /// The share of the usable screen "Almost Maximise" fills, centred.
    public static let almostMaximizeFraction: CGFloat = 0.92

    /// Places a unit rect (fractions of the usable area, origin top left) inside `visible`, applying gaps:
    /// an edge that lies on the screen's edge gets the outer gap, an edge shared with a neighbouring tile gets
    /// half the inner gap, so two tiles end up exactly `inner` apart. Edges land on whole points.
    public static func frame(unit: CGRect, in visible: CGRect, gaps: Gaps = .none) -> CGRect {
        let g = gaps.clamped()
        let epsilon: CGFloat = 0.0001
        func inset(atEdge: Bool) -> CGFloat { atEdge ? g.outer : g.inner / 2 }

        let left = inset(atEdge: unit.minX <= epsilon)
        let right = inset(atEdge: unit.maxX >= 1 - epsilon)
        let top = inset(atEdge: unit.minY <= epsilon)
        let bottom = inset(atEdge: unit.maxY >= 1 - epsilon)

        let x0 = visible.minX + unit.minX * visible.width + left
        let x1 = visible.minX + unit.maxX * visible.width - right
        let y0 = visible.minY + unit.minY * visible.height + top
        let y1 = visible.minY + unit.maxY * visible.height - bottom
        return CGRect(x: x0, y: y0, width: max(1, x1 - x0), height: max(1, y1 - y0)).roundedToPoints
    }

    /// The frame for a fixed-area action, or nil for actions that depend on the window (centre, restore,
    /// almost maximise, displays).
    public static func frame(for action: TileAction, step: Int = 0, in visible: CGRect, gaps: Gaps = .none) -> CGRect? {
        guard let unit = action.unitRect(step: step) else { return nil }
        return frame(unit: unit, in: visible, gaps: gaps)
    }

    /// "Almost Maximise": most of the usable area, centred, never closer to the edges than the outer gap.
    public static func almostMaximized(in visible: CGRect, gaps: Gaps = .none) -> CGRect {
        let usable = visible.insetBy(dx: gaps.clamped().outer, dy: gaps.clamped().outer)
        let w = usable.width * almostMaximizeFraction, h = usable.height * almostMaximizeFraction
        return CGRect(x: usable.midX - w / 2, y: usable.midY - h / 2, width: w, height: h).roundedToPoints
    }

    /// "Centre": keeps the window's size (shrunk to fit if needed) and centres it in the usable area.
    public static func centered(size: CGSize, in visible: CGRect, gaps: Gaps = .none) -> CGRect {
        let usable = visible.insetBy(dx: gaps.clamped().outer, dy: gaps.clamped().outer)
        let w = min(size.width, usable.width), h = min(size.height, usable.height)
        return CGRect(x: usable.midX - w / 2, y: usable.midY - h / 2, width: w, height: h).roundedToPoints
    }

    /// Moves a frame onto another display, keeping its place and size in proportion to the usable area,
    /// shrunk to fit if the other display is smaller.
    public static func proportional(_ frame: CGRect, from source: CGRect, to destination: CGRect) -> CGRect {
        guard source.width > 0, source.height > 0 else { return fit(frame, in: destination) }
        let unit = CGRect(x: (frame.minX - source.minX) / source.width,
                          y: (frame.minY - source.minY) / source.height,
                          width: frame.width / source.width,
                          height: frame.height / source.height)
        let mapped = CGRect(x: destination.minX + unit.minX * destination.width,
                            y: destination.minY + unit.minY * destination.height,
                            width: unit.width * destination.width,
                            height: unit.height * destination.height)
        return fit(mapped, in: destination).roundedToPoints
    }

    /// The frame moved (and if necessary shrunk) so it lies inside `area`.
    public static func fit(_ frame: CGRect, in area: CGRect) -> CGRect {
        let w = min(frame.width, area.width), h = min(frame.height, area.height)
        let x = min(max(frame.minX, area.minX), area.maxX - w)
        let y = min(max(frame.minY, area.minY), area.maxY - h)
        return CGRect(x: x, y: y, width: w, height: h)
    }

    /// Where to put a window that came out a different size than asked (a minimum size, resize steps): keep it
    /// against the screen edges the requested frame touched, otherwise centred on the requested frame, and
    /// inside the usable area when it fits. Used once after reading the size back; never in a loop.
    public static func correctedOrigin(actual size: CGSize, requested: CGRect, visible: CGRect, gaps: Gaps = .none) -> CGPoint {
        let edge = gaps.clamped().outer + 1
        let touchesLeft = requested.minX <= visible.minX + edge
        let touchesRight = requested.maxX >= visible.maxX - edge
        let touchesTop = requested.minY <= visible.minY + edge
        let touchesBottom = requested.maxY >= visible.maxY - edge

        var x: CGFloat
        if touchesRight && !touchesLeft { x = requested.maxX - size.width }
        else if touchesLeft && !touchesRight { x = requested.minX }
        else { x = requested.midX - size.width / 2 }

        var y: CGFloat
        if touchesBottom && !touchesTop { y = requested.maxY - size.height }
        else if touchesTop && !touchesBottom { y = requested.minY }
        else { y = requested.midY - size.height / 2 }

        if size.width <= visible.width { x = min(max(x, visible.minX), visible.maxX - size.width) }
        else { x = visible.minX }
        if size.height <= visible.height { y = min(max(y, visible.minY), visible.maxY - size.height) }
        else { y = visible.minY }
        return CGPoint(x: x.rounded(), y: y.rounded())
    }
}
