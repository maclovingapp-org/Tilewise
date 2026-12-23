import AppKit
import SwiftUI

// Tilewise's design tokens: the native macOS look of the Macloving Mac UI profile. System colours and the
// person's accent colour, the system font in four sizes, and one set of metrics. Views use these roles only,
// never literal colours, sizes or fonts. docs/design-system.md explains each role.

// MARK: - Colour

/// A system colour with its own alpha multiplied by `factor`, resolved for each appearance. (`withAlphaComponent`
/// would replace the alpha, which turns faint fills such as `quaternaryLabelColor` into heavy ones.)
private func faded(_ color: NSColor, _ factor: CGFloat) -> NSColor {
    NSColor(name: nil) { appearance in
        var resolved = color
        appearance.performAsCurrentDrawingAppearance {
            if let rgb = color.usingColorSpace(.sRGB) {
                resolved = rgb.withAlphaComponent(rgb.alphaComponent * factor)
            }
        }
        return resolved
    }
}

enum Palette {
    // Surfaces
    /// The opaque container that holds each screen.
    static let containerNS = NSColor.controlBackgroundColor
    /// Grouped cards and the inspector panel inside the container: a flat fill, never glass.
    static let cardNS = faded(.quaternaryLabelColor, 0.6)
    /// Wells: the shortcut recorder, key caps, the zone drawing's display.
    static let fieldNS = faded(.quaternaryLabelColor, 0.8)
    /// The inspector panel: quaternary label at about 60 %, per the Macloving inspector style.
    static let panelNS = faded(.quaternaryLabelColor, 0.6)

    // Text
    static let primaryNS = NSColor.labelColor
    static let secondaryNS = NSColor.secondaryLabelColor
    static let tertiaryNS = NSColor.tertiaryLabelColor

    // Lines
    /// Grid lines on the zone drawing.
    static let hairlineNS = faded(.separatorColor, 0.7)
    /// Separators between rows and around shapes.
    static let separatorNS = NSColor.separatorColor

    // Selection and status
    /// The person's accent colour: what is selected or being edited.
    static let accentNS = NSColor.controlAccentColor
    static let accentWashNS = faded(.controlAccentColor, 0.14)
    /// Hovered rows and the zone being drawn.
    static let hoverNS = NSColor.quaternaryLabelColor
    static let goodNS = NSColor.systemGreen
    static let warningNS = NSColor.systemOrange
    static let problemNS = NSColor.systemRed

    static let container = Color(nsColor: containerNS)
    static let card = Color(nsColor: cardNS)
    static let field = Color(nsColor: fieldNS)
    static let panel = Color(nsColor: panelNS)
    static let primary = Color(nsColor: primaryNS)
    static let secondary = Color(nsColor: secondaryNS)
    static let tertiary = Color(nsColor: tertiaryNS)
    static let hairline = Color(nsColor: hairlineNS)
    static let separator = Color(nsColor: separatorNS)
    static let accent = Color(nsColor: accentNS)
    static let accentWash = Color(nsColor: accentWashNS)
    static let hover = Color(nsColor: hoverNS)
    static let good = Color(nsColor: goodNS)
    static let warning = Color(nsColor: warningNS)
    static let problem = Color(nsColor: problemNS)
    /// Text and symbols on an accent fill.
    static let onAccent = Color.white
}

// MARK: - Type

/// The type scale: the system font in four sizes only (11, 13, 15, 22 pt), multiplied by the person's text
/// size (View › Bigger Text).
enum TextRole: CaseIterable {
    /// Large numbers and hero text, used rarely.
    case title
    /// Section titles.
    case heading
    /// Group and sidebar headings.
    case sectionHeading
    case body
    case bodyStrong
    /// Control labels and buttons.
    case label
    /// Secondary text and captions.
    case caption
    /// Measurements and values ("756 × 876"), with stable-width digits.
    case measure
    /// Key caps.
    case key

    var size: CGFloat {
        switch self {
        case .title: 22
        case .heading: 15
        case .body, .bodyStrong, .label: 13
        case .sectionHeading, .caption, .measure, .key: 11
        }
    }

