// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "RenameKit",
    platforms: [.macOS(.v27)],
    products: [.library(name: "RenameKit", targets: ["RenameKitDependencies"])],
    dependencies: [.package(path: "../LogKit")],
    targets: [
        .binaryTarget(name: "RenameKit", url: "https://github.com/senatov/MiMiNavigator/releases/download/kits-4c106900343aadde/RenameKit.xcframework.zip", checksum: "66af51306f6acaf5ae481bc69f355ec93735085659100d52446a5628b10bb419"),
        .target(name: "RenameKitDependencies", dependencies: ["RenameKit", .product(name: "LogKit", package: "LogKit")])
    ]
)
