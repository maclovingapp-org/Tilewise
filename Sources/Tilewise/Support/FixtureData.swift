import CoreGraphics
import Foundation
import TilewiseCore

/// Sample data for Debug fixture mode (`--fixture`): two made-up displays and a few zones, used for
/// screenshots and checks. It is written to a temporary folder and never touches the person's settings.
enum FixtureData {
    static let laptop = DisplayInfo(
        id: "FIXTURE-LAPTOP", name: "Built-in Retina Display",
        frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
        visibleFrame: CGRect(x: 0, y: 38, width: 1512, height: 876),
        scale: 2, isPrimary: true, notchHeight: 38)

    static let studio = DisplayInfo(
        id: "FIXTURE-STUDIO", name: "Studio Display",
        frame: CGRect(x: 1512, y: -200, width: 2560, height: 1440),
        visibleFrame: CGRect(x: 1512, y: -175, width: 2560, height: 1415),
        scale: 2)

    static let displays = DisplayArrangement([laptop, studio])

    static let editor = Zone(id: UUID(uuidString: "6F1B7C1E-0001-4000-8000-000000000001")!, name: "Editor", column: 0, row: 0, columnSpan: 7, rowSpan: 8)
    static let preview = Zone(id: UUID(uuidString: "6F1B7C1E-0001-4000-8000-000000000002")!, name: "Preview", column: 7, row: 0, columnSpan: 5, rowSpan: 5)
    static let terminal = Zone(id: UUID(uuidString: "6F1B7C1E-0001-4000-8000-000000000003")!, name: "Terminal", column: 7, row: 5, columnSpan: 5, rowSpan: 3)

    static var settings: TilewiseSettings {
        var s = TilewiseSettings()
        s.layouts = [
            DisplayLayout(displayID: studio.id, displayName: studio.name, zones: [editor, preview, terminal]),
            DisplayLayout(displayID: laptop.id, displayName: laptop.name, columns: 6, rows: 4,
                          zones: [Zone(name: "Mail", column: 0, row: 0, columnSpan: 2, rowSpan: 4),
                                  Zone(name: "Notes", column: 2, row: 0, columnSpan: 4, rowSpan: 4)]),
        ]
        typealias C = KeyNames.Code
        let cos: KeyModifiers = [.control, .option, .shift]
        s.shortcuts[.zone(editor.id)] = KeyCombo(keyCode: C.e, modifiers: cos)
        s.shortcuts[.zone(preview.id)] = KeyCombo(keyCode: C.p, modifiers: cos)
        s.shortcuts[.zone(terminal.id)] = KeyCombo(keyCode: C.t, modifiers: cos)
        s.exceptions = [
            AppException(bundleID: "com.apple.systempreferences", name: "System Settings", rule: .ignore),
            AppException(bundleID: "com.apple.Terminal", name: "Terminal", rule: .openInZone(displayID: studio.id, zoneID: terminal.id)),
        ]
        return s
    }
}
