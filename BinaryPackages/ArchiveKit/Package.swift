// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "ArchiveKit",
    platforms: [.macOS(.v27)],
    products: [.library(name: "ArchiveKit", targets: ["ArchiveKitDependencies"])],
    dependencies: [.package(path: "../LogKit"), .package(path: "../FileModelKit")],
    targets: [
        .binaryTarget(name: "ArchiveKit", url: "https://github.com/senatov/MiMiNavigator/releases/download/kits-2b95bcf6e1432039/ArchiveKit.xcframework.zip", checksum: "42b0abfe894a928ccc61ffe510c09ed0d95857d814213b77ae35826e60ea3603"),
        .target(name: "ArchiveKitDependencies", dependencies: ["ArchiveKit", .product(name: "LogKit", package: "LogKit"), .product(name: "FileModelKit", package: "FileModelKit")])
    ]
)
