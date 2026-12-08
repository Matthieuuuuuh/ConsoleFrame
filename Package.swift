// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "PokePad",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "PokePad",
            path: "Sources/PokePad",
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
            name: "PokePadTests",
            dependencies: ["PokePad"],
            path: "Tests/PokePadTests"
        ),
    ]
)
