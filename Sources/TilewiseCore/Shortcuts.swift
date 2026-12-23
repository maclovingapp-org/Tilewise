import Foundation

/// Modifier keys of a shortcut, in the order macOS shows them: ⌃ ⌥ ⇧ ⌘.
public struct KeyModifiers: OptionSet, Codable, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let control = KeyModifiers(rawValue: 1 << 0)
    public static let option = KeyModifiers(rawValue: 1 << 1)
    public static let shift = KeyModifiers(rawValue: 1 << 2)
    public static let command = KeyModifiers(rawValue: 1 << 3)

    public var symbols: String {
        var s = ""
        if contains(.control) { s += "⌃" }
        if contains(.option) { s += "⌥" }
        if contains(.shift) { s += "⇧" }
        if contains(.command) { s += "⌘" }
        return s
    }

    /// Spoken names for VoiceOver: "Control Option".
    public var spokenNames: [String] {
        var s: [String] = []
        if contains(.control) { s.append("Control") }
        if contains(.option) { s.append("Option") }
        if contains(.shift) { s.append("Shift") }
        if contains(.command) { s.append("Command") }
        return s
    }
}

/// One key combination, as a Carbon virtual key code plus modifiers.
public struct KeyCombo: Codable, Hashable, Sendable, CustomStringConvertible {
    public var keyCode: UInt16
    public var modifiers: KeyModifiers

    public init(keyCode: UInt16, modifiers: KeyModifiers) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    /// "⌃⌥←".
    public var description: String { modifiers.symbols + KeyNames.symbol(for: keyCode) }

    /// Separate key caps, for drawing: ["⌃", "⌥", "←"].
    public var keyCaps: [String] {
        modifiers.symbols.map(String.init) + [KeyNames.symbol(for: keyCode)]
    }

    /// "Control Option Left Arrow".
    public var spokenDescription: String {
        (modifiers.spokenNames + [KeyNames.spokenName(for: keyCode)]).joined(separator: " ")
    }

    public var isFunctionKey: Bool { KeyNames.functionKeys.contains(keyCode) }
}

/// Names for Carbon virtual key codes (the `kVK_…` constants in HIToolbox/Events.h, which is not available to
/// a Foundation-only module, so the values are repeated here).
public enum KeyNames {
    public enum Code {
        public static let a: UInt16 = 0x00, s: UInt16 = 0x01, d: UInt16 = 0x02, f: UInt16 = 0x03, h: UInt16 = 0x04
        public static let g: UInt16 = 0x05, z: UInt16 = 0x06, x: UInt16 = 0x07, c: UInt16 = 0x08, v: UInt16 = 0x09
        public static let b: UInt16 = 0x0B, q: UInt16 = 0x0C, w: UInt16 = 0x0D, e: UInt16 = 0x0E, r: UInt16 = 0x0F
        public static let y: UInt16 = 0x10, t: UInt16 = 0x11, one: UInt16 = 0x12, two: UInt16 = 0x13
        public static let three: UInt16 = 0x14, four: UInt16 = 0x15, six: UInt16 = 0x16, five: UInt16 = 0x17
        public static let equal: UInt16 = 0x18, nine: UInt16 = 0x19, seven: UInt16 = 0x1A, minus: UInt16 = 0x1B
        public static let eight: UInt16 = 0x1C, zero: UInt16 = 0x1D, rightBracket: UInt16 = 0x1E, o: UInt16 = 0x1F
        public static let u: UInt16 = 0x20, leftBracket: UInt16 = 0x21, i: UInt16 = 0x22, p: UInt16 = 0x23
        public static let returnKey: UInt16 = 0x24, l: UInt16 = 0x25, j: UInt16 = 0x26, quote: UInt16 = 0x27
        public static let k: UInt16 = 0x28, semicolon: UInt16 = 0x29, backslash: UInt16 = 0x2A, comma: UInt16 = 0x2B
        public static let slash: UInt16 = 0x2C, n: UInt16 = 0x2D, m: UInt16 = 0x2E, period: UInt16 = 0x2F
        public static let tab: UInt16 = 0x30, space: UInt16 = 0x31, grave: UInt16 = 0x32, delete: UInt16 = 0x33
        public static let escape: UInt16 = 0x35, forwardDelete: UInt16 = 0x75
        public static let home: UInt16 = 0x73, end: UInt16 = 0x77, pageUp: UInt16 = 0x74, pageDown: UInt16 = 0x79
        public static let leftArrow: UInt16 = 0x7B, rightArrow: UInt16 = 0x7C, downArrow: UInt16 = 0x7D, upArrow: UInt16 = 0x7E
        public static let keypadEnter: UInt16 = 0x4C
    }

