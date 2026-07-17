// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "Mneme",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Mneme", targets: ["Mneme"])
    ],
    targets: [
        .executableTarget(
            name: "Mneme",
            path: "src/Mneme",
            exclude: [
                "Resources",
                "Supporting",
                "Data/Repositories",
                "Features/Review/README.md",
                "Shared/Extensions"
            ]
        ),
        .testTarget(
            name: "MnemeTests",
            dependencies: ["Mneme"],
            path: "tests/MnemeTests"
        )
    ]
)
