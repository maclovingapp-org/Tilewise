import Foundation
import Observation
import TilewiseCore

/// Owns the settings and writes them to disk shortly after each change, off the main thread, atomically.
@Observable
final class SettingsStore {
    enum Problem: Equatable {
        /// The file was damaged and set aside; Tilewise started with defaults.
        case damaged(reason: String, setAsideAt: URL?)
        /// The file is from a newer Tilewise. Changes are kept in memory only, the file is left alone.
        case newerVersion(Int)
        /// Saving failed (disk full, permissions). The message is shown in the window.
        case saveFailed(String)

        var message: String {
            switch self {
            case let .damaged(reason, aside):
                reason + (aside == nil ? " Changes you make now aren’t saved, so the file stays as it is." : " The damaged file was kept next to it.")
            case let .newerVersion(v):
                "These settings were saved by a newer Tilewise (format \(v)). Changes you make now aren’t saved, so the newer settings stay intact."
            case let .saveFailed(message):
                "Tilewise couldn’t save your settings: \(message)"
            }
        }
    }

    var settings: TilewiseSettings {
        didSet {
            guard settings != oldValue else { return }
            onChange?(oldValue)
            scheduleSave()
        }
    }

    private(set) var problem: Problem?
    @ObservationIgnored var onChange: ((TilewiseSettings) -> Void)?
    @ObservationIgnored private let file: SettingsFile
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var readOnly = false

    init(url: URL = Brand.applicationSupport.appendingPathComponent("Settings.json"), seed: TilewiseSettings? = nil) {
        file = SettingsFile(url: url)
        switch file.load() {
        case let .loaded(s):
            settings = s
        case .missing:
            settings = seed ?? TilewiseSettings()
        case let .damaged(reason, aside):
            settings = TilewiseSettings()
            problem = .damaged(reason: reason, setAsideAt: aside)
            // The file couldn't be moved out of the way, so saving would write over it.
            readOnly = aside == nil
            Log.settings.error("Settings file damaged; set aside: \(aside != nil, privacy: .public)")
        case let .newerVersion(v):
            settings = TilewiseSettings()
            problem = .newerVersion(v)
            readOnly = true
            Log.settings.error("Settings file is format \(v, privacy: .public); not modifying it")
        }
    }

    func dismissProblem() {
        if case .newerVersion = problem { return }
        problem = nil
    }

    private func scheduleSave() {
        guard !readOnly else { return }
        saveTask?.cancel()
        let snapshot = settings
        let file = self.file
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            let error: String? = await Task.detached(priority: .utility) {
                do { try file.save(snapshot); return nil } catch { return error.localizedDescription }
            }.value
            guard let self else { return }
            if let error {
                self.problem = .saveFailed(error)
                Log.settings.error("Save failed")
            } else if case .saveFailed = self.problem {
                self.problem = nil
            }
        }
    }

    /// Writes now (at quit), so the last change is never lost.
    func flush() {
        guard !readOnly else { return }
        saveTask?.cancel()
        do { try file.save(settings) } catch { Log.settings.error("Final save failed") }
    }
}