    static let table: [UInt16: (symbol: String, spoken: String)] = {
        var t: [UInt16: (String, String)] = [:]
        let letters: [(UInt16, String)] = [
            (0x00, "A"), (0x0B, "B"), (0x08, "C"), (0x02, "D"), (0x0E, "E"), (0x03, "F"), (0x05, "G"), (0x04, "H"),
            (0x22, "I"), (0x26, "J"), (0x28, "K"), (0x25, "L"), (0x2E, "M"), (0x2D, "N"), (0x1F, "O"), (0x23, "P"),
            (0x0C, "Q"), (0x0F, "R"), (0x01, "S"), (0x11, "T"), (0x20, "U"), (0x09, "V"), (0x0D, "W"), (0x07, "X"),
            (0x10, "Y"), (0x06, "Z"),
            (0x1D, "0"), (0x12, "1"), (0x13, "2"), (0x14, "3"), (0x15, "4"), (0x17, "5"), (0x16, "6"), (0x1A, "7"),
            (0x1C, "8"), (0x19, "9"),
        ]
        for (code, name) in letters { t[code] = (name, name) }
        let others: [(UInt16, String, String)] = [
            (0x18, "=", "Equals"), (0x1B, "-", "Minus"), (0x1E, "]", "Right Bracket"), (0x21, "[", "Left Bracket"),
            (0x27, "'", "Quote"), (0x29, ";", "Semicolon"), (0x2A, "\\", "Backslash"), (0x2B, ",", "Comma"),
            (0x2C, "/", "Slash"), (0x2F, ".", "Period"), (0x32, "`", "Grave Accent"),
            (0x24, "↩", "Return"), (0x4C, "⌤", "Enter"), (0x30, "⇥", "Tab"), (0x31, "Space", "Space"),
            (0x33, "⌫", "Delete"), (0x75, "⌦", "Forward Delete"), (0x35, "⎋", "Escape"),
            (0x73, "↖", "Home"), (0x77, "↘", "End"), (0x74, "⇞", "Page Up"), (0x79, "⇟", "Page Down"),
            (0x7B, "←", "Left Arrow"), (0x7C, "→", "Right Arrow"), (0x7D, "↓", "Down Arrow"), (0x7E, "↑", "Up Arrow"),
        ]
        for (code, symbol, spoken) in others { t[code] = (symbol, spoken) }
        let fkeys: [(UInt16, Int)] = [
            (0x7A, 1), (0x78, 2), (0x63, 3), (0x76, 4), (0x60, 5), (0x61, 6), (0x62, 7), (0x64, 8), (0x65, 9),
            (0x6D, 10), (0x67, 11), (0x6F, 12), (0x69, 13), (0x6B, 14), (0x71, 15), (0x6A, 16), (0x40, 17),
            (0x4F, 18), (0x50, 19), (0x5A, 20),
        ]
        for (code, n) in fkeys { t[code] = ("F\(n)", "F\(n)") }
        let keypad: [(UInt16, String)] = [
            (0x52, "0"), (0x53, "1"), (0x54, "2"), (0x55, "3"), (0x56, "4"), (0x57, "5"), (0x58, "6"), (0x59, "7"),
            (0x5B, "8"), (0x5C, "9"), (0x41, "."), (0x43, "*"), (0x45, "+"), (0x4B, "/"), (0x4E, "-"), (0x51, "="),
        ]
        for (code, name) in keypad { t[code] = ("Keypad " + name, "Keypad " + name) }
        return t
    }()

    public static let functionKeys: Set<UInt16> = [0x7A, 0x78, 0x63, 0x76, 0x60, 0x61, 0x62, 0x64, 0x65, 0x6D, 0x67,
                                                   0x6F, 0x69, 0x6B, 0x71, 0x6A, 0x40, 0x4F, 0x50, 0x5A]

    public static func symbol(for code: UInt16) -> String { table[code]?.symbol ?? "Key \(code)" }
    public static func spokenName(for code: UInt16) -> String { table[code]?.spoken ?? "Key \(code)" }
    public static func isKnown(_ code: UInt16) -> Bool { table[code] != nil }
}

