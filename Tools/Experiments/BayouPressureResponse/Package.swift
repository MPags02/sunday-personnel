// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "BayouPressureResponse", platforms: [.macOS(.v13)],
    dependencies: [.package(name: "PersonnelCore", path: "../../..")],
    targets: [.executableTarget(name: "BayouPressureResponse",
        dependencies: [.product(name: "PersonnelCore", package: "PersonnelCore")],
        path: ".", exclude: ["README.md", "nfl_movement.py", "same_calls.py", "same_calls.swift.txt"], sources: ["main.swift"])])
