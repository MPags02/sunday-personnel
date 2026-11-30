// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "FieldGoalBlocks",
    platforms: [.macOS(.v13)],
    dependencies: [.package(name: "SundayPersonnel", path: "../../..")],
    targets: [
        .executableTarget(
            name: "FieldGoalBlocks",
            dependencies: [.product(name: "PersonnelCore", package: "SundayPersonnel")],
            path: ".",
            exclude: ["README.md", "nfl_field_goals.py"],
            sources: ["main.swift"]
        )
    ]
)
