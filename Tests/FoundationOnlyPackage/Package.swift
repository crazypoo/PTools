// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PToolsFoundationOnlyValidation",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(path: "../..")
    ],
    targets: [
        .testTarget(
            name: "FoundationOnlyValidationTests",
            dependencies: [
                .product(name: "PToolsCore", package: "ptools"),
                .product(name: "PToolsDate", package: "ptools"),
                .product(name: "PToolsLogging", package: "ptools"),
                .product(name: "PToolsModelCore", package: "ptools"),
                .product(name: "PToolsNetworkCore", package: "ptools"),
                .product(name: "PToolsNetworkModelCore", package: "ptools"),
                .product(name: "PToolsVariantCore", package: "ptools")
            ],
            path: "Tests/FoundationOnlyValidationTests"
        )
    ]
)
