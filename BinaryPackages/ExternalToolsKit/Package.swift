// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "ExternalToolsKit",
    platforms: [.macOS(.v27)],
    products: [.library(name: "ExternalToolsKit", targets: ["ExternalToolsKitDependencies"])],
    dependencies: [.package(path: "../LogKit")],
    targets: [
        .binaryTarget(name: "ExternalToolsKit", url: "https://github.com/senatov/MiMiNavigator/releases/download/kits-a59acfcc36eca983/ExternalToolsKit.xcframework.zip", checksum: "5a7233068df31debf365fe0e87e42a0c829e5f4831d60b692a9af5cc752c447a"),
        .target(name: "ExternalToolsKitDependencies", dependencies: ["ExternalToolsKit", .product(name: "LogKit", package: "LogKit")])
    ]
)
