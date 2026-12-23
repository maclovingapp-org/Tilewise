import CoreGraphics
import Testing
@testable import TilewiseCore

@Suite("Coordinate conversion")
struct GeometryTests {
    // The primary display is 982 pt tall (14-inch MacBook Pro).
    let primaryHeight: CGFloat = 982

    @Test("A window at the top left of the primary display")
    func topLeftOfPrimary() {
        // AppKit: a 400 × 300 window touching the top of the screen has its origin 300 pt below the top.
        let appKit = CGRect(x: 0, y: 682, width: 400, height: 300)
        #expect(ScreenSpace.axRect(fromAppKit: appKit, primaryHeight: primaryHeight) == CGRect(x: 0, y: 0, width: 400, height: 300))
    }

    @Test("NSScreen.visibleFrame of the laptop becomes the AX visible frame")
    func visibleFrameConversion() {
        // NSScreen reports the visible frame above a 68 pt Dock and below a 38 pt menu bar.
        let appKitVisible = CGRect(x: 0, y: 68, width: 1512, height: 876)
        #expect(ScreenSpace.axRect(fromAppKit: appKitVisible, primaryHeight: primaryHeight) == Fixtures.builtIn.visibleFrame)
    }

    @Test("A display above the primary has negative AX y")
    func displayAbove() {
        // Studio Display placed above the laptop: AppKit y starts at the laptop's top edge.
        let appKit = CGRect(x: -284, y: 982, width: 2048, height: 1152)
        #expect(ScreenSpace.axRect(fromAppKit: appKit, primaryHeight: primaryHeight) == Fixtures.studioAbove.frame)
    }

    @Test("Conversion round-trips", arguments: [
        CGRect(x: 10, y: 20, width: 300, height: 200),
        CGRect(x: -500, y: -900, width: 1024, height: 768),
        CGRect(x: 1512, y: 0, width: 2560, height: 1440),
    ])
    func roundTrip(rect: CGRect) {
        let ax = ScreenSpace.axRect(fromAppKit: rect, primaryHeight: primaryHeight)
        #expect(ScreenSpace.appKitRect(fromAX: ax, primaryHeight: primaryHeight) == rect)
    }

    @Test("Points convert like rects of zero size")
    func points() {
        let p = CGPoint(x: 700, y: 900)
        let ax = ScreenSpace.axPoint(fromAppKit: p, primaryHeight: primaryHeight)
        #expect(ax == CGPoint(x: 700, y: 82))
        #expect(ScreenSpace.appKitPoint(fromAX: ax, primaryHeight: primaryHeight) == p)
    }

    @Test("Rounding keeps shared edges together")
    func rounding() {
        let left = CGRect(x: 0, y: 0, width: 504.4, height: 100).roundedToPoints
        let right = CGRect(x: 504.4, y: 0, width: 504.4, height: 100).roundedToPoints
        #expect(left.maxX == right.minX)
    }
}

@Suite("Display arrangement")
struct DisplayArrangementTests {
    @Test("Displays are ordered left to right")
    func ordering() {
        #expect(Fixtures.threeDisplays.displays.map(\.name) == ["Studio Display", "Built-in Retina Display", "DELL U2723QE"])
    }

    @Test("A window belongs to the display showing most of it")
    func windowDisplay() {
        // Mostly on the external display, a little hanging over the laptop.
        let window = CGRect(x: 1400, y: 100, width: 800, height: 600)
        #expect(Fixtures.laptopAndExternal.display(for: window)?.id == Fixtures.externalRight.id)
    }

    @Test("A window off every display goes to the nearest one")
    func offscreenWindow() {
        let window = CGRect(x: 5000, y: 200, width: 400, height: 300)
        #expect(Fixtures.laptopAndExternal.display(for: window)?.id == Fixtures.externalRight.id)
    }

    @Test("Next and previous wrap around")
    func nextPrevious() {
        let a = Fixtures.threeDisplays
        #expect(a.next(after: Fixtures.externalRight)?.id == Fixtures.studioAbove.id)
        #expect(a.previous(before: Fixtures.studioAbove)?.id == Fixtures.externalRight.id)
        #expect(Fixtures.laptopOnly.next(after: Fixtures.builtIn) == nil)
    }
}
