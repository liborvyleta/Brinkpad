// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Brinkpad",
    platforms: [.macOS(.v14)],
    targets: [
        // Struct layout of Apple's private multitouch frames.
        .target(name: "CMultitouch"),
        // Pure logic: no AppKit, no hardware, fully unit tested.
        .target(name: "BrinkpadCore"),
        .executableTarget(name: "Brinkpad", dependencies: ["BrinkpadCore", "CMultitouch"]),
        .testTarget(name: "BrinkpadCoreTests", dependencies: ["BrinkpadCore"]),
    ]
)
