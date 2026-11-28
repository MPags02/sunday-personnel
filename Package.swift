// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "PersonnelCore",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [.library(name: "PersonnelCore", targets: ["PersonnelCore"])],
    targets: [
        .target(name: "PersonnelCore"),
        .testTarget(name: "PersonnelCoreTests", dependencies: ["PersonnelCore"])
    ]
)
