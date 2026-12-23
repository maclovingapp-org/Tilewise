import SwiftUI
import TilewiseCore

/// The symbols Tilewise uses in its windows: SF Symbols, by role, so a role always shows the same symbol.
enum Glyph: String, CaseIterable {
    case plus, minus, close, clear, trash, check, warning, display, zone, keyboard, gap, app, sliders, arrowRight,
         chevronDown, lock, grid, dot, undo, eye

    var systemName: String {
        switch self {
        case .plus: "plus"
        case .minus: "minus"
        case .close: "xmark"
        case .clear: "xmark.circle.fill"
        case .trash: "trash"
        case .check: "checkmark"
        case .warning: "exclamationmark.triangle.fill"
        case .display: "display"
        case .zone: "rectangle.split.2x1"
        case .keyboard: "keyboard"
        case .gap: "rectangle.lefthalf.inset.filled"
        case .app: "macwindow"
        case .sliders: "gearshape"
        case .arrowRight: "arrow.right"
        case .chevronDown: "chevron.down"
        case .lock: "lock"
        case .grid: "square.grid.3x3"
        case .dot: "circle.fill"
        case .undo: "arrow.uturn.backward"
        case .eye: "eye"
        }
    }
}

/// Draws a symbol in the current foreground style at a point size.
struct GlyphView: View {
    let glyph: Glyph
    var size: CGFloat = 14

    var body: some View {
        Image(systemName: glyph.systemName)
            .font(.system(size: size))
            .imageScale(.medium)
            .accessibilityHidden(true)
    }
}

/// A small drawing of where an action puts a window: the usable screen as an outline, the target area filled.
/// Used next to every shortcut so the list reads like a sheet of drawings.
struct PositionDiagram: View {
    let target: TileTarget
    /// For zones: the zone's area as fractions of the screen.
    var zoneUnit: CGRect? = nil
    var width: CGFloat = 30

    var body: some View {
        Canvas { context, size in
            let frame = CGRect(origin: .zero, size: size).insetBy(dx: 0.75, dy: 0.75)
            context.stroke(Path(roundedRect: frame, cornerRadius: 2), with: .color(Palette.secondary), lineWidth: 1)
            let fill = Palette.primary
            func area(_ u: CGRect) -> CGRect {
                CGRect(x: frame.minX + u.minX * frame.width, y: frame.minY + u.minY * frame.height,
                       width: u.width * frame.width, height: u.height * frame.height).insetBy(dx: 2, dy: 2)
            }
            switch target {
            case .zone:
                if let zoneUnit { context.fill(Path(area(zoneUnit)), with: .color(fill)) }
            case let .action(action):
                if let unit = action.unitRect() {
                    context.fill(Path(area(unit)), with: .color(fill))
                } else {
                    switch action {
                    case .almostMaximize:
                        context.fill(Path(area(CGRect(x: 0.08, y: 0.08, width: 0.84, height: 0.84))), with: .color(fill))
                    case .center:
                        context.fill(Path(area(CGRect(x: 0.25, y: 0.2, width: 0.5, height: 0.6))), with: .color(fill))
                    case .restore:
                        var p = Path()
                        let r = area(CGRect(x: 0.15, y: 0.2, width: 0.55, height: 0.55))
                        p.addRect(r)
                        context.stroke(p, with: .color(fill), style: StrokeStyle(lineWidth: 1, dash: [2, 1.5]))
                        context.fill(Path(area(CGRect(x: 0.35, y: 0.35, width: 0.5, height: 0.5))), with: .color(fill))
                    case .nextDisplay, .previousDisplay:
                        var p = Path()
                        let y = frame.midY
                        let forward = action == .nextDisplay
                        let a = frame.minX + frame.width * 0.22, b = frame.maxX - frame.width * 0.22
                        p.move(to: .init(x: forward ? a : b, y: y)); p.addLine(to: .init(x: forward ? b : a, y: y))
                        let tip = forward ? b : a, back: CGFloat = forward ? -4 : 4
                        p.move(to: .init(x: tip + back, y: y - 4)); p.addLine(to: .init(x: tip, y: y)); p.addLine(to: .init(x: tip + back, y: y + 4))
                        context.stroke(p, with: .color(fill), style: StrokeStyle(lineWidth: 1.5, lineCap: .square))
                    default:
                        break
                    }
                }
            }
        }
        .frame(width: width, height: width * 0.64)
        .accessibilityHidden(true)
    }
}
