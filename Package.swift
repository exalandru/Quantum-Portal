// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "QuantumPortal",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(path: "../QuantumKit"),
    ],
    targets: [
        // Pure logic: apps.json, library join, store host, installed-app detection. Unit-tested.
        .target(
            name: "PortalCore",
            dependencies: [
                .product(name: "QuantumStore", package: "QuantumKit"),
                .product(name: "QuantumModels", package: "QuantumKit"),   // model operations, license content, HF token, store accounting
                .product(name: "QuantumUpdates", package: "QuantumKit"),  // Portal's own "update available" notice (no self-install)
            ],
            resources: [.copy("Resources/apps.json")]   // copy of releases/apps.json (`make sync`, checked by a test)
        ),
        .executableTarget(
            name: "QuantumPortal",
            dependencies: [
                "PortalCore",
                .product(name: "QuantumStore", package: "QuantumKit"),
                .product(name: "QuantumUI", package: "QuantumKit"),
                .product(name: "QuantumModels", package: "QuantumKit"),   // suite app icons live there
                .product(name: "QuantumUpdates", package: "QuantumKit"),
            ]
        ),
        // Real-network acceptance (P2), run by hand: `swift run -c release PortalIntegration <step>`. Not a test target,
        // so `make test` never touches the network.
        .executableTarget(
            name: "PortalIntegration",
            dependencies: ["PortalCore", .product(name: "QuantumStore", package: "QuantumKit"), .product(name: "QuantumModels", package: "QuantumKit")]
        ),
        .testTarget(
            name: "PortalCoreTests",
            dependencies: [
                "PortalCore",
                .product(name: "QuantumStore", package: "QuantumKit"),
                .product(name: "QuantumModels", package: "QuantumKit"),
                .product(name: "QuantumUpdates", package: "QuantumKit"),
            ],
            exclude: ["Fixtures"]   // real GitHub payloads, read by path in the tests
        ),
    ],
    swiftLanguageModes: [.v6]
)
