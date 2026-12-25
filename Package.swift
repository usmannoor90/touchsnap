// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Tapwise",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "TapwiseCore"),
        .executableTarget(name: "Tapwise", dependencies: ["TapwiseCore"]),
        // Finder Sync extension, bundled into Tapwise.app/Contents/PlugIns by scripts/build-app.sh.
        .executableTarget(
            name: "TapwiseFinder", dependencies: ["TapwiseCore"],
            swiftSettings: [.unsafeFlags(["-application-extension"])],
            linkerSettings: [.unsafeFlags(["-Xlinker", "-e", "-Xlinker", "_NSExtensionMain"]), .linkedFramework("FinderSync")]),
        // Explicit path: with the Command Line Tools, the default path loses the Testing macro plugin.
        .testTarget(name: "TapwiseCoreTests", dependencies: ["TapwiseCore", "Tapwise"], path: "Tests/TapwiseCoreTests"),
    ]
)
