// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "MaterialDesign",
    platforms: [.iOS(.v18), .macOS(.v26)],
    products: [
        .library(name: "MaterialDesign", targets: ["MaterialDesign"])
    ],
    targets: [
        .target(name: "MaterialDesign"),
        .testTarget(name: "MaterialDesignTests", dependencies: ["MaterialDesign"])
    ],
    swiftLanguageModes: [.v6]
)
