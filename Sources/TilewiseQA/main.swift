import AppKit
import ApplicationServices
import TilewiseCore

// Tilewise acceptance journeys against the real, running app. It posts genuine key and mouse events (through
// the window server, as a person would) and reads back where windows end up through Accessibility.
//
// It drives the mouse, keyboard and windows: run it only through script/qa.sh, which takes the shared screen
// lock. It opens its own windows (TilewiseFixture, a new Finder, Safari and Terminal window, and a separate
// VS Code instance with an empty profile when VS Code is installed), never moves a window it did not open,
// and closes them afterwards. The person's Tilewise settings file is backed up first and put back after.
//
// Usage: TilewiseQA --app <Tilewise.app> --fixture <TilewiseFixture binary> [--report <file.md>]

// MARK: - Results

struct Result { let journey: String; let name: String; let passed: Bool; let detail: String }
var results: [Result] = []
var journey = ""
/// Set when a key press was not sent because another app held keyboard focus (other build sessions launch
/// their apps on this Mac). A failed check after that is reported as skipped, not as Tilewise's failure.
var focusLost = false

func check(_ name: String, _ passed: Bool, _ detail: @autoclosure () -> String = "") {
    let d = detail()
    defer { focusLost = false }
    if !passed && focusLost {
        skip(name, "another app took keyboard focus during the check; nothing was sent")
        return
    }
    results.append(Result(journey: journey, name: name, passed: passed, detail: d))
    print("  \(passed ? "PASS" : "FAIL")  \(name)\(d.isEmpty ? "" : "  (\(d))")")
}

/// Whether a window was placed where expected, allowing for apps that keep a minimum size or resize in steps:
/// on each axis one edge must be within `edge` points, the size within `size` points, and the window inside
/// the usable area (a little slack for apps that grow past it).
func placed(_ got: CGRect?, _ expected: CGRect, edge: CGFloat = 2, size: CGFloat = 14, visible: CGRect) -> Bool {
    guard let g = got else { return false }
    // An app that won't get as small as the slot is kept against an edge, or centred on a middle slot.
    let xOK = abs(g.minX - expected.minX) <= edge || abs(g.maxX - expected.maxX) <= edge
        || (g.width > expected.width && abs(g.midX - expected.midX) <= edge)
    let yOK = abs(g.minY - expected.minY) <= edge || abs(g.maxY - expected.maxY) <= edge
        || (g.height > expected.height && abs(g.midY - expected.midY) <= edge)
    let sizeOK = abs(g.width - expected.width) <= size && abs(g.height - expected.height) <= size
    return xOK && yOK && sizeOK && visible.insetBy(dx: -12, dy: -12).contains(g)
}

func skip(_ name: String, _ why: String) {
    results.append(Result(journey: journey, name: name, passed: true, detail: "SKIPPED: " + why))
    print("  SKIP  \(name)  (\(why))")
}

/// Waits while handling AppKit events, so NSScreen follows Dock and display changes.
func wait(_ seconds: Double) {
    let end = Date().addingTimeInterval(seconds)
    while Date() < end {
        while let e = NSApp?.nextEvent(matching: .any, until: Date(), inMode: .default, dequeue: true) { NSApp.sendEvent(e) }
        RunLoop.main.run(until: min(end, Date().addingTimeInterval(0.01)))
    }
}

func arg(_ name: String) -> String? {
    guard let i = CommandLine.arguments.firstIndex(of: name), i + 1 < CommandLine.arguments.count else { return nil }
    return CommandLine.arguments[i + 1]
}

// MARK: - Screen and windows

