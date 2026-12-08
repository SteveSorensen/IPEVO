// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "IPEVOScanner",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "IPEVOScannerCore",
            targets: ["IPEVOScannerCore"]
        ),
        .executable(
            name: "IPEVOScanner",
            targets: ["IPEVOScanner"]
        )
    ],
    targets: [
        .target(
            name: "IPEVOScannerCore",
            path: "Sources/IPEVOScanner",
            linkerSettings: [
                .linkedFramework("AVFoundation"),
                .linkedFramework("Vision"),
                .linkedFramework("CoreImage"),
                .linkedFramework("IOKit"),
                .linkedFramework("AppKit")
            ]
        ),
        .executableTarget(
            name: "IPEVOScanner",
            dependencies: ["IPEVOScannerCore"],
            path: "Sources/IPEVOScannerApp"
        ),
        .testTarget(
            name: "IPEVOScannerTests",
            dependencies: ["IPEVOScannerCore"],
            path: "Tests/IPEVOScannerTests"
        )
    ]
)
