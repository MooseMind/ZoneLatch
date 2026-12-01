// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "ZoneLatch",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(name: "ZoneLatchCore", targets: ["ZoneLatchCore"]),
        .executable(name: "ZoneLatch", targets: ["ZoneLatch"])
    ],
    targets: [
        .target(
            name: "ZoneLatchCore",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("Carbon"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("ServiceManagement")
            ]
        ),
        .executableTarget(
            name: "ZoneLatch",
            dependencies: ["ZoneLatchCore"]
        ),
        .testTarget(
            name: "ZoneLatchTests",
            dependencies: ["ZoneLatchCore"]
        )
    ]
)
