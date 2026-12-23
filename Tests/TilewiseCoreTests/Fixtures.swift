import CoreGraphics
import Foundation
@testable import TilewiseCore

/// Real display setups, measured on macOS 26 (points, Accessibility coordinates).
enum Fixtures {
    /// 14-inch MacBook Pro, default scaled resolution: notch menu bar 38 pt, Dock at the bottom (68 pt).
    static let builtIn = DisplayInfo(
        id: "37D8832A-2D66-02CA-B9F7-8F30A301B230", name: "Built-in Retina Display",
        frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
        visibleFrame: CGRect(x: 0, y: 38, width: 1512, height: 876),
        scale: 2, isPrimary: true, notchHeight: 38)

    /// A 27-inch 1440p display at scale 1, to the right of the laptop, tops aligned.
    static let externalRight = DisplayInfo(
        id: "A7E1C4D2-0000-4000-8000-000000000001", name: "DELL U2723QE",
        frame: CGRect(x: 1512, y: 0, width: 2560, height: 1440),
        visibleFrame: CGRect(x: 1512, y: 25, width: 2560, height: 1415),
        scale: 1)

    /// A Studio Display above the laptop (negative y in Accessibility coordinates), Dock on the left.
    static let studioAbove = DisplayInfo(
        id: "B3F0A9E8-0000-4000-8000-000000000002", name: "Studio Display",
        frame: CGRect(x: -284, y: -1152, width: 2048, height: 1152),
        visibleFrame: CGRect(x: -210, y: -1127, width: 1974, height: 1127),
        scale: 2)

    static let laptopAndExternal = DisplayArrangement([externalRight, builtIn])
    static let laptopOnly = DisplayArrangement([builtIn])
    static let threeDisplays = DisplayArrangement([builtIn, externalRight, studioAbove])

    static func settings(gaps: Gaps = .none) -> TilewiseSettings {
        var s = TilewiseSettings()
        s.gaps = gaps
        return s
    }

    static func tempDirectory() -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("TilewiseTests-" + UUID().uuidString)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
