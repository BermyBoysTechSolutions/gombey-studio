// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "GombeyStudio",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "GombeyStudioCore", targets: ["GombeyStudioCore"])
    ],
    targets: [
        .target(
            name: "GombeyStudioCore",
            path: "Sources",
            exclude: ["App", "Views", "ViewModels"],
            sources: [
                "Models/StudioModels.swift",
                "Services/StudioPaths.swift",
                "Services/MFluxRunner.swift"
            ]
        ),
        .testTarget(
            name: "GombeyStudioTests",
            dependencies: ["GombeyStudioCore"],
            path: "Tests/GombeyStudioTests"
        )
    ]
)
