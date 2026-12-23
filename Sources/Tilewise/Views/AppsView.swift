import AppKit
import MaclovingOnboarding
import SwiftUI
import TilewiseCore
import UniformTypeIdentifiers

/// Per-app exceptions: leave an app's windows alone, or open its new windows in a zone.
struct AppsView: View {
    let model: AppModel
    @Environment(\.undoManager) private var undoManager
    @State private var dropTargeted = false

    var body: some View {
        ScreenPage(model: model, title: "Apps",
                   subtitle: "Tilewise arranges every app’s windows unless you say otherwise here.") {
            addMenu
        } content: {
            SettingsGroup(title: "Exceptions", footer: "Drop an app from Finder here to add it.") {
                if model.settings.settings.exceptions.isEmpty {
                    ContentUnavailableView {
                        Label("No Exceptions", systemImage: "macwindow")
                    } description: {
                        Text("Shortcuts and drags work on every app’s windows. Add an app to leave it alone or to open its windows in a zone.")
                    }
                    .padding(.vertical, Space.l)
                } else {
                    ForEach(Array(model.settings.settings.exceptions.enumerated()), id: \.element.id) { index, exception in
                        if index > 0 { RowDivider() }
                        ExceptionRow(model: model, exception: exception)
                    }
                }
            }
            .overlay {
                if dropTargeted {
                    RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                        .strokeBorder(Palette.accent, style: StrokeStyle(lineWidth: Line.focus, dash: [6, 4]))
                        .allowsHitTesting(false)
                }
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
            for provider in providers {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    Task { @MainActor in add(url) }
                }
            }
            return true
        }
    }

    private var addMenu: some View {
        Menu {
            let running = NSWorkspace.shared.runningApplications
                .filter { $0.activationPolicy == .regular && $0.bundleIdentifier != nil && $0.bundleIdentifier != Brand.bundleID }
                .filter { app in !model.settings.settings.exceptions.contains { $0.bundleID == app.bundleIdentifier } }
                .sorted { ($0.localizedName ?? "") < ($1.localizedName ?? "") }
            Section("Open Apps") {
                ForEach(running, id: \.processIdentifier) { app in
                    Button(app.localizedName ?? app.bundleIdentifier ?? "App") {
                        if let id = app.bundleIdentifier { add(bundleID: id, name: app.localizedName ?? id) }
                    }
                }
            }
            Divider()
            Button("Choose an App…") { choose() }
        } label: {
            Label("Add App", systemImage: "plus")
        }
        .menuStyle(.button)
        .mainActionStyle()
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Add an app that is open, or choose one")
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowsMultipleSelection = true
        panel.prompt = "Add"
        if panel.runModal() == .OK { panel.urls.forEach(add) }
    }

    private func add(_ url: URL) {
        guard let bundle = Bundle(url: url), let id = bundle.bundleIdentifier, id != Brand.bundleID else { return }
        let name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        add(bundleID: id, name: name)
    }

    private func add(bundleID: String, name: String) {
        guard !model.settings.settings.exceptions.contains(where: { $0.bundleID == bundleID }) else { return }
        model.edit("Add App", undoManager: undoManager) {
            $0.exceptions.append(AppException(bundleID: bundleID, name: name, rule: .ignore))
        }
    }
}

private struct ExceptionRow: View {
    let model: AppModel
    let exception: AppException
    @Environment(\.undoManager) private var undoManager

    private enum Kind: Hashable { case ignore, zone }

