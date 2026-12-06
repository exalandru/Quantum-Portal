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
            dependencies: [.product(name: "QuantumStore", package: "QuantumKit")],
            resources: [.copy("Resources/apps.json")]   // copy of releases/apps.json (`make sync`, checked by a test)
        ),
        .executableTarget(
            name: "QuantumPortal",
            dependencies: [
                "PortalCore",
                .product(name: "QuantumStore", package: "QuantumKit"),
                .product(name: "QuantumUI", package: "QuantumKit"),
            ],
            resources: [.copy("Resources/img")]
        ),
        .testTarget(
            name: "PortalCoreTests",
            dependencies: [
                "PortalCore",
                .product(name: "QuantumStore", package: "QuantumKit"),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)
