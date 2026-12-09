// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "PangyiCore",
    platforms: [.iOS(.v17), .macOS(.v12)],
    products: [.library(name: "PangyiCore", targets: ["PangyiCore"])],
    targets: [
        .target(name: "PangyiCore"),
        .testTarget(name: "PangyiCoreTests", dependencies: ["PangyiCore"])
    ]
)
