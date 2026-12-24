import AppKit
import MaclovingKit
import Observation
import SwiftUI
import TilewiseCore

enum MainTab: String, CaseIterable, Identifiable {
    case zones, shortcuts, snapping, apps, general

    var id: String { rawValue }

    var title: String {
        switch self {
        case .zones: "Zones"
        case .shortcuts: "Shortcuts"
        case .snapping: "Snapping"
        case .apps: "Apps"
        case .general: "General"
        }
    }

    var glyph: Glyph {
        switch self {
        case .zones: .zone
        case .shortcuts: .keyboard
        case .snapping: .gap
        case .apps: .app
        case .general: .sliders
        }
    }

    var keyEquivalent: KeyEquivalent {
        KeyEquivalent(Character(String((MainTab.allCases.firstIndex(of: self) ?? 0) + 1)))
    }
}

/// Owns every service and store, and connects them.
@Observable
final class AppModel {
    /// Updates, the About window and Report a Problem. The one Macloving object in the app.
    @ObservationIgnored let macloving: Macloving
    let settings: SettingsStore
    let accessibility: AccessibilityMonitor
    let displays: DisplayService
    let engine: WindowEngine
    let hotKeys = HotKeyService()
    let launchAtLogin = LaunchAtLogin()
    /// macOS's own edge tiling, which fights drag to snap when it is on.
    let systemTiling = SystemTiling()
    @ObservationIgnored let drag: DragSnapController
    @ObservationIgnored let rules: AppRuleObserver

    var tab: MainTab = .zones
    /// The display whose zones the editor shows.
    var editedDisplayID: String?
    /// The zone selected in the editor.
    var selectedZoneID: UUID?
    /// The shortcut being recorded. Tilewise's shortcuts are off in every app while there is one.
    var recordingShortcut: TileTarget? {
        didSet { recordingShortcut != nil ? hotKeys.suspend() : hotKeys.resume() }
    }

    /// System shortcuts, read when the shortcuts list is shown (for conflict messages).
    var reservedShortcuts: [ReservedShortcut] = []
    /// Debug fixture mode: sample data, never the person's settings.
    let isFixture: Bool
    @ObservationIgnored private var started = false

    init(fixture: Bool = false) {
        isFixture = fixture
        macloving = Macloving(appSlug: Brand.slug)
        if fixture {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("TilewiseFixture-\(ProcessInfo.processInfo.processIdentifier)")
            settings = SettingsStore(url: dir.appendingPathComponent("Settings.json"), seed: FixtureData.settings)
            displays = DisplayService(fixture: FixtureData.displays)
            accessibility = AccessibilityMonitor()
        } else {
            settings = SettingsStore()
            displays = DisplayService()
            accessibility = AccessibilityMonitor()
        }
        engine = WindowEngine(settings: settings, displays: displays, accessibility: accessibility)
        drag = DragSnapController(settings: settings, displays: displays, engine: engine)
        rules = AppRuleObserver(settings: settings, engine: engine)
        editedDisplayID = displays.arrangement.displays.first(where: \.isPrimary)?.id ?? displays.arrangement.displays.first?.id
    }

    func start() {
        guard !started else { return }
        started = true
        displays.start()
        accessibility.start()
        systemTiling.start()
        hotKeys.install()
        hotKeys.onTrigger = { [weak self] target in self?.engine.perform(target) }
        hotKeys.apply(settings.settings.shortcuts)
        settings.onChange = { [weak self] old in self?.settingsChanged(from: old) }
        accessibility.onChange = { [weak self] _ in self?.accessibilityChanged() }
        displays.onChange = { [weak self] in self?.displaysChanged() }
        accessibilityChanged()
        reservedShortcuts = HotKeyService.systemReservedShortcuts()
        Log.app.notice("Tilewise started, \(Self.millisecondsSinceProcessStart(), format: .fixed(precision: 0), privacy: .public) ms after launch")
    }

    func stop() {
        settings.flush()
        drag.stop()
        rules.stop()
    }

    private func settingsChanged(from old: TilewiseSettings) {
        let new = settings.settings
        if new.shortcuts != old.shortcuts { hotKeys.apply(new.shortcuts) }
        if new.exceptions != old.exceptions { rules.rulesChanged() }
    }

    /// Runs everything that needs Accessibility only while it is allowed; stops quietly when it is taken away.
    private func accessibilityChanged() {
        if accessibility.isTrusted && !isFixture {
            drag.start()
            rules.start()
        } else {
            drag.stop()
            rules.stop()
        }
    }

    private func displaysChanged() {
        let ids = displays.arrangement.displays.map(\.id)
        if let edited = editedDisplayID, !ids.contains(edited), settings.settings.layout(for: edited) == nil {
            editedDisplayID = ids.first
        }
    }

    // MARK: Shortcut names

    func name(of target: TileTarget) -> String { settings.settings.name(of: target) }

    // MARK: Zones

    /// The layout for a display, created on first edit.
    func layout(for displayID: String) -> DisplayLayout {
        if let layout = settings.settings.layout(for: displayID) { return layout }
        let name = displays.arrangement.display(id: displayID)?.name ?? "Display"
        return DisplayLayout(displayID: displayID, displayName: name)
    }

    /// Displays the editor can show: connected ones, then disconnected ones that still have zones.
    var editableDisplays: [(id: String, name: String, display: DisplayInfo?)] {
        var result = displays.arrangement.displays.map { (id: $0.id, name: $0.name, display: Optional($0)) }
        for layout in settings.settings.layouts where !result.contains(where: { $0.id == layout.displayID }) && !layout.zones.isEmpty {
            result.append((id: layout.displayID, name: layout.displayName, display: nil))
        }
        return result
    }

    /// Time since the process started, from the kernel's record of it (for the cold launch measurement).
    static func millisecondsSinceProcessStart() -> Double {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&mib, 4, &info, &size, nil, 0) == 0 else { return 0 }
        let start = info.kp_proc.p_un.__p_starttime
        let started = Double(start.tv_sec) + Double(start.tv_usec) / 1_000_000
        return (Date().timeIntervalSince1970 - started) * 1000
    }
}