/// Every shortcut the person has set: one key combination per target, any target may have none.
public struct ShortcutBook: Equatable, Sendable {
    public private(set) var bindings: [TileTarget: KeyCombo]

    public init(_ bindings: [TileTarget: KeyCombo] = [:]) { self.bindings = bindings }

    public subscript(target: TileTarget) -> KeyCombo? {
        get { bindings[target] }
        set { bindings[target] = newValue }
    }

    /// The target a key combination triggers, if any.
    public func target(for combo: KeyCombo) -> TileTarget? {
        bindings.first { $0.value == combo }?.key
    }

    public mutating func removeZones(notIn ids: Set<UUID>) {
        bindings = bindings.filter {
            if case let .zone(id) = $0.key { return ids.contains(id) }
            return true
        }
    }

    /// Tilewise's default set, all on Control-Option so they stay out of apps' own shortcuts:
    /// arrows for halves, 1 to 4 for quarters, 5 to 7 for thirds, 8 and 9 for two thirds,
    /// Return to maximise (with Shift: almost), C to centre, Delete to restore, and with Command
    /// added the left and right arrows move to the previous and next display.
    public static let defaults: ShortcutBook = {
        let co: KeyModifiers = [.control, .option]
        typealias C = KeyNames.Code
        let map: [TileAction: KeyCombo] = [
            .leftHalf: KeyCombo(keyCode: C.leftArrow, modifiers: co),
            .rightHalf: KeyCombo(keyCode: C.rightArrow, modifiers: co),
            .topHalf: KeyCombo(keyCode: C.upArrow, modifiers: co),
            .bottomHalf: KeyCombo(keyCode: C.downArrow, modifiers: co),
            .topLeftQuarter: KeyCombo(keyCode: C.one, modifiers: co),
            .topRightQuarter: KeyCombo(keyCode: C.two, modifiers: co),
            .bottomLeftQuarter: KeyCombo(keyCode: C.three, modifiers: co),
            .bottomRightQuarter: KeyCombo(keyCode: C.four, modifiers: co),
            .firstThird: KeyCombo(keyCode: C.five, modifiers: co),
            .centerThird: KeyCombo(keyCode: C.six, modifiers: co),
            .lastThird: KeyCombo(keyCode: C.seven, modifiers: co),
            .firstTwoThirds: KeyCombo(keyCode: C.eight, modifiers: co),
            .lastTwoThirds: KeyCombo(keyCode: C.nine, modifiers: co),
            .maximize: KeyCombo(keyCode: C.returnKey, modifiers: co),
            .almostMaximize: KeyCombo(keyCode: C.returnKey, modifiers: co.union(.shift)),
            .center: KeyCombo(keyCode: C.c, modifiers: co),
            .restore: KeyCombo(keyCode: C.delete, modifiers: co),
            .nextDisplay: KeyCombo(keyCode: C.rightArrow, modifiers: co.union(.command)),
            .previousDisplay: KeyCombo(keyCode: C.leftArrow, modifiers: co.union(.command)),
        ]
        return ShortcutBook(Dictionary(uniqueKeysWithValues: map.map { (TileTarget.action($0.key), $0.value) }))
    }()
}

extension ShortcutBook: Codable {
    private struct Entry: Codable {
        var target: TileTarget
        var key: KeyCombo
    }

    public init(from decoder: any Decoder) throws {
        let entries = try decoder.singleValueContainer().decode([Entry].self)
        var map: [TileTarget: KeyCombo] = [:]
        for entry in entries { map[entry.target] = entry.key }
        bindings = map
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(bindings.map { Entry(target: $0.key, key: $0.value) }.sorted { $0.target.id < $1.target.id })
    }
}

/// A shortcut macOS or another part of the system already uses.
public struct ReservedShortcut: Equatable, Sendable {
    public var combo: KeyCombo
    /// Who uses it, as a phrase: "Mission Control", "a system shortcut in Keyboard settings".
    public var owner: String

    public init(combo: KeyCombo, owner: String) {
        self.combo = combo
        self.owner = owner
    }
}

