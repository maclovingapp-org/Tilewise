import CoreGraphics
import Foundation
import Testing
@testable import TilewiseCore

@Suite("Cycling, restore and drag-away")
struct WindowMemoryTests {
    let display = Fixtures.builtIn

    @Test("Pressing the same shortcut again steps half → third → two thirds → half")
    func cycle() {
        var tracker = CycleTracker<Int>()
        let target = TileTarget.action(.leftHalf)
        var frame = CGRect(x: 300, y: 200, width: 600, height: 400)
        var steps: [Int] = []
        for _ in 0..<4 {
            let step = tracker.nextStep(for: 1, target: target, currentFrame: frame, displayID: display.id)
            steps.append(step)
            frame = LayoutEngine.frame(for: .leftHalf, step: step, in: display.visibleFrame)!
            tracker.record(1, target: target, step: step, frame: frame, displayID: display.id)
        }
        #expect(steps == [0, 1, 2, 0])
    }

    @Test("A different shortcut or a hand-moved window starts at the first size")
    func cycleResets() {
        var tracker = CycleTracker<Int>()
        let half = LayoutEngine.frame(for: .leftHalf, in: display.visibleFrame)!
        tracker.record(1, target: .action(.leftHalf), step: 0, frame: half, displayID: display.id)
        #expect(tracker.nextStep(for: 1, target: .action(.rightHalf), currentFrame: half, displayID: display.id) == 0)
        let moved = half.offsetBy(dx: 40, dy: 0)
        #expect(tracker.nextStep(for: 1, target: .action(.leftHalf), currentFrame: moved, displayID: display.id) == 0)
        #expect(tracker.nextStep(for: 1, target: .action(.leftHalf), currentFrame: half, displayID: "other") == 0)
        #expect(tracker.nextStep(for: 1, target: .action(.leftHalf), currentFrame: half, displayID: display.id) == 1)
    }

    @Test("Restore goes back to the frame before the first Tilewise move")
    func restore() {
        var book = RestoreBook<Int>()
        let original = CGRect(x: 200, y: 150, width: 640, height: 480)
        let half = CGRect(x: 0, y: 38, width: 756, height: 876)
        let third = CGRect(x: 0, y: 38, width: 504, height: 876)
        book.noteMove(7, from: original, to: half)
        book.noteMove(7, from: half, to: third)
        #expect(book.restoreFrame(for: 7, current: third) == original)
        // Moved by hand since: nothing to restore.
        #expect(book.restoreFrame(for: 7, current: third.offsetBy(dx: 50, dy: 0)) == nil)
    }

    @Test("A window moved by hand and placed again remembers the new original")
    func restoreAfterManualMove() {
        var book = RestoreBook<Int>()
        let half = CGRect(x: 0, y: 38, width: 756, height: 876)
        book.noteMove(1, from: CGRect(x: 10, y: 10, width: 100, height: 100), to: half)
        let byHand = CGRect(x: 400, y: 300, width: 500, height: 300)
        book.noteMove(1, from: byHand, to: half)
        #expect(book.restoreFrame(for: 1, current: half) == byHand)
    }

    @Test("Dragging a snapped window away keeps the pointer on the same spot of the title bar")
    func dragRestore() {
        let snapped = CGRect(x: 0, y: 38, width: 756, height: 876)
        let cursor = CGPoint(x: 378, y: 50) // middle of the title bar
        let f = DragRestore.frame(restoring: CGSize(width: 400, height: 300), from: snapped, cursor: cursor)
        #expect(f.size == CGSize(width: 400, height: 300))
        #expect(f.midX == cursor.x)
        #expect(cursor.y - f.minY == 12)
    }
}

@Suite("Drag snap regions")
struct SnapRegionTests {
    let screen = Fixtures.builtIn.frame // 1512 × 982
    let regions = SnapRegions.standard

    @Test("Edges and corners", arguments: [
        (CGPoint(x: 0, y: 500), TileAction.leftHalf),
        (CGPoint(x: 1511, y: 500), .rightHalf),
        (CGPoint(x: 756, y: 0), .maximize),
        (CGPoint(x: 0, y: 0), .topLeftQuarter),
        (CGPoint(x: 1511, y: 20), .topRightQuarter),
        (CGPoint(x: 40, y: 981), .bottomLeftQuarter),
        (CGPoint(x: 1511, y: 900), .bottomRightQuarter),
        (CGPoint(x: 300, y: 981), .firstThird),
        (CGPoint(x: 756, y: 981), .centerThird),
        (CGPoint(x: 1200, y: 981), .lastThird),
    ])
    func regions(point: CGPoint, expected: TileAction) {
        #expect(regions.action(cursor: point, screen: screen) == expected)
    }

    @Test("Away from the edges nothing snaps")
    func middle() {
        #expect(regions.action(cursor: CGPoint(x: 700, y: 500), screen: screen) == nil)
        #expect(regions.action(cursor: CGPoint(x: 20, y: 500), screen: screen) == nil)
    }

    @Test("Edges of a second display work in its own coordinates")
    func secondDisplay() {
        let ext = Fixtures.externalRight.frame
        #expect(regions.action(cursor: CGPoint(x: ext.maxX - 1, y: 700), screen: ext) == .rightHalf)
        #expect(regions.action(cursor: CGPoint(x: 1600, y: 700), screen: screen) == nil)
    }

