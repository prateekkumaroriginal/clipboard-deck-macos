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
        .executableTarget(
            name: "ClipboardDeck",
            path: "Sources/ClipboardDeck"
        ),
        .testTarget(
            name: "ClipboardDeckTests",
            dependencies: ["ClipboardDeck"],
            path: "Tests/ClipboardDeckTests"
        ),
    ]
)
