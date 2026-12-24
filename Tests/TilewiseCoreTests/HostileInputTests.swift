import CoreGraphics
import Foundation
import Testing
@testable import TilewiseCore

/// Unplugged displays, damaged files and frames no app should report. No real window is touched.
@Suite("Unplugged displays and odd input")
struct HostileInputTests {
    private func frame(_ outcome: TilePlanner.Outcome) -> CGRect? {
        if case let .move(plan) = outcome { plan.frame } else { nil }
    }

    @Test("Restore brings a window back onto a connected display")
    func restoreAfterUnplugging() throws {
        let laptop = Fixtures.builtIn
        let onExternal = CGRect(x: 2600, y: 200, width: 1800, height: 1200)
        let restored = try #require(frame(TilePlanner.plan(.action(.restore), window: CGRect(x: 0, y: 38, width: 756, height: 876),
                                                           displays: Fixtures.laptopOnly, settings: Fixtures.settings(), restoreFrame: onExternal)))
        #expect(laptop.visibleFrame.contains(restored))
        // With the display still there, the window goes back exactly where it was.
        #expect(frame(TilePlanner.plan(.action(.restore), window: laptop.visibleFrame, displays: Fixtures.laptopAndExternal,
                                       settings: Fixtures.settings(), restoreFrame: onExternal)) == onExternal)
        // A window the person had left hanging over an edge stays that way while its title bar can be grabbed.
        let hanging = CGRect(x: 1400, y: 900, width: 900, height: 700)
        #expect(frame(TilePlanner.plan(.action(.restore), window: laptop.visibleFrame, displays: Fixtures.laptopOnly,
                                       settings: Fixtures.settings(), restoreFrame: hanging)) == hanging)
    }

    @Test("A grid of 0 columns or a zone off the grid in the file is brought back into range")
    func damagedLayouts() throws {
        let json = #"""
        {"displayID":"d","displayName":"D","columns":0,"rows":-5,"zones":[
          {"id":"\#(UUID().uuidString)","name":"Z","column":9223372036854775807,"row":-9,"columnSpan":9223372036854775807,"rowSpan":0}]}
        """#
        let layout = try JSONDecoder().decode(DisplayLayout.self, from: Data(json.utf8))
        #expect(DisplayLayout.gridRange.contains(layout.columns) && DisplayLayout.gridRange.contains(layout.rows))
        #expect(CGRect(x: 0, y: 0, width: 1, height: 1).contains(layout.unitRect(for: layout.zones[0].cells)))
        #expect(layout.zones[0].cells.lastColumn < layout.columns)
        // What Tilewise writes still reads back the same.
        let saved = DisplayLayout(displayID: "d", displayName: "D", zones: [Zone(name: "A", column: 3, row: 1, columnSpan: 4, rowSpan: 2)])
        #expect(try JSONDecoder().decode(DisplayLayout.self, from: JSONEncoder().encode(saved)) == saved)
    }

    @Test("A settings file that can't be read is set aside, not written over")
    func unreadableSettings() throws {
        let folder = Fixtures.tempDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("Settings.json")
        try Data("precious".utf8).write(to: url)
        chmod(url.path, 0)
        let file = SettingsFile(url: url)
        guard case let .damaged(_, aside?) = file.load() else { Issue.record("not set aside"); return }
        try file.save(TilewiseSettings())
        chmod(aside.path, 0o600)
        #expect(try String(contentsOf: aside, encoding: .utf8) == "precious")
    }

    @Test("Any window, any displays: every plan is a sane frame on its display")
    func fuzz() {
        var random = SystemRandomNumberGenerator()
        let odd: [CGFloat] = [0, -1, 0.5, 1e9, -1e9, 40_000, -40_000]
        func number() -> CGFloat { Bool.random(using: &random) ? odd.randomElement(using: &random)! : .random(in: -5_000...5_000, using: &random) }
        var plans = 0
        let clock = ContinuousClock()
        let elapsed = clock.measure {
            for _ in 0..<20_000 {
                let displays = [Fixtures.laptopOnly, Fixtures.laptopAndExternal, Fixtures.threeDisplays, DisplayArrangement([])].randomElement(using: &random)!
                let window = CGRect(x: number(), y: number(), width: abs(number()), height: abs(number()))
                let settings = Fixtures.settings(gaps: Gaps(inner: Double(number()), outer: Double(number())))
                let target = TileTarget.action(TileAction.allCases.randomElement(using: &random)!)
                let outcome = TilePlanner.plan(target, window: window, displays: displays, settings: settings,
                                               step: Int.random(in: 0...2, using: &random),
                                               restoreFrame: CGRect(x: number(), y: number(), width: abs(number()), height: abs(number())))
                if case let .move(plan) = outcome {
                    plans += 1
                    #expect(plan.frame.width.isFinite && plan.frame.minX.isFinite && plan.frame.width >= 0)
                    if target != .action(.restore) { #expect(plan.display.frame.insetBy(dx: -1, dy: -1).contains(plan.frame)) }
                }
                _ = TilePlanner.dragTarget(cursor: CGPoint(x: number(), y: number()), displays: displays, settings: settings, held: .shift)
            }
        }
        print("⏱ \(plans) plans and 20,000 drag targets in \(elapsed)")
    }
}
