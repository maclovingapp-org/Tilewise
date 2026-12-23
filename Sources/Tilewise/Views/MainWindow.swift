import AppKit
import MaclovingKit
import SwiftUI
import TilewiseCore

/// The settings and zone editor window, in the Macloving main-window profile: a translucent frame with an
/// always-visible sidebar, and one opaque rounded container that holds the selected screen.
struct MainWindow: View {
    static let id = "main"
    let model: AppModel
    @Environment(\.openWindow) private var openWindow
    @AppStorage(TextScale.defaultsKey) private var textScale: Double = 1

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.container, style: .continuous)
        HStack(spacing: 0) {
            Sidebar(model: model)
                .frame(width: Metrics.sidebarWidth)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Palette.container, in: shape)
                .clipShape(shape)
                .shadow(color: .black.opacity(0.02), radius: 5, y: 1)
                .padding([.top, .trailing, .bottom], Metrics.containerMargin)
        }
        .ignoresSafeArea()
        .frame(minWidth: Metrics.windowMinSize.width, minHeight: Metrics.windowMinSize.height)
        .containerBackground(for: .window) { WindowMaterial() }
        .environment(\.textScale, CGFloat(textScale))
        .onAppear {
            WindowOpener.open = { openWindow(id: MainWindow.id) }
            NSApp.setActivationPolicy(.regular)
            model.reservedShortcuts = HotKeyService.systemReservedShortcuts()
            model.launchAtLogin.refresh()
        }
        .onDisappear {
            // Back to a menu bar app: no Dock icon, no menu bar of its own.
            NSApp.setActivationPolicy(.accessory)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.tab {
        case .zones: ZonesView(model: model)
        case .shortcuts: ShortcutsView(model: model)
        case .snapping: SnappingView(model: model)
        case .apps: AppsView(model: model)
        case .general: GeneralView(model: model)
        }
    }
}

// MARK: - Sidebar

/// The sections, then the displays (each opens the zone editor on that display), and the permission status
/// pinned at the bottom.
private struct Sidebar: View {
    let model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(MainTab.allCases) { tab in
                    SidebarRow(title: tab.title, systemImage: tab.glyph.systemName, isSelected: model.tab == tab,
                               help: "\(tab.title) (⌘\(String(tab.keyEquivalent.character)))") {
                        model.tab = tab
                    }
                }
                if !model.editableDisplays.isEmpty {
                    SidebarHeading(text: "Displays")
                    ForEach(model.editableDisplays, id: \.id) { entry in
                        SidebarRow(title: entry.name, systemImage: entry.display == nil ? "display.trianglebadge.exclamationmark" : "display",
                                   isSelected: model.tab == .zones && model.editedDisplayID == entry.id,
                                   count: model.layout(for: entry.id).zones.count,
                                   help: entry.display.map { "\(entry.name), \($0.sizeDescription)" } ?? "\(entry.name), not connected") {
                            if model.editedDisplayID != entry.id {
                                model.editedDisplayID = entry.id
                                model.selectedZoneID = nil
                            }
                            model.tab = .zones
                        }
                    }
                }
            }
            .padding(.horizontal, Metrics.sidebarInset)
            .padding(.top, Metrics.trafficLightsInset)
            .padding(.bottom, Space.m)
        }
        .scrollIndicators(.automatic)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PermissionCard(model: model)
                .padding(.horizontal, Metrics.sidebarInset)
                .padding(.bottom, Metrics.sidebarInset)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Sidebar")
    }
}

private struct SidebarHeading: View {
    let text: String

    var body: some View {
        Text(text)
            .tw(.sectionHeading)
            .foregroundStyle(Palette.secondary)
            .padding(.leading, Space.s)
            .padding(.top, Space.l)
            .padding(.bottom, Space.xs)
            .accessibilityAddTraits(.isHeader)
    }
}

