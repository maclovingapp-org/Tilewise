// swift-tools-version: 6.2
import PackageDescription

// The Tilewise app itself is built by Tilewise.xcodeproj (generated from project.yml), which uses
// TilewiseCore from this package. Layering:
//
//   TilewiseCore      Every decision that can be made without touching a real window: coordinate
//                     conversion, layouts and gaps, size cycling, drag snap regions, zones, shortcut
//                     validation, restore records, settings and their file format. Foundation and
//                     CoreGraphics only, fully unit tested with Swift Testing.
//   Sources/Tilewise  The menu bar app (Xcode target): Accessibility, Carbon hot keys, the drag
//                     monitor, the preview overlay, and the settings and zone editor window.
//   TilewiseFixture   A harmless local app whose windows have a minimum size, resize in steps or
//                     refuse to resize, used only for QA of the window mover.
let package = Package(
    name: "Tilewise",
    platforms: [.macOS("26.0")],
    products: [
        .library(name: "TilewiseCore", targets: ["TilewiseCore"]),
        .executable(name: "TilewiseFixture", targets: ["TilewiseFixture"]),
        .executable(name: "TilewiseQA", targets: ["TilewiseQA"]),
    ],
    targets: [
        .target(
            name: "TilewiseCore",
            swiftSettings: [.enableUpcomingFeature("ExistentialAny")]
        ),
        .executableTarget(
            name: "TilewiseFixture",
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .executableTarget(
            name: "TilewiseQA",
            dependencies: ["TilewiseCore"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(
            name: "TilewiseCoreTests",
            dependencies: ["TilewiseCore"]
        ),
    ]
)