func displays() -> DisplayArrangement {
    let screens = NSScreen.screens
    let h = screens[0].frame.height
    return DisplayArrangement(screens.map { s in
        let number = (s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
        let uuid = CGDisplayCreateUUIDFromDisplayID(number).map { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String } ?? "\(number)"
        return DisplayInfo(id: uuid, name: s.localizedName, frame: ScreenSpace.axRect(fromAppKit: s.frame, primaryHeight: h),
                           visibleFrame: ScreenSpace.axRect(fromAppKit: s.visibleFrame, primaryHeight: h),
                           scale: s.backingScaleFactor, isPrimary: s == screens[0])
    })
}

func copyAttr(_ e: AXUIElement, _ a: String) -> CFTypeRef? {
    var v: CFTypeRef?
    return AXUIElementCopyAttributeValue(e, a as CFString, &v) == .success ? v : nil
}

func frame(of w: AXUIElement) -> CGRect? {
    guard let p = copyAttr(w, kAXPositionAttribute), let s = copyAttr(w, kAXSizeAttribute) else { return nil }
    var point = CGPoint.zero, size = CGSize.zero
    AXValueGetValue(p as! AXValue, .cgPoint, &point)
    AXValueGetValue(s as! AXValue, .cgSize, &size)
    return CGRect(origin: point, size: size)
}

func setFrame(_ w: AXUIElement, _ r: CGRect) {
    var p = r.origin, s = r.size
    AXUIElementSetAttributeValue(w, kAXSizeAttribute as CFString, AXValueCreate(.cgSize, &s)!)
    AXUIElementSetAttributeValue(w, kAXPositionAttribute as CFString, AXValueCreate(.cgPoint, &p)!)
    AXUIElementSetAttributeValue(w, kAXSizeAttribute as CFString, AXValueCreate(.cgSize, &s)!)
}

func focusedWindow(pid: pid_t) -> AXUIElement? {
    let app = AXUIElementCreateApplication(pid)
    guard let w = copyAttr(app, kAXFocusedWindowAttribute), CFGetTypeID(w) == AXUIElementGetTypeID() else { return nil }
    return (w as! AXUIElement)
}

func windows(pid: pid_t) -> [AXUIElement] {
    (copyAttr(AXUIElementCreateApplication(pid), kAXWindowsAttribute) as? [AXUIElement]) ?? []
}

func title(_ w: AXUIElement) -> String { (copyAttr(w, kAXTitleAttribute) as? String) ?? "" }

func close(_ w: AXUIElement) {
    if let b = copyAttr(w, kAXCloseButtonAttribute) { AXUIElementPerformAction(b as! AXUIElement, kAXPressAction as CFString) }
}

var subject: (app: NSRunningApplication, window: AXUIElement)?

func focusedPID() -> pid_t? {
    var v: CFTypeRef?
    guard AXUIElementCopyAttributeValue(AXUIElementCreateSystemWide(), kAXFocusedApplicationAttribute as CFString, &v) == .success,
          let v else {
        // Some apps (Electron) don't answer the system-wide query; fall back to the frontmost app.
        return NSWorkspace.shared.frontmostApplication?.processIdentifier
    }
    var pid: pid_t = 0
    AXUIElementGetPid(v as! AXUIElement, &pid)
    return pid
}

func bringToFront(_ app: NSRunningApplication, window: AXUIElement) {
    subject = (app, window)
    _ = ensureFront()
}

/// Brings the current subject forward and confirms it has keyboard focus.
func ensureFront() -> Bool {
    guard let subject else { return true }
    for _ in 0..<5 {
        subject.app.activate(options: [])
        AXUIElementPerformAction(subject.window, kAXRaiseAction as CFString)
        AXUIElementSetAttributeValue(subject.window, kAXMainAttribute as CFString, kCFBooleanTrue)
        wait(0.25)
        if focusedPID() == subject.app.processIdentifier { return true }
    }
    return false
}

// MARK: - Input

let source = CGEventSource(stateID: .hidSystemState)

func flags(_ m: KeyModifiers) -> CGEventFlags {
    var f: CGEventFlags = []
    if m.contains(.command) { f.insert(.maskCommand) }
    if m.contains(.option) { f.insert(.maskAlternate) }
    if m.contains(.control) { f.insert(.maskControl) }
    if m.contains(.shift) { f.insert(.maskShift) }
    return f
}

/// Arrow keys on a real keyboard carry the keypad and fn flags; send them the same way.
func keyFlags(_ combo: KeyCombo) -> CGEventFlags {
    var f = flags(combo.modifiers)
    if (123...126).contains(Int(combo.keyCode)) { f.insert([.maskNumericPad, .maskSecondaryFn]) }
    return f
}

func press(_ combo: KeyCombo) {
    // Never send a shortcut while another app has focus: it would move that app's window.
    guard ensureFront() else { focusLost = true; print("    focus taken by pid \(focusedPID() ?? 0); not pressing"); return }
    let down = CGEvent(keyboardEventSource: source, virtualKey: combo.keyCode, keyDown: true)!
    down.flags = keyFlags(combo)
    let up = CGEvent(keyboardEventSource: source, virtualKey: combo.keyCode, keyDown: false)!
    up.flags = keyFlags(combo)
    down.post(tap: .cghidEventTap)
    up.post(tap: .cghidEventTap)
}

/// Where posted mouse events go. The drag probe in journey 2 switches to the session tap if macOS ignores
/// drags posted at the HID tap.
var mouseTap: CGEventTapLocation = .cghidEventTap
var lastMousePoint: CGPoint?

func mouse(_ type: CGEventType, _ p: CGPoint, _ f: CGEventFlags = []) {
    let e = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: p, mouseButton: .left)!
    e.flags = f
    if type != .mouseMoved { e.setIntegerValueField(.mouseEventClickState, value: 1) }
    // Real drags carry the movement since the last event; the window server uses it to move windows.
    if let last = lastMousePoint {
        e.setIntegerValueField(.mouseEventDeltaX, value: Int64((p.x - last.x).rounded()))
        e.setIntegerValueField(.mouseEventDeltaY, value: Int64((p.y - last.y).rounded()))
    }
    lastMousePoint = p
    e.post(tap: mouseTap)
}

func modifierKey(_ down: Bool, shift: Bool) {
    let e = CGEvent(keyboardEventSource: source, virtualKey: 0x38, keyDown: down)! // left shift
    e.flags = down ? .maskShift : []
    e.post(tap: .cghidEventTap)
}

