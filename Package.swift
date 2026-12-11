// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "FieldCheck",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [.library(name: "FieldCheckCore", targets: ["FieldCheckCore"])],
    targets: [
        .target(name: "FieldCheckCore"),
        .testTarget(name: "FieldCheckCoreTests", dependencies: ["FieldCheckCore"])
    ]
)
