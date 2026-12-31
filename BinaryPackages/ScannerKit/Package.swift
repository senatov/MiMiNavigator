// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "ScannerKit",
    platforms: [.macOS(.v27)],
    products: [.library(name: "ScannerKit", targets: ["ScannerKitDependencies"])],
    dependencies: [.package(path: "../LogKit"), .package(path: "../FileModelKit")],
    targets: [
        .binaryTarget(name: "ScannerKit", url: "https://github.com/senatov/MiMiNavigator/releases/download/kits-d592e3b79dcf5ec3/ScannerKit.xcframework.zip", checksum: "3f8c94bae2e13ee50d894db3e1933847ced834adab35634bce6e50aee59f2384"),
        .target(name: "ScannerKitDependencies", dependencies: ["ScannerKit", .product(name: "LogKit", package: "LogKit"), .product(name: "FileModelKit", package: "FileModelKit")])
    ]
)
