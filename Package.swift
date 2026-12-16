// swift-tools-version:5.9
// This package only exists so the route logic in iHike/Core can be unit-tested
// with `swift test` (on a Mac or on Linux). The iOS app itself is built from
// iHike.xcodeproj, which compiles the same files directly.
import PackageDescription

let package = Package(
    name: "HikeCore",
    platforms: [.macOS(.v13), .iOS(.v17)],
    targets: [
        .target(name: "HikeCore", path: "iHike/Core"),
        .testTarget(name: "HikeCoreTests", dependencies: ["HikeCore"], path: "Tests/HikeCoreTests"),
    ]
)
