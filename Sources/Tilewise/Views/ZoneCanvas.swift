import SwiftUI
import TilewiseCore

/// The drawing of one display: a rounded well, the menu bar and Dock areas shaded, the grid over the usable
/// area, and the zones as rounded rectangles with their size. Drag on empty paper to draw a zone, drag a zone
/// to move it, drag its handles to resize it. With the keyboard: arrows move the selected zone, Shift-arrows
/// resize it, Tab picks the next zone, Delete removes it.
struct ZoneCanvas: View {
    let model: AppModel
    let displayID: String
    /// The display as connected now, or nil while it is disconnected (a 16:10 stand-in is drawn).
    let display: DisplayInfo?

    @Environment(\.undoManager) private var undoManager
    @Environment(\.textScale) private var textScale
    @FocusState private var focused: Bool
    @State private var interaction: Interaction?

    private enum Handle: CaseIterable { case n, s, e, w, ne, nw, se, sw }

    private enum Interaction: Equatable {
        case drawing(start: Cell, current: Cell)
        case moving(zone: UUID, start: GridRect, grab: Cell, current: Cell)
        case resizing(zone: UUID, start: GridRect, handle: Handle, current: Cell)
    }

    private struct Cell: Equatable { var column: Int; var row: Int }

    private var layout: DisplayLayout { model.layout(for: displayID) }
    private var gaps: Gaps { model.settings.settings.gaps }

    /// The display's frame and usable area, in points.
    private var screen: (frame: CGRect, visible: CGRect) {
        if let display { return (display.frame, display.visibleFrame) }
        let frame = CGRect(x: 0, y: 0, width: 1440, height: 900)
        return (frame, CGRect(x: 0, y: 25, width: 1440, height: 875))
    }

    var body: some View {
        GeometryReader { proxy in
            let geo = Geometry(screen: screen, in: proxy.size)
            ZStack(alignment: .topLeading) {
                Canvas { context, _ in draw(in: &context, geo: geo) }
                    .accessibilityHidden(true)
                labels(geo: geo)
                accessibilityZones(geo: geo)
            }
            .contentShape(Rectangle())
            .gesture(dragGesture(geo: geo))
        }
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .overlay {
            if focused && KeyboardNavigation.isOn {
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(Palette.accent, lineWidth: Line.focus).padding(1)
            }
        }
        .onKeyPress(phases: .down) { press in keyPressed(press) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Zone drawing for \(display?.name ?? layout.displayName)")
        .accessibilityHint("Drag on the drawing to add a zone.")
    }

    // MARK: Geometry

    private struct Geometry {
        let scale: CGFloat
        let frame: CGRect      // the whole display, in view points
        let visible: CGRect    // the usable area, in view points
        let screenFrame: CGRect

        init(screen: (frame: CGRect, visible: CGRect), in size: CGSize) {
            screenFrame = screen.frame
            let inset: CGFloat = 12
            let available = CGSize(width: max(1, size.width - inset * 2), height: max(1, size.height - inset * 2))
            scale = min(available.width / screen.frame.width, available.height / screen.frame.height)
            let w = screen.frame.width * scale, h = screen.frame.height * scale
            frame = CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h)
            visible = CGRect(x: frame.minX + (screen.visible.minX - screen.frame.minX) * scale,
                             y: frame.minY + (screen.visible.minY - screen.frame.minY) * scale,
                             width: screen.visible.width * scale, height: screen.visible.height * scale)
        }

        func rect(_ unit: CGRect) -> CGRect {
            CGRect(x: visible.minX + unit.minX * visible.width, y: visible.minY + unit.minY * visible.height,
                   width: unit.width * visible.width, height: unit.height * visible.height)
        }

        func unitPoint(_ p: CGPoint) -> CGPoint {
            CGPoint(x: (p.x - visible.minX) / visible.width, y: (p.y - visible.minY) / visible.height)
        }
    }

    private func cell(at point: CGPoint, geo: Geometry) -> Cell {
        let c = layout.cell(atUnitPoint: geo.unitPoint(point))
        return Cell(column: c.column, row: c.row)
    }

