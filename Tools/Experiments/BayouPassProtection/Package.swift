// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "BayouPassProtection",
    platforms: [.macOS(.v13)],
    dependencies: [.package(name: "PersonnelCore", path: "../../..")],
    targets: [.executableTarget(
        name: "BayouPassProtection",
        dependencies: [.product(name: "PersonnelCore", package: "PersonnelCore")],
        path: ".",
        exclude: ["README.md", "fixtures.ndjson"],
        sources: ["main.swift"]
    )]
)
