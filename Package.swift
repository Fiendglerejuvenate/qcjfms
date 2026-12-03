// swift-tools-version: 6.1

import PackageDescription

let package = Package(
    name: "Wealth",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .executable(name: "Wealth", targets: ["Wealth"]),
    ],
    targets: [
        .executableTarget(
            name: "Wealth",
            path: "Sources/Wealth"
        ),
        .testTarget(
            name: "WealthTests",
            dependencies: ["Wealth"],
            path: "Sources/WealthTests"
        ),
    ]
)
