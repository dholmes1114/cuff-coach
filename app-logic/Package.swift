// swift-tools-version: 6.0
// The app's plain logic, kept apart from the camera so it can be tested on the Mac with `swift test`.
import PackageDescription

let package = Package(
    name: "CuffCoachCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "CuffCoachCore", targets: ["CuffCoachCore"])],
    targets: [
        .target(name: "CuffCoachCore"),
        .testTarget(name: "CuffCoachCoreTests", dependencies: ["CuffCoachCore"]),
    ]
)
