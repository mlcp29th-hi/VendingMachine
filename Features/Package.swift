// swift-tools-version: 6.2

// Features 套件：app 的所有畫面和邏輯都放在這裡，方便不開 app 就能跑單元測試。
// 唯一的相依套件是 The Composable Architecture（TCA）。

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
    /// TCA 的 ComposableArchitecture 模組。
    static let tca = Self.product(name: "ComposableArchitecture", package: "swift-composable-architecture")
}
