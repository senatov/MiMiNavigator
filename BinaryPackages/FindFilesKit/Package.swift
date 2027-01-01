// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "FindFilesKit",
    platforms: [.macOS(.v27)],
    products: [.library(name: "FindFilesKit", targets: ["FindFilesKitDependencies"])],
    dependencies: [.package(path: "../LogKit"), .package(path: "../FileModelKit"), .package(path: "../ExternalToolsKit")],
    targets: [
        .binaryTarget(name: "FindFilesKit", url: "https://github.com/senatov/MiMiNavigator/releases/download/kits-9b860c1d5948d613/FindFilesKit.xcframework.zip", checksum: "28e657daa81c680c9a3fd5e405f68521eb0fa64230e174e7e365cbb505fd4ce3"),
        .target(name: "FindFilesKitDependencies", dependencies: ["FindFilesKit", .product(name: "LogKit", package: "LogKit"), .product(name: "FileModelKit", package: "FileModelKit"), .product(name: "ExternalToolsKit", package: "ExternalToolsKit")])
    ]
)