    /// The zones as they look right now, including a drag in progress.
    private var liveZones: [Zone] {
        var zones = layout.zones
        switch interaction {
        case let .moving(id, start, grab, current):
            if let i = zones.firstIndex(where: { $0.id == id }) {
                zones[i].setCells(GridRect(column: start.column + current.column - grab.column, row: start.row + current.row - grab.row,
                                           columnSpan: start.columnSpan, rowSpan: start.rowSpan).clamped(columns: layout.columns, rows: layout.rows))
            }
        case let .resizing(id, start, handle, current):
            if let i = zones.firstIndex(where: { $0.id == id }) { zones[i].setCells(resized(start, handle: handle, to: current)) }
        default:
            break
        }
        return zones
    }

    private var drawingRect: GridRect? {
        if case let .drawing(start, current) = interaction {
            return GridRect(from: (start.column, start.row), to: (current.column, current.row))
        }
        return nil
    }

    private func resized(_ r: GridRect, handle: Handle, to c: Cell) -> GridRect {
        var left = r.column, right = r.lastColumn, top = r.row, bottom = r.lastRow
        switch handle {
        case .w, .nw, .sw: left = min(c.column, right)
        case .e, .ne, .se: right = max(c.column, left)
        default: break
        }
        switch handle {
        case .n, .nw, .ne: top = min(c.row, bottom)
        case .s, .sw, .se: bottom = max(c.row, top)
        default: break
        }
        return GridRect(column: left, row: top, columnSpan: right - left + 1, rowSpan: bottom - top + 1)
    }

    // MARK: Drawing

    private func draw(in context: inout GraphicsContext, geo: Geometry) {
        let screenShape = Path(roundedRect: geo.frame, cornerRadius: 8, style: .continuous)
        context.fill(screenShape, with: .color(Palette.field))
        // Menu bar and Dock: shaded, because windows can't go there.
        context.drawLayer { layer in
            layer.clip(to: screenShape)
            for area in unusableAreas(geo) { layer.fill(Path(area), with: .color(Palette.hover)) }
        }
        // The grid.
        var grid = Path()
        for c in 1..<layout.columns {
            let x = (geo.visible.minX + geo.visible.width * CGFloat(c) / CGFloat(layout.columns)).rounded() + 0.5
            grid.move(to: CGPoint(x: x, y: geo.visible.minY)); grid.addLine(to: CGPoint(x: x, y: geo.visible.maxY))
        }
        for r in 1..<layout.rows {
            let y = (geo.visible.minY + geo.visible.height * CGFloat(r) / CGFloat(layout.rows)).rounded() + 0.5
            grid.move(to: CGPoint(x: geo.visible.minX, y: y)); grid.addLine(to: CGPoint(x: geo.visible.maxX, y: y))
        }
        context.stroke(grid, with: .color(Palette.hairline), lineWidth: 1)
        context.stroke(Path(roundedRect: geo.frame.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 8, style: .continuous),
                       with: .color(Palette.separator), lineWidth: Line.hairline)

        // Zones, bottom to top.
        for zone in drawOrder {
            let selected = zone.id == model.selectedZoneID
            let r = geo.rect(layout.unitRect(for: zone.cells)).insetBy(dx: 3, dy: 3)
            let shape = Path(roundedRect: r, cornerRadius: Radius.control, style: .continuous)
            context.fill(shape, with: .color(Palette.container))
            if selected { context.fill(shape, with: .color(Palette.accentWash)) }
            context.stroke(Path(roundedRect: r.insetBy(dx: 0.75, dy: 0.75), cornerRadius: Radius.control - 0.75, style: .continuous),
                           with: .color(selected ? Palette.accent : Palette.separator),
                           lineWidth: selected ? Line.focus : Line.outline)
            if selected { drawHandles(&context, around: r) }
        }
        // A zone being drawn.
        if let rect = drawingRect {
            let r = geo.rect(layout.unitRect(for: rect)).insetBy(dx: 3, dy: 3)
            context.fill(Path(roundedRect: r, cornerRadius: Radius.control, style: .continuous), with: .color(Palette.accentWash))
            context.stroke(Path(roundedRect: r.insetBy(dx: 0.75, dy: 0.75), cornerRadius: Radius.control, style: .continuous),
                           with: .color(Palette.accent), style: StrokeStyle(lineWidth: Line.outline, dash: [5, 4]))
        }
    }

