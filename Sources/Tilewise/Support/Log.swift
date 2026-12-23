import OSLog

/// Unified logging. Logs never contain window titles, document names, keystrokes or full paths: only what
/// Tilewise did (an action name, a bundle identifier, sizes, timings, error codes).
enum Log {
    static let engine = Logger(subsystem: Brand.bundleID, category: "engine")
    static let drag = Logger(subsystem: Brand.bundleID, category: "drag")
    static let shortcuts = Logger(subsystem: Brand.bundleID, category: "shortcuts")
    static let settings = Logger(subsystem: Brand.bundleID, category: "settings")
    static let app = Logger(subsystem: Brand.bundleID, category: "app")
}
