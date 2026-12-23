import CoreGraphics
import Foundation
import Testing
@testable import TilewiseCore

@Suite("Zones")
struct ZoneTests {
    @Test("Two corner cells span the rectangle between them")
    func gridRect() {
        let r = GridRect(from: (column: 7, row: 5), to: (column: 2, row: 1))
        #expect(r == GridRect(column: 2, row: 1, columnSpan: 6, rowSpan: 5))
        #expect(r.lastColumn == 7 && r.lastRow == 5)
    }

    @Test("Clamping keeps a zone on the grid")
    func clamp() {
        let r = GridRect(column: 10, row: -2, columnSpan: 5, rowSpan: 3).clamped(columns: 12, rows: 8)
        #expect(r == GridRect(column: 7, row: 0, columnSpan: 5, rowSpan: 3))
    }

    @Test("The smallest zone wins where zones overlap")
    func overlap() {
        let big = Zone(name: "Big", column: 0, row: 0, columnSpan: 12, rowSpan: 8)
        let small = Zone(name: "Small", column: 2, row: 2, columnSpan: 2, rowSpan: 2)
        let layout = DisplayLayout(displayID: "d", displayName: "D", zones: [big, small])
        #expect(layout.zone(atUnitPoint: CGPoint(x: 0.25, y: 0.35))?.name == "Small")
        #expect(layout.zone(atUnitPoint: CGPoint(x: 0.9, y: 0.9))?.name == "Big")
    }

    @Test("Changing the grid keeps zones over the same part of the screen")
    func regrid() {
        var layout = DisplayLayout(displayID: "d", displayName: "D", columns: 12, rows: 8,
                                   zones: [Zone(name: "Left", column: 0, row: 0, columnSpan: 6, rowSpan: 8)])
        layout.regrid(columns: 6, rows: 4)
        #expect(layout.zones[0].cells == GridRect(column: 0, row: 0, columnSpan: 3, rowSpan: 4))
        #expect(layout.unitRect(for: layout.zones[0].cells) == CGRect(x: 0, y: 0, width: 0.5, height: 1))
    }

    @Test("New zone names count up and skip names in use")
    func names() {
        let layout = DisplayLayout(displayID: "d", displayName: "D",
                                   zones: [Zone(name: "Zone 2", column: 0, row: 0, columnSpan: 1, rowSpan: 1)])
        #expect(layout.nextZoneName() == "Zone 3")
    }

    @Test("Grid size is limited to 2...24")
    func gridLimits() {
        let layout = DisplayLayout(displayID: "d", displayName: "D", columns: 100, rows: 0)
        #expect(layout.columns == 24 && layout.rows == 2)
    }
}

@Suite("Shortcuts")
struct ShortcutTests {
    func name(_ t: TileTarget) -> String { TilewiseSettings().name(of: t) }

    @Test("Defaults cover every built-in action with no duplicates")
    func defaults() {
        let book = ShortcutBook.defaults
        for action in TileAction.allCases { #expect(book[.action(action)] != nil, "\(action) has no default") }
        #expect(ShortcutValidator.duplicates(in: book).isEmpty)
    }

    @Test("Key caps and spoken names")
    func names() {
        let combo = KeyCombo(keyCode: KeyNames.Code.leftArrow, modifiers: [.control, .option])
        #expect(combo.description == "⌃⌥←")
        #expect(combo.keyCaps == ["⌃", "⌥", "←"])
        #expect(combo.spokenDescription == "Control Option Left Arrow")
        #expect(KeyCombo(keyCode: 0x7A, modifiers: []).description == "F1")
    }

    @Test("A letter without Control, Option or Command is refused")
    func needsModifier() {
        let issues = ShortcutValidator.issues(for: KeyCombo(keyCode: KeyNames.Code.a, modifiers: .shift),
                                              target: .action(.center), in: .defaults, name: name)
        #expect(issues.first == .needsModifier)
        #expect(issues.first?.isBlocking == true)
        // A function key alone is fine.
        #expect(ShortcutValidator.issues(for: KeyCombo(keyCode: 0x60, modifiers: []), target: .action(.center), in: .defaults, name: name).isEmpty)
    }

    @Test("Another Tilewise shortcut with the same keys is named")
    func duplicate() {
        let combo = ShortcutBook.defaults[.action(.leftHalf)]!
        let issues = ShortcutValidator.issues(for: combo, target: .action(.center), in: .defaults, name: name)
        #expect(issues == [.usedByTilewise(.action(.leftHalf), name: "Left Half")])
        #expect(issues[0].message == "Left Half already uses this shortcut. Clear it there first, or pick another.")
        // Setting a shortcut to the one it already has is not a conflict.
        #expect(ShortcutValidator.issues(for: combo, target: .action(.leftHalf), in: .defaults, name: name).isEmpty)
    }

    @Test("System and common app shortcuts are explained but allowed")
    func reservedAndCommon() {
        let missionControl = KeyCombo(keyCode: KeyNames.Code.upArrow, modifiers: .control)
        let reserved = [ReservedShortcut(combo: missionControl, owner: "Mission Control")]
        let issues = ShortcutValidator.issues(for: missionControl, target: .action(.maximize), in: ShortcutBook(), reserved: reserved, name: name)
        #expect(issues == [.reserved(owner: "Mission Control")])
        #expect(issues[0].isBlocking == false)

        let quit = KeyCombo(keyCode: KeyNames.Code.q, modifiers: .command)
        #expect(ShortcutValidator.issues(for: quit, target: .action(.maximize), in: ShortcutBook(), name: name) == [.commonAppShortcut(name: "Quit")])
    }

    @Test("Zone targets survive an encode and decode, and dangling ones are pruned")
    func zonePruning() throws {
        var s = TilewiseSettings()
        let zone = Zone(name: "Docs", column: 0, row: 0, columnSpan: 3, rowSpan: 3)
        s.layouts = [DisplayLayout(displayID: "d", displayName: "D", zones: [zone])]
        s.shortcuts[.zone(zone.id)] = KeyCombo(keyCode: KeyNames.Code.d, modifiers: [.control, .option, .shift])
        s.shortcuts[.zone(UUID())] = KeyCombo(keyCode: KeyNames.Code.e, modifiers: [.control, .option, .shift])
        s.exceptions = [AppException(bundleID: "com.apple.mail", name: "Mail", rule: .openInZone(displayID: "d", zoneID: UUID()))]
        s.pruneDanglingZoneReferences()
        #expect(s.shortcuts.bindings.count == ShortcutBook.defaults.bindings.count + 1)
        #expect(s.exceptions.isEmpty)
        #expect(s.name(of: .zone(zone.id)) == "Zone “Docs”")
    }
}

@Suite("Settings file")
struct SettingsFileTests {
    @Test("Missing file on first launch")
    func missing() {
        let file = SettingsFile(url: Fixtures.tempDirectory().appendingPathComponent("settings.json"))
        #expect(file.load() == .missing)
    }

