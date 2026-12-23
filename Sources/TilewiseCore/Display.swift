import CoreGraphics

/// A connected display as Tilewise sees it, in Accessibility coordinates.
public struct DisplayInfo: Equatable, Sendable, Identifiable {
    /// A stable identifier that survives reconnects and rearrangement (the display's UUID), so zones drawn for
    /// a display come back when it does.
    public var id: String
    public var name: String
    /// The whole display.
    public var frame: CGRect
    /// The part windows may use: without the menu bar (and the notch area), and without the Dock when it is
    /// not hidden, on whichever side it is.
    public var visibleFrame: CGRect
    /// Backing scale (2 for Retina).
    public var scale: CGFloat
    public var isPrimary: Bool
    /// Height of the camera housing area at the top, 0 on displays without a notch.
    public var notchHeight: CGFloat

    public init(id: String, name: String, frame: CGRect, visibleFrame: CGRect, scale: CGFloat = 2,
                isPrimary: Bool = false, notchHeight: CGFloat = 0) {
        self.id = id
        self.name = name
        self.frame = frame
        self.visibleFrame = visibleFrame
        self.scale = scale
        self.isPrimary = isPrimary
        self.notchHeight = notchHeight
    }

    /// "1512 × 982" in points.
    public var sizeDescription: String {
        "\(Int(frame.width.rounded())) × \(Int(frame.height.rounded()))"
    }
}

/// The displays in their arrangement, ordered left to right (then top to bottom), which is the order
/// "Next Display" walks through.
public struct DisplayArrangement: Equatable, Sendable {
    public let displays: [DisplayInfo]

    public init(_ displays: [DisplayInfo]) {
        self.displays = displays.sorted {
            if abs($0.frame.minX - $1.frame.minX) > 0.5 { return $0.frame.minX < $1.frame.minX }
            return $0.frame.minY < $1.frame.minY
        }
    }

    public var isEmpty: Bool { displays.isEmpty }

    public func display(id: String) -> DisplayInfo? { displays.first { $0.id == id } }

    /// The display under a point, or the nearest one when the point is in a gap between displays.
    public func display(containing point: CGPoint) -> DisplayInfo? {
        if let hit = displays.first(where: { $0.frame.contains(point) }) { return hit }
        return displays.min { distance(point, $0.frame) < distance(point, $1.frame) }
    }

    /// The display a window belongs to: the one showing most of it, or the one nearest its centre.
    public func display(for windowFrame: CGRect) -> DisplayInfo? {
        let best = displays.max { $0.frame.overlapArea(with: windowFrame) < $1.frame.overlapArea(with: windowFrame) }
        if let best, best.frame.overlapArea(with: windowFrame) > 0 { return best }
        return display(containing: windowFrame.center)
    }

    public func next(after display: DisplayInfo) -> DisplayInfo? { step(from: display, by: 1) }
    public func previous(before display: DisplayInfo) -> DisplayInfo? { step(from: display, by: -1) }

    private func step(from display: DisplayInfo, by delta: Int) -> DisplayInfo? {
        guard displays.count > 1, let index = displays.firstIndex(where: { $0.id == display.id }) else { return nil }
        let count = displays.count
        return displays[((index + delta) % count + count) % count]
    }

    private func distance(_ p: CGPoint, _ r: CGRect) -> CGFloat {
        let dx = max(r.minX - p.x, 0, p.x - r.maxX)
        let dy = max(r.minY - p.y, 0, p.y - r.maxY)
        return (dx * dx + dy * dy).squareRoot()
    }
}
