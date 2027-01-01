// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "CacheKit",
    platforms: [.macOS(.v27)],
    products: [.library(name: "CacheKit", targets: ["CacheKitDependencies"])],
    dependencies: [.package(url: "https://github.com/groue/GRDB.swift.git", exact: "7.11.1")],
    targets: [
        .binaryTarget(name: "CacheKit", url: "https://github.com/senatov/MiMiNavigator/releases/download/kits-9b860c1d5948d613/CacheKit.xcframework.zip", checksum: "75b9c43304973eaaad91cb2e2233a942a5cb1b90a6c695faed0d2c81f6ee751f"),
        .target(name: "CacheKitDependencies", dependencies: ["CacheKit", .product(name: "GRDB", package: "GRDB.swift")])
    ]
)