/// The process that owns whatever is on screen at a point (Accessibility hit test, front to back).
func owner(at p: CGPoint) -> pid_t? {
    var element: AXUIElement?
    guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(p.x), Float(p.y), &element) == .success,
          let element else { return nil }
    var pid: pid_t = 0
    AXUIElementGetPid(element, &pid)
    return pid
}

/// Drags from `a` to `b` in small steps, like a hand would, then waits on the last point. Never presses the
/// mouse on anything but the subject: other sessions' alerts can sit over the test window.
func drag(from a: CGPoint, to b: CGPoint, flags f: CGEventFlags = [], release: Bool = true) {
    guard ensureFront() else { focusLost = true; return }
    guard let subject, owner(at: a) == subject.app.processIdentifier else {
        print("    something else is on screen at the drag point (pid \(owner(at: a) ?? 0)); not clicking")
        focusLost = true
        return
    }
    mouse(.mouseMoved, a, f)
    wait(0.05)
    mouse(.leftMouseDown, a, f)
    wait(0.12)
    let steps = 40
    for i in 1...steps {
        let t = CGFloat(i) / CGFloat(steps)
        mouse(.leftMouseDragged, CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t), f)
        wait(0.012)
    }
    for _ in 0..<6 { mouse(.leftMouseDragged, b, f); wait(0.02) }
    if release { mouse(.leftMouseUp, b, f) }
}

/// Waits up to `timeout` for the window to reach `expected` and returns how long it took (ms) and the frame.
func waitFor(_ w: AXUIElement, near expected: CGRect, tolerance: CGFloat, timeout: Double = 1.0) -> (ms: Double, frame: CGRect?) {
    let start = Date()
    var last = frame(of: w)
    while Date().timeIntervalSince(start) < timeout {
        if let f = frame(of: w), f.isClose(to: expected, tolerance: tolerance) {
            return (Date().timeIntervalSince(start) * 1000, f)
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.002))
        last = frame(of: w)
    }
    return (timeout * 1000, last)
}

func describe(_ r: CGRect?) -> String {
    guard let r else { return "nil" }
    return "\(Int(r.minX)),\(Int(r.minY)) \(Int(r.width))×\(Int(r.height))"
}

/// Tilewise's overlay panel: a window of the Tilewise process covering a whole display.
func overlayVisible(tilewisePID: pid_t) -> Bool {
    guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else { return false }
    let screens = displays().displays.map(\.frame)
    return list.contains { info in
        guard (info[kCGWindowOwnerPID as String] as? pid_t) == tilewisePID,
              let b = info[kCGWindowBounds as String] as? [String: CGFloat] else { return false }
        let r = CGRect(x: b["X"] ?? 0, y: b["Y"] ?? 0, width: b["Width"] ?? 0, height: b["Height"] ?? 0)
        return screens.contains { $0.isClose(to: r, tolerance: 1) }
    }
}

nonisolated final class AppBox: @unchecked Sendable { nonisolated(unsafe) var app: NSRunningApplication? }

/// Opens an app and waits for it to be running.
func open(_ url: URL, _ config: NSWorkspace.OpenConfiguration, timeout: Double = 10) -> NSRunningApplication? {
    let box = AppBox()
    NSWorkspace.shared.openApplication(at: url, configuration: config) { a, _ in box.app = a }
    let start = Date()
    while box.app == nil && Date().timeIntervalSince(start) < timeout { wait(0.1) }
    return box.app
}

// MARK: - Tilewise process

let appPath = arg("--app") ?? "dist/Tilewise.app"
let fixturePath = arg("--fixture") ?? ".build/debug/TilewiseFixture"
let settingsURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    .appendingPathComponent("com.macloving.tilewise/Settings.json")
let backupURL = settingsURL.deletingLastPathComponent().appendingPathComponent("Settings.qa-backup.json")

var tilewise: Process?

func launchTilewise() -> pid_t {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: appPath + "/Contents/MacOS/Tilewise")
    p.arguments = ["--qa"]
    p.standardOutput = FileHandle.nullDevice
    p.standardError = FileHandle.nullDevice
    try! p.run()
    tilewise = p
    wait(2.0)
    return p.processIdentifier
}

func quitTilewise() {
    guard let p = tilewise else { return }
    NSRunningApplication(processIdentifier: p.processIdentifier)?.terminate()
    for _ in 0..<50 where p.isRunning { wait(0.1) }
    if p.isRunning { p.terminate() }
    tilewise = nil
}

func currentSettings() -> TilewiseSettings {
    if case let .loaded(s) = SettingsFile(url: settingsURL).load() { return s }
    return TilewiseSettings()
}

// MARK: - Run