    @Test("Drag target honours the required key and shows zones with the zone key")
    func dragTarget() {
        var settings = Fixtures.settings()
        let zone = Zone(name: "Editor", column: 0, row: 0, columnSpan: 8, rowSpan: 8)
        settings.layouts = [DisplayLayout(displayID: Fixtures.builtIn.id, displayName: "Built-in", zones: [zone])]
        let edge = CGPoint(x: 0, y: 500)

        #expect(TilePlanner.dragTarget(cursor: edge, displays: Fixtures.laptopOnly, settings: settings, held: [])?.target == .action(.leftHalf))

        settings.drag.requiredModifier = .option
        #expect(TilePlanner.dragTarget(cursor: edge, displays: Fixtures.laptopOnly, settings: settings, held: [])?.target == nil)
        #expect(TilePlanner.dragTarget(cursor: edge, displays: Fixtures.laptopOnly, settings: settings, held: .option)?.target == .action(.leftHalf))

        // Zone key held: the zone under the pointer, anywhere on the screen.
        let inZone = CGPoint(x: 300, y: 400)
        let hit = TilePlanner.dragTarget(cursor: inZone, displays: Fixtures.laptopOnly, settings: settings, held: .shift)
        #expect(hit?.target == .zone(zone.id))
        #expect(hit?.frame == CGRect(x: 0, y: 38, width: 1008, height: 876))
        // Outside every zone: no target.
        #expect(TilePlanner.dragTarget(cursor: CGPoint(x: 1400, y: 400), displays: Fixtures.laptopOnly, settings: settings, held: .shift)?.target == nil)

        settings.drag.snapToEdges = false
        #expect(TilePlanner.dragTarget(cursor: edge, displays: Fixtures.laptopOnly, settings: settings, held: .option)?.target == nil)
    }
}

@Suite("Planner")
struct PlannerTests {
    let window = CGRect(x: 300, y: 200, width: 640, height: 480)

    func frame(_ outcome: TilePlanner.Outcome) -> CGRect? {
        if case let .move(plan) = outcome { return plan.frame }
        return nil
    }

    @Test("Built-in positions land on the window's own display")
    func positions() {
        let s = Fixtures.settings()
        let onExternal = CGRect(x: 2000, y: 300, width: 800, height: 600)
        let f = frame(TilePlanner.plan(.action(.leftHalf), window: onExternal, displays: Fixtures.laptopAndExternal, settings: s))
        #expect(f == CGRect(x: 1512, y: 25, width: 1280, height: 1415))
    }

    @Test("Cycling off uses the first size every time")
    func cyclingOff() {
        var s = Fixtures.settings()
        s.cycleSizes = false
        let f = frame(TilePlanner.plan(.action(.leftHalf), window: window, displays: Fixtures.laptopOnly, settings: s, step: 2))
        #expect(f?.width == 756)
    }

    @Test("Restore with nothing remembered does nothing")
    func restoreNothing() {
        let outcome = TilePlanner.plan(.action(.restore), window: window, displays: Fixtures.laptopOnly, settings: Fixtures.settings())
        #expect(outcome == .nothing("Nothing to restore"))
    }

    @Test("Next display keeps a tiled window tiled the same way")
    func nextDisplayTiled() {
        let s = Fixtures.settings()
        let half = LayoutEngine.frame(for: .rightHalf, in: Fixtures.builtIn.visibleFrame)!
        let outcome = TilePlanner.plan(.action(.nextDisplay), window: half, displays: Fixtures.laptopAndExternal, settings: s,
                                       lastPlacement: (.action(.rightHalf), 0))
        #expect(frame(outcome) == LayoutEngine.frame(for: .rightHalf, in: Fixtures.externalRight.visibleFrame))
    }

    @Test("Next display moves a free window proportionally and wraps around")
    func nextDisplayFree() {
        let s = Fixtures.settings()
        let onExternal = CGRect(x: 2000, y: 300, width: 800, height: 600)
        guard case let .move(plan) = TilePlanner.plan(.action(.nextDisplay), window: onExternal, displays: Fixtures.laptopAndExternal, settings: s) else {
            Issue.record("expected a move"); return
        }
        #expect(plan.display.id == Fixtures.builtIn.id)
        #expect(Fixtures.builtIn.visibleFrame.contains(plan.frame))
    }

    @Test("A zone on a disconnected display does nothing")
    func zoneOffline() {
        var s = Fixtures.settings()
        let zone = Zone(name: "Mail", column: 0, row: 0, columnSpan: 4, rowSpan: 4)
        s.layouts = [DisplayLayout(displayID: "gone", displayName: "Old monitor", zones: [zone])]
        #expect(TilePlanner.plan(.zone(zone.id), window: window, displays: Fixtures.laptopOnly, settings: s) == .nothing("Zone's display not connected"))
    }

    @Test("A zone goes to its own display, whichever display the window is on")
    func zoneOtherDisplay() {
        var s = Fixtures.settings(gaps: Gaps(inner: 8, outer: 8))
        let zone = Zone(name: "Chat", column: 9, row: 0, columnSpan: 3, rowSpan: 8)
        s.layouts = [DisplayLayout(displayID: Fixtures.externalRight.id, displayName: "Dell", zones: [zone])]
        let f = frame(TilePlanner.plan(.zone(zone.id), window: window, displays: Fixtures.laptopAndExternal, settings: s))
        let v = Fixtures.externalRight.visibleFrame
        #expect(f?.maxX == v.maxX - 8)
        #expect(f?.minX == (v.minX + v.width * 0.75 + 4).rounded())
    }
}
