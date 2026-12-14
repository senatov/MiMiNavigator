// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "ExternalToolsKit",
    platforms: [.macOS(.v27)],
    products: [.library(name: "ExternalToolsKit", targets: ["ExternalToolsKitDependencies"])],
    dependencies: [.package(path: "../LogKit")],
    targets: [
        .binaryTarget(name: "ExternalToolsKit", url: "https://github.com/senatov/MiMiNavigator/releases/download/kits-b5d8f8c4ef6b6b41/ExternalToolsKit.xcframework.zip", checksum: "068772b2ce7102741cdde915dc752d5a914aecdeadfb33690f2d795316db8c01"),
        .target(name: "ExternalToolsKitDependencies", dependencies: ["ExternalToolsKit", .product(name: "LogKit", package: "LogKit")])
    ]
)