let qaApplication = NSApplication.shared
qaApplication.setActivationPolicy(.prohibited)
print("Tilewise QA, \(Date())")
guard AXIsProcessTrusted() else { print("This process is not trusted for Accessibility."); exit(2) }
let fm = FileManager.default
if fm.fileExists(atPath: settingsURL.path) {
    try? fm.removeItem(at: backupURL)
    try? fm.copyItem(at: settingsURL, to: backupURL)
}
// Start from known settings: defaults, gaps 8/8.
try? SettingsFile(url: settingsURL).save(TilewiseSettings())
var pid = launchTilewise()
print("Tilewise pid \(pid)")
let settings = currentSettings()
let arrangement = displays()
/// The primary display as it is right now. Read fresh for every expectation: other sessions on this Mac change
/// the Dock while the journeys run, and Tilewise itself always reads the current usable area.
var main: DisplayInfo { displays().displays.first(where: \.isPrimary)! }
let mainAtStart = main
let gaps = settings.gaps
let keys = settings.shortcuts

// Fixture app.
let fixtureConfig = NSWorkspace.OpenConfiguration()
fixtureConfig.createsNewApplicationInstance = true
fixtureConfig.arguments = ["--windows", "plain,minimum,steps"]
guard let fixtureApp = open(URL(fileURLWithPath: fixturePath), fixtureConfig) else { print("Could not open the fixture app"); exit(2) }
wait(1.5)

// MARK: Journey 1: every position by shortcut, cycling, restore, other display

struct Subject { let name: String; let app: NSRunningApplication; let window: AXUIElement; let tolerance: CGFloat; let opened: () -> Void }
var subjects: [Subject] = []
var launchedByQA: [NSRunningApplication] = []
var openedWindows: [(pid_t, AXUIElement)] = []

func fixtureWindow(_ kind: String) -> AXUIElement? { windows(pid: fixtureApp.processIdentifier).first { title($0).hasSuffix(kind) } }

if let w = fixtureWindow("plain") { subjects.append(Subject(name: "Fixture (plain)", app: fixtureApp, window: w, tolerance: 2, opened: {})) }

/// Opens a new window in an app with ⌘N and returns it.
func newWindow(bundleID: String, name: String, tolerance: CGFloat) {
    let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first
    var app = running
    if app == nil {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { skip(name, "not installed"); return }
        let launched = open(url, NSWorkspace.OpenConfiguration())
        wait(1.5)
        app = launched
        if let launched { launchedByQA.append(launched) }
    }
    guard let app else { skip(name, "could not open"); return }
    let before = Set(windows(pid: app.processIdentifier).map { CFHash($0) })
    app.activate()
    wait(0.5)
    press(KeyCombo(keyCode: KeyNames.Code.n, modifiers: .command))
    wait(1.2)
    guard let w = windows(pid: app.processIdentifier).first(where: { !before.contains(CFHash($0)) }) ?? focusedWindow(pid: app.processIdentifier) else {
        skip(name, "no new window appeared"); return
    }
    openedWindows.append((app.processIdentifier, w))
    subjects.append(Subject(name: name, app: app, window: w, tolerance: tolerance, opened: {}))
}

newWindow(bundleID: "com.apple.finder", name: "Finder", tolerance: 2)
newWindow(bundleID: "com.apple.Safari", name: "Safari", tolerance: 2)
// Terminal sizes its windows in whole character cells.
newWindow(bundleID: "com.apple.Terminal", name: "Terminal", tolerance: 24)

// An Electron app: a separate VS Code instance with an empty profile, so the person's VS Code is untouched.
var electron: NSRunningApplication?
if let code = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.microsoft.VSCode") {
    let profile = fm.temporaryDirectory.appendingPathComponent("tilewise-qa-vscode")
    let config = NSWorkspace.OpenConfiguration()
    config.createsNewApplicationInstance = true
    config.arguments = ["--user-data-dir", profile.path, "--extensions-dir", profile.appendingPathComponent("ext").path, "--new-window", "--disable-extensions", "--skip-welcome"]
    electron = open(code, config)
    wait(6)
    if let e = electron, let w = focusedWindow(pid: e.processIdentifier) ?? windows(pid: e.processIdentifier).first {
        subjects.append(Subject(name: "VS Code (Electron)", app: e, window: w, tolerance: 2, opened: {}))
    } else {
        journey = "1 Shortcuts"
        skip("VS Code (Electron)", "its window did not appear")
    }
}

let fixedActions: [TileAction] = [.leftHalf, .rightHalf, .topHalf, .bottomHalf, .topLeftQuarter, .topRightQuarter,
                                  .bottomLeftQuarter, .bottomRightQuarter, .firstThird, .centerThird, .lastThird,
                                  .firstTwoThirds, .lastTwoThirds, .maximize]
var latencies: [Double] = []

