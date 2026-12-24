import Foundation

/// A modifier key the person can hold while dragging.
public enum DragModifier: String, Codable, CaseIterable, Sendable {
    case none, shift, control, option, command

    public var title: String {
        switch self {
        case .none: "None"
        case .shift: "Shift"
        case .control: "Control"
        case .option: "Option"
        case .command: "Command"
        }
    }

    public var symbol: String {
        switch self {
        case .none: ""
        case .shift: "⇧"
        case .control: "⌃"
        case .option: "⌥"
        case .command: "⌘"
        }
    }

    public var modifiers: KeyModifiers {
        switch self {
        case .none: []
        case .shift: .shift
        case .control: .control
        case .option: .option
        case .command: .command
        }
    }

    /// Whether `held` satisfies this requirement. `.none` is always satisfied.
    public func isSatisfied(by held: KeyModifiers) -> Bool {
        self == .none || held.contains(modifiers)
    }
}

public struct DragSettings: Codable, Equatable, Sendable {
    /// Snap windows dragged to a screen edge or corner.
    public var snapToEdges: Bool = true
    /// A key that must be held for edge snapping, so it never fires by accident. `.none` means always.
    public var requiredModifier: DragModifier = .none
    /// Holding this key while dragging shows the display's zones as drop targets.
    public var zoneModifier: DragModifier = .shift
    /// Dragging a window Tilewise placed gives it back its earlier size.
    public var restoreSizeOnDragAway: Bool = true

    public init() {}

    private enum CodingKeys: String, CodingKey { case snapToEdges, requiredModifier, zoneModifier, restoreSizeOnDragAway }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        snapToEdges = try c.decodeIfPresent(Bool.self, forKey: .snapToEdges) ?? true
        requiredModifier = try c.decodeIfPresent(DragModifier.self, forKey: .requiredModifier) ?? .none
        zoneModifier = try c.decodeIfPresent(DragModifier.self, forKey: .zoneModifier) ?? .shift
        restoreSizeOnDragAway = try c.decodeIfPresent(Bool.self, forKey: .restoreSizeOnDragAway) ?? true
    }
}

/// What Tilewise does with one app's windows.
public struct AppException: Codable, Equatable, Sendable, Identifiable {
    public enum Rule: Codable, Equatable, Sendable {
        /// Shortcuts and drags leave this app's windows alone.
        case ignore
        /// Every new window of this app opens in a zone.
        case openInZone(displayID: String, zoneID: UUID)
    }

    public var id: UUID
    public var bundleID: String
    public var name: String
    public var rule: Rule

    public init(id: UUID = UUID(), bundleID: String, name: String, rule: Rule) {
        self.id = id
        self.bundleID = bundleID
        self.name = name
        self.rule = rule
    }
}

/// Everything the person sets up in Tilewise.
public struct TilewiseSettings: Codable, Equatable, Sendable {
    public var gaps: Gaps = Gaps(inner: 8, outer: 8)
    public var cycleSizes: Bool = true
    public var drag = DragSettings()
    public var shortcuts: ShortcutBook = .defaults
    public var layouts: [DisplayLayout] = []
    public var exceptions: [AppException] = []

    public init() {}

    private enum CodingKeys: String, CodingKey { case gaps, cycleSizes, drag, shortcuts, layouts, exceptions }