/// Why a shortcut can't be used, or might surprise. Every case explains itself in plain words.
public enum ShortcutIssue: Equatable, Sendable {
    /// Needs Control, Option or Command (Shift alone would take a key away from typing).
    case needsModifier
    /// Another Tilewise shortcut already has it.
    case usedByTilewise(TileTarget, name: String)
    /// macOS uses it.
    case reserved(owner: String)
    /// Almost every app uses it (⌘Q, ⌘W, ⌘C…).
    case commonAppShortcut(name: String)
    /// macOS refused to register it, usually because another app has it.
    case registrationFailed(String)

    /// Whether the shortcut is still saved and registered despite the issue.
    public var isBlocking: Bool {
        switch self {
        case .needsModifier, .usedByTilewise: true
        case .reserved, .commonAppShortcut, .registrationFailed: false
        }
    }

    public var message: String {
        switch self {
        case .needsModifier:
            "Add Control, Option or Command, so the key still types normally."
        case let .usedByTilewise(_, name):
            "\(name) already uses this shortcut. Clear it there first, or pick another."
        case let .reserved(owner):
            "macOS uses this for \(owner), so it may never reach Tilewise."
        case let .commonAppShortcut(name):
            "Most apps use this for \(name). Tilewise would take it from them."
        case let .registrationFailed(reason):
            reason
        }
    }
}

public enum ShortcutValidator {
    /// Shortcuts nearly every Mac app relies on.
    public static let commonAppShortcuts: [KeyCombo: String] = {
        typealias C = KeyNames.Code
        let cmd: KeyModifiers = [.command]
        return [
            KeyCombo(keyCode: C.q, modifiers: cmd): "Quit",
            KeyCombo(keyCode: C.w, modifiers: cmd): "Close",
            KeyCombo(keyCode: C.c, modifiers: cmd): "Copy",
            KeyCombo(keyCode: C.v, modifiers: cmd): "Paste",
            KeyCombo(keyCode: C.x, modifiers: cmd): "Cut",
            KeyCombo(keyCode: C.z, modifiers: cmd): "Undo",
            KeyCombo(keyCode: C.z, modifiers: [.command, .shift]): "Redo",
            KeyCombo(keyCode: C.a, modifiers: cmd): "Select All",
            KeyCombo(keyCode: C.s, modifiers: cmd): "Save",
            KeyCombo(keyCode: C.n, modifiers: cmd): "New",
            KeyCombo(keyCode: C.o, modifiers: cmd): "Open",
            KeyCombo(keyCode: C.p, modifiers: cmd): "Print",
            KeyCombo(keyCode: C.f, modifiers: cmd): "Find",
            KeyCombo(keyCode: C.t, modifiers: cmd): "New Tab",
            KeyCombo(keyCode: C.m, modifiers: cmd): "Minimise",
            KeyCombo(keyCode: C.h, modifiers: cmd): "Hide",
            KeyCombo(keyCode: C.comma, modifiers: cmd): "Settings",
            KeyCombo(keyCode: C.tab, modifiers: cmd): "switching apps",
            KeyCombo(keyCode: C.space, modifiers: cmd): "Spotlight",
            KeyCombo(keyCode: C.grave, modifiers: cmd): "switching windows",
            KeyCombo(keyCode: C.f, modifiers: [.command, .control]): "Full Screen",
        ]
    }()

    /// Everything wrong with giving `combo` to `target`, most serious first. Empty means it is fine.
    public static func issues(for combo: KeyCombo, target: TileTarget, in book: ShortcutBook,
                              reserved: [ReservedShortcut] = [], name: (TileTarget) -> String) -> [ShortcutIssue] {
        var issues: [ShortcutIssue] = []
        let hasRealModifier = !combo.modifiers.intersection([.control, .option, .command]).isEmpty
        if !hasRealModifier && !combo.isFunctionKey { issues.append(.needsModifier) }
        if let other = book.target(for: combo), other != target {
            issues.append(.usedByTilewise(other, name: name(other)))
        }
        if let hit = reserved.first(where: { $0.combo == combo }) {
            issues.append(.reserved(owner: hit.owner))
        }
        if let common = commonAppShortcuts[combo] {
            issues.append(.commonAppShortcut(name: common))
        }
        return issues
    }

    /// Every shortcut in the book that shares its combination with another, for a whole-book check.
    public static func duplicates(in book: ShortcutBook) -> [KeyCombo: [TileTarget]] {
        var seen: [KeyCombo: [TileTarget]] = [:]
        for (target, combo) in book.bindings { seen[combo, default: []].append(target) }
        return seen.filter { $0.value.count > 1 }
    }
}
