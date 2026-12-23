import AppKit
import TilewiseCore

extension AppModel {
    /// Changes the settings as one undoable step ("Undo Move Zone"). Undo puts the whole previous settings
    /// back, so every kind of edit (zones, shortcuts, gaps, app rules) undoes the same way.
    func edit(_ actionName: String, undoManager: UndoManager? = nil, _ change: (inout TilewiseSettings) -> Void) {
        let before = settings.settings
        var after = before
        change(&after)
        after.pruneDanglingZoneReferences()
        guard after != before else { return }
        settings.settings = after
        let manager = undoManager ?? NSApp.keyWindow?.undoManager
        manager?.registerUndo(withTarget: self) { model in
            model.restore(before, actionName: actionName, undoManager: manager)
        }
        manager?.setActionName(actionName)
    }

    private func restore(_ previous: TilewiseSettings, actionName: String, undoManager: UndoManager?) {
        let current = settings.settings
        settings.settings = previous
        if let id = selectedZoneID, previous.zone(id: id) == nil { selectedZoneID = nil }
        undoManager?.registerUndo(withTarget: self) { model in
            model.restore(current, actionName: actionName, undoManager: undoManager)
        }
        undoManager?.setActionName(actionName)
    }

    /// Replaces one display's layout as an undoable step.
    func editLayout(_ actionName: String, displayID: String, undoManager: UndoManager? = nil, _ change: (inout DisplayLayout) -> Void) {
        var layout = layout(for: displayID)
        change(&layout)
        edit(actionName, undoManager: undoManager) { s in
            if let index = s.layouts.firstIndex(where: { $0.displayID == displayID }) {
                s.layouts[index] = layout
            } else {
                s.layouts.append(layout)
            }
        }
    }
}
