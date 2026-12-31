// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "RenameKit",
    platforms: [.macOS(.v27)],
    products: [.library(name: "RenameKit", targets: ["RenameKitDependencies"])],
    dependencies: [.package(path: "../LogKit")],
    targets: [
        .binaryTarget(name: "RenameKit", url: "https://github.com/senatov/MiMiNavigator/releases/download/kits-6a624af76951ff56/RenameKit.xcframework.zip", checksum: "5f3ae1ec1ae8076becc91f4b266b91bc0a009a4c5f9c8ad700aca293a1969014"),
        .target(name: "RenameKitDependencies", dependencies: ["RenameKit", .product(name: "LogKit", package: "LogKit")])
    ]
)