    private func unusableAreas(_ geo: Geometry) -> [CGRect] {
        let f = geo.frame, v = geo.visible
        return [
            CGRect(x: f.minX, y: f.minY, width: f.width, height: v.minY - f.minY),
            CGRect(x: f.minX, y: v.maxY, width: f.width, height: f.maxY - v.maxY),
            CGRect(x: f.minX, y: v.minY, width: v.minX - f.minX, height: v.height),
            CGRect(x: v.maxX, y: v.minY, width: f.maxX - v.maxX, height: v.height),
        ].filter { $0.width > 0.5 && $0.height > 0.5 }
    }

    private func handlePoints(_ r: CGRect) -> [(Handle, CGPoint)] {
        [(.nw, CGPoint(x: r.minX, y: r.minY)), (.n, CGPoint(x: r.midX, y: r.minY)), (.ne, CGPoint(x: r.maxX, y: r.minY)),
         (.e, CGPoint(x: r.maxX, y: r.midY)), (.se, CGPoint(x: r.maxX, y: r.maxY)), (.s, CGPoint(x: r.midX, y: r.maxY)),
         (.sw, CGPoint(x: r.minX, y: r.maxY)), (.w, CGPoint(x: r.minX, y: r.midY))]
    }

    private func drawHandles(_ context: inout GraphicsContext, around r: CGRect) {
        for (_, p) in handlePoints(r) {
            let box = CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)
            context.fill(Path(ellipseIn: box), with: .color(.white))
            context.stroke(Path(ellipseIn: box), with: .color(Palette.accent), lineWidth: 1.5)
        }
    }

    // MARK: Labels

    @ViewBuilder
    private func labels(geo: Geometry) -> some View {
        let screen = self.screen
        let order = drawOrder
        let rects = order.map { geo.rect(layout.unitRect(for: $0.cells)).insetBy(dx: 3, dy: 3) }
        ForEach(Array(order.enumerated()), id: \.element.id) { index, zone in
            let r = rects[index]
            let above = Array(rects[(index + 1)...])
            let points = LayoutEngine.frame(unit: layout.unitRect(for: zone.cells), in: screen.visible, gaps: gaps)
            let selected = zone.id == model.selectedZoneID
            let showsShortcut = model.settings.settings.shortcuts[.zone(zone.id)] != nil && r.height > 64 * textScale
            let place = labelPlacement(in: r, lines: showsShortcut ? 3 : 2, avoiding: above)
            VStack(alignment: place.alignment.horizontal == .trailing ? .trailing : .leading, spacing: 1) {
                Text(zone.name).tw(.bodyStrong).foregroundStyle(selected ? Palette.accent : Palette.primary).lineLimit(1)
                Text(verbatim: "\(Int(points.width)) × \(Int(points.height))").tw(.measure).foregroundStyle(Palette.secondary).lineLimit(1)
                if showsShortcut, let combo = model.settings.settings.shortcuts[.zone(zone.id)] {
                    Text(verbatim: combo.description).tw(.measure).foregroundStyle(Palette.secondary).lineLimit(1)
                }
            }
            .padding(Space.s)
            .frame(width: max(0, r.width), height: max(0, r.height), alignment: place.alignment)
            .clipped()
            .position(x: r.midX, y: r.midY)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            // Whatever part of a label still lies under a zone drawn above it is hidden with that zone.
            .mask {
                Canvas { context, size in
                    context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
                    context.blendMode = .destinationOut
                    for a in above { context.fill(Path(roundedRect: a, cornerRadius: Radius.control, style: .continuous), with: .color(.black)) }
                }
            }
            .allowsHitTesting(false)
            .opacity(r.width > 56 && r.height > 34 && place.fits ? 1 : 0)
        }
        if layout.zones.isEmpty && interaction == nil {
            Text("Drag across the grid to draw a zone.")
                .tw(.body).foregroundStyle(Palette.secondary)
                .padding(.horizontal, Space.m).padding(.vertical, Space.s)
                .background(Palette.container, in: Capsule())
                .overlay(Capsule().strokeBorder(Palette.separator))
                .position(x: geo.visible.midX, y: geo.visible.midY)
                .allowsHitTesting(false)
        }
    }

    /// The zones from bottom to top: larger zones under smaller ones, which is also the zone a click picks
    /// (`DisplayLayout.zone(atUnitPoint:)`), and the selected zone on top so its handles and name show.
    private var drawOrder: [Zone] {
        let zones = liveZones.enumerated().sorted { a, b in
            let areaA = a.element.cells.columnSpan * a.element.cells.rowSpan
            let areaB = b.element.cells.columnSpan * b.element.cells.rowSpan
            return areaA != areaB ? areaA > areaB : a.offset < b.offset
        }.map(\.element)
        guard let id = model.selectedZoneID, let i = zones.firstIndex(where: { $0.id == id }) else { return zones }
        var ordered = zones
        ordered.append(ordered.remove(at: i))
        return ordered
    }

    /// Where a zone's label goes: the first corner of the zone that no zone above it covers.
    private func labelPlacement(in r: CGRect, lines: Int, avoiding above: [CGRect]) -> (alignment: Alignment, fits: Bool) {
        let size = CGSize(width: min(r.width, 150 * textScale), height: min(r.height, (CGFloat(lines) * 17 + 16) * textScale))
        let corners: [(Alignment, CGPoint)] = [
            (.topLeading, CGPoint(x: r.minX, y: r.minY)),
            (.topTrailing, CGPoint(x: r.maxX - size.width, y: r.minY)),
            (.bottomLeading, CGPoint(x: r.minX, y: r.maxY - size.height)),
            (.bottomTrailing, CGPoint(x: r.maxX - size.width, y: r.maxY - size.height)),
        ]
        for (alignment, origin) in corners {
            let box = CGRect(origin: origin, size: size)
            if !above.contains(where: { $0.insetBy(dx: 1, dy: 1).intersects(box) }) { return (alignment, true) }
        }
        return (.topLeading, false)
    }

    // MARK: Accessibility

    private func accessibilityZones(geo: Geometry) -> some View {
        ForEach(layout.zones) { zone in
            let r = geo.rect(layout.unitRect(for: zone.cells))
            let points = LayoutEngine.frame(unit: layout.unitRect(for: zone.cells), in: screen.visible, gaps: gaps)
            Color.clear
                .frame(width: r.width, height: r.height)
                .position(x: r.midX, y: r.midY)
                .accessibilityElement()
                .accessibilityLabel(zone.name)
                .accessibilityValue(spokenPlace(zone, points: points))
                .accessibilityAddTraits(zone.id == model.selectedZoneID ? [.isSelected, .isButton] : .isButton)
                .accessibilityAction { model.selectedZoneID = zone.id }
                .accessibilityAction(named: "Move left") { nudge(zone.id, dx: -1, dy: 0, grow: false) }
                .accessibilityAction(named: "Move right") { nudge(zone.id, dx: 1, dy: 0, grow: false) }
                .accessibilityAction(named: "Move up") { nudge(zone.id, dx: 0, dy: -1, grow: false) }
                .accessibilityAction(named: "Move down") { nudge(zone.id, dx: 0, dy: 1, grow: false) }
                .accessibilityAction(named: "Wider") { nudge(zone.id, dx: 1, dy: 0, grow: true) }
                .accessibilityAction(named: "Narrower") { nudge(zone.id, dx: -1, dy: 0, grow: true) }
                .accessibilityAction(named: "Taller") { nudge(zone.id, dx: 0, dy: 1, grow: true) }
                .accessibilityAction(named: "Shorter") { nudge(zone.id, dx: 0, dy: -1, grow: true) }
                .accessibilityAction(named: "Delete") {
                    model.selectedZoneID = zone.id
                    ZoneCommands.deleteSelected(model)
                }
        }
    }

    private func spokenPlace(_ zone: Zone, points: CGRect) -> String {
        let c = zone.cells
        let columns = "Columns \(c.column + 1) to \(c.lastColumn + 1) of \(layout.columns)"
        let rows = "rows \(c.row + 1) to \(c.lastRow + 1) of \(layout.rows)"
        let size = "\(Int(points.width)) by \(Int(points.height)) points"
        return [columns, rows, size].joined(separator: ", ")
    }

    // MARK: Pointer

    private func dragGesture(geo: Geometry) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { value in
                focused = true
                let current = cell(at: value.location, geo: geo)
                if let existing = interaction {
                    switch existing {
                    case let .drawing(start, _): interaction = .drawing(start: start, current: current)
                    case let .moving(id, start, grab, _): interaction = .moving(zone: id, start: start, grab: grab, current: current)
                    case let .resizing(id, start, handle, _): interaction = .resizing(zone: id, start: start, handle: handle, current: current)
                    }
                    return
                }
                let start = value.startLocation
                // A handle of the selected zone?
                if let id = model.selectedZoneID, let zone = layout.zone(id: id) {
                    let r = geo.rect(layout.unitRect(for: zone.cells)).insetBy(dx: 3, dy: 3)
                    if let hit = handlePoints(r).first(where: { hypot($0.1.x - start.x, $0.1.y - start.y) <= 8 }) {
                        interaction = .resizing(zone: id, start: zone.cells, handle: hit.0, current: current)
                        return
                    }
                }
                let unit = geo.unitPoint(start)
                // The selected zone is drawn on top, so a press inside it keeps it; otherwise the smallest zone there.
                let selected = model.selectedZoneID.flatMap { layout.zone(id: $0) }
                    .flatMap { layout.unitRect(for: $0.cells).contains(unit) ? $0 : nil }
                if let zone = selected ?? layout.zone(atUnitPoint: unit) {
                    model.selectedZoneID = zone.id
                    let grab = cell(at: start, geo: geo)
                    interaction = .moving(zone: zone.id, start: zone.cells, grab: grab, current: current)
                } else if geo.visible.contains(start) {
                    model.selectedZoneID = nil
                    interaction = .drawing(start: cell(at: start, geo: geo), current: current)
                }
            }
            .onEnded { _ in commit() }
    }

    private func commit() {
        defer { interaction = nil }
        guard let interaction else { return }
        switch interaction {
        case let .drawing(start, current):
            let cells = GridRect(from: (start.column, start.row), to: (current.column, current.row))
            let zone = Zone(name: layout.nextZoneName(), column: cells.column, row: cells.row,
                            columnSpan: cells.columnSpan, rowSpan: cells.rowSpan)
            model.editLayout("Draw Zone", displayID: displayID, undoManager: undoManager) { $0.zones.append(zone) }
            model.selectedZoneID = zone.id
        case let .moving(id, start, grab, current):
            guard current != grab else { return }
            let cells = GridRect(column: start.column + current.column - grab.column, row: start.row + current.row - grab.row,
                                 columnSpan: start.columnSpan, rowSpan: start.rowSpan).clamped(columns: layout.columns, rows: layout.rows)
            setCells(id, cells, "Move Zone")
        case let .resizing(id, start, handle, current):
            setCells(id, resized(start, handle: handle, to: current), "Resize Zone")
        }
    }

    private func setCells(_ id: UUID, _ cells: GridRect, _ name: String) {
        model.editLayout(name, displayID: displayID, undoManager: undoManager) { layout in
            if let i = layout.zones.firstIndex(where: { $0.id == id }) { layout.zones[i].setCells(cells) }
        }
    }

    // MARK: Keyboard

    private func keyPressed(_ press: KeyPress) -> KeyPress.Result {
        let zones = layout.zones
        switch press.key {
        case .tab:
            guard !zones.isEmpty else { return .ignored }
            let index = zones.firstIndex { $0.id == model.selectedZoneID } ?? -1
            let step = press.modifiers.contains(.shift) ? -1 : 1
            model.selectedZoneID = zones[((index + step) % zones.count + zones.count) % zones.count].id
            return .handled
        case .delete, .deleteForward:
            guard model.selectedZoneID != nil else { return .ignored }
            ZoneCommands.deleteSelected(model)
            return .handled
        case .leftArrow, .rightArrow, .upArrow, .downArrow:
            guard let id = model.selectedZoneID else { return .ignored }
            let dx = press.key == .leftArrow ? -1 : (press.key == .rightArrow ? 1 : 0)
            let dy = press.key == .upArrow ? -1 : (press.key == .downArrow ? 1 : 0)
            nudge(id, dx: dx, dy: dy, grow: press.modifiers.contains(.shift))
            return .handled
        default:
            return .ignored
        }
    }

    private func nudge(_ id: UUID, dx: Int, dy: Int, grow: Bool) {
        guard let zone = layout.zone(id: id) else { return }
        var c = zone.cells
        if grow {
            c.columnSpan = max(1, c.columnSpan + dx)
            c.rowSpan = max(1, c.rowSpan + dy)
        } else {
            c.column += dx
            c.row += dy
        }
        setCells(id, c.clamped(columns: layout.columns, rows: layout.rows), grow ? "Resize Zone" : "Move Zone")
    }
}
