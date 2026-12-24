import CoreGraphics
import Foundation

/// A named area the person drew on a display's grid.
public struct Zone: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    /// Grid cells, zero based, origin top left.
    public var column: Int
    public var row: Int
    public var columnSpan: Int
    public var rowSpan: Int

    public init(id: UUID = UUID(), name: String, column: Int, row: Int, columnSpan: Int, rowSpan: Int) {
        self.id = id
        self.name = name
        self.column = column
        self.row = row
        self.columnSpan = columnSpan
        self.rowSpan = rowSpan
    }

    public var cells: GridRect { GridRect(column: column, row: row, columnSpan: columnSpan, rowSpan: rowSpan) }

    public mutating func setCells(_ cells: GridRect) {
        column = cells.column
        row = cells.row
        columnSpan = cells.columnSpan
        rowSpan = cells.rowSpan
    }
}

/// A rectangle of grid cells.
public struct GridRect: Equatable, Hashable, Sendable {
    public var column: Int
    public var row: Int
    public var columnSpan: Int
    public var rowSpan: Int

    public init(column: Int, row: Int, columnSpan: Int, rowSpan: Int) {
        self.column = column
        self.row = row
        self.columnSpan = columnSpan
        self.rowSpan = rowSpan
    }

    /// The cells spanned by two corner cells, in any order.
    public init(from a: (column: Int, row: Int), to b: (column: Int, row: Int)) {
        column = min(a.column, b.column)
        row = min(a.row, b.row)
        columnSpan = abs(a.column - b.column) + 1
        rowSpan = abs(a.row - b.row) + 1
    }

    public var lastColumn: Int { column + columnSpan - 1 }
    public var lastRow: Int { row + rowSpan - 1 }

    /// Kept inside a grid of `columns` × `rows`, at least one cell.
    public func clamped(columns: Int, rows: Int) -> GridRect {
        let cs = min(max(columnSpan, 1), columns)
        let rs = min(max(rowSpan, 1), rows)
        return GridRect(column: min(max(column, 0), columns - cs), row: min(max(row, 0), rows - rs),
                        columnSpan: cs, rowSpan: rs)
    }
}

/// The zones of one display and the grid they are drawn on.
public struct DisplayLayout: Codable, Equatable, Sendable, Identifiable {
    public var displayID: String
    /// The display's name when the layout was last edited, shown while it is disconnected.
    public var displayName: String
    public var columns: Int
    public var rows: Int
    public var zones: [Zone]

    public var id: String { displayID }

    public static let gridRange = 2...24
    public static let defaultColumns = 12
    public static let defaultRows = 8

    public init(displayID: String, displayName: String, columns: Int = defaultColumns, rows: Int = defaultRows, zones: [Zone] = []) {
        self.displayID = displayID
        self.displayName = displayName
        self.columns = min(max(columns, Self.gridRange.lowerBound), Self.gridRange.upperBound)
        self.rows = min(max(rows, Self.gridRange.lowerBound), Self.gridRange.upperBound)
        self.zones = zones
    }

    private enum CodingKeys: String, CodingKey { case displayID, displayName, columns, rows, zones }

    /// A file can hold anything, so the grid and every zone are brought back into range: a grid of 0 columns would
    /// otherwise divide by zero.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(displayID: try c.decode(String.self, forKey: .displayID), displayName: try c.decode(String.self, forKey: .displayName),
                  columns: try c.decode(Int.self, forKey: .columns), rows: try c.decode(Int.self, forKey: .rows),
                  zones: try c.decode([Zone].self, forKey: .zones))
        for index in zones.indices { zones[index].setCells(zones[index].cells.clamped(columns: columns, rows: rows)) }
    }

    /// A zone's area as fractions of the usable screen, origin top left.
    public func unitRect(for cells: GridRect) -> CGRect {
        CGRect(x: CGFloat(cells.column) / CGFloat(columns),
               y: CGFloat(cells.row) / CGFloat(rows),
               width: CGFloat(cells.columnSpan) / CGFloat(columns),
               height: CGFloat(cells.rowSpan) / CGFloat(rows))
    }

    public func zone(id: UUID) -> Zone? { zones.first { $0.id == id } }

    /// The zone under a point given as fractions of the usable area. Where zones overlap, the smallest wins,
    /// so a small zone drawn on top of a big one stays reachable.
    public func zone(atUnitPoint p: CGPoint) -> Zone? {
        zones
            .filter { unitRect(for: $0.cells).insetBy(dx: -0.0001, dy: -0.0001).contains(p) }
            .min { $0.columnSpan * $0.rowSpan < $1.columnSpan * $1.rowSpan }
    }

    /// The grid cell under a point given as fractions of the usable area.
    public func cell(atUnitPoint p: CGPoint) -> (column: Int, row: Int) {
        let c = Int((p.x * CGFloat(columns)).rounded(.down))
        let r = Int((p.y * CGFloat(rows)).rounded(.down))
        return (min(max(c, 0), columns - 1), min(max(r, 0), rows - 1))
    }

    /// Changes the grid and keeps every zone covering the same part of the screen as closely as the new grid
    /// allows.
    public mutating func regrid(columns newColumns: Int, rows newRows: Int) {
        let nc = min(max(newColumns, Self.gridRange.lowerBound), Self.gridRange.upperBound)
        let nr = min(max(newRows, Self.gridRange.lowerBound), Self.gridRange.upperBound)
        guard nc != columns || nr != rows else { return }
        for index in zones.indices {
            let u = unitRect(for: zones[index].cells)
            let c0 = Int((u.minX * CGFloat(nc)).rounded()), c1 = Int((u.maxX * CGFloat(nc)).rounded())
            let r0 = Int((u.minY * CGFloat(nr)).rounded()), r1 = Int((u.maxY * CGFloat(nr)).rounded())
            zones[index].setCells(GridRect(column: c0, row: r0, columnSpan: max(1, c1 - c0), rowSpan: max(1, r1 - r0))
                .clamped(columns: nc, rows: nr))
        }
        columns = nc
        rows = nr
    }

    /// A name for a new zone that no other zone on this display has: "Zone 1", "Zone 2"…
    public func nextZoneName() -> String {
        let names = Set(zones.map(\.name))
        var n = zones.count + 1
        while names.contains("Zone \(n)") { n += 1 }
        return "Zone \(n)"
    }
}
