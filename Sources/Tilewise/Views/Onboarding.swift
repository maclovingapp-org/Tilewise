import AppKit
import MaclovingOnboarding
import SwiftUI
import TilewiseCore

/// First-run onboarding on the shared MaclovingOnboarding template, in its native style. Four pages, one job each.
@MainActor
enum TilewiseOnboarding {
    /// The template's native style: the system font, native controls and the person's accent colour,
    /// like Tilewise's own window.
    static var style: OnboardingStyle { .native }

    @OnboardingBuilder
    static func pages(model: AppModel) -> [OnboardingPage] {
        OnboardingPage.welcome(
            title: "Welcome to Tilewise",
            message: "Put any window on a half, a third, a quarter or a zone you draw yourself, with one shortcut or one drag."
        ) {
            CyclingIllustration()
        }
        OnboardingPage.permission(.accessibility(
            reason: "Tilewise moves and resizes other apps’ windows through Accessibility. It reads only where windows are and how big they are."
        ))
        OnboardingPage.shortcut(
            title: "Try a shortcut",
            message: "Press Control, Option and Left Arrow to put the front window on the left half. Press it again for a third, then two thirds.",
            keys: ShortcutBook.defaults[.action(.leftHalf)]?.keyCaps ?? ["⌃", "⌥", "←"],
            note: "Every shortcut can be changed in Tilewise’s settings."
        )
        OnboardingPage.done(
            title: "Tilewise is in the menu bar",
            message: "Drag a window to a screen edge to snap it. Draw your own zones in Settings, then hold Shift while dragging to drop a window on one.",
            finishTitle: "Done"
        ) {
            MenuBarIllustration()
        }
    }
}

/// A screen where a window steps through half, a third and two thirds, like pressing the
/// same shortcut three times. Still with Reduce Motion.
private struct CyclingIllustration: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.4)) { context in
            let step = reduceMotion ? 0 : Int(context.date.timeIntervalSinceReferenceDate / 1.4) % 3
            Canvas { gc, size in
                let screen = CGRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1)
                gc.fill(Path(roundedRect: screen, cornerRadius: 8, style: .continuous), with: .color(Palette.field))
                gc.stroke(Path(roundedRect: screen, cornerRadius: 8, style: .continuous), with: .color(Palette.separator), lineWidth: 1)
                let menu = CGRect(x: screen.minX, y: screen.minY, width: screen.width, height: 8)
                gc.fill(Path(menu), with: .color(Palette.hover))
                let usable = CGRect(x: screen.minX + 6, y: menu.maxY + 6, width: screen.width - 12, height: screen.height - menu.height - 12)
                let fraction = TileAction.cycleFractions[step]
                let window = CGRect(x: usable.minX, y: usable.minY, width: usable.width * fraction - 3, height: usable.height)
                gc.fill(Path(roundedRect: window, cornerRadius: 5, style: .continuous), with: .color(Palette.accent))
                // The other half, outlined: where the next window would go.
                let rest = CGRect(x: window.maxX + 6, y: usable.minY, width: usable.maxX - window.maxX - 6, height: usable.height)
                gc.stroke(Path(rest.insetBy(dx: 0.5, dy: 0.5)), with: .color(Palette.secondary), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
            .overlay(alignment: .bottomTrailing) {
                Text(verbatim: ["1/2", "1/3", "2/3"][step]).tw(.key).foregroundStyle(Palette.secondary).padding(Space.s)
            }
            .animation(Motion.animation(0.25), value: step)
        }
        .frame(width: 260, height: 150)
        .accessibilityLabel("A window filling the left half, then a third, then two thirds of the screen")
    }
}

/// The menu bar with Tilewise's icon, so people know where to find it.
private struct MenuBarIllustration: View {
    var body: some View {
        HStack(spacing: Space.l) {
            Spacer()
            Image(nsImage: MenuBarIcon.image(attention: false)).renderingMode(.template).foregroundStyle(Palette.primary)
                .padding(.horizontal, 5).padding(.vertical, 3)
                .background(Palette.hover, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            Text("Fri 12:00").tw(.measure).foregroundStyle(Palette.secondary)
        }
        .padding(.horizontal, Space.m)
        .frame(width: 260, height: 28)
        .background(Palette.field, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Palette.separator))
        .accessibilityLabel("Tilewise’s icon in the menu bar")
    }
}
