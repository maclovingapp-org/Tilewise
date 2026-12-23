import SwiftUI
import TilewiseCore

/// Zones: the display chosen in the sidebar, drawn with its grid and zones; the inspector lists the zones and
/// edits the selected one's name and shortcut.
struct ZonesView: View {
    let model: AppModel
    @Environment(\.undoManager) private var undoManager

    private var displayID: String? { model.editedDisplayID ?? model.editableDisplays.first?.id }

    var body: some View {
        if let displayID {
            let layout = model.layout(for: displayID)
            let display = model.displays.arrangement.display(id: displayID)
            ScreenPage(model: model, title: display?.name ?? layout.displayName, subtitle: subtitle(display), scrolls: false) {
                BarGroup {
                    gridMenu(displayID, layout: layout)
                }
                Button { ZoneCommands.newZone(model) } label: {
                    Label("New Zone", systemImage: "plus")
                }
                .mainActionStyle()
                .help("New Zone (⌘N)")
            } content: {
                HStack(spacing: Metrics.gutter) {
                    ZoneCanvas(model: model, displayID: displayID, display: display)
                        .id(displayID)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    ZoneInspector(model: model, displayID: displayID)
                        .frame(width: Metrics.inspectorWidth)
                }
                .padding(.horizontal, Metrics.barPadding)
                .padding(.bottom, Metrics.barPadding)
                .onAppear { if model.editedDisplayID == nil { model.editedDisplayID = displayID } }
            }
        } else {
            ScreenPage(model: model, title: "Zones", scrolls: false) {
                EmptyView()
            } content: {
                ContentUnavailableView("No Display Found", systemImage: "display",
                                       description: Text("Tilewise shows your displays here when macOS reports them."))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func subtitle(_ display: DisplayInfo?) -> String {
        guard let d = display else { return "Not connected. Its zones come back when it does." }
        return String(format: "%@ · usable %d × %d pt", d.sizeDescription, Int(d.visibleFrame.width), Int(d.visibleFrame.height))
    }

    /// The grid zones snap to, as a menu in the top bar: columns and rows.
    private func gridMenu(_ displayID: String, layout: DisplayLayout) -> some View {
        Menu {
            Picker("Columns", selection: gridBinding(displayID, columns: true)) {
                ForEach(Array(DisplayLayout.gridRange), id: \.self) { n in Text(verbatim: "\(n) columns").tag(Double(n)) }
            }
            Picker("Rows", selection: gridBinding(displayID, columns: false)) {
                ForEach(Array(DisplayLayout.gridRange), id: \.self) { n in Text(verbatim: "\(n) rows").tag(Double(n)) }
            }
        } label: {
            HStack(spacing: Space.xs + 2) {
                Image(systemName: "square.grid.3x3")
                Text(verbatim: "\(layout.columns) × \(layout.rows) Grid").monospacedDigit()
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(Palette.secondary)
            }
        }
        .menuStyle(.button)
        .buttonStyle(BarButtonStyle())
        .menuIndicator(.hidden)
        .fixedSize()
        .help("The grid zones snap to on this display")
        .accessibilityLabel("Grid")
        .accessibilityValue("\(layout.columns) columns, \(layout.rows) rows")
    }

    private func gridBinding(_ displayID: String, columns: Bool) -> Binding<Double> {
        Binding {
            let layout = model.layout(for: displayID)
            return Double(columns ? layout.columns : layout.rows)
        } set: { value in
            model.editLayout("Change Grid", displayID: displayID, undoManager: undoManager) { layout in
                layout.regrid(columns: columns ? Int(value) : layout.columns, rows: columns ? layout.rows : Int(value))
            }
        }
    }
}

/// The inspector: the display's zones, then the selected zone's name, shortcut, place and size. One inset,
/// rounded, flat panel; its geometry stays the same with or without a selection.
private struct ZoneInspector: View {
    let model: AppModel
    let displayID: String
    @Environment(\.undoManager) private var undoManager
    @State private var name = ""

    private var layout: DisplayLayout { model.layout(for: displayID) }
    private var zone: Zone? { model.selectedZoneID.flatMap { layout.zone(id: $0) } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                zoneList
                Divider()
                if let zone {
                    details(zone)
                } else {
                    VStack(alignment: .leading, spacing: Space.s) {
                        Text("No Zone Selected").tw(.bodyStrong).foregroundStyle(Palette.primary)
                        hint("Draw", "Drag across empty grid squares.")
                        hint("Move", "Drag a zone, or use the arrow keys.")
                        hint("Resize", "Drag a handle, or Shift and an arrow key.")
                        hint("Use", "Hold \(model.settings.settings.drag.zoneModifier.title) while dragging a window to drop it on a zone.")
                    }
                }
            }
            .padding(Space.l)
        }
        .scrollIndicators(.automatic)
        .background(Palette.panel, in: RoundedRectangle(cornerRadius: Radius.inspector, style: .continuous))
        .onChange(of: model.selectedZoneID, initial: true) { _, _ in name = zone?.name ?? "" }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Inspector")
    }

    @ViewBuilder
    private var zoneList: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text("Zones").tw(.sectionHeading).foregroundStyle(Palette.secondary).accessibilityAddTraits(.isHeader)
            if layout.zones.isEmpty {
                Text("No zones on this display yet. Drag across the grid, or press ⌘N.")
                    .tw(.caption).foregroundStyle(Palette.secondary).fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(spacing: 2) {
                    ForEach(layout.zones) { zone in
                        ZoneRow(model: model, layout: layout, zone: zone, isSelected: zone.id == model.selectedZoneID) {
                            model.selectedZoneID = zone.id
                        }
                    }
                }
            }
        }
    }

    private func hint(_ title: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s) {
            Text(title).tw(.label).foregroundStyle(Palette.primary).frame(width: 52, alignment: .leading)
            Text(text).tw(.caption).foregroundStyle(Palette.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func details(_ zone: Zone) -> some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text("Name").tw(.caption).foregroundStyle(Palette.secondary)
            TextField("Zone name", text: $name, prompt: Text("Zone name"))
                .textFieldStyle(.roundedBorder)
                .onSubmit { commitName(zone) }
                .onChange(of: name) { _, _ in commitName(zone) }
        }
        VStack(alignment: .leading, spacing: Space.xs) {
            Text("Shortcut").tw(.caption).foregroundStyle(Palette.secondary)
            ShortcutField(model: model, target: .zone(zone.id), label: zone.name, alignment: .leading)
            ForEach(model.notes(for: .zone(zone.id)), id: \.self) { note in
                Text(note).tw(.caption).foregroundStyle(Palette.problem).fixedSize(horizontal: false, vertical: true)
            }
        }
        measurements(zone)
        Button(role: .destructive) { ZoneCommands.deleteSelected(model) } label: {
            Label("Delete Zone", systemImage: "trash")
        }
        .help("Delete this zone (⌘⌫). Undo brings it back.")
    }

    private func measurements(_ zone: Zone) -> some View {
        let c = zone.cells
        let display = model.displays.arrangement.display(id: displayID)
        let points = display.map { LayoutEngine.frame(unit: layout.unitRect(for: c), in: $0.visibleFrame, gaps: model.settings.settings.gaps) }
        return VStack(alignment: .leading, spacing: Space.xs + 2) {
            Text("Measurements").tw(.sectionHeading).foregroundStyle(Palette.secondary).accessibilityAddTraits(.isHeader)
            row("Columns", "\(c.column + 1)–\(c.lastColumn + 1) of \(layout.columns)")
            row("Rows", "\(c.row + 1)–\(c.lastRow + 1) of \(layout.rows)")
            if let points, let display {
                row("Size", "\(Int(points.width)) × \(Int(points.height)) pt")
                row("Origin", "\(Int(points.minX - display.frame.minX)), \(Int(points.minY - display.frame.minY))")
            }
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).tw(.label).foregroundStyle(Palette.secondary)
            Spacer()
            Text(value).tw(.measure).foregroundStyle(Palette.primary)
        }
        .accessibilityElement(children: .combine)
    }

    private func commitName(_ zone: Zone) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != zone.name else { return }
        model.editLayout("Rename Zone", displayID: displayID, undoManager: undoManager) { layout in
            if let i = layout.zones.firstIndex(where: { $0.id == zone.id }) { layout.zones[i].name = trimmed }
        }
    }
}

/// A zone in the inspector's list: a small drawing of where it is, its name and its shortcut. No separators,
/// so nothing cuts through the rounded selection.
private struct ZoneRow: View {
    let model: AppModel
    let layout: DisplayLayout
    let zone: Zone
    let isSelected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.s) {
                PositionDiagram(target: .zone(zone.id), zoneUnit: layout.unitRect(for: zone.cells), width: 22)
                Text(zone.name).tw(isSelected ? .bodyStrong : .body).foregroundStyle(Palette.primary).lineLimit(1)
                Spacer(minLength: Space.xs)
                if let combo = model.settings.settings.shortcuts[.zone(zone.id)] {
                    Text(verbatim: combo.description).tw(.measure).foregroundStyle(Palette.secondary)
                }
            }
            .padding(.horizontal, Space.s)
            .frame(height: Metrics.sidebarRowHeight)
            .background(isSelected ? Palette.accentWash : (hovering ? Palette.hover.opacity(0.6) : .clear),
                        in: RoundedRectangle(cornerRadius: Radius.row, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(zone.name)
        .accessibilityValue(model.settings.settings.shortcuts[.zone(zone.id)]?.spokenDescription ?? "No shortcut")
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
    }
}
