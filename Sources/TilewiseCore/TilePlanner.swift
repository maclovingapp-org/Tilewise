import CoreGraphics

/// Decides where a window goes for a shortcut, a drag or an app rule. Pure: it gets the window's frame, the
/// displays and what Tilewise remembers, and returns a frame. The app then moves the window there.
public enum TilePlanner {
    public struct Plan: Equatable {
        public var frame: CGRect
        public var display: DisplayInfo
        /// The cycle step used (0 for targets that don't cycle).
        public var step: Int
    }

    public enum Outcome: Equatable {
        case move(Plan)
        /// Nothing to do, and why (shown nowhere; logged for diagnostics).
        case nothing(String)
    }

    /// - Parameters:
    ///   - window: the window's current frame (Accessibility coordinates).
    ///   - step: the cycle step for cycling actions (from `CycleTracker.nextStep`), 0 otherwise.
    ///   - restoreFrame: the frame Restore goes back to, if Tilewise remembers one.
    ///   - lastPlacement: the target that last placed this window, when it is still there (keeps a tiled
    ///     window tiled the same way when it moves to another display).
    public static func plan(_ target: TileTarget, window: CGRect, displays: DisplayArrangement,
                            settings: TilewiseSettings, step: Int = 0, restoreFrame: CGRect? = nil,
                            lastPlacement: (target: TileTarget, step: Int)? = nil) -> Outcome {
        guard let current = displays.display(for: window) else { return .nothing("No display") }
        let gaps = settings.gaps
        let usedStep = settings.cycleSizes ? step : 0

        switch target {
        case let .zone(id):
            guard let (layout, zone) = settings.zone(id: id) else { return .nothing("Zone deleted") }
            guard let display = displays.display(id: layout.displayID) else { return .nothing("Zone's display not connected") }
            let frame = LayoutEngine.frame(unit: layout.unitRect(for: zone.cells), in: display.visibleFrame, gaps: gaps)
            return .move(Plan(frame: frame, display: display, step: 0))

        case let .action(action):
            switch action {
            case .restore:
                guard let restoreFrame else { return .nothing("Nothing to restore") }
                let display = displays.display(for: restoreFrame) ?? current
                return .move(Plan(frame: reachable(restoreFrame, on: displays, nearest: display), display: display, step: 0))
            case .center:
                return .move(Plan(frame: LayoutEngine.centered(size: window.size, in: current.visibleFrame, gaps: gaps),
                                  display: current, step: 0))
            case .almostMaximize:
                return .move(Plan(frame: LayoutEngine.almostMaximized(in: current.visibleFrame, gaps: gaps),
                                  display: current, step: 0))
            case .nextDisplay, .previousDisplay:
                let destination = action == .nextDisplay ? displays.next(after: current) : displays.previous(before: current)
                guard let destination else { return .nothing("Only one display") }
                if let last = lastPlacement,
                   case let .move(replan) = plan(last.target, window: destination.visibleFrame, displays: displays,
                                                 settings: settings, step: last.step),
                   case .action = last.target {
                    // A tiled window stays tiled the same way on the other display.
                    return .move(Plan(frame: replan.frame, display: destination, step: last.step))
                }
                let frame = LayoutEngine.proportional(window, from: current.visibleFrame, to: destination.visibleFrame)
                return .move(Plan(frame: frame, display: destination, step: 0))
            default:
                let s = action.cycles ? usedStep : 0
                guard let frame = LayoutEngine.frame(for: action, step: s, in: current.visibleFrame, gaps: gaps) else {
                    return .nothing("No frame")
                }
                return .move(Plan(frame: frame, display: current, step: s))
            }
        }
    }

    /// `frame` when enough of its title bar is on a connected display to grab it, otherwise the frame moved onto
    /// `nearest`: the display the window came from may be unplugged by now.
    static func reachable(_ frame: CGRect, on displays: DisplayArrangement, nearest: DisplayInfo) -> CGRect {
        let titleBar = CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: min(28, frame.height))
        let canGrab = displays.displays.contains { display in
            let shown = display.frame.intersection(titleBar)
            return !shown.isNull && shown.width >= min(60, frame.width) && shown.height >= min(12, frame.height)
        }
        return canGrab ? frame : LayoutEngine.fit(frame, in: nearest.visibleFrame).roundedToPoints
    }

    /// The preview frame for a drag: the edge action or zone under the pointer, on the display under it.
    public static func dragTarget(cursor: CGPoint, displays: DisplayArrangement, settings: TilewiseSettings,
                                  held: KeyModifiers, regions: SnapRegions = .standard) -> (target: TileTarget, frame: CGRect, display: DisplayInfo)? {
        guard let display = displays.display(containing: cursor) else { return nil }
        let drag = settings.drag
        if drag.zoneModifier != .none, drag.zoneModifier.isSatisfied(by: held),
           let layout = settings.layout(for: display.id), !layout.zones.isEmpty {
            let v = display.visibleFrame
            let unit = CGPoint(x: (cursor.x - v.minX) / v.width, y: (cursor.y - v.minY) / v.height)
            guard let zone = layout.zone(atUnitPoint: unit) else { return nil }
            let frame = LayoutEngine.frame(unit: layout.unitRect(for: zone.cells), in: v, gaps: settings.gaps)
            return (.zone(zone.id), frame, display)
        }
        guard drag.snapToEdges, drag.requiredModifier.isSatisfied(by: held),
              let action = regions.action(cursor: cursor, screen: display.frame),
              let frame = LayoutEngine.frame(for: action, in: display.visibleFrame, gaps: settings.gaps) else { return nil }
        return (.action(action), frame, display)
    }
}
