import AppKit
import MaclovingOnboarding
import SwiftUI
import TilewiseCore

/// The menu bar item's menu: every position with its shortcut, the zones of the display in front, and the
/// app's own items. Choosing a position acts on the front window of the app you were using (opening this
/// menu does not bring Tilewise forward).
struct MenuBarMenu: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if !model.accessibility.isTrusted {
            Text("Tilewise needs Accessibility to move windows")
            Button("Allow Accessibility…") { model.accessibility.openSettings() }
            Divider()
        }
        Group {
            ForEach([TileAction.Group.halves, .quarters, .thirds], id: \.self) { group in
                Menu(group.title) {
                    ForEach(group.actions) { action in item(action) }
                }
            }
            ForEach(TileAction.Group.size.actions) { action in item(action) }
            Divider()
            ForEach(TileAction.Group.displays.actions) { action in item(action) }
                .disabled(model.displays.current().displays.count < 2)
            zonesMenu
        }
        .disabled(!model.accessibility.isTrusted)
        Divider()
        Button("Settings…") { showWindow(.zones) }
            .keyboardShortcut(",")
        Button(MaclovingOnboarding.welcomeTitle) {
            MaclovingOnboarding.show(style: TilewiseOnboarding.style) { TilewiseOnboarding.pages(model: model) }
        }
        Divider()
        Button("Quit Tilewise") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }

    private func item(_ action: TileAction) -> some View {
        Button(action.title) { model.engine.perform(.action(action)) }
            .menuShortcut(model.settings.settings.shortcuts[.action(action)])
    }

    @ViewBuilder
    private var zonesMenu: some View {
        let layouts = model.settings.settings.layouts.filter { layout in
            !layout.zones.isEmpty && model.displays.current().display(id: layout.displayID) != nil
        }
        if layouts.isEmpty {
            Button("Draw Zones…") { showWindow(.zones) }
        } else {
            Menu("Zones") {
                ForEach(layouts) { layout in
                    if layouts.count > 1 { Section(layout.displayName) { zoneItems(layout) } } else { zoneItems(layout) }
                }
                Divider()
                Button("Edit Zones…") { showWindow(.zones) }
            }
        }
    }

    private func zoneItems(_ layout: DisplayLayout) -> some View {
        ForEach(layout.zones) { zone in
            Button(zone.name) { model.engine.perform(.zone(zone.id)) }
                .menuShortcut(model.settings.settings.shortcuts[.zone(zone.id)])
        }
    }

    private func showWindow(_ tab: MainTab) {
        model.tab = tab
        NSApp.setActivationPolicy(.regular)
        openWindow(id: MainWindow.id)
        NSApp.activate()
    }
}

/// The app's own menus, shown while its window is open.
struct TilewiseCommands: Commands {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow
    @AppStorage(TextScale.defaultsKey) private var textScale: Double = 1

    var body: some Commands {
        CommandGroup(replacing: .appSettings) {
            Button("Settings…") {
                NSApp.setActivationPolicy(.regular)
                openWindow(id: MainWindow.id)
            }
            .keyboardShortcut(",")
        }
        CommandGroup(replacing: .newItem) {
            Button("New Zone") { ZoneCommands.newZone(model) }
                .keyboardShortcut("n")
                .disabled(model.tab != .zones || model.editedDisplayID == nil)
        }
        CommandGroup(after: .pasteboard) {
            Divider()
            Button("Delete Zone") { ZoneCommands.deleteSelected(model) }
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(model.tab != .zones || model.selectedZoneID == nil)
        }
        // The sidebar is always visible: no Hide Sidebar item.
        CommandGroup(replacing: .sidebar) {}
        CommandGroup(before: .toolbar) {
            ForEach(MainTab.allCases) { tab in
                Button(tab.title) { model.tab = tab }
                    .keyboardShortcut(tab.keyEquivalent, modifiers: .command)
            }
            Divider()
            Button("Bigger Text") { step(1) }
                .keyboardShortcut("+", modifiers: .command)
                .disabled(textScale >= Double(TextScale.steps.last!))
            Button("Smaller Text") { step(-1) }
                .keyboardShortcut("-", modifiers: .command)
                .disabled(textScale <= Double(TextScale.steps.first!))
            Button("Actual Size") { textScale = 1 }
                .keyboardShortcut("0", modifiers: .command)
                .disabled(textScale == 1)
            Divider()
        }
        CommandMenu("Arrange") {
            ForEach(TileAction.Group.allCases, id: \.self) { group in
                Section(group.title) {
                    ForEach(group.actions) { action in
                        Button(action.title) { model.engine.perform(.action(action)) }
                            .menuShortcut(model.settings.settings.shortcuts[.action(action)])
                    }
                }
            }
        }
    }

    private func step(_ delta: Int) {
        let steps = TextScale.steps.map(Double.init)
        let index = steps.firstIndex { $0 >= textScale - 0.001 } ?? 0
        textScale = steps[min(max(index + delta, 0), steps.count - 1)]
    }
}

/// Zone editing actions shared by the menus, the toolbar and the keyboard.
@MainActor
enum ZoneCommands {
    static func newZone(_ model: AppModel) {
        guard let id = model.editedDisplayID else { return }
        let layout = model.layout(for: id)
        // A new zone fills the middle of the grid; the person resizes it from there.
        let columns = max(1, layout.columns / 3), rows = max(1, layout.rows / 2)
        let zone = Zone(name: layout.nextZoneName(), column: (layout.columns - columns) / 2, row: (layout.rows - rows) / 2,
                        columnSpan: columns, rowSpan: rows)
        add(zone, to: id, model)
    }

    static func add(_ zone: Zone, to displayID: String, _ model: AppModel) {
        model.editLayout("Add Zone", displayID: displayID) { $0.zones.append(zone) }
        model.selectedZoneID = zone.id
        model.tab = .zones
    }

    static func deleteSelected(_ model: AppModel) {
        guard let id = model.editedDisplayID, let zoneID = model.selectedZoneID else { return }
        model.editLayout("Delete Zone", displayID: id) { $0.zones.removeAll { $0.id == zoneID } }
        model.selectedZoneID = nil
    }
}