journey = "1 Shortcuts"
print("Journey 1: shortcuts")
for s in subjects {
    let start = CGRect(x: main.visibleFrame.minX + 140, y: main.visibleFrame.minY + 90, width: 720, height: 480)
    setFrame(s.window, start)
    wait(0.3)
    bringToFront(s.app, window: s.window)
    let original = frame(of: s.window) ?? start
    var failures: [String] = []
    var adjusted: [String] = []
    for action in fixedActions {
        let expected = LayoutEngine.frame(for: action, in: main.visibleFrame, gaps: gaps)!
        press(keys[.action(action)]!)
        let (ms, got) = waitFor(s.window, near: expected, tolerance: s.tolerance)
        if got.map({ $0.isClose(to: expected, tolerance: s.tolerance) }) == true { latencies.append(ms) }
        if !placed(got, expected, edge: 2, size: max(14, s.tolerance), visible: main.visibleFrame) {
            failures.append("\(action.title): got \(describe(got)), expected \(describe(expected))")
        } else if got.map({ !$0.isClose(to: expected, tolerance: s.tolerance) }) == true {
            adjusted.append("\(action.title) \(describe(got))")
        }
    }
    check("\(s.name): \(fixedActions.count) positions", failures.isEmpty,
          failures.isEmpty ? (adjusted.isEmpty ? "" : "app kept its own size for: " + adjusted.joined(separator: ", ")) : failures.joined(separator: "; "))

    // Almost maximise and centre.
    press(keys[.action(.almostMaximize)]!)
    let almost = LayoutEngine.almostMaximized(in: main.visibleFrame, gaps: gaps)
    let a = waitFor(s.window, near: almost, tolerance: s.tolerance)
    check("\(s.name): almost maximise", placed(a.frame, almost, edge: s.tolerance, size: max(14, s.tolerance), visible: main.visibleFrame), describe(a.frame))
    setFrame(s.window, start)
    wait(0.2)
    press(keys[.action(.center)]!)
    let centred = LayoutEngine.centered(size: frame(of: s.window)?.size ?? start.size, in: main.visibleFrame, gaps: gaps)
    let c = waitFor(s.window, near: centred, tolerance: s.tolerance)
    check("\(s.name): centre", placed(c.frame, centred, edge: s.tolerance + 4, size: max(14, s.tolerance), visible: main.visibleFrame), describe(c.frame))

    // Cycling: left half three times, then a fourth back to a half.
    setFrame(s.window, start)
    wait(0.2)
    let original2 = frame(of: s.window) ?? start
    var widths: [Int] = []
    for step in 0..<4 {
        press(keys[.action(.leftHalf)]!)
        let expected = LayoutEngine.frame(for: .leftHalf, step: step % 3, in: main.visibleFrame, gaps: gaps)!
        let r = waitFor(s.window, near: expected, tolerance: s.tolerance)
        widths.append(Int(r.frame?.width ?? 0))
        wait(0.15)
    }
    let expectedWidths = (0..<4).map { Int(LayoutEngine.frame(for: .leftHalf, step: $0 % 3, in: main.visibleFrame, gaps: gaps)!.width) }
    check("\(s.name): cycling half, third, two thirds", zip(widths, expectedWidths).allSatisfy { abs($0 - $1) <= max(14, Int(s.tolerance)) },
          "widths \(widths), expected \(expectedWidths)")

    // Restore puts back the frame from before the first move of this run.
    press(keys[.action(.restore)]!)
    let r = waitFor(s.window, near: original2, tolerance: s.tolerance)
    check("\(s.name): restore", r.frame?.isClose(to: original2, tolerance: s.tolerance) == true, "got \(describe(r.frame)), expected \(describe(original2))")
    _ = original

    // Next display.
    if arrangement.displays.count > 1 {
        press(keys[.action(.leftHalf)]!)
        wait(0.3)
        press(keys[.action(.nextDisplay)]!)
        wait(0.4)
        let f = frame(of: s.window)
        let other = arrangement.next(after: main)!
        check("\(s.name): next display", f.map { other.visibleFrame.insetBy(dx: -2, dy: -2).contains($0) } == true, describe(f))
    } else {
        skip("\(s.name): next and previous display", "only one display is connected")
    }
}
if !latencies.isEmpty {
    let sorted = latencies.sorted()
    let median = sorted[sorted.count / 2], p95 = sorted[min(sorted.count - 1, Int(Double(sorted.count) * 0.95))]
    check("Key press to finished move (median \(Int(median)) ms, 95th percentile \(Int(p95)) ms, \(sorted.count) moves)", true)
}

// MARK: Journey 2: drag to edges and corners, preview, drag away restores the size