    /// Missing keys take their defaults, so a file from an earlier 1.x build still opens.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = TilewiseSettings()
        gaps = try c.decodeIfPresent(Gaps.self, forKey: .gaps)?.clamped() ?? defaults.gaps
        cycleSizes = try c.decodeIfPresent(Bool.self, forKey: .cycleSizes) ?? defaults.cycleSizes
        drag = try c.decodeIfPresent(DragSettings.self, forKey: .drag) ?? defaults.drag
        shortcuts = try c.decodeIfPresent(ShortcutBook.self, forKey: .shortcuts) ?? defaults.shortcuts
        layouts = try c.decodeIfPresent([DisplayLayout].self, forKey: .layouts) ?? []
        exceptions = try c.decodeIfPresent([AppException].self, forKey: .exceptions) ?? []
    }

    public func layout(for displayID: String) -> DisplayLayout? { layouts.first { $0.displayID == displayID } }

    /// The zone with this id on any display, and the display it belongs to.
    public func zone(id: UUID) -> (layout: DisplayLayout, zone: Zone)? {
        for layout in layouts { if let zone = layout.zone(id: id) { return (layout, zone) } }
        return nil
    }

    public func exception(for bundleID: String?) -> AppException? {
        guard let bundleID else { return nil }
        return exceptions.first { $0.bundleID == bundleID }
    }

    /// Display name for a shortcut target, for lists and conflict messages.
    public func name(of target: TileTarget) -> String {
        switch target {
        case let .action(action): action.title
        case let .zone(id): zone(id: id).map { "Zone “\($0.zone.name)”" } ?? "A deleted zone"
        }
    }

    /// Removes shortcuts and app rules that point at zones that no longer exist.
    public mutating func pruneDanglingZoneReferences() {
        let ids = Set(layouts.flatMap { $0.zones.map(\.id) })
        shortcuts.removeZones(notIn: ids)
        exceptions.removeAll {
            if case let .openInZone(_, zoneID) = $0.rule { return !ids.contains(zoneID) }
            return false
        }
    }
}

/// The settings file: versioned JSON, written atomically. A damaged file is set aside and reported, never
/// silently replaced; a file from a newer Tilewise is refused and left untouched.
public struct SettingsFile: Sendable {
    public static let format = "com.macloving.tilewise.settings"
    public static let currentVersion = 1

    public enum LoadResult: Equatable, Sendable {
        case loaded(TilewiseSettings)
        /// No file yet (first launch).
        case missing
        /// The file could not be read. It was moved to `setAsideAt` (when moving worked).
        case damaged(reason: String, setAsideAt: URL?)
        /// Written by a newer Tilewise. Not modified.
        case newerVersion(Int)
    }

    public enum SaveError: Error, Equatable {
        /// Refused because the file on disk is from a newer version.
        case newerVersionOnDisk(Int)
    }

    private struct Envelope: Codable {
        var format: String
        var version: Int
        var settings: TilewiseSettings
    }

    private struct Header: Decodable {
        var format: String?
        var version: Int?
    }

    public let url: URL
    public init(url: URL) { self.url = url }

    public func load(now: Date = Date()) -> LoadResult {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return .missing }
        let data: Data
        do { data = try Data(contentsOf: url) } catch {
            return .damaged(reason: "Tilewise couldn’t read its settings file, so it started with default settings.", setAsideAt: setAside(now: now))
        }
        if let header = try? JSONDecoder().decode(Header.self, from: data),
           header.format == Self.format, let version = header.version, version > Self.currentVersion {
            return .newerVersion(version)
        }
        do {
            let envelope = try JSONDecoder().decode(Envelope.self, from: data)
            guard envelope.format == Self.format else { throw CocoaError(.fileReadCorruptFile) }
            return .loaded(envelope.settings)
        } catch {
            let aside = setAside(now: now)
            return .damaged(reason: "Tilewise’s settings file was damaged, so it started with default settings.", setAsideAt: aside)
        }
    }

    /// Writes atomically (a temporary file renamed over the old one), so a force quit leaves either the old or
    /// the new file, never half of one.
    public func save(_ settings: TilewiseSettings) throws {
        if case let .newerVersion(v) = peekVersion() { throw SaveError.newerVersionOnDisk(v) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(Envelope(format: Self.format, version: Self.currentVersion, settings: settings))
        try data.write(to: url, options: .atomic)
    }

    private func peekVersion() -> LoadResult? {
        guard let data = try? Data(contentsOf: url),
              let header = try? JSONDecoder().decode(Header.self, from: data),
              header.format == Self.format, let version = header.version, version > Self.currentVersion else { return nil }
        return .newerVersion(version)
    }

    private func setAside(now: Date) -> URL? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let name = url.deletingPathExtension().lastPathComponent + "-damaged-" + formatter.string(from: now) + ".json"
        let destination = url.deletingLastPathComponent().appendingPathComponent(name)
        do {
            try FileManager.default.moveItem(at: url, to: destination)
            return destination
        } catch {
            return nil
        }
    }
}
