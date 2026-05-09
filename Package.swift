// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "Teleport",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "Teleport", targets: ["Teleport"])
    ],
    targets: [
        .target(
            name: "PrivateMobileDeviceBridge",
            path: "PrivateMobileDeviceBridge",
            publicHeadersPath: "include",
            linkerSettings: [
                .unsafeFlags([
                    "-F/System/Library/PrivateFrameworks",
                    "-F/Library/Apple/System/Library/PrivateFrameworks",
                    "-framework", "MobileDevice"
                ])
            ]
        ),
        .executableTarget(
            name: "Teleport",
            dependencies: ["PrivateMobileDeviceBridge"],
            path: "Teleport"
        )
    ],
    swiftLanguageVersions: [.v5]
)
