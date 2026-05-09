// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "LocationSpoofer",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "LocationSpoofer", targets: ["LocationSpoofer"])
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
            name: "LocationSpoofer",
            dependencies: ["PrivateMobileDeviceBridge"],
            path: "LocationSpoofer"
        )
    ],
    swiftLanguageVersions: [.v5]
)
