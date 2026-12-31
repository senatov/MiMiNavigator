// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "CacheKit",
    platforms: [.macOS(.v27)],
    products: [.library(name: "CacheKit", targets: ["CacheKitDependencies"])],
    dependencies: [.package(url: "https://github.com/groue/GRDB.swift.git", exact: "7.11.1")],
    targets: [
        .binaryTarget(name: "CacheKit", url: "https://github.com/senatov/MiMiNavigator/releases/download/kits-6a624af76951ff56/CacheKit.xcframework.zip", checksum: "0077cf74f9849dc7449165f19cd7b1967117fa63e8572cf64f78ee7c1c6f60ee"),
        .target(name: "CacheKitDependencies", dependencies: ["CacheKit", .product(name: "GRDB", package: "GRDB.swift")])
    ]
)
