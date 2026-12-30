// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "FileModelKit",
    platforms: [.macOS(.v27)],
    products: [.library(name: "FileModelKit", targets: ["FileModelKitDependencies"])],
    dependencies: [.package(path: "../LogKit")],
    targets: [
        .binaryTarget(name: "FileModelKit", url: "https://github.com/senatov/MiMiNavigator/releases/download/kits-d92a129e9c6c3df8/FileModelKit.xcframework.zip", checksum: "32d4e23b4a4cf824bc91224fa9167d7875a4d5239f05f914e1ca96c892479ea0"),
        .target(name: "FileModelKitDependencies", dependencies: ["FileModelKit", .product(name: "LogKit", package: "LogKit")])
    ]
)