    @Test("Saved settings load back the same")
    func roundTrip() throws {
        let file = SettingsFile(url: Fixtures.tempDirectory().appendingPathComponent("settings.json"))
        var s = TilewiseSettings()
        s.gaps = Gaps(inner: 12, outer: 4)
        s.drag.requiredModifier = .command
        let zone = Zone(name: "Left wide", column: 0, row: 0, columnSpan: 7, rowSpan: 8)
        s.layouts = [DisplayLayout(displayID: Fixtures.builtIn.id, displayName: "Built-in", zones: [zone])]
        s.shortcuts[.zone(zone.id)] = KeyCombo(keyCode: KeyNames.Code.one, modifiers: [.control, .option, .shift])
        s.exceptions = [AppException(bundleID: "com.apple.finder", name: "Finder", rule: .ignore)]
        try file.save(s)
        #expect(file.load() == .loaded(s))
    }

    @Test("A damaged file is set aside, not deleted")
    func damaged() throws {
        let dir = Fixtures.tempDirectory()
        let url = dir.appendingPathComponent("settings.json")
        try Data("{ not json".utf8).write(to: url)
        let result = SettingsFile(url: url).load(now: Date(timeIntervalSince1970: 0))
        guard case let .damaged(_, aside) = result, let aside else { Issue.record("expected damaged with a copy"); return }
        #expect(FileManager.default.fileExists(atPath: aside.path))
        #expect(!FileManager.default.fileExists(atPath: url.path))
        #expect(try String(contentsOf: aside, encoding: .utf8) == "{ not json")
    }

    @Test("A file from a newer Tilewise is refused and never overwritten")
    func newer() throws {
        let url = Fixtures.tempDirectory().appendingPathComponent("settings.json")
        let json = #"{"format":"com.macloving.tilewise.settings","version":7,"settings":{"future":true}}"#
        try Data(json.utf8).write(to: url)
        let file = SettingsFile(url: url)
        #expect(file.load() == .newerVersion(7))
        #expect(throws: SettingsFile.SaveError.newerVersionOnDisk(7)) { try file.save(TilewiseSettings()) }
        #expect(try String(contentsOf: url, encoding: .utf8) == json)
    }

    @Test("A 1.0 file missing newer keys opens with defaults for them")
    func partial() throws {
        let url = Fixtures.tempDirectory().appendingPathComponent("settings.json")
        let json = #"{"format":"com.macloving.tilewise.settings","version":1,"settings":{"gaps":{"inner":4,"outer":2}}}"#
        try Data(json.utf8).write(to: url)
        guard case let .loaded(s) = SettingsFile(url: url).load() else { Issue.record("expected loaded"); return }
        #expect(s.gaps == Gaps(inner: 4, outer: 2))
        #expect(s.shortcuts == .defaults)
        #expect(s.drag.zoneModifier == .shift)
    }
}
