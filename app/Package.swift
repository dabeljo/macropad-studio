// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacroPadStudio",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "MacroPadStudio", targets: ["MacroPadStudio"]),
        .executable(name: "macropad-learn", targets: ["Learn"]),
        .library(name: "MacroPadKit", targets: ["MacroPadKit"]),
    ],
    targets: [
        // libusb from Homebrew, exposed to Swift as a system module.
        .systemLibrary(name: "CUSB", path: "Sources/CUSB"),
        .target(
            name: "MacroPadKit",
            dependencies: ["CUSB"],
            linkerSettings: [.unsafeFlags(["-L/opt/homebrew/lib"])]
        ),
        .executableTarget(name: "MacroPadStudio", dependencies: ["MacroPadKit"]),
        .executableTarget(
            name: "Learn",
            dependencies: ["MacroPadKit"],
            path: "Sources/Learn",
            linkerSettings: [.unsafeFlags(["-L/opt/homebrew/lib"])]
        ),
        .testTarget(name: "MacroPadKitTests", dependencies: ["MacroPadKit"]),
        .testTarget(name: "MacroPadStudioTests", dependencies: ["MacroPadStudio", "MacroPadKit"]),
    ]
)
