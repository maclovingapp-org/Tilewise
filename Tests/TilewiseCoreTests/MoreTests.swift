import CoreGraphics
import Foundation
import Testing
@testable import TilewiseCore

@Suite("Targets, restore and gaps in the planner")
struct MorePlannerTests {
    @Test("Target identifiers round-trip and reject junk")
    func targetIDs() throws {
        let zone = TileTarget.zone(UUID())
        #expect(TileTarget(id: zone.id) == zone)
        #expect(TileTarget(id: "action.leftHalf") == .action(.leftHalf))
        #expect(TileTarget(id: "action.sideways") == nil)
        #expect(TileTarget(id: "zone.not-a-uuid") == nil)
        let data = try JSONEncoder().encode([zone, .action(.restore)])
        #expect(try JSONDecoder().decode([TileTarget].self, from: data) == [zone, .action(.restore)])
    }

    @Test("Restore goes back to the remembered frame, on whichever display it was")
    func restore() {
        let remembered = CGRect(x: 2000, y: 300, width: 900, height: 700)
        let current = LayoutEngine.frame(for: .leftHalf, in: Fixtures.builtIn.visibleFrame)!
        let outcome = TilePlanner.plan(.action(.restore), window: current, displays: Fixtures.laptopAndExternal,
                                       settings: Fixtures.settings(), restoreFrame: remembered)
        guard case let .move(plan) = outcome else { Issue.record("expected a move"); return }
        #expect(plan.frame == remembered)
        #expect(plan.display.id == Fixtures.externalRight.id)
    }

    @Test("Almost maximise and centre respect the outer gap")
    func gapsOnSizeActions() {
        let v = Fixtures.builtIn.visibleFrame
        let g = Gaps(inner: 0, outer: 20)
        let almost = LayoutEngine.almostMaximized(in: v, gaps: g)
        #expect(v.insetBy(dx: 20, dy: 20).contains(almost))
        let big = LayoutEngine.centered(size: CGSize(width: 5000, height: 5000), in: v, gaps: g)
        #expect(big == v.insetBy(dx: 20, dy: 20))
    }

    @Test("Every fixed-area action lies inside the usable area with gaps, on every display")
    func insideUsableArea() {
        let g = Gaps(inner: 10, outer: 12)
        for display in Fixtures.threeDisplays.displays {
            for action in TileAction.allCases {
                for step in 0..<3 {
                    guard let f = LayoutEngine.frame(for: action, step: step, in: display.visibleFrame, gaps: g) else { continue }
                    #expect(display.visibleFrame.insetBy(dx: 11.5, dy: 11.5).contains(f), "\(action) step \(step) on \(display.name)")
                }
            }
        }
    }

    @Test("The notch area is never used: halves start below the menu bar")
    func notch() {
        let f = LayoutEngine.frame(for: .topHalf, in: Fixtures.builtIn.visibleFrame)!
        #expect(f.minY >= Fixtures.builtIn.notchHeight)
    }

    @Test("A drag on a display above the primary snaps in its own negative coordinates")
    func dragAbove() {
        let s = Fixtures.studioAbove
        let hit = TilePlanner.dragTarget(cursor: CGPoint(x: s.frame.minX + 1, y: s.frame.midY), displays: Fixtures.threeDisplays,
                                         settings: Fixtures.settings(), held: [])
        #expect(hit?.target == .action(.leftHalf))
        #expect(hit?.display.id == s.id)
        #expect(hit?.frame.minX == s.visibleFrame.minX)
    }
}
