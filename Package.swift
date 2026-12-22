// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "ClipboardDeck",
    platforms: [
        .macOS(.v13),
    ],
    products: [
        .executable(name: "ClipboardDeck", targets: ["ClipboardDeck"]),
    ],
    targets: [
        // Platform-independent history, search, and shortcut rules.
        .target(
            name: "ClipboardDeckCore",
            path: "Sources/ClipboardDeckCore"
        ),
        .executableTarget(
            name: "ClipboardDeck",
            dependencies: ["ClipboardDeckCore"],
            path: "Sources/ClipboardDeck"
        ),
        // Self-contained checks that run with only the Command Line Tools,
        // which ship neither XCTest nor swift-testing.
        .executableTarget(
            name: "ClipboardDeckChecks",
            dependencies: ["ClipboardDeckCore"],
            path: "Sources/ClipboardDeckChecks"
        ),
    ]
)
