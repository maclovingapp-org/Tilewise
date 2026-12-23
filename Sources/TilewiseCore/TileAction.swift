import CoreGraphics
import Foundation

/// Every built-in position and move Tilewise offers.
public enum TileAction: String, CaseIterable, Codable, Sendable, Identifiable {
    case leftHalf, rightHalf, topHalf, bottomHalf
    case topLeftQuarter, topRightQuarter, bottomLeftQuarter, bottomRightQuarter
    case firstThird, centerThird, lastThird
    case firstTwoThirds, lastTwoThirds
    case maximize, almostMaximize, center, restore
    case nextDisplay, previousDisplay

    public var id: String { rawValue }

    public enum Group: String, CaseIterable, Sendable {
        case halves, quarters, thirds, size, displays

        public var title: String {
            switch self {
            case .halves: "Halves"
            case .quarters: "Quarters"
            case .thirds: "Thirds"
            case .size: "Size"
            case .displays: "Displays"
            }
        }

        public var actions: [TileAction] { TileAction.allCases.filter { $0.group == self } }
    }

    public var group: Group {
        switch self {
        case .leftHalf, .rightHalf, .topHalf, .bottomHalf: .halves
        case .topLeftQuarter, .topRightQuarter, .bottomLeftQuarter, .bottomRightQuarter: .quarters
        case .firstThird, .centerThird, .lastThird, .firstTwoThirds, .lastTwoThirds: .thirds
        case .maximize, .almostMaximize, .center, .restore: .size
        case .nextDisplay, .previousDisplay: .displays
        }
    }

    public var title: String {
        switch self {
        case .leftHalf: "Left Half"
        case .rightHalf: "Right Half"
        case .topHalf: "Top Half"
        case .bottomHalf: "Bottom Half"
        case .topLeftQuarter: "Top Left"
        case .topRightQuarter: "Top Right"
        case .bottomLeftQuarter: "Bottom Left"
        case .bottomRightQuarter: "Bottom Right"
        case .firstThird: "First Third"
        case .centerThird: "Centre Third"
        case .lastThird: "Last Third"
        case .firstTwoThirds: "First Two Thirds"
        case .lastTwoThirds: "Last Two Thirds"
        case .maximize: "Maximise"
        case .almostMaximize: "Almost Maximise"
        case .center: "Centre"
        case .restore: "Restore"
        case .nextDisplay: "Next Display"
        case .previousDisplay: "Previous Display"
        }
    }

    /// Whether pressing the shortcut again steps through half, third and two thirds.
    public var cycles: Bool {
        switch group {
        case .halves, .quarters: true
        default: false
        }
    }

    /// The sizes a cycling action steps through, in order. Owner's brief: half, third, two thirds.
    public static let cycleFractions: [CGFloat] = [1.0 / 2.0, 1.0 / 3.0, 2.0 / 3.0]

    /// The action's area as a fraction of the usable screen (origin top left, 0...1), for actions that are a
    /// fixed area. `step` selects the cycle size for cycling actions. Size-only and display actions return nil.
    public func unitRect(step: Int = 0) -> CGRect? {
        let f = Self.cycleFractions[((step % 3) + 3) % 3]
        switch self {
        case .leftHalf: return CGRect(x: 0, y: 0, width: f, height: 1)
        case .rightHalf: return CGRect(x: 1 - f, y: 0, width: f, height: 1)
        case .topHalf: return CGRect(x: 0, y: 0, width: 1, height: f)
        case .bottomHalf: return CGRect(x: 0, y: 1 - f, width: 1, height: f)
        case .topLeftQuarter: return CGRect(x: 0, y: 0, width: f, height: 0.5)
        case .topRightQuarter: return CGRect(x: 1 - f, y: 0, width: f, height: 0.5)
        case .bottomLeftQuarter: return CGRect(x: 0, y: 0.5, width: f, height: 0.5)
        case .bottomRightQuarter: return CGRect(x: 1 - f, y: 0.5, width: f, height: 0.5)
        case .firstThird: return CGRect(x: 0, y: 0, width: 1.0 / 3.0, height: 1)
        case .centerThird: return CGRect(x: 1.0 / 3.0, y: 0, width: 1.0 / 3.0, height: 1)
        case .lastThird: return CGRect(x: 2.0 / 3.0, y: 0, width: 1.0 / 3.0, height: 1)
        case .firstTwoThirds: return CGRect(x: 0, y: 0, width: 2.0 / 3.0, height: 1)
        case .lastTwoThirds: return CGRect(x: 1.0 / 3.0, y: 0, width: 2.0 / 3.0, height: 1)
        case .maximize: return CGRect(x: 0, y: 0, width: 1, height: 1)
        case .almostMaximize, .center, .restore, .nextDisplay, .previousDisplay: return nil
        }
    }
}

/// What a shortcut or a drag can put a window into: a built-in position or one of the person's zones.
public enum TileTarget: Hashable, Sendable, Codable, Identifiable {
    case action(TileAction)
    case zone(UUID)

    public var id: String {
        switch self {
        case let .action(action): "action." + action.rawValue
        case let .zone(id): "zone." + id.uuidString
        }
    }

    public init?(id: String) {
        if id.hasPrefix("action."), let action = TileAction(rawValue: String(id.dropFirst(7))) {
            self = .action(action)
        } else if id.hasPrefix("zone."), let uuid = UUID(uuidString: String(id.dropFirst(5))) {
            self = .zone(uuid)
        } else {
            return nil
        }
    }

    public init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        guard let target = TileTarget(id: raw) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Unknown target \(raw)"))
        }
        self = target
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(id)
    }
}
