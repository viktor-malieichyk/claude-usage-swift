// swift-tools-version: 5.9
import PackageDescription
import Foundation

let sdkRoot = ProcessInfo.processInfo.environment["SDKROOT"]
    ?? "/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk"

let package = Package(
    name: "ClaudeUsage",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "ClaudeUsage",
            path: "Sources/ClaudeUsage",
            swiftSettings: [
                // Expose CommonCrypto (PBKDF2, AES) which lives under the SDK sysroot
                .unsafeFlags(["-Xcc", "-I\(sdkRoot)/usr/include"]),
            ],
            linkerSettings: [
                .linkedFramework("Security"),
                .linkedLibrary("sqlite3"),
            ]
        ),
    ]
)
