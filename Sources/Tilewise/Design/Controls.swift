import AppKit
import SwiftUI

// Tilewise's shared components in the Macloving main-window profile. Native controls everywhere; these only
// arrange them: the window material, the top bar and its capsule groups, grouped cards, setting rows,
// key caps and status lines. One owner per inset, so screens never invent their own padding.

/// Whether the person moves between controls with the keyboard (Keyboard navigation in System Settings).
/// Like macOS itself, Tilewise draws focus rings on non-text controls only then.
@MainActor
enum KeyboardNavigation {
    static var isOn: Bool { NSApp?.isFullKeyboardAccessEnabled ?? false }
}

// MARK: - Glass

/// Liquid Glass for the top bar controls, the selected sidebar row and the sidebar card. Offscreen snapshot
/// rendering (`cacheDisplay`) can't draw glass and drops whole layers around it, so the Debug-only
/// `--offscreen-shots` turns it into a plain fill to check layout; real windows always use glass.
@MainActor
enum Glass {
    static var isEnabled = true
}

extension View {
    @ViewBuilder
    func glass<S: Shape>(in shape: S, interactive: Bool = false, fallback: Color) -> some View {
        if Glass.isEnabled {
            glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
        } else {
            background(fallback, in: shape)
        }
    }

    /// A screen's single main action: glass prominent, as a capsule.
    @ViewBuilder
    func mainActionStyle() -> some View {
        if Glass.isEnabled {
            buttonStyle(.glassProminent).buttonBorderShape(.capsule).controlSize(.large)
        } else {
            buttonStyle(.borderedProminent).buttonBorderShape(.capsule).controlSize(.large)
        }
    }

    /// Only the controls in a top bar are glass, grouped so neighbouring capsules blend as one bar.
    @ViewBuilder
    func barGlassContainer() -> some View {
        if Glass.isEnabled { GlassEffectContainer(spacing: Metrics.barSpacing) { self } } else { self }
    }
}

// MARK: - Window

/// The translucent surface behind the sidebar and the container's margins.
struct WindowMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .sidebar
        view.blendingMode = .behindWindow
        view.state = .followsWindowActiveState
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

// MARK: - Top bar

/// The first thing inside each screen's container: the title and a line under it, then the screen's controls.
struct TopBar<Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: Metrics.barSpacing) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).tw(.bodyStrong).foregroundStyle(Palette.primary).lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(subtitle).tw(.caption).foregroundStyle(Palette.secondary).lineLimit(1).truncationMode(.middle)
                }
            }
            .layoutPriority(1)
            Spacer(minLength: Space.s)
            HStack(spacing: Metrics.barSpacing) { trailing }
                .barGlassContainer()
        }
        .padding(.horizontal, Metrics.barPadding)
        .padding(.top, Metrics.barPadding)
        .padding(.bottom, Metrics.barBottom)
        .frame(maxWidth: .infinity)
        .frame(minHeight: Metrics.barControlHeight + Metrics.barPadding + Metrics.barBottom)
        // The bar is the window's top edge inside the container: dragging its empty space moves the window,
        // as a title bar would. Its controls keep their own clicks.
        .contentShape(Rectangle())
        .gesture(WindowDragGesture())
        .allowsWindowActivationEvents(true)
    }
}

/// Related top bar controls in one glass capsule.
struct BarGroup<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: 0) { content }
            .padding(.horizontal, 3)
            .frame(height: Metrics.barControlHeight)
            .glass(in: Capsule(), interactive: true, fallback: Palette.field)
    }
}

/// A button inside a `BarGroup`: a capsule hover, the label at medium weight.
struct BarButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        BarButtonBody(configuration: configuration)
    }
}

private struct BarButtonBody: View {
    let configuration: ButtonStyle.Configuration
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    var body: some View {
        configuration.label
            .font(.body.weight(.medium))
            .padding(.horizontal, Space.s + 2)
            .frame(minWidth: 32, minHeight: Metrics.barControlHeight - 6)
            .opacity(isEnabled ? 1 : 0.35)
            .background((hovering || configuration.isPressed) && isEnabled ? Palette.hover : .clear, in: Capsule())
            .contentShape(Capsule())
            .onHover { hovering = $0 }
    }
}

// MARK: - Cards and rows

/// A titled group of settings rows on a flat card.
struct SettingsGroup<Content: View>: View {
    var title: String? = nil
    var footer: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            if let title {
                Text(title).tw(.sectionHeading).foregroundStyle(Palette.secondary)
                    .padding(.leading, Space.xs)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(alignment: .leading, spacing: 0) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.card, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            if let footer {
                Text(footer).tw(.caption).foregroundStyle(Palette.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, Space.xs)
            }
        }
    }
}

/// The line between two rows of a card, inset from the leading edge like a native grouped form.
struct RowDivider: View {
    var body: some View {
        Divider().padding(.leading, Metrics.cardPadding)
    }
}

/// A labelled setting: title and explanation on the leading side, the control on the trailing side.
struct SettingRow<Control: View>: View {
    let title: String
    var detail: String? = nil
    @ViewBuilder var control: Control

    var body: some View {
        HStack(alignment: .center, spacing: Space.l) {
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(title).tw(.body).foregroundStyle(Palette.primary)
                if let detail {
                    Text(detail).tw(.caption).foregroundStyle(Palette.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            control
        }
        .padding(.horizontal, Metrics.cardPadding)
        .padding(.vertical, Space.s + 2)
        .frame(minHeight: Metrics.rowHeight)
    }
}

// MARK: - Small pieces

/// A small status line: a symbol and a short phrase in a status colour.
struct StatusLine: View {
    enum Tone { case good, attention, neutral }
    let tone: Tone
    let text: String

    var body: some View {
        Label {
            Text(text).tw(.label)
        } icon: {
            Image(systemName: tone == .good ? "checkmark.circle.fill" : (tone == .attention ? "exclamationmark.triangle.fill" : "circle.fill"))
        }
        .foregroundStyle(color)
        .accessibilityElement(children: .combine)
    }

    private var color: Color {
        switch tone {
        case .good: Palette.good
        case .attention: Palette.warning
        case .neutral: Palette.secondary
        }
    }
}

/// A shortcut drawn as key caps.
struct KeyCaps: View {
    let caps: [String]
    var muted = false

    var body: some View {
        HStack(spacing: Space.xxs) {
            ForEach(Array(caps.enumerated()), id: \.offset) { _, cap in
                Text(cap)
                    .tw(.key)
                    .foregroundStyle(muted ? Palette.secondary : Palette.primary)
                    .padding(.horizontal, cap.count > 1 ? Space.xs + 1 : 0)
                    .frame(minWidth: 20, minHeight: 20)
                    .background(Palette.container, in: RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                            .strokeBorder(Palette.separator, lineWidth: Line.hairline)
                    )
            }
        }
        .accessibilityHidden(true)
    }
}

/// A borderless button holding one symbol (add, remove, clear), with a tooltip and an accessible name.
struct GlyphButton: View {
    let glyph: Glyph
    let label: String
    var help: String? = nil
    var tint: Color = Palette.secondary
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            GlyphView(glyph: glyph, size: 13)
                .foregroundStyle(tint)
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .help(help ?? label)
        .accessibilityLabel(label)
    }
}
