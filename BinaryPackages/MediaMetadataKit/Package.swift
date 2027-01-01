// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "MediaMetadataKit",
    platforms: [.macOS(.v27)],
    products: [.library(name: "MediaMetadataKit", targets: ["MediaMetadataKitDependencies"])],
    dependencies: [.package(path: "../LogKit")],
    targets: [
        .binaryTarget(name: "MediaMetadataKit", url: "https://github.com/senatov/MiMiNavigator/releases/download/kits-9b860c1d5948d613/MediaMetadataKit.xcframework.zip", checksum: "fc1295a2d38bafde94fcc81c7102e6898aa7ab1f1ab3ace1669078f5774c7be8"),
        .target(name: "MediaMetadataKitDependencies", dependencies: ["MediaMetadataKit", .product(name: "LogKit", package: "LogKit")])
    ]
)
