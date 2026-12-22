// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Brinkpad",
    platforms: [.macOS(.v14)],
    targets: [
        // Pure logic: no AppKit, no hardware, fully unit tested.
        .target(name: "BrinkpadCore"),
        .testTarget(name: "BrinkpadCoreTests", dependencies: ["BrinkpadCore"]),
    ]
)
