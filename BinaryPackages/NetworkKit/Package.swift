// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "NetworkKit",
    platforms: [.macOS(.v27)],
    products: [.library(name: "NetworkKit", targets: ["NetworkKitDependencies"])],
    dependencies: [.package(path: "../LogKit")],
    targets: [
        .binaryTarget(name: "NetworkKit", url: "https://github.com/senatov/MiMiNavigator/releases/download/kits-4c106900343aadde/NetworkKit.xcframework.zip", checksum: "94b3b62365a62fd09692ac3c43dca2ff59f81472bb9d29a66a7ebade843efe0c"),
        .target(name: "NetworkKitDependencies", dependencies: ["NetworkKit", .product(name: "LogKit", package: "LogKit")])
    ]
)
