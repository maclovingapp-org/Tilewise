import CoreGraphics

/// Remembers, per window, what Tilewise last did to it, so that pressing the same shortcut again steps to the
/// next size, and only when the window is still where Tilewise left it.
public struct CycleTracker<Key: Hashable> {
    public struct Entry: Equatable {
        public var target: TileTarget
        public var step: Int
        /// The frame the window really had after the move (read back), not the frame asked for.
        public var frame: CGRect
        public var displayID: String
    }

    private var entries: [Key: Entry] = [:]
    public init() {}

    /// The cycle step to use for `target`: the next one when the window was last put there by the same
    /// target on the same display and has not moved since, otherwise the first.
    public func nextStep(for key: Key, target: TileTarget, currentFrame: CGRect, displayID: String) -> Int {
        guard let last = entries[key], last.target == target, last.displayID == displayID,
              last.frame.isClose(to: currentFrame, tolerance: 4) else { return 0 }
        return (last.step + 1) % TileAction.cycleFractions.count
    }

    public mutating func record(_ key: Key, target: TileTarget, step: Int, frame: CGRect, displayID: String) {
        entries[key] = Entry(target: target, step: step, frame: frame, displayID: displayID)
    }

    public func entry(for key: Key) -> Entry? { entries[key] }

    public mutating func forget(_ key: Key) { entries[key] = nil }

    /// Drops entries whose windows are gone.
    public mutating func retain(where keep: (Key) -> Bool) { entries = entries.filter { keep($0.key) } }

    public var count: Int { entries.count }
}

/// The frame each window had before Tilewise first moved it, for Restore and for dragging a snapped window away.
public struct RestoreBook<Key: Hashable> {
    public struct Record: Equatable {
        /// Where the window was before Tilewise placed it.
        public var original: CGRect
        /// Where Tilewise last put it.
        public var applied: CGRect
    }

    private var records: [Key: Record] = [:]
    public init() {}

    /// Call after Tilewise moves a window from `before` to `after`. A window already in Tilewise's care keeps
    /// its original frame across several moves; a window the person moved by hand since starts over.
    public mutating func noteMove(_ key: Key, from before: CGRect, to after: CGRect) {
        if var record = records[key], record.applied.isClose(to: before, tolerance: 4) {
            record.applied = after
            records[key] = record
        } else {
            records[key] = Record(original: before, applied: after)
        }
    }

    /// The frame Restore puts the window back to, when it is still where Tilewise put it.
    public func restoreFrame(for key: Key, current: CGRect) -> CGRect? {
        guard let record = records[key], record.applied.isClose(to: current, tolerance: 4) else { return nil }
        return record.original
    }

    public func record(for key: Key) -> Record? { records[key] }

    public mutating func forget(_ key: Key) { records[key] = nil }

    public mutating func retain(where keep: (Key) -> Bool) { records = records.filter { keep($0.key) } }

    public var count: Int { records.count }
}

public enum DragRestore {
    /// The frame for a snapped window that the person starts dragging away: its size from before the snap,
    /// placed so the pointer keeps the same relative spot across the title bar and the same distance from
    /// the top edge.
    public static func frame(restoring original: CGSize, from current: CGRect, cursor: CGPoint) -> CGRect {
        let relativeX = current.width > 0 ? (cursor.x - current.minX) / current.width : 0.5
        let offsetY = min(max(cursor.y - current.minY, 0), original.height)
        let x = cursor.x - relativeX * original.width
        let y = cursor.y - offsetY
        return CGRect(x: x.rounded(), y: y.rounded(), width: original.width, height: original.height)
    }
}
