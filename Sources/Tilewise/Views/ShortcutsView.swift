import SwiftUI
import TilewiseCore

/// Every built-in position and every zone, each with a small drawing, its name and its shortcut.
struct ShortcutsView: View {
    let model: AppModel
    @Environment(\.undoManager) private var undoManager

    private var isDefault: Bool {
        TileAction.allCases.allSatisfy { model.settings.settings.shortcuts[.action($0)] == ShortcutBook.defaults[.action($0)] }
    }

    var body: some View {
        ScreenPage(model: model, title: "Shortcuts",
                   subtitle: "Press a shortcut to put the front window there. Click one to record a new one.") {
            BarGroup {
                Button("Restore Defaults") {
                    model.edit("Restore Default Shortcuts", undoManager: undoManager) { s in
                        for action in TileAction.allCases { s.shortcuts[.action(action)] = ShortcutBook.defaults[.action(action)] }
                    }
                }
                .buttonStyle(BarButtonStyle())
                .disabled(isDefault)
                .help("Put back Tilewise’s shortcuts for the built-in positions. Zone shortcuts stay.")
            }
        } content: {
            SettingsGroup {
                SettingRow(title: "Press again to cycle",
                           detail: "Pressing a halves or quarters shortcut again steps through half, a third and two thirds.") {
                    Toggle("Press again to cycle", isOn: Binding(get: { model.settings.settings.cycleSizes },
                                                                set: { v in model.edit("Change Cycling", undoManager: undoManager) { $0.cycleSizes = v } }))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }
            }
            ForEach(TileAction.Group.allCases, id: \.self) { group in
                SettingsGroup(title: group.title) {
                    ForEach(Array(group.actions.enumerated()), id: \.element) { index, action in
                        if index > 0 { RowDivider() }
                        ShortcutRow(model: model, target: .action(action), title: action.title)
                    }
                }
            }
            zones
        }
    }

    @ViewBuilder
    private var zones: some View {
        let layouts = model.settings.settings.layouts.filter { !$0.zones.isEmpty }
        let rows = layouts.flatMap { layout in layout.zones.map { (layout, $0) } }
        SettingsGroup(title: "Zones") {
            if rows.isEmpty {
                SettingRow(title: "No zones yet", detail: "Zones you draw appear here, ready for a shortcut.") {
                    Button("Draw Zones") { model.tab = .zones }
                }
            } else {
                ForEach(Array(rows.enumerated()), id: \.element.1.id) { index, entry in
                    if index > 0 { RowDivider() }
                    ShortcutRow(model: model, target: .zone(entry.1.id), title: entry.1.name,
                                subtitle: layouts.count > 1 ? entry.0.displayName : nil, zoneUnit: entry.0.unitRect(for: entry.1.cells))
                }
            }
        }
    }
}

private struct ShortcutRow: View {
    let model: AppModel
    let target: TileTarget
    let title: String
    var subtitle: String? = nil
    var zoneUnit: CGRect? = nil

    var body: some View {
        HStack(alignment: .center, spacing: Space.m) {
            PositionDiagram(target: target, zoneUnit: zoneUnit, width: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).tw(.body).foregroundStyle(Palette.primary)
                if let subtitle { Text(subtitle).tw(.caption).foregroundStyle(Palette.secondary) }
                ForEach(model.notes(for: target), id: \.self) { note in
                    Text(note).tw(.caption).foregroundStyle(Palette.problem).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: Space.l)
            ShortcutField(model: model, target: target, label: title)
        }
        .padding(.horizontal, Metrics.cardPadding)
        .padding(.vertical, Space.s)
        .frame(minHeight: Metrics.rowHeight)
    }
}

/// Drag to snap, the keys that go with it, and the gaps.
struct SnappingView: View {
    let model: AppModel
    @Environment(\.undoManager) private var undoManager

    private var drag: DragSettings { model.settings.settings.drag }

