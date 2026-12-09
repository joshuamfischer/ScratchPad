// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ScratchPad",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "ScratchPad", targets: ["ScratchPad"])
    ],
    targets: [
        .executableTarget(
            name: "ScratchPad",
            path: "Sources/ScratchPad",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Carbon"),
                .linkedFramework("Speech"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("Security"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("UniformTypeIdentifiers")
            ]
        )
    ]
)