journey = "2 Drag to snap"
print("Journey 2: drag")
let macOSEdgeTiling: Bool = {
    let domain = "com.apple.WindowManager" as CFString
    CFPreferencesAppSynchronize(domain)
    return (CFPreferencesCopyAppValue("EnableTilingByEdgeDrag" as CFString, domain) as? NSNumber)?.boolValue ?? true
}()
print("    macOS's own drag-to-edge tiling: \(macOSEdgeTiling ? "on" : "off")")
/// Whether macOS moves a window for drags this harness posts. Without that, drag to snap can't be driven.
var dragWorks = false
/// A place for a 640 × 400 window whose title bar nothing else covers (other sessions leave alerts on screen).
func clearSpot(for w: AXUIElement) -> CGRect? {
    let v = main.visibleFrame
    let size = CGSize(width: 640, height: 400)
    let origins = [CGPoint(x: v.midX - 320, y: v.midY - 200), CGPoint(x: v.minX + 60, y: v.maxY - 460),
                   CGPoint(x: v.maxX - 700, y: v.maxY - 460), CGPoint(x: v.minX + 60, y: v.minY + 60),
                   CGPoint(x: v.maxX - 700, y: v.minY + 60)]
    for o in origins {
        let r = CGRect(origin: o, size: size)
        setFrame(w, r)
        bringToFront(fixtureApp, window: w)
        let f = frame(of: w) ?? r
        if owner(at: CGPoint(x: f.midX, y: f.minY + 12)) == fixtureApp.processIdentifier { return f }
    }
    return nil
}
var dragStart: CGRect?
let dragSkipReason = "macOS did not move the window for a posted mouse drag, so drag to snap could not be driven"
if let w = fixtureWindow("plain") {
    dragStart = clearSpot(for: w)
    if dragStart == nil { print("    no spot on screen where the test window's title bar is uncovered") }
    func dragMoves() -> Bool {
        guard let probe = dragStart else { return false }
        setFrame(w, probe)
        bringToFront(fixtureApp, window: w)
        let f = frame(of: w) ?? probe
        drag(from: CGPoint(x: f.midX, y: f.minY + 12), to: CGPoint(x: f.midX + 90, y: f.minY + 62))
        wait(0.3)
        return frame(of: w).map { abs($0.minX - f.minX) > 30 } ?? false
    }
    dragWorks = dragMoves()
    if !dragWorks { mouseTap = .cgSessionEventTap; dragWorks = dragMoves() }
    print("    posted drags move windows: \(dragWorks) (\(mouseTap == .cghidEventTap ? "HID" : "session") tap)")
}
if !dragWorks {
    skip("Drag to snap: edges, corners, preview, drag away, no snap away from edges", dragSkipReason)
}
if dragWorks, let w = fixtureWindow("plain") {
    let screen = main.frame
    let points: [(String, CGPoint, TileAction)] = [
        ("left edge", CGPoint(x: screen.minX + 1, y: screen.midY), .leftHalf),
        ("right edge", CGPoint(x: screen.maxX - 2, y: screen.midY), .rightHalf),
        ("top edge", CGPoint(x: screen.midX, y: screen.minY + 1), .maximize),
        ("bottom edge, left", CGPoint(x: screen.minX + screen.width * 0.2, y: screen.maxY - 2), .firstThird),
        ("bottom edge, middle", CGPoint(x: screen.midX, y: screen.maxY - 2), .centerThird),
        ("bottom edge, right", CGPoint(x: screen.minX + screen.width * 0.8, y: screen.maxY - 2), .lastThird),
        ("top left corner", CGPoint(x: screen.minX + 1, y: screen.minY + 1), .topLeftQuarter),
        ("top right corner", CGPoint(x: screen.maxX - 2, y: screen.minY + 30), .topRightQuarter),
        ("bottom left corner", CGPoint(x: screen.minX + 1, y: screen.maxY - 30), .bottomLeftQuarter),
        ("bottom right corner", CGPoint(x: screen.maxX - 2, y: screen.maxY - 2), .bottomRightQuarter),
    ]
    let start = dragStart!
    for (name, point, action) in points {
        setFrame(w, start)
        bringToFront(fixtureApp, window: w)
        let f = frame(of: w) ?? start
        let grab = CGPoint(x: f.midX, y: f.minY + 12)
        drag(from: grab, to: point, release: false)
        wait(0.15)
        let previewShown = overlayVisible(tilewisePID: pid)
        mouse(.leftMouseUp, point)
        let expected = LayoutEngine.frame(for: action, in: main.visibleFrame, gaps: gaps)!
        let r = waitFor(w, near: expected, tolerance: 2)
        let previewGone = !overlayVisible(tilewisePID: pid)
        // macOS's own edge tiling, when on, can re-tile the window after Tilewise: check where it ends up.
        wait(1.2)
        let settled = frame(of: w)
        check("Drag to \(name): preview shown, snapped, preview gone, still there a second later",
              previewShown && previewGone && r.frame?.isClose(to: expected, tolerance: 2) == true && settled?.isClose(to: expected, tolerance: 2) == true,
              "preview \(previewShown), after \(previewGone), got \(describe(r.frame)), a second later \(describe(settled)), expected \(describe(expected))")
    }
    // Drag a snapped window away: it gets its size from before the snap back.
    setFrame(w, start)
    bringToFront(fixtureApp, window: w)
    let before = frame(of: w) ?? start
    drag(from: CGPoint(x: before.midX, y: before.minY + 12), to: CGPoint(x: main.frame.minX + 1, y: main.frame.midY))
    let firstSnap = waitFor(w, near: LayoutEngine.frame(for: .leftHalf, in: main.visibleFrame, gaps: gaps)!, tolerance: 2)
    let didSnap = firstSnap.frame?.isClose(to: LayoutEngine.frame(for: .leftHalf, in: main.visibleFrame, gaps: gaps)!, tolerance: 2) == true
    wait(0.3)
    let snapped = frame(of: w)!
    drag(from: CGPoint(x: snapped.midX, y: snapped.minY + 12), to: CGPoint(x: main.visibleFrame.midX, y: main.visibleFrame.midY))
    wait(0.4)
    let after = frame(of: w)
    check("Drag a snapped window away: earlier size back", didSnap && after.map { abs($0.width - before.width) <= 2 && abs($0.height - before.height) <= 2 } == true,
          "snapped first \(didSnap), size \(describe(after)), before \(describe(before))")
    // No preview away from edges, and a drag inside nothing never moves anything.
    setFrame(w, start)
    let f2 = frame(of: w)!
    drag(from: CGPoint(x: f2.midX, y: f2.minY + 12), to: CGPoint(x: main.visibleFrame.midX + 50, y: main.visibleFrame.midY), release: false)
    let noPreview = !overlayVisible(tilewisePID: pid)
    mouse(.leftMouseUp, CGPoint(x: main.visibleFrame.midX + 50, y: main.visibleFrame.midY))
    wait(0.3)
    check("No preview and no snap away from the edges", noPreview && frame(of: w).map { $0.size == f2.size } == true, describe(frame(of: w)))
}

