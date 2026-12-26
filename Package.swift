// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SwiftMos",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "SwiftMosCore", targets: ["SwiftMosCore"]),
        .executable(name: "SwiftMos", targets: ["SwiftMos"]),
    ],
    targets: [
        .target(name: "SwiftMosCore"),
        .executableTarget(name: "SwiftMos", dependencies: ["SwiftMosCore"]),
        .testTarget(name: "SwiftMosCoreTests", dependencies: ["SwiftMosCore"]),
    ]
)
