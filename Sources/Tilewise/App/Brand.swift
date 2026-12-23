import Foundation

/// Tilewise's name and identity, in one place. The name is the owner's choice from a shortlist (web-searched
/// for clashes, no trademark search yet), so the name, slug and bundle ID live only here and in project.yml,
/// Info.plist and macloving.json.
enum Brand {
    static let name = "Tilewise"
    static let slug = "tilewise"
    static let bundleID = "com.macloving.tilewise"

    static var applicationSupport: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent(bundleID, isDirectory: true)
    }
}
