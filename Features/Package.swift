// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "Features",
    platforms: [.iOS(.v26)],
    products: [
        .library(
            name: "Features",
            targets: ["Features"]
        ),
    ],
    dependencies: [
        .package(
            url: "https://github.com/pointfreeco/swift-composable-architecture",
            exact: "1.26.0",
            traits: ["ComposableArchitecture2Deprecations"]
        ),
    ],
    targets: [
        .target(
            name: "Features",
            dependencies: [.tca],
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "FeaturesTests",
            dependencies: ["Features", .tca]
        ),
    ]
)

extension Target.Dependency {
    static let tca = Self.product(name: "ComposableArchitecture", package: "swift-composable-architecture")
}