    var body: some View {
        ScreenPage(model: model, title: "Snapping",
                   subtitle: "Drag a window to an edge or corner of the screen and let go to snap it.") {
            EmptyView()
        } content: {
            SettingsGroup(title: "Dragging") {
                SettingRow(title: "Snap at screen edges",
                           detail: "Left and right edges: halves. Corners: quarters. Top: maximise. Bottom: thirds, by where you let go.") {
                    Toggle("Snap at screen edges", isOn: dragBinding(\.snapToEdges, "Change Snapping"))
                        .labelsHidden().toggleStyle(.switch).controlSize(.small)
                }
                if drag.snapToEdges && model.systemTiling.tilesByEdgeDrag {
                    Banner(text: "macOS also tiles windows you drag to an edge, and it acts after Tilewise. Turn off “Drag windows to screen edges to tile” in Desktop & Dock › Windows.",
                           actionTitle: "Open Desktop & Dock") { model.systemTiling.openSettings() }
                        .padding(.horizontal, Space.s)
                        .padding(.bottom, Space.s)
                }
                RowDivider()
                SettingRow(title: "Only while holding",
                           detail: "Pick a key to stop windows snapping by accident. With None, every drag to an edge snaps.") {
                    modifierPicker("Key to hold for snapping", noneTitle: "None",
                                   selection: dragBinding(\.requiredModifier, "Change Snapping Key"), taken: drag.zoneModifier)
                        .disabled(!drag.snapToEdges)
                }
                RowDivider()
                SettingRow(title: "Show zones while holding",
                           detail: "Hold this key while dragging to see the display’s zones and drop the window on one.") {
                    modifierPicker("Key to hold for zones", noneTitle: "Off",
                                   selection: dragBinding(\.zoneModifier, "Change Zone Key"), taken: drag.requiredModifier)
                }
                RowDivider()
                SettingRow(title: "Restore size when dragged away",
                           detail: "A window Tilewise placed gets its earlier size back as soon as you drag it off.") {
                    Toggle("Restore size when dragged away", isOn: dragBinding(\.restoreSizeOnDragAway, "Change Restore"))
                        .labelsHidden().toggleStyle(.switch).controlSize(.small)
                }
            }
            SettingsGroup(title: "Gaps") {
                SettingRow(title: "Between windows", detail: "Space where two placed windows meet.") {
                    PointStepper(label: "Gap between windows", value: gapBinding(\.inner))
                }
                RowDivider()
                SettingRow(title: "At screen edges", detail: "Space between a window and the edge of the screen.") {
                    PointStepper(label: "Gap at screen edges", value: gapBinding(\.outer))
                }
                RowDivider()
                GapDiagram(gaps: model.settings.settings.gaps)
                    .frame(height: 150)
                    .padding(Metrics.cardPadding)
            }
        }
    }

    /// The modifier keys as a segmented control. A key the other setting already uses can't be chosen.
    private func modifierPicker(_ label: String, noneTitle: String, selection: Binding<DragModifier>, taken: DragModifier) -> some View {
        Picker(label, selection: Binding(get: { selection.wrappedValue },
                                         set: { v in if v == .none || v != taken { selection.wrappedValue = v } })) {
            ForEach(DragModifier.allCases, id: \.self) { modifier in
                Text(modifier == .none ? noneTitle : "\(modifier.symbol) \(modifier.title)")
                    .tag(modifier)
                    .selectionDisabled(modifier != .none && modifier == taken)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        .help(taken == .none ? label : "\(label). \(taken.title) is used by the other setting.")
    }

    private func dragBinding<T: Equatable>(_ key: WritableKeyPath<DragSettings, T>, _ name: String) -> Binding<T> {
        Binding(get: { model.settings.settings.drag[keyPath: key] },
                set: { v in model.edit(name, undoManager: undoManager) { $0.drag[keyPath: key] = v } })
    }

    private func gapBinding(_ key: WritableKeyPath<Gaps, Double>) -> Binding<Double> {
        Binding(get: { model.settings.settings.gaps[keyPath: key] },
                set: { v in model.edit("Change Gaps", undoManager: undoManager) { $0.gaps[keyPath: key] = v } })
    }
}

/// A point value with a native stepper beside it.
private struct PointStepper: View {
    let label: String
    @Binding var value: Double

    var body: some View {
        HStack(spacing: Space.s) {
            Text(verbatim: "\(Int(value)) pt").tw(.measure).foregroundStyle(Palette.primary).frame(minWidth: 40, alignment: .trailing)
            Stepper(label, value: $value, in: Gaps.range, step: 2).labelsHidden()
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(label)
        .accessibilityValue("\(Int(value)) points")
    }
}

/// A preview of the gaps: a screen with two windows, the gaps drawn to scale.
private struct GapDiagram: View {
    let gaps: Gaps

    var body: some View {
        HStack(spacing: Space.l) {
            Canvas { context, size in
                let screen = CGRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1)
                let screenShape = Path(roundedRect: screen, cornerRadius: 8, style: .continuous)
                context.fill(screenShape, with: .color(Palette.field))
                context.stroke(screenShape, with: .color(Palette.separator), lineWidth: 1)
                // Drawn as a 480-point-wide screen, so gaps of a few points stay visible.
                let scale = screen.width / 480
                let outer = gaps.outer * scale, inner = gaps.inner * scale
                let usable = screen.insetBy(dx: outer, dy: outer)
                let leftWidth = (usable.width - inner) / 2
                let left = CGRect(x: usable.minX, y: usable.minY, width: leftWidth, height: usable.height)
                let right = CGRect(x: left.maxX + inner, y: usable.minY, width: leftWidth, height: usable.height)
                for r in [left, right] {
                    let shape = Path(roundedRect: r, cornerRadius: 5, style: .continuous)
                    context.fill(shape, with: .color(Palette.container))
                    context.fill(shape, with: .color(Palette.accentWash))
                    context.stroke(shape, with: .color(Palette.accent), lineWidth: 1.5)
                }
            }
            .aspectRatio(16 / 10, contentMode: .fit)
            Text(verbatim: "\(Int(gaps.inner)) pt between windows\n\(Int(gaps.outer)) pt at screen edges")
                .tw(.caption).foregroundStyle(Palette.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Gap preview")
        .accessibilityValue("\(Int(gaps.inner)) points between windows, \(Int(gaps.outer)) points at screen edges")
    }
}
