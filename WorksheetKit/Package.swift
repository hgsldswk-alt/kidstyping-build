// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "WorksheetKit",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [.library(name: "WorksheetKit", targets: ["WorksheetKit"])],
    targets: [
        .target(name: "WorksheetKit", resources: [.process("Art")]),
        .testTarget(name: "WorksheetKitTests", dependencies: ["WorksheetKit"])
    ]
)
