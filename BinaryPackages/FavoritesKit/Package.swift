// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "FavoritesKit",
    platforms: [.macOS(.v27)],
    products: [.library(name: "FavoritesKit", targets: ["FavoritesKitDependencies"])],
    dependencies: [.package(path: "../LogKit"), .package(path: "../FileModelKit")],
    targets: [
        .binaryTarget(name: "FavoritesKit", url: "https://github.com/senatov/MiMiNavigator/releases/download/kits-6a624af76951ff56/FavoritesKit.xcframework.zip", checksum: "423ac7738b29db3f87f13901bee4ce7ff8ee06c1ac2e75f411579990417fc110"),
        .target(name: "FavoritesKitDependencies", dependencies: ["FavoritesKit", .product(name: "LogKit", package: "LogKit"), .product(name: "FileModelKit", package: "FileModelKit")])
    ]
)