/// One sidebar row: 28 pt tall, a 14 pt symbol in an 18 pt column, an 8 pt gap, the label and an optional count.
struct SidebarRow: View {
    let title: String
    let systemImage: String
    let isSelected: Bool
    var count: Int? = nil
    var help: String? = nil
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.s) {
                Image(systemName: systemImage)
                    .font(.system(size: Metrics.sidebarIconSize))
                    .foregroundStyle(isSelected ? Palette.accent : Palette.secondary)
                    .frame(width: Metrics.sidebarIconColumn)
                Text(title)
                    .tw(isSelected ? .bodyStrong : .body)
                    .foregroundStyle(Palette.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: Space.xs)
                if let count, count > 0 {
                    Text(verbatim: "\(count)").tw(.measure).foregroundStyle(Palette.secondary)
                }
            }
            .padding(.horizontal, Space.s)
            .frame(height: Metrics.sidebarRowHeight)
            .background {
                let shape = RoundedRectangle(cornerRadius: Radius.row, style: .continuous)
                if isSelected {
                    Color.clear.glass(in: shape, fallback: Palette.hover)
                } else if hovering {
                    shape.fill(Palette.hover.opacity(0.6))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(help ?? title)
        .accessibilityLabel(title)
        .accessibilityValue(count.map { "\($0) zones" } ?? "")
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
    }
}

/// The permission status, always in view at the bottom of the sidebar.
private struct PermissionCard: View {
    let model: AppModel

    var body: some View {
        HStack(spacing: Space.s) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(Brand.name).tw(.bodyStrong).foregroundStyle(Palette.primary)
                if model.accessibility.isTrusted {
                    Label("Working", systemImage: "checkmark.circle.fill")
                        .tw(.caption).foregroundStyle(Palette.secondary)
                        .labelStyle(StatusLabelStyle(color: Palette.good))
                } else {
                    Button("Allow Accessibility…") { model.accessibility.openSettings() }
                        .buttonStyle(.link)
                        .tw(.caption)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(Space.s + 2)
        .glass(in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous), fallback: Palette.card)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(model.accessibility.isTrusted ? "Tilewise is working" : "Tilewise needs Accessibility")
    }
}

/// A label whose icon has a status colour and whose text stays secondary.
private struct StatusLabelStyle: LabelStyle {
    let color: Color

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: Space.xs) {
            configuration.icon.foregroundStyle(color)
            configuration.title
        }
    }
}

// MARK: - Screens

/// One screen in the container: its top bar, any banners, then its content.
struct ScreenPage<Trailing: View, Content: View>: View {
    let model: AppModel
    let title: String
    var subtitle: String? = nil
    var scrolls = true
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            TopBar(title: title, subtitle: subtitle) { trailing }
            Banners(model: model)
            if scrolls {
                ScrollView {
                    VStack(alignment: .leading, spacing: Space.xl) { content }
                        .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, Metrics.barPadding)
                        .padding(.top, Space.xs)
                        .padding(.bottom, Space.xl)
                }
                .scrollIndicators(.automatic)
            } else {
                content
            }
        }
    }
}

/// Problems that need a decision: Accessibility missing, or a damaged or newer settings file.
private struct Banners: View {
    let model: AppModel

    var body: some View {
        VStack(spacing: Space.s) {
            if !model.accessibility.isTrusted && model.tab != .general {
                Banner(text: "Tilewise can’t move windows until it’s allowed in Privacy & Security › Accessibility. Your zones and shortcuts are kept.",
                       actionTitle: "Open Privacy Settings") { model.accessibility.openSettings() }
            }
            if let problem = model.settings.problem {
                Banner(text: problem.message, actionTitle: dismissable(problem) ? "OK" : nil) { model.settings.dismissProblem() }
            }
        }
        .padding(.horizontal, Metrics.barPadding)
        .padding(.bottom, hasBanner ? Space.m : 0)
    }

    private var hasBanner: Bool {
        (!model.accessibility.isTrusted && model.tab != .general) || model.settings.problem != nil
    }

    private func dismissable(_ problem: SettingsStore.Problem) -> Bool {
        if case .newerVersion = problem { return false }
        return true
    }
}

/// A warning with one action, inside a screen.
struct Banner: View {
    let text: String
    var actionTitle: String?
    var action: () -> Void = {}

    var body: some View {
        HStack(spacing: Space.m) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Palette.warning)
                .accessibilityHidden(true)
            Text(text).tw(.body).foregroundStyle(Palette.primary).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Space.m)
            if let actionTitle {
                Button(actionTitle, action: action)
            }
        }
        .padding(.horizontal, Metrics.cardPadding)
        .padding(.vertical, Space.s + 2)
        .background(Palette.warning.opacity(0.12), in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
