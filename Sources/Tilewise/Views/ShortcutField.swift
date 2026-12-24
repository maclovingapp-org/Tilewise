import AppKit
import SwiftUI
import TilewiseCore

extension AppModel {
    /// What to tell the person about a saved shortcut: macOS refused it, macOS or most apps use it.
    func notes(for target: TileTarget) -> [String] {
        var notes: [String] = []
        if let error = hotKeys.registrationErrors[target] { notes.append(error) }
        if let combo = settings.settings.shortcuts[target] {
            let issues = ShortcutValidator.issues(for: combo, target: target, in: settings.settings.shortcuts,
                                                  reserved: reservedShortcuts, name: name(of:))
            notes += issues.filter { !$0.isBlocking }.map(\.message)
        }
        return notes
    }
}

/// Records, shows and clears one shortcut. Click (or press Space) to record, type the combination, Esc to
/// cancel, Delete on its own to clear. While recording, Tilewise's own shortcuts are paused so any
/// combination can be typed.
struct ShortcutField: View {
    let model: AppModel
    let target: TileTarget
    var label: String
    var alignment: HorizontalAlignment = .trailing

    @State private var recording = false
    @State private var refusal: String?
    @State private var monitor = KeyMonitor()
    @State private var hovering = false
    @Environment(\.undoManager) private var undoManager

    private var combo: KeyCombo? { model.settings.settings.shortcuts[target] }

    var body: some View {
        VStack(alignment: alignment, spacing: Space.xs) {
            HStack(spacing: Space.xs) {
                Button(action: toggleRecording) { field }
                    .buttonStyle(.plain)
                    .onHover { hovering = $0 }
                    .help(recording ? "Type a shortcut. Esc cancels, Delete clears." : "Click to record a new shortcut")
                    .accessibilityLabel("Shortcut for \(label)")
                    .accessibilityValue(recording ? "Recording. Type a shortcut, or Escape to cancel." : (combo?.spokenDescription ?? "None"))
                    .accessibilityHint("Press to record a new shortcut")
                GlyphButton(glyph: .clear, label: "Clear shortcut for \(label)", help: "Clear the shortcut", tint: Palette.tertiary) { clear() }
                    .opacity(combo == nil ? 0 : 1)
                    .disabled(combo == nil)
            }
            if let refusal {
                Text(refusal).tw(.caption).foregroundStyle(Palette.problem)
                    .multilineTextAlignment(alignment == .leading ? .leading : .trailing)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 300, alignment: alignment == .leading ? .leading : .trailing)
            }
        }
        .onDisappear { stop() }
        // Recording turns every Tilewise shortcut off, so it ends when the person goes elsewhere: to another app,
        // another window or another field.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in stop() }
        .onChange(of: model.recordingShortcut) { _, now in if now != target { stop() } }
    }

    private var field: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
        return HStack(spacing: Space.xs) {
            if recording {
                Text("Type Shortcut").tw(.label).foregroundStyle(Palette.accent)
            } else if let combo {
                KeyCaps(caps: combo.keyCaps)
            } else {
                Text("Record Shortcut").tw(.label).foregroundStyle(Palette.secondary)
            }
        }
        .padding(.horizontal, Space.s)
        .frame(minWidth: 132, minHeight: 28, alignment: .center)
        .background(recording ? Palette.accentWash : (hovering ? Palette.hover : Palette.field), in: shape)
        .overlay(shape.strokeBorder(recording ? Palette.accent : .clear, lineWidth: Line.focus))
        .contentShape(shape)
    }

    private func toggleRecording() {
        recording ? stop() : start()
    }

    private func start() {
        refusal = nil
        recording = true
        model.recordingShortcut = target
        monitor.start { event in handle(event) }
    }

    private func stop() {
        guard recording else { return }
        recording = false
        monitor.stop()
        if model.recordingShortcut == target { model.recordingShortcut = nil }
    }

    /// Returns true when the key press was used.
    private func handle(_ event: NSEvent) -> Bool {
        let mods = HotKeyService.modifiers(from: event.modifierFlags)
        typealias C = KeyNames.Code
        if event.keyCode == C.escape && mods.isEmpty { stop(); return true }
        if (event.keyCode == C.delete || event.keyCode == C.forwardDelete) && mods.isEmpty { clear(); stop(); return true }
        let candidate = KeyCombo(keyCode: event.keyCode, modifiers: mods)
        guard KeyNames.isKnown(candidate.keyCode) else {
            refusal = "Tilewise can’t use that key. Try a letter, a number, an arrow or a function key."
            return true
        }
        let issues = ShortcutValidator.issues(for: candidate, target: target, in: model.settings.settings.shortcuts,
                                              reserved: model.reservedShortcuts, name: model.name(of:))
        if let blocking = issues.first(where: \.isBlocking) {
            refusal = blocking.message
            return true
        }
        refusal = nil
        model.edit("Change Shortcut", undoManager: undoManager) { $0.shortcuts[target] = candidate }
        stop()
        return true
    }

    private func clear() {
        refusal = nil
        model.edit("Clear Shortcut", undoManager: undoManager) { $0.shortcuts[target] = nil }
    }
}

/// A local key-down monitor that can be started and stopped from a view.
final class KeyMonitor {
    private var token: Any?

    func start(_ handler: @escaping @MainActor (NSEvent) -> Bool) {
        stop()
        token = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // Local monitors run on the main thread.
            nonisolated(unsafe) let event = event
            let used = MainActor.assumeIsolated { handler(event) }
            return used ? nil : event
        }
    }

    func stop() {
        if let token { NSEvent.removeMonitor(token) }
        token = nil
    }
}
