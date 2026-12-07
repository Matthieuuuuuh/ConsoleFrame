// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ConsoleFrame",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "ConsoleFrame",
            path: "Sources/ConsoleFrame",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("Carbon"),
                .linkedFramework("CoreMedia"),
                .linkedFramework("ScreenCaptureKit"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("UniformTypeIdentifiers"),
            ]
        ),
        .testTarget(
            name: "ConsoleFrameTests",
            dependencies: ["ConsoleFrame"],
            path: "Tests/ConsoleFrameTests"
        ),
    ]
)