    var weight: Font.Weight {
        switch self {
        case .title, .heading, .bodyStrong, .sectionHeading: .semibold
        case .key: .medium
        default: .regular
        }
    }

    func font(scale: CGFloat) -> Font {
        let font = Font.system(size: (size * scale).rounded(.toNearestOrEven), weight: weight)
        return self == .measure || self == .key ? font.monospacedDigit() : font
    }

    func nsFont(scale: CGFloat = 1) -> NSFont {
        let nsWeight: NSFont.Weight = switch weight {
        case .semibold: .semibold
        case .medium: .medium
        default: .regular
        }
        return self == .measure || self == .key
            ? .monospacedDigitSystemFont(ofSize: size * scale, weight: nsWeight)
            : .systemFont(ofSize: size * scale, weight: nsWeight)
    }
}

/// The person's text size: 1 is the default, View › Bigger Text steps it up to 1.6.
struct TextScaleKey: EnvironmentKey {
    static let defaultValue: CGFloat = 1
}

extension EnvironmentValues {
    var textScale: CGFloat {
        get { self[TextScaleKey.self] }
        set { self[TextScaleKey.self] = newValue }
    }
}

enum TextScale {
    static let steps: [CGFloat] = [1, 1.15, 1.3, 1.45, 1.6]
    static let defaultsKey = "textScale"
}

private struct TextRoleModifier: ViewModifier {
    let role: TextRole
    @Environment(\.textScale) private var scale

    func body(content: Content) -> some View {
        content.font(role.font(scale: scale))
    }
}

extension View {
    /// Sets a type role from the scale.
    func tw(_ role: TextRole) -> some View { modifier(TextRoleModifier(role: role)) }
}

// MARK: - Space, shape, line, motion

enum Space {
    static let xxs: CGFloat = 2
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
}

enum Radius {
    /// Key caps and small wells.
    static let small: CGFloat = 5
    /// The shortcut recorder and zones on the drawing.
    static let control: CGFloat = 6
    /// Sidebar and list rows.
    static let row: CGFloat = 8
    /// Grouped cards.
    static let card: CGFloat = 10
    /// The opaque container that holds each screen.
    static let container: CGFloat = 12
    /// The inspector panel.
    static let inspector: CGFloat = 18
}

enum Line {
    static let hairline: CGFloat = 1
    /// Zone outlines and the snap preview.
    static let outline: CGFloat = 1.5
    /// Focus rings and the selected zone.
    static let focus: CGFloat = 2
}

/// The Macloving main-window profile, plus Tilewise's own sizes.
enum Metrics {
    static let sidebarWidth: CGFloat = 228
    static let containerMargin: CGFloat = 12
    static let trafficLightsInset: CGFloat = 46
    /// Top bar controls: capsules, 10 pt apart.
    static let barControlHeight: CGFloat = 36
    static let barSpacing: CGFloat = 10
    /// The top bar's padding: 14 pt top and sides, 10 pt bottom.
    static let barPadding: CGFloat = 14
    static let barBottom: CGFloat = 10
    /// Sidebar rows: 28 pt tall, 14 pt symbols in an 18 pt column, 8 pt gap, 12 pt side padding.
    static let sidebarRowHeight: CGFloat = 28
    static let sidebarIconColumn: CGFloat = 18
    static let sidebarIconSize: CGFloat = 14
    static let sidebarInset: CGFloat = 12
    /// The gutter between the zone drawing and the inspector.
    static let gutter: CGFloat = 10
    static let inspectorWidth: CGFloat = 264
    /// Settings rows inside a card.
    static let rowHeight: CGFloat = 40
    static let cardPadding: CGFloat = 12
    /// The widest a column of settings grows on a wide window.
    static let readableWidth: CGFloat = 720
    static let windowMinSize = CGSize(width: 900, height: 600)
    static let windowDefaultSize = CGSize(width: 1080, height: 700)
}

enum Motion {
    static let quick: Double = 0.12
    static let standard: Double = 0.2

    /// The animation for a state change, or none with Reduce Motion on.
    static func animation(_ duration: Double = standard) -> Animation? {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : .easeOut(duration: duration)
    }
}