    var body: some View {
        HStack(spacing: Space.m) {
            Image(nsImage: icon).resizable().frame(width: 28, height: 28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(exception.name).tw(.body).foregroundStyle(Palette.primary).lineLimit(1)
                Text(exception.bundleID).tw(.caption).foregroundStyle(Palette.secondary).lineLimit(1).truncationMode(.middle)
                if case let .openInZone(_, zoneID) = exception.rule, model.settings.settings.zone(id: zoneID) == nil {
                    Text("Its zone was deleted. Pick another.").tw(.caption).foregroundStyle(Palette.problem)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Picker("Rule for \(exception.name)", selection: kindBinding) {
                Text("Leave Alone").tag(Kind.ignore)
                Text("Open in Zone").tag(Kind.zone).selectionDisabled(allZones.isEmpty)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .help(allZones.isEmpty ? "Draw a zone first to open this app’s windows in it." : "What Tilewise does with this app’s windows")
            // A reserved slot keeps the rule controls aligned from row to row; a long zone name widens it.
            Group {
                if case .openInZone = exception.rule { zoneMenu } else { Color.clear.frame(height: 1) }
            }
            .frame(minWidth: 200, alignment: .trailing)
            .fixedSize(horizontal: true, vertical: false)
            GlyphButton(glyph: .trash, label: "Remove \(exception.name)", help: "Remove this exception") {
                model.edit("Remove App", undoManager: undoManager) { s in s.exceptions.removeAll { $0.id == exception.id } }
            }
        }
        .padding(.horizontal, Metrics.cardPadding)
        .padding(.vertical, Space.s)
        .frame(minHeight: Metrics.rowHeight)
        .accessibilityElement(children: .contain)
    }

    private var icon: NSImage {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: exception.bundleID) {
            return NSWorkspace.shared.icon(forFile: url.path)
        }
        return NSWorkspace.shared.icon(for: .application)
    }

    private var allZones: [(layout: DisplayLayout, zone: Zone)] {
        model.settings.settings.layouts.flatMap { layout in layout.zones.map { (layout, $0) } }
    }

    private var kindBinding: Binding<Kind> {
        Binding {
            if case .openInZone = exception.rule { return .zone }
            return .ignore
        } set: { kind in
            switch kind {
            case .ignore: setRule(.ignore)
            case .zone:
                if case .openInZone = exception.rule { return }
                if let first = allZones.first { setRule(.openInZone(displayID: first.layout.displayID, zoneID: first.zone.id)) }
            }
        }
    }

    private var zoneMenu: some View {
        Picker("Zone for \(exception.name)", selection: zoneBinding) {
            if currentZoneID == nil { Text("Choose Zone").tag(UUID?.none) }
            ForEach(allZones, id: \.zone.id) { entry in
                Text(allZoneDisplays > 1 ? "\(entry.zone.name) (\(entry.layout.displayName))" : entry.zone.name)
                    .tag(Optional(entry.zone.id))
            }
        }
        .pickerStyle(.menu)
        .labelsHidden()
        .fixedSize()
        .accessibilityValue(currentZoneName)
    }

    private var allZoneDisplays: Int { Set(allZones.map(\.layout.displayID)).count }

    private var currentZoneID: UUID? {
        if case let .openInZone(_, zoneID) = exception.rule, model.settings.settings.zone(id: zoneID) != nil { return zoneID }
        return nil
    }

    private var zoneBinding: Binding<UUID?> {
        Binding(get: { currentZoneID }, set: { id in
            guard let id, let entry = allZones.first(where: { $0.zone.id == id }) else { return }
            setRule(.openInZone(displayID: entry.layout.displayID, zoneID: entry.zone.id))
        })
    }

    private var currentZoneName: String {
        if case let .openInZone(_, zoneID) = exception.rule, let found = model.settings.settings.zone(id: zoneID) { return found.zone.name }
        return "Choose Zone"
    }

    private func setRule(_ rule: AppException.Rule) {
        model.edit("Change App Rule", undoManager: undoManager) { s in
            if let i = s.exceptions.firstIndex(where: { $0.id == exception.id }) { s.exceptions[i].rule = rule }
        }
    }
}

/// Opening at login, the Accessibility permission, and the welcome.
struct GeneralView: View {
    let model: AppModel

    var body: some View {
        ScreenPage(model: model, title: "General", subtitle: "Tilewise lives in the menu bar. Close this window and it keeps working.") {
            EmptyView()
        } content: {
            SettingsGroup(title: "Permission") {
                SettingRow(title: "Accessibility",
                           detail: "Tilewise moves and resizes other apps’ windows through Accessibility. It reads window positions and sizes, nothing else.") {
                    VStack(alignment: .trailing, spacing: Space.s) {
                        StatusLine(tone: model.accessibility.isTrusted ? .good : .attention,
                                   text: model.accessibility.isTrusted ? "Allowed" : "Not allowed yet")
                        Button("Open Privacy Settings") { model.accessibility.openSettings() }
                    }
                }
            }
            SettingsGroup(title: "Startup") {
                SettingRow(title: "Open at login", detail: loginDetail) {
                    VStack(alignment: .trailing, spacing: Space.s) {
                        Toggle("Open at login", isOn: Binding(get: { model.launchAtLogin.isEnabled },
                                                              set: { model.launchAtLogin.set($0) }))
                            .labelsHidden().toggleStyle(.switch).controlSize(.small)
                        if model.launchAtLogin.needsApproval {
                            Button("Open Login Items Settings") { model.launchAtLogin.openLoginItemsSettings() }
                        }
                    }
                }
            }
            SettingsGroup(title: "Help") {
                SettingRow(title: "Welcome", detail: "The short introduction from the first launch.") {
                    Button("Show Welcome") {
                        MaclovingOnboarding.show(style: TilewiseOnboarding.style) { TilewiseOnboarding.pages(model: model) }
                    }
                }
                RowDivider()
                SettingRow(title: "Settings file", detail: "Your zones, shortcuts and rules, in one file you can back up.") {
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([Brand.applicationSupport.appendingPathComponent("Settings.json")])
                    }
                    .disabled(model.isFixture)
                }
            }
        }
    }

    private var loginDetail: String {
        if let error = model.launchAtLogin.lastError { return error }
        if model.launchAtLogin.needsApproval { return "Waiting for your approval in Login Items settings." }
        return "Start Tilewise when you log in, so your shortcuts are always ready."
    }
}
