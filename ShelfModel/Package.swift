// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ShelfModel",
    platforms: [.macOS(.v14)],
    products: [.library(name: "ShelfModel", targets: ["ShelfModel"])],
    targets: [
        .target(name: "ShelfModel"),
        .testTarget(name: "ShelfModelTests", dependencies: ["ShelfModel"]),
    ]
)
