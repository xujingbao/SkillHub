// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "SkillHub",
    platforms: [
        .macOS(.v14)
    ],
    targets: [
        .target(
            name: "SkillHubCore",
            path: "Sources",
            exclude: ["SkillHubApp.swift"]
        ),
        .testTarget(
            name: "SkillHubTests",
            dependencies: ["SkillHubCore"],
            path: "Tests/SkillHubTests"
        )
    ]
)