// Minimum size and resize steps: placed by shortcut as well as they allow, against the right edge.
do {
    if let m = fixtureWindow("minimum") {
        setFrame(m, CGRect(x: main.visibleFrame.minX + 60, y: main.visibleFrame.minY + 60, width: 920, height: 620))
        bringToFront(fixtureApp, window: m)
        press(keys[.action(.lastThird)]!)
        wait(0.4)
        let f = frame(of: m)
        let fits = main.visibleFrame.width / 3 < 900
        check("Window with a minimum size: kept on the right edge, inside the screen",
              f.map { abs($0.maxX - (main.visibleFrame.maxX - gaps.outer)) <= 2 && main.visibleFrame.contains($0) } == true || !fits, describe(f))
    }
    if let st = fixtureWindow("steps") {
        bringToFront(fixtureApp, window: st)
        press(keys[.action(.rightHalf)]!)
        wait(0.4)
        let f = frame(of: st)
        check("Window that resizes in steps: on the right edge, within one step",
              f.map { abs($0.maxX - (main.visibleFrame.maxX - gaps.outer)) <= 2 && main.visibleFrame.insetBy(dx: -1, dy: -1).contains($0) } == true, describe(f))
    }
}

// MARK: Journey 3: zones by shortcut and by Shift-drag, kept across quit and relaunch

journey = "3 Zones"
print("Journey 3: zones")
quitTilewise()
var withZones = currentSettings()
let z1 = Zone(name: "QA Left", column: 0, row: 0, columnSpan: 5, rowSpan: 8)
let z2 = Zone(name: "QA Top right", column: 5, row: 0, columnSpan: 7, rowSpan: 5)
let z3 = Zone(name: "QA Bottom right", column: 5, row: 5, columnSpan: 7, rowSpan: 3)
withZones.layouts = [DisplayLayout(displayID: main.id, displayName: main.name, zones: [z1, z2, z3])]
let zoneKeys: [UUID: KeyCombo] = [z1.id: KeyCombo(keyCode: KeyNames.Code.j, modifiers: [.control, .option, .shift]),
                                  z2.id: KeyCombo(keyCode: KeyNames.Code.k, modifiers: [.control, .option, .shift]),
                                  z3.id: KeyCombo(keyCode: KeyNames.Code.l, modifiers: [.control, .option, .shift])]
for (id, k) in zoneKeys { withZones.shortcuts[.zone(id)] = k }
try SettingsFile(url: settingsURL).save(withZones)
pid = launchTilewise()

func zoneFrame(_ z: Zone) -> CGRect {
    LayoutEngine.frame(unit: withZones.layouts[0].unitRect(for: z.cells), in: main.visibleFrame, gaps: gaps)
}

func runZoneChecks(_ label: String) {
    guard let w = fixtureWindow("plain") else { return }
    for z in [z1, z2, z3] {
        setFrame(w, CGRect(x: main.visibleFrame.midX - 300, y: main.visibleFrame.midY - 200, width: 600, height: 400))
        bringToFront(fixtureApp, window: w)
        press(zoneKeys[z.id]!)
        let r = waitFor(w, near: zoneFrame(z), tolerance: 2)
        check("\(label): shortcut for \(z.name)", r.frame?.isClose(to: zoneFrame(z), tolerance: 2) == true, describe(r.frame))
    }
}
runZoneChecks("Before relaunch")
if !dragWorks { skip("Shift-drag onto a zone", dragSkipReason) }
if dragWorks, let w = fixtureWindow("plain") {
    let start = clearSpot(for: w) ?? dragStart!
    setFrame(w, start)
    bringToFront(fixtureApp, window: w)
    // Hold Shift (the zone key), drag into the middle of zone 3, let go.
    let target = zoneFrame(z3)
    modifierKey(true, shift: true)
    drag(from: CGPoint(x: start.midX, y: start.minY + 12), to: CGPoint(x: target.midX, y: target.midY), flags: .maskShift, release: false)
    wait(0.15)
    let zonesShown = overlayVisible(tilewisePID: pid)
    mouse(.leftMouseUp, CGPoint(x: target.midX, y: target.midY), .maskShift)
    modifierKey(false, shift: true)
    let r = waitFor(w, near: target, tolerance: 2)
    check("Shift-drag onto \(z3.name): zones shown, dropped in the zone", zonesShown && r.frame?.isClose(to: target, tolerance: 2) == true,
          "overlay \(zonesShown), got \(describe(r.frame))")
}
quitTilewise()
let persisted = currentSettings()
check("Zones and their shortcuts are in the settings file after quitting",
      persisted.layout(for: main.id)?.zones.count == 3 && zoneKeys.allSatisfy { persisted.shortcuts[.zone($0.key)] == $0.value })
