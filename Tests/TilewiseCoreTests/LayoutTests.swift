import CoreGraphics
import Testing
@testable import TilewiseCore

@Suite("Layouts and gaps")
struct LayoutTests {
    let visible = Fixtures.builtIn.visibleFrame // (0, 38, 1512, 876)

    @Test("Halves without gaps split the usable area exactly")
    func halves() {
        #expect(LayoutEngine.frame(for: .leftHalf, in: visible) == CGRect(x: 0, y: 38, width: 756, height: 876))
        #expect(LayoutEngine.frame(for: .rightHalf, in: visible) == CGRect(x: 756, y: 38, width: 756, height: 876))
        #expect(LayoutEngine.frame(for: .topHalf, in: visible) == CGRect(x: 0, y: 38, width: 1512, height: 438))
        #expect(LayoutEngine.frame(for: .bottomHalf, in: visible) == CGRect(x: 0, y: 476, width: 1512, height: 438))
    }

    @Test("Thirds and two thirds tile without overlap")
    func thirds() {
        let a = LayoutEngine.frame(for: .firstThird, in: visible)!
        let b = LayoutEngine.frame(for: .centerThird, in: visible)!
        let c = LayoutEngine.frame(for: .lastThird, in: visible)!
        #expect(a == CGRect(x: 0, y: 38, width: 504, height: 876))
        #expect(a.maxX == b.minX && b.maxX == c.minX && c.maxX == visible.maxX)
        let two = LayoutEngine.frame(for: .firstTwoThirds, in: visible)!
        #expect(two.maxX == b.maxX)
        #expect(LayoutEngine.frame(for: .lastTwoThirds, in: visible)!.minX == b.minX)
    }

    @Test("Quarters meet in the middle")
    func quarters() {
        let tl = LayoutEngine.frame(for: .topLeftQuarter, in: visible)!
        let br = LayoutEngine.frame(for: .bottomRightQuarter, in: visible)!
        #expect(tl == CGRect(x: 0, y: 38, width: 756, height: 438))
        #expect(br == CGRect(x: 756, y: 476, width: 756, height: 438))
    }

    @Test("Gaps: outer at screen edges, inner split between neighbours")
    func gaps() {
        let g = Gaps(inner: 10, outer: 16)
        let left = LayoutEngine.frame(for: .leftHalf, in: visible, gaps: g)!
        let right = LayoutEngine.frame(for: .rightHalf, in: visible, gaps: g)!
        #expect(left.minX == 16)
        #expect(left.minY == CGFloat(54))
        #expect(left.maxY == visible.maxY - 16)
        #expect(right.minX - left.maxX == 10)
        #expect(right.maxX == visible.maxX - 16)
    }

    @Test("Gaps between thirds are all the same")
    func gapsBetweenThirds() {
        let g = Gaps(inner: 12, outer: 0)
        let a = LayoutEngine.frame(for: .firstThird, in: visible, gaps: g)!
        let b = LayoutEngine.frame(for: .centerThird, in: visible, gaps: g)!
        let c = LayoutEngine.frame(for: .lastThird, in: visible, gaps: g)!
        #expect(b.minX - a.maxX == 12)
        #expect(c.minX - b.maxX == 12)
    }

    @Test("Gaps are clamped to 0...64")
    func gapClamp() {
        let g = Gaps(inner: -5, outer: 500).clamped()
        #expect(g == Gaps(inner: 0, outer: 64))
    }

    @Test("Cycle sizes: half, third, two thirds")
    func cycleFractions() {
        let w = visible.width
        #expect(LayoutEngine.frame(for: .leftHalf, step: 0, in: visible)!.width == w / 2)
        #expect(LayoutEngine.frame(for: .leftHalf, step: 1, in: visible)!.width == w / 3)
        #expect(LayoutEngine.frame(for: .leftHalf, step: 2, in: visible)!.width == (w * 2 / 3).rounded())
        // Right half keeps its right edge on the screen edge at every size.
        for step in 0..<3 {
            #expect(LayoutEngine.frame(for: .rightHalf, step: step, in: visible)!.maxX == visible.maxX)
        }
        // Quarters cycle their width and keep half the height.
        #expect(LayoutEngine.frame(for: .bottomRightQuarter, step: 1, in: visible)!.height == visible.height / 2)
    }

    @Test("Almost maximise is centred and 92% of the usable area")
    func almostMaximize() {
        let f = LayoutEngine.almostMaximized(in: visible)
        #expect(abs(f.midX - visible.midX) <= 1 && abs(f.midY - visible.midY) <= 1)
        #expect(abs(f.width - visible.width * 0.92) <= 1)
    }

    @Test("Centre keeps the size and shrinks a window bigger than the screen")
    func center() {
        let f = LayoutEngine.centered(size: CGSize(width: 800, height: 600), in: visible)
        #expect(f.size == CGSize(width: 800, height: 600))
        #expect(f.origin == CGPoint(x: 356, y: 176))
        let big = LayoutEngine.centered(size: CGSize(width: 3000, height: 3000), in: visible)
        #expect(big == visible)
    }

    @Test("Proportional move to a bigger display keeps the relative place")
    func proportional() {
        let window = LayoutEngine.frame(for: .rightHalf, in: visible)!
        let moved = LayoutEngine.proportional(window, from: visible, to: Fixtures.externalRight.visibleFrame)
        #expect(moved.maxX == Fixtures.externalRight.visibleFrame.maxX)
        #expect(moved.width == Fixtures.externalRight.visibleFrame.width / 2)
    }

    @Test("A window that came out too wide is pulled back to the edge it was meant for")
    func correction() {
        // Right half asked for, but the app's minimum width is 900.
        let requested = LayoutEngine.frame(for: .rightHalf, in: visible)!
        let origin = LayoutEngine.correctedOrigin(actual: CGSize(width: 900, height: 876), requested: requested, visible: visible)
        #expect(origin.x == visible.maxX - 900)
        // Left half: stays on the left edge.
        let leftRequested = LayoutEngine.frame(for: .leftHalf, in: visible)!
        #expect(LayoutEngine.correctedOrigin(actual: CGSize(width: 900, height: 876), requested: leftRequested, visible: visible).x == 0)
        // Centre third with a minimum size: centred on the third, inside the screen.
        let centerRequested = LayoutEngine.frame(for: .centerThird, in: visible)!
        let c = LayoutEngine.correctedOrigin(actual: CGSize(width: 700, height: 876), requested: centerRequested, visible: visible)
        #expect(c.x == (centerRequested.midX - 350).rounded())
    }

    @Test("A window taller than the screen sits at the top")
    func correctionTall() {
        let requested = LayoutEngine.frame(for: .bottomHalf, in: visible)!
        let origin = LayoutEngine.correctedOrigin(actual: CGSize(width: 1512, height: 1000), requested: requested, visible: visible)
        #expect(origin.y == visible.minY)
    }
}
