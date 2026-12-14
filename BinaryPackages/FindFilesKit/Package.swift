// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "FindFilesKit",
    platforms: [.macOS(.v27)],
    products: [.library(name: "FindFilesKit", targets: ["FindFilesKitDependencies"])],
    dependencies: [.package(path: "../LogKit"), .package(path: "../FileModelKit"), .package(path: "../ExternalToolsKit")],
    targets: [
        .binaryTarget(name: "FindFilesKit", url: "https://github.com/senatov/MiMiNavigator/releases/download/kits-b5d8f8c4ef6b6b41/FindFilesKit.xcframework.zip", checksum: "5a2e9ef4ae6b2b636b321ac54acd6f8257e89b9ce60a42c788a52c24bdc4cfe6"),
        .target(name: "FindFilesKitDependencies", dependencies: ["FindFilesKit", .product(name: "LogKit", package: "LogKit"), .product(name: "FileModelKit", package: "FileModelKit"), .product(name: "ExternalToolsKit", package: "ExternalToolsKit")])
    ]
)