pid = launchTilewise()
runZoneChecks("After relaunch")

// MARK: Journey 5: the Dock on another side

journey = "5 Display and Dock changes"
print("Journey 5: Dock")
let dockDefaults = UserDefaults(suiteName: "com.apple.dock")
let originalOrientation = dockDefaults?.string(forKey: "orientation") ?? "bottom"
func setDock(_ side: String) {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
    p.arguments = ["write", "com.apple.dock", "orientation", "-string", side]
    try? p.run(); p.waitUntilExit()
    let k = Process()
    k.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
    k.arguments = ["Dock"]
    try? k.run(); k.waitUntilExit()
    wait(3)
}
let otherSide = originalOrientation == "left" ? "right" : "left"
let beforeDock = main
setDock(otherSide)
let movedDock = displays().displays.first(where: \.isPrimary)!
check("Dock moved to the \(otherSide): usable area changed", movedDock.visibleFrame != beforeDock.visibleFrame,
      "\(describe(beforeDock.visibleFrame)) to \(describe(movedDock.visibleFrame))")
if let w = fixtureWindow("plain") {
    for action in [TileAction.leftHalf, .rightHalf] {
        bringToFront(fixtureApp, window: w)
        setFrame(w, CGRect(x: movedDock.visibleFrame.midX - 300, y: movedDock.visibleFrame.midY - 200, width: 600, height: 400))
        press(keys[.action(action)]!)
        let expected = LayoutEngine.frame(for: action, in: movedDock.visibleFrame, gaps: gaps)!
        let r = waitFor(w, near: expected, tolerance: 2)
        check("Dock on the \(otherSide): \(action.title) stays clear of the Dock", r.frame?.isClose(to: expected, tolerance: 2) == true, describe(r.frame))
    }
}
setDock(originalOrientation)
// The Dock is back on the same side: the same edges of the screen are inset as before (its size can differ:
// other sessions change it).
func insetSides(_ d: DisplayInfo) -> [Bool] {
    let f = d.frame, v = d.visibleFrame
    return [v.minX - f.minX > 1, f.maxX - v.maxX > 1, f.maxY - v.maxY > 1]
}
let afterDock = main
check("Dock put back on the \(originalOrientation)", insetSides(afterDock) == insetSides(beforeDock),
      "\(describe(beforeDock.visibleFrame)) then \(describe(afterDock.visibleFrame))")
if arrangement.displays.count < 2 { skip("Display arrangement change", "only one display is connected") }

// MARK: Clean up

print("Cleaning up")
quitTilewise()
for (_, w) in openedWindows { close(w); wait(0.3) }
for app in launchedByQA { app.terminate() }
electron?.terminate()
fixtureApp.terminate()
try? fm.removeItem(at: settingsURL)
if fm.fileExists(atPath: backupURL.path) { try? fm.moveItem(at: backupURL, to: settingsURL) }
try? fm.removeItem(at: fm.temporaryDirectory.appendingPathComponent("tilewise-qa-vscode"))

// MARK: Report

let skipped = results.filter { $0.detail.hasPrefix("SKIPPED") }
let failed = results.filter { !$0.passed }
let ran = results.count - skipped.count
let tally = "\(ran - failed.count) of \(ran) checks passed, \(failed.count) failed, \(skipped.count) skipped (not run)"

var md = "# Tilewise acceptance journeys\n\nRun \(Date()) on \(Host.current().localizedName ?? "this Mac"), \(arrangement.displays.count) display(s), main display \(main.sizeDescription) pt. macOS's own drag-to-edge tiling was \(macOSEdgeTiling ? "on" : "off").\n\n"
for j in Array(Set(results.map(\.journey))).sorted() {
    md += "## Journey \(j)\n\n"
    for r in results where r.journey == j {
        md += "- \(r.detail.hasPrefix("SKIPPED") ? "SKIP" : (r.passed ? "PASS" : "FAIL")) \(r.name)\(r.detail.isEmpty ? "" : ": \(r.detail)")\n"
    }
    md += "\n"
}
md += tally + ".\n"
if let out = arg("--report") { try md.write(toFile: out, atomically: true, encoding: .utf8) }
print("\n" + tally)
exit(failed.isEmpty ? 0 : 1)
