// swift-tools-version: 6.2
import PackageDescription
let package = Package(
    name: "Liftlet",
    platforms: [.macOS(.v15)],
    dependencies: [.package(url: "https://github.com/mrkai77/Subsurface.git", revision: "60fdb408562e21d39cf3b0693a85832e49e7c79b")],
    targets: [
        .target(name: "SwipeCore"),
        .executableTarget(name: "Liftlet", dependencies: ["SwipeCore", "Subsurface"]),
        .testTarget(name: "RecoveryTests", dependencies: ["Liftlet"]),
        .testTarget(name: "SwipeCoreTests", dependencies: ["SwipeCore"])
    ])
