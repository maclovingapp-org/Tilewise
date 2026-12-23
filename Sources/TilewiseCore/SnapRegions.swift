import CoreGraphics

/// Where a dragged window lands when the pointer reaches a screen edge or corner.
///
/// - Left or right edge: that half.
/// - Top edge: maximise.
/// - Bottom edge: the first, centre or last third, by where along the edge the pointer is.
/// - Within `cornerLength` of a corner, along either edge: that quarter.
public struct SnapRegions: Equatable, Sendable {
    /// How close to an edge the pointer must come, in points.
    public var edgeThreshold: CGFloat
    /// How far from a corner, along an edge, still counts as the corner.
    public var cornerLength: CGFloat

    public init(edgeThreshold: CGFloat = 5, cornerLength: CGFloat = 96) {
        self.edgeThreshold = edgeThreshold
        self.cornerLength = cornerLength
    }

    public static let standard = SnapRegions()

    /// The action for a pointer at `cursor` on a display whose whole frame is `screen` (both in Accessibility
    /// coordinates), or nil when the pointer is not at an edge.
    public func action(cursor: CGPoint, screen: CGRect) -> TileAction? {
        guard screen.insetBy(dx: -1, dy: -1).contains(cursor) else { return nil }
        let atLeft = cursor.x <= screen.minX + edgeThreshold
        let atRight = cursor.x >= screen.maxX - 1 - edgeThreshold
        let atTop = cursor.y <= screen.minY + edgeThreshold
        let atBottom = cursor.y >= screen.maxY - 1 - edgeThreshold
        guard atLeft || atRight || atTop || atBottom else { return nil }

        let corner = min(cornerLength, screen.width / 4, screen.height / 4)
        let nearLeft = cursor.x <= screen.minX + corner
        let nearRight = cursor.x >= screen.maxX - corner
        let nearTop = cursor.y <= screen.minY + corner
        let nearBottom = cursor.y >= screen.maxY - corner

        if (atLeft && nearTop) || (atTop && nearLeft) { return .topLeftQuarter }
        if (atRight && nearTop) || (atTop && nearRight) { return .topRightQuarter }
        if (atLeft && nearBottom) || (atBottom && nearLeft) { return .bottomLeftQuarter }
        if (atRight && nearBottom) || (atBottom && nearRight) { return .bottomRightQuarter }
        if atLeft { return .leftHalf }
        if atRight { return .rightHalf }
        if atTop { return .maximize }
        // Bottom edge: thirds by position.
        let fraction = (cursor.x - screen.minX) / screen.width
        if fraction < 1.0 / 3.0 { return .firstThird }
        if fraction < 2.0 / 3.0 { return .centerThird }
        return .lastThird
    }
}
